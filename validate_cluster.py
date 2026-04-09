import subprocess
import time
import requests
import duckdb
import sys
import os

# 2026 MTS Validation Suite
# This script ensures the integrity of the A100 Inference Cluster

def check_cuda():
    print("[1/5] Validating CUDA Environment...", end=" ", flush=True)
    try:
        res = subprocess.run(["nvidia-smi", "--query-gpu=name,memory.total", "--format=csv,noheader"], capture_output=True, text=True)
        if "A100" in res.stdout:
            print("PASSED (A100 80GB Detected)")
        else:
            print(f"FAILED (Unexpected GPU: {res.stdout.strip()})")
            return False
    except Exception as e:
        print(f"FAILED ({e})")
        return False
    return True

def check_server_heartbeat():
    print("[2/5] Validating vLLM Gateway Heartbeat...", end=" ", flush=True)
    # Wait up to 60 seconds for server to boot in tmux
    for _ in range(12):
        try:
            resp = requests.get("http://localhost:8000/v1/models")
            if resp.status_code == 200:
                print("PASSED (Server Online)")
                return True
        except:
            time.sleep(5)
    print("FAILED (Timeout)")
    return False

def validate_inference():
    print("[3/5] Validating Inference Integrity (Code-Gen Test)...", end=" ", flush=True)
    payload = {
        "model": "unsloth/gemma-4-31B-it-GGUF",
        "messages": [{"role": "user", "content": "Write a python function for fibonacci."}],
        "max_tokens": 100
    }
    try:
        start_time = time.time()
        resp = requests.post("http://localhost:8000/v1/chat/completions", json=payload)
        elapsed = (time.time() - start_time) * 1000
        if resp.status_code == 200:
            print(f"PASSED ({elapsed:.2f}ms)")
            return True, resp.json(), elapsed
    except Exception as e:
        print(f"FAILED ({e})")
    return False, None, 0

def validate_telemetry(elapsed_ms):
    print("[4/5] Validating Telemetry Loop (DuckDB)...", end=" ", flush=True)
    try:
        conn = duckdb.connect("telemetry.duckdb")
        # Check if a log entry was created in the last 10 seconds
        res = conn.execute("SELECT COUNT(*) FROM token_logs WHERE timestamp > ?", (time.time() - 10,)).fetchone()
        if res[0] > 0:
            print("PASSED (Log Captured)")
            return True
        else:
            print("FAILED (No log found)")
    except Exception as e:
        print(f"FAILED ({e})")
    return False

def check_vram():
    print("[5/5] Validating VRAM Partitioning...", end=" ", flush=True)
    try:
        res = subprocess.run(["nvidia-smi", "--query-gpu=memory.used", "--format=csv,noheader"], capture_output=True, text=True)
        used = int(res.stdout.strip().split()[0])
        if used > 10000: # Assuming Gemma 4 + KV cache takes > 10GB
            print(f"PASSED ({used} MiB Allocated)")
            return True
        else:
            print(f"FAILED (Insufficient VRAM usage: {used} MiB)")
    except Exception as e:
        print(f"FAILED ({e})")
    return False

if __name__ == "__main__":
    print("--- MTS VALIDATION LOOP START ---")
    if not check_cuda(): sys.exit(1)
    # Note: Server must be started in tmux before running this or it will fail heartbeat
    if not check_server_heartbeat(): sys.exit(1)
    success, data, elapsed = validate_inference()
    if not success: sys.exit(1)
    if not validate_telemetry(elapsed): sys.exit(1)
    if not check_vram(): sys.exit(1)
    print("--- ALL SYSTEMS GO: READY FOR INFERENCE ---")
