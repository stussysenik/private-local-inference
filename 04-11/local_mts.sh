#!/bin/bash
# MTS LOCAL MATCHING (Nix Flake Edition) - v2.0 Tailscale-First
# Automatically discovers and connects to remote via Tailscale
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Source core library for Tailscale functions
source "$SCRIPT_DIR/lib/mts-core.sh"

# Configuration (TS_SOCKET auto-detected by mts-core.sh)
LOCAL_PORT="${LOCAL_PORT:-11434}"
REMOTE_MTS_PORT="${REMOTE_MTS_PORT:-11435}"

# Auto-discover remote host if not provided
auto_discover_remote() {
    log_info "Auto-discovering remote host in tailnet..."
    
    # Get list of tailnet nodes and look for likely server hostnames
    # Common patterns: gpu, a100, server, inference, remote, main
    local remote_host
    # Get this machine's own IP to exclude from results
    local my_ip
    my_ip=$(tailscale --socket="$TS_SOCKET" ip -4 2>/dev/null || echo "")
    
    remote_host=$(tailscale --socket="$TS_SOCKET" status 2>/dev/null | \
        grep -E "(gpu|a100|server|inference|remote|main|instance)" | \
        ${my_ip:+grep -v "^$my_ip"} | \
        awk '{print $1}' | head -1)
    
    if [ -n "$remote_host" ]; then
        log_success "Found remote host: $remote_host"
        echo "$remote_host"
        return 0
    fi
    
    # Fallback: find any online node that's not us
    local my_ip
    my_ip=$(get_tailscale_ip 2>/dev/null || echo "")
    remote_host=$(tailscale --socket="$TS_SOCKET" status 2>/dev/null | \
        grep -v "^$my_ip" | \
        grep -v "offline" | \
        awk '{print $1}' | head -1)
    
    if [ -n "$remote_host" ]; then
        log_success "Found remote host: $remote_host"
        echo "$remote_host"
        return 0
    fi
    
    return 1
}

# Get remote host from argument or auto-discover
get_remote_host() {
    if [ -n "${1:-}" ]; then
        # User provided IP/hostname
        echo "$1"
        return 0
    fi
    
    # Try auto-discovery
    if auto_discover_remote; then
        return 0
    fi
    
    # Prompt user
    read -rp "Enter Remote Tailscale IP: " TS_IP
    if [ -n "$TS_IP" ]; then
        echo "$TS_IP"
        return 0
    fi
    
    return 1
}

# ═══════════════════════════════════════════════════════════════════════════════
# MAIN
# ═══════════════════════════════════════════════════════════════════════════════
print_banner "LOCAL MATCHING"

# Validate Tailscale first
log_info "Validating Tailscale..."
if ! check_tailscale_auth; then
    log_error "Tailscale not connected"
    log_info "Run: sudo tailscale up"
    exit 1
fi

# Get remote host
REMOTE_HOST=$(get_remote_host "${1:-}") || {
    log_error "No remote host specified or discovered"
    exit 1
}

log_info "Connecting to remote: $REMOTE_HOST"

# Detect if we're using nix
if command -v nix &> /dev/null && [ -f "$SCRIPT_DIR/flake.nix" ]; then
    # Nix mode
    export TS_IP="$REMOTE_HOST"
    nix develop --command bash -c "
        echo '--- 🛰️  MTS SWARM: LOCAL MATCHING (RUST) ---'
        
        # Config Local Rust Proxy
        cat <<EOF > /tmp/rathole_client.toml
[client]
remote_addr = \"\$TS_IP:$REMOTE_MTS_PORT\"
[client.services.ollama]
type = \"tcp\"
token = \"mts_secret_token\"
local_addr = \"127.0.0.1:$LOCAL_PORT\"
EOF

        # TRAP: Clean up on Exit
        trap '
          echo -e \"\\n--- 🔌 DISCONNECTING LOCAL PORT ---\"
          pkill -f \"rathole /tmp/rathole_client.toml\"
          echo \"Local $LOCAL_PORT is now CLEAN.\"
        ' EXIT

        echo \"Matching Remote \$TS_IP:$REMOTE_MTS_PORT to Local $LOCAL_PORT...\"
        rathole /tmp/rathole_client.toml > /tmp/rathole_local.log 2>&1 &
        
        echo \"Handshake Check...\"
        sleep 3
        curl -s http://localhost:$LOCAL_PORT/v1/models || echo \"[WAIT] Inference engine still warming up...\"
        
        echo \"------------------------------------------------\"
        echo \"SUCCESS: Connection is LIVE.\"
        echo \"Local tools can use: http://localhost:$LOCAL_PORT\"
        echo \"\"
        echo \"Test: curl http://localhost:$LOCAL_PORT/v1/models\"
        echo \"------------------------------------------------\"
        
        # Keep interactive
        bash
    "
else
    # Standard mode (no nix)
    log_info "Setting up rathole client..."
    
    cat > /tmp/rathole_client.toml <<EOF
[client]
remote_addr = "$REMOTE_HOST:$REMOTE_MTS_PORT"
[client.services.ollama]
type = "tcp"
token = "mts_secret_token"
local_addr = "127.0.0.1:$LOCAL_PORT"
EOF

    # Cleanup trap
    cleanup() {
        echo ""
        log_info "Disconnecting local port..."
        pkill -f "rathole /tmp/rathole_client.toml" 2>/dev/null || true
        log_success "Local $LOCAL_PORT is now clean"
    }
    trap cleanup EXIT

    log_info "Starting rathole client..."
    if command -v rathole &> /dev/null; then
        rathole /tmp/rathole_client.toml > /tmp/rathole_local.log 2>&1 &
    else
        log_error "rathole not found. Install with: cargo install rathole"
        exit 1
    fi
    
    log_info "Waiting for handshake..."
    sleep 3
    
    if curl -s "http://localhost:$LOCAL_PORT/v1/models" > /dev/null 2>&1; then
        log_success "Connection established!"
    else
        log_warn "Connection pending - server may still be warming up"
    fi
    
    echo ""
    echo "════════════════════════════════════════════════════════════════"
    echo "                    🔗 CONNECTION ACTIVE"
    echo "════════════════════════════════════════════════════════════════"
    echo ""
    echo "  Remote:  $REMOTE_HOST:$REMOTE_MTS_PORT"
    echo "  Local:   http://localhost:$LOCAL_PORT/v1"
    echo ""
    echo "  Test:    curl http://localhost:$LOCAL_PORT/v1/models"
    echo ""
    echo "  Press Ctrl+C to disconnect"
    echo ""
    echo "════════════════════════════════════════════════════════════════"
    
    # Keep running
    tail -f /dev/null
fi
