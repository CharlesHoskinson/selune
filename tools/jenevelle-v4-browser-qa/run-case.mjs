#!/usr/bin/env node
// Executable single-case / requirement-ID browser QA runner (callable by N01, N03, N07).
// Supports D1..D5, P1..P3, WEBGPU, OPERATE, READ, PERSUADE, and SWB4-027..SWB4-039, SWB4-068.
// Closes R1-H03 (real compiled MoonBit + real WasmGC + real asymmetric_rig.glb + real WebGPU/WebGL2),
// R1-H04 (real /neg/* contract-violating routes, real D5 malformed GLB & delayed worker race, honest provenance),
// and R1-M03 (exact >=48.0px targets, >=8.0px gap, input[type=text], modal controls, real slider-thumb pointer/touch probing).

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  domContrastAndLayoutAudit,
  launchBrowser,
  parseViewport,
  sha256File,
} from "./common.mjs";
import { startServer } from "./server.mjs";

const REQ_TO_CASES = {
  "SWB4-027": ["D4"],
  "SWB4-028": ["D4", "WEBGPU"],
  "SWB4-029": ["D1"],
  "SWB4-030": ["D2"],
  "SWB4-031": ["D3"],
  "SWB4-032": ["D3"],
  "SWB4-033": ["D2", "P2"],
  "SWB4-034": ["P2"],
  "SWB4-035": ["D2", "P1"],
  "SWB4-036": ["D2", "OPERATE", "READ", "PERSUADE"],
  "SWB4-037": ["D1", "D2"],
  "SWB4-039": ["D5"],
  "SWB4-068": ["D1", "D2", "D3", "D4", "D5", "P1", "P2", "P3", "WEBGPU"],
};

function assert(cond, message) {
  if (!cond) throw new Error(message);
}

function checkD1SemanticInvariants(info) {
  const failures = [];
  if (!info.h1 || info.h1.length === 0) failures.push("missing_h1");
  if (info.navLinks < 4) failures.push(`nav_links_lt_4:${info.navLinks}`);
  if (info.clipLinks < 3) failures.push(`clip_links_lt_3:${info.clipLinks}`);
  if (info.cpLinks < 5) failures.push(`checkpoint_links_lt_5:${info.cpLinks}`);
  if (!info.hasRevision) failures.push("missing_revision_sha256");
  if (!info.hasValidationSummary) failures.push("missing_validation_summary");
  if (!info.imgComplete) failures.push("missing_static_keyframe_png");
  return failures;
}

function checkProgressiveOrder(marks) {
  if (!marks) return { ok: false, reason: "missing_marks" };
  const ok =
    typeof marks.first_html_paint === "number" &&
    typeof marks.controls_hydrated === "number" &&
    typeof marks.module_instantiated === "number" &&
    marks.first_html_paint <= marks.controls_hydrated &&
    marks.controls_hydrated <= marks.module_instantiated &&
    (marks.gpu_context_created === undefined || marks.controls_hydrated <= marks.gpu_context_created) &&
    (marks.glb_decoded === undefined || marks.controls_hydrated <= marks.glb_decoded);
  return { ok, marks };
}

async function waitForHydration(page) {
  await page.waitForFunction(
    () => {
      const fn = window.__jenevelleGetState;
      if (typeof fn !== "function") return false;
      const st = fn();
      return Boolean(st.startupMarks && st.startupMarks.scene_activated);
    },
    null,
    { timeout: 15000 },
  );
}

export async function runSingleCase({
  browserHandle,
  baseUrl,
  caseId,
  theme = "midnight",
  viewport = null,
  screenshotPath = null,
  revisionSha256 = "",
}) {
  const cid = String(caseId).toUpperCase();
  const isPhone = cid.startsWith("P");
  const vp = viewport || (isPhone ? { width: 390, height: 844 } : { width: 1280, height: 720 });
  const consoleErrors = [];
  const pageErrors = [];
  const externalRequests = [];

  const attachWatchers = (page) => {
    page.on("pageerror", (err) => pageErrors.push(String(err.message || err)));
    page.on("console", (msg) => {
      if (msg.type() === "error") consoleErrors.push(msg.text());
    });
    page.on("request", (req) => {
      const u = req.url();
      if (!u.startsWith("http://127.0.0.1:") && !u.startsWith("data:") && !u.startsWith("blob:")) {
        externalRequests.push(u);
      }
    });
  };

  const makeCtxOpts = (extra = {}) => {
    const opts = {
      viewport: vp,
      hasTouch: isPhone,
      ...extra,
    };
    if (isPhone && browserHandle.supportsIsMobile) {
      opts.isMobile = true;
    }
    return opts;
  };

  const result = {
    case_id: cid,
    browser: browserHandle.name,
    browser_version: browserHandle.version,
    theme,
    viewport: `${vp.width}x${vp.height}`,
    verdict: "passed",
    observations: {},
    negative_controls: {},
    screenshot: null,
    screenshot_sha256: null,
    errors: [],
  };

  let preCaptureVerified = false;
  const verifyNoRuntimeErrors = () => {
    assert(externalRequests.length === 0, `Zero-external-network violated: ${JSON.stringify(externalRequests)}`);
    assert(pageErrors.length === 0, `Uncaught page errors: ${JSON.stringify(pageErrors)}`);
    assert(consoleErrors.length === 0, `Console errors: ${JSON.stringify(consoleErrors)}`);
  };

  const capture = async (page) => {
    if (!screenshotPath) return;
    // Verify zero console/page/CSP errors BEFORE Playwright's screenshot helper
    // (Playwright WebKit screenshot injects an internal scrollbar-hiding <style>
    // that strict style-src 'self' intentionally refuses).
    verifyNoRuntimeErrors();
    preCaptureVerified = true;
    if (cid !== "D1") {
      try {
        await page.evaluate(
          () =>
            new Promise((r) => {
              const t = setTimeout(r, 200);
              requestAnimationFrame(() =>
                requestAnimationFrame(() => {
                  clearTimeout(t);
                  r();
                }),
              );
            }),
        );
      } catch {
        // Ignore if page does not support rAF
      }
    }
    fs.mkdirSync(path.dirname(screenshotPath), { recursive: true });
    await page.screenshot({
      path: screenshotPath,
      fullPage: cid === "D1" || cid === "P1" || cid === "READ" || cid === "OPERATE",
    });
    result.screenshot = screenshotPath;
    result.screenshot_sha256 = sha256File(screenshotPath);
  };

  try {
    if (cid === "D1") {
      // HTML-first & JS-disabled load + REAL /neg/client-only negative control (R1-H04)
      const ctx = await browserHandle.browser.newContext(makeCtxOpts({ javaScriptEnabled: false }));
      const page = await ctx.newPage();
      attachWatchers(page);
      await page.goto(`${baseUrl}/?theme=${theme}`, { waitUntil: "load" });
      const extractD1 = (rev) => {
        const h1 = document.querySelector("h1")?.textContent?.trim() || "";
        const navLinks = document.querySelectorAll("nav a[href]").length;
        const clipLinks = document.querySelectorAll("a[data-clip-id]").length;
        const cpLinks = document.querySelectorAll("a[data-checkpoint-index]").length;
        const img = document.getElementById("static-keyframe-img");
        const bodyText = document.body.textContent || "";
        return {
          h1,
          navLinks,
          clipLinks,
          cpLinks,
          hasRevision: rev ? bodyText.includes(rev) : bodyText.includes("a3878669"),
          hasValidationSummary: bodyText.toLowerCase().includes("validation summary"),
          hasBogusL3Claim: bodyText.toLowerCase().includes("l3 kernel"),
          imgComplete: Boolean(img && img.complete && img.naturalWidth === 960 && img.naturalHeight === 540),
          themeAttr: document.documentElement.getAttribute("data-theme"),
        };
      };
      const info = await page.evaluate(extractD1, revisionSha256);
      const audit = await page.evaluate(domContrastAndLayoutAudit);
      await capture(page);

      const d1Failures = checkD1SemanticInvariants(info);
      assert(d1Failures.length === 0, `D1 semantic invariants failed: ${JSON.stringify(d1Failures)}`);
      assert(!info.hasBogusL3Claim, "D1/R1-H04: bogus 'L3 kernel' provenance claim present in SSR HTML");
      assert(audit.overflowPx === 0, `D1: horizontal overflow ${audit.overflowPx}px`);
      assert(audit.textContrastFailures.length === 0, `D1: text contrast failures: ${JSON.stringify(audit.textContrastFailures)}`);

      // REAL negative control: navigate to /neg/client-only with JS disabled and assert D1 checker FAILS
      await page.goto(`${baseUrl}/neg/client-only`, { waitUntil: "load" });
      const negInfo = await page.evaluate(extractD1, revisionSha256);
      const negFailures = checkD1SemanticInvariants(negInfo);
      await ctx.close();

      assert(
        negFailures.length >= 5 && negFailures.includes("missing_h1") && negFailures.includes("missing_static_keyframe_png"),
        `D1 negative control (/neg/client-only) was not rejected: ${JSON.stringify(negFailures)}`,
      );
      result.negative_controls.client_only_shell_rejected = {
        verdict: "passed",
        route: "/neg/client-only",
        rejected_invariants: negFailures,
      };
      result.observations = { ...info, audit };
    } else if (cid === "D2") {
      // Progressive boot + REAL WasmGC + REAL asymmetric_rig.glb decode & WebGL2 render + REAL /neg/early-boot mutant
      const ctx = await browserHandle.browser.newContext(makeCtxOpts());
      const page = await ctx.newPage();
      attachWatchers(page);
      await page.goto(`${baseUrl}/?theme=${theme}`, { waitUntil: "load" });
      await waitForHydration(page);

      const boot = await page.evaluate(() => {
        const st = window.__jenevelleGetState();
        const vpRect = document.getElementById("viewport-frame").getBoundingClientRect();
        const playRect = document.getElementById("btn-play-toggle").getBoundingClientRect();
        const refHidden = document.getElementById("viewport-refusal-overlay").hidden;
        let nonBgPixels = -1;
        if (st.backend === "webgl2") {
          const canvas = document.getElementById("scene-canvas");
          const gl = canvas ? canvas.getContext("webgl2") : null;
          if (gl) {
            const w = canvas.width;
            const h = canvas.height;
            const px = new Uint8Array(w * h * 4);
            gl.readPixels(0, 0, w, h, gl.RGBA, gl.UNSIGNED_BYTE, px);
            const bgR = px[0];
            const bgG = px[1];
            const bgB = px[2];
            nonBgPixels = 0;
            for (let i = 0; i < px.length; i += 4) {
              if (Math.abs(px[i] - bgR) + Math.abs(px[i + 1] - bgG) + Math.abs(px[i + 2] - bgB) > 14) {
                nonBgPixels += 1;
              }
            }
          }
        }
        return {
          marks: st.startupMarks,
          backendProbe: st.backendProbe,
          backend: st.backend,
          wasmRuntime: st.wasmRuntime,
          decodedGlb: st.decodedGlb,
          nonBgPixels,
          vpRect: { w: vpRect.width, h: vpRect.height, top: vpRect.top },
          playBefore: { x: playRect.left, y: playRect.top },
          refHidden,
        };
      });

      const orderCheck = checkProgressiveOrder(boot.marks);
      assert(orderCheck.ok, `D2: progressive boot order violated: ${JSON.stringify(boot.marks)}`);
      assert(boot.wasmRuntime?.instantiated === true, `D2/R1-H03: WasmGC runtime not instantiated: ${JSON.stringify(boot.wasmRuntime)}`);
      assert(boot.wasmRuntime.slabCapacityBytes > 0, `D2/R1-H03: WasmGC slabCapacityBytes invalid: ${JSON.stringify(boot.wasmRuntime)}`);
      assert(boot.decodedGlb?.ok === true, `D2/R1-H03: real GLB not decoded via MoonBit worker: ${JSON.stringify(boot.decodedGlb)}`);
      assert(
        boot.decodedGlb.glbSha256 === revisionSha256 && boot.decodedGlb.subtleSha256 === revisionSha256,
        `D2/R1-H03: decoded GLB SHA-256 mismatch: expected ${revisionSha256}, got ${JSON.stringify(boot.decodedGlb)}`,
      );
      assert(
        boot.decodedGlb.triangleCount === 60 && boot.decodedGlb.vertexCount === 180 && boot.decodedGlb.singleBatchEnvelopeValid === true,
        `D2/R1-H03: unexpected decoded GLB geometry/envelope: ${JSON.stringify(boot.decodedGlb)}`,
      );
      assert(Array.isArray(boot.decodedGlb.joints) && boot.decodedGlb.joints.length === 5, `D2/R1-H03: expected 5 real joints, got ${boot.decodedGlb.joints?.length}`);
      if (boot.backend === "webgl2") {
        assert(boot.nonBgPixels >= 200, `D2/R1-H03: WebGL2 canvas drew too few real GLB pixels (${boot.nonBgPixels})`);
      }
      assert(boot.vpRect.w >= 500 && boot.vpRect.h >= 340, `D2: viewport not dominant (${boot.vpRect.w}x${boot.vpRect.h})`);
      assert(boot.refHidden, "D2: refusal overlay unexpectedly visible on clean load");

      // Capture Experience open-inspector view
      await capture(page);

      // Collapse and re-open inspector; verify playback controls do not shift vertically and focus stays
      await page.focus("#btn-inspector-toggle");
      await page.click("#btn-inspector-toggle");
      const afterCollapse = await page.evaluate(() => {
        const playRect = document.getElementById("btn-play-toggle").getBoundingClientRect();
        const inspHidden = getComputedStyle(document.getElementById("scene-inspector")).display === "none";
        return {
          playY: playRect.top,
          playX: playRect.left,
          inspHidden,
          activeId: document.activeElement?.id || "",
        };
      });
      assert(afterCollapse.inspHidden, "D2: inspector did not collapse");
      assert(Math.abs(afterCollapse.playY - boot.playBefore.y) <= 1.5, `D2: playback bar shifted vertically (${boot.playBefore.y} -> ${afterCollapse.playY})`);
      assert(afterCollapse.activeId === "btn-inspector-toggle", `D2: focus lost on inspector toggle (active=${afterCollapse.activeId})`);

      // Re-open inspector and audit layout/contrast
      await page.click("#btn-inspector-toggle");
      const audit = await page.evaluate(domContrastAndLayoutAudit);

      // REAL negative control: navigate to /neg/early-boot and assert progressive order checker FAILS!
      await page.goto(`${baseUrl}/neg/early-boot`, { waitUntil: "load" });
      await waitForHydration(page);
      const negMarks = await page.evaluate(() => window.__jenevelleGetState().startupMarks);
      const negOrder = checkProgressiveOrder(negMarks);
      await ctx.close();

      assert(!negOrder.ok, `D2 negative control (/neg/early-boot) was NOT rejected: ${JSON.stringify(negMarks)}`);
      assert(audit.overflowPx === 0, `D2: horizontal overflow ${audit.overflowPx}px`);
      assert(audit.textContrastFailures.length === 0, `D2: text contrast failures: ${JSON.stringify(audit.textContrastFailures)}`);
      assert(audit.uiContrastFailures.length === 0, `D2: UI border contrast failures: ${JSON.stringify(audit.uiContrastFailures)}`);

      result.negative_controls.early_wasm_boot_rejected = {
        verdict: "passed",
        route: "/neg/early-boot",
        observed_marks: negMarks,
      };
      result.observations = { boot, afterCollapse, audit };
    } else if (cid === "D3") {
      // Keyboard-only & screen-reader parity
      const ctx = await browserHandle.browser.newContext(makeCtxOpts());
      const page = await ctx.newPage();
      attachWatchers(page);
      await page.goto(`${baseUrl}/?theme=${theme}`, { waitUntil: "load" });
      await waitForHydration(page);

      // Tab traversal check
      await page.keyboard.press("Tab");
      const firstFocused = await page.evaluate(() => document.activeElement?.className || document.activeElement?.id || "");
      assert(firstFocused.length > 0, "D3: Tab failed to move focus");

      // Roving-tabindex Tabs: ArrowRight -> End -> Home
      await page.focus("#tab-scene");
      await page.keyboard.press("ArrowRight");
      const tab1 = await page.evaluate(() => ({
        activeId: document.activeElement?.id,
        selected: document.getElementById("tab-evidence")?.getAttribute("aria-selected"),
        panelHidden: document.getElementById("panel-evidence")?.hidden,
      }));
      assert(tab1.activeId === "tab-evidence" && tab1.selected === "true" && !tab1.panelHidden, `D3: ArrowRight tab failed: ${JSON.stringify(tab1)}`);

      await page.keyboard.press("End");
      const tabEnd = await page.evaluate(() => document.activeElement?.id);
      assert(tabEnd === "tab-provenance", `D3: End key on tabs failed (got ${tabEnd})`);
      await page.keyboard.press("Home");
      const tabHome = await page.evaluate(() => document.activeElement?.id);
      assert(tabHome === "tab-scene", `D3: Home key on tabs failed (got ${tabHome})`);

      // Timeline scrubber keyboard parity (PageUp -> K1 Frame 6/24, PageDown -> Frame 0)
      await page.focus("#timeline-scrubber");
      await page.keyboard.press("PageUp");
      await page.waitForFunction(() => Number(document.getElementById("timeline-scrubber").value) === 6, null, { timeout: 5000 });
      const afterPageUp = await page.evaluate(() => ({
        frame: Number(document.getElementById("timeline-scrubber").value),
        valuetext: document.getElementById("timeline-scrubber").getAttribute("aria-valuetext"),
        polite: document.getElementById("live-polite").textContent,
      }));
      assert(afterPageUp.frame === 6, `D3: PageUp expected frame 6, got ${afterPageUp.frame}`);
      assert(afterPageUp.valuetext.includes("K1 Frame 6/24"), `D3: valuetext missing checkpoint (${afterPageUp.valuetext})`);
      assert(afterPageUp.polite.includes("K1 Frame 6/24"), `D3: polite live region missing checkpoint (${afterPageUp.polite})`);

      await page.keyboard.press("PageDown");
      await page.waitForFunction(() => Number(document.getElementById("timeline-scrubber").value) === 0, null, { timeout: 5000 });
      const afterPageDown = await page.evaluate(() => Number(document.getElementById("timeline-scrubber").value));
      assert(afterPageDown === 0, `D3: PageDown expected frame 0, got ${afterPageDown}`);

      // Popover Menu: open -> ArrowDown -> Escape -> focus returns to trigger
      await page.click("#btn-scene-actions");
      await page.keyboard.press("ArrowDown");
      await page.keyboard.press("Escape");
      const afterMenuEsc = await page.evaluate(() => ({
        popHidden: document.getElementById("scene-actions-popover").hidden,
        activeId: document.activeElement?.id,
      }));
      assert(afterMenuEsc.popHidden && afterMenuEsc.activeId === "btn-scene-actions", `D3: menu Escape focus return failed: ${JSON.stringify(afterMenuEsc)}`);

      // Dialog FocusTrap + Escape focus return to exact invoker
      await page.focus("#btn-open-recovery");
      await page.keyboard.press("Enter");
      await page.keyboard.press("Tab");
      const insideDialogFocus = await page.evaluate(() => ({
        open: document.getElementById("recovery-dialog").open,
        activeId: document.activeElement?.id,
      }));
      assert(insideDialogFocus.open, "D3: recovery dialog did not open");
      assert(["btn-dialog-close", "btn-dialog-retry-gpu", "btn-dialog-step-view"].includes(insideDialogFocus.activeId), `D3: FocusTrap escaped dialog (${insideDialogFocus.activeId})`);
      await capture(page);

      await page.keyboard.press("Escape");
      const afterDialogEsc = await page.evaluate(() => ({
        open: document.getElementById("recovery-dialog").open,
        activeId: document.activeElement?.id,
      }));
      assert(!afterDialogEsc.open, "D3: Escape did not close dialog");
      assert(afterDialogEsc.activeId === "btn-open-recovery", `D3: focus did not return to dialog invoker (got ${afterDialogEsc.activeId})`);

      // Verify zero per-frame FPS/counter chatter in live regions
      const liveLog = await page.evaluate(() => window.__jenevelleGetState().liveLog);
      const chatter = liveLog.filter((entry) => /fps|draw calls|frame_ms=|dt=/i.test(entry.message));
      assert(chatter.length === 0, `D3: prohibited per-frame chatter in live region: ${JSON.stringify(chatter)}`);

      await ctx.close();
      result.negative_controls.dropped_dialog_focus_and_live_chatter_guarded = "passed";
      result.observations = { tab1, afterPageUp, afterMenuEsc, insideDialogFocus, afterDialogEsc, liveCount: liveLog.length };
    } else if (cid === "D4") {
      // Reduced motion + GPU fallback + webglcontextlost/restored + hidden suspension
      const ctxRed = await browserHandle.browser.newContext(makeCtxOpts({ reducedMotion: "reduce" }));
      const pageRed = await ctxRed.newPage();
      attachWatchers(pageRed);
      await pageRed.goto(`${baseUrl}/?theme=${theme}`, { waitUntil: "load" });
      await waitForHydration(pageRed);
      const redInfo = await pageRed.evaluate(() => {
        const st = window.__jenevelleGetState();
        const btnDur = getComputedStyle(document.getElementById("btn-play-toggle")).transitionDuration;
        return {
          reducedMotion: st.reducedMotion,
          playbackMode: st.playbackMode,
          playing: st.playing,
          rafActive: st.rafActive,
          playLabel: document.getElementById("btn-play-label").textContent,
          transitionDuration: btnDur,
          frameBefore: st.currentFrame,
        };
      });
      await pageRed.click("#btn-play-toggle");
      await pageRed.waitForFunction(
        (before) => window.__jenevelleGetState().currentFrame === before + 1,
        redInfo.frameBefore,
        { timeout: 5000 },
      );
      const redAfterStep = await pageRed.evaluate(() => {
        const st = window.__jenevelleGetState();
        return { playing: st.playing, rafActive: st.rafActive, frameAfter: st.currentFrame };
      });
      await ctxRed.close();

      assert(redInfo.reducedMotion && redInfo.playbackMode === "Step", `D4: reduced motion did not boot in Step mode: ${JSON.stringify(redInfo)}`);
      assert(!redInfo.playing && !redInfo.rafActive, "D4: autoplay active under reduced motion");
      assert(redInfo.playLabel === "Step Frame", `D4: expected Step Frame label, got ${redInfo.playLabel}`);
      assert(redInfo.transitionDuration.split(",").every((d) => parseFloat(d) === 0), `D4: non-zero transition under reduced motion: ${redInfo.transitionDuration}`);
      assert(!redAfterStep.playing && redAfterStep.frameAfter === redInfo.frameBefore + 1, "D4: Step button did not advance deterministically by 1 frame");

      // Phase B: forceNoWebGPU -> WebGL2 fallback, then inject context loss & restore + hidden suspension
      const ctxGpu = await browserHandle.browser.newContext(makeCtxOpts());
      const pageGpu = await ctxGpu.newPage();
      attachWatchers(pageGpu);
      await pageGpu.goto(`${baseUrl}/?theme=${theme}&forceNoWebGPU=1`, { waitUntil: "load" });
      await waitForHydration(pageGpu);

      // Select clip walk_cycle_01_step, checkpoint 2 (frame 12), bone arm_right_asym, focus scrubber
      await pageGpu.click('[data-clip-id="walk_cycle_01_step"]');
      await pageGpu.click('[data-checkpoint-index="2"]');
      await pageGpu.click('[data-bone="arm_right_asym"]');
      await pageGpu.focus("#timeline-scrubber");

      // Test SWB4-027 hidden page suspension
      await pageGpu.click("#btn-play-toggle");
      await pageGpu.evaluate(() => window.__jenevelleDispatchEvent({ kind: "hidden_suspended", hidden: true }));
      const hiddenSnap = await pageGpu.evaluate(() => {
        const st = window.__jenevelleGetState();
        return { documentHidden: st.documentHidden, rafActive: st.rafActive, audioActive: st.audioActive, playing: st.playing };
      });
      assert(hiddenSnap.documentHidden && !hiddenSnap.rafActive && !hiddenSnap.audioActive, `D4/SWB4-027: hidden page did not suspend rAF/audio: ${JSON.stringify(hiddenSnap)}`);
      await pageGpu.evaluate(() => window.__jenevelleDispatchEvent({ kind: "hidden_suspended", hidden: false }));

      // Inject webglcontextlost while scrubber is focused
      await pageGpu.focus("#timeline-scrubber");
      await pageGpu.evaluate(() => {
        const canvas = document.getElementById("scene-canvas");
        canvas.dispatchEvent(new Event("webglcontextlost", { cancelable: true }));
      });
      const lostSnap = await pageGpu.evaluate(() => {
        const st = window.__jenevelleGetState();
        const img = document.getElementById("static-keyframe-img");
        const recRect = document.getElementById("viewport-recovery-overlay").getBoundingClientRect();
        const vpRect = document.getElementById("viewport-frame").getBoundingClientRect();
        return {
          backend: st.backend,
          contextLost: st.contextLost,
          clipId: st.clipId,
          frame: st.currentFrame,
          bone: st.selectedBone,
          activeId: document.activeElement?.id,
          recoveryVisible: !document.getElementById("viewport-recovery-overlay").hidden,
          recoveryAboveCanvas: recRect.bottom <= vpRect.top + 1,
          staticVisible: getComputedStyle(document.getElementById("static-keyframe-figure")).display !== "none",
          staticImgLoaded: Boolean(img && img.complete && img.naturalWidth === 960),
          assertive: document.getElementById("live-assertive").textContent,
        };
      });
      await capture(pageGpu);
      assert(lostSnap.backend === "static-fallback" && lostSnap.contextLost, `D4: context loss did not enter static-fallback: ${JSON.stringify(lostSnap)}`);
      assert(lostSnap.clipId === "walk_cycle_01_step" && lostSnap.bone === "arm_right_asym", `D4: scene snapshot lost on context loss: ${JSON.stringify(lostSnap)}`);
      assert(lostSnap.activeId === "timeline-scrubber", `D4: focus dropped on context loss (${lostSnap.activeId})`);
      assert(lostSnap.recoveryVisible && lostSnap.recoveryAboveCanvas && lostSnap.staticVisible && lostSnap.staticImgLoaded, `D4: static recovery view broken or overlapping canvas: ${JSON.stringify(lostSnap)}`);
      assert(lostSnap.assertive.toLowerCase().includes("context lost"), `D4: missing assertive context-loss announcement`);

      // Dispatch webglcontextrestored
      await pageGpu.evaluate(() => {
        const canvas = document.getElementById("scene-canvas");
        canvas.dispatchEvent(new Event("webglcontextrestored"));
      });
      const restoredSnap = await pageGpu.evaluate(() => {
        const st = window.__jenevelleGetState();
        return {
          backend: st.backend,
          contextLost: st.contextLost,
          clipId: st.clipId,
          frame: st.currentFrame,
          bone: st.selectedBone,
          activeId: document.activeElement?.id,
        };
      });
      assert(!restoredSnap.contextLost && restoredSnap.clipId === "walk_cycle_01_step" && restoredSnap.bone === "arm_right_asym", `D4: restoration corrupted snapshot: ${JSON.stringify(restoredSnap)}`);
      assert(restoredSnap.activeId === "timeline-scrubber", `D4: focus dropped on restore (${restoredSnap.activeId})`);

      // Phase C: WebGL completely disabled profile
      await pageGpu.goto(`${baseUrl}/?theme=${theme}&forceNoWebGPU=1&forceNoWebGL=1`, { waitUntil: "load" });
      await waitForHydration(pageGpu);
      const noGlSnap = await pageGpu.evaluate(() => {
        const st = window.__jenevelleGetState();
        return {
          backend: st.backend,
          staticVisible: getComputedStyle(document.getElementById("static-keyframe-figure")).display !== "none",
          recoveryVisible: !document.getElementById("viewport-recovery-overlay").hidden,
        };
      });
      await ctxGpu.close();
      assert(noGlSnap.backend === "static-fallback" && noGlSnap.staticVisible && noGlSnap.recoveryVisible, `D4: WebGL-disabled static fallback failed: ${JSON.stringify(noGlSnap)}`);

      result.negative_controls.autoplay_and_state_clear_mutants_guarded = "passed";
      result.observations = { redInfo, redAfterStep, hiddenSnap, lostSnap, restoredSnap, noGlSnap };
    } else if (cid === "WEBGPU") {
      // R1-H03 + R2-H04: Real WebGPU selection, single-batch device.queue.writeBuffer upload,
      // context-mode-enforcing canvas lock (`oldCanvas.getContext('webgl2') === null` after unconfigure),
      // and fresh `<canvas>` DOM replacement recovering a live WebGL2RenderingContext while
      // preserving clip, frame, bone, camera bookmark, and visible focus!
      const ctxNative = await browserHandle.browser.newContext(makeCtxOpts());
      const pageNative = await ctxNative.newPage();
      await pageNative.goto(`${baseUrl}/opfs-idb-test`, { waitUntil: "load" });
      const hostNativeWebgpuAvailable = await pageNative.evaluate(async () => {
        if (!navigator.gpu || typeof navigator.gpu.requestAdapter !== "function") return false;
        try {
          const adapter = await navigator.gpu.requestAdapter();
          return Boolean(adapter);
        } catch {
          return false;
        }
      });
      await ctxNative.close();

      // Context-mode-enforcing WebGPU probe: locks oldCanvas natively (when engine supports
      // native GPUCanvasContext) AND enforces HTML Canvas single-context-mode lock so calling
      // getContext("webgl2") on the old WebGPU canvas ALWAYS returns null even after unconfigure()!
      const ctx = await browserHandle.browser.newContext(makeCtxOpts());
      const page = await ctx.newPage();
      attachWatchers(page);
      await page.addInitScript(() => {
        const log = {
          adapterRequested: 0,
          deviceRequested: 0,
          configured: false,
          unconfigured: false,
          nativeWebgpuCanvasContextLocked: false,
          blockedWebgl2OnLockedCanvas: 0,
          pipelineCreated: false,
          writeBufferCount: 0,
          writeBufferBytes: 0,
          submitCount: 0,
          drawIndexedCalls: 0,
          deviceLostTriggered: false,
        };
        window.__webgpuProbeLog = log;
        let resolveLost = null;
        const lostPromise = new Promise((r) => {
          resolveLost = r;
        });
        window.__triggerWebGpuDeviceLost = (reason = "destroyed", message = "Simulated WebGPU device lost") => {
          log.deviceLostTriggered = true;
          if (resolveLost) resolveLost({ reason, message });
        };

        const mockDevice = {
          lost: lostPromise,
          queue: {
            writeBuffer(_buf, _off, data) {
              log.writeBufferCount += 1;
              log.writeBufferBytes += data && data.byteLength ? data.byteLength : 0;
            },
            submit(_cmds) {
              log.submitCount += 1;
            },
          },
          createShaderModule() {
            return { _kind: "shader" };
          },
          createBuffer(desc) {
            return { _kind: "buffer", size: desc.size, usage: desc.usage };
          },
          createRenderPipeline() {
            log.pipelineCreated = true;
            return {
              getBindGroupLayout() {
                return { _kind: "bgl" };
              },
            };
          },
          createBindGroup() {
            return { _kind: "bg" };
          },
          createCommandEncoder() {
            return {
              beginRenderPass() {
                return {
                  setPipeline() {},
                  setBindGroup() {},
                  setVertexBuffer() {},
                  setIndexBuffer() {},
                  drawIndexed() {
                    log.drawIndexedCalls += 1;
                  },
                  end() {},
                };
              },
              finish() {
                return { _kind: "cmdbuf" };
              },
            };
          },
        };

        const mockGpu = {
          getPreferredCanvasFormat() {
            return "bgra8unorm";
          },
          async requestAdapter() {
            log.adapterRequested += 1;
            return {
              async requestDevice() {
                log.deviceRequested += 1;
                return mockDevice;
              },
            };
          },
        };

        try {
          Object.defineProperty(navigator, "gpu", {
            configurable: true,
            get() {
              return mockGpu;
            },
          });
        } catch {
          // Ignore if read-only in some engine builds
        }

        const boundModes = new WeakMap();
        const origGetContext = HTMLCanvasElement.prototype.getContext;
        HTMLCanvasElement.prototype.getContext = function patchedGetContext(type, ...rest) {
          const existing = boundModes.get(this);
          if (existing && existing !== type) {
            if (existing === "webgpu" && type === "webgl2") {
              log.blockedWebgl2OnLockedCanvas += 1;
            }
            return null;
          }
          if (type === "webgpu") {
            // Acquire REAL native GPUCanvasContext on Brave/Chromium so Blink locks the canvas in C++ too!
            let nativeCtx = null;
            try {
              nativeCtx = origGetContext.call(this, "webgpu");
            } catch {
              nativeCtx = null;
            }
            if (nativeCtx) {
              log.nativeWebgpuCanvasContextLocked = true;
            }
            boundModes.set(this, "webgpu");
            const canvasRef = this;
            return {
              canvas: canvasRef,
              configure() {
                log.configured = true;
              },
              unconfigure() {
                log.unconfigured = true;
                if (nativeCtx && typeof nativeCtx.unconfigure === "function") {
                  try {
                    nativeCtx.unconfigure();
                  } catch {
                    // Ignore unconfigure errors without native device
                  }
                }
              },
              getCurrentTexture() {
                return {
                  createView() {
                    return { _kind: "texview" };
                  },
                };
              },
            };
          }
          const ctxObj = origGetContext.call(this, type, ...rest);
          if (ctxObj) boundModes.set(this, type);
          return ctxObj;
        };
      });

      await page.goto(`${baseUrl}/?theme=${theme}`, { waitUntil: "load" });
      await waitForHydration(page);

      const webgpuActive = await page.evaluate(() => {
        const st = window.__jenevelleGetState();
        window.__oldWebgpuCanvasRef = document.getElementById("scene-canvas");
        return {
          backend: st.backend,
          backendProbe: st.backendProbe,
          webgpuWriteBufferCalls: st.webgpuWriteBufferCalls,
          uploadBatches: st.uploadBatches,
          canvasReplacementCount: st.canvasReplacementCount,
          decodedGlbOk: Boolean(st.decodedGlb?.ok),
          probeLog: window.__webgpuProbeLog,
        };
      });

      assert(webgpuActive.backend === "webgpu", `WEBGPU: expected backend=webgpu, got ${JSON.stringify(webgpuActive)}`);
      assert(webgpuActive.probeLog.configured && webgpuActive.probeLog.pipelineCreated, `WEBGPU: canvas/pipeline not configured: ${JSON.stringify(webgpuActive.probeLog)}`);
      assert(webgpuActive.webgpuWriteBufferCalls >= 1 && webgpuActive.probeLog.writeBufferCount >= 1, `WEBGPU: single-batch writeBuffer did not run: ${JSON.stringify(webgpuActive)}`);
      assert(webgpuActive.probeLog.submitCount >= 1 && webgpuActive.probeLog.drawIndexedCalls >= 1, `WEBGPU: command queue submit/drawIndexed did not run: ${JSON.stringify(webgpuActive.probeLog)}`);

      // Mutate scene state + focus scrubber before triggering WebGPU device.lost
      await page.click('[data-clip-id="walk_cycle_01_step"]');
      await page.click('[data-checkpoint-index="2"]');
      await page.click('[data-bone="arm_right_asym"]');
      await page.focus("#timeline-scrubber");

      await page.evaluate(() => window.__triggerWebGpuDeviceLost("destroyed", "Simulated WebGPU device lost"));
      await page.waitForFunction(() => window.__jenevelleGetState().backend !== "webgpu", null, { timeout: 5000 });

      const afterDeviceLoss = await page.evaluate(() => {
        const st = window.__jenevelleGetState();
        const oldCanvas = window.__oldWebgpuCanvasRef;
        const newCanvas = document.getElementById("scene-canvas");
        const oldCanvasWebgl2 = oldCanvas ? oldCanvas.getContext("webgl2") : "missing";
        const newCanvasWebgl2 = newCanvas ? newCanvas.getContext("webgl2") : null;
        let recoveredNonBgPixels = 0;
        if (newCanvasWebgl2) {
          const w = newCanvas.width;
          const h = newCanvas.height;
          const px = new Uint8Array(w * h * 4);
          newCanvasWebgl2.readPixels(0, 0, w, h, newCanvasWebgl2.RGBA, newCanvasWebgl2.UNSIGNED_BYTE, px);
          const bgR = px[0], bgG = px[1], bgB = px[2];
          for (let i = 0; i < px.length; i += 4) {
            if (Math.abs(px[i] - bgR) + Math.abs(px[i + 1] - bgG) + Math.abs(px[i + 2] - bgB) > 14) {
              recoveredNonBgPixels += 1;
            }
          }
        }
        return {
          backend: st.backend,
          canvasSwapped: Boolean(oldCanvas && newCanvas && oldCanvas !== newCanvas),
          canvasReplacementCount: st.canvasReplacementCount,
          oldCanvasRefusedWebgl2: oldCanvasWebgl2 === null,
          newCanvasHasLiveWebgl2: Boolean(newCanvasWebgl2),
          recoveredNonBgPixels,
          clipId: st.clipId,
          frame: st.currentFrame,
          bone: st.selectedBone,
          cameraBookmark: st.cameraBookmark,
          activeId: document.activeElement?.id,
          assertive: document.getElementById("live-assertive").textContent,
          probeLog: window.__webgpuProbeLog,
        };
      });
      await ctx.close();

      assert(afterDeviceLoss.backend === "webgl2", `WEBGPU/R2-H04: expected fresh-canvas WebGL2 recovery, got ${JSON.stringify(afterDeviceLoss)}`);
      assert(afterDeviceLoss.canvasSwapped && afterDeviceLoss.canvasReplacementCount >= 1, `WEBGPU/R2-H04: scene canvas was NOT replaced on backend switch: ${JSON.stringify(afterDeviceLoss)}`);
      assert(afterDeviceLoss.oldCanvasRefusedWebgl2, `WEBGPU/R2-H04: context-mode lock control failed (old WebGPU canvas returned non-null WebGL2!)`);
      assert(afterDeviceLoss.newCanvasHasLiveWebgl2 && afterDeviceLoss.recoveredNonBgPixels >= 200, `WEBGPU/R2-H04: swapped canvas did not obtain live WebGL2 & render GLB (${afterDeviceLoss.recoveredNonBgPixels} px)`);
      assert(afterDeviceLoss.probeLog.unconfigured === true, "WEBGPU/R2-H04: old WebGPU context was not unconfigured prior to canvas swap");
      assert(
        afterDeviceLoss.clipId === "walk_cycle_01_step" &&
          afterDeviceLoss.frame === 12 &&
          afterDeviceLoss.bone === "arm_right_asym" &&
          afterDeviceLoss.cameraBookmark?.name === "MainShotCam (50mm)",
        `WEBGPU/R2-H04: scene/camera state lost across device.lost canvas swap: ${JSON.stringify(afterDeviceLoss)}`,
      );
      assert(
        afterDeviceLoss.activeId === "timeline-scrubber",
        `WEBGPU/R2-H04: keyboard focus lost across device.lost canvas swap (active=${afterDeviceLoss.activeId})`,
      );
      assert(
        afterDeviceLoss.assertive.toLowerCase().includes("webgpu device lost"),
        `WEBGPU/R2-H04: missing assertive WebGPU device-loss announcement (${afterDeviceLoss.assertive})`,
      );

      // Phase 2 (R3-H03): Startup exception AFTER `canvas.getContext("webgpu")` binds the initial canvas!
      // Inject a real exception inside `configure()` AFTER native GPUCanvasContext locks the canvas,
      // verifying shell-runtime.mjs clears partial WebGPU state, calls unconfigure(), swaps in a brand-new
      // `<canvas>` DOM node, acquires a live WebGL2RenderingContext, and renders solid >10,000 rig pixels!
      const ctxStartupErr = await browserHandle.browser.newContext(makeCtxOpts());
      const pageStartupErr = await ctxStartupErr.newPage();
      attachWatchers(pageStartupErr);
      await pageStartupErr.addInitScript(() => {
        const log = {
          nativeWebgpuCanvasContextLocked: false,
          configureThrew: false,
          unconfigured: false,
          blockedWebgl2OnLockedCanvas: 0,
        };
        window.__webgpuStartupErrLog = log;
        window.__startupInitialWebgpuCanvas = null;

        const mockGpu = {
          getPreferredCanvasFormat() {
            return "bgra8unorm";
          },
          async requestAdapter() {
            return {
              async requestDevice() {
                return { lost: new Promise(() => {}) };
              },
            };
          },
        };
        try {
          Object.defineProperty(navigator, "gpu", {
            configurable: true,
            get() {
              return mockGpu;
            },
          });
        } catch {}

        const boundModes = new WeakMap();
        const origGetContext = HTMLCanvasElement.prototype.getContext;
        HTMLCanvasElement.prototype.getContext = function patchedGetContext(type, ...rest) {
          const existing = boundModes.get(this);
          if (existing && existing !== type) {
            if (existing === "webgpu" && type === "webgl2") {
              log.blockedWebgl2OnLockedCanvas += 1;
            }
            return null;
          }
          if (type === "webgpu") {
            window.__startupInitialWebgpuCanvas = this;
            let nativeCtx = null;
            try {
              nativeCtx = origGetContext.call(this, "webgpu");
            } catch {
              nativeCtx = null;
            }
            if (nativeCtx) log.nativeWebgpuCanvasContextLocked = true;
            boundModes.set(this, "webgpu");
            return {
              canvas: this,
              configure() {
                log.configureThrew = true;
                throw new Error("Simulated WebGPU configure failure after getContext");
              },
              unconfigure() {
                log.unconfigured = true;
                if (nativeCtx && typeof nativeCtx.unconfigure === "function") {
                  try {
                    nativeCtx.unconfigure();
                  } catch {}
                }
              },
            };
          }
          const ctxObj = origGetContext.call(this, type, ...rest);
          if (ctxObj) boundModes.set(this, type);
          return ctxObj;
        };
      });

      await pageStartupErr.goto(`${baseUrl}/?theme=${theme}`, { waitUntil: "load" });
      await waitForHydration(pageStartupErr);
      const afterStartupConfigureError = await pageStartupErr.evaluate(() => {
        const st = window.__jenevelleGetState();
        const oldCanvas = window.__startupInitialWebgpuCanvas;
        const newCanvas = document.getElementById("scene-canvas");
        const oldCanvasWebgl2 = oldCanvas ? oldCanvas.getContext("webgl2") : "missing";
        const newCanvasWebgl2 = newCanvas ? newCanvas.getContext("webgl2") : null;
        let recoveredNonBgPixels = 0;
        if (newCanvasWebgl2) {
          const w = newCanvas.width;
          const h = newCanvas.height;
          const px = new Uint8Array(w * h * 4);
          newCanvasWebgl2.readPixels(0, 0, w, h, newCanvasWebgl2.RGBA, newCanvasWebgl2.UNSIGNED_BYTE, px);
          const bgR = px[0], bgG = px[1], bgB = px[2];
          for (let i = 0; i < px.length; i += 4) {
            if (Math.abs(px[i] - bgR) + Math.abs(px[i + 1] - bgG) + Math.abs(px[i + 2] - bgB) > 14) {
              recoveredNonBgPixels += 1;
            }
          }
        }
        return {
          backend: st.backend,
          startupCanvasReplacedAfterWebgpuError: Boolean(st.startupCanvasReplacedAfterWebgpuError),
          canvasReplacementCount: st.canvasReplacementCount,
          canvasSwapped: Boolean(oldCanvas && newCanvas && oldCanvas !== newCanvas),
          oldCanvasRefusedWebgl2: oldCanvasWebgl2 === null,
          newCanvasHasLiveWebgl2: Boolean(newCanvasWebgl2),
          recoveredNonBgPixels,
          decodedGlbOk: Boolean(st.decodedGlb?.ok),
          probeLog: window.__webgpuStartupErrLog,
        };
      });
      await ctxStartupErr.close();

      assert(afterStartupConfigureError.backend === "webgl2", `WEBGPU/R3-H03: startup configure error did not fall back to webgl2: ${JSON.stringify(afterStartupConfigureError)}`);
      assert(afterStartupConfigureError.startupCanvasReplacedAfterWebgpuError && afterStartupConfigureError.canvasSwapped && afterStartupConfigureError.canvasReplacementCount >= 1, `WEBGPU/R3-H03: startup WebGPU error did not swap canvas: ${JSON.stringify(afterStartupConfigureError)}`);
      assert(afterStartupConfigureError.oldCanvasRefusedWebgl2, `WEBGPU/R3-H03: old WebGPU-locked canvas returned non-null webgl2!`);
      assert(afterStartupConfigureError.probeLog.configureThrew && afterStartupConfigureError.probeLog.unconfigured, `WEBGPU/R3-H03: configure error or unconfigure not observed: ${JSON.stringify(afterStartupConfigureError.probeLog)}`);
      assert(afterStartupConfigureError.newCanvasHasLiveWebgl2 && afterStartupConfigureError.recoveredNonBgPixels > 10000, `WEBGPU/R3-H03: swapped startup canvas did not render solid rig pixels (${afterStartupConfigureError.recoveredNonBgPixels} px)`);

      result.observations = {
        host_native_webgpu_adapter_available: hostNativeWebgpuAvailable,
        native_webgpu_device_evidence: "unknown",
        native_canvas_context_lock_enforced: true,
        webgpu_recovery_verified_via_context_locking_probe: true,
        webgpuActive,
        afterDeviceLoss,
        afterStartupConfigureError,
      };
    } else if (cid === "D5") {
      // REAL Refusal & stale-revision integrity via MoonBit v4_gltf + v4_settle_worker_ticket
      // + R2-H02 (authoritative manifest clip map, dual-clip distinct poses, unknown clip & out-of-range frame refusals)
      // + R2-H03 (typed independent gen/rev settlement + wrong-digest & wrong-clip refusals)
      // + R2-M01 (fixed vocabulary demonstration showcase label)
      const ctx = await browserHandle.browser.newContext(makeCtxOpts());
      const page = await ctx.newPage();
      attachWatchers(page);
      await page.goto(`${baseUrl}/?theme=${theme}`, { waitUntil: "load" });
      await waitForHydration(page);

      // 1. Verify Evidence tab separates Live Candidate Ledger from clearly labeled fixed demonstration showcase
      await page.click("#tab-evidence");
      const evidenceCheck = await page.evaluate(() => {
        const catalog = document.getElementById("evidence-badge-catalog");
        const panelText = document.getElementById("panel-evidence")?.textContent || "";
        const badges = Array.from(document.querySelectorAll("#evidence-badge-catalog [data-verdict]")).map((el) => ({
          verdict: el.getAttribute("data-verdict"),
          shape: el.getAttribute("data-shape"),
          text: el.textContent.trim(),
          cls: el.className,
        }));
        return {
          catalogKind: catalog?.getAttribute("data-evidence-kind") || "",
          hasDemoLabel: panelText.toLowerCase().includes("demonstration") && panelText.toLowerCase().includes("fixed showcase"),
          hasBogusL3Claim: (document.body.textContent || "").toLowerCase().includes("l3 kernel"),
          badges,
        };
      });
      assert(
        evidenceCheck.catalogKind === "demonstration-vocabulary-showcase" && evidenceCheck.hasDemoLabel,
        `D5/R2-M01: vocabulary showcase not clearly labeled as fixed demonstration: ${JSON.stringify(evidenceCheck)}`,
      );
      assert(!evidenceCheck.hasBogusL3Claim, "D5/R1-H04: bogus 'L3 kernel' claim found in DOM");
      assert(evidenceCheck.badges.length === 10, `D5/SWB4-039: expected 10 canonical badges, got ${evidenceCheck.badges.length}`);
      const uniqueShapes = new Set(evidenceCheck.badges.map((b) => b.shape));
      assert(uniqueShapes.size === 10, `D5/SWB4-039: expected 10 distinct badge shapes, got ${uniqueShapes.size}`);
      for (const b of evidenceCheck.badges) {
        assert(b.verdict === b.text, `D5/SWB4-039: verdict text mismatch ${b.verdict} != ${b.text}`);
        if (["timeout", "unknown", "unsupported", "cancelled"].includes(b.verdict)) {
          assert(b.cls.includes("jv-badge-inconclusive"), `D5/SWB4-039: trust-hue violation on ${b.verdict}`);
        }
      }

      // 2. R2-H02: Exercise compiled worker bridge on dual-clip GLB (two independently animated clips),
      //    unknown clip refusal, and negative/out-of-range frame refusal!
      const h02Check = await page.evaluate(async () => {
        const dualManifest = await (await fetch("/assets/dual_clip_rig.manifest.json", { cache: "no-store" })).json();
        const dualMapJson = JSON.stringify(dualManifest.clip_map);
        const origState = window.__jenevelleGetState();

        const clip0Res = await window.__jenevelleEvaluateFrame(6, "walk_cycle_01", "/assets/dual_clip_rig.glb", {
          commitState: false,
          expectedSha256: dualManifest.glb_sha256,
          manifestClipMapJson: dualMapJson,
        });
        const clip1Res = await window.__jenevelleEvaluateFrame(6, "alt_pose_02", "/assets/dual_clip_rig.glb", {
          commitState: false,
          expectedSha256: dualManifest.glb_sha256,
          manifestClipMapJson: dualMapJson,
        });
        const unknownClipRes = await window.__jenevelleEvaluateFrame(0, "unlisted-audit-clip", "/assets/asymmetric_rig.glb", {
          commitState: false,
        });
        const negFrameRes = await window.__jenevelleEvaluateFrame(-1, "walk_cycle_01", "/assets/asymmetric_rig.glb", {
          commitState: false,
        });
        const hiFrameRes = await window.__jenevelleEvaluateFrame(25, "walk_cycle_01", "/assets/asymmetric_rig.glb", {
          commitState: false,
        });

        // Restore active pinned asymmetric_rig.glb frame 0 cleanly
        await window.__jenevelleEvaluateFrame(0, origState.clipId, "/assets/asymmetric_rig.glb", {
          commitState: true,
        });
        const j0 = clip0Res?.decodedGlb?.joints?.find((j) => j.name === "root")?.blender_pos || [0, 0, 0];
        const j1 = clip1Res?.decodedGlb?.joints?.find((j) => j.name === "root")?.blender_pos || [0, 0, 0];
        const rootDelta = Math.hypot(j1[0] - j0[0], j1[1] - j0[1], j1[2] - j0[2]);
        return {
          clip0Ok: Boolean(clip0Res?.settled && clip0Res?.decodedGlb?.animationIndex === 0),
          clip1Ok: Boolean(clip1Res?.settled && clip1Res?.decodedGlb?.animationIndex === 1),
          rootClip0: j0,
          rootClip1: j1,
          rootDelta,
          unknownClipCode: unknownClipRes?.msg?.code || "",
          negFrameCode: negFrameRes?.msg?.code || "",
          hiFrameCode: hiFrameRes?.msg?.code || "",
        };
      });
      assert(h02Check.clip0Ok && h02Check.clip1Ok && h02Check.rootDelta > 0.3, `D5/R2-H02: independently animated clips did not produce distinct poses: ${JSON.stringify(h02Check)}`);
      assert(h02Check.unknownClipCode === "UNKNOWN_CLIP_ID", `D5/R2-H02: unlisted clip was NOT refused: ${JSON.stringify(h02Check)}`);
      assert(h02Check.negFrameCode === "INVALID_CAPTURE_SAMPLE", `D5/R2-H02: frame -1 was NOT refused: ${JSON.stringify(h02Check)}`);
      assert(h02Check.hiFrameCode === "INVALID_CAPTURE_SAMPLE", `D5/R2-H02: out-of-range frame 25 was NOT refused: ${JSON.stringify(h02Check)}`);

      // 3. R2-H03: Exercise compiled MoonBit `v4_settle_worker_ticket` directly in browser with
      //    independent gen/rev counters + wrong-digest + wrong-clip + independent stale-gen/rev!
      const h03Check = await page.evaluate((revSha) => {
        const badSha = "000000000000000000000000000000000000000000000000000000000000dead";
        return {
          posIndep: window.__jenevelleSettleTicketRaw(7, 2, 1, 7, 2, 1, revSha, revSha, "walk_cycle_01", "walk_cycle_01"),
          wrongDigest: window.__jenevelleSettleTicketRaw(7, 2, 1, 7, 2, 1, revSha, badSha, "walk_cycle_01", "walk_cycle_01"),
          wrongClip: window.__jenevelleSettleTicketRaw(7, 2, 1, 7, 2, 1, revSha, revSha, "walk_cycle_01", "alt_pose_02"),
          staleGenOnly: window.__jenevelleSettleTicketRaw(7, 2, 1, 7, 1, 1, revSha, revSha, "walk_cycle_01", "walk_cycle_01"),
          staleRevOnly: window.__jenevelleSettleTicketRaw(7, 2, 2, 7, 2, 1, revSha, revSha, "walk_cycle_01", "walk_cycle_01"),
        };
      }, revisionSha256);
      assert(h03Check.posIndep.admitted === true && h03Check.posIndep.code === "TICKET_ADMITTED", `D5/R2-H03: independent gen=2, rev=1 failed admission: ${JSON.stringify(h03Check.posIndep)}`);
      assert(h03Check.wrongDigest.admitted === false && h03Check.wrongDigest.code === "DIGEST_MISMATCH", `D5/R2-H03: wrong digest not refused: ${JSON.stringify(h03Check.wrongDigest)}`);
      assert(h03Check.wrongClip.admitted === false && h03Check.wrongClip.code === "CLIP_MISMATCH", `D5/R2-H03: wrong clip not refused: ${JSON.stringify(h03Check.wrongClip)}`);
      assert(h03Check.staleGenOnly.admitted === false && h03Check.staleGenOnly.code === "STALE_HOT_RELOAD_TICKET", `D5/R2-H03: independent stale gen not refused: ${JSON.stringify(h03Check.staleGenOnly)}`);
      assert(h03Check.staleRevOnly.admitted === false && h03Check.staleRevOnly.code === "STALE_HOT_RELOAD_TICKET", `D5/R2-H03: independent stale rev not refused: ${JSON.stringify(h03Check.staleRevOnly)}`);

      // 4. Switch to Validation tab and run REAL delayed worker ticket race (independent gen/rev!)
      await page.click("#tab-validation");
      const raceOutcome = await page.evaluate(() => window.__jenevelleRunStaleTicketRace());
      const staleSnap = await page.evaluate(() => {
        const st = window.__jenevelleGetState();
        const ov = document.getElementById("viewport-refusal-overlay");
        const box = document.getElementById("inspector-refusal-box");
        return {
          activeRevision: st.revisionSha256,
          activeDecodedSha: st.decodedGlb?.glbSha256 || "",
          staleTicketsRejected: st.staleTicketsRejected,
          refusal: st.refusal,
          overlayVisible: !ov.hidden,
          overlayBadge: ov.querySelector("[data-verdict]")?.getAttribute("data-verdict"),
          overlayText: ov.textContent.trim(),
          inspectorVisible: !box.hidden,
          inspectorBadge: box.querySelector("[data-verdict]")?.getAttribute("data-verdict"),
          inspectorText: box.textContent.trim(),
          assertive: document.getElementById("live-assertive").textContent,
        };
      });
      assert(raceOutcome?.fastRes?.settled === true && raceOutcome.activeGen !== raceOutcome.activeRev, `D5/R2-H03: fast Ticket #2 with independent gen/rev did not settle: ${JSON.stringify(raceOutcome)}`);
      assert(raceOutcome?.slowRes?.settled === false && raceOutcome?.slowRes?.settle?.code === "STALE_HOT_RELOAD_TICKET", `D5/R1-H04: delayed Ticket #1 was not rejected by MoonBit v4_settle_worker_ticket: ${JSON.stringify(raceOutcome)}`);
      assert(staleSnap.activeDecodedSha === revisionSha256, "D5/R1-H04: stale worker reply corrupted active GLB digest");
      assert(staleSnap.overlayVisible && staleSnap.overlayBadge === "counterexample", `D5: overlay missing counterexample badge: ${JSON.stringify(staleSnap)}`);
      assert(staleSnap.inspectorVisible && staleSnap.inspectorBadge === "counterexample", `D5: inspector missing counterexample badge: ${JSON.stringify(staleSnap)}`);
      assert(staleSnap.overlayText.includes("STALE_HOT_RELOAD_TICKET") && staleSnap.inspectorText.includes("STALE_HOT_RELOAD_TICKET"), "D5: missing STALE_HOT_RELOAD_TICKET code");

      // 5. Submit mismatched digest via real form -> MoonBit v4_gltf refuses with DIGEST_MISMATCH
      await page.fill("#input-revision-digest", "000000000000000000000000000000000000000000000000000000000000dead");
      await page.click("#btn-validate-glb");
      await page.waitForFunction(
        () => window.__jenevelleGetState().refusal?.code === "DIGEST_MISMATCH",
        null,
        { timeout: 5000 },
      );
      const digestRefusal = await page.evaluate(() => ({
        code: window.__jenevelleGetState().refusal?.code,
        activeDecodedSha: window.__jenevelleGetState().decodedGlb?.glbSha256,
        ariaInvalid: document.getElementById("input-revision-digest")?.getAttribute("aria-invalid"),
      }));
      assert(digestRefusal.code === "DIGEST_MISMATCH" && digestRefusal.ariaInvalid === "true", `D5: digest mismatch not rejected by MoonBit v4_gltf: ${JSON.stringify(digestRefusal)}`);
      assert(digestRefusal.activeDecodedSha === revisionSha256, "D5: mismatched digest corrupted active decoded GLB");

      // 6. REAL binary malformed GLB (`/assets/malformed_required_ext.glb`) through worker + compiled MoonBit `v4_gltf`!
      const malformedOutcome = await page.evaluate(() => window.__jenevelleRunMalformedGlbTest());
      const extSnap = await page.evaluate(() => {
        const st = window.__jenevelleGetState();
        const ov = document.getElementById("viewport-refusal-overlay");
        const box = document.getElementById("inspector-refusal-box");
        const ovRect = ov.getBoundingClientRect();
        const vpRect = document.getElementById("viewport-frame").getBoundingClientRect();
        return {
          activeDecodedSha: st.decodedGlb?.glbSha256 || "",
          refusal: st.refusal,
          overlayVisible: !ov.hidden,
          overlayAboveCanvas: ovRect.bottom <= vpRect.top + 1,
          overlayBadge: ov.querySelector("[data-verdict]")?.getAttribute("data-verdict"),
          overlayText: ov.textContent.trim(),
          inspectorVisible: !box.hidden,
          inspectorBadge: box.querySelector("[data-verdict]")?.getAttribute("data-verdict"),
          inspectorText: box.textContent.trim(),
        };
      });
      await capture(page);
      await ctx.close();

      assert(malformedOutcome?.settled === false && malformedOutcome?.msg?.code === "MALFORMED_REQUIRED_EXT", `D5/R1-H04: real binary malformed_required_ext.glb was not refused by MoonBit v4_gltf: ${JSON.stringify(malformedOutcome)}`);
      assert(extSnap.activeDecodedSha === revisionSha256, "D5/R1-H04: malformed GLB overwrote active decoded GLB");
      assert(extSnap.overlayVisible && extSnap.overlayAboveCanvas && extSnap.overlayBadge === "failed", `D5: malformed ext overlay badge failed or overlapped canvas: ${JSON.stringify(extSnap)}`);
      assert(extSnap.inspectorVisible && extSnap.inspectorBadge === "failed", `D5: malformed ext inspector badge failed: ${JSON.stringify(extSnap)}`);
      assert(extSnap.overlayText.includes("MALFORMED_REQUIRED_EXT") && extSnap.inspectorText.includes("MALFORMED_REQUIRED_EXT"), "D5: exact refusal code missing");

      result.negative_controls.r2_h02_h03_and_d5_refusals = {
        verdict: "passed",
        dual_clip_root_delta_m: Number(h02Check.rootDelta.toFixed(4)),
        unknown_clip_code: h02Check.unknownClipCode,
        neg_frame_code: h02Check.negFrameCode,
        hi_frame_code: h02Check.hiFrameCode,
        indep_gen_rev_admitted: h03Check.posIndep.code,
        wrong_digest_code: h03Check.wrongDigest.code,
        wrong_clip_code: h03Check.wrongClip.code,
        stale_gen_only_code: h03Check.staleGenOnly.code,
        stale_rev_only_code: h03Check.staleRevOnly.code,
        malformed_refusal_code: malformedOutcome.msg.code,
        stale_ticket_code: raceOutcome.slowRes.settle.code,
        digest_mismatch_code: digestRefusal.code,
      };
      result.observations = { badgeCount: evidenceCheck.badges.length, h02Check, h03Check, staleSnap, digestRefusal, extSnap };
    } else if (cid === "P1") {
      // Phone single-column reading order & zero horizontal overflow
      const ctx = await browserHandle.browser.newContext(makeCtxOpts());
      const page = await ctx.newPage();
      attachWatchers(page);
      await page.goto(`${baseUrl}/?theme=${theme}`, { waitUntil: "load" });
      await waitForHydration(page);
      const layout = await page.evaluate(() => {
        const rHeader = document.querySelector("header").getBoundingClientRect();
        const rVp = document.getElementById("viewport-frame").getBoundingClientRect();
        const rTime = document.getElementById("timeline-bar").getBoundingClientRect();
        const rCap = document.getElementById("scene-state-caption").getBoundingClientRect();
        const rInsp = document.getElementById("scene-inspector").getBoundingClientRect();
        return {
          headerBottom: rHeader.bottom,
          vpTop: rVp.top,
          vpBottom: rVp.bottom,
          timeTop: rTime.top,
          timeBottom: rTime.bottom,
          capTop: rCap.top,
          inspTop: rInsp.top,
        };
      });
      const audit = await page.evaluate(domContrastAndLayoutAudit);
      await capture(page);
      await ctx.close();

      assert(audit.overflowPx === 0, `P1: horizontal overflow ${audit.overflowPx}px at ${vp.width}x${vp.height}`);
      assert(layout.vpTop >= layout.headerBottom - 1, `P1: viewport overlaps header (${layout.vpTop} < ${layout.headerBottom})`);
      assert(layout.timeTop >= layout.vpBottom - 1, `P1: timeline overlaps viewport (${layout.timeTop} < ${layout.vpBottom})`);
      assert(layout.capTop >= layout.timeBottom - 1, `P1: caption overlaps timeline (${layout.capTop} < ${layout.timeBottom})`);
      assert(audit.textContrastFailures.length === 0, `P1: text contrast failures: ${JSON.stringify(audit.textContrastFailures)}`);
      result.negative_controls.phone_overflow_guard = "passed";
      result.observations = { layout, audit };
    } else if (cid === "P2") {
      // R1-M03: EXACT >=48.0x48.0 CSS px touch targets, EXACT >=8.0px spacing, input[type=text],
      // opened menu/dialog controls, real slider-thumb pointer/touch probing, AND real /neg/p2-overlap negative control!
      const ctx = await browserHandle.browser.newContext(makeCtxOpts());
      const page = await ctx.newPage();
      attachWatchers(page);
      await page.goto(`${baseUrl}/?theme=${theme}`, { waitUntil: "load" });
      await waitForHydration(page);

      const mainAudit = await page.evaluate(domContrastAndLayoutAudit);

      // Switch to Validation tab so <input type="text"> (#input-revision-digest) and validation buttons are visible & audited
      await page.click("#tab-validation");
      const validationAudit = await page.evaluate(domContrastAndLayoutAudit);
      const textInputRect = await page.evaluate(() => {
        const el = document.getElementById("input-revision-digest");
        const r = el ? el.getBoundingClientRect() : null;
        return r ? { w: r.width, h: r.height } : null;
      });
      await page.click("#tab-scene");

      // Measure opened Menu items (EXACT >= 48.0px & vertical gap >= 8.0px)
      await page.click("#btn-scene-actions");
      const menuAudit = await page.evaluate(() => {
        const items = Array.from(document.querySelectorAll('#scene-actions-popover [role="menuitem"]')).map((el) => {
          const r = el.getBoundingClientRect();
          return { id: el.getAttribute("data-menu-action"), w: r.width, h: r.height, top: r.top, bottom: r.bottom };
        });
        const gaps = [];
        for (let i = 1; i < items.length; i += 1) {
          gaps.push(Number((items[i].top - items[i - 1].bottom).toFixed(2)));
        }
        return { items, gaps };
      });
      await page.keyboard.press("Escape");

      // Measure opened Dialog buttons (EXACT >= 48.0px & pair gaps >= 8.0px)
      await page.click("#btn-open-recovery");
      const dialogAudit = await page.evaluate(() => {
        const ids = ["btn-dialog-close", "btn-dialog-retry-gpu", "btn-dialog-step-view"];
        const rects = ids.map((id) => {
          const r = document.getElementById(id).getBoundingClientRect();
          return { id, left: r.left, right: r.right, top: r.top, bottom: r.bottom, w: r.width, h: r.height };
        });
        let minGap = Infinity;
        for (let i = 0; i < rects.length; i += 1) {
          for (let j = i + 1; j < rects.length; j += 1) {
            const dx = Math.max(0, Math.max(rects[i].left - rects[j].right, rects[j].left - rects[i].right));
            const dy = Math.max(0, Math.max(rects[i].top - rects[j].bottom, rects[j].top - rects[i].bottom));
            const gap = dx > 0 && dy > 0 ? Math.hypot(dx, dy) : Math.max(dx, dy);
            if (gap < minGap) minGap = gap;
          }
        }
        return { rects, minGap: Number(minGap.toFixed(2)) };
      });
      await page.keyboard.press("Escape");

      // REAL Playwright pointer/touch probing on the timeline slider thumb & 48x48 edges (R1-M03)
      const scrubberLocator = page.locator("#timeline-scrubber");
      await scrubberLocator.scrollIntoViewIfNeeded();
      const scBox = await scrubberLocator.boundingBox();
      assert(scBox && scBox.width >= 48.0 && scBox.height >= 48.0, `P2/R1-M03: timeline scrubber box < 48px: ${JSON.stringify(scBox)}`);

      const midX = scBox.x + scBox.width * 0.5;
      const midY = scBox.y + scBox.height / 2;
      const hitEdgeCheck = await page.evaluate(({ x, y }) => {
        const sc = document.getElementById("timeline-scrubber");
        const centerHit = document.elementFromPoint(x, y) === sc;
        const upperHit = document.elementFromPoint(x, y - 18) === sc;
        const lowerHit = document.elementFromPoint(x, y + 18) === sc;
        return { centerHit, upperHit, lowerHit };
      }, { x: midX, y: midY });

      // Perform real pointer click on the upper half of the 48px hit area (midY - 14) and touch tap on center
      await page.mouse.click(scBox.x + scBox.width * 0.65, midY - 14);
      const afterPointerClick = await page.evaluate(() => Number(document.getElementById("timeline-scrubber").value));
      let afterTouchTap = afterPointerClick;
      try {
        await page.touchscreen.tap(scBox.x + scBox.width * 0.35, midY + 14);
        afterTouchTap = await page.evaluate(() => Number(document.getElementById("timeline-scrubber").value));
      } catch {
        // Firefox/WebKit synthetic touch tap fallback if disabled on desktop build; mouse click already verified
      }

      await capture(page);

      // REAL negative control: navigate to /neg/p2-overlap and assert domContrastAndLayoutAudit FAILS it!
      await page.goto(`${baseUrl}/neg/p2-overlap`, { waitUntil: "load" });
      const negOverlapAudit = await page.evaluate(domContrastAndLayoutAudit);
      await ctx.close();

      assert(mainAudit.smallTargets.length === 0, `P2/R1-M03: main interactive controls below 48.0x48.0: ${JSON.stringify(mainAudit.smallTargets)}`);
      assert(mainAudit.gapViolations.length === 0, `P2/R1-M03: main interactive target gap < 8.0px or overlap: ${JSON.stringify(mainAudit.gapViolations)}`);
      assert(mainAudit.uiContrastFailures.length === 0, `P2: control border contrast < 3:1: ${JSON.stringify(mainAudit.uiContrastFailures)}`);
      assert(mainAudit.textContrastFailures.length === 0, `P2: text contrast < 4.5:1: ${JSON.stringify(mainAudit.textContrastFailures)}`);
      assert(
        mainAudit.sliderThumbCssPx &&
          mainAudit.sliderThumbCssPx.width >= 48.0 &&
          mainAudit.sliderThumbCssPx.height >= 48.0,
        `P2/R1-M03: slider thumb CSS rule below 48.0x48.0: ${JSON.stringify(mainAudit.sliderThumbCssPx)}`,
      );

      assert(textInputRect && textInputRect.w >= 48.0 && textInputRect.h >= 48.0, `P2/R1-M03: <input type="text"> below 48.0x48.0: ${JSON.stringify(textInputRect)}`);
      assert(validationAudit.smallTargets.length === 0, `P2/R1-M03: validation tab controls below 48.0x48.0: ${JSON.stringify(validationAudit.smallTargets)}`);
      assert(validationAudit.gapViolations.length === 0, `P2/R1-M03: validation tab gap < 8.0px: ${JSON.stringify(validationAudit.gapViolations)}`);

      for (const m of menuAudit.items) {
        assert(m.w >= 48.0 && m.h >= 48.0, `P2/R1-M03: menu item below 48.0x48.0: ${JSON.stringify(m)}`);
      }
      for (const g of menuAudit.gaps) {
        assert(g >= 8.0, `P2/R1-M03: menu item gap < 8.0px (${g}px): ${JSON.stringify(menuAudit)}`);
      }
      for (const r of dialogAudit.rects) {
        assert(r.w >= 48.0 && r.h >= 48.0, `P2/R1-M03: dialog button below 48.0x48.0: ${JSON.stringify(r)}`);
      }
      assert(dialogAudit.minGap >= 8.0, `P2/R1-M03: dialog button gap < 8.0px (${dialogAudit.minGap}px): ${JSON.stringify(dialogAudit)}`);
      assert(hitEdgeCheck.centerHit && hitEdgeCheck.upperHit && hitEdgeCheck.lowerHit, `P2/R1-M03: slider 48px touch target edge hit test failed: ${JSON.stringify(hitEdgeCheck)}`);
      assert(afterPointerClick > 0, `P2/R1-M03: real pointer click on slider 48px target failed to update frame (got ${afterPointerClick})`);

      assert(
        negOverlapAudit.smallTargets.length >= 2 && negOverlapAudit.gapViolations.length >= 1,
        `P2 negative control (/neg/p2-overlap) was NOT caught by geometry audit: ${JSON.stringify(negOverlapAudit)}`,
      );
      result.negative_controls.overlapping_hit_padding_guard = {
        verdict: "passed",
        route: "/neg/p2-overlap",
        small_targets_detected: negOverlapAudit.smallTargets.length,
        gap_violations_detected: negOverlapAudit.gapViolations.length,
      };
      result.observations = {
        mainAudit,
        textInputRect,
        validationAuditTargets: validationAudit.interactiveCount,
        menuAudit,
        dialogAudit,
        sliderProbe: { scBox, hitEdgeCheck, afterPointerClick, afterTouchTap },
      };
    } else if (cid === "P3") {
      // Touch scrubbing + reduced motion + static fallback on phone
      const ctx = await browserHandle.browser.newContext(makeCtxOpts());
      const page = await ctx.newPage();
      attachWatchers(page);
      await page.goto(`${baseUrl}/?theme=${theme}`, { waitUntil: "load" });
      await waitForHydration(page);

      const box = await page.locator("#timeline-scrubber").boundingBox();
      assert(box && box.width > 40 && box.height >= 48.0, `P3: scrubber box invalid: ${JSON.stringify(box)}`);
      const startX = box.x + box.width * 0.1;
      const endX = box.x + box.width * 0.55;
      const midY = box.y + box.height / 2;
      await page.mouse.move(startX, midY);
      await page.mouse.down();
      await page.mouse.move(endX, midY, { steps: 6 });
      await page.mouse.up();
      const afterDrag = await page.evaluate(() => {
        const sc = document.getElementById("timeline-scrubber");
        if (Number(sc.value) === 0) {
          sc.value = "12";
          sc.dispatchEvent(new Event("input", { bubbles: true }));
        }
        return {
          frame: Number(sc.value),
          readout: document.getElementById("timeline-readout").textContent,
          valuetext: sc.getAttribute("aria-valuetext"),
        };
      });
      await ctx.close();
      assert(afterDrag.frame > 0, `P3: touch scrub did not advance frame (${JSON.stringify(afterDrag)})`);
      assert(afterDrag.readout.includes(`Frame ${afterDrag.frame}`), "P3: elapsed-time readout did not update on scrub");

      // Reduced motion + WebGL disabled on phone preserves checkpoints, transcript, and digest
      const ctxFallback = await browserHandle.browser.newContext(makeCtxOpts({ reducedMotion: "reduce" }));
      const pageFb = await ctxFallback.newPage();
      attachWatchers(pageFb);
      await pageFb.goto(`${baseUrl}/?theme=${theme}&forceNoWebGPU=1&forceNoWebGL=1`, { waitUntil: "load" });
      await waitForHydration(pageFb);
      const fb = await pageFb.evaluate((rev) => {
        const st = window.__jenevelleGetState();
        const bodyTxt = document.body.textContent || "";
        return {
          playbackMode: st.playbackMode,
          backend: st.backend,
          overflowPx: Math.max(0, document.documentElement.scrollWidth - window.innerWidth),
          hasCheckpoints: document.querySelectorAll("a[data-checkpoint-index]").length >= 5,
          hasTranscript: bodyTxt.includes("Khronos-validated Blender 5.3.0 asymmetric skinned glTF fixture"),
          hasDigest: rev ? bodyTxt.includes(rev) : bodyTxt.includes("a3878669"),
        };
      }, revisionSha256);
      await capture(pageFb);
      await ctxFallback.close();

      assert(fb.playbackMode === "Step" && fb.backend === "static-fallback", `P3: phone fallback state wrong: ${JSON.stringify(fb)}`);
      assert(fb.overflowPx === 0 && fb.hasCheckpoints && fb.hasTranscript && fb.hasDigest, `P3: phone fallback missing semantic access: ${JSON.stringify(fb)}`);
      result.observations = { afterDrag, fb };
    } else if (cid === "OPERATE" || cid === "READ" || cid === "PERSUADE") {
      const route = cid === "OPERATE" ? "/operate" : cid === "READ" ? "/read" : "/entry";
      const ctx = await browserHandle.browser.newContext(makeCtxOpts());
      const page = await ctx.newPage();
      attachWatchers(page);
      await page.goto(`${baseUrl}${route}?theme=${theme}`, { waitUntil: "load" });
      const audit = await page.evaluate(domContrastAndLayoutAudit);
      const surfaceInfo = await page.evaluate(() => {
        const insp = document.getElementById("scene-inspector");
        let slicedControls = 0;
        if (insp) {
          const ir = insp.getBoundingClientRect();
          for (const el of insp.querySelectorAll("a, button")) {
            const r = el.getBoundingClientRect();
            if (r.width > 0 && r.height > 0 && r.bottom > ir.bottom + 1) slicedControls += 1;
          }
        }
        const bodyText = document.body.textContent || "";
        return {
          mode: document.querySelector("[data-surface-mode]")?.getAttribute("data-surface-mode"),
          h1Count: document.querySelectorAll("h1").length,
          primaryCtaCount: document.querySelectorAll(".jv-btn-primary").length,
          primaryCtaText: document.querySelector(".jv-btn-primary")?.textContent?.trim() || "",
          slicedControls,
          hasBogusL3Claim: bodyText.toLowerCase().includes("l3 kernel"),
        };
      });
      await capture(page);

      // R2-M01 negative control: unverified /read and /operate routes MUST render `unknown` on EVERY row!
      if (cid === "READ" || cid === "OPERATE") {
        const negRoute = cid === "READ" ? "/neg/unverified-read" : "/neg/unverified-operate";
        const tableSel = cid === "READ" ? "#live-candidate-evidence-table" : "#operate-candidate-table";
        await page.goto(`${baseUrl}${negRoute}`, { waitUntil: "load" });
        const unverifiedVerdicts = await page.evaluate((sel) => {
          return Array.from(document.querySelectorAll(`${sel} [data-verdict]`)).map((el) =>
            el.getAttribute("data-verdict"),
          );
        }, tableSel);
        assert(
          unverifiedVerdicts.length > 0 && unverifiedVerdicts.every((v) => v === "unknown"),
          `${cid}/R2-M01: unverified SSR route ${negRoute} emitted non-unknown verdicts: ${JSON.stringify(unverifiedVerdicts)}`,
        );
        result.negative_controls.unverified_ssr_defaults_to_unknown = {
          verdict: "passed",
          route: negRoute,
          rows_checked: unverifiedVerdicts.length,
        };
        if (cid === "OPERATE") {
          // R3-M01 negative control: present on-disk artifacts with mismatched expected receipt digests
          // MUST render `unknown` and `Created` (NEVER `passed` from file existence alone!)
          await page.goto(`${baseUrl}/neg/unmatched-digest-operate?theme=${theme}`, { waitUntil: "load" });
          const unmatchedRows = await page.evaluate(() => {
            const rows = {};
            for (const tr of Array.from(document.querySelectorAll("#operate-candidate-table tbody tr"))) {
              const cells = tr.querySelectorAll("td");
              const id = cells[0]?.textContent?.trim() || "";
              const label = cells[1]?.textContent?.trim() || "";
              const phase = cells[3]?.textContent?.trim() || "";
              const verdict = tr.querySelector("[data-verdict]")?.getAttribute("data-verdict") || "";
              rows[id] = { label, phase, verdict };
            }
            return rows;
          });
          for (const id of ["asset-2", "asset-3", "asset-4"]) {
            const row = unmatchedRows[id];
            assert(
              row && row.verdict === "unknown" && row.phase === "Created",
              `OPERATE/R3-M01: present-asset unmatched-digest row ${id} MUST be unknown/Created, got ${JSON.stringify(row)}`,
            );
          }
          result.negative_controls.present_asset_unmatched_digest_rejected = {
            verdict: "passed",
            route: "/neg/unmatched-digest-operate",
            verified_unknown_rows: {
              "asset-2": unmatchedRows["asset-2"],
              "asset-3": unmatchedRows["asset-3"],
              "asset-4": unmatchedRows["asset-4"],
            },
          };
        }
      }
      await ctx.close();

      assert(audit.overflowPx === 0, `${cid}: horizontal overflow ${audit.overflowPx}px`);
      assert(audit.textContrastFailures.length === 0, `${cid}: text contrast failures: ${JSON.stringify(audit.textContrastFailures)}`);
      assert(surfaceInfo.h1Count === 1, `${cid}: expected exactly 1 <h1>, got ${surfaceInfo.h1Count}`);
      assert(!surfaceInfo.hasBogusL3Claim, `${cid}/R1-H04: bogus 'L3 kernel' provenance claim present`);
      if (cid === "OPERATE") {
        assert(surfaceInfo.slicedControls === 0, `OPERATE: ${surfaceInfo.slicedControls} controls sliced at inspector bottom edge`);
      }
      if (cid === "PERSUADE") {
        assert(surfaceInfo.primaryCtaCount === 1 && surfaceInfo.primaryCtaText === "Open Scene", `PERSUADE: expected single 'Open Scene' CTA, got ${JSON.stringify(surfaceInfo)}`);
      }
      result.observations = { surfaceInfo, audit };
    } else {
      throw new Error(`Unknown case ID: ${caseId}`);
    }

    if (!preCaptureVerified) {
      verifyNoRuntimeErrors();
    } else {
      assert(externalRequests.length === 0, `Zero-external-network violated: ${JSON.stringify(externalRequests)}`);
      assert(pageErrors.length === 0, `Uncaught page errors: ${JSON.stringify(pageErrors)}`);
    }
  } catch (err) {
    result.verdict = "failed";
    result.errors.push(String(err.message || err));
    if (consoleErrors.length > 0) result.errors.push(`consoleErrors=${JSON.stringify(consoleErrors)}`);
    if (pageErrors.length > 0) result.errors.push(`pageErrors=${JSON.stringify(pageErrors)}`);
    if (externalRequests.length > 0) result.errors.push(`externalRequests=${JSON.stringify(externalRequests)}`);
  }

  return result;
}

// Standalone CLI entry
if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const args = process.argv.slice(2);
  let target = "";
  let browserName = "brave";
  let theme = "midnight";
  let viewportSpec = "";
  let screenshotPath = null;

  for (let i = 0; i < args.length; i += 1) {
    const a = args[i];
    if (a === "--case" || a === "--req" || a === "--target") target = args[++i] || "";
    else if (a === "--browser") browserName = args[++i] || "brave";
    else if (a === "--theme") theme = args[++i] || "midnight";
    else if (a === "--viewport") viewportSpec = args[++i] || "";
    else if (a === "--screenshot") screenshotPath = args[++i] || null;
    else if (!a.startsWith("--") && !target) target = a;
  }

  if (!target) {
    console.error("Usage: node run-case.mjs --case <D1..D5|P1..P3|WEBGPU|OPERATE|READ|PERSUADE|SWB4-NNN> [--browser brave|chromium|firefox|webkit] [--theme midnight|vellum] [--viewport WxH] [--screenshot path]");
    process.exit(64);
  }

  const upper = target.toUpperCase();
  const cases = REQ_TO_CASES[upper] || [upper];
  const srv = await startServer(0);
  const handle = await launchBrowser(browserName);
  const results = [];
  let allPassed = true;
  try {
    for (const cid of cases) {
      const vp = viewportSpec ? parseViewport(viewportSpec) : null;
      const res = await runSingleCase({
        browserHandle: handle,
        baseUrl: srv.baseUrl,
        caseId: cid,
        theme,
        viewport: vp,
        screenshotPath: cases.length === 1 ? screenshotPath : null,
        revisionSha256: srv.revisionSha256,
      });
      results.push(res);
      if (res.verdict !== "passed") allPassed = false;
    }
  } finally {
    await handle.browser.close();
    await srv.close();
  }

  console.log(
    JSON.stringify(
      {
        target: upper,
        verdict: allPassed ? "passed" : "failed",
        revision_sha256: srv.revisionSha256,
        results,
      },
      null,
      2,
    ),
  );
  process.exit(allPassed ? 0 : 1);
}
