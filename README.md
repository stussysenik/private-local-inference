# MTS — Private Gemma 4 31B Inference

Sovereign, A100-hosted Gemma 4 31B (UD-Q4_K_XL, 256 K ctx, vision, native tool-calling)
served by `llama-server` with **4 parallel slots** for concurrent agents.

## 🚀 "No Time" Setup (Fresh Rental)

Follow these 4 steps to go from zero to a live HTTPS endpoint in ~5 minutes:

```bash
# 1. Clone + Secrets
git clone https://github.com/itsmxzou/private-local-inference.git mts && cd mts
cp .env.local.example .env.local   # fill in HF_TOKEN, TAILSCALE_AUTHKEY, etc.

# 2. Environment (Nix)
nix develop

# 3. Tailnet Auth (Interactive or via TAILSCALE_AUTHKEY in .env.local)
sudo tailscale up --accept-routes --ssh

# 4. Automate L0 → L7 (Builds llama.cpp, pulls weights, starts server, verifies)
bash bin/mts-install gemma4
```

**Done.** Your model is live at `https://<your-host>.<tailnet>.ts.net/v1`.
Configs for **pi-agent** and **opencode** are auto-generated.

---

### Userspace Networking Note (Thunder/Modal)
On container rentals without `/dev/net/tun`, outbound tailnet requests from the server itself must use the SOCKS5 proxy:
`curl --socks5-hostname localhost:1055 https://...`
(Remote clients like your laptop work normally via kernel-mode Tailscale).

## What's running

| Component | Value |
|---|---|
| **Model** | `gemma-4-31B-it-UD-Q4_K_XL` (GGUF) |
| **Backend** | `llama-server` (upstream llama.cpp, sm_80 CUDA) |
| **Context** | 256 K total (64 K per slot x 4 parallel slots) |
| **API Key** | `sk-local` (configurable in `.env.local`) |
| **Auth** | Automatic HTTPS via `tailscale serve` |

## Documentation & History

- **Commands:** See [CLAUDE.md](CLAUDE.md) for the full command reference.
- **Proofs:** 8-layer verification stack (L0 Env → L7 Client) ensures correctness.
- **Archive:** Legacy attempts (04-09 to 04-14) are organized in `archive/`.
