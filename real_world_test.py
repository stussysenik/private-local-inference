import requests
import time
from telemetry import TelemetryEngine, TokenLog
import pandas as pd
import duckdb

# MTS Real-World Benchmark: SWE Workflow Simulation
# This script tests the 'Thinking' version of models and logs hyper-time data.

def test_workflow():
    engine = TelemetryEngine()
    
    print("--- REAL-WORLD SWE WORKFLOW TEST ---")
    
    # Task 1: Coding with Gemma 4 (The Speed Demon)
    print("\n[TASK 1] Fast Code-Gen (Gemma 4 Thinking version)...")
    prompt = "Write a high-performance CUDA kernel for matrix multiplication."
    
    start = time.time()
    resp = requests.post("http://localhost:11434/api/generate", 
                         json={"model": "gemma-4", "prompt": prompt, "stream": False})
    elapsed = (time.time() - start) * 1000
    
    if resp.status_code == 200:
        data = resp.json()
        print(f"SUCCESS: Generated {len(data['response'])} characters.")
        print(f"THROUGHPUT: {data['eval_count'] / (data['eval_duration']/1e9):.2f} tokens/s")
        
        # Log to Hyper-Time Telemetry
        log = TokenLog(
            model_name="gemma-4-it",
            prompt_tokens=data['prompt_eval_count'],
            completion_tokens=data['eval_count'],
            total_time_ms=elapsed
        )
        engine.log(log)
    
    # Task 2: Architecture with GLM-5.1
    print("\n[TASK 2] Deep Reasoning Check (GLM-5.1)...")
    print("(Simulating call to heavy model...)")
    # In practice, you would run: ollama run glm-5.1 "Design a distributed telemetry system"
    
    # Final Analytics Report
    print("\n--- MTS ROI REPORT (DuckDB) ---")
    with duckdb.connect("telemetry.duckdb") as conn:
        df = conn.execute("SELECT model_name, COUNT(*) as calls, SUM(cost_equivalent_usd) as total_saved FROM token_logs GROUP BY model_name").df()
        print(df)

if __name__ == "__main__":
    test_workflow()
