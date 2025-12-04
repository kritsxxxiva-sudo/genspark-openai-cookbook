#!/bin/bash
set -euo pipefail

# Auto-deployment script with CI/CD integration
# Monitors for changes and automatically redeploys

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_FILE="${SCRIPT_DIR}/auto_deploy.log"
WATCH_FILE="${SCRIPT_DIR}/.watch_files"
PID_FILE="${SCRIPT_DIR}/auto_deploy.pid"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

error() {
    echo -e "${RED}[ERROR]${NC} $1" | tee -a "$LOG_FILE"
}

success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1" | tee -a "$LOG_FILE"
}

# Create watch file list
create_watch_list() {
    cat > "$WATCH_FILE" << EOF
app.py
app_enhanced.py
test_enhanced.py
docker-compose.yml
docker-compose.production.yml
requirements.txt
Dockerfile
Dockerfile.vllm
nginx.conf
prometheus.yml
EOF
}

# Get file checksums
get_checksums() {
    local checksums=""
    while IFS= read -r file; do
        if [ -f "$SCRIPT_DIR/$file" ]; then
            checksums="${checksums}$(md5sum "$SCRIPT_DIR/$file" | cut -d' ' -f1)"
        fi
    done < "$WATCH_FILE"
    echo "$checksums"
}

# Auto-deploy function
auto_deploy() {
    log "Starting auto-deployment monitor..."
    
    cd "$SCRIPT_DIR"
    create_watch_list
    
    local last_checksums=""
    local consecutive_failures=0
    local max_failures=3
    
    while true; do
        current_checksums=$(get_checksums)
        
        if [ "$current_checksums" != "$last_checksums" ]; then
            log "Changes detected, starting deployment..."
            
            # Stop existing services gracefully
            if [ -f "docker-compose.production.yml" ]; then
                docker-compose -f docker-compose.production.yml down --remove-orphans || true
            else
                docker-compose down --remove-orphans || true
            fi
            
            # Run deployment
            if ./deploy.sh --skip-backup; then
                success "Auto-deployment completed successfully"
                consecutive_failures=0
                last_checksums="$current_checksums"
            else
                error "Auto-deployment failed"
                consecutive_failures=$((consecutive_failures + 1))
                
                if [ $consecutive_failures -ge $max_failures ]; then
                    error "Maximum consecutive failures reached, stopping auto-deployment"
                    break
                fi
                
                # Wait before retry
                sleep 60
            fi
        fi
        
        # Sleep for 30 seconds before next check
        sleep 30
    done
}

# Health monitoring
health_monitor() {
    log "Starting health monitoring..."
    
    while true; do
        # Check if services are healthy
        local all_healthy=true
        
        # Check vLLM
        if ! curl -f -s "http://localhost:8000/health" > /dev/null; then
            error "vLLM service is unhealthy"
            all_healthy=false
        fi
        
        # Check FastAPI
        if ! curl -f -s "http://localhost:8080/health" > /dev/null; then
            error "FastAPI service is unhealthy"
            all_healthy=false
        fi
        
        # Restart services if unhealthy
        if [ "$all_healthy" = false ]; then
            log "Services are unhealthy, restarting..."
            if [ -f "docker-compose.production.yml" ]; then
                docker-compose -f docker-compose.production.yml restart
            else
                docker-compose restart
            fi
            sleep 60  # Wait for services to restart
        fi
        
        # Sleep for 5 minutes before next health check
        sleep 300
    done
}

# Cleanup function
cleanup() {
    log "Cleaning up auto-deployment..."
    
    # Remove PID file
    if [ -f "$PID_FILE" ]; then
        rm -f "$PID_FILE"
    fi
    
    # Stop services
    if [ -f "docker-compose.production.yml" ]; then
        docker-compose -f docker-compose.production.yml down --remove-orphans || true
    else
        docker-compose down --remove-orphans || true
    fi
    
    exit 0
}

# Signal handlers
trap cleanup EXIT INT TERM

# Main function
main() {
    cd "$SCRIPT_DIR"
    
    # Parse arguments
    while [[ $# -gt 0 ]]; do
        case $1 in
            --health-only)
                health_monitor
                exit 0
                ;;
            --stop)
                if [ -f "$PID_FILE" ]; then
                    local pid=$(cat "$PID_FILE")
                    if kill -0 "$pid" 2>/dev/null; then
                        kill "$pid"
                        success "Auto-deployment stopped"
                    else
                        warning "Auto-deployment process not running"
                    fi
                    rm -f "$PID_FILE"
                else
                    warning "PID file not found"
                fi
                exit 0
                ;;
            --status)
                if [ -f "$PID_FILE" ]; then
                    local pid=$(cat "$PID_FILE")
                    if kill -0 "$pid" 2>/dev/null; then
                        success "Auto-deployment is running (PID: $pid)"
                    else
                        warning "Auto-deployment process not running, but PID file exists"
                    fi
                else
                    warning "Auto-deployment is not running"
                fi
                exit 0
                ;;
            --help)
                echo "Usage: $0 [OPTIONS]"
                echo "Options:"
                echo "  --health-only    Run health monitoring only"
                echo "  --stop           Stop auto-deployment"
                echo "  --status         Check auto-deployment status"
                echo "  --help           Show this help message"
                exit 0
                ;;
            *)
                error "Unknown option: $1"
                ;;
        esac
    done
    
    # Check if already running
    if [ -f "$PID_FILE" ]; then
        local pid=$(cat "$PID_FILE")
        if kill -0 "$pid" 2>/dev/null; then
            error "Auto-deployment is already running (PID: $pid)"
        else
            warning "Removing stale PID file"
            rm -f "$PID_FILE"
        fi
    fi
    
    # Write PID file
    echo $$ > "$PID_FILE"
    
    # Start both monitors in background
    log "Starting auto-deployment and health monitoring..."
    
    # Start health monitor in background
    health_monitor &
    local health_pid=$!
    
    # Start auto-deploy monitor
    auto_deploy
}

# Make executable
chmod +x "$SCRIPT_DIR/auto_deploy.sh"

main "$@"