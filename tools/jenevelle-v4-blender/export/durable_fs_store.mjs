#!/usr/bin/env node
/**
 * Real OS-filesystem durable asset publisher & transactional CAS store
 * (`R1-H02`, `R2-C01`, `R2-H05`).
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
 * 2. Dead-owner-safe metadata CAS lock (`R2-H05`):
 *    - Acquires `meta/meta.lock` via atomic temp-file write+fsync + `fs.linkSync`
 *      containing `{ pid, startTicks, nonce, createdAtMs }` where `startTicks` is Linux
 *      `/proc/<pid>/stat` field 22 (`starttime`) so PID reuse cannot fool liveness checks.
 *    - On `EEXIST`, verifies whether owner PID is alive with matching `startTicks` (and
 *      not zombie `'Z'`). If the owner died (`exit(7)` / `SIGKILL`), atomically reclaims
 *      the abandoned lock via `fs.renameSync(lockPath, reclaimPath)`, confirms the dead
 *      owner's `nonce`, unlinks `reclaimPath`, and retries acquisition without disturbing
 *      any live writer.
 * 3. Inside the exclusive lock, reads `meta/active.json`, runs compiled MoonBit
 *    `v4_bridge_publish_cas_step` / `v4_bridge_rollback_cas_step` (backed by
 *    `@proofs.v3_next_revision`), and writes `history.json` + `active.json` via
 *    temp-file + `fsyncSync` + atomic `renameSync`.
 *
 * Self-test (`--self-test`) proves across SEPARATE OS `node` processes:
 * 1. Fresh-process reload recovery (rev 1 -> rev 2 -> brand-new proc reads rev 2)
 * 2. Competing OS writers on distinct payloads (CAS conflict inside lock)
 * 3. `R2-C01` reproducer: TWO concurrent OS processes publishing the EXACT SAME
 *    `asymmetric_rig.glb` synchronized via a barrier before lock acquisition -> 1 commits
 *    rev 1, loser hits `RevisionConflict`, 3rd fresh proc reads rev 1 blob intact!
 * 4. `R2-H05` reproducer A & B: real child holds `meta.lock` + writes partial temp meta
 *    and dies via `exit(7)` AND via `SIGKILL` -> fresh writer recovers lock in <1s and
 *    commits next revision with zero partial metadata exposed!
 * 5. Crash BEFORE and AFTER metadata rename + cross-process monotonic rollback.
 */

import { execFileSync, spawn } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const REPO_ROOT = path.resolve(__dirname, '../../..');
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
 * Reads Linux `/proc/<pid>/stat` process state and field 22 (`starttime` ticks).
 * Returns `{ state, startTicks }` or `null` if the process does not exist.
 */
function readProcInfo(pid) {
  if (!Number.isInteger(pid) || pid <= 0) return null;
  try {
    const raw = fs.readFileSync(`/proc/${pid}/stat`, 'utf8');
    const closeIdx = raw.lastIndexOf(')');
    if (closeIdx < 0) return null;
    const fields = raw.slice(closeIdx + 2).trim().split(/\s+/);
    // Field 3 (state) is fields[0]; Field 22 (starttime) is fields[19].
    if (fields.length < 20) return null;
    return { state: fields[0], startTicks: fields[19] };
  } catch {
    return null;
  }
}

function isLockOwnerAlive(owner) {
  if (!owner || !Number.isInteger(owner.pid) || owner.pid <= 0) return false;
  try {
    process.kill(owner.pid, 0);
  } catch (err) {
    if (err && err.code === 'ESRCH') return false;
    // EPERM means process exists under another user
  }
  const info = readProcInfo(owner.pid);
  if (!info) return false;
  if (info.state === 'Z' || info.state === 'X') return false;
  if (owner.startTicks && info.startTicks !== owner.startTicks) {
    // PID was recycled by the kernel -> original owner is dead
    return false;
  }
  return true;
}

/**
 * Dead-owner-safe exclusive lock using atomic `linkSync` + `/proc/<pid>/stat`
 * starttime liveness verification + atomic `renameSync` reclamation (`R2-H05`).
 */
export function acquireFileLock(lockPath, timeoutMs = 5000) {
  const dir = path.dirname(lockPath);
  fs.mkdirSync(dir, { recursive: true });
  const nonce = crypto.randomUUID();
  const myInfo = readProcInfo(process.pid);
  const myDesc = {
    pid: process.pid,
    startTicks: myInfo ? myInfo.startTicks : null,
    nonce,
    createdAtMs: Date.now(),
  };
  const tmpLock = `${lockPath}.tmp.${process.pid}.${nonce}`;
  const fd = fs.openSync(tmpLock, 'wx', 0o600);
  try {
    fs.writeFileSync(fd, JSON.stringify(myDesc) + '\n', 'utf8');
    fs.fsyncSync(fd);
  } finally {
    fs.closeSync(fd);
  }

  const deadline = Date.now() + timeoutMs;
  try {
    while (true) {
      try {
        fs.linkSync(tmpLock, lockPath);
        fsyncDirBestEffort(dir);
        return () => {
          // Only unlink if the lock file STILL belongs to our nonce
          try {
            const cur = JSON.parse(fs.readFileSync(lockPath, 'utf8'));
            if (cur && cur.nonce === nonce) {
              fs.unlinkSync(lockPath);
            }
          } catch {
            // already gone or unreadable
          }
        };
      } catch (err) {
        if (!err || err.code !== 'EEXIST') throw err;

        // Inspect existing lock owner
        let ownerRaw = null;
        let ownerStat = null;
        try {
          ownerStat = fs.statSync(lockPath);
          ownerRaw = fs.readFileSync(lockPath, 'utf8');
        } catch (readErr) {
          if (readErr && readErr.code === 'ENOENT') continue;
          throw readErr;
        }

        let owner = null;
        try {
          owner = JSON.parse(ownerRaw);
        } catch {
          owner = null;
        }

        const staleCorrupt = !owner && ownerStat && Date.now() - ownerStat.mtimeMs > 200;
        const ownerDead = owner ? !isLockOwnerAlive(owner) : staleCorrupt;

        if (ownerDead) {
          // Atomically reclaim the abandoned lock without disturbing any live writer
          const reclaimPath = `${lockPath}.reclaim.${process.pid}.${crypto.randomBytes(4).toString('hex')}`;
          try {
            fs.renameSync(lockPath, reclaimPath);
            try {
              // Verify we reclaimed the exact dead owner's lock
              const reclaimedRaw = fs.readFileSync(reclaimPath, 'utf8');
              let reclaimedObj = null;
              try {
                reclaimedObj = JSON.parse(reclaimedRaw);
              } catch {
                reclaimedObj = null;
              }
              if (reclaimedObj && isLockOwnerAlive(reclaimedObj)) {
                // Edge race: a brand-new live owner slipped in right before rename; restore it!
                try {
                  fs.linkSync(reclaimPath, lockPath);
                } catch {
                  // ignore if another owner exists
                }
              }
            } finally {
              try {
                fs.unlinkSync(reclaimPath);
              } catch {
                // ignore
              }
            }
          } catch (renErr) {
            if (!renErr || renErr.code !== 'ENOENT') {
              // another competitor reclaimed first; fall through to retry
            }
          }
          continue;
        }

        if (Date.now() > deadline) {
          throw new Error(`Lock timeout waiting for live owner on ${lockPath} (owner=${ownerRaw.trim()})`);
        }
        sleepMs(10);
      }
    }
  } finally {
    try {
      fs.unlinkSync(tmpLock);
    } catch {
      // ignore
    }
  }
}

/**
 * Synchronizes `count` independent OS processes at a filesystem barrier directory
 * (used by the `R2-C01` concurrent same-digest reproducer!).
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

export class DurableFsAssetPublisher {
  constructor(rootDir, bridgeMod, ceiling = 2147483647) {
    this.rootDir = path.resolve(rootDir);
    this.assetsDir = path.join(this.rootDir, 'v4_assets');
    this.metaDir = path.join(this.rootDir, 'meta');
    this.activeMetaPath = path.join(this.metaDir, 'active.json');
    this.historyPath = path.join(this.metaDir, 'history.json');
    this.lockPath = path.join(this.metaDir, 'meta.lock');
    this.bridge = bridgeMod;
    this.ceiling = ceiling;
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

      // Verify staged temp file readback SHA-256 BEFORE linking into immutable namespace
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
        // Another concurrent writer already linked the identical immutable blob!
      }
    } finally {
      // ALWAYS unlink ONLY our unique temp file — NEVER `destBlob`!
      try {
        fs.unlinkSync(tmpBlob);
      } catch {
        // ignore
      }
    }

    // Final readback SHA-256 verification on the immutable path BEFORE touching metadata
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

    // Optional concurrency barrier right before lock acquisition for deterministic race testing
    if (preLockBarrierDir && preLockBarrierCount > 1) {
      waitAtBarrier(preLockBarrierDir, preLockBarrierCount);
    }

    // Fault injection: process crash AFTER writing immutable blob, BEFORE metadata CAS commit
    if (fault === 'crash-before-commit') {
      return { ok: false, error: 'CommitInterruptedBeforeMetadata', orphan_blob: staged.destBlob };
    }

    // 2. Single atomic metadata CAS transaction under dead-owner-safe exclusive lock (`R2-H05`)
    const release = acquireFileLock(this.lockPath);
    let committed = null;
    try {
      const durableActive = this.readActive();
      const durableRev = durableActive ? durableActive.revision : 0;

      // In-transaction CAS step via compiled MoonBit @proofs.v3_next_revision
      const casRes = JSON.parse(
        this.bridge.v4_bridge_publish_cas_step(durableRev, expectedBaseRevision, this.ceiling, true, true)
      );
      if (!casRes.admitted) {
        // NEVER unlink `staged.destBlob` here! Content-addressed blobs are immutable (`R2-C01`)!
        return {
          ok: false,
          error: durableRev !== expectedBaseRevision ? 'RevisionConflict' : 'RevisionExhausted',
          expected: expectedBaseRevision,
          actual: durableRev,
        };
      }

      committed = {
        revision: casRes.next_revision,
        scene_revision: sceneRevision,
        artifact_digest: actualSha,
        validation_digest: validationSha256,
        namespace_key: `v4_assets/${actualSha}.glb`,
        restored_from_revision: null,
      };

      const hist = this.readHistory();
      hist[actualSha] = committed;
      fsyncWriteAtomic(this.historyPath, Buffer.from(JSON.stringify(hist, null, 2) + '\n', 'utf8'));
      fsyncWriteAtomic(this.activeMetaPath, Buffer.from(JSON.stringify(committed, null, 2) + '\n', 'utf8'));
    } finally {
      release();
    }

    // Fault injection: process crash AFTER durable metadata rename committed
    if (fault === 'crash-after-commit') {
      return { ok: false, error: 'CommitInterruptedAfterMetadata', committed_revision: committed.revision };
    }

    return { ok: true, active: committed };
  }

  restoreSnapshot({ targetDigest, expectedBaseRevision }) {
    const release = acquireFileLock(this.lockPath);
    try {
      const durableActive = this.readActive();
      const durableRev = durableActive ? durableActive.revision : 0;
      const hist = this.readHistory();
      const prior = hist[targetDigest];
      if (!prior) {
        return { ok: false, error: 'RollbackArtifactMissing', targetDigest };
      }
      const p = this.blobPath(targetDigest);
      if (!fs.existsSync(p)) {
        return { ok: false, error: 'RollbackBlobMissing', targetDigest };
      }
      const readbackSha = this.bridge.v4_bridge_sha256_bytes(new Uint8Array(fs.readFileSync(p)));
      if (readbackSha !== targetDigest) {
        return { ok: false, error: 'ReadbackVerificationFailed', expected: targetDigest, actual: readbackSha };
      }

      // In-transaction monotonic rollback CAS via compiled MoonBit @proofs.v3_next_revision
      const casRes = JSON.parse(
        this.bridge.v4_bridge_rollback_cas_step(
          durableRev,
          expectedBaseRevision,
          this.ceiling,
          prior.revision,
          true,
          true,
          true
        )
      );
      if (!casRes.admitted) {
        return {
          ok: false,
          error: durableRev !== expectedBaseRevision ? 'RevisionConflict' : 'NonMonotonicRollbackRejected',
          expected: expectedBaseRevision,
          actual: durableRev,
        };
      }

      const restored = {
        ...prior,
        revision: casRes.next_revision,
        restored_from_revision: prior.revision,
      };
      fsyncWriteAtomic(this.activeMetaPath, Buffer.from(JSON.stringify(restored, null, 2) + '\n', 'utf8'));
      return { ok: true, active: restored };
    } finally {
      release();
    }
  }
}

async function runSubprocessOp(args) {
  const targetDir = args.targetDir || DEFAULT_BRIDGE_TARGET;
  const bridgeJs = ensureCompiledBridge(targetDir);
  const bridge = await import(bridgeJs);
  const pub = new DurableFsAssetPublisher(args.storeDir, bridge);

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
  if (args.op === 'hold-lock-and-exit') {
    // R2-H05 reproducer A: acquire meta.lock, write a partial temp metadata file, exit(7) holding lock!
    acquireFileLock(pub.lockPath);
    fs.writeFileSync(`${pub.activeMetaPath}.tmp.${process.pid}.partial`, '{"revision":999,"truncated":');
    process.exit(7);
  }
  if (args.op === 'hold-lock-and-wait') {
    // R2-H05 reproducer B: acquire meta.lock, write partial temp meta, signal ready, wait for SIGKILL!
    acquireFileLock(pub.lockPath);
    fs.writeFileSync(`${pub.activeMetaPath}.tmp.${process.pid}.partial`, '{"revision":999,"truncated":');
    if (args.readyFile) {
      fs.writeFileSync(args.readyFile, `${process.pid}\n`);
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

async function runSelfTest(workDir, targetDir) {
  fs.rmSync(workDir, { recursive: true, force: true });
  fs.mkdirSync(workDir, { recursive: true });

  // Build compiled MoonBit bridge once before spawning separate OS processes
  const bridgeJs = ensureCompiledBridge(targetDir);
  const bridge = await import(bridgeJs);
  const asymSha = bridge.v4_bridge_sha256_bytes(new Uint8Array(fs.readFileSync(REAL_ASYM_GLB)));

  // === TEST A: R2-C01 CRITICAL REPRODUCER ===
  // Two concurrent independent OS processes publish the EXACT SAME asymmetric_rig.glb with
  // expected_base=0 synchronized via a file barrier right before lock acquisition!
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

  // === TEST B: R2-H05 HIGH REPRODUCER (exit(7) + SIGKILL while holding meta.lock!) ===
  const lockStoreDir = path.join(workDir, 'r2-h05-lock-recovery');
  const lockCommon = ['--store-dir', lockStoreDir, '--target-dir', targetDir];

  // Seed rev 1 first
  const seedLock = invokeChild([
    ...lockCommon,
    '--op',
    'publish',
    '--base-rev',
    '0',
    '--scene-rev',
    '1',
    '--payload-file',
    REAL_ASYM_GLB,
  ]);

  // B1: Child acquires meta.lock + writes partial temp meta and abruptly calls process.exit(7)!
  const exit7Child = await spawnChildAsync([...lockCommon, '--op', 'hold-lock-and-exit']);
  const t0Exit7 = Date.now();
  const recoverExit7 = invokeChild([
    ...lockCommon,
    '--op',
    'publish',
    '--base-rev',
    '1',
    '--scene-rev',
    '2',
    '--payload',
    'glb-recovered-after-exit7',
  ]);
  const exit7RecoverMs = Date.now() - t0Exit7;
  const readAfterExit7 = invokeChild([...lockCommon, '--op', 'read']);

  const lockRecoverExit7Ok =
    seedLock.exitCode === 0 &&
    exit7Child.exitCode === 7 &&
    recoverExit7.exitCode === 0 &&
    recoverExit7.json.active?.revision === 2 &&
    exit7RecoverMs < 1000 &&
    readAfterExit7.json.ok === true &&
    readAfterExit7.json.active?.revision === 2 &&
    readAfterExit7.json.sha256 === recoverExit7.json.active.artifact_digest;

  // B2: Child acquires meta.lock + writes partial temp meta and gets killed with real SIGKILL!
  const readyFile = path.join(workDir, 'sigkill-ready');
  const killChild = spawn(
    process.execPath,
    [__filename, ...lockCommon, '--op', 'hold-lock-and-wait', '--ready-file', readyFile],
    { stdio: 'ignore' }
  );
  const waitStart = Date.now();
  while (!fs.existsSync(readyFile) && Date.now() - waitStart < 3000) {
    sleepMs(5);
  }
  const killDone = new Promise((resolve) => killChild.on('close', (code, signal) => resolve({ code, signal })));
  killChild.kill('SIGKILL');
  const killOutcome = await killDone;

  const t0Sigkill = Date.now();
  const recoverSigkill = invokeChild([
    ...lockCommon,
    '--op',
    'publish',
    '--base-rev',
    '2',
    '--scene-rev',
    '3',
    '--payload',
    'glb-recovered-after-sigkill',
  ]);
  const sigkillRecoverMs = Date.now() - t0Sigkill;
  const readAfterSigkill = invokeChild([...lockCommon, '--op', 'read']);

  const lockRecoverSigkillOk =
    killOutcome.signal === 'SIGKILL' &&
    recoverSigkill.exitCode === 0 &&
    recoverSigkill.json.active?.revision === 3 &&
    sigkillRecoverMs < 1000 &&
    readAfterSigkill.json.ok === true &&
    readAfterSigkill.json.active?.revision === 3 &&
    readAfterSigkill.json.sha256 === recoverSigkill.json.active.artifact_digest;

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
    sameDigestConcurrentRaceOk &&
    lockRecoverExit7Ok &&
    lockRecoverSigkillOk &&
    freshReloadOk &&
    competingWritersOk &&
    crashBeforeOk &&
    crashAfterOk &&
    rollbackOk;

  const report = {
    verdict: allOk ? 'passed' : 'failed',
    r2_c01_same_digest_concurrent_race_ok: sameDigestConcurrentRaceOk,
    r2_c01_details: {
      winners: raceWinners,
      conflicts: raceConflicts,
      blob_exists: raceVerify.json.blob_exists,
      payload_readable: raceVerify.json.payload_readable,
      sha256: raceVerify.json.sha256,
      expected_sha256: asymSha,
    },
    r2_h05_abandoned_lock_exit7_ok: lockRecoverExit7Ok,
    r2_h05_exit7_recover_ms: exit7RecoverMs,
    r2_h05_abandoned_lock_sigkill_ok: lockRecoverSigkillOk,
    r2_h05_sigkill_recover_ms: sigkillRecoverMs,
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
  }

  if (parsed.selfTest) {
    const wd = parsed.workDir || '/home/charl/.cache/ai-scratch/v4-build-worker-09/fs-store-test';
    const td = parsed.targetDir || DEFAULT_BRIDGE_TARGET;
    await runSelfTest(wd, td);
  } else if (parsed.op) {
    await runSubprocessOp(parsed);
  } else {
    console.error('Usage: node durable_fs_store.mjs --self-test [--work-dir DIR] [--target-dir DIR]');
    process.exit(64);
  }
}
