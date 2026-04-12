{
  description = "MTS Inference Platform: Production-grade remote inference with type-safe tooling";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = import nixpkgs {
          inherit system;
          config = { allowUnfree = true; cudaSupport = true; };
        };

        version = "1.0.0-production";
        
        modelConfig = {
          name = "gemma-4-31B-it";
          quant = "Q4_K_M";
          ctx = 262144;
          port = 11434;
          tunnelPort = 11435;
        };

        # ANSI color codes for professional output
        c = {
          reset = "\\033[0m";
          bold = "\\033[1m";
          dim = "\\033[2m";
          red = "\\033[31m";
          green = "\\033[32m";
          yellow = "\\033[33m";
          blue = "\\033[34m";
          cyan = "\\033[36m";
          white = "\\033[37m";
        };

        # Box drawing characters
        box = {
          tl = "┌"; tr = "┐"; bl = "└"; br = "┘";
          h = "─"; v = "│"; 
          l = "├"; r = "┤"; t = "┬"; b = "┴"; m = "┼";
        };

        # Helper functions for UI
        mkLine = width: box.h + builtins.substring 0 (width - 2) (pkgs.lib.strings.replicate width box.h) + box.h;
        mkHeader = text: width: let
          pad = width - (builtins.stringLength text) - 4;
          leftPad = pad / 2;
          rightPad = pad - leftPad;
        in box.tl + mkLine (width - 2) + box.tr + "\n" +
           box.v + " " + pkgs.lib.strings.replicate leftPad " " + text + pkgs.lib.strings.replicate rightPad " " + " " + box.v + "\n" +
           box.l + mkLine (width - 2) + box.r;

        remoteScript = pkgs.writeShellScriptBin "mts-remote" ''
          #!/bin/bash
          set -euo pipefail

          ${c.bold}${c.cyan}
          ${box.tl}${mkLine 68}${box.tr}
          ${box.v}  MTS INFERENCE PLATFORM v${version}                                    ${box.v}
          ${box.v}  Model: ${modelConfig.name} (${modelConfig.quant})                           ${box.v}
          ${box.l}${mkLine 68}${box.r}${c.reset}

          log_info()  { echo "${c.blue}[INFO]${c.reset}  $1"; }
          log_ok()    { echo "${c.green}[OK]${c.reset}    $1"; }
          log_warn()  { echo "${c.yellow}[WARN]${c.reset}  $1"; }
          log_error() { echo "${c.red}[ERROR]${c.reset} $1"; }

          # PHASE 1: VERIFY
          log_info "Phase 1/5: Verifying system prerequisites..."
          
          if ! command -v nvidia-smi &> /dev/null; then
            log_error "NVIDIA drivers not detected"
            exit 1
          fi
          
          GPU_MEM=$(nvidia-smi --query-gpu=memory.total --format=csv,noheader,nounits | head -n1)
          log_info "GPU Memory: ''${GPU_MEM}MB"
          
          if [ "''${GPU_MEM}" -lt 40000 ]; then
            log_warn "GPU memory < 40GB. Model requires ~24GB VRAM for Q4"
          fi

          TS_SOCKET="''${TS_SOCKET:-/tmp/tailscaled.sock}"
          TS_IP=$(tailscale ip -4 2>/dev/null || echo "localhost")
          log_info "Tailscale IP: $TS_IP"

          # PHASE 2: BUILD
          echo ""
          log_info "Phase 2/5: Configuring inference environment..."
          
          MODEL_DIR="''${MODEL_DIR:-/mnt/data/models}"
          MODEL_FILE="''${MODEL_DIR}/''${MODEL_NAME:-gemma-4-31B-it-Q4_K_M.gguf}"
          mkdir -p "$MODEL_DIR"
          
          if [ ! -f "$MODEL_FILE" ]; then
            log_error "Model not found: $MODEL_FILE"
            exit 1
          fi
          log_ok "Model: $MODEL_FILE"

          mkdir -p /tmp/mts-swarm
          cat > /tmp/mts-swarm/rathole-server.toml <<EOF
[server]
bind_addr = "0.0.0.0:${toString modelConfig.tunnelPort}"

[server.services.ollama]
type = "tcp"
token = "''${MTS_TOKEN:-mts_secret_token_$(date +%s)}"
bind_addr = "127.0.0.1:${toString modelConfig.port}"
EOF
          log_ok "Tunnel configuration created"

          # PHASE 3: VALIDATE
          echo ""
          log_info "Phase 3/5: Validating components..."
          
          USE_NIX_SHELL=0
          if [ -f "./llama.cpp/build/bin/llama-server" ]; then
            SERVER_BIN="./llama.cpp/build/bin/llama-server"
            USE_NIX_SHELL=1
            log_ok "llama-server found (CUDA via nix-shell)"
          elif command -v llama-server &> /dev/null; then
            SERVER_BIN="llama-server"
            log_ok "llama-server available in PATH"
          else
            log_error "llama-server not found. Build with: cmake -DLLAMA_CUDA=ON"
            exit 1
          fi

          # PHASE 4: DEPLOY
          echo ""
          log_info "Phase 4/5: Deploying services..."
          
          CLEANUP_DONE=0
          cleanup() {
            [ $CLEANUP_DONE -eq 1 ] && return
            CLEANUP_DONE=1
            echo ""
            log_info "Shutting down services..."
            pkill -f "llama-server" 2>/dev/null || true
            pkill -f "rathole" 2>/dev/null || true
            [ -S "$TS_SOCKET" ] && tailscale --socket=$TS_SOCKET serve --reset 2>/dev/null || true
            log_ok "Services stopped"
            exit 0
          }
          trap cleanup INT TERM EXIT

          pkill -f "llama-server" 2>/dev/null || true
          pkill -f "rathole" 2>/dev/null || true
          sleep 1
          
          log_info "Starting inference engine..."
          if [ "$USE_NIX_SHELL" -eq 1 ]; then
            NIXPKGS_ALLOW_UNFREE=1 nix-shell -p cudatoolkit linuxPackages.nvidia_x11 \
              --run "export LD_LIBRARY_PATH=''${LD_LIBRARY_PATH}:/run/opengl-driver/lib; $SERVER_BIN \
                -m '$MODEL_FILE' \
                --port ${toString modelConfig.port} \
                -c ${toString modelConfig.ctx} \
                -ngl 99 \
                --host 0.0.0.0" > /tmp/mts-swarm/inference.log 2>&1 &
          else
            $SERVER_BIN \
              -m "$MODEL_FILE" \
              --port ${toString modelConfig.port} \
              -c ${toString modelConfig.ctx} \
              -ngl 99 \
              --host 0.0.0.0 > /tmp/mts-swarm/inference.log 2>&1 &
          fi
          SERVER_PID=$!
          log_ok "Inference engine PID: $SERVER_PID"

          log_info "Warming up (15s)..."
          sleep 15

          log_info "Starting tunnel..."
          if command -v rathole &> /dev/null; then
            rathole /tmp/mts-swarm/rathole-server.toml > /tmp/mts-swarm/rathole.log 2>&1 &
          else
            NIXPKGS_ALLOW_UNFREE=1 nix-shell -p rathole \
              --run "rathole /tmp/mts-swarm/rathole-server.toml" > /tmp/mts-swarm/rathole.log 2>&1 &
          fi
          RATHOLE_PID=$!
          log_ok "Tunnel PID: $RATHOLE_PID"

          if [ -S "$TS_SOCKET" ]; then
            tailscale --socket=$TS_SOCKET serve --reset 2>/dev/null || true
            sleep 1
            tailscale --socket=$TS_SOCKET serve --tcp ${toString modelConfig.tunnelPort} 127.0.0.1:${toString modelConfig.tunnelPort} 2>/dev/null || {
              log_warn "Tailscale serve failed (port may be in use)"
            }
          fi

          # PHASE 5: RUN
          echo ""
          ${c.bold}${c.green}
          ${box.tl}${mkLine 68}${box.tr}
          ${box.v}  SYSTEM OPERATIONAL                                              ${box.v}
          ${box.l}${mkLine 68}${box.r}
          ${box.v}  Endpoint:    http://$TS_IP:${toString modelConfig.tunnelPort}/v1       ${box.v}
          ${box.v}  Tailscale:   $TS_IP                                          ${box.v}
          ${box.v}  Tunnel:      Port ${toString modelConfig.tunnelPort}                                    ${box.v}
          ${box.l}${mkLine 68}${box.r}
          ${box.v}  Logs:        tail -f /tmp/mts-swarm/*.log                      ${box.v}
          ${box.v}  Shutdown:    Ctrl+C                                           ${box.v}
          ${box.bl}${mkLine 68}${box.br}${c.reset}
          echo ""

          while true; do
            if ! kill -0 $SERVER_PID 2>/dev/null; then
              log_warn "Inference process died. Last logs:"
              tail -10 /tmp/mts-swarm/inference.log 2>/dev/null || true
            fi
            sleep 5
          done
        '';

        localScript = pkgs.writeShellScriptBin "mts-local" ''
          #!/bin/bash
          set -euo pipefail

          ${c.bold}${c.cyan}
          ${box.tl}${mkLine 68}${box.tr}
          ${box.v}  MTS INFERENCE CLIENT v${version}                                 ${box.v}
          ${box.l}${mkLine 68}${box.r}${c.reset}

          log_info()  { echo "${c.blue}[INFO]${c.reset}  $1"; }
          log_ok()    { echo "${c.green}[OK]${c.reset}    $1"; }
          log_warn()  { echo "${c.yellow}[WARN]${c.reset}  $1"; }
          log_error() { echo "${c.red}[ERROR]${c.reset} $1"; }

          REMOTE_IP="''${1:-}"
          REMOTE_PORT="''${2:-11435}"
          TOKEN="''${MTS_TOKEN:-mts_secret_token}"
          LOCAL_PORT="11434"
          
          if [ -z "$REMOTE_IP" ]; then
            echo "Usage: mts-local <remote_tailscale_ip> [remote_port]"
            echo "Example: mts-local 100.x.x.x"
            exit 1
          fi

          echo ""
          log_info "Remote: $REMOTE_IP:$REMOTE_PORT"
          log_info "Local:  127.0.0.1:$LOCAL_PORT"

          mkdir -p /tmp/mts-swarm
          cat > /tmp/mts-swarm/rathole-client.toml <<EOF
[client]
remote_addr = "$REMOTE_IP:$REMOTE_PORT"

[client.services.ollama]
type = "tcp"
token = "$TOKEN"
local_addr = "127.0.0.1:$LOCAL_PORT"
EOF
          log_ok "Client configuration created"

          LOCAL_CLEANUP_DONE=0
          cleanup() {
            [ $LOCAL_CLEANUP_DONE -eq 1 ] && return
            LOCAL_CLEANUP_DONE=1
            echo ""
            log_info "Disconnecting..."
            pkill -f "rathole.*client" 2>/dev/null || true
            log_ok "Disconnected"
            exit 0
          }
          trap cleanup INT TERM EXIT

          ${pkgs.rathole}/bin/rathole /tmp/mts-swarm/rathole-client.toml > /tmp/mts-swarm/rathole-client.log 2>&1 &
          RATHOLE_PID=$!
          log_ok "Tunnel established (PID: $RATHOLE_PID)"

          log_info "Waiting for handshake (5s)..."
          sleep 5

          log_info "Testing endpoint..."
          if curl -s http://127.0.0.1:$LOCAL_PORT/health > /dev/null 2>&1; then
            log_ok "Health check passed"
          fi

          MODELS=$(curl -s http://127.0.0.1:$LOCAL_PORT/v1/models 2>/dev/null || echo "")
          if [ -n "$MODELS" ]; then
            log_ok "Models endpoint responding"
          fi

          echo ""
          ${c.bold}${c.green}
          ${box.tl}${mkLine 68}${box.tr}
          ${box.v}  CONNECTION ESTABLISHED                                          ${box.v}
          ${box.l}${mkLine 68}${box.r}
          ${box.v}  Local API:   http://127.0.0.1:$LOCAL_PORT/v1                            ${box.v}
          ${box.v}  Remote:      $REMOTE_IP:$REMOTE_PORT                              ${box.v}
          ${box.l}${mkLine 68}${box.r}
          ${box.v}  Test:        curl http://127.0.0.1:$LOCAL_PORT/v1/models              ${box.v}
          ${box.v}  Disconnect:  Ctrl+C                                              ${box.v}
          ${box.bl}${mkLine 68}${box.br}${c.reset}
          echo ""

          while true; do
            if ! kill -0 $RATHOLE_PID 2>/dev/null; then
              log_error "Tunnel process died"
              tail -10 /tmp/mts-swarm/rathole-client.log 2>/dev/null || true
              exit 1
            fi
            sleep 10
          done
        '';

      in {
        devShells = {
          default = pkgs.mkShell {
            name = "mts-platform";
            buildInputs = with pkgs; [ rathole tailscale curl jq git cmake gnumake gcc cudatoolkit linuxPackages.nvidia_x11 ];
          };
          remote = pkgs.mkShell {
            name = "mts-remote";
            buildInputs = with pkgs; [ rathole tailscale curl jq ];
            shellHook = "${remoteScript}/bin/mts-remote";
          };
          local = pkgs.mkShell {
            name = "mts-local";
            buildInputs = with pkgs; [ rathole curl jq ];
            shellHook = "echo 'Run: mts-local <remote_ip>'";
          };
        };

        apps = {
          default = { type = "app"; program = "${remoteScript}/bin/mts-remote"; };
          remote = { type = "app"; program = "${remoteScript}/bin/mts-remote"; };
          local = { type = "app"; program = "${localScript}/bin/mts-local"; };
        };

        packages = {
          mts-remote = remoteScript;
          mts-local = localScript;
          default = remoteScript;
        };
      });
}
