# Frontier Model Self-Hosting: Optimized Setup Guide
*Lessons learned from the GLM-5.1 & Kimi K2.5 deployment on A6000.*

## 1. The "Fast Path" Stack
Stop using standard `git clone` or basic Python scripts for 200GB+ models. Use this stack for maximum speed and persistence.

### Prerequisites
```bash
# High-speed Rust-based transfer accelerator
pip install hf_transfer huggingface_hub --upgrade

# Persistence & Manual Overrides
sudo apt-get install tmux aria2 wget -y
```

### Environment Config
Always set these before starting. `HF_HUB_ENABLE_HF_TRANSFER=1` is the difference between 10MB/s and 400MB/s.
```bash
export HF_TOKEN="your_token_here"
export HF_HUB_ENABLE_HF_TRANSFER=1
```

## 2. Recommended Workflow: The `hf` Tool
The `hf` tool is the modern, high-performance replacement for `huggingface-cli`.

**Command for 200GB+ GGUFs:**
```bash
tmux new-session -s model-download "hf download unsloth/GLM-5.1-GGUF --include 'UD-IQ1_M/*.gguf' --local-dir GLM-5.1-GGUF"
```
*   **Why:** It handles multi-part GGUFs natively, manages its own cache, and uses the Rust accelerator.
*   **Persistence:** If you disconnect, `tmux attach -t model-download` lets you see the progress bar.

## 3. Handling the "9MB Issue" (Corruption/Pointers)
Sometimes the sync tool sees a small file (like `part-00001`) and skips it, even if it's corrupted or just a pointer.

**The "Nuke & Manual" Fix:**
If a file is stuck at a weird size and `hf` won't fix it:
```bash
# 1. Kill any active syncs
tmux kill-session -t model-download

# 2. Delete the bad file and the internal HF cache for that part
rm GLM-5.1-UD-IQ1_M-00001-of-00006.gguf
rm -rf GLM-5.1-GGUF/.cache/huggingface/download/

# 3. Manual Force-Download via Wget (The most reliable way)
wget --header="Authorization: Bearer $HF_TOKEN" \
https://huggingface.co/unsloth/GLM-5.1-GGUF/resolve/main/UD-IQ1_M/GLM-5.1-UD-IQ1_M-00001-of-00006.gguf \
-O GLM-5.1-UD-IQ1_M-00001-of-00006.gguf
```

## 4. Critical Debugging Commands
| Goal | Command |
| :--- | :--- |
| **Check Growth** | `watch -n 2 ls -lh path/to/model/` |
| **Check Speed** | `tmux capture-pane -t session_name -p` |
| **Identify Stalls** | `find . -name "*.lock"` (Delete these if download isn't moving) |
| **Check Disk** | `df -h .` |

## 5. Summary of Issues Encountered
*   **`huggingface-cli` Deprecation:** The tool is defunct; always use `hf`.
*   **Lock Contention:** Previous failed downloads leave `.lock` files that prevent new processes from starting. Use `find . -name "*.lock" -delete`.
*   **Tmux Renaming:** Tmux might rename sessions with dots (e.g., `glm-5.1` -> `glm-5_1`). Use `tmux ls` to verify the name.
## 6. The VRAM Wall & Strategy (A100 80GB)
To get "Claude Code" speed, the model weights + KV cache must fit in 80GB VRAM.

| Model Size | VRAM Fit | Experience |
| :--- | :--- | :--- |
| **Gemma 4 31B** | 100% | Ultra-fast (IDE Autocomplete/Chat) |
| **DeepSeek-Coder 33B** | 100% | Professional SWE Daily Driver |
| **GLM-5.1 (1-bit)** | ~40% | "Thinking" Model (Complex Architecture) |
| **Kimi K2.5** | ~30% | "Thinking" Model (Long Context) |

### The "Student Budget" Workflow:
1. **Don't run multiple instances:** It wastes money. Use one A100 80GB.
2. **Hot-Swapping:** Use `vLLM` or `llama-server`. Keep the weights on NVMe and only load the "Brain" you need for the current task.
3. **Offloading:** For GLM-5.1, accept that it will use ~110GB of System RAM. It's for the "Hard Problems" where intelligence matters more than speed.
