# Remote Inference & Workflow Guide

## 1. The Core Requirement: Power
**Does the instance need to be ON?**
Yes. To get intelligence from your A100, the machine must be powered up and active. 
- **Active Mode:** Instance is running ($1.50+/hr). You can infer.
- **Cold Mode:** Instance is terminated, Disk is saved as a Snapshot (~$0.10/GB/mo). You pay almost nothing, but you cannot infer.

## 2. The "Cold Start" Workflow (Daily Routine)
When you want to start coding:
1. **Launch Instance:** Go to Thunder Compute, spin up an A100 80GB.
2. **Attach Volume:** Attach your 1000GB "Models" disk.
3. **Connect Tailscale:** 
   ```bash
   sudo tailscale up
   ```
4. **Ignite Cluster:**
   ```bash
   cd /home/ubuntu/models/private-local-inference
   ./startup.sh
   ```
5. **Get IP:** The script will print your `TAILSCALE_IP`.

## 3. Zed Editor Integration
Zed is your "Front-end." Your A100 is the "Back-end."

1. Open Zed on your local laptop.
2. Open Settings (`Cmd + ,` or `Ctrl + ,`).
3. Add this block to your `settings.json` (Replace `<TS_IP>` with the one from Step 2):

```json
{
  "language_models": {
    "ollama": {
      "api_url": "http://<TS_IP>:11434",
      "default_model": "gemma-4"
    }
  }
}
```

## 4. Reality Check: Proof of Connection
From your **local laptop terminal** (not the SSH), run:
```bash
curl http://<TS_IP>:11434/api/tags
```
If you see a list of models (`gemma-4`, `glm-5.1`, etc.), your tunnel is perfect and Zed will work instantly.

## 5. Maintenance: Finishing Your Session
**CRITICAL for Budgeting:**
When you are done for the day:
1. Close your IDE.
2. Go to Thunder Compute.
3. **Snapshot your disk.**
4. **Terminate the instance.**
This ensures you only pay for the hours you actually used the A100.
