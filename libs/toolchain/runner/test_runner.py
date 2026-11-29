#!/usr/bin/env python3
"""End-to-end live integration tests for libs/toolchain host runner & M0 gate.

Exercises real `moon check`, `moon test`, `moon info`, `moon prove` (both
absent-solver fallback via isolated PATH and live SMT solver proved/failed
paths when a solver is installed), all 9 `moon ide` subcommands (`peek-def`,
`find-references`, `rename`, `hover`, `outline`, `analyze`, `doc`,
`workspace-symbols`, `codelens`), and the M0 3-run byte-identical
reproducibility gate against `libs/toolchain`.
"""

from __future__ import annotations

import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

RUNNER = Path(__file__).resolve().parent / "moon_runner.py"
TOOLCHAIN_LIB = Path(__file__).resolve().parent.parent
LOCK_PATH = TOOLCHAIN_LIB.parent.parent / "toolchain.lock"
MOON_BIN_DIR = Path.home() / ".moon" / "bin"


def expected_lock_digest(lock_path: Path = LOCK_PATH) -> str:
    raw = lock_path.read_bytes().replace(b"\r\n", b"\n")
    return f"tc:sha256:{hashlib.sha256(raw).hexdigest()}"


def invoke(
    *args: str,
    cwd: Path = TOOLCHAIN_LIB,
    expect_ok: bool = True,
    env: dict[str, str] | None = None,
) -> dict:
    proc = subprocess.run(
        [sys.executable, str(RUNNER), "--cwd", str(cwd), "--lock", str(LOCK_PATH), *args],
        capture_output=True,
        text=True,
        env=env,
        timeout=120,
    )
    if expect_ok and proc.returncode != 0:
        raise AssertionError(
            f"Runner failed ({proc.returncode}) for {args}:\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
        )
    return json.loads(proc.stdout)


def make_solverless_env(empty_bin_dir: Path) -> dict[str, str]:
    """Build an environment with moon on PATH and zero SMT solvers reachable."""
    # Provide only essential POSIX utilities if needed without exposing z3/cvc5/alt-ergo.
    env = {
        "HOME": os.environ.get("HOME", str(Path.home())),
        "PATH": f"{MOON_BIN_DIR}:{empty_bin_dir}",
        "LC_ALL": "C",
        "TZ": "UTC",
        "NO_COLOR": "1",
    }
    if "TMPDIR" in os.environ:
        env["TMPDIR"] = os.environ["TMPDIR"]
    return env


def make_solver_env() -> tuple[dict[str, str], str | None]:
    """Return environment with ~/.local/bin on PATH and detected SMT solver path (if any)."""
    env = os.environ.copy()
    local_bin = str(Path.home() / ".local" / "bin")
    cur_path = env.get("PATH", "")
    parts = [p for p in cur_path.split(":") if p]
    if local_bin not in parts:
        env["PATH"] = f"{local_bin}:{cur_path}" if cur_path else local_bin
    detected = None
    for solver in ("z3", "cvc5", "alt-ergo"):
        found = shutil.which(solver, path=env["PATH"])
        if found:
            detected = found
            break
    return env, detected


def main() -> None:
    expected_tc = expected_lock_digest()

    # 1. check
    chk = invoke("check", "--deny-warn")
    assert chk["toolchain_digest"] == expected_tc
    assert chk["exit_code"] == 0
    assert chk["parsed"]["error_count"] == 0
    assert chk["parsed"]["warning_count"] == 0

    # 2. test
    tst = invoke("test")
    assert tst["exit_code"] == 0
    assert tst["parsed"]["failed"] == 0
    assert tst["parsed"]["passed"] >= 6

    # 3. info
    inf = invoke("info")
    assert inf["exit_code"] == 0
    assert "pkg.generated.mbti" in inf["mbti_files"]

    # 4. moon ide peek-def
    peek = invoke("ide", "peek-def", "canonical_toolchain_digest", "--no-check")
    assert isinstance(peek["parsed"], list) and len(peek["parsed"]) == 1
    assert peek["parsed"][0]["path"].endswith("lock.mbt")

    # 5. moon ide find-references
    refs = invoke("ide", "find-references", "canonical_toolchain_digest", "--no-check")
    assert isinstance(refs["parsed"], list) and len(refs["parsed"]) >= 1
    assert any(r["is_test"] for r in refs["parsed"])

    # 6. moon ide rename (dry-run, no --apply)
    ren = invoke("ide", "rename", "canonical_toolchain_digest", "compute_tc_digest", "--no-check")
    assert isinstance(ren["parsed"], list) and len(ren["parsed"]) >= 2
    assert any(p["path"].endswith("lock.mbt") for p in ren["parsed"])

    # 7. moon ide hover
    line = peek["parsed"][0]["range"].split("-")[0]
    hov = invoke("ide", "hover", "--loc", f"./lock.mbt:{line}", "--no-check")
    assert "contents" in hov["parsed"] and len(hov["parsed"]["contents"]) >= 1

    # 8. moon ide outline
    out = invoke("ide", "outline", "./lock.mbt", "--no-check")
    assert any("canonical_toolchain_digest" in i["signature"] for i in out["parsed"])

    # 9. moon ide analyze
    ana = invoke("ide", "analyze", "--no-check")
    assert any("canonical_toolchain_digest" in i["signature"] for i in ana["parsed"])

    # 10. moon ide doc
    doc = invoke("ide", "doc", "canonical_toolchain_digest", "--no-check")
    assert doc["parsed"]["pkg"] == "hoskinson/agentic_toolchain"
    assert len(doc["parsed"]["signatures"]) >= 1

    # 11. moon ide workspace-symbols
    ws = invoke("ide", "workspace-symbols", "ToolchainLock", "--no-check")
    assert any("ToolchainLock" in s["name"] for s in ws["parsed"])

    # 12. moon ide codelens
    cl = invoke("ide", "codelens", "./lock.mbt", "--no-check")
    assert isinstance(cl["parsed"], list) and len(cl["parsed"]) >= 1

    # 13a. moon prove with mocked solver-less PATH -> honest tool-error / missing_solver
    checks_verified = 12
    with tempfile.TemporaryDirectory(prefix="mbt-prove-test-") as tmp:
        tmp_path = Path(tmp)
        pdir = tmp_path / "valid_prove"
        pdir.mkdir()
        empty_bin = tmp_path / "empty_bin"
        empty_bin.mkdir()
        (pdir / "moon.mod").write_text('name = "hoskinson/prove_probe"\nversion = "0.1.0"\n')
        (pdir / "moon.pkg").write_text("proof_enabled = true\n")
        (pdir / "lib.mbt").write_text(
            "///|\npub fn inc(x : Int) -> Int where {\n"
            "  proof_require: x < 100,\n"
            "  proof_ensure: r => r == x + 1,\n"
            "} {\n  x + 1\n}\n"
        )
        prv_missing = invoke(
            "prove",
            cwd=pdir,
            expect_ok=False,
            env=make_solverless_env(empty_bin),
        )
        assert prv_missing["exit_code"] != 0, f"Expected non-zero without solvers: {prv_missing}"
        assert prv_missing["parsed"]["status"] == "tool-error", prv_missing
        assert prv_missing["parsed"]["detail"] == "missing_solver", prv_missing
        checks_verified += 1

        # 13b. moon prove with installed SMT solver -> live proved + failing-contract checks
        solver_env, detected_solver = make_solver_env()
        live_solver_tested = False
        if detected_solver is not None:
            prv_ok = invoke("prove", cwd=pdir, expect_ok=True, env=solver_env)
            assert prv_ok["exit_code"] == 0, prv_ok
            assert prv_ok["parsed"]["status"] == "proved", prv_ok
            assert prv_ok["parsed"]["detail"] == "ok", prv_ok
            checks_verified += 1

            # Verify a false postcondition is rejected (never falsely upgraded to proved).
            bad_dir = tmp_path / "invalid_prove"
            bad_dir.mkdir()
            (bad_dir / "moon.mod").write_text('name = "hoskinson/prove_bad"\nversion = "0.1.0"\n')
            (bad_dir / "moon.pkg").write_text("proof_enabled = true\n")
            (bad_dir / "lib.mbt").write_text(
                "///|\npub fn bad_inc(x : Int) -> Int where {\n"
                "  proof_require: x < 100,\n"
                "  proof_ensure: r => r == x + 2,\n"
                "} {\n  x + 1\n}\n"
            )
            prv_bad = invoke("prove", cwd=bad_dir, expect_ok=False, env=solver_env)
            assert prv_bad["exit_code"] != 0, prv_bad
            assert prv_bad["parsed"]["status"] in ("failed", "tool-error"), prv_bad
            assert prv_bad["parsed"]["status"] != "proved", prv_bad
            checks_verified += 1
            live_solver_tested = True

    # 14. M0 3-run reproducibility gate on libs/toolchain (portable private temp scratch)
    with tempfile.TemporaryDirectory(prefix="mbt-m0-repro-") as m0_tmp:
        m0 = invoke("m0-repro", "--runs", "3", "--scratch-root", m0_tmp)
        assert m0["passed"] is True, f"M0 gate failed: {json.dumps(m0, indent=2)}"
        assert m0["identical_check_bytes"] is True
        assert m0["identical_mbti_bytes"] is True
        assert len(m0["snapshots"]) == 3
        checks_verified += 1

    print(
        json.dumps(
            {
                "live_tests": "PASS",
                "checks_verified": checks_verified,
                "live_solver_tested": live_solver_tested,
                "detected_solver": detected_solver,
                "toolchain_digest": expected_tc,
                "m0_mbti_sha256": m0["snapshots"][0]["mbti_files"]["pkg.generated.mbti"]["sha256"],
                "m0_check_sha256": m0["snapshots"][0]["check_stdout_stderr_sha256"],
            },
            indent=2,
            sort_keys=True,
        )
    )


if __name__ == "__main__":
    main()
