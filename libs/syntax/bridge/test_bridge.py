#!/usr/bin/env python3
"""Integration test suite for the pinned tree-sitter-moonbit C bridge."""

import json
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
BRIDGE = Path(os.environ.get("MBT_TS_BRIDGE", str(Path(__file__).resolve().parent / "mbt-ts-bridge")))
FIXTURES = Path(__file__).resolve().parents[1] / "fixtures"
VENDOR_PARSER = ROOT / "tools" / "vendor" / "parser"


def run_bridge(*args, stdin_text=None):
    res = subprocess.run(
        [str(BRIDGE), *args],
        input=stdin_text,
        text=True,
        capture_output=True,
        check=True,
    )
    return json.loads(res.stdout)


def test_sample_mbt():
    out = run_bridge("parse", str(FIXTURES / "sample.mbt"))
    assert out["schema"] == "moonbit-syntax-extract/1"
    assert out["grammar"] == "tree-sitter-moonbit"
    assert out["file_kind"] == "mbt"
    assert out["has_error"] is False, f"unexpected parse errors: {out['errors']}"

    decls = {(d["kind"], d["name"]): d for d in out["declarations"]}
    assert ("struct", "Token") in decls, list(decls.keys())
    assert decls[("struct", "Token")]["visibility"] == "pub(all)"
    assert set(decls[("struct", "Token")]["derives"]) == {"Show", "Eq"}
    assert decls[("struct", "Token")]["attributes"] == ["#derive(Show, Eq)"]

    assert ("enum", "AuthError") in decls
    assert decls[("enum", "AuthError")]["derives"] == ["Show"]

    assert ("trait", "Clock") in decls
    assert decls[("trait", "Clock")]["visibility"] == "pub(open)"

    assert ("const", "MAX_SKEW_MS") in decls
    assert ("val", "default_issuer") in decls

    assert ("fn", "native_hash_len") in decls
    ext_fn = decls[("fn", "native_hash_len")]
    assert ext_fn["is_extern"] is True
    assert ext_fn["extern_linkage"] == 'extern "c"'
    assert ext_fn["extern_source"] == '"c_native_hash_len"'
    assert any(
        e["kind"] == "extern_fn" and e["symbol"] == "c_native_hash_len"
        for e in out["foreign_exports"]
    )

    assert ("method", "Token::is_fresh") in decls
    m = decls[("method", "Token::is_fresh")]
    assert m["receiver"] == "Token"
    assert m["has_body"] is True
    assert m["anchors"]["body"] is not None
    assert m["anchors"]["name"] is not None

    assert ("fn", "verify") in decls
    assert decls[("fn", "verify")]["has_body"] is True
    assert "raise AuthError" in decls[("fn", "verify")]["signature_text"]

    assert any(d["kind"] == "impl" and d["trait_name"] == "Eq" and d["target_type"] == "Token" for d in out["declarations"])
    assert ("test", "token freshness") in decls
    print(f"PASS sample.mbt ({len(out['declarations'])} declarations, 0 errors)")


def test_sample_mbti():
    out = run_bridge("parse", str(FIXTURES / "sample.mbti"))
    assert out["file_kind"] == "mbti"
    assert out["has_error"] is False, f"unexpected parse errors: {out['errors']}"
    assert out["package_name"] == "hoskinson/ledgerflow/auth"
    import_pkgs = [imp["package"] for imp in out["imports"]]
    assert import_pkgs == ["moonbitlang/core/builtin", "hoskinson/ledgerflow/clock"]

    impl_decls = [d for d in out["declarations"] if d["kind"] == "impl_decl"]
    assert len(impl_decls) == 3, impl_decls
    assert any(d["kind"] == "error_type" and d["name"] == "AuthError" for d in out["declarations"])
    assert any(d["kind"] == "method" and d["name"] == "Token::is_fresh" and not d["has_body"] for d in out["declarations"])
    assert any(d["kind"] == "fn" and d["name"] == "verify" and not d["has_body"] for d in out["declarations"])
    print(f"PASS sample.mbti ({len(out['declarations'])} declarations, {len(impl_decls)} impl_decls)")


def test_sample_moon_pkg():
    out = run_bridge("parse", str(FIXTURES / "sample.moon.pkg"))
    assert out["file_kind"] == "moon_pkg"
    assert out["has_error"] is False, f"unexpected parse errors: {out['errors']}"
    assert len(out["imports"]) == 3
    by_pkg = {imp["package"]: imp for imp in out["imports"]}
    assert by_pkg["hoskinson/ledgerflow/clock"]["alias"] == "@clk"
    assert by_pkg["hoskinson/ledgerflow/clock"]["for_kind"] == "main"
    assert by_pkg["moonbitlang/core/quickcheck"]["for_kind"] == "test"

    exports = {(e["target"], e["symbol"]) for e in out["foreign_exports"]}
    assert ("js", "verify") in exports
    assert ("js", "is_fresh") in exports
    assert ("wasm-gc", "verify") in exports
    print(f"PASS sample.moon.pkg ({len(out['imports'])} imports, {len(exports)} foreign exports)")


def test_sample_mbtp():
    out = run_bridge("parse", str(FIXTURES / "sample.mbtp"))
    assert out["grammar"] == "tree-sitter-moonbit-mbtp"
    assert out["file_kind"] == "mbtp"
    assert out["has_error"] is False, f"unexpected parse errors: {out['errors']}"
    kinds = [(d["kind"], d["name"]) for d in out["declarations"]]
    assert ("predicate", "is_non_negative") in kinds
    assert ("logic_fn", "balance_sum") in kinds
    assert ("lemma", "balance_non_neg") in kinds
    print(f"PASS sample.mbtp ({len(out['declarations'])} predicate/logic/lemma decls)")


def test_stdin_and_error_reporting():
    good = run_bridge("parse-stdin", "--kind", "mbt", "--path", "inline.mbt", stdin_text="pub fn add(a : Int, b : Int) -> Int { a + b }\n")
    assert good["has_error"] is False
    assert good["declarations"][0]["name"] == "add"
    bad = run_bridge("parse-stdin", "--kind", "mbt", stdin_text="pub fn broken( -> ??? {\n")
    assert bad["has_error"] is True
    assert bad["error_count"] >= 1
    print("PASS stdin & syntax error detection")


def test_real_vendor_moonbit_files():
    targets = [
        (VENDOR_PARSER / "top.mbt", "mbt"),
        (VENDOR_PARSER / "pkg.generated.mbti", "mbti"),
        (VENDOR_PARSER / "moon.pkg", "moon_pkg"),
        (VENDOR_PARSER / "mbti_ast" / "pkg.generated.mbti", "mbti"),
        (VENDOR_PARSER / "mbti_parser" / "pkg.generated.mbti", "mbti"),
    ]
    checked = 0
    for path, expected_kind in targets:
        if not path.exists():
            continue
        out = run_bridge("parse", str(path))
        assert out["file_kind"] == expected_kind
        assert out["has_error"] is False, f"parse error in real vendor file {path}: {out['errors']}"
        checked += 1
        print(f"PASS real vendor {path.relative_to(ROOT)} ({len(out['declarations'])} decls, {len(out['imports'])} imports)")
    assert checked >= 3, f"expected >=3 real vendor MoonBit files, got {checked}"


def test_determinism():
    a = subprocess.check_output([str(BRIDGE), "parse", str(FIXTURES / "sample.mbt")], text=True)
    b = subprocess.check_output([str(BRIDGE), "parse", str(FIXTURES / "sample.mbt")], text=True)
    assert a == b
    print("PASS byte-identical determinism")


def test_p1_11_bounds_and_error_inputs():
    import tempfile

    # 1. Oversized stdin rejected cleanly with non-zero exit (no silent truncation)
    res_stdin = subprocess.run(
        [str(BRIDGE), "parse-stdin", "--kind", "mbt", "--max-bytes", "64"],
        input="pub fn f() -> Int { 1 }\n" + ("// " + "a" * 100 + "\n"),
        text=True,
        capture_output=True,
    )
    assert res_stdin.returncode == 4, f"expected exit 4 for oversized stdin, got {res_stdin.returncode}: {res_stdin.stderr}"
    assert "exceeds maximum supported size" in res_stdin.stderr
    assert res_stdin.stdout == ""

    # 2. Oversized regular file rejected before allocation
    with tempfile.TemporaryDirectory() as td:
        big_file = Path(td) / "over_cap.mbt"
        big_file.write_text("pub fn f() -> Int { 1 }\n" * 20)
        res_file = subprocess.run(
            [str(BRIDGE), "parse", str(big_file), "--max-bytes", "64"],
            text=True,
            capture_output=True,
        )
        assert res_file.returncode == 4, f"expected exit 4, got {res_file.returncode}: {res_file.stderr}"
        assert "exceeds maximum supported size" in res_file.stderr

        # 3. >4 GiB sparse file (> UINT32_MAX, Tree-sitter 32-bit limit) rejected BEFORE allocation (0 disk blocks!)
        sparse_file = Path(td) / "over_4gib.mbt"
        with open(sparse_file, "wb") as sf:
            os.ftruncate(sf.fileno(), (1 << 32) + 4096)
        res_sparse = subprocess.run(
            [str(BRIDGE), "parse", str(sparse_file)],
            text=True,
            capture_output=True,
        )
        assert res_sparse.returncode == 4, f"expected exit 4 for >4GiB file, got {res_sparse.returncode}: {res_sparse.stderr}"
        assert "exceeds maximum supported size" in res_sparse.stderr

        # 4. Directory passed to parse rejected cleanly
        res_dir = subprocess.run(
            [str(BRIDGE), "parse", td],
            text=True,
            capture_output=True,
        )
        assert res_dir.returncode != 0
        assert "is a directory" in res_dir.stderr

    # 5. Missing file rejected cleanly
    res_missing = subprocess.run(
        [str(BRIDGE), "parse", "/nonexistent/does_not_exist_12345.mbt"],
        text=True,
        capture_output=True,
    )
    assert res_missing.returncode != 0

    # 6. Invalid --max-bytes values (0, negative, >= UINT32_MAX) rejected cleanly
    for bad_cap in ["0", "-1", "4294967295", "99999999999", "notanumber"]:
        res_bad = subprocess.run(
            [str(BRIDGE), "parse-stdin", "--max-bytes", bad_cap],
            input="",
            text=True,
            capture_output=True,
        )
        assert res_bad.returncode == 2, f"expected exit 2 for --max-bytes {bad_cap}, got {res_bad.returncode}"

    print(f"PASS P1-11 bounds/32-bit-limit/error-input hardening ({BRIDGE.name})")


if __name__ == "__main__":
    test_sample_mbt()
    test_sample_mbti()
    test_sample_moon_pkg()
    test_sample_mbtp()
    test_stdin_and_error_reporting()
    test_real_vendor_moonbit_files()
    test_determinism()
    test_p1_11_bounds_and_error_inputs()
    print("ALL TREE-SITTER BRIDGE TESTS PASSED")
