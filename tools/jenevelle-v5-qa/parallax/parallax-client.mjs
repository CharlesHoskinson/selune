// Strict-CSP deferred browser client for Jenevelle 2D Parallax live WebGL2 & WebGPU verification.
// Loads the compiled MoonBit `v5_parallax/js_export` bundle strictly AFTER hydration via the
// content-addressed v5 deferred manifest, compiles the emitted GLSL ES 3.00 shaders on WebGL2,
// probes WebGPU honestly without upgrading software adapters, and verifies live GPU readback pixels.

const mainEl = document.querySelector("main.shell");
const statusEl = document.getElementById("status");
const glCanvas = document.getElementById("gl-test");
const showcaseCanvas = document.getElementById("showcase");
const activateBtn = document.getElementById("activate-parallax");

if (mainEl) mainEl.dataset.hydrated = "true";
if (statusEl) statusEl.textContent = "Shell hydrated (parallax deferred — not yet fetched).";

function srgbToLinear(u8) {
  const c = Math.max(0, Math.min(1, u8 / 255));
  return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
}

function linearToSrgbU8(c) {
  const x = Math.max(0, Math.min(1, c));
  const s = x <= 0.0031308 ? x * 12.92 : 1.055 * Math.pow(x, 1 / 2.4) - 0.055;
  return Math.round(Math.max(0, Math.min(1, s)) * 255);
}

function createShader(gl, type, src) {
  const sh = gl.createShader(type);
  gl.shaderSource(sh, src);
  gl.compileShader(sh);
  if (!gl.getShaderParameter(sh, gl.COMPILE_STATUS)) {
    const log = gl.getShaderInfoLog(sh) || "unknown compile error";
    gl.deleteShader(sh);
    throw new Error(`GLSL compile failed: ${log}`);
  }
  return sh;
}

function createProgram(gl, vsSrc, fsSrc) {
  const vs = createShader(gl, gl.VERTEX_SHADER, vsSrc);
  const fs = createShader(gl, gl.FRAGMENT_SHADER, fsSrc);
  const prog = gl.createProgram();
  gl.attachShader(prog, vs);
  gl.attachShader(prog, fs);
  gl.linkProgram(prog);
  if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
    const log = gl.getProgramInfoLog(prog) || "unknown link error";
    throw new Error(`GLSL link failed: ${log}`);
  }
  gl.deleteShader(vs);
  gl.deleteShader(fs);
  const frameIdx = gl.getUniformBlockIndex(prog, "ParallaxFrameUniforms");
  const layerIdx = gl.getUniformBlockIndex(prog, "ParallaxLayerUniforms");
  if (frameIdx === gl.INVALID_INDEX || layerIdx === gl.INVALID_INDEX) {
    throw new Error("Missing ParallaxFrameUniforms or ParallaxLayerUniforms UBO block");
  }
  gl.uniformBlockBinding(prog, frameIdx, 0);
  gl.uniformBlockBinding(prog, layerIdx, 4); // Matches v5_shader MATERIAL_UBO_GLSL_BINDING_POINT = 4
  gl.useProgram(prog);
  gl.uniform1i(gl.getUniformLocation(prog, "u_layer_tex"), 0);
  gl.uniform1i(gl.getUniformLocation(prog, "u_sky_lut_tex"), 1);
  return prog;
}

function makeFloatTexture(gl, w, h, floatData) {
  const tex = gl.createTexture();
  gl.activeTexture(gl.TEXTURE0);
  gl.bindTexture(gl.TEXTURE_2D, tex);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);
  gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA32F, w, h, 0, gl.RGBA, gl.FLOAT, floatData);
  return tex;
}

function readTopDownPixel(gl, w, h, x, yTop) {
  const buf = new Uint8Array(4);
  gl.readPixels(x, h - 1 - yTop, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, buf);
  return [buf[0], buf[1], buf[2], buf[3]];
}

function readFullTopDown(gl, w, h) {
  const raw = new Uint8Array(w * h * 4);
  gl.readPixels(0, 0, w, h, gl.RGBA, gl.UNSIGNED_BYTE, raw);
  const out = new Uint8Array(w * h * 4);
  for (let y = 0; y < h; y += 1) {
    const srcOff = (h - 1 - y) * w * 4;
    const dstOff = y * w * 4;
    out.set(raw.subarray(srcOff, srcOff + w * 4), dstOff);
  }
  return out;
}

function writeUbo(gl, ubo, floats) {
  gl.bindBuffer(gl.UNIFORM_BUFFER, ubo);
  gl.bufferData(gl.UNIFORM_BUFFER, new Float32Array(floats), gl.DYNAMIC_DRAW);
}

// Create an asymmetric linear RGBA32F strip texture with unique marker columns so wrap/phase bugs pop immediately
function buildAsymmetricStripFloat(w, h) {
  const data = new Float32Array(w * h * 4);
  for (let y = 0; y < h; y += 1) {
    for (let x = 0; x < w; x += 1) {
      const i = (y * w + x) * 4;
      const chunkId = Math.floor(x / 64);
      const localX = x % 64;
      const isMarker = localX === 10 || (localX === 11 && chunkId % 2 === 0);
      data[i] = isMarker ? 0.95 : ((x * 7 + y * 3) % 192) / 255.0;
      data[i + 1] = isMarker ? 0.25 : ((chunkId * 41 + y * 5) % 200) / 255.0;
      data[i + 2] = isMarker ? 0.10 : ((x * 3 + chunkId * 29) % 210) / 255.0;
      data[i + 3] = 1.0;
    }
  }
  return data;
}

function buildSkyLutFloat(h) {
  const data = new Float32Array(h * 4);
  for (let y = 0; y < h; y += 1) {
    const t = y / Math.max(1, h - 1);
    // Warm dawn horizon blending to cool zenith in linear RGB
    data[y * 4 + 0] = 0.04 + 0.56 * Math.pow(t, 1.4);
    data[y * 4 + 1] = 0.09 + 0.45 * Math.pow(t, 1.2);
    data[y * 4 + 2] = 0.42 + 0.38 * t;
    data[y * 4 + 3] = 1.0;
  }
  return data;
}

async function probeWebGpuHonest(wgslVs, wgslFs) {
  const obs = {
    webgpu_api_present: typeof navigator !== "undefined" && !!navigator.gpu,
    adapter_present: false,
    is_fallback_adapter: null,
    vendor: "",
    architecture: "",
    device: "",
    description: "",
    known_software_renderer: false,
    native_submit_verified: false,
    wgsl_compile_verified: false,
    classification: "unsupported",
    verdict: "unsupported",
  };
  if (!obs.webgpu_api_present) return obs;
  try {
    const adapter = await navigator.gpu.requestAdapter();
    if (!adapter) {
      obs.classification = "unsupported";
      obs.verdict = "unknown";
      return obs;
    }
    obs.adapter_present = true;
    const info = adapter.info || (adapter.requestAdapterInfo ? await adapter.requestAdapterInfo() : {});
    obs.vendor = String(info?.vendor || "");
    obs.architecture = String(info?.architecture || "");
    obs.device = String(info?.device || "");
    obs.description = String(info?.description || "");
    obs.is_fallback_adapter = typeof adapter.isFallbackAdapter === "boolean" ? adapter.isFallbackAdapter : null;
    const combined = `${obs.vendor} ${obs.architecture} ${obs.device} ${obs.description}`.toLowerCase();
    obs.known_software_renderer =
      obs.is_fallback_adapter === true ||
      /swiftshader|llvmpipe|lavapipe|softpipe|warp|basic render/.test(combined);
    const device = await adapter.requestDevice();
    const vsMod = device.createShaderModule({ code: wgslVs });
    const fsMod = device.createShaderModule({ code: wgslFs });
    const vsInfo = await vsMod.getCompilationInfo();
    const fsInfo = await fsMod.getCompilationInfo();
    const vsErrs = vsInfo.messages.filter((m) => m.type === "error");
    const fsErrs = fsInfo.messages.filter((m) => m.type === "error");
    obs.wgsl_compile_verified = vsErrs.length === 0 && fsErrs.length === 0;
    device.destroy();
    obs.classification = obs.known_software_renderer ? "software_webgpu" : "unknown";
    obs.verdict = obs.known_software_renderer ? "unknown" : "unknown";
  } catch (err) {
    obs.error = String(err?.message || err);
    obs.classification = "unsupported";
    obs.verdict = "unknown";
  }
  return obs;
}

// Render a rich procedural pixel-art side-by-side scene on `showcaseCanvas` (640x360) using the live WebGL2 shader!
function renderShowcaseScene(bridge) {
  const W = 640;
  const H = 360;
  const HALF = 320;
  const gl = showcaseCanvas.getContext("webgl2", {
    antialias: false,
    alpha: false,
    preserveDrawingBuffer: true,
  });
  if (!gl) return false;
  const prog = createProgram(gl, bridge.parallax_glsl_vertex(), bridge.parallax_glsl_fragment());
  const vao = gl.createVertexArray();
  gl.bindVertexArray(vao);
  const frameUbo = gl.createBuffer();
  const layerUbo = gl.createBuffer();
  gl.bindBufferBase(gl.UNIFORM_BUFFER, 0, frameUbo);
  gl.bindBufferBase(gl.UNIFORM_BUFFER, 4, layerUbo);
  gl.enable(gl.BLEND);
  gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
  gl.viewport(0, 0, W, H);
  gl.clearColor(0, 0, 0, 1);
  gl.clear(gl.COLOR_BUFFER_BIT);

  const skyData = buildSkyLutFloat(H);
  const skyTex = makeFloatTexture(gl, 1, H, skyData);

  // Build full-sky gradient layer texture
  const skyLayerData = new Float32Array(2 * H * 4);
  for (let y = 0; y < H; y += 1) {
    for (let x = 0; x < 2; x += 1) {
      const o = (y * 2 + x) * 4;
      skyLayerData[o] = skyData[y * 4];
      skyLayerData[o + 1] = skyData[y * 4 + 1];
      skyLayerData[o + 2] = skyData[y * 4 + 2];
      skyLayerData[o + 3] = 1.0;
    }
  }
  const skyLayerTex = makeFloatTexture(gl, 2, H, skyLayerData);

  // Helper to build procedural silhouette layer textures (linear RGB + crisp pixel-art alpha)
  function makeSilhouetteTex(w, h, ridgeFn, baseColor, shadeColor, accentFn = null) {
    const buf = new Float32Array(w * h * 4);
    for (let y = 0; y < h; y += 1) {
      for (let x = 0; x < w; x += 1) {
        const ridge = ridgeFn(x);
        const o = (y * w + x) * 4;
        if (y >= ridge) {
          const depth = Math.min(1, (y - ridge) / Math.max(1, h - ridge));
          const isRim = y - ridge < 3;
          let r = baseColor[0] * (1 - depth * 0.45) + shadeColor[0] * (depth * 0.45);
          let g = baseColor[1] * (1 - depth * 0.45) + shadeColor[1] * (depth * 0.45);
          let b = baseColor[2] * (1 - depth * 0.45) + shadeColor[2] * (depth * 0.45);
          let a = 1.0;
          if (isRim) {
            r *= 1.15;
            g *= 1.15;
            b *= 1.15;
          }
          if (accentFn) {
            const acc = accentFn(x, y, ridge);
            if (acc) {
              r = acc[0];
              g = acc[1];
              b = acc[2];
              a = acc[3];
            }
          }
          buf[o] = r;
          buf[o + 1] = g;
          buf[o + 2] = b;
          buf[o + 3] = a;
        }
      }
    }
    return makeFloatTexture(gl, w, h, buf);
  }

  const farMtnTex = makeSilhouetteTex(
    256,
    H,
    (x) => Math.floor(132 - 58 * Math.abs(Math.sin((x / 256) * Math.PI * 2)) - 22 * Math.sin((x / 256) * Math.PI * 6)),
    [0.05, 0.08, 0.16],
    [0.03, 0.04, 0.09],
  );
  const midHillTex = makeSilhouetteTex(
    256,
    H,
    (x) => Math.floor(196 - 42 * Math.sin((x / 256) * Math.PI * 2 + 0.8) - 14 * Math.cos((x / 256) * Math.PI * 8)),
    [0.04, 0.14, 0.12],
    [0.02, 0.07, 0.07],
  );
  const forestTex = makeSilhouetteTex(
    256,
    H,
    (x) => {
      const tree = (x % 32) - 16;
      const pine = Math.max(0, 38 - Math.abs(tree) * 2.5);
      return Math.floor(244 - pine - 10 * Math.sin((x / 256) * Math.PI * 4));
    },
    [0.03, 0.18, 0.07],
    [0.01, 0.08, 0.03],
  );
  const gameplayTex = makeSilhouetteTex(
    256,
    H,
    (x) => Math.floor(294 + 4 * Math.sin((x / 256) * Math.PI * 4)),
    [0.14, 0.09, 0.05],
    [0.06, 0.04, 0.02],
    (x, y, ridge) => {
      // Grass strip + bright player sprite on gameplay plane (must bypass haze bit-identically!)
      if (y >= ridge && y < ridge + 6) return [0.10, 0.42, 0.12, 1.0];
      return null;
    },
  );
  // Player sprite overlay (solid bright orange/gold lantern character on gameplay plane)
  const playerBuf = new Float32Array(32 * 48 * 4);
  for (let y = 0; y < 48; y += 1) {
    for (let x = 0; x < 32; x += 1) {
      const o = (y * 32 + x) * 4;
      const head = Math.hypot(x - 16, y - 12) <= 7;
      const body = x >= 10 && x <= 22 && y >= 19 && y <= 44;
      const cape = x >= 6 && x <= 14 && y >= 22 && y <= 40;
      if (head) {
        playerBuf[o] = 0.92;
        playerBuf[o + 1] = 0.72;
        playerBuf[o + 2] = 0.42;
        playerBuf[o + 3] = 1.0;
      } else if (cape) {
        playerBuf[o] = 0.85;
        playerBuf[o + 1] = 0.16;
        playerBuf[o + 2] = 0.10;
        playerBuf[o + 3] = 1.0;
      } else if (body) {
        playerBuf[o] = 0.16;
        playerBuf[o + 1] = 0.36;
        playerBuf[o + 2] = 0.82;
        playerBuf[o + 3] = 1.0;
      }
    }
  }
  const playerTex = makeFloatTexture(gl, 32, 48, playerBuf);

  // Foreground translucent foliage canopy (scroll 1.45, partial alpha leaves + crisp silhouette)
  const fgBuf = new Float32Array(256 * H * 4);
  for (let y = 0; y < H; y += 1) {
    for (let x = 0; x < 256; x += 1) {
      const o = (y * 256 + x) * 4;
      const stalk = (x >= 28 && x <= 44 && y >= 250) || (x >= 200 && x <= 220 && y >= 230);
      const canopy = Math.hypot(x - 36, y - 245) < 28 || Math.hypot(x - 210, y - 228) < 34;
      if (stalk) {
        fgBuf[o] = 0.02;
        fgBuf[o + 1] = 0.04;
        fgBuf[o + 2] = 0.03;
        fgBuf[o + 3] = 1.0;
      } else if (canopy) {
        fgBuf[o] = 0.02;
        fgBuf[o + 1] = 0.07;
        fgBuf[o + 2] = 0.04;
        fgBuf[o + 3] = 0.75;
      }
    }
  }
  const fgTex = makeFloatTexture(gl, 256, H, fgBuf);

  // Render Left Half (haze = 0.0 OFF) and Right Half (haze = 1.0 ON)
  for (const [halfIdx, hazeStrength] of [
    [0, 0.0],
    [1, 1.0],
  ]) {
    const x0 = halfIdx * HALF;
    gl.enable(gl.SCISSOR_TEST);
    gl.scissor(x0, 0, HALF, H);
    writeUbo(gl, frameUbo, [
      W,
      H,
      1 / W,
      1 / H,
      H,
      1.0,
      1.0, // single sRGB encode enabled
      0.0,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
    ]);
    gl.activeTexture(gl.TEXTURE1);
    gl.bindTexture(gl.TEXTURE_2D, skyTex);

    const drawQuad = (tex, rx, ry, rw, rh, u0, v0, us, vs, amount, mist, strength, mode, top, bot, ah, rflags) => {
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, tex);
      writeUbo(gl, layerUbo, [
        rx,
        ry,
        rw,
        rh,
        u0,
        v0,
        us,
        vs,
        amount,
        mist,
        strength,
        mode,
        top,
        bot,
        ah,
        rflags,
      ]);
      gl.drawArrays(gl.TRIANGLES, 0, 6);
    };

    const camX = 180;
    drawQuad(skyLayerTex, x0, 0, HALF, H, 0, 0, 1, 1, 0, 0, 0, 0, 0, H, H, 0);
    drawQuad(farMtnTex, x0, 0, HALF, H, (camX * 0.08) / 256, 0, HALF / 256, 1, 0.80, 0.20, hazeStrength, 1, 52, H, H, 1);
    drawQuad(midHillTex, x0, 0, HALF, H, (camX * 0.27) / 256, 0, HALF / 256, 1, 0.45, 0.20, hazeStrength, 1, 140, H, H, 1);
    drawQuad(forestTex, x0, 0, HALF, H, (camX * 0.60) / 256, 0, HALF / 256, 1, 0.20, 0.15, hazeStrength, 2, 196, H, H, 1);
    // Gameplay ground + player: mode = 0 (strict haze bypass!)
    drawQuad(gameplayTex, x0, 0, HALF, H, (camX * 1.0) / 256, 0, HALF / 256, 1, 0, 0, 0, 0, 0, H, H, 1);
    drawQuad(playerTex, x0 + 144, 246, 32, 48, 0, 0, 1, 1, 0, 0, 0, 0, 0, 48, 48, 0);
    // Foreground faster-than-world canopy (1.45x, partial alpha)
    drawQuad(fgTex, x0, 0, HALF, H, (camX * 1.45) / 256, 0, HALF / 256, 1, 0, 0, 0, 0, 0, H, H, 1);
    gl.disable(gl.SCISSOR_TEST);
  }
  return true;
}

async function runLiveParallaxVerification(manifestUrl, candidateTreeHex) {
  const treeHex = candidateTreeHex || "0000000000000000000000000000000000000000";
  const manifestRes = await fetch(manifestUrl);
  if (!manifestRes.ok) throw new Error(`Deferred manifest fetch failed: ${manifestRes.status}`);
  const manifest = await manifestRes.json();
  const parallaxEntry = (manifest.entries || []).find((e) => e.kind === "parallax_2d");
  if (!parallaxEntry) throw new Error("Manifest missing deferred parallax_2d entry");

  const bridge = await import(parallaxEntry.path);
  const abiSha = bridge.parallax_abi_sha256();
  const glslVs = bridge.parallax_glsl_vertex();
  const glslFs = bridge.parallax_glsl_fragment();
  const wgslVs = bridge.parallax_wgsl_vertex();
  const wgslFs = bridge.parallax_wgsl_fragment();

  const webgpuObs = await probeWebGpuHonest(wgslVs, wgslFs);

  // Live WebGL2 verification using ACTUAL MoonBit-emitted GLSL ES 3.00 shaders
  const W = 320;
  const H = 180;
  const gl = glCanvas.getContext("webgl2", {
    antialias: false,
    alpha: true,
    premultipliedAlpha: true,
    preserveDrawingBuffer: true,
  });
  if (!gl) throw new Error("WebGL2 context unavailable");

  const rendererStr = String(gl.getParameter(gl.RENDERER) || "");
  const prog = createProgram(gl, glslVs, glslFs);
  const vao = gl.createVertexArray();
  gl.bindVertexArray(vao);
  const frameUbo = gl.createBuffer();
  const layerUbo = gl.createBuffer();
  gl.bindBufferBase(gl.UNIFORM_BUFFER, 0, frameUbo);
  gl.bindBufferBase(gl.UNIFORM_BUFFER, 4, layerUbo);
  gl.viewport(0, 0, W, H);
  gl.enable(gl.BLEND);
  gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);

  const skyData = buildSkyLutFloat(H);
  const skyTex = makeFloatTexture(gl, 1, H, skyData);
  gl.activeTexture(gl.TEXTURE1);
  gl.bindTexture(gl.TEXTURE_2D, skyTex);

  function setFrame(encodeSrgb) {
    writeUbo(gl, frameUbo, [
      W,
      H,
      1 / W,
      1 / H,
      H,
      1.0,
      encodeSrgb ? 1.0 : 0.0,
      0.0,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
    ]);
  }

  function clearTarget(r = 0, g = 0, b = 0, a = 1) {
    gl.clearColor(r, g, b, a);
    gl.clear(gl.COLOR_BUFFER_BIT);
  }

  function drawLayer(tex, ubo16) {
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.activeTexture(gl.TEXTURE1);
    gl.bindTexture(gl.TEXTURE_2D, skyTex);
    writeUbo(gl, layerUbo, ubo16);
    gl.drawArrays(gl.TRIANGLES, 0, 6);
  }

  const checks = {};

  // 1. SWBP-003 & SWBP-005: Slide vector (0, -8, -27, -60, -100, -145 px) via MoonBit planner + live GPU readback
  {
    const plan0 = JSON.parse(bridge.parallax_plan_scene_json(treeHex, "160", "90", "1", 0.0, W, H, 1, 1));
    const plan1 = JSON.parse(bridge.parallax_plan_scene_json(treeHex, "260", "90", "1", 0.0, W, H, 2, 1));
    const expectedDx = [0, -8, -27, -60, -100, -145];
    let maxErr = 0;
    for (let i = 0; i < 6; i += 1) {
      const dx = plan1.placements[i].screen_offset_x - plan0.placements[i].screen_offset_x;
      maxErr = Math.max(maxErr, Math.abs(dx - expectedDx[i]));
    }
    // Render a single 1px vertical bright marker on a 256px strip at scroll 0.08 with +100px camera delta -> shifts -8 px
    const markerBuf = new Float32Array(256 * 1 * 4);
    for (let x = 0; x < 256; x += 1) {
      markerBuf[x * 4 + 0] = x === 128 ? 1.0 : 0.0;
      markerBuf[x * 4 + 1] = x === 128 ? 1.0 : 0.0;
      markerBuf[x * 4 + 2] = x === 128 ? 1.0 : 0.0;
      markerBuf[x * 4 + 3] = 1.0;
    }
    const markerTex = makeFloatTexture(gl, 256, 1, markerBuf);
    setFrame(false);
    clearTarget();
    drawLayer(markerTex, [0, 0, W, H, 0, 0, W / 256, 1, 0, 0, 0, 0, 0, 1, 1, 1]);
    const pxBefore = readTopDownPixel(gl, W, H, 128, 10);
    clearTarget();
    drawLayer(markerTex, [0, 0, W, H, 8 / 256, 0, W / 256, 1, 0, 0, 0, 0, 0, 1, 1, 1]);
    const pxAfter = readTopDownPixel(gl, W, H, 120, 10);
    const pxOldSpot = readTopDownPixel(gl, W, H, 128, 10);
    gl.deleteTexture(markerTex);
    checks.slide_vector = {
      ok: maxErr <= 0.001 && pxBefore[0] === 255 && pxAfter[0] === 255 && pxOldSpot[0] === 0,
      max_err_px: maxErr,
      gpu_marker_before: pxBefore,
      gpu_marker_after_shift_neg8: pxAfter,
    };
  }

  // 2. SWBP-007 & SWBP-008: Foreground alpha occlusion (alpha = 0, 0.5, 1.0) in linear premultiplied source-over
  {
    const bgTex = makeFloatTexture(gl, 1, 1, new Float32Array([0.2, 0.4, 0.8, 1.0]));
    const fgBuf = new Float32Array(3 * 1 * 4);
    fgBuf.set([0.9, 0.1, 0.1, 0.0], 0); // x=0: transparent
    fgBuf.set([0.9, 0.1, 0.1, 0.5], 4); // x=1: partial 50%
    fgBuf.set([0.9, 0.1, 0.1, 1.0], 8); // x=2: opaque
    const fgTex = makeFloatTexture(gl, 3, 1, fgBuf);
    setFrame(false);
    clearTarget();
    drawLayer(bgTex, [0, 0, 3, 1, 0, 0, 1, 1, 0, 0, 0, 0, 0, 1, 1, 0]);
    drawLayer(fgTex, [0, 0, 3, 1, 0, 0, 1, 1, 0, 0, 0, 0, 0, 1, 1, 0]);
    const p0 = readTopDownPixel(gl, W, H, 0, 0);
    const p1 = readTopDownPixel(gl, W, H, 1, 0);
    const p2 = readTopDownPixel(gl, W, H, 2, 0);
    gl.deleteTexture(bgTex);
    gl.deleteTexture(fgTex);
    const ok0 = Math.abs(p0[0] - Math.round(0.2 * 255)) <= 1 && Math.abs(p0[2] - Math.round(0.8 * 255)) <= 1;
    const ok1 = Math.abs(p1[0] - Math.round(0.55 * 255)) <= 1 && Math.abs(p1[2] - Math.round(0.45 * 255)) <= 1;
    const ok2 = Math.abs(p2[0] - Math.round(0.9 * 255)) <= 1 && Math.abs(p2[2] - Math.round(0.1 * 255)) <= 1;
    checks.foreground_alpha_occlusion = { ok: ok0 && ok1 && ok2, p0, p1, p2 };
  }

  // 3. SWBP-010 & SWBP-013: Live GPU pixel-for-pixel Repeat vs StripChunks parity (negative phase!)
  {
    const stripW = 384;
    const chunkW = 64;
    const stripTex = makeFloatTexture(gl, stripW, H, buildAsymmetricStripFloat(stripW, H));
    const visLeft = -713.0; // negative position crossing multiple wraps!
    const repeatPhase = ((visLeft % stripW) + stripW) % stripW;
    setFrame(false);
    clearTarget();
    drawLayer(stripTex, [0, 0, W, H, repeatPhase / stripW, 0, W / stripW, 1, 0, 0, 0, 0, 0, H, H, 1]);
    const imgRepeat = readFullTopDown(gl, W, H);

    clearTarget();
    const firstChunk = Math.floor(visLeft / chunkW) - 2;
    const lastChunk = Math.floor((visLeft + W) / chunkW) + 2;
    const chunksPerStrip = stripW / chunkW;
    for (let k = firstChunk; k <= lastChunk; k += 1) {
      const slot = ((k % chunksPerStrip) + chunksPerStrip) % chunksPerStrip;
      const localX = k * chunkW - visLeft;
      drawLayer(stripTex, [
        localX,
        0,
        chunkW,
        H,
        (slot * chunkW) / stripW,
        0,
        chunkW / stripW,
        1,
        0,
        0,
        0,
        0,
        0,
        H,
        H,
        0,
      ]);
    }
    const imgChunks = readFullTopDown(gl, W, H);
    gl.deleteTexture(stripTex);
    let maxDiff = 0;
    for (let i = 0; i < imgRepeat.length; i += 1) {
      const d = Math.abs(imgRepeat[i] - imgChunks[i]);
      if (d > maxDiff) maxDiff = d;
    }
    checks.repeat_vs_chunk_gpu_parity = {
      ok: maxDiff === 0,
      max_channel_diff_u8: maxDiff,
      vis_left: visLeft,
    };
  }

  // 4. SWBP-022..025: Zoom 1.75x growth vector & screen-center pivot stability on live GPU pixels
  {
    const planZ1 = JSON.parse(bridge.parallax_plan_scene_json(treeHex, "160", "90", "1", 0.0, W, H, 3, 1));
    const planZ175 = JSON.parse(bridge.parallax_plan_scene_json(treeHex, "160", "90", "1.75", 0.0, W, H, 4, 1));
    const expected2dp = ["1.00", "1.06", "1.20", "1.45", "1.75", "2.09"];
    const got2dp = planZ175.placements.map((p) => p.grow_2dp);
    const pivotStable = planZ1.placements.every(
      (p, idx) => Math.abs(p.pivot_x - planZ175.placements[idx].pivot_x) < 1e-9,
    );
    // Render centered marker at 1.0x vs 1.75x -> center pixel (160, 90) stays bright white
    const centerBuf = new Float32Array(W * H * 4);
    for (let y = 89; y <= 91; y += 1) {
      for (let x = 159; x <= 161; x += 1) {
        const o = (y * W + x) * 4;
        centerBuf[o] = 1.0;
        centerBuf[o + 1] = 1.0;
        centerBuf[o + 2] = 0.0;
        centerBuf[o + 3] = 1.0;
      }
    }
    const centerTex = makeFloatTexture(gl, W, H, centerBuf);
    const grow = 1.45; // scroll 0.60 at zoom 1.75
    const uvScaleX = 1 / grow;
    const uvOffX = 0.5 - uvScaleX * 0.5;
    setFrame(false);
    clearTarget();
    drawLayer(centerTex, [0, 0, W, H, uvOffX, uvOffX, uvScaleX, uvScaleX, 0, 0, 0, 0, 0, H, H, 0]);
    const centerPx = readTopDownPixel(gl, W, H, 160, 90);
    gl.deleteTexture(centerTex);
    checks.zoom_growth_and_pivot = {
      ok: JSON.stringify(got2dp) === JSON.stringify(expected2dp) && pivotStable && centerPx[0] === 255 && centerPx[1] === 255,
      grows_2dp: got2dp,
      pivot_stable: pivotStable,
      center_pixel_at_1_75x: centerPx,
    };
  }

  // 5. SWBP-027..037: Live GPU Atmospheric Perspective Haze (zero, full, mountain top <= 1/255, ScreenRow, gameplay bypass, single sRGB)
  {
    const srcR = 0.12;
    const srcG = 0.25;
    const srcB = 0.18;
    const srcTex = makeFloatTexture(gl, 1, 40, (() => {
      const b = new Float32Array(40 * 4);
      for (let y = 0; y < 40; y += 1) {
        b[y * 4] = srcR;
        b[y * 4 + 1] = srcG;
        b[y * 4 + 2] = srcB;
        b[y * 4 + 3] = 1.0;
      }
      return b;
    })());

    // 5a. Zero haze bit-exact identity (SWBP-033)
    setFrame(false);
    clearTarget();
    drawLayer(srcTex, [0, 0, 10, 40, 0, 0, 1, 1, 0.0, 0.0, 1.0, 1, 10, 30, 40, 0]);
    const zeroPx = readTopDownPixel(gl, W, H, 2, 10);
    const zeroOk =
      zeroPx[0] === Math.round(srcR * 255) &&
      zeroPx[1] === Math.round(srcG * 255) &&
      zeroPx[2] === Math.round(srcB * 255);

    // 5b. Full haze exact sky RGB (SWBP-034)
    clearTarget();
    drawLayer(srcTex, [0, 0, 10, 40, 0, 0, 1, 1, 1.0, 0.0, 1.0, 1, 10, 30, 40, 0]);
    const fullPx = readTopDownPixel(gl, W, H, 2, 10);
    const skyRow10 = [skyData[10 * 4], skyData[10 * 4 + 1], skyData[10 * 4 + 2]];
    const fullOk =
      Math.abs(fullPx[0] - Math.round(skyRow10[0] * 255)) <= 1 &&
      Math.abs(fullPx[1] - Math.round(skyRow10[1] * 255)) <= 1 &&
      Math.abs(fullPx[2] - Math.round(skyRow10[2] * 255)) <= 1;

    // 5c. Mountain top row blend (SWBP-035: amount=0.80, mist=0.20, strength=1.0, art_top=10, art_bottom=30 -> k=0.805) vs MoonBit CPU oracle
    clearTarget();
    drawLayer(srcTex, [0, 0, 10, 40, 0, 0, 1, 1, 0.80, 0.20, 1.0, 1, 10, 30, 40, 0]);
    const mtnPx = readTopDownPixel(gl, W, H, 2, 10);
    const oracle = JSON.parse(
      bridge.parallax_eval_haze_json(
        srcR,
        srcG,
        srcB,
        1.0,
        255,
        10,
        10,
        skyRow10[0],
        skyRow10[1],
        skyRow10[2],
        0.80,
        0.20,
        1.0,
        10,
        30,
        40,
        1,
        false,
      ),
    );
    const mtnErrR = Math.abs(mtnPx[0] / 255 - oracle.r);
    const mtnErrG = Math.abs(mtnPx[1] / 255 - oracle.g);
    const mtnErrB = Math.abs(mtnPx[2] / 255 - oracle.b);
    const mtnOk = Math.max(mtnErrR, mtnErrG, mtnErrB) <= 1 / 255 + 1e-6;

    // 5d. ScreenRow mode (SWBP-031) with atlas sub-rect (uv_off_y=0.25, uv_scale_y=0.25 in 160px atlas, local art_h=40, shifted to screen y=120..160):
    // Local art_row at screen y=130 is 10 -> y_grad = (10.5 - 10) / 20 = 0.025 -> k = 0.805, while sky_row samples screen row 130 (NOT art row 10!)
    const atlasBuf = new Float32Array(160 * 4);
    for (let y = 40; y < 80; y += 1) {
      atlasBuf[y * 4] = srcR;
      atlasBuf[y * 4 + 1] = srcG;
      atlasBuf[y * 4 + 2] = srcB;
      atlasBuf[y * 4 + 3] = 1.0;
    }
    const atlasTex = makeFloatTexture(gl, 1, 160, atlasBuf);
    clearTarget();
    drawLayer(atlasTex, [0, 120, 10, 40, 0, 0.25, 1, 0.25, 0.80, 0.20, 1.0, 2, 10, 30, 40, 0]);
    const scrPx = readTopDownPixel(gl, W, H, 2, 130);
    gl.deleteTexture(atlasTex);
    const skyRow130 = [skyData[130 * 4], skyData[130 * 4 + 1], skyData[130 * 4 + 2]];
    const scrOracle = JSON.parse(
      bridge.parallax_eval_haze_json(
        srcR,
        srcG,
        srcB,
        1.0,
        255,
        10,
        130,
        skyRow130[0],
        skyRow130[1],
        skyRow130[2],
        0.80,
        0.20,
        1.0,
        10,
        30,
        40,
        2,
        false,
      ),
    );
    const scrOk =
      Math.abs(scrPx[0] / 255 - scrOracle.r) <= 1 / 255 + 1e-6 &&
      Math.abs(scrPx[1] / 255 - scrOracle.g) <= 1 / 255 + 1e-6 &&
      Math.abs(scrPx[2] / 255 - scrOracle.b) <= 1 / 255 + 1e-6 &&
      Math.abs(scrPx[0] - mtnPx[0]) > 35;

    // 5e. Single sRGB encode (SWBP-037): enable encode_srgb=1 and compare to MoonBit sRGB oracle
    setFrame(true);
    clearTarget();
    drawLayer(srcTex, [0, 0, 10, 40, 0, 0, 1, 1, 0.80, 0.20, 1.0, 1, 10, 30, 40, 0]);
    const srgbPx = readTopDownPixel(gl, W, H, 2, 10);
    const srgbOk =
      Math.abs(srgbPx[0] - oracle.srgb_r) <= 1 &&
      Math.abs(srgbPx[1] - oracle.srgb_g) <= 1 &&
      Math.abs(srgbPx[2] - oracle.srgb_b) <= 1;
    // Negative control: double-encoded sRGB would be far higher
    const doubleSrgbR = linearToSrgbU8(oracle.srgb_r / 255);
    const notDoubleEncoded = Math.abs(srgbPx[0] - doubleSrgbR) >= 20;

    // 5f. Gameplay bypass (SWBP-036): mode=0 produces bit-exact output with haze off or on
    setFrame(false);
    clearTarget();
    drawLayer(srcTex, [0, 0, 10, 40, 0, 0, 1, 1, 1.0, 1.0, 0.0, 0, 10, 30, 40, 0]);
    const gpOff = readTopDownPixel(gl, W, H, 2, 10);
    clearTarget();
    drawLayer(srcTex, [0, 0, 10, 40, 0, 0, 1, 1, 1.0, 1.0, 1.0, 0, 10, 30, 40, 0]);
    const gpOn = readTopDownPixel(gl, W, H, 2, 10);
    const gpBypassOk = JSON.stringify(gpOff) === JSON.stringify(gpOn);

    gl.deleteTexture(srcTex);
    checks.atmospheric_haze_gpu = {
      ok: zeroOk && fullOk && mtnOk && scrOk && srgbOk && notDoubleEncoded && gpBypassOk,
      zero_ok: zeroOk,
      full_ok: fullOk,
      mountain_top_ok: mtnOk,
      mountain_max_err: Math.max(mtnErrR, mtnErrG, mtnErrB),
      screen_row_ok: scrOk,
      single_srgb_ok: srgbOk && notDoubleEncoded,
      gameplay_bypass_ok: gpBypassOk,
    };
  }

  // 6. SWBP-045 & SWBP-046: Negative pixel control & MoonBit evidence gate refusals
  {
    const wrongTex = makeFloatTexture(gl, 1, 1, new Float32Array([0.0, 1.0, 0.0, 1.0]));
    setFrame(false);
    clearTarget();
    drawLayer(wrongTex, [0, 0, 4, 4, 0, 0, 1, 1, 0, 0, 0, 0, 0, 1, 1, 0]);
    const wrongPx = readTopDownPixel(gl, W, H, 1, 1);
    gl.deleteTexture(wrongTex);
    const wrongPixelDetected = !(wrongPx[0] === 255 && wrongPx[1] === 0);

    const wrongTree = "deadbeefdeadbeefdeadbeefdeadbeefdeadbeef";
    const admitLiveGl2 = JSON.parse(
      bridge.parallax_admit_evidence_json(treeHex, treeHex, 3, 3, false, -1, false, true, false, false, "passed"),
    );
    const rejectStaleGen = JSON.parse(
      bridge.parallax_admit_evidence_json(treeHex, treeHex, 3, 2, false, -1, false, true, false, false, "passed"),
    );
    const rejectMismatchedTree = JSON.parse(
      bridge.parallax_admit_evidence_json(treeHex, wrongTree, 3, 3, false, -1, false, true, false, false, "passed"),
    );
    const rejectSwWebGpuHw = JSON.parse(
      bridge.parallax_admit_evidence_json(treeHex, treeHex, 3, 3, true, 1, true, true, false, true, "passed"),
    );
    const rejectStaticLive = JSON.parse(
      bridge.parallax_admit_evidence_json(treeHex, treeHex, 3, 3, false, -1, false, false, true, false, "passed"),
    );
    checks.evidence_and_negative_controls = {
      ok:
        wrongPixelDetected &&
        admitLiveGl2.ok === true &&
        rejectStaleGen.ok === false &&
        rejectStaleGen.error === "STALE_RENDERER_GENERATION" &&
        rejectMismatchedTree.ok === false &&
        rejectSwWebGpuHw.ok === false &&
        rejectStaticLive.ok === false,
      wrong_pixel_detected: wrongPixelDetected,
      admit_webgl2: admitLiveGl2,
      reject_stale_gen: rejectStaleGen,
      reject_mismatched_tree: rejectMismatchedTree,
      reject_sw_webgpu_hw: rejectSwWebGpuHw,
      reject_static_live: rejectStaticLive,
    };
  }

  const showcaseOk = renderShowcaseScene(bridge);
  const allWebgl2Ok = Object.values(checks).every((c) => c.ok === true) && showcaseOk;

  const summary = {
    abi_sha256: abiSha,
    deferred_chunk_path: parallaxEntry.path,
    deferred_chunk_sha256: parallaxEntry.sha256,
    webgl2: {
      live: true,
      renderer: rendererStr,
      verdict: allWebgl2Ok ? "passed" : "failed",
      checks,
      showcase_rendered: showcaseOk,
    },
    webgpu: webgpuObs,
  };
  if (statusEl) {
    statusEl.textContent = allWebgl2Ok
      ? `PASS WebGL2 live (${rendererStr}); WebGPU=${webgpuObs.classification}`
      : "FAIL WebGL2 parallax check";
  }
  window.__PARALLAX_RESULT__ = summary;
  return summary;
}

window.__RUN_PARALLAX__ = runLiveParallaxVerification;
if (activateBtn) {
  activateBtn.addEventListener("click", () => {
    void runLiveParallaxVerification("/parallax/manifest.app_fast.json");
  });
}
