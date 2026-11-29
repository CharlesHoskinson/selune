#!/usr/bin/env python3
"""Host bridge & CLI for hoskinson/agentic_edit (`libs/edit`).

Delegates all EditPlan parsing, OperationLog composition, lexical rewriting,
and semantic ReplayEngine execution to the compiled MoonBit native binary
(`libs/edit/_build/native/debug/build/cmd/cmd.exe`), while orchestrating real
`moon ide rename --apply`, real `moon info` (.mbti InterfaceDigest extraction),
real `moon check` / `moon test`, and Git revision lookups.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

LIBS_EDIT_DIR = Path(__file__).resolve().parent.parent
MOON_BIN_DIR = Path.home() / ".moon" / "bin"
NATIVE_CLI = LIBS_EDIT_DIR / "_build" / "native" / "debug" / "build" / "cmd" / "cmd.exe"


def _tool_env() -> dict[str, str]:
    env = os.environ.copy()
    env["PATH"] = f"{MOON_BIN_DIR}:{env.get('PATH', '')}"
    env["LC_ALL"] = "C"
    env["TZ"] = "UTC"
    return env


def ensure_native_cli() -> Path:
    if NATIVE_CLI.is_file() and os.access(NATIVE_CLI, os.X_OK):
        return NATIVE_CLI
    proc = subprocess.run(
        ["moon", "build", "--target", "native"],
        cwd=str(LIBS_EDIT_DIR),
        env=_tool_env(),
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0 or not NATIVE_CLI.is_file():
        raise RuntimeError(
            f"failed to build hoskinson/agentic_edit native CLI:\n{proc.stdout}\n{proc.stderr}"
        )
    return NATIVE_CLI


def run_native_cli(args: list[str]) -> tuple[int, dict[str, Any]]:
    cli = ensure_native_cli()
    proc = subprocess.run(
        [str(cli), *args],
        env=_tool_env(),
        capture_output=True,
        text=True,
        check=False,
    )
    out = proc.stdout.strip()
    if not out:
        return proc.returncode, {"status": "error", "message": proc.stderr.strip() or "empty CLI output"}
    try:
        return proc.returncode, json.loads(out)
    except json.JSONDecodeError as exc:
        return proc.returncode, {"status": "error", "message": f"invalid CLI JSON: {exc}", "raw": out}


def sha256_hex(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def git_head_revision(repo: Path) -> str:
    proc = subprocess.run(
        ["git", "-C", str(repo), "rev-parse", "HEAD"],
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode == 0 and proc.stdout.strip():
        return f"rev:{proc.stdout.strip()}"
    return "rev:working-tree"


def _strip_comments_and_ws(text: str) -> str:
    # Remove // line comments and collapse whitespace for canonical body digest.
    lines = []
    for line in text.splitlines():
        in_str = False
        esc = False
        cut = len(line)
        for i, ch in enumerate(line):
            if esc:
                esc = False
                continue
            if ch == "\\" and in_str:
                esc = True
                continue
            if ch == '"':
                in_str = not in_str
                continue
            if not in_str and ch == "/" and i + 1 < len(line) and line[i + 1] == "/":
                cut = i
                break
        lines.append(line[:cut])
    return re.sub(r"\s+", " ", "\n".join(lines)).strip()


def _extract_functions_from_mbt(source: str) -> list[tuple[str, str, str]]:
    """Returns list of (fn_name, header_line, body_text) for top-level fn declarations."""
    results: list[tuple[str, str, str]] = []
    fn_re = re.compile(
        r"(?:^|\n)((?:pub(?:\([^)]*\))?\s+|priv\s+|async\s+)*fn\s+(?:\[[^\]]*\]\s+)?([A-Za-z_][A-Za-z0-9_]*(?:::[A-Za-z_][A-Za-z0-9_]*)?)\s*\([^)]*\)[^{]*)\{",
        re.MULTILINE,
    )
    for m in fn_re.finditer(source):
        header = re.sub(r"\s+", " ", m.group(1)).strip()
        name = m.group(2)
        start_brace = m.end() - 1
        depth = 1
        i = start_brace + 1
        in_str = False
        in_char = False
        in_comment = False
        esc = False
        n = len(source)
        while i < n and depth > 0:
            ch = source[i]
            if in_comment:
                if ch == "\n":
                    in_comment = False
            elif in_str:
                if esc:
                    esc = False
                elif ch == "\\":
                    esc = True
                elif ch == '"':
                    in_str = False
            elif in_char:
                if esc:
                    esc = False
                elif ch == "\\":
                    esc = True
                elif ch == "'":
                    in_char = False
            else:
                if ch == "/" and i + 1 < n and source[i + 1] == "/":
                    in_comment = True
                    i += 1
                elif ch == '"':
                    in_str = True
                elif ch == "'":
                    in_char = True
                elif ch == "{":
                    depth += 1
                elif ch == "}":
                    depth -= 1
            i += 1
        body = source[start_brace + 1 : i - 1]
        results.append((name, header, body))
    return results


def _read_mbti_signatures(repo: Path) -> dict[tuple[str, str], str]:
    """Reads pkg.generated.mbti files to extract compiler-resolved interface lines."""
    sigs: dict[tuple[str, str], str] = {}
    for mbti in sorted(repo.rglob("*.mbti")):
        if "_build" in mbti.parts or ".mooncakes" in mbti.parts or ".git" in mbti.parts:
            continue
        rel_dir = mbti.parent.relative_to(repo).as_posix()
        pkg = "root" if rel_dir == "." else rel_dir
        for line in mbti.read_text(encoding="utf-8").splitlines():
            s = line.strip()
            m = re.match(r"pub\s+(?:async\s+)?fn\s+(?:\[[^\]]*\]\s+)?([A-Za-z_][A-Za-z0-9_]*(?:::[A-Za-z_][A-Za-z0-9_]*)?)\b", s)
            if m:
                sigs[(pkg, m.group(1))] = s
    return sigs


def _pkg_dir_for_relpath(rel_path: str) -> str:
    parent = Path(rel_path).parent.as_posix()
    return "root" if parent in {".", ""} else parent


def _parse_moon_pkg_imports(repo: Path, pkg: str) -> list[tuple[str, str]]:
    """Returns list of (import_path, alias) declared in `pkg/moon.pkg`."""
    manifest = (repo / "moon.pkg") if pkg == "root" else (repo / pkg / "moon.pkg")
    if not manifest.is_file():
        return []
    imports: list[tuple[str, str]] = []
    in_import = False
    for raw in manifest.read_text(encoding="utf-8").splitlines():
        s = raw.strip()
        if s.startswith("import") and "{" in s:
            in_import = True
            continue
        if in_import:
            if s.startswith("}"):
                in_import = False
                continue
            m = re.match(r'"([^"]+)"(?:\s+@([A-Za-z_][A-Za-z0-9_/]*))?', s)
            if m:
                imp_path = m.group(1)
                alias = m.group(2) or imp_path.split("/")[-1]
                imports.append((imp_path, alias))
    return imports


def _pkg_imports_target(repo: Path, caller_pkg: str, target_pkg: str) -> bool:
    if caller_pkg == target_pkg:
        return True
    for imp_path, _alias in _parse_moon_pkg_imports(repo, caller_pkg):
        if imp_path == target_pkg or imp_path.endswith("/" + target_pkg):
            return True
    return False


def parse_logical_def_id(logical: str) -> tuple[str, str, str] | None:
    """Parses canonical `def:<pkg>/<kind>/<name>` without dropping multi-segment `<pkg>`."""
    if not logical.startswith("def:"):
        return None
    rest = logical[4:]
    parts = rest.split("/")
    if len(parts) < 3:
        return None
    name = parts[-1]
    kind = parts[-2]
    pkg = "/".join(parts[:-2])
    return pkg, kind, name


def _pkg_matches_target(file_pkg: str, target_pkg: str) -> bool:
    if not target_pkg:
        return True
    if file_pkg == target_pkg:
        return True
    # Allow concise alias `auth` to match `packages/auth` ONLY if unambiguous (checked by caller).
    if file_pkg == f"packages/{target_pkg}":
        return True
    return False


def _find_decl_line_col(source: str, bare_name: str) -> tuple[int, int] | None:
    """Locates 1-based (line, col) of `fn <bare_name>` inside a MoonBit file."""
    pat = re.compile(
        rf"(?:^|\n)(?:pub(?:\([^)]*\))?\s+|priv\s+|async\s+)*fn\s+(?:\[[^\]]*\]\s+)?({re.escape(bare_name)})\b",
        re.MULTILINE,
    )
    m = pat.search(source)
    if not m:
        return None
    offset = m.start(1)
    line = source.count("\n", 0, offset) + 1
    last_nl = source.rfind("\n", 0, offset)
    col = (offset - last_nl) if last_nl >= 0 else (offset + 1)
    return line, col


def resolve_symbol_in_repo(repo: Path, sym: dict[str, Any] | str) -> dict[str, Any]:
    """Resolves a SymbolHandle or `def:<pkg>/<kind>/<name>` string via MoonBit compiler
    (`moon ide workspace-symbols --json` + `moon ide peek-def --json`), strictly preserving
    package qualifiers and failing closed on ambiguity or package mismatch."""
    if isinstance(sym, str):
        parsed = parse_logical_def_id(sym)
        if parsed:
            p_pkg, p_kind, p_name = parsed
            sym_dict: dict[str, Any] = {
                "logical": sym,
                "pkg": p_pkg,
                "name": p_name,
                "kind": p_kind,
                "file": "",
                "loc": None,
                "expected_digest": None,
            }
        elif sym.startswith("@") and "." in sym:
            q, rest = sym[1:].split(".", 1)
            sym_dict = {
                "logical": f"def:{q}/fn/{rest}",
                "pkg": q,
                "name": rest,
                "kind": "fn",
                "file": "",
                "loc": None,
                "expected_digest": None,
            }
        elif "." in sym:
            q, rest = sym.split(".", 1)
            sym_dict = {
                "logical": f"def:{q}/fn/{rest}",
                "pkg": q,
                "name": rest,
                "kind": "fn",
                "file": "",
                "loc": None,
                "expected_digest": None,
            }
        else:
            raise ValueError(
                f"unqualified bare symbol '{sym}' refused: supply canonical def:<pkg>/<kind>/<name> or @pkg.symbol"
            )
    else:
        sym_dict = dict(sym)

    logical = sym_dict.get("logical", "")
    raw_name = sym_dict.get("name", "")
    declared_pkg = sym_dict.get("pkg", "")
    file_hint = sym_dict.get("file", "")

    # Never silently discard a package qualifier in `name`!
    bare_name = raw_name
    name_qual = ""
    if raw_name.startswith("@") and "." in raw_name:
        name_qual, bare_name = raw_name[1:].split(".", 1)
    elif "." in raw_name:
        name_qual, bare_name = raw_name.split(".", 1)

    parsed_lid = parse_logical_def_id(logical) if logical else None
    target_pkg = declared_pkg or (parsed_lid[0] if parsed_lid else "") or name_qual
    if not bare_name and parsed_lid:
        bare_name = parsed_lid[2]

    if name_qual and target_pkg and name_qual != target_pkg and name_qual != target_pkg.split("/")[-1]:
        raise ValueError(
            f"package qualifier mismatch: symbol '{raw_name}' conflicts with target pkg '{target_pkg}'"
        )
    if parsed_lid and target_pkg and parsed_lid[0] != target_pkg and parsed_lid[0] != target_pkg.split("/")[-1] and target_pkg != f"packages/{parsed_lid[0]}":
        raise ValueError(
            f"logical ID '{logical}' conflicts with target pkg '{target_pkg}'"
        )
    if file_hint:
        hint_pkg = _pkg_dir_for_relpath(file_hint)
        if target_pkg and not _pkg_matches_target(hint_pkg, target_pkg):
            raise ValueError(
                f"file '{file_hint}' (pkg '{hint_pkg}') does not belong to target pkg '{target_pkg}'"
            )
        target_pkg = hint_pkg

    if not bare_name:
        raise ValueError(f"cannot resolve empty symbol name from {sym_dict}")

    # Step 1: Compiler-resolved lookup via `moon ide workspace-symbols <bare_name> --json`
    matches: list[tuple[str, int, int]] = []
    ws_proc = subprocess.run(
        ["moon", "ide", "workspace-symbols", bare_name, "--json"],
        cwd=str(repo),
        env=_tool_env(),
        capture_output=True,
        text=True,
        check=False,
    )
    if ws_proc.returncode == 0 and ws_proc.stdout.strip():
        try:
            ws_items = json.loads(ws_proc.stdout)
            if isinstance(ws_items, list):
                for item in ws_items:
                    if item.get("name") != bare_name:
                        continue
                    loc_obj = item.get("location") or {}
                    raw_p = loc_obj.get("path", "")
                    rng = loc_obj.get("range", "")
                    if not raw_p:
                        continue
                    p_obj = Path(raw_p)
                    rel_p = (
                        p_obj.resolve().relative_to(repo.resolve()).as_posix()
                        if p_obj.is_absolute()
                        else Path(raw_p).as_posix().lstrip("./")
                    )
                    item_pkg = _pkg_dir_for_relpath(rel_p)
                    if file_hint and rel_p != file_hint:
                        continue
                    if target_pkg and not _pkg_matches_target(item_pkg, target_pkg):
                        continue
                    m_rng = re.match(r"(\d+):(\d+)-", rng)
                    if m_rng:
                        matches.append((rel_p, int(m_rng.group(1)), int(m_rng.group(2))))
        except json.JSONDecodeError:
            pass

    # Refine to exact package match if both exact and `packages/<short>` matched
    exact_matches = [m for m in matches if _pkg_dir_for_relpath(m[0]) == target_pkg]
    if exact_matches:
        matches = exact_matches

    # Step 2: If loc was explicitly provided and valid inside target_pkg, confirm it
    if not matches and isinstance(sym_dict.get("loc"), dict) and sym_dict["loc"].get("file"):
        lf = sym_dict["loc"]["file"]
        ll = int(sym_dict["loc"].get("line", 0))
        lc = int(sym_dict["loc"].get("col", 0))
        if not target_pkg or _pkg_matches_target(_pkg_dir_for_relpath(lf), target_pkg):
            if ll > 0 and lc > 0:
                matches.append((lf, ll, lc))

    # Step 3: Scoped file declaration lookup inside target_pkg ONLY (never global!)
    if not matches:
        candidates = (
            [repo / file_hint]
            if file_hint and (repo / file_hint).is_file()
            else sorted(repo.rglob("*.mbt"))
        )
        for p in candidates:
            if any(part in {"_build", ".mooncakes", ".git", "target"} for part in p.parts):
                continue
            if p.name.endswith("_test.mbt") or p.name.endswith("_wbtest.mbt"):
                continue
            rel_p = p.relative_to(repo).as_posix()
            p_pkg = _pkg_dir_for_relpath(rel_p)
            if target_pkg and not _pkg_matches_target(p_pkg, target_pkg):
                continue
            lc_found = _find_decl_line_col(p.read_text(encoding="utf-8"), bare_name)
            if lc_found:
                matches.append((rel_p, lc_found[0], lc_found[1]))

    # Deduplicate matches
    unique_matches = sorted(set(matches))
    if len(unique_matches) == 0:
        raise RuntimeError(
            f"compiler resolution failed: symbol '{bare_name}' not found in target package '{target_pkg}'"
        )
    if len(unique_matches) > 1:
        raise RuntimeError(
            f"ambiguous symbol '{bare_name}' in package '{target_pkg}': {unique_matches} (supply explicit pkg or file:line:col)"
        )

    def_file, def_line, def_col = unique_matches[0]
    resolved_pkg = _pkg_dir_for_relpath(def_file)
    # Re-confirm exact definition name column if workspace-symbols pointed to decl start (e.g. `pub fn ...`)
    src_text = (repo / def_file).read_text(encoding="utf-8")
    src_lines = src_text.splitlines()
    if 1 <= def_line <= len(src_lines):
        line_str = src_lines[def_line - 1]
        m_ident = re.search(rf"\b{re.escape(bare_name)}\b", line_str)
        if m_ident:
            def_col = m_ident.start() + 1

    return {
        "logical": logical or f"def:{resolved_pkg}/fn/{bare_name}",
        "pkg": resolved_pkg,
        "name": bare_name,
        "kind": sym_dict.get("kind", "fn"),
        "file": def_file,
        "loc": {"file": def_file, "line": def_line, "col": def_col},
        "expected_digest": sym_dict.get("expected_digest"),
    }


def build_workspace_snapshot(
    repo: Path,
    logical_map: dict[tuple[str, str], str] | None = None,
    run_moon_info: bool = True,
) -> dict[str, Any]:
    """Builds a WorkspaceSnapshot JSON matching hoskinson/agentic_edit with full package-qualified IDs."""
    mbti_sigs: dict[tuple[str, str], str] = {}
    if run_moon_info and (repo / "moon.mod").is_file():
        info_proc = subprocess.run(
            ["moon", "info"],
            cwd=str(repo),
            env=_tool_env(),
            capture_output=True,
            text=True,
            check=False,
        )
        if info_proc.returncode == 0:
            mbti_sigs = _read_mbti_signatures(repo)
    files: dict[str, str] = {}
    defs: list[dict[str, Any]] = []
    seen_logical: set[str] = set()

    for path in sorted(repo.rglob("*")):
        if not path.is_file():
            continue
        if any(p in {"_build", ".mooncakes", ".git", "target"} for p in path.parts):
            continue
        if path.suffix in {".mbt", ".mbti", ".md"} or path.name in {"moon.mod", "moon.pkg", "moon.work"}:
            rel = path.relative_to(repo).as_posix()
            text = path.read_text(encoding="utf-8")
            files[rel] = text
            if path.suffix == ".mbt" and not path.name.endswith("_test.mbt") and not path.name.endswith("_wbtest.mbt"):
                rel_dir = path.parent.relative_to(repo).as_posix()
                pkg = "root" if rel_dir == "." else rel_dir
                short_pkg = pkg.split("/")[-1]
                for fn_name, header, body in _extract_functions_from_mbt(text):
                    logical = None
                    if logical_map:
                        logical = logical_map.get((pkg, fn_name)) or logical_map.get((short_pkg, fn_name))
                    if not logical:
                        # Always use full package path `pkg` so distinct packages with identical
                        # leaf names (e.g. `services/a/util` vs `services/b/util`) NEVER collide!
                        logical = f"def:{pkg}/fn/{fn_name}"
                    if logical in seen_logical:
                        continue
                    seen_logical.add(logical)
                    if_sig = mbti_sigs.get((pkg, fn_name), header)
                    defs.append(
                        {
                            "logical": logical,
                            "pkg": pkg,
                            "name": fn_name,
                            "file": rel,
                            "interface_digest": f"if:sha256:{sha256_hex(if_sig)}",
                            "body_digest": f"body:sha256:{sha256_hex(_strip_comments_and_ws(body))}",
                            "deleted": False,
                        }
                    )
    return {
        "schema": "moonbit-edit-snapshot/1",
        "revision": git_head_revision(repo),
        "defs": defs,
        "files": files,
    }


def apply_rename_via_moon_ide(repo: Path, sym: dict[str, Any] | str, new_name: str) -> dict[str, Any]:
    """Resolves `sym` via compiler (`moon ide workspace-symbols`), previews with exact
    `--loc <file>:<line>:<col>`, verifies patch stays strictly within target package &
    verified importing dependents, and executes `moon ide rename ... --apply`."""
    resolved = resolve_symbol_in_repo(repo, sym)
    target_pkg = resolved["pkg"]
    bare_name = resolved["name"]
    loc = resolved["loc"]
    loc_str = f"{loc['file']}:{loc['line']}:{loc['col']}"
    cmd_base = ["moon", "ide", "rename", bare_name, new_name, "--loc", loc_str]

    preview = subprocess.run(
        cmd_base,
        cwd=str(repo),
        env=_tool_env(),
        capture_output=True,
        text=True,
        check=False,
    )
    if preview.returncode != 0:
        raise RuntimeError(
            f"moon ide rename preview failed ({' '.join(cmd_base)}):\n{preview.stdout}\n{preview.stderr}"
        )

    with tempfile.NamedTemporaryFile("w", suffix=".patch", delete=False, encoding="utf-8") as tf:
        tf.write(preview.stdout)
        patch_path = tf.name
    try:
        rc, parsed = run_native_cli(["parse-rename-patch", patch_path])
    finally:
        os.unlink(patch_path)

    if rc != 0 or parsed.get("status") != "ok":
        raise RuntimeError(f"moon ide rename patch parse failed: {parsed}")

    # Pre-apply scope audit: refuse any edit outside repo, or outside target_pkg and packages importing target_pkg!
    repo_resolved = repo.resolve()
    for f_entry in parsed["files"]:
        raw_p = Path(f_entry["path"])
        try:
            if raw_p.is_absolute():
                touched_rel = raw_p.resolve().relative_to(repo_resolved).as_posix()
            else:
                touched_rel = (repo_resolved / raw_p).resolve().relative_to(repo_resolved).as_posix()
        except ValueError as exc:
            raise RuntimeError(
                f"scope violation: rename patch path '{f_entry['path']}' escapes repository root '{repo_resolved}'"
            ) from exc
        touched_pkg = _pkg_dir_for_relpath(touched_rel)
        if not _pkg_imports_target(repo, touched_pkg, target_pkg):
            raise RuntimeError(
                f"scope violation: rename of '{resolved['logical']}' attempted to modify unrelated package '{touched_pkg}' ({touched_rel})"
            )

    applied = subprocess.run(
        [*cmd_base, "--apply"],
        cwd=str(repo),
        env=_tool_env(),
        capture_output=True,
        text=True,
        check=False,
    )
    if applied.returncode != 0:
        raise RuntimeError(
            f"moon ide rename --apply failed:\n{applied.stdout}\n{applied.stderr}"
        )
    return {
        "command": [*cmd_base, "--apply"],
        "resolved_symbol": resolved,
        "parsed_files": parsed["files"],
        "summary": applied.stdout.strip(),
    }


def verify_moon_workspace(repo: Path) -> dict[str, Any]:
    """Runs real `moon check --output-json` and `moon test` as compiler backstop."""
    chk = subprocess.run(
        ["moon", "check"],
        cwd=str(repo),
        env=_tool_env(),
        capture_output=True,
        text=True,
        check=False,
    )
    tst = subprocess.run(
        ["moon", "test"],
        cwd=str(repo),
        env=_tool_env(),
        capture_output=True,
        text=True,
        check=False,
    )
    return {
        "check_ok": chk.returncode == 0,
        "test_ok": tst.returncode == 0,
        "ok": chk.returncode == 0 and tst.returncode == 0,
        "check_output": (chk.stdout + "\n" + chk.stderr).strip(),
        "test_output": (tst.stdout + "\n" + tst.stderr).strip(),
    }


def apply_plan_to_repo(
    repo: Path,
    plan: dict[str, Any],
    use_moon_ide_rename: bool = True,
    verify: bool = False,
) -> dict[str, Any]:
    """Applies an EditPlan onto a real repo on disk using real `moon ide rename --apply`
    for Rename ops and compiled MoonBit `hoskinson/agentic_edit` for all structural ops."""
    moon_ide_reports: list[dict[str, Any]] = []
    remaining_ops: list[dict[str, Any]] = []
    rename_affected_defs: list[str] = []

    has_renames = any(op.get("op") == "Rename" for op in plan.get("operations", []))
    pre_rename_bodies: dict[str, str] = {}
    if has_renames:
        pre_snap = build_workspace_snapshot(repo, run_moon_info=False)
        for d in pre_snap["defs"]:
            pre_rename_bodies[d["logical"]] = d["body_digest"]

    for op in plan.get("operations", []):
        if use_moon_ide_rename and op.get("op") == "Rename":
            rep = apply_rename_via_moon_ide(repo, op["symbol"], op["new_name"])
            moon_ide_reports.append(rep)
        else:
            remaining_ops.append(op)

    if has_renames:
        post_snap = build_workspace_snapshot(repo, run_moon_info=False)
        for d in post_snap["defs"]:
            lid = d["logical"]
            if lid in pre_rename_bodies and pre_rename_bodies[lid] != d["body_digest"]:
                rename_affected_defs.append(lid)

    modified_paths: list[str] = []
    for rep in moon_ide_reports:
        for f in rep["parsed_files"]:
            if f["path"] not in modified_paths:
                modified_paths.append(f["path"])

    if remaining_ops:
        sub_plan = {
            "schema": "moonbit-edit-plan/1",
            "base": plan["base"],
            "operations": remaining_ops,
            "read_set": plan.get("read_set", []),
        }
        snap = build_workspace_snapshot(repo, run_moon_info=False)
        with tempfile.TemporaryDirectory() as td:
            p_file = Path(td) / "plan.json"
            s_file = Path(td) / "snap.json"
            p_file.write_text(json.dumps(sub_plan), encoding="utf-8")
            s_file.write_text(json.dumps(snap), encoding="utf-8")
            rc, res = run_native_cli(["apply", str(p_file), str(s_file)])
        if rc != 0 or res.get("status") != "applied":
            return {"status": "error", "engine_result": res, "moon_ide": moon_ide_reports}
        for rel, content in res.get("modified_files", {}).items():
            target = repo / rel
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(content, encoding="utf-8")
            if rel not in modified_paths:
                modified_paths.append(rel)

    # Compute canonical candidate_id via compiled MoonBit CLI.
    with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False, encoding="utf-8") as tf:
        tf.write(json.dumps(plan))
        plan_path = tf.name
    try:
        _, val = run_native_cli(["validate-plan", plan_path])
    finally:
        os.unlink(plan_path)

    result: dict[str, Any] = {
        "status": "applied",
        "candidate_id": val.get("candidate_id", ""),
        "fallback_ratio": val.get("fallback_ratio", 0.0),
        "requires_full_revalidation": val.get("requires_full_revalidation", False),
        "modified_paths": sorted(modified_paths),
        "rename_affected_defs": sorted(set(rename_affected_defs)),
        "moon_ide_renames": moon_ide_reports,
    }
    if verify:
        result["verification"] = verify_moon_workspace(repo)
    return result


def replay_plan_onto_repo(
    repo: Path,
    plan: dict[str, Any],
    oplog: dict[str, Any],
    logical_map: dict[tuple[str, str], str] | None = None,
    apply_to_disk: bool = True,
    use_moon_ide_rename: bool = True,
    verify: bool = True,
) -> dict[str, Any]:
    """Executes the compiled MoonBit ReplayEngine against the real repo snapshot + oplog."""
    snap = build_workspace_snapshot(repo, logical_map=logical_map, run_moon_info=True)
    with tempfile.TemporaryDirectory() as td:
        p_file = Path(td) / "plan.json"
        s_file = Path(td) / "snap.json"
        o_file = Path(td) / "oplog.json"
        p_file.write_text(json.dumps(plan), encoding="utf-8")
        s_file.write_text(json.dumps(snap), encoding="utf-8")
        o_file.write_text(json.dumps(oplog), encoding="utf-8")
        rc, outcome = run_native_cli(["replay", str(p_file), str(s_file), str(o_file)])

    if outcome.get("status") in {"conflict", "error"} or rc != 0:
        return outcome

    if apply_to_disk:
        lifted = outcome.get("lifted_plan") or outcome.get("plan")
        # If lifted plan contains Rename ops and moon ide rename is enabled, apply via moon ide;
        # otherwise write exact MoonBit-computed modified_files directly.
        has_rename = any(op.get("op") == "Rename" for op in lifted.get("operations", []))
        if has_rename and use_moon_ide_rename:
            apply_res = apply_plan_to_repo(repo, lifted, use_moon_ide_rename=True, verify=False)
            if apply_res.get("status") != "applied":
                return apply_res
        else:
            for rel, content in outcome.get("modified_files", {}).items():
                target = repo / rel
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_text(content, encoding="utf-8")

    if verify:
        outcome["verification"] = verify_moon_workspace(repo)
    return outcome


def main() -> int:
    parser = argparse.ArgumentParser(description="MoonBit Agentic Edit & Semantic Replay Engine Bridge")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_val = sub.add_parser("validate-plan", help="Validate plan JSON via compiled MoonBit engine")
    p_val.add_argument("--plan", required=True)
    p_val.add_argument("--base", default=None)

    p_snap = sub.add_parser("snapshot", help="Compute live WorkspaceSnapshot JSON with .mbti digests")
    p_snap.add_argument("--repo", required=True)
    p_snap.add_argument("--no-info", action="store_true")

    p_app = sub.add_parser("apply", help="Apply EditPlan onto a MoonBit repository")
    p_app.add_argument("--repo", required=True)
    p_app.add_argument("--plan", required=True)
    p_app.add_argument("--base", default=None)
    p_app.add_argument("--no-moon-ide", action="store_true")
    p_app.add_argument("--verify", action="store_true")

    p_rep = sub.add_parser("replay", help="Semantically replay EditPlan onto a moved Git head")
    p_rep.add_argument("--repo", required=True)
    p_rep.add_argument("--plan", required=True)
    p_rep.add_argument("--oplog", required=True)
    p_rep.add_argument("--base", default=None)
    p_rep.add_argument("--dry-run", action="store_true")
    p_rep.add_argument("--verify", action="store_true")

    p_ren = sub.add_parser("rename", help="Compiler-resolved semantic rename for def:<pkg>/<kind>/<name>")
    p_ren.add_argument("--repo", required=True)
    p_ren.add_argument("--symbol", required=True, help="Canonical def:<pkg>/<kind>/<name> or @pkg.symbol")
    p_ren.add_argument("--new-name", required=True)
    p_ren.add_argument("--verify", action="store_true")

    args = parser.parse_args()

    if args.cmd == "validate-plan":
        cli_args = ["validate-plan", args.plan]
        if args.base:
            cli_args.extend(["--base", args.base])
        rc, res = run_native_cli(cli_args)
        print(json.dumps(res, indent=2))
        return rc

    if args.cmd == "snapshot":
        snap = build_workspace_snapshot(Path(args.repo), run_moon_info=not args.no_info)
        print(json.dumps(snap, indent=2))
        return 0

    if args.cmd == "apply":
        plan = json.loads(Path(args.plan).read_text(encoding="utf-8"))
        if args.base:
            plan["base"] = args.base
        res = apply_plan_to_repo(
            Path(args.repo),
            plan,
            use_moon_ide_rename=not args.no_moon_ide,
            verify=args.verify,
        )
        print(json.dumps(res, indent=2))
        return 0 if res.get("status") == "applied" and res.get("verification", {}).get("ok", True) else 1

    if args.cmd == "replay":
        plan = json.loads(Path(args.plan).read_text(encoding="utf-8"))
        if args.base:
            plan["base"] = args.base
        oplog = json.loads(Path(args.oplog).read_text(encoding="utf-8"))
        res = replay_plan_onto_repo(
            Path(args.repo),
            plan,
            oplog,
            apply_to_disk=not args.dry_run,
            verify=args.verify,
        )
        print(json.dumps(res, indent=2))
        ok = res.get("status") in {"replayed", "no_replay_needed"} and res.get("verification", {}).get("ok", True)
        return 0 if ok else 3

    if args.cmd == "rename":
        repo = Path(args.repo)
        resolved = resolve_symbol_in_repo(repo, args.symbol)
        plan = {
            "schema": "moonbit-edit-plan/1",
            "base": git_head_revision(repo),
            "operations": [{"op": "Rename", "symbol": resolved, "new_name": args.new_name}],
            "read_set": [],
        }
        res = apply_plan_to_repo(repo, plan, use_moon_ide_rename=True, verify=args.verify)
        print(json.dumps(res, indent=2))
        return 0 if res.get("status") == "applied" and res.get("verification", {}).get("ok", True) else 1

    return 1


if __name__ == "__main__":
    sys.exit(main())
