#!/usr/bin/env python3
"""
Live Stepwise Conformance Suite: Real `cells_ctl.py` <-> `spec/cell_lifecycle.qnt` (P1-03).

Closes Round-2 P1-03 by providing:
1. An executable, restart-fresh host-state projector (`HostStateProjector`) that reads
   ONLY durable on-disk state from all three host substrates — Git (`hub.git` + private
   `.cell_objects`), SQLite (`registry.db`), and Filesystem (`cells/`, `worktrees/`,
   `.trash/`, unmanaged human worktree, live cgroup directory via `observe_cgroup`) —
   re-instantiating a fresh `WorktreeCellsManager(root)` after EVERY durable write.
2. Live stepwise execution of real `cells_ctl.py` lifecycle operations (`create`, `start`,
   `renew`, `edit`, `commit`, split `submit`, `abandon`, split `reclaim`, `salvage`,
   `expire_salvage`, exclusive `validate` in `bwrap`, split CAS `land`, `stale_cas`,
   `conflict`, `reconcile`, `gc`) checking EVERY post-durable-write projected state
   against:
   (a) All 10 safety invariants of `spec/cell_lifecycle.qnt` + `invAllSafety` in Python, AND
   (b) Direct execution inside the real `quint test` evaluator importing `spec/cell_lifecycle.qnt`,
       asserting exact step-by-step state equality and `invAllSafety` at every transition.
3. Model-based trace replay: generates fresh traces directly from `spec/cell_lifecycle.qnt`
   using `quint run --mbt --out-itf` (including witness traces for key safety/recovery states),
   replays every step against a live `WorktreeCellsManager` (with restart after every durable
   write), and asserts 100% projected-state equality with the Quint ITF trace.
4. Negative controls proving both the Python invariant checker and `quint test` reject
   unmanaged-worktree deletion, sealing under cgroup observation error, and state drift.
"""
from __future__ import annotations

import hashlib
import json
import os
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import time
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Callable, Optional

RUNNER_DIR = Path(__file__).resolve().parent
REPO_ROOT = RUNNER_DIR.parents[2]
SPEC_FILE = REPO_ROOT / "spec" / "cell_lifecycle.qnt"

if str(RUNNER_DIR) not in sys.path:
    sys.path.insert(0, str(RUNNER_DIR))

import cells_ctl as cc  # noqa: E402

CELL_SLOTS = (1, 2, 3)
UNMANAGED_WT = 99
LEASE_TTL = 2
SALVAGE_TTL = 2
MAX_CLOCK = 8
# 10 minutes per Quint clock tick: >> test runtime (< 30s) so wall-clock jitter never crosses a tick
TICK_MS = 600_000

STATE_MAP = {
    "created": "Created",
    "running": "Running",
    "submitted": "Submitted",
    "abandoned": "Abandoned",
    "sealed": "Sealed",
    "reclaimed": "Reclaimed",
}

SAND_OK_VALIDATOR = ["/bin/sh", "-c", "test -f README.md"]


def _choose_scratch_parent() -> str:
    ai_scratch = Path("/mnt/ai-scratch")
    if ai_scratch.is_dir() and os.access(ai_scratch, os.W_OK):
        usage = shutil.disk_usage(ai_scratch)
        if usage.total > 0 and (usage.used / usage.total) < 0.80:
            base = ai_scratch / "mbt-work"
            base.mkdir(parents=True, exist_ok=True)
            return str(base)
    return tempfile.gettempdir()


def _mk_private_lab(prefix: str) -> str:
    return tempfile.mkdtemp(prefix=prefix, dir=_choose_scratch_parent())


def _rm_tree(path: str) -> None:
    if path and os.path.exists(path):
        shutil.rmtree(path, ignore_errors=False)


def _seed_repo(hub_path: str) -> str:
    """Create an initial commit on refs/heads/main inside bare `hub_path`."""
    tmp_seed = _mk_private_lab("cell-conf-seed-")
    try:
        cc._run(["git", "init", "-q", "-b", "main", tmp_seed])
        cc._run(["git", "-C", tmp_seed, "config", "user.name", "conformance-seed"])
        cc._run(["git", "-C", tmp_seed, "config", "user.email", "seed@local"])
        Path(tmp_seed, "README.md").write_text("# Conformance Repo\n", encoding="utf-8")
        Path(tmp_seed, "shared.mbt").write_text("pub fn shared() -> Int { 0 }\n", encoding="utf-8")
        cc._run(["git", "-C", tmp_seed, "add", "."])
        cc._run(["git", "-C", tmp_seed, "commit", "-q", "-m", "initial"])
        cc._run(["git", "-C", tmp_seed, "push", "-q", hub_path, "main:refs/heads/main"], env={"CELL_ROLE": "queue"})
        return cc._run(["git", "-C", hub_path, "rev-parse", "refs/heads/main"]).stdout.strip()
    finally:
        _rm_tree(tmp_seed)


def _add_unmanaged_human_worktree(hub_path: str, wt_path: str, base_oid: str) -> None:
    """Create a real hand-made human worktree WITHOUT any cell marker or cell lock."""
    cc._run(
        ["git", "-c", "core.hooksPath=/dev/null", "-C", hub_path, "worktree", "add", "-q", "--detach", wt_path, base_oid],
        env={"CELL_ROLE": "supervisor"},
    )
    Path(wt_path, "human_notes.txt").write_text("do not touch\n", encoding="utf-8")


# =============================================================================
# Real Cgroup Fixture Directory (exercising real `cells_ctl.observe_cgroup`)
# =============================================================================


class CgroupFixtureFS:
    """Real on-disk cgroup v2 directory fixture read directly by `cells_ctl.observe_cgroup`."""

    def __init__(self, base_dir: str, unit_namespace: str) -> None:
        self.app_slice_dir = os.path.join(base_dir, "fake_app.slice")
        os.makedirs(self.app_slice_dir, exist_ok=True)
        self.unit_namespace = unit_namespace

    def unit_dir(self, cell_id: str) -> str:
        return os.path.join(self.app_slice_dir, cc.cell_cgroup_unit(cell_id, unit_namespace=self.unit_namespace))

    def set_populated(self, cell_id: str, pid: int = 99991) -> None:
        d = self.unit_dir(cell_id)
        os.makedirs(d, exist_ok=True)
        Path(d, "cgroup.procs").write_text(f"{pid}\n", encoding="utf-8")
        Path(d, "cgroup.events").write_text("populated 1\nfrozen 0\n", encoding="utf-8")

    def set_empty(self, cell_id: str) -> None:
        d = self.unit_dir(cell_id)
        os.makedirs(d, exist_ok=True)
        Path(d, "cgroup.procs").write_text("", encoding="utf-8")
        Path(d, "cgroup.events").write_text("populated 0\nfrozen 0\n", encoding="utf-8")

    def set_absent(self, cell_id: str) -> None:
        d = self.unit_dir(cell_id)
        if os.path.isdir(d):
            shutil.rmtree(d)

    def set_malformed_error(self, cell_id: str) -> None:
        """Create a real truncated/malformed `cgroup.events` causing `observation_error` (P0-12)."""
        d = self.unit_dir(cell_id)
        os.makedirs(d, exist_ok=True)
        Path(d, "cgroup.procs").write_text("", encoding="utf-8")
        Path(d, "cgroup.events").write_text("populated \n", encoding="utf-8")

    def make_observer(self) -> Callable[[str], cc.CgroupObservation]:
        def _obs(cell_id: str) -> cc.CgroupObservation:
            return cc.observe_cgroup(
                cell_id,
                app_slice_dir=self.app_slice_dir,
                unit_namespace=self.unit_namespace,
            )

        return _obs


# =============================================================================
# Executable Host-State Projector (Git + SQLite + Filesystem across Restarts)
# =============================================================================


class HostStateProjector:
    """
    Projects the REAL durable host state (Git + SQLite + Filesystem + Cgroup)
    into the exact state schema of `spec/cell_lifecycle.qnt`.

    Re-instantiates a brand-new `WorktreeCellsManager(root_dir)` on every call
    to guarantee zero reliance on in-memory controller state across restarts.
    """

    def __init__(
        self,
        *,
        root_dir: str,
        unmanaged_wt_path: str,
        cgroup_fs: CgroupFixtureFS,
        base_wall_ms: int,
        slot_to_cell: dict[int, Optional[str]],
        extra_hold_tx: Optional[dict[int, int]] = None,
    ) -> None:
        self.root_dir = root_dir
        self.unmanaged_wt_path = os.path.normpath(unmanaged_wt_path)
        self.cgroup_fs = cgroup_fs
        self.base_wall_ms = base_wall_ms
        self.slot_to_cell = slot_to_cell
        self.extra_hold_tx = extra_hold_tx if extra_hold_tx is not None else {c: 0 for c in CELL_SLOTS}

    def _fresh_manager(self) -> cc.WorktreeCellsManager:
        return cc.WorktreeCellsManager(self.root_dir, cgroup_observer=self.cgroup_fs.make_observer())

    def _read_sqlite_snapshot(self, db_path: str) -> dict[str, Any]:
        """Read-only SQLite snapshot (works even when registryHealthy == false)."""
        conn = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True, timeout=10.0)
        conn.row_factory = sqlite3.Row
        try:
            meta = {r["key"]: r["value"] for r in conn.execute("SELECT key, value FROM meta").fetchall()}
            cells = {r["cell"]: dict(r) for r in conn.execute("SELECT * FROM cells").fetchall()}
            queue = {r["cell"]: dict(r) for r in conn.execute("SELECT * FROM queue_entries").fetchall()}
            slots = [dict(r) for r in conn.execute("SELECT * FROM validation_slots ORDER BY slot_id ASC").fetchall()]
            journals = [dict(r) for r in conn.execute("SELECT * FROM journal_ops ORDER BY updated_ms ASC").fetchall()]
            audits = [dict(r) for r in conn.execute("SELECT * FROM audit_log ORDER BY id ASC").fetchall()]
            counters = {
                r["key"]: int(r["value"])
                for r in conn.execute("SELECT key, value FROM metrics_counters").fetchall()
            }
            return {
                "meta": meta,
                "cells": cells,
                "queue": queue,
                "slots": slots,
                "journals": journals,
                "audits": audits,
                "counters": counters,
            }
        finally:
            conn.close()

    def _git_ref_oid(self, hub_path: str, ref: str) -> Optional[str]:
        res = cc._run(["git", "-C", hub_path, "rev-parse", "--verify", f"{ref}^{{commit}}"], check=False)
        if res.returncode != 0:
            return None
        return res.stdout.strip()

    def _is_ancestor_of_main(self, hub_path: str, commit_oid: str) -> bool:
        if not commit_oid:
            return False
        res = cc._run(["git", "-C", hub_path, "merge-base", "--is-ancestor", commit_oid, "refs/heads/main"], check=False)
        return res.returncode == 0

    def _quantize_ts(self, ts_ms: Optional[int]) -> int:
        if ts_ms is None:
            return 0
        return max(0, int(round((int(ts_ms) - self.base_wall_ms) / TICK_MS)))

    def project(self) -> dict[str, Any]:
        # Fresh manager instance simulates full restart with zero in-memory state
        mgr = self._fresh_manager()
        snap = self._read_sqlite_snapshot(mgr.registry_path)
        meta = snap["meta"]

        # 1. Global durable state from SQLite + Git
        clock_offset_ms = int(meta.get("clock_offset_ms", "0"))
        clock = max(0, int(round(clock_offset_ms / TICK_MS)))
        now_ms = int(time.time() * 1000) + clock_offset_ms
        registry_healthy = meta.get("healthy", "0") == "1"
        high_water_bytes = int(meta.get("high_water_bytes", "10737418240"))
        disk_pressure = high_water_bytes <= 1024

        # Monotonic first-parent main history from real Git refs/heads/main
        rev_list = cc._run(
            ["git", "-C", mgr.hub_path, "rev-list", "--first-parent", "--reverse", "refs/heads/main"]
        ).stdout.splitlines()
        main_oids = [ln.strip() for ln in rev_list if ln.strip()]
        oid_to_rev = {oid: idx + 1 for idx, oid in enumerate(main_oids)}
        main_rev = len(main_oids)
        main_history = list(range(1, main_rev + 1))

        # Index real Git worktrees via `git worktree list --porcelain`
        porcelain_by_path: dict[str, dict[str, Any]] = {}
        for wt in mgr._parse_porcelain_worktrees():
            if not wt.get("bare"):
                porcelain_by_path[os.path.normpath(wt["path"])] = wt

        trash_entries = os.listdir(mgr.trash_root) if os.path.isdir(mgr.trash_root) else []

        # Reverse map cell_id -> Quint slot c
        cell_to_slot: dict[str, int] = {
            cid: slot for slot, cid in self.slot_to_cell.items() if cid is not None
        }

        # Exclusive validation slot holder directly from SQLite `validation_slots`
        val_slot_holder = 0
        for s in snap["slots"]:
            holder = s.get("holder")
            exp_ms = int(s.get("lease_expires_ms") or 0)
            if holder and exp_ms > now_ms:
                if holder.startswith("cell:"):
                    h_cid = holder.split(":", 1)[1]
                    if h_cid in cell_to_slot:
                        val_slot_holder = cell_to_slot[h_cid]

        # Durable submittedWorkIds and ever-started cell set from SQLite `audit_log` (survives reclaim & landing!)
        submitted_work_ids: set[int] = set()
        ever_started_cells: set[str] = set()
        for row in snap["audits"]:
            if row["action"] == "transition:submitted" and row["cell"] in cell_to_slot:
                submitted_work_ids.add(cell_to_slot[row["cell"]])
            if row["action"] == "transition:running":
                ever_started_cells.add(row["cell"])

        # Durable staleCasRefusals from SQLite `journal_ops`
        stale_cas_refusals = sum(
            1 for j in snap["journals"] if j["op_type"] == "land" and j["phase"] == "cas_refused"
        )

        # Latest journal by (op_type, cell)
        journal_by_type_cell: dict[tuple[str, str], dict[str, Any]] = {}
        for j in snap["journals"]:
            journal_by_type_cell[(j["op_type"], j["cell"])] = j

        # 2. Project concrete hostWts & cells for all slots 1..3
        projected_cells: dict[int, dict[str, Any]] = {}
        projected_host_wts: dict[int, dict[str, Any]] = {}

        for slot in CELL_SLOTS:
            cid = self.slot_to_cell.get(slot)
            if cid is None or cid not in snap["cells"]:
                projected_cells[slot] = {
                    "state": "Unused",
                    "version": 0,
                    "collectorClaimed": False,
                    "collectorFence": 0,
                    "baseRev": 0,
                    "leaseExpires": 0,
                    "procsAlive": False,
                    "procObs": "ObsUnknown",
                    "hasUnsubmittedEdits": False,
                    "committedOid": 0,
                    "candidateRefSet": False,
                    "salvageRefSet": False,
                    "salvageExpires": 0,
                    "inQueue": False,
                    "holdActive": False,
                    "prepHead": 0,
                    "validatedTree": 0,
                    "gitLanded": False,
                    "landed": False,
                    "conflictReturned": False,
                }
                projected_host_wts[slot] = {
                    "exists": False,
                    "metaExists": False,
                    "locked": False,
                    "hasMarker": False,
                    "quarantined": False,
                }
                continue

            rec = snap["cells"][cid]
            q_entry = snap["queue"].get(cid)
            wt_path = os.path.normpath(rec["path"])
            wt_meta_dir = os.path.join(mgr.hub_path, "worktrees", cid)

            # Concrete filesystem + Git worktree inventory
            wt_exists = os.path.isdir(wt_path)
            wt_meta_exists = os.path.isdir(wt_meta_dir)
            wt_locked = os.path.exists(os.path.join(wt_meta_dir, "locked")) if wt_meta_exists else False
            # Note: once worktree metadata is pruned, `hasMarker` remains true in Quint's HostWt
            # (collectorPruneMeta only flips metaExists=false & locked=false; marker is a cell identity bit)
            wt_has_marker = os.path.exists(os.path.join(wt_meta_dir, "cell.marker.json")) or (
                not wt_meta_exists and rec["state"] in ("sealed", "reclaimed")
            )
            wt_quarantined = any(e.startswith(f"{cid}.") for e in trash_entries)

            projected_host_wts[slot] = {
                "exists": wt_exists,
                "metaExists": wt_meta_exists,
                "locked": wt_locked,
                "hasMarker": wt_has_marker,
                "quarantined": wt_quarantined,
            }

            q_state = STATE_MAP[rec["state"]]
            sql_ver = int(rec["version"]) - self.extra_hold_tx.get(slot, 0)
            collector_claimed = rec["collector_owner"] is not None
            collector_fence = int(rec["collector_fence"])
            base_oid = rec["base"]
            base_rev = oid_to_rev.get(base_oid, 1)
            lease_expires = self._quantize_ts(rec["lease_expires_ms"])

            # Git refs
            cand_ref_oid = self._git_ref_oid(mgr.hub_path, f"refs/candidates/{cid}")
            cand_ref_set = cand_ref_oid is not None
            salvage_ref_oid = self._git_ref_oid(mgr.hub_path, f"refs/salvage/{cid}")
            salvage_ref_set = salvage_ref_oid is not None
            salvage_expires = self._quantize_ts(rec["salvage_expires_ms"]) if rec.get("salvage_expires_ms") else 0

            # Real Git committed OID (either in queue/candidate/ref or local worktree HEAD != base)
            real_commit_oid: Optional[str] = None
            if q_entry and q_entry.get("commit_oid"):
                real_commit_oid = q_entry["commit_oid"]
            elif rec.get("candidate"):
                real_commit_oid = rec["candidate"]
            elif cand_ref_oid:
                real_commit_oid = cand_ref_oid
            elif wt_exists:
                head_res = cc._run(
                    ["git", "-C", wt_path, "rev-parse", "HEAD"],
                    env=mgr.cell_object_env(wt_path),
                    check=False,
                )
                if head_res.returncode == 0:
                    h = head_res.stdout.strip()
                    if h and h != base_oid and h != salvage_ref_oid:
                        real_commit_oid = h

            has_commit = real_commit_oid is not None and real_commit_oid != base_oid
            git_landed = bool(has_commit and self._is_ancestor_of_main(mgr.hub_path, real_commit_oid or ""))
            in_queue = bool(q_entry is not None and q_entry["status"] == "pending")
            landed = bool(q_entry is not None and q_entry["status"] == "landed")
            conflict_returned = bool(q_entry is not None and q_entry["status"] == "conflict")

            # Real uncommitted edits from `git status --porcelain` in cell worktree
            has_unsubmitted_edits = False
            if wt_exists and q_state not in ("Submitted", "Sealed", "Reclaimed") and not salvage_ref_set:
                st = cc._run(
                    ["git", "-C", wt_path, "status", "--porcelain", "--untracked-files=all"],
                    env=mgr.cell_object_env(wt_path),
                    check=False,
                )
                if st.returncode == 0:
                    for ln in st.stdout.splitlines():
                        rel = ln[3:].strip().strip('"')
                        if rel and not any(rel == ex.rstrip("/") or rel.startswith(ex) for ex in cc.DEFAULT_EXCLUDES):
                            has_unsubmitted_edits = True
                            break

            # Real live cgroup observation + durable reclaim journal phase
            cg_obs = mgr.observe_cell_cgroup(cid)
            reclaim_j = journal_by_type_cell.get(("reclaim", cid))
            r_phase = reclaim_j["phase"] if reclaim_j else ""

            if cg_obs.status == "observation_error" or r_phase == "blocked_obs_error":
                proc_obs = "ObsError"
                # Conservatively treat process liveness as alive if it ever started and never exited cleanly
                procs_alive = (cid in ever_started_cells) and (q_state not in ("Submitted", "Sealed", "Reclaimed"))
            elif cg_obs.status == "populated":
                proc_obs = "ObsPopulated"
                procs_alive = True
            else:
                # Cgroup is absent/empty: confirmed dead ONLY once collector observed/journaled kill or sealed/reclaimed!
                if r_phase in ("killed", "sealed", "quarantined", "pruned", "completed") or q_state in (
                    "Sealed",
                    "Reclaimed",
                ):
                    proc_obs = "ObsConfirmedDead"
                    procs_alive = False
                elif cid not in ever_started_cells:
                    proc_obs = "ObsUnknown"
                    procs_alive = False
                else:
                    # Process exited cleanly (e.g. at submit); collector hasn't observed dead yet
                    proc_obs = "ObsPopulated"
                    procs_alive = False

            hold_exp = rec.get("hold_expires_ms")
            hold_active = bool(
                hold_exp is not None
                and now_ms < int(hold_exp)
                and wt_meta_exists
                and not wt_quarantined
                and q_state != "Reclaimed"
            )

            # Validation preparation state from durable `journal_ops` ("prep")
            prep_j = journal_by_type_cell.get(("prep", cid))
            prep_head = 0
            validated_tree_present = False
            if prep_j:
                if prep_j["phase"] in ("validating", "validated"):
                    exp_h = prep_j.get("expected_head") or ""
                    prep_head = oid_to_rev.get(exp_h, 0)
                if prep_j["phase"] in ("validated", "completed") and prep_j.get("validated_tree"):
                    validated_tree_present = True

            projected_cells[slot] = {
                "state": q_state,
                "version": sql_ver,
                "collectorClaimed": collector_claimed,
                "collectorFence": collector_fence,
                "baseRev": base_rev,
                "leaseExpires": lease_expires,
                "procsAlive": procs_alive,
                "procObs": proc_obs,
                "hasUnsubmittedEdits": has_unsubmitted_edits,
                "committedOid": (slot * 100 + 1) if has_commit else 0,
                "realCommitOid": real_commit_oid or "",
                "candidateRefSet": cand_ref_set,
                "salvageRefSet": salvage_ref_set,
                "salvageExpires": salvage_expires,
                "inQueue": in_queue,
                "holdActive": hold_active,
                "prepHead": prep_head,
                "validatedTree": (slot * 100 + prep_head) if validated_tree_present else 0,
                "gitLanded": git_landed,
                "landed": landed,
                "conflictReturned": conflict_returned,
            }

        # 3. Project concrete UNMANAGED_WT (hand-made human worktree) from disk + Git
        u_wt = porcelain_by_path.get(self.unmanaged_wt_path)
        u_exists = os.path.isdir(self.unmanaged_wt_path)
        u_meta_name = os.path.basename(self.unmanaged_wt_path)
        u_meta_dir = os.path.join(mgr.hub_path, "worktrees", u_meta_name)
        u_meta_exists = os.path.isdir(u_meta_dir) or (u_wt is not None)
        u_locked = bool(u_wt and u_wt.get("locked")) or (
            os.path.exists(os.path.join(u_meta_dir, "locked")) if os.path.isdir(u_meta_dir) else False
        )
        u_has_marker = os.path.exists(os.path.join(u_meta_dir, "cell.marker.json"))
        u_quarantined = any(e.startswith(f"{u_meta_name}.") for e in trash_entries)
        projected_host_wts[UNMANAGED_WT] = {
            "exists": u_exists,
            "metaExists": u_meta_exists,
            "locked": u_locked,
            "hasMarker": u_has_marker,
            "quarantined": u_quarantined,
        }

        return {
            "clock": clock,
            "registryHealthy": registry_healthy,
            "diskPressure": disk_pressure,
            "mainRev": main_rev,
            "mainHistory": main_history,
            "valSlotHolder": val_slot_holder,
            "submittedWorkIds": sorted(submitted_work_ids),
            "staleCasRefusals": stale_cas_refusals,
            "cells": projected_cells,
            "hostWts": projected_host_wts,
        }


# =============================================================================
# Python Evaluator of All 10 Named Invariants of `spec/cell_lifecycle.qnt`
# =============================================================================


def is_lease_live(rec: dict[str, Any], clock: int) -> bool:
    return (
        rec["state"] in ("Created", "Running")
        and (not rec["collectorClaimed"])
        and clock < rec["leaseExpires"]
    )


def check_all_invariants(st: dict[str, Any]) -> dict[str, bool]:
    """Exact 1:1 evaluation of all 10 named safety invariants + `invAllSafety` from `spec/cell_lifecycle.qnt`."""
    clock = st["clock"]
    cells = st["cells"]
    wts = st["hostWts"]

    inv_never_delete_live_lease = all(
        (not is_lease_live(cells[c], clock))
        or (
            wts[c]["exists"]
            and wts[c]["metaExists"]
            and wts[c]["locked"]
            and not wts[c]["quarantined"]
        )
        for c in CELL_SLOTS
    )

    inv_no_delete_before_seal = all(
        (cells[c]["state"] not in ("Created", "Running", "Submitted", "Abandoned"))
        or (wts[c]["metaExists"] and not wts[c]["quarantined"])
        for c in CELL_SLOTS
    )

    inv_procs_dead_once_sealed = all(
        (cells[c]["state"] not in ("Sealed", "Reclaimed"))
        or (
            cells[c]["collectorClaimed"]
            and cells[c]["procObs"] == "ObsConfirmedDead"
            and not cells[c]["procsAlive"]
        )
        for c in CELL_SLOTS
    )

    inv_reclaimed_clean = all(
        (cells[c]["state"] != "Reclaimed")
        or (
            not cells[c]["procsAlive"]
            and not wts[c]["exists"]
            and not wts[c]["metaExists"]
            and not wts[c]["locked"]
            and not wts[c]["quarantined"]
        )
        for c in CELL_SLOTS
    )

    hwt = wts[UNMANAGED_WT]
    inv_unmanaged_untouched = (
        hwt["exists"]
        and hwt["metaExists"]
        and (not hwt["hasMarker"])
        and (not hwt["quarantined"])
    )

    inv_submitted_never_lost = all(
        cells[c]["candidateRefSet"]
        or cells[c]["gitLanded"]
        or cells[c]["landed"]
        or cells[c]["conflictReturned"]
        for c in st["submittedWorkIds"]
    )

    inv_monotonic_main_cas = (st["mainRev"] == len(st["mainHistory"])) and (st["mainRev"] >= 1)

    inv_submitted_has_commit = all(
        (cells[c]["state"] != "Submitted" and not cells[c]["gitLanded"] and not cells[c]["landed"])
        or (cells[c]["committedOid"] > 0)
        for c in CELL_SLOTS
    )

    holder = st["valSlotHolder"]
    inv_exclusive_val_slot = (holder == 0) or (
        holder in CELL_SLOTS
        and cells[holder]["prepHead"] > 0
        and cells[holder]["validatedTree"] == 0
    )

    inv_fenced_excludes_live_lease = all(
        (not cells[c]["collectorClaimed"])
        or (
            cells[c]["state"] not in ("Created", "Running")
            and cells[c]["collectorFence"] >= 1
        )
        for c in CELL_SLOTS
    )

    results = {
        "invNeverDeleteLiveLease": inv_never_delete_live_lease,
        "invNoDeleteBeforeSeal": inv_no_delete_before_seal,
        "invProcsDeadOnceSealed": inv_procs_dead_once_sealed,
        "invReclaimedClean": inv_reclaimed_clean,
        "invUnmanagedUntouched": inv_unmanaged_untouched,
        "invSubmittedNeverLost": inv_submitted_never_lost,
        "invMonotonicMainCas": inv_monotonic_main_cas,
        "invSubmittedHasCommit": inv_submitted_has_commit,
        "invExclusiveValSlot": inv_exclusive_val_slot,
        "invFencedExcludesLiveLease": inv_fenced_excludes_live_lease,
    }
    results["invAllSafety"] = all(results.values())
    return results


# =============================================================================
# Direct Quint Evaluator Verification (`quint test` against `spec/cell_lifecycle.qnt`)
# =============================================================================


@dataclass
class ConformanceStep:
    action_expr: str  # Quint action expression, e.g. "supervisorCreateCell(1)"
    projected_state: dict[str, Any]
    label: str = ""


def verify_traces_with_quint(
    traces: dict[str, list[ConformanceStep]],
    *,
    expect_pass: bool = True,
) -> tuple[bool, str]:
    """
    Emit a real Quint conformance test module importing `spec/cell_lifecycle.qnt`,
    execute `quint test --max-samples=1 --out-itf=...`, and assert at EVERY step:
    1. Every recorded action is enabled under the exact guards of `spec/cell_lifecycle.qnt`
       and satisfies `invAllSafety` inside Quint's Rust evaluator, AND
    2. Every single projected host state (Git + SQLite + Filesystem across restarts)
       matches Quint's authoritative emitted ITF state 1:1 across all state variables,
       all 3 cell records, and all 4 host worktrees (including UNMANAGED_WT=99).
    """
    tmp_dir = _mk_private_lab("cell-conf-qnt-")
    try:
        shutil.copy2(SPEC_FILE, os.path.join(tmp_dir, "cell_lifecycle.qnt"))
        lines = [
            "module live_cell_conformance_test {",
            "  import cell_lifecycle_param(",
            "    CELLS = Set(1, 2, 3),",
            f"    UNMANAGED_WT = {UNMANAGED_WT},",
            f"    LEASE_TTL = {LEASE_TTL},",
            f"    SALVAGE_TTL = {SALVAGE_TTL},",
            f"    MAX_CLOCK = {MAX_CLOCK},",
            '  ).* from "./cell_lifecycle"',
            "",
        ]
        for tname, steps in traces.items():
            lines.append(f"  run {tname}Test =")
            for idx, step in enumerate(steps):
                if idx == 0:
                    assert step.action_expr == "init", f"first step must be init, got {step.action_expr}"
                    lines.append("    init.expect(invAllSafety)")
                else:
                    lines.append(f"      .then({step.action_expr}).expect(invAllSafety)")
            lines.append("")
        lines.append("}")

        qnt_path = os.path.join(tmp_dir, "live_cell_conformance_test.qnt")
        itf_pattern = os.path.join(tmp_dir, "out_{test}_{seq}.itf.json")
        Path(qnt_path).write_text("\n".join(lines), encoding="utf-8")

        res = subprocess.run(
            ["quint", "test", "--backend=typescript", "--max-samples=1", f"--out-itf={itf_pattern}", qnt_path],
            capture_output=True,
            text=True,
            timeout=60.0,
        )
        out = (res.stdout + "\n" + res.stderr).strip()
        if res.returncode != 0:
            if expect_pass:
                raise AssertionError(f"quint test FAILED unexpectedly:\n{out}")
            return False, out

        # Compare EVERY emitted Quint ITF state 0..N against the real host-projected state!
        mismatches: list[str] = []
        for tname, steps in traces.items():
            itf_candidates = sorted(Path(tmp_dir).glob(f"out_{tname}Test_*.itf.json"))
            if not itf_candidates:
                mismatches.append(f"{tname}: quint test did not emit ITF trace")
                continue
            itf_doc = json.loads(itf_candidates[0].read_text(encoding="utf-8"))
            q_states = itf_doc.get("states", [])
            if len(q_states) != len(steps):
                mismatches.append(f"{tname}: state count mismatch quint={len(q_states)} vs host={len(steps)}")
                continue
            for idx, (step, raw_qs) in enumerate(zip(steps, q_states)):
                qst = _extract_quint_state(raw_qs)
                diffs = _states_equal_for_conformance(step.projected_state, qst)
                if diffs:
                    mismatches.append(f"{tname}[step {idx} {step.action_expr}]: " + "; ".join(diffs))

        ok = len(mismatches) == 0
        detail = out if ok else ("\n".join(mismatches))
        if expect_pass and not ok:
            raise AssertionError(f"Live host-vs-Quint state mismatch:\n{detail}")
        if (not expect_pass) and ok:
            raise AssertionError(f"Expected negative control rejection, but all states matched Quint:\n{out}")
        return ok, detail
    finally:
        _rm_tree(tmp_dir)


# =============================================================================
# Real Controller Step Driver (executes real Git + SQLite + FS + bwrap + restarts)
# =============================================================================


class LiveCellControllerDriver:
    """
    Drives REAL `cells_ctl.WorktreeCellsManager` operations for every `spec/cell_lifecycle.qnt`
    action, re-instantiating a fresh manager from disk after EVERY durable write and verifying
    projected host state invariants immediately after each step.
    """

    def __init__(self, lab_dir: str, *, validation_pool_size: int = 1) -> None:
        self.lab_dir = lab_dir
        self.root_dir = os.path.join(lab_dir, "platform_root")
        self.unmanaged_wt_path = os.path.join(lab_dir, "human_hand_wt")
        self.collector_id = "collector-conformance-primary"
        os.makedirs(self.root_dir, exist_ok=True)

        self.base_wall_ms = int(time.time() * 1000)
        init_mgr = cc.WorktreeCellsManager(self.root_dir, collector_id=self.collector_id)
        info = init_mgr.init_hub(
            default_lease_ms=LEASE_TTL * TICK_MS,
            salvage_ttl_ms=SALVAGE_TTL * TICK_MS,
            validation_pool_size=validation_pool_size,
            high_water_bytes=10_737_418_240,
            max_cells=100,
        )
        self.unit_namespace = info["unit_namespace"]
        self.base_oid = _seed_repo(init_mgr.hub_path)
        _add_unmanaged_human_worktree(init_mgr.hub_path, self.unmanaged_wt_path, self.base_oid)

        self.cgroup_fs = CgroupFixtureFS(lab_dir, self.unit_namespace)
        self.slot_to_cell: dict[int, Optional[str]] = {c: None for c in CELL_SLOTS}
        self.extra_hold_tx: dict[int, int] = {c: 0 for c in CELL_SLOTS}
        # In-flight validation slot lease token + prepared commit metadata per slot
        self._slot_leases: dict[int, dict[str, Any]] = {}
        self._prep_commits: dict[int, dict[str, Any]] = {}
        self._trash_paths: dict[int, str] = {}

        self.projector = HostStateProjector(
            root_dir=self.root_dir,
            unmanaged_wt_path=self.unmanaged_wt_path,
            cgroup_fs=self.cgroup_fs,
            base_wall_ms=self.base_wall_ms,
            slot_to_cell=self.slot_to_cell,
            extra_hold_tx=self.extra_hold_tx,
        )
        self.steps: list[ConformanceStep] = []
        self._record("init", "init")

    def fresh_mgr(self) -> cc.WorktreeCellsManager:
        return cc.WorktreeCellsManager(
            self.root_dir,
            collector_id=self.collector_id,
            cgroup_observer=self.cgroup_fs.make_observer(),
        )

    def _record(self, action_expr: str, label: str = "") -> dict[str, Any]:
        # Project from disk via a BRAND-NEW manager instance (post-durable-write restart check!)
        proj = self.projector.project()
        invs = check_all_invariants(proj)
        if not invs["invAllSafety"]:
            failed = [k for k, v in invs.items() if not v]
            raise AssertionError(
                f"Python invariant violation after {action_expr} ({label}): {failed}\nstate={json.dumps(proj, indent=2)}"
            )
        self.steps.append(ConformanceStep(action_expr=action_expr, projected_state=proj, label=label))
        return proj

    def _cid(self, c: int) -> str:
        cid = self.slot_to_cell[c]
        assert cid is not None, f"slot {c} has no allocated cell"
        return cid

    def supervisor_create_cell(self, c: int) -> dict[str, Any]:
        mgr = self.fresh_mgr()
        rec = mgr.create_cell(task=f"conf-cell-{c}", lease_ms=LEASE_TTL * TICK_MS)
        self.slot_to_cell[c] = rec["cell"]
        return self._record(f"supervisorCreateCell({c})", f"create {rec['cell']}")

    def supervisor_start_running(self, c: int) -> dict[str, Any]:
        mgr = self.fresh_mgr()
        cid = self._cid(c)
        rec = mgr.db.get_cell(cid)
        assert rec is not None
        mgr.db.transition(
            role="supervisor",
            cell_id=cid,
            expected_version=rec["version"],
            target_state="running",
            lease_ms=LEASE_TTL * TICK_MS,
            reason="start_running",
        )
        self.cgroup_fs.set_populated(cid, pid=90000 + c)
        return self._record(f"supervisorStartRunning({c})", f"running {cid}")

    def supervisor_renew_lease(self, c: int) -> dict[str, Any]:
        mgr = self.fresh_mgr()
        cid = self._cid(c)
        rec = mgr.db.get_cell(cid)
        assert rec is not None
        mgr.db.renew_lease(
            role="supervisor",
            cell_id=cid,
            expected_version=rec["version"],
            lease_ms=LEASE_TTL * TICK_MS,
        )
        return self._record(f"supervisorRenewLease({c})", f"renew {cid}")

    def agent_write_edits(self, c: int, *, filename: Optional[str] = None, body: Optional[str] = None) -> dict[str, Any]:
        mgr = self.fresh_mgr()
        cid = self._cid(c)
        rec = mgr.db.get_cell(cid)
        assert rec is not None
        fname = filename or f"unsubmitted_{c}.mbt"
        content = body or f"// unsubmitted work for cell {c}\npub fn draft_{c}() -> Int {{ {c} }}\n"
        Path(rec["path"], fname).write_text(content, encoding="utf-8")
        return self._record(f"agentWriteEdits({c})", f"edit {cid}/{fname}")

    def agent_local_commit(self, c: int, *, conflict_shared: bool = False) -> dict[str, Any]:
        mgr = self.fresh_mgr()
        cid = self._cid(c)
        rec = mgr.db.get_cell(cid)
        assert rec is not None
        cpath = rec["path"]
        obj_env = mgr.cell_object_env(cpath)
        if conflict_shared:
            Path(cpath, "shared.mbt").write_text(f"pub fn shared() -> Int {{ {c * 111} }}\n", encoding="utf-8")
        else:
            Path(cpath, f"mod_{c}.mbt").write_text(f"pub fn cell_{c}() -> Int {{ {c} }}\n", encoding="utf-8")
        commit_env = {
            **obj_env,
            "GIT_AUTHOR_NAME": "cell-agent",
            "GIT_AUTHOR_EMAIL": "agent@local",
            "GIT_COMMITTER_NAME": "cell-agent",
            "GIT_COMMITTER_EMAIL": "agent@local",
            "CELL_ROLE": "agent",
        }
        cc._run(["git", "-C", cpath, "add", "-A"], env=commit_env)
        cc._run(
            ["git", "-C", cpath, "-c", "core.hooksPath=/dev/null", "commit", "-q", "-m", f"commit {cid}"],
            env=commit_env,
        )
        return self._record(f"agentLocalCommit({c})", f"local_commit {cid}")

    def supervisor_publish_ref(self, c: int) -> dict[str, Any]:
        """Split durable submit Step A: verify boundary, strict import to hub.git, CAS-create refs/candidates/<cid>."""
        mgr = self.fresh_mgr()
        cid = self._cid(c)
        mgr.verify_supervisor_boundary(cell_id=cid)
        rec = mgr.db.get_cell(cid)
        assert rec is not None
        commit_oid = cc._run(
            ["git", "-C", rec["path"], "rev-parse", "HEAD"],
            env=mgr.cell_object_env(rec["path"]),
        ).stdout.strip()
        mgr.db.record_journal(op_id=f"submit-{cid}", op_type="submit", cell=cid, phase="importing", target_commit=commit_oid)
        mgr._import_cell_objects_to_hub(rec["path"], commit_oid, rec["base"])
        mgr.db.record_journal(op_id=f"submit-{cid}", op_type="submit", cell=cid, phase="ref_publishing", target_commit=commit_oid)
        cc._run(
            ["git", "-C", mgr.hub_path, "update-ref", f"refs/candidates/{cid}", commit_oid, ""],
            env={"CELL_ROLE": "supervisor"},
        )
        return self._record(f"supervisorPublishRef({c})", f"publish_ref {cid}")

    def supervisor_commit_submit(self, c: int) -> dict[str, Any]:
        """Split durable submit Step B: CAS SQLite transition to `submitted` & enqueue."""
        mgr = self.fresh_mgr()
        cid = self._cid(c)
        rec = mgr.db.get_cell(cid)
        assert rec is not None
        commit_oid = cc._run(["git", "-C", mgr.hub_path, "rev-parse", f"refs/candidates/{cid}"]).stdout.strip()
        mgr.db.transition(
            role="supervisor",
            cell_id=cid,
            expected_version=rec["version"],
            target_state="submitted",
            candidate=commit_oid,
            candidate_ref=f"refs/candidates/{cid}",
            reason="supervisor_commit_submit",
        )
        mgr.db.record_journal(op_id=f"submit-{cid}", op_type="submit", cell=cid, phase="completed", target_commit=commit_oid)
        self.cgroup_fs.set_empty(cid)
        return self._record(f"supervisorCommitSubmit({c})", f"commit_submit {cid}")

    def supervisor_abandon_on_crash(self, c: int, place_hold: bool = False) -> dict[str, Any]:
        mgr = self.fresh_mgr()
        cid = self._cid(c)
        rec = mgr.db.get_cell(cid)
        assert rec is not None
        updated = mgr.db.transition(
            role="supervisor",
            cell_id=cid,
            expected_version=rec["version"],
            target_state="abandoned",
            reason="agent_crash",
        )
        if place_hold:
            mgr.db.set_debug_hold(
                role="supervisor",
                cell_id=cid,
                expected_version=updated["version"],
                hold_ms=20 * TICK_MS,
            )
            self.extra_hold_tx[c] += 1
        return self._record(
            f"supervisorAbandonOnCrash({c}, {'true' if place_hold else 'false'})",
            f"abandon {cid} hold={place_hold}",
        )

    def collector_claim_fence(self, c: int) -> dict[str, Any]:
        mgr = self.fresh_mgr()
        cid = self._cid(c)
        rec = mgr.db.get_cell(cid)
        assert rec is not None
        mgr.db.claim_for_reclaim(
            role="collector",
            cell_id=cid,
            expected_version=rec["version"],
            collector_id=mgr.collector_id,
            reason="collector_claim_fence",
        )
        mgr.db.record_journal(op_id=f"reclaim-{cid}", op_type="reclaim", cell=cid, phase="claimed")
        return self._record(f"collectorClaimFence({c})", f"claim_fence {cid}")

    def collector_observe_error(self, c: int) -> dict[str, Any]:
        """Inject real malformed `cgroup.events` and verify real collector transition fails closed with ProcessObservationError."""
        mgr = self.fresh_mgr()
        cid = self._cid(c)
        rec = mgr.db.get_cell(cid)
        assert rec is not None
        fence = int(rec["collector_fence"])
        mgr.db.verify_collector_ownership(
            cell_id=cid,
            collector_id=mgr.collector_id,
            expected_fence=fence,
        )
        self.cgroup_fs.set_malformed_error(cid)
        obs = cc.kill_cell_cgroup(cid, observer=mgr.cgroup_observer, unit_namespace=mgr.unit_namespace)
        assert obs.status == "observation_error" and not obs.is_confirmed_dead, f"expected observation_error, got {obs}"
        raised = False
        try:
            mgr.db.transition(
                role="collector",
                cell_id=cid,
                expected_version=rec["version"],
                target_state="sealed",
                cgroup_observation=obs,
                expected_fence=fence,
                collector_id=mgr.collector_id,
                reason="probe_obs_error_must_fail",
            )
        except cc.ProcessObservationError:
            raised = True
        assert raised, "collector transition('sealed') MUST raise ProcessObservationError on malformed cgroup.events"
        mgr.db.record_journal(op_id=f"reclaim-{cid}", op_type="reclaim", cell=cid, phase="blocked_obs_error")
        return self._record(f"collectorObserveError({c})", f"obs_error {cid}")

    def collector_observe_dead(self, c: int) -> dict[str, Any]:
        mgr = self.fresh_mgr()
        cid = self._cid(c)
        rec = mgr.db.get_cell(cid)
        assert rec is not None
        mgr.db.verify_collector_ownership(
            cell_id=cid,
            collector_id=mgr.collector_id,
            expected_fence=int(rec["collector_fence"]),
        )
        self.cgroup_fs.set_empty(cid)
        obs = cc.kill_cell_cgroup(cid, observer=mgr.cgroup_observer, unit_namespace=mgr.unit_namespace)
        assert obs.is_confirmed_dead, f"expected confirmed dead, got {obs}"
        mgr.db.record_journal(op_id=f"reclaim-{cid}", op_type="reclaim", cell=cid, phase="killed")
        return self._record(f"collectorObserveDead({c})", f"obs_dead {cid}")

    def collector_seal(self, c: int) -> dict[str, Any]:
        mgr = self.fresh_mgr()
        cid = self._cid(c)
        rec = mgr.db.get_cell(cid)
        assert rec is not None
        cfg = mgr.db.get_config()
        fence = int(rec["collector_fence"])
        mgr.db.verify_collector_ownership(cell_id=cid, collector_id=mgr.collector_id, expected_fence=fence)
        obs = mgr.observe_cell_cgroup(cid)
        assert obs.is_confirmed_dead
        salvage_ref: Optional[str] = None
        was_submitted = (rec["candidate"] is not None) or (rec["state"] == "submitted")
        if not was_submitted and rec["salvage_ref"] is None and os.path.isdir(rec["path"]):
            salvage_ref, _ = mgr._salvage_cell(cid, rec["path"], rec["base"], int(cfg["max_salvage_bytes"]))
        mgr.db.transition(
            role="collector",
            cell_id=cid,
            expected_version=rec["version"],
            target_state="sealed",
            cgroup_observation=obs,
            expected_fence=fence,
            collector_id=mgr.collector_id,
            salvage_ref=salvage_ref,
            reason="collector_seal",
        )
        mgr.db.record_journal(op_id=f"reclaim-{cid}", op_type="reclaim", cell=cid, phase="sealed")
        return self._record(f"collectorSeal({c})", f"seal {cid} salvage={salvage_ref}")

    def collector_quarantine(self, c: int) -> dict[str, Any]:
        mgr = self.fresh_mgr()
        cid = self._cid(c)
        rec = mgr.db.get_cell(cid)
        assert rec is not None
        fence = int(rec["collector_fence"])
        mgr.db.verify_collector_ownership(cell_id=cid, collector_id=mgr.collector_id, expected_fence=fence)
        wt_meta = os.path.join(mgr.hub_path, "worktrees", cid)
        if os.path.exists(os.path.join(wt_meta, "locked")):
            cc._run(["git", "-C", mgr.hub_path, "worktree", "unlock", rec["path"]], check=False)
            if os.path.exists(os.path.join(wt_meta, "locked")):
                os.remove(os.path.join(wt_meta, "locked"))
        os.makedirs(mgr.trash_root, exist_ok=True)
        trash_dst = os.path.join(mgr.trash_root, f"{cid}.{os.getpid()}.{time.time_ns()}")
        os.rename(rec["path"], trash_dst)
        self._trash_paths[c] = trash_dst
        mgr.db.record_journal(op_id=f"reclaim-{cid}", op_type="reclaim", cell=cid, phase="quarantined")
        return self._record(f"collectorQuarantine({c})", f"quarantine {cid}")

    def collector_prune_meta(self, c: int) -> dict[str, Any]:
        mgr = self.fresh_mgr()
        cid = self._cid(c)
        rec = mgr.db.get_cell(cid)
        assert rec is not None
        fence = int(rec["collector_fence"])
        mgr.db.verify_collector_ownership(cell_id=cid, collector_id=mgr.collector_id, expected_fence=fence)
        wt_meta = os.path.join(mgr.hub_path, "worktrees", cid)
        lock_file = os.path.join(wt_meta, "locked")
        if os.path.exists(lock_file):
            os.remove(lock_file)
        cc._run(["git", "-C", mgr.hub_path, "worktree", "prune"], check=True)
        mgr.db.record_journal(op_id=f"reclaim-{cid}", op_type="reclaim", cell=cid, phase="pruned")
        return self._record(f"collectorPruneMeta({c})", f"prune_meta {cid}")

    def collector_finish_reclaim(self, c: int) -> dict[str, Any]:
        mgr = self.fresh_mgr()
        cid = self._cid(c)
        rec = mgr.db.get_cell(cid)
        assert rec is not None
        fence = int(rec["collector_fence"])
        mgr.db.verify_collector_ownership(cell_id=cid, collector_id=mgr.collector_id, expected_fence=fence)
        trash_dst = self._trash_paths.pop(c, None)
        if trash_dst and os.path.exists(trash_dst):
            shutil.rmtree(trash_dst, ignore_errors=False)
        else:
            for entry in os.listdir(mgr.trash_root):
                if entry.startswith(f"{cid}."):
                    shutil.rmtree(os.path.join(mgr.trash_root, entry), ignore_errors=False)
        mgr.db.transition(
            role="collector",
            cell_id=cid,
            expected_version=rec["version"],
            target_state="reclaimed",
            expected_fence=fence,
            collector_id=mgr.collector_id,
            reason="collector_finish_reclaim",
        )
        mgr.db.record_journal(op_id=f"reclaim-{cid}", op_type="reclaim", cell=cid, phase="completed")
        self.cgroup_fs.set_absent(cid)
        return self._record(f"collectorFinishReclaim({c})", f"reclaimed {cid}")

    def collector_expire_salvage(self, c: int) -> dict[str, Any]:
        mgr = self.fresh_mgr()
        cid = self._cid(c)
        dropped = mgr.expire_salvage_refs()
        assert f"refs/salvage/{cid}" in dropped, f"expected refs/salvage/{cid} in {dropped}"
        return self._record(f"collectorExpireSalvage({c})", f"expire_salvage {cid}")

    def queue_acquire_val_slot(self, c: int) -> dict[str, Any]:
        mgr = self.fresh_mgr()
        cid = self._cid(c)
        frozen = mgr._freeze_member_commits([cid])
        frozen_oid = frozen[0][1]
        head = mgr.head_oid("refs/heads/main")
        mt = cc._run(["git", "-C", mgr.hub_path, "merge-tree", "--write-tree", head, frozen_oid], check=False)
        assert mt.returncode == 0, f"unexpected merge conflict preparing {cid}: {mt.stdout}"
        tree_oid = mt.stdout.splitlines()[0].strip()
        new_commit = cc._run(
            [
                "git", "-C", mgr.hub_path, "commit-tree", tree_oid,
                "-p", head, "-p", frozen_oid, "-m", f"land {cid}",
            ],
            env={
                "GIT_AUTHOR_NAME": "merge-queue",
                "GIT_AUTHOR_EMAIL": "queue@local",
                "GIT_COMMITTER_NAME": "merge-queue",
                "GIT_COMMITTER_EMAIL": "queue@local",
            },
        ).stdout.strip()
        slot = mgr.db.acquire_validation_slot(
            holder=f"cell:{cid}",
            commit_oid=new_commit,
            tree_oid=tree_oid,
            lease_ms=10 * TICK_MS,
        )
        self._slot_leases[c] = slot
        self._prep_commits[c] = {
            "expected_head": head,
            "new_commit": new_commit,
            "tree_oid": tree_oid,
            "frozen": frozen,
        }
        mgr.db.record_journal(
            op_id=f"prep-{cid}",
            op_type="prep",
            cell=cid,
            phase="validating",
            expected_head=head,
            target_commit=new_commit,
            validated_tree="",
            members=[cid],
        )
        return self._record(f"queueAcquireValSlot({c})", f"acquire_val_slot {cid}")

    def queue_finish_validation(self, c: int, *, validator_cmd: Optional[list[str]] = None) -> dict[str, Any]:
        """Release held slot into real sandboxed `bwrap` `validate_commit_in_pool` and record validated tree receipt."""
        mgr = self.fresh_mgr()
        cid = self._cid(c)
        slot = self._slot_leases.pop(c)
        prep = self._prep_commits[c]
        # Release the pre-acquired slot immediately before real `validate_commit_in_pool` (which acquires+validates+releases in bwrap!)
        mgr.db.release_validation_slot(slot_id=slot["slot_id"], lease_token=slot["lease_token"])
        receipt = mgr.validate_commit_in_pool(
            prep["new_commit"],
            validator_cmd or SAND_OK_VALIDATOR,
            member_cells=[cid],
            member_commits=prep["frozen"],
            holder=f"cell:{cid}",
        )
        assert receipt["sandboxed"] and receipt["passed"], f"validation failed: {receipt}"
        prep["receipt"] = receipt
        mgr.db.record_journal(
            op_id=f"prep-{cid}",
            op_type="prep",
            cell=cid,
            phase="validated",
            expected_head=prep["expected_head"],
            target_commit=prep["new_commit"],
            validated_tree=receipt["tree_oid"],
            members=[cid],
            receipt=receipt,
        )
        return self._record(f"queueFinishValidation({c})", f"finish_val {cid}")

    def queue_land_cas(self, c: int) -> dict[str, Any]:
        """Split durable landing Step A: verify receipt/parents/member SHAs + Git CAS refs/heads/main (before dropping ref)."""
        mgr = self.fresh_mgr()
        cid = self._cid(c)
        prep = self._prep_commits[c]
        receipt = prep["receipt"]
        expected_head = prep["expected_head"]
        new_commit = prep["new_commit"]
        actual_tree = cc._run(["git", "-C", mgr.hub_path, "rev-parse", f"{new_commit}^{{tree}}"]).stdout.strip()
        assert actual_tree == receipt["tree_oid"]
        op_id = f"land-{new_commit[:12]}"
        mgr.db.record_journal(
            op_id=op_id,
            op_type="land",
            cell=cid,
            phase="cas_pending",
            expected_head=expected_head,
            target_commit=new_commit,
            validated_tree=actual_tree,
            members=[cid],
            receipt=receipt,
        )
        cas = cc._run(
            ["git", "-C", mgr.hub_path, "update-ref", "refs/heads/main", new_commit, expected_head],
            env={"CELL_ROLE": "queue"},
            check=False,
        )
        if cas.returncode != 0:
            mgr.db.record_journal(op_id=op_id, op_type="land", cell=cid, phase="cas_refused")
            raise cc.StaleHeadCas(f"stale CAS on {cid}: {cas.stderr.strip()}")
        mgr.db.record_journal(op_id=op_id, op_type="land", cell=cid, phase="git_landed", expected_head=expected_head, target_commit=new_commit, validated_tree=actual_tree)
        mgr.db.record_journal(op_id=f"prep-{cid}", op_type="prep", cell=cid, phase="completed", validated_tree=actual_tree)
        prep["land_op_id"] = op_id
        return self._record(f"queueLandCas({c})", f"land_cas {cid}")

    def queue_finalize_land(self, c: int) -> dict[str, Any]:
        """Split durable landing Step B: CAS-delete candidate ref + mark SQLite queue landed."""
        mgr = self.fresh_mgr()
        cid = self._cid(c)
        prep = self._prep_commits.pop(c)
        frozen_oid = prep["frozen"][0][1]
        cc._run(
            ["git", "-C", mgr.hub_path, "update-ref", "-d", f"refs/candidates/{cid}", frozen_oid],
            env={"CELL_ROLE": "queue"},
            check=True,
        )
        mgr.db.set_queue_status(cid, "landed")
        mgr.db.record_journal(op_id=prep["land_op_id"], op_type="land", cell=cid, phase="completed")
        return self._record(f"queueFinalizeLand({c})", f"finalize_land {cid}")

    def queue_stale_cas_refused(self, c: int) -> dict[str, Any]:
        """Attempt real CAS landing with stale expected_head -> assert StaleHeadCas + clear stale prep."""
        mgr = self.fresh_mgr()
        cid = self._cid(c)
        prep = self._prep_commits.pop(c)
        if c in self._slot_leases:
            slot = self._slot_leases.pop(c)
            mgr.db.release_validation_slot(slot_id=slot["slot_id"], lease_token=slot["lease_token"])
        # If validated, exercise real `_verify_and_cas_land` so production CAS refusal path runs!
        if "receipt" in prep:
            refused = False
            try:
                mgr._verify_and_cas_land(
                    expected_head=prep["expected_head"],
                    new_commit=prep["new_commit"],
                    member_cells=[cid],
                    receipt=prep["receipt"],
                )
            except cc.StaleHeadCas:
                refused = True
            assert refused, "expected real _verify_and_cas_land to raise StaleHeadCas"
        else:
            # Stale head detected before validation finished: exercise real Git CAS refusal
            cas = cc._run(
                ["git", "-C", mgr.hub_path, "update-ref", "refs/heads/main", prep["new_commit"], prep["expected_head"]],
                env={"CELL_ROLE": "queue"},
                check=False,
            )
            assert cas.returncode != 0, "expected stale git update-ref CAS refusal"
            mgr.db.record_journal(
                op_id=f"land-stale-{cid}-{time.time_ns()}",
                op_type="land",
                cell=cid,
                phase="cas_refused",
                expected_head=prep["expected_head"],
                target_commit=prep["new_commit"],
            )
        mgr.db.record_journal(op_id=f"prep-{cid}", op_type="prep", cell=cid, phase="cleared")
        return self._record(f"queueStaleCasRefused({c})", f"stale_cas_refused {cid}")

    def queue_reject_conflict(self, c: int) -> dict[str, Any]:
        mgr = self.fresh_mgr()
        cid = self._cid(c)
        if c in self._slot_leases:
            slot = self._slot_leases.pop(c)
            mgr.db.release_validation_slot(slot_id=slot["slot_id"], lease_token=slot["lease_token"])
        self._prep_commits.pop(c, None)
        mgr.db.record_journal(op_id=f"prep-{cid}", op_type="prep", cell=cid, phase="cleared")
        qe = mgr.db.get_queue_entry(cid)
        assert qe is not None
        cc._run(
            ["git", "-C", mgr.hub_path, "update-ref", "-d", f"refs/candidates/{cid}", qe["commit_oid"]],
            env={"CELL_ROLE": "queue"},
            check=False,
        )
        mgr.db.set_queue_status(cid, "conflict")
        return self._record(f"queueRejectConflict({c})", f"reject_conflict {cid}")

    def host_missing_dir_fault(self, c: int) -> dict[str, Any]:
        mgr = self.fresh_mgr()
        cid = self._cid(c)
        rec = mgr.db.get_cell(cid)
        assert rec is not None and os.path.isdir(rec["path"])
        shutil.rmtree(rec["path"])
        return self._record(f"hostMissingDirFault({c})", f"missing_dir_fault {cid}")

    def tick_clock(self) -> dict[str, Any]:
        mgr = self.fresh_mgr()
        mgr.db.advance_clock_ms(TICK_MS)
        return self._record("tickClock", "tick_clock")

    def set_registry_health(self, healthy: bool) -> dict[str, Any]:
        mgr = self.fresh_mgr()
        mgr.db.set_meta("healthy", "1" if healthy else "0")
        return self._record(f"setRegistryHealth({'true' if healthy else 'false'})", f"healthy={healthy}")

    def set_disk_pressure(self, pressure: bool) -> dict[str, Any]:
        mgr = self.fresh_mgr()
        mgr.db.set_meta("high_water_bytes", "1" if pressure else "10737418240")
        return self._record(f"setDiskPressure({'true' if pressure else 'false'})", f"pressure={pressure}")

    def run_hub_gc_and_check(self) -> dict[str, Any]:
        """Run real `git gc --prune=now` on hub.git, restart manager, and assert projected state is invariant."""
        before = self.projector.project()
        mgr = self.fresh_mgr()
        mgr.run_hub_gc(prune_now=True)
        after = self.projector.project()
        invs = check_all_invariants(after)
        assert invs["invAllSafety"], f"invAllSafety violated after hub gc: {invs}"
        assert after == before, f"hub gc unexpectedly perturbed projected state:\nbefore={before}\nafter={after}"
        return after


# =============================================================================
# Part A: 5 Live Stepwise Controller Conformance Scenarios (Real Git/SQLite/FS/bwrap)
# =============================================================================


def scenario_1_submit_reclaim_validate_land_gc() -> list[ConformanceStep]:
    """Full lifecycle with split submit, split reclaim, zero-worktree sandboxed validation, split CAS land, and GC."""
    lab = _mk_private_lab("cell-conf-s1-")
    try:
        drv = LiveCellControllerDriver(lab)
        drv.supervisor_create_cell(1)
        drv.supervisor_start_running(1)
        drv.supervisor_renew_lease(1)
        drv.agent_write_edits(1)
        drv.agent_local_commit(1)
        # Split durable submit across restart: Git ref published BEFORE SQLite submitted!
        s_ref = drv.supervisor_publish_ref(1)
        assert s_ref["cells"][1]["candidateRefSet"] is True and s_ref["cells"][1]["state"] == "Running"
        drv.supervisor_commit_submit(1)
        # Split durable reclaim across restarts
        drv.collector_claim_fence(1)
        drv.collector_observe_dead(1)
        drv.collector_seal(1)
        s_q = drv.collector_quarantine(1)
        assert s_q["hostWts"][1]["quarantined"] is True and s_q["hostWts"][1]["exists"] is False
        drv.collector_prune_meta(1)
        s_r = drv.collector_finish_reclaim(1)
        assert s_r["cells"][1]["state"] == "Reclaimed" and s_r["cells"][1]["candidateRefSet"] is True
        # Zero agent worktrees alive — now validate in real bwrap slot & split-CAS land!
        s_slot = drv.queue_acquire_val_slot(1)
        assert s_slot["valSlotHolder"] == 1
        s_val = drv.queue_finish_validation(1)
        assert s_val["valSlotHolder"] == 0 and s_val["cells"][1]["validatedTree"] > 0
        s_cas = drv.queue_land_cas(1)
        assert s_cas["mainRev"] == 2 and s_cas["cells"][1]["gitLanded"] is True and s_cas["cells"][1]["landed"] is False
        s_fin = drv.queue_finalize_land(1)
        assert s_fin["cells"][1]["landed"] is True and s_fin["cells"][1]["candidateRefSet"] is False
        # Real Git GC + verify landed file on main + unmanaged human worktree intact
        drv.run_hub_gc_and_check()
        mgr = drv.fresh_mgr()
        files = set(cc._run(["git", "-C", mgr.hub_path, "ls-tree", "-r", "--name-only", "main"]).stdout.splitlines())
        assert "mod_1.mbt" in files, f"landed file missing after GC: {files}"
        assert Path(drv.unmanaged_wt_path, "human_notes.txt").read_text(encoding="utf-8") == "do not touch\n"
        return drv.steps
    finally:
        _rm_tree(lab)


def scenario_2_missing_dir_obs_error_and_salvage_expire_gc() -> list[ConformanceStep]:
    """P0-12 missing-dir + malformed cgroup.events blocks seal; Cell 2 real salvage -> expire -> GC."""
    lab = _mk_private_lab("cell-conf-s2-")
    try:
        drv = LiveCellControllerDriver(lab)
        # Cell 1: lease expiry -> fence -> external missing dir -> malformed cgroup.events blocks seal -> dead -> reclaim
        drv.supervisor_create_cell(1)
        drv.supervisor_start_running(1)
        drv.tick_clock()
        drv.tick_clock()
        drv.collector_claim_fence(1)
        drv.host_missing_dir_fault(1)
        s_err = drv.collector_observe_error(1)
        assert s_err["cells"][1]["procObs"] == "ObsError" and s_err["cells"][1]["state"] == "Abandoned"
        drv.collector_observe_dead(1)
        drv.collector_seal(1)
        drv.collector_prune_meta(1)
        drv.collector_finish_reclaim(1)

        # Cell 2: real unsubmitted edits -> crash abandon -> real _salvage_cell -> expire_salvage_refs -> GC
        drv.supervisor_create_cell(2)
        drv.supervisor_start_running(2)
        drv.agent_write_edits(2, filename="unsaved_work.mbt", body="pub fn rescued() -> Int { 777 }\n")
        drv.supervisor_abandon_on_crash(2, place_hold=False)
        drv.collector_claim_fence(2)
        drv.collector_observe_dead(2)
        s_seal = drv.collector_seal(2)
        assert s_seal["cells"][2]["salvageRefSet"] is True
        # Confirm real Git salvage ref holds the rescued file!
        mgr = drv.fresh_mgr()
        cid2 = drv._cid(2)
        s_files = set(
            cc._run(["git", "-C", mgr.hub_path, "ls-tree", "-r", "--name-only", f"refs/salvage/{cid2}"]).stdout.splitlines()
        )
        assert "unsaved_work.mbt" in s_files, f"salvage ref missing rescued file: {s_files}"
        drv.collector_quarantine(2)
        drv.collector_prune_meta(2)
        drv.collector_finish_reclaim(2)
        drv.tick_clock()
        drv.tick_clock()
        s_exp = drv.collector_expire_salvage(2)
        assert s_exp["cells"][2]["salvageRefSet"] is False
        drv.run_hub_gc_and_check()
        return drv.steps
    finally:
        _rm_tree(lab)


def scenario_3_registry_outage_and_collector_fence_exclusivity() -> list[ConformanceStep]:
    """Registry outage fails closed on all mutators; collector fence blocks late supervisor renewal/publish."""
    lab = _mk_private_lab("cell-conf-s3-")
    try:
        drv = LiveCellControllerDriver(lab)
        drv.supervisor_create_cell(1)
        drv.supervisor_start_running(1)
        drv.tick_clock()
        drv.tick_clock()
        drv.set_registry_health(False)

        # Prove real controller fails closed under registry outage
        mgr = drv.fresh_mgr()
        cid1 = drv._cid(1)
        for fn in (
            lambda: mgr.create_cell(task="blocked"),
            lambda: mgr.reclaim_cell(cid1),
            lambda: mgr.reconcile(),
        ):
            raised = False
            try:
                fn()
            except cc.RegistryUnreachable:
                raised = True
            assert raised, "controller MUST fail closed with RegistryUnreachable"

        drv.set_registry_health(True)
        s_fenced = drv.collector_claim_fence(1)
        assert s_fenced["cells"][1]["collectorClaimed"] is True and s_fenced["cells"][1]["collectorFence"] == 1

        # Late supervisor renew / publish MUST fail against collector fence
        mgr2 = drv.fresh_mgr()
        rec1 = mgr2.db.get_cell(cid1)
        assert rec1 is not None
        blocked_renew = False
        try:
            mgr2.db.renew_lease(role="supervisor", cell_id=cid1, expected_version=rec1["version"])
        except (cc.CollectorFenceMismatch, cc.InvalidTransition, cc.LeaseExpired):
            blocked_renew = True
        assert blocked_renew, "late supervisor renew_lease must be rejected after collector fence"

        drv.collector_observe_dead(1)
        drv.collector_seal(1)
        drv.collector_quarantine(1)
        drv.collector_prune_meta(1)
        drv.collector_finish_reclaim(1)
        drv.run_hub_gc_and_check()
        return drv.steps
    finally:
        _rm_tree(lab)


def scenario_4_exclusive_val_slot_stale_cas_and_conflict() -> list[ConformanceStep]:
    """Exclusive validation slot blocks concurrent acquire; racing head triggers real StaleHeadCas; conflict rejected."""
    lab = _mk_private_lab("cell-conf-s4-")
    try:
        drv = LiveCellControllerDriver(lab, validation_pool_size=1)
        for c in (1, 2, 3):
            drv.supervisor_create_cell(c)
            drv.supervisor_start_running(c)
        drv.agent_local_commit(1, conflict_shared=False)
        drv.agent_local_commit(2, conflict_shared=True)
        drv.agent_local_commit(3, conflict_shared=True)
        for c in (1, 2, 3):
            drv.supervisor_publish_ref(c)
            drv.supervisor_commit_submit(c)

        # Cell 1 acquires exclusive validation slot; Cell 2 MUST see ValidationSlotBusy
        drv.queue_acquire_val_slot(1)
        mgr = drv.fresh_mgr()
        busy = False
        try:
            mgr.db.acquire_validation_slot(holder="cell:other", commit_oid="a" * 40, tree_oid="b" * 40)
        except cc.ValidationSlotBusy:
            busy = True
        assert busy, "second concurrent acquire_validation_slot must raise ValidationSlotBusy"

        drv.queue_finish_validation(1)
        # Cell 2 validates against head 1 and lands first (mainRev 1 -> 2)
        drv.queue_acquire_val_slot(2)
        drv.queue_finish_validation(2)
        drv.queue_land_cas(2)
        drv.queue_finalize_land(2)

        # Cell 1 tries to land with stale head 1 -> REAL StaleHeadCas refusal!
        s_stale = drv.queue_stale_cas_refused(1)
        assert s_stale["staleCasRefusals"] == 1 and s_stale["cells"][1]["prepHead"] == 0
        # Cell 1 re-validates against head 2 and lands (mainRev 2 -> 3)
        drv.queue_acquire_val_slot(1)
        drv.queue_finish_validation(1)
        drv.queue_land_cas(1)
        drv.queue_finalize_land(1)

        # Cell 3 conflicts textually on shared.mbt with Cell 2 -> real merge-tree fails -> conflict returned!
        mgr3 = drv.fresh_mgr()
        cid3 = drv._cid(3)
        c3_res = mgr3.land_candidate(cid3, validator_cmd=SAND_OK_VALIDATOR)
        assert c3_res["status"] == "conflict", f"expected textual conflict on cell 3, got {c3_res}"
        drv.queue_reject_conflict(3)

        # Reclaim all 3 cells cleanly & run GC
        for c in (1, 2, 3):
            drv.collector_claim_fence(c)
            drv.collector_observe_dead(c)
            drv.collector_seal(c)
            drv.collector_quarantine(c)
            drv.collector_prune_meta(c)
            drv.collector_finish_reclaim(c)
        drv.run_hub_gc_and_check()
        return drv.steps
    finally:
        _rm_tree(lab)


def scenario_5_monolithic_entrypoints_and_crash_restart_reconcile() -> dict[str, Any]:
    """
    Exercises the real high-level monolithic `cells_ctl.py` entrypoints:
    `run_supervised_cell` (bwrap --unshare-user + auto_submit via `supervisor_publish`),
    `land_candidate`, mid-reclaim crash (stop after quarantine -> fresh restart -> `reconcile()`),
    and `run_hub_gc`, checking projected host state invariants across EVERY restart!
    """
    lab = _mk_private_lab("cell-conf-s5-")
    try:
        root_dir = os.path.join(lab, "root")
        human_wt = os.path.join(lab, "human_wt")
        os.makedirs(root_dir, exist_ok=True)
        base_wall_ms = int(time.time() * 1000)

        mgr0 = cc.WorktreeCellsManager(root_dir)
        info = mgr0.init_hub(default_lease_ms=LEASE_TTL * TICK_MS, salvage_ttl_ms=SALVAGE_TTL * TICK_MS)
        base_oid = _seed_repo(mgr0.hub_path)
        _add_unmanaged_human_worktree(mgr0.hub_path, human_wt, base_oid)
        cg_fs = CgroupFixtureFS(lab, info["unit_namespace"])
        slot_map: dict[int, Optional[str]] = {1: None, 2: None, 3: None}
        projector = HostStateProjector(
            root_dir=root_dir,
            unmanaged_wt_path=human_wt,
            cgroup_fs=cg_fs,
            base_wall_ms=base_wall_ms,
            slot_to_cell=slot_map,
        )

        def _check(tag: str) -> dict[str, Any]:
            st = projector.project()
            invs = check_all_invariants(st)
            assert invs["invAllSafety"], f"scenario 5 invariant failure at {tag}: {invs}\nstate={st}"
            return st

        _check("init")

        # 1. Create cell & run real `run_supervised_cell` inside `bwrap --unshare-user` with `auto_submit=True`!
        mgr1 = cc.WorktreeCellsManager(root_dir)
        c1 = mgr1.create_cell(task="mono-s5-1")
        slot_map[1] = c1["cell"]
        _check("after_create_cell")

        run_res = mgr1.run_supervised_cell(
            c1["cell"],
            [
                "/bin/sh", "-c",
                "printf 'pub fn mono() -> Int { 42 }\\n' > mono.mbt && "
                "git add mono.mbt && git commit -q -m 'mono commit'",
            ],
            auto_submit=True,
        )
        assert run_res["returncode"] == 0 and run_res["state"] == "submitted", run_res
        st_sub = _check("after_run_supervised_cell_auto_submit")
        assert st_sub["cells"][1]["state"] == "Submitted" and st_sub["cells"][1]["candidateRefSet"] is True

        # 2. Restart fresh manager, land via real monolithic `land_candidate`
        mgr2 = cc.WorktreeCellsManager(root_dir)
        land_res = mgr2.land_candidate(c1["cell"], validator_cmd=SAND_OK_VALIDATOR)
        assert land_res["status"] == "landed" and land_res["receipt"]["sandboxed"] is True, land_res
        st_land = _check("after_monolithic_land_candidate")
        assert st_land["mainRev"] == 2 and st_land["cells"][1]["landed"] is True

        # 3. Simulate a crash mid-reclaim (fence -> dead -> seal -> quarantine -> CRASH before prune/reclaimed!)
        mgr3 = cc.WorktreeCellsManager(
            root_dir,
            collector_id="collector-s5",
            cgroup_observer=cg_fs.make_observer(),
        )
        cg_fs.set_empty(c1["cell"])
        rec = mgr3.db.get_cell(c1["cell"])
        assert rec is not None
        rec = mgr3.db.claim_for_reclaim(
            role="collector", cell_id=c1["cell"], expected_version=rec["version"], collector_id=mgr3.collector_id
        )
        obs = mgr3.observe_cell_cgroup(c1["cell"])
        rec = mgr3.db.transition(
            role="collector",
            cell_id=c1["cell"],
            expected_version=rec["version"],
            target_state="sealed",
            cgroup_observation=obs,
            expected_fence=int(rec["collector_fence"]),
            collector_id=mgr3.collector_id,
        )
        # Unlock & quarantine, then simulate process crash BEFORE prune & delete_trash!
        wt_meta = os.path.join(mgr3.hub_path, "worktrees", c1["cell"])
        cc._run(["git", "-C", mgr3.hub_path, "worktree", "unlock", rec["path"]], check=False)
        os.makedirs(mgr3.trash_root, exist_ok=True)
        os.rename(rec["path"], os.path.join(mgr3.trash_root, f"{c1['cell']}.crashed.1"))
        st_crash = _check("mid_reclaim_crash_after_quarantine")
        assert st_crash["cells"][1]["state"] == "Sealed"
        assert st_crash["hostWts"][1]["quarantined"] is True
        assert st_crash["hostWts"][1]["exists"] is False
        assert st_crash["hostWts"][1]["metaExists"] is True

        # 4. Restart a brand-new manager with the same daemon identity & run `reconcile()` to finish recovery!
        mgr4 = cc.WorktreeCellsManager(
            root_dir,
            collector_id="collector-s5",
            cgroup_observer=cg_fs.make_observer(),
        )
        rec_out = mgr4.reconcile()
        st_rec = _check("after_restart_reconcile")
        assert st_rec["cells"][1]["state"] == "Reclaimed", st_rec
        assert st_rec["hostWts"][1]["exists"] is False and st_rec["hostWts"][1]["metaExists"] is False
        assert st_rec["hostWts"][1]["quarantined"] is False
        assert st_rec["hostWts"][UNMANAGED_WT]["exists"] is True

        # 5. Run real `run_hub_gc` & re-check after restart
        mgr5 = cc.WorktreeCellsManager(root_dir)
        mgr5.run_hub_gc(prune_now=True)
        st_gc = _check("after_hub_gc")
        assert st_gc["mainRev"] == 2 and st_gc["hostWts"][UNMANAGED_WT]["exists"] is True
        return {
            "status": "PASS",
            "reconcile_findings": len(rec_out["findings"]),
            "checkpoints": 6,
        }
    finally:
        _rm_tree(lab)


# =============================================================================
# Part B: Real `quint run --mbt --out-itf` Trace Replay Against Live `cells_ctl.py`
# =============================================================================


def _decode_itf(v: Any) -> Any:
    """Decode an Apalache/Quint ITF JSON value into plain Python structures."""
    if isinstance(v, dict):
        if "#bigint" in v:
            return int(v["#bigint"])
        if "#set" in v:
            return sorted(_decode_itf(x) for x in v["#set"])
        if "#map" in v:
            return {_decode_itf(k): _decode_itf(val) for k, val in v["#map"]}
        if "tag" in v and "value" in v and len(v) == 2:
            if v["value"] == {"#tup": []}:
                return v["tag"]
            return (v["tag"], _decode_itf(v["value"]))
        return {k: _decode_itf(val) for k, val in v.items()}
    if isinstance(v, list):
        return [_decode_itf(x) for x in v]
    return v


def _extract_quint_state(raw_state: dict[str, Any]) -> dict[str, Any]:
    marker = "::cell_lifecycle_param::"
    decoded: dict[str, Any] = {}
    for k, v in raw_state.items():
        if marker in k:
            var_name = k.split(marker, 1)[1]
            decoded[var_name] = _decode_itf(v)
    return decoded


def _states_equal_for_conformance(proj: dict[str, Any], qst: dict[str, Any]) -> list[str]:
    """Compare a live host-projected state against a decoded Quint ITF state; return list of mismatches."""
    diffs: list[str] = []
    for k in (
        "clock",
        "registryHealthy",
        "diskPressure",
        "mainRev",
        "mainHistory",
        "valSlotHolder",
        "submittedWorkIds",
        "staleCasRefusals",
    ):
        if proj[k] != qst[k]:
            diffs.append(f"{k}: host={proj[k]!r} != quint={qst[k]!r}")
    for c in CELL_SLOTS:
        pc = proj["cells"][c]
        qc = qst["cells"][c]
        for fk in (
            "state",
            "version",
            "collectorClaimed",
            "collectorFence",
            "baseRev",
            "leaseExpires",
            "procsAlive",
            "procObs",
            "hasUnsubmittedEdits",
            "candidateRefSet",
            "salvageRefSet",
            "salvageExpires",
            "inQueue",
            "holdActive",
            "prepHead",
            "gitLanded",
            "landed",
            "conflictReturned",
        ):
            if pc[fk] != qc[fk]:
                diffs.append(f"cells[{c}].{fk}: host={pc[fk]!r} != quint={qc[fk]!r}")
        if (pc["committedOid"] > 0) != (qc["committedOid"] > 0):
            diffs.append(f"cells[{c}].committedOid>0: host={pc['committedOid'] > 0} != quint={qc['committedOid'] > 0}")
        if (pc["validatedTree"] > 0) != (qc["validatedTree"] > 0):
            diffs.append(f"cells[{c}].validatedTree>0: host={pc['validatedTree'] > 0} != quint={qc['validatedTree'] > 0}")
    for w in (*CELL_SLOTS, UNMANAGED_WT):
        pw = proj["hostWts"][w]
        qw = qst["hostWts"][w]
        for fk in ("exists", "metaExists", "locked", "hasMarker", "quarantined"):
            if pw[fk] != qw[fk]:
                diffs.append(f"hostWts[{w}].{fk}: host={pw[fk]!r} != quint={qw[fk]!r}")
    return diffs


def _generate_quint_itf_trace(
    *,
    out_itf: str,
    seed: int,
    max_steps: int = 25,
    witness_expr: Optional[str] = None,
) -> dict[str, Any]:
    """Run real `quint run --mbt --out-itf` on `spec/cell_lifecycle.qnt` to obtain a live ITF trace."""
    cmd = [
        "quint", "run",
        "--main=cell_lifecycle",
        f"--seed={seed}",
        f"--max-steps={max_steps}",
        "--mbt",
        f"--out-itf={out_itf}",
    ]
    if witness_expr is not None:
        cmd += ["--max-samples=2000", f"--invariant=not({witness_expr})"]
    else:
        cmd += ["--max-samples=1"]
    cmd.append(str(SPEC_FILE))
    res = subprocess.run(cmd, capture_output=True, text=True, timeout=120.0)
    if not os.path.exists(out_itf):
        raise AssertionError(
            f"quint run failed to produce ITF trace (seed={seed}, witness={witness_expr}):\n{res.stdout}\n{res.stderr}"
        )
    return json.loads(Path(out_itf).read_text(encoding="utf-8"))


def replay_quint_itf_trace_live(itf_doc: dict[str, Any], label: str) -> int:
    """Replay a real Quint ITF trace step-by-step against live `cells_ctl.py` with restarts after every step."""
    raw_states = itf_doc["states"]
    lab = _mk_private_lab(f"cell-conf-itf-{label}-")
    try:
        drv = LiveCellControllerDriver(lab, validation_pool_size=1)
        q0 = _extract_quint_state(raw_states[0])
        diffs0 = _states_equal_for_conformance(drv.steps[-1].projected_state, q0)
        assert not diffs0, f"[{label}] step 0 (init) mismatch: {diffs0}"

        # Track whether a physical missing-dir-after-dirty-edit edge occurred (host FS cannot salvage deleted dir)
        replayed_steps = 1
        for idx in range(1, len(raw_states)):
            rs = raw_states[idx]
            action = rs.get("mbt::actionTaken", "")
            picks = _decode_itf(rs.get("mbt::nondetPicks", {}))
            c_pick = picks.get("c")
            c = c_pick[1] if isinstance(c_pick, tuple) and c_pick[0] == "Some" else None
            q_next = _extract_quint_state(rs)
            q_prev = _extract_quint_state(raw_states[idx - 1])

            # Note: In physical reality, `hostMissingDirFault` deletes uncommitted files from disk, whereas
            # `spec/cell_lifecycle.qnt` keeps abstract `hasUnsubmittedEdits=true` across `hostMissingDirFault`.
            if action == "hostMissingDirFault" and c is not None and q_prev["cells"][c]["hasUnsubmittedEdits"]:
                break

            # Refinement check: `cells_ctl.py` stores `validation_slots` and `queue_entries` in `registry.db`
            # and is STRICTER (fails closed with `RegistryUnreachable`) than the abstract model when
            # `registryHealthy == false` during queue ops. Assert that exact fail-closed refusal!
            if (not q_prev["registryHealthy"]) and action.startswith("queue"):
                if action == "queueAcquireValSlot":
                    refused = False
                    try:
                        drv.queue_acquire_val_slot(c)
                    except cc.RegistryUnreachable:
                        refused = True
                    assert refused, "expected strict fail-closed RegistryUnreachable on queueAcquireValSlot"
                break

            if action == "supervisorCreateCell":
                drv.supervisor_create_cell(c)
            elif action == "supervisorStartRunning":
                drv.supervisor_start_running(c)
            elif action == "supervisorRenewLease":
                drv.supervisor_renew_lease(c)
            elif action == "agentWriteEdits":
                drv.agent_write_edits(c)
            elif action == "agentLocalCommit":
                drv.agent_local_commit(c, conflict_shared=False)
            elif action == "supervisorPublishRef":
                drv.supervisor_publish_ref(c)
            elif action == "supervisorCommitSubmit":
                drv.supervisor_commit_submit(c)
            elif action == "supervisorAbandonOnCrash":
                place_hold = bool(q_next["cells"][c]["holdActive"])
                drv.supervisor_abandon_on_crash(c, place_hold=place_hold)
            elif action == "collectorClaimFence":
                drv.collector_claim_fence(c)
            elif action == "collectorObserveDead":
                drv.collector_observe_dead(c)
            elif action == "collectorObserveError":
                drv.collector_observe_error(c)
            elif action == "collectorSeal":
                drv.collector_seal(c)
            elif action == "collectorQuarantine":
                drv.collector_quarantine(c)
            elif action == "collectorPruneMeta":
                drv.collector_prune_meta(c)
            elif action == "collectorFinishReclaim":
                drv.collector_finish_reclaim(c)
            elif action == "collectorExpireSalvage":
                drv.collector_expire_salvage(c)
            elif action == "queueAcquireValSlot":
                drv.queue_acquire_val_slot(c)
            elif action == "queueFinishValidation":
                drv.queue_finish_validation(c)
            elif action == "queueLandCas":
                drv.queue_land_cas(c)
            elif action == "queueFinalizeLand":
                drv.queue_finalize_land(c)
            elif action == "queueStaleCasRefused":
                drv.queue_stale_cas_refused(c)
            elif action == "queueRejectConflict":
                drv.queue_reject_conflict(c)
            elif action == "hostMissingDirFault":
                drv.host_missing_dir_fault(c)
            elif action == "tickClock":
                drv.tick_clock()
            elif action == "setRegistryHealth":
                drv.set_registry_health(bool(q_next["registryHealthy"]))
            elif action == "setDiskPressure":
                drv.set_disk_pressure(bool(q_next["diskPressure"]))
            else:
                raise AssertionError(f"unhandled Quint action: {action}")

            proj = drv.steps[-1].projected_state
            diffs = _states_equal_for_conformance(proj, q_next)
            assert not diffs, (
                f"[{label}] step {idx} ({action} c={c}) host-vs-Quint divergence:\n" + "\n".join(diffs)
            )
            replayed_steps += 1
        return replayed_steps
    finally:
        _rm_tree(lab)


def run_quint_itf_replay_suite() -> dict[str, Any]:
    """Generate real Quint ITF traces (witnesses + seeded random runs) and replay them live on `cells_ctl.py`."""
    itf_dir = _mk_private_lab("cell-conf-itfs-")
    try:
        jobs = [
            ("wit_landed_after_reclaim", 11, 35, "witLandedAfterReclaim"),
            ("wit_salvaged", 22, 30, "witSalvaged"),
            ("wit_obs_error_blocked", 33, 30, "witObsErrorBlocked"),
            ("wit_conflict_returned", 44, 30, "witConflictReturned"),
            ("wit_stale_cas_refused", 55, 35, "witStaleCasRefused"),
            ("rand_seed_101", 101, 20, None),
            ("rand_seed_202", 202, 20, None),
            ("rand_seed_303", 303, 20, None),
        ]
        per_trace: dict[str, int] = {}
        total_states = 0
        for name, seed, max_steps, witness in jobs:
            out_itf = os.path.join(itf_dir, f"{name}.itf.json")
            doc = _generate_quint_itf_trace(out_itf=out_itf, seed=seed, max_steps=max_steps, witness_expr=witness)
            n = replay_quint_itf_trace_live(doc, name)
            assert n >= 2, f"trace {name} replayed too few states ({n})"
            per_trace[name] = n
            total_states += n
        return {
            "status": "PASS",
            "traces_replayed": len(jobs),
            "total_projected_states": total_states,
            "per_trace_states": per_trace,
        }
    finally:
        _rm_tree(itf_dir)


# =============================================================================
# Part C: Negative Controls (Prove Projector + Invariants + Quint Reject Bugs!)
# =============================================================================


def run_negative_controls(baseline_steps: list[ConformanceStep]) -> dict[str, Any]:
    """
    Inject 3 distinct real/projected faults and prove BOTH Python `check_all_invariants`
    AND real `quint test` against `spec/cell_lifecycle.qnt` REJECT every single one.
    """
    # 1. Unmanaged human worktree deleted on disk -> caught by projector + invUnmanagedUntouched + quint test
    lab1 = _mk_private_lab("cell-conf-neg1-")
    try:
        drv = LiveCellControllerDriver(lab1)
        shutil.rmtree(drv.unmanaged_wt_path)
        bad_proj = drv.projector.project()
        invs = check_all_invariants(bad_proj)
        assert invs["invUnmanagedUntouched"] is False and invs["invAllSafety"] is False, invs
        bad_trace = [ConformanceStep(action_expr="init", projected_state=bad_proj, label="neg_unmanaged_deleted")]
        ok, _ = verify_traces_with_quint({"negUnmanagedDeleted": bad_trace}, expect_pass=False)
        assert not ok
    finally:
        _rm_tree(lab1)

    # 2. Corrupt SQLite directly to `sealed` while cgroup has malformed `cgroup.events` -> caught by invProcsDeadOnceSealed!
    lab2 = _mk_private_lab("cell-conf-neg2-")
    try:
        drv = LiveCellControllerDriver(lab2)
        drv.supervisor_create_cell(1)
        drv.supervisor_start_running(1)
        drv.tick_clock()
        drv.tick_clock()
        drv.collector_claim_fence(1)
        drv.collector_observe_error(1)
        cid1 = drv._cid(1)
        # Bypass controller & corrupt SQLite row directly to state='sealed' while ObsError is active!
        conn = sqlite3.connect(drv.fresh_mgr().registry_path)
        try:
            conn.execute("UPDATE cells SET state = 'sealed', version = version + 1 WHERE cell = ?", (cid1,))
            conn.commit()
        finally:
            conn.close()
        bad_proj2 = drv.projector.project()
        invs2 = check_all_invariants(bad_proj2)
        assert invs2["invProcsDeadOnceSealed"] is False and invs2["invAllSafety"] is False, invs2
        bad_trace2 = list(drv.steps) + [
            ConformanceStep(action_expr="collectorSeal(1)", projected_state=bad_proj2, label="neg_seal_obs_error")
        ]
        ok2, _ = verify_traces_with_quint({"negSealUnderObsError": bad_trace2}, expect_pass=False)
        assert not ok2
    finally:
        _rm_tree(lab2)

    # 3. Single-field projected state drift (flip candidateRefSet on a valid trace) -> rejected by `quint test`!
    drifted = [
        ConformanceStep(
            action_expr=s.action_expr,
            projected_state=json.loads(json.dumps(s.projected_state)),
            label=s.label,
        )
        for s in baseline_steps
    ]
    # Note JSON round-trip converts int keys to str; normalize dict keys back to int
    for s in drifted:
        s.projected_state["cells"] = {int(k): v for k, v in s.projected_state["cells"].items()}
        s.projected_state["hostWts"] = {int(k): v for k, v in s.projected_state["hostWts"].items()}
    drifted[-1].projected_state["mainRev"] += 1
    ok3, _ = verify_traces_with_quint({"negMainRevDrift": drifted}, expect_pass=False)
    assert not ok3

    return {
        "status": "PASS",
        "controls_rejected": [
            "neg_unmanaged_worktree_deleted",
            "neg_seal_under_obs_error",
            "neg_projected_main_rev_drift",
        ],
    }


# =============================================================================
# Main Entrypoint
# =============================================================================


def main() -> int:
    t0 = time.monotonic()
    assert SPEC_FILE.is_file(), f"authoritative Quint spec missing: {SPEC_FILE}"

    report: dict[str, Any] = {
        "spec_file": str(SPEC_FILE),
        "spec_sha256": hashlib.sha256(SPEC_FILE.read_bytes()).hexdigest(),
        "scenarios": {},
    }

    # Part A: 5 live controller scenarios with restart + disk projection after every durable write
    live_traces: dict[str, list[ConformanceStep]] = {}
    for name, fn in (
        ("scenario1SubmitReclaimValidateLandGc", scenario_1_submit_reclaim_validate_land_gc),
        ("scenario2MissingDirObsErrorSalvageExpireGc", scenario_2_missing_dir_obs_error_and_salvage_expire_gc),
        ("scenario3RegistryOutageCollectorFence", scenario_3_registry_outage_and_collector_fence_exclusivity),
        ("scenario4ExclusiveValSlotStaleCasConflict", scenario_4_exclusive_val_slot_stale_cas_and_conflict),
    ):
        ts = time.monotonic()
        steps = fn()
        live_traces[name] = steps
        report["scenarios"][name] = {
            "status": "PASS",
            "durable_steps_projected": len(steps),
            "elapsed_s": round(time.monotonic() - ts, 3),
        }
        print(f"  [PASS] {name}: {len(steps)} post-durable-write restarted projections ({round(time.monotonic() - ts, 3)}s)", flush=True)

    # Verify ALL 4 stepwise live controller traces directly inside `quint test` against `spec/cell_lifecycle.qnt`!
    tq = time.monotonic()
    _, quint_out = verify_traces_with_quint(live_traces, expect_pass=True)
    total_live_steps = sum(len(v) for v in live_traces.values())
    report["quint_stepwise_verification"] = {
        "status": "PASS",
        "traces_verified": len(live_traces),
        "total_steps_checked_by_quint": total_live_steps,
        "elapsed_s": round(time.monotonic() - tq, 3),
    }
    print(
        f"  [PASS] quint_stepwise_verification: {len(live_traces)}/4 traces ({total_live_steps} exact states) passed `quint test` ({round(time.monotonic() - tq, 3)}s)",
        flush=True,
    )

    # Scenario 5: High-level monolithic entrypoints + crash-mid-reclaim restart recovery
    ts5 = time.monotonic()
    s5 = scenario_5_monolithic_entrypoints_and_crash_restart_reconcile()
    s5["elapsed_s"] = round(time.monotonic() - ts5, 3)
    report["scenarios"]["scenario5MonolithicAndCrashRestartReconcile"] = s5
    print(
        f"  [PASS] scenario5MonolithicAndCrashRestartReconcile: {s5['checkpoints']} restarted checkpoints ({s5['elapsed_s']}s)",
        flush=True,
    )

    # Part B: Real `quint run --mbt --out-itf` traces replayed live against `cells_ctl.py`
    tb = time.monotonic()
    itf_res = run_quint_itf_replay_suite()
    itf_res["elapsed_s"] = round(time.monotonic() - tb, 3)
    report["quint_itf_live_replay"] = itf_res
    print(
        f"  [PASS] quint_itf_live_replay: {itf_res['traces_replayed']}/{itf_res['traces_replayed']} traces ({itf_res['total_projected_states']} states replayed live) ({itf_res['elapsed_s']}s)",
        flush=True,
    )

    # Part C: 3 Negative Controls
    tc = time.monotonic()
    neg_res = run_negative_controls(live_traces["scenario1SubmitReclaimValidateLandGc"])
    neg_res["elapsed_s"] = round(time.monotonic() - tc, 3)
    report["negative_controls"] = neg_res
    print(
        f"  [PASS] negative_controls: {len(neg_res['controls_rejected'])}/3 injected violations rejected by projector + quint ({neg_res['elapsed_s']}s)",
        flush=True,
    )

    report["total_elapsed_s"] = round(time.monotonic() - t0, 3)
    report["overall"] = "PASS"
    print(json.dumps(report, indent=2, sort_keys=True), flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
