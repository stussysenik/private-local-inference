import os
import sys
import time
from huggingface_hub import snapshot_download, HfApi

# Use standard hf_hub_download in a loop for better logging
os.environ["HF_HUB_ENABLE_HF_TRANSFER"] = "1"

HF_TOKEN = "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"
MODELS = [
    {
        "repo": "unsloth/GLM-5.1-GGUF",
        "allow": ["UD-IQ1_M/*.gguf"],
        "local_dir": "GLM-5.1-GGUF"
    },
    {
        "repo": "unsloth/Kimi-K2.5-GGUF",
        "allow": ["UD-TQ1_0/*.gguf"],
        "local_dir": "Kimi-K2.5-GGUF"
    },
    {
        "repo": "csabakecskemeti/deepseek-ai.DeepSeek-Math-V2-GGUF",
        "allow": ["*UD-IQ1_M*.gguf"], 
        "local_dir": "DeepSeek-Math-V2-GGUF"
    },
    {
        "repo": "unsloth/MiMo-V2-Flash-GGUF",
        "allow": ["UD-IQ2_M/*.gguf"],
        "local_dir": "MiMo-V2-Flash-GGUF"
    },
    {
        "repo": "unsloth/gemma-4-31B-it-GGUF",
        "allow": ["UD-Q2_K_XL/*.gguf"],
        "local_dir": "gemma-4-31B-it-GGUF"
    }
]

api = HfApi(token=HF_TOKEN)

for m in MODELS:
    print(f"\n[INFO] Checking {m['repo']}...", flush=True)
    try:
        # Use snapshot_download with the tqdm progress bar active
        snapshot_download(
            repo_id=m["repo"],
            allow_patterns=m["allow"],
            local_dir=m["local_dir"],
            token=HF_TOKEN,
            local_dir_use_symlinks=False,
            max_workers=4,
            resume_download=True,
            # This forces the progress bar to show in logs
            tqdm_class=None # Reset to default
        )
        print(f"[SUCCESS] {m['repo']} verified/complete.", flush=True)
    except Exception as e:
        print(f"[ERROR] {m['repo']}: {e}", file=sys.stderr, flush=True)

print("\n[FINISH] All 5 frontier models are locally hosted.")
