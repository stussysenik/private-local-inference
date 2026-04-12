#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════════
# Unified Internet Search Setup for Local Agents
# Sets up web search for OpenCode + Pi with primary/fallback chain
# 
# Usage: ./setup_search_all.sh [OPTIONS]
# 
# Examples:
#   ./setup_search_all.sh                                    # Basic setup (Exa only)
#   ./setup_search_all.sh --brave-api-key XXX                # Add Brave fallback
#   ./setup_search_all.sh --exa-api-key XXX --brave-api-key YYY  # Full setup
# ═══════════════════════════════════════════════════════════════════════════════

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_ok() { echo -e "${GREEN}[OK]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }
log_section() { echo -e "${CYAN}$1${NC}"; }

# Configuration
EXA_API_KEY="${EXA_API_KEY:-}"
BRAVE_API_KEY="${BRAVE_API_KEY:-}"
SETUP_OPENCODE="${SETUP_OPENCODE:-true}"
SETUP_PI="${SETUP_PI:-true}"
INSTALL_FREE_FALLBACK="${INSTALL_FREE_FALLBACK:-false}"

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
        --opencode-only)
            SETUP_PI="false"
            shift
            ;;
        --pi-only)
            SETUP_OPENCODE="false"
            shift
            ;;
        --with-free-fallback)
            INSTALL_FREE_FALLBACK="true"
            shift
            ;;
        --help|-h)
            echo "Unified Internet Search Setup for Local Agents"
            echo ""
            echo "Usage: $0 [OPTIONS]"
            echo ""
            echo "Options:"
            echo "  --exa-api-key KEY         Exa API key (optional, higher rate limits)"
            echo "  --brave-api-key KEY       Brave Search API key (recommended)"
            echo "  --opencode-only           Only configure OpenCode"
            echo "  --pi-only                 Only configure Pi agent"
            echo "  --with-free-fallback      Install open-websearch (no API key, less reliable)"
            echo "  --help, -h                Show this help"
            echo ""
            echo "Environment variables:"
            echo "  EXA_API_KEY               Exa API key"
            echo "  BRAVE_API_KEY             Brave Search API key"
            echo ""
            echo "Examples:"
            echo "  $0                                              # Basic: Exa only"
            echo "  $0 --brave-api-key YOUR_KEY                     # + Brave fallback"
            echo "  $0 --brave-api-key KEY --with-free-fallback     # Full chain"
            exit 0
            ;;
        *)
            log_error "Unknown option: $1"
            exit 1
            ;;
    esac
done

echo ""
log_section "╔══════════════════════════════════════════════════════════════════╗"
log_section "║        UNIFIED INTERNET SEARCH SETUP FOR LOCAL AGENTS            ║"
log_section "╚══════════════════════════════════════════════════════════════════╝"
echo ""

# ═══════════════════════════════════════════════════════════════════════════════
# System check
# ═══════════════════════════════════════════════════════════════════════════════
log_info "Checking system..."

MISSING_DEPS=()

if ! command -v node &> /dev/null; then
    MISSING_DEPS+=("nodejs")
fi

if ! command -v npx &> /dev/null; then
    MISSING_DEPS+=("npm/npx")
fi

if [[ ${#MISSING_DEPS[@]} -gt 0 ]]; then
    log_warn "Missing dependencies: ${MISSING_DEPS[*]}"
    log_info "Install with:"
    echo "  curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -"
    echo "  sudo apt install -y nodejs"
    echo ""
    read -p "Continue anyway? [y/N] " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        exit 1
    fi
fi

# ═══════════════════════════════════════════════════════════════════════════════
# Install free fallback (optional)
# ═══════════════════════════════════════════════════════════════════════════════
if [[ "$INSTALL_FREE_FALLBACK" == "true" ]]; then
    log_info "Installing open-websearch (free, no API key)..."
    
    FREE_SEARCH_DIR="$SCRIPT_DIR/../mcp-servers/open-websearch"
    
    if [[ -d "$FREE_SEARCH_DIR" ]]; then
        log_ok "open-websearch already exists"
    else
        mkdir -p "$FREE_SEARCH_DIR"
        cd "$FREE_SEARCH_DIR"
        
        # Clone or download
        if command -v git &> /dev/null; then
            git clone --depth 1 https://github.com/jiangge/open-webSearch.git . 2>/dev/null || {
                log_warn "Could not clone open-websearch"
                INSTALL_FREE_FALLBACK="false"
            }
        else
            log_warn "git not found, cannot install open-websearch"
            INSTALL_FREE_FALLBACK="false"
        fi
        
        # Build if cloned successfully
        if [[ "$INSTALL_FREE_FALLBACK" == "true" ]] && [[ -f "package.json" ]]; then
            npm install && npm run build 2>/dev/null || {
                log_warn "Failed to build open-websearch"
                INSTALL_FREE_FALLBACK="false"
            }
        fi
    fi
    
    if [[ "$INSTALL_FREE_FALLBACK" == "true" ]]; then
        log_ok "open-websearch installed at: $FREE_SEARCH_DIR"
    fi
fi

# ═══════════════════════════════════════════════════════════════════════════════
# Setup OpenCode
# ═══════════════════════════════════════════════════════════════════════════════
if [[ "$SETUP_OPENCODE" == "true" ]]; then
    echo ""
    log_section "┌─────────────────────────────────────────────────────────────────┐"
    log_section "│                    CONFIGURING OPENCODE                         │"
    log_section "└─────────────────────────────────────────────────────────────────┘"
    echo ""
    
    OPENCODE_CONFIG_DIR="${OPENCODE_CONFIG_DIR:-$HOME/.config/opencode}"
    mkdir -p "$OPENCODE_CONFIG_DIR"
    OPENCODE_CONFIG="$OPENCODE_CONFIG_DIR/opencode.json"
    
    # Build configuration
    cat > "$OPENCODE_CONFIG" << EOF
{
  "websearch": {
    "provider": "exa"
  },
  "mcp": {
EOF

    # Add Exa if API key
    if [[ -n "$EXA_API_KEY" ]]; then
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
    fi
    
    # Add Brave if API key
    if [[ -n "$BRAVE_API_KEY" ]]; then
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
        # Remove trailing comma if no free fallback
        if [[ "$INSTALL_FREE_FALLBACK" != "true" ]]; then
            sed -i '$ s/,$//' "$OPENCODE_CONFIG"
        fi
    fi
    
    # Add free fallback if installed
    if [[ "$INSTALL_FREE_FALLBACK" == "true" && -d "$SCRIPT_DIR/../mcp-servers/open-websearch/build" ]]; then
        cat >> "$OPENCODE_CONFIG" << EOF
    ,
    "open-websearch": {
      "type": "local",
      "command": ["node", "$SCRIPT_DIR/../mcp-servers/open-websearch/build/index.js"],
      "enabled": true
    }
EOF
    fi
    
    # Close configuration
    cat >> "$OPENCODE_CONFIG" << 'EOF'
  }
}
EOF
    
    log_ok "OpenCode configuration: $OPENCODE_CONFIG"
    
    # Show what was configured
    echo ""
    echo "  Configured providers:"
    echo "    ✓ Exa (built-in websearch)"
    [[ -n "$EXA_API_KEY" ]] && echo "      └─ With API key (higher limits)"
    [[ -n "$BRAVE_API_KEY" ]] && echo "    ✓ Brave Search (fallback)"
    [[ "$INSTALL_FREE_FALLBACK" == "true" ]] && echo "    ✓ open-websearch (emergency fallback)"
fi

# ═══════════════════════════════════════════════════════════════════════════════
# Setup Pi
# ═══════════════════════════════════════════════════════════════════════════════
if [[ "$SETUP_PI" == "true" ]]; then
    echo ""
    log_section "┌─────────────────────────────────────────────────────────────────┐"
    log_section "│                    CONFIGURING PI AGENT                         │"
    log_section "└─────────────────────────────────────────────────────────────────┘"
    echo ""
    
    PI_CONFIG_DIR="${PI_CONFIG_DIR:-$HOME/.pi/agent}"
    mkdir -p "$PI_CONFIG_DIR"
    PI_MCP_CONFIG="$PI_CONFIG_DIR/mcp.json"
    
    # Build MCP configuration for Pi
    cat > "$PI_MCP_CONFIG" << 'EOF'
{
  "mcpServers": {
EOF

    # Add Brave if API key
    if [[ -n "$BRAVE_API_KEY" ]]; then
        cat >> "$PI_MCP_CONFIG" << EOF
    "brave-search": {
      "command": "npx",
      "args": ["-y", "@brave/brave-search-mcp-server"],
      "env": {
        "BRAVE_API_KEY": "$BRAVE_API_KEY"
      }
    }
EOF
        BRAVE_IN_PI=true
    else
        BRAVE_IN_PI=false
    fi
    
    # Add free fallback if installed
    if [[ "$INSTALL_FREE_FALLBACK" == "true" && -d "$SCRIPT_DIR/../mcp-servers/open-websearch/build" ]]; then
        if [[ "$BRAVE_IN_PI" == "true" ]]; then
            echo "," >> "$PI_MCP_CONFIG"
        fi
        cat >> "$PI_MCP_CONFIG" << EOF
    "open-websearch": {
      "command": "node",
      "args": ["$SCRIPT_DIR/../mcp-servers/open-websearch/build/index.js"]
    }
EOF
    fi
    
    # Close configuration
    cat >> "$PI_MCP_CONFIG" << 'EOF'
  }
}
EOF
    
    log_ok "Pi MCP configuration: $PI_MCP_CONFIG"
    
    # Show what was configured
    echo ""
    echo "  Configured providers:"
    [[ "$BRAVE_IN_PI" == "true" ]] && echo "    ✓ Brave Search"
    [[ "$INSTALL_FREE_FALLBACK" == "true" ]] && echo "    ✓ open-websearch (fallback)"
fi

# ═══════════════════════════════════════════════════════════════════════════════
# Summary
# ═══════════════════════════════════════════════════════════════════════════════
echo ""
log_section "╔══════════════════════════════════════════════════════════════════╗"
log_section "║                        SETUP COMPLETE                            ║"
log_section "╚══════════════════════════════════════════════════════════════════╝"
echo ""

echo "📋 FALLBACK CHAIN:"
echo ""
echo "  OpenCode:"
echo "    1. Exa (built-in) → Primary"
[[ -n "$BRAVE_API_KEY" ]] && echo "    2. Brave Search   → Fallback"
[[ "$INSTALL_FREE_FALLBACK" == "true" ]] && echo "    3. open-websearch → Emergency"

echo ""
echo "  Pi Agent:"
[[ "$BRAVE_IN_PI" == "true" ]] && echo "    1. Brave Search   → Primary"
[[ "$INSTALL_FREE_FALLBACK" == "true" ]] && echo "    2. open-websearch → Fallback"
[[ "$BRAVE_IN_PI" != "true" && "$INSTALL_FREE_FALLBACK" != "true" ]] && echo "    ⚠️  No search providers configured"

echo ""
echo "🚀 NEXT STEPS:"
echo ""
echo "  1. Restart your agents:"
[[ "$SETUP_OPENCODE" == "true" ]] && echo "     - OpenCode: Close and reopen"
[[ "$SETUP_PI" == "true" ]] && echo "     - Pi: Close and reopen"
echo ""
echo "  2. Test the search:"
echo "     Ask: 'What is the weather in London today?'"
echo "     or:  'Search for latest AI news'"
echo ""
echo "  3. Verify MCP tools:"
[[ "$SETUP_OPENCODE" == "true" ]] && echo "     - OpenCode: Ctrl+P → '/mcp'"
[[ "$SETUP_PI" == "true" ]] && echo "     - Pi: Type '/mcp' (if adapter installed)"
echo ""

if [[ -z "$BRAVE_API_KEY" ]]; then
    echo "💡 TIP: Get a Brave Search API key for 2000 free queries/month:"
    echo "   https://api.search.brave.com/app/keys"
    echo "   Then re-run: $0 --brave-api-key YOUR_KEY"
    echo ""
fi

# Validate JSON files
if command -v jq &> /dev/null; then
    if [[ "$SETUP_OPENCODE" == "true" ]] && jq empty "$OPENCODE_CONFIG" 2>/dev/null; then
        log_ok "OpenCode config: Valid JSON"
    fi
    if [[ "$SETUP_PI" == "true" ]] && jq empty "$PI_MCP_CONFIG" 2>/dev/null; then
        log_ok "Pi config: Valid JSON"
    fi
fi

log_ok "All done! Your agents can now search the web."
