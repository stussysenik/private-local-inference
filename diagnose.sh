#!/bin/bash
set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

REMOTE_IP="100.68.73.37"
REMOTE_FQDN="instance-ub49m4fo-main.tail746f06.ts.net"

echo "════════════════════════════════════════════════════════════════"
echo "🔍 MTS CONNECTIVITY DIAGNOSTIC (Gated Checks)"
echo "════════════════════════════════════════════════════════════════"

# GATE 1: Tailscale installed and running?
echo -n "[1/5] Tailscale client status... "
if ! command -v tailscale &> /dev/null; then
    echo -e "${RED}FAIL${NC}"
    echo "→ Tailscale not installed. Install from https://tailscale.com/download"
    exit 1
fi

# Get status directly from tailscale status command
TAILSCALE_STATUS=$(tailscale status 2>&1)
if echo "$TAILSCALE_STATUS" | grep -q "Logged out"; then
    echo -e "${RED}FAIL${NC} (Logged out)"
    echo "→ Run: sudo tailscale up"
    exit 1
fi
if echo "$TAILSCALE_STATUS" | grep -q "Stopped"; then
    echo -e "${RED}FAIL${NC} (Stopped)"
    echo "→ Run: sudo tailscale up"
    exit 1
fi
# Check if we get a valid status output with our own IP
if ! echo "$TAILSCALE_STATUS" | grep -q "100.70.123.63"; then
    echo -e "${RED}FAIL${NC} (cannot determine state)"
    echo "→ Run: sudo tailscale up"
    exit 1
fi
echo -e "${GREEN}OK${NC} (Running)"

# GATE 2: Are we on the same tailnet?
echo -n "[2/5] Remote node visibility... "
if ! echo "$TAILSCALE_STATUS" | grep -q "$REMOTE_IP"; then
    echo -e "${RED}FAIL${NC}"
    echo "→ Remote IP $REMOTE_IP not in your tailnet."
    echo "→ Check: tailscale status on remote shows 'instance-ub49m4fo-main'?"
    echo "→ Both machines must be logged into the SAME Tailscale account."
    exit 1
fi
echo -e "${GREEN}OK${NC} (node visible)"

# GATE 3: Network reachability
echo -n "[3/5] Ping $REMOTE_IP... "
if ! ping -c 2 -W 3 "$REMOTE_IP" &> /dev/null; then
    echo -e "${RED}FAIL${NC}"
    echo "→ Cannot ping remote Tailscale IP. Tailscale tunnel is broken."
    echo "→ On remote: tailscale status, tailscale up --reset"
    exit 1
fi
echo -e "${GREEN}OK${NC}"

# GATE 4: HTTPS endpoint reachable via IP
echo -n "[4/5] HTTPS to $REMOTE_IP... "
# Use a simpler check - just see if we can connect and get any response
CURL_OUTPUT=$(curl -k -s -o /dev/null -w "%{http_code}|%{errormsg}" --connect-timeout 10 "https://$REMOTE_IP/v1/models" 2>&1 || true)
HTTP_CODE=$(echo "$CURL_OUTPUT" | cut -d'|' -f1)
CURL_ERROR=$(echo "$CURL_OUTPUT" | cut -d'|' -f2-)

if echo "$HTTP_CODE" | grep -qE "^200$"; then
    echo -e "${GREEN}OK${NC} (HTTP 200)"
elif echo "$HTTP_CODE" | grep -qE "^404$|^405$"; then
    echo -e "${GREEN}OK${NC} (HTTP $HTTP_CODE - endpoint reachable)"
elif echo "$CURL_ERROR" | grep -qi "ssl\|tls\|handshake"; then
    echo -e "${RED}FAIL${NC} (TLS/SSL error)"
    echo "→ Tailscale serve has a certificate issue on the remote."
    echo "→ On remote, run: tailscale serve reset"
    echo "→ Then: tailscale serve https / http://127.0.0.1:11434"
    echo "→ Then: tailscale serve status"
    exit 1
elif echo "$HTTP_CODE" | grep -qE "^000$|^$"; then
    echo -e "${RED}FAIL${NC} (Connection failed)"
    echo "→ Tailscale serve may not be running on the remote."
    echo "→ On remote, verify: tailscale serve status"
    echo "→ Should show: https://... -> http://127.0.0.1:11434"
    exit 1
else
    echo -e "${YELLOW}WARN${NC} (HTTP $HTTP_CODE)"
fi

# GATE 5: FQDN resolution and HTTPS
echo -n "[5/5] HTTPS to $REMOTE_FQDN... "
CURL_OUTPUT_FQDN=$(curl -k -s -o /dev/null -w "%{http_code}|%{errormsg}" --connect-timeout 10 "https://$REMOTE_FQDN/v1/models" 2>&1 || true)
HTTP_CODE_FQDN=$(echo "$CURL_OUTPUT_FQDN" | cut -d'|' -f1)
CURL_ERROR_FQDN=$(echo "$CURL_OUTPUT_FQDN" | cut -d'|' -f2-)

if echo "$HTTP_CODE_FQDN" | grep -qE "^200$|^404$|^405$"; then
    echo -e "${GREEN}OK${NC} (HTTP $HTTP_CODE_FQDN)"
    echo ""
    echo "✅ Full connectivity confirmed! Use:"
    echo "   https://$REMOTE_FQDN/v1"
else
    echo -e "${YELLOW}PARTIAL${NC}"
    echo "→ IP works but FQDN fails. This could be:"
    echo "  1. MagicDNS not enabled locally: tailscale set --accept-dns=true"
    echo "  2. Certificate issue on remote"
    echo ""
    echo "✅ Use this URL in your local_mts.sh or agents (IP-based):"
    echo "   https://$REMOTE_IP/v1"
fi

echo "════════════════════════════════════════════════════════════════"
