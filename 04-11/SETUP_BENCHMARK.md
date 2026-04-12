# Setup Time Benchmarks

## Current Setup (A100/A6000)
```bash
nix develop && mts
```
- **Cold start**: ~5-8 minutes
  - Nix shell setup: 30s
  - Model download: 2-3min (if not cached)
  - llama.cpp build: 2-3min (if not cached)
  - Server start: 10s
  - Tailscale auth: 30s

## H100 Setup Considerations

### CUDA Compatibility
H100s require CUDA 11.8+ or 12.x. The flake.nix uses nixpkgs unstable which should have CUDA 12.

### Quick Test for H100
```bash
# On H100 instance, check CUDA first
nvidia-smi
nvcc --version

# Then same command
nix develop && MTS_MODEL=gemma-4-31B mts
```

### Expected Issues & Fixes
1. **CUDA version mismatch**: Update flake.nix to pin specific CUDA version
2. **GPU architecture**: H100 is sm_90, may need specific flags
3. **Memory**: H100 has 80GB, can use larger models or fp16

## Tomorrow's Checklist

### Before Delete
```bash
dayturn backup  # if using old script
# Or manually:
cp -r ~/.config/opencode ~/backup/
cp -r ~/.pi ~/backup/
```

### On New Instance (Any GPU)
```bash
# 1. Install Nix (one-time per instance)
curl -L https://nixos.org/nix/install | sh
. ~/.nix-profile/etc/profile.d/nix.sh

# 2. Enable flakes
mkdir -p ~/.config/nix
echo "experimental-features = nix-command flakes" >> ~/.config/nix/nix.conf

# 3. Clone and run
git clone https://github.com/stussysenik/private-local-inference.git
cd private-local-inference/04-11
nix develop
mts
```

**Total time: 5-10 minutes** (mostly downloading model if not cached)

## H100-Specific Optimizations

With 80GB VRAM on H100:
- Use `fp16` instead of `q4_0`/`q8_0` for KV cache
- Larger context: `MTS_CTX=524288` (512K)
- Bigger batches: `MTS_UBATCH=2048`
- Multiple models in parallel

```bash
# H100 optimized
MTS_CTX=524288 MTS_CACHE=fp16 MTS_UBATCH=2048 mts
```
