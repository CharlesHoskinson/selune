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
const EXPECTED_FROZEN_ENVELOPE_SHA256 =
  "ad68f3e6ae103850118a9dc32889cd7f3b341dad17071ed38762a4dba38c1a42";
const DEFAULT_SCRATCH_DIR =
  process.env.V5_LOOKDEV_SCRATCH || "/home/charl/.cache/ai-scratch/v5-r1-h04-n06/eval";

function parseCliArgs(argv) {
  let reqId = null;
  let jsonMode = false;
  for (let i = 0; i < argv.length; i += 1) {
    const a = argv[i];
    if (a === "--json") {
      jsonMode = true;
    } else if (a === "--req" && i + 1 < argv.length) {
      reqId = argv[++i];
    } else if (a.startsWith("--req=")) {
      reqId = a.slice("--req=".length);
    } else if (!a.startsWith("--") && !reqId) {
      reqId = a;
    }
  }
  return { reqId, jsonMode };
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

function runSwb5068(bridge, frozenDoc, evalDoc) {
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

function runSwb5069(bridge, frozenDoc, evalDoc, frozenSha) {
  if (frozenSha !== EXPECTED_FROZEN_ENVELOPE_SHA256) {
    throw new Error(
      `SWB5-069 immutable frozen-envelope.json SHA-256 mismatch: expected ${EXPECTED_FROZEN_ENVELOPE_SHA256}, got ${frozenSha}`,
    );
  }
  if (!evalDoc || evalDoc.schema !== "jenevelle-v5-lookdev-candidate-evaluation/1") {
    throw new Error("SWB5-069 missing valid candidate-evaluation.json");
  }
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
      frozen_envelope_immutable_sha256: frozenSha,
      b0_linear_exact_matches: pinSummary.linear_exact_matches,
      b0_display_rgb8_exact_matches: pinSummary.display_rgb8_exact_matches,
      b0_display_png_exact_matches: pinSummary.display_png_exact_matches,
      display_reference_mismatch_negative_control_refused: true,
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
    line: `verdict=passed tier=L0 requirement=SWB5-069 owner=N06 b0_linear=10/10 b0_display_rgb8=10/10 b0_display_png=10/10 cycles_passed=${perEngine.cycles.passed}/${perEngine.cycles.total} eevee_passed=${perEngine.eevee.passed}/${perEngine.eevee.total} degraded_rejected=${degradedRejected}/${degradedTotal} csp_violations=0 frozen_envelope_immutable=true`,
  };
}

function runSwb5070(bridge, frozenDoc, procDoc) {
  if (frozenDoc.candidate_contamination !== false) {
    throw new Error("frozen-envelope.json reports candidate_contamination !== false");
  }
  if (frozenDoc.frozen_before_candidate_comparison !== true) {
    throw new Error("frozen-envelope.json was not frozen before candidate comparison");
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

function runSwb5071(bridge, frozenDoc, evalDoc) {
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
  const { reqId, jsonMode } = parseCliArgs(process.argv.slice(2));
  if (!reqId || !["SWB5-068", "SWB5-069", "SWB5-070", "SWB5-071"].includes(reqId)) {
    console.error("Usage: run-lookdev-req.mjs [--req] SWB5-068|SWB5-069|SWB5-070|SWB5-071 [--json]");
    process.exit(64);
  }

  const frozenSha = sha256File(FROZEN_ENVELOPE_PATH);
  const frozenDoc = JSON.parse(fs.readFileSync(FROZEN_ENVELOPE_PATH, "utf8"));
  const procDoc = JSON.parse(fs.readFileSync(CALIBRATION_PROC_PATH, "utf8"));
  if (!fs.existsSync(PROFILE_AMEND_PATH)) {
    throw new Error(`Missing profile amendment at ${PROFILE_AMEND_PATH}`);
  }
  const evalDoc = fs.existsSync(CANDIDATE_EVAL_PATH)
    ? JSON.parse(fs.readFileSync(CANDIDATE_EVAL_PATH, "utf8"))
    : null;

  const bridgeJs = ensureCompiledBridge(DEFAULT_SCRATCH_DIR);
  const bridge = await import(pathToFileURL(bridgeJs).href);

  let outcome;
  if (reqId === "SWB5-068") outcome = runSwb5068(bridge, frozenDoc, evalDoc);
  else if (reqId === "SWB5-069") outcome = runSwb5069(bridge, frozenDoc, evalDoc, frozenSha);
  else if (reqId === "SWB5-070") outcome = runSwb5070(bridge, frozenDoc, procDoc);
  else outcome = runSwb5071(bridge, frozenDoc, evalDoc);

  if (jsonMode) {
    const git = getGitTreeInfo(INTEGRATION_ROOT);
    console.log(
      JSON.stringify(
        {
          ...outcome,
          git_head: git.commit,
          git_tree: git.tree,
          working_tree_dirty: git.dirty,
          frozen_envelope_sha256: frozenSha,
          calibration_procedure_sha256: sha256File(CALIBRATION_PROC_PATH),
          profile_amendment_sha256: sha256File(PROFILE_AMEND_PATH),
          candidate_evaluation_sha256: fs.existsSync(CANDIDATE_EVAL_PATH)
            ? sha256File(CANDIDATE_EVAL_PATH)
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
