# 🔥 MTS Swarm: 30-Second Quickstart

## The Three Commands

```bash
# ═══════════════════════════════════════════════════════════════
# 1️⃣ REMOTE (GPU Server) - Run this on your A100/H100 machine
# ═══════════════════════════════════════════════════════════════
nix run .#remote

# Then get your Tailscale IP:
tailscale ip -4
# → 100.x.x.x (write this down!)


# ═══════════════════════════════════════════════════════════════
# 2️⃣ LOCAL (Your Laptop) - Run this on your local machine  
# ═══════════════════════════════════════════════════════════════
nix run .#local -- 100.x.x.x  # Use the IP from step 1


# ═══════════════════════════════════════════════════════════════
# 3️⃣ USE (Any HTTP Client) - Localhost now connects to remote!
# ═══════════════════════════════════════════════════════════════
curl http://localhost:11434/v1/models
curl http://localhost:11434/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{"model":"gemma-4-31b-it","messages":[{"role":"user","content":"Hello!"}]}'
```

---

## What's Happening?

```
Your App → localhost:11434 → rathole client → Tailscale → rathole server → llama.cpp → Gemma 4 31B
```

**All you need to remember:**
- **Remote**: `nix run .#remote` (starts the inference server)
- **Local**: `nix run .#local -- <ip>` (connects to it)
- **API**: `http://localhost:11434/v1` (OpenAI-compatible)

---

## Prerequisites Check (One Time)

```bash
# On GPU Server:
nvidia-smi                    # ✓ CUDA working?
tailscale ip -4              # ✓ Tailscale connected?
ls /mnt/data/models/*.gguf   # ✓ Model downloaded?

# On Local Machine:
tailscale status             # ✓ Connected to same tailnet?
```

---

## To Stop

- **Press Ctrl+C** on either side
- Both scripts clean up automatically
- No orphaned processes

---

That's it! 🎉
