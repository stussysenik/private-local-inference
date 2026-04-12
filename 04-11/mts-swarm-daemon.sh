#!/bin/bash
# MTS Swarm Daemon - Runs inference server and tunnel as a persistent service
set -euo pipefail

# Source nix environment (required when running outside of interactive shell)
if [ -e '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh' ]; then
    . '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh'
fi

# Verify nix-shell is available
if ! command -v nix-shell &> /dev/null; then
    # Fallback: manually add nix to PATH
    export PATH="/home/ubuntu/.nix-profile/bin:/nix/var/nix/profiles/default/bin:$PATH"
fi

# Configuration
MODEL_FILE="${MODEL_FILE:-/mnt/data/models/gemma-4-31B-it-Q4_K_M.gguf}"
PORT="${PORT:-11434}"
TUNNEL_PORT="${TUNNEL_PORT:-11435}"
CTX_SIZE="${CTX_SIZE:-262144}"
TS_SOCKET="${TS_SOCKET:-/tmp/tailscaled.sock}"
PROJECT_DIR="/home/ubuntu/private-local-inference/04-11"

# Dynamic port finder - finds next available port starting from base
find_available_port() {
    local base_port=$1
    local port=$base_port
    while ss -tln | grep -q ":${port} "; do
        ((port++))
        # Safety limit - don't scan forever
        if [ $port -gt $((base_port + 100)) ]; then
            log "❌ ERROR: Could not find available port in range $base_port-$port"
            exit 1
        fi
    done
    echo $port
}

# Find available service port (dynamic allocation)
SERVICE_PORT="${SERVICE_PORT:-$(find_available_port 11436)}"

# Logging helper
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1"
}

log "🔥 MTS SWARM DAEMON STARTING"

# Verify model exists
if [ ! -f "$MODEL_FILE" ]; then
    log "❌ ERROR: Model not found at $MODEL_FILE"
    exit 1
fi

# Verify llama-server exists
SERVER_BIN="$PROJECT_DIR/llama.cpp/build/bin/llama-server"
if [ ! -f "$SERVER_BIN" ]; then
    log "❌ ERROR: llama-server not found at $SERVER_BIN"
    exit 1
fi

# Create runtime directories
mkdir -p /tmp/mts-swarm

# Cleanup function for graceful shutdown
cleanup() {
    log "❄️  MTS SWARM DAEMON SHUTTING DOWN"
    
    # Kill inference server
    if [ -n "${SERVER_PID:-}" ] && kill -0 "$SERVER_PID" 2>/dev/null; then
        log "Stopping inference server (PID: $SERVER_PID)..."
        kill -TERM "$SERVER_PID" 2>/dev/null || true
        wait "$SERVER_PID" 2>/dev/null || true
    fi
    
    # Kill rathole
    if [ -n "${RATHOLE_PID:-}" ] && kill -0 "$RATHOLE_PID" 2>/dev/null; then
        log "Stopping rathole tunnel (PID: $RATHOLE_PID)..."
        kill -TERM "$RATHOLE_PID" 2>/dev/null || true
        wait "$RATHOLE_PID" 2>/dev/null || true
    fi
    
    # Reset tailscale
    if [ -S "$TS_SOCKET" ]; then
        log "Resetting Tailscale serve..."
        tailscale --socket="$TS_SOCKET" serve --reset 2>/dev/null || true
    fi
    
    log "✅ Cleanup complete"
    exit 0
}

trap cleanup SIGTERM SIGINT EXIT

# Build rathole config
cat > /tmp/mts-swarm/rathole-server.toml <<EOF
[server]
bind_addr = "0.0.0.0:$TUNNEL_PORT"

[server.services.ollama]
type = "tcp"
token = "${MTS_TOKEN:-mts_secret_token}"
bind_addr = "127.0.0.1:$SERVICE_PORT"
EOF

# Start inference server
log "🚀 Starting llama.cpp inference server..."

# Set up CUDA library path - system CUDA is at /usr/local/cuda/lib64
export LD_LIBRARY_PATH="/usr/local/cuda/lib64:/run/opengl-driver/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

# Run llama-server directly with all GPU layers
$SERVER_BIN \
    -m "$MODEL_FILE" \
    --port "$PORT" \
    -c "$CTX_SIZE" \
    -ngl 99 \
    --host 0.0.0.0 \
    --cache-type-k q4_0 \
    --cache-type-v q4_0 \
    > /tmp/mts-swarm/inference.log 2>&1 &
SERVER_PID=$!
log "✅ Inference server started (PID: $SERVER_PID)"

# Wait for server to be ready
log "⏳ Waiting for inference server to warm up..."
for i in {1..30}; do
    if curl -s "http://localhost:$PORT/v1/models" > /dev/null 2>&1; then
        log "✅ Inference API responding"
        break
    fi
    if ! kill -0 "$SERVER_PID" 2>/dev/null; then
        log "❌ ERROR: Inference server died during startup"
        tail -20 /tmp/mts-swarm/inference.log
        exit 1
    fi
    sleep 1
done

# Start rathole tunnel
log "🚀 Starting rathole tunnel on port $TUNNEL_PORT..."
if command -v rathole &> /dev/null; then
    rathole /tmp/mts-swarm/rathole-server.toml > /tmp/mts-swarm/rathole.log 2>&1 &
    RATHOLE_PID=$!
else
    # Use nix-shell with exec so the PID is correct
    NIXPKGS_ALLOW_UNFREE=1 nix-shell -p rathole --run "exec rathole /tmp/mts-swarm/rathole-server.toml" > /tmp/mts-swarm/rathole.log 2>&1 &
    RATHOLE_PID=$!
fi
log "✅ Rathole tunnel started (PID: $RATHOLE_PID)"

# Configure Tailscale
if [ -S "$TS_SOCKET" ]; then
    TS_IP=$(tailscale --socket="$TS_SOCKET" ip -4 2>/dev/null || echo "unknown")
    log "🌐 Configuring Tailscale (IP: $TS_IP)..."
    tailscale --socket="$TS_SOCKET" serve --reset 2>/dev/null || true
    sleep 1
    tailscale --socket="$TS_SOCKET" serve --tcp "$SERVICE_PORT" "127.0.0.1:$SERVICE_PORT" 2>/dev/null || {
        log "⚠️  Tailscale serve failed, continuing without it"
    }
    log "✅ Tailscale configured"
else
    log "⚠️  Tailscale socket not found at $TS_SOCKET"
fi

# Print status
log "═══════════════════════════════════════════════════════════"
log "🟢 MTS SWARM IS HOT AND RUNNING"
log "═══════════════════════════════════════════════════════════"
log "Inference API: http://localhost:$PORT/v1"
log "Service Port:  $SERVICE_PORT (rathole exposed endpoint)"
log "Tunnel Port:   $TUNNEL_PORT (rathole control channel)"
log "Server PID:    $SERVER_PID"
log "Rathole PID:   $RATHOLE_PID"
log "Logs:          /tmp/mts-swarm/"
log "═══════════════════════════════════════════════════════════"

# Keep the daemon alive, monitoring child processes
while true; do
    # Check if inference server is still running
    if ! kill -0 "$SERVER_PID" 2>/dev/null; then
        log "❌ ERROR: Inference server (PID: $SERVER_PID) died unexpectedly"
        log "Last 20 log lines:"
        tail -20 /tmp/mts-swarm/inference.log
        exit 1
    fi
    
    # Check if rathole is still running
    if ! kill -0 "$RATHOLE_PID" 2>/dev/null; then
        log "❌ ERROR: Rathole tunnel (PID: $RATHOLE_PID) died unexpectedly"
        exit 1
    fi
    
    # Optional: log heartbeat every 5 minutes
    sleep 60
done
