## Why

Gemma 4 31B (UD-Q4_K_XL) is the "sweet spot" daily driver for the A100 80 GB serve host — 256 K context, vision, and native function calling at ~50–100 tok/s with ~20 GB weights. Prior attempts to bring it up burned three weekends on a single failure mode each time: a 9 MB LFS pointer masquerading as the full GGUF, an orphaned HF `.lock`, a tmux session name the tooling couldn't find, a macOS-vs-Linux Tailscale socket mismatch. No layer ever had its own proof, so every failure re-played the previous one.

This change introduces a **proof-carrying install stack**: eight layers from `env` to `client`, each with a pydantic+pytest proof and a Julia twin. `mts install gemma4` walks the stack bottom-up, running each layer's action followed by its proof. `mts verify` runs only the proofs. The first red layer halts the walk and prints the failing proof's path. Curry–Howard in practice: layer = type, test = inhabitant, installer = type-checker.

## What Changes

- New `mts` subcommands wired into `04-11/flake.nix`: `install`, `verify`, `pull`, `serve`, `role`, `zr`, `test`. Legacy `up/down/status/logs` preserved.
- New bin scripts:
  - `bin/mts-detect-role` — emits serve/orchestrator via 5 s-timeouted `nvidia-smi`.
  - `bin/mts-pull-gemma4` — `hf download` with `HF_HUB_ENABLE_HF_TRANSFER=1`, watchdog + lock-sweep + retry.
  - `bin/mts-serve-gemma4` — generates `Modelfile.gemma` from `models.conf`, runs `ollama create` + `ollama serve`, polls `/api/tags` until the tag appears.
  - `bin/mts-generate-configs` — replaces hardcoded `zr`: validates `models.conf` through pydantic, regenerates `opencode.json` + `~/.pi/agent/mts-gemma4.json`.
  - `bin/mts-proof-transcript` — walks L0→L7 via pytest per-layer, emits JSON `ProofTranscript`.
  - `bin/mts-install`, `bin/mts-verify` — thin wrappers.
- New `tests/` (pytest) and `test/` (Julia) directories: one test file per layer, all sharing a single pydantic schema at `tests/schemas.py`.
- `models.conf` gains typed `GEMMA4_*` keys and declares `MODEL=gemma4`.
- `Modelfile.gemma` becomes generated (never hand-edited).
- `.gitignore` entries for `=[0-9]*` accidental-pip files, `/tmp/mts/`, `.mts-proof/`.
- Flake `devShell` extended with `python312` + pytest/pydantic/httpx/huggingface-hub/hf-transfer/rich, `julia-bin`, `ruff`, `ollama`.

## Capabilities

### New Capabilities
- `local-inference`: proof-carrying Gemma 4 31B install, serve, and verification across serve and orchestrator roles.

### Modified Capabilities
<!-- none — this is the first spec in the workspace -->

## Impact

- **Affected files:** `04-11/flake.nix`, `models.conf`, `opencode.json`, `Modelfile.gemma`, `.gitignore`, `CLAUDE.md`, `README.md`, plus new `bin/mts-*`, `tests/**`, `test/**`, `openspec/specs/local-inference/spec.md`.
- **Dependencies (via flake devShell):** Python 3.12 + pydantic ≥ 2.12 + pytest ≥ 9 + httpx ≥ 0.28 + huggingface-hub + hf-transfer + rich; julia-bin; ollama.
- **Hosts:**
  - Serve host (GPU): runs L0–L4 (`env`, `role`, `config`, `weights`, `runtime`).
  - Orchestrator host (any): runs L0–L2 + L6–L7 (`env`, `role`, `config`, `tunnel`, `client`).
- **Out of scope (follow-up change):** SOPS+age centralized encrypted env store for portability across devices; pi-agent source checkout.
