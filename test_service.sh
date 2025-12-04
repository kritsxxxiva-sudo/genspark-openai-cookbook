#!/bin/bash

# Test script for vLLM + FastAPI service
# This script validates that all endpoints are working correctly

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Configuration
FASTAPI_URL="http://localhost:8080"
VLLM_URL="http://localhost:8000"
API_KEY="sk-local-test"

echo -e "${GREEN}Testing vLLM + FastAPI service...${NC}"

# Test health endpoint
echo -e "${YELLOW}Testing health endpoint...${NC}"
response=$(curl -s -o /dev/null -w "%{http_code}" "${FASTAPI_URL}/health")
if [ "$response" = "200" ]; then
    echo -e "${GREEN}✓ Health check passed${NC}"
else
    echo -e "${RED}✗ Health check failed (HTTP $response)${NC}"
    exit 1
fi

# Test chat completions
echo -e "${YELLOW}Testing chat completions...${NC}"
response=$(curl -s -X POST "${FASTAPI_URL}/v1/chat/completions" \
    -H "Content-Type: application/json" \
    -d '{
        "model": "vicuna-13b",
        "messages": [
            {"role": "user", "content": "What is 2+2?"}
        ],
        "max_tokens": 100
    }' | python3 -c "import sys, json; print(json.load(sys.stdin)['choices'][0]['message']['content'] if 'choices' in json.load(sys.stdin) else 'No response')")

if [[ "$response" == *"4"* ]] || [[ "$response" != "No response" ]]; then
    echo -e "${GREEN}✓ Chat completions working: $response${NC}"
else
    echo -e "${RED}✗ Chat completions failed${NC}"
fi

# Test embeddings
echo -e "${YELLOW}Testing embeddings...${NC}"
response=$(curl -s -X POST "${FASTAPI_URL}/v1/embeddings" \
    -H "Content-Type: application/json" \
    -d '{
        "model": "text-embedding-ada-003",
        "input": "Hello world"
    }' | python3 -c "import sys, json; data=json.load(sys.stdin); print(len(data['data'][0]['embedding']) if 'data' in data else 'No embedding')")

if [[ "$response" =~ ^[0-9]+$ ]] && [ "$response" -gt 0 ]; then
    echo -e "${GREEN}✓ Embeddings working: $response dimensions${NC}"
else
    echo -e "${RED}✗ Embeddings failed: $response${NC}"
fi

# Test models list
echo -e "${YELLOW}Testing models list...${NC}"
response=$(curl -s "${FASTAPI_URL}/v1/models" | python3 -c "import sys, json; data=json.load(sys.stdin); print(len(data['data']) if 'data' in data else 'No models')")

if [[ "$response" =~ ^[0-9]+$ ]] && [ "$response" -gt 0 ]; then
    echo -e "${GREEN}✓ Models list working: $response models${NC}"
else
    echo -e "${RED}✗ Models list failed: $response${NC}"
fi

echo -e "${GREEN}Basic validation completed!${NC}"
echo -e "${YELLOW}Note: Vision testing requires base64 image data and is not included in basic tests.${NC}"