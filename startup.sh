#!/bin/bash
# High-Performance Startup Script for A100 Inference Cluster

# 1. Environment Setup
export PATH=$PATH:/home/ubuntu/.local/bin:/usr/local/cuda/bin
export LD_LIBRARY_PATH=$LD_LIBRARY_PATH:/usr/local/cuda/lib64
export HF_HUB_ENABLE_HF_TRANSFER=1
export HF_TOKEN=$(cat ../.env.local | grep HUGGING_FACE_TOKEN | cut -d'=' -f2)

source .venv/bin/activate

# Ensure Telemetry dependencies are met
uv pip install duckdb pandas > /dev/null 2>&1

# 2. Check Tailscale
if ! tailscale status > /dev/null 2>&1; then
    echo "[WARN] Tailscale is not running. Network access may be restricted."
else
    echo "[INFO] Tailscale IP: $(tailscale ip -4)"
fi

# 3. Launch Ollama (The Management Engine)
# Binding to 0.0.0.0 to allow Tailscale access
echo "[INFO] Starting Ollama on 0.0.0.0:11434..."
tmux kill-session -t ollama 2>/dev/null
export OLLAMA_HOST=0.0.0.0
tmux new-session -d -s ollama "ollama serve"
sleep 5

# 4. Initialize Hyper-Time Telemetry (DuckDB)
echo "[INFO] Booting Telemetry Engine..."
python3 telemetry.py

# 5. Launch Primary Inference Gateway (vLLM)
# Defaulting to Gemma 4 for "Claude Code" speed on port 8000
echo "[INFO] Igniting vLLM Engine (Gemma 4 31B)..."
tmux kill-session -t vllm-gateway 2>/dev/null
tmux new-session -d -s vllm-gateway "python3 -m vllm.entrypoints.openai.api_server \
    --model unsloth/gemma-4-31B-it-GGUF \
    --tensor-parallel-size 1 \
    --gpu-memory-utilization 0.9 \
    --max-model-len 32768 \
    --port 8000"

# 6. Mandatory Validation Loop
echo "[INFO] Entering Validation Loop (MTS-Standard)..."
python3 validate_cluster.py

if [ $? -eq 0 ]; then
    TS_IP=$(tailscale ip -4)
    echo "[SUCCESS] System is online and VERIFIED."
    echo "------------------------------------------------"
    echo "TAILSCALE IP: $TS_IP"
    echo "OLLAMA URL:   http://$TS_IP:11434"
    echo "VLLM URL:     http://$TS_IP:8000/v1"
    echo "------------------------------------------------"
    echo "Use 'tmux attach -t vllm-gateway' to monitor the GPU matrix."
else
    echo "[CRITICAL ERROR] Validation Failed. Check logs above."
    exit 1
fi
