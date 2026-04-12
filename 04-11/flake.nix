{
  description = "MTS Swarm - One command to rule them all";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = import nixpkgs {
          inherit system;
          config = {
            allowUnfree = true;
            cudaSupport = true;
          };
        };

        # The ONE script that does everything
        mts = pkgs.writeShellScriptBin "mts" ''
          set -e
          
          # Colors
          RED='\033[0;31m'
          GREEN='\033[0;32m'
          BLUE='\033[0;34m'
          CYAN='\033[0;36m'
          NC='\033[0m'
          
          log() { echo -e "''${BLUE}→''${NC} $1"; }
          ok() { echo -e "''${GREEN}✓''${NC} $1"; }
          step() { echo -e "\n''${CYAN}═══ $1 ═══''${NC}"; }
          
          CMD="''${1:-up}"
          
          case "$CMD" in
            up|start|boot)
              step "BOOTING MTS SWARM"
              
              # 1. System check
              log "Checking system..."
              mkdir -p /tmp/mts-swarm /mnt/data/models 2>/dev/null || true
              
              # 2. Tailscale
              if ! pgrep -x tailscaled > /dev/null; then
                log "Starting tailscaled..."
                sudo ${pkgs.tailscale}/bin/tailscaled --tun=userspace-networking --socket=/tmp/tailscaled.sock &
                sleep 2
              fi
              
              if ! timeout 2 ${pkgs.tailscale}/bin/tailscale --socket=/tmp/tailscaled.sock ip -4 >/dev/null 2>&1; then
                log "Authenticating Tailscale..."
                sudo ${pkgs.tailscale}/bin/tailscale up
              fi
              ok "Tailscale: $(${pkgs.tailscale}/bin/tailscale --socket=/tmp/tailscaled.sock ip -4 2>/dev/null)"
              
              # 3. Model
              local MODEL="''${MTS_MODEL:-gemma-4-31B-it-Q4_K_M.gguf}"
              local MODEL_PATH="/mnt/data/models/$MODEL"
              
              if [[ ! -f "$MODEL_PATH" ]]; then
                log "Downloading model: $MODEL"
                ${pkgs.curl}/bin/curl -L --progress-bar \
                  "https://huggingface.co/ggml-org/models/resolve/main/$MODEL" \
                  -o "$MODEL_PATH" 2>/dev/null || \
                ${pkgs.curl}/bin/curl -L --progress-bar \
                  "https://huggingface.co/bartowski/gemma-4-31b-it-GGUF/resolve/main/gemma-4-31b-it-Q4_K_M.gguf" \
                  -o "$MODEL_PATH"
              fi
              ok "Model: $MODEL"
              
              # 4. Start llama-server
              pkill -f llama-server 2>/dev/null || true
              sleep 1
              
              log "Starting llama-server..."
              export LD_LIBRARY_PATH="${pkgs.cudaPackages.cudatoolkit}/lib:${pkgs.linuxPackages.nvidia_x11}/lib:''${LD_LIBRARY_PATH}"
              
              ${llama-cpp}/bin/llama-server \
                -m "$MODEL_PATH" \
                --port 11434 \
                -c ''${MTS_CTX:-262144} \
                -ngl 99 \
                --host 127.0.0.1 \
                --cache-type-k ''${MTS_CACHE:-q8_0} \
                --cache-type-v ''${MTS_CACHE:-q8_0} \
                --flash-attn on \
                -ub ''${MTS_UBATCH:-1024} \
                -cb \
                > /tmp/mts-swarm/inference.log 2>&1 &
              
              # Wait for ready
              log "Waiting for server..."
              for i in {1..60}; do
                if ${pkgs.curl}/bin/curl -s http://127.0.0.1:11434/v1/models >/dev/null 2>&1; then
                  break
                fi
                sleep 1
              done
              ok "Server ready"
              
              # 5. Configure tunnel
              ${pkgs.tailscale}/bin/tailscale --socket=/tmp/tailscaled.sock serve --reset 2>/dev/null || true
              sleep 1
              ${pkgs.tailscale}/bin/tailscale --socket=/tmp/tailscaled.sock serve https / http://127.0.0.1:11434
              
              local FQDN=$(${pkgs.tailscale}/bin/tailscale --socket=/tmp/tailscaled.sock serve status 2>/dev/null | grep -o 'https://[^ ]*' | head -1)
              
              step "🚀 MTS SWARM IS LIVE"
              echo ""
              echo "  API:      https://$FQDN/v1"
              echo "  Model:    $MODEL"
              echo "  GPU:      $(${pkgs.nvidia-x11}/bin/nvidia-smi --query-gpu=name --format=csv,noheader 2>/dev/null | head -1)"
              echo ""
              echo "Commands:"
              echo "  mts status    Check health"
              echo "  mts down      Stop swarm"
              echo "  mts logs      View logs"
              ;;
              
            down|stop)
              step "STOPPING SWARM"
              pkill -f llama-server 2>/dev/null || true
              ok "Stopped"
              ;;
              
            status|health)
              step "SWARM STATUS"
              pgrep -f llama-server >/dev/null && ok "llama-server: running" || echo "llama-server: stopped"
              timeout 2 ${pkgs.tailscale}/bin/tailscale --socket=/tmp/tailscaled.sock ip -4 >/dev/null 2>&1 && ok "tailscale: connected" || echo "tailscale: disconnected"
              ${pkgs.curl}/bin/curl -s http://127.0.0.1:11434/v1/models >/dev/null 2>&1 && ok "api: responding" || echo "api: not responding"
              ;;
              
            logs|log)
              exec tail -f /tmp/mts-swarm/inference.log
              ;;
              
            model|models)
              echo "Available models in /mnt/data/models/:"
              ls -lh /mnt/data/models/*.gguf 2>/dev/null || echo "  No models found. Run: MTS_MODEL=gemma-4-31B mts up"
              ;;
              
            help|--help|-h)
              cat << 'HELP'
╔══════════════════════════════════════════════════════════════╗
║                     mts - ONE COMMAND                        ║
╚══════════════════════════════════════════════════════════════╝

USAGE:
  mts up          Start the swarm (default)
  mts down        Stop the swarm
  mts status      Check health
  mts logs        Stream logs
  mts model       List models

ENVIRONMENT:
  MTS_MODEL       Model filename (default: gemma-4-31B-it-Q4_K_M.gguf)
  MTS_CTX         Context size (default: 262144)
  MTS_CACHE       Cache type: q4_0, q8_0 (default: q8_0)
  MTS_UBATCH      Micro-batch size (default: 1024)

EXAMPLES:
  mts                             # Start with defaults
  MTS_MODEL=llama-3-70B mts up    # Use different model
  MTS_CTX=131072 mts up           # Smaller context

That's it. One command. Infinite reproducibility.
HELP
              ;;
              
            *)
              echo "Unknown: $CMD"
              echo "Try: mts help"
              exit 1
              ;;
          esac
        '';

        # llama.cpp with optimizations
        llama-cpp = pkgs.llama-cpp.override {
          cudaSupport = true;
        };

      in
      {
        packages = {
          default = mts;
          inherit mts llama-cpp;
        };

        # Exa search setup script (reads key from environment)
        setup-exa = pkgs.writeShellScriptBin "setup-exa" ''
          if [ -z "$EXA_API_KEY" ]; then
            echo "⚠️  EXA_API_KEY not set"
            echo ""
            echo "Get your key at: https://dashboard.exa.ai/api-keys"
            echo "Then run: export EXA_API_KEY=your_key"
            echo "Or add to: ~/.env.local"
            exit 1
          fi
          
          # Setup OpenCode
          mkdir -p ~/.config/opencode
          cat > ~/.config/opencode/opencode.json << JSON
          {
            "websearch": {
              "provider": "exa"
            },
            "mcp": {
              "exa": {
                "type": "local",
                "command": ["npx", "-y", "@exa/exa-mcp-server"],
                "enabled": true,
                "environment": {
                  "EXA_API_KEY": "$EXA_API_KEY"
                }
              }
            }
          }
          JSON
          
          # Setup Pi
          mkdir -p ~/.pi/agent
          cat > ~/.pi/agent/mcp.json << JSON
          {
            "mcpServers": {
              "exa": {
                "command": "npx",
                "args": ["-y", "@exa/exa-mcp-server"],
                "env": {
                  "EXA_API_KEY": "$EXA_API_KEY"
                }
              }
            }
          }
          JSON
          
          echo "✓ Exa search configured:"
          echo "  OpenCode: ~/.config/opencode/opencode.json"
          echo "  Pi:       ~/.pi/agent/mcp.json"
          echo ""
          echo "Restart your agents to use Exa search."
        '';

        devShells.default = pkgs.mkShell {
          name = "mts-swarm";
          
          buildInputs = [
            mts
            llama-cpp
            setup-exa
            pkgs.tailscale
            pkgs.curl
            pkgs.jq
            pkgs.tmux
            pkgs.git
            pkgs.nodejs_20
            pkgs.nvtop
          ];
          
          shellHook = ''
            export PATH="${mts}/bin:${setup-exa}/bin:$PATH"
            export LD_LIBRARY_PATH="${pkgs.cudaPackages.cudatoolkit}/lib:${pkgs.linuxPackages.nvidia_x11}/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
            export CUDA_PATH="${pkgs.cudaPackages.cudatoolkit}"
            
            # Load .env.local if exists
            if [ -f .env.local ]; then
              export $(grep -v '^#' .env.local | xargs)
            fi
            
            mkdir -p /tmp/mts-swarm /mnt/data/models 2>/dev/null || true
            
            clear
            echo ""
            echo "╔══════════════════════════════════════════════════════════════╗"
            echo "║           🚀 MTS SWARM - ONE COMMAND                         ║"
            echo "╚══════════════════════════════════════════════════════════════╝"
            echo ""
            echo "  Inference: ${GREEN}mts${NC}"
            echo "  Search:    ${GREEN}setup-exa${NC} (needs EXA_API_KEY)"
            echo ""
            if [ -z "$EXA_API_KEY" ]; then
              echo "  ⚠️  Set EXA_API_KEY in .env.local or environment"
            else
              echo "  ✓ Exa API key loaded"
            fi
            echo ""
          '';
        };
        
        # Apps for nix run
        apps = {
          default = {
            type = "app";
            program = "${mts}/bin/mts";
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
              default = "gemma-4-31B-it-Q4_K_M.gguf";
              description = "Model filename";
            };
            
            contextSize = mkOption {
              type = types.int;
              default = 262144;
              description = "Context size in tokens";
            };
          };
          
          config = mkIf cfg.enable {
            systemd.services.mts-swarm = {
              description = "MTS Swarm Inference";
              after = [ "network.target" ];
              wantedBy = [ "multi-user.target" ];
              
              serviceConfig = {
                Type = "simple";
                ExecStart = "${self.packages.${pkgs.system}.mts}/bin/mts up";
                Environment = [
                  "MTS_MODEL=${cfg.model}"
                  "MTS_CTX=${toString cfg.contextSize}"
                ];
                Restart = "always";
              };
            };
          };
        };
    };
}
