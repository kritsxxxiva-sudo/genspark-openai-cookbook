#!/bin/bash
set -euo pipefail

# Monitoring and alerting setup script
# Based on OpenAI Cookbook best practices

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_FILE="${SCRIPT_DIR}/monitoring.log"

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

info() {
    echo -e "${BLUE}[INFO]${NC} $1" | tee -a "$LOG_FILE"
}

# Create Grafana dashboards
create_grafana_dashboards() {
    info "Creating Grafana dashboards..."
    
    mkdir -p grafana/provisioning/dashboards
    mkdir -p grafana/provisioning/datasources
    
    # Prometheus datasource
    cat > grafana/provisioning/datasources/prometheus.yml << EOF
apiVersion: 1

datasources:
  - name: Prometheus
    type: prometheus
    access: proxy
    url: http://prometheus:9090
    isDefault: true
    editable: true
EOF

    # Main dashboard
    cat > grafana/provisioning/dashboards/main-dashboard.json << 'EOF'
{
  "dashboard": {
    "id": null,
    "title": "vLLM-FastAPI Production Dashboard",
    "tags": ["vllm", "fastapi", "production"],
    "timezone": "browser",
    "panels": [
      {
        "id": 1,
        "title": "Request Rate",
        "type": "graph",
        "targets": [
          {
            "expr": "rate(http_requests_total[5m])",
            "legendFormat": "{{method}} {{status}}"
          }
        ],
        "yAxes": [
          {
            "label": "Requests/sec",
            "min": 0
          }
        ],
        "gridPos": {
          "h": 8,
          "w": 12,
          "x": 0,
          "y": 0
        }
      },
      {
        "id": 2,
        "title": "Response Time",
        "type": "graph",
        "targets": [
          {
            "expr": "histogram_quantile(0.95, rate(request_duration_seconds_bucket[5m]))",
            "legendFormat": "95th percentile"
          },
          {
            "expr": "histogram_quantile(0.50, rate(request_duration_seconds_bucket[5m]))",
            "legendFormat": "50th percentile"
          }
        ],
        "yAxes": [
          {
            "label": "Seconds",
            "min": 0
          }
        ],
        "gridPos": {
          "h": 8,
          "w": 12,
          "x": 12,
          "y": 0
        }
      },
      {
        "id": 3,
        "title": "CPU Usage",
        "type": "graph",
        "targets": [
          {
            "expr": "rate(container_cpu_usage_seconds_total[5m]) * 100",
            "legendFormat": "{{name}}"
          }
        ],
        "yAxes": [
          {
            "label": "Percentage",
            "min": 0,
            "max": 100
          }
        ],
        "gridPos": {
          "h": 8,
          "w": 12,
          "x": 0,
          "y": 8
        }
      },
      {
        "id": 4,
        "title": "Memory Usage",
        "type": "graph",
        "targets": [
          {
            "expr": "container_memory_usage_bytes / 1024 / 1024",
            "legendFormat": "{{name}}"
          }
        ],
        "yAxes": [
          {
            "label": "MB",
            "min": 0
          }
        ],
        "gridPos": {
          "h": 8,
          "w": 12,
          "x": 12,
          "y": 8
        }
      },
      {
        "id": 5,
        "title": "GPU Utilization",
        "type": "graph",
        "targets": [
          {
            "expr": "nvidia_gpu_utilization_gpu",
            "legendFormat": "GPU {{gpu}}"
          }
        ],
        "yAxes": [
          {
            "label": "Percentage",
            "min": 0,
            "max": 100
          }
        ],
        "gridPos": {
          "h": 8,
          "w": 24,
          "x": 0,
          "y": 16
        }
      },
      {
        "id": 6,
        "title": "Token Generation Rate",
        "type": "graph",
        "targets": [
          {
            "expr": "rate(vllm:num_generation_tokens_total[5m])",
            "legendFormat": "Tokens/sec"
          }
        ],
        "yAxes": [
          {
            "label": "Tokens/sec",
            "min": 0
          }
        ],
        "gridPos": {
          "h": 8,
          "w": 12,
          "x": 0,
          "y": 24
        }
      },
      {
        "id": 7,
        "title": "Error Rate",
        "type": "graph",
        "targets": [
          {
            "expr": "rate(http_requests_total{status=~\"5..\"}[5m])",
            "legendFormat": "5xx errors"
          },
          {
            "expr": "rate(http_requests_total{status=~\"4..\"}[5m])",
            "legendFormat": "4xx errors"
          }
        ],
        "yAxes": [
          {
            "label": "Errors/sec",
            "min": 0
          }
        ],
        "gridPos": {
          "h": 8,
          "w": 12,
          "x": 12,
          "y": 24
        }
      }
    ],
    "time": {
      "from": "now-1h",
      "to": "now"
    },
    "refresh": "5s"
  }
}
EOF

    # Dashboard provider
    cat > grafana/provisioning/dashboards/dashboard.yml << EOF
apiVersion: 1

providers:
  - name: 'default'
    orgId: 1
    folder: ''
    type: file
    disableDeletion: false
    updateIntervalSeconds: 10
    allowUiUpdates: true
    options:
      path: /etc/grafana/provisioning/dashboards
EOF

    success "Grafana dashboards created"
}

# Setup log aggregation
setup_log_aggregation() {
    info "Setting up log aggregation..."
    
    # Create fluent-bit configuration
    cat > fluent-bit.conf << EOF
[SERVICE]
    Flush         1
    Log_Level     info
    Daemon        off
    Parsers_File  parsers.conf
    HTTP_Server   On
    HTTP_Listen   0.0.0.0
    HTTP_Port     2020

[INPUT]
    Name              tail
    Path              /var/log/containers/*.log
    Parser            docker
    Tag               kube.*
    Refresh_Interval  5
    Mem_Buf_Limit     50MB
    Skip_Long_Lines   On
    DB                /var/log/flb_kube.db

[INPUT]
    Name              tail
    Path              /app/logs/*.log
    Parser            json
    Tag               application.*
    Refresh_Interval 5
    Mem_Buf_Limit     50MB

[FILTER]
    Name                kubernetes
    Match               kube.*
    Kube_URL            https://kubernetes.default.svc:443
    Kube_CA_File        /var/run/secrets/kubernetes.io/serviceaccount/ca.crt
    Kube_Token_File     /var/run/secrets/kubernetes.io/serviceaccount/token
    Kube_Tag_Prefix     kube.var.log.containers.
    Merge_Log           On
    Merge_Log_Key       log_processed
    K8S-Logging.Parser  On
    K8S-Logging.Exclude Off

[FILTER]
    Name                grep
    Match               application.*
    Regex               level (ERROR|WARN|CRITICAL)

[OUTPUT]
    Name                es
    Match               *
    Host                elasticsearch
    Port                9200
    Index               vllm-fastapi-logs
    Type                _doc
    Logstash_Format     On
    Logstash_Prefix     vllm-fastapi
    Logstash_DateFormat %Y.%m.%d
    Include_Tag_Key     On
    Tag_Key             @log_name
    Retry_Limit         False
EOF

    # Create parsers configuration
    cat > parsers.conf << EOF
[PARSER]
    Name         docker
    Format       json
    Time_Key     time
    Time_Format  %Y-%m-%dT%H:%M:%S.%LZ
    Time_Keep    On

[PARSER]
    Name         json
    Format       json
    Time_Key     timestamp
    Time_Format  %Y-%m-%d %H:%M:%S
    Time_Keep    On

[PARSER]
    Name         logfmt
    Format       logfmt
EOF

    success "Log aggregation setup completed"
}

# Create health check script
create_health_check() {
    info "Creating health check script..."
    
    cat > health_check.sh << 'EOF'
#!/bin/bash
set -euo pipefail

# Health check for all services
VLLM_URL="http://localhost:8000/health"
FASTAPI_URL="http://localhost:8080/health"
PROMETHEUS_URL="http://localhost:9090/-/healthy"
GRAFANA_URL="http://localhost:3000/api/health"
REDIS_URL="localhost:6379"

# Colors
GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m'

check_service() {
    local name="$1"
    local url="$2"
    local timeout="${3:-5}"
    
    if curl -f -s --max-time "$timeout" "$url" > /dev/null; then
        echo -e "${GREEN}✓${NC} $name is healthy"
        return 0
    else
        echo -e "${RED}✗${NC} $name is unhealthy"
        return 1
    fi
}

check_redis() {
    if redis-cli -h localhost -p 6379 ping | grep -q "PONG"; then
        echo -e "${GREEN}✓${NC} Redis is healthy"
        return 0
    else
        echo -e "${RED}✗${NC} Redis is unhealthy"
        return 1
    fi
}

echo "Performing health checks..."
echo "=========================="

failed_checks=0

check_service "vLLM" "$VLLM_URL" || ((failed_checks++))
check_service "FastAPI" "$FASTAPI_URL" || ((failed_checks++))
check_service "Prometheus" "$PROMETHEUS_URL" || ((failed_checks++))
check_service "Grafana" "$GRAFANA_URL" 10 || ((failed_checks++))
check_redis || ((failed_checks++))

echo "=========================="

if [ $failed_checks -eq 0 ]; then
    echo -e "${GREEN}All services are healthy!${NC}"
    exit 0
else
    echo -e "${RED}$failed_checks service(s) are unhealthy${NC}"
    exit 1
fi
EOF

    chmod +x health_check.sh
    success "Health check script created"
}

# Setup monitoring stack
setup_monitoring_stack() {
    info "Setting up monitoring stack..."
    
    # Create monitoring compose file
    cat > docker-compose.monitoring.yml << EOF
version: '3.8'

services:
  # Node Exporter
  node-exporter:
    image: prom/node-exporter:latest
    ports:
      - "9100:9100"
    volumes:
      - /proc:/host/proc:ro
      - /sys:/host/sys:ro
      - /:/rootfs:ro
    command:
      - '--path.procfs=/host/proc'
      - '--path.sysfs=/host/sys'
      - '--collector.filesystem.mount-points-exclude=^/(sys|proc|dev|host|etc)($$|/)'
    networks:
      - monitoring
    restart: unless-stopped

  # NVIDIA GPU Exporter
  nvidia-gpu-exporter:
    image: nvidia/dcgm-exporter:latest
    ports:
      - "9835:9835"
    deploy:
      resources:
        reservations:
          devices:
            - driver: nvidia
              count: all
              capabilities: [gpu]
    networks:
      - monitoring
    restart: unless-stopped

  # cAdvisor
  cadvisor:
    image: gcr.io/cadvisor/cadvisor:latest
    ports:
      - "8081:8080"
    volumes:
      - /:/rootfs:ro
      - /var/run:/var/run:ro
      - /sys:/sys:ro
      - /var/lib/docker/:/var/lib/docker:ro
      - /dev/disk/:/dev/disk:ro
    privileged: true
    devices:
      - /dev/kmsg
    networks:
      - monitoring
    restart: unless-stopped

  # Fluent Bit
  fluent-bit:
    image: fluent/fluent-bit:latest
    ports:
      - "2020:2020"
    volumes:
      - ./fluent-bit.conf:/fluent-bit/etc/fluent-bit.conf:ro
      - ./parsers.conf:/fluent-bit/etc/parsers.conf:ro
      - /var/log:/var/log:ro
      - ./logs:/app/logs:ro
    networks:
      - monitoring
    restart: unless-stopped

networks:
  monitoring:
    driver: bridge
EOF

    success "Monitoring stack configuration created"
}

# Main function
main() {
    cd "$SCRIPT_DIR"
    
    # Parse arguments
    while [[ $# -gt 0 ]]; do
        case $1 in
            --setup)
                create_grafana_dashboards
                setup_log_aggregation
                create_health_check
                setup_monitoring_stack
                success "Monitoring setup completed"
                ;;
            --start)
                docker-compose -f docker-compose.monitoring.yml up -d
                success "Monitoring stack started"
                ;;
            --stop)
                docker-compose -f docker-compose.monitoring.yml down
                success "Monitoring stack stopped"
                ;;
            --status)
                ./health_check.sh
                ;;
            --dashboard)
                info "Access Grafana dashboard at: http://localhost:3000"
                info "Access Prometheus at: http://localhost:9090"
                ;;
            --help)
                echo "Usage: $0 [OPTIONS]"
                echo "Options:"
                echo "  --setup       Setup monitoring components"
                echo "  --start       Start monitoring stack"
                echo "  --stop        Stop monitoring stack"
                echo "  --status      Check service health"
                echo "  --dashboard   Show dashboard URLs"
                echo "  --help        Show this help message"
                exit 0
                ;;
            *)
                error "Unknown option: $1"
                ;;
        esac
        shift
    done
    
    # Default: setup and start
    create_grafana_dashboards
    setup_log_aggregation
    create_health_check
    setup_monitoring_stack
    success "Monitoring setup completed. Run with --start to begin monitoring."
}

# Make executable
chmod +x "$SCRIPT_DIR/monitoring.sh"

main "$@"