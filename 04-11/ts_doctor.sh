#!/bin/bash
# MTS Utility: Tailscale Connectivity Doctor (Userspace Edition)

# Auto-detect Tailscale socket
if [ -S "/var/run/tailscale/tailscaled.sock" ]; then
    TS_SOCKET="/var/run/tailscale/tailscaled.sock"
elif [ -S "/tmp/tailscaled.sock" ]; then
    TS_SOCKET="/tmp/tailscaled.sock"
else
    echo "[ERROR] Tailscale socket not found at /var/run/tailscale/tailscaled.sock or /tmp/tailscaled.sock"
    exit 1
fi
PROXY_PORT=11435
OLLAMA_PORT=11434
AUTH_HEADER="Authorization: Bearer founder-mode-unlocked"

log_info() { echo -e "\033[0;34m[INFO]\033[0m $1"; }
log_success() { echo -e "\033[0;32m[SUCCESS]\033[0m $1"; }
log_error() { echo -e "\033[0;31m[ERROR]\033[0m $1"; }

# 1. Environment Validation
log_info "Validating Environment..."
if [ ! -S "$TS_SOCKET" ]; then
    log_error "Tailscale socket not found at $TS_SOCKET"
    exit 1
fi

TS_IP=$(tailscale --socket=$TS_SOCKET ip -4)
log_info "Server Tailscale IP: $TS_IP"

# 2. Service Health Check
log_info "Checking Local Services..."
if ! curl -s http://localhost:$OLLAMA_PORT/api/tags > /dev/null; then
    log_error "Ollama (11434) is UNREACHABLE."
else
    log_success "Ollama is alive."
fi

if ! curl -s -H "$AUTH_HEADER" http://localhost:$PROXY_PORT/v1/models > /dev/null; then
    log_error "Nginx Proxy (11435) is UNREACHABLE or Auth failed."
else
    log_success "Nginx Proxy is alive."
fi

# 3. Force Reset Tailscale Serve
log_info "Resetting Tailscale Serve configuration..."
tailscale --socket=$TS_SOCKET serve --reset > /dev/null 2>&1

# 4. Critical Fix: Serve via TCP (Bypasses HTTPS/TLS Overhead for pure proxying)
log_info "Initiating Persistent TCP Tunnel on $PROXY_PORT..."
# We use nohup to ensure it survives the session
nohup tailscale --socket=$TS_SOCKET serve --tcp $PROXY_PORT 127.0.0.1:$PROXY_PORT > /tmp/ts_serve_background.log 2>&1 &
sleep 3

# 5. Verification
log_info "Verifying Tunnel Status..."
if tailscale --socket=$TS_SOCKET serve status | grep -q "tcp://"; then
    log_success "Tunnel is active (TCP Mode)."
else
    log_error "Tunnel failed to start. Check /tmp/ts_serve_background.log"
fi

# 6. Final Loopback Test
log_info "Performing final loopback test through Tailscale IP..."
RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" -H "$AUTH_HEADER" http://$TS_IP:$PROXY_PORT/v1/models)
if [ "$RESPONSE" == "200" ]; then
    log_success "REACHABLE via Tailscale IP ($TS_IP:$PROXY_PORT) with HTTP 200."
else
    log_error "STILL UNREACHABLE via Tailscale IP (Got $RESPONSE)."
fi

echo "------------------------------------------------"
echo "MTS STATUS REPORT"
echo "Node Name: $(hostname)"
echo "Tailscale IP: $TS_IP"
echo "Access Command: curl -H \"$AUTH_HEADER\" http://$TS_IP:$PROXY_PORT/v1/models"
echo "------------------------------------------------"
