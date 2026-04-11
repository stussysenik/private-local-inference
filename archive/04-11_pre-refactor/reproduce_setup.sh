#!/bin/bash
# MTS Reproduction Script: The Full AI Stack Setup (2026)

set -e

echo "--- STARTING SYSTEM REPRODUCTION ---"

# 1. Core Infrastructure
echo "[1/5] Installing Performance Tools (uv, ollama, gh)..."
curl -LsSf https://astral.sh/uv/install.sh | sh
curl -fsSL https://ollama.com/install.sh | sh
sudo apt-get update && sudo apt-get install -y gh elixir erlang-dev

# 2. Environment Setup
echo "[2/5] Initializing Python Venv with uv..."
export PATH=$PATH:$HOME/.local/bin
uv venv .venv --system-site-packages
source .venv/bin/activate
uv pip install vllm hf_transfer duckdb pydantic pandas requests

# 3. Model Registry Setup
echo "[3/5] Starting Ollama & Registering Models..."
tmux new-session -d -s ollama "ollama serve"
sleep 10 # Wait for server

# Register Gemma 4 (Daily Driver)
echo "FROM /home/ubuntu/models/gemma-4-31B-it-GGUF/gemma-4-31B-it-UD-Q2_K_XL.gguf" > Modelfile.gemma
ollama create gemma-4 -f Modelfile.gemma

# Register GLM-5.1 (Deep Brain)
echo "FROM /home/ubuntu/models/GLM-5.1-GGUF/UD-IQ1_M/GLM-5.1-UD-IQ1_M-00001-of-00006.gguf" > Modelfile.glm
ollama create glm-5.1 -f Modelfile.glm

# 4. Telemetry Initialization
echo "[4/5] Booting Hyper-Time Telemetry..."
python3 telemetry.py

# 5. Final Validation
echo "[5/5] Running MTS Validation Suite..."
python3 validate_cluster.py

echo "--- REPRODUCTION COMPLETE: CLUSTER VERIFIED ---"
