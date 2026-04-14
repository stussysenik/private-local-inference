# 🚀 The "Claude Code Killer": Private Inference Swarm

This repository manages a sovereign, tiered AI inference swarm. After **72 hours of intense debugging and architectural shifts**, the system is now ready for stable operation.

---

## 🏛️ Project Goal
To build an indestructible, high-performance private inference cluster (A100/A6000) orchestrated by Elixir, providing sub-second latency for coding and multimodal (Video-to-Code) tasks with 100% privacy and zero API costs.

---

## 📜 The Struggle: 3 Days of "Invisible Friction"

### **Day 1 (04-09): Theoretical Foundations & VRAM Scaling**
- **Breakthrough:** Using Rust-based `hf` tools to saturate 400MB/s links for model downloads.
- **Discovery:** Confirmed PCIe bus bottlenecks for >200GB models (GLM-5.1), necessitating a "consultant pattern" (paging from NVMe).
- **Setup:** Initialized A100 environment and defined the 4-tier model strategy.

### **Day 2 (04-10): Networking & IDE Integration**
- **The Proxy Trap:** Discovered that modern IDEs (Cursor/Zed) require specific `Origin` headers and Nginx proxying for Authorization.
- **Connectivity:** Spent $30+ in compute time just to bridge Tailscale to the local Ollama instance.
- **Result:** Successfully bridged the "Sovereign Swarm" to external coding tools via a secure Nginx gateway.

### **Day 3 (04-11): The "Small Disk" Crisis & Nix Recovery**
- **The Trap:** Root partition (`/`) only had 100GB, leading to total system hangs when `ollama create` copied weights.
- **The Solution:** Implemented the **"Symlink Hash Trick"** to bypass Ollama's copy-on-create behavior by linking directly from the 1TB NVMe (`/mnt/data`).
- **Dependency Hell:** Solved missing Elixir/Tmux dependencies using `nix-shell`.
- **Stabilization:** Drafted the [10-Minute Recovery Protocol](04-11/RECOVERY_PLAN.md).

---

## 📂 Repository Organization
- **[04-09/](04-09/):** Initial experiments, `hf` tool benchmarks, and VRAM strategy.
- **[04-10/](04-10/):** Nginx proxy configurations and Tailscale bridging.
- **[04-11/](04-11/):** **LATEST STABLE STATE.** Contains the working `session_guardian`, Nix-based startup scripts, and the crucial `RECOVERY_PLAN.md`.
- **[archive/](archive/):** Previous iterations and pre-refactor snapshots.

---

## 🚀 Ready for Tomorrow (April 12)
To resume the project, follow the **Protocol** in `04-11/RECOVERY_PLAN.md`:

1.  **Mount Disk:** Ensure `/mnt/data` is active.
2.  **Symlink Check:** Verify Gemma 4 is linked in `/mnt/data/ollama/blobs`.
3.  **Ignition:**
    ```bash
    cd 04-11
    nix-shell -p elixir tmux --run "bash startup.sh"
    ```
4.  **Priority:** Finalize the `session_guardian` Elixir orchestrator for durable agentic loops.

---

## 🧪 Proof-Carrying Install Stack (v2.1.0)

On a **fresh machine** (serve host or orchestrator), the whole thing is:

```bash
nix develop            # devShell: Python 3.12 + pydantic + pytest + Julia + Ollama + hf
mts install gemma4     # walk L0 → L7, run each layer's action then its proof
mts verify             # read-only walk; emits JSON proof-transcript
```

Each layer is a **predicate with two independent proofs** — one in Python
(`tests/test_lN_*.py`, pytest + pydantic) and one in Julia (`test/runtests.jl`,
Test.jl + HTTP.jl + JSON3.jl). Curry–Howard frame: layer = type, test = term,
install = type-checker. A layer is proven only when both runtimes agree.

| Layer | Predicate |
|---|---|
| L0 env | devShell has pydantic, httpx, hf, ollama, julia |
| L1 role | serve (has GPU) vs orchestrator (no GPU), 5 s-timeouted nvidia-smi |
| L2 config | `models.conf` parses through pydantic `ModelsConfig` |
| L3 weights | GGUF ≥15 GiB, no orphan `.lock` siblings, sha256 matches pin |
| L4 runtime | Ollama `/api/tags` lists gemma tag |
| L5 capability | three round-trips: text, vision (base64 PNG), tool call (`get_weather`) |
| L6 tunnel | HTTPS to Tailscale FQDN in `opencode.json` lists gemma |
| L7 client | `opencode.json` shape typechecks against pydantic `ServeEndpoint` |

Spec + tasks live in `openspec/changes/setup-gemma4-31b/`. Run
`openspec show setup-gemma4-31b` to read it, `openspec validate setup-gemma4-31b`
to check it.

### Model

`unsloth/gemma-4-31B-it-GGUF :: gemma-4-31B-it-UD-Q4_K_XL.gguf` — Unsloth's
dynamic 4-bit, the highest-quality Q4 for 31B dense. 256 K native context,
vision via `mmproj-gemma-4-31B-F16.gguf`, native function calling.

---
*Created on 2026-04-11 - End of the 3-day struggle.*
