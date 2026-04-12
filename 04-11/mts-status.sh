#!/bin/bash
# MTS Status - Health check and diagnostics
# Provides comprehensive status of the MTS swarm node

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Source core library
source "$SCRIPT_DIR/lib/mts-core.sh"

# Status tracking
declare -A CHECKS
OVERALL_STATUS="HEALTHY"

# Helper to record check result
record_check() {
    local name="$1"
    local status="$2"
    local details="${3:-}"
    
    CHECKS["$name"]="$status"
    if [ "$status" = "FAIL" ]; then
        OVERALL_STATUS="DEGRADED"
    fi
    
    if [ -n "$details" ]; then
        echo -e "  $name: ${status} ($details)"
    else
        echo -e "  $name: ${status}"
    fi
}

# Check Tailscale
check_tailscale_status() {
    log_info "Checking Tailscale..."
    
    if ! command -v tailscale &> /dev/null; then
        record_check "tailscale_binary" "FAIL" "not installed"
        return 1
    fi
    record_check "tailscale_binary" "OK"
    
    if ! pgrep -x "tailscaled" > /dev/null; then
        record_check "tailscaled_daemon" "FAIL" "not running"
        return 1
    fi
    record_check "tailscaled_daemon" "OK"
    
    if [ ! -S "$TS_SOCKET" ]; then
        record_check "tailscale_socket" "FAIL" "not found"
        return 1
    fi
    record_check "tailscale_socket" "OK"
    
    local ts_ip
    ts_ip=$(get_tailscale_ip)
    if [ -z "$ts_ip" ]; then
        record_check "tailscale_ip" "FAIL" "no IP assigned"
        return 1
    fi
    record_check "tailscale_ip" "OK" "$ts_ip"
    
    local fqdn
    fqdn=$(get_tailscale_fqdn)
    record_check "tailscale_fqdn" "OK" "$fqdn"
    
    return 0
}

# Check inference server
check_inference_status() {
    log_info "Checking Inference Server..."
    
    local pid
    pid=$(pgrep -f "llama-server" | head -1 || echo "")
    if [ -z "$pid" ]; then
        record_check "inference_process" "FAIL" "not running"
        return 1
    fi
    record_check "inference_process" "OK" "PID: $pid"
    
    if ! check_inference_api; then
        record_check "inference_api" "FAIL" "not responding"
        return 1
    fi
    record_check "inference_api" "OK"
    
    # Get model info
    local model_info
    model_info=$(curl -s "http://127.0.0.1:$OLLAMA_PORT/v1/models" 2>/dev/null)
    local model_name
    model_name=$(echo "$model_info" | grep -o '"id":"[^"]*"' | head -1 | cut -d'"' -f4)
    local ctx_size
    ctx_size=$(echo "$model_info" | grep -o '"n_ctx_train":[0-9]*' | cut -d: -f2)
    
    if [ -n "$model_name" ]; then
        record_check "model_loaded" "OK" "$model_name"
    fi
    if [ -n "$ctx_size" ]; then
        record_check "context_size" "OK" "$ctx_size"
    fi
    
    return 0
}

# Check Tailscale serve
check_serve_status() {
    log_info "Checking Tailscale HTTPS Serve..."
    
    local serve_config
    serve_config=$(tailscale --socket="$TS_SOCKET" serve status 2>/dev/null)
    
    if ! echo "$serve_config" | grep -q "^https://"; then
        record_check "tailscale_serve" "FAIL" "not configured"
        return 1
    fi
    
    local serve_url
    serve_url=$(echo "$serve_config" | grep "^https://" | head -1)
    record_check "tailscale_serve" "OK" "$serve_url"
    
    return 0
}

# Check system resources
check_system_resources() {
    log_info "Checking System Resources..."
    
    # Check GPU
    if command -v nvidia-smi &> /dev/null; then
        local gpu_mem
        gpu_mem=$(nvidia-smi --query-gpu=memory.used,memory.total --format=csv,noheader 2>/dev/null | head -1)
        if [ -n "$gpu_mem" ]; then
            record_check "gpu_memory" "OK" "$gpu_mem"
        fi
        
        local gpu_util
        gpu_util=$(nvidia-smi --query-gpu=utilization.gpu --format=csv,noheader 2>/dev/null | head -1)
        if [ -n "$gpu_util" ]; then
            record_check "gpu_utilization" "OK" "$gpu_util"
        fi
    else
        record_check "gpu" "WARN" "nvidia-smi not available"
    fi
    
    # Check memory
    local mem_info
    mem_info=$(free -h 2>/dev/null | grep "^Mem:" | awk '{print $3 "/" $2 " (" $7 " free)"}')
    if [ -n "$mem_info" ]; then
        record_check "system_memory" "OK" "$mem_info"
    fi
    
    # Check disk
    local disk_info
    disk_info=$(df -h /mnt/data 2>/dev/null | tail -1 | awk '{print $4 " free of " $2}')
    if [ -n "$disk_info" ]; then
        record_check "disk_space" "OK" "$disk_info"
    fi
    
    return 0
}

# Print access information
print_access_info() {
    echo ""
    echo "════════════════════════════════════════════════════════════════"
    echo "                      ACCESS INFORMATION"
    echo "════════════════════════════════════════════════════════════════"
    
    local ts_ip
    ts_ip=$(get_tailscale_ip 2>/dev/null || echo "N/A")
    local fqdn
    fqdn=$(get_tailscale_fqdn 2>/dev/null || echo "N/A")
    
    echo ""
    echo -e "${BLUE}Local Access:${NC}"
    echo "  http://127.0.0.1:11434/v1"
    echo ""
    echo -e "${BLUE}Tailscale Access (Secure):${NC}"
    echo "  https://$fqdn/"
    echo "  (Accessible from any device in your tailnet)"
    echo ""
    echo -e "${BLUE}Test Commands:${NC}"
    echo "  # List models"
    echo "  curl https://$fqdn/v1/models"
    echo ""
    echo "  # Chat completion"
    echo "  curl -X POST https://$fqdn/v1/chat/completions \\"
    echo "    -H 'Content-Type: application/json' \\"
    echo "    -d '{\"model\":\"gemma-4-31B-it-Q4_K_M.gguf\",\"messages\":[{\"role\":\"user\",\"content\":\"Hello\"}]}'"
    echo ""
    echo "════════════════════════════════════════════════════════════════"
}

# Main status check
main() {
    local verbose="${1:-}"
    
    print_banner "STATUS CHECK"
    
    echo ""
    echo "════════════════════════════════════════════════════════════════"
    echo "                      SYSTEM CHECKS"
    echo "════════════════════════════════════════════════════════════════"
    echo ""
    
    check_tailscale_status
    echo ""
    check_inference_status
    echo ""
    check_serve_status
    echo ""
    check_system_resources
    
    echo ""
    echo "════════════════════════════════════════════════════════════════"
    echo "                      SUMMARY"
    echo "════════════════════════════════════════════════════════════════"
    
    if [ "$OVERALL_STATUS" = "HEALTHY" ]; then
        echo -e "${GREEN}  🟢 STATUS: HEALTHY${NC}"
    else
        echo -e "${YELLOW}  🟡 STATUS: DEGRADED${NC}"
    fi
    
    echo ""
    echo "  Checks Passed: $(printf '%s\n' "${CHECKS[@]}" | grep -c "OK" || echo 0)"
    echo "  Checks Failed: $(printf '%s\n' "${CHECKS[@]}" | grep -c "FAIL" || echo 0)"
    
    print_access_info
    
    # Return exit code based on status
    if [ "$OVERALL_STATUS" = "HEALTHY" ]; then
        return 0
    else
        return 1
    fi
}

# Handle arguments
case "${1:-status}" in
    status|check)
        main
        ;;
    --help|-h)
        echo "MTS Status - Health check and diagnostics"
        echo ""
        echo "Usage: $0 [command]"
        echo ""
        echo "Commands:"
        echo "  status, check    Run full status check (default)"
        echo "  --help, -h       Show this help"
        echo ""
        ;;
    *)
        main
        ;;
esac
