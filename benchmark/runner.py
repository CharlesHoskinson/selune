#!/usr/bin/env python3
"""Paired A-G Benchmark Suite Runner (Iteration 2 — Blinded, Reproducible, Provenance-Tagged).

Improvements (P1-15, P1-16, P1-17 / R07, R08, R09, R14):
- Portable default scratch directory (`tempfile.gettempdir()`) using private `mkdtemp` child.
- Records full raw paired trial observations, repository content digest, resolved tool versions,
  stable SHA-256-derived seeds, and explicit per-metric provenance (`MEASURED_LIVE`,
  `SENSITIVITY_MODEL`, `NOT_MEASURED_OFFLINE`).
- Separates pure `MEASURED_LIVE` retrieval contrasts from `SENSITIVITY_MODEL` cost contrasts.
- Uses task-clustered paired bootstrap 95% CIs and includes an explicit `G vs A` contrast.
- Reports Arm F (live Neo4j Bolt query) honestly as `NOT_MEASURED_OFFLINE` when no local Neo4j
  service is reachable, while reporting live-measured OGS/Cypher export latency & bytes.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import random
import shutil
import sys
import tempfile
from dataclasses import asdict
from pathlib import Path
from typing import Any, Dict, List

sys.path.insert(0, str(Path(__file__).resolve().parent))

from arms import RepoTelemetryBaseline, RetrievalResult, measure_baseline, run_single_observation
from stats import (
    METRIC_PROVENANCE,
    SENSITIVITY_PROFILES,
    TaskObservation,
    compare_measured_retrieval,
    decision_to_dict,
    evaluate_sec20_decision_rule,
    stable_seed,
    summarize_arm,
)
from tasks import ABLATIONS, BENCHMARK_TASKS, LIVE_MEASURED_ARMS, WORKLOADS


def simulate_fleet_sensitivity_model(
    base: RepoTelemetryBaseline,
    agent_counts: List[int] = [10, 100, 1000],
    seed: int = 20261128,
) -> Dict[str, Any]:
    """Analytical discrete-event SENSITIVITY_MODEL parametrized by measured ledgerflow timings.

    NOTE (Provenance = SENSITIVITY_MODEL): Models arrival/service queuing under assumed seam
    overlap and 92% replay recovery; does NOT measure live OS multi-process host load.
    """
    full_val_s = max(0.05, (base.full_check_ms + base.full_test_ms) / 1000.0)
    n_pkgs = max(1, len(base.per_package_test_ms))
    avg_pkg_val_s = max(0.015, sum(base.per_package_test_ms.values()) / n_pkgs / 1000.0)
    out: Dict[str, Any] = {
        "provenance": "SENSITIVITY_MODEL",
        "assumptions": {
            "package_seams": n_pkgs,
            "measured_full_val_s": round(full_val_s, 4),
            "measured_avg_pkg_val_s": round(avg_pkg_val_s, 4),
            "assumed_replay_success_rate": 0.92,
        },
        "serial_git_baseline": [],
        "arm_g_merge_queue": [],
    }

    for n_agents in agent_counts:
        rng = random.Random(stable_seed("fleet_serial", seed, n_agents))
        n_cands = max(100, min(1000, n_agents * 2))
        overlap_prob = min(0.72, 1.0 - math.exp(-n_agents / 90.0))

        serial_commits = 0
        serial_aborts = 0
        serial_wasted_s = 0.0
        serial_total_s = 0.0
        serial_latencies: List[float] = []
        queue_clock = 0.0
        for i in range(n_cands):
            arrival = (i / max(1, n_agents)) * 12.0
            start = max(arrival, queue_clock)
            head_moved = (start - arrival) > 0.5 and (rng.random() < max(0.25, overlap_prob))
            dur = full_val_s
            serial_total_s += dur
            if head_moved:
                serial_aborts += 1
                serial_wasted_s += dur
                serial_total_s += dur
                if rng.random() < 0.65:
                    serial_commits += 1
                else:
                    serial_aborts += 1
                    serial_wasted_s += dur
                queue_clock = start + 2.0 * dur
            else:
                serial_commits += 1
                queue_clock = start + dur
            serial_latencies.append((queue_clock - arrival) * 1000.0)
        serial_latencies.sort()
        horizon_hr = max(queue_clock / 3600.0, 1e-6)
        out["serial_git_baseline"].append(
            {
                "agents": n_agents,
                "candidates_submitted": n_cands,
                "commits_landed": serial_commits,
                "commits_per_hour": round(serial_commits / horizon_hr, 1),
                "abort_rate": round(serial_aborts / max(1, serial_commits + serial_aborts), 4),
                "wasted_compute_ratio": round(serial_wasted_s / max(1e-6, serial_total_s), 4),
                "queue_latency_p50_ms": round(serial_latencies[len(serial_latencies) // 2], 1),
                "queue_latency_p95_ms": round(serial_latencies[int(len(serial_latencies) * 0.95)], 1),
                "cache_hit_rate": 0.0,
            }
        )

        rng_g = random.Random(stable_seed("fleet_arm_g", seed, n_agents))
        batch_size = min(16, max(2, int(math.sqrt(n_agents))))
        g_commits = 0
        g_aborts = 0
        g_replays = 0
        g_wasted_s = 0.0
        g_total_s = 0.0
        g_cache_hits = 0
        g_cache_lookups = 0
        g_latencies: List[float] = []
        g_clock = 0.0

        for b_start in range(0, n_cands, batch_size):
            batch = list(range(b_start, min(n_cands, b_start + batch_size)))
            b_arrival = (batch[0] / max(1, n_agents)) * 12.0
            start = max(b_arrival, g_clock)
            batch_val_s = 0.0
            for _ in batch:
                touched = 1 if rng_g.random() < 0.65 else 2
                untouched = max(0, n_pkgs - touched)
                g_cache_lookups += n_pkgs
                g_cache_hits += untouched
                cand_s = touched * avg_pkg_val_s + untouched * 0.0004
                g_total_s += cand_s
                batch_val_s = max(batch_val_s, cand_s)
                if rng_g.random() < (overlap_prob / n_pkgs):
                    if rng_g.random() < 0.92:
                        g_replays += 1
                        replay_s = 0.004 + touched * avg_pkg_val_s * 0.5
                        g_total_s += replay_s
                        batch_val_s += replay_s * 0.35
                        g_commits += 1
                    else:
                        g_aborts += 1
                        g_wasted_s += cand_s
                else:
                    g_commits += 1
            g_total_s += full_val_s
            batch_dur = batch_val_s + full_val_s
            g_clock = start + batch_dur
            for idx in batch:
                c_arr = (idx / max(1, n_agents)) * 12.0
                g_latencies.append(max(batch_dur, g_clock - c_arr) * 1000.0)
        g_latencies.sort()
        g_horizon_hr = max(g_clock / 3600.0, 1e-6)
        out["arm_g_merge_queue"].append(
            {
                "agents": n_agents,
                "batch_size": batch_size,
                "candidates_submitted": n_cands,
                "commits_landed": g_commits,
                "semantic_replays": g_replays,
                "commits_per_hour": round(g_commits / g_horizon_hr, 1),
                "abort_rate": round(g_aborts / max(1, g_commits + g_aborts), 4),
                "wasted_compute_ratio": round(g_wasted_s / max(1e-6, g_total_s), 4),
                "queue_latency_p50_ms": round(g_latencies[len(g_latencies) // 2], 1),
                "queue_latency_p95_ms": round(g_latencies[int(len(g_latencies) * 0.95)], 1),
                "cache_hit_rate": round(g_cache_hits / max(1, g_cache_lookups), 4),
            }
        )
    return out


def run_benchmark(
    app_dir: Path,
    workspace_dir: Path,
    scratch_parent: Path,
    out_path: Path,
    n_seeds: int = 5,
    n_boot: int = 2000,
    master_seed: int = 20261128,
    keep_scratch: bool = False,
) -> Dict[str, Any]:
    scratch_parent.mkdir(parents=True, exist_ok=True)
    run_dir = Path(tempfile.mkdtemp(prefix="selune-bench-", dir=str(scratch_parent)))
    run_id = run_dir.name

    try:
        base = measure_baseline(app_dir, workspace_dir, run_dir, run_id=run_id)
        seeds = [master_seed + i * 97 for i in range(n_seeds)]

        # P1-17: Measure wall and CPU time independently for EVERY seed (zero cross-seed memoization!).
        arm_obs: Dict[str, List[TaskObservation]] = {arm: [] for arm in LIVE_MEASURED_ARMS}
        for workload in WORKLOADS:
            for task in BENCHMARK_TASKS:
                for seed in seeds:
                    for arm in LIVE_MEASURED_ARMS:
                        obs = run_single_observation(
                            arm, workload, task, seed, base, retrieval_cache=None
                        )
                        arm_obs[arm].append(obs)

        arm_summaries: Dict[str, Any] = {
            arm: summarize_arm(arm, arm_obs[arm], n_boot=n_boot, seed=master_seed)
            for arm in LIVE_MEASURED_ARMS
        }

        # P1-16: Reserve live Arm F results strictly for actual live Neo4j requests; otherwise NOT_MEASURED_OFFLINE.
        arm_f_obs: List[TaskObservation] = []
        if base.neo4j_bolt_available:
            try:
                for workload in WORKLOADS:
                    for task in BENCHMARK_TASKS:
                        for seed in seeds:
                            arm_f_obs.append(
                                run_single_observation("F", workload, task, seed, base, retrieval_cache=None)
                            )
            except Exception as exc:
                arm_f_obs = []
                base.neo4j_bolt_available = False
                base.neo4j_status = "QUERY_FAILED"
                base.neo4j_reason = f"Live Neo4j request failed during trial execution: {exc}"

        if arm_f_obs:
            arm_summaries["F"] = summarize_arm("F", arm_f_obs, n_boot=n_boot, seed=master_seed)
            arm_summaries["F"]["live_queries_executed"] = len(arm_f_obs)
            arm_summaries["F"]["measured_live_cypher_export"] = {
                "provenance": "MEASURED_LIVE",
                "ogs_cypher_export_ms": round(base.ogs_cypher_export_ms, 2),
                "ogs_cypher_bytes": base.ogs_cypher_bytes,
            }
        else:
            arm_summaries["F"] = {
                "arm": "F",
                "status": "NOT_MEASURED_OFFLINE",
                "probe_status": base.neo4j_status,
                "provenance": "NOT_MEASURED_OFFLINE",
                "live_queries_executed": 0,
                "reason": base.neo4j_reason,
                "measured_live_cypher_export": {
                    "provenance": "MEASURED_LIVE",
                    "ogs_cypher_export_ms": round(base.ogs_cypher_export_ms, 2),
                    "ogs_cypher_bytes": base.ogs_cypher_bytes,
                },
            }

        workload_breakdowns: Dict[str, Dict[str, Any]] = {}
        for wl in WORKLOADS:
            workload_breakdowns[wl] = {
                arm: summarize_arm(
                    arm,
                    [o for o in arm_obs[arm] if o.workload == wl],
                    n_boot=min(1000, n_boot),
                    seed=master_seed,
                )
                for arm in LIVE_MEASURED_ARMS
            }

        # 1. Pure MEASURED_LIVE retrieval contrasts (zero modeled assumptions!)
        contrasts = [
            ("moon_ide_vs_ripgrep", "B", "A"),
            ("sqlite_fact_store_vs_moon_ide", "C", "B"),
            ("context_packs_vs_raw_fact_store", "D", "C"),
            ("graphify_knowledge_vs_context_packs", "E", "D"),
            ("full_stack_vs_context_packs", "G", "D"),
            ("full_stack_vs_ripgrep", "G", "A"),
        ]
        measured_contrasts = [
            asdict(
                compare_measured_retrieval(
                    name, arm_w, arm_wo, arm_obs[arm_w], arm_obs[arm_wo], n_boot=n_boot, seed=master_seed
                )
            )
            for name, arm_w, arm_wo in contrasts
        ]

        # 2. SENSITIVITY_MODEL cost-per-accepted contrasts (explicitly tagged + task-clustered 95% CIs + G vs A!)
        sensitivity_decisions = [
            decision_to_dict(
                evaluate_sec20_decision_rule(
                    layer_name=name,
                    arm_with_label=arm_w,
                    arm_without_label=arm_wo,
                    obs_with=arm_obs[arm_w],
                    obs_without=arm_obs[arm_wo],
                    n_boot=n_boot,
                    seed=master_seed,
                )
            )
            for name, arm_w, arm_wo in contrasts
        ]
        if arm_f_obs:
            sensitivity_decisions.append(
                decision_to_dict(
                    evaluate_sec20_decision_rule(
                        layer_name="neo4j_ogs_live_query_vs_sqlite",
                        arm_with_label="F",
                        arm_without_label="C",
                        obs_with=arm_f_obs,
                        obs_without=arm_obs["C"],
                        n_boot=n_boot,
                        seed=master_seed,
                    )
                )
            )
        else:
            sensitivity_decisions.append(
                {
                    "layer_name": "neo4j_ogs_live_query_vs_sqlite",
                    "arm_with": "F",
                    "arm_without": "C",
                    "provenance": "NOT_MEASURED_OFFLINE",
                    "decision": "NOT_MEASURED_OFFLINE",
                    "live_queries_executed": 0,
                    "rationale": (
                        f"{base.neo4j_reason} Only Cypher projection export overhead was measured live "
                        f"({base.ogs_cypher_export_ms:.2f} ms, {base.ogs_cypher_bytes} bytes)."
                    ),
                }
            )

        # 3. Single-factor ablations (strictly one mechanism removed per ablation, independent per-seed timing!)
        ablation_results: List[Dict[str, Any]] = []
        for abl_name, ref_arm, desc in ABLATIONS:
            abl_obs: List[TaskObservation] = []
            for workload in WORKLOADS:
                for task in BENCHMARK_TASKS:
                    for seed in seeds:
                        abl_obs.append(
                            run_single_observation(
                                ref_arm, workload, task, seed, base, ablation=abl_name, retrieval_cache=None
                            )
                        )
            abl_summary = summarize_arm(f"{ref_arm}:{abl_name}", abl_obs, n_boot=n_boot, seed=master_seed)
            abl_dec = evaluate_sec20_decision_rule(
                layer_name=f"ablation:{abl_name}",
                arm_with_label=ref_arm,
                arm_without_label=f"{ref_arm}-{abl_name}",
                obs_with=arm_obs[ref_arm],
                obs_without=abl_obs,
                n_boot=n_boot,
                seed=master_seed,
            )
            ablation_results.append(
                {
                    "ablation": abl_name,
                    "reference_arm": ref_arm,
                    "description": desc,
                    "ablated_summary": abl_summary,
                    "sensitivity_decision": decision_to_dict(abl_dec),
                }
            )

        fleet_model = simulate_fleet_sensitivity_model(base, [10, 100, 1000], seed=master_seed)

        # Save ALL raw paired observations for full external reproducibility!
        raw_trials = [asdict(o) for arm in LIVE_MEASURED_ARMS for o in arm_obs[arm]]
        if arm_f_obs:
            raw_trials.extend(asdict(o) for o in arm_f_obs)

        report_obj: Dict[str, Any] = {
            "schema": "moonbit-benchmark-results/3",
            "repo_content_digest": base.repo_digest,
            "toolchain_digest": base.toolchain_digest,
            "resolved_tool_versions": base.tool_versions,
            "master_seed": master_seed,
            "seed_derivation": "sha256_64bit_process_independent",
            "independent_seed_retrieval_timing": True,
            "n_seeds_per_task_workload": n_seeds,
            "n_tasks": len(BENCHMARK_TASKS),
            "n_workloads": len(WORKLOADS),
            "total_paired_observations_per_arm": len(BENCHMARK_TASKS) * len(WORKLOADS) * n_seeds,
            "bootstrap_resamples": n_boot,
            "bootstrap_clustering": "task_id",
            "metric_provenance": METRIC_PROVENANCE,
            "cost_weights_balanced": asdict(SENSITIVITY_PROFILES["balanced"]),
            "baseline_telemetry_measured_live": {
                "provenance": "MEASURED_LIVE",
                "full_check_ms": round(base.full_check_ms, 2),
                "full_test_ms": round(base.full_test_ms, 2),
                "per_package_test_ms": {k: round(v, 2) for k, v in base.per_package_test_ms.items()},
                "fact_index_build_ms": round(base.fact_index_build_ms, 2),
                "fact_incremental_update_ms": round(base.fact_incremental_update_ms, 2),
                "fact_db_bytes": base.fact_db_bytes,
                "ogs_cypher_export_ms": round(base.ogs_cypher_export_ms, 2),
                "ogs_cypher_bytes": base.ogs_cypher_bytes,
                "neo4j_live_available": base.neo4j_bolt_available,
                "neo4j_probe_status": base.neo4j_status,
                "knowledge_graphify_build_ms": round(base.knowledge_build_ms, 2),
                "knowledge_graphify_bytes": base.knowledge_bytes,
                "shared_prefix_bytes": base.shared_prefix_bytes,
                "shared_prefix_estimated_tokens": base.shared_prefix_estimated_tokens,
                "shared_prefix_estimated_tokens_provenance": "ESTIMATED_FROM_BYTES",
                "code_facts_count": base.code_facts_count,
                "compiler_edges_count": base.compiler_edges_count,
                "parser_edges_count": base.parser_edges_count,
                "doc_nodes_count": base.doc_nodes_count,
                "graphify_describes_edges": base.graphify_describes_edges,
            },
            "arm_summaries": arm_summaries,
            "workload_breakdowns": workload_breakdowns,
            "measured_retrieval_contrasts": measured_contrasts,
            "sensitivity_model_decisions": sensitivity_decisions,
            "ablations": ablation_results,
            "fleet_sensitivity_model": fleet_model,
            "raw_paired_trials": raw_trials,
        }

        out_path.parent.mkdir(parents=True, exist_ok=True)
        serialized = json.dumps(report_obj, indent=2)
        out_path.write_text(serialized, encoding="utf-8")
        digest = hashlib.sha256(serialized.encode("utf-8")).hexdigest()
        print(f"Benchmark complete -> {out_path} (sha256:{digest[:16]}, raw_trials={len(raw_trials)})")
        for arm in LIVE_MEASURED_ARMS:
            ml = arm_summaries[arm]["measured_live"]
            eb = arm_summaries[arm]["estimated_from_bytes"]
            sm = arm_summaries[arm]["sensitivity_model"]
            print(
                f"  Arm {arm}: [LIVE] bytes={ml['mean_retrieval_payload_bytes']} ret_ms={ml['mean_retrieval_wall_ms']} "
                f"P={ml['retrieval_precision']} R={ml['retrieval_recall']} | "
                f"[EST] tok={eb['mean_retrieval_estimated_tokens']} | "
                f"[MODEL] cost/acc={sm['cost_per_accepted_cents']}c CI95_cl={sm['cost_per_accepted_ci95_clustered']}"
            )
        print(
            f"  Arm F: {arm_summaries['F'].get('status', 'MEASURED_LIVE')} "
            f"(live_queries={arm_summaries['F'].get('live_queries_executed', 0)}, "
            f"live Cypher export={base.ogs_cypher_export_ms:.2f}ms, {base.ogs_cypher_bytes}B)"
        )
        print("\nSensitivity Model Contrasts (task-clustered 95% CI):")
        for d in sensitivity_decisions:
            if d["provenance"] == "NOT_MEASURED_OFFLINE":
                print(f"  {d['layer_name']}: NOT_MEASURED_OFFLINE")
            else:
                print(
                    f"  {d['layer_name']} ({d['arm_with']} vs {d['arm_without']}): {d['decision']} "
                    f"| delta={d['delta_cents']}c ({d['pct_change']}%) CI95_cl=[{d['ci_low_cents']}, {d['ci_high_cents']}]"
                )
        return report_obj
    finally:
        if not keep_scratch and run_dir.exists():
            shutil.rmtree(run_dir)


def main() -> int:
    parser = argparse.ArgumentParser(description="Selûne Sec 20 Blinded Paired A-G Benchmark")
    parser.add_argument("--app", type=Path, default=Path("beta-app/ledgerflow"))
    parser.add_argument("--workspace", type=Path, default=Path("."))
    parser.add_argument(
        "--scratch",
        type=Path,
        default=Path(tempfile.gettempdir()) / "selune-bench-scratch",
        help="Parent dir under which a private temporary child is created (parent is NEVER deleted)",
    )
    parser.add_argument("--out", type=Path, default=Path("reports/benchmark-results.json"))
    parser.add_argument("--seeds", type=int, default=5)
    parser.add_argument("--boot", type=int, default=2000)
    parser.add_argument("--keep-scratch", action="store_true")
    args = parser.parse_args()
    run_benchmark(
        app_dir=args.app.resolve(),
        workspace_dir=args.workspace.resolve(),
        scratch_parent=args.scratch.resolve(),
        out_path=args.out.resolve(),
        n_seeds=args.seeds,
        n_boot=args.boot,
        keep_scratch=args.keep_scratch,
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
