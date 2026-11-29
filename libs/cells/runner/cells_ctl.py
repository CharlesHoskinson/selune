#!/usr/bin/env python3
"""
Agent Worktree Cells — Hardened Executable Host Runner, SQLite CAS Lease Registry,
Private-Object-Store bwrap/cgroup-v2 Supervisor, Mandatory-Sandboxed Object-Store
Convergence Queue, and Fenced Single-Collector GC.

Authoritative spec: Agent_Worktrees_Isolation_GC_Convergence (28 Nov 2026)
Audit hardening: P0-03, P0-09, P0-10, P0-12, P1-02, P1-03 (Round 1 Audit).
Zero third-party dependencies (Python 3 stdlib + sqlite3 + git + bwrap + systemd-run).
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import secrets
import shutil
import sqlite3
import subprocess
import sys
import threading
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Callable, Optional


# =============================================================================
# Exceptions
# =============================================================================

class CellError(Exception):
    pass

class CasVersionMismatch(CellError):
    pass

class CollectorFenceMismatch(CellError):
    pass

class UnauthorizedRole(CellError):
    pass

class InvalidTransition(CellError):
    pass

class InvalidPath(CellError):
    pass

class RegistryUnreachable(CellError):
    pass

class AdmissionRejected(CellError):
    pass

class LeaseExpired(CellError):
    pass

class ProcessesStillAlive(CellError):
    pass

class ProcessObservationError(CellError):
    pass

class ValidationRequired(CellError):
    pass

class ValidationSlotBusy(CellError):
    pass

class TreeMismatch(CellError):
    pass

class StaleHeadCas(CellError):
    pass

class SupervisorBoundaryError(CellError):
    pass

class MemberCommitMismatch(CellError):
    pass


# =============================================================================
# Constants & Hook Script
# =============================================================================

STATES = ("created", "running", "submitted", "abandoned", "sealed", "reclaimed")
DEFAULT_EXCLUDES = (".cell_home/", ".cell_tmp/", ".cell_objects/", "_build/", "target/", ".mooncakes/")

REFERENCE_TRANSACTION_HOOK = """#!/usr/bin/env bash
set -euo pipefail
STATE="${1:-}"
if [ "$STATE" != "prepared" ]; then
  exit 0
fi
ROLE="${CELL_ROLE:-agent}"
while read -r OLD NEW REF; do
  case "$REF" in
    HEAD|ORIG_HEAD|worktrees/*/HEAD)
      ;;
    refs/heads/main)
      if [ "$ROLE" != "queue" ]; then
        echo "reference-transaction veto: role=$ROLE cannot modify $REF" >&2
        exit 1
      fi
      ;;
    refs/candidates/*)
      if [ "$ROLE" != "supervisor" ] && [ "$ROLE" != "queue" ] && [ "$ROLE" != "collector" ]; then
        echo "reference-transaction veto: role=$ROLE cannot modify $REF" >&2
        exit 1
      fi
      ;;
    refs/salvage/*)
      if [ "$ROLE" != "collector" ]; then
        echo "reference-transaction veto: role=$ROLE cannot modify $REF" >&2
        exit 1
      fi
      ;;
    refs/heads/*|refs/tags/*)
      if [ "$ROLE" != "queue" ] && [ "$ROLE" != "collector" ]; then
        echo "reference-transaction veto: role=$ROLE cannot modify $REF" >&2
        exit 1
      fi
      ;;
    *)
      if [ "$ROLE" = "agent" ]; then
        echo "reference-transaction veto: agent cannot modify $REF" >&2
        exit 1
      fi
      ;;
  esac
done
exit 0
"""


def _run(
    cmd: list[str],
    *,
    cwd: Optional[str] = None,
    env: Optional[dict[str, str]] = None,
    input_text: Optional[str] = None,
    check: bool = True,
    timeout: Optional[float] = 120.0,
) -> subprocess.CompletedProcess[str]:
    merged_env = os.environ.copy()
    merged_env["GIT_NO_LAZY_FETCH"] = "1"
    merged_env["LC_ALL"] = "C"
    merged_env["TZ"] = "UTC"
    if env:
        merged_env.update(env)
    return subprocess.run(
        cmd,
        cwd=cwd,
        env=merged_env,
        input=input_text,
        text=True,
        capture_output=True,
        check=check,
        timeout=timeout,
    )


def _dir_size_bytes(path: str) -> int:
    total = 0
    if not os.path.exists(path):
        return 0
    for root, _dirs, files in os.walk(path, followlinks=False):
        for fname in files:
            fpath = os.path.join(root, fname)
            try:
                st = os.lstat(fpath)
                total += st.st_size
            except OSError:
                pass
    return total


def validate_cell_path(path: str, cells_root: str, hub_path: str) -> None:
    """Reject relative paths, traversal segments, symlinks anywhere in path/parents, or paths inside hub."""
    if not path or not os.path.isabs(path):
        raise InvalidPath(f"cell path must be absolute: {path}")
    if os.path.normpath(path) != path.rstrip("/"):
        raise InvalidPath(f"cell path must be canonical without traversal: {path}")
    hub_norm = os.path.normpath(hub_path)
    root_norm = os.path.normpath(cells_root)
    if path == hub_norm or path.startswith(hub_norm + "/"):
        raise InvalidPath(f"cell path must live outside hub: {path}")
    if not path.startswith(root_norm + "/"):
        raise InvalidPath(f"cell path must live under cells_root ({root_norm}): {path}")
    cur = Path("/")
    for part in Path(path).parts[1:]:
        cur = cur / part
        if cur.exists() and cur.is_symlink():
            raise InvalidPath(f"symlink rejected in path component: {cur}")


# =============================================================================
# Positive Cgroup v2 Observation & Termination (P0-12 / F03)
# =============================================================================

@dataclass(frozen=True)
class CgroupObservation:
    """Authoritative process-group observation; NEVER conflates I/O error with dead/empty."""
    status: str  # "absent" | "empty" | "populated" | "observation_error"
    pids: tuple[int, ...] = ()
    error: Optional[str] = None

    @property
    def is_confirmed_dead(self) -> bool:
        return self.status in ("absent", "empty")


def user_app_slice_cgroup_dir() -> str:
    uid = os.getuid()
    return f"/sys/fs/cgroup/user.slice/user-{uid}.slice/user@{uid}.service/app.slice"


def cell_cgroup_unit(cell_id: str, *, unit_namespace: Optional[str] = None) -> str:
    safe = "".join(ch if (ch.isalnum() or ch in "-_.") else "-" for ch in cell_id)
    if unit_namespace:
        safe_ns = "".join(ch if (ch.isalnum() or ch in "-_.") else "-" for ch in unit_namespace)
        return f"cell-{safe_ns}-{safe}.scope"
    return f"cell-{safe}.scope"


def cell_cgroup_path(
    cell_id: str,
    *,
    app_slice_dir: Optional[str] = None,
    unit_namespace: Optional[str] = None,
) -> str:
    base = app_slice_dir if app_slice_dir is not None else user_app_slice_cgroup_dir()
    return os.path.join(base, cell_cgroup_unit(cell_id, unit_namespace=unit_namespace))


def observe_cgroup(
    cell_id: str,
    *,
    app_slice_dir: Optional[str] = None,
    unit_namespace: Optional[str] = None,
) -> CgroupObservation:
    """
    Positively observe a cell's cgroup v2 directory and process list (P0-12 / F03).
    Distinguishes:
      - 'absent': app.slice is accessible AND cell cgroup dir genuinely does not exist (ENOENT)
      - 'empty': cgroup dir exists, cgroup.procs read cleanly with 0 PIDs, AND cgroup.events
                 explicitly reports `populated 0`
      - 'populated': live PIDs read from cgroup.procs OR cgroup.events reports `populated 1`
      - 'observation_error' (fail-closed / unknown): ANY permission/I/O error, malformed line,
                 missing/truncated/incomplete cgroup.events on an existing cgroup dir -> NEVER treated as dead!
    """
    app_slice = app_slice_dir if app_slice_dir is not None else user_app_slice_cgroup_dir()
    try:
        os.lstat(app_slice)
    except OSError as exc:
        return CgroupObservation(status="observation_error", error=f"app.slice inaccessible: {exc}")

    cg_path = cell_cgroup_path(cell_id, app_slice_dir=app_slice, unit_namespace=unit_namespace)
    try:
        os.lstat(cg_path)
    except FileNotFoundError:
        return CgroupObservation(status="absent")
    except OSError as exc:
        return CgroupObservation(status="observation_error", error=f"stat {cg_path} failed: {exc}")

    procs_file = os.path.join(cg_path, "cgroup.procs")
    try:
        with open(procs_file, "r", encoding="utf-8") as f:
            raw_procs = f.read()
    except FileNotFoundError:
        # Cgroup vanished concurrently right after lstat -> confirm dir is now absent
        if not os.path.exists(cg_path):
            return CgroupObservation(status="absent")
        return CgroupObservation(status="observation_error", error=f"cgroup.procs missing in live dir {cg_path}")
    except (OSError, UnicodeDecodeError) as exc:
        return CgroupObservation(status="observation_error", error=f"read {procs_file} failed: {exc}")

    pids_list: list[int] = []
    for raw_line in raw_procs.splitlines():
        token = raw_line.strip()
        if not token:
            continue
        if not token.isascii() or not token.isdigit() or int(token) <= 0:
            return CgroupObservation(
                status="observation_error",
                error=f"malformed cgroup.procs entry in {procs_file}: {raw_line!r}",
            )
        pids_list.append(int(token))
    if pids_list:
        return CgroupObservation(status="populated", pids=tuple(pids_list))

    # P0-12: On an existing cgroup directory, REQUIRE an explicit `populated 0` line in
    # cgroup.events (or confirmed disappearance of cg_path). Missing, empty, truncated,
    # unreadable, or malformed cgroup.events MUST return observation_error (unknown), NEVER empty!
    events_file = os.path.join(cg_path, "cgroup.events")
    try:
        with open(events_file, "r", encoding="utf-8") as f:
            raw_events = f.read()
    except FileNotFoundError:
        if not os.path.exists(cg_path):
            return CgroupObservation(status="absent")
        return CgroupObservation(
            status="observation_error",
            error=f"cgroup.events missing in live dir {cg_path}",
        )
    except (OSError, UnicodeDecodeError) as exc:
        return CgroupObservation(status="observation_error", error=f"read {events_file} failed: {exc}")

    populated_val: Optional[str] = None
    for raw_line in raw_events.splitlines():
        parts = raw_line.strip().split()
        if not parts:
            continue
        if parts[0] == "populated":
            if len(parts) != 2 or parts[1] not in ("0", "1"):
                return CgroupObservation(
                    status="observation_error",
                    error=f"malformed populated field in {events_file}: {raw_line!r}",
                )
            populated_val = parts[1]
            break

    if populated_val == "1":
        return CgroupObservation(status="populated", pids=())
    if populated_val != "0":
        if not os.path.exists(cg_path):
            return CgroupObservation(status="absent")
        return CgroupObservation(
            status="observation_error",
            error=f"incomplete cgroup.events (missing explicit 'populated 0') in {events_file}",
        )

    return CgroupObservation(status="empty")


def cgroup_pids(
    cell_id: str,
    *,
    app_slice_dir: Optional[str] = None,
    unit_namespace: Optional[str] = None,
) -> list[int]:
    """Convenience helper returning live PIDs when populated (raises on observation_error if needed)."""
    obs = observe_cgroup(cell_id, app_slice_dir=app_slice_dir, unit_namespace=unit_namespace)
    if obs.status == "observation_error":
        raise ProcessObservationError(obs.error or f"cannot observe cgroup for {cell_id}")
    return list(obs.pids)


def kill_cell_cgroup(
    cell_id: str,
    *,
    timeout_s: float = 10.0,
    observer: Optional[Callable[[str], CgroupObservation]] = None,
    unit_namespace: Optional[str] = None,
    app_slice_dir: Optional[str] = None,
) -> CgroupObservation:
    """
    Kill every process in the cell's cgroup v2 control group via cgroup.kill
    (fallback systemctl --user kill) and return an authoritative CgroupObservation.
    NEVER returns is_confirmed_dead=True on an observation/I/O error!
    """
    obs_fn = observer or (lambda cid: observe_cgroup(cid, app_slice_dir=app_slice_dir, unit_namespace=unit_namespace))
    cg_path = cell_cgroup_path(cell_id, app_slice_dir=app_slice_dir, unit_namespace=unit_namespace)
    unit = cell_cgroup_unit(cell_id, unit_namespace=unit_namespace)
    kill_file = os.path.join(cg_path, "cgroup.kill")

    deadline = time.monotonic() + timeout_s
    while True:
        obs = obs_fn(cell_id)
        if obs.status == "observation_error":
            return obs
        if obs.is_confirmed_dead:
            if obs.status == "empty" and os.path.exists(cg_path):
                try:
                    os.rmdir(cg_path)
                except OSError:
                    pass
            return obs
        # Populated: issue kill signal
        if os.path.exists(kill_file):
            try:
                with open(kill_file, "w", encoding="utf-8") as f:
                    f.write("1\n")
            except OSError:
                pass
        else:
            subprocess.run(
                ["systemctl", "--user", "kill", "--signal=SIGKILL", unit],
                capture_output=True,
                text=True,
                check=False,
            )
        if time.monotonic() >= deadline:
            return obs_fn(cell_id)
        time.sleep(0.05)


# =============================================================================
# SQLite CAS Registry (with Collector Fencing, Validation Slot Leases & Journal)
# =============================================================================

class CellRegistryDB:
    """SQLite WAL-mode CAS-versioned registry with authoritative registry-host clock."""

    def __init__(self, db_path: str):
        self.db_path = os.path.abspath(db_path)

    def _connect(self) -> sqlite3.Connection:
        if not os.path.exists(self.db_path):
            raise RegistryUnreachable(f"registry db missing: {self.db_path}")
        try:
            conn = sqlite3.connect(self.db_path, timeout=30.0, isolation_level=None)
            conn.row_factory = sqlite3.Row
            conn.execute("PRAGMA busy_timeout=30000")
            conn.execute("PRAGMA journal_mode=WAL")
            conn.execute("PRAGMA synchronous=FULL")
            return conn
        except sqlite3.Error as exc:
            raise RegistryUnreachable(f"registry db error: {exc}") from exc

    def init_db(
        self,
        *,
        hub_path: str,
        cells_root: str,
        trash_root: str,
        validation_root: str,
        default_lease_ms: int = 600_000,
        renew_interval_ms: int = 60_000,
        salvage_ttl_ms: int = 259_200_000,
        candidate_orphan_grace_ms: int = 300_000,
        high_water_bytes: int = 10_737_418_240,
        max_cells: int = 2000,
        per_cell_max_bytes: int = 2_147_483_648,
        max_salvage_bytes: int = 52_428_800,
        validation_pool_size: int = 2,
        unit_namespace: Optional[str] = None,
        collector_lease_ms: int = 60_000,
        supervisor_uid: Optional[int] = None,
        supervisor_gid: Optional[int] = None,
        worker_uid: Optional[int] = None,
        worker_gid: Optional[int] = None,
        boundary_mode: str = "userns_and_ro_bind",
    ) -> None:
        os.makedirs(os.path.dirname(self.db_path), exist_ok=True)
        conn = sqlite3.connect(self.db_path, timeout=30.0, isolation_level=None)
        try:
            conn.execute("PRAGMA journal_mode=WAL")
            conn.execute("PRAGMA synchronous=FULL")
            conn.executescript(
                """
                CREATE TABLE IF NOT EXISTS meta (
                    key TEXT PRIMARY KEY,
                    value TEXT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS cells (
                    cell TEXT PRIMARY KEY,
                    task TEXT NOT NULL,
                    host TEXT NOT NULL,
                    path TEXT NOT NULL,
                    cgroup TEXT NOT NULL,
                    base TEXT NOT NULL,
                    state TEXT NOT NULL,
                    candidate TEXT,
                    candidate_ref TEXT,
                    salvage_ref TEXT,
                    salvage_expires_ms INTEGER,
                    hold_expires_ms INTEGER,
                    lease_expires_ms INTEGER NOT NULL,
                    created_ms INTEGER NOT NULL,
                    updated_ms INTEGER NOT NULL,
                    sealed_ms INTEGER,
                    reclaimed_ms INTEGER,
                    disk_bytes INTEGER NOT NULL DEFAULT 0,
                    collector_owner TEXT,
                    collector_fence INTEGER NOT NULL DEFAULT 0,
                    collector_lease_expires_ms INTEGER NOT NULL DEFAULT 0,
                    version INTEGER NOT NULL DEFAULT 1
                );
                CREATE TABLE IF NOT EXISTS queue_entries (
                    cell TEXT PRIMARY KEY,
                    candidate_ref TEXT NOT NULL,
                    commit_oid TEXT NOT NULL,
                    base_oid TEXT NOT NULL,
                    status TEXT NOT NULL,
                    enqueued_ms INTEGER NOT NULL,
                    updated_ms INTEGER NOT NULL
                );
                CREATE TABLE IF NOT EXISTS validation_slots (
                    slot_id TEXT PRIMARY KEY,
                    path TEXT NOT NULL,
                    holder TEXT,
                    lease_token TEXT,
                    lease_expires_ms INTEGER NOT NULL DEFAULT 0,
                    checked_out_commit TEXT,
                    checked_out_tree TEXT,
                    generation INTEGER NOT NULL DEFAULT 1
                );
                CREATE TABLE IF NOT EXISTS journal_ops (
                    op_id TEXT PRIMARY KEY,
                    op_type TEXT NOT NULL,
                    cell TEXT NOT NULL,
                    phase TEXT NOT NULL,
                    expected_head TEXT,
                    target_commit TEXT,
                    validated_tree TEXT,
                    members_json TEXT,
                    receipt_json TEXT,
                    updated_ms INTEGER NOT NULL
                );
                CREATE TABLE IF NOT EXISTS audit_log (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    ts_ms INTEGER NOT NULL,
                    cell TEXT NOT NULL,
                    role TEXT NOT NULL,
                    action TEXT NOT NULL,
                    reason TEXT NOT NULL,
                    dry_run INTEGER NOT NULL DEFAULT 0
                );
                CREATE TABLE IF NOT EXISTS metrics_counters (
                    key TEXT PRIMARY KEY,
                    value INTEGER NOT NULL DEFAULT 0
                );
                """
            )
            # Migrate existing DBs cleanly if collector_lease_expires_ms was absent
            cols = {r[1] for r in conn.execute("PRAGMA table_info(cells)").fetchall()}
            if "collector_lease_expires_ms" not in cols:
                conn.execute("ALTER TABLE cells ADD COLUMN collector_lease_expires_ms INTEGER NOT NULL DEFAULT 0")
            sup_uid = os.geteuid() if supervisor_uid is None else int(supervisor_uid)
            sup_gid = os.getegid() if supervisor_gid is None else int(supervisor_gid)
            wrk_uid = (65534 if sup_uid != 65534 else 65533) if worker_uid is None else int(worker_uid)
            wrk_gid = (65534 if sup_gid != 65534 else 65533) if worker_gid is None else int(worker_gid)
            ns = unit_namespace or hashlib.sha256(os.path.abspath(hub_path).encode("utf-8")).hexdigest()[:10]
            defaults = {
                "hub_path": os.path.abspath(hub_path),
                "cells_root": os.path.abspath(cells_root),
                "trash_root": os.path.abspath(trash_root),
                "validation_root": os.path.abspath(validation_root),
                "unit_namespace": ns,
                "supervisor_uid": str(sup_uid),
                "supervisor_gid": str(sup_gid),
                "worker_uid": str(wrk_uid),
                "worker_gid": str(wrk_gid),
                "boundary_mode": boundary_mode,
                "collector_lease_ms": str(collector_lease_ms),
                "healthy": "1",
                "clock_offset_ms": "0",
                "next_seq": "1",
                "entropy_seed": secrets.token_hex(16),
                "default_lease_ms": str(default_lease_ms),
                "renew_interval_ms": str(renew_interval_ms),
                "salvage_ttl_ms": str(salvage_ttl_ms),
                "candidate_orphan_grace_ms": str(candidate_orphan_grace_ms),
                "high_water_bytes": str(high_water_bytes),
                "max_cells": str(max_cells),
                "per_cell_max_bytes": str(per_cell_max_bytes),
                "max_salvage_bytes": str(max_salvage_bytes),
                "validation_pool_size": str(validation_pool_size),
            }
            for k, v in defaults.items():
                conn.execute("INSERT OR IGNORE INTO meta (key, value) VALUES (?, ?)", (k, v))
            for i in range(max(1, validation_pool_size)):
                sid = f"val-slot-{i}"
                spath = os.path.join(os.path.abspath(validation_root), sid)
                conn.execute(
                    "INSERT OR IGNORE INTO validation_slots (slot_id, path, lease_expires_ms, generation) "
                    "VALUES (?, ?, 0, 1)",
                    (sid, spath),
                )
            for ck in (
                "clean_merges",
                "textual_conflicts",
                "validation_failures",
                "reclaim_count",
                "reclaim_latency_sum_ms",
                "reclaim_latency_max_ms",
                "salvage_count",
                "salvage_bytes",
                "last_maint_ms",
            ):
                conn.execute("INSERT OR IGNORE INTO metrics_counters (key, value) VALUES (?, 0)", (ck,))
        finally:
            conn.close()
        try:
            os.chmod(self.db_path, 0o600)
        except OSError:
            pass

    def _get_meta(self, conn: sqlite3.Connection) -> dict[str, str]:
        rows = conn.execute("SELECT key, value FROM meta").fetchall()
        return {r["key"]: r["value"] for r in rows}

    def get_config(self) -> dict[str, str]:
        conn = self._connect()
        try:
            return self._get_meta(conn)
        finally:
            conn.close()

    def set_meta(self, key: str, value: str) -> None:
        conn = self._connect()
        try:
            conn.execute("BEGIN IMMEDIATE")
            conn.execute(
                "INSERT INTO meta (key, value) VALUES (?, ?) "
                "ON CONFLICT(key) DO UPDATE SET value = excluded.value",
                (key, str(value)),
            )
            conn.execute("COMMIT")
        except Exception:
            conn.execute("ROLLBACK")
            raise
        finally:
            conn.close()

    def _ensure_healthy(self, meta: dict[str, str]) -> None:
        if meta.get("healthy", "0") != "1":
            raise RegistryUnreachable("registry marked unhealthy (fail-closed)")

    def _now_ms(self, meta: dict[str, str]) -> int:
        offset = int(meta.get("clock_offset_ms", "0"))
        return int(time.time() * 1000) + offset

    def now_ms(self) -> int:
        conn = self._connect()
        try:
            meta = self._get_meta(conn)
            self._ensure_healthy(meta)
            return self._now_ms(meta)
        finally:
            conn.close()

    def advance_clock_ms(self, delta_ms: int) -> int:
        conn = self._connect()
        try:
            conn.execute("BEGIN IMMEDIATE")
            meta = self._get_meta(conn)
            new_off = int(meta.get("clock_offset_ms", "0")) + int(delta_ms)
            conn.execute("UPDATE meta SET value = ? WHERE key = 'clock_offset_ms'", (str(new_off),))
            conn.execute("COMMIT")
            return int(time.time() * 1000) + new_off
        except Exception:
            conn.execute("ROLLBACK")
            raise
        finally:
            conn.close()

    def _audit(
        self,
        conn: sqlite3.Connection,
        ts_ms: int,
        cell: str,
        role: str,
        action: str,
        reason: str,
        dry_run: bool = False,
    ) -> None:
        conn.execute(
            "INSERT INTO audit_log (ts_ms, cell, role, action, reason, dry_run) VALUES (?, ?, ?, ?, ?, ?)",
            (ts_ms, cell, role, action, reason, 1 if dry_run else 0),
        )

    def record_journal(
        self,
        *,
        op_id: str,
        op_type: str,
        cell: str,
        phase: str,
        expected_head: Optional[str] = None,
        target_commit: Optional[str] = None,
        validated_tree: Optional[str] = None,
        members: Optional[list[str]] = None,
        receipt: Optional[dict[str, Any]] = None,
    ) -> None:
        conn = self._connect()
        try:
            conn.execute("BEGIN IMMEDIATE")
            meta = self._get_meta(conn)
            now = self._now_ms(meta)
            conn.execute(
                """
                INSERT INTO journal_ops (
                    op_id, op_type, cell, phase, expected_head, target_commit,
                    validated_tree, members_json, receipt_json, updated_ms
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(op_id) DO UPDATE SET
                    phase = excluded.phase,
                    expected_head = COALESCE(excluded.expected_head, journal_ops.expected_head),
                    target_commit = COALESCE(excluded.target_commit, journal_ops.target_commit),
                    validated_tree = COALESCE(excluded.validated_tree, journal_ops.validated_tree),
                    members_json = COALESCE(excluded.members_json, journal_ops.members_json),
                    receipt_json = COALESCE(excluded.receipt_json, journal_ops.receipt_json),
                    updated_ms = excluded.updated_ms
                """,
                (
                    op_id, op_type, cell, phase, expected_head, target_commit, validated_tree,
                    json.dumps(members) if members is not None else None,
                    json.dumps(receipt, sort_keys=True) if receipt is not None else None,
                    now,
                ),
            )
            conn.execute("COMMIT")
        except Exception:
            conn.execute("ROLLBACK")
            raise
        finally:
            conn.close()

    def list_journal_ops(self, incomplete_only: bool = False) -> list[dict[str, Any]]:
        conn = self._connect()
        try:
            if incomplete_only:
                rows = conn.execute(
                    "SELECT * FROM journal_ops WHERE phase != 'completed' ORDER BY updated_ms ASC"
                ).fetchall()
            else:
                rows = conn.execute("SELECT * FROM journal_ops ORDER BY updated_ms ASC").fetchall()
            return [dict(r) for r in rows]
        finally:
            conn.close()

    def inc_counter(self, key: str, delta: int = 1) -> None:
        conn = self._connect()
        try:
            conn.execute("BEGIN IMMEDIATE")
            conn.execute(
                "INSERT INTO metrics_counters (key, value) VALUES (?, ?) "
                "ON CONFLICT(key) DO UPDATE SET value = value + excluded.value",
                (key, int(delta)),
            )
            conn.execute("COMMIT")
        except Exception:
            conn.execute("ROLLBACK")
            raise
        finally:
            conn.close()

    def set_counter_max(self, key: str, value: int) -> None:
        conn = self._connect()
        try:
            conn.execute("BEGIN IMMEDIATE")
            conn.execute(
                "INSERT INTO metrics_counters (key, value) VALUES (?, ?) "
                "ON CONFLICT(key) DO UPDATE SET value = MAX(value, excluded.value)",
                (key, int(value)),
            )
            conn.execute("COMMIT")
        except Exception:
            conn.execute("ROLLBACK")
            raise
        finally:
            conn.close()

    def get_cell(self, cell_id: str) -> Optional[dict[str, Any]]:
        conn = self._connect()
        try:
            row = conn.execute("SELECT * FROM cells WHERE cell = ?", (cell_id,)).fetchone()
            return dict(row) if row else None
        finally:
            conn.close()

    def list_cells(self, state: Optional[str] = None) -> list[dict[str, Any]]:
        conn = self._connect()
        try:
            if state:
                rows = conn.execute(
                    "SELECT * FROM cells WHERE state = ? ORDER BY created_ms ASC, cell ASC",
                    (state,),
                ).fetchall()
            else:
                rows = conn.execute("SELECT * FROM cells ORDER BY created_ms ASC, cell ASC").fetchall()
            return [dict(r) for r in rows]
        finally:
            conn.close()

    # -------------------------------------------------------------------------
    # Exclusive Validation Slot Leases in SQLite (P0-10 / C05)
    # -------------------------------------------------------------------------

    def acquire_validation_slot(
        self,
        *,
        holder: str,
        commit_oid: str,
        tree_oid: str,
        lease_ms: int = 120_000,
    ) -> dict[str, Any]:
        conn = self._connect()
        try:
            conn.execute("BEGIN IMMEDIATE")
            meta = self._get_meta(conn)
            self._ensure_healthy(meta)
            now = self._now_ms(meta)
            row = conn.execute(
                "SELECT * FROM validation_slots "
                "WHERE holder IS NULL OR lease_expires_ms <= ? "
                "ORDER BY slot_id ASC LIMIT 1",
                (now,),
            ).fetchone()
            if row is None:
                raise ValidationSlotBusy("all validation slots are exclusively leased")
            token = f"vlease-{secrets.token_hex(8)}"
            cur = conn.execute(
                "UPDATE validation_slots "
                "SET holder=?, lease_token=?, lease_expires_ms=?, checked_out_commit=?, checked_out_tree=? "
                "WHERE slot_id=? AND (holder IS NULL OR lease_expires_ms <= ?)",
                (holder, token, now + int(lease_ms), commit_oid, tree_oid, row["slot_id"], now),
            )
            if cur.rowcount != 1:
                raise ValidationSlotBusy(f"race acquiring validation slot {row['slot_id']}")
            slot = dict(conn.execute("SELECT * FROM validation_slots WHERE slot_id = ?", (row["slot_id"],)).fetchone())
            conn.execute("COMMIT")
            return slot
        except Exception:
            conn.execute("ROLLBACK")
            raise
        finally:
            conn.close()

    def release_validation_slot(self, *, slot_id: str, lease_token: str) -> bool:
        conn = self._connect()
        try:
            conn.execute("BEGIN IMMEDIATE")
            cur = conn.execute(
                "UPDATE validation_slots SET holder=NULL, lease_token=NULL, lease_expires_ms=0 "
                "WHERE slot_id=? AND lease_token=?",
                (slot_id, lease_token),
            )
            conn.execute("COMMIT")
            return cur.rowcount == 1
        except Exception:
            conn.execute("ROLLBACK")
            raise
        finally:
            conn.close()

    def allocate_cell_record(
        self,
        *,
        role: str,
        task: str,
        host: str,
        base: str,
        estimated_disk_bytes: int = 0,
        lease_ms: Optional[int] = None,
    ) -> dict[str, Any]:
        if role != "supervisor":
            raise UnauthorizedRole(f"role={role} cannot allocate cell")
        conn = self._connect()
        try:
            conn.execute("BEGIN IMMEDIATE")
            meta = self._get_meta(conn)
            self._ensure_healthy(meta)
            now = self._now_ms(meta)

            max_cells = int(meta["max_cells"])
            high_water = int(meta["high_water_bytes"])
            row = conn.execute(
                "SELECT COUNT(*) AS cnt, COALESCE(SUM(disk_bytes), 0) AS bytes "
                "FROM cells WHERE state != 'reclaimed'"
            ).fetchone()
            active_cnt = int(row["cnt"])
            used_bytes = int(row["bytes"])
            trash_bytes = _dir_size_bytes(meta["trash_root"])
            total_disk = used_bytes + trash_bytes
            if active_cnt >= max_cells:
                raise AdmissionRejected(f"active_cells={active_cnt} >= max_cells={max_cells}")
            if total_disk + estimated_disk_bytes >= high_water:
                raise AdmissionRejected(
                    f"projected_disk={total_disk + estimated_disk_bytes} >= high_water={high_water}"
                )

            seq = int(meta["next_seq"])
            seed = meta["entropy_seed"]
            while True:
                digest = hashlib.sha256(f"cell-id|{seed}|{seq}".encode("utf-8")).hexdigest()[:12]
                cell_id = f"c-{digest}"
                seq += 1
                exists = conn.execute("SELECT 1 FROM cells WHERE cell = ?", (cell_id,)).fetchone()
                if not exists:
                    break
            conn.execute("UPDATE meta SET value = ? WHERE key = 'next_seq'", (str(seq),))

            cells_root = meta["cells_root"]
            hub_path = meta["hub_path"]
            cell_path = os.path.join(cells_root, cell_id)
            validate_cell_path(cell_path, cells_root, hub_path)

            ttl = int(lease_ms) if lease_ms is not None else int(meta["default_lease_ms"])
            cgroup = cell_cgroup_unit(cell_id, unit_namespace=meta.get("unit_namespace"))
            conn.execute(
                """
                INSERT INTO cells (
                    cell, task, host, path, cgroup, base, state,
                    lease_expires_ms, created_ms, updated_ms, disk_bytes,
                    collector_owner, collector_fence, collector_lease_expires_ms, version
                ) VALUES (?, ?, ?, ?, ?, ?, 'created', ?, ?, ?, ?, NULL, 0, 0, 1)
                """,
                (cell_id, task, host, cell_path, cgroup, base, now + ttl, now, now, int(estimated_disk_bytes)),
            )
            self._audit(conn, now, cell_id, role, "create_cell", f"task={task} base={base}")
            rec = dict(conn.execute("SELECT * FROM cells WHERE cell = ?", (cell_id,)).fetchone())
            conn.execute("COMMIT")
            return rec
        except Exception:
            conn.execute("ROLLBACK")
            raise
        finally:
            conn.close()

    # -------------------------------------------------------------------------
    # Atomic Collector Lease-Version Fencing BEFORE any Signal/FS Mutation (P1-02)
    # -------------------------------------------------------------------------

    def claim_for_reclaim(
        self,
        *,
        role: str,
        cell_id: str,
        expected_version: int,
        collector_id: str,
        reason: str = "",
        collector_lease_ms: Optional[int] = None,
        takeover: bool = False,
    ) -> dict[str, Any]:
        """
        Atomically claim exclusive monotonic collector ownership BEFORE external host ops (P1-02).
        - A second collector CANNOT displace an active non-expired collector owner even if it
          supplies the current row version!
        - Takeover by a different collector requires BOTH an expired collector lease
          (`now >= collector_lease_expires_ms`) AND explicit `takeover=True`, with atomic
          `(version, collector_fence)` CAS bumping `collector_fence` monotonically.
        """
        if role != "collector":
            raise UnauthorizedRole(f"role={role} cannot claim_for_reclaim")
        conn = self._connect()
        try:
            conn.execute("BEGIN IMMEDIATE")
            meta = self._get_meta(conn)
            self._ensure_healthy(meta)
            now = self._now_ms(meta)

            row = conn.execute("SELECT * FROM cells WHERE cell = ?", (cell_id,)).fetchone()
            if row is None:
                raise CellError(f"cell not found: {cell_id}")
            rec = dict(row)
            if rec["version"] != expected_version:
                raise CasVersionMismatch(
                    f"claim_for_reclaim CAS mismatch on {cell_id}: expected={expected_version} actual={rec['version']}"
                )
            if rec["state"] == "reclaimed":
                conn.execute("COMMIT")
                return rec
            cur_state = rec["state"]
            if cur_state in ("created", "running"):
                if now < int(rec["lease_expires_ms"]):
                    raise InvalidTransition(f"refusing to claim live leased cell {cell_id} (expires={rec['lease_expires_ms']} > {now})")
                next_state = "abandoned"
            elif cur_state in ("submitted", "abandoned", "sealed"):
                next_state = cur_state
            else:
                raise InvalidTransition(f"cannot claim cell in state {cur_state}")

            cur_owner = rec.get("collector_owner")
            cur_fence = int(rec["collector_fence"])
            cur_col_exp = int(rec.get("collector_lease_expires_ms") or 0)
            if cur_owner is not None and cur_owner != collector_id:
                if now < cur_col_exp:
                    raise CollectorFenceMismatch(
                        f"cell {cell_id} actively owned by collector={cur_owner} "
                        f"(fence={cur_fence}, lease_expires_ms={cur_col_exp} > now={now}); "
                        f"refusing displacement by {collector_id}"
                    )
                if not takeover:
                    raise CollectorFenceMismatch(
                        f"cell {cell_id} owned by collector={cur_owner} (fence={cur_fence}); "
                        f"explicit takeover=True required after collector lease expiry"
                    )

            col_ttl = int(collector_lease_ms) if collector_lease_ms is not None else int(meta.get("collector_lease_ms", "60000"))
            new_col_exp = now + max(1, col_ttl)
            new_fence = cur_fence + 1
            cur = conn.execute(
                "UPDATE cells SET state=?, collector_owner=?, collector_fence=?, collector_lease_expires_ms=?, "
                "updated_ms=?, version=version+1 "
                "WHERE cell=? AND version=? AND collector_fence=?",
                (next_state, collector_id, new_fence, new_col_exp, now, cell_id, expected_version, cur_fence),
            )
            if cur.rowcount != 1:
                raise CasVersionMismatch(f"CAS race claiming {cell_id}")
            action_tag = "claim_takeover" if (cur_owner is not None and cur_owner != collector_id) else "claim_for_reclaim"
            self._audit(
                conn, now, cell_id, role, action_tag,
                f"collector={collector_id} prev_owner={cur_owner} fence={new_fence} exp={new_col_exp} {reason}",
            )
            updated = dict(conn.execute("SELECT * FROM cells WHERE cell = ?", (cell_id,)).fetchone())
            conn.execute("COMMIT")
            return updated
        except Exception:
            conn.execute("ROLLBACK")
            raise
        finally:
            conn.close()

    def verify_collector_ownership(
        self,
        *,
        cell_id: str,
        collector_id: str,
        expected_fence: int,
    ) -> dict[str, Any]:
        """Confirm `collector_id` still holds exclusive non-expired ownership at `expected_fence` before host ops."""
        conn = self._connect()
        try:
            meta = self._get_meta(conn)
            self._ensure_healthy(meta)
            now = self._now_ms(meta)
            row = conn.execute("SELECT * FROM cells WHERE cell = ?", (cell_id,)).fetchone()
            if row is None:
                raise CellError(f"cell not found: {cell_id}")
            rec = dict(row)
            if rec.get("collector_owner") != collector_id or int(rec["collector_fence"]) != int(expected_fence):
                raise CollectorFenceMismatch(
                    f"lost collector ownership on {cell_id}: expected=({collector_id}, fence={expected_fence}) "
                    f"actual=({rec.get('collector_owner')}, fence={rec['collector_fence']})"
                )
            col_exp = int(rec.get("collector_lease_expires_ms") or 0)
            if col_exp > 0 and now >= col_exp:
                raise CollectorFenceMismatch(
                    f"collector lease expired on {cell_id} for {collector_id} (fence={expected_fence}, exp={col_exp} <= {now})"
                )
            return rec
        finally:
            conn.close()

    def transition(
        self,
        *,
        role: str,
        cell_id: str,
        expected_version: int,
        target_state: str,
        reason: str = "",
        candidate: Optional[str] = None,
        candidate_ref: Optional[str] = None,
        salvage_ref: Optional[str] = None,
        cgroup_observation: Optional[CgroupObservation] = None,
        expected_fence: Optional[int] = None,
        collector_id: Optional[str] = None,
        disk_bytes: Optional[int] = None,
        lease_ms: Optional[int] = None,
    ) -> dict[str, Any]:
        conn = self._connect()
        try:
            conn.execute("BEGIN IMMEDIATE")
            meta = self._get_meta(conn)
            self._ensure_healthy(meta)
            now = self._now_ms(meta)

            row = conn.execute("SELECT * FROM cells WHERE cell = ?", (cell_id,)).fetchone()
            if row is None:
                raise CellError(f"cell not found: {cell_id}")
            rec = dict(row)
            if rec["version"] != expected_version:
                raise CasVersionMismatch(
                    f"cell={cell_id} expected_version={expected_version} actual={rec['version']}"
                )
            cur_state = rec["state"]

            if target_state == "running":
                if role != "supervisor":
                    raise UnauthorizedRole(f"role={role} cannot move to running")
                if rec["collector_owner"] is not None:
                    raise CollectorFenceMismatch(f"cell={cell_id} already fenced by collector={rec['collector_owner']}")
                if cur_state == "running":
                    conn.execute("COMMIT")
                    return rec
                if cur_state != "created":
                    raise InvalidTransition(f"{cur_state} -> running")
                if now >= rec["lease_expires_ms"]:
                    raise LeaseExpired(f"cell={cell_id} lease expired at {rec['lease_expires_ms']} <= {now}")
                ttl = int(lease_ms) if lease_ms is not None else int(meta["default_lease_ms"])
                new_exp = max(int(rec["lease_expires_ms"]), now + ttl)
                cur = conn.execute(
                    "UPDATE cells SET state='running', lease_expires_ms=?, updated_ms=?, version=version+1 "
                    "WHERE cell=? AND version=?",
                    (new_exp, now, cell_id, expected_version),
                )
            elif target_state == "submitted":
                if role != "supervisor":
                    raise UnauthorizedRole(f"role={role} cannot move to submitted")
                if rec["collector_owner"] is not None:
                    raise CollectorFenceMismatch(f"cell={cell_id} already fenced by collector={rec['collector_owner']}")
                if cur_state == "submitted" and rec["candidate"] == candidate:
                    conn.execute("COMMIT")
                    return rec
                if cur_state != "running":
                    raise InvalidTransition(f"{cur_state} -> submitted")
                if now >= rec["lease_expires_ms"]:
                    raise LeaseExpired(f"cell={cell_id} lease expired before submit")
                cref = candidate_ref or f"refs/candidates/{cell_id}"
                cur = conn.execute(
                    "UPDATE cells SET state='submitted', candidate=?, candidate_ref=?, updated_ms=?, version=version+1 "
                    "WHERE cell=? AND version=?",
                    (candidate, cref, now, cell_id, expected_version),
                )
                conn.execute(
                    "INSERT OR REPLACE INTO queue_entries (cell, candidate_ref, commit_oid, base_oid, status, enqueued_ms, updated_ms) "
                    "VALUES (?, ?, ?, ?, 'pending', ?, ?)",
                    (cell_id, cref, candidate or "", rec["base"], now, now),
                )
            elif target_state == "abandoned":
                if role not in ("supervisor", "collector"):
                    raise UnauthorizedRole(f"role={role} cannot move to abandoned")
                if cur_state == "abandoned":
                    conn.execute("COMMIT")
                    return rec
                if cur_state not in ("created", "running"):
                    raise InvalidTransition(f"{cur_state} -> abandoned")
                cur = conn.execute(
                    "UPDATE cells SET state='abandoned', updated_ms=?, version=version+1 "
                    "WHERE cell=? AND version=?",
                    (now, cell_id, expected_version),
                )
            elif target_state == "sealed":
                if role != "collector":
                    raise UnauthorizedRole(f"role={role} cannot seal")
                if cur_state == "sealed":
                    conn.execute("COMMIT")
                    return rec
                # P1-02: Require valid exclusive collector fence & owner match
                if expected_fence is None or expected_fence <= 0 or int(rec["collector_fence"]) != int(expected_fence) or rec.get("collector_owner") is None:
                    raise CollectorFenceMismatch(
                        f"seal requires matching collector_fence (expected={expected_fence}, actual={rec['collector_fence']}, owner={rec.get('collector_owner')})"
                    )
                if collector_id is not None and rec.get("collector_owner") != collector_id:
                    raise CollectorFenceMismatch(
                        f"seal collector mismatch: expected owner={collector_id}, actual={rec.get('collector_owner')}"
                    )
                # P0-12: Require positive CgroupObservation confirming absent/empty!
                if cgroup_observation is None:
                    raise ProcessObservationError(f"cell={cell_id} missing positive cgroup observation")
                if cgroup_observation.status == "observation_error":
                    raise ProcessObservationError(
                        f"cell={cell_id} cgroup observation failed: {cgroup_observation.error}"
                    )
                if not cgroup_observation.is_confirmed_dead:
                    raise ProcessesStillAlive(
                        f"cell={cell_id} still has processes: {cgroup_observation.pids}"
                    )
                if cur_state in ("created", "running") and now < rec["lease_expires_ms"]:
                    raise InvalidTransition(f"cannot seal live leased cell in {cur_state}")
                if cur_state == "reclaimed":
                    raise InvalidTransition("reclaimed -> sealed")
                sref = salvage_ref if salvage_ref is not None else rec["salvage_ref"]
                sexp = (now + int(meta["salvage_ttl_ms"])) if salvage_ref else rec["salvage_expires_ms"]
                cur = conn.execute(
                    "UPDATE cells SET state='sealed', salvage_ref=?, salvage_expires_ms=?, "
                    "sealed_ms=?, updated_ms=?, version=version+1 WHERE cell=? AND version=? AND collector_fence=?",
                    (sref, sexp, now, now, cell_id, expected_version, int(expected_fence)),
                )
            elif target_state == "reclaimed":
                if role != "collector":
                    raise UnauthorizedRole(f"role={role} cannot reclaim")
                if cur_state == "reclaimed":
                    conn.execute("COMMIT")
                    return rec
                if expected_fence is None or expected_fence <= 0 or int(rec["collector_fence"]) != int(expected_fence) or rec.get("collector_owner") is None:
                    raise CollectorFenceMismatch(
                        f"reclaim requires matching collector_fence (expected={expected_fence}, actual={rec['collector_fence']}, owner={rec.get('collector_owner')})"
                    )
                if collector_id is not None and rec.get("collector_owner") != collector_id:
                    raise CollectorFenceMismatch(
                        f"reclaim collector mismatch: expected owner={collector_id}, actual={rec.get('collector_owner')}"
                    )
                if cur_state != "sealed":
                    raise InvalidTransition(f"{cur_state} -> reclaimed (must seal first)")
                latency = max(0, now - int(rec["lease_expires_ms"]))
                cur = conn.execute(
                    "UPDATE cells SET state='reclaimed', disk_bytes=0, reclaimed_ms=?, updated_ms=?, version=version+1 "
                    "WHERE cell=? AND version=? AND collector_fence=?",
                    (now, now, cell_id, expected_version, int(expected_fence)),
                )
                conn.execute("UPDATE metrics_counters SET value = value + 1 WHERE key = 'reclaim_count'")
                conn.execute(
                    "UPDATE metrics_counters SET value = value + ? WHERE key = 'reclaim_latency_sum_ms'",
                    (latency,),
                )
                conn.execute(
                    "UPDATE metrics_counters SET value = MAX(value, ?) WHERE key = 'reclaim_latency_max_ms'",
                    (latency,),
                )
            else:
                raise InvalidTransition(f"unknown target state: {target_state}")

            if cur.rowcount != 1:
                raise CasVersionMismatch(f"CAS race on cell={cell_id}")
            if disk_bytes is not None and target_state != "reclaimed":
                conn.execute("UPDATE cells SET disk_bytes = ? WHERE cell = ?", (int(disk_bytes), cell_id))
            self._audit(conn, now, cell_id, role, f"transition:{target_state}", reason)
            updated = dict(conn.execute("SELECT * FROM cells WHERE cell = ?", (cell_id,)).fetchone())
            conn.execute("COMMIT")
            return updated
        except Exception:
            conn.execute("ROLLBACK")
            raise
        finally:
            conn.close()

    def renew_lease(
        self,
        *,
        role: str,
        cell_id: str,
        expected_version: int,
        disk_bytes: Optional[int] = None,
        lease_ms: Optional[int] = None,
    ) -> dict[str, Any]:
        if role != "supervisor":
            raise UnauthorizedRole(f"role={role} cannot renew lease")
        conn = self._connect()
        try:
            conn.execute("BEGIN IMMEDIATE")
            meta = self._get_meta(conn)
            self._ensure_healthy(meta)
            now = self._now_ms(meta)
            row = conn.execute("SELECT * FROM cells WHERE cell = ?", (cell_id,)).fetchone()
            if row is None:
                raise CellError(f"cell not found: {cell_id}")
            rec = dict(row)
            if rec["version"] != expected_version:
                raise CasVersionMismatch(f"cell={cell_id} version mismatch (expected={expected_version} actual={rec['version']})")
            if rec["collector_owner"] is not None:
                raise CollectorFenceMismatch(f"cell={cell_id} already fenced by collector={rec['collector_owner']}")
            if rec["state"] not in ("created", "running"):
                raise InvalidTransition(f"cannot renew lease in state={rec['state']}")
            if now >= rec["lease_expires_ms"]:
                raise LeaseExpired(f"cell={cell_id} already expired at {rec['lease_expires_ms']} <= {now}")
            ttl = int(lease_ms) if lease_ms is not None else int(meta["default_lease_ms"])
            dbytes = int(disk_bytes) if disk_bytes is not None else int(rec["disk_bytes"])
            cur = conn.execute(
                "UPDATE cells SET lease_expires_ms=?, disk_bytes=?, updated_ms=?, version=version+1 "
                "WHERE cell=? AND version=? AND collector_owner IS NULL",
                (now + ttl, dbytes, now, cell_id, expected_version),
            )
            if cur.rowcount != 1:
                raise CasVersionMismatch(f"CAS race renewing {cell_id}")
            updated = dict(conn.execute("SELECT * FROM cells WHERE cell = ?", (cell_id,)).fetchone())
            conn.execute("COMMIT")
            return updated
        except Exception:
            conn.execute("ROLLBACK")
            raise
        finally:
            conn.close()

    def set_debug_hold(self, *, role: str, cell_id: str, expected_version: int, hold_ms: int) -> dict[str, Any]:
        if role not in ("supervisor", "collector"):
            raise UnauthorizedRole(f"role={role} cannot set hold")
        conn = self._connect()
        try:
            conn.execute("BEGIN IMMEDIATE")
            meta = self._get_meta(conn)
            self._ensure_healthy(meta)
            now = self._now_ms(meta)
            cur = conn.execute(
                "UPDATE cells SET hold_expires_ms=?, updated_ms=?, version=version+1 "
                "WHERE cell=? AND version=? AND state != 'reclaimed'",
                (now + int(hold_ms), now, cell_id, expected_version),
            )
            if cur.rowcount != 1:
                raise CasVersionMismatch(f"cannot set hold on {cell_id} at v={expected_version}")
            updated = dict(conn.execute("SELECT * FROM cells WHERE cell = ?", (cell_id,)).fetchone())
            conn.execute("COMMIT")
            return updated
        except Exception:
            conn.execute("ROLLBACK")
            raise
        finally:
            conn.close()

    def update_disk_bytes(self, cell_id: str, disk_bytes: int) -> None:
        conn = self._connect()
        try:
            conn.execute("BEGIN IMMEDIATE")
            conn.execute("UPDATE cells SET disk_bytes = ? WHERE cell = ? AND state != 'reclaimed'", (int(disk_bytes), cell_id))
            conn.execute("COMMIT")
        except Exception:
            conn.execute("ROLLBACK")
            raise
        finally:
            conn.close()

    def expire_leases(self, role: str = "collector") -> list[str]:
        if role != "collector":
            raise UnauthorizedRole(f"role={role} cannot expire leases")
        conn = self._connect()
        expired: list[str] = []
        try:
            conn.execute("BEGIN IMMEDIATE")
            meta = self._get_meta(conn)
            self._ensure_healthy(meta)
            now = self._now_ms(meta)
            rows = conn.execute(
                "SELECT cell, version FROM cells WHERE state IN ('created', 'running') AND lease_expires_ms <= ?",
                (now,),
            ).fetchall()
            for r in rows:
                cur = conn.execute(
                    "UPDATE cells SET state='abandoned', updated_ms=?, version=version+1 "
                    "WHERE cell=? AND version=?",
                    (now, r["cell"], r["version"]),
                )
                if cur.rowcount == 1:
                    expired.append(r["cell"])
                    self._audit(conn, now, r["cell"], role, "expire_lease", "lease_expired_on_registry_clock")
            conn.execute("COMMIT")
            return expired
        except Exception:
            conn.execute("ROLLBACK")
            raise
        finally:
            conn.close()

    def get_queue_entry(self, cell_id: str) -> Optional[dict[str, Any]]:
        conn = self._connect()
        try:
            row = conn.execute("SELECT * FROM queue_entries WHERE cell = ?", (cell_id,)).fetchone()
            return dict(row) if row else None
        finally:
            conn.close()

    def list_queue_entries(self, status: Optional[str] = "pending") -> list[dict[str, Any]]:
        conn = self._connect()
        try:
            if status:
                rows = conn.execute(
                    "SELECT * FROM queue_entries WHERE status = ? ORDER BY enqueued_ms ASC, cell ASC",
                    (status,),
                ).fetchall()
            else:
                rows = conn.execute("SELECT * FROM queue_entries ORDER BY enqueued_ms ASC, cell ASC").fetchall()
            return [dict(r) for r in rows]
        finally:
            conn.close()

    def set_queue_status(self, cell_id: str, status: str) -> None:
        conn = self._connect()
        try:
            conn.execute("BEGIN IMMEDIATE")
            meta = self._get_meta(conn)
            now = self._now_ms(meta)
            conn.execute(
                "UPDATE queue_entries SET status = ?, updated_ms = ? WHERE cell = ?",
                (status, now, cell_id),
            )
            conn.execute("COMMIT")
        except Exception:
            conn.execute("ROLLBACK")
            raise
        finally:
            conn.close()


# =============================================================================
# Hub, Private-Object-Store Cells, Sandboxed Validation, Convergence & Collector
# =============================================================================

class WorktreeCellsManager:
    """Hardened orchestrator for bare hub, private-object cells, sandboxed validation, convergence & GC."""

    def __init__(
        self,
        root_dir: str,
        *,
        collector_id: Optional[str] = None,
        cgroup_observer: Optional[Callable[[str], CgroupObservation]] = None,
        unit_namespace: Optional[str] = None,
        worker_uid: Optional[int] = None,
        worker_gid: Optional[int] = None,
        use_userns: bool = True,
    ):
        self.root_dir = os.path.abspath(root_dir)
        self.hub_path = os.path.join(self.root_dir, "hub.git")
        self.cells_root = os.path.join(self.root_dir, "cells")
        self.trash_root = os.path.join(self.cells_root, ".trash")
        self.validation_root = os.path.join(self.root_dir, "validation")
        self.registry_path = os.path.join(self.root_dir, "registry.db")
        self.collector_id = collector_id or f"collector-{os.getpid()}-{secrets.token_hex(4)}"
        self._explicit_unit_namespace = unit_namespace
        self._default_unit_namespace = unit_namespace or hashlib.sha256(self.hub_path.encode("utf-8")).hexdigest()[:10]
        self._custom_cgroup_observer = cgroup_observer
        self.worker_uid = worker_uid
        self.worker_gid = worker_gid
        self.use_userns = use_userns
        self.db = CellRegistryDB(self.registry_path)

    @property
    def unit_namespace(self) -> str:
        if self._explicit_unit_namespace:
            return self._explicit_unit_namespace
        try:
            cfg = self.db.get_config()
            if cfg.get("unit_namespace"):
                return cfg["unit_namespace"]
        except RegistryUnreachable:
            pass
        return self._default_unit_namespace

    def cgroup_unit_for(self, cell_id: str) -> str:
        return cell_cgroup_unit(cell_id, unit_namespace=self.unit_namespace)

    def observe_cell_cgroup(self, cell_id: str) -> CgroupObservation:
        if self._custom_cgroup_observer is not None:
            return self._custom_cgroup_observer(cell_id)
        return observe_cgroup(cell_id, unit_namespace=self.unit_namespace)

    @property
    def cgroup_observer(self) -> Callable[[str], CgroupObservation]:
        return self.observe_cell_cgroup

    # -------------------------------------------------------------------------
    # Hub setup & Supervisor Privilege Boundary Provisioning (Sec 4, 5 & P0-09)
    # -------------------------------------------------------------------------

    def provision_supervisor_boundary(
        self,
        *,
        supervisor_uid: Optional[int] = None,
        supervisor_gid: Optional[int] = None,
        worker_uid: Optional[int] = None,
        worker_gid: Optional[int] = None,
        boundary_mode: Optional[str] = None,
    ) -> dict[str, Any]:
        """
        Enforce filesystem permission boundary on hub.git & registry.db and record the
        supervisor vs untrusted worker UID separation in registry metadata (P0-09).
        - `hub.git`, `objects/`, `refs/`, `hooks/`: mode 0700 (owner-only; zero group/world write).
        - `registry.db`: mode 0600 (owner-only; zero group/world write).
        - `worker_uid` MUST be distinct from `supervisor_uid` (separate Unix service account in
          multi-user deployments, or unprivileged userns UID 65534 via `bwrap --unshare-user`).
        """
        sup_uid = os.geteuid() if supervisor_uid is None else int(supervisor_uid)
        sup_gid = os.getegid() if supervisor_gid is None else int(supervisor_gid)
        wrk_uid = (
            self.worker_uid if worker_uid is None and self.worker_uid is not None else
            (65534 if sup_uid != 65534 else 65533) if worker_uid is None else int(worker_uid)
        )
        wrk_gid = (
            self.worker_gid if worker_gid is None and self.worker_gid is not None else
            (65534 if sup_gid != 65534 else 65533) if worker_gid is None else int(worker_gid)
        )
        if wrk_uid == sup_uid:
            raise SupervisorBoundaryError(
                f"worker_uid ({wrk_uid}) must differ from supervisor_uid ({sup_uid})"
            )
        mode_name = boundary_mode or ("unix_account_and_ro_bind" if not self.use_userns else "userns_and_ro_bind")
        for protected_dir in (
            self.hub_path,
            os.path.join(self.hub_path, "objects"),
            os.path.join(self.hub_path, "refs"),
            os.path.join(self.hub_path, "hooks"),
        ):
            if os.path.isdir(protected_dir) and not os.path.islink(protected_dir):
                os.chmod(protected_dir, 0o700)
        for db_file in (self.registry_path, f"{self.registry_path}-wal", f"{self.registry_path}-shm"):
            if os.path.isfile(db_file) and not os.path.islink(db_file):
                os.chmod(db_file, 0o600)
        if os.path.isfile(self.registry_path):
            self.db.set_meta("supervisor_uid", str(sup_uid))
            self.db.set_meta("supervisor_gid", str(sup_gid))
            self.db.set_meta("worker_uid", str(wrk_uid))
            self.db.set_meta("worker_gid", str(wrk_gid))
            self.db.set_meta("boundary_mode", mode_name)
        return {
            "supervisor_uid": sup_uid,
            "supervisor_gid": sup_gid,
            "worker_uid": wrk_uid,
            "worker_gid": wrk_gid,
            "boundary_mode": mode_name,
            "hub_mode": oct(os.lstat(self.hub_path).st_mode & 0o777) if os.path.exists(self.hub_path) else None,
            "registry_mode": oct(os.lstat(self.registry_path).st_mode & 0o777) if os.path.exists(self.registry_path) else None,
        }

    def verify_supervisor_boundary(
        self,
        *,
        cell_id: Optional[str] = None,
        expected_supervisor_uid: Optional[int] = None,
        require_distinct_worker_uid: bool = True,
    ) -> dict[str, Any]:
        """
        Fail-closed verification of the supervisor publication boundary (P0-09):
        1. Process MUST NOT run under CELL_ROLE=agent.
        2. Effective UID MUST match recorded supervisor_uid (and expected_supervisor_uid if given).
        3. hub.git, hub.git/objects, hub.git/refs, and registry.db MUST be non-symlinks owned by
           supervisor_uid with ZERO group/world write bits (`mode & 0o022 == 0`).
        4. Recorded worker_uid MUST differ from supervisor_uid when require_distinct_worker_uid=True.
        5. When cell_id is supplied: cell_path passes canonical non-symlink check, `.cell_objects`
           is a real non-symlink directory strictly inside cell_path (never pointing into hub/objects),
           and `.cell_objects/info/alternates` resolves strictly to `{hub_path}/objects`.
        """
        if os.environ.get("CELL_ROLE", "") == "agent":
            raise SupervisorBoundaryError("refusing supervisor operation from CELL_ROLE=agent context")
        cfg = self.db.get_config()
        euid = os.geteuid()
        rec_sup_uid = int(cfg.get("supervisor_uid", str(euid)))
        rec_wrk_uid = int(cfg.get("worker_uid", "-1"))
        if expected_supervisor_uid is not None and euid != int(expected_supervisor_uid):
            raise SupervisorBoundaryError(
                f"effective UID {euid} != expected supervisor UID {expected_supervisor_uid}"
            )
        if euid != rec_sup_uid:
            raise SupervisorBoundaryError(
                f"effective UID {euid} != provisioned supervisor_uid {rec_sup_uid}"
            )
        if require_distinct_worker_uid and (rec_wrk_uid < 0 or rec_wrk_uid == rec_sup_uid):
            raise SupervisorBoundaryError(
                f"untrusted worker_uid ({rec_wrk_uid}) is not distinct from supervisor_uid ({rec_sup_uid})"
            )

        for label, target in (
            ("hub.git", self.hub_path),
            ("hub.git/objects", os.path.join(self.hub_path, "objects")),
            ("hub.git/refs", os.path.join(self.hub_path, "refs")),
            ("registry.db", self.registry_path),
        ):
            try:
                st = os.lstat(target)
            except OSError as exc:
                raise SupervisorBoundaryError(f"protected path missing/inaccessible ({label}): {exc}") from exc
            if os.path.islink(target):
                raise SupervisorBoundaryError(f"protected path MUST NOT be a symlink: {target}")
            if st.st_uid != rec_sup_uid:
                raise SupervisorBoundaryError(
                    f"protected path {label} owned by UID {st.st_uid}, expected supervisor UID {rec_sup_uid}"
                )
            if (st.st_mode & 0o022) != 0:
                raise SupervisorBoundaryError(
                    f"protected path {label} has unsafe group/world write permissions: {oct(st.st_mode & 0o777)}"
                )

        if cell_id is not None:
            rec = self.db.get_cell(cell_id)
            if rec is None:
                raise CellError(f"cell not found: {cell_id}")
            cell_path = rec["path"]
            validate_cell_path(cell_path, self.cells_root, self.hub_path)
            cell_obj = os.path.join(cell_path, ".cell_objects")
            if not os.path.isdir(cell_obj) or os.path.islink(cell_obj):
                raise SupervisorBoundaryError(f"invalid private object dir for {cell_id}: {cell_obj}")
            real_cell = os.path.realpath(cell_path)
            real_obj = os.path.realpath(cell_obj)
            real_hub_obj = os.path.realpath(os.path.join(self.hub_path, "objects"))
            if real_obj == real_hub_obj or not real_obj.startswith(real_cell + os.sep):
                raise SupervisorBoundaryError(
                    f"private .cell_objects escapes cell boundary ({real_obj})"
                )
            alt_file = os.path.join(cell_obj, "info", "alternates")
            if not os.path.isfile(alt_file) or os.path.islink(alt_file):
                raise SupervisorBoundaryError(f"missing/invalid alternates file in {cell_id}")
            alt_lines = [ln.strip() for ln in Path(alt_file).read_text(encoding="utf-8").splitlines() if ln.strip()]
            if len(alt_lines) != 1 or os.path.realpath(alt_lines[0]) != real_hub_obj:
                raise SupervisorBoundaryError(
                    f"alternates mismatch in {cell_id}: got {alt_lines!r}, expected [{real_hub_obj!r}]"
                )

        return {
            "verified": True,
            "supervisor_uid": rec_sup_uid,
            "worker_uid": rec_wrk_uid,
            "boundary_mode": cfg.get("boundary_mode", "userns_and_ro_bind"),
        }

    def init_hub(
        self,
        *,
        high_water_bytes: int = 10_737_418_240,
        max_cells: int = 2000,
        default_lease_ms: int = 600_000,
        salvage_ttl_ms: int = 259_200_000,
        candidate_orphan_grace_ms: int = 300_000,
        max_salvage_bytes: int = 52_428_800,
        per_cell_max_bytes: int = 2_147_483_648,
        validation_pool_size: int = 2,
        collector_lease_ms: int = 60_000,
        unit_namespace: Optional[str] = None,
        worker_uid: Optional[int] = None,
        worker_gid: Optional[int] = None,
    ) -> dict[str, Any]:
        os.makedirs(self.cells_root, exist_ok=True)
        os.makedirs(self.trash_root, exist_ok=True)
        os.makedirs(self.validation_root, exist_ok=True)

        if not os.path.exists(self.hub_path):
            _run(["git", "init", "-q", "--bare", "-b", "main", self.hub_path])

        _run(["git", "-C", self.hub_path, "config", "gc.auto", "0"])
        _run(["git", "-C", self.hub_path, "config", "gc.pruneExpire", "3.days.ago"])
        hooks_dir = os.path.join(self.hub_path, "hooks")
        os.makedirs(hooks_dir, exist_ok=True)
        _run(["git", "-C", self.hub_path, "config", "core.hooksPath", hooks_dir])

        info_dir = os.path.join(self.hub_path, "info")
        os.makedirs(info_dir, exist_ok=True)
        exclude_file = os.path.join(info_dir, "exclude")
        existing = Path(exclude_file).read_text(encoding="utf-8") if os.path.exists(exclude_file) else ""
        additions = [line for line in DEFAULT_EXCLUDES if line not in existing]
        if additions:
            with open(exclude_file, "a", encoding="utf-8") as f:
                if existing and not existing.endswith("\n"):
                    f.write("\n")
                for line in additions:
                    f.write(line + "\n")

        hook_path = os.path.join(hooks_dir, "reference-transaction")
        with open(hook_path, "w", encoding="utf-8") as f:
            f.write(REFERENCE_TRANSACTION_HOOK)
        os.chmod(hook_path, 0o755)

        ns = unit_namespace or self._default_unit_namespace
        if unit_namespace:
            self._explicit_unit_namespace = unit_namespace
        sup_uid = os.geteuid()
        sup_gid = os.getegid()
        wrk_uid = (
            worker_uid if worker_uid is not None else
            self.worker_uid if self.worker_uid is not None else
            (65534 if sup_uid != 65534 else 65533)
        )
        wrk_gid = (
            worker_gid if worker_gid is not None else
            self.worker_gid if self.worker_gid is not None else
            (65534 if sup_gid != 65534 else 65533)
        )

        self.db.init_db(
            hub_path=self.hub_path,
            cells_root=self.cells_root,
            trash_root=self.trash_root,
            validation_root=self.validation_root,
            default_lease_ms=default_lease_ms,
            salvage_ttl_ms=salvage_ttl_ms,
            candidate_orphan_grace_ms=candidate_orphan_grace_ms,
            high_water_bytes=high_water_bytes,
            max_cells=max_cells,
            per_cell_max_bytes=per_cell_max_bytes,
            max_salvage_bytes=max_salvage_bytes,
            validation_pool_size=validation_pool_size,
            unit_namespace=ns,
            collector_lease_ms=collector_lease_ms,
            supervisor_uid=sup_uid,
            supervisor_gid=sup_gid,
            worker_uid=wrk_uid,
            worker_gid=wrk_gid,
            boundary_mode="userns_and_ro_bind" if self.use_userns else "unix_account_and_ro_bind",
        )
        boundary = self.provision_supervisor_boundary(
            supervisor_uid=sup_uid,
            supervisor_gid=sup_gid,
            worker_uid=wrk_uid,
            worker_gid=wrk_gid,
        )
        return {
            "hub_path": self.hub_path,
            "cells_root": self.cells_root,
            "trash_root": self.trash_root,
            "registry_path": self.registry_path,
            "unit_namespace": ns,
            "boundary": boundary,
        }

    def head_oid(self, ref: str = "refs/heads/main") -> str:
        res = _run(["git", "-C", self.hub_path, "rev-parse", ref])
        return res.stdout.strip()

    def cell_object_env(self, cell_path: str) -> dict[str, str]:
        """Environment routing cell Git object writes to private .cell_objects with RO hub alternates (P0-09)."""
        return {
            "GIT_OBJECT_DIRECTORY": os.path.join(cell_path, ".cell_objects"),
            "GIT_ALTERNATE_OBJECT_DIRECTORIES": os.path.join(self.hub_path, "objects"),
        }

    def _import_cell_objects_to_hub(self, cell_path: str, commit_oid: str, base_oid: str) -> None:
        """
        Supervisor/collector-owned strict object import (P0-09 / C04):
        Extracts objects reachable from `commit_oid` (not in `base_oid`) from the cell's private
        object directory and imports them into `hub.git/objects` via `unpack-objects --strict`.
        """
        # If commit already exists in hub (e.g. zero new commits or already imported), verify & return
        already = _run(["git", "-C", self.hub_path, "cat-file", "-e", commit_oid], check=False)
        if already.returncode == 0:
            return

        obj_env = self.cell_object_env(cell_path)
        rev_res = _run(
            ["git", "-C", cell_path, "rev-list", "--objects", commit_oid, "--not", base_oid],
            env=obj_env,
        )
        oids = [ln.split()[0] for ln in rev_res.stdout.splitlines() if ln.strip()]
        if not oids:
            # Verify commit exists in hub
            _run(["git", "-C", self.hub_path, "cat-file", "-e", commit_oid])
            return

        pack_env = os.environ.copy()
        pack_env["GIT_NO_LAZY_FETCH"] = "1"
        pack_env["LC_ALL"] = "C"
        pack_env["TZ"] = "UTC"
        pack_env.update(obj_env)

        pack_proc = subprocess.run(
            ["git", "-C", cell_path, "pack-objects", "--stdout", "-q"],
            input=("\n".join(oids) + "\n").encode("utf-8"),
            env=pack_env,
            capture_output=True,
            check=True,
            timeout=120.0,
        )
        unpack_env = os.environ.copy()
        unpack_env["GIT_NO_LAZY_FETCH"] = "1"
        unpack_env["LC_ALL"] = "C"
        unpack_env["TZ"] = "UTC"
        subprocess.run(
            ["git", "-C", self.hub_path, "unpack-objects", "--strict", "-q"],
            input=pack_proc.stdout,
            env=unpack_env,
            capture_output=True,
            check=True,
            timeout=120.0,
        )
        # Confirm strictly imported commit is valid in hub
        typ = _run(["git", "-C", self.hub_path, "cat-file", "-t", commit_oid]).stdout.strip()
        if typ != "commit":
            raise CellError(f"imported object {commit_oid} is {typ}, expected commit")

    # -------------------------------------------------------------------------
    # Cell creation (Sec 4 + P0-09 private object store)
    # -------------------------------------------------------------------------

    def create_cell(
        self,
        *,
        task: str,
        base: Optional[str] = None,
        host: str = "muninn",
        golden_build_dir: Optional[str] = None,
        lease_ms: Optional[int] = None,
        estimated_disk_bytes: int = 0,
    ) -> dict[str, Any]:
        base_oid = base or self.head_oid("refs/heads/main")
        rec = self.db.allocate_cell_record(
            role="supervisor",
            task=task,
            host=host,
            base=base_oid,
            estimated_disk_bytes=estimated_disk_bytes,
            lease_ms=lease_ms,
        )
        cell_id = rec["cell"]
        cell_path = rec["path"]

        cmd = [
            "git",
            "-c", "core.hooksPath=/dev/null",
            "-c", "core.fsmonitor=false",
            "-c", "core.symlinks=false",
            "-c", "filter.lfs.clean=",
            "-c", "filter.lfs.smudge=",
            "-c", "filter.lfs.process=",
            "-C", self.hub_path,
            "worktree", "add", "-q",
            "--detach",
            "--lock",
            "--reason", f"cell={cell_id}",
            cell_path,
            base_oid,
        ]
        last_err: Optional[Exception] = None
        for attempt in range(8):
            try:
                _run(cmd, env={"CELL_ROLE": "supervisor"})
                last_err = None
                break
            except subprocess.CalledProcessError as exc:
                last_err = exc
                if attempt < 7:
                    time.sleep(0.02 * (attempt + 1))
        if last_err is not None:
            try:
                self.db.transition(
                    role="supervisor",
                    cell_id=cell_id,
                    expected_version=rec["version"],
                    target_state="abandoned",
                    reason=f"worktree_add_failed:{last_err}",
                )
            except Exception:
                pass
            raise CellError(f"git worktree add failed for {cell_id}: {last_err}") from last_err

        wt_meta_dir = os.path.join(self.hub_path, "worktrees", cell_id)
        marker_path = os.path.join(wt_meta_dir, "cell.marker.json")
        with open(marker_path, "w", encoding="utf-8") as f:
            json.dump(
                {"cell": cell_id, "task": task, "base": base_oid, "created_ms": rec["created_ms"], "hub": self.hub_path},
                f,
                sort_keys=True,
            )

        # Private HOME, TMPDIR, and PRIVATE GIT OBJECT DIRECTORY (P0-09)
        cell_home = os.path.join(cell_path, ".cell_home")
        cell_tmp = os.path.join(cell_path, ".cell_tmp")
        cell_obj = os.path.join(cell_path, ".cell_objects")
        os.makedirs(cell_home, exist_ok=True)
        os.makedirs(cell_tmp, exist_ok=True)
        os.makedirs(os.path.join(cell_obj, "info"), exist_ok=True)
        os.makedirs(os.path.join(cell_obj, "pack"), exist_ok=True)
        with open(os.path.join(cell_obj, "info", "alternates"), "w", encoding="utf-8") as f:
            f.write(os.path.join(self.hub_path, "objects") + "\n")
        with open(os.path.join(cell_home, ".gitconfig"), "w", encoding="utf-8") as f:
            f.write("[user]\n\tname = cell-agent\n\temail = cell-agent@local\n")
            f.write("[safe]\n\tdirectory = *\n")

        if golden_build_dir and os.path.isdir(golden_build_dir):
            dst_build = os.path.join(cell_path, "_build")
            _run(["cp", "--reflink=auto", "-a", golden_build_dir, dst_build])

        disk_sz = max(estimated_disk_bytes, _dir_size_bytes(cell_path))
        self.db.update_disk_bytes(cell_id, disk_sz)
        rec["disk_bytes"] = disk_sz
        return rec

    # -------------------------------------------------------------------------
    # Process, Ref & Object-Store Isolation: bwrap + systemd-run cgroup (P0-09)
    # -------------------------------------------------------------------------

    def build_sandbox_argv(
        self,
        cell_id: str,
        cell_path: str,
        inner_cmd: list[str],
        *,
        memory_max_mb: int = 1024,
        memory_swap_max_mb: int = 256,
        tasks_max: int = 128,
        cpu_quota_pct: int = 200,
        use_cgroup: bool = True,
        moon_home: Optional[str] = None,
    ) -> list[str]:
        wt_meta = os.path.join(self.hub_path, "worktrees", cell_id)
        try:
            cfg = self.db.get_config()
            w_uid = int(cfg.get("worker_uid", "65534"))
            w_gid = int(cfg.get("worker_gid", "65534"))
        except RegistryUnreachable:
            w_uid = self.worker_uid if self.worker_uid is not None else 65534
            w_gid = self.worker_gid if self.worker_gid is not None else 65534
        bwrap_argv = [
            "bwrap",
            "--die-with-parent",
            "--new-session",
            "--unshare-pid",
            "--unshare-net",
        ]
        if self.use_userns:
            bwrap_argv += ["--unshare-user", "--uid", str(w_uid), "--gid", str(w_gid)]
        bwrap_argv += [
            "--clearenv",
            "--ro-bind", "/usr", "/usr",
            "--ro-bind", "/lib", "/lib",
            "--ro-bind", "/bin", "/bin",
            "--ro-bind", "/etc", "/etc",
            "--proc", "/proc",
            "--dev", "/dev",
            "--tmpfs", "/tmp",
            # P0-09: ENTIRE hub.git (including objects/, refs/, packed-refs, hooks, config) is READ-ONLY!
            # Only private worktrees/<cell_id>/ is RW; sibling worktree metadata hidden by tmpfs.
            "--ro-bind", self.hub_path, self.hub_path,
            "--tmpfs", os.path.join(self.hub_path, "worktrees"),
            "--bind", wt_meta, wt_meta,
            # Mount ONLY this cell (never cells_root!)
            "--bind", cell_path, cell_path,
        ]
        path_env = "/usr/bin:/bin"
        if moon_home and os.path.isdir(moon_home):
            bwrap_argv += ["--ro-bind", moon_home, moon_home, "--setenv", "MOON_HOME", moon_home]
            path_env = f"{moon_home}/bin:{path_env}"

        bwrap_argv += [
            "--setenv", "PATH", path_env,
            "--setenv", "HOME", os.path.join(cell_path, ".cell_home"),
            "--setenv", "TMPDIR", os.path.join(cell_path, ".cell_tmp"),
            "--setenv", "GIT_OBJECT_DIRECTORY", os.path.join(cell_path, ".cell_objects"),
            "--setenv", "GIT_ALTERNATE_OBJECT_DIRECTORIES", os.path.join(self.hub_path, "objects"),
            "--setenv", "LC_ALL", "C",
            "--setenv", "TZ", "UTC",
            "--setenv", "GIT_NO_LAZY_FETCH", "1",
            "--setenv", "CELL_ID", cell_id,
            "--setenv", "CELL_ROLE", "agent",
            "--chdir", cell_path,
        ] + inner_cmd

        if not use_cgroup:
            return bwrap_argv

        return [
            "systemd-run", "--user", "--scope",
            f"--unit={self.cgroup_unit_for(cell_id)}",
            "-p", f"MemoryMax={memory_max_mb}M",
            "-p", f"MemorySwapMax={memory_swap_max_mb}M",
            "-p", f"TasksMax={tasks_max}",
            "-p", f"CPUQuota={cpu_quota_pct}%",
            "--",
        ] + bwrap_argv

    def run_supervised_cell(
        self,
        cell_id: str,
        inner_cmd: list[str],
        *,
        renew_interval_s: float = 1.0,
        lease_ms: Optional[int] = None,
        timeout_s: Optional[float] = 120.0,
        auto_submit: bool = True,
        moon_home: Optional[str] = None,
        memory_max_mb: int = 1024,
        tasks_max: int = 128,
    ) -> dict[str, Any]:
        rec = self.db.get_cell(cell_id)
        if rec is None:
            raise CellError(f"cell not found: {cell_id}")
        rec = self.db.transition(
            role="supervisor",
            cell_id=cell_id,
            expected_version=rec["version"],
            target_state="running",
            reason="supervisor_start",
            lease_ms=lease_ms,
        )
        cfg = self.db.get_config()
        per_cell_max = int(cfg["per_cell_max_bytes"])
        argv = self.build_sandbox_argv(
            cell_id,
            rec["path"],
            inner_cmd,
            memory_max_mb=memory_max_mb,
            tasks_max=tasks_max,
            use_cgroup=True,
            moon_home=moon_home,
        )

        stop_evt = threading.Event()
        state_box: dict[str, Any] = {"version": rec["version"], "oversize": False, "lease_lost": False}

        proc = subprocess.Popen(argv, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)

        def _heartbeat() -> None:
            while not stop_evt.wait(renew_interval_s):
                if proc.poll() is not None:
                    return
                sz = _dir_size_bytes(rec["path"])
                if sz > per_cell_max:
                    state_box["oversize"] = True
                    kill_cell_cgroup(cell_id, observer=self.cgroup_observer, unit_namespace=self.unit_namespace)
                    return
                try:
                    updated = self.db.renew_lease(
                        role="supervisor",
                        cell_id=cell_id,
                        expected_version=state_box["version"],
                        disk_bytes=sz,
                        lease_ms=lease_ms,
                    )
                    state_box["version"] = updated["version"]
                except (LeaseExpired, CasVersionMismatch, CollectorFenceMismatch, InvalidTransition):
                    state_box["lease_lost"] = True
                    kill_cell_cgroup(cell_id, observer=self.cgroup_observer, unit_namespace=self.unit_namespace)
                    return
                except RegistryUnreachable:
                    pass

        hb_thread = threading.Thread(target=_heartbeat, daemon=True)
        hb_thread.start()
        timed_out = False
        try:
            stdout, stderr = proc.communicate(timeout=timeout_s)
        except subprocess.TimeoutExpired:
            timed_out = True
            kill_cell_cgroup(cell_id, observer=self.cgroup_observer, unit_namespace=self.unit_namespace)
            stdout, stderr = proc.communicate()
        finally:
            stop_evt.set()
            hb_thread.join(timeout=2.0)

        rc = proc.returncode
        kill_cell_cgroup(cell_id, observer=self.cgroup_observer, unit_namespace=self.unit_namespace)

        if rc == 0 and not timed_out and not state_box["oversize"] and not state_box["lease_lost"] and auto_submit:
            final_rec = self.supervisor_publish(
                cell_id,
                expected_version=state_box["version"],
                reason="clean_exit_submitted",
                disk_bytes=_dir_size_bytes(rec["path"]),
            )
            return {
                "cell": cell_id,
                "returncode": rc,
                "state": final_rec["state"],
                "candidate": final_rec["candidate"],
                "stdout": stdout,
                "stderr": stderr,
            }
        else:
            reason = (
                "timeout" if timed_out else
                "per_cell_disk_limit" if state_box["oversize"] else
                "lease_lost" if state_box["lease_lost"] else
                f"exit_{rc}"
            )
            try:
                final_rec = self.db.transition(
                    role="supervisor",
                    cell_id=cell_id,
                    expected_version=state_box["version"],
                    target_state="abandoned",
                    reason=reason,
                    disk_bytes=_dir_size_bytes(rec["path"]),
                )
                final_state = final_rec["state"]
            except CellError:
                cur = self.db.get_cell(cell_id)
                final_state = cur["state"] if cur else "unknown"
            return {
                "cell": cell_id,
                "returncode": rc,
                "state": final_state,
                "candidate": None,
                "reason": reason,
                "stdout": stdout,
                "stderr": stderr,
            }

    def supervisor_publish(
        self,
        cell_id: str,
        *,
        expected_version: Optional[int] = None,
        expected_supervisor_uid: Optional[int] = None,
        require_distinct_worker_uid: bool = True,
        reason: str = "supervisor_publish",
        disk_bytes: Optional[int] = None,
    ) -> dict[str, Any]:
        """
        Dedicated supervisor publication boundary helper (P0-09):
        1. Enforces `verify_supervisor_boundary` (supervisor UID, 0700/0600 hub & registry
           permissions, non-agent context, distinct worker UID, canonical private .cell_objects).
        2. Strictly imports reachable private objects into hub.git via `unpack-objects --strict`.
        3. Atomically creates `refs/candidates/<cell>` (new-ref CAS) and CAS-transitions to `submitted`.
        """
        self.verify_supervisor_boundary(
            cell_id=cell_id,
            expected_supervisor_uid=expected_supervisor_uid,
            require_distinct_worker_uid=require_distinct_worker_uid,
        )
        rec = self.db.get_cell(cell_id)
        if rec is None:
            raise CellError(f"cell not found: {cell_id}")
        if rec["state"] == "created":
            rec = self.db.transition(
                role="supervisor",
                cell_id=cell_id,
                expected_version=expected_version if expected_version is not None else rec["version"],
                target_state="running",
                reason="implicit_start",
            )
            obs_ver = rec["version"]
        else:
            obs_ver = expected_version if expected_version is not None else rec["version"]
        commit_oid = _run(
            ["git", "-C", rec["path"], "rev-parse", "HEAD"],
            env=self.cell_object_env(rec["path"]),
        ).stdout.strip()
        op_id = f"submit-{cell_id}"
        self.db.record_journal(op_id=op_id, op_type="submit", cell=cell_id, phase="importing", target_commit=commit_oid)
        self._import_cell_objects_to_hub(rec["path"], commit_oid, rec["base"])
        self.db.record_journal(op_id=op_id, op_type="submit", cell=cell_id, phase="ref_publishing", target_commit=commit_oid)
        _run(
            ["git", "-C", self.hub_path, "update-ref", f"refs/candidates/{cell_id}", commit_oid, ""],
            env={"CELL_ROLE": "supervisor"},
        )
        updated = self.db.transition(
            role="supervisor",
            cell_id=cell_id,
            expected_version=obs_ver,
            target_state="submitted",
            candidate=commit_oid,
            candidate_ref=f"refs/candidates/{cell_id}",
            reason=reason,
            disk_bytes=disk_bytes,
        )
        self.db.record_journal(op_id=op_id, op_type="submit", cell=cell_id, phase="completed", target_commit=commit_oid)
        return updated

    def publish_candidate_external(self, cell_id: str) -> dict[str, Any]:
        """Compatibility alias delegating directly to the hardened `supervisor_publish` boundary."""
        return self.supervisor_publish(cell_id)

    # -------------------------------------------------------------------------
    # Fenced Single-Collector Mark-and-Sweep GC & 8-Step Reclaim (P0-12, P1-02)
    # -------------------------------------------------------------------------

    def _salvage_cell(self, cell_id: str, cell_path: str, base_oid: str, max_salvage_bytes: int) -> tuple[Optional[str], int]:
        """Salvage modified + untracked files (excluding _build/ and capped size), strictly importing to hub."""
        if not os.path.isdir(cell_path):
            return None, 0
        obj_env = self.cell_object_env(cell_path)
        st = _run(["git", "-C", cell_path, "status", "--porcelain", "--untracked-files=all"], env=obj_env, check=False)
        if st.returncode != 0 or not st.stdout.strip():
            return None, 0

        staged_bytes = 0
        staged_any = False
        skipped_oversize: list[str] = []
        lines = [ln for ln in st.stdout.splitlines() if len(ln) >= 4]
        for ln in lines:
            rel = ln[3:].strip()
            if " -> " in rel:
                rel = rel.split(" -> ", 1)[1].strip()
            rel = rel.strip('"')
            if any(rel == ex.rstrip("/") or rel.startswith(ex) for ex in DEFAULT_EXCLUDES):
                continue
            full = os.path.join(cell_path, rel)
            if os.path.exists(full) and not os.path.islink(full) and os.path.isfile(full):
                fsize = os.path.getsize(full)
                if staged_bytes + fsize > max_salvage_bytes:
                    skipped_oversize.append(f"{rel} ({fsize}B)")
                    continue
                staged_bytes += fsize
                _run(["git", "-C", cell_path, "add", "--", rel], env=obj_env, check=False)
                staged_any = True
            elif not os.path.exists(full):
                _run(["git", "-C", cell_path, "add", "-u", "--", rel], env=obj_env, check=False)
                staged_any = True

        if not staged_any:
            return None, 0

        msg = f"salvage {cell_id}"
        if skipped_oversize:
            msg += "\n\nskipped_oversize: " + ", ".join(skipped_oversize[:20])
        commit_env = {
            **obj_env,
            "GIT_AUTHOR_NAME": "cell-collector",
            "GIT_AUTHOR_EMAIL": "collector@local",
            "GIT_COMMITTER_NAME": "cell-collector",
            "GIT_COMMITTER_EMAIL": "collector@local",
            "CELL_ROLE": "collector",
        }
        c_res = _run(
            ["git", "-C", cell_path, "-c", "core.hooksPath=/dev/null", "commit", "-q", "-m", msg],
            env=commit_env,
            check=False,
        )
        if c_res.returncode != 0:
            return None, 0
        salvage_oid = _run(["git", "-C", cell_path, "rev-parse", "HEAD"], env=obj_env).stdout.strip()
        # Import salvage objects strictly into hub before setting refs/salvage/<cell>
        self._import_cell_objects_to_hub(cell_path, salvage_oid, base_oid)
        salvage_ref = f"refs/salvage/{cell_id}"
        _run(
            ["git", "-C", self.hub_path, "update-ref", salvage_ref, salvage_oid],
            env={"CELL_ROLE": "collector"},
        )
        self.db.inc_counter("salvage_count", 1)
        self.db.inc_counter("salvage_bytes", staged_bytes)
        return salvage_ref, staged_bytes

    def reclaim_cell(
        self,
        cell_id: str,
        *,
        reason: str = "reclaim",
        dry_run: bool = False,
        drop_candidate_ref: bool = False,
        allow_unregistered: bool = False,
        unregistered_path: Optional[str] = None,
        expected_version: Optional[int] = None,
        takeover: bool = False,
    ) -> dict[str, Any]:
        """
        Hardened 8-step idempotent reclaim sequence (P0-12 & P1-02):
        0. Claim & fence exclusive monotonic collector ownership in SQLite BEFORE any signal or FS mutation!
        1. Verify ownership, kill cgroup & require POSITIVE CgroupObservation (`absent` or `empty` — fail closed on I/O error!)
        2. Salvage unsubmitted changes (importing objects strictly to hub) -> CAS-mark Sealed (verifying fence & owner)
        3. Verify ownership & git worktree unlock (NEVER remove -f -f)
        4. Atomic quarantine rename to .trash
        5. git worktree prune (checked — never silently ignore prune failure!)
        6. Synchronous trash deletion before Reclaimed (so Reclaimed never lies about remaining trash!)
        7. Drop refs (if requested)
        8. CAS-mark Reclaimed (verifying fence & owner) & close journal!
        """
        cfg = self.db.get_config()
        if cfg.get("healthy", "0") != "1":
            raise RegistryUnreachable("collector fail-closed: registry unhealthy")
        rec = self.db.get_cell(cell_id)
        if rec is None and not allow_unregistered:
            raise CellError(f"cell not found in registry: {cell_id}")

        if dry_run:
            return {
                "cell": cell_id,
                "dry_run": True,
                "reason": reason,
                "planned_steps": [
                    "claim_fence", "kill_cgroup", "salvage", "seal",
                    "unlock", "quarantine", "prune_metadata", "delete_trash",
                    "drop_refs", "mark_reclaimed",
                ],
            }

        steps_done: list[str] = []
        op_id = f"reclaim-{cell_id}"
        fence: Optional[int] = None

        # Step 0 (P1-02): Atomically claim exclusive monotonic collector ownership BEFORE signaling or FS edits!
        if rec is not None:
            if rec["state"] == "reclaimed":
                return {"cell": cell_id, "dry_run": False, "salvage_ref": rec.get("salvage_ref"), "steps": [], "state": "reclaimed"}
            obs_ver = expected_version if expected_version is not None else int(rec["version"])
            rec = self.db.claim_for_reclaim(
                role="collector",
                cell_id=cell_id,
                expected_version=obs_ver,
                collector_id=self.collector_id,
                reason=reason,
                takeover=takeover,
            )
            fence = int(rec["collector_fence"])
            cell_path = rec["path"]
            steps_done.append(f"claim_fence:{fence}")
            self.db.record_journal(op_id=op_id, op_type="reclaim", cell=cell_id, phase="claimed")
        else:
            cell_path = unregistered_path or os.path.join(self.cells_root, cell_id)

        def _assert_still_owner() -> None:
            if rec is not None and fence is not None:
                self.db.verify_collector_ownership(
                    cell_id=cell_id,
                    collector_id=self.collector_id,
                    expected_fence=fence,
                )

        # Step 1 (P0-12): Verify collector ownership, kill cgroup & require POSITIVE confirmation of dead/empty cgroup!
        _assert_still_owner()
        obs = kill_cell_cgroup(cell_id, observer=self.cgroup_observer, unit_namespace=self.unit_namespace)
        if obs.status == "observation_error":
            self.db.record_journal(op_id=op_id, op_type="reclaim", cell=cell_id, phase="blocked_obs_error")
            raise ProcessObservationError(
                f"refusing to reclaim {cell_id}: cgroup observation error ({obs.error}); recoverable state retained"
            )
        if not obs.is_confirmed_dead:
            raise ProcessesStillAlive(f"cell={cell_id} still has processes in cgroup: {obs.pids}")
        steps_done.append(f"kill_cgroup:{obs.status}")
        self.db.record_journal(op_id=op_id, op_type="reclaim", cell=cell_id, phase="killed")

        # Step 2: Salvage unsubmitted changes (if never submitted) & CAS-mark Sealed
        salvage_ref: Optional[str] = None
        if rec is not None:
            _assert_still_owner()
            was_submitted = (rec["candidate"] is not None) or (rec["state"] == "submitted")
            if not was_submitted and rec["salvage_ref"] is None and os.path.isdir(cell_path):
                salvage_ref, _ = self._salvage_cell(cell_id, cell_path, rec["base"], int(cfg["max_salvage_bytes"]))
                if salvage_ref:
                    steps_done.append(f"salvage:{salvage_ref}")
            if rec["state"] not in ("sealed", "reclaimed"):
                rec = self.db.transition(
                    role="collector",
                    cell_id=cell_id,
                    expected_version=rec["version"],
                    target_state="sealed",
                    cgroup_observation=obs,
                    expected_fence=fence,
                    collector_id=self.collector_id,
                    salvage_ref=salvage_ref,
                    reason=reason,
                )
                steps_done.append("seal")
                self.db.record_journal(op_id=op_id, op_type="reclaim", cell=cell_id, phase="sealed")

        # Step 3: Verify ownership & unlock worktree deliberately (NEVER `remove -f -f`)
        _assert_still_owner()
        wt_meta = os.path.join(self.hub_path, "worktrees", cell_id)
        if os.path.isdir(wt_meta):
            if os.path.exists(os.path.join(wt_meta, "locked")):
                _run(["git", "-C", self.hub_path, "worktree", "unlock", cell_path], check=False)
                lock_file = os.path.join(wt_meta, "locked")
                if os.path.exists(lock_file) and os.path.exists(os.path.join(wt_meta, "cell.marker.json")):
                    os.remove(lock_file)
            steps_done.append("unlock")

        # Step 4: Verify ownership & atomic quarantine rename into .trash on the same volume
        _assert_still_owner()
        trash_dst: Optional[str] = None
        if os.path.exists(cell_path):
            os.makedirs(self.trash_root, exist_ok=True)
            trash_dst = os.path.join(self.trash_root, f"{cell_id}.{os.getpid()}.{time.time_ns()}")
            os.rename(cell_path, trash_dst)
            steps_done.append("quarantine")
            self.db.record_journal(op_id=op_id, op_type="reclaim", cell=cell_id, phase="quarantined")

        # Step 5: Drop hub worktree metadata via `git worktree prune` (checked!)
        _assert_still_owner()
        _run(["git", "-C", self.hub_path, "worktree", "prune"], check=True)
        steps_done.append("prune_metadata")
        self.db.record_journal(op_id=op_id, op_type="reclaim", cell=cell_id, phase="pruned")

        # Step 6: Delete quarantined directory (including any prior crash-leftover `.trash/<cell_id>.*`)
        # synchronously BEFORE marking Reclaimed (`invReclaimedClean` across restarts!)
        _assert_still_owner()
        deleted_any_trash = False
        if trash_dst and os.path.exists(trash_dst):
            shutil.rmtree(trash_dst, ignore_errors=False)
            deleted_any_trash = True
        if os.path.isdir(self.trash_root):
            prefix = f"{cell_id}."
            for entry in os.listdir(self.trash_root):
                if entry.startswith(prefix):
                    leftover = os.path.join(self.trash_root, entry)
                    if os.path.exists(leftover):
                        shutil.rmtree(leftover, ignore_errors=False)
                        deleted_any_trash = True
        if deleted_any_trash:
            steps_done.append("delete_trash")

        # Step 7: Drop candidate ref if explicitly requested
        if drop_candidate_ref:
            _assert_still_owner()
            _run(
                ["git", "-C", self.hub_path, "update-ref", "-d", f"refs/candidates/{cell_id}"],
                env={"CELL_ROLE": "collector"},
                check=False,
            )
            steps_done.append("drop_refs")

        # Step 8: CAS-mark Reclaimed in registry (verifying fence & owner) & complete journal
        if rec is not None and rec["state"] != "reclaimed":
            rec = self.db.transition(
                role="collector",
                cell_id=cell_id,
                expected_version=rec["version"],
                target_state="reclaimed",
                expected_fence=fence,
                collector_id=self.collector_id,
                reason=reason,
            )
            steps_done.append("mark_reclaimed")
        self.db.record_journal(op_id=op_id, op_type="reclaim", cell=cell_id, phase="completed")

        return {
            "cell": cell_id,
            "dry_run": False,
            "salvage_ref": salvage_ref or (rec["salvage_ref"] if rec else None),
            "collector_fence": fence,
            "steps": steps_done,
            "state": rec["state"] if rec else "unregistered_reclaimed",
        }

    def expire_salvage_refs(self, *, dry_run: bool = False) -> list[str]:
        cfg = self.db.get_config()
        if cfg.get("healthy", "0") != "1":
            raise RegistryUnreachable("fail-closed: registry unhealthy")
        now = self.db.now_ms()
        dropped: list[str] = []
        for rec in self.db.list_cells():
            sref = rec.get("salvage_ref")
            sexp = rec.get("salvage_expires_ms")
            if sref and sexp is not None and now >= int(sexp):
                if not dry_run:
                    res = _run(["git", "-C", self.hub_path, "show-ref", "--verify", "--quiet", sref], check=False)
                    if res.returncode == 0:
                        _run(["git", "-C", self.hub_path, "update-ref", "-d", sref], env={"CELL_ROLE": "collector"})
                dropped.append(sref)
        return dropped

    def run_hub_gc(self, *, prune_now: bool = False) -> int:
        t0 = time.monotonic()
        if prune_now:
            _run(
                ["git", "-C", self.hub_path, "reflog", "expire", "--expire-unreachable=now", "--all"],
                env={"CELL_ROLE": "collector"},
                check=False,
            )
            _run(["git", "-C", self.hub_path, "gc", "-q", "--prune=now"], env={"CELL_ROLE": "collector"})
        else:
            _run(["git", "-C", self.hub_path, "gc", "-q", "--prune=3.days.ago"], env={"CELL_ROLE": "collector"})
        elapsed_ms = int((time.monotonic() - t0) * 1000)
        self.db.set_counter_max("last_maint_ms", elapsed_ms)
        return elapsed_ms

    # -------------------------------------------------------------------------
    # Bidirectional Reconciliation — ALL 7 rows (with Positive Process Observation)
    # -------------------------------------------------------------------------

    def _parse_porcelain_worktrees(self) -> list[dict[str, Any]]:
        res = _run(["git", "-C", self.hub_path, "worktree", "list", "--porcelain"])
        entries: list[dict[str, Any]] = []
        cur: dict[str, Any] = {}
        for line in res.stdout.splitlines():
            if not line.strip():
                if cur:
                    entries.append(cur)
                    cur = {}
                continue
            if line.startswith("worktree "):
                cur["path"] = line[len("worktree "):].strip()
            elif line == "bare":
                cur["bare"] = True
            elif line == "locked":
                cur["locked"] = True
                cur["lock_reason"] = ""
            elif line.startswith("locked "):
                cur["locked"] = True
                cur["lock_reason"] = line[len("locked "):].strip()
            elif line.startswith("prunable"):
                cur["prunable"] = True
        if cur:
            entries.append(cur)
        return entries

    def _inspect_worktree_marker(self, wt_path: str, lock_reason: str) -> tuple[bool, Optional[str], Optional[str]]:
        wt_meta_root = os.path.join(self.hub_path, "worktrees")
        if os.path.isdir(wt_meta_root):
            for name in os.listdir(wt_meta_root):
                mdir = os.path.join(wt_meta_root, name)
                gitdir_file = os.path.join(mdir, "gitdir")
                if not os.path.isfile(gitdir_file):
                    continue
                try:
                    recorded = Path(gitdir_file).read_text(encoding="utf-8").strip()
                except OSError:
                    continue
                if os.path.normpath(os.path.dirname(recorded)) == os.path.normpath(wt_path):
                    marker_file = os.path.join(mdir, "cell.marker.json")
                    if os.path.isfile(marker_file):
                        try:
                            data = json.loads(Path(marker_file).read_text(encoding="utf-8"))
                            return True, str(data.get("cell", name)), name
                        except Exception:
                            return True, name, name
                    if lock_reason.startswith("cell="):
                        return True, lock_reason.split("=", 1)[1].strip(), name
                    return False, None, name
        if lock_reason.startswith("cell="):
            cid = lock_reason.split("=", 1)[1].strip()
            return True, cid, cid
        return False, None, None

    def reconcile(self, *, dry_run: bool = False) -> dict[str, Any]:
        """
        One complete bidirectional reconciliation pass (Sec 9 p.12 — all 7 rows + P0-12 / P1-02).
        - Fail-closed if registry is unhealthy.
        - NEVER seals/reclaims on cgroup observation error or missing dir with live processes!
        - NEVER touches hand-made worktrees without a cell marker!
        """
        cfg = self.db.get_config()
        if cfg.get("healthy", "0") != "1":
            raise RegistryUnreachable("collector fail-closed: registry unhealthy during reconcile")
        now = self.db.now_ms()
        grace_ms = int(cfg["candidate_orphan_grace_ms"])

        if not dry_run:
            self.db.expire_leases("collector")

        records = {r["cell"]: r for r in self.db.list_cells()}
        pending_queue = {q["cell"] for q in self.db.list_queue_entries("pending")}

        def _is_live(cid: Optional[str]) -> bool:
            if not cid or cid not in records:
                return False
            r = records[cid]
            return r["state"] in ("created", "running") and now < int(r["lease_expires_ms"])

        def _has_hold(cid: Optional[str]) -> bool:
            if not cid or cid not in records:
                return False
            exp = records[cid].get("hold_expires_ms")
            return exp is not None and now < int(exp)

        findings: list[dict[str, Any]] = []

        # Row 5: Control groups in app.slice belonging ONLY to THIS registry's unique unit namespace!
        # NEVER enumerate or kill scopes owned by another registry's namespace (P1-02 multi-registry isolation).
        ns = self.unit_namespace
        ns_prefix = f"cell-{ns}-"
        app_slice = user_app_slice_cgroup_dir()
        if os.path.isdir(app_slice):
            for entry in os.listdir(app_slice):
                if entry.startswith(ns_prefix) and entry.endswith(".scope"):
                    cid = entry[len(ns_prefix):-len(".scope")]
                    if not _is_live(cid):
                        obs = self.observe_cell_cgroup(cid)
                        if obs.status == "observation_error":
                            findings.append({
                                "kind": "process_observation_error",
                                "target": cid,
                                "action": "retain_recoverable_state",
                                "repaired": False,
                            })
                            continue
                        findings.append({
                            "kind": "orphan_cgroup",
                            "target": cid,
                            "action": "kill_and_remove_cgroup",
                            "repaired": not dry_run,
                        })
                        if not dry_run:
                            kill_cell_cgroup(cid, observer=self.cgroup_observer, unit_namespace=ns)

        # Rows 1, 2, 4: Inspect git worktrees
        known_wt_paths: set[str] = set()
        for wt in self._parse_porcelain_worktrees():
            if wt.get("bare"):
                continue
            wpath = os.path.normpath(wt["path"])
            known_wt_paths.add(wpath)
            lock_reason = wt.get("lock_reason", "")
            # Validation pool slots are queue-owned, never collector orphans
            if lock_reason.startswith("validation-pool="):
                continue
            has_marker, cid, _meta_name = self._inspect_worktree_marker(wpath, lock_reason)
            dir_exists = os.path.exists(wpath)

            if not has_marker:
                # Row 2: Hand-made worktree without cell marker -> LEAVE ALONE & REPORT!
                findings.append({
                    "kind": "unmanaged_worktree_untouched",
                    "target": wpath,
                    "action": "leave_alone_and_report",
                    "repaired": False,
                })
                continue

            if not dir_exists:
                # Row 4 (P0-12 / F03): Worktree metadata without directory!
                # NEVER pass literal processes_confirmed_dead=True! Must positively verify cgroup dead via fenced reclaim!
                if dry_run:
                    findings.append({
                        "kind": "orphan_worktree_meta",
                        "target": cid or wpath,
                        "action": "git_worktree_prune",
                        "repaired": False,
                    })
                    continue
                if cid and cid in records:
                    cur = self.db.get_cell(cid)
                    if cur and cur["state"] != "reclaimed":
                        # If still has live lease, do NOT prematurely kill unless lease expired
                        if _is_live(cid):
                            obs = self.cgroup_observer(cid)
                            if not obs.is_confirmed_dead:
                                findings.append({
                                    "kind": "missing_dir_with_live_or_unobservable_procs",
                                    "target": cid,
                                    "action": "retain_until_dead_or_expired",
                                    "repaired": False,
                                })
                                continue
                            # Lease live but cgroup confirmed absent/empty -> mark abandoned so fenced reclaim can proceed
                            self.db.transition(
                                role="collector", cell_id=cid, expected_version=cur["version"],
                                target_state="abandoned", reason="missing_dir_confirmed_dead",
                            )
                        try:
                            self.reclaim_cell(cid, reason="reconcile_row4_missing_dir")
                            findings.append({
                                "kind": "orphan_worktree_meta",
                                "target": cid,
                                "action": "git_worktree_prune",
                                "repaired": True,
                            })
                        except (ProcessObservationError, ProcessesStillAlive) as exc:
                            findings.append({
                                "kind": "process_observation_error",
                                "target": cid,
                                "action": "retain_recoverable_state",
                                "detail": str(exc),
                                "repaired": False,
                            })
                else:
                    # Unregistered missing-dir marked worktree: confirm cgroup dead first
                    obs = kill_cell_cgroup(cid or "", observer=self.cgroup_observer, unit_namespace=ns) if cid else CgroupObservation("absent")
                    if obs.is_confirmed_dead:
                        if cid:
                            lock_file = os.path.join(self.hub_path, "worktrees", cid, "locked")
                            if os.path.exists(lock_file):
                                os.remove(lock_file)
                        _run(["git", "-C", self.hub_path, "worktree", "prune"], check=True)
                        findings.append({
                            "kind": "orphan_worktree_meta",
                            "target": cid or wpath,
                            "action": "git_worktree_prune",
                            "repaired": True,
                        })
                    else:
                        findings.append({
                            "kind": "process_observation_error",
                            "target": cid or wpath,
                            "action": "retain_recoverable_state",
                            "repaired": False,
                        })
                continue

            # Row 1: Marked worktree without live lease (and without active debug hold)
            if not _is_live(cid) and not _has_hold(cid):
                if dry_run:
                    findings.append({
                        "kind": "orphan_worktree_marked",
                        "target": cid or wpath,
                        "action": "run_reclaim_sequence",
                        "repaired": False,
                    })
                elif cid:
                    try:
                        self.reclaim_cell(
                            cid,
                            reason="reconcile_row1_no_live_lease",
                            allow_unregistered=(cid not in records),
                            unregistered_path=wpath,
                        )
                        findings.append({
                            "kind": "orphan_worktree_marked",
                            "target": cid,
                            "action": "run_reclaim_sequence",
                            "repaired": True,
                        })
                    except (ProcessObservationError, ProcessesStillAlive) as exc:
                        findings.append({
                            "kind": "process_observation_error",
                            "target": cid,
                            "action": "retain_recoverable_state",
                            "detail": str(exc),
                            "repaired": False,
                        })

        # Row 3: Directory under cells_root without worktree metadata
        if os.path.isdir(self.cells_root):
            for name in sorted(os.listdir(self.cells_root)):
                if name in (".trash", ".validation"):
                    continue
                full = os.path.normpath(os.path.join(self.cells_root, name))
                if not os.path.isdir(full):
                    continue
                if full not in known_wt_paths:
                    findings.append({
                        "kind": "orphan_cell_dir",
                        "target": full,
                        "action": "quarantine_and_delete",
                        "repaired": not dry_run,
                    })
                    if not dry_run:
                        os.makedirs(self.trash_root, exist_ok=True)
                        qdst = os.path.join(self.trash_root, f"orphan-{name}.{os.getpid()}.{time.time_ns()}")
                        os.rename(full, qdst)
                        shutil.rmtree(qdst, ignore_errors=False)

        # Row 6: refs/candidates/* without a queue entry
        refs_res = _run(
            ["git", "-C", self.hub_path, "for-each-ref", "--format=%(refname) %(committerdate:unix)", "refs/candidates/"],
            check=False,
        )
        if refs_res.returncode == 0:
            for line in refs_res.stdout.splitlines():
                if not line.strip():
                    continue
                parts = line.split()
                refname = parts[0]
                cid = refname[len("refs/candidates/"):]
                if cid in pending_queue:
                    continue
                ref_file = os.path.join(self.hub_path, refname)
                if cid in records:
                    ref_ts_ms = int(records[cid]["updated_ms"])
                elif os.path.exists(ref_file):
                    ref_ts_ms = int(os.path.getmtime(ref_file) * 1000)
                else:
                    ref_ts_ms = int(parts[1]) * 1000 if len(parts) > 1 and parts[1].isdigit() else 0
                age_ms = max(0, now - ref_ts_ms)
                past_grace = age_ms >= grace_ms
                findings.append({
                    "kind": "orphan_candidate_ref",
                    "target": refname,
                    "action": "delete_orphan_candidate_ref" if past_grace else "report_in_grace",
                    "age_ms": age_ms,
                    "repaired": (not dry_run) and past_grace,
                })
                if not dry_run and past_grace:
                    _run(["git", "-C", self.hub_path, "update-ref", "-d", refname], env={"CELL_ROLE": "collector"}, check=False)

        # Row 7: Lease in state Running without a control group with processes -> Mark Abandoned
        # P0-12: ONLY when cgroup observation POSITIVELY confirms absent/empty (NEVER on observation_error!)
        for cid, rec in list(records.items()):
            if rec["state"] == "running":
                obs = self.cgroup_observer(cid)
                if obs.status == "observation_error":
                    findings.append({
                        "kind": "process_observation_error",
                        "target": cid,
                        "action": "retain_recoverable_state",
                        "repaired": False,
                    })
                    continue
                if obs.is_confirmed_dead:
                    findings.append({
                        "kind": "stale_running_lease",
                        "target": cid,
                        "action": "mark_abandoned",
                        "repaired": not dry_run,
                    })
                    if not dry_run:
                        cur = self.db.get_cell(cid)
                        if cur and cur["state"] == "running":
                            self.db.transition(
                                role="collector",
                                cell_id=cid,
                                expected_version=cur["version"],
                                target_state="abandoned",
                                reason=f"reconcile_row7_confirmed_{obs.status}",
                            )

        expired_salvage = self.expire_salvage_refs(dry_run=dry_run)
        return {
            "dry_run": dry_run,
            "finding_count": len(findings),
            "findings": findings,
            "expired_salvage_refs": expired_salvage,
        }

    # -------------------------------------------------------------------------
    # Disk-Pressure Eviction (Sec 9 p.13)
    # -------------------------------------------------------------------------

    def evict_under_pressure(self, *, dry_run: bool = False) -> dict[str, Any]:
        cfg = self.db.get_config()
        if cfg.get("healthy", "0") != "1":
            raise RegistryUnreachable("fail-closed: registry unhealthy during eviction")
        high_water = int(cfg["high_water_bytes"])
        now = self.db.now_ms()

        def _current_total_disk() -> int:
            cells_b = sum(int(r["disk_bytes"]) for r in self.db.list_cells() if r["state"] != "reclaimed")
            return cells_b + _dir_size_bytes(self.trash_root)

        evicted: list[dict[str, Any]] = []
        total = _current_total_disk()
        if total < high_water:
            return {"evicted": [], "disk_before": total, "disk_after": total, "high_water": high_water}

        disk_before = total
        if os.path.isdir(self.trash_root):
            for name in sorted(os.listdir(self.trash_root)):
                if total < high_water:
                    break
                qpath = os.path.join(self.trash_root, name)
                sz = _dir_size_bytes(qpath)
                evicted.append({"tier": "quarantined", "target": name, "bytes": sz})
                if not dry_run:
                    shutil.rmtree(qpath, ignore_errors=False)
                total = max(0, total - sz)

        recs = self.db.list_cells()
        tier2_sealed: list[dict[str, Any]] = []
        tier3_abandoned: list[dict[str, Any]] = []
        tier4_holds: list[dict[str, Any]] = []
        for r in recs:
            st = r["state"]
            if st in ("running", "created", "reclaimed"):
                continue
            held = r.get("hold_expires_ms") is not None and now < int(r["hold_expires_ms"])
            if held:
                tier4_holds.append(r)
            elif st in ("sealed", "submitted"):
                tier2_sealed.append(r)
            elif st == "abandoned":
                tier3_abandoned.append(r)

        tier2_sealed.sort(key=lambda r: (int(r["created_ms"]), r["cell"]))
        tier3_abandoned.sort(key=lambda r: (int(r["created_ms"]), r["cell"]))
        tier4_holds.sort(key=lambda r: (int(r["created_ms"]), r["cell"]))

        for tier_name, bucket in (
            ("sealed", tier2_sealed),
            ("abandoned", tier3_abandoned),
            ("debug_hold", tier4_holds),
        ):
            for r in bucket:
                if total < high_water:
                    break
                sz = int(r["disk_bytes"])
                evicted.append({"tier": tier_name, "target": r["cell"], "bytes": sz, "state": r["state"]})
                if not dry_run:
                    self.reclaim_cell(r["cell"], reason=f"disk_pressure_eviction:{tier_name}")
                total = max(0, total - sz)

        return {
            "evicted": evicted,
            "disk_before": disk_before,
            "disk_after": _current_total_disk() if not dry_run else total,
            "high_water": high_water,
        }

    # -------------------------------------------------------------------------
    # Mandatory Sandboxed Validation Pool (Exclusive SQLite Lease) & CAS Landing
    # (P0-03 & P0-10)
    # -------------------------------------------------------------------------

    def _ensure_validation_worktree(self, slot_id: str, slot_path: str) -> str:
        if not os.path.isdir(slot_path):
            base = self.head_oid("refs/heads/main")
            _run(
                [
                    "git", "-c", "core.hooksPath=/dev/null", "-C", self.hub_path,
                    "worktree", "add", "-q", "--detach", "--lock",
                    "--reason", f"validation-pool={slot_id}",
                    slot_path, base,
                ],
                env={"CELL_ROLE": "queue"},
            )
        return slot_path

    def validate_commit_in_pool(
        self,
        commit_oid: str,
        validator_cmd: list[str],
        *,
        member_cells: list[str],
        member_commits: Optional[list[tuple[str, str]]] = None,
        holder: Optional[str] = None,
        timeout_s: float = 120.0,
        memory_max_mb: int = 2048,
        tasks_max: int = 128,
        moon_home: Optional[str] = None,
    ) -> dict[str, Any]:
        """
        P0-03 & P0-10:
        1. Refuses empty validator_cmd (no validator-free path!).
        2. Acquires an EXCLUSIVE lease on a validation slot in SQLite (`validation_slots`).
        3. Checks out `commit_oid` detached in the leased slot and reads exact `tree_oid`.
        4. Runs `validator_cmd` strictly inside an isolated `bwrap --unshare-pid --unshare-net --clearenv`
           + `systemd-run --user --scope` cgroup sandbox (minimal env, RO hub, RO `~/.moon`, bounded timeout).
        5. Releases slot lease in `finally:` and returns a signed/hashed `ValidationReceipt` bound to
           `tree_oid` AND the exact ordered `(candidate_id, commit_oid)` mapping (`member_commits`).
        """
        if not validator_cmd:
            raise ValidationRequired("validator_cmd is mandatory; refusing validator-free landing")

        resolved_member_commits: list[list[str]] = []
        if member_commits is not None:
            if [cid for cid, _ in member_commits] != list(member_cells):
                raise MemberCommitMismatch(
                    f"member_commits order {[c for c, _ in member_commits]} != member_cells {list(member_cells)}"
                )
            for cid, oid in member_commits:
                if not oid:
                    raise MemberCommitMismatch(f"empty frozen commit_oid for member {cid}")
                resolved_member_commits.append([cid, oid])
        else:
            for cid in member_cells:
                qe = self.db.get_queue_entry(cid)
                if qe is None or not qe.get("commit_oid"):
                    raise MemberCommitMismatch(f"unmapped member {cid} during validation")
                resolved_member_commits.append([cid, str(qe["commit_oid"])])

        tree_oid = _run(["git", "-C", self.hub_path, "rev-parse", f"{commit_oid}^{{tree}}"]).stdout.strip()
        slot_holder = holder or f"queue-{os.getpid()}-{secrets.token_hex(4)}"
        slot = self.db.acquire_validation_slot(
            holder=slot_holder,
            commit_oid=commit_oid,
            tree_oid=tree_oid,
            lease_ms=int(timeout_s * 1000) + 30_000,
        )
        slot_id = slot["slot_id"]
        slot_path = slot["path"]
        lease_token = slot["lease_token"]
        val_unit = f"val-{self.unit_namespace}-{slot_id}-{secrets.token_hex(4)}"

        try:
            self._ensure_validation_worktree(slot_id, slot_path)
            _run(
                ["git", "-C", slot_path, "checkout", "-q", "--detach", "--force", commit_oid],
                env={"CELL_ROLE": "queue"},
            )
            _run(["git", "-C", slot_path, "clean", "-fdx", "-e", "_build"], check=False)
            checked_tree = _run(["git", "-C", slot_path, "rev-parse", "HEAD^{tree}"]).stdout.strip()
            if checked_tree != tree_oid:
                raise TreeMismatch(f"validation checkout tree {checked_tree} != expected {tree_oid}")

            mh = moon_home or os.path.expanduser("~/.moon")
            path_env = "/usr/bin:/bin"
            try:
                cfg = self.db.get_config()
                w_uid = int(cfg.get("worker_uid", "65534"))
                w_gid = int(cfg.get("worker_gid", "65534"))
            except RegistryUnreachable:
                w_uid = 65534
                w_gid = 65534
            bwrap_argv = [
                "bwrap",
                "--die-with-parent",
                "--new-session",
                "--unshare-pid",
                "--unshare-net",
            ]
            if self.use_userns:
                bwrap_argv += ["--unshare-user", "--uid", str(w_uid), "--gid", str(w_gid)]
            bwrap_argv += [
                "--clearenv",
                "--ro-bind", "/usr", "/usr",
                "--ro-bind", "/lib", "/lib",
                "--ro-bind", "/bin", "/bin",
                "--ro-bind", "/etc", "/etc",
                "--proc", "/proc",
                "--dev", "/dev",
                "--tmpfs", "/tmp",
                # RO hub ensures validator cannot mutate any hub ref or object!
                "--ro-bind", self.hub_path, self.hub_path,
                "--tmpfs", os.path.join(self.hub_path, "worktrees"),
                "--bind", slot_path, slot_path,
            ]
            if os.path.isdir(mh):
                bwrap_argv += ["--ro-bind", mh, mh, "--setenv", "MOON_HOME", mh]
                path_env = f"{mh}/bin:{path_env}"
            bwrap_argv += [
                "--setenv", "PATH", path_env,
                "--setenv", "HOME", "/tmp",
                "--setenv", "TMPDIR", "/tmp",
                "--setenv", "LC_ALL", "C",
                "--setenv", "TZ", "UTC",
                "--chdir", slot_path,
            ] + list(validator_cmd)

            full_argv = [
                "systemd-run", "--user", "--scope",
                f"--unit={val_unit}",
                "-p", f"MemoryMax={memory_max_mb}M",
                "-p", f"MemorySwapMax=256M",
                "-p", f"TasksMax={tasks_max}",
                "--",
            ] + bwrap_argv

            timed_out = False
            try:
                proc = subprocess.run(
                    full_argv,
                    text=True,
                    capture_output=True,
                    check=False,
                    timeout=timeout_s,
                )
                rc = proc.returncode
                out_text = (proc.stdout + proc.stderr)[:2000]
            except subprocess.TimeoutExpired as exc:
                timed_out = True
                rc = 124
                out_text = f"validation timed out after {timeout_s}s"
                subprocess.run(
                    ["systemctl", "--user", "kill", "--signal=SIGKILL", f"{val_unit}.scope"],
                    capture_output=True, check=False,
                )

            passed = (rc == 0) and (not timed_out)
            payload = {
                "commit_oid": commit_oid,
                "tree_oid": tree_oid,
                "member_cells": list(member_cells),
                "member_commits": resolved_member_commits,
                "validator_cmd": list(validator_cmd),
                "sandboxed": True,
                "passed": passed,
                "timed_out": timed_out,
                "returncode": rc,
                "slot_id": slot_id,
                "lease_token": lease_token,
            }
            digest = hashlib.sha256(json.dumps(payload, sort_keys=True).encode("utf-8")).hexdigest()
            payload["receipt_digest"] = f"sha256:{digest}"
            payload["output"] = out_text
            return payload
        finally:
            self.db.release_validation_slot(slot_id=slot_id, lease_token=lease_token)

    def _freeze_member_commits(self, cell_ids: list[str]) -> list[tuple[str, str]]:
        """
        P0-10: Freeze ordered `(candidate_id, commit_oid)` up front from SQLite queue_entries
        and confirm every `refs/candidates/<cid>` resolves to that exact immutable commit OID.
        """
        frozen: list[tuple[str, str]] = []
        seen: set[str] = set()
        for cid in cell_ids:
            if cid in seen:
                raise MemberCommitMismatch(f"duplicate candidate in batch: {cid}")
            seen.add(cid)
            qe = self.db.get_queue_entry(cid)
            if qe is None or not qe.get("commit_oid"):
                raise CellError(f"unmapped candidate in batch: {cid}")
            q_oid = str(qe["commit_oid"]).strip()
            ref_res = _run(
                ["git", "-C", self.hub_path, "rev-parse", "--verify", f"refs/candidates/{cid}^{{commit}}"],
                check=False,
            )
            if ref_res.returncode != 0:
                raise MemberCommitMismatch(f"candidate ref refs/candidates/{cid} missing or invalid")
            ref_oid = ref_res.stdout.strip()
            if ref_oid != q_oid:
                raise MemberCommitMismatch(
                    f"candidate {cid} ref OID {ref_oid} != frozen queue commit_oid {q_oid}"
                )
            frozen.append((cid, q_oid))
        return frozen

    def _verify_and_cas_land(
        self,
        *,
        expected_head: str,
        new_commit: str,
        member_cells: list[str],
        receipt: dict[str, Any],
    ) -> str:
        """
        P0-03 & P0-10: Verify sandboxed receipt + exact tree OID + receipt digest + ordered
        `member_commits` mapping + live queue/ref SHA equality + exact commit parents BEFORE
        CAS `update-ref`, journaling across Git ref update, candidate-ref drops, and SQLite!
        """
        if not receipt.get("sandboxed") or not receipt.get("passed"):
            raise ValidationRequired(f"refusing unvalidated/unsandboxed landing for {new_commit}")
        actual_tree = _run(["git", "-C", self.hub_path, "rev-parse", f"{new_commit}^{{tree}}"]).stdout.strip()
        if actual_tree != receipt.get("tree_oid"):
            raise TreeMismatch(f"CAS tree mismatch: commit tree {actual_tree} != validated {receipt.get('tree_oid')}")
        if receipt.get("commit_oid") and receipt.get("commit_oid") != new_commit:
            raise MemberCommitMismatch(
                f"CAS commit_oid mismatch: {new_commit} != receipt {receipt.get('commit_oid')}"
            )

        # Verify receipt digest integrity if present
        if "receipt_digest" in receipt:
            canonical = {k: v for k, v in receipt.items() if k not in ("receipt_digest", "output")}
            expected_digest = "sha256:" + hashlib.sha256(
                json.dumps(canonical, sort_keys=True).encode("utf-8")
            ).hexdigest()
            if receipt["receipt_digest"] != expected_digest:
                raise MemberCommitMismatch(
                    f"receipt_digest tamper detected: {receipt['receipt_digest']} != {expected_digest}"
                )

        # P0-10: Require exact ordered `member_commits` in receipt matching `member_cells`!
        raw_mc = receipt.get("member_commits")
        if not isinstance(raw_mc, list) or len(raw_mc) != len(member_cells):
            raise MemberCommitMismatch(
                f"receipt missing or mismatched ordered member_commits for {member_cells}: {raw_mc!r}"
            )
        frozen_pairs: list[tuple[str, str]] = []
        for idx, entry in enumerate(raw_mc):
            if not (isinstance(entry, (list, tuple)) and len(entry) == 2):
                raise MemberCommitMismatch(f"malformed member_commits[{idx}]: {entry!r}")
            cid, expected_oid = str(entry[0]), str(entry[1]).strip()
            if cid != member_cells[idx] or not expected_oid:
                raise MemberCommitMismatch(
                    f"member_commits[{idx}] mismatch: expected cell {member_cells[idx]}, got {entry!r}"
                )
            frozen_pairs.append((cid, expected_oid))

        # Verify actual Git parents of `new_commit` match `[expected_head] + [oid for _, oid in frozen_pairs]`
        parents_line = _run(["git", "-C", self.hub_path, "rev-list", "--parents", "-n", "1", new_commit]).stdout.strip()
        parent_oids = parents_line.split()[1:]
        if not parent_oids or parent_oids[0] != expected_head:
            raise StaleHeadCas(f"commit parent {parent_oids[0] if parent_oids else None} != expected_head {expected_head}")
        expected_parents = [expected_head] + [oid for _, oid in frozen_pairs]
        if parent_oids != expected_parents:
            raise MemberCommitMismatch(
                f"commit parents {parent_oids} != expected [head + frozen member_commits] {expected_parents}"
            )

        # P0-10: RECHECK every member's current queue commit_oid AND current candidate ref OID right before CAS!
        for cid, expected_oid in frozen_pairs:
            qe = self.db.get_queue_entry(cid)
            if qe is None or not qe.get("commit_oid"):
                raise MemberCommitMismatch(f"unmapped member {cid} refused at CAS publication")
            if str(qe["commit_oid"]).strip() != expected_oid:
                raise MemberCommitMismatch(
                    f"pre-CAS queue_entries SHA drift on {cid}: current {qe['commit_oid']} != validated {expected_oid}"
                )
            ref_res = _run(
                ["git", "-C", self.hub_path, "rev-parse", "--verify", f"refs/candidates/{cid}^{{commit}}"],
                check=False,
            )
            if ref_res.returncode != 0:
                raise MemberCommitMismatch(
                    f"pre-CAS candidate ref refs/candidates/{cid} disappeared before landing"
                )
            cur_ref_oid = ref_res.stdout.strip()
            if cur_ref_oid != expected_oid:
                raise MemberCommitMismatch(
                    f"pre-CAS ref SHA drift on refs/candidates/{cid}: current {cur_ref_oid} != validated {expected_oid}"
                )

        op_id = f"land-{new_commit[:12]}"
        self.db.record_journal(
            op_id=op_id, op_type="land", cell=",".join(member_cells), phase="cas_pending",
            expected_head=expected_head, target_commit=new_commit, validated_tree=actual_tree,
            members=member_cells, receipt=receipt,
        )
        cas = _run(
            ["git", "-C", self.hub_path, "update-ref", "refs/heads/main", new_commit, expected_head],
            env={"CELL_ROLE": "queue"},
            check=False,
        )
        if cas.returncode != 0:
            self.db.record_journal(op_id=op_id, op_type="land", cell=",".join(member_cells), phase="cas_refused")
            raise StaleHeadCas(f"stale CAS landing for {member_cells}: {cas.stderr.strip()}")

        self.db.record_journal(op_id=op_id, op_type="land", cell=",".join(member_cells), phase="git_landed")
        for cid, expected_oid in frozen_pairs:
            # CAS-delete candidate ref matching the exact validated commit OID
            _run(
                ["git", "-C", self.hub_path, "update-ref", "-d", f"refs/candidates/{cid}", expected_oid],
                env={"CELL_ROLE": "queue"},
                check=False,
            )
            self.db.set_queue_status(cid, "landed")
        self.db.record_journal(op_id=op_id, op_type="land", cell=",".join(member_cells), phase="completed")
        return new_commit

    def land_candidate(
        self,
        cell_id: str,
        *,
        validator_cmd: Optional[list[str]],
        expected_head: Optional[str] = None,
    ) -> dict[str, Any]:
        """Land a single candidate purely in the object store; MANDATORY sandboxed validation + frozen commit OID (P0-03/P0-10)."""
        if not validator_cmd:
            raise ValidationRequired("land_candidate requires a non-empty sandboxed validator_cmd")
        frozen = self._freeze_member_commits([cell_id])
        frozen_oid = frozen[0][1]

        head = expected_head or self.head_oid("refs/heads/main")
        mt = _run(["git", "-C", self.hub_path, "merge-tree", "--write-tree", head, frozen_oid], check=False)
        if mt.returncode != 0:
            self.db.inc_counter("textual_conflicts", 1)
            self.db.set_queue_status(cell_id, "conflict")
            return {"cell": cell_id, "status": "conflict", "detail": mt.stdout.strip()}

        tree_oid = mt.stdout.splitlines()[0].strip()
        self.db.inc_counter("clean_merges", 1)
        new_commit = _run(
            [
                "git", "-C", self.hub_path, "commit-tree", tree_oid,
                "-p", head, "-p", frozen_oid, "-m", f"land {cell_id}",
            ],
            env={
                "GIT_AUTHOR_NAME": "merge-queue",
                "GIT_AUTHOR_EMAIL": "queue@local",
                "GIT_COMMITTER_NAME": "merge-queue",
                "GIT_COMMITTER_EMAIL": "queue@local",
            },
        ).stdout.strip()

        receipt = self.validate_commit_in_pool(
            new_commit,
            validator_cmd,
            member_cells=[cell_id],
            member_commits=frozen,
        )
        if not receipt["passed"]:
            self.db.inc_counter("validation_failures", 1)
            self.db.set_queue_status(cell_id, "validation_failed")
            return {"cell": cell_id, "status": "validation_failed", "receipt": receipt}

        self._verify_and_cas_land(
            expected_head=head,
            new_commit=new_commit,
            member_cells=[cell_id],
            receipt=receipt,
        )
        return {"cell": cell_id, "status": "landed", "head": new_commit, "receipt": receipt}

    def converge_batch(
        self,
        cell_ids: list[str],
        *,
        validator_cmd: Optional[list[str]],
    ) -> dict[str, Any]:
        """Speculative batch object-store merge + automatic binary bisection; frozen member OIDs & pre-CAS recheck (P0-03/P0-10)."""
        if not validator_cmd:
            raise ValidationRequired("converge_batch requires a non-empty sandboxed validator_cmd")
        # P0-10: Freeze ALL requested `(candidate_id, commit_oid)` pairs upfront BEFORE any merge!
        frozen_all = self._freeze_member_commits(cell_ids)
        frozen_map = {cid: oid for cid, oid in frozen_all}

        landed: list[str] = []
        conflicts: list[str] = []
        val_failed: list[str] = []
        receipts: list[dict[str, Any]] = []

        def _try_slice(items: list[str]) -> None:
            if not items:
                return
            start_head = self.head_oid("refs/heads/main")
            cur_commit = start_head
            clean_pairs: list[tuple[str, str]] = []
            for cid in items:
                cand_oid = frozen_map[cid]
                mt = _run(["git", "-C", self.hub_path, "merge-tree", "--write-tree", cur_commit, cand_oid], check=False)
                if mt.returncode != 0:
                    conflicts.append(cid)
                    self.db.inc_counter("textual_conflicts", 1)
                    self.db.set_queue_status(cid, "conflict")
                    continue
                tree_oid = mt.stdout.splitlines()[0].strip()
                self.db.inc_counter("clean_merges", 1)
                cur_commit = _run(
                    [
                        "git", "-C", self.hub_path, "commit-tree", tree_oid,
                        "-p", cur_commit, "-p", cand_oid, "-m", f"land {cid}",
                    ],
                    env={
                        "GIT_AUTHOR_NAME": "merge-queue",
                        "GIT_AUTHOR_EMAIL": "queue@local",
                        "GIT_COMMITTER_NAME": "merge-queue",
                        "GIT_COMMITTER_EMAIL": "queue@local",
                    },
                ).stdout.strip()
                clean_pairs.append((cid, cand_oid))

            if not clean_pairs:
                return
            clean_ids = [cid for cid, _ in clean_pairs]

            # Freeze single parented batch commit onto start_head with exact merged tree & frozen member commit OIDs!
            batch_tree = _run(["git", "-C", self.hub_path, "rev-parse", f"{cur_commit}^{{tree}}"]).stdout.strip()
            parents_args = ["-p", start_head]
            for _, cand_oid in clean_pairs:
                parents_args += ["-p", cand_oid]
            batch_commit = _run(
                ["git", "-C", self.hub_path, "commit-tree", batch_tree] + parents_args + ["-m", "land batch " + ",".join(clean_ids)],
                env={
                    "GIT_AUTHOR_NAME": "merge-queue",
                    "GIT_AUTHOR_EMAIL": "queue@local",
                    "GIT_COMMITTER_NAME": "merge-queue",
                    "GIT_COMMITTER_EMAIL": "queue@local",
                },
            ).stdout.strip()

            receipt = self.validate_commit_in_pool(
                batch_commit,
                validator_cmd,
                member_cells=clean_ids,
                member_commits=clean_pairs,
            )
            if not receipt["passed"]:
                self.db.inc_counter("validation_failures", 1)
                if len(clean_ids) == 1:
                    val_failed.append(clean_ids[0])
                    self.db.set_queue_status(clean_ids[0], "validation_failed")
                    return
                mid = len(clean_ids) // 2
                _try_slice(clean_ids[:mid])
                _try_slice(clean_ids[mid:])
                return

            try:
                self._verify_and_cas_land(
                    expected_head=start_head,
                    new_commit=batch_commit,
                    member_cells=clean_ids,
                    receipt=receipt,
                )
                landed.extend(clean_ids)
                receipts.append(receipt)
            except StaleHeadCas:
                _try_slice(clean_ids)

        _try_slice(cell_ids)
        return {
            "head": self.head_oid("refs/heads/main"),
            "landed": landed,
            "conflicts": conflicts,
            "validation_failed": val_failed,
            "receipts": receipts,
        }

    # -------------------------------------------------------------------------
    # Section 11 Metrics Snapshot
    # -------------------------------------------------------------------------

    def collect_metrics(self) -> dict[str, Any]:
        cfg = self.db.get_config()
        now = self.db.now_ms()
        recs = self.db.list_cells()
        by_state = {s: 0 for s in STATES}
        oldest_age = {s: 0 for s in STATES if s != "reclaimed"}
        disk_by_cell: dict[str, int] = {}
        total_disk = _dir_size_bytes(self.trash_root)
        wt_count = 0
        tasks_in_prog = 0

        for r in recs:
            st = r["state"]
            by_state[st] = by_state.get(st, 0) + 1
            age = max(0, now - int(r["created_ms"]))
            if st != "reclaimed":
                wt_count += 1
                total_disk += int(r["disk_bytes"])
                disk_by_cell[r["cell"]] = int(r["disk_bytes"])
                if age > oldest_age[st]:
                    oldest_age[st] = age
                if st in ("created", "running"):
                    tasks_in_prog += 1

        conn = self.db._connect()
        try:
            crows = conn.execute("SELECT key, value FROM metrics_counters").fetchall()
            counters = {r["key"]: int(r["value"]) for r in crows}
        finally:
            conn.close()

        co = _run(["git", "-C", self.hub_path, "count-objects", "-v"], check=False)
        hub_stats: dict[str, int] = {}
        for ln in co.stdout.splitlines():
            if ":" in ln:
                k, v = ln.split(":", 1)
                if v.strip().isdigit():
                    hub_stats[k.strip()] = int(v.strip())

        reconcile_preview = self.reconcile(dry_run=True)
        orphans_by_kind: dict[str, int] = {}
        for f in reconcile_preview["findings"]:
            k = f["kind"]
            orphans_by_kind[k] = orphans_by_kind.get(k, 0) + 1

        rcount = counters.get("reclaim_count", 0)
        rsum = counters.get("reclaim_latency_sum_ms", 0)
        return {
            "timestamp_ms": now,
            "cells_by_state": by_state,
            "oldest_age_ms_by_state": oldest_age,
            "orphans_by_kind": orphans_by_kind,
            "reclaim": {
                "count": rcount,
                "max_latency_ms": counters.get("reclaim_latency_max_ms", 0),
                "avg_latency_ms": (rsum // rcount) if rcount > 0 else 0,
            },
            "disk": {
                "total_bytes": total_disk,
                "high_water_bytes": int(cfg["high_water_bytes"]),
                "per_cell_bytes": disk_by_cell,
                "hub_size_bytes": _dir_size_bytes(self.hub_path),
                "loose_objects": hub_stats.get("count", 0),
                "pack_objects": hub_stats.get("in-pack", 0),
                "maintenance_duration_ms": counters.get("last_maint_ms", 0),
            },
            "salvage": {
                "count": counters.get("salvage_count", 0),
                "bytes": counters.get("salvage_bytes", 0),
            },
            "worktree_count": wt_count,
            "tasks_in_progress": tasks_in_prog,
            "queue": {
                "clean_merges": counters.get("clean_merges", 0),
                "textual_conflicts": counters.get("textual_conflicts", 0),
                "validation_failures": counters.get("validation_failures", 0),
            },
        }


# =============================================================================
# CLI Entry Point
# =============================================================================

def main(argv: Optional[list[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Agent Worktree Cells hardened host controller")
    parser.add_argument("--root", required=True, help="Root directory holding hub.git, cells/, registry.db")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_init = sub.add_parser("init-hub")
    p_init.add_argument("--high-water-bytes", type=int, default=10_737_418_240)
    p_init.add_argument("--max-cells", type=int, default=2000)

    p_create = sub.add_parser("create")
    p_create.add_argument("--task", required=True)
    p_create.add_argument("--base", default=None)
    p_create.add_argument("--golden-build", default=None)

    p_run = sub.add_parser("run")
    p_run.add_argument("--cell", required=True)
    p_run.add_argument("--no-submit", action="store_true")
    p_run.add_argument("command", nargs=argparse.REMAINDER)

    p_land = sub.add_parser("land")
    p_land.add_argument("--cell", required=True)
    p_land.add_argument("--validator", nargs="+", required=True, help="Mandatory sandboxed validator command (e.g. moon check)")

    p_reclaim = sub.add_parser("reclaim")
    p_reclaim.add_argument("--cell", required=True)
    p_reclaim.add_argument("--dry-run", action="store_true")
    p_reclaim.add_argument("--reason", default="cli_reclaim")

    p_rec = sub.add_parser("reconcile")
    p_rec.add_argument("--dry-run", action="store_true")

    p_evict = sub.add_parser("evict")
    p_evict.add_argument("--dry-run", action="store_true")

    sub.add_parser("metrics")
    sub.add_parser("list")

    args = parser.parse_args(argv)
    mgr = WorktreeCellsManager(args.root)

    if args.cmd == "init-hub":
        out = mgr.init_hub(high_water_bytes=args.high_water_bytes, max_cells=args.max_cells)
    elif args.cmd == "create":
        out = mgr.create_cell(task=args.task, base=args.base, golden_build_dir=args.golden_build)
    elif args.cmd == "run":
        cmd = args.command
        if cmd and cmd[0] == "--":
            cmd = cmd[1:]
        out = mgr.run_supervised_cell(args.cell, cmd, auto_submit=not args.no_submit)
    elif args.cmd == "land":
        out = mgr.land_candidate(args.cell, validator_cmd=args.validator)
    elif args.cmd == "reclaim":
        out = mgr.reclaim_cell(args.cell, dry_run=args.dry_run, reason=args.reason)
    elif args.cmd == "reconcile":
        out = mgr.reconcile(dry_run=args.dry_run)
    elif args.cmd == "evict":
        out = mgr.evict_under_pressure(dry_run=args.dry_run)
    elif args.cmd == "metrics":
        out = mgr.collect_metrics()
    elif args.cmd == "list":
        out = mgr.db.list_cells()
    else:
        raise ValueError(f"unknown cmd: {args.cmd}")

    print(json.dumps(out, indent=2, sort_keys=True))
    return 0


if __name__ == "__main__":
    sys.exit(main())
