#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════════
# OpenCode Internet Search Setup
# Configures MCP servers for web search with primary + fallback chain
# 
# Usage: ./setup_search_opencode.sh [--exa-api-key KEY] [--brave-api-key KEY]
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
EXA_API_KEY="${EXA_API_KEY:-}"
BRAVE_API_KEY="${BRAVE_API_KEY:-}"
OPENCODE_CONFIG_DIR="${OPENCODE_CONFIG_DIR:-$HOME/.config/opencode}"
OPENCODE_CONFIG="$OPENCODE_CONFIG_DIR/opencode.json"

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --exa-api-key)
            EXA_API_KEY="$2"
            shift 2
            ;;
        --brave-api-key)
            BRAVE_API_KEY="$2"
            shift 2
            ;;
        --help|-h)
            echo "Usage: $0 [OPTIONS]"
            echo ""
            echo "Options:"
            echo "  --exa-api-key KEY     Exa API key (optional, for higher rate limits)"
            echo "  --brave-api-key KEY   Brave Search API key (recommended, 2000 free queries/month)"
            echo "  --help, -h            Show this help"
            echo ""
            echo "Environment variables:"
            echo "  EXA_API_KEY           Exa API key"
            echo "  BRAVE_API_KEY         Brave Search API key"
            echo "  OPENCODE_CONFIG_DIR   OpenCode config directory (default: ~/.config/opencode)"
            exit 0
            ;;
        *)
            log_error "Unknown option: $1"
            exit 1
            ;;
    esac
done

echo "═══════════════════════════════════════════════════════════════════"
echo "           OpenCode Internet Search Setup"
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

# Create config directory
mkdir -p "$OPENCODE_CONFIG_DIR"
log_ok "Config directory: $OPENCODE_CONFIG_DIR"

# ═══════════════════════════════════════════════════════════════════════════════
# Build configuration
# ═══════════════════════════════════════════════════════════════════════════════
log_info "Building OpenCode configuration..."

# Start with base configuration
cat > "$OPENCODE_CONFIG" << 'EOF'
{
  "websearch": {
    "provider": "exa"
  },
  "mcp": {
EOF

# Add Exa if API key provided
if [[ -n "$EXA_API_KEY" ]]; then
    log_info "Adding Exa search (with API key)"
    cat >> "$OPENCODE_CONFIG" << EOF
    "exa": {
      "type": "local",
      "command": ["npx", "-y", "@exa/exa-mcp-server"],
      "enabled": true,
      "environment": {
        "EXA_API_KEY": "$EXA_API_KEY"
      }
    },
EOF
else
    log_info "Adding Exa search (built-in, no API key required for basic use)"
fi

# Add Brave if API key provided
if [[ -n "$BRAVE_API_KEY" ]]; then
    log_info "Adding Brave Search MCP (fallback)"
    cat >> "$OPENCODE_CONFIG" << EOF
    "brave-search": {
      "type": "local",
      "command": ["npx", "-y", "@brave/brave-search-mcp-server"],
      "enabled": true,
      "environment": {
        "BRAVE_API_KEY": "$BRAVE_API_KEY"
      }
    }
EOF
else
    log_warn "No Brave API key provided. Get one at: https://api.search.brave.com/app/keys"
    log_info "Skipping Brave Search MCP (2000 free queries/month with API key)"
    # Remove trailing comma if no brave
    sed -i '$ s/,$//' "$OPENCODE_CONFIG"
fi

# Close configuration
cat >> "$OPENCODE_CONFIG" << 'EOF'
  }
}
EOF

log_ok "Configuration written to: $OPENCODE_CONFIG"

# ═══════════════════════════════════════════════════════════════════════════════
# Display configuration
# ═══════════════════════════════════════════════════════════════════════════════
echo ""
echo "═══════════════════════════════════════════════════════════════════"
echo "                    Configuration Summary"
echo "═══════════════════════════════════════════════════════════════════"
echo ""

if [[ -n "$EXA_API_KEY" ]]; then
    log_ok "✓ Exa Search: Configured with API key"
else
    log_ok "✓ Exa Search: Built-in (basic tier)"
fi

if [[ -n "$BRAVE_API_KEY" ]]; then
    log_ok "✓ Brave Search: Configured with API key"
    log_info "  └─ Tools: brave_web_search, brave_local_search"
else
    log_warn "✗ Brave Search: Not configured (get API key for 2000 free queries/month)"
fi

echo ""
echo "═══════════════════════════════════════════════════════════════════"
echo "                    Fallback Chain"
echo "═══════════════════════════════════════════════════════════════════"
echo ""
echo "  1. Primary:   Exa (built-in websearch)"
if [[ -n "$BRAVE_API_KEY" ]]; then
    echo "  2. Fallback:  Brave Search MCP"
fi
echo ""
echo "═══════════════════════════════════════════════════════════════════"
echo "                    Next Steps"
echo "═══════════════════════════════════════════════════════════════════"
echo ""
echo "1. Restart OpenCode to load new configuration"
echo "   (Close and reopen, or run: opencode --restart)"
echo ""
echo "2. Test the search:"
echo "   Ask OpenCode: 'What is the weather in London today?'"
echo ""
echo "3. Check MCP status:"
echo "   In OpenCode: Ctrl+P → '/mcp'"
echo ""
echo "═══════════════════════════════════════════════════════════════════"

# Validate JSON
if command -v jq &> /dev/null; then
    if jq empty "$OPENCODE_CONFIG" 2>/dev/null; then
        log_ok "Configuration JSON is valid"
    else
        log_error "Configuration JSON is invalid!"
        exit 1
    fi
fi

log_ok "Setup complete!"
