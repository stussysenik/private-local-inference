# Strategic Roadmap (April 2026+)

## Phase 1: The Core Gateway (COMPLETED)
- [x] Provision A100 80GB + 1TB NVMe.
- [x] Secure SOTA Models (GLM-5.1, Gemma 4, Kimi K2.5).
- [x] Establish `uv` + `vLLM` high-throughput engine.
- [x] Solve the HuggingFace "9MB Pointer" corruption issue.

## Phase 2: Telemetry & Observability (CURRENT)
- [x] Integrate **DuckDB** for hyper-time token tracking.
- [ ] Build the Elixir/Phoenix LiveView Dashboard for real-time visualization.
- [ ] Implement A/B testing router (automatically send prompts to Gemma 4 vs DeepSeek Math V2 based on AST analysis).

## Phase 3: Extreme Performance (Upcoming)
- [ ] **Rust Proxy:** Rewrite the Python API routing layer in Rust for microsecond latency.
- [ ] **Zig Custom Kernels:** For highly specific Graphics/CV tasks, implement custom CUDA kernels in Zig to bypass Python overhead during tensor processing.
- [ ] **Swarm Memory:** Implement a shared KV-cache across different LoRA adapters so the Swarm agents don't re-compute the codebase context.

## Phase 4: Full Autonomy
- [ ] Deploy OpenCode / Pi Agent for headless execution.
- [ ] 24/7 background worker: The A100 runs Kimi K2.5 / GLM-5.1 overnight to preemptively refactor technical debt based on the day's commits.
