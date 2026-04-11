# System Maintenance & Diagnostics

## Hardware Health
- **Check GPU:** `nvidia-smi`
- **Check Memory:** `free -h`
- **Check NVMe:** `df -h /`

## Software Updates
- **Update Engine:** `source .venv/bin/activate && uv pip install vllm --upgrade`
- **Clean Cache:** `find . -name "*.lock" -delete`

## Troubleshooting "The 9MB Issue"
If a model part is corrupted (showing 9MB when it should be GB), run the manual fix:
`wget --header="Authorization: Bearer $HF_TOKEN" [URL] -O [FILE]`
