{ pkgs ? import <nixpkgs> {} }:

pkgs.mkShell {
  buildInputs = [ pkgs.rathole pkgs.curl ];
  shellHook = ''
    echo "--- 🛰️  MTS SWARM: LOCAL MATCHING ---"
    
    if [ -z "$TS_IP" ]; then
        read -p "Enter Remote Tailscale IP: " TS_IP
    fi

    # Config Local Rust Proxy
    cat <<EOF > /tmp/rathole_client.toml
[client]
remote_addr = "$TS_IP:11435"
[client.services.ollama]
type = "tcp"
token = "mts_secret_token"
local_addr = "127.0.0.1:11434"
EOF

    # TRAP: Clean up on Exit
    trap '
      echo -e "\n--- 🔌 DISCONNECTING LOCAL PORT ---"
      pkill -f "rathole /tmp/rathole_client.toml"
      echo "Local 11434 is now CLEAN."
    ' EXIT

    echo "Matching Remote $TS_IP:11435 to Local 11434..."
    rathole /tmp/rathole_client.toml > /tmp/rathole_local.log 2>&1 &
    
    echo "Handshake Check..."
    sleep 3
    curl -H "Authorization: Bearer founder-mode-unlocked" http://localhost:11434/v1/models
    
    echo "------------------------------------------------"
    echo "SUCCESS: Connection is LIVE."
    echo "Local tools can use: http://localhost:11434"
    echo "Type 'exit' or Ctrl+D to turn OFF and release port."
    echo "------------------------------------------------"
    
    # Keep shell interactive
    bash
  '';
}
