# ═══════════════════════════════════════════════════════════════════════════════
# default.nix - Pure Nix expression for instant reproducibility
#
# Usage:
#   nix-shell                    # Enter dev environment
#   nix-shell --run "spinup"     # One-shot spinup
#   nix run .#spinup             # Run directly (flakes)
#
# This file IS the recipe. It declaratively specifies:
# - Exact package versions
# - Build flags
# - Environment variables
# - The complete system state
# ═══════════════════════════════════════════════════════════════════════════════

{ pkgs ? import <nixpkgs> {
    config.allowUnfree = true;
    config.cudaSupport = true;
  }
}:

let
  # llama.cpp with specific configuration
  llama-cpp-mts = pkgs.llama-cpp.overrideAttrs (old: {
    cmakeFlags = old.cmakeFlags or [] ++ [
      "-DGGML_CUDA=ON"
      "-DGGML_CUDA_FA=ON"
      "-DGGML_CUDA_GRAPHS=ON"
      "-DCMAKE_BUILD_TYPE=Release"
    ];
    
    buildInputs = old.buildInputs or [] ++ [
      pkgs.cudaPackages.cuda_cudart
      pkgs.cudaPackages.cuda_cccl
    ];
  });
  
  # MTS scripts as a package
  mts-scripts = pkgs.stdenvNoCC.mkDerivation {
    name = "mts-scripts";
    version = "2.1.0";
    src = ./.;
    
    buildPhase = "true";
    
    installPhase = ''
      mkdir -p $out/bin $out/share/mts
      
      # Install scripts
      for script in bin/mts dayturn.sh download-model.sh mts-status.sh; do
        if [ -f "$script" ]; then
          install -Dm755 "$script" "$out/bin/$(basename "$script" .sh)"
        fi
      done
      
      # Rename dayturn.sh and download-model.sh to remove .sh
      mv "$out/bin/dayturn" "$out/bin/dayturn" 2>/dev/null || true
      mv "$out/bin/download-model" "$out/bin/download-model" 2>/dev/null || true
      
      # Install libs and configs
      cp -r lib $out/share/mts/ 2>/dev/null || true
      cp -r scripts $out/share/mts/ 2>/dev/null || true
      cp -r config $out/share/mts/ 2>/dev/null || true
      
      # Patch scripts to find libs
      for bin in $out/bin/*; do
        if [ -f "$bin" ]; then
          substituteInPlace "$bin" \
            --replace 'SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"' \
                    'SCRIPT_DIR="'"$out/share/mts'""' 2>/dev/null || true
        fi
      done
    '';
    
    meta = {
      description = "MTS Swarm - Ephemeral AI Inference";
      license = pkgs.lib.licenses.mit;
    };
  };
  
  # The complete environment
  mts-env = pkgs.buildEnv {
    name = "mts-env";
    paths = [
      # Core tools
      pkgs.git
      pkgs.curl
      pkgs.jq
      pkgs.tmux
      pkgs.gnumake
      pkgs.htop
      pkgs.nvtop
      
      # Networking
      pkgs.tailscale
      
      # Node.js for MCP servers
      pkgs.nodejs_20
      
      # GPU
      pkgs.cudaPackages.cudatoolkit
      
      # Fast downloads
      pkgs.aria2
      
      # Our custom packages
      llama-cpp-mts
      mts-scripts
    ];
    
    postBuild = ''
      # Create wrapper scripts with environment
      mkdir -p $out/share/mts-wrapper
      
      cat > $out/bin/spinup-nix << 'WRAPPER'
#!/usr/bin/env bash
set -e
export LD_LIBRARY_PATH="${pkgs.cudaPackages.cudatoolkit}/lib:${pkgs.linuxPackages.nvidia_x11}/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export CUDA_PATH="${pkgs.cudaPackages.cudatoolkit}"
exec ${mts-scripts}/bin/spinup "$@"
WRAPPER
      chmod +x $out/bin/spinup-nix
    '';
  };

in
pkgs.mkShell {
  name = "mts-swarm";
  
  buildInputs = [ mts-env ];
  
  shellHook = ''
    export PATH="${mts-scripts}/bin:$PATH"
    export LD_LIBRARY_PATH="${pkgs.cudaPackages.cudatoolkit}/lib:${pkgs.linuxPackages.nvidia_x11}/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    export CUDA_PATH="${pkgs.cudaPackages.cudatoolkit}"
    
    # Ensure state dirs
    mkdir -p /tmp/mts-swarm /mnt/data/models 2>/dev/null || true
    mkdir -p /mnt/data/dayturn-state 2>/dev/null || true
    
    # Welcome
    clear
    echo ""
    echo "╔══════════════════════════════════════════════════════════════╗"
    echo "║         🚀 MTS Swarm - Reproducible Environment              ║"
    echo "╚══════════════════════════════════════════════════════════════╝"
    echo ""
    
    if command -v nvidia-smi &>/dev/null; then
      echo "GPU: $(nvidia-smi --query-gpu=name --format=csv,noheader 2>/dev/null | head -1)"
    fi
    echo "CUDA: ${pkgs.cudaPackages.cudatoolkit.version}"
    echo "Node: $(node --version)"
    echo ""
    echo "╔══════════════════════════════════════════════════════════════╗"
    echo "║           ONE COMMAND TO RULE THEM ALL                       ║"
    echo "╚══════════════════════════════════════════════════════════════╝"
    echo ""
    echo "  ${PURPLE}spinup${NC}                   # Full setup → running system"
    echo ""
    echo "  Or step by step:"
    echo "    dayturn init"
    echo "    download-model gemma-4-31B-q4"
    echo "    mts up"
    echo ""
    echo "╔══════════════════════════════════════════════════════════════╗"
    echo "║   This environment IS the recipe. Exact same every time.     ║"
    echo "╚══════════════════════════════════════════════════════════════╝"
    echo ""
  '';
  
  # Also expose as attribute set for nix run
  passthru = {
    inherit llama-cpp-mts mts-scripts mts-env;
    
    # Apps for nix run
    apps = {
      spinup = {
        type = "app";
        program = "${mts-scripts}/bin/spinup";
      };
      mts = {
        type = "app";
        program = "${mts-scripts}/bin/mts";
      };
      dayturn = {
        type = "app";
        program = "${mts-scripts}/bin/dayturn";
      };
    };
  };
}
