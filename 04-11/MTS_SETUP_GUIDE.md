# MTS Swarm: Complete NixOS Setup Guide

**One-command inference with Gemma 4 31B using Agent-Skills workflow.**

---

## 🎯 Three Simple Commands

```bash
# 1. REMOTE SERVER (GPU Node) - Run once on your GPU server
nix run .#remote

# 2. LOCAL CLIENT (Your Machine) - Run on your laptop/workstation
nix run .#local -- <remote_tailscale_ip>

# 3. USE INFERENCE - Your local apps can now use http://localhost:11434
```

---

## 📋 Prerequisites

### Remote Server (GPU Node)
- **NixOS** or **Nix** package manager installed
- **NVIDIA GPU** with 24GB+ VRAM (Gemma 4 31B Q4 needs ~20GB)
- **CUDA** drivers installed
- **Tailscale** (optional but recommended)

### Local Machine
- **Nix** package manager
- **Tailscale** (to connect to remote securely)

---

## 🚀 Quick Start

### Step 1: Prepare Remote Server

```bash
# SSH into your GPU server
ssh user@gpu-server

# Clone or navigate to the project
cd /home/ubuntu/private-local-inference/04-11

# Download the model (if not already present)
huggingface-cli download bartowski/google_gemma-4-31b-it-GGUF \
  --include "gemma-4-31b-it-Q4_K_M.gguf" \
  --local-dir /mnt/data/models

# Run the remote inference server
nix run .#remote
```

**What this does:**
1. ✅ Verifies GPU and CUDA
2. ✅ Checks for the model
3. ✅ Builds rathole tunnel config
4. ✅ Starts llama.cpp server with Gemma 4
5. ✅ Exposes via Tailscale on port 11435
6. ✅ Waits for Ctrl+C to shutdown gracefully

### Step 2: Connect From Local Machine

```bash
# On your local machine, get the remote Tailscale IP
# (Run this on the remote server)
tailscale ip -4
# Output: 100.x.x.x

# Now on your local machine:
nix run .#local -- 100.x.x.x
```

**What this does:**
1. ✅ Creates rathole client config
2. ✅ Tests connectivity to remote
3. ✅ Establishes secure tunnel
4. ✅ Health checks the inference endpoint
5. ✅ Keeps connection alive until Ctrl+C

### Step 3: Use Inference

Your local applications can now use:
```
http://localhost:11434/v1
```

**Test it:**
```bash
# List models
curl http://localhost:11434/v1/models

# Simple completion
curl http://localhost:11434/v1/completions \
  -H "Content-Type: application/json" \
  -d '{
    "model": "gemma-4-31b-it",
    "prompt": "The capital of France is",
    "max_tokens": 10
  }'

# Chat completion
curl http://localhost:11434/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{
    "model": "gemma-4-31b-it",
    "messages": [{"role": "user", "content": "Hello!"}]
  }'
```

---

## 🏗️ Architecture

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                           MTS SWARM ARCHITECTURE                            │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                             │
│  LOCAL MACHINE                    TAILSCALE MESH              GPU SERVER    │
│  ┌─────────────────┐             ┌─────────────┐            ┌──────────────┐│
│  │                 │◄───────────►│             │◄──────────►│              ││
│  │  Your Apps      │  WireGuard  │  Magic NAT  │  WireGuard │  llama.cpp   ││
│  │  (Cursor, etc)  │             │             │            │  + Gemma 4   ││
│  │       │         │             │             │            │       │      ││
│  │  localhost      │             │             │            │  :11434      ││
│  │     :11434      │             │             │            │       │      ││
│  │       │         │             │             │            │  rathole     ││
│  │   rathole ──────┼────────────►│────────────►├────────────►  server      ││
│  │   (client)      │             │             │            │       │      ││
│  │                 │             │             │            │  :11435 ◄────┤├─ Your Tailscale IP
│  └─────────────────┘             └─────────────┘            └──────────────┘│
│                                                                             │
│  Access: curl http://localhost:11434/v1/chat/completions                    │
│                                                                             │
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## 🔧 Configuration

### Environment Variables

**Remote Server:**
| Variable | Default | Description |
|----------|---------|-------------|
| `MODEL_DIR` | `/mnt/data/models` | Where models are stored |
| `MODEL_NAME` | `gemma-4-31b-it-Q4_K_M.gguf` | Model filename |
| `INFERENCE_PORT` | `11434` | Local inference port |
| `TUNNEL_PORT` | `11435` | Public tunnel port |
| `CTX_SIZE` | `262144` | Context window size (256K) |
| `MTS_TOKEN` | auto-generated | Auth token for tunnel |

**Local Client:**
| Variable | Default | Description |
|----------|---------|-------------|
| `MTS_TOKEN` | `mts_secret_token` | Must match remote |
| `LOCAL_PORT` | `11434` | Local bind port |

### Example with Custom Config

```bash
# Remote
export MODEL_DIR=/data/models
export MODEL_NAME=my-custom-model.gguf
export MTS_TOKEN=my_secret_token
nix run .#remote

# Local
export MTS_TOKEN=my_secret_token
export LOCAL_PORT=8080
nix run .#local -- 100.x.x.x 11435
```

---

## 🧠 Agent-Skills Applied

This setup implements the [agent-skills](https://github.com/addyosmani/agent-skills) production workflow:

### 1. SPEC Phase (`spec-driven-development`)
```bash
# Verifies before building:
✓ GPU memory check (24GB minimum)
✓ NVIDIA drivers detected
✓ Nix package manager available
✓ Model file exists
✓ Tailscale connectivity
```

### 2. BUILD Phase (`incremental-implementation`)
```bash
# Thin vertical slices:
1. Create working directory
2. Generate rathole config
3. Download model (if needed)
4. Build llama.cpp (if needed)
# Each step verified before next
```

### 3. VERIFY Phase (`debugging-and-error-recovery`)
```bash
# 5-step triage on failure:
1. Reproduce: Check process status
2. Localize: Check specific logs
3. Reduce: Isolate failing component
4. Fix: Auto-restart (up to 3 times)
5. Guard: Health check loop
```

### 4. SHIP Phase (`shipping-and-launch`)
```bash
# Pre-launch checklist:
✓ All components verified
✓ Tunnel established
✓ Health endpoint responding
✓ Graceful shutdown trap set
✓ Logs streaming to /tmp/mts-swarm/
```

---

## 🛠️ Troubleshooting

### "NVIDIA drivers not detected"
```bash
# Check if nvidia-smi works
nvidia-smi

# If not, install CUDA drivers on NixOS:
nix-shell -p cudatoolkit linuxPackages.nvidia_x11
```

### "Model file not found"
```bash
# Download the model manually:
huggingface-cli download bartowski/google_gemma-4-31b-it-GGUF \
  --include "gemma-4-31b-it-Q4_K_M.gguf" \
  --local-dir /mnt/data/models

# Or set custom path:
export MODEL_DIR=/path/to/models
export MODEL_NAME=your-model.gguf
```

### "Port already in use"
```bash
# Find and kill process using port 11434
lsof -ti:11434 | xargs kill -9

# Or use different port:
export LOCAL_PORT=8080
```

### "Tunnel process died"
```bash
# Check connectivity
ping <remote_ip>
tailscale ping <remote_ip>

# Check logs
tail -f /tmp/mts-swarm/rathole-client.log
```

### "Connection refused on inference"
```bash
# Inference may still be warming up
# Wait 15-30 seconds after remote starts

# Check inference logs on remote
tail -f /tmp/mts-swarm/inference.log
```

---

## 📦 Alternative: Direct Script Usage

If you prefer not to use `nix run`:

```bash
# Make scripts executable
chmod +x scripts/*.sh

# Remote
./scripts/mts-remote.sh

# Local
./scripts/mts-local.sh <remote_ip>
```

---

## 🔐 Security Notes

- **MTS_TOKEN**: Change from default for production use
- **Tailscale**: Provides encrypted mesh networking
- **Rathole**: Adds authentication layer to tunnel
- **Firewall**: Only port 11435 exposed (not 11434 directly)

---

## 📊 Performance

**Gemma 4 31B Q4_K_M on A100 40GB:**
- Context: 256K tokens
- Throughput: ~40-60 tokens/sec
- Memory: ~20GB VRAM
- Latency: <100ms TTFT

**Requirements:**
- GPU: 24GB+ VRAM recommended
- RAM: 32GB+ system RAM
- Network: Stable connection for tailscale

---

## 🎓 Advanced Usage

### Build llama.cpp Manually
```bash
cd llama.cpp
mkdir -p build && cd build
cmake .. -DLLAMA_CUDA=ON
cmake --build . --config Release -j$(nproc)
```

### Custom Model Config
Edit `flake.nix`:
```nix
modelConfig = {
  name = "your-model-name";
  quant = "Q8_0";
  ctx = 131072;  # 128K context
  port = 11434;
  tunnelPort = 11435;
};
```

### Docker Alternative
```bash
# Remote
docker run --gpus all -p 11435:11435 \
  -v /mnt/data/models:/models \
  ghcr.io/ggerganov/llama.cpp:server-cuda \
  -m /models/gemma-4-31b-it-Q4_K_M.gguf \
  --port 11434 -c 262144 -ngl 99
```

---

## 📚 References

- [Agent Skills](https://github.com/addyosmani/agent-skills) - Production engineering workflows
- [llama.cpp](https://github.com/ggerganov/llama.cpp) - Inference engine
- [Rathole](https://github.com/rapiz1/rathole) - Rust tunnel tool
- [Tailscale](https://tailscale.com) - Mesh networking
- [Gemma 4](https://ai.google.dev/gemma) - Google's open models

---

## ✅ Success Checklist

Before you start:
- [ ] Nix installed on both machines
- [ ] Tailscale authenticated on both machines
- [ ] Model downloaded to remote server
- [ ] GPU with 24GB+ VRAM on remote
- [ ] CUDA drivers working (`nvidia-smi`)

After running remote:
- [ ] "MTS REMOTE IS HOT" banner shown
- [ ] Tailscale IP displayed
- [ ] Logs streaming to `/tmp/mts-swarm/`

After running local:
- [ ] "CONNECTION ESTABLISHED" banner shown
- [ ] Health check passed
- [ ] `curl localhost:11434/v1/models` returns model list

---

**Happy Inferencing! 🔥🤖**
