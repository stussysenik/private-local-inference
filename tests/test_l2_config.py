"""L2: models.conf parses into a valid ModelsConfig.

This is the predicate `zr` must check before regenerating opencode.json
or writing Modelfiles. If this layer is red, nothing downstream is safe.
"""
from __future__ import annotations

from pathlib import Path

import pytest
from pydantic import ValidationError

from tests.schemas import Gemma4Config, ModelsConfig, Quant


def test_config_loads(models_config: ModelsConfig) -> None:
    assert models_config.active in ("gemma4", "modal")


def test_gemma4_shape(models_config: ModelsConfig) -> None:
    g = models_config.gemma4
    assert g.repo == "unsloth/gemma-4-31B-it-GGUF"
    assert g.file.endswith(".gguf")
    assert g.mmproj.startswith("mmproj")
    assert g.quant is Quant.UD_Q4_K_XL
    assert g.ctx == 262144


def test_gemma4_paths_derive_correctly(models_config: ModelsConfig) -> None:
    g = models_config.gemma4
    assert g.weight_path.name == g.file
    assert g.mmproj_path.name == g.mmproj
    assert ":" in g.ollama_tag


def test_tampered_repo_slug_rejected() -> None:
    with pytest.raises(ValidationError):
        Gemma4Config(
            repo="not a slug",  # contains space
            file="gemma-4-31B-it-UD-Q4_K_XL.gguf",
            mmproj="mmproj-gemma-4-31B-F16.gguf",
            quant=Quant.UD_Q4_K_XL,
            ctx=262144,
        )


def test_ctx_out_of_range_rejected() -> None:
    with pytest.raises(ValidationError):
        Gemma4Config(
            repo="unsloth/gemma-4-31B-it-GGUF",
            file="gemma-4-31B-it-UD-Q4_K_XL.gguf",
            mmproj="mmproj-gemma-4-31B-F16.gguf",
            quant=Quant.UD_Q4_K_XL,
            ctx=4096,  # below 8192 floor
        )


def test_non_gguf_file_rejected() -> None:
    with pytest.raises(ValidationError):
        Gemma4Config(
            repo="unsloth/gemma-4-31B-it-GGUF",
            file="weights.safetensors",
            mmproj="mmproj-gemma-4-31B-F16.gguf",
            quant=Quant.UD_Q4_K_XL,
            ctx=262144,
        )


def test_bad_sha256_rejected() -> None:
    with pytest.raises(ValidationError):
        Gemma4Config(
            repo="unsloth/gemma-4-31B-it-GGUF",
            file="gemma-4-31B-it-UD-Q4_K_XL.gguf",
            mmproj="mmproj-gemma-4-31B-F16.gguf",
            quant=Quant.UD_Q4_K_XL,
            ctx=262144,
            sha256="not-a-hash",
        )
