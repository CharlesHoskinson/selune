#!/usr/bin/env node
// Real Brave 158 browser OPFS + IndexedDB durability & transactional CAS test (`R2-H01`, `SWB4-241`..`SWB4-246`).
// Executes EXCLUSIVELY through compiled MoonBit `/assets/v4_publish_bridge.mjs`
// (`browser_publish_async`, `browser_rollback_async`, `browser_read_active_async`,
// `browser_read_blob_async`) — ZERO raw-JS `casPublish` or raw-JS OPFS bypasses!
//
// Proves on live Brave 158:
// 1. Unvalidated candidate is refused before any metadata activation.
// 2. Concurrent multi-tab same-digest race (`expected_base_revision: 0` on two real pages)
//    produces exactly 1 winner (rev 1) + 1 `CAS_CONFLICT`, leaving OPFS blob intact.
// 3. Rev 2 publish succeeds (`expected_base_revision: 1` -> rev 2).
// 4. Stale competing writer (`expected_base_revision: 1` from Tab 2) fails with `CAS_CONFLICT`.
// 5. Real `page.reload()` preserves active rev 2 and exact OPFS blob SHA-256.
// 6. Monotonic rollback via compiled `browser_rollback_async` advances to rev 3 restoring rev 1 (`asymmetric_rig.glb`).
// 7. Full persistent-context browser close & reopen preserves active rev 3 + byte-exact `asymmetric_rig.glb` readback!

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  BRAVE_EXECUTABLE,
  REAL_GLB_PATH,
  loadPlaywright,
  sha256File,
} from "./common.mjs";
import { startServer } from "./server.mjs";

async function main() {
  const args = process.argv.slice(2);
  let outPath = null;
  for (let i = 0; i < args.length; i += 1) {
    if (args[i] === "--out") outPath = path.resolve(args[++i] || "");
  }

  const pw = await loadPlaywright();
  const srv = await startServer(0);
  const fixedPort = srv.port;
  const testUrl = `${srv.baseUrl}/opfs-idb-test`;
  const glbBytes = fs.readFileSync(REAL_GLB_PATH);
  const glbSha256 = sha256File(REAL_GLB_PATH);

  const profileDir = `/home/charl/.cache/ai-scratch/v4-build-worker-10/opfs-idb-profile-${process.pid}-${Date.now()}`;
  fs.mkdirSync(profileDir, { recursive: true });

  const launchOpts = {
    executablePath: BRAVE_EXECUTABLE,
    headless: true,
    args: ["--no-sandbox", "--disable-dev-shm-usage"],
    viewport: { width: 1280, height: 720 },
  };

  let browserVersion = "unknown";
  const consoleErrors = [];
  const pageErrors = [];
  const dbName = "jenevelle-v4-moonbit-publish-meta";
  const opfsDir = "v4_moonbit_assets";

  const attachLogs = (p) => {
    p.on("pageerror", (e) => pageErrors.push(String(e.message || e)));
    p.on("console", (m) => {
      if (m.type() === "error") consoleErrors.push(m.text());
    });
  };

  try {
    // Phase 1: Two real tabs on the same origin calling compiled MoonBit `v4_publish/bridge`
    const ctx1 = await pw.chromium.launchPersistentContext(profileDir, launchOpts);
    browserVersion = ctx1.browser()?.version() || "brave";
    const tab1 = ctx1.pages()[0] || (await ctx1.newPage());
    const tab2 = await ctx1.newPage();
    attachLogs(tab1);
    attachLogs(tab2);

    await Promise.all([
      tab1.goto(testUrl, { waitUntil: "load" }),
      tab2.goto(testUrl, { waitUntil: "load" }),
    ]);

    // 1. Unvalidated candidate refusal via compiled MoonBit browser_publish_async
    const unvalidatedRes = await tab1.evaluate(async ({ dbName, opfsDir }) => {
      const pub = await import("/assets/v4_publish_bridge.mjs");
      const resp = await fetch("/assets/asymmetric_rig.glb", { cache: "no-store" });
      const bytes = new Uint8Array(await resp.arrayBuffer());
      const raw = await pub.browser_publish_async(
        JSON.stringify({
          scene_revision: 1,
          expected_base_revision: 0,
          validation_sha256: "",
          validation_verdict: "failed",
          validation_error_count: 1,
          clip_id: "walk_cycle_01",
          db_name: dbName,
          opfs_dir: opfsDir,
          epoch: 1,
        }),
        bytes,
      );
      return JSON.parse(raw);
    }, { dbName, opfsDir });

    // 2. Concurrent multi-tab same-digest race: Tab 1 and Tab 2 race on expected_base_revision=0
    const runTabPublishRev1 = (page) =>
      page.evaluate(async ({ dbName, opfsDir }) => {
        const pub = await import("/assets/v4_publish_bridge.mjs");
        const resp = await fetch("/assets/asymmetric_rig.glb", { cache: "no-store" });
        const bytes = new Uint8Array(await resp.arrayBuffer());
        const digestBuf = await crypto.subtle.digest("SHA-256", bytes);
        const sha = Array.from(new Uint8Array(digestBuf))
          .map((b) => b.toString(16).padStart(2, "0"))
          .join("");
        const valBuf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode("khronos-valid-rev1:" + sha));
        const valSha = Array.from(new Uint8Array(valBuf))
          .map((b) => b.toString(16).padStart(2, "0"))
          .join("");
        const raw = await pub.browser_publish_async(
          JSON.stringify({
            scene_revision: 1,
            expected_base_revision: 0,
            validation_sha256: valSha,
            validation_verdict: "passed",
            validation_error_count: 0,
            clip_id: "walk_cycle_01",
            db_name: dbName,
            opfs_dir: opfsDir,
            epoch: 1,
          }),
          bytes,
        );
        return { parsed: JSON.parse(raw), sha, byteLength: bytes.length };
      }, { dbName, opfsDir });

    const [raceA, raceB] = await Promise.all([runTabPublishRev1(tab1), runTabPublishRev1(tab2)]);
    const raceWinners = [raceA.parsed, raceB.parsed].filter((r) => r.ok === true);
    const raceConflicts = [raceA.parsed, raceB.parsed].filter(
      (r) => r.ok === false && (r.code === "CAS_CONFLICT" || String(r.error || "").includes("RevisionConflict")),
    );

    // Confirm OPFS blob survived concurrent race intact via compiled MoonBit browser_read_blob_async
    const afterRaceRead = await tab1.evaluate(async ({ dbName, opfsDir }) => {
      const pub = await import("/assets/v4_publish_bridge.mjs");
      const active = JSON.parse(await pub.browser_read_active_async(JSON.stringify({ db_name: dbName, opfs_dir: opfsDir })));
      const blob = await pub.browser_read_blob_async(JSON.stringify({ db_name: dbName, opfs_dir: opfsDir }));
      let blobSha = "";
      if (blob && blob.byteLength > 0) {
        const d = await crypto.subtle.digest("SHA-256", blob);
        blobSha = Array.from(new Uint8Array(d)).map((b) => b.toString(16).padStart(2, "0")).join("");
      }
      return { active, blobLen: blob ? blob.byteLength : 0, blobSha };
    }, { dbName, opfsDir });

    // 3. Publish Rev 2 from Tab 1 (`expected_base_revision: 1` -> rev 2) with distinct valid payload
    const rev2Pub = await tab1.evaluate(async ({ dbName, opfsDir }) => {
      const pub = await import("/assets/v4_publish_bridge.mjs");
      const resp = await fetch("/assets/dual_clip_rig.glb", { cache: "no-store" });
      const bytes = new Uint8Array(await resp.arrayBuffer());
      const digestBuf = await crypto.subtle.digest("SHA-256", bytes);
      const sha = Array.from(new Uint8Array(digestBuf))
        .map((b) => b.toString(16).padStart(2, "0"))
        .join("");
      const valBuf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode("khronos-valid-rev2:" + sha));
      const valSha = Array.from(new Uint8Array(valBuf))
        .map((b) => b.toString(16).padStart(2, "0"))
        .join("");
      const raw = await pub.browser_publish_async(
        JSON.stringify({
          scene_revision: 2,
          expected_base_revision: 1,
          validation_sha256: valSha,
          validation_verdict: "passed",
          validation_error_count: 0,
          clip_id: "walk_cycle_01",
          db_name: dbName,
          opfs_dir: opfsDir,
          epoch: 1,
        }),
        bytes,
      );
      return { parsed: JSON.parse(raw), sha, byteLength: bytes.length };
    }, { dbName, opfsDir });

    // 4. Stale competing writer from Tab 2 (`expected_base_revision: 1` after rev 2 landed) -> CAS_CONFLICT!
    const staleWriterRes = await tab2.evaluate(async ({ dbName, opfsDir }) => {
      const pub = await import("/assets/v4_publish_bridge.mjs");
      const bytes = new Uint8Array([0x67, 0x6c, 0x54, 0x46, 2, 0, 0, 0, 12, 0, 0, 0]);
      const valBuf = await crypto.subtle.digest("SHA-256", bytes);
      const valSha = Array.from(new Uint8Array(valBuf)).map((b) => b.toString(16).padStart(2, "0")).join("");
      const raw = await pub.browser_publish_async(
        JSON.stringify({
          scene_revision: 2,
          expected_base_revision: 1,
          validation_sha256: valSha,
          validation_verdict: "passed",
          validation_error_count: 0,
          clip_id: "walk_cycle_01",
          db_name: dbName,
          opfs_dir: opfsDir,
          epoch: 1,
        }),
        bytes,
      );
      return JSON.parse(raw);
    }, { dbName, opfsDir });

    // 5. Real `page.reload()` -> read active rev 2 + OPFS blob via compiled MoonBit bridge!
    await tab1.reload({ waitUntil: "load" });
    const afterReload = await tab1.evaluate(async ({ dbName, opfsDir }) => {
      const pub = await import("/assets/v4_publish_bridge.mjs");
      const active = JSON.parse(await pub.browser_read_active_async(JSON.stringify({ db_name: dbName, opfs_dir: opfsDir })));
      const blob = await pub.browser_read_blob_async(JSON.stringify({ db_name: dbName, opfs_dir: opfsDir }));
      let blobSha = "";
      if (blob && blob.byteLength > 0) {
        const d = await crypto.subtle.digest("SHA-256", blob);
        blobSha = Array.from(new Uint8Array(d)).map((b) => b.toString(16).padStart(2, "0")).join("");
      }
      return { active, blobLen: blob ? blob.byteLength : 0, blobSha };
    }, { dbName, opfsDir });

    // 6. Monotonic rollback to rev 1 (`asymmetric_rig.glb`) via compiled MoonBit `browser_rollback_async` -> rev 3!
    const rollbackRes = await tab1.evaluate(async ({ dbName, opfsDir, targetDigest }) => {
      const pub = await import("/assets/v4_publish_bridge.mjs");
      const raw = await pub.browser_rollback_async(
        JSON.stringify({
          target_digest: targetDigest,
          expected_base_revision: 2,
          actor_id: "browser-operator",
          epoch: 1,
          authorized: true,
          db_name: dbName,
          opfs_dir: opfsDir,
        }),
      );
      return JSON.parse(raw);
    }, { dbName, opfsDir, targetDigest: glbSha256 });

    await ctx1.close();

    // 7. Full persistent-context browser close & reopen -> verify rev 3 + exact `asymmetric_rig.glb` OPFS readback!
    const ctx2 = await pw.chromium.launchPersistentContext(profileDir, launchOpts);
    const page2 = ctx2.pages()[0] || (await ctx2.newPage());
    attachLogs(page2);
    await page2.goto(`http://127.0.0.1:${fixedPort}/opfs-idb-test`, { waitUntil: "load" });
    const afterBrowserRestart = await page2.evaluate(async ({ dbName, opfsDir }) => {
      const pub = await import("/assets/v4_publish_bridge.mjs");
      const active = JSON.parse(await pub.browser_read_active_async(JSON.stringify({ db_name: dbName, opfs_dir: opfsDir })));
      const blob = await pub.browser_read_blob_async(JSON.stringify({ db_name: dbName, opfs_dir: opfsDir }));
      let blobSha = "";
      if (blob && blob.byteLength > 0) {
        const d = await crypto.subtle.digest("SHA-256", blob);
        blobSha = Array.from(new Uint8Array(d)).map((b) => b.toString(16).padStart(2, "0")).join("");
      }
      return { active, blobLen: blob ? blob.byteLength : 0, blobSha };
    }, { dbName, opfsDir });
    await ctx2.close();

    const unvalidatedRejected = unvalidatedRes && unvalidatedRes.ok === false;
    const raceOk =
      raceWinners.length === 1 &&
      raceConflicts.length === 1 &&
      raceWinners[0].revision === 1 &&
      afterRaceRead.active?.active?.revision === 1 &&
      afterRaceRead.blobSha === glbSha256 &&
      afterRaceRead.blobLen === glbBytes.length;
    const rev2Ok = rev2Pub.parsed?.ok === true && rev2Pub.parsed?.revision === 2;
    const staleRejected =
      staleWriterRes &&
      staleWriterRes.ok === false &&
      (staleWriterRes.code === "CAS_CONFLICT" || String(staleWriterRes.error || "").includes("RevisionConflict"));
    const reloadOk =
      afterReload.active?.active?.revision === 2 &&
      afterReload.active?.active?.artifact_digest === rev2Pub.sha &&
      afterReload.blobSha === rev2Pub.sha &&
      afterReload.blobLen === rev2Pub.byteLength;
    const rollbackOk =
      rollbackRes &&
      rollbackRes.ok === true &&
      rollbackRes.revision === 3 &&
      rollbackRes.artifact_digest === glbSha256 &&
      rollbackRes.restored_from_revision === 1;
    const restartOk =
      afterBrowserRestart.active?.active?.revision === 3 &&
      afterBrowserRestart.active?.active?.artifact_digest === glbSha256 &&
      afterBrowserRestart.blobSha === glbSha256 &&
      afterBrowserRestart.blobLen === glbBytes.length;

    const allOk =
      unvalidatedRejected &&
      raceOk &&
      rev2Ok &&
      staleRejected &&
      reloadOk &&
      rollbackOk &&
      restartOk &&
      consoleErrors.length === 0 &&
      pageErrors.length === 0;

    const report = {
      schema: "jenevelle-v4-browser-opfs-idb/2",
      evidence_tier: "L0",
      verdict: allOk ? "passed" : "failed",
      publisher_implementation: "compiled_moonbit_v4_publish_bridge",
      browser: "brave",
      browser_version: browserVersion,
      origin: `http://127.0.0.1:${fixedPort}`,
      rev1_sha256: glbSha256,
      rev1_bytes: glbBytes.length,
      rev2_sha256: rev2Pub.sha,
      rev2_bytes: rev2Pub.byteLength,
      unvalidated_refused: unvalidatedRejected,
      unvalidated_detail: unvalidatedRes,
      concurrent_same_digest_race: {
        ok: raceOk,
        winners: raceWinners.length,
        conflicts: raceConflicts.length,
        after_race_blob_intact: afterRaceRead.blobSha === glbSha256,
        tab1: raceA.parsed,
        tab2: raceB.parsed,
      },
      stale_competing_writer_rejected: staleRejected,
      stale_competing_writer_detail: staleWriterRes,
      survived_reload_rev2: reloadOk,
      after_reload: afterReload,
      monotonic_rollback_rev3: rollbackOk,
      rollback_detail: rollbackRes,
      survived_browser_restart_rev3: restartOk,
      after_browser_restart: afterBrowserRestart,
      byte_exact_match: reloadOk && restartOk,
      console_errors: consoleErrors,
      page_errors: pageErrors,
    };

    const jsonText = JSON.stringify(report, null, 2) + "\n";
    if (outPath) {
      fs.mkdirSync(path.dirname(outPath), { recursive: true });
      fs.writeFileSync(outPath, jsonText, "utf8");
    }
    process.stdout.write(jsonText);
    process.exit(allOk ? 0 : 1);
  } finally {
    await srv.close();
    fs.rmSync(profileDir, { recursive: true, force: true });
  }
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  await main();
}
