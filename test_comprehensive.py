#!/usr/bin/env python3
"""
Comprehensive test suite for vLLM + FastAPI service
Tests all endpoints with various scenarios
"""

import asyncio
import aiohttp
import json
import base64
import time
from typing import Dict, Any
import logging

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

class VLLMTester:
    def __init__(self, base_url: str = "http://localhost:8080"):
        self.base_url = base_url
        self.session = None
        self.test_results = []
    
    async def __aenter__(self):
        self.session = aiohttp.ClientSession()
        return self
    
    async def __aexit__(self, exc_type, exc_val, exc_tb):
        if self.session:
            await self.session.close()
    
    async def test_health(self) -> bool:
        """Test health endpoint"""
        try:
            async with self.session.get(f"{self.base_url}/health") as response:
                if response.status == 200:
                    data = await response.json()
                    logger.info(f"✓ Health check passed: {data}")
                    return True
                else:
                    logger.error(f"✗ Health check failed: {response.status}")
                    return False
        except Exception as e:
            logger.error(f"✗ Health check error: {e}")
            return False
    
    async def test_chat_completions(self) -> bool:
        """Test chat completions endpoint"""
        try:
            payload = {
                "model": "vicuna-13b",
                "messages": [
                    {"role": "user", "content": "What is the capital of France?"}
                ],
                "max_tokens": 100,
                "temperature": 0.7
            }
            
            start_time = time.time()
            async with self.session.post(
                f"{self.base_url}/v1/chat/completions",
                json=payload
            ) as response:
                end_time = time.time()
                
                if response.status == 200:
                    data = await response.json()
                    latency = end_time - start_time
                    logger.info(f"✓ Chat completions working in {latency:.2f}s")
                    logger.info(f"  Response: {data['choices'][0]['message']['content'][:100]}...")
                    return True
                else:
                    logger.error(f"✗ Chat completions failed: {response.status}")
                    return False
        except Exception as e:
            logger.error(f"✗ Chat completions error: {e}")
            return False
    
    async def test_embeddings(self) -> bool:
        """Test embeddings endpoint"""
        try:
            payload = {
                "model": "text-embedding-ada-003",
                "input": "Hello world, this is a test sentence."
            }
            
            async with self.session.post(
                f"{self.base_url}/v1/embeddings",
                json=payload
            ) as response:
                if response.status == 200:
                    data = await response.json()
                    embedding = data['data'][0]['embedding']
                    logger.info(f"✓ Embeddings working: {len(embedding)} dimensions")
                    return True
                else:
                    logger.error(f"✗ Embeddings failed: {response.status}")
                    return False
        except Exception as e:
            logger.error(f"✗ Embeddings error: {e}")
            return False
    
    async def test_models_list(self) -> bool:
        """Test models list endpoint"""
        try:
            async with self.session.get(f"{self.base_url}/v1/models") as response:
                if response.status == 200:
                    data = await response.json()
                    models = data.get('data', [])
                    logger.info(f"✓ Models list working: {len(models)} models available")
                    for model in models[:3]:  # Show first 3 models
                        logger.info(f"  - {model['id']}")
                    return True
                else:
                    logger.error(f"✗ Models list failed: {response.status}")
                    return False
        except Exception as e:
            logger.error(f"✗ Models list error: {e}")
            return False
    
    async def test_streaming(self) -> bool:
        """Test streaming chat completions"""
        try:
            payload = {
                "model": "vicuna-13b",
                "messages": [
                    {"role": "user", "content": "Count from 1 to 5"}
                ],
                "max_tokens": 50,
                "stream": True
            }
            
            async with self.session.post(
                f"{self.base_url}/v1/chat/completions",
                json=payload
            ) as response:
                if response.status == 200:
                    logger.info("✓ Streaming endpoint accessible")
                    return True
                else:
                    logger.error(f"✗ Streaming failed: {response.status}")
                    return False
        except Exception as e:
            logger.error(f"✗ Streaming error: {e}")
            return False
    
    async def test_function_calling(self) -> bool:
        """Test function calling endpoint"""
        try:
            payload = {
                "model": "vicuna-13b",
                "messages": [
                    {"role": "user", "content": "What's the weather in Paris?"}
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
                ],
                "max_tokens": 100
            }
            
            async with self.session.post(
                f"{self.base_url}/v1/function_calling",
                json=payload
            ) as response:
                if response.status == 200:
                    logger.info("✓ Function calling endpoint working")
                    return True
                else:
                    logger.error(f"✗ Function calling failed: {response.status}")
                    return False
        except Exception as e:
            logger.error(f"✗ Function calling error: {e}")
            return False
    
    async def run_all_tests(self) -> Dict[str, bool]:
        """Run all tests and return results"""
        tests = {
            "health": self.test_health,
            "chat_completions": self.test_chat_completions,
            "embeddings": self.test_embeddings,
            "models_list": self.test_models_list,
            "streaming": self.test_streaming,
            "function_calling": self.test_function_calling
        }
        
        results = {}
        for test_name, test_func in tests.items():
            logger.info(f"Running test: {test_name}")
            results[test_name] = await test_func()
            await asyncio.sleep(0.5)  # Small delay between tests
        
        return results

async def main():
    """Main test runner"""
    print("🚀 Starting vLLM + FastAPI comprehensive tests...")
    
    async with VLLMTester() as tester:
        results = await tester.run_all_tests()
        
        # Print summary
        print("\n📊 Test Results Summary:")
        print("-" * 40)
        passed = 0
        for test_name, success in results.items():
            status = "✅ PASS" if success else "❌ FAIL"
            print(f"{test_name:20} {status}")
            if success:
                passed += 1
        
        print(f"\nOverall: {passed}/{len(results)} tests passed")
        
        if passed == len(results):
            print("🎉 All tests passed! Your vLLM + FastAPI service is ready.")
        else:
            print("⚠️  Some tests failed. Check the logs above.")

if __name__ == "__main__":
    asyncio.run(main())