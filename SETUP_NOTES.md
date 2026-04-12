# MTS Swarm Setup Notes - Instant Setup Guide

## ⚠️ Critical Assumptions That Broke

### 1. **macOS vs Linux Tailscale**
- **Assumed**: Linux-style `tailscaled` daemon with socket at `/tmp/tailscaled.sock`
- **Reality**: macOS uses `IPNExtension.app` (GUI app), no socket file
- **Fix**: Remove `--socket=$TS_SOCKET` from all tailscale commands in `lib/mts-core.sh`

```bash
# Quick fix for macOS
cd 04-11
sed -i '' 's/tailscale --socket="\$TS_SOCKET"/tailscale/g' lib/mts-core.sh
```

### 2. **Remote Server Status**
- **Assumed**: GPU server is running and accessible
- **Reality**: `instance-ub49m4fo-main` was **OFFLINE** (last seen 4h ago)
- **Check**: `tailscale status` - verify remote shows "online" not "offline"

### 3. **Socket Path Hardcoded**
- The `.env.example` and scripts assume `TS_SOCKET=/tmp/tailscaled.sock`
- On macOS this doesn't exist - Tailscale uses a different mechanism

---

## ✅ Instant Setup Commands (Next Time)

```bash
# 1. Go to directory
cd /Users/s3nik/Desktop/private-local-inference/04-11

# 2. (macOS ONLY) Patch for macOS Tailscale compatibility
sed -i '' 's/tailscale --socket="\$TS_SOCKET"/tailscale/g' lib/mts-core.sh

# 3. Verify remote GPU is ONLINE
tailscale status | grep instance
# Should show: "online" not "offline"

# 4. Run local client
./local_mts.sh
# Or with explicit IP:
./local_mts.sh 100.68.73.37
```

---

## 🔧 Environment Variables (if needed)

```bash
export LOCAL_PORT=11434        # Local proxy port
export REMOTE_MTS_PORT=11435   # Remote tunnel port
export MTS_TOKEN="your-token"  # Must match remote
```

---

## 📋 Pre-Flight Checklist

- [ ] Remote GPU server is powered on
- [ ] Remote shows `online` in `tailscale status`
- [ ] (macOS) Scripts patched for IPNExtension
- [ ] Model file exists on remote: `/mnt/data/models/gemma-4-31b-it-Q4_K_M.gguf`

---

## 🚨 Common Failures

| Error | Cause | Fix |
|-------|-------|-----|
| `dial unix /tmp/tailscaled.sock: no such file` | macOS socket path | Patch lib/mts-core.sh |
| `Tailscale not connected` | Not logged in | `tailscale up` (no sudo on macOS) |
| Remote host not found | Server offline | Start GPU server first |
| Connection timeout | Firewall/network | Check `tailscale status` shows both online |

---

## 🖥️ Platform Differences

| Feature | Linux (GPU Server) | macOS (Local) |
|---------|-------------------|---------------|
| Tailscale daemon | `tailscaled` | `IPNExtension.app` |
| Socket path | `/tmp/tailscaled.sock` | N/A (internal) |
| Start command | `sudo tailscaled` | Launch app or `tailscale up` |
| Requires sudo | Yes | No |

---

## 📝 Files Modified

- `04-11/lib/mts-core.sh` - Removed `--socket` flags for macOS

## 🔗 Useful Commands

```bash
# Check all tailnet nodes
tailscale status

# Check just your IPs
tailscale ip -4

# Test if remote is reachable
tailscale ping 100.68.73.37

# View MTS status dashboard
./mts-status.sh
```
