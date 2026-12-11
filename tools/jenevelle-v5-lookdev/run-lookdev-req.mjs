#!/usr/bin/env node
/**
 * Executable Lookdev Requirement Runner (`N06-C`, Wave 3).
 *
 * Usage:
 *   node tools/jenevelle-v5-lookdev/run-lookdev-req.mjs [--req] SWB5-068|SWB5-069|SWB5-070|SWB5-071 [--json]
 *
 * Delegated to by `openspec/changes/jenevelle-v5/checks/acceptance/hdr-post-processing-and-lookdev`:
 * - `SWB5-068`: Replays exact matched 14-field identity pairs across all 5 fixtures AND all
 *   14 single-field mutations through compiled MoonBit `hoskinson/jenevelle/v5_lookdev`
 *   (calling proved kernel `v5_proofs::capture_identity_equal`), plus verifies live candidate
 *   identity gating recorded in `candidate-evaluation.json`. Exits 0 (`verdict=passed`).
 * - `SWB5-069`: Verifies immutable `frozen-envelope.json` SHA-256 parity and replays ALL 72
 *   live Jenevelle v5 candidate lookdev evaluations (36 Cycles + 36 EEVEE across 5 fixtures
 *   and 12 ROIs) AND all 10 live degraded candidate negative controls through compiled MoonBit
 *   `js_evaluate_envelope_score_json`. Exits 0 (`verdict=passed`).
 * - `SWB5-070`: Replays all 72 frozen reference envelopes (36 Cycles + 36 EEVEE across 5
 *   fixtures, 12 ROIs, 6 clean reference pairs, and 9 pinned T0 single faults per `SPEC-R2-M01`)
 *   plus negative controls (omitted cross-renderer pair, candidate contamination in positive
 *   pairs & faults, unmutated fault digest, non-separating P >= N unknown guard) through
 *   compiled MoonBit. Exits 0 (`verdict=passed`).
 * - `SWB5-071`: Replays all 4 live held v4 RC4 animated asymmetric rig round-trip frames
 *   (`0/24`, `6/24`, `12/24`, `18/24` on `asymmetric_rig.glb`, `walk_cycle_01`) AND all 4
 *   RC4 negative controls through compiled MoonBit `js_verify_rc4_round_trip_json`, confirming
 *   joint position error (`<= 0.005 m`, measured `5.81e-7 m`) and silhouette IoU (`>= 0.90`,
 *   measured `>= 0.985`). Exits 0 (`verdict=passed`).
 */

import { execFileSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import {
  INTEGRATION_ROOT,
  JENEVELLE_LIB_DIR,
  getGitTreeInfo,
  sha256File,
} from "../jenevelle-v5-qa/browser-harness.mjs";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const FROZEN_ENVELOPE_PATH = path.join(__dirname, "frozen-envelope.json");
const CALIBRATION_PROC_PATH = path.join(__dirname, "calibration-procedure.json");
const PROFILE_AMEND_PATH = path.join(__dirname, "profile-amendment.json");
const CANDIDATE_EVAL_PATH = path.join(__dirname, "candidate-evaluation.json");
const SHIPPED_BRIDGE_PATH = path.join(
  INTEGRATION_ROOT,
  "tools/jenevelle-v5-qa/integration/deferred/v5-browser-bridge.mjs",
);
const EXPECTED_FROZEN_ENVELOPE_SHA256 =
  "088b2afdc158ee81b4a3e34f48399003f46bd36cfe3cd91c481124e41ce0c876";
const DEFAULT_SCRATCH_DIR =
  process.env.V5_LOOKDEV_SCRATCH || path.join(os.tmpdir(), "jenevelle-v5-lookdev-req");

function parseCliArgs(argv) {
  let reqId = null;
  let jsonMode = false;
  let selfTest = false;
  let evalPath = null;
  for (let i = 0; i < argv.length; i += 1) {
    const a = argv[i];
    if (a === "--json") {
      jsonMode = true;
    } else if (a === "--self-test") {
      selfTest = true;
    } else if (a === "--req") {
      if (i + 1 >= argv.length) {
        return { ok: false, exitCode: 64, error: "Missing value for --req" };
      }
      if (reqId !== null) {
        return { ok: false, exitCode: 64, error: `Duplicate requirement argument: ${argv[i + 1]}` };
      }
      reqId = argv[++i];
    } else if (a.startsWith("--req=")) {
      if (reqId !== null) {
        return { ok: false, exitCode: 64, error: `Duplicate requirement argument: ${a}` };
      }
      reqId = a.slice("--req=".length);
    } else if (a === "--eval-path") {
      if (i + 1 >= argv.length) {
        return { ok: false, exitCode: 64, error: "Missing value for --eval-path" };
      }
      evalPath = path.resolve(argv[++i]);
    } else if (a.startsWith("--eval-path=")) {
      evalPath = path.resolve(a.slice("--eval-path=".length));
    } else if (!a.startsWith("-") && reqId === null) {
      reqId = a;
    } else {
      return {
        ok: false,
        exitCode: 64,
        error: `Unknown or disallowed CLI argument: ${a}`,
      };
    }
  }
  return { ok: true, reqId, jsonMode, selfTest, evalPath };
}

function resolveCandidateEvalPath(cliEvalPath) {
  const envEval = (process.env.JENEVELLE_LOOKDEV_EVAL || "").trim();
  if (envEval) return { evalPath: path.resolve(envEval), source: "env:JENEVELLE_LOOKDEV_EVAL" };
  const extDir = (process.env.JENEVELLE_EXTERNAL_RECEIPTS_DIR || "").trim();
  if (extDir) {
    return {
      evalPath: path.resolve(path.join(extDir, "lookdev-candidate-evaluation.json")),
      source: "env:JENEVELLE_EXTERNAL_RECEIPTS_DIR",
    };
  }
  if (cliEvalPath) return { evalPath: cliEvalPath, source: "cli:--eval-path" };
  return { evalPath: CANDIDATE_EVAL_PATH, source: "default:archived_fallback" };
}

function getLiveCandidateSnapshot(repoDir = INTEGRATION_ROOT, bridgePath = SHIPPED_BRIDGE_PATH) {
  const liveCommit = execFileSync("git", ["rev-parse", "HEAD"], {
    cwd: repoDir,
    encoding: "utf8",
  }).trim();
  const liveTree = execFileSync("git", ["rev-parse", "HEAD^{tree}"], {
    cwd: repoDir,
    encoding: "utf8",
  }).trim();
  const porcelain = execFileSync("git", ["status", "--porcelain", "--untracked-files=all"], {
    cwd: repoDir,
    encoding: "utf8",
  }).trim();
  const liveDirty = porcelain.length > 0;
  const liveBridgeSha = fs.existsSync(bridgePath) ? sha256File(bridgePath) : null;
  const expectedCommit = (process.env.JENEVELLE_EXPECTED_COMMIT || "").trim() || null;
  const expectedTree = (process.env.JENEVELLE_EXPECTED_TREE || "").trim() || null;
  return {
    liveCommit,
    liveTree,
    liveDirty,
    liveBridgeSha,
    expectedCommit,
    expectedTree,
  };
}

// Strict candidate provenance gate (`V5-R3-C01` + `V5-R4-H01`): NEVER credit dirty live checkouts,
// stale archived, dirty evals, wrong-tree, wrong-commit, wrong-bridge, or failed-evidence-gate records.
function verifyCandidateProvenance(evalDoc, snap) {
  if (!snap.liveBridgeSha) {
    return {
      ok: false,
      code: "lookdev_shipped_bridge_missing",
      message: `Missing shipped compiled bridge at ${SHIPPED_BRIDGE_PATH}`,
    };
  }
  if (snap.liveDirty !== false) {
    return {
      ok: false,
      code: "live_git_working_tree_dirty_forbidden",
      live_working_tree_dirty: true,
      live_commit: snap.liveCommit,
      live_tree: snap.liveTree,
    };
  }
  if (snap.expectedCommit && snap.expectedCommit !== snap.liveCommit) {
    return {
      ok: false,
      code: "lookdev_expected_commit_mismatch",
      expected_commit: snap.expectedCommit,
      live_commit: snap.liveCommit,
    };
  }
  if (snap.expectedTree && snap.expectedTree !== snap.liveTree) {
    return {
      ok: false,
      code: "lookdev_expected_tree_mismatch",
      expected_tree: snap.expectedTree,
      live_tree: snap.liveTree,
    };
  }
  if (!evalDoc || evalDoc.schema !== "jenevelle-v5-lookdev-candidate-evaluation/1") {
    return {
      ok: false,
      code: "lookdev_eval_missing_or_invalid",
      message: "Candidate lookdev evaluation JSON is missing or has invalid schema",
    };
  }
  const evalCommit = evalDoc.candidate_commit ?? evalDoc.git_head ?? null;
  const evalTree = evalDoc.candidate_tree ?? evalDoc.git_tree ?? null;
  if (!evalCommit || evalCommit !== snap.liveCommit) {
    return {
      ok: false,
      code: "lookdev_commit_mismatch",
      eval_commit: evalCommit,
      live_commit: snap.liveCommit,
    };
  }
  if (!evalTree || evalTree !== snap.liveTree) {
    return {
      ok: false,
      code: "lookdev_stale_tree",
      eval_tree: evalTree,
      live_tree: snap.liveTree,
    };
  }
  if (evalDoc.working_tree_dirty !== false) {
    return {
      ok: false,
      code: "lookdev_dirty_eval",
      working_tree_dirty: evalDoc.working_tree_dirty ?? null,
    };
  }
  const evalBridgeSha = evalDoc.bridge_sha256 ?? null;
  const compiledBridgeSha = evalDoc.integrated_candidate_runtime?.compiled_bridge_artifact?.sha256 ?? null;
  if (
    !evalBridgeSha ||
    evalBridgeSha !== snap.liveBridgeSha ||
    (compiledBridgeSha && compiledBridgeSha !== snap.liveBridgeSha)
  ) {
    return {
      ok: false,
      code: "lookdev_bridge_sha256_mismatch",
      eval_bridge_sha256: evalBridgeSha,
      compiled_bridge_sha256: compiledBridgeSha,
      live_bridge_sha256: snap.liveBridgeSha,
    };
  }
  const rt = evalDoc.integrated_candidate_runtime;
  const topEvidenceOk = evalDoc.evidence_gate_ok !== undefined ? evalDoc.evidence_gate_ok === true : true;
  const topRuntimeClean = evalDoc.runtime_clean !== undefined ? evalDoc.runtime_clean === true : true;
  if (
    !topEvidenceOk ||
    !topRuntimeClean ||
    rt?.evidence_gate_ok !== true ||
    rt?.runtime_clean !== true ||
    rt?.csp_violations !== 0 ||
    rt?.console_errors !== 0 ||
    rt?.page_errors !== 0 ||
    rt?.pre_import_deferred_requests !== 0 ||
    evalDoc.verdict !== "passed"
  ) {
    return {
      ok: false,
      code: "lookdev_evidence_gate_failed",
      evidence_gate_ok: rt?.evidence_gate_ok ?? null,
      runtime_clean: rt?.runtime_clean ?? null,
      eval_verdict: evalDoc.verdict ?? null,
    };
  }
  return {
    ok: true,
    eval_commit: evalCommit,
    eval_tree: evalTree,
    eval_bridge_sha256: evalBridgeSha,
  };
}

function makeProvenanceRefusal(reqId, evalMeta, provRes) {
  return {
    requirement: reqId,
    verdict: "failed",
    tier: "L0",
    exitCode: 1,
    details: {
      refusal_code: provRes.code,
      eval_path: evalMeta.evalPath,
      eval_source: evalMeta.source,
      ...provRes,
    },
    line: `verdict=failed tier=L0 requirement=${reqId} owner=N06 reason=${provRes.code} eval_source=${evalMeta.source} eval_path=${evalMeta.evalPath}`,
  };
}

function runProvenanceSelfTests(snap) {
  const cleanEval = {
    schema: "jenevelle-v5-lookdev-candidate-evaluation/1",
    candidate_commit: snap.liveCommit,
    candidate_tree: snap.liveTree,
    working_tree_dirty: false,
    bridge_sha256: snap.liveBridgeSha,
    evidence_gate_ok: true,
    runtime_clean: true,
    verdict: "passed",
    integrated_candidate_runtime: {
      compiled_bridge_artifact: { sha256: snap.liveBridgeSha },
      evidence_gate_ok: true,
      runtime_clean: true,
      csp_violations: 0,
      console_errors: 0,
      page_errors: 0,
      pre_import_deferred_requests: 0,
    },
  };
  const cleanSnap = { ...snap, liveDirty: false, expectedCommit: null, expectedTree: null };
  const pos = verifyCandidateProvenance(cleanEval, cleanSnap);
  if (!pos.ok) {
    throw new Error(`Provenance self-test positive failed: ${JSON.stringify(pos)}`);
  }

  const cases = [
    ["live_git_working_tree_dirty", cleanEval, { ...cleanSnap, liveDirty: true }, "live_git_working_tree_dirty_forbidden"],
    ["stale_tree", { ...cleanEval, candidate_tree: "0".repeat(40) }, cleanSnap, "lookdev_stale_tree"],
    ["commit_mismatch", { ...cleanEval, candidate_commit: "0".repeat(40) }, cleanSnap, "lookdev_commit_mismatch"],
    ["dirty_eval", { ...cleanEval, working_tree_dirty: true }, cleanSnap, "lookdev_dirty_eval"],
    ["bridge_sha256_mismatch", { ...cleanEval, bridge_sha256: "0".repeat(64) }, cleanSnap, "lookdev_bridge_sha256_mismatch"],
    [
      "evidence_gate_failed",
      {
        ...cleanEval,
        evidence_gate_ok: false,
        integrated_candidate_runtime: { ...cleanEval.integrated_candidate_runtime, evidence_gate_ok: false },
      },
      cleanSnap,
      "lookdev_evidence_gate_failed",
    ],
    [
      "expected_tree_mismatch",
      cleanEval,
      { ...cleanSnap, expectedTree: "f".repeat(40) },
      "lookdev_expected_tree_mismatch",
    ],
    [
      "expected_commit_mismatch",
      cleanEval,
      { ...cleanSnap, expectedCommit: "f".repeat(40) },
      "lookdev_expected_commit_mismatch",
    ],
  ];
  const results = {};
  for (const [name, doc, s, expectedCode] of cases) {
    const res = verifyCandidateProvenance(doc, s);
    if (res.ok !== false || res.code !== expectedCode) {
      throw new Error(`Provenance negative control ${name} failed: expected ${expectedCode}, got ${JSON.stringify(res)}`);
    }
    results[name] = { refused_as_expected: true, code: res.code };
  }

  // V5-R4-H01 CLI dirty-bypass / unknown flag rejection negative controls (must exit 64)
  const disallowedCliCases = [
    ["--req", "SWB5-069", "--allow-dirty"],
    ["--req", "SWB5-069", "--dirty"],
    ["--req", "SWB5-069", "--force"],
    ["--req", "SWB5-069", "--skip-dirty-check"],
    ["--req", "SWB5-069", "--unknown-flag"],
  ];
  for (const argv of disallowedCliCases) {
    const p = parseCliArgs(argv);
    if (p.ok !== false || p.exitCode !== 64) {
      throw new Error(`CLI flag rejection self-test failed for ${argv.join(" ")}: ${JSON.stringify(p)}`);
    }
  }

  // V5-R4-H01 Real temporary scratch git repo negative control:
  // Clean repo with exact-tree receipt -> accepted; adding untracked sentinel file -> SWB5-068/069/071 refuse exit 1!
  const tmpRoot = fs.mkdtempSync(path.join(os.tmpdir(), "jenevelle-lookdev-dirty-ctrl-"));
  let realGitRepoControl = null;
  try {
    const tmpRepo = path.join(tmpRoot, "repo");
    fs.mkdirSync(tmpRepo, { recursive: true });
    execFileSync("git", ["init", "-q"], { cwd: tmpRepo, stdio: "ignore" });
    fs.writeFileSync(path.join(tmpRepo, "baseline.txt"), "clean baseline\n", "utf8");
    execFileSync("git", ["add", "baseline.txt"], { cwd: tmpRepo, stdio: "ignore" });
    execFileSync(
      "git",
      ["-c", "user.name=Jenevelle SelfTest", "-c", "user.email=selftest@example.invalid", "commit", "-q", "-m", "clean baseline"],
      { cwd: tmpRepo, stdio: "ignore" },
    );

    const tmpCleanSnap = {
      ...getLiveCandidateSnapshot(tmpRepo, SHIPPED_BRIDGE_PATH),
      expectedCommit: null,
      expectedTree: null,
    };
    if (tmpCleanSnap.liveDirty !== false) {
      throw new Error(`Temp clean git repo unexpectedly dirty: ${JSON.stringify(tmpCleanSnap)}`);
    }
    const tmpCleanEval = {
      ...cleanEval,
      candidate_commit: tmpCleanSnap.liveCommit,
      candidate_tree: tmpCleanSnap.liveTree,
      working_tree_dirty: false,
      bridge_sha256: tmpCleanSnap.liveBridgeSha,
      integrated_candidate_runtime: {
        ...cleanEval.integrated_candidate_runtime,
        compiled_bridge_artifact: { sha256: tmpCleanSnap.liveBridgeSha },
      },
    };
    const tmpCleanReceiptPath = path.join(tmpRoot, "clean-exact-tree-receipt.json");
    fs.writeFileSync(tmpCleanReceiptPath, JSON.stringify(tmpCleanEval, null, 2) + "\n", "utf8");

    const beforeSentinelProv = verifyCandidateProvenance(tmpCleanEval, tmpCleanSnap);
    if (!beforeSentinelProv.ok) {
      throw new Error(`Temp clean git repo provenance failed before sentinel: ${JSON.stringify(beforeSentinelProv)}`);
    }

    // Drop an untracked sentinel file into the temporary git repo checkout
    fs.writeFileSync(path.join(tmpRepo, "untracked-sentinel.tmp"), "dirty checkout sentinel\n", "utf8");
    const tmpDirtySnap = {
      ...getLiveCandidateSnapshot(tmpRepo, SHIPPED_BRIDGE_PATH),
      expectedCommit: null,
      expectedTree: null,
    };
    if (tmpDirtySnap.liveDirty !== true) {
      throw new Error(`Temp git repo failed to detect untracked sentinel file: ${JSON.stringify(tmpDirtySnap)}`);
    }

    const tmpEvalMeta = { evalPath: tmpCleanReceiptPath, source: "self_test:clean_exact_tree_receipt" };
    const r068 = runSwb5068(null, null, tmpCleanEval, tmpEvalMeta, tmpDirtySnap);
    const r069 = runSwb5069(null, null, tmpCleanEval, EXPECTED_FROZEN_ENVELOPE_SHA256, tmpEvalMeta, tmpDirtySnap);
    const r071 = runSwb5071(null, null, tmpCleanEval, tmpEvalMeta, tmpDirtySnap);
    for (const r of [r068, r069, r071]) {
      if (
        r.verdict !== "failed" ||
        r.exitCode !== 1 ||
        r.details?.refusal_code !== "live_git_working_tree_dirty_forbidden" ||
        !String(r.line).includes("reason=live_git_working_tree_dirty_forbidden")
      ) {
        throw new Error(`Real dirty temp git repo refusal failed for ${r.requirement}: ${JSON.stringify(r)}`);
      }
    }
    realGitRepoControl = {
      clean_before_sentinel_ok: true,
      dirty_after_untracked_sentinel_detected: true,
      swb5_068_refused_exit_1: true,
      swb5_069_refused_exit_1: true,
      swb5_071_refused_exit_1: true,
      refusal_code: "live_git_working_tree_dirty_forbidden",
    };
  } finally {
    fs.rmSync(tmpRoot, { recursive: true, force: true });
  }

  return {
    positive_clean_ok: true,
    negative_controls_count: cases.length,
    cli_flag_refusals_count: disallowedCliCases.length,
    negative_controls: results,
    real_temp_git_repo_dirty_control: realGitRepoControl,
  };
}

function ensureCompiledBridge(scratchDir) {
  const targetDir = path.join(scratchDir, "moon-build");
  const outJs = path.join(
    targetDir,
    "js/debug/build/v5_lookdev/js_export/js_export.js",
  );
  if (!fs.existsSync(outJs)) {
    fs.mkdirSync(targetDir, { recursive: true });
    execFileSync(
      "moon",
      [
        "build",
        "--frozen",
        "--deny-warn",
        "--target-dir",
        targetDir,
        "--target",
        "js",
        "v5_lookdev/js_export",
      ],
      { cwd: JENEVELLE_LIB_DIR, stdio: ["ignore", "pipe", "pipe"] },
    );
  }
  if (!fs.existsSync(outJs)) {
    throw new Error(`Compiled MoonBit v5_lookdev js_export missing at ${outJs}`);
  }
  return outJs;
}

function parseSampleWire(wire) {
  const [n, d] = String(wire).split("/").map((v) => Number(v));
  return { num: n, den: d };
}

function callIdentityBridge(bridge, refArgs, candArgs) {
  return JSON.parse(
    bridge.js_validate_identity_pair_json(
      refArgs.engine,
      refArgs.asset,
      refArgs.profile,
      refArgs.fixture,
      refArgs.mask,
      refArgs.clip,
      refArgs.snum,
      refArgs.sden,
      refArgs.cam,
      refArgs.w,
      refArgs.h,
      refArgs.hdr,
      refArgs.lights,
      refArgs.ev,
      refArgs.primaries,
      refArgs.transfer,
      refArgs.tonemap,
      candArgs.asset,
      candArgs.profile,
      candArgs.fixture,
      candArgs.mask,
      candArgs.clip,
      candArgs.snum,
      candArgs.sden,
      candArgs.cam,
      candArgs.w,
      candArgs.h,
      candArgs.hdr,
      candArgs.lights,
      candArgs.ev,
      candArgs.primaries,
      candArgs.transfer,
      candArgs.tonemap,
    ),
  );
}

function verifyObservedB0Pin(fixture, eng, obsLinSha, obsDispRgbSha, obsDispPngSha, pinnedB0) {
  const mismatchFields = [];
  if (!obsLinSha || obsLinSha !== pinnedB0.linear_sha256) mismatchFields.push("linear_sha256");
  if (!obsDispRgbSha || !pinnedB0.display_rgb8_sha256 || obsDispRgbSha !== pinnedB0.display_rgb8_sha256) {
    mismatchFields.push("display_rgb8_sha256");
  }
  if (!obsDispPngSha || obsDispPngSha !== pinnedB0.display_png_sha256) {
    mismatchFields.push("display_png_sha256");
  }
  if (mismatchFields.length > 0) {
    return {
      ok: false,
      verdict: "failed",
      error_kind: "ReferenceDigestMismatch",
      fixture,
      engine: eng,
      mismatch_fields: mismatchFields,
    };
  }
  return { ok: true, verdict: "passed", fixture, engine: eng, mismatch_fields: [] };
}

function replayScoreAgainstFrozen(bridge, prof, env, score, observedB0 = null) {
  const fpin = prof.fixture_reference_pins[env.fixture];
  if (observedB0) {
    const pinRes = verifyObservedB0Pin(
      env.fixture,
      prof.engine,
      observedB0.linSha,
      observedB0.dispRgbSha,
      observedB0.pngSha,
      fpin.B0,
    );
    if (!pinRes.ok) {
      throw new Error(`SWB5-069 observed B0 pin mismatch BEFORE scoring: ${JSON.stringify(pinRes)}`);
    }
  }
  const b0LinSha = observedB0 ? observedB0.linSha : fpin.B0.linear_sha256;
  const b0PngSha = observedB0 ? observedB0.pngSha : fpin.B0.display_png_sha256;
  const sample = parseSampleWire(env.rational_sample);
  const isLinear = env.domain === "pre_tonemap_scene_linear_rgb";
  const fid = env.mapped_fault_ids[0];
  const fMeta = fpin.faults[fid];
  const fDigest = isLinear ? fMeta.fault_linear_sha256 : fMeta.fault_display_png_sha256;
  const sixScores = [
    env.six_pair_scores["T0/T1"],
    env.six_pair_scores["B0/B1"],
    env.six_pair_scores["T0/B0"],
    env.six_pair_scores["T0/B1"],
    env.six_pair_scores["T1/B0"],
    env.six_pair_scores["T1/B1"],
  ];
  return JSON.parse(
    bridge.js_evaluate_envelope_score_json(
      prof.profile_id,
      prof.engine,
      prof.backend,
      env.fixture,
      env.roi_id,
      env.mask_digest,
      sample.num,
      sample.den,
      env.metric,
      fpin.T0.linear_sha256,
      fpin.T0.display_png_sha256,
      fpin.T1.linear_sha256,
      fpin.T1.display_png_sha256,
      b0LinSha,
      b0PngSha,
      fpin.B1.linear_sha256,
      fpin.B1.display_png_sha256,
      sixScores,
      fid,
      fMeta.magnitude_spec,
      fDigest,
      env.negative_n,
      env.negative_n,
      score,
    ),
  );
}

function runSwb5068(bridge, frozenDoc, evalDoc, evalMeta, liveSnap) {
  const prov = verifyCandidateProvenance(evalDoc, liveSnap);
  if (!prov.ok) return makeProvenanceRefusal("SWB5-068", evalMeta, prov);

  const hdrSha = frozenDoc.shared_assets.hdr_environment_sha256;
  const rigSha = frozenDoc.shared_assets.asymmetric_rig_glb_sha256;
  const cyclesPins = frozenDoc.engine_profiles.cycles.fixture_reference_pins;
  const fixtureNames = Object.keys(cyclesPins);
  if (fixtureNames.length !== 5) {
    throw new Error(`Expected 5 fixtures in frozen-envelope.json, got ${fixtureNames.length}`);
  }

  let positivePassed = 0;
  for (const fid of fixtureNames) {
    const fpin = cyclesPins[fid];
    const sample = parseSampleWire(fpin.rational_sample);
    const refArgs = {
      engine: "cycles",
      asset: rigSha,
      profile: "blender-5.3.0-cycles-webgl2-v5",
      fixture: `fixture:${fid}`,
      mask: `mask:${fid}`,
      clip: fpin.clip_id,
      snum: sample.num,
      sden: sample.den,
      cam: `cam:${fid}`,
      w: frozenDoc.resolution.width,
      h: frozenDoc.resolution.height,
      hdr: hdrSha,
      lights: `lights:${fid}`,
      ev: frozenDoc.color_pipeline.exposure_ev,
      primaries: frozenDoc.color_pipeline.working_primaries,
      transfer: frozenDoc.color_pipeline.transfer_function,
      tonemap: frozenDoc.color_pipeline.tonemapper,
    };
    // Verify canonical rational sample equivalence (e.g. 6/24 == 1/4, 0/1 == 0/24)
    const candArgs = {
      ...refArgs,
      snum: sample.num === 6 && sample.den === 24 ? 1 : sample.num * 2,
      sden: sample.num === 6 && sample.den === 24 ? 4 : sample.den * 2,
    };
    const res = callIdentityBridge(bridge, refArgs, candArgs);
    if (!res.ok || res.verdict !== "passed") {
      throw new Error(`SWB5-068 positive pair failed for ${fid}: ${JSON.stringify(res)}`);
    }
    positivePassed++;
  }

  // All 14 single-field negative controls routed directly through v5_proofs::capture_identity_equal
  const base = {
    engine: "cycles",
    asset: rigSha,
    profile: "blender-5.3.0-cycles-webgl2-v5",
    fixture: "fixture:animated_asymmetric_rig",
    mask: "mask:rig_shade_roi",
    clip: "walk_cycle_01",
    snum: 6,
    sden: 24,
    cam: "cam:animated_asymmetric_rig",
    w: 960,
    h: 540,
    hdr: hdrSha,
    lights: "lights:animated_asymmetric_rig",
    ev: 0.0,
    primaries: "srgb_rec709",
    transfer: "srgb_oetf",
    tonemap: "Neutral",
  };
  const mutations = [
    ["scene_asset_digest", { ...base, asset: "sha256:mutated-asset" }],
    ["renderer_profile_digest", { ...base, profile: "blender-5.3.0-eevee-webgl2-v5" }],
    ["fixture_digest", { ...base, fixture: "fixture:other" }],
    ["mask_digest", { ...base, mask: "mask:other" }],
    ["clip_id", { ...base, clip: "idle_01" }],
    ["rational_sample", { ...base, snum: 12, sden: 24 }],
    ["camera_transform", { ...base, cam: "cam:mutated" }],
    ["resolution", { ...base, w: 1280, h: 720 }],
    ["hdr_env_digest", { ...base, hdr: "sha256:mutated-hdr" }],
    ["lighting_setup_digest", { ...base, lights: "lights:mutated" }],
    ["exposure_ev", { ...base, ev: 0.333333 }],
    ["output_primaries", { ...base, primaries: "display_p3" }],
    ["transfer_function", { ...base, transfer: "linear" }],
    ["tonemapper", { ...base, tonemap: "AgX" }],
  ];
  const refusedFields = [];
  for (const [expectedField, mutArgs] of mutations) {
    const res = callIdentityBridge(bridge, base, mutArgs);
    if (res.ok || res.error_kind !== "IdentityMismatch" || res.field !== expectedField) {
      throw new Error(
        `SWB5-068 negative control failed for ${expectedField}: ${JSON.stringify(res)}`,
      );
    }
    refusedFields.push(expectedField);
  }

  const liveGate = evalDoc?.live_identity_gating;
  const obsList = liveGate?.observations || [];
  const allIndependent =
    liveGate?.independent_observation_verified === true &&
    obsList.length === 10 &&
    obsList.every(
      (o) =>
        o.ref_source &&
        o.cand_source &&
        o.ref_source !== o.cand_source &&
        o.ref_source.startsWith("blender_5_3_0_") &&
        o.cand_source === "jenevelle_v5_webgl2_candidate" &&
        o.verdict === "passed",
    );
  if (
    !liveGate ||
    !allIndependent ||
    liveGate.positive_pairs_admitted !== 10 ||
    liveGate.negative_tonemapper_mismatches_refused !== 10 ||
    liveGate.live_degraded_identity_refusals !== 6
  ) {
    throw new Error("SWB5-068 live independent Blender-vs-WebGL2 identity gating artifact incomplete");
  }

  return {
    requirement: "SWB5-068",
    verdict: "passed",
    tier: "L0",
    exitCode: 0,
    details: {
      kernel: "hoskinson/jenevelle/v5_proofs::capture_identity_equal",
      production_call_site: "libs/jenevelle/v5_lookdev/calibration_schema.mbt:615",
      independent_observation_verified: true,
      positive_pairs_admitted: positivePassed,
      negative_14field_refusals: refusedFields.length,
      live_candidate_identity_pairs_admitted: liveGate.positive_pairs_admitted,
      live_candidate_mismatches_refused: liveGate.negative_tonemapper_mismatches_refused,
      live_degraded_identity_refusals: liveGate.live_degraded_identity_refusals,
      refused_fields: refusedFields,
    },
    line: `verdict=passed tier=L0 requirement=SWB5-068 owner=N06 positive_pairs=${positivePassed} negative_14field_refusals=${refusedFields.length} live_independent_admitted=${liveGate.positive_pairs_admitted} live_degraded_refusals=${liveGate.live_degraded_identity_refusals} kernel=v5_proofs::capture_identity_equal`,
  };
}

function runSwb5069(bridge, frozenDoc, evalDoc, frozenSha, evalMeta, liveSnap) {
  if (frozenSha !== EXPECTED_FROZEN_ENVELOPE_SHA256) {
    throw new Error(
      `SWB5-069 immutable frozen-envelope.json SHA-256 mismatch: expected ${EXPECTED_FROZEN_ENVELOPE_SHA256}, got ${frozenSha}`,
    );
  }
  // V5-R3-C01 + V5-R4-H01: Strictly enforce clean live git working tree, exact live commit/tree,
  // clean evaluation, bridge SHA-256, and evidence gate!
  const prov = verifyCandidateProvenance(evalDoc, liveSnap);
  if (!prov.ok) return makeProvenanceRefusal("SWB5-069", evalMeta, prov);

  if (
    frozenDoc.reference_toolchains?.blender_cycles_threads !== 1 ||
    frozenDoc.reference_toolchains?.blender_cycles_use_light_tree !== false ||
    frozenDoc.reference_toolchains?.blender_procedural_meshes_deterministic !== true
  ) {
    throw new Error(
      "SWB5-069 frozen-envelope.json missing deterministic single-threaded Cycles + mesh.from_pydata toolchain pins",
    );
  }

  // Run inline provenance negative controls (stale tree, commit mismatch, dirty eval, bridge mismatch, evidence gate, expected env)
  const provSelfTests = runProvenanceSelfTests(liveSnap);

  if (
    evalDoc.frozen_envelope_ref?.sha256_before !== EXPECTED_FROZEN_ENVELOPE_SHA256 ||
    evalDoc.frozen_envelope_ref?.sha256_after !== EXPECTED_FROZEN_ENVELOPE_SHA256 ||
    evalDoc.frozen_envelope_ref?.immutable_verified !== true
  ) {
    throw new Error("SWB5-069 candidate evaluation did not verify immutable frozen-envelope.json");
  }
  const rt = evalDoc.integrated_candidate_runtime;
  if (
    !rt?.runtime_clean ||
    rt.csp_violations !== 0 ||
    rt.console_errors !== 0 ||
    rt.page_errors !== 0 ||
    rt.pre_import_deferred_requests !== 0
  ) {
    throw new Error("SWB5-069 live integrated candidate browser runtime was not clean");
  }
  const rc4 = evalDoc.rc4_round_trip_swb5_071;
  if (
    !rc4 ||
    rc4.verdict !== "passed" ||
    rc4.frames_verified !== 4 ||
    !rc4.v4_publish_negative_controls_ok ||
    !rc4.v5_lookdev_negative_controls_ok
  ) {
    throw new Error("SWB5-069 held RC4 round-trip preservation check not passed in candidate evaluation");
  }

  // V5-R1-H04: Verify 10/10 observed B0 linear, canonical RGB8 display pixel, and deterministic PNG pins BEFORE scoring!
  const pinSummary = evalDoc.blender_b0_pin_summary;
  if (
    !pinSummary ||
    pinSummary.linear_exact_matches !== "10/10" ||
    pinSummary.display_rgb8_exact_matches !== "10/10" ||
    pinSummary.display_png_exact_matches !== "10/10" ||
    pinSummary.all_10_references_verified_before_scoring !== true ||
    pinSummary.observed_hashes_passed_to_scorer !== true ||
    pinSummary.display_reference_mismatch_negative_control?.refused_as_expected !== true
  ) {
    throw new Error("SWB5-069 V5-R1-H04 observed B0 reference pin summary not verified 10/10");
  }

  const auditMap = evalDoc.blender_b0_digest_audit || {};
  for (const eng of ["cycles", "eevee"]) {
    const frozenPins = frozenDoc.engine_profiles[eng].fixture_reference_pins;
    for (const [fid, fpin] of Object.entries(frozenPins)) {
      const a = auditMap[`${fid}_${eng}`];
      if (!a) throw new Error(`SWB5-069 missing blender_b0_digest_audit entry for ${fid}_${eng}`);
      const pinRes = verifyObservedB0Pin(
        fid,
        eng,
        a.regenerated_linear_sha256,
        a.regenerated_display_rgb8_sha256,
        a.regenerated_png_sha256,
        fpin.B0,
      );
      if (!pinRes.ok) {
        throw new Error(`SWB5-069 observed B0 reference pin failed for ${fid}_${eng}: ${JSON.stringify(pinRes)}`);
      }
    }
  }

  // Inline V5-R1-H04 negative control: mutate 1 hex char of observed display_rgb8_sha256 -> MUST refuse!
  const sampleB0Pin = frozenDoc.engine_profiles.cycles.fixture_reference_pins.macbeth_chart.B0;
  const mutatedRgbSha =
    (sampleB0Pin.display_rgb8_sha256[0] === "0" ? "1" : "0") +
    sampleB0Pin.display_rgb8_sha256.slice(1);
  const inlineNegRef = verifyObservedB0Pin(
    "macbeth_chart",
    "cycles",
    sampleB0Pin.linear_sha256,
    mutatedRgbSha,
    sampleB0Pin.display_png_sha256,
    sampleB0Pin,
  );
  if (
    inlineNegRef.ok !== false ||
    inlineNegRef.error_kind !== "ReferenceDigestMismatch" ||
    !inlineNegRef.mismatch_fields.includes("display_rgb8_sha256")
  ) {
    throw new Error(`SWB5-069 inline display-reference mismatch negative control failed: ${JSON.stringify(inlineNegRef)}`);
  }

  let totalPassed = 0;
  let totalChecked = 0;
  let degradedRejected = 0;
  let degradedTotal = 0;
  const perEngine = {};

  for (const eng of ["cycles", "eevee"]) {
    const frozenProf = frozenDoc.engine_profiles[eng];
    const evalProf = evalDoc.engine_evaluations?.[eng];
    if (!evalProf || evalProf.evaluations?.length !== 36) {
      throw new Error(`SWB5-069 missing 36 candidate evaluations for ${eng}`);
    }
    let engPassed = 0;
    for (const env of frozenProf.envelopes) {
      const rec = evalProf.evaluations.find(
        (e) => e.fixture === env.fixture && e.roi_id === env.roi_id && e.metric === env.metric,
      );
      if (!rec) {
        throw new Error(`SWB5-069 missing candidate score for ${eng}/${env.fixture}/${env.roi_id}/${env.metric}`);
      }
      const replayed = replayScoreAgainstFrozen(bridge, frozenProf, env, rec.candidate_score, {
        linSha: rec.observed_b0_linear_sha256,
        dispRgbSha: rec.observed_b0_display_rgb8_sha256,
        pngSha: rec.observed_b0_display_png_sha256,
      });
      if (!replayed.ok || replayed.evaluation.verdict !== "passed") {
        throw new Error(
          `SWB5-069 candidate score FAILED frozen threshold on ${eng}/${env.fixture}/${env.roi_id}/${env.metric}: score=${rec.candidate_score} threshold=${env.threshold}`,
        );
      }
      engPassed++;
      totalPassed++;
      totalChecked++;
    }

    const degList = evalProf.degraded_negative_controls || [];
    if (degList.length !== 5) {
      throw new Error(`SWB5-069 expected 5 live degraded negative controls for ${eng}, got ${degList.length}`);
    }
    let engDegRej = 0;
    for (const ctrl of degList) {
      const env = frozenProf.envelopes.find(
        (e) => e.fixture === ctrl.fixture && e.roi_id === ctrl.roi_id && e.metric === ctrl.metric,
      );
      const a = auditMap[`${ctrl.fixture}_${eng}`];
      const replayedDeg = replayScoreAgainstFrozen(bridge, frozenProf, env, ctrl.degraded_score, {
        linSha: a.regenerated_linear_sha256,
        dispRgbSha: a.regenerated_display_rgb8_sha256,
        pngSha: a.regenerated_png_sha256,
      });
      if (!replayedDeg.ok || replayedDeg.evaluation.verdict !== "failed") {
        throw new Error(
          `SWB5-069 live degraded negative control FALSE-PASSED on ${eng}/${ctrl.control_id}: ${JSON.stringify(replayedDeg)}`,
        );
      }
      engDegRej++;
      degradedRejected++;
      degradedTotal++;
    }
    perEngine[eng] = {
      passed: engPassed,
      total: frozenProf.envelopes.length,
      degraded_rejected: engDegRej,
      degraded_total: degList.length,
    };
  }

  return {
    requirement: "SWB5-069",
    verdict: "passed",
    tier: "L0",
    exitCode: 0,
    details: {
      eval_path: evalMeta.evalPath,
      eval_source: evalMeta.source,
      candidate_commit: prov.eval_commit,
      candidate_tree: prov.eval_tree,
      bridge_sha256: prov.eval_bridge_sha256,
      provenance_self_tests: provSelfTests,
      frozen_envelope_immutable_sha256: frozenSha,
      b0_linear_exact_matches: pinSummary.linear_exact_matches,
      b0_display_rgb8_exact_matches: pinSummary.display_rgb8_exact_matches,
      b0_display_png_exact_matches: pinSummary.display_png_exact_matches,
      display_reference_mismatch_negative_control_refused: true,
      rc4_round_trip_preserved: true,
      browser_version: rt.browser_version,
      csp_violations: rt.csp_violations,
      console_errors: rt.console_errors,
      page_errors: rt.page_errors,
      total_candidate_checks_passed: `${totalPassed}/${totalChecked}`,
      cycles_passed: `${perEngine.cycles.passed}/${perEngine.cycles.total}`,
      eevee_passed: `${perEngine.eevee.passed}/${perEngine.eevee.total}`,
      live_degraded_negative_controls_rejected: `${degradedRejected}/${degradedTotal}`,
      candidate_fixture_pins: evalDoc.candidate_fixture_pins,
    },
    line: `verdict=passed tier=L0 requirement=SWB5-069 owner=N06 tree=${prov.eval_tree.slice(0, 12)} bridge=${prov.eval_bridge_sha256.slice(0, 12)} b0_linear=10/10 b0_display_rgb8=10/10 b0_display_png=10/10 cycles_passed=${perEngine.cycles.passed}/${perEngine.cycles.total} eevee_passed=${perEngine.eevee.passed}/${perEngine.eevee.total} degraded_rejected=${degradedRejected}/${degradedTotal} csp_violations=0 frozen_envelope_immutable=true`,
  };
}

function runSwb5070(bridge, frozenDoc, procDoc) {
  if (frozenDoc.candidate_contamination !== false) {
    throw new Error("frozen-envelope.json reports candidate_contamination !== false");
  }
  if (frozenDoc.frozen_before_candidate_comparison !== true) {
    throw new Error("frozen-envelope.json was not frozen before candidate comparison");
  }
  if (
    frozenDoc.reference_toolchains?.blender_cycles_threads !== 1 ||
    frozenDoc.reference_toolchains?.blender_cycles_use_light_tree !== false ||
    frozenDoc.reference_toolchains?.blender_procedural_meshes_deterministic !== true
  ) {
    throw new Error(
      "frozen-envelope.json missing deterministic single-threaded Cycles + mesh.from_pydata toolchain pins",
    );
  }

  // Verify SPEC-R2-M01 zero-unmapped-ROI invariant against calibration-procedure.json
  const faultCoverage = new Map();
  for (const f of procDoc.pinned_single_fault_catalog) {
    for (const t of f.target_rois) {
      for (const m of t.covered_metrics) {
        const key = `${t.fixture_id}::${t.roi_id}::${m}`;
        if (!faultCoverage.has(key)) faultCoverage.set(key, []);
        faultCoverage.get(key).push(f.fault_id);
      }
    }
  }
  let unmappedRois = 0;
  for (const fix of procDoc.fixtures) {
    for (const roi of fix.required_rois) {
      for (const m of roi.metrics) {
        const key = `${fix.fixture_id}::${roi.roi_id}::${m}`;
        if (!faultCoverage.has(key) || faultCoverage.get(key).length === 0) unmappedRois++;
      }
    }
  }
  if (unmappedRois !== 0) {
    throw new Error(`SPEC-R2-M01 violation: ${unmappedRois} unmapped ROI/metric targets`);
  }

  let totalReplayed = 0;
  let cleanReferencePasses = 0;
  let faultDetections = 0;
  let falsePasses = 0;
  const distinctFaultsTriggered = new Set();
  const perEngine = {};

  for (const eng of ["cycles", "eevee"]) {
    const prof = frozenDoc.engine_profiles[eng];
    if (!prof || prof.total_envelopes !== 36 || prof.unknown_count !== 0 || prof.verdict !== "passed") {
      throw new Error(`Engine profile ${eng} is not 36/36 separating passed`);
    }
    let engPass = 0;
    for (const env of prof.envelopes) {
      const fpin = prof.fixture_reference_pins[env.fixture];
      const sample = parseSampleWire(env.rational_sample);
      const isLinear = env.domain === "pre_tonemap_scene_linear_rgb";
      const sixScores = [
        env.six_pair_scores["T0/T1"],
        env.six_pair_scores["B0/B1"],
        env.six_pair_scores["T0/B0"],
        env.six_pair_scores["T0/B1"],
        env.six_pair_scores["T1/B0"],
        env.six_pair_scores["T1/B1"],
      ];
      if (!env.mapped_fault_ids || env.mapped_fault_ids.length === 0) {
        throw new Error(`Envelope ${eng}/${env.fixture}/${env.roi_id}/${env.metric} has no mapped fault`);
      }
      const fid = env.mapped_fault_ids[0];
      const fMeta = fpin.faults[fid];
      if (!fMeta) throw new Error(`Missing fault pin ${fid} for ${env.fixture}`);
      const fDigest = isLinear ? fMeta.fault_linear_sha256 : fMeta.fault_display_png_sha256;

      // 1. Re-seal envelope through compiled MoonBit and assert exact match + strict P < N
      const reseal = JSON.parse(
        bridge.js_seal_envelope_json(
          prof.profile_id,
          eng,
          prof.backend,
          env.fixture,
          env.roi_id,
          env.mask_digest,
          sample.num,
          sample.den,
          env.metric,
          fpin.T0.linear_sha256,
          fpin.T0.display_png_sha256,
          fpin.T1.linear_sha256,
          fpin.T1.display_png_sha256,
          fpin.B0.linear_sha256,
          fpin.B0.display_png_sha256,
          fpin.B1.linear_sha256,
          fpin.B1.display_png_sha256,
          sixScores,
          [fid],
          [fMeta.magnitude_spec],
          [fDigest],
          [env.negative_n],
          [env.negative_n],
        ),
      );
      if (!reseal.ok || reseal.envelope.verdict !== "passed") {
        throw new Error(`Reseal failed for ${eng}/${env.fixture}/${env.roi_id}/${env.metric}: ${JSON.stringify(reseal)}`);
      }
      if (!(reseal.envelope.positive_p < reseal.envelope.negative_n)) {
        throw new Error(`Strict P < N violated on ${eng}/${env.fixture}/${env.roi_id}/${env.metric}`);
      }
      if (Math.abs(reseal.envelope.threshold - env.threshold) > 1e-12) {
        throw new Error(`Threshold drift on ${eng}/${env.fixture}/${env.roi_id}/${env.metric}`);
      }

      // 2. Replay clean reference bound (P) -> must PASS
      const cleanEval = replayScoreAgainstFrozen(bridge, prof, env, env.positive_p);
      if (!cleanEval.ok || cleanEval.evaluation.verdict !== "passed") {
        throw new Error(`Clean reference replay failed for ${eng}/${env.roi_id}/${env.metric}: ${JSON.stringify(cleanEval)}`);
      }
      cleanReferencePasses++;

      // 3. Replay declared T0 single fault (N) -> MUST FAIL (0 false passes!)
      const faultEval = replayScoreAgainstFrozen(bridge, prof, env, env.negative_n);
      if (!faultEval.ok || faultEval.evaluation.verdict !== "failed") {
        falsePasses++;
        throw new Error(`Declared fault false-passed on ${eng}/${env.roi_id}/${env.metric}: ${JSON.stringify(faultEval)}`);
      }
      faultDetections++;
      distinctFaultsTriggered.add(fid);
      totalReplayed++;
      engPass++;
    }
    perEngine[eng] = { total: prof.total_envelopes, separating_passed: engPass };
  }

  if (distinctFaultsTriggered.size !== 9) {
    throw new Error(`Expected all 9 distinct single faults triggered, got ${distinctFaultsTriggered.size}`);
  }

  // Negative controls inside compiled MoonBit:
  const firstEnv = frozenDoc.engine_profiles.cycles.envelopes[0];
  const firstPin = frozenDoc.engine_profiles.cycles.fixture_reference_pins[firstEnv.fixture];
  const firstFault = firstPin.faults[firstEnv.mapped_fault_ids[0]];
  const negMissingCross = JSON.parse(
    bridge.js_seal_envelope_json(
      "neg-missing-cross",
      "cycles",
      "webgl2",
      firstEnv.fixture,
      firstEnv.roi_id,
      firstEnv.mask_digest,
      0,
      1,
      firstEnv.metric,
      firstPin.T0.linear_sha256,
      firstPin.T0.display_png_sha256,
      firstPin.T1.linear_sha256,
      firstPin.T1.display_png_sha256,
      firstPin.B0.linear_sha256,
      firstPin.B0.display_png_sha256,
      firstPin.B1.linear_sha256,
      firstPin.B1.display_png_sha256,
      [0.0, 0.001, 0.004, 0.004, 0.004],
      [firstEnv.mapped_fault_ids[0]],
      [firstFault.magnitude_spec],
      [firstFault.fault_linear_sha256],
      [firstEnv.negative_n],
      [firstEnv.negative_n],
    ),
  );
  if (negMissingCross.ok || negMissingCross.error_kind !== "MissingPositivePair") {
    throw new Error(`MissingPositivePair control failed: ${JSON.stringify(negMissingCross)}`);
  }

  const negContamPos = JSON.parse(
    bridge.js_replay_candidate_contamination_json(
      "cycles",
      "macbeth_chart",
      "macbeth_neutral_patches",
      firstEnv.mask_digest,
      "mean_linear_rgb_err",
      true,
    ),
  );
  const negContamFault = JSON.parse(
    bridge.js_replay_candidate_contamination_json(
      "eevee",
      "macbeth_chart",
      "macbeth_neutral_patches",
      firstEnv.mask_digest,
      "mean_linear_rgb_err",
      false,
    ),
  );
  if (
    negContamPos.ok ||
    negContamPos.error_kind !== "CandidateContamination" ||
    negContamFault.ok ||
    negContamFault.error_kind !== "CandidateContamination"
  ) {
    throw new Error(
      `CandidateContamination control failed: pos=${JSON.stringify(negContamPos)} fault=${JSON.stringify(negContamFault)}`,
    );
  }

  const negNoopFault = JSON.parse(
    bridge.js_seal_envelope_json(
      "neg-noop-fault",
      "cycles",
      "webgl2",
      firstEnv.fixture,
      firstEnv.roi_id,
      firstEnv.mask_digest,
      0,
      1,
      firstEnv.metric,
      firstPin.T0.linear_sha256,
      firstPin.T0.display_png_sha256,
      firstPin.T1.linear_sha256,
      firstPin.T1.display_png_sha256,
      firstPin.B0.linear_sha256,
      firstPin.B0.display_png_sha256,
      firstPin.B1.linear_sha256,
      firstPin.B1.display_png_sha256,
      [0.0, 0.001, 0.004, 0.004, 0.004, 0.004],
      [firstEnv.mapped_fault_ids[0]],
      [firstFault.magnitude_spec],
      [firstPin.T0.linear_sha256],
      [firstEnv.negative_n],
      [firstEnv.negative_n],
    ),
  );
  if (negNoopFault.ok || negNoopFault.error_kind !== "InvalidFaultControl") {
    throw new Error(`Unmutated fault digest control failed: ${JSON.stringify(negNoopFault)}`);
  }

  const negOverlap = JSON.parse(
    bridge.js_evaluate_envelope_score_json(
      "neg-nonseparating",
      "cycles",
      "webgl2",
      firstEnv.fixture,
      firstEnv.roi_id,
      firstEnv.mask_digest,
      0,
      1,
      firstEnv.metric,
      firstPin.T0.linear_sha256,
      firstPin.T0.display_png_sha256,
      firstPin.T1.linear_sha256,
      firstPin.T1.display_png_sha256,
      firstPin.B0.linear_sha256,
      firstPin.B0.display_png_sha256,
      firstPin.B1.linear_sha256,
      firstPin.B1.display_png_sha256,
      [0.0, 0.001, 0.05, 0.05, 0.05, 0.05],
      firstEnv.mapped_fault_ids[0],
      firstFault.magnitude_spec,
      firstFault.fault_linear_sha256,
      0.04,
      0.05,
      0.0,
    ),
  );
  if (
    !negOverlap.ok ||
    negOverlap.envelope.verdict !== "unknown" ||
    negOverlap.envelope.threshold !== null ||
    negOverlap.envelope.blocks_qualification !== true ||
    negOverlap.evaluation.verdict !== "unknown"
  ) {
    throw new Error(`Non-separating P>=N unknown guard failed: ${JSON.stringify(negOverlap)}`);
  }

  return {
    requirement: "SWB5-070",
    verdict: "passed",
    tier: "L0",
    exitCode: 0,
    details: {
      total_envelopes_replayed: totalReplayed,
      cycles_envelopes: `${perEngine.cycles.separating_passed}/${perEngine.cycles.total}`,
      eevee_envelopes: `${perEngine.eevee.separating_passed}/${perEngine.eevee.total}`,
      clean_reference_passes: cleanReferencePasses,
      fault_detections: faultDetections,
      distinct_pinned_faults_verified: distinctFaultsTriggered.size,
      false_passes: falsePasses,
      unmapped_rois: unmappedRois,
      negative_controls: {
        omitted_cross_renderer_pair: "passed",
        candidate_contamination_positive_pair: "passed",
        candidate_contamination_fault_control: "passed",
        unmutated_fault_digest: "passed",
        nonseparating_p_ge_n_unknown_guard: "passed",
      },
    },
    line: `verdict=passed tier=L0 requirement=SWB5-070 owner=N06 cycles_envelopes=${perEngine.cycles.separating_passed}/${perEngine.cycles.total} eevee_envelopes=${perEngine.eevee.separating_passed}/${perEngine.eevee.total} faults_detected=${faultDetections}/${totalReplayed} distinct_faults=${distinctFaultsTriggered.size} false_passes=${falsePasses} unmapped_rois=${unmappedRois}`,
  };
}

function runSwb5071(bridge, frozenDoc, evalDoc, evalMeta, liveSnap) {
  const prov = verifyCandidateProvenance(evalDoc, liveSnap);
  if (!prov.ok) return makeProvenanceRefusal("SWB5-071", evalMeta, prov);

  const rigSha = frozenDoc.shared_assets.asymmetric_rig_glb_sha256;
  const rc4 = evalDoc?.rc4_round_trip_swb5_071;
  if (!rc4 || rc4.verdict !== "passed" || rc4.frames_verified !== 4) {
    throw new Error("SWB5-071 missing passed 4-frame live RC4 round-trip record in candidate-evaluation.json");
  }
  if (rc4.glb_sha256 !== rigSha || rc4.clip_id !== "walk_cycle_01") {
    throw new Error(`SWB5-071 RC4 GLB/clip mismatch: glb=${rc4.glb_sha256} clip=${rc4.clip_id}`);
  }
  if (!rc4.v4_publish_negative_controls_ok || !rc4.v5_lookdev_negative_controls_ok) {
    throw new Error("SWB5-071 RC4 negative control flags not passed");
  }

  const expectedSamples = ["0/24", "6/24", "12/24", "18/24"];
  let maxJointPos = 0.0;
  let minIou = 1.0;

  for (const sWire of expectedSamples) {
    const fr = (rc4.frame_results || []).find((x) => x.rational_sample === sWire);
    if (!fr) throw new Error(`SWB5-071 missing measured RC4 rational sample ${sWire}`);
    const s = parseSampleWire(sWire);
    const replayed = JSON.parse(
      bridge.js_verify_rc4_round_trip_json(
        rc4.scene_revision,
        rc4.scene_revision,
        rc4.clip_id,
        rc4.clip_id,
        rigSha,
        rc4.glb_sha256,
        s.num,
        s.den,
        fr.max_joint_pos_err_m,
        fr.max_joint_rot_err_rad,
        fr.silhouette_iou,
        fr.silhouette_chamfer_px,
        fr.silhouette_bbox_delta_px,
        true,
      ),
    );
    if (!replayed.ok || replayed.verdict !== "passed") {
      throw new Error(`SWB5-071 MoonBit replay failed on sample ${sWire}: ${JSON.stringify(replayed)}`);
    }
    maxJointPos = Math.max(maxJointPos, fr.max_joint_pos_err_m);
    minIou = Math.min(minIou, fr.silhouette_iou);
  }

  // Replay all 4 RC4 negative controls through compiled MoonBit
  const f0 = rc4.frame_results[0];
  const negRev = JSON.parse(
    bridge.js_verify_rc4_round_trip_json(
      2, 1, "walk_cycle_01", "walk_cycle_01", rigSha, rigSha,
      0, 24, f0.max_joint_pos_err_m, f0.max_joint_rot_err_rad, f0.silhouette_iou, f0.silhouette_chamfer_px, f0.silhouette_bbox_delta_px, true,
    ),
  );
  const negClip = JSON.parse(
    bridge.js_verify_rc4_round_trip_json(
      1, 1, "wrong_clip", "walk_cycle_01", rigSha, rigSha,
      0, 24, f0.max_joint_pos_err_m, f0.max_joint_rot_err_rad, f0.silhouette_iou, f0.silhouette_chamfer_px, f0.silhouette_bbox_delta_px, true,
    ),
  );
  const negDigest = JSON.parse(
    bridge.js_verify_rc4_round_trip_json(
      1, 1, "walk_cycle_01", "walk_cycle_01", "0".repeat(64), rigSha,
      0, 24, f0.max_joint_pos_err_m, f0.max_joint_rot_err_rad, f0.silhouette_iou, f0.silhouette_chamfer_px, f0.silhouette_bbox_delta_px, true,
    ),
  );
  const negDrift = JSON.parse(
    bridge.js_verify_rc4_round_trip_json(
      1, 1, "walk_cycle_01", "walk_cycle_01", rigSha, rigSha,
      0, 24, 0.08, f0.max_joint_rot_err_rad, f0.silhouette_iou, f0.silhouette_chamfer_px, f0.silhouette_bbox_delta_px, true,
    ),
  );
  const negOk =
    !negRev.ok && negRev.field === "scene_revision" &&
    !negClip.ok && negClip.field === "clip_id" &&
    !negDigest.ok && negDigest.field === "artifact_digest" &&
    negDrift.ok && negDrift.verdict === "failed";
  if (!negOk) {
    throw new Error("SWB5-071 RC4 negative controls failed replay");
  }

  return {
    requirement: "SWB5-071",
    verdict: "passed",
    tier: "L0",
    exitCode: 0,
    details: {
      blender_version: rc4.blender_version,
      browser: rc4.browser,
      glb_sha256: rc4.glb_sha256,
      clip_id: rc4.clip_id,
      frames_replayed: expectedSamples.length,
      max_joint_pos_err_m: maxJointPos,
      min_silhouette_iou: minIou,
      max_silhouette_chamfer_px: rc4.summary.max_silhouette_chamfer_px,
      max_bbox_delta_px: rc4.summary.max_bbox_delta_px,
      rc4_negative_controls_verified: 4,
    },
    line: `verdict=passed tier=L0 requirement=SWB5-071 owner=N06 frames=4 max_joint_pos_err_m=${maxJointPos.toExponential(3)} min_silhouette_iou=${minIou.toFixed(4)} negative_controls=4`,
  };
}

async function main() {
  const parsed = parseCliArgs(process.argv.slice(2));
  if (!parsed.ok) {
    console.error(parsed.error);
    process.exit(parsed.exitCode);
  }
  const { reqId, jsonMode, selfTest, evalPath: cliEvalPath } = parsed;
  const liveSnap = getLiveCandidateSnapshot();

  if (selfTest) {
    const st = runProvenanceSelfTests(liveSnap);
    if (jsonMode) {
      console.log(JSON.stringify({ verdict: "passed", tier: "L0", self_test: st, live_snapshot: liveSnap }, null, 2));
    } else {
      console.log(
        `verdict=passed tier=L0 self_test=lookdev_provenance_gate owner=N06 positive=1 negative_refusals=${st.negative_controls_count} cli_flag_refusals=${st.cli_flag_refusals_count} real_dirty_git_repo_refused=true bridge=${liveSnap.liveBridgeSha?.slice(0, 12)}`,
      );
    }
    process.exit(0);
  }

  if (!reqId || !["SWB5-068", "SWB5-069", "SWB5-070", "SWB5-071"].includes(reqId)) {
    console.error(
      "Usage: run-lookdev-req.mjs [--req] SWB5-068|SWB5-069|SWB5-070|SWB5-071 [--eval-path PATH] [--json] | --self-test",
    );
    process.exit(64);
  }

  const frozenSha = sha256File(FROZEN_ENVELOPE_PATH);
  const frozenDoc = JSON.parse(fs.readFileSync(FROZEN_ENVELOPE_PATH, "utf8"));
  const procDoc = JSON.parse(fs.readFileSync(CALIBRATION_PROC_PATH, "utf8"));
  if (!fs.existsSync(PROFILE_AMEND_PATH)) {
    throw new Error(`Missing profile amendment at ${PROFILE_AMEND_PATH}`);
  }
  const evalMeta = resolveCandidateEvalPath(cliEvalPath);
  const evalDoc = fs.existsSync(evalMeta.evalPath)
    ? JSON.parse(fs.readFileSync(evalMeta.evalPath, "utf8"))
    : null;

  const bridgeJs = ensureCompiledBridge(DEFAULT_SCRATCH_DIR);
  const bridge = await import(pathToFileURL(bridgeJs).href);

  let outcome;
  if (reqId === "SWB5-068") outcome = runSwb5068(bridge, frozenDoc, evalDoc, evalMeta, liveSnap);
  else if (reqId === "SWB5-069") outcome = runSwb5069(bridge, frozenDoc, evalDoc, frozenSha, evalMeta, liveSnap);
  else if (reqId === "SWB5-070") outcome = runSwb5070(bridge, frozenDoc, procDoc);
  else outcome = runSwb5071(bridge, frozenDoc, evalDoc, evalMeta, liveSnap);

  if (jsonMode) {
    console.log(
      JSON.stringify(
        {
          ...outcome,
          git_head: liveSnap.liveCommit,
          git_tree: liveSnap.liveTree,
          working_tree_dirty: liveSnap.liveDirty,
          live_bridge_sha256: liveSnap.liveBridgeSha,
          eval_path: evalMeta.evalPath,
          eval_source: evalMeta.source,
          frozen_envelope_sha256: frozenSha,
          calibration_procedure_sha256: sha256File(CALIBRATION_PROC_PATH),
          profile_amendment_sha256: sha256File(PROFILE_AMEND_PATH),
          candidate_evaluation_sha256: fs.existsSync(evalMeta.evalPath)
            ? sha256File(evalMeta.evalPath)
            : null,
        },
        null,
        2,
      ),
    );
  } else {
    console.log(outcome.line);
  }
  process.exit(outcome.exitCode);
}

main().catch((err) => {
  console.error(`verdict=tool-error tier=L0 owner=N06 message=${err.message}`);
  process.exit(70);
});
