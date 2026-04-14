# =============================================================================
# MTS INFERENCE SWARM - Nix Flake Configuration (Unified Version)
# =============================================================================
# 
# PURPOSE:
#   One-command deployment of llama.cpp inference server with secure tunneling
#   via rathole and Tailscale mesh networking. Optimized for A100 80GB.
#
# ARCHITECTURE:
#   ┌─────────────────────────────────────────────────────────────────────┐
#   │  CLIENT (Your Laptop)                                               │
#   │  $ nix run .#local <remote_ip> 11435                                │
#   └─────────────────────────────────────────────────────────────────────┘
#                                    │
#                                    ▼
#   ┌─────────────────────────────────────────────────────────────────────┐
#   │  SERVER (Remote Node)                                               │
#   │  $ nix run .#remote                                                 │
#   └─────────────────────────────────────────────────────────────────────┘
#
# =============================================================================

{
  description = "MTS Inference Swarm: llama.cpp + Gemma 4 + NixOS | Production-Ready";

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

        version = "2.1.0-mts-unified";
        
        # ════════════════════════════════════════════════════════════════════
        # AGENT CONFIGURATION TOOL
        # ════════════════════════════════════════════════════════════════════
        agentConfigScript = pkgs.writeShellScriptBin "generate-agent-config" ''
          #!/bin/bash
          set -euo pipefail
          local_dir="$HOME/.config/opencode"
          pi_dir="$HOME/.pi/agent"
          
          BRAVE_KEY="''${BRAVE_API_KEY:-YOUR_BRAVE_API_KEY}"
          
          echo "🤖 Generating agent configs..."
          
          # Generate OpenCode config
          mkdir -p "''$local_dir"
          cat > "''$local_dir/opencode.json" <<EOF
          {
            "mcp": {
              "sequential-thinking": {
                "type": "local",
                "command": ["npx", "-y", "@modelcontextprotocol/server-sequential-thinking"],
                "enabled": true
              },
              "chrome-devtools": {
                "type": "local", 
                "command": ["npx", "-y", "chrome-devtools-mcp@latest"],
                "enabled": true
              },
              "brave-search": {
                "type": "local",
                "command": ["npx", "-y", "@brave/brave-search-mcp-server"],
                "enabled": true,
                "env": {
                  "BRAVE_API_KEY": "''$BRAVE_KEY"
                }
              }
            }
          }
          EOF
          
          # Generate Pi MCP config
          mkdir -p "''$pi_dir"
          cat > "''$pi_dir/mcp.json" <<EOF
          {
            "mcpServers": {
              "brave-search": {
                "command": "npx",
                "args": ["-y", "@brave/brave-search-mcp-server"],
                "env": {
                  "BRAVE_API_KEY": "''$BRAVE_KEY"
                }
              }
            }
          }
          EOF
          
          # Add to zoxide
          ZOXIDE_DB="$HOME/.local/share/zoxide/db.txt"
          zoxide_add() {
            local path="$2"
            if [ -d "$path" ]; then
              if ! grep -q "^$path$" "''$ZOXIDE_DB" 2>/dev/null; then
                echo "$path" >> "''$ZOXIDE_DB" 2>/dev/null || true
              fi
            fi
          }
          zoxide_add "mts" "$HOME/Desktop/private-local-inference"
          
          echo "✅ Configs generated and added to zoxide."
        '';

        # ════════════════════════════════════════════════════════════════════
        # EXA SEARCH SETUP
        # ════════════════════════════════════════════════════════════════════
        setupExaScript = pkgs.writeShellScriptBin "setup-exa" ''
          if [ -z "$EXA_API_KEY" ]; then
            echo "⚠️  EXA_API_KEY not set"
            exit 1
          fi
          
          mkdir -p ~/.config/opencode ~/.pi/agent
          
          # Setup OpenCode
          cat > ~/.config/opencode/opencode.json << JSON
          {
            "websearch": { "provider": "exa" },
            "mcp": {
              "exa": {
                "type": "local",
                "command": ["npx", "-y", "@exa/exa-mcp-server"],
                "enabled": true,
                "environment": { "EXA_API_KEY": "$EXA_API_KEY" }
              }
            }
          }
JSON
          
          # Setup Pi
          cat > ~/.pi/agent/mcp.json << JSON
          {
            "mcpServers": {
              "exa": {
                "command": "npx",
                "args": ["-y", "@exa/exa-mcp-server"],
                "env": { "EXA_API_KEY": "$EXA_API_KEY" }
              }
            }
          }
JSON
          echo "✓ Exa search configured."
        '';

        modelConfig = {
          name = "gemma-4-31B-it";
          quant = "UD-Q4_K_XL";
          ctx = 262144;
          port = 11434;
          tunnelPort = 11435;
          hfRepo = "unsloth/gemma-4-31B-it-GGUF";
          hfFile = "gemma-4-31B-it-UD-Q4_K_XL.gguf";
          mmprojFile = "mmproj-gemma-4-31B-F16.gguf";
        };

        # ════════════════════════════════════════════════════════════════════
        # LANGUAGE TOOLCHAINS (L0 env layer)
        # ════════════════════════════════════════════════════════════════════
        # Python 3.12 with pytest/pydantic/httpx for proof-carrying tests.
        # huggingface-hub + hf-transfer for 400MB/s model downloads.
        pythonEnv = pkgs.python312.withPackages (ps: with ps; [
          pytest
          pydantic
          httpx
          huggingface-hub
          hf-transfer
          rich
        ]);

        # ════════════════════════════════════════════════════════════════════
        # REMOTE INFERENCE SCRIPT
        # ════════════════════════════════════════════════════════════════════
        remoteScript = pkgs.writeShellScriptBin "mts-remote" ''
          #!/bin/bash
          set -euo pipefail
          
          # Colors
          CYAN='\033[36m'
          GREEN='\033[32m'
          RESET='\033[0m'
          
          echo -e "''${CYAN}🔥 MTS SWARM: REMOTE NODE v${version}''${RESET}"
          
          # Phase 1: Verify Prerequisites
          if ! command -v nvidia-smi &> /dev/null; then
            echo "[ERROR] NVIDIA drivers not detected."
            exit 1
          fi

          # Phase 2: Setup Model
          MODEL_DIR="''${MODEL_DIR:-/mnt/data/models}"
          MODEL_FILE="''${MODEL_DIR}/''${MODEL_NAME:-gemma-4-31B-it-Q4_K_M.gguf}"
          mkdir -p "$MODEL_DIR"
          
          if [ ! -f "$MODEL_FILE" ]; then
            echo "[WARN] Model not found at $MODEL_FILE"
            echo "Please download to $MODEL_DIR"
          fi

          # Phase 3: Launch
          mkdir -p /tmp/mts-swarm
          
          # Rathole Config
          cat > /tmp/mts-swarm/rathole-server.toml <<EOF
[server]
bind_addr = "0.0.0.0:${toString modelConfig.tunnelPort}"
[server.services.ollama]
type = "tcp"
token = "''${MTS_TOKEN:-mts_secret_token}"
bind_addr = "127.0.0.1:${toString modelConfig.port}"
EOF

          # Stop existing
          pkill -f "llama-server" 2>/dev/null || true
          pkill -f "rathole" 2>/dev/null || true
          sleep 1

          # Start llama-server
          CUDA_LIB="${pkgs.cudaPackages.cuda_cudart}/lib"
          CUBLAS_LIB="${pkgs.cudaPackages.libcublas.lib}/lib"
          
          export LD_LIBRARY_PATH="/run/opengl-driver/lib:$CUDA_LIB:$CUBLAS_LIB''${LD_LIBRARY_PATH:+:\$LD_LIBRARY_PATH}"
          
          # Attempt to find llama-server
          if [ -f "./llama.cpp/build/bin/llama-server" ]; then
            SERVER_BIN="./llama.cpp/build/bin/llama-server"
          elif command -v llama-server &> /dev/null; then
            SERVER_BIN="llama-server"
          else
            echo "[ERROR] llama-server not found."
            exit 1
          fi

          $SERVER_BIN \
            -m "$MODEL_FILE" \
            --port ${toString modelConfig.port} \
            -c ${toString modelConfig.ctx} \
            -ngl 99 \
            --host 0.0.0.0 \
            --cache-type-k q4_0 \
            --cache-type-v q4_0 > /tmp/mts-swarm/inference.log 2>&1 &
          
          SERVER_PID=$!
          echo "[OK] Inference server started (PID: $SERVER_PID)"

          # Start Rathole
          ${pkgs.rathole}/bin/rathole /tmp/mts-swarm/rathole-server.toml > /tmp/mts-swarm/rathole.log 2>&1 &
          echo "[OK] Rathole tunnel started."

          # Tailscale
          if command -v tailscale &> /dev/null; then
            TS_SOCKET="''${TS_SOCKET:-/tmp/tailscaled.sock}"
            tailscale --socket="$TS_SOCKET" serve --reset 2>/dev/null || true
            tailscale --socket="$TS_SOCKET" serve --tcp ${toString modelConfig.tunnelPort} 127.0.0.1:${toString modelConfig.tunnelPort} 2>/dev/null || true
            echo "[OK] Tailscale mesh updated."
          fi

          echo -e "''${GREEN}🟢 MTS REMOTE IS LIVE''${RESET}"
          echo "Endpoint: http://$(tailscale ip -4 2>/dev/null || echo "localhost"):${toString modelConfig.tunnelPort}/v1"
          
          # Monitoring loop
          trap "pkill -f llama-server; pkill -f rathole; exit" INT TERM EXIT
          tail -f /tmp/mts-swarm/inference.log
        '';

        # ════════════════════════════════════════════════════════════════════
        # LOCAL CLIENT SCRIPT
        # ════════════════════════════════════════════════════════════════════
        localScript = pkgs.writeShellScriptBin "mts-local" ''
          #!/bin/bash
          set -euo pipefail
          REMOTE_IP="''${1:-}"
          REMOTE_PORT="''${2:-11435}"
          TOKEN="''${MTS_TOKEN:-mts_secret_token}"
          LOCAL_PORT="11434"
          
          if [ -z "$REMOTE_IP" ]; then
            echo "Usage: mts-local <remote_ip> [port]"
            exit 1
          fi

          mkdir -p /tmp/mts-swarm
          cat > /tmp/mts-swarm/rathole-client.toml <<EOF
[client]
remote_addr = "$REMOTE_IP:$REMOTE_PORT"
[client.services.ollama]
type = "tcp"
token = "$TOKEN"
local_addr = "127.0.0.1:$LOCAL_PORT"
EOF

          trap "pkill -f 'rathole.*client'; exit" INT TERM EXIT
          ${pkgs.rathole}/bin/rathole /tmp/mts-swarm/rathole-client.toml
        '';

        # ════════════════════════════════════════════════════════════════════
        # UNIFIED MTS COMMAND
        # ════════════════════════════════════════════════════════════════════
        # Legacy: up/down/status/logs   (llama-server via mts-remote)
        # New:    install/verify/pull/serve/zr   (proof-carrying Gemma 4 stack)
        mtsUnified = pkgs.writeShellScriptBin "mts" ''
          #!/bin/bash
          set -euo pipefail
          CMD="''${1:-help}"
          shift || true
          REPO="$(git rev-parse --show-toplevel 2>/dev/null || realpath "$(dirname "$0")/..")"
          case "$CMD" in
            # === new proof-carrying stack ===
            install)   exec bash "$REPO/bin/mts-install"          "$@" ;;
            verify)    exec bash "$REPO/bin/mts-verify"           "$@" ;;
            pull)      exec bash "$REPO/bin/mts-pull-gemma4"      "$@" ;;
            serve)     exec bash "$REPO/bin/mts-serve-gemma4"     "$@" ;;
            role)      exec bash "$REPO/bin/mts-detect-role"      "$@" ;;
            zr)        exec python3 "$REPO/bin/mts-generate-configs" "$@" ;;
            test)      exec python3 -m pytest "$REPO/tests/" "$@" ;;
            # === legacy llama-server swarm ===
            up)        exec ${remoteScript}/bin/mts-remote ;;
            down)      pkill -f llama-server 2>/dev/null; pkill -f rathole 2>/dev/null; echo "Stopped." ;;
            status)    pgrep -f llama-server >/dev/null && echo "Inference: RUNNING" || echo "Inference: STOPPED" ;;
            logs)      exec tail -f /tmp/mts-swarm/inference.log ;;
            help|*)
              cat <<EOF
mts — MTS local inference swarm
  Proof-carrying stack (recommended):
    mts install gemma4   walk L0..L7 running actions + proofs
    mts verify           read-only walk; emit JSON proof transcript
    mts pull             download Gemma 4 31B UD-Q4_K_XL weights
    mts serve            start Ollama with Gemma 4 (requires serve role)
    mts role             detect serve vs orchestrator
    mts zr               regenerate opencode.json + ~/.pi from models.conf
    mts test [pytest]    run the pytest suite directly
  Legacy llama-server swarm:
    mts up | down | status | logs
EOF
              ;;
          esac
        '';

      in {
        packages = {
          default = mtsUnified;
          mts = mtsUnified;
          mts-remote = remoteScript;
          mts-local = localScript;
          agent-config = agentConfigScript;
          setup-exa = setupExaScript;
          zr = agentConfigScript;
        };

        apps = {
          default = { type = "app"; program = "${mtsUnified}/bin/mts"; };
          remote = { type = "app"; program = "${remoteScript}/bin/mts-remote"; };
          local = { type = "app"; program = "${localScript}/bin/mts-local"; };
          agent-config = { type = "app"; program = "${agentConfigScript}/bin/generate-agent-config"; };
          setup-exa = { type = "app"; program = "${setupExaScript}/bin/setup-exa"; };
          zr = { type = "app"; program = "${agentConfigScript}/bin/generate-agent-config"; };
        };

        devShells.default = pkgs.mkShell {
          name = "mts-swarm";
          buildInputs = [
            mtsUnified
            remoteScript
            localScript
            agentConfigScript
            setupExaScript
            pkgs.rathole
            pkgs.tailscale
            pkgs.curl
            pkgs.jq
            pkgs.git
            # L0 proof-carrying toolchain
            pythonEnv
            pkgs.ruff
            pkgs.julia-bin
            pkgs.ollama
          ];
          shellHook = ''
            export PYTHONPATH="$PWD:''${PYTHONPATH:-}"
            export HF_HUB_ENABLE_HF_TRANSFER=1
            echo "🔥 MTS SWARM UNIFIED v${version}"
            echo "Commands: mts, mts-local, setup-exa, zr, mts install gemma4, mts verify"
          '';
        };
      }) // {
      # ════════════════════════════════════════════════════════════════════
      # NixOS MODULE
      # ════════════════════════════════════════════════════════════════════
      nixosModules.default = { config, lib, pkgs, ... }:
        with lib;
        let
          cfg = config.services.mts-swarm;
        in {
          options.services.mts-swarm = {
            enable = mkEnableOption "MTS Swarm inference service";
            model = mkOption { type = types.str; default = "gemma-4-31B-it-Q4_K_M.gguf"; };
          };
          config = mkIf cfg.enable {
            systemd.services.mts-swarm = {
              description = "MTS Swarm Inference";
              after = [ "network.target" ];
              wantedBy = [ "multi-user.target" ];
              serviceConfig = {
                ExecStart = "${self.packages.${pkgs.system}.mts}/bin/mts up";
                Environment = [ "MODEL_NAME=${cfg.model}" ];
                Restart = "always";
              };
            };
          };
        };
    };
}
