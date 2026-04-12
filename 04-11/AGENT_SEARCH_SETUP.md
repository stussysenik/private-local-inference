# Agent Internet Search Setup

This directory contains scripts to set up internet search capabilities for local AI agents (OpenCode, Pi) using MCP (Model Context Protocol) servers.

## Quick Start

```bash
# Basic setup (Exa only, no API key needed)
cd /home/ubuntu/private-local-inference/04-11/scripts
./setup_search_all.sh

# With Brave Search fallback (recommended)
./setup_search_all.sh --brave-api-key YOUR_BRAVE_API_KEY

# Full setup with all fallbacks
./setup_search_all.sh --brave-api-key KEY --with-free-fallback
```

## Architecture

### Fallback Chain

```
┌─────────────────────────────────────────────────────────────┐
│                    SEARCH FALLBACK CHAIN                    │
├─────────────────────────────────────────────────────────────┤
│                                                             │
│  OPENCODE:                                                  │
│    1. Exa (built-in)      → Primary                        │
│    2. Brave Search        → Fallback (API key required)    │
│    3. open-websearch      → Emergency (no API key)         │
│                                                             │
│  PI AGENT:                                                  │
│    1. Brave Search        → Primary (API key required)     │
│    2. open-websearch      → Fallback (no API key)          │
│                                                             │
└─────────────────────────────────────────────────────────────┘
```

### Providers

| Provider | API Key | Rate Limit | Quality | Reliability |
|----------|---------|------------|---------|-------------|
| **Exa** | Optional | 100/mo free | ⭐⭐⭐⭐⭐ | ⭐⭐⭐⭐⭐ |
| **Brave** | Required | 2000/mo free | ⭐⭐⭐⭐⭐ | ⭐⭐⭐⭐⭐ |
| **open-websearch** | No key | Unlimited | ⭐⭐⭐ | ⭐⭐⭐ |

## Scripts

### `setup_search_all.sh`

Unified setup for both OpenCode and Pi.

**Usage:**
```bash
./setup_search_all.sh [OPTIONS]

Options:
  --exa-api-key KEY         Exa API key (optional)
  --brave-api-key KEY       Brave Search API key (recommended)
  --opencode-only           Only configure OpenCode
  --pi-only                 Only configure Pi agent
  --with-free-fallback      Install open-websearch (scrapes Bing)
  --help, -h                Show help
```

**Examples:**
```bash
# Basic setup
./setup_search_all.sh

# With Brave fallback
./setup_search_all.sh --brave-api-key YOUR_KEY

# Full redundancy
./setup_search_all.sh --exa-api-key EXA_KEY --brave-api-key BRAVE_KEY --with-free-fallback
```

### `setup_search_opencode.sh`

Setup for OpenCode only.

**Usage:**
```bash
./setup_search_opencode.sh --brave-api-key YOUR_KEY
```

**Configuration:** `~/.config/opencode/opencode.json`

### `setup_search_pi.sh`

Setup for Pi agent only.

**Usage:**
```bash
./setup_search_pi.sh --brave-api-key YOUR_KEY --install-adapter
```

**Configuration:** `~/.pi/agent/mcp.json`

## Getting API Keys

### Brave Search (Recommended)

1. Go to: https://api.search.brave.com/app/keys
2. Create a free account
3. Generate an API key
4. 2000 queries/month free

### Exa (Optional)

1. Go to: https://dashboard.exa.ai/
2. Sign up for an account
3. Get API key
4. 100 queries/month free (unlimited with key on some tiers)

## Testing

After setup, restart your agent and test:

```
"What is the current weather in Tokyo?"
"Search for recent AI breakthroughs"
"Who won the latest Formula 1 race?"
```

If search is working, the agent will:
1. Call the search tool
2. Return current/real-time information
3. Cite sources

## Troubleshooting

### "MCP server not found"
- Ensure Node.js is installed: `node --version`
- Install Node.js: `curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash - && sudo apt install -y nodejs`

### "No search results"
- Check API key validity
- Verify key has available quota
- Try fallback provider

### "Tool not available"
- Restart the agent completely
- Check MCP status: Ctrl+P → /mcp (OpenCode) or type /mcp (Pi)
- Verify JSON config is valid: `jq empty ~/.config/opencode/opencode.json`

## File Locations

| File | Purpose |
|------|---------|
| `~/.config/opencode/opencode.json` | OpenCode configuration |
| `~/.pi/agent/mcp.json` | Pi MCP server configuration |
| `~/mcp-servers/open-websearch/` | Free search fallback (if installed) |

## Reproducibility Notes

### For New Instances

1. Install Node.js (if not present):
   ```bash
   curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -
   sudo apt install -y nodejs
   ```

2. Run setup script:
   ```bash
   cd /path/to/04-11/scripts
   ./setup_search_all.sh --brave-api-key $BRAVE_API_KEY
   ```

3. Restart agents

### Environment Variables

You can set these to avoid passing keys on command line:

```bash
export BRAVE_API_KEY="your-key-here"
export EXA_API_KEY="your-key-here"
./setup_search_all.sh
```

### Docker/Container Setup

If running in a container, ensure:
- Node.js is installed in the image
- MCP config is mounted from host or generated at startup
- Network access is available for MCP servers

## Security Considerations

- API keys are stored in plain text in config files
- Ensure `~/.config/opencode/` and `~/.pi/` have appropriate permissions (700)
- Do not commit config files with API keys to git
- Use environment variables when possible
- Rotate keys periodically

## Extending

To add more MCP servers:

1. Find MCP server on: https://github.com/modelcontextprotocol/servers
2. Add to config manually or extend the setup script
3. Example:
   ```json
   {
     "mcp": {
       "my-server": {
         "type": "local",
         "command": ["npx", "-y", "@vendor/mcp-server"],
         "enabled": true
       }
     }
   }
   ```

## References

- [MCP Specification](https://modelcontextprotocol.io/)
- [OpenCode Documentation](https://docs.opencode.ai/)
- [Pi Documentation](https://github.com/pi-bot/pi-cli)
- [Brave Search API](https://api.search.brave.com/)
- [Exa API](https://docs.exa.ai/)
