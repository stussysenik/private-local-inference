# 🚀 The "Claude Code Killer": Private Inference Swarm

This repository manages an indestructible, tiered AI inference swarm on a single NVIDIA A100 80GB. Orchestrated by **Elixir OTP**, it provides "Symphony-style" durable execution, nanosecond hypertime telemetry, and auto-correcting inference.

---

## 🏛️ Core Philosophy
See **[VISION.md](VISION.md)** for the "MTS-First" architectural principles:
- **The VRAM Wall is the Strategy:** 100% GPU for Speed Demons.
- **The Consultant Pattern:** Dynamic Model Paging from NVMe.
- **Sovereign Cloud:** Zero API cost, total privacy.

---

---

## 🔑 Tailscale API Access (The Sovereign Bridge)
To use this cluster in **Cursor**, **Aider**, or **OpenWebUI** from any of your devices, use these exact settings. 

> **Note:** Run `tailscale ip -4` on the server to get your actual Tailscale IP, and `tailscale status --self` to see your hostname.

### **A. Secure HTTPS Access (Recommended)**
Use Tailscale's automatic HTTPS for encrypted, secure access from any device in your tailnet.
```bash
# Enable Tailscale HTTPS serve (run once on server)
tailscale serve https / http://127.0.0.1:11434

# Get your Tailscale FQDN
tailscale serve status  # Shows: https://<hostname>.<tailnet>.ts.net/
```

- **OpenAI Base URL:** `https://<your-hostname>.<tailnet>.ts.net/v1` (get from `tailscale serve status`)
- **API Key:** `founder-mode-unlocked` (Any string works)
- **Security:** Automatic TLS certificates via Tailscale

### **B. Primary Swarm (Ollama Orchestrated)**
Use this for **High-Frequency Switching** between all models (Gemma, GLM, Kimi).
- **OpenAI Base URL:** `http://<your-tailscale-ip>:11434/v1` (get from `tailscale ip -4`)
- **API Key:** `founder-mode-unlocked` (Any string works)
- **Models:** `gemma-4`, `glm-5.1`, `kimi-k2.5`

### **C. Ultra-Fast Coding Gateway (vLLM)**
Use this for **Sub-Second Latency** on coding tasks.
- **OpenAI Base URL:** `http://<your-tailscale-ip>:8000/v1` (get from `tailscale ip -4`)
- **API Key:** `not-needed`
- **Model:** `gemma-4`

---

## 📑 Table of Contents
1. [Quick Start (Ignite the Swarm)](#1-quick-start-ignite-the-swarm)
2. [The Model Swarm (Tiers)](#2-the-model-swarm-tiers)
3. [Founder's Mode: Elixir Master Features](#3-founders-mode-elixir-master-features)
4. [Hypertime Archival & Telemetry](#4-hypertime-archival--telemetry)
5. [System Safety Caps & Memory Guard](#5-system-safety-caps--memory-guard)


---

## 3. The Model Swarm (Tiers)
The swarm is configured for high-frequency swapping with a **10-minute keep-alive**.

| Tier | Model | Context | Primary Use Case | Features |
| :--- | :--- | :--- | :--- | :--- |
| **Fast** | `gemma-4` | 256k | Daily coding, unit tests, rapid refactoring. | Native Vision, Parallel Tool Calls, Prompt Caching, Thinking Mode |
| **Deep** | `glm-5.1` | 128k | Architectural planning, deep reasoning, logic audits. |
| **Vision** | `kimi-k2.5` | 256k | Video-to-code, complex UI/UX analysis. |

---

## 4. Video-to-Code Pipeline (Kimi K2.5)
The cluster features a dedicated **Video-to-Code** workflow orchestrated by Elixir and Python. It automatically handles link downloading, frame sampling, and multimodal inference.

### **Usage (Programmatic)**
To test a video link (YouTube or direct `.mp4`):
```bash
cd session_guardian
mix swarm.video_test "https://your-video-link.com"
```

### **Kimi K2.5 Constraints**
- **Hardware:** Requires 240GB+ unified memory (managed via A100 VRAM + CPU offloading).
- **Video Optimization:** 60–90 seconds of navigation is the "sweet spot" for accuracy.
- **Resolution:** Supports up to 4K; internally downscaled to 512px frames for context efficiency.
- **Context:** 256K tokens (massive context for long frame sequences).

---

## 5. Founder's Mode: Elixir Master Features
The Elixir node (`SessionGuardian`) acts as the "Symphony" orchestrator:
- **Durable Agents:** Every agent is a GenServer snapshotting its state to disk. If the machine crashes, the agent resumes exactly where it left off.
- **Self-Correction Loop:** The system auto-detects Python/Elixir/Shell syntax errors and re-prompts the model for an instant fix.
- **Tool-Call Detection:** All "intent to act" (e.g., `call:get_weather()`) is identified and logged to the WAL for agentic traceability.

---

## 5. Hypertime Archival & Telemetry
Every conversation is recorded with nanosecond precision in a date-organized archive.

**Browsing History:**
- `mix swarm.archive list` — See available days.
- `mix swarm.archive day YYYY-MM-DD` — List sessions for a specific day.
- `mix swarm.archive show YYYY-MM-DD <id>` — Full hypertime conversation trace.

**Deep Analytics:**
- Use `python3 telemetry.py` or `julia deep_analytics.jl` to view "Core Value Density" and "Tokenomics Alpha" (Savings vs. OpenAI).

---

## 6. System Safety Caps & Memory Guard
- **Concurrency Cap:** The system enforces a **max of 8 parallel agents** to prevent VRAM leakage.
- **Backpressure:** If 28 agents are requested, Elixir queues them in safe batches of 8, protecting the A100's 80GB VRAM from exhaustion.
