{ pkgs ? import <nixpkgs> {} }:

pkgs.mkShell {
  name = "mts-swarm-env";
  
  buildInputs = with pkgs; [
    # Core tools
    curl
    jq
    tmux
    
    # GPU support
    cudatoolkit
    linuxPackages.nvidia_x11
    
    # Networking
    tailscale
    
    # Node.js for MCP servers
    nodejs_20
    
    # Monitoring
    nvtop
    
    # Utilities
    git
    htop
    iotop
  ];
  
  shellHook = ''
    export PATH="${toString ./bin}:$PATH"
    export LD_LIBRARY_PATH="${pkgs.linuxPackages.nvidia_x11}/lib:${pkgs.cudatoolkit}/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    
    echo "═══════════════════════════════════════════════════════════"
    echo "  MTS Swarm Environment"
    echo "═══════════════════════════════════════════════════════════"
    echo ""
    echo "Available commands:"
    echo "  mts up          Start the swarm"
    echo "  mts down        Stop the swarm"  
    echo "  mts status      Check health"
    echo "  mts logs -f     Stream logs"
    echo ""
    echo "Quick start: mts doctor"
    echo "═══════════════════════════════════════════════════════════"
  '';
}
