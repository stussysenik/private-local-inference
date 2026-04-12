# 🔍 Agent Search Setup - Quick Reference

## One-Liner Setup
```bash
cd 04-11/scripts && ./setup_search_all.sh --brave-api-key YOUR_KEY
```

## Test Commands
```bash
# Test OpenCode
"What is the weather in Tokyo right now?"

# Test Pi
"Search for recent AI news"
```

## API Keys
- **Brave**: https://api.search.brave.com/app/keys (2000 free/mo)
- **Exa**: https://dashboard.exa.ai/ (100 free/mo)

## Config Files
- OpenCode: `~/.config/opencode/opencode.json`
- Pi: `~/.pi/agent/mcp.json`

## Troubleshooting
```bash
# Check Node.js
node --version  # Should be v18+

# Validate configs
jq empty ~/.config/opencode/opencode.json
jq empty ~/.pi/agent/mcp.json

# Restart agents completely after config changes
```
