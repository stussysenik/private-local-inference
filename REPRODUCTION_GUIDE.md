# 🛠️ Reproduction & Setup Guide: A100 80GB Local Inference
**Goal:** Restore the "Sovereign Swarm" (Gemma 4 + Tailscale) in < 10 minutes on a clean A100.

---

## 1. 🏎️ Quick Start: The "Daily Driver" (Gemma 4)
Gemma 4 (31B) is the current **Sweet Spot** for 80GB VRAM.

### **Gemma 4 Specs**
- **Context Window:** 256,000 tokens (256K)
- **Max Output:** 32,768 tokens (32K)
- **Multimodal:** **Native Vision Support** (No separate adapter needed)
- **Agentic:** Native Parallel Tool Calls & Prompt Caching
- **Reasoning:** Supports `<|think|>` mode for deep logic tasks.

### **Step 1: Installation**
```bash
# Install Ollama
curl -fsSL https://ollama.com/install.sh | sh

# Configure Model
echo "FROM /home/ubuntu/models/gemma-4-31B-it-GGUF/gemma-4-31B-it-UD-Q2_K_XL.gguf" > Modelfile.gemma
ollama create gemma-4 -f Modelfile.gemma
```

### **Step 2: Ignition Script**
Run `startup.sh` to boot the environment:
```bash
./startup.sh
```
*This script starts Tailscale (userspace), Ollama, and the Elixir SessionGuardian master.*

---

## 2. 🌉 Remote Access (Tailscale Userspace)
On systems where you don't have root or can't use `tun` (like ThunderCompute), use **Userspace Networking**:

```bash
# Start tailscaled in background
tailscaled --tun=userspace-networking --socket=/tmp/tailscaled.sock &

# Connect and check IP
tailscale --socket=/tmp/tailscaled.sock up --authkey=YOUR_KEY
tailscale --socket=/tmp/tailscaled.sock ip -4
```

---

## 3. 🧠 Architectural Lessons: The "VRAM Wall"
Our experiment with **1T-parameter MoE models** (GLM-5.1, Kimi K2.5) proved that:
1. **MoE + NVMe = Failure:** Mixtures-of-Experts (MoE) select experts randomly. If weights are on the SSD, every token triggers a random disk read, dropping speed to **< 1 token/sec**.
2. **The 200GB Limit:** Your 80GB VRAM + 120GB RAM is the limit. A 200GB model (GLM-5.1) "fits" but leaves zero room for the context (KV Cache).
3. **The Strategy:** Use **Gemma 4** for daily coding. Use **DeepSeek-V3 (IQ2_M)** if you need extreme-scale reasoning, but only if you have at least 256GB Total Unified Memory.

---

## 4. 🎛️ Performance Tuning (A100 80GB)

### **The Token Trilogy (Key Definitions)**
- **Max Tokens (256,000):** The **Total Context Window**. This is the "Desk Space." It includes your whole chat history + all code files the model "sees" at once.
- **Max Completion Tokens (32,768):** The **Single Response Limit**. This is the "Pitcher Size." It limits how much the model can "pour out" (type) in a single turn.
- **Max Output Tokens (32,768):** This is the **Hardware/Internal Label** for the Completion limit (used by Ollama/Gemma). In Zed, use `max_output_tokens` or `max_completion_tokens` interchangeably.

To get **100 tokens/sec** from Gemma 4:
- **`OLLAMA_NUM_PARALLEL=4`**: Best for multi-agent workflows (Aider/Cursor).
- **`OLLAMA_KEEP_ALIVE=24h`**: Keeps the GPU hot between tasks.
- **`OLLAMA_FLASH_ATTENTION=1`**: Essential for the A100 architecture.
- **`OLLAMA_ORIGINS="*"`**: **CRITICAL.** Without this, modern clients (OpenCode, Zed, Bun) will receive a `403 Forbidden` error because of the `Origin` header.

### **🌐 Nginx "Silent 403" Bypass**
If your client still gets a 403, Nginx must strip the `Origin` and `Referer` headers before proxying to Ollama:
```nginx
proxy_set_header Origin "";
proxy_set_header Referer "";
```

---

## 📋 Dependency Checklist
- **OS:** Linux (Ubuntu 22.04 recommended)
- **CUDA:** 12.2+ (Essential for Ollama/vLLM)
- **RAM:** 120GB+ (For MoE offloading overhead)
- **Storage:** 200GB+ SSD (NVMe Gen4 recommended for paging speed)
