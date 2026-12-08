#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.local/bin:$PATH"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export QUINT_SUITE_DIR="$SCRIPT_DIR"
export QUINT_MAX_SAMPLES="${QUINT_MAX_SAMPLES:-2000}"
export QUINT_MAX_STEPS="${QUINT_MAX_STEPS:-20}"
export QUINT_SEED="${QUINT_SEED:-0x21296517}"
export QUINT_JOBS="${QUINT_JOBS:-4}"
export QUINT_THREADS_PER_JOB="${QUINT_THREADS_PER_JOB:-3}"
export QUINT_TRY_VERIFY="${QUINT_TRY_VERIFY:-0}"
export QUINT_VERIFY_MAX_STEPS="${QUINT_VERIFY_MAX_STEPS:-8}"
export QUINT_VERIFY_TIMEOUT="${QUINT_VERIFY_TIMEOUT:-12}"
export QUINT_SUMMARY_OUT="${QUINT_SUMMARY_OUT:-}"

exec python3 - <<'PY'
import concurrent.futures
import hashlib
import json
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path

SUITE_DIR = Path(os.environ["QUINT_SUITE_DIR"]).resolve()
MAX_SAMPLES = int(os.environ["QUINT_MAX_SAMPLES"])
MAX_STEPS = int(os.environ["QUINT_MAX_STEPS"])
SEED = os.environ["QUINT_SEED"]
JOBS = max(1, int(os.environ["QUINT_JOBS"]))
THREADS_PER_JOB = max(1, int(os.environ["QUINT_THREADS_PER_JOB"]))
TRY_VERIFY = os.environ.get("QUINT_TRY_VERIFY", "0") == "1"
VERIFY_MAX_STEPS = int(os.environ["QUINT_VERIFY_MAX_STEPS"])
VERIFY_TIMEOUT = int(os.environ["QUINT_VERIFY_TIMEOUT"])
SUMMARY_OUT = os.environ.get("QUINT_SUMMARY_OUT", "").strip()

MAIN_FILES = [
    "scene_and_postfx.qnt",
    "renderer_lifecycle.qnt",
    "media_and_assets.qnt",
]

MODULE_INVARIANTS = {
    "scene_and_postfx": ["inv_swb6_001", "inv_swb6_007", "inv_swb6_055"],
    "renderer_lifecycle": ["inv_swb6_028", "inv_swb6_031", "inv_swb6_032"],
    "media_and_assets": ["inv_swb6_065", "inv_swb6_070", "inv_swb6_080"],
}

CHECKS = [
    {
        "req_id": "SWB6-001",
        "file": "scene_and_postfx.qnt",
        "module": "scene_and_postfx",
        "invariant": "inv_swb6_001",
        "witness": "witness_swb6_001",
        "mutant_file": "mutants/mut_swb6_001.qnt",
        "mutant_module": "mut_swb6_001",
    },
    {
        "req_id": "SWB6-007",
        "file": "scene_and_postfx.qnt",
        "module": "scene_and_postfx",
        "invariant": "inv_swb6_007",
        "witness": "witness_swb6_007",
        "mutant_file": "mutants/mut_swb6_007.qnt",
        "mutant_module": "mut_swb6_007",
    },
    {
        "req_id": "SWB6-028",
        "file": "renderer_lifecycle.qnt",
        "module": "renderer_lifecycle",
        "invariant": "inv_swb6_028",
        "witness": "witness_swb6_028",
        "mutant_file": "mutants/mut_swb6_028.qnt",
        "mutant_module": "mut_swb6_028",
    },
    {
        "req_id": "SWB6-031",
        "file": "renderer_lifecycle.qnt",
        "module": "renderer_lifecycle",
        "invariant": "inv_swb6_031",
        "witness": "witness_swb6_031",
        "mutant_file": "mutants/mut_swb6_031.qnt",
        "mutant_module": "mut_swb6_031",
    },
    {
        "req_id": "SWB6-032",
        "file": "renderer_lifecycle.qnt",
        "module": "renderer_lifecycle",
        "invariant": "inv_swb6_032",
        "witness": "witness_swb6_032",
        "mutant_file": "mutants/mut_swb6_032.qnt",
        "mutant_module": "mut_swb6_032",
    },
    {
        "req_id": "SWB6-055",
        "file": "scene_and_postfx.qnt",
        "module": "scene_and_postfx",
        "invariant": "inv_swb6_055",
        "witness": "witness_swb6_055",
        "mutant_file": "mutants/mut_swb6_055.qnt",
        "mutant_module": "mut_swb6_055",
    },
    {
        "req_id": "SWB6-065",
        "file": "media_and_assets.qnt",
        "module": "media_and_assets",
        "invariant": "inv_swb6_065",
        "witness": "witness_swb6_065",
        "mutant_file": "mutants/mut_swb6_065.qnt",
        "mutant_module": "mut_swb6_065",
    },
    {
        "req_id": "SWB6-070",
        "file": "media_and_assets.qnt",
        "module": "media_and_assets",
        "invariant": "inv_swb6_070",
        "witness": "witness_swb6_070",
        "mutant_file": "mutants/mut_swb6_070.qnt",
        "mutant_module": "mut_swb6_070",
    },
    {
        "req_id": "SWB6-080",
        "file": "media_and_assets.qnt",
        "module": "media_and_assets",
        "invariant": "inv_swb6_080",
        "witness": "witness_swb6_080",
        "mutant_file": "mutants/mut_swb6_080.qnt",
        "mutant_module": "mut_swb6_080",
    },
]


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def read_json_safe(path: Path):
    if not path.is_file():
        return None
    try:
        with path.open("r", encoding="utf-8") as fh:
            return json.load(fh)
    except Exception:
        return None


def get_quint_version() -> str:
    proc = subprocess.run(
        ["quint", "--version"],
        capture_output=True,
        text=True,
        check=False,
    )
    return proc.stdout.strip() or "unknown"


def probe_verify(tmp_dir: Path) -> dict:
    help_proc = subprocess.run(
        ["quint", "verify", "--help"],
        capture_output=True,
        text=True,
        check=False,
    )
    cli_ok = help_proc.returncode == 0
    if not cli_ok:
        return {
            "quint_verify_cli": False,
            "apalache_usable": False,
            "verify_tool": "apalache_unavailable",
            "mode": "bounded_simulation_seeded",
            "reason": "quint_verify_cli_unavailable",
            "modules": {},
        }
    if not TRY_VERIFY:
        return {
            "quint_verify_cli": True,
            "apalache_usable": False,
            "verify_tool": "apalache_unavailable",
            "mode": "bounded_simulation_seeded",
            "reason": "apalache_live_verify_skipped_unusable_within_budget",
            "modules": {},
        }
    # Optional live bounded quint verify when explicitly requested via QUINT_TRY_VERIFY=1
    mod_results = {}
    all_ok = True
    for rel in MAIN_FILES:
        mod = Path(rel).stem
        out_json = tmp_dir / f"verify_{mod}.json"
        cmd = [
            "quint",
            "verify",
            str(SUITE_DIR / rel),
            "--main",
            mod,
            "--invariants",
            *MODULE_INVARIANTS[mod],
            f"--max-steps={VERIFY_MAX_STEPS}",
            "--verbosity=0",
            "--out",
            str(out_json),
        ]
        try:
            proc = subprocess.run(
                cmd,
                cwd=str(tmp_dir),
                capture_output=True,
                text=True,
                timeout=VERIFY_TIMEOUT,
                check=False,
            )
            data = read_json_safe(out_json) or {}
            ok = proc.returncode == 0 and data.get("status") == "ok" and not data.get("errors")
            mod_results[mod] = {
                "returncode": proc.returncode,
                "status": data.get("status"),
                "errors": len(data.get("errors") or []),
                "max_steps": VERIFY_MAX_STEPS,
            }
            if not ok:
                all_ok = False
        except subprocess.TimeoutExpired:
            all_ok = False
            mod_results[mod] = {"status": "timeout", "max_steps": VERIFY_MAX_STEPS}
            break
    if all_ok and len(mod_results) == len(MAIN_FILES):
        return {
            "quint_verify_cli": True,
            "apalache_usable": True,
            "verify_tool": "apalache",
            "mode": "verify",
            "reason": f"bounded_verify_passed_max_steps_{VERIFY_MAX_STEPS}",
            "modules": mod_results,
        }
    return {
        "quint_verify_cli": True,
        "apalache_usable": False,
        "verify_tool": "apalache_unavailable",
        "mode": "bounded_simulation_seeded",
        "reason": "apalache_verify_failed_or_timed_out",
        "modules": mod_results,
    }


def run_typecheck(rel: str, tmp_dir: Path) -> tuple[str, bool, list]:
    safe_name = rel.replace("/", "_").replace(".", "_")
    out_json = tmp_dir / f"tc_{safe_name}.json"
    proc = subprocess.run(
        ["quint", "typecheck", str(SUITE_DIR / rel), "--out", str(out_json)],
        capture_output=True,
        text=True,
        check=False,
    )
    data = read_json_safe(out_json) or {}
    errors = data.get("errors") if isinstance(data.get("errors"), list) else [{"explanation": proc.stderr.strip() or "missing_typecheck_json"}]
    ok = proc.returncode == 0 and data.get("stage") == "typechecking" and len(errors) == 0
    return rel, ok, errors


def run_quint_sim(
    tag: str,
    rel_file: str,
    module_name: str,
    invariant_expr: str,
    tmp_dir: Path,
    need_itf: bool,
) -> dict:
    out_json = tmp_dir / f"{tag}.json"
    out_itf = tmp_dir / f"{tag}.itf.json"
    cmd = [
        "quint",
        "run",
        str(SUITE_DIR / rel_file),
        "--main",
        module_name,
        "--invariant",
        invariant_expr,
        f"--seed={SEED}",
        f"--max-samples={MAX_SAMPLES}",
        f"--max-steps={MAX_STEPS}",
        f"--n-threads={THREADS_PER_JOB}",
        "--verbosity=0",
        "--out",
        str(out_json),
    ]
    if need_itf:
        cmd.extend(["--out-itf", str(out_itf)])

    proc = subprocess.run(
        cmd,
        capture_output=True,
        text=True,
        check=False,
    )
    data = read_json_safe(out_json) or {}
    errors = data.get("errors") if isinstance(data.get("errors"), list) else [{"explanation": proc.stderr.strip() or "missing_run_json"}]
    status = data.get("status")
    stage = data.get("stage")
    trace_states = 0
    itf_valid = False
    if need_itf:
        itf = read_json_safe(out_itf)
        if isinstance(itf, dict) and isinstance(itf.get("states"), list):
            itf_valid = True
            trace_states = len(itf["states"])
    elif isinstance(data.get("trace"), list):
        trace_states = len(data["trace"])

    return {
        "tag": tag,
        "returncode": proc.returncode,
        "stage": stage,
        "status": status,
        "errors": errors,
        "itf_valid": itf_valid,
        "trace_states": trace_states,
        "reported_seed": data.get("seed"),
    }


def main() -> int:
    t0 = time.monotonic()
    quint_version = get_quint_version()

    all_qnt_files = sorted(MAIN_FILES + [c["mutant_file"] for c in CHECKS])
    file_sha256 = {rel: sha256_file(SUITE_DIR / rel) for rel in all_qnt_files}

    with tempfile.TemporaryDirectory(prefix="quint_suite_") as tmp_name:
        tmp_dir = Path(tmp_name)

        verify_probe = probe_verify(tmp_dir)
        print(
            f"[probe] quint={quint_version} verify_cli={verify_probe['quint_verify_cli']} "
            f"verify_tool={verify_probe['verify_tool']} mode={verify_probe['mode']}"
        )

        # 1. Structured JSON typecheck for all 12 files
        print(f"[typecheck] checking {len(all_qnt_files)} modules (structured JSON)...")
        tc_results = {}
        with concurrent.futures.ThreadPoolExecutor(max_workers=JOBS) as pool:
            futs = [pool.submit(run_typecheck, rel, tmp_dir) for rel in all_qnt_files]
            for fut in futs:
                rel, ok, errs = fut.result()
                tc_results[rel] = (ok, errs)

        tc_pass = 0
        failures = 0
        for rel in all_qnt_files:
            ok, errs = tc_results[rel]
            if ok:
                tc_pass += 1
                print(f"  PASS typecheck {rel}")
            else:
                failures += 1
                print(f"  FAIL typecheck {rel}: {errs}")

        # 2. Build all simulation jobs:
        #    - 9 safety invariants on main modules
        #    - 9 positive witnesses on main modules (with ITF trace check)
        #    - 9 mutant target kills (with ITF counterexample trace check)
        #    - 18 mutant sibling isolation checks (2 sibling invariants per mutant)
        job_specs = []
        for c in CHECKS:
            req = c["req_id"]
            job_specs.append(("inv", req, c["invariant"], c["file"], c["module"], c["invariant"], False))
            job_specs.append(("wit", req, c["witness"], c["file"], c["module"], f"not({c['witness']})", True))
            job_specs.append(("mut_target", req, c["invariant"], c["mutant_file"], c["mutant_module"], c["invariant"], True))
            for sib in MODULE_INVARIANTS[c["module"]]:
                if sib != c["invariant"]:
                    job_specs.append(("mut_sib", req, sib, c["mutant_file"], c["mutant_module"], sib, False))

        print(
            f"[simulate] running {len(job_specs)} seeded structured checks "
            f"(seed={SEED} max_samples={MAX_SAMPLES} max_steps={MAX_STEPS} jobs={JOBS})..."
        )
        sim_results = {}
        with concurrent.futures.ThreadPoolExecutor(max_workers=JOBS) as pool:
            fut_map = {}
            for kind, req, prop, rel_file, mod_name, expr, need_itf in job_specs:
                tag = f"{kind}_{req}_{prop}"
                fut = pool.submit(run_quint_sim, tag, rel_file, mod_name, expr, tmp_dir, need_itf)
                fut_map[fut] = (kind, req, prop)
            for fut in concurrent.futures.as_completed(fut_map):
                key = fut_map[fut]
                sim_results[key] = fut.result()

        # 3. Evaluate structured JSON + ITF trace receipts (zero text-marker grepping)
        inv_pass = 0
        wit_pass = 0
        mut_killed = 0
        iso_cells_pass = 0
        iso_cells_total = 0
        iso_mutants_clean = 0
        req_receipts = []

        for c in CHECKS:
            req = c["req_id"]
            mod = c["module"]
            inv = c["invariant"]
            wit = c["witness"]

            r_inv = sim_results[("inv", req, inv)]
            inv_ok = (
                r_inv["returncode"] == 0
                and r_inv["stage"] == "running"
                and r_inv["status"] == "ok"
                and len(r_inv["errors"]) == 0
            )
            if inv_ok:
                inv_pass += 1
                inv_status = "PASS"
            else:
                failures += 1
                inv_status = "FAIL"

            r_wit = sim_results[("wit", req, wit)]
            wit_ok = (
                r_wit["returncode"] != 0
                and r_wit["stage"] == "running"
                and r_wit["status"] == "violation"
                and len(r_wit["errors"]) == 0
                and r_wit["itf_valid"]
                and r_wit["trace_states"] >= 1
            )
            if wit_ok:
                wit_pass += 1
                wit_status = "REACHED"
            else:
                failures += 1
                wit_status = "UNREACHED" if r_wit["status"] == "ok" else "ERROR"

            r_tgt = sim_results[("mut_target", req, inv)]
            tgt_ok = (
                r_tgt["returncode"] != 0
                and r_tgt["stage"] == "running"
                and r_tgt["status"] == "violation"
                and len(r_tgt["errors"]) == 0
                and r_tgt["itf_valid"]
                and r_tgt["trace_states"] >= 1
            )
            iso_cells_total += 1
            if tgt_ok:
                mut_killed += 1
                iso_cells_pass += 1
                tgt_status = "KILLED"
            else:
                failures += 1
                tgt_status = "SURVIVED" if r_tgt["status"] == "ok" else "ERROR"

            siblings_map = {}
            all_sibs_ok = True
            for sib in MODULE_INVARIANTS[mod]:
                if sib == inv:
                    continue
                iso_cells_total += 1
                r_sib = sim_results[("mut_sib", req, sib)]
                sib_ok = (
                    r_sib["returncode"] == 0
                    and r_sib["stage"] == "running"
                    and r_sib["status"] == "ok"
                    and len(r_sib["errors"]) == 0
                )
                if sib_ok:
                    iso_cells_pass += 1
                    siblings_map[sib] = "HOLD"
                else:
                    failures += 1
                    all_sibs_ok = False
                    siblings_map[sib] = "VIOLATED" if r_sib["status"] == "violation" else "ERROR"

            mutant_isolated = tgt_ok and all_sibs_ok
            if mutant_isolated:
                iso_mutants_clean += 1

            sib_desc = ",".join(f"{k}={v}" for k, v in siblings_map.items())
            print(
                f"  {req} | inv={inv_status} | witness={wit_status}({r_wit['trace_states']}st) "
                f"| mutant_target={tgt_status}({r_tgt['trace_states']}st) | siblings=[{sib_desc}]"
            )

            req_receipts.append(
                {
                    "req_id": req,
                    "module": mod,
                    "invariant": inv,
                    "invariant_status": inv_status,
                    "witness": wit,
                    "witness_status": wit_status,
                    "witness_trace_states": r_wit["trace_states"],
                    "mutant": c["mutant_module"],
                    "mutant_target_status": tgt_status,
                    "mutant_target_trace_states": r_tgt["trace_states"],
                    "sibling_invariants": siblings_map,
                    "isolated": mutant_isolated,
                }
            )

        elapsed = round(time.monotonic() - t0, 3)
        req_total = len(CHECKS)
        tc_total = len(all_qnt_files)
        overall = (
            "PASS"
            if (
                failures == 0
                and tc_pass == tc_total
                and inv_pass == req_total
                and wit_pass == req_total
                and mut_killed == req_total
                and iso_cells_pass == iso_cells_total
                and iso_mutants_clean == req_total
            )
            else "FAIL"
        )

        summary = {
            "suite": "jenevelle-v6-quint",
            "quint_version": quint_version,
            "mode": verify_probe["mode"],
            "verify_tool": verify_probe["verify_tool"],
            "evidence_tier": "L1_bounded_model",
            "seed": SEED,
            "max_samples": MAX_SAMPLES,
            "max_steps": MAX_STEPS,
            "elapsed_seconds": elapsed,
            "typechecked": tc_pass,
            "typecheck_total": tc_total,
            "invariants_passed": inv_pass,
            "invariants_total": req_total,
            "witnesses_reached": wit_pass,
            "witnesses_total": req_total,
            "mutants_killed": mut_killed,
            "mutants_total": req_total,
            "isolation_matrix_passed": iso_cells_pass,
            "isolation_matrix_total": iso_cells_total,
            "isolation_mutants_clean": iso_mutants_clean,
            "verify_probe": {
                "quint_verify_cli": verify_probe["quint_verify_cli"],
                "apalache_usable": verify_probe["apalache_usable"],
                "reason": verify_probe["reason"],
            },
            "file_sha256": file_sha256,
            "requirements": req_receipts,
            "status": overall,
        }

        summary_line = json.dumps(summary, separators=(",", ":"))
        if SUMMARY_OUT:
            Path(SUMMARY_OUT).write_text(summary_line + "\n", encoding="utf-8")
        print(summary_line)
        return 0 if overall == "PASS" else 1


if __name__ == "__main__":
    sys.exit(main())
PY
