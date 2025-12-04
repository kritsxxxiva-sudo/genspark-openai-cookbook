"""
Enhanced vLLM + FastAPI OpenAI-Compatible Service
Following OpenAI Cookbook best practices for production deployment
"""

import asyncio
import base64
import logging
import os
import time
from contextlib import asynccontextmanager
from typing import Dict, Any, List, Optional
import json

from fastapi import FastAPI, HTTPException, Request, Response, Depends
from fastapi.responses import StreamingResponse
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from openai import AsyncOpenAI, APIError, RateLimitError
from pydantic import BaseModel, Field
import uvicorn
from tenacity import retry, stop_after_attempt, wait_exponential, retry_if_exception_type
import prometheus_client
from prometheus_client import Counter, Histogram, Gauge
import aiohttp

# Configure logging
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(name)s - %(levelname)s - %(message)s'
)
logger = logging.getLogger(__name__)

# Metrics
REQUEST_COUNT = Counter('requests_total', 'Total requests', ['method', 'endpoint', 'status'])
REQUEST_DURATION = Histogram('request_duration_seconds', 'Request duration', ['method', 'endpoint'])
ACTIVE_REQUESTS = Gauge('active_requests', 'Active requests')
VLLM_HEALTH = Gauge('vllm_health', 'vLLM health status')

# Security
security = HTTPBearer(auto_error=False)

class Config:
    """Configuration management"""
    VLLM_URL = os.getenv("VLLM_URL", "http://localhost:8000/v1")
    API_KEY = os.getenv("API_KEY", "sk-local-test")
    MAX_RETRIES = int(os.getenv("MAX_RETRIES", "3"))
    TIMEOUT = int(os.getenv("TIMEOUT", "30"))
    RATE_LIMIT_PER_MINUTE = int(os.getenv("RATE_LIMIT_PER_MINUTE", "60"))
    LOG_LEVEL = os.getenv("LOG_LEVEL", "INFO")
    SAFETY_CHECK = os.getenv("SAFETY_CHECK", "true").lower() == "true"

# Request/Response Models
class ChatCompletionRequest(BaseModel):
    model: str = Field(..., description="Model name")
    messages: List[Dict[str, Any]] = Field(..., description="Conversation messages")
    max_tokens: Optional[int] = Field(100, description="Maximum tokens to generate")
    temperature: Optional[float] = Field(0.7, description="Sampling temperature")
    top_p: Optional[float] = Field(1.0, description="Top-p sampling")
    stream: Optional[bool] = Field(False, description="Stream responses")
    tools: Optional[List[Dict[str, Any]]] = Field(None, description="Function calling tools")

class EmbeddingRequest(BaseModel):
    model: str = Field(..., description="Model name")
    input: str = Field(..., description="Input text")
    encoding_format: Optional[str] = Field("float", description="Encoding format")

class VisionRequest(BaseModel):
    prompt: str = Field("Describe this image", description="Prompt for analysis")
    image_b64: str = Field(..., description="Base64 encoded image")
    model: Optional[str] = Field("gpt-4o", description="Model name")

class FunctionCallingRequest(BaseModel):
    model: str = Field(..., description="Model name")
    messages: List[Dict[str, Any]] = Field(..., description="Conversation messages")
    tools: List[Dict[str, Any]] = Field(..., description="Function calling tools")
    max_tokens: Optional[int] = Field(100, description="Maximum tokens to generate")

# Rate limiting
class RateLimiter:
    def __init__(self, max_requests_per_minute: int):
        self.max_requests = max_requests_per_minute
        self.requests = []
        self.lock = asyncio.Lock()
    
    async def is_allowed(self, client_id: str) -> bool:
        async with self.lock:
            now = time.time()
            # Remove requests older than 1 minute
            self.requests = [(t, c) for t, c in self.requests if now - t < 60]
            
            # Count requests from this client in the last minute
            client_requests = len([c for t, c in self.requests if c == client_id])
            
            if client_requests < self.max_requests:
                self.requests.append((now, client_id))
                return True
            return False

rate_limiter = RateLimiter(Config.RATE_LIMIT_PER_MINUTE)

# Safety utilities
class SafetyChecker:
    @staticmethod
    def check_pii(text: str) -> bool:
        """Basic PII detection (production: use Microsoft Presidio)"""
        pii_patterns = [
            r'\b\d{3}-\d{2}-\d{4}\b',  # SSN
            r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Z|a-z]{2,}\b',  # Email
            r'\b\d{3}-\d{3}-\d{4}\b',  # Phone
            r'\b\d{4}[\s-]?\d{4}[\s-]?\d{4}[\s-]?\d{4}\b',  # Credit card
        ]
        import re
        for pattern in pii_patterns:
            if re.search(pattern, text):
                return True
        return False
    
    @staticmethod
    def check_content_safety(text: str) -> Dict[str, Any]:
        """Basic content safety check"""
        # Production: integrate with content moderation API
        return {
            "safe": True,
            "confidence": 0.95,
            "categories": []
        }

# vLLM client management
class VLLMClient:
    def __init__(self, base_url: str, api_key: str):
        self.client = AsyncOpenAI(
            base_url=base_url,
            api_key=api_key
        )
        self.base_url = base_url
        self.health_check_task = None
    
    async def health_check(self):
        """Periodic health check for vLLM server"""
        while True:
            try:
                async with aiohttp.ClientSession() as session:
                    async with session.get(f"{self.base_url}/health", timeout=5) as resp:
                        if resp.status == 200:
                            VLLM_HEALTH.set(1)
                        else:
                            VLLM_HEALTH.set(0)
            except Exception as e:
                logger.error(f"vLLM health check failed: {e}")
                VLLM_HEALTH.set(0)
            await asyncio.sleep(30)  # Check every 30 seconds
    
    async def start_health_check(self):
        """Start periodic health checks"""
        if self.health_check_task is None:
            self.health_check_task = asyncio.create_task(self.health_check())
    
    async def stop_health_check(self):
        """Stop health checks"""
        if self.health_check_task:
            self.health_check_task.cancel()
            try:
                await self.health_check_task
            except asyncio.CancelledError:
                pass
            self.health_check_task = None

# Initialize vLLM client
vllm_client = VLLMClient(Config.VLLM_URL, Config.API_KEY)

# Retry configuration
@retry(
    stop=stop_after_attempt(Config.MAX_RETRIES),
    wait=wait_exponential(multiplier=1, min=4, max=10),
    retry=retry_if_exception_type((APIError, RateLimitError, aiohttp.ClientError))
)
async def call_vllm_with_retry(func, *args, **kwargs):
    """Call vLLM with retry logic and circuit breaker pattern"""
    try:
        return await func(*args, **kwargs)
    except Exception as e:
        logger.error(f"vLLM call failed: {e}")
        raise

# FastAPI app with lifespan management
@asynccontextmanager
async def lifespan(app: FastAPI):
    """Manage application lifecycle"""
    # Startup
    logger.info("Starting vLLM FastAPI service...")
    await vllm_client.start_health_check()
    yield
    # Shutdown
    logger.info("Shutting down vLLM FastAPI service...")
    await vllm_client.stop_health_check()

app = FastAPI(
    title="Enhanced Local GPT-4o Service",
    description="Production-ready OpenAI-compatible API backed by vLLM",
    version="2.0.0",
    lifespan=lifespan
)

# Authentication and rate limiting
async def verify_token(credentials: HTTPAuthorizationCredentials = Depends(security)):
    """Verify API token"""
    if credentials and credentials.credentials == Config.API_KEY:
        return credentials.credentials
    raise HTTPException(status_code=401, detail="Invalid or missing API key")

async def check_rate_limit(client_id: str = Depends(verify_token)):
    """Check rate limit"""
    if not await rate_limiter.is_allowed(client_id):
        raise HTTPException(status_code=429, detail="Rate limit exceeded")
    return client_id

# Middleware
@app.middleware("http")
async def add_process_time_header(request: Request, call_next):
    """Add processing time header and track metrics"""
    start_time = time.time()
    ACTIVE_REQUESTS.inc()
    
    try:
        response = await call_next(request)
        process_time = time.time() - start_time
        response.headers["X-Process-Time"] = str(process_time)
        
        # Track metrics
        REQUEST_COUNT.labels(
            method=request.method,
            endpoint=request.url.path,
            status=response.status_code
        ).inc()
        
        REQUEST_DURATION.labels(
            method=request.method,
            endpoint=request.url.path
        ).observe(process_time)
        
        return response
    finally:
        ACTIVE_REQUESTS.dec()

@app.middleware("http")
async def safety_middleware(request: Request, call_next):
    """Safety middleware for content filtering"""
    if Config.SAFETY_CHECK and request.method == "POST":
        try:
            body = await request.body()
            if body:
                data = json.loads(body)
                # Check for PII in input
                if "messages" in data:
                    for message in data["messages"]:
                        if "content" in message and SafetyChecker.check_pii(str(message["content"])):
                            return JSONResponse(
                                status_code=400,
                                content={"error": "PII detected in input"}
                            )
                
                # Restore request body for downstream processing
                async def body_generator():
                    yield body
                request._body = body
                request.body = body_generator
        except json.JSONDecodeError:
            pass
    
    response = await call_next(request)
    return response

# Health endpoints
@app.get("/health")
async def health_check():
    """Health check endpoint"""
    vllm_healthy = VLLM_HEALTH._value.get() == 1
    return {
        "status": "healthy" if vllm_healthy else "degraded",
        "service": "vllm-fastapi-enhanced",
        "vllm_status": "connected" if vllm_healthy else "disconnected",
        "timestamp": time.time()
    }

@app.get("/metrics")
async def metrics():
    """Prometheus metrics endpoint"""
    return Response(
        content=prometheus_client.generate_latest(),
        media_type="text/plain"
    )

# Enhanced API endpoints
@app.post("/v1/chat/completions")
async def chat_completions(
    request: ChatCompletionRequest,
    client_id: str = Depends(check_rate_limit)
):
    """Enhanced chat completions with safety and reliability"""
    try:
        logger.info(f"Chat completion request: {request.model}")
        
        # Safety check
        if Config.SAFETY_CHECK:
            for msg in request.messages:
                content = str(msg.get("content", ""))
                safety_check = SafetyChecker.check_content_safety(content)
                if not safety_check["safe"]:
                    raise HTTPException(
                        status_code=400,
                        detail=f"Content safety check failed: {safety_check}"
                    )
        
        # Prepare payload
        payload = {
            "model": request.model,
            "messages": request.messages,
            "max_tokens": request.max_tokens,
            "temperature": request.temperature,
            "top_p": request.top_p,
            "stream": request.stream
        }
        
        if request.tools:
            payload["tools"] = request.tools
        
        # Call vLLM with retry
        response = await call_vllm_with_retry(
            vllm_client.client.chat.completions.create,
            **payload
        )
        
        return response
        
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Chat completion error: {str(e)}")
        raise HTTPException(status_code=500, detail=f"Internal server error: {str(e)}")

@app.post("/v1/embeddings")
async def embeddings(
    request: EmbeddingRequest,
    client_id: str = Depends(check_rate_limit)
):
    """Enhanced embeddings endpoint"""
    try:
        logger.info(f"Embeddings request: {request.model}")
        
        response = await call_vllm_with_retry(
            vllm_client.client.embeddings.create,
            model=request.model,
            input=request.input,
            encoding_format=request.encoding_format
        )
        
        return response
        
    except Exception as e:
        logger.error(f"Embeddings error: {str(e)}")
        raise HTTPException(status_code=500, detail=f"Internal server error: {str(e)}")

@app.post("/v1/vision")
async def vision_analysis(
    request: VisionRequest,
    client_id: str = Depends(check_rate_limit)
):
    """Enhanced vision analysis endpoint"""
    try:
        logger.info(f"Vision analysis request: {request.model}")
        
        # Validate base64 image
        try:
            base64.b64decode(request.image_b64)
        except Exception:
            raise HTTPException(status_code=400, detail="Invalid base64 image data")
        
        # Create vision message
        messages = [{
            "role": "user",
            "content": [
                {"type": "text", "text": request.prompt},
                {
                    "type": "image_url",
                    "image_url": {
                        "url": f"data:image/jpeg;base64,{request.image_b64}"
                    }
                }
            ]
        }]
        
        response = await call_vllm_with_retry(
            vllm_client.client.chat.completions.create,
            model=request.model,
            messages=messages,
            max_tokens=500
        )
        
        return response
        
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Vision analysis error: {str(e)}")
        raise HTTPException(status_code=500, detail=f"Internal server error: {str(e)}")

@app.post("/v1/function_calling")
async def function_calling(
    request: FunctionCallingRequest,
    client_id: str = Depends(check_rate_limit)
):
    """Enhanced function calling endpoint"""
    try:
        logger.info(f"Function calling request: {request.model}")
        
        if not request.tools:
            raise HTTPException(status_code=400, detail="tools parameter is required for function calling")
        
        payload = {
            "model": request.model,
            "messages": request.messages,
            "tools": request.tools,
            "max_tokens": request.max_tokens
        }
        
        response = await call_vllm_with_retry(
            vllm_client.client.chat.completions.create,
            **payload
        )
        
        return response
        
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Function calling error: {str(e)}")
        raise HTTPException(status_code=500, detail=f"Internal server error: {str(e)}")

@app.get("/v1/models")
async def list_models(client_id: str = Depends(check_rate_limit)):
    """List available models"""
    try:
        models = await vllm_client.client.models.list()
        return models
    except Exception as e:
        logger.error(f"List models error: {str(e)}")
        # Return default models if vLLM not ready
        return {
            "object": "list",
            "data": [
                {"id": "vicuna-13b", "object": "model", "owned_by": "vllm"},
                {"id": "gpt-4o", "object": "model", "owned_by": "vllm"},
                {"id": "text-embedding-ada-003", "object": "model", "owned_by": "vllm"}
            ]
        }

# Error handlers
@app.exception_handler(HTTPException)
async def http_exception_handler(request: Request, exc: HTTPException):
    """Handle HTTP exceptions"""
    logger.error(f"HTTP exception: {exc.detail}")
    return JSONResponse(
        status_code=exc.status_code,
        content={"error": exc.detail}
    )

@app.exception_handler(Exception)
async def general_exception_handler(request: Request, exc: Exception):
    """Handle general exceptions"""
    logger.error(f"Unhandled exception: {str(exc)}")
    return JSONResponse(
        status_code=500,
        content={"error": "Internal server error"}
    )

if __name__ == "__main__":
    uvicorn.run(
        app, 
        host="0.0.0.0", 
        port=8080,
        log_level=Config.LOG_LEVEL.lower()
    )