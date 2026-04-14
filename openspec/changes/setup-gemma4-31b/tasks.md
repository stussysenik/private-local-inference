## 1. Environment (L0)

- [x] 1.1 Extend `04-11/flake.nix` devShell with `python312` (+ pytest, pydantic, httpx, huggingface-hub, hf-transfer, rich), `julia-bin`, `ruff`, `ollama`.
- [x] 1.2 Write `tests/test_l0_env.py` (pytest) + `test/runtests.jl::@testset "L0 env"` (Julia). Both assert required importables and binaries.
- [x] 1.3 Delete accidental pip stderr files (`=0.11.0`, `=0.45.0`, `=4.50.0`) at repo root and `04-11/`.
- [x] 1.4 Add `=[0-9]*`, `/tmp/mts/`, `.mts-proof/` to `.gitignore`.

## 2. Role (L1)

- [x] 2.1 Write `bin/mts-detect-role` — 5 s-timeouted `nvidia-smi` probe, emits `{"role":…}` to `/tmp/mts/role.json`.
- [x] 2.2 Write `tests/test_l1_role.py` + Julia `@testset "L1 role"`.
- [x] 2.3 Define `Role` enum in `tests/schemas.py`.

## 3. Config (L2)

- [x] 3.1 Define `ModelsConfig`, `Gemma4Config`, `ModalConfig`, `TunnelConfig`, `Quant` in `tests/schemas.py` (pydantic 2, frozen).
- [x] 3.2 Update `models.conf` with `GEMMA4_REPO`, `GEMMA4_FILE`, `GEMMA4_MMPROJ`, `GEMMA4_QUANT`, `GEMMA4_CTX`, `GEMMA4_SHA256`.
- [x] 3.3 Write `tests/test_l2_config.py` — parses real config, rejects tampered inputs (bad slug, out-of-range ctx, non-GGUF file, bad sha256).
- [x] 3.4 Julia `@testset "L2 models.conf"` — same invariants via regex parser.

## 4. Weights (L3)

- [x] 4.1 Write `bin/mts-pull-gemma4` — sources `.env.local` for `HF_TOKEN`, `hf download` with `HF_HUB_ENABLE_HF_TRANSFER=1`, lock-sweep, watchdog retry loop (5 attempts, exponential backoff), SHA256 print.
- [x] 4.2 Write `tests/test_l3_weights.py` — gates on serve role; checks >15 GiB, no `.lock` siblings, SHA256 match (if pinned), mmproj present.
- [x] 4.3 Julia `@testset "L3 weights"` mirror.
- [ ] 4.4 **On GPU host:** run `mts pull gemma4`, paste resulting SHA256 back into `models.conf:GEMMA4_SHA256`.

## 5. Runtime (L4)

- [x] 5.1 Write `bin/mts-serve-gemma4` — generates `Modelfile.gemma` (FROM + ADAPTER mmproj + num_ctx 262144 + num_gpu 999 + temperature 0.6 + top_p 0.95), `ollama create mts-gemma4 -f Modelfile`, `ollama serve` if not up, polls `/api/tags` for up to 90 s.
- [x] 5.2 Write `tests/test_l4_runtime.py` — gates on serve role and `direct_alive` fixture; checks `/v1/models` lists gemma-4-* and a minimal completion is non-empty.
- [x] 5.3 Julia `@testset "L4 runtime"` mirror.
- [ ] 5.4 **On GPU host:** `mts serve gemma4`, confirm `curl http://127.0.0.1:11434/api/tags` shows `mts-gemma4`.

## 6. Capability (L5)

- [x] 6.1 Write `tests/test_l5_capability.py` — three round-trips (text, vision with inlined 16×16 PNG, tool call with `get_weather`); composes `CapabilityReport` pydantic model (model_validator enforces all three green).
- [x] 6.2 Julia `@testset "L5 capability"` mirror via HTTP.jl and JSON3.jl.
- [ ] 6.3 **On GPU host:** `mts verify` reaches L5 green.

## 7. Tunnel (L6)

- [x] 7.1 Write `tests/test_l6_tunnel.py` — reads `baseURL` from `opencode.json`, probes `/v1/models` via HTTPS, asserts gemma listing.
- [x] 7.2 Julia `@testset "L6 tunnel"` mirror.
- [ ] 7.3 **On serve host:** confirm nginx/Tailscale serve is up and the FQDN in `opencode.json` resolves.

## 8. Client (L7)

- [x] 8.1 Write `bin/mts-generate-configs` — reads validated `ModelsConfig`, regenerates `opencode.json` (preserving existing baseURL unless `--base-url` passed), regenerates `~/.pi/agent/mts-gemma4.json`.
- [x] 8.2 Wire into `mts zr`.
- [x] 8.3 Write `tests/test_l7_client.py` — asserts `ServeEndpoint` typechecks against `opencode.json`.
- [x] 8.4 Julia `@testset "L7 opencode.json"` mirror.

## 9. Proof consolidator

- [x] 9.1 Write `bin/mts-proof-transcript` — walks LAYERS list, runs actions (if `--install`) and proofs, emits `ProofTranscript` JSON + human summary.
- [x] 9.2 Write `bin/mts-install`, `bin/mts-verify` wrappers.
- [x] 9.3 Extend `mtsUnified` script in `04-11/flake.nix` to dispatch `install/verify/pull/serve/role/zr/test`; preserve legacy `up/down/status/logs`.
- [x] 9.4 Run `mts verify` on orchestrator role → green (L0–L2 + L7 pass, L3–L6 correctly skip on orchestrator).

## 10. Documentation + OpenSpec

- [x] 10.1 `openspec init` inside `private-local-inference/`.
- [x] 10.2 Write `openspec/changes/setup-gemma4-31b/{proposal,design,tasks}.md`.
- [x] 10.3 Write `openspec/specs/local-inference/spec.md` — normative layer requirements.
- [ ] 10.4 `openspec validate setup-gemma4-31b` green.
- [x] 10.5 Update `CLAUDE.md` with new `mts install` / `mts verify` rows.
- [x] 10.6 Update `README.md` with a "new machine" one-liner section.
- [x] 10.7 Write `requirements-dev.txt` for non-Nix users.

## 11. Archive (after GPU host validation)

- [ ] 11.1 After 4.4 + 5.4 + 6.3 + 7.3 all green: run `openspec archive setup-gemma4-31b`.
- [ ] 11.2 Open follow-up change `add-encrypted-env` (SOPS + age) — deferred here.
