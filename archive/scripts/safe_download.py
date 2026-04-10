import os
import sys
import time
from huggingface_hub import snapshot_download

# Sequential, Low-RAM Downloader
os.environ["HF_HUB_ENABLE_HF_TRANSFER"] = "0" # Disable high-speed transfer to save RAM

models = [
    {"repo": "unsloth/DeepSeek-Math-7B-it-GGUF", "dir": "DeepSeek-Math-GGUF"},
    {"repo": "unsloth/MiMo-V2-Flash-GGUF", "dir": "MiMo-V2-Flash-GGUF"}
]

print("[START] Sequential Downloader Ignited.")

for m in models:
    print(f"[INFO] Downloading {m['repo']}...")
    try:
        snapshot_download(
            repo_id=m['repo'],
            local_dir=m['dir'],
            local_dir_use_symlinks=False,
            resume_download=True,
            max_workers=1 # Sequential threads
        )
        print(f"[SUCCESS] {m['repo']} complete.")
    except Exception as e:
        print(f"[ERROR] {m['repo']}: {e}")

print("[FINISH] All remaining models downloaded.")
