"""Shared pytest fixtures for the proof-carrying stack."""
from __future__ import annotations

import json
import os
import shutil
import subprocess
from pathlib import Path

import pytest

from tests.schemas import (
    MODELS_CONF,
    OPENCODE_JSON,
    REPO_ROOT,
    ROLE_CACHE,
    ModelsConfig,
    Role,
    ServeEndpoint,
)


@pytest.fixture(scope="session")
def repo_root() -> Path:
    return REPO_ROOT


@pytest.fixture(scope="session")
def models_config() -> ModelsConfig:
    return ModelsConfig.load(MODELS_CONF)


@pytest.fixture(scope="session")
def role() -> Role:
    """Observable role: serve if nvidia-smi is present and reports a GPU, else orchestrator.

    Cached at /tmp/mts/role.json by bin/mts-detect-role. Re-probed here on miss
    so the test suite is standalone.
    """
    if ROLE_CACHE.exists():
        try:
            cached = json.loads(ROLE_CACHE.read_text())
            return Role(cached["role"])
        except (json.JSONDecodeError, KeyError, ValueError):
            pass
    nvidia_smi = shutil.which("nvidia-smi")
    if nvidia_smi:
        try:
            r = subprocess.run(
                [nvidia_smi, "--query-gpu=name", "--format=csv,noheader"],
                capture_output=True, text=True, timeout=5,
            )
            if r.returncode == 0 and r.stdout.strip():
                return Role.serve
        except (subprocess.TimeoutExpired, FileNotFoundError):
            pass
    return Role.orchestrator


@pytest.fixture(scope="session")
def direct_endpoint(models_config: ModelsConfig, role: Role) -> ServeEndpoint | None:
    """Localhost endpoint — only meaningful on serve role."""
    if role is not Role.serve:
        return None
    return ServeEndpoint(
        base_url="http://127.0.0.1:11434/v1",  # type: ignore[arg-type]
        api_key="sk-local",
        model_id=models_config.gemma4.file.removesuffix(".gguf"),
    )


@pytest.fixture(scope="session")
def client_endpoint() -> ServeEndpoint | None:
    """The endpoint opencode.json advertises. Meaningful on any role."""
    if not OPENCODE_JSON.exists():
        return None
    cfg = json.loads(OPENCODE_JSON.read_text())
    providers = cfg.get("provider", {})
    if "mts-gemma4" not in providers:
        return None
    p = providers["mts-gemma4"]
    models = p.get("models", {})
    if not models:
        return None
    model_id = next(iter(models.keys()))
    return ServeEndpoint(
        base_url=p["options"]["baseURL"],
        api_key=p["options"].get("apiKey", "sk-local"),
        model_id=model_id,
    )


def _runtime_alive(endpoint: ServeEndpoint | None) -> bool:
    if endpoint is None:
        return False
    try:
        import httpx
    except ImportError:
        return False
    try:
        r = httpx.get(f"{str(endpoint.base_url).rstrip('/')}/models", timeout=3.0)
        return r.status_code == 200
    except Exception:
        return False


@pytest.fixture(scope="session")
def direct_alive(direct_endpoint: ServeEndpoint | None) -> bool:
    return _runtime_alive(direct_endpoint)


@pytest.fixture(scope="session")
def client_alive(client_endpoint: ServeEndpoint | None) -> bool:
    return _runtime_alive(client_endpoint)
