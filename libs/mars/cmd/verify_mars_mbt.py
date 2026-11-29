#!/usr/bin/env python3
"""
Portable End-to-End Cross-Validation & Regression Suite for Native MoonBit MARS 1.0 CLI (`mars1`).

Verifies:
  - Differential row-hash, field-map, and raw `module_sha256` parity against reference `mars1.py`
    across `token_escrow` (12/12 rows) and `selune_commit_queue` (10/10 rows).
  - Draft 2020-12 JSON Schema conformance (`mars-diagnostic.v1`, `mars-graph.v1`, `mars-gate-sidecar.v1`).
  - All Round-2 audit requirements M1–M11 in isolated `tempfile.TemporaryDirectory()` sandboxes.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
DEFAULT_BIN = ROOT / "libs/mars/_build/native/release/build/cmd/cmd.exe"
REF_CLI = ROOT / "mars-next/tools/mars1/mars1.py"
SCHEMAS_DIR = ROOT / "mars-next/schemas"
TOKEN_ESCROW = ROOT / "mars-next/examples/token_escrow/obligations.mars"
SELUNE_QUEUE = ROOT / "mars-next/examples/selune_commit_queue/obligations.mars"

HEAD = "mars 1.0\nmodule Test version 1.0.0\n"
OPEN = 'requirement R:\n status open\n intent "Draft"\nend\n'


def sha_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def load_validator(schema_name: str):
    import jsonschema

    schema = json.loads((SCHEMAS_DIR / schema_name).read_text(encoding="utf-8"))
    jsonschema.Draft202012Validator.check_schema(schema)
    return jsonschema.Draft202012Validator(schema)


def validate_json(validator, payload: dict, label: str) -> None:
    errs = sorted(validator.iter_errors(payload), key=lambda e: list(e.path))
    if errs:
        msg = "\n".join(f"  - {list(e.path)}: {e.message}" for e in errs[:10])
        raise AssertionError(f"Schema validation failed for {label}:\n{msg}")


def run_cmd(exe: list[str], *args: str, timeout: int = 180) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [*exe, *args],
        text=True,
        capture_output=True,
        timeout=timeout,
    )


def assert_graph_parity(native_bin: Path, mars_path: Path, graph_val, expected_rows: int, label: str) -> None:
    r_nat = run_cmd([str(native_bin)], "emit-graph", str(mars_path))
    assert r_nat.returncode == 0, f"{label} native emit-graph failed:\n{r_nat.stdout}\n{r_nat.stderr}"
    r_ref = run_cmd([sys.executable, str(REF_CLI)], "emit-graph", str(mars_path))
    assert r_ref.returncode == 0, f"{label} reference emit-graph failed:\n{r_ref.stdout}\n{r_ref.stderr}"

    nat = json.loads(r_nat.stdout)
    ref = json.loads(r_ref.stdout)
    validate_json(graph_val, nat, f"{label} native emit-graph")
    assert len(nat["rows"]) == expected_rows, f"{label}: expected {expected_rows} rows, got {len(nat['rows'])}"
    assert len(ref["rows"]) == expected_rows

    nat_by_id = {r["id"]: r for r in nat["rows"]}
    ref_by_id = {r["id"]: r for r in ref["rows"]}
    assert set(nat_by_id) == set(ref_by_id), f"{label} row ID mismatch"
    for rid, r_ref_row in ref_by_id.items():
        r_nat_row = nat_by_id[rid]
        for key in ("local_id", "kind", "title", "the_form", "hash", "module_sha256", "priority", "scope", "status", "fields"):
            assert r_nat_row[key] == r_ref_row[key], (
                f"{label} row {rid} field {key!r} mismatch:\n  native={r_nat_row[key]!r}\n  ref   ={r_ref_row[key]!r}"
            )
    print(f"[PASS] {label}: {expected_rows}/{expected_rows} canonical row hashes, fields, statuses & module_sha256 IDENTICAL to reference")


def test_examples(native_bin: Path, diag_val, graph_val) -> None:
    # 1. Differential parity on TokenEscrow (12/12) & SeluneQueue (10/10)
    assert_graph_parity(native_bin, TOKEN_ESCROW, graph_val, 12, "token_escrow")
    assert_graph_parity(native_bin, SELUNE_QUEUE, graph_val, 10, "selune_commit_queue")

    # 2. TokenEscrow check --fresh (JSON schema)
    r_chk = run_cmd([str(native_bin)], "check", str(TOKEN_ESCROW), "--fresh", "--format", "json")
    assert r_chk.returncode == 0, f"token_escrow check --fresh failed:\n{r_chk.stdout}\n{r_chk.stderr}"
    diag_obj = json.loads(r_chk.stdout)
    validate_json(diag_val, diag_obj, "token_escrow check --fresh")
    assert diag_obj["ok"] is True

    # 3. M1 & M11: Structural (unaudited) status MUST NOT grant model or impl proof credit!
    r_st_un = run_cmd([str(native_bin)], "status", str(TOKEN_ESCROW), "--json")
    assert r_st_un.returncode == 0, f"token_escrow unaudited status failed:\n{r_st_un.stdout}"
    st_un = json.loads(r_st_un.stdout)
    assert st_un["check_ok"] is True
    assert st_un["release_ready"] is False
    assert st_un["counts"]["MUST"]["model"]["proved"] == 0, st_un
    assert st_un["counts"]["MUST"]["model"]["owed"] == 4, st_un
    assert st_un["counts"]["MUST"]["implementation"]["proved"] == 0, st_un
    assert st_un["counts"]["MUST"]["implementation"]["owed"] == 4, st_un
    assert len(st_un["blockers"]) == 8, st_un

    # 4. M1: Full audited status (`--audit`) executes live Lean + Veil audit and promotes ONLY proved rows!
    r_st_au = run_cmd([str(native_bin)], "status", str(TOKEN_ESCROW), "--json", "--audit", timeout=300)
    assert r_st_au.returncode == 0, f"token_escrow audited status failed:\n{r_st_au.stdout}\n{r_st_au.stderr}"
    st_au = json.loads(r_st_au.stdout)
    assert st_au["check_ok"] is True
    assert st_au["release_ready"] is False
    assert st_au["counts"]["MUST"]["model"]["proved"] == 4, st_au
    assert st_au["counts"]["MUST"]["implementation"]["proved"] == 1, st_au
    assert st_au["counts"]["MUST"]["implementation"]["owed"] == 3, st_au
    assert st_au["blockers"] == ["JournalMonotone", "JournalReplay", "JournalReorder"], st_au

    # 5. M1: Standalone `audit` subcommand
    r_aud = run_cmd([str(native_bin)], "audit", str(TOKEN_ESCROW), timeout=300)
    assert r_aud.returncode == 0, f"token_escrow audit failed:\n{r_aud.stdout}\n{r_aud.stderr}"
    assert "CHECKED Debit" in r_aud.stdout and "CHECKED Conservation" in r_aud.stdout, r_aud.stdout

    # 6. M5: Live `--exercise` on TokenEscrow returns wit_settled + 12 mutant matrix entries
    r_ex = run_cmd([str(native_bin)], "check", str(TOKEN_ESCROW), "--exercise", "--format", "json", timeout=240)
    assert r_ex.returncode == 0, f"token_escrow --exercise failed:\n{r_ex.stdout}\n{r_ex.stderr}"
    ex_obj = json.loads(r_ex.stdout)
    assert ex_obj["ok"] is True
    assert ex_obj["exercise"]["Protocol"]["witness"] == "wit_settled", ex_obj
    assert len(ex_obj["exercise"]["Protocol"]["matrix"]) == 12, ex_obj

    # 7. Coverage & emit-lean
    r_cov = run_cmd([str(native_bin)], "coverage", str(TOKEN_ESCROW), "--json")
    assert r_cov.returncode == 0, f"token_escrow coverage failed:\n{r_cov.stdout}"
    cov_obj = json.loads(r_cov.stdout)
    assert cov_obj["ok"] is True and cov_obj["total_sources"] == 10 and cov_obj["covered_sources"] == 10, cov_obj

    r_lean = run_cmd([str(native_bin)], "emit-lean", str(TOKEN_ESCROW))
    assert r_lean.returncode == 0
    assert "OWED" in r_lean.stdout and "→ True" not in r_lean.stdout
    print("[PASS] token_escrow: unaudited vs --audit status, audit, --exercise (12 matrix cells + wit_settled), coverage, emit-lean")


def test_m1_to_m10_regressions(native_bin: Path, diag_val, graph_val, gate_val) -> None:
    with tempfile.TemporaryDirectory(prefix="mars-mbt-verify-") as tmpdir:
        tmp = Path(tmpdir)

        # M1: Missing theorem vs real theorem + contradictory signature + unsupported switch
        cp = tmp / "CountProofs.lean"
        cp.write_text("theorem count_moves (n : Nat) : Nat.succ n ≠ n := Nat.succ_ne_self n\n", encoding="utf-8")
        cp_sha = sha_bytes(cp.read_bytes())
        count_tpl = (
            "mars 1.0\nmodule Count version 1.0.0\n"
            f'lean-import CountProofs from "CountProofs.lean" sha256 "{cp_sha}"\n'
            "trust Arithmetic:\n  flag extern `Nat.add`\n  flag extern `Nat.pred`\nend\n"
            "requirement CountMoves:\n  status stubbed\n  trust Arithmetic\n  priority MUST\n"
            "  scope implementation\n  subject n : `Nat`\n"
            "  THE `nextCount` SHALL PROVE `Nat.succ n ≠ n`\n"
            '  trivial "Fixture checks declaration binding."\n'
            "  proof lean `{DECL}`\nend\n"
        )
        miss_f = tmp / "missing.mars"
        miss_f.write_text(count_tpl.format(DECL="missing_count_proof"), encoding="utf-8")
        r_m1_chk = run_cmd([str(native_bin)], "check", str(miss_f), "--fresh", "--format", "json")
        assert r_m1_chk.returncode != 0, "M1: missing_count_proof passed check --fresh!"
        validate_json(diag_val, json.loads(r_m1_chk.stdout), "M1 missing theorem")
        r_m1_aud = run_cmd([str(native_bin)], "audit", str(miss_f), "--format", "json")
        assert r_m1_aud.returncode != 0, "M1: missing_count_proof passed audit!"
        r_m1_st_au = run_cmd([str(native_bin)], "status", str(miss_f), "--json", "--audit")
        assert r_m1_st_au.returncode != 0, "M1: missing_count_proof passed status --audit!"
        r_m1_st_un = run_cmd([str(native_bin)], "status", str(miss_f), "--json")
        assert r_m1_st_un.returncode == 0
        assert json.loads(r_m1_st_un.stdout)["release_ready"] is False

        ok_f = tmp / "count_moves.mars"
        ok_f.write_text(count_tpl.format(DECL="count_moves"), encoding="utf-8")
        r_ok_aud = run_cmd([str(native_bin)], "status", str(ok_f), "--json", "--audit")
        assert r_ok_aud.returncode == 0, f"M1 real theorem failed:\n{r_ok_aud.stdout}\n{r_ok_aud.stderr}"
        ok_st = json.loads(r_ok_aud.stdout)
        assert ok_st["release_ready"] is True and ok_st["closure"]["unconditional"] == ["CountMoves"]

        sig_bad = tmp / "sig_mismatch.mars"
        sig_bad.write_text(
            HEAD + "requirement R:\n status signature\n subject n : `Nat`\n subject m : `Nat`\n"
            " THE `r` SHALL PROVE `n < m`\n conclusion `m < n`\nend\n",
            encoding="utf-8",
        )
        r_sig = run_cmd([str(native_bin)], "check", str(sig_bad), "--fresh", "--format", "json")
        assert r_sig.returncode != 0, "M1: contradictory signature n < m vs m < n passed!"

        r_bad_flag = run_cmd([str(native_bin)], "check", str(ok_f), "--unsupported-switch")
        assert r_bad_flag.returncode == 2, f"M1: expected exit 2 on unsupported switch, got {r_bad_flag.returncode}"
        print("[PASS] M1: audit-gated proof credit, missing theorem rejection, real theorem promotion, signature mismatch rejection, unsupported switch rejection")

        # M2: Recursive pinned imports
        child = tmp / "child.mars"
        child.write_text(HEAD.replace("Test", "Nested") + OPEN, encoding="utf-8")
        imp_line = f'import lane from "child.mars" sha256 "{sha_bytes(child.read_bytes())}"\n'
        only_imp = tmp / "onlyimport.mars"
        only_imp.write_text(HEAD + imp_line, encoding="utf-8")
        r_imp_st = run_cmd([str(native_bin)], "status", str(only_imp), "--json")
        assert r_imp_st.returncode == 0
        imp_st = json.loads(r_imp_st.stdout)
        assert imp_st["release_ready"] is False and imp_st["blockers"] == ["lane.R"], imp_st

        top_imp = tmp / "imported.mars"
        top_imp.write_text(HEAD + imp_line + OPEN.replace("requirement R:", "requirement Top:"), encoding="utf-8")
        r_imp_gr = run_cmd([str(native_bin)], "emit-graph", str(top_imp))
        assert r_imp_gr.returncode == 0
        imp_gr = json.loads(r_imp_gr.stdout)
        validate_json(graph_val, imp_gr, "M2 imported emit-graph")
        assert [r["id"] for r in imp_gr["rows"]] == ["Top", "lane.R"], imp_gr["rows"]
        assert imp_gr["imports"][0]["module"] == "Nested", imp_gr["imports"]
        print("[PASS] M2: recursive pinned imports resolve rows, real module names, and release blockers")

        # M3: Canonical row hash & raw module_sha256 byte parity on x-acme.flag
        ext_f = tmp / "extension.mars"
        ext_f.write_text(HEAD + OPEN.replace("end", ' x-acme.flag "value"\nend'), encoding="utf-8")
        r_ext = run_cmd([str(native_bin)], "emit-graph", str(ext_f))
        assert r_ext.returncode == 0
        ext_row = json.loads(r_ext.stdout)["rows"][0]
        assert ext_row["hash"].startswith("f7652d29"), ext_row["hash"]
        assert ext_row["module_sha256"].startswith("91fd2566"), ext_row["module_sha256"]
        assert ext_row["module_sha256"] == sha_bytes(ext_f.read_bytes())
        print("[PASS] M3: x-acme.flag canonical row hash (f7652d29...) & raw module_sha256 (91fd2566...)")

        # M4: Gate sidecar consumption, CURRENT/STALE freshness, and malformed rejection
        gate_case = tmp / "gatecase.mars"
        gate_case.write_text(HEAD + OPEN, encoding="utf-8")
        gc_row = json.loads(run_cmd([str(native_bin)], "emit-graph", str(gate_case)).stdout)["rows"][0]
        gates_dir = tmp / "review"
        gates_dir.mkdir()
        for expected_fresh, rhash in [("CURRENT", gc_row["hash"]), ("STALE", "0" * 64)]:
            sidecar = {
                "schema_version": 1,
                "module": "Test",
                "row": "R",
                "row_hash": rhash,
                "module_sha256": sha_bytes(gate_case.read_bytes()),
                "seat": "review",
                "family": "external",
                "verdict": "PASS",
            }
            validate_json(gate_val, sidecar, f"M4 sidecar {expected_fresh}")
            (gates_dir / "one.json").write_text(json.dumps(sidecar), encoding="utf-8")
            r_gst = run_cmd([str(native_bin)], "status", str(gate_case), "--json", "--gates", str(gates_dir))
            assert r_gst.returncode == 0
            gst = json.loads(r_gst.stdout)
            assert len(gst["gates"]) == 1 and gst["gates"][0]["freshness"] == expected_fresh, gst["gates"]
        (gates_dir / "one.json").write_text('{"bad": true}', encoding="utf-8")
        r_gbad = run_cmd([str(native_bin)], "status", str(gate_case), "--json", "--gates", str(gates_dir))
        assert r_gbad.returncode != 0, "M4: malformed gate sidecar was accepted!"
        print("[PASS] M4: sidecar gates verified CURRENT, STALE, and malformed rejected")

        # M5: Quint IR stale recompilation rejection
        esc_copy = tmp / "esc_ir"
        shutil.copytree(ROOT / "mars-next/examples/token_escrow", esc_copy)
        ir_f = esc_copy / "escrow.ir.json"
        m_f = esc_copy / "obligations.mars"
        old_ir_sha = sha_bytes(ir_f.read_bytes())
        ir_f.write_bytes(ir_f.read_bytes() + b"\n")
        new_ir_sha = sha_bytes(ir_f.read_bytes())
        m_f.write_text(m_f.read_text(encoding="utf-8").replace(old_ir_sha, new_ir_sha), encoding="utf-8")
        r_ir = run_cmd([str(native_bin)], "check", str(m_f), "--fresh", "--format", "json")
        assert r_ir.returncode != 0, "M5: modified Quint IR accepted!"
        assert "stale Quint IR: current compilation differs from its pin" in r_ir.stdout, r_ir.stdout
        print("[PASS] M5: modified Quint IR rejected via live recompilation hash check")

        # M6 & M11: Receipt TREE binding (positive + wrong TREE + valid kind test missing receipt)
        oid_a = "a" * 40
        oid_b = "b" * 40
        rec_file = tmp / "receipt"
        rec_file.write_text(f"TREE {oid_a}\n", encoding="utf-8")
        rec_sha = sha_bytes(rec_file.read_bytes())
        ev_ok = tmp / "ev_ok.mars"
        ev_ok.write_text(
            HEAD + f'evidence E:\n kind test\n label measured\n receipt "receipt" sha256 "{rec_sha}" tree "{oid_a}"\nend\n',
            encoding="utf-8",
        )
        assert run_cmd([str(native_bin)], "check", str(ev_ok), "--fresh").returncode == 0
        ev_bad_tree = tmp / "ev_bad_tree.mars"
        ev_bad_tree.write_text(
            HEAD + f'evidence E:\n kind test\n label measured\n receipt "receipt" sha256 "{rec_sha}" tree "{oid_b}"\nend\n',
            encoding="utf-8",
        )
        r_bt = run_cmd([str(native_bin)], "check", str(ev_bad_tree), "--fresh", "--format", "json")
        assert r_bt.returncode != 0, "M6: mismatched receipt TREE accepted!"
        ev_no_rec = tmp / "ev_no_rec.mars"
        ev_no_rec.write_text(HEAD + "evidence E:\n kind test\n label measured\nend\n", encoding="utf-8")
        r_nr = run_cmd([str(native_bin)], "check", str(ev_no_rec), "--format", "json")
        assert r_nr.returncode != 0
        nr_diag = json.loads(r_nr.stdout)
        validate_json(diag_val, nr_diag, "M11 missing receipt")
        assert any(d["code"] == "MARS-E050" for d in nr_diag["diagnostics"]), nr_diag
        print("[PASS] M6 & M11: receipt TREE match accepted, TREE mismatch & missing receipt (kind test) rejected with MARS-E050")

        # M7: Markdown absent label rejection & uncovered Markdown coverage exit 1
        (tmp / "spec.md").write_text("A-01 A-02 A-03A A-03B\n", encoding="utf-8")
        md_absent = tmp / "md_absent.mars"
        md_absent.write_text(HEAD + 'source markdown "spec.md" ids A-01..A-04\n' + OPEN, encoding="utf-8")
        assert run_cmd([str(native_bin)], "check", str(md_absent), "--fresh").returncode != 0, "M7: absent Markdown label accepted!"
        md_uncov = tmp / "md_uncov.mars"
        md_uncov.write_text(HEAD + 'source markdown "spec.md" ids A-01..A-02, A-03{A,B}\n' + OPEN, encoding="utf-8")
        r_mcov = run_cmd([str(native_bin)], "coverage", str(md_uncov), "--json")
        assert r_mcov.returncode != 0, "M7: uncovered Markdown coverage exited 0!"
        mcov = json.loads(r_mcov.stdout)
        assert mcov["total_sources"] == 4 and mcov["covered_sources"] == 0 and len(mcov["uncovered_sources"]) == 4, mcov
        print("[PASS] M7: absent Markdown label rejected and uncovered Markdown sources counted + exit 1")

        # M8: DrWatt manifest stale-digest check (sentence & row pin intact, manifest digest zeros)
        esc_reqs = json.loads((ROOT / "mars-next/examples/token_escrow/requirements.json").read_text(encoding="utf-8"))
        rec0 = dict(esc_reqs["requirements"][0])
        m8_dir = tmp / "m8"
        m8_dir.mkdir()
        m8_mars = m8_dir / "module.mars"
        m8_req = m8_dir / "requirements.json"
        m8_mars.write_text(
            HEAD + 'source drwatt "requirements.json"\n'
            + OPEN.replace("end", f' covers "{rec0["uid"]}" digest "{rec0["statement_digest"]}"\nend'),
            encoding="utf-8",
        )
        m8_req.write_text(json.dumps({"version": 1, "requirements": [rec0]}), encoding="utf-8")
        assert run_cmd([str(native_bin)], "coverage", str(m8_mars), "--json").returncode == 0
        rec_stale_manifest = dict(rec0, statement_digest="sha256-ears-utf8-v1:" + "0" * 64)
        m8_req.write_text(json.dumps({"version": 1, "requirements": [rec_stale_manifest]}), encoding="utf-8")
        r_m8 = run_cmd([str(native_bin)], "coverage", str(m8_mars), "--json")
        assert r_m8.returncode != 0, "M8: stale manifest_digest accepted!"
        assert len(json.loads(r_m8.stdout)["stale_sources"]) == 1
        print("[PASS] M8: DrWatt manifest stale-digest caught independently of sentence text")

        # M9 & M10: Valid multi-op delta serialization (re-parseable by BOTH CLIs!) + live ruling pin verification
        base_m = tmp / "base.mars"
        base_m.write_text(
            HEAD + "".join(OPEN.replace("requirement R:", f"requirement {i}:") for i in ("A", "B", "C")),
            encoding="utf-8",
        )
        delta_4 = tmp / "four.delta"
        delta_4.write_text(
            "mars 1.0\ndelta Test:\nADDED\n"
            + OPEN.replace("R:", "Z:")
            + "MODIFIED\n"
            + OPEN.replace("R:", "A:").replace("Draft", "Changed")
            + 'REMOVED\nB reason "old"\nRENAMED\nC to D\nend\n',
            encoding="utf-8",
        )
        r_4 = run_cmd([str(native_bin)], "apply", str(base_m), str(delta_4))
        assert r_4.returncode == 0, f"M9 multi-op apply failed:\n{r_4.stdout}\n{r_4.stderr}"
        applied_f = tmp / "applied.mars"
        applied_f.write_text(r_4.stdout, encoding="utf-8")
        assert run_cmd([str(native_bin)], "check", str(applied_f)).returncode == 0, "M9 native failed to re-parse output!"
        assert run_cmd([sys.executable, str(REF_CLI)], "check", str(applied_f)).returncode == 0, "M9 reference failed to re-parse native output!"

        rule_f = tmp / "ruling.txt"
        rule_f.write_text("Original decision\n", encoding="utf-8")
        rh = sha_bytes(rule_f.read_bytes())
        the_row = 'requirement R:\n status open\n THE `r` SHALL PROVE "The catalog records a count."\nend\n'
        auth_base = tmp / "auth-base.mars"
        auth_base.write_text(HEAD + f'ruling Decision from "ruling.txt" sha256 "{rh}"\n' + the_row, encoding="utf-8")
        auth_delta = tmp / "ruling.delta"
        auth_delta.write_text(
            "mars 1.0\ndelta Test:\nMODIFIED\n"
            + the_row.replace("a count", "two counts")
            + f'authorized-by Decision sha256 "{rh}"\nend\n',
            encoding="utf-8",
        )
        r_rf = run_cmd([str(native_bin)], "apply", str(auth_base), str(auth_delta))
        assert r_rf.returncode == 0, f"M9/M10 fresh ruling apply failed:\n{r_rf.stdout}"
        assert 'ruling Decision from "ruling.txt"' in r_rf.stdout and "form:" not in r_rf.stdout
        auth_out = tmp / "auth-out.mars"
        auth_out.write_text(r_rf.stdout, encoding="utf-8")
        assert run_cmd([sys.executable, str(REF_CLI)], "check", str(auth_out)).returncode == 0, "M9 reference failed to re-parse ruling/THE output!"

        rule_f.write_text("Updated decision\n", encoding="utf-8")
        r_rs = run_cmd([str(native_bin)], "apply", str(auth_base), str(auth_delta))
        assert r_rs.returncode != 0, "M10: stale ruling file bytes accepted by apply!"
        print("[PASS] M9 & M10: valid delta serialization re-parses in native & reference CLIs; stale ruling file rejected")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--bin", type=Path, default=DEFAULT_BIN, help="Path to compiled native mars1 executable")
    args = ap.parse_args()
    native_bin = args.bin.resolve()
    assert native_bin.is_file(), f"missing compiled native mars1 binary: {native_bin}"

    diag_val = load_validator("mars-diagnostic.v1.schema.json")
    graph_val = load_validator("mars-graph.v1.schema.json")
    gate_val = load_validator("mars-gate-sidecar.v1.schema.json")

    test_examples(native_bin, diag_val, graph_val)
    test_m1_to_m10_regressions(native_bin, diag_val, graph_val, gate_val)
    print("\nALL NATIVE MOONBIT MARS 1.0 CROSS-VALIDATION & M1-M11 REGRESSION CHECKS PASSED!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
