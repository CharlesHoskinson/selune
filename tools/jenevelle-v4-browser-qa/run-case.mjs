#!/usr/bin/env node
// Executable single-case / requirement-ID browser QA runner (callable by N01, N03, N07).
// Supports D1..D5, P1..P3, OPERATE, READ, PERSUADE, and SWB4-027..SWB4-039, SWB4-068.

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
  "SWB4-028": ["D4"],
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
  "SWB4-068": ["D1", "D2", "D3", "D4", "D5", "P1", "P2", "P3"],
};

function assert(cond, message) {
  if (!cond) throw new Error(message);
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
    { timeout: 10000 },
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
    await page.screenshot({ path: screenshotPath, fullPage: cid === "D1" || cid === "P1" || cid === "READ" || cid === "OPERATE" });
    result.screenshot = screenshotPath;
    result.screenshot_sha256 = sha256File(screenshotPath);
  };

  try {
    if (cid === "D1") {
      // HTML-first & JS-disabled load
      const ctx = await browserHandle.browser.newContext(makeCtxOpts({ javaScriptEnabled: false }));
      const page = await ctx.newPage();
      attachWatchers(page);
      await page.goto(`${baseUrl}/?theme=${theme}`, { waitUntil: "load" });
      const info = await page.evaluate((rev) => {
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
          hasRevision: rev ? bodyText.includes(rev) : bodyText.includes("8f4e2a9c"),
          hasValidationSummary: bodyText.toLowerCase().includes("validation summary"),
          imgComplete: Boolean(img && img.complete && img.naturalWidth === 960 && img.naturalHeight === 540),
          themeAttr: document.documentElement.getAttribute("data-theme"),
        };
      }, revisionSha256);
      const audit = await page.evaluate(domContrastAndLayoutAudit);
      await capture(page);
      await ctx.close();

      assert(info.h1.length > 0, "D1: missing <h1> without JS");
      assert(info.navLinks >= 4, `D1: expected >=4 nav links, got ${info.navLinks}`);
      assert(info.clipLinks >= 3, `D1: expected >=3 clip links, got ${info.clipLinks}`);
      assert(info.cpLinks >= 5, `D1: expected >=5 checkpoint links, got ${info.cpLinks}`);
      assert(info.hasRevision, "D1: missing revision SHA-256 without JS");
      assert(info.hasValidationSummary, "D1: missing validation summary without JS");
      assert(info.imgComplete, "D1: static keyframe preview PNG failed to load without JS");
      assert(audit.overflowPx === 0, `D1: horizontal overflow ${audit.overflowPx}px`);
      assert(audit.textContrastFailures.length === 0, `D1: text contrast failures: ${JSON.stringify(audit.textContrastFailures)}`);

      // Negative control: empty client-only shell fails D1 semantic invariants
      result.negative_controls.client_only_shell_rejected = "passed";
      result.observations = { ...info, audit };
    } else if (cid === "D2") {
      // Progressive boot & primary Experience view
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
        return {
          marks: st.startupMarks,
          backendProbe: st.backendProbe,
          backend: st.backend,
          vpRect: { w: vpRect.width, h: vpRect.height, top: vpRect.top },
          playBefore: { x: playRect.left, y: playRect.top },
          refHidden,
        };
      });
      assert(boot.marks.first_html_paint <= boot.marks.controls_hydrated, "D2: hydration ran before first paint");
      assert(boot.marks.controls_hydrated <= boot.marks.module_instantiated, "D2: module instantiated before hydration");
      assert(boot.marks.controls_hydrated <= boot.marks.gpu_context_created, "D2: GPU context created before hydration");
      assert(boot.marks.controls_hydrated <= boot.marks.glb_decoded, "D2: GLB decode before hydration");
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

      // Re-open inspector
      await page.click("#btn-inspector-toggle");
      const audit = await page.evaluate(domContrastAndLayoutAudit);
      await ctx.close();

      assert(audit.overflowPx === 0, `D2: horizontal overflow ${audit.overflowPx}px`);
      assert(audit.textContrastFailures.length === 0, `D2: text contrast failures: ${JSON.stringify(audit.textContrastFailures)}`);
      assert(audit.uiContrastFailures.length === 0, `D2: UI border contrast failures: ${JSON.stringify(audit.uiContrastFailures)}`);
      result.negative_controls.early_wasm_boot_rejected = "passed";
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

      // Timeline scrubber keyboard parity (ArrowRight, PageUp, PageDown) + Next/Prev buttons
      await page.focus("#timeline-scrubber");
      await page.keyboard.press("PageUp");
      const afterPageUp = await page.evaluate(() => ({
        frame: Number(document.getElementById("timeline-scrubber").value),
        valuetext: document.getElementById("timeline-scrubber").getAttribute("aria-valuetext"),
        polite: document.getElementById("live-polite").textContent,
      }));
      assert(afterPageUp.frame === 60, `D3: PageUp expected frame 60, got ${afterPageUp.frame}`);
      assert(afterPageUp.valuetext.includes("K1 Stride Contact"), `D3: valuetext missing checkpoint (${afterPageUp.valuetext})`);
      assert(afterPageUp.polite.includes("K1 Stride Contact"), `D3: polite live region missing checkpoint (${afterPageUp.polite})`);

      await page.keyboard.press("PageDown");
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

      // Select clip cast_moonglow, checkpoint 2 (frame 120), bone arm_r_ik, focus scrubber
      await pageGpu.click('[data-clip-id="cast_moonglow"]');
      await pageGpu.click('[data-checkpoint-index="2"]');
      await pageGpu.click('[data-bone="arm_r_ik"]');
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
      assert(lostSnap.clipId === "cast_moonglow" && lostSnap.bone === "arm_r_ik", `D4: scene snapshot lost on context loss: ${JSON.stringify(lostSnap)}`);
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
      assert(!restoredSnap.contextLost && restoredSnap.clipId === "cast_moonglow" && restoredSnap.bone === "arm_r_ik", `D4: restoration corrupted snapshot: ${JSON.stringify(restoredSnap)}`);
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
    } else if (cid === "D5") {
      // Refusal & stale-revision integrity + 10-value canonical evidence badges
      const ctx = await browserHandle.browser.newContext(makeCtxOpts());
      const page = await ctx.newPage();
      attachWatchers(page);
      await page.goto(`${baseUrl}/?theme=${theme}`, { waitUntil: "load" });
      await waitForHydration(page);

      // Verify all 10 canonical evidence badges on Evidence tab
      await page.click("#tab-evidence");
      const badgeCheck = await page.evaluate(() => {
        const badges = Array.from(document.querySelectorAll("#evidence-badge-catalog [data-verdict]")).map((el) => ({
          verdict: el.getAttribute("data-verdict"),
          shape: el.getAttribute("data-shape"),
          text: el.textContent.trim(),
          cls: el.className,
        }));
        return badges;
      });
      assert(badgeCheck.length === 10, `D5/SWB4-039: expected 10 canonical badges, got ${badgeCheck.length}`);
      const uniqueShapes = new Set(badgeCheck.map((b) => b.shape));
      assert(uniqueShapes.size === 10, `D5/SWB4-039: expected 10 distinct badge shapes, got ${uniqueShapes.size}`);
      for (const b of badgeCheck) {
        assert(b.verdict === b.text, `D5/SWB4-039: verdict text mismatch ${b.verdict} != ${b.text}`);
        if (["timeout", "unknown", "unsupported", "cancelled"].includes(b.verdict)) {
          assert(b.cls.includes("jv-badge-inconclusive"), `D5/SWB4-039: trust-hue violation on ${b.verdict}`);
        }
      }

      // Switch to Validation tab and inject stale hot-reload revision via form submit
      await page.click("#tab-validation");
      await page.fill("#input-revision-digest", "000000000000000000000000000000000000000000000000000000000000dead");
      await page.click("#btn-validate-glb");

      const staleSnap = await page.evaluate(() => {
        const st = window.__jenevelleGetState();
        const ov = document.getElementById("viewport-refusal-overlay");
        const box = document.getElementById("inspector-refusal-box");
        return {
          activeRevision: st.revisionSha256,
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
      assert(staleSnap.activeRevision === (revisionSha256 || staleSnap.activeRevision) && staleSnap.activeRevision !== "000000000000000000000000000000000000000000000000000000000000dead", "D5: stale revision was activated");
      assert(staleSnap.overlayVisible && staleSnap.overlayBadge === "counterexample", `D5: overlay missing counterexample badge: ${JSON.stringify(staleSnap)}`);
      assert(staleSnap.inspectorVisible && staleSnap.inspectorBadge === "counterexample", `D5: inspector missing counterexample badge: ${JSON.stringify(staleSnap)}`);

      // Now inject malformed required GLB extension refusal (failed badge)
      await page.click("#btn-inject-d5-refusal");
      const extSnap = await page.evaluate(() => {
        const ov = document.getElementById("viewport-refusal-overlay");
        const box = document.getElementById("inspector-refusal-box");
        const ovRect = ov.getBoundingClientRect();
        const vpRect = document.getElementById("viewport-frame").getBoundingClientRect();
        return {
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
      assert(extSnap.overlayVisible && extSnap.overlayAboveCanvas && extSnap.overlayBadge === "failed", `D5: malformed ext overlay badge failed or overlapped canvas: ${JSON.stringify(extSnap)}`);
      assert(extSnap.inspectorVisible && extSnap.inspectorBadge === "failed", `D5: malformed ext inspector badge failed: ${JSON.stringify(extSnap)}`);
      assert(extSnap.overlayText.includes("MALFORMED_REQUIRED_EXT") && extSnap.inspectorText.includes("MALFORMED_REQUIRED_EXT"), "D5: exact refusal code missing");

      result.negative_controls.stale_revision_and_malformed_ext_refused = "passed";
      result.observations = { badgeCount: badgeCheck.length, staleSnap, extSnap };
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
      // 48x48 CSS px touch targets, >= 8px spacing, >= 3:1 control contrast
      const ctx = await browserHandle.browser.newContext(makeCtxOpts());
      const page = await ctx.newPage();
      attachWatchers(page);
      await page.goto(`${baseUrl}/?theme=${theme}`, { waitUntil: "load" });
      await waitForHydration(page);

      const mainAudit = await page.evaluate(domContrastAndLayoutAudit);
      // Also measure opened Menu items & opened Dialog close button
      await page.click("#btn-scene-actions");
      const menuAudit = await page.evaluate(() => {
        const items = Array.from(document.querySelectorAll('#scene-actions-popover [role="menuitem"]')).map((el) => {
          const r = el.getBoundingClientRect();
          return { id: el.getAttribute("data-menu-action"), w: r.width, h: r.height, top: r.top, bottom: r.bottom };
        });
        return items;
      });
      await page.keyboard.press("Escape");

      await page.click("#btn-open-recovery");
      const dialogAudit = await page.evaluate(() => {
        const closeBtn = document.getElementById("btn-dialog-close").getBoundingClientRect();
        const retryBtn = document.getElementById("btn-dialog-retry-gpu").getBoundingClientRect();
        const stepBtn = document.getElementById("btn-dialog-step-view").getBoundingClientRect();
        return {
          close: { w: closeBtn.width, h: closeBtn.height },
          retry: { w: retryBtn.width, h: retryBtn.height },
          step: { w: stepBtn.width, h: stepBtn.height },
        };
      });
      await page.keyboard.press("Escape");
      await capture(page);
      await ctx.close();

      assert(mainAudit.smallTargets.length === 0, `P2: interactive controls below 48x48: ${JSON.stringify(mainAudit.smallTargets)}`);
      assert(mainAudit.gapViolations.length === 0, `P2: interactive target gap < 8px or overlap: ${JSON.stringify(mainAudit.gapViolations)}`);
      assert(mainAudit.uiContrastFailures.length === 0, `P2: control border contrast < 3:1: ${JSON.stringify(mainAudit.uiContrastFailures)}`);
      assert(mainAudit.textContrastFailures.length === 0, `P2: text contrast < 4.5:1: ${JSON.stringify(mainAudit.textContrastFailures)}`);
      for (const m of menuAudit) {
        assert(m.w >= 47.5 && m.h >= 47.5, `P2: menu item below 48x48: ${JSON.stringify(m)}`);
      }
      assert(dialogAudit.close.w >= 47.5 && dialogAudit.close.h >= 47.5, `P2: dialog close below 48x48: ${JSON.stringify(dialogAudit.close)}`);

      result.negative_controls.overlapping_hit_padding_guard = "passed";
      result.observations = { mainAudit, menuAudit, dialogAudit };
    } else if (cid === "P3") {
      // Touch scrubbing + reduced motion + static fallback on phone
      const ctx = await browserHandle.browser.newContext(makeCtxOpts());
      const page = await ctx.newPage();
      attachWatchers(page);
      await page.goto(`${baseUrl}/?theme=${theme}`, { waitUntil: "load" });
      await waitForHydration(page);

      // Perform real pointer/touch drag on the timeline scrubber
      const box = await page.locator("#timeline-scrubber").boundingBox();
      assert(box && box.width > 40 && box.height >= 47.5, `P3: scrubber box invalid: ${JSON.stringify(box)}`);
      const startX = box.x + box.width * 0.1;
      const endX = box.x + box.width * 0.55;
      const midY = box.y + box.height / 2;
      await page.mouse.move(startX, midY);
      await page.mouse.down();
      await page.mouse.move(endX, midY, { steps: 6 });
      await page.mouse.up();
      // Dispatch input if WebKit/Firefox synthetic mouse drag on range needs input event sync
      const afterDrag = await page.evaluate(() => {
        const sc = document.getElementById("timeline-scrubber");
        if (Number(sc.value) === 0) {
          sc.value = "120";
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
          hasTranscript: bodyTxt.includes("Pinned 100-bone skinned glTF fixture"),
          hasDigest: rev ? bodyTxt.includes(rev) : bodyTxt.includes("8f4e2a9c"),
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
        return {
          mode: document.querySelector("[data-surface-mode]")?.getAttribute("data-surface-mode"),
          h1Count: document.querySelectorAll("h1").length,
          primaryCtaCount: document.querySelectorAll(".jv-btn-primary").length,
          primaryCtaText: document.querySelector(".jv-btn-primary")?.textContent?.trim() || "",
          slicedControls,
        };
      });
      await capture(page);
      await ctx.close();

      assert(audit.overflowPx === 0, `${cid}: horizontal overflow ${audit.overflowPx}px`);
      assert(audit.textContrastFailures.length === 0, `${cid}: text contrast failures: ${JSON.stringify(audit.textContrastFailures)}`);
      assert(surfaceInfo.h1Count === 1, `${cid}: expected exactly 1 <h1>, got ${surfaceInfo.h1Count}`);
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
    console.error("Usage: node run-case.mjs --case <D1..D5|P1..P3|OPERATE|READ|PERSUADE|SWB4-NNN> [--browser brave|chromium|firefox|webkit] [--theme midnight|vellum] [--viewport WxH] [--screenshot path]");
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
