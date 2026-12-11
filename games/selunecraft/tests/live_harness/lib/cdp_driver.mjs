#!/usr/bin/env node
/**
 * Zero-extra-dependency Node 22+ raw Chromium DevTools Protocol (CDP) driver.
 *
 * Uses built-in `WebSocket` and `node:child_process` to launch `/usr/bin/chromium`
 * in a clean temporary user profile that is deleted on `close()`.
 *
 * Supports:
 * - Headless CI mode (`--headless=new --use-gl=angle --use-angle=swiftshader`)
 * - Headed Wayland GPU mode (`--ozone-platform=wayland`)
 * - Strict autoplay policy (`--autoplay-policy=document-user-activation-required`)
 * - `Browser.getVersion()`, executing binary SHA-256 verification
 * - `Fetch.enable` request/response interception (async delay/fulfill/fail/continue)
 * - Trusted `Input.dispatchMouseEvent` and `Input.dispatchKeyEvent` (with repeat)
 * - `Runtime.evaluate` in main document and same-origin child iframes
 * - Console/pageerror/HTTP/CSP violation collectors
 * - `PerformanceObserver` for `long-animation-frame` with `longtask` fallback + rAF pacing
 */

import { spawn } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { HARNESS_HOOKS_INIT_SCRIPT } from "./harness_hooks.mjs";

export const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

const KEY_DEFS = Object.freeze({
  KeyW: { key: "w", code: "KeyW", keyCode: 87, text: "w" },
  KeyA: { key: "a", code: "KeyA", keyCode: 65, text: "a" },
  KeyS: { key: "s", code: "KeyS", keyCode: 83, text: "s" },
  KeyD: { key: "d", code: "KeyD", keyCode: 68, text: "d" },
  KeyE: { key: "e", code: "KeyE", keyCode: 69, text: "e" },
  KeyT: { key: "t", code: "KeyT", keyCode: 84, text: "t" },
  KeyU: { key: "u", code: "KeyU", keyCode: 85, text: "u" },
  KeyM: { key: "m", code: "KeyM", keyCode: 77, text: "m" },
  KeyI: { key: "i", code: "KeyI", keyCode: 73, text: "i" },
  KeyJ: { key: "j", code: "KeyJ", keyCode: 74, text: "j" },
  KeyK: { key: "k", code: "KeyK", keyCode: 75, text: "k" },
  KeyL: { key: "l", code: "KeyL", keyCode: 76, text: "l" },
  KeyF: { key: "f", code: "KeyF", keyCode: 70, text: "f" },
  KeyB: { key: "b", code: "KeyB", keyCode: 66, text: "b" },
  KeyQ: { key: "q", code: "KeyQ", keyCode: 81, text: "q" },
  KeyR: { key: "r", code: "KeyR", keyCode: 82, text: "r" },
  KeyP: { key: "p", code: "KeyP", keyCode: 80, text: "p" },
  Space: { key: " ", code: "Space", keyCode: 32, text: " " },
  Escape: { key: "Escape", code: "Escape", keyCode: 27, text: "" },
  Enter: { key: "Enter", code: "Enter", keyCode: 13, text: "\r" },
  Tab: { key: "Tab", code: "Tab", keyCode: 9, text: "" },
  ShiftLeft: { key: "Shift", code: "ShiftLeft", keyCode: 16, text: "" },
  ControlLeft: { key: "Control", code: "ControlLeft", keyCode: 17, text: "" },
  ArrowUp: { key: "ArrowUp", code: "ArrowUp", keyCode: 38, text: "" },
  ArrowDown: { key: "ArrowDown", code: "ArrowDown", keyCode: 40, text: "" },
  ArrowLeft: { key: "ArrowLeft", code: "ArrowLeft", keyCode: 37, text: "" },
  ArrowRight: { key: "ArrowRight", code: "ArrowRight", keyCode: 39, text: "" },
  Digit1: { key: "1", code: "Digit1", keyCode: 49, text: "1" },
  Digit2: { key: "2", code: "Digit2", keyCode: 50, text: "2" },
  Digit3: { key: "3", code: "Digit3", keyCode: 51, text: "3" },
  Digit4: { key: "4", code: "Digit4", keyCode: 52, text: "4" },
  Digit5: { key: "5", code: "Digit5", keyCode: 53, text: "5" },
  Digit6: { key: "6", code: "Digit6", keyCode: 54, text: "6" },
  Digit7: { key: "7", code: "Digit7", keyCode: 55, text: "7" },
  Digit8: { key: "8", code: "Digit8", keyCode: 56, text: "8" },
  Digit9: { key: "9", code: "Digit9", keyCode: 57, text: "9" },
});

function resolveKeyDef(code, overrides = {}) {
  const base = KEY_DEFS[code] || {
    key: overrides.key || code,
    code,
    keyCode: overrides.keyCode || 0,
    text: overrides.text ?? "",
  };
  return {
    key: overrides.key ?? base.key,
    code: overrides.code ?? base.code,
    windowsVirtualKeyCode: overrides.keyCode ?? base.keyCode,
    nativeVirtualKeyCode: overrides.keyCode ?? base.keyCode,
    text: overrides.text ?? base.text,
  };
}

export function findChromiumBinary(explicitBin = null) {
  const candidates = [];
  if (explicitBin) candidates.push(explicitBin);
  if (process.env.CHROMIUM_BIN) candidates.push(process.env.CHROMIUM_BIN);
  if (process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH) {
    candidates.push(process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH);
  }
  candidates.push(
    "/usr/bin/chromium",
    "/usr/lib/chromium/chromium",
    "/usr/bin/chromium-browser",
    "/usr/bin/google-chrome",
  );
  for (const p of candidates) {
    if (p && fs.existsSync(p)) return p;
  }
  throw new Error(`No Chromium binary found (checked: ${candidates.join(", ")})`);
}

export function sha256File(filePath) {
  const hash = crypto.createHash("sha256");
  const fd = fs.openSync(filePath, "r");
  try {
    const buf = Buffer.allocUnsafe(1024 * 1024);
    let bytesRead;
    while ((bytesRead = fs.readSync(fd, buf, 0, buf.length, null)) > 0) {
      hash.update(buf.subarray(0, bytesRead));
    }
  } finally {
    fs.closeSync(fd);
  }
  return hash.digest("hex");
}

function chooseProfileBaseDir() {
  const candidates = [
    process.env.SELUNECRAFT_TMP_DIR,
    process.env.TMPDIR,
    "/mnt/ai-scratch",
    os.tmpdir(),
  ].filter(Boolean);
  for (const dir of candidates) {
    try {
      if (fs.existsSync(dir)) {
        fs.accessSync(dir, fs.constants.W_OK | fs.constants.R_OK);
        return dir;
      }
    } catch {
      // fall through
    }
  }
  return os.tmpdir();
}

function safeRemoveTempProfile(profileDir, expectedBase) {
  if (!profileDir || !expectedBase) return;
  const resolvedProfile = path.resolve(profileDir);
  const resolvedBase = path.resolve(expectedBase);
  const baseName = path.basename(resolvedProfile);
  if (!resolvedProfile.startsWith(resolvedBase + path.sep)) return;
  if (!baseName.startsWith("sc-cdp-profile-")) return;
  try {
    fs.rmSync(resolvedProfile, { recursive: true, force: true });
  } catch {
    // best-effort cleanup
  }
}

const OBSERVER_INIT_SCRIPT = `(() => {
  if (window.__SC_HARNESS_INSTALLED__) return;
  window.__SC_HARNESS_INSTALLED__ = true;

  // 1. CSP violation collector
  const cspList = [];
  window.__SC_HARNESS_CSP__ = cspList;
  document.addEventListener("securitypolicyviolation", (e) => {
    cspList.push({
      ts: performance.now(),
      violatedDirective: e.violatedDirective || "",
      effectiveDirective: e.effectiveDirective || "",
      blockedURI: e.blockedURI || "",
      sourceFile: e.sourceFile || "",
      lineNumber: e.lineNumber || 0,
      columnNumber: e.columnNumber || 0,
      sample: (e.sample || "").slice(0, 120),
    });
  });

  // 2. PerformanceObserver for long-animation-frame with longtask fallback
  const loafState = {
    observerType: "none",
    entries: [],
    maxDurationMs: 0,
    maxBlockingDurationMs: 0,
    over50MsCount: 0,
  };
  window.__SC_HARNESS_LOAF__ = loafState;
  try {
    const supported = typeof PerformanceObserver === "function" && Array.isArray(PerformanceObserver.supportedEntryTypes)
      ? PerformanceObserver.supportedEntryTypes
      : [];
    const targetType = supported.includes("long-animation-frame")
      ? "long-animation-frame"
      : (supported.includes("longtask") ? "longtask" : null);
    if (targetType) {
      loafState.observerType = targetType;
      const obs = new PerformanceObserver((list) => {
        for (const entry of list.getEntries()) {
          const dur = Number(entry.duration || 0);
          const blk = Number(entry.blockingDuration ?? Math.max(0, dur - 50));
          if (dur > loafState.maxDurationMs) loafState.maxDurationMs = dur;
          if (blk > loafState.maxBlockingDurationMs) loafState.maxBlockingDurationMs = blk;
          if (dur > 50) loafState.over50MsCount++;
          if (loafState.entries.length < 1500) {
            const scripts = Array.isArray(entry.scripts)
              ? entry.scripts.slice(0, 4).map((s) => ({
                  invoker: s.invoker || "",
                  sourceURL: s.sourceURL || "",
                  duration: Number(s.duration || 0),
                }))
              : [];
            loafState.entries.push({
              startTime: Number(entry.startTime || 0),
              duration: dur,
              blockingDuration: blk,
              firstUIEventTimestamp: Number(entry.firstUIEventTimestamp || 0),
              scripts,
            });
          }
        }
      });
      obs.observe({ type: targetType, buffered: true });
    }
  } catch {
    loafState.observerType = "error";
  }

  // 3. rAF frame pacing and per-frame input/camera sampler
  const rafState = {
    running: false,
    recording: false,
    lastTs: 0,
    intervals: [],
    cameraSamples: [],
    maxSaveDomMs: 0,
    maxAutosaveSliceMs: 0,
    maxAutosaveSlicePerfMs: 0,
    maxFrameDomMs: 0,
    maxFrameDomPerfMs: 0,
    maxCombinedSaveDomMs: 0,
    maxCombinedSaveDomPerfMs: 0,
    autosaveSliceCount: 0,
    autosaveCommitCount: 0,
    lastAutosaveDirtyChunks: 0,
    lastAutosaveCleanChunksSkipped: 0,
    syntheticDomFallbackUsed: false,
    start() {
      this.recording = true;
      this.lastTs = 0;
      this.intervals.length = 0;
      this.cameraSamples.length = 0;
      this.maxSaveDomMs = 0;
      this.maxAutosaveSliceMs = 0;
      this.maxAutosaveSlicePerfMs = 0;
      this.maxFrameDomMs = 0;
      this.maxFrameDomPerfMs = 0;
      this.maxCombinedSaveDomMs = 0;
      this.maxCombinedSaveDomPerfMs = 0;
      this.autosaveSliceCount = 0;
      this.autosaveCommitCount = 0;
      this.lastAutosaveDirtyChunks = 0;
      this.lastAutosaveCleanChunksSkipped = 0;
      this.syntheticDomFallbackUsed = false;
    },
    stop() {
      this.recording = false;
    },
    getStats() {
      const arr = this.intervals.slice().sort((a, b) => a - b);
      const n = arr.length;
      const pct = (p) => (n === 0 ? 0 : arr[Math.min(n - 1, Math.floor((p / 100) * (n - 1)))]);
      let over33 = 0;
      let over50 = 0;
      let over80 = 0;
      for (const v of arr) {
        if (v > 33.3) over33++;
        if (v > 50) over50++;
        if (v > 80) over80++;
      }
      const effectiveSaveDomMs = Math.max(this.maxSaveDomMs, this.maxCombinedSaveDomMs, this.maxAutosaveSliceMs, this.maxFrameDomMs);
      return {
        count: n,
        p50Ms: Number(pct(50).toFixed(3)),
        p95Ms: Number(pct(95).toFixed(3)),
        p99Ms: Number(pct(99).toFixed(3)),
        maxMs: n === 0 ? 0 : Number(arr[n - 1].toFixed(3)),
        over33_3MsCount: over33,
        over33_3MsPct: n === 0 ? 0 : Number(((over33 / n) * 100).toFixed(3)),
        over50MsCount: over50,
        over80MsCount: over80,
        maxSaveDomMs: Number(effectiveSaveDomMs.toFixed(3)),
        maxAutosaveSliceMs: Number(this.maxAutosaveSliceMs.toFixed(3)),
        maxAutosaveSlicePerfMs: Number(this.maxAutosaveSlicePerfMs.toFixed(1)),
        maxFrameDomMs: Number(this.maxFrameDomMs.toFixed(3)),
        maxFrameDomPerfMs: Number(this.maxFrameDomPerfMs.toFixed(1)),
        maxCombinedSaveDomMs: Number(this.maxCombinedSaveDomMs.toFixed(3)),
        maxCombinedSaveDomPerfMs: Number(this.maxCombinedSaveDomPerfMs.toFixed(1)),
        autosaveSliceCount: this.autosaveSliceCount,
        autosaveCommitCount: this.autosaveCommitCount,
        lastAutosaveDirtyChunks: this.lastAutosaveDirtyChunks,
        lastAutosaveCleanChunksSkipped: this.lastAutosaveCleanChunksSkipped,
        syntheticDomFallbackUsed: Boolean(this.syntheticDomFallbackUsed),
      };
    },
  };
  window.__SC_HARNESS_RAF__ = rafState;
  const rafTick = (ts) => {
    if (rafState.recording) {
      if (rafState.lastTs > 0) {
        const dt = ts - rafState.lastTs;
        if (rafState.intervals.length < 10000) rafState.intervals.push(dt);
      }
      rafState.lastTs = ts;
      try {
        const inp = typeof window.__selunecraftInputDebug === "function" ? window.__selunecraftInputDebug() : null;
        if (inp) {
          if (typeof inp.lastSaveMs === "number" && inp.lastSaveMs > rafState.maxSaveDomMs) {
            rafState.maxSaveDomMs = inp.lastSaveMs;
          }
          if (typeof inp.maxAutosaveSliceMs === "number" && inp.maxAutosaveSliceMs > rafState.maxAutosaveSliceMs) {
            rafState.maxAutosaveSliceMs = inp.maxAutosaveSliceMs;
            if (typeof inp.maxAutosaveSlicePerfMs === "number") rafState.maxAutosaveSlicePerfMs = inp.maxAutosaveSlicePerfMs;
          }
          if (typeof inp.maxFrameDomMs === "number" && inp.maxFrameDomMs > rafState.maxFrameDomMs) {
            rafState.maxFrameDomMs = inp.maxFrameDomMs;
            if (typeof inp.maxFrameDomPerfMs === "number") rafState.maxFrameDomPerfMs = inp.maxFrameDomPerfMs;
          }
          if (typeof inp.maxCombinedSaveDomMs === "number" && inp.maxCombinedSaveDomMs > rafState.maxCombinedSaveDomMs) {
            rafState.maxCombinedSaveDomMs = inp.maxCombinedSaveDomMs;
            if (typeof inp.maxCombinedSaveDomPerfMs === "number") rafState.maxCombinedSaveDomPerfMs = inp.maxCombinedSaveDomPerfMs;
          }
          if (typeof inp.autosaveSliceCount === "number" && inp.autosaveSliceCount > rafState.autosaveSliceCount) {
            rafState.autosaveSliceCount = inp.autosaveSliceCount;
          }
          if (typeof inp.autosaveCommitCount === "number" && inp.autosaveCommitCount > rafState.autosaveCommitCount) {
            rafState.autosaveCommitCount = inp.autosaveCommitCount;
          }
          if (typeof inp.lastAutosaveDirtyChunks === "number" && inp.lastAutosaveDirtyChunks > 0) {
            rafState.lastAutosaveDirtyChunks = inp.lastAutosaveDirtyChunks;
          }
          if (typeof inp.lastAutosaveCleanChunksSkipped === "number" && inp.lastAutosaveCleanChunksSkipped > 0) {
            rafState.lastAutosaveCleanChunksSkipped = inp.lastAutosaveCleanChunksSkipped;
          }
          if (inp.syntheticDomFallbackUsed === true) {
            rafState.syntheticDomFallbackUsed = true;
          }
          if (rafState.cameraSamples.length < 10000) {
            rafState.cameraSamples.push({
              ts,
              yaw: inp.yaw,
              unwrappedYaw: inp.unwrappedYaw,
              pitch: inp.pitch,
              targetYaw: inp.targetYaw,
              targetPitch: inp.targetPitch,
              effectiveLocked: inp.effectiveLocked,
              domLocked: inp.domLocked,
              inputOwner: inp.inputOwner,
            });
          }
        }
      } catch {
        // ignore read error
      }
    }
    requestAnimationFrame(rafTick);
  };
  if (typeof requestAnimationFrame === "function") {
    rafState.running = true;
    requestAnimationFrame(rafTick);
  }
})();`;

export class CdpClient {
  constructor(wsUrl, { defaultTimeoutMs = 30000 } = {}) {
    if (typeof WebSocket !== "function") {
      throw new Error("Node built-in WebSocket is required (Node 22+)");
    }
    this.wsUrl = wsUrl;
    this.defaultTimeoutMs = defaultTimeoutMs;
    this.ws = new WebSocket(wsUrl);
    this.nextId = 1;
    this.pending = new Map();
    this.listeners = new Map();
    this.closed = false;

    this.ready = new Promise((resolve, reject) => {
      const onOpen = () => {
        this.ws.removeEventListener("error", onError);
        resolve();
      };
      const onError = (ev) => {
        this.ws.removeEventListener("open", onOpen);
        reject(new Error(`CDP WebSocket connection failed: ${ev?.message || "unknown error"}`));
      };
      this.ws.addEventListener("open", onOpen, { once: true });
      this.ws.addEventListener("error", onError, { once: true });
    });

    this.ws.addEventListener("message", (ev) => {
      let msg;
      try {
        msg = JSON.parse(String(ev.data));
      } catch {
        return;
      }
      if (msg.id && this.pending.has(msg.id)) {
        const entry = this.pending.get(msg.id);
        this.pending.delete(msg.id);
        clearTimeout(entry.timer);
        if (msg.error) {
          entry.reject(new Error(`CDP ${entry.method} failed: ${msg.error.message || JSON.stringify(msg.error)}`));
        } else {
          entry.resolve(msg.result);
        }
      } else if (msg.method) {
        const arr = this.listeners.get(msg.method);
        if (arr) {
          for (const fn of arr.slice()) {
            try {
              fn(msg.params, msg.sessionId);
            } catch {
              // isolate listener exceptions
            }
          }
        }
      }
    });

    this.ws.addEventListener("close", () => {
      this.closed = true;
      for (const [, entry] of this.pending) {
        clearTimeout(entry.timer);
        entry.reject(new Error(`CDP WebSocket closed while awaiting ${entry.method}`));
      }
      this.pending.clear();
    });
  }

  on(method, fn) {
    if (!this.listeners.has(method)) this.listeners.set(method, []);
    this.listeners.get(method).push(fn);
    return () => this.off(method, fn);
  }

  off(method, fn) {
    const arr = this.listeners.get(method);
    if (!arr) return;
    const idx = arr.indexOf(fn);
    if (idx >= 0) arr.splice(idx, 1);
  }

  send(method, params = {}, sessionId = undefined, timeoutMs = this.defaultTimeoutMs) {
    if (this.closed) {
      return Promise.reject(new Error(`CDP client closed before sending ${method}`));
    }
    const id = this.nextId++;
    const payload = sessionId ? { id, method, params, sessionId } : { id, method, params };
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        if (this.pending.has(id)) {
          this.pending.delete(id);
          reject(new Error(`CDP ${method} timed out after ${timeoutMs} ms`));
        }
      }, timeoutMs);
      this.pending.set(id, { method, resolve, reject, timer });
      try {
        this.ws.send(JSON.stringify(payload));
      } catch (err) {
        clearTimeout(timer);
        this.pending.delete(id);
        reject(err);
      }
    });
  }

  close() {
    this.closed = true;
    try {
      this.ws.close();
    } catch {
      // ignore
    }
  }
}

export class CdpPage {
  constructor(browser, targetId, sessionId) {
    this.browser = browser;
    this.cdp = browser.cdp;
    this.targetId = targetId;
    this.sessionId = sessionId;

    this.consoleErrors = [];
    this.consoleWarnings = [];
    this.consoleMessages = [];
    this.pageErrors = [];
    this.httpErrors = [];
    this.failedRequests = [];
    this.logErrors = [];
    this.fetchedModuleUrls = [];
    this.executionContexts = new Map();
    this.fetchHandlers = [];
    this.fetchEnabled = false;
    this.pendingFetchTimers = new Set();
    this._unsubs = [];
    this._setupEventCollectors();
  }

  send(method, params = {}, timeoutMs = 30000) {
    return this.cdp.send(method, params, this.sessionId, timeoutMs);
  }

  _setupEventCollectors() {
    const on = (method, fn) => {
      const unsub = this.cdp.on(method, (params, sid) => {
        if (sid === this.sessionId) fn(params);
      });
      this._unsubs.push(unsub);
    };

    on("Runtime.executionContextCreated", (p) => {
      const ctx = p.context;
      if (ctx) this.executionContexts.set(ctx.id, ctx);
    });
    on("Runtime.executionContextDestroyed", (p) => {
      this.executionContexts.delete(p.executionContextId);
    });
    on("Runtime.executionContextsCleared", () => {
      this.executionContexts.clear();
    });

    on("Runtime.exceptionThrown", (p) => {
      const ex = p.exceptionDetails || {};
      const msg = ex.exception?.description || ex.text || "Uncaught exception";
      this.pageErrors.push({
        ts: Date.now(),
        text: msg,
        url: ex.url || "",
        lineNumber: ex.lineNumber ?? 0,
      });
    });

    on("Runtime.consoleAPICalled", (p) => {
      const text = (p.args || [])
        .map((a) => (a.value !== undefined ? String(a.value) : (a.description || a.type || "")))
        .join(" ");
      const entry = { ts: Date.now(), type: p.type, text };
      if (this.consoleMessages.length < 500) this.consoleMessages.push(entry);
      if (p.type === "error") this.consoleErrors.push(entry);
      else if (p.type === "warning") this.consoleWarnings.push(entry);
    });

    on("Log.entryAdded", (p) => {
      const e = p.entry;
      if (!e) return;
      if (e.level === "error") {
        this.logErrors.push({
          ts: Date.now(),
          source: e.source || "",
          text: e.text || "",
          url: e.url || "",
        });
      }
    });

    on("Network.responseReceived", (p) => {
      if (p.response) {
        const url = String(p.response.url || "");
        if (p.response.status >= 200 && p.response.status < 400 && /\.m?js(?:$|\?)/i.test(url)) {
          if (this.fetchedModuleUrls.length < 200 && !this.fetchedModuleUrls.includes(url)) {
            this.fetchedModuleUrls.push(url);
          }
        }
      }
      if (p.response && p.response.status >= 400) {
        this.httpErrors.push({
          ts: Date.now(),
          status: p.response.status,
          statusText: p.response.statusText || "",
          url: p.response.url || "",
          type: p.type || "",
        });
      }
    });

    on("Network.loadingFailed", (p) => {
      if (!p.errorText) return;
      this.failedRequests.push({
        ts: Date.now(),
        requestId: p.requestId,
        type: p.type || "",
        errorText: p.errorText,
        canceled: Boolean(p.canceled),
        blockedReason: p.blockedReason || "",
      });
    });

    on("Fetch.requestPaused", (p) => {
      void this._handlePausedRequest(p);
    });
  }

  async _handlePausedRequest(params) {
    const requestId = params.requestId;
    const reqUrl = params.request?.url || "";
    const reqMethod = params.request?.method || "GET";

    let responded = false;
    const controls = {
      continueRequest: async (overrides = {}) => {
        if (responded) return;
        responded = true;
        try {
          await this.send("Fetch.continueRequest", { requestId, ...overrides });
        } catch {
          // target may have closed or navigated
        }
      },
      fulfillRequest: async ({ status = 200, headers = {}, body = "" } = {}) => {
        if (responded) return;
        responded = true;
        const responseHeaders = Object.entries(headers).map(([name, value]) => ({
          name,
          value: String(value),
        }));
        const bodyBuf = Buffer.isBuffer(body) ? body : Buffer.from(String(body), "utf8");
        try {
          await this.send("Fetch.fulfillRequest", {
            requestId,
            responseCode: status,
            responseHeaders,
            body: bodyBuf.toString("base64"),
          });
        } catch {
          // ignore if page closed
        }
      },
      failRequest: async (errorReason = "Failed") => {
        if (responded) return;
        responded = true;
        try {
          await this.send("Fetch.failRequest", { requestId, errorReason });
        } catch {
          // ignore if page closed
        }
      },
      delay: (ms) => new Promise((resolve) => {
        const t = setTimeout(() => {
          this.pendingFetchTimers.delete(t);
          resolve();
        }, ms);
        this.pendingFetchTimers.add(t);
      }),
    };

    try {
      for (const handler of this.fetchHandlers.slice()) {
        const result = await handler({
          requestId,
          url: reqUrl,
          method: reqMethod,
          resourceType: params.resourceType,
          request: params.request,
          responseStatusCode: params.responseStatusCode,
          responseHeaders: params.responseHeaders,
        }, controls);

        if (responded) return;
        if (!result) continue;

        if (result.action === "delay") {
          await controls.delay(result.delayMs || 0);
          const next = result.then || { action: "continue" };
          if (next.action === "fulfill") {
            await controls.fulfillRequest(next);
          } else if (next.action === "fail") {
            await controls.failRequest(next.errorReason || "Failed");
          } else {
            await controls.continueRequest(next.overrides || {});
          }
          return;
        }
        if (result.action === "fulfill") {
          await controls.fulfillRequest(result);
          return;
        }
        if (result.action === "fail") {
          await controls.failRequest(result.errorReason || "Failed");
          return;
        }
        if (result.action === "continue") {
          await controls.continueRequest(result.overrides || {});
          return;
        }
        if (result.action === "handled") {
          return;
        }
      }
      if (!responded) {
        await controls.continueRequest();
      }
    } catch {
      if (!responded) {
        await controls.continueRequest();
      }
    }
  }

  async enableFetchInterception(patterns = [{ urlPattern: "*", requestStage: "Request" }]) {
    await this.send("Fetch.enable", { patterns });
    this.fetchEnabled = true;
  }

  addFetchHandler(handler) {
    this.fetchHandlers.push(handler);
    return () => {
      const idx = this.fetchHandlers.indexOf(handler);
      if (idx >= 0) this.fetchHandlers.splice(idx, 1);
    };
  }

  clearFetchHandlers() {
    this.fetchHandlers.length = 0;
  }

  async disableFetchInterception() {
    this.fetchHandlers.length = 0;
    for (const t of this.pendingFetchTimers) clearTimeout(t);
    this.pendingFetchTimers.clear();
    if (this.fetchEnabled) {
      this.fetchEnabled = false;
      try {
        await this.send("Fetch.disable", {});
      } catch {
        // ignore
      }
    }
  }

  async navigate(url, { waitUntil = "load", timeoutMs = 20000 } = {}) {
    const waitEvent = waitUntil === "domcontentloaded"
      ? "Page.domContentEventFired"
      : "Page.loadEventFired";

    const loaded = new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        unsub();
        reject(new Error(`Navigation to ${url} timed out after ${timeoutMs} ms`));
      }, timeoutMs);
      const unsub = this.cdp.on(waitEvent, (_p, sid) => {
        if (sid === this.sessionId) {
          clearTimeout(timer);
          unsub();
          resolve();
        }
      });
    });

    await this.send("Page.navigate", { url });
    await loaded;
  }

  async evalJs(expression, { awaitPromise = true, userGesture = false, contextId = undefined } = {}) {
    const params = {
      expression,
      awaitPromise,
      returnByValue: true,
      userGesture,
    };
    if (contextId !== undefined) params.contextId = contextId;
    const res = await this.send("Runtime.evaluate", params);
    if (res?.exceptionDetails) {
      const desc = res.exceptionDetails.exception?.description || res.exceptionDetails.text || "JS exception";
      throw new Error(`Runtime.evaluate exception: ${desc}`);
    }
    return res?.result?.value;
  }

  /**
   * Evaluate JS in the default execution context of a child frame whose URL matches `urlSubstr`.
   */
  async evalInChildFrame(urlSubstr, expression, { awaitPromise = true } = {}) {
    const tree = await this.send("Page.getFrameTree", {});
    const frames = [];
    const walk = (node) => {
      if (!node) return;
      if (node.frame) frames.push(node.frame);
      for (const ch of node.childFrames || []) walk(ch);
    };
    walk(tree?.frameTree);
    const match = frames.find((f) => f.parentId && (!urlSubstr || String(f.url || "").includes(urlSubstr)));
    if (!match) {
      throw new Error(`Child frame matching "${urlSubstr}" not found`);
    }
    let ctxId;
    for (const ctx of this.executionContexts.values()) {
      if (ctx.auxData?.frameId === match.id && ctx.auxData?.isDefault) {
        ctxId = ctx.id;
        break;
      }
    }
    if (ctxId === undefined) {
      throw new Error(`No default executionContext found for child frame ${match.id}`);
    }
    return this.evalJs(expression, { awaitPromise, contextId: ctxId });
  }

  async waitForCondition(expression, { timeoutMs = 15000, pollMs = 100 } = {}) {
    const deadline = Date.now() + timeoutMs;
    let lastVal = null;
    while (Date.now() < deadline) {
      try {
        lastVal = await this.evalJs(expression);
        if (lastVal) return lastVal;
      } catch {
        // retry while page initializes
      }
      await sleep(pollMs);
    }
    throw new Error(`Timed out after ${timeoutMs} ms waiting for: ${expression} (last=${JSON.stringify(lastVal)})`);
  }

  async mouseMove(x, y, { buttons = 0, modifiers = 0, pointerType = "mouse" } = {}) {
    await this.send("Input.dispatchMouseEvent", {
      type: "mouseMoved",
      x: Math.round(x),
      y: Math.round(y),
      buttons,
      modifiers,
      pointerType,
    });
  }

  async mouseDown(x, y, { button = "left", buttons = 1, clickCount = 1, modifiers = 0, pointerType = "mouse" } = {}) {
    await this.send("Input.dispatchMouseEvent", {
      type: "mousePressed",
      x: Math.round(x),
      y: Math.round(y),
      button,
      buttons,
      clickCount,
      modifiers,
      pointerType,
    });
  }

  async mouseUp(x, y, { button = "left", buttons = 0, clickCount = 1, modifiers = 0, pointerType = "mouse" } = {}) {
    await this.send("Input.dispatchMouseEvent", {
      type: "mouseReleased",
      x: Math.round(x),
      y: Math.round(y),
      button,
      buttons,
      clickCount,
      modifiers,
      pointerType,
    });
  }

  async click(x, y, { button = "left", holdMs = 40, modifiers = 0 } = {}) {
    const buttonsMask = button === "right" ? 2 : (button === "middle" ? 4 : 1);
    await this.mouseMove(x, y, { buttons: 0, modifiers });
    await this.mouseDown(x, y, { button, buttons: buttonsMask, clickCount: 1, modifiers });
    if (holdMs > 0) await sleep(holdMs);
    await this.mouseUp(x, y, { button, buttons: 0, clickCount: 1, modifiers });
  }

  async getElementCenter(selector, { iframeSelector = null } = {}) {
    const expr = iframeSelector
      ? `(() => {
          const frame = document.querySelector(${JSON.stringify(iframeSelector)});
          if (!frame || !frame.contentDocument) return null;
          const fRect = frame.getBoundingClientRect();
          const el = frame.contentDocument.querySelector(${JSON.stringify(selector)});
          if (!el) return null;
          const r = el.getBoundingClientRect();
          if (r.width <= 0 || r.height <= 0) return null;
          return { x: fRect.left + r.left + r.width / 2, y: fRect.top + r.top + r.height / 2, width: r.width, height: r.height, visible: true };
        })()`
      : `(() => {
          const el = document.querySelector(${JSON.stringify(selector)});
          if (!el) return null;
          let r = el.getBoundingClientRect();
          if (r.width <= 0 || r.height <= 0) return null;
          if (r.top < 0 || r.bottom > window.innerHeight || r.left < 0 || r.right > window.innerWidth) {
            try { el.scrollIntoView({ block: "center", inline: "center", behavior: "instant" }); } catch {}
            r = el.getBoundingClientRect();
          }
          return { x: r.left + r.width / 2, y: r.top + r.height / 2, width: r.width, height: r.height, visible: true };
        })()`;
    return this.evalJs(expr);
  }

  async clickSelector(selector, { iframeSelector = null, holdMs = 45, button = "left" } = {}) {
    const box = await this.getElementCenter(selector, { iframeSelector });
    if (!box) {
      throw new Error(`Element not visible or not found for trusted click: ${selector}`);
    }
    await this.click(box.x, box.y, { button, holdMs });
    return box;
  }

  async drag(x1, y1, x2, y2, { steps = 12, durationMs = 240, button = "left" } = {}) {
    const buttonsMask = button === "right" ? 2 : (button === "middle" ? 4 : 1);
    const stepMs = Math.max(8, Math.floor(durationMs / Math.max(1, steps)));
    await this.mouseMove(x1, y1, { buttons: 0 });
    await this.mouseDown(x1, y1, { button, buttons: buttonsMask, clickCount: 1 });
    for (let i = 1; i <= steps; i++) {
      const t = i / steps;
      const cx = x1 + (x2 - x1) * t;
      const cy = y1 + (y2 - y1) * t;
      await sleep(stepMs);
      await this.mouseMove(cx, cy, { buttons: buttonsMask });
    }
    await sleep(16);
    await this.mouseUp(x2, y2, { button, buttons: 0, clickCount: 1 });
  }

  async keyDown(code, { modifiers = 0, autoRepeat = false, key, keyCode, text } = {}) {
    const def = resolveKeyDef(code, { key, keyCode, text });
    const hasText = Boolean(def.text) && modifiers === 0;
    await this.send("Input.dispatchKeyEvent", {
      type: hasText ? "keyDown" : "rawKeyDown",
      code: def.code,
      key: def.key,
      windowsVirtualKeyCode: def.windowsVirtualKeyCode,
      nativeVirtualKeyCode: def.nativeVirtualKeyCode,
      text: hasText ? def.text : undefined,
      unmodifiedText: hasText ? def.text : undefined,
      modifiers,
      autoRepeat,
    });
  }

  async keyUp(code, { modifiers = 0, key, keyCode } = {}) {
    const def = resolveKeyDef(code, { key, keyCode });
    await this.send("Input.dispatchKeyEvent", {
      type: "keyUp",
      code: def.code,
      key: def.key,
      windowsVirtualKeyCode: def.windowsVirtualKeyCode,
      nativeVirtualKeyCode: def.nativeVirtualKeyCode,
      modifiers,
    });
  }

  async keyPress(code, { holdMs = 50, modifiers = 0 } = {}) {
    await this.keyDown(code, { modifiers, autoRepeat: false });
    if (holdMs > 0) await sleep(holdMs);
    await this.keyUp(code, { modifiers });
  }

  async keyPressWithRepeat(code, { repeatCount = 4, intervalMs = 60, modifiers = 0 } = {}) {
    await this.keyDown(code, { modifiers, autoRepeat: false });
    for (let i = 0; i < repeatCount; i++) {
      await sleep(intervalMs);
      await this.keyDown(code, { modifiers, autoRepeat: true });
    }
    await sleep(30);
    await this.keyUp(code, { modifiers });
  }

  async getWebGLInfo() {
    return this.evalJs(`(() => {
      try {
        const c = document.createElement("canvas");
        const gl = c.getContext("webgl2") || c.getContext("webgl");
        if (!gl) return { supported: false, renderer: "none", vendor: "none", isSoftware: true };
        const dbg = gl.getExtension("WEBGL_debug_renderer_info");
        const renderer = dbg ? gl.getParameter(dbg.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER);
        const vendor = dbg ? gl.getParameter(dbg.UNMASKED_VENDOR_WEBGL) : gl.getParameter(gl.VENDOR);
        const rStr = String(renderer || "");
        const isSoftware = /swiftshader|llvmpipe|softpipe|software/i.test(rStr);
        return { supported: true, renderer: rStr, vendor: String(vendor || ""), isSoftware };
      } catch (err) {
        return { supported: false, renderer: String(err), vendor: "", isSoftware: true };
      }
    })()`);
  }

  async getCspViolations() {
    try {
      const list = await this.evalJs(`(() => {
        const out = (window.__SC_HARNESS_CSP__ || []).slice();
        for (const f of document.querySelectorAll("iframe")) {
          try {
            const sub = f.contentWindow?.__SC_HARNESS_CSP__;
            if (Array.isArray(sub)) {
              for (const v of sub) out.push({ ...v, frame: f.id || f.src || "iframe" });
            }
          } catch {
            // cross-origin iframe
          }
        }
        return out;
      })()`);
      return Array.isArray(list) ? list : [];
    } catch {
      return [];
    }
  }

  async getLoafMetrics() {
    try {
      const data = await this.evalJs(`(() => {
        const s = window.__SC_HARNESS_LOAF__;
        if (!s) return { observerType: "missing", count: 0, maxDurationMs: 0, maxBlockingDurationMs: 0, over50MsCount: 0, entries: [] };
        return {
          observerType: s.observerType,
          count: s.entries.length,
          maxDurationMs: Number(s.maxDurationMs.toFixed(3)),
          maxBlockingDurationMs: Number(s.maxBlockingDurationMs.toFixed(3)),
          over50MsCount: s.over50MsCount,
          entries: s.entries.slice(0, 200),
        };
      })()`);
      return data;
    } catch {
      return { observerType: "error", count: 0, maxDurationMs: 0, maxBlockingDurationMs: 0, over50MsCount: 0, entries: [] };
    }
  }

  async startRafRecording() {
    await this.evalJs("window.__SC_HARNESS_RAF__?.start()");
  }

  async stopRafRecording() {
    return this.evalJs(`(() => {
      const r = window.__SC_HARNESS_RAF__;
      if (!r) return null;
      r.stop();
      const inp = typeof window.__selunecraftInputDebug === "function" ? window.__selunecraftInputDebug() : null;
      if (inp) {
        if (typeof inp.maxAutosaveSliceMs === "number" && inp.maxAutosaveSliceMs > r.maxAutosaveSliceMs) {
          r.maxAutosaveSliceMs = inp.maxAutosaveSliceMs;
          if (typeof inp.maxAutosaveSlicePerfMs === "number") r.maxAutosaveSlicePerfMs = inp.maxAutosaveSlicePerfMs;
        }
        if (typeof inp.maxFrameDomMs === "number" && inp.maxFrameDomMs > r.maxFrameDomMs) {
          r.maxFrameDomMs = inp.maxFrameDomMs;
          if (typeof inp.maxFrameDomPerfMs === "number") r.maxFrameDomPerfMs = inp.maxFrameDomPerfMs;
        }
        if (typeof inp.maxCombinedSaveDomMs === "number" && inp.maxCombinedSaveDomMs > r.maxCombinedSaveDomMs) {
          r.maxCombinedSaveDomMs = inp.maxCombinedSaveDomMs;
          if (typeof inp.maxCombinedSaveDomPerfMs === "number") r.maxCombinedSaveDomPerfMs = inp.maxCombinedSaveDomPerfMs;
        }
        if (typeof inp.autosaveSliceCount === "number") r.autosaveSliceCount = inp.autosaveSliceCount;
        if (typeof inp.autosaveCommitCount === "number" && inp.autosaveCommitCount > r.autosaveCommitCount) {
          r.autosaveCommitCount = inp.autosaveCommitCount;
        }
      }
      const frameWallMsTenths = r.intervals.map((dt) => Math.max(1, Math.round(Number(dt || 0) * 10)));
      const budgetTrace = typeof window.__selunecraftFrameBudgetTrace === "function"
        ? window.__selunecraftFrameBudgetTrace()
        : { frameDomMsHundredths: [], sliceTrace: [] };
      return {
        stats: r.getStats(),
        frameWallMsTenths,
        frameDomMsHundredths: Array.isArray(budgetTrace?.frameDomMsHundredths) ? budgetTrace.frameDomMsHundredths : [],
        autosaveSliceTrace: Array.isArray(budgetTrace?.sliceTrace) ? budgetTrace.sliceTrace : [],
        cameraSamples: r.cameraSamples.slice(),
      };
    })()`);
  }

  /**
   * Trigger a genuine Chromium blur + document.hidden cycle by opening and activating
   * a second tab, then optionally restoring focus to this page.
   */
  async triggerRealBlurAndHidden({ durationMs = 400 } = {}) {
    const { targetId: decoyId } = await this.cdp.send("Target.createTarget", { url: "about:blank" });
    await this.cdp.send("Target.activateTarget", { targetId: decoyId });
    await sleep(durationMs);
    return {
      restore: async () => {
        try {
          await this.cdp.send("Target.closeTarget", { targetId: decoyId });
        } catch {
          // ignore
        }
        try {
          await this.cdp.send("Target.activateTarget", { targetId: this.targetId });
        } catch {
          // ignore
        }
        await sleep(150);
      },
    };
  }

  async collectDiagnostics() {
    const cspViolations = await this.getCspViolations();
    return {
      consoleErrors: this.consoleErrors.slice(),
      consoleWarnings: this.consoleWarnings.slice(),
      logErrors: this.logErrors.slice(),
      pageErrors: this.pageErrors.slice(),
      httpErrors: this.httpErrors.slice(),
      failedRequests: this.failedRequests.slice(),
      fetchedModuleUrls: this.fetchedModuleUrls.slice(),
      cspViolations,
    };
  }

  clearDiagnostics() {
    this.consoleErrors.length = 0;
    this.consoleWarnings.length = 0;
    this.logErrors.length = 0;
    this.pageErrors.length = 0;
    this.httpErrors.length = 0;
    this.failedRequests.length = 0;
  }

  async close() {
    await this.disableFetchInterception();
    for (const unsub of this._unsubs) unsub();
    this._unsubs.length = 0;
    try {
      await this.cdp.send("Target.closeTarget", { targetId: this.targetId });
    } catch {
      // ignore if browser already exiting
    }
  }
}

export class CdpBrowser {
  constructor({ proc, cdp, bin, realBin, binSha256, executingPid, executingExePath, executingExeSha256, flags, userDataDir, profileBase, version, headless, autoplayPolicy }) {
    this.proc = proc;
    this.cdp = cdp;
    this.bin = bin;
    this.realBin = realBin;
    this.binSha256 = binSha256;
    this.executingPid = executingPid ?? proc?.pid ?? null;
    this.executingExePath = executingExePath ?? null;
    this.executingExeSha256 = executingExeSha256 ?? null;
    this.flags = flags;
    this.userDataDir = userDataDir;
    this.profileBase = profileBase;
    this.version = version;
    this.headless = headless;
    this.autoplayPolicy = autoplayPolicy;
    this.pages = new Set();
    this.closed = false;

    this._onExitCleanup = () => {
      try {
        if (this.proc && !this.proc.killed) this.proc.kill("SIGKILL");
      } catch {
        // ignore
      }
      safeRemoveTempProfile(this.userDataDir, this.profileBase);
    };
    process.once("exit", this._onExitCleanup);
  }

  async getVersion() {
    return this.cdp.send("Browser.getVersion", {});
  }

  async openPage({ width = 1280, height = 720, installObservers = true, installHarnessHooks = false } = {}) {
    const { targetId } = await this.cdp.send("Target.createTarget", { url: "about:blank" });
    const { sessionId } = await this.cdp.send("Target.attachToTarget", { targetId, flatten: true });

    await this.cdp.send("Page.enable", {}, sessionId);
    await this.cdp.send("Runtime.enable", {}, sessionId);
    await this.cdp.send("Network.enable", {}, sessionId);
    await this.cdp.send("Log.enable", {}, sessionId).catch(() => {});

    if (installObservers) {
      await this.cdp.send("Page.addScriptToEvaluateOnNewDocument", {
        source: OBSERVER_INIT_SCRIPT,
      }, sessionId);
    }
    if (installHarnessHooks) {
      await this.cdp.send("Page.addScriptToEvaluateOnNewDocument", {
        source: HARNESS_HOOKS_INIT_SCRIPT,
      }, sessionId);
    }

    if (this.headless) {
      await this.cdp.send("Emulation.setDeviceMetricsOverride", {
        width,
        height,
        deviceScaleFactor: 1,
        mobile: false,
      }, sessionId);
    }

    const page = new CdpPage(this, targetId, sessionId);
    this.pages.add(page);
    return page;
  }

  getEnvironmentInfo() {
    return {
      chromiumBin: this.bin,
      chromiumRealPath: this.realBin,
      chromiumSha256: this.binSha256,
      chromiumPid: this.executingPid,
      executingExePath: this.executingExePath,
      executingExeSha256: this.executingExeSha256,
      browserVersion: this.version,
      flags: this.flags.slice(),
      headless: this.headless,
      autoplayPolicy: this.autoplayPolicy,
      compositorBackend: this.headless ? "headless_angle_swiftshader" : "wayland_gpu",
      nodeVersion: process.version,
    };
  }

  async close() {
    if (this.closed) return;
    this.closed = true;
    process.off("exit", this._onExitCleanup);

    for (const page of Array.from(this.pages)) {
      try {
        await page.close();
      } catch {
        // ignore
      }
    }
    this.pages.clear();

    try {
      await this.cdp.send("Browser.close", {}, undefined, 3000);
    } catch {
      // ignore
    }
    this.cdp.close();

    if (this.proc && this.proc.exitCode === null) {
      try {
        this.proc.kill("SIGTERM");
      } catch {
        // ignore
      }
      await new Promise((resolve) => {
        const timer = setTimeout(() => {
          try {
            if (this.proc.exitCode === null) this.proc.kill("SIGKILL");
          } catch {
            // ignore
          }
          resolve();
        }, 2500);
        this.proc.once("exit", () => {
          clearTimeout(timer);
          resolve();
        });
      });
    }

    safeRemoveTempProfile(this.userDataDir, this.profileBase);
  }
}

/**
 * Launch Chromium with a clean temporary profile and return a connected `CdpBrowser`.
 */
export async function launchChromium({
  headless = true,
  ci = false,
  autoplayPolicy = "document-user-activation-required",
  chromiumBin = null,
  windowSize = "1280,720",
  extraFlags = [],
  env = {},
  startupTimeoutMs = 15000,
} = {}) {
  const isHeadless = Boolean(headless || ci);
  const bin = findChromiumBinary(chromiumBin);
  const realBin = fs.realpathSync(bin);
  const binSha256 = sha256File(realBin);

  const profileBase = chooseProfileBaseDir();
  const userDataDir = fs.mkdtempSync(path.join(profileBase, "sc-cdp-profile-"));

  const flags = [
    `--user-data-dir=${userDataDir}`,
    "--remote-debugging-port=0",
    "--no-first-run",
    "--no-default-browser-check",
    "--disable-sync",
    "--disable-background-timer-throttling",
    "--disable-backgrounding-occluded-windows",
    "--disable-renderer-backgrounding",
    `--window-size=${windowSize}`,
    "--enable-webgl",
    "--ignore-gpu-blocklist",
  ];

  if (autoplayPolicy && autoplayPolicy !== "default") {
    flags.push(`--autoplay-policy=${autoplayPolicy}`);
  }

  if (isHeadless) {
    flags.push(
      "--headless=new",
      "--use-gl=angle",
      "--use-angle=swiftshader",
      "--enable-unsafe-swiftshader",
      "--no-sandbox",
      "--disable-gpu-sandbox",
    );
  } else {
    flags.push("--ozone-platform=wayland");
  }

  for (const f of extraFlags) {
    if (typeof f === "string" && f.length > 0) flags.push(f);
  }
  flags.push("about:blank");

  const proc = spawn(bin, flags, {
    stdio: ["ignore", "pipe", "pipe"],
    env: { ...process.env, ...env },
  });

  let wsUrl;
  try {
    wsUrl = await new Promise((resolve, reject) => {
      let stderrBuf = "";
      const timer = setTimeout(() => {
        reject(new Error(`Chromium CDP startup timed out after ${startupTimeoutMs} ms. stderr: ${stderrBuf.slice(-500)}`));
      }, startupTimeoutMs);

      proc.stderr.on("data", (chunk) => {
        stderrBuf += chunk.toString();
        const m = stderrBuf.match(/DevTools listening on (ws:\/\/[^\s]+)/);
        if (m) {
          clearTimeout(timer);
          resolve(m[1]);
        }
      });

      proc.once("error", (err) => {
        clearTimeout(timer);
        reject(new Error(`Failed to spawn Chromium (${bin}): ${err.message}`));
      });

      proc.once("exit", (code, signal) => {
        clearTimeout(timer);
        reject(new Error(`Chromium exited early (code=${code}, signal=${signal}). stderr: ${stderrBuf.slice(-500)}`));
      });
    });
  } catch (err) {
    try {
      proc.kill("SIGKILL");
    } catch {
      // ignore
    }
    safeRemoveTempProfile(userDataDir, profileBase);
    throw err;
  }

  const cdp = new CdpClient(wsUrl);
  try {
    await cdp.ready;
    const version = await cdp.send("Browser.getVersion", {});
    const executingPid = proc.pid ?? null;
    let executingExePath = null;
    let executingExeSha256 = null;
    if (executingPid) {
      const procExe = `/proc/${executingPid}/exe`;
      try {
        executingExePath = fs.readlinkSync(procExe);
      } catch {
        executingExePath = null;
      }
      try {
        executingExeSha256 = sha256File(procExe);
      } catch {
        executingExeSha256 = null;
      }
    }
    return new CdpBrowser({
      proc,
      cdp,
      bin,
      realBin,
      binSha256,
      executingPid,
      executingExePath,
      executingExeSha256,
      flags,
      userDataDir,
      profileBase,
      version,
      headless: isHeadless,
      autoplayPolicy,
    });
  } catch (err) {
    cdp.close();
    try {
      proc.kill("SIGKILL");
    } catch {
      // ignore
    }
    safeRemoveTempProfile(userDataDir, profileBase);
    throw err;
  }
}
