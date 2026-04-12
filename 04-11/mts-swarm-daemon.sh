#!/bin/bash
# MTS Swarm Daemon v2.0 - Tailscale-First Architecture
# Runs inference server with mandatory Tailscale HTTPS tunnel
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Source core library
source "$SCRIPT_DIR/lib/mts-core.sh"

# Source nix environment (required when running outside of interactive shell)
if [ -e '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh' ]; then
    . '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh'
fi

# Verify nix-shell is available
if ! command -v nix-shell &> /dev/null; then
    export PATH="/home/ubuntu/.nix-profile/bin:/nix/var/nix/profiles/default/bin:$PATH"
fi

# Configuration
MODEL_FILE="${MODEL_FILE:-/mnt/data/models/gemma-4-31B-it-Q4_K_M.gguf}"
PORT="${PORT:-11434}"
CTX_SIZE="${CTX_SIZE:-262144}"
PROJECT_DIR="$SCRIPT_DIR"

# Print startup banner
print_banner "STARTING"

# ═══════════════════════════════════════════════════════════════════════════════
# PHASE 1: TAILSCALE VALIDATION (MANDATORY)
# ═══════════════════════════════════════════════════════════════════════════════
log_info "═══════════════════════════════════════════════════════════════"
log_info "PHASE 1: Tailscale Validation (REQUIRED)"
log_info "═══════════════════════════════════════════════════════════════"

if ! validate_tailscale; then
    log_error "Tailscale is mandatory for MTS operation"
    log_error "Please ensure Tailscale is installed, running, and authenticated"
    exit 1
fi

TS_IP=$(get_tailscale_ip)
TS_FQDN=$(get_tailscale_fqdn)
TS_HOSTNAME=$(get_tailscale_hostname)

log_success "Tailscale validated: $TS_HOSTNAME ($TS_IP)"

# ═══════════════════════════════════════════════════════════════════════════════
# PHASE 2: PRE-FLIGHT CHECKS
# ═══════════════════════════════════════════════════════════════════════════════
log_info "═══════════════════════════════════════════════════════════════"
log_info "PHASE 2: Pre-flight Checks"
log_info "═══════════════════════════════════════════════════════════════"

# Verify model exists
if [ ! -f "$MODEL_FILE" ]; then
    log_error "Model not found at $MODEL_FILE"
    exit 1
fi
log_success "Model file verified: $(basename "$MODEL_FILE")"

# Verify llama-server exists
SERVER_BIN="$PROJECT_DIR/llama.cpp/build/bin/llama-server"
if [ ! -f "$SERVER_BIN" ]; then
    log_error "llama-server not found at $SERVER_BIN"
    exit 1
fi
log_success "llama-server binary verified"

# Create runtime directories
mkdir -p /tmp/mts-swarm

# ═══════════════════════════════════════════════════════════════════════════════
# PHASE 3: CLEANUP ANY EXISTING PROCESSES
# ═══════════════════════════════════════════════════════════════════════════════
log_info "═══════════════════════════════════════════════════════════════"
log_info "PHASE 3: Cleanup"
log_info "═══════════════════════════════════════════════════════════════"

# Kill any existing llama-server
if pgrep -f "llama-server" > /dev/null; then
    log_info "Stopping existing llama-server..."
    pkill -f "llama-server" || true
    sleep 2
fi

# Reset tailscale serve
tailscale --socket="$TS_SOCKET" serve --reset > /dev/null 2>&1 || true
log_success "Cleanup complete"

# ═══════════════════════════════════════════════════════════════════════════════
# PHASE 4: START INFERENCE SERVER
# ═══════════════════════════════════════════════════════════════════════════════
log_info "═══════════════════════════════════════════════════════════════"
log_info "PHASE 4: Starting Inference Server"
log_info "═══════════════════════════════════════════════════════════════"

# Set up CUDA library path
export LD_LIBRARY_PATH="/usr/local/cuda/lib64:/run/opengl-driver/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

log_info "Starting llama.cpp server..."
log_info "  Model: $(basename "$MODEL_FILE")"
log_info "  Port: $PORT"
log_info "  Context: $CTX_SIZE"
log_info "  GPU Layers: 99 (full offloading)"

# Run llama-server with optimizations
# Optimizations: --flash-attn on (Flash Attention), -ub 1024 (micro-batch), -cb (continuous batching)
# KV cache: q8_0 for better quality and speed (uses ~4GB more VRAM)
$SERVER_BIN \
    -m "$MODEL_FILE" \
    --port "$PORT" \
    -c "$CTX_SIZE" \
    -ngl 99 \
    --host 127.0.0.1 \
    --cache-type-k q8_0 \
    --cache-type-v q8_0 \
    --flash-attn on \
    -ub 1024 \
    -cb \
    > /tmp/mts-swarm/inference.log 2>&1 &

SERVER_PID=$!
log_success "Inference server started (PID: $SERVER_PID)"

# Wait for server to be ready
if ! wait_for_inference "$PORT" 60; then
    log_error "Inference server failed to start"
    tail -30 /tmp/mts-swarm/inference.log
    exit 1
fi

# ═══════════════════════════════════════════════════════════════════════════════
# PHASE 5: CONFIGURE TAILSCALE HTTPS SERVE
# ═══════════════════════════════════════════════════════════════════════════════
log_info "═══════════════════════════════════════════════════════════════"
log_info "PHASE 5: Configuring Tailscale HTTPS"
log_info "═══════════════════════════════════════════════════════════════"

if setup_tailscale_serve "$PORT"; then
    log_success "HTTPS tunnel active"
else
    log_error "Failed to configure Tailscale serve"
    exit 1
fi

# ═══════════════════════════════════════════════════════════════════════════════
# PHASE 6: FINAL VERIFICATION
# ═══════════════════════════════════════════════════════════════════════════════
log_info "═══════════════════════════════════════════════════════════════"
log_info "PHASE 6: Final Verification"
log_info "═══════════════════════════════════════════════════════════════"

# Quick API test
if curl -s "http://127.0.0.1:$PORT/v1/models" > /dev/null 2>&1; then
    MODEL_NAME=$(curl -s "http://127.0.0.1:$PORT/v1/models" | grep -o '"id":"[^"]*"' | head -1 | cut -d'"' -f4)
    log_success "Inference API: OK ($MODEL_NAME)"
else
    log_error "Inference API check failed"
    exit 1
fi

# Verify Tailscale serve
SERVE_STATUS=$(tailscale --socket="$TS_SOCKET" serve status 2>/dev/null | grep "^https://" || echo "NOT ACTIVE")
if echo "$SERVE_STATUS" | grep -q "^https://"; then
    log_success "Tailscale HTTPS: OK"
else
    log_error "Tailscale HTTPS verification failed"
    exit 1
fi

# ═══════════════════════════════════════════════════════════════════════════════
# STATUS: ONLINE
# ═══════════════════════════════════════════════════════════════════════════════
print_banner "ONLINE"

echo ""
echo "╔════════════════════════════════════════════════════════════════╗"
echo "║                    🚀 MTS SWARM IS LIVE                        ║"
echo "╠════════════════════════════════════════════════════════════════╣"
echo "║  Model:      $(basename "$MODEL_FILE" | cut -c1-40)"
echo "║  Context:    $CTX_SIZE tokens"
echo "║  GPU Layers: 99 (full offloading)"
echo "╠════════════════════════════════════════════════════════════════╣"
echo "║  LOCAL ACCESS                                                  ║"
echo "║  http://127.0.0.1:$PORT/v1                                     ║"
echo "╠════════════════════════════════════════════════════════════════╣"
echo "║  TAILSCALE ACCESS (Secure)                                     ║"
echo "║  https://$TS_FQDN/"
echo "║  Tailscale IP: $TS_IP"
echo "╠════════════════════════════════════════════════════════════════╣"
echo "║  API ENDPOINTS                                                 ║"
echo "║  /v1/models      - List available models                       ║"
echo "║  /v1/chat/completions - Chat inference                         ║"
echo "║  /v1/completions - Text completion                             ║"
echo "╠════════════════════════════════════════════════════════════════╣"
echo "║  LOGS: /tmp/mts-swarm/inference.log                            ║"
echo "║  PID:  $SERVER_PID                                              ║"
echo "╚════════════════════════════════════════════════════════════════╝"
echo ""

# ═══════════════════════════════════════════════════════════════════════════════
# DAEMON LOOP
# ═══════════════════════════════════════════════════════════════════════════════

# Cleanup function
cleanup() {
    echo ""
    log_info "═══════════════════════════════════════════════════════════════"
    log_info "Shutting down MTS Swarm..."
    log_info "═══════════════════════════════════════════════════════════════"
    
    # Kill inference server
    if kill -0 "$SERVER_PID" 2>/dev/null; then
        log_info "Stopping inference server (PID: $SERVER_PID)..."
        kill -TERM "$SERVER_PID" 2>/dev/null || true
        wait "$SERVER_PID" 2>/dev/null || true
    fi
    
    # Reset tailscale serve
    log_info "Resetting Tailscale serve..."
    tailscale --socket="$TS_SOCKET" serve --reset > /dev/null 2>&1 || true
    
    log_success "Shutdown complete"
    exit 0
}

trap cleanup SIGTERM SIGINT EXIT

# Keep daemon alive
while true; do
    # Check if inference server is still running
    if ! kill -0 "$SERVER_PID" 2>/dev/null; then
        log_error "ERROR: Inference server (PID: $SERVER_PID) died unexpectedly"
        log_error "Last 20 log lines:"
        tail -20 /tmp/mts-swarm/inference.log
        exit 1
    fi
    
    # Heartbeat log every 5 minutes
    sleep 300
    log_info "Heartbeat: Inference server healthy (PID: $SERVER_PID)"
done
