# Experiment Log: "The Claude Code Killer" Setup (April 9, 2026)

## 1. Technical Breakthroughs (The "Fast Path")
- **The hf Tool:** Standard `huggingface-cli` and `git-lfs` are deprecated/slow. The Rust-based `hf` tool with `HF_HUB_ENABLE_HF_TRANSFER=1` saturated the A100's link at **400MB/s+**.
- **Manual Overwrite:** When sync tools saw a 9MB "pointer" file (GGUF Part 1), they skipped it. The "Nuke & Wget" method with Bearer tokens was the only way to force a full 193GB verification.
- **VRAM vs. PCIe:** Confirmed that 200GB+ models (GLM-5.1) will always be bottlenecked by the PCIe bus (~2-5 t/s) on a single GPU, regardless of quantization.

## 2. Infrastructure Decisions
- **GPU:** A100 80GB (Verified as the correct "Anchor" for Multimodal/Video-to-Code tasks).
- **Storage:** 1000GB NVMe (Necessary for the "Tiered Library" of weights).
- **Environment:** Transitioning to `uv` for all dependency management.
- **Inference:** Settled on `vLLM` for PagedAttention 2.0 and Multi-Model serving.

## 3. The "Claude Code Killer" Model Strategy
1. **Daily Driver:** Gemma 4 (31B) - 100% VRAM (Instant).
2. **The Swarm:** MiMo-V2 Flash/Pro - 100% VRAM (Agent Manager).
3. **The Multimodal:** Kimi K2.5 - Hybrid (Video-to-Code specialist).
4. **The Final Boss:** GLM-5.1 - Hybrid (Hard logic/Autonomous debugging).

## 4. Financial ROI
- **Current Spend:** ~$400/mo (Restricted APIs).
- **New Spend:** ~$350/mo (Unlimited Tokens, 100% Privacy, Custom Agentic Loops).
- **The Win:** Unlimited "Vibe Coding" with Qwen/Gemma and autonomous background debugging with GLM.
