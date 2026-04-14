## ADDED Requirements

### Requirement: Typed source of truth
`models.conf` SHALL be the sole user-editable source of truth for the active model, quantization, context length, HF repository, and weight/mmproj filenames. All downstream configs (`opencode.json`, `Modelfile.gemma`, `~/.pi/agent/mts-gemma4.json`) SHALL be regenerated from `models.conf` via `bin/mts-generate-configs`; hand edits to downstream configs are rejected by the proof-carrying test suite.

#### Scenario: mts-generate-configs regenerates all client configs
- **WHEN** `mts zr` is invoked with a valid `models.conf`
- **THEN** `opencode.json` is rewritten with the gemma4 model id derived from `GEMMA4_FILE`, and `~/.pi/agent/mts-gemma4.json` is rewritten with the same `baseURL`

#### Scenario: tampered models.conf is rejected before regeneration
- **WHEN** `models.conf` contains `GEMMA4_CTX=4096` (below the 8192 floor)
- **THEN** `mts zr` exits non-zero without writing any downstream file

### Requirement: Role auto-detection
The installer SHALL detect whether it is running on a `serve` host (has GPU) or an `orchestrator` host (no GPU). Role detection SHALL complete in under 10 seconds even when `nvidia-smi` would otherwise block waiting for GPU attachment.

#### Scenario: Thunder VM with no GPU attached
- **WHEN** `bin/mts-detect-role` runs on a Thunder Compute VM whose `nvidia-smi` blocks waiting for capacity
- **THEN** the script returns `{"role":"orchestrator"}` within 5 seconds

#### Scenario: A100 GPU host
- **WHEN** `bin/mts-detect-role` runs on a host where `nvidia-smi --query-gpu=name --format=csv,noheader` returns at least one row within 5 seconds
- **THEN** the script returns `{"role":"serve"}`

### Requirement: Stack-ordered install with per-layer proofs
`mts install gemma4` SHALL walk layers L0 through L7 in order. For each layer, it SHALL first run the layer's action (if any) and then its proof. If a proof fails, the walk SHALL halt and the transcript SHALL report the failing proof's file path.

#### Scenario: happy path on serve role
- **WHEN** `mts install gemma4` runs on a serve host with weights downloaded and Ollama available
- **THEN** the transcript reports L0–L5 as `pass` and the layers for which the host is not responsible (L6 tunnel, L7 client — these belong to the orchestrator) as `skip`

#### Scenario: failing weight download
- **WHEN** `bin/mts-pull-gemma4` produces a file smaller than 15 GiB (LFS pointer masquerade)
- **THEN** L3 proof fails with a message naming the file and its actual size, and L4–L7 proofs are marked `skip`ped with "earlier layer red"

### Requirement: Gemma 4 31B capability
The serve runtime SHALL expose an OpenAI-compatible endpoint on `http://127.0.0.1:11434/v1` that supports plain text chat, vision (image input via `image_url` data URL), and function/tool calling with JSON-schema-validated arguments.

#### Scenario: text round-trip
- **WHEN** a `POST /v1/chat/completions` is sent with a single user message and `max_tokens=8`
- **THEN** the response's `choices[0].message.content` is a non-empty string

#### Scenario: vision round-trip
- **WHEN** a `POST /v1/chat/completions` is sent with a user message containing a `content` array of `[{"type":"text",...},{"type":"image_url","image_url":{"url":"data:image/png;base64,..."}}]`
- **THEN** the response is HTTP 200 and contains a non-empty assistant message

#### Scenario: tool-call round-trip
- **WHEN** a `POST /v1/chat/completions` is sent with a `tools` array declaring `get_weather` and the user message is "weather in Paris"
- **THEN** the response includes `choices[0].message.tool_calls[0]` with `function.name == "get_weather"` and `JSON.parse(function.arguments)` containing a `city` key whose value mentions Paris

### Requirement: Dual-runtime proof parity
Every layer proof SHALL have both a pytest implementation under `tests/test_lN_*.py` and a Julia `@testset` under `test/runtests.jl`. A layer is considered proven only if both runtimes agree.

#### Scenario: L2 parity
- **WHEN** Python `tests/test_l2_config.py` parses `models.conf` and asserts `gemma4.quant == UD_Q4_K_XL`
- **AND** Julia `@testset "L2 models.conf"` independently parses `models.conf` and asserts `GEMMA4_QUANT == "UD-Q4_K_XL"`
- **THEN** L2 is proven

### Requirement: Weight integrity
Downloaded GGUF files SHALL be at least 15 GiB, have no orphan `*.lock` siblings in their directory, and (once pinned) match `GEMMA4_SHA256` in `models.conf`.

#### Scenario: LFS pointer detected
- **WHEN** the weight file at `/mnt/data/models/gemma-4-31B-it-UD-Q4_K_XL.gguf` is 9 MB
- **THEN** L3 fails with a message identifying the file as a likely LFS pointer

#### Scenario: orphaned lock files block retries
- **WHEN** a stale `*.lock` file exists under `MODEL_DIR`
- **THEN** `bin/mts-pull-gemma4` sweeps it before attempting any download
