#!/usr/bin/env python3
"""Read-only workspace fact indexer for MoonBit 1.0 RC1 repositories.

Reads `moon.mod`, per-package `moon.pkg`, `pkg.generated.mbti`, `.mbt` source files,
and `docs/` (never modifying the target repository), builds canonical
`moonbit-source-facts/1` shards per package, publishes a signed `moonbit-graph-manifest/1`
into `FactObjectStore` (SQLite + content-addressed `shards/` & `manifests/`), and
optionally exports disposable Neo4j Cypher and SCIP JSON + Protobuf `.scip`.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import subprocess
import sys
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "export" / "tools"))

import fact_store as fs  # noqa: E402
import exporters as exp  # noqa: E402


DEFAULT_TC = "tc:sha256:4c7b95c28c3b9dfe5e652470d93a2200485d2b70b56f278c61e6af34ea66fdeb"


def sha256_text(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def git_head_revision(repo_dir: Path) -> str:
    res = subprocess.run(
        ["git", "-C", str(repo_dir), "rev-parse", "HEAD"],
        capture_output=True,
        text=True,
        check=False,
    )
    if res.returncode == 0 and res.stdout.strip():
        return f"rev:{res.stdout.strip()}"
    return "rev:" + "0" * 40


def parse_moon_mod_name(repo_dir: Path) -> str:
    mod_file = repo_dir / "moon.mod"
    if not mod_file.exists():
        return repo_dir.name
    m = re.search(r'^\s*name\s*=\s*"([^"]+)"', mod_file.read_text(encoding="utf-8"), re.MULTILINE)
    return m.group(1) if m else repo_dir.name


def parse_moon_pkg_imports(pkg_file: Path) -> list[str]:
    if not pkg_file.exists():
        return []
    text = pkg_file.read_text(encoding="utf-8")
    return sorted(set(re.findall(r'"([A-Za-z0-9_./-]+)"', text)))


def parse_mbti_declarations(mbti_text: str) -> list[dict[str, str]]:
    """Extract exported top-level declarations from `pkg.generated.mbti`."""
    decls: list[dict[str, str]] = []
    lines = mbti_text.splitlines()
    i = 0
    while i < len(lines):
        line = lines[i].strip()
        m_fn = re.match(r"^pub(?:\([a-z]+\))?\s+fn\s+([A-Za-z0-9_:]+)\s*(.*)$", line)
        if m_fn:
            raw_name = m_fn.group(1)
            kind = "method" if "::" in raw_name else "fn"
            decls.append({"name": raw_name, "kind": kind, "visibility": "pub", "signature": line})
            i += 1
            continue
        m_type = re.match(r"^pub(?:\(([a-z]+)\))?\s+(struct|enum|trait|type|typealias|suberror)\s+([A-Za-z0-9_]+)", line)
        if m_type:
            vis_mod = m_type.group(1)
            vis = f"pub_{vis_mod}" if vis_mod else "pub"
            raw_kind = m_type.group(2)
            kind = "error" if raw_kind == "suberror" else raw_kind
            name = m_type.group(3)
            block_lines = [line]
            if "{" in line and "}" not in line:
                i += 1
                while i < len(lines):
                    block_lines.append(lines[i].strip())
                    if lines[i].strip().startswith("}"):
                        break
                    i += 1
            decls.append({"name": name, "kind": kind, "visibility": vis, "signature": " ".join(block_lines)})
            i += 1
            continue
        i += 1
    return decls


def locate_symbol_span(pkg_dir: Path, repo_dir: Path, name: str) -> dict[str, Any]:
    short_name = name.split("::")[-1]
    pattern = re.compile(rf"\b(fn|struct|enum|trait|type|suberror|typealias)\s+(?:[A-Za-z0-9_]+::)?{re.escape(short_name)}\b")
    for mbt in sorted(pkg_dir.glob("*.mbt")):
        if mbt.name.endswith("_test.mbt"):
            continue
        lines = mbt.read_text(encoding="utf-8").splitlines()
        for idx, ln in enumerate(lines):
            m = pattern.search(ln)
            if m:
                rel = mbt.relative_to(repo_dir).as_posix()
                col = ln.find(short_name)
                return {
                    "file_path": rel,
                    "start_line": idx,
                    "start_col": max(col, 0),
                    "end_line": idx,
                    "end_col": max(col, 0) + len(short_name),
                }
    fallback = next((p for p in sorted(pkg_dir.glob("*.mbt")) if not p.name.endswith("_test.mbt")), None)
    rel = fallback.relative_to(repo_dir).as_posix() if fallback else (pkg_dir / "pkg.generated.mbti").relative_to(repo_dir).as_posix()
    return {"file_path": rel, "start_line": 0, "start_col": 0, "end_line": 0, "end_col": len(short_name)}


def index_workspace(
    repo_dir: Path,
    store_dir: Path,
    toolchain_digest: str = DEFAULT_TC,
    hmac_key: bytes | None = None,
) -> dict[str, Any]:
    repo_dir = repo_dir.resolve()
    revision = git_head_revision(repo_dir)
    mod_name = parse_moon_mod_name(repo_dir)
    repo_id = f"repo:{mod_name}"

    pkg_dirs = sorted(p.parent for p in repo_dir.glob("packages/*/moon.pkg"))
    if not pkg_dirs and (repo_dir / "moon.pkg").exists():
        pkg_dirs = [repo_dir]

    # First pass: compute package interface digests & symbol index across packages
    pkg_infos: dict[str, dict[str, Any]] = {}
    defver_by_pkg_leaf_and_name: dict[tuple[str, str], str] = {}

    for pdir in pkg_dirs:
        rel_pkg = pdir.relative_to(repo_dir).as_posix()
        full_pkg = f"{mod_name}/{rel_pkg}" if rel_pkg != "." else mod_name
        leaf = pdir.name
        mbti_path = pdir / "pkg.generated.mbti"
        mbti_text = mbti_path.read_text(encoding="utf-8") if mbti_path.exists() else ""
        src_concat = "\n".join(
            f"// {f.name}\n{f.read_text(encoding='utf-8')}"
            for f in sorted(pdir.glob("*.mbt"))
            if not f.name.endswith("_test.mbt")
        )
        pkg_source_digest = f"sha256:{sha256_text(src_concat)}"
        pkg_if_digest = f"if:sha256:{sha256_text(mbti_text)}"
        decls = parse_mbti_declarations(mbti_text)
        imports = parse_moon_pkg_imports(pdir / "moon.pkg")

        pkg_infos[rel_pkg] = {
            "dir": pdir,
            "rel_pkg": rel_pkg,
            "full_pkg": full_pkg,
            "leaf": leaf,
            "mbti_path": mbti_path,
            "mbti_text": mbti_text,
            "src_concat": src_concat,
            "pkg_source_digest": pkg_source_digest,
            "pkg_if_digest": pkg_if_digest,
            "decls": decls,
            "imports": imports,
        }
        for d in decls:
            safe_id = d["name"].replace("::", ".")
            if_d = f"if:sha256:{sha256_text(d['signature'])}"
            body_d = f"body:sha256:{sha256_text(src_concat + '::' + d['name'])}"
            ver_id = f"ver:{rel_pkg}:{safe_id}:{if_d[10:18]}:{body_d[12:20]}"
            defver_by_pkg_leaf_and_name[(leaf, d["name"])] = ver_id

    # Second pass: build canonical moonbit-source-facts/1 shard per package and publish manifest
    with fs.FactObjectStore(store_dir) as store:
        pkg_shard_digests: dict[str, str] = {}
        wrote_new_count = 0

        for rel_pkg, info in sorted(pkg_infos.items()):
            pdir = info["dir"]
            entities: list[dict[str, Any]] = []
            edges: list[dict[str, Any]] = []

            # Anchor Repository + Snapshot + BuildArtifact (.mbti) in shard
            entities.append({
                "entity_id": repo_id,
                "entity_type": "Repository",
                "revision": revision,
                "provenance": "build_metadata",
                "properties": {"repository_id": repo_id, "name": mod_name, "default_branch": "master"},
            })
            entities.append({
                "entity_id": revision,
                "entity_type": "Snapshot",
                "revision": revision,
                "provenance": "build_metadata",
                "properties": {"revision": revision, "repository_id": repo_id, "toolchain_digest": toolchain_digest},
            })
            edges.append({
                "edge_id": f"edge:{rel_pkg}:repo-snap",
                "rel_type": "CONTAINS",
                "revision": revision,
                "from_revision": revision,
                "from_id": repo_id,
                "to_revision": revision,
                "to_id": revision,
                "provenance": "build_metadata",
            })

            mbti_art_id = f"art:sha256:{sha256_text(info['mbti_text'])}"
            entities.append({
                "entity_id": mbti_art_id,
                "entity_type": "BuildArtifact",
                "revision": revision,
                "provenance": "build_metadata",
                "properties": {
                    "artifact_digest": mbti_art_id,
                    "kind": "mbti",
                    "package": rel_pkg,
                    "target": "wasm",
                    "toolchain_digest": toolchain_digest,
                    "relative_path": f"{rel_pkg}/pkg.generated.mbti",
                },
            })

            dep_if_map: dict[str, str] = {}
            imported_leaves: list[str] = []
            for imp in info["imports"]:
                for other_rel, other_info in pkg_infos.items():
                    if imp == other_info["full_pkg"] or imp.endswith("/" + other_info["leaf"]):
                        dep_if_map[other_rel] = other_info["pkg_if_digest"]
                        imported_leaves.append(other_info["leaf"])

            closure_seed = "|".join([info["pkg_source_digest"]] + [f"{k}={v}" for k, v in sorted(dep_if_map.items())])
            pkg_closure_digest = f"cl:sha256:{sha256_text(closure_seed)}"

            for d in info["decls"]:
                safe_id = d["name"].replace("::", ".")
                lid = f"def:{rel_pkg}/{d['kind']}/{safe_id}"
                if_d = f"if:sha256:{sha256_text(d['signature'])}"
                body_d = f"body:sha256:{sha256_text(info['src_concat'] + '::' + d['name'])}"
                ver_id = defver_by_pkg_leaf_and_name[(info["leaf"], d["name"])]
                span = locate_symbol_span(pdir, repo_dir, d["name"])

                entities.append({
                    "entity_id": lid,
                    "entity_type": "LogicalDefinition",
                    "revision": revision,
                    "provenance": "compiler_resolved",
                    "properties": {
                        "logical_id": lid,
                        "package": rel_pkg,
                        "kind": d["kind"],
                        "name": d["name"],
                        "visibility": d["visibility"],
                        "span": span,
                    },
                })
                entities.append({
                    "entity_id": ver_id,
                    "entity_type": "DefinitionVersion",
                    "revision": revision,
                    "provenance": "compiler_resolved",
                    "properties": {
                        "logical_id": lid,
                        "interface_digest": if_d,
                        "body_digest": body_d,
                        "closure_digest": pkg_closure_digest,
                        "package": rel_pkg,
                        "signature": d["signature"],
                        "span": span,
                        "target": "wasm",
                    },
                })
                edges.append({
                    "edge_id": f"edge:{rel_pkg}:snap-def:{safe_id}",
                    "rel_type": "CONTAINS",
                    "revision": revision,
                    "from_revision": revision,
                    "from_id": revision,
                    "to_revision": revision,
                    "to_id": ver_id,
                    "provenance": "compiler_resolved",
                })
                edges.append({
                    "edge_id": f"edge:{rel_pkg}:ver-of:{safe_id}",
                    "rel_type": "VERSION_OF",
                    "revision": revision,
                    "from_revision": revision,
                    "from_id": ver_id,
                    "to_revision": revision,
                    "to_id": lid,
                    "provenance": "compiler_resolved",
                })
                edges.append({
                    "edge_id": f"edge:{rel_pkg}:mbti-from:{safe_id}",
                    "rel_type": "DERIVED_FROM",
                    "revision": revision,
                    "from_revision": revision,
                    "from_id": mbti_art_id,
                    "to_revision": revision,
                    "to_id": ver_id,
                    "provenance": "build_metadata",
                })

            # Detect cross-package @<leaf>.<fn>( call sites from source (parser_extracted provenance!)
            pkg_defvers = [e["entity_id"] for e in entities if e["entity_type"] == "DefinitionVersion"]
            primary_ver = pkg_defvers[0] if pkg_defvers else None
            if primary_ver:
                for mbt in sorted(pdir.glob("*.mbt")):
                    if mbt.name.endswith("_test.mbt"):
                        continue
                    rel_mbt = mbt.relative_to(repo_dir).as_posix()
                    for line_idx, line in enumerate(mbt.read_text(encoding="utf-8").splitlines()):
                        for m_call in re.finditer(r"@([a-z0-9_]+)\.([a-zA-Z0-9_]+)\s*\(", line):
                            callee_leaf, callee_fn = m_call.group(1), m_call.group(2)
                            target_ver = defver_by_pkg_leaf_and_name.get((callee_leaf, callee_fn))
                            if target_ver and callee_leaf in imported_leaves:
                                edges.append({
                                    "edge_id": f"edge:{rel_pkg}:call:{line_idx}:{m_call.start()}:{callee_leaf}.{callee_fn}",
                                    "rel_type": "CALLS",
                                    "revision": revision,
                                    "from_revision": revision,
                                    "from_id": primary_ver,
                                    "to_revision": revision,
                                    "to_id": target_ver,
                                    "provenance": "parser_extracted",
                                    "properties": {
                                        "call_site_file": rel_mbt,
                                        "call_site_line": line_idx,
                                        "call_site_col": m_call.start(),
                                    },
                                })

            shard_doc = fs.build_fact_shard(
                revision=revision,
                toolchain_digest=toolchain_digest,
                package=rel_pkg,
                entities=entities,
                edges=edges,
                shard_key={
                    "package_source_digest": info["pkg_source_digest"],
                    "dependency_interface_digests": dep_if_map,
                    "toolchain_digest": toolchain_digest,
                    "schema_version": fs.SUPPORTED_FACT_SCHEMA,
                },
            )
            sd, wrote_new = store.write_shard(shard_doc)
            pkg_shard_digests[rel_pkg] = sd
            if wrote_new:
                wrote_new_count += 1

        manifest = store.publish_manifest(
            revision,
            toolchain_digest,
            pkg_shard_digests,
            secret_key=hmac_key,
            key_id="workspace-indexer-v1",
        )
        snap = store.export_revision_snapshot(revision)
        return {
            "revision": revision,
            "module": mod_name,
            "packages_indexed": len(pkg_shard_digests),
            "shards_written": wrote_new_count,
            "manifest_digest": manifest["manifest_digest"],
            "entity_count": len(snap["entities"]),
            "edge_count": len(snap["edges"]),
            "manifest": manifest,
        }


def main() -> int:
    parser = argparse.ArgumentParser(description="Index a MoonBit workspace into FactObjectStore + optional Neo4j/SCIP export")
    parser.add_argument("--repo", type=Path, required=True)
    parser.add_argument("--store", type=Path, required=True)
    parser.add_argument("--toolchain", default=DEFAULT_TC)
    parser.add_argument("--cypher-out", type=Path, default=None)
    parser.add_argument("--scip-json-out", type=Path, default=None)
    parser.add_argument("--scip-pb-out", type=Path, default=None)
    args = parser.parse_args()

    summary = index_workspace(args.repo, args.store, toolchain_digest=args.toolchain)
    if args.cypher_out or args.scip_json_out or args.scip_pb_out:
        with fs.FactObjectStore(args.store) as store:
            snap = store.export_revision_snapshot(summary["revision"])
            if args.cypher_out:
                args.cypher_out.write_text(exp.generate_neo4j_cypher_projection(snap), encoding="utf-8")
            if args.scip_json_out or args.scip_pb_out:
                idx = exp.build_scip_index(
                    snap,
                    project_root=f"file://{args.repo.resolve()}",
                    module_name=summary["module"].split("/")[-1],
                )
                if args.scip_json_out:
                    args.scip_json_out.write_text(json.dumps(idx, indent=2, sort_keys=True) + "\n", encoding="utf-8")
                if args.scip_pb_out:
                    args.scip_pb_out.write_bytes(exp.encode_scip_protobuf(idx))
    print(json.dumps({k: v for k, v in summary.items() if k != "manifest"}, sort_keys=True))
    return 0


if __name__ == "__main__":
    sys.exit(main())
