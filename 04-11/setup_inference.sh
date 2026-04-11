#!/bin/bash
set -e

# Thunder Compute / ML Infrastructure Setup Script
# Target: Gemma 4 31B Q8 on A6000

# 1. System Dependencies
apt-get update && apt-get install -y python3-pip python3-venv git-lfs curl jq htop wget

# 2. CUDA 12.4+ (Ensure nvcc is in path)
export PATH=/usr/local/cuda/bin:$PATH
export LD_LIBRARY_PATH=/usr/local/cuda/lib64:$LD_LIBRARY_PATH

# 3. Tailscale (Userspace fallback for containers)
if ! command -v tailscale &> /dev/null; then
    curl -fsSL https://tailscale.com/install.sh | sh
fi
tailscaled --tun=userspace-networking > /var/log/tailscaled.log 2>&1 &
echo "Tailscale started in userspace mode. Run 'tailscale up' to authenticate."

# 4. Nix Package Manager (Reproducibility)
if [ ! -d "/nix" ]; then
    curl --proto '=https' --tlsv1.2 -sSf -L https://install.determinate.systems/nix | sh -s -- install --no-confirm
fi
. /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh

# 5. ML Environment
python3 -m venv /opt/vllm-gemma4 --system-site-packages
source /opt/vllm-gemma4/bin/activate
pip install --upgrade pip
pip install vllm>=0.11.0 bitsandbytes>=0.45.0 accelerate
pip install git+https://github.com/huggingface/transformers.git

# 6. Model Acquisition
mkdir -p /mnt/data/models
hf download google/gemma-4-31b-it --local-dir /mnt/data/models/gemma-4-31b

# 7. Launch Server
# Note: Initial load/quantization takes ~15 mins for 31B model
nohup python3 -m vllm.entrypoints.openai.api_server \
  --model /mnt/data/models/gemma-4-31b \
  --quantization bitsandbytes \
  --dtype bfloat16 \
  --max-model-len 8192 \
  --gpu-memory-utilization 0.90 \
  --port 8000 \
  --host 0.0.0.0 > /var/log/gemma4.log 2>&1 &

echo "Setup complete. Monitor /var/log/gemma4.log for load progress."
