#!/bin/bash
set -euo pipefail

# Enhanced vLLM + FastAPI Deployment Script
# Based on OpenAI Cookbook best practices

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_NAME="vllm-fastapi-service"
BACKUP_DIR="${SCRIPT_DIR}/backups"
LOG_FILE="${SCRIPT_DIR}/deploy.log"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Logging function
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

# Check prerequisites
check_prerequisites() {
    log "Checking prerequisites..."
    
    # Check if Docker is installed
    if ! command -v docker &> /dev/null; then
        error "Docker is not installed. Please install Docker first."
    fi
    
    # Check if Docker Compose is installed
    if ! command -v docker-compose &> /dev/null; then
        error "Docker Compose is not installed. Please install Docker Compose first."
    fi
    
    # Check if NVIDIA Docker runtime is available
    if ! docker info | grep -q "nvidia"; then
        warning "NVIDIA Docker runtime not found. GPU acceleration may not work."
    fi
    
    # Check available disk space (minimum 20GB)
    available_space=$(df "$SCRIPT_DIR" | awk 'NR==2 {print $4}')
    if [ "$available_space" -lt 20971520 ]; then  # 20GB in KB
        warning "Low disk space. Available: $(($available_space/1024/1024))GB, Required: 20GB"
    fi
    
    success "Prerequisites check completed"
}

# Create backup
create_backup() {
    log "Creating backup..."
    mkdir -p "$BACKUP_DIR"
    
    backup_name="backup_$(date +%Y%m%d_%H%M%S)"
    backup_path="$BACKUP_DIR/$backup_name"
    
    mkdir -p "$backup_path"
    
    # Backup configuration files
    cp -r "$SCRIPT_DIR"/*.yml "$backup_path/" 2>/dev/null || true
    cp -r "$SCRIPT_DIR"/*.yaml "$backup_path/" 2>/dev/null || true
    cp -r "$SCRIPT_DIR"/*.conf "$backup_path/" 2>/dev/null || true
    cp -r "$SCRIPT_DIR"/*.py "$backup_path/" 2>/dev/null || true
    
    echo "$backup_name" > "$BACKUP_DIR/latest_backup.txt"
    
    success "Backup created: $backup_name"
}

# Build and start services
deploy_services() {
    log "Building and starting services..."
    
    # Create necessary directories
    mkdir -p logs prometheus data
    
    # Set appropriate permissions
    chmod 755 logs prometheus data
    
    # Build and start services using production compose file
    if [ -f "docker-compose.production.yml" ]; then
        docker-compose -f docker-compose.production.yml build --no-cache
        docker-compose -f docker-compose.production.yml up -d
    else
        docker-compose build --no-cache
        docker-compose up -d
    fi
    
    success "Services deployed successfully"
}

# Health check
health_check() {
    log "Performing health checks..."
    
    # Wait for services to start
    sleep 30
    
    # Check vLLM service
    if curl -f -s "http://localhost:8000/health" > /dev/null; then
        success "vLLM service is healthy"
    else
        error "vLLM service health check failed"
    fi
    
    # Check FastAPI service
    if curl -f -s "http://localhost:8080/health" > /dev/null; then
        success "FastAPI service is healthy"
    else
        error "FastAPI service health check failed"
    fi
    
    # Check Prometheus
    if curl -f -s "http://localhost:9090/-/healthy" > /dev/null; then
        success "Prometheus is healthy"
    else
        warning "Prometheus health check failed"
    fi
    
    # Check Grafana
    if curl -f -s "http://localhost:3000/api/health" > /dev/null; then
        success "Grafana is healthy"
    else
        warning "Grafana health check failed"
    fi
}

# Run tests
run_tests() {
    log "Running comprehensive tests..."
    
    if [ -f "test_enhanced.py" ]; then
        python3 test_enhanced.py --verbose
        success "Tests completed successfully"
    else
        warning "Test file not found, skipping tests"
    fi
}

# Display service information
show_service_info() {
    log "Service Information:"
    echo "========================================"
    echo "vLLM API:           http://localhost:8000/v1"
    echo "FastAPI Service:    http://localhost:8080"
    echo "Prometheus:         http://localhost:9090"
    echo "Grafana:            http://localhost:3000 (admin/admin)"
    echo "========================================"
    echo ""
    echo "API Endpoints:"
    echo "- Chat Completions: POST /v1/chat/completions"
    echo "- Embeddings:        POST /v1/embeddings"
    echo "- Vision:           POST /v1/vision"
    echo "- Function Calling: POST /v1/function_calling"
    echo "- Models:           GET  /v1/models"
    echo ""
    echo "Logs:"
    echo "- Application:      logs/app.log"
    echo "- vLLM:              logs/vllm.log"
    echo "- FastAPI:           logs/fastapi.log"
    echo "- Deployment:        deploy.log"
}

# Cleanup function
cleanup() {
    log "Cleaning up..."
    docker-compose down --remove-orphans
    docker system prune -f
    success "Cleanup completed"
}

# Main deployment function
main() {
    log "Starting deployment of $PROJECT_NAME..."
    
    cd "$SCRIPT_DIR"
    
    # Parse command line arguments
    while [[ $# -gt 0 ]]; do
        case $1 in
            --skip-tests)
                SKIP_TESTS=true
                shift
                ;;
            --skip-backup)
                SKIP_BACKUP=true
                shift
                ;;
            --cleanup)
                cleanup
                exit 0
                ;;
            --help)
                echo "Usage: $0 [OPTIONS]"
                echo "Options:"
                echo "  --skip-tests      Skip running tests"
                echo "  --skip-backup    Skip creating backup"
                echo "  --cleanup        Clean up all services and containers"
                echo "  --help           Show this help message"
                exit 0
                ;;
            *)
                error "Unknown option: $1"
                ;;
        esac
    done
    
    # Execute deployment steps
    check_prerequisites
    
    if [ "$SKIP_BACKUP" != true ]; then
        create_backup
    fi
    
    deploy_services
    health_check
    
    if [ "$SKIP_TESTS" != true ]; then
        run_tests
    fi
    
    show_service_info
    
    success "Deployment completed successfully!"
}

# Make script executable
chmod +x "$SCRIPT_DIR/deploy.sh"

# Run main function
main "$@"