#!/usr/bin/env python3
"""
Mock vLLM server for testing API structure without actual vLLM
This simulates the vLLM OpenAI-compatible API for development/testing
"""

from fastapi import FastAPI, HTTPException
from pydantic import BaseModel
from typing import List, Dict, Any, Optional
import uvicorn
import random
import time
import json

app = FastAPI(title="Mock vLLM Server", description="Mock vLLM for testing")

# Mock data storage
MOCK_MODELS = [
    {"id": "vicuna-13b", "object": "model", "owned_by": "vllm"},
    {"id": "gpt-4o", "object": "model", "owned_by": "vllm"},
    {"id": "text-embedding-ada-003", "object": "model", "owned_by": "vllm"}
]

class ChatCompletionRequest(BaseModel):
    model: str
    messages: List[Dict[str, str]]
    max_tokens: Optional[int] = 100
    temperature: Optional[float] = 0.7
    stream: Optional[bool] = False

class EmbeddingRequest(BaseModel):
    model: str
    input: str

@app.get("/health")
async def health_check():
    return {"status": "healthy", "service": "mock-vllm"}

@app.get("/v1/models")
async def list_models():
    return {"object": "list", "data": MOCK_MODELS}

@app.post("/v1/chat/completions")
async def chat_completions(request: ChatCompletionRequest):
    # Simulate processing time
    time.sleep(random.uniform(0.1, 0.3))
    
    # Extract last message
    last_message = request.messages[-1]["content"]
    
    # Generate mock response based on input
    if "hello" in last_message.lower():
        content = "Hello! How can I help you today?"
    elif "weather" in last_message.lower():
        content = "I cannot provide real-time weather information, but you can check weather websites or apps for current conditions."
    elif "2+2" in last_message:
        content = "2+2 equals 4"
    elif "france" in last_message.lower():
        content = "The capital of France is Paris."
    else:
        content = f"I understand you're asking about: {last_message[:50]}... Let me help you with that."
    
    return {
        "id": f"chatcmpl-{int(time.time())}",
        "object": "chat.completion",
        "created": int(time.time()),
        "model": request.model,
        "choices": [{
            "index": 0,
            "message": {
                "role": "assistant",
                "content": content
            },
            "finish_reason": "stop"
        }],
        "usage": {
            "prompt_tokens": len(last_message.split()),
            "completion_tokens": len(content.split()),
            "total_tokens": len(last_message.split()) + len(content.split())
        }
    }

@app.post("/v1/embeddings")
async def embeddings(request: EmbeddingRequest):
    # Simulate embedding generation
    time.sleep(random.uniform(0.05, 0.15))
    
    # Generate mock 1536-dimensional embedding
    embedding = [random.uniform(-1, 1) for _ in range(1536)]
    
    return {
        "object": "list",
        "data": [{
            "object": "embedding",
            "index": 0,
            "embedding": embedding
        }],
        "model": request.model,
        "usage": {
            "prompt_tokens": len(request.input.split()),
            "total_tokens": len(request.input.split())
        }
    }

if __name__ == "__main__":
    print("🚀 Starting Mock vLLM server on http://localhost:8000")
    uvicorn.run(app, host="0.0.0.0", port=8000)