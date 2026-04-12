#!/bin/bash
# High-Performance Gemma 4 (Q4) Startup Script
# Optimized for 256k Context Inference on A6000/H100

# 1. Environment
VENV_PATH="/home/ubuntu/private-local-inference/04-11/v2/.venv"
MODEL_PATH="/mnt/data/models/gemma-4-31B-it-Q4_K_M.gguf"
LOG_FILE="/home/ubuntu/private-local-inference/04-11/v2/vllm.log"

# 2. Check Tailscale
if ! tailscale status &> /dev/null; then
    echo "[WARN] Tailscale is not running. Please run 'tailscale up' for remote access."
else
    TS_IP=$(tailscale ip -4)
    echo "[INFO] Tailscale IP: $TS_IP"
fi

# 3. Launch vLLM
echo "[INFO] Igniting Gemma 4 with 256k Context..."
source $VENV_PATH/bin/activate
export HF_HUB_ENABLE_HF_TRANSFER=1

# Kill existing vLLM
pkill -f vllm.entrypoints.openai.api_server || true

nohup python3 -m vllm.entrypoints.openai.api_server \
  --model $MODEL_PATH \
  --tokenizer google/gemma-4-31b-it \
  --max-model-len 262144 \
  --gpu-memory-utilization 0.95 \
  --kv-cache-dtype fp8 \
  --port 8000 \
  --host 0.0.0.0 > $LOG_FILE 2>&1 &

echo "[SUCCESS] Inference server is warming up."
echo "Access via: http://$TS_IP:8000/v1"
echo "Monitor progress: tail -f $LOG_FILE"
