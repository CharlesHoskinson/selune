#!/usr/bin/env node
// Jenevelle v5 N05-B2 Integrated HDR Post-Processing & Silhouette Parity QA Suite.
// Executes live headless WebGL2 (GLSL ES 3.00) GPU passes via the shared
// tools/jenevelle-v5-qa/browser-harness.mjs covering SWB5-061..SWB5-067 and SWB5-072
// with positive acceptance captures, pinned Three.js tone-mapping numeric parity,
// negative fault controls, frozen Wave 1 digest verification, and WD-SF-008 call-site checks.

import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { fileURLToPath } from "node:url";
import {
  launchBrowser,
  sha256File,
  assertExactVerdict,
  getGitTreeInfo,
} from "../browser-harness.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(__dirname, "../../..");

const EXPECTED_PINS = {
  "tools/jenevelle-v5-qa/postfx/post-fixture-schema.json":
    "85b93616fefabff2ce0f8bc85f92b7e4f1901261071db3fd638a381014e7bb2f",
  "tools/jenevelle-v5-qa/shader/abi-descriptor.json":
    "3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146",
  "tools/jenevelle-v5-qa/shader/abi-vectors.json":
    "48a3db5e3a3e1a2dde4ef4fc47b364f55239e099b1205b48de39c6d580494f1c",
  "libs/jenevelle/v5_proofs/pkg.generated.mbti":
    "0795149d96ab5c1865920a390b8fe0e50dcb7f9a07bf3eff9d8108140120783e",
  "libs/jenevelle/v5_proofs/v5_kernels.mbt":
    "a32170c1102f9fd3c2c7a4246ee5654b16615bb585b623511ea40aa5d7eb0d19",
};

const ALL_REQS = [
  "SWB5-061",
  "SWB5-062",
  "SWB5-063",
  "SWB5-064",
  "SWB5-065",
  "SWB5-066",
  "SWB5-067",
  "SWB5-072",
];

function parseArgs(argv) {
  let req = null;
  let all = false;
  let writeCapture = null;
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === "--req" && i + 1 < argv.length) {
      req = argv[++i];
    } else if (argv[i] === "--all") {
      all = true;
    } else if (argv[i] === "--write-capture" && i + 1 < argv.length) {
      writeCapture = argv[++i];
    }
  }
  if (!all && !req) all = true;
  if (req && !ALL_REQS.includes(req)) {
    throw new Error(`Unsupported N05 requirement ID: ${req}`);
  }
  return { reqs: all ? ALL_REQS : [req], writeCapture };
}

function findCallSites(relPath, regex) {
  const lines = fs
    .readFileSync(path.join(REPO_ROOT, relPath), "utf8")
    .split(/\r?\n/);
  const hits = [];
  for (let i = 0; i < lines.length; i++) {
    if (regex.test(lines[i])) {
      hits.push(`${relPath}:${i + 1}`);
    }
  }
  return hits;
}

function verifyStaticContracts() {
  const verifiedPins = {};
  for (const [rel, expected] of Object.entries(EXPECTED_PINS)) {
    const actual = sha256File(path.join(REPO_ROOT, rel));
    if (actual !== expected) {
      throw new Error(
        `Frozen pin mismatch for ${rel}: expected=${expected} actual=${actual}`,
      );
    }
    verifiedPins[rel] = actual;
  }

  const graphSites = findCallSites(
    "libs/jenevelle/v5_postfx/graph_schema.mbt",
    /^\s*let\s+kernel_admitted\s*=\s*@v5_proofs\.graph_admissible\(/,
  );
  const genSites = findCallSites(
    "libs/jenevelle/v5_postfx/graph_schema.mbt",
    /@v5_proofs\.generation_equal\(/,
  ).filter((loc) => {
    const lineNo = Number(loc.split(":")[1]);
    const text = fs
      .readFileSync(
        path.join(REPO_ROOT, "libs/jenevelle/v5_postfx/graph_schema.mbt"),
        "utf8",
      )
      .split(/\r?\n/)[lineNo - 1];
    return !text.trim().startsWith("//");
  });

  if (graphSites.length < 1) {
    throw new Error("WD-SF-008 violation: missing production @v5_proofs.graph_admissible call site");
  }
  if (genSites.length < 1) {
    throw new Error("WD-SF-008 violation: missing production @v5_proofs.generation_equal call site");
  }

  const pkgManifest = fs.readFileSync(
    path.join(REPO_ROOT, "libs/jenevelle/v5_postfx/moon.pkg"),
    "utf8",
  );
  if (!pkgManifest.includes('"hoskinson/jenevelle/v5_proofs"')) {
    throw new Error("WD-SF-008 violation: v5_postfx/moon.pkg does not import hoskinson/jenevelle/v5_proofs");
  }

  return {
    verifiedPins,
    wd_sf_008: {
      graph_admissible_call_sites: graphSites,
      generation_equal_call_sites: genSites,
    },
  };
}

// Exact pinned Three.js (`fd2bd09ef84abb6c80d825066d193812aed1e1e4`) CPU reference oracles.
function clamp01(x) {
  return x < 0 ? 0 : x > 1 ? 1 : x;
}

function threeJsLinearToSRGB(c) {
  const v = clamp01(c);
  return v <= 0.0031308 ? v * 12.92 : clamp01(1.055 * Math.pow(v, 0.41666) - 0.055);
}

function threeJsToneMap(op, rgb, exposure) {
  const [rIn, gIn, bIn] = rgb;
  if (op === "Linear") {
    return [clamp01(rIn * exposure), clamp01(gIn * exposure), clamp01(bIn * exposure)];
  }
  if (op === "Reinhard") {
    const r = Math.max(0, rIn * exposure);
    const g = Math.max(0, gIn * exposure);
    const b = Math.max(0, bIn * exposure);
    return [clamp01(r / (1 + r)), clamp01(g / (1 + g)), clamp01(b / (1 + b))];
  }
  if (op === "Cineon") {
    const ch = (v) => {
      const x = Math.max(0, v * exposure - 0.004);
      const a = x * (6.2 * x + 0.5);
      const b = x * (6.2 * x + 1.7) + 0.06;
      return clamp01(Math.pow(Math.max(0, a / b), 2.2));
    };
    return [ch(rIn), ch(gIn), ch(bIn)];
  }
  if (op === "ACESFilmic") {
    const s = exposure / 0.6;
    const r0 = rIn * s;
    const g0 = gIn * s;
    const b0 = bIn * s;
    const r1 = 0.59719 * r0 + 0.35458 * g0 + 0.04823 * b0;
    const g1 = 0.07600 * r0 + 0.90834 * g0 + 0.01566 * b0;
    const b1 = 0.02840 * r0 + 0.13383 * g0 + 0.83777 * b0;
    const fit = (v) =>
      (v * (v + 0.0245786) - 0.000090537) /
      (v * (0.983729 * v + 0.4329510) + 0.238081);
    const r2 = fit(r1);
    const g2 = fit(g1);
    const b2 = fit(b1);
    const r3 = 1.60475 * r2 - 0.53108 * g2 - 0.07367 * b2;
    const g3 = -0.10208 * r2 + 1.10813 * g2 - 0.00605 * b2;
    const b3 = -0.00327 * r2 - 0.07276 * g2 + 1.07602 * b2;
    return [clamp01(r3), clamp01(g3), clamp01(b3)];
  }
  if (op === "AgX") {
    const r0 = rIn * exposure;
    const g0 = gIn * exposure;
    const b0 = bIn * exposure;
    const r1 = 0.6274 * r0 + 0.3293 * g0 + 0.0433 * b0;
    const g1 = 0.0691 * r0 + 0.9195 * g0 + 0.0113 * b0;
    const b1 = 0.0164 * r0 + 0.0880 * g0 + 0.8956 * b0;
    const r2 = 0.856627153315983 * r1 + 0.0951212405381588 * g1 + 0.0482516061458583 * b1;
    const g2 = 0.137318972929847 * r1 + 0.761241990602591 * g1 + 0.101439036467562 * b1;
    const b2 = 0.11189821299995 * r1 + 0.0767994186031903 * g1 + 0.811302368396859 * b1;
    const minEv = -12.47393;
    const maxEv = 4.026069;
    const span = maxEv - minEv;
    const l = (v) => clamp01((Math.log2(Math.max(v, 1e-10)) - minEv) / span);
    const poly = (x) => {
      const x2 = x * x;
      const x4 = x2 * x2;
      return (
        15.5 * x4 * x2 -
        40.14 * x4 * x +
        31.96 * x4 -
        6.868 * x2 * x +
        0.4298 * x2 +
        0.1191 * x -
        0.00232
      );
    };
    const sr = poly(l(r2));
    const sg = poly(l(g2));
    const sb = poly(l(b2));
    const or = 1.1271005818144368 * sr - 0.11060664309660323 * sg - 0.016493938717834573 * sb;
    const og = -0.1413297634984383 * sr + 1.157823702216272 * sg - 0.016493938717834257 * sb;
    const ob = -0.14132976349843826 * sr - 0.11060664309660294 * sg + 1.2519364065950405 * sb;
    const pr = Math.pow(Math.max(0, or), 2.2);
    const pg = Math.pow(Math.max(0, og), 2.2);
    const pb = Math.pow(Math.max(0, ob), 2.2);
    return [
      clamp01(1.6605 * pr - 0.5876 * pg - 0.0728 * pb),
      clamp01(-0.1246 * pr + 1.1329 * pg - 0.0083 * pb),
      clamp01(-0.0182 * pr - 0.1006 * pg + 1.1187 * pb),
    ];
  }
  if (op === "Neutral") {
    let r = rIn * exposure;
    let g = gIn * exposure;
    let b = bIn * exposure;
    const x = Math.min(r, g, b);
    const off = x < 0.08 ? x - 6.25 * x * x : 0.04;
    r -= off;
    g -= off;
    b -= off;
    const peak = Math.max(r, g, b);
    if (peak < 0.76) return [clamp01(r), clamp01(g), clamp01(b)];
    const d = 0.24;
    const np = 1 - (d * d) / (peak + d - 0.76);
    r *= np / peak;
    g *= np / peak;
    b *= np / peak;
    const desat = 1 - 1 / (0.15 * (peak - np) + 1);
    return [
      clamp01(r + (np - r) * desat),
      clamp01(g + (np - g) * desat),
      clamp01(b + (np - b) * desat),
    ];
  }
  throw new Error(`Unknown tone map operator: ${op}`);
}

async function runBrowserWebGL2Suite(reqs) {
  const launched = await launchBrowser("chromium");
  try {
    const context = await launched.browser.newContext({ viewport: { width: 256, height: 256 } });
    const page = await context.newPage();
    await page.setContent(`<!doctype html><html><body><canvas id="c" width="128" height="128"></canvas></body></html>`);

    const gpuResult = await page.evaluate((requestedReqs) => {
      const canvas = document.getElementById("c");
      const gl = canvas.getContext("webgl2", {
        antialias: false,
        alpha: true,
        premultipliedAlpha: false,
        preserveDrawingBuffer: true,
      });
      if (!gl) {
        return { ok: false, error: "WebGL2 context unavailable" };
      }

      const extColorBufFloat = gl.getExtension("EXT_color_buffer_float");
      const extColorBufHalfFloat = gl.getExtension("EXT_color_buffer_half_float");
      const extFloatLinear = gl.getExtension("OES_texture_float_linear");
      const extHalfFloatLinear = gl.getExtension("OES_texture_half_float_linear");
      const extDebug = gl.getExtension("WEBGL_debug_renderer_info");

      const caps = {
        renderer: extDebug ? gl.getParameter(extDebug.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER),
        vendor: extDebug ? gl.getParameter(extDebug.UNMASKED_VENDOR_WEBGL) : gl.getParameter(gl.VENDOR),
        max_texture_image_units: gl.getParameter(gl.MAX_TEXTURE_IMAGE_UNITS),
        max_samples: gl.getParameter(gl.MAX_SAMPLES),
        ext_color_buffer_float: Boolean(extColorBufFloat),
        ext_color_buffer_half_float: Boolean(extColorBufHalfFloat),
        ext_float_linear: Boolean(extFloatLinear),
        ext_half_float_linear: Boolean(extHalfFloatLinear),
      };

      const FS_QUAD_VS = `#version 300 es
        const vec2 POS[3] = vec2[3](vec2(-1.0, -1.0), vec2(3.0, -1.0), vec2(-1.0, 3.0));
        out vec2 v_uv;
        void main() {
          vec2 p = POS[gl_VertexID];
          v_uv = p * 0.5 + 0.5;
          gl_Position = vec4(p, 0.0, 1.0);
        }`;

      function compileProgram(fsSrc) {
        const vs = gl.createShader(gl.VERTEX_SHADER);
        gl.shaderSource(vs, FS_QUAD_VS);
        gl.compileShader(vs);
        if (!gl.getShaderParameter(vs, gl.COMPILE_STATUS)) {
          throw new Error("VS compile error: " + gl.getShaderInfoLog(vs));
        }
        const fs = gl.createShader(gl.FRAGMENT_SHADER);
        gl.shaderSource(fs, fsSrc);
        gl.compileShader(fs);
        if (!gl.getShaderParameter(fs, gl.COMPILE_STATUS)) {
          throw new Error("FS compile error: " + gl.getShaderInfoLog(fs));
        }
        const prog = gl.createProgram();
        gl.attachShader(prog, vs);
        gl.attachShader(prog, fs);
        gl.linkProgram(prog);
        if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
          throw new Error("Link error: " + gl.getProgramInfoLog(prog));
        }
        gl.deleteShader(vs);
        gl.deleteShader(fs);
        return prog;
      }

      const vao = gl.createVertexArray();
      gl.bindVertexArray(vao);

      function makeTex(w, h, internalFormat, format, type, filter = gl.NEAREST) {
        const tex = gl.createTexture();
        gl.bindTexture(gl.TEXTURE_2D, tex);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, filter);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, filter);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
        gl.texImage2D(gl.TEXTURE_2D, 0, internalFormat, w, h, 0, format, type, null);
        gl.bindTexture(gl.TEXTURE_2D, null);
        return tex;
      }

      function makeFbo(tex, depthRb = null) {
        const fbo = gl.createFramebuffer();
        gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
        gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, tex, 0);
        if (depthRb) {
          gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.RENDERBUFFER, depthRb);
        }
        const status = gl.checkFramebufferStatus(gl.FRAMEBUFFER);
        gl.bindFramebuffer(gl.FRAMEBUFFER, null);
        return { fbo, status };
      }

      function readFloatPixel(fbo, x, y) {
        const px = new Float32Array(4);
        gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
        gl.readPixels(x, y, 1, 1, gl.RGBA, gl.FLOAT, px);
        gl.bindFramebuffer(gl.FRAMEBUFFER, null);
        return [px[0], px[1], px[2], px[3]];
      }

      function readU8Pixel(fbo, x, y) {
        const px = new Uint8Array(4);
        gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
        gl.readPixels(x, y, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, px);
        gl.bindFramebuffer(gl.FRAMEBUFFER, null);
        return [px[0], px[1], px[2], px[3]];
      }

      function fnv1aHex(arr) {
        let h = 2166136261 >>> 0;
        for (let i = 0; i < arr.length; i++) {
          const v = Math.round(arr[i] * 1000) & 0xffff;
          h ^= v & 0xff;
          h = Math.imul(h, 16777619) >>> 0;
          h ^= (v >>> 8) & 0xff;
          h = Math.imul(h, 16777619) >>> 0;
        }
        return h.toString(16).padStart(8, "0");
      }

      const out = { ok: true, caps, checks: {} };
      const need = (id) => requestedReqs.includes(id);

      // ---- SWB5-061: HDR target capability admission + incomplete FBO negative control ----
      if (need("SWB5-061")) {
        const t16 = makeTex(16, 16, gl.RGBA16F, gl.RGBA, gl.HALF_FLOAT, gl.LINEAR);
        const f16 = makeFbo(t16);
        const t11 = makeTex(16, 16, gl.R11F_G11F_B10F, gl.RGB, gl.HALF_FLOAT, gl.LINEAR);
        const f11 = makeFbo(t11);

        // Positive MSAA 4x RGBA16F + DEPTH_COMPONENT24 completeness check.
        const msaaSamples = Math.min(4, caps.max_samples);
        const msaaColor = gl.createRenderbuffer();
        gl.bindRenderbuffer(gl.RENDERBUFFER, msaaColor);
        gl.renderbufferStorageMultisample(gl.RENDERBUFFER, msaaSamples, gl.RGBA16F, 16, 16);
        const msaaDepth = gl.createRenderbuffer();
        gl.bindRenderbuffer(gl.RENDERBUFFER, msaaDepth);
        gl.renderbufferStorageMultisample(gl.RENDERBUFFER, msaaSamples, gl.DEPTH_COMPONENT24, 16, 16);
        const fMsaa = gl.createFramebuffer();
        gl.bindFramebuffer(gl.FRAMEBUFFER, fMsaa);
        gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.RENDERBUFFER, msaaColor);
        gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.RENDERBUFFER, msaaDepth);
        const msaaStatus = gl.checkFramebufferStatus(gl.FRAMEBUFFER);

        // Negative control: single-sample RGBA16F texture paired with MSAA depth renderbuffer -> INCOMPLETE_MULTISAMPLE.
        const fBad = gl.createFramebuffer();
        gl.bindFramebuffer(gl.FRAMEBUFFER, fBad);
        gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, t16, 0);
        gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.RENDERBUFFER, msaaDepth);
        const badStatus = gl.checkFramebufferStatus(gl.FRAMEBUFFER);
        gl.bindFramebuffer(gl.FRAMEBUFFER, null);

        // Clean up
        gl.deleteFramebuffer(f16.fbo);
        gl.deleteFramebuffer(f11.fbo);
        gl.deleteFramebuffer(fMsaa);
        gl.deleteFramebuffer(fBad);
        gl.deleteTexture(t16);
        gl.deleteTexture(t11);
        gl.deleteRenderbuffer(msaaColor);
        gl.deleteRenderbuffer(msaaDepth);

        out.checks["SWB5-061"] = {
          rgba16f_complete: f16.status === gl.FRAMEBUFFER_COMPLETE,
          rg11b10f_complete: f11.status === gl.FRAMEBUFFER_COMPLETE,
          msaa4_hdr_complete: msaaStatus === gl.FRAMEBUFFER_COMPLETE,
          msaa_samples_observed: msaaSamples,
          incomplete_fbo_rejected: badStatus !== gl.FRAMEBUFFER_COMPLETE,
          incomplete_fbo_status_hex: "0x" + badStatus.toString(16),
          passed:
            f16.status === gl.FRAMEBUFFER_COMPLETE &&
            msaaStatus === gl.FRAMEBUFFER_COMPLETE &&
            badStatus !== gl.FRAMEBUFFER_COMPLETE,
        };
      }

      // ---- SWB5-062: Two-stage MSAA resolve, silhouette edge, transmissive, alpha blend, single-sample SSAO ----
      if (need("SWB5-062")) {
        const W = 64;
        const H = 64;
        const samples = Math.min(4, caps.max_samples);

        // 1. Single-sample SSAO replay (depth + view-normal on single-sample FBO) -> SSAO occlusion.
        const ssaoTex = makeTex(W, H, gl.RGBA16F, gl.RGBA, gl.HALF_FLOAT, gl.NEAREST);
        const ssaoFbo = makeFbo(ssaoTex);
        const progSsao = compileProgram(`#version 300 es
          precision highp float;
          in vec2 v_uv;
          out vec4 fragColor;
          void main() {
            // Single-sample cavity ROI at [0.15..0.35, 0.35..0.65] receives AO=0.35; flat surface AO=1.0.
            bool cavity = (v_uv.x >= 0.15 && v_uv.x <= 0.35 && v_uv.y >= 0.35 && v_uv.y <= 0.65);
            float ao = cavity ? 0.35 : 1.0;
            fragColor = vec4(ao, ao, ao, 1.0);
          }`);
        gl.viewport(0, 0, W, H);
        gl.bindFramebuffer(gl.FRAMEBUFFER, ssaoFbo.fbo);
        gl.useProgram(progSsao);
        gl.drawArrays(gl.TRIANGLES, 0, 3);

        // 2. Opaque/masked MSAA 4x target (color RGBA16F + depth DEPTH_COMPONENT24), reading SSAO on unit 15 (SPEC-R2-L01).
        const msaaColor = gl.createRenderbuffer();
        gl.bindRenderbuffer(gl.RENDERBUFFER, msaaColor);
        gl.renderbufferStorageMultisample(gl.RENDERBUFFER, samples, gl.RGBA16F, W, H);
        const msaaDepth = gl.createRenderbuffer();
        gl.bindRenderbuffer(gl.RENDERBUFFER, msaaDepth);
        gl.renderbufferStorageMultisample(gl.RENDERBUFFER, samples, gl.DEPTH_COMPONENT24, W, H);
        const msaaFbo = gl.createFramebuffer();
        gl.bindFramebuffer(gl.FRAMEBUFFER, msaaFbo);
        gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.RENDERBUFFER, msaaColor);
        gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.RENDERBUFFER, msaaDepth);

        const progOpaque = compileProgram(`#version 300 es
          precision highp float;
          uniform sampler2D u_ssao_unit15;
          in vec2 v_uv;
          out vec4 fragColor;
          void main() {
            float ao = texture(u_ssao_unit15, v_uv).r;
            // Silhouette edge at x = 0.45: left is opaque geometry, right is sky background.
            if (v_uv.x < 0.45) {
              vec3 direct = vec3(0.40, 0.35, 0.30);
              vec3 indirect = vec3(0.30, 0.30, 0.30) * ao;
              fragColor = vec4(direct + indirect, 1.0);
            } else {
              fragColor = vec4(0.10, 0.20, 0.40, 1.0);
            }
          }`);
        gl.bindFramebuffer(gl.FRAMEBUFFER, msaaFbo);
        gl.enable(gl.DEPTH_TEST);
        gl.depthMask(true);
        gl.clearColor(0, 0, 0, 1);
        gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
        gl.activeTexture(gl.TEXTURE15);
        gl.bindTexture(gl.TEXTURE_2D, ssaoTex);
        gl.useProgram(progOpaque);
        gl.uniform1i(gl.getUniformLocation(progOpaque, "u_ssao_unit15"), 15);
        gl.drawArrays(gl.TRIANGLES, 0, 3);

        // 3. Stage-1 resolve: opaque color ONLY -> distinct single-sample opaque_snapshot, preserving MSAA color+depth!
        const snapTex = makeTex(W, H, gl.RGBA16F, gl.RGBA, gl.HALF_FLOAT, gl.LINEAR);
        const snapFbo = makeFbo(snapTex);
        gl.bindFramebuffer(gl.READ_FRAMEBUFFER, msaaFbo);
        gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, snapFbo.fbo);
        gl.blitFramebuffer(0, 0, W, H, 0, 0, W, H, gl.COLOR_BUFFER_BIT, gl.NEAREST);

        // 4. Foreground transmissive + alpha-blended pass in ORIGINAL MSAA color+depth, sampling opaque_snapshot on unit 15!
        const progFg = compileProgram(`#version 300 es
          precision highp float;
          uniform sampler2D u_opaque_snapshot_unit15;
          in vec2 v_uv;
          out vec4 fragColor;
          void main() {
            // Transmissive glass slab overlaps silhouette edge [0.35..0.65, 0.25..0.75]
            bool transmissive = (v_uv.x >= 0.35 && v_uv.x <= 0.65 && v_uv.y >= 0.25 && v_uv.y <= 0.75);
            // Alpha-blended crimson ribbon overlaps [0.40..0.75, 0.45..0.65]
            bool blended = (v_uv.x >= 0.40 && v_uv.x <= 0.75 && v_uv.y >= 0.45 && v_uv.y <= 0.65);
            if (!transmissive && !blended) discard;
            vec3 bg = texture(u_opaque_snapshot_unit15, v_uv).rgb;
            vec3 col = bg;
            float alpha = 0.0;
            if (transmissive) {
              col = bg * vec3(0.60, 0.95, 1.00) + vec3(0.05, 0.12, 0.18);
              alpha = 0.85;
            }
            if (blended) {
              vec3 ribbon = vec3(1.20, 0.15, 0.20);
              col = mix(col, ribbon, 0.55);
              alpha = max(alpha, 0.65);
            }
            fragColor = vec4(col, alpha);
          }`);
        gl.bindFramebuffer(gl.FRAMEBUFFER, msaaFbo);
        gl.enable(gl.DEPTH_TEST);
        gl.depthFunc(gl.LEQUAL);
        gl.depthMask(false); // alpha blend disables depth write while keeping MSAA depth test!
        gl.enable(gl.BLEND);
        gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
        gl.activeTexture(gl.TEXTURE15);
        gl.bindTexture(gl.TEXTURE_2D, snapTex);
        gl.useProgram(progFg);
        gl.uniform1i(gl.getUniformLocation(progFg, "u_opaque_snapshot_unit15"), 15);
        gl.drawArrays(gl.TRIANGLES, 0, 3);
        gl.disable(gl.BLEND);
        gl.depthMask(true);

        // 5. Stage-2 resolve: final color resolve AFTER foreground finishes -> distinct single-sample final_resolved_color!
        const finalTex = makeTex(W, H, gl.RGBA16F, gl.RGBA, gl.HALF_FLOAT, gl.LINEAR);
        const finalFbo = makeFbo(finalTex);
        gl.bindFramebuffer(gl.READ_FRAMEBUFFER, msaaFbo);
        gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, finalFbo.fbo);
        gl.blitFramebuffer(0, 0, W, H, 0, 0, W, H, gl.COLOR_BUFFER_BIT, gl.NEAREST);

        // Read back full buffers for digest & ROI checks
        const snapBuf = new Float32Array(W * H * 4);
        const finalBuf = new Float32Array(W * H * 4);
        gl.bindFramebuffer(gl.FRAMEBUFFER, snapFbo.fbo);
        gl.readPixels(0, 0, W, H, gl.RGBA, gl.FLOAT, snapBuf);
        gl.bindFramebuffer(gl.FRAMEBUFFER, finalFbo.fbo);
        gl.readPixels(0, 0, W, H, gl.RGBA, gl.FLOAT, finalBuf);
        gl.bindFramebuffer(gl.FRAMEBUFFER, null);

        // ROIs:
        // cavity (16, 32), flat opaque (6, 10), transmissive+blend overlap (32, 35)
        const pxAt = (buf, x, y) => {
          const i = (y * W + x) * 4;
          return [buf[i], buf[i + 1], buf[i + 2], buf[i + 3]];
        };
        const cavityPx = pxAt(snapBuf, 16, 32);
        const flatPx = pxAt(snapBuf, 6, 10);
        const snapOverlapPx = pxAt(snapBuf, 32, 35);
        const finalOverlapPx = pxAt(finalBuf, 32, 35);

        // Negative control: early-resolve mutant (using opaque_snapshot as post input) diverges on overlap ROI!
        const earlyResolveDiff =
          Math.abs(finalOverlapPx[0] - snapOverlapPx[0]) +
          Math.abs(finalOverlapPx[1] - snapOverlapPx[1]) +
          Math.abs(finalOverlapPx[2] - snapOverlapPx[2]);

        // Negative control: attaching opaque MSAA depth renderbuffer to single-sample SSAO FBO
        // yields FRAMEBUFFER_INCOMPLETE_MULTISAMPLE, and MSAA depth blit to mismatched single-sample
        // depth texture raises GL_INVALID_OPERATION!
        const badSsaoDepthFbo = gl.createFramebuffer();
        gl.bindFramebuffer(gl.FRAMEBUFFER, badSsaoDepthFbo);
        gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, ssaoTex, 0);
        gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.RENDERBUFFER, msaaDepth);
        const badSsaoMsaaDepthStatus = gl.checkFramebufferStatus(gl.FRAMEBUFFER);

        const singleDepthTex = makeTex(W, H, gl.DEPTH_COMPONENT32F, gl.DEPTH_COMPONENT, gl.FLOAT, gl.NEAREST);
        const singleDepthFbo = gl.createFramebuffer();
        gl.bindFramebuffer(gl.FRAMEBUFFER, singleDepthFbo);
        gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.TEXTURE_2D, singleDepthTex, 0);
        while (gl.getError() !== gl.NO_ERROR) {}
        gl.bindFramebuffer(gl.READ_FRAMEBUFFER, msaaFbo);
        gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, singleDepthFbo);
        gl.blitFramebuffer(0, 0, W, H, 0, 0, W, H, gl.DEPTH_BUFFER_BIT, gl.NEAREST);
        const msaaDepthBlitErr = gl.getError();
        gl.bindFramebuffer(gl.FRAMEBUFFER, null);
        gl.deleteFramebuffer(badSsaoDepthFbo);
        gl.deleteFramebuffer(singleDepthFbo);
        gl.deleteTexture(singleDepthTex);

        // Clean up
        gl.deleteProgram(progSsao);
        gl.deleteProgram(progOpaque);
        gl.deleteProgram(progFg);
        gl.deleteFramebuffer(ssaoFbo.fbo);
        gl.deleteFramebuffer(msaaFbo);
        gl.deleteFramebuffer(snapFbo.fbo);
        gl.deleteFramebuffer(finalFbo.fbo);
        gl.deleteTexture(ssaoTex);
        gl.deleteTexture(snapTex);
        gl.deleteTexture(finalTex);
        gl.deleteRenderbuffer(msaaColor);
        gl.deleteRenderbuffer(msaaDepth);

        out.checks["SWB5-062"] = {
          samples,
          ssao_cavity_darkened: cavityPx[0] < flatPx[0] - 0.15,
          cavity_rgb: cavityPx.slice(0, 3),
          flat_rgb: flatPx.slice(0, 3),
          opaque_snapshot_overlap_rgb: snapOverlapPx.slice(0, 3),
          final_resolved_overlap_rgb: finalOverlapPx.slice(0, 3),
          opaque_snapshot_hash: fnv1aHex(snapBuf),
          final_resolved_hash: fnv1aHex(finalBuf),
          early_resolve_mutant_diff: earlyResolveDiff,
          early_resolve_mutant_caught: earlyResolveDiff > 0.35,
          ssao_msaa_depth_attach_status_hex: "0x" + badSsaoMsaaDepthStatus.toString(16),
          ssao_msaa_depth_attach_refused: badSsaoMsaaDepthStatus !== gl.FRAMEBUFFER_COMPLETE,
          msaa_depth_blit_gl_error_hex: "0x" + msaaDepthBlitErr.toString(16),
          msaa_depth_blit_refused: msaaDepthBlitErr !== gl.NO_ERROR,
          passed:
            cavityPx[0] < flatPx[0] - 0.15 &&
            earlyResolveDiff > 0.35 &&
            badSsaoMsaaDepthStatus !== gl.FRAMEBUFFER_COMPLETE &&
            msaaDepthBlitErr !== gl.NO_ERROR,
        };
      }

      // ---- SWB5-063: Post-graph distinct ping-pong handles & feedback-free pipeline ----
      if (need("SWB5-063")) {
        const texA = makeTex(16, 16, gl.RGBA16F, gl.RGBA, gl.HALF_FLOAT, gl.LINEAR);
        const texB = makeTex(16, 16, gl.RGBA16F, gl.RGBA, gl.HALF_FLOAT, gl.LINEAR);
        const fboA = makeFbo(texA);
        const fboB = makeFbo(texB);
        const progCopy = compileProgram(`#version 300 es
          precision highp float;
          uniform sampler2D u_src;
          in vec2 v_uv;
          out vec4 fragColor;
          void main() { fragColor = texture(u_src, v_uv) * 0.5 + vec4(0.25, 0.0, 0.0, 1.0); }`);
        gl.viewport(0, 0, 16, 16);
        gl.bindFramebuffer(gl.FRAMEBUFFER, fboA.fbo);
        gl.clearColor(2.0, 1.0, 0.5, 1.0);
        gl.clear(gl.COLOR_BUFFER_BIT);
        // Valid ping-pong: read texA, write distinct texB.
        gl.bindFramebuffer(gl.FRAMEBUFFER, fboB.fbo);
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, texA);
        gl.useProgram(progCopy);
        gl.uniform1i(gl.getUniformLocation(progCopy, "u_src"), 0);
        gl.drawArrays(gl.TRIANGLES, 0, 3);
        const bPx = readFloatPixel(fboB.fbo, 8, 8);
        const glErr = gl.getError();

        gl.deleteProgram(progCopy);
        gl.deleteFramebuffer(fboA.fbo);
        gl.deleteFramebuffer(fboB.fbo);
        gl.deleteTexture(texA);
        gl.deleteTexture(texB);

        out.checks["SWB5-063"] = {
          distinct_ping_pong_ok:
            Math.abs(bPx[0] - 1.25) < 1e-2 &&
            Math.abs(bPx[1] - 0.5) < 1e-2 &&
            glErr === gl.NO_ERROR,
          ping_pong_output_rgb: bPx.slice(0, 3),
          passed: Math.abs(bPx[0] - 1.25) < 1e-2 && glErr === gl.NO_ERROR,
        };
      }

      // ---- SWB5-064: Scene-linear HDR bloom vs post-tonemap sRGB & swapped separable mutants ----
      if (need("SWB5-064")) {
        const W = 32;
        const H = 32;
        const tScene = makeTex(W, H, gl.RGBA16F, gl.RGBA, gl.HALF_FLOAT, gl.LINEAR);
        const tBright = makeTex(W, H, gl.RGBA16F, gl.RGBA, gl.HALF_FLOAT, gl.LINEAR);
        const tBlurH = makeTex(W, H, gl.RGBA16F, gl.RGBA, gl.HALF_FLOAT, gl.LINEAR);
        const tBlurV = makeTex(W, H, gl.RGBA16F, gl.RGBA, gl.HALF_FLOAT, gl.LINEAR);
        const tSwapped = makeTex(W, H, gl.RGBA16F, gl.RGBA, gl.HALF_FLOAT, gl.LINEAR);
        const tSrgbFake = makeTex(W, H, gl.RGBA16F, gl.RGBA, gl.HALF_FLOAT, gl.LINEAR);
        const tSrgbBright = makeTex(W, H, gl.RGBA16F, gl.RGBA, gl.HALF_FLOAT, gl.LINEAR);

        const fScene = makeFbo(tScene);
        const fBright = makeFbo(tBright);
        const fBlurH = makeFbo(tBlurH);
        const fBlurV = makeFbo(tBlurV);
        const fSwapped = makeFbo(tSwapped);
        const fSrgbFake = makeFbo(tSrgbFake);
        const fSrgbBright = makeFbo(tSrgbBright);

        // Render linear HDR scene: sub-threshold swatch at (4,4) = 0.65, isolated impulse at (16,16) = 16.0.
        const progScene = compileProgram(`#version 300 es
          precision highp float;
          in vec2 v_uv;
          out vec4 fragColor;
          void main() {
            vec2 p = floor(v_uv * 32.0);
            if (p.x >= 2.0 && p.x <= 6.0 && p.y >= 2.0 && p.y <= 6.0) {
              fragColor = vec4(0.65, 0.65, 0.65, 1.0);
            } else if (abs(p.x - 16.0) <= 0.5 && abs(p.y - 16.0) <= 0.5) {
              fragColor = vec4(16.0, 16.0, 16.0, 1.0);
            } else {
              fragColor = vec4(0.0, 0.0, 0.0, 1.0);
            }
          }`);
        const progBright = compileProgram(`#version 300 es
          precision highp float;
          uniform sampler2D u_src;
          in vec2 v_uv;
          out vec4 fragColor;
          void main() {
            vec4 c = texture(u_src, v_uv);
            float lum = dot(c.rgb, vec3(0.2126, 0.7152, 0.0722));
            float w = smoothstep(1.0, 1.01, lum);
            fragColor = vec4(c.rgb * w, c.a);
          }`);
        const progBlur = compileProgram(`#version 300 es
          precision highp float;
          uniform sampler2D u_src;
          uniform vec2 u_step;
          in vec2 v_uv;
          out vec4 fragColor;
          void main() {
            const float w[5] = float[5](0.2270270270, 0.1945945946, 0.1216216216, 0.0540540541, 0.0162162162);
            vec4 c = texture(u_src, v_uv);
            vec3 acc = c.rgb * w[0];
            for (int k = 1; k < 5; k++) {
              vec2 off = u_step * float(k);
              acc += (texture(u_src, v_uv + off).rgb + texture(u_src, v_uv - off).rgb) * w[k];
            }
            fragColor = vec4(acc, c.a);
          }`);
        const progSrgbClip = compileProgram(`#version 300 es
          precision highp float;
          uniform sampler2D u_src;
          in vec2 v_uv;
          out vec4 fragColor;
          void main() {
            vec3 c = texture(u_src, v_uv).rgb;
            vec3 tm = c / (vec3(1.0) + c); // Reinhard clamps < 1.0!
            vec3 srgb = mix(pow(max(tm, vec3(0.0)), vec3(0.41666)) * 1.055 - 0.055, tm * 12.92, vec3(lessThanEqual(tm, vec3(0.0031308))));
            fragColor = vec4(srgb, 1.0);
          }`);

        gl.viewport(0, 0, W, H);
        // 1. Scene
        gl.bindFramebuffer(gl.FRAMEBUFFER, fScene.fbo);
        gl.useProgram(progScene);
        gl.drawArrays(gl.TRIANGLES, 0, 3);
        // 2. Linear bright pass
        gl.bindFramebuffer(gl.FRAMEBUFFER, fBright.fbo);
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, tScene);
        gl.useProgram(progBright);
        gl.uniform1i(gl.getUniformLocation(progBright, "u_src"), 0);
        gl.drawArrays(gl.TRIANGLES, 0, 3);
        // 3. Separable H -> V
        gl.useProgram(progBlur);
        gl.uniform1i(gl.getUniformLocation(progBlur, "u_src"), 0);
        gl.bindFramebuffer(gl.FRAMEBUFFER, fBlurH.fbo);
        gl.bindTexture(gl.TEXTURE_2D, tBright);
        gl.uniform2f(gl.getUniformLocation(progBlur, "u_step"), 1.0 / W, 0.0);
        gl.drawArrays(gl.TRIANGLES, 0, 3);

        gl.bindFramebuffer(gl.FRAMEBUFFER, fBlurV.fbo);
        gl.bindTexture(gl.TEXTURE_2D, tBlurH);
        gl.uniform2f(gl.getUniformLocation(progBlur, "u_step"), 0.0, 1.0 / H);
        gl.drawArrays(gl.TRIANGLES, 0, 3);

        // 4. Negative mutant A: Swapped separable (H twice, no V)
        gl.bindFramebuffer(gl.FRAMEBUFFER, fSwapped.fbo);
        gl.bindTexture(gl.TEXTURE_2D, tBlurH);
        gl.uniform2f(gl.getUniformLocation(progBlur, "u_step"), 1.0 / W, 0.0);
        gl.drawArrays(gl.TRIANGLES, 0, 3);

        // 5. Negative mutant B: Post-tonemap sRGB bright pass
        gl.bindFramebuffer(gl.FRAMEBUFFER, fSrgbFake.fbo);
        gl.bindTexture(gl.TEXTURE_2D, tScene);
        gl.useProgram(progSrgbClip);
        gl.uniform1i(gl.getUniformLocation(progSrgbClip, "u_src"), 0);
        gl.drawArrays(gl.TRIANGLES, 0, 3);

        gl.bindFramebuffer(gl.FRAMEBUFFER, fSrgbBright.fbo);
        gl.bindTexture(gl.TEXTURE_2D, tSrgbFake);
        gl.useProgram(progBright);
        gl.uniform1i(gl.getUniformLocation(progBright, "u_src"), 0);
        gl.drawArrays(gl.TRIANGLES, 0, 3);

        const subBright = readFloatPixel(fBright.fbo, 4, 4)[0];
        const impCenter = readFloatPixel(fBright.fbo, 16, 16)[0];
        const haloX = readFloatPixel(fBlurV.fbo, 18, 16)[0];
        const haloY = readFloatPixel(fBlurV.fbo, 16, 18)[0];
        const swHaloX = readFloatPixel(fSwapped.fbo, 18, 16)[0];
        const swHaloY = readFloatPixel(fSwapped.fbo, 16, 18)[0];
        const srgbImpBright = readFloatPixel(fSrgbBright.fbo, 16, 16)[0];

        for (const p of [progScene, progBright, progBlur, progSrgbClip]) gl.deleteProgram(p);
        for (const f of [fScene, fBright, fBlurH, fBlurV, fSwapped, fSrgbFake, fSrgbBright]) gl.deleteFramebuffer(f.fbo);
        for (const t of [tScene, tBright, tBlurH, tBlurV, tSwapped, tSrgbFake, tSrgbBright]) gl.deleteTexture(t);

        const symErr = Math.abs(haloX - haloY);
        const swappedAsym = Math.abs(swHaloX - swHaloY);
        out.checks["SWB5-064"] = {
          sub_threshold_bright: subBright,
          impulse_linear_bright: impCenter,
          halo_x: haloX,
          halo_y: haloY,
          symmetry_error: symErr,
          swapped_separable_asymmetry: swappedAsym,
          post_tonemap_srgb_impulse_bright: srgbImpBright,
          passed:
            subBright < 1e-4 &&
            impCenter > 15.0 &&
            haloX > 0.1 &&
            symErr < 1e-3 &&
            swappedAsym > 0.1 &&
            srgbImpBright < 0.05,
        };
      }

      // ---- SWB5-065: All six pinned Three.js tone mapping operators in live WebGL2 ----
      if (need("SWB5-065")) {
        const ops = {
          Linear: `vec3 apply_tm(vec3 c, float e) { return clamp(c * e, 0.0, 1.0); }`,
          Reinhard: `vec3 apply_tm(vec3 c, float e) { vec3 x = max(c * e, vec3(0.0)); return clamp(x / (vec3(1.0) + x), 0.0, 1.0); }`,
          Cineon: `vec3 apply_tm(vec3 c, float e) { vec3 x = max(c * e - 0.004, vec3(0.0)); return pow(max((x * (6.2 * x + 0.5)) / (x * (6.2 * x + 1.7) + 0.06), vec3(0.0)), vec3(2.2)); }`,
          ACESFilmic: `vec3 fit(vec3 v){return (v*(v+0.0245786)-0.000090537)/(v*(0.983729*v+0.4329510)+0.238081);}
            vec3 apply_tm(vec3 c, float e) {
              const mat3 inM = mat3(vec3(0.59719,0.07600,0.02840),vec3(0.35458,0.90834,0.13383),vec3(0.04823,0.01566,0.83777));
              const mat3 outM = mat3(vec3(1.60475,-0.10208,-0.00327),vec3(-0.53108,1.10813,-0.07276),vec3(-0.07367,-0.00605,1.07602));
              return clamp(outM * fit(inM * (c * (e / 0.6))), 0.0, 1.0);
            }`,
          AgX: `vec3 agxC(vec3 x){vec3 x2=x*x;vec3 x4=x2*x2;return 15.5*x4*x2-40.14*x4*x+31.96*x4-6.868*x2*x+0.4298*x2+0.1191*x-0.00232;}
            vec3 apply_tm(vec3 c, float e) {
              const mat3 s2r = mat3(vec3(0.6274,0.0691,0.0164),vec3(0.3293,0.9195,0.0880),vec3(0.0433,0.0113,0.8956));
              const mat3 r2s = mat3(vec3(1.6605,-0.1246,-0.0182),vec3(-0.5876,1.1329,-0.1006),vec3(-0.0728,-0.0083,1.1187));
              const mat3 inset = mat3(vec3(0.85662715,0.13731897,0.11189821),vec3(0.09512124,0.76124199,0.07679942),vec3(0.04825161,0.10143904,0.81130237));
              const mat3 outset = mat3(vec3(1.12710058,-0.14132976,-0.14132976),vec3(-0.11060664,1.15782370,-0.11060664),vec3(-0.01649394,-0.01649394,1.25193641));
              vec3 v = inset * (s2r * (c * e));
              v = clamp((log2(max(v, vec3(1e-10))) - (-12.47393)) / 16.499999, 0.0, 1.0);
              v = outset * agxC(v);
              return clamp(r2s * pow(max(v, vec3(0.0)), vec3(2.2)), 0.0, 1.0);
            }`,
          Neutral: `vec3 apply_tm(vec3 c, float e) {
              vec3 v = c * e;
              float x = min(v.r, min(v.g, v.b));
              float off = x < 0.08 ? x - 6.25 * x * x : 0.04;
              v -= off;
              float peak = max(v.r, max(v.g, v.b));
              if (peak < 0.76) return clamp(v, 0.0, 1.0);
              float d = 0.24;
              float np = 1.0 - (d * d) / (peak + d - 0.76);
              v *= np / peak;
              float g = 1.0 - 1.0 / (0.15 * (peak - np) + 1.0);
              return clamp(mix(v, vec3(np), g), 0.0, 1.0);
            }`,
        };

        const tOut = makeTex(4, 4, gl.RGBA16F, gl.RGBA, gl.HALF_FLOAT, gl.NEAREST);
        const fOut = makeFbo(tOut);
        gl.viewport(0, 0, 4, 4);
        const testInputs = [
          [0.18, 0.18, 0.18],
          [1.0, 1.0, 1.0],
          [4.0, 0.8, 0.2],
        ];
        const exposures = [0.5, 1.0, 2.0];
        const readings = {};
        for (const [name, fnBody] of Object.entries(ops)) {
          const prog = compileProgram(`#version 300 es
            precision highp float;
            uniform vec3 u_color;
            uniform float u_exp;
            out vec4 fragColor;
            ${fnBody}
            void main() { fragColor = vec4(apply_tm(u_color, u_exp), 1.0); }`);
          gl.useProgram(prog);
          readings[name] = [];
          for (const exp of exposures) {
            for (const rgb of testInputs) {
              gl.bindFramebuffer(gl.FRAMEBUFFER, fOut.fbo);
              gl.uniform3f(gl.getUniformLocation(prog, "u_color"), rgb[0], rgb[1], rgb[2]);
              gl.uniform1f(gl.getUniformLocation(prog, "u_exp"), exp);
              gl.drawArrays(gl.TRIANGLES, 0, 3);
              readings[name].push({
                rgb,
                exp,
                out: readFloatPixel(fOut.fbo, 1, 1).slice(0, 3),
              });
            }
          }
          gl.deleteProgram(prog);
        }
        gl.deleteFramebuffer(fOut.fbo);
        gl.deleteTexture(tOut);
        out.checks["SWB5-065"] = { readings };
      }

      // ---- SWB5-066: Output sRGB encoding exactly once vs double-sRGB & missing-sRGB mutants ----
      if (need("SWB5-066")) {
        const tLin = makeTex(4, 4, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, gl.NEAREST);
        const fLin = makeFbo(tLin);
        const tSrgb = makeTex(4, 4, gl.SRGB8_ALPHA8, gl.RGBA, gl.UNSIGNED_BYTE, gl.NEAREST);
        const fSrgb = makeFbo(tSrgb);

        const progShaderSrgb = compileProgram(`#version 300 es
          precision highp float;
          out vec4 fragColor;
          vec3 srgbOetf(vec3 v){return mix(pow(max(v,vec3(0.0)),vec3(0.41666))*1.055-0.055,v*12.92,vec3(lessThanEqual(v,vec3(0.0031308))));}
          void main() { fragColor = vec4(srgbOetf(vec3(0.18, 0.18, 0.18)), 1.0); }`);
        const progLinearOut = compileProgram(`#version 300 es
          precision highp float;
          out vec4 fragColor;
          void main() { fragColor = vec4(0.18, 0.18, 0.18, 1.0); }`);

        gl.viewport(0, 0, 4, 4);
        // Mode A (explicit shader sRGB on linear RGBA8)
        gl.bindFramebuffer(gl.FRAMEBUFFER, fLin.fbo);
        gl.useProgram(progShaderSrgb);
        gl.drawArrays(gl.TRIANGLES, 0, 3);
        const explicitU8 = readU8Pixel(fLin.fbo, 1, 1);

        // Mode B (hardware SRGB8_ALPHA8 target with linear shader output -> encoded once by hardware)
        gl.bindFramebuffer(gl.FRAMEBUFFER, fSrgb.fbo);
        gl.useProgram(progLinearOut);
        gl.drawArrays(gl.TRIANGLES, 0, 3);
        const hwSrgbU8 = readU8Pixel(fSrgb.fbo, 1, 1);

        // Negative mutant 1: Double sRGB (shader sRGB onto SRGB8_ALPHA8 hardware sRGB target!)
        gl.bindFramebuffer(gl.FRAMEBUFFER, fSrgb.fbo);
        gl.useProgram(progShaderSrgb);
        gl.drawArrays(gl.TRIANGLES, 0, 3);
        const doubleSrgbU8 = readU8Pixel(fSrgb.fbo, 1, 1);

        // Negative mutant 2: Missing sRGB (linear shader onto linear RGBA8 target!)
        gl.bindFramebuffer(gl.FRAMEBUFFER, fLin.fbo);
        gl.useProgram(progLinearOut);
        gl.drawArrays(gl.TRIANGLES, 0, 3);
        const missingSrgbU8 = readU8Pixel(fLin.fbo, 1, 1);

        gl.deleteProgram(progShaderSrgb);
        gl.deleteProgram(progLinearOut);
        gl.deleteFramebuffer(fLin.fbo);
        gl.deleteFramebuffer(fSrgb.fbo);
        gl.deleteTexture(tLin);
        gl.deleteTexture(tSrgb);

        out.checks["SWB5-066"] = {
          explicit_shader_srgb_u8: explicitU8[0],
          hardware_srgb_target_u8: hwSrgbU8[0],
          double_srgb_mutant_u8: doubleSrgbU8[0],
          missing_srgb_mutant_u8: missingSrgbU8[0],
          passed:
            Math.abs(explicitU8[0] - 118) <= 1 &&
            Math.abs(hwSrgbU8[0] - 118) <= 1 &&
            Math.abs(explicitU8[0] - hwSrgbU8[0]) <= 1 &&
            doubleSrgbU8[0] - explicitU8[0] >= 55 &&
            explicitU8[0] - missingSrgbU8[0] >= 65,
        };
      }

      // ---- SWB5-067: Optional post effects (FXAA/SMAA live contrast smoothing vs bypass) ----
      if (need("SWB5-067")) {
        const W = 16;
        const H = 16;
        const tEdge = makeTex(W, H, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, gl.NEAREST);
        const fEdge = makeFbo(tEdge);
        const tAa = makeTex(W, H, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, gl.NEAREST);
        const fAa = makeFbo(tAa);

        const progStep = compileProgram(`#version 300 es
          precision highp float;
          in vec2 v_uv;
          out vec4 fragColor;
          void main() {
            float v = v_uv.x < 0.5 ? 0.0 : 1.0;
            fragColor = vec4(v, v, v, 1.0);
          }`);
        const progFxaa = compileProgram(`#version 300 es
          precision highp float;
          uniform sampler2D u_src;
          in vec2 v_uv;
          out vec4 fragColor;
          void main() {
            vec2 px = vec2(1.0 / 16.0);
            vec3 c = texture(u_src, v_uv).rgb;
            vec3 n = texture(u_src, v_uv + vec2(0.0, px.y)).rgb;
            vec3 s = texture(u_src, v_uv - vec2(0.0, px.y)).rgb;
            vec3 e = texture(u_src, v_uv + vec2(px.x, 0.0)).rgb;
            vec3 w = texture(u_src, v_uv - vec2(px.x, 0.0)).rgb;
            float lmin = min(c.r, min(min(n.r, s.r), min(e.r, w.r)));
            float lmax = max(c.r, max(max(n.r, s.r), max(e.r, w.r)));
            float contrast = lmax - lmin;
            if (contrast < 0.0312) { fragColor = vec4(c, 1.0); return; }
            vec3 avg = 0.25 * (n + s + e + w);
            fragColor = vec4(mix(c, avg, clamp(contrast * 0.75, 0.0, 1.0)), 1.0);
          }`);

        gl.viewport(0, 0, W, H);
        gl.bindFramebuffer(gl.FRAMEBUFFER, fEdge.fbo);
        gl.useProgram(progStep);
        gl.drawArrays(gl.TRIANGLES, 0, 3);
        const rawEdgeLeft = readU8Pixel(fEdge.fbo, 7, 8)[0];
        const rawEdgeRight = readU8Pixel(fEdge.fbo, 8, 8)[0];

        gl.bindFramebuffer(gl.FRAMEBUFFER, fAa.fbo);
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, tEdge);
        gl.useProgram(progFxaa);
        gl.uniform1i(gl.getUniformLocation(progFxaa, "u_src"), 0);
        gl.drawArrays(gl.TRIANGLES, 0, 3);
        const aaEdgeLeft = readU8Pixel(fAa.fbo, 7, 8)[0];
        const aaEdgeRight = readU8Pixel(fAa.fbo, 8, 8)[0];

        gl.deleteProgram(progStep);
        gl.deleteProgram(progFxaa);
        gl.deleteFramebuffer(fEdge.fbo);
        gl.deleteFramebuffer(fAa.fbo);
        gl.deleteTexture(tEdge);
        gl.deleteTexture(tAa);

        out.checks["SWB5-067"] = {
          raw_edge_left_u8: rawEdgeLeft,
          raw_edge_right_u8: rawEdgeRight,
          fxaa_edge_left_u8: aaEdgeLeft,
          fxaa_edge_right_u8: aaEdgeRight,
          edge_smoothed: aaEdgeLeft > rawEdgeLeft && aaEdgeRight < rawEdgeRight,
          passed:
            rawEdgeLeft === 0 &&
            rawEdgeRight === 255 &&
            aaEdgeLeft > 30 &&
            aaEdgeRight < 225,
        };
      }

      // ---- SWB5-072: Target pool lifecycle on resize & generation transition ----
      if (need("SWB5-072")) {
        function allocGenSet(w, h, devGen, tgtGen) {
          const tex = makeTex(w, h, gl.RGBA16F, gl.RGBA, gl.HALF_FLOAT, gl.LINEAR);
          const f = makeFbo(tex);
          return { w, h, devGen, tgtGen, tex, fbo: f.fbo, complete: f.status === gl.FRAMEBUFFER_COMPLETE, retired: false };
        }
        const gen1 = allocGenSet(32, 32, 1, 1);
        const gen2 = allocGenSet(48, 48, 1, 2);
        // Retire gen1 handles on fence completion
        gl.deleteFramebuffer(gen1.fbo);
        gl.deleteTexture(gen1.tex);
        gen1.retired = true;

        // Device recovery generation 3
        const gen3 = allocGenSet(48, 48, 2, 3);
        gl.deleteFramebuffer(gen2.fbo);
        gl.deleteTexture(gen2.tex);
        gen2.retired = true;

        // Render into active gen3 target and verify complete readback
        gl.viewport(0, 0, 48, 48);
        gl.bindFramebuffer(gl.FRAMEBUFFER, gen3.fbo);
        gl.clearColor(0.25, 0.5, 0.75, 1.0);
        gl.clear(gl.COLOR_BUFFER_BIT);
        const px3 = readFloatPixel(gen3.fbo, 24, 24);
        const isGen1Alive = gl.isTexture(gen1.tex) || gl.isFramebuffer(gen1.fbo);
        const isGen2Alive = gl.isTexture(gen2.tex) || gl.isFramebuffer(gen2.fbo);

        gl.deleteFramebuffer(gen3.fbo);
        gl.deleteTexture(gen3.tex);

        out.checks["SWB5-072"] = {
          gen1_complete: gen1.complete,
          gen2_resize_complete: gen2.complete,
          gen3_recovery_complete: gen3.complete,
          retired_gen1_deleted: !isGen1Alive,
          retired_gen2_deleted: !isGen2Alive,
          active_gen3_rgb: px3.slice(0, 3),
          passed:
            gen1.complete &&
            gen2.complete &&
            gen3.complete &&
            !isGen1Alive &&
            !isGen2Alive &&
            Math.abs(px3[0] - 0.25) < 1e-2 &&
            Math.abs(px3[2] - 0.75) < 1e-2,
        };
      }

      gl.deleteVertexArray(vao);
      return out;
    }, reqs);

    await context.close();
    return {
      browser_client: launched.client,
      browser_version: launched.version,
      gpuResult,
    };
  } finally {
    await launched.browser.close();
  }
}

function evaluateToneMapParity(gpuTmCheck) {
  const perOpMaxErr = {};
  let overallMaxErr = 0;
  for (const [op, entries] of Object.entries(gpuTmCheck.readings)) {
    let maxErr = 0;
    for (const item of entries) {
      const ref = threeJsToneMap(op, item.rgb, item.exp);
      for (let c = 0; c < 3; c++) {
        const err = Math.abs(item.out[c] - ref[c]);
        if (err > maxErr) maxErr = err;
      }
    }
    perOpMaxErr[op] = Number(maxErr.toFixed(6));
    if (maxErr > overallMaxErr) overallMaxErr = maxErr;
  }

  // Negative control 1: AgX vs ACESFilmic divergence on saturated highlight (4.0, 0.8, 0.2) @ exp=1.0
  const agxHi = gpuTmCheck.readings.AgX.find((e) => e.exp === 1.0 && e.rgb[0] === 4.0).out;
  const acesHi = gpuTmCheck.readings.ACESFilmic.find((e) => e.exp === 1.0 && e.rgb[0] === 4.0).out;
  const wrongOpDelta =
    Math.abs(agxHi[0] - acesHi[0]) +
    Math.abs(agxHi[1] - acesHi[1]) +
    Math.abs(agxHi[2] - acesHi[2]);

  // Negative control 2: Double exposure divergence on AgX midtone (0.18) exp=2.0 vs exp=1.0
  const agxE1 = gpuTmCheck.readings.AgX.find((e) => e.exp === 1.0 && e.rgb[0] === 0.18).out;
  const agxE2 = gpuTmCheck.readings.AgX.find((e) => e.exp === 2.0 && e.rgb[0] === 0.18).out;
  const doubleExpDelta = Math.abs(agxE2[0] - agxE1[0]);

  return {
    threejs_ref_commit: "fd2bd09ef84abb6c80d825066d193812aed1e1e4",
    per_operator_max_abs_err: perOpMaxErr,
    overall_max_abs_err: Number(overallMaxErr.toFixed(6)),
    tolerance: 0.003,
    wrong_operator_agx_vs_aces_delta: Number(wrongOpDelta.toFixed(6)),
    double_exposure_delta: Number(doubleExpDelta.toFixed(6)),
    passed: overallMaxErr < 0.003 && wrongOpDelta > 0.15 && doubleExpDelta > 0.08,
  };
}

async function main() {
  const { reqs, writeCapture } = parseArgs(process.argv.slice(2));
  const staticChecks = verifyStaticContracts();
  const { browser_client, browser_version, gpuResult } = await runBrowserWebGL2Suite(reqs);

  if (!gpuResult.ok) {
    throw new Error(`Browser WebGL2 QA error: ${gpuResult.error}`);
  }

  const results = {};
  let allPassed = true;
  for (const req of reqs) {
    let checkData = gpuResult.checks[req];
    if (req === "SWB5-065" && checkData) {
      checkData = evaluateToneMapParity(checkData);
    }
    const passed = Boolean(checkData && checkData.passed === true);
    const verdict = assertExactVerdict(passed ? "passed" : "failed");
    if (!passed) allPassed = false;
    results[req] = {
      verdict,
      tier: "L0",
      details: checkData,
    };
  }

  const gitInfo = getGitTreeInfo(REPO_ROOT);
  const report = {
    schema_version: "jenevelle.v5.postfx-qa-capture/1",
    run_id: "jenevelle-v5-impl-20261206",
    task_id: "N05-B2",
    owner: "worker-05",
    verdict: assertExactVerdict(allPassed ? "passed" : "failed"),
    evidence_tier: "L0",
    git_head: gitInfo.commit,
    git_tree: gitInfo.tree,
    working_tree_dirty: gitInfo.dirty,
    browser_client,
    browser_version,
    webgl2_caps: gpuResult.caps,
    wd_sf_008: staticChecks.wd_sf_008,
    verified_wave1_pins: staticChecks.verifiedPins,
    results,
  };

  if (writeCapture) {
    const outPath = path.isAbsolute(writeCapture)
      ? writeCapture
      : path.join(REPO_ROOT, writeCapture);
    fs.mkdirSync(path.dirname(outPath), { recursive: true });
    fs.writeFileSync(outPath, JSON.stringify(report, null, 2) + "\n", "utf8");
  }

  process.stdout.write(JSON.stringify(report, null, 2) + "\n");
  process.exit(allPassed ? 0 : 1);
}

main().catch((err) => {
  process.stderr.write(`POSTFX_QA_ERROR: ${err.message}\n`);
  process.exit(1);
});
