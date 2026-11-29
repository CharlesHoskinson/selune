#!/usr/bin/env python3
"""End-to-end tests for libs/export/tools/exporters.py:
- Disposable Neo4j Cypher projection (constraints, single-revision nodes, non-merged provenance edges, rejects PROVES)
- SCIP Index JSON + binary Protobuf (.scip) encoding verified with an independent wire-format decoder
"""

from __future__ import annotations

import json
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "facts" / "tools"))

import exporters as exp  # noqa: E402
import fact_store as fs  # noqa: E402
import test_fact_store as tfs  # noqa: E402


def decode_pb_fields(buf: bytes) -> list[tuple[int, int, int | bytes]]:
    """Minimal independent proto3 wire decoder to verify emitted .scip binary framing."""
    i = 0
    n = len(buf)
    fields: list[tuple[int, int, int | bytes]] = []

    def read_varint() -> int:
        nonlocal i
        shift = 0
        val = 0
        while True:
            b = buf[i]
            i += 1
            val |= (b & 0x7F) << shift
            if not (b & 0x80):
                return val
            shift += 7

    while i < n:
        tag = read_varint()
        fnum = tag >> 3
        wtype = tag & 0x7
        if wtype == 0:
            fields.append((fnum, wtype, read_varint()))
        elif wtype == 2:
            length = read_varint()
            payload = buf[i : i + length]
            assert len(payload) == length
            i += length
            fields.append((fnum, wtype, payload))
        else:
            raise AssertionError(f"Unexpected wire type {wtype} at offset {i}")
    return fields


def run_tests() -> None:
    with tempfile.TemporaryDirectory(prefix="mbt-export-test-") as td:
        store_dir = Path(td) / "objstore"
        with fs.FactObjectStore(store_dir) as store:
            d_clock, _ = store.write_shard(tfs.make_pkg_shard(tfs.REV1, "clock", "a"))
            d_auth, _ = store.write_shard(tfs.make_pkg_shard(tfs.REV1, "auth", "b", extra_edge_to="ver:clock:run:aaaaaaaa"))
            store.publish_manifest(tfs.REV1, tfs.TC1, {"clock": d_clock, "auth": d_auth})

            snap = store.export_revision_snapshot(tfs.REV1)

            # 1. Neo4j Cypher projection
            cypher = exp.generate_neo4j_cypher_projection(snap)
            assert "GENERATED DISPOSABLE NEO4J PROJECTION" in cypher
            assert "Never in the commit path" in cypher
            assert "CREATE CONSTRAINT" in cypher
            assert "MERGE (n:`DefinitionVersion`" in cypher
            assert "provenance: 'compiler_resolved'" in cypher
            assert "provenance: 'llm_inferred'" in cypher
            assert "PROVES" not in cypher

            # Reject unqualified PROVES in Neo4j exporter
            bad_snap = json.loads(json.dumps(snap))
            bad_snap["edges"][0]["rel_type"] = "PROVES"
            try:
                exp.generate_neo4j_cypher_projection(bad_snap)
                raise AssertionError("Neo4j exporter should reject PROVES edge")
            except ValueError:
                pass

            # 2. SCIP JSON + Protobuf wire-format export
            scip_idx = exp.build_scip_index(snap, project_root="file:///repo/ledgerflow", module_name="ledgerflow", version="0.1.0")
            assert scip_idx["metadata"]["tool_info"]["name"] == "moonbit-agentic-export"
            assert scip_idx["metadata"]["text_document_encoding"] == 1
            assert len(scip_idx["documents"]) == 2
            rel_paths = [d["relative_path"] for d in scip_idx["documents"]]
            assert rel_paths == ["packages/auth/lib.mbt", "packages/clock/lib.mbt"], rel_paths

            auth_doc = scip_idx["documents"][0]
            assert auth_doc["language"] == "moonbit"
            assert auth_doc["symbols"][0]["symbol"] == "moonbit moon ledgerflow 0.1.0 auth/run()."
            assert auth_doc["symbols"][0]["kind"] == 17  # Function
            # 1 definition occurrence + 1 reference occurrence to clock/run().
            assert len(auth_doc["occurrences"]) == 2
            roles = sorted(o["symbol_roles"] for o in auth_doc["occurrences"])
            assert roles == [exp.SYMBOL_ROLE_DEFINITION, exp.SYMBOL_ROLE_READ_ACCESS]

            pb_bytes = exp.encode_scip_protobuf(scip_idx)
            assert len(pb_bytes) > 100
            # Decode top-level Index fields: field 1 = Metadata, field 2 = Document (x2)
            top_fields = decode_pb_fields(pb_bytes)
            assert top_fields[0][0] == 1 and top_fields[0][1] == 2  # Metadata first (streaming requirement in scip.proto!)
            doc_msgs = [payload for fnum, wtype, payload in top_fields if fnum == 2 and wtype == 2]
            assert len(doc_msgs) == 2
            meta_fields = dict((fnum, val) for fnum, _, val in decode_pb_fields(top_fields[0][2]))
            assert meta_fields[3] == b"file:///repo/ledgerflow"
            assert meta_fields[4] == 1  # UTF8

            doc0_fields = decode_pb_fields(doc_msgs[0])
            doc0_paths = [val for fnum, _, val in doc0_fields if fnum == 1]
            assert doc0_paths == [b"packages/auth/lib.mbt"]
            doc0_langs = [val for fnum, _, val in doc0_fields if fnum == 4]
            assert doc0_langs == [b"moonbit"]

    print("ALL EXPORTER TESTS PASSED (Neo4j Cypher projection + SCIP JSON & Proto3 wire-format binary)")


if __name__ == "__main__":
    run_tests()
