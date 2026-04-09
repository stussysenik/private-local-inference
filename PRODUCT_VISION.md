# Product Vision: Founder's Mode Inference Cluster

## 1. The "Founder's Dashboard" (Semantic Intent)
Instead of just tracking tokens, we track **Value Density**.
- **Semantic Prompt Analysis:** Categorize every request into `high_value` (architecture, strategy), `low_value` (debugging syntax), and `distraction`.
- **High-Frequency Switching:** Optimized VRAM partitioning (40% vLLM / 60% Ollama) for zero-latency model swapping.

## 2. Semantic Prompt Analysis Engine
- **Intent Tagging:** Using a fast embedding model (or Gemma 4) to tag prompts with `intent_cluster`.
- **Complexity Scoring:** Real-time calculation of prompt-to-completion ratio to identify "Lazy Prompting" vs. "High-Context Engineering".

## 3. SessionGuardian (Symphony-Style Durable Execution)
- **Fault-Tolerance & Auto-Healing:** We went *all in* on Elixir. The cluster uses an OTP DynamicSupervisor (`SessionGuardian`) to manage every inference session. If a session crashes, the supervisor restarts it instantly.
- **Indestructible Agents:** Every agent is an Elixir `GenServer` that stores its full lifecycle state (`idle` -> `planning` -> `executing`) in a durable binary snapshot. If the server dies, the agent resumes exactly where it left off.
- **Perfect Retraceability:** Every tool call and model inference is appended to a Write-Ahead Log (WAL). If the system dies, you lose exactly zero context. You can retrace a session millimeter by millimeter.

## 4. Unconventional Telemetry (Entropy & Pressure)
- **KV Cache Pressure Monitoring:** Real-time tracking of how close the session is to the model's "Context Wall" (e.g., 128k for GLM). Alerts are triggered at 80% capacity to suggest context pruning.
- **Hallucination Detection (Entropy Proxy):** Monitors token repetition and response variance. If the "Unique Word Ratio" drops below 0.3, the system flags a potential hallucination streak.
- **Tokenomics Audit:** Using Julia's high-performance math to verify cost savings and VRAM decay rates over long-running sessions.

## 5. Product Ideas
- **Helper Tool Auto-Generation:** The data-driven telemetry looks for repetitive loops (e.g., "You've been doing 'refactoring' 6 times today") and suggests creating a helper tool to automate it.
- **Local "Aider" on Steroids:** A system that uses the telemetry to switch models automatically based on the detected complexity of the task.
- **Privacy-First BI:** Exporting Parquet files from DuckDB to a local Julia/Streamlit dashboard for full "Founder's Mode" visibility without leaking usage patterns to the cloud.

## 6. Safe Parallelism (The Memory Guard)
- **System Safety Cap:** The swarm enforces a hard cap of 8 parallel agents. This prevents "VRAM Sprawl" and ensures the A100's 80GB is used efficiently without leaking memory.
- **Backpressure via Elixir:** Using `Task.async_stream`, the system naturally manages backpressure. If you request 28 agents, Elixir queues them and processes them in safe batches of 8, keeping the system responsive.

## 7. Tool-Ready Observation
- **Tool-Call Detection:** The inference pipeline now automatically scans responses for tool-call patterns (`tool_name(args)` or `<call:name>`). 
- **Agentic Traceability:** These detected calls are logged to the WAL, allowing you to retrace not just what the model *said*, but what it *tried to do*.

