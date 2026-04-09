from pydantic import BaseModel, Field
import duckdb
import time
import uuid
from typing import Optional

# Professional Schema for AI Telemetry
class TokenLog(BaseModel):
    request_id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    model_name: str
    timestamp: float = Field(default_factory=time.time)
    prompt_tokens: int
    completion_tokens: int
    ttft_ms: float = 0.0  # Time to First Token
    tpot_ms: float = 0.0  # Time per Output Token
    total_time_ms: float
    vram_used_mib: int = 0
    gpu_temp_c: int = 0
    cache_hit: bool = False
    cost_equivalent_usd: Optional[float] = None

class TelemetryEngine:
    def __init__(self, db_path: str = "telemetry.duckdb"):
        self.db_path = db_path
        self._init_db()

    def _init_db(self):
        with duckdb.connect(self.db_path) as conn:
            conn.execute("""
                CREATE TABLE IF NOT EXISTS token_logs (
                    request_id VARCHAR,
                    model_name VARCHAR,
                    timestamp DOUBLE,
                    prompt_tokens INTEGER,
                    completion_tokens INTEGER,
                    ttft_ms DOUBLE,
                    tpot_ms DOUBLE,
                    total_time_ms DOUBLE,
                    vram_used_mib INTEGER,
                    gpu_temp_c INTEGER,
                    cache_hit BOOLEAN,
                    cost_equivalent_usd DOUBLE
                )
            """)

    def log(self, entry: TokenLog):
        # ROI Calculation Logic
        if entry.cost_equivalent_usd is None:
            entry.cost_equivalent_usd = (entry.prompt_tokens / 1_000_000) * 3.0 + (entry.completion_tokens / 1_000_000) * 15.0
        
        with duckdb.connect(self.db_path) as conn:
            conn.execute("""
                INSERT INTO token_logs VALUES (?, ?, ?, ?, ?, ?, ?)
            """, (entry.request_id, entry.model_name, entry.timestamp, 
                  entry.prompt_tokens, entry.completion_tokens, entry.total_time_ms, entry.cost_equivalent_usd))

if __name__ == "__main__":
    engine = TelemetryEngine()
    print(f"[Telemetry] DuckDB Engine Online.")
    # Proof of Pydantic validation
    sample = TokenLog(model_name="gemma-4-31B", prompt_tokens=100, completion_tokens=50, total_time_ms=120.5)
    engine.log(sample)
