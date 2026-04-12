# MTS Swarm - Ephemeral AI Inference

> **Delete instance → Setup → Running → Optimized**  
> The entire recipe is remembered.

```bash
# One command. Entire system. ~5 minutes.
nix-shell --run spinup

# Or without Nix:
./spinup.sh
```

## What is This?

MTS (Model Training/Inference Swarm) is a **reproducible, ephemeral AI inference infrastructure**. 

Designed for the reality that:
- Instances are temporary
- Models change daily  
- Setup should be instant
- The recipe must be remembered

## The One-Command Experience

```bash
# Fresh instance → Working system
spinup

# Different model? Same command.
spinup --model llama-3-70B-q4

# Restore from yesterday?
spinup --restore backup-20240101
```

## Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                     YOUR DEVICE                              │
│  (Cursor, OpenCode, Pi, any OpenAI-compatible client)       │
└──────────────────┬──────────────────────────────────────────┘
                   │ HTTPS
                   ▼
┌─────────────────────────────────────────────────────────────┐
│                  TAILSCALE TUNNEL                            │
│         (WireGuard, automatic TLS, tailnet only)            │
└──────────────────┬──────────────────────────────────────────┘
                   │
                   ▼
┌─────────────────────────────────────────────────────────────┐
│                LLAMA.CPP SERVER                              │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────────────┐ │
│  │  Flash Attn │  │ Cont. Batch │  │  KV Cache q8_0      │ │
│  └─────────────┘  └─────────────┘  └─────────────────────┘ │
│                    NVIDIA GPU (CUDA)                         │
└─────────────────────────────────────────────────────────────┘
```

## Quick Start

### Prerequisites
- NVIDIA GPU (A100, H100, RTX 6000 Ada, etc.)
- CUDA drivers installed
- Tailscale account (free)

### 1. Spin Up (One Command)

```bash
# Clone and enter
git clone https://github.com/stussysenik/private-local-inference.git
cd private-local-inference/04-11

# The magic command
./spinup.sh

# Or with Nix (pure reproducibility)
nix-shell --run spinup
```

This runs 8 phases automatically:
1. **System** - Install git, curl, nodejs
2. **Tailscale** - Network authentication
3. **Repository** - Get code and CLI tools
4. **Model** - Download GGUF (default: gemma-4-31B-q4)
5. **Build** - Compile llama.cpp with CUDA
6. **Start** - Launch inference server
7. **Tunnel** - Configure Tailscale HTTPS
8. **Verify** - Health checks

### 2. Connect Your Client

After spinup completes, you'll see:
```
✓ Swarm is live: https://your-host.tailxxxx.ts.net
```

Use this URL in any OpenAI-compatible client:
- **Base URL**: `https://your-host.tailxxxx.ts.net/v1`
- **API Key**: Any string (e.g., `founder-mode`)
- **Model**: The GGUF filename (e.g., `gemma-4-31B-it-Q4_K_M.gguf`)

### 3. Daily Operations

```bash
# Check health
mts status

# Stream logs  
mts logs -f

# Diagnose issues
mts doctor

# Setup agent search
mts search --brave-api-key YOUR_KEY
```

### 4. Change Model (Adapting Daily)

```bash
# Download different model
download-model llama-3-70B-q4

# Edit config to use it
vim config/mts.conf

# Restart with new model
mts down && mts up
```

### 5. Tear Down (When Done)

```bash
# Save state
dayturn backup

# Clean shutdown  
dayturn teardown

# [terminate instance]
```

Tomorrow on a new instance:
```bash
spinup --restore backup-20240101
```

## Commands Reference

### `spinup` - One Command to Rule Them All
```bash
spinup                      # Full setup
spinup --model gemma-4      # Specific model
spinup --restore backup     # Restore state
```

### `mts` - Swarm Control
```bash
mts up              # Start swarm
mts down            # Stop swarm
mts status          # Health check
mts status --watch  # Live monitoring
mts logs -f         # Stream logs
mts doctor          # Diagnose
mts tunnel          # Show Tailscale status
mts search          # Setup agent search
```

### `dayturn` - Ephemeral Workflow
```bash
dayturn init        # First-time setup
dayturn backup      # Save state
dayturn restore     # Restore state
dayturn verify      # Check system
dayturn teardown    # Clean shutdown
```

### `download-model` - Model Management
```bash
download-model gemma-4-31B-q4
download-model llama-3-70B-q4
download-model <url>    # Direct URL
```

## The Recipe Files

| File | Purpose |
|------|---------|
| `flake.nix` | Nix system definition |
| `default.nix` | Pure Nix environment |
| `shell.nix` | Dev shell |
| `spinup.sh` | The 8-phase orchestration |
| `config/mts.conf` | Runtime configuration |
| `dayturn.sh` | Backup/restore workflow |
| `download-model.sh` | Model fetcher |
| `bin/mts` | CLI controller |

## Philosophy: The Recipe is Remembered

**Traditional approach:**
- Write 50-step setup doc
- Forget to update it
- Spend 2 hours debugging
- Still not identical

**Nix approach:**
```bash
nix-shell --run spinup
# Exact same system. Every time.
```

The entire infrastructure is **code**:
- Exact package versions
- Build flags as configuration
- Service definitions
- Environment variables

Delete the instance. Create new one. Run command. Identical system.

## Documentation

- **[NIX_PHILOSOPHY.md](NIX_PHILOSOPHY.md)** - Why Nix matters
- **[OPERATIONS.md](OPERATIONS.md)** - Complete operations guide
- **[DAYTURN_QUICKREF.md](DAYTURN_QUICKREF.md)** - 5-minute migration
- **[AGENT_SEARCH_SETUP.md](AGENT_SEARCH_SETUP.md)** - Internet search for agents

## Environment Variables

```bash
SPINUP_MODEL=gemma-4-31B-q4    # Default model
SPINUP_CTX=262144              # Context size
SPINUP_FLASH_ATTN=true         # Flash attention
SPINUP_CB=true                 # Continuous batching
BRAVE_API_KEY=xxx              # Search API key
```

## Make Targets

```bash
make build              # Build llama.cpp
make install            # Install to ~/.local/bin
make test               # Run tests
make up/down/logs       # Runtime shortcuts
make dayturn-backup     # Save state
```

## Supported Models

Preset downloads available:
- `gemma-4-31B-q4` - Gemma 4 31B Q4_K_M (~18GB)
- `gemma-4-27B-q4` - Gemma 4 27B Q4_K_M (~16GB)  
- `llama-3-70B-q4` - Llama 3 70B Q4_K_M (~40GB)
- `mixtral-8x7B-q4` - Mixtral 8x7B Q4_K_M (~28GB)

Or any GGUF URL:
```bash
download-model https://example.com/model.gguf
```

## Troubleshooting

**"spinup: command not found"**
```bash
./spinup.sh
# Or: nix-shell --run spinup
```

**"No GPU detected"**
- Check: `nvidia-smi`
- Ensure CUDA drivers installed
- Verify GPU has enough VRAM

**"Tailscale not connecting"**
```bash
sudo tailscale up
# Follow auth prompts
```

**"Model download slow"**
```bash
# Install aria2 for faster downloads
sudo apt install aria2
```

## Advanced: NixOS Module

For NixOS machines, declare the entire system:

```nix
# /etc/nixos/configuration.nix
services.mts-swarm = {
  enable = true;
  model = "/mnt/data/models/gemma-4-31B-it-Q4_K_M.gguf";
  contextSize = 262144;
  optimizations = {
    flashAttention = true;
    continuousBatching = true;
  };
};
```

```bash
sudo nixos-rebuild switch
# Entire system configured declaratively
```

## License

MIT - The recipe is free to use, modify, and share.

---

**The infrastructure is ephemeral. The recipe is eternal.**

Delete. Spin up. Exact same system. Every time.
