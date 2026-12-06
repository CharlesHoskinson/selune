#!/usr/bin/env node
// Real Brave 158 browser OPFS + IndexedDB durability & transactional CAS test for N09 (SWB4-244).
// Opens real `navigator.storage.getDirectory()` (OPFS) + `indexedDB.open()` on a live
// loopback origin (`http://127.0.0.1:<port>/opfs-idb-test`), writes real GLB payload rev 1
// and rev 2 into OPFS with transactional IndexedDB CAS metadata, verifies a competing writer
// with stale expected_base=1 is rejected with CAS_CONFLICT while rev 2 remains active,
// performs a REAL `page.reload()` AND a persistent-context restart on the same origin, and
// confirms rev 2 survives byte-for-byte with matching SHA-256 digest!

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

  // Isolated ephemeral persistent profile directory under worker-10 scratch cache
  const profileDir = `/home/charl/.cache/ai-scratch/v4-build-worker-10/opfs-idb-profile-${process.pid}-${Date.now()}`;
  fs.mkdirSync(profileDir, { recursive: true });

  const launchOpts = {
    executablePath: BRAVE_EXECUTABLE,
    headless: true,
    args: ["--no-sandbox", "--disable-dev-shm-usage"],
    viewport: { width: 1280, height: 720 },
  };

  let browserVersion = "unknown";
  try {
    // Phase 1: Write rev 1, upgrade to rev 2, prove stale CAS conflict rejection, then REAL page.reload()
    const ctx1 = await pw.chromium.launchPersistentContext(profileDir, launchOpts);
    browserVersion = ctx1.browser()?.version() || "brave";
    const page1 = ctx1.pages()[0] || (await ctx1.newPage());
    const consoleErrors = [];
    const pageErrors = [];
    page1.on("pageerror", (e) => pageErrors.push(String(e.message || e)));
    page1.on("console", (m) => {
      if (m.type() === "error") consoleErrors.push(m.text());
    });

    await page1.goto(testUrl, { waitUntil: "load" });

    const phase1 = await page1.evaluate(async () => {
      const DB_NAME = "jenevelle-v4-assets-meta";
      const STORE_ACTIVE = "active_revision_v4";
      const STORE_HISTORY = "admitted_history_v4";

      const openDb = () =>
        new Promise((resolve, reject) => {
          const req = indexedDB.open(DB_NAME, 1);
          req.onupgradeneeded = () => {
            const db = req.result;
            if (!db.objectStoreNames.contains(STORE_ACTIVE)) {
              db.createObjectStore(STORE_ACTIVE, { keyPath: "assetId" });
            }
            if (!db.objectStoreNames.contains(STORE_HISTORY)) {
              db.createObjectStore(STORE_HISTORY, { keyPath: "key" });
            }
          };
          req.onsuccess = () => resolve(req.result);
          req.onerror = () => reject(req.error);
        });

      const sha256Hex = async (bytes) => {
        const digest = await crypto.subtle.digest("SHA-256", bytes);
        return Array.from(new Uint8Array(digest))
          .map((b) => b.toString(16).padStart(2, "0"))
          .join("");
      };

      const writeOpfsFile = async (filename, bytes) => {
        const root = await navigator.storage.getDirectory();
        const dir = await root.getDirectoryHandle("v4_assets", { create: true });
        const fh = await dir.getFileHandle(filename, { create: true });
        const writable = await fh.createWritable();
        await writable.write(bytes);
        await writable.close();
      };

      const casPublish = (db, { assetId, expectedBase, nextRev, filename, sha256, byteLength }) =>
        new Promise((resolve, reject) => {
          const tx = db.transaction([STORE_ACTIVE, STORE_HISTORY], "readwrite");
          const activeStore = tx.objectStore(STORE_ACTIVE);
          const histStore = tx.objectStore(STORE_HISTORY);
          const getReq = activeStore.get(assetId);
          let outcome = null;
          getReq.onsuccess = () => {
            const cur = getReq.result;
            const currentRev = cur ? cur.revision : 0;
            if (currentRev !== expectedBase) {
              outcome = {
                ok: false,
                code: "CAS_CONFLICT",
                expectedBase,
                observedBase: currentRev,
              };
              tx.abort();
              return;
            }
            const record = {
              assetId,
              revision: nextRev,
              filename,
              sha256,
              byteLength,
              committedAt: Date.now(),
            };
            activeStore.put(record);
            histStore.put({ key: `${assetId}@rev${nextRev}`, ...record });
            outcome = { ok: true, record };
          };
          getReq.onerror = () => reject(getReq.error);
          tx.oncomplete = () => resolve(outcome);
          tx.onabort = () => resolve(outcome || { ok: false, code: "TX_ABORTED" });
          tx.onerror = () => reject(tx.error);
        });

      // Fetch real Khronos-validated asymmetric_rig.glb from loopback origin
      const resp = await fetch("/assets/asymmetric_rig.glb", { cache: "no-store" });
      if (!resp.ok) throw new Error(`Failed to fetch GLB: ${resp.status}`);
      const rev1Bytes = new Uint8Array(await resp.arrayBuffer());
      const rev1Sha = await sha256Hex(rev1Bytes);

      // Build distinct rev 2 payload (real GLB bytes + deterministic trailing revision marker)
      const rev2Bytes = new Uint8Array(rev1Bytes.length + 16);
      rev2Bytes.set(rev1Bytes, 0);
      for (let i = 0; i < 16; i += 1) rev2Bytes[rev1Bytes.length + i] = 0x56 + i;
      const rev2Sha = await sha256Hex(rev2Bytes);

      const db = await openDb();
      // 1. Publish rev 1 (expectedBase 0 -> 1)
      await writeOpfsFile("asymmetric_rig.rev1.glb", rev1Bytes);
      const r1 = await casPublish(db, {
        assetId: "asymmetric_rig",
        expectedBase: 0,
        nextRev: 1,
        filename: "asymmetric_rig.rev1.glb",
        sha256: rev1Sha,
        byteLength: rev1Bytes.length,
      });

      // 2. Publish rev 2 (expectedBase 1 -> 2)
      await writeOpfsFile("asymmetric_rig.rev2.glb", rev2Bytes);
      const r2 = await casPublish(db, {
        assetId: "asymmetric_rig",
        expectedBase: 1,
        nextRev: 2,
        filename: "asymmetric_rig.rev2.glb",
        sha256: rev2Sha,
        byteLength: rev2Bytes.length,
      });

      // 3. Competing writer with stale expectedBase=1 MUST fail with CAS_CONFLICT!
      const staleAttempt = await casPublish(db, {
        assetId: "asymmetric_rig",
        expectedBase: 1,
        nextRev: 2,
        filename: "asymmetric_rig.stale.glb",
        sha256: "000000000000000000000000000000000000000000000000000000000000dead",
        byteLength: 16,
      });

      db.close();
      return {
        isSecureContext: window.isSecureContext,
        origin: window.location.origin,
        rev1Sha,
        rev1Bytes: rev1Bytes.length,
        rev2Sha,
        rev2Bytes: rev2Bytes.length,
        r1Ok: Boolean(r1 && r1.ok),
        r2Ok: Boolean(r2 && r2.ok),
        staleConflictRejected: Boolean(staleAttempt && !staleAttempt.ok && staleAttempt.code === "CAS_CONFLICT"),
        staleAttempt,
      };
    });

    const verifyAfterLoad = async (page) =>
      page.evaluate(async (expected) => {
        const openDb = () =>
          new Promise((resolve, reject) => {
            const req = indexedDB.open("jenevelle-v4-assets-meta", 1);
            req.onsuccess = () => resolve(req.result);
            req.onerror = () => reject(req.error);
          });
        const db = await openDb();
        const active = await new Promise((resolve, reject) => {
          const tx = db.transaction(["active_revision_v4"], "readonly");
          const req = tx.objectStore("active_revision_v4").get("asymmetric_rig");
          req.onsuccess = () => resolve(req.result || null);
          req.onerror = () => reject(req.error);
        });
        const historyCount = await new Promise((resolve, reject) => {
          const tx = db.transaction(["admitted_history_v4"], "readonly");
          const req = tx.objectStore("admitted_history_v4").count();
          req.onsuccess = () => resolve(req.result);
          req.onerror = () => reject(req.error);
        });
        db.close();

        if (!active) return { ok: false, error: "active_revision_v4 missing after reload" };
        const root = await navigator.storage.getDirectory();
        const dir = await root.getDirectoryHandle("v4_assets", { create: false });
        const fh = await dir.getFileHandle(active.filename, { create: false });
        const file = await fh.getFile();
        const bytes = new Uint8Array(await file.arrayBuffer());
        const digestBuf = await crypto.subtle.digest("SHA-256", bytes);
        const actualSha = Array.from(new Uint8Array(digestBuf))
          .map((b) => b.toString(16).padStart(2, "0"))
          .join("");

        return {
          ok:
            active.revision === 2 &&
            active.sha256 === expected.rev2Sha &&
            actualSha === expected.rev2Sha &&
            bytes.length === expected.rev2Bytes &&
            historyCount === 2,
          activeRevision: active.revision,
          activeFilename: active.filename,
          idbSha256: active.sha256,
          opfsSha256: actualSha,
          opfsBytes: bytes.length,
          historyCount,
        };
      }, phase1);

    // Real page.reload() durability verification
    await page1.reload({ waitUntil: "load" });
    const afterReload = await verifyAfterLoad(page1);
    await ctx1.close();

    // Phase 2: Full persistent browser context close & reopen on exact same origin!
    const ctx2 = await pw.chromium.launchPersistentContext(profileDir, launchOpts);
    const page2 = ctx2.pages()[0] || (await ctx2.newPage());
    page2.on("pageerror", (e) => pageErrors.push(String(e.message || e)));
    page2.on("console", (m) => {
      if (m.type() === "error") consoleErrors.push(m.text());
    });
    await page2.goto(`http://127.0.0.1:${fixedPort}/opfs-idb-test`, { waitUntil: "load" });
    const afterBrowserRestart = await verifyAfterLoad(page2);
    await ctx2.close();

    const allOk =
      phase1.isSecureContext &&
      phase1.rev1Sha === glbSha256 &&
      phase1.rev1Bytes === glbBytes.length &&
      phase1.r1Ok &&
      phase1.r2Ok &&
      phase1.staleConflictRejected &&
      afterReload.ok &&
      afterBrowserRestart.ok &&
      consoleErrors.length === 0 &&
      pageErrors.length === 0;

    const report = {
      schema: "jenevelle-v4-browser-opfs-idb/1",
      evidence_tier: "L0",
      verdict: allOk ? "passed" : "failed",
      browser: "brave",
      browser_version: browserVersion,
      origin: phase1.origin,
      rev1_sha256: phase1.rev1Sha,
      rev1_bytes: phase1.rev1Bytes,
      rev2_sha256: phase1.rev2Sha,
      rev2_bytes: phase1.rev2Bytes,
      cas_conflict_rejected: phase1.staleConflictRejected,
      cas_conflict_detail: phase1.staleAttempt,
      survived_reload: afterReload.ok,
      after_reload: afterReload,
      survived_browser_restart: afterBrowserRestart.ok,
      after_browser_restart: afterBrowserRestart,
      byte_exact_match: afterReload.opfsSha256 === phase1.rev2Sha && afterBrowserRestart.opfsSha256 === phase1.rev2Sha,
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
