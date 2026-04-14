"""Pydantic types for the proof-carrying install stack.

Curry-Howard frame: each class below is a *type*. Each test in tests/test_lN_*.py
constructs an *inhabitant* (a value of that type) from observable runtime state.
A construction that type-checks is a proof that the layer's predicate holds.
"""
from __future__ import annotations

import hashlib
import os
import re
from enum import Enum
from pathlib import Path
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field, HttpUrl, field_validator, model_validator


REPO_ROOT = Path(__file__).resolve().parent.parent
MODELS_CONF = REPO_ROOT / "models.conf"
OPENCODE_JSON = REPO_ROOT / "opencode.json"
ROLE_CACHE = Path("/tmp/mts/role.json")


class Role(str, Enum):
    serve = "serve"
    orchestrator = "orchestrator"


class Quant(str, Enum):
    Q4_K_M = "Q4_K_M"
    Q4_K_XL = "Q4_K_XL"
    UD_Q4_K_XL = "UD-Q4_K_XL"
    UD_Q4_K_M = "UD-Q4_K_M"
    Q5_K_M = "Q5_K_M"
    Q8_0 = "Q8_0"


class Gemma4Config(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)

    repo: str = Field(pattern=r"^[a-zA-Z0-9_.-]+/[a-zA-Z0-9_.-]+$")
    file: str = Field(pattern=r"^[a-zA-Z0-9_.-]+\.gguf$")
    mmproj: str = Field(pattern=r"^[a-zA-Z0-9_.-]+\.gguf$")
    quant: Quant
    ctx: int = Field(ge=8192, le=1_048_576)
    sha256: str | None = Field(default=None, pattern=r"^[0-9a-f]{64}$")

    @property
    def model_dir(self) -> Path:
        return Path(os.environ.get("MODEL_DIR", "/mnt/data/models"))

    @property
    def weight_path(self) -> Path:
        return self.model_dir / self.file

    @property
    def mmproj_path(self) -> Path:
        return self.model_dir / self.mmproj

    @property
    def ollama_tag(self) -> str:
        return f"{self.file.removesuffix('.gguf')}:latest"


class ModalConfig(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)

    base_url: HttpUrl
    api_key: str = Field(min_length=8)


class TunnelConfig(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)

    host: str = Field(min_length=1)
    port: int = Field(ge=1, le=65535)
    api_key: str = Field(min_length=4)


class ModelsConfig(BaseModel):
    """Typed mirror of models.conf. `zr` must never regenerate anything
    downstream until this model parses cleanly."""
    model_config = ConfigDict(extra="forbid", frozen=True)

    active: Literal["gemma4", "modal"]
    gemma4: Gemma4Config
    modal: ModalConfig | None = None
    tunnel: TunnelConfig | None = None
    exa_api_key: str | None = None

    @model_validator(mode="after")
    def _active_must_be_configured(self) -> ModelsConfig:
        if self.active == "modal" and self.modal is None:
            raise ValueError("MODEL=modal but no MODAL_* keys set")
        return self

    @classmethod
    def load(cls, path: Path | None = None) -> ModelsConfig:
        path = path or MODELS_CONF
        text = path.read_text()
        env: dict[str, str] = {}
        for line in text.splitlines():
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            m = re.match(r"^([A-Z0-9_]+)=(.*)$", line)
            if m:
                env[m.group(1)] = m.group(2).strip().strip('"').strip("'")
        return cls._from_env(env)

    @classmethod
    def _from_env(cls, env: dict[str, str]) -> ModelsConfig:
        gemma4 = Gemma4Config(
            repo=env.get("GEMMA4_REPO", "unsloth/gemma-4-31B-it-GGUF"),
            file=env.get("GEMMA4_FILE", "gemma-4-31B-it-UD-Q4_K_XL.gguf"),
            mmproj=env.get("GEMMA4_MMPROJ", "mmproj-gemma-4-31B-F16.gguf"),
            quant=Quant(env.get("GEMMA4_QUANT", "UD-Q4_K_XL")),
            ctx=int(env.get("GEMMA4_CTX", "262144")),
            sha256=env.get("GEMMA4_SHA256") or None,
        )
        modal = None
        if env.get("MODAL_BASE_URL") and env.get("MODAL_API_KEY"):
            modal = ModalConfig(
                base_url=env["MODAL_BASE_URL"],
                api_key=env["MODAL_API_KEY"],
            )
        tunnel = None
        if env.get("RATHOLE_HOST"):
            tunnel = TunnelConfig(
                host=env["RATHOLE_HOST"],
                port=int(env.get("RATHOLE_PORT", "11435")),
                api_key=env.get("RATHOLE_API_KEY", "mts_secret_token"),
            )
        return cls(
            active=env.get("MODEL", "gemma4"),  # type: ignore[arg-type]
            gemma4=gemma4,
            modal=modal,
            tunnel=tunnel,
            exa_api_key=env.get("EXA_API_KEY") or None,
        )


class ServeEndpoint(BaseModel):
    """A reachable OpenAI-compatible inference endpoint."""
    model_config = ConfigDict(extra="forbid", frozen=True)

    base_url: HttpUrl
    api_key: str = Field(min_length=1)
    model_id: str = Field(min_length=1)

    @field_validator("base_url")
    @classmethod
    def _must_end_in_v1(cls, v: HttpUrl) -> HttpUrl:
        s = str(v).rstrip("/")
        if not s.endswith("/v1"):
            raise ValueError(f"base_url must terminate at /v1, got {s}")
        return v


class CapabilityReport(BaseModel):
    """Proof that L5 holds: the model actually does text, vision, tools."""
    model_config = ConfigDict(extra="forbid", frozen=True)

    text_ok: bool
    text_sample: str = Field(min_length=1, max_length=4000)
    vision_ok: bool
    vision_sample: str = Field(min_length=1, max_length=4000)
    tool_ok: bool
    tool_call_name: str
    tool_call_args: dict[str, Any]

    @model_validator(mode="after")
    def _all_three_required(self) -> CapabilityReport:
        if not (self.text_ok and self.vision_ok and self.tool_ok):
            raise ValueError(
                f"capability incomplete: text={self.text_ok} "
                f"vision={self.vision_ok} tool={self.tool_ok}"
            )
        return self


class ProofResult(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)

    layer: int = Field(ge=0, le=7)
    name: str
    status: Literal["pass", "fail", "skip"]
    duration_ms: int = Field(ge=0)
    proof_path: str
    message: str = ""


class ProofTranscript(BaseModel):
    model_config = ConfigDict(extra="forbid")

    role: Role
    active_model: str
    results: list[ProofResult]

    @property
    def green(self) -> bool:
        return all(r.status != "fail" for r in self.results)

    def summary(self) -> str:
        glyph = {"pass": "✓", "fail": "✗", "skip": "·"}
        lines = [f"role={self.role.value}  model={self.active_model}"]
        for r in self.results:
            lines.append(
                f"  L{r.layer} {glyph[r.status]} {r.name:<12} "
                f"{r.duration_ms:>6}ms  {r.message}"
            )
        lines.append("GREEN" if self.green else "RED")
        return "\n".join(lines)


def file_sha256(path: Path, bufsize: int = 1 << 20) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        while chunk := f.read(bufsize):
            h.update(chunk)
    return h.hexdigest()
