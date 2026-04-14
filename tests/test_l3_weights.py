"""L3: weight file exists, is not a pointer, and (if pinned) matches SHA256.

Only meaningful on serve role. On orchestrator, this layer is skipped —
the orchestrator trusts the serve host's L3 via L6 (tunnel health).
"""
from __future__ import annotations

from pathlib import Path

import pytest

from tests.schemas import ModelsConfig, Role, file_sha256


MIN_WEIGHT_SIZE = 15 * 1024 * 1024 * 1024  # 15 GiB — UD-Q4_K_XL is ~20 GiB


def _weight_or_skip(models_config: ModelsConfig, role: Role) -> Path:
    if role is not Role.serve:
        pytest.skip("L3 only checked on serve role")
    path = models_config.gemma4.weight_path
    if not path.exists():
        pytest.skip(
            f"weight not present at {path}; run `mts pull gemma4` first"
        )
    return path


def test_weight_not_a_pointer(models_config: ModelsConfig, role: Role) -> None:
    path = _weight_or_skip(models_config, role)
    size = path.stat().st_size
    assert size >= MIN_WEIGHT_SIZE, (
        f"{path} is only {size} bytes — likely a 9MB LFS pointer. "
        f"Re-download with `mts pull gemma4`."
    )


def test_no_orphan_lockfiles(models_config: ModelsConfig, role: Role) -> None:
    if role is not Role.serve:
        pytest.skip("L3 only checked on serve role")
    model_dir = models_config.gemma4.model_dir
    if not model_dir.exists():
        pytest.skip(f"{model_dir} does not exist yet")
    locks = list(model_dir.rglob("*.lock"))
    assert not locks, (
        f"stale HF .lock files block retries: {locks}. "
        f"Run: find {model_dir} -name '*.lock' -delete"
    )


def test_sha256_matches_pin(models_config: ModelsConfig, role: Role) -> None:
    path = _weight_or_skip(models_config, role)
    pinned = models_config.gemma4.sha256
    if pinned is None:
        pytest.skip(
            "GEMMA4_SHA256 not yet pinned in models.conf — "
            "first successful download should paste the hash back"
        )
    actual = file_sha256(path)
    assert actual == pinned, f"sha256 mismatch: expected {pinned} got {actual}"


def test_mmproj_present(models_config: ModelsConfig, role: Role) -> None:
    if role is not Role.serve:
        pytest.skip("L3 only checked on serve role")
    path = models_config.gemma4.mmproj_path
    if not path.exists():
        pytest.skip(
            f"mmproj (vision adapter) not present at {path} — "
            f"vision won't work until downloaded"
        )
    assert path.stat().st_size > 100 * 1024 * 1024, (
        f"mmproj suspiciously small: {path.stat().st_size} bytes"
    )
