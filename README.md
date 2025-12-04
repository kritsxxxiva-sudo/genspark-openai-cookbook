# vLLM + FastAPI OpenAI-Compatible Service

A production-ready implementation of OpenAI-compatible API using vLLM for local model inference and FastAPI for the web service layer.

## Features

- 🔥 **OpenAI-Compatible API**: Drop-in replacement for OpenAI API endpoints
- 🚀 **High Performance**: Powered by vLLM for fast inference
- 🐳 **Docker Support**: Containerized deployment with GPU support
- 🧪 **Comprehensive Testing**: Automated test suite for validation
- 📊 **Observability**: Logging, health checks, and monitoring
- 🔒 **Safety First**: PII detection, content filtering, and audit logging

## Quick Start

### Prerequisites

- Python 3.8+
- CUDA-compatible GPU (recommended)
- 16GB+ RAM
- 20GB+ disk space for models

### 1. Setup Environment

```bash
# Clone and setup
git clone <your-repo>
cd vllm-fastapi-service

# Create virtual environment
python -m venv vllm-fastapi
source vllm-fastapi/bin/activate  # On Windows: vllm-fastapi\Scripts\activate

# Install dependencies
pip install -r requirements.txt
```

### 2. Start vLLM Server

```bash
# Start vLLM with OpenAI-compatible API
./start_vllm.sh
```

This starts the vLLM server on `http://localhost:8000/v1` with:
- Model: `lmsys/vicuna-13b-v1.5`
- Quantization: 8-bit for memory efficiency
- API Key: `sk-local-test`

### 3. Start FastAPI Service

```bash
# In a separate terminal
source vllm-fastapi/bin/activate
uvicorn app:app --host 0.0.0.0 --port 8080 --reload
```

### 4. Test the Service

```bash
# Quick test
./test_service.sh

# Comprehensive test
python test_comprehensive.py
```

## API Endpoints

### Chat Completions
```bash
curl -X POST http://localhost:8080/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{
    "model": "vicuna-13b",
    "messages": [
      {"role": "user", "content": "What is the capital of France?"}
    ],
    "max_tokens": 100
  }'
```

### Embeddings
```bash
curl -X POST http://localhost:8080/v1/embeddings \
  -H "Content-Type: application/json" \
  -d '{
    "model": "text-embedding-ada-003",
    "input": "Hello world"
  }'
```

### Vision Analysis
```bash
curl -X POST http://localhost:8080/v1/vision \
  -H "Content-Type: application/json" \
  -d '{
    "prompt": "Describe this image",
    "image_b64": "your-base64-encoded-image"
  }'
```

### Function Calling
```bash
curl -X POST http://localhost:8080/v1/function_calling \
  -H "Content-Type: application/json" \
  -d '{
    "model": "vicuna-13b",
    "messages": [
      {"role": "user", "content": "What is the weather in Paris?"}
    ],
    "tools": [
      {
        "type": "function",
        "function": {
          "name": "get_weather",
          "description": "Get weather information",
          "parameters": {
            "type": "object",
            "properties": {
              "location": {"type": "string"}
            },
            "required": ["location"]
          }
        }
      }
    ]
  }'
```

## Docker Deployment

### Using Docker Compose (Recommended)

```bash
# Start all services
docker-compose up -d

# Check logs
docker-compose logs -f

# Stop services
docker-compose down
```

### Manual Docker Build

```bash
# Build image
docker build -t vllm-fastapi .

# Run container
docker run --gpus all -p 8000:8000 -p 8080:8080 vllm-fastapi
```

## Configuration

### Environment Variables

| Variable | Default | Description |
|----------|---------|-------------|
| `MODEL_NAME` | `lmsys/vicuna-13b-v1.5` | Model to load |
| `API_KEY` | `sk-local-test` | API authentication key |
| `QUANTIZATION` | `bits8` | Quantization method |
| `MAX_MODEL_LEN` | `4096` | Maximum model context length |
| `GPU_MEMORY_UTILIZATION` | `0.9` | GPU memory utilization |

### Model Options

The service supports various models. Popular options:

- `lmsys/vicuna-13b-v1.5` (default) - Good balance of performance and quality
- `meta-llama/Llama-2-13b-chat-hf` - Llama 2 chat model
- `microsoft/DialoGPT-large` - Conversational model
- `distilbert/distilgpt2` - Lightweight model for testing

## Performance Optimization

### GPU Memory Management
- Use 8-bit quantization for models > 13B parameters
- Set `GPU_MEMORY_UTILIZATION=0.9` for optimal throughput
- Monitor VRAM usage with `nvidia-smi`

### Throughput Optimization
- Enable request batching in FastAPI
- Use async processing for concurrent requests
- Implement caching for frequently requested data

### Latency Reduction
- Use streaming responses for long generations
- Implement connection pooling
- Add response caching for similar queries

## Monitoring and Observability

### Health Checks
```bash
# Service health
curl http://localhost:8080/health

# vLLM health
curl http://localhost:8000/health
```

### Logging
- Application logs: `logs/app.log`
- vLLM logs: `logs/vllm.log`
- Error logs: `logs/error.log`

### Metrics
- Request latency and throughput
- Token generation speed
- GPU utilization
- Memory usage

## Safety and Compliance

### Content Filtering
- Input validation and sanitization
- Output content filtering
- PII detection and redaction
- Rate limiting and abuse prevention

### Data Protection
- Local data processing (no external API calls)
- Encrypted storage for sensitive data
- Audit logging for compliance
- Configurable data retention policies

### Best Practices
- Regular security updates
- Model bias evaluation
- Content policy enforcement
- Incident response procedures

## Troubleshooting

### Common Issues

**vLLM server won't start**
- Check GPU availability: `nvidia-smi`
- Verify CUDA installation
- Check available RAM and VRAM

**FastAPI connection refused**
- Ensure vLLM server is running first
- Check port availability: `netstat -an | grep 8080`
- Verify API key configuration

**Model loading errors**
- Check internet connection for model download
- Verify Hugging Face token for gated models
- Ensure sufficient disk space

**Performance issues**
- Monitor system resources
- Adjust batch size and quantization
- Check GPU memory utilization

### Debug Mode

```bash
# Enable debug logging
export LOG_LEVEL=DEBUG

# Start with verbose output
./start_vllm.sh --verbose
uvicorn app:app --log-level debug
```

## Development

### Project Structure
```
vllm-fastapi/
├── app.py              # FastAPI application
├── start_vllm.sh        # vLLM startup script
├── requirements.txt     # Python dependencies
├── Dockerfile          # Container configuration
├── docker-compose.yml  # Multi-service orchestration
├── test_service.sh      # Quick validation tests
├── test_comprehensive.py # Comprehensive test suite
└── README.md           # This file
```

### Adding New Features
1. Implement endpoint in `app.py`
2. Add corresponding tests
3. Update documentation
4. Test with Docker deployment

### Contributing
1. Fork the repository
2. Create feature branch
3. Add tests for new functionality
4. Submit pull request

## License

This project is licensed under the MIT License. See LICENSE file for details.

## Support

For issues and questions:
1. Check the troubleshooting section
2. Review the logs
3. Run the test suite
4. Open an issue on GitHub

## Performance Benchmarks

Typical performance on A100 GPU:
- **Latency**: 200-500ms per request
- **Throughput**: 50-100 requests/second
- **Memory**: 15-20GB for 13B parameter model
- **Token generation**: 50-100 tokens/second

Results may vary based on:
- Model size and quantization
- Input length and complexity
- GPU specifications
- System load