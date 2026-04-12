# 🔥 MTS Swarm: 30-Second Quickstart

## The Three Commands

```bash
# ═══════════════════════════════════════════════════════════════
# 1️⃣ REMOTE (GPU Server) - Run this on your A100/H100 machine
# ═══════════════════════════════════════════════════════════════
./remote_mts.sh

# Tailscale HTTPS is automatically configured!
# → https://<your-hostname>.ts.net (secure, encrypted)


# ═══════════════════════════════════════════════════════════════
# 2️⃣ LOCAL (Your Laptop) - Run this on your local machine  
# ═══════════════════════════════════════════════════════════════
# Option A: Auto-discover remote host
./local_mts.sh

# Option B: Specify remote IP
./local_mts.sh 100.x.x.x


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

### Architecture
```
Your App → localhost:11434 → rathole client → Tailscale → rathole server → llama.cpp → Gemma 4 31B
                                     ↓
                          Automatic HTTPS (Tailscale Serve)
                                     ↓
                    https://instance-xxx.tailxxx.ts.net
```

### Tailscale Integration (Mandatory)
Tailscale is now a **required** component that provides:
- 🔒 **Automatic HTTPS** - Valid TLS certificates
- 🌐 **Mesh Networking** - Secure peer-to-peer connections
- 📝 **MagicDNS** - Human-readable hostnames
- 🛡️ **Zero Trust** - No exposed public ports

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

## Secure HTTPS Access (Recommended)

Once `remote_mts.sh` is running, access your inference server securely:

```bash
# From any device in your tailnet:
curl https://instance-ub49m4fo-main.tail746f06.ts.net/v1/models

# In Cursor/Aider/OpenWebUI:
# Base URL: https://instance-ub49m4fo-main.tail746f06.ts.net/v1
# API Key: founder-mode-unlocked
```

---

## To Stop

- **Press Ctrl+C** on either side
- Both scripts clean up automatically
- No orphaned processes

---

## Troubleshooting

### Check System Status
```bash
./mts-status.sh
```

### Run Unit Tests
```bash
./tests/mts-test.sh
```

### Verify Tailscale
```bash
tailscale --socket=/tmp/tailscaled.sock status
tailscale --socket=/tmp/tailscaled.sock serve status
```

---

That's it! 🎉
