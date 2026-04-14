"""L7: opencode.json is shaped the way opencode + our schema both want it."""
from __future__ import annotations

import json

import pytest

from tests.schemas import OPENCODE_JSON, ModelsConfig, ServeEndpoint


def test_opencode_json_exists() -> None:
    assert OPENCODE_JSON.exists(), "opencode.json missing — run `zr`"


def test_opencode_json_parses() -> None:
    json.loads(OPENCODE_JSON.read_text())


def test_opencode_advertises_gemma4(models_config: ModelsConfig) -> None:
    cfg = json.loads(OPENCODE_JSON.read_text())
    providers = cfg.get("provider", {})
    assert "mts-gemma4" in providers, "mts-gemma4 provider missing"
    p = providers["mts-gemma4"]
    assert p["options"]["baseURL"]
    model_id = models_config.gemma4.file.removesuffix(".gguf")
    # Provider model keys and default model should reference gemma-4
    assert any("gemma-4" in k for k in p["models"])
    assert "gemma-4" in cfg.get("model", "")


def test_opencode_client_endpoint_typechecks() -> None:
    cfg = json.loads(OPENCODE_JSON.read_text())
    p = cfg["provider"]["mts-gemma4"]
    ServeEndpoint(
        base_url=p["options"]["baseURL"],
        api_key=p["options"].get("apiKey", "sk-local"),
        model_id=next(iter(p["models"].keys())),
    )
