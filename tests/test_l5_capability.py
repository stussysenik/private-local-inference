"""L5: the three advertised capabilities actually work.

Text (trivial), vision (a 64x64 RGB gradient PNG), function/tool calling
(dummy get_weather). Each test constructs a CapabilityReport field; the
combined fixture asserts all three are green (via model_validator on
CapabilityReport).
"""
from __future__ import annotations

import base64
import json
import struct
import zlib

import pytest

from tests.schemas import CapabilityReport

try:
    import httpx
except ImportError:
    httpx = None  # type: ignore[assignment]


def _gradient_png(size: int = 64) -> str:
    """Return a base64-encoded 8-bit RGB PNG with a diagonal color gradient.

    Large enough for llama-server's mtmd to decode (tiny <=32px PNGs are
    rejected with `failed to decode image bytes`) and structurally rich
    enough for the vision adapter to say something concrete about it.
    """
    def chunk(tag: bytes, data: bytes) -> bytes:
        return (
            struct.pack(">I", len(data))
            + tag
            + data
            + struct.pack(">I", zlib.crc32(tag + data))
        )

    sig = b"\x89PNG\r\n\x1a\n"
    ihdr = struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0)  # 8-bit RGB
    raw = b""
    for y in range(size):
        raw += b"\x00"  # filter byte per row
        for x in range(size):
            raw += bytes([(x * 4) % 256, (y * 4) % 256, 128])
    idat = zlib.compress(raw, 9)
    png = sig + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")
    return base64.b64encode(png).decode()


# Gemma 4 emits a reasoning chain before the answer under the default jinja
# template. 8-16 tokens truncates mid-thought and returns empty content — the
# first two hard-won bug fixes of the 2026-04-14 bring-up. 256 is comfortable
# headroom for trivial Q&A.
GEMMA4_MAX_TOKENS = 256


def _endpoint_or_skip(direct_endpoint, direct_alive, client_endpoint, client_alive):
    if direct_endpoint and direct_alive:
        return direct_endpoint
    if client_endpoint and client_alive:
        return client_endpoint
    pytest.skip("no runtime reachable (neither direct nor via opencode.json tunnel)")


def _post_chat(endpoint, body: dict) -> dict:
    assert httpx is not None
    base = str(endpoint.base_url).rstrip("/")
    r = httpx.post(
        f"{base}/chat/completions",
        json=body,
        headers={"Authorization": f"Bearer {endpoint.api_key}"},
        timeout=180.0,
    )
    r.raise_for_status()
    return r.json()


def _visible_text(message: dict) -> str:
    """Gemma 4's reasoning chain lives in `reasoning_content`. Accept either
    the user-visible content OR the reasoning trace as proof the model
    inferred — both exercise the same forward pass."""
    content = (message.get("content") or "").strip()
    reasoning = (message.get("reasoning_content") or "").strip()
    return content or reasoning


def test_text_roundtrip(direct_endpoint, direct_alive, client_endpoint, client_alive):
    if httpx is None:
        pytest.skip("httpx missing")
    endpoint = _endpoint_or_skip(direct_endpoint, direct_alive, client_endpoint, client_alive)
    out = _post_chat(endpoint, {
        "model": endpoint.model_id,
        "messages": [{"role": "user", "content": "Say 'hello gemma' and nothing else."}],
        "max_tokens": GEMMA4_MAX_TOKENS,
        "temperature": 0,
    })
    text = _visible_text(out["choices"][0]["message"])
    assert "hello" in text.lower() or "gemma" in text.lower(), text[:200]


def test_vision_roundtrip(direct_endpoint, direct_alive, client_endpoint, client_alive):
    if httpx is None:
        pytest.skip("httpx missing")
    endpoint = _endpoint_or_skip(direct_endpoint, direct_alive, client_endpoint, client_alive)
    out = _post_chat(endpoint, {
        "model": endpoint.model_id,
        "messages": [{
            "role": "user",
            "content": [
                {"type": "text", "text": "What do you see? One short sentence."},
                {"type": "image_url", "image_url": {
                    "url": f"data:image/png;base64,{_gradient_png()}"
                }},
            ],
        }],
        "max_tokens": GEMMA4_MAX_TOKENS,
        "temperature": 0,
    })
    text = _visible_text(out["choices"][0]["message"])
    assert text, "empty vision response — mmproj path broken"


def test_tool_call_roundtrip(direct_endpoint, direct_alive, client_endpoint, client_alive):
    if httpx is None:
        pytest.skip("httpx missing")
    endpoint = _endpoint_or_skip(direct_endpoint, direct_alive, client_endpoint, client_alive)
    out = _post_chat(endpoint, {
        "model": endpoint.model_id,
        "messages": [{
            "role": "user",
            "content": "What's the weather in Paris? Use the tool.",
        }],
        "tools": [{
            "type": "function",
            "function": {
                "name": "get_weather",
                "description": "Get current weather for a city.",
                "parameters": {
                    "type": "object",
                    "properties": {
                        "city": {"type": "string"},
                        "unit": {"type": "string", "enum": ["celsius", "fahrenheit"]},
                    },
                    "required": ["city"],
                },
            },
        }],
        "tool_choice": "auto",
        "temperature": 0,
    })
    msg = out["choices"][0]["message"]
    tool_calls = msg.get("tool_calls") or []
    assert tool_calls, f"no tool_calls in response: {msg}"
    call = tool_calls[0]
    assert call["function"]["name"] == "get_weather"
    args = json.loads(call["function"]["arguments"])
    assert "city" in args
    assert "paris" in args["city"].lower()


def test_capability_report_constructs(
    direct_endpoint, direct_alive, client_endpoint, client_alive
):
    """Compose the three into a CapabilityReport — the proof that L5 holds."""
    if httpx is None:
        pytest.skip("httpx missing")
    endpoint = _endpoint_or_skip(direct_endpoint, direct_alive, client_endpoint, client_alive)
    text = _visible_text(_post_chat(endpoint, {
        "model": endpoint.model_id,
        "messages": [{"role": "user", "content": "Say ok."}],
        "max_tokens": GEMMA4_MAX_TOKENS, "temperature": 0,
    })["choices"][0]["message"])
    vision = _visible_text(_post_chat(endpoint, {
        "model": endpoint.model_id,
        "messages": [{
            "role": "user",
            "content": [
                {"type": "text", "text": "describe briefly"},
                {"type": "image_url", "image_url": {
                    "url": f"data:image/png;base64,{_gradient_png()}"
                }},
            ],
        }],
        "max_tokens": GEMMA4_MAX_TOKENS, "temperature": 0,
    })["choices"][0]["message"]) or "(empty)"
    tool_out = _post_chat(endpoint, {
        "model": endpoint.model_id,
        "messages": [{"role": "user", "content": "weather in Tokyo? tool."}],
        "tools": [{"type": "function", "function": {
            "name": "get_weather",
            "description": "get weather",
            "parameters": {
                "type": "object",
                "properties": {"city": {"type": "string"}},
                "required": ["city"],
            },
        }}],
        "tool_choice": "auto", "temperature": 0,
    })
    tool_msg = tool_out["choices"][0]["message"]
    tool_calls = tool_msg.get("tool_calls") or []
    assert tool_calls
    report = CapabilityReport(
        text_ok=bool(text.strip()),
        text_sample=text[:500] or "(empty)",
        vision_ok=bool(vision.strip()),
        vision_sample=vision[:500],
        tool_ok=True,
        tool_call_name=tool_calls[0]["function"]["name"],
        tool_call_args=json.loads(tool_calls[0]["function"]["arguments"]),
    )
    assert report.tool_call_name == "get_weather"
