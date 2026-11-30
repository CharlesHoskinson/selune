#!/usr/bin/env node
// Jenevelle v2 live strict-CSP Chromium acceptance & startup benchmark runner
// (`SWB2-001`..`SWB2-030`). Zero external network; local loopback origins only.

import crypto from "node:crypto";
import fs from "node:fs";
import http from "node:http";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import zlib from "node:zlib";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const JENEVELLE_DIR = path.resolve(__dirname, "..");

const BROWSER_E2E_JS = path.join(
  JENEVELLE_DIR,
  "_build/js/release/build/browser_e2e/browser_e2e.js",
);
const WASM_GLUE_JS = path.join(
  JENEVELLE_DIR,
  "wasm_bridge/glue/selune_wasm_gc_bridge.mjs",
);
const ABI_MANIFEST_JSON = path.join(
  JENEVELLE_DIR,
  "wasm_bridge/glue/abi_manifest.json",
);
const APP_FAST_WASM = path.join(
  JENEVELLE_DIR,
  "_build/wasm-gc/release/build/wasm_bridge/app_fast/app_fast.wasm",
);
const APP_BASELINE_WASM = path.join(
  JENEVELLE_DIR,
  "_build/wasm-gc/release/build/wasm_bridge/app_baseline/app_baseline.wasm",
);

const PLAYWRIGHT_CANDIDATES = [
  "/home/hoskinson/.local/share/selune-agent-tools/node_modules/playwright/index.mjs",
  "/home/hoskinson/.local/share/selune-agent-tools/node_modules/playwright/index.js",
];

async function loadPlaywright() {
  for (const p of PLAYWRIGHT_CANDIDATES) {
    if (fs.existsSync(p)) {
      const mod = await import(pathToFileURL(p).href);
      return mod.default ?? mod;
    }
  }
  const mod = await import("playwright");
  return mod.default ?? mod;
}

function assert(cond, msg) {
  if (!cond) throw new Error("ASSERTION FAILED: " + msg);
}

function percentile(sorted, p) {
  if (sorted.length === 0) return 0;
  const idx = Math.min(
    sorted.length - 1,
    Math.max(0, Math.ceil((p / 100) * sorted.length) - 1),
  );
  return sorted[idx];
}

// Minimal RFC 6455 frame helpers (text, binary, close, pong) for local loopback WS fixture.
function wsBuildFrame(opcode, payloadBuf) {
  const payload = Buffer.isBuffer(payloadBuf)
    ? payloadBuf
    : Buffer.from(payloadBuf);
  const len = payload.length;
  let header;
  if (len < 126) {
    header = Buffer.alloc(2);
    header[0] = 0x80 | (opcode & 0x0f);
    header[1] = len;
  } else if (len < 65536) {
    header = Buffer.alloc(4);
    header[0] = 0x80 | (opcode & 0x0f);
    header[1] = 126;
    header.writeUInt16BE(len, 2);
  } else {
    header = Buffer.alloc(10);
    header[0] = 0x80 | (opcode & 0x0f);
    header[1] = 127;
    header.writeBigUInt64BE(BigInt(len), 2);
  }
  return Buffer.concat([header, payload]);
}

function wsParseFrames(buf) {
  const frames = [];
  let offset = 0;
  while (offset + 2 <= buf.length) {
    const b0 = buf[offset];
    const b1 = buf[offset + 1];
    const opcode = b0 & 0x0f;
    const masked = (b1 & 0x80) !== 0;
    let payloadLen = b1 & 0x7f;
    let pos = offset + 2;
    if (payloadLen === 126) {
      if (pos + 2 > buf.length) break;
      payloadLen = buf.readUInt16BE(pos);
      pos += 2;
    } else if (payloadLen === 127) {
      if (pos + 8 > buf.length) break;
      payloadLen = Number(buf.readBigUInt64BE(pos));
      pos += 8;
    }
    const maskLen = masked ? 4 : 0;
    if (pos + maskLen + payloadLen > buf.length) break;
    let maskKey = null;
    if (masked) {
      maskKey = buf.subarray(pos, pos + 4);
      pos += 4;
    }
    const raw = Buffer.from(buf.subarray(pos, pos + payloadLen));
    if (masked && maskKey) {
      for (let i = 0; i < raw.length; i++) {
        raw[i] ^= maskKey[i & 3];
      }
    }
    frames.push({ opcode, payload: raw });
    offset = pos + payloadLen;
  }
  return { frames, rest: buf.subarray(offset) };
}

function createClientModuleSource() {
  return `
import * as e2e from "/browser_e2e.js";
import * as bridgeMod from "/selune_wasm_gc_bridge.mjs";

let slotSeq = 1;
const runAsyncSlot = (startFn, ...args) => new Promise((resolve, reject) => {
  const slot = "s" + (slotSeq++);
  startFn(slot, ...args);
  const deadline = Date.now() + 25000;
  const poll = () => {
    const raw = e2e.v2_poll_result(slot);
    if (raw && raw.length > 0) {
      resolve(JSON.parse(raw));
      return;
    }
    if (Date.now() > deadline) {
      reject(new Error("Timed out waiting for async slot " + slot));
      return;
    }
    setTimeout(poll, 10);
  };
  poll();
});

window.__seluneV2 = {
  e2e,
  bridgeMod,
  wasmContractCheck() {
    return JSON.parse(e2e.v2_wasm_bridge_contract_check());
  },
  async runWasmPath(mode, useWrongMime, abiOverride) {
    const app = document.getElementById("app");
    if (app) app.innerHTML = "";
    const host = document.getElementById("roundtrip-el");
    if (host) host.textContent = "";
    const fastUrl = useWrongMime ? "/app_fast_wrong_mime.wasm" : "/app_fast.wasm";
    const baseUrl = useWrongMime ? "/app_baseline_wrong_mime.wasm" : "/app_baseline.wasm";
    const opts = {
      fastUrl,
      baselineUrl: baseUrl,
      forceStringMode: mode,
    };
    if (typeof abiOverride === "number") opts.abiVersion = abiOverride;
    const loaded = await bridgeMod.loadSeluneWasmGc(opts);
    const { exports, bridge, loadPath, fallbackReason, stringMode } = loaded;
    const bootStatus = exports.selune_bootstrap_status();
    const mounted = exports.selune_mount_demo();
    const btn = document.getElementById("selune-wasm-btn");
    const text0 = btn ? btn.textContent : null;
    if (btn) btn.click();
    const text1 = btn ? btn.textContent : null;
    if (btn) btn.click();
    const text2 = btn ? btn.textContent : null;
    const clickCount = exports.selune_click_count();

    // Absent DomEl? == None check
    const missId = bridge.putStr("selune-does-not-exist");
    const missTxt = bridge.putStr("abc");
    const absentRet = exports.selune_roundtrip_text(missId, missTxt);

    // 7+ UTF-16 edge strings including empty, embedded NUL, BMP, non-BMP astral,
    // lone high surrogate, lone low surrogate, reversed surrogates, and >4096 chunk boundary.
    const edgeStrings = [
      "",
      "a\\u0000b\\u0000c",
      "Hello 世界 — αβγ",
      "Rocket 🚀 Music 𝄞",
      "hi-\\uD800-end",
      "lo-\\uDC00-end",
      "\\uDC00\\uD800",
      "X".repeat(4095) + "\\uD83D\\uDE80" + "Y".repeat(905),
    ];
    const edgeResults = [];
    for (let i = 0; i < edgeStrings.length; i++) {
      const s = edgeStrings[i];
      const idSid = bridge.putStr("roundtrip-el");
      const txtSid = bridge.putStr(s);
      const outSid = exports.selune_roundtrip_text(idSid, txtSid);
      const out = outSid > 0 ? bridge.takeStr(outSid) : null;
      let match = out !== null && out.length === s.length;
      if (match) {
        for (let j = 0; j < s.length; j++) {
          if (out.charCodeAt(j) !== s.charCodeAt(j)) {
            match = false;
            break;
          }
        }
      }
      edgeResults.push({ idx: i, len: s.length, outLen: out ? out.length : -1, match });
    }

    const liveHandlesBeforeDispose = exports.selune_live_handles();
    const liveListenersBeforeDispose = exports.selune_live_listeners();
    exports.selune_dispose();
    loaded.dispose();
    // Late click after dispose MUST NOT fire callback!
    if (btn) btn.click();
    const clickCountAfterDispose = exports.selune_click_count();
    const liveHandlesAfterDispose = exports.selune_live_handles();
    const liveListenersAfterDispose = exports.selune_live_listeners();
    return {
      stringMode,
      loadPath,
      fallbackReason,
      bootStatus,
      mounted,
      text0,
      text1,
      text2,
      clickCount,
      clickCountAfterDispose,
      absentRet,
      edgeResults,
      liveHandlesBeforeDispose,
      liveListenersBeforeDispose,
      liveHandlesAfterDispose,
      liveListenersAfterDispose,
      jsLiveHandlesAfterDispose: bridge.liveHandles,
      jsLiveListenersAfterDispose: bridge.liveListeners,
      jsDisposed: bridge.disposed,
    };
  },
  async expectWasmError(opts) {
    try {
      const loaded = await bridgeMod.loadSeluneWasmGc(opts);
      loaded.dispose();
      return { rejected: false, code: null, message: null };
    } catch (err) {
      return {
        rejected: true,
        code: err && err.code ? String(err.code) : String(err && err.name),
        message: String(err && err.message ? err.message : err),
      };
    }
  },
  async benchColdLoadOnce(mode, url, forceBuffered) {
    const app = document.getElementById("app");
    if (app) app.innerHTML = "";
    const isFast = mode === bridgeMod.STRING_MODES.FAST;
    const t0 = performance.now();
    const loaded = await bridgeMod.loadSeluneWasmGc({
      fastUrl: isFast ? url : "/app_fast.wasm",
      baselineUrl: isFast ? "/app_baseline.wasm" : url,
      forceStringMode: mode,
      forceBuffered,
      fetchFn: (u) => fetch(u, { cache: "no-store" }),
    });
    const mounted = loaded.exports.selune_mount_demo();
    const btn = document.getElementById("selune-wasm-btn");
    const committed =
      mounted === 1 && btn !== null && btn.textContent === "count=0";
    const dt = performance.now() - t0;
    const lp = loaded.loadPath;
    const sm = loaded.stringMode;
    loaded.exports.selune_dispose();
    loaded.dispose();
    if (app) app.innerHTML = "";
    if (!committed) {
      throw new Error("First DOM commit verification failed during startup benchmark");
    }
    return { ms: dt, loadPath: lp, stringMode: sm, committed };
  },
  async verifyAuditHardeningInBrowser() {
    // 1. Astra H4: borrowed document-event target retain transfers JS slot ownership
    const h4Bridge = bridgeMod.createWasmBridgeInstance();
    const imp = h4Bridge.importObject[bridgeMod.BRIDGE_MODULE];
    const instId = imp.bridge_handshake(bridgeMod.ABI_VERSION, 1);
    const hostEl = document.getElementById("app");
    const targetBtn = document.createElement("button");
    targetBtn.id = "h4-target-btn";
    targetBtn.textContent = "original-h4-target";
    hostEl.appendChild(targetBtn);

    let retainedSlot = 0;
    let retainReturn = 0;
    const evSid = h4Bridge.putStr("selune-h4-retain");
    const lidRet = imp.doc_add_event_listener(instId, evSid, false, false, (th, rawSid) => {
      h4Bridge.takeStr(rawSid);
      retainedSlot = th;
      retainReturn = imp.handle_retain(instId, th);
      return false;
    });
    targetBtn.dispatchEvent(new CustomEvent("selune-h4-retain", { bubbles: true }));
    // Allocate a brand-new element after callback return -> MUST NOT reuse/alias retainedSlot!
    const divTagSid = h4Bridge.putStr("div");
    const newSlot = imp.dom_create(instId, divTagSid);
    const newTxtSid = h4Bridge.putStr("unrelated-new-div");
    imp.el_set_text(instId, newSlot, newTxtSid);
    const retainedTextSid = imp.el_get_text(instId, retainedSlot);
    const retainedText = h4Bridge.takeStr(retainedTextSid);
    const newTextSid = imp.el_get_text(instId, newSlot);
    const newText = h4Bridge.takeStr(newTextSid);
    imp.el_remove_event_listener(instId, lidRet);

    // Unretained doc-event target MUST still be released on callback return (zero leak)
    const handlesBeforeUnretained = h4Bridge.liveHandles;
    const evSid2 = h4Bridge.putStr("selune-h4-ephemeral");
    const lidEph = imp.doc_add_event_listener(instId, evSid2, false, false, (_th, rawSid) => {
      h4Bridge.takeStr(rawSid);
      return false;
    });
    targetBtn.dispatchEvent(new CustomEvent("selune-h4-ephemeral", { bubbles: true }));
    const handlesAfterUnretained = h4Bridge.liveHandles;
    imp.el_remove_event_listener(instId, lidEph);
    h4Bridge.dispose();
    targetBtn.remove();
    const h4Ok =
      instId > 0 &&
      retainedSlot > 0 &&
      retainReturn === retainedSlot &&
      newSlot > 0 &&
      newSlot !== retainedSlot &&
      retainedText === "original-h4-target" &&
      newText === "unrelated-new-div" &&
      handlesAfterUnretained === handlesBeforeUnretained &&
      h4Bridge.liveHandles === 0 &&
      h4Bridge.liveListeners === 0;

    // 2. Fable L1: dispose() cancels active setTimeout, rAF, and guards queueMicrotask
    const l1Bridge = bridgeMod.createWasmBridgeInstance();
    const l1Imp = l1Bridge.importObject[bridgeMod.BRIDGE_MODULE];
    const l1Id = l1Imp.bridge_handshake(bridgeMod.ABI_VERSION, 1);
    let lateCallbacks = 0;
    const tid = l1Imp.set_timeout(l1Id, () => { lateCallbacks += 1; }, 10);
    const rid = l1Imp.request_animation_frame(l1Id, () => { lateCallbacks += 1; });
    l1Imp.queue_microtask(l1Id, () => { lateCallbacks += 1; });
    const timersBefore = l1Bridge.liveTimers;
    const rafsBefore = l1Bridge.liveRafs;
    l1Bridge.dispose();
    const timersAfter = l1Bridge.liveTimers;
    const rafsAfter = l1Bridge.liveRafs;
    await new Promise((r) => setTimeout(r, 60));
    const l1Ok =
      l1Id > 0 &&
      tid > 0 &&
      rid > 0 &&
      timersBefore === 1 &&
      rafsBefore === 1 &&
      timersAfter === 0 &&
      rafsAfter === 0 &&
      lateCallbacks === 0;

    return {
      h4Ok,
      l1Ok,
      abiManifestDigest: bridgeMod.ABI_MANIFEST_DIGEST,
      h4Details: {
        retainedSlot,
        retainReturn,
        newSlot,
        retainedText,
        newText,
        handlesBeforeUnretained,
        handlesAfterUnretained,
      },
      l1Details: {
        timersBefore,
        rafsBefore,
        timersAfter,
        rafsAfter,
        lateCallbacks,
      },
    };
  },
  runHttpSuite: (o1, o2) => runAsyncSlot(e2e.v2_start_http_suite, o1, o2),
  runWsSuite: (o1, ws) => runAsyncSlot(e2e.v2_start_ws_suite, o1, ws),
  runSseSuite: (o1, sse) => runAsyncSlot(e2e.v2_start_sse_suite, o1, sse),
  runQuerySuite: (o1) => runAsyncSlot(e2e.v2_start_query_suite, o1),
  runIdbCoreSuite: (db) => runAsyncSlot(e2e.v2_start_idb_core_suite, db),
  runIdbBinaryWrite8MiB: (db) => runAsyncSlot(e2e.v2_start_idb_binary_write_8mib, db),
  runIdbBinaryVerify8MiB: (db, bSha, uSha) =>
    runAsyncSlot(e2e.v2_start_idb_binary_verify_8mib, db, bSha, uSha),
  idbTabOpen: (db, ver, cid) => runAsyncSlot(e2e.v2_start_idb_tab_open, db, ver, cid),
  idbTabSubscribe: () => e2e.v2_idb_tab_subscribe(),
  idbTabUnsubscribe: () => e2e.v2_idb_tab_unsubscribe(),
  idbTabPoll: () => JSON.parse(e2e.v2_idb_tab_poll_state()),
  idbTabWrite: (k, v) => runAsyncSlot(e2e.v2_start_idb_tab_write, k, v),
  idbTabReconcile: () => runAsyncSlot(e2e.v2_start_idb_tab_reconcile),
  idbTabClose: () => e2e.v2_idb_tab_close(),
  idbOpenBlockedAndCancel: (db, ver) =>
    runAsyncSlot(e2e.v2_start_idb_open_blocked_and_cancel, db, ver),
  idbHoldExclusiveLock(lockName, holdMs) {
    return new Promise((resolve, reject) => {
      const slot = "lock" + (slotSeq++);
      let acquiredAt = 0;
      let releasedAt = 0;
      let releaseScheduled = false;
      e2e.v2_start_idb_tab_lock(slot, lockName);
      const deadline = Date.now() + 10000;
      const tick = () => {
        if (!releaseScheduled && e2e.v2_idb_tab_lock_is_held()) {
          releaseScheduled = true;
          acquiredAt = Date.now();
          setTimeout(() => {
            releasedAt = Date.now();
            e2e.v2_idb_tab_lock_release();
          }, holdMs);
        }
        const raw = e2e.v2_poll_result(slot);
        if (raw && raw.length > 0) {
          resolve({ ...JSON.parse(raw), acquiredAt, releasedAt });
          return;
        }
        if (Date.now() > deadline) {
          reject(new Error("Timed out waiting for exclusive lock " + lockName));
          return;
        }
        setTimeout(tick, 5);
      };
      tick();
    });
  },
  holdRawIdbV1(dbName) {
    return new Promise((resolve, reject) => {
      const req = indexedDB.open(dbName, 1);
      req.onupgradeneeded = () => {
        const db = req.result;
        if (!db.objectStoreNames.contains("shared")) db.createObjectStore("shared");
      };
      req.onsuccess = () => {
        const db = req.result;
        db.onversionchange = () => {
          // Intentionally keep open to trigger blocked on Tab B.
          window.__seluneRawVcFired = true;
        };
        window.__seluneRawDb = db;
        resolve(true);
      };
      req.onerror = () => reject(req.error);
    });
  },
  releaseRawIdb() {
    if (window.__seluneRawDb) {
      window.__seluneRawDb.close();
      window.__seluneRawDb = null;
    }
    return !!window.__seluneRawVcFired;
  },
  async registerOfflineSw() {
    if (!("serviceWorker" in navigator)) return false;
    const reg = await navigator.serviceWorker.register("/sw.js");
    await navigator.serviceWorker.ready;
    if (!navigator.serviceWorker.controller) {
      await new Promise((resolve) => {
        navigator.serviceWorker.addEventListener("controllerchange", resolve, { once: true });
      });
    }
    return !!reg;
  },
  v1Smoke() {
    return {
      ssrSafety: e2e.run_ssr_safety_check(),
      auditHardening: e2e.run_audit_hardening_check(),
      bootDemo: e2e.boot_demo(),
    };
  },
};
window.__seluneV2Ready = true;
`;
}

function createServiceWorkerSource() {
  return `
const CACHE = "selune-v2-offline-shell-v1";
const ASSETS = [
  "/v2.html",
  "/v2_client.mjs",
  "/browser_e2e.js",
  "/selune_wasm_gc_bridge.mjs",
];

self.addEventListener("install", (ev) => {
  ev.waitUntil(
    caches.open(CACHE).then((c) => c.addAll(ASSETS)).then(() => self.skipWaiting()),
  );
});

self.addEventListener("activate", (ev) => {
  ev.waitUntil(self.clients.claim());
});

self.addEventListener("fetch", (ev) => {
  const url = new URL(ev.request.url);
  if (ev.request.method === "GET" && ASSETS.includes(url.pathname)) {
    ev.respondWith(
      caches.match(url.pathname).then((hit) => hit || fetch(ev.request)),
    );
  }
});
`;
}

async function main() {
  for (const f of [BROWSER_E2E_JS, WASM_GLUE_JS, ABI_MANIFEST_JSON, APP_FAST_WASM, APP_BASELINE_WASM]) {
    assert(fs.existsSync(f), "Missing build artifact: " + f);
  }

  const manifestObj = JSON.parse(fs.readFileSync(ABI_MANIFEST_JSON, "utf8"));
  const manifestPreimage =
    manifestObj.abiVersionString +
    "\n" +
    manifestObj.imports
      .map(
        (e) =>
          [
            e.module,
            e.field,
            e.interface,
            e.wasmSignature,
            e.stringMode,
            e.ownership,
            e.callbackSemantics,
          ].join("\t") + "\n",
      )
      .join("");
  const recomputedDigest = crypto
    .createHash("sha256")
    .update(manifestPreimage, "utf8")
    .digest("hex");
  assert(
    typeof manifestObj.abiDigestSha256 === "string" &&
      manifestObj.abiDigestSha256.length === 64 &&
      manifestObj.abiDigestSha256 === recomputedDigest,
    `abi_manifest.json SHA-256 mismatch: manifest=${manifestObj.abiDigestSha256} recomputed=${recomputedDigest}`,
  );

  // Minimal valid Wasm binaries for mandatory export fail-closed tests (Fable M6):
  // 1) Empty module with 0 exports (missing selune_abi_version)
  const missingAbiVersionWasm = Buffer.from([0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00]);
  // 2) Module exporting ONLY selune_abi_version() -> i32(2) (missing selune_abi_digest_word)
  const abiNameBytes = Buffer.from("selune_abi_version", "utf8");
  const missingAbiDigestWasm = Buffer.concat([
    Buffer.from([0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00]),
    Buffer.from([0x01, 0x05, 0x01, 0x60, 0x00, 0x01, 0x7f]), // type section: () -> i32
    Buffer.from([0x03, 0x02, 0x01, 0x00]), // func section: 1 func of type 0
    Buffer.from([0x07, abiNameBytes.length + 4, 0x01, abiNameBytes.length]),
    abiNameBytes,
    Buffer.from([0x00, 0x00]), // export kind=func idx=0
    Buffer.from([0x0a, 0x06, 0x01, 0x04, 0x00, 0x41, 0x02, 0x0b]), // code: i32.const 2; end
  ]);
  // 3) Module exporting selune_abi_version() -> 2 and selune_abi_digest_word(i32) -> 0 ("00...00")
  //    Used to prove Astra Blocker 1: passing options.abiDigest === "0".repeat(64) CANNOT bypass ABI_MANIFEST_DIGEST!
  const digestNameBytes = Buffer.from("selune_abi_digest_word", "utf8");
  const wrongExportPayload = Buffer.concat([
    Buffer.from([0x02, abiNameBytes.length]),
    abiNameBytes,
    Buffer.from([0x00, 0x00, digestNameBytes.length]),
    digestNameBytes,
    Buffer.from([0x00, 0x01]),
  ]);
  const wrongAbiDigestWasm = Buffer.concat([
    Buffer.from([0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00]),
    // type section: 2 types: ()->i32, (i32)->i32
    Buffer.from([0x01, 0x0a, 0x02, 0x60, 0x00, 0x01, 0x7f, 0x60, 0x01, 0x7f, 0x01, 0x7f]),
    // func section: func 0 -> type 0, func 1 -> type 1
    Buffer.from([0x03, 0x03, 0x02, 0x00, 0x01]),
    // export section
    Buffer.from([0x07, wrongExportPayload.length]),
    wrongExportPayload,
    // code section: func 0 = i32.const 2; func 1 = i32.const 0
    Buffer.from([0x0a, 0x0b, 0x02, 0x04, 0x00, 0x41, 0x02, 0x0b, 0x04, 0x00, 0x41, 0x00, 0x0b]),
  ]);

  // 4) Module exporting selune_abi_version() -> f64(2.5)
  //    Used to prove Astra Blocker 1: non-integer abiVersion MUST NOT coerce via `| 0` to 2!
  const f64TwoPointFive = Buffer.alloc(8);
  f64TwoPointFive.writeDoubleLE(2.5, 0);
  const floatExportPayload = Buffer.concat([
    Buffer.from([0x01, abiNameBytes.length]),
    abiNameBytes,
    Buffer.from([0x00, 0x00]),
  ]);
  const floatAbiVersionWasm = Buffer.concat([
    Buffer.from([0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00]),
    // type section: 1 type: ()->f64
    Buffer.from([0x01, 0x05, 0x01, 0x60, 0x00, 0x01, 0x7c]),
    // func section: func 0 -> type 0
    Buffer.from([0x03, 0x02, 0x01, 0x00]),
    // export section
    Buffer.from([0x07, floatExportPayload.length]),
    floatExportPayload,
    // code section: func 0 = f64.const 2.5
    Buffer.from([0x0a, 0x0d, 0x01, 0x0b, 0x00, 0x44]),
    f64TwoPointFive,
    Buffer.from([0x0b]),
  ]);

  const glueRaw = fs.readFileSync(WASM_GLUE_JS);
  const glueBrotli = zlib.brotliCompressSync(glueRaw, {
    params: { [zlib.constants.BROTLI_PARAM_QUALITY]: 11 },
  });
  assert(
    glueBrotli.length <= 16384,
    `Brotli JS glue exceeds 16 KiB: ${glueBrotli.length}`,
  );

  const browserE2eBuf = fs.readFileSync(BROWSER_E2E_JS);
  const appFastBuf = fs.readFileSync(APP_FAST_WASM);
  const appBaseBuf = fs.readFileSync(APP_BASELINE_WASM);
  const clientJsBuf = Buffer.from(createClientModuleSource(), "utf8");
  const swJsBuf = Buffer.from(createServiceWorkerSource(), "utf8");

  const stats = {
    retryGetHits: 0,
    noRetryPostHits: 0,
    corsHits: 0,
    queryItemsHits: 0,
    queryMutateHits: 0,
    sseRequests: [],
    wsEpochs: [],
    offlineWindowHits: 0,
    inOfflineWindow: false,
  };

  // Secondary origin (distinct port for real cross-origin CORS/credentials checks).
  const server2 = http.createServer((req, res) => {
    stats.corsHits += 1;
    res.writeHead(200, { "Content-Type": "text/plain; charset=utf-8" });
    res.end("alt-origin");
  });
  await new Promise((r) => server2.listen(0, "127.0.0.1", r));
  const port2 = server2.address().port;
  const origin2 = `http://127.0.0.1:${port2}`;

  let port1 = 0;
  let origin1 = "";

  const server1 = http.createServer((req, res) => {
    if (stats.inOfflineWindow) stats.offlineWindowHits += 1;
    const urlObj = new URL(req.url, origin1);
    const p = urlObj.pathname;

    const strictCsp =
      `default-src 'self'; ` +
      `script-src 'self' 'wasm-unsafe-eval'; ` +
      `connect-src 'self' ws://127.0.0.1:${port1} ${origin2}; ` +
      `object-src 'none'; base-uri 'self'`;
    const deniedWasmCsp =
      `default-src 'self'; script-src 'self'; connect-src 'self'; object-src 'none'; base-uri 'self'`;

    if (p === "/v1.html") {
      res.writeHead(200, {
        "Content-Type": "text/html; charset=utf-8",
        "Content-Security-Policy": strictCsp,
        "Cache-Control": "no-store",
      });
      res.end(
        `<!doctype html><html><head><meta charset="utf-8"><title>Jenevelle v1 Regression</title></head>` +
          `<body><div id="app-root"></div>` +
          `<div id="ssr-root"><div id="ssr-wrap"><input id="ssr-input" type="text" value="init"><span id="ssr-badge">hi</span></div></div>` +
          `<script type="module" src="/v2_client.mjs"></script></body></html>`,
      );
      return;
    }
    if (p === "/v2.html") {
      res.writeHead(200, {
        "Content-Type": "text/html; charset=utf-8",
        "Content-Security-Policy": strictCsp,
        "Cache-Control": "no-store",
      });
      res.end(
        `<!doctype html><html><head><meta charset="utf-8"><title>Jenevelle v2 E2E</title></head>` +
          `<body><div id="app"></div><div id="roundtrip-el"></div>` +
          `<script type="module" src="/v2_client.mjs"></script></body></html>`,
      );
      return;
    }
    if (p === "/no-wasm.html") {
      res.writeHead(200, {
        "Content-Type": "text/html; charset=utf-8",
        "Content-Security-Policy": deniedWasmCsp,
        "Cache-Control": "no-store",
      });
      res.end(
        `<!doctype html><html><head><meta charset="utf-8"><title>Denied Wasm CSP</title></head>` +
          `<body><div id="app"></div><script type="module" src="/v2_client.mjs"></script></body></html>`,
      );
      return;
    }
    if (p === "/v2_client.mjs") {
      res.writeHead(200, { "Content-Type": "application/javascript; charset=utf-8" });
      res.end(clientJsBuf);
      return;
    }
    if (p === "/sw.js") {
      res.writeHead(200, {
        "Content-Type": "application/javascript; charset=utf-8",
        "Service-Worker-Allowed": "/",
      });
      res.end(swJsBuf);
      return;
    }
    if (p === "/browser_e2e.js") {
      res.writeHead(200, { "Content-Type": "application/javascript; charset=utf-8" });
      res.end(browserE2eBuf);
      return;
    }
    if (p === "/selune_wasm_gc_bridge.mjs") {
      res.writeHead(200, { "Content-Type": "application/javascript; charset=utf-8" });
      res.end(glueRaw);
      return;
    }
    if (p === "/app_fast.wasm") {
      res.writeHead(200, {
        "Content-Type": "application/wasm",
        "Cache-Control": "no-store",
      });
      res.end(appFastBuf);
      return;
    }
    if (p === "/app_fast_wrong_mime.wasm") {
      res.writeHead(200, {
        "Content-Type": "application/octet-stream",
        "Cache-Control": "no-store",
      });
      res.end(appFastBuf);
      return;
    }
    if (p === "/app_baseline.wasm") {
      res.writeHead(200, {
        "Content-Type": "application/wasm",
        "Cache-Control": "no-store",
      });
      res.end(appBaseBuf);
      return;
    }
    if (p === "/app_baseline_wrong_mime.wasm") {
      res.writeHead(200, {
        "Content-Type": "application/octet-stream",
        "Cache-Control": "no-store",
      });
      res.end(appBaseBuf);
      return;
    }
    if (p === "/missing_abi_version.wasm") {
      res.writeHead(200, {
        "Content-Type": "application/wasm",
        "Cache-Control": "no-store",
      });
      res.end(missingAbiVersionWasm);
      return;
    }
    if (p === "/missing_abi_digest.wasm") {
      res.writeHead(200, {
        "Content-Type": "application/wasm",
        "Cache-Control": "no-store",
      });
      res.end(missingAbiDigestWasm);
      return;
    }
    if (p === "/wrong_abi_digest.wasm") {
      res.writeHead(200, {
        "Content-Type": "application/wasm",
        "Cache-Control": "no-store",
      });
      res.end(wrongAbiDigestWasm);
      return;
    }
    if (p === "/float_abi_version.wasm") {
      res.writeHead(200, {
        "Content-Type": "application/wasm",
        "Cache-Control": "no-store",
      });
      res.end(floatAbiVersionWasm);
      return;
    }
    if (p === "/csp/malformed.wasm") {
      res.writeHead(200, {
        "Content-Type": "application/wasm",
        "Cache-Control": "no-store",
      });
      res.end(Buffer.from("invalid-wasm-payload-from-csp-url", "utf8"));
      return;
    }
    if (p === "/csp/missing.wasm") {
      res.writeHead(404, { "Content-Type": "text/plain" });
      res.end("not found at /csp/missing.wasm");
      return;
    }

    // HTTP Suite fixtures
    if (p === "/api/json") {
      res.writeHead(200, { "Content-Type": "application/json" });
      res.end(JSON.stringify({ ok: true, n: 42 }));
      return;
    }
    if (p === "/api/text") {
      res.writeHead(200, { "Content-Type": "text/plain; charset=utf-8" });
      res.end("hello-v2-🌍");
      return;
    }
    if (p === "/api/bytes") {
      res.writeHead(200, { "Content-Type": "application/octet-stream" });
      res.end(Buffer.from([0x00, 0x01, 0x7f, 0x80, 0xff]));
      return;
    }
    if (p === "/api/status-404") {
      res.writeHead(404, { "Content-Type": "text/plain" });
      res.end("not found");
      return;
    }
    if (p === "/api/bad-json") {
      res.writeHead(200, { "Content-Type": "application/json" });
      res.end("{not valid json");
      return;
    }
    if (p === "/api/drop-conn") {
      req.socket.destroy();
      return;
    }
    if (p === "/api/slow-cancel") {
      res.writeHead(200, {
        "Content-Type": "application/octet-stream",
        "Content-Length": "65536",
      });
      res.write(Buffer.alloc(4096, 0x41));
      const t = setTimeout(() => {
        if (!res.writableEnded) res.end(Buffer.alloc(61440, 0x42));
      }, 3000);
      req.on("close", () => clearTimeout(t));
      return;
    }
    if (p === "/api/slow-deadline") {
      const t = setTimeout(() => {
        if (!res.writableEnded) {
          res.writeHead(200, { "Content-Type": "text/plain" });
          res.end("too-late");
        }
      }, 2000);
      req.on("close", () => clearTimeout(t));
      return;
    }
    if (p === "/api/retry-get") {
      stats.retryGetHits += 1;
      if (stats.retryGetHits === 1) {
        res.writeHead(503, { "Content-Type": "text/plain", "Retry-After": "0" });
        res.end("unavailable-1");
      } else if (stats.retryGetHits === 2) {
        res.writeHead(503, { "Content-Type": "text/plain" });
        res.end("unavailable-2");
      } else {
        res.writeHead(200, { "Content-Type": "text/plain" });
        res.end("recovered-attempt-3");
      }
      return;
    }
    if (p === "/api/no-retry-post") {
      stats.noRetryPostHits += 1;
      res.writeHead(503, { "Content-Type": "text/plain" });
      res.end("write-503");
      return;
    }
    if (p === "/api/redirect") {
      res.writeHead(302, { Location: "/api/text" });
      res.end();
      return;
    }
    if (p === "/api/download-progress") {
      const total = 32768;
      res.writeHead(200, {
        "Content-Type": "application/octet-stream",
        "Content-Length": String(total),
      });
      let sent = 0;
      const sendNext = () => {
        if (sent >= total) {
          res.end();
          return;
        }
        res.write(Buffer.alloc(8192, 0x5a));
        sent += 8192;
        setTimeout(sendNext, 10);
      };
      sendNext();
      return;
    }
    if (p === "/api/upload") {
      let total = 0;
      req.on("data", (c) => {
        total += c.length;
      });
      req.on("end", () => {
        res.writeHead(200, { "Content-Type": "text/plain" });
        res.end("uploaded:" + total);
      });
      return;
    }

    // QueryCache fixtures
    if (p === "/api/query/items") {
      stats.queryItemsHits += 1;
      const version = stats.queryItemsHits;
      setTimeout(() => {
        res.writeHead(200, { "Content-Type": "text/plain; charset=utf-8" });
        res.end("items-v" + version);
      }, 20);
      return;
    }
    if (p === "/api/query/mutate-fail") {
      stats.queryMutateHits += 1;
      res.writeHead(500, { "Content-Type": "text/plain" });
      res.end("mutation-rejected");
      return;
    }

    // SSE fixture (split UTF-8 + CRLF, Last-Event-ID resume, empty-ID reset, HTTP 204 stop)
    if (p === "/sse/stream") {
      const lastId = req.headers["last-event-id"] ?? null;
      const n = stats.sseRequests.length + 1;
      stats.sseRequests.push({ n, lastId });
      if (n === 1) {
        res.writeHead(200, {
          "Content-Type": "text/event-stream; charset=utf-8",
          "Cache-Control": "no-cache",
        });
        // Split 4-byte UTF-8 rocket emoji 🚀 (F0 9F 9A 80) across two chunks with CRLF!
        const c1 = Buffer.concat([
          Buffer.from("id: evt-1\r\nevent: update\r\ndata: hi-", "utf8"),
          Buffer.from([0xf0, 0x9f]),
        ]);
        const c2 = Buffer.concat([
          Buffer.from([0x9a, 0x80]),
          Buffer.from("\r\n\r\n", "utf8"),
        ]);
        res.write(c1);
        setTimeout(() => {
          res.write(c2);
          setTimeout(() => res.end(), 10);
        }, 15);
        return;
      }
      if (n === 2) {
        res.writeHead(200, {
          "Content-Type": "text/event-stream; charset=utf-8",
          "Cache-Control": "no-cache",
        });
        res.write("id: evt-2\ndata: resumed-ok\n\n");
        setTimeout(() => {
          res.write("id:\ndata: reset-id\n\n");
          setTimeout(() => res.end(), 10);
        }, 15);
        return;
      }
      // n === 3 (after empty-ID reset): return 204 No Content to terminate permanently!
      res.writeHead(204);
      res.end();
      return;
    }

    res.writeHead(404);
    res.end("unknown route");
  });

  // RFC 6455 WebSocket upgrade handler on /ws
  server1.on("upgrade", (req, socket) => {
    const urlObj = new URL(req.url, origin1);
    if (urlObj.pathname !== "/ws") {
      socket.destroy();
      return;
    }
    const key = req.headers["sec-websocket-key"];
    const accept = crypto
      .createHash("sha1")
      .update(key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11")
      .digest("base64");
    const reqProto = req.headers["sec-websocket-protocol"] || "";
    const chosen = reqProto.includes("selune.v2") ? "selune.v2" : "";
    const hdrs = [
      "HTTP/1.1 101 Switching Protocols",
      "Upgrade: websocket",
      "Connection: Upgrade",
      "Sec-WebSocket-Accept: " + accept,
    ];
    if (chosen) hdrs.push("Sec-WebSocket-Protocol: " + chosen);
    socket.write(hdrs.join("\r\n") + "\r\n\r\n");

    const epochRec = { epoch: stats.wsEpochs.length + 1, texts: [], binaries: 0, pings: 0 };
    stats.wsEpochs.push(epochRec);
    let pending = Buffer.alloc(0);

    socket.on("data", (chunk) => {
      pending = Buffer.concat([pending, chunk]);
      const { frames, rest } = wsParseFrames(pending);
      pending = rest;
      for (const f of frames) {
        if (f.opcode === 0x08) {
          socket.end(wsBuildFrame(0x08, Buffer.alloc(0)));
          return;
        }
        if (f.opcode === 0x09) {
          socket.write(wsBuildFrame(0x0a, f.payload));
          continue;
        }
        if (f.opcode === 0x01) {
          const text = f.payload.toString("utf8");
          if (text === "PING") {
            epochRec.pings += 1;
            socket.write(wsBuildFrame(0x01, Buffer.from("PONG", "utf8")));
          } else if (text === "TRIGGER_DROP") {
            epochRec.texts.push(text);
            // Abrupt unclean disconnect so client exercises reconnect!
            socket.destroy();
            return;
          } else {
            epochRec.texts.push(text);
            socket.write(wsBuildFrame(0x01, Buffer.from("echo:" + text, "utf8")));
          }
        } else if (f.opcode === 0x02) {
          epochRec.binaries += 1;
          socket.write(wsBuildFrame(0x02, f.payload));
        }
      }
    });
  });

  await new Promise((r) => server1.listen(0, "127.0.0.1", r));
  port1 = server1.address().port;
  origin1 = `http://127.0.0.1:${port1}`;
  const wsUrl = `ws://127.0.0.1:${port1}/ws`;
  const sseUrl = `${origin1}/sse/stream`;

  const playwright = await loadPlaywright();
  const browser = await playwright.chromium.launch({
    executablePath: "/usr/bin/chromium",
    headless: true,
    args: ["--no-sandbox", "--disable-gpu"],
  });

  const consoleErrors = [];
  const pageErrors = [];
  const cspViolations = [];
  let allowCspViolationOnNoWasm = false;

  const attachWatchers = (page, label) => {
    page.on("console", (m) => {
      if (m.type() === "error") {
        const txt = m.text();
        // Browser emits console error for intentional /api/status-404, /api/drop-conn, /api/redirect, /api/no-retry-post, /api/retry-get, /api/query/mutate-fail, and denied-Wasm CSP page.
        if (
          /Failed to load resource|ERR_EMPTY_RESPONSE|ERR_FAILED|Content Security Policy|status of (404|500|503)/.test(
            txt,
          )
        ) {
          return;
        }
        consoleErrors.push(`${label}: ${txt}`);
      }
    });
    page.on("pageerror", (e) => pageErrors.push(`${label}: ${e.message}`));
    page.addInitScript(() => {
      window.addEventListener("securitypolicyviolation", (ev) => {
        window.__seluneCspViolations = window.__seluneCspViolations || [];
        window.__seluneCspViolations.push({
          violatedDirective: ev.violatedDirective,
          blockedURI: ev.blockedURI,
        });
      });
    });
  };

  try {
    const context = await browser.newContext();
    const page = await context.newPage();
    attachWatchers(page, "tab1");

    await page.goto(`${origin1}/v2.html`, { waitUntil: "networkidle" });
    await page.waitForFunction(() => window.__seluneV2Ready === true, {
      timeout: 15000,
    });

    // =========================================================================
    // SUITE 1: Wasm-GC DOM Bridge (app_fast + app_baseline + CSP + fallback + 30-load bench)
    // =========================================================================
    const contract = await page.evaluate(() => window.__seluneV2.wasmContractCheck());
    assert(contract.ok, "WasmBridge contract failed: " + JSON.stringify(contract));

    const fastRes = await page.evaluate(() =>
      window.__seluneV2.runWasmPath("js-string-builtins", false),
    );
    assert(
      fastRes.stringMode === "js-string-builtins" &&
        fastRes.loadPath === "streaming" &&
        fastRes.bootStatus === 1 &&
        fastRes.mounted === 1 &&
        fastRes.text0 === "count=0" &&
        fastRes.text1 === "count=1" &&
        fastRes.text2 === "count=2" &&
        fastRes.clickCount === 2 &&
        fastRes.clickCountAfterDispose === 2 &&
        fastRes.absentRet === 0 &&
        fastRes.edgeResults.every((r) => r.match) &&
        fastRes.liveHandlesBeforeDispose > 0 &&
        fastRes.liveListenersBeforeDispose > 0 &&
        fastRes.liveHandlesAfterDispose === 0 &&
        fastRes.liveListenersAfterDispose === 0 &&
        fastRes.jsLiveHandlesAfterDispose === 0 &&
        fastRes.jsLiveListenersAfterDispose === 0 &&
        fastRes.jsDisposed === true,
      "app_fast failed: " + JSON.stringify(fastRes),
    );

    const baseRes = await page.evaluate(() =>
      window.__seluneV2.runWasmPath("chunked-utf16", false),
    );
    assert(
      baseRes.stringMode === "chunked-utf16" &&
        baseRes.loadPath === "streaming" &&
        baseRes.bootStatus === 1 &&
        baseRes.mounted === 1 &&
        baseRes.text0 === "count=0" &&
        baseRes.text1 === "count=1" &&
        baseRes.text2 === "count=2" &&
        baseRes.clickCount === 2 &&
        baseRes.clickCountAfterDispose === 2 &&
        baseRes.absentRet === 0 &&
        baseRes.edgeResults.every((r) => r.match) &&
        baseRes.liveHandlesAfterDispose === 0 &&
        baseRes.liveListenersAfterDispose === 0 &&
        baseRes.jsLiveHandlesAfterDispose === 0 &&
        baseRes.jsLiveListenersAfterDispose === 0,
      "app_baseline failed: " + JSON.stringify(baseRes),
    );

    // Wrong-MIME buffered fallback equivalence (both fast and baseline)
    const fastFallback = await page.evaluate(() =>
      window.__seluneV2.runWasmPath("js-string-builtins", true),
    );
    assert(
      fastFallback.loadPath === "buffered" &&
        fastFallback.fallbackReason === "non_wasm_mime" &&
        fastFallback.clickCount === 2 &&
        fastFallback.edgeResults.every((r) => r.match),
      "fast wrong-MIME fallback failed: " + JSON.stringify(fastFallback),
    );
    const baseFallback = await page.evaluate(() =>
      window.__seluneV2.runWasmPath("chunked-utf16", true),
    );
    assert(
      baseFallback.loadPath === "buffered" &&
        baseFallback.fallbackReason === "non_wasm_mime" &&
        baseFallback.clickCount === 2 &&
        baseFallback.edgeResults.every((r) => r.match),
      "baseline wrong-MIME fallback failed: " + JSON.stringify(baseFallback),
    );

    // ABI version & SHA-256 digest mismatches and missing mandatory exports rejected BEFORE DOM mutation (Fable M6)
    const abiCheck = await page.evaluate(async () => {
      const runCase = async (opts) => {
        document.getElementById("app").innerHTML = "untouched";
        const err = await window.__seluneV2.expectWasmError(opts);
        return { ...err, domAfter: document.getElementById("app").innerHTML };
      };
      return {
        versionMismatch: await runCase({
          fastUrl: "/app_fast.wasm",
          baselineUrl: "/app_baseline.wasm",
          forceStringMode: "js-string-builtins",
          abiVersion: 999,
        }),
        digestMismatch: await runCase({
          fastUrl: "/app_fast.wasm",
          baselineUrl: "/app_baseline.wasm",
          forceStringMode: "js-string-builtins",
          abiDigest: "0".repeat(64),
        }),
        missingVersionExport: await runCase({
          fastUrl: "/missing_abi_version.wasm",
          baselineUrl: "/missing_abi_version.wasm",
          forceStringMode: "chunked-utf16",
        }),
        missingDigestExport: await runCase({
          fastUrl: "/missing_abi_digest.wasm",
          baselineUrl: "/missing_abi_digest.wasm",
          forceStringMode: "chunked-utf16",
        }),
        digestOptionBypassAttempt: await runCase({
          fastUrl: "/wrong_abi_digest.wasm",
          baselineUrl: "/wrong_abi_digest.wasm",
          forceStringMode: "chunked-utf16",
          abiDigest: "0".repeat(64),
        }),
        nonIntegerCallerVersion: await runCase({
          fastUrl: "/app_fast.wasm",
          baselineUrl: "/app_baseline.wasm",
          forceStringMode: "js-string-builtins",
          abiVersion: 2.5,
        }),
        nullCallerVersion: await runCase({
          fastUrl: "/app_fast.wasm",
          baselineUrl: "/app_baseline.wasm",
          forceStringMode: "js-string-builtins",
          abiVersion: null,
        }),
        stringCallerVersion: await runCase({
          fastUrl: "/app_fast.wasm",
          baselineUrl: "/app_baseline.wasm",
          forceStringMode: "js-string-builtins",
          abiVersion: "2",
        }),
        nonIntegerExportVersion: await runCase({
          fastUrl: "/float_abi_version.wasm",
          baselineUrl: "/float_abi_version.wasm",
          forceStringMode: "chunked-utf16",
        }),
      };
    });
    for (const [label, res] of Object.entries(abiCheck)) {
      assert(
        res.rejected && res.code === "AbiMismatch" && res.domAfter === "untouched",
        `ABI fail-closed check (${label}) failed: ` + JSON.stringify(res),
      );
    }
    assert(
      String(abiCheck.nonIntegerCallerVersion.message || "").includes("Caller abiVersion 2.5 != host 2"),
      "nonIntegerCallerVersion must fail on caller ABI version check: " +
        JSON.stringify(abiCheck.nonIntegerCallerVersion),
    );
    assert(
      String(abiCheck.nullCallerVersion.message || "").includes("Caller abiVersion null != host 2"),
      "nullCallerVersion must fail on caller ABI version check: " +
        JSON.stringify(abiCheck.nullCallerVersion),
    );
    assert(
      String(abiCheck.stringCallerVersion.message || "").includes("Caller abiVersion 2 != host 2"),
      "stringCallerVersion must fail on caller ABI version check: " +
        JSON.stringify(abiCheck.stringCallerVersion),
    );
    assert(
      String(abiCheck.nonIntegerExportVersion.message || "").includes(
        "ABI version mismatch before start: module 2.5 != host 2",
      ),
      "nonIntegerExportVersion must fail specifically on exported ABI version 2.5 (not missing digest): " +
        JSON.stringify(abiCheck.nonIntegerExportVersion),
    );

    // Fable L10: URL/message containing "csp" MUST NOT be misclassified as CspBlocked
    const cspOvermatchCheck = await page.evaluate(async () => ({
      malformedCspUrl: await window.__seluneV2.expectWasmError({
        fastUrl: "/csp/malformed.wasm",
        baselineUrl: "/csp/malformed.wasm",
        forceStringMode: "chunked-utf16",
      }),
      missingCspUrl: await window.__seluneV2.expectWasmError({
        fastUrl: "/csp/missing.wasm",
        baselineUrl: "/csp/missing.wasm",
        forceStringMode: "chunked-utf16",
      }),
    }));
    assert(
      cspOvermatchCheck.malformedCspUrl.rejected &&
        cspOvermatchCheck.malformedCspUrl.code === "CompileError",
      "Fable L10 malformed /csp/ URL misclassified: " +
        JSON.stringify(cspOvermatchCheck.malformedCspUrl),
    );
    assert(
      cspOvermatchCheck.missingCspUrl.rejected &&
        cspOvermatchCheck.missingCspUrl.code === "HttpError",
      "Fable L10 missing /csp/ URL misclassified: " +
        JSON.stringify(cspOvermatchCheck.missingCspUrl),
    );

    // Astra H4 + Fable L1 + ABI manifest digest parity in live Chromium
    const browserHardening = await page.evaluate(() =>
      window.__seluneV2.verifyAuditHardeningInBrowser(),
    );
    assert(
      browserHardening.h4Ok &&
        browserHardening.l1Ok &&
        browserHardening.abiManifestDigest === manifestObj.abiDigestSha256,
      "Live Chromium hardening check failed: " + JSON.stringify(browserHardening),
    );

    // Strict CSP WITHOUT 'wasm-unsafe-eval' rejects with CspBlocked
    const noWasmPage = await context.newPage();
    attachWatchers(noWasmPage, "no-wasm-csp");
    allowCspViolationOnNoWasm = true;
    await noWasmPage.goto(`${origin1}/no-wasm.html`, { waitUntil: "networkidle" });
    await noWasmPage.waitForFunction(() => window.__seluneV2Ready === true, {
      timeout: 15000,
    });
    const cspDenied = await noWasmPage.evaluate(() =>
      window.__seluneV2.expectWasmError({
        fastUrl: "/app_fast.wasm",
        baselineUrl: "/app_baseline.wasm",
        forceStringMode: "js-string-builtins",
      }),
    );
    await noWasmPage.close();
    allowCspViolationOnNoWasm = false;
    assert(
      cspDenied.rejected && cspDenied.code === "CspBlocked",
      "Denied-Wasm CSP failed: " + JSON.stringify(cspDenied),
    );

    // Astra M7 (SWB2-006): real first-DOM-commit 30+30 cold-load streaming vs buffered startup
    // benchmark run separately for BOTH app_fast AND app_baseline (interleaved to eliminate drift).
    const runArtifactStartupBench = async (mode, basePath) => {
      for (let w = 0; w < 2; w++) {
        await page.evaluate(
          ([m, u]) => window.__seluneV2.benchColdLoadOnce(m, u, false),
          [mode, `${basePath}?w=s${w}`],
        );
        await page.evaluate(
          ([m, u]) => window.__seluneV2.benchColdLoadOnce(m, u, true),
          [mode, `${basePath}?w=b${w}`],
        );
      }
      const streamTimes = [];
      const bufTimes = [];
      for (let i = 0; i < 30; i++) {
        const s = await page.evaluate(
          ([m, u]) => window.__seluneV2.benchColdLoadOnce(m, u, false),
          [mode, `${basePath}?run=s${i}`],
        );
        assert(
          s.loadPath === "streaming" && s.stringMode === mode && s.committed === true,
          `Expected committed streaming run for ${mode}: ${JSON.stringify(s)}`,
        );
        streamTimes.push(s.ms);
        const b = await page.evaluate(
          ([m, u]) => window.__seluneV2.benchColdLoadOnce(m, u, true),
          [mode, `${basePath}?run=b${i}`],
        );
        assert(
          b.loadPath === "buffered" && b.stringMode === mode && b.committed === true,
          `Expected committed buffered run for ${mode}: ${JSON.stringify(b)}`,
        );
        bufTimes.push(b.ms);
      }
      streamTimes.sort((a, b) => a - b);
      bufTimes.sort((a, b) => a - b);
      const streamMed = percentile(streamTimes, 50);
      const streamP95 = percentile(streamTimes, 95);
      const bufMed = percentile(bufTimes, 50);
      const bufP95 = percentile(bufTimes, 95);
      const medRatio = bufMed > 0 ? streamMed / bufMed : 1;
      const p95Ratio = bufP95 > 0 ? streamP95 / bufP95 : 1;
      return {
        stringMode: mode,
        coldLoadsPerMode: 30,
        streamingMedianMs: Number(streamMed.toFixed(3)),
        bufferedMedianMs: Number(bufMed.toFixed(3)),
        medianRatioPct: Number((medRatio * 100).toFixed(1)),
        streamingP95Ms: Number(streamP95.toFixed(3)),
        bufferedP95Ms: Number(bufP95.toFixed(3)),
        p95RatioPct: Number((p95Ratio * 100).toFixed(1)),
        medRatio,
        p95Ratio,
      };
    };

    const fastBench = await runArtifactStartupBench(
      "js-string-builtins",
      "/app_fast.wasm",
    );
    const baselineBench = await runArtifactStartupBench(
      "chunked-utf16",
      "/app_baseline.wasm",
    );

    // Verify 0 CSP violations on strict /v2.html page so far
    const v2CspViolations1 = await page.evaluate(
      () => (window.__seluneCspViolations || []).length,
    );
    assert(v2CspViolations1 === 0, "Unexpected CSP violations on /v2.html");

    // =========================================================================
    // SUITE 2: Live Typed HTTP (SWB2-007..011)
    // =========================================================================
    const httpRes = await page.evaluate(
      ([o1, o2]) => window.__seluneV2.runHttpSuite(o1, o2),
      [origin1, origin2],
    );
    assert(
      httpRes.ok &&
        stats.retryGetHits === 3 &&
        stats.noRetryPostHits === 1 &&
        stats.corsHits === 0,
      "HTTP suite failed: " +
        JSON.stringify({ httpRes, retryGetHits: stats.retryGetHits, noRetryPostHits: stats.noRetryPostHits, corsHits: stats.corsHits }),
    );

    // =========================================================================
    // SUITE 3: Live WebSocket (SWB2-012..013)
    // =========================================================================
    const wsRes = await page.evaluate(
      ([o1, u]) => window.__seluneV2.runWsSuite(o1, u),
      [origin1, wsUrl],
    );
    assert(
      wsRes.ok &&
        stats.wsEpochs.length === 2 &&
        stats.wsEpochs[1].texts.length === 1 &&
        stats.wsEpochs[1].texts[0] === "after-reconnect",
      "WS suite failed: " + JSON.stringify({ wsRes, wsEpochs: stats.wsEpochs }),
    );

    // =========================================================================
    // SUITE 4: Live Fetch SSE (SWB2-014)
    // =========================================================================
    const sseRes = await page.evaluate(
      ([o1, u]) => window.__seluneV2.runSseSuite(o1, u),
      [origin1, sseUrl],
    );
    assert(
      sseRes.ok &&
        stats.sseRequests.length === 3 &&
        stats.sseRequests[0].lastId === null &&
        stats.sseRequests[1].lastId === "evt-1" &&
        stats.sseRequests[2].lastId === null,
      "SSE suite failed: " + JSON.stringify({ sseRes, sseRequests: stats.sseRequests }),
    );

    // =========================================================================
    // SUITE 5: Live Pure-TEA QueryCache over HTTP (SWB2-016..023)
    // =========================================================================
    const queryRes = await page.evaluate(
      (o1) => window.__seluneV2.runQuerySuite(o1),
      origin1,
    );
    assert(
      queryRes.ok && stats.queryItemsHits === 4 && stats.queryMutateHits === 1,
      "QueryCache suite failed: " +
        JSON.stringify({ queryRes, items: stats.queryItemsHits, mut: stats.queryMutateHits }),
    );

    // =========================================================================
    // SUITE 6: Live Transactional IndexedDB Core (SWB2-024..026, 029)
    // =========================================================================
    const idbCoreRes = await page.evaluate(() =>
      window.__seluneV2.runIdbCoreSuite("selune_v2_core_db"),
    );
    assert(idbCoreRes.ok, "IDB core suite failed: " + JSON.stringify(idbCoreRes));

    // =========================================================================
    // SUITE 7: Live Two-Tab IndexedDB (versionchange, blocked+cancel, BC, reconcile, Web Locks)
    // =========================================================================
    const tab2 = await context.newPage();
    attachWatchers(tab2, "tab2");
    await tab2.goto(`${origin1}/v2.html`, { waitUntil: "networkidle" });
    await tab2.waitForFunction(() => window.__seluneV2Ready === true, {
      timeout: 15000,
    });

    // 7A: versionchange across two tabs
    const t1v1 = await page.evaluate(() =>
      window.__seluneV2.idbTabOpen("selune_v2_twotab_db", 1, "tab-A"),
    );
    assert(t1v1.ok && t1v1.version === 1, "Tab1 v1 open failed");
    const t2v2 = await tab2.evaluate(() =>
      window.__seluneV2.idbTabOpen("selune_v2_twotab_db", 2, "tab-B"),
    );
    assert(t2v2.ok && t2v2.version === 2, "Tab2 v2 upgrade failed");
    const t1PollVc = await page.evaluate(() => window.__seluneV2.idbTabPoll());
    assert(
      t1PollVc.versionchange_seen === true && t1PollVc.is_open === false,
      "Tab1 did not observe versionchange & close: " + JSON.stringify(t1PollVc),
    );

    // 7B: blocked + AbortHandle cancel
    await page.evaluate(() => window.__seluneV2.holdRawIdbV1("selune_v2_blocked_db"));
    const blockedRes = await tab2.evaluate(() =>
      window.__seluneV2.idbOpenBlockedAndCancel("selune_v2_blocked_db", 2),
    );
    const rawVcFired = await page.evaluate(() => window.__seluneV2.releaseRawIdb());
    assert(
      blockedRes.ok && blockedRes.blocked_seen && blockedRes.cancelled_ok && rawVcFired,
      "Blocked+cancel failed: " + JSON.stringify({ blockedRes, rawVcFired }),
    );

    // 7C: BroadcastChannel live notice + dropped-notice durable reconciliation
    const t1v2 = await page.evaluate(() =>
      window.__seluneV2.idbTabOpen("selune_v2_twotab_db", 2, "tab-A"),
    );
    assert(t1v2.ok, "Tab1 reopen v2 failed");
    await page.evaluate(() => window.__seluneV2.idbTabSubscribe());
    const w1 = await tab2.evaluate(() =>
      window.__seluneV2.idbTabWrite("msg1", "hello-from-B"),
    );
    assert(w1.ok, "Tab2 write 1 failed");
    await page.waitForFunction(
      () => window.__seluneV2.idbTabPoll().notices.length >= 1,
      { timeout: 5000 },
    );
    const pollNotice = await page.evaluate(() => window.__seluneV2.idbTabPoll());
    assert(
      pollNotice.notices.length >= 1 && pollNotice.notices[0].startsWith("tab-B:"),
      "Tab1 BC notice missing: " + JSON.stringify(pollNotice),
    );

    // Unsubscribe to simulate dropped BroadcastChannel notice, then write in Tab B & reconcile in Tab A.
    await page.evaluate(() => window.__seluneV2.idbTabUnsubscribe());
    const w2 = await tab2.evaluate(() =>
      window.__seluneV2.idbTabWrite("msg2", "dropped-notice-write"),
    );
    assert(w2.ok && w2.revision > w1.revision, "Tab2 write 2 failed");
    const recRes = await page.evaluate(() => window.__seluneV2.idbTabReconcile());
    assert(
      recRes.ok &&
        recRes.changed === true &&
        recRes.cur_rev === w2.revision &&
        recRes.lost_storage === false,
      "Durable reconcile failed: " + JSON.stringify(recRes),
    );

    // 7D: Web Locks exclusive mutual exclusion across Tab A and Tab B
    const [lockA, lockB] = await Promise.all([
      page.evaluate(() =>
        window.__seluneV2.idbHoldExclusiveLock("selune-v2-e2e-lock", 150),
      ),
      (async () => {
        await new Promise((r) => setTimeout(r, 30));
        return tab2.evaluate(() =>
          window.__seluneV2.idbHoldExclusiveLock("selune-v2-e2e-lock", 50),
        );
      })(),
    ]);
    assert(
      lockA.ok && lockB.ok && lockB.acquiredAt >= lockA.releasedAt - 2,
      "Web Locks overlap detected: " + JSON.stringify({ lockA, lockB }),
    );
    await page.evaluate(() => window.__seluneV2.idbTabClose());
    await tab2.evaluate(() => window.__seluneV2.idbTabClose());
    await tab2.close();

    // =========================================================================
    // SUITE 8: Offline Full-Page Reload 8 MiB Blob + 8 MiB Uint8Array (SWB2-027)
    // =========================================================================
    const swOk = await page.evaluate(() => window.__seluneV2.registerOfflineSw());
    assert(swOk === true, "ServiceWorker registration failed");

    const binWrite = await page.evaluate(() =>
      window.__seluneV2.runIdbBinaryWrite8MiB("selune_v2_offline_8mib_db"),
    );
    assert(
      binWrite.ok &&
        binWrite.blob_len === 8388608 &&
        binWrite.u8_len === 8388608 &&
        binWrite.blob_sha256.length === 64 &&
        binWrite.u8_sha256.length === 64,
      "8 MiB write failed: " + JSON.stringify(binWrite),
    );

    // Go genuinely OFFLINE and perform a FULL PAGE RELOAD served solely from SW cache!
    stats.inOfflineWindow = true;
    await context.setOffline(true);
    await page.reload({ waitUntil: "load" });
    await page.waitForFunction(() => window.__seluneV2Ready === true, {
      timeout: 15000,
    });
    const isOfflineInPage = await page.evaluate(() => navigator.onLine === false);
    const binVerify = await page.evaluate(
      ([bSha, uSha]) =>
        window.__seluneV2.runIdbBinaryVerify8MiB(
          "selune_v2_offline_8mib_db",
          bSha,
          uSha,
        ),
      [binWrite.blob_sha256, binWrite.u8_sha256],
    );
    await context.setOffline(false);
    stats.inOfflineWindow = false;
    assert(
      isOfflineInPage &&
        stats.offlineWindowHits === 0 &&
        binVerify.ok &&
        binVerify.blob_ok &&
        binVerify.blob_len === 8388608 &&
        binVerify.u8_ok &&
        binVerify.u8_len === 8388608,
      "8 MiB offline reload verify failed: " +
        JSON.stringify({
          isOfflineInPage,
          offlineWindowHits: stats.offlineWindowHits,
          binVerify,
        }),
    );

    // =========================================================================
    // SUITE 9: Untouched v1 browser_e2e/main.mbt Full 12/12 Strict-CSP Two-Tab Regression
    // =========================================================================
    const v1p1 = await context.newPage();
    const v1p2 = await context.newPage();
    attachWatchers(v1p1, "v1-tab1");
    attachWatchers(v1p2, "v1-tab2");
    await v1p1.goto(`${origin1}/v1.html`, { waitUntil: "networkidle" });
    await v1p1.waitForFunction(() => window.__seluneV2Ready === true, { timeout: 15000 });
    await v1p2.goto(`${origin1}/v1.html`, { waitUntil: "networkidle" });
    await v1p2.waitForFunction(() => window.__seluneV2Ready === true, { timeout: 15000 });

    const v1Suites = await v1p1.evaluate(async () => {
      const j = window.__seluneV2.e2e;
      const parse = (s) => { try { return JSON.parse(s); } catch { return { raw: s }; } };
      const out = {};
      out.boot = parse(j.boot_demo());
      out.telemetry = parse(j.get_demo_telemetry());
      out.ime = parse(j.trigger_ime_model_update("hello-v2-reg"));
      out.dialog = parse(j.trigger_open_dialog());
      out.ssr_safety = parse(j.run_ssr_safety_check());
      const ssrInput = document.getElementById("ssr-input");
      if (ssrInput) ssrInput.value = "typed-before-hydrate";
      out.hydrate = parse(j.run_hydrate_demo());
      out.router = parse(j.get_router_state());
      out.tabs = parse(j.get_tabs_state());
      out.menu = parse(j.get_menu_state());
      out.focus_act = parse(j.trigger_focus_trap_activate());
      out.focus_tab = parse(j.trigger_focus_trap_tab(false));
      out.focus_deact = parse(j.trigger_focus_trap_deactivate());
      out.hardening = parse(j.run_audit_hardening_check());
      j.start_storage_check();
      let st = "";
      for (let i = 0; i < 60; i++) {
        st = j.poll_storage_result();
        if (st && st !== "pending") break;
        await new Promise((r) => setTimeout(r, 50));
      }
      out.storage = parse(st);
      return out;
    });

    const v1TwoTab = await (async () => {
      const ns = "v1_reg_twotab_" + Date.now();
      await v1p1.evaluate((n) => window.__seluneV2.e2e.tab_storage_init(n), ns);
      await v1p2.evaluate((n) => window.__seluneV2.e2e.tab_storage_init(n), ns);
      const waitPoll = async (p) => {
        for (let i = 0; i < 60; i++) {
          const r = await p.evaluate(() => window.__seluneV2.e2e.tab_storage_poll());
          if (r && r !== "pending") return JSON.parse(r);
          await new Promise((res) => setTimeout(res, 50));
        }
        return { timeout: true };
      };
      await v1p1.evaluate(() => window.__seluneV2.e2e.tab_storage_write_start("slot1", 0, "tab1-v1"));
      const w1 = await waitPoll(v1p1);
      await v1p2.evaluate(() => window.__seluneV2.e2e.tab_storage_write_start("slot1", 0, "tab2-stale"));
      const w2Stale = await waitPoll(v1p2);
      await v1p2.evaluate(() => window.__seluneV2.e2e.tab_storage_write_start("slot1", 1, "tab2-v2"));
      const w2Ok = await waitPoll(v1p2);
      await v1p1.evaluate(() => window.__seluneV2.e2e.tab_storage_read_start("slot1"));
      const r1 = await waitPoll(v1p1);
      return { w1, w2Stale, w2Ok, r1 };
    })();

    const v1Csp1 = await v1p1.evaluate(() => (window.__seluneCspViolations || []).length);
    const v1Csp2 = await v1p2.evaluate(() => (window.__seluneCspViolations || []).length);
    await v1p1.close();
    await v1p2.close();
    if (v1Csp1 > 0) cspViolations.push(`v1-tab1: ${v1Csp1}`);
    if (v1Csp2 > 0) cspViolations.push(`v1-tab2: ${v1Csp2}`);

    const v1Checks = {
      boot: v1Suites.boot?.ok === true,
      telemetry: v1Suites.telemetry?.ok !== false && !!v1Suites.telemetry,
      ime: v1Suites.ime?.ok !== false && !!v1Suites.ime,
      dialog: v1Suites.dialog?.ok !== false && !!v1Suites.dialog,
      ssr_safety:
        v1Suites.ssr_safety?.rej_script === true &&
        v1Suites.ssr_safety?.rej_onclick === true &&
        v1Suites.ssr_safety?.rej_js_url === true &&
        v1Suites.ssr_safety?.rej_srcdoc_all === true &&
        v1Suites.ssr_safety?.handle_non_reuse_ok === true &&
        v1Suites.ssr_safety?.safe_html_ok === true &&
        v1Suites.ssr_safety?.nonce_payload_ok === true,
      hydrate: v1Suites.hydrate?.ok === true,
      router: v1Suites.router?.ok !== false && !!v1Suites.router,
      tabs_menu: v1Suites.tabs?.ok !== false && v1Suites.menu?.ok !== false,
      focus_trap:
        v1Suites.focus_act?.ok !== false &&
        v1Suites.focus_tab?.ok !== false &&
        v1Suites.focus_deact?.ok !== false,
      storage:
        v1Suites.storage?.initial_absent === true &&
        v1Suites.storage?.web_locks === true &&
        v1Suites.storage?.empty_committed === true &&
        v1Suites.storage?.read_empty_ok === true &&
        v1Suites.storage?.v2_committed === true &&
        v1Suites.storage?.read_v2_ok === true &&
        v1Suites.storage?.conflict_ok === true &&
        v1Suites.storage?.corrupted === true &&
        v1Suites.storage?.checksum_fallback_ok === true,
      hardening: v1Suites.hardening?.ok === true,
      two_tab_cas:
        v1TwoTab.w1?.outcome === "Committed" &&
        v1TwoTab.w1?.rev === 1 &&
        v1TwoTab.w2Stale?.outcome === "Conflict" &&
        v1TwoTab.w2Ok?.outcome === "Committed" &&
        v1TwoTab.w2Ok?.rev === 2 &&
        v1TwoTab.r1?.status === "Found" &&
        v1TwoTab.r1?.value === "tab2-v2",
    };
    const v1PassedCount = Object.values(v1Checks).filter(Boolean).length;
    assert(
      v1PassedCount === 12,
      "v1 12-suite regression failed: " + JSON.stringify({ v1Checks, v1Suites, v1TwoTab }),
    );

    const finalCspCount = await page.evaluate(
      () => (window.__seluneCspViolations || []).length,
    );
    if (finalCspCount > 0) cspViolations.push(`tab1: ${finalCspCount}`);
    assert(
      consoleErrors.length === 0 &&
        pageErrors.length === 0 &&
        cspViolations.length === 0,
      "Browser runtime errors detected: " +
        JSON.stringify({ consoleErrors, pageErrors, cspViolations }),
    );

    const summary = {
      ok: true,
      chromiumVersion: browser.version(),
      suitesPassed: 9,
      suitesTotal: 9,
      consoleErrors: 0,
      pageErrors: 0,
      cspViolations: 0,
      wasmBridge: {
        glueRawBytes: glueRaw.length,
        glueBrotliBytes: glueBrotli.length,
        glueLimitBytes: 16384,
        abiManifestDigestSha256: manifestObj.abiDigestSha256,
        appFastBytes: appFastBuf.length,
        appBaselineBytes: appBaseBuf.length,
        utf16EdgeCasesPassed: fastRes.edgeResults.length,
        abiMismatchRejectedBeforeDom: true,
        abiDigestMismatchRejectedBeforeDom: true,
        missingMandatoryExportsRejectedBeforeDom: true,
        cspOvermatchGuardOk: true,
        retainedSlotOwnershipOk: browserHardening.h4Ok,
        disposeTimerCleanupOk: browserHardening.l1Ok,
        deniedWasmCspCode: cspDenied.code,
        wrongMimeBufferedFallbackOk: true,
        firstDomCommitVerified: true,
        appFastBench: {
          coldLoadsPerMode: fastBench.coldLoadsPerMode,
          streamingMedianMs: fastBench.streamingMedianMs,
          bufferedMedianMs: fastBench.bufferedMedianMs,
          medianRatioPct: fastBench.medianRatioPct,
          streamingP95Ms: fastBench.streamingP95Ms,
          bufferedP95Ms: fastBench.bufferedP95Ms,
          p95RatioPct: fastBench.p95RatioPct,
        },
        appBaselineBench: {
          coldLoadsPerMode: baselineBench.coldLoadsPerMode,
          streamingMedianMs: baselineBench.streamingMedianMs,
          bufferedMedianMs: baselineBench.bufferedMedianMs,
          medianRatioPct: baselineBench.medianRatioPct,
          streamingP95Ms: baselineBench.streamingP95Ms,
          bufferedP95Ms: baselineBench.bufferedP95Ms,
          p95RatioPct: baselineBench.p95RatioPct,
        },
      },
      networking: {
        httpChecksPassed: Object.keys(httpRes).filter((k) => httpRes[k] === true).length,
        retryGetAttempts: stats.retryGetHits,
        nonReplayablePostHits: stats.noRetryPostHits,
        wsEpochs: stats.wsEpochs.length,
        sseRequests: stats.sseRequests.length,
      },
      queryCache: {
        dedupFlights: queryRes.dedup_flights,
        focusCoalescedFlights: queryRes.focus_coalesced_flights,
        totalServerItemHits: stats.queryItemsHits,
        optimisticRollbackOk: queryRes.rollback_ok,
        evictionOk: queryRes.eviction_ok,
      },
      indexedDb: {
        coreOk: idbCoreRes.ok,
        twoTabVersionChangeOk: true,
        twoTabBlockedCancelOk: true,
        broadcastNoticeOk: true,
        droppedNoticeReconcileOk: true,
        webLocksExclusiveOk: true,
        offlineReloadZeroNetworkHits: stats.offlineWindowHits === 0,
        offlineBlobBytes: binVerify.blob_len,
        offlineBlobSha256: binVerify.blob_sha256,
        offlineUint8ArrayBytes: binVerify.u8_len,
        offlineUint8ArraySha256: binVerify.u8_sha256,
      },
      v1RegressionSuitesPassed: v1PassedCount,
      v1RegressionSuitesTotal: 12,
    };

    console.log(JSON.stringify(summary, null, 2));
    assert(
      fastBench.medRatio <= 1.1 && fastBench.p95Ratio <= 1.1,
      `app_fast streaming first-DOM-commit ratio exceeded 110%: med=${fastBench.medianRatioPct}% p95=${fastBench.p95RatioPct}%`,
    );
    assert(
      baselineBench.medRatio <= 1.1 && baselineBench.p95Ratio <= 1.1,
      `app_baseline streaming first-DOM-commit ratio exceeded 110%: med=${baselineBench.medianRatioPct}% p95=${baselineBench.p95RatioPct}%`,
    );
  } finally {
    await browser.close();
    server1.close();
    server2.close();
  }
}

main().catch((err) => {
  console.error("V2 E2E FAILED:", err && err.stack ? err.stack : err);
  process.exit(1);
});
