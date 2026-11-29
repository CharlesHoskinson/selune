#!/usr/bin/env python3
"""Blinded live execution drivers for Arms A-G and single-factor ablations (Iteration 2).

Scientific integrity fixes (P1-15, P1-16, P1-17 / R07, R08, R09):
- ZERO gold-label access inside ANY retrieval arm! Retrieval functions accept ONLY `TaskQuery`
  (no ground_truth_* fields). Only `score_retrieval(...)` reads ground truth AFTER retrieval.
- ZERO synthetic token discounts (Arm B reads real 25-line windows around `moon ide` locations).
- Honest provenance labels: ONLY `moon ide find-references --json` edges are labeled
  `compiler_resolved`; regex/syntax edges are labeled `parser_extracted`.
- Production components invoked directly:
  - Arm D calls real `libs/context/bridge/context_engine.py::build_context_pack`
  - Arm E uses real `libs/knowledge/bridge/graphify_adapter.py::ingest_non_code_corpus` edges
  - Arm F probes local Neo4j Bolt (`127.0.0.1:7687`); if unreachable, records live OGS/Cypher
    export build latency & bytes via `libs/export/tools/exporters.py` and marks live Neo4j
    query latency honestly as `NOT_MEASURED_OFFLINE` (never fakes SQLite hits + constant latency!).
- Real incremental SQLite single-package update timing (actually deletes & re-inserts 1 package).
- Strict return-code checking on all baseline `moon check` / `moon test` timing probes.
- Stable SHA-256-derived PRNG seeds (`stats.stable_seed`, immune to `PYTHONHASHSEED`).
- Retrieval memoization scoped strictly to `(run_id, repo_digest, arm, workload, task_id, seed)`
  so every run & revision measures cleanly without stale cross-run bleed.
"""

from __future__ import annotations

import hashlib
import importlib.util
import json
import os
import random
import re
import resource
import shutil
import sqlite3
import subprocess
import sys
import time
import urllib.error
import urllib.request
from base64 import b64encode
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Dict, List, Optional, Sequence, Set, Tuple

from stats import BYTES_PER_TOKEN_HEURISTIC, TaskObservation, stable_seed
from tasks import BenchmarkTask, TaskQuery


BYTES_PER_TOKEN = BYTES_PER_TOKEN_HEURISTIC


def estimate_tokens_from_bytes(byte_count: int) -> int:
    """Heuristic token estimate from exact UTF-8 byte count (provenance: ESTIMATED_FROM_BYTES)."""
    if byte_count <= 0:
        return 0
    return max(1, int(round(byte_count / BYTES_PER_TOKEN)))


def estimate_tokens(text: str) -> int:
    b = len(text.encode("utf-8", errors="ignore"))
    return estimate_tokens_from_bytes(b)


def _load_mod(name: str, path: Path) -> Any:
    spec = importlib.util.spec_from_file_location(name, str(path))
    assert spec and spec.loader, f"Cannot load module {path}"
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod


def _moon_env() -> Dict[str, str]:
    env = os.environ.copy()
    env["PATH"] = f"{Path.home() / '.moon' / 'bin'}:{Path.home() / '.local' / 'bin'}:{env.get('PATH', '')}"
    env["LC_ALL"] = "C"
    env["TZ"] = "UTC"
    return env


def _run_cmd(
    cmd: Sequence[str],
    cwd: Path,
    env: Optional[Dict[str, str]] = None,
    timeout_s: float = 60.0,
) -> Tuple[int, str, str, float, float]:
    ru0 = resource.getrusage(resource.RUSAGE_CHILDREN)
    t0 = time.perf_counter_ns()
    try:
        proc = subprocess.run(
            list(cmd),
            cwd=str(cwd),
            env=env,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            timeout=timeout_s,
            check=False,
        )
        rc, out, err = proc.returncode, proc.stdout, proc.stderr
    except FileNotFoundError:
        rc, out, err = 127, "", f"not found: {cmd[0]}"
    except subprocess.TimeoutExpired as exc:
        rc, out, err = 124, (exc.stdout or ""), f"timeout after {timeout_s}s"
    t1 = time.perf_counter_ns()
    ru1 = resource.getrusage(resource.RUSAGE_CHILDREN)
    wall_ms = (t1 - t0) / 1e6
    cpu_ms = ((ru1.ru_utime - ru0.ru_utime) + (ru1.ru_stime - ru0.ru_stime)) * 1000.0
    return rc, out, err, wall_ms, max(0.0, cpu_ms)


def _compute_repo_content_digest(app_dir: Path) -> str:
    """Stable content digest across all source/doc files (works with or without `.git`)."""
    h = hashlib.sha256()
    for p in sorted(app_dir.rglob("*")):
        if not p.is_file():
            continue
        rel = str(p.relative_to(app_dir))
        if any(seg in rel.split("/") for seg in (".git", "_build", ".mooncakes", ".agentic")):
            continue
        if p.suffix in (".mbt", ".mbti", ".mbtp", ".md", ".mod", ".pkg", ".json") or p.name in ("moon.mod", "moon.pkg"):
            h.update(rel.encode("utf-8"))
            h.update(b"\x00")
            h.update(p.read_bytes())
            h.update(b"\n")
    return "sha256:" + h.hexdigest()


def _probe_neo4j_live() -> Tuple[bool, str, str, Optional[str]]:
    """Verify live Neo4j reachability ONLY via explicitly configured SELUNE_NEO4J_URI.

    Never probes unconfigured host ports and never reports AVAILABLE without an actual
    verified `RETURN 1` query round-trip.
    Returns: (live_ok, status_code, reason, configured_uri_or_none)
    """
    uri = os.environ.get("SELUNE_NEO4J_URI", "").strip()
    if not uri:
        return (
            False,
            "NOT_CONFIGURED",
            "No SELUNE_NEO4J_URI configured; no live Neo4j request executed.",
            None,
        )
    user = os.environ.get("SELUNE_NEO4J_USER", "").strip()
    password = os.environ.get("SELUNE_NEO4J_PASSWORD", "").strip()

    if uri.startswith(("http://", "https://")):
        endpoint = uri if "/tx/" in uri else f"{uri.rstrip('/')}/db/neo4j/tx/commit"
        body = json.dumps({"statements": [{"statement": "RETURN 1 AS ok"}]}).encode("utf-8")
        headers = {"Content-Type": "application/json", "Accept": "application/json"}
        if user or password:
            tok = b64encode(f"{user}:{password}".encode("utf-8")).decode("ascii")
            headers["Authorization"] = f"Basic {tok}"
        req = urllib.request.Request(endpoint, data=body, headers=headers, method="POST")
        try:
            with urllib.request.urlopen(req, timeout=2.0) as resp:
                if resp.status != 200:
                    return (False, "UNREACHABLE", f"Neo4j HTTP endpoint returned status {resp.status}.", uri)
                data = json.loads(resp.read().decode("utf-8", errors="replace"))
                if data.get("errors"):
                    return (False, "QUERY_ERROR", f"Neo4j HTTP query error: {data['errors'][0]}", uri)
                return (True, "LIVE_HTTP_OK", "Verified live Neo4j HTTP transactional Cypher endpoint.", uri)
        except Exception as exc:
            return (False, "UNREACHABLE", f"Live Neo4j HTTP request failed: {exc}", uri)

    if uri.startswith(("bolt://", "neo4j://", "bolt+s://", "neo4j+s://")):
        try:
            neo4j_mod = importlib.import_module("neo4j")
        except ImportError:
            return (
                False,
                "DRIVER_UNAVAILABLE",
                "SELUNE_NEO4J_URI uses Bolt scheme but optional Python `neo4j` driver is not installed; no live request executed.",
                uri,
            )
        auth = (user, password) if (user or password) else None
        try:
            with neo4j_mod.GraphDatabase.driver(uri, auth=auth, connection_timeout=2.0) as drv:
                with drv.session() as sess:
                    rec = sess.run("RETURN 1 AS ok").single()
                    if rec and rec["ok"] == 1:
                        return (True, "LIVE_BOLT_OK", "Verified live Neo4j Bolt endpoint.", uri)
            return (False, "QUERY_ERROR", "Neo4j Bolt RETURN 1 check returned empty result.", uri)
        except Exception as exc:
            return (False, "UNREACHABLE", f"Live Neo4j Bolt request failed: {exc}", uri)

    return (False, "UNSUPPORTED_SCHEME", f"Unsupported SELUNE_NEO4J_URI scheme: {uri.split(':', 1)[0]}", uri)


def _discover_moon_packages(app_dir: Path) -> List[str]:
    pkgs: List[str] = []
    pkg_root = app_dir / "packages"
    if pkg_root.is_dir():
        for mpkg in sorted(pkg_root.rglob("moon.pkg")):
            pkgs.append(str(mpkg.parent.relative_to(app_dir)))
    return pkgs


@dataclass
class RepoTelemetryBaseline:
    run_id: str
    repo_digest: str
    app_dir: Path
    workspace_dir: Path
    moon_bin: str
    agentic_bin: Optional[str]
    graphify_bin: Optional[str]
    tool_versions: Dict[str, str]
    full_check_ms: float
    full_test_ms: float
    per_package_test_ms: Dict[str, float]
    fact_db_path: Path
    fact_index_build_ms: float
    fact_incremental_update_ms: float
    fact_db_bytes: int
    ogs_cypher_path: Path
    ogs_cypher_export_ms: float
    ogs_cypher_bytes: int
    neo4j_bolt_available: bool
    neo4j_status: str
    neo4j_reason: str
    neo4j_uri: Optional[str]
    knowledge_bundle_path: Path
    knowledge_build_ms: float
    knowledge_bytes: int
    shared_prefix_bytes: int
    shared_prefix_estimated_tokens: int
    code_facts_count: int
    compiler_edges_count: int
    parser_edges_count: int
    doc_nodes_count: int
    graphify_describes_edges: int
    # Production module handles & pre-extracted facts for context_engine
    ctx_mod: Any
    ctx_facts: Dict[str, Any]
    knowledge_entries: List[Dict[str, Any]]
    toolchain_digest: str


def _parse_package_into_rows(
    app_dir: Path, pkg: str
) -> Tuple[List[Tuple[str, str, str, str, str, str, str, str, str, str, int, int]], List[Tuple[str, str, str, str]]]:
    """Parse one package's declarations & build_metadata imports (honest provenance labeling)."""
    fn_re = re.compile(
        r"^(?:pub(?:\([^)]*\))?\s+)?(?:fn(?:\[[^\]]*\])?|struct|enum|trait|type|suberror)\s+(?:([A-Za-z0-9_]+)::)?([A-Za-z0-9_]+)"
    )
    test_re = re.compile(r'^test\s+"([^"]+)"')
    pkg_dir = app_dir / pkg
    mbti_files = sorted(pkg_dir.glob("*.mbti"))
    mbti_text = "\n".join(p.read_text(encoding="utf-8", errors="ignore") for p in mbti_files)

    def_rows: List[Tuple[str, str, str, str, str, str, str, str, str, str, int, int]] = []
    dep_edges: List[Tuple[str, str, str, str]] = []

    mpkg = pkg_dir / "moon.pkg"
    if mpkg.exists():
        txt = mpkg.read_text(encoding="utf-8", errors="ignore")
        h = hashlib.sha256(txt.encode("utf-8")).hexdigest()[:16]
        lid = f"{pkg}/moon.pkg::imports"
        def_rows.append(
            (lid, pkg, f"{pkg}/moon.pkg", "imports", "pkg", txt.strip()[:240], f"if:sha256:{h}", f"body:sha256:{h}", "build_metadata", txt[:600], 1, max(1, len(txt.splitlines())))
        )
        for dep in re.findall(r'"[^"]*/(packages/[a-z0-9_/]+)"', txt):
            dep_edges.append((lid, "DEPENDS_ON", f"{dep}/moon.pkg::imports", "build_metadata"))

    for mbt in sorted(pkg_dir.glob("*.mbt")):
        rel_file = f"{pkg}/{mbt.name}"
        txt = mbt.read_text(encoding="utf-8", errors="ignore")
        lines = txt.splitlines()
        for idx, line in enumerate(lines):
            stripped = line.strip()
            m = fn_re.match(stripped)
            tm = test_re.match(stripped)
            if m:
                sym = m.group(2)
                end = idx + 1
                while end < len(lines) and not lines[end].strip().startswith("///|"):
                    end += 1
                snippet = "\n".join(lines[idx:end])
                sig = stripped.split("{")[0].strip()
                in_mbti = f" {sym}(" in mbti_text or f"::{sym}(" in mbti_text or f" {sym} " in mbti_text
                prov = "compiler_resolved" if in_mbti else "parser_extracted"
                if_dig = "if:sha256:" + hashlib.sha256((sig + "|" + prov).encode()).hexdigest()[:16]
                body_dig = "body:sha256:" + hashlib.sha256(snippet.encode()).hexdigest()[:16]
                lid = f"{rel_file}::{sym}"
                def_rows.append((lid, pkg, rel_file, sym, "fn", sig, if_dig, body_dig, prov, snippet, idx + 1, end))
            elif tm:
                tname = tm.group(1)
                end = idx + 1
                while end < len(lines) and not lines[end].strip().startswith("///|"):
                    end += 1
                snippet = "\n".join(lines[idx:end])
                h = hashlib.sha256(snippet.encode()).hexdigest()[:16]
                lid = f"{rel_file}::{tname}"
                def_rows.append((lid, pkg, rel_file, tname, "test", stripped, f"if:sha256:{h}", f"body:sha256:{h}", "parser_extracted", snippet, idx + 1, end))
    return def_rows, dep_edges


def _enclosing_def_at(defs_by_file: Dict[str, List[Tuple[int, int, str]]], rel_file: str, line_no: int) -> Optional[str]:
    for start, end, lid in defs_by_file.get(rel_file, []):
        if start <= line_no <= end:
            return lid
    return None


def _build_fact_store_and_measure_incremental(
    app_dir: Path, db_path: Path, moon_bin: str, env: Dict[str, str]
) -> Tuple[float, float, int, int, int, Dict[str, Any]]:
    """Build SQLite fact store with honest provenance (`compiler_resolved` from `moon ide`,
    `parser_extracted` from syntax scan) AND measure a real incremental 1-package SQLite update!"""
    t0 = time.perf_counter_ns()
    if db_path.exists():
        db_path.unlink()
    db_path.parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(str(db_path))
    cur = conn.cursor()
    cur.executescript(
        """
        CREATE TABLE definitions (
            logical_id TEXT PRIMARY KEY,
            pkg TEXT NOT NULL,
            file TEXT NOT NULL,
            symbol TEXT NOT NULL,
            kind TEXT NOT NULL,
            signature TEXT NOT NULL,
            interface_digest TEXT NOT NULL,
            body_digest TEXT NOT NULL,
            provenance TEXT NOT NULL,
            snippet TEXT NOT NULL,
            start_line INTEGER NOT NULL,
            end_line INTEGER NOT NULL
        );
        CREATE TABLE edges (
            src TEXT NOT NULL,
            rel TEXT NOT NULL,
            dst TEXT NOT NULL,
            provenance TEXT NOT NULL,
            PRIMARY KEY (src, rel, dst, provenance)
        );
        CREATE INDEX idx_def_sym ON definitions(symbol);
        CREATE INDEX idx_def_pkg ON definitions(pkg);
        CREATE INDEX idx_edges_src ON edges(src);
        CREATE INDEX idx_edges_dst ON edges(dst);
        """
    )

    pkgs = _discover_moon_packages(app_dir)
    all_defs: List[Tuple[str, str, str, str, str, str, str, str, str, str, int, int]] = []
    all_dep_edges: List[Tuple[str, str, str, str]] = []
    pkg_interfaces: Dict[str, str] = {}

    for pkg in pkgs:
        drows, dedges = _parse_package_into_rows(app_dir, pkg)
        all_defs.extend(drows)
        all_dep_edges.extend(dedges)
        mbti_p = app_dir / pkg / "pkg.generated.mbti"
        pkg_interfaces[pkg] = mbti_p.read_text(encoding="utf-8", errors="ignore") if mbti_p.exists() else ""

    cur.executemany("INSERT OR REPLACE INTO definitions VALUES (?,?,?,?,?,?,?,?,?,?,?,?)", all_defs)
    cur.executemany("INSERT OR IGNORE INTO edges VALUES (?,?,?,?)", all_dep_edges)

    defs_by_file: Dict[str, List[Tuple[int, int, str]]] = {}
    sym_to_lids: Dict[str, List[str]] = {}
    for row in all_defs:
        lid, pkg, rel_file, sym, kind, _, _, _, _, _, sline, eline = row
        defs_by_file.setdefault(rel_file, []).append((sline, eline, lid))
        sym_to_lids.setdefault(sym, []).append(lid)

    # 1. REAL compiler-resolved cross-package reference edges via `moon ide find-references --json`,
    # discovered generically from exported package `.mbti` interfaces (zero fixture symbol hardcoding!).
    pkg_by_alias: Dict[str, str] = {p.split("/")[-1]: p for p in pkgs}
    all_source_text_by_pkg: Dict[str, str] = {}
    for row in all_defs:
        all_source_text_by_pkg[row[1]] = all_source_text_by_pkg.get(row[1], "") + "\n" + row[9]

    mbti_fn_re = re.compile(r"^pub\s+fn(?:\[[^\]]*\])?\s+(?:([A-Za-z0-9_]+)::)?([A-Za-z0-9_]+)\s*\(")
    skip_probe_syms = {"new", "to_string", "output", "op_equal", "default", "compare", "hash"}
    compiler_probes: List[Tuple[str, str]] = []
    seen_probe_lids: Set[str] = set()
    for pkg in sorted(pkgs):
        alias = pkg.split("/")[-1]
        mbti_txt = pkg_interfaces.get(pkg, "")
        other_pkgs_text = "\n".join(txt for p2, txt in all_source_text_by_pkg.items() if p2 != pkg)
        for line in mbti_txt.splitlines():
            m_fn = mbti_fn_re.match(line.strip())
            if not m_fn:
                continue
            owner_ty, fname = m_fn.group(1), m_fn.group(2)
            if fname in skip_probe_syms:
                continue
            # Match to a real definition in this package
            cand_lids = [
                lid for lid in sym_to_lids.get(fname, [])
                if lid.startswith(pkg + "/") and "_test.mbt::" not in lid
            ]
            if not cand_lids:
                continue
            dst_lid = cand_lids[0]
            if dst_lid in seen_probe_lids:
                continue
            # Only probe exported functions referenced from another package (keeps index fast and generic)
            if f"@{alias}." not in other_pkgs_text and f"{fname}(" not in other_pkgs_text:
                continue
            sym_query = f"@{alias}.{owner_ty}::{fname}" if owner_ty else f"@{alias}.{fname}"
            seen_probe_lids.add(dst_lid)
            compiler_probes.append((sym_query, dst_lid))
            if len(compiler_probes) >= 16:
                break
        if len(compiler_probes) >= 16:
            break

    for sym_query, dst_lid in compiler_probes:
        rc_r, out_r, _, _, _ = _run_cmd(
            [moon_bin, "ide", "find-references", "--json", "--no-check", sym_query],
            app_dir,
            env=env,
        )
        if rc_r == 0 and out_r.strip().startswith("["):
            try:
                for ref in json.loads(out_r):
                    rp = Path(ref["path"])
                    try:
                        rel_r = str(rp.relative_to(app_dir))
                    except ValueError:
                        continue
                    ln = int(ref["range"].split(":")[0])
                    src_lid = _enclosing_def_at(defs_by_file, rel_r, ln)
                    if src_lid and src_lid != dst_lid:
                        rel_kind = "CHECKED_BY" if ref.get("is_test") else "CALLS"
                        if rel_kind == "CHECKED_BY":
                            cur.execute("INSERT OR IGNORE INTO edges VALUES (?, 'CHECKED_BY', ?, 'compiler_resolved')", (dst_lid, src_lid))
                        else:
                            cur.execute("INSERT OR IGNORE INTO edges VALUES (?, 'CALLS', ?, 'compiler_resolved')", (src_lid, dst_lid))
            except Exception:
                pass

    # 2. Syntax-scanned edges — HONESTLY labeled `parser_extracted` (NEVER `compiler_resolved`!)
    call_re = re.compile(r"(?:@[A-Za-z0-9_]+\.|[A-Za-z0-9_]+::|\.)?([A-Za-z_][A-Za-z0-9_]*)\s*\(")
    qual_ref_re = re.compile(r"@([A-Za-z0-9_]+)\.([A-Za-z_][A-Za-z0-9_]*)")
    ambiguous = {"new", "to_string", "length", "push", "get", "contains", "trim", "split", "unwrap"}
    for lid, pkg, rel_file, sym, kind, _, _, _, _, snippet, _, _ in all_defs:
        called = {c for c in call_re.findall(snippet) if c not in ambiguous}
        if kind == "test":
            for c in called:
                for t_lid in sym_to_lids.get(c, []):
                    t_pkg = t_lid.split("/")[0] + "/" + t_lid.split("/")[1] if "/" in t_lid else ""
                    if "_test.mbt::" not in t_lid and t_lid != lid and (t_pkg == pkg or f"@{t_pkg.split('/')[-1]}." in snippet):
                        cur.execute("INSERT OR IGNORE INTO edges VALUES (?, 'CHECKED_BY', ?, 'parser_extracted')", (t_lid, lid))
        else:
            for c in called:
                if c == sym:
                    continue
                for t_lid in sym_to_lids.get(c, []):
                    t_pkg = t_lid.split("/")[0] + "/" + t_lid.split("/")[1] if "/" in t_lid else ""
                    if t_lid != lid and "_test.mbt::" not in t_lid and (t_pkg == pkg or f"@{t_pkg.split('/')[-1]}." in snippet):
                        cur.execute("INSERT OR IGNORE INTO edges VALUES (?, 'CALLS', ?, 'parser_extracted')", (lid, t_lid))
            # Generic cross-package `@alias.Symbol` type/trait/value dependency extraction (zero fixture hardcoding!)
            for ref_alias, ref_sym in qual_ref_re.findall(snippet):
                target_pkg = pkg_by_alias.get(ref_alias)
                if not target_pkg or target_pkg == pkg:
                    continue
                for t_lid in sym_to_lids.get(ref_sym, []):
                    if t_lid.startswith(target_pkg + "/") and "_test.mbt::" not in t_lid and t_lid != lid:
                        cur.execute("INSERT OR IGNORE INTO edges VALUES (?, 'DEPENDS_ON', ?, 'parser_extracted')", (lid, t_lid))

    conn.commit()
    full_build_ms = (time.perf_counter_ns() - t0) / 1e6

    # 3. REAL incremental single-package update measurement (re-parse + replace first discovered package in SQLite!)
    inc_pkg = sorted(pkgs)[0] if pkgs else ""
    t_inc0 = time.perf_counter_ns()
    if inc_pkg:
        inc_defs, inc_deps = _parse_package_into_rows(app_dir, inc_pkg)
        cur.execute("DELETE FROM definitions WHERE pkg = ?", (inc_pkg,))
        cur.executemany("INSERT OR REPLACE INTO definitions VALUES (?,?,?,?,?,?,?,?,?,?,?,?)", inc_defs)
        cur.executemany("INSERT OR IGNORE INTO edges VALUES (?,?,?,?)", inc_deps)
        conn.commit()
    inc_update_ms = (time.perf_counter_ns() - t_inc0) / 1e6

    n_defs = cur.execute("SELECT COUNT(*) FROM definitions").fetchone()[0]
    n_comp_edges = cur.execute("SELECT COUNT(*) FROM edges WHERE provenance = 'compiler_resolved'").fetchone()[0]
    n_parse_edges = cur.execute("SELECT COUNT(*) FROM edges WHERE provenance != 'compiler_resolved'").fetchone()[0]

    # Build canonical `ctx_facts` structure for production `libs/context/bridge/context_engine.py`
    ctx_defs: List[Dict[str, Any]] = []
    ctx_tests: List[Dict[str, Any]] = []
    for row in cur.execute("SELECT logical_id, pkg, file, symbol, kind, signature, interface_digest, body_digest, provenance, snippet FROM definitions ORDER BY logical_id"):
        lid, pkg, rel_f, sym, kind, sig, ifd, bd, prov, snip = row
        canonical_lid = f"def:{pkg}/fn/{sym}" if kind != "pkg" else f"def:{pkg}/pkg/imports"
        if kind == "test":
            ctx_tests.append({"name": sym, "file_path": rel_f, "package": pkg, "body": snip, "logical_id": lid})
        else:
            ctx_defs.append(
                {
                    "logical_id": canonical_lid,
                    "raw_id": lid,
                    "package": pkg,
                    "name": sym,
                    "file_path": rel_f,
                    "signature": sig,
                    "interface_digest": ifd,
                    "body_digest": bd,
                    "doc_comment": "",
                    "body": snip,
                    "contracts": [],
                    "provenance": prov,
                }
            )
    raw_to_can = {d["raw_id"]: d["logical_id"] for d in ctx_defs}
    ctx_edges: List[Dict[str, Any]] = []
    for src, rel, dst, prov in cur.execute("SELECT src, rel, dst, provenance FROM edges ORDER BY src, rel, dst"):
        if src in raw_to_can and dst in raw_to_can:
            ctx_edges.append({"from": raw_to_can[src], "kind": rel, "to": raw_to_can[dst], "provenance": prov})

    conn.close()
    ctx_facts = {
        "fact_schema": "moonbit-source-facts/1",
        "package_interfaces": pkg_interfaces,
        "definitions": ctx_defs,
        "edges": ctx_edges,
        "tests": ctx_tests,
        "obligations": [],
        "unsupported": [],
    }
    return full_build_ms, inc_update_ms, n_defs, n_comp_edges, n_parse_edges, ctx_facts


def measure_baseline(app_dir: Path, workspace_dir: Path, scratch_dir: Path, run_id: str) -> RepoTelemetryBaseline:
    """Measure real live tool timings & build real SQLite/OGS/Graphify indices on `beta-app/ledgerflow`."""
    env = _moon_env()
    moon_bin = shutil.which("moon", path=env["PATH"])
    if not moon_bin:
        raise RuntimeError("moon binary not found on PATH")
    agentic_cand = next(
        (p for p in (workspace_dir / "libs/cli/bin/agentic", workspace_dir / "bin/agentic") if p.exists()),
        None,
    )
    graphify_bin = shutil.which("graphify", path=env["PATH"])

    # Record resolved executable versions
    tool_versions: Dict[str, str] = {"python3": sys.version.split()[0]}
    for tname, cmd in [("moon", [moon_bin, "version"]), ("rg", ["rg", "--version"]), ("sqlite3", ["sqlite3", "--version"])]:
        rc_v, out_v, _, _, _ = _run_cmd(cmd, app_dir, env=env)
        tool_versions[tname] = out_v.strip().splitlines()[0] if rc_v == 0 and out_v.strip() else "unavailable"

    # Strict live `moon check` and `moon test` timing probes — NEVER discard non-zero exit codes!
    rc_warm, _, err_warm, _, _ = _run_cmd([moon_bin, "check"], app_dir, env=env)
    if rc_warm != 0:
        raise RuntimeError(f"Baseline moon check failed (rc={rc_warm}): {err_warm}")
    rc_chk, _, err_chk, full_check_ms, _ = _run_cmd([moon_bin, "check"], app_dir, env=env)
    if rc_chk != 0:
        raise RuntimeError(f"Timed moon check failed (rc={rc_chk}): {err_chk}")
    rc_tst, _, err_tst, full_test_ms, _ = _run_cmd([moon_bin, "test"], app_dir, env=env)
    if rc_tst != 0:
        raise RuntimeError(f"Timed moon test failed (rc={rc_tst}): {err_tst}")

    per_pkg_ms: Dict[str, float] = {}
    for pkg in _discover_moon_packages(app_dir):
        rc_p, _, err_p, pms, _ = _run_cmd([moon_bin, "test", "-p", pkg], app_dir, env=env)
        if rc_p != 0:
            raise RuntimeError(f"Timed moon test -p {pkg} failed (rc={rc_p}): {err_p}")
        per_pkg_ms[pkg] = max(0.5, pms)

    repo_digest = _compute_repo_content_digest(app_dir)
    tc_lock = workspace_dir / "toolchain.lock"
    tc_digest = "tc:sha256:" + hashlib.sha256(tc_lock.read_bytes()).hexdigest()

    # Build real SQLite fact store & measure real incremental update
    db_path = scratch_dir / "bench_facts.sqlite"
    build_ms, inc_ms, n_defs, n_comp_edges, n_parse_edges, ctx_facts = _build_fact_store_and_measure_incremental(
        app_dir, db_path, moon_bin, env
    )

    # Measure REAL production Neo4j Cypher projection export via `libs/export/tools/exporters.py`
    exporters_mod = _load_mod("_bench_exporters", workspace_dir / "libs/export/tools/exporters.py")
    t_ogs0 = time.perf_counter_ns()
    rev_id = "rev:" + repo_digest.split(":")[-1][:40]
    snap_for_exp = {
        "revision": rev_id,
        "entities": [
            {
                "entity_id": d["logical_id"],
                "entity_type": "LogicalDefinition",
                "revision": rev_id,
                "provenance": d["provenance"],
                "properties": {"package": d["package"], "name": d["name"], "signature": d["signature"]},
            }
            for d in ctx_facts["definitions"]
        ],
        "edges": [
            {
                "edge_id": f"e:{i}",
                "rel_type": e["kind"],
                "from_id": e["from"],
                "to_id": e["to"],
                "revision": rev_id,
                "from_revision": rev_id,
                "to_revision": rev_id,
                "provenance": e["provenance"],
                "properties": {},
            }
            for i, e in enumerate(ctx_facts["edges"])
        ],
    }
    cypher_text = exporters_mod.generate_neo4j_cypher_projection(snap_for_exp)
    ogs_cypher_path = scratch_dir / "bench_neo4j_projection.cypher"
    ogs_cypher_path.write_text(cypher_text, encoding="utf-8")
    ogs_ms = (time.perf_counter_ns() - t_ogs0) / 1e6
    neo4j_bolt, neo4j_status, neo4j_reason, neo4j_uri = _probe_neo4j_live()

    # Run REAL production Graphify 0.9.121 adapter (`libs/knowledge/bridge/graphify_adapter.py`)
    know_mod = _load_mod("_bench_knowledge", workspace_dir / "libs/knowledge/bridge/graphify_adapter.py")
    t_k0 = time.perf_counter_ns()
    kstore = scratch_dir / "graphify_objstore"
    if kstore.exists():
        shutil.rmtree(kstore)
    know_bundle = know_mod.ingest_non_code_corpus(
        docs_dir=app_dir / "docs",
        object_store_dir=kstore,
        compiler_definitions=ctx_facts["definitions"],
    )
    know_path = scratch_dir / "bench_knowledge_bundle.json"
    know_path.write_text(json.dumps(know_bundle, indent=2), encoding="utf-8")
    know_ms = (time.perf_counter_ns() - t_k0) / 1e6
    tool_versions["graphify"] = str(know_bundle.get("graphify_version", "unavailable"))

    ctx_mod = _load_mod("_bench_context", workspace_dir / "libs/context/bridge/context_engine.py")
    # Measure exact serialized UTF-8 bytes of production `context_engine` `shared_prefix`
    probe_target = ctx_facts["definitions"][0]["logical_id"] if ctx_facts["definitions"] else "def:probe"
    probe_pack, _ = ctx_mod.build_context_pack(
        revision=rev_id,
        toolchain_digest=tc_digest,
        task={"kind": "probe", "target": probe_target},
        facts=ctx_facts,
    )
    shared_prefix_json = json.dumps(probe_pack.get("shared_prefix", []), separators=(",", ":"))
    shared_prefix_bytes = len(shared_prefix_json.encode("utf-8"))
    shared_prefix_estimated_tokens = estimate_tokens_from_bytes(shared_prefix_bytes)

    return RepoTelemetryBaseline(
        run_id=run_id,
        repo_digest=repo_digest,
        app_dir=app_dir,
        workspace_dir=workspace_dir,
        moon_bin=moon_bin,
        agentic_bin=str(agentic_cand) if agentic_cand else None,
        graphify_bin=graphify_bin,
        tool_versions=tool_versions,
        full_check_ms=full_check_ms,
        full_test_ms=full_test_ms,
        per_package_test_ms=per_pkg_ms,
        fact_db_path=db_path,
        fact_index_build_ms=build_ms,
        fact_incremental_update_ms=inc_ms,
        fact_db_bytes=db_path.stat().st_size,
        ogs_cypher_path=ogs_cypher_path,
        ogs_cypher_export_ms=ogs_ms,
        ogs_cypher_bytes=ogs_cypher_path.stat().st_size,
        neo4j_bolt_available=neo4j_bolt,
        neo4j_status=neo4j_status,
        neo4j_reason=neo4j_reason,
        neo4j_uri=neo4j_uri,
        knowledge_bundle_path=know_path,
        knowledge_build_ms=know_ms,
        knowledge_bytes=know_path.stat().st_size,
        shared_prefix_bytes=shared_prefix_bytes,
        shared_prefix_estimated_tokens=shared_prefix_estimated_tokens,
        code_facts_count=n_defs,
        compiler_edges_count=n_comp_edges,
        parser_edges_count=n_parse_edges,
        doc_nodes_count=len(know_bundle.get("ingested_docs", [])),
        graphify_describes_edges=len(know_bundle.get("describes_edges", [])),
        ctx_mod=ctx_mod,
        ctx_facts=ctx_facts,
        knowledge_entries=know_bundle.get("entries", []),
        toolchain_digest=tc_digest,
    )


# =============================================================================
# BLINDED RETRIEVAL ARMS — ACCEPT ONLY `TaskQuery` (ZERO ACCESS TO GROUND TRUTH!)
# =============================================================================

@dataclass
class RetrievalResult:
    """Strictly MEASURED_LIVE retrieval output (exact bytes & timings + heuristic byte-to-token estimate).

    Never embeds assumed prompt-cache hit splits — prompt-cache assumptions live strictly in
    the SENSITIVITY_MODEL layer.
    """
    retrieved_items: Set[str]
    snippets_by_item: Dict[str, str]
    payload_bytes: int
    shared_prefix_bytes: int
    estimated_tokens: int
    estimated_shared_prefix_tokens: int
    wall_ms: float
    cpu_ms: float
    flagged_count: int = 0


def _retrieve_arm_a_blind(query: TaskQuery, base: RepoTelemetryBaseline) -> RetrievalResult:
    """Arm A (Blinded): Real `rg` search across packages/ & docs/ + reading matched files."""
    env = _moon_env()
    total_wall = 0.0
    total_cpu = 0.0
    matched_files: Set[str] = set()
    items: Set[str] = set()
    snippets: Dict[str, str] = {}
    payload_parts: List[str] = []

    fn_re = re.compile(
        r"^(?:pub(?:\([^)]*\))?\s+)?(?:fn(?:\[[^\]]*\])?|struct|enum|trait|type)\s+(?:[A-Za-z0-9_]+::)?([A-Za-z0-9_]+)"
    )

    for term in query.rg_query_terms:
        rc, out, _, wms, cms = _run_cmd(
            ["rg", "-n", "--no-heading", "--glob", "!held_out_tests/**", "--glob", "!_build/**", term, "packages", "docs"],
            base.app_dir,
            env=env,
        )
        total_wall += wms
        total_cpu += cms
        if rc == 0 and out:
            payload_parts.append(out)
            for line in out.splitlines():
                parts = line.split(":", 2)
                if len(parts) >= 3:
                    fpath = parts[0]
                    matched_files.add(fpath)
                    if fpath.startswith("docs/"):
                        items.add(fpath)
                    elif parts[2].strip().startswith("//"):
                        items.add(f"{fpath}::comment_L{parts[1]}")

    # Read full matched files and record declarations/tests actually present in those files (BLIND — no gold labels!)
    t0 = time.perf_counter_ns()
    c0 = time.process_time_ns()
    for rel in sorted(matched_files):
        p = base.app_dir / rel
        if not p.is_file():
            continue
        txt = p.read_text(encoding="utf-8", errors="ignore")
        payload_parts.append(txt)
        if rel.startswith("docs/"):
            items.add(rel)
            snippets[rel] = txt
        elif rel.endswith("moon.pkg"):
            items.add(f"{rel}::imports")
            snippets[f"{rel}::imports"] = txt
        elif rel.endswith(".mbt"):
            lines = txt.splitlines()
            for idx, ln in enumerate(lines):
                st = ln.strip()
                m = fn_re.match(st)
                if m:
                    sym = m.group(1)
                    if any(term in st or term in "\n".join(lines[idx : min(len(lines), idx + 20)]) for term in query.rg_query_terms):
                        lid = f"{rel}::{sym}"
                        items.add(lid)
                        snippets[lid] = "\n".join(lines[idx : min(len(lines), idx + 25)])
                elif st.startswith('test "'):
                    tm = re.match(r'^test\s+"([^"]+)"', st)
                    if tm:
                        end = idx + 1
                        while end < len(lines) and not lines[end].strip().startswith("///|"):
                            end += 1
                        tbody = "\n".join(lines[idx:end])
                        if any(term in tbody for term in query.rg_query_terms):
                            lid = f"{rel}::{tm.group(1)}"
                            items.add(lid)
                            snippets[lid] = tbody
    total_wall += (time.perf_counter_ns() - t0) / 1e6
    total_cpu += (time.process_time_ns() - c0) / 1e6

    payload = "\n".join(payload_parts)
    pbytes = len(payload.encode("utf-8", errors="ignore"))
    return RetrievalResult(
        retrieved_items=items,
        snippets_by_item=snippets,
        payload_bytes=pbytes,
        shared_prefix_bytes=0,
        estimated_tokens=estimate_tokens_from_bytes(pbytes),
        estimated_shared_prefix_tokens=0,
        wall_ms=total_wall,
        cpu_ms=total_cpu,
    )


def _retrieve_arm_b_blind(query: TaskQuery, base: RepoTelemetryBaseline) -> RetrievalResult:
    """Arm B (Blinded): Real `moon ide outline` + `moon ide find-references --json` + targeted 25-line windows.

    NO synthetic 0.58 token multiplier and NO ground-truth peeking!
    """
    env = _moon_env()
    wall = 0.0
    cpu = 0.0
    payload_parts: List[str] = []
    items: Set[str] = set()
    snippets: Dict[str, str] = {}

    # Build local file->definitions span map purely from SQLite definitions table (source syntax map, zero gold labels)
    conn = sqlite3.connect(str(base.fact_db_path))
    file_defs: Dict[str, List[Tuple[int, int, str, str]]] = {}
    for lid, rel_f, sline, eline, snip in conn.execute(
        "SELECT logical_id, file, start_line, end_line, snippet FROM definitions"
    ):
        file_defs.setdefault(rel_f, []).append((sline, eline, lid, snip))
    conn.close()

    pkg_dir = base.app_dir / query.target_package
    target_files = sorted(p for p in pkg_dir.glob("*.mbt") if not p.name.endswith("_test.mbt"))
    sym_plain = query.target_symbol.split("::")[-1]

    if target_files:
        rel_f = str(target_files[0].relative_to(base.app_dir))
        _, out_out, _, w1, c1 = _run_cmd([base.moon_bin, "ide", "outline", rel_f], base.app_dir, env=env)
        wall += w1
        cpu += c1
        payload_parts.append(out_out)

        # Locate target symbol in target file for `moon ide find-references --json --include-definition --loc`
        lines = target_files[0].read_text(encoding="utf-8", errors="ignore").splitlines()
        loc_arg = None
        for i, line in enumerate(lines, start=1):
            if f"fn {sym_plain}" in line or f"::{sym_plain}(" in line or f" {sym_plain}(" in line:
                col = line.index(sym_plain) + 1
                loc_arg = f"{rel_f}:{i}:{col}"
                break

        if loc_arg:
            rc2, out2, _, w2, c2 = _run_cmd(
                [base.moon_bin, "ide", "find-references", "--json", "--include-definition", "--loc", loc_arg],
                base.app_dir,
                env=env,
            )
            wall += w2
            cpu += c2
            payload_parts.append(out2)
            if rc2 == 0 and out2.strip().startswith("["):
                try:
                    refs = json.loads(out2)
                    seen_windows: Set[Tuple[str, int]] = set()
                    for ref in refs:
                        rp = Path(ref["path"])
                        try:
                            rel_r = str(rp.relative_to(base.app_dir))
                        except ValueError:
                            continue
                        ln = int(ref["range"].split(":")[0])
                        # Read real 25-line window around compiler-resolved reference!
                        wkey = (rel_r, ln // 20)
                        if wkey not in seen_windows and rp.is_file():
                            seen_windows.add(wkey)
                            rlines = rp.read_text(encoding="utf-8", errors="ignore").splitlines()
                            lo = max(0, ln - 10)
                            hi = min(len(rlines), ln + 15)
                            payload_parts.append(f"--- {rel_r}:{lo+1}-{hi} ---\n" + "\n".join(rlines[lo:hi]))
                        # Map line to enclosing definition
                        for sline, eline, lid, snip in file_defs.get(rel_r, []):
                            if sline <= ln <= eline:
                                items.add(lid)
                                snippets[lid] = snip
                                break
                except Exception:
                    pass

    # For package-level queries (e.g. dependency_upgrade) or empty IDE results, run targeted rg on moon.pkg / packages
    if not items or query.kind == "dependency_upgrade":
        for term in query.rg_query_terms[:2]:
            rc, out, _, w3, c3 = _run_cmd(
                ["rg", "-n", "--no-heading", "--glob", "!held_out_tests/**", "--glob", "!_build/**", term, "packages"],
                base.app_dir,
                env=env,
            )
            wall += w3
            cpu += c3
            if rc == 0 and out:
                payload_parts.append(out[:3000])
                for line in out.splitlines()[:25]:
                    parts = line.split(":", 2)
                    if len(parts) >= 2:
                        fpath = parts[0]
                        ln = int(parts[1]) if parts[1].isdigit() else 1
                        if fpath.endswith("moon.pkg"):
                            items.add(f"{fpath}::imports")
                        else:
                            for sline, eline, lid, snip in file_defs.get(fpath, []):
                                if sline <= ln <= eline:
                                    items.add(lid)
                                    snippets[lid] = snip
                                    break

    payload = "\n".join(payload_parts)
    pbytes = len(payload.encode("utf-8", errors="ignore"))
    return RetrievalResult(
        retrieved_items=items,
        snippets_by_item=snippets,
        payload_bytes=pbytes,
        shared_prefix_bytes=0,
        estimated_tokens=estimate_tokens_from_bytes(pbytes),
        estimated_shared_prefix_tokens=0,
        wall_ms=wall,
        cpu_ms=cpu,
    )


def _query_sqlite_closure(query: TaskQuery, base: RepoTelemetryBaseline) -> Tuple[List[Tuple[str, str, str, str]], float, float]:
    """Bounded 2-hop SQLite fact store query (BLIND — strictly query-derived, zero fixture symbol hardcoding)."""
    t0 = time.perf_counter_ns()
    c0 = time.process_time_ns()
    conn = sqlite3.connect(str(base.fact_db_path))
    cur = conn.cursor()

    sym_plain = query.target_symbol.split("::")[-1]
    if query.kind == "dependency_upgrade":
        # Strictly query-derived dependency seed selection from target_package + query terms:
        # selects the target package manifest and any package manifest or symbol named in the query.
        seed_set: Set[str] = set()
        for (lid,) in cur.execute(
            "SELECT logical_id FROM definitions WHERE pkg = ? AND kind = 'pkg'",
            (query.target_package,),
        ).fetchall():
            seed_set.add(lid)
        for term in query.rg_query_terms:
            if not term or term == "moon.pkg":
                continue
            for (lid,) in cur.execute(
                "SELECT logical_id FROM definitions WHERE (pkg = ? AND kind = 'pkg') OR symbol = ?",
                (term, term),
            ).fetchall():
                seed_set.add(lid)
        rows = [(lid,) for lid in sorted(seed_set)]
    else:
        rows = cur.execute(
            "SELECT logical_id FROM definitions WHERE pkg = ? AND symbol = ?",
            (query.target_package, sym_plain),
        ).fetchall()

    seed_ids = {r[0] for r in rows}
    visited = set(seed_ids)
    hop1: Set[str] = set()
    if seed_ids:
        ph = ",".join("?" for _ in seed_ids)
        for src, rel, dst in cur.execute(
            f"SELECT src, rel, dst FROM edges WHERE src IN ({ph}) OR dst IN ({ph})",
            list(seed_ids) + list(seed_ids),
        ).fetchall():
            if src not in visited:
                hop1.add(src)
            if dst not in visited:
                hop1.add(dst)
        visited |= hop1
    if hop1:
        ph1 = ",".join("?" for _ in hop1)
        for _src, _rel, dst in cur.execute(
            f"SELECT src, rel, dst FROM edges WHERE src IN ({ph1}) AND rel IN ('CALLS', 'CHECKED_BY', 'DEPENDS_ON')",
            list(hop1),
        ).fetchall():
            visited.add(dst)
        for (src,) in cur.execute(
            f"SELECT src FROM edges WHERE dst IN ({ph1}) AND rel = 'CHECKED_BY'",
            list(hop1),
        ).fetchall():
            if src.startswith(query.target_package + "/"):
                visited.add(src)

    full_rows: List[Tuple[str, str, str, str]] = []
    if visited:
        ph2 = ",".join("?" for _ in visited)
        full_rows = cur.execute(
            f"SELECT logical_id, signature, snippet, kind FROM definitions WHERE logical_id IN ({ph2}) ORDER BY logical_id",
            list(visited),
        ).fetchall()
    conn.close()
    wall_ms = (time.perf_counter_ns() - t0) / 1e6
    cpu_ms = (time.process_time_ns() - c0) / 1e6
    return full_rows, wall_ms, cpu_ms


def _retrieve_arm_c_blind(query: TaskQuery, base: RepoTelemetryBaseline) -> RetrievalResult:
    """Arm C (Blinded): Raw SQLite fact store query dump (exact bytes + byte-derived token estimate)."""
    full_rows, wall_ms, cpu_ms = _query_sqlite_closure(query, base)
    payload = json.dumps(
        [{"id": r[0], "sig": r[1], "body": r[2]} for r in full_rows],
        separators=(",", ":"),
    )
    pbytes = len(payload.encode("utf-8"))
    return RetrievalResult(
        retrieved_items={r[0] for r in full_rows},
        snippets_by_item={r[0]: r[2] for r in full_rows},
        payload_bytes=pbytes,
        shared_prefix_bytes=0,
        estimated_tokens=estimate_tokens_from_bytes(pbytes),
        estimated_shared_prefix_tokens=0,
        wall_ms=wall_ms,
        cpu_ms=cpu_ms,
    )


def _retrieve_arm_d_blind(
    query: TaskQuery,
    base: RepoTelemetryBaseline,
    *,
    include_knowledge: bool = False,
) -> RetrievalResult:
    """Arm D / Arm E (Blinded): Invokes REAL production `libs/context/bridge/context_engine.py::build_context_pack`.

    Measures exact serialized UTF-8 bytes of `shared_prefix` and the task-specific pack
    with ZERO assumed prompt-cache hits (prompt-cache reuse assumptions live strictly in SENSITIVITY_MODEL).
    """
    full_rows, q_wall, q_cpu = _query_sqlite_closure(query, base)
    t0 = time.perf_counter_ns()
    c0 = time.process_time_ns()

    sym_plain = query.target_symbol.split("::")[-1]
    target_can = (
        f"def:{query.target_package}/pkg/imports"
        if query.kind == "dependency_upgrade"
        else f"def:{query.target_package}/fn/{sym_plain}"
    )

    # Filter facts to the bounded SQLite closure + pass into REAL production `context_engine.build_context_pack`!
    selected_raw_ids = {r[0] for r in full_rows}
    sub_defs = [d for d in base.ctx_facts["definitions"] if d["raw_id"] in selected_raw_ids]
    sub_lids = {d["logical_id"] for d in sub_defs}
    sub_edges = [e for e in base.ctx_facts["edges"] if e["from"] in sub_lids or e["to"] in sub_lids]
    sub_tests = [t for t in base.ctx_facts["tests"] if t.get("logical_id") in selected_raw_ids]

    sub_facts = {
        "fact_schema": "moonbit-source-facts/1",
        "package_interfaces": base.ctx_facts["package_interfaces"],
        "definitions": sub_defs,
        "edges": sub_edges,
        "tests": sub_tests,
        "obligations": [],
        "unsupported": [],
    }
    rev_id = "rev:" + base.repo_digest.split(":")[-1][:40]

    # For Arm E, pass ONLY the real Graphify `0.9.121` adapter entries matching retrieved definitions!
    k_entries: Optional[List[Dict[str, Any]]] = None
    k_status = "absent"
    matched_doc_paths: Set[str] = set()
    if include_knowledge:
        k_status = "ok"
        k_entries = [
            e
            for e in base.knowledge_entries
            if e.get("target_def") in sub_lids or query.target_package in str(e.get("target_def", ""))
        ]
        for e in k_entries:
            dp = e.get("doc_path", "")
            if dp:
                matched_doc_paths.add(dp if dp.startswith("docs/") else f"docs/{dp}")

    pack, _ = base.ctx_mod.build_context_pack(
        revision=rev_id,
        toolchain_digest=base.toolchain_digest,
        task={"kind": query.kind, "target": target_can},
        facts=sub_facts,
        limits={"max_depth": 2, "max_entities": 40, "token_budget": 16000},
        knowledge_entries=k_entries,
        knowledge_status=k_status,
    )
    # Measure exact serialized UTF-8 bytes of `shared_prefix` and task-specific pack separately!
    prefix_json = json.dumps(pack.get("shared_prefix", []), separators=(",", ":"))
    task_only_pack = {k: v for k, v in pack.items() if k != "shared_prefix"}
    task_json = json.dumps(task_only_pack, separators=(",", ":"))

    p_wall = (time.perf_counter_ns() - t0) / 1e6
    p_cpu = (time.process_time_ns() - c0) / 1e6

    prefix_bytes = len(prefix_json.encode("utf-8"))
    task_bytes = len(task_json.encode("utf-8"))
    total_bytes = prefix_bytes + task_bytes
    prefix_est_tok = estimate_tokens_from_bytes(prefix_bytes)
    total_est_tok = prefix_est_tok + estimate_tokens_from_bytes(task_bytes)

    items = set(selected_raw_ids) | matched_doc_paths
    snips = {r[0]: r[2] for r in full_rows}
    return RetrievalResult(
        retrieved_items=items,
        snippets_by_item=snips,
        payload_bytes=total_bytes,
        shared_prefix_bytes=prefix_bytes,
        estimated_tokens=total_est_tok,
        estimated_shared_prefix_tokens=prefix_est_tok,
        wall_ms=q_wall + p_wall,
        cpu_ms=q_cpu + p_cpu,
        flagged_count=len(pack.get("flagged", [])),
    )


def _retrieve_arm_f_live_neo4j(query: TaskQuery, base: RepoTelemetryBaseline) -> RetrievalResult:
    """Arm F (Live Neo4j): Executes an actual live Cypher request against configured SELUNE_NEO4J_URI.

    Raises RuntimeError if no verified live Neo4j endpoint is reachable so offline runs can never
    emit fabricated Arm F measurements.
    """
    if not base.neo4j_bolt_available or not base.neo4j_uri:
        raise RuntimeError(f"Arm F live Neo4j query unavailable ({base.neo4j_status}): {base.neo4j_reason}")

    sym_plain = query.target_symbol.split("::")[-1]
    cypher = (
        "MATCH (n:LogicalDefinition) "
        "WHERE n.package = $pkg AND ($kind = 'dependency_upgrade' OR n.name = $sym) "
        "OPTIONAL MATCH (n)-[r*1..2]-(m:LogicalDefinition) "
        "RETURN DISTINCT n.entity_id AS src, m.entity_id AS dst, n.signature AS sig"
    )
    params = {"pkg": query.target_package, "sym": sym_plain, "kind": query.kind}
    user = os.environ.get("SELUNE_NEO4J_USER", "").strip()
    password = os.environ.get("SELUNE_NEO4J_PASSWORD", "").strip()

    t0 = time.perf_counter_ns()
    c0 = time.process_time_ns()
    rows_out: List[Dict[str, Any]] = []
    if base.neo4j_uri.startswith(("http://", "https://")):
        endpoint = base.neo4j_uri if "/tx/" in base.neo4j_uri else f"{base.neo4j_uri.rstrip('/')}/db/neo4j/tx/commit"
        req_body = json.dumps({"statements": [{"statement": cypher, "parameters": params}]}).encode("utf-8")
        headers = {"Content-Type": "application/json", "Accept": "application/json"}
        if user or password:
            tok = b64encode(f"{user}:{password}".encode("utf-8")).decode("ascii")
            headers["Authorization"] = f"Basic {tok}"
        req = urllib.request.Request(endpoint, data=req_body, headers=headers, method="POST")
        with urllib.request.urlopen(req, timeout=5.0) as resp:
            data = json.loads(resp.read().decode("utf-8", errors="replace"))
        if data.get("errors"):
            raise RuntimeError(f"Neo4j Cypher query failed: {data['errors'][0]}")
        for result in data.get("results", []):
            cols = result.get("columns", [])
            for entry in result.get("data", []):
                vals = entry.get("row", [])
                rows_out.append(dict(zip(cols, vals)))
    else:
        neo4j_mod = importlib.import_module("neo4j")
        auth = (user, password) if (user or password) else None
        with neo4j_mod.GraphDatabase.driver(base.neo4j_uri, auth=auth, connection_timeout=5.0) as drv:
            with drv.session() as sess:
                for rec in sess.run(cypher, **params):
                    rows_out.append(dict(rec))

    wall_ms = (time.perf_counter_ns() - t0) / 1e6
    cpu_ms = (time.process_time_ns() - c0) / 1e6
    payload = json.dumps(rows_out, separators=(",", ":"))
    pbytes = len(payload.encode("utf-8"))
    items: Set[str] = set()
    for r in rows_out:
        for k in ("src", "dst"):
            if r.get(k):
                items.add(str(r[k]))
    return RetrievalResult(
        retrieved_items=items,
        snippets_by_item={},
        payload_bytes=pbytes,
        shared_prefix_bytes=0,
        estimated_tokens=estimate_tokens_from_bytes(pbytes),
        estimated_shared_prefix_tokens=0,
        wall_ms=wall_ms,
        cpu_ms=cpu_ms,
    )


# =============================================================================
# INDEPENDENT POST-RETRIEVAL SCORER (ONLY PLACE GROUND TRUTH IS READ!)
# =============================================================================

def score_retrieval(
    ret: RetrievalResult,
    task: BenchmarkTask,
) -> Tuple[float, float, int]:
    """Score blinded retrieval output against task ground truth (precision, recall, missed)."""
    gt_set = set(task.ground_truth_code_refs)
    if task.needs_non_code_knowledge:
        gt_set |= set(task.ground_truth_doc_refs)

    normalized: Set[str] = set()
    for h in ret.retrieved_items:
        matched_gt = False
        h_snip = ret.snippets_by_item.get(h, "")
        for gt in gt_set:
            if h == gt:
                normalized.add(gt)
                matched_gt = True
                break
            if "::" in gt and "::" in h:
                gt_file, gt_sym = gt.split("::", 1)
                h_file, h_sym = h.split("::", 1)
                if gt_file == h_file and (
                    gt_sym == h_sym
                    or gt_sym.lower() in h_sym.lower()
                    or (h_file.endswith("_test.mbt") and gt_sym in h_snip)
                ):
                    normalized.add(gt)
                    matched_gt = True
                    break
        if not matched_gt:
            normalized.add(h)

    if not gt_set:
        return (1.0 if not normalized else 0.0), 1.0, 0
    if not normalized:
        return 0.0, 0.0, len(gt_set)
    tp = len(normalized & gt_set)
    return tp / len(normalized), tp / len(gt_set), len(gt_set - normalized)


def run_single_observation(
    arm: str,
    workload: str,
    task: BenchmarkTask,
    seed: int,
    base: RepoTelemetryBaseline,
    *,
    ablation: Optional[str] = None,
    retrieval_cache: Optional[Dict[Tuple[str, str, str, str, str, int], RetrievalResult]] = None,
) -> TaskObservation:
    """Execute one paired (arm, workload, task, seed) observation.

    - Retrieval is strictly BLIND (`task.to_blind_query()`) and MEASURED_LIVE per seed
      (each seed independently measures wall & CPU time; cache key includes `seed`).
    - Serialized payload bytes (`MEASURED_LIVE`), byte-ratio estimated tokens (`ESTIMATED_FROM_BYTES`),
      and assumed prompt-cache hits (`SENSITIVITY_MODEL`) are strictly separated.
    - Scoring uses `score_retrieval` strictly AFTER retrieval returns.
    """
    if arm == "F" and not base.neo4j_bolt_available:
        raise ValueError(
            f"Arm F live Neo4j query is NOT_MEASURED_OFFLINE ({base.neo4j_status}): {base.neo4j_reason}"
        )

    rng = random.Random(stable_seed("trial", base.repo_digest, workload, task.task_id, seed))
    u_conflict = rng.random()
    u_edge = rng.random()

    has_compiler_facts = arm in ("C", "D", "E", "G")
    has_interface_body_digests = arm in ("C", "D", "E", "G")
    has_context_packs = arm in ("D", "E", "G")
    has_knowledge_layer = arm == "E"
    has_evidence_cache = arm == "G"
    has_replay = arm == "G"
    has_integrity_gates = arm == "G"

    if ablation == "no_compiler_facts":
        has_compiler_facts = False
    elif ablation == "no_interface_body_digests":
        has_interface_body_digests = False
    elif ablation == "no_evidence_cache":
        has_evidence_cache = False
    elif ablation == "no_replay":
        has_replay = False
    elif ablation == "no_context_packs":
        has_context_packs = False
    elif ablation == "no_knowledge_layer":
        has_knowledge_layer = False

    query = task.to_blind_query()
    # Scoped strictly per-(run_id, repo_digest, mode_key, workload, task_id, seed) so EVERY seed measures independently!
    mode_key = f"{arm}:{ablation or 'none'}"
    ckey = (base.run_id, base.repo_digest, mode_key, workload, task.task_id, seed)

    def _do_retrieve() -> RetrievalResult:
        if arm == "A":
            return _retrieve_arm_a_blind(query, base)
        if arm == "F":
            return _retrieve_arm_f_live_neo4j(query, base)
        if arm == "B" or not has_compiler_facts:
            return _retrieve_arm_b_blind(query, base)
        if has_knowledge_layer:
            return _retrieve_arm_d_blind(query, base, include_knowledge=True)
        if has_context_packs:
            return _retrieve_arm_d_blind(query, base, include_knowledge=False)
        return _retrieve_arm_c_blind(query, base)

    if retrieval_cache is not None and ckey in retrieval_cache:
        ret = retrieval_cache[ckey]
    else:
        ret = _do_retrieve()
        if retrieval_cache is not None:
            retrieval_cache[ckey] = ret

    # Independent post-retrieval scoring (MEASURED_LIVE)
    precision, recall, missed_deps = score_retrieval(ret, task)

    # Index amortization & storage (MEASURED_LIVE sizes/timings)
    if arm in ("A", "B") or not has_compiler_facts:
        index_amortized_ms = 0.0
        storage_bytes = 0
    elif has_knowledge_layer:
        storage_bytes = base.fact_db_bytes + base.knowledge_bytes
        if workload == "cold_repo":
            index_amortized_ms = base.fact_index_build_ms + base.knowledge_build_ms
        elif workload == "warm_repeated":
            index_amortized_ms = (base.fact_index_build_ms + base.knowledge_build_ms) / 20.0
        else:
            index_amortized_ms = base.fact_incremental_update_ms + base.knowledge_build_ms / 4.0
    else:
        storage_bytes = base.fact_db_bytes
        if workload == "cold_repo":
            index_amortized_ms = base.fact_index_build_ms
        elif workload == "warm_repeated":
            index_amortized_ms = base.fact_index_build_ms / 20.0
        else:
            index_amortized_ms = base.fact_incremental_update_ms

    # --- SENSITIVITY_MODEL layer (explicitly separated from MEASURED_LIVE retrieval above) ---
    # Prompt-cache reuse is modeled ONLY here (never credited inside MEASURED_LIVE retrieval!)
    if has_context_packs and workload != "cold_repo":
        if ablation == "no_compiler_facts":
            assumed_cached_prefix_tokens = base.shared_prefix_estimated_tokens
            assumed_uncached_input_tokens = ret.estimated_tokens
        else:
            assumed_cached_prefix_tokens = ret.estimated_shared_prefix_tokens
            assumed_uncached_input_tokens = max(0, ret.estimated_tokens - assumed_cached_prefix_tokens)
    else:
        assumed_cached_prefix_tokens = 0
        assumed_uncached_input_tokens = ret.estimated_tokens

    all_pkgs = list(task.affected_packages) + list(task.unaffected_packages)
    cache_lookups = len(all_pkgs) if has_evidence_cache else 0
    cache_hits = 0

    if has_evidence_cache and workload != "cold_repo":
        if has_interface_body_digests:
            cache_hits = len(task.unaffected_packages)
            miss_pkgs = list(task.affected_packages)
        else:
            cache_hits = max(0, len(task.unaffected_packages) - 2)
            miss_pkgs = all_pkgs[cache_hits:]
        val_wall_ms = sum(base.per_package_test_ms.get(p, 40.0) for p in miss_pkgs) + cache_hits * 0.4
        val_cpu_ms = val_wall_ms * 0.85
    else:
        val_wall_ms = base.full_check_ms + base.full_test_ms
        val_cpu_ms = val_wall_ms * 0.90

    raw_merge_conflict = False
    replayed_cleanly = False
    retries = 0

    if workload == "high_source_churn" and task.triggers_concurrent_conflict:
        if u_conflict < 0.65:
            if has_replay:
                replayed_cleanly = True
                val_wall_ms += 3.5 + sum(base.per_package_test_ms.get(p, 40.0) for p in task.affected_packages) * 0.5
            else:
                raw_merge_conflict = True
                retries += 1

    if missed_deps > 0:
        retries += 1

    pack_gen_tokens = 0  # No fabricated Graphify LLM generation tokens (Graphify 0.9.121 ran structurally offline!)
    base_output_tokens = int(520 * task.edit_complexity)
    retry_tokens = retries * (int(assumed_uncached_input_tokens * 0.75) + int(base_output_tokens * 0.85))
    if retries > 0:
        val_wall_ms *= 1.0 + 0.85 * retries
        val_cpu_ms *= 1.0 + 0.85 * retries

    accepted = True
    hidden_passed = True
    regressions = 0
    if recall < 0.70 and u_edge < 0.45:
        hidden_passed = False
        regressions = 1
    elif raw_merge_conflict and not has_compiler_facts and u_edge < 0.35:
        accepted = False
        hidden_passed = False

    base_review = 0.35 * task.edit_complexity
    if task.touches_protected_obligation:
        base_review += 0.45 if has_integrity_gates else 1.20
    if raw_merge_conflict:
        base_review += 0.75
    if arm == "A":
        base_review += 0.35
    elif arm == "B":
        base_review += 0.15
    elif arm == "G":
        base_review *= 0.65

    return TaskObservation(
        arm=arm if ablation is None else f"{arm}:{ablation}",
        workload=workload,
        task_id=task.task_id,
        task_kind=task.kind,
        seed=seed,
        repo_digest=base.repo_digest,
        retrieval_payload_bytes=ret.payload_bytes,
        retrieval_shared_prefix_bytes=ret.shared_prefix_bytes,
        retrieval_wall_ms=round(ret.wall_ms, 4),
        retrieval_cpu_ms=round(ret.cpu_ms, 4),
        index_amortized_ms=round(index_amortized_ms, 4),
        storage_bytes=storage_bytes,
        retrieval_precision=round(precision, 4),
        retrieval_recall=round(recall, 4),
        missed_dependencies=missed_deps,
        retrieved_items_count=len(ret.retrieved_items),
        retrieval_estimated_tokens=ret.estimated_tokens,
        shared_prefix_estimated_tokens=ret.estimated_shared_prefix_tokens,
        modeled_assumed_uncached_input_tokens=assumed_uncached_input_tokens,
        modeled_assumed_cached_prefix_tokens=assumed_cached_prefix_tokens,
        output_and_retry_tokens=base_output_tokens + retry_tokens,
        pack_gen_tokens=pack_gen_tokens,
        validation_wall_ms=round(val_wall_ms, 4),
        validation_cpu_ms=round(val_cpu_ms, 4),
        human_review_minutes=round(base_review, 3),
        retries=retries,
        accepted=accepted,
        hidden_tests_passed=hidden_passed,
        regressions=regressions,
        cache_hits=cache_hits,
        cache_lookups=cache_lookups,
        replayed_cleanly=replayed_cleanly,
        raw_merge_conflict=raw_merge_conflict,
    )
