#!/usr/bin/env bash
# ═══════════════════════════════════════════════════════════════════════════════
# dayturn - Full turnaround in a day
# One-command setup/teardown for rapid instance migration
#
# Usage:
#   dayturn init     - First-time setup on new instance
#   dayturn backup   - Save state before teardown
#   dayturn restore  - Restore from backup
#   dayturn verify   - Check everything is working
#
# Philosophy: Treat infrastructure as ephemeral. Spin up, do work, tear down.
# ═══════════════════════════════════════════════════════════════════════════════

set -euo pipefail

readonly PROG="dayturn"
readonly VERSION="1.0.0"
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Colors
if [[ -t 1 ]]; then
    readonly RED='\033[0;31m' GREEN='\033[0;32m' YELLOW='\033[1;33m'
    readonly BLUE='\033[0;34m' CYAN='\033[0;36m' NC='\033[0m'
else
    readonly RED='' GREEN='' YELLOW='' BLUE='' CYAN='' NC=''
fi

err() { echo -e "${RED}✗${NC} $1" >&2; }
ok() { echo -e "${GREEN}✓${NC} $1"; }
info() { echo -e "${BLUE}→${NC} $1"; }
warn() { echo -e "${YELLOW}!${NC} $1"; }
section() { echo -e "\n${CYAN}▶ $1${NC}"; }

# Configuration file locations
CONFIG_FILE="${DAYTURN_CONFIG:-$HOME/.config/dayturn/config.sh}"
STATE_DIR="${DAYTURN_STATE:-/mnt/data/dayturn-state}"

cmd_init() {
    section "DAYTURN INIT - New Instance Setup"
    
    # 1. System prep
    info "Updating system packages..."
    sudo apt-get update -qq && sudo apt-get upgrade -y -qq 2>/dev/null || warn "Could not update packages"
    
    # 2. Install core dependencies
    section "Installing Core Dependencies"
    
    if ! command -v git &>/dev/null; then
        info "Installing git..."
        sudo apt-get install -y git
    fi
    ok "git: $(git --version | head -1)"
    
    if ! command -v curl &>/dev/null; then
        info "Installing curl..."
        sudo apt-get install -y curl
    fi
    ok "curl: installed"
    
    # 3. Node.js (for MCP servers)
    if ! command -v node &>/dev/null; then
        info "Installing Node.js..."
        curl -fsSL https://deb.nodesource.com/setup_20.x | sudo bash -
        sudo apt-get install -y nodejs
    fi
    ok "Node.js: $(node --version)"
    
    # 4. Clone/pull repository
    section "Setting up Repository"
    local repo_dir="$SCRIPT_DIR"
    if [[ ! -d "$repo_dir/.git" ]]; then
        info "Cloning repository..."
        git clone https://github.com/stussysenik/private-local-inference.git ~/mts-swarm
        repo_dir="~/mts-swarm"
    else
        info "Updating repository..."
        cd "$repo_dir" && git pull origin main
    fi
    ok "Repository ready: $repo_dir"
    
    # 5. Build llama.cpp (if needed)
    section "Building Inference Engine"
    if [[ ! -f "$repo_dir/llama.cpp/build/bin/llama-server" ]]; then
        info "Building llama.cpp (this takes 5-10 minutes)..."
        cd "$repo_dir"
        make build 2>&1 | tail -20
    else
        info "Using existing llama.cpp build"
    fi
    ok "llama-server: ready"
    
    # 6. Install mts command
    section "Installing mts CLI"
    cd "$repo_dir/04-11"
    make install PREFIX="$HOME/.local"
    ok "mts: installed to ~/.local/bin"
    
    # 7. Setup Tailscale
    section "Setting up Tailscale"
    if ! command -v tailscale &>/dev/null; then
        info "Installing Tailscale..."
        curl -fsSL https://tailscale.com/install.sh | sh
    fi
    
    if ! pgrep -x tailscaled &>/dev/null; then
        info "Starting tailscaled..."
        sudo tailscaled --tun=userspace-networking --socket=/tmp/tailscaled.sock &
        sleep 2
    fi
    
    info "Authenticating Tailscale (follow prompts)..."
    sudo tailscale up
    ok "Tailscale: connected"
    
    # 8. Create state directory
    mkdir -p "$STATE_DIR"
    ok "State directory: $STATE_DIR"
    
    section "INIT COMPLETE"
    echo ""
    echo "Next steps:"
    echo "  1. Download model: ./download-model.sh gemma-4-31B-q4"
    echo "  2. Start swarm: mts up"
    echo "  3. Verify: dayturn verify"
    echo ""
    echo "Or restore from backup: dayturn restore"
}

cmd_backup() {
    section "DAYTURN BACKUP - Saving State"
    
    mkdir -p "$STATE_DIR"
    local backup_name="backup-$(date +%Y%m%d-%H%M%S)"
    local backup_dir="$STATE_DIR/$backup_name"
    mkdir -p "$backup_dir"
    
    info "Capturing configuration..."
    
    # 1. Tailscale info
    tailscale status 2>/dev/null > "$backup_dir/tailscale-status.txt" || true
    tailscale serve status 2>/dev/null > "$backup_dir/tailscale-serve.txt" || true
    ok "Tailscale state: captured"
    
    # 2. Model info
    ls -la /mnt/data/models/ 2>/dev/null > "$backup_dir/models-list.txt" || true
    ok "Models: listed"
    
    # 3. Agent configs
    cp -r "$HOME/.config/opencode" "$backup_dir/" 2>/dev/null || true
    cp -r "$HOME/.pi" "$backup_dir/" 2>/dev/null || true
    ok "Agent configs: backed up"
    
    # 4. Create manifest
    cat > "$backup_dir/MANIFEST.txt" << EOF
Backup: $backup_name
Created: $(date)
Hostname: $(hostname)
Instance: $(curl -s http://169.254.169.254/latest/meta-data/instance-id 2>/dev/null || echo "unknown")

Contents:
  - tailscale-status.txt
  - tailscale-serve.txt
  - models-list.txt
  - opencode/ (if exists)
  - pi/ (if exists)

Restore with:
  dayturn restore $backup_name
EOF
    
    section "BACKUP COMPLETE"
    ok "Backup saved: $backup_dir"
    echo ""
    cat "$backup_dir/MANIFEST.txt"
}

cmd_restore() {
    local backup_name="${1:-}"
    
    if [[ -z "$backup_name" ]]; then
        # List available backups
        info "Available backups:"
        ls -1t "$STATE_DIR"/backup-* 2>/dev/null | head -10 | while read d; do
            echo "  - $(basename "$d")"
        done
        echo ""
        echo "Usage: dayturn restore <backup-name>"
        exit 0
    fi
    
    local backup_dir="$STATE_DIR/$backup_name"
    if [[ ! -d "$backup_dir" ]]; then
        err "Backup not found: $backup_name"
        exit 1
    fi
    
    section "DAYTURN RESTORE - Restoring from $backup_name"
    
    # 1. Restore agent configs
    if [[ -d "$backup_dir/opencode" ]]; then
        info "Restoring OpenCode config..."
        mkdir -p "$HOME/.config"
        cp -r "$backup_dir/opencode" "$HOME/.config/"
        ok "OpenCode: restored"
    fi
    
    if [[ -d "$backup_dir/pi" ]]; then
        info "Restoring Pi config..."
        cp -r "$backup_dir/pi" "$HOME/"
        ok "Pi: restored"
    fi
    
    # 2. Show Tailscale info from backup
    if [[ -f "$backup_dir/tailscale-status.txt" ]]; then
        info "Previous Tailscale state:"
        head -5 "$backup_dir/tailscale-status.txt"
    fi
    
    section "RESTORE COMPLETE"
    echo ""
    echo "Next steps:"
    echo "  1. Connect Tailscale: sudo tailscale up"
    echo "  2. Download models (if needed)"
    echo "  3. Start swarm: mts up"
    echo "  4. Verify: dayturn verify"
}

cmd_verify() {
    section "DAYTURN VERIFY - System Check"
    local failures=0
    
    # 1. Check binaries
    if command -v mts &>/dev/null; then
        ok "mts: installed ($(which mts))"
    else
        err "mts: not found"
        ((failures++))
    fi
    
    if [[ -f "$SCRIPT_DIR/llama.cpp/build/bin/llama-server" ]]; then
        ok "llama-server: built"
    else
        err "llama-server: not built"
        ((failures++))
    fi
    
    # 2. Check Tailscale
    if pgrep -x tailscaled &>/dev/null; then
        ok "tailscaled: running"
        local ts_ip=$(timeout 1 tailscale ip -4 2>/dev/null || echo "unknown")
        info "  IP: $ts_ip"
    else
        err "tailscaled: not running"
        ((failures++))
    fi
    
    # 3. Check GPU
    if command -v nvidia-smi &>/dev/null; then
        local gpu_name=$(nvidia-smi --query-gpu=name --format=csv,noheader 2>/dev/null | head -1)
        if [[ -n "$gpu_name" ]]; then
            ok "GPU: $gpu_name"
        else
            warn "GPU: nvidia-smi found but no GPU detected"
        fi
    else
        warn "GPU: nvidia-smi not found"
    fi
    
    # 4. Check models
    if [[ -d "/mnt/data/models" ]]; then
        local model_count=$(ls /mnt/data/models/*.gguf 2>/dev/null | wc -l)
        if [[ $model_count -gt 0 ]]; then
            ok "Models: $model_count found"
            ls /mnt/data/models/*.gguf 2>/dev/null | head -3 | sed 's/^/  /'
        else
            warn "Models: directory exists but no .gguf files"
        fi
    else
        warn "Models: /mnt/data/models not mounted"
    fi
    
    # 5. Check services
    if pgrep -f "llama-server" &>/dev/null; then
        ok "llama-server: running"
    else
        warn "llama-server: not running (run 'mts up' to start)"
    fi
    
    section "VERIFY SUMMARY"
    if [[ $failures -eq 0 ]]; then
        ok "All critical components ready"
        return 0
    else
        err "$failures critical issues found"
        echo ""
        echo "Fix with: dayturn init"
        return 1
    fi
}

cmd_teardown() {
    section "DAYTURN TEARDOWN - Preparing for migration"
    
    info "Creating final backup..."
    cmd_backup
    
    section "Stopping services..."
    mts down 2>/dev/null || true
    
    info "Stopping tailscaled..."
    sudo pkill -x tailscaled 2>/dev/null || true
    
    section "TEARDOWN COMPLETE"
    ok "Instance ready for termination"
    echo ""
    echo "Backup location: $STATE_DIR/"
    echo "Restore on new instance with: dayturn restore <backup-name>"
}

usage() {
    cat << EOF
${CYAN}dayturn${NC} ${VERSION} - Full turnaround in a day

${BLUE}USAGE:${NC}
    dayturn <command>

${BLUE}COMMANDS:${NC}
    init        First-time setup on new instance
    backup      Save state before teardown
    restore     Restore from backup
    verify      Check everything is working
    teardown    Prepare instance for termination
    help        Show this help

${BLUE}ENVIRONMENT:${NC}
    DAYTURN_CONFIG      Config file (default: ~/.config/dayturn/config.sh)
    DAYTURN_STATE       State directory (default: /mnt/data/dayturn-state)

${BLUE}WORKFLOW:${NC}
    # On new instance
    dayturn init        # One-time setup
    dayturn verify      # Check everything works
    
    # Before terminating
    dayturn backup      # Save state
    dayturn teardown    # Clean shutdown
    
    # On next instance
    dayturn init        # Setup
    dayturn restore     # Restore configs
    dayturn verify      # Check

EOF
}

main() {
    [[ $# -eq 0 ]] && { usage; exit 0; }
    
    local cmd=$1
    shift
    
    case $cmd in
        init) cmd_init "$@" ;;
        backup) cmd_backup "$@" ;;
        restore) cmd_restore "$@" ;;
        verify) cmd_verify "$@" ;;
        teardown) cmd_teardown "$@" ;;
        help|--help|-h) usage ;;
        *) err "Unknown command: $cmd"; usage; exit 1 ;;
    esac
}

main "$@"
