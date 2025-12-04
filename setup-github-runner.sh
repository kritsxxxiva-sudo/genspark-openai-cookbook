#!/bin/bash
set -euo pipefail

# GitHub Actions runner setup script
# Prepares the environment for CI/CD pipeline

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_FILE="${SCRIPT_DIR}/runner-setup.log"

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

# Setup Python environment
setup_python() {
    info "Setting up Python environment..."
    
    # Install pyenv for multiple Python versions
    curl https://pyenv.run | bash
    
    # Add pyenv to PATH
    export PYENV_ROOT="$HOME/.pyenv"
    export PATH="$PYENV_ROOT/bin:$PATH"
    eval "$(pyenv init -)"
    
    # Install Python versions
    for version in 3.8.18 3.9.18 3.10.13 3.11.6; do
        pyenv install -v "$version" || warning "Failed to install Python $version"
    done
    
    # Set global Python version
    pyenv global 3.10.13
    
    success "Python environment setup completed"
}

# Setup Docker
setup_docker() {
    info "Setting up Docker..."
    
    # Install Docker if not present
    if ! command -v docker &> /dev/null; then
        curl -fsSL https://get.docker.com -o get-docker.sh
        sudo sh get-docker.sh
        sudo usermod -aG docker "$USER"
    fi
    
    # Install Docker Compose
    sudo curl -L "https://github.com/docker/compose/releases/latest/download/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
    sudo chmod +x /usr/local/bin/docker-compose
    
    # Install Docker Buildx
    docker buildx version || docker buildx create --use
    
    success "Docker setup completed"
}

# Setup NVIDIA Docker
setup_nvidia_docker() {
    info "Setting up NVIDIA Docker..."
    
    # Install NVIDIA Container Toolkit
    distribution=$(. /etc/os-release;echo "$ID$VERSION_ID")
    curl -s -L https://nvidia.github.io/nvidia-docker/gpgkey | sudo apt-key add -
    curl -s -L https://nvidia.github.io/nvidia-docker/$distribution/nvidia-docker.list | sudo tee /etc/apt/sources.list.d/nvidia-docker.list
    
    sudo apt-get update
    sudo apt-get install -y nvidia-container-toolkit
    sudo systemctl restart docker
    
    success "NVIDIA Docker setup completed"
}

# Setup GitHub CLI
setup_github_cli() {
    info "Setting up GitHub CLI..."
    
    # Install GitHub CLI
    curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo dd of=/usr/share/keyrings/githubcli-archive-keyring.gpg
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | sudo tee /etc/apt/sources.list.d/github-cli.list > /dev/null
    sudo apt update
    sudo apt install gh -y
    
    # Authenticate with GitHub
    gh auth login
    
    success "GitHub CLI setup completed"
}

# Setup monitoring tools
setup_monitoring_tools() {
    info "Setting up monitoring tools..."
    
    # Install Prometheus
    wget https://github.com/prometheus/prometheus/releases/download/v2.45.0/prometheus-2.45.0.linux-amd64.tar.gz
    tar xvf prometheus-2.45.0.linux-amd64.tar.gz
    sudo cp prometheus-2.45.0.linux-amd64/{prometheus,promtool} /usr/local/bin/
    sudo useradd --no-create-home --shell /bin/false prometheus
    sudo mkdir -p /etc/prometheus /var/lib/prometheus
    sudo chown prometheus:prometheus /etc/prometheus /var/lib/prometheus
    
    # Install Grafana
    sudo apt-get install -y software-properties-common
    wget -q -O - https://packages.grafana.com/gpg.key | sudo apt-key add -
    echo "deb https://packages.grafana.com/oss/deb stable main" | sudo tee -a /etc/apt/sources.list.d/grafana.list
    sudo apt-get update
    sudo apt-get install grafana
    
    # Install other monitoring tools
    sudo apt-get install -y htop iotop nethogs nmon
    
    success "Monitoring tools setup completed"
}

# Setup security tools
setup_security_tools() {
    info "Setting up security tools..."
    
    # Install Trivy
    curl -sfL https://raw.githubusercontent.com/aquasecurity/trivy/main/contrib/install.sh | sh -s -- -b /usr/local/bin
    
    # Install Bandit
    pip install bandit
    
    # Install Safety
    pip install safety
    
    # Install other security tools
    sudo apt-get install -y clamav clamav-daemon
    
    success "Security tools setup completed"
}

# Setup performance testing tools
setup_performance_tools() {
    info "Setting up performance testing tools..."
    
    # Install Locust
    pip install locust
    
    # Install k6
    sudo gpg -k
    sudo gpg --no-default-keyring --keyring /usr/share/keyrings/k6-archive-keyring.gpg --keyserver hkp://keyserver.ubuntu.com:80 --recv-keys C5AD17C747E3415A3642D57D77C6C491D6AC1D69
    echo "deb [signed-by=/usr/share/keyrings/k6-archive-keyring.gpg] https://dl.k6.io/deb stable main" | sudo tee /etc/apt/sources.list.d/k6.list
    sudo apt-get update
    sudo apt-get install k6
    
    # Install Apache Bench
    sudo apt-get install -y apache2-utils
    
    # Install wrk
    sudo apt-get install -y build-essential libssl-dev git zlib1g-dev
    git clone https://github.com/wg/wrk.git
    cd wrk
    make
    sudo cp wrk /usr/local/bin/
    cd ..
    rm -rf wrk
    
    success "Performance testing tools setup completed"
}

# Setup development tools
setup_dev_tools() {
    info "Setting up development tools..."
    
    # Install Node.js and npm
    curl -fsSL https://deb.nodesource.com/setup_lts.x | sudo -E bash -
    sudo apt-get install -y nodejs
    
    # Install development utilities
    sudo apt-get install -y jq curl wget tree unzip zip
    
    # Install text processing tools
    sudo apt-get install -y sed awk grep
    
    # Install version control tools
    sudo apt-get install -y git git-lfs
    
    success "Development tools setup completed"
}

# Create runner configuration
create_runner_config() {
    info "Creating runner configuration..."
    
    # Create runner environment file
    cat > .runner.env << EOF
# Runner Environment Configuration
PYTHON_VERSION=3.10.13
DOCKER_COMPOSE_VERSION=2.20.0
PROMETHEUS_VERSION=2.45.0
GRAFANA_VERSION=latest

# GPU Configuration
NVIDIA_DRIVER_VERSION=535
CUDA_VERSION=12.2

# Performance Settings
MAX_PARALLEL_JOBS=4
MEMORY_LIMIT=16G
CPU_LIMIT=8

# Security Settings
ENABLE_SECURITY_SCAN=true
ENABLE_VULNERABILITY_CHECK=true
FAIL_ON_SECURITY_ISSUES=false

# Monitoring Settings
ENABLE_MONITORING=true
ENABLE_ALERTING=true
GRAFANA_ADMIN_USER=admin
GRAFANA_ADMIN_PASSWORD=admin

# Notification Settings
SLACK_WEBHOOK_URL=
EMAIL_SMTP_SERVER=
EMAIL_SMTP_PORT=587
EMAIL_USERNAME=
EMAIL_PASSWORD=
EOF

    # Create runner setup script
    cat > setup-runner.sh << 'EOF'
#!/bin/bash
set -euo pipefail

# Load environment variables
source .runner.env

# Setup Python versions
pyenv install -s "$PYTHON_VERSION"
pyenv global "$PYTHON_VERSION"

# Install Python dependencies
pip install --upgrade pip setuptools wheel
pip install -r requirements.txt
pip install black flake8 mypy bandit safety pytest pytest-cov

# Setup Docker
sudo systemctl enable docker
sudo systemctl start docker
sudo usermod -aG docker "$USER"

# Setup GitHub Actions runner
mkdir -p actions-runner
cd actions-runner
curl -o actions-runner-linux-x64-2.309.0.tar.gz -L https://github.com/actions/runner/releases/download/v2.309.0/actions-runner-linux-x64-2.309.0.tar.gz
tar xzf actions-runner-linux-x64-2.309.0.tar.gz
rm actions-runner-linux-x64-2.309.0.tar.gz

# Configure runner
./config.sh --url "https://github.com/${GITHUB_REPOSITORY}" --token "${RUNNER_TOKEN}"

# Install runner as service
sudo ./svc.sh install
sudo ./svc.sh start

echo "GitHub Actions runner setup completed"
EOF

    chmod +x setup-runner.sh
    success "Runner configuration created"
}

# Main function
main() {
    cd "$SCRIPT_DIR"
    
    # Parse arguments
    while [[ $# -gt 0 ]]; do
        case $1 in
            --python)
                setup_python
                ;;
            --docker)
                setup_docker
                ;;
            --nvidia)
                setup_nvidia_docker
                ;;
            --github)
                setup_github_cli
                ;;
            --monitoring)
                setup_monitoring_tools
                ;;
            --security)
                setup_security_tools
                ;;
            --performance)
                setup_performance_tools
                ;;
            --dev)
                setup_dev_tools
                ;;
            --config)
                create_runner_config
                ;;
            --all)
                setup_python
                setup_docker
                setup_nvidia_docker
                setup_github_cli
                setup_monitoring_tools
                setup_security_tools
                setup_performance_tools
                setup_dev_tools
                create_runner_config
                ;;
            --help)
                echo "Usage: $0 [OPTIONS]"
                echo "Options:"
                echo "  --python      Setup Python environment"
                echo "  --docker      Setup Docker"
                echo "  --nvidia      Setup NVIDIA Docker"
                echo "  --github      Setup GitHub CLI"
                echo "  --monitoring  Setup monitoring tools"
                echo "  --security    Setup security tools"
                echo "  --performance Setup performance testing tools"
                echo "  --dev         Setup development tools"
                echo "  --config      Create runner configuration"
                echo "  --all         Setup everything"
                echo "  --help        Show this help message"
                exit 0
                ;;
            *)
                error "Unknown option: $1"
                ;;
        esac
        shift
    done
    
    # Default: setup everything
    setup_python
    setup_docker
    setup_nvidia_docker
    setup_github_cli
    setup_monitoring_tools
    setup_security_tools
    setup_performance_tools
    setup_dev_tools
    create_runner_config
    
    success "GitHub Actions runner setup completed!"
    info "Next steps:"
    echo "1. Configure the runner in your GitHub repository settings"
    echo "2. Run ./setup-runner.sh to complete the setup"
    echo "3. Monitor the runner status in the Actions tab"
}

# Make executable
chmod +x "$SCRIPT_DIR/setup-github-runner.sh"

main "$@"