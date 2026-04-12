#!/usr/bin/env bash
# ═══════════════════════════════════════════════════════════════════════════════
# spinup - Delete → Setup → Run → Optimize in one command
# 
# The entire recipe, remembered. For true ephemerality.
#
# Usage:
#   spinup                    # Full auto: setup, download, start
#   spinup --model gemma-4    # Use specific model
#   spinup --config prod.conf # Use custom config
#
# This IS the recipe. Run it on a fresh instance, get identical system.
# ═══════════════════════════════════════════════════════════════════════════════

set -euo pipefail

readonly PROG="spinup"
readonly VERSION="1.0.0"

# Colors
if [[ -t 1 ]]; then
    readonly RED='\033[0;31m' GREEN='\033[0;32m' YELLOW='\033[1;33m'
    readonly BLUE='\033[0;34m' CYAN='\033[0;36m' PURPLE='\033[0;35m' NC='\033[0m'
else
    readonly RED='' GREEN='' YELLOW='' BLUE='' CYAN='' PURPLE='' NC=''
fi

log() { echo -e "${BLUE}▶${NC} $1"; }
ok() { echo -e "${GREEN}✓${NC} $1"; }
step() { echo -e "\n${CYAN}═══ $1 ═══${NC}"; }
warn() { echo -e "${YELLOW}!${NC} $1"; }

# ═══════════════════════════════════════════════════════════════════════════════
# RECIPE CONFIGURATION - Change these defaults as needed
# ═══════════════════════════════════════════════════════════════════════════════

# Default model (change daily if you want)
DEFAULT_MODEL="${SPINUP_MODEL:-gemma-4-31B-q4}"

# Default context size
DEFAULT_CTX="${SPINUP_CTX:-262144}"

# Optimizations (always on for speed)
ENABLE_FLASH_ATTN="${SPINUP_FLASH_ATTN:-true}"
ENABLE_CB="${SPINUP_CB:-true}"
UBATCH_SIZE="${SPINUP_UBATCH:-1024}"

# Paths (standardized)
MODELS_DIR="/mnt/data/models"
STATE_DIR="/mnt/data/dayturn-state"
REPO_URL="https://github.com/stussysenik/private-local-inference.git"

# ═══════════════════════════════════════════════════════════════════════════════
# THE RECIPE - Each phase is a function, composed together
# ═══════════════════════════════════════════════════════════════════════════════

phase_system() {
    step "PHASE 1: System Prerequisites"
    
    # Update (optional, can skip for speed)
    if [[ "${SPINUP_UPDATE:-false}" == "true" ]]; then
        log "Updating packages..."
        sudo apt-get update -qq && sudo apt-get upgrade -y -qq || true
    fi
    
    # Essential packages
    log "Installing essentials..."
    sudo apt-get install -y -qq git curl tmux jq make \
        2>/dev/null || warn "Some packages may already exist"
    
    # Node.js (for MCP)
    if ! command -v node &>/dev/null; then
        log "Installing Node.js..."
        curl -fsSL https://deb.nodesource.com/setup_20.x | sudo bash -
        sudo apt-get install -y -qq nodejs
    fi
    ok "Node.js: $(node --version)"
    
    # Fast downloader
    if ! command -v aria2c &>/dev/null; then
        log "Installing aria2..."
        sudo apt-get install -y -qq aria2
    fi
    
    # Ensure directories
    mkdir -p "$MODELS_DIR" "$STATE_DIR" /tmp/mts-swarm
    ok "Directories ready"
}

phase_tailscale() {
    step "PHASE 2: Tailscale Network"
    
    # Install if needed
    if ! command -v tailscale &>/dev/null; then
        log "Installing Tailscale..."
        curl -fsSL https://tailscale.com/install.sh | sh
    fi
    
    # Start daemon
    if ! pgrep -x tailscaled &>/dev/null; then
        log "Starting tailscaled..."
        sudo tailscaled --tun=userspace-networking --socket=/tmp/tailscaled.sock &
        sleep 2
    fi
    
    # Auth if not already
    if ! timeout 2 tailscale --socket=/tmp/tailscaled.sock status &>/dev/null; then
        log "Authenticating Tailscale (follow prompts)..."
        sudo tailscale up
    fi
    
    local ts_ip=$(tailscale --socket=/tmp/tailscaled.sock ip -4 2>/dev/null)
    ok "Tailscale: $ts_ip"
}

phase_repo() {
    step "PHASE 3: Repository & Tools"
    
    local repo_dir="$HOME/mts-swarm"
    
    if [[ ! -d "$repo_dir/.git" ]]; then
        log "Cloning repository..."
        git clone --depth 1 "$REPO_URL" "$repo_dir"
    else
        log "Updating repository..."
        cd "$repo_dir" && git pull origin main
    fi
    
    cd "$repo_dir/04-11"
    
    # Install mts to PATH
    log "Installing mts CLI..."
    make install PREFIX="$HOME/.local" 2>/dev/null || {
        mkdir -p "$HOME/.local/bin"
        cp bin/mts dayturn.sh download-model.sh "$HOME/.local/bin/"
        chmod +x "$HOME/.local/bin/"*
    }
    
    # Ensure PATH
    export PATH="$HOME/.local/bin:$PATH"
    ok "mts: $(which mts)"
}

phase_model() {
    step "PHASE 4: Model Download"
    
    local model="${1:-$DEFAULT_MODEL}"
    
    log "Model: $model"
    
    # Check if already exists
    local model_file="$MODELS_DIR/$(echo $model | sed 's/-q4//').gguf"
    if [[ -f "$model_file" ]]; then
        ok "Model already exists: $(basename "$model_file")"
        return 0
    fi
    
    # Download
    download-model "$model" || {
        warn "Preset download failed, trying URL..."
        # Could add URL fallback here
        return 1
    }
    
    ok "Model ready"
}

phase_build() {
    step "PHASE 5: Build Inference Engine"
    
    # Check if already built
    if [[ -f "llama.cpp/build/bin/llama-server" ]]; then
        ok "llama-server: already built"
        return 0
    fi
    
    log "Building llama.cpp with CUDA (5-10 minutes)..."
    
    # Use make if available
    if make build 2>/dev/null; then
        ok "Build complete"
    else
        # Manual build
        mkdir -p llama.cpp/build
        cd llama.cpp/build
        cmake .. -DGGML_CUDA=ON -DGGML_CUDA_FA=ON -DCMAKE_BUILD_TYPE=Release
        cmake --build . --config Release -j$(nproc)
        cd ../..
        ok "Build complete"
    fi
}

phase_start() {
    step "PHASE 6: Start Swarm"
    
    log "Starting inference server..."
    
    # Kill any existing
    pkill -f llama-server 2>/dev/null || true
    sleep 1
    
    # Get model path
    local model=$(ls -t $MODELS_DIR/*.gguf 2>/dev/null | head -1)
    if [[ -z "$model" ]]; then
        err "No model found in $MODELS_DIR"
        exit 1
    fi
    
    # Build flags
    local flags="-m $model --port 11434 -c $DEFAULT_CTX -ngl 99 --host 127.0.0.1"
    flags="$flags --cache-type-k q8_0 --cache-type-v q8_0"
    [[ "$ENABLE_FLASH_ATTN" == "true" ]] && flags="$flags --flash-attn on"
    [[ "$ENABLE_CB" == "true" ]] && flags="$flags -cb"
    flags="$flags -ub $UBATCH_SIZE"
    
    # Start
    export LD_LIBRARY_PATH="/usr/local/cuda/lib64:$LD_LIBRARY_PATH"
    nohup ./llama.cpp/build/bin/llama-server $flags \
        > /tmp/mts-swarm/inference.log 2>&1 &
    
    # Wait for ready
    log "Waiting for server..."
    for i in {1..60}; do
        if curl -s http://127.0.0.1:11434/v1/models >/dev/null 2>&1; then
            ok "Server ready"
            break
        fi
        sleep 1
        [[ $((i % 10)) -eq 0 ]] && echo -n "."
    done
}

phase_tunnel() {
    step "PHASE 7: Configure Tunnel"
    
    # Reset and configure
    tailscale --socket=/tmp/tailscaled.sock serve --reset 2>/dev/null || true
    sleep 1
    tailscale --socket=/tmp/tailscaled.sock serve https / http://127.0.0.1:11434
    
    local fqdn=$(tailscale --socket=/tmp/tailscaled.sock serve status 2>/dev/null | grep -o 'https://[^ ]*' | head -1)
    ok "Tunnel: $fqdn"
}

phase_verify() {
    step "PHASE 8: Verify"
    
    local checks=0
    
    # Check llama-server
    pgrep -f llama-server >/dev/null && { ok "✓ Inference: running"; ((checks++)); } || err "✗ Inference: down"
    
    # Check Tailscale
    timeout 1 tailscale --socket=/tmp/tailscaled.sock ip -4 >/dev/null 2>&1 && { ok "✓ Tailscale: connected"; ((checks++)); } || err "✗ Tailscale: disconnected"
    
    # Check API
    curl -s http://127.0.0.1:11434/v1/models >/dev/null 2>&1 && { ok "✓ API: responding"; ((checks++)); } || err "✗ API: not responding"
    
    # Check GPU
    if command -v nvidia-smi &>/dev/null; then
        local gpu=$(nvidia-smi --query-gpu=name,memory.used --format=csv,noheader 2>/dev/null | head -1)
        ok "✓ GPU: $gpu"
    fi
    
    return $((3 - checks))
}

# ═══════════════════════════════════════════════════════════════════════════════
# MAIN - The composition
# ═══════════════════════════════════════════════════════════════════════════════

usage() {
    cat << EOF
${CYAN}spinup${NC} ${VERSION} - Delete → Setup → Run → Optimize

${BLUE}USAGE:${NC}
    spinup [OPTIONS]

${BLUE}OPTIONS:${NC}
    --model <name>        Model preset (default: $DEFAULT_MODEL)
    --config <file>       Use config file
    --update              Update system packages (slower)
    --skip-build          Skip llama.cpp build (if exists)
    --restore <backup>    Restore from dayturn backup
    --help, -h            Show this help

${BLUE}ENVIRONMENT:${NC}
    SPINUP_MODEL          Default model
    SPINUP_CTX            Context size (default: $DEFAULT_CTX)
    SPINUP_FLASH_ATTN     Enable flash attention (default: true)
    SPINUP_CB             Enable continuous batching (default: true)

${BLUE}EXAMPLES:${NC}
    spinup                          # Full auto with defaults
    spinup --model llama-3-70B-q4   # Different model
    spinup --restore backup-2024    # Restore state

${BLUE}RECIPE:${NC}
    phase_system → phase_tailscale → phase_repo → phase_model →
    phase_build → phase_start → phase_tunnel → phase_verify

This IS the infrastructure. Run anywhere, get identical system.
EOF
}

main() {
    local model="$DEFAULT_MODEL"
    local skip_build=false
    local restore_backup=""
    
    while [[ $# -gt 0 ]]; do
        case $1 in
            --model) model="$2"; shift 2 ;;
            --config) export SPINUP_CONFIG="$2"; shift 2 ;;
            --update) export SPINUP_UPDATE="true"; shift ;;
            --skip-build) skip_build=true; shift ;;
            --restore) restore_backup="$2"; shift 2 ;;
            --help|-h) usage; exit 0 ;;
            *) echo "Unknown: $1"; usage; exit 1 ;;
        esac
    done
    
    # Banner
    clear
    echo ""
    echo "╔══════════════════════════════════════════════════════════════╗"
    echo "║               🚀 SPINUP - The Entire Recipe                  ║"
    echo "║                                                              ║"
    echo "║     Delete → Setup → Run → Optimize (in one command)        ║"
    echo "╚══════════════════════════════════════════════════════════════╝"
    echo ""
    echo "Model: $model"
    echo "Context: $DEFAULT_CTX tokens"
    echo "Optimizations: flash-attn=$ENABLE_FLASH_ATTN, cb=$ENABLE_CB"
    echo ""
    
    # Execute phases
    phase_system
    phase_tailscale
    phase_repo
    
    # Restore if requested
    if [[ -n "$restore_backup" ]]; then
        log "Restoring from backup: $restore_backup"
        dayturn restore "$restore_backup"
    fi
    
    phase_model "$model"
    [[ "$skip_build" == false ]] && phase_build
    phase_start
    phase_tunnel
    
    if phase_verify; then
        step "🎉 SPINUP COMPLETE"
        echo ""
        echo "Your swarm is live:"
        tailscale --socket=/tmp/tailscaled.sock serve status 2>/dev/null | grep "https://" | sed 's/^/  /'
        echo ""
        echo "Commands:"
        echo "  mts status      Check health"
        echo "  mts logs -f     Stream logs"
        echo "  mts doctor      Diagnose"
        echo ""
        echo "Dayturn (when done):"
        echo "  dayturn backup  Save state"
        echo "  dayturn teardown Clean shutdown"
        echo ""
        ok "Ready for work. The recipe is remembered."
    else
        step "⚠️  SPINUP INCOMPLETE"
        echo "Check logs: mts logs -f"
        exit 1
    fi
}

main "$@"
