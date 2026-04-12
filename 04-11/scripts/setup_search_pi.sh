#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════════
# Pi Agent Internet Search Setup
# Configures MCP adapter and search servers for Pi agent
# 
# Usage: ./setup_search_pi.sh [--brave-api-key KEY] [--install-adapter]
# ═══════════════════════════════════════════════════════════════════════════════

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_ok() { echo -e "${GREEN}[OK]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

# Configuration
BRAVE_API_KEY="${BRAVE_API_KEY:-}"
INSTALL_ADAPTER="${INSTALL_ADAPTER:-false}"
PI_CONFIG_DIR="${PI_CONFIG_DIR:-$HOME/.pi/agent}"
PI_MCP_CONFIG="$PI_CONFIG_DIR/mcp.json"

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --brave-api-key)
            BRAVE_API_KEY="$2"
            shift 2
            ;;
        --install-adapter)
            INSTALL_ADAPTER="true"
            shift
            ;;
        --help|-h)
            echo "Usage: $0 [OPTIONS]"
            echo ""
            echo "Options:"
            echo "  --brave-api-key KEY    Brave Search API key (2000 free queries/month)"
            echo "  --install-adapter      Install pi-mcp-adapter (requires 'pi' CLI)"
            echo "  --help, -h             Show this help"
            echo ""
            echo "Environment variables:"
            echo "  BRAVE_API_KEY          Brave Search API key"
            echo "  PI_CONFIG_DIR          Pi config directory (default: ~/.pi/agent)"
            exit 0
            ;;
        *)
            log_error "Unknown option: $1"
            exit 1
            ;;
    esac
done

echo "═══════════════════════════════════════════════════════════════════"
echo "              Pi Agent Internet Search Setup"
echo "═══════════════════════════════════════════════════════════════════"
echo ""

# ═══════════════════════════════════════════════════════════════════════════════
# Check prerequisites
# ═══════════════════════════════════════════════════════════════════════════════
log_info "Checking prerequisites..."

if ! command -v node &> /dev/null && ! command -v npx &> /dev/null; then
    log_warn "Node.js/npx not found. MCP servers require Node.js."
    log_info "Install with: curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash - && sudo apt install -y nodejs"
fi

PI_CLI_AVAILABLE=false
if command -v pi &> /dev/null; then
    PI_CLI_AVAILABLE=true
    log_ok "Pi CLI found: $(which pi)"
else
    log_warn "Pi CLI not found in PATH. 'pi' commands will be skipped."
    log_info "Install Pi from: https://github.com/pi-bot/pi-cli"
fi

# Create config directory
mkdir -p "$PI_CONFIG_DIR"
log_ok "Config directory: $PI_CONFIG_DIR"

# ═══════════════════════════════════════════════════════════════════════════════
# Install MCP adapter (optional)
# ═══════════════════════════════════════════════════════════════════════════════
if [[ "$INSTALL_ADAPTER" == "true" && "$PI_CLI_AVAILABLE" == "true" ]]; then
    log_info "Installing pi-mcp-adapter..."
    if pi install npm:pi-mcp-adapter 2>/dev/null; then
        log_ok "pi-mcp-adapter installed"
    else
        log_warn "Failed to install pi-mcp-adapter (may already be installed)"
    fi
elif [[ "$INSTALL_ADAPTER" == "true" && "$PI_CLI_AVAILABLE" == "false" ]]; then
    log_warn "Cannot install adapter: Pi CLI not found"
fi

# ═══════════════════════════════════════════════════════════════════════════════
# Build MCP configuration
# ═══════════════════════════════════════════════════════════════════════════════
log_info "Building Pi MCP configuration..."

# Create mcp.json
cat > "$PI_MCP_CONFIG" << 'EOF'
{
  "mcpServers": {
EOF

# Add Brave if API key provided
if [[ -n "$BRAVE_API_KEY" ]]; then
    log_info "Adding Brave Search MCP"
    cat >> "$PI_MCP_CONFIG" << EOF
    "brave-search": {
      "command": "npx",
      "args": ["-y", "@brave/brave-search-mcp-server"],
      "env": {
        "BRAVE_API_KEY": "$BRAVE_API_KEY"
      }
    }
EOF
    BRAVE_CONFIGURED=true
else
    BRAVE_CONFIGURED=false
fi

# Close configuration
cat >> "$PI_MCP_CONFIG" << 'EOF'
  }
}
EOF

# Clean up empty servers object if no Brave
if [[ "$BRAVE_CONFIGURED" == "false" ]]; then
    cat > "$PI_MCP_CONFIG" << 'EOF'
{
  "mcpServers": {}
}
EOF
fi

log_ok "Configuration written to: $PI_MCP_CONFIG"

# ═══════════════════════════════════════════════════════════════════════════════
# Display configuration
# ═══════════════════════════════════════════════════════════════════════════════
echo ""
echo "═══════════════════════════════════════════════════════════════════"
echo "                    Configuration Summary"
echo "═══════════════════════════════════════════════════════════════════"
echo ""

if [[ "$BRAVE_CONFIGURED" == "true" ]]; then
    log_ok "✓ Brave Search: Configured"
    log_info "  └─ Tools: brave_web_search, brave_local_search"
    log_info "  └─ Config: $PI_MCP_CONFIG"
else
    log_warn "✗ No search providers configured"
    echo ""
    echo "To add Brave Search, get a free API key:"
    echo "  https://api.search.brave.com/app/keys"
    echo ""
    echo "Then run:"
    echo "  $0 --brave-api-key YOUR_KEY"
fi

echo ""
echo "═══════════════════════════════════════════════════════════════════"
echo "                    Available Tools"
echo "═══════════════════════════════════════════════════════════════════"
echo ""

if [[ "$BRAVE_CONFIGURED" == "true" ]]; then
    echo "  brave_web_search      - General web search"
    echo "  brave_local_search    - Local business search"
fi

echo ""
echo "═══════════════════════════════════════════════════════════════════"
echo "                    Next Steps"
echo "═══════════════════════════════════════════════════════════════════"
echo ""
echo "1. Restart Pi agent to load MCP configuration"
echo "   (Close and reopen Pi)"
echo ""

if [[ "$INSTALL_ADAPTER" == "true" && "$PI_CLI_AVAILABLE" == "true" ]]; then
    echo "2. Access MCP panel in Pi:"
    echo "   Type: /mcp"
    echo ""
    echo "3. Test the search:"
    echo "   Ask Pi: 'Search for recent AI breakthroughs'"
else
    echo "2. Install MCP adapter (recommended):"
    echo "   pi install npm:pi-mcp-adapter"
    echo ""
    echo "3. Or run this script with --install-adapter flag"
    echo ""
    echo "4. Test the search after restart"
fi

echo ""
echo "═══════════════════════════════════════════════════════════════════"

# Validate JSON
if command -v jq &> /dev/null; then
    if jq empty "$PI_MCP_CONFIG" 2>/dev/null; then
        log_ok "Configuration JSON is valid"
    else
        log_error "Configuration JSON is invalid!"
        exit 1
    fi
fi

log_ok "Setup complete!"
