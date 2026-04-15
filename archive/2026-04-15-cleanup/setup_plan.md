# Thunder Compute A6000 Self-Hosting Setup Plan
## Models to Download (Unsloth Dynamic GGUF)
1. GLM-5.1 - https://huggingface.co/unsloth/GLM-5.1-GGUF
2. Kimi K2.5 - https://huggingface.co/unsloth/Kimi-K2.5-GGUF
3. MiMo-V2-Flash - https://huggingface.co/unsloth/MiMo-V2-Flash-GGUF
4. Gemma 4 31B-it - https://huggingface.co/unsloth/gemma-4-31B-it-GGUF
5. DeepSeek-Math-V2 - https://huggingface.co/deepseek-ai/DeepSeek-Math-V2 (official safetensors)
   Bonus: DeepSeek-Prover-V2-671B-GGUF - https://huggingface.co/unsloth/DeepSeek-Prover-V2-671B-GGUF

## Quantization Preferences
- GLM-5.1: UD-IQ1_M (1-bit) ~200GB or UD-Q2_K_XL (2-bit) ~220GB
- Kimi K2.5: Dynamic 1.8-bit / 1-bit ~240GB
- MiMo-V2-Flash: 2-bit / IQ2 variants ~100-150GB
- Gemma 4 31B-it: UD-Q2_K_XL ~10-12GB
- DeepSeek-Math-V2: Use official safetensors (4-bit/8-bit if needed) or DeepSeek-Prover-V2-671B GGUF

## Storage Requirement
Production mode + 600-800 GB disk recommended for single snapshot.

## Steps
1. Check disk space
2. Install git-lfs if needed
3. Clone each repo
4. Verify downloads
5. Create snapshot
6. Reply "New snapshot created"
