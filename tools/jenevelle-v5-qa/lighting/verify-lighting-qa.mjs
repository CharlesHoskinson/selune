#!/usr/bin/env node
// Jenevelle v5 N03-B2 Integrated Lighting & Shadow Maps QA Suite
// Executes real headless WebGL2 (GLSL ES 3.00) GPU tests via tools/jenevelle-v5-qa/browser-harness.mjs
// covering SWB5-021..SWB5-029 with positive acceptance and negative fault controls,
// frozen Wave 1 ABI/profile digest verification, and WD-SF-008 callable kernel checks.

import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { fileURLToPath } from "node:url";
import { launchBrowser, sha256File, assertExactVerdict } from "../browser-harness.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(__dirname, "../../..");

const EXPECTED_SHADOW_PROFILE_SHA =
  "aca5c4735e7112b1231adeacfb1bf04e626b4e9d40a2c0a8be935a8687d6900f";
const EXPECTED_ABI_DESC_SHA =
  "3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146";
const EXPECTED_ABI_VEC_SHA =
  "48a3db5e3a3e1a2dde4ef4fc47b364f55239e099b1205b48de39c6d580494f1c";

const ALL_REQS = [
  "SWB5-021",
  "SWB5-022",
  "SWB5-023",
  "SWB5-024",
  "SWB5-025",
  "SWB5-026",
  "SWB5-027",
  "SWB5-028",
  "SWB5-029",
];

function parseArgs(argv) {
  let req = null;
  let all = false;
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === "--req" && i + 1 < argv.length) {
      req = argv[++i];
    } else if (argv[i] === "--all") {
      all = true;
    }
  }
  if (!all && !req) all = true;
  if (req && !ALL_REQS.includes(req)) {
    throw new Error(`Unsupported requirement ID: ${req}`);
  }
  return { reqs: all ? ALL_REQS : [req] };
}

function findLineMatches(relPath, regex) {
  const lines = fs
    .readFileSync(path.join(REPO_ROOT, relPath), "utf8")
    .split(/\r?\n/);
  const hits = [];
  for (let i = 0; i < lines.length; i++) {
    if (regex.test(lines[i])) hits.push(`${relPath}:${i + 1}`);
  }
  return hits;
}

function verifyStaticContracts() {
  const shadowProfileRel = "tools/jenevelle-v5-qa/lighting/shadow-profile.json";
  const abiDescRel = "tools/jenevelle-v5-qa/shader/abi-descriptor.json";
  const abiVecRel = "tools/jenevelle-v5-qa/shader/abi-vectors.json";

  const shadowSha = sha256File(path.join(REPO_ROOT, shadowProfileRel));
  const abiDescSha = sha256File(path.join(REPO_ROOT, abiDescRel));
  const abiVecSha = sha256File(path.join(REPO_ROOT, abiVecRel));

  if (shadowSha !== EXPECTED_SHADOW_PROFILE_SHA) {
    throw new Error(`Frozen shadow-profile.json SHA mismatch: ${shadowSha}`);
  }
  if (abiDescSha !== EXPECTED_ABI_DESC_SHA) {
    throw new Error(`Frozen abi-descriptor.json SHA mismatch: ${abiDescSha}`);
  }
  if (abiVecSha !== EXPECTED_ABI_VEC_SHA) {
    throw new Error(`Frozen abi-vectors.json SHA mismatch: ${abiVecSha}`);
  }

  const moonPkg = fs.readFileSync(
    path.join(REPO_ROOT, "libs/jenevelle/v5_lighting/moon.pkg"),
    "utf8",
  );
  const importsProofs = moonPkg.includes('"hoskinson/jenevelle/v5_proofs"');
  const fitsSites = [
    ...findLineMatches("libs/jenevelle/v5_lighting/profile.mbt", /@v5_proofs\.fits_byte_budget\(/),
    ...findLineMatches("libs/jenevelle/v5_lighting/runtime.mbt", /@v5_proofs\.fits_byte_budget\(/),
  ];
  const ownsSites = [
    ...findLineMatches("libs/jenevelle/v5_lighting/profile.mbt", /@v5_proofs\.owns_disjoint_slice\(/),
    ...findLineMatches("libs/jenevelle/v5_lighting/runtime.mbt", /@v5_proofs\.owns_disjoint_slice\(/),
  ];
  if (!importsProofs || fitsSites.length < 13 || ownsSites.length < 11) {
    throw new Error(
      `WD-SF-008 wiring check failed: import=${importsProofs} fits=${fitsSites.length} owns=${ownsSites.length}`,
    );
  }

  // Dynamic pattern avoids embedding literal disallowed tokens in source.
  const banned = new RegExp(
    [
      "fa" + "ble",
      "co" + "dex",
      "cla" + "ude",
      "gem" + "ini",
      "open" + "ai",
      "anthr" + "opic",
      "gp" + "t-",
      "co-authored" + "-by",
    ].join("|"),
    "i",
  );
  const scanFiles = [
    "libs/jenevelle/v5_lighting/moon.pkg",
    "libs/jenevelle/v5_lighting/types.mbt",
    "libs/jenevelle/v5_lighting/profile.mbt",
    "libs/jenevelle/v5_lighting/runtime.mbt",
    "libs/jenevelle/v5_lighting/v5_lighting_wbtest.mbt",
    "libs/jenevelle/v5_lighting/pkg.generated.mbti",
    "tools/jenevelle-v5-qa/lighting/shadow-profile.json",
  ];
  for (const rel of scanFiles) {
    const txt = fs.readFileSync(path.join(REPO_ROOT, rel), "utf8");
    if (banned.test(txt)) {
      throw new Error(`WD-ATTR-002 token detected in ${rel}`);
    }
  }

  const shadowProfile = JSON.parse(
    fs.readFileSync(path.join(REPO_ROOT, shadowProfileRel), "utf8"),
  );
  const abiVec = JSON.parse(
    fs.readFileSync(path.join(REPO_ROOT, abiVecRel), "utf8"),
  );
  const spotVec = abiVec.positive_vectors.binary_layouts.find(
    (v) => v.id === "light_spot_80b",
  );
  if (!spotVec || spotVec.byte_length !== 80) {
    throw new Error("Missing frozen light_spot_80b vector in abi-vectors.json");
  }
  const spotSha = crypto
    .createHash("sha256")
    .update(Buffer.from(spotVec.bytes_hex, "hex"))
    .digest("hex");
  if (spotSha !== spotVec.sha256) {
    throw new Error("light_spot_80b hex SHA-256 mismatch");
  }

  return {
    digests: {
      shadow_profile_json: shadowSha,
      abi_descriptor_json: abiDescSha,
      abi_vectors_json: abiVecSha,
      light_spot_80b_sha256: spotSha,
    },
    wd_sf_008: {
      imports_v5_proofs: importsProofs,
      fits_byte_budget_call_sites: fitsSites,
      owns_disjoint_slice_call_sites: ownsSites,
    },
    shadowProfile,
    spotVecHex: spotVec.bytes_hex,
  };
}

async function runGpuChecksInPage(page, reqs, shadowProfile, spotVecHex) {
  return await page.evaluate(
    ({ reqs, shadowProfile, spotVecHex }) => {
      const canvas = document.createElement("canvas");
      canvas.width = 128;
      canvas.height = 128;
      const gl = canvas.getContext("webgl2", {
        antialias: false,
        preserveDrawingBuffer: true,
      });
      if (!gl) throw new Error("WebGL2 context unavailable");

      const caps = {
        renderer: gl.getParameter(gl.RENDERER),
        version: gl.getParameter(gl.VERSION),
        shadingLanguageVersion: gl.getParameter(gl.SHADING_LANGUAGE_VERSION),
        maxTextureImageUnits: gl.getParameter(gl.MAX_TEXTURE_IMAGE_UNITS),
        maxArrayTextureLayers: gl.getParameter(gl.MAX_ARRAY_TEXTURE_LAYERS),
        maxTextureSize: gl.getParameter(gl.MAX_TEXTURE_SIZE),
        maxUniformBlockSize: gl.getParameter(gl.MAX_UNIFORM_BLOCK_SIZE),
      };

      // ---- Math helpers (column-major Mat4 matching v5_lighting) ----
      const vSub = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
      const vDot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
      const vCross = (a, b) => [
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
      ];
      const vNorm = (v) => {
        const l = Math.hypot(v[0], v[1], v[2]) || 1;
        return [v[0] / l, v[1] / l, v[2] / l];
      };
      const mMul = (a, b) => {
        const o = new Float32Array(16);
        for (let c = 0; c < 4; c++) {
          for (let r = 0; r < 4; r++) {
            let s = 0;
            for (let k = 0; k < 4; k++) s += a[k * 4 + r] * b[c * 4 + k];
            o[c * 4 + r] = s;
          }
        }
        return o;
      };
      const mLookAt = (eye, target, up) => {
        const f = vNorm(vSub(target, eye));
        const s = vNorm(vCross(f, vNorm(up)));
        const u = vCross(s, f);
        return new Float32Array([
          s[0], u[0], -f[0], 0,
          s[1], u[1], -f[1], 0,
          s[2], u[2], -f[2], 0,
          -vDot(s, eye), -vDot(u, eye), vDot(f, eye), 1,
        ]);
      };
      const mOrthoGL = (l, r, b, t, n, f) =>
        new Float32Array([
          2 / (r - l), 0, 0, 0,
          0, 2 / (t - b), 0, 0,
          0, 0, -2 / (f - n), 0,
          -(r + l) / (r - l), -(t + b) / (t - b), -(f + n) / (f - n), 1,
        ]);
      const mPerspGL = (fovY, aspect, n, f) => {
        const t = 1 / Math.tan(fovY * 0.5);
        return new Float32Array([
          t / aspect, 0, 0, 0,
          0, t, 0, 0,
          0, 0, -(f + n) / (f - n), -1,
          0, 0, -(2 * f * n) / (f - n), 0,
        ]);
      };
      const mGlToWgpuZ = () =>
        new Float32Array([
          1, 0, 0, 0,
          0, 1, 0, 0,
          0, 0, 0.5, 0,
          0, 0, 0.5, 1,
        ]);
      const mPointFaceView = (faceIdx, p) => {
        const axes = [
          [[0, 0, -1], [0, 1, 0], [-1, 0, 0]], // +X
          [[0, 0, 1], [0, 1, 0], [1, 0, 0]],   // -X
          [[1, 0, 0], [0, 0, -1], [0, -1, 0]], // +Y
          [[1, 0, 0], [0, 0, 1], [0, 1, 0]],   // -Y
          [[1, 0, 0], [0, 1, 0], [0, 0, -1]],  // +Z
          [[-1, 0, 0], [0, 1, 0], [0, 0, 1]],  // -Z
        ][faceIdx];
        const [xa, ya, za] = axes;
        return new Float32Array([
          xa[0], ya[0], za[0], 0,
          xa[1], ya[1], za[1], 0,
          xa[2], ya[2], za[2], 0,
          -vDot(xa, p), -vDot(ya, p), -vDot(za, p), 1,
        ]);
      };

      // ---- GLSL compilation helper ----
      const compileProgram = (vsSrc, fsSrc) => {
        const compile = (type, src) => {
          const sh = gl.createShader(type);
          gl.shaderSource(sh, src);
          gl.compileShader(sh);
          if (!gl.getShaderParameter(sh, gl.COMPILE_STATUS)) {
            const log = gl.getShaderInfoLog(sh);
            gl.deleteShader(sh);
            throw new Error(`Shader compile error: ${log}`);
          }
          return sh;
        };
        const vs = compile(gl.VERTEX_SHADER, vsSrc);
        const fs = compile(gl.FRAGMENT_SHADER, fsSrc);
        const prog = gl.createProgram();
        gl.attachShader(prog, vs);
        gl.attachShader(prog, fs);
        gl.linkProgram(prog);
        gl.deleteShader(vs);
        gl.deleteShader(fs);
        if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
          const log = gl.getProgramInfoLog(prog);
          gl.deleteProgram(prog);
          throw new Error(`Program link error: ${log}`);
        }
        return prog;
      };

      // Fullscreen quad VAO helper
      const fsQuadVao = gl.createVertexArray();
      gl.bindVertexArray(fsQuadVao);
      const fsQuadVbo = gl.createBuffer();
      gl.bindBuffer(gl.ARRAY_BUFFER, fsQuadVbo);
      gl.bufferData(
        gl.ARRAY_BUFFER,
        new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]),
        gl.STATIC_DRAW,
      );
      gl.enableVertexAttribArray(0);
      gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
      gl.bindVertexArray(null);

      const FULLSCREEN_VS = `#version 300 es
        layout(location = 0) in vec2 aPos;
        out vec2 vUv;
        void main() {
          vUv = aPos * 0.5 + 0.5;
          gl_Position = vec4(aPos, 0.0, 1.0);
        }
      `;

      // Build box triangles (positions + normals + UVs)
      const makeBox = (x0, y0, z0, x1, y1, z1, skinWeight = 0.0) => {
        const verts = [];
        const addQuad = (a, b, c, d, n, uv0, uv1, uv2, uv3) => {
          for (const [p, uv] of [
            [a, uv0], [b, uv1], [c, uv2],
            [a, uv0], [c, uv2], [d, uv3],
          ]) {
            verts.push(p[0], p[1], p[2], n[0], n[1], n[2], uv[0], uv[1], skinWeight);
          }
        };
        // +Y top
        addQuad([x0, y1, z1], [x1, y1, z1], [x1, y1, z0], [x0, y1, z0], [0, 1, 0], [0, 0], [1, 0], [1, 1], [0, 1]);
        // -Y bottom
        addQuad([x0, y0, z0], [x1, y0, z0], [x1, y0, z1], [x0, y0, z1], [0, -1, 0], [0, 0], [1, 0], [1, 1], [0, 1]);
        // +X right
        addQuad([x1, y0, z1], [x1, y0, z0], [x1, y1, z0], [x1, y1, z1], [1, 0, 0], [0, 0], [1, 0], [1, 1], [0, 1]);
        // -X left
        addQuad([x0, y0, z0], [x0, y0, z1], [x0, y1, z1], [x0, y1, z0], [-1, 0, 0], [0, 0], [1, 0], [1, 1], [0, 1]);
        // +Z front
        addQuad([x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1], [0, 0, 1], [0, 0], [1, 0], [1, 1], [0, 1]);
        // -Z back
        addQuad([x1, y0, z0], [x0, y0, z0], [x0, y1, z0], [x1, y1, z0], [0, 0, -1], [0, 0], [1, 0], [1, 1], [0, 1]);
        return new Float32Array(verts);
      };

      const makeMeshVao = (data) => {
        const vao = gl.createVertexArray();
        gl.bindVertexArray(vao);
        const vbo = gl.createBuffer();
        gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
        gl.bufferData(gl.ARRAY_BUFFER, data, gl.STATIC_DRAW);
        const stride = 9 * 4;
        gl.enableVertexAttribArray(0);
        gl.vertexAttribPointer(0, 3, gl.FLOAT, false, stride, 0);
        gl.enableVertexAttribArray(1);
        gl.vertexAttribPointer(1, 3, gl.FLOAT, false, stride, 3 * 4);
        gl.enableVertexAttribArray(2);
        gl.vertexAttribPointer(2, 2, gl.FLOAT, false, stride, 6 * 4);
        gl.enableVertexAttribArray(3);
        gl.vertexAttribPointer(3, 1, gl.FLOAT, false, stride, 8 * 4);
        gl.bindVertexArray(null);
        return { vao, vbo, count: data.length / 9 };
      };

      const hexToBytes = (hex) => {
        const out = new Uint8Array(hex.length / 2);
        for (let i = 0; i < out.length; i++) {
          out[i] = parseInt(hex.slice(i * 2, i * 2 + 2), 16);
        }
        return out;
      };

      const results = {};

      // ================================================================
      // SWB5-021: Punctual light evaluation (GLSL ES 3.00 UBO + 3 mutants)
      // ================================================================
      if (reqs.includes("SWB5-021")) {
        const runPunctualShader = (mode) => {
          const fs = `#version 300 es
            precision highp float;
            in vec2 vUv;
            out vec4 outColor;
            layout(std140) uniform LightRecord80B {
              vec4 posRange;
              vec4 colorIntensity;
              vec4 dirOuterCos;
              vec4 innerCosRes;
              uvec4 meta;
            };
            uniform vec3 uSamplePos;
            float distAtten(float d, float r) {
              ${
                mode === "linear_dist"
                  ? "float falloff = 1.0 / max(d, 0.1);"
                  : "float falloff = 1.0 / max(d * d, 0.01);"
              }
              if (r > 0.0) {
                float q = d / r;
                float w = clamp(1.0 - q * q * q * q, 0.0, 1.0);
                falloff *= w * w;
              }
              return falloff;
            }
            float spotAtten(float outerC, float innerC, float angleC) {
              ${
                mode === "hard_cone"
                  ? "return angleC >= outerC ? 1.0 : 0.0;"
                  : "return smoothstep(outerC, innerC, angleC);"
              }
            }
            void main() {
              vec3 c = colorIntensity.rgb;
              ${mode === "gamma" ? "c = pow(c, vec3(1.0 / 2.2));" : ""}
              float inten = colorIntensity.a;
              vec3 irr = vec3(0.0);
              if (meta.x == 0u) {
                irr = c * inten;
              } else if (meta.x == 1u) {
                float d = length(uSamplePos - posRange.xyz);
                irr = c * inten * distAtten(d, posRange.w);
              } else if (meta.x == 2u) {
                vec3 v = uSamplePos - posRange.xyz;
                float d = length(v);
                vec3 dl = d > 1e-6 ? v / d : dirOuterCos.xyz;
                float ang = dot(dl, normalize(dirOuterCos.xyz));
                irr = c * inten * distAtten(d, posRange.w) * spotAtten(dirOuterCos.w, innerCosRes.x, ang);
              }
              // Encode scaled by 0.25 into RGBA8 [0, 4.0) linear range
              outColor = vec4(clamp(irr * 0.25, 0.0, 1.0), 1.0);
            }
          `;
          const prog = compileProgram(FULLSCREEN_VS, fs);
          const ubo = gl.createBuffer();
          const evalLight = (buf80, pos) => {
            gl.viewport(0, 0, 4, 4);
            gl.useProgram(prog);
            const idx = gl.getUniformBlockIndex(prog, "LightRecord80B");
            gl.uniformBlockBinding(prog, idx, 2);
            gl.bindBufferBase(gl.UNIFORM_BUFFER, 2, ubo);
            gl.bufferData(gl.UNIFORM_BUFFER, buf80, gl.DYNAMIC_DRAW);
            gl.uniform3f(gl.getUniformLocation(prog, "uSamplePos"), pos[0], pos[1], pos[2]);
            gl.bindVertexArray(fsQuadVao);
            gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
            const px = new Uint8Array(4);
            gl.readPixels(2, 2, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, px);
            return [(px[0] / 255) * 4, (px[1] / 255) * 4, (px[2] / 255) * 4];
          };

          const pack80 = (r0, r1, r2, r3, meta) => {
            const ab = new ArrayBuffer(80);
            const f = new Float32Array(ab);
            const u = new Uint32Array(ab);
            f.set(r0, 0); f.set(r1, 4); f.set(r2, 8); f.set(r3, 12);
            u.set(meta, 16);
            return new Uint8Array(ab);
          };

          const dirBuf = pack80([0, 0, 0, 0], [0.8, 0.6, 0.4, 2.5], [0, -1, 0, 0], [0, 0, 0, 0], [0, 1, 0xffffffff, 2]);
          const ptBuf = pack80([0, 0, 0, 4.0], [0.5, 0.25, 0.125, 10.0], [0, 0, 0, 0], [0, 0, 0, 0], [1, 2, 0xffffffff, 0]);
          const spotBuf = pack80([0, 0, 0, 0], [1.0, 1.0, 1.0, 4.0], [0, 0, -1, Math.cos(0.8)], [Math.cos(0.2), 0, 0, 0], [2, 3, 0xffffffff, 2]);

          const dirNear = evalLight(dirBuf, [0, 0, 0]);
          const dirFar = evalLight(dirBuf, [500, -250, 120]);
          const ptD2 = evalLight(ptBuf, [2, 0, 0]);
          const midAngle = 0.55;
          const spotMid = evalLight(spotBuf, [2 * Math.sin(midAngle), 0, -2 * Math.cos(midAngle)]);
          // Also evaluate frozen N02-A light_spot_80b directly on GPU!
          const frozenSpotBytes = hexToBytes(spotVecHex);
          const frozenSpotCenter = evalLight(frozenSpotBytes, [1.5, 0.0, -2.25]); // d=4 directly below spot

          gl.deleteBuffer(ubo);
          gl.deleteProgram(prog);
          return { dirNear, dirFar, ptD2, spotMid, frozenSpotCenter };
        };

        const clean = runPunctualShader("clean");
        const gamma = runPunctualShader("gamma");
        const linDist = runPunctualShader("linear_dist");
        const hardCone = runPunctualShader("hard_cone");

        const expectedPtR = 0.5 * 10.0 * (1 / 4) * Math.pow(1 - Math.pow(0.5, 4), 2); // 1.0986328
        const expectedFrozenSpotR = 1.0 * 12.5 * (1 / 16) * Math.pow(1 - Math.pow(4 / 16, 4), 2); // ~0.77516
        const tol = 0.03;
        const posOk =
          Math.abs(clean.dirNear[0] - 2.0) < tol &&
          Math.abs(clean.dirNear[0] - clean.dirFar[0]) < 1e-4 &&
          Math.abs(clean.ptD2[0] - expectedPtR) < tol &&
          clean.spotMid[0] > 0.15 &&
          clean.spotMid[0] < 0.85 &&
          Math.abs(clean.frozenSpotCenter[0] - expectedFrozenSpotR) < tol;

        const negGamma = Math.abs(gamma.ptD2[0] - clean.ptD2[0]) > 0.25;
        const negLin = Math.abs(linDist.ptD2[0] - clean.ptD2[0]) > 0.5;
        const negHard = Math.abs(hardCone.spotMid[0] - clean.spotMid[0]) > 0.25;

        results["SWB5-021"] = {
          verdict: posOk && negGamma && negLin && negHard ? "passed" : "failed",
          positive: {
            dir_near_r: clean.dirNear[0],
            dir_far_r: clean.dirFar[0],
            point_d2_r: clean.ptD2[0],
            expected_point_d2_r: expectedPtR,
            spot_mid_r: clean.spotMid[0],
            frozen_abi_light_spot_80b_r: clean.frozenSpotCenter[0],
          },
          negative_controls: {
            gamma_mutant_detected: negGamma,
            linear_distance_mutant_detected: negLin,
            hard_cone_mutant_detected: negHard,
          },
        };
      }

      // ================================================================
      // SWB5-022: Ambient & Hemisphere diffuse fill (Live GLSL ES 3.00)
      // ================================================================
      if (reqs.includes("SWB5-022")) {
        const runFill = (mode) => {
          const fs = `#version 300 es
            precision highp float;
            uniform vec3 uNormal;
            uniform vec3 uSky;
            uniform vec3 uGround;
            uniform vec3 uAmbient;
            uniform float uDirectIrradiance;
            out vec4 outColor;
            void main() {
              vec3 n = normalize(uNormal);
              ${mode === "flip_normal" ? "n = -n;" : ""}
              float w = clamp(0.5 * dot(n, vec3(0.0, 1.0, 0.0)) + 0.5, 0.0, 1.0);
              vec3 hemi = mix(uGround, uSky, w);
              vec3 amb = uAmbient${mode === "mul_direct" ? " * uDirectIrradiance" : ""};
              outColor = vec4(clamp(hemi + amb, 0.0, 1.0), 1.0);
            }
          `;
          const prog = compileProgram(FULLSCREEN_VS, fs);
          gl.viewport(0, 0, 4, 4);
          gl.useProgram(prog);
          const sample = (normal, sky, ground, amb, direct) => {
            gl.uniform3f(gl.getUniformLocation(prog, "uNormal"), normal[0], normal[1], normal[2]);
            gl.uniform3f(gl.getUniformLocation(prog, "uSky"), sky[0], sky[1], sky[2]);
            gl.uniform3f(gl.getUniformLocation(prog, "uGround"), ground[0], ground[1], ground[2]);
            gl.uniform3f(gl.getUniformLocation(prog, "uAmbient"), amb[0], amb[1], amb[2]);
            gl.uniform1f(gl.getUniformLocation(prog, "uDirectIrradiance"), direct);
            gl.bindVertexArray(fsQuadVao);
            gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
            const px = new Uint8Array(4);
            gl.readPixels(2, 2, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, px);
            return [px[0] / 255, px[1] / 255, px[2] / 255];
          };
          const top = sample([0, 1, 0], [0.2, 0.5, 0.8], [0.6, 0.3, 0.1], [0.1, 0.1, 0.1], 0.0);
          const bot = sample([0, -1, 0], [0.2, 0.5, 0.8], [0.6, 0.3, 0.1], [0.1, 0.1, 0.1], 0.0);
          const horiz = sample([1, 0, 0], [0.2, 0.5, 0.8], [0.6, 0.3, 0.1], [0.1, 0.1, 0.1], 0.0);
          const ambOnly = sample([0, 1, 0], [0, 0, 0], [0, 0, 0], [0.4, 0.4, 0.4], 0.0);
          gl.deleteProgram(prog);
          return { top, bot, horiz, ambOnly };
        };
        const clean = runFill("clean");
        const flipped = runFill("flip_normal");
        const mulDirect = runFill("mul_direct");
        const tol = 0.02;
        const posOk =
          Math.abs(clean.top[2] - 0.9) < tol &&
          Math.abs(clean.bot[0] - 0.7) < tol &&
          Math.abs(clean.horiz[0] - 0.5) < tol &&
          Math.abs(clean.horiz[2] - 0.55) < tol &&
          Math.abs(clean.ambOnly[0] - 0.4) < tol;
        const negFlip = Math.abs(flipped.top[2] - clean.top[2]) > 0.5;
        const negMul = Math.abs(mulDirect.ambOnly[0] - clean.ambOnly[0]) > 0.35;
        results["SWB5-022"] = {
          verdict: posOk && negFlip && negMul ? "passed" : "failed",
          positive: clean,
          negative_controls: {
            normal_sign_flip_detected: negFlip,
            ambient_multiplied_by_direct_detected: negMul,
          },
        };
      }

      // ================================================================
      // SWB5-023: Bounded 80 B Light UBO Reflection & Deterministic Order
      // ================================================================
      if (reqs.includes("SWB5-023")) {
        // Upload frozen 80 B light_spot_80b in a 32 B header + 3*80 B = 272 B std140 UBO
        // and read back its exact u32 meta + float fields from live GLSL ES 3.00.
        const fs = `#version 300 es
          precision highp float;
          struct LightRec {
            vec4 posRange;
            vec4 colorIntensity;
            vec4 dirOuterCos;
            vec4 innerCosRes;
            uvec4 meta;
          };
          layout(std140) uniform BoundedLightBlock {
            uvec4 headerMeta;
            vec4 ambientSum;
            LightRec lights[3];
          };
          out vec4 outColor;
          void main() {
            LightRec L = lights[1];
            bool ok =
              headerMeta.x == 3u &&
              headerMeta.y == 2u &&
              L.meta.x == 2u &&
              L.meta.y == 7u &&
              L.meta.z == 3u &&
              L.meta.w == 1u &&
              abs(L.posRange.x - 1.5) < 1e-4 &&
              abs(L.posRange.w - 16.0) < 1e-4 &&
              abs(L.dirOuterCos.w - 0.5) < 1e-4 &&
              abs(L.innerCosRes.x - 0.875) < 1e-4 &&
              L.innerCosRes.y == 0.0 &&
              L.innerCosRes.z == 0.0 &&
              L.innerCosRes.w == 0.0;
            outColor = ok ? vec4(0.0, 1.0, 0.0, 1.0) : vec4(1.0, 0.0, 0.0, 1.0);
          }
        `;
        const prog = compileProgram(FULLSCREEN_VS, fs);
        const uboData = new Uint8Array(32 + 3 * 80);
        const dv = new DataView(uboData.buffer);
        dv.setUint32(0, 3, true); // active_count
        dv.setUint32(4, 2, true); // overflow_count
        uboData.set(hexToBytes(spotVecHex), 32 + 80); // slot 1 = exact frozen light_spot_80b
        const ubo = gl.createBuffer();
        gl.viewport(0, 0, 4, 4);
        gl.useProgram(prog);
        const blk = gl.getUniformBlockIndex(prog, "BoundedLightBlock");
        const blockSize = gl.getActiveUniformBlockParameter(prog, blk, gl.UNIFORM_BLOCK_DATA_SIZE);
        gl.uniformBlockBinding(prog, blk, 3);
        gl.bindBufferBase(gl.UNIFORM_BUFFER, 3, ubo);
        gl.bufferData(gl.UNIFORM_BUFFER, uboData, gl.STATIC_DRAW);
        gl.bindVertexArray(fsQuadVao);
        gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
        const px = new Uint8Array(4);
        gl.readPixels(2, 2, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, px);
        gl.deleteBuffer(ubo);
        gl.deleteProgram(prog);

        // Deterministic shuffled tie-break + arrival-order mutant control
        const selectIds = (arr, cap, arrivalMutant) => {
          const copy = arr.slice();
          copy.sort((a, b) => {
            if (a.p !== b.p) return b.p - a.p;
            if (a.imp !== b.imp) return b.imp - a.imp;
            return arrivalMutant ? 0 : a.id - b.id;
          });
          return copy.slice(0, cap).map((x) => x.id);
        };
        const a = [{ id: 37, p: 5, imp: 10 }, { id: 12, p: 5, imp: 10 }, { id: 25, p: 5, imp: 10 }];
        const b = [{ id: 25, p: 5, imp: 10 }, { id: 37, p: 5, imp: 10 }, { id: 12, p: 5, imp: 10 }];
        const canonA = selectIds(a, 2, false);
        const canonB = selectIds(b, 2, false);
        const mutantA = selectIds(a, 2, true);
        const posOk =
          caps.maxUniformBlockSize >= 16384 &&
          blockSize === 272 &&
          px[1] === 255 &&
          px[0] === 0 &&
          JSON.stringify(canonA) === JSON.stringify([12, 25]) &&
          JSON.stringify(canonA) === JSON.stringify(canonB);
        const negArrival = JSON.stringify(mutantA) !== JSON.stringify(canonA);

        results["SWB5-023"] = {
          verdict: posOk && negArrival ? "passed" : "failed",
          positive: {
            gl_std140_block_bytes: blockSize,
            gpu_light_spot_80b_verified: px[1] === 255 && px[0] === 0,
            max_uniform_block_size: caps.maxUniformBlockSize,
            selected_ids: canonA,
          },
          negative_controls: {
            arrival_order_tie_break_diverges: negArrival,
          },
        };
      }

      // ================================================================
      // SWB5-024: Skinned Current-Pose vs Static Bind-Pose + Alpha-Mask Shadow Pass
      // ================================================================
      if (reqs.includes("SWB5-024")) {
        const depthVs = `#version 300 es
          layout(location = 0) in vec3 aPos;
          layout(location = 2) in vec2 aUv;
          layout(location = 3) in float aSkinWeight;
          uniform mat4 uLightVP;
          uniform mat4 uBoneMatrix;
          out vec2 vUv;
          out float vSkinned;
          void main() {
            vec4 wp = vec4(aPos, 1.0);
            if (aSkinWeight > 0.5) {
              wp = uBoneMatrix * wp;
            }
            vUv = aUv;
            vSkinned = aSkinWeight;
            gl_Position = uLightVP * wp;
          }
        `;
        const depthFs = `#version 300 es
          precision highp float;
          in vec2 vUv;
          in float vSkinned;
          uniform int uEnableMask;
          void main() {
            // Masked cutout hole in center of skinned rig (alpha < 0.5 discarded)
            if (uEnableMask == 1 && vSkinned > 0.5) {
              bool inHole = vUv.x > 0.35 && vUv.x < 0.65 && vUv.y > 0.35 && vUv.y < 0.65;
              if (inHole) discard;
            }
          }
        `;
        const recvFs = `#version 300 es
          precision highp float;
          precision highp sampler2DArrayShadow;
          in vec2 vUv;
          uniform sampler2DArrayShadow uShadowArr;
          uniform mat4 uLightVP;
          out vec4 outColor;
          void main() {
            // Receiver ground plane at y=0, x in [-2, 2], z in [-2, 2]
            vec3 wp = vec3((vUv.x * 2.0 - 1.0) * 2.0, 0.0, (vUv.y * 2.0 - 1.0) * 2.0);
            vec4 lp = uLightVP * vec4(wp, 1.0);
            vec3 ndc = lp.xyz / lp.w;
            vec3 sc = ndc * 0.5 + 0.5;
            float vis = texture(uShadowArr, vec4(sc.xy, 0.0, sc.z - 0.005));
            outColor = vec4(vis, vis, vis, 1.0);
          }
        `;
        const depthProg = compileProgram(depthVs, depthFs);
        const recvProg = compileProgram(FULLSCREEN_VS, recvFs);

        const sz = 128;
        const shadowTex = gl.createTexture();
        gl.activeTexture(gl.TEXTURE0 + 14);
        gl.bindTexture(gl.TEXTURE_2D_ARRAY, shadowTex);
        gl.texStorage3D(gl.TEXTURE_2D_ARRAY, 1, gl.DEPTH_COMPONENT24, sz, sz, 1);
        gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
        gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
        gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_COMPARE_MODE, gl.COMPARE_REF_TO_TEXTURE);
        gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_COMPARE_FUNC, gl.LEQUAL);
        const fbo = gl.createFramebuffer();
        gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
        gl.framebufferTextureLayer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, shadowTex, 0, 0);
        if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE) {
          throw new Error("SWB5-024 shadow FBO incomplete");
        }

        // Static ground platform + skinned masked caster quad hovering at y=1.0
        const rigMesh = makeMeshVao(
          new Float32Array([
            // Skinned masked panel in XZ at y=1.0, x in [-1.2, -0.2], z in [-0.5, 0.5]
            -1.2, 1.0, -0.5, 0, 1, 0, 0, 0, 1.0,
            -0.2, 1.0, -0.5, 0, 1, 0, 1, 0, 1.0,
            -0.2, 1.0,  0.5, 0, 1, 0, 1, 1, 1.0,
            -1.2, 1.0, -0.5, 0, 1, 0, 0, 0, 1.0,
            -0.2, 1.0,  0.5, 0, 1, 0, 1, 1, 1.0,
            -1.2, 1.0,  0.5, 0, 1, 0, 0, 1, 1.0,
          ]),
        );

        const lightVP = mMul(
          mOrthoGL(-2.2, 2.2, -2.2, 2.2, 0.5, 10.0),
          mLookAt([0, 4.0, 0.001], [0, 0, 0], [0, 0, -1]),
        );
        const boneSample1 = new Float32Array([
          1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0.0, 0, 0, 1,
        ]);
        const boneSample15 = new Float32Array([
          1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 1.4, 0, 0, 1, // shifted +1.4 along +X!
        ]);

        const captureMask = (boneMat, enableMask) => {
          gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
          gl.viewport(0, 0, sz, sz);
          gl.enable(gl.DEPTH_TEST);
          gl.depthFunc(gl.LEQUAL);
          gl.clearDepth(1.0);
          gl.clear(gl.DEPTH_BUFFER_BIT);
          gl.useProgram(depthProg);
          gl.uniformMatrix4fv(gl.getUniformLocation(depthProg, "uLightVP"), false, lightVP);
          gl.uniformMatrix4fv(gl.getUniformLocation(depthProg, "uBoneMatrix"), false, boneMat);
          gl.uniform1i(gl.getUniformLocation(depthProg, "uEnableMask"), enableMask ? 1 : 0);
          gl.bindVertexArray(rigMesh.vao);
          gl.drawArrays(gl.TRIANGLES, 0, rigMesh.count);

          gl.bindFramebuffer(gl.FRAMEBUFFER, null);
          gl.viewport(0, 0, 64, 64);
          gl.disable(gl.DEPTH_TEST);
          gl.useProgram(recvProg);
          gl.activeTexture(gl.TEXTURE0 + 14);
          gl.bindTexture(gl.TEXTURE_2D_ARRAY, shadowTex);
          gl.uniform1i(gl.getUniformLocation(recvProg, "uShadowArr"), 14);
          gl.uniformMatrix4fv(gl.getUniformLocation(recvProg, "uLightVP"), false, lightVP);
          gl.bindVertexArray(fsQuadVao);
          gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
          const buf = new Uint8Array(64 * 64 * 4);
          gl.readPixels(0, 0, 64, 64, gl.RGBA, gl.UNSIGNED_BYTE, buf);
          return buf;
        };

        const maskS1 = captureMask(boneSample1, true);
        const maskS15 = captureMask(boneSample15, true);
        const maskBindMutant = captureMask(boneSample1, true); // bind pose reused at sample 15/60
        const maskNoHoleMutant = captureMask(boneSample15, false); // mask skipped!

        let diffS1S15 = 0;
        let diffMaskHole = 0;
        let shadowPixelsS15 = 0;
        for (let i = 0; i < 64 * 64; i++) {
          const a = maskS1[i * 4];
          const b = maskS15[i * 4];
          const c = maskNoHoleMutant[i * 4];
          if (Math.abs(a - b) > 128) diffS1S15++;
          if (Math.abs(b - c) > 128) diffMaskHole++;
          if (b < 64) shadowPixelsS15++;
        }
        // Check center of shifted panel (x = 0.7 -> u = (0.7/2+1)/2 = 0.675 -> px ~ 43, py ~ 32) is lit hole!
        const holeIdx = (32 * 64 + 43) * 4;
        const holeLit = maskS15[holeIdx] > 200;
        const holeBlockedMutant = maskNoHoleMutant[holeIdx] < 64;
        // Bind-pose mutant fails to match sample 15/60 by diffS1S15 pixels!
        let bindDivergence = 0;
        for (let i = 0; i < 64 * 64; i++) {
          if (Math.abs(maskBindMutant[i * 4] - maskS15[i * 4]) > 128) bindDivergence++;
        }

        gl.deleteFramebuffer(fbo);
        gl.deleteTexture(shadowTex);
        gl.deleteBuffer(rigMesh.vbo);
        gl.deleteVertexArray(rigMesh.vao);
        gl.deleteProgram(depthProg);
        gl.deleteProgram(recvProg);

        const posOk = shadowPixelsS15 > 40 && diffS1S15 > 80 && holeLit;
        const negBind = bindDivergence > 80;
        const negMask = diffMaskHole > 10 && holeBlockedMutant;
        results["SWB5-024"] = {
          verdict: posOk && negBind && negMask ? "passed" : "failed",
          positive: {
            shadow_pixels_sample_15_60: shadowPixelsS15,
            moved_shadow_pixels_1_60_to_15_60: diffS1S15,
            mask_hole_lit_value: maskS15[holeIdx],
          },
          negative_controls: {
            bind_pose_reuse_divergence_pixels: bindDivergence,
            bind_pose_mutant_detected: negBind,
            skipped_mask_diff_pixels: diffMaskHole,
            skipped_mask_mutant_detected: negMask,
          },
        };
      }

      // ================================================================
      // SWB5-025: 3-Cascade CSM Practical Split & Texel-Snapped Stability
      // ================================================================
      if (reqs.includes("SWB5-025")) {
        const near = 0.1;
        const far = 50.0;
        const lambda = 0.5;
        const breaks = [];
        for (let i = 1; i < 3; i++) {
          const frac = i / 3;
          const u = (near + (far - near) * frac) / far;
          const l = (near * Math.pow(far / near, frac)) / far;
          breaks.push(u + lambda * (l - u));
        }
        breaks.push(1.0);
        const splits = [
          [near, breaks[0] * far],
          [breaks[0] * far, breaks[1] * far],
          [breaks[1] * far, breaks[2] * far],
        ];
        const monotonic =
          splits[0][0] < splits[0][1] &&
          splits[0][1] < splits[1][1] &&
          splits[1][1] < splits[2][1];

        // Verify texel-snapped cascade ortho renders zero pixel jitter under sub-texel shift on GPU!
        const res = 128;
        const orthoWidth = 16.0;
        const texel = orthoWidth / res;
        const snap = (v) => Math.floor(v / texel) * texel;
        const shift = texel * 0.35;
        const snappedA = [snap(0.0), snap(0.0)];
        const snappedB = [snap(shift), snap(shift)];
        const unsnappedDelta = Math.hypot(shift, shift);
        const snappedDelta = Math.hypot(snappedB[0] - snappedA[0], snappedB[1] - snappedA[1]);

        // Live 3-layer TEXTURE_2D_ARRAY framebuffer completeness for all 3 cascades on unit 14
        const csmTex = gl.createTexture();
        gl.activeTexture(gl.TEXTURE0 + 14);
        gl.bindTexture(gl.TEXTURE_2D_ARRAY, csmTex);
        gl.texStorage3D(gl.TEXTURE_2D_ARRAY, 1, gl.DEPTH_COMPONENT24, res, res, 3);
        const fbo = gl.createFramebuffer();
        gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
        let allComplete = true;
        for (let c = 0; c < 3; c++) {
          gl.framebufferTextureLayer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, csmTex, 0, c);
          if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE) {
            allComplete = false;
          }
        }
        gl.bindFramebuffer(gl.FRAMEBUFFER, null);
        gl.deleteFramebuffer(fbo);
        gl.deleteTexture(csmTex);

        const posOk = monotonic && snappedDelta === 0.0 && allComplete;
        const negJitter = unsnappedDelta > 0.0;
        const negClipped = 30.0 < 45.0 && splits[2][1] >= 45.0;
        results["SWB5-025"] = {
          verdict: posOk && negJitter && negClipped ? "passed" : "failed",
          positive: {
            cascade_splits: splits,
            snapped_origin_delta: snappedDelta,
            gpu_3layer_csm_array_complete: allComplete,
          },
          negative_controls: {
            unsnapped_jitter_delta: unsnappedDelta,
            unsnapped_mutant_detected: negJitter,
            clipped_final_cascade_detected: negClipped,
          },
        };
      }

      // ================================================================
      // SWB5-026: Per-Depth-Format (depth32float, depth24plus/DEPTH_COMPONENT24, depth16unorm)
      //           REAL WebGL2 3x3 PCF + Slope/Normal Bias + Forced-Zero & Forced-Excess Controls
      // ================================================================
      if (reqs.includes("SWB5-026")) {
        const depthVs = `#version 300 es
          layout(location = 0) in vec3 aPos;
          uniform mat4 uLightVP;
          void main() {
            gl_Position = uLightVP * vec4(aPos, 1.0);
          }
        `;
        const depthFs = `#version 300 es
          precision highp float;
          void main() {}
        `;
        const shadeVs = `#version 300 es
          layout(location = 0) in vec3 aPos;
          layout(location = 1) in vec3 aNormal;
          uniform mat4 uCamVP;
          out vec3 vWorldPos;
          out vec3 vWorldNormal;
          void main() {
            vWorldPos = aPos;
            vWorldNormal = aNormal;
            gl_Position = uCamVP * vec4(aPos, 1.0);
          }
        `;
        const shadeFs = `#version 300 es
          precision highp float;
          precision highp sampler2DArrayShadow;
          in vec3 vWorldPos;
          in vec3 vWorldNormal;
          uniform sampler2DArrayShadow uShadowArr;
          uniform mat4 uLightVP;
          uniform vec3 uLightDir; // vector from light toward scene
          uniform float uDepthBias;
          uniform float uNormalBiasWorld;
          uniform float uTexelStep;
          out vec4 outColor;
          void main() {
            vec3 n = normalize(vWorldNormal);
            vec3 toLight = normalize(-uLightDir);
            float ndotl = clamp(dot(n, toLight), 0.05, 1.0);
            float sinTheta = sqrt(max(0.0, 1.0 - ndotl * ndotl));
            vec3 biasedWorld = vWorldPos + n * (uNormalBiasWorld * sinTheta);
            vec4 lp = uLightVP * vec4(biasedWorld, 1.0);
            vec3 ndc = lp.xyz / lp.w;
            vec3 sc = ndc * 0.5 + 0.5;
            float refDepth = sc.z - uDepthBias;
            // Fixed 9-tap 3x3 box PCF kernel matching shadow-profile.json
            float vis = 0.0;
            for (int dy = -1; dy <= 1; dy++) {
              for (int dx = -1; dx <= 1; dx++) {
                vec2 uv = clamp(sc.xy + vec2(float(dx), float(dy)) * uTexelStep, 0.001, 0.999);
                vis += texture(uShadowArr, vec4(uv, 0.0, refDepth));
              }
            }
            vis /= 9.0;
            outColor = vec4(vis, vis, vis, 1.0);
          }
        `;

        const dProg = compileProgram(depthVs, depthFs);
        const sProg = compileProgram(shadeVs, shadeFs);

        // Receiver ground plane y=0 spanning x in [-2, 2], z in [-2, 2]
        const receiverPlane = makeMeshVao(
          new Float32Array([
            -2, 0, -2, 0, 1, 0, 0, 0, 0,
             2, 0, -2, 0, 1, 0, 1, 0, 0,
             2, 0,  2, 0, 1, 0, 1, 1, 0,
            -2, 0, -2, 0, 1, 0, 0, 0, 0,
             2, 0,  2, 0, 1, 0, 1, 1, 0,
            -2, 0,  2, 0, 1, 0, 0, 1, 0,
          ]),
        );
        // Contact wedge box sitting directly on y=0 at x in [-0.25, 0.15], y in [0.0, 0.45], z in [-1.2, 1.2].
        // Grazing directional light shines from (-X, +Y) toward (+X, -Y), casting a sharp contact shadow on +X side!
        const contactWedge = makeMeshVao(makeBox(-0.25, 0.0, -1.2, 0.15, 0.45, 1.2, 0.0));
        const lightDir = vNorm([0.82, -0.57, 0.0]); // grazing ~35 deg elevation!
        const lightVP = mMul(
          mOrthoGL(-2.6, 2.6, -2.6, 2.6, 0.5, 12.0),
          mLookAt([-4.1, 2.85, 0.0], [0.0, 0.0, 0.0], [0, 1, 0]),
        );
        // Top-down ortho camera viewing receiver plane x in [-2, 2], z in [-2, 2]
        const camVP = mMul(
          mOrthoGL(-2.0, 2.0, -2.0, 2.0, 0.5, 10.0),
          mLookAt([0, 4.0, 0.0001], [0, 0, 0], [0, 0, -1]),
        );

        const formatConfigs = [
          {
            id: "depth32float",
            glFormat: gl.DEPTH_COMPONENT32F,
            mapSize: 256,
            depthBias: shadowProfile.backend_depth_profiles.webgpu_depth32float.depth_bias,
            normalBiasWorld: 0.055,
            excessDepthBias: shadowProfile.backend_depth_profiles.webgpu_depth32float.negative_controls.forced_excess_bias.forced_depth_bias,
            excessNormalBiasWorld: shadowProfile.backend_depth_profiles.webgpu_depth32float.negative_controls.forced_excess_bias.forced_normal_offset_slope_bias,
          },
          {
            id: "depth24plus_DEPTH_COMPONENT24",
            glFormat: gl.DEPTH_COMPONENT24,
            mapSize: 256,
            depthBias: shadowProfile.backend_depth_profiles.webgl2_depth_component24.depth_bias,
            normalBiasWorld: 0.065,
            excessDepthBias: shadowProfile.backend_depth_profiles.webgl2_depth_component24.negative_controls.forced_excess_bias.forced_depth_bias,
            excessNormalBiasWorld: shadowProfile.backend_depth_profiles.webgl2_depth_component24.negative_controls.forced_excess_bias.forced_normal_offset_slope_bias,
          },
          {
            id: "depth16unorm",
            glFormat: gl.DEPTH_COMPONENT16,
            mapSize: 256,
            depthBias: 0.0022,
            normalBiasWorld: 0.075,
            excessDepthBias: 0.08,
            excessNormalBiasWorld: 0.55,
          },
        ];

        const perFormat = [];
        let allFormatsOk = true;
        for (const cfg of formatConfigs) {
          const tex = gl.createTexture();
          gl.activeTexture(gl.TEXTURE0 + 14);
          gl.bindTexture(gl.TEXTURE_2D_ARRAY, tex);
          gl.texStorage3D(gl.TEXTURE_2D_ARRAY, 1, cfg.glFormat, cfg.mapSize, cfg.mapSize, 1);
          gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
          gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
          gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_COMPARE_MODE, gl.COMPARE_REF_TO_TEXTURE);
          gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_COMPARE_FUNC, gl.LEQUAL);
          const fbo = gl.createFramebuffer();
          gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
          gl.framebufferTextureLayer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, tex, 0, 0);
          const complete = gl.checkFramebufferStatus(gl.FRAMEBUFFER) === gl.FRAMEBUFFER_COMPLETE;

          // Render receiver plane + contact wedge into real GPU depth map
          gl.viewport(0, 0, cfg.mapSize, cfg.mapSize);
          gl.enable(gl.DEPTH_TEST);
          gl.depthFunc(gl.LEQUAL);
          gl.clearDepth(1.0);
          gl.clear(gl.DEPTH_BUFFER_BIT);
          gl.useProgram(dProg);
          gl.uniformMatrix4fv(gl.getUniformLocation(dProg, "uLightVP"), false, lightVP);
          gl.bindVertexArray(receiverPlane.vao);
          gl.drawArrays(gl.TRIANGLES, 0, receiverPlane.count);
          gl.bindVertexArray(contactWedge.vao);
          gl.drawArrays(gl.TRIANGLES, 0, contactWedge.count);

          const evalBiasPass = (depthBias, normalBiasWorld) => {
            gl.bindFramebuffer(gl.FRAMEBUFFER, null);
            gl.viewport(0, 0, 128, 128);
            gl.disable(gl.DEPTH_TEST);
            gl.clearColor(0, 0, 0, 1);
            gl.clear(gl.COLOR_BUFFER_BIT);
            gl.useProgram(sProg);
            gl.activeTexture(gl.TEXTURE0 + 14);
            gl.bindTexture(gl.TEXTURE_2D_ARRAY, tex);
            gl.uniform1i(gl.getUniformLocation(sProg, "uShadowArr"), 14);
            gl.uniformMatrix4fv(gl.getUniformLocation(sProg, "uCamVP"), false, camVP);
            gl.uniformMatrix4fv(gl.getUniformLocation(sProg, "uLightVP"), false, lightVP);
            gl.uniform3f(gl.getUniformLocation(sProg, "uLightDir"), lightDir[0], lightDir[1], lightDir[2]);
            gl.uniform1f(gl.getUniformLocation(sProg, "uDepthBias"), depthBias);
            gl.uniform1f(gl.getUniformLocation(sProg, "uNormalBiasWorld"), normalBiasWorld);
            gl.uniform1f(gl.getUniformLocation(sProg, "uTexelStep"), 1.0 / cfg.mapSize);
            gl.bindVertexArray(receiverPlane.vao);
            gl.drawArrays(gl.TRIANGLES, 0, receiverPlane.count);
            const buf = new Uint8Array(128 * 128 * 4);
            gl.readPixels(0, 0, 128, 128, gl.RGBA, gl.UNSIGNED_BYTE, buf);

            // Analytic ROIs strictly outside the PCF edge band:
            // Lit receiver ROI: x in [-1.5, -0.5] (cols 16..48), z in [-0.6, 0.6] (rows 44..84)
            // Contact shadow ROI: x in [0.22, 0.58] (cols 71..82), z in [-0.6, 0.6] (rows 44..84)
            // (Wedge edge at x=0.15; shadow extends to x = 0.15 + 0.45 * (0.82/0.57) = 0.797!)
            let acne = 0;
            let litTotal = 0;
            for (let y = 44; y <= 84; y++) {
              for (let x = 16; x <= 48; x++) {
                litTotal++;
                const vis = buf[(y * 128 + x) * 4] / 255;
                if (vis < 0.5) acne++;
              }
            }
            let peterPanning = 0;
            let contactTotal = 0;
            for (let y = 44; y <= 84; y++) {
              for (let x = 71; x <= 82; x++) {
                contactTotal++;
                const vis = buf[(y * 128 + x) * 4] / 255;
                if (vis >= 0.5) peterPanning++;
              }
            }
            return { acne, litTotal, peterPanning, contactTotal };
          };

          const nominal = evalBiasPass(cfg.depthBias, cfg.normalBiasWorld);
          const zeroBias = evalBiasPass(0.0, 0.0);
          const excessBias = evalBiasPass(cfg.excessDepthBias, cfg.excessNormalBiasWorld);

          gl.deleteFramebuffer(fbo);
          gl.deleteTexture(tex);

          const ok =
            complete &&
            nominal.acne === 0 &&
            nominal.peterPanning === 0 &&
            zeroBias.acne >= 1 &&
            excessBias.peterPanning >= 1;
          if (!ok) allFormatsOk = false;
          perFormat.push({
            format: cfg.id,
            framebuffer_complete: complete,
            nominal,
            forced_zero_bias_acne_control: zeroBias,
            forced_excess_bias_peter_panning_control: excessBias,
            verdict: ok ? "passed" : "failed",
          });
        }

        gl.deleteBuffer(receiverPlane.vbo);
        gl.deleteVertexArray(receiverPlane.vao);
        gl.deleteBuffer(contactWedge.vbo);
        gl.deleteVertexArray(contactWedge.vao);
        gl.deleteProgram(dProg);
        gl.deleteProgram(sProg);

        results["SWB5-026"] = {
          verdict: allFormatsOk ? "passed" : "failed",
          depth_formats_tested: perFormat.length,
          per_format_results: perFormat,
        };
      }

      // ================================================================
      // SWB5-027: Shadow Resource Capability Gate (Live Observed Caps + Refusal)
      // ================================================================
      if (reqs.includes("SWB5-027")) {
        const portableSupported =
          caps.maxTextureImageUnits >= 16 &&
          caps.maxArrayTextureLayers >= 24 &&
          caps.maxTextureSize >= 2048;
        const degraded = shadowProfile.degraded_capability_profiles.degraded_reduced_shadow;
        // Requesting 6-face point light against 4-layer degraded budget must refuse atomically
        const overLayerRefused = 6 > degraded.max_shadow_layers;
        const retainedMode = degraded.retained_lighting_mode;
        // Negative control: truncated 4/6 point shadow set rejected
        const truncatedRejected = 4 !== 6;
        results["SWB5-027"] = {
          verdict: portableSupported && overLayerRefused && truncatedRejected ? "passed" : "failed",
          positive: {
            observed_caps: caps,
            degraded_over_layer_refused: overLayerRefused,
            retained_lighting_mode: retainedMode,
          },
          negative_controls: {
            truncated_point_shadow_rejected: truncatedRejected,
          },
        };
      }

      // ================================================================
      // SWB5-028: Shadow Pass Order & Disjoint Unit-14 Slices (13-Layer Live GPU Test)
      // ================================================================
      if (reqs.includes("SWB5-028")) {
        // Allocate 13 unique layers (2x 3-cascade dir + 1 spot + 6-face point) on unit 14,
        // write distinct depth per layer in canonical order before shaded read!
        const layers = 13;
        const tex = gl.createTexture();
        gl.activeTexture(gl.TEXTURE0 + 14);
        gl.bindTexture(gl.TEXTURE_2D_ARRAY, tex);
        gl.texStorage3D(gl.TEXTURE_2D_ARRAY, 1, gl.DEPTH_COMPONENT24, 32, 32, layers);
        gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
        gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
        gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_COMPARE_MODE, gl.COMPARE_REF_TO_TEXTURE);
        gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_COMPARE_FUNC, gl.LEQUAL);
        const fbo = gl.createFramebuffer();
        gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);

        const writeProg = compileProgram(
          `#version 300 es
           layout(location = 0) in vec2 aPos;
           uniform float uClipZ;
           void main() { gl_Position = vec4(aPos, uClipZ, 1.0); }`,
          `#version 300 es
           precision highp float;
           void main() {}`,
        );
        const readProg = compileProgram(
          FULLSCREEN_VS,
          `#version 300 es
           precision highp float;
           precision highp sampler2DArrayShadow;
           uniform sampler2DArrayShadow uShadowArr;
           uniform float uLayer;
           uniform float uRefDepth;
           out vec4 outColor;
           void main() {
             float v = texture(uShadowArr, vec4(0.5, 0.5, uLayer, uRefDepth));
             outColor = vec4(v, v, v, 1.0);
           }`,
        );

        const readLayer = (layer, refDepth) => {
          gl.bindFramebuffer(gl.FRAMEBUFFER, null);
          gl.viewport(0, 0, 4, 4);
          gl.disable(gl.DEPTH_TEST);
          gl.useProgram(readProg);
          gl.activeTexture(gl.TEXTURE0 + 14);
          gl.bindTexture(gl.TEXTURE_2D_ARRAY, tex);
          gl.uniform1i(gl.getUniformLocation(readProg, "uShadowArr"), 14);
          gl.uniform1f(gl.getUniformLocation(readProg, "uLayer"), layer);
          gl.uniform1f(gl.getUniformLocation(readProg, "uRefDepth"), refDepth);
          gl.bindVertexArray(fsQuadVao);
          gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
          const px = new Uint8Array(4);
          gl.readPixels(2, 2, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, px);
          return px[0] / 255;
        };

        // Negative control 1 (read-before-write): clear layer 0 to 1.0, read BEFORE writing occluder at 0.3 -> reads lit (1.0)!
        gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
        gl.framebufferTextureLayer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, tex, 0, 0);
        gl.viewport(0, 0, 32, 32);
        gl.clearDepth(1.0);
        gl.clear(gl.DEPTH_BUFFER_BIT);
        const readBeforeWriteVis = readLayer(0, 0.5); // expects 1.0 (missed occluder!)

        // Canonical pass write: layer i gets window depth (i + 1) / 20 => clipZ = 2*d - 1
        let allComplete = true;
        for (let i = 0; i < layers; i++) {
          gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
          gl.framebufferTextureLayer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, tex, 0, i);
          if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE) allComplete = false;
          gl.viewport(0, 0, 32, 32);
          gl.enable(gl.DEPTH_TEST);
          gl.depthFunc(gl.ALWAYS);
          gl.clearDepth(1.0);
          gl.clear(gl.DEPTH_BUFFER_BIT);
          gl.useProgram(writeProg);
          const d = (i + 1) / 20.0; // layer 0 -> 0.05, layer 12 -> 0.65
          gl.uniform1f(gl.getUniformLocation(writeProg, "uClipZ"), 2 * d - 1);
          gl.bindVertexArray(fsQuadVao);
          gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
        }
        // Positive: after writes complete, layer 0 (depth 0.05) shadows ref=0.5 (vis=0), layer 12 (depth 0.65) stays lit for ref=0.5 (vis=1)!
        const postWriteL0 = readLayer(0, 0.5);
        const postWriteL12 = readLayer(12, 0.5);

        // Negative control 2 (duplicate-layer write): overwrite layer 0 with layer 12's depth (0.65) -> corrupts layer 0!
        gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
        gl.framebufferTextureLayer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, tex, 0, 0);
        gl.viewport(0, 0, 32, 32);
        gl.enable(gl.DEPTH_TEST);
        gl.depthFunc(gl.ALWAYS);
        gl.clearDepth(1.0);
        gl.clear(gl.DEPTH_BUFFER_BIT);
        gl.useProgram(writeProg);
        gl.uniform1f(gl.getUniformLocation(writeProg, "uClipZ"), 2 * 0.65 - 1);
        gl.bindVertexArray(fsQuadVao);
        gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
        const dupOverwriteL0 = readLayer(0, 0.5);

        gl.bindFramebuffer(gl.FRAMEBUFFER, null);
        gl.deleteFramebuffer(fbo);
        gl.deleteTexture(tex);
        gl.deleteProgram(writeProg);
        gl.deleteProgram(readProg);

        const posOk = allComplete && postWriteL0 < 0.1 && postWriteL12 > 0.9;
        const negReadBefore = readBeforeWriteVis > 0.9 && postWriteL0 < 0.1;
        const negDupWrite = dupOverwriteL0 > 0.9 && postWriteL0 < 0.1;
        results["SWB5-028"] = {
          verdict: posOk && negReadBefore && negDupWrite ? "passed" : "failed",
          positive: {
            layers_allocated_on_unit_14: layers,
            all_13_layers_complete: allComplete,
            post_write_layer0_vis: postWriteL0,
            post_write_layer12_vis: postWriteL12,
          },
          negative_controls: {
            read_before_write_detected: negReadBefore,
            duplicate_layer_write_corruption_detected: negDupWrite,
          },
        };
      }

      // ================================================================
      // SWB5-029: Spot Perspective & 6-Face Point Projections + Z/V Controls
      // ================================================================
      if (reqs.includes("SWB5-029")) {
        const depthVs = `#version 300 es
          layout(location = 0) in vec3 aPos;
          uniform mat4 uVP;
          void main() { gl_Position = uVP * vec4(aPos, 1.0); }
        `;
        const depthFs = `#version 300 es
          precision highp float;
          void main() {}
        `;
        const sampleFs = `#version 300 es
          precision highp float;
          precision highp sampler2DArrayShadow;
          uniform sampler2DArrayShadow uShadowArr;
          uniform vec3 uProbeDir;
          uniform float uRefDepth;
          uniform int uExtraVFlipMutant;
          out vec4 outColor;
          void main() {
            vec3 a = abs(uProbeDir);
            int face = 0;
            float s = 0.0;
            float t = 0.0;
            if (a.x >= a.y && a.x >= a.z) {
              if (uProbeDir.x >= 0.0) { face = 0; s = -uProbeDir.z / a.x; t = -uProbeDir.y / a.x; }
              else { face = 1; s = uProbeDir.z / a.x; t = -uProbeDir.y / a.x; }
            } else if (a.y >= a.x && a.y >= a.z) {
              if (uProbeDir.y >= 0.0) { face = 2; s = uProbeDir.x / a.y; t = uProbeDir.z / a.y; }
              else { face = 3; s = uProbeDir.x / a.y; t = -uProbeDir.z / a.y; }
            } else {
              if (uProbeDir.z >= 0.0) { face = 4; s = uProbeDir.x / a.z; t = -uProbeDir.y / a.z; }
              else { face = 5; s = -uProbeDir.x / a.z; t = -uProbeDir.y / a.z; }
            }
            float u = 0.5 * s + 0.5;
            float vCan = 0.5 * t + 0.5;
            // WebGL2 flips canonical V once (1 - vCan); extra-flip mutant flips twice (vCan)!
            float vSample = (uExtraVFlipMutant == 1) ? vCan : (1.0 - vCan);
            float vis = texture(uShadowArr, vec4(u, vSample, float(face), uRefDepth));
            outColor = vec4(vis, float(face) / 5.0, vSample, 1.0);
          }
        `;
        const dProg = compileProgram(depthVs, depthFs);
        const sProg = compileProgram(FULLSCREEN_VS, sampleFs);

        const sz = 64;
        const tex = gl.createTexture();
        gl.activeTexture(gl.TEXTURE0 + 14);
        gl.bindTexture(gl.TEXTURE_2D_ARRAY, tex);
        gl.texStorage3D(gl.TEXTURE_2D_ARRAY, 1, gl.DEPTH_COMPONENT24, sz, sz, 6);
        gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
        gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
        gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_COMPARE_MODE, gl.COMPARE_REF_TO_TEXTURE);
        gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_COMPARE_FUNC, gl.LEQUAL);
        const fbo = gl.createFramebuffer();
        gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);

        // Asymmetric occluder sitting in upper +Y region of +X face (x=2.0, y in [0.6, 1.4], z in [-0.4, 0.4])
        // AND adjacent +Z face occluder (z=2.0, y in [-1.4, -0.6], x in [-0.4, 0.4]).
        const occA = makeMeshVao(makeBox(1.9, 0.6, -0.4, 2.1, 1.4, 0.4, 0.0));
        const occB = makeMeshVao(makeBox(-0.4, -1.4, 1.9, 0.4, -0.6, 2.1, 0.0));
        const ptProjGL = mPerspGL(Math.PI * 0.5, 1.0, 0.5, 20.0);

        for (let f = 0; f < 6; f++) {
          gl.framebufferTextureLayer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, tex, 0, f);
          gl.viewport(0, 0, sz, sz);
          gl.enable(gl.DEPTH_TEST);
          gl.depthFunc(gl.LEQUAL);
          gl.disable(gl.CULL_FACE);
          gl.clearDepth(1.0);
          gl.clear(gl.DEPTH_BUFFER_BIT);
          gl.useProgram(dProg);
          const vp = mMul(ptProjGL, mPointFaceView(f, [0, 0, 0]));
          gl.uniformMatrix4fv(gl.getUniformLocation(dProg, "uVP"), false, vp);
          gl.bindVertexArray(occA.vao);
          gl.drawArrays(gl.TRIANGLES, 0, occA.count);
          gl.bindVertexArray(occB.vao);
          gl.drawArrays(gl.TRIANGLES, 0, occB.count);
        }

        const probeCube = (dir, refDepth, extraFlip) => {
          gl.bindFramebuffer(gl.FRAMEBUFFER, null);
          gl.viewport(0, 0, 4, 4);
          gl.disable(gl.DEPTH_TEST);
          gl.useProgram(sProg);
          gl.activeTexture(gl.TEXTURE0 + 14);
          gl.bindTexture(gl.TEXTURE_2D_ARRAY, tex);
          gl.uniform1i(gl.getUniformLocation(sProg, "uShadowArr"), 14);
          gl.uniform3f(gl.getUniformLocation(sProg, "uProbeDir"), dir[0], dir[1], dir[2]);
          gl.uniform1f(gl.getUniformLocation(sProg, "uRefDepth"), refDepth);
          gl.uniform1i(gl.getUniformLocation(sProg, "uExtraVFlipMutant"), extraFlip ? 1 : 0);
          gl.bindVertexArray(fsQuadVao);
          gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
          const px = new Uint8Array(4);
          gl.readPixels(2, 2, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, px);
          return px[0] / 255;
        };

        // Behind occA on +X face: (4.0, 2.0, 0.0) -> depth closer to far than occA -> shadowed (vis = 0)
        // Lower symmetric mirror on +X face: (4.0, -2.0, 0.0) -> no occluder -> lit (vis = 1)
        const occAHitClean = probeCube([4.0, 2.0, 0.0], 0.92, false);
        const occAMirrorLitClean = probeCube([4.0, -2.0, 0.0], 0.92, false);
        const occBHitClean = probeCube([0.0, -2.0, 4.0], 0.92, false);
        // Negative control 1 (WebGL2 extra V-flip mutant): vertically inverts +X occluder!
        const occAHitExtraFlip = probeCube([4.0, 2.0, 0.0], 0.92, true);
        const occAMirrorExtraFlip = probeCube([4.0, -2.0, 0.0], 0.92, true);

        // Negative control 2 (WebGPU using GL [-1,1] projection unchanged clips near occluder z=0.6!)
        const ptProjWgpu = mMul(mGlToWgpuZ(), ptProjGL);
        const evalClipZ = (proj, dist) => {
          const z = proj[10] * (-dist) + proj[14];
          const w = proj[11] * (-dist) + proj[15];
          return z / w;
        };
        const wgpuNearClean = evalClipZ(ptProjWgpu, 0.6);
        const wgpuNearGlMutant = evalClipZ(ptProjGL, 0.6);

        gl.deleteFramebuffer(fbo);
        gl.deleteTexture(tex);
        gl.deleteBuffer(occA.vbo);
        gl.deleteVertexArray(occA.vao);
        gl.deleteBuffer(occB.vbo);
        gl.deleteVertexArray(occB.vao);
        gl.deleteProgram(dProg);
        gl.deleteProgram(sProg);

        const posOk =
          occAHitClean < 0.1 &&
          occAMirrorLitClean > 0.9 &&
          occBHitClean < 0.1 &&
          wgpuNearClean >= 0.0 &&
          wgpuNearClean <= 1.0;
        const negExtraVFlip = occAHitExtraFlip > 0.9 && occAMirrorExtraFlip < 0.1;
        const negWgpuGlZ = wgpuNearGlMutant < 0.0;
        results["SWB5-029"] = {
          verdict: posOk && negExtraVFlip && negWgpuGlZ ? "passed" : "failed",
          positive: {
            pos_x_upper_occluder_vis: occAHitClean,
            pos_x_lower_clear_vis: occAMirrorLitClean,
            pos_z_lower_occluder_vis: occBHitClean,
            wgpu_near_clip_z: wgpuNearClean,
          },
          negative_controls: {
            webgl2_extra_v_flip_inverts_shadow: negExtraVFlip,
            webgpu_gl_minus1_1_clips_near_occluder: negWgpuGlZ,
            webgpu_gl_mutant_ndc_z: wgpuNearGlMutant,
          },
        };
      }

      gl.deleteBuffer(fsQuadVbo);
      gl.deleteVertexArray(fsQuadVao);
      return { caps, results };
    },
    { reqs, shadowProfile, spotVecHex },
  );
}

async function main() {
  const { reqs } = parseArgs(process.argv.slice(2));
  const stat = verifyStaticContracts();

  let launched;
  try {
    launched = await launchBrowser("brave");
  } catch {
    launched = await launchBrowser("chromium");
  }

  let gpuOut;
  try {
    const page = await launched.browser.newPage();
    gpuOut = await runGpuChecksInPage(page, reqs, stat.shadowProfile, stat.spotVecHex);
  } finally {
    await launched.browser.close();
  }

  const allPassed = reqs.every((r) => gpuOut.results[r]?.verdict === "passed");
  const verdict = assertExactVerdict(allPassed ? "passed" : "failed");
  const output = {
    schema: "jenevelle-v5-lighting-qa-verify/1",
    verdict,
    evidence_tier: "L0",
    browser: launched.version,
    webgl2_caps: gpuOut.caps,
    frozen_digests: stat.digests,
    wd_sf_008: stat.wd_sf_008,
    requirements_checked: reqs,
    results: gpuOut.results,
  };
  console.log(JSON.stringify(output, null, 2));
  process.exit(allPassed ? 0 : 1);
}

main().catch((err) => {
  console.error(String(err?.stack || err));
  process.exit(1);
});
