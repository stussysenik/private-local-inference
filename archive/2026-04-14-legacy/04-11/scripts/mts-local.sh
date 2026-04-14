#!/usr/bin/env bash
# ═══════════════════════════════════════════════════════════════════════════════
# MTS SWARM: LOCAL CLIENT
# One-Command Connection to Remote Inference Node
#
# Agent-Skills Applied:
#   - api-and-interface-design: Clean contract between local/remote
#   - debugging-and-error-recovery: 5-step triage on connection failure
#   - ci-cd-and-automation: Shift Left - validate before connect
#
# Usage:
#   nix run .#local -- <remote_ip>
#   OR
#   ./scripts/mts-local.sh <remote_tailscale_ip>
#
# Examples:
#   ./mts-local.sh 100.x.x.x
#   ./mts-local.sh 100.x.x.x 11435
# ═══════════════════════════════════════════════════════════════════════════════

set -euo pipefail

# ─────────────────────────────────────────────────────────────────────────────
# CONFIGURATION
# ─────────────────────────────────────────────────────────────────────────────
REMOTE_IP="${1:-}"
REMOTE_PORT="${2:-11435}"
TOKEN="${MTS_TOKEN:-mts_secret_token}"
LOCAL_PORT="${LOCAL_PORT:-11434}"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

# ─────────────────────────────────────────────────────────────────────────────
# UTILITY FUNCTIONS
# ─────────────────────────────────────────────────────────────────────────────
log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_ok() { echo -e "${GREEN}[OK]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }
log_cmd() { echo -e "${CYAN}$1${NC}"; }

print_banner() {
    echo ""
    echo "╔════════════════════════════════════════════════════════════════╗"
    echo "║  🛰️  MTS SWARM: LOCAL CLIENT v1.0.0                           ║"
    echo "║  Connect to Remote Inference Node                             ║"
    echo "╚════════════════════════════════════════════════════════════════╝"
    echo ""
}

print_disconnect_banner() {
    echo ""
    echo "╔════════════════════════════════════════════════════════════════╗"
    echo "║  🔌 DISCONNECTING LOCAL PORT                                   ║"
    echo "╚════════════════════════════════════════════════════════════════╝"
}

print_usage() {
    echo "Usage:"
    echo "  $0 <remote_tailscale_ip> [remote_port]"
    echo ""
    echo "Examples:"
    echo "  $0 100.x.x.x"
    echo "  $0 100.x.x.x 11435"
    echo ""
    echo "Environment Variables:"
    echo "  MTS_TOKEN      - Authentication token (default: mts_secret_token)"
    echo "  LOCAL_PORT     - Local port to bind (default: 11434)"
    echo ""
    echo "Get your remote Tailscale IP by running 'tailscale ip -4' on the server."
}

# ─────────────────────────────────────────────────────────────────────────────
# PHASE 1: SPEC - Parse and Validate Arguments
# ─────────────────────────────────────────────────────────────────────────────
phase_spec() {
    log_info "📋 PHASE 1/4: Validating configuration..."
    
    if [ -z "$REMOTE_IP" ]; then
        log_error "Remote IP not provided"
        echo ""
        print_usage
        exit 1
    fi
    
    # Validate IP format (basic check)
    if [[ ! "$REMOTE_IP" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        log_warn "IP format looks unusual. Expected: 100.x.x.x (Tailscale)"
    fi
    
    log_info "Remote: $REMOTE_IP:$REMOTE_PORT"
    log_info "Local:  127.0.0.1:$LOCAL_PORT"
    log_ok "Configuration valid"
}

# ─────────────────────────────────────────────────────────────────────────────
# PHASE 2: BUILD - Setup Tunnel Configuration
# ─────────────────────────────────────────────────────────────────────────────
phase_build() {
    log_info "🔨 PHASE 2/4: Building tunnel configuration..."
    
    # Create working directory
    mkdir -p /tmp/mts-swarm
    
    # Create rathole client config
    cat > /tmp/mts-swarm/rathole-client.toml <<EOF
[client]
remote_addr = "$REMOTE_IP:$REMOTE_PORT"

[client.services.ollama]
type = "tcp"
token = "$TOKEN"
local_addr = "127.0.0.1:$LOCAL_PORT"
EOF
    
    log_ok "Tunnel configuration created"
    
    # Check for rathole
    if ! command -v rathole &> /dev/null; then
        log_info "Installing rathole via nix..."
        if ! nix-shell -p rathole --run "rathole --version" 2>/dev/null; then
            log_error "Failed to install rathole. Install manually:"
            log_cmd "  cargo install rathole"
            exit 1
        fi
    fi
    log_ok "Rathole available"
}

# ─────────────────────────────────────────────────────────────────────────────
# PHASE 3: VERIFY - Test Connectivity and Debug
# ─────────────────────────────────────────────────────────────────────────────
phase_verify() {
    log_info "✅ PHASE 3/4: Verifying connectivity..."
    
    # Step 1: Check if remote host is reachable
    log_info "Testing network path to $REMOTE_IP..."
    
    if command -v ping &> /dev/null; then
        if ping -c 1 -W 5 "$REMOTE_IP" > /dev/null 2>&1; then
            log_ok "Host is reachable via ICMP"
        else
            log_warn "Host not responding to ping (may still work)"
        fi
    fi
    
    # Step 2: Check if port is open
    if command -v nc &> /dev/null; then
        if nc -z -w5 "$REMOTE_IP" "$REMOTE_PORT" 2>/dev/null; then
            log_ok "Port $REMOTE_PORT is open on remote"
        else
            log_warn "Port $REMOTE_PORT not responding (tunnel may still work)"
        fi
    fi
    
    # Step 3: Verify local port is available
    if lsof -Pi :$LOCAL_PORT -sTCP:LISTEN -t > /dev/null 2>&1; then
        log_warn "Port $LOCAL_PORT is already in use!"
        log_info "Checking what's using it..."
        lsof -Pi :$LOCAL_PORT -sTCP:LISTEN
        
        read -p "Kill existing process? (y/N) " -n 1 -r
        echo
        if [[ $REPLY =~ ^[Yy]$ ]]; then
            kill $(lsof -Pi :$LOCAL_PORT -sTCP:LISTEN -t) 2>/dev/null || true
            sleep 1
        else
            log_error "Cannot bind to port $LOCAL_PORT. Exiting."
            exit 1
        fi
    fi
    
    log_ok "Local port $LOCAL_PORT is available"
}

# ─────────────────────────────────────────────────────────────────────────────
# PHASE 4: CONNECT - Establish Tunnel with Error Recovery
# ─────────────────────────────────────────────────────────────────────────────
phase_connect() {
    log_info "🔌 PHASE 4/4: Establishing tunnel..."
    
    # Cleanup handler - prevent double execution
    CLEANUP_DONE=0
    cleanup() {
        if [ $CLEANUP_DONE -eq 1 ]; then
            return
        fi
        CLEANUP_DONE=1
        
        print_disconnect_banner
        
        log_info "Stopping rathole client..."
        pkill -f "rathole.*client" 2>/dev/null || true
        
        log_ok "Disconnected. Local port $LOCAL_PORT is now CLEAN."
        exit 0
    }
    
    trap cleanup INT TERM EXIT
    
    # Start rathole client
    rathole /tmp/mts-swarm/rathole-client.toml > /tmp/mts-swarm/rathole-client.log 2>&1 &
    RATHOLE_PID=$!
    log_ok "Rathole client started (PID: $RATHOLE_PID)"
    
    # Wait for tunnel
    log_info "Waiting for tunnel handshake (5s)..."
    sleep 5
    
    # Verify process is still running
    if ! kill -0 $RATHOLE_PID 2>/dev/null; then
        log_error "Tunnel process died immediately!"
        log_info "Last log lines:"
        tail -10 /tmp/mts-swarm/rathole-client.log 2>/dev/null || true
        exit 1
    fi
}

# ─────────────────────────────────────────────────────────────────────────────
# PHASE 5: HEALTH CHECK - Validate Inference Endpoint
# ─────────────────────────────────────────────────────────────────────────────
phase_health_check() {
    log_info "🩺 Running health checks..."
    
    local base_url="http://127.0.0.1:$LOCAL_PORT"
    local max_retries=5
    local retry=0
    
    # Try health endpoint
    while [ $retry -lt $max_retries ]; do
        if curl -s "$base_url/health" > /dev/null 2>&1; then
            log_ok "Health endpoint responding"
            break
        fi
        retry=$((retry + 1))
        sleep 2
    done
    
    # Try models endpoint
    local models_response
    models_response=$(curl -s "$base_url/v1/models" 2>/dev/null || echo "")
    
    if [ -n "$models_response" ]; then
        log_ok "Models endpoint responding"
        
        # Extract model names
        local model_count
        model_count=$(echo "$models_response" | jq -r '.data | length' 2>/dev/null || echo "0")
        
        if [ "$model_count" != "0" ]; then
            log_info "Available models ($model_count):"
            echo "$models_response" | jq -r '.data[].id' 2>/dev/null | while read -r model; do
                echo "  • $model"
            done
        fi
    else
        log_warn "Models endpoint not responding (may still be warming up)"
    fi
    
    # Test inference with a simple request
    log_info "Testing inference..."
    local test_response
    test_response=$(curl -s -X POST "$base_url/v1/completions" \
        -H "Content-Type: application/json" \
        -d '{
            "model": "gemma-4-31B-it",
            "prompt": "Hello",
            "max_tokens": 5
        }' 2>/dev/null || echo "")
    
    if [ -n "$test_response" ]; then
        log_ok "Inference test successful"
    else
        log_warn "Inference test inconclusive (may need more warmup)"
    fi
}

# ─────────────────────────────────────────────────────────────────────────────
# PHASE 6: RUN - Interactive Mode
# ─────────────────────────────────────────────────────────────────────────────
phase_run() {
    echo ""
    echo "╔════════════════════════════════════════════════════════════════╗"
    echo "║  🟢 CONNECTION ESTABLISHED                                     ║"
    echo "╠════════════════════════════════════════════════════════════════╣"
    printf "║  Local API:    http://127.0.0.1:%-30s ║\n" "$LOCAL_PORT/v1"
    printf "║  Remote:       %-47s ║\n" "$REMOTE_IP:$REMOTE_PORT"
    echo "╠════════════════════════════════════════════════════════════════╣"
    echo "║  Quick Test Commands:                                          ║"
    echo "║                                                                ║"
    echo "║  # List models                                                 ║"
    log_cmd "  curl http://127.0.0.1:$LOCAL_PORT/v1/models"
    echo "║                                                                ║"
    echo "║  # Simple completion                                           ║"
    log_cmd "  curl http://127.0.0.1:$LOCAL_PORT/v1/completions \\"
    log_cmd "    -H 'Content-Type: application/json' \\"
    log_cmd "    -d '{\"model\":\"gemma-4-31b-it\",\"prompt\":\"Hello\"}'"
    echo "║                                                                ║"
    echo "║  # Chat completion                                             ║"
    log_cmd "  curl http://127.0.0.1:$LOCAL_PORT/v1/chat/completions \\"
    log_cmd "    -H 'Content-Type: application/json' \\"
    log_cmd "    -d '{\"model\":\"gemma-4-31b-it\",\"messages\":[{\"role\":\"user\",\"content\":\"Hi\"}]}'"
    echo "╠════════════════════════════════════════════════════════════════╣"
    echo "║  Press Ctrl+C to disconnect                                    ║"
    echo "╚════════════════════════════════════════════════════════════════╝"
    echo ""
    
    # Keep alive with health monitoring
    local fail_count=0
    while true; do
        if ! kill -0 $RATHOLE_PID 2>/dev/null; then
            log_error "Tunnel process died!"
            fail_count=$((fail_count + 1))
            
            if [ $fail_count -gt 3 ]; then
                log_error "Too many failures. Exiting."
                exit 1
            fi
            
            log_info "Attempting reconnect ($fail_count/3)..."
            phase_connect
        fi
        
        sleep 10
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
    phase_connect
    phase_health_check
    phase_run
}

# Show help
if [[ "$REMOTE_IP" == "-h" || "$REMOTE_IP" == "--help" ]]; then
    print_banner
    print_usage
    exit 0
fi

# Run if executed directly
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
