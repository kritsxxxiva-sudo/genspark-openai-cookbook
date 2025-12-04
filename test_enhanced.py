#!/usr/bin/env python3
"""
Comprehensive test suite for vLLM + FastAPI service
Following OpenAI Cookbook testing patterns
"""

import asyncio
import base64
import json
import os
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from typing import Dict, Any, List
import aiohttp
import requests
from tenacity import retry, stop_after_attempt, wait_exponential
import logging

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

class VLLMServiceTester:
    """Comprehensive tester for vLLM FastAPI service"""
    
    def __init__(self, base_url: str = "http://localhost:8080", api_key: str = "sk-local-test"):
        self.base_url = base_url.rstrip("/")
        self.api_key = api_key
        self.session = None
        self.results = []
        
    async def __aenter__(self):
        self.session = aiohttp.ClientSession(
            headers={"Authorization": f"Bearer {self.api_key}"}
        )
        return self
        
    async def __aexit__(self, exc_type, exc_val, exc_tb):
        if self.session:
            await self.session.close()
    
    @retry(stop=stop_after_attempt(3), wait=wait_exponential(multiplier=1, min=2, max=10))
    async def health_check(self) -> bool:
        """Test health endpoint"""
        try:
            async with self.session.get(f"{self.base_url}/health") as resp:
                if resp.status == 200:
                    data = await resp.json()
                    logger.info(f"✓ Health check: {data}")
                    return True
                else:
                    logger.error(f"✗ Health check failed: {resp.status}")
                    return False
        except Exception as e:
            logger.error(f"✗ Health check error: {e}")
            return False
    
    @retry(stop=stop_after_attempt(3), wait=wait_exponential(multiplier=1, min=2, max=10))
    async def test_chat_completions(self) -> Dict[str, Any]:
        """Test chat completions endpoint"""
        start_time = time.time()
        
        test_cases = [
            {
                "name": "basic_chat",
                "payload": {
                    "model": "vicuna-13b",
                    "messages": [
                        {"role": "user", "content": "What is 2+2?"}
                    ],
                    "max_tokens": 50
                }
            },
            {
                "name": "system_message",
                "payload": {
                    "model": "vicuna-13b",
                    "messages": [
                        {"role": "system", "content": "You are a helpful assistant."},
                        {"role": "user", "content": "What is the capital of France?"}
                    ],
                    "max_tokens": 50
                }
            },
            {
                "name": "temperature_test",
                "payload": {
                    "model": "vicuna-13b",
                    "messages": [
                        {"role": "user", "content": "Write a haiku about coding"}
                    ],
                    "temperature": 0.1,
                    "max_tokens": 100
                }
            }
        ]
        
        results = []
        for test_case in test_cases:
            try:
                async with self.session.post(
                    f"{self.base_url}/v1/chat/completions",
                    json=test_case["payload"]
                ) as resp:
                    if resp.status == 200:
                        data = await resp.json()
                        results.append({
                            "test": test_case["name"],
                            "status": "passed",
                            "response": data["choices"][0]["message"]["content"][:100] + "..."
                        })
                    else:
                        results.append({
                            "test": test_case["name"],
                            "status": "failed",
                            "error": f"HTTP {resp.status}"
                        })
            except Exception as e:
                results.append({
                    "test": test_case["name"],
                    "status": "failed",
                    "error": str(e)
                })
        
        elapsed = time.time() - start_time
        logger.info(f"✓ Chat completions tests completed in {elapsed:.2f}s")
        return {"tests": results, "elapsed_time": elapsed}
    
    @retry(stop=stop_after_attempt(3), wait=wait_exponential(multiplier=1, min=2, max=10))
    async def test_embeddings(self) -> Dict[str, Any]:
        """Test embeddings endpoint"""
        start_time = time.time()
        
        test_cases = [
            {
                "name": "single_text",
                "payload": {
                    "model": "text-embedding-ada-003",
                    "input": "Hello world"
                }
            },
            {
                "name": "longer_text",
                "payload": {
                    "model": "text-embedding-ada-003",
                    "input": "The quick brown fox jumps over the lazy dog. This is a longer text for testing embeddings."
                }
            }
        ]
        
        results = []
        for test_case in test_cases:
            try:
                async with self.session.post(
                    f"{self.base_url}/v1/embeddings",
                    json=test_case["payload"]
                ) as resp:
                    if resp.status == 200:
                        data = await resp.json()
                        embedding = data["data"][0]["embedding"]
                        results.append({
                            "test": test_case["name"],
                            "status": "passed",
                            "embedding_length": len(embedding),
                            "first_5_values": embedding[:5]
                        })
                    else:
                        results.append({
                            "test": test_case["name"],
                            "status": "failed",
                            "error": f"HTTP {resp.status}"
                        })
            except Exception as e:
                results.append({
                    "test": test_case["name"],
                    "status": "failed",
                    "error": str(e)
                })
        
        elapsed = time.time() - start_time
        logger.info(f"✓ Embeddings tests completed in {elapsed:.2f}s")
        return {"tests": results, "elapsed_time": elapsed}
    
    async def test_vision(self) -> Dict[str, Any]:
        """Test vision analysis endpoint"""
        start_time = time.time()
        
        # Create a small test image (1x1 pixel red)
        test_image_b64 = base64.b64encode(b'\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR\x00\x00\x00\x01\x00\x00\x00\x01\x08\x02\x00\x00\x00\x90wS\xde\x00\x00\x00\x0cIDATx\x9cc\xf8\xcf\xc0\x00\x00\x03\xe5\x00\x01\x84\x8d\xf6\x00\x00\x00\x00IEND\xaeB`\x82').decode()
        
        payload = {
            "prompt": "Describe this image",
            "image_b64": test_image_b64,
            "model": "gpt-4o"
        }
        
        try:
            async with self.session.post(
                f"{self.base_url}/v1/vision",
                json=payload
            ) as resp:
                if resp.status == 200:
                    data = await resp.json()
                    result = {
                        "status": "passed",
                        "description": data["choices"][0]["message"]["content"][:100] + "..."
                    }
                else:
                    result = {
                        "status": "failed",
                        "error": f"HTTP {resp.status}"
                    }
        except Exception as e:
            result = {
                "status": "failed",
                "error": str(e)
            }
        
        elapsed = time.time() - start_time
        logger.info(f"✓ Vision test completed in {elapsed:.2f}s")
        return {"test": result, "elapsed_time": elapsed}
    
    async def test_function_calling(self) -> Dict[str, Any]:
        """Test function calling endpoint"""
        start_time = time.time()
        
        tools = [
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
        
        payload = {
            "model": "vicuna-13b",
            "messages": [
                {"role": "user", "content": "What's the weather in Paris?"}
            ],
            "tools": tools
        }
        
        try:
            async with self.session.post(
                f"{self.base_url}/v1/function_calling",
                json=payload
            ) as resp:
                if resp.status == 200:
                    data = await resp.json()
                    result = {
                        "status": "passed",
                        "function_call": data["choices"][0].get("message", {}).get("tool_calls", [])
                    }
                else:
                    result = {
                        "status": "failed",
                        "error": f"HTTP {resp.status}"
                    }
        except Exception as e:
            result = {
                "status": "failed",
                "error": str(e)
            }
        
        elapsed = time.time() - start_time
        logger.info(f"✓ Function calling test completed in {elapsed:.2f}s")
        return {"test": result, "elapsed_time": elapsed}
    
    async def test_models_list(self) -> Dict[str, Any]:
        """Test models list endpoint"""
        start_time = time.time()
        
        try:
            async with self.session.get(f"{self.base_url}/v1/models") as resp:
                if resp.status == 200:
                    data = await resp.json()
                    result = {
                        "status": "passed",
                        "models_count": len(data.get("data", [])),
                        "models": [m["id"] for m in data.get("data", [])]
                    }
                else:
                    result = {
                        "status": "failed",
                        "error": f"HTTP {resp.status}"
                    }
        except Exception as e:
            result = {
                "status": "failed",
                "error": str(e)
            }
        
        elapsed = time.time() - start_time
        logger.info(f"✓ Models list test completed in {elapsed:.2f}s")
        return {"test": result, "elapsed_time": elapsed}
    
    async def test_rate_limiting(self) -> Dict[str, Any]:
        """Test rate limiting functionality"""
        start_time = time.time()
        
        # Create multiple rapid requests
        tasks = []
        for i in range(10):
            payload = {
                "model": "vicuna-13b",
                "messages": [{"role": "user", "content": f"Test {i}"}],
                "max_tokens": 10
            }
            tasks.append(self.session.post(
                f"{self.base_url}/v1/chat/completions",
                json=payload
            ))
        
        responses = await asyncio.gather(*tasks, return_exceptions=True)
        
        status_codes = []
        for resp in responses:
            if isinstance(resp, Exception):
                status_codes.append("error")
            else:
                status_codes.append(resp.status)
        
        result = {
            "status": "completed",
            "total_requests": len(tasks),
            "status_codes": status_codes,
            "rate_limited": 429 in status_codes
        }
        
        elapsed = time.time() - start_time
        logger.info(f"✓ Rate limiting test completed in {elapsed:.2f}s")
        return {"test": result, "elapsed_time": elapsed}
    
    async def test_parallel_requests(self) -> Dict[str, Any]:
        """Test parallel request handling"""
        start_time = time.time()
        
        async def single_request(i):
            payload = {
                "model": "vicuna-13b",
                "messages": [{"role": "user", "content": f"Parallel test {i}"}],
                "max_tokens": 20
            }
            try:
                async with self.session.post(
                    f"{self.base_url}/v1/chat/completions",
                    json=payload
                ) as resp:
                    if resp.status == 200:
                        data = await resp.json()
                        return {"success": True, "response": data["choices"][0]["message"]["content"]}
                    else:
                        return {"success": False, "error": f"HTTP {resp.status}"}
            except Exception as e:
                return {"success": False, "error": str(e)}
        
        # Launch 20 parallel requests
        tasks = [single_request(i) for i in range(20)]
        results = await asyncio.gather(*tasks)
        
        successes = sum(1 for r in results if r.get("success"))
        failures = len(results) - successes
        
        result = {
            "total_requests": len(results),
            "successful": successes,
            "failed": failures,
            "success_rate": successes / len(results) * 100
        }
        
        elapsed = time.time() - start_time
        logger.info(f"✓ Parallel requests test completed in {elapsed:.2f}s")
        return {"test": result, "elapsed_time": elapsed}
    
    async def run_all_tests(self) -> Dict[str, Any]:
        """Run all tests and generate report"""
        logger.info("🚀 Starting comprehensive test suite...")
        
        tests = [
            ("health_check", self.health_check),
            ("chat_completions", self.test_chat_completions),
            ("embeddings", self.test_embeddings),
            ("vision", self.test_vision),
            ("function_calling", self.test_function_calling),
            ("models_list", self.test_models_list),
            ("rate_limiting", self.test_rate_limiting),
            ("parallel_requests", self.test_parallel_requests)
        ]
        
        results = {}
        total_start = time.time()
        
        for test_name, test_func in tests:
            try:
                logger.info(f"Running {test_name}...")
                result = await test_func()
                results[test_name] = result
                logger.info(f"✓ {test_name} completed")
            except Exception as e:
                logger.error(f"✗ {test_name} failed: {e}")
                results[test_name] = {"error": str(e), "status": "failed"}
        
        total_elapsed = time.time() - total_start
        
        # Generate summary
        summary = {
            "total_tests": len(tests),
            "completed": len([r for r in results.values() if "error" not in r]),
            "failed": len([r for r in results.values() if "error" in r]),
            "total_time": total_elapsed
        }
        
        return {
            "summary": summary,
            "results": results,
            "timestamp": time.time()
        }

async def main():
    """Main test runner"""
    tester = VLLMServiceTester()
    
    async with tester:
        report = await tester.run_all_tests()
        
        # Print summary
        print("\n" + "="*60)
        print("🎯 COMPREHENSIVE TEST REPORT")
        print("="*60)
        print(f"Total Tests: {report['summary']['total_tests']}")
        print(f"Completed: {report['summary']['completed']}")
        print(f"Failed: {report['summary']['failed']}")
        print(f"Total Time: {report['summary']['total_time']:.2f}s")
        print("="*60)
        
        # Save report
        with open("test_report.json", "w") as f:
            json.dump(report, f, indent=2)
        
        print("\n📊 Detailed report saved to test_report.json")
        
        return report

if __name__ == "__main__":
    result = asyncio.run(main())
    
    # Exit with error code if tests failed
    if result['summary']['failed'] > 0:
        sys.exit(1)
    else:
        sys.exit(0)