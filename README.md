# MTS — Private Gemma 4 31B Inference

Sovereign, A100-hosted Gemma 4 31B (UD-Q4_K_XL, 256 K ctx, vision, native tool-calling)
served by `llama-server` with **4 parallel slots** for concurrent agents. Default
client surface is **pi-agent**; opencode works too.

## Fewest commands, fresh rental

```bash
# 1. Clone + secrets
git clone https://github.com/<you>/private-local-inference.git mts && cd mts
cp .env.local.example .env.local   # fill in HF_TOKEN, TAILSCALE_AUTHKEY, etc.

# 2. Enter nix devShell (pydantic, pytest, hf, julia, tailscale, rathole)
nix develop

# 3. Put the host on your tailnet first (so step 4 can auto-publish)
sudo tailscale up --accept-routes --ssh

# 4. Walk the proof-carrying stack L0 → L7. Pulls weights, builds llama.cpp
#    for this host's GPU only (~5 min on A100), starts llama-server,
#    auto-publishes via `tailscale serve` if the tailnet is up, verifies.
bash bin/mts-install gemma4

# 5. Regenerate client configs against the live tailnet DNS name
python3 bin/mts-generate-configs
```

That's the whole installer. Five commands, one of them interactive (`tailscale up`).
After step 4, `https://<your-host>.<tailnet>.ts.net/v1` is live from any tailnet peer
(laptop, phone, another rental). No nginx, no certs, no port-forwarding.

### Userspace networking note

On container rentals (Thunder, Modal, some Lambda images) tailscaled runs with
`--tun=userspace-networking` because there's no `/dev/net/tun`. Inbound from
peers works fine (`tailscale serve` accepts and forwards). Outbound from the
serve host itself to its own tailnet IP needs the SOCKS5 proxy on
`localhost:1055`, e.g. `curl --socks5-hostname localhost:1055 https://...`.
This only matters when you're debugging the tunnel from the server — your
laptop uses kernel-mode tailscale and just works.

## What's running

| Thing | Value |
|---|---|
| Weights | `gemma-4-31B-it-UD-Q4_K_XL.gguf` + `mmproj-F16.gguf` |
| Backend | `llama-server` (upstream llama.cpp, sm_80-only CUDA build) |
| Endpoint | `http://127.0.0.1:11434/v1` locally, `https://<tailnet>/v1` remote |
| Alias / model id | `gemma-4-31B-it-UD-Q4_K_XL` |
| API key | `sk-local` (set in `.env.local` as `LLAMA_SERVER_API_KEY`) |
| Parallel slots | `4` (`GEMMA4_PARALLEL`), 64 K tokens per slot, 256 K total ctx |

## Using it

### From **pi-agent** (default)

`bin/mts-generate-configs` writes `~/.pi/agent/mts-gemma4.json` with baseURL,
apiKey, model id, capabilities, and `default: true`. Any pi-agent invocation
will pick `mts-gemma4` automatically.

### From **opencode**

`opencode.json` at the repo root is regenerated from `models.conf` and points
at the same endpoint.

### Raw curl

```bash
curl -sS http://127.0.0.1:11434/v1/chat/completions \
  -H "Authorization: Bearer sk-local" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "gemma-4-31B-it-UD-Q4_K_XL",
    "messages": [{"role":"user","content":"one sentence on A100 vs H100"}],
    "max_tokens": 256
  }'
```

## Commands

| Command | What |
|---|---|
| `bash bin/mts-install gemma4` | L0 → L7 install walk with proofs at every layer |
| `bash bin/mts-verify` | Read-only walk, emits JSON `ProofTranscript` |
| `bash bin/mts-pull-gemma4` | `hf download` weights + mmproj, sha256 gate |
| `bash bin/mts-build-llama-cpp` | Build llama-server for this host's GPU arch only |
| `bash bin/mts-serve-gemma4` | Launch llama-server (idempotent, restarts if slot count wrong) |
| `bash bin/mts-detect-role` | serve (has GPU) vs orchestrator (no GPU) |
| `python3 bin/mts-generate-configs` | Regenerate `opencode.json` + `~/.pi/agent/mts-gemma4.json` |

## Proof layers

| Layer | Predicate |
|---|---|
| L0 env | devShell has pydantic, httpx, hf, tailscale, nvcc |
| L1 role | 5 s-timeouted `nvidia-smi` → serve or orchestrator |
| L2 config | `models.conf` parses through pydantic `ModelsConfig` |
| L3 weights | GGUF ≥ 15 GiB, sha256 pin, no orphan `.lock` siblings |
| L4 runtime | llama-server `/v1/models` lists the alias |
| L5 capability | three round-trips: text, vision (PNG), tool call (`get_weather`) |
| L6 tunnel | HTTPS to Tailscale FQDN in `opencode.json` lists gemma |
| L7 client | `opencode.json` + `~/.pi/agent/mts-gemma4.json` typecheck |

Spec lives at `openspec/changes/setup-gemma4-31b/`.

## Dated history

Everything from days 04-09, 04-10, 04-11 (the 3-day bring-up struggle, ollama-era
post-mortems, nginx proxy configs, rathole swarm attempts) is archived under
`archive/2026-04-14-legacy/`. The lab log for the 04-14 llama-server cut-over
lives at `archive/experiments/2026-04-14-gemma4-bringup.md`.
