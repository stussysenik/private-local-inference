# ═══════════════════════════════════════════════════════════════════════════════
# MTS Swarm - Makefile
# 
# Human-memorable build commands for senior technical staff.
# Follows standard Makefile conventions (all, clean, install, etc.)
#
# Usage:
#   make          - Build llama.cpp server
#   make install  - Install mts command to ~/bin
#   make clean    - Remove build artifacts
#   make test     - Run health checks
#   make up       - Start the swarm
#   make down     - Stop the swarm
# ═══════════════════════════════════════════════════════════════════════════════

.PHONY: all build install clean test up down status logs doctor help dayturn

# Configuration
PREFIX ?= $(HOME)/.local
BINDIR := $(PREFIX)/bin
LLAMA_DIR := llama.cpp
BUILD_DIR := $(LLAMA_DIR)/build

# Default target
all: build

# ═══════════════════════════════════════════════════════════════════════════════
# Build targets
# ═══════════════════════════════════════════════════════════════════════════════

build: $(BUILD_DIR)/bin/llama-server

$(BUILD_DIR)/bin/llama-server: $(LLAMA_DIR)/CMakeLists.txt
	@echo "Building llama.cpp with CUDA support..."
	mkdir -p $(BUILD_DIR)
	cd $(BUILD_DIR) && cmake .. \
		-DGGML_CUDA=ON \
		-DGGML_CUDA_FA=ON \
		-DGGML_CUDA_GRAPHS=ON \
		-DCMAKE_BUILD_TYPE=Release
	cd $(BUILD_DIR) && cmake --build . --config Release -j$(shell nproc)
	@echo "Build complete: $(BUILD_DIR)/bin/llama-server"

clean:
	@echo "Cleaning build artifacts..."
	rm -rf $(BUILD_DIR)
	@echo "Clean complete"

# ═══════════════════════════════════════════════════════════════════════════════
# Installation targets
# ═══════════════════════════════════════════════════════════════════════════════

install: $(BINDIR)/mts

$(BINDIR)/mts: bin/mts
	@echo "Installing mts to $(BINDIR)..."
	mkdir -p $(BINDIR)
	cp bin/mts $(BINDIR)/
	chmod +x $(BINDIR)/mts
	@echo "Installed. Add to PATH: export PATH=$(BINDIR):\$$PATH"

uninstall:
	@echo "Removing mts from $(BINDIR)..."
	rm -f $(BINDIR)/mts
	@echo "Uninstalled"

# ═══════════════════════════════════════════════════════════════════════════════
# Runtime targets (shortcuts to mts command)
# ═══════════════════════════════════════════════════════════════════════════════

up:
	./bin/mts up

down:
	./bin/mts down

status:
	./bin/mts status

logs:
	./bin/mts logs -f

doctor:
	./bin/mts doctor

tunnel:
	./bin/mts tunnel

search:
	./bin/mts search

# ═══════════════════════════════════════════════════════════════════════════════
# Test and verification
# ═══════════════════════════════════════════════════════════════════════════════

test: test-build test-runtime

test-build:
	@echo "Testing build..."
	@test -f $(BUILD_DIR)/bin/llama-server || (echo "FAIL: llama-server not built"; exit 1)
	@echo "OK: llama-server built"

test-runtime:
	@echo "Testing runtime..."
	@pgrep -f llama-server > /dev/null && echo "OK: llama-server running" || echo "WARN: llama-server not running"
	@pgrep -x tailscaled > /dev/null && echo "OK: tailscaled running" || echo "WARN: tailscaled not running"

# ═══════════════════════════════════════════════════════════════════════════════
# Dayturn (rapid turnaround)
# ═══════════════════════════════════════════════════════════════════════════════

dayturn-init:
	./dayturn.sh init

dayturn-backup:
	./dayturn.sh backup

dayturn-restore:
	./dayturn.sh restore

dayturn-verify:
	./dayturn.sh verify

dayturn-teardown:
	./dayturn.sh teardown

# ═══════════════════════════════════════════════════════════════════════════════
# Model management
# ═══════════════════════════════════════════════════════════════════════════════

download-model:
	@echo "Usage: make download-model MODEL=gemma-4-31B-q4"
	@if [ -z "$(MODEL)" ]; then \
		echo "Error: MODEL not specified"; \
		echo "Available: gemma-4-31B-q4, gemma-4-27B-q4, llama-3-70B-q4, mixtral-8x7B-q4"; \
		exit 1; \
	fi
	./download-model.sh $(MODEL)

# ═══════════════════════════════════════════════════════════════════════════════
# Help
# ═══════════════════════════════════════════════════════════════════════════════

help:
	@echo "MTS Swarm - Makefile targets"
	@echo ""
	@echo "BUILD TARGETS:"
	@echo "  make build       Build llama.cpp server"
	@echo "  make clean       Remove build artifacts"
	@echo "  make all         Same as 'make build'"
	@echo ""
	@echo "INSTALL TARGETS:"
	@echo "  make install     Install mts command to ~/bin"
	@echo "  make uninstall   Remove mts command"
	@echo ""
	@echo "RUNTIME TARGETS:"
	@echo "  make up          Start the swarm"
	@echo "  make down        Stop the swarm"
	@echo "  make status      Check cluster health"
	@echo "  make logs        Stream inference logs"
	@echo "  make doctor      Run diagnostics"
	@echo "  make tunnel      Show tunnel status"
	@echo "  make search      Setup agent search"
	@echo ""
	@echo "MODEL TARGETS:"
	@echo "  make download-model MODEL=gemma-4-31B-q4"
	@echo ""
	@echo "DAYTURN TARGETS (rapid turnaround):"
	@echo "  make dayturn-init        Setup new instance"
	@echo "  make dayturn-backup      Save state"
	@echo "  make dayturn-restore     Restore from backup"
	@echo "  make dayturn-verify      Check system"
	@echo "  make dayturn-teardown    Prepare for termination"
	@echo ""
	@echo "TEST TARGETS:"
	@echo "  make test        Run all tests"
	@echo "  make test-build  Verify build artifacts"
	@echo "  make test-runtime Check running processes"
	@echo ""
	@echo "VARIABLES:"
	@echo "  PREFIX=path      Installation prefix (default: ~/.local)"
