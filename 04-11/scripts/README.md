# MTS Swarm: Scripts

One-command scripts for running remote inference with Gemma 4 31B via NixOS.

## Quick Start

### 1. Remote Server (GPU Node)

```bash
# Using Nix Flake (Recommended)
nix run .#remote

# Or run the script directly
./scripts/mts-remote.sh
```

### 2. Local Client (Your Machine)

```bash
# Using Nix Flake
nix run .#local -- <remote_tailscale_ip>

# Or run the script directly
./scripts/mts-local.sh <remote_tailscale_ip>
```

## Agent-Skills Applied

These scripts follow the [agent-skills](https://github.com/addyosmani/agent-skills) workflow:

| Phase | Skill | Applied In |
|-------|-------|------------|
| **SPEC** | spec-driven-development | Prerequisite validation, GPU memory checks |
| **BUILD** | incremental-implementation | Thin vertical slices with verification gates |
| **VERIFY** | debugging-and-error-recovery | 5-step triage, health checks, auto-restart |
| **SHIP** | shipping-and-launch | Pre-launch checklist, graceful shutdown |

## Configuration

### Environment Variables

**Remote:**
```bash
export MODEL_NAME="gemma-4-31b-it-Q4_K_M.gguf"
export MODEL_DIR="/mnt/data/models"
export INFERENCE_PORT=11434
export TUNNEL_PORT=11435
export CTX_SIZE=262144
export MTS_TOKEN="your_secret_token"
```

**Local:**
```bash
export MTS_TOKEN="your_secret_token"
export LOCAL_PORT=11434
```

### Model Download

```bash
# Download Gemma 4 31B Q4_K_M
huggingface-cli download bartowski/google_gemma-4-31b-it-GGUF \
    --include "gemma-4-31b-it-Q4_K_M.gguf" \
    --local-dir /mnt/data/models
```

## Troubleshooting

### Remote: "NVIDIA drivers not detected"
- Ensure CUDA drivers are installed: `nvidia-smi`
- Check Docker/GPU runtime if using containers

### Local: "Port already in use"
- Script will detect and offer to kill existing process
- Or manually: `lsof -ti:11434 | xargs kill`

### Connection: "Tunnel process died"
- Check remote is running: `tailscale ping <remote_ip>`
- Verify token matches on both sides
- Check logs: `tail -f /tmp/mts-swarm/*.log`

## Architecture

```
┌─────────────────┐         ┌──────────────────┐         ┌─────────────────┐
│   LOCAL CLIENT  │◄────────►│   TAILSCALE MESH │◄────────►│  REMOTE SERVER  │
│                 │  WireGuard              WireGuard                 │
│  mts-local.sh   │         │                  │         │  mts-remote.sh  │
│       │         │         │                  │         │       │         │
│   rathole ──────┼─────────┼──► rathole ──────┼────────►│       │         │
│  (client)       │         │    (server)      │         │  mistral.rs     │
│       │         │         │       │          │         │       │         │
│  localhost:11434│         │   :11435         │         │  :11434         │
│       │         │         │       │          │         │       │         │
│   Your Apps     │         │                  │         │   Gemma 4 31B   │
└─────────────────┘         └──────────────────┘         └─────────────────┘
```
