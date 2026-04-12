# Dayturn Quick Reference

**Full turnaround in a day** - Rapid instance migration workflow.

## The 5-Minute Migration

```bash
# On old instance (before terminating)
dayturn backup          # Save everything
dayturn teardown        # Clean shutdown

# On new instance (after starting)
dayturn init            # One-time setup (~5 min)
dayturn restore         # Restore configs
dayturn verify          # Check it's working
```

## Commands

| Command | When to Use | Time |
|---------|-------------|------|
| `dayturn init` | First time on new instance | 5-10 min |
| `dayturn backup` | Before terminating | 30 sec |
| `dayturn restore` | After `init` on new instance | 10 sec |
| `dayturn verify` | Anytime to check health | 5 sec |
| `dayturn teardown` | Before terminating | 10 sec |

## What Gets Saved

Backups include:
- OpenCode configuration
- Pi agent configuration  
- Tailscale state reference
- Model inventory

## What Doesn't Get Saved

You'll need to:
- Re-authenticate Tailscale (`sudo tailscale up`)
- Re-download models (use `download-model.sh`)
- Re-install system packages (handled by `dayturn init`)

## Example Session

```bash
# Morning: Start fresh instance
dayturn init
download-model.sh gemma-4-31B-q4
mts up
# ... work all day ...

# Evening: Save and terminate
dayturn backup
dayturn teardown
# ... terminate instance ...

# Next morning: New instance
dayturn init
dayturn restore
download-model.sh gemma-4-31B-q4  # If needed
mts up
# ... resume work ...
```

## Make Targets

```bash
make dayturn-init
make dayturn-backup
make dayturn-restore
make dayturn-verify
make dayturn-teardown
```

## Backup Location

Backups saved to: `/mnt/data/dayturn-state/`

List backups:
```bash
ls -lt /mnt/data/dayturn-state/
```

## Troubleshooting

**"dayturn: command not found"**
```bash
./dayturn.sh init
# Or install: make install
```

**"Restore failed: backup not found"**
```bash
# List available backups
dayturn restore
# Then: dayturn restore <backup-name>
```

**"Tailscale not connecting after restore"**
```bash
# Re-authenticate (expected)
sudo tailscale up
```
