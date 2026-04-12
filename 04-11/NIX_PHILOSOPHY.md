# Nix Philosophy - The Recipe is Remembered

> "Delete instance → Setup → Running → Optimized"
> 
> Shortest. Smoothest. The entire recipe is code.

## The Vision

```bash
# Old way:
# 1. Write 50-step setup doc
# 2. Forget to update it
# 3. Spend 2 hours debugging on new instance
# 4. Still not identical

# Nix way:
nix-shell --run spinup
# Exact same system. Every time.
```

## The Recipe Files

| File | Purpose | The Recipe Contains... |
|------|---------|----------------------|
| `flake.nix` | System definition | Packages, services, configs as code |
| `default.nix` | Pure environment | Exact dependency versions |
| `shell.nix` | Dev shell | Interactive environment |
| `spinup.sh` | Orchestration | The 8-phase setup process |
| `config/mts.conf` | Runtime config | Model, context, optimizations |

## Quick Start (The Shortest Path)

### Option 1: With Nix (Pure Reproducibility)

```bash
# One command. Entire system.
nix-shell https://github.com/stussysenik/private-local-inference/archive/main.tar.gz --run spinup

# Or with flakes:
nix run github:stussysenik/private-local-inference#spinup
```

### Option 2: Without Nix (Still Smooth)

```bash
# Download the recipe
curl -fsSL https://raw.githubusercontent.com/stussysenik/private-local-inference/main/04-11/spinup.sh | bash

# Or:
git clone --depth 1 https://github.com/stussysenik/private-local-inference.git
cd private-local-inference/04-11
./spinup.sh
```

## The 8-Phase Recipe

```
spinup
│
├── Phase 1: System      # Git, curl, nodejs, aria2
├── Phase 2: Tailscale   # Network, auth, tunnel  
├── Phase 3: Repo        # Code, mts CLI
├── Phase 4: Model       # Download GGUF
├── Phase 5: Build       # llama.cpp + CUDA
├── Phase 6: Start       # Inference server
├── Phase 7: Tunnel      # HTTPS via Tailscale
└── Phase 8: Verify      # Health checks
```

Total time: **~5-8 minutes** (mostly model download + build)

## Daily Workflow

```bash
# Morning: New instance (or same one)
spinup --model gemma-4-31B-q4

# Work all day...
mts status
mts logs -f

# Evening: Save and kill
dayturn backup
dayturn teardown
# [terminate instance]

# Next morning: Brand new instance, identical system
spinup --restore backup-20240101
```

## Changing Models (Adapting Daily)

```bash
# Today: Gemma
spinup --model gemma-4-31B-q4

# Tomorrow: Llama 70B
spinup --model llama-3-70B-q4

# Next week: Mixtral
spinup --model mixtral-8x7B-q4

# The recipe adapts. Same process, different result.
```

## What "The Recipe is Remembered" Means

### 1. Exact Versions

```nix
# In flake.nix - pinned forever
nodejs_20        # Not "latest node", but exact 20.x
cudaPackages.cudatoolkit  # Exact CUDA version
llama-cpp        # Built with exact flags
```

### 2. Build Flags as Code

```nix
llama-cpp.overrideAttrs {
  cmakeFlags = [
    "-DGGML_CUDA=ON"      # Always CUDA
    "-DGGML_CUDA_FA=ON"   # Always Flash Attention
    "-DCMAKE_BUILD_TYPE=Release"
  ];
}
```

### 3. Service Configuration

```nix
systemd.services.mts-swarm = {
  serviceConfig.ExecStart = ''
    llama-server 
      -m /mnt/data/models/gemma-4-31B-it-Q4_K_M.gguf
      --port 11434
      -c 262144
      --flash-attn on
      -cb
      -ub 1024
  '';
}
```

### 4. Environment Variables

```nix
shellHook = ''
  export LD_LIBRARY_PATH="${cuda}/lib:..."
  export CUDA_PATH="${cuda}"
'';
```

## Comparison: Traditional vs Nix

| Aspect | Traditional | Nix |
|--------|-------------|-----|
| **Setup time** | 2-4 hours | 5-8 minutes |
| **Reproducibility** | "Works on my machine" | Exact bit-for-bit |
| **Documentation** | Outdated README | The code IS the doc |
| **Dependencies** | apt install ... | Declared in .nix files |
| **Rollback** | Good luck | `git checkout` + rebuild |
| **Sharing** | Screen recordings | Share the flake |

## The NixOS Module (System-Wide)

For NixOS machines, the entire system is one config:

```nix
# /etc/nixos/configuration.nix
{ config, pkgs, ... }: {
  imports = [
    (builtins.fetchGit {
      url = "https://github.com/stussysenik/private-local-inference.git";
    } + "/04-11/flake.nix")
  ];
  
  services.mts-swarm = {
    enable = true;
    model = "/mnt/data/models/gemma-4-31B-it-Q4_K_M.gguf";
    contextSize = 262144;
    optimizations = {
      flashAttention = true;
      continuousBatching = true;
    };
  };
}
```

Then:
```bash
sudo nixos-rebuild switch
# Entire system configured declaratively
```

## Files as the Recipe

```
04-11/
├── flake.nix              ← "These exact packages"
├── default.nix            ← "This exact environment"  
├── shell.nix              ← "This dev shell"
├── spinup.sh              ← "This orchestration"
├── config/
│   └── mts.conf.example   ← "These settings"
├── dayturn.sh             ← "This backup/restore"
├── download-model.sh      ← "This model fetch"
└── bin/mts                ← "This CLI"

Together: The complete recipe for identical infrastructure.
```

## Philosophy in Practice

```bash
# You can literally delete everything and recreate:

# Terminal 1: Old instance
dayturn backup
sudo rm -rf / --no-preserve-root  # ☠️ DON'T ACTUALLY DO THIS
# [instance dies]

# Terminal 2: New instance
nix-shell --run spinup
# [identical system, 5 minutes later]

# That's the power of "the recipe is remembered"
```

## For Tomorrow's Reproducibility

Your instance will be deleted. But the recipe lives in git.

```bash
# On any new machine with Nix:
nix run github:stussysenik/private-local-inference#spinup

# Or without Nix:
curl ... | bash  # The spinup.sh recipe

# Result: Identical system. Every time.
```

---

**The infrastructure is ephemeral. The recipe is eternal.**
