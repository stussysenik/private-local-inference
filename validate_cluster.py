import subprocess
import time
import requests
from pydantic import BaseModel, Field
import sys

class ValidationConfig(BaseModel):
    server_url: str = "http://localhost:8000/v1"
    test_model: str = "unsloth/gemma-4-31B-it-GGUF"
    min_vram_mb: int = 10000

class Validator:
    def __init__(self, config: ValidationConfig):
        self.config = config

    def run_all(self):
        print("--- MTS VALIDATION LOOP START ---")
        self.check_cuda()
        self.check_heartbeat()
        self.check_inference()
        print("--- ALL SYSTEMS GO: READY FOR INFERENCE ---")

    def check_cuda(self):
        print("[1/4] Validating CUDA Environment...", end=" ", flush=True)
        res = subprocess.run(["nvidia-smi", "--query-gpu=name", "--format=csv,noheader"], capture_output=True, text=True)
        if "A100" in res.stdout:
            print("PASSED")
        else:
            print(f"FAILED (Found: {res.stdout.strip()})")
            sys.exit(1)

    def check_heartbeat(self):
        print("[2/4] Validating Server Heartbeat...", end=" ", flush=True)
        for _ in range(10):
            try:
                if requests.get(f"{self.config.server_url}/models").status_code == 200:
                    print("PASSED")
                    return
            except:
                time.sleep(5)
        print("FAILED (Timeout)")
        sys.exit(1)

    def check_inference(self):
        print("[3/4] Validating Inference Path...", end=" ", flush=True)
        payload = {
            "model": self.config.test_model,
            "messages": [{"role": "user", "content": "Hello"}],
            "max_tokens": 1
        }
        resp = requests.post(f"{self.config.server_url}/chat/completions", json=payload)
        if resp.status_code == 200:
            print("PASSED")
        else:
            print(f"FAILED ({resp.status_code})")
            sys.exit(1)

import argparse

class ValidationConfig(BaseModel):
    server_url: str = "http://localhost:11434/v1"
    test_model: str = "gemma-4"
    min_vram_mb: int = 10000

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=11434)
    parser.add_argument("--model", type=str, default="gemma-4")
    args = parser.parse_args()

    config = ValidationConfig(
        server_url=f"http://localhost:{args.port}/v1",
        test_model=args.model
    )
    v = Validator(config)
    v.run_all()
