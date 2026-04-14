{ pkgs ? import <nixpkgs> {} }:

pkgs.mkShell {
  buildInputs = [ pkgs.rathole pkgs.tailscale pkgs.curl pkgs.procps ];
  shellHook = ''
    echo "--- 🔥 MTS SWARM: IGNITING (A100) ---"
    
    # 1. Start Inference Engines
    if [ -f "./startup.sh" ]; then
        ./startup.sh
    fi

    # 2. Config Rust Proxy
    cat <<EOF > /tmp/rathole_server.toml
[server]
bind_addr = "0.0.0.0:11435"
[server.services.ollama]
type = "tcp"
token = "mts_secret_token"
bind_addr = "127.0.0.1:11434"
EOF

    # 3. Establish Tunnel Lifecycle
    echo "Exposing via Tailscale Mesh..."
    TS_SOCKET="/tmp/tailscaled.sock"
    tailscale --socket=$TS_SOCKET serve --reset > /dev/null 2>&1
    tailscale --socket=$TS_SOCKET serve --tcp 11435 127.0.0.1:11435
    
    # 4. TRAP: Clean up on Exit (The "Cool Down")
    trap '
      echo -e "\n--- ❄️  MTS SWARM: COOLING DOWN ---"
      pkill -f rathole
      pkill -f ollama
      pkill -f "beam.smp"
      tailscale --socket=$TS_SOCKET serve --reset
      echo "System is now COLD. Resources released."
    ' EXIT

    echo "------------------------------------------------"
    echo "MTS REMOTE IS HOT: $(tailscale --socket=$TS_SOCKET ip -4)"
    echo "READY: Logs flowing below. (Type 'exit' to turn off)"
    echo "------------------------------------------------"
    
    # Run rathole in foreground
    rathole /tmp/rathole_server.toml
  '';
}
