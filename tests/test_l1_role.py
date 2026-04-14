"""L1: role detection is coherent.

The Role enum has two inhabitants. Whichever one the fixture returns must
match what bin/mts-detect-role would emit if invoked right now.
"""
from __future__ import annotations

import json
import shutil
import subprocess

import pytest

from tests.schemas import ROLE_CACHE, Role


def _probe_role_fresh() -> Role:
    nvidia_smi = shutil.which("nvidia-smi")
    if not nvidia_smi:
        return Role.orchestrator
    try:
        r = subprocess.run(
            [nvidia_smi, "--query-gpu=name", "--format=csv,noheader"],
            capture_output=True, text=True, timeout=5,
        )
    except (subprocess.TimeoutExpired, FileNotFoundError):
        return Role.orchestrator
    return Role.serve if (r.returncode == 0 and r.stdout.strip()) else Role.orchestrator


def test_role_is_one_of_two(role: Role) -> None:
    assert role in (Role.serve, Role.orchestrator)


def test_role_matches_fresh_probe(role: Role) -> None:
    assert role == _probe_role_fresh()


def test_role_cache_is_valid_json_if_present() -> None:
    if not ROLE_CACHE.exists():
        pytest.skip("role cache not written yet (mts-detect-role not run)")
    parsed = json.loads(ROLE_CACHE.read_text())
    assert "role" in parsed
    Role(parsed["role"])  # raises if invalid
