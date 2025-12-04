#!/bin/bash
set -euo pipefail

# Horizontal scaling management script
# Based on OpenAI Cookbook patterns for production deployment

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_FILE="${SCRIPT_DIR}/scaling.log"

# Default configuration
MIN_INSTANCES=1
MAX_INSTANCES=5
TARGET_CPU_USAGE=70
TARGET_MEMORY_USAGE=80
SCALE_UP_THRESHOLD=80
SCALE_DOWN_THRESHOLD=30
COOLDOWN_PERIOD=300  # 5 minutes

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

error() {
    echo -e "${RED}[ERROR]${NC} $1" | tee -a "$LOG_FILE"
    exit 1
}

success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1" | tee -a "$LOG_FILE"
}

warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1" | tee -a "$LOG_FILE"
}

info() {
    echo -e "${BLUE}[INFO]${NC} $1" | tee -a "$LOG_FILE"
}

# Get current instance count
get_instance_count() {
    local service_name="$1"
    local count=$(docker-compose -f docker-compose.scaling.yml ps | grep -c "${service_name}" || echo "0")
    echo "$count"
}

# Get service metrics
get_service_metrics() {
    local service_name="$1"
    local container_id=$(docker-compose -f docker-compose.scaling.yml ps -q "$service_name" | head -n1)
    
    if [ -z "$container_id" ]; then
        echo "0 0"
        return
    fi
    
    # Get CPU usage
    local cpu_usage=$(docker stats --no-stream --format "table {{.CPUPerc}}" "$container_id" | tail -n1 | sed 's/%//')
    
    # Get memory usage
    local memory_usage=$(docker stats --no-stream --format "table {{.MemPerc}}" "$container_id" | tail -n1 | sed 's/%//')
    
    echo "${cpu_usage:-0} ${memory_usage:-0}"
}

# Get request metrics
get_request_metrics() {
    # Get request rate from Prometheus
    local request_rate=$(curl -s "http://localhost:9090/api/v1/query?query=rate(http_requests_total[1m])" | \
        python3 -c "
import json
import sys
try:
    data = json.load(sys.stdin)
    if data['status'] == 'success' and data['data']['result']:
        print(float(data['data']['result'][0]['value'][1]))
    else:
        print('0')
except:
    print('0')
" 2>/dev/null || echo "0")
    
    # Get response time from Prometheus
    local response_time=$(curl -s "http://localhost:9090/api/v1/query?query=http_request_duration_seconds" | \
        python3 -c "
import json
import sys
try:
    data = json.load(sys.stdin)
    if data['status'] == 'success' and data['data']['result']:
        print(float(data['data']['result'][0]['value'][1]))
    else:
        print('0')
" 2>/dev/null || echo "0")
    
    echo "${request_rate:-0} ${response_time:-0}"
}

# Scale up vLLM instances
scale_up_vllm() {
    local current_count=$(get_instance_count "vllm-primary")
    local new_count=$((current_count + 1))
    
    if [ "$new_count" -gt "$MAX_INSTANCES" ]; then
        warning "Maximum vLLM instances ($MAX_INSTANCES) reached"
        return 1
    fi
    
    info "Scaling up vLLM from $current_count to $new_count instances"
    
    # Create new vLLM instance
    local instance_name="vllm-scale-$new_count"
    
    # Start new instance
    docker-compose -f docker-compose.scaling.yml run -d --name "$instance_name" \
        -p "$((8000 + new_count)):8000" \
        vllm-primary
    
    # Wait for instance to be ready
    local retries=30
    while [ $retries -gt 0 ]; do
        if curl -f -s "http://localhost:$((8000 + new_count))/health" > /dev/null; then
            success "New vLLM instance is ready"
            break
        fi
        sleep 10
        retries=$((retries - 1))
    done
    
    if [ $retries -eq 0 ]; then
        error "New vLLM instance failed to start"
        return 1
    fi
    
    # Update nginx configuration
    update_nginx_config
    
    success "Scaled up vLLM to $new_count instances"
    return 0
}

# Scale down vLLM instances
scale_down_vllm() {
    local current_count=$(get_instance_count "vllm-primary")
    local new_count=$((current_count - 1))
    
    if [ "$new_count" -lt "$MIN_INSTANCES" ]; then
        warning "Minimum vLLM instances ($MIN_INSTANCES) reached"
        return 1
    fi
    
    info "Scaling down vLLM from $current_count to $new_count instances"
    
    # Remove last instance
    local instance_name="vllm-scale-$current_count"
    
    # Stop and remove instance
    docker-compose -f docker-compose.scaling.yml stop "$instance_name" || true
    docker-compose -f docker-compose.scaling.yml rm -f "$instance_name" || true
    
    # Update nginx configuration
    update_nginx_config
    
    success "Scaled down vLLM to $new_count instances"
    return 0
}

# Update nginx configuration for load balancing
update_nginx_config() {
    info "Updating nginx load balancer configuration"
    
    local vllm_servers=""
    local fastapi_servers=""
    
    # Generate upstream servers
    for i in $(seq 1 $(get_instance_count "vllm-primary")); do
        vllm_servers="${vllm_servers}        server localhost:$((8000 + i));\n"
    done
    
    for i in $(seq 1 $(get_instance_count "fastapi-primary")); do
        fastapi_servers="${fastapi_servers}        server localhost:$((8080 + i));\n"
    done
    
    # Create new nginx configuration
    cat > "$SCRIPT_DIR/nginx-scaling.conf" << EOF
upstream vllm_backend {
    least_conn;
    keepalive 32;
${vllm_servers}}

upstream fastapi_backend {
    least_conn;
    keepalive 32;
${fastapi_servers}}

server {
    listen 80;
    server_name _;
    
    # Rate limiting
    limit_req_zone \$binary_remote_addr zone=api:10m rate=10r/s;
    limit_req zone=api burst=20 nodelay;
    
    # Request timeout
    proxy_read_timeout 300s;
    proxy_connect_timeout 75s;
    
    # Large client max body size for file uploads
    client_max_body_size 50M;
    
    location /v1/ {
        proxy_pass http://vllm_backend;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        
        # WebSocket support
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
    }
    
    location / {
        proxy_pass http://fastapi_backend;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
    }
    
    location /health {
        access_log off;
        return 200 "healthy\n";
        add_header Content-Type text/plain;
    }
}
EOF
    
    # Reload nginx configuration
    if docker-compose -f docker-compose.scaling.yml ps | grep -q "nginx"; then
        docker-compose -f docker-compose.scaling.yml exec -T nginx nginx -s reload
        success "Nginx configuration reloaded"
    fi
}

# Auto-scaling based on metrics
auto_scale() {
    info "Starting auto-scaling monitoring..."
    
    local last_scale_time=0
    
    while true; do
        local current_time=$(date +%s)
        local time_since_last_scale=$((current_time - last_scale_time))
        
        # Check if cooldown period has passed
        if [ $time_since_last_scale -lt $COOLDOWN_PERIOD ]; then
            sleep 60
            continue
        fi
        
        # Get current metrics
        local cpu_usage memory_usage
        read cpu_usage memory_usage <<< "$(get_service_metrics "vllm-primary")"
        
        local request_rate response_time
        read request_rate response_time <<< "$(get_request_metrics)"
        
        info "Current metrics - CPU: ${cpu_usage}%, Memory: ${memory_usage}%, Requests: ${request_rate}/s"
        
        # Scale up conditions
        local should_scale_up=false
        
        if (( $(echo "$cpu_usage > $SCALE_UP_THRESHOLD" | bc -l) )); then
            should_scale_up=true
            reason="High CPU usage: ${cpu_usage}%"
        elif (( $(echo "$memory_usage > $SCALE_UP_THRESHOLD" | bc -l) )); then
            should_scale_up=true
            reason="High memory usage: ${memory_usage}%"
        elif (( $(echo "$request_rate > 100" | bc -l) )); then
            should_scale_up=true
            reason="High request rate: ${request_rate}/s"
        fi
        
        # Scale down conditions
        local should_scale_down=false
        
        if (( $(echo "$cpu_usage < $SCALE_DOWN_THRESHOLD" | bc -l) )) && \
           (( $(echo "$memory_usage < $SCALE_DOWN_THRESHOLD" | bc -l) )) && \
           (( $(echo "$request_rate < 10" | bc -l) )); then
            should_scale_down=true
            reason="Low resource usage"
        fi
        
        # Perform scaling
        if [ "$should_scale_up" = true ]; then
            if scale_up_vllm; then
                last_scale_time=$current_time
                log "Scaled up: $reason"
            fi
        elif [ "$should_scale_down" = true ]; then
            if scale_down_vllm; then
                last_scale_time=$current_time
                log "Scaled down: $reason"
            fi
        fi
        
        sleep 60
    done
}

# Manual scaling commands
scale() {
    local action="$1"
    local service_type="${2:-vllm}"
    
    case "$action" in
        up)
            if [ "$service_type" = "vllm" ]; then
                scale_up_vllm
            else
                error "Scaling for $service_type not implemented"
            fi
            ;;
        down)
            if [ "$service_type" = "vllm" ]; then
                scale_down_vllm
            else
                error "Scaling for $service_type not implemented"
            fi
            ;;
        status)
            local vllm_count=$(get_instance_count "vllm-primary")
            info "Current instances - vLLM: $vllm_count"
            ;;
        *)
            error "Unknown action: $action"
            ;;
    esac
}

# Main function
main() {
    cd "$SCRIPT_DIR"
    
    # Parse arguments
    while [[ $# -gt 0 ]]; do
        case $1 in
            --auto-scale)
                auto_scale
                exit 0
                ;;
            --scale)
                shift
                scale "$@"
                exit 0
                ;;
            --set-limits)
                shift
                MIN_INSTANCES="${1:-1}"
                MAX_INSTANCES="${2:-5}"
                info "Set scaling limits - Min: $MIN_INSTANCES, Max: $MAX_INSTANCES"
                exit 0
                ;;
            --help)
                echo "Usage: $0 [OPTIONS]"
                echo "Options:"
                echo "  --auto-scale              Start auto-scaling monitor"
                echo "  --scale up|down [service] Scale instances up/down"
                echo "  --set-limits min max      Set scaling limits"
                echo "  --help                    Show this help message"
                exit 0
                ;;
            *)
                error "Unknown option: $1"
                ;;
        esac
    done
    
    # Default: show status
    scale status
}

# Make executable
chmod +x "$SCRIPT_DIR/scale.sh"

main "$@"