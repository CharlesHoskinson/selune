#!/usr/bin/env python3
"""Unit tests for the Round-2 hardened Sec 20 paired benchmark statistical engine,
blinded query-derived arms, per-seed independent timing, and provenance separation (P1-15..P1-17)."""

from __future__ import annotations

import inspect
import math
import os
import sqlite3
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))

import arms as arms_mod
from stats import (
    BYTES_PER_TOKEN_HEURISTIC,
    METRIC_PROVENANCE,
    SENSITIVITY_PROFILES,
    CostWeights,
    TaskObservation,
    bootstrap_mean_ci,
    clustered_paired_metric_bootstrap,
    compare_measured_retrieval,
    cost_per_accepted_task,
    evaluate_sec20_decision_rule,
    stable_seed,
    summarize_arm,
)
from tasks import ABLATIONS, ALL_ARMS, BENCHMARK_TASKS, LIVE_MEASURED_ARMS, WORKLOADS, TaskQuery


def _make_obs(
    arm: str,
    task_id: str,
    seed: int,
    uncached_tokens: int,
    cached_tokens: int = 0,
    retrieval_wall_ms: float = 20.0,
    validation_wall_ms: float = 30.0,
    retrieval_cpu_ms: float = 10.0,
    validation_cpu_ms: float = 15.0,
    accepted: bool = True,
    hidden_passed: bool = True,
    review_min: float = 0.2,
    workload: str = "warm_repeated",
    precision: float = 0.95,
    recall: float = 0.95,
) -> TaskObservation:
    total_est = uncached_tokens + cached_tokens
    prefix_bytes = int(round(cached_tokens * BYTES_PER_TOKEN_HEURISTIC))
    total_bytes = int(round(total_est * BYTES_PER_TOKEN_HEURISTIC))
    return TaskObservation(
        arm=arm,
        workload=workload,
        task_id=task_id,
        task_kind="signature_migration",
        seed=seed,
        repo_digest="sha256:testfixture",
        retrieval_payload_bytes=total_bytes,
        retrieval_shared_prefix_bytes=prefix_bytes,
        retrieval_wall_ms=retrieval_wall_ms,
        retrieval_cpu_ms=retrieval_cpu_ms,
        index_amortized_ms=5.0,
        storage_bytes=4096,
        retrieval_precision=precision,
        retrieval_recall=recall,
        missed_dependencies=0,
        retrieved_items_count=6,
        retrieval_estimated_tokens=total_est,
        shared_prefix_estimated_tokens=cached_tokens,
        modeled_assumed_uncached_input_tokens=uncached_tokens,
        modeled_assumed_cached_prefix_tokens=cached_tokens,
        output_and_retry_tokens=500,
        pack_gen_tokens=0,
        validation_wall_ms=validation_wall_ms,
        validation_cpu_ms=validation_cpu_ms,
        human_review_minutes=review_min,
        retries=0 if accepted else 1,
        accepted=accepted,
        hidden_tests_passed=hidden_passed,
        regressions=0,
        cache_hits=3,
        cache_lookups=4,
        replayed_cleanly=True,
        raw_merge_conflict=False,
    )


class TestBenchmarkStats(unittest.TestCase):
    def test_bootstrap_determinism_and_stable_seed(self) -> None:
        self.assertEqual(stable_seed("k", 1, "arm_a"), stable_seed("k", 1, "arm_a"))
        self.assertNotEqual(stable_seed("k", 1, "arm_a"), stable_seed("k", 1, "arm_b"))
        vals = [10.0, 12.0, 11.5, 13.0, 9.5, 10.8, 12.2]
        ci1 = bootstrap_mean_ci(vals, n_boot=1000, seed=12345)
        ci2 = bootstrap_mean_ci(vals, n_boot=1000, seed=12345)
        self.assertEqual(ci1, ci2)
        assert ci1.mean is not None and ci1.ci_low is not None and ci1.ci_high is not None
        self.assertLess(ci1.ci_low, ci1.mean)
        self.assertGreater(ci1.ci_high, ci1.mean)

    def test_strict_pair_validation_rejects_mismatches_and_duplicates(self) -> None:
        w = [_make_obs("D", "T1", 1, 1000), _make_obs("D", "T2", 1, 1000)]
        wo_missing = [_make_obs("C", "T1", 1, 2000)]
        with self.assertRaises(ValueError):
            clustered_paired_metric_bootstrap(
                w, wo_missing, lambda xs: sum(o.retrieval_tokens for o in xs) / len(xs), n_boot=100
            )

        w_dup = [_make_obs("D", "T1", 1, 1000), _make_obs("D", "T1", 1, 1200)]
        wo_ok = [_make_obs("C", "T1", 1, 2000)]
        with self.assertRaises(ValueError):
            clustered_paired_metric_bootstrap(
                w_dup, wo_ok, lambda xs: sum(o.retrieval_tokens for o in xs) / len(xs), n_boot=100
            )

    def test_undefined_infinite_resamples_never_masked_with_fake_constant(self) -> None:
        obs_without = [_make_obs("C", f"T{i}", 1, 5000, accepted=True, hidden_passed=True) for i in range(4)]
        obs_with = [
            _make_obs("X", f"T{i}", 1, 3000, accepted=(i == 0), hidden_passed=(i == 0))
            for i in range(4)
        ]
        dec = evaluate_sec20_decision_rule("fragile", "X", "C", obs_with, obs_without, n_boot=500, seed=99)
        self.assertEqual(dec.decision, "INCONCLUSIVE_UNDEFINED")
        self.assertIsNone(dec.ci_low_cents)
        self.assertIsNone(dec.ci_high_cents)
        self.assertGreater(dec.undefined_resamples, 0)
        self.assertEqual(dec.sensitivity["balanced"], "INCONCLUSIVE_UNDEFINED")

    def test_sec20_decision_rule_keep_strictly_better(self) -> None:
        obs_without = [_make_obs("C", f"T{i}", 1, uncached_tokens=20000, review_min=1.0) for i in range(15)]
        obs_with = [_make_obs("D", f"T{i}", 1, uncached_tokens=3000, cached_tokens=4000, review_min=0.4) for i in range(15)]
        dec = evaluate_sec20_decision_rule("context_packs", "D", "C", obs_with, obs_without, n_boot=1000, seed=42)
        self.assertEqual(dec.provenance, "SENSITIVITY_MODEL")
        self.assertEqual(dec.clustered_by, "task_id")
        self.assertEqual(dec.n_clusters, 15)
        self.assertEqual(dec.decision, "KEEP_IN_SENSITIVITY_MODEL")
        assert dec.ci_high_cents is not None
        self.assertLess(dec.ci_high_cents, 0.0)
        self.assertEqual(dec.sensitivity["balanced"], "KEEP")

    def test_sec20_decision_rule_drop_when_ci_crosses_zero(self) -> None:
        obs_without = [_make_obs("D", f"T{i}", 1, uncached_tokens=4000, review_min=0.5) for i in range(12)]
        obs_with = [
            _make_obs("E", f"T{i}", 1, uncached_tokens=3800 if i % 2 == 0 else 4300, review_min=0.5)
            for i in range(12)
        ]
        dec = evaluate_sec20_decision_rule("knowledge_layer", "E", "D", obs_with, obs_without, n_boot=1000, seed=42)
        self.assertEqual(dec.decision, "DROP_IN_SENSITIVITY_MODEL")
        assert dec.ci_low_cents is not None and dec.ci_high_cents is not None
        self.assertLessEqual(dec.ci_low_cents, 0.0)
        self.assertGreaterEqual(dec.ci_high_cents, 0.0)

    def test_sec20_decision_rule_drop_when_more_expensive(self) -> None:
        obs_without = [_make_obs("C", f"T{i}", 1, uncached_tokens=4000, retrieval_wall_ms=20.0, review_min=0.5) for i in range(10)]
        obs_with = [_make_obs("F", f"T{i}", 1, uncached_tokens=5000, retrieval_wall_ms=250.0, review_min=0.6) for i in range(10)]
        dec = evaluate_sec20_decision_rule("neo4j_ogs", "F", "C", obs_with, obs_without, n_boot=1000, seed=42)
        self.assertEqual(dec.decision, "DROP_IN_SENSITIVITY_MODEL")
        assert dec.ci_low_cents is not None
        self.assertGreater(dec.ci_low_cents, 0.0)

    def test_sec20_decision_rule_drop_on_acceptance_regression(self) -> None:
        obs_without = [_make_obs("C", f"T{i}", 1, uncached_tokens=8000, accepted=True) for i in range(12)]
        obs_with = [
            _make_obs("X", f"T{i}", 1, uncached_tokens=1000, accepted=(i < 11), hidden_passed=(i < 11))
            for i in range(12)
        ]
        dec = evaluate_sec20_decision_rule("risky_opt", "X", "C", obs_with, obs_without, n_boot=1000, seed=42)
        self.assertEqual(dec.decision, "DROP_IN_SENSITIVITY_MODEL")

    def test_measured_retrieval_contrast_provenance_and_direction(self) -> None:
        obs_a = [_make_obs("A", f"T{i}", 1, uncached_tokens=8000, retrieval_wall_ms=40.0, recall=0.70) for i in range(9)]
        obs_d = [_make_obs("D", f"T{i}", 1, uncached_tokens=1200, cached_tokens=800, retrieval_wall_ms=2.0, recall=0.98) for i in range(9)]
        c = compare_measured_retrieval("D_vs_A", "D", "A", obs_d, obs_a, n_boot=500, seed=7)
        self.assertEqual(c.provenance, "MEASURED_LIVE")
        self.assertEqual(c.estimated_tokens_provenance, "ESTIMATED_FROM_BYTES")
        self.assertLess(c.delta_payload_bytes, 0.0)
        self.assertLess(c.delta_estimated_tokens, 0.0)
        self.assertLess(c.delta_wall_ms, 0.0)
        self.assertGreater(c.delta_recall, 0.0)

    def test_wall_only_compute_billing_no_cpu_double_count(self) -> None:
        o1 = _make_obs("C", "T1", 1, 1000, retrieval_wall_ms=100.0, validation_wall_ms=0.0, retrieval_cpu_ms=50.0)
        o2 = _make_obs("C", "T1", 1, 1000, retrieval_wall_ms=100.0, validation_wall_ms=0.0, retrieval_cpu_ms=5000.0)
        self.assertAlmostEqual(
            o1.modeled_attempt_cost_cents(CostWeights()),
            o2.modeled_attempt_cost_cents(CostWeights()),
            places=9,
        )

    def test_zero_accepted_returns_inf(self) -> None:
        obs = [_make_obs("A", "T1", 1, 5000, accepted=False, hidden_passed=False)]
        self.assertTrue(math.isinf(cost_per_accepted_task(obs)))

    def test_blinded_task_query_and_arm_signatures(self) -> None:
        q = BENCHMARK_TASKS[0].to_blind_query()
        self.assertIsInstance(q, TaskQuery)
        for attr in ("ground_truth_code_refs", "ground_truth_doc_refs", "affected_packages", "needs_non_code_knowledge"):
            self.assertFalse(hasattr(q, attr), f"TaskQuery leaked {attr}!")
        for fn_name in (
            "_retrieve_arm_a_blind",
            "_retrieve_arm_b_blind",
            "_retrieve_arm_c_blind",
            "_retrieve_arm_d_blind",
        ):
            sig = inspect.signature(getattr(arms_mod, fn_name))
            self.assertIn("query", sig.parameters)
            self.assertNotIn("task", sig.parameters)
            # P1-15: live retrieval arms must NOT take `workload` to assign assumed cache hits!
            self.assertNotIn("workload", sig.parameters)

    def test_p1_15_measured_live_free_of_assumed_cache_tokens(self) -> None:
        obs = [_make_obs("G", f"T{i}", 1, 2000, cached_tokens=3000) for i in range(5)]
        summary = summarize_arm("G", obs, n_boot=200, seed=7)
        ml = summary["measured_live"]
        eb = summary["estimated_from_bytes"]
        sm = summary["sensitivity_model"]
        self.assertEqual(ml["provenance"], "MEASURED_LIVE")
        self.assertEqual(eb["provenance"], "ESTIMATED_FROM_BYTES")
        self.assertEqual(sm["provenance"], "SENSITIVITY_MODEL")
        # Measured live MUST NOT report assumed cached/uncached tokens
        self.assertNotIn("mean_cached_prefix_tokens", ml)
        self.assertNotIn("mean_uncached_retrieval_tokens", ml)
        self.assertIn("mean_retrieval_payload_bytes", ml)
        self.assertIn("mean_shared_prefix_bytes", ml)
        self.assertIn("mean_retrieval_estimated_tokens", eb)
        self.assertIn("mean_assumed_cached_prefix_tokens", sm)
        self.assertIn("mean_assumed_uncached_input_tokens", sm)
        self.assertAlmostEqual(sm["mean_assumed_cached_prefix_tokens"], 3000.0)
        self.assertAlmostEqual(sm["mean_assumed_uncached_input_tokens"], 2000.0)
        self.assertEqual(METRIC_PROVENANCE["retrieval_payload_bytes"], "MEASURED_LIVE")
        self.assertEqual(METRIC_PROVENANCE["retrieval_estimated_tokens"], "ESTIMATED_FROM_BYTES")
        self.assertEqual(METRIC_PROVENANCE["modeled_assumed_cached_prefix_tokens"], "SENSITIVITY_MODEL")

    def test_p1_16_query_derived_dependency_sql_and_neo4j_offline_honesty(self) -> None:
        # 1. Verify zero fixture-specific symbol literals in `_query_sqlite_closure` source
        src = inspect.getsource(arms_mod._query_sqlite_closure)
        for forbidden in ("'verify'", '"verify"', "'Clock'", '"Clock"', "packages/auth", "packages/clock"):
            self.assertNotIn(forbidden, src, f"Fixture-specific literal {forbidden} found in _query_sqlite_closure!")

        # 2. Exercise `_query_sqlite_closure` on a synthetic non-LedgerFlow SQLite fact DB
        with tempfile.TemporaryDirectory(prefix="bench-dep-test-") as td:
            db_path = Path(td) / "facts.sqlite"
            conn = sqlite3.connect(str(db_path))
            conn.executescript(
                """
                CREATE TABLE definitions (
                    logical_id TEXT PRIMARY KEY, pkg TEXT, file TEXT, symbol TEXT, kind TEXT,
                    signature TEXT, interface_digest TEXT, body_digest TEXT, provenance TEXT,
                    snippet TEXT, start_line INT, end_line INT
                );
                CREATE TABLE edges (src TEXT, rel TEXT, dst TEXT, provenance TEXT);
                INSERT INTO definitions VALUES
                  ('packages/billing/moon.pkg::imports','packages/billing','packages/billing/moon.pkg','imports','pkg','imp','i','b','build_metadata','imp',1,1),
                  ('packages/currency/moon.pkg::imports','packages/currency','packages/currency/moon.pkg','imports','pkg','imp','i','b','build_metadata','imp',1,1),
                  ('packages/currency/money.mbt::Money','packages/currency','packages/currency/money.mbt','Money','fn','struct Money','i','b','compiler_resolved','struct Money',1,2),
                  ('packages/billing/charge.mbt::charge','packages/billing','packages/billing/charge.mbt','charge','fn','fn charge','i','b','compiler_resolved','fn charge',1,2),
                  ('packages/reports/moon.pkg::imports','packages/reports','packages/reports/moon.pkg','imports','pkg','imp','i','b','build_metadata','imp',1,1);
                INSERT INTO edges VALUES
                  ('packages/billing/moon.pkg::imports','DEPENDS_ON','packages/currency/moon.pkg::imports','build_metadata'),
                  ('packages/reports/moon.pkg::imports','DEPENDS_ON','packages/currency/moon.pkg::imports','build_metadata'),
                  ('packages/billing/charge.mbt::charge','DEPENDS_ON','packages/currency/money.mbt::Money','parser_extracted');
                """
            )
            conn.commit()
            conn.close()

            fake_base = SimpleNamespace(fact_db_path=db_path)
            q = TaskQuery(
                task_id="SYNTH_DEP",
                kind="dependency_upgrade",
                title="Upgrade currency dependency",
                target_symbol="packages/billing",
                target_package="packages/billing",
                rg_query_terms=("packages/currency", "moon.pkg", "Money"),
            )
            rows, wall_ms, cpu_ms = arms_mod._query_sqlite_closure(q, fake_base)  # type: ignore[arg-type]
            got_ids = {r[0] for r in rows}
            self.assertIn("packages/billing/moon.pkg::imports", got_ids)
            self.assertIn("packages/currency/moon.pkg::imports", got_ids)
            self.assertIn("packages/reports/moon.pkg::imports", got_ids)
            self.assertIn("packages/currency/money.mbt::Money", got_ids)
            self.assertIn("packages/billing/charge.mbt::charge", got_ids)
            self.assertGreaterEqual(wall_ms, 0.0)
            self.assertGreaterEqual(cpu_ms, 0.0)

        # 3. Verify Arm F NEVER reports available without a verified live request
        with mock.patch.dict(os.environ, {"SELUNE_NEO4J_URI": ""}, clear=False):
            ok, st, _, _ = arms_mod._probe_neo4j_live()
            self.assertFalse(ok)
            self.assertEqual(st, "NOT_CONFIGURED")
        with mock.patch.dict(os.environ, {"SELUNE_NEO4J_URI": "http://127.0.0.1:1"}, clear=False):
            ok2, st2, _, _ = arms_mod._probe_neo4j_live()
            self.assertFalse(ok2)
            self.assertEqual(st2, "UNREACHABLE")

    def test_p1_17_independent_timing_per_seed(self) -> None:
        # Even when a retrieval_cache dict is supplied, 5 distinct seeds MUST execute 5 separate live retrievals!
        call_times = [1.11, 2.22, 3.33, 4.44, 5.55]
        call_idx = {"n": 0}

        def fake_arm_c(query: TaskQuery, base: object) -> arms_mod.RetrievalResult:
            i = call_idx["n"]
            call_idx["n"] += 1
            return arms_mod.RetrievalResult(
                retrieved_items=set(),
                snippets_by_item={},
                payload_bytes=370,
                shared_prefix_bytes=0,
                estimated_tokens=100,
                estimated_shared_prefix_tokens=0,
                wall_ms=call_times[i],
                cpu_ms=call_times[i] * 0.5,
            )

        fake_base = SimpleNamespace(
            run_id="r1",
            repo_digest="sha256:abc",
            neo4j_bolt_available=False,
            neo4j_status="NOT_CONFIGURED",
            neo4j_reason="none",
            fact_db_bytes=1024,
            fact_index_build_ms=10.0,
            fact_incremental_update_ms=1.0,
            knowledge_bytes=0,
            knowledge_build_ms=0.0,
            shared_prefix_estimated_tokens=0,
            per_package_test_ms={},
            full_check_ms=10.0,
            full_test_ms=20.0,
        )
        cache: dict = {}
        with mock.patch.object(arms_mod, "_retrieve_arm_c_blind", side_effect=fake_arm_c):
            obs_list = [
                arms_mod.run_single_observation(
                    "C", "warm_repeated", BENCHMARK_TASKS[0], seed, fake_base, retrieval_cache=cache  # type: ignore[arg-type]
                )
                for seed in [101, 102, 103, 104, 105]
            ]
        self.assertEqual(call_idx["n"], 5)
        self.assertEqual([o.retrieval_wall_ms for o in obs_list], call_times)
        self.assertEqual(len({o.retrieval_wall_ms for o in obs_list}), 5)

    def test_task_corpus_completeness_and_provenance_registry(self) -> None:
        kinds = {t.kind for t in BENCHMARK_TASKS}
        expected = {
            "comprehension",
            "local_bug_fix",
            "cross_file_bug_fix",
            "semantic_rename",
            "signature_migration",
            "dependency_upgrade",
            "proof_repair",
            "resource_cancellation_bug",
            "specification_change",
        }
        self.assertEqual(kinds, expected)
        self.assertEqual(len(ALL_ARMS), 7)
        self.assertEqual(len(LIVE_MEASURED_ARMS), 6)
        self.assertNotIn("F", LIVE_MEASURED_ARMS)
        self.assertEqual(len(ABLATIONS), 6)
        self.assertEqual(len(WORKLOADS), 3)
        self.assertEqual(METRIC_PROVENANCE["neo4j_live_query"], "NOT_MEASURED_OFFLINE")
        self.assertEqual(METRIC_PROVENANCE["retrieval_payload_bytes"], "MEASURED_LIVE")
        self.assertEqual(METRIC_PROVENANCE["retrieval_estimated_tokens"], "ESTIMATED_FROM_BYTES")
        self.assertEqual(METRIC_PROVENANCE["modeled_cost_per_accepted_cents"], "SENSITIVITY_MODEL")


if __name__ == "__main__":
    unittest.main(verbosity=2)
