#!/bin/bash
# MTS REMOTE IGNITION (A100) - v2.0 Tailscale-First
# Automatically configures Tailscale HTTPS serve
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Source core library for Tailscale functions
source "$SCRIPT_DIR/lib/mts-core.sh"

# Configuration
TS_SOCKET="${TS_SOCKET:-/tmp/tailscaled.sock}"
OLLAMA_PORT="${OLLAMA_PORT:-11434}"
TS_SERVE_PORT="${TS_SERVE_PORT:-443}"

echo "════════════════════════════════════════════════════════════════"
echo "           MTS REMOTE IGNITION (Tailscale-First)"
echo "════════════════════════════════════════════════════════════════"

# ═══════════════════════════════════════════════════════════════════════════════
# PHASE 1: TAILSCALE VALIDATION (MANDATORY)
# ═══════════════════════════════════════════════════════════════════════════════
echo ""
log_info "PHASE 1: Validating Tailscale (REQUIRED)..."

if ! validate_tailscale; then
    log_error "Tailscale is mandatory for MTS operation"
    log_info "Install: https://tailscale.com/download"
    log_info "Start:   sudo tailscaled --tun=userspace-networking --socket=$TS_SOCKET"
    log_info "Auth:    sudo tailscale up"
    exit 1
fi

TS_IP=$(get_tailscale_ip)
TS_FQDN=$(get_tailscale_fqdn)
TS_HOSTNAME=$(get_tailscale_hostname)

log_success "Tailscale validated: $TS_HOSTNAME ($TS_IP)"

# ═══════════════════════════════════════════════════════════════════════════════
# PHASE 2: ENSURE GOST IS AVAILABLE
# ═══════════════════════════════════════════════════════════════════════════════
echo ""
log_info "PHASE 2: Checking GOST tunnel..."

if [ ! -f "$HOME/gost" ]; then
    log_info "Downloading GOST binary..."
    curl -sL https://github.com/ginuerzh/gost/releases/download/v2.11.5/gost-linux-amd64-2.11.5.gz | gunzip > "$HOME/gost"
    chmod +x "$HOME/gost"
    log_success "GOST installed"
else
    log_success "GOST available"
fi

# ═══════════════════════════════════════════════════════════════════════════════
# PHASE 3: RESET EXISTING CONFIGURATION
# ═══════════════════════════════════════════════════════════════════════════════
echo ""
log_info "PHASE 3: Resetting existing configuration..."

# Kill existing GOST
pkill -f "gost -L tcp://:$TS_SERVE_PORT" 2>/dev/null || true

# Reset Tailscale serve (we'll reconfigure with HTTPS)
tailscale --socket="$TS_SOCKET" serve --reset > /dev/null 2>&1 || true
sleep 1

log_success "Reset complete"

# ═══════════════════════════════════════════════════════════════════════════════
# PHASE 4: VERIFY OLLAMA/LLAMA-SERVER IS RUNNING
# ═══════════════════════════════════════════════════════════════════════════════
echo ""
log_info "PHASE 4: Verifying inference server..."

if ! check_inference_api "$OLLAMA_PORT"; then
    log_error "No inference server detected on port $OLLAMA_PORT"
    log_info "Start the server first with: ./mts-swarm-daemon.sh"
    exit 1
fi

MODEL_INFO=$(curl -s "http://127.0.0.1:$OLLAMA_PORT/v1/models" 2>/dev/null | grep -o '"id":"[^"]*"' | head -1 | cut -d'"' -f4)
log_success "Inference server responding: $MODEL_INFO"

# ═══════════════════════════════════════════════════════════════════════════════
# PHASE 5: CONFIGURE TAILSCALE HTTPS SERVE
# ═══════════════════════════════════════════════════════════════════════════════
echo ""
log_info "PHASE 5: Configuring Tailscale HTTPS serve..."

if setup_tailscale_serve "$OLLAMA_PORT"; then
    log_success "HTTPS serve configured"
else
    log_error "Failed to configure Tailscale serve"
    exit 1
fi

# ═══════════════════════════════════════════════════════════════════════════════
# PHASE 6: START GOST TUNNEL (Fallback/Additional Port)
# ═══════════════════════════════════════════════════════════════════════════════
echo ""
log_info "PHASE 6: Starting GOST tunnel (port 11435)..."

nohup "$HOME/gost" -L "tcp://:11435/127.0.0.1:$OLLAMA_PORT" > /tmp/gost_remote.log 2>&1 &
sleep 2

if pgrep -f "gost -L tcp://:11435" > /dev/null; then
    log_success "GOST tunnel active on port 11435"
else
    log_warn "GOST tunnel failed to start (check /tmp/gost_remote.log)"
fi

# ═══════════════════════════════════════════════════════════════════════════════
# STATUS: ONLINE
# ═══════════════════════════════════════════════════════════════════════════════
echo ""
echo "════════════════════════════════════════════════════════════════"
echo "                    🚀 MTS REMOTE IS LIVE"
echo "════════════════════════════════════════════════════════════════"
echo ""
echo "  Tailscale IP:    $TS_IP"
echo "  Tailscale FQDN:  $TS_FQDN"
echo ""
echo "  ACCESS METHODS:"
echo "  ─────────────────────────────────────────────────────────────"
echo "  🔒 HTTPS (Secure):  https://$TS_FQDN/"
echo "  🌐 Tailnet HTTP:    http://$TS_IP:$OLLAMA_PORT/v1"
echo "  🔌 GOST Tunnel:     $TS_IP:11435 (fallback)"
echo ""
echo "  TEST COMMAND:"
echo "  curl https://$TS_FQDN/v1/models"
echo ""
echo "════════════════════════════════════════════════════════════════"

# Keep script running if requested
if [ "${1:-}" = "--keep-alive" ]; then
    log_info "Keeping script alive (Ctrl+C to exit)..."
    tail -f /dev/null
fi
