#!/bin/bash
# MTS REMOTE HOT (Nix Flake Edition)
# Powered by Mistral.rs (Rust) + Rathole (Rust)

set -e

echo "--- 🔥 MTS SWARM: IGNITING RUST-NIX ENGINE ---"

# 1. Environment: Use Nix Flake
# Note: This script assumes it's running inside a 'nix develop' shell 
# or is called via 'nix develop --command'

# 2. Config Rathole Server
cat <<EOF > /tmp/rathole_server.toml
[server]
bind_addr = "0.0.0.0:11435"
[server.services.ollama]
type = "tcp"
token = "mts_secret_token"
bind_addr = "127.0.0.1:11434"
EOF

# 3. Launch Ollama (The Management Engine)
echo "[INFO] Starting Ollama (Gemma 4 31B Q8)..."
pkill -f "ollama serve" || true
tmux kill-session -t ollama 2>/dev/null
export OLLAMA_MODELS="/mnt/data/ollama"
export OLLAMA_KEEP_ALIVE=24h
tmux new-session -d -s ollama "ollama serve"

# Wait for ollama to warm up
sleep 5

# Pre-load Gemma 4
echo "[INFO] Pre-loading Gemma 4..."
curl -s -X POST http://localhost:11434/api/generate -d '{"model": "gemma-4"}' > /dev/null &

# 4. Launch Rathole Proxy
echo "[INFO] Starting Rathole Proxy (Port 11435)..."
pkill -f rathole || true
tmux kill-session -t rathole 2>/dev/null
tmux new-session -d -s rathole "rathole /tmp/rathole_server.toml"

# 5. Tailscale Reset
echo "[INFO] Refreshing Tailscale Mesh..."
# Auto-detect Tailscale socket
if [ -S "/var/run/tailscale/tailscaled.sock" ]; then
    TS_SOCKET="/var/run/tailscale/tailscaled.sock"
elif [ -S "/tmp/tailscaled.sock" ]; then
    TS_SOCKET="/tmp/tailscaled.sock"
else
    echo "[ERROR] Tailscale socket not found"
    exit 1
fi

tailscale --socket=$TS_SOCKET serve --reset > /dev/null 2>&1
tailscale --socket=$TS_SOCKET serve --tcp 11435 127.0.0.1:11435
TS_IP=$(tailscale --socket=$TS_SOCKET ip -4)

echo "------------------------------------------------"
echo "MTS ENGINE IS HOT: $TS_IP"
echo "API URL: http://$TS_IP:11435/v1"
echo "Monitor Logs: 'tmux attach -t ollama'"
echo "------------------------------------------------"
