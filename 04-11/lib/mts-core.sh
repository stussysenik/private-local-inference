#!/bin/bash
# MTS Core Library - Mandatory Tailscale Integration
# This library provides core functions for MTS with Tailscale as a hard requirement

set -euo pipefail

# Auto-detect Tailscale socket path
# Priority: 1) TS_SOCKET env var, 2) /var/run/tailscale/tailscaled.sock (standard), 3) /tmp/tailscaled.sock (custom)
_detect_ts_socket() {
    if [ -n "${TS_SOCKET:-}" ] && [ -S "$TS_SOCKET" ]; then
        echo "$TS_SOCKET"
        return
    fi
    
    local standard_socket="/var/run/tailscale/tailscaled.sock"
    local custom_socket="/tmp/tailscaled.sock"
    
    # Check which socket is actually listening by testing connection
    if [ -S "$standard_socket" ] && timeout 1 tailscale --socket="$standard_socket" status >/dev/null 2>&1; then
        echo "$standard_socket"
    elif [ -S "$custom_socket" ] && timeout 1 tailscale --socket="$custom_socket" status >/dev/null 2>&1; then
        echo "$custom_socket"
    elif [ -S "$standard_socket" ]; then
        # Fallback: standard socket exists but not responding
        echo "$standard_socket"
    elif [ -S "$custom_socket" ]; then
        # Fallback: custom socket exists but not responding
        echo "$custom_socket"
    else
        # Default to standard path (will fail gracefully later)
        echo "$standard_socket"
    fi
}

TS_SOCKET="${TS_SOCKET:-$(_detect_ts_socket)}"
export TS_SOCKET
TS_REQUIRED="${TS_REQUIRED:-true}"
OLLAMA_PORT="${OLLAMA_PORT:-11434}"
MTS_VERSION="2.0.0"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Logging functions
log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_success() { echo -e "${GREEN}[SUCCESS]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

# Check if Tailscale is installed
check_tailscale_installed() {
    if ! command -v tailscale &> /dev/null; then
        log_error "Tailscale is NOT installed"
        log_info "Install from: https://tailscale.com/download"
        return 1
    fi
    return 0
}

# Check if tailscaled daemon is running
check_tailscaled_running() {
    if ! pgrep -x "tailscaled" > /dev/null 2>&1; then
        log_error "tailscaled daemon is NOT running"
        log_info "Start with: sudo tailscaled --tun=userspace-networking --socket=/var/run/tailscale/tailscaled.sock"
        log_info "   or:      sudo tailscaled --tun=userspace-networking --socket=/tmp/tailscaled.sock"
        return 1
    fi
    
    # Re-detect socket in case it changed
    TS_SOCKET="$(_detect_ts_socket)"
    export TS_SOCKET
    
    # Verify socket exists
    if [ ! -S "$TS_SOCKET" ]; then
        log_error "Tailscale socket not found at $TS_SOCKET"
        log_info "Detected sockets:"
        ls -la /var/run/tailscale/tailscaled.sock 2>/dev/null || true
        ls -la /tmp/tailscaled.sock 2>/dev/null || true
        log_info "Set TS_SOCKET env var to override: export TS_SOCKET=/path/to/tailscaled.sock"
        return 1
    fi
    
    return 0
}

# Check if Tailscale is authenticated
check_tailscale_auth() {
    local status
    status=$(tailscale --socket="$TS_SOCKET" status 2>&1) || {
        log_error "Tailscale status check failed: $status"
        return 1
    }
    
    # Check if we're logged in (should see our own node)
    if echo "$status" | grep -q "^100\."; then
        return 0
    fi
    
    log_error "Tailscale is not authenticated"
    log_info "Run: sudo tailscale up"
    return 1
}

# Get Tailscale IP
get_tailscale_ip() {
    tailscale --socket="$TS_SOCKET" ip -4 2>/dev/null
}

# Get Tailscale hostname
get_tailscale_hostname() {
    # Get self status and extract hostname - avoid SIGPIPE issues
    local status_line
    status_line=$(tailscale --socket="$TS_SOCKET" status --self 2>/dev/null)
    # Extract second field (hostname) from first line
    echo "$status_line" | awk 'NR==1 {print $2}'
}

# Get Tailscale MagicDNS domain
get_tailscale_fqdn() {
    # Extract from serve status which shows full URL
    local serve_status
    serve_status=$(tailscale --socket="$TS_SOCKET" serve status 2>/dev/null | head -1)
    # Extract hostname from "https://hostname.tailX.ts.net (tailnet only)"
    local fqdn
    fqdn=$(echo "$serve_status" | sed -n 's|https://\([^ ]*\).*|\1|p')
    if [ -n "$fqdn" ]; then
        echo "$fqdn"
    else
        # Fallback: try to construct from hostname
        local hostname
        hostname=$(get_tailscale_hostname)
        echo "$hostname"
    fi
}

# Check if Tailscale HTTPS serve is active
check_tailscale_serve() {
    local serve_status
    serve_status=$(tailscale --socket="$TS_SOCKET" serve status 2>&1) || {
        log_error "Failed to get Tailscale serve status"
        return 1
    }
    
    if echo "$serve_status" | grep -q "^https://"; then
        return 0
    fi
    
    return 1
}

# Setup Tailscale HTTPS serve
setup_tailscale_serve() {
    local target_port="${1:-$OLLAMA_PORT}"
    local fqdn
    fqdn=$(get_tailscale_fqdn)
    
    log_info "Setting up Tailscale HTTPS serve..."
    
    # Reset first
    tailscale --socket="$TS_SOCKET" serve --reset > /dev/null 2>&1 || true
    sleep 1
    
    # Setup HTTPS serve
    if tailscale --socket="$TS_SOCKET" serve --bg "http://127.0.0.1:$target_port" 2>&1; then
        log_success "Tailscale HTTPS serve configured"
        log_info "URL: https://$fqdn/"
        return 0
    else
        log_error "Failed to configure Tailscale serve"
        return 1
    fi
}

# Full Tailscale validation (hard requirement)
validate_tailscale() {
    log_info "Validating Tailscale (REQUIRED)..."
    
    local failed=0
    
    if ! check_tailscale_installed; then
        failed=1
    fi
    
    if ! check_tailscaled_running; then
        failed=1
    fi
    
    if ! check_tailscale_auth; then
        failed=1
    fi
    
    if [ $failed -eq 1 ]; then
        log_error "═══════════════════════════════════════════════════════════════"
        log_error "Tailscale validation FAILED"
        log_error "Tailscale is MANDATORY for MTS operation"
        log_error "═══════════════════════════════════════════════════════════════"
        return 1
    fi
    
    local ip hostname fqdn
    ip=$(get_tailscale_ip)
    hostname=$(get_tailscale_hostname)
    fqdn=$(get_tailscale_fqdn)
    
    log_success "Tailscale validated"
    log_info "  IP:       $ip"
    log_info "  Hostname: $hostname"
    log_info "  FQDN:     $fqdn"
    
    return 0
}

# Check Ollama/lamma-server is responding
check_inference_api() {
    local port="${1:-$OLLAMA_PORT}"
    local url="http://127.0.0.1:$port/v1/models"
    
    if curl -s --max-time 5 "$url" > /dev/null 2>&1; then
        return 0
    fi
    return 1
}

# Wait for inference API with timeout
wait_for_inference() {
    local port="${1:-$OLLAMA_PORT}"
    local timeout="${2:-60}"
    local waited=0
    
    log_info "Waiting for inference API (port $port)..."
    
    while [ $waited -lt $timeout ]; do
        if check_inference_api "$port"; then
            log_success "Inference API is ready"
            return 0
        fi
        sleep 1
        ((waited++))
        if [ $((waited % 10)) -eq 0 ]; then
            log_info "  ... waited ${waited}s"
        fi
    done
    
    log_error "Inference API did not respond within ${timeout}s"
    return 1
}

# Print MTS banner
print_banner() {
    local status="${1:-UNKNOWN}"
    local color="${YELLOW}"
    
    if [ "$status" = "ONLINE" ]; then
        color="${GREEN}"
    elif [ "$status" = "ERROR" ]; then
        color="${RED}"
    fi
    
    echo ""
    echo -e "${color}╔════════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${color}║              MTS SWARM INFERENCE NODE v$MTS_VERSION                 ║${NC}"
    echo -e "${color}║                        [$status]                              ║${NC}"
    echo -e "${color}╚════════════════════════════════════════════════════════════════╝${NC}"
    echo ""
}

# Export functions for use in other scripts
export -f log_info log_success log_warn log_error
export -f check_tailscale_installed check_tailscaled_running check_tailscale_auth
export -f get_tailscale_ip get_tailscale_hostname get_tailscale_fqdn
export -f check_tailscale_serve setup_tailscale_serve validate_tailscale
export -f check_inference_api wait_for_inference print_banner
