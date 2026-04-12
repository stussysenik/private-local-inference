#!/bin/bash
# MTS REMOTE IGNITION (A100)
set -e

echo "--- STARTING MTS REMOTE TUNNEL ---"

# 1. Ensure GOST is available
if [ ! -f "$HOME/gost" ]; then
    echo "Downloading GOST binary..."
    curl -sL https://github.com/ginuerzh/gost/releases/download/v2.11.5/gost-linux-amd64-2.11.5.gz | gunzip > $HOME/gost
    chmod +x $HOME/gost
fi

# 2. Tailscale Configuration
TS_SOCKET="/tmp/tailscaled.sock"
TS_IP=$(tailscale --socket=$TS_SOCKET ip -4)

# 3. Reset Tailscale Serve
echo "Resetting Tailscale Serve..."
tailscale --socket=$TS_SOCKET serve --reset > /dev/null 2>&1

# 4. Launch GOST Headless (Port 11435 is our MTS entry point)
echo "Igniting GOST Tunnel (Port 11435)..."
pkill -f "gost -L tcp://:11435" || true
nohup $HOME/gost -L tcp://:11435/127.0.0.1:11434 > /tmp/gost_remote.log 2>&1 &

# 5. Expose via Tailscale TCP
echo "Exposing via Tailscale Mesh..."
tailscale --socket=$TS_SOCKET serve --tcp 11435 127.0.0.1:11435

echo "------------------------------------------------"
echo "MTS REMOTE IS LIVE"
echo "Tailscale IP: $TS_IP"
echo "MTS Port: 11435"
echo "------------------------------------------------"
