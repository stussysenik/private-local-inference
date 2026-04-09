#!/bin/bash
# Founder's Mode Startup Script: OLLAMA STABLE SWARM

# 1. Environment Setup
export PATH=$PATH:/home/ubuntu/.local/bin:/usr/local/cuda/bin
export LD_LIBRARY_PATH=$LD_LIBRARY_PATH:/usr/local/cuda/lib64
export OLLAMA_KEEP_ALIVE=10m
export OLLAMA_NUM_PARALLEL=4
export OLLAMA_ORIGINS="*"

VENV_PATH="/home/ubuntu/models/private-local-inference/.venv"
PYTHON_BIN="$VENV_PATH/bin/python3"

# 2. Check Tailscale
TS_SOCKET="/tmp/tailscaled.sock"
if [ -S "$TS_SOCKET" ]; then
    TS_IP=$(tailscale --socket=$TS_SOCKET ip -4)
    echo "[INFO] Tailscale IP: $TS_IP"
else
    TS_IP="localhost"
    echo "[WARN] Tailscale custom socket not found."
fi

# 3. Launch Ollama (The Management Engine)
echo "[INFO] Starting Ollama Swarm..."
tmux kill-session -t ollama 2>/dev/null
tmux new-session -d -s ollama "ollama serve"
sleep 5

# 4. Register & Load Gemma 4 (Speed Demon)
echo "[INFO] Igniting Gemma 4..."
echo "FROM /home/ubuntu/models/gemma-4-31B-it-GGUF/gemma-4-31B-it-UD-Q2_K_XL.gguf" > Modelfile.gemma
ollama create gemma-4 -f Modelfile.gemma > /dev/null 2>&1
# Pre-load Gemma into VRAM
curl -s -X POST http://localhost:11434/api/generate -d '{"model": "gemma-4"}' > /dev/null &

# 5. Launch Elixir Master
echo "[INFO] Booting Elixir Master (SessionGuardian)..."
tmux kill-session -t elixir-master 2>/dev/null
cd /home/ubuntu/models/private-local-inference/session_guardian
tmux new-session -d -s elixir-master "elixir --sname swarm -S mix run --no-halt"
cd ..

echo "[SUCCESS] Swarm is online and stabilizing."
echo "API URL: http://$TS_IP:11434/v1"
