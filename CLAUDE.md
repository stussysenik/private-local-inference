# MTS Recipe — Local Inference System

**VERSION: 2.3.0** — proof-carrying "no time" setup for Gemma 4 31B

## 🚀 "No Time" Setup (Fresh Rental)

```bash
git clone <repo> mts && cd mts
cp .env.local.example .env.local   # HF_TOKEN, TAILSCALE_AUTHKEY, LLAMA_SERVER_API_KEY
nix develop
sudo tailscale up                  # interactive or via TAILSCALE_AUTHKEY
bash bin/mts-install gemma4        # L0 → L7, builds + pulls + serves + verifies
```

## Hard constraints

- **Gemma 4 is non-negotiable.**
- **Default client surface is pi-agent.** `bin/mts-generate-configs` writes
  `~/.pi/agent/mts-gemma4.json` with `default: true`.
- **Ephemeral compute.** Every session starts from `git clone`.

## One source of truth

- `models.conf` is the only user-editable config.
- `bin/mts-generate-configs` regenerates `opencode.json` + `~/.pi/agent/mts-gemma4.json`.
- Archive lives in `archive/` (dated history from 04-09 to 04-15).

## Commands

| Command | What |
|---|---|
| `bash bin/mts-install gemma4` | Walk the proof-carrying stack (L0 → L7) |
| `bash bin/mts-verify` | Read-only walk, emits `ProofTranscript` JSON |
| `bash bin/mts-pull-gemma4` | `hf download` weights + mmproj with watchdog + sha256 |
| `bash bin/mts-build-llama-cpp` | Build `llama-server` for this host's GPU arch only (~5 min) |
| `bash bin/mts-serve-gemma4` | Launch llama-server (idempotent, restarts on slot-count mismatch) |
| `bash bin/mts-detect-role` | serve (has GPU) vs orchestrator |
| `python3 bin/mts-generate-configs` | Regenerate `opencode.json` + `~/.pi/agent/mts-gemma4.json` |
| `python3 -m pytest tests/` | Python half of the L0 → L7 proofs |
| `julia --project=test test/runtests.jl` | Julia parallel proof of the same predicates |

## Active model

`gemma-4-31B-it-UD-Q4_K_XL.gguf` + `mmproj-F16.gguf` (vision adapter).
**256 K total ctx split across 4 parallel slots** (64 K per slot by default).
Bump with `GEMMA4_PARALLEL=N` (and raise `GEMMA4_CTX` if you want 64 K+ per slot).
~19 GB weights; fits A100 80 GB with headroom for 256 K KV cache.

## Model config

Edit `models.conf`, then `python3 bin/mts-generate-configs`.

Secrets (`HF_TOKEN`, `TAILSCALE_AUTHKEY`, `LLAMA_SERVER_API_KEY`, `EXA_API_KEY`,
`BRAVE_API_KEY`, …) live in `.env.local`, which is gitignored. Never put keys
in `models.conf` — it has been published to a public repo.

## Internet search (agents)

Primary: Exa (built-in). Fallback: Brave MCP. Both key from `.env.local`.
