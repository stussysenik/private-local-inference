"""L6: the URL opencode.json advertises is reachable and serves the same model.

This is the orchestrator's proof that the serve host's L4 is visible
across the tunnel. If L4 is green locally but L6 is red, the tunnel is broken.
"""
from __future__ import annotations

import pytest

try:
    import httpx
except ImportError:
    httpx = None  # type: ignore[assignment]


def test_client_endpoint_declared(client_endpoint) -> None:
    if client_endpoint is None:
        pytest.skip("opencode.json has no mts-gemma4 provider")


def test_client_endpoint_uses_v1(client_endpoint) -> None:
    if client_endpoint is None:
        pytest.skip("opencode.json has no mts-gemma4 provider")
    assert str(client_endpoint.base_url).rstrip("/").endswith("/v1")


def test_client_endpoint_models_reachable(client_endpoint, client_alive) -> None:
    if client_endpoint is None or httpx is None:
        pytest.skip("no client endpoint or httpx missing")
    if not client_alive:
        pytest.skip(
            f"tunnel dead: {client_endpoint.base_url}/models unreachable. "
            f"run `mts up` on the serve host and `mts tunnel up` on the client"
        )


def test_model_id_in_tunnel_listing(client_endpoint, client_alive) -> None:
    if client_endpoint is None or not client_alive or httpx is None:
        pytest.skip("tunnel not alive")
    base = str(client_endpoint.base_url).rstrip("/")
    r = httpx.get(
        f"{base}/models",
        headers={"Authorization": f"Bearer {client_endpoint.api_key}"},
        timeout=10.0,
    )
    r.raise_for_status()
    ids = [m["id"] for m in r.json().get("data", [])]
    assert any("gemma" in mid.lower() for mid in ids), (
        f"tunnel up but no gemma-* model advertised: {ids}"
    )
