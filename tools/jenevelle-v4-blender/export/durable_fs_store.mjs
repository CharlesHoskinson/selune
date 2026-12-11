#!/usr/bin/env node
/**
 * Real OS-filesystem durable asset publisher & transactional CAS store
 * (`R1-H02`, `R2-C01`, `R2-H05`, `R3-H01`).
 *
 * Durability & Concurrency Invariants:
 * 1. Write-once immutable content-addressed blobs (`R2-C01`):
 *    - Every publish writes to a unique per-attempt temp file
 *      `v4_assets/.tmp-<sha256>-<pid>-<nonce>`, calls `fsyncSync`, verifies readback
 *      SHA-256 via compiled MoonBit `v4_bridge_sha256_bytes`, and promotes write-once
 *      via `fs.linkSync(tmpPath, finalPath)` (handling `EEXIST` safely by verifying the
 *      existing immutable file's SHA-256).
 *    - ALWAYS unlinks ONLY its own unique temp file; NEVER unlinks `v4_assets/<sha256>.glb`
 *      on `RevisionConflict`, `RevisionExhausted`, or any abort!
 * 2. Kernel-released `flock(2)` metadata CAS lock (`R3-H01`):
 *    - Executes every metadata critical section strictly inside `/usr/bin/flock -x -w <sec> meta/meta.lock`.
 *    - `meta/meta.lock` is NEVER unlinked and NEVER renamed — every contender locks the exact
 *      same kernel inode. It is mathematically impossible for a late contender to displace a
 *      live writer's lock, and holder death (`exit(7)` or `SIGKILL`) immediately releases
 *      kernel `LOCK_EX` on fd close.
 * 3. Inside the kernel-locked critical section, reads `meta/active.json`, runs compiled MoonBit
 *    `v4_bridge_publish_cas_step` / `v4_bridge_rollback_cas_step` (backed by
 *    `@proofs.v3_next_revision`), and writes `history.json` + `active.json` via
 *    temp-file + `fsyncSync` + atomic `renameSync` + dir `fsync`.
 *
 * Self-test (`--self-test`) proves across SEPARATE OS `node` processes:
 * 1. `R2-C01` reproducer: TWO concurrent OS processes publishing the EXACT SAME
 *    `asymmetric_rig.glb` synchronized via dual barriers (at absence check & pre-lock) ->
 *    `1` commits rev 1, loser hits `RevisionConflict`, 3rd fresh proc reads rev 1 blob intact.
 * 2. `R3-H01` / `R2-H05` simultaneous-contender handoff reproducers (`exit(7)` AND `SIGKILL`):
 *    A holder acquires kernel `flock` on `meta.lock` + writes partial temp meta; THREE
 *    simultaneous contenders wait on `meta.lock` targeting the SAME base revision; the holder
 *    abruptly terminates (`exit(7)` in run 1, `SIGKILL` in run 2) -> kernel releases `flock`
 *    immediately (<100ms), strictly serializing the 3 contenders into `1` winner + `2`
 *    `RevisionConflict` (zero double-commits, zero partial metadata exposed, exact SHA-256
 *    verified by a fresh process).
 * 3. `R1-H02` fresh-process reload recovery, crash BEFORE & AFTER metadata rename, and
 *    cross-process monotonic rollback.
 */

import { execFileSync, spawn, spawnSync } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const REPO_ROOT = path.resolve(__dirname, '../../..');
const FLOCK_BIN = '/usr/bin/flock';
const DEFAULT_BRIDGE_TARGET = '/home/charl/.cache/ai-scratch/v4-check-asset-publication-and-round-trip';
const REAL_ASYM_GLB = path.join(REPO_ROOT, 'tools/jenevelle-v4-blender/jobs/fixtures/asymmetric_rig.glb');

function newestMbtMtimeMs(dirs) {
  let newest = 0;
  for (const dir of dirs) {
    if (!fs.existsSync(dir)) continue;
    for (const ent of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, ent.name);
      if (ent.isDirectory()) {
        newest = Math.max(newest, newestMbtMtimeMs([full]));
      } else if (ent.name.endsWith('.mbt') || ent.name === 'moon.pkg') {
        newest = Math.max(newest, fs.statSync(full).mtimeMs);
      }
    }
  }
  return newest;
}

export function ensureCompiledBridge(targetDir = DEFAULT_BRIDGE_TARGET) {
  const bridgeJs = path.join(targetDir, 'js/release/build/v4_publish/bridge/bridge.js');
  const modDir = path.join(REPO_ROOT, 'libs/jenevelle');
  const srcNewest = newestMbtMtimeMs([
    path.join(modDir, 'v4_publish'),
    path.join(modDir, 'v4_gltf'),
  ]);
  const needsBuild = !fs.existsSync(bridgeJs) || fs.statSync(bridgeJs).mtimeMs < srcNewest;
  if (needsBuild) {
    execFileSync(
      'systemd-run',
      [
        '--user',
        '--scope',
        '-p',
        'MemoryMax=5G',
        '-p',
        'MemorySwapMax=2G',
        '--',
        'moon',
        'build',
        '--frozen',
        '--deny-warn',
        '--release',
        '--target',
        'js',
        '--target-dir',
        targetDir,
        'v4_publish/bridge',
      ],
      { cwd: modDir, stdio: 'pipe' }
    );
  }
  return bridgeJs;
}

function sleepMs(ms) {
  Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);
}

function fsyncDirBestEffort(dirPath) {
  try {
    const dirFd = fs.openSync(dirPath, 'r');
    try {
      fs.fsyncSync(dirFd);
    } finally {
      fs.closeSync(dirFd);
    }
  } catch {
    // Some virtual filesystems disallow directory fsync
  }
}

function fsyncWriteAtomic(destPath, contentBuf) {
  fs.mkdirSync(path.dirname(destPath), { recursive: true });
  const nonce = crypto.randomBytes(6).toString('hex');
  const tmpPath = `${destPath}.tmp.${process.pid}.${nonce}`;
  const fd = fs.openSync(tmpPath, 'wx', 0o644);
  try {
    fs.writeFileSync(fd, contentBuf);
    fs.fsyncSync(fd);
  } finally {
    fs.closeSync(fd);
  }
  fs.renameSync(tmpPath, destPath);
  fsyncDirBestEffort(path.dirname(destPath));
}

/**
 * Synchronizes `count` independent OS processes at a filesystem barrier directory.
 */
function waitAtBarrier(barrierDir, expectedCount, timeoutMs = 5000) {
  if (!barrierDir || expectedCount <= 1) return;
  fs.mkdirSync(barrierDir, { recursive: true });
  const marker = path.join(barrierDir, `proc-${process.pid}-${crypto.randomBytes(4).toString('hex')}`);
  fs.writeFileSync(marker, `${process.pid}\n`);
  const deadline = Date.now() + timeoutMs;
  while (Date.now() <= deadline) {
    const entries = fs.readdirSync(barrierDir).filter((n) => n.startsWith('proc-'));
    if (entries.length >= expectedCount) return;
    sleepMs(5);
  }
  throw new Error(`Barrier timeout at ${barrierDir} (expected ${expectedCount})`);
}

/**
 * Executes a metadata critical section strictly under Linux kernel `flock(2)` (`LOCK_EX`)
 * via `/usr/bin/flock` on `lockPath`. `lockPath` is NEVER unlinked or renamed (`R3-H01`).
 */
function runWithKernelFlock(lockPath, opPayload, timeoutSec = 10) {
  fs.mkdirSync(path.dirname(lockPath), { recursive: true });
  if (!fs.existsSync(lockPath)) {
    try {
      const fd = fs.openSync(lockPath, 'wx', 0o600);
      fs.closeSync(fd);
    } catch (err) {
      if (!err || err.code !== 'EEXIST') throw err;
    }
  }

  const res = spawnSync(
    FLOCK_BIN,
    ['-x', '-w', String(timeoutSec), lockPath, process.execPath, __filename, '--locked-op'],
    {
      input: JSON.stringify(opPayload),
      encoding: 'utf8',
      maxBuffer: 8 * 1024 * 1024,
    }
  );
  if (res.error) {
    throw res.error;
  }
  const stdout = (res.stdout || '').trim();
  if (!stdout) {
    throw new Error(
      `Kernel flock metadata op failed (status=${res.status}, signal=${res.signal}): ${(res.stderr || '').trim()}`
    );
  }
  return JSON.parse(stdout);
}

/**
 * Executes strictly inside `/usr/bin/flock -x meta.lock` (`--locked-op`).
 */
async function executeLockedOpFromStdin() {
  const raw = fs.readFileSync(0, 'utf8');
  const req = JSON.parse(raw);
  const bridgeJs = ensureCompiledBridge(req.targetDir || DEFAULT_BRIDGE_TARGET);
  const bridge = await import(bridgeJs);
  const metaDir = path.join(req.rootDir, 'meta');
  const assetsDir = path.join(req.rootDir, 'v4_assets');
  const activeMetaPath = path.join(metaDir, 'active.json');
  const historyPath = path.join(metaDir, 'history.json');
  fs.mkdirSync(metaDir, { recursive: true });

  const readActive = () => (fs.existsSync(activeMetaPath) ? JSON.parse(fs.readFileSync(activeMetaPath, 'utf8')) : null);
  const readHistory = () => (fs.existsSync(historyPath) ? JSON.parse(fs.readFileSync(historyPath, 'utf8')) : {});

  if (req.kind === 'cas-publish') {
    const durableActive = readActive();
    const durableRev = durableActive ? durableActive.revision : 0;

    // In-transaction CAS step via compiled MoonBit @proofs.v3_next_revision
    const casRes = JSON.parse(
      bridge.v4_bridge_publish_cas_step(durableRev, req.expectedBaseRevision, req.ceiling, true, true)
    );
    if (!casRes.admitted) {
      // NEVER unlink `v4_assets/<sha256>.glb` on CAS conflict/abort (`R2-C01`)!
      console.log(
        JSON.stringify({
          ok: false,
          error: durableRev !== req.expectedBaseRevision ? 'RevisionConflict' : 'RevisionExhausted',
          expected: req.expectedBaseRevision,
          actual: durableRev,
        })
      );
      return;
    }

    const committed = {
      revision: casRes.next_revision,
      scene_revision: req.sceneRevision,
      artifact_digest: req.actualSha,
      validation_digest: req.validationSha256,
      namespace_key: `v4_assets/${req.actualSha}.glb`,
      restored_from_revision: null,
    };
    const hist = readHistory();
    hist[req.actualSha] = committed;
    fsyncWriteAtomic(historyPath, Buffer.from(JSON.stringify(hist, null, 2) + '\n', 'utf8'));
    fsyncWriteAtomic(activeMetaPath, Buffer.from(JSON.stringify(committed, null, 2) + '\n', 'utf8'));
    console.log(JSON.stringify({ ok: true, active: committed }));
    return;
  }

  if (req.kind === 'cas-rollback') {
    const durableActive = readActive();
    const durableRev = durableActive ? durableActive.revision : 0;
    const hist = readHistory();
    const prior = hist[req.targetDigest];
    if (!prior) {
      console.log(JSON.stringify({ ok: false, error: 'RollbackArtifactMissing', targetDigest: req.targetDigest }));
      return;
    }
    const blobPath = path.join(assetsDir, `${req.targetDigest}.glb`);
    if (!fs.existsSync(blobPath)) {
      console.log(JSON.stringify({ ok: false, error: 'RollbackBlobMissing', targetDigest: req.targetDigest }));
      return;
    }
    const readbackSha = bridge.v4_bridge_sha256_bytes(new Uint8Array(fs.readFileSync(blobPath)));
    if (readbackSha !== req.targetDigest) {
      console.log(
        JSON.stringify({
          ok: false,
          error: 'ReadbackVerificationFailed',
          expected: req.targetDigest,
          actual: readbackSha,
        })
      );
      return;
    }

    // In-transaction monotonic rollback CAS via compiled MoonBit @proofs.v3_next_revision
    const casRes = JSON.parse(
      bridge.v4_bridge_rollback_cas_step(
        durableRev,
        req.expectedBaseRevision,
        req.ceiling,
        prior.revision,
        true,
        true,
        true
      )
    );
    if (!casRes.admitted) {
      console.log(
        JSON.stringify({
          ok: false,
          error: durableRev !== req.expectedBaseRevision ? 'RevisionConflict' : 'NonMonotonicRollbackRejected',
          expected: req.expectedBaseRevision,
          actual: durableRev,
        })
      );
      return;
    }

    const restored = {
      ...prior,
      revision: casRes.next_revision,
      restored_from_revision: prior.revision,
    };
    fsyncWriteAtomic(activeMetaPath, Buffer.from(JSON.stringify(restored, null, 2) + '\n', 'utf8'));
    console.log(JSON.stringify({ ok: true, active: restored }));
    return;
  }

  throw new Error(`Unknown --locked-op kind: ${req.kind}`);
}

export class DurableFsAssetPublisher {
  constructor(rootDir, bridgeMod, ceiling = 2147483647, targetDir = DEFAULT_BRIDGE_TARGET) {
    this.rootDir = path.resolve(rootDir);
    this.assetsDir = path.join(this.rootDir, 'v4_assets');
    this.metaDir = path.join(this.rootDir, 'meta');
    this.activeMetaPath = path.join(this.metaDir, 'active.json');
    this.historyPath = path.join(this.metaDir, 'history.json');
    this.lockPath = path.join(this.metaDir, 'meta.lock');
    this.bridge = bridgeMod;
    this.ceiling = ceiling;
    this.targetDir = targetDir;
    fs.mkdirSync(this.assetsDir, { recursive: true });
    fs.mkdirSync(this.metaDir, { recursive: true });
  }

  blobPath(digest) {
    if (!/^[a-f0-9]{64}$/.test(digest)) {
      throw new Error(`Invalid sha256 digest: ${digest}`);
    }
    return path.join(this.assetsDir, `${digest}.glb`);
  }

  readActive() {
    if (!fs.existsSync(this.activeMetaPath)) return null;
    return JSON.parse(fs.readFileSync(this.activeMetaPath, 'utf8'));
  }

  readHistory() {
    if (!fs.existsSync(this.historyPath)) return {};
    return JSON.parse(fs.readFileSync(this.historyPath, 'utf8'));
  }

  readActivePayload() {
    const active = this.readActive();
    if (!active) return null;
    const p = this.blobPath(active.artifact_digest);
    if (!fs.existsSync(p)) {
      return { active, blob_exists: false, payload_readable: false, bytes: null, sha256: null };
    }
    const buf = new Uint8Array(fs.readFileSync(p));
    const actualSha = this.bridge.v4_bridge_sha256_bytes(buf);
    if (actualSha !== active.artifact_digest) {
      throw new Error(`Active payload readback corruption: expected=${active.artifact_digest}, actual=${actualSha}`);
    }
    return { active, blob_exists: true, payload_readable: true, bytes: buf, sha256: actualSha };
  }

  /**
   * Write-once immutable content-addressed staging (`R2-C01`):
   * - Writes to unique `.tmp-<sha256>-<pid>-<nonce>`, fsyncs, verifies readback SHA-256.
   * - Promotes via `fs.linkSync(tmp, dest)` (catching `EEXIST` and verifying existing dest).
   * - Unlinks ONLY its own unique temp file; NEVER unlinks `dest`!
   */
  stageImmutableBlob(actualSha, bytes, absenceBarrierDir = null, absenceBarrierCount = 0) {
    const destBlob = this.blobPath(actualSha);
    if (fs.existsSync(destBlob)) {
      const existing = new Uint8Array(fs.readFileSync(destBlob));
      const existingSha = this.bridge.v4_bridge_sha256_bytes(existing);
      if (existingSha !== actualSha) {
        return { ok: false, error: 'ReadbackVerificationFailed', expected: actualSha, actual: existingSha };
      }
      return { ok: true, destBlob };
    }
    if (absenceBarrierDir && absenceBarrierCount > 1) {
      waitAtBarrier(absenceBarrierDir, absenceBarrierCount);
    }

    const nonce = crypto.randomBytes(6).toString('hex');
    const tmpBlob = path.join(this.assetsDir, `.tmp-${actualSha}-${process.pid}-${nonce}`);
    try {
      const fd = fs.openSync(tmpBlob, 'wx', 0o644);
      try {
        fs.writeFileSync(fd, bytes);
        fs.fsyncSync(fd);
      } finally {
        fs.closeSync(fd);
      }

      const tmpReadback = new Uint8Array(fs.readFileSync(tmpBlob));
      const tmpSha = this.bridge.v4_bridge_sha256_bytes(tmpReadback);
      if (tmpSha !== actualSha) {
        return { ok: false, error: 'ReadbackVerificationFailed', expected: actualSha, actual: tmpSha };
      }

      try {
        fs.linkSync(tmpBlob, destBlob);
        fsyncDirBestEffort(this.assetsDir);
      } catch (linkErr) {
        if (!linkErr || linkErr.code !== 'EEXIST') throw linkErr;
      }
    } finally {
      // ALWAYS unlink ONLY our unique temp file — NEVER `destBlob`!
      try {
        fs.unlinkSync(tmpBlob);
      } catch {
        // ignore
      }
    }

    const finalReadback = new Uint8Array(fs.readFileSync(destBlob));
    const finalSha = this.bridge.v4_bridge_sha256_bytes(finalReadback);
    if (finalSha !== actualSha) {
      return { ok: false, error: 'ReadbackVerificationFailed', expected: actualSha, actual: finalSha };
    }
    return { ok: true, destBlob };
  }

  publish({
    payload,
    expectedBaseRevision,
    sceneRevision,
    validationSha256,
    fault = null,
    absenceBarrierDir = null,
    absenceBarrierCount = 0,
    preLockBarrierDir = null,
    preLockBarrierCount = 0,
  }) {
    const bytes = payload instanceof Uint8Array ? payload : new Uint8Array(payload);
    const actualSha = this.bridge.v4_bridge_sha256_bytes(bytes);

    if (!validationSha256 || !/^[a-f0-9]{64}$/.test(validationSha256)) {
      return { ok: false, error: 'UnvalidatedArtifact', active: this.readActive() };
    }

    // 1. Write-once immutable staging + readback SHA-256 verification (`R2-C01`)
    const staged = this.stageImmutableBlob(actualSha, bytes, absenceBarrierDir, absenceBarrierCount);
    if (!staged.ok) {
      return staged;
    }

    if (preLockBarrierDir && preLockBarrierCount > 1) {
      waitAtBarrier(preLockBarrierDir, preLockBarrierCount);
    }

    if (fault === 'crash-before-commit') {
      return { ok: false, error: 'CommitInterruptedBeforeMetadata', orphan_blob: staged.destBlob };
    }

    // 2. Single atomic metadata CAS strictly under kernel-released `flock(2)` (`R3-H01`)
    const lockedRes = runWithKernelFlock(this.lockPath, {
      kind: 'cas-publish',
      rootDir: this.rootDir,
      targetDir: this.targetDir,
      ceiling: this.ceiling,
      expectedBaseRevision,
      sceneRevision,
      actualSha,
      validationSha256,
    });

    if (!lockedRes.ok) {
      return lockedRes;
    }

    if (fault === 'crash-after-commit') {
      return {
        ok: false,
        error: 'CommitInterruptedAfterMetadata',
        committed_revision: lockedRes.active.revision,
      };
    }

    return lockedRes;
  }

  restoreSnapshot({ targetDigest, expectedBaseRevision }) {
    return runWithKernelFlock(this.lockPath, {
      kind: 'cas-rollback',
      rootDir: this.rootDir,
      targetDir: this.targetDir,
      ceiling: this.ceiling,
      targetDigest,
      expectedBaseRevision,
    });
  }

  rollback(opts) {
    return this.restoreSnapshot(opts);
  }
}

async function runSubprocessOp(args) {
  const targetDir = args.targetDir || DEFAULT_BRIDGE_TARGET;
  const bridgeJs = ensureCompiledBridge(targetDir);
  const bridge = await import(bridgeJs);
  const pub = new DurableFsAssetPublisher(args.storeDir, bridge, 2147483647, targetDir);

  if (args.op === 'publish') {
    const payload = args.payloadFile
      ? fs.readFileSync(args.payloadFile)
      : Buffer.from(args.payloadText, 'utf8');
    const payloadSha = bridge.v4_bridge_sha256_bytes(new Uint8Array(payload));
    const valSha = bridge.v4_bridge_sha256_bytes(new Uint8Array(Buffer.from('khronos-val:' + payloadSha, 'utf8')));
    const res = pub.publish({
      payload,
      expectedBaseRevision: Number(args.baseRev),
      sceneRevision: Number(args.sceneRev || 1),
      validationSha256: valSha,
      fault: args.fault || null,
      absenceBarrierDir: args.absenceBarrierDir || null,
      absenceBarrierCount: Number(args.barrierCount || 0),
      preLockBarrierDir: args.barrierDir || null,
      preLockBarrierCount: Number(args.barrierCount || 0),
    });
    console.log(JSON.stringify(res));
    process.exit(res.ok ? 0 : 2);
  }
  if (args.op === 'read') {
    const data = pub.readActivePayload();
    console.log(
      JSON.stringify(
        data
          ? {
              ok: data.blob_exists && data.payload_readable,
              blob_exists: data.blob_exists,
              payload_readable: data.payload_readable,
              active: data.active,
              sha256: data.sha256,
              bytes_len: data.bytes ? data.bytes.length : 0,
            }
          : { ok: false, blob_exists: false, payload_readable: false, active: null }
      )
    );
    process.exit(0);
  }
  if (args.op === 'restore') {
    const res = pub.restoreSnapshot({
      targetDigest: args.targetDigest,
      expectedBaseRevision: Number(args.baseRev),
    });
    console.log(JSON.stringify(res));
    process.exit(res.ok ? 0 : 2);
  }
  if (args.op === 'hold-flock-until-signal') {
    // Runs strictly INSIDE `/usr/bin/flock -x meta.lock`!
    // Writes a partial temp metadata file, signals ready, then either exits(7) after a brief delay or waits for SIGKILL.
    fs.writeFileSync(`${pub.activeMetaPath}.tmp.${process.pid}.partial`, '{"revision":999,"truncated":');
    if (args.readyFile) {
      fs.writeFileSync(args.readyFile, `${process.pid}\n`);
    }
    if (args.exitAfterFile) {
      const deadline = Date.now() + 5000;
      while (!fs.existsSync(args.exitAfterFile) && Date.now() < deadline) {
        sleepMs(5);
      }
      process.exit(7);
    }
    setInterval(() => {}, 1000);
    return;
  }
  throw new Error(`Unknown op: ${args.op}`);
}

function invokeChild(extraArgs) {
  try {
    const out = execFileSync(process.execPath, [__filename, ...extraArgs], {
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'pipe'],
    });
    return { exitCode: 0, json: JSON.parse(out.trim()) };
  } catch (err) {
    const stdout = (err.stdout || '').toString().trim();
    return { exitCode: err.status || 1, json: stdout ? JSON.parse(stdout) : { error: String(err.message) } };
  }
}

function spawnChildAsync(extraArgs) {
  return new Promise((resolve) => {
    const child = spawn(process.execPath, [__filename, ...extraArgs], {
      stdio: ['ignore', 'pipe', 'pipe'],
    });
    let stdout = '';
    let stderr = '';
    child.stdout.on('data', (d) => {
      stdout += d.toString();
    });
    child.stderr.on('data', (d) => {
      stderr += d.toString();
    });
    child.on('close', (code, signal) => {
      let json = null;
      try {
        json = stdout.trim() ? JSON.parse(stdout.trim()) : null;
      } catch {
        json = { raw: stdout.trim(), stderr: stderr.trim() };
      }
      resolve({ exitCode: code, signal, json, stderr });
    });
  });
}

/**
 * R3-H01 / R2-H05 Simultaneous-Contender Kernel-Flock Handoff Reproducer:
 * 1. Holder acquires kernel `flock(2)` on `meta.lock` and writes a partial temp metadata file.
 * 2. Spawn 3 simultaneous contenders targeting `expected_base=baseRev` (2 contenders already queued
 *    behind the holder, plus a 3rd contender launched right at the handoff!).
 * 3. Abruptly terminate the holder (`exit7` or `sigkill`).
 * 4. Verify kernel releases `flock` immediately (<1000ms; typically <100ms) and strictly serializes
 *    all 3 contenders into EXACTLY 1 winner + 2 `RevisionConflict`, zero double-commits, zero
 *    partial metadata exposed, and intact SHA-256 readback from a fresh process!
 */
async function runKernelFlockHandoffScenario({
  storeDir,
  targetDir,
  baseRev,
  sceneRev,
  mode, // 'exit7' | 'sigkill'
  workSubDir,
}) {
  const lockPath = path.join(storeDir, 'meta', 'meta.lock');
  const readyFile = path.join(workSubDir, `holder-${mode}.ready`);
  const triggerExitFile = path.join(workSubDir, `holder-${mode}.go`);
  const common = ['--store-dir', storeDir, '--target-dir', targetDir];
  const lockInoBefore = fs.statSync(lockPath).ino;

  // Direct kernel flock(2) release-latency probe (<100ms on abrupt exit(7) or SIGKILL)
  const probeReady = path.join(workSubDir, `probe-${mode}.ready`);
  const probeGo = path.join(workSubDir, `probe-${mode}.go`);
  const probeHolderArgs = [
    '-x',
    lockPath,
    process.execPath,
    __filename,
    ...common,
    '--op',
    'hold-flock-until-signal',
    '--ready-file',
    probeReady,
  ];
  if (mode === 'exit7') {
    probeHolderArgs.push('--exit-after-file', probeGo);
  }
  const probeHolder = spawn(FLOCK_BIN, probeHolderArgs, { stdio: 'ignore' });
  const probeHolderDone = new Promise((resolve) =>
    probeHolder.on('close', (code, signal) => resolve({ code, signal }))
  );
  const pWait = Date.now();
  while (!fs.existsSync(probeReady) && Date.now() - pWait < 3000) {
    sleepMs(5);
  }
  if (!fs.existsSync(probeReady)) {
    probeHolder.kill('SIGKILL');
    throw new Error(`Probe flock holder did not become ready (${mode})`);
  }
  // Queue a native flock waiter directly on meta.lock
  const probeWaiter = spawn(FLOCK_BIN, ['-x', '-w', '5', lockPath, '/bin/true'], { stdio: 'ignore' });
  const probeWaiterDone = new Promise((resolve) =>
    probeWaiter.on('close', (code) => resolve({ code, acquiredAt: Date.now() }))
  );
  sleepMs(40);
  const tReleaseStart = Date.now();
  if (mode === 'exit7') {
    fs.writeFileSync(probeGo, 'exit-now\n');
  } else {
    const pChildPid = Number(fs.readFileSync(probeReady, 'utf8').trim());
    try {
      process.kill(pChildPid, 'SIGKILL');
    } catch {
      // ignore
    }
    probeHolder.kill('SIGKILL');
  }
  const [probeHolderRes, probeWaiterRes] = await Promise.all([probeHolderDone, probeWaiterDone]);
  const kernelReleaseMs = Math.max(0, probeWaiterRes.acquiredAt - tReleaseStart);

  const holderArgs = [
    '-x',
    lockPath,
    process.execPath,
    __filename,
    ...common,
    '--op',
    'hold-flock-until-signal',
    '--ready-file',
    readyFile,
  ];
  if (mode === 'exit7') {
    holderArgs.push('--exit-after-file', triggerExitFile);
  }
  const holder = spawn(FLOCK_BIN, holderArgs, { stdio: 'ignore' });
  const holderDone = new Promise((resolve) => holder.on('close', (code, signal) => resolve({ code, signal })));

  // Wait until holder is strictly inside kernel `flock`
  const waitStart = Date.now();
  while (!fs.existsSync(readyFile) && Date.now() - waitStart < 3000) {
    sleepMs(5);
  }
  if (!fs.existsSync(readyFile)) {
    holder.kill('SIGKILL');
    throw new Error(`Flock holder did not become ready (${mode})`);
  }

  // Launch 2 contenders queued on kernel `flock` while holder still holds lock
  const c1Prom = spawnChildAsync([
    ...common,
    '--op',
    'publish',
    '--base-rev',
    String(baseRev),
    '--scene-rev',
    String(sceneRev),
    '--payload',
    `glb-handoff-${mode}-contender-1`,
  ]);
  const c2Prom = spawnChildAsync([
    ...common,
    '--op',
    'publish',
    '--base-rev',
    String(baseRev),
    '--scene-rev',
    String(sceneRev),
    '--payload',
    `glb-handoff-${mode}-contender-2`,
  ]);

  // Give contenders 80ms to stage blobs and block inside kernel flock(2)
  sleepMs(80);

  // Trigger holder abrupt death AND launch 3rd contender right at the handoff!
  const tHandoffStart = Date.now();
  const c3Prom = spawnChildAsync([
    ...common,
    '--op',
    'publish',
    '--base-rev',
    String(baseRev),
    '--scene-rev',
    String(sceneRev),
    '--payload',
    `glb-handoff-${mode}-contender-3`,
  ]);

  if (mode === 'exit7') {
    fs.writeFileSync(triggerExitFile, 'exit-now\n');
  } else {
    // Kill BOTH child node PID and flock wrapper with SIGKILL to verify kernel fd cleanup
    const childPid = Number(fs.readFileSync(readyFile, 'utf8').trim());
    try {
      process.kill(childPid, 'SIGKILL');
    } catch {
      // ignore if already gone
    }
    holder.kill('SIGKILL');
  }

  const [holderOutcome, r1, r2, r3] = await Promise.all([holderDone, c1Prom, c2Prom, c3Prom]);
  const handoffElapsedMs = Date.now() - tHandoffStart;
  const lockInoAfter = fs.statSync(lockPath).ino;

  const all = [r1, r2, r3];
  const winners = all.filter((r) => r.exitCode === 0 && r.json?.ok === true);
  const conflicts = all.filter((r) => r.exitCode !== 0 && r.json?.error === 'RevisionConflict');
  const freshVerify = invokeChild([...common, '--op', 'read']);

  const winnerSha = winners.length === 1 ? winners[0].json.active?.artifact_digest : null;
  const ok =
    probeWaiterRes.code === 0 &&
    kernelReleaseMs < 100 &&
    (mode === 'exit7'
      ? probeHolderRes.code === 7 && holderOutcome.code === 7
      : (probeHolderRes.signal === 'SIGKILL' || probeHolderRes.code !== 0) &&
        (holderOutcome.signal === 'SIGKILL' || holderOutcome.code !== 0)) &&
    lockInoBefore === lockInoAfter &&
    winners.length === 1 &&
    conflicts.length === 2 &&
    winners[0].json.active?.revision === baseRev + 1 &&
    freshVerify.exitCode === 0 &&
    freshVerify.json.blob_exists === true &&
    freshVerify.json.payload_readable === true &&
    freshVerify.json.active?.revision === baseRev + 1 &&
    freshVerify.json.sha256 === winnerSha;

  return {
    ok,
    mode,
    lock_inode_unchanged: lockInoBefore === lockInoAfter,
    kernel_release_ms: kernelReleaseMs,
    kernel_release_under_100ms: kernelReleaseMs < 100,
    holder_outcome: holderOutcome,
    winners_count: winners.length,
    conflicts_count: conflicts.length,
    handoff_elapsed_ms: handoffElapsedMs,
    committed_revision: freshVerify.json.active?.revision,
    sha256_match: freshVerify.json.sha256 === winnerSha,
  };
}

async function runSelfTest(workDir, targetDir) {
  fs.rmSync(workDir, { recursive: true, force: true });
  fs.mkdirSync(workDir, { recursive: true });

  const bridgeJs = ensureCompiledBridge(targetDir);
  const bridge = await import(bridgeJs);
  const asymSha = bridge.v4_bridge_sha256_bytes(new Uint8Array(fs.readFileSync(REAL_ASYM_GLB)));

  // === TEST A: R2-C01 CRITICAL REPRODUCER ===
  const raceStoreDir = path.join(workDir, 'r2-c01-same-digest-race');
  const absenceBarrierDir = path.join(workDir, 'r2-c01-absence-barrier');
  const barrierDir = path.join(workDir, 'r2-c01-lock-barrier');
  const raceCommon = [
    '--store-dir',
    raceStoreDir,
    '--target-dir',
    targetDir,
    '--op',
    'publish',
    '--base-rev',
    '0',
    '--scene-rev',
    '1',
    '--payload-file',
    REAL_ASYM_GLB,
    '--absence-barrier-dir',
    absenceBarrierDir,
    '--barrier-dir',
    barrierDir,
    '--barrier-count',
    '2',
  ];
  const [race1, race2] = await Promise.all([spawnChildAsync(raceCommon), spawnChildAsync(raceCommon)]);
  const raceVerify = invokeChild(['--store-dir', raceStoreDir, '--target-dir', targetDir, '--op', 'read']);

  const raceWinners = [race1, race2].filter((r) => r.exitCode === 0 && r.json?.ok === true).length;
  const raceConflicts = [race1, race2].filter(
    (r) => r.exitCode !== 0 && r.json?.error === 'RevisionConflict'
  ).length;
  const sameDigestConcurrentRaceOk =
    raceWinners === 1 &&
    raceConflicts === 1 &&
    raceVerify.exitCode === 0 &&
    raceVerify.json.blob_exists === true &&
    raceVerify.json.payload_readable === true &&
    raceVerify.json.active?.revision === 1 &&
    raceVerify.json.sha256 === asymSha;

  // === TEST B: R3-H01 / R2-H05 KERNEL FLOCK SIMULTANEOUS RECLAIMERS + HANDOFF (exit(7) & SIGKILL) ===
  const lockStoreDir = path.join(workDir, 'r3-h01-kernel-flock');
  const lockSubDir = path.join(workDir, 'r3-h01-tmp');
  fs.mkdirSync(lockSubDir, { recursive: true });
  const seedLock = invokeChild([
    '--store-dir',
    lockStoreDir,
    '--target-dir',
    targetDir,
    '--op',
    'publish',
    '--base-rev',
    '0',
    '--scene-rev',
    '1',
    '--payload-file',
    REAL_ASYM_GLB,
  ]);
  const handoffExit7 = await runKernelFlockHandoffScenario({
    storeDir: lockStoreDir,
    targetDir,
    baseRev: 1,
    sceneRev: 2,
    mode: 'exit7',
    workSubDir: lockSubDir,
  });
  const handoffSigkill = await runKernelFlockHandoffScenario({
    storeDir: lockStoreDir,
    targetDir,
    baseRev: 2,
    sceneRev: 3,
    mode: 'sigkill',
    workSubDir: lockSubDir,
  });

  // === TEST C: R1-H02 DURABLE RELOAD, COMPETING WRITERS, CRASH BEFORE/AFTER COMMIT & ROLLBACK ===
  const storeDir = path.join(workDir, 'durable-fs-store');
  const common = ['--store-dir', storeDir, '--target-dir', targetDir];

  const p1 = invokeChild([...common, '--op', 'publish', '--base-rev', '0', '--scene-rev', '1', '--payload', 'glb-durable-v1']);
  const p2 = invokeChild([...common, '--op', 'publish', '--base-rev', '1', '--scene-rev', '2', '--payload', 'glb-durable-v2']);
  const reloadRead = invokeChild([...common, '--op', 'read']);

  const freshReloadOk =
    p1.exitCode === 0 &&
    p1.json.active.revision === 1 &&
    p2.exitCode === 0 &&
    p2.json.active.revision === 2 &&
    reloadRead.exitCode === 0 &&
    reloadRead.json.active.revision === 2 &&
    reloadRead.json.sha256 === p2.json.active.artifact_digest;

  const wA = invokeChild([...common, '--op', 'publish', '--base-rev', '2', '--scene-rev', '3', '--payload', 'glb-writer-A-v3']);
  const wB = invokeChild([...common, '--op', 'publish', '--base-rev', '2', '--scene-rev', '3', '--payload', 'glb-writer-B-stale']);
  const afterRace = invokeChild([...common, '--op', 'read']);
  const competingWritersOk =
    wA.exitCode === 0 &&
    wA.json.active.revision === 3 &&
    wB.exitCode !== 0 &&
    wB.json.error === 'RevisionConflict' &&
    wB.json.expected === 2 &&
    wB.json.actual === 3 &&
    afterRace.json.active.revision === 3 &&
    afterRace.json.sha256 === wA.json.active.artifact_digest;

  const preCrash = invokeChild([
    ...common,
    '--op',
    'publish',
    '--base-rev',
    '3',
    '--scene-rev',
    '4',
    '--payload',
    'glb-orphan-before-commit',
    '--fault',
    'crash-before-commit',
  ]);
  const afterPreCrash = invokeChild([...common, '--op', 'read']);
  const crashBeforeOk =
    preCrash.exitCode !== 0 &&
    preCrash.json.error === 'CommitInterruptedBeforeMetadata' &&
    fs.existsSync(preCrash.json.orphan_blob) &&
    afterPreCrash.json.active.revision === 3 &&
    afterPreCrash.json.sha256 === wA.json.active.artifact_digest;

  const postCrash = invokeChild([
    ...common,
    '--op',
    'publish',
    '--base-rev',
    '3',
    '--scene-rev',
    '4',
    '--payload',
    'glb-committed-after-crash-v4',
    '--fault',
    'crash-after-commit',
  ]);
  const afterPostCrash = invokeChild([...common, '--op', 'read']);
  const crashAfterOk =
    postCrash.exitCode !== 0 &&
    postCrash.json.error === 'CommitInterruptedAfterMetadata' &&
    postCrash.json.committed_revision === 4 &&
    afterPostCrash.json.active.revision === 4 &&
    afterPostCrash.json.active.scene_revision === 4;

  const rollbackRes = invokeChild([
    ...common,
    '--op',
    'restore',
    '--base-rev',
    '4',
    '--target-digest',
    p1.json.active.artifact_digest,
  ]);
  const afterRollback = invokeChild([...common, '--op', 'read']);
  const rollbackOk =
    rollbackRes.exitCode === 0 &&
    rollbackRes.json.active.revision === 5 &&
    rollbackRes.json.active.restored_from_revision === 1 &&
    afterRollback.json.active.revision === 5 &&
    afterRollback.json.sha256 === p1.json.active.artifact_digest;

  const allOk =
    seedLock.exitCode === 0 &&
    sameDigestConcurrentRaceOk &&
    handoffExit7.ok &&
    handoffSigkill.ok &&
    freshReloadOk &&
    competingWritersOk &&
    crashBeforeOk &&
    crashAfterOk &&
    rollbackOk;

  const report = {
    verdict: allOk ? 'passed' : 'failed',
    lock_mechanism: 'kernel_flock(2)_via_/usr/bin/flock',
    r2_c01_same_digest_concurrent_race_ok: sameDigestConcurrentRaceOk,
    r2_c01_details: {
      winners: raceWinners,
      conflicts: raceConflicts,
      blob_exists: raceVerify.json.blob_exists,
      payload_readable: raceVerify.json.payload_readable,
      sha256: raceVerify.json.sha256,
      expected_sha256: asymSha,
    },
    r3_h01_kernel_flock_handoff_exit7: handoffExit7,
    r3_h01_kernel_flock_handoff_sigkill: handoffSigkill,
    fresh_process_reload_ok: freshReloadOk,
    competing_os_writers_cas_ok: competingWritersOk,
    crash_before_commit_recovers_prior_ok: crashBeforeOk,
    crash_after_commit_recovers_new_ok: crashAfterOk,
    fresh_process_monotonic_rollback_ok: rollbackOk,
    final_revision: afterRollback.json.active.revision,
    final_digest: afterRollback.json.sha256,
  };
  console.log(JSON.stringify(report, null, 2));
  process.exit(allOk ? 0 : 1);
}

// CLI entrypoint
if (process.argv[1] && path.resolve(process.argv[1]) === path.resolve(__filename)) {
  const argv = process.argv.slice(2);
  if (argv.includes('--locked-op')) {
    await executeLockedOpFromStdin();
    process.exit(0);
  }

  const parsed = {};
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === '--self-test') parsed.selfTest = true;
    else if (argv[i] === '--work-dir') parsed.workDir = argv[++i];
    else if (argv[i] === '--store-dir') parsed.storeDir = argv[++i];
    else if (argv[i] === '--target-dir') parsed.targetDir = argv[++i];
    else if (argv[i] === '--op') parsed.op = argv[++i];
    else if (argv[i] === '--base-rev') parsed.baseRev = argv[++i];
    else if (argv[i] === '--scene-rev') parsed.sceneRev = argv[++i];
    else if (argv[i] === '--payload') parsed.payloadText = argv[++i];
    else if (argv[i] === '--payload-file') parsed.payloadFile = argv[++i];
    else if (argv[i] === '--fault') parsed.fault = argv[++i];
    else if (argv[i] === '--target-digest') parsed.targetDigest = argv[++i];
    else if (argv[i] === '--absence-barrier-dir') parsed.absenceBarrierDir = argv[++i];
    else if (argv[i] === '--barrier-dir') parsed.barrierDir = argv[++i];
    else if (argv[i] === '--barrier-count') parsed.barrierCount = argv[++i];
    else if (argv[i] === '--ready-file') parsed.readyFile = argv[++i];
    else if (argv[i] === '--exit-after-file') parsed.exitAfterFile = argv[++i];
  }

  if (parsed.selfTest) {
    const wd = parsed.workDir || '/home/charl/.cache/ai-scratch/v4-r4-n09/fs-store-test';
    const td = parsed.targetDir || DEFAULT_BRIDGE_TARGET;
    await runSelfTest(wd, td);
  } else if (parsed.op) {
    await runSubprocessOp(parsed);
  } else {
    console.error('Usage: node durable_fs_store.mjs --self-test [--work-dir DIR] [--target-dir DIR]');
    process.exit(64);
  }
}
