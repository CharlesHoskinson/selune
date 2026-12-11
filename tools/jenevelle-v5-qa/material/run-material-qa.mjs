#!/usr/bin/env node
// Jenevelle v5 N01-B2 End-to-End Material + Produced Shader QA Harness
// (`SWB5-001`..`SWB5-003`, `SWB5-005`..`SWB5-008`, `SWB5-010`).
//
// Consumes frozen `fixture-schema.json`, `N02-A` `abi-descriptor.json`,
// `abi-vectors.json`, and `N02-B` `v5_shader` outputs read-only, executing
// live positive + negative controls and cross-package WGSL/GLSL shader
// integration tests across JS and WasmGC (plus native on `--all-targets`).

import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(__dirname, "../../..");
const JENEVELLE_DIR = path.join(REPO_ROOT, "libs/jenevelle");

const EXPECTED_PINS = {
  "tools/jenevelle-v5-qa/material/fixture-schema.json":
    "7794131c345797f6e9b559095f5691f01f3bc7ae45a943b1ca9b73e4d6fea472",
  "tools/jenevelle-v5-qa/shader/abi-descriptor.json":
    "3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146",
  "tools/jenevelle-v5-qa/shader/abi-vectors.json":
    "48a3db5e3a3e1a2dde4ef4fc47b364f55239e099b1205b48de39c6d580494f1c",
};

const OWNED_REQS = [
  "SWB5-001",
  "SWB5-002",
  "SWB5-003",
  "SWB5-005",
  "SWB5-006",
  "SWB5-007",
  "SWB5-008",
  "SWB5-010",
];

function sha256File(relPath) {
  const full = path.join(REPO_ROOT, relPath);
  return crypto.createHash("sha256").update(fs.readFileSync(full)).digest("hex");
}

function buildMoonEnv() {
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
    /Total tests:\s*(\d+),\s*passed:\s*(\d+),\s*failed:\s*(\d+)/,
  );
  if (!m) return null;
  return {
    total: Number(m[1]),
    passed: Number(m[2]),
    failed: Number(m[3]),
  };
}

function runMoonTestsForReq(reqId, targets, scratchDir) {
  const env = buildMoonEnv();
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
          "hoskinson/jenevelle/v5_material",
          "-f",
          `*${reqId}*`,
        ],
        {
          cwd: JENEVELLE_DIR,
          env,
          encoding: "utf8",
          stdio: ["ignore", "pipe", "pipe"],
        },
      );
    } catch (err) {
      const combined = `${err.stdout || ""}\n${err.stderr || ""}`.trim();
      return {
        ok: false,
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
        error: `moon test (${tgt}) for ${reqId} unexpected counts: ${JSON.stringify(parsed)}`,
        perTarget,
      };
    }
    perTarget[tgt] = parsed;
  }
  return { ok: true, perTarget };
}

function runN02ShaderVerifier() {
  const verifier = path.join(
    REPO_ROOT,
    "tools/jenevelle-v5-qa/shader/verify-shader-abi.mjs",
  );
  if (!fs.existsSync(verifier)) {
    return { ok: false, error: `missing ${verifier}` };
  }
  try {
    const out = execFileSync("node", [verifier], {
      cwd: REPO_ROOT,
      env: buildMoonEnv(),
      encoding: "utf8",
      stdio: ["ignore", "pipe", "pipe"],
    });
    const parsed = JSON.parse(out);
    return {
      ok: parsed.verdict === "passed",
      verdict: parsed.verdict,
      checks_passed: parsed.checks_passed,
      checks_total: parsed.checks_total,
    };
  } catch (err) {
    return {
      ok: false,
      error: `verify-shader-abi.mjs failed: ${err.stderr || err.message}`,
    };
  }
}

function verifySchemaCoverage(schema, reqId) {
  const pos = (schema.positive_fixtures || []).filter(
    (f) => f.requirement === reqId,
  );
  const neg = (schema.negative_fixtures || []).filter(
    (f) => f.requirement === reqId,
  );
  const mut = (schema.semantic_mutant_controls || []).filter(
    (f) => f.requirement === reqId,
  );
  // Every owned requirement must have >=1 positive fixture AND >=1 negative or mutant control
  // (SWB5-006 negative controls also share SWB5-010 IOR/attenuationDistance refusal fixtures).
  const hasNegOrMut =
    neg.length > 0 ||
    mut.length > 0 ||
    (reqId === "SWB5-006" &&
      (schema.negative_fixtures || []).some(
        (f) => f.field === "ior" || f.field === "attenuationDistance",
      ));
  return {
    ok: pos.length >= 1 && hasNegOrMut,
    positive_count: pos.length,
    negative_count: neg.length,
    mutant_count: mut.length,
  };
}

function main() {
  const args = process.argv.slice(2);
  let checkReq = null;
  let jsonOut = false;
  let allTargets = false;
  let customScratch = null;
  for (let i = 0; i < args.length; i++) {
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
      console.error(`Usage: ${path.basename(process.argv[1])} --check <SWB5-001..003|005..008|010|ALL> [--all-targets] [--json]`);
      process.exit(64);
    }
  }
  if (!checkReq || (checkReq !== "ALL" && !OWNED_REQS.includes(checkReq))) {
    console.error(`Unknown or unsupported N01 material requirement ID: ${checkReq || "(empty)"}`);
    process.exit(64);
  }

  // 1. Verify frozen Wave 1 pins read-only
  const pinResults = {};
  for (const [rel, expected] of Object.entries(EXPECTED_PINS)) {
    const actual = sha256File(rel);
    pinResults[rel] = { expected, actual, ok: actual === expected };
    if (actual !== expected) {
      const msg = `Frozen digest mismatch on ${rel}: expected ${expected}, got ${actual}`;
      if (jsonOut) {
        console.log(JSON.stringify({ verdict: "failed", evidence_tier: "L0", error: msg, pins: pinResults }, null, 2));
      } else {
        console.error(`verdict=failed requirement=${checkReq} tier=L0 reason=frozen_digest_mismatch file=${rel}`);
      }
      process.exit(1);
    }
  }

  const schema = JSON.parse(
    fs.readFileSync(
      path.join(REPO_ROOT, "tools/jenevelle-v5-qa/material/fixture-schema.json"),
      "utf8",
    ),
  );

  // 2. Verify N02 shader ABI & dual WGSL/GLSL generator invariants
  const shaderAbi = runN02ShaderVerifier();
  if (!shaderAbi.ok) {
    if (jsonOut) {
      console.log(JSON.stringify({ verdict: "failed", evidence_tier: "L0", shader_abi: shaderAbi }, null, 2));
    } else {
      console.error(`verdict=failed requirement=${checkReq} tier=L0 reason=n02_shader_abi_failed`);
    }
    process.exit(1);
  }

  const targets = allTargets ? ["js", "native", "wasm-gc"] : ["js", "wasm-gc"];
  const reqList = checkReq === "ALL" ? OWNED_REQS : [checkReq];
  const ownedScratch =
    customScratch === null
      ? `/home/charl/.cache/ai-scratch/v5-mat-qa-${process.pid}`
      : null;
  const scratchDir = customScratch || ownedScratch;
  fs.mkdirSync(scratchDir, { recursive: true });

  let exitCode = 1;
  try {
    const reqReports = {};
    let allPassed = true;
    for (const r of reqList) {
      const cov = verifySchemaCoverage(schema, r);
      const moonRes = runMoonTestsForReq(r, targets, scratchDir);
      const ok = cov.ok && moonRes.ok;
      if (!ok) allPassed = false;
      reqReports[r] = {
        requirement_id: r,
        verdict: ok ? "passed" : "failed",
        evidence_tier: "L0",
        schema_coverage: cov,
        moon_tests: moonRes,
      };
    }

    const summary = {
      schema: "jenevelle-v5-n01-material-qa/1",
      verdict: allPassed ? "passed" : "failed",
      evidence_tier: "L0",
      targets,
      pins: pinResults,
      shader_abi: shaderAbi,
      results: reqReports,
    };

    if (jsonOut) {
      console.log(JSON.stringify(summary, null, 2));
    } else if (checkReq !== "ALL") {
      const rep = reqReports[checkReq];
      const countJs = rep.moon_tests.perTarget?.js?.passed ?? 0;
      const countWasm = rep.moon_tests.perTarget?.["wasm-gc"]?.passed ?? 0;
      console.log(
        `verdict=${rep.verdict} requirement=${checkReq} capability=pbr-materials-and-extensions tier=L0 targets=${targets.join(",")} js_passed=${countJs} wasm_gc_passed=${countWasm} shader_abi=${shaderAbi.verdict}`,
      );
    } else {
      console.log(
        `verdict=${summary.verdict} requirement=ALL capability=pbr-materials-and-extensions tier=L0 passed=${reqList.filter((r) => reqReports[r].verdict === "passed").length}/${reqList.length} shader_abi=${shaderAbi.verdict}`,
      );
    }
    exitCode = allPassed ? 0 : 1;
  } finally {
    if (ownedScratch && ownedScratch.startsWith("/home/charl/.cache/ai-scratch/v5-mat-qa-")) {
      fs.rmSync(ownedScratch, { recursive: true, force: true });
    }
  }
  process.exit(exitCode);
}

main();
