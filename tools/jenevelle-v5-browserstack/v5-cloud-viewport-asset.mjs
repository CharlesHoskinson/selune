#!/usr/bin/env node
/**
 * Jenevelle v5 Cloud Viewport Render & Telemetry Module + Automate Session Metadata Helper
 *
 * Strictly host-agnostic (OR-05): zero inline scripts or inline styles (100% strict CSP).
 * Served at `/assets/v5/v5-cloud-viewport.mjs` alongside `N10-B2`'s real
 * `v5-loader-app-fast.mjs` and `v5-shell-core.mjs`.
 */

import https from "node:https";
import { buildHttpsAuthContext, createRedactor } from "./launcher-seam.mjs";

export const V5_CLOUD_VIEWPORT_SCRIPT = `// Jenevelle v5 Live Cloud GPU Viewport & Telemetry Driver (Strict CSP ES Module)
(async function () {
  "use strict";

  var params = new URLSearchParams(window.location.search);
  var forceWebGL2 = params.get("forceWebGL2") === "1" || params.get("backend") === "webgl2";
  var tStart = performance.now();

  // Wait up to 4000ms for real N10-B2 v5-shell-core bootstrap (manifest verification + deferred chunks).
  async function waitForV5Shell(maxWaitMs) {
    var deadline = performance.now() + maxWaitMs;
    while (performance.now() < deadline) {
      var st = window.__jenevelleV5State;
      if (st && st.markMap && (st.markMap.deferred_bootstrap_admitted !== undefined || st.refusal)) {
        return st;
      }
      await new Promise(function (r) { setTimeout(r, 40); });
    }
    return window.__jenevelleV5State || null;
  }

  function nextFrame() {
    return new Promise(function (resolve) {
      if (typeof requestAnimationFrame === "function") {
        requestAnimationFrame(function (ts) { resolve(ts); });
      } else {
        setTimeout(function () { resolve(performance.now()); }, 16);
      }
    });
  }

  function countPixelStats(rgbaA, rgbaB, bgR, bgG, bgB) {
    var nonBg = 0;
    var diffBytes = 0;
    var len = rgbaA.length;
    for (var i = 0; i < len; i += 4) {
      var dr = Math.abs(rgbaA[i] - bgR);
      var dg = Math.abs(rgbaA[i + 1] - bgG);
      var db = Math.abs(rgbaA[i + 2] - bgB);
      if (dr + dg + db > 18) nonBg += 1;
    }
    if (rgbaB && rgbaB.length === len) {
      for (var j = 0; j < len; j += 1) {
        if (Math.abs(rgbaA[j] - rgbaB[j]) > 2) diffBytes += 1;
      }
    }
    return { non_bg: nonBg, total_pixels: len / 4, frame_diff_bytes: diffBytes };
  }

  function replaceCanvasElement(oldCanvas) {
    var fresh = document.createElement("canvas");
    fresh.id = oldCanvas.id;
    fresh.width = oldCanvas.width;
    fresh.height = oldCanvas.height;
    fresh.className = oldCanvas.className;
    if (oldCanvas.parentNode) {
      oldCanvas.parentNode.replaceChild(fresh, oldCanvas);
    }
    return fresh;
  }

  var shellState = await waitForV5Shell(4000);
  var canvas = document.getElementById("jenevelle-canvas");
  if (!canvas) {
    canvas = document.createElement("canvas");
    canvas.id = "jenevelle-canvas";
    canvas.width = 640;
    canvas.height = 360;
    document.body.appendChild(canvas);
  }

  var adapterObs = {
    adapter_present: false,
    is_fallback_adapter: null,
    vendor: "",
    architecture: "",
    device: "",
    description: ""
  };
  var unitLimits = {
    maxSampledTexturesPerShaderStage: null,
    maxSamplersPerShaderStage: null,
    MAX_TEXTURE_IMAGE_UNITS: null
  };
  var nativeWgsl = {
    real_gpu_device: false,
    wgsl_submissions: 0,
    readbacks_ok: false
  };
  var webgl2Info = {
    available: false,
    renderer: "",
    vendor: "",
    unmasked_renderer: "",
    unmasked_vendor: ""
  };

  var activeBackend = "none";
  var webgl2PixelsOk = false;
  var sampledRegions = [];
  var animationChanged = false;
  var frameSamplesMs = [];
  var cpuStagingMs = 0;
  var gpuTimestampAvailable = false;
  var gpuTimingMs = null;
  var webgpuBoundCanvas = false;
  var errorNote = null;

  // --- Attempt 1: Native WebGPU WGSL Pipeline + Real GPU Readback ---
  if (!forceWebGL2 && navigator.gpu && typeof navigator.gpu.requestAdapter === "function") {
    try {
      var adapter = await navigator.gpu.requestAdapter();
      if (adapter) {
        var info = adapter.info || {};
        adapterObs.adapter_present = true;
        adapterObs.is_fallback_adapter =
          typeof info.isFallbackAdapter === "boolean"
            ? info.isFallbackAdapter
            : typeof adapter.isFallbackAdapter === "boolean"
              ? adapter.isFallbackAdapter
              : null;
        adapterObs.vendor = typeof info.vendor === "string" ? info.vendor : "";
        adapterObs.architecture = typeof info.architecture === "string" ? info.architecture : "";
        adapterObs.device = typeof info.device === "string" ? info.device : "";
        adapterObs.description = typeof info.description === "string" ? info.description : "";
        if (adapter.limits) {
          unitLimits.maxSampledTexturesPerShaderStage =
            Number(adapter.limits.maxSampledTexturesPerShaderStage || 0);
          unitLimits.maxSamplersPerShaderStage =
            Number(adapter.limits.maxSamplersPerShaderStage || 0);
        }

        var device = await adapter.requestDevice();
        var ctx = canvas.getContext("webgpu");
        if (device && ctx) {
          webgpuBoundCanvas = true;
          var preferredFmt = navigator.gpu.getPreferredCanvasFormat
            ? navigator.gpu.getPreferredCanvasFormat()
            : "bgra8unorm";
          ctx.configure({ device: device, format: preferredFmt, alphaMode: "opaque" });

          var wgslCode = [
            "struct Uniforms { phase: f32, _p1: f32, _p2: f32, _p3: f32 };",
            "@group(0) @binding(0) var<uniform> u: Uniforms;",
            "struct VSOut { @builtin(position) pos: vec4<f32>, @location(0) col: vec3<f32> };",
            "@vertex fn vs(@builtin(vertex_index) vi: u32) -> VSOut {",
            "  var pts = array<vec2<f32>, 3>(",
            "    vec2<f32>(0.0, 0.72),",
            "    vec2<f32>(-0.68, -0.58),",
            "    vec2<f32>(0.68, -0.58)",
            "  );",
            "  var cols = array<vec3<f32>, 3>(",
            "    vec3<f32>(0.92, 0.56, 0.22),",
            "    vec3<f32>(0.24, 0.64, 0.94),",
            "    vec3<f32>(0.36, 0.88, 0.62)",
            "  );",
            "  var p = pts[vi];",
            "  var c = cos(u.phase); var s = sin(u.phase);",
            "  var rot = vec2<f32>(p.x * c - p.y * s, p.x * s + p.y * c);",
            "  var out: VSOut;",
            "  out.pos = vec4<f32>(rot, 0.0, 1.0);",
            "  out.col = cols[vi];",
            "  return out;",
            "}",
            "@fragment fn fs(in: VSOut) -> @location(0) vec4<f32> {",
            "  let lit = 0.55 + 0.45 * abs(sin(u.phase + in.col.r));",
            "  return vec4<f32>(in.col * lit, 1.0);",
            "}"
          ].join("\\n");

          var shaderMod = device.createShaderModule({ code: wgslCode });
          var uniBuf = device.createBuffer({
            size: 16,
            usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST
          });
          var bgl = device.createBindGroupLayout({
            entries: [{ binding: 0, visibility: GPUShaderStage.VERTEX | GPUShaderStage.FRAGMENT, buffer: { type: "uniform" } }]
          });
          var bg = device.createBindGroup({
            layout: bgl,
            entries: [{ binding: 0, resource: { buffer: uniBuf } }]
          });
          var pipeLayout = device.createPipelineLayout({ bindGroupLayouts: [bgl] });

          var canvasPipe = device.createRenderPipeline({
            layout: pipeLayout,
            vertex: { module: shaderMod, entryPoint: "vs" },
            fragment: { module: shaderMod, entryPoint: "fs", targets: [{ format: preferredFmt }] },
            primitive: { topology: "triangle-list" }
          });

          // Offscreen 64x64 rgba8unorm readback target (bytesPerRow = 256, aligned).
          var rbW = 64, rbH = 64, bytesPerRow = 256;
          var rbTex = device.createTexture({
            size: [rbW, rbH, 1],
            format: "rgba8unorm",
            usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.COPY_SRC
          });
          var rbPipe = device.createRenderPipeline({
            layout: pipeLayout,
            vertex: { module: shaderMod, entryPoint: "vs" },
            fragment: { module: shaderMod, entryPoint: "fs", targets: [{ format: "rgba8unorm" }] },
            primitive: { topology: "triangle-list" }
          });

          async function renderAndReadback(phaseVal) {
            var stageT0 = performance.now();
            device.queue.writeBuffer(uniBuf, 0, new Float32Array([phaseVal, 0, 0, 0]));
            var enc = device.createCommandEncoder();
            var cPass = enc.beginRenderPass({
              colorAttachments: [{
                view: ctx.getCurrentTexture().createView(),
                clearValue: { r: 0.04, g: 0.07, b: 0.14, a: 1.0 },
                loadOp: "clear",
                storeOp: "store"
              }]
            });
            cPass.setPipeline(canvasPipe);
            cPass.setBindGroup(0, bg);
            cPass.draw(3);
            cPass.end();

            var rPass = enc.beginRenderPass({
              colorAttachments: [{
                view: rbTex.createView(),
                clearValue: { r: 0.04, g: 0.07, b: 0.14, a: 1.0 },
                loadOp: "clear",
                storeOp: "store"
              }]
            });
            rPass.setPipeline(rbPipe);
            rPass.setBindGroup(0, bg);
            rPass.draw(3);
            rPass.end();

            var readBuf = device.createBuffer({
              size: bytesPerRow * rbH,
              usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ
            });
            enc.copyTextureToBuffer(
              { texture: rbTex },
              { buffer: readBuf, bytesPerRow: bytesPerRow },
              [rbW, rbH, 1]
            );
            device.queue.submit([enc.finish()]);
            nativeWgsl.wgsl_submissions += 1;
            cpuStagingMs = Math.max(cpuStagingMs, performance.now() - stageT0);

            await readBuf.mapAsync(GPUMapMode.READ);
            var copy = new Uint8Array(readBuf.getMappedRange().slice(0));
            readBuf.unmap();
            readBuf.destroy();
            return copy;
          }

          var rb0 = await renderAndReadback(0.0);
          var prevTs = await nextFrame();
          for (var f = 1; f <= 10; f += 1) {
            var stageStart = performance.now();
            device.queue.writeBuffer(uniBuf, 0, new Float32Array([f * 0.18, 0, 0, 0]));
            var encF = device.createCommandEncoder();
            var passF = encF.beginRenderPass({
              colorAttachments: [{
                view: ctx.getCurrentTexture().createView(),
                clearValue: { r: 0.04, g: 0.07, b: 0.14, a: 1.0 },
                loadOp: "clear",
                storeOp: "store"
              }]
            });
            passF.setPipeline(canvasPipe);
            passF.setBindGroup(0, bg);
            passF.draw(3);
            passF.end();
            device.queue.submit([encF.finish()]);
            nativeWgsl.wgsl_submissions += 1;
            cpuStagingMs = Math.max(cpuStagingMs, performance.now() - stageStart);
            var curTs = await nextFrame();
            frameSamplesMs.push(Math.max(0.001, curTs - prevTs));
            prevTs = curTs;
          }
          var rb1 = await renderAndReadback(1.95);
          var stats = countPixelStats(rb0, rb1, 10, 18, 36);
          nativeWgsl.real_gpu_device = true;
          nativeWgsl.readbacks_ok = stats.non_bg > 0 && stats.frame_diff_bytes > 0;
          activeBackend = "webgpu";
          sampledRegions = [{
            name: "webgpu_readback_64x64",
            non_bg: stats.non_bg,
            total_pixels: stats.total_pixels,
            frame_diff_bytes: stats.frame_diff_bytes
          }];
          animationChanged = stats.frame_diff_bytes > 0;
        }
      }
    } catch (e) {
      errorNote = String((e && e.message) || e);
    }
  }

  // --- Attempt 2: Real WebGL2 GLSL ES 3.00 Pipeline (Forced WebGL2 or Clean Fallback on Fresh Canvas) ---
  if (activeBackend !== "webgpu") {
    if (webgpuBoundCanvas) {
      canvas = replaceCanvasElement(canvas);
    }
    try {
      var gl = canvas.getContext("webgl2", { preserveDrawingBuffer: true, antialias: true });
      if (gl) {
        webgl2Info.available = true;
        unitLimits.MAX_TEXTURE_IMAGE_UNITS = Number(gl.getParameter(gl.MAX_TEXTURE_IMAGE_UNITS) || 0);
        webgl2Info.renderer = String(gl.getParameter(gl.RENDERER) || "");
        webgl2Info.vendor = String(gl.getParameter(gl.VENDOR) || "");
        var dbg = gl.getExtension("WEBGL_debug_renderer_info");
        if (dbg) {
          webgl2Info.unmasked_renderer = String(gl.getParameter(dbg.UNMASKED_RENDERER_WEBGL) || "");
          webgl2Info.unmasked_vendor = String(gl.getParameter(dbg.UNMASKED_VENDOR_WEBGL) || "");
        }

        var vsSrc = [
          "#version 300 es",
          "in vec2 aPos;",
          "in vec3 aCol;",
          "uniform float uPhase;",
          "out vec3 vCol;",
          "void main() {",
          "  float c = cos(uPhase); float s = sin(uPhase);",
          "  vec2 rot = vec2(aPos.x * c - aPos.y * s, aPos.x * s + aPos.y * c);",
          "  gl_Position = vec4(rot, 0.0, 1.0);",
          "  vCol = aCol;",
          "}"
        ].join("\\n");
        var fsSrc = [
          "#version 300 es",
          "precision highp float;",
          "in vec3 vCol;",
          "uniform float uPhase;",
          "out vec4 outCol;",
          "void main() {",
          "  float lit = 0.55 + 0.45 * abs(sin(uPhase + vCol.r));",
          "  outCol = vec4(vCol * lit, 1.0);",
          "}"
        ].join("\\n");

        function compile(type, src) {
          var s = gl.createShader(type);
          gl.shaderSource(s, src);
          gl.compileShader(s);
          if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) {
            throw new Error(gl.getShaderInfoLog(s) || "shader_compile_failed");
          }
          return s;
        }

        var prog = gl.createProgram();
        gl.attachShader(prog, compile(gl.VERTEX_SHADER, vsSrc));
        gl.attachShader(prog, compile(gl.FRAGMENT_SHADER, fsSrc));
        gl.linkProgram(prog);
        if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
          throw new Error(gl.getProgramInfoLog(prog) || "program_link_failed");
        }

        var verts = new Float32Array([
          0.0, 0.72, 0.92, 0.56, 0.22,
          -0.68, -0.58, 0.24, 0.64, 0.94,
          0.68, -0.58, 0.36, 0.88, 0.62
        ]);
        var vbo = gl.createBuffer();
        gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
        gl.bufferData(gl.ARRAY_BUFFER, verts, gl.STATIC_DRAW);

        var locPos = gl.getAttribLocation(prog, "aPos");
        var locCol = gl.getAttribLocation(prog, "aCol");
        var locPhase = gl.getUniformLocation(prog, "uPhase");

        gl.useProgram(prog);
        gl.enableVertexAttribArray(locPos);
        gl.vertexAttribPointer(locPos, 2, gl.FLOAT, false, 20, 0);
        gl.enableVertexAttribArray(locCol);
        gl.vertexAttribPointer(locCol, 3, gl.FLOAT, false, 20, 8);

        function drawGlFrame(phaseVal) {
          var s0 = performance.now();
          gl.viewport(0, 0, canvas.width, canvas.height);
          gl.clearColor(0.04, 0.07, 0.14, 1.0);
          gl.clear(gl.COLOR_BUFFER_BIT);
          gl.uniform1f(locPhase, phaseVal);
          gl.drawArrays(gl.TRIANGLES, 0, 3);
          gl.finish();
          cpuStagingMs = Math.max(cpuStagingMs, performance.now() - s0);
        }

        var rx = Math.floor(canvas.width / 2) - 32;
        var ry = Math.floor(canvas.height / 2) - 32;
        drawGlFrame(0.0);
        var px0 = new Uint8Array(64 * 64 * 4);
        gl.readPixels(rx, ry, 64, 64, gl.RGBA, gl.UNSIGNED_BYTE, px0);

        var prevTsGl = await nextFrame();
        for (var gf = 1; gf <= 10; gf += 1) {
          drawGlFrame(gf * 0.18);
          var curTsGl = await nextFrame();
          frameSamplesMs.push(Math.max(0.001, curTsGl - prevTsGl));
          prevTsGl = curTsGl;
        }
        drawGlFrame(1.95);
        var px1 = new Uint8Array(64 * 64 * 4);
        gl.readPixels(rx, ry, 64, 64, gl.RGBA, gl.UNSIGNED_BYTE, px1);

        var glStats = countPixelStats(px0, px1, 10, 18, 36);
        activeBackend = "webgl2";
        webgl2PixelsOk = glStats.non_bg > 0 && glStats.frame_diff_bytes > 0;
        sampledRegions = [{
          name: "webgl2_readpixels_64x64",
          non_bg: glStats.non_bg,
          total_pixels: glStats.total_pixels,
          frame_diff_bytes: glStats.frame_diff_bytes
        }];
        animationChanged = glStats.frame_diff_bytes > 0;
      }
    } catch (glErr) {
      errorNote = (errorNote ? errorNote + "; " : "") + String((glErr && glErr.message) || glErr);
    }
  }

  window.__JENEVELLE_CLOUD_RESULT__ = {
    active_backend: activeBackend,
    webgl2_pixels_ok: webgl2PixelsOk,
    adapter_observation: adapterObs,
    native_wgsl_execution: nativeWgsl,
    unit_allocation_limits: unitLimits,
    webgl2_info: webgl2Info,
    user_agent: navigator.userAgent || "",
    is_secure_context: Boolean(window.isSecureContext),
    v5_candidate_shell: {
      present: Boolean(shellState),
      flavor: shellState ? shellState.flavor : null,
      manifest_verified: shellState ? Boolean(shellState.manifestVerified) : false,
      admitted_deferred_count:
        shellState && Array.isArray(shellState.admittedDeferred)
          ? shellState.admittedDeferred.length
          : 0,
      worker_ready: shellState ? Boolean(shellState.workerReady) : false,
      generation: shellState ? shellState.generation : 0,
      refusal: shellState ? shellState.refusal : null
    },
    pixel_evidence: {
      viewport: { width: window.innerWidth, height: window.innerHeight },
      render_target: { width: canvas.width, height: canvas.height },
      sampled_regions: sampledRegions,
      animation_or_skinned_change: animationChanged
    },
    timing_raw: {
      frame_samples_ms: frameSamplesMs,
      clock_source: "performance.now",
      cpu_staging_interval_ms: cpuStagingMs,
      gpu_timestamp_available: gpuTimestampAvailable,
      gpu_timing_ms: gpuTimingMs
    },
    elapsed_ms: Number((performance.now() - tStart).toFixed(2)),
    error_note: errorNote
  };
  window.__JENEVELLE_CLOUD_DONE__ = true;
})();
`;

/**
 * Queries BrowserStack Automate Session REST API over HTTPS Basic auth to
 * capture sanitized provider-observed OS/browser/device metadata.
 * NEVER fabricates provider graphics corroboration if absent from API payload.
 */
export async function fetchBrowserStackSessionMetadata(sessionId, credentials, redactor = null) {
  const safeRedactor = redactor || createRedactor(credentials);
  const urlStr = `https://api.browserstack.com/automate/sessions/${encodeURIComponent(sessionId)}.json`;
  const authCtx = buildHttpsAuthContext(credentials, urlStr);
  if (!authCtx.ok) {
    return { ok: false, reason: authCtx.reason, session: null };
  }

  return new Promise((resolve) => {
    const req = https.get(
      urlStr,
      {
        headers: {
          Authorization: authCtx.headers.Authorization,
          Accept: "application/json",
        },
        timeout: 12000,
      },
      (res) => {
        const chunks = [];
        res.on("data", (c) => chunks.push(c));
        res.on("end", () => {
          const raw = Buffer.concat(chunks).toString("utf8");
          try {
            const parsed = JSON.parse(raw);
            const s = parsed && parsed.automation_session ? parsed.automation_session : {};
            const sanitized = safeRedactor.redactValue({
              hashed_id: s.hashed_id || sessionId,
              name: s.name || null,
              os: s.os || null,
              os_version: s.os_version || null,
              browser: s.browser || null,
              browser_version: s.browser_version || null,
              device: s.device || null,
              status: s.status || null,
              duration_s: typeof s.duration === "number" ? s.duration : null,
              reason: s.reason || null,
            });
            resolve({
              ok: res.statusCode >= 200 && res.statusCode < 300,
              http_status: res.statusCode,
              session: sanitized,
              // BrowserStack Automate session JSON does not expose host GPU model/driver/backend corroboration.
              provider_graphics_corroboration: {
                available: false,
                gpu_model: null,
                driver: null,
                graphics_backend: null,
                reason: "browserstack_automate_api_omits_host_gpu_driver_backend",
              },
            });
          } catch {
            resolve({
              ok: false,
              http_status: res.statusCode,
              reason: "session_meta_parse_error",
              session: null,
              provider_graphics_corroboration: {
                available: false,
                gpu_model: null,
                driver: null,
                graphics_backend: null,
              },
            });
          }
        });
      }
    );
    req.on("timeout", () => {
      req.destroy(new Error("session_meta_timeout"));
    });
    req.on("error", (err) => {
      resolve({
        ok: false,
        reason: safeRedactor.redactString((err && err.message) || "session_meta_error"),
        session: null,
        provider_graphics_corroboration: {
          available: false,
          gpu_model: null,
          driver: null,
          graphics_backend: null,
        },
      });
    });
  });
}
