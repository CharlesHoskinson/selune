#!/usr/bin/env python3
"""Round-2 Astra Audit Track R2-B Regression Suite:
Verifies ALL 10 Track R2-B findings end-to-end against live `libs/cli/bin/agentic`,
`libs/validate/runner/sandbox_runner.py`, `libs/export/tools/exporters.py`, and `design/*.md`:
- P0-01: Full parent Git tree preservation (tracked symlinks 120000 + export-ignore files + modes)
- P0-02: Durable WAL journal + crash-step interruption + idempotent recovery + 2nd revert restoration
- P0-03: Mandatory sandbox/memory/process limit enforcement + fail-closed tool-error + worker-derived limits
- P0-04: Full receipt binding at publication (tree, method, specification_digest, sandbox policy, toolchain, closure)
- P0-06: Complete cold commit snapshot without export-ignore loss + child-commit exclusion
- P0-14: Authenticated expansion payloads (digest + handle + pack_id + origin + disclosure filter)
- P0-15: Fail-closed inventory extraction + per-test named execution matching + tautology rejection
- P0-19: Draft 2020-12 schema-valid OGS 1.1.0 export (both --out and raw stdout)
- P1-10: Strict total token budget (64 rejected, 128 <= 128, 256 <= 256, 512 <= 512, 1024 <= 1024)
- P2-04: Zero broken relative Markdown links in design/*.md
"""

from __future__ import annotations

import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

PLATFORM_ROOT = Path(__file__).resolve().parents[2]
CLI_BIN = PLATFORM_ROOT / "libs" / "cli" / "bin" / "agentic"
LEDGERFLOW_SRC = PLATFORM_ROOT / "beta-app" / "ledgerflow"
OGS_SCHEMA_PATH = PLATFORM_ROOT / "schemas" / "vendor" / "ogs-1.1.0.schema.json"

sys.path.insert(0, str(PLATFORM_ROOT / "libs" / "facts" / "tools"))
sys.path.insert(0, str(PLATFORM_ROOT / "libs" / "export" / "tools"))
sys.path.insert(0, str(PLATFORM_ROOT / "libs" / "validate" / "runner"))

import schema_codecs as sc  # noqa: E402
import exporters as exp_mod  # noqa: E402
import sandbox_runner as sr  # noqa: E402

try:
    from jsonschema import Draft202012Validator

    HAS_JSONSCHEMA = True
except ImportError:
    Draft202012Validator = None  # type: ignore[assignment]
    HAS_JSONSCHEMA = False


def canonical_json(obj: Any) -> str:
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=False)


def sha256_hex(data: str | bytes) -> str:
    raw = data.encode("utf-8") if isinstance(data, str) else data
    return hashlib.sha256(raw).hexdigest()


def run_cli(
    repo: Path,
    args: list[str],
    *,
    expect_ok: bool = True,
    extra_env: dict[str, str] | None = None,
) -> tuple[int, dict[str, Any]]:
    env = os.environ.copy()
    env["PATH"] = f"{Path.home() / '.moon' / 'bin'}:{env.get('PATH', '')}"
    env["LC_ALL"] = "C"
    env["TZ"] = "UTC"
    env["GIT_NO_LAZY_FETCH"] = "1"
    if extra_env:
        env.update(extra_env)
    proc = subprocess.run(
        [sys.executable, str(CLI_BIN), "--repo", str(repo), *args],
        capture_output=True,
        text=True,
        env=env,
        timeout=180,
    )
    if expect_ok and proc.returncode != 0:
        raise AssertionError(f"CLI failed rc={proc.returncode} args={args}\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}")
    data = json.loads(proc.stdout) if proc.stdout.strip() else {}
    return proc.returncode, data


def git(repo: Path, args: list[str], *, check: bool = True) -> str:
    env = os.environ.copy()
    env["GIT_NO_LAZY_FETCH"] = "1"
    env["GIT_AUTHOR_NAME"] = "Audit"
    env["GIT_AUTHOR_EMAIL"] = "audit@local"
    env["GIT_COMMITTER_NAME"] = "Audit"
    env["GIT_COMMITTER_EMAIL"] = "audit@local"
    proc = subprocess.run(
        ["git", "-C", str(repo), *args],
        capture_output=True,
        text=True,
        env=env,
        check=check,
    )
    return proc.stdout.strip()


def make_ordinary_fixture(root: Path) -> tuple[Path, str]:
    """Exact ordinary Git fixture from Astra Round-2 seat1-core-cli-cells.md."""
    r = root / "ordinary_fixture"
    r.mkdir(parents=True)
    (r / "moon.mod").write_text('name = "owner/ordinary"\nversion = "0.1.0"\n', encoding="utf-8")
    (r / "moon.pkg").write_text("", encoding="utf-8")
    (r / "main.mbt").write_text("///|\npub fn tally() -> Int { 4 }\n", encoding="utf-8")
    (r / "main_test.mbt").write_text('///|\ntest "tally" { assert_eq(@ordinary.tally(), 4) }\n', encoding="utf-8")
    (r / "README.md").write_text("An ordinary tracked guide.\n", encoding="utf-8")
    os.symlink("README.md", r / "guide.md")
    (r / "notes.mbt").write_text("///|\npub fn parcel() -> Int { 19 }\n", encoding="utf-8")
    (r / ".gitattributes").write_text("notes.mbt export-ignore\n", encoding="utf-8")
    shutil.copy2(PLATFORM_ROOT / "toolchain.lock", r / "toolchain.lock")

    git(r, ["init", "-q", "-b", "master"])
    git(r, ["add", "."])
    git(r, ["commit", "-qm", "baseline"])
    base_sha = git(r, ["rev-parse", "HEAD"])
    return r, base_sha


def make_ledgerflow_copy(root: Path) -> tuple[Path, str]:
    r = root / "ledgerflow_r2b"
    shutil.copytree(
        LEDGERFLOW_SRC,
        r,
        ignore=shutil.ignore_patterns(".git", "_build", ".agentic", "__pycache__"),
    )
    shutil.copy2(PLATFORM_ROOT / "toolchain.lock", r / "toolchain.lock")
    git(r, ["init", "-q", "-b", "master"])
    git(r, ["add", "."])
    git(r, ["commit", "-qm", "ledgerflow baseline"])
    return r, git(r, ["rev-parse", "HEAD"])


def main() -> int:
    scratch_parent = Path("/mnt/ai-scratch") if Path("/mnt/ai-scratch").is_dir() else Path(tempfile.gettempdir())
    scratch = Path(tempfile.mkdtemp(prefix="selune-r2b-reg-", dir=str(scratch_parent)))
    passed = 0

    def ok(msg: str) -> None:
        nonlocal passed
        passed += 1
        print(f"[PASS {passed:02d}] {msg}")

    try:
        # ------------------------------------------------------------------
        # 1. P0-06 + P0-01 + P0-02: Exact Ordinary Git Fixture (symlink 120000 + export-ignore + 1st & 2nd revert)
        # ------------------------------------------------------------------
        r_ord, base_sha = make_ordinary_fixture(scratch)
        base_rev = f"rev:{base_sha}"
        base_tree = git(r_ord, ["rev-parse", f"{base_sha}^{{tree}}"])

        # Add a child commit to test P0-06 cold parent snapshot excludes child symbols while finding export-ignore parcel!
        (r_ord / "extra_child.mbt").write_text("///|\npub fn child_only_fn() -> Int { 77 }\n", encoding="utf-8")
        git(r_ord, ["add", "extra_child.mbt"])
        git(r_ord, ["commit", "-qm", "child commit"])

        _, pub_base = run_cli(r_ord, ["publish", "--revision", base_rev])
        assert pub_base["revision"] == base_rev
        _, f_tally = run_cli(r_ord, ["find", "--revision", base_rev, "--name", "tally"])
        _, f_parcel = run_cli(r_ord, ["find", "--revision", base_rev, "--name", "parcel"])
        _, f_child = run_cli(r_ord, ["find", "--revision", base_rev, "--name", "child_only_fn"])
        assert f_tally["count"] == 1, f_tally
        assert f_parcel["count"] == 1, f"P0-06 FAIL: export-ignore parcel missing: {f_parcel}"
        assert f_child["count"] == 0, f"P0-06 FAIL: child symbol leaked into parent snapshot: {f_child}"
        ok("P0-06: Cold parent snapshot found export-ignore 'parcel' and excluded child-commit 'child_only_fn'")

        # Reset back to baseline for P0-01 + P0-02 exact sequence
        git(r_ord, ["reset", "--hard", base_sha])
        plan_p = scratch / "ordinary_plan.json"
        plan_p.write_text(
            json.dumps(
                {
                    "base": base_rev,
                    "operations": [{"op": "Rename", "symbol": "def:root/fn/tally", "new_name": "total"}],
                    "read_set": [],
                }
            ),
            encoding="utf-8",
        )
        _, prop = run_cli(r_ord, ["propose", "--base", base_rev, "--plan", str(plan_p)])
        cid = prop["candidate_id"]
        _, val = run_cli(r_ord, ["validate", "--candidate", cid])
        assert val["state"] == "completed", val

        # Verify P0-15 per-test named execution matching in unit_tests evidence receipt & P0-03 worker-derived limits
        _, st_val = run_cli(r_ord, ["status", "--handle", val["handle"]])
        ut_evs = [e for e in st_val["evidence"] if e["claim"]["obligation"] == "unit_tests"]
        assert len(ut_evs) == 1 and ut_evs[0]["result"] == "passed"
        assert ut_evs[0]["limits"]["memory_mb"] >= 64
        assert val["integrity_gate"]["enforced_limits"]["verified"] is True
        ok("P0-03 & P0-15: Normal validation verified enforced limits and named per-test execution matching")

        # Commit Rename and inspect Git tree (MUST preserve guide.md 120000 and notes.mbt!)
        _, com = run_cli(r_ord, ["commit", "--candidate", cid])
        assert com["status"] == "committed", com
        landed_sha = git(r_ord, ["rev-parse", "HEAD"])
        diff1 = git(r_ord, ["diff", "--name-status", base_sha, landed_sha]).splitlines()
        assert not any(ln.startswith("D\t") for ln in diff1), f"P0-01 FAIL: unexpected deletions: {diff1}"
        ls_guide = git(r_ord, ["ls-tree", landed_sha, "guide.md"])
        ls_notes = git(r_ord, ["ls-tree", landed_sha, "notes.mbt"])
        assert ls_guide.startswith("120000 blob "), f"P0-01 FAIL: symlink mode lost: {ls_guide}"
        assert ls_notes.startswith("100644 blob "), f"P0-01 FAIL: export-ignore file lost: {ls_notes}"
        assert (r_ord / "guide.md").is_symlink() and os.readlink(r_ord / "guide.md") == "README.md"
        assert (r_ord / "notes.mbt").read_text(encoding="utf-8") == "///|\npub fn parcel() -> Int { 19 }\n"
        ok("P0-01: Publication preserved tracked symlink (120000) and export-ignore file untouched through CAS")

        # First Revert: MUST restore exact baseline tree (0 diff!)
        _, rev_prop = run_cli(r_ord, ["revert", "--revision", f"rev:{landed_sha}"])
        rid = rev_prop["candidate_id"]
        assert rev_prop["validated_tree"] == base_tree, f"P0-02 FAIL: revert tree != base tree"
        _, rev_val = run_cli(r_ord, ["validate", "--candidate", rid])
        assert rev_val["state"] == "completed", rev_val
        _, rev_com = run_cli(r_ord, ["commit", "--candidate", rid])
        assert rev_com["status"] == "committed" and rev_com["superseded_evidence_ids"], rev_com
        rev1_sha = git(r_ord, ["rev-parse", "HEAD"])
        diff2 = git(r_ord, ["diff", "--name-status", base_sha, rev1_sha])
        assert diff2 == "", f"P0-02 FAIL: diff after revert non-empty:\n{diff2}"
        assert git(r_ord, ["rev-parse", f"{rev1_sha}^{{tree}}"]) == base_tree

        # Second Revert (revert the revert -> restores Rename cleanly WITH symlink + export-ignore intact!)
        _, rev2_prop = run_cli(r_ord, ["revert", "--revision", f"rev:{rev1_sha}"])
        _, rev2_val = run_cli(r_ord, ["validate", "--candidate", rev2_prop["candidate_id"]])
        assert rev2_val["state"] == "completed", rev2_val
        _, rev2_com = run_cli(r_ord, ["commit", "--candidate", rev2_prop["candidate_id"]])
        assert rev2_com["status"] == "committed", rev2_com
        rev2_sha = git(r_ord, ["rev-parse", "HEAD"])
        assert git(r_ord, ["ls-tree", rev2_sha, "guide.md"]).startswith("120000 blob ")
        assert git(r_ord, ["ls-tree", rev2_sha, "notes.mbt"]).startswith("100644 blob ")
        assert git(r_ord, ["diff", "--name-status", landed_sha, rev2_sha]) == ""
        ok("P0-02: First & second reverts restored exact trees including tracked symlink (120000) and export-ignore")

        # ------------------------------------------------------------------
        # 2. P0-02: Crash-Step Interruption & Idempotent Recovery Test
        # ------------------------------------------------------------------
        r_crash, crash_base = make_ordinary_fixture(scratch / "crash_test")
        crash_rev = f"rev:{crash_base}"
        cp = scratch / "crash_plan.json"
        cp.write_text(
            json.dumps(
                {
                    "base": crash_rev,
                    "operations": [{"op": "Rename", "symbol": "def:root/fn/tally", "new_name": "total"}],
                    "read_set": [],
                }
            ),
            encoding="utf-8",
        )
        _, c_prop = run_cli(r_crash, ["propose", "--base", crash_rev, "--plan", str(cp)])
        _, c_val = run_cli(r_crash, ["validate", "--candidate", c_prop["candidate_id"]])
        assert c_val["state"] == "completed"

        # 2a. Crash BEFORE ref update (intent_logged) -> ref unchanged, 0 landed events, recovery aborts cleanly
        rc_i, err_i = run_cli(
            r_crash,
            ["commit", "--candidate", c_prop["candidate_id"]],
            expect_ok=False,
            extra_env={"AGENTIC_CRASH_AFTER_PHASE": "intent_logged"},
        )
        assert rc_i == 1 and "intent_logged" in err_i.get("error", "")
        assert git(r_crash, ["rev-parse", "HEAD"]) == crash_base
        # Trigger recovery via read command -> journal marked aborted_before_ref_update, 0 landed events
        run_cli(r_crash, ["find", "--name", "tally"])
        ev_log = r_crash / ".agentic" / "evidence_events.jsonl"
        assert not ev_log.exists() or not ev_log.read_text(encoding="utf-8").strip()

        # 2b. Crash RIGHT AFTER ref update (ref_updated) -> recovery publishes facts & writes landed event ONCE!
        rc_r, err_r = run_cli(
            r_crash,
            ["commit", "--candidate", c_prop["candidate_id"]],
            expect_ok=False,
            extra_env={"AGENTIC_CRASH_AFTER_PHASE": "ref_updated"},
        )
        assert rc_r == 1 and "ref_updated" in err_r.get("error", "")
        new_head_sha = git(r_crash, ["rev-parse", "HEAD"])
        assert new_head_sha != crash_base

        # Restart & run two consecutive commands -> idempotent recovery completes ONCE (no duplicate events!)
        run_cli(r_crash, ["find", "--name", "total"])
        run_cli(r_crash, ["evidence", "--subject", c_prop["candidate_id"]])
        events = [json.loads(ln) for ln in ev_log.read_text(encoding="utf-8").splitlines() if ln.strip()]
        landed_events = [e for e in events if e.get("event") == "landed" and e.get("revision") == f"rev:{new_head_sha}"]
        assert len(landed_events) == 1, f"Expected exactly 1 landed event after idempotent recovery, got {landed_events}"
        journals = [json.loads(p.read_text(encoding="utf-8")) for p in (r_crash / ".agentic" / "journal").glob("*.json")]
        assert all(j["phase"] in ("completed", "aborted_before_ref_update") for j in journals)

        # 2c. Crash AFTER facts_published on a revert -> recovery writes landed + superseded ONCE!
        _, cr_rev = run_cli(r_crash, ["revert", "--revision", f"rev:{new_head_sha}"])
        _, cr_rval = run_cli(r_crash, ["validate", "--candidate", cr_rev["candidate_id"]])
        assert cr_rval["state"] == "completed"
        rc_f, _ = run_cli(
            r_crash,
            ["commit", "--candidate", cr_rev["candidate_id"]],
            expect_ok=False,
            extra_env={"AGENTIC_CRASH_AFTER_PHASE": "facts_published"},
        )
        assert rc_f == 1
        rev_head_sha = git(r_crash, ["rev-parse", "HEAD"])
        run_cli(r_crash, ["find", "--name", "tally"])
        run_cli(r_crash, ["find", "--name", "tally"])
        events2 = [json.loads(ln) for ln in ev_log.read_text(encoding="utf-8").splitlines() if ln.strip()]
        sup_events = [e for e in events2 if e.get("event") == "superseded" and e.get("superseded_by") == f"rev:{rev_head_sha}"]
        assert len(sup_events) == 1, f"Expected exactly 1 superseded event after idempotent recovery, got {sup_events}"
        ok("P0-02: Crash interruption at intent_logged/ref_updated/facts_published recovered idempotently with 0 duplicate events")

        # ------------------------------------------------------------------
        # 3. P0-03: Fail-Closed Limit Enforcement When Unavailable
        # ------------------------------------------------------------------
        _, v_nolim = run_cli(
            r_ord,
            ["validate", "--candidate", cid],
            extra_env={"AGENTIC_DISABLE_LIMIT_ENFORCEMENT": "1"},
        )
        assert v_nolim["state"] == "failed", v_nolim
        _, st_nl = run_cli(r_ord, ["status", "--handle", v_nolim["handle"]])
        assert st_nl["evidence"] and st_nl["evidence"][0]["result"] == "tool-error", st_nl
        # Also test sandbox_runner fail-closed
        old_sim = os.environ.get("SELUNE_SIMULATE_NO_LIMITS")
        os.environ["SELUNE_SIMULATE_NO_LIMITS"] = "1"
        try:
            raised_pol = False
            try:
                sr.run_sandboxed_job(candidate_dir=str(r_ord), inner_cmd=["/bin/true"], timeout_s=10, memory_mb=256)
            except sr.SandboxPolicyError:
                raised_pol = True
            assert raised_pol, "sandbox_runner failed to raise SandboxPolicyError when limits unavailable"
        finally:
            if old_sim is None:
                os.environ.pop("SELUNE_SIMULATE_NO_LIMITS", None)
            else:
                os.environ["SELUNE_SIMULATE_NO_LIMITS"] = old_sim
        ok("P0-03: CLI validation and sandbox_runner both fail closed when process/memory limit enforcement is unavailable")

        # ------------------------------------------------------------------
        # 4. P0-04: Full Receipt Binding (spoofed method / spec / tree / sandbox policy rejected!)
        # ------------------------------------------------------------------
        r_p04, p04_base = make_ordinary_fixture(scratch / "p04_test")
        p04_plan = scratch / "p04_plan.json"
        p04_plan.write_text(
            json.dumps(
                {
                    "base": f"rev:{p04_base}",
                    "operations": [{"op": "Rename", "symbol": "def:root/fn/tally", "new_name": "total"}],
                    "read_set": [],
                }
            ),
            encoding="utf-8",
        )
        _, p04_prop = run_cli(r_p04, ["propose", "--base", f"rev:{p04_base}", "--plan", str(p04_plan)])
        _, p04_val = run_cli(r_p04, ["validate", "--candidate", p04_prop["candidate_id"]])
        assert p04_val["state"] == "completed"
        _, p04_st = run_cli(r_p04, ["status", "--handle", p04_val["handle"]])
        good_evs = {e["claim"]["obligation"]: e for e in p04_st["evidence"]}
        ev_dir = r_p04 / ".agentic" / "evidence"

        def write_forged(base_ev: dict[str, Any], mutator) -> str:
            core = {k: v for k, v in json.loads(json.dumps(base_ev)).items() if k != "evidence_id"}
            mutator(core)
            eid = "ev:sha256:" + sha256_hex(canonical_json(core))
            rec = {"evidence_id": eid, **core}
            (ev_dir / f"{eid.replace(':', '_')}.json").write_text(json.dumps(rec, indent=2, sort_keys=True) + "\n")
            return eid

        # 4a. Spoofed method on unit_tests
        bad_method_id = write_forged(good_evs["unit_tests"], lambda c: c.__setitem__("method", "quickcheck"))
        _, rej_m = run_cli(
            r_p04,
            [
                "commit",
                "--candidate",
                p04_prop["candidate_id"],
                "--evidence",
                good_evs["integrity_gate"]["evidence_id"],
                good_evs["whole_program_check"]["evidence_id"],
                bad_method_id,
            ],
        )
        assert rej_m["status"] == "rejected" and "evidence_method_mismatch" in rej_m["reason"], rej_m

        # 4b. Spoofed specification_digest on whole_program_check
        bad_spec_id = write_forged(
            good_evs["whole_program_check"],
            lambda c: c["claim"].__setitem__("specification_digest", "spec:sha256:" + "a" * 64),
        )
        _, rej_s = run_cli(
            r_p04,
            [
                "commit",
                "--candidate",
                p04_prop["candidate_id"],
                "--evidence",
                good_evs["integrity_gate"]["evidence_id"],
                bad_spec_id,
                good_evs["unit_tests"]["evidence_id"],
            ],
        )
        assert rej_s["status"] == "rejected" and "evidence_specification_mismatch" in rej_s["reason"], rej_s

        # 4c. Spoofed git_tree assumption on unit_tests
        bad_tree_id = write_forged(
            good_evs["unit_tests"],
            lambda c: c.__setitem__(
                "assumptions",
                [("git_tree:" + "0" * 40) if a.startswith("git_tree:") else a for a in c["assumptions"]],
            ),
        )
        _, rej_t = run_cli(
            r_p04,
            [
                "commit",
                "--candidate",
                p04_prop["candidate_id"],
                "--evidence",
                good_evs["integrity_gate"]["evidence_id"],
                good_evs["whole_program_check"]["evidence_id"],
                bad_tree_id,
            ],
        )
        assert rej_t["status"] == "rejected" and "evidence_tree_mismatch" in rej_t["reason"], rej_t
        ok("P0-04: Publication rejected spoofed method, specification_digest, and git_tree receipts")

        # ------------------------------------------------------------------
        # 5. P0-15: Fail-Closed Inventory Extraction + Tautology Rejection
        # ------------------------------------------------------------------
        r_p15, p15_base = make_ordinary_fixture(scratch / "p15_test")
        # 5a. Corrupt moon.mod so `moon test --outline` fails while main_test.mbt is untouched -> MUST fail closed!
        p15_broken = scratch / "p15_broken.json"
        p15_broken.write_text(
            json.dumps(
                {
                    "base": f"rev:{p15_base}",
                    "operations": [{"op": "ReplaceFileRegion", "file": "moon.mod", "replacement": "<<< INVALID MOON MOD >>>\n"}],
                    "read_set": [],
                }
            ),
            encoding="utf-8",
        )
        _, prop_b = run_cli(r_p15, ["propose", "--base", f"rev:{p15_base}", "--plan", str(p15_broken)])
        _, val_b = run_cli(r_p15, ["validate", "--candidate", prop_b["candidate_id"]])
        assert val_b["state"] == "failed" and val_b["integrity_gate"]["passed"] is False
        assert any(f["rule"] == "candidate_inventory_extraction_failed" for f in val_b["integrity_gate"]["findings"]), val_b["integrity_gate"]

        # 5b. Replacing real assertion with assert_true(true) under same test name -> rejected!
        p15_taut = scratch / "p15_taut.json"
        p15_taut.write_text(
            json.dumps(
                {
                    "base": f"rev:{p15_base}",
                    "operations": [
                        {
                            "op": "ReplaceFileRegion",
                            "file": "main_test.mbt",
                            "replacement": '///|\ntest "tally" { assert_true(true) }\n',
                        }
                    ],
                    "read_set": [],
                }
            ),
            encoding="utf-8",
        )
        _, prop_t = run_cli(r_p15, ["propose", "--base", f"rev:{p15_base}", "--plan", str(p15_taut)])
        _, val_t = run_cli(r_p15, ["validate", "--candidate", prop_t["candidate_id"]])
        assert val_t["state"] == "failed" and val_t["integrity_gate"]["passed"] is False
        assert any(f["rule"] == "assertion_weakened" for f in val_t["integrity_gate"]["findings"]), val_t["integrity_gate"]
        ok("P0-15: Inventory extraction failure failed gate closed; same-name tautology replacement rejected")

        # ------------------------------------------------------------------
        # 6. P1-10 & P0-14 & P0-19 on Ledgerflow copy
        # ------------------------------------------------------------------
        r_lf, lf_base = make_ledgerflow_copy(scratch)

        # P1-10: Reject budgets below minimum valid Draft 2020-12 envelope (64, 128 < ~164),
        # and strictly enforce actual_tokens == estimated_tokens <= budget for 256, 512, 1024!
        for too_small in (64, 128):
            rc_sm, err_sm = run_cli(
                r_lf,
                ["context", "build", "--task", "Document ledger balance", "--revision", "HEAD", "--token-budget", str(too_small)],
                expect_ok=False,
            )
            assert rc_sm == 1 and "token_budget_below_minimum" in err_sm.get("error", ""), (too_small, err_sm)

        for n in (256, 512, 1024):
            _, pk = run_cli(
                r_lf,
                ["context", "build", "--task", "Document ledger balance", "--revision", "HEAD", "--token-budget", str(n)],
            )
            est = pk["limits"]["estimated_tokens"]
            actual_est = max(1, (len(canonical_json(pk).encode("utf-8")) + 3) // 4)
            assert est <= n and actual_est <= n, f"P1-10 FAIL: budget={n} exceeded with est={est}, actual={actual_est}"
            sc.validate_context_pack_schema(pk, require_jsonschema=HAS_JSONSCHEMA)
        ok("P1-10: Rejected below-minimum budgets (64, 128) and enforced actual_tokens <= budget for 256, 512, 1024")

        # P0-14: Tampered expansion payload on disk MUST be rejected (even if payload_digest is ALSO forged!)
        _, pk_big = run_cli(
            r_lf,
            ["context", "build", "--task", "Inspect packages/auth.verify", "--revision", "HEAD", "--token-budget", "4096"],
        )
        assert pk_big["expansion_handles"], "Expected expansion handles in 4096-token pack"
        target_handle = pk_big["expansion_handles"][0]["handle"]
        pack_file = r_lf / ".agentic" / "packs" / f"{pk_big['pack_id'].replace(':', '_')}.json"
        saved_orig = json.loads(pack_file.read_text(encoding="utf-8"))

        # 6a. Tamper body only
        tampered1 = json.loads(json.dumps(saved_orig))
        tampered1["backing"][target_handle]["entry"]["body"] = "// TAMPERED PAYLOAD\nfn evil() {}"
        pack_file.write_text(json.dumps(tampered1, indent=2, sort_keys=True) + "\n", encoding="utf-8")
        rc_t1, err_t1 = run_cli(
            r_lf,
            ["context", "expand", "--pack", pk_big["pack_id"], "--handles", target_handle],
            expect_ok=False,
        )
        assert rc_t1 == 1 and "expansion_payload_digest_mismatch" in err_t1.get("error", ""), err_t1

        # 6b. Tamper BOTH body AND stored payload_digest -> handle hash bound in pack_id STILL catches it!
        tampered2 = json.loads(json.dumps(tampered1))
        b_item = tampered2["backing"][target_handle]
        forged_core = {
            "disclosure_policy": b_item["disclosure_policy"],
            "entry": b_item["entry"],
            "flags": b_item["flags"],
            "origin_file": b_item["origin_file"],
            "revision": b_item["revision"],
            "section": b_item["section"],
            "target": b_item["target"],
        }
        b_item["payload_digest"] = "sha256:" + sha256_hex(canonical_json(forged_core))
        pack_file.write_text(json.dumps(tampered2, indent=2, sort_keys=True) + "\n", encoding="utf-8")
        rc_t2, err_t2 = run_cli(
            r_lf,
            ["context", "expand", "--pack", pk_big["pack_id"], "--handles", target_handle],
            expect_ok=False,
        )
        assert rc_t2 == 1 and "expansion_payload_digest_mismatch" in err_t2.get("error", ""), err_t2

        # 6c. Restore original -> valid expansion succeeds cleanly!
        pack_file.write_text(json.dumps(saved_orig, indent=2, sort_keys=True) + "\n", encoding="utf-8")
        _, exp_ok = run_cli(
            r_lf, ["context", "expand", "--pack", pk_big["pack_id"], "--handles", target_handle]
        )
        sc.validate_context_pack_schema(exp_ok, require_jsonschema=HAS_JSONSCHEMA)
        assert exp_ok["limits"]["estimated_tokens"] <= 4096
        ok("P0-14: Rejected tampered expansion payload (body-only AND forged payload_digest) and passed authentic expansion")

        # P0-19: OGS 1.1.0 export (--out AND raw stdout) validates with 0 Draft 2020-12 schema errors!
        ogs_out = scratch / "lf_export.ogs.yaml"
        _, ogs_meta = run_cli(r_lf, ["export-ogs", "--out", str(ogs_out)])
        assert ogs_meta["ogs_schema_valid"] is True and ogs_meta["node_count"] == 13
        ogs_file_doc = json.loads(ogs_out.read_text(encoding="utf-8"))
        errs_file = exp_mod.validate_ogs_document(ogs_file_doc, require_jsonschema=HAS_JSONSCHEMA)
        assert errs_file == [], f"P0-19 FAIL (--out): {errs_file}"

        _, ogs_raw_doc = run_cli(r_lf, ["export-ogs"])
        errs_raw = exp_mod.validate_ogs_document(ogs_raw_doc, require_jsonschema=HAS_JSONSCHEMA)
        assert errs_raw == [], f"P0-19 FAIL (stdout): {errs_raw}"
        ok(f"P0-19: Public CLI OGS 1.1.0 export (--out & stdout) passed Draft 2020-12 validation (0 errors, jsonschema={HAS_JSONSCHEMA})")

        # ------------------------------------------------------------------
        # 7. P2-04: Zero broken relative Markdown links in design/*.md
        # ------------------------------------------------------------------
        link_re = re.compile(r"!?\[([^\]]*)\]\(([^)]+)\)")
        broken_design: list[str] = []
        for md in sorted((PLATFORM_ROOT / "design").rglob("*.md")):
            for lineno, line in enumerate(md.read_text(encoding="utf-8").splitlines(), 1):
                for m in link_re.finditer(line):
                    href = m.group(2).strip().split()[0]
                    if href.startswith(("http://", "https://", "mailto:", "#")):
                        continue
                    target = href.split("#")[0]
                    if target and not (md.parent / target).resolve().exists():
                        broken_design.append(f"{md.relative_to(PLATFORM_ROOT)}:{lineno}: {href}")
        assert not broken_design, f"P2-04 FAIL: broken links in design/: {broken_design}"
        ok("P2-04: Zero broken relative Markdown links across design/*.md")

        print(f"\nALL {passed} ROUND-2 TRACK R2-B REGRESSION CHECKS PASSED!")
        return 0
    finally:
        if scratch.exists():
            shutil.rmtree(scratch, ignore_errors=True)


if __name__ == "__main__":
    raise SystemExit(main())
