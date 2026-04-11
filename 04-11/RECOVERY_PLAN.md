# 🚀 10-Minute Recovery Protocol (April 12 Edition)

If the instance is deleted and recreated, follow this exact sequence to restore the "Sovereign Swarm" in under 10 minutes.

## 1. Hardware & Storage (First 2 Minutes)
- **Mount Disk:** Ensure the 1TB NVMe is mounted at `/mnt/data`.
- **Model Check:** Verify `/mnt/data/models/gemma-4-31B-it-Q8_0.gguf` exists.
- **VRAM:** Confirm `nvidia-smi` sees the A6000 (48GB) or A100 (80GB).

## 2. The "Symlink Trick" (Bypass Root Space Issues)
Ollama's default behavior will kill the 100GB root partition. **Do not run `ollama create` normally.**
```bash
# A. Identify the hash (or use today's: 4f8e8ca9f1d5c3a6da51274b9014fe3765832d8b0e0521cfcec7ed87c60e86c6)
HASH=$(sha256sum /mnt/data/models/gemma-4-31B-it-Q8_0.gguf | cut -d' ' -f1)

# B. Prep the Ollama directory on the LARGE disk
mkdir -p /mnt/data/ollama/blobs

# C. Link the weights (Crucial: This avoids the 32GB copy)
ln -s /mnt/data/models/gemma-4-31B-it-Q8_0.gguf /mnt/data/ollama/blobs/sha256-$HASH

# D. Register the model
echo "FROM /mnt/data/models/gemma-4-31B-it-Q8_0.gguf" > Modelfile.gemma
export OLLAMA_MODELS="/mnt/data/ollama"
ollama create gemma-4 -f Modelfile.gemma
```

## 3. Environment Ignition
```bash
# Start Tailscale (User Action Required)
sudo tailscaled --tun=userspace-networking --socket=/tmp/tailscaled.sock &
sudo tailscale --socket=/tmp/tailscaled.sock up --authkey=YOUR_KEY

# Run the Master Startup
cd 04-11
/nix/var/nix/profiles/per-user/root/profile/bin/nix-shell -p tmux elixir --run "bash startup.sh"
```

## 4. Key Learnings from 04-10/04-11
- **Elixir Hex:** `mix local.hex --force` is mandatory after a clean install.
- **Ollama Origins:** Always set `OLLAMA_ORIGINS="*"` or Zed/Cursor will 403.
- **VRAM Buffer:** The Q8 Gemma 4 takes 32GB. On an A6000 (48GB), this leaves 16GB for KV Cache (~32k-64k tokens). On an A100 (80GB), we can hit the full 256k tokens.
