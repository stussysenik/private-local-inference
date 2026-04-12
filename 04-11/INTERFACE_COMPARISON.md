# Interface Comparison - Choose Your ONE Command

> "I can only remember one thing"

We hear you. Here are your options, from simplest to most powerful.

## Option 1: `mts-boot` (EASIEST - Just Run It)

**The ONE command:**
```bash
./mts-boot
```

That's it. It auto-detects Nix, downloads what it needs, and boots the swarm.

**Other commands:**
```bash
./mts-boot status   # Check health
./mts-boot down     # Stop
./mts-boot backup   # Save state
./mts-boot restore  # Load state
```

**Pros:**
- Zero syntax to remember
- Works with or without Nix
- Auto-downloads if needed

**Cons:**
- Less flexible than Nix

---

## Option 2: `nix-shell --run spinup` (PUREST)

**The ONE command:**
```bash
nix-shell --run spinup
```

Uses the Nix flake for 100% reproducibility.

**Pros:**
- Exact same system every time
- Pinned package versions
- Guaranteed dependencies

**Cons:**
- Requires Nix installed

---

## Option 3: `mts.rb` (MOST READABLE)

**Interactive REPL:**
```bash
./mts.rb
mts> model "llama-3-70B"
mts> context 131072
mts> start
```

**One-liner:**
```bash
./mts.rb up
./mts.rb model llama down up
```

**Script mode:**
```bash
./mts.rb -e "model 'llama-3-70B'; flash_attn true; start"
```

**Pros:**
- Most readable DSL
- Interactive exploration
- Ruby syntax (familiar to many)

**Cons:**
- Requires Ruby installed

---

## Option 4: `spinup.sh` (MOST DIRECT)

**The ONE command:**
```bash
./spinup.sh
```

Just runs the 8-phase setup directly. No abstraction.

**Pros:**
- Direct, no magic
- Easy to read/modify
- Works everywhere

**Cons:**
- No auto-detection

---

## Quick Comparison

| Interface | Command | Needs Nix | Needs Ruby | Auto-Download |
|-----------|---------|-----------|------------|---------------|
| **mts-boot** | `./mts-boot` | No | No | Yes |
| **nix-shell** | `nix-shell --run spinup` | Yes | No | Yes |
| **mts.rb** | `./mts.rb` | No | Yes | Yes |
| **spinup** | `./spinup.sh` | No | No | No |

---

## Recommendation

**If you want ZERO thought:**
```bash
./mts-boot
```

**If you want 100% reproducibility:**
```bash
nix-shell --run spinup
```

**If you want to play/explore:**
```bash
./mts.rb
```

---

## All Do The Same Thing

Regardless of which you choose, they all:
1. Install dependencies
2. Start Tailscale
3. Download model
4. Build llama.cpp
5. Start inference
6. Configure tunnel
7. Verify health

**~5-8 minutes → Working system**

Pick ONE. Remember ONE. Use it always.
