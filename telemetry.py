import duckdb
import time
import uuid

# Minimal, hyper-fast columnar database for token telemetry
DB_PATH = "telemetry.duckdb"

def init_db():
    conn = duckdb.connect(DB_PATH)
    conn.execute("""
        CREATE TABLE IF NOT EXISTS token_logs (
            request_id VARCHAR,
            model_name VARCHAR,
            timestamp DOUBLE,
            prompt_tokens INTEGER,
            completion_tokens INTEGER,
            total_time_ms DOUBLE,
            cost_equivalent_usd DOUBLE
        )
    """)
    conn.close()

def log_request(model_name: str, prompt_tokens: int, completion_tokens: int, time_ms: float):
    # Calculate estimated equivalent cost if we were using Anthropic/OpenAI
    # Example: $3 per 1M input, $15 per 1M output
    cost_est = (prompt_tokens / 1_000_000) * 3.0 + (completion_tokens / 1_000_000) * 15.0
    
    conn = duckdb.connect(DB_PATH)
    conn.execute("""
        INSERT INTO token_logs VALUES (?, ?, ?, ?, ?, ?, ?)
    """, (str(uuid.uuid4()), model_name, time.time(), prompt_tokens, completion_tokens, time_ms, cost_est))
    conn.close()

if __name__ == "__main__":
    init_db()
    print("[Telemetry] DuckDB initialized at telemetry.duckdb")
    # Example log
    log_request("gemma-4-31B", 1500, 450, 850.5)
    
    conn = duckdb.connect(DB_PATH)
    print("\n[Telemetry] Current Hyper-Time Data:")
    print(conn.execute("SELECT model_name, SUM(total_time_ms) as total_ms, SUM(cost_equivalent_usd) as saved_usd FROM token_logs GROUP BY model_name").df())
    conn.close()
