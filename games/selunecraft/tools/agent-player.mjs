#!/usr/bin/env node
/**
 * SelûneCraft v2 — Persistent GPU Agent Player Controller (Zero Python)
 *
 * Gives AI coding agents (Claude Code, Codex, Grok, Muse, Antigravity) a clean,
 * turn-by-turn CLI to play SelûneCraft v2 live in real Chromium WebGL2 with:
 *   - Real mouse look (smooth drag-look AND pointer-lock movementX/Y tests)
 *   - Real keyboard holds (WASD, Space, Shift, Ctrl, E, T, F, B, M, Esc, 1-9)
 *   - Real canvas click & hold-to-break mining / right-click use & place
 *   - Live Web Audio AnalyserNode peak/RMS loudness sampling across all 3 buses
 *   - Live GPU WebGL2 screenshots for multimodal visual playtesting
 *
 * Usage:
 *   node games/selunecraft/tools/agent-player.mjs start --port 9101 [--seed 42] [--mode survival|creative] [--difficulty moonmeadow|astral] [--autostart]
 *   node games/selunecraft/tools/agent-player.mjs enter --port 9101
 *   node games/selunecraft/tools/agent-player.mjs look --port 9101 --dx 180 --dy -30 [--steps 20] [--mode drag|locked]
 *   node games/selunecraft/tools/agent-player.mjs move --port 9101 --keys KeyW [--ms 1000]
 *   node games/selunecraft/tools/agent-player.mjs press --port 9101 --key KeyT
 *   node games/selunecraft/tools/agent-player.mjs click --port 9101 [--button left|right] [--hold-ms 1200] [--x 640] [--y 360]
 *   node games/selunecraft/tools/agent-player.mjs hud --port 9101
 *   node games/selunecraft/tools/agent-player.mjs audio --port 9101 [--sample-ms 600]
 *   node games/selunecraft/tools/agent-player.mjs screenshot --port 9101 --out /path/to/shot.png
 *   node games/selunecraft/tools/agent-player.mjs eval --port 9101 --expr "window.__SELUNECRAFT__.getState()"
 *   node games/selunecraft/tools/agent-player.mjs stop --port 9101
 */

import http from "node:http";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawn } from "node:child_process";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const GAME_DIR = path.resolve(__dirname, "..");

const MIME = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".mjs": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".wasm": "application/wasm",
  ".png": "image/png",
  ".svg": "image/svg+xml",
  ".mp3": "audio/mpeg",
  ".ico": "image/x-icon",
};

function parseArgs(argv) {
  const cmd = argv[0] || "help";
  const opts = {};
  for (let i = 1; i < argv.length; i++) {
    const a = argv[i];
    if (a.startsWith("--")) {
      const eq = a.indexOf("=");
      if (eq !== -1) {
        opts[a.slice(2, eq)] = a.slice(eq + 1);
      } else if (i + 1 < argv.length && !argv[i + 1].startsWith("--")) {
        opts[a.slice(2)] = argv[++i];
      } else {
        opts[a.slice(2)] = true;
      }
    }
  }
  return { cmd, opts };
}

function loadPlaywright() {
  const home = os.homedir();
  const candidates = [
    path.join(home, ".local/share/selune-agent-tools/node_modules"),
    path.join(home, ".local/share/mise/installs/playwright/latest/node_modules"),
    path.join(GAME_DIR, "node_modules"),
  ];
  for (const dir of candidates) {
    try {
      const req = createRequire(path.join(dir, "index.js"));
      const pw = req("playwright");
      if (pw && pw.chromium) return pw;
    } catch {}
  }
  try {
    const req = createRequire(import.meta.url);
    return req("playwright");
  } catch (err) {
    throw new Error(
      `Playwright module not found (checked ~/.local/share/selune-agent-tools and mise playwright): ${err.message}`
    );
  }
}

function findChromiumExecutable() {
  const envExe = process.env.CHROMIUM_PATH || process.env.AGENT_BROWSER_EXECUTABLE_PATH;
  if (envExe && fs.existsSync(envExe)) return envExe;
  for (const cand of ["/usr/bin/chromium", "/usr/bin/chromium-browser", "/usr/bin/google-chrome"]) {
    if (fs.existsSync(cand)) return cand;
  }
  return undefined;
}

function startStaticServer(rootDir) {
  return new Promise((resolve, reject) => {
    const server = http.createServer((req, res) => {
      const urlPath = decodeURIComponent((req.url || "/").split("?")[0]);
      let filePath = path.resolve(rootDir, "." + urlPath);
      if (!filePath.startsWith(rootDir)) {
        res.writeHead(403);
        return res.end("Forbidden");
      }
      if (fs.existsSync(filePath) && fs.statSync(filePath).isDirectory()) {
        filePath = path.join(filePath, "index.html");
      }
      if (!fs.existsSync(filePath)) {
        res.writeHead(404);
        return res.end("Not found");
      }
      const stat = fs.statSync(filePath);
      const ext = path.extname(filePath).toLowerCase();
      res.writeHead(200, {
        "Content-Type": MIME[ext] || "application/octet-stream",
        "Content-Length": stat.size,
        "Cache-Control": "no-cache",
      });
      if (req.method === "HEAD") return res.end();
      fs.createReadStream(filePath).pipe(res);
    });
    server.on("error", reject);
    server.listen(0, "127.0.0.1", () => {
      const addr = server.address();
      resolve({ server, port: addr.port });
    });
  });
}

function httpRequestJson(port, route, payload = null, timeoutMs = 30000) {
  return new Promise((resolve, reject) => {
    const body = payload ? JSON.stringify(payload) : null;
    const req = http.request(
      {
        hostname: "127.0.0.1",
        port,
        path: route,
        method: payload ? "POST" : "GET",
        headers: body
          ? { "Content-Type": "application/json", "Content-Length": Buffer.byteLength(body) }
          : {},
        timeout: timeoutMs,
      },
      (res) => {
        let chunks = "";
        res.setEncoding("utf8");
        res.on("data", (d) => (chunks += d));
        res.on("end", () => {
          try {
            const parsed = JSON.parse(chunks || "{}");
            resolve({ status: res.statusCode, data: parsed });
          } catch {
            resolve({ status: res.statusCode, data: { raw: chunks } });
          }
        });
      }
    );
    req.on("error", reject);
    req.on("timeout", () => {
      req.destroy(new Error("Request timed out"));
    });
    if (body) req.write(body);
    req.end();
  });
}

async function sleep(ms) {
  return new Promise((r) => setTimeout(r, ms));
}

async function runDaemon(opts) {
  const ctrlPort = Number(opts.port || 9101);
  const seed = Number(opts.seed || 42);
  const mode = String(opts.mode || "survival");
  const difficulty = String(opts.difficulty || "moonmeadow");
  const tod = opts.tod ? String(opts.tod) : "";
  const autostart = Boolean(opts.autostart);
  const width = Number(opts.width || 1280);
  const height = Number(opts.height || 720);

  const { server: staticServer, port: staticPort } = await startStaticServer(GAME_DIR);
  const query = new URLSearchParams({
    seed: String(seed),
    mode,
    difficulty,
  });
  if (tod) query.set("tod", tod);
  if (autostart) query.set("autostart", "1");
  const targetUrl = opts.url || `http://127.0.0.1:${staticPort}/web/index.html?${query.toString()}`;

  const { chromium } = loadPlaywright();
  const executablePath = findChromiumExecutable();
  const launchArgs = [
    "--use-angle=gl",
    "--enable-webgl",
    "--ignore-gpu-blocklist",
    "--disable-dev-shm-usage",
    "--no-sandbox",
  ];
  if (opts["no-gesture-autoplay"]) {
    launchArgs.push("--autoplay-policy=no-user-gesture-required");
  }

  const browser = await chromium.launch({
    headless: !opts.headed,
    executablePath,
    args: launchArgs,
  });
  const context = await browser.newContext({ viewport: { width, height } });
  const page = await context.newPage();

  const consoleErrors = [];
  const pageErrors = [];
  page.on("console", (msg) => {
    if (msg.type() === "error") consoleErrors.push(msg.text());
  });
  page.on("pageerror", (err) => {
    pageErrors.push(String(err));
  });

  await page.goto(targetUrl, { waitUntil: "domcontentloaded", timeout: 30000 });
  await page.waitForFunction(() => Boolean(window.__SELUNECRAFT__ && window.__SELUNECRAFT__.ready), null, {
    timeout: 20000,
  });

  const gpuRenderer = await page.evaluate(() => {
    const c = document.getElementById("gl-canvas");
    const gl = c && c.getContext("webgl2");
    if (!gl) return "unavailable";
    const ext = gl.getExtension("WEBGL_debug_renderer_info");
    return ext ? gl.getParameter(ext.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER);
  });

  let shuttingDown = false;
  let ctrlServer = null;

  async function shutdown() {
    if (shuttingDown) return;
    shuttingDown = true;
    try {
      await browser.close();
    } catch {}
    try {
      staticServer.close();
    } catch {}
    try {
      if (ctrlServer) ctrlServer.close();
    } catch {}
    setTimeout(() => process.exit(0), 50);
  }

  async function readHud() {
    return page.evaluate(() => {
      const api = window.__SELUNECRAFT__;
      const st = api.getState() || {};
      const rs = api.getRenderStats() || {};
      const sky = api.getSky() || {};
      const ad = api.getAudioDebug ? api.getAudioDebug() : null;
      const overlayHidden = document.getElementById("title-overlay")?.classList.contains("hidden");
      const lookHintHidden = document.getElementById("look-hint")?.classList.contains("hidden");
      const muteLabel = document.getElementById("btn-mute-label")?.textContent || "";
      const targetText = document.getElementById("hud-target")?.textContent || "";
      const modeText = document.getElementById("hud-mode")?.textContent || "";
      const fpsText = document.getElementById("hud-fps")?.textContent || "";
      return {
        playing: Boolean(overlayHidden),
        lookHintVisible: !lookHintHidden,
        muteLabel,
        fpsText,
        modeText,
        targetText,
        pos: { x: st.x, y: st.y, z: st.z, yaw: st.yaw, pitch: st.pitch },
        vitals: { health: st.health, hunger: st.hunger, oxygen: st.oxygen, dead: st.dead },
        flags: {
          onGround: st.onGround,
          inWater: st.inWater,
          eyeInWater: st.eye_in_water ?? st.eyeInWater,
          flying: st.flying,
          hit: st.hit,
          hitBlock: st.hitBlock,
          broken: st.broken,
          placed: st.placed,
          slot: st.slot,
          tod: st.tod,
        },
        sky: { phase: sky.phase_name, lunarPhase: sky.lunar_phase, isNight: st.tod >= 0.5 },
        render: {
          loadedChunks: rs.loadedChunks,
          renderedQuads: rs.renderedQuads,
          drawCalls: rs.drawCalls,
          renderedMobs: rs.renderedMobs,
          renderedItems: rs.renderedItems,
          passCount: rs.passCount,
        },
        audioSummary: ad
          ? {
              contextState: ad.contextState,
              loadedCues: ad.loadedCues,
              totalCues: ad.totalCues,
              musicStarted: ad.musicStarted,
              musicActive: ad.musicActive,
              activeMusicBed: ad.activeMusicBed,
              musicDayGain: ad.musicDayGain,
              musicNightGain: ad.musicNightGain,
              ambienceStarted: ad.ambienceStarted,
              eventsPlayed: ad.eventsPlayed,
              fallbackCount: ad.fallbackCount,
              meters: ad.meters,
            }
          : null,
      };
    });
  }

  async function sampleAudio(sampleMs = 600) {
    return page.evaluate(async (durMs) => {
      const fn = window.__selunecraftAudioDebug;
      if (typeof fn !== "function") return { error: "no audio debug hook" };
      let peakMaster = 0;
      let peakMusic = 0;
      let peakAmbience = 0;
      let peakSfx = 0;
      let last = fn();
      const samples = Math.max(4, Math.ceil(durMs / 50));
      for (let i = 0; i < samples; i++) {
        await new Promise((r) => setTimeout(r, 50));
        last = fn();
        const m = last.meters || {};
        if ((m.masterRms || 0) > peakMaster) peakMaster = m.masterRms;
        if ((m.musicRms || 0) > peakMusic) peakMusic = m.musicRms;
        if ((m.ambienceRms || 0) > peakAmbience) peakAmbience = m.ambienceRms;
        if ((m.sfxRms || 0) > peakSfx) peakSfx = m.sfxRms;
      }
      const toDb = (r) => (r > 1e-6 ? Number((20 * Math.log10(r)).toFixed(1)) : -120);
      return {
        ...last,
        peakMeters: {
          masterRms: Number(peakMaster.toFixed(5)),
          masterDb: toDb(peakMaster),
          musicRms: Number(peakMusic.toFixed(5)),
          musicDb: toDb(peakMusic),
          ambienceRms: Number(peakAmbience.toFixed(5)),
          ambienceDb: toDb(peakAmbience),
          sfxRms: Number(peakSfx.toFixed(5)),
          sfxDb: toDb(peakSfx),
          audible: peakMaster > 0.001,
        },
      };
    }, sampleMs);
  }

  ctrlServer = http.createServer(async (req, res) => {
    const send = (code, obj) => {
      const json = JSON.stringify(obj, null, 2);
      res.writeHead(code, { "Content-Type": "application/json", "Content-Length": Buffer.byteLength(json) });
      res.end(json);
    };

    let body = {};
    if (req.method === "POST") {
      const chunks = [];
      for await (const c of req) chunks.push(c);
      try {
        body = JSON.parse(Buffer.concat(chunks).toString("utf8") || "{}");
      } catch {
        return send(400, { ok: false, error: "Invalid JSON body" });
      }
    }

    try {
      if (req.url === "/health") {
        return send(200, {
          ok: true,
          url: targetUrl,
          gpuRenderer,
          consoleErrors: consoleErrors.length,
          pageErrors: pageErrors.length,
        });
      }

      if (req.url === "/enter") {
        const isHidden = await page.evaluate(() =>
          document.getElementById("title-overlay")?.classList.contains("hidden")
        );
        if (!isHidden) {
          await page.click("#btn-play");
        } else {
          // Click canvas center to deliver real user gesture in autostart mode
          await page.mouse.click(width / 2, height / 2);
        }
        // Stream all 49 chunks and wait briefly for audio decode + fade-in
        await page.evaluate(() => window.__SELUNECRAFT__.streamAll());
        await sleep(700);
        const hud = await readHud();
        return send(200, { ok: true, hud, consoleErrors, pageErrors });
      }

      if (req.url === "/hud") {
        const hud = await readHud();
        return send(200, { ok: true, hud, consoleErrors, pageErrors });
      }

      if (req.url === "/audio") {
        const audioInfo = await sampleAudio(Number(body.sampleMs || 600));
        return send(200, { ok: true, audio: audioInfo, consoleErrors, pageErrors });
      }

      if (req.url === "/look") {
        const dx = Number(body.dx || 0);
        const dy = Number(body.dy || 0);
        const steps = Math.max(1, Math.min(120, Number(body.steps || 20)));
        const lookMode = String(body.mode || "drag");
        const stepX = dx / steps;
        const stepY = dy / steps;

        const before = await page.evaluate(() => {
          const st = window.__SELUNECRAFT__.getState();
          return { yaw: st.yaw, pitch: st.pitch };
        });

        const samples = [];
        if (lookMode === "locked") {
          // Dispatch real pointer-lock-style movementX/movementY sweeps while canvas is locked or simulated
          const lockedSamples = await page.evaluate(
            async ({ sx, sy, n }) => {
              const canvas = document.getElementById("gl-canvas");
              const prevDesc = Object.getOwnPropertyDescriptor(document, "pointerLockElement");
              Object.defineProperty(document, "pointerLockElement", {
                configurable: true,
                get: () => canvas,
              });
              const out = [];
              try {
                for (let i = 0; i < n; i++) {
                  const ev = new MouseEvent("mousemove", { bubbles: true, cancelable: true });
                  Object.defineProperty(ev, "movementX", { value: sx });
                  Object.defineProperty(ev, "movementY", { value: sy });
                  window.dispatchEvent(ev);
                  await new Promise((r) => requestAnimationFrame(r));
                  const cam = window.__SELUNECRAFT__.getCamera
                    ? window.__SELUNECRAFT__.getCamera()
                    : window.__SELUNECRAFT__.getState();
                  out.push({ yaw: cam.yaw, pitch: cam.pitch });
                }
              } finally {
                if (prevDesc) Object.defineProperty(document, "pointerLockElement", prevDesc);
                else delete document.pointerLockElement;
              }
              return out;
            },
            { sx: stepX, sy: stepY, n: steps }
          );
          samples.push(...lockedSamples);
        } else {
          // Real Playwright mouse right-drag look (works smoothly even without OS pointer lock)
          const startX = Math.round(width * 0.5);
          const startY = Math.round(height * 0.5);
          await page.mouse.move(startX, startY);
          await page.mouse.down({ button: "right" });
          for (let i = 1; i <= steps; i++) {
            await page.mouse.move(startX + stepX * i, startY + stepY * i);
            await sleep(16);
            const cur = await page.evaluate(() => {
              const st = window.__SELUNECRAFT__.getState();
              return { yaw: st.yaw, pitch: st.pitch };
            });
            samples.push(cur);
          }
          await page.mouse.up({ button: "right" });
        }

        // Wait 3 frames for exponential look smoother to settle completely
        await sleep(80);
        const after = await page.evaluate(() => {
          const st = window.__SELUNECRAFT__.getState();
          return { yaw: st.yaw, pitch: st.pitch, hit: st.hit, hitBlock: st.hitBlock };
        });

        // Compute yaw step smoothness stats across drag samples
        const stepDeltas = [];
        for (let i = 1; i < samples.length; i++) {
          stepDeltas.push(Math.abs(samples[i].yaw - samples[i - 1].yaw));
        }
        const maxStep = stepDeltas.length ? Math.max(...stepDeltas) : 0;
        const avgStep = stepDeltas.length
          ? stepDeltas.reduce((a, b) => a + b, 0) / stepDeltas.length
          : 0;

        return send(200, {
          ok: true,
          mode: lookMode,
          before,
          after,
          deltaYaw: Number((after.yaw - before.yaw).toFixed(4)),
          deltaPitch: Number((after.pitch - before.pitch).toFixed(4)),
          maxStepRad: Number(maxStep.toFixed(4)),
          avgStepRad: Number(avgStep.toFixed(4)),
          hud: await readHud(),
        });
      }

      if (req.url === "/move") {
        const keyList = Array.isArray(body.keys)
          ? body.keys
          : String(body.keys || "KeyW")
              .split(",")
              .map((s) => s.trim())
              .filter(Boolean);
        const ms = Math.max(50, Math.min(10000, Number(body.ms || 800)));
        const before = await readHud();
        for (const k of keyList) await page.keyboard.down(k);
        await sleep(ms);
        for (const k of keyList) await page.keyboard.up(k);
        await sleep(80);
        const after = await readHud();
        const dist = Math.hypot(after.pos.x - before.pos.x, after.pos.z - before.pos.z);
        return send(200, {
          ok: true,
          keys: keyList,
          ms,
          distanceMoved: Number(dist.toFixed(3)),
          beforePos: before.pos,
          afterPos: after.pos,
          audioEventsDelta: (after.audioSummary?.eventsPlayed || 0) - (before.audioSummary?.eventsPlayed || 0),
          hud: after,
        });
      }

      if (req.url === "/press") {
        const key = String(body.key || "KeyT");
        await page.keyboard.press(key);
        await sleep(120);
        return send(200, { ok: true, key, hud: await readHud() });
      }

      if (req.url === "/click") {
        const button = body.button === "right" ? "right" : "left";
        const holdMs = Math.max(0, Math.min(20000, Number(body.holdMs || 0)));
        const x = Number(body.x ?? width / 2);
        const y = Number(body.y ?? height / 2);
        const lockedClick = Boolean(body.locked);
        const before = await readHud();
        if (lockedClick) {
          // Simulate a locked-pointer click directly on canvas (so hold-to-break / melee / place trigger)
          await page.evaluate(
            async ({ btn, hold }) => {
              const canvas = document.getElementById("gl-canvas");
              const prevDesc = Object.getOwnPropertyDescriptor(document, "pointerLockElement");
              Object.defineProperty(document, "pointerLockElement", {
                configurable: true,
                get: () => canvas,
              });
              try {
                canvas.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, cancelable: true, button: btn }));
                if (hold > 0) await new Promise((r) => setTimeout(r, hold));
                window.dispatchEvent(new MouseEvent("mouseup", { bubbles: true, cancelable: true, button: btn }));
              } finally {
                if (prevDesc) Object.defineProperty(document, "pointerLockElement", prevDesc);
                else delete document.pointerLockElement;
              }
            },
            { btn: button === "right" ? 2 : 0, hold: holdMs }
          );
        } else {
          await page.mouse.move(x, y);
          await page.mouse.down({ button });
          if (holdMs > 0) await sleep(holdMs);
          await page.mouse.up({ button });
        }
        await sleep(100);
        const after = await readHud();
        return send(200, {
          ok: true,
          button,
          holdMs,
          brokenDelta: (after.flags.broken || 0) - (before.flags.broken || 0),
          placedDelta: (after.flags.placed || 0) - (before.flags.placed || 0),
          audioEventsDelta: (after.audioSummary?.eventsPlayed || 0) - (before.audioSummary?.eventsPlayed || 0),
          hud: after,
        });
      }

      if (req.url === "/screenshot") {
        const out = String(body.out || "");
        if (!out) return send(400, { ok: false, error: "Missing out path" });
        fs.mkdirSync(path.dirname(out), { recursive: true });
        await page.screenshot({ path: out, type: "png" });
        const bytes = fs.statSync(out).size;
        return send(200, { ok: true, path: out, bytes });
      }

      if (req.url === "/eval") {
        const expr = String(body.expr || "null");
        const result = await page.evaluate((code) => {
          // eslint-disable-next-line no-eval
          return (0, eval)(`(${code})`);
        }, expr);
        return send(200, { ok: true, result });
      }

      if (req.url === "/stop") {
        send(200, { ok: true, stopped: true, consoleErrors, pageErrors });
        await shutdown();
        return;
      }

      send(404, { ok: false, error: `Unknown route: ${req.url}` });
    } catch (err) {
      send(500, { ok: false, error: String(err?.message || err) });
    }
  });

  ctrlServer.listen(ctrlPort, "127.0.0.1", () => {
    console.log(JSON.stringify({ ok: true, daemon: true, port: ctrlPort, url: targetUrl, gpuRenderer }));
  });

  process.on("SIGTERM", shutdown);
  process.on("SIGINT", shutdown);
}

async function main() {
  const { cmd, opts } = parseArgs(process.argv.slice(2));
  const port = Number(opts.port || 9101);

  if (cmd === "help" || cmd === "--help" || cmd === "-h") {
    console.log(
      "Usage: node agent-player.mjs <start|enter|hud|audio|look|move|press|click|screenshot|eval|stop> --port N [options]"
    );
    return;
  }

  if (cmd === "_daemon") {
    await runDaemon(opts);
    return;
  }

  if (cmd === "start") {
    const childArgs = [__filename, "_daemon", `--port=${port}`];
    for (const [k, v] of Object.entries(opts)) {
      if (k === "port") continue;
      if (v === true) childArgs.push(`--${k}`);
      else childArgs.push(`--${k}=${v}`);
    }
    const child = spawn(process.execPath, childArgs, {
      detached: true,
      stdio: "ignore",
    });
    child.unref();

    const deadline = Date.now() + 25000;
    while (Date.now() < deadline) {
      try {
        const r = await httpRequestJson(port, "/health", null, 2000);
        if (r.status === 200 && r.data.ok) {
          console.log(JSON.stringify({ ...r.data, pid: child.pid, port }, null, 2));
          return;
        }
      } catch {}
      await sleep(250);
    }
    console.error(JSON.stringify({ ok: false, error: "Timed out waiting for agent-player daemon" }));
    process.exit(1);
  }

  const routes = {
    enter: () => httpRequestJson(port, "/enter", {}),
    hud: () => httpRequestJson(port, "/hud"),
    audio: () => httpRequestJson(port, "/audio", { sampleMs: Number(opts["sample-ms"] || 600) }),
    look: () =>
      httpRequestJson(port, "/look", {
        dx: Number(opts.dx || 0),
        dy: Number(opts.dy || 0),
        steps: Number(opts.steps || 20),
        mode: String(opts.mode || "drag"),
      }),
    move: () =>
      httpRequestJson(port, "/move", {
        keys: String(opts.keys || "KeyW")
          .split(",")
          .map((s) => s.trim())
          .filter(Boolean),
        ms: Number(opts.ms || 800),
      }),
    press: () => httpRequestJson(port, "/press", { key: String(opts.key || "KeyT") }),
    click: () =>
      httpRequestJson(port, "/click", {
        button: String(opts.button || "left"),
        holdMs: Number(opts["hold-ms"] || 0),
        x: opts.x !== undefined ? Number(opts.x) : undefined,
        y: opts.y !== undefined ? Number(opts.y) : undefined,
        locked: Boolean(opts.locked),
      }),
    screenshot: () => httpRequestJson(port, "/screenshot", { out: String(opts.out || "") }),
    eval: () => httpRequestJson(port, "/eval", { expr: String(opts.expr || "null") }),
    stop: () => httpRequestJson(port, "/stop", {}),
  };

  if (!routes[cmd]) {
    console.error(`Unknown command: ${cmd}`);
    process.exit(2);
  }
  const resp = await routes[cmd]();
  console.log(JSON.stringify(resp.data, null, 2));
  if (resp.status >= 400 || resp.data?.ok === false) {
    process.exit(1);
  }
}

main().catch((err) => {
  console.error(JSON.stringify({ ok: false, error: String(err?.message || err) }));
  process.exit(1);
});
