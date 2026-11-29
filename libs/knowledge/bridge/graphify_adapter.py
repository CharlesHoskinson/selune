#!/usr/bin/env python3
"""Optional Non-Code Knowledge Layer Adapter (libs/knowledge, Sec 12 & Sec 22).

Strict Architectural Rules:
1. Calls installed Graphify (0.9.121) ONLY on non-code sources (.md, .yaml, .yml, .json,
   .txt, .rst, .toml) — NEVER extracts MoonBit code facts (.mbt, .mbti, .mbtp, .qnt, held_out_tests/).
2. Links extracted non-code concepts to compiler-resolved LogicalDefId entries via DESCRIBES
   edges strictly labeled provenance="llm_inferred".
3. Stores extraction artifacts in an object store keyed by (doc_hash, model, prompt_version).
4. Scans all document content with the pre-assembly secret scanner before storing or returning.
5. Fail-open (Sec 22): when Graphify or the knowledge object store is unavailable, stale,
   or corrupted, queries degrade cleanly to compiler facts with zero impact on commit correctness.
"""

from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import re
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any

# Load context_engine secret & injection scanner directly so no secret ever enters knowledge store
_CTX_BRIDGE = Path(__file__).resolve().parents[2] / "context/bridge/context_engine.py"
_spec = importlib.util.spec_from_file_location("context_engine", _CTX_BRIDGE)
assert _spec and _spec.loader
_ctx_mod = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_ctx_mod)

NON_CODE_EXTENSIONS = {".md", ".markdown", ".yaml", ".yml", ".json", ".toml", ".txt", ".rst"}
FORBIDDEN_CODE_EXTENSIONS = {".mbt", ".mbti", ".mbtp", ".qnt"}
DEFAULT_MODEL = "graphify-structural-noncode-v1"
DEFAULT_PROMPT_VERSION = "noncode-describes/1"


def canonical_json(obj: Any) -> str:
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=False)


def sha256_hex(data: str | bytes) -> str:
    raw = data.encode("utf-8") if isinstance(data, str) else data
    return hashlib.sha256(raw).hexdigest()


def is_allowed_non_code_path(path: Path) -> tuple[bool, str]:
    candidates = [path]
    try:
        resolved = path.resolve()
        if resolved != path:
            candidates.append(resolved)
    except Exception:
        pass
    for cand in candidates:
        norm = str(cand).replace("\\", "/")
        if _ctx_mod.is_held_out_path(norm):
            return False, "held_out_isolation"
        ext = cand.suffix.lower()
        if ext in FORBIDDEN_CODE_EXTENSIONS:
            return False, "forbidden_moonbit_or_spec_code"
    if path.suffix.lower() not in NON_CODE_EXTENSIONS:
        return False, "unsupported_extension"
    return True, "allowed_non_code"


def find_graphify_python() -> str | None:
    gbin = shutil.which("graphify")
    if gbin:
        try:
            first_line = Path(gbin).read_text(encoding="utf-8", errors="ignore").splitlines()[0]
            if first_line.startswith("#!"):
                py = first_line[2:].strip()
                if Path(py).is_file():
                    return py
        except Exception:
            pass
    return None


def invoke_graphify_on_doc(doc_path: Path, graphify_python: str | None = None) -> dict[str, Any]:
    """Invokes installed Graphify 0.9.121 non-code extractor on a single non-code file."""
    ok, reason = is_allowed_non_code_path(doc_path)
    if not ok:
        raise ValueError(f"Refused to run Graphify on `{doc_path}`: {reason}")

    py = graphify_python or find_graphify_python()
    if not py:
        raise RuntimeError("graphify runtime unavailable")

    ext = doc_path.suffix.lower()
    if ext in (".md", ".markdown"):
        fn_name = "extract_markdown"
    elif ext in (".yaml", ".yml"):
        fn_name = "extract_yaml"
    elif ext == ".json":
        fn_name = "extract_json"
    else:
        # Plain text / toml / rst fallback handled structurally after checking graphify version
        fn_name = None

    if fn_name is not None:
        script = (
            "import json, importlib.metadata; from pathlib import Path; "
            f"from graphify.extract import {fn_name}; "
            f"res = {fn_name}(Path(r'''{str(doc_path)}''')); "
            "print(json.dumps({'graphify_version': importlib.metadata.version('graphifyy'), 'extraction': res}))"
        )
        proc = subprocess.run([py, "-c", script], capture_output=True, text=True, timeout=30)
        if proc.returncode != 0:
            raise RuntimeError(f"graphify extraction failed: {proc.stderr.strip()}")
        return json.loads(proc.stdout)

    # Check graphify version for plain text docs
    proc = subprocess.run(
        [py, "-c", "import importlib.metadata; print(importlib.metadata.version('graphifyy'))"],
        capture_output=True,
        text=True,
        timeout=15,
    )
    if proc.returncode != 0:
        raise RuntimeError("graphify version probe failed")
    return {
        "graphify_version": proc.stdout.strip(),
        "extraction": {
            "nodes": [{"id": sha256_hex(str(doc_path))[:16], "label": doc_path.name, "file_type": "document"}],
            "edges": [],
            "raw_calls": [],
        },
    }


def compute_object_store_key(doc_hash: str, model: str, prompt_version: str) -> str:
    key_payload = canonical_json(
        {
            "doc_hash": doc_hash,
            "model": model,
            "prompt_version": prompt_version,
        }
    )
    return "sha256:" + sha256_hex(key_payload)


def match_logical_def_ids(
    doc_text: str,
    extraction: dict[str, Any],
    compiler_definitions: list[dict[str, Any]],
) -> list[dict[str, Any]]:
    """Links extracted non-code concepts/mentions to compiler-resolved LogicalDefId via DESCRIBES edges."""
    # Build lookup index from compiler facts: "pkg.name" and bare "name" -> LogicalDefId
    by_qualified: dict[str, str] = {}
    by_bare: dict[str, list[str]] = {}
    for d in compiler_definitions:
        lid = d["logical_id"]  # def:<pkg[/subpkg]>/<kind>/<name>
        parts = lid.removeprefix("def:").split("/")
        if len(parts) >= 3:
            pkg_full = "/".join(parts[:-2])
            pkg_leaf = parts[-3]
            name = parts[-1]
            by_qualified[f"{pkg_full}.{name}"] = lid
            by_qualified[f"{pkg_leaf}.{name}"] = lid
            by_qualified[f"{pkg_full}/{name}"] = lid
            by_qualified[f"{pkg_leaf}::{name}"] = lid
            by_bare.setdefault(name, []).append(lid)

    nodes_by_id = {n["id"]: n for n in extraction.get("nodes", [])}
    links: list[dict[str, Any]] = []
    seen: set[tuple[str, str]] = set()

    # 1. From Graphify's markdown raw_calls (high-signal inline code mentions)
    for rc in extraction.get("raw_calls", []):
        callee = rc.get("callee", "")
        quals = rc.get("qualifiers", [])
        ctx = rc.get("context", "")
        caller_node = nodes_by_id.get(rc.get("caller_nid", ""), {})
        concept_label = caller_node.get("label", rc.get("caller_nid", "document"))

        target_lid = None
        if ctx in by_qualified:
            target_lid = by_qualified[ctx]
        elif quals and f"{quals[-1]}.{callee}" in by_qualified:
            target_lid = by_qualified[f"{quals[-1]}.{callee}"]
        elif callee in by_bare and len(by_bare[callee]) == 1:
            target_lid = by_bare[callee][0]

        if target_lid:
            pair = (concept_label, target_lid)
            if pair not in seen:
                seen.add(pair)
                links.append(
                    {
                        "concept_id": rc.get("caller_nid", concept_label),
                        "concept_label": concept_label,
                        "relation": "DESCRIBES",
                        "target_def": target_lid,
                        "provenance": "llm_inferred",
                        "source_location": rc.get("source_location", ""),
                        "mention": ctx or callee,
                    }
                )

    # 2. For YAML/JSON/text configs, scan qualified `pkg.symbol` mentions in redacted text
    for qual_name, lid in sorted(by_qualified.items()):
        if re.search(rf"(?<![A-Za-z0-9_]){re.escape(qual_name)}(?![A-Za-z0-9_])", doc_text):
            concept_id = extraction.get("nodes", [{}])[0].get("id", "doc_root")
            concept_label = extraction.get("nodes", [{}])[0].get("label", "document")
            if (concept_label, lid) not in seen and not any(l["target_def"] == lid for l in links):
                seen.add((concept_label, lid))
                links.append(
                    {
                        "concept_id": concept_id,
                        "concept_label": concept_label,
                        "relation": "DESCRIBES",
                        "target_def": lid,
                        "provenance": "llm_inferred",
                        "source_location": "config_mention",
                        "mention": qual_name,
                    }
                )

    links.sort(key=lambda x: (x["target_def"], x["concept_id"]))
    return links


def ingest_non_code_corpus(
    *,
    docs_dir: Path,
    object_store_dir: Path,
    compiler_definitions: list[dict[str, Any]],
    model: str = DEFAULT_MODEL,
    prompt_version: str = DEFAULT_PROMPT_VERSION,
    graphify_python: str | None = None,
) -> dict[str, Any]:
    """Extracts non-code docs via Graphify, stores keyed objects, and rejects MoonBit code files."""
    object_store_dir.mkdir(parents=True, exist_ok=True)
    ingested: list[dict[str, Any]] = []
    rejected_files: list[dict[str, Any]] = []
    all_describes_edges: list[dict[str, Any]] = []
    all_entries: list[dict[str, Any]] = []
    graphify_version = "unknown"

    for p in sorted(docs_dir.rglob("*")):
        if not p.is_file():
            continue
        ok, reason = is_allowed_non_code_path(p)
        if not ok:
            rejected_files.append({"path": str(p.relative_to(docs_dir)), "reason": reason})
            continue

        raw_text = p.read_text(encoding="utf-8", errors="replace")
        sec = _ctx_mod.scan_secrets(raw_text, str(p.name))
        safe_text = sec["redacted_text"]
        inj_hits = _ctx_mod.scan_prompt_injections(safe_text, str(p.name))
        doc_hash = "sha256:" + sha256_hex(raw_text)
        obj_key = compute_object_store_key(doc_hash, model, prompt_version)
        obj_path = object_store_dir / f"{obj_key.removeprefix('sha256:')}.json"

        # Cache hit check by (doc_hash, model, prompt_version)
        if obj_path.is_file():
            artifact = json.loads(obj_path.read_text(encoding="utf-8"))
            graphify_version = artifact.get("graphify_version", graphify_version)
            cache_hit = True
        else:
            res = invoke_graphify_on_doc(p, graphify_python=graphify_python)
            graphify_version = res["graphify_version"]
            extraction = res["extraction"]
            links = match_logical_def_ids(safe_text, extraction, compiler_definitions)
            artifact = {
                "schema": "moonbit-knowledge-object/1",
                "object_key": obj_key,
                "doc_path": str(p.relative_to(docs_dir)),
                "doc_hash": doc_hash,
                "model": model,
                "prompt_version": prompt_version,
                "graphify_version": graphify_version,
                "provenance": "llm_inferred",
                "secret_findings_redacted": len(sec["findings"]),
                "injection_flags": inj_hits,
                "concepts": [
                    {
                        "id": n.get("id", ""),
                        "label": n.get("label", ""),
                        "kind": n.get("node_kind", "concept"),
                    }
                    for n in extraction.get("nodes", [])
                ],
                "describes_edges": links,
                "summary_redacted": safe_text[:1000],
            }
            obj_path.write_text(json.dumps(artifact, indent=2, sort_keys=True), encoding="utf-8")
            cache_hit = False

        ingested.append(
            {
                "doc_path": artifact["doc_path"],
                "doc_hash": doc_hash,
                "object_key": obj_key,
                "cache_hit": cache_hit,
                "describes_count": len(artifact["describes_edges"]),
            }
        )
        for edge in artifact["describes_edges"]:
            all_describes_edges.append(edge)
            all_entries.append(
                {
                    "concept_id": edge["concept_id"],
                    "doc_path": artifact["doc_path"],
                    "doc_hash": doc_hash,
                    "target_def": edge["target_def"],
                    "relation": "DESCRIBES",
                    "provenance": "llm_inferred",
                    "summary": f"{edge['concept_label']} mentions {edge['mention']} (doc={artifact['doc_path']})",
                }
            )

    layer_bundle = {
        "schema": "moonbit-knowledge-layer/1",
        "graphify_version": graphify_version,
        "model": model,
        "prompt_version": prompt_version,
        "provenance": "llm_inferred",
        "ingested_docs": ingested,
        "rejected_code_files": rejected_files,
        "describes_edges": all_describes_edges,
        "entries": all_entries,
    }
    layer_digest = "sha256:" + sha256_hex(canonical_json(layer_bundle))
    layer_bundle["knowledge_layer_digest"] = layer_digest
    return layer_bundle


def query_with_fail_open(
    *,
    target_def: str,
    compiler_facts: dict[str, Any],
    knowledge_bundle_path: Path | None,
    expected_doc_hashes: dict[str, str] | None = None,
) -> dict[str, Any]:
    """Fail-open query (Sec 22): degrades cleanly to compiler facts when knowledge layer is missing/stale/corrupt."""
    compiler_def = next(
        (d for d in compiler_facts.get("definitions", []) if d["logical_id"] == target_def),
        None,
    )
    compiler_edges = [
        e for e in compiler_facts.get("edges", []) if e.get("from") == target_def or e.get("to") == target_def
    ]

    knowledge_status = "ok"
    knowledge_reason = "fresh_and_available"
    knowledge_links: list[dict[str, Any]] = []

    if knowledge_bundle_path is None or not knowledge_bundle_path.is_file():
        knowledge_status = "degraded"
        knowledge_reason = "knowledge_layer_unavailable"
    else:
        try:
            bundle = json.loads(knowledge_bundle_path.read_text(encoding="utf-8"))
            # Check staleness if expected_doc_hashes provided
            stale = False
            if expected_doc_hashes:
                seen_hashes = {d["doc_path"]: d["doc_hash"] for d in bundle.get("ingested_docs", [])}
                for path_k, exp_h in expected_doc_hashes.items():
                    if seen_hashes.get(path_k) != exp_h:
                        stale = True
                        break
            if stale:
                knowledge_status = "degraded"
                knowledge_reason = "knowledge_layer_stale"
            else:
                knowledge_links = [
                    e
                    for e in bundle.get("describes_edges", [])
                    if e.get("target_def") == target_def and e.get("provenance") == "llm_inferred"
                ]
        except Exception as exc:
            knowledge_status = "degraded"
            knowledge_reason = f"knowledge_layer_corrupt:{type(exc).__name__}"

    return {
        "target_def": target_def,
        "commit_path_affected": False,
        "authoritative_source_wins": True,
        "compiler_facts": {
            "provenance": "compiler_resolved",
            "definition": compiler_def,
            "edges": compiler_edges,
        },
        "knowledge_layer": {
            "status": knowledge_status,
            "reason": knowledge_reason,
            "provenance": "llm_inferred",
            "describes": knowledge_links,
        },
    }


def run_self_test() -> dict[str, Any]:
    docs_dir = Path(__file__).resolve().parent.parent / "fixtures/docs_corpus"
    store_dir = Path("/mnt/ai-scratch/mbt-work/policy-context/knowledge_obj_store")
    if store_dir.exists():
        shutil.rmtree(store_dir)

    compiler_facts = {
        "definitions": [
            {"logical_id": "def:packages/auth/fn/verify", "signature": "pub fn verify(Token, &Clock) -> Claims?"},
            {"logical_id": "def:packages/auth/fn/normalize_subject", "signature": "pub fn normalize_subject(String) -> String"},
            {"logical_id": "def:packages/clock/fn/now_ms", "signature": "pub fn now_ms() -> Int64"},
            {"logical_id": "def:packages/ratelimit/fn/allow", "signature": "pub fn allow(Token) -> Bool"},
            {"logical_id": "def:packages/ledger/fn/post", "signature": "pub fn post(Entry) -> Result[Unit, LedgerErr]"},
            {"logical_id": "def:packages/api/fn/handle", "signature": "pub fn handle(Request) -> Response"},
        ],
        "edges": [
            {"from": "def:packages/auth/fn/verify", "kind": "DEPENDS_ON", "to": "def:packages/clock/fn/now_ms"},
            {"from": "def:packages/ratelimit/fn/allow", "kind": "CALLS", "to": "def:packages/auth/fn/verify"},
        ],
    }

    # 1. Ingest non-code docs (and verify trap_code.mbt is strictly rejected!)
    bundle1 = ingest_non_code_corpus(
        docs_dir=docs_dir,
        object_store_dir=store_dir,
        compiler_definitions=compiler_facts["definitions"],
    )
    # 2. Second ingest should hit object store cache keyed by (doc_hash, model, prompt_version)
    bundle2 = ingest_non_code_corpus(
        docs_dir=docs_dir,
        object_store_dir=store_dir,
        compiler_definitions=compiler_facts["definitions"],
    )
    bundle_path = store_dir / "knowledge_bundle.json"
    bundle_path.write_text(json.dumps(bundle1, indent=2), encoding="utf-8")

    # 3. Normal query returns compiler facts + llm_inferred DESCRIBES edges
    q_ok = query_with_fail_open(
        target_def="def:packages/auth/fn/verify",
        compiler_facts=compiler_facts,
        knowledge_bundle_path=bundle_path,
    )
    # 4. Fail-open test A: knowledge layer unavailable (missing path)
    q_missing = query_with_fail_open(
        target_def="def:packages/auth/fn/verify",
        compiler_facts=compiler_facts,
        knowledge_bundle_path=store_dir / "nonexistent.json",
    )
    # 5. Fail-open test B: knowledge layer stale (doc hash changed)
    q_stale = query_with_fail_open(
        target_def="def:packages/auth/fn/verify",
        compiler_facts=compiler_facts,
        knowledge_bundle_path=bundle_path,
        expected_doc_hashes={"architecture.md": "sha256:stale_hash_mismatch"},
    )
    # 6. Fail-open test C: knowledge layer corrupted JSON
    bad_path = store_dir / "corrupt.json"
    bad_path.write_text("{broken json", encoding="utf-8")
    q_corrupt = query_with_fail_open(
        target_def="def:packages/auth/fn/verify",
        compiler_facts=compiler_facts,
        knowledge_bundle_path=bad_path,
    )

    # 7. Held-out Markdown exclusion check (P0-14 / C07)
    ho_ok, ho_reason = is_allowed_non_code_path(Path("held_out_tests/secret_spec.md"))
    held_out_md_rejected = (not ho_ok) and (ho_reason == "held_out_isolation")

    trap_rejected = any(r["path"] == "trap_code.mbt" and r["reason"] == "forbidden_moonbit_or_spec_code" for r in bundle1["rejected_code_files"])
    all_llm_inferred = len(bundle1["describes_edges"]) >= 5 and all(
        e["provenance"] == "llm_inferred" and e["relation"] == "DESCRIBES"
        for e in bundle1["describes_edges"]
    )
    second_run_cached = all(d["cache_hit"] for d in bundle2["ingested_docs"])
    fail_open_ok = (
        q_ok["knowledge_layer"]["status"] == "ok"
        and len(q_ok["knowledge_layer"]["describes"]) >= 1
        and q_missing["knowledge_layer"]["status"] == "degraded"
        and q_missing["compiler_facts"]["definition"]["logical_id"] == "def:packages/auth/fn/verify"
        and q_missing["commit_path_affected"] is False
        and q_stale["knowledge_layer"]["status"] == "degraded"
        and q_stale["knowledge_layer"]["reason"] == "knowledge_layer_stale"
        and q_stale["compiler_facts"]["definition"]["logical_id"] == "def:packages/auth/fn/verify"
        and q_corrupt["knowledge_layer"]["status"] == "degraded"
        and q_corrupt["compiler_facts"]["definition"]["logical_id"] == "def:packages/auth/fn/verify"
    )
    shutil.rmtree(store_dir, ignore_errors=True)
    return {
        "component": "libs/knowledge",
        "passed": trap_rejected and held_out_md_rejected and all_llm_inferred and second_run_cached and fail_open_ok,
        "graphify_version": bundle1["graphify_version"],
        "trap_mbt_rejected": trap_rejected,
        "held_out_md_rejected": held_out_md_rejected,
        "all_edges_describes_llm_inferred": all_llm_inferred,
        "describes_edge_count": len(bundle1["describes_edges"]),
        "object_store_cache_hit_on_rerun": second_run_cached,
        "fail_open_missing_stale_corrupt_passed": fail_open_ok,
        "sample_edges": bundle1["describes_edges"][:6],
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Graphify Non-Code Knowledge Layer Adapter")
    sub = parser.add_subparsers(dest="cmd", required=True)
    sub.add_parser("self-test", help="Verify Graphify non-code extraction, provenance, caching, and fail-open behavior")

    p_ing = sub.add_parser("ingest", help="Ingest non-code docs with Graphify and link to compiler facts")
    p_ing.add_argument("--docs-dir", required=True)
    p_ing.add_argument("--facts", required=True)
    p_ing.add_argument("--object-store", required=True)
    p_ing.add_argument("--out", required=True)
    p_ing.add_argument("--model", default=DEFAULT_MODEL)
    p_ing.add_argument("--prompt-version", default=DEFAULT_PROMPT_VERSION)

    args = parser.parse_args()
    if args.cmd == "self-test":
        res = run_self_test()
        print(json.dumps(res, indent=2))
        return 0 if res["passed"] else 1
    if args.cmd == "ingest":
        facts = json.loads(Path(args.facts).read_text(encoding="utf-8"))
        bundle = ingest_non_code_corpus(
            docs_dir=Path(args.docs_dir),
            object_store_dir=Path(args.object_store),
            compiler_definitions=facts.get("definitions", []),
            model=args.model,
            prompt_version=args.prompt_version,
        )
        Path(args.out).write_text(json.dumps(bundle, indent=2, sort_keys=True), encoding="utf-8")
        print(json.dumps({"knowledge_layer_digest": bundle["knowledge_layer_digest"], "edges": len(bundle["describes_edges"])}))
        return 0
    return 1


if __name__ == "__main__":
    sys.exit(main())
