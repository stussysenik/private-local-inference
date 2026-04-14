## Context

The project has three days of archive post-mortems (`archive/POST_MORTEM_REPORT.md`, `archive/EXPERIMENT_LOG.md`, `04-11/INTERNAL_POST_MORTEM.md`) where each Gemma setup attempt failed at exactly one layer — weights, runtime, tunnel, or client config — with no observable signal telling the operator *which* layer had regressed. The existing `mts up/down/status/logs` dispatcher tracks the llama-server process, not the stack around it. `zr` claimed to regenerate configs from `models.conf` but hard-coded them instead. There were zero automated tests.

Gemma 4 31B's native capabilities (vision, native function calling, 256 K context) are all satisfied by the base Unsloth `UD-Q4_K_XL` GGUF plus its paired `mmproj` adapter — no fine-tuning, no patches. The only real engineering is wiring the same observable stack on both the serve host and the orchestrator, with proofs that say which layer broke.

## Goals / Non-Goals

**Goals:**
- A single command (`mts install gemma4`) that can be run on a fresh serve host or a fresh orchestrator and walks the stack to green (or stops loudly at the first red layer).
- A single read-only command (`mts verify`) that walks the same proofs and emits a JSON `ProofTranscript`.
- Each layer's predicate is proven twice — in Python (pytest + pydantic) and in Julia (Test.jl + HTTP.jl + JSON3.jl) — so a regression in one runtime cannot hide behind the other.
- Every downstream config (`opencode.json`, `~/.pi/agent/mts-gemma4.json`, `Modelfile.gemma`) is **generated** from a single typed source (`models.conf` → `ModelsConfig`). Hand-edits are forbidden.
- Portable: the same command detects its role and does the right thing.

**Non-Goals:**
- No KV-cache hand-tuning beyond Ollama defaults (revisit if necessary as a small follow-up).
- No vLLM path. Ollama is simpler and covers vision + tool calls natively.
- No encrypted secret store in this change. Secrets live in `.env.local` (gitignored). SOPS+age is a separate change.
- No pi-agent source modifications — we only write to `~/.pi/agent/mts-gemma4.json`.

## Decisions

### D1. Stack as a strict linear order (Curry–Howard)
Each layer is a predicate; each proof is an inhabitant term. The install walks bottom-up and halts at the first red. This makes "what is still broken?" a single integer. The layers:

| L | Name       | Predicate                                                  |
|---|------------|------------------------------------------------------------|
| 0 | env        | devShell has required bins + python packages              |
| 1 | role       | has-GPU → serve, else orchestrator                        |
| 2 | config     | models.conf parses through `ModelsConfig` pydantic model  |
| 3 | weights    | GGUF + mmproj present, >15 GiB, sha256 matches pin        |
| 4 | runtime    | Ollama /api/tags lists the gemma tag                      |
| 5 | capability | three round-trips: text, vision, tool call                |
| 6 | tunnel     | HTTPS to Tailscale FQDN from opencode.json is green       |
| 7 | client     | opencode.json shape matches pydantic `ServeEndpoint`      |

### D2. Ollama over llama-server
Ollama's Modelfile takes `FROM`, `ADAPTER` (vision mmproj), and `PARAMETER num_ctx 262144`. `ollama create` + `ollama serve` is one shell line per layer. Function calling and vision are native via the OpenAI-compatible `/v1/chat/completions`. llama-server lives on in legacy `mts up` as a fallback for the existing rathole wiring; it is not the default.

### D3. Role detection via 5 s-timeouted `nvidia-smi`
Thunder Compute's `nvidia-smi` wrapper blocks for minutes when no GPU is attached — we wrap it in `timeout 5`. Orchestrator detection is always fast. Result is cached at `/tmp/mts/role.json`.

### D4. Python + Julia parallel proof
The user asked for both. Julia runs the same layer predicates via HTTP.jl and JSON3.jl. A regression that affects only one runtime (e.g. a bad pydantic coercion) can't hide behind the other. Python is the primary (used by the pytest-driven transcript orchestrator); Julia is the independent witness.

### D5. Configs as pure functions of `models.conf`
`bin/mts-generate-configs` is a pure function: `ModelsConfig -> (opencode.json, Modelfile.gemma, ~/.pi/agent/mts-gemma4.json)`. The only user-editable source of truth is `models.conf`. `opencode.json`'s `baseURL` is the one exception — it's preserved from the prior opencode.json unless `--base-url` is passed, because it's host-specific and the user's Tailscale FQDN is not derivable from anywhere else.

### D6. Weight download lessons baked in
Lifted from `archive/POST_MORTEM_REPORT.md`:
- `hf download` with `HF_HUB_ENABLE_HF_TRANSFER=1` (400 MB/s) — not the deprecated `huggingface-cli`.
- Pre-run lock-file sweep (`find MODEL_DIR -name '*.lock' -delete`).
- Post-download size check (>15 GiB) catches LFS pointer masquerades.
- Exponential-backoff retry loop (up to 5 attempts, starting at 10 s).
- Final step prints `sha256` for the user to pin in `models.conf`.

## Risks / Trade-offs

- **Pinned SHA-256 is bootstrap-empty.** On first download the SHA check is skipped until the operator pastes the hash back into `models.conf`. Acceptable: the size check catches the only real failure mode (pointer files); SHA is defense-in-depth.
- **Julia adds ~200 MB to the devShell.** Worth it: the user explicitly asked for Julia verification, and the parallel proof catches regressions in Python that a single-runtime suite would miss.
- **Ollama's Modelfile copies weights into `~/.ollama/models/blobs` by default.** Mitigation: operate on a symlink under `/mnt/data/models` so the 1 TB NVMe holds the blobs. This is the "Symlink Hash Trick" noted in `archive/README.md`; `bin/mts-serve-gemma4` relies on it implicitly by passing the full `/mnt/data` path in `FROM`.
- **256 K context is native but KV cache is still ~40 GB.** On an 80 GB A100 with a 20 GB weight file this leaves ~20 GB headroom. Fine for one concurrent request; second user will OOM. Mitigation: out-of-scope; a future change can add `num_batch`/`num_parallel` tuning.
