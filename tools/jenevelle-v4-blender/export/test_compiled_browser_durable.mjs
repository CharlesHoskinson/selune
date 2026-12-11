#!/usr/bin/env node
/**
 * Live Brave 158 OPFS + IndexedDB durability & transactional CAS test (`R2-H01`).
 *
 * Drives ALL publication, rollback, reload, restart, and concurrent same-digest
 * CAS conflict checks strictly through the COMPILED MoonBit
 * `hoskinson/jenevelle/v4_publish/bridge` (`browser_publish_async`,
 * `browser_rollback_async`, `browser_read_active_async`, `browser_read_blob_async`)
 * over real browser OPFS (`navigator.storage.getDirectory()`) and real
 * `@idb.BrowserIndexedDb` single-transaction `ThenStep` CAS — ZERO raw-JS `casPublish`!
 */

import crypto from 'node:crypto';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { ensureCompiledBridge } from './durable_fs_store.mjs';
import {
  BRAVE_EXECUTABLE,
  REAL_GLB_PATH,
  loadPlaywright,
} from '../../jenevelle-v4-browser-qa/common.mjs';

const __filename = fileURLToPath(import.meta.url);
const DEFAULT_TARGET_DIR = '/home/charl/.cache/ai-scratch/v4-check-asset-publication-and-round-trip';

async function main() {
  const argv = process.argv.slice(2);
  let targetDir = DEFAULT_TARGET_DIR;
  let outFile = null;
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === '--target-dir') targetDir = argv[++i];
    else if (argv[i] === '--out') outFile = argv[++i];
  }

  const bridgeJsPath = ensureCompiledBridge(targetDir);
  const bridgeJsBytes = fs.readFileSync(bridgeJsPath);
  const glbBytes = fs.readFileSync(REAL_GLB_PATH);
  const glbSha = crypto.createHash('sha256').update(glbBytes).digest('hex');

  const srv = http.createServer((req, res) => {
    if (req.url === '/bridge.js') {
      res.writeHead(200, { 'content-type': 'application/javascript; charset=utf-8' });
      res.end(bridgeJsBytes);
    } else if (req.url === '/asymmetric_rig.glb') {
      res.writeHead(200, { 'content-type': 'model/gltf-binary' });
      res.end(glbBytes);
    } else {
      res.writeHead(200, { 'content-type': 'text/html; charset=utf-8' });
      res.end('<!doctype html><html><body><h1>Jenevelle v4 Compiled MoonBit OPFS+IDB</h1></body></html>');
    }
  });
  await new Promise((r) => srv.listen(0, '127.0.0.1', r));
  const port = srv.address().port;
  const url = `http://127.0.0.1:${port}/`;

  const profileDir = path.join(targetDir, `brave-compiled-opfs-idb-${process.pid}-${Date.now()}`);
  fs.mkdirSync(profileDir, { recursive: true });

  const pw = await loadPlaywright();
  const launchOpts = {
    executablePath: BRAVE_EXECUTABLE,
    headless: true,
    args: ['--no-sandbox', '--disable-dev-shm-usage'],
  };

  let browserVersion = 'brave';
  try {
    const ctx1 = await pw.chromium.launchPersistentContext(profileDir, launchOpts);
    browserVersion = ctx1.browser()?.version() || 'brave';
    const page1 = ctx1.pages()[0] || (await ctx1.newPage());
    const errors = [];
    page1.on('pageerror', (e) => errors.push(`pageerror: ${e.message}`));
    page1.on('console', (m) => {
      if (m.type() === 'error') errors.push(`console: ${m.text()}`);
    });

    await page1.goto(url, { waitUntil: 'load' });

    // Open a second tab on the EXACT SAME origin for real multi-tab CAS conflict testing!
    const pageTab2 = await ctx1.newPage();
    pageTab2.on('pageerror', (e) => errors.push(`tab2-pageerror: ${e.message}`));
    await pageTab2.goto(url, { waitUntil: 'load' });

    const phase1 = await page1.evaluate(async () => {
      const mod = await import('/bridge.js');
      const resp = await fetch('/asymmetric_rig.glb', { cache: 'no-store' });
      const rev1Bytes = new Uint8Array(await resp.arrayBuffer());
      const rev1Sha = mod.v4_bridge_sha256_bytes(rev1Bytes);
      const val1 = mod.v4_bridge_sha256_bytes(new TextEncoder().encode('val1:' + rev1Sha));

      // 1. Concurrent same-digest race (R2-C01 + R2-H01) through compiled MoonBit browser_publish_async
      const p1Params = JSON.stringify({
        scene_revision: 1,
        expected_base_revision: 0,
        validation_sha256: val1,
        clip_id: 'walk_cycle_01',
      });
      const [raceA, raceB] = await Promise.all([
        mod.browser_publish_async(p1Params, rev1Bytes).then(JSON.parse),
        mod.browser_publish_async(p1Params, rev1Bytes).then(JSON.parse),
      ]);
      const blobAfterRace = await mod.browser_read_blob_async('{}');
      const shaAfterRace = blobAfterRace ? mod.v4_bridge_sha256_bytes(blobAfterRace) : null;

      // 2. Unvalidated refusal (missing validation_sha256)
      const unvalRes = JSON.parse(
        await mod.browser_publish_async(
          JSON.stringify({ scene_revision: 2, expected_base_revision: 1, validation_sha256: '' }),
          rev1Bytes
        )
      );

      // 3. Publish rev 2 (1 -> 2)
      const rev2Bytes = new Uint8Array(rev1Bytes.length + 16);
      rev2Bytes.set(rev1Bytes, 0);
      for (let i = 0; i < 16; i++) rev2Bytes[rev1Bytes.length + i] = 0x52 + i;
      const rev2Sha = mod.v4_bridge_sha256_bytes(rev2Bytes);
      const val2 = mod.v4_bridge_sha256_bytes(new TextEncoder().encode('val2:' + rev2Sha));
      const rev2Res = JSON.parse(
        await mod.browser_publish_async(
          JSON.stringify({ scene_revision: 2, expected_base_revision: 1, validation_sha256: val2 }),
          rev2Bytes
        )
      );

      return { rev1Sha, rev2Sha, val2, raceA, raceB, shaAfterRace, unvalRes, rev2Res };
    });

    // 4. Independent SECOND TAB attempts stale CAS (expected_base_revision=1 when active is 2) -> CAS_CONFLICT!
    const tab2StaleRes = await pageTab2.evaluate(async (val2) => {
      const mod = await import('/bridge.js');
      const staleBytes = new TextEncoder().encode('glTF-tab2-stale-payload');
      const staleRes = JSON.parse(
        await mod.browser_publish_async(
          JSON.stringify({ scene_revision: 3, expected_base_revision: 1, validation_sha256: val2 }),
          staleBytes
        )
      );
      const durableActive = JSON.parse(await mod.browser_read_active_async('{}'));
      return { staleRes, durableActive };
    }, phase1.val2);

    // 4b. R3-H02 stress check: 6 consecutive TRUE TWO-TAB simultaneous same-digest races on fresh namespaces!
    // Every single iteration MUST yield strictly 1 winner + 1 CAS_CONFLICT + 0 OPFS_WRITE_FAILED + intact blob!
    const twoTabSameDigestRuns = [];
    for (let iter = 0; iter < 6; iter++) {
      const iterDb = `jenevelle-v4-r3h02-race-db-${iter}`;
      const iterOpfs = `v4_r3h02_race_opfs_${iter}`;
      const runTab = (page) =>
        page.evaluate(
          async ({ dbName, opfsDir }) => {
            const mod = await import('/bridge.js');
            const resp = await fetch('/asymmetric_rig.glb', { cache: 'no-store' });
            const bytes = new Uint8Array(await resp.arrayBuffer());
            const sha = mod.v4_bridge_sha256_bytes(bytes);
            const val = mod.v4_bridge_sha256_bytes(new TextEncoder().encode('r3h02:' + sha));
            return JSON.parse(
              await mod.browser_publish_async(
                JSON.stringify({
                  scene_revision: 1,
                  expected_base_revision: 0,
                  validation_sha256: val,
                  clip_id: 'walk_cycle_01',
                  db_name: dbName,
                  opfs_dir: opfsDir,
                }),
                bytes
              )
            );
          },
          { dbName: iterDb, opfsDir: iterOpfs }
        );
      const [t1Res, t2Res] = await Promise.all([runTab(page1), runTab(pageTab2)]);
      const verifyBlobSha = await page1.evaluate(
        async ({ dbName, opfsDir }) => {
          const mod = await import('/bridge.js');
          const cfg = JSON.stringify({ db_name: dbName, opfs_dir: opfsDir });
          const blob = await mod.browser_read_blob_async(cfg);
          const active = JSON.parse(await mod.browser_read_active_async(cfg));
          return {
            sha: blob ? mod.v4_bridge_sha256_bytes(blob) : null,
            active_revision: active.active?.revision ?? null,
          };
        },
        { dbName: iterDb, opfsDir: iterOpfs }
      );
      const winners = [t1Res.ok, t2Res.ok].filter(Boolean).length;
      const conflicts = [t1Res.code, t2Res.code].filter((c) => c === 'CAS_CONFLICT').length;
      const opfsErrors = [t1Res.code, t2Res.code].filter((c) => c === 'OPFS_WRITE_FAILED').length;
      twoTabSameDigestRuns.push({
        iter,
        winners,
        conflicts,
        opfs_write_failed: opfsErrors,
        blob_intact: verifyBlobSha.sha === glbSha && verifyBlobSha.active_revision === 1,
        codes: [t1Res.ok ? 'OK' : t1Res.code, t2Res.ok ? 'OK' : t2Res.code],
      });
    }
    const twoTabStressPassed = twoTabSameDigestRuns.every(
      (r) => r.winners === 1 && r.conflicts === 1 && r.opfs_write_failed === 0 && r.blob_intact
    );

    await pageTab2.close();

    // 5. Real page.reload() -> fresh realm reads rev 2 + verified OPFS bytes strictly from durable storage
    await page1.reload({ waitUntil: 'load' });
    const afterReload = await page1.evaluate(async () => {
      const mod = await import('/bridge.js');
      const active = JSON.parse(await mod.browser_read_active_async('{}'));
      const blob = await mod.browser_read_blob_async('{}');
      const sha = blob ? mod.v4_bridge_sha256_bytes(blob) : null;
      return { active, sha, len: blob ? blob.length : 0 };
    });

    // 6. Monotonic rollback rev 2 -> rev 3 restoring rev 1 payload via compiled MoonBit browser_rollback_async
    const rollbackRes = await page1.evaluate(async (targetDigest) => {
      const mod = await import('/bridge.js');
      return JSON.parse(
        await mod.browser_rollback_async(
          JSON.stringify({ target_digest: targetDigest, expected_base_revision: 2 })
        )
      );
    }, phase1.rev1Sha);

    await ctx1.close();

    // 7. Full persistent-context Brave restart -> brand-new browser process reads rev 3 + rev 1 GLB bytes!
    const ctx2 = await pw.chromium.launchPersistentContext(profileDir, launchOpts);
    const page2 = ctx2.pages()[0] || (await ctx2.newPage());
    await page2.goto(url, { waitUntil: 'load' });
    const afterRestart = await page2.evaluate(async () => {
      const mod = await import('/bridge.js');
      const active = JSON.parse(await mod.browser_read_active_async('{}'));
      const blob = await mod.browser_read_blob_async('{}');
      const sha = blob ? mod.v4_bridge_sha256_bytes(blob) : null;
      return { active, sha, len: blob ? blob.length : 0 };
    });
    await ctx2.close();

    const raceWinners = [phase1.raceA.ok, phase1.raceB.ok].filter(Boolean).length;
    const raceConflicts = [phase1.raceA.code, phase1.raceB.code].filter((c) => c === 'CAS_CONFLICT').length;

    const passed =
      errors.length === 0 &&
      raceWinners === 1 &&
      raceConflicts === 1 &&
      phase1.shaAfterRace === glbSha &&
      phase1.unvalRes.ok === false &&
      phase1.rev2Res.ok === true &&
      phase1.rev2Res.revision === 2 &&
      tab2StaleRes.staleRes.ok === false &&
      tab2StaleRes.staleRes.code === 'CAS_CONFLICT' &&
      tab2StaleRes.staleRes.expected_base === 1 &&
      tab2StaleRes.staleRes.observed_base === 2 &&
      tab2StaleRes.durableActive.active?.revision === 2 &&
      twoTabStressPassed === true &&
      afterReload.active.active?.revision === 2 &&
      afterReload.sha === phase1.rev2Sha &&
      rollbackRes.ok === true &&
      rollbackRes.revision === 3 &&
      rollbackRes.restored_from_revision === 1 &&
      afterRestart.active.active?.revision === 3 &&
      afterRestart.sha === glbSha &&
      afterRestart.len === glbBytes.length;

    const report = {
      schema: 'jenevelle-v4-compiled-browser-durable/1',
      verdict: passed ? 'passed' : 'failed',
      browser_version: browserVersion,
      compiled_moonbit_bridge: true,
      raw_js_cas_bypass: false,
      errors,
      concurrent_same_digest_race: {
        winners: raceWinners,
        conflicts: raceConflicts,
        blob_intact: phase1.shaAfterRace === glbSha,
      },
      r3_h02_two_tab_same_digest_stress: {
        iterations: twoTabSameDigestRuns.length,
        passed_iterations: twoTabSameDigestRuns.filter(
          (r) => r.winners === 1 && r.conflicts === 1 && r.opfs_write_failed === 0 && r.blob_intact
        ).length,
        total_opfs_write_failed: twoTabSameDigestRuns.reduce((acc, r) => acc + r.opfs_write_failed, 0),
        all_passed: twoTabStressPassed,
        runs: twoTabSameDigestRuns,
      },
      unvalidated_refused: !phase1.unvalRes.ok,
      multi_tab_stale_cas_conflict: {
        rejected: !tab2StaleRes.staleRes.ok,
        code: tab2StaleRes.staleRes.code,
        expected_base: tab2StaleRes.staleRes.expected_base,
        observed_base: tab2StaleRes.staleRes.observed_base,
      },
      after_reload: {
        revision: afterReload.active.active?.revision,
        sha256_match: afterReload.sha === phase1.rev2Sha,
      },
      monotonic_rollback: {
        revision: rollbackRes.revision,
        restored_from_revision: rollbackRes.restored_from_revision,
      },
      after_full_browser_restart: {
        revision: afterRestart.active.active?.revision,
        sha256: afterRestart.sha,
        expected_sha256: glbSha,
        sha256_match: afterRestart.sha === glbSha,
        bytes_len: afterRestart.len,
      },
    };

    if (outFile) {
      fs.mkdirSync(path.dirname(path.resolve(outFile)), { recursive: true });
      fs.writeFileSync(outFile, JSON.stringify(report, null, 2) + '\n', 'utf8');
    }
    console.log(JSON.stringify(report, null, 2));
    process.exit(passed ? 0 : 1);
  } finally {
    srv.close();
    fs.rmSync(profileDir, { recursive: true, force: true });
  }
}

await main();
