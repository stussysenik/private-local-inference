#!/bin/bash
# MTS RUST LOCAL (Laptop) - Powered by rathole
set -e

echo "--- STARTING MTS RUST LOCAL (rathole) ---"

# 1. Ensure rathole is available
if ! command -v rathole &> /dev/null && [ ! -f "./rathole" ]; then
    echo "Downloading rathole binary for local machine..."
    curl -sL https://github.com/rapiz1/rathole/releases/download/v0.5.0/rathole-x86_64-unknown-linux-gnu.zip -o ./rathole.zip
    unzip -o ./rathole.zip -d ./
    chmod +x ./rathole
    RATHOLE_BIN="./rathole"
else
    RATHOLE_BIN=$(command -v rathole || echo "./rathole")
fi

# 2. Get Remote IP
if [ -z "$1" ]; then
    read -p "Enter Remote Tailscale IP: " TS_IP
else
    TS_IP=$1
fi

# 3. Create rathole config
cat <<EOF > ./rathole_client.toml
[client]
remote_addr = "$TS_IP:11435"

[client.services.ollama]
type = "tcp"
token = "mts_secret_token"
local_addr = "127.0.0.1:11434"
EOF

# 4. Match Remote 11435 to Local 11434
echo "Matching Remote $TS_IP:11435 to Local 11434..."
pkill -f "rathole" || true
nohup $RATHOLE_BIN ./rathole_client.toml > /tmp/rathole_local.log 2>&1 &

# 5. Verification
echo "Verifying Connection..."
sleep 2
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -H "Authorization: Bearer founder-mode-unlocked" http://localhost:11434/v1/models)

if [ "$STATUS" == "200" ]; then
    echo "SUCCESS: Connection established to $TS_IP"
    echo "Your local tools can now use http://localhost:11434 (Matched via Rust Proxy)"
else
    echo "ERROR: Connection failed (HTTP $STATUS). Check /tmp/rathole_local.log"
fi
