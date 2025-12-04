#!/bin/bash

# Main setup script for vLLM + FastAPI service
# This script sets up the complete environment

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}=========================================${NC}"
echo -e "${BLUE}vLLM + FastAPI Service Setup${NC}"
echo -e "${BLUE}=========================================${NC}"

# Check prerequisites
echo -e "${YELLOW}Checking prerequisites...${NC}"

# Check Python version
python_version=$(python3 --version 2>/dev/null | cut -d' ' -f2 | cut -d'.' -f1,2)
if [ -z "$python_version" ]; then
    echo -e "${RED}Python 3 not found. Please install Python 3.8+${NC}"
    exit 1
fi

major=$(echo $python_version | cut -d'.' -f1)
minor=$(echo $python_version | cut -d'.' -f2)
if [ "$major" -lt 3 ] || ([ "$major" -eq 3 ] && [ "$minor" -lt 8 ]); then
    echo -e "${RED}Python 3.8+ required. Found Python $python_version${NC}"
    exit 1
fi

echo -e "${GREEN}✓ Python $python_version${NC}"

# Check for GPU (optional but recommended)
if command -v nvidia-smi &> /dev/null; then
    echo -e "${GREEN}✓ NVIDIA GPU detected${NC}"
    nvidia-smi --query-gpu=name --format=csv,noheader | head -n 1
else
    echo -e "${YELLOW}⚠ NVIDIA GPU not detected. vLLM will use CPU (slow)${NC}"
fi

# Create virtual environment
echo -e "${YELLOW}Creating virtual environment...${NC}"
python3 -m venv vllm-fastapi
echo -e "${GREEN}✓ Virtual environment created${NC}"

# Activate virtual environment
echo -e "${YELLOW}Installing dependencies...${NC}"
source vllm-fastapi/bin/activate

# Upgrade pip
pip install --upgrade pip
echo -e "${GREEN}✓ Pip upgraded${NC}"

# Install core dependencies (vLLM installation may take time)
echo -e "${YELLOW}Installing FastAPI and core dependencies...${NC}"
pip install fastapi uvicorn openai pydantic-settings aiofiles python-multipart tenacity
echo -e "${GREEN}✓ Core dependencies installed${NC}"

# Note about vLLM installation
echo -e "${YELLOW}Note: vLLM installation may take 10-30 minutes depending on your system.${NC}"
echo -e "${YELLOW}You can install it later with: pip install vllm${NC}"

# Create necessary directories
echo -e "${YELLOW}Creating directories...${NC}"
mkdir -p logs models cache
echo -e "${GREEN}✓ Directories created${NC}"

# Make scripts executable
echo -e "${YELLOW}Setting up scripts...${NC}"
chmod +x start_vllm.sh test_service.sh test_comprehensive.py
echo -e "${GREEN}✓ Scripts made executable${NC}"

# Create environment file
cat > .env << EOF
# vLLM + FastAPI Configuration
MODEL_NAME=lmsys/vicuna-13b-v1.5
API_KEY=sk-local-test
QUANTIZATION=bits8
MAX_MODEL_LEN=4096
GPU_MEMORY_UTILIZATION=0.9
FASTAPI_PORT=8080
VLLM_PORT=8000
EOF

echo -e "${GREEN}✓ Environment file created${NC}"

# Final instructions
echo -e "${GREEN}=========================================${NC}"
echo -e "${GREEN}Setup completed successfully!${NC}"
echo -e "${GREEN}=========================================${NC}"
echo -e "${YELLOW}Next steps:${NC}"
echo -e "${YELLOW}1. Activate virtual environment:${NC}"
echo -e "${BLUE}   source vllm-fastapi/bin/activate${NC}"
echo -e "${YELLOW}2. Install vLLM (if not already done):${NC}"
echo -e "${BLUE}   pip install vllm${NC}"
echo -e "${YELLOW}3. Start vLLM server:${NC}"
echo -e "${BLUE}   ./start_vllm.sh${NC}"
echo -e "${YELLOW}4. In another terminal, start FastAPI:${NC}"
echo -e "${BLUE}   uvicorn app:app --host 0.0.0.0 --port 8080${NC}"
echo -e "${YELLOW}5. Test the service:${NC}"
echo -e "${BLUE}   ./test_service.sh${NC}"
echo -e ""
echo -e "${GREEN}For detailed instructions, see README.md${NC}"