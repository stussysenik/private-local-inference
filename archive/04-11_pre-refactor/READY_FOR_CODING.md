# 🚀 Gemma 4: Coding Environment Ready
**Status:** 874GB Free Disk | **VRAM:** 80GB (85% Available) | **Model:** Gemma 4 (31B)

---

## 🏗️ Remote Coding Access
Connect your remote tools (Cursor, Aider, OpenWebUI) using these exact settings:

- **Tailscale IP:** `100.75.84.113`
- **OpenAI Base URL:** `http://100.75.84.113:11434/v1`
- **Model Name:** `gemma-4`
- **Auth Token:** `founder-mode-unlocked`

### **The Token Trilogy (Key Definitions)**
- **Max Tokens (256,000):** The **Total Context Window**. This is the "Desk Space." It includes your whole chat history + all code files the model "sees" at once.
- **Max Completion Tokens (32,768):** The **Single Response Limit**. This is the "Pitcher Size." It limits how much the model can "pour out" (type) in a single turn.
- **Max Output Tokens (32,768):** This is the **Hardware/Internal Label** for the Completion limit (used by Ollama/Gemma). In Zed, use `max_output_tokens` or `max_completion_tokens` interchangeably.
Copy this into your Zed settings (`Cmd+,`) to enable the Agent with full capabilities:

```json
{
  "language_models": {
    "openai": {
      "version": "1",
      "api_url": "http://100.75.84.113:11435/v1",
      "available_models": [
        {
          "name": "gemma-4",
          "max_tokens": 256000,
          "max_output_tokens": 32768,
          "capabilities": {
            "tools": true,
            "parallel_tool_calls": true,
            "prompt_cache_key": true
          }
        }
      ]
    }
  },
  "assistant": {
    "default_model": {
      "provider": "openai",
      "model": "gemma-4"
    },
    "version": "2"
  }
}
```

---

## ⚡ Why This Works (Hardware Optimization)
1. **Zero Latency:** Gemma 4 fits entirely within your **A100 80GB VRAM**.
2. **Extreme Context:** **256,000 token** window (Full codebase context).
3. **Multimodal:** Native support for **Images & Video**.
4. **Agentic:** Native **Parallel Tool Calling** & **Prompt Caching**.
5. **Speed:** Expect **50–100 tokens/sec**.

---

## 🧹 Final Clean-up Done:
The "Impossible Trio" (GLM-5.1, Kimi-K2.5, MiMo-V2) has been purged. Your disk is now clean and ready for your own project logs and source code.

**What are we coding today?**
