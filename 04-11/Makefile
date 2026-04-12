# ═══════════════════════════════════════════════════════════════════════════════
# MTS Swarm - Multi-language Makefile
# 
# Philosophy: Use the right tool for each job
# - Shell (sh): Simple tasks, universal
# - Ruby (rake): Complex automation, devops
# - Lua (lua): Fast embedded, zero deps
# - Nix (nix): Reproducible builds
#
# Usage:
#   make              # Show all options
#   make up           # Start swarm (shell)
#   make rake setup   # Full setup (ruby)
#   make lua status   # Fast status (lua)
#   make nix          # Enter nix shell
# ═══════════════════════════════════════════════════════════════════════════════

.PHONY: all help up down status logs nix rake lua deploy benchmark h100

# ═══════════════════════════════════════════════════════════════════════════════
# Quick Actions (Shell - Universal)
# ═══════════════════════════════════════════════════════════════════════════════

all: help

up:
	@echo "Starting MTS Swarm..."
	@if command -v nix >/dev/null 2>&1; then \
		nix develop --command mts up; \
	elif [ -f mts.lua ]; then \
		lua mts.lua up; \
	else \
		echo "Run: nix develop && mts"; \
	fi

down:
	-pkill -f llama-server 2>/dev/null
	@echo "Stopped"

status:
	@echo "═══ Status ═══"
	@pgrep -f llama-server >/dev/null && echo "✓ llama-server" || echo "✗ llama-server"
	@pgrep -x tailscaled >/dev/null && echo "✓ tailscale" || echo "✗ tailscale"
	@curl -s http://127.0.0.1:11434/v1/models >/dev/null 2>&1 && echo "✓ API" || echo "✗ API"

logs:
	tail -f /tmp/mts-swarm/inference.log 2>/dev/null || echo "No logs yet"

# ═══════════════════════════════════════════════════════════════════════════════
# Nix (Reproducibility)
# ═══════════════════════════════════════════════════════════════════════════════

nix:
	nix develop

nix-run:
	nix run .#mts

nix-update:
	nix flake update

nix-clean:
	nix-collect-garbage -d

# ═══════════════════════════════════════════════════════════════════════════════
# Ruby (Complex Automation)
# ═══════════════════════════════════════════════════════════════════════════════

rake:
	@if command -v rake >/dev/null 2>&1; then \
		rake; \
	else \
		echo "Ruby/Rake not installed. Using shell fallback..."; \
		make help; \
	fi

rake-setup:
	rake setup

rake-deploy:
	rake deploy

rake-benchmark:
	rake benchmark

rake-backup:
	rake backup

# ═══════════════════════════════════════════════════════════════════════════════
# Lua (Fast Embedded)
# ═══════════════════════════════════════════════════════════════════════════════

lua:
	@if command -v lua >/dev/null 2>&1; then \
		lua mts.lua; \
	else \
		echo "Lua not installed. Install with: apt install lua5.4"; \
	fi

lua-status:
	lua mts.lua status

lua-deploy:
	lua mts.lua deploy $(REMOTE_HOST)

# ═══════════════════════════════════════════════════════════════════════════════
# Deployment & Operations
# ═══════════════════════════════════════════════════════════════════════════════

deploy:
	@if [ -z "$(REMOTE_HOST)" ]; then \
		echo "Usage: make deploy REMOTE_HOST=100.68.73.37"; \
		exit 1; \
	fi
	@echo "Deploying to $(REMOTE_HOST)..."
	@ssh $(REMOTE_USER)@$(REMOTE_HOST) 'bash -s' < scripts/remote-setup.sh

benchmark:
	@echo "Running benchmark..."
	@curl -s -w '\nTime: %{time_total}s\n' \
		-X POST http://127.0.0.1:11434/v1/completions \
		-H "Content-Type: application/json" \
		-d '{"prompt":"def fib(n):","max_tokens":50}' \
		2>/dev/null | tail -3

backup:
	@mkdir -p backups/$(shell date +%Y%m%d-%H%M%S)
	@cp -r ~/.config/opencode backups/$(shell date +%Y%m%d-%H%M%S)/ 2>/dev/null || true
	@cp -r ~/.pi backups/$(shell date +%Y%m%d-%H%M%S)/ 2>/dev/null || true
	@echo "✓ Backup created"

# ═══════════════════════════════════════════════════════════════════════════════
# H100 & GPU Specific
# ═══════════════════════════════════════════════════════════════════════════════

h100:
	@echo "═══ H100 Configuration ═══"
	@echo "export MTS_CTX=524288"
	@echo "export MTS_CACHE=fp16"
	@echo "export MTS_UBATCH=2048"
	@echo ""
	@echo "Then run: mts"

gpu-info:
	@nvidia-smi --query-gpu=name,memory.total,memory.used,temperature.gpu \
		--format=csv,noheader 2>/dev/null || echo "No nvidia-smi available"

# ═══════════════════════════════════════════════════════════════════════════════
# Help
# ═══════════════════════════════════════════════════════════════════════════════

help:
	@echo ""
	@echo "╔══════════════════════════════════════════════════════════════╗"
	@echo "║              MTS Swarm - Multi-Language Makefile             ║"
	@echo "╚══════════════════════════════════════════════════════════════╝"
	@echo ""
	@echo "QUICK (Shell):"
	@echo "  make up          Start swarm"
	@echo "  make down        Stop swarm"
	@echo "  make status      Check health"
	@echo "  make logs        Stream logs"
	@echo ""
	@echo "NIX (Reproducibility):"
	@echo "  make nix         Enter nix shell"
	@echo "  make nix-run     Run via nix"
	@echo "  make nix-update  Update flake"
	@echo ""
	@echo "RUBY (DevOps):"
	@echo "  make rake        Show rake tasks"
	@echo "  make rake-setup  Full setup"
	@echo "  make rake-deploy Deploy to remote"
	@echo ""
	@echo "LUA (Fast):"
	@echo "  make lua         Lua help"
	@echo "  make lua-status  Quick status"
	@echo "  make lua-deploy  Deploy (fast)"
	@echo ""
	@echo "OPERATIONS:"
	@echo "  make deploy REMOTE_HOST=xxx  Deploy"
	@echo "  make benchmark               Speed test"
	@echo "  make backup                  Save state"
	@echo "  make h100                    H100 config"
	@echo ""
	@echo "Pick your language: Shell (universal), Ruby (devops), Lua (fast), Nix (pure)"
