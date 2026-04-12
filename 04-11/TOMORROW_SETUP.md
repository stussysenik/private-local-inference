# Tomorrow's Setup - The 5-Minute Rule

## The Promise

```bash
# On any new instance (A100, H100, RTX 6000, etc.):
nix develop && mts

# Total time: ~5 minutes
```

## Pre-Flight Checklist (Before Deleting This Instance)

```bash
# 1. Ensure everything is committed
cd ~/private-local-inference
git status  # Should be clean
git log --oneline -3  # Verify your commits

# 2. Backup local state (optional - configs are in git)
make backup
# Or manually:
# cp ~/.config/opencode/opencode.json ~/opencode-backup.json

# 3. Note your Tailscale IP for reference
tailscale ip -4

# 4. You're ready to delete!
```

## Tomorrow's Exact Steps

### Step 1: New Instance (Any GPU Provider)

```bash
# SSH into fresh instance
ssh ubuntu@your-new-instance
```

### Step 2: Install Nix (One-time)

```bash
# Install Nix package manager
curl -L https://nixos.org/nix/install | sh

# Reload shell
. ~/.nix-profile/etc/profile.d/nix.sh

# Enable flakes (required)
mkdir -p ~/.config/nix
echo "experimental-features = nix-command flakes" >> ~/.config/nix/nix.conf
```

### Step 3: Clone and Run (The Magic)

```bash
# Clone repo
git clone https://github.com/stussysenik/private-local-inference.git ~/mts-swarm
cd ~/mts-swarm/04-11

# The ONE command
nix develop

# Inside nix shell, start swarm
mts
```

**What happens:**
1. Nix downloads all dependencies (30s - cached after first time)
2. Downloads model if not present (2-3 min)
3. Builds llama.cpp if needed (2-3 min)
4. Starts inference server (10s)
5. Configures Tailscale (30s)

### Step 4: Use It

```bash
# Test local
curl http://127.0.0.1:11434/v1/models

# Get Tailscale URL
# Use: https://your-host.tailxxxx.ts.net/v1
```

## H100 Specific Setup

### H100 Differences

| Feature | A100/A6000 | H100 |
|---------|-----------|------|
| VRAM | 48-80GB | 80GB |
| Architecture | sm_80 | sm_90 |
| CUDA | 11.8+ | 12.0+ |
| Optimal Cache | q8_0 | fp16 |
| Max Context | 262K | 512K+ |

### H100 Optimized Command

```bash
# In nix shell, before running mts:
export MTS_CTX=524288        # 512K context
export MTS_CACHE=fp16        # Full precision (H100 has 80GB)
export MTS_UBATCH=2048       # Larger batches
export MTS_MODEL=gemma-4-31B # Or even larger model

# Then start
mts
```

### H100 Compatibility Check

```bash
# Check if Nix flake supports H100
make h100
# Or:
nvidia-smi  # Should show "H100"
nvcc --version  # Should be 12.x
```

## Troubleshooting Tomorrow

### "nix: command not found"
```bash
# Nix not in PATH
. ~/.nix-profile/etc/profile.d/nix.sh
# Or logout/login
```

### "No GPU detected"
```bash
# Check drivers
nvidia-smi

# If missing, install:
# Ubuntu: sudo apt install nvidia-driver-535 nvidia-utils-535
# Then reboot
```

### "Model download slow"
```bash
# Install aria2 for faster downloads
sudo apt install aria2

# Or use smaller model first
MTS_MODEL=gemma-4-27B mts up
```

### "Tailscale auth fails"
```bash
# Manual auth
sudo tailscale up
# Follow browser auth
```

## Multi-Language Automation

We've prepared automation in multiple languages:

### Shell (Default)
```bash
make up
make status
make down
```

### Ruby (Complex DevOps)
```bash
# If Ruby installed
make rake-setup
make rake-deploy REMOTE_HOST=xxx
make rake-benchmark
```

### Lua (Fast, Zero Deps)
```bash
# If Lua installed (apt install lua5.4)
make lua-status
make lua-deploy 100.68.73.37
```

### Nix (Pure)
```bash
make nix          # Enter shell
make nix-run      # One-shot
make nix-update   # Update packages
```

Pick what you know best.

## The 5-Minute Guarantee

If it takes longer than 5 minutes:
1. Model download is slow → Use `MTS_MODEL=gemma-4-27B` (smaller)
2. Build is slow → It's cached after first time
3. Tailscale auth → Manual: `sudo tailscale up`

## Research: NixOS for Headless Power

### Why NixOS?
- **Declarative**: Entire system in one file
- **Atomic updates**: Rollback if broken
- **Reproducible**: Same config = same system
- **Headless**: Perfect for GPU servers

### NixOS Configuration Example

```nix
# /etc/nixos/configuration.nix
{ config, pkgs, ... }: {
  imports = [ ./hardware-configuration.nix ];
  
  # Boot
  boot.loader.systemd-boot.enable = true;
  
  # GPU
  services.xserver.videoDrivers = [ "nvidia" ];
  hardware.nvidia.package = config.boot.kernelPackages.nvidiaPackages.production;
  
  # MTS Swarm
  services.mts-swarm = {
    enable = true;
    model = "/mnt/data/models/gemma-4-31B-it-Q4_K_M.gguf";
    contextSize = 262144;
  };
  
  # Tailscale
  services.tailscale.enable = true;
  
  # SSH
  services.openssh.enable = true;
}
```

### Deploy NixOS to H100

```bash
# Build config locally, deploy remotely
nixos-rebuild switch --target-host root@h100-server --flake .#h100

# Entire system configured in one command!
```

### Next Steps for NixOS Research

1. **Test NixOS image** on existing instance (dual boot or VM)
2. **Create hardware-config** for H100: `nixos-generate-config`
3. **Deploy remotely**: `nixos-anywhere` tool
4. **CI/CD**: GitHub Actions builds NixOS closure, deploys on push

## Summary

Tomorrow:
```bash
# 1. SSH to new instance
ssh ubuntu@new-instance

# 2. One-time Nix install (30s)
curl -L https://nixos.org/nix/install | sh && . ~/.nix-profile/etc/profile.d/nix.sh

# 3. Clone (10s)
git clone https://github.com/stussysenik/private-local-inference.git ~/mts-swarm

# 4. The magic (5 min)
cd ~/mts-swarm/04-11 && nix develop && mts

# Done! Same system, any GPU.
```

**Ready to delete this instance?** Yes. Everything is in git. 🚀
