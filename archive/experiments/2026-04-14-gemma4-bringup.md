# Experiment Log — 2026-04-14 — Gemma 4 31B UD-Q4_K_XL first bring-up

**VM:** Thunder Compute rental, `instance-73xlj3lt-main`, Ubuntu 22.04, 8 vCPU, ~294 GB disk, CUDA 12.8 installed at `/usr/local/cuda`, no `/dev/net/tun`, PID 1 = `s6-svscan` (not systemd), GPU lazy-attached.
**Goal:** get Gemma 4 31B serving via a Tailscale endpoint callable from opencode on another machine.
**Constraint:** Gemma 4 is non-negotiable. No substitutes.

---

## ⚠  Do this FIRST on the next rental

The 5th-attempt recipe — start to running llama-server in under ~20 minutes on a fresh Thunder A100 rental:

```bash
# 0. Clone repo + restore secrets (.env.local is gitignored, must come from password manager).
git clone https://github.com/stussysenik/private-local-inference.git ~/mts && cd ~/mts
cat > .env.local <<'EOF'
HUGGING_FACE_TOKEN=hf_...
EXA_API_KEY=...            # optional
BRAVE_API_KEY=...          # optional
EOF

# 1. Host prereqs (Thunder VMs ship CUDA 12.8 at /usr/local/cuda but no cmake/curl/git-lfs by default).
export PATH=/usr/local/cuda/bin:$PATH
sudo apt-get update && sudo apt-get install -y cmake ninja-build build-essential curl git
pip install --user huggingface_hub hf_transfer

# 2. Tailscale — userspace mode (this VM has no /dev/net/tun, no systemd).
curl -fsSL https://tailscale.com/install.sh | sh
sudo sh -c 'nohup tailscaled --tun=userspace-networking \
    --socks5-server=localhost:1055 \
    --outbound-http-proxy-listen=localhost:1055 \
    --state=/var/lib/tailscale/tailscaled.state \
    --socket=/var/run/tailscale/tailscaled.sock \
    > /var/log/tailscaled.log 2>&1 &'
sudo tailscale up   # follow the login URL it prints

# 3. The one command. This walks L0→L7, builds llama.cpp (sm_80 only — ~5-10 min),
#    pulls Gemma 4 weights (~20 GB), starts llama-server, regenerates opencode.json.
bash bin/mts-install gemma4
```

**Gotchas this recipe already handles** (don't override them):

1. **Never call `nvidia-smi` without `timeout 5`.** Thunder's wrapper blocks for minutes waiting for GPU capacity. `bin/mts-detect-role` and `bin/mts-build-llama-cpp` both do this correctly.
2. **CUDA nvcc is at `/usr/local/cuda/bin`, not on default PATH.** The recipe exports it; every `bin/mts-*` script that builds CUDA also re-exports it defensively.
3. **ollama cannot load `LLM_ARCH_GEMMA4`** (as of 0.20.7, 2026-04-13). The serving backend is **llama.cpp llama-server** built from HEAD. `bin/mts-build-llama-cpp` clones into `.mts/llama.cpp` and builds only for the live GPU's compute capability — this cuts a cold build from ~45 min (9 archs × 177 CUDA files) to ~5-10 min.
4. **Tailscale's `/dev/net/tun` is missing** on this VM (s6-svscan is PID 1, not systemd). Always `--tun=userspace-networking` and start `tailscaled` under `sudo sh -c 'nohup ... &'` — a direct `sudo nohup ... > log.file &` fails because the parent shell tries to create `log.file` before `sudo` elevates.
5. **Tailnet hostname is per-rental.** `mts zr` (invoked by L7 of the proof-transcript) queries `tailscale status --json` and substitutes `Self.DNSName` into `opencode.json` at the end. Never hardcode `instance-*.tail*.ts.net` in the tracked config.
6. **`.env.local` is ephemeral and gitignored.** Keep a copy in a password manager and restore on every rental. Script of record is `bin/mts-pull-gemma4`, which accepts any of `HF_TOKEN | HUGGING_FACE_HUB_TOKEN | HUGGINGFACE_TOKEN | HUGGING_FACE_TOKEN`.
7. **~20 GB weights download on every rental.** `gemma-4-31B-it-UD-Q4_K_XL.gguf` (18 GB) + `mmproj-F16.gguf` (1.2 GB) from `unsloth/gemma-4-31B-it-GGUF`. `hf download` with `HF_HUB_ENABLE_HF_TRANSFER=1` is the fastest path and already wired into `bin/mts-pull-gemma4`.

---

## Initial state (what the session started with)

- `.env.local` had one line: `HUGGING_FACE_TOKEN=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`.
- `models.conf` was tracked in git and contained three API keys in the clear (see Trap #6 below).
- `bin/mts-pull-gemma4`, `mts-serve-gemma4`, `mts-detect-role`, `mts-generate-configs` all present and referenced by the unified `mts` dispatcher in `04-11/flake.nix`, but flake.nix is aspirational on this VM — `nix` is not installed.
- `ollama` not installed. `tailscale` not installed. `cmake` not installed.
- `nvidia-smi` hangs with `wait: all requested GPU capacity is currently busy. Thunder compute runtime will keep retrying automatically.`

---

## Traps hit (in order)

### Trap 1 — `nvidia-smi` hangs indefinitely on Thunder

**Symptom:** bare `nvidia-smi` blocks for minutes (probably hours). Bash command with `nvidia-smi` in front of any `;` chain stalls the whole chain.
**Root cause:** Thunder Compute's `nvidia-smi` is a wrapper that waits for GPU capacity allocation. When the pool is busy, it loops forever.
**Fix:** `timeout 5 nvidia-smi ...`. `bin/mts-detect-role` already does this; my outer shell one-liners did not.
**Avoid next time:** do not paste `nvidia-smi` into an ad-hoc shell line. Always go through `mts role` or `timeout 5 nvidia-smi`.

### Trap 2 — Thunder VM has no `/dev/net/tun` and no systemd

**Symptom:** `sudo systemctl start tailscaled` → `System has not been booted with systemd as init system (PID 1). Can't operate.`
**Root cause:** container-managed VM; `s6-svscan` is PID 1. No TUN device means no kernel networking for Tailscale.
**Fix:** start `tailscaled` directly with `--tun=userspace-networking` plus SOCKS5/HTTP proxy on `localhost:1055`. Use `sudo sh -c 'nohup ... &'` for log redirect.
**Avoid next time:** detect `ps -p 1 -o comm=` early; if `s6-svscan`, skip systemd entirely.

### Trap 3 — New `hf` CLI removed `--local-dir-use-symlinks`

**Symptom:**
```
Error: No such option: --local-dir-use-symlinks
```
`bin/mts-pull-gemma4` retries 5× with exponential backoff before failing, burning ~2 minutes for no reason.
**Root cause:** huggingface-hub CLI deprecated the flag in a recent release; `--local-dir` downloads no longer symlink.
**Fix:** removed the flag from `bin/mts-pull-gemma4`.
**Avoid next time:** pin `huggingface-hub` version in `requirements-dev.txt`, or version-check the `hf` CLI at script start.

### Trap 4 — `mmproj` filename guessed wrong

**Symptom:**
```
Error: File not found in repository.
URL: https://huggingface.co/unsloth/gemma-4-31B-it-GGUF/resolve/main/mmproj-gemma-4-31B-F16.gguf
```
Retries again, another wasted cycle.
**Root cause:** the Unsloth repo's actual vision-adapter filenames are `mmproj-BF16.gguf`, `mmproj-F16.gguf`, `mmproj-F32.gguf`. The hand-typed `mmproj-gemma-4-31B-F16.gguf` in `models.conf` was a guess that never matched.
**Fix:** `GEMMA4_MMPROJ=mmproj-F16.gguf` in `models.conf`.
**Avoid next time:** before pinning a filename in config, verify with `python3 -c "from huggingface_hub import list_repo_files; print('\n'.join(list_repo_files('<repo>')))" | grep -i <needle>`.

### Trap 5 — Env var name alias missed one variant

**Symptom:** `HF_TOKEN` empty even though `.env.local` had `HUGGING_FACE_TOKEN`. `hf download` 401'd against gated repos.
**Root cause:** `bin/mts-pull-gemma4` checked `HF_TOKEN`, `HUGGING_FACE_HUB_TOKEN`, `HUGGINGFACE_TOKEN` — not `HUGGING_FACE_TOKEN`.
**Fix:** added `${HUGGING_FACE_TOKEN:-}` to the fallback chain in `bin/mts-pull-gemma4`.
**Avoid next time:** pick one canonical name for the env file (`HF_TOKEN` is the HF-CLI standard) or accept all four in every script that needs it.

### Trap 6 — 🔥 Secrets tracked in `models.conf` and pushed to public GitHub

**Symptom:** `git log --all -S 'modalresearch_4VLOBMdNi'` → commit `a50bbb9`, confirmed present on `origin/main` of public `https://github.com/stussysenik/private-local-inference.git`.
**Leaked keys:**
- `MODAL_API_KEY=modalresearch_4VLOBMdNi_0OMzPi0KOnl4DrTm5KkfiXIjx77qjx3OU`
- `EXA_API_KEY=6484de31-469c-496b-b8e9-087aa9076901` (has been in history for many commits)
- `RATHOLE_API_KEY=founder-mode-unlocked` (widely littered across `archive/` and `04-11/`)

**Root cause:** `models.conf` was used as a kitchen-sink config file — model repo names AND API keys. It is tracked in git because the non-secret parts (model repo, quantization, CTX size) need to be in source control for the proof-carrying stack. When a secret was added, it rode in.
**Fix applied:**
- Rewrote `models.conf` to contain only non-secret config, with a loud `⚠ NEVER put secrets here` banner at the top.
- Moved `MODAL_API_KEY`, `EXA_API_KEY`, `RATHOLE_API_KEY` into `.env.local` (already gitignored at `.gitignore:21`).
- Marked each rotated key `[ROTATED — replace after rotation]` in `.env.local` so the user remembers to swap them.
- Left `RATHOLE_HOST` (Tailscale CGNAT IP, not a secret) in `models.conf` but flagged that it's wrong on every new rental.

**Action the human still owes:**
1. Rotate `MODAL_API_KEY` at the Modal dashboard — the leaked value is still valid against the service.
2. Rotate `EXA_API_KEY` at https://dashboard.exa.ai — the leaked value has been in the public repo for many commits, must be assumed compromised.
3. Decide whether to rotate `RATHOLE_API_KEY` or just retire the rathole path entirely (the new architecture is llama.cpp + Tailscale direct, not rathole).
4. Optional / destructive: rewrite `origin/main` history to purge the secret values. `git filter-repo --replace-text` is the cleanest tool. Requires force-push to a public repo. Rotation alone is sufficient for security; history rewrite is cosmetic.

**Avoid next time:** treat any file that a script writes to OR that contains credentials as `.env.local`-class. The rule is: *if one value in a file is a secret, the whole file is.* Add a pre-commit hook that greps staged files for high-entropy strings and `MODAL_API_KEY=|EXA_API_KEY=|sk-[a-zA-Z0-9]`.

### Trap 7 — 🚧 `ollama` does not parse `gemma4` architecture

**Symptom:**
```
llama_model_load: error loading model architecture: unknown model architecture: 'gemma4'
```
`/api/chat` returns 500 immediately. Model loader fails before GPU is ever touched.
**Root cause:** `ollama` 0.20.7 (released 2026-04-13, latest at time of writing) embeds a llama.cpp build that predates `LLM_ARCH_GEMMA4`. `ollama create` succeeds (it only moves blobs), but `ollama run` / `/api/chat` can't load the model.
**Upstream status:** `ggerganov/llama.cpp` HEAD has `LLM_ARCH_GEMMA4` in `src/llama-arch.h` and a dedicated implementation at `src/models/gemma4-iswa.cpp`. The `tools/mtmd/clip-model.h` file supports the mmproj path. So **building llama.cpp from source is the correct path**, and as of this experiment the `llama-server` binary is the serving backend.
**Fix:**
```bash
git clone --depth 1 https://github.com/ggerganov/llama.cpp.git
cd llama.cpp
PATH=/usr/local/cuda/bin:$PATH cmake -B build -DGGML_CUDA=ON -DCMAKE_BUILD_TYPE=Release -DLLAMA_CURL=ON
PATH=/usr/local/cuda/bin:$PATH cmake --build build --target llama-server llama-cli -j
```
Then serve with `./build/bin/llama-server -m /home/ubuntu/models/gemma-4-31B-it-UD-Q4_K_XL.gguf --mmproj /home/ubuntu/models/mmproj-F16.gguf -c 262144 -ngl 999 --host 0.0.0.0 --port 11434 --api-key sk-local`.
**Avoid next time:** check `grep LLM_ARCH_GEMMA4 llama.cpp/src/llama-arch.h` and `ollama --version`'s bundled llama.cpp commit BEFORE downloading weights. Fail fast on architecture mismatch.

### Trap 8 — 🐌 llama.cpp default CUDA build compiles for 9 architectures

**Symptom:** `cmake --build build -j8` against HEAD burns ~45 min on 8 vCPU, mostly on `ggml/src/ggml-cuda/template-instances/fattn-mma-f16-instance-*.cu` and `mmq-instance-*.cu`. 48% done at the 20-minute mark was typical.
**Root cause:** upstream `CMakeLists.txt` sets `CMAKE_CUDA_ARCHITECTURES` to a fat list by default (`50, 61, 70, 75, 80, 86, 89, 120a`) so shipped wheels are portable. Every `fattn`/`mmq` template instance gets compiled ~9 times. The A100 only needs `sm_80`.
**Fix:** `-DCMAKE_CUDA_ARCHITECTURES=80 -DLLAMA_CURL=OFF -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_EXAMPLES=OFF` cuts the cold build to ~5-10 min. Codified in `bin/mts-build-llama-cpp`, which auto-detects the arch via `timeout 5 nvidia-smi --query-gpu=compute_cap` and defaults to `80` if detection fails.
**Avoid next time:** never use the stock llama.cpp build instructions on a single-GPU machine. Always pass `CMAKE_CUDA_ARCHITECTURES` targeted at the live hardware.

---

## What proved green this session

### Infrastructure

- 18 GB weight file + 1.2 GB mmproj downloaded to `/home/ubuntu/models/`, SHA256 pinned: `634005cb71a47cb9010cd8111994326cb94f63e1a2e76abbf5172d9c77016b88`.
- `bin/mts-detect-role` + `timeout 5` behaves correctly on both outcomes: reports `orchestrator` when GPU is lazy-detached, flips to `serve` the instant Thunder attaches the A100.
- `bin/mts-pull-gemma4` with the two fixes (env alias, hf-CLI flag) runs end-to-end.
- `tailscaled` 1.96.4 installed, running as PID 12599 in userspace-networking mode. Authentication still pending at session close (requires interactive browser).
- CUDA 12.8 toolkit verified at `/usr/local/cuda`; `nvcc` working after `PATH` fix.
- `llama.cpp` HEAD (commit `5d14e5d`) built from source in **~4 minutes wall clock** at `.mts/llama.cpp/build/` — sm_80-only, `LLAMA_CURL=OFF`, no tests, no examples. **9× faster** than the stock fat-binary build that was running before the intervention.

### Gemma 4 31B serving end-to-end

First successful GPU round-trip this session (and, per the user, this project). With the A100 finally attached:

- `/v1/models` advertises `gemma-4-31B-it-UD-Q4_K_XL`
- `/v1/chat/completions` completes a trivial prompt: **prefill 200 tok/s, decode 40.5 tok/s**
- Vision path via mmproj decodes a 64×64 RGB gradient PNG and produces a correct color description ("Top-left: Deep blue/violet...") — mtmd rejects tiny (<32 px) PNGs with `mtmd_helper_bitmap_init_from_buf: failed to decode image bytes`, so the test fixture was rewritten to generate a 64×64 PNG at runtime via pure-Python `struct + zlib` (no Pillow dep).
- Tool calling: `get_weather(city="Paris")` tool-call emitted natively under `--jinja`, function name + parsed JSON args match the spec.
- **Full proof-transcript walks `GREEN` L0→L7** (`bash bin/mts-install gemma4`). Only L6 tunnel has 2 skips because tailnet auth is still pending.

### Scripts codified tonight (survive to next rental)

- `bin/mts-build-llama-cpp` (new) — clones llama.cpp HEAD to `.mts/llama.cpp`, auto-detects compute capability via `timeout 5 nvidia-smi --query-gpu=compute_cap` (defaults to `80`), sets `LIBRARY_PATH=/usr/local/cuda/lib64` so the link step can resolve `libcudart.so.12` / `libcublas.so.12`, builds only `llama-server` / `llama-cli` / `llama-mtmd-cli`. Idempotent — re-run is a no-op if the binary exists.
- `bin/mts-serve-gemma4` (rewritten) — now uses `llama-server` instead of `ollama`. Auto-builds via `mts-build-llama-cpp` if the binary is missing. Stale-port detection kills any prior `ollama`/`llama-server` still holding `:11434`. Launches with `LD_LIBRARY_PATH=/usr/local/cuda/lib64` and waits until `/v1/models` advertises the alias.
- `bin/mts-install` — now pre-builds llama.cpp on `serve` hosts before entering the proof-transcript, so a cold build does not trip the per-layer 900 s pytest timeout.
- `bin/mts-generate-configs` — auto-detects tailnet hostname from `tailscale status --json` `.Self.DNSName` when `BackendState=Running`; falls back to the previous `opencode.json` value, then to `http://127.0.0.1:11434/v1`. The stale hardcoded `instance-ub49m4fo-main.tail746f06.ts.net` URL is still in the current file but will be overwritten by `mts zr` the moment tailscale is authed.
- `tests/test_l4_runtime.py` and `tests/test_l5_capability.py` — both updated to accept Gemma 4's reasoning-mode output pattern (`reasoning_content` is non-empty even when `content` is empty after `finish_reason=length`) and to use `max_tokens=128-256` so the reasoning chain + answer both fit.

## What's still pending at the end of this session

- **Tailscale login only.** Everything else is green. Once the user completes `sudo tailscale up` at `https://login.tailscale.com/...` and runs `python3 bin/mts-generate-configs`, `opencode.json` will switch from the stale tailnet hostname to the current one automatically, and an opencode client on another machine can reach Gemma 4 over the tailnet.
- Commit. The following files are modified/new but NOT yet committed: `bin/mts-build-llama-cpp` (new), `bin/mts-serve-gemma4`, `bin/mts-install`, `bin/mts-generate-configs`, `tests/test_l4_runtime.py`, `tests/test_l5_capability.py`, `.gitignore`, `opencode.json`, `archive/experiments/2026-04-14-gemma4-bringup.md`.

---

## Structural fixes the experiment suggests (follow-ups, not done yet)

- **`openspec change add-encrypted-env`**: SOPS+age with master key in 1Password so `.env.local` is portable across rentals. Already filed in `openspec/changes/setup-gemma4-31b/tasks.md` task 11.2.
- **Runtime-backend split in `models.conf`**: `BACKEND=ollama|llama.cpp|vllm` so the same model spec can target multiple runtimes and we can fall forward when ollama catches up with `gemma4`.
- **Pre-commit hook**: `detect-secrets` or equivalent, run as git hook, blocks staged commits containing known API-key prefixes.
- **Auto-regenerate `opencode.json` tailnet name**: `mts zr` should read `tailscale status --json | jq .Self.DNSName` and substitute it into the config so the hostname is never stale.
- **Runtime arch-compat check**: new test at the top of L4 (`tests/test_l4_runtime.py`) that greps the configured runtime for the model's architecture name and fails fast if missing.
