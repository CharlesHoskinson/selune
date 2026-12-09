// Deferred v5 module (`kind: "parallax_renderer"`, NEVER eagerly imported in initial closure).
// Provides:
//   1. Linear-FBO + post-composition single-encode sRGB WebGL2 parallax engine (`P2D-R1-H06`),
//   2. Real end-to-end WebGPU WGSL GPURenderPipeline + queue.submit + mapAsync readback (`P2D-R1-H02`),
//   3. Production `/app_fast` & `/app_baseline` feature-gated activation wired to a persistent
//      MoonBit `ParallaxPlanner` session across pan, reversal, zoom, and resize (`P2D-R1-H01`).

export const DEFERRED_KIND = "parallax_renderer";

const _f32 = new Float32Array(1);
const _u32 = new Uint32Array(_f32.buffer);

export function f32ToF16Bits(val) {
  _f32[0] = val;
  const x = _u32[0];
  const sign = (x >>> 16) & 0x8000;
  const exp = (x >>> 23) & 0xff;
  let mant = x & 0x007fffff;
  if (exp === 0xff) return sign | 0x7c00 | (mant ? 0x0200 : 0);
  const newExp = exp - 127 + 15;
  if (newExp >= 31) return sign | 0x7c00;
  if (newExp <= 0) {
    if (newExp < -10) return sign;
    mant = (mant | 0x00800000) >>> (1 - newExp);
    return sign | ((mant + 0x00001000) >>> 13);
  }
  return sign | (newExp << 10) | ((mant + 0x00001000) >>> 13);
}

export function float32ToFloat16Array(f32Arr) {
  const out = new Uint16Array(f32Arr.length);
  for (let i = 0; i < f32Arr.length; i += 1) {
    out[i] = f32ToF16Bits(f32Arr[i]);
  }
  return out;
}

export async function sha256HexBytes(bytesOrView) {
  const digest = await crypto.subtle.digest("SHA-256", bytesOrView);
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, "0")).join("");
}

export function linearToSrgbU8(c) {
  const x = Math.max(0, Math.min(1, c));
  const s = x <= 0.0031308 ? x * 12.92 : 1.055 * Math.pow(x, 1 / 2.4) - 0.055;
  return Math.round(Math.max(0, Math.min(1, s)) * 255);
}

export function buildSkyLutFloat(h) {
  const data = new Float32Array(h * 4);
  for (let y = 0; y < h; y += 1) {
    const t = y / Math.max(1, h - 1);
    data[y * 4 + 0] = 0.04 + 0.56 * Math.pow(t, 1.4);
    data[y * 4 + 1] = 0.09 + 0.45 * Math.pow(t, 1.2);
    data[y * 4 + 2] = 0.42 + 0.38 * t;
    data[y * 4 + 3] = 1.0;
  }
  return data;
}

export function buildAsymmetricStripFloat(w, h) {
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

function makeSilhouetteBuf(w, h, ridgeFn, baseColor, shadeColor, accentFn = null) {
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
  return buf;
}

export function buildProceduralSceneLayerBuffers(viewH = 180) {
  const skyData = buildSkyLutFloat(viewH);
  const skyLayer = new Float32Array(2 * viewH * 4);
  for (let y = 0; y < viewH; y += 1) {
    for (let x = 0; x < 2; x += 1) {
      const o = (y * 2 + x) * 4;
      skyLayer[o] = skyData[y * 4];
      skyLayer[o + 1] = skyData[y * 4 + 1];
      skyLayer[o + 2] = skyData[y * 4 + 2];
      skyLayer[o + 3] = 1.0;
    }
  }
  const farMtn = makeSilhouetteBuf(
    256,
    180,
    (x) => Math.floor(72 - 30 * Math.abs(Math.sin((x / 256) * Math.PI * 2)) - 12 * Math.sin((x / 256) * Math.PI * 6)),
    [0.05, 0.08, 0.16],
    [0.03, 0.04, 0.09],
  );
  const midHills = makeSilhouetteBuf(
    256,
    180,
    (x) => Math.floor(102 - 22 * Math.sin((x / 256) * Math.PI * 2 + 0.8) - 8 * Math.cos((x / 256) * Math.PI * 8)),
    [0.04, 0.14, 0.12],
    [0.02, 0.07, 0.07],
  );
  const nearForest = makeSilhouetteBuf(
    384,
    180,
    (x) => {
      const tree = (x % 32) - 16;
      const pine = Math.max(0, 24 - Math.abs(tree) * 1.6);
      return Math.floor(126 - pine - 6 * Math.sin((x / 384) * Math.PI * 4));
    },
    [0.03, 0.18, 0.07],
    [0.01, 0.08, 0.03],
  );
  const gameplay = makeSilhouetteBuf(
    256,
    180,
    (x) => Math.floor(150 + 3 * Math.sin((x / 256) * Math.PI * 4)),
    [0.14, 0.09, 0.05],
    [0.06, 0.04, 0.02],
    (x, y, ridge) => (y >= ridge && y < ridge + 4 ? [0.10, 0.42, 0.12, 1.0] : null),
  );
  const fgCanopy = new Float32Array(256 * 180 * 4);
  for (let y = 0; y < 180; y += 1) {
    for (let x = 0; x < 256; x += 1) {
      const o = (y * 256 + x) * 4;
      const stalk = (x >= 28 && x <= 40 && y >= 132) || (x >= 200 && x <= 214 && y >= 122);
      const canopy = Math.hypot(x - 34, y - 126) < 18 || Math.hypot(x - 207, y - 118) < 22;
      if (stalk) {
        fgCanopy[o] = 0.02;
        fgCanopy[o + 1] = 0.04;
        fgCanopy[o + 2] = 0.03;
        fgCanopy[o + 3] = 1.0;
      } else if (canopy) {
        fgCanopy[o] = 0.02;
        fgCanopy[o + 1] = 0.07;
        fgCanopy[o + 2] = 0.04;
        fgCanopy[o + 3] = 0.72;
      }
    }
  }
  const atlasCloud = new Float32Array(320 * 160 * 4);
  for (let y = 40; y < 80; y += 1) {
    for (let x = 0; x < 320; x += 1) {
      const o = (y * 320 + x) * 4;
      const puff = Math.hypot((x - 110) * 0.5, y - 60) < 14 || Math.hypot((x - 220) * 0.5, y - 58) < 12;
      if (puff) {
        atlasCloud[o] = 0.42;
        atlasCloud[o + 1] = 0.48;
        atlasCloud[o + 2] = 0.56;
        atlasCloud[o + 3] = 0.55;
      }
    }
  }
  return {
    sky_lut: { w: 1, h: viewH, data: skyData },
    sky: { w: 2, h: viewH, data: skyLayer },
    far_mountains: { w: 256, h: 180, data: farMtn },
    mid_hills: { w: 256, h: 180, data: midHills },
    near_forest: { w: 384, h: 180, data: nearForest },
    gameplay: { w: 256, h: 180, data: gameplay },
    fg_canopy: { w: 256, h: 180, data: fgCanopy },
    atlas_cloud: { w: 320, h: 160, data: atlasCloud },
  };
}

function compileGlShader(gl, type, src) {
  const sh = gl.createShader(type);
  gl.shaderSource(sh, src);
  gl.compileShader(sh);
  if (!gl.getShaderParameter(sh, gl.COMPILE_STATUS)) {
    const log = gl.getShaderInfoLog(sh) || "unknown glsl compile error";
    gl.deleteShader(sh);
    throw new Error(`GLSL compile failed: ${log}`);
  }
  return sh;
}

function linkGlProgram(gl, vsSrc, fsSrc) {
  const vs = compileGlShader(gl, gl.VERTEX_SHADER, vsSrc);
  const fs = compileGlShader(gl, gl.FRAGMENT_SHADER, fsSrc);
  const prog = gl.createProgram();
  gl.attachShader(prog, vs);
  gl.attachShader(prog, fs);
  gl.linkProgram(prog);
  gl.deleteShader(vs);
  gl.deleteShader(fs);
  if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
    const log = gl.getProgramInfoLog(prog) || "unknown glsl link error";
    gl.deleteProgram(prog);
    throw new Error(`GLSL link failed: ${log}`);
  }
  return prog;
}

export function makeGlFloatTexture(gl, w, h, floatData) {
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

// Linear-FBO + single post-composition sRGB display-transfer WebGL2 engine (`P2D-R1-H06`).
export function createLinearWebGl2ParallaxEngine(gl, bridge, initW, initH) {
  let width = initW;
  let height = initH;

  const layerProg = linkGlProgram(gl, bridge.parallax_glsl_vertex(), bridge.parallax_glsl_fragment());
  const frameIdx = gl.getUniformBlockIndex(layerProg, "ParallaxFrameUniforms");
  const layerIdx = gl.getUniformBlockIndex(layerProg, "ParallaxLayerUniforms");
  if (frameIdx === gl.INVALID_INDEX || layerIdx === gl.INVALID_INDEX) {
    throw new Error("Missing ParallaxFrameUniforms or ParallaxLayerUniforms UBO block");
  }
  gl.uniformBlockBinding(layerProg, frameIdx, 0);
  gl.uniformBlockBinding(layerProg, layerIdx, 4);
  gl.useProgram(layerProg);
  gl.uniform1i(gl.getUniformLocation(layerProg, "u_layer_tex"), 0);
  gl.uniform1i(gl.getUniformLocation(layerProg, "u_sky_lut_tex"), 1);

  const displayProg = linkGlProgram(
    gl,
    bridge.parallax_glsl_display_vertex(),
    bridge.parallax_glsl_display_fragment(),
  );
  gl.useProgram(displayProg);
  gl.uniform1i(gl.getUniformLocation(displayProg, "u_linear_scene"), 0);

  const vao = gl.createVertexArray();
  gl.bindVertexArray(vao);
  const frameUbo = gl.createBuffer();
  const layerUbo = gl.createBuffer();
  gl.bindBufferBase(gl.UNIFORM_BUFFER, 0, frameUbo);
  gl.bindBufferBase(gl.UNIFORM_BUFFER, 4, layerUbo);

  const extColorBufferFloat = Boolean(gl.getExtension("EXT_color_buffer_float"));
  let fbo = null;
  let fboColorTex = null;
  let linearFboFormat = "RGBA8";
  let skyTex = null;
  let skyHeight = initH;

  function allocateLinearTarget(w, h) {
    if (fboColorTex) gl.deleteTexture(fboColorTex);
    if (fbo) gl.deleteFramebuffer(fbo);
    width = w;
    height = h;
    fbo = gl.createFramebuffer();
    fboColorTex = gl.createTexture();
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, fboColorTex);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);

    let ok = false;
    if (extColorBufferFloat) {
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA16F, w, h, 0, gl.RGBA, gl.HALF_FLOAT, null);
      gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
      gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, fboColorTex, 0);
      if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) === gl.FRAMEBUFFER_COMPLETE) {
        linearFboFormat = "RGBA16F";
        ok = true;
      }
    }
    if (!ok) {
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, w, h, 0, gl.RGBA, gl.UNSIGNED_BYTE, null);
      gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
      gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, fboColorTex, 0);
      if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE) {
        throw new Error("Linear FBO framebuffer incomplete");
      }
      linearFboFormat = "RGBA8";
    }
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
  }

  allocateLinearTarget(initW, initH);

  function setSkyLut(tex, lutHeight) {
    skyTex = tex;
    skyHeight = lutHeight;
  }

  function writeUbo(ubo, floats) {
    gl.bindBuffer(gl.UNIFORM_BUFFER, ubo);
    gl.bufferData(gl.UNIFORM_BUFFER, new Float32Array(floats), gl.DYNAMIC_DRAW);
  }

  function beginLinearPass(clearR = 0, clearG = 0, clearB = 0, clearA = 1) {
    gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
    gl.viewport(0, 0, width, height);
    gl.disable(gl.SCISSOR_TEST);
    gl.useProgram(layerProg);
    gl.bindVertexArray(vao);
    gl.bindBufferBase(gl.UNIFORM_BUFFER, 0, frameUbo);
    gl.bindBufferBase(gl.UNIFORM_BUFFER, 4, layerUbo);
    writeUbo(frameUbo, [
      width,
      height,
      1 / width,
      1 / height,
      skyHeight,
      1.0,
      0.0,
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
    gl.enable(gl.BLEND);
    gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
    gl.clearColor(clearR, clearG, clearB, clearA);
    gl.clear(gl.COLOR_BUFFER_BIT);
  }

  function drawLayerUbo(tex, ubo16) {
    gl.useProgram(layerProg);
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, tex);
    if (skyTex) {
      gl.activeTexture(gl.TEXTURE1);
      gl.bindTexture(gl.TEXTURE_2D, skyTex);
    }
    writeUbo(layerUbo, ubo16);
    gl.drawArrays(gl.TRIANGLES, 0, 6);
  }

  function presentLinearToSrgb() {
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    gl.viewport(0, 0, width, height);
    gl.disable(gl.SCISSOR_TEST);
    gl.disable(gl.BLEND);
    gl.useProgram(displayProg);
    gl.bindVertexArray(vao);
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, fboColorTex);
    gl.drawArrays(gl.TRIANGLES, 0, 6);
    gl.enable(gl.BLEND);
    gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
  }

  function readLinearPixelFloatTopDown(x, yTop) {
    gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
    if (linearFboFormat === "RGBA16F") {
      const fbuf = new Float32Array(4);
      gl.readPixels(x, height - 1 - yTop, 1, 1, gl.RGBA, gl.FLOAT, fbuf);
      gl.bindFramebuffer(gl.FRAMEBUFFER, null);
      return [fbuf[0], fbuf[1], fbuf[2], fbuf[3]];
    }
    const ubuf = new Uint8Array(4);
    gl.readPixels(x, height - 1 - yTop, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, ubuf);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    return [ubuf[0] / 255, ubuf[1] / 255, ubuf[2] / 255, ubuf[3] / 255];
  }

  function readDisplayPixelTopDown(x, yTop) {
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    const buf = new Uint8Array(4);
    gl.readPixels(x, height - 1 - yTop, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, buf);
    return [buf[0], buf[1], buf[2], buf[3]];
  }

  function readDisplayFullTopDown() {
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    const raw = new Uint8Array(width * height * 4);
    gl.readPixels(0, 0, width, height, gl.RGBA, gl.UNSIGNED_BYTE, raw);
    const out = new Uint8Array(width * height * 4);
    for (let y = 0; y < height; y += 1) {
      const srcOff = (height - 1 - y) * width * 4;
      const dstOff = y * width * 4;
      out.set(raw.subarray(srcOff, srcOff + width * 4), dstOff);
    }
    return out;
  }

  function destroy() {
    if (fboColorTex) gl.deleteTexture(fboColorTex);
    if (fbo) gl.deleteFramebuffer(fbo);
    gl.deleteBuffer(frameUbo);
    gl.deleteBuffer(layerUbo);
    gl.deleteVertexArray(vao);
    gl.deleteProgram(layerProg);
    gl.deleteProgram(displayProg);
  }

  return {
    getWidth: () => width,
    getHeight: () => height,
    getLinearFboFormat: () => linearFboFormat,
    resize: allocateLinearTarget,
    setSkyLut,
    beginLinearPass,
    drawLayerUbo,
    presentLinearToSrgb,
    readLinearPixelFloatTopDown,
    readDisplayPixelTopDown,
    readDisplayFullTopDown,
    destroy,
  };
}

// Real end-to-end WebGPU WGSL GPURenderPipeline + queue.submit + copyTextureToBuffer + mapAsync
// verification (`P2D-R1-H02`, `P2D-R1-H06`). Never upgrades software/fallback adapters to hardware.
export async function runRealWebGpuParallaxPipeline(bridge, planDraws = null) {
  const obs = {
    webgpu_api_present: typeof navigator !== "undefined" && !!navigator.gpu,
    adapter_present: false,
    default_adapter_present: false,
    fallback_adapter_probed: false,
    is_fallback_adapter: null,
    vendor: "",
    architecture: "",
    device: "",
    description: "",
    known_software_renderer: false,
    wgsl_compile_verified: false,
    render_pipeline_created: false,
    native_submit_verified: false,
    linear_half_alpha_srgb_px: null,
    linear_blend_single_srgb_ok: false,
    scene_pixel_sha256: null,
    scene_non_constant: false,
    validation_errors: [],
    classification: "unsupported",
    verdict: "unknown",
  };
  if (!obs.webgpu_api_present) return obs;

  let device = null;
  try {
    let adapter = await navigator.gpu.requestAdapter({ forceFallbackAdapter: false });
    if (adapter) {
      obs.default_adapter_present = true;
    } else {
      obs.fallback_adapter_probed = true;
      adapter = await navigator.gpu.requestAdapter({ forceFallbackAdapter: true });
    }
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
    const rawFallback =
      typeof adapter.isFallbackAdapter === "boolean"
        ? adapter.isFallbackAdapter
        : typeof info?.isFallbackAdapter === "boolean"
          ? info.isFallbackAdapter
          : obs.fallback_adapter_probed
            ? true
            : null;
    obs.is_fallback_adapter = rawFallback;
    const combined = `${obs.vendor} ${obs.architecture} ${obs.device} ${obs.description}`.toLowerCase();
    obs.known_software_renderer =
      obs.fallback_adapter_probed ||
      obs.is_fallback_adapter === true ||
      /swiftshader|llvmpipe|lavapipe|softpipe|warp|basic render|software/.test(combined);

    device = await adapter.requestDevice();
    device.pushErrorScope("validation");

    const vsMod = device.createShaderModule({ code: bridge.parallax_wgsl_vertex() });
    const fsMod = device.createShaderModule({ code: bridge.parallax_wgsl_fragment() });
    const dispVsMod = device.createShaderModule({ code: bridge.parallax_wgsl_display_vertex() });
    const dispFsMod = device.createShaderModule({ code: bridge.parallax_wgsl_display_fragment() });
    const infos = await Promise.all([
      vsMod.getCompilationInfo(),
      fsMod.getCompilationInfo(),
      dispVsMod.getCompilationInfo(),
      dispFsMod.getCompilationInfo(),
    ]);
    const compErrs = infos.flatMap((ci) => ci.messages.filter((m) => m.type === "error"));
    obs.wgsl_compile_verified = compErrs.length === 0;
    if (!obs.wgsl_compile_verified) {
      obs.validation_errors.push(...compErrs.map((m) => m.message));
      throw new Error("WGSL compilation errors");
    }

    const bglFrame = device.createBindGroupLayout({
      entries: [
        {
          binding: 0,
          visibility: GPUShaderStage.VERTEX | GPUShaderStage.FRAGMENT,
          buffer: { type: "uniform" },
        },
      ],
    });
    const bglLayer = device.createBindGroupLayout({
      entries: [
        {
          binding: 0,
          visibility: GPUShaderStage.VERTEX | GPUShaderStage.FRAGMENT,
          buffer: { type: "uniform" },
        },
      ],
    });
    const bglTextures = device.createBindGroupLayout({
      entries: [
        { binding: 0, visibility: GPUShaderStage.FRAGMENT, texture: { sampleType: "float" } },
        { binding: 1, visibility: GPUShaderStage.FRAGMENT, sampler: { type: "filtering" } },
        { binding: 2, visibility: GPUShaderStage.FRAGMENT, texture: { sampleType: "float" } },
        { binding: 3, visibility: GPUShaderStage.FRAGMENT, sampler: { type: "filtering" } },
      ],
    });
    const bglDisplay = device.createBindGroupLayout({
      entries: [
        { binding: 0, visibility: GPUShaderStage.FRAGMENT, texture: { sampleType: "float" } },
        { binding: 1, visibility: GPUShaderStage.FRAGMENT, sampler: { type: "filtering" } },
      ],
    });

    const layerPipeline = device.createRenderPipeline({
      layout: device.createPipelineLayout({ bindGroupLayouts: [bglFrame, bglLayer, bglTextures] }),
      vertex: { module: vsMod, entryPoint: "vs_main" },
      fragment: {
        module: fsMod,
        entryPoint: "fs_main",
        targets: [
          {
            format: "rgba16float",
            blend: {
              color: { srcFactor: "one", dstFactor: "one-minus-src-alpha", operation: "add" },
              alpha: { srcFactor: "one", dstFactor: "one-minus-src-alpha", operation: "add" },
            },
          },
        ],
      },
      primitive: { topology: "triangle-list" },
    });

    const displayPipeline = device.createRenderPipeline({
      layout: device.createPipelineLayout({ bindGroupLayouts: [bglDisplay] }),
      vertex: { module: dispVsMod, entryPoint: "vs_display" },
      fragment: {
        module: dispFsMod,
        entryPoint: "fs_display",
        targets: [{ format: "rgba8unorm" }],
      },
      primitive: { topology: "triangle-list" },
    });
    obs.render_pipeline_created = true;

    const W = 64;
    const H = 64;
    const linearTarget = device.createTexture({
      size: [W, H, 1],
      format: "rgba16float",
      usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.TEXTURE_BINDING,
    });
    const displayTarget = device.createTexture({
      size: [W, H, 1],
      format: "rgba8unorm",
      usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.COPY_SRC,
    });

    const nearestSampler = device.createSampler({
      minFilter: "nearest",
      magFilter: "nearest",
      addressModeU: "clamp-to-edge",
      addressModeV: "clamp-to-edge",
    });

    const uploadF16Tex = (w, h, f32Data) => {
      const tex = device.createTexture({
        size: [w, h, 1],
        format: "rgba16float",
        usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST,
      });
      const f16 = float32ToFloat16Array(f32Data);
      device.queue.writeTexture({ texture: tex }, f16, { bytesPerRow: w * 8, rowsPerImage: h }, [w, h, 1]);
      return tex;
    };

    const skyTex = uploadF16Tex(1, H, buildSkyLutFloat(H));
    const whiteHalfTex = uploadF16Tex(1, 1, new Float32Array([1.0, 1.0, 1.0, 0.5]));
    const stripTex = uploadF16Tex(64, 64, buildAsymmetricStripFloat(64, 64));

    const frameBuf = device.createBuffer({
      size: 64,
      usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST,
    });
    device.queue.writeBuffer(
      frameBuf,
      0,
      new Float32Array([W, H, 1 / W, 1 / H, H, 1.0, 0.0, 0.0, 0, 0, 0, 0, 0, 0, 0, 0]),
    );

    const layerBufHalf = device.createBuffer({
      size: 64,
      usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST,
    });
    device.queue.writeBuffer(
      layerBufHalf,
      0,
      new Float32Array([0, 0, 32, H, 0, 0, 1, 1, 0, 0, 0, 0, 0, H, H, 0]),
    );

    const layerBufScene = device.createBuffer({
      size: 64,
      usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST,
    });
    const plannerUbo =
      Array.isArray(planDraws) && planDraws.length > 1 && Array.isArray(planDraws[1].ubo_floats)
        ? planDraws[1].ubo_floats.slice(0, 16)
        : [32, 0, 32, H, 0.125, 0, 0.5, 1, 0.45, 0.2, 1.0, 1, 8, 56, 64, 1];
    // Render planner-derived haze/repeat quad into right half [32..64]
    const sceneUbo = [
      32,
      0,
      32,
      H,
      plannerUbo[4],
      plannerUbo[5],
      0.5,
      1.0,
      0.45,
      0.20,
      1.0,
      1,
      8,
      56,
      64,
      1,
    ];
    device.queue.writeBuffer(layerBufScene, 0, new Float32Array(sceneUbo));

    const bgFrame = device.createBindGroup({
      layout: bglFrame,
      entries: [{ binding: 0, resource: { buffer: frameBuf } }],
    });
    const bgLayerHalf = device.createBindGroup({
      layout: bglLayer,
      entries: [{ binding: 0, resource: { buffer: layerBufHalf } }],
    });
    const bgLayerScene = device.createBindGroup({
      layout: bglLayer,
      entries: [{ binding: 0, resource: { buffer: layerBufScene } }],
    });
    const bgTexHalf = device.createBindGroup({
      layout: bglTextures,
      entries: [
        { binding: 0, resource: whiteHalfTex.createView() },
        { binding: 1, resource: nearestSampler },
        { binding: 2, resource: skyTex.createView() },
        { binding: 3, resource: nearestSampler },
      ],
    });
    const bgTexScene = device.createBindGroup({
      layout: bglTextures,
      entries: [
        { binding: 0, resource: stripTex.createView() },
        { binding: 1, resource: nearestSampler },
        { binding: 2, resource: skyTex.createView() },
        { binding: 3, resource: nearestSampler },
      ],
    });
    const bgDisplay = device.createBindGroup({
      layout: bglDisplay,
      entries: [
        { binding: 0, resource: linearTarget.createView() },
        { binding: 1, resource: nearestSampler },
      ],
    });

    const bytesPerRow = Math.ceil((W * 4) / 256) * 256;
    const readbackBuf = device.createBuffer({
      size: bytesPerRow * H,
      usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ,
    });

    const enc = device.createCommandEncoder();
    // Pass 1: Linear-space premultiplied source-over into rgba16float
    const pass1 = enc.beginRenderPass({
      colorAttachments: [
        {
          view: linearTarget.createView(),
          loadOp: "clear",
          storeOp: "store",
          clearValue: { r: 0, g: 0, b: 0, a: 1 },
        },
      ],
    });
    pass1.setPipeline(layerPipeline);
    pass1.setBindGroup(0, bgFrame);
    pass1.setBindGroup(1, bgLayerHalf);
    pass1.setBindGroup(2, bgTexHalf);
    pass1.draw(6);
    pass1.setBindGroup(1, bgLayerScene);
    pass1.setBindGroup(2, bgTexScene);
    pass1.draw(6);
    pass1.end();

    // Pass 2: Dedicated post-composition single-encode sRGB display pass into rgba8unorm
    const pass2 = enc.beginRenderPass({
      colorAttachments: [
        {
          view: displayTarget.createView(),
          loadOp: "clear",
          storeOp: "store",
          clearValue: { r: 0, g: 0, b: 0, a: 1 },
        },
      ],
    });
    pass2.setPipeline(displayPipeline);
    pass2.setBindGroup(0, bgDisplay);
    pass2.draw(6);
    pass2.end();

    enc.copyTextureToBuffer(
      { texture: displayTarget },
      { buffer: readbackBuf, bytesPerRow, rowsPerImage: H },
      [W, H, 1],
    );
    device.queue.submit([enc.finish()]);
    await device.queue.onSubmittedWorkDone();

    await readbackBuf.mapAsync(GPUMapMode.READ);
    const mapped = new Uint8Array(readbackBuf.getMappedRange());
    const tight = new Uint8Array(W * H * 4);
    for (let y = 0; y < H; y += 1) {
      tight.set(mapped.subarray(y * bytesPerRow, y * bytesPerRow + W * 4), y * W * 4);
    }
    readbackBuf.unmap();

    const valErr = await device.popErrorScope();
    if (valErr) {
      obs.validation_errors.push(String(valErr.message || valErr));
      throw new Error(`WebGPU validation error: ${valErr.message}`);
    }

    // Left half (x=8, y=8): linear 0.5 white over black -> single sRGB encode MUST be ~188 (NOT 127!)
    const lo = (8 * W + 8) * 4;
    const halfPx = [tight[lo], tight[lo + 1], tight[lo + 2], tight[lo + 3]];
    obs.linear_half_alpha_srgb_px = halfPx;
    obs.linear_blend_single_srgb_ok =
      Math.abs(halfPx[0] - 188) <= 1 &&
      Math.abs(halfPx[1] - 188) <= 1 &&
      Math.abs(halfPx[2] - 188) <= 1 &&
      halfPx[3] === 255;

    // Verify right half has non-constant live rendered pixels
    let diffs = 0;
    const refR = tight[(8 * W + 40) * 4];
    for (let y = 0; y < H; y += 4) {
      for (let x = 34; x < W - 2; x += 4) {
        if (tight[(y * W + x) * 4] !== refR) diffs += 1;
      }
    }
    obs.scene_non_constant = diffs > 0;
    obs.scene_pixel_sha256 = await sha256HexBytes(tight);
    obs.native_submit_verified = obs.linear_blend_single_srgb_ok && obs.scene_non_constant;

    linearTarget.destroy();
    displayTarget.destroy();
    skyTex.destroy();
    whiteHalfTex.destroy();
    stripTex.destroy();
    frameBuf.destroy();
    layerBufHalf.destroy();
    layerBufScene.destroy();
    readbackBuf.destroy();

    if (obs.known_software_renderer || obs.is_fallback_adapter === true) {
      obs.classification = "software_webgpu";
      obs.verdict = "unknown";
    } else {
      // Hardware WebGPU additionally requires host GPU corroboration at the Node runner boundary.
      obs.classification = "unknown";
      obs.verdict = "unknown";
    }
  } catch (err) {
    obs.error = String(err?.message || err);
    obs.classification = obs.known_software_renderer ? "software_webgpu" : "unsupported";
    obs.verdict = "unknown";
  } finally {
    if (device) {
      try {
        device.destroy();
      } catch {
        // Ignore teardown errors
      }
    }
  }
  return obs;
}

// Feature-gated production activation for `/app_fast` and `/app_baseline` (`P2D-R1-H01`).
export async function activateParallax2D({
  state,
  bridge,
  activeRenderer,
  setStatus,
  setAlert,
  recordMark,
  options = {},
}) {
  if (!bridge || typeof bridge.parallax_session_create !== "function") {
    throw new Error("parallax_2d_bridge_missing_session_exports");
  }
  if (activeRenderer && typeof activeRenderer.setPlaying === "function") {
    activeRenderer.setPlaying(false);
  }
  state.playing = false;

  const viewportFrame = document.getElementById("viewport-frame");
  if (!viewportFrame) throw new Error("missing_viewport_frame");
  const treeHex =
    String(options.treeHex || viewportFrame.getAttribute("data-tree") || "").trim() ||
    "0000000000000000000000000000000000000000";

  // Hide existing 3D/checkpoint visual surfaces inside #viewport-frame cleanly
  const staticImg = document.getElementById("static-checkpoint");
  if (staticImg) staticImg.setAttribute("hidden", "hidden");
  for (const oldCanvas of viewportFrame.querySelectorAll("canvas")) {
    if (oldCanvas.id !== "v5-parallax-canvas") {
      oldCanvas.setAttribute("hidden", "hidden");
    }
  }

  let canvas = document.getElementById("v5-parallax-canvas");
  if (!canvas) {
    canvas = document.createElement("canvas");
    canvas.id = "v5-parallax-canvas";
    canvas.width = 320;
    canvas.height = 180;
    canvas.setAttribute("aria-label", "Jenevelle 2D Parallax Live Viewport");
    const statusNode = document.getElementById("v5-status-text");
    if (statusNode && statusNode.parentNode === viewportFrame) {
      viewportFrame.insertBefore(canvas, statusNode);
    } else {
      viewportFrame.appendChild(canvas);
    }
  }
  canvas.removeAttribute("hidden");

  const gl = canvas.getContext("webgl2", {
    antialias: false,
    alpha: false,
    preserveDrawingBuffer: true,
  });
  if (!gl) throw new Error("parallax_webgl2_context_unavailable");

  const sessionId = bridge.parallax_session_create(true);
  if (sessionId <= 0) throw new Error("parallax_session_create_failed");

  const engine = createLinearWebGl2ParallaxEngine(gl, bridge, canvas.width, canvas.height);
  const layerTextures = Object.create(null);
  let skyTex = null;
  let currentTexHeight = 0;

  function ensureLayerTextures(viewH) {
    if (currentTexHeight === viewH && skyTex) return;
    if (skyTex) gl.deleteTexture(skyTex);
    for (const k of Object.keys(layerTextures)) {
      gl.deleteTexture(layerTextures[k]);
      delete layerTextures[k];
    }
    const bufs = buildProceduralSceneLayerBuffers(viewH);
    skyTex = makeGlFloatTexture(gl, bufs.sky_lut.w, bufs.sky_lut.h, bufs.sky_lut.data);
    engine.setSkyLut(skyTex, bufs.sky_lut.h);
    for (const key of [
      "sky",
      "far_mountains",
      "mid_hills",
      "near_forest",
      "gameplay",
      "fg_canopy",
      "atlas_cloud",
    ]) {
      layerTextures[key] = makeGlFloatTexture(gl, bufs[key].w, bufs[key].h, bufs[key].data);
    }
    currentTexHeight = viewH;
  }

  ensureLayerTextures(canvas.height);

  let frameCount = 0;
  let lastPlan = null;
  let lastPixelSha256 = null;
  let lastViewportSnapshotId = 1;
  let lastTicket = 0;
  let generation = Math.max(1, Number(state.generation || 1));

  async function commitSnapshot(snap = {}) {
    const w = Math.max(1, Number(snap.width || canvas.width || 320));
    const h = Math.max(1, Number(snap.height || canvas.height || 180));
    const cx = String(snap.cx ?? "160");
    const cy = String(snap.cy ?? "90");
    const zoom = String(snap.zoom ?? "1");
    const haze = Number(snap.haze ?? 1.0);
    const vpSnapId = Number(snap.viewportSnapshotId ?? lastViewportSnapshotId);
    const ticket = Number(snap.ticket ?? lastTicket + 1);
    const gen = Number(snap.generation ?? generation);
    const tHex = String(snap.treeHex || treeHex);

    const raw = bridge.parallax_session_commit(
      sessionId,
      tHex,
      cx,
      cy,
      zoom,
      haze,
      w,
      h,
      vpSnapId,
      ticket,
      gen,
    );
    const plan = JSON.parse(raw);
    if (!plan.ok) {
      return { ok: false, error: plan.error || "PLAN_COMMIT_FAILED", plan };
    }

    if (canvas.width !== w || canvas.height !== h) {
      canvas.width = w;
      canvas.height = h;
      engine.resize(w, h);
    }
    ensureLayerTextures(h);

    engine.beginLinearPass(0, 0, 0, 1);
    for (const draw of plan.draws) {
      const tex = layerTextures[draw.layer_id];
      if (!tex) continue;
      engine.drawLayerUbo(tex, draw.ubo_floats);
    }
    engine.presentLinearToSrgb();

    const pixels = engine.readDisplayFullTopDown();
    const pxSha = await sha256HexBytes(pixels);

    frameCount += 1;
    lastPlan = plan;
    lastPixelSha256 = pxSha;
    lastViewportSnapshotId = vpSnapId;
    lastTicket = ticket;
    generation = gen;

    state.parallaxActive = true;
    state.parallaxSessionId = sessionId;
    state.parallaxBackend = "webgl2_linear_fbo";
    state.parallaxLinearFboFormat = engine.getLinearFboFormat();
    state.parallaxFrameCount = frameCount;
    state.parallaxGeneration = generation;
    state.parallaxViewportSnapshotId = vpSnapId;
    state.parallaxPlanDigest = plan.plan_digest;
    state.parallaxDrawCount = plan.draws.length;
    state.parallaxPoolNearForest = plan.pool_near_forest;
    state.parallaxPixelSha256 = pxSha;
    state.canvasMounted = true;
    if (typeof setStatus === "function") {
      setStatus(
        `2D Parallax live (${engine.getLinearFboFormat()} -> sRGB, draws=${plan.draws.length}, frame=${frameCount})`,
      );
    }
    if (typeof setAlert === "function") setAlert("");
    return {
      ok: true,
      plan,
      pixel_sha256: pxSha,
      width: w,
      height: h,
      linear_fbo_format: engine.getLinearFboFormat(),
    };
  }

  function admitVerifiedReceipt({
    receiptPath,
    receiptBodyUtf8,
    claimedReceiptSha256,
    receiptTreeHex,
    obsGen,
    adapterPresent = false,
    isFallbackCode = -1,
    knownSw = false,
    nativeSubmitVerified = false,
    hostGraphicsCorroborated = false,
    webgl2Live = true,
    staticCp = false,
    reqHw = false,
    observedVerdict = "passed",
    claimedVerdict = "passed",
  }) {
    return JSON.parse(
      bridge.parallax_session_admit_verified_receipt(
        sessionId,
        receiptPath,
        receiptBodyUtf8,
        claimedReceiptSha256,
        receiptTreeHex,
        obsGen,
        adapterPresent,
        isFallbackCode,
        knownSw,
        nativeSubmitVerified,
        hostGraphicsCorroborated,
        webgl2Live,
        staticCp,
        reqHw,
        observedVerdict,
        claimedVerdict,
      ),
    );
  }

  function dispose() {
    if (skyTex) gl.deleteTexture(skyTex);
    for (const k of Object.keys(layerTextures)) {
      gl.deleteTexture(layerTextures[k]);
      delete layerTextures[k];
    }
    engine.destroy();
  }

  const initial = await commitSnapshot({
    cx: "160",
    cy: "90",
    zoom: "1",
    haze: 1.0,
    width: 320,
    height: 180,
    viewportSnapshotId: 1,
    ticket: 1,
    generation,
    treeHex,
  });
  if (!initial.ok) {
    throw new Error(`initial_parallax_commit_failed:${initial.error}`);
  }
  if (typeof recordMark === "function") recordMark("parallax_2d_activated");

  return {
    sessionId,
    commitSnapshot,
    admitVerifiedReceipt,
    getState: () => ({
      sessionId,
      frameCount,
      generation,
      viewportSnapshotId: lastViewportSnapshotId,
      planDigest: lastPlan?.plan_digest || null,
      poolNearForest: lastPlan?.pool_near_forest || null,
      pixelSha256: lastPixelSha256,
      linearFboFormat: engine.getLinearFboFormat(),
      renderer: String(gl.getParameter(gl.RENDERER) || ""),
    }),
    dispose,
  };
}
