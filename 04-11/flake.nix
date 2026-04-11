# =============================================================================
# MTS INFERENCE SWARM - Nix Flake Configuration
# =============================================================================
# 
# PURPOSE:
#   One-command deployment of llama.cpp inference server with secure tunneling
#   via rathole and Tailscale mesh networking. Designed for A100 80GB with
#   Gemma 4 31B Q4_K_M (requires ~24GB VRAM, 262k context).
#
# ARCHITECTURE:
#   ┌─────────────────────────────────────────────────────────────────────┐
#   │  CLIENT (Your Laptop)                                               │
#   │  $ nix run .#local <remote_ip> 11435                                │
#   │      │                                                              │
#   │      ▼                                                              │
#   │  Local Port 11434 ──► rathole client ──► Tailscale tunnel           │
#   └─────────────────────────────────────────────────────────────────────┘
#                                    │
#                                    ▼
#   ┌─────────────────────────────────────────────────────────────────────┐
#   │  SERVER (A100 - thunder-client)                                     │
#   │  $ nix run .#remote                                                 │
#   │      │                                                              │
#   │      ▼                                                              │
#   │  rathole server (11435) ──► llama.cpp server (11434)                │
#   │      [Tailscale mesh]    [CUDA via nix-shell]                       │
#   └─────────────────────────────────────────────────────────────────────┘
#
# WHY LLAMA.CPP (NOT MISTRAL.RS):
#   - llama.cpp: 2+ years production GGUF optimization, hand-tuned CUDA kernels
#   - mistral.rs: Promising but GGUF support still maturing (watch for v2.0)
#   - For A100 + 31B Q4: llama.cpp delivers optimal tokens/sec
#
# CRITICAL FIXES APPLIED (2026-04-11):
#   ┌─────────────────────────────────────────────────────────────────────┐
#   │ BUG #1: "error: unrecognised flag '-m'"                             │
#   │ CAUSE:  Appending args to nix-shell --run 'cmd' runs nix-shell -m   │
#   │ FIX:    Embed all args INSIDE the --run string:                     │
#   │         nix-shell -p pkg --run "cmd -arg1 -arg2" (NOT cmd -arg1)    │
#   ├─────────────────────────────────────────────────────────────────────┤
#   │ BUG #2: "libcudart.so.12: cannot open shared object file"           │
#   │ CAUSE:  nix-shell creates isolated env; LD_LIBRARY_PATH not set     │
#   │ FIX:    Generate wrapper script with baked-in CUDA path via Nix:    │
#   │         CUDA_LIB="${pkgs.cudaPackages.cuda_cudart}/lib"             │
#   │         export LD_LIBRARY_PATH="/run/opengl-driver/lib:$CUDA_LIB"   │
#   ├─────────────────────────────────────────────────────────────────────┤
#   │ BUG #3: "unfree license 'cuda-merged', refusing to evaluate"        │
#   │ CAUSE:  Nix prevents unfree (proprietary) packages by default       │
#   │ FIX:    Prepend NIXPKGS_ALLOW_UNFREE=1 to nix-shell invocations     │
#   │         AND set config.allowUnfree = true in flake inputs           │
#   └─────────────────────────────────────────────────────────────────────┘
#
# USAGE:
#   # On server (thunder-client)
#   $ nix run .#remote
#   
#   # On client (your laptop)  
#   $ nix run .#local 100.x.x.x 11435
#   
#   # Test inference
#   $ curl http://localhost:11434/v1/models
#   $ curl http://localhost:11434/v1/chat/completions \
#       -d '{"model":"gemma-4-31B-it","messages":[{"role":"user","content":"Hello"}]}'
#
# LOGS:
#   /tmp/mts-swarm/inference.log    - llama-server output
#   /tmp/mts-swarm/rathole.log      - Server tunnel logs
#   /tmp/mts-swarm/rathole-client.log - Client tunnel logs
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

        # Agent-Skills Inspired Version Tagging
        version = "1.0.0-agent-skills";
        
        # Model Configuration for Gemma 4 31B
        # KV CACHE QUANTIZATION IS CRITICAL: With Q4_0 KV cache, 256K context uses ~31GB total
        # Without KV quantization: 256K requires 218GB VRAM (impossible)
        # With --cache-type-k q4_0 --cache-type-v q4_0: 256K fits in ~31GB (plenty of headroom)
        modelConfig = {
          name = "gemma-4-31B-it";
          quant = "Q4_K_M";
          ctx = 262144;  # Full 256K context with KV cache quantization
          port = 11434;
          tunnelPort = 11435;
        };

        # Remote Server Script (One Command Setup)
        remoteScript = pkgs.writeShellScriptBin "mts-remote" ''
          #!/bin/bash
          set -euo pipefail
          
          # ═══════════════════════════════════════════════════════════════
          # AGENT-SKILLS WORKFLOW: SPEC → BUILD → VERIFY → SHIP
          # Skill: incremental-implementation + shipping-and-launch
          # ═══════════════════════════════════════════════════════════════
          
          # ANSI color codes for output
          BOLD='\033[1m'
          CYAN='\033[36m'
          GREEN='\033[32m'
          RESET='\033[0m'
          
          echo ""
          echo "╔════════════════════════════════════════════════════════════════╗"
          echo "║  🔥 MTS SWARM: REMOTE INFERENCE NODE v${version}          ║"
          echo "║  Model: ${modelConfig.name} (${modelConfig.quant})              ║"
          echo "╚════════════════════════════════════════════════════════════════╝"
          echo ""

          # ─── PHASE 1: SPEC (Verify Prerequisites) ─────────────────────────
          echo "[1/5] 📋 SPEC: Verifying prerequisites..."
          
          if ! command -v nvidia-smi &> /dev/null; then
            echo "[ERROR] NVIDIA drivers not detected. Exiting."
            exit 1
          fi
          
          GPU_MEM=$(nvidia-smi --query-gpu=memory.total --format=csv,noheader,nounits | head -n1)
          echo "[INFO] GPU Memory: ''${GPU_MEM}MB detected"
          
          if [ "''${GPU_MEM}" -lt 40000 ]; then
            echo "[WARN] GPU memory < 40GB. Gemma 4 31B requires ~24GB for Q4."
          fi

          # Check Tailscale
          TS_SOCKET="''${TS_SOCKET:-/tmp/tailscaled.sock}"
          TS_IP="localhost"
          if [ -S "$TS_SOCKET" ]; then
            TS_IP=$(tailscale --socket="$TS_SOCKET" ip -4 2>/dev/null || echo "localhost")
          elif command -v tailscale &> /dev/null; then
            TS_IP=$(tailscale ip -4 2>/dev/null || echo "localhost")
          fi
          
          if [ "$TS_IP" != "localhost" ]; then
            echo "[INFO] Tailscale IP: $TS_IP"
          else
            echo "[WARN] Tailscale not detected. Remote access via public IP."
          fi

          # CHECK: Is inference already running?
          # Note: pgrep returns exit code 1 when no match, so we use || true to prevent set -e from exiting
          EXISTING_PID=$(pgrep -f "llama-server.*port ${toString modelConfig.port}" | head -1) || true
          if [ -n "$EXISTING_PID" ]; then
            echo ""
            echo "╔════════════════════════════════════════════════════════════════╗"
            echo "║  ⚠️  INFERENCE SERVER ALREADY RUNNING                          ║"
            echo "╠════════════════════════════════════════════════════════════════╣"
            echo "║  PID: $EXISTING_PID                                            ║"
            echo "║  Endpoint: http://$TS_IP:${toString modelConfig.port}/v1                      ║"
            echo "╠════════════════════════════════════════════════════════════════╣"
            echo "║  [1] Reconnect to existing session                             ║"
            echo "║  [2] Kill existing and start fresh                             ║"
            echo "╚════════════════════════════════════════════════════════════════╝"
            echo ""
            
            # Auto-select option 1 after 5 seconds if no input
            # Note: When run via 'nix run', stdin may not be a TTY, so we handle
            # read failures gracefully with || true to prevent set -e from exiting
            echo ""
            echo "Select option [1-2] (auto-selects 1 in 5s):"
            echo "  [1] Reconnect to existing session (default)"
            echo "  [2] Kill existing and start fresh"
            CHOICE="1"
            read -t 5 CHOICE 2>/dev/null || true
            
            if [ "$CHOICE" = "2" ]; then
              echo "[ACTION] Stopping existing server..."
              kill $EXISTING_PID 2>/dev/null || true
              sleep 2
            else
              echo "[ACTION] Reconnecting to existing session..."
              # Still set up rathole tunnel if needed
              SKIP_INFERENCE=1
            fi
          fi

          # ─── PHASE 2: BUILD (Setup Environment) ────────────────────────────
          echo ""
          echo "[2/5] 🔨 BUILD: Setting up inference environment..."
          
          MODEL_DIR="''${MODEL_DIR:-/mnt/data/models}"
          MODEL_FILE="''${MODEL_DIR}/''${MODEL_NAME:-gemma-4-31B-it-Q4_K_M.gguf}"
          
          # Create model directory
          mkdir -p "$MODEL_DIR"
          
          # Download model if not exists (using huggingface-cli or wget)
          if [ ! -f "$MODEL_FILE" ]; then
            echo "[INFO] Model not found at $MODEL_FILE"
            echo "[ACTION] Please download Gemma 4 31B Q4_K_M.gguf to:"
            echo "         $MODEL_FILE"
            echo "[HINT] huggingface-cli download bartowski/google_gemma-4-31b-it-GGUF \\"
            echo "  --include 'gemma-4-31B-it-Q4_K_M.gguf' \\"
            echo "  --local-dir $MODEL_DIR"
            # Continue anyway - user might have different path
          else
            echo "[OK] Model found: $MODEL_FILE"
          fi

          # Build rathole config for server
          mkdir -p /tmp/mts-swarm
          cat > /tmp/mts-swarm/rathole-server.toml <<EOF
[server]
bind_addr = "0.0.0.0:${toString modelConfig.tunnelPort}"

[server.services.ollama]
type = "tcp"
token = "''${MTS_TOKEN:-mts_secret_token_$(date +%s)}"
bind_addr = "127.0.0.1:${toString modelConfig.port}"
EOF
          echo "[OK] Rathole server config created"

          # ─── PHASE 3: VERIFY (Test Components) ────────────────────────────
          echo ""
          echo "[3/5] ✅ VERIFY: Testing components..."
          
          # Test rathole binary - use nix-shell if not available
          if ! command -v rathole &> /dev/null; then
            echo "[INSTALL] Rathole not found, will use nix-shell..."
          fi
          
          # CRITICAL: Check for llama.cpp server (using as inference engine)
          # 
          # DESIGN DECISION: Why llama.cpp instead of mistral.rs?
          # - llama.cpp: 2+ years production GGUF optimization, hand-tuned CUDA
          # - mistral.rs: Promising but GGUF support still maturing
          # - For A100 + 31B Q4: llama.cpp delivers optimal tokens/sec
          #
          # USE_NIX_SHELL FLAG EXPLANATION:
          # When USE_NIX_SHELL=1, we must use the wrapper script pattern (see Phase 4)
          # because nix-shell --run requires all arguments to be INSIDE the string,
          # not appended after. This was BUG #1 fix.
          USE_NIX_SHELL=0
          if [ "''${SKIP_INFERENCE:-0}" = "1" ]; then
            echo "[SKIP] Using existing inference server (PID: $EXISTING_PID)"
          elif [ -f "./llama.cpp/build/bin/llama-server" ]; then
            SERVER_BIN="./llama.cpp/build/bin/llama-server"
            USE_NIX_SHELL=1
            echo "[OK] llama-server found (with CUDA via nix-shell)"
          elif command -v llama-server &> /dev/null; then
            SERVER_BIN="llama-server"
            echo "[OK] llama-server available in PATH"
          else
            echo "[WARN] llama-server not found. Will try to build..."
            if [ -d "./llama.cpp" ]; then
              echo "[BUILD] Building llama.cpp..."
              cd llama.cpp && mkdir -p build && cd build && cmake .. -DLLAMA_CUDA=ON && cmake --build . --config Release -j$(nproc)
              cd ../..
              SERVER_BIN="./llama.cpp/build/bin/llama-server"
              USE_NIX_SHELL=1
            else
              echo "[ERROR] llama.cpp directory not found. Please clone and build."
              exit 1
            fi
          fi
          
          echo "[OK] Components verified"

          # ─── PHASE 4: SHIP (Launch Services) ──────────────────────────────
          echo ""
          echo "[4/5] 🚀 SHIP: Launching inference services..."
          
          # Cleanup function (The "Cool Down") - Principal Engineer: Always clean up
          CLEANUP_DONE=0
          cleanup() {
            if [ $CLEANUP_DONE -eq 1 ]; then
              return
            fi
            CLEANUP_DONE=1
            
            echo ""
            echo "╔════════════════════════════════════════════════════════════════╗"
            echo "║  ❄️  MTS SWARM: COOLING DOWN                                  ║"
            echo "╚════════════════════════════════════════════════════════════════╝"
            
            echo "[SHUTDOWN] Stopping inference engine..."
            pkill -f "llama-server" 2>/dev/null || true
            pkill -f "mistral-rs-server" 2>/dev/null || true
            
            echo "[SHUTDOWN] Stopping tunnel..."
            pkill -f "rathole" 2>/dev/null || true
            
            if [ -S "$TS_SOCKET" ]; then
              echo "[SHUTDOWN] Resetting Tailscale..."
              tailscale --socket=$TS_SOCKET serve --reset 2>/dev/null || true
            fi
            
            echo "[OK] System is now COLD. Resources released."
            exit 0
          }
          
          trap cleanup INT TERM EXIT

          # Kill any existing processes first (clean slate)
          pkill -f "llama-server" 2>/dev/null || true
          pkill -f "rathole" 2>/dev/null || true
          sleep 1
          
          # ─── PHASE 4: SHIP (Launch Services) ──────────────────────────────
          # 
          # CRITICAL IMPLEMENTATION NOTES (Fixes for Bugs #1, #2, #3):
          #
          # BUG #1 FIX - Argument Passing:
          #   INCORRECT: nix-shell -p pkg --run 'cmd' -arg1 -arg2
          #   CORRECT:   nix-shell -p pkg --run 'cmd -arg1 -arg2'
          #   We use a wrapper script to cleanly embed all arguments.
          #
          # BUG #2 FIX - CUDA Library Path:
          #   nix-shell creates isolated env; LD_LIBRARY_PATH must be set manually.
          #   ${pkgs.cudaPackages.cuda_cudart} resolves at build time to the store path.
          #   We also include /run/opengl-driver/lib for libcuda.so (driver library).
          #
          # BUG #3 FIX - Unfree License:
          #   NIXPKGS_ALLOW_UNFREE=1 is required for nix-shell to install CUDA packages.
          #   This complements config.allowUnfree = true in the flake inputs.
          #
          if [ -f "$MODEL_FILE" ]; then
            if [ "''${SKIP_INFERENCE:-0}" = "1" ]; then
              echo "[SKIP] Using existing inference server"
              SERVER_PID=$EXISTING_PID
            else
              echo "[LAUNCH] Starting llama.cpp server with Gemma 4..."
            
            if [ "$USE_NIX_SHELL" -eq 1 ]; then
              # WRAPPER SCRIPT PATTERN: Generates /tmp/mts-swarm/run-server.sh
              # 
              # Why this pattern?
              # 1. BUG #1: All args inside --run string (no append-after-quote issues)
              # 2. BUG #2: Precise LD_LIBRARY_PATH control
              # 3. Readability: Multi-line shell is easier to maintain
              # 4. Debuggability: Can inspect generated script at runtime
              #
              # CUDA LIBRARIES REQUIRED BY LLAMA.CPP:
              # - cuda_cudart: Core CUDA runtime (libcudart.so.12)
              # - libcublas: CUDA BLAS library for GPU matrix operations
              # - /run/opengl-driver/lib: Host GPU driver libraries (libcuda.so)
              #
              # IMPORTANT: Use absolute paths in wrapper script because nix-shell
              # may run from a different working directory
              PROJECT_DIR="$PWD"
              CUDA_LIB="${pkgs.cudaPackages.cuda_cudart}/lib"
              # Note: libcublas has multiple outputs; .lib output contains the shared libraries
              CUBLAS_LIB="${pkgs.cudaPackages.libcublas.lib}/lib"
              cat > /tmp/mts-swarm/run-server.sh << EOF
#!/bin/bash
# Auto-generated by flake.nix - do not edit manually
# BUG #2 FIX: Set LD_LIBRARY_PATH for CUDA runtime
# Multiple CUDA lib paths required: cudart (core), cublas (math), opengl-driver (driver)
export LD_LIBRARY_PATH="/run/opengl-driver/lib:$CUDA_LIB:$CUBLAS_LIB''${LD_LIBRARY_PATH:+:\$LD_LIBRARY_PATH}"
# BUG #1 FIX: All arguments embedded in wrapper, not appended
# Use absolute path to binary (nix-shell may run from different directory)
exec ''${PROJECT_DIR}/llama.cpp/build/bin/llama-server -m '$MODEL_FILE' --port ${toString modelConfig.port} -c ${toString modelConfig.ctx} -ngl 99 --host 0.0.0.0 --cache-type-k q4_0 --cache-type-v q4_0
EOF
              chmod +x /tmp/mts-swarm/run-server.sh
              # BUG #3 FIX: NIXPKGS_ALLOW_UNFREE=1 required for CUDA installation
              NIXPKGS_ALLOW_UNFREE=1 nix-shell -p cudatoolkit linuxPackages.nvidia_x11 --run '/tmp/mts-swarm/run-server.sh' > /tmp/mts-swarm/inference.log 2>&1 &
            else
              $SERVER_BIN \
                -m "$MODEL_FILE" \
                --port ${toString modelConfig.port} \
                -c ${toString modelConfig.ctx} \
                -ngl 99 \
                --host 0.0.0.0 \
                --cache-type-k q4_0 \
                --cache-type-v q4_0 > /tmp/mts-swarm/inference.log 2>&1 &
            fi
            
            SERVER_PID=$!
            echo "[OK] Inference server PID: $SERVER_PID"
            fi  # Close SKIP_INFERENCE check
          else
            echo "[WARN] Model file not found. Cannot start inference."
            exit 1
          fi

          # Wait for inference to warm up (only if we started it)
          if [ "''${SKIP_INFERENCE:-0}" != "1" ]; then
            echo "[WARMUP] Waiting for inference engine (15s)..."
            sleep 15
          else
            echo "[SKIP] Using warmed-up inference engine"
          fi

          # Start rathole tunnel
          echo "[LAUNCH] Starting rathole tunnel on port ${toString modelConfig.tunnelPort}..."
          if command -v rathole &> /dev/null; then
            rathole /tmp/mts-swarm/rathole-server.toml > /tmp/mts-swarm/rathole.log 2>&1 &
          else
            # BUG #3 FIX: NIXPKGS_ALLOW_UNFREE=1 required even for rathole (transitive deps)
            NIXPKGS_ALLOW_UNFREE=1 nix-shell -p rathole --run "rathole /tmp/mts-swarm/rathole-server.toml" > /tmp/mts-swarm/rathole.log 2>&1 &
          fi
          RATHOLE_PID=$!
          echo "[OK] Rathole PID: $RATHOLE_PID"

          # Expose via Tailscale
          if [ -S "$TS_SOCKET" ]; then
            echo "[LAUNCH] Exposing via Tailscale mesh..."
            tailscale --socket=$TS_SOCKET serve --reset 2>/dev/null || true
            sleep 1
            tailscale --socket=$TS_SOCKET serve --tcp ${toString modelConfig.tunnelPort} 127.0.0.1:${toString modelConfig.tunnelPort} 2>/dev/null || {
              echo "[WARN] Tailscale serve failed (port may be in use). Continuing..."
              echo "[INFO] Try: tailscale --socket=$TS_SOCKET serve --reset"
            }
          fi

          # ─── PHASE 5: RUN (Keep Alive) ───────────────────────────────────
          echo ""
          echo "╔════════════════════════════════════════════════════════════════╗"
          echo "║  🟢 MTS REMOTE IS HOT AND RUNNING                              ║"
          echo "╠════════════════════════════════════════════════════════════════╣"
          echo "║  Tailscale IP: $TS_IP                                          ║"
          echo "║  Tunnel Port:  ${toString modelConfig.tunnelPort}                                             ║"
          echo "║  API Endpoint: http://$TS_IP:${toString modelConfig.tunnelPort}/v1                          ║"
          echo "╠════════════════════════════════════════════════════════════════╣"
          echo "║  Logs: tail -f /tmp/mts-swarm/*.log                            ║"
          echo "║  Press Ctrl+C to shutdown gracefully                            ║"
          echo "╚════════════════════════════════════════════════════════════════╝"
          echo ""

          # VERIFY: Test Tailscale endpoint is responding
          echo "[VERIFY] Testing inference endpoint..."
          sleep 2
          if curl -s --max-time 10 "http://$TS_IP:${toString modelConfig.port}/v1/models" > /dev/null 2>&1; then
            echo "[OK] Inference API responding at http://$TS_IP:${toString modelConfig.port}/v1"
          elif curl -s --max-time 10 "http://localhost:${toString modelConfig.port}/v1/models" > /dev/null 2>&1; then
            echo "[OK] Inference API responding at http://localhost:${toString modelConfig.port}/v1"
            echo "[INFO] Tailscale endpoint may need a moment to propagate..."
          else
            echo "[WARN] Inference API not responding yet (may still be loading model)"
          fi
          
          echo ""
          echo "╔════════════════════════════════════════════════════════════════╗"
          echo "║  📋 COPY-PASTE THESE COMMANDS ON YOUR CLIENT MACHINE           ║"
          echo "╠════════════════════════════════════════════════════════════════╣"
          echo "║                                                                ║"
          echo "║  1. SSH to your client machine (laptop/desktop):               ║"
          echo "║     ssh <your-user>@<client-host>                              ║"
          echo "║                                                                ║"
          echo "║  2. Navigate to this repo:                                     ║"
          echo "║     cd ~/private-local-inference/04-11                         ║"
          echo "║                                                                ║"
          echo "║  3. Connect to this inference server:                          ║"
          echo "║     ''${BOLD}''${CYAN}nix run .#local $TS_IP ${toString modelConfig.tunnelPort}''${RESET}               ║"
          echo "║                                                                ║"
          echo "║  4. Test the connection (in another terminal):                 ║"
          echo "║     curl http://localhost:11434/v1/models                      ║"
          echo "║                                                                ║"
          echo "╠════════════════════════════════════════════════════════════════╣"
          echo "║  TAILSCALE IP: ''${BOLD}$TS_IP''${RESET}                                          ║"
          echo "║  TUNNEL PORT:  ${toString modelConfig.tunnelPort}                                             ║"
          echo "╚════════════════════════════════════════════════════════════════╝"
          echo ""

          # ═══════════════════════════════════════════════════════════════════
          # LIVE INFERENCE MONITORING DASHBOARD
          # ═══════════════════════════════════════════════════════════════════
          
          echo ""
          echo "═══════════════════════════════════════════════════════════════════"
          echo "  LIVE INFERENCE LOG (Press Ctrl+C to stop)"
          echo "═══════════════════════════════════════════════════════════════════"
          echo ""
          
          # Show initial status
          echo "[STATUS] Server PID: $SERVER_PID | Tunnel PID: $RATHOLE_PID"
          echo "[STATUS] API: http://$TS_IP:${toString modelConfig.port}/v1"
          echo "[STATUS] Waiting for inference requests..."
          echo ""
          
          # Simple health check loop that shows live log output
          HEALTH_CHECK_COUNT=0
          while kill -0 $SERVER_PID 2>/dev/null; do
            # Every 30 seconds, show a heartbeat
            if [ $((HEALTH_CHECK_COUNT % 30)) -eq 0 ] && [ $HEALTH_CHECK_COUNT -gt 0 ]; then
              GPU_MEM=$(nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits 2>/dev/null | head -1)
              GPU_UTIL=$(nvidia-smi --query-gpu=utilization.gpu --format=csv,noheader,nounits 2>/dev/null | head -1)
              echo "---[ $(date '+%H:%M:%S') | GPU: ''${GPU_UTIL:-N/A}% | VRAM: ''${GPU_MEM:-N/A}MiB | Server: OK ]---"
            fi
            
            # Show recent log activity (last 5 lines, non-repeating)
            if [ -f /tmp/mts-swarm/inference.log ]; then
              # Check for completions
              tail -5 /tmp/mts-swarm/inference.log 2>/dev/null | grep "done request.*chat/completions" | tail -1 | while read -r line; do
                echo "✅ COMPLETION: $line"
              done
              # Check for errors
              tail -5 /tmp/mts-swarm/inference.log 2>/dev/null | grep -i "error:" | tail -1 | while read -r line; do
                echo "❌ ERROR: $line"
              done
            fi
            
            HEALTH_CHECK_COUNT=$((HEALTH_CHECK_COUNT + 1))
            sleep 1
          done
          
          # Server stopped - show final status
          echo ""
          echo "═══════════════════════════════════════════════════════════════════"
          echo "  ⚠️  INFERENCE SERVER STOPPED"
          echo "═══════════════════════════════════════════════════════════════════"
          echo ""
          echo "Last 20 log lines:"
          tail -20 /tmp/mts-swarm/inference.log 2>/dev/null || true
        '';

        # Local Client Script (One Command Connect)
        localScript = pkgs.writeShellScriptBin "mts-local" ''
          #!/bin/bash
          set -euo pipefail
          
          # ═══════════════════════════════════════════════════════════════
          # AGENT-SKILLS WORKFLOW: SPEC → BUILD → VERIFY → CONNECT
          # Skill: api-and-interface-design + debugging-and-error-recovery
          # ═══════════════════════════════════════════════════════════════
          
          echo ""
          echo "╔════════════════════════════════════════════════════════════════╗"
          echo "║  🛰️  MTS SWARM: LOCAL CLIENT v${version}                 ║"
          echo "╚════════════════════════════════════════════════════════════════╝"
          echo ""

          # ─── PHASE 1: SPEC (Parse Arguments) ──────────────────────────────
          REMOTE_IP="''${1:-}"
          REMOTE_PORT="''${2:-11435}"
          TOKEN="''${MTS_TOKEN:-mts_secret_token}"
          LOCAL_PORT="11434"
          
          if [ -z "$REMOTE_IP" ]; then
            echo "[ERROR] Remote IP not provided."
            echo ""
            echo "Usage: mts-local <remote_tailscale_ip> [remote_port]"
            echo ""
            echo "Example:"
            echo "  mts-local 100.x.x.x"
            echo "  mts-local 100.x.x.x 11435"
            echo ""
            echo "Get your remote Tailscale IP by running 'tailscale ip -4' on the server."
            exit 1
          fi

          echo "[CONFIG] Remote: $REMOTE_IP:$REMOTE_PORT"
          echo "[CONFIG] Local:  127.0.0.1:$LOCAL_PORT"

          # ─── PHASE 2: BUILD (Setup Tunnel) ────────────────────────────────
          echo ""
          echo "[1/4] 🔨 BUILD: Configuring tunnel..."
          
          mkdir -p /tmp/mts-swarm
          cat > /tmp/mts-swarm/rathole-client.toml <<EOF
[client]
remote_addr = "$REMOTE_IP:$REMOTE_PORT"

[client.services.ollama]
type = "tcp"
token = "$TOKEN"
local_addr = "127.0.0.1:$LOCAL_PORT"
EOF
          echo "[OK] Client config created"

          # ─── PHASE 3: VERIFY (Test Connection) ────────────────────────────
          echo ""
          echo "[2/4] ✅ VERIFY: Testing connectivity..."
          
          if ! command -v rathole &> /dev/null; then
            echo "[INSTALL] Installing rathole..."
            ${pkgs.rathole}/bin/rathole --version 2>/dev/null || {
              echo "[ERROR] rathole not available. Install with: nix-shell -p rathole"
              exit 1
            }
          fi
          
          # Test if remote is reachable
          if command -v nc &> /dev/null; then
            if nc -z -w5 "$REMOTE_IP" "$REMOTE_PORT" 2>/dev/null; then
              echo "[OK] Remote endpoint is reachable"
            else
              echo "[WARN] Remote endpoint not responding (may still work)"
            fi
          fi

          # ─── PHASE 4: CONNECT (Establish Tunnel) ─────────────────────────
          echo ""
          echo "[3/4] 🔌 CONNECT: Establishing tunnel..."
          
          LOCAL_CLEANUP_DONE=0
          cleanup() {
            if [ $LOCAL_CLEANUP_DONE -eq 1 ]; then
              return
            fi
            LOCAL_CLEANUP_DONE=1
            
            echo ""
            echo "╔════════════════════════════════════════════════════════════════╗"
            echo "║  🔌 DISCONNECTING LOCAL PORT                                   ║"
            echo "╚════════════════════════════════════════════════════════════════╝"
            
            echo "[SHUTDOWN] Stopping rathole client..."
            pkill -f "rathole.*client" 2>/dev/null || true
            
            echo "[OK] Local port $LOCAL_PORT is now CLEAN."
            exit 0
          }
          
          trap cleanup INT TERM EXIT

          # Start rathole client
          ${pkgs.rathole}/bin/rathole /tmp/mts-swarm/rathole-client.toml > /tmp/mts-swarm/rathole-client.log 2>&1 &
          RATHOLE_PID=$!
          echo "[OK] Rathole client PID: $RATHOLE_PID"

          # Wait for tunnel to establish
          echo "[WAIT] Waiting for tunnel handshake (5s)..."
          sleep 5

          # ─── PHASE 5: VERIFY (Health Check) ──────────────────────────────
          echo ""
          echo "[4/4] 🩺 HEALTH CHECK: Testing inference endpoint..."
          
          HEALTH_URL="http://127.0.0.1:$LOCAL_PORT/health"
          MODELS_URL="http://127.0.0.1:$LOCAL_PORT/v1/models"
          
          # Try health endpoint
          if curl -s "$HEALTH_URL" > /dev/null 2>&1; then
            echo "[OK] Health endpoint responding"
          fi
          
          # Try models endpoint
          MODELS_RESPONSE=$(curl -s "$MODELS_URL" 2>/dev/null || echo "")
          if [ -n "$MODELS_RESPONSE" ]; then
            echo "[OK] Models endpoint responding"
            echo "[INFO] Available models:"
            echo "$MODELS_RESPONSE" | ${pkgs.jq}/bin/jq -r '.data[].id' 2>/dev/null || echo "$MODELS_RESPONSE"
          fi

          echo ""
          echo "╔════════════════════════════════════════════════════════════════╗"
          echo "║  🟢 CONNECTION ESTABLISHED                                     ║"
          echo "╠════════════════════════════════════════════════════════════════╣"
          echo "║  Local API:    http://127.0.0.1:$LOCAL_PORT/v1                              ║"
          echo "║  Remote:       $REMOTE_IP:$REMOTE_PORT                                      ║"
          echo "╠════════════════════════════════════════════════════════════════╣"
          echo "║  Usage Examples:                                               ║"
          echo "║  curl http://127.0.0.1:$LOCAL_PORT/v1/models                                  ║"
          echo "║  curl http://127.0.0.1:$LOCAL_PORT/v1/completions -d '{...}'                  ║"
          echo "╠════════════════════════════════════════════════════════════════╣"
          echo "║  Press Ctrl+C to disconnect                                    ║"
          echo "╚════════════════════════════════════════════════════════════════╝"
          echo ""

          # Keep alive
          while true; do
            if ! kill -0 $RATHOLE_PID 2>/dev/null; then
              echo "[ERROR] Tunnel process died. Checking logs..."
              tail -20 /tmp/mts-swarm/rathole-client.log 2>/dev/null || true
              exit 1
            fi
            sleep 10
          done
        '';

      in {
        # Development shells for manual operation
        devShells = {
          default = pkgs.mkShell {
            name = "mts-swarm";
            buildInputs = with pkgs; [
              rathole
              tailscale
              curl
              jq
              git
              cmake
              gnumake
              gcc
              cudatoolkit
              linuxPackages.nvidia_x11
            ];
            shellHook = ''
              echo "🔥 MTS SWARM: Development Environment"
              echo "Commands: mts-remote, mts-local <ip>"
              export PS1="\[\033[38;5;208m\][mts-swarm]\[\033[0m\] $PS1"
            '';
          };
          
          remote = pkgs.mkShell {
            name = "mts-remote";
            buildInputs = with pkgs; [
              rathole
              tailscale
              curl
              jq
            ];
            shellHook = ''
              ${remoteScript}/bin/mts-remote
            '';
          };
          
          local = pkgs.mkShell {
            name = "mts-local";
            buildInputs = with pkgs; [
              rathole
              curl
              jq
            ];
            shellHook = ''
              echo "Run: mts-local <remote_tailscale_ip>"
            '';
          };
        };

        # One-command apps
        apps = {
          default = {
            type = "app";
            program = "${remoteScript}/bin/mts-remote";
          };
          
          remote = {
            type = "app";
            program = "${remoteScript}/bin/mts-remote";
          };
          
          local = {
            type = "app";
            program = "${localScript}/bin/mts-local";
          };
        };

        # Packages for standalone installation
        packages = {
          mts-remote = remoteScript;
          mts-local = localScript;
          default = remoteScript;
        };
      });
}
