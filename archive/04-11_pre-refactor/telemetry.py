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
    word_count: int = 0 # New: Simple volume metric
    ttft_ms: float = 0.0
    tpot_ms: float = 0.0
    total_time_ms: float
    vram_used_mib: int = 0
    gpu_temp_c: int = 0
    cache_hit: bool = False
    user_id: Optional[str] = "default_user"
    session_id: Optional[str] = None
    task_type: Optional[str] = "general"
    semantic_intent: Optional[str] = None
    complexity_score: float = 0.0
    context_switch_ms: float = 0.0 # New: Track the cost of model swapping
    # Data-Driven Personality Fields
    proactive_insight: Optional[str] = None # e.g., 'You've been refactoring a lot lately'
    core_value_score: float = 0.0 # Calculated value density
    cost_equivalent_usd: Optional[float] = None

class TelemetryEngine:
    def __init__(self, db_path: str = "telemetry.duckdb"):
        self.db_path = db_path
        self._init_db()

    def _init_db(self):
        with duckdb.connect(self.db_path) as conn:
            # Drop for schema migration to 20 columns
            conn.execute("DROP TABLE IF EXISTS token_logs")
            conn.execute("""
                CREATE TABLE token_logs (
                    request_id VARCHAR,
                    model_name VARCHAR,
                    timestamp DOUBLE,
                    prompt_tokens INTEGER,
                    completion_tokens INTEGER,
                    word_count INTEGER,
                    ttft_ms DOUBLE,
                    tpot_ms DOUBLE,
                    total_time_ms DOUBLE,
                    vram_used_mib INTEGER,
                    gpu_temp_c INTEGER,
                    cache_hit BOOLEAN,
                    user_id VARCHAR,
                    session_id VARCHAR,
                    task_type VARCHAR,
                    semantic_intent VARCHAR,
                    complexity_score DOUBLE,
                    proactive_insight VARCHAR,
                    core_value_score DOUBLE,
                    cost_equivalent_usd DOUBLE
                )
            """)

    def log(self, entry: TokenLog):
        # Data-Driven Insights Logic
        if entry.word_count == 0 and entry.completion_tokens > 0:
            entry.word_count = int(entry.completion_tokens * 0.75) # Approximation
        
        # Value Density: (Complexity * Tokens) / Latency
        entry.core_value_score = (entry.complexity_score * (entry.prompt_tokens + entry.completion_tokens)) / (entry.total_time_ms + 1)

        if entry.cost_equivalent_usd is None:
            entry.cost_equivalent_usd = (entry.prompt_tokens / 1_000_000) * 3.0 + (entry.completion_tokens / 1_000_000) * 15.0
        
        with duckdb.connect(self.db_path) as conn:
            conn.execute("""
                INSERT INTO token_logs VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, (
                entry.request_id, entry.model_name, entry.timestamp, 
                entry.prompt_tokens, entry.completion_tokens, entry.word_count,
                entry.ttft_ms, entry.tpot_ms, entry.total_time_ms, 
                entry.vram_used_mib, entry.gpu_temp_c, 
                entry.cache_hit, entry.user_id, entry.session_id, 
                entry.task_type, entry.semantic_intent, entry.complexity_score,
                entry.proactive_insight, entry.core_value_score, entry.cost_equivalent_usd
            ))

    def detect_patterns(self):
        """Founder's Mode: Proactive pattern detection."""
        with duckdb.connect(self.db_path) as conn:
            res = conn.execute("""
                SELECT semantic_intent, COUNT(*) as cnt 
                FROM token_logs 
                WHERE timestamp > ? AND semantic_intent IS NOT NULL
                GROUP BY semantic_intent 
                ORDER BY cnt DESC LIMIT 1
            """, [time.time() - 86400]).fetchone()
            
            if res and res[1] > 5:
                return f"Founder's Note: You've been doing a lot of '{res[0]}' lately ({res[1]} times). You could create a helper tool to optimize it or automate it to save VRAM and time."
            return "Founder's Mode: System nominal. Data density is increasing."

    def get_summary_stats(self):
        """Returns product-minded usage analytics."""
        with duckdb.connect(self.db_path) as conn:
            return conn.execute("""
                SELECT 
                    model_name, 
                    COUNT(*) as total_requests,
                    SUM(prompt_tokens + completion_tokens) as total_tokens,
                    AVG(total_time_ms) as avg_latency_ms,
                    SUM(cost_equivalent_usd) as total_savings_usd
                FROM token_logs 
                GROUP BY model_name
            """).df()

    def export_data(self, format: str = "parquet", filename: str = "telemetry_export"):
        """Exports usage data for external product analysis."""
        path = f"{filename}.{format}"
        with duckdb.connect(self.db_path) as conn:
            if format == "parquet":
                conn.execute(f"COPY token_logs TO '{path}' (FORMAT PARQUET)")
            elif format == "csv":
                conn.execute(f"COPY token_logs TO '{path}' (HEADER, DELIMITER ',')")
            print(f"[Telemetry] Exported to {path}")

if __name__ == "__main__":
    engine = TelemetryEngine()
    print(f"[Telemetry] DuckDB Engine Online.")
    # Proof of Pydantic validation
    sample = TokenLog(model_name="gemma-4-31B", prompt_tokens=100, completion_tokens=50, total_time_ms=120.5)
    engine.log(sample)
