#!/usr/bin/env python3
"""Host runner & parser adapter for MoonBit 1.0 RC1 (`moon` & `moon ide`).

Enforces pinned reproducible environment (`LC_ALL=C`, `TZ=UTC`, `NO_COLOR=1`,
`PATH=$HOME/.moon/bin:...`), wraps `moon check`, `moon test`, `moon info`,
`moon prove`, and all 9 `moon ide` commands, parses outputs into canonical JSON,
and implements the M0 3-run reproducibility acceptance gate.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any

DEFAULT_LOCK_PATH = Path(__file__).resolve().parents[3] / "toolchain.lock"
DEFAULT_MOON_BIN = Path.home() / ".moon" / "bin"


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def toolchain_digest(lock_path: Path = DEFAULT_LOCK_PATH) -> str:
    raw = lock_path.read_bytes().replace(b"\r\n", b"\n")
    return f"tc:sha256:{sha256_bytes(raw)}"


def pinned_env(extra: dict[str, str] | None = None) -> dict[str, str]:
    env = os.environ.copy()
    moon_bin = str(DEFAULT_MOON_BIN)
    cur_path = env.get("PATH", "")
    parts = [p for p in cur_path.split(":") if p]
    if moon_bin not in parts:
        env["PATH"] = f"{moon_bin}:{cur_path}" if cur_path else moon_bin
    env["LC_ALL"] = "C"
    env["TZ"] = "UTC"
    env["NO_COLOR"] = "1"
    if extra:
        env.update(extra)
    return env


def run_moon(
    args: list[str],
    cwd: Path,
    timeout_s: int = 120,
) -> dict[str, Any]:
    proc = subprocess.run(
        ["moon", *args],
        cwd=str(cwd),
        env=pinned_env(),
        capture_output=True,
        text=True,
        timeout=timeout_s,
    )
    return {
        "cmd": ["moon", *args],
        "cwd": str(cwd),
        "exit_code": proc.returncode,
        "stdout": proc.stdout,
        "stderr": proc.stderr,
    }


def parse_range(raw: str) -> dict[str, dict[str, int]] | None:
    m = re.fullmatch(r"\s*(\d+):(\d+)-(\d+):(\d+)\s*", raw)
    if not m:
        return None
    return {
        "start": {"line": int(m.group(1)), "col": int(m.group(2))},
        "end": {"line": int(m.group(3)), "col": int(m.group(4))},
    }


def parse_check_output(combined: str) -> dict[str, Any]:
    diagnostics: list[dict[str, Any]] = []
    warnings = 0
    errors = 0
    up_to_date = False
    for line in combined.replace("\r\n", "\n").splitlines():
        s = line.strip()
        if not s:
            continue
        if s.startswith("{"):
            try:
                obj = json.loads(s)
            except json.JSONDecodeError:
                continue
            if obj.get("$message_type") == "diagnostic":
                lvl = obj.get("level", "")
                if lvl == "error":
                    errors += 1
                elif lvl == "warning":
                    warnings += 1
                diagnostics.append(
                    {
                        "level": lvl,
                        "error_code": obj.get("error_code", 0),
                        "path": obj.get("path", ""),
                        "range": parse_range(obj.get("loc", "")) if obj.get("loc") else None,
                        "message": obj.get("message", ""),
                        "context": obj.get("context", ""),
                    }
                )
        elif s.startswith("Finished. moon:"):
            up_to_date = True
    return {
        "diagnostics": diagnostics,
        "warning_count": warnings,
        "error_count": errors,
        "up_to_date": up_to_date,
    }


def parse_test_output(combined: str) -> dict[str, Any]:
    failures: list[dict[str, Any]] = []
    total = passed = failed = 0
    for line in combined.replace("\r\n", "\n").splitlines():
        s = line.strip()
        if s.startswith("{"):
            try:
                obj = json.loads(s)
            except json.JSONDecodeError:
                continue
            if "test_name" in obj and "package" in obj:
                failures.append(obj)
        else:
            m = re.search(r"Total tests:\s*(\d+),\s*passed:\s*(\d+),\s*failed:\s*(\d+)", s)
            if m:
                total, passed, failed = int(m.group(1)), int(m.group(2)), int(m.group(3))
    return {"total": total, "passed": passed, "failed": failed, "failures": failures}


def parse_prove_output(exit_code: int, combined: str) -> dict[str, Any]:
    diagnostics = parse_check_output(combined)["diagnostics"]
    missing_solver = None
    raw_error = None
    for line in combined.replace("\r\n", "\n").splitlines():
        s = line.strip()
        if "failed to locate any SMT solver" in s:
            missing_solver = s
            raw_error = s
        elif s.startswith("Error:"):
            raw_error = s
    has_err = any(d["level"] == "error" for d in diagnostics)
    if missing_solver is not None:
        status = "tool-error"
        detail = "missing_solver"
    elif exit_code == 0 and not has_err and raw_error is None:
        status = "proved"
        detail = "ok"
    elif has_err:
        status = "failed"
        detail = "proof_failed"
    else:
        status = "tool-error"
        detail = "prove_error"
    return {
        "status": status,
        "detail": detail,
        "diagnostics": diagnostics,
        "raw_error": raw_error,
    }


def parse_rename_patch(text: str) -> list[dict[str, Any]]:
    patches: list[dict[str, Any]] = []
    cur_path: str | None = None
    cur_hunks: list[dict[str, list[str]]] = []
    in_hunk = False
    removed: list[str] = []
    added: list[str] = []

    def flush_hunk() -> None:
        nonlocal in_hunk, removed, added
        if in_hunk and (removed or added):
            cur_hunks.append({"removed": removed, "added": added})
        removed = []
        added = []
        in_hunk = False

    def flush_file() -> None:
        nonlocal cur_path, cur_hunks
        flush_hunk()
        if cur_path is not None:
            patches.append({"path": cur_path, "hunks": cur_hunks})
        cur_path = None
        cur_hunks = []

    for line in text.replace("\r\n", "\n").splitlines():
        if line == "*** Begin Patch":
            continue
        if line == "*** End Patch":
            flush_file()
            break
        if line.startswith("*** Update File: "):
            flush_file()
            cur_path = line[len("*** Update File: "):].strip()
        elif line.startswith("@@"):
            flush_hunk()
            in_hunk = True
        elif in_hunk:
            if line.startswith("-"):
                removed.append(line[1:])
            elif line.startswith("+"):
                added.append(line[1:])
    if cur_path is not None:
        flush_file()
    return patches


def parse_outline_text(text: str, default_file: str = "") -> list[dict[str, Any]]:
    items: list[dict[str, Any]] = []
    cur_file = default_file
    for line in text.replace("\r\n", "\n").splitlines():
        trimmed = line.strip()
        if not trimmed:
            continue
        if "|" not in line and trimmed.endswith(":"):
            cur_file = trimmed[:-1]
            continue
        if "|" in line:
            lhs, rhs = line.split("|", 1)
            lhs = lhs.strip().lstrip("L")
            if lhs.isdigit():
                items.append(
                    {"file": cur_file, "line": int(lhs), "signature": rhs.strip()}
                )
    return items


def parse_analyze_text(text: str) -> list[dict[str, Any]]:
    items: list[dict[str, Any]] = []
    cur_pkg = ""
    for line in text.replace("\r\n", "\n").splitlines():
        trimmed = line.strip()
        if not trimmed or trimmed.startswith("//"):
            continue
        m_pkg = re.fullmatch(r'package\s+"([^"]+)"', trimmed)
        if m_pkg:
            cur_pkg = m_pkg.group(1)
            continue
        if "//" in trimmed:
            sig, comment = trimmed.split("//", 1)
            sig = sig.strip()
            comment = comment.strip()
            m_u = re.match(r"usage:\s*(\d+)(?:\s*\((\d+)\s+in test\))?", comment)
            if m_u:
                items.append(
                    {
                        "pkg": cur_pkg,
                        "signature": sig,
                        "total_usages": int(m_u.group(1)),
                        "test_usages": int(m_u.group(2)) if m_u.group(2) else None,
                        "note": None,
                    }
                )
            else:
                items.append(
                    {
                        "pkg": cur_pkg,
                        "signature": sig,
                        "total_usages": None,
                        "test_usages": None,
                        "note": comment,
                    }
                )
    return items


def parse_doc_text(text: str) -> dict[str, Any]:
    pkg = ""
    mod_ver: str | None = None
    sigs: list[str] = []
    for line in text.replace("\r\n", "\n").splitlines():
        t = line.strip()
        if not t:
            continue
        m = re.match(r'package\s+"([^"]+)"(?:\s*//\s*(.+))?', t)
        if m:
            pkg = m.group(1)
            mod_ver = m.group(2).strip() if m.group(2) else None
            continue
        if t == "workspace":
            break
        if t.startswith(("pub ", "fn ", "struct ", "enum ", "trait ", "type ")):
            sigs.append(t)
    return {"pkg": pkg, "module_version": mod_ver, "signatures": sigs}


def collect_mbti_digests(root: Path) -> dict[str, dict[str, Any]]:
    result: dict[str, dict[str, Any]] = {}
    for p in sorted(root.rglob("*.mbti")):
        if "_build" in p.parts or ".mooncakes" in p.parts:
            continue
        raw = p.read_bytes()
        rel = p.relative_to(root).as_posix()
        result[rel] = {
            "bytes": len(raw),
            "sha256": sha256_bytes(raw),
        }
    return result


def m0_repro_check(project_dir: Path, runs: int = 3, scratch_root: Path | None = None) -> dict[str, Any]:
    """Run clean `moon check --output-json` + `moon info` N times and prove byte-identical output & .mbti."""
    snapshots: list[dict[str, Any]] = []
    for i in range(1, runs + 1):
        tdir = (
            (scratch_root / f"m0-run-{i}")
            if scratch_root is not None
            else (project_dir / "_build" / f"m0-run-{i}")
        )
        if tdir.exists():
            shutil.rmtree(tdir)
        # Remove existing generated .mbti so each run emits fresh bytes.
        for mbti in list(project_dir.rglob("pkg.generated.mbti")):
            if "_build" not in mbti.parts and ".mooncakes" not in mbti.parts:
                mbti.unlink()
        chk = run_moon(["check", "--output-json", "--target-dir", str(tdir)], project_dir)
        inf = run_moon(["info", "--target-dir", str(tdir)], project_dir)
        mbtis = collect_mbti_digests(project_dir)
        parsed = parse_check_output(chk["stdout"] + "\n" + chk["stderr"])
        # Canonical check output hashes exact stdout+stderr bytes AND structured diagnostics JSON.
        raw_check_bytes = (chk["stdout"] + chk["stderr"]).encode("utf-8")
        snapshots.append(
            {
                "run": i,
                "check_exit": chk["exit_code"],
                "info_exit": inf["exit_code"],
                "check_stdout_stderr_sha256": sha256_bytes(raw_check_bytes),
                "check_parsed_sha256": sha256_bytes(
                    json.dumps(parsed, sort_keys=True).encode("utf-8")
                ),
                "mbti_files": mbtis,
            }
        )
        if tdir.exists():
            shutil.rmtree(tdir)
    # Restore canonical pkg.generated.mbti cleanly at the end.
    first = snapshots[0]
    identical_check_bytes = all(
        s["check_stdout_stderr_sha256"] == first["check_stdout_stderr_sha256"]
        and s["check_exit"] == first["check_exit"]
        for s in snapshots
    )
    identical_parsed = all(
        s["check_parsed_sha256"] == first["check_parsed_sha256"] for s in snapshots
    )
    identical_mbti = all(s["mbti_files"] == first["mbti_files"] for s in snapshots)
    passed = (
        first["check_exit"] == 0
        and first["info_exit"] == 0
        and len(first["mbti_files"]) > 0
        and identical_check_bytes
        and identical_parsed
        and identical_mbti
    )
    return {
        "gate": "M0",
        "toolchain_digest": toolchain_digest(),
        "project_dir": str(project_dir),
        "runs": runs,
        "identical_check_bytes": identical_check_bytes,
        "identical_parsed_diagnostics": identical_parsed,
        "identical_mbti_bytes": identical_mbti,
        "passed": passed,
        "snapshots": snapshots,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Pinned MoonBit 1.0 RC1 host runner")
    parser.add_argument("--cwd", type=Path, default=Path.cwd())
    parser.add_argument("--lock", type=Path, default=DEFAULT_LOCK_PATH)
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_chk = sub.add_parser("check")
    p_chk.add_argument("--frozen", action="store_true")
    p_chk.add_argument("--deny-warn", action="store_true")
    p_chk.add_argument("--target", default=None)
    p_chk.add_argument("--target-dir", default=None)

    p_tst = sub.add_parser("test")
    p_tst.add_argument("--frozen", action="store_true")
    p_tst.add_argument("--filter", default=None)
    p_tst.add_argument("--target", default=None)
    p_tst.add_argument("--target-dir", default=None)

    p_inf = sub.add_parser("info")
    p_inf.add_argument("--frozen", action="store_true")
    p_inf.add_argument("--target", default=None)
    p_inf.add_argument("--target-dir", default=None)

    p_prv = sub.add_parser("prove")
    p_prv.add_argument("--frozen", action="store_true")
    p_prv.add_argument("--why3-config", default=None)
    p_prv.add_argument("--target-dir", default=None)

    p_ide = sub.add_parser("ide")
    p_ide.add_argument(
        "subcmd",
        choices=[
            "peek-def",
            "find-references",
            "rename",
            "hover",
            "outline",
            "analyze",
            "doc",
            "workspace-symbols",
            "codelens",
        ],
    )
    p_ide.add_argument("ide_args", nargs="*")
    p_ide.add_argument("--loc", action="append", default=[])
    p_ide.add_argument("--include-definition", action="store_true")
    p_ide.add_argument("--apply", action="store_true")
    p_ide.add_argument("--no-check", action="store_true")
    p_ide.add_argument("--target", default=None)

    p_m0 = sub.add_parser("m0-repro")
    p_m0.add_argument("--runs", type=int, default=3)
    p_m0.add_argument("--scratch-root", type=Path, default=None)

    ns = parser.parse_args(argv)
    tc_digest = toolchain_digest(ns.lock) if ns.lock.exists() else None

    if ns.cmd == "check":
        args = ["check", "--output-json"]
        if ns.frozen:
            args.append("--frozen")
        if ns.deny_warn:
            args.append("--deny-warn")
        if ns.target:
            args += ["--target", ns.target]
        if ns.target_dir:
            args += ["--target-dir", ns.target_dir]
        raw = run_moon(args, ns.cwd)
        out = {
            "toolchain_digest": tc_digest,
            "exit_code": raw["exit_code"],
            "parsed": parse_check_output(raw["stdout"] + "\n" + raw["stderr"]),
        }
        print(json.dumps(out, sort_keys=True))
        return 0 if raw["exit_code"] == 0 else 1

    if ns.cmd == "test":
        args = ["test", "--test-failure-json"]
        if ns.frozen:
            args.append("--frozen")
        if ns.filter:
            args += ["-f", ns.filter]
        if ns.target:
            args += ["--target", ns.target]
        if ns.target_dir:
            args += ["--target-dir", ns.target_dir]
        raw = run_moon(args, ns.cwd)
        out = {
            "toolchain_digest": tc_digest,
            "exit_code": raw["exit_code"],
            "parsed": parse_test_output(raw["stdout"] + "\n" + raw["stderr"]),
        }
        print(json.dumps(out, sort_keys=True))
        return 0 if raw["exit_code"] == 0 else 1

    if ns.cmd == "info":
        args = ["info"]
        if ns.frozen:
            args.append("--frozen")
        if ns.target:
            args += ["--target", ns.target]
        if ns.target_dir:
            args += ["--target-dir", ns.target_dir]
        raw = run_moon(args, ns.cwd)
        out = {
            "toolchain_digest": tc_digest,
            "exit_code": raw["exit_code"],
            "mbti_files": collect_mbti_digests(ns.cwd),
        }
        print(json.dumps(out, sort_keys=True))
        return 0 if raw["exit_code"] == 0 else 1

    if ns.cmd == "prove":
        args = ["prove", "--output-json"]
        if ns.frozen:
            args.append("--frozen")
        if ns.why3_config:
            args += ["--why3-config", ns.why3_config]
        if ns.target_dir:
            args += ["--target-dir", ns.target_dir]
        raw = run_moon(args, ns.cwd)
        out = {
            "toolchain_digest": tc_digest,
            "exit_code": raw["exit_code"],
            "parsed": parse_prove_output(raw["exit_code"], raw["stdout"] + "\n" + raw["stderr"]),
        }
        print(json.dumps(out, sort_keys=True))
        return 0 if raw["exit_code"] == 0 else 1

    if ns.cmd == "ide":
        subcmd = ns.subcmd
        args = ["ide", subcmd, *ns.ide_args]
        for l in ns.loc:
            args += ["--loc", l]
        if ns.include_definition and subcmd == "find-references":
            args.append("--include-definition")
        if ns.apply and subcmd == "rename":
            args.append("--apply")
        if subcmd in ("peek-def", "find-references", "hover", "workspace-symbols", "codelens"):
            args.append("--json")
        if ns.no_check:
            args.append("--no-check")
        if ns.target:
            args += ["--target", ns.target]
        raw = run_moon(args, ns.cwd)
        parsed: Any
        if subcmd in ("peek-def", "find-references", "hover", "workspace-symbols", "codelens"):
            txt = raw["stdout"].strip()
            parsed = json.loads(txt) if txt else None
        elif subcmd == "rename":
            parsed = parse_rename_patch(raw["stdout"])
        elif subcmd == "outline":
            default_file = ns.ide_args[0] if ns.ide_args else ""
            parsed = parse_outline_text(raw["stdout"], default_file)
        elif subcmd == "analyze":
            parsed = parse_analyze_text(raw["stdout"])
        elif subcmd == "doc":
            parsed = parse_doc_text(raw["stdout"])
        else:
            parsed = raw["stdout"]
        out = {
            "toolchain_digest": tc_digest,
            "subcmd": subcmd,
            "exit_code": raw["exit_code"],
            "parsed": parsed,
            "stderr": raw["stderr"],
        }
        print(json.dumps(out, sort_keys=True))
        return 0 if raw["exit_code"] == 0 else 1

    if ns.cmd == "m0-repro":
        res = m0_repro_check(ns.cwd, runs=ns.runs, scratch_root=ns.scratch_root)
        print(json.dumps(res, indent=2, sort_keys=True))
        return 0 if res["passed"] else 1

    return 2


if __name__ == "__main__":
    sys.exit(main())
