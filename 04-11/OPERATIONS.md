# MTS Operations Guide

Human-memorable command reference for senior technical staff operating the Model Training/Inference Swarm.

## Quick Reference

```bash
# Lifecycle
mts up              # Start the swarm
mts down            # Stop the swarm
mts doctor          # Diagnose issues

# Monitoring  
mts status          # Health check
mts status --watch  # Live monitoring
mts logs -f         # Stream logs (tail -f style)

# Networking
mts tunnel          # Show Tailscale status

# Agent Setup
mts search          # Configure internet search for OpenCode/Pi
```

## Installation

```bash
# Install mts command to ~/.local/bin
make install

# Or use directly from repo
./mts up
```

Add to your shell profile:
```bash
export PATH="$HOME/.local/bin:$PATH"
```

## Commands

### `mts up` - Start the Swarm

Starts llama-server and configures Tailscale HTTPS.

```bash
mts up                      # Standard start
mts up --optimized          # With flash attention + batching
mts up --foreground         # Run in foreground (debug)
```

### `mts down` - Stop the Swarm

Gracefully stops all services.

```bash
mts down
```

### `mts status` - Health Check

Shows comprehensive cluster status.

```bash
mts status                  # One-shot check
mts status --watch          # Continuous monitoring (refreshes every 2s)
```

### `mts logs` - View Logs

Stream or view inference logs.

```bash
mts logs                    # Last 50 lines
mts logs -f                 # Follow (like tail -f)
mts logs -n 100             # Last 100 lines
```

### `mts doctor` - Diagnostics

Quick system health check with fix suggestions.

```bash
mts doctor
```

Output:
```
✓ llama-server: running (PID: 12345)
✓ tailscaled: running
✓ Tailscale HTTPS: active
! GPU utilization: 0% (model may be idle)

Quick fixes:
  mts down && mts up    Restart swarm
  mts logs -f           Debug inference
```

### `mts search` - Agent Search Setup

Configure internet search for OpenCode and Pi agents.

```bash
# Basic (Exa only, no API key)
mts search

# With Brave fallback (recommended)
mts search --brave-api-key YOUR_KEY

# Full redundancy
mts search --brave-api-key KEY --with-free-fallback
```

### `mts tunnel` - Network Status

Shows current Tailscale tunnel configuration.

```bash
mts tunnel
```

## Nix Shell (Reproducible Environment)

Enter a reproducible development environment:

```bash
nix-shell
# Now 'mts' is in PATH, all dependencies available
mts up
```

## Makefile Targets

For C programmers who prefer `make`:

```bash
make build          # Build llama.cpp
make install        # Install mts command
make clean          # Clean build artifacts
make test           # Run health checks
make up             # Start swarm
make down           # Stop swarm
make logs           # Stream logs
```

## API Access

After `mts up`, the API is available at:

```
# Local
http://127.0.0.1:11434/v1

# Via Tailscale (from any device in your tailnet)
https://<hostname>.<tailnet>.ts.net/v1
```

Test:
```bash
curl http://127.0.0.1:11434/v1/models
```

## File Locations

| Path | Purpose |
|------|---------|
| `~/.local/bin/mts` | Installed command |
| `/tmp/mts-swarm/inference.log` | Inference logs |
| `~/.config/opencode/opencode.json` | OpenCode config |
| `~/.pi/agent/mcp.json` | Pi agent config |
| `./llama.cpp/build/bin/llama-server` | Inference binary |

## Troubleshooting

### "Command not found"
```bash
make install
export PATH="$HOME/.local/bin:$PATH"
```

### "llama-server not running"
```bash
mts doctor
mts logs -f        # Check for errors
make build         # Rebuild if needed
```

### "Tailscale not connecting"
```bash
tailscale status
sudo tailscale up
```

### GPU out of memory
```bash
# Check usage
nvidia-smi

# Reduce context size in mts-swarm-daemon.sh
# Edit: -c 262144 → -c 131072
```

## Environment Variables

| Variable | Description |
|----------|-------------|
| `MTS_OPTIMIZED` | Enable optimizations (flash attn, etc.) |
| `TS_SOCKET` | Override Tailscale socket path |
| `OLLAMA_PORT` | Override inference port (default: 11434) |
| `BRAVE_API_KEY` | Brave Search API key for agents |
| `EXA_API_KEY` | Exa API key for agents |

## Design Philosophy

This interface follows UNIX principles:

1. **Do one thing well** - Each command has a clear purpose
2. **Compose** - Commands chain together (`mts down && mts up`)
3. **Text interface** - Output is pipeable and grep-able
4. **Fail loudly** - Errors are clear and actionable
5. **Help available** - Every command has `--help`

The `mts` command is intentionally similar to `git`, `kubectl`, and `docker` - tools senior staff use daily.

## Dayturn Workflow (Full Turnaround in a Day)

For rapid instance migration, use the `dayturn` command:

```bash
# First time on new instance
dayturn init              # One-time setup
dayturn verify            # Check everything

# Daily workflow
mts up                    # Start working
# ... do work ...
mts down                  # Stop services
dayturn backup            # Save state

# On next instance
dayturn init              # Setup
dayturn restore           # Restore configs
mts up                    # Resume work
```

### Dayturn Commands

| Command | Purpose |
|---------|---------|
| `dayturn init` | First-time setup on new instance |
| `dayturn backup` | Save state before teardown |
| `dayturn restore` | Restore from backup |
| `dayturn verify` | Check everything is working |
| `dayturn teardown` | Prepare for termination |

### Model Management

```bash
# Download with presets
download-model.sh gemma-4-31B-q4
download-model.sh llama-3-70B-q4

# Or from URL
download-model.sh https://example.com/model.gguf

# Via make
make download-model MODEL=gemma-4-31B-q4
```

## Configuration

Copy and customize the config file:

```bash
cp config/mts.conf.example config/mts.conf
# Edit config/mts.conf with your settings
```

## See Also

- `AGENT_SEARCH_SETUP.md` - Detailed search configuration
- `mts --help` - Command help
- `mts <cmd> --help` - Subcommand help
