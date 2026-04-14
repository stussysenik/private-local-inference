"""L4: runtime is up and serving the expected model."""
from __future__ import annotations

import pytest

try:
    import httpx
except ImportError:
    httpx = None  # type: ignore[assignment]


def test_models_list_reachable(direct_endpoint, direct_alive) -> None:
    if direct_endpoint is None:
        pytest.skip("not serve role")
    if not direct_alive:
        pytest.skip(
            "local runtime not up on :11434 — "
            "run `mts serve gemma4` first"
        )


def test_models_list_contains_gemma4(direct_endpoint, direct_alive) -> None:
    if direct_endpoint is None or not direct_alive or httpx is None:
        pytest.skip("runtime not up or httpx missing")
    base = str(direct_endpoint.base_url).rstrip("/")
    r = httpx.get(f"{base}/models", timeout=5.0)
    r.raise_for_status()
    body = r.json()
    ids = [m["id"] for m in body.get("data", [])]
    assert any("gemma-4" in mid.lower() for mid in ids), (
        f"no gemma-4-* model in /v1/models: {ids}"
    )


def test_first_completion_nonempty(direct_endpoint, direct_alive) -> None:
    if direct_endpoint is None or not direct_alive or httpx is None:
        pytest.skip("runtime not up or httpx missing")
    base = str(direct_endpoint.base_url).rstrip("/")
    r = httpx.post(
        f"{base}/chat/completions",
        json={
            "model": direct_endpoint.model_id,
            "messages": [{"role": "user", "content": "Print exactly: ok"}],
            # Gemma 4 emits a reasoning chain before the answer under the
            # default jinja template — <=32 tokens truncates mid-thought and
            # returns empty content. 128 is comfortable headroom for this
            # two-token task.
            "max_tokens": 128,
            "temperature": 0,
        },
        headers={"Authorization": f"Bearer {direct_endpoint.api_key}"},
        timeout=120.0,
    )
    r.raise_for_status()
    choice = r.json()["choices"][0]
    msg = choice["message"]
    content = (msg.get("content") or "").strip()
    # Accept either visible content or a non-empty reasoning trace — both
    # prove the model loaded and inferred end-to-end.
    reasoning = (msg.get("reasoning_content") or "").strip()
    assert content or reasoning, (
        f"empty completion — runtime broken (finish={choice.get('finish_reason')})"
    )
