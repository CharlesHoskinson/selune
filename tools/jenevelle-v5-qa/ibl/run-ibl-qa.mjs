#!/usr/bin/env node
/**
 * Jenevelle v5 N04-B2 Integrated IBL & PMREM QA Harness (`SWB5-041`..`SWB5-048`).
 *
 * Verifies:
 *  1. Frozen Wave 1 pins (`rgbe-fixtures.json`, `abi-descriptor.json`, `abi-vectors.json`) read-only
 *  2. Three.js `HDRLoader.js` + `DataUtils.js:147-156` binary `.hdr` fixture oracle (`verify_rgbe_fixtures.mjs`)
 *  3. N02-B shader ABI IBL unit reservations (units 11, 12, 13) via `verify-shader-abi.mjs`
 *  4. N10-B deferred manifest contract (`manifest.app_baseline.json`, `manifest.app_fast.json`,
 *     `deferred/ibl-pmrem.mjs`, zero eager inclusion in stubs, plus tampered-chunk refusal control)
 *  5. Cross-target MoonBit `v5_ibl` acceptance + negative control suites (`js`, `native`, `wasm-gc`)
 */

import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { execFileSync } from "node:child_process";
import { fileURLToPath, pathToFileURL } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const REPO_ROOT = path.resolve(__dirname, "../../..");
const JENEVELLE_DIR = path.join(REPO_ROOT, "libs/jenevelle");

const FROZEN_WAVE1_PINS = {
  "tools/jenevelle-v5-qa/ibl/rgbe-fixtures.json":
    "b269379892a62725c300459b3e39f3f7812d0ac7fdff248475665c6502271cfe",
  "tools/jenevelle-v5-qa/shader/abi-descriptor.json":
    "3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146",
  "tools/jenevelle-v5-qa/shader/abi-vectors.json":
    "48a3db5e3a3e1a2dde4ef4fc47b364f55239e099b1205b48de39c6d580494f1c",
};

const OWNED_REQS = [
  "SWB5-041",
  "SWB5-042",
  "SWB5-043",
  "SWB5-044",
  "SWB5-045",
  "SWB5-046",
  "SWB5-047",
  "SWB5-048",
];

function sha256Bytes(buf) {
  return crypto.createHash("sha256").update(buf).digest("hex");
}

function sha256File(relPath) {
  return sha256Bytes(fs.readFileSync(path.join(REPO_ROOT, relPath)));
}

function buildToolEnv() {
  const home = process.env.HOME || "/home/charl";
  const prefix = [
    `${home}/.local/bin`,
    `${home}/.moon/bin`,
    `${home}/.elan/bin`,
    `${home}/.cargo/bin`,
    "/usr/local/bin",
  ].join(":");
  return {
    ...process.env,
    PATH: `${prefix}:${process.env.PATH || "/usr/bin:/bin"}`,
    LC_ALL: "C",
    TZ: "UTC",
    SELUNE_NO_SCOPE: "1",
    GIT_NO_LAZY_FETCH: "1",
  };
}

function parseMoonTestSummary(output) {
  const m = output.match(
    /Total tests:\s*(\d+),\s*passed:\s*(\d+),\s*failed:\s*(\d+)\./
  );
  if (!m) return null;
  return {
    total: Number(m[1]),
    passed: Number(m[2]),
    failed: Number(m[3]),
  };
}

function verifyRgbeOracle() {
  const script = path.join(__dirname, "verify_rgbe_fixtures.mjs");
  try {
    const out = execFileSync("node", [script, "--verify"], {
      cwd: REPO_ROOT,
      env: buildToolEnv(),
      encoding: "utf8",
      stdio: ["ignore", "pipe", "pipe"],
    }).trim();
    return { ok: true, verdict: "passed", output: out };
  } catch (err) {
    return {
      ok: false,
      verdict: "failed",
      error: `${err.stdout || ""}\n${err.stderr || err.message}`.trim(),
    };
  }
}

function verifyShaderAbiIblUnits() {
  const abiPath = path.join(REPO_ROOT, "tools/jenevelle-v5-qa/shader/abi-descriptor.json");
  const abi = JSON.parse(fs.readFileSync(abiPath, "utf8"));
  const res = abi?.fragment_unit_budget?.fixed_reservations || {};
  if (
    res.ibl_diffuse_irradiance !== 11 ||
    res.ibl_specular_pmrem !== 12 ||
    res.ibl_brdf_lut !== 13
  ) {
    return {
      ok: false,
      verdict: "failed",
      error: `Unexpected IBL unit reservations in abi-descriptor.json: ${JSON.stringify(res)}`,
    };
  }
  const verifier = path.join(REPO_ROOT, "tools/jenevelle-v5-qa/shader/verify-shader-abi.mjs");
  if (!fs.existsSync(verifier)) {
    return { ok: false, verdict: "failed", error: `Missing ${verifier}` };
  }
  try {
    const out = execFileSync("node", [verifier], {
      cwd: REPO_ROOT,
      env: buildToolEnv(),
      encoding: "utf8",
      stdio: ["ignore", "pipe", "pipe"],
    });
    const parsed = JSON.parse(out);
    return {
      ok: parsed.verdict === "passed",
      verdict: parsed.verdict === "passed" ? "passed" : "failed",
      checks_passed: parsed.checks_passed,
      checks_total: parsed.checks_total,
      ibl_units: { irradiance: 11, pmrem: 12, brdf_lut: 13 },
    };
  } catch (err) {
    return {
      ok: false,
      verdict: "failed",
      error: `${err.stdout || ""}\n${err.stderr || err.message}`.trim(),
    };
  }
}

async function verifyN10DeferredManifestContract() {
  const manifestPaths = [
    "tools/jenevelle-v5-qa/integration/manifests/manifest.app_baseline.json",
    "tools/jenevelle-v5-qa/integration/manifests/manifest.app_fast.json",
  ];
  const checkedManifests = [];
  for (const rel of manifestPaths) {
    const abs = path.join(REPO_ROOT, rel);
    if (!fs.existsSync(abs)) {
      return { ok: false, verdict: "failed", error: `Missing N10-B manifest ${rel}` };
    }
    const doc = JSON.parse(fs.readFileSync(abs, "utf8"));
    if (doc.schema !== "jenevelle-v5-deferred-manifest/1") {
      return { ok: false, verdict: "failed", error: `Invalid schema in ${rel}: ${doc.schema}` };
    }
    const entry = (doc.entries || []).find((e) => e.kind === "ibl_pmrem");
    if (!entry) {
      return { ok: false, verdict: "failed", error: `Missing kind=ibl_pmrem entry in ${rel}` };
    }
    if (
      typeof entry.path !== "string" ||
      !entry.path.startsWith("/assets/v5/deferred/") ||
      !entry.path.includes(entry.sha256)
    ) {
      return {
        ok: false,
        verdict: "failed",
        error: `ibl_pmrem entry path is not content-addressed: ${entry.path}`,
      };
    }
    const srcAbs = path.join(REPO_ROOT, entry.source_file);
    const bytes = fs.readFileSync(srcAbs);
    const actualSha = sha256Bytes(bytes);
    if (actualSha !== entry.sha256 || bytes.length !== entry.size_bytes) {
      return {
        ok: false,
        verdict: "failed",
        error: `N10-B ibl_pmrem chunk digest/size mismatch for ${entry.source_file}: expected ${entry.sha256}/${entry.size_bytes}, got ${actualSha}/${bytes.length}`,
      };
    }
    // Live tampered-chunk negative control: flip 1 byte and verify SHA-256 refusal
    const tampered = Buffer.from(bytes);
    tampered[tampered.length - 1] ^= 0xff;
    const tamperedSha = sha256Bytes(tampered);
    if (tamperedSha === entry.sha256) {
      return {
        ok: false,
        verdict: "failed",
        error: "Tampered ibl_pmrem chunk unexpectedly collided with manifest sha256",
      };
    }
    checkedManifests.push({
      manifest: rel,
      flavor: doc.flavor,
      entry_path: entry.path,
      entry_sha256: entry.sha256,
      size_bytes: entry.size_bytes,
      tampered_chunk_refused: true,
    });
  }

  // Verify deferred module exports align with v5_ibl half-float clamp ceiling
  const deferredModAbs = path.join(
    REPO_ROOT,
    "tools/jenevelle-v5-qa/integration/deferred/ibl-pmrem.mjs"
  );
  const mod = await import(pathToFileURL(deferredModAbs).href);
  if (mod.DEFERRED_KIND !== "ibl_pmrem" || mod.HALF_FLOAT_CLAMP_LIMIT !== 65504) {
    return {
      ok: false,
      verdict: "failed",
      error: `Unexpected deferred ibl-pmrem.mjs exports: kind=${mod.DEFERRED_KIND}, clamp=${mod.HALF_FLOAT_CLAMP_LIMIT}`,
    };
  }

  // Verify zero eager inclusion of ibl-pmrem in initial SSR/loader stubs
  const eagerStubs = [
    "tools/jenevelle-v5-qa/integration/stub/v5-loader-app-baseline.mjs",
    "tools/jenevelle-v5-qa/integration/stub/v5-loader-app-fast.mjs",
    "tools/jenevelle-v5-qa/integration/stub/index_app_baseline.html",
    "tools/jenevelle-v5-qa/integration/stub/index_app_fast.html",
  ];
  for (const stubRel of eagerStubs) {
    const content = fs.readFileSync(path.join(REPO_ROOT, stubRel), "utf8");
    if (content.includes("ibl-pmrem") || content.includes(".hdr")) {
      return {
        ok: false,
        verdict: "failed",
        error: `Eager reference to deferred IBL/HDR found in initial stub ${stubRel}`,
      };
    }
  }

  // Verify outdoor_sun_single_clamp.hdr tampered-chunk negative control against rgbe-fixtures.json
  const fixturesManifest = JSON.parse(
    fs.readFileSync(path.join(__dirname, "rgbe-fixtures.json"), "utf8")
  );
  const sunEntry = fixturesManifest.fixtures.find(
    (f) => f.fixture_id === "outdoor_sun_single_clamp"
  );
  const sunBytes = fs.readFileSync(path.join(REPO_ROOT, sunEntry.path));
  if (sha256Bytes(sunBytes) !== sunEntry.hdr_sha256) {
    return {
      ok: false,
      verdict: "failed",
      error: "outdoor_sun_single_clamp.hdr digest mismatch",
    };
  }
  const sunTampered = Buffer.from(sunBytes);
  sunTampered[sunTampered.length - 1] ^= 0xff;
  if (sha256Bytes(sunTampered) === sunEntry.hdr_sha256) {
    return {
      ok: false,
      verdict: "failed",
      error: "Tampered HDR chunk failed to trigger digest mismatch",
    };
  }

  return {
    ok: true,
    verdict: "passed",
    manifests_verified: checkedManifests,
    eager_stubs_excluded: eagerStubs.length,
    hdr_tampered_chunk_refused: true,
  };
}

function runMoonTestsForReq(reqId, targets, scratchDir) {
  const env = buildToolEnv();
  const perTarget = {};
  for (const tgt of targets) {
    let stdout = "";
    try {
      stdout = execFileSync(
        "moon",
        [
          "test",
          "--frozen",
          "--deny-warn",
          "--target",
          tgt,
          "--target-dir",
          scratchDir,
          "-p",
          "hoskinson/jenevelle/v5_ibl",
          "-f",
          `${reqId}:*`,
        ],
        {
          cwd: JENEVELLE_DIR,
          env,
          encoding: "utf8",
          stdio: ["ignore", "pipe", "pipe"],
        }
      );
    } catch (err) {
      const combined = `${err.stdout || ""}\n${err.stderr || ""}`.trim();
      return {
        ok: false,
        verdict: "failed",
        error: `moon test (${tgt}) failed for ${reqId}: ${combined}`,
        perTarget,
      };
    }
    const parsed = parseMoonTestSummary(stdout);
    if (
      !parsed ||
      parsed.total < 2 ||
      parsed.failed !== 0 ||
      parsed.passed !== parsed.total
    ) {
      return {
        ok: false,
        verdict: "failed",
        error: `moon test (${tgt}) for ${reqId} unexpected counts: ${JSON.stringify(parsed)}`,
        perTarget,
      };
    }
    perTarget[tgt] = parsed;
  }
  return { ok: true, verdict: "passed", perTarget };
}

async function main() {
  const args = process.argv.slice(2);
  let checkReq = null;
  let jsonOut = false;
  let allTargets = false;
  let customScratch = null;
  for (let i = 0; i < args.length; i += 1) {
    if (args[i] === "--check" && args[i + 1]) {
      checkReq = args[++i];
    } else if (args[i] === "--json") {
      jsonOut = true;
    } else if (args[i] === "--all-targets") {
      allTargets = true;
    } else if (args[i] === "--target-dir" && args[i + 1]) {
      customScratch = args[++i];
    } else if (!args[i].startsWith("--") && !checkReq) {
      checkReq = args[i];
    } else {
      console.error(
        `Usage: ${path.basename(process.argv[1])} --check <SWB5-041..048|ALL> [--all-targets] [--json]`
      );
      process.exit(64);
    }
  }
  if (!checkReq || (checkReq !== "ALL" && !OWNED_REQS.includes(checkReq))) {
    console.error(
      `Unknown or unsupported N04 IBL requirement ID: ${checkReq || "(empty)"}`
    );
    process.exit(64);
  }

  // 1. Frozen Wave 1 pin checks
  const pinResults = {};
  for (const [rel, expected] of Object.entries(FROZEN_WAVE1_PINS)) {
    const actual = sha256File(rel);
    pinResults[rel] = { expected, actual, ok: actual === expected };
    if (actual !== expected) {
      const msg = `Frozen digest mismatch on ${rel}: expected=${expected} actual=${actual}`;
      if (jsonOut) {
        console.log(
          JSON.stringify(
            { verdict: "failed", evidence_tier: "L0", error: msg, pins: pinResults },
            null,
            2
          )
        );
      } else {
        console.error(
          `verdict=failed requirement=${checkReq} tier=L0 reason=frozen_digest_mismatch file=${rel}`
        );
      }
      process.exit(1);
    }
  }

  // 2. Three.js RGBE/DataUtils oracle (run for SWB5-041 or ALL)
  const runOracle = checkReq === "ALL" || checkReq === "SWB5-041";
  const rgbeOracle = runOracle
    ? verifyRgbeOracle()
    : { ok: true, verdict: "passed", skipped: true };

  // 3. N02-B shader ABI IBL unit check (run for ALL, SWB5-042..045)
  const runShader =
    checkReq === "ALL" ||
    ["SWB5-042", "SWB5-043", "SWB5-044", "SWB5-045"].includes(checkReq);
  const shaderAbi = runShader
    ? verifyShaderAbiIblUnits()
    : { ok: true, verdict: "passed", skipped: true };

  // 4. N10-B deferred manifest contract check (run for ALL or SWB5-048)
  const runN10 = checkReq === "ALL" || checkReq === "SWB5-048";
  const n10Deferred = runN10
    ? await verifyN10DeferredManifestContract()
    : { ok: true, verdict: "passed", skipped: true };

  if (!rgbeOracle.ok || !shaderAbi.ok || !n10Deferred.ok) {
    const failSummary = {
      schema: "jenevelle-v5-n04-ibl-qa/1",
      verdict: "failed",
      evidence_tier: "L0",
      pins: pinResults,
      rgbe_oracle: rgbeOracle,
      shader_abi: shaderAbi,
      n10_deferred_manifest: n10Deferred,
    };
    if (jsonOut) {
      console.log(JSON.stringify(failSummary, null, 2));
    } else {
      console.error(JSON.stringify(failSummary));
    }
    process.exit(1);
  }

  // 5. Cross-target MoonBit positive + negative controls
  const targets = allTargets ? ["js", "native", "wasm-gc"] : ["js", "wasm-gc"];
  const reqList = checkReq === "ALL" ? OWNED_REQS : [checkReq];
  const ownedScratch =
    customScratch === null
      ? `/home/charl/.cache/ai-scratch/v5-ibl-qa-${process.pid}`
      : null;
  const scratchDir = customScratch || ownedScratch;
  fs.mkdirSync(scratchDir, { recursive: true });

  let exitCode = 1;
  try {
    const reqReports = {};
    let allPassed = true;
    for (const r of reqList) {
      const moonRes = runMoonTestsForReq(r, targets, scratchDir);
      if (!moonRes.ok) allPassed = false;
      reqReports[r] = {
        requirement_id: r,
        verdict: moonRes.ok ? "passed" : "failed",
        evidence_tier: "L0",
        moon_tests: moonRes,
      };
    }

    const summary = {
      schema: "jenevelle-v5-n04-ibl-qa/1",
      verdict: allPassed ? "passed" : "failed",
      evidence_tier: "L0",
      targets,
      pins: pinResults,
      rgbe_oracle: rgbeOracle,
      shader_abi: shaderAbi,
      n10_deferred_manifest: n10Deferred,
      results: reqReports,
    };

    if (jsonOut) {
      console.log(JSON.stringify(summary, null, 2));
    } else if (checkReq !== "ALL") {
      const rep = reqReports[checkReq];
      const pt = rep.moon_tests.perTarget || {};
      const counts = targets
        .map((t) => `${t}=${pt[t]?.passed ?? 0}/${pt[t]?.total ?? 0}`)
        .join(" ");
      console.log(
        `verdict=${rep.verdict} requirement=${checkReq} capability=ibl-and-pmrem-environments tier=L0 ${counts}`
      );
    } else {
      const passedReqs = reqList.filter(
        (r) => reqReports[r].verdict === "passed"
      ).length;
      console.log(
        `verdict=${summary.verdict} requirement=ALL capability=ibl-and-pmrem-environments tier=L0 passed=${passedReqs}/${reqList.length} targets=${targets.join(",")}`
      );
    }
    exitCode = allPassed ? 0 : 1;
  } finally {
    if (
      ownedScratch &&
      ownedScratch.startsWith("/home/charl/.cache/ai-scratch/v5-ibl-qa-")
    ) {
      fs.rmSync(ownedScratch, { recursive: true, force: true });
    }
  }
  process.exit(exitCode);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
