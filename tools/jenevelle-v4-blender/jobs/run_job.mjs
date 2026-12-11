#!/usr/bin/env node
import { spawn, spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  canonicalizeGlb,
  computeSpecInputDigest,
  sha256File,
  snapshotDirTree,
} from "./canonicalize.mjs";
import {
  JobLedger,
  authorizeAuthoringScript,
  createJobEnvelope,
  validateInspectionRequest,
  validateProfile,
  validateSceneSpec,
} from "./job_state.mjs";

const JOBS_ROOT = path.dirname(fileURLToPath(import.meta.url));
const DEFAULT_PROFILE_PATH = path.join(JOBS_ROOT, "profile.json");
const DEFAULT_SPEC_PATH = path.join(JOBS_ROOT, "scene_spec_fixture.json");
const SCRATCH_BASE = path.join(os.homedir(), ".cache", "ai-scratch", "v4-blender-jobs");

function makeIsolatedTempDir(prefix) {
  fs.mkdirSync(SCRATCH_BASE, { recursive: true });
  return fs.mkdtempSync(path.join(SCRATCH_BASE, `${prefix}-`));
}

function safeRemoveTempDir(dirPath) {
  const resolved = path.resolve(dirPath);
  const base = path.resolve(SCRATCH_BASE);
  if (!resolved.startsWith(base + path.sep)) {
    throw new Error(`Refusing to delete path outside scratch base: ${resolved}`);
  }
  fs.rmSync(resolved, { recursive: true, force: true });
}

function buildBlenderCommand(profile, scriptAbsPath, scriptArgs) {
  const memMax = profile.memory_cap?.memory_max || "4G";
  const swapMax = profile.memory_cap?.memory_swap_max || "2G";
  const blenderExec = profile.blender.executable;
  const cmd = "systemd-run";
  const args = [
    "--user",
    "--scope",
    "-p",
    `MemoryMax=${memMax}`,
    "-p",
    `MemorySwapMax=${swapMax}`,
    "--",
    blenderExec,
    "--background",
    "--factory-startup",
    "--python-exit-code",
    "1",
    "--python",
    scriptAbsPath,
    "--",
    ...scriptArgs,
  ];
  return { cmd, args };
}

function runBlenderSync(profile, scriptAbsPath, scriptArgs, cwd) {
  fs.mkdirSync(cwd, { recursive: true });
  const { cmd, args } = buildBlenderCommand(profile, scriptAbsPath, scriptArgs);
  const res = spawnSync(cmd, args, {
    cwd,
    encoding: "utf8",
    maxBuffer: 16 * 1024 * 1024,
    env: {
      ...process.env,
      LC_ALL: "C",
      TZ: "UTC",
      PYTHONHASHSEED: "0",
      PYTHONDONTWRITEBYTECODE: "1",
    },
  });
  return {
    command: [cmd, ...args],
    exit_code: res.status ?? (res.error ? 127 : 1),
    signal: res.signal ?? null,
    stdout: res.stdout || "",
    stderr: res.stderr || "",
    error: res.error ? String(res.error.message || res.error) : null,
  };
}

function spawnBlenderAsync(profile, scriptAbsPath, scriptArgs, cwd) {
  fs.mkdirSync(cwd, { recursive: true });
  const { cmd, args } = buildBlenderCommand(profile, scriptAbsPath, scriptArgs);
  const child = spawn(cmd, args, {
    cwd,
    stdio: ["ignore", "pipe", "pipe"],
    env: {
      ...process.env,
      LC_ALL: "C",
      TZ: "UTC",
      PYTHONHASHSEED: "0",
      PYTHONDONTWRITEBYTECODE: "1",
    },
  });
  let stdout = "";
  let stderr = "";
  child.stdout.on("data", (chunk) => {
    stdout += chunk.toString("utf8");
  });
  child.stderr.on("data", (chunk) => {
    stderr += chunk.toString("utf8");
  });
  const done = new Promise((resolve) => {
    child.on("close", (code, signal) => {
      resolve({
        command: [cmd, ...args],
        exit_code: code ?? 1,
        signal: signal ?? null,
        stdout,
        stderr,
      });
    });
  });
  return { child, done };
}

function extractMarkedJson(stdout, prefix) {
  for (const line of stdout.split(/\r?\n/)) {
    if (line.startsWith(prefix)) {
      return JSON.parse(line.slice(prefix.length));
    }
  }
  return null;
}

function readStageTrace(stagingDir) {
  const tracePath = path.join(stagingDir, "stage_trace.json");
  if (!fs.existsSync(tracePath)) return null;
  try {
    return JSON.parse(fs.readFileSync(tracePath, "utf8"));
  } catch {
    return null;
  }
}

function executeAuthoringAttempt({
  profileValidation,
  specPath,
  assetsRoot,
  envelope,
  scriptEntry,
  faultMode = "",
}) {
  const scriptArgs = [
    "--spec",
    specPath,
    "--assets-root",
    assetsRoot,
    "--output-dir",
    envelope.staging_dir,
  ];
  if (faultMode) {
    scriptArgs.push("--fault-mode", faultMode);
  }
  const run = runBlenderSync(
    profileValidation.profile,
    scriptEntry.abs_path,
    scriptArgs,
    envelope.work_dir
  );
  const trace = readStageTrace(envelope.staging_dir);

  if (run.exit_code !== 0) {
    return {
      blender_spawned: true,
      exit_code: run.exit_code,
      attempt: envelope.attempt,
      cancellation_epoch: envelope.cancellation_epoch,
      source_input_digest: envelope.input_digest,
      verdict: "failed",
      stage: trace?.failed_stage || "unknown",
      diagnostics: {
        reason: trace?.error_message || "blender_process_failed",
        error_type: trace?.error_type || "ProcessExitError",
        blender_exit_code: run.exit_code,
        completed_stages: trace?.completed_stages || [],
        stderr_tail: run.stderr.trim().split(/\r?\n/).slice(-5),
      },
      trace,
    };
  }

  const metaPath = path.join(envelope.staging_dir, "asymmetric_rig_meta.json");
  const glbPath = path.join(envelope.staging_dir, "asymmetric_rig.glb");
  const blendPath = path.join(envelope.staging_dir, "asymmetric_rig.blend");
  const canonicalMetaSha = sha256File(metaPath);
  const glbInfo = canonicalizeGlb(glbPath);

  return {
    blender_spawned: true,
    exit_code: 0,
    attempt: envelope.attempt,
    cancellation_epoch: envelope.cancellation_epoch,
    source_input_digest: envelope.input_digest,
    verdict: "passed",
    stage: "export",
    diagnostics: { reason: "ok", completed_stages: trace?.completed_stages || [] },
    canonical_meta_sha256: canonicalMetaSha,
    canonical_glb_sha256: glbInfo.canonical_glb_sha256,
    raw_glb_sha256: glbInfo.raw_glb_sha256,
    glb_info: glbInfo,
    blend_path: blendPath,
    glb_path: glbPath,
    meta_path: metaPath,
    trace,
  };
}

function executeInspectionBoundary(profileValidation, request, cwd) {
  const reqCheck = validateInspectionRequest(request);
  if (!reqCheck.ok) {
    return reqCheck;
  }
  const inspectScript = profileValidation.verified_scripts["inspect_blend"];
  if (!inspectScript || inspectScript.role !== "inspection") {
    return {
      ok: false,
      error_code: "inspection_script_missing",
      reason: "Pinned read-only inspection script unavailable",
      job_created: false,
      blender_spawned: false,
    };
  }
  // Re-verify script digest before spawning Blender
  const liveSha = sha256File(inspectScript.abs_path);
  if (liveSha !== inspectScript.sha256) {
    return {
      ok: false,
      error_code: "script_digest_mismatch",
      reason: "Read-only inspection script digest mismatch",
      job_created: false,
      blender_spawned: false,
    };
  }

  const scriptArgs = ["--mode", reqCheck.mode];
  if (reqCheck.mode === "blend") {
    scriptArgs.push("--blend", reqCheck.blend_path);
  }
  const run = runBlenderSync(
    profileValidation.profile,
    inspectScript.abs_path,
    scriptArgs,
    cwd
  );
  if (run.exit_code !== 0) {
    return {
      ok: false,
      error_code: "inspection_failed",
      reason: run.stderr.trim().split(/\r?\n/).slice(-3).join(" | "),
      job_created: false,
      blender_spawned: true,
    };
  }
  const payload = extractMarkedJson(run.stdout, "JENEVELLE_INSPECT_JSON:");
  return {
    ok: payload !== null && payload.read_only === true,
    job_created: false,
    blender_spawned: true,
    payload,
  };
}

function assert(cond, msg) {
  if (!cond) {
    throw new Error(`ASSERTION FAILED: ${msg}`);
  }
}

// =========================================================================
// Requirement Checks: SWB4-201 .. SWB4-206
// =========================================================================

async function checkSWB4_201() {
  const tmp = makeIsolatedTempDir("swb4-201");
  try {
    // Positive control: validate pinned profile + versioned scene spec -> frozen envelope
    const pv = validateProfile(DEFAULT_PROFILE_PATH, JOBS_ROOT);
    assert(pv.ok, `Profile validation failed: ${JSON.stringify(pv)}`);

    const sv = validateSceneSpec(DEFAULT_SPEC_PATH, JOBS_ROOT);
    assert(sv.ok, `Scene spec validation failed: ${JSON.stringify(sv)}`);

    const auth = authorizeAuthoringScript(pv, { script_id: "author_pipeline" });
    assert(auth.ok, `Authoring script authorization failed: ${JSON.stringify(auth)}`);

    const env = createJobEnvelope({
      jobId: "job-swb4-201-pos",
      attempt: 1,
      cancellationEpoch: 0,
      specValidation: sv,
      profileValidation: pv,
      scriptEntry: auth.script,
      workDir: path.join(tmp, "work"),
      stagingDir: path.join(tmp, "staging"),
      publishDir: path.join(tmp, "publish"),
    });

    assert(Object.isFrozen(env) && Object.isFrozen(env.blender) && Object.isFrozen(env.script_digests), "Job envelope must be deeply frozen/immutable");
    assert(env.scene_revision === "rev-0001", "Envelope scene_revision mismatch");
    assert(env.clip_id === "walk_cycle_01", "Envelope clip_id mismatch");
    assert(env.seed === 42, "Envelope seed mismatch");
    assert(env.rate.num === 24 && env.rate.den === 1, "Envelope rational rate mismatch");
    assert(env.profile_id === "blender-5.3.0-odin-release", `Expected approved profile blender-5.3.0-odin-release, got ${env.profile_id}`);
    assert(
      pv.profile.compatibility_targets?.["blender-5.2-lts-baseline"]?.status === "unknown",
      "Separate blender-5.2-lts-baseline compatibility claim must stay 'unknown' on odin"
    );
    assert(env.blender.version === "5.3.0", "Envelope Blender version mismatch");
    assert(env.blender.sha256 === pv.blender_sha256, "Envelope Blender SHA-256 mismatch");
    assert(
      Object.keys(env.script_digests).length >= 8,
      "Envelope must bind all pinned script digests"
    );
    assert(
      env.asset_digests["asymmetric_rig_palette_v1"] ===
        sv.verified_assets["asymmetric_rig_palette_v1"].sha256,
      "Envelope must bind verified asset digests"
    );

    // Negative control A (spec.md): referenced asset bytes differ from declared digest -> identity_failure BEFORE Blender spawns
    const badAssetRoot = path.join(tmp, "bad-asset-root");
    fs.mkdirSync(path.join(badAssetRoot, "assets"), { recursive: true });
    const origAsset = fs.readFileSync(
      path.join(JOBS_ROOT, "assets", "asymmetric_rig_palette.json"),
      "utf8"
    );
    fs.writeFileSync(
      path.join(badAssetRoot, "assets", "asymmetric_rig_palette.json"),
      origAsset.replace("0.42", "0.99"),
      "utf8"
    );
    const negAsset = validateSceneSpec(DEFAULT_SPEC_PATH, badAssetRoot);
    assert(!negAsset.ok, "Mutated asset bytes MUST be rejected");
    assert(
      negAsset.error_code === "identity_failure",
      `Expected identity_failure for mutated asset, got ${negAsset.error_code}`
    );
    assert(
      negAsset.blender_spawned === false,
      "Asset digest mismatch MUST reject before spawning Blender"
    );

    // Negative control B (brief): malformed / unversioned scene spec -> validation_failure BEFORE Blender spawns
    const badSpecPath = path.join(tmp, "malformed_spec.json");
    const malformed = JSON.parse(fs.readFileSync(DEFAULT_SPEC_PATH, "utf8"));
    delete malformed.scene_revision;
    malformed.rate = { num: 0, den: 1 };
    fs.writeFileSync(badSpecPath, JSON.stringify(malformed), "utf8");
    const negMalformed = validateSceneSpec(badSpecPath, JOBS_ROOT);
    assert(!negMalformed.ok, "Malformed/unversioned scene spec MUST be rejected");
    assert(
      negMalformed.error_code === "validation_failure",
      `Expected validation_failure, got ${negMalformed.error_code}`
    );
    assert(
      negMalformed.blender_spawned === false,
      "Malformed spec MUST reject before spawning Blender"
    );

    // Negative control C: tampered Blender binary SHA-256 in profile -> identity_failure BEFORE Blender spawns
    const badProfilePath = path.join(tmp, "bad_profile.json");
    const badProfile = JSON.parse(fs.readFileSync(DEFAULT_PROFILE_PATH, "utf8"));
    badProfile.blender.sha256 = "0".repeat(64);
    fs.writeFileSync(badProfilePath, JSON.stringify(badProfile), "utf8");
    const negProfile = validateProfile(badProfilePath, JOBS_ROOT);
    assert(!negProfile.ok && negProfile.error_code === "identity_failure", "Tampered Blender SHA-256 MUST fail");
    assert(negProfile.blender_spawned === false, "Tampered profile MUST reject before spawning Blender");

    return {
      requirement: "SWB4-201",
      verdict: "passed",
      positive_control: {
        profile_id: env.profile_id,
        blender_5_2_lts_status: pv.profile.compatibility_targets["blender-5.2-lts-baseline"].status,
        envelope_digest: env.envelope_digest,
        input_digest: env.input_digest,
        blender_version: env.blender.version,
        blender_sha256: env.blender.sha256,
        pinned_script_count: Object.keys(env.script_digests).length,
      },
      negative_controls: {
        mutated_asset_bytes: {
          rejected: !negAsset.ok,
          error_code: negAsset.error_code,
          blender_spawned: negAsset.blender_spawned,
        },
        malformed_unversioned_spec: {
          rejected: !negMalformed.ok,
          error_code: negMalformed.error_code,
          blender_spawned: negMalformed.blender_spawned,
        },
        tampered_blender_sha256: {
          rejected: !negProfile.ok,
          error_code: negProfile.error_code,
          blender_spawned: negProfile.blender_spawned,
        },
      },
    };
  } finally {
    safeRemoveTempDir(tmp);
  }
}

async function checkSWB4_202() {
  const tmp = makeIsolatedTempDir("swb4-202");
  try {
    const pv = validateProfile(DEFAULT_PROFILE_PATH, JOBS_ROOT);
    assert(pv.ok, "Profile validation failed");
    const sv = validateSceneSpec(DEFAULT_SPEC_PATH, JOBS_ROOT);
    assert(sv.ok, "Scene spec validation failed");
    const auth = authorizeAuthoringScript(pv, { script_id: "author_pipeline" });
    assert(auth.ok, "Script authorization failed");

    // Positive control: execute real Blender 5.3.0 twice in two fresh isolated workspaces with same seed
    const env1 = createJobEnvelope({
      jobId: "job-swb4-202-run1",
      attempt: 1,
      cancellationEpoch: 0,
      specValidation: sv,
      profileValidation: pv,
      scriptEntry: auth.script,
      workDir: path.join(tmp, "ws-a", "work"),
      stagingDir: path.join(tmp, "ws-a", "staging"),
      publishDir: path.join(tmp, "ws-a", "publish"),
    });
    const env2 = createJobEnvelope({
      jobId: "job-swb4-202-run2",
      attempt: 1,
      cancellationEpoch: 0,
      specValidation: sv,
      profileValidation: pv,
      scriptEntry: auth.script,
      workDir: path.join(tmp, "ws-b", "work"),
      stagingDir: path.join(tmp, "ws-b", "staging"),
      publishDir: path.join(tmp, "ws-b", "publish"),
    });

    const ledger = new JobLedger(path.join(tmp, "ledger.json"));
    ledger.registerJobAttempt(env1);
    ledger.registerJobAttempt(env2);

    const r1 = executeAuthoringAttempt({
      profileValidation: pv,
      specPath: DEFAULT_SPEC_PATH,
      assetsRoot: JOBS_ROOT,
      envelope: env1,
      scriptEntry: auth.script,
    });
    assert(r1.exit_code === 0 && r1.verdict === "passed", `Run 1 failed: ${JSON.stringify(r1)}`);

    const r2 = executeAuthoringAttempt({
      profileValidation: pv,
      specPath: DEFAULT_SPEC_PATH,
      assetsRoot: JOBS_ROOT,
      envelope: env2,
      scriptEntry: auth.script,
    });
    assert(r2.exit_code === 0 && r2.verdict === "passed", `Run 2 failed: ${JSON.stringify(r2)}`);

    assert(
      r1.canonical_meta_sha256 === r2.canonical_meta_sha256,
      `Canonical scene meta mismatch across fresh runs: ${r1.canonical_meta_sha256} vs ${r2.canonical_meta_sha256}`
    );
    assert(
      r1.canonical_glb_sha256 === r2.canonical_glb_sha256,
      `Canonical GLB digest mismatch across fresh runs: ${r1.canonical_glb_sha256} vs ${r2.canonical_glb_sha256}`
    );

    const settle1 = ledger.settleAttempt(env1.job_id, r1);
    assert(settle1.accepted && settle1.published, "Accepted attempt 1 must settle");

    // Negative control A (spec.md): headless script invoking unavailable UI-only operator context
    const envUiFail = createJobEnvelope({
      jobId: "job-swb4-202-ui-neg",
      attempt: 1,
      cancellationEpoch: 0,
      specValidation: sv,
      profileValidation: pv,
      scriptEntry: auth.script,
      workDir: path.join(tmp, "ws-ui-fail", "work"),
      stagingDir: path.join(tmp, "ws-ui-fail", "staging"),
      publishDir: path.join(tmp, "ws-ui-fail", "publish"),
    });
    ledger.registerJobAttempt(envUiFail);
    const rUiFail = executeAuthoringAttempt({
      profileValidation: pv,
      specPath: DEFAULT_SPEC_PATH,
      assetsRoot: JOBS_ROOT,
      envelope: envUiFail,
      scriptEntry: auth.script,
      faultMode: "ui_context_failure",
    });
    assert(rUiFail.exit_code !== 0 && rUiFail.verdict === "failed", "UI-only headless operator MUST fail");
    assert(rUiFail.stage === "bake", `Expected failing stage 'bake', got ${rUiFail.stage}`);
    assert(
      /view3d/i.test(rUiFail.diagnostics.reason),
      `Expected view3d poll error in reason, got: ${rUiFail.diagnostics.reason}`
    );
    const settleUiFail = ledger.settleAttempt(envUiFail.job_id, rUiFail);
    assert(settleUiFail.accepted && !settleUiFail.published, "UI failure must withhold publishable result");
    assert(
      snapshotDirTree(envUiFail.publish_dir).length === 0,
      "Failed UI-context run must leave publish_dir completely empty"
    );

    // Negative control B (brief): different seed (43 vs 42) produces different canonical digest
    const diffSeedSpec = JSON.parse(fs.readFileSync(DEFAULT_SPEC_PATH, "utf8"));
    diffSeedSpec.seed = 43;
    diffSeedSpec.input_digest = computeSpecInputDigest(diffSeedSpec);
    const diffSeedPath = path.join(tmp, "scene_spec_seed43.json");
    fs.writeFileSync(diffSeedPath, JSON.stringify(diffSeedSpec, null, 2), "utf8");
    const sv43 = validateSceneSpec(diffSeedPath, JOBS_ROOT);
    assert(sv43.ok, `Seed 43 spec must validate: ${JSON.stringify(sv43)}`);

    const env43 = createJobEnvelope({
      jobId: "job-swb4-202-seed43",
      attempt: 1,
      cancellationEpoch: 0,
      specValidation: sv43,
      profileValidation: pv,
      scriptEntry: auth.script,
      workDir: path.join(tmp, "ws-seed43", "work"),
      stagingDir: path.join(tmp, "ws-seed43", "staging"),
      publishDir: path.join(tmp, "ws-seed43", "publish"),
    });
    const r43 = executeAuthoringAttempt({
      profileValidation: pv,
      specPath: diffSeedPath,
      assetsRoot: JOBS_ROOT,
      envelope: env43,
      scriptEntry: auth.script,
    });
    assert(r43.exit_code === 0 && r43.verdict === "passed", "Seed 43 authoring must succeed");
    assert(
      r43.canonical_meta_sha256 !== r1.canonical_meta_sha256,
      "Different seed MUST produce a different canonical meta digest"
    );
    assert(
      r43.canonical_glb_sha256 !== r1.canonical_glb_sha256,
      "Different seed MUST produce a different canonical GLB digest"
    );

    return {
      requirement: "SWB4-202",
      verdict: "passed",
      positive_control: {
        run1_canonical_meta_sha256: r1.canonical_meta_sha256,
        run2_canonical_meta_sha256: r2.canonical_meta_sha256,
        meta_byte_identical: r1.canonical_meta_sha256 === r2.canonical_meta_sha256,
        run1_canonical_glb_sha256: r1.canonical_glb_sha256,
        run2_canonical_glb_sha256: r2.canonical_glb_sha256,
        glb_canonical_identical: r1.canonical_glb_sha256 === r2.canonical_glb_sha256,
        glb_raw_byte_identical: r1.raw_glb_sha256 === r2.raw_glb_sha256,
      },
      negative_controls: {
        headless_ui_operator_context: {
          failed_as_expected: rUiFail.exit_code !== 0,
          failed_stage: rUiFail.stage,
          reason: rUiFail.diagnostics.reason,
          published: settleUiFail.published,
          publish_dir_files: snapshotDirTree(envUiFail.publish_dir).length,
        },
        different_seed_divergence: {
          seed_a: 42,
          seed_b: 43,
          meta_digest_changed: r43.canonical_meta_sha256 !== r1.canonical_meta_sha256,
          glb_digest_changed: r43.canonical_glb_sha256 !== r1.canonical_glb_sha256,
          seed43_canonical_meta_sha256: r43.canonical_meta_sha256,
        },
      },
    };
  } finally {
    safeRemoveTempDir(tmp);
  }
}

async function checkSWB4_203() {
  const tmp = makeIsolatedTempDir("swb4-203");
  try {
    const pv = validateProfile(DEFAULT_PROFILE_PATH, JOBS_ROOT);
    assert(pv.ok, "Profile validation failed");
    const sv = validateSceneSpec(DEFAULT_SPEC_PATH, JOBS_ROOT);
    assert(sv.ok, "Scene spec validation failed");
    const auth = authorizeAuthoringScript(pv, { script_id: "author_pipeline" });
    assert(auth.ok, "Authoring script authorization failed");
    const verifyScript = pv.verified_scripts["verify_slotted_reopen"];
    assert(verifyScript, "verify_slotted_reopen script missing from profile");

    // Step 1: Author fresh .blend in Blender 5.3.0 with slotted action (2 disjoint rigs + 2 equal-display-name slots)
    const env = createJobEnvelope({
      jobId: "job-swb4-203-author",
      attempt: 1,
      cancellationEpoch: 0,
      specValidation: sv,
      profileValidation: pv,
      scriptEntry: auth.script,
      workDir: path.join(tmp, "author-work"),
      stagingDir: path.join(tmp, "author-staging"),
      publishDir: path.join(tmp, "author-publish"),
    });
    const authored = executeAuthoringAttempt({
      profileValidation: pv,
      specPath: DEFAULT_SPEC_PATH,
      assetsRoot: JOBS_ROOT,
      envelope: env,
      scriptEntry: auth.script,
    });
    assert(authored.exit_code === 0, `Authoring failed: ${JSON.stringify(authored)}`);

    // Step 2 (Positive control): Reopen .blend in a FRESH Blender 5.3.0 process and traverse action->layer->strip->channelbag(slot)
    const verifyRun = runBlenderSync(
      pv.profile,
      verifyScript.abs_path,
      ["--blend", authored.blend_path, "--spec", DEFAULT_SPEC_PATH, "--mode", "verify"],
      path.join(tmp, "reopen-verify")
    );
    const verifyPayload = extractMarkedJson(verifyRun.stdout, "JENEVELLE_SLOTTED_RESULT:");
    assert(
      verifyRun.exit_code === 0 && verifyPayload?.ok === true,
      `Reopen slotted verification failed: ${JSON.stringify(verifyPayload)} stderr=${verifyRun.stderr}`
    );
    assert(
      verifyPayload.verified_bindings.length === 4,
      `Expected 4 verified slotted bindings, got ${verifyPayload.verified_bindings.length}`
    );

    // Negative control A (spec.md): Mutant adapter flattening slot IDs by display name -> detects collision on SharedTarget
    const flatRun = runBlenderSync(
      pv.profile,
      verifyScript.abs_path,
      [
        "--blend",
        authored.blend_path,
        "--spec",
        DEFAULT_SPEC_PATH,
        "--mode",
        "mutant_flatten_display_name",
      ],
      path.join(tmp, "reopen-flat")
    );
    const flatPayload = extractMarkedJson(flatRun.stdout, "JENEVELLE_SLOTTED_RESULT:");
    assert(flatRun.exit_code !== 0 && flatPayload?.ok === false, "Display-name flattening mutant MUST fail");
    assert(
      flatPayload.collisions.some((c) => c.code === "slot_display_name_collision" && c.flattened_name === "SharedTarget"),
      `Expected slot_display_name_collision on SharedTarget, got ${JSON.stringify(flatPayload)}`
    );

    // Negative control B (brief): Unbound action slot on RigSecondary -> rejected
    const unbindRun = runBlenderSync(
      pv.profile,
      verifyScript.abs_path,
      ["--blend", authored.blend_path, "--spec", DEFAULT_SPEC_PATH, "--mode", "mutant_unbind_slot"],
      path.join(tmp, "reopen-unbind")
    );
    const unbindPayload = extractMarkedJson(unbindRun.stdout, "JENEVELLE_SLOTTED_RESULT:");
    assert(unbindRun.exit_code !== 0 && unbindPayload?.ok === false, "Unbound slot mutant MUST fail");
    assert(
      unbindPayload.errors.some((e) => e.code === "unbound_action_slot"),
      `Expected unbound_action_slot, got ${JSON.stringify(unbindPayload)}`
    );

    // Negative control C (brief): Missing declared slot -> rejected
    const missingRun = runBlenderSync(
      pv.profile,
      verifyScript.abs_path,
      ["--blend", authored.blend_path, "--spec", DEFAULT_SPEC_PATH, "--mode", "mutant_missing_slot"],
      path.join(tmp, "reopen-missing")
    );
    const missingPayload = extractMarkedJson(missingRun.stdout, "JENEVELLE_SLOTTED_RESULT:");
    assert(missingRun.exit_code !== 0 && missingPayload?.ok === false, "Missing slot mutant MUST fail");
    assert(
      missingPayload.errors.some((e) => e.code === "missing_action_slot"),
      `Expected missing_action_slot, got ${JSON.stringify(missingPayload)}`
    );

    // Negative control D (brief): Mismatched clip ID -> rejected
    const clipRun = runBlenderSync(
      pv.profile,
      verifyScript.abs_path,
      ["--blend", authored.blend_path, "--spec", DEFAULT_SPEC_PATH, "--mode", "mutant_mismatch_clip"],
      path.join(tmp, "reopen-clip")
    );
    const clipPayload = extractMarkedJson(clipRun.stdout, "JENEVELLE_SLOTTED_RESULT:");
    assert(clipRun.exit_code !== 0 && clipPayload?.ok === false, "Mismatched clip_id mutant MUST fail");
    assert(
      clipPayload.errors.some((e) => e.code === "clip_id_mismatch"),
      `Expected clip_id_mismatch, got ${JSON.stringify(clipPayload)}`
    );

    return {
      requirement: "SWB4-203",
      verdict: "passed",
      positive_control: {
        action_name: verifyPayload.action_name,
        clip_id: verifyPayload.clip_id,
        verified_binding_count: verifyPayload.verified_bindings.length,
        identities: verifyPayload.verified_bindings.map((b) => b.identity),
      },
      negative_controls: {
        display_name_flatten_collision: {
          detected: !flatPayload.ok,
          collision_code: flatPayload.collisions[0]?.code,
          flattened_name: flatPayload.collisions[0]?.flattened_name,
          first_slot: flatPayload.collisions[0]?.first_slot?.slot_identifier,
          colliding_slot: flatPayload.collisions[0]?.colliding_slot?.slot_identifier,
        },
        unbound_slot: {
          detected: !unbindPayload.ok,
          error_code: unbindPayload.errors[0]?.code,
        },
        missing_slot: {
          detected: !missingPayload.ok,
          error_code: missingPayload.errors[0]?.code,
        },
        mismatched_clip_id: {
          detected: !clipPayload.ok,
          error_code: clipPayload.errors[0]?.code,
        },
      },
    };
  } finally {
    safeRemoveTempDir(tmp);
  }
}

async function checkSWB4_204() {
  const tmp = makeIsolatedTempDir("swb4-204");
  try {
    const pv = validateProfile(DEFAULT_PROFILE_PATH, JOBS_ROOT);
    assert(pv.ok, "Profile validation failed");
    const sv = validateSceneSpec(DEFAULT_SPEC_PATH, JOBS_ROOT);
    assert(sv.ok, "Scene spec validation failed");
    const auth = authorizeAuthoringScript(pv, { script_id: "author_pipeline" });
    assert(auth.ok, "Script authorization failed");
    const ledger = new JobLedger(path.join(tmp, "ledger.json"));

    // Positive control: active job attempt 1, epoch 0 settles ONCE into publish_dir; duplicate settlement rejected
    const posEnv = createJobEnvelope({
      jobId: "job-swb4-204-active",
      attempt: 1,
      cancellationEpoch: 0,
      specValidation: sv,
      profileValidation: pv,
      scriptEntry: auth.script,
      workDir: path.join(tmp, "pos", "work"),
      stagingDir: path.join(tmp, "pos", "staging"),
      publishDir: path.join(tmp, "pos", "publish"),
    });
    ledger.registerJobAttempt(posEnv);
    const posRes = executeAuthoringAttempt({
      profileValidation: pv,
      specPath: DEFAULT_SPEC_PATH,
      assetsRoot: JOBS_ROOT,
      envelope: posEnv,
      scriptEntry: auth.script,
    });
    assert(posRes.exit_code === 0, "Active job execution failed");
    const settleOnce = ledger.settleAttempt(posEnv.job_id, posRes);
    assert(settleOnce.accepted && settleOnce.published, "Active attempt must settle once");
    const settleDup = ledger.settleAttempt(posEnv.job_id, posRes);
    assert(!settleDup.accepted && settleDup.code === "attempt_already_terminal", "Duplicate settlement MUST be rejected");

    // Negative control A: Cancel while real Blender process is running; Blender finishes late -> settlement gate MUST refuse publish
    const cancelEnv = createJobEnvelope({
      jobId: "job-swb4-204-cancelled",
      attempt: 1,
      cancellationEpoch: 0,
      specValidation: sv,
      profileValidation: pv,
      scriptEntry: auth.script,
      workDir: path.join(tmp, "cancel", "work"),
      stagingDir: path.join(tmp, "cancel", "staging"),
      publishDir: path.join(tmp, "cancel", "publish"),
    });
    ledger.registerJobAttempt(cancelEnv);
    const lateProc = spawnBlenderAsync(
      pv.profile,
      auth.script.abs_path,
      [
        "--spec",
        DEFAULT_SPEC_PATH,
        "--assets-root",
        JOBS_ROOT,
        "--output-dir",
        cancelEnv.staging_dir,
      ],
      cancelEnv.work_dir
    );
    // Cancel immediately while Blender is executing
    const cancelEvent = ledger.cancelJob(cancelEnv.job_id, "user_cancelled_inflight");
    assert(cancelEvent.cancellation_epoch === 1, "Cancel must increment cancellation_epoch to 1");
    // Wait for late real Blender completion
    const lateExit = await lateProc.done;
    assert(lateExit.exit_code === 0, "Late Blender process should finish in staging so we test late arrival refusal");
    const lateMetaSha = sha256File(path.join(cancelEnv.staging_dir, "asymmetric_rig_meta.json"));
    const lateGlbInfo = canonicalizeGlb(path.join(cancelEnv.staging_dir, "asymmetric_rig.glb"));
    const lateOffer = ledger.settleAttempt(cancelEnv.job_id, {
      attempt: 1,
      cancellation_epoch: 0,
      source_input_digest: cancelEnv.input_digest,
      verdict: "passed",
      stage: "export",
      canonical_meta_sha256: lateMetaSha,
      canonical_glb_sha256: lateGlbInfo.canonical_glb_sha256,
    });
    assert(
      !lateOffer.accepted && !lateOffer.published && lateOffer.code === "stale_cancellation_epoch",
      `Cancelled attempt MUST fail with stale_cancellation_epoch, got ${JSON.stringify(lateOffer)}`
    );
    assert(ledger.getJob(cancelEnv.job_id).published_result === null, "Cancelled job must have null published_result");
    assert(snapshotDirTree(cancelEnv.publish_dir).length === 0, "Cancelled job publish_dir must remain empty");

    // Negative control B: Supersession + stale cancellation_epoch offer on active attempt
    const supEnv1 = createJobEnvelope({
      jobId: "job-swb4-204-superseded",
      attempt: 1,
      cancellationEpoch: 0,
      specValidation: sv,
      profileValidation: pv,
      scriptEntry: auth.script,
      workDir: path.join(tmp, "sup", "a1-work"),
      stagingDir: path.join(tmp, "sup", "a1-staging"),
      publishDir: path.join(tmp, "sup", "publish"),
    });
    ledger.registerJobAttempt(supEnv1);
    const supProc1 = spawnBlenderAsync(
      pv.profile,
      auth.script.abs_path,
      ["--spec", DEFAULT_SPEC_PATH, "--assets-root", JOBS_ROOT, "--output-dir", supEnv1.staging_dir],
      supEnv1.work_dir
    );

    const supEnv2 = createJobEnvelope({
      jobId: "job-swb4-204-superseded",
      attempt: 2,
      cancellationEpoch: 1,
      specValidation: sv,
      profileValidation: pv,
      scriptEntry: auth.script,
      workDir: path.join(tmp, "sup", "a2-work"),
      stagingDir: path.join(tmp, "sup", "a2-staging"),
      publishDir: path.join(tmp, "sup", "publish"),
    });
    ledger.supersedeJob("job-swb4-204-superseded", supEnv2, "superseded_by_attempt_2");

    // Wait for superseded attempt 1 to finish late and offer it
    const sup1Exit = await supProc1.done;
    assert(sup1Exit.exit_code === 0, "Superseded attempt 1 finished in staging");
    const staleAttemptOffer = ledger.settleAttempt("job-swb4-204-superseded", {
      attempt: 1,
      cancellation_epoch: 0,
      source_input_digest: supEnv1.input_digest,
      verdict: "passed",
      stage: "export",
      canonical_meta_sha256: sha256File(path.join(supEnv1.staging_dir, "asymmetric_rig_meta.json")),
      canonical_glb_sha256: canonicalizeGlb(path.join(supEnv1.staging_dir, "asymmetric_rig.glb")).canonical_glb_sha256,
    });
    assert(
      !staleAttemptOffer.accepted && !staleAttemptOffer.published && staleAttemptOffer.code === "stale_attempt_superseded",
      `Superseded attempt 1 MUST fail with stale_attempt_superseded, got ${JSON.stringify(staleAttemptOffer)}`
    );

    // Offer active attempt 2 with a STALE cancellation_epoch (0 instead of 1) -> MUST fail with stale_cancellation_epoch
    const staleEpochOffer = ledger.settleAttempt("job-swb4-204-superseded", {
      attempt: 2,
      cancellation_epoch: 0,
      source_input_digest: supEnv2.input_digest,
      verdict: "passed",
      stage: "export",
      canonical_meta_sha256: lateMetaSha,
      canonical_glb_sha256: lateGlbInfo.canonical_glb_sha256,
    });
    assert(
      !staleEpochOffer.accepted && staleEpochOffer.code === "stale_cancellation_epoch",
      `Expected stale_cancellation_epoch, got ${JSON.stringify(staleEpochOffer)}`
    );
    assert(snapshotDirTree(supEnv2.publish_dir).length === 0, "Stale offers must leave publish_dir empty");

    // Now run attempt 2 legitimately and settle with matching epoch 1 -> accepted!
    const supRes2 = executeAuthoringAttempt({
      profileValidation: pv,
      specPath: DEFAULT_SPEC_PATH,
      assetsRoot: JOBS_ROOT,
      envelope: supEnv2,
      scriptEntry: auth.script,
    });
    assert(supRes2.exit_code === 0, "Attempt 2 execution failed");
    const settle2 = ledger.settleAttempt("job-swb4-204-superseded", supRes2);
    assert(settle2.accepted && settle2.published, "Active superseding attempt 2 must settle cleanly");
    assert(ledger.getJob("job-swb4-204-superseded").published_result.attempt === 2, "Published artifact must belong to attempt 2");

    return {
      requirement: "SWB4-204",
      verdict: "passed",
      positive_control: {
        settled_attempt: settleOnce.record.attempt,
        duplicate_rejected_code: settleDup.code,
      },
      negative_controls: {
        cancelled_inflight_late_finish: {
          blender_finished_late_exit: lateExit.exit_code,
          settlement_accepted: lateOffer.accepted,
          rejection_code: lateOffer.code,
          published_files: snapshotDirTree(cancelEnv.publish_dir).length,
        },
        superseded_attempt_rejected: {
          settlement_accepted: staleAttemptOffer.accepted,
          rejection_code: staleAttemptOffer.code,
        },
        stale_epoch_on_active_attempt: {
          settlement_accepted: staleEpochOffer.accepted,
          rejection_code: staleEpochOffer.code,
        },
        superseding_attempt2_published: settle2.published,
      },
    };
  } finally {
    safeRemoveTempDir(tmp);
  }
}

async function checkSWB4_205() {
  const tmp = makeIsolatedTempDir("swb4-205");
  try {
    const pv = validateProfile(DEFAULT_PROFILE_PATH, JOBS_ROOT);
    assert(pv.ok, "Profile validation failed");
    const sv = validateSceneSpec(DEFAULT_SPEC_PATH, JOBS_ROOT);
    assert(sv.ok, "Scene spec validation failed");

    // Prepare a real .blend in an isolated directory to inspect read-only
    const auth = authorizeAuthoringScript(pv, { script_id: "author_pipeline" });
    assert(auth.ok, "Allowlisted author_pipeline must authorize");
    const env = createJobEnvelope({
      jobId: "job-swb4-205-allowlisted",
      attempt: 1,
      cancellationEpoch: 0,
      specValidation: sv,
      profileValidation: pv,
      scriptEntry: auth.script,
      workDir: path.join(tmp, "author", "work"),
      stagingDir: path.join(tmp, "author", "staging"),
      publishDir: path.join(tmp, "author", "publish"),
    });
    const authored = executeAuthoringAttempt({
      profileValidation: pv,
      specPath: DEFAULT_SPEC_PATH,
      assetsRoot: JOBS_ROOT,
      envelope: env,
      scriptEntry: auth.script,
    });
    assert(authored.exit_code === 0, "Allowlisted authoring script failed");

    // Positive control A: Read-only API inspection via InspectionBoundary (zero mutations, zero jobs)
    const beforeSnap = JSON.stringify(snapshotDirTree(path.join(tmp, "author")));
    const apiInspect = executeInspectionBoundary(pv, { mode: "api" }, path.join(tmp, "inspect-api"));
    assert(apiInspect.ok && apiInspect.job_created === false, `API inspect failed: ${JSON.stringify(apiInspect)}`);
    assert(
      apiInspect.payload.slotted_action_api.action_slots === true &&
        apiInspect.payload.slotted_action_api.action_layers === true &&
        apiInspect.payload.slotted_action_api.strip_channelbag === true,
      "Inspection must confirm Blender 5.x slotted action API"
    );

    // Positive control B: Read-only .blend inspection via InspectionBoundary -> zero mutations in author output dir
    const blendInspect = executeInspectionBoundary(
      pv,
      { mode: "blend", blend_path: authored.blend_path },
      path.join(tmp, "inspect-blend")
    );
    assert(blendInspect.ok && blendInspect.job_created === false, `Blend inspect failed: ${JSON.stringify(blendInspect)}`);
    assert(blendInspect.payload.actions.length === 1, "Blend inspection must read authored slotted action");
    const afterSnap = JSON.stringify(snapshotDirTree(path.join(tmp, "author")));
    assert(beforeSnap === afterSnap, "Read-only inspection MUST NOT mutate authoring output directory");

    // Negative control A (spec.md): Inspection request attempting to launch a script / create job -> refused
    const negInspectScript = executeInspectionBoundary(
      pv,
      { mode: "api", script_id: "author_pipeline" },
      path.join(tmp, "inspect-neg-1")
    );
    assert(
      !negInspectScript.ok &&
        negInspectScript.error_code === "inspection_boundary_refusal" &&
        negInspectScript.job_created === false &&
        negInspectScript.blender_spawned === false,
      `Inspection script-launch attempt MUST be refused: ${JSON.stringify(negInspectScript)}`
    );

    const negInspectInline = executeInspectionBoundary(
      pv,
      { mode: "execute", python_expr: "import bpy; bpy.ops.wm.save_as_mainfile()" },
      path.join(tmp, "inspect-neg-2")
    );
    assert(
      !negInspectInline.ok &&
        negInspectInline.error_code === "inspection_boundary_refusal" &&
        negInspectInline.job_created === false &&
        negInspectInline.blender_spawned === false,
      `Inspection inline-exec attempt MUST be refused: ${JSON.stringify(negInspectInline)}`
    );

    // Negative control B (brief): Unapproved authoring script outside pinned profile -> refused BEFORE spawn
    const negUnknown = authorizeAuthoringScript(pv, { script_id: "unapproved_custom_script" });
    assert(
      !negUnknown.ok && negUnknown.error_code === "unapproved_script_refused" && negUnknown.blender_spawned === false,
      "Unknown script_id MUST be refused"
    );

    const negInline = authorizeAuthoringScript(pv, {
      script_id: "author_pipeline",
      inline_script: "import bpy; print('rogue')",
    });
    assert(
      !negInline.ok && negInline.error_code === "unapproved_script_refused" && negInline.blender_spawned === false,
      "Inline script MUST be refused"
    );

    const negRole = authorizeAuthoringScript(pv, { script_id: "inspect_blend" });
    assert(
      !negRole.ok && negRole.error_code === "unapproved_script_refused" && negRole.blender_spawned === false,
      "Read-only inspection script MUST NOT be accepted as authoring script"
    );

    // Negative control C: Script digest tampering detected at dispatch time BEFORE spawning Blender
    const tamperedRoot = path.join(tmp, "tampered-jobs-root");
    fs.mkdirSync(path.join(tamperedRoot, "scripts"), { recursive: true });
    for (const entry of Object.values(pv.verified_scripts)) {
      fs.copyFileSync(entry.abs_path, path.join(tamperedRoot, entry.rel_path));
    }
    const tamperedProfilePath = path.join(tamperedRoot, "profile.json");
    fs.copyFileSync(DEFAULT_PROFILE_PATH, tamperedProfilePath);
    const pvTamper = validateProfile(tamperedProfilePath, tamperedRoot);
    assert(pvTamper.ok, "Copied profile must initially validate");
    // Now tamper script bytes AFTER profile validation (TOCTOU defense test!)
    fs.appendFileSync(
      path.join(tamperedRoot, "scripts", "author_pipeline.py"),
      "\n# unauthorized modification\n",
      "utf8"
    );
    const negTampered = authorizeAuthoringScript(pvTamper, { script_id: "author_pipeline" });
    assert(
      !negTampered.ok && negTampered.error_code === "script_digest_mismatch" && negTampered.blender_spawned === false,
      `Tampered script MUST be refused at dispatch: ${JSON.stringify(negTampered)}`
    );

    return {
      requirement: "SWB4-205",
      verdict: "passed",
      positive_control: {
        api_inspect_blender_version: apiInspect.payload.blender_version_string,
        blend_inspect_action_count: blendInspect.payload.actions.length,
        inspection_zero_mutation: beforeSnap === afterSnap,
        allowlisted_author_exit: authored.exit_code,
      },
      negative_controls: {
        inspection_launch_script_refused: {
          refused: !negInspectScript.ok,
          error_code: negInspectScript.error_code,
          job_created: negInspectScript.job_created,
          blender_spawned: negInspectScript.blender_spawned,
        },
        inspection_inline_exec_refused: {
          refused: !negInspectInline.ok,
          error_code: negInspectInline.error_code,
          job_created: negInspectInline.job_created,
          blender_spawned: negInspectInline.blender_spawned,
        },
        unknown_script_refused: {
          refused: !negUnknown.ok,
          error_code: negUnknown.error_code,
          blender_spawned: negUnknown.blender_spawned,
        },
        inline_script_refused: {
          refused: !negInline.ok,
          error_code: negInline.error_code,
          blender_spawned: negInline.blender_spawned,
        },
        wrong_role_script_refused: {
          refused: !negRole.ok,
          error_code: negRole.error_code,
          blender_spawned: negRole.blender_spawned,
        },
        tampered_script_digest_refused: {
          refused: !negTampered.ok,
          error_code: negTampered.error_code,
          blender_spawned: negTampered.blender_spawned,
        },
      },
    };
  } finally {
    safeRemoveTempDir(tmp);
  }
}

async function checkSWB4_206() {
  const tmp = makeIsolatedTempDir("swb4-206");
  try {
    const pv = validateProfile(DEFAULT_PROFILE_PATH, JOBS_ROOT);
    assert(pv.ok, "Profile validation failed");
    const sv = validateSceneSpec(DEFAULT_SPEC_PATH, JOBS_ROOT);
    assert(sv.ok, "Scene spec validation failed");
    const auth = authorizeAuthoringScript(pv, { script_id: "author_pipeline" });
    assert(auth.ok, "Script authorization failed");

    const ledger = new JobLedger(path.join(tmp, "ledger.json"));
    const publishDir = path.join(tmp, "publish");

    // Step 1: Attempt 1 fails inside real Blender 5.3.0 during stage_export AFTER writing staging .blend
    const env1 = createJobEnvelope({
      jobId: "job-swb4-206-fail-retry",
      attempt: 1,
      cancellationEpoch: 0,
      specValidation: sv,
      profileValidation: pv,
      scriptEntry: auth.script,
      workDir: path.join(tmp, "attempt-0001", "work"),
      stagingDir: path.join(tmp, "attempt-0001", "staging"),
      publishDir,
    });
    ledger.registerJobAttempt(env1);

    const failRes = executeAuthoringAttempt({
      profileValidation: pv,
      specPath: DEFAULT_SPEC_PATH,
      assetsRoot: JOBS_ROOT,
      envelope: env1,
      scriptEntry: auth.script,
      faultMode: "export_failure",
    });
    assert(failRes.exit_code === 1 && failRes.verdict === "failed", "Induced exporter failure MUST exit 1");
    assert(failRes.stage === "export", `Expected failed stage 'export', got ${failRes.stage}`);
    assert(
      fs.existsSync(path.join(env1.staging_dir, "asymmetric_rig.blend")),
      "Staging dir had partial .blend before export failure to prove zero partial publish"
    );

    const settleFail = ledger.settleAttempt(env1.job_id, failRes);
    assert(settleFail.accepted && !settleFail.published, "Failed attempt must settle as terminal failure without publish");
    assert(settleFail.record.stage === "export", "Failure settlement must record failing stage");
    assert(
      /Induced exporter failure/.test(settleFail.record.diagnostics.reason),
      "Failure settlement must record structured reason"
    );
    assert(snapshotDirTree(publishDir).length === 0, "Failed attempt MUST NOT partially publish any file");

    // Negative control (spec.md): Process failure followed by a late success callback -> single terminal result preserved!
    const lateSuccess = ledger.settleAttempt(env1.job_id, {
      attempt: 1,
      cancellation_epoch: 0,
      source_input_digest: env1.input_digest,
      verdict: "passed",
      stage: "export",
      canonical_meta_sha256: "f".repeat(64),
      canonical_glb_sha256: "e".repeat(64),
    });
    assert(
      !lateSuccess.accepted && lateSuccess.code === "attempt_already_terminal" && !lateSuccess.published,
      `Late success callback after failure MUST be rejected: ${JSON.stringify(lateSuccess)}`
    );
    assert(
      ledger.getJob(env1.job_id).attempts["1"].status === "settled_failed",
      "Attempt 1 must keep single terminal settled_failed status"
    );
    assert(snapshotDirTree(publishDir).length === 0, "Late success callback must leave publish_dir empty");

    // Step 2: Clean retry increments attempt to 2 in a fresh isolated output directory
    const nextId = ledger.nextRetryIdentity(env1.job_id);
    assert(nextId.attempt === 2, `Expected retry attempt 2, got ${nextId.attempt}`);

    const env2 = createJobEnvelope({
      jobId: env1.job_id,
      attempt: nextId.attempt,
      cancellationEpoch: nextId.cancellation_epoch,
      specValidation: sv,
      profileValidation: pv,
      scriptEntry: auth.script,
      workDir: path.join(tmp, "attempt-0002", "work"),
      stagingDir: path.join(tmp, "attempt-0002", "staging"),
      publishDir,
    });
    assert(env2.staging_dir !== env1.staging_dir, "Retry MUST use a fresh isolated staging directory");
    ledger.registerJobAttempt(env2);

    const retryRes = executeAuthoringAttempt({
      profileValidation: pv,
      specPath: DEFAULT_SPEC_PATH,
      assetsRoot: JOBS_ROOT,
      envelope: env2,
      scriptEntry: auth.script,
    });
    assert(retryRes.exit_code === 0 && retryRes.verdict === "passed", `Retry attempt 2 failed: ${JSON.stringify(retryRes)}`);

    const settleRetry = ledger.settleAttempt(env2.job_id, retryRes);
    assert(settleRetry.accepted && settleRetry.published, "Retry attempt 2 must settle and publish");
    const finalJob = ledger.getJob(env1.job_id);
    assert(finalJob.attempts["1"].status === "settled_failed", "Attempt 1 immutable failure record preserved");
    assert(finalJob.attempts["2"].status === "settled_succeeded", "Attempt 2 settled cleanly");
    assert(finalJob.published_result.attempt === 2, "Published artifact belongs strictly to retry attempt 2");

    return {
      requirement: "SWB4-206",
      verdict: "passed",
      positive_control: {
        attempt1_exit_code: failRes.exit_code,
        attempt1_stage: settleFail.record.stage,
        attempt1_reason: settleFail.record.diagnostics.reason,
        attempt1_partial_publish_files: 0,
        retry_attempt: nextId.attempt,
        retry_fresh_staging_dir: env2.staging_dir !== env1.staging_dir,
        retry_published: settleRetry.published,
        retry_canonical_glb_sha256: retryRes.canonical_glb_sha256,
      },
      negative_controls: {
        late_success_after_failure: {
          accepted: lateSuccess.accepted,
          rejection_code: lateSuccess.code,
          attempt1_status_unchanged: finalJob.attempts["1"].status === "settled_failed",
        },
      },
    };
  } finally {
    safeRemoveTempDir(tmp);
  }
}

async function buildFixtures() {
  const tmp = makeIsolatedTempDir("build-fixtures");
  try {
    const pv = validateProfile(DEFAULT_PROFILE_PATH, JOBS_ROOT);
    assert(pv.ok, `Profile validation failed: ${JSON.stringify(pv)}`);
    const sv = validateSceneSpec(DEFAULT_SPEC_PATH, JOBS_ROOT);
    assert(sv.ok, `Scene spec validation failed: ${JSON.stringify(sv)}`);
    const auth = authorizeAuthoringScript(pv, { script_id: "author_pipeline" });
    assert(auth.ok, `Script auth failed: ${JSON.stringify(auth)}`);

    const fixturesDir = path.join(JOBS_ROOT, "fixtures");
    const env = createJobEnvelope({
      jobId: "job-build-canonical-fixtures",
      attempt: 1,
      cancellationEpoch: 0,
      specValidation: sv,
      profileValidation: pv,
      scriptEntry: auth.script,
      workDir: path.join(tmp, "work"),
      stagingDir: path.join(tmp, "staging"),
      publishDir: fixturesDir,
    });
    const ledger = new JobLedger(path.join(tmp, "ledger.json"));
    ledger.registerJobAttempt(env);

    const res = executeAuthoringAttempt({
      profileValidation: pv,
      specPath: DEFAULT_SPEC_PATH,
      assetsRoot: JOBS_ROOT,
      envelope: env,
      scriptEntry: auth.script,
    });
    assert(res.exit_code === 0, `Fixture authoring failed: ${JSON.stringify(res)}`);
    const settled = ledger.settleAttempt(env.job_id, res);
    assert(settled.accepted && settled.published, "Fixture publish failed");

    // Reopen-verify the published fixture .blend in a fresh Blender process
    const verifyScript = pv.verified_scripts["verify_slotted_reopen"];
    const vRun = runBlenderSync(
      pv.profile,
      verifyScript.abs_path,
      [
        "--blend",
        path.join(fixturesDir, "asymmetric_rig.blend"),
        "--spec",
        DEFAULT_SPEC_PATH,
        "--mode",
        "verify",
      ],
      path.join(tmp, "verify-fixture")
    );
    const vPayload = extractMarkedJson(vRun.stdout, "JENEVELLE_SLOTTED_RESULT:");
    assert(vRun.exit_code === 0 && vPayload?.ok === true, "Published fixture failed slotted reopen check");

    const fixtureManifest = {
      schema_version: "jenevelle.fixture_manifest.v4",
      scene_revision: sv.spec.scene_revision,
      input_digest: sv.input_digest,
      clip_id: sv.spec.clip_id,
      rate: sv.spec.rate,
      seed: sv.spec.seed,
      profile_id: pv.profile.profile_id,
      blender_version: pv.profile.blender.version,
      blender_sha256: pv.blender_sha256,
      profile_sha256: pv.profile_sha256,
      files: {
        "asymmetric_rig.blend": {
          sha256: sha256File(path.join(fixturesDir, "asymmetric_rig.blend")),
          bytes: fs.statSync(path.join(fixturesDir, "asymmetric_rig.blend")).size,
        },
        "asymmetric_rig.glb": {
          sha256: sha256File(path.join(fixturesDir, "asymmetric_rig.glb")),
          canonical_glb_sha256: res.canonical_glb_sha256,
          bytes: fs.statSync(path.join(fixturesDir, "asymmetric_rig.glb")).size,
          gltf_summary: res.glb_info.summary,
        },
        "asymmetric_rig_meta.json": {
          sha256: sha256File(path.join(fixturesDir, "asymmetric_rig_meta.json")),
          bytes: fs.statSync(path.join(fixturesDir, "asymmetric_rig_meta.json")).size,
        },
      },
      slotted_reopen_verified: true,
      slotted_identities: vPayload.verified_bindings.map((b) => b.identity),
    };
    fs.writeFileSync(
      path.join(fixturesDir, "fixture_manifest.json"),
      JSON.stringify(fixtureManifest, null, 2) + "\n",
      "utf8"
    );
    console.log(JSON.stringify(fixtureManifest, null, 2));
  } finally {
    safeRemoveTempDir(tmp);
  }
}

const CHECK_MAP = {
  "SWB4-201": checkSWB4_201,
  "SWB4-202": checkSWB4_202,
  "SWB4-203": checkSWB4_203,
  "SWB4-204": checkSWB4_204,
  "SWB4-205": checkSWB4_205,
  "SWB4-206": checkSWB4_206,
};

async function main() {
  const [cmd, arg] = process.argv.slice(2);
  if (cmd === "check") {
    if (arg === "all") {
      const results = {};
      for (const [id, fn] of Object.entries(CHECK_MAP)) {
        results[id] = await fn();
      }
      console.log(JSON.stringify({ verdict: "passed", results }, null, 2));
      return;
    }
    const fn = CHECK_MAP[arg];
    if (!fn) {
      console.error(`Unknown requirement ID: ${arg}`);
      process.exit(64);
    }
    const result = await fn();
    console.log(JSON.stringify(result, null, 2));
    return;
  }

  if (cmd === "build-fixtures") {
    await buildFixtures();
    return;
  }

  if (cmd === "inspect") {
    const mode = arg || "api";
    const blendPath = process.argv[4] || "";
    const pv = validateProfile(DEFAULT_PROFILE_PATH, JOBS_ROOT);
    assert(pv.ok, `Profile invalid: ${JSON.stringify(pv)}`);
    const tmp = makeIsolatedTempDir("inspect-cli");
    try {
      const req = mode === "blend" ? { mode, blend_path: blendPath } : { mode };
      const out = executeInspectionBoundary(pv, req, tmp);
      console.log(JSON.stringify(out, null, 2));
      if (!out.ok) process.exit(1);
    } finally {
      safeRemoveTempDir(tmp);
    }
    return;
  }

  console.error("Usage: node run_job.mjs <check SWB4-201..206|all | build-fixtures | inspect api|blend [path]>");
  process.exit(64);
}

main().catch((err) => {
  console.error(JSON.stringify({ verdict: "failed", error: String(err.stack || err) }));
  process.exit(1);
});
