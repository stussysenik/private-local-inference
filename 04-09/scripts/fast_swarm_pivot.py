import os
from huggingface_hub import snapshot_download

# GOLDILOCKS DOWNLOADER: High Performance, VRAM-Native Models
os.environ["HF_HUB_ENABLE_HF_TRANSFER"] = "1"

models = [
    {"repo": "unsloth/Qwen2.5-Coder-32B-Instruct-GGUF", "file": "*Q8_0.gguf", "dir": "Qwen2.5-Coder-32B-Q8"},
    {"repo": "unsloth/DeepSeek-R1-Distill-Qwen-32B-GGUF", "file": "*Q8_0.gguf", "dir": "DeepSeek-R1-32B-Q8"}
]

print("[PIVOT] Downloading VRAM-Native Speed Demons...")

for m in models:
    print(f"[INFO] Fetching {m['repo']}...")
    snapshot_download(
        repo_id=m['repo'],
        local_dir=m['dir'],
        allow_patterns=m['file'],
        local_dir_use_symlinks=False
    )

print("[SUCCESS] Speed Demons are ready for VRAM-native ignition.")
