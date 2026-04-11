# Research Agent Implementation Spec (April 2026)

## Overview
This cluster is designed to act as the "Cognitive Engine" for autonomous research agents (e.g., OpenCode, Pi Agent). By leveraging the A100's 80GB VRAM, we can run agentic loops that require massive context and real-time tool-calling.

## 1. Agent-vLLM Connectivity
All agents should connect via the **OpenAI-Compatible API Endpoint**:
- **Base URL:** `http://<tailscale-ip>:8000/v1`
- **Key:** `sk-local-inference` (Dummy key for local bypass)

## 2. Research-Specific Model Selection
| Task Phase | Recommended Model | Benefit |
| :--- | :--- | :--- |
| **Broad Discovery** | Qwen 3.6 Plus | 1M Context window for multi-source ingestion. |
| **Deep Reasoning** | GLM-5.1 (UD-IQ1_M) | High-horizon autonomy (handles 600+ tool calls). |
| **Code Implementation** | Gemma 4 (31B) | Highest SWE-bench scores for 30B class. |
| **UI/UX Research** | Kimi K2.5 | Native multimodal (analyzes video recordings/UX). |

## 3. The "Tool-Calling" Loop (Validation)
Agents rely on JSON-formatted tool calls. Our **`validate_cluster.py`** includes a check for this:
```python
# Validation: Tool-Calling Integrity
# Model: Gemma 4 / MiMo-V2
# Prompt: "What is the weather? [JSON format]"
# Expectation: Valid JSON response without preamble.
```

## 4. Autonomous Persistence
For long-term research tasks:
1. Start the agent in a `tmux` session on your local device.
2. Point it at the A100 `startup.sh` gateway.
3. The A100 handles the heavy compute; the local device handles the file-system state.
4. **DuckDB Telemetry** will track the "Thinking Cost" vs "Success Rate" of the research agent.
