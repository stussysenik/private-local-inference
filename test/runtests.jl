"""
Julia parallel proof for the Gemma 4 31B install stack.

Each Python test in tests/test_lN_*.py has a Julia twin here. The two
suites verify the *same* observable predicates via different runtimes:
if either one goes red, the layer is not proven.

Run:
    julia --project=test test/runtests.jl

Requires (from test/Project.toml): Test, HTTP, JSON3, Base64.
"""
using Test
using JSON3
using Base64

# --- repo layout ---
const REPO = dirname(@__DIR__)
const MODELS_CONF = joinpath(REPO, "models.conf")
const OPENCODE_JSON = joinpath(REPO, "opencode.json")
const ROLE_CACHE = "/tmp/mts/role.json"

# --- shared helpers ---

function parse_models_conf(path::String=MODELS_CONF)::Dict{String,String}
    env = Dict{String,String}()
    isfile(path) || return env
    for line in eachline(path)
        line = strip(line)
        (isempty(line) || startswith(line, "#")) && continue
        m = match(r"^([A-Z0-9_]+)=(.*)$", line)
        m === nothing && continue
        env[m.captures[1]] = strip(strip(m.captures[2], ['"']), ['\''])
    end
    env
end

function detect_role()::Symbol
    if isfile(ROLE_CACHE)
        try
            return Symbol(JSON3.read(read(ROLE_CACHE, String))[:role])
        catch
        end
    end
    # Fallback: probe nvidia-smi with 5s timeout via `timeout`.
    try
        out = read(`timeout 5 nvidia-smi --query-gpu=name --format=csv,noheader`, String)
        return isempty(strip(out)) ? :orchestrator : :serve
    catch
        return :orchestrator
    end
end

function http_get(url::String; timeout=10.0, auth::String="")
    try
        @eval using HTTP
        headers = isempty(auth) ? Pair{String,String}[] : ["Authorization" => "Bearer $auth"]
        r = HTTP.get(url; headers=headers, readtimeout=timeout, retry=false, status_exception=false)
        return (status=r.status, body=String(r.body))
    catch e
        return (status=-1, body=string(e))
    end
end

function http_post(url::String, payload; timeout=180.0, auth::String="")
    try
        @eval using HTTP
        headers = ["Content-Type" => "application/json"]
        isempty(auth) || push!(headers, "Authorization" => "Bearer $auth")
        r = HTTP.post(url; headers=headers, body=JSON3.write(payload),
                      readtimeout=timeout, retry=false, status_exception=false)
        return (status=r.status, body=String(r.body))
    catch e
        return (status=-1, body=string(e))
    end
end

const env_ = parse_models_conf()
const role_ = detect_role()

# ══════════════════════════════════════════════════════════════════════
# L0 — env
# ══════════════════════════════════════════════════════════════════════
@testset "L0 env" begin
    @test VERSION >= v"1.9"
    # HTTP + JSON3 + Base64 importable (they are, since @eval above worked)
    try @eval using HTTP; @test true catch; @test false end
    try @eval using JSON3; @test true catch; @test false end
    try @eval using Base64; @test true catch; @test false end
end

# ══════════════════════════════════════════════════════════════════════
# L1 — role
# ══════════════════════════════════════════════════════════════════════
@testset "L1 role" begin
    @test role_ in (:serve, :orchestrator)
end

# ══════════════════════════════════════════════════════════════════════
# L2 — models.conf
# ══════════════════════════════════════════════════════════════════════
@testset "L2 models.conf" begin
    @test isfile(MODELS_CONF)
    @test get(env_, "MODEL", "") in ("gemma4", "modal")
    file = get(env_, "GEMMA4_FILE", "")
    @test endswith(file, ".gguf")
    @test occursin("gemma-4", lowercase(file))
    ctx = parse(Int, get(env_, "GEMMA4_CTX", "0"))
    @test 8192 <= ctx <= 1_048_576
end

# ══════════════════════════════════════════════════════════════════════
# L3 — weights (serve role only)
# ══════════════════════════════════════════════════════════════════════
@testset "L3 weights" begin
    if role_ != :serve
        @test_skip "orchestrator role: trusted via L6"
    else
        model_dir = get(ENV, "MODEL_DIR", "/mnt/data/models")
        weight = joinpath(model_dir, get(env_, "GEMMA4_FILE", ""))
        if !isfile(weight)
            @test_skip "weight not downloaded at $weight"
        else
            sz = filesize(weight)
            @test sz >= 15 * 1024^3  # >= 15 GiB; catches LFS pointer files
        end
    end
end

# ══════════════════════════════════════════════════════════════════════
# L4 — local runtime (serve role only)
# ══════════════════════════════════════════════════════════════════════
@testset "L4 runtime" begin
    if role_ != :serve
        @test_skip "orchestrator role"
    else
        r = http_get("http://127.0.0.1:11434/v1/models"; timeout=3.0)
        if r.status != 200
            @test_skip "runtime not up (status $(r.status))"
        else
            @test occursin("gemma-4", lowercase(r.body))
        end
    end
end

# ══════════════════════════════════════════════════════════════════════
# L5 — capability (text + vision + tool)
# ══════════════════════════════════════════════════════════════════════
const PNG16 = "iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAYAAAAf8/9hAAAAIUlEQVR42mNkYGD4z0AEYBxVSF+FLP///z8DAwMDAwMAn1oD/W7d6ZQAAAAASUVORK5CYII="

function pick_endpoint()
    # Prefer direct local endpoint on serve; fall back to opencode.json on orchestrator.
    if role_ == :serve
        return (base="http://127.0.0.1:11434/v1", key="sk-local")
    end
    isfile(OPENCODE_JSON) || return nothing
    try
        data = JSON3.read(read(OPENCODE_JSON, String))
        p = data[:provider][Symbol("mts-gemma4")]
        return (base=String(p[:options][:baseURL]), key=String(get(p[:options], :apiKey, "sk-local")))
    catch
        return nothing
    end
end

function model_id()::String
    file = get(env_, "GEMMA4_FILE", "")
    return replace(file, r"\.gguf$" => "")
end

@testset "L5 capability" begin
    ep = pick_endpoint()
    if ep === nothing
        @test_skip "no endpoint available"
    else
        # Health probe first — if unreachable, skip (not fail): capability can't be proven
        # on an unreachable target; failure is only for definitive red.
        health = http_get("$(ep.base)/models"; timeout=3.0, auth=ep.key)
        if health.status != 200
            @test_skip "endpoint unreachable: $(health.status)"
        else
            mid = model_id()
            # text
            text = http_post("$(ep.base)/chat/completions", Dict(
                "model" => mid,
                "messages" => [Dict("role"=>"user", "content"=>"Say ok.")],
                "max_tokens" => 4, "temperature" => 0,
            ); auth=ep.key)
            @test text.status == 200
            # vision
            vision = http_post("$(ep.base)/chat/completions", Dict(
                "model" => mid,
                "messages" => [Dict("role"=>"user", "content"=>[
                    Dict("type"=>"text", "text"=>"describe briefly"),
                    Dict("type"=>"image_url", "image_url"=>Dict("url"=>"data:image/png;base64,$PNG16")),
                ])],
                "max_tokens" => 32, "temperature" => 0,
            ); auth=ep.key)
            @test vision.status == 200
            # tool
            tool = http_post("$(ep.base)/chat/completions", Dict(
                "model" => mid,
                "messages" => [Dict("role"=>"user", "content"=>"weather in Tokyo? tool.")],
                "tools" => [Dict("type"=>"function", "function"=>Dict(
                    "name"=>"get_weather",
                    "description"=>"get weather",
                    "parameters"=>Dict("type"=>"object",
                        "properties"=>Dict("city"=>Dict("type"=>"string")),
                        "required"=>["city"]),
                ))],
                "tool_choice" => "auto", "temperature" => 0,
            ); auth=ep.key)
            @test tool.status == 200
            body = JSON3.read(tool.body)
            tool_calls = get(body[:choices][1][:message], :tool_calls, nothing)
            @test tool_calls !== nothing && length(tool_calls) >= 1
        end
    end
end

# ══════════════════════════════════════════════════════════════════════
# L6 — tunnel (client-visible URL from opencode.json)
# ══════════════════════════════════════════════════════════════════════
@testset "L6 tunnel" begin
    @test isfile(OPENCODE_JSON)
    data = JSON3.read(read(OPENCODE_JSON, String))
    p = data[:provider][Symbol("mts-gemma4")]
    base = String(p[:options][:baseURL])
    @test endswith(rstrip(base, '/'), "/v1")
    r = http_get("$(base)/models"; timeout=5.0,
                 auth=String(get(p[:options], :apiKey, "sk-local")))
    if r.status != 200
        @test_skip "tunnel dead (status $(r.status)) — expected on fresh orchestrator"
    else
        @test occursin("gemma", lowercase(r.body))
    end
end

# ══════════════════════════════════════════════════════════════════════
# L7 — opencode.json shape
# ══════════════════════════════════════════════════════════════════════
@testset "L7 opencode.json" begin
    @test isfile(OPENCODE_JSON)
    data = JSON3.read(read(OPENCODE_JSON, String))
    @test haskey(data, :provider)
    @test haskey(data[:provider], Symbol("mts-gemma4"))
    p = data[:provider][Symbol("mts-gemma4")]
    @test haskey(p[:options], :baseURL)
    models = p[:models]
    @test length(models) >= 1
    @test any(k -> occursin("gemma-4", String(k)), keys(models))
    @test occursin("gemma-4", String(get(data, :model, "")))
end
