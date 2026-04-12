{
  description = "MTS Swarm - Ephemeral AI Inference Infrastructure";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
        
        # MTS Swarm package
        mts-swarm = pkgs.stdenv.mkDerivation {
          name = "mts-swarm";
          version = "2.1.0";
          src = ./.;
          
          installPhase = ''
            mkdir -p $out/bin $out/share/mts-swarm
            
            # Install main scripts
            cp bin/mts $out/bin/
            cp dayturn.sh $out/bin/dayturn
            cp download-model.sh $out/bin/download-model
            cp mts-status.sh $out/bin/mts-status
            
            # Install libraries
            cp -r lib $out/share/mts-swarm/
            cp -r scripts $out/share/mts-swarm/
            
            # Install configs
            mkdir -p $out/etc/mts-swarm
            cp config/mts.conf.example $out/etc/mts-swarm/
            
            # Patch scripts to find libraries
            substituteInPlace $out/bin/mts \
              --replace 'SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"' \
                      'SCRIPT_DIR="'"$out/share/mts-swarm'""'
          '';
          
          meta = {
            description = "Model Training/Inference Swarm controller";
            license = pkgs.lib.licenses.mit;
          };
        };
        
        # llama.cpp with CUDA support
        llama-cpp-cuda = pkgs.llama-cpp.override {
          cudaSupport = true;
        };
        
      in
      {
        packages = {
          default = mts-swarm;
          mts-swarm = mts-swarm;
          llama-cpp = llama-cpp-cuda;
        };
        
        # Development shell with all dependencies
        devShells.default = pkgs.mkShell {
          name = "mts-swarm-env";
          
          buildInputs = with pkgs; [
            # Core tools
            git
            curl
            jq
            tmux
            gnumake
            
            # Inference
            llama-cpp-cuda
            
            # Networking
            tailscale
            
            # Node.js for MCP servers
            nodejs_20
            
            # GPU tools
            cudaPackages.cuda_nvcc
            linuxPackages.nvidia_x11
            nvtop
            
            # Utilities
            htop
            iotop
            aria2  # Fast downloads
            
            # Build tools
            cmake
            gcc
            stdenv.cc.cc.lib
          ];
          
          shellHook = ''
            export PATH="${toString ./bin}:$PATH"
            export LD_LIBRARY_PATH="${pkgs.linuxPackages.nvidia_x11}/lib:${pkgs.cudaPackages.cudatoolkit}/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
            export CUDA_PATH="${pkgs.cudaPackages.cudatoolkit}"
            
            # Ensure state directories exist
            mkdir -p /tmp/mts-swarm
            mkdir -p /mnt/data/models 2>/dev/null || true
            mkdir -p /mnt/data/dayturn-state 2>/dev/null || true
            
            clear
            echo ""
            echo "╔══════════════════════════════════════════════════════════════╗"
            echo "║           🚀 MTS Swarm - Ephemeral AI Infrastructure         ║"
            echo "╚══════════════════════════════════════════════════════════════╝"
            echo ""
            echo "  Model:     Gemma 4 31B Q4_K_M (configurable)"
            echo "  GPU:       $(nvidia-smi --query-gpu=name --format=csv,noheader 2>/dev/null | head -1 || echo 'Not detected')"
            echo "  CUDA:      ${pkgs.cudaPackages.cudatoolkit.version}"
            echo ""
            echo "  Quick start:"
            echo "    dayturn init              First-time setup"
            echo "    download-model gemma-4-31B-q4"
            echo "    mts up                    Start swarm"
            echo ""
            echo "  Workflow:"
            echo "    mts status                Check health"
            echo "    mts logs -f               Stream logs"
            echo "    mts doctor                Diagnose"
            echo ""
            echo "  Dayturn (ephemeral):"
            echo "    dayturn backup            Save state"
            echo "    dayturn restore           Restore state"
            echo "    dayturn teardown          Clean shutdown"
            echo ""
            echo "  Change model:"
            echo "    download-model <model>    Get new model"
            echo "    edit config/mts.conf      Configure"
            echo ""
            echo "╔══════════════════════════════════════════════════════════════╗"
            echo "  📝 Everything is code. Delete. Recreate. Exact same system."
            echo "╚══════════════════════════════════════════════════════════════╝"
            echo ""
          '';
        };
        
        # Apps for running directly
        apps = {
          mts = {
            type = "app";
            program = "${mts-swarm}/bin/mts";
          };
          dayturn = {
            type = "app";
            program = "${mts-swarm}/bin/dayturn";
          };
        };
      }
    ) // {
      # NixOS module for system-wide installation
      nixosModules.default = { config, lib, pkgs, ... }:
        with lib;
        let
          cfg = config.services.mts-swarm;
        in
        {
          options.services.mts-swarm = {
            enable = mkEnableOption "MTS Swarm inference service";
            
            model = mkOption {
              type = types.str;
              default = "/mnt/data/models/gemma-4-31B-it-Q4_K_M.gguf";
              description = "Path to GGUF model file";
            };
            
            port = mkOption {
              type = types.int;
              default = 11434;
              description = "Inference server port";
            };
            
            contextSize = mkOption {
              type = types.int;
              default = 262144;
              description = "Context size in tokens";
            };
            
            optimizations = {
              flashAttention = mkOption {
                type = types.bool;
                default = true;
                description = "Enable Flash Attention";
              };
              
              continuousBatching = mkOption {
                type = types.bool;
                default = true;
                description = "Enable continuous batching";
              };
              
              ubatchSize = mkOption {
                type = types.int;
                default = 1024;
                description = "Micro-batch size";
              };
            };
            
            cacheType = mkOption {
              type = types.enum [ "q4_0" "q8_0" "f16" ];
              default = "q8_0";
              description = "KV cache quantization type";
            };
          };
          
          config = mkIf cfg.enable {
            # Install packages
            environment.systemPackages = with pkgs; [
              git curl jq tmux nodejs_20 aria2
              tailscale
              nvtop
              self.packages.${pkgs.system}.mts-swarm
              self.packages.${pkgs.system}.llama-cpp
            ];
            
            # Tailscale service
            services.tailscale.enable = true;
            
            # MTS Swarm systemd service
            systemd.services.mts-swarm = {
              description = "MTS Swarm Inference Server";
              after = [ "network.target" "tailscaled.service" ];
              wantedBy = [ "multi-user.target" ];
              
              serviceConfig = {
                Type = "simple";
                User = "mts";
                Group = "mts";
                
                ExecStart = let
                  flags = lib.concatStringsSep " " [
                    "-m ${cfg.model}"
                    "--port ${toString cfg.port}"
                    "-c ${toString cfg.contextSize}"
                    "-ngl 99"
                    "--host 127.0.0.1"
                    "--cache-type-k ${cfg.cacheType}"
                    "--cache-type-v ${cfg.cacheType}"
                    (lib.optionalString cfg.optimizations.flashAttention "--flash-attn on")
                    (lib.optionalString cfg.optimizations.continuousBatching "-cb")
                    "-ub ${toString cfg.optimizations.ubatchSize}"
                  ];
                in "${self.packages.${pkgs.system}.llama-cpp}/bin/llama-server ${flags}";
                
                Restart = "always";
                RestartSec = 5;
                
                # Sandboxing
                NoNewPrivileges = true;
                PrivateTmp = true;
                ProtectSystem = "strict";
                ProtectHome = true;
                ReadWritePaths = [ "/tmp/mts-swarm" "/mnt/data/models" "/mnt/data/dayturn-state" ];
              };
              
              environment = {
                CUDA_PATH = "${pkgs.cudaPackages.cudatoolkit}";
                LD_LIBRARY_PATH = "${pkgs.linuxPackages.nvidia_x11}/lib:${pkgs.cudaPackages.cudatoolkit}/lib";
              };
            };
            
            # Create mts user
            users.users.mts = {
              isSystemUser = true;
              group = "mts";
              home = "/var/lib/mts";
              createHome = true;
            };
            users.groups.mts = {};
            
            # Ensure directories exist
            systemd.tmpfiles.rules = [
              "d /tmp/mts-swarm 0755 mts mts -"
              "d /mnt/data/models 0755 mts mts -"
              "d /mnt/data/dayturn-state 0755 mts mts -"
            ];
          };
        };
    };
}
