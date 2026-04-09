# Private Local Inference Cluster (April 2026)

## Overview
This repository manages a tiered AI inference swarm on a single NVIDIA A100 80GB. It is designed for SWE, Computer Vision, and Graphics tasks.

## Quick Start (After Reboot)
1. SSH into the Thunder Compute instance.
2. `cd private-local-inference`
3. `./startup.sh`
4. Use the Tailscale IP in your IDE (Cursor/Aider) as the OpenAI Base URL.

## Model Tiers
- **Fast (Gemma 4 31B):** Default for daily coding. 100% VRAM.
- **Deep (GLM-5.1):** Autonomous reasoning. Hybrid Offload.
- **Vision (Kimi K2.5):** Video-to-code specialist. Hybrid Offload.

## Telemetry & Analytics
The dashboard tracks:
- **Tokens/Sec:** Real-time throughput.
- **VRAM Delta:** Monitor "The VRAM Wall."
- **Cost Savings:** Cumulative savings vs. Anthropic/OpenAI APIs.

## Maintenance
See `MAINTENANCE.md` for hardware health checks and version updates.
