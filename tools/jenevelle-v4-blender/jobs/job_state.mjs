import fs from "node:fs";
import path from "node:path";
import {
  canonicalJson,
  computeSpecInputDigest,
  sha256File,
  sha256Hex,
} from "./canonicalize.mjs";

function isSubpath(parentDir, candidatePath) {
  const rel = path.relative(path.resolve(parentDir), path.resolve(candidatePath));
  return rel !== "" && !rel.startsWith("..") && !path.isAbsolute(rel);
}

export function validateProfile(profilePath, jobsRoot) {
  let profile;
  try {
    profile = JSON.parse(fs.readFileSync(profilePath, "utf8"));
  } catch (err) {
    return {
      ok: false,
      error_code: "profile_parse_error",
      reason: String(err.message || err),
      blender_spawned: false,
    };
  }

  if (profile.schema_version !== "jenevelle.blender_job_profile.v4") {
    return {
      ok: false,
      error_code: "profile_schema_invalid",
      reason: `Unexpected profile schema_version: ${profile.schema_version}`,
      blender_spawned: false,
    };
  }

  if (typeof profile.profile_id !== "string" || profile.profile_id.trim() === "") {
    return {
      ok: false,
      error_code: "profile_incomplete",
      reason: "Missing named profile_id in Blender job profile",
      blender_spawned: false,
    };
  }

  const blenderExec = profile.blender?.executable;
  const expectedResolved = profile.blender?.resolved_path;
  const expectedBlenderSha = profile.blender?.sha256;
  if (!blenderExec || !expectedResolved || !expectedBlenderSha) {
    return {
      ok: false,
      error_code: "profile_incomplete",
      reason: "Missing blender executable, resolved_path, or sha256",
      blender_spawned: false,
    };
  }

  if (!fs.existsSync(blenderExec)) {
    return {
      ok: false,
      error_code: "blender_binary_missing",
      reason: `Blender executable missing: ${blenderExec}`,
      blender_spawned: false,
    };
  }

  const liveResolved = fs.realpathSync(blenderExec);
  if (liveResolved !== expectedResolved) {
    return {
      ok: false,
      error_code: "identity_failure",
      reason: `Blender resolved path mismatch: expected ${expectedResolved}, got ${liveResolved}`,
      blender_spawned: false,
    };
  }

  const liveBlenderSha = sha256File(liveResolved);
  if (liveBlenderSha !== expectedBlenderSha) {
    return {
      ok: false,
      error_code: "identity_failure",
      reason: `Blender binary SHA-256 mismatch: expected ${expectedBlenderSha}, got ${liveBlenderSha}`,
      blender_spawned: false,
    };
  }

  const scripts = profile.allowlisted_scripts;
  if (!scripts || typeof scripts !== "object" || Object.keys(scripts).length === 0) {
    return {
      ok: false,
      error_code: "profile_incomplete",
      reason: "allowlisted_scripts table is missing or empty",
      blender_spawned: false,
    };
  }

  const scriptsDir = path.join(jobsRoot, "scripts");
  const verifiedScripts = {};
  for (const [scriptId, entry] of Object.entries(scripts)) {
    if (!entry || typeof entry.rel_path !== "string" || typeof entry.sha256 !== "string") {
      return {
        ok: false,
        error_code: "profile_script_invalid",
        reason: `Malformed script entry for ${scriptId}`,
        blender_spawned: false,
      };
    }
    const fullPath = path.resolve(jobsRoot, entry.rel_path);
    if (!isSubpath(scriptsDir, fullPath)) {
      return {
        ok: false,
        error_code: "unapproved_script_refused",
        reason: `Script path escapes scripts root: ${entry.rel_path}`,
        blender_spawned: false,
      };
    }
    if (!fs.existsSync(fullPath)) {
      return {
        ok: false,
        error_code: "identity_failure",
        reason: `Pinned script missing: ${entry.rel_path}`,
        blender_spawned: false,
      };
    }
    const liveSha = sha256File(fullPath);
    if (liveSha !== entry.sha256) {
      return {
        ok: false,
        error_code: "script_digest_mismatch",
        reason: `Script ${scriptId} SHA-256 mismatch: expected ${entry.sha256}, got ${liveSha}`,
        blender_spawned: false,
      };
    }
    verifiedScripts[scriptId] = {
      script_id: scriptId,
      rel_path: entry.rel_path,
      abs_path: fullPath,
      role: entry.role,
      sha256: liveSha,
    };
  }

  const profileSha = sha256File(profilePath);
  return {
    ok: true,
    profile,
    profile_sha256: profileSha,
    blender_resolved_path: liveResolved,
    blender_sha256: liveBlenderSha,
    verified_scripts: verifiedScripts,
  };
}

export function validateSceneSpec(specPath, assetsRoot) {
  let spec;
  try {
    spec = JSON.parse(fs.readFileSync(specPath, "utf8"));
  } catch (err) {
    return {
      ok: false,
      error_code: "validation_failure",
      reason: `Scene spec JSON parse error: ${err.message || err}`,
      blender_spawned: false,
    };
  }

  if (!spec || typeof spec !== "object") {
    return {
      ok: false,
      error_code: "validation_failure",
      reason: "Scene spec root must be a JSON object",
      blender_spawned: false,
    };
  }

  if (spec.schema_version !== "jenevelle.scene_spec.v4") {
    return {
      ok: false,
      error_code: "validation_failure",
      reason: `Unsupported or missing schema_version: ${spec.schema_version}`,
      blender_spawned: false,
    };
  }

  if (typeof spec.scene_revision !== "string" || !/^rev-[0-9]{4,}$/.test(spec.scene_revision)) {
    return {
      ok: false,
      error_code: "validation_failure",
      reason: `Missing or malformed scene_revision: ${spec.scene_revision}`,
      blender_spawned: false,
    };
  }

  if (typeof spec.clip_id !== "string" || spec.clip_id.trim() === "") {
    return {
      ok: false,
      error_code: "validation_failure",
      reason: "Missing or empty clip_id",
      blender_spawned: false,
    };
  }

  const rate = spec.rate;
  if (
    !rate ||
    !Number.isInteger(rate.num) ||
    !Number.isInteger(rate.den) ||
    rate.num <= 0 ||
    rate.den <= 0
  ) {
    return {
      ok: false,
      error_code: "validation_failure",
      reason: "Invalid rational rate; expected positive integer {num, den}",
      blender_spawned: false,
    };
  }

  if (!Number.isInteger(spec.seed) || spec.seed < 0) {
    return {
      ok: false,
      error_code: "validation_failure",
      reason: `Invalid seed; expected non-negative integer, got ${spec.seed}`,
      blender_spawned: false,
    };
  }

  if (!Array.isArray(spec.assets) || spec.assets.length === 0) {
    return {
      ok: false,
      error_code: "validation_failure",
      reason: "Scene spec must declare at least one digest-pinned asset",
      blender_spawned: false,
    };
  }

  if (!Array.isArray(spec.rigs) || spec.rigs.length === 0) {
    return {
      ok: false,
      error_code: "validation_failure",
      reason: "Scene spec must declare at least one rig",
      blender_spawned: false,
    };
  }

  if (!spec.camera || typeof spec.camera.name !== "string" || !Array.isArray(spec.camera.location)) {
    return {
      ok: false,
      error_code: "validation_failure",
      reason: "Scene spec missing valid camera declaration",
      blender_spawned: false,
    };
  }

  if (!Array.isArray(spec.shots) || spec.shots.length === 0) {
    return {
      ok: false,
      error_code: "validation_failure",
      reason: "Scene spec missing shots",
      blender_spawned: false,
    };
  }

  if (!Array.isArray(spec.clips) || spec.clips.length === 0) {
    return {
      ok: false,
      error_code: "validation_failure",
      reason: "Scene spec missing clips",
      blender_spawned: false,
    };
  }

  const hasTopClip = spec.clips.some((c) => c.clip_id === spec.clip_id);
  if (!hasTopClip) {
    return {
      ok: false,
      error_code: "validation_failure",
      reason: `Top-level clip_id ${spec.clip_id} not declared in clips[]`,
      blender_spawned: false,
    };
  }

  // Verify every referenced asset file digest BEFORE spawning Blender (SWB4-201 negative control)
  const verifiedAssets = {};
  for (const asset of spec.assets) {
    if (
      !asset ||
      typeof asset.asset_id !== "string" ||
      typeof asset.rel_path !== "string" ||
      typeof asset.sha256 !== "string"
    ) {
      return {
        ok: false,
        error_code: "validation_failure",
        reason: "Malformed asset declaration in scene spec",
        blender_spawned: false,
      };
    }
    const resolvedAsset = path.resolve(assetsRoot, asset.rel_path);
    if (!isSubpath(assetsRoot, resolvedAsset)) {
      return {
        ok: false,
        error_code: "identity_failure",
        reason: `Asset path escapes assets root: ${asset.rel_path}`,
        blender_spawned: false,
      };
    }
    if (!fs.existsSync(resolvedAsset)) {
      return {
        ok: false,
        error_code: "identity_failure",
        reason: `Referenced asset missing on disk: ${asset.rel_path}`,
        blender_spawned: false,
      };
    }
    const liveSha = sha256File(resolvedAsset);
    if (liveSha !== asset.sha256) {
      return {
        ok: false,
        error_code: "identity_failure",
        reason: `Asset ${asset.asset_id} digest mismatch: expected ${asset.sha256}, got ${liveSha}`,
        asset_id: asset.asset_id,
        expected_sha256: asset.sha256,
        actual_sha256: liveSha,
        blender_spawned: false,
      };
    }
    verifiedAssets[asset.asset_id] = {
      asset_id: asset.asset_id,
      rel_path: asset.rel_path,
      abs_path: resolvedAsset,
      sha256: liveSha,
    };
  }

  const computedDigest = computeSpecInputDigest(spec);
  if (typeof spec.input_digest !== "string" || spec.input_digest !== computedDigest) {
    return {
      ok: false,
      error_code: "identity_failure",
      reason: `Scene input_digest mismatch: declared ${spec.input_digest}, computed ${computedDigest}`,
      declared_input_digest: spec.input_digest ?? null,
      computed_input_digest: computedDigest,
      blender_spawned: false,
    };
  }

  return {
    ok: true,
    spec,
    input_digest: computedDigest,
    verified_assets: verifiedAssets,
  };
}

export function authorizeAuthoringScript(profileValidation, request) {
  if (!request || typeof request !== "object") {
    return {
      ok: false,
      error_code: "unapproved_script_refused",
      reason: "Authoring request must be an object",
      blender_spawned: false,
    };
  }

  for (const forbidden of [
    "inline_script",
    "python_expr",
    "raw_script_path",
    "arbitrary_script",
    "script_path",
  ]) {
    if (request[forbidden] !== undefined && request[forbidden] !== null && request[forbidden] !== "") {
      return {
        ok: false,
        error_code: "unapproved_script_refused",
        reason: `Forbidden arbitrary/inline script field: ${forbidden}`,
        blender_spawned: false,
      };
    }
  }

  const scriptId = request.script_id;
  if (typeof scriptId !== "string" || scriptId.trim() === "") {
    return {
      ok: false,
      error_code: "unapproved_script_refused",
      reason: "Missing allowlisted script_id",
      blender_spawned: false,
    };
  }

  const entry = profileValidation.verified_scripts[scriptId];
  if (!entry) {
    return {
      ok: false,
      error_code: "unapproved_script_refused",
      reason: `Script '${scriptId}' is outside the pinned job profile`,
      blender_spawned: false,
    };
  }

  if (entry.role !== "authoring") {
    return {
      ok: false,
      error_code: "unapproved_script_refused",
      reason: `Script '${scriptId}' has role '${entry.role}', not 'authoring'`,
      blender_spawned: false,
    };
  }

  // Re-verify live script digest at dispatch time to defeat TOCTOU / tampering
  const liveSha = sha256File(entry.abs_path);
  if (liveSha !== entry.sha256) {
    return {
      ok: false,
      error_code: "script_digest_mismatch",
      reason: `Script '${scriptId}' tampered on disk: expected ${entry.sha256}, got ${liveSha}`,
      blender_spawned: false,
    };
  }

  return { ok: true, script: entry };
}

export function validateInspectionRequest(request) {
  if (!request || typeof request !== "object") {
    return {
      ok: false,
      error_code: "inspection_boundary_refusal",
      reason: "Inspection request must be an object",
      job_created: false,
      blender_spawned: false,
    };
  }

  const allowedKeys = new Set(["mode", "blend_path"]);
  for (const key of Object.keys(request)) {
    if (!allowedKeys.has(key)) {
      return {
        ok: false,
        error_code: "inspection_boundary_refusal",
        reason: `Inspection boundary refuses non-read-only field '${key}'; cannot launch authoring scripts or create jobs`,
        job_created: false,
        blender_spawned: false,
      };
    }
  }

  if (request.mode !== "api" && request.mode !== "blend") {
    return {
      ok: false,
      error_code: "inspection_boundary_refusal",
      reason: `Inspection boundary permits only read-only modes 'api' or 'blend', refused '${request.mode}'`,
      job_created: false,
      blender_spawned: false,
    };
  }

  if (request.mode === "blend") {
    if (typeof request.blend_path !== "string" || request.blend_path.trim() === "") {
      return {
        ok: false,
        error_code: "inspection_boundary_refusal",
        reason: "Mode 'blend' requires a readable blend_path",
        job_created: false,
        blender_spawned: false,
      };
    }
  }

  return { ok: true, mode: request.mode, blend_path: request.blend_path || "" };
}

function deepFreeze(obj) {
  if (obj && typeof obj === "object" && !Object.isFrozen(obj)) {
    Object.freeze(obj);
    for (const val of Object.values(obj)) {
      deepFreeze(val);
    }
  }
  return obj;
}

export function createJobEnvelope({
  jobId,
  attempt,
  cancellationEpoch,
  specValidation,
  profileValidation,
  scriptEntry,
  workDir,
  stagingDir,
  publishDir,
}) {
  const scriptDigests = {};
  for (const [k, v] of Object.entries(profileValidation.verified_scripts)) {
    scriptDigests[k] = v.sha256;
  }
  const assetDigests = {};
  for (const [k, v] of Object.entries(specValidation.verified_assets)) {
    assetDigests[k] = v.sha256;
  }

  const envelope = {
    schema_version: "jenevelle.job_envelope.v4",
    job_id: jobId,
    attempt,
    cancellation_epoch: cancellationEpoch,
    scene_revision: specValidation.spec.scene_revision,
    input_digest: specValidation.input_digest,
    clip_id: specValidation.spec.clip_id,
    rate: {
      num: specValidation.spec.rate.num,
      den: specValidation.spec.rate.den,
    },
    seed: specValidation.spec.seed,
    blender: {
      executable: profileValidation.profile.blender.executable,
      resolved_path: profileValidation.blender_resolved_path,
      version: profileValidation.profile.blender.version,
      sha256: profileValidation.blender_sha256,
    },
    profile_id: profileValidation.profile.profile_id,
    profile_sha256: profileValidation.profile_sha256,
    entry_script: {
      script_id: scriptEntry.script_id,
      rel_path: scriptEntry.rel_path,
      sha256: scriptEntry.sha256,
    },
    script_digests: scriptDigests,
    asset_digests: assetDigests,
    work_dir: workDir,
    staging_dir: stagingDir,
    publish_dir: publishDir,
  };

  envelope.envelope_digest =
    "sha256:" + sha256Hex(Buffer.from(canonicalJson(envelope), "utf8"));

  return deepFreeze(envelope);
}

export class JobLedger {
  constructor(ledgerPath) {
    this.ledgerPath = ledgerPath;
    if (fs.existsSync(ledgerPath)) {
      this.state = JSON.parse(fs.readFileSync(ledgerPath, "utf8"));
    } else {
      this.state = { schema_version: "jenevelle.job_ledger.v4", jobs: {} };
      this._save();
    }
  }

  _save() {
    fs.mkdirSync(path.dirname(this.ledgerPath), { recursive: true });
    fs.writeFileSync(this.ledgerPath, JSON.stringify(this.state, null, 2) + "\n", "utf8");
  }

  getJob(jobId) {
    return this.state.jobs[jobId] || null;
  }

  registerJobAttempt(envelope) {
    const existing = this.state.jobs[envelope.job_id];
    if (!existing) {
      this.state.jobs[envelope.job_id] = {
        job_id: envelope.job_id,
        active_attempt: envelope.attempt,
        cancellation_epoch: envelope.cancellation_epoch,
        source_input_digest: envelope.input_digest,
        scene_revision: envelope.scene_revision,
        clip_id: envelope.clip_id,
        published_result: null,
        attempts: {},
        events: [],
      };
    }

    const job = this.state.jobs[envelope.job_id];
    const key = String(envelope.attempt);
    if (job.attempts[key]) {
      throw new Error(`Attempt ${envelope.attempt} already registered for job ${envelope.job_id}`);
    }

    job.active_attempt = envelope.attempt;
    job.cancellation_epoch = envelope.cancellation_epoch;
    job.source_input_digest = envelope.input_digest;
    job.attempts[key] = {
      attempt: envelope.attempt,
      cancellation_epoch: envelope.cancellation_epoch,
      source_input_digest: envelope.input_digest,
      status: "running",
      verdict: null,
      stage: "init",
      diagnostics: null,
      staging_dir: envelope.staging_dir,
      publish_dir: envelope.publish_dir,
      published_artifact_ref: null,
      envelope_digest: envelope.envelope_digest,
    };
    job.events.push({
      type: "attempt_started",
      attempt: envelope.attempt,
      cancellation_epoch: envelope.cancellation_epoch,
      input_digest: envelope.input_digest,
    });
    this._save();
    return job.attempts[key];
  }

  cancelJob(jobId, reason = "operator_cancelled") {
    const job = this.state.jobs[jobId];
    if (!job) throw new Error(`Unknown job_id: ${jobId}`);
    const active = job.attempts[String(job.active_attempt)];
    if (active && active.status === "running") {
      active.status = "cancelled";
      active.verdict = "cancelled";
      active.diagnostics = { reason };
    }
    job.cancellation_epoch += 1;
    job.events.push({
      type: "cancelled",
      new_cancellation_epoch: job.cancellation_epoch,
      cancelled_attempt: job.active_attempt,
      reason,
    });
    this._save();
    return {
      job_id: jobId,
      cancellation_epoch: job.cancellation_epoch,
      cancelled_attempt: job.active_attempt,
    };
  }

  supersedeJob(jobId, newEnvelope, reason = "superseded_by_new_attempt") {
    const job = this.state.jobs[jobId];
    if (!job) throw new Error(`Unknown job_id: ${jobId}`);
    const priorAttempt = job.active_attempt;
    const active = job.attempts[String(priorAttempt)];
    if (active && active.status === "running") {
      active.status = "superseded";
      active.verdict = "cancelled";
      active.diagnostics = { reason, superseded_by_attempt: newEnvelope.attempt };
    }
    const nextEpoch = job.cancellation_epoch + 1;
    if (newEnvelope.attempt <= priorAttempt) {
      throw new Error(
        `Superseding attempt (${newEnvelope.attempt}) must exceed prior attempt (${priorAttempt})`
      );
    }
    if (newEnvelope.cancellation_epoch !== nextEpoch) {
      throw new Error(
        `Superseding envelope epoch (${newEnvelope.cancellation_epoch}) must equal ${nextEpoch}`
      );
    }
    job.events.push({
      type: "superseded",
      prior_attempt: priorAttempt,
      new_attempt: newEnvelope.attempt,
      new_cancellation_epoch: nextEpoch,
      reason,
    });
    this._save();
    return this.registerJobAttempt(newEnvelope);
  }

  nextRetryIdentity(jobId) {
    const job = this.state.jobs[jobId];
    if (!job) throw new Error(`Unknown job_id: ${jobId}`);
    const active = job.attempts[String(job.active_attempt)];
    if (!active || active.status === "running") {
      throw new Error(`Cannot retry job ${jobId} while attempt ${job.active_attempt} is still running`);
    }
    return {
      attempt: job.active_attempt + 1,
      cancellation_epoch: job.cancellation_epoch,
    };
  }

  settleAttempt(jobId, result) {
    const job = this.state.jobs[jobId];
    if (!job) {
      return { accepted: false, code: "unknown_job", published: false };
    }

    const attemptRec = job.attempts[String(result.attempt)];
    if (!attemptRec) {
      return { accepted: false, code: "unknown_attempt", published: false };
    }

    if (result.attempt !== job.active_attempt) {
      job.events.push({
        type: "settlement_rejected",
        attempt: result.attempt,
        active_attempt: job.active_attempt,
        existing_status: attemptRec.status,
        code: "stale_attempt_superseded",
      });
      this._save();
      return {
        accepted: false,
        code: "stale_attempt_superseded",
        offered_attempt: result.attempt,
        active_attempt: job.active_attempt,
        existing_status: attemptRec.status,
        published: false,
      };
    }

    if (result.cancellation_epoch !== job.cancellation_epoch) {
      job.events.push({
        type: "settlement_rejected",
        attempt: result.attempt,
        offered_epoch: result.cancellation_epoch,
        active_epoch: job.cancellation_epoch,
        existing_status: attemptRec.status,
        code: "stale_cancellation_epoch",
      });
      this._save();
      return {
        accepted: false,
        code: "stale_cancellation_epoch",
        offered_epoch: result.cancellation_epoch,
        active_epoch: job.cancellation_epoch,
        existing_status: attemptRec.status,
        published: false,
      };
    }

    if (result.source_input_digest !== job.source_input_digest) {
      job.events.push({
        type: "settlement_rejected",
        attempt: result.attempt,
        code: "stale_input_digest",
      });
      this._save();
      return {
        accepted: false,
        code: "stale_input_digest",
        published: false,
      };
    }

    if (attemptRec.status !== "running") {
      job.events.push({
        type: "settlement_rejected",
        attempt: result.attempt,
        cancellation_epoch: result.cancellation_epoch,
        code: "attempt_already_terminal",
        existing_status: attemptRec.status,
      });
      this._save();
      return {
        accepted: false,
        code: "attempt_already_terminal",
        existing_status: attemptRec.status,
        published: false,
      };
    }

    if (result.verdict === "passed") {
      if (job.published_result !== null) {
        job.events.push({
          type: "settlement_rejected",
          attempt: result.attempt,
          code: "job_already_published",
        });
        this._save();
        return {
          accepted: false,
          code: "job_already_published",
          published: false,
        };
      }

      // Promote staged outputs atomically into publish_dir
      fs.mkdirSync(attemptRec.publish_dir, { recursive: true });
      const promoted = {};
      for (const fname of ["asymmetric_rig.blend", "asymmetric_rig.glb", "asymmetric_rig_meta.json"]) {
        const src = path.join(attemptRec.staging_dir, fname);
        if (!fs.existsSync(src)) {
          return this.settleAttempt(jobId, {
            ...result,
            verdict: "failed",
            stage: "publish",
            diagnostics: { reason: `Missing required staged artifact: ${fname}` },
          });
        }
        const dst = path.join(attemptRec.publish_dir, fname);
        const tmpDst = `${dst}.tmp-${process.pid}`;
        fs.copyFileSync(src, tmpDst);
        fs.renameSync(tmpDst, dst);
        promoted[fname] = {
          path: dst,
          sha256: sha256File(dst),
        };
      }

      const publishedRecord = {
        job_id: jobId,
        attempt: result.attempt,
        cancellation_epoch: result.cancellation_epoch,
        source_input_digest: result.source_input_digest,
        stage: result.stage || "export",
        verdict: "passed",
        canonical_meta_sha256: result.canonical_meta_sha256,
        canonical_glb_sha256: result.canonical_glb_sha256,
        promoted_files: promoted,
      };

      attemptRec.status = "settled_succeeded";
      attemptRec.verdict = "passed";
      attemptRec.stage = result.stage || "export";
      attemptRec.diagnostics = result.diagnostics || { reason: "ok" };
      attemptRec.published_artifact_ref = promoted["asymmetric_rig.glb"].path;
      job.published_result = publishedRecord;
      job.events.push({
        type: "settled_succeeded",
        attempt: result.attempt,
        cancellation_epoch: result.cancellation_epoch,
        canonical_meta_sha256: result.canonical_meta_sha256,
        canonical_glb_sha256: result.canonical_glb_sha256,
      });
      this._save();
      return {
        accepted: true,
        code: "settled_succeeded",
        published: true,
        record: publishedRecord,
      };
    }

    // Failure terminal settlement — strictly zero promotion to publish_dir
    const failureRecord = {
      job_id: jobId,
      attempt: result.attempt,
      cancellation_epoch: result.cancellation_epoch,
      source_input_digest: result.source_input_digest,
      stage: result.stage || "unknown",
      verdict: result.verdict || "failed",
      diagnostics: result.diagnostics || { reason: "blender_exit_nonzero" },
      published_artifact_ref: null,
    };
    attemptRec.status = "settled_failed";
    attemptRec.verdict = failureRecord.verdict;
    attemptRec.stage = failureRecord.stage;
    attemptRec.diagnostics = failureRecord.diagnostics;
    attemptRec.published_artifact_ref = null;
    job.events.push({
      type: "settled_failed",
      attempt: result.attempt,
      cancellation_epoch: result.cancellation_epoch,
      stage: failureRecord.stage,
      reason: failureRecord.diagnostics?.reason || "failed",
    });
    this._save();
    return {
      accepted: true,
      code: "settled_failed",
      published: false,
      record: failureRecord,
    };
  }
}
