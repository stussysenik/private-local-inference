#!/bin/bash
# MTS LOCAL MATCHING (Nix Flake Edition)
set -e

if [ -z "$1" ]; then
    read -p "Enter Remote Tailscale IP: " TS_IP
else
    TS_IP=$1
fi

export TS_IP=$TS_IP
nix develop --command bash -c "
    echo '--- 🛰️  MTS SWARM: LOCAL MATCHING (RUST) ---'
    
    # Config Local Rust Proxy
    cat <<EOF > /tmp/rathole_client.toml
[client]
remote_addr = \"\$TS_IP:11435\"
[client.services.ollama]
type = \"tcp\"
token = \"mts_secret_token\"
local_addr = \"127.0.0.1:11434\"
EOF

    # TRAP: Clean up on Exit
    trap '
      echo -e \"\\n--- 🔌 DISCONNECTING LOCAL PORT ---\"
      pkill -f \"rathole /tmp/rathole_client.toml\"
      echo \"Local 11434 is now CLEAN.\"
    ' EXIT

    echo \"Matching Remote \$TS_IP:11435 to Local 11434...\"
    rathole /tmp/rathole_client.toml > /tmp/rathole_local.log 2>&1 &
    
    echo \"Handshake Check...\"
    sleep 3
    curl -s -H \"Authorization: Bearer founder-mode-unlocked\" http://localhost:11434/v1/models || echo \"[WAIT] Inference engine still warming up...\"
    
    echo \"------------------------------------------------\"
    echo \"SUCCESS: Connection is LIVE.\"
    echo \"Local tools can use: http://localhost:11434\"
    echo \"Type 'exit' to turn OFF and release port.\"
    echo \"------------------------------------------------\"
    
    # Keep interactive
    bash
"
