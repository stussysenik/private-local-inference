#!/bin/bash
# MTS RUST REMOTE (A100) - Powered by rathole
set -e

echo "--- STARTING MTS RUST REMOTE (rathole) ---"

# 1. Ensure rathole is available
if [ ! -f "$HOME/rathole" ]; then
    echo "Downloading rathole binary..."
    curl -sL https://github.com/rapiz1/rathole/releases/download/v0.5.0/rathole-x86_64-unknown-linux-gnu.zip -o $HOME/rathole.zip
    unzip -o $HOME/rathole.zip -d $HOME/
    chmod +x $HOME/rathole
fi

# 2. Create rathole config
cat <<EOF > $HOME/rathole_server.toml
[server]
bind_addr = "0.0.0.0:11435"

[server.services.ollama]
type = "tcp"
token = "mts_secret_token"
bind_addr = "127.0.0.1:11434"
EOF

# 3. Tailscale Configuration
# Auto-detect Tailscale socket
if [ -S "/var/run/tailscale/tailscaled.sock" ]; then
    TS_SOCKET="/var/run/tailscale/tailscaled.sock"
elif [ -S "/tmp/tailscaled.sock" ]; then
    TS_SOCKET="/tmp/tailscaled.sock"
else
    echo "[ERROR] Tailscale socket not found"
    exit 1
fi

TS_IP=$(tailscale --socket=$TS_SOCKET ip -4)

# 4. Launch rathole Headless
echo "Igniting rathole Server (Port 11435)..."
pkill -f "rathole" || true
nohup $HOME/rathole $HOME/rathole_server.toml > /tmp/rathole_server.log 2>&1 &

# 5. Expose via Tailscale
echo "Exposing via Tailscale Mesh..."
tailscale --socket=$TS_SOCKET serve --reset > /dev/null 2>&1
tailscale --socket=$TS_SOCKET serve --tcp 11435 127.0.0.1:11435

echo "------------------------------------------------"
echo "MTS RUST REMOTE IS LIVE"
echo "Tailscale IP: $TS_IP"
echo "MTS Port: 11435"
echo "------------------------------------------------"
