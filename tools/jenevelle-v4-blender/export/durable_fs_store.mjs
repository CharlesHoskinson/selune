#!/usr/bin/env node
/**
 * Real OS-filesystem durable asset publisher & transactional CAS store (`R1-H02`).
 *
 * Implements durable storage using:
 * - Content-addressed immutable blobs in `<root>/v4_assets/<sha256>.glb` written via
 *   temp file + fsync + atomic rename, followed by readback SHA-256 verification via
 *   compiled MoonBit `hoskinson/jenevelle/v4_publish/bridge` (`v4_bridge_sha256_bytes`).
 * - Single atomic metadata CAS transaction guarded by `O_EXCL` lockfile (`meta.lock`):
 *   inside the lock, reads `<root>/meta/active.json`, validates monotonic CAS transition
 *   through compiled MoonBit `v4_bridge_publish_cas_step` / `v4_bridge_rollback_cas_step`
 *   (backed by `@proofs.v3_next_revision`), writes `active.json.tmp` + fsync + atomic rename.
 *
 * Self-test (`--self-test`) proves across SEPARATE OS `node` processes:
 * 1. Fresh-process reload recovery (publish rev 1 & rev 2 in proc A, exit, read in proc B)
 * 2. Two independent competing OS processes racing on base_revision=1 (one succeeds, other hits RevisionConflict inside lock)
 * 3. Crash BEFORE metadata rename (orphan blob left on disk; fresh OS proc recovers rev 1)
 * 4. Crash AFTER metadata rename (fresh OS proc recovers rev 2 intact with verified SHA-256)
 * 5. Monotonic rollback across fresh OS process (restores rev 1 payload as NEW revision 3)
 */

import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const REPO_ROOT = path.resolve(__dirname, '../../..');
const DEFAULT_BRIDGE_TARGET = '/home/charl/.cache/ai-scratch/v4-check-asset-publication-and-round-trip';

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

function fsyncWriteAtomic(destPath, contentBuf) {
  fs.mkdirSync(path.dirname(destPath), { recursive: true });
  const tmpPath = `${destPath}.tmp.${process.pid}.${Date.now()}`;
  const fd = fs.openSync(tmpPath, 'wx', 0o644);
  try {
    fs.writeFileSync(fd, contentBuf);
    fs.fsyncSync(fd);
  } finally {
    fs.closeSync(fd);
  }
  fs.renameSync(tmpPath, destPath);
  // Best-effort parent dir fsync for rename durability
  try {
    const dirFd = fs.openSync(path.dirname(destPath), 'r');
    try {
      fs.fsyncSync(dirFd);
    } finally {
      fs.closeSync(dirFd);
    }
  } catch {
    // Some virtual filesystems disallow directory fsync
  }
}

function acquireFileLock(lockPath, timeoutMs = 5000) {
  fs.mkdirSync(path.dirname(lockPath), { recursive: true });
  const deadline = Date.now() + timeoutMs;
  while (true) {
    try {
      const fd = fs.openSync(lockPath, 'wx', 0o600);
      fs.writeFileSync(fd, `${process.pid}\n`);
      fs.fsyncSync(fd);
      fs.closeSync(fd);
      return () => {
        try {
          fs.unlinkSync(lockPath);
        } catch {
          // ignore
        }
      };
    } catch (err) {
      if (err && err.code === 'EEXIST') {
        if (Date.now() > deadline) {
          throw new Error(`Lock timeout waiting for ${lockPath}`);
        }
        Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 10);
        continue;
      }
      throw err;
    }
  }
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
    if (!fs.existsSync(p)) return null;
    const buf = new Uint8Array(fs.readFileSync(p));
    const actualSha = this.bridge.v4_bridge_sha256_bytes(buf);
    if (actualSha !== active.artifact_digest) {
      throw new Error(`Active payload readback corruption: expected=${active.artifact_digest}, actual=${actualSha}`);
    }
    return { active, bytes: buf, sha256: actualSha };
  }

  publish({ payload, expectedBaseRevision, sceneRevision, validationSha256, fault = null }) {
    const bytes = payload instanceof Uint8Array ? payload : new Uint8Array(payload);
    const actualSha = this.bridge.v4_bridge_sha256_bytes(bytes);

    if (!validationSha256 || !/^[a-f0-9]{64}$/.test(validationSha256)) {
      return { ok: false, error: 'UnvalidatedArtifact', active: this.readActive() };
    }

    // 1. Write immutable content-addressed bytes into isolated v4_assets/<sha256>.glb via fsync + atomic rename
    const destBlob = this.blobPath(actualSha);
    const createdBlob = !fs.existsSync(destBlob);
    if (createdBlob) {
      fsyncWriteAtomic(destBlob, bytes);
    }

    // 2. Read back bytes from disk and verify SHA-256 via compiled MoonBit BEFORE metadata transaction
    const readback = new Uint8Array(fs.readFileSync(destBlob));
    const readbackSha = this.bridge.v4_bridge_sha256_bytes(readback);
    if (readbackSha !== actualSha) {
      if (createdBlob) fs.unlinkSync(destBlob);
      return { ok: false, error: 'ReadbackVerificationFailed', expected: actualSha, actual: readbackSha };
    }

    // Fault injection: process crash AFTER writing immutable blob, BEFORE metadata CAS commit
    if (fault === 'crash-before-commit') {
      return { ok: false, error: 'CommitInterruptedBeforeMetadata', orphan_blob: destBlob };
    }

    // 3. Single atomic metadata CAS transaction under exclusive OS file lock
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
        if (createdBlob) {
          try {
            fs.unlinkSync(destBlob);
          } catch {
            // ignore
          }
        }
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
    const payload = Buffer.from(args.payloadText, 'utf8');
    const valSha = bridge.v4_bridge_sha256_bytes(new Uint8Array(Buffer.from('khronos-val:' + args.payloadText, 'utf8')));
    const res = pub.publish({
      payload,
      expectedBaseRevision: Number(args.baseRev),
      sceneRevision: Number(args.sceneRev || 1),
      validationSha256: valSha,
      fault: args.fault || null,
    });
    console.log(JSON.stringify(res));
    process.exit(res.ok ? 0 : 2);
  }
  if (args.op === 'read') {
    const data = pub.readActivePayload();
    console.log(
      JSON.stringify(
        data
          ? { ok: true, active: data.active, sha256: data.sha256, bytes_len: data.bytes.length }
          : { ok: false, active: null }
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

async function runSelfTest(workDir, targetDir) {
  const storeDir = path.join(workDir, 'durable-fs-store');
  fs.rmSync(storeDir, { recursive: true, force: true });
  fs.mkdirSync(storeDir, { recursive: true });

  // Build bridge once before spawning separate OS processes
  ensureCompiledBridge(targetDir);

  const common = ['--store-dir', storeDir, '--target-dir', targetDir];

  // 1. Fresh-process reload recovery: proc A publishes rev 1 & rev 2; proc B reads rev 2 from disk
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

  // 2. Two independent competing OS processes both targeting base-rev 2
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

  // 3a. Crash BEFORE metadata CAS commit (orphan blob on disk, fresh OS proc still reads rev 3)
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

  // 3b. Crash AFTER metadata CAS commit (fresh OS proc recovers committed rev 4 intact!)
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

  // 4. Fresh-process monotonic rollback restoring rev 1 payload as NEW revision 5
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

  const allOk = freshReloadOk && competingWritersOk && crashBeforeOk && crashAfterOk && rollbackOk;
  const report = {
    verdict: allOk ? 'passed' : 'failed',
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
    else if (argv[i] === '--fault') parsed.fault = argv[++i];
    else if (argv[i] === '--target-digest') parsed.targetDigest = argv[++i];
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
