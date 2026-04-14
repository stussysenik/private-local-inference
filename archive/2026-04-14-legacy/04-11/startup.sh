#!/bin/bash
# Founder's Mode Startup Script: OLLAMA STABLE SWARM

# 1. Environment Setup
export PATH=$PATH:/home/ubuntu/.local/bin:/usr/local/cuda/bin:/nix/var/nix/profiles/per-user/root/profile/bin
export LD_LIBRARY_PATH=$LD_LIBRARY_PATH:/usr/local/cuda/lib64
export OLLAMA_KEEP_ALIVE=24h
export OLLAMA_NUM_PARALLEL=4
export OLLAMA_ORIGINS="*"
export OLLAMA_FLASH_ATTENTION=1
export OLLAMA_MODELS="/mnt/data/ollama"

VENV_PATH="/home/ubuntu/private-local-inference/04-11/.venv"
PYTHON_BIN="$VENV_PATH/bin/python3"

# 2. Check Tailscale (auto-detect socket)
TS_SOCKET=""
if [ -S "/var/run/tailscale/tailscaled.sock" ]; then
    TS_SOCKET="/var/run/tailscale/tailscaled.sock"
elif [ -S "/tmp/tailscaled.sock" ]; then
    TS_SOCKET="/tmp/tailscaled.sock"
fi

if [ -n "$TS_SOCKET" ]; then
    TS_IP=$(tailscale --socket=$TS_SOCKET ip -4 2>/dev/null || echo "")
    if [ -n "$TS_IP" ]; then
        echo "[INFO] Tailscale IP: $TS_IP"
    else
        TS_IP="localhost"
        echo "[WARN] Tailscale socket found but couldn't get IP."
    fi
else
    TS_IP="localhost"
    echo "[WARN] Tailscale socket not found. Using localhost."
fi

# 3. Launch Ollama (The Management Engine)
echo "[INFO] Starting Ollama Swarm..."
tmux kill-session -t ollama 2>/dev/null
# Use the large disk for models
mkdir -p /mnt/data/ollama
export OLLAMA_MODELS="/mnt/data/ollama"
tmux new-session -d -s ollama "ollama serve"
sleep 5

# 4. Register & Load Gemma 4 (Speed Demon)
echo "[INFO] Igniting Gemma 4 (Q8)..."
# Model already registered manually with symlink trick
# Pre-load Gemma into VRAM
export OLLAMA_MODELS="/mnt/data/ollama"
curl -s -X POST http://localhost:11434/api/generate -d '{"model": "gemma-4"}' > /dev/null &

# 5. Launch Elixir Master
echo "[INFO] Booting Elixir Master (SessionGuardian)..."
tmux kill-session -t elixir-master 2>/dev/null
cd /home/ubuntu/private-local-inference/04-11/session_guardian
# Use nix-shell to run elixir
tmux new-session -d -s elixir-master "nix-shell -p elixir --run 'elixir --sname swarm -S mix run --no-halt'"
cd ../..

echo "[SUCCESS] Swarm is online and stabilizing."
echo "API URL: http://$TS_IP:11434/v1"
