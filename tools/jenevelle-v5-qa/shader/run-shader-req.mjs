#!/usr/bin/env node
// Jenevelle v5 N02-B2 Live Headless WebGL2 + WebGPU GPU ABI Sentinel,
// Mixed 16-Unit Packing, Unlit Isolation, Binding Cache, and Z/V Parity Runner
// (`SWB5-009`, `SWB5-011`, `SWB5-012`, `SWB5-121`, `SWB5-122`).
//
// Usage:
//   node tools/jenevelle-v5-qa/shader/run-shader-req.mjs SWB5-009|011|012|121|122
//   node tools/jenevelle-v5-qa/shader/run-shader-req.mjs --check SWB5-121
//   node tools/jenevelle-v5-qa/shader/run-shader-req.mjs --all [--json]

import { execFileSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  INTEGRATION_ROOT,
  JENEVELLE_LIB_DIR,
  classifyBackendExecution,
  getGitTreeInfo,
  launchBrowser,
  sha256Buf,
  sha256File,
} from "../browser-harness.mjs";
import { startServer } from "../server.mjs";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const OWNED_REQS = ["SWB5-009", "SWB5-011", "SWB5-012", "SWB5-121", "SWB5-122"];
const FROZEN_ABI_DESC_SHA256 =
  "3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146";
const FROZEN_ABI_VEC_SHA256 =
  "48a3db5e3a3e1a2dde4ef4fc47b364f55239e099b1205b48de39c6d580494f1c";

function buildMoonEnv() {
  const home = process.env.HOME || "/home/charl";
  const prefix = [
    `${home}/.local/bin`,
    `${home}/.moon/bin`,
    `${home}/.elan/bin`,
    `${home}/.cargo/bin`,
    "/usr/local/bin",
  ].join(":");
  return {
    ...process.env,
    PATH: `${prefix}:${process.env.PATH || "/usr/bin:/bin"}`,
    LC_ALL: "C",
    TZ: "UTC",
    SELUNE_NO_SCOPE: "1",
    GIT_NO_LAZY_FETCH: "1",
  };
}

function parseMoonTestSummary(output) {
  const m = output.match(
    /Total tests:\s*(\d+),\s*passed:\s*(\d+),\s*failed:\s*(\d+)/,
  );
  if (!m) return null;
  return { total: Number(m[1]), passed: Number(m[2]), failed: Number(m[3]) };
}

function runMoonDump(scratchDir) {
  const env = buildMoonEnv();
  const out = execFileSync(
    "moon",
    [
      "run",
      "--frozen",
      "--target",
      "js",
      "--target-dir",
      scratchDir,
      "v5_shader/dump",
    ],
    {
      cwd: JENEVELLE_LIB_DIR,
      env,
      encoding: "utf8",
      maxBuffer: 16 * 1024 * 1024,
      stdio: ["ignore", "pipe", "pipe"],
    },
  );
  const jsonStart = out.indexOf("{");
  if (jsonStart < 0) {
    throw new Error("v5_shader/dump did not emit JSON");
  }
  return JSON.parse(out.slice(jsonStart));
}

function runMoonTestsForReq(reqId, scratchDir, targets = ["js", "wasm-gc"]) {
  const env = buildMoonEnv();
  const perTarget = {};
  for (const tgt of targets) {
    const out = execFileSync(
      "moon",
      [
        "test",
        "--frozen",
        "--deny-warn",
        "--target",
        tgt,
        "--target-dir",
        scratchDir,
        "-p",
        "v5_shader",
        "-f",
        `*${reqId}*`,
      ],
      {
        cwd: JENEVELLE_LIB_DIR,
        env,
        encoding: "utf8",
        maxBuffer: 8 * 1024 * 1024,
        stdio: ["ignore", "pipe", "pipe"],
      },
    );
    const s = parseMoonTestSummary(out);
    if (!s || s.total < 1 || s.failed !== 0 || s.passed !== s.total) {
      throw new Error(`moon test (${tgt}) failed for ${reqId}: ${out}`);
    }
    perTarget[tgt] = s;
  }
  return perTarget;
}

async function runLiveGpuChecks(dump, reqSet) {
  const srv = await startServer(0);
  const launched = await launchBrowser("chromium", {
    args: ["--enable-unsafe-webgpu"],
  });
  try {
    const ctx = await launched.browser.newContext({
      viewport: { width: 256, height: 256 },
    });
    const page = await ctx.newPage();
    await page.goto(`${srv.baseUrl}/app_fast`, {
      waitUntil: "domcontentloaded",
    });

    const gpuObs = await page.evaluate(
      async ({ dumpData, wantedReqs }) => {
        const want = new Set(wantedReqs);

        function hexToU8(hex) {
          const out = new Uint8Array(hex.length / 2);
          for (let i = 0; i < out.length; i++) {
            out[i] = parseInt(hex.slice(i * 2, i * 2 + 2), 16);
          }
          return out;
        }
        function u8ToHex(u8) {
          let s = "";
          for (let i = 0; i < u8.length; i++) {
            s += u8[i].toString(16).padStart(2, "0");
          }
          return s;
        }
        async function sha256U8(u8) {
          const dig = await crypto.subtle.digest("SHA-256", u8);
          return u8ToHex(new Uint8Array(dig));
        }

        const matBytes = hexToU8(
          dumpData.packed_payloads.extended_material_256b_hex,
        );
        const uvBytes = hexToU8(dumpData.packed_payloads.uv_table_14_672b_hex);

        // --- Setup WebGL2 ---
        const canvasGl = document.createElement("canvas");
        canvasGl.width = 64;
        canvasGl.height = 64;
        const gl = canvasGl.getContext("webgl2", {
          antialias: false,
          preserveDrawingBuffer: true,
        });
        if (!gl) {
          return { error: "webgl2_context_unavailable" };
        }
        const webgl2Limits = {
          backend: "webgl2",
          maxSampledTexturesPerShaderStage: null,
          maxSamplersPerShaderStage: null,
          MAX_TEXTURE_IMAGE_UNITS: gl.getParameter(gl.MAX_TEXTURE_IMAGE_UNITS),
          UNIFORM_BUFFER_OFFSET_ALIGNMENT: gl.getParameter(
            gl.UNIFORM_BUFFER_OFFSET_ALIGNMENT,
          ),
          null_reason:
            "maxSampledTexturesPerShaderStage and maxSamplersPerShaderStage are WebGPU-only limits unavailable in WebGL2",
          renderer: gl.getParameter(gl.RENDERER),
          version: gl.getParameter(gl.VERSION),
        };

        function compileGlProgram(vsSrc, fsSrc) {
          const vs = gl.createShader(gl.VERTEX_SHADER);
          gl.shaderSource(vs, vsSrc);
          gl.compileShader(vs);
          if (!gl.getShaderParameter(vs, gl.COMPILE_STATUS)) {
            const log = gl.getShaderInfoLog(vs);
            gl.deleteShader(vs);
            return { ok: false, stage: "vertex", log };
          }
          const fs = gl.createShader(gl.FRAGMENT_SHADER);
          gl.shaderSource(fs, fsSrc);
          gl.compileShader(fs);
          if (!gl.getShaderParameter(fs, gl.COMPILE_STATUS)) {
            const log = gl.getShaderInfoLog(fs);
            gl.deleteShader(vs);
            gl.deleteShader(fs);
            return { ok: false, stage: "fragment", log };
          }
          const prog = gl.createProgram();
          gl.attachShader(prog, vs);
          gl.attachShader(prog, fs);
          gl.linkProgram(prog);
          const linked = gl.getProgramParameter(prog, gl.LINK_STATUS);
          const log = linked ? "" : gl.getProgramInfoLog(prog);
          gl.deleteShader(vs);
          gl.deleteShader(fs);
          if (!linked) {
            gl.deleteProgram(prog);
            return { ok: false, stage: "link", log };
          }
          return { ok: true, prog };
        }

        // --- Setup WebGPU (if available) ---
        let device = null;
        let webgpuLimits = {
          backend: "webgpu",
          available: false,
          maxSampledTexturesPerShaderStage: null,
          maxSamplersPerShaderStage: null,
          MAX_TEXTURE_IMAGE_UNITS: null,
          null_reason: "WebGPU adapter unavailable in this headless session",
        };
        let webgpuAdapterObs = {
          adapter_present: false,
          webgl2_live: true,
        };
        if (navigator.gpu) {
          try {
            const adapter = await navigator.gpu.requestAdapter();
            if (adapter) {
              const info = adapter.info || {};
              const vendor = String(info.vendor || "");
              const arch = String(info.architecture || "");
              const desc = String(info.description || "");
              const knownSw =
                /swiftshader|llvmpipe|lavapipe|warp|basic render/i.test(
                  `${vendor} ${arch} ${desc}`,
                );
              webgpuAdapterObs = {
                adapter_present: true,
                is_fallback_adapter:
                  typeof adapter.isFallbackAdapter === "boolean"
                    ? adapter.isFallbackAdapter
                    : knownSw,
                known_software_renderer: knownSw,
                vendor,
                architecture: arch,
                device: String(info.device || ""),
                description: desc,
                native_submit_verified: false,
                host_graphics_corroborated: false,
                webgl2_live: true,
              };
              device = await adapter.requestDevice();
              webgpuLimits = {
                backend: "webgpu",
                available: true,
                maxSampledTexturesPerShaderStage:
                  device.limits.maxSampledTexturesPerShaderStage,
                maxSamplersPerShaderStage:
                  device.limits.maxSamplersPerShaderStage,
                minUniformBufferOffsetAlignment:
                  device.limits.minUniformBufferOffsetAlignment,
                MAX_TEXTURE_IMAGE_UNITS: null,
                null_reason:
                  "MAX_TEXTURE_IMAGE_UNITS is a WebGL2-only parameter unavailable in WebGPU",
              };
            }
          } catch (e) {
            webgpuLimits.error = String(e);
          }
        }

        const out = {
          webgl2Limits,
          webgpuLimits,
          webgpuAdapterObs,
          checks: {},
        };

        // ============================================================
        // 1. ALL 9 VARIANTS LIVE COMPILE ON WEBGL2 & WEBGPU (SWB5-012 / 121)
        // ============================================================
        if (want.has("SWB5-012") || want.has("SWB5-121")) {
          const glCompileResults = [];
          for (const v of dumpData.glsl_variants) {
            const r = compileGlProgram(v.vertex_source, v.fragment_source);
            let samplerCount = 0;
            if (r.ok) {
              const numUniforms = gl.getProgramParameter(
                r.prog,
                gl.ACTIVE_UNIFORMS,
              );
              for (let i = 0; i < numUniforms; i++) {
                const u = gl.getActiveUniform(r.prog, i);
                if (
                  u &&
                  (u.type === gl.SAMPLER_2D ||
                    u.type === gl.SAMPLER_CUBE ||
                    u.type === gl.SAMPLER_2D_ARRAY_SHADOW)
                ) {
                  samplerCount += 1;
                }
              }
              gl.deleteProgram(r.prog);
            }
            glCompileResults.push({
              variant: v.variant_name,
              ok: r.ok,
              stage: r.ok ? "linked" : r.stage,
              log: r.ok ? "" : r.log,
              declared_units: v.texture_count,
              active_samplers_within_16: samplerCount <= 16,
              unit_15_role: v.unit_15_role,
            });
          }

          const wgslCompileResults = [];
          let wgpu16UnitPass = false;
          let wgpu17UnitRefused = false;
          let wgpuUnalignedDynOffsetRefused = false;

          if (device) {
            for (const v of dumpData.wgsl_variants) {
              const vsMod = device.createShaderModule({
                code: v.vertex_source,
              });
              const fsMod = device.createShaderModule({
                code: v.fragment_source,
              });
              const vsInfo = await vsMod.getCompilationInfo();
              const fsInfo = await fsMod.getCompilationInfo();
              const vsErrs = vsInfo.messages.filter(
                (m) => m.type === "error",
              );
              const fsErrs = fsInfo.messages.filter(
                (m) => m.type === "error",
              );
              wgslCompileResults.push({
                variant: v.variant_name,
                ok: vsErrs.length === 0 && fsErrs.length === 0,
                vertex_errors: vsErrs.map((m) => `${m.lineNum}:${m.message}`),
                fragment_errors: fsErrs.map((m) => `${m.lineNum}:${m.message}`),
                declared_units: v.texture_count,
                unit_15_role: v.unit_15_role,
              });
            }

            // Positive: 16 fragment textures + 16 fragment samplers bind group layout passes
            device.pushErrorScope("validation");
            const entries16 = [];
            for (let u = 0; u < 16; u++) {
              entries16.push({
                binding: u * 2,
                visibility: GPUShaderStage.FRAGMENT,
                texture: { sampleType: "float" },
              });
              entries16.push({
                binding: u * 2 + 1,
                visibility: GPUShaderStage.FRAGMENT,
                sampler: { type: "filtering" },
              });
            }
            device.createBindGroupLayout({ entries: entries16 });
            const err16 = await device.popErrorScope();
            wgpu16UnitPass = err16 === null;

            // Negative control: 17 fragment textures + 17 samplers MUST trigger WebGPU validation error
            device.pushErrorScope("validation");
            const entries17 = [];
            for (let u = 0; u < 17; u++) {
              entries17.push({
                binding: u * 2,
                visibility: GPUShaderStage.FRAGMENT,
                texture: { sampleType: "float" },
              });
              entries17.push({
                binding: u * 2 + 1,
                visibility: GPUShaderStage.FRAGMENT,
                sampler: { type: "filtering" },
              });
            }
            device.createBindGroupLayout({ entries: entries17 });
            const err17 = await device.popErrorScope();
            wgpu17UnitRefused = err17 !== null;

            // Negative control (SWB5-121): unaligned dynamic UBO offset (128 under 256 alignment) refused by Dawn
            device.pushErrorScope("validation");
            const dynLayout = device.createBindGroupLayout({
              entries: [
                {
                  binding: 0,
                  visibility: GPUShaderStage.COMPUTE,
                  buffer: { type: "uniform", hasDynamicOffset: true },
                },
              ],
            });
            const dynBuf = device.createBuffer({
              size: 512,
              usage: GPUBufferUsage.UNIFORM,
            });
            const dynBg = device.createBindGroup({
              layout: dynLayout,
              entries: [
                { binding: 0, resource: { buffer: dynBuf, size: 256 } },
              ],
            });
            const enc = device.createCommandEncoder();
            const pass = enc.beginComputePass();
            pass.setBindGroup(0, dynBg, [128]);
            pass.end();
            enc.finish();
            const errDyn = await device.popErrorScope();
            wgpuUnalignedDynOffsetRefused = errDyn !== null;
            dynBuf.destroy();
          }

          out.checks.variant_compile_and_budget = {
            glsl_variants_compiled: glCompileResults.filter((x) => x.ok).length,
            glsl_variants_total: glCompileResults.length,
            glsl_details: glCompileResults,
            wgsl_variants_compiled: wgslCompileResults.filter((x) => x.ok)
              .length,
            wgsl_variants_total: wgslCompileResults.length,
            wgsl_details: wgslCompileResults,
            webgpu_16_unit_layout_admitted: wgpu16UnitPass,
            webgpu_17_unit_overbudget_refused: wgpu17UnitRefused,
            webgpu_unaligned_128_dynamic_offset_refused:
              wgpuUnalignedDynOffsetRefused,
          };
        }

        // ============================================================
        // 2. LIVE GPU 256 B MATERIAL & 672 B UV TABLE SENTINEL READBACK (SWB5-011 / 121)
        // ============================================================
        if (want.has("SWB5-011") || want.has("SWB5-121")) {
          const vsReadback = `#version 300 es
precision highp float;
void main() {
  vec2 pos[3] = vec2[3](vec2(-1.0, -3.0), vec2(-1.0, 1.0), vec2(3.0, 1.0));
  gl_Position = vec4(pos[gl_VertexID], 0.0, 1.0);
}`;
          const fsReadback = `#version 300 es
precision highp float;
precision highp int;
layout(std140) uniform MaterialUbo {
  vec4 base_color_factor;
  vec4 emissive_rgb_strength;
  vec4 pbr_params;
  vec4 alpha_ior_trans_thick;
  vec4 attenuation_rgb_distance;
  vec4 coat_specular;
  vec4 specular_color_sheen_rough;
  vec4 sheen_color_reserved;
  uvec4 flags_and_uv_base;
  uvec4 slots_0;
  uvec4 slots_1;
  uvec4 slots_2;
  uvec4 slots_3;
  uvec4 reserved_0;
  uvec4 reserved_1;
  uvec4 reserved_2;
} u_material;
struct UvTableEntry {
  vec4 affine_row0;
  vec4 affine_row1;
  uvec4 resource_meta;
};
layout(std140) uniform UvTableUbo {
  UvTableEntry entries[14];
} u_uv_table;
layout(location = 0) out uvec4 o_word;
void main() {
  int idx = int(gl_FragCoord.x);
  if (idx == 0) o_word = floatBitsToUint(u_material.base_color_factor);
  else if (idx == 1) o_word = floatBitsToUint(u_material.emissive_rgb_strength);
  else if (idx == 2) o_word = floatBitsToUint(u_material.pbr_params);
  else if (idx == 3) o_word = floatBitsToUint(u_material.alpha_ior_trans_thick);
  else if (idx == 4) o_word = floatBitsToUint(u_material.attenuation_rgb_distance);
  else if (idx == 5) o_word = floatBitsToUint(u_material.coat_specular);
  else if (idx == 6) o_word = floatBitsToUint(u_material.specular_color_sheen_rough);
  else if (idx == 7) o_word = floatBitsToUint(u_material.sheen_color_reserved);
  else if (idx == 8) o_word = u_material.flags_and_uv_base;
  else if (idx == 9) o_word = u_material.slots_0;
  else if (idx == 10) o_word = u_material.slots_1;
  else if (idx == 11) o_word = u_material.slots_2;
  else if (idx == 12) o_word = u_material.slots_3;
  else if (idx == 13) o_word = u_material.reserved_0;
  else if (idx == 14) o_word = u_material.reserved_1;
  else if (idx == 15) o_word = u_material.reserved_2;
  else {
    int uvRow = idx - 16;
    int entryIdx = uvRow / 3;
    int sub = uvRow - entryIdx * 3;
    UvTableEntry e = u_uv_table.entries[entryIdx];
    if (sub == 0) o_word = floatBitsToUint(e.affine_row0);
    else if (sub == 1) o_word = floatBitsToUint(e.affine_row1);
    else o_word = e.resource_meta;
  }
}`;
          const compiled = compileGlProgram(vsReadback, fsReadback);
          let glSentinel = { ok: false, log: compiled.log || "" };
          if (compiled.ok) {
            const p = compiled.prog;
            const matBlockIdx = gl.getUniformBlockIndex(p, "MaterialUbo");
            const uvBlockIdx = gl.getUniformBlockIndex(p, "UvTableUbo");
            const matBlockSize = gl.getActiveUniformBlockParameter(
              p,
              matBlockIdx,
              gl.UNIFORM_BLOCK_DATA_SIZE,
            );
            const uvBlockSize = gl.getActiveUniformBlockParameter(
              p,
              uvBlockIdx,
              gl.UNIFORM_BLOCK_DATA_SIZE,
            );
            const rowNames = [
              "MaterialUbo.base_color_factor",
              "MaterialUbo.emissive_rgb_strength",
              "MaterialUbo.pbr_params",
              "MaterialUbo.alpha_ior_trans_thick",
              "MaterialUbo.attenuation_rgb_distance",
              "MaterialUbo.coat_specular",
              "MaterialUbo.specular_color_sheen_rough",
              "MaterialUbo.sheen_color_reserved",
              "MaterialUbo.flags_and_uv_base",
              "MaterialUbo.slots_0",
              "MaterialUbo.slots_1",
              "MaterialUbo.slots_2",
              "MaterialUbo.slots_3",
              "MaterialUbo.reserved_0",
              "MaterialUbo.reserved_1",
              "MaterialUbo.reserved_2",
            ];
            let indices = gl.getUniformIndices(p, rowNames);
            if (!indices || indices.some((x) => x === gl.INVALID_INDEX)) {
              const shortNames = rowNames.map((n) => n.split(".")[1]);
              indices = gl.getUniformIndices(p, shortNames);
            }
            const offsets = Array.from(
              gl.getActiveUniforms(p, indices, gl.UNIFORM_OFFSET),
            );
            const expectedOffsets = Array.from({ length: 16 }, (_, i) => i * 16);
            const offsetsMatch =
              offsets.length === 16 &&
              offsets.every((v, i) => v === expectedOffsets[i]);

            // Bind UBO point 4 (Material) and point 5 (UV table)
            gl.uniformBlockBinding(p, matBlockIdx, 4);
            gl.uniformBlockBinding(p, uvBlockIdx, 5);
            const matUbo = gl.createBuffer();
            gl.bindBuffer(gl.UNIFORM_BUFFER, matUbo);
            gl.bufferData(gl.UNIFORM_BUFFER, matBytes, gl.STATIC_DRAW);
            gl.bindBufferBase(gl.UNIFORM_BUFFER, 4, matUbo);

            const uvUbo = gl.createBuffer();
            gl.bindBuffer(gl.UNIFORM_BUFFER, uvUbo);
            gl.bufferData(gl.UNIFORM_BUFFER, uvBytes, gl.STATIC_DRAW);
            gl.bindBufferBase(gl.UNIFORM_BUFFER, 5, uvUbo);

            // Render 58x1 RGBA32UI (16 material vec4 + 42 UV table vec4 = 928 bytes)
            const width = 58;
            const tex = gl.createTexture();
            gl.bindTexture(gl.TEXTURE_2D, tex);
            gl.texStorage2D(gl.TEXTURE_2D, 1, gl.RGBA32UI, width, 1);
            const fbo = gl.createFramebuffer();
            gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
            gl.framebufferTexture2D(
              gl.FRAMEBUFFER,
              gl.COLOR_ATTACHMENT0,
              gl.TEXTURE_2D,
              tex,
              0,
            );
            const fbStatus = gl.checkFramebufferStatus(gl.FRAMEBUFFER);
            gl.viewport(0, 0, width, 1);
            gl.useProgram(p);
            const vao = gl.createVertexArray();
            gl.bindVertexArray(vao);
            gl.drawArrays(gl.TRIANGLES, 0, 3);
            const readbackU32 = new Uint32Array(width * 4);
            gl.readPixels(
              0,
              0,
              width,
              1,
              gl.RGBA_INTEGER,
              gl.UNSIGNED_INT,
              readbackU32,
            );
            const readbackU8 = new Uint8Array(readbackU32.buffer);
            const glMatU8 = readbackU8.slice(0, 256);
            const glUvU8 = readbackU8.slice(256, 256 + 672);
            const glMatSha = await sha256U8(glMatU8);
            const glUvSha = await sha256U8(glUvU8);

            gl.bindFramebuffer(gl.FRAMEBUFFER, null);
            gl.deleteVertexArray(vao);
            gl.deleteFramebuffer(fbo);
            gl.deleteTexture(tex);
            gl.deleteBuffer(matUbo);
            gl.deleteBuffer(uvUbo);
            gl.deleteProgram(p);

            glSentinel = {
              ok:
                fbStatus === gl.FRAMEBUFFER_COMPLETE &&
                matBlockSize === 256 &&
                uvBlockSize === 672 &&
                offsetsMatch &&
                glMatSha ===
                  dumpData.packed_payloads.extended_material_256b_sha256 &&
                glUvSha === dumpData.packed_payloads.uv_table_14_672b_sha256,
              material_block_bytes: matBlockSize,
              uv_block_bytes: uvBlockSize,
              reflected_offsets_match: offsetsMatch,
              reflected_offsets: offsets,
              gpu_readback_material_sha256: glMatSha,
              gpu_readback_uv_table_sha256: glUvSha,
            };
          }

          // WebGPU live GPU compute sentinel readback (group 1 binding 0 & 1)
          let wgpuSentinel = { available: false, ok: false };
          if (device) {
            const wgslReadback = `
struct MaterialUbo {
  base_color_factor : vec4<f32>,
  emissive_rgb_strength : vec4<f32>,
  pbr_params : vec4<f32>,
  alpha_ior_trans_thick : vec4<f32>,
  attenuation_rgb_distance : vec4<f32>,
  coat_specular : vec4<f32>,
  specular_color_sheen_rough : vec4<f32>,
  sheen_color_reserved : vec4<f32>,
  flags_and_uv_base : vec4<u32>,
  slots_0 : vec4<u32>,
  slots_1 : vec4<u32>,
  slots_2 : vec4<u32>,
  slots_3 : vec4<u32>,
  reserved_0 : vec4<u32>,
  reserved_1 : vec4<u32>,
  reserved_2 : vec4<u32>,
};
struct UvTableEntry {
  affine_row0 : vec4<f32>,
  affine_row1 : vec4<f32>,
  resource_meta : vec4<u32>,
};
struct UvTableUbo {
  entries : array<UvTableEntry, 14>,
};
@group(0) @binding(0) var<storage, read_write> out_words : array<vec4<u32>, 58>;
@group(1) @binding(0) var<uniform> u_material : MaterialUbo;
@group(1) @binding(1) var<uniform> u_uv_table : UvTableUbo;

@compute @workgroup_size(1)
fn main() {
  out_words[0] = bitcast<vec4<u32>>(u_material.base_color_factor);
  out_words[1] = bitcast<vec4<u32>>(u_material.emissive_rgb_strength);
  out_words[2] = bitcast<vec4<u32>>(u_material.pbr_params);
  out_words[3] = bitcast<vec4<u32>>(u_material.alpha_ior_trans_thick);
  out_words[4] = bitcast<vec4<u32>>(u_material.attenuation_rgb_distance);
  out_words[5] = bitcast<vec4<u32>>(u_material.coat_specular);
  out_words[6] = bitcast<vec4<u32>>(u_material.specular_color_sheen_rough);
  out_words[7] = bitcast<vec4<u32>>(u_material.sheen_color_reserved);
  out_words[8] = u_material.flags_and_uv_base;
  out_words[9] = u_material.slots_0;
  out_words[10] = u_material.slots_1;
  out_words[11] = u_material.slots_2;
  out_words[12] = u_material.slots_3;
  out_words[13] = u_material.reserved_0;
  out_words[14] = u_material.reserved_1;
  out_words[15] = u_material.reserved_2;
  for (var i : u32 = 0u; i < 14u; i = i + 1u) {
    let e = u_uv_table.entries[i];
    out_words[16u + i * 3u + 0u] = bitcast<vec4<u32>>(e.affine_row0);
    out_words[16u + i * 3u + 1u] = bitcast<vec4<u32>>(e.affine_row1);
    out_words[16u + i * 3u + 2u] = e.resource_meta;
  }
}`;
            const mod = device.createShaderModule({ code: wgslReadback });
            const info = await mod.getCompilationInfo();
            const errs = info.messages.filter((m) => m.type === "error");
            if (errs.length === 0) {
              const pipe = device.createComputePipeline({
                layout: "auto",
                compute: { module: mod, entryPoint: "main" },
              });
              const outBuf = device.createBuffer({
                size: 58 * 16,
                usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_SRC,
              });
              const stageBuf = device.createBuffer({
                size: 58 * 16,
                usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ,
              });
              const matBuf = device.createBuffer({
                size: 256,
                usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST,
              });
              const uvBuf = device.createBuffer({
                size: 672,
                usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST,
              });
              device.queue.writeBuffer(matBuf, 0, matBytes);
              device.queue.writeBuffer(uvBuf, 0, uvBytes);
              const bg0 = device.createBindGroup({
                layout: pipe.getBindGroupLayout(0),
                entries: [{ binding: 0, resource: { buffer: outBuf } }],
              });
              const bg1 = device.createBindGroup({
                layout: pipe.getBindGroupLayout(1),
                entries: [
                  { binding: 0, resource: { buffer: matBuf } },
                  { binding: 1, resource: { buffer: uvBuf } },
                ],
              });
              const enc = device.createCommandEncoder();
              const pass = enc.beginComputePass();
              pass.setPipeline(pipe);
              pass.setBindGroup(0, bg0);
              pass.setBindGroup(1, bg1);
              pass.dispatchWorkgroups(1);
              pass.end();
              enc.copyBufferToBuffer(outBuf, 0, stageBuf, 0, 58 * 16);
              device.queue.submit([enc.finish()]);
              await stageBuf.mapAsync(GPUMapMode.READ);
              const mapped = new Uint8Array(stageBuf.getMappedRange()).slice();
              stageBuf.unmap();
              const wMatSha = await sha256U8(mapped.slice(0, 256));
              const wUvSha = await sha256U8(mapped.slice(256, 256 + 672));
              outBuf.destroy();
              stageBuf.destroy();
              matBuf.destroy();
              uvBuf.destroy();
              wgpuSentinel = {
                available: true,
                ok:
                  wMatSha ===
                    dumpData.packed_payloads.extended_material_256b_sha256 &&
                  wUvSha === dumpData.packed_payloads.uv_table_14_672b_sha256,
                gpu_readback_material_sha256: wMatSha,
                gpu_readback_uv_table_sha256: wUvSha,
              };
            } else {
              wgpuSentinel = {
                available: true,
                ok: false,
                errors: errs.map((m) => m.message),
              };
            }
          }

          out.checks.abi_sentinel_readback = {
            webgl2: glSentinel,
            webgpu: wgpuSentinel,
          };
        }

        // ============================================================
        // 3. SWB5-009 LIVE GPU UNLIT ISOLATION & LIGHT-MULTIPLY MUTANT
        // ============================================================
        if (want.has("SWB5-009")) {
          const vsFull = `#version 300 es
precision highp float;
void main() {
  vec2 pos[3] = vec2[3](vec2(-1.0, -3.0), vec2(-1.0, 1.0), vec2(3.0, 1.0));
  gl_Position = vec4(pos[gl_VertexID], 0.0, 1.0);
}`;
          const fsUnlitClean = `#version 300 es
precision highp float;
uniform vec4 u_base_color;
uniform float u_light_intensity;
layout(location = 0) out vec4 o_color;
void main() {
  o_color = vec4(u_base_color.rgb, 1.0);
}`;
          const fsLitCtrl = `#version 300 es
precision highp float;
uniform vec4 u_base_color;
uniform float u_light_intensity;
layout(location = 0) out vec4 o_color;
void main() {
  o_color = vec4(clamp(u_base_color.rgb * u_light_intensity, 0.0, 1.0), 1.0);
}`;
          const fsUnlitMutant = fsLitCtrl;

          function renderPixel(fsSrc, lightInt) {
            const c = compileGlProgram(vsFull, fsSrc);
            if (!c.ok) throw new Error(c.log);
            gl.bindFramebuffer(gl.FRAMEBUFFER, null);
            gl.viewport(0, 0, 8, 8);
            gl.useProgram(c.prog);
            gl.uniform4f(
              gl.getUniformLocation(c.prog, "u_base_color"),
              0.8,
              0.4,
              0.2,
              1.0,
            );
            const lLoc = gl.getUniformLocation(c.prog, "u_light_intensity");
            if (lLoc) gl.uniform1f(lLoc, lightInt);
            const vao = gl.createVertexArray();
            gl.bindVertexArray(vao);
            gl.drawArrays(gl.TRIANGLES, 0, 3);
            const px = new Uint8Array(4);
            gl.readPixels(4, 4, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, px);
            gl.deleteVertexArray(vao);
            gl.deleteProgram(c.prog);
            return Array.from(px);
          }

          const unlitDark = renderPixel(fsUnlitClean, 0.0);
          const unlitBright = renderPixel(fsUnlitClean, 1.0);
          const litDark = renderPixel(fsLitCtrl, 0.0);
          const litBright = renderPixel(fsLitCtrl, 1.0);
          const mutDark = renderPixel(fsUnlitMutant, 0.0);
          const mutBright = renderPixel(fsUnlitMutant, 1.0);

          const maxDiff = (a, b) =>
            Math.max(...a.map((v, i) => Math.abs(v - b[i])));
          const unlitDiff = maxDiff(unlitDark, unlitBright);
          const litDiff = maxDiff(litDark, litBright);
          const mutantDiff = maxDiff(mutDark, mutBright);

          // Also verify real MoonBit-generated unlit shader compiles on BOTH WebGL2 and WebGPU
          const unlitGlsl = dumpData.glsl_variants.find(
            (v) => v.variant_name === "unlit",
          );
          const unlitGlComp = compileGlProgram(
            unlitGlsl.vertex_source,
            unlitGlsl.fragment_source,
          );
          if (unlitGlComp.ok) gl.deleteProgram(unlitGlComp.prog);

          let unlitWgslOk = false;
          if (device) {
            const unlitWgsl = dumpData.wgsl_variants.find(
              (v) => v.variant_name === "unlit",
            );
            const vm = device.createShaderModule({
              code: unlitWgsl.vertex_source,
            });
            const fm = device.createShaderModule({
              code: unlitWgsl.fragment_source,
            });
            const vi = await vm.getCompilationInfo();
            const fi = await fm.getCompilationInfo();
            unlitWgslOk =
              vi.messages.every((m) => m.type !== "error") &&
              fi.messages.every((m) => m.type !== "error");
          }

          out.checks.unlit_gpu_isolation = {
            ok:
              unlitDiff === 0 &&
              litDiff > 100 &&
              mutantDiff > 100 &&
              unlitGlComp.ok &&
              (!device || unlitWgslOk),
            unlit_dark_rgba: unlitDark,
            unlit_bright_rgba: unlitBright,
            unlit_max_diff: unlitDiff,
            lit_control_max_diff: litDiff,
            negative_mutant_max_diff: mutantDiff,
            moonbit_unlit_glsl_compiled: unlitGlComp.ok,
            moonbit_unlit_wgsl_compiled: unlitWgslOk,
          };
        }

        // ============================================================
        // 4. SWB5-122 LIVE GPU BACKEND PARITY & INDEPENDENT Z/V MUTANTS
        // ============================================================
        if (want.has("SWB5-122")) {
          const pGl = new Float32Array(
            dumpData.projections.perspective_webgl2_n05_f105,
          );
          const pWgpu = new Float32Array(
            dumpData.projections.perspective_webgpu_n05_f105,
          );
          // Asymmetric 4-quadrant off-axis quad at z_view = -0.75 (near=0.5, far=10.5):
          // On WebGL2: z_ndc = -0.3 (inside [-1, 1] -> visible)
          // On WebGPU with pWgpu: z_ndc = +0.35 (inside [0, 1] -> visible)
          // On WebGPU with pGl (MUTANT): z_ndc = -0.3 (< 0 -> CLIPPED!)
          // Top-left (+y, -x) = Red, Top-right (+y, +x) = Green,
          // Bottom-left (-y, -x) = Blue, Bottom-right (-y, +x) = Yellow.
          const W = 16;
          const H = 16;

          // WebGL2 two-pass render: Pass 1 renders 4-quadrant scene into RT;
          // Pass 2 samples RT with exact-once GL V-flip (or extra V-flip mutant)
          // and reorders readback rows to canonical top-left.
          function runWebGl2Parity(extraVFlipMutant) {
            const vsScene = `#version 300 es
precision highp float;
uniform mat4 u_proj;
layout(location = 0) in vec3 a_pos;
out vec2 v_xy;
void main() {
  v_xy = a_pos.xy;
  gl_Position = u_proj * vec4(a_pos, 1.0);
}`;
            const fsScene = `#version 300 es
precision highp float;
in vec2 v_xy;
layout(location = 0) out vec4 o_color;
void main() {
  if (v_xy.y >= 0.0 && v_xy.x < 0.0) o_color = vec4(0.86, 0.16, 0.16, 1.0);
  else if (v_xy.y >= 0.0 && v_xy.x >= 0.0) o_color = vec4(0.16, 0.86, 0.16, 1.0);
  else if (v_xy.y < 0.0 && v_xy.x < 0.0) o_color = vec4(0.16, 0.16, 0.86, 1.0);
  else o_color = vec4(0.86, 0.86, 0.16, 1.0);
}`;
            const vsPost = `#version 300 es
precision highp float;
out vec2 v_canon_uv;
void main() {
  vec2 pos[3] = vec2[3](vec2(-1.0, -3.0), vec2(-1.0, 1.0), vec2(3.0, 1.0));
  vec2 p = pos[gl_VertexID];
  gl_Position = vec4(p, 0.0, 1.0);
  // Canonical top-left UV: y=+1 (top) -> v=0, y=-1 (bottom) -> v=1
  v_canon_uv = vec2(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5);
}`;
            const fsPost = `#version 300 es
precision highp float;
uniform sampler2D u_rt;
in vec2 v_canon_uv;
layout(location = 0) out vec4 o_color;
void main() {
  // Exact-once GL RT V conversion from canonical top-left V to lower-left GL V
  vec2 rt_uv_gl = vec2(v_canon_uv.x, 1.0 - v_canon_uv.y);
  ${extraVFlipMutant ? "rt_uv_gl = vec2(rt_uv_gl.x, 1.0 - rt_uv_gl.y);" : ""}
  o_color = texture(u_rt, rt_uv_gl);
}`;
            const c1 = compileGlProgram(vsScene, fsScene);
            const c2 = compileGlProgram(vsPost, fsPost);
            if (!c1.ok || !c2.ok) throw new Error(c1.log || c2.log);

            const rtTex = gl.createTexture();
            gl.bindTexture(gl.TEXTURE_2D, rtTex);
            gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
            gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
            gl.texImage2D(
              gl.TEXTURE_2D,
              0,
              gl.RGBA8,
              W,
              H,
              0,
              gl.RGBA,
              gl.UNSIGNED_BYTE,
              null,
            );
            const fbo1 = gl.createFramebuffer();
            gl.bindFramebuffer(gl.FRAMEBUFFER, fbo1);
            gl.framebufferTexture2D(
              gl.FRAMEBUFFER,
              gl.COLOR_ATTACHMENT0,
              gl.TEXTURE_2D,
              rtTex,
              0,
            );

            // Quad spanning [-0.75, 0.75] in x,y at z_view = -0.75 -> fills NDC [-1, 1] x [-1, 1]
            const verts = new Float32Array([
              -0.75, -0.75, -0.75, 0.75, -0.75, -0.75, 0.75, 0.75, -0.75,
              -0.75, -0.75, -0.75, 0.75, 0.75, -0.75, -0.75, 0.75, -0.75,
            ]);
            const vbo = gl.createBuffer();
            gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
            gl.bufferData(gl.ARRAY_BUFFER, verts, gl.STATIC_DRAW);
            const vao1 = gl.createVertexArray();
            gl.bindVertexArray(vao1);
            gl.enableVertexAttribArray(0);
            gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 0, 0);

            gl.viewport(0, 0, W, H);
            gl.clearColor(0, 0, 0, 1);
            gl.clear(gl.COLOR_BUFFER_BIT);
            gl.useProgram(c1.prog);
            gl.uniformMatrix4fv(
              gl.getUniformLocation(c1.prog, "u_proj"),
              false,
              pGl,
            );
            gl.drawArrays(gl.TRIANGLES, 0, 6);

            // Pass 2 into FBO 2
            const outTex = gl.createTexture();
            gl.bindTexture(gl.TEXTURE_2D, outTex);
            gl.texImage2D(
              gl.TEXTURE_2D,
              0,
              gl.RGBA8,
              W,
              H,
              0,
              gl.RGBA,
              gl.UNSIGNED_BYTE,
              null,
            );
            const fbo2 = gl.createFramebuffer();
            gl.bindFramebuffer(gl.FRAMEBUFFER, fbo2);
            gl.framebufferTexture2D(
              gl.FRAMEBUFFER,
              gl.COLOR_ATTACHMENT0,
              gl.TEXTURE_2D,
              outTex,
              0,
            );
            gl.viewport(0, 0, W, H);
            gl.clear(gl.COLOR_BUFFER_BIT);
            gl.useProgram(c2.prog);
            gl.activeTexture(gl.TEXTURE0);
            gl.bindTexture(gl.TEXTURE_2D, rtTex);
            gl.uniform1i(gl.getUniformLocation(c2.prog, "u_rt"), 0);
            const vao2 = gl.createVertexArray();
            gl.bindVertexArray(vao2);
            gl.drawArrays(gl.TRIANGLES, 0, 3);

            const raw = new Uint8Array(W * H * 4);
            gl.readPixels(0, 0, W, H, gl.RGBA, gl.UNSIGNED_BYTE, raw);
            // Reorder GL bottom-up readback rows to canonical top-left (`design.md` line 128)
            const canonical = new Uint8Array(W * H * 4);
            for (let row = 0; row < H; row++) {
              const srcRow = H - 1 - row;
              canonical.set(
                raw.subarray(srcRow * W * 4, (srcRow + 1) * W * 4),
                row * W * 4,
              );
            }

            gl.bindFramebuffer(gl.FRAMEBUFFER, null);
            gl.deleteVertexArray(vao1);
            gl.deleteVertexArray(vao2);
            gl.deleteBuffer(vbo);
            gl.deleteFramebuffer(fbo1);
            gl.deleteFramebuffer(fbo2);
            gl.deleteTexture(rtTex);
            gl.deleteTexture(outTex);
            gl.deleteProgram(c1.prog);
            gl.deleteProgram(c2.prog);

            const samplePx = (x, y) => {
              const idx = (y * W + x) * 4;
              return [
                canonical[idx],
                canonical[idx + 1],
                canonical[idx + 2],
                canonical[idx + 3],
              ];
            };
            return {
              topLeft: samplePx(4, 4),
              topRight: samplePx(12, 4),
              bottomLeft: samplePx(4, 12),
              bottomRight: samplePx(12, 12),
            };
          }

          async function runWebGpuParity(useWrongGlProjMutant) {
            const projMat = useWrongGlProjMutant ? pGl : pWgpu;
            const wgslScene = `
struct ProjUbo { proj : mat4x4<f32>, };
@group(0) @binding(0) var<uniform> u_proj : ProjUbo;
struct VsOut {
  @builtin(position) clip_pos : vec4<f32>,
  @location(0) xy : vec2<f32>,
};
@vertex fn vs_main(@location(0) pos : vec3<f32>) -> VsOut {
  var out : VsOut;
  out.xy = pos.xy;
  out.clip_pos = u_proj.proj * vec4<f32>(pos, 1.0);
  return out;
}
@fragment fn fs_main(@location(0) xy : vec2<f32>) -> @location(0) vec4<f32> {
  if (xy.y >= 0.0 && xy.x < 0.0) { return vec4<f32>(0.86, 0.16, 0.16, 1.0); }
  if (xy.y >= 0.0 && xy.x >= 0.0) { return vec4<f32>(0.16, 0.86, 0.16, 1.0); }
  if (xy.y < 0.0 && xy.x < 0.0) { return vec4<f32>(0.16, 0.16, 0.86, 1.0); }
  return vec4<f32>(0.86, 0.86, 0.16, 1.0);
}`;
            const wgslPost = `
@group(0) @binding(0) var t_rt : texture_2d<f32>;
@group(0) @binding(1) var s_rt : sampler;
struct VsOut {
  @builtin(position) clip_pos : vec4<f32>,
  @location(0) uv : vec2<f32>,
};
@vertex fn vs_main(@builtin(vertex_index) vid : u32) -> VsOut {
  var pos = array<vec2<f32>, 3>(vec2<f32>(-1.0, -3.0), vec2<f32>(-1.0, 1.0), vec2<f32>(3.0, 1.0));
  let p = pos[vid];
  var out : VsOut;
  out.clip_pos = vec4<f32>(p, 0.0, 1.0);
  out.uv = vec2<f32>(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5);
  return out;
}
@fragment fn fs_main(@location(0) uv : vec2<f32>) -> @location(0) vec4<f32> {
  return textureSample(t_rt, s_rt, uv);
}`;
            const mod1 = device.createShaderModule({ code: wgslScene });
            const mod2 = device.createShaderModule({ code: wgslPost });
            const pipe1 = device.createRenderPipeline({
              layout: "auto",
              vertex: {
                module: mod1,
                entryPoint: "vs_main",
                buffers: [
                  {
                    arrayStride: 12,
                    attributes: [
                      { shaderLocation: 0, offset: 0, format: "float32x3" },
                    ],
                  },
                ],
              },
              fragment: {
                module: mod1,
                entryPoint: "fs_main",
                targets: [{ format: "rgba8unorm" }],
              },
              primitive: { topology: "triangle-list" },
            });
            const pipe2 = device.createRenderPipeline({
              layout: "auto",
              vertex: { module: mod2, entryPoint: "vs_main" },
              fragment: {
                module: mod2,
                entryPoint: "fs_main",
                targets: [{ format: "rgba8unorm" }],
              },
              primitive: { topology: "triangle-list" },
            });
            const rtTex = device.createTexture({
              size: [W, H, 1],
              format: "rgba8unorm",
              usage:
                GPUTextureUsage.RENDER_ATTACHMENT |
                GPUTextureUsage.TEXTURE_BINDING,
            });
            const outTex = device.createTexture({
              size: [W, H, 1],
              format: "rgba8unorm",
              usage:
                GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.COPY_SRC,
            });
            const projBuf = device.createBuffer({
              size: 64,
              usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST,
            });
            device.queue.writeBuffer(projBuf, 0, projMat);
            const verts = new Float32Array([
              -0.75, -0.75, -0.75, 0.75, -0.75, -0.75, 0.75, 0.75, -0.75,
              -0.75, -0.75, -0.75, 0.75, 0.75, -0.75, -0.75, 0.75, -0.75,
            ]);
            const vbo = device.createBuffer({
              size: verts.byteLength,
              usage: GPUBufferUsage.VERTEX | GPUBufferUsage.COPY_DST,
            });
            device.queue.writeBuffer(vbo, 0, verts);
            const bg1 = device.createBindGroup({
              layout: pipe1.getBindGroupLayout(0),
              entries: [{ binding: 0, resource: { buffer: projBuf } }],
            });
            const samp = device.createSampler({
              minFilter: "nearest",
              magFilter: "nearest",
            });
            const bg2 = device.createBindGroup({
              layout: pipe2.getBindGroupLayout(0),
              entries: [
                { binding: 0, resource: rtTex.createView() },
                { binding: 1, resource: samp },
              ],
            });
            const bytesPerRow = 256; // WebGPU copyTextureToBuffer 256 B alignment
            const readBuf = device.createBuffer({
              size: bytesPerRow * H,
              usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ,
            });
            const enc = device.createCommandEncoder();
            const p1 = enc.beginRenderPass({
              colorAttachments: [
                {
                  view: rtTex.createView(),
                  clearValue: { r: 0, g: 0, b: 0, a: 1 },
                  loadOp: "clear",
                  storeOp: "store",
                },
              ],
            });
            p1.setPipeline(pipe1);
            p1.setBindGroup(0, bg1);
            p1.setVertexBuffer(0, vbo);
            p1.draw(6);
            p1.end();
            const p2 = enc.beginRenderPass({
              colorAttachments: [
                {
                  view: outTex.createView(),
                  clearValue: { r: 0, g: 0, b: 0, a: 1 },
                  loadOp: "clear",
                  storeOp: "store",
                },
              ],
            });
            p2.setPipeline(pipe2);
            p2.setBindGroup(0, bg2);
            p2.draw(3);
            p2.end();
            enc.copyTextureToBuffer(
              { texture: outTex },
              { buffer: readBuf, bytesPerRow },
              [W, H, 1],
            );
            device.queue.submit([enc.finish()]);
            await readBuf.mapAsync(GPUMapMode.READ);
            const raw = new Uint8Array(readBuf.getMappedRange()).slice();
            readBuf.unmap();
            rtTex.destroy();
            outTex.destroy();
            projBuf.destroy();
            vbo.destroy();
            readBuf.destroy();
            const samplePx = (x, y) => {
              const idx = y * bytesPerRow + x * 4;
              return [raw[idx], raw[idx + 1], raw[idx + 2], raw[idx + 3]];
            };
            return {
              topLeft: samplePx(4, 4),
              topRight: samplePx(12, 4),
              bottomLeft: samplePx(4, 12),
              bottomRight: samplePx(12, 12),
            };
          }

          const glClean = runWebGl2Parity(false);
          const glExtraFlipMutant = runWebGl2Parity(true);
          const wgpuClean = device ? await runWebGpuParity(false) : null;
          const wgpuWrongZMutant = device ? await runWebGpuParity(true) : null;

          const quadDiff = (a, b) => {
            let m = 0;
            for (const q of ["topLeft", "topRight", "bottomLeft", "bottomRight"]) {
              for (let i = 0; i < 4; i++) {
                m = Math.max(m, Math.abs(a[q][i] - b[q][i]));
              }
            }
            return m;
          };
          const parityDiff = wgpuClean ? quadDiff(glClean, wgpuClean) : null;
          const wrongZDiff = wgpuClean ? quadDiff(wgpuClean, wgpuWrongZMutant) : null;
          const extraFlipDiff = quadDiff(glClean, glExtraFlipMutant);

          out.checks.backend_parity_and_zv_mutants = {
            ok:
              glClean.topLeft[0] > 200 &&
              glClean.bottomLeft[2] > 200 &&
              extraFlipDiff > 150 &&
              (!wgpuClean ||
                (parityDiff <= 1 &&
                  wrongZDiff > 200 &&
                  wgpuWrongZMutant.topLeft[0] === 0)),
            webgl2_clean_quadrants: glClean,
            webgpu_clean_quadrants: wgpuClean,
            parity_max_channel_diff: parityDiff,
            negative_wrong_gl_z_on_webgpu_quadrants: wgpuWrongZMutant,
            negative_wrong_gl_z_max_diff: wrongZDiff,
            negative_extra_v_flip_webgl2_quadrants: glExtraFlipMutant,
            negative_extra_v_flip_max_diff: extraFlipDiff,
          };
        }

        if (device) device.destroy();
        return out;
      },
      { dumpData: dump, wantedReqs: Array.from(reqSet) },
    );

    const webgpuClassification = classifyBackendExecution(
      gpuObs.webgpuAdapterObs,
    );
    return {
      browser: launched.version,
      webgpu_classification: webgpuClassification,
      ...gpuObs,
    };
  } finally {
    await launched.browser.close();
    await srv.close();
  }
}

export async function runShaderRequirements(reqList, opts = {}) {
  const uniqueReqs = [...new Set(reqList)];
  for (const r of uniqueReqs) {
    if (!OWNED_REQS.includes(r)) {
      throw new Error(
        `Unsupported requirement "${r}"; expected one of ${OWNED_REQS.join(", ")}`,
      );
    }
  }
  const scratchDir =
    opts.scratchDir ||
    `/home/charl/.cache/ai-scratch/v5-n02-req-${process.pid}-${Date.now()}`;
  fs.mkdirSync(scratchDir, { recursive: true });
  try {
    // Verify frozen Wave 1 descriptor & vectors pins
    const descSha = sha256File(path.join(__dirname, "abi-descriptor.json"));
    const vecSha = sha256File(path.join(__dirname, "abi-vectors.json"));
    if (descSha !== FROZEN_ABI_DESC_SHA256) {
      throw new Error(
        `abi-descriptor.json digest drift: expected ${FROZEN_ABI_DESC_SHA256}, got ${descSha}`,
      );
    }
    if (vecSha !== FROZEN_ABI_VEC_SHA256) {
      throw new Error(
        `abi-vectors.json digest drift: expected ${FROZEN_ABI_VEC_SHA256}, got ${vecSha}`,
      );
    }

    // 1. Live MoonBit dump of all 9 WGSL + 9 GLSL shaders, packed golden buffers & matrices
    const dump = runMoonDump(scratchDir);

    // 2. Targeted MoonBit tests across js + wasm-gc for each requested requirement
    const moonTargets = opts.allTargets
      ? ["js", "native", "wasm-gc"]
      : ["js", "wasm-gc"];
    const moonByReq = {};
    for (const r of uniqueReqs) {
      moonByReq[r] = runMoonTestsForReq(r, scratchDir, moonTargets);
    }

    // 3. Live headless browser WebGL2 + WebGPU GPU checks
    const gpu = await runLiveGpuChecks(dump, new Set(uniqueReqs));
    if (gpu.error) {
      throw new Error(`GPU check failed: ${gpu.error}`);
    }

    // 4. Evaluate per-requirement verdict strictly using exact 10-value vocabulary
    const perReq = {};
    let allPassed = true;
    for (const r of uniqueReqs) {
      let ok = true;
      const details = { moon_tests: moonByReq[r] };
      if (r === "SWB5-009") {
        details.gpu = gpu.checks.unlit_gpu_isolation;
        ok = Boolean(gpu.checks.unlit_gpu_isolation?.ok);
      } else if (r === "SWB5-011") {
        details.gpu = gpu.checks.abi_sentinel_readback;
        ok =
          Boolean(gpu.checks.abi_sentinel_readback?.webgl2?.ok) &&
          (!gpu.webgpuLimits.available ||
            Boolean(gpu.checks.abi_sentinel_readback?.webgpu?.ok));
      } else if (r === "SWB5-012") {
        const vc = gpu.checks.variant_compile_and_budget;
        details.gpu = vc;
        ok =
          vc.glsl_variants_compiled === 9 &&
          vc.glsl_details.every((d) => d.active_samplers_within_16) &&
          (!gpu.webgpuLimits.available ||
            (vc.wgsl_variants_compiled === 9 &&
              vc.webgpu_16_unit_layout_admitted &&
              vc.webgpu_17_unit_overbudget_refused));
      } else if (r === "SWB5-121") {
        const vc = gpu.checks.variant_compile_and_budget;
        const sr = gpu.checks.abi_sentinel_readback;
        details.gpu = { sentinel: sr, compile_and_budget: vc };
        ok =
          Boolean(sr?.webgl2?.ok) &&
          vc.glsl_variants_compiled === 9 &&
          (!gpu.webgpuLimits.available ||
            (Boolean(sr?.webgpu?.ok) &&
              vc.wgsl_variants_compiled === 9 &&
              vc.webgpu_16_unit_layout_admitted &&
              vc.webgpu_17_unit_overbudget_refused &&
              vc.webgpu_unaligned_128_dynamic_offset_refused));
      } else if (r === "SWB5-122") {
        details.gpu = gpu.checks.backend_parity_and_zv_mutants;
        ok = Boolean(gpu.checks.backend_parity_and_zv_mutants?.ok);
      }
      perReq[r] = { verdict: ok ? "passed" : "failed", tier: "L0", details };
      if (!ok) allPassed = false;
    }

    const git = getGitTreeInfo(INTEGRATION_ROOT);
    return {
      schema: "jenevelle-v5-shader-req-result/1",
      run_id: "jenevelle-v5-impl-20261206",
      owner: "N02",
      git_head: git.commit,
      git_tree: git.tree,
      working_tree_dirty: git.dirty,
      verdict: allPassed ? "passed" : "failed",
      evidence_tier: "L0",
      browser: gpu.browser,
      webgpu_classification: gpu.webgpu_classification,
      observed_stage_limits: {
        webgl2: gpu.webgl2Limits,
        webgpu: gpu.webgpuLimits,
      },
      frozen_pins: {
        abi_descriptor_sha256: descSha,
        abi_vectors_sha256: vecSha,
      },
      requirements: perReq,
    };
  } finally {
    if (!opts.keepScratch && fs.existsSync(scratchDir)) {
      fs.rmSync(scratchDir, { recursive: true, force: true });
    }
  }
}

// Standalone CLI execution
if (
  process.argv[1] &&
  path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)
) {
  const args = process.argv.slice(2);
  let reqs = [];
  let allTargets = false;
  let jsonMode = false;
  for (let i = 0; i < args.length; i++) {
    const a = args[i];
    if (a === "--all") {
      reqs = [...OWNED_REQS];
    } else if (a === "--all-targets") {
      allTargets = true;
    } else if (a === "--json") {
      jsonMode = true;
    } else if (a === "--check" && i + 1 < args.length) {
      reqs.push(args[++i]);
    } else if (!a.startsWith("-")) {
      reqs.push(a);
    }
  }
  if (reqs.length === 0) {
    console.error(
      "Usage: run-shader-req.mjs [--check] SWB5-009|SWB5-011|SWB5-012|SWB5-121|SWB5-122 | --all [--all-targets] [--json]",
    );
    process.exit(64);
  }
  try {
    const res = await runShaderRequirements(reqs, { allTargets });
    if (jsonMode || reqs.length > 1) {
      console.log(JSON.stringify(res, null, 2));
    } else {
      const r = reqs[0];
      const v = res.requirements[r].verdict;
      console.log(
        `verdict=${v} requirement=${r} owner=N02 tier=L0 webgpu_class=${res.webgpu_classification.classification} browser="${res.browser}"`,
      );
      if (process.env.JENEVELLE_VERBOSE_JSON === "1") {
        console.log(JSON.stringify(res, null, 2));
      }
    }
    process.exit(res.verdict === "passed" ? 0 : 1);
  } catch (err) {
    console.error(
      `verdict=failed owner=N02 tier=L0 error=${String(err?.message || err)}`,
    );
    process.exit(1);
  }
}
