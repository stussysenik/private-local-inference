# 🧠 INTERNAL POST-MORTEM: 04-11 (The "Simple Task" Struggle)

**To the next Agent:** If you are reading this on April 12, read carefully. This setup took 2 hours because of "Invisible Friction." Do not repeat my mistakes.

## 1. The Disk Space "Minefield"
- **The Trap:** The root partition (`/`) is only 100GB. It is 90% full. 
- **The Failure:** I tried to build a Python `.venv` (11GB) and run `ollama create` (which copies 32GB). This caused a total system hang.
- **The Solution:** 
    - **NEVER** use `/home/ubuntu` for models or heavy venvs. 
    - **ALWAYS** export `OLLAMA_MODELS="/mnt/data/ollama"`.
    - **SYM-LINK TRICK:** Ollama will try to copy the GGUF even if it's already on the same disk. To stop this, symlink the GGUF hash into the `blobs` folder first (see `RECOVERY_PLAN.md`).

## 2. The Dependency "Ghost Town"
- **The Trap:** Elixir and Tmux are missing from the base PATH.
- **The Failure:** I spent 20 minutes trying to install them via `apt` (no sudo) and `pip`.
- **The Solution:** Use Nix. But don't just run `nix-shell`. Use `nix-shell -p tmux elixir`. 
- **Sub-Problem:** Elixir needs `Hex`. Run `mix local.hex --force` immediately or `mix deps.get` will fail silently.

## 3. The Pathing "Hallucination"
- **The Trap:** The `startup.sh` files in this repo often point to `/home/ubuntu/models/...`.
- **The Reality:** The project was reorganized into `04-09`, `04-10`, and `04-11`. 
- **The Rule:** Trust `pwd` and `ls`. If a script says `/home/ubuntu/models`, it's probably wrong. Today, the real path was `/mnt/data/models`.

## 4. Hardware Realities (A6000 vs A100)
- **A6000 (Today):** 48GB VRAM. Gemma 4 (Q8) takes 32GB. You have ~16GB for context. This is "tight" for 256K tokens. Do not run parallel tool calls with high context or you will OOM the GPU.
- **A100 (Maybe Tomorrow):** 80GB VRAM. You can be much more aggressive with `OLLAMA_NUM_PARALLEL=8`.

## 5. The "Silent 403"
- **The Problem:** Modern IDEs (Zed/Cursor) send an `Origin` header. Ollama rejects this by default.
- **The Fix:** `export OLLAMA_ORIGINS="*"` is non-negotiable.

## 6. The $30 Connectivity Tax (Networking "Simple" Lies)
- **The Trap:** Thinking "Tailscale is up" means "The API is reachable."
- **The Failure:** Spent over $30 in compute time just trying to bridge a laptop to the A100.
- **The Root Causes:**
    - **Localhost Lockdown:** Ollama defaults to `127.0.0.1`. Even if Tailscale is active, it won't respond to the Tailscale IP unless `OLLAMA_HOST=0.0.0.0` is explicitly exported.
    - **The Proxy Ghost:** The `OPEN_CODE_INSTALL.sh` script implies Nginx is there, but on a fresh instance, it is **NOT** installed. You must `sudo apt install nginx`.
    - **Founder Mode Security:** The Nginx proxy (Port 11435) is the ONLY way to use the `founder-mode-unlocked` API key. If Nginx isn't running, your IDE will get a 401 or Connection Refused.
    - **Service vs. Manual:** If you `pkill ollama` and restart it, you **MUST** ensure the environment variables (`OLLAMA_MODELS`, `OLLAMA_HOST`, `OLLAMA_ORIGINS`) are re-exported in that specific shell session.
- **The Protocol for the Next Agent:**
    1. `sudo ss -tulpn | grep 11434` -> Is it `*:11434` or `127.0.0.1:11434`? (Must be `*`)
    2. `sudo nginx -t` -> Is the proxy config valid?
    3. `curl -H "Authorization: Bearer founder-mode-unlocked" http://127.0.0.1:11435/v1/models` -> Test the proxy **locally** before telling the user it works.

## 7. The "HTTPS / Tailscale Serve" Trap
- **The Problem:** Even with Tailscale active, the server might not be reachable over the Tailnet if it's in userspace-networking mode or if the client expects HTTPS.
- **The Failure:** `tailscale status` showed the node was online, but the Mac could not reach the Nginx proxy (Port 11435).
- **The Solution:** 
    - **Use Tailscale Serve:** Use `tailscale --socket=/tmp/tailscaled.sock serve 11435` to create a tunnel.
    - **HTTPS is Mandatory:** Tailscale Serve often defaults to or requires HTTPS for the `.ts.net` address. If you don't enable HTTPS/Serve, local Mac clients (like Cursor or Zed) will fail to connect or complain about insecure origins.
    - **The Socket:** On this specific machine, the Tailscale socket is at `/tmp/tailscaled.sock`. **ALWAYS** include `--socket=/tmp/tailscaled.sock` in every Tailscale command.

**DO NOT ARCHIVE THIS FILE. It is the only thing keeping us from another 2-hour setup.**

