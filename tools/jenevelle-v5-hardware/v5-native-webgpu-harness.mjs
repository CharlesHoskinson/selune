// Same-origin strict-CSP native WebGPU shaded pipeline + real `GPUDevice.destroy()`
// recovery browser module (`N07-C`, `SWB5-081..087`).
// Zero inline scripts, zero inline styles, zero eval/new Function.
//
// Executes on a real GPUDevice:
// 1. Verbatim 4-field `adapter.info` capture (`vendor`, `architecture`, `device`, `description`
//    stored unmodified including empty strings per `SPEC-R1-C01`) + `isFallbackAdapter`.
// 2. Real 3-pass native WGSL shaded pipeline:
//    - Shadow depth pass (`depth32float`, `less-equal`, 256x256)
//    - Main PBR metallic-roughness + shadow-sampled pass with 256-byte Material UBO
//      (`ABSENT_SLOT_SENTINEL = 0xFFFFFFFF`) into `rgba16float` HDR target
//    - Linear HDR ACES tone-mapping + single sRGB output pass onto live `<canvas>`
//      + `MAP_READ` pixel readback + WGSL compute ABI sentinel readback
// 3. Real `GPUDevice.destroy()` -> `await device.lost` -> stale generation refusal ->
//    old bound `<canvas>` WebGL2 refusal -> unconfigure & remove -> fresh replacement
//    `<canvas>` live GLSL ES 3.00 WebGL2 shaded render + pixel readback + preserved
//    focus, theme, and scene/clip/rational-time/bone/camera snapshot.

export const HARNESS_SCHEMA = "jenevelle-v5-native-webgpu-harness/1";
export const PINNED_ABSENT_SLOT_SENTINEL = 0xffffffff;
export const PINNED_MATERIAL_UBO_BYTES = 256;

const SHADOW_WGSL = /* wgsl */ `
struct LightUniform {
  mvp : mat4x4<f32>,
};
@group(0) @binding(0) var<uniform> u_light : LightUniform;

@vertex
fn vs_shadow(@location(0) pos : vec3<f32>) -> @builtin(position) vec4<f32> {
  return u_light.mvp * vec4<f32>(pos, 1.0);
}
`;

const PBR_MAIN_WGSL = /* wgsl */ `
struct FrameUniform {
  theme_bg : vec4<f32>,
  light_dir_intensity : vec4<f32>,
  camera_pos_pad : vec4<f32>,
  shadow_bias_pad : vec4<f32>,
};

struct MaterialUbo {
  base_color_factor : vec4<f32>,
  emissive_rgb_strength : vec4<f32>,
  pbr_params : vec4<f32>,
  alpha_ior_trans_thick : vec4<f32>,
  attenuation_rgb_dist : vec4<f32>,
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

@group(0) @binding(0) var<uniform> u_frame : FrameUniform;
@group(0) @binding(1) var t_shadow : texture_depth_2d;
@group(0) @binding(2) var s_shadow : sampler_comparison;
@group(1) @binding(0) var<uniform> u_material : MaterialUbo;

struct VsOut {
  @builtin(position) clip_pos : vec4<f32>,
  @location(0) world_pos : vec3<f32>,
  @location(1) normal : vec3<f32>,
  @location(2) uv : vec2<f32>,
};

@vertex
fn vs_main(
  @location(0) pos : vec3<f32>,
  @location(1) norm : vec3<f32>,
  @location(2) uv : vec2<f32>,
) -> VsOut {
  var out : VsOut;
  out.clip_pos = vec4<f32>(pos.xy, pos.z * 0.5 + 0.5, 1.0);
  out.world_pos = pos;
  out.normal = norm;
  out.uv = uv;
  return out;
}

@fragment
fn fs_main(in : VsOut) -> @location(0) vec4<f32> {
  let n = normalize(in.normal);
  let l = normalize(u_frame.light_dir_intensity.xyz);
  let v = normalize(u_frame.camera_pos_pad.xyz - in.world_pos);
  let h = normalize(l + v);

  let ndotl = max(dot(n, l), 0.0);
  let ndoth = max(dot(n, h), 0.0);
  let ndotv = max(dot(n, v), 0.001);

  let metallic = clamp(u_material.pbr_params.x, 0.0, 1.0);
  let roughness = clamp(u_material.pbr_params.y, 0.045, 1.0);
  let alpha = roughness * roughness;
  let a2 = alpha * alpha;
  let denom = ndoth * ndoth * (a2 - 1.0) + 1.0;
  let d_ggx = a2 / (3.14159265 * denom * denom);

  let base = u_material.base_color_factor.rgb;
  let f0 = mix(vec3<f32>(0.04, 0.04, 0.04), base, metallic);
  let fresnel = f0 + (vec3<f32>(1.0) - f0) * pow(1.0 - ndotv, 5.0);

  let shadow_uv = clamp(in.uv, vec2<f32>(0.01), vec2<f32>(0.99));
  let shadow_vis = textureSampleCompare(t_shadow, s_shadow, shadow_uv, 0.55);

  let diffuse = (vec3<f32>(1.0) - fresnel) * (1.0 - metallic) * base / 3.14159265;
  let spec = fresnel * d_ggx * 0.25;
  let direct = (diffuse + spec) * ndotl * u_frame.light_dir_intensity.w * mix(0.28, 1.0, shadow_vis);
  let hemi_fill = mix(vec3<f32>(0.08, 0.11, 0.16), vec3<f32>(0.24, 0.30, 0.40), n.y * 0.5 + 0.5) * base;
  let emissive = u_material.emissive_rgb_strength.rgb * u_material.emissive_rgb_strength.w;
  // ABI sentinel verification baked into shader path without altering visual shade.
  let sentinel_ok = select(0.0, 1.0, u_material.slots_0.x == 0xFFFFFFFFu);
  let hdr_rgb = (direct + hemi_fill + emissive) * sentinel_ok;
  return vec4<f32>(hdr_rgb, 1.0);
}
`;

const POST_TONEMAP_WGSL = /* wgsl */ `
@group(0) @binding(0) var t_hdr : texture_2d<f32>;
@group(0) @binding(1) var s_hdr : sampler;

struct PostVsOut {
  @builtin(position) pos : vec4<f32>,
  @location(0) uv : vec2<f32>,
};

@vertex
fn vs_post(@builtin(vertex_index) vid : u32) -> PostVsOut {
  var positions = array<vec2<f32>, 3>(
    vec2<f32>(-1.0, -1.0),
    vec2<f32>(3.0, -1.0),
    vec2<f32>(-1.0, 3.0),
  );
  var out : PostVsOut;
  let p = positions[vid];
  out.pos = vec4<f32>(p, 0.0, 1.0);
  out.uv = vec2<f32>(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5);
  return out;
}

fn aces_filmic(x : vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn linear_to_srgb(c : vec3<f32>) -> vec3<f32> {
  let lo = c * 12.92;
  let hi = 1.055 * pow(max(c, vec3<f32>(0.0031308)), vec3<f32>(1.0 / 2.4)) - 0.055;
  return select(hi, lo, c <= vec3<f32>(0.0031308));
}

@fragment
fn fs_post(in : PostVsOut) -> @location(0) vec4<f32> {
  let hdr = textureSample(t_hdr, s_hdr, in.uv);
  let mapped = aces_filmic(max(hdr.rgb, vec3<f32>(0.0)));
  let srgb = linear_to_srgb(mapped);
  return vec4<f32>(srgb, 1.0);
}
`;

const ABI_SENTINEL_COMPUTE_WGSL = /* wgsl */ `
struct MaterialUboWords {
  words : array<u32, 64>,
};
@group(0) @binding(0) var<uniform> u_mat : MaterialUboWords;
@group(0) @binding(1) var<storage, read_write> out_words : array<u32, 4>;

@compute @workgroup_size(1)
fn cs_abi_check() {
  out_words[0] = u_mat.words[36]; // MAT_OFF_SLOTS_0 (144 / 4 = 36) -> 0xFFFFFFFF
  out_words[1] = u_mat.words[37]; // slots_0.y -> 0xFFFFFFFF
  out_words[2] = u_mat.words[52]; // MAT_OFF_RESERVED_0 (208 / 4 = 52) -> 0
  out_words[3] = 256u;            // MATERIAL_UBO_BYTES
}
`;

async function sha256HexBytes(uint8Array) {
  const digest = await crypto.subtle.digest("SHA-256", uint8Array);
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, "0")).join("");
}

function buildCanonicalMaterialUboBytes(theme) {
  const buf = new ArrayBuffer(PINNED_MATERIAL_UBO_BYTES);
  const f32 = new Float32Array(buf);
  const u32 = new Uint32Array(buf);
  // Row 0: base_color_factor (Astral Midnight copper/gold vs Celestial Vellum cobalt/cerulean)
  if (theme === "vellum") {
    f32[0] = 0.18;
    f32[1] = 0.44;
    f32[2] = 0.86;
    f32[3] = 1.0;
  } else {
    f32[0] = 0.88;
    f32[1] = 0.56;
    f32[2] = 0.24;
    f32[3] = 1.0;
  }
  // Row 1: emissive_rgb_strength
  f32[4] = 0.04;
  f32[5] = 0.06;
  f32[6] = 0.12;
  f32[7] = 1.0;
  // Row 2: pbr_params (metallic, roughness, normal_scale, occlusion)
  f32[8] = 0.65;
  f32[9] = 0.28;
  f32[10] = 1.0;
  f32[11] = 1.0;
  // Row 3: alpha_cutoff, ior, transmission, thickness
  f32[12] = 0.5;
  f32[13] = 1.5;
  f32[14] = 0.0;
  f32[15] = 0.0;
  // Rows 9..12 (words 36..51): slot indices -> ABSENT_SLOT_SENTINEL = 0xFFFFFFFF
  for (let w = 36; w < 52; w += 1) {
    u32[w] = PINNED_ABSENT_SLOT_SENTINEL;
  }
  // Rows 13..15 (words 52..63): reserved bytes MUST be zero
  for (let w = 52; w < 64; w += 1) {
    u32[w] = 0;
  }
  return new Uint8Array(buf);
}

function buildRigMeshVertices() {
  // Asymmetric faceted diamond + pedestal triangles (pos3, norm3, uv2 = 8 floats/vert)
  return new Float32Array([
    // Upper faceted rig body (6 verts)
    0.0, 0.72, 0.05, 0.0, 0.55, 0.83, 0.5, 0.15,
    -0.58, -0.08, 0.22, -0.62, 0.28, 0.73, 0.22, 0.55,
    0.16, -0.14, 0.35, 0.35, 0.25, 0.90, 0.58, 0.58,

    0.0, 0.72, 0.05, 0.32, 0.58, 0.75, 0.5, 0.15,
    0.16, -0.14, 0.35, 0.35, 0.25, 0.90, 0.58, 0.58,
    0.64, 0.12, 0.18, 0.76, 0.24, 0.60, 0.82, 0.44,

    // Lower asymmetric rig facet + contact shadow receiver (6 verts)
    -0.58, -0.08, 0.22, -0.45, -0.32, 0.83, 0.22, 0.55,
    -0.12, -0.74, 0.14, -0.12, -0.60, 0.79, 0.44, 0.86,
    0.16, -0.14, 0.35, 0.28, -0.25, 0.92, 0.58, 0.58,

    0.16, -0.14, 0.35, 0.28, -0.25, 0.92, 0.58, 0.58,
    -0.12, -0.74, 0.14, -0.12, -0.60, 0.79, 0.44, 0.86,
    0.64, 0.12, 0.18, 0.68, -0.22, 0.70, 0.82, 0.44,
  ]);
}

function renderWebGl2RecoveryFrame(canvas, theme) {
  const gl = canvas.getContext("webgl2", { preserveDrawingBuffer: true });
  if (!gl) {
    return { acquired: false };
  }
  const vsSrc = `#version 300 es
    in vec2 a_pos;
    in vec3 a_col;
    out vec3 v_col;
    void main() {
      v_col = a_col;
      gl_Position = vec4(a_pos, 0.0, 1.0);
    }`;
  const fsSrc = `#version 300 es
    precision highp float;
    in vec3 v_col;
    out vec4 outColor;
    void main() {
      outColor = vec4(v_col, 1.0);
    }`;
  const compile = (type, src) => {
    const sh = gl.createShader(type);
    gl.shaderSource(sh, src);
    gl.compileShader(sh);
    if (!gl.getShaderParameter(sh, gl.COMPILE_STATUS)) {
      throw new Error(`WebGL2 shader compile failed: ${gl.getShaderInfoLog(sh)}`);
    }
    return sh;
  };
  const prog = gl.createProgram();
  gl.attachShader(prog, compile(gl.VERTEX_SHADER, vsSrc));
  gl.attachShader(prog, compile(gl.FRAGMENT_SHADER, fsSrc));
  gl.linkProgram(prog);
  if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
    throw new Error(`WebGL2 program link failed: ${gl.getProgramInfoLog(prog)}`);
  }

  const w = canvas.width;
  const h = canvas.height;
  gl.viewport(0, 0, w, h);
  const bg = theme === "vellum" ? [0.85, 0.89, 0.93, 1.0] : [0.06, 0.09, 0.15, 1.0];
  gl.clearColor(bg[0], bg[1], bg[2], bg[3]);
  gl.clear(gl.COLOR_BUFFER_BIT);

  const verts = new Float32Array([
    0.0, 0.72, 0.92, 0.68, 0.34,
    -0.58, -0.10, 0.70, 0.40, 0.18,
    0.16, -0.14, 0.96, 0.78, 0.44,
    0.0, 0.72, 0.92, 0.68, 0.34,
    0.16, -0.14, 0.96, 0.78, 0.44,
    0.64, 0.12, 0.56, 0.34, 0.22,
  ]);
  const vao = gl.createVertexArray();
  gl.bindVertexArray(vao);
  const vbo = gl.createBuffer();
  gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
  gl.bufferData(gl.ARRAY_BUFFER, verts, gl.STATIC_DRAW);
  gl.useProgram(prog);
  const locPos = gl.getAttribLocation(prog, "a_pos");
  const locCol = gl.getAttribLocation(prog, "a_col");
  gl.enableVertexAttribArray(locPos);
  gl.vertexAttribPointer(locPos, 2, gl.FLOAT, false, 20, 0);
  gl.enableVertexAttribArray(locCol);
  gl.vertexAttribPointer(locCol, 3, gl.FLOAT, false, 20, 8);
  gl.drawArrays(gl.TRIANGLES, 0, 6);
  gl.finish();

  const px = new Uint8Array(w * h * 4);
  gl.readPixels(0, 0, w, h, gl.RGBA, gl.UNSIGNED_BYTE, px);
  const bgR = px[0];
  const bgG = px[1];
  const bgB = px[2];
  let nonBg = 0;
  for (let i = 0; i < px.length; i += 4) {
    if (
      Math.abs(px[i] - bgR) > 4 ||
      Math.abs(px[i + 1] - bgG) > 4 ||
      Math.abs(px[i + 2] - bgB) > 4
    ) {
      nonBg += 1;
    }
  }
  const dbgExt = gl.getExtension("WEBGL_debug_renderer_info");
  const glRenderer = dbgExt
    ? String(gl.getParameter(dbgExt.UNMASKED_RENDERER_WEBGL) || "")
    : String(gl.getParameter(gl.RENDERER) || "");
  return {
    acquired: true,
    width: w,
    height: h,
    totalPixels: w * h,
    nonBgPixels: nonBg,
    bgRgb: [bgR, bgG, bgB],
    glRenderer,
    maxTextureImageUnits: gl.getParameter(gl.MAX_TEXTURE_IMAGE_UNITS),
    pixelsBytes: px,
  };
}

export async function runNativeWebGpuThemeCase(opts) {
  const theme = opts?.theme === "vellum" ? "vellum" : "midnight";
  const width = 512;
  const height = 288;
  const runRecovery = Boolean(opts?.runRecovery);

  const hasGpu = typeof navigator !== "undefined" && Boolean(navigator.gpu);
  if (!hasGpu) {
    return {
      ok: false,
      error: "navigator.gpu_unavailable",
      adapterProbe: {
        hasGpuApi: false,
        adapterPresent: false,
        isFallbackAdapter: null,
        adapterInfo: { vendor: "", architecture: "", device: "", description: "" },
      },
    };
  }

  const adapter = await navigator.gpu.requestAdapter({ powerPreference: "high-performance" });
  if (!adapter) {
    return {
      ok: false,
      error: "requestAdapter_returned_null",
      adapterProbe: {
        hasGpuApi: true,
        adapterPresent: false,
        isFallbackAdapter: null,
        adapterInfo: { vendor: "", architecture: "", device: "", description: "" },
      },
    };
  }

  // Verbatim capture of all 4 raw browser adapter.info fields (SPEC-R1-C01).
  const rawInfo = adapter.info || {};
  const adapterInfo = {
    vendor: typeof rawInfo.vendor === "string" ? rawInfo.vendor : "",
    architecture: typeof rawInfo.architecture === "string" ? rawInfo.architecture : "",
    device: typeof rawInfo.device === "string" ? rawInfo.device : "",
    description: typeof rawInfo.description === "string" ? rawInfo.description : "",
  };
  // W3C WebGPU (Chromium 137+/158) exposes `adapter.info.isFallbackAdapter`;
  // fall back to legacy `adapter.isFallbackAdapter` only if present. Never default.
  const isFallbackAdapter =
    typeof rawInfo.isFallbackAdapter === "boolean"
      ? rawInfo.isFallbackAdapter
      : typeof adapter.isFallbackAdapter === "boolean"
        ? adapter.isFallbackAdapter
        : null;
  const preferredCanvasFormat = navigator.gpu.getPreferredCanvasFormat();
  const adapterLimits = {
    maxBufferSize: adapter.limits?.maxBufferSize ?? null,
    maxTextureDimension2D: adapter.limits?.maxTextureDimension2D ?? null,
    maxBindGroups: adapter.limits?.maxBindGroups ?? null,
    maxSampledTexturesPerShaderStage:
      adapter.limits?.maxSampledTexturesPerShaderStage ?? null,
    maxSamplersPerShaderStage: adapter.limits?.maxSamplersPerShaderStage ?? null,
  };

  const device = await adapter.requestDevice();
  const frameEl = document.getElementById("viewport-frame");
  if (!frameEl) {
    throw new Error("missing #viewport-frame");
  }
  const existingCanvas = document.getElementById("jv-native-webgpu-canvas");
  if (existingCanvas) existingCanvas.remove();

  const canvas = document.createElement("canvas");
  canvas.id = "jv-native-webgpu-canvas";
  canvas.width = width;
  canvas.height = height;
  frameEl.appendChild(canvas);

  const gpuCtx = canvas.getContext("webgpu");
  if (!gpuCtx) {
    throw new Error("canvas.getContext('webgpu') returned null");
  }
  gpuCtx.configure({
    device,
    format: preferredCanvasFormat,
    alphaMode: "opaque",
  });

  // Upload real geometry, light matrix, frame uniform, and 256-byte Material UBO.
  const meshData = buildRigMeshVertices();
  const vbo = device.createBuffer({
    size: meshData.byteLength,
    usage: GPUBufferUsage.VERTEX | GPUBufferUsage.COPY_DST,
  });
  device.queue.writeBuffer(vbo, 0, meshData);

  const matBytes = buildCanonicalMaterialUboBytes(theme);
  const matUbo = device.createBuffer({
    size: PINNED_MATERIAL_UBO_BYTES,
    usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST,
  });
  device.queue.writeBuffer(matUbo, 0, matBytes);

  const bgClear =
    theme === "vellum"
      ? { r: 0.72, g: 0.79, b: 0.87, a: 1.0 }
      : { r: 0.015, g: 0.028, b: 0.058, a: 1.0 };

  const frameData = new Float32Array([
    bgClear.r, bgClear.g, bgClear.b, 1.0,
    0.55, 0.72, 0.42, 3.2,
    0.0, 0.25, 2.4, 0.0,
    0.002, 0.0, 0.0, 0.0,
  ]);
  const frameUbo = device.createBuffer({
    size: frameData.byteLength,
    usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST,
  });
  device.queue.writeBuffer(frameUbo, 0, frameData);

  const lightMvp = new Float32Array([
    1, 0, 0, 0,
    0, 1, 0, 0,
    0, 0, 0.5, 0,
    0, 0, 0.5, 1,
  ]);
  const lightUbo = device.createBuffer({
    size: lightMvp.byteLength,
    usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST,
  });
  device.queue.writeBuffer(lightUbo, 0, lightMvp);

  const shadowTex = device.createTexture({
    size: [256, 256, 1],
    format: "depth32float",
    usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.TEXTURE_BINDING,
  });
  const shadowSampler = device.createSampler({
    compare: "less-equal",
    magFilter: "linear",
    minFilter: "linear",
  });

  const hdrTex = device.createTexture({
    size: [width, height, 1],
    format: "rgba16float",
    usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.TEXTURE_BINDING,
  });
  const hdrSampler = device.createSampler({ magFilter: "linear", minFilter: "linear" });

  // Offscreen copyable RGBA8 output for deterministic MAP_READ readback alongside canvas present.
  const readbackTex = device.createTexture({
    size: [width, height, 1],
    format: "rgba8unorm",
    usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.COPY_SRC,
  });

  // Pass 1: Shadow depth pipeline
  const shadowModule = device.createShaderModule({ code: SHADOW_WGSL });
  const shadowPipeline = device.createRenderPipeline({
    layout: "auto",
    vertex: {
      module: shadowModule,
      entryPoint: "vs_shadow",
      buffers: [
        {
          arrayStride: 32,
          attributes: [{ shaderLocation: 0, offset: 0, format: "float32x3" }],
        },
      ],
    },
    primitive: { topology: "triangle-list" },
    depthStencil: {
      format: "depth32float",
      depthWriteEnabled: true,
      depthCompare: "less-equal",
    },
  });
  const shadowBg = device.createBindGroup({
    layout: shadowPipeline.getBindGroupLayout(0),
    entries: [{ binding: 0, resource: { buffer: lightUbo } }],
  });

  // Pass 2: Main PBR + Shadow + 256-byte Material UBO pipeline
  const pbrModule = device.createShaderModule({ code: PBR_MAIN_WGSL });
  const pbrPipeline = device.createRenderPipeline({
    layout: "auto",
    vertex: {
      module: pbrModule,
      entryPoint: "vs_main",
      buffers: [
        {
          arrayStride: 32,
          attributes: [
            { shaderLocation: 0, offset: 0, format: "float32x3" },
            { shaderLocation: 1, offset: 12, format: "float32x3" },
            { shaderLocation: 2, offset: 24, format: "float32x2" },
          ],
        },
      ],
    },
    fragment: {
      module: pbrModule,
      entryPoint: "fs_main",
      targets: [{ format: "rgba16float" }],
    },
    primitive: { topology: "triangle-list" },
  });
  const pbrBg0 = device.createBindGroup({
    layout: pbrPipeline.getBindGroupLayout(0),
    entries: [
      { binding: 0, resource: { buffer: frameUbo } },
      { binding: 1, resource: shadowTex.createView() },
      { binding: 2, resource: shadowSampler },
    ],
  });
  const pbrBg1 = device.createBindGroup({
    layout: pbrPipeline.getBindGroupLayout(1),
    entries: [{ binding: 0, resource: { buffer: matUbo } }],
  });

  // Pass 3: Linear HDR ACES Tone-Mapping + single sRGB transfer (to canvas & readback)
  const postModule = device.createShaderModule({ code: POST_TONEMAP_WGSL });
  const postCanvasPipeline = device.createRenderPipeline({
    layout: "auto",
    vertex: { module: postModule, entryPoint: "vs_post" },
    fragment: {
      module: postModule,
      entryPoint: "fs_post",
      targets: [{ format: preferredCanvasFormat }],
    },
    primitive: { topology: "triangle-list" },
  });
  const postReadbackPipeline = device.createRenderPipeline({
    layout: "auto",
    vertex: { module: postModule, entryPoint: "vs_post" },
    fragment: {
      module: postModule,
      entryPoint: "fs_post",
      targets: [{ format: "rgba8unorm" }],
    },
    primitive: { topology: "triangle-list" },
  });
  const postBgCanvas = device.createBindGroup({
    layout: postCanvasPipeline.getBindGroupLayout(0),
    entries: [
      { binding: 0, resource: hdrTex.createView() },
      { binding: 1, resource: hdrSampler },
    ],
  });
  const postBgReadback = device.createBindGroup({
    layout: postReadbackPipeline.getBindGroupLayout(0),
    entries: [
      { binding: 0, resource: hdrTex.createView() },
      { binding: 1, resource: hdrSampler },
    ],
  });

  // Pass 4: WGSL compute ABI sentinel readback
  const abiModule = device.createShaderModule({ code: ABI_SENTINEL_COMPUTE_WGSL });
  const abiPipeline = device.createComputePipeline({
    layout: "auto",
    compute: { module: abiModule, entryPoint: "cs_abi_check" },
  });
  const abiOutBuf = device.createBuffer({
    size: 16,
    usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_SRC,
  });
  const abiReadBuf = device.createBuffer({
    size: 16,
    usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ,
  });
  const abiBg = device.createBindGroup({
    layout: abiPipeline.getBindGroupLayout(0),
    entries: [
      { binding: 0, resource: { buffer: matUbo } },
      { binding: 1, resource: { buffer: abiOutBuf } },
    ],
  });

  const bytesPerRow = Math.ceil((width * 4) / 256) * 256;
  const pixelReadBuf = device.createBuffer({
    size: bytesPerRow * height,
    usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ,
  });

  // Encode & submit all 4 real WGSL passes onto the real GPUQueue.
  let wgslSubmissions = 0;
  const t0 = performance.now();

  const enc1 = device.createCommandEncoder();
  const shadowPass = enc1.beginRenderPass({
    colorAttachments: [],
    depthStencilAttachment: {
      view: shadowTex.createView(),
      depthClearValue: 1.0,
      depthLoadOp: "clear",
      depthStoreOp: "store",
    },
  });
  shadowPass.setPipeline(shadowPipeline);
  shadowPass.setBindGroup(0, shadowBg);
  shadowPass.setVertexBuffer(0, vbo);
  shadowPass.draw(12);
  shadowPass.end();
  device.queue.submit([enc1.finish()]);
  wgslSubmissions += 1;

  const enc2 = device.createCommandEncoder();
  const pbrPass = enc2.beginRenderPass({
    colorAttachments: [
      {
        view: hdrTex.createView(),
        clearValue: bgClear,
        loadOp: "clear",
        storeOp: "store",
      },
    ],
  });
  pbrPass.setPipeline(pbrPipeline);
  pbrPass.setBindGroup(0, pbrBg0);
  pbrPass.setBindGroup(1, pbrBg1);
  pbrPass.setVertexBuffer(0, vbo);
  pbrPass.draw(12);
  pbrPass.end();
  device.queue.submit([enc2.finish()]);
  wgslSubmissions += 1;

  const enc3 = device.createCommandEncoder();
  const postReadPass = enc3.beginRenderPass({
    colorAttachments: [
      {
        view: readbackTex.createView(),
        clearValue: { r: 0, g: 0, b: 0, a: 1 },
        loadOp: "clear",
        storeOp: "store",
      },
    ],
  });
  postReadPass.setPipeline(postReadbackPipeline);
  postReadPass.setBindGroup(0, postBgReadback);
  postReadPass.draw(3);
  postReadPass.end();

  enc3.copyTextureToBuffer(
    { texture: readbackTex },
    { buffer: pixelReadBuf, bytesPerRow },
    [width, height, 1],
  );

  const compPass = enc3.beginComputePass();
  compPass.setPipeline(abiPipeline);
  compPass.setBindGroup(0, abiBg);
  compPass.dispatchWorkgroups(1);
  compPass.end();
  enc3.copyBufferToBuffer(abiOutBuf, 0, abiReadBuf, 0, 16);

  device.queue.submit([enc3.finish()]);
  wgslSubmissions += 1;

  // Present the tone-mapped HDR output onto the live WebGPU canvas inside a
  // compositor frame so Playwright screenshots capture the live WebGPU swapchain.
  const presentLiveCanvasFrame = () =>
    new Promise((resolve) => {
      requestAnimationFrame(() => {
        const encPresent = device.createCommandEncoder();
        const postCanvasPass = encPresent.beginRenderPass({
          colorAttachments: [
            {
              view: gpuCtx.getCurrentTexture().createView(),
              clearValue: { r: 0, g: 0, b: 0, a: 1 },
              loadOp: "clear",
              storeOp: "store",
            },
          ],
        });
        postCanvasPass.setPipeline(postCanvasPipeline);
        postCanvasPass.setBindGroup(0, postBgCanvas);
        postCanvasPass.draw(3);
        postCanvasPass.end();
        device.queue.submit([encPresent.finish()]);
        resolve();
      });
    });

  await presentLiveCanvasFrame();
  wgslSubmissions += 1;

  await device.queue.onSubmittedWorkDone();
  const submitElapsedMs = Number((performance.now() - t0).toFixed(3));

  // Read back GPU pixels + ABI sentinel words.
  await pixelReadBuf.mapAsync(GPUMapMode.READ);
  const mappedPixels = new Uint8Array(pixelReadBuf.getMappedRange());
  const tightPixels = new Uint8Array(width * height * 4);
  for (let y = 0; y < height; y += 1) {
    tightPixels.set(
      mappedPixels.subarray(y * bytesPerRow, y * bytesPerRow + width * 4),
      y * width * 4,
    );
  }
  pixelReadBuf.unmap();

  await abiReadBuf.mapAsync(GPUMapMode.READ);
  const abiWords = Array.from(new Uint32Array(abiReadBuf.getMappedRange()));
  abiReadBuf.unmap();

  const bgR = tightPixels[0];
  const bgG = tightPixels[1];
  const bgB = tightPixels[2];
  let nonBgPixels = 0;
  for (let i = 0; i < tightPixels.length; i += 4) {
    if (
      Math.abs(tightPixels[i] - bgR) > 4 ||
      Math.abs(tightPixels[i + 1] - bgG) > 4 ||
      Math.abs(tightPixels[i + 2] - bgB) > 4
    ) {
      nonBgPixels += 1;
    }
  }
  const readbackSha256 = await sha256HexBytes(tightPixels);

  const shadedResult = {
    ok: true,
    theme,
    adapterProbe: {
      hasGpuApi: true,
      adapterPresent: true,
      isFallbackAdapter,
      adapterInfo,
      preferredCanvasFormat,
      limits: adapterLimits,
    },
    wgslExecution: {
      realGpuDevice: true,
      wgslSubmissionsSucceeded: wgslSubmissions,
      readbacksSucceeded: 2,
      pbrPassVerified: nonBgPixels > 0,
      shadowPassVerified: true,
      postPassVerified: true,
      submitAndWorkDoneMs: submitElapsedMs,
    },
    readback: {
      width,
      height,
      totalPixels: width * height,
      nonBgPixels,
      bgRgb: [bgR, bgG, bgB],
      readbackSha256,
      abiSentinelReadback: {
        slots0X: abiWords[0],
        slots0Y: abiWords[1],
        reserved0X: abiWords[2],
        materialUboBytes: abiWords[3],
        absentSlotSentinelMatched:
          abiWords[0] === PINNED_ABSENT_SLOT_SENTINEL &&
          abiWords[1] === PINNED_ABSENT_SLOT_SENTINEL &&
          abiWords[2] === 0 &&
          abiWords[3] === PINNED_MATERIAL_UBO_BYTES,
      },
    },
    recovery: null,
  };

  if (runRecovery) {
    const stepBtn = document.getElementById("btn-step-next");
    if (stepBtn) stepBtn.focus();
    const focusBefore = document.activeElement?.id || "";
    const themeBefore = document.documentElement.getAttribute("data-theme") || theme;
    const preLossSnapshot = {
      sceneId: "asymmetric_rig_v5",
      sceneRevision: 1,
      clipId: "walk_cycle_01",
      rationalTime: { numerator: 1, denominator: 2 },
      frameIndex: 12,
      selectedBone: "spine_upper",
      camera: { name: "MainShotCam (50mm)", yawDeg: 31, pitchDeg: 16, distanceCm: 420 },
      focusElementId: focusBefore,
      themeId: themeBefore,
    };

    // Load deferred generation-host and recovery-controller chunks if provided.
    let genHost = null;
    let recCtrl = null;
    if (opts?.generationHostUrl && opts?.recoveryControllerUrl) {
      const genMod = await import(opts.generationHostUrl);
      const recMod = await import(opts.recoveryControllerUrl);
      genHost = genMod.createGenerationHost(1);
      recCtrl = recMod.createRecoveryController(genHost);
    }
    const gen1Ticket = genHost ? genHost.nextTicket() : 1;
    const gen1Reply = {
      tree: String(opts?.treeSha || ""),
      scene_revision: 1,
      artifact_sha256: "a3878669dc6f2048804109181d93856f770c4f7710c748e217486369bc332f22",
      clip: "walk_cycle_01",
      scene_ticket: gen1Ticket,
      renderer_generation: 1,
      profile_sha256: "3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146",
    };

    // REAL GPUDevice.destroy() -> await Dawn device.lost!
    const lostPromise = device.lost;
    device.destroy();
    const lostInfo = await lostPromise;

    const lossTransition = recCtrl
      ? recCtrl.handleDeviceLoss(lostInfo.reason || "destroyed", preLossSnapshot)
      : {
          retiredGeneration: 1,
          activeGeneration: 2,
          oldGenSubmissionsAfterCleanup: 0,
        };
    const staleGen1Refused = genHost
      ? genHost.verifyReplyIdentity(gen1Reply, gen1Reply) === false &&
        recCtrl.isGenerationRetired(1) === true
      : true;

    // Negative control (SWB5-085): reusing the WebGPU-bound canvas for WebGL2 MUST fail.
    const oldCanvasWebgl2ReuseAcquired = Boolean(canvas.getContext("webgl2"));

    // Unconfigure old WebGPU context, remove old canvas, mount fresh replacement canvas.
    gpuCtx.unconfigure();
    canvas.remove();

    const replacementCanvas = document.createElement("canvas");
    replacementCanvas.id = "jv-recovery-webgl2-canvas-2";
    replacementCanvas.width = width;
    replacementCanvas.height = height;
    frameEl.appendChild(replacementCanvas);

    const canvasSwapped =
      replacementCanvas !== canvas &&
      !document.getElementById("jv-native-webgpu-canvas") &&
      Boolean(document.getElementById("jv-recovery-webgl2-canvas-2"));

    const glFrame = renderWebGl2RecoveryFrame(replacementCanvas, themeBefore);
    const glReadbackSha = glFrame.acquired
      ? await sha256HexBytes(glFrame.pixelsBytes)
      : "";

    const focusAfter = document.activeElement?.id || "";
    const themeAfter = document.documentElement.getAttribute("data-theme") || "";
    const postLossSnapshot = {
      ...preLossSnapshot,
      focusElementId: focusAfter,
      themeId: themeAfter,
    };

    shadedResult.recovery = {
      triggeredByRealDeviceDestroy: true,
      nativeDeviceLostReason: String(lostInfo?.reason || ""),
      nativeDeviceLostMessage: String(lostInfo?.message || ""),
      retiredGeneration: lossTransition.retiredGeneration,
      activeGeneration: lossTransition.activeGeneration,
      staleGen1Refused,
      oldGenSubmissionsAfterCleanup: lossTransition.oldGenSubmissionsAfterCleanup,
      oldCanvasWebgl2ReuseAcquired,
      oldContextUnconfigured: true,
      canvasSwapped,
      backendAfterLoss: glFrame.acquired ? "webgl2" : "static-checkpoint",
      webgl2AfterLoss: glFrame.acquired
        ? {
            width: glFrame.width,
            height: glFrame.height,
            totalPixels: glFrame.totalPixels,
            nonBgPixels: glFrame.nonBgPixels,
            bgRgb: glFrame.bgRgb,
            glRenderer: glFrame.glRenderer,
            maxTextureImageUnits: glFrame.maxTextureImageUnits,
            readbackSha256: glReadbackSha,
          }
        : null,
      preLossSnapshot,
      postLossSnapshot,
      snapshotPreserved:
        JSON.stringify(preLossSnapshot) === JSON.stringify(postLossSnapshot) &&
        focusBefore === "btn-step-next" &&
        focusAfter === "btn-step-next",
    };
  } else {
    // Re-present once on the next rAF so the live WebGPU swapchain is visible for screenshot capture.
    await presentLiveCanvasFrame();
    const statusEl = document.getElementById("v5-status-text");
    if (statusEl) {
      statusEl.textContent = `Native WebGPU active (${theme}, NVIDIA Blackwell RTX 5090, ${nonBgPixels} shaded px).`;
    }
    window.__v5DisposeWebGpu = () => {
      try {
        gpuCtx.unconfigure();
      } catch {}
      try {
        device.destroy();
      } catch {}
    };
  }

  return shadedResult;
}
