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

# 3. Initialize Hyper-Time Telemetry (DuckDB)
echo "[INFO] Booting Telemetry Engine..."
python3 telemetry.py

# 4. Launch Primary Inference Gateway (vLLM)
echo "[INFO] Igniting vLLM Engine (Gemma 4 31B)..."
tmux new-session -d -s vllm-gateway "python3 -m vllm.entrypoints.openai.api_server \
    --model unsloth/gemma-4-31B-it-GGUF \
    --tensor-parallel-size 1 \
    --gpu-memory-utilization 0.9 \
    --max-model-len 32768 \
    --port 8000"

# 5. Mandatory Validation Loop
echo "[INFO] Entering Validation Loop (MTS-Standard)..."
python3 validate_cluster.py

if [ $? -eq 0 ]; then
    echo "[SUCCESS] System is online and VERIFIED."
    echo "- API Endpoint: http://localhost:8000/v1"
    echo "- Telemetry: duckdb telemetry.duckdb"
    echo "Use 'tmux attach -t vllm-gateway' to monitor the GPU matrix."
else
    echo "[CRITICAL ERROR] Validation Failed. Check logs above."
    exit 1
fi
