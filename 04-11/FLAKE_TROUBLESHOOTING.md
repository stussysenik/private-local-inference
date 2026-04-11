# MTS Inference Swarm - Troubleshooting Guide

> **Date:** 2026-04-11  
> **Context:** Fixes applied to `flake.nix` for production deployment on A100  
> **Status:** RESOLVED - All critical bugs fixed and documented

---

## Quick Reference: Fixed Bugs

| Bug | Error Message | Root Cause | Fix Location |
|-----|---------------|------------|--------------|
| #1 | `error: unrecognised flag '-m'` | Args appended to nix-shell instead of inside `--run` | `flake.nix:189-199` |
| #2 | `libcudart.so.12: cannot open shared object file` | CUDA runtime not in LD_LIBRARY_PATH in nix-shell env | `flake.nix:192-195` |
| #3 | `unfree license 'cuda-merged', refusing to evaluate` | Nix blocks proprietary packages by default | `flake.nix:14-17, 199` |

---

## Bug #1: Flag Parsing Error

### Symptoms
```
error: unrecognised flag '-m'
Try 'nix-shell --help' for more information.
```

### Root Cause Analysis
When using `nix-shell --run`, any arguments appended after the closing quote are interpreted as flags to `nix-shell` itself, not to the command inside `--run`.

**INCORRECT:**
```bash
SERVER_CMD="nix-shell -p cudatoolkit --run './llama-server'"
$SERVER_CMD -m model.gguf --port 11434  # -m goes to nix-shell!
```

**CORRECT:**
```bash
# All arguments must be INSIDE the --run string
nix-shell -p cudatoolkit --run "./llama-server -m model.gguf --port 11434"
```

### Implementation in flake.nix
```nix
# Lines 189-199
if [ "$USE_NIX_SHELL" -eq 1 ]; then
  # Generate wrapper script with all args embedded
  cat > /tmp/mts-swarm/run-server.sh << EOF
#!/bin/bash
export LD_LIBRARY_PATH="..."
exec $SERVER_BIN -m '$MODEL_FILE' --port ${toString modelConfig.port} ...
EOF
  chmod +x /tmp/mts-swarm/run-server.sh
  nix-shell -p cudatoolkit ... --run '/tmp/mts-swarm/run-server.sh'
```

---

## Bug #2: CUDA Runtime Library Not Found

### Symptoms
```
./llama.cpp/build/bin/llama-server: error while loading shared libraries: 
libcudart.so.12: cannot open shared object file: No such file or directory
```

### Root Cause Analysis
`nix-shell` creates an isolated environment. While it provides the CUDA toolkit packages, the `LD_LIBRARY_PATH` environment variable is not automatically configured to include the CUDA runtime libraries. The binary `llama-server` was compiled against CUDA 12.x and needs `libcudart.so.12` at runtime.

### Solution Strategy

**Option A (Discarded):** Set `LD_LIBRARY_PATH` inside the `--run` string dynamically  
**Problem:** Complex escaping, runtime discovery fragile

**Option B (Selected):** Use Nix interpolation to bake the store path at build time  
**Advantage:** Deterministic, reproducible, no runtime discovery

### Implementation in flake.nix
```nix
# Lines 192-195
# ${pkgs.cudaPackages.cuda_cudart} resolves at build time to:
# /nix/store/bc22kgf90sy0av138fbnbanxx0iaw3ar-cuda12.9-cuda_cudart-12.9.79
CUDA_LIB="${pkgs.cudaPackages.cuda_cudart}/lib"
export LD_LIBRARY_PATH="/run/opengl-driver/lib:$CUDA_LIB''${LD_LIBRARY_PATH:+:\$LD_LIBRARY_PATH}"
```

### Key Points
- `/run/opengl-driver/lib` - Host GPU driver libraries (required for libcuda.so)
- `${pkgs.cudaPackages.cuda_cudart}/lib` - CUDA runtime (libcudart.so.12)
- Double escaping `''${...}` needed for Nix string interpolation within shell heredoc

---

## Bug #3: Unfree License Evaluation

### Symptoms
```
error: Package 'cuda-merged' in ... has an unfree license ('cuda-merged'), 
refusing to evaluate.
```

### Root Cause Analysis
Nix has a strict policy on proprietary software. CUDA toolkit is NVIDIA proprietary (unfree) and requires explicit opt-in to install.

### Two-Level Fix Required

**Level 1: Flake Configuration** (lines 14-17)
```nix
pkgs = import nixpkgs {
  inherit system;
  config = {
    allowUnfree = true;        # Allow unfree packages in flake
    cudaSupport = true;        # Enable CUDA support
  };
};
```

**Level 2: Runtime Environment** (line 199)
```bash
# Prepend to nix-shell invocation
NIXPKGS_ALLOW_UNFREE=1 nix-shell -p cudatoolkit ...
```

Both are required:
- `config.allowUnfree = true` - For Nix expression evaluation
- `NIXPKGS_ALLOW_UNFREE=1` - For runtime nix-shell invocations

---

## Architecture Deep Dive

### Why Wrapper Script Pattern?

The wrapper script pattern (`/tmp/mts-swarm/run-server.sh`) was chosen over inline `--run` for several reasons:

1. **Readability:** Multi-line shell commands are easier to maintain
2. **Debugging:** Can inspect the generated script with `cat /tmp/mts-swarm/run-server.sh`
3. **Escaping:** Avoids complex Nix string escaping for shell variables
4. **Portability:** Script can be modified without rebuilding the flake

### CUDA Library Resolution Path

```
┌─────────────────────────────────────────────────────────────────────┐
│  llama-server binary                                                │
│      │                                                              │
│      ▼                                                              │
│  Dynamic linker looks for:                                          │
│  - libcudart.so.12  ──►  /nix/store/...-cuda_cudart-12.9.79/lib/    │
│  - libcuda.so       ──►  /run/opengl-driver/lib/                    │
│  - Other CUDA libs  ──►  (via /run/opengl-driver/lib)               │
└─────────────────────────────────────────────────────────────────────┘
```

### Process Architecture

```
nix run .#remote
    │
    ├─► bash (wrapper script)
    │   │
    │   ├─► nix-shell -p cudatoolkit linuxPackages.nvidia_x11
    │   │       │
    │   │       └─► bash /tmp/mts-swarm/run-server.sh
    │   │               │
    │   │               └─► ./llama-server -m model.gguf ...
    │   │                       [CUDA libraries now in LD_LIBRARY_PATH]
    │   │
    │   └─► rathole /tmp/mts-swarm/rathole-server.toml
    │           [Tunnel waiting for client connections]
    │
    └─► Health check loop (every 5s)
```

---

## Testing Checklist

Before declaring the system operational, verify:

- [ ] `nix flake check` passes without errors
- [ ] Generated script contains correct store paths:
  ```bash
  nix build .#mts-remote --no-link --print-out-paths
  cat /nix/store/...-mts-remote/bin/mts-remote | grep -A5 "CUDA_LIB"
  ```
- [ ] CUDA library path exists:
  ```bash
  ls ${pkgs.cudaPackages.cuda_cudart}/lib/libcudart.so.12
  ```
- [ ] Inference server starts without library errors:
  ```bash
  tail -f /tmp/mts-swarm/inference.log
  # Should see: "HTTP server listening on port 11434"
  ```
- [ ] API responds to health check:
  ```bash
  curl http://localhost:11434/v1/models
  ```

---

## Migration Notes: From Development to Production

| Aspect | Development | Production |
|--------|-------------|------------|
| Environment | Manual nix-shell | Automated flake |
| CUDA Setup | Ad-hoc LD_LIBRARY_PATH | Baked-in store paths |
| Error Handling | Fail fast | Retry with logging |
| Monitoring | Manual ps/tail | Health check loop |
| Tunnel | SSH port forward | rathole + Tailscale |

---

## Future Improvements

1. **Rust TUI Dashboard:** Use `ratatui` for real-time GPU/VRAM/throughput metrics
2. **mistral.rs Migration:** Monitor for v2.0 with mature GGUF support
3. **NixOS Module:** Convert flake to full NixOS module for declarative service
4. **Binary Cache:** Push CUDA deps to cachix to avoid rebuilds

---

## References

- [Nix Pills: Nix Store Paths](https://nixos.org/guides/nix-pills/nix-store-paths)
- [Nixpkgs CUDA Documentation](https://nixos.org/manual/nixpkgs/stable/#cuda)
- [llama.cpp Server Documentation](https://github.com/ggerganov/llama.cpp/blob/master/examples/server/README.md)
- [rathole Configuration](https://github.com/rapiz1/rathole/blob/main/docs/configuration.md)
