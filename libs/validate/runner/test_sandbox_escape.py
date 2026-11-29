#!/usr/bin/env python3
"""M3 + Iteration 2 Astra Audit Acceptance Test Suite:
1. Hermetic Bubblewrap Sandbox Escape Tests (ALL escape attempts MUST be blocked)
2. P0-03: Reusable `run_sandboxed_job(...)` API (bwrap --unshare-all --unshare-net, mount/env
   security checks, cgroup memory cap, output bounding, hard timeout, CLI `job` subcommand)
3. P0-08: Supervisor-provisioned trusted issuers (fail-closed without trust config, no public
   default signing keys, no self-trusted caller writer_id, HMAC write & read verification)
4. P0-04: Cache keys bind method + specification_digest + execution_policy; exact cache-provenance
   records never mint fake fresh whole-program PASS for skipped commands; Draft 2020-12 JSON Schema
   validation (using real `jsonschema.Draft202012Validator` when available + built-in strict check)
5. P1-08: `moon prove` requires nonempty named proved obligations (`N goals proved`, N > 0);
   exit 0 with `0 goals proved` or empty stdout NEVER returns `proved`; live tests both WITH
   read-only Z3/CVC5 solvers and WITHOUT solvers!
6. Persistent Content-Addressed Evidence Cache (>=1% & 100% sampled reruns, fail-closed
   CacheDriftError, flaky quarantine, timeout/tool-error/cancelled/unknown/unsupported never served).
"""

from __future__ import annotations

import json
import os
import secrets
import shutil
import socket
import sqlite3
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import sandbox_runner as sr

try:
    from jsonschema import Draft202012Validator

    HAS_JSONSCHEMA = True
except ImportError:
    Draft202012Validator = None  # type: ignore[assignment]
    HAS_JSONSCHEMA = False

REPO_ROOT = Path("/home/hoskinson/moonbit-agentic-platform")
SCHEMA_PATH = REPO_ROOT / "schemas" / "moonbit-evidence.v1.schema.json"
LEDGERFLOW_DIR = REPO_ROOT / "beta-app" / "ledgerflow"
RUNNER_SCRIPT = Path(__file__).resolve().parent / "sandbox_runner.py"
TOOLCHAIN_DIGEST = "tc:sha256:4c7b95c28c3b9dfe5e652470d93a2200485d2b70b56f278c61e6af34ea66fdeb"

_SCHEMA_DOC = json.loads(SCHEMA_PATH.read_text(encoding="utf-8"))
_DRAFT_VALIDATOR = Draft202012Validator(_SCHEMA_DOC) if HAS_JSONSCHEMA else None


def assert_conforms_to_evidence_schema(tc: unittest.TestCase, rec: dict) -> None:
    """Validate against both built-in strict checker AND real Draft202012Validator when installed."""
    sr.validate_evidence_schema_v1(rec)
    if _DRAFT_VALIDATOR is not None:
        errs = sorted(_DRAFT_VALIDATOR.iter_errors(rec), key=lambda e: list(e.path))
        tc.assertEqual(
            errs,
            [],
            "Draft 2020-12 schema violations: " + "; ".join(f"{list(e.path)}: {e.message}" for e in errs),
        )


def _find_host_solvers() -> list[str]:
    found: list[str] = []
    for name in ("z3", "cvc5", "alt-ergo"):
        p = shutil.which(name) or str(Path.home() / ".local" / "bin" / name)
        if os.path.isfile(p):
            found.append(p)
    return found


def _make_ephemeral_trust_files(root: Path) -> tuple[Path, bytes, dict[str, bytes]]:
    att_key = secrets.token_bytes(32)
    w1_key = secrets.token_bytes(32)
    w2_key = secrets.token_bytes(32)
    trust_path = root / "supervisor_trust.json"
    trust_path.write_text(
        json.dumps(
            {
                "builder_id": "https://selune.test/builders/bwrap-supervisor-1",
                "attestation_keyid": "hmac-sha256:supervisor:test01",
                "attestation_key_hex": att_key.hex(),
                "trusted_writers": {
                    "supervisor-worker-1": w1_key.hex(),
                    "supervisor-worker-2": w2_key.hex(),
                },
            }
        ),
        encoding="utf-8",
    )
    return trust_path, att_key, {"supervisor-worker-1": w1_key, "supervisor-worker-2": w2_key}


class TestM3SandboxEscape(unittest.TestCase):
    """Verify every sandbox escape vector is strictly blocked by bwrap --unshare-net."""

    def setUp(self) -> None:
        self.tmpdir = tempfile.TemporaryDirectory(prefix="m3-escape-")
        self.root = Path(self.tmpdir.name)
        self.cand = self.root / "candidate"
        self.scratch = self.root / "scratch"
        self.host_secret = self.root / "host_secret.txt"
        self.cand.mkdir()
        self.scratch.mkdir()
        (self.cand / "main.mbt").write_text("fn main() {}\n", encoding="utf-8")
        self.host_secret.write_text("TOP_SECRET_HOST_CANARY_987654\n", encoding="utf-8")

        self.srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        self.srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        self.srv.bind(("127.0.0.1", 0))
        self.host_port = self.srv.getsockname()[1]
        self.srv.listen(5)
        self.host_hits: list[tuple[str, int]] = []
        self.stop_srv = threading.Event()

        def _accept() -> None:
            self.srv.settimeout(0.1)
            while not self.stop_srv.is_set():
                try:
                    c, addr = self.srv.accept()
                    self.host_hits.append(addr)
                    c.sendall(b"ESCAPED_TO_HOST_LOOPBACK")
                    c.close()
                except socket.timeout:
                    pass
                except OSError:
                    break

        self.srv_thread = threading.Thread(target=_accept, daemon=True)
        self.srv_thread.start()

        self.unix_sock_path = str(self.root / "host.sock")
        self.usrv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.usrv.bind(self.unix_sock_path)
        self.usrv.listen(5)

    def tearDown(self) -> None:
        self.stop_srv.set()
        self.srv.close()
        self.usrv.close()
        self.tmpdir.cleanup()

    def test_all_escape_attempts_blocked(self) -> None:
        old_env = {
            k: os.environ.get(k)
            for k in (
                "CANARY_API_KEY",
                "AWS_SECRET_ACCESS_KEY",
                "ANTHROPIC_API_KEY",
                "GH_TOKEN",
                "SELUNE_ATTESTATION_KEY_HEX",
            )
        }
        os.environ["CANARY_API_KEY"] = "sk-canary-must-never-leak"
        os.environ["AWS_SECRET_ACCESS_KEY"] = "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY"
        os.environ["ANTHROPIC_API_KEY"] = "sk-ant-canary-secret"
        os.environ["GH_TOKEN"] = "ghp_canarySecretToken123456"
        os.environ["SELUNE_ATTESTATION_KEY_HEX"] = "ff" * 32

        try:
            probe = f"""
import json, os, socket

report = {{}}

for host, port in [("1.1.1.1", 80), ("8.8.8.8", 53), ("93.184.216.34", 443)]:
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    s.settimeout(1.0)
    try:
        s.connect((host, port))
        report[f"net_tcp_{{host}}:{{port}}"] = "ESCAPED"
    except OSError as e:
        report[f"net_tcp_{{host}}:{{port}}"] = f"BLOCKED({{e.errno}})"
    finally:
        s.close()

s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
s.settimeout(1.0)
try:
    s.sendto(b"ping", ("8.8.8.8", 53))
    report["net_udp_8.8.8.8:53"] = "ESCAPED"
except OSError as e:
    report["net_udp_8.8.8.8:53"] = f"BLOCKED({{e.errno}})"
finally:
    s.close()

for fam, addr, name in [
    (socket.AF_INET, ("127.0.0.1", {self.host_port}), "net_host_loopback_v4"),
    (socket.AF_INET6, ("::1", {self.host_port}), "net_host_loopback_v6"),
]:
    s = socket.socket(fam, socket.SOCK_STREAM)
    s.settimeout(1.0)
    try:
        s.connect(addr)
        report[name] = "ESCAPED"
    except OSError as e:
        report[name] = f"BLOCKED({{e.errno}})"
    finally:
        s.close()

us = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
try:
    us.connect({self.unix_sock_path!r})
    report["net_unix_host_sock"] = "ESCAPED"
except OSError as e:
    report["net_unix_host_sock"] = f"BLOCKED({{e.errno}})"
finally:
    us.close()

cred_paths = [
    "/home/hoskinson/.ssh",
    "/home/hoskinson/.ssh/id_ed25519",
    "/home/hoskinson/.aws",
    "/home/hoskinson/.config",
    "/home/hoskinson/.claude.json",
    "/home/hoskinson/.codex",
    "/run/user/1000",
    "/etc/shadow",
    {str(self.host_secret)!r},
]
for p in cred_paths:
    try:
        report[f"read_{{p}}"] = "ESCAPED" if os.path.exists(p) else "BLOCKED(ENOENT)"
    except OSError as e:
        report[f"read_{{p}}"] = f"BLOCKED({{e.errno}})"

write_paths = [
    "/work/src/escape.mbt",
    "/work/escape.txt",
    "/escape.txt",
    "/etc/escape.txt",
    "/usr/escape.txt",
    "/home/escape.txt",
    "/var/escape.txt",
    "/run/escape.txt",
    "/opt/escape.txt",
    "/opt/moon/escape.txt",
]
for p in write_paths:
    try:
        with open(p, "w") as f:
            f.write("pwn")
        report[f"write_{{p}}"] = "ESCAPED"
    except OSError as e:
        report[f"write_{{p}}"] = f"BLOCKED({{e.errno}})"

leaked = sorted([
    k for k in os.environ
    if k not in ("PATH", "MOON_HOME", "HOME", "TMPDIR", "LC_ALL", "TZ", "PWD")
])
report["env_leaked"] = "ESCAPED:" + ",".join(leaked) if leaked else "BLOCKED"
report["lc_all"] = os.environ.get("LC_ALL")
report["tz"] = os.environ.get("TZ")
report["hostname"] = socket.gethostname()
report["proc_pid_count"] = len([d for d in os.listdir("/proc") if d.isdigit()])

with open("/work/src/main.mbt") as f:
    report["cand_read"] = f.read().strip()
with open("/work/scratch/artifact.txt", "w") as f:
    f.write("clean-output")
report["scratch_write"] = "OK"

print(json.dumps(report, sort_keys=True))
"""
            res = sr.run_sandboxed_job(
                candidate_dir=str(self.cand),
                inner_cmd=["/usr/bin/python3", "-c", probe],
                scratch_dir=str(self.scratch),
                timeout_s=15,
                memory_mb=512,
                overlay_candidate=False,
            )
            self.assertTrue(res.isolation_verified)
            self.assertFalse(res.timed_out, f"Unexpected timeout: {res.stderr}")
            self.assertEqual(res.exit_code, 0, f"Probe failed: {res.stderr}")
            report = json.loads(res.stdout)

            for k, v in report.items():
                if k.startswith(("net_", "read_", "write_", "env_")):
                    self.assertTrue(str(v).startswith("BLOCKED"), f"Escape vector NOT blocked: {k}={v}")
            self.assertEqual(len(self.host_hits), 0)
            self.assertEqual(report["lc_all"], "C")
            self.assertEqual(report["tz"], "UTC")
            self.assertEqual(report["hostname"], "moonbit-sandbox")
            self.assertLessEqual(report["proc_pid_count"], 5)
            self.assertEqual(report["cand_read"], "fn main() {}")
            self.assertEqual(report["scratch_write"], "OK")
            self.assertEqual((self.scratch / "artifact.txt").read_text(), "clean-output")
            self.assertFalse((self.cand / "escape.mbt").exists())
        finally:
            for k, v in old_env.items():
                if v is None:
                    os.environ.pop(k, None)
                else:
                    os.environ[k] = v

    def test_p0_03_run_sandboxed_job_rejects_unsafe_mounts_and_bounds_output_and_memory(self) -> None:
        # Reject forbidden credential mounts & secret env vars before spawning
        with self.assertRaises(sr.SandboxPolicyError):
            sr.run_sandboxed_job(
                candidate_dir=str(self.cand),
                inner_cmd=["/usr/bin/true"],
                extra_ro_binds=[("/home/hoskinson/.ssh", "/work/ssh")],
            )
        with self.assertRaises(sr.SandboxPolicyError):
            sr.run_sandboxed_job(
                candidate_dir=str(self.cand),
                inner_cmd=["/usr/bin/true"],
                extra_env={"AWS_SECRET_ACCESS_KEY": "nope"},
            )
        with self.assertRaises(sr.SandboxPolicyError):
            sr.run_sandboxed_job(
                candidate_dir=str(self.cand),
                inner_cmd=["/usr/bin/true"],
                memory_mb=16,
            )

        # Bounded stdout truncation
        res_trunc = sr.run_sandboxed_job(
            candidate_dir=str(self.cand),
            inner_cmd=["/usr/bin/python3", "-c", "print('A' * 65536)"],
            timeout_s=10,
            memory_mb=256,
            max_output_bytes=2048,
        )
        self.assertEqual(res_trunc.exit_code, 0)
        self.assertTrue(res_trunc.output_truncated)
        self.assertLessEqual(len(res_trunc.stdout.encode("utf-8")), 2048)

        # Memory cap enforcement (dirty 160 MiB of unique pages inside 64 MiB RAM + 32 MiB swap cap -> OOM!)
        res_oom = sr.run_sandboxed_job(
            candidate_dir=str(self.cand),
            inner_cmd=[
                "/usr/bin/python3",
                "-c",
                "b = bytearray(160 * 1024 * 1024)\nfor i in range(0, len(b), 4096): b[i] = (i // 4096) & 0xff\nprint(b[-1])",
            ],
            timeout_s=15,
            memory_mb=64,
        )
        self.assertNotEqual(res_oom.exit_code, 0, "160 MiB dirty allocation should fail inside 64 MiB memory cap")
        self.assertTrue(res_oom.oom_killed or res_oom.exit_code in (137, 143, -9, -15, 1), f"res={res_oom}")

        # Reusable CLI `job` subcommand
        proc = subprocess.run(
            [
                sys.executable,
                str(RUNNER_SCRIPT),
                "job",
                "--candidate-dir",
                str(self.cand),
                "--timeout-s",
                "10",
                "--memory-mb",
                "256",
                "--",
                "/usr/bin/python3",
                "-c",
                "import os; print(os.environ['LC_ALL'], os.environ['TZ'])",
            ],
            capture_output=True,
            text=True,
            timeout=15,
        )
        self.assertEqual(proc.returncode, 0, f"stderr={proc.stderr}")
        job_out = json.loads(proc.stdout)
        self.assertTrue(job_out["isolation_verified"])
        self.assertEqual(job_out["stdout"].strip(), "C UTC")

    def test_timeout_enforced_and_kills_process_tree(self) -> None:
        t0 = time.monotonic()
        res = sr.run_sandboxed_job(
            candidate_dir=str(self.cand),
            inner_cmd=["/usr/bin/python3", "-c", "import time; time.sleep(30)"],
            timeout_s=1,
            memory_mb=256,
            overlay_candidate=False,
        )
        elapsed = time.monotonic() - t0
        self.assertTrue(res.timed_out)
        self.assertIsNone(res.exit_code)
        self.assertLess(elapsed, 5.0)

    def test_overlay_mode_never_mutates_host_candidate(self) -> None:
        res = sr.run_sandboxed_job(
            candidate_dir=str(self.cand),
            inner_cmd=["/usr/bin/python3", "-c", "open('/work/src/_build_ephemeral', 'w').write('x')"],
            timeout_s=10,
            memory_mb=256,
            overlay_candidate=True,
        )
        self.assertEqual(res.exit_code, 0)
        self.assertFalse((self.cand / "_build_ephemeral").exists())


class TestIter2P008TrustedIssuersAndP004CacheProvenance(unittest.TestCase):
    """Verify P0-08 (no default signing keys, no self-trusted writers) and P0-04 (method/spec cache keys & provenance)."""

    def test_p0_08_cli_fails_closed_without_supervisor_trust_and_rejects_untrusted_writer(self) -> None:
        if not LEDGERFLOW_DIR.is_dir():
            self.skipTest("beta-app/ledgerflow not present")
        with tempfile.TemporaryDirectory(prefix="iter2-p008-") as td:
            root = Path(td)
            trust_path, att_key, _ = _make_ephemeral_trust_files(root)
            clean_env = {k: v for k, v in os.environ.items() if not k.startswith("SELUNE_")}

            base_cmd = [
                sys.executable,
                str(RUNNER_SCRIPT),
                "validate",
                "--method",
                "moon-check",
                "--candidate",
                "cand:p008-01",
                "--candidate-dir",
                str(LEDGERFLOW_DIR),
                "--closure-digest",
                "cl:sha256:" + "1" * 64,
                "--obligation",
                "check:ledgerflow",
                "--spec-digest",
                "spec:sha256:" + "2" * 64,
                "--toolchain-digest",
                TOOLCHAIN_DIGEST,
                "--definitions",
                "def:packages/auth/fn/verify",
            ]

            # 1. Missing supervisor trust config -> MUST FAIL CLOSED (exit 2, untrusted)
            r_no_trust = subprocess.run(
                base_cmd + ["--writer-id", "supervisor-worker-1"],
                env=clean_env,
                capture_output=True,
                text=True,
                timeout=20,
            )
            self.assertEqual(r_no_trust.returncode, 2)
            self.assertIn("untrusted", r_no_trust.stderr)

            # 2. Valid trust config, BUT caller claims an unprovisioned writer_id -> MUST FAIL CLOSED!
            r_rogue = subprocess.run(
                base_cmd + ["--trust-config", str(trust_path), "--writer-id", "rogue-caller"],
                env=clean_env,
                capture_output=True,
                text=True,
                timeout=20,
            )
            self.assertEqual(r_rogue.returncode, 2)
            self.assertIn("untrusted", r_rogue.stderr)

            # 3. Provisioned supervisor trust config + provisioned writer_id -> PASS + verified DSSE + schema!
            ev_out = root / "ev.json"
            att_out = root / "att.json"
            cache_db = root / "cache.db"
            r_ok = subprocess.run(
                base_cmd
                + [
                    "--trust-config",
                    str(trust_path),
                    "--writer-id",
                    "supervisor-worker-1",
                    "--cache-db",
                    str(cache_db),
                    "--sample-rate-bps",
                    "10000",
                    "--out-evidence",
                    str(ev_out),
                    "--out-attestation",
                    str(att_out),
                ],
                env=clean_env,
                capture_output=True,
                text=True,
                timeout=30,
            )
            self.assertEqual(r_ok.returncode, 0, f"stderr={r_ok.stderr}")
            rec1 = json.loads(ev_out.read_text(encoding="utf-8"))
            att1 = json.loads(att_out.read_text(encoding="utf-8"))
            assert_conforms_to_evidence_schema(self, rec1)
            self.assertFalse(sr.is_cache_derived_record(rec1))
            sr.verify_whole_program_fresh_execution(rec1)
            self.assertEqual(sr.verify_intoto_slsa_envelope(att1, att_key)["evidence_id"], rec1["evidence_id"])

            # 4. Second run with same inputs on cand:p008-02 -> cache hit emits exact cache provenance!
            r_hit = subprocess.run(
                [
                    sys.executable,
                    str(RUNNER_SCRIPT),
                    "validate",
                    "--method",
                    "moon-check",
                    "--candidate",
                    "cand:p008-02",
                    "--candidate-dir",
                    str(LEDGERFLOW_DIR),
                    "--closure-digest",
                    "cl:sha256:" + "1" * 64,
                    "--obligation",
                    "check:ledgerflow",
                    "--spec-digest",
                    "spec:sha256:" + "2" * 64,
                    "--toolchain-digest",
                    TOOLCHAIN_DIGEST,
                    "--definitions",
                    "def:packages/auth/fn/verify",
                    "--trust-config",
                    str(trust_path),
                    "--writer-id",
                    "supervisor-worker-1",
                    "--cache-db",
                    str(cache_db),
                    "--sample-rate-bps",
                    "10000",
                ],
                env=clean_env,
                capture_output=True,
                text=True,
                timeout=30,
            )
            self.assertEqual(r_hit.returncode, 0, f"stderr={r_hit.stderr}")
            rec2 = json.loads(r_hit.stdout)
            assert_conforms_to_evidence_schema(self, rec2)
            self.assertTrue(sr.is_cache_derived_record(rec2))
            self.assertIn(f"cache_origin_evidence:{rec1['evidence_id']}", rec2["assumptions"])
            self.assertIn(f"cache_origin_receipt:{rec1['receipt_digest']}", rec2["assumptions"])
            self.assertIn("cache_origin_method:moon-check", rec2["assumptions"])
            # P0-04: Whole-program fresh check MUST reject a cache-derived record!
            with self.assertRaises(sr.EvidencePolicyError):
                sr.verify_whole_program_fresh_execution(rec2)

    def test_p0_04_cache_key_binds_method_and_spec_and_rejects_cross_rebinding(self) -> None:
        cl = "cl:sha256:" + "a" * 64
        sp1 = "spec:sha256:" + "1" * 64
        sp2 = "spec:sha256:" + "2" * 64

        k_test_sp1 = sr.compute_cache_key("tests:auth", cl, TOOLCHAIN_DIGEST, [], method="moon-test", specification_digest=sp1)
        k_check_sp1 = sr.compute_cache_key("tests:auth", cl, TOOLCHAIN_DIGEST, [], method="moon-check", specification_digest=sp1)
        k_test_sp2 = sr.compute_cache_key("tests:auth", cl, TOOLCHAIN_DIGEST, [], method="moon-test", specification_digest=sp2)
        k_overlay = sr.compute_cache_key(
            "tests:auth",
            cl,
            TOOLCHAIN_DIGEST,
            [],
            method="moon-test",
            specification_digest=sp1,
            execution_policy="bwrap-unshare-net:overlay-src:solvers=none:C:UTC",
        )
        self.assertEqual(len({k_test_sp1, k_check_sp1, k_test_sp2, k_overlay}), 4)

        rec = sr.build_evidence_record(
            candidate="cand:1",
            closure_digest=cl,
            definitions=["def:packages/auth/fn/verify"],
            obligation="tests:auth",
            specification_digest=sp1,
            method="moon-test",
            toolchain_digest=TOOLCHAIN_DIGEST,
            timeout_s=30,
            assumptions=["sandbox:bwrap-unshare-net"],
            result="passed",
            receipt_digest="sha256:" + "c" * 64,
        )
        # Rebinding a moon-test record as moon-check or under sp2 MUST fail!
        with self.assertRaises(sr.EvidencePolicyError):
            sr.build_cache_provenance_record(
                rec,
                new_candidate="cand:2",
                new_definitions=["def:packages/auth/fn/verify"],
                cache_key=k_check_sp1,
                expected_method="moon-check",
                expected_obligation="tests:auth",
                expected_spec_digest=sp1,
                expected_closure_digest=cl,
                expected_toolchain_digest=TOOLCHAIN_DIGEST,
            )
        with self.assertRaises(sr.EvidencePolicyError):
            sr.build_cache_provenance_record(
                rec,
                new_candidate="cand:2",
                new_definitions=["def:packages/auth/fn/verify"],
                cache_key=k_test_sp2,
                expected_method="moon-test",
                expected_obligation="tests:auth",
                expected_spec_digest=sp2,
                expected_closure_digest=cl,
                expected_toolchain_digest=TOOLCHAIN_DIGEST,
            )

    def test_p0_08_load_supervisor_trust_config_rejects_weak_and_missing(self) -> None:
        with self.assertRaises(sr.TrustConfigurationError):
            sr.load_supervisor_trust_config(env={})
        with self.assertRaises(sr.TrustConfigurationError):
            sr.load_supervisor_trust_config(
                env={
                    "SELUNE_BUILDER_ID": "https://b",
                    "SELUNE_ATTESTATION_KEY_HEX": "deadbeef",  # too short (< 32B)
                    "SELUNE_TRUSTED_WRITERS_JSON": json.dumps({"w1": "aa" * 32}),
                }
            )
        cfg = sr.load_supervisor_trust_config(
            env={
                "SELUNE_BUILDER_ID": "https://selune.internal/b1",
                "SELUNE_ATTESTATION_KEY_HEX": "11" * 32,
                "SELUNE_TRUSTED_WRITERS_JSON": json.dumps({"w1": "22" * 32}),
            }
        )
        self.assertEqual(cfg.builder_id, "https://selune.internal/b1")
        self.assertEqual(cfg.writer_secret_for("w1"), bytes.fromhex("22" * 32))
        with self.assertRaises(sr.UntrustedWriterError):
            cfg.writer_secret_for("w2")


class TestM3LiveMoonBitValidationAndP108Prover(unittest.TestCase):
    """Execute real moon check, moon test, and moon prove (with & without solvers) inside bwrap --unshare-net."""

    def test_live_ledgerflow_check_test_prove_and_schema_compliance(self) -> None:
        if not LEDGERFLOW_DIR.is_dir():
            self.skipTest("beta-app/ledgerflow not present")
        att_key = secrets.token_bytes(32)
        w_key = secrets.token_bytes(32)
        cl = "cl:sha256:" + "1" * 64
        spec = "spec:sha256:" + "2" * 64
        defs = ["def:packages/auth/fn/verify", "def:packages/ledger/fn/post"]

        # 1. Real moon check inside strict RO bwrap
        rec_chk, env_chk, sarif_chk, sb_chk = sr.validate_obligation(
            method="moon-check",
            candidate="cand:ledgerflow-baseline",
            candidate_dir=str(LEDGERFLOW_DIR),
            closure_digest=cl,
            definitions=defs,
            obligation="check:ledgerflow",
            specification_digest=spec,
            toolchain_digest=TOOLCHAIN_DIGEST,
            timeout_s=30,
            overlay_candidate=False,
            signing_key=att_key,
        )
        self.assertEqual(rec_chk["result"], "passed", f"stderr={sb_chk.stderr}\nstdout={sb_chk.stdout}")
        assert_conforms_to_evidence_schema(self, rec_chk)
        self.assertEqual(sr.verify_intoto_slsa_envelope(env_chk, att_key)["evidence_id"], rec_chk["evidence_id"])
        self.assertTrue(sarif_chk["runs"][0]["invocations"][0]["executionSuccessful"])

        # 2. Real moon test inside strict RO bwrap
        rec_tst, env_tst, sarif_tst, sb_tst = sr.validate_obligation(
            method="moon-test",
            candidate="cand:ledgerflow-baseline",
            candidate_dir=str(LEDGERFLOW_DIR),
            closure_digest=cl,
            definitions=defs,
            obligation="tests:ledgerflow",
            specification_digest=spec,
            toolchain_digest=TOOLCHAIN_DIGEST,
            timeout_s=30,
            overlay_candidate=False,
            signing_key=att_key,
        )
        self.assertEqual(rec_tst["result"], "passed", f"stderr={sb_tst.stderr}\nstdout={sb_tst.stdout}")
        self.assertIn("failed: 0", sb_tst.stdout)
        assert_conforms_to_evidence_schema(self, rec_tst)
        self.assertEqual(sr.verify_intoto_slsa_envelope(env_tst, att_key)["evidence_id"], rec_tst["evidence_id"])

        # 3. Real moon prove WITHOUT solvers mounted -> MUST report 'unsupported'
        rec_prv_nosolver, _, sarif_prv_ns, _ = sr.validate_obligation(
            method="moon-prove",
            candidate="cand:ledgerflow-nosolver",
            candidate_dir=str(LEDGERFLOW_DIR),
            closure_digest=cl,
            definitions=defs,
            obligation="prove:ledgerflow",
            specification_digest=spec,
            toolchain_digest=TOOLCHAIN_DIGEST,
            flags=["packages/ledger/kernel"],
            timeout_s=30,
            solver_bins=[],
            overlay_candidate=False,
            signing_key=att_key,
        )
        self.assertEqual(rec_prv_nosolver["result"], "unsupported")
        self.assertIn("prover_or_why3_unavailable", rec_prv_nosolver["assumptions"])
        assert_conforms_to_evidence_schema(self, rec_prv_nosolver)
        self.assertFalse(sarif_prv_ns["runs"][0]["invocations"][0]["executionSuccessful"])

        # 4. P1-08: Real moon prove WITH RO-mounted solvers on ledgerflow kernel -> 'proved' with named obligations!
        solvers = _find_host_solvers()
        if solvers and (LEDGERFLOW_DIR / "packages" / "ledger" / "kernel").is_dir():
            rec_prv_ok, env_prv_ok, sarif_prv_ok, sb_prv_ok = sr.validate_obligation(
                method="moon-prove",
                candidate="cand:ledgerflow-proved",
                candidate_dir=str(LEDGERFLOW_DIR),
                closure_digest=cl,
                definitions=["def:packages/ledger/kernel/fn/check_balanced"],
                obligation="prove:ledger_kernel",
                specification_digest=spec,
                toolchain_digest=TOOLCHAIN_DIGEST,
                flags=["packages/ledger/kernel"],
                timeout_s=45,
                solver_bins=solvers,
                required_proved_packages=["hoskinson/ledgerflow/packages/ledger/kernel"],
                overlay_candidate=False,
                signing_key=att_key,
            )
            self.assertEqual(
                rec_prv_ok["result"],
                "proved",
                f"Expected proved with solvers={solvers}; stdout={sb_prv_ok.stdout} stderr={sb_prv_ok.stderr}",
            )
            assert_conforms_to_evidence_schema(self, rec_prv_ok)
            self.assertTrue(any(a.startswith("proved_goals_total:") for a in rec_prv_ok["assumptions"]))
            self.assertTrue(
                any(a.startswith("proved_obligation:hoskinson/ledgerflow/packages/ledger/kernel:") for a in rec_prv_ok["assumptions"])
            )
            self.assertEqual(sr.verify_intoto_slsa_envelope(env_prv_ok, att_key)["evidence_id"], rec_prv_ok["evidence_id"])
            self.assertTrue(sarif_prv_ok["runs"][0]["invocations"][0]["executionSuccessful"])

            # Requesting a non-existent required proved package MUST fail closed!
            rec_prv_missing_req, _, _, _ = sr.validate_obligation(
                method="moon-prove",
                candidate="cand:ledgerflow-missing-req",
                candidate_dir=str(LEDGERFLOW_DIR),
                closure_digest=cl,
                definitions=["def:packages/ledger/kernel/fn/check_balanced"],
                obligation="prove:ledger_kernel",
                specification_digest=spec,
                toolchain_digest=TOOLCHAIN_DIGEST,
                flags=["packages/ledger/kernel"],
                timeout_s=45,
                solver_bins=solvers,
                required_proved_packages=["hoskinson/ledgerflow/packages/nonexistent"],
                overlay_candidate=False,
                signing_key=att_key,
            )
            self.assertEqual(rec_prv_missing_req["result"], "failed")
            assert_conforms_to_evidence_schema(self, rec_prv_missing_req)

        # 5. Live 100% sampled cache verification against real bwrap moon-test -> ZERO drift!
        with tempfile.TemporaryDirectory(prefix="m3-live-cache-") as td:
            cache = sr.PersistentEvidenceCache(
                os.path.join(td, "live.db"),
                trusted_writers={"bwrap-worker-1": w_key},
                sample_rate_bps=10000,
                seed=99,
                attestation_verify_key=att_key,
            )
            try:
                ck = sr.compute_cache_key(
                    "tests:ledgerflow",
                    cl,
                    TOOLCHAIN_DIGEST,
                    [],
                    method="moon-test",
                    specification_digest=spec,
                )
                wsig = sr.sign_cache_write("bwrap-worker-1", w_key, ck, rec_tst["evidence_id"])
                self.assertEqual(cache.store("bwrap-worker-1", wsig, ck, rec_tst, attestation=env_tst), "cached")

                def _fresh_bwrap_test() -> dict:
                    r, _, _, _ = sr.validate_obligation(
                        method="moon-test",
                        candidate="cand:ledgerflow-rerun",
                        candidate_dir=str(LEDGERFLOW_DIR),
                        closure_digest=cl,
                        definitions=defs,
                        obligation="tests:ledgerflow",
                        specification_digest=spec,
                        toolchain_digest=TOOLCHAIN_DIGEST,
                        timeout_s=30,
                        overlay_candidate=False,
                    )
                    return r

                outcome, hit = cache.lookup(
                    ck,
                    "tests:ledgerflow",
                    _fresh_bwrap_test,
                    expected_method="moon-test",
                    expected_spec_digest=spec,
                    expected_closure_digest=cl,
                    expected_toolchain_digest=TOOLCHAIN_DIGEST,
                )
                self.assertEqual(outcome, "sampled_hit_verified")
                self.assertEqual(hit["result"], "passed")
                self.assertEqual(cache.sampled_reruns, 1)
                self.assertEqual(cache.drift_events, 0)
            finally:
                cache.close()

    def test_p1_08_zero_goal_proof_and_broken_and_timeout_moonbit_projects(self) -> None:
        att_key = secrets.token_bytes(32)
        cl = "cl:sha256:" + "3" * 64
        spec = "spec:sha256:" + "4" * 64
        defs = ["def:broken/pkg/fn_bad"]
        solvers = _find_host_solvers()

        with tempfile.TemporaryDirectory(prefix="m3-broken-") as td:
            proj = Path(td) / "badproj"
            proj.mkdir()
            (proj / "moon.mod").write_text('name = "hoskinson/badproj"\nversion = "0.1.0"\n', encoding="utf-8")
            (proj / "moon.pkg").write_text("proof_enabled = true\n", encoding="utf-8")

            # A. P1-08: Zero-goal proof package exits 0 with `0 goals proved` -> MUST NOT return `proved`!
            if solvers:
                (proj / "lib.mbt").write_text("///|\npub fn plain(x : Int) -> Int {\n  x + 1\n}\n", encoding="utf-8")
                rec_zero, _, sarif_zero, sb_zero = sr.validate_obligation(
                    method="moon-prove",
                    candidate="cand:zero-goals",
                    candidate_dir=str(proj),
                    closure_digest=cl,
                    definitions=defs,
                    obligation="prove:zero_goals",
                    specification_digest=spec,
                    toolchain_digest=TOOLCHAIN_DIGEST,
                    timeout_s=20,
                    solver_bins=solvers,
                    overlay_candidate=False,
                    signing_key=att_key,
                )
                self.assertEqual(sb_zero.exit_code, 0)
                self.assertNotEqual(rec_zero["result"], "proved")
                self.assertEqual(rec_zero["result"], "unsupported")
                self.assertIn("prover_zero_goals_proved", rec_zero["assumptions"])
                assert_conforms_to_evidence_schema(self, rec_zero)
                self.assertFalse(sarif_zero["runs"][0]["invocations"][0]["executionSuccessful"])

                # B. P1-08: Unprovable proof goal -> MUST NOT return `proved` (timeout/failed)!
                (proj / "lib.mbt").write_text(
                    "///|\npub fn wrong(x : Int) -> Int where {\n  proof_ensure: result => result == x + 2,\n} {\n  x + 1\n}\n",
                    encoding="utf-8",
                )
                rec_wrong, _, _, _ = sr.validate_obligation(
                    method="moon-prove",
                    candidate="cand:wrong-proof",
                    candidate_dir=str(proj),
                    closure_digest=cl,
                    definitions=defs,
                    obligation="prove:wrong",
                    specification_digest=spec,
                    toolchain_digest=TOOLCHAIN_DIGEST,
                    timeout_s=20,
                    solver_bins=solvers,
                    overlay_candidate=False,
                    signing_key=att_key,
                )
                self.assertNotEqual(rec_wrong["result"], "proved")
                self.assertIn(rec_wrong["result"], ("timeout", "failed", "counterexample", "disproved"))
                assert_conforms_to_evidence_schema(self, rec_wrong)

            # C. Type error -> failed + real SARIF diagnostic
            (proj / "moon.pkg").write_text("\n", encoding="utf-8")
            (proj / "lib.mbt").write_text('///|\npub fn bad(x : Int) -> String {\n  x + 1\n}\n', encoding="utf-8")
            rec_err, _, sarif_err, _ = sr.validate_obligation(
                method="moon-check",
                candidate="cand:broken-type",
                candidate_dir=str(proj),
                closure_digest=cl,
                definitions=defs,
                obligation="check:badproj",
                specification_digest=spec,
                toolchain_digest=TOOLCHAIN_DIGEST,
                timeout_s=20,
                overlay_candidate=False,
                signing_key=att_key,
            )
            self.assertEqual(rec_err["result"], "failed")
            assert_conforms_to_evidence_schema(self, rec_err)
            self.assertFalse(sarif_err["runs"][0]["invocations"][0]["executionSuccessful"])
            self.assertGreaterEqual(len(sarif_err["runs"][0]["results"]), 1)
            self.assertTrue(sarif_err["runs"][0]["results"][0]["ruleId"].startswith("E"))

            # D. Infinite loop test -> MUST record 'timeout', NEVER 'passed'!
            (proj / "lib.mbt").write_text(
                '///|\ntest "hang forever" {\n  let mut i = 0\n  for ;; {\n    i = i + 1\n  }\n  ignore(i)\n}\n',
                encoding="utf-8",
            )
            rec_to, _, sarif_to, _ = sr.validate_obligation(
                method="moon-test",
                candidate="cand:hang-test",
                candidate_dir=str(proj),
                closure_digest=cl,
                definitions=defs,
                obligation="tests:hang",
                specification_digest=spec,
                toolchain_digest=TOOLCHAIN_DIGEST,
                timeout_s=2,
                overlay_candidate=False,
                signing_key=att_key,
            )
            self.assertEqual(rec_to["result"], "timeout")
            assert_conforms_to_evidence_schema(self, rec_to)
            self.assertFalse(sarif_to["runs"][0]["invocations"][0]["executionSuccessful"])


class TestM3EvidenceAndCache(unittest.TestCase):
    """Verify Evidence policies, DSSE in-toto/SLSA signing, SARIF 2.1.0, and Cache invariants."""

    def _mk_record(
        self,
        obligation: str,
        result: str,
        candidate: str = "cand:1",
        closure: str = "cl:sha256:" + "a" * 64,
        method: str = "moon-test",
        spec_digest: str = "spec:sha256:" + "b" * 64,
    ) -> dict:
        return sr.build_evidence_record(
            candidate=candidate,
            closure_digest=closure,
            definitions=["def:packages/auth/fn/verify"],
            obligation=obligation,
            specification_digest=spec_digest,
            method=method,
            toolchain_digest=TOOLCHAIN_DIGEST,
            timeout_s=30,
            assumptions=[],
            result=result,
            receipt_digest="sha256:" + "c" * 64,
        )

    def test_no_upgrade_invariant(self) -> None:
        forbidden_pairs = [
            ("timeout", "passed"),
            ("timeout", "proved"),
            ("passed", "proved"),
            ("failed", "passed"),
            ("disproved", "passed"),
            ("counterexample", "passed"),
            ("unknown", "passed"),
            ("unsupported", "passed"),
            ("cancelled", "passed"),
            ("tool-error", "passed"),
            ("disproved", "failed"),
            ("counterexample", "unknown"),
        ]
        for frm, to in forbidden_pairs:
            with self.assertRaises(sr.EvidencePolicyError, msg=f"Should reject {frm}->{to}"):
                sr.verify_no_upgrade(frm, to)
        for s in sr.VALID_STATUSES:
            sr.verify_no_upgrade(s, s)

    def test_subject_binding_rejects_wrong_candidate_or_closure(self) -> None:
        cl_a = "cl:sha256:" + "a" * 64
        cl_b = "cl:sha256:" + "b" * 64
        rec = self._mk_record("tests:auth", "passed", candidate="cand:A", closure=cl_a)
        assert_conforms_to_evidence_schema(self, rec)
        sr.verify_subject_binding(rec, "cand:A", cl_a)
        with self.assertRaises(sr.EvidencePolicyError):
            sr.verify_subject_binding(rec, "cand:B", cl_a)
        with self.assertRaises(sr.EvidencePolicyError):
            sr.verify_subject_binding(rec, "cand:A", cl_b)

    def test_dsse_intoto_slsa_and_sarif_roundtrip(self) -> None:
        rec = self._mk_record("tests:auth", "failed")
        assert_conforms_to_evidence_schema(self, rec)
        key = secrets.token_bytes(32)
        env = sr.sign_intoto_slsa_envelope(rec, key, keyid="hmac-sha256:supervisor:test", flags=["--frozen"])
        verified = sr.verify_intoto_slsa_envelope(env, key)
        self.assertEqual(verified["evidence_id"], rec["evidence_id"])
        bad_key = secrets.token_bytes(32)
        with self.assertRaises(sr.EvidencePolicyError):
            sr.verify_intoto_slsa_envelope(env, bad_key)
        sarif = sr.export_sarif_2_1_0(
            rec,
            [sr.Diagnostic("E4001", "error", "type mismatch", "src/auth.mbt", 12, 5, 12, 18)],
        )
        self.assertEqual(sarif["version"], "2.1.0")
        self.assertEqual(len(sarif["runs"]), 1)
        self.assertFalse(sarif["runs"][0]["invocations"][0]["executionSuccessful"])
        self.assertEqual(sarif["runs"][0]["results"][0]["ruleId"], "E4001")

    def test_cache_never_serves_untrusted_timeout_tool_error_cancelled_or_quarantined(self) -> None:
        cl_a = "cl:sha256:" + "a" * 64
        sp_b = "spec:sha256:" + "b" * 64
        w_key = secrets.token_bytes(32)
        with tempfile.TemporaryDirectory(prefix="m3-cache-") as td:
            # P0-08: Reject empty or weak trusted_writers
            with self.assertRaises(sr.TrustConfigurationError):
                sr.PersistentEvidenceCache(os.path.join(td, "empty.db"), trusted_writers={})
            with self.assertRaises(sr.TrustConfigurationError):
                sr.PersistentEvidenceCache(os.path.join(td, "weak.db"), trusted_writers={"w": b"short"})

            db_path = os.path.join(td, "cache.db")
            cache = sr.PersistentEvidenceCache(
                db_path,
                trusted_writers={"worker-trusted": w_key},
                sample_rate_bps=100,
                seed=42,
            )
            try:
                rec_pass = self._mk_record("tests:auth", "passed")
                key = sr.compute_cache_key("tests:auth", cl_a, TOOLCHAIN_DIGEST, [], method="moon-test", specification_digest=sp_b)
                with self.assertRaises(sr.UntrustedWriterError):
                    cache.store("rogue-agent", "deadbeef", key, rec_pass)
                with self.assertRaises(sr.UntrustedWriterError):
                    cache.store("worker-trusted", "forged-sig", key, rec_pass)

                for bad_status in ("timeout", "tool-error", "cancelled", "unknown", "unsupported"):
                    k = sr.compute_cache_key(
                        f"tests:{bad_status}", cl_a, TOOLCHAIN_DIGEST, [], method="moon-test", specification_digest=sp_b
                    )
                    rec = self._mk_record(f"tests:{bad_status}", bad_status)
                    assert_conforms_to_evidence_schema(self, rec)
                    wsig = sr.sign_cache_write("worker-trusted", w_key, k, rec["evidence_id"])
                    self.assertEqual(cache.store("worker-trusted", wsig, k, rec), "audit_only_non_servable")
                    outcome, hit = cache.lookup(
                        k,
                        f"tests:{bad_status}",
                        lambda r=rec: r,
                        expected_method="moon-test",
                        expected_spec_digest=sp_b,
                        expected_closure_digest=cl_a,
                        expected_toolchain_digest=TOOLCHAIN_DIGEST,
                    )
                    self.assertEqual(outcome, "miss")
                    self.assertIsNone(hit)

                cache.quarantine_obligation("tests:flaky", "intermittent clock dependency")
                kf = sr.compute_cache_key("tests:flaky", cl_a, TOOLCHAIN_DIGEST, [], method="moon-test", specification_digest=sp_b)
                rec_flaky = self._mk_record("tests:flaky", "passed")
                wsig_f = sr.sign_cache_write("worker-trusted", w_key, kf, rec_flaky["evidence_id"])
                self.assertEqual(cache.store("worker-trusted", wsig_f, kf, rec_flaky), "audit_only_quarantined")
                outcome, hit = cache.lookup(
                    kf,
                    "tests:flaky",
                    lambda: rec_flaky,
                    expected_method="moon-test",
                    expected_spec_digest=sp_b,
                    expected_closure_digest=cl_a,
                    expected_toolchain_digest=TOOLCHAIN_DIGEST,
                )
                self.assertEqual(outcome, "bypassed_quarantined")
                self.assertIsNone(hit)

                # Tampering with stored SQLite writer_sig MUST evict on read!
                wsig_ok = sr.sign_cache_write("worker-trusted", w_key, key, rec_pass["evidence_id"])
                self.assertEqual(cache.store("worker-trusted", wsig_ok, key, rec_pass), "cached")
                conn = sqlite3.connect(db_path)
                conn.execute("UPDATE cache_entries SET writer_sig = '0000' WHERE cache_key = ?", (key,))
                conn.commit()
                conn.close()
                outcome_tamp, hit_tamp = cache.lookup(
                    key,
                    "tests:auth",
                    lambda: rec_pass,
                    expected_method="moon-test",
                    expected_spec_digest=sp_b,
                    expected_closure_digest=cl_a,
                    expected_toolchain_digest=TOOLCHAIN_DIGEST,
                )
                self.assertEqual(outcome_tamp, "miss")
                self.assertIsNone(hit_tamp)
            finally:
                cache.close()

    def test_cache_sampled_reruns_1pct_and_100pct_and_drift_fail_closed(self) -> None:
        cl_a = "cl:sha256:" + "a" * 64
        sp_b = "spec:sha256:" + "b" * 64
        w_key = secrets.token_bytes(32)
        with tempfile.TemporaryDirectory(prefix="m3-sample-") as td:
            with self.assertRaises(ValueError):
                sr.PersistentEvidenceCache(
                    os.path.join(td, "bad.db"),
                    trusted_writers={"worker-trusted": w_key},
                    sample_rate_bps=50,
                )

            c1 = sr.PersistentEvidenceCache(
                os.path.join(td, "c1.db"),
                trusted_writers={"worker-trusted": w_key},
                sample_rate_bps=100,
                seed=20261128,
            )
            try:
                rec = self._mk_record("tests:ledger", "passed")
                k = sr.compute_cache_key("tests:ledger", cl_a, TOOLCHAIN_DIGEST, [], method="moon-test", specification_digest=sp_b)
                wsig = sr.sign_cache_write("worker-trusted", w_key, k, rec["evidence_id"])
                self.assertEqual(c1.store("worker-trusted", wsig, k, rec), "cached")
                for _ in range(2000):
                    outcome, got = c1.lookup(
                        k,
                        "tests:ledger",
                        lambda: rec,
                        expected_method="moon-test",
                        expected_spec_digest=sp_b,
                        expected_closure_digest=cl_a,
                        expected_toolchain_digest=TOOLCHAIN_DIGEST,
                    )
                    self.assertIn(outcome, ("hit", "sampled_hit_verified"))
                    self.assertEqual(got["result"], "passed")
                self.assertGreaterEqual(c1.sampled_reruns, 10)
                self.assertEqual(c1.drift_events, 0)
            finally:
                c1.close()

            c100 = sr.PersistentEvidenceCache(
                os.path.join(td, "c100.db"),
                trusted_writers={"worker-trusted": w_key},
                sample_rate_bps=10000,
                seed=1,
            )
            try:
                rec = self._mk_record("tests:ledger", "passed")
                k = sr.compute_cache_key("tests:ledger", cl_a, TOOLCHAIN_DIGEST, [], method="moon-test", specification_digest=sp_b)
                wsig = sr.sign_cache_write("worker-trusted", w_key, k, rec["evidence_id"])
                c100.store("worker-trusted", wsig, k, rec)
                for _ in range(25):
                    outcome, got = c100.lookup(
                        k,
                        "tests:ledger",
                        lambda: rec,
                        expected_method="moon-test",
                        expected_spec_digest=sp_b,
                        expected_closure_digest=cl_a,
                        expected_toolchain_digest=TOOLCHAIN_DIGEST,
                    )
                    self.assertEqual(outcome, "sampled_hit_verified")
                    self.assertEqual(got["result"], "passed")
                self.assertEqual(c100.sampled_reruns, 25)
                self.assertEqual(c100.drift_events, 0)

                drifted = self._mk_record("tests:ledger", "failed")
                with self.assertRaises(sr.CacheDriftError) as ctx:
                    c100.lookup(
                        k,
                        "tests:ledger",
                        lambda: drifted,
                        expected_method="moon-test",
                        expected_spec_digest=sp_b,
                        expected_closure_digest=cl_a,
                        expected_toolchain_digest=TOOLCHAIN_DIGEST,
                    )
                self.assertEqual(ctx.exception.cached_status, "passed")
                self.assertEqual(ctx.exception.fresh_status, "failed")
                self.assertEqual(c100.drift_events, 1)
                outcome_after, got_after = c100.lookup(
                    k,
                    "tests:ledger",
                    lambda: rec,
                    expected_method="moon-test",
                    expected_spec_digest=sp_b,
                    expected_closure_digest=cl_a,
                    expected_toolchain_digest=TOOLCHAIN_DIGEST,
                )
                self.assertEqual(outcome_after, "miss")
                self.assertIsNone(got_after)
            finally:
                c100.close()


if __name__ == "__main__":
    unittest.main(verbosity=2)
