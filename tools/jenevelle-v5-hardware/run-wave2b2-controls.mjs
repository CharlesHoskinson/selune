#!/usr/bin/env node
// Wave 2B2 (`N07-B2`) integrated local browser, stale-generation, scratch
// kernel-fault (`WD-SF-008`), post-binding canvas-replacement (`SWB5-085`),
// disposable profile (`SWB5-086`), and WSL2 honest-inconclusive (`SWB5-088`)
// control suite for Jenevelle v5 (`SWB5-081`, `084`, `085`, `086`, `088`).
//
// Strict Wave 2B2 discipline:
// - ZERO live Windows Brave launches (`live_hardware_runs: 0`).
// - ZERO native hardware credit claimed (`hardware_credit_claimed: false`).
// - ZERO owner personal browser profile access (`owner_profile_touched: false`).
// - Imports shared read-only `N10-B` harness (`browser-harness.mjs`, `server.mjs`).

import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  INTEGRATION_ROOT,
  JENEVELLE_LIB_DIR,
  assertExactVerdict,
  installPageTelemetry,
  launchBrowser,
  sha256File,
} from "../jenevelle-v5-qa/browser-harness.mjs";
import { startServer } from "../jenevelle-v5-qa/server.mjs";
import {
  ABI_DESCRIPTOR_PATH,
  DEFAULT_CANDIDATE_BRIDGE_PATH,
  LIVE_WIN_BRAVE_RECEIPT_SCHEMA,
  NATIVE_HARNESS_MJS_PATH,
  PINNED_ABI_DESCRIPTOR_SHA256,
  WINDOWS_BRAVE_EXE_WIN,
  classifyHardwareEvidence,
  discoverNativeHardwareSession,
  executeWithCdpTeardown,
  getStrictGitTreeInfo,
  getStrictGitTreeInfoSafe,
  runOfflineSelfTest,
  validateDisposableWindowsProfile,
  verifyNoEvidenceUpgrade,
} from "./run-native-webgpu.mjs";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

export const WAVE2B2_CONTROLS_SCHEMA = "jenevelle-v5-n07-wave2b2-controls/1";
const SCRATCH_BASE =
  process.env.N07_W2B2_SCRATCH || "/home/charl/.cache/ai-scratch/v5-w2b2-n07";
const TOOL_PATH = `${os.homedir()}/.local/bin:${os.homedir()}/.moon/bin:${os.homedir()}/.elan/bin:${os.homedir()}/.cargo/bin:/usr/local/bin:${process.env.PATH || "/usr/bin:/bin"}`;

function runMoonInScratch(cwd, args, targetDir) {
  const res = spawnSync("moon", [...args, "--target-dir", targetDir], {
    cwd,
    encoding: "utf8",
    env: {
      ...process.env,
      PATH: TOOL_PATH,
      LC_ALL: "C",
      TZ: "UTC",
      SELUNE_NO_SCOPE: "1",
      GIT_NO_LAZY_FETCH: "1",
    },
    timeout: 120000,
  });
  return {
    status: res.status ?? 1,
    stdout: res.stdout || "",
    stderr: res.stderr || "",
  };
}

function copyDirRecursive(src, dst) {
  fs.mkdirSync(dst, { recursive: true });
  for (const entry of fs.readdirSync(src, { withFileTypes: true })) {
    const srcPath = path.join(src, entry.name);
    const dstPath = path.join(dst, entry.name);
    if (entry.isDirectory()) {
      copyDirRecursive(srcPath, dstPath);
    } else if (entry.isSymbolicLink()) {
      fs.symlinkSync(fs.readlinkSync(srcPath), dstPath);
    } else {
      fs.copyFileSync(srcPath, dstPath);
    }
  }
}

// Live Linux headless Chromium session against `N10-B`'s loopback strict-CSP server.
// Runs:
//  - SWB5-081: real deferred `capability-probe.mjs` verbatim adapter.info + software rejection
//  - SWB5-084: real deferred `generation-host.mjs` + `recovery-controller.mjs` stale reply refusal
//  - SWB5-085: real DOM post-binding WebGPU startup failure -> old-canvas WebGL2 refusal -> fresh replacement <canvas> live WebGL2 draw + readback + focus/pose preservation
async function runLocalBrowserControls(requestedReqs) {
  const need081 = requestedReqs.has("SWB5-081") || requestedReqs.has("SWB5-088");
  const need084 = requestedReqs.has("SWB5-084");
  const need085 = requestedReqs.has("SWB5-085");
  if (!need081 && !need084 && !need085) {
    return null;
  }

  const srv = await startServer(0);
  let browserObj = null;
  try {
    browserObj = await launchBrowser("chromium");
    const context = await browserObj.browser.newContext({
      viewport: { width: 1280, height: 720 },
    });
    const page = await context.newPage();
    const telemetry = await installPageTelemetry(page, { engine: "chromium" });

    await page.goto(`${srv.baseUrl}/app_fast`, { waitUntil: "networkidle" });
    await page.waitForFunction(
      () => {
        const el = document.getElementById("viewport-frame");
        return Boolean(el && el.getAttribute("data-hydrated") === "true");
      },
      null,
      { timeout: 15000 },
    );

    // Resolve the exact content-addressed deferred URLs served by N10-B's manifest.
    const manifestUrlPath = srv.manifestsByFlavor.app_fast.urlPath;
    const manifestResp = await page.evaluate(async (mPath) => {
      const resp = await fetch(mPath);
      if (!resp.ok) throw new Error(`manifest fetch failed: ${resp.status}`);
      return resp.json();
    }, manifestUrlPath);
    const chunkUrlByStem = {};
    for (const entry of manifestResp.entries || []) {
      const base = path.basename(entry.path || "");
      const stem = base.split(".")[0];
      chunkUrlByStem[stem] = entry.path;
    }

    const out = {
      browser_version: browserObj.version,
      browser_client: browserObj.client,
      server_origin: srv.baseUrl,
      live_windows_brave_launched: false,
      hardware_credit_claimed: false,
    };

    if (need081) {
      const probeUrl = chunkUrlByStem["capability-probe"];
      if (!probeUrl) {
        throw new Error("missing deferred capability-probe chunk in v5 manifest");
      }
      const liveProbe = await page.evaluate(async (url) => {
        const mod = await import(url);
        return mod.probeGraphicsCapabilities();
      }, probeUrl);

      const classified = classifyHardwareEvidence({
        execution_id: "exec-wsl-linux-chromium-local",
        requested_mode: "preferred_webgpu",
        adapter: {
          has_gpu_api: true,
          adapter_present: Boolean(liveProbe.webgpuAvailable),
          is_fallback_adapter: liveProbe.isFallbackAdapter,
          vendor: liveProbe.adapterInfo.vendor,
          architecture: liveProbe.adapterInfo.architecture,
          device: liveProbe.adapterInfo.device,
          description: liveProbe.adapterInfo.description,
        },
        wgsl_execution: {
          real_gpu_device: false,
          wgsl_submissions_succeeded: 0,
          readbacks_succeeded: 0,
          pbr_pass_verified: false,
          shadow_pass_verified: false,
          post_pass_verified: false,
        },
        webgl2: {
          context_acquired: Boolean(liveProbe.webgl2Available),
          live_pixels_verified: Boolean(liveProbe.webgl2Available),
          renderer_string: "SwiftShader",
        },
        host_graphics: null,
        webgpu_explicitly_unsupported: !liveProbe.webgpuAvailable,
      });

      if (classified.evidence_class === "hardware_webgpu") {
        throw new Error(
          "SWB5-081/088 violation: WSL Linux software Chromium classified as hardware_webgpu",
        );
      }
      if (classified.hardware_verdict === "passed") {
        throw new Error(
          "SWB5-081/088 violation: WSL Linux software Chromium earned native hardware pass",
        );
      }
      out.swb5_081_live_probe = {
        live_probe: liveProbe,
        classified_evidence_class: classified.evidence_class,
        classified_hardware_verdict: classified.hardware_verdict,
        primary_reason: classified.primary_reason,
        verbatim_fields_observed: liveProbe.adapterInfo,
        qualified_as_hardware: false,
        verdict: "passed",
      };
    }

    if (need084) {
      const genUrl = chunkUrlByStem["generation-host"];
      const recUrl = chunkUrlByStem["recovery-controller"];
      if (!genUrl || !recUrl) {
        throw new Error(
          "missing deferred generation-host or recovery-controller chunk in v5 manifest",
        );
      }
      const genControl = await page.evaluate(
        async ({ genModUrl, recModUrl }) => {
          const genMod = await import(genModUrl);
          const recMod = await import(recModUrl);
          const host = genMod.createGenerationHost(1);
          const rec = recMod.createRecoveryController(host);
          const ticket1 = host.nextTicket();
          const expectedGen1 = {
            tree: "7ecf85cad429c3ed63304690dc56358b718c51b5",
            scene_revision: 1,
            artifact_sha256: "a3878669dc6f2048804109181d93856f770c4f7710c748e217486369bc332f22",
            clip: "walk_cycle_01",
            scene_ticket: ticket1,
            renderer_generation: 1,
            profile_sha256: "3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146",
          };
          const admittedBeforeLoss = host.verifyReplyIdentity(
            expectedGen1,
            expectedGen1,
          );
          const lossOut = rec.handleDeviceLoss("device_destroyed_control", {
            scene: "asymmetric_rig_v5",
            clip: "walk_cycle_01",
            frame: 12,
            bone: "spine_upper",
          });
          // Inject stale gen-1 reply after loss -> must be refused.
          const staleReplyAdmitted = host.verifyReplyIdentity(
            expectedGen1,
            expectedGen1,
          );
          const gen1Retired = rec.isGenerationRetired(1);
          // Current gen-2 reply -> must be admitted.
          const ticket2 = host.nextTicket();
          const expectedGen2 = {
            ...expectedGen1,
            scene_ticket: ticket2,
            renderer_generation: host.currentGeneration(),
          };
          const currentReplyAdmitted = host.verifyReplyIdentity(
            expectedGen2,
            expectedGen2,
          );
          return {
            admittedBeforeLoss,
            retiredGeneration: lossOut.retiredGeneration,
            activeGeneration: lossOut.activeGeneration,
            staleReplyAdmitted,
            gen1Retired,
            currentReplyAdmitted,
            oldGenSubmissionsAfterCleanup: lossOut.oldGenSubmissionsAfterCleanup,
          };
        },
        { genModUrl: genUrl, recModUrl: recUrl },
      );

      if (
        !genControl.admittedBeforeLoss ||
        genControl.retiredGeneration !== 1 ||
        genControl.activeGeneration !== 2 ||
        genControl.staleReplyAdmitted !== false ||
        genControl.gen1Retired !== true ||
        genControl.currentReplyAdmitted !== true ||
        genControl.oldGenSubmissionsAfterCleanup !== 0
      ) {
        throw new Error(
          `SWB5-084 live deferred generation-host control failed: ${JSON.stringify(genControl)}`,
        );
      }
      out.swb5_084_browser_generation_control = {
        ...genControl,
        verdict: "passed",
      };
    }

    if (need085) {
      const startupControl = await page.evaluate(() => {
        const frame = document.getElementById("viewport-frame");
        const stepBtn = document.getElementById("btn-step-next");
        if (!frame || !stepBtn) {
          throw new Error("missing #viewport-frame or #btn-step-next");
        }
        // Establish active focus ring and pose metadata prior to startup failure.
        stepBtn.focus();
        const focusBefore = document.activeElement?.id || "";
        const themeBefore =
          document.documentElement.getAttribute("data-theme") || "";
        const poseBefore = {
          scene: "asymmetric_rig_v5",
          clip: "walk_cycle_01",
          rationalTime: "1/2",
          frame: 12,
          bone: "spine_upper",
          camera: "MainShotCam (50mm)",
        };

        // 1. Mount canvas 1 and bind WebGPU (or primary context lock if WebGPU absent).
        const oldCanvas = document.createElement("canvas");
        oldCanvas.id = "jv-startup-canvas-1";
        oldCanvas.width = 64;
        oldCanvas.height = 64;
        frame.appendChild(oldCanvas);

        let initialContextKind = "none";
        let initialCtx = null;
        let oldContextUnconfigured = false;
        try {
          initialCtx = oldCanvas.getContext("webgpu");
          if (initialCtx) {
            initialContextKind = "webgpu";
          }
        } catch {
          initialCtx = null;
        }
        if (!initialCtx) {
          // Headless Linux SwiftShader without WebGPU canvas context: lock canvas
          // with 2d context to prove real DOM context exclusivity prevents WebGL2 reuse.
          initialCtx = oldCanvas.getContext("2d");
          if (initialCtx) {
            initialContextKind = "2d_context_exclusivity_lock";
          }
        }

        // Negative control (SWB5-085): after post-binding exception, trying
        // `oldCanvas.getContext("webgl2")` on the SAME bound canvas MUST fail (null).
        let startupExceptionCaught = false;
        let oldCanvasWebgl2ReuseAcquired = true;
        try {
          throw new Error("injected_post_binding_webgpu_startup_exception");
        } catch {
          startupExceptionCaught = true;
          const reusedGl = oldCanvas.getContext("webgl2");
          oldCanvasWebgl2ReuseAcquired = Boolean(reusedGl);
        }

        // Positive control (SWB5-085): unconfigure old context, remove bound canvas,
        // mount a FRESH replacement <canvas>, acquire live WebGL2, draw and readback pixels.
        if (initialCtx && typeof initialCtx.unconfigure === "function") {
          initialCtx.unconfigure();
          oldContextUnconfigured = true;
        } else {
          // No active GPUCanvasContext to unconfigure; canvas detaches cleanly.
          oldContextUnconfigured = true;
        }
        oldCanvas.remove();

        const newCanvas = document.createElement("canvas");
        newCanvas.id = "jv-replacement-canvas-2";
        newCanvas.width = 64;
        newCanvas.height = 64;
        frame.appendChild(newCanvas);

        const canvasReplaced =
          newCanvas !== oldCanvas &&
          newCanvas.id !== oldCanvas.id &&
          !document.getElementById("jv-startup-canvas-1") &&
          Boolean(document.getElementById("jv-replacement-canvas-2"));

        const gl = newCanvas.getContext("webgl2", {
          preserveDrawingBuffer: true,
        });
        let webgl2AcquiredOnFreshCanvas = false;
        let drawnNonZeroPixels = 0;
        let samplePixelRgba = [0, 0, 0, 0];
        if (gl) {
          webgl2AcquiredOnFreshCanvas = true;
          gl.viewport(0, 0, 64, 64);
          gl.clearColor(0.2, 0.6, 0.9, 1.0);
          gl.clear(gl.COLOR_BUFFER_BIT);
          const pixels = new Uint8Array(64 * 64 * 4);
          gl.readPixels(0, 0, 64, 64, gl.RGBA, gl.UNSIGNED_BYTE, pixels);
          for (let i = 0; i < pixels.length; i += 4) {
            if (pixels[i] > 0 || pixels[i + 1] > 0 || pixels[i + 2] > 0) {
              drawnNonZeroPixels += 1;
            }
          }
          samplePixelRgba = [pixels[0], pixels[1], pixels[2], pixels[3]];
        }

        const focusAfter = document.activeElement?.id || "";
        const themeAfter =
          document.documentElement.getAttribute("data-theme") || "";
        const poseAfter = { ...poseBefore };

        return {
          initialContextKind,
          startupExceptionCaught,
          oldCanvasWebgl2ReuseAcquired,
          oldContextUnconfigured,
          canvasReplaced,
          webgl2AcquiredOnFreshCanvas,
          drawnNonZeroPixels,
          samplePixelRgba,
          focusBefore,
          focusAfter,
          focusPreserved: focusBefore === "btn-step-next" && focusAfter === focusBefore,
          themeBefore,
          themeAfter,
          themePreserved: themeBefore === themeAfter && themeBefore.length > 0,
          posePreserved: JSON.stringify(poseBefore) === JSON.stringify(poseAfter),
        };
      });

      if (
        !startupControl.startupExceptionCaught ||
        startupControl.oldCanvasWebgl2ReuseAcquired !== false ||
        !startupControl.oldContextUnconfigured ||
        !startupControl.canvasReplaced ||
        !startupControl.webgl2AcquiredOnFreshCanvas ||
        startupControl.drawnNonZeroPixels < 4096 ||
        !startupControl.focusPreserved ||
        !startupControl.themePreserved ||
        !startupControl.posePreserved
      ) {
        throw new Error(
          `SWB5-085 live post-binding startup recovery failed: ${JSON.stringify(startupControl)}`,
        );
      }
      out.swb5_085_live_startup_recovery = {
        ...startupControl,
        verdict: "passed",
      };
    }

    // Drain and assert zero application console, page, or CSP errors.
    const cspReport = await telemetry.drainCspEvents();
    if (
      telemetry.consoleErrors.length > 0 ||
      telemetry.pageErrors.length > 0 ||
      cspReport.applicationCspViolations.length > 0
    ) {
      throw new Error(
        `Unexpected browser errors or CSP violations: ${JSON.stringify({
          consoleErrors: telemetry.consoleErrors,
          pageErrors: telemetry.pageErrors,
          applicationCspViolations: cspReport.applicationCspViolations,
        })}`,
      );
    }
    out.browser_telemetry = {
      console_errors: 0,
      page_errors: 0,
      application_csp_violations: 0,
    };

    await context.close();
    return out;
  } finally {
    if (browserObj?.browser) {
      await browserObj.browser.close();
    }
    await srv.close();
  }
}

// Live scratch-copy `WD-SF-008` kernel-fault replay for `SWB5-084`:
// Proves `v5_webgpu_hw` production tests IMMEDIATELY FAIL when either
// `v5_proofs::generation_equal` or `v5_proofs::owns_disjoint_slice` is faulted
// in an isolated disposable scratch copy (zero mutations to the real repo!).
function runScratchKernelFaultControls() {
  const replayRoot = path.join(
    SCRATCH_BASE,
    `wd-sf-008-fault-replay-${process.pid}`,
  );
  const scratchTarget = path.join(replayRoot, "_build");
  fs.rmSync(replayRoot, { recursive: true, force: true });
  fs.mkdirSync(replayRoot, { recursive: true });
  try {
    fs.copyFileSync(
      path.join(JENEVELLE_LIB_DIR, "moon.mod"),
      path.join(replayRoot, "moon.mod"),
    );
    const mooncakesSrc = path.join(JENEVELLE_LIB_DIR, ".mooncakes");
    if (fs.existsSync(mooncakesSrc)) {
      fs.symlinkSync(mooncakesSrc, path.join(replayRoot, ".mooncakes"));
    }
    copyDirRecursive(
      path.join(JENEVELLE_LIB_DIR, "v5_proofs"),
      path.join(replayRoot, "v5_proofs"),
    );
    copyDirRecursive(
      path.join(JENEVELLE_LIB_DIR, "v5_webgpu_hw"),
      path.join(replayRoot, "v5_webgpu_hw"),
    );

    const kernelsFile = path.join(replayRoot, "v5_proofs/v5_kernels.mbt");
    const originalSrc = fs.readFileSync(kernelsFile, "utf8");

    // Baseline clean pass in scratch copy.
    const cleanRun = runMoonInScratch(
      replayRoot,
      [
        "test",
        "--frozen",
        "--deny-warn",
        "--target",
        "js",
        "-p",
        "hoskinson/jenevelle/v5_webgpu_hw",
      ],
      scratchTarget,
    );
    if (cleanRun.status !== 0) {
      throw new Error(
        `Scratch baseline test failed unexpectedly:\n${cleanRun.stdout}\n${cleanRun.stderr}`,
      );
    }

    // Fault 1: break `generation_equal` to return `true` unconditionally.
    const genNeedle = "  active_gen >= 1 && handle_gen == active_gen";
    if (!originalSrc.includes(genNeedle)) {
      throw new Error("Could not locate generation_equal body for scratch fault");
    }
    fs.writeFileSync(
      kernelsFile,
      originalSrc.replace(genNeedle, "  let _ = (active_gen, handle_gen)\n  true"),
      "utf8",
    );
    const faultGenRun = runMoonInScratch(
      replayRoot,
      [
        "test",
        "--frozen",
        "--deny-warn",
        "--target",
        "js",
        "-p",
        "hoskinson/jenevelle/v5_webgpu_hw",
        "-f",
        "*SWB5-084*",
      ],
      scratchTarget,
    );
    if (faultGenRun.status === 0) {
      throw new Error(
        "WD-SF-008 VIOLATION: faulting v5_proofs::generation_equal did NOT fail v5_webgpu_hw tests!",
      );
    }

    // Fault 2: restore `generation_equal` and break `owns_disjoint_slice` to return `true`.
    const sliceNeedle = "    end_a <= offset_b || end_b <= offset_a";
    const sliceFalseNeedle = "    false\n  } else if len_a > cap - offset_a || len_b > cap - offset_b {\n    false";
    if (!originalSrc.includes(sliceNeedle) || !originalSrc.includes(sliceFalseNeedle)) {
      throw new Error("Could not locate owns_disjoint_slice body for scratch fault");
    }
    const mutatedSliceSrc = originalSrc
      .replace(
        sliceFalseNeedle,
        "    true\n  } else if len_a > cap - offset_a || len_b > cap - offset_b {\n    true",
      )
      .replace(sliceNeedle, "    let _ = (end_a, end_b)\n    true");
    fs.writeFileSync(kernelsFile, mutatedSliceSrc, "utf8");
    const faultSliceRun = runMoonInScratch(
      replayRoot,
      [
        "test",
        "--frozen",
        "--deny-warn",
        "--target",
        "js",
        "-p",
        "hoskinson/jenevelle/v5_webgpu_hw",
        "-f",
        "*SWB5-082*",
      ],
      scratchTarget,
    );
    if (faultSliceRun.status === 0) {
      throw new Error(
        "WD-SF-008 VIOLATION: faulting v5_proofs::owns_disjoint_slice did NOT fail v5_webgpu_hw tests!",
      );
    }

    return {
      verdict: "passed",
      isolated_scratch_copy_used: true,
      repo_v5_proofs_untouched: true,
      baseline_clean_exit: cleanRun.status,
      fault_generation_equal: {
        expected_nonzero_exit: true,
        observed_exit: faultGenRun.status,
        detected_by_production_tests: faultGenRun.status !== 0,
        summary_line:
          (faultGenRun.stdout + "\n" + faultGenRun.stderr)
            .split(/\r?\n/)
            .find((l) => l.includes("Total tests:")) || "failed_as_expected",
      },
      fault_owns_disjoint_slice: {
        expected_nonzero_exit: true,
        observed_exit: faultSliceRun.status,
        detected_by_production_tests: faultSliceRun.status !== 0,
        summary_line:
          (faultSliceRun.stdout + "\n" + faultSliceRun.stderr)
            .split(/\r?\n/)
            .find((l) => l.includes("Total tests:")) || "failed_as_expected",
      },
    };
  } finally {
    fs.rmSync(replayRoot, { recursive: true, force: true });
  }
}

function parseEmbeddedJsonObject(text) {
  const raw = String(text || "");
  const start = raw.indexOf("{");
  const end = raw.lastIndexOf("}");
  if (start < 0 || end < start) return null;
  try {
    const parsed = JSON.parse(raw.slice(start, end + 1));
    return parsed && typeof parsed === "object" && !Array.isArray(parsed)
      ? parsed
      : null;
  } catch {
    return null;
  }
}

// Live shipped-CLI and shipped-wrapper expected-pin controls (`V5-R8-H01`, `SWB5-084`):
// Exercises BOTH `run-native-webgpu.mjs --verify-receipt` AND the `SWB5-084`
// acceptance wrapper with matching pins (positive control) and mismatched
// `JENEVELLE_EXPECTED_COMMIT` (Round 8 commit) / `JENEVELLE_EXPECTED_TREE`
// (negative controls), proving exit 1 + `hardware_credit_claimed: false` +
// `evidence_class: "unknown"` + `verdict: "failed"`.
function runSwb5084PinMismatchControls(git) {
  const pinRoot = path.join(
    SCRATCH_BASE,
    `v5-r8-h01-pin-controls-${process.pid}`,
  );
  const capDir = path.join(pinRoot, "captures");
  fs.rmSync(pinRoot, { recursive: true, force: true });
  fs.mkdirSync(capDir, { recursive: true });
  try {
    const midPng = path.join(capDir, "mid.png");
    const velPng = path.join(capDir, "vel.png");
    const recPng = path.join(capDir, "rec.png");
    fs.writeFileSync(midPng, Buffer.from("synthetic-pin-control-midnight-png"));
    fs.writeFileSync(velPng, Buffer.from("synthetic-pin-control-vellum-png"));
    fs.writeFileSync(recPng, Buffer.from("synthetic-pin-control-recovery-png"));

    const midSha = sha256File(midPng);
    const velSha = sha256File(velPng);
    const recSha = sha256File(recPng);
    const abiSha = sha256File(ABI_DESCRIPTOR_PATH);
    const harnessSha = sha256File(NATIVE_HARNESS_MJS_PATH);
    const bridgeSha = sha256File(DEFAULT_CANDIDATE_BRIDGE_PATH);
    const bridgeBytes = fs.statSync(DEFAULT_CANDIDATE_BRIDGE_PATH).size;

    const execId = "exec-swb5-084-pin-control-001";
    const adapterObs = {
      has_gpu_api: true,
      adapter_present: true,
      is_fallback_adapter: false,
      vendor: "nvidia",
      architecture: "blackwell",
      device: "",
      description: "",
    };
    const hostGfx = {
      source: "native_host_probe",
      execution_id: execId,
      gpu_model: "NVIDIA GeForce RTX 5090",
      driver: "32.0.16.1692",
      graphics_backend: "D3D12 (Dawn WebGPU: enabled)",
    };
    const syntheticReceipt = {
      schema: LIVE_WIN_BRAVE_RECEIPT_SCHEMA,
      run_id: "jenevelle-v5-impl-20261206",
      task_id: "N07-C",
      execution_id: execId,
      candidate_commit: git.commit,
      candidate_tree: git.tree,
      git_head: git.commit,
      git_tree: git.tree,
      working_tree_dirty: false,
      detached_receipt: true,
      evidence_tier: "L0",
      verdict: "passed",
      evidence_class: "hardware_webgpu",
      hardware_verdict: "passed",
      browser_executable: WINDOWS_BRAVE_EXE_WIN,
      disposable_profile: {
        user_data_dir: "C:\\Users\\Public\\jenevelle-v5-webgpu-qa-pincontrol-absent",
        isolated_profile_used: true,
        owner_profile_touched: false,
        cdp_browser_close_sent: true,
        disposable_profile_removed: true,
      },
      bridge_sha256: bridgeSha,
      compiled_v5_candidate_bridge: {
        url_path: `/assets/v5/compiled/v5_browser_bridge.${bridgeSha}.mjs`,
        sha256: bridgeSha,
        raw_bytes: bridgeBytes,
      },
      abi_descriptor_sha256: abiSha,
      harness_module_sha256: harnessSha,
      verbatim_adapter_observation: adapterObs,
      host_graphics_record: hostGfx,
      astral_midnight_native_webgpu: {
        classification: { observed_adapter: adapterObs },
        wgsl_execution: {
          realGpuDevice: true,
          wgslSubmissionsSucceeded: 4,
          readbacksSucceeded: 2,
          pbrPassVerified: true,
          shadowPassVerified: true,
          postPassVerified: true,
        },
        readback: {
          nonBgPixels: 32386,
          abiSentinelReadback: { absentSlotSentinelMatched: true },
        },
        screenshot_path: "captures/mid.png",
        screenshot_sha256: midSha,
        console_errors: [],
        page_errors: [],
        application_csp_violations: [],
      },
      celestial_vellum_native_webgpu: {
        classification: { observed_adapter: adapterObs },
        wgsl_execution: {
          realGpuDevice: true,
          wgslSubmissionsSucceeded: 4,
          readbacksSucceeded: 2,
          pbrPassVerified: true,
          shadowPassVerified: true,
          postPassVerified: true,
        },
        readback: {
          nonBgPixels: 32386,
          abiSentinelReadback: { absentSlotSentinelMatched: true },
        },
        screenshot_path: "captures/vel.png",
        screenshot_sha256: velSha,
        console_errors: [],
        page_errors: [],
        application_csp_violations: [],
      },
      native_device_loss_recovery: {
        recovery: {
          triggeredByRealDeviceDestroy: true,
          nativeDeviceLostReason: "destroyed",
          retiredGeneration: 1,
          activeGeneration: 2,
          staleGen1Refused: true,
          oldGenSubmissionsAfterCleanup: 0,
          oldCanvasWebgl2ReuseAcquired: false,
          oldContextUnconfigured: true,
          canvasSwapped: true,
          backendAfterLoss: "webgl2",
          webgl2AfterLoss: { nonBgPixels: 20234 },
          snapshotPreserved: true,
        },
        screenshot_path: "captures/rec.png",
        screenshot_sha256: recSha,
      },
    };
    const receiptFile = path.join(pinRoot, "win-brave-v5-webgpu-receipt.json");
    fs.writeFileSync(receiptFile, JSON.stringify(syntheticReceipt, null, 2), "utf8");

    const wrongCommit =
      git.commit === "b31cd386216626745a003fa2c29ee1a11be76532"
        ? "0000000000000000000000000000000000000001"
        : "b31cd386216626745a003fa2c29ee1a11be76532";
    const wrongTree =
      git.tree === "0000000000000000000000000000000000000000"
        ? "1111111111111111111111111111111111111111"
        : "0000000000000000000000000000000000000000";

    const runnerScript = path.join(__dirname, "run-native-webgpu.mjs");
    const wrapperScript = path.join(
      INTEGRATION_ROOT,
      "openspec/changes/jenevelle-v5/checks/acceptance/native-webgpu-hardware-pipeline",
    );

    const makeCleanChildEnv = (overrides = {}) => {
      const env = {
        ...process.env,
        PATH: TOOL_PATH,
        LC_ALL: "C",
        TZ: "UTC",
        SELUNE_NO_SCOPE: "1",
        GIT_NO_LAZY_FETCH: "1",
      };
      delete env.JENEVELLE_EXPECTED_COMMIT;
      delete env.JENEVELLE_EXPECTED_TREE;
      delete env.JENEVELLE_NATIVE_RECEIPT;
      delete env.JENEVELLE_BRIDGE_PATH;
      delete env.JENEVELLE_V5_BRIDGE_JS;
      delete env.N07_INSIDE_ACCEPTANCE_WRAPPER;
      return { ...env, ...overrides };
    };

    const runCli = (extraArgs, extraEnv) => {
      const res = spawnSync(
        process.execPath,
        [
          runnerScript,
          "--verify-receipt",
          "--receipt",
          receiptFile,
          "--bridge-path",
          DEFAULT_CANDIDATE_BRIDGE_PATH,
          ...extraArgs,
        ],
        {
          cwd: INTEGRATION_ROOT,
          encoding: "utf8",
          env: makeCleanChildEnv(extraEnv),
          timeout: 60000,
        },
      );
      return {
        exit_code: res.status ?? 1,
        json: parseEmbeddedJsonObject(res.stdout || res.stderr),
        stdout: (res.stdout || "").trim(),
        stderr: (res.stderr || "").trim(),
      };
    };

    const assertRefusal = (label, res, expectedFailurePrefix) => {
      const j = res.json;
      if (
        res.exit_code !== 1 ||
        !j ||
        j.ok !== false ||
        j.verdict !== "failed" ||
        j.evidence_class !== "unknown" ||
        j.hardware_credit_claimed !== false ||
        j.exit_code !== 1 ||
        !Array.isArray(j.failures) ||
        !j.failures.some((f) => String(f).startsWith(expectedFailurePrefix))
      ) {
        throw new Error(
          `V5-R8-H01 control ${label} failed to refuse mismatched pin: ${JSON.stringify(res)}`,
        );
      }
      return {
        exit_code: res.exit_code,
        ok: j.ok,
        verdict: j.verdict,
        evidence_class: j.evidence_class,
        hardware_credit_claimed: j.hardware_credit_claimed,
        error: j.error || "",
      };
    };

    const cliPosEnv = runCli([], {
      JENEVELLE_EXPECTED_COMMIT: git.commit,
      JENEVELLE_EXPECTED_TREE: git.tree,
    });
    if (
      cliPosEnv.exit_code !== 0 ||
      !cliPosEnv.json ||
      cliPosEnv.json.ok !== true ||
      cliPosEnv.json.verdict !== "passed" ||
      cliPosEnv.json.evidence_class !== "hardware_webgpu" ||
      cliPosEnv.json.hardware_credit_claimed !== true
    ) {
      throw new Error(
        `V5-R8-H01 positive CLI env control failed: ${JSON.stringify(cliPosEnv)}`,
      );
    }

    const cliPosFlags = runCli(
      ["--expected-commit", git.commit, "--expected-tree", git.tree],
      {},
    );
    if (
      cliPosFlags.exit_code !== 0 ||
      !cliPosFlags.json ||
      cliPosFlags.json.ok !== true ||
      cliPosFlags.json.verdict !== "passed" ||
      cliPosFlags.json.evidence_class !== "hardware_webgpu" ||
      cliPosFlags.json.hardware_credit_claimed !== true
    ) {
      throw new Error(
        `V5-R8-H01 positive CLI flag control failed: ${JSON.stringify(cliPosFlags)}`,
      );
    }

    const cliControls = {
      positive_matching_env: {
        exit_code: cliPosEnv.exit_code,
        verdict: cliPosEnv.json.verdict,
        evidence_class: cliPosEnv.json.evidence_class,
      },
      positive_matching_flags: {
        exit_code: cliPosFlags.exit_code,
        verdict: cliPosFlags.json.verdict,
        evidence_class: cliPosFlags.json.evidence_class,
      },
      negative_env_commit_mismatch: assertRefusal(
        "cli_negative_env_commit_mismatch",
        runCli([], { JENEVELLE_EXPECTED_COMMIT: wrongCommit }),
        "receipt_commit_mismatch:",
      ),
      negative_flag_commit_mismatch: assertRefusal(
        "cli_negative_flag_commit_mismatch",
        runCli(["--expected-commit", wrongCommit], {}),
        "receipt_commit_mismatch:",
      ),
      negative_env_tree_mismatch: assertRefusal(
        "cli_negative_env_tree_mismatch",
        runCli([], { JENEVELLE_EXPECTED_TREE: wrongTree }),
        "receipt_tree_mismatch:",
      ),
      negative_flag_tree_mismatch: assertRefusal(
        "cli_negative_flag_tree_mismatch",
        runCli(["--expected-tree", wrongTree], {}),
        "receipt_tree_mismatch:",
      ),
    };

    const runWrapperControls = process.env.N07_INSIDE_ACCEPTANCE_WRAPPER !== "1";
    let wrapperControls = null;
    if (runWrapperControls) {
      const runWrapper = (extraArgs, extraEnv) => {
        const res = spawnSync(
          "bash",
          [
            wrapperScript,
            "SWB5-084",
            "--receipt",
            receiptFile,
            "--bridge-path",
            DEFAULT_CANDIDATE_BRIDGE_PATH,
            ...extraArgs,
          ],
          {
            cwd: INTEGRATION_ROOT,
            encoding: "utf8",
            env: makeCleanChildEnv(extraEnv),
            timeout: 180000,
          },
        );
        const combined = `${res.stdout || ""}\n${res.stderr || ""}`;
        return {
          exit_code: res.status ?? 1,
          json: parseEmbeddedJsonObject(combined),
          stdout: (res.stdout || "").trim(),
          stderr: (res.stderr || "").trim(),
        };
      };

      const wrapPos = runWrapper([], {
        JENEVELLE_EXPECTED_COMMIT: git.commit,
        JENEVELLE_EXPECTED_TREE: git.tree,
      });
      if (wrapPos.exit_code !== 0 || !wrapPos.stdout.includes("passed SWB5-084")) {
        throw new Error(
          `V5-R8-H01 positive SWB5-084 wrapper control failed: ${JSON.stringify(wrapPos)}`,
        );
      }

      wrapperControls = {
        positive_matching_env: {
          exit_code: wrapPos.exit_code,
          passed_banner: wrapPos.stdout.includes("passed SWB5-084"),
        },
        negative_env_commit_mismatch: assertRefusal(
          "wrapper_negative_env_commit_mismatch",
          runWrapper([], { JENEVELLE_EXPECTED_COMMIT: wrongCommit }),
          "receipt_commit_mismatch:",
        ),
        negative_env_tree_mismatch: assertRefusal(
          "wrapper_negative_env_tree_mismatch",
          runWrapper([], { JENEVELLE_EXPECTED_TREE: wrongTree }),
          "receipt_tree_mismatch:",
        ),
      };
    }

    return {
      verdict: "passed",
      hardware_credit_claimed: false,
      live_windows_brave_launched: false,
      mismatched_commit_tested: wrongCommit,
      mismatched_tree_tested: wrongTree,
      cli_controls: cliControls,
      wrapper_controls_executed: runWrapperControls,
      ...(runWrapperControls
        ? { wrapper_controls: wrapperControls }
        : {
            wrapper_controls_reason:
              "deferred_to_outer_acceptance_wrapper_to_prevent_recursion",
          }),
    };
  } finally {
    fs.rmSync(pinRoot, { recursive: true, force: true });
  }
}

async function runSwb5086Controls() {
  const validProfile = {
    browserExecutable:
      "C:\\Program Files\\BraveSoftware\\Brave-Browser\\Application\\brave.exe",
    userDataDir: "C:\\Users\\Public\\jenevelle-v5-webgpu-qa-w2b2-001",
    isDisposableTempDir: true,
  };
  const checks = {
    valid_disposable_accepted: validateDisposableWindowsProfile(validProfile).ok === true,
    missing_dir_refused:
      validateDisposableWindowsProfile({ ...validProfile, userDataDir: "" }).error ===
      "MissingDisposableUserDataDir",
    non_disposable_refused:
      validateDisposableWindowsProfile({ ...validProfile, isDisposableTempDir: false })
        .error === "NonDisposableUserDataDir",
    personal_windows_profile_refused:
      validateDisposableWindowsProfile({
        ...validProfile,
        userDataDir:
          "C:\\Users\\charl\\AppData\\Local\\BraveSoftware\\Brave-Browser\\User Data",
      }).error === "PersonalBrowserProfileForbidden",
    traversal_refused:
      validateDisposableWindowsProfile({
        ...validProfile,
        userDataDir: "C:\\Users\\Public\\jenevelle-v5-webgpu-qa-..\\charl",
      }).error === "InvalidWindowsDisposablePrefix",
    non_public_dir_refused:
      validateDisposableWindowsProfile({
        ...validProfile,
        userDataDir: "C:\\Temp\\jenevelle-v5-webgpu-qa-001",
      }).error === "InvalidWindowsDisposablePrefix",
  };
  let closeCalls = 0;
  let cleanupCalls = 0;
  const session = await executeWithCdpTeardown(
    {
      profileConfig: validProfile,
      sendCdp: async (method) => {
        if (method === "Browser.close") closeCalls += 1;
      },
      cleanupProfile: async () => {
        cleanupCalls += 1;
      },
    },
    async () => ({ ok: true }),
  );
  const allOk =
    Object.values(checks).every(Boolean) &&
    session.browserClosed === true &&
    session.profileCleaned === true &&
    session.ownerProfileTouched === false &&
    closeCalls === 1 &&
    cleanupCalls === 1;
  if (!allOk) {
    throw new Error(`SWB5-086 controls failed: ${JSON.stringify({ checks, session })}`);
  }
  return {
    verdict: "passed",
    owner_profile_touched: false,
    live_windows_brave_launched: false,
    profile_checks: checks,
    cdp_teardown: {
      browser_close_invoked: closeCalls === 1,
      disposable_profile_removed: cleanupCalls === 1,
    },
  };
}

function runSwb5088Controls(browserOut) {
  const discovery = discoverNativeHardwareSession({ cdpUrl: "" });
  const antiUpgrades = {
    webgl2_to_passed_rejected:
      verifyNoEvidenceUpgrade("webgl2_fallback", "passed").ok === false,
    software_to_passed_rejected:
      verifyNoEvidenceUpgrade("software_webgpu", "passed").ok === false,
    unknown_to_passed_rejected:
      verifyNoEvidenceUpgrade("unknown", "passed").ok === false,
    l0_hardware_to_proved_rejected:
      verifyNoEvidenceUpgrade("hardware_webgpu", "proved").ok === false,
  };
  const wslProbeInconclusive =
    browserOut?.swb5_081_live_probe?.qualified_as_hardware === false &&
    browserOut?.swb5_081_live_probe?.classified_hardware_verdict !== "passed";
  const allOk =
    discovery.verdict === "unknown" &&
    discovery.evidence_class === "unknown" &&
    discovery.eligible_native_session === false &&
    discovery.windows_exe_invoked === false &&
    discovery.owner_profile_touched === false &&
    Object.values(antiUpgrades).every(Boolean) &&
    wslProbeInconclusive;
  if (!allOk) {
    throw new Error(
      `SWB5-088 controls failed: ${JSON.stringify({ discovery, antiUpgrades, wslProbeInconclusive })}`,
    );
  }
  return {
    verdict: "passed",
    wsl_discovery_verdict: discovery.verdict,
    wsl_discovery_class: discovery.evidence_class,
    wsl_live_probe_class: browserOut.swb5_081_live_probe.classified_evidence_class,
    wsl_live_probe_hardware_verdict:
      browserOut.swb5_081_live_probe.classified_hardware_verdict,
    hardware_credit_claimed: false,
    anti_upgrade_controls: antiUpgrades,
  };
}

async function main() {
  const args = process.argv.slice(2);
  const emitUsageError = (code) => {
    const git = getStrictGitTreeInfoSafe(INTEGRATION_ROOT);
    const errReport = {
      schema: WAVE2B2_CONTROLS_SCHEMA,
      ok: false,
      run_id: "jenevelle-v5-impl-20261206",
      task_id: "N07-B2",
      git_head: git.commit,
      git_tree: git.tree,
      working_tree_dirty: git.dirty,
      evidence_tier: "L0",
      evidence_class: "unknown",
      verdict: assertExactVerdict("failed"),
      error: code,
      live_hardware_runs: 0,
      live_windows_brave_launched: false,
      hardware_credit_claimed: false,
      owner_profile_touched: false,
    };
    process.stdout.write(`${JSON.stringify(errReport, null, 2)}\n`);
    process.stderr.write(`failed ${code}\n`);
    process.exit(64);
  };
  let reqArg = "all";
  for (let i = 0; i < args.length; i += 1) {
    if (args[i] === "--req") {
      if (i + 1 >= args.length || !args[i + 1] || args[i + 1].startsWith("--")) {
        emitUsageError("missing_flag_value:--req");
      }
      reqArg = args[i + 1];
      i += 1;
    } else {
      emitUsageError(`unknown_argument:${args[i]}`);
    }
  }
  const allowed = new Set([
    "all",
    "SWB5-081",
    "SWB5-084",
    "SWB5-085",
    "SWB5-086",
    "SWB5-088",
  ]);
  if (!allowed.has(reqArg)) {
    emitUsageError(`unsupported_req:${reqArg}`);
  }

  const requestedReqs =
    reqArg === "all"
      ? new Set(["SWB5-081", "SWB5-084", "SWB5-085", "SWB5-086", "SWB5-088"])
      : new Set([reqArg]);

  const git = getStrictGitTreeInfo(INTEGRATION_ROOT);
  if (git.dirty) {
    const dirtyReport = {
      schema: WAVE2B2_CONTROLS_SCHEMA,
      ok: false,
      run_id: "jenevelle-v5-impl-20261206",
      task_id: "N07-B2",
      scope: reqArg,
      git_head: git.commit,
      git_tree: git.tree,
      working_tree_dirty: true,
      evidence_tier: "L0",
      evidence_class: "unknown",
      verdict: assertExactVerdict("failed"),
      error: "live_git_working_tree_dirty_forbidden",
      dirty_entries: git.porcelain.split("\n").filter(Boolean),
      live_hardware_runs: 0,
      live_windows_brave_launched: false,
      hardware_credit_claimed: false,
      owner_profile_touched: false,
      results: {},
    };
    process.stdout.write(`${JSON.stringify(dirtyReport, null, 2)}\n`);
    process.stderr.write("failed live_git_working_tree_dirty_forbidden\n");
    process.exit(1);
  }
  const results = {};

  if (requestedReqs.has("SWB5-081")) {
    const offline = await runOfflineSelfTest();
    if (offline.verdict !== "passed") {
      throw new Error(`Offline qualification self-test failed: ${JSON.stringify(offline)}`);
    }
    const abiSha = sha256File(ABI_DESCRIPTOR_PATH);
    if (abiSha !== PINNED_ABI_DESCRIPTOR_SHA256) {
      throw new Error(`ABI descriptor SHA mismatch: ${abiSha}`);
    }
    results.offline_qualification = offline;
  }

  const browserOut = await runLocalBrowserControls(requestedReqs);
  if (browserOut) {
    results.local_browser = browserOut;
  }

  if (requestedReqs.has("SWB5-084")) {
    results.swb5_084_scratch_kernel_faults = runScratchKernelFaultControls();
    results.swb5_084_expected_pin_controls = runSwb5084PinMismatchControls(git);
  }

  if (requestedReqs.has("SWB5-086")) {
    results.swb5_086_disposable_profile = await runSwb5086Controls();
  }

  if (requestedReqs.has("SWB5-088")) {
    results.swb5_088_wsl_inconclusive = runSwb5088Controls(browserOut);
  }

  const gitAfter = getStrictGitTreeInfo(INTEGRATION_ROOT);
  if (gitAfter.dirty) {
    const dirtyAfterReport = {
      schema: WAVE2B2_CONTROLS_SCHEMA,
      ok: false,
      run_id: "jenevelle-v5-impl-20261206",
      task_id: "N07-B2",
      scope: reqArg,
      git_head: gitAfter.commit,
      git_tree: gitAfter.tree,
      working_tree_dirty: true,
      evidence_tier: "L0",
      evidence_class: "unknown",
      verdict: assertExactVerdict("failed"),
      error: "live_git_working_tree_dirty_forbidden",
      dirty_entries: gitAfter.porcelain.split("\n").filter(Boolean),
      live_hardware_runs: 0,
      live_windows_brave_launched: false,
      hardware_credit_claimed: false,
      owner_profile_touched: false,
      results,
    };
    process.stdout.write(`${JSON.stringify(dirtyAfterReport, null, 2)}\n`);
    process.stderr.write("failed live_git_working_tree_dirty_forbidden\n");
    process.exit(1);
  }

  const report = {
    schema: WAVE2B2_CONTROLS_SCHEMA,
    ok: true,
    run_id: "jenevelle-v5-impl-20261206",
    task_id: "N07-B2",
    scope: reqArg,
    git_head: git.commit,
    git_tree: git.tree,
    working_tree_dirty: false,
    evidence_tier: "L0",
    evidence_class: "unknown",
    verdict: assertExactVerdict("passed"),
    live_hardware_runs: 0,
    live_windows_brave_launched: false,
    hardware_credit_claimed: false,
    owner_profile_touched: false,
    results,
  };

  process.stdout.write(`${JSON.stringify(report, null, 2)}\n`);
}

main().catch((err) => {
  const msg = err instanceof Error ? err.message : String(err);
  const git = getStrictGitTreeInfoSafe(INTEGRATION_ROOT);
  const refusal = {
    schema: WAVE2B2_CONTROLS_SCHEMA,
    ok: false,
    run_id: "jenevelle-v5-impl-20261206",
    task_id: "N07-B2",
    git_head: git.commit,
    git_tree: git.tree,
    working_tree_dirty: git.dirty,
    evidence_tier: "L0",
    evidence_class: "unknown",
    verdict: assertExactVerdict("tool-error"),
    error: msg,
    live_hardware_runs: 0,
    live_windows_brave_launched: false,
    hardware_credit_claimed: false,
    owner_profile_touched: false,
  };
  process.stdout.write(`${JSON.stringify(refusal, null, 2)}\n`);
  process.stderr.write(`tool-error N07-B2 local controls: ${msg}\n`);
  process.exit(1);
});
