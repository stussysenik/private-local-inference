# VISION: The "Claude Code Killer"

## The Core Philosophy
This system is built by and for a **Member of Technical Staff (MTS)**. It rejects the SaaS API dependency model ($400/mo API bills) in favor of a **Private, Sovereign AI Cloud**. The goal is absolute freedom: zero rate limits, total data privacy, and the ability to harness the exact model needed for the exact task.

## Why This Works (The Architecture)
We are leveraging an **NVIDIA A100 80GB**. 
1. **The VRAM Wall is the Strategy:** Instead of trying to cram a 200GB model into 80GB of VRAM for slow chat, we use the VRAM for **Speed Demons** (Gemma 4, Qwen 3.6) at 100% capacity. 
2. **The "Consultant" Pattern:** Massive MoE models (GLM-5.1, Kimi K2.5) are kept on the 1TB NVMe. They are paged into System RAM only when the fast models hit a complexity wall (e.g., deep spatial reasoning, video-to-code).
3. **vLLM as the OS:** vLLM handles PagedAttention 2.0, meaning context windows up to 1M tokens are memory-mapped efficiently, completely eliminating the "context full" errors of older pipelines.

## Provenance & Hyper-Time Data
To achieve true optimization, we must track the exact cost, latency, and throughput of *every single token*. 
- **The Tool:** **DuckDB**. It is an embedded, columnar database. It is incredibly fast, requires zero server setup, and queries millions of token logs in milliseconds.
- **The Goal:** You will know exactly how much a specific refactoring cost in terms of compute-seconds, and which model tier handled it most efficiently.
