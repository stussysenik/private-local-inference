#!/usr/bin/env bash
# ═══════════════════════════════════════════════════════════════════════════════
# MTS SWARM: REMOTE INFERENCE NODE
# One-Command Setup for Mistral.rs + Gemma 4 31B + NixOS
# 
# Agent-Skills Applied:
#   - spec-driven-development: PRD-compliant implementation
#   - incremental-implementation: Thin vertical slices with verification
#   - shipping-and-launch: Pre-launch checklist + graceful shutdown
#
# Usage:
#   nix run .#remote
#   OR
#   ./scripts/mts-remote.sh
#
# Requirements:
#   - Nix with flakes enabled
#   - NVIDIA GPU with 24GB+ VRAM (for Gemma 4 31B Q4)
#   - Tailscale (optional, for mesh networking)
# ═══════════════════════════════════════════════════════════════════════════════

set -euo pipefail

# ─────────────────────────────────────────────────────────────────────────────
# CONFIGURATION (Modify these for your setup)
# ─────────────────────────────────────────────────────────────────────────────
MODEL_NAME="${MODEL_NAME:-gemma-4-31B-it-Q4_K_M.gguf}"
MODEL_DIR="${MODEL_DIR:-/mnt/data/models}"
MODEL_PATH="$MODEL_DIR/$MODEL_NAME"
INFERENCE_PORT="${INFERENCE_PORT:-11434}"
TUNNEL_PORT="${TUNNEL_PORT:-11435}"
CTX_SIZE="${CTX_SIZE:-262144}"

# Auto-detect Tailscale socket path
_detect_ts_socket() {
    if [ -n "${TS_SOCKET:-}" ] && [ -S "$TS_SOCKET" ]; then
        echo "$TS_SOCKET"
        return
    fi
    local standard_socket="/var/run/tailscale/tailscaled.sock"
    local custom_socket="/tmp/tailscaled.sock"
    if [ -S "$standard_socket" ]; then
        echo "$standard_socket"
    elif [ -S "$custom_socket" ]; then
        echo "$custom_socket"
    else
        echo "$standard_socket"  # Default even if not found
    fi
}
TS_SOCKET="${TS_SOCKET:-$(_detect_ts_socket)}"

MTS_TOKEN="${MTS_TOKEN:-mts_secret_token_$(date +%s)}"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# ─────────────────────────────────────────────────────────────────────────────
# UTILITY FUNCTIONS
# ─────────────────────────────────────────────────────────────────────────────
log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_ok() { echo -e "${GREEN}[OK]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

print_banner() {
    echo ""
    echo "╔════════════════════════════════════════════════════════════════╗"
    echo "║  🔥 MTS SWARM: REMOTE INFERENCE NODE v1.0.0                   ║"
    echo "║  Model: Gemma 4 31B (Q4_K_M) | 256K Context                   ║"
    echo "╚════════════════════════════════════════════════════════════════╝"
    echo ""
}

print_shutdown_banner() {
    echo ""
    echo "╔════════════════════════════════════════════════════════════════╗"
    echo "║  ❄️  MTS SWARM: COOLING DOWN                                  ║"
    echo "╚════════════════════════════════════════════════════════════════╝"
}

# ─────────────────────────────────────────────────────────────────────────────
# PHASE 1: SPEC - Verify Prerequisites
# ─────────────────────────────────────────────────────────────────────────────
phase_spec() {
    log_info "📋 PHASE 1/5: Verifying prerequisites..."
    
    # Check GPU
    if ! command -v nvidia-smi &> /dev/null; then
        log_error "NVIDIA drivers not detected. Gemma 4 requires CUDA."
        exit 1
    fi
    
    GPU_MEM=$(nvidia-smi --query-gpu=memory.total --format=csv,noheader,nounits | head -n1)
    log_info "GPU Memory: ${GPU_MEM}MB detected"
    
    if [ "${GPU_MEM}" -lt 24000 ]; then
        log_warn "GPU memory ${GPU_MEM}MB < 24GB. Gemma 4 31B Q4 needs ~20GB."
        read -p "Continue anyway? (y/N) " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            exit 1
        fi
    fi
    
    # Check Nix
    if ! command -v nix &> /dev/null; then
        log_error "Nix not found. Install from https://nixos.org/download"
        exit 1
    fi
    log_ok "Nix available: $(nix --version)"
    
    # Check Tailscale
    TS_IP="localhost"
    if [ -S "$TS_SOCKET" ] || command -v tailscale &> /dev/null; then
        TS_IP=$(tailscale ip -4 2>/dev/null || echo "localhost")
        log_ok "Tailscale IP: $TS_IP"
    else
        log_warn "Tailscale not detected. Remote access via public IP."
    fi
    
    export TS_IP
}

# ─────────────────────────────────────────────────────────────────────────────
# PHASE 2: BUILD - Setup Environment
# ─────────────────────────────────────────────────────────────────────────────
phase_build() {
    log_info "🔨 PHASE 2/5: Setting up environment..."
    
    # Create working directory
    mkdir -p /tmp/mts-swarm
    
    # Check/Create model directory
    mkdir -p "$MODEL_DIR"
    
    if [ ! -f "$MODEL_PATH" ]; then
        log_warn "Model not found at: $MODEL_PATH"
        log_info "Download from HuggingFace:"
        log_info "  huggingface-cli download bartowski/google_gemma-4-31b-it-GGUF \\"
        log_info "    --include 'gemma-4-31B-it-Q4_K_M.gguf' \\"
        log_info "    --local-dir $MODEL_DIR"
        log_info ""
        log_info "Or use the download helper:"
        log_info "  nix run .#download-model"
        
        read -p "Continue and download? (y/N) " -n 1 -r
        echo
        if [[ $REPLY =~ ^[Yy]$ ]]; then
            phase_download_model
        else
            exit 1
        fi
    else
        log_ok "Model found: $MODEL_PATH"
    fi
    
    # Create rathole server config
    cat > /tmp/mts-swarm/rathole-server.toml <<EOF
[server]
bind_addr = "0.0.0.0:$TUNNEL_PORT"

[server.services.ollama]
type = "tcp"
token = "$MTS_TOKEN"
bind_addr = "127.0.0.1:$INFERENCE_PORT"
EOF
    log_ok "Rathole server config created"
}

# ─────────────────────────────────────────────────────────────────────────────
# PHASE 3: DOWNLOAD - Get Model from HuggingFace
# ─────────────────────────────────────────────────────────────────────────────
phase_download_model() {
    log_info "⬇️  Downloading Gemma 4 31B Q4_K_M..."
    
    if ! command -v huggingface-cli &> /dev/null; then
        log_info "Installing huggingface-cli via pip..."
        pip install huggingface-hub
    fi
    
    huggingface-cli download bartowski/google_gemma-4-31b-it-GGUF \
        --include "gemma-4-31b-it-Q4_K_M.gguf" \
        --local-dir "$MODEL_DIR" \
        --local-dir-use-symlinks False
    
    log_ok "Model downloaded to $MODEL_DIR"
}

# ─────────────────────────────────────────────────────────────────────────────
# PHASE 4: VERIFY - Test Components
# ─────────────────────────────────────────────────────────────────────────────
phase_verify() {
    log_info "✅ PHASE 3/5: Verifying components..."
    
    # Check rathole
    if ! command -v rathole &> /dev/null; then
        log_info "Installing rathole via nix..."
        nix-shell -p rathole --run "rathole --version" || {
            log_error "Failed to install rathole"
            exit 1
        }
    fi
    log_ok "Rathole available"
    
    # Check mistral.rs
    if ! command -v mistral-rs-server &> /dev/null; then
        log_info "Mistral.rs not in PATH. Will use nix shell..."
    else
        log_ok "Mistral.rs available: $(mistral-rs-server --version 2>/dev/null || echo 'version unknown')"
    fi
    
    log_ok "All components verified"
}

# ─────────────────────────────────────────────────────────────────────────────
# PHASE 5: SHIP - Launch Services
# ─────────────────────────────────────────────────────────────────────────────
phase_ship() {
    log_info "🚀 PHASE 4/5: Launching services..."
    
    # Cleanup handler - prevent double execution
    CLEANUP_DONE=0
    cleanup() {
        if [ $CLEANUP_DONE -eq 1 ]; then
            return
        fi
        CLEANUP_DONE=1
        
        print_shutdown_banner
        
        log_info "Stopping inference engine..."
        pkill -f "mistral-rs-server" 2>/dev/null || true
        
        log_info "Stopping tunnel..."
        pkill -f "rathole.*server" 2>/dev/null || true
        
        if [ -S "$TS_SOCKET" ]; then
            log_info "Resetting Tailscale..."
            tailscale --socket=$TS_SOCKET serve --reset 2>/dev/null || true
        fi
        
        log_ok "System is now COLD. Goodbye!"
        exit 0
    }
    
    trap cleanup INT TERM EXIT
    
    # Start mistral.rs
    log_info "Starting mistral.rs with Gemma 4..."
    
    # Determine how to run mistral.rs
    if command -v mistral-rs-server &> /dev/null; then
        MISTRAL_CMD="mistral-rs-server"
    else
        MISTRAL_CMD="nix run nixpkgs#mistral-rs --"
    fi
    
    $MISTRAL_CMD \
        --model-path "$MODEL_PATH" \
        --port "$INFERENCE_PORT" \
        --ctx-size "$CTX_SIZE" \
        --log-output /tmp/mts-swarm/inference.log &
    
    MISTRAL_PID=$!
    log_ok "Mistral.rs started (PID: $MISTRAL_PID)"
    
    # Wait for warmup
    log_info "Warming up inference engine (15s)..."
    sleep 15
    
    # Start rathole
    log_info "Starting rathole tunnel on port $TUNNEL_PORT..."
    rathole /tmp/mts-swarm/rathole-server.toml > /tmp/mts-swarm/rathole.log 2>&1 &
    RATHOLE_PID=$!
    log_ok "Rathole started (PID: $RATHOLE_PID)"
    
    # Tailscale expose
    if [ -S "$TS_SOCKET" ]; then
        log_info "Exposing via Tailscale..."
        tailscale --socket=$TS_SOCKET serve --reset 2>/dev/null || true
        tailscale --socket=$TS_SOCKET serve --tcp "$TUNNEL_PORT" "127.0.0.1:$TUNNEL_PORT"
        log_ok "Tailscale tunnel active"
    fi
}

# ─────────────────────────────────────────────────────────────────────────────
# PHASE 6: RUN - Keep Alive with Health Checks
# ─────────────────────────────────────────────────────────────────────────────
phase_run() {
    log_info "🟢 PHASE 5/5: System is LIVE"
    
    echo ""
    echo "╔════════════════════════════════════════════════════════════════╗"
    echo "║  🔥 MTS REMOTE IS HOT AND RUNNING                              ║"
    echo "╠════════════════════════════════════════════════════════════════╣"
    printf "║  Tailscale IP: %-47s ║\n" "$TS_IP"
    printf "║  Tunnel Port:  %-47s ║\n" "$TUNNEL_PORT"
    printf "║  API Endpoint: http://%-40s ║\n" "$TS_IP:$TUNNEL_PORT/v1"
    printf "║  Token:        %-47s ║\n" "$MTS_TOKEN"
    echo "╠════════════════════════════════════════════════════════════════╣"
    echo "║  Logs:                                                         ║"
    echo "║    tail -f /tmp/mts-swarm/inference.log                        ║"
    echo "║    tail -f /tmp/mts-swarm/rathole.log                          ║"
    echo "╠════════════════════════════════════════════════════════════════╣"
    echo "║  Press Ctrl+C to shutdown gracefully                            ║"
    echo "╚════════════════════════════════════════════════════════════════╝"
    echo ""
    
    # Health check loop
    local fail_count=0
    while true; do
        if ! kill -0 $MISTRAL_PID 2>/dev/null; then
            log_warn "Inference process died!"
            tail -20 /tmp/mts-swarm/inference.log 2>/dev/null || true
            
            fail_count=$((fail_count + 1))
            if [ $fail_count -gt 3 ]; then
                log_error "Too many failures. Shutting down."
                exit 1
            fi
            
            log_info "Attempting restart..."
            phase_ship
        fi
        
        sleep 5
    done
}

# ─────────────────────────────────────────────────────────────────────────────
# MAIN EXECUTION
# ─────────────────────────────────────────────────────────────────────────────
main() {
    print_banner
    
    phase_spec
    phase_build
    phase_verify
    phase_ship
    phase_run
}

# Run if executed directly
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
