"""L0: the devShell / environment has the tools we depend on.

Proof term: for each required tool T, shutil.which(T) is not None, OR an equivalent
capability is importable. Failure is loud and tells the user what Nix package to add.
"""
from __future__ import annotations

import importlib
import shutil
import sys

import pytest


PY_REQUIRED = ["pydantic", "httpx", "pytest"]
PY_NICE_TO_HAVE = ["huggingface_hub", "hf_transfer", "rich"]
BIN_REQUIRED = ["python3", "git", "curl", "jq"]
BIN_ROLE_SERVE = ["ollama", "nvidia-smi"]
BIN_ROLE_ANY = ["julia"]


@pytest.mark.parametrize("mod", PY_REQUIRED)
def test_python_required(mod: str) -> None:
    importlib.import_module(mod)


def test_python_version() -> None:
    assert sys.version_info >= (3, 12), (
        f"python >= 3.12 required; got {sys.version_info}"
    )


@pytest.mark.parametrize("mod", PY_NICE_TO_HAVE)
def test_python_nice_to_have(mod: str) -> None:
    try:
        importlib.import_module(mod)
    except ImportError:
        pytest.skip(f"{mod} not installed — outside Nix devShell?")


@pytest.mark.parametrize("binary", BIN_REQUIRED)
def test_binary_present(binary: str) -> None:
    assert shutil.which(binary), f"{binary} missing — add to flake.nix buildInputs"


@pytest.mark.parametrize("binary", BIN_ROLE_ANY)
def test_binary_any_role(binary: str) -> None:
    if not shutil.which(binary):
        pytest.skip(f"{binary} not in PATH — fine outside Nix devShell")


@pytest.mark.parametrize("binary", BIN_ROLE_SERVE)
def test_binary_serve_role(binary: str, role) -> None:
    from tests.schemas import Role
    if role is not Role.serve:
        pytest.skip(f"{binary} only required on serve role")
    assert shutil.which(binary), f"{binary} missing on serve role"
