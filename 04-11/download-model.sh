#!/usr/bin/env bash
# ═══════════════════════════════════════════════════════════════════════════════
# download-model - Download models with sensible defaults
# 
# Usage:
#   download-model.sh <preset|url>
#
# Presets:
#   gemma-4-31B-q4     - Gemma 4 31B Q4_K_M (~18GB)
#   gemma-4-27B-q4     - Gemma 4 27B Q4_K_M (~16GB)
#   llama-3-70B-q4     - Llama 3 70B Q4_K_M (~40GB)
#   mixtral-8x7B-q4    - Mixtral 8x7B Q4_K_M (~28GB)
#
# Or pass a direct URL:
#   download-model.sh https://example.com/model.gguf
# ═══════════════════════════════════════════════════════════════════════════════

set -euo pipefail

readonly MODELS_DIR="${MODELS_DIR:-/mnt/data/models}"
readonly HF_ENDPOINT="${HF_ENDPOINT:-https://huggingface.co}"

# Colors
if [[ -t 1 ]]; then
    readonly GREEN='\033[0;32m' BLUE='\033[0;34m' NC='\033[0m'
else
    readonly GREEN='' BLUE='' NC=''
fi

info() { echo -e "${BLUE}→${NC} $1"; }
ok() { echo -e "${GREEN}✓${NC} $1"; }

# Model definitions
# Format: "name|repo|filename|size_gb|description"
declare -A MODELS=(
    ["gemma-4-31B-q4"]="google/gemma-4-31b-it-GGUF|gemma-4-31b-it-Q4_K_M.gguf|18|Gemma 4 31B Instruct Q4"
    ["gemma-4-27B-q4"]="google/gemma-4-27b-it-GGUF|gemma-4-27b-it-Q4_K_M.gguf|16|Gemma 4 27B Instruct Q4"
    ["llama-3-70B-q4"]="QuantFactory/Meta-Llama-3-70B-Instruct-GGUF|Meta-Llama-3-70B-Instruct.Q4_K_M.gguf|40|Llama 3 70B Instruct Q4"
    ["mixtral-8x7B-q4"]="TheBloke/Mixtral-8x7B-Instruct-v0.1-GGUF|mixtral-8x7b-instruct-v0.1.Q4_K_M.gguf|28|Mixtral 8x7B Instruct Q4"
)

usage() {
    echo "download-model - Download GGUF models"
    echo ""
    echo "Usage:"
    echo "  $0 <preset>           Download predefined model"
    echo "  $0 <url>              Download from direct URL"
    echo ""
    echo "Presets:"
    for key in "${!MODELS[@]}"; do
        IFS='|' read -r repo file size desc <<< "${MODELS[$key]}"
        printf "  %-18s %s (~%sGB)\n" "$key" "$desc" "$size"
    done
    echo ""
    echo "Examples:"
    echo "  $0 gemma-4-31B-q4"
    echo "  $0 https://huggingface.co/bartowski/gemma-2-9b-it-GGUF/resolve/main/gemma-2-9b-it-Q4_K_M.gguf"
    echo ""
    echo "Environment:"
    echo "  MODELS_DIR=$MODELS_DIR"
}

download_from_hf() {
    local repo=$1
    local file=$2
    local output="$MODELS_DIR/$file"
    
    mkdir -p "$MODELS_DIR"
    
    if [[ -f "$output" ]]; then
        ok "Model already exists: $file"
        return 0
    fi
    
    local url="${HF_ENDPOINT%/}/$repo/resolve/main/$file"
    info "Downloading from HuggingFace..."
    info "  Repo: $repo"
    info "  File: $file"
    
    # Try aria2c first (fast), fall back to curl
    if command -v aria2c &>/dev/null; then
        aria2c -x 4 -s 4 -d "$MODELS_DIR" -o "$file" "$url" \
            --console-log-level=error --summary-interval=10
    else
        curl -L --progress-bar -o "$output" "$url"
    fi
    
    ok "Download complete: $file"
}

download_from_url() {
    local url=$1
    local filename=$(basename "$url")
    local output="$MODELS_DIR/$filename"
    
    mkdir -p "$MODELS_DIR"
    
    if [[ -f "$output" ]]; then
        ok "Model already exists: $filename"
        return 0
    fi
    
    info "Downloading from URL..."
    info "  URL: $url"
    
    if command -v aria2c &>/dev/null; then
        aria2c -x 4 -s 4 -d "$MODELS_DIR" -o "$filename" "$url" \
            --console-log-level=error --summary-interval=10
    else
        curl -L --progress-bar -o "$output" "$url"
    fi
    
    ok "Download complete: $filename"
}

main() {
    [[ $# -eq 0 ]] && { usage; exit 0; }
    
    local input=$1
    
    # Check if it's a preset
    if [[ -n "${MODELS[$input]:-}" ]]; then
        IFS='|' read -r repo file size desc <<< "${MODELS[$input]}"
        info "Selected: $desc (~${size}GB)"
        download_from_hf "$repo" "$file"
        exit 0
    fi
    
    # Check if it's a URL
    if [[ "$input" == http* ]]; then
        download_from_url "$input"
        exit 0
    fi
    
    # Unknown preset
    echo "Error: Unknown preset '$input'"
    echo ""
    usage
    exit 1
}

main "$@"
