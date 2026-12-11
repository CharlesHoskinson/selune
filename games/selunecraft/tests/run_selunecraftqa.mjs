#!/usr/bin/env node
/**
 * Master SeluneCraft QA Orchestrator (`run_selunecraftqa.mjs`)
 *
 * Executes all 9 required SeluneCraft QA suites in deterministic order (7 core
 * browser/mutant suites + golden scene parity + 59-GLB/site-assets audit), rejects
 * stale pre-existing child receipts, validates every child receipt schema & pass
 * status, verifies entry/exit git provenance across all 5 pinned inputs
 * (`games/selunecraft`, `site/play`, `libs/jenevelle`, `site/assets`,
 * `scripts/verify-web-v3.mjs`), computes deterministic canonical `receiptSelfSha256`,
 * and emits the canonical Warden `WD-SCQA-001` master receipt (`selunecraftqa.master.v1`):
 *   games/selunecraft/spec/receipts/selunecraftqa-latest.json
 *
 * Usage:
 *   node games/selunecraft/tests/run_selunecraftqa.mjs [options]
 *     --strict-clean              Require clean git tree at entry and exit + full release minima
 *     --out <path.json>           Canonical master receipt output path
 *     --artifacts-dir <dir>       Gitignored directory for per-suite receipts/panels
 *     --no-write-canonical        Do not write canonical receipt or children/*.json
 *     --only <a,b,...>            Run a subset of suites (forbidden with --strict-clean; marks ok=false)
 *     --duration-sec <N>          playtest_bot.mjs duration in seconds (default: 30; >=30 required)
 *     --frames <N>                verify-web-v3.mjs frame count (default: 600; >=600 required)
 *     --self-test                 Run fast deterministic validator self-tests (rejects stubs/spoofs)
 *     --help, -h                  Show usage
 */

import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { execFileSync, spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const REPO_ROOT = path.resolve(__dirname, "../../..");
const DEFAULT_CANONICAL_OUT = path.join(REPO_ROOT, "games/selunecraft/spec/receipts/selunecraftqa-latest.json");

export const REQUIRED_SUITES = Object.freeze([
  "verify_web_v3",
  "fault_suite_f1_f9",
  "kernel_bypass",
  "playtest_bot",
  "visual_world_suite",
  "block_biome_qa",
  "visual_world_mutants",
  "compare_golden_scenes",
  "glb_59_audit",
]);

const SUITE_SCRIPTS = Object.freeze({
  verify_web_v3: "scripts/verify-web-v3.mjs",
  fault_suite_f1_f9: "games/selunecraft/tests/live_harness/fault_suite.mjs",
  kernel_bypass: "games/selunecraft/tests/live_harness/test_kernel_bypass.mjs",
  playtest_bot: "games/selunecraft/tests/live_harness/playtest_bot.mjs",
  visual_world_suite: "games/selunecraft/tests/visual_world_suite.mjs",
  block_biome_qa: "games/selunecraft/tests/block_biome_qa_suite.mjs",
  visual_world_mutants: "games/selunecraft/tests/visual_world_mutants.mjs",
  compare_golden_scenes: "games/selunecraft/tests/compare_golden_scenes.mjs",
  glb_59_audit: "games/selunecraft/tests/glb_59_audit.mjs",
});

export const BROWSER_SUITES = Object.freeze([
  "verify_web_v3",
  "fault_suite_f1_f9",
  "kernel_bypass",
  "playtest_bot",
  "visual_world_suite",
  "block_biome_qa",
  "visual_world_mutants",
]);

export const CANONICAL_CHILD_RECEIPTS = Object.freeze({
  verify_web_v3: "games/selunecraft/spec/receipts/children/verify-web-v3.json",
  fault_suite_f1_f9: "games/selunecraft/spec/receipts/children/fault-suite.json",
  kernel_bypass: "games/selunecraft/spec/receipts/children/kernel-bypass.json",
  playtest_bot: "games/selunecraft/spec/receipts/children/playtest-bot.json",
  visual_world_suite: "games/selunecraft/spec/receipts/children/visual-world.json",
  block_biome_qa: "games/selunecraft/spec/receipts/children/block-biome.json",
  visual_world_mutants: "games/selunecraft/spec/receipts/children/visual-world-mutants.json",
  compare_golden_scenes: "games/selunecraft/spec/receipts/children/golden-parity.json",
  glb_59_audit: "games/selunecraft/spec/receipts/children/glb-59-audit.json",
});

const REQUIRED_VERIFY_GATES = Object.freeze([
  "SWB3-006",
  "SWB3-071",
  "SWB3-071b",
  "SWB3-072",
  "SWB3-070",
]);

const REQUIRED_FAULT_IDS = Object.freeze([
  "F1",
  "F2",
  "F3",
  "F4",
  "F5",
  "F6",
  "F7",
  "F8",
  "F9",
]);

const REQUIRED_EVAL_MUTANT_PREFIXES = Object.freeze([
  "M01_",
  "M02_",
  "M03_",
  "M04_",
  "M05_",
  "M06_",
  "M07_",
  "M08_",
  "M09_",
  "M10_",
]);

const REQUIRED_LIVE_MUTANT_GATES = Object.freeze({
  L01_: "SC3-VIS-001",
  L02_: "SC3-VIS-002",
  L03_: "SC3-VIS-006",
  L04_: "SC3-VIS-007",
  L05_: "SC3-VIS-009",
  L06_: "SC3-VIS-010",
});

const REQUIRED_LIVE_MUTANT_PREFIXES = Object.freeze(Object.keys(REQUIRED_LIVE_MUTANT_GATES));

const REQUIRED_KERNEL_PART1_CHECKS = Object.freeze([
  "export_parity_js_wasm_gc",
  "mc_nav_lock_policy_js_wasm_replay",
  "mc_audio_reduce_event_js_wasm_replay",
  "mc_audio_ost_cmd_strict_attempt_ownership",
  "mc_audio_sfx_single_queue_cap_and_drain",
]);

const REQUIRED_KERNEL_PART2_PROBES = Object.freeze([
  "control_0_unmutated_audio_ready",
  "bypass_neg_1_audio_reduce_event",
  "bypass_neg_2_audio_prompt_visible",
  "bypass_neg_3_nav_lock_policy",
  "bypass_neg_4_sfx_single_queue_admit",
  "bypass_neg_5_ost_strict_attempt_reject",
  "bypass_neg_6_cam_mouse_delta_epoch",
]);

const REQUIRED_KERNEL_PART3_CHECKS = Object.freeze([
  "sol_r3_01_v3_streaming_ost_and_4voice_headroom_cap",
  "sol_r3_02_immutable_decode_deadline",
  "sol_r3_03_standby_failure_preserves_active_deck",
  "sol_r1_04_cold_cache_shipped_js_real_clock_8ms_budget",
  "sol_r7_02_shipped_js_mid_chunk_slice_prefix_edit_reload_integrity",
]);

const STRICT_BROWSER_RESPONSE_SOURCE_SUITES = Object.freeze([
  "fault_suite_f1_f9",
  "playtest_bot",
]);

const EXPECTED_APP_BUNDLE_REL = "site/play/selunecraft_app_mbt.mjs";

const REQUIRED_VISUAL_GATE_IDS = Object.freeze([
  "SC3-VIS-001",
  "SC3-VIS-002",
  "SC3-VIS-003",
  "SC3-VIS-004",
  "SC3-VIS-005",
  "SC3-VIS-006",
  "SC3-VIS-007",
  "SC3-VIS-008",
  "SC3-VIS-009",
  "SC3-VIS-010",
]);

export function parseArgs(argv) {
  const opts = {
    strictClean: false,
    out: DEFAULT_CANONICAL_OUT,
    artifactsDir: null,
    noWriteCanonical: false,
    only: null,
    durationSec: 30,
    frames: 600,
    selfTest: false,
    help: false,
  };
  for (let i = 2; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--strict-clean") opts.strictClean = true;
    else if (a === "--no-write-canonical") opts.noWriteCanonical = true;
    else if (a === "--self-test") opts.selfTest = true;
    else if (a === "--out") {
      if (!argv[i + 1] || argv[i + 1].startsWith("--")) throw new Error("Missing value for --out");
      opts.out = path.resolve(argv[++i]);
    } else if (a.startsWith("--out=")) {
      opts.out = path.resolve(a.slice("--out=".length));
    } else if (a === "--artifacts-dir") {
      if (!argv[i + 1] || argv[i + 1].startsWith("--")) throw new Error("Missing value for --artifacts-dir");
      opts.artifactsDir = path.resolve(argv[++i]);
    } else if (a.startsWith("--artifacts-dir=")) {
      opts.artifactsDir = path.resolve(a.slice("--artifacts-dir=".length));
    } else if (a === "--only") {
      if (!argv[i + 1] || argv[i + 1].startsWith("--")) throw new Error("Missing value for --only");
      opts.only = argv[++i].split(",").map((s) => s.trim()).filter(Boolean);
    } else if (a.startsWith("--only=")) {
      opts.only = a.slice("--only=".length).split(",").map((s) => s.trim()).filter(Boolean);
    } else if (a === "--duration-sec") {
      if (!argv[i + 1]) throw new Error("Missing value for --duration-sec");
      opts.durationSec = Number(argv[++i]);
      if (!Number.isInteger(opts.durationSec) || opts.durationSec < 5) throw new Error("Invalid --duration-sec");
    } else if (a === "--frames") {
      if (!argv[i + 1]) throw new Error("Missing value for --frames");
      opts.frames = Number(argv[++i]);
      if (!Number.isInteger(opts.frames) || opts.frames < 60) throw new Error("Invalid --frames");
    } else if (a === "--help" || a === "-h") {
      opts.help = true;
    } else {
      throw new Error(`Unknown CLI flag: ${a}`);
    }
  }
  if (opts.only) {
    for (const s of opts.only) {
      if (!REQUIRED_SUITES.includes(s)) throw new Error(`Unknown suite in --only: ${s}`);
    }
  }
  // Enforce release workload minima under --strict-clean (Seat 2 finding: never allow short CI/canonical runs!)
  if (opts.strictClean) {
    if (opts.only) {
      throw new Error("--strict-clean forbids --only (all 9 suites are mandatory)");
    }
    if (opts.frames < 600) {
      throw new Error(`--strict-clean requires --frames >= 600 (got ${opts.frames})`);
    }
    if (opts.durationSec < 30) {
      throw new Error(`--strict-clean requires --duration-sec >= 30 (got ${opts.durationSec})`);
    }
  }
  if (!opts.artifactsDir) {
    const stamp = new Date().toISOString().replace(/[:.]/g, "-");
    opts.artifactsDir = path.join(REPO_ROOT, "target", "visual-qa", `selunecraftqa-${stamp}`);
  }
  return opts;
}

function sha256File(filePath) {
  return crypto.createHash("sha256").update(fs.readFileSync(filePath)).digest("hex");
}

function sha256String(str) {
  return crypto.createHash("sha256").update(str, "utf8").digest("hex");
}

/**
 * Deterministic recursively key-sorted compact JSON serializer matching
 * Warden `WD-SCQA-001` (`libs/warden/v032_scqa.mbt:write_canonical_wjson`) 1:1.
 */
export function canonicalJson(v, skipTopKey = null) {
  if (Array.isArray(v)) {
    return "[" + v.map((item) => canonicalJson(item, null)).join(",") + "]";
  }
  if (v && typeof v === "object") {
    const ks = Object.keys(v)
      .filter((k) => v[k] !== undefined && k !== skipTopKey)
      .sort();
    return "{" + ks.map((k) => JSON.stringify(k) + ":" + canonicalJson(v[k], null)).join(",") + "}";
  }
  return JSON.stringify(v);
}

export function computeReceiptSelfSha256(obj) {
  return sha256String(canonicalJson(obj, "receiptSelfSha256"));
}

function gitRun(args) {
  return execFileSync("git", ["-C", REPO_ROOT, ...args], { encoding: "utf8" }).trim();
}

function isHex40(s) {
  return /^[0-9a-f]{40}$/.test(s);
}

function isHex64(s) {
  return typeof s === "string" && /^[0-9a-f]{64}$/i.test(s);
}

function readGitSnapshot() {
  // Note: `games_selunecraft` stays the pure-git tree SHA (`HEAD:games/selunecraft`) at `gitHead`.
  // Warden `WD-SCQA-001` (`only_scqa_receipt_changed_in_games`) excludes the entire
  // `games/selunecraft/spec/receipts/` subtree (`selunecraftqa-latest.json` + `children/*.json`)
  // on Merkle-safe successor commits so committing the canonical master + 9 child receipts stays invariant.
  const gitHead = gitRun(["rev-parse", "HEAD"]).toLowerCase();
  const gitTree = gitRun(["rev-parse", "HEAD^{tree}"]).toLowerCase();
  const status = gitRun(["status", "--porcelain"]);
  const gamesTree = gitRun(["rev-parse", "HEAD:games/selunecraft"]).toLowerCase();
  const siteTree = gitRun(["rev-parse", "HEAD:site/play"]).toLowerCase();
  const jenevelleTree = gitRun(["rev-parse", "HEAD:libs/jenevelle"]).toLowerCase();
  const siteAssetsTree = gitRun(["rev-parse", "HEAD:site/assets"]).toLowerCase();
  const verifyScriptBlob = gitRun(["rev-parse", "HEAD:scripts/verify-web-v3.mjs"]).toLowerCase();
  const valid =
    isHex40(gitHead) &&
    isHex40(gitTree) &&
    isHex40(gamesTree) &&
    isHex40(siteTree) &&
    isHex40(jenevelleTree) &&
    isHex40(siteAssetsTree) &&
    isHex40(verifyScriptBlob);
  return {
    gitHead,
    gitTree,
    gitDirty: status.length > 0,
    subtreeHashes: {
      games_selunecraft: gamesTree,
      site_play: siteTree,
      libs_jenevelle: jenevelleTree,
      site_assets: siteAssetsTree,
      scripts_verify_web_v3: verifyScriptBlob,
    },
    valid,
  };
}

function readJsonSafe(filePath) {
  if (!filePath || !fs.existsSync(filePath)) return null;
  try {
    return JSON.parse(fs.readFileSync(filePath, "utf8"));
  } catch {
    return null;
  }
}

function runSuiteCommand(name, args, { env, timeoutMs = 420000 }) {
  const t0 = Date.now();
  const proc = spawnSync(process.execPath, args, {
    cwd: REPO_ROOT,
    env,
    encoding: "utf8",
    timeout: timeoutMs,
    maxBuffer: 16 * 1024 * 1024,
  });
  const durationMs = Date.now() - t0;
  return {
    name,
    exitCode: typeof proc.status === "number" ? proc.status : -1,
    signal: proc.signal || null,
    durationMs,
    stdoutTail: (proc.stdout || "").slice(-2000),
    stderrTail: (proc.stderr || "").slice(-2000),
  };
}

export function validateChildReceipt(name, recJson, opts = {}) {
  if (!recJson || typeof recJson !== "object") return { ok: false, reason: "missing_or_malformed_json" };

  let servedAppSha256 = null;
  let servedAppSha256Source = null;
  if (BROWSER_SUITES.includes(name)) {
    const rawSha = typeof recJson.servedAppSha256 === "string" ? recJson.servedAppSha256.toLowerCase() : null;
    if (!isHex64(rawSha)) {
      return { ok: false, servedAppSha256: null, reason: `${name}_missing_served_app_sha256` };
    }
    if (opts.expectedAppSha256 && rawSha !== String(opts.expectedAppSha256).toLowerCase()) {
      return { ok: false, servedAppSha256: rawSha, reason: `${name}_served_app_sha256_mismatch` };
    }
    servedAppSha256 = rawSha;
    if (typeof recJson.servedAppSha256Source === "string") {
      servedAppSha256Source = recJson.servedAppSha256Source;
    }
    if (opts.strictClean) {
      if (STRICT_BROWSER_RESPONSE_SOURCE_SUITES.includes(name)) {
        if (servedAppSha256Source !== "browser_response") {
          return {
            ok: false,
            servedAppSha256,
            servedAppSha256Source,
            reason: `${name}_strict_requires_browser_response_sha_source`,
          };
        }
      } else if (servedAppSha256Source === "http_fallback") {
        return {
          ok: false,
          servedAppSha256,
          servedAppSha256Source,
          reason: `${name}_strict_forbids_http_fallback_sha_source`,
        };
      }
    }
  }

  if (name === "verify_web_v3") {
    const gates = recJson.gates;
    const gateKeys = gates && typeof gates === "object" ? Object.keys(gates) : [];
    const hasRequiredGates = REQUIRED_VERIFY_GATES.every(
      (k) => Object.prototype.hasOwnProperty.call(gates || {}, k) && (gates[k] === true || gates[k]?.ok === true)
    );
    const allGatesOk =
      gateKeys.length > 0 &&
      hasRequiredGates &&
      Object.values(gates).every((g) => g === true || g?.ok === true);
    const swb70 = gates?.["SWB3-070"];
    const jsProfile = swb70?.profiles?.js;
    const wasmProfile = swb70?.profiles?.wasm_gc_abi_preview;
    const minFrames = Math.max(600, opts.frames ?? 600);
    const measuredFrames = jsProfile?.measuredFrames ?? recJson.frames;
    const framesOk = Number.isInteger(measuredFrames) && measuredFrames >= minFrames;
    const flavor = recJson.flavor ?? recJson.details?.["SWB3-070"]?.flavor;
    const flavorOk = flavor === "both" && jsProfile?.ok === true && wasmProfile?.ok === true;
    const totalJsAllocs = jsProfile?.totalJsAllocs ?? recJson.totalJsAllocs;
    const allocsOk = totalJsAllocs === 0;
    const ok = Boolean(recJson.ok === true && allGatesOk && framesOk && flavorOk && allocsOk);
    return { ok, servedAppSha256, reason: ok ? "ok" : "verify_web_v3_failed" };
  }

  if (name === "fault_suite_f1_f9") {
    const total = recJson.summary?.total ?? 0;
    const passed = recJson.summary?.passed ?? 0;
    const failed = recJson.summary?.failed ?? -1;
    const scenarios = recJson.scenarios;
    const all9Named =
      Boolean(scenarios && typeof scenarios === "object" && !Array.isArray(scenarios)) &&
      REQUIRED_FAULT_IDS.every((fid) => {
        const entry = scenarios[fid];
        if (!entry || typeof entry !== "object") return false;
        const idOk = entry.id === fid;
        const passOk = entry.status === "PASS" || entry.passed === true;
        return idOk && passOk;
      });
    const ok = Boolean(recJson.overallPassed === true && total >= 9 && passed === total && failed === 0 && all9Named);
    return { ok, servedAppSha256, servedAppSha256Source, reason: ok ? "ok" : "fault_suite_failed" };
  }

  if (name === "kernel_bypass") {
    const p1 = recJson.part1_adapter_replay;
    const p2 = recJson.part2_live_browser_bypass_negative;
    const p3 = recJson.part3_shipped_audio_adversarial;
    const c1 = Array.isArray(p1?.checks) ? p1.checks : [];
    const c2 = Array.isArray(p2?.probes) ? p2.probes : [];
    const c3 = Array.isArray(p3?.checks) ? p3.checks : [];
    const allChecks = [...c1, ...c2, ...c3];
    const partsOk = Boolean(p1?.passed === true && p2?.passed === true && p3?.passed === true);
    const nonEmptyParts = c1.length > 0 && c2.length > 0 && c3.length > 0;
    const allValidEntries = allChecks.every(
      (c) => c && typeof c === "object" && typeof c.name === "string" && c.name.trim().length > 0 && c.passed === true
    );
    const names1 = new Set(c1.map((c) => (typeof c?.name === "string" ? c.name.trim() : "")).filter(Boolean));
    const names2 = new Set(c2.map((c) => (typeof c?.name === "string" ? c.name.trim() : "")).filter(Boolean));
    const names3 = new Set(c3.map((c) => (typeof c?.name === "string" ? c.name.trim() : "")).filter(Boolean));
    const distinctAll = new Set([...names1, ...names2, ...names3]);
    const requiredIdsOk =
      REQUIRED_KERNEL_PART1_CHECKS.every((id) => names1.has(id)) &&
      REQUIRED_KERNEL_PART2_PROBES.every((id) => names2.has(id)) &&
      REQUIRED_KERNEL_PART3_CHECKS.every((id) => names3.has(id));
    const checksOk =
      allValidEntries &&
      distinctAll.size === allChecks.length &&
      distinctAll.size >= 20 &&
      requiredIdsOk;
    const ok = Boolean(recJson.passed === true && partsOk && nonEmptyParts && checksOk);
    return { ok, servedAppSha256, namedChecks: distinctAll.size, reason: ok ? "ok" : "kernel_bypass_failed" };
  }

  if (name === "playtest_bot") {
    const minDur = Math.max(30, opts.durationSec ?? 30);
    const durOk = typeof recJson.durationSec === "number" && recJson.durationSec >= minDur;
    const checks30Ok = recJson.thirtySecondChecksExecuted === true;
    const ok = Boolean(recJson.overallPassed === true && durOk && checks30Ok);
    return { ok, servedAppSha256, servedAppSha256Source, reason: ok ? "ok" : "playtest_bot_failed_or_short" };
  }

  if (name === "visual_world_suite") {
    const all10 =
      recJson.summary &&
      REQUIRED_VISUAL_GATE_IDS.every((gid) => recJson.summary[gid] === true);
    const ok = Boolean(recJson.ok === true && all10);
    return { ok, servedAppSha256, reason: ok ? "ok" : "visual_world_suite_failed" };
  }

  if (name === "block_biome_qa") {
    const blocksTested = Number.isInteger(recJson.blocksTested) ? recJson.blocksTested : 0;
    const biomesTested = Number.isInteger(recJson.biomesTested) ? recJson.biomesTested : 0;
    const ok = Boolean(recJson.ok === true && blocksTested === 31 && biomesTested === 5);
    return { ok, servedAppSha256, blocksTested, biomesTested, reason: ok ? "ok" : "block_biome_qa_failed" };
  }

  if (name === "visual_world_mutants") {
    const killedCount = Number.isInteger(recJson.killedCount) ? recJson.killedCount : 0;
    const totalMutants = Number.isInteger(recJson.totalMutants) ? recJson.totalMutants : 0;
    const liveMutantsKilled = Number.isInteger(recJson.liveMutantsKilled) ? recJson.liveMutantsKilled : 0;
    const liveMutantsTotal = Number.isInteger(recJson.liveMutantsTotal) ? recJson.liveMutantsTotal : 0;
    const evalMap = recJson.results && typeof recJson.results === "object" && !Array.isArray(recJson.results) ? recJson.results : {};
    const evalEntries = Object.entries(evalMap);
    const all10NamedEval = REQUIRED_EVAL_MUTANT_PREFIXES.every((prefix) =>
      evalEntries.some(([k, r]) => k.startsWith(prefix) && r && r.killed === true && typeof r.gate === "string" && r.gate.trim().length > 0)
    );
    const gateIdsKilled = new Set(
      Object.values(evalMap)
        .filter((r) => r && r.killed === true && typeof r.gate === "string")
        .map((r) => r.gate)
    );
    const all10GatesCovered = REQUIRED_VISUAL_GATE_IDS.every((gid) => gateIdsKilled.has(gid));

    const liveRaw = recJson.liveResults;
    const liveEntries =
      liveRaw && typeof liveRaw === "object" && !Array.isArray(liveRaw)
        ? Object.entries(liveRaw)
        : Array.isArray(liveRaw)
          ? liveRaw.map((r) => [String(r?.id || ""), r])
          : [];
    const all6LiveControls =
      liveEntries.length >= 6 &&
      Object.entries(REQUIRED_LIVE_MUTANT_GATES).every(([prefix, expectedGate]) =>
        liveEntries.some(
          ([k, r]) =>
            k.startsWith(prefix) &&
            r &&
            typeof r === "object" &&
            r.gate === expectedGate &&
            r.killed === true &&
            r.baselineOk === true &&
            r.mutatedFailed === true
        )
      ) &&
      liveEntries.every(([k, r]) => {
        if (
          !r ||
          typeof r !== "object" ||
          typeof r.gate !== "string" ||
          r.gate.trim().length === 0 ||
          r.killed !== true ||
          r.baselineOk !== true ||
          r.mutatedFailed !== true
        ) {
          return false;
        }
        const matchedPrefix = REQUIRED_LIVE_MUTANT_PREFIXES.find((p) => k.startsWith(p));
        return !matchedPrefix || r.gate === REQUIRED_LIVE_MUTANT_GATES[matchedPrefix];
      });

    const ok = Boolean(
      recJson.ok === true &&
      killedCount >= 10 &&
      killedCount === totalMutants &&
      all10NamedEval &&
      all10GatesCovered &&
      liveMutantsTotal >= 6 &&
      liveMutantsKilled === liveMutantsTotal &&
      all6LiveControls
    );
    return {
      ok,
      servedAppSha256,
      killedCount,
      totalMutants,
      liveMutantsKilled,
      liveMutantsTotal,
      reason: ok ? "ok" : "mutants_failed",
    };
  }

  if (name === "compare_golden_scenes") {
    const ok = Boolean(
      recJson.ok === true &&
      recJson.checks?.refShaMatches === true &&
      recJson.checks?.candidateReceiptShaMatchesOk === true
    );
    return { ok, reason: ok ? "ok" : "golden_parity_failed" };
  }

  if (name === "glb_59_audit") {
    const ok = Boolean(
      recJson.overall_status === "passed" &&
      recJson.passed_count === 59 &&
      recJson.failed_count === 0 &&
      recJson.mirror_drift_count === 0 &&
      recJson.site_assets?.ok === true
    );
    return { ok, reason: ok ? "ok" : "glb_59_audit_failed" };
  }
  return { ok: false, reason: "unknown_suite" };
}

export function buildMasterReceipt({
  entrySnap,
  exitSnap,
  strictClean,
  suitesMap,
  blocksTested,
  biomesTested,
  mutantsKilled,
  liveMutantsKilled,
  orchestratorSha256,
  expectedAppSha256,
  artifactsDir,
  workload,
}) {
  const provenanceMatch = Boolean(
    entrySnap.valid &&
    exitSnap.valid &&
    entrySnap.gitHead === exitSnap.gitHead &&
    entrySnap.gitTree === exitSnap.gitTree &&
    entrySnap.subtreeHashes.games_selunecraft === exitSnap.subtreeHashes.games_selunecraft &&
    entrySnap.subtreeHashes.site_play === exitSnap.subtreeHashes.site_play &&
    entrySnap.subtreeHashes.libs_jenevelle === exitSnap.subtreeHashes.libs_jenevelle &&
    entrySnap.subtreeHashes.site_assets === exitSnap.subtreeHashes.site_assets &&
    entrySnap.subtreeHashes.scripts_verify_web_v3 === exitSnap.subtreeHashes.scripts_verify_web_v3
  );
  const cleanOk = !strictClean || (!entrySnap.gitDirty && !exitSnap.gitDirty);
  const allSuitesPassed = REQUIRED_SUITES.every((k) => suitesMap[k]?.passed === true);
  const normalizedExpectedAppSha = isHex64(expectedAppSha256) ? expectedAppSha256.toLowerCase() : null;
  const servedAppOk =
    Boolean(normalizedExpectedAppSha) &&
    BROWSER_SUITES.every((k) => {
      const s = suitesMap[k]?.servedAppSha256;
      return isHex64(s) && s.toLowerCase() === normalizedExpectedAppSha;
    });
  const coverageOk =
    Number.isInteger(blocksTested) &&
    blocksTested === 31 &&
    Number.isInteger(biomesTested) &&
    biomesTested === 5;
  const mutantsOk =
    Number.isInteger(mutantsKilled) &&
    mutantsKilled >= 10 &&
    Number.isInteger(liveMutantsKilled) &&
    liveMutantsKilled >= 6;
  const ok = Boolean(provenanceMatch && cleanOk && allSuitesPassed && servedAppOk && coverageOk && mutantsOk);

  const digests = {
    orchestrator: orchestratorSha256,
  };
  for (const k of REQUIRED_SUITES) {
    if (suitesMap[k]?.scriptSha256) digests[k] = suitesMap[k].scriptSha256;
  }

  const core = {
    schemaVersion: "selunecraftqa.master.v1",
    ok,
    strictClean: Boolean(strictClean),
    gitDirty: Boolean(entrySnap.gitDirty || exitSnap.gitDirty),
    gitHead: exitSnap.gitHead,
    gitTree: exitSnap.gitTree,
    servedAppSha256: normalizedExpectedAppSha,
    timestamp: new Date().toISOString(),
    blocksTested,
    blockCoverage: blocksTested,
    biomesTested,
    biomeCoverage: biomesTested,
    mutantsKilled,
    liveMutantsKilled,
    workload,
    provenanceMatch,
    artifactsDir: path.relative(REPO_ROOT, artifactsDir),
    subtreeHashes: exitSnap.subtreeHashes,
    digests,
    suites: suitesMap,
  };
  const receiptSelfSha256 = computeReceiptSelfSha256(core);
  return { ...core, receiptSelfSha256 };
}

export function runSelfTest() {
  const goodSha = "a".repeat(64);
  const badSha = "b".repeat(64);
  const opts = { durationSec: 30, frames: 600, expectedAppSha256: goodSha };

  const validVerify = {
    ok: true,
    frames: 600,
    flavor: "both",
    servedAppSha256: goodSha,
    gates: {
      "SWB3-006": { ok: true },
      "SWB3-071": { ok: true },
      "SWB3-071b": { ok: true },
      "SWB3-072": { ok: true },
      "SWB3-070": {
        ok: true,
        profiles: {
          js: { ok: true, measuredFrames: 600, totalJsAllocs: 0, servedAppSha256: goodSha },
          wasm_gc_abi_preview: { ok: true, servedAppSha256: goodSha },
        },
      },
    },
  };
  const validFaults = {
    overallPassed: true,
    servedAppSha256: goodSha,
    servedAppSha256Source: "browser_response",
    summary: { total: 9, passed: 9, failed: 0 },
    scenarios: Object.fromEntries(REQUIRED_FAULT_IDS.map((id) => [id, { id, status: "PASS" }])),
  };
  const validKernel = {
    passed: true,
    servedAppSha256: goodSha,
    part1_adapter_replay: {
      passed: true,
      checks: [
        ...REQUIRED_KERNEL_PART1_CHECKS.map((name) => ({ name, passed: true })),
        ...Array.from({ length: 5 }, (_, i) => ({ name: `p1_extra_check_${i}`, passed: true })),
      ],
    },
    part2_live_browser_bypass_negative: {
      passed: true,
      probes: REQUIRED_KERNEL_PART2_PROBES.map((name) => ({ name, passed: true })),
    },
    part3_shipped_audio_adversarial: {
      passed: true,
      checks: REQUIRED_KERNEL_PART3_CHECKS.map((name) => ({ name, passed: true })),
    },
  };
  const validBot = {
    overallPassed: true,
    durationSec: 30,
    thirtySecondChecksExecuted: true,
    servedAppSha256: goodSha,
    servedAppSha256Source: "browser_response",
  };
  const validVisual = {
    ok: true,
    servedAppSha256: goodSha,
    summary: Object.fromEntries(REQUIRED_VISUAL_GATE_IDS.map((g) => [g, true])),
  };
  const validBlockBiome = {
    ok: true,
    blocksTested: 31,
    biomesTested: 5,
    servedAppSha256: goodSha,
  };
  const validMutants = {
    ok: true,
    servedAppSha256: goodSha,
    totalMutants: 10,
    killedCount: 10,
    liveMutantsTotal: 6,
    liveMutantsKilled: 6,
    results: Object.fromEntries(
      REQUIRED_VISUAL_GATE_IDS.map((g, i) => [
        `${REQUIRED_EVAL_MUTANT_PREFIXES[i]}${g}`,
        { gate: g, killed: true },
      ])
    ),
    liveResults: Object.fromEntries(
      Object.entries(REQUIRED_LIVE_MUTANT_GATES).map(([prefix, gate]) => [
        `${prefix}CTRL`,
        { gate, killed: true, baselineOk: true, mutatedFailed: true },
      ])
    ),
  };
  const validGolden = {
    ok: true,
    checks: { refShaMatches: true, candidateReceiptShaMatchesOk: true },
  };
  const validGlb = {
    overall_status: "passed",
    passed_count: 59,
    failed_count: 0,
    mirror_drift_count: 0,
    site_assets: { ok: true },
  };

  const cases = [];
  const check = (label, actual, expected) => {
    const pass = actual === expected;
    cases.push({ label, pass, actual, expected });
    if (!pass) throw new Error(`Self-test failed [${label}]: got ${actual}, expected ${expected}`);
  };

  // Positive baselines
  check("pos_verify_web_v3", validateChildReceipt("verify_web_v3", validVerify, opts).ok, true);
  check("pos_fault_suite", validateChildReceipt("fault_suite_f1_f9", validFaults, opts).ok, true);
  check("pos_kernel_bypass", validateChildReceipt("kernel_bypass", validKernel, opts).ok, true);
  check("pos_playtest_bot", validateChildReceipt("playtest_bot", validBot, opts).ok, true);
  check("pos_visual_world", validateChildReceipt("visual_world_suite", validVisual, opts).ok, true);
  check("pos_block_biome", validateChildReceipt("block_biome_qa", validBlockBiome, opts).ok, true);
  check("pos_mutants", validateChildReceipt("visual_world_mutants", validMutants, opts).ok, true);
  check("pos_golden", validateChildReceipt("compare_golden_scenes", validGolden, opts).ok, true);
  check("pos_glb_59", validateChildReceipt("glb_59_audit", validGlb, opts).ok, true);

  // Negative controls: stub / spoof rejections required by Round 3 audit
  check("neg_verify_empty_gates", validateChildReceipt("verify_web_v3", { ok: true, gates: {}, servedAppSha256: goodSha }, opts).ok, false);
  const missingGateVerify = structuredClone(validVerify);
  delete missingGateVerify.gates["SWB3-071b"];
  check("neg_verify_missing_gate", validateChildReceipt("verify_web_v3", missingGateVerify, opts).ok, false);
  const shortFramesVerify = structuredClone(validVerify);
  shortFramesVerify.gates["SWB3-070"].profiles.js.measuredFrames = 120;
  shortFramesVerify.frames = 120;
  check("neg_verify_short_frames", validateChildReceipt("verify_web_v3", shortFramesVerify, opts).ok, false);
  const allocVerify = structuredClone(validVerify);
  allocVerify.gates["SWB3-070"].profiles.js.totalJsAllocs = 1;
  check("neg_verify_nonzero_allocs", validateChildReceipt("verify_web_v3", allocVerify, opts).ok, false);
  const singleFlavorVerify = structuredClone(validVerify);
  singleFlavorVerify.flavor = "js";
  check("neg_verify_single_flavor", validateChildReceipt("verify_web_v3", singleFlavorVerify, opts).ok, false);

  check("neg_kernel_stub_passed_true", validateChildReceipt("kernel_bypass", { passed: true, servedAppSha256: goodSha }, opts).ok, false);
  const fewKernel = structuredClone(validKernel);
  fewKernel.part1_adapter_replay.checks = fewKernel.part1_adapter_replay.checks.slice(0, 5);
  check("neg_kernel_under_20_checks", validateChildReceipt("kernel_bypass", fewKernel, opts).ok, false);
  const dupKernel = {
    passed: true,
    servedAppSha256: goodSha,
    part1_adapter_replay: { passed: true, checks: Array.from({ length: 10 }, () => ({ name: "generic_pass", passed: true })) },
    part2_live_browser_bypass_negative: { passed: true, probes: Array.from({ length: 7 }, () => ({ name: "generic_pass", passed: true })) },
    part3_shipped_audio_adversarial: { passed: true, checks: Array.from({ length: 5 }, () => ({ name: "generic_pass", passed: true })) },
  };
  check("neg_kernel_20_duplicate_names", validateChildReceipt("kernel_bypass", dupKernel, opts).ok, false);
  const genericUniqueKernel = {
    passed: true,
    servedAppSha256: goodSha,
    part1_adapter_replay: { passed: true, checks: Array.from({ length: 10 }, (_, i) => ({ name: `fake_p1_${i}`, passed: true })) },
    part2_live_browser_bypass_negative: { passed: true, probes: Array.from({ length: 7 }, (_, i) => ({ name: `fake_p2_${i}`, passed: true })) },
    part3_shipped_audio_adversarial: { passed: true, checks: Array.from({ length: 5 }, (_, i) => ({ name: `fake_p3_${i}`, passed: true })) },
  };
  check("neg_kernel_missing_required_part_ids", validateChildReceipt("kernel_bypass", genericUniqueKernel, opts).ok, false);

  check(
    "neg_fault_totals_only",
    validateChildReceipt("fault_suite_f1_f9", { overallPassed: true, servedAppSha256: goodSha, summary: { total: 9, passed: 9, failed: 0 }, scenarios: {} }, opts).ok,
    false
  );
  const missingF9 = structuredClone(validFaults);
  delete missingF9.scenarios.F9;
  check("neg_fault_missing_F9", validateChildReceipt("fault_suite_f1_f9", missingF9, opts).ok, false);

  check("neg_bot_short_duration", validateChildReceipt("playtest_bot", { ...validBot, durationSec: 15 }, opts).ok, false);
  check("neg_bot_no_30s_checks", validateChildReceipt("playtest_bot", { ...validBot, thirtySecondChecksExecuted: false }, opts).ok, false);

  const emptyLiveMut = structuredClone(validMutants);
  emptyLiveMut.liveResults = {};
  check("neg_mutants_empty_liveResults", validateChildReceipt("visual_world_mutants", emptyLiveMut, opts).ok, false);
  const oneLiveMut = structuredClone(validMutants);
  oneLiveMut.liveMutantsTotal = 1;
  oneLiveMut.liveMutantsKilled = 1;
  oneLiveMut.liveResults = { L01_CTRL: { gate: "SC3-VIS-001", killed: true, baselineOk: true, mutatedFailed: true } };
  check("neg_mutants_1_kill_live_stub", validateChildReceipt("visual_world_mutants", oneLiveMut, opts).ok, false);
  const missingBaselineLive = structuredClone(validMutants);
  delete missingBaselineLive.liveResults.L04_CTRL.baselineOk;
  check("neg_mutants_missing_baselineOk", validateChildReceipt("visual_world_mutants", missingBaselineLive, opts).ok, false);
  const relabeledLive = structuredClone(validMutants);
  for (const k of Object.keys(relabeledLive.liveResults)) {
    relabeledLive.liveResults[k].gate = "SC3-VIS-008";
  }
  check("neg_mutants_live_gate_relabel_008", validateChildReceipt("visual_world_mutants", relabeledLive, opts).ok, false);

  const strictOpts = { ...opts, strictClean: true };
  check("pos_strict_fault_browser_response", validateChildReceipt("fault_suite_f1_f9", validFaults, strictOpts).ok, true);
  check("pos_strict_bot_browser_response", validateChildReceipt("playtest_bot", validBot, strictOpts).ok, true);
  check(
    "neg_strict_fault_http_fallback",
    validateChildReceipt("fault_suite_f1_f9", { ...validFaults, servedAppSha256Source: "http_fallback" }, strictOpts).ok,
    false
  );
  check(
    "neg_strict_bot_http_fallback",
    validateChildReceipt("playtest_bot", { ...validBot, servedAppSha256Source: "http_fallback" }, strictOpts).ok,
    false
  );

  // Mismatched / missing servedAppSha256 across EVERY browser suite
  const browserValidMap = {
    verify_web_v3: validVerify,
    fault_suite_f1_f9: validFaults,
    kernel_bypass: validKernel,
    playtest_bot: validBot,
    visual_world_suite: validVisual,
    block_biome_qa: validBlockBiome,
    visual_world_mutants: validMutants,
  };
  for (const [suiteName, baseRec] of Object.entries(browserValidMap)) {
    check(`neg_sha_mismatch_${suiteName}`, validateChildReceipt(suiteName, { ...baseRec, servedAppSha256: badSha }, opts).ok, false);
    const noSha = { ...baseRec };
    delete noSha.servedAppSha256;
    check(`neg_sha_missing_${suiteName}`, validateChildReceipt(suiteName, noSha, opts).ok, false);
  }

  // Master receipt cross-suite servedAppSha256 consistency
  const fakeSnap = {
    valid: true,
    gitHead: "1".repeat(40),
    gitTree: "2".repeat(40),
    gitDirty: false,
    subtreeHashes: {
      games_selunecraft: "3".repeat(40),
      site_play: "4".repeat(40),
      libs_jenevelle: "5".repeat(40),
      site_assets: "6".repeat(40),
      scripts_verify_web_v3: "7".repeat(40),
    },
  };
  const goodSuitesMap = Object.fromEntries(
    REQUIRED_SUITES.map((k) => [
      k,
      {
        passed: true,
        scriptSha256: "c".repeat(64),
        receiptSha256: "d".repeat(64),
        canonicalReceiptPath: CANONICAL_CHILD_RECEIPTS[k],
        ...(BROWSER_SUITES.includes(k) ? { servedAppSha256: goodSha } : {}),
      },
    ])
  );
  const goodMaster = buildMasterReceipt({
    entrySnap: fakeSnap,
    exitSnap: fakeSnap,
    strictClean: true,
    suitesMap: goodSuitesMap,
    blocksTested: 31,
    biomesTested: 5,
    mutantsKilled: 10,
    liveMutantsKilled: 6,
    orchestratorSha256: "e".repeat(64),
    expectedAppSha256: goodSha,
    artifactsDir: path.join(REPO_ROOT, "target/visual-qa/self-test"),
    workload: { verifyFrames: 600, verifyFlavor: "both", playtestDurationSec: 30, mutantsLive: true },
  });
  check("pos_master_ok", goodMaster.ok, true);
  check("pos_master_self_sha", computeReceiptSelfSha256(goodMaster) === goodMaster.receiptSelfSha256, true);

  const driftSuitesMap = structuredClone(goodSuitesMap);
  driftSuitesMap.playtest_bot.servedAppSha256 = badSha;
  const driftMaster = buildMasterReceipt({
    entrySnap: fakeSnap,
    exitSnap: fakeSnap,
    strictClean: true,
    suitesMap: driftSuitesMap,
    blocksTested: 31,
    biomesTested: 5,
    mutantsKilled: 10,
    liveMutantsKilled: 6,
    orchestratorSha256: "e".repeat(64),
    expectedAppSha256: goodSha,
    artifactsDir: path.join(REPO_ROOT, "target/visual-qa/self-test"),
    workload: { verifyFrames: 600, verifyFlavor: "both", playtestDurationSec: 30, mutantsLive: true },
  });
  check("neg_master_cross_suite_sha_drift", driftMaster.ok, false);

  return { ok: true, passed: cases.length, total: cases.length, cases };
}

function main() {
  const opts = parseArgs(process.argv);
  if (opts.help) {
    console.log(
      "Usage: node games/selunecraft/tests/run_selunecraftqa.mjs [--strict-clean] [--out receipt.json] [--artifacts-dir dir] [--no-write-canonical] [--only suite1,suite2] [--duration-sec N] [--frames N] [--self-test]"
    );
    process.exit(0);
  }
  if (opts.selfTest) {
    const res = runSelfTest();
    console.log(JSON.stringify({ selfTest: true, ok: res.ok, passed: res.passed, total: res.total }, null, 2));
    process.exit(res.ok ? 0 : 1);
  }

  const expectedAppAbs = path.join(REPO_ROOT, EXPECTED_APP_BUNDLE_REL);
  if (!fs.existsSync(expectedAppAbs)) {
    throw new Error(`Missing built app bundle: ${expectedAppAbs}`);
  }
  const expectedAppSha256 = sha256File(expectedAppAbs).toLowerCase();

  const entrySnap = readGitSnapshot();
  if (!entrySnap.valid) {
    throw new Error("Could not resolve valid 40-hex git HEAD/tree/subtree hashes across all 5 pinned inputs");
  }
  if (opts.strictClean && entrySnap.gitDirty) {
    throw new Error("--strict-clean refused: git working tree is dirty before QA run");
  }

  const visualDir = path.join(opts.artifactsDir, "visual-world");
  const blockBiomeDir = path.join(opts.artifactsDir, "block-biome");
  const receiptPaths = {
    verify_web_v3: path.join(opts.artifactsDir, "verify-web-v3-receipt.json"),
    fault_suite_f1_f9: path.join(opts.artifactsDir, "fault-suite-receipt.json"),
    kernel_bypass: path.join(opts.artifactsDir, "kernel-bypass-receipt.json"),
    playtest_bot: path.join(opts.artifactsDir, "playtest-bot-receipt.json"),
    visual_world_suite: path.join(visualDir, "visual-qa-receipt.json"),
    block_biome_qa: path.join(blockBiomeDir, "block-biome-qa-receipt.json"),
    visual_world_mutants: path.join(opts.artifactsDir, "visual-world-mutants-receipt.json"),
    compare_golden_scenes: path.join(opts.artifactsDir, "golden-parity-receipt.json"),
    glb_59_audit: path.join(opts.artifactsDir, "glb-59-audit-receipt.json"),
  };

  // Prevent stale child receipt reuse in a pre-populated --artifacts-dir!
  const preExisting = Object.values(receiptPaths).filter((p) => fs.existsSync(p));
  if (preExisting.length > 0) {
    if (opts.strictClean) {
      throw new Error(
        `--strict-clean refused stale child receipts already present in ${opts.artifactsDir}: ${preExisting.map((p) => path.basename(p)).join(", ")}`
      );
    }
    for (const stalePath of preExisting) {
      fs.unlinkSync(stalePath);
    }
  }

  fs.mkdirSync(opts.artifactsDir, { recursive: true });
  const env = { ...process.env };
  const selected = new Set(opts.only || REQUIRED_SUITES);

  const suiteArgs = {
    verify_web_v3: [
      path.join(REPO_ROOT, SUITE_SCRIPTS.verify_web_v3),
      "--static",
      "--live",
      ...(opts.strictClean ? ["--strict-clean"] : []),
      "--frames",
      String(opts.frames),
      "--flavor",
      "both",
      "--out",
      receiptPaths.verify_web_v3,
    ],
    fault_suite_f1_f9: [
      path.join(REPO_ROOT, SUITE_SCRIPTS.fault_suite_f1_f9),
      "--headless",
      "--ci",
      "--root-dir",
      path.join(REPO_ROOT, "site"),
      ...(env.CHROMIUM_BIN ? ["--chromium", env.CHROMIUM_BIN] : []),
      "--out",
      receiptPaths.fault_suite_f1_f9,
    ],
    kernel_bypass: [
      path.join(REPO_ROOT, SUITE_SCRIPTS.kernel_bypass),
      "--site-root",
      path.join(REPO_ROOT, "site"),
      "--out",
      receiptPaths.kernel_bypass,
    ],
    playtest_bot: [
      path.join(REPO_ROOT, SUITE_SCRIPTS.playtest_bot),
      "--headless",
      "--ci",
      "--duration-sec",
      String(opts.durationSec),
      "--root-dir",
      path.join(REPO_ROOT, "site"),
      ...(env.CHROMIUM_BIN ? ["--chromium", env.CHROMIUM_BIN] : []),
      "--out",
      receiptPaths.playtest_bot,
      "--cue-events",
      path.join(opts.artifactsDir, "playtest-bot-cue-events.json"),
    ],
    visual_world_suite: [
      path.join(REPO_ROOT, SUITE_SCRIPTS.visual_world_suite),
      ...(opts.strictClean ? ["--strict-clean"] : []),
      "--out",
      receiptPaths.visual_world_suite,
      "--contact-sheet",
      visualDir,
    ],
    block_biome_qa: [
      path.join(REPO_ROOT, SUITE_SCRIPTS.block_biome_qa),
      ...(opts.strictClean ? ["--strict-clean"] : []),
      "--out",
      blockBiomeDir,
    ],
    visual_world_mutants: [
      path.join(REPO_ROOT, SUITE_SCRIPTS.visual_world_mutants),
      "--live",
      "--out",
      receiptPaths.visual_world_mutants,
    ],
    compare_golden_scenes: [
      path.join(REPO_ROOT, SUITE_SCRIPTS.compare_golden_scenes),
      "--candidate",
      path.join(visualDir, "spawn-0deg.png"),
      "--candidate-receipt",
      receiptPaths.visual_world_suite,
      "--pose-mode",
      "documented-v3-spawn",
      "--out",
      receiptPaths.compare_golden_scenes,
      "--diff-sheet",
      path.join(opts.artifactsDir, "golden-before-after.png"),
    ],
    glb_59_audit: [
      path.join(REPO_ROOT, SUITE_SCRIPTS.glb_59_audit),
      ...(opts.strictClean ? ["--strict-clean"] : []),
      "--out",
      receiptPaths.glb_59_audit,
    ],
  };

  const suitesMap = {};
  let blocksTested = 0;
  let biomesTested = 0;
  let mutantsKilled = 0;
  let liveMutantsKilled = 0;

  for (const name of REQUIRED_SUITES) {
    const scriptRel = SUITE_SCRIPTS[name];
    const scriptAbs = path.join(REPO_ROOT, scriptRel);
    const scriptSha256 = fs.existsSync(scriptAbs) ? sha256File(scriptAbs) : "";
    if (!selected.has(name)) {
      suitesMap[name] = {
        passed: false,
        skipped: true,
        script: scriptRel,
        scriptSha256,
        receiptSha256: null,
        sha256: null,
      };
      continue;
    }

    const recPath = receiptPaths[name];
    const runStartMs = Date.now() - 50;
    const run = runSuiteCommand(name, suiteArgs[name], { env });
    const recExists = fs.existsSync(recPath);
    const recFresh = recExists && fs.statSync(recPath).mtimeMs >= runStartMs;
    const recJson = recFresh ? readJsonSafe(recPath) : null;
    const receiptSha256 = recFresh ? sha256File(recPath) : null;

    const val = validateChildReceipt(name, recJson, {
      durationSec: opts.durationSec,
      frames: opts.frames,
      expectedAppSha256,
      strictClean: opts.strictClean,
    });
    if (name === "block_biome_qa") {
      blocksTested = val.blocksTested ?? 0;
      biomesTested = val.biomesTested ?? 0;
    } else if (name === "visual_world_mutants") {
      mutantsKilled = val.killedCount ?? 0;
      liveMutantsKilled = val.liveMutantsKilled ?? 0;
    }

    const passed = Boolean(
      run.exitCode === 0 &&
      recFresh &&
      receiptSha256 &&
      receiptSha256 !== scriptSha256 &&
      val.ok
    );
    const entry = {
      passed,
      exitCode: run.exitCode,
      durationMs: run.durationMs,
      script: scriptRel,
      scriptSha256,
      receiptSha256,
      sha256: receiptSha256,
      receiptPath: path.relative(REPO_ROOT, recPath),
      canonicalReceiptPath: !opts.noWriteCanonical ? CANONICAL_CHILD_RECEIPTS[name] : null,
    };
    if (BROWSER_SUITES.includes(name)) {
      entry.servedAppSha256 = val.servedAppSha256 ?? null;
      if (val.servedAppSha256Source) {
        entry.servedAppSha256Source = val.servedAppSha256Source;
      }
    }
    if (name === "block_biome_qa") {
      entry.blocksTested = blocksTested;
      entry.biomesTested = biomesTested;
    }
    if (name === "visual_world_mutants" && recJson) {
      entry.killedCount = mutantsKilled;
      entry.totalMutants = val.totalMutants ?? 0;
      entry.liveMutantsKilled = liveMutantsKilled;
      entry.liveMutantsTotal = val.liveMutantsTotal ?? 0;
    }
    if (!passed) {
      entry.validationReason = recFresh ? val.reason : "missing_or_stale_child_receipt";
      entry.stderrTail = run.stderrTail;
      entry.stdoutTail = run.stdoutTail;
    }
    suitesMap[name] = entry;
  }

  const exitSnap = readGitSnapshot();
  const exitAppSha256 = fs.existsSync(expectedAppAbs) ? sha256File(expectedAppAbs).toLowerCase() : "";
  const stableExpectedAppSha256 = exitAppSha256 === expectedAppSha256 ? expectedAppSha256 : null;
  const orchestratorSha256 = sha256File(__filename);
  const masterReceipt = buildMasterReceipt({
    entrySnap,
    exitSnap,
    strictClean: opts.strictClean,
    suitesMap,
    blocksTested,
    biomesTested,
    mutantsKilled,
    liveMutantsKilled,
    orchestratorSha256,
    expectedAppSha256: stableExpectedAppSha256,
    artifactsDir: opts.artifactsDir,
    workload: {
      verifyFrames: opts.frames,
      verifyFlavor: "both",
      playtestDurationSec: opts.durationSec,
      mutantsLive: true,
    },
  });

  const artifactsReceiptPath = path.join(opts.artifactsDir, "selunecraftqa-master.json");
  fs.writeFileSync(artifactsReceiptPath, JSON.stringify(masterReceipt, null, 2) + "\n", "utf8");

  if (!opts.noWriteCanonical && masterReceipt.ok) {
    fs.mkdirSync(path.dirname(opts.out), { recursive: true });
    for (const name of REQUIRED_SUITES) {
      const srcPath = receiptPaths[name];
      const dstRel = CANONICAL_CHILD_RECEIPTS[name];
      const dstAbs = path.join(REPO_ROOT, dstRel);
      fs.mkdirSync(path.dirname(dstAbs), { recursive: true });
      fs.copyFileSync(srcPath, dstAbs);
      const copiedSha = sha256File(dstAbs);
      if (copiedSha !== suitesMap[name].receiptSha256) {
        throw new Error(`Canonical child receipt SHA mismatch for ${name}: ${copiedSha} != ${suitesMap[name].receiptSha256}`);
      }
    }
    fs.writeFileSync(opts.out, JSON.stringify(masterReceipt, null, 2) + "\n", "utf8");
  }

  console.log(
    JSON.stringify(
      {
        schemaVersion: masterReceipt.schemaVersion,
        ok: masterReceipt.ok,
        strictClean: masterReceipt.strictClean,
        gitDirty: masterReceipt.gitDirty,
        gitHead: masterReceipt.gitHead,
        servedAppSha256: masterReceipt.servedAppSha256,
        blocksTested: masterReceipt.blocksTested,
        biomesTested: masterReceipt.biomesTested,
        mutantsKilled: masterReceipt.mutantsKilled,
        liveMutantsKilled: masterReceipt.liveMutantsKilled,
        receiptSelfSha256: masterReceipt.receiptSelfSha256,
        subtreeHashes: masterReceipt.subtreeHashes,
        suites: Object.fromEntries(REQUIRED_SUITES.map((k) => [k, masterReceipt.suites[k]?.passed === true])),
        artifactsReceiptPath,
        canonicalOut: !opts.noWriteCanonical && masterReceipt.ok ? opts.out : null,
      },
      null,
      2
    )
  );
  if (!masterReceipt.ok) process.exit(1);
}

if (process.argv[1] && path.resolve(process.argv[1]) === __filename) {
  try {
    main();
  } catch (err) {
    console.error(err?.stack || String(err));
    process.exit(1);
  }
}
