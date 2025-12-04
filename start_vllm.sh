#!/bin/bash

# vLLM Server Startup Script
# This script starts the vLLM server with OpenAI-compatible API

set -e

# Configuration
MODEL_NAME="lmsys/vicuna-13b-v1.5"
PORT=8000
API_KEY="sk-local-test"
QUANTIZATION="bits8"
MAX_MODEL_LEN=4096
GPU_MEMORY_UTILIZATION=0.9

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo -e "${GREEN}Starting vLLM server...${NC}"
echo -e "${YELLOW}Model: ${MODEL_NAME}${NC}"
echo -e "${YELLOW}Port: ${PORT}${NC}"
echo -e "${YELLOW}Quantization: ${QUANTIZATION}${NC}"

# Check if Python virtual environment exists
if [ ! -d "vllm-fastapi" ]; then
    echo -e "${RED}Virtual environment not found. Please run setup first.${NC}"
    exit 1
fi

# Activate virtual environment
source vllm-fastapi/bin/activate

# Install vLLM if not already installed
if ! python -c "import vllm" 2>/dev/null; then
    echo -e "${YELLOW}Installing vLLM...${NC}"
    pip install vllm
fi

# Start vLLM server
echo -e "${GREEN}Starting vLLM server with OpenAI-compatible API...${NC}"
vllm serve ${MODEL_NAME} \
    --dtype float16 \
    --quantization ${QUANTIZATION} \
    --max-model-len ${MAX_MODEL_LEN} \
    --api-key ${API_KEY} \
    --port ${PORT} \
    --gpu-memory-utilization ${GPU_MEMORY_UTILIZATION} \
    --swap-space 4

echo -e "${GREEN}vLLM server started successfully!${NC}"
echo -e "${YELLOW}API endpoint: http://localhost:${PORT}/v1${NC}"
echo -e "${YELLOW}API key: ${API_KEY}${NC}"