#!/usr/bin/env python3
"""
Quick validation script to verify the vLLM + FastAPI setup
Run this after starting both services to ensure everything is working
"""

import requests
import json
import sys
import time
from typing import Dict, Any

def test_endpoint(url: str, method: str = "GET", data: Dict = None, timeout: int = 10) -> Dict:
    """Test an endpoint and return results"""
    try:
        if method.upper() == "GET":
            response = requests.get(url, timeout=timeout)
        elif method.upper() == "POST":
            response = requests.post(url, json=data, timeout=timeout)
        else:
            raise ValueError(f"Unsupported method: {method}")
        
        return {
            "success": response.status_code == 200,
            "status_code": response.status_code,
            "response": response.json() if response.content else None
        }
    except Exception as e:
        return {
            "success": False,
            "error": str(e),
            "status_code": 0
        }

def main():
    print("🔍 Validating vLLM + FastAPI setup...")
    print("=" * 50)
    
    # Configuration
    fastapi_url = "http://localhost:8080"
    vllm_url = "http://localhost:8000"
    
    # Test 1: Health check
    print("1. Testing FastAPI health endpoint...")
    result = test_endpoint(f"{fastapi_url}/health")
    if result["success"]:
        print("   ✅ FastAPI is healthy")
    else:
        print(f"   ❌ FastAPI health check failed: {result.get('error', 'Unknown error')}")
        return False
    
    # Test 2: vLLM health check
    print("2. Testing vLLM health endpoint...")
    result = test_endpoint(f"{vllm_url}/health")
    if result["success"]:
        print("   ✅ vLLM is healthy")
    else:
        print(f"   ⚠️  vLLM health check failed: {result.get('error', 'Unknown error')}")
        print("   This is expected if vLLM is still starting up")
    
    # Test 3: Models list
    print("3. Testing models endpoint...")
    result = test_endpoint(f"{fastapi_url}/v1/models")
    if result["success"] and result["response"]:
        models = result["response"].get('data', [])
        print(f"   ✅ Found {len(models)} models available")
        for model in models[:3]:  # Show first 3 models
            print(f"      - {model['id']}")
    else:
        print(f"   ❌ Models endpoint failed: {result.get('error', 'Unknown error')}")
        return False
    
    # Test 4: Simple chat completion
    print("4. Testing chat completions...")
    test_data = {
        "model": "vicuna-13b",
        "messages": [
            {"role": "user", "content": "Say 'Hello, World!' and nothing else"}
        ],
        "max_tokens": 50,
        "temperature": 0.1
    }
    
    result = test_endpoint(f"{fastapi_url}/v1/chat/completions", "POST", test_data)
    if result["success"] and result["response"]:
        try:
            response_text = result["response"]['choices'][0]['message']['content']
            print(f"   ✅ Chat completion working")
            print(f"   Response: {response_text.strip()[:100]}...")
        except (KeyError, IndexError) as e:
            print(f"   ❌ Chat completion response format error: {e}")
            return False
    else:
        print(f"   ❌ Chat completion failed: {result.get('error', 'Unknown error')}")
        return False
    
    # Test 5: Embeddings
    print("5. Testing embeddings...")
    test_data = {
        "model": "text-embedding-ada-003",
        "input": "Hello world"
    }
    
    result = test_endpoint(f"{fastapi_url}/v1/embeddings", "POST", test_data)
    if result["success"] and result["response"]:
        try:
            embedding = result["response"]['data'][0]['embedding']
            print(f"   ✅ Embeddings working: {len(embedding)} dimensions")
        except (KeyError, IndexError) as e:
            print(f"   ❌ Embeddings response format error: {e}")
            return False
    else:
        print(f"   ❌ Embeddings failed: {result.get('error', 'Unknown error')}")
        return False
    
    print("\n" + "=" * 50)
    print("🎉 All validation tests passed!")
    print("✅ Your vLLM + FastAPI service is working correctly")
    print("\nNext steps:")
    print("- Try the comprehensive test: python test_comprehensive.py")
    print("- Test with your own prompts and use cases")
    print("- Configure production settings as needed")
    
    return True

if __name__ == "__main__":
    try:
        success = main()
        sys.exit(0 if success else 1)
    except KeyboardInterrupt:
        print("\n❌ Validation interrupted by user")
        sys.exit(1)
    except Exception as e:
        print(f"\n❌ Validation failed with error: {e}")
        sys.exit(1)