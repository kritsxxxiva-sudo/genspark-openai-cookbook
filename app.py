from fastapi import FastAPI, HTTPException, Request
from fastapi.responses import JSONResponse
from openai import AsyncOpenAI
import os
import base64
import asyncio
from typing import Dict, Any, List
import logging
from tenacity import retry, stop_after_attempt, wait_exponential

# Configure logging
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

app = FastAPI(
    title="Local GPT-4o Service",
    description="OpenAI-compatible API backed by vLLM",
    version="1.0.0"
)

# Initialize OpenAI client pointing to vLLM or mock server
# Try vLLM first, fallback to mock if not available
import os
vllm_url = os.getenv("VLLM_URL", "http://localhost:8000/v1")
client = AsyncOpenAI(
    base_url=vllm_url,
    api_key="sk-local-test"
)

# Retry configuration for reliability
@retry(stop=stop_after_attempt(3), wait=wait_exponential(multiplier=1, min=4, max=10))
async def call_openai_with_retry(**kwargs):
    """Call OpenAI API with retry logic"""
    return await client.chat.completions.create(**kwargs)

@app.get("/health")
async def health_check():
    """Health check endpoint"""
    return {"status": "healthy", "service": "vllm-fastapi"}

@app.post("/v1/chat/completions")
async def chat_completions(request: Request):
    """OpenAI-compatible chat completions endpoint"""
    try:
        payload = await request.json()
        logger.info(f"Chat completion request: {payload.get('model', 'default')}")
        
        # Use retry wrapper for reliability
        response = await call_openai_with_retry(**payload)
        return response
    except Exception as e:
        logger.error(f"Chat completion error: {str(e)}")
        raise HTTPException(status_code=400, detail=str(e))

@app.post("/v1/embeddings")
async def embeddings(request: Request):
    """OpenAI-compatible embeddings endpoint"""
    try:
        payload = await request.json()
        logger.info(f"Embeddings request: {payload.get('model', 'default')}")
        
        response = await client.embeddings.create(**payload)
        return response
    except Exception as e:
        logger.error(f"Embeddings error: {str(e)}")
        raise HTTPException(status_code=400, detail=str(e))

@app.post("/v1/vision")
async def vision_analysis(request: Request):
    """Vision analysis endpoint"""
    try:
        data = await request.json()
        prompt = data.get("prompt", "Describe this image")
        image_b64 = data.get("image_b64")
        
        if not image_b64:
            raise HTTPException(status_code=400, detail="image_b64 is required")
        
        # Create vision message
        messages = [{
            "role": "user",
            "content": [
                {"type": "text", "text": prompt},
                {
                    "type": "image_url",
                    "image_url": {
                        "url": f"data:image/jpeg;base64,{image_b64}"
                    }
                }
            ]
        }]
        
        response = await client.chat.completions.create(
            model="gpt-4o",
            messages=messages,
            max_tokens=500
        )
        return response
    except Exception as e:
        logger.error(f"Vision analysis error: {str(e)}")
        raise HTTPException(status_code=400, detail=str(e))

@app.post("/v1/function_calling")
async def function_calling(request: Request):
    """Function calling endpoint"""
    try:
        payload = await request.json()
        logger.info(f"Function calling request: {payload.get('model', 'default')}")
        
        # Validate function calling parameters
        if "tools" not in payload:
            raise HTTPException(status_code=400, detail="tools parameter is required for function calling")
        
        response = await client.chat.completions.create(**payload)
        return response
    except Exception as e:
        logger.error(f"Function calling error: {str(e)}")
        raise HTTPException(status_code=400, detail=str(e))

@app.get("/v1/models")
async def list_models():
    """List available models"""
    try:
        models = await client.models.list()
        return models
    except Exception as e:
        logger.error(f"List models error: {str(e)}")
        # Return default models if vLLM not ready
        return {
            "object": "list",
            "data": [
                {"id": "vicuna-13b", "object": "model", "owned_by": "vllm"},
                {"id": "gpt-4o", "object": "model", "owned_by": "vllm"}
            ]
        }

if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=8080)