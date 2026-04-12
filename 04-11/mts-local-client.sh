#!/bin/bash
# MTS Local Client - Connects to remote inference server via rathole tunnel
set -e

REMOTE_IP="${1:-100.68.73.37}"
LOCAL_PORT="${LOCAL_PORT:-11434}"
REMOTE_TUNNEL_PORT="${REMOTE_TUNNEL_PORT:-11435}"
TOKEN="${MTS_TOKEN:-mts_secret_token}"

echo "═══════════════════════════════════════════════════════════"
echo "🛰️  MTS SWARM LOCAL CLIENT"
echo "═══════════════════════════════════════════════════════════"
echo "Remote: $REMOTE_IP:$REMOTE_TUNNEL_PORT"
echo "Local:  127.0.0.1:$LOCAL_PORT"
echo "═══════════════════════════════════════════════════════════"

# Check if local port is already in use
check_port() {
    if lsof -Pi :"$1" -sTCP:LISTEN -t >/dev/null 2>&1; then
        return 0
    elif ss -tln | grep -q ":$1 "; then
        return 0
    else
        return 1
    fi
}

if check_port "$LOCAL_PORT"; then
    echo "⚠️  Port $LOCAL_PORT is already in use!"
    echo "Checking what's using it..."
    lsof -Pi :"$LOCAL_PORT" -sTCP:LISTEN 2>/dev/null || ss -tlnp | grep ":$LOCAL_PORT"
    
    # Try to find next available port
    NEW_PORT=$((LOCAL_PORT + 1))
    while [ $NEW_PORT -lt 11500 ]; do
        if ! check_port "$NEW_PORT"; then
            echo ""
            echo "✅ Found available port: $NEW_PORT"
            read -p "Use port $NEW_PORT instead? (Y/n): " -n 1 -r
            echo
            if [[ $REPLY =~ ^[Nn]$ ]]; then
                echo "❌ Aborted. Please free port $LOCAL_PORT and try again."
                exit 1
            fi
            LOCAL_PORT=$NEW_PORT
            break
        fi
        ((NEW_PORT++))
    done
fi

# Create rathole client config
# The client connects to remote:11435 (tunnel port)
# and exposes the service locally on LOCAL_PORT
cat > /tmp/rathole-client.toml <<EOF
[client]
remote_addr = "$REMOTE_IP:$REMOTE_TUNNEL_PORT"
dial_timeout = 10
heartbeat_timeout = 40

[client.services.ollama]
type = "tcp"
token = "$TOKEN"
local_addr = "127.0.0.1:$LOCAL_PORT"
EOF

echo ""
echo "📝 Rathole client config created:"
cat /tmp/rathole-client.toml
echo ""

# Cleanup function
cleanup() {
    echo ""
    echo "🔌 Disconnecting tunnel..."
    if [ -n "${RATHOLE_PID:-}" ] && kill -0 "$RATHOLE_PID" 2>/dev/null; then
        kill -TERM "$RATHOLE_PID" 2>/dev/null || true
        wait "$RATHOLE_PID" 2>/dev/null || true
    fi
    echo "✅ Tunnel closed. Port $LOCAL_PORT is now free."
    exit 0
}

trap cleanup SIGINT SIGTERM EXIT

# Start rathole client
echo "🚀 Starting rathole client..."
if command -v rathole &> /dev/null; then
    rathole /tmp/rathole-client.toml > /tmp/rathole-client.log 2>&1 &
    RATHOLE_PID=$!
else
    echo "⚠️  rathole not in PATH, trying nix-shell..."
    nix-shell -p rathole --run "rathole /tmp/rathole-client.toml" > /tmp/rathole-client.log 2>&1 &
    RATHOLE_PID=$!
fi

echo "⏳ Waiting for tunnel to establish..."
sleep 3

# Check if rathole is running
if ! kill -0 "$RATHOLE_PID" 2>/dev/null; then
    echo "❌ ERROR: Rathole client failed to start!"
    echo "Log output:"
    cat /tmp/rathole-client.log 2>/dev/null || echo "(no log file)"
    exit 1
fi

echo "✅ Rathole client started (PID: $RATHOLE_PID)"
echo ""

# Wait for local port to be listening
echo "⏳ Waiting for local port $LOCAL_PORT..."
for i in {1..10}; do
    if check_port "$LOCAL_PORT"; then
        echo "✅ Local port $LOCAL_PORT is listening"
        break
    fi
    sleep 1
done

# Test connection
echo ""
echo "🧪 Testing connection to remote inference server..."
for i in {1..5}; do
    RESPONSE=$(curl -s http://127.0.0.1:$LOCAL_PORT/v1/models 2>/dev/null || echo "")
    if [ -n "$RESPONSE" ]; then
        echo "✅ Connection successful!"
        echo ""
        echo "📋 Available models:"
        echo "$RESPONSE" | jq -r '.data[].id' 2>/dev/null || echo "$RESPONSE"
        echo ""
        echo "═══════════════════════════════════════════════════════════"
        echo "🟢 TUNNEL ACTIVE"
        echo "═══════════════════════════════════════════════════════════"
        echo "Local endpoint: http://127.0.0.1:$LOCAL_PORT/v1"
        echo ""
        echo "Test with:"
        echo "  curl http://127.0.0.1:$LOCAL_PORT/v1/models"
        echo ""
        echo "Press Ctrl+C to disconnect"
        echo "═══════════════════════════════════════════════════════════"
        
        # Keep running
        while kill -0 "$RATHOLE_PID" 2>/dev/null; do
            sleep 1
        done
        echo "❌ Rathole process died unexpectedly"
        cat /tmp/rathole-client.log
        exit 1
    fi
    sleep 2
done

echo "⚠️  Could not verify connection. Showing logs:"
cat /tmp/rathole-client.log
exit 1
