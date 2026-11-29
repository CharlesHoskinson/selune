"""Typecheck named state predicates and bind the exact JSON bytes consumed by Veil."""

from __future__ import annotations

import hashlib
import json
import re
import subprocess
import tempfile
from pathlib import Path


def _quint_stdout(argv: list[str], base: Path) -> bytes:
    # Quint 0.35 can truncate large JSON on a pipe at process exit. A file
    # descriptor keeps Node's writes synchronous, just as Veil's loader does.
    try:
        with tempfile.TemporaryFile() as out, tempfile.TemporaryFile() as err:
            proc = subprocess.run(
                ["quint", *argv],
                cwd=base,
                stdin=subprocess.DEVNULL,
                stdout=out,
                stderr=err,
                timeout=180,
                check=False,
            )
            out.seek(0)
            if proc.returncode:
                err.seek(0)
                detail = (err.read(1600) or out.read(1600)).decode("utf-8", "replace")
                raise ValueError(f"Quint exited {proc.returncode}: {detail.strip()}")
            return out.read()
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise ValueError(f"Quint unavailable: {exc}") from exc


def _one(fields: dict, key: str) -> str:
    values = fields.get(key, [])
    if len(values) != 1 or len(values[0]) != 1:
        raise ValueError(f"expected one {key}")
    return values[0][0]


def _artifact(base: Path, fields: dict, key: str) -> tuple[Path, str]:
    values = fields.get(key, [])
    if len(values) != 1 or len(values[0]) != 3 or values[0][1] != "sha256":
        raise ValueError(f"expected {key} path sha256 digest")
    name, _, digest = values[0]
    target = (base / name).resolve()
    try:
        actual = hashlib.sha256(target.read_bytes()).hexdigest()
    except OSError as exc:
        raise ValueError(f"{key} unavailable: {name}") from exc
    if actual != digest:
        raise ValueError(f"stale {key}: {name}")
    return target, digest


def _predicates(raw: bytes, main: str, names: list[str]) -> None:
    """Resolve each synthetic q::inv argument through the compiler's symbol table."""
    try:
        ir = json.loads(raw)
        if ir["main"] != main or ir["errors"] or ir["invariants"] != [",".join(names)]:
            raise ValueError("unexpected Quint main, errors or invariant selection")
        declarations = next(
            m["declarations"] for m in ir["modules"] if m["name"] == main
        )
        selection = next(d["expr"] for d in declarations if d.get("name") == "q::inv")
        args = selection["args"]
        if selection["opcode"] != "and" or [a.get("name") for a in args] != names:
            raise ValueError("Quint did not resolve the requested named predicates")
        for arg in args:
            ref = str(arg["id"])
            decl = ir["table"][ref]
            qualifier = decl.get("qualifier")
            if (
                arg["kind"] != "name"
                or decl["kind"] != "def"
                or qualifier not in ("val", "pureval", "def", "puredef")
                or ir["types"][ref]["type"]["kind"] != "bool"
            ):
                raise ValueError(f"{arg['name']} is not a Boolean state predicate")
    except (
        KeyError,
        StopIteration,
        TypeError,
        AttributeError,
        json.JSONDecodeError,
    ) as exc:
        raise ValueError("unexpected or incomplete Quint JSON IR") from exc


def _conjunctions(raw: bytes, main: str, fields: dict) -> None:
    rows = fields.get("conjunction", [])
    if not rows:
        return
    ir = json.loads(raw)
    decls = next(m["declarations"] for m in ir["modules"] if m["name"] == main)
    selection = next(d["expr"] for d in decls if d.get("name") == "q::inv")
    table = ir["table"]
    selected = {a["name"]: table[str(a["id"])] for a in selection["args"]}
    for name, equal, *parts in rows:
        components = [v for v in parts if v != ","]
        if (
            equal != "="
            or not components
            or name in components
            or name not in selected
            or len(components) != len(set(components))
            or not set(components) <= selected.keys()
        ):
            raise ValueError(f"invalid conjunction declaration: {name}")
        target = {selected[key]["id"] for key in components}

        def leaves(expr, seen, target=target, name=name):
            if expr["kind"] == "app" and expr["opcode"] == "and":
                return [v for item in expr["args"] for v in leaves(item, seen)]
            if expr["kind"] == "name":
                declaration = table[str(expr["id"])]
                decl_id = declaration["id"]
                if decl_id in target:
                    return [decl_id]
                if decl_id not in seen and declaration.get("kind") == "def":
                    return leaves(declaration["expr"], seen | {decl_id})
            raise ValueError(f"compiled {name} is not the declared conjunction")

        observed = leaves(selected[name]["expr"], {selected[name]["id"]})
        if len(observed) != len(target) or set(observed) != target:
            raise ValueError(f"compiled {name} differs from its declared conjuncts")


def verify_quint(
    base: Path, fields: dict[str, list[list[str]]], fresh: bool = True
) -> dict:
    """Validate source, tool version, and any compiled-IR or proof-file pins.

    Checks always compile current source and transitive imports. A pinned IR is
    optional for a model-only declaration and required by the proof checker for
    an inductive proof. This function does not award proof or witness credit.
    """
    base = Path(base).resolve()
    path, _ = _artifact(base, fields, "file")
    main = _one(fields, "main")
    version = _one(fields, "version")
    if _quint_stdout(["--version"], base).decode().strip() != version:
        raise ValueError(f"expected Quint {version}")

    def names_for(key: str) -> list[str]:
        return [
            name
            for row in fields.get(key, [])
            for word in row
            for name in word.split(",")
            if name
        ]

    checks = names_for("checks")
    extra = names_for("witness") + names_for("state-constraint")
    names = list(dict.fromkeys(checks + extra))
    if not checks or len(checks) != len(set(checks)):
        raise ValueError("checks must be nonempty and unique")
    if not all(
        re.fullmatch(r"[A-Za-z_][A-Za-z_0-9]*(?:::[A-Za-z_][A-Za-z_0-9]*)*", n)
        for n in [main, *names]
    ):
        raise ValueError("expected a Quint declaration name")
    args = [
        "compile",
        "--target",
        "json",
        "--flatten=false",
        "--main",
        main,
        "--init",
        "init",
        "--step",
        "step",
        "--invariant",
    ]

    def compile_for(selected: list[str]) -> bytes:
        raw = _quint_stdout([*args, ",".join(selected), str(path)], base)
        _predicates(raw, main, selected)
        return raw

    compiled = compile_for(checks)
    _conjunctions(compiled, main, fields)
    digest = hashlib.sha256(compiled).hexdigest()
    if fields.get("ir"):
        _, expected = _artifact(base, fields, "ir")
        if digest != expected:
            raise ValueError("stale Quint IR: current compilation differs from its pin")
    if fields.get("proofs"):
        _artifact(base, fields, "proofs")
    if names != checks:
        compile_for(names)
    return {
        "ir_hash": digest,
        "main": main,
        "predicates": names,
        "invariants": {name: "holds% " + name for name in checks},
    }
