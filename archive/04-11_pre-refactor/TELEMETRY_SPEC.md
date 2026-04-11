# MTS Telemetry & Observability Spec (6-Month Horizon)

## 1. Columnar Storage (DuckDB)
We use DuckDB for its "Hyper-Time" performance. It allows us to perform analytical queries (e.g., "Average tokens/sec for GLM-5.1 in May vs June") without a heavy server.

## 2. The Schema (Pydantic V2)
Every request records:
- `ttft_ms`: Latency to first character (User Experience).
- `tpot_ms`: Latency per subsequent token (Reading Speed).
- `vram_usage_mib`: GPU memory state during inference.
- `gpu_temp_c`: Thermal health tracking.
- `context_cache_hit`: Did we reuse the Prefix Cache? (vLLM efficiency).
- `tool_calls`: Count of JSON/Function calls (Agentic reliability).

## 3. Data Maintenance
- **Weekly Aggregation:** The system can automatically summarize the week's "Saved USD" into a small report.
- **Provenance:** Every string of code generated is linked back to the model version and the timestamp.

## 4. Hardware Health Correlation
By tracking `gpu_temp_c` alongside `tps`, we can identify if the A100 is "throttling" due to dust or airflow issues over the 6-month period.
