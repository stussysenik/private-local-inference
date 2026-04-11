#!/bin/bash
export HF_TOKEN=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

REPO="unsloth/GLM-5.1-GGUF"
QUANT="UD-IQ1_M"
BASE_PATH="/home/ubuntu/models/GLM-5.1-GGUF/$QUANT"

mkdir -p "$BASE_PATH"

echo "Downloading GLM-5.1 $QUANT..."

files=(
    "UD-IQ1_M/GLM-5.1-UD-IQ1_M-00001-of-00006.gguf"
    "UD-IQ1_M/GLM-5.1-UD-IQ1_M-00002-of-00006.gguf"
    "UD-IQ1_M/GLM-5.1-UD-IQ1_M-00003-of-00006.gguf"
    "UD-IQ1_M/GLM-5.1-UD-IQ1_M-00004-of-00006.gguf"
    "UD-IQ1_M/GLM-5.1-UD-IQ1_M-00005-of-00006.gguf"
    "UD-IQ1_M/GLM-5.1-UD-IQ1_M-00006-of-00006.gguf"
)

total=${#files[@]}
echo "Found $total files to download"

for i in "${!files[@]}"; do
    idx=$((i+1))
    file="${files[$i]}"
    echo "[$idx/$total] Downloading $file..."
    
    python3 -c "from huggingface_hub import hf_hub_download; hf_hub_download(repo_id='$REPO', filename='$file', local_dir='$BASE_PATH', token='$HF_TOKEN')"
    
    echo "[$idx/$total] Done!"
done

echo "GLM-5.1 download complete!"
