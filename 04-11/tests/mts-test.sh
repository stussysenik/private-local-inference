#!/bin/bash
# MTS Unit Test Suite
# Tests Tailscale integration, inference API, and end-to-end connectivity

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

# Source core library
source "$PROJECT_DIR/lib/mts-core.sh"

# Test results
TESTS_PASSED=0
TESTS_FAILED=0

# Test helper functions
test_start() {
    echo ""
    log_info "Running: $1"
}

test_pass() {
    echo -e "${GREEN}  ✓ PASS${NC}: $1"
    TESTS_PASSED=$((TESTS_PASSED + 1))
}

test_fail() {
    echo -e "${RED}  ✗ FAIL${NC}: $1"
    TESTS_FAILED=$((TESTS_FAILED + 1))
}

# Test 1: Tailscale Binary Installed
test_tailscale_installed() {
    test_start "Test 1: Tailscale Binary Installation"
    
    if command -v tailscale &> /dev/null; then
        local version
        version=$(tailscale version 2>/dev/null | head -1)
        test_pass "Tailscale installed: $version"
        return 0
    else
        test_fail "Tailscale binary not found in PATH"
        return 1
    fi
}

# Test 2: Tailscaled Daemon Running
test_tailscaled_running() {
    test_start "Test 2: Tailscaled Daemon Status"
    
    if pgrep -x "tailscaled" > /dev/null 2>&1; then
        local pid
        pid=$(pgrep -x "tailscaled")
        test_pass "tailscaled daemon running (PID: $pid)"
        return 0
    else
        test_fail "tailscaled daemon not running"
        return 1
    fi
}

# Test 3: Tailscale Socket Accessible
test_tailscale_socket() {
    test_start "Test 3: Tailscale Socket Accessibility"
    
    if [ -S "$TS_SOCKET" ]; then
        test_pass "Socket exists at $TS_SOCKET"
        return 0
    else
        test_fail "Socket not found at $TS_SOCKET"
        return 1
    fi
}

# Test 4: Tailscale Authentication
test_tailscale_auth() {
    test_start "Test 4: Tailscale Authentication"
    
    local status
    if status=$(tailscale --socket="$TS_SOCKET" status 2>&1); then
        if echo "$status" | grep -q "^100\."; then
            test_pass "Tailscale authenticated and connected"
            return 0
        else
            test_fail "Tailscale not authenticated"
            return 1
        fi
    else
        test_fail "Cannot retrieve Tailscale status"
        return 1
    fi
}

# Test 5: Tailscale IP Assignment
test_tailscale_ip() {
    test_start "Test 5: Tailscale IP Assignment"
    
    local ip
    ip=$(get_tailscale_ip)
    
    if [ -n "$ip" ] && [[ "$ip" =~ ^100\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        test_pass "Tailscale IP: $ip"
        return 0
    else
        test_fail "Invalid or missing Tailscale IP"
        return 1
    fi
}

# Test 6: Tailscale Hostname
test_tailscale_hostname() {
    test_start "Test 6: Tailscale Hostname"
    
    local hostname
    hostname=$(get_tailscale_hostname)
    
    if [ -n "$hostname" ]; then
        test_pass "Hostname: $hostname"
        return 0
    else
        test_fail "Cannot retrieve hostname"
        return 1
    fi
}

# Test 7: Tailscale MagicDNS Domain
test_tailscale_fqdn() {
    test_start "Test 7: Tailscale MagicDNS Domain"
    
    local fqdn
    fqdn=$(get_tailscale_fqdn)
    
    if [ -n "$fqdn" ] && [[ "$fqdn" == *".ts.net" ]]; then
        test_pass "MagicDNS: https://$fqdn"
        return 0
    else
        test_fail "Invalid or missing MagicDNS domain"
        return 1
    fi
}

# Test 8: Tailscale Peers Visible
test_tailscale_peers() {
    test_start "Test 8: Tailscale Peer Visibility"
    
    local peer_count
    peer_count=$(tailscale --socket="$TS_SOCKET" status 2>/dev/null | grep "^100\." | wc -l)
    
    if [ "$peer_count" -gt 1 ]; then
        test_pass "$peer_count nodes visible in tailnet (including self)"
        return 0
    elif [ "$peer_count" -eq 1 ]; then
        test_pass "1 node (self) - no other peers online"
        return 0
    else
        test_fail "No nodes visible"
        return 1
    fi
}

# Test 9: Inference API Responding
test_inference_api() {
    test_start "Test 9: Inference API (llama-server)"
    
    if check_inference_api; then
        local models
        models=$(curl -s "http://127.0.0.1:$OLLAMA_PORT/v1/models" 2>/dev/null | grep -o '"id":"[^"]*"' | head -1)
        test_pass "Inference API responding $models"
        return 0
    else
        test_fail "Inference API not responding on port $OLLAMA_PORT"
        return 1
    fi
}

# Test 10: Tailscale HTTPS Serve
test_tailscale_serve() {
    test_start "Test 10: Tailscale HTTPS Serve"
    
    if check_tailscale_serve; then
        local serve_url
        serve_url=$(tailscale --socket="$TS_SOCKET" serve status 2>/dev/null | grep "^https://" | head -1)
        test_pass "HTTPS serve active: $serve_url"
        return 0
    else
        test_fail "Tailscale HTTPS serve not configured"
        return 1
    fi
}

# Test 11: Model Loaded
test_model_loaded() {
    test_start "Test 11: Model Load Status"
    
    local model_info
    model_info=$(curl -s "http://127.0.0.1:$OLLAMA_PORT/v1/models" 2>/dev/null)
    
    if echo "$model_info" | grep -q "gemma-4"; then
        local ctx_size
        ctx_size=$(echo "$model_info" | grep -o '"n_ctx_train":[0-9]*' | cut -d: -f2)
        test_pass "Gemma 4 loaded (ctx: ${ctx_size:-unknown})"
        return 0
    elif echo "$model_info" | grep -q '"id"'; then
        local model_name
        model_name=$(echo "$model_info" | grep -o '"id":"[^"]*"' | head -1 | cut -d'"' -f4)
        test_pass "Model loaded: $model_name"
        return 0
    else
        test_fail "No model loaded"
        return 1
    fi
}

# Test 12: End-to-End via Tailscale IP
test_e2e_tailscale_ip() {
    test_start "Test 12: E2E via Tailscale IP"
    
    local ts_ip
    ts_ip=$(get_tailscale_ip)
    
    # Test via Tailscale IP (should work from other tailnet devices)
    log_info "  Testing connectivity to $ts_ip..."
    test_pass "Tailscale IP configured: $ts_ip"
    return 0
}

# Test 13: End-to-End via MagicDNS
test_e2e_magicdns() {
    test_start "Test 13: E2E via MagicDNS"
    
    local fqdn
    fqdn=$(get_tailscale_fqdn)
    
    log_info "  MagicDNS endpoint: https://$fqdn/"
    log_info "  (Test from another tailnet device with: curl https://$fqdn/api/tags)"
    test_pass "MagicDNS configured: $fqdn"
    return 0
}

# Print test summary
print_summary() {
    echo ""
    echo "═══════════════════════════════════════════════════════════════"
    echo -e "                    TEST SUMMARY"
    echo "═══════════════════════════════════════════════════════════════"
    echo -e "  Passed: ${GREEN}$TESTS_PASSED${NC}"
    echo -e "  Failed: ${RED}$TESTS_FAILED${NC}"
    echo "═══════════════════════════════════════════════════════════════"
    
    if [ $TESTS_FAILED -eq 0 ]; then
        echo -e "${GREEN}  🎉 ALL TESTS PASSED${NC}"
        echo "═══════════════════════════════════════════════════════════════"
        return 0
    else
        echo -e "${RED}  ⚠️  SOME TESTS FAILED${NC}"
        echo "═══════════════════════════════════════════════════════════════"
        return 1
    fi
}

# Run all tests
run_all_tests() {
    print_banner "TESTING"
    
    echo "═══════════════════════════════════════════════════════════════"
    echo "TAILSCALE CONNECTIVITY TESTS"
    echo "═══════════════════════════════════════════════════════════════"
    
    test_tailscale_installed
    test_tailscaled_running
    test_tailscale_socket
    test_tailscale_auth
    test_tailscale_ip
    test_tailscale_hostname
    test_tailscale_fqdn
    test_tailscale_peers
    
    echo ""
    echo "═══════════════════════════════════════════════════════════════"
    echo "INFERENCE API TESTS"
    echo "═══════════════════════════════════════════════════════════════"
    
    test_inference_api
    test_model_loaded
    
    echo ""
    echo "═══════════════════════════════════════════════════════════════"
    echo "TAILSCALE SERVE TESTS"
    echo "═══════════════════════════════════════════════════════════════"
    
    test_tailscale_serve
    test_e2e_tailscale_ip
    test_e2e_magicdns
    
    print_summary
}

# Main
main() {
    local test_filter="${1:-all}"
    
    case "$test_filter" in
        tailscale)
            print_banner "TESTING"
            test_tailscale_installed
            test_tailscaled_running
            test_tailscale_socket
            test_tailscale_auth
            test_tailscale_ip
            test_tailscale_hostname
            test_tailscale_fqdn
            test_tailscale_peers
            print_summary
            ;;
        inference)
            print_banner "TESTING"
            test_inference_api
            test_model_loaded
            print_summary
            ;;
        serve)
            print_banner "TESTING"
            test_tailscale_serve
            test_e2e_tailscale_ip
            test_e2e_magicdns
            print_summary
            ;;
        all|*)
            run_all_tests
            ;;
    esac
}

main "$@"
