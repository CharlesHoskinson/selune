#!/usr/bin/env python3
"""
Complete Acceptance Gate & Round-1 Audit Regression Verification Suite for Agent Worktree Cells.

Verifies:
- Appendix Verified Walk-Through (PDF pp.16-17)
- Real Btrfs CoW `_build/` Seeding (on `~` btrfs with `filefrag` shared extents)
- ALL 9 Build-Order Acceptance Gates (PDF p.15)
- 4 Round-1 Audit Hardening Regression Gates:
  * Gate 10 (P0-09): Private object store per cell, RO hub.git/objects, supervisor strict import
  * Gate 11 (P0-03 & P0-10): Mandatory sandboxed validation, exclusive SQLite slot lease, exact tree-ID CAS
  * Gate 12 (P0-12): Positive cgroup observation (I/O error & missing dir with live procs block seal/reclaim)
  * Gate 13 (P1-02): Collector lease-version fencing during renewal & competing collector + durable journal

All temporary labs live under `/mnt/ai-scratch/mbt-work/worktree-cells/gate-labs/`
(and `~/.cache/worktree-cells-cow-lab/` briefly for btrfs reflink) and are deleted on completion.
"""

from __future__ import annotations

import concurrent.futures
import json
import os
import random
import shutil
import signal
import subprocess
import sys
import time
from pathlib import Path
from typing import Any

RUNNER_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, RUNNER_DIR)
import cells_ctl as cc  # noqa: E402


SCRATCH_BASE = "/mnt/ai-scratch/mbt-work/worktree-cells/gate-labs"
BTRFS_COW_LAB = os.path.expanduser("~/.cache/worktree-cells-cow-lab")
MOON_HOME = os.path.expanduser("~/.moon")
SAND_OK_VALIDATOR = ["true"]


def _clean_dir(path: str) -> None:
    assert path and len(path) > 10 and (
        path.startswith("/mnt/ai-scratch/mbt-work/worktree-cells")
        or path.startswith(os.path.expanduser("~/.cache/worktree-cells"))
    ), f"Refusing unsafe path clean: {path}"
    if os.path.exists(path):
        shutil.rmtree(path)


def _seed_hub(mgr: cc.WorktreeCellsManager, files: dict[str, str]) -> str:
    seed_dir = os.path.join(mgr.root_dir, "_seed")
    os.makedirs(seed_dir, exist_ok=True)
    cc._run(["git", "init", "-q", "-b", "main", seed_dir])
    for rel, content in files.items():
        full = os.path.join(seed_dir, rel)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        Path(full).write_text(content, encoding="utf-8")
    env = {
        "GIT_AUTHOR_NAME": "seed", "GIT_AUTHOR_EMAIL": "seed@local",
        "GIT_COMMITTER_NAME": "seed", "GIT_COMMITTER_EMAIL": "seed@local",
        "CELL_ROLE": "queue",
    }
    cc._run(["git", "-C", seed_dir, "add", "."], env=env)
    cc._run(["git", "-C", seed_dir, "-c", "core.hooksPath=/dev/null", "commit", "-qm", "init"], env=env)
    cc._run(["git", "-C", seed_dir, "remote", "add", "origin", mgr.hub_path])
    cc._run(["git", "-C", seed_dir, "push", "-q", "origin", "main"], env=env)
    shutil.rmtree(seed_dir)
    return mgr.head_oid("refs/heads/main")


def _cell_commit(mgr: cc.WorktreeCellsManager, rec: dict[str, Any], rel: str, text: str, msg: str) -> str:
    Path(os.path.join(rec["path"], rel)).write_text(text, encoding="utf-8")
    env = {
        **mgr.cell_object_env(rec["path"]),
        "GIT_AUTHOR_NAME": "agent", "GIT_AUTHOR_EMAIL": "a@local",
        "GIT_COMMITTER_NAME": "agent", "GIT_COMMITTER_EMAIL": "a@local",
    }
    cc._run(["git", "-C", rec["path"], "add", rel], env=env)
    cc._run(["git", "-C", rec["path"], "-c", "core.hooksPath=/dev/null", "commit", "-qm", msg], env=env)
    return cc._run(["git", "-C", rec["path"], "rev-parse", "HEAD"], env=env).stdout.strip()


# =============================================================================
# Appendix Verified Walk-Through (PDF pp.16-17)
# =============================================================================

def verify_appendix_walkthrough() -> dict[str, Any]:
    lab = os.path.join(SCRATCH_BASE, "appendix")
    _clean_dir(lab)
    mgr = cc.WorktreeCellsManager(lab)
    mgr.init_hub()
    base = _seed_hub(mgr, {"lib.mbt": "fn a() {}\n\n\n\n\nfn b() {}\n"})

    c1 = mgr.create_cell(task="a1", base=base)
    c2 = mgr.create_cell(task="a2", base=base)
    c3 = mgr.create_cell(task="a3", base=base)

    _cell_commit(mgr, c1, "lib.mbt", "fn a() { 1 }\n\n\n\n\nfn b() {}\n", "c1")
    _cell_commit(mgr, c2, "lib.mbt", "fn a() {}\n\n\n\n\nfn b() { 2 }\n", "c2")
    c3_oid = _cell_commit(mgr, c3, "lib.mbt", "fn a() { 3 }\n\n\n\n\nfn b() {}\n", "c3")

    for rec in (c1, c2, c3):
        mgr.publish_candidate_external(rec["cell"])

    rm_try = cc._run(["git", "-C", mgr.hub_path, "worktree", "remove", "--force", c1["path"]], check=False)
    assert rm_try.returncode != 0 and ("unlock" in rm_try.stderr or "-f -f" in rm_try.stderr)

    mgr.reclaim_cell(c1["cell"], reason="appendix_reclaim_before_land")
    assert not os.path.exists(c1["path"])

    r1 = mgr.land_candidate(c1["cell"], validator_cmd=SAND_OK_VALIDATOR)
    r2 = mgr.land_candidate(c2["cell"], validator_cmd=SAND_OK_VALIDATOR)
    r3 = mgr.land_candidate(c3["cell"], validator_cmd=SAND_OK_VALIDATOR)
    assert r1["status"] == "landed" and r1["receipt"]["sandboxed"] is True
    assert r2["status"] == "landed" and r2["receipt"]["sandboxed"] is True
    assert r3["status"] == "conflict"

    stale_try = cc._run(
        ["git", "-C", mgr.hub_path, "update-ref", "refs/heads/main", base, base],
        env={"CELL_ROLE": "queue"}, check=False,
    )
    assert stale_try.returncode != 0

    cs = mgr.create_cell(task="salvage-demo", base=mgr.head_oid())
    with open(os.path.join(cs["path"], "lib.mbt"), "a", encoding="utf-8") as f:
        f.write("// scratch\n")
    Path(os.path.join(cs["path"], "untracked.txt")).write_text("note\n", encoding="utf-8")
    cs_ab = mgr.db.transition(role="supervisor", cell_id=cs["cell"], expected_version=cs["version"], target_state="abandoned", reason="killed")
    s_res = mgr.reclaim_cell(cs_ab["cell"], reason="appendix_salvage")
    assert s_res["salvage_ref"] == f"refs/salvage/{cs['cell']}"
    assert cc._run(["git", "-C", mgr.hub_path, "show", f"refs/salvage/{cs['cell']}:untracked.txt"]).stdout.strip() == "note"

    cc._run(["git", "-C", mgr.hub_path, "update-ref", "-d", f"refs/candidates/{c3['cell']}"], env={"CELL_ROLE": "collector"})
    mgr.run_hub_gc(prune_now=True)
    alive_check = cc._run(["git", "-C", mgr.hub_path, "cat-file", "-t", c3_oid], check=False)
    assert alive_check.returncode == 0 and alive_check.stdout.strip() == "commit"

    mgr.reclaim_cell(c3["cell"], reason="appendix_reclaim_c3")
    mgr.run_hub_gc(prune_now=True)
    gone_check = cc._run(["git", "-C", mgr.hub_path, "cat-file", "-t", c3_oid], check=False)
    assert gone_check.returncode != 0

    _clean_dir(lab)
    return {"status": "PASS", "all_appendix_rows_verified": True}


# =============================================================================
# Btrfs Copy-on-Write `_build/` Seeding Proof (on ~ btrfs)
# =============================================================================

def verify_btrfs_cow_seeding() -> dict[str, Any]:
    _clean_dir(BTRFS_COW_LAB)
    mgr = cc.WorktreeCellsManager(BTRFS_COW_LAB)
    mgr.init_hub()
    base = _seed_hub(mgr, {
        "moon.mod": 'name = "test/cow_demo"\nversion = "0.1.0"\npreferred_target = "wasm"\n',
        "moon.pkg": "",
        "lib.mbt": "pub fn add(a : Int, b : Int) -> Int { a + b }\n",
    })
    golden = mgr.create_cell(task="golden", base=base)
    env = {"PATH": f"{MOON_HOME}/bin:{os.environ.get('PATH', '')}"}
    t0 = time.monotonic()
    cc._run(["moon", "check"], cwd=golden["path"], env=env)
    cold_ms = int((time.monotonic() - t0) * 1000)

    golden_build = os.path.join(golden["path"], "_build")
    seeded = mgr.create_cell(task="warm-cell", base=base, golden_build_dir=golden_build)
    seeded_build = os.path.join(seeded["path"], "_build")

    sample_file = None
    for root, _dirs, files in os.walk(golden_build):
        for fn in files:
            full = os.path.join(root, fn)
            if os.path.getsize(full) >= 4096:
                sample_file = os.path.relpath(full, golden_build)
                break
        if sample_file:
            break
    shared_extents = False
    if sample_file and shutil.which("filefrag"):
        ff = cc._run(
            ["filefrag", "-v", os.path.join(golden_build, sample_file), os.path.join(seeded_build, sample_file)],
            check=False,
        )
        shared_extents = ("shared" in ff.stdout)
    assert shared_extents, "Expected btrfs shared physical extents"

    t1 = time.monotonic()
    cc._run(["moon", "check"], cwd=seeded["path"], env=env)
    warm_ms = int((time.monotonic() - t1) * 1000)

    _clean_dir(BTRFS_COW_LAB)
    return {
        "status": "PASS",
        "btrfs_shared_extents_verified": shared_extents,
        "cold_check_ms": cold_ms,
        "warm_seeded_check_ms": warm_ms,
    }


# =============================================================================
# Gate 1: 1,000 Concurrent Detached Locked Cells
# =============================================================================

def verify_gate_1(count: int = 1000) -> dict[str, Any]:
    lab = os.path.join(SCRATCH_BASE, "gate1")
    _clean_dir(lab)
    mgr = cc.WorktreeCellsManager(lab)
    mgr.init_hub(max_cells=count + 100)
    base = _seed_hub(mgr, {"lib.mbt": "pub fn v() -> Int { 42 }\n"})

    t0 = time.monotonic()
    created_ids: list[str] = []
    errors: list[str] = []

    with concurrent.futures.ThreadPoolExecutor(max_workers=16) as pool:
        futs = [pool.submit(lambda i: mgr.create_cell(task=f"t-{i}", base=base)["cell"], i) for i in range(count)]
        for f in concurrent.futures.as_completed(futs):
            try:
                created_ids.append(f.result())
            except Exception as exc:
                errors.append(str(exc))

    elapsed_s = round(time.monotonic() - t0, 3)
    assert not errors, f"Gate 1 errors: {errors[:5]}"
    assert len(set(created_ids)) == count
    heads = cc._run(["git", "-C", mgr.hub_path, "for-each-ref", "--format=%(refname)", "refs/heads/"]).stdout.splitlines()
    assert heads == ["refs/heads/main"]
    wt_entries = [w for w in mgr._parse_porcelain_worktrees() if not w.get("bare")]
    assert len(wt_entries) == count
    assert sum(1 for w in wt_entries if w.get("locked") and w.get("lock_reason", "").startswith("cell=")) == count

    _clean_dir(lab)
    return {"status": "PASS", "cells_created": count, "failures": 0, "elapsed_s": elapsed_s, "cells_per_sec": round(count / max(elapsed_s, 0.001), 1)}


# =============================================================================
# Gate 2: Sandbox with RO Hub (incl. RO objects/ & refs/), Hidden Siblings, Cgroup & Hook
# =============================================================================

def verify_gate_2() -> dict[str, Any]:
    lab = os.path.join(SCRATCH_BASE, "gate2")
    _clean_dir(lab)
    mgr = cc.WorktreeCellsManager(lab)
    mgr.init_hub()
    base = _seed_hub(mgr, {"lib.mbt": "pub fn x() -> Int { 1 }\n"})

    c1 = mgr.create_cell(task="iso-1", base=base)
    c2 = mgr.create_cell(task="iso-2", base=base)

    probe_script = f"""
set +e
echo '// agent edit' >> lib.mbt
git commit -qam 'sandbox-commit'
COMMIT_RC=$?
touch "{mgr.hub_path}/objects/poison" 2>/tmp/err_obj
OBJ_WRITE_RC=$?
git update-ref refs/heads/main HEAD 2>/tmp/err_main
MAIN_RC=$?
git branch scratch 2>/tmp/err_branch
BRANCH_RC=$?
ls "{c2['path']}" 2>/tmp/err_c2
LS_C2_RC=$?
WT_LIST=$(ls "{mgr.hub_path}/worktrees" | tr '\\n' ',')
git gc --prune=now 2>/tmp/err_gc
GC_RC=$?
python3 -c '
import socket
try:
    socket.create_connection(("1.1.1.1", 80), timeout=1)
    print("NET=OPEN")
except OSError:
    print("NET=BLOCKED")
'
PID_COUNT=$(ls -d /proc/[0-9]* 2>/dev/null | wc -l)
echo "COMMIT_RC=$COMMIT_RC"
echo "OBJ_WRITE_RC=$OBJ_WRITE_RC"
echo "MAIN_RC=$MAIN_RC"
echo "BRANCH_RC=$BRANCH_RC"
echo "LS_C2_RC=$LS_C2_RC"
echo "WT_LIST=$WT_LIST"
echo "GC_RC=$GC_RC"
echo "PID_COUNT=$PID_COUNT"
exit 0
"""
    res = mgr.run_supervised_cell(c1["cell"], ["bash", "-c", probe_script], auto_submit=False)
    kv = dict(ln.split("=", 1) for ln in res["stdout"].splitlines() if "=" in ln)
    assert kv.get("COMMIT_RC") == "0", kv
    assert kv.get("OBJ_WRITE_RC") != "0", f"hub.git/objects MUST be read-only! {kv}"
    assert kv.get("MAIN_RC") != "0", kv
    assert kv.get("BRANCH_RC") != "0", kv
    assert kv.get("LS_C2_RC") != "0", kv
    assert kv.get("WT_LIST") == f"{c1['cell']},", kv
    assert kv.get("GC_RC") != "0", kv
    assert kv.get("NET") == "BLOCKED", kv
    assert int(kv.get("PID_COUNT", "999")) <= 15, kv

    # Verify commit stayed in private .cell_objects (NOT in hub before import!)
    c1_head = cc._run(["git", "-C", c1["path"], "rev-parse", "HEAD"], env=mgr.cell_object_env(c1["path"])).stdout.strip()
    assert c1_head != base
    in_hub_before = cc._run(["git", "-C", mgr.hub_path, "cat-file", "-e", c1_head], check=False)
    assert in_hub_before.returncode != 0, "Agent commit leaked into hub.git before supervisor import!"

    # Now import via supervisor & verify reference-transaction hook
    mgr._import_cell_objects_to_hub(c1["path"], c1_head, base)
    assert cc._run(["git", "-C", mgr.hub_path, "update-ref", "refs/heads/main", c1_head, base], env={"CELL_ROLE": "agent"}, check=False).returncode != 0
    assert cc._run(["git", "-C", mgr.hub_path, "update-ref", "refs/heads/main", c1_head, base], env={"CELL_ROLE": "supervisor"}, check=False).returncode != 0
    assert cc._run(["git", "-C", mgr.hub_path, "update-ref", "refs/heads/main", c1_head, base], env={"CELL_ROLE": "queue"}, check=False).returncode == 0

    _clean_dir(lab)
    return {
        "status": "PASS",
        "sandbox_commit_private_obj_ok": True,
        "hub_objects_readonly_enforced": True,
        "commit_absent_from_hub_before_supervisor_import": True,
        "hook_vetoed_agent_and_supervisor_allowed_queue": True,
    }


# =============================================================================
# Gate 3: Registry, Leases, Supervisor SIGKILL -> Clean Expiry & Fail-Closed
# =============================================================================

def verify_gate_3() -> dict[str, Any]:
    lab = os.path.join(SCRATCH_BASE, "gate3")
    _clean_dir(lab)
    mgr = cc.WorktreeCellsManager(lab)
    mgr.init_hub(default_lease_ms=1500)
    base = _seed_hub(mgr, {"lib.mbt": "pub fn f() -> Int { 1 }\n"})
    c1 = mgr.create_cell(task="sup-kill-test", base=base, lease_ms=1500)

    sup_code = f"""
import sys
sys.path.insert(0, {RUNNER_DIR!r})
import cells_ctl as cc
mgr = cc.WorktreeCellsManager({lab!r})
mgr.run_supervised_cell({c1['cell']!r}, ["sleep", "60"], renew_interval_s=0.3, lease_ms=1500)
"""
    sup_proc = subprocess.Popen([sys.executable, "-c", sup_code], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    deadline = time.monotonic() + 10.0
    while time.monotonic() < deadline:
        rec = mgr.db.get_cell(c1["cell"])
        if rec and rec["state"] == "running" and len(cc.cgroup_pids(c1["cell"], unit_namespace=mgr.unit_namespace)) > 0:
            break
        time.sleep(0.05)
    assert mgr.db.get_cell(c1["cell"])["state"] == "running"

    os.kill(sup_proc.pid, signal.SIGKILL)
    sup_proc.wait(timeout=5)

    mgr.db.set_meta("healthy", "0")
    fail_closed = False
    try:
        mgr.reconcile()
    except cc.RegistryUnreachable:
        fail_closed = True
    assert fail_closed
    mgr.db.set_meta("healthy", "1")

    time.sleep(1.8)
    rec_pre = mgr.db.get_cell(c1["cell"])
    late_refused = False
    try:
        mgr.db.renew_lease(role="supervisor", cell_id=c1["cell"], expected_version=rec_pre["version"])
    except cc.LeaseExpired:
        late_refused = True
    assert late_refused

    mgr.reclaim_cell(c1["cell"], reason="gate3_expired")
    assert mgr.observe_cell_cgroup(c1["cell"]).is_confirmed_dead
    assert not os.path.exists(c1["path"])
    assert mgr.db.get_cell(c1["cell"])["state"] == "reclaimed"

    _clean_dir(lab)
    return {"status": "PASS", "supervisor_sigkilled": True, "fail_closed": fail_closed, "late_renewal_refused": late_refused}


# =============================================================================
# Gate 4: 8-Step Reclaim Sequence & Idempotency
# =============================================================================

def verify_gate_4() -> dict[str, Any]:
    lab = os.path.join(SCRATCH_BASE, "gate4")
    _clean_dir(lab)
    mgr = cc.WorktreeCellsManager(lab)
    mgr.init_hub(default_lease_ms=1000)
    base = _seed_hub(mgr, {"lib.mbt": "pub fn f() -> Int { 1 }\n"})

    c1 = mgr.create_cell(task="daemon-reclaim", base=base, lease_ms=1000)
    argv = mgr.build_sandbox_argv(c1["cell"], c1["path"], ["bash", "-c", "(setsid sleep 120 </dev/null >/dev/null 2>&1 &); sleep 120"])
    mgr.db.transition(role="supervisor", cell_id=c1["cell"], expected_version=c1["version"], target_state="running")
    p = subprocess.Popen(argv, stdout=subprocess.PIPE, stderr=subprocess.PIPE)

    deadline = time.monotonic() + 8.0
    while time.monotonic() < deadline and len(cc.cgroup_pids(c1["cell"], unit_namespace=mgr.unit_namespace)) < 2:
        time.sleep(0.05)
    pids_before = len(cc.cgroup_pids(c1["cell"], unit_namespace=mgr.unit_namespace))
    assert pids_before >= 2

    mgr.db.advance_clock_ms(5000)
    dry = mgr.reclaim_cell(c1["cell"], dry_run=True, reason="gate4_dry")
    assert dry["dry_run"] is True and os.path.exists(c1["path"])

    mgr.reclaim_cell(c1["cell"], reason="gate4_real")
    p.wait(timeout=5)
    assert mgr.observe_cell_cgroup(c1["cell"]).is_confirmed_dead
    assert not os.path.exists(c1["path"])
    assert not os.path.exists(os.path.join(mgr.hub_path, "worktrees", c1["cell"]))
    assert mgr.db.get_cell(c1["cell"])["state"] == "reclaimed"

    # Idempotent 2x repeat
    assert mgr.reclaim_cell(c1["cell"], reason="repeat2")["state"] == "reclaimed"
    assert mgr.reclaim_cell(c1["cell"], reason="repeat3")["state"] == "reclaimed"

    _clean_dir(lab)
    return {"status": "PASS", "pids_before": pids_before, "pids_after": 0, "idempotent_3x": True}


# =============================================================================
# Gate 5: Inject ALL 7 Reconciliation Fault Rows + Hand-Made Worktree Untouched
# =============================================================================

def verify_gate_5() -> dict[str, Any]:
    lab = os.path.join(SCRATCH_BASE, "gate5")
    _clean_dir(lab)
    mgr = cc.WorktreeCellsManager(lab)
    mgr.init_hub(default_lease_ms=1000, candidate_orphan_grace_ms=1000)
    base = _seed_hub(mgr, {"lib.mbt": "pub fn f() -> Int { 1 }\n"})

    c_row1 = mgr.create_cell(task="row1", base=base, lease_ms=500)
    manual_wt = os.path.join(lab, "human-manual-wt")
    cc._run(["git", "-c", "core.hooksPath=/dev/null", "-C", mgr.hub_path, "worktree", "add", "-q", "--detach", manual_wt, base])
    sentinel_file = os.path.join(manual_wt, "precious-human-work.txt")
    Path(sentinel_file).write_text("DO NOT TOUCH\n", encoding="utf-8")

    stray_dir = os.path.join(mgr.cells_root, "c-stray-no-meta")
    os.makedirs(stray_dir, exist_ok=True)
    Path(os.path.join(stray_dir, "junk.txt")).write_text("orphan\n", encoding="utf-8")

    c_row4 = mgr.create_cell(task="row4", base=base, lease_ms=500)
    shutil.rmtree(c_row4["path"])

    orphan_cg_id = "c-orphan-cg"
    orphan_proc = subprocess.Popen(
        ["systemd-run", "--user", "--scope", f"--unit={mgr.cgroup_unit_for(orphan_cg_id)}", "-p", "MemoryMax=128M", "--", "sleep", "60"],
        stdout=subprocess.PIPE, stderr=subprocess.PIPE,
    )
    t_wait = time.monotonic() + 5.0
    while time.monotonic() < t_wait and len(cc.cgroup_pids(orphan_cg_id, unit_namespace=mgr.unit_namespace)) == 0:
        time.sleep(0.05)

    orphan_cand_ref = "refs/candidates/c-orphan-cand"
    cc._run(["git", "-C", mgr.hub_path, "update-ref", orphan_cand_ref, base, ""], env={"CELL_ROLE": "supervisor"})

    c_row7 = mgr.create_cell(task="row7", base=base, lease_ms=600_000)
    mgr.db.transition(role="supervisor", cell_id=c_row7["cell"], expected_version=c_row7["version"], target_state="running", lease_ms=600_000)

    mgr.db.advance_clock_ms(5000)
    pass1 = mgr.reconcile(dry_run=False)
    orphan_proc.wait(timeout=5)
    kinds_seen = {f["kind"] for f in pass1["findings"]}
    expected_kinds = {
        "orphan_worktree_marked", "unmanaged_worktree_untouched", "orphan_cell_dir",
        "orphan_worktree_meta", "orphan_cgroup", "orphan_candidate_ref", "stale_running_lease",
    }
    assert expected_kinds.issubset(kinds_seen), f"Missing: {expected_kinds - kinds_seen}; saw {kinds_seen}"
    assert not os.path.exists(c_row1["path"])
    assert not os.path.exists(stray_dir)
    assert not os.path.exists(os.path.join(mgr.hub_path, "worktrees", c_row4["cell"]))
    assert mgr.observe_cell_cgroup(orphan_cg_id).is_confirmed_dead
    assert cc._run(["git", "-C", mgr.hub_path, "show-ref", "--verify", "--quiet", orphan_cand_ref], check=False).returncode != 0
    assert mgr.db.get_cell(c_row7["cell"])["state"] == "abandoned"
    assert Path(sentinel_file).read_text(encoding="utf-8") == "DO NOT TOUCH\n"

    mgr.reclaim_cell(c_row7["cell"], reason="cleanup_row7")
    pass2 = mgr.reconcile(dry_run=True)
    assert [f for f in pass2["findings"] if f["kind"] != "unmanaged_worktree_untouched"] == []

    _clean_dir(lab)
    return {"status": "PASS", "all_7_rows_repaired_in_1_pass": True, "handmade_untouched": True}


# =============================================================================
# Gate 6: Object-Store Merging (Zero Worktrees Alive), Batch Bisection + Sandboxed `moon check`, Stale CAS
# =============================================================================

def verify_gate_6() -> dict[str, Any]:
    lab = os.path.join(SCRATCH_BASE, "gate6")
    _clean_dir(lab)
    mgr = cc.WorktreeCellsManager(lab)
    mgr.init_hub()
    base = _seed_hub(mgr, {
        "moon.mod": 'name = "test/conv_demo"\nversion = "0.1.0"\npreferred_target = "wasm"\n',
        "moon.pkg": "",
        "a.mbt": "pub fn shared() -> Int { 0 }\n",
        "b.mbt": "pub fn helper() -> Int { 1 }\n",
    })

    c1 = mgr.create_cell(task="clean-1", base=base)
    c2 = mgr.create_cell(task="clean-2", base=base)
    c3 = mgr.create_cell(task="conflict-with-c1", base=base)
    c4 = mgr.create_cell(task="bad-typecheck", base=base)

    _cell_commit(mgr, c1, "a.mbt", "pub fn shared() -> Int { 10 }\n", "c1")
    _cell_commit(mgr, c2, "b.mbt", "pub fn helper() -> Int { 20 }\n", "c2")
    _cell_commit(mgr, c3, "a.mbt", "pub fn shared() -> Int { 99 }\n", "c3-conflict")
    _cell_commit(mgr, c4, "bad.mbt", 'pub fn broken() -> Int { "not-an-int" }\n', "c4-bad-types")
    for rec in (c1, c2, c3, c4):
        mgr.publish_candidate_external(rec["cell"])
        mgr.reclaim_cell(rec["cell"], reason="disposable_after_submit")

    alive_wts = [w for w in mgr._parse_porcelain_worktrees() if not w.get("bare")]
    assert len(alive_wts) == 0

    batch_res = mgr.converge_batch(
        [c1["cell"], c2["cell"], c3["cell"], c4["cell"]],
        validator_cmd=["moon", "check"],
    )
    assert set(batch_res["landed"]) == {c1["cell"], c2["cell"]}, batch_res
    assert batch_res["conflicts"] == [c3["cell"]], batch_res
    assert batch_res["validation_failed"] == [c4["cell"]], batch_res
    assert all(r["sandboxed"] and r["passed"] for r in batch_res["receipts"])

    c5 = mgr.create_cell(task="stale-cas", base=base)
    _cell_commit(mgr, c5, "c5.mbt", "pub fn extra() -> Int { 5 }\n", "c5")
    mgr.publish_candidate_external(c5["cell"])
    mgr.reclaim_cell(c5["cell"], reason="disposable")
    stale_refused = False
    try:
        mgr.land_candidate(c5["cell"], validator_cmd=["moon", "check"], expected_head=base)
    except cc.StaleHeadCas:
        stale_refused = True
    assert stale_refused

    _clean_dir(lab)
    return {
        "status": "PASS",
        "alive_agent_worktrees_before_landing": 0,
        "batch_landed": 2,
        "batch_conflicts": 1,
        "batch_bisected_sandboxed_moon_check_failures": 1,
        "stale_cas_refused": stale_refused,
    }


# =============================================================================
# Gate 7: Salvage (Excluding _build/ & Capped Size) & Retention Expiry
# =============================================================================

def verify_gate_7() -> dict[str, Any]:
    lab = os.path.join(SCRATCH_BASE, "gate7")
    _clean_dir(lab)
    mgr = cc.WorktreeCellsManager(lab)
    mgr.init_hub(salvage_ttl_ms=5000, max_salvage_bytes=65_536)
    base = _seed_hub(mgr, {"lib.mbt": "pub fn s() -> Int { 1 }\n"})

    c1 = mgr.create_cell(task="salvage-test", base=base)
    Path(os.path.join(c1["path"], "lib.mbt")).write_text("pub fn s() -> Int { 777 }\n", encoding="utf-8")
    Path(os.path.join(c1["path"], "draft.mbt")).write_text("pub fn draft() -> Int { 888 }\n", encoding="utf-8")
    os.makedirs(os.path.join(c1["path"], "_build"), exist_ok=True)
    Path(os.path.join(c1["path"], "_build", "artifact.o")).write_bytes(b"X" * 16_384)
    Path(os.path.join(c1["path"], "huge_dump.bin")).write_bytes(b"Y" * 200_000)

    mgr.db.transition(role="supervisor", cell_id=c1["cell"], expected_version=c1["version"], target_state="abandoned", reason="killed")
    rec_res = mgr.reclaim_cell(c1["cell"], reason="gate7_salvage")
    sref = rec_res["salvage_ref"]
    assert sref == f"refs/salvage/{c1['cell']}" and not os.path.exists(c1["path"])

    salvage_oid = cc._run(["git", "-C", mgr.hub_path, "rev-parse", sref]).stdout.strip()
    assert "777" in cc._run(["git", "-C", mgr.hub_path, "show", f"{sref}:lib.mbt"]).stdout
    assert "888" in cc._run(["git", "-C", mgr.hub_path, "show", f"{sref}:draft.mbt"]).stdout
    files = cc._run(["git", "-C", mgr.hub_path, "ls-tree", "-r", "--name-only", sref]).stdout.splitlines()
    assert "_build/artifact.o" not in files and "huge_dump.bin" not in files and ".cell_objects" not in str(files)

    mgr.db.advance_clock_ms(10_000)
    assert sref in mgr.expire_salvage_refs()
    mgr.run_hub_gc(prune_now=True)
    assert cc._run(["git", "-C", mgr.hub_path, "cat-file", "-e", salvage_oid], check=False).returncode != 0

    _clean_dir(lab)
    return {"status": "PASS", "salvage_recovered_capped_and_expired": True}


# =============================================================================
# Gate 8: Admission Control & Disk-Pressure Eviction Order (Never Evict Running)
# =============================================================================

def verify_gate_8() -> dict[str, Any]:
    lab = os.path.join(SCRATCH_BASE, "gate8")
    _clean_dir(lab)
    mgr = cc.WorktreeCellsManager(lab)
    mgr.init_hub(high_water_bytes=400_000, max_cells=20)
    base = _seed_hub(mgr, {"lib.mbt": "pub fn e() -> Int { 1 }\n"})

    def _pad(cell_path: str, size_b: int) -> None:
        Path(os.path.join(cell_path, "payload.bin")).write_bytes(b"A" * size_b)

    c_run = mgr.create_cell(task="running-cell", base=base)
    mgr.db.transition(role="supervisor", cell_id=c_run["cell"], expected_version=c_run["version"], target_state="running")
    _pad(c_run["path"], 100_000); mgr.db.update_disk_bytes(c_run["cell"], 100_000)

    mgr.db.advance_clock_ms(100)
    c_ab_old = mgr.create_cell(task="ab-old", base=base)
    mgr.db.transition(role="supervisor", cell_id=c_ab_old["cell"], expected_version=c_ab_old["version"], target_state="abandoned")
    _pad(c_ab_old["path"], 100_000); mgr.db.update_disk_bytes(c_ab_old["cell"], 100_000)

    mgr.db.advance_clock_ms(100)
    c_ab_new = mgr.create_cell(task="ab-new", base=base)
    mgr.db.transition(role="supervisor", cell_id=c_ab_new["cell"], expected_version=c_ab_new["version"], target_state="abandoned")
    _pad(c_ab_new["path"], 100_000); mgr.db.update_disk_bytes(c_ab_new["cell"], 100_000)

    mgr.db.advance_clock_ms(100)
    c_sealed = mgr.create_cell(task="sealed-cell", base=base)
    c_s_ab = mgr.db.transition(role="supervisor", cell_id=c_sealed["cell"], expected_version=c_sealed["version"], target_state="abandoned")
    c_s_cl = mgr.db.claim_for_reclaim(role="collector", cell_id=c_sealed["cell"], expected_version=c_s_ab["version"], collector_id=mgr.collector_id)
    mgr.db.transition(
        role="collector", cell_id=c_sealed["cell"], expected_version=c_s_cl["version"],
        target_state="sealed", expected_fence=c_s_cl["collector_fence"],
        cgroup_observation=cc.CgroupObservation("absent"),
    )
    _pad(c_sealed["path"], 100_000); mgr.db.update_disk_bytes(c_sealed["cell"], 100_000)

    qdir = os.path.join(mgr.trash_root, "q-old-1")
    os.makedirs(qdir, exist_ok=True)
    Path(os.path.join(qdir, "q.bin")).write_bytes(b"Q" * 100_000)

    blocked = False
    try:
        mgr.create_cell(task="blocked-task", base=base)
    except cc.AdmissionRejected:
        blocked = True
    assert blocked

    mgr.db.set_meta("high_water_bytes", "250000")
    ev = mgr.evict_under_pressure()
    assert [e["tier"] for e in ev["evicted"]] == ["quarantined", "sealed", "abandoned"]
    assert [e["target"] for e in ev["evicted"]] == ["q-old-1", c_sealed["cell"], c_ab_old["cell"]]
    assert ev["disk_after"] < 250_000
    assert mgr.db.get_cell(c_run["cell"])["state"] == "running" and os.path.isdir(c_run["path"])
    assert mgr.create_cell(task="admitted-after-evict", base=base)["state"] == "created"

    _clean_dir(lab)
    return {"status": "PASS", "eviction_order": ["quarantined", "sealed", "abandoned"], "running_untouched": True}


# =============================================================================
# Gate 9: Randomized Fault Campaign
# =============================================================================

def verify_gate_9(seed: int = 20261128, num_tasks: int = 36) -> dict[str, Any]:
    lab = os.path.join(SCRATCH_BASE, "gate9")
    _clean_dir(lab)
    mgr = cc.WorktreeCellsManager(lab)
    mgr.init_hub(default_lease_ms=2000, candidate_orphan_grace_ms=2000, max_cells=200)
    _seed_hub(mgr, {"shared.mbt": "pub fn shared() -> Int { 0 }\n"})

    rng = random.Random(seed)
    submitted_cells: set[str] = set()
    disjoint_submitted: set[str] = set()
    faults = {"agent_crashes": 0, "supervisor_kills": 0, "mid_reclaim_crashes": 0, "registry_outages": 0, "stray_dirs": 0, "hand_deletes": 0}

    for i in range(num_tasks):
        rec = mgr.create_cell(task=f"camp-{i}", base=mgr.head_oid())
        rec = mgr.db.transition(role="supervisor", cell_id=rec["cell"], expected_version=rec["version"], target_state="running")

        r = rng.random()
        if r < 0.50:
            _cell_commit(mgr, rec, f"mod_{i}.mbt", f"pub fn f_{i}() -> Int {{ {i} }}\n", f"mod {i}")
            mgr.publish_candidate_external(rec["cell"])
            submitted_cells.add(rec["cell"])
            disjoint_submitted.add(rec["cell"])
        elif r < 0.65:
            _cell_commit(mgr, rec, "shared.mbt", f"pub fn shared() -> Int {{ {i + 1} }}\n", f"conflict {i}")
            mgr.publish_candidate_external(rec["cell"])
            submitted_cells.add(rec["cell"])
        elif r < 0.80:
            Path(os.path.join(rec["path"], f"unsub_{i}.mbt")).write_text(f"// unsaved {i}\n", encoding="utf-8")
            mgr.db.transition(role="supervisor", cell_id=rec["cell"], expected_version=rec["version"], target_state="abandoned", reason="agent_crash")
            faults["agent_crashes"] += 1
        else:
            Path(os.path.join(rec["path"], f"supkill_{i}.mbt")).write_text(f"// supkill {i}\n", encoding="utf-8")
            faults["supervisor_kills"] += 1

        chaos = rng.random()
        if chaos < 0.15:
            cands = [x for x in mgr.db.list_cells() if x["state"] in ("submitted", "abandoned") and os.path.isdir(x["path"])]
            if cands:
                v = rng.choice(cands)
                cc._run(["git", "-C", mgr.hub_path, "worktree", "unlock", v["path"]], check=False)
                os.rename(v["path"], os.path.join(mgr.trash_root, f"partial-{v['cell']}.{i}"))
                faults["mid_reclaim_crashes"] += 1
        elif chaos < 0.25:
            mgr.db.set_meta("healthy", "0")
            try:
                mgr.reconcile()
                raise AssertionError("Collector acted during outage")
            except cc.RegistryUnreachable:
                faults["registry_outages"] += 1
            mgr.db.set_meta("healthy", "1")
        elif chaos < 0.35:
            os.makedirs(os.path.join(mgr.cells_root, f"stray-{i}"), exist_ok=True)
            faults["stray_dirs"] += 1
        elif chaos < 0.45:
            cands = [x for x in mgr.db.list_cells() if x["state"] == "abandoned" and os.path.isdir(x["path"])]
            if cands:
                shutil.rmtree(rng.choice(cands)["path"])
                faults["hand_deletes"] += 1

        if i % 6 == 5:
            mgr.db.advance_clock_ms(3000)
            mgr.reconcile()
            pending = [q["cell"] for q in mgr.db.list_queue_entries("pending")]
            if pending:
                mgr.converge_batch(pending, validator_cmd=SAND_OK_VALIDATOR)

    mgr.db.advance_clock_ms(10_000)
    pending = [q["cell"] for q in mgr.db.list_queue_entries("pending")]
    if pending:
        mgr.converge_batch(pending, validator_cmd=SAND_OK_VALIDATOR)
    mgr.reconcile()
    mgr.db.set_meta("high_water_bytes", "1")
    mgr.evict_under_pressure()
    mgr.db.set_meta("high_water_bytes", "10737418240")

    assert mgr.reconcile(dry_run=True)["finding_count"] == 0
    alive_agent_wts = [w for w in mgr._parse_porcelain_worktrees() if not w.get("bare") and not w.get("lock_reason", "").startswith("validation-pool=")]
    assert len(alive_agent_wts) == 0
    assert [d for d in os.listdir(mgr.cells_root) if d not in (".trash", ".validation")] == []
    assert os.listdir(mgr.trash_root) == []

    q_all = {q["cell"]: q["status"] for q in mgr.db.list_queue_entries(status=None)}
    for cid in submitted_cells:
        assert q_all.get(cid) in ("landed", "conflict")
    main_files = set(cc._run(["git", "-C", mgr.hub_path, "ls-tree", "-r", "--name-only", "main"]).stdout.splitlines())
    for cid in disjoint_submitted:
        idx = mgr.db.get_cell(cid)["task"].split("-")[1]
        assert f"mod_{idx}.mbt" in main_files

    _clean_dir(lab)
    return {"status": "PASS", "tasks": num_tasks, "submitted": len(submitted_cells), "lost_submitted_work": 0, "orphans": 0, "faults": faults}


# =============================================================================
# Regression Gate 10 (P0-09 / C04): Private Object Store, RO Hub Objects,
# Separate Worker UID UserNS & Supervisor Ownership/Permission Boundary Checks
# =============================================================================

def verify_gate_10_private_objects() -> dict[str, Any]:
    lab = os.path.join(SCRATCH_BASE, "gate10")
    _clean_dir(lab)
    mgr = cc.WorktreeCellsManager(lab)
    init_info = mgr.init_hub()
    base = _seed_hub(mgr, {"app.mbt": "pub fn m() -> Int { 1 }\n"})

    # Fresh-install ownership & permission boundary assertions (0700 hub.git, 0600 registry.db, distinct UIDs)
    assert (os.lstat(mgr.hub_path).st_mode & 0o777) == 0o700
    assert (os.lstat(os.path.join(mgr.hub_path, "objects")).st_mode & 0o777) == 0o700
    assert (os.lstat(mgr.registry_path).st_mode & 0o777) == 0o600
    binfo = mgr.verify_supervisor_boundary()
    assert binfo["verified"] is True and binfo["supervisor_uid"] != binfo["worker_uid"]
    assert init_info["boundary"]["worker_uid"] == binfo["worker_uid"]

    c1 = mgr.create_cell(task="priv-obj", base=base)

    # Run agent inside bwrap userns: verify distinct worker UID != supervisor UID, write commit
    # into private .cell_objects, and confirm hub.git/objects write fails with EROFS!
    script = f"""
set +e
WORKER_UID=$(id -u)
echo 'pub fn n() -> Int {{ 2 }}' >> app.mbt
git commit -qam 'private-commit'
COMMIT_RC=$?
touch "{mgr.hub_path}/objects/pack/tamper.pack" 2>/dev/null
TAMPER_RC=$?
echo "WORKER_UID=$WORKER_UID"
echo "COMMIT_RC=$COMMIT_RC"
echo "TAMPER_RC=$TAMPER_RC"
exit 0
"""
    res = mgr.run_supervised_cell(c1["cell"], ["bash", "-c", script], auto_submit=False)
    kv = dict(ln.split("=", 1) for ln in res["stdout"].splitlines() if "=" in ln)
    assert kv["COMMIT_RC"] == "0" and kv["TAMPER_RC"] != "0", kv
    assert int(kv["WORKER_UID"]) == binfo["worker_uid"] and int(kv["WORKER_UID"]) != os.geteuid(), kv

    # Before supervisor import, hub.git MUST NOT contain the cell's commit!
    priv_oid = cc._run(["git", "-C", c1["path"], "rev-parse", "HEAD"], env=mgr.cell_object_env(c1["path"])).stdout.strip()
    assert cc._run(["git", "-C", mgr.hub_path, "cat-file", "-e", priv_oid], check=False).returncode != 0

    # Negative boundary tests on `supervisor_publish`:
    # 1. Refuses invocation under CELL_ROLE=agent
    os.environ["CELL_ROLE"] = "agent"
    agent_ctx_refused = False
    try:
        mgr.supervisor_publish(c1["cell"])
    except cc.SupervisorBoundaryError:
        agent_ctx_refused = True
    finally:
        os.environ.pop("CELL_ROLE", None)
    assert agent_ctx_refused

    # 2. Refuses mismatched expected_supervisor_uid
    wrong_uid_refused = False
    try:
        mgr.supervisor_publish(c1["cell"], expected_supervisor_uid=os.geteuid() + 9999)
    except cc.SupervisorBoundaryError:
        wrong_uid_refused = True
    assert wrong_uid_refused

    # 3. Refuses group/world-writable hub.git (0777)
    os.chmod(mgr.hub_path, 0o777)
    permissive_hub_refused = False
    try:
        mgr.supervisor_publish(c1["cell"])
    except cc.SupervisorBoundaryError:
        permissive_hub_refused = True
    finally:
        os.chmod(mgr.hub_path, 0o700)
    assert permissive_hub_refused

    # 4. Refuses symlinked .cell_objects pointing to hub.git/objects
    c_sym = mgr.create_cell(task="sym-obj", base=base)
    sym_obj = os.path.join(c_sym["path"], ".cell_objects")
    shutil.rmtree(sym_obj)
    os.symlink(os.path.join(mgr.hub_path, "objects"), sym_obj)
    symlink_obj_refused = False
    try:
        mgr.supervisor_publish(c_sym["cell"])
    except cc.SupervisorBoundaryError:
        symlink_obj_refused = True
    assert symlink_obj_refused

    # 5. Clean supervisor_publish succeeds, strictly imports objects, and lands candidate ref!
    c2 = mgr.create_cell(task="clean-sup-pub", base=base)
    c2_oid = _cell_commit(mgr, c2, "app.mbt", "pub fn m() -> Int { 1 }\npub fn n() -> Int { 2 }\n", "c2")
    assert cc._run(["git", "-C", mgr.hub_path, "cat-file", "-e", c2_oid], check=False).returncode != 0
    pub_rec = mgr.supervisor_publish(c2["cell"])
    assert pub_rec["state"] == "submitted" and pub_rec["candidate"] == c2_oid
    assert cc._run(["git", "-C", mgr.hub_path, "cat-file", "-t", c2_oid]).stdout.strip() == "commit"
    assert "pub fn n()" in cc._run(["git", "-C", mgr.hub_path, "show", f"{c2_oid}:app.mbt"]).stdout

    _clean_dir(lab)
    return {
        "status": "PASS",
        "hub_objects_tamper_blocked": True,
        "distinct_worker_uid_verified": True,
        "fresh_install_0700_0600_verified": True,
        "agent_role_wrong_uid_permissive_symlink_refused": True,
        "strict_supervisor_publish_verified": True,
    }


# =============================================================================
# Regression Gate 11 (P0-03 & P0-10 / C01, C05): Mandatory Sandboxed Validation,
# Exclusive Slot Lock, Frozen Ordered Member Commit SHAs & Pre-CAS Recheck
# =============================================================================

def verify_gate_11_validation_and_slot_lock() -> dict[str, Any]:
    lab = os.path.join(SCRATCH_BASE, "gate11")
    _clean_dir(lab)
    mgr = cc.WorktreeCellsManager(lab)
    mgr.init_hub(validation_pool_size=1)  # Exactly 1 slot to test exclusive contention!
    base = _seed_hub(mgr, {"lib.mbt": "pub fn x() -> Int { 1 }\n", "b.mbt": "pub fn y() -> Int { 1 }\n"})

    c1 = mgr.create_cell(task="val-test", base=base)
    _cell_commit(mgr, c1, "lib.mbt", "pub fn x() -> Int { 2 }\n", "c1")
    mgr.supervisor_publish(c1["cell"])

    # 1. Validator-free landing MUST be refused on BOTH land_candidate and converge_batch!
    refused_single = False
    try:
        mgr.land_candidate(c1["cell"], validator_cmd=None)
    except cc.ValidationRequired:
        refused_single = True
    refused_batch = False
    try:
        mgr.converge_batch([c1["cell"]], validator_cmd=[])
    except cc.ValidationRequired:
        refused_batch = True
    assert refused_single and refused_batch

    # 2. Exclusive SQLite validation slot locking: second concurrent holder MUST raise ValidationSlotBusy!
    s1 = mgr.db.acquire_validation_slot(holder="val-A", commit_oid=base, tree_oid="t1", lease_ms=60_000)
    busy_caught = False
    try:
        mgr.db.acquire_validation_slot(holder="val-B", commit_oid=base, tree_oid="t2", lease_ms=60_000)
    except cc.ValidationSlotBusy:
        busy_caught = True
    assert busy_caught
    assert mgr.db.release_validation_slot(slot_id=s1["slot_id"], lease_token="wrong-tok") is False
    assert mgr.db.release_validation_slot(slot_id=s1["slot_id"], lease_token=s1["lease_token"]) is True

    # 3. Sandboxed validator MUST strip host canary env vars & block hub writes, and receipt records frozen member_commits!
    os.environ["HOST_SECRET_CANARY"] = "TOP_SECRET_DO_NOT_LEAK"
    try:
        env_check_cmd = [
            "bash", "-c",
            f'test -z "${{HOST_SECRET_CANARY:-}}" && ! touch "{mgr.hub_path}/validator_escape" 2>/dev/null',
        ]
        landed = mgr.land_candidate(c1["cell"], validator_cmd=env_check_cmd)
        assert landed["status"] == "landed" and landed["receipt"]["sandboxed"] is True
        assert landed["receipt"]["member_commits"] == [[c1["cell"], mgr.db.get_queue_entry(c1["cell"])["commit_oid"]]]
    finally:
        os.environ.pop("HOST_SECRET_CANARY", None)

    # 4. Tampered tree_oid in receipt MUST be rejected at _verify_and_cas_land!
    c2 = mgr.create_cell(task="tree-tamper", base=mgr.head_oid())
    c2_oid = _cell_commit(mgr, c2, "lib.mbt", "pub fn x() -> Int { 3 }\n", "c2")
    mgr.supervisor_publish(c2["cell"])
    head = mgr.head_oid()
    tree = cc._run(["git", "-C", mgr.hub_path, "merge-tree", "--write-tree", head, c2_oid]).stdout.splitlines()[0].strip()
    new_c = cc._run(
        ["git", "-C", mgr.hub_path, "commit-tree", tree, "-p", head, "-p", c2_oid, "-m", "t"],
        env={"GIT_AUTHOR_NAME": "q", "GIT_AUTHOR_EMAIL": "q@l", "GIT_COMMITTER_NAME": "q", "GIT_COMMITTER_EMAIL": "q@l"},
    ).stdout.strip()
    tampered_caught = False
    try:
        mgr._verify_and_cas_land(
            expected_head=head,
            new_commit=new_c,
            member_cells=[c2["cell"]],
            receipt={"sandboxed": True, "passed": True, "tree_oid": "0" * 40},
        )
    except cc.TreeMismatch:
        tampered_caught = True
    assert tampered_caught

    # 5. P0-10 Pre-CAS frozen member SHA mismatch rejection (batch of 2 members: mutate candidate ref after validation!)
    c3 = mgr.create_cell(task="batch-a", base=head)
    c4 = mgr.create_cell(task="batch-b", base=head)
    c3_oid = _cell_commit(mgr, c3, "b.mbt", "pub fn y() -> Int { 10 }\n", "c3")
    c4_oid = _cell_commit(mgr, c4, "extra.mbt", "pub fn z() -> Int { 20 }\n", "c4")
    mgr.supervisor_publish(c3["cell"])
    mgr.supervisor_publish(c4["cell"])

    mt1 = cc._run(["git", "-C", mgr.hub_path, "merge-tree", "--write-tree", head, c3_oid]).stdout.splitlines()[0].strip()
    m1 = cc._run(
        ["git", "-C", mgr.hub_path, "commit-tree", mt1, "-p", head, "-p", c3_oid, "-m", "m1"],
        env={"GIT_AUTHOR_NAME": "q", "GIT_AUTHOR_EMAIL": "q@l", "GIT_COMMITTER_NAME": "q", "GIT_COMMITTER_EMAIL": "q@l"},
    ).stdout.strip()
    mt2 = cc._run(["git", "-C", mgr.hub_path, "merge-tree", "--write-tree", m1, c4_oid]).stdout.splitlines()[0].strip()
    batch_c = cc._run(
        ["git", "-C", mgr.hub_path, "commit-tree", mt2, "-p", head, "-p", c3_oid, "-p", c4_oid, "-m", "batch"],
        env={"GIT_AUTHOR_NAME": "q", "GIT_AUTHOR_EMAIL": "q@l", "GIT_COMMITTER_NAME": "q", "GIT_COMMITTER_EMAIL": "q@l"},
    ).stdout.strip()
    rcpt = mgr.validate_commit_in_pool(
        batch_c, SAND_OK_VALIDATOR, member_cells=[c3["cell"], c4["cell"]], member_commits=[(c3["cell"], c3_oid), (c4["cell"], c4_oid)]
    )
    assert rcpt["passed"] is True
    assert rcpt["member_commits"] == [[c3["cell"], c3_oid], [c4["cell"], c4_oid]]

    # Mutate refs/candidates/<c4> to point to a DIFFERENT commit (c2_oid) AFTER validation, BEFORE CAS!
    cc._run(["git", "-C", mgr.hub_path, "update-ref", f"refs/candidates/{c4['cell']}", c2_oid], env={"CELL_ROLE": "supervisor"})
    ref_drift_caught = False
    try:
        mgr._verify_and_cas_land(
            expected_head=head,
            new_commit=batch_c,
            member_cells=[c3["cell"], c4["cell"]],
            receipt=rcpt,
        )
    except cc.MemberCommitMismatch:
        ref_drift_caught = True
    assert ref_drift_caught, "Pre-CAS candidate ref SHA mutation was NOT rejected!"
    assert mgr.head_oid("refs/heads/main") == head, "main ref advanced despite member SHA drift!"

    # Restore ref, then mutate queue_entries.commit_oid in SQLite AFTER validation, BEFORE CAS!
    cc._run(["git", "-C", mgr.hub_path, "update-ref", f"refs/candidates/{c4['cell']}", c4_oid], env={"CELL_ROLE": "supervisor"})
    conn = mgr.db._connect()
    try:
        conn.execute("UPDATE queue_entries SET commit_oid = ? WHERE cell = ?", (c2_oid, c4["cell"]))
    finally:
        conn.close()
    db_drift_caught = False
    try:
        mgr._verify_and_cas_land(
            expected_head=head,
            new_commit=batch_c,
            member_cells=[c3["cell"], c4["cell"]],
            receipt=rcpt,
        )
    except cc.MemberCommitMismatch:
        db_drift_caught = True
    assert db_drift_caught, "Pre-CAS queue_entries SHA mutation was NOT rejected!"
    assert mgr.head_oid("refs/heads/main") == head

    # Restore DB and confirm clean batch CAS succeeds!
    conn = mgr.db._connect()
    try:
        conn.execute("UPDATE queue_entries SET commit_oid = ? WHERE cell = ?", (c4_oid, c4["cell"]))
    finally:
        conn.close()
    landed_batch = mgr._verify_and_cas_land(
        expected_head=head,
        new_commit=batch_c,
        member_cells=[c3["cell"], c4["cell"]],
        receipt=rcpt,
    )
    assert landed_batch == batch_c and mgr.head_oid("refs/heads/main") == batch_c

    _clean_dir(lab)
    return {
        "status": "PASS",
        "validator_free_refused": True,
        "exclusive_slot_lock_enforced": True,
        "validator_sandbox_stripped_host_canary": True,
        "tree_mismatch_refused_at_cas": True,
        "member_ref_sha_drift_refused_at_cas": ref_drift_caught,
        "member_db_sha_drift_refused_at_cas": db_drift_caught,
        "clean_frozen_batch_landed": True,
    }


# =============================================================================
# Regression Gate 12 (P0-12 / F03): Process-Inspection I/O Error, Incomplete/
# Truncated cgroup.events, Ordinary Absence & Missing Dir With Live Procs
# =============================================================================

def verify_gate_12_positive_proc_observation() -> dict[str, Any]:
    lab = os.path.join(SCRATCH_BASE, "gate12")
    _clean_dir(lab)

    # Part 1: Direct real-filesystem tests of `cc.observe_cgroup` (P0-12 Round-2 fix!)
    fake_slice = os.path.join(lab, "fake_app_slice")
    os.makedirs(fake_slice, exist_ok=True)
    ns = "gate12ns"

    # 1a. Ordinary absence under accessible slice -> absent (confirmed dead)
    obs_absent = cc.observe_cgroup("c-absent", app_slice_dir=fake_slice, unit_namespace=ns)
    assert obs_absent.status == "absent" and obs_absent.is_confirmed_dead

    # 1b. Existing dir with empty cgroup.procs AND explicit `populated 0` -> empty (confirmed dead)
    cg_empty = cc.cell_cgroup_path("c-empty", app_slice_dir=fake_slice, unit_namespace=ns)
    os.makedirs(cg_empty, exist_ok=True)
    Path(os.path.join(cg_empty, "cgroup.procs")).write_text("", encoding="utf-8")
    Path(os.path.join(cg_empty, "cgroup.events")).write_text("populated 0\nfrozen 0\n", encoding="utf-8")
    obs_empty = cc.observe_cgroup("c-empty", app_slice_dir=fake_slice, unit_namespace=ns)
    assert obs_empty.status == "empty" and obs_empty.is_confirmed_dead

    # 1c. Existing dir with MISSING cgroup.events -> observation_error (NEVER empty!)
    cg_no_ev = cc.cell_cgroup_path("c-no-events", app_slice_dir=fake_slice, unit_namespace=ns)
    os.makedirs(cg_no_ev, exist_ok=True)
    Path(os.path.join(cg_no_ev, "cgroup.procs")).write_text("", encoding="utf-8")
    obs_no_ev = cc.observe_cgroup("c-no-events", app_slice_dir=fake_slice, unit_namespace=ns)
    assert obs_no_ev.status == "observation_error" and not obs_no_ev.is_confirmed_dead

    # 1d. Existing dir with EMPTY / TRUNCATED cgroup.events (missing populated field) -> observation_error!
    cg_trunc = cc.cell_cgroup_path("c-trunc-events", app_slice_dir=fake_slice, unit_namespace=ns)
    os.makedirs(cg_trunc, exist_ok=True)
    Path(os.path.join(cg_trunc, "cgroup.procs")).write_text("", encoding="utf-8")
    Path(os.path.join(cg_trunc, "cgroup.events")).write_text("frozen 0\n", encoding="utf-8")
    obs_trunc = cc.observe_cgroup("c-trunc-events", app_slice_dir=fake_slice, unit_namespace=ns)
    assert obs_trunc.status == "observation_error" and not obs_trunc.is_confirmed_dead

    # 1e. Existing dir with malformed `populated` line -> observation_error!
    Path(os.path.join(cg_trunc, "cgroup.events")).write_text("populated \n", encoding="utf-8")
    obs_mal_ev = cc.observe_cgroup("c-trunc-events", app_slice_dir=fake_slice, unit_namespace=ns)
    assert obs_mal_ev.status == "observation_error" and not obs_mal_ev.is_confirmed_dead

    # 1f. Existing dir with malformed cgroup.procs line -> observation_error!
    cg_mal_p = cc.cell_cgroup_path("c-mal-procs", app_slice_dir=fake_slice, unit_namespace=ns)
    os.makedirs(cg_mal_p, exist_ok=True)
    Path(os.path.join(cg_mal_p, "cgroup.procs")).write_text("123corrupt\n", encoding="utf-8")
    Path(os.path.join(cg_mal_p, "cgroup.events")).write_text("populated 0\n", encoding="utf-8")
    obs_mal_p = cc.observe_cgroup("c-mal-procs", app_slice_dir=fake_slice, unit_namespace=ns)
    assert obs_mal_p.status == "observation_error" and not obs_mal_p.is_confirmed_dead

    # 1g. Existing dir with `populated 1` in cgroup.events -> populated!
    Path(os.path.join(cg_trunc, "cgroup.events")).write_text("populated 1\nfrozen 0\n", encoding="utf-8")
    obs_pop1 = cc.observe_cgroup("c-trunc-events", app_slice_dir=fake_slice, unit_namespace=ns)
    assert obs_pop1.status == "populated" and not obs_pop1.is_confirmed_dead

    # 1h. Unreadable cgroup.events (chmod 000) -> observation_error!
    ev_unreadable = os.path.join(cg_trunc, "cgroup.events")
    os.chmod(ev_unreadable, 0o000)
    try:
        obs_eacces = cc.observe_cgroup("c-trunc-events", app_slice_dir=fake_slice, unit_namespace=ns)
        assert obs_eacces.status == "observation_error" and not obs_eacces.is_confirmed_dead
    finally:
        os.chmod(ev_unreadable, 0o600)

    # Part 2: End-to-end controller tests using real observe_cgroup against fake_slice + injected faults
    mode = {"state": "truncated_real"}

    def _fault_observer(cid: str) -> cc.CgroupObservation:
        if mode["state"] == "truncated_real":
            return cc.observe_cgroup("c-no-events", app_slice_dir=fake_slice, unit_namespace=ns)
        if mode["state"] == "io_error":
            return cc.CgroupObservation(status="observation_error", error="EACCES reading cgroup.procs")
        if mode["state"] == "populated":
            return cc.CgroupObservation(status="populated", pids=(99999,))
        return cc.observe_cgroup("c-empty", app_slice_dir=fake_slice, unit_namespace=ns)

    mgr = cc.WorktreeCellsManager(lab, cgroup_observer=_fault_observer)
    mgr.init_hub(default_lease_ms=500)
    base = _seed_hub(mgr, {"lib.mbt": "pub fn p() -> Int { 1 }\n"})

    # Case A: Abandoned cell with missing/truncated cgroup.events -> reclaim_cell MUST fail closed & keep worktree!
    c1 = mgr.create_cell(task="trunc-ev-reclaim", base=base, lease_ms=500)
    mgr.db.transition(role="supervisor", cell_id=c1["cell"], expected_version=c1["version"], target_state="abandoned", reason="crash")
    trunc_blocked = False
    try:
        mgr.reclaim_cell(c1["cell"], reason="should_fail_closed_truncated")
    except cc.ProcessObservationError:
        trunc_blocked = True
    assert trunc_blocked
    assert mgr.db.get_cell(c1["cell"])["state"] == "abandoned"
    assert os.path.isdir(c1["path"]), "Worktree was deleted despite missing cgroup.events!"

    # Case B: Missing worktree directory while cgroup is STILL POPULATED -> reconcile Row 4 MUST NOT seal/prune!
    c2 = mgr.create_cell(task="missing-dir-live", base=base, lease_ms=600_000)
    mgr.db.transition(role="supervisor", cell_id=c2["cell"], expected_version=c2["version"], target_state="running", lease_ms=600_000)
    shutil.rmtree(c2["path"])
    mode["state"] = "populated"
    mgr.reconcile(dry_run=False)
    assert mgr.db.get_cell(c2["cell"])["state"] == "running", "Missing dir sealed/abandoned cell with live procs!"
    assert os.path.isdir(os.path.join(mgr.hub_path, "worktrees", c2["cell"])), "Metadata pruned while procs live!"

    # Case C: Running cell under cgroup I/O error -> reconcile Row 7 MUST NOT mark abandoned!
    mode["state"] = "io_error"
    rec_pass_err = mgr.reconcile(dry_run=False)
    assert mgr.db.get_cell(c2["cell"])["state"] == "running", "Row 7 marked Running abandoned on I/O error!"
    assert any(f["kind"] == "process_observation_error" for f in rec_pass_err["findings"])

    # Case D: Heal observation -> explicit populated 0 (empty) -> fenced reclaim succeeds cleanly!
    mode["state"] = "empty"
    mgr.reclaim_cell(c1["cell"], reason="healed_obs")
    assert mgr.db.get_cell(c1["cell"])["state"] == "reclaimed"

    _clean_dir(lab)
    return {
        "status": "PASS",
        "ordinary_absent_and_explicit_populated_zero_confirmed": True,
        "missing_truncated_malformed_unreadable_events_unknown": True,
        "truncated_events_blocked_reclaim": trunc_blocked,
        "missing_dir_with_live_procs_retained": True,
        "row7_io_error_retained_running": True,
        "healed_positive_observation_reclaimed": True,
    }


# =============================================================================
# Regression Gate 13 (P1-02 / C10): Exclusive Monotonic Collector Ownership,
# Active Takeover Rejection, Post-Expiry Takeover & Per-Registry Unit Namespace
# =============================================================================

def verify_gate_13_collector_fencing_and_journal() -> dict[str, Any]:
    lab = os.path.join(SCRATCH_BASE, "gate13")
    _clean_dir(lab)
    mgr_a = cc.WorktreeCellsManager(lab, collector_id="collector-A")
    mgr_b = cc.WorktreeCellsManager(lab, collector_id="collector-B")
    mgr_a.init_hub(default_lease_ms=1000, collector_lease_ms=10_000)
    base = _seed_hub(mgr_a, {"lib.mbt": "pub fn f() -> Int { 1 }\n"})

    c1 = mgr_a.create_cell(task="fence-race", base=base, lease_ms=1000)
    c1_run = mgr_a.db.transition(role="supervisor", cell_id=c1["cell"], expected_version=c1["version"], target_state="running")
    obs_ver = c1_run["version"]

    # Expire cell lease on registry clock
    mgr_a.db.advance_clock_ms(2000)

    # Collector A atomically claims exclusive ownership (fence=1, 10s collector lease)
    claimed = mgr_a.db.claim_for_reclaim(
        role="collector", cell_id=c1["cell"], expected_version=obs_ver, collector_id="collector-A", reason="expired"
    )
    assert claimed["collector_owner"] == "collector-A" and claimed["collector_fence"] == 1

    # 1. Late supervisor renewal (both stale version & new version) MUST be rejected!
    renew_stale = False
    try:
        mgr_a.db.renew_lease(role="supervisor", cell_id=c1["cell"], expected_version=obs_ver)
    except cc.CasVersionMismatch:
        renew_stale = True
    renew_fenced = False
    try:
        mgr_a.db.renew_lease(role="supervisor", cell_id=c1["cell"], expected_version=claimed["version"])
    except cc.CollectorFenceMismatch:
        renew_fenced = True
    assert renew_stale and renew_fenced

    # 2. Competing Collector B with stale observed version fails CAS!
    comp_b_stale_failed = False
    try:
        mgr_b.db.claim_for_reclaim(
            role="collector", cell_id=c1["cell"], expected_version=obs_ver, collector_id="collector-B", reason="race"
        )
    except cc.CasVersionMismatch:
        comp_b_stale_failed = True
    assert comp_b_stale_failed

    # 3. P1-02 CRITICAL: Competing Collector B presenting THE CURRENT VERSION while Collector A is active
    #    MUST BE REJECTED (both takeover=False and takeover=True!) — cannot displace active owner!
    active_steal_blocked = False
    try:
        mgr_b.db.claim_for_reclaim(
            role="collector", cell_id=c1["cell"], expected_version=claimed["version"],
            collector_id="collector-B", reason="steal_current_ver", takeover=False,
        )
    except cc.CollectorFenceMismatch:
        active_steal_blocked = True
    active_forced_steal_blocked = False
    try:
        mgr_b.db.claim_for_reclaim(
            role="collector", cell_id=c1["cell"], expected_version=claimed["version"],
            collector_id="collector-B", reason="forced_steal_active", takeover=True,
        )
    except cc.CollectorFenceMismatch:
        active_forced_steal_blocked = True
    assert active_steal_blocked and active_forced_steal_blocked
    assert mgr_a.db.get_cell(c1["cell"])["collector_owner"] == "collector-A"
    assert mgr_a.db.get_cell(c1["cell"])["collector_fence"] == 1

    # 4. Advance clock past Collector A's collector lease (10s):
    #    - Implicit claim without takeover=True STILL rejected!
    #    - Explicit takeover=True succeeds monotonically (fence 1 -> 2), and old Collector A is fenced out!
    mgr_a.db.advance_clock_ms(15_000)
    implicit_post_expiry_blocked = False
    try:
        mgr_b.db.claim_for_reclaim(
            role="collector", cell_id=c1["cell"], expected_version=claimed["version"],
            collector_id="collector-B", reason="implicit_after_expiry", takeover=False,
        )
    except cc.CollectorFenceMismatch:
        implicit_post_expiry_blocked = True
    assert implicit_post_expiry_blocked

    taken_over = mgr_b.db.claim_for_reclaim(
        role="collector", cell_id=c1["cell"], expected_version=claimed["version"],
        collector_id="collector-B", reason="explicit_takeover", takeover=True,
    )
    assert taken_over["collector_owner"] == "collector-B" and taken_over["collector_fence"] == 2

    # Displaced Collector A fails ownership verification AND seal transition!
    displaced_verify_failed = False
    try:
        mgr_a.db.verify_collector_ownership(cell_id=c1["cell"], collector_id="collector-A", expected_fence=1)
    except cc.CollectorFenceMismatch:
        displaced_verify_failed = True
    displaced_seal_failed = False
    try:
        mgr_a.db.transition(
            role="collector", cell_id=c1["cell"], expected_version=taken_over["version"],
            target_state="sealed", expected_fence=1, collector_id="collector-A",
            cgroup_observation=cc.CgroupObservation("absent"),
        )
    except cc.CollectorFenceMismatch:
        displaced_seal_failed = True
    assert displaced_verify_failed and displaced_seal_failed

    # 5. Full fenced reclaim by new owner Collector B succeeds & completes durable journal!
    res = mgr_b.reclaim_cell(c1["cell"], reason="fenced_reclaim")
    assert res["state"] == "reclaimed"
    jops = mgr_b.db.list_journal_ops(incomplete_only=False)
    assert any(j["op_type"] == "reclaim" and j["cell"] == c1["cell"] and j["phase"] == "completed" for j in jops)

    # 6. Per-registry unique systemd unit namespace isolation: Registry A's reconcile MUST NOT touch Registry B's scope!
    lab_other = os.path.join(SCRATCH_BASE, "gate13_other_reg")
    _clean_dir(lab_other)
    mgr_other = cc.WorktreeCellsManager(lab_other)
    mgr_other.init_hub()
    assert mgr_other.unit_namespace != mgr_a.unit_namespace
    other_cid = "c-other-live"
    other_proc = subprocess.Popen(
        ["systemd-run", "--user", "--scope", f"--unit={mgr_other.cgroup_unit_for(other_cid)}", "-p", "MemoryMax=64M", "--", "sleep", "60"],
        stdout=subprocess.PIPE, stderr=subprocess.PIPE,
    )
    try:
        t_wait = time.monotonic() + 5.0
        while time.monotonic() < t_wait and len(cc.cgroup_pids(other_cid, unit_namespace=mgr_other.unit_namespace)) == 0:
            time.sleep(0.05)
        assert len(cc.cgroup_pids(other_cid, unit_namespace=mgr_other.unit_namespace)) > 0
        # Registry A reconciles -> MUST NOT see or kill Registry B's scoped unit!
        rec_a = mgr_a.reconcile(dry_run=False)
        assert not any(f.get("target") == other_cid for f in rec_a["findings"])
        assert len(cc.cgroup_pids(other_cid, unit_namespace=mgr_other.unit_namespace)) > 0
    finally:
        cc.kill_cell_cgroup(other_cid, unit_namespace=mgr_other.unit_namespace)
        other_proc.wait(timeout=5)
        _clean_dir(lab_other)

    _clean_dir(lab)
    return {
        "status": "PASS",
        "stale_and_fenced_renewal_rejected": True,
        "competing_collector_stale_cas_rejected": comp_b_stale_failed,
        "active_collector_current_version_takeover_rejected": active_steal_blocked and active_forced_steal_blocked,
        "explicit_post_expiry_monotonic_takeover_verified": True,
        "displaced_collector_blocked": displaced_verify_failed and displaced_seal_failed,
        "per_registry_unit_namespace_isolated": True,
        "durable_journal_completed": True,
    }


def main() -> int:
    os.makedirs(SCRATCH_BASE, exist_ok=True)
    results: dict[str, Any] = {}
    suite = [
        ("appendix_walkthrough", verify_appendix_walkthrough),
        ("btrfs_cow_seeding", verify_btrfs_cow_seeding),
        ("gate_1_1000_concurrent_cells", lambda: verify_gate_1(1000)),
        ("gate_2_sandbox_isolation_and_hook", verify_gate_2),
        ("gate_3_registry_lease_supervisor_kill", verify_gate_3),
        ("gate_4_reclaim_idempotency_daemon_kill", verify_gate_4),
        ("gate_5_reconciliation_all_7_rows", verify_gate_5),
        ("gate_6_object_store_convergence_and_cas", verify_gate_6),
        ("gate_7_salvage_and_retention_expiry", verify_gate_7),
        ("gate_8_admission_and_eviction_order", verify_gate_8),
        ("gate_9_randomized_fault_campaign", verify_gate_9),
        ("gate_10_p0_09_private_objects_strict_import", verify_gate_10_private_objects),
        ("gate_11_p0_03_p0_10_sandbox_val_slot_lock_tree_cas", verify_gate_11_validation_and_slot_lock),
        ("gate_12_p0_12_positive_cgroup_obs_and_io_error", verify_gate_12_positive_proc_observation),
        ("gate_13_p1_02_collector_fencing_and_journal", verify_gate_13_collector_fencing_and_journal),
    ]
    t_all = time.monotonic()
    failed = 0
    for name, fn in suite:
        t0 = time.monotonic()
        try:
            res = fn()
            res["wall_s"] = round(time.monotonic() - t0, 3)
            results[name] = res
            print(f"[PASS] {name} ({res['wall_s']}s)", flush=True)
        except Exception as exc:
            failed += 1
            results[name] = {"status": "FAIL", "error": repr(exc), "wall_s": round(time.monotonic() - t0, 3)}
            print(f"[FAIL] {name}: {exc}", flush=True)

    _clean_dir(SCRATCH_BASE)
    _clean_dir(BTRFS_COW_LAB)

    summary = {
        "total": len(suite),
        "passed": len(suite) - failed,
        "failed": failed,
        "total_wall_s": round(time.monotonic() - t_all, 3),
        "results": results,
    }
    print(json.dumps(summary, indent=2, sort_keys=True))
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
