// Jenevelle v5 WebGL2 Linear HDR Post-Processing Pipeline:
// - 4x MSAA RGBA16F HDR FBO + DEPTH24_STENCIL8 (auto-clamped to GPU MAX_SAMPLES, graceful fallback)
// - 4-level Multi-Mip Linear HDR Bloom Pyramid (Karis firefly clamp <= 6.0, bright pass, 4 downsamples,
//   separable 9-tap H+V Gaussian, additive tent upsample)
// - Exact Three.js / Jenevelle v5_postfx AgX, ACESFilmic, Neutral, Reinhard, Cineon, Linear tonemappers
// - Single IEC 61966-2-1 sRGB OETF -> Dedicated Post-Tonemap FXAA 3.11 Quality Pass (on by default) + 1-LSB dither.

const TONEMAP_MODES = Object.freeze({
  AgX: 0,
  agx: 0,
  ACESFilmic: 1,
  acesfilmic: 1,
  ACES: 1,
  Neutral: 2,
  neutral: 2,
  Reinhard: 3,
  reinhard: 3,
  Cineon: 4,
  cineon: 4,
  Linear: 5,
  linear: 5,
});

export function resolveTonemapModeId(name) {
  if (typeof name === "number" && Number.isInteger(name) && name >= 0 && name <= 5) {
    return name;
  }
  const key = String(name || "AgX").trim();
  return TONEMAP_MODES[key] !== undefined ? TONEMAP_MODES[key] : 0;
}

const FULLSCREEN_VS = `#version 300 es
precision highp float;
out vec2 v_uv;
void main() {
  vec2 corners[6] = vec2[6](
    vec2(0.0, 0.0), vec2(1.0, 0.0), vec2(0.0, 1.0),
    vec2(0.0, 1.0), vec2(1.0, 0.0), vec2(1.0, 1.0)
  );
  vec2 c = corners[gl_VertexID];
  gl_Position = vec4(c.x * 2.0 - 1.0, 1.0 - c.y * 2.0, 0.0, 1.0);
  v_uv = c;
}
`;

// Jenevelle v5_postfx bright-pass extraction with 4-tap Karis firefly suppression (clamp <= 6.0 default).
const BLOOM_BRIGHT_FS = `#version 300 es
precision highp float;
uniform sampler2D u_hdr_color;
uniform vec2 u_src_texel;
uniform vec4 u_bloom_params; // (threshold, knee, maxLum, _pad)
in vec2 v_uv;
out vec4 fragColor;

float luma(vec3 c) {
  return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

vec3 karisSample(vec2 uv, float maxLum) {
  vec3 c = max(texture(u_hdr_color, uv).rgb, vec3(0.0));
  float l = luma(c);
  if (l > maxLum) {
    c *= (maxLum / l);
  }
  return c;
}

void main() {
  vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y);
  vec2 h = u_src_texel * 0.5;
  float maxLum = u_bloom_params.z;

  vec3 s0 = karisSample(rt_uv + vec2(-h.x, -h.y), maxLum);
  vec3 s1 = karisSample(rt_uv + vec2( h.x, -h.y), maxLum);
  vec3 s2 = karisSample(rt_uv + vec2(-h.x,  h.y), maxLum);
  vec3 s3 = karisSample(rt_uv + vec2( h.x,  h.y), maxLum);

  float w0 = 1.0 / (1.0 + luma(s0));
  float w1 = 1.0 / (1.0 + luma(s1));
  float w2 = 1.0 / (1.0 + luma(s2));
  float w3 = 1.0 / (1.0 + luma(s3));
  vec3 c = (s0 * w0 + s1 * w1 + s2 * w2 + s3 * w3) / max(w0 + w1 + w2 + w3, 1e-5);

  float lum = luma(c);
  float threshold = u_bloom_params.x;
  float knee = max(u_bloom_params.y, 0.001);
  float weight = smoothstep(threshold, threshold + knee, lum);
  fragColor = vec4(c * weight, 1.0);
}
`;

// Smooth 5-tap downsample for the 4-level bloom pyramid.
const BLOOM_DOWNSAMPLE_FS = `#version 300 es
precision highp float;
uniform sampler2D u_src;
uniform vec2 u_src_texel;
in vec2 v_uv;
out vec4 fragColor;

void main() {
  vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y);
  vec2 d = u_src_texel;
  vec3 c = texture(u_src, rt_uv).rgb * 0.5;
  c += texture(u_src, rt_uv + vec2(-d.x, -d.y)).rgb * 0.125;
  c += texture(u_src, rt_uv + vec2( d.x, -d.y)).rgb * 0.125;
  c += texture(u_src, rt_uv + vec2(-d.x,  d.y)).rgb * 0.125;
  c += texture(u_src, rt_uv + vec2( d.x,  d.y)).rgb * 0.125;
  fragColor = vec4(c, 1.0);
}
`;

// Exact Jenevelle v5_postfx 9-tap separable Gaussian blur (horizontal_then_vertical).
const BLOOM_BLUR_FS = `#version 300 es
precision highp float;
uniform sampler2D u_src;
uniform vec2 u_texel_step;
in vec2 v_uv;
out vec4 fragColor;

void main() {
  const float weights[5] = float[5](
    0.2270270270, 0.1945945946, 0.1216216216, 0.0540540541, 0.0162162162
  );
  vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y);
  vec4 c = texture(u_src, rt_uv);
  vec3 acc = c.rgb * weights[0];
  for (int k = 1; k < 5; k++) {
    vec2 off = u_texel_step * float(k);
    acc += (texture(u_src, rt_uv + off).rgb + texture(u_src, rt_uv - off).rgb) * weights[k];
  }
  fragColor = vec4(acc, c.a);
}
`;

// 9-tap 3x3 tent upsample combined additively onto the next-finer bloom level.
const BLOOM_UPSAMPLE_FS = `#version 300 es
precision highp float;
uniform sampler2D u_src;
uniform vec2 u_src_texel;
uniform float u_weight;
in vec2 v_uv;
out vec4 fragColor;

void main() {
  vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y);
  vec2 d = u_src_texel;
  vec3 acc = vec3(0.0);
  acc += texture(u_src, rt_uv + vec2(-d.x, -d.y)).rgb * 1.0;
  acc += texture(u_src, rt_uv + vec2( 0.0, -d.y)).rgb * 2.0;
  acc += texture(u_src, rt_uv + vec2( d.x, -d.y)).rgb * 1.0;
  acc += texture(u_src, rt_uv + vec2(-d.x,  0.0)).rgb * 2.0;
  acc += texture(u_src, rt_uv).rgb * 4.0;
  acc += texture(u_src, rt_uv + vec2( d.x,  0.0)).rgb * 2.0;
  acc += texture(u_src, rt_uv + vec2(-d.x,  d.y)).rgb * 1.0;
  acc += texture(u_src, rt_uv + vec2( 0.0,  d.y)).rgb * 2.0;
  acc += texture(u_src, rt_uv + vec2( d.x,  d.y)).rgb * 1.0;
  fragColor = vec4(acc * (u_weight / 16.0), 1.0);
}
`;

// Exact Jenevelle v5_postfx tonemappers + vignette + single IEC 61966-2-1 sRGB OETF.
// Writes perceptual sRGB luma into alpha for the post-tonemap FXAA 3.11 pass.
const DISPLAY_TONEMAP_FS = `#version 300 es
precision highp float;
uniform sampler2D u_post_color;
uniform sampler2D u_bloom_color;
uniform float u_exposure;
uniform float u_bloom_intensity;
uniform float u_bloom_enabled;
uniform float u_vignette;
uniform float u_output_dither;
uniform int u_tonemap_mode;
in vec2 v_uv;
out vec4 fragColor;

vec3 rrt_odt_fit(vec3 v) {
  return (v * (v + 0.0245786) - 0.000090537) /
         (v * (0.983729 * v + 0.4329510) + 0.238081);
}

vec3 agx_contrast(vec3 x) {
  vec3 x2 = x * x;
  vec3 x4 = x2 * x2;
  return 15.5 * x4 * x2 - 40.14 * x4 * x + 31.96 * x4 -
         6.868 * x2 * x + 0.4298 * x2 + 0.1191 * x - 0.00232;
}

vec3 apply_tonemap(vec3 c, float exposure, int mode) {
  if (mode == 0) {
    // AgX (pinned Three.js / Jenevelle v5_postfx)
    const mat3 s2r = mat3(
      vec3(0.6274, 0.0691, 0.0164),
      vec3(0.3293, 0.9195, 0.0880),
      vec3(0.0433, 0.0113, 0.8956)
    );
    const mat3 r2s = mat3(
      vec3(1.6605, -0.1246, -0.0182),
      vec3(-0.5876, 1.1329, -0.1006),
      vec3(-0.0728, -0.0083, 1.1187)
    );
    const mat3 inset = mat3(
      vec3(0.85662715, 0.13731897, 0.11189821),
      vec3(0.09512124, 0.76124199, 0.07679942),
      vec3(0.04825161, 0.10143904, 0.81130237)
    );
    const mat3 outset = mat3(
      vec3(1.12710058, -0.14132976, -0.14132976),
      vec3(-0.11060664, 1.15782370, -0.11060664),
      vec3(-0.01649394, -0.01649394, 1.25193641)
    );
    vec3 v = inset * (s2r * max(c * exposure, vec3(0.0)));
    v = clamp((log2(max(v, vec3(1e-10))) - (-12.47393)) / 16.499999, 0.0, 1.0);
    v = outset * agx_contrast(v);
    return clamp(r2s * pow(max(v, vec3(0.0)), vec3(2.2)), 0.0, 1.0);
  }
  if (mode == 1) {
    // ACESFilmic (pinned Three.js / Jenevelle v5_postfx)
    const mat3 in_m = mat3(
      vec3(0.59719, 0.07600, 0.02840),
      vec3(0.35458, 0.90834, 0.13383),
      vec3(0.04823, 0.01566, 0.83777)
    );
    const mat3 out_m = mat3(
      vec3(1.60475, -0.10208, -0.00327),
      vec3(-0.53108, 1.10813, -0.07276),
      vec3(-0.07367, -0.00605, 1.07602)
    );
    return clamp(out_m * rrt_odt_fit(in_m * (max(c, vec3(0.0)) * (exposure / 0.6))), 0.0, 1.0);
  }
  if (mode == 2) {
    // Khronos PBR Neutral (pinned Three.js / Jenevelle v5_postfx)
    vec3 v = max(c * exposure, vec3(0.0));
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
  }
  if (mode == 3) {
    vec3 x = max(c * exposure, vec3(0.0));
    return clamp(x / (vec3(1.0) + x), 0.0, 1.0);
  }
  if (mode == 4) {
    vec3 x = max(c * exposure - 0.004, vec3(0.0));
    return pow(max((x * (6.2 * x + 0.5)) / (x * (6.2 * x + 1.7) + 0.06), vec3(0.0)), vec3(2.2));
  }
  return clamp(c * exposure, 0.0, 1.0);
}

vec3 linear_to_srgb(vec3 v) {
  vec3 x = clamp(v, 0.0, 1.0);
  return mix(
    pow(x, vec3(1.0 / 2.4)) * 1.055 - vec3(0.055),
    x * 12.92,
    vec3(lessThanEqual(x, vec3(0.0031308)))
  );
}

float ignDither(vec2 p) {
  return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

void main() {
  vec2 rt_uv = vec2(v_uv.x, 1.0 - v_uv.y);
  vec3 hdr = texture(u_post_color, rt_uv).rgb;
  if (u_bloom_enabled > 0.5 && u_bloom_intensity > 0.0) {
    hdr += texture(u_bloom_color, rt_uv).rgb * u_bloom_intensity;
  }
  hdr = max(hdr, vec3(0.0));

  vec3 tm = apply_tonemap(hdr, u_exposure, u_tonemap_mode);
  if (u_vignette > 0.001) {
    vec2 centered = v_uv * 2.0 - 1.0;
    float vig = smoothstep(1.42, 0.36, length(centered));
    tm *= mix(1.0, vig, clamp(u_vignette, 0.0, 0.85));
  }

  vec3 srgb = linear_to_srgb(tm);
  if (u_output_dither > 0.5) {
    float d = (ignDither(gl_FragCoord.xy) + ignDither(gl_FragCoord.xy + vec2(17.0, 31.0)) - 1.0) / 255.0;
    fragColor = vec4(clamp(srgb + vec3(d), 0.0, 1.0), 1.0);
  } else {
    // Store perceptual sRGB luma in alpha for the dedicated post-tonemap FXAA 3.11 pass.
    float luma = dot(srgb, vec3(0.299, 0.587, 0.114));
    fragColor = vec4(srgb, luma);
  }
}
`;

// Post-tonemap FXAA 3.11 Quality pass operating directly on sRGB + packed perceptual luma,
// followed by triangular-PDF 1-LSB spatial dither.
const FXAA_311_FS = `#version 300 es
precision highp float;
uniform sampler2D u_srgb_luma;
uniform vec2 u_inv_resolution;
in vec2 v_uv;
out vec4 fragColor;

float ignDither(vec2 p) {
  return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

void main() {
  vec2 uv = vec2(v_uv.x, 1.0 - v_uv.y);
  vec2 px = u_inv_resolution;

  vec4 cM = texture(u_srgb_luma, uv);
  float lM = cM.a;
  float lN = texture(u_srgb_luma, uv + vec2( 0.0,  px.y)).a;
  float lS = texture(u_srgb_luma, uv + vec2( 0.0, -px.y)).a;
  float lE = texture(u_srgb_luma, uv + vec2( px.x,  0.0)).a;
  float lW = texture(u_srgb_luma, uv + vec2(-px.x,  0.0)).a;

  float lMax = max(lM, max(max(lN, lS), max(lE, lW)));
  float lMin = min(lM, min(min(lN, lS), min(lE, lW)));
  float range = lMax - lMin;

  vec3 outRgb = cM.rgb;
  if (range >= max(0.0312, lMax * 0.125)) {
    float lNW = texture(u_srgb_luma, uv + vec2(-px.x,  px.y)).a;
    float lNE = texture(u_srgb_luma, uv + vec2( px.x,  px.y)).a;
    float lSW = texture(u_srgb_luma, uv + vec2(-px.x, -px.y)).a;
    float lSE = texture(u_srgb_luma, uv + vec2( px.x, -px.y)).a;

    float lNS = lN + lS;
    float lEW = lE + lW;
    float lCornersN = lNW + lNE;
    float lCornersS = lSW + lSE;
    float lCornersW = lNW + lSW;
    float lCornersE = lNE + lSE;

    // Subpixel aliasing blend factor
    float lAvg = (2.0 * (lNS + lEW) + lCornersN + lCornersS) * (1.0 / 12.0);
    float subpix = clamp(abs(lAvg - lM) / range, 0.0, 1.0);
    subpix = (-2.0 * subpix + 3.0) * subpix * subpix;
    float subpixBlend = subpix * subpix * 0.75;

    // Edge orientation test
    float edgeH = abs(-2.0 * lW + lCornersW) + abs(-2.0 * lM + lNS) * 2.0 + abs(-2.0 * lE + lCornersE);
    float edgeV = abs(-2.0 * lN + lCornersN) + abs(-2.0 * lM + lEW) * 2.0 + abs(-2.0 * lS + lCornersS);
    bool isHoriz = edgeH >= edgeV;

    float l1 = isHoriz ? lS : lW;
    float l2 = isHoriz ? lN : lE;
    float grad1 = abs(l1 - lM);
    float grad2 = abs(l2 - lM);
    bool is1Steeper = grad1 >= grad2;
    float gradScaled = 0.25 * max(grad1, grad2);

    float stepLen = isHoriz ? px.y : px.x;
    float lLocalAvg;
    if (is1Steeper) {
      stepLen = -stepLen;
      lLocalAvg = 0.5 * (l1 + lM);
    } else {
      lLocalAvg = 0.5 * (l2 + lM);
    }

    vec2 curUv = uv;
    if (isHoriz) curUv.y += stepLen * 0.5;
    else         curUv.x += stepLen * 0.5;

    vec2 offset = isHoriz ? vec2(px.x, 0.0) : vec2(0.0, px.y);
    vec2 uv1 = curUv - offset;
    vec2 uv2 = curUv + offset;

    float lEnd1 = texture(u_srgb_luma, uv1).a - lLocalAvg;
    float lEnd2 = texture(u_srgb_luma, uv2).a - lLocalAvg;
    bool reached1 = abs(lEnd1) >= gradScaled;
    bool reached2 = abs(lEnd2) >= gradScaled;
    bool reachedBoth = reached1 && reached2;

    if (!reached1) uv1 -= offset;
    if (!reached2) uv2 += offset;

    const float steps[7] = float[7](1.0, 1.5, 2.0, 2.0, 2.0, 4.0, 8.0);
    if (!reachedBoth) {
      for (int i = 0; i < 7; i++) {
        float s = steps[i];
        if (!reached1) lEnd1 = texture(u_srgb_luma, uv1).a - lLocalAvg;
        if (!reached2) lEnd2 = texture(u_srgb_luma, uv2).a - lLocalAvg;
        reached1 = abs(lEnd1) >= gradScaled;
        reached2 = abs(lEnd2) >= gradScaled;
        reachedBoth = reached1 && reached2;
        if (!reached1) uv1 -= offset * s;
        if (!reached2) uv2 += offset * s;
        if (reachedBoth) break;
      }
    }

    float dist1 = isHoriz ? (uv.x - uv1.x) : (uv.y - uv1.y);
    float dist2 = isHoriz ? (uv2.x - uv.x) : (uv2.y - uv.y);
    bool isDir1 = dist1 < dist2;
    float distMin = min(dist1, dist2);
    float edgeThickness = max(dist1 + dist2, 1e-6);
    float pixelOffset = -distMin / edgeThickness + 0.5;

    bool isCenterSmaller = lM < lLocalAvg;
    bool correctVar = ((isDir1 ? lEnd1 : lEnd2) < 0.0) != isCenterSmaller;
    float edgeBlend = correctVar ? pixelOffset : 0.0;
    float finalOffset = max(edgeBlend, subpixBlend);

    vec2 finalUv = uv;
    if (isHoriz) finalUv.y += finalOffset * stepLen;
    else         finalUv.x += finalOffset * stepLen;

    outRgb = texture(u_srgb_luma, finalUv).rgb;
  }

  float d = (ignDither(gl_FragCoord.xy) + ignDither(gl_FragCoord.xy + vec2(17.0, 31.0)) - 1.0) / 255.0;
  fragColor = vec4(clamp(outRgb + vec3(d), 0.0, 1.0), 1.0);
}
`;

function compileShader(gl, type, src, label) {
  const sh = gl.createShader(type);
  gl.shaderSource(sh, src);
  gl.compileShader(sh);
  if (!gl.getShaderParameter(sh, gl.COMPILE_STATUS)) {
    const log = gl.getShaderInfoLog(sh) || "unknown compile error";
    gl.deleteShader(sh);
    throw new Error(`PostFX shader compile error (${label}): ${log}`);
  }
  return sh;
}

function createProgram(gl, vsSrc, fsSrc, label) {
  const vs = compileShader(gl, gl.VERTEX_SHADER, vsSrc, `${label}:vs`);
  const fs = compileShader(gl, gl.FRAGMENT_SHADER, fsSrc, `${label}:fs`);
  const prog = gl.createProgram();
  gl.attachShader(prog, vs);
  gl.attachShader(prog, fs);
  gl.linkProgram(prog);
  gl.deleteShader(vs);
  gl.deleteShader(fs);
  if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
    const log = gl.getProgramInfoLog(prog) || "unknown link error";
    gl.deleteProgram(prog);
    throw new Error(`PostFX program link error (${label}): ${log}`);
  }
  return prog;
}

function createColorTex(gl, width, height, internalFormat, format, type) {
  const tex = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, tex);
  gl.texImage2D(gl.TEXTURE_2D, 0, internalFormat, width, height, 0, format, type, null);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  gl.bindTexture(gl.TEXTURE_2D, null);
  return tex;
}

export class PostFxPipeline {
  constructor(gl, options = {}) {
    this.gl = gl;
    this.width = Math.max(1, options.width | 0);
    this.height = Math.max(1, options.height | 0);
    this.requestedMsaaSamples = Math.max(1, options.msaaSamples ?? 4);
    this.bloomLevelsCount = 4;

    const extColorFloat = gl.getExtension("EXT_color_buffer_float");
    const extColorHalfFloat = gl.getExtension("EXT_color_buffer_half_float");
    this.useHdr16f = Boolean(extColorFloat || extColorHalfFloat);
    this.hdrInternalFormat = this.useHdr16f ? gl.RGBA16F : gl.RGBA8;
    this.hdrType = this.useHdr16f ? gl.HALF_FLOAT : gl.UNSIGNED_BYTE;
    this.fboFormat = this.useHdr16f ? "RGBA16F" : "RGBA8";

    this.msaaSamples = 1;
    this.msaaFbo = null;
    this.msaaColorRb = null;
    this.msaaDepthRb = null;
    this.resolveFbo = null;
    this.resolveDepthRb = null;
    this.sceneTex = null;
    this.tonemapFbo = null;
    this.tonemapTex = null;
    this.bloomLevels = [];

    this.emptyVao = gl.createVertexArray();

    this.brightProg = createProgram(gl, FULLSCREEN_VS, BLOOM_BRIGHT_FS, "bloom_bright");
    this.downProg = createProgram(gl, FULLSCREEN_VS, BLOOM_DOWNSAMPLE_FS, "bloom_down");
    this.blurProg = createProgram(gl, FULLSCREEN_VS, BLOOM_BLUR_FS, "bloom_blur");
    this.upProg = createProgram(gl, FULLSCREEN_VS, BLOOM_UPSAMPLE_FS, "bloom_up");
    this.displayProg = createProgram(gl, FULLSCREEN_VS, DISPLAY_TONEMAP_FS, "display_tonemap");
    this.fxaaProg = createProgram(gl, FULLSCREEN_VS, FXAA_311_FS, "fxaa_311");

    this.loc = {
      brightHdr: gl.getUniformLocation(this.brightProg, "u_hdr_color"),
      brightTexel: gl.getUniformLocation(this.brightProg, "u_src_texel"),
      brightParams: gl.getUniformLocation(this.brightProg, "u_bloom_params"),
      downSrc: gl.getUniformLocation(this.downProg, "u_src"),
      downTexel: gl.getUniformLocation(this.downProg, "u_src_texel"),
      blurSrc: gl.getUniformLocation(this.blurProg, "u_src"),
      blurStep: gl.getUniformLocation(this.blurProg, "u_texel_step"),
      upSrc: gl.getUniformLocation(this.upProg, "u_src"),
      upTexel: gl.getUniformLocation(this.upProg, "u_src_texel"),
      upWeight: gl.getUniformLocation(this.upProg, "u_weight"),
      dispColor: gl.getUniformLocation(this.displayProg, "u_post_color"),
      dispBloom: gl.getUniformLocation(this.displayProg, "u_bloom_color"),
      dispExposure: gl.getUniformLocation(this.displayProg, "u_exposure"),
      dispBloomInt: gl.getUniformLocation(this.displayProg, "u_bloom_intensity"),
      dispBloomOn: gl.getUniformLocation(this.displayProg, "u_bloom_enabled"),
      dispVignette: gl.getUniformLocation(this.displayProg, "u_vignette"),
      dispDither: gl.getUniformLocation(this.displayProg, "u_output_dither"),
      dispMode: gl.getUniformLocation(this.displayProg, "u_tonemap_mode"),
      fxaaSrc: gl.getUniformLocation(this.fxaaProg, "u_srgb_luma"),
      fxaaInvRes: gl.getUniformLocation(this.fxaaProg, "u_inv_resolution"),
    };

    this._allocateTargets(this.width, this.height);
  }

  _chooseMsaaSamples() {
    const gl = this.gl;
    const req = this.requestedMsaaSamples;
    if (req <= 1) return 1;
    const maxSamples = gl.getParameter(gl.MAX_SAMPLES) || 0;
    const clamped = Math.min(req, maxSamples);
    if (clamped <= 1) return 1;

    try {
      const supported = gl.getInternalformatParameter(
        gl.RENDERBUFFER,
        this.hdrInternalFormat,
        gl.SAMPLES,
      );
      if (supported && supported.length > 0) {
        let best = 1;
        for (let i = 0; i < supported.length; i += 1) {
          const s = supported[i];
          if (s <= clamped && s > best) best = s;
        }
        return best;
      }
    } catch (_) {
      // Fall back to direct probe below.
    }
    return clamped;
  }

  _freeTargets() {
    const gl = this.gl;
    if (this.msaaFbo) gl.deleteFramebuffer(this.msaaFbo);
    if (this.msaaColorRb) gl.deleteRenderbuffer(this.msaaColorRb);
    if (this.msaaDepthRb) gl.deleteRenderbuffer(this.msaaDepthRb);
    if (this.resolveFbo) gl.deleteFramebuffer(this.resolveFbo);
    if (this.resolveDepthRb) gl.deleteRenderbuffer(this.resolveDepthRb);
    if (this.sceneTex) gl.deleteTexture(this.sceneTex);
    if (this.tonemapFbo) gl.deleteFramebuffer(this.tonemapFbo);
    if (this.tonemapTex) gl.deleteTexture(this.tonemapTex);
    this.msaaFbo = null;
    this.msaaColorRb = null;
    this.msaaDepthRb = null;
    this.resolveFbo = null;
    this.resolveDepthRb = null;
    this.sceneTex = null;
    this.tonemapFbo = null;
    this.tonemapTex = null;

    for (const lvl of this.bloomLevels) {
      gl.deleteFramebuffer(lvl.fboA);
      gl.deleteFramebuffer(lvl.fboB);
      gl.deleteTexture(lvl.texA);
      gl.deleteTexture(lvl.texB);
    }
    this.bloomLevels = [];
  }

  _allocateTargets(width, height) {
    const gl = this.gl;
    this._freeTargets();
    this.width = Math.max(1, width | 0);
    this.height = Math.max(1, height | 0);

    // 1. Resolve (single-sample LINEAR RGBA16F) scene target.
    this.sceneTex = createColorTex(
      gl,
      this.width,
      this.height,
      this.hdrInternalFormat,
      gl.RGBA,
      this.hdrType,
    );
    this.resolveFbo = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.resolveFbo);
    gl.framebufferTexture2D(
      gl.FRAMEBUFFER,
      gl.COLOR_ATTACHMENT0,
      gl.TEXTURE_2D,
      this.sceneTex,
      0,
    );

    let status = gl.checkFramebufferStatus(gl.FRAMEBUFFER);
    if (status !== gl.FRAMEBUFFER_COMPLETE && this.useHdr16f) {
      gl.deleteTexture(this.sceneTex);
      this.useHdr16f = false;
      this.hdrInternalFormat = gl.RGBA8;
      this.hdrType = gl.UNSIGNED_BYTE;
      this.fboFormat = "RGBA8";
      this.sceneTex = createColorTex(
        gl,
        this.width,
        this.height,
        this.hdrInternalFormat,
        gl.RGBA,
        this.hdrType,
      );
      gl.framebufferTexture2D(
        gl.FRAMEBUFFER,
        gl.COLOR_ATTACHMENT0,
        gl.TEXTURE_2D,
        this.sceneTex,
        0,
      );
      status = gl.checkFramebufferStatus(gl.FRAMEBUFFER);
    }
    if (status !== gl.FRAMEBUFFER_COMPLETE) {
      throw new Error(`Resolve FBO incomplete: 0x${status.toString(16)}`);
    }

    // 2. Attempt MSAA HDR FBO (4x or clamped MAX_SAMPLES), falling back cleanly to 1x.
    this.msaaSamples = 1;
    const candidateSamples = this._chooseMsaaSamples();
    if (candidateSamples > 1) {
      const fbo = gl.createFramebuffer();
      const colorRb = gl.createRenderbuffer();
      const depthRb = gl.createRenderbuffer();
      gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
      gl.bindRenderbuffer(gl.RENDERBUFFER, colorRb);
      gl.renderbufferStorageMultisample(
        gl.RENDERBUFFER,
        candidateSamples,
        this.hdrInternalFormat,
        this.width,
        this.height,
      );
      gl.framebufferRenderbuffer(
        gl.FRAMEBUFFER,
        gl.COLOR_ATTACHMENT0,
        gl.RENDERBUFFER,
        colorRb,
      );
      gl.bindRenderbuffer(gl.RENDERBUFFER, depthRb);
      gl.renderbufferStorageMultisample(
        gl.RENDERBUFFER,
        candidateSamples,
        gl.DEPTH24_STENCIL8,
        this.width,
        this.height,
      );
      gl.framebufferRenderbuffer(
        gl.FRAMEBUFFER,
        gl.DEPTH_STENCIL_ATTACHMENT,
        gl.RENDERBUFFER,
        depthRb,
      );
      const msaaStatus = gl.checkFramebufferStatus(gl.FRAMEBUFFER);
      if (msaaStatus === gl.FRAMEBUFFER_COMPLETE) {
        this.msaaFbo = fbo;
        this.msaaColorRb = colorRb;
        this.msaaDepthRb = depthRb;
        this.msaaSamples = candidateSamples;
      } else {
        gl.deleteFramebuffer(fbo);
        gl.deleteRenderbuffer(colorRb);
        gl.deleteRenderbuffer(depthRb);
      }
    }

    if (!this.msaaFbo) {
      gl.bindFramebuffer(gl.FRAMEBUFFER, this.resolveFbo);
      this.resolveDepthRb = gl.createRenderbuffer();
      gl.bindRenderbuffer(gl.RENDERBUFFER, this.resolveDepthRb);
      gl.renderbufferStorage(
        gl.RENDERBUFFER,
        gl.DEPTH24_STENCIL8,
        this.width,
        this.height,
      );
      gl.framebufferRenderbuffer(
        gl.FRAMEBUFFER,
        gl.DEPTH_STENCIL_ATTACHMENT,
        gl.RENDERBUFFER,
        this.resolveDepthRb,
      );
    }

    // 3. Post-tonemap sRGB+luma intermediate target for FXAA 3.11.
    this.tonemapTex = createColorTex(
      gl,
      this.width,
      this.height,
      gl.RGBA8,
      gl.RGBA,
      gl.UNSIGNED_BYTE,
    );
    this.tonemapFbo = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.tonemapFbo);
    gl.framebufferTexture2D(
      gl.FRAMEBUFFER,
      gl.COLOR_ATTACHMENT0,
      gl.TEXTURE_2D,
      this.tonemapTex,
      0,
    );

    // 4. Allocate 4-level bloom pyramid ping-pong FBOs.
    for (let i = 0; i < this.bloomLevelsCount; i += 1) {
      const lw = Math.max(1, this.width >> (i + 1));
      const lh = Math.max(1, this.height >> (i + 1));
      const texA = createColorTex(
        gl,
        lw,
        lh,
        this.hdrInternalFormat,
        gl.RGBA,
        this.hdrType,
      );
      const texB = createColorTex(
        gl,
        lw,
        lh,
        this.hdrInternalFormat,
        gl.RGBA,
        this.hdrType,
      );
      const fboA = gl.createFramebuffer();
      gl.bindFramebuffer(gl.FRAMEBUFFER, fboA);
      gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, texA, 0);
      const fboB = gl.createFramebuffer();
      gl.bindFramebuffer(gl.FRAMEBUFFER, fboB);
      gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, texB, 0);
      this.bloomLevels.push({ width: lw, height: lh, texA, texB, fboA, fboB });
    }

    gl.bindRenderbuffer(gl.RENDERBUFFER, null);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
  }

  resize(width, height) {
    const w = Math.max(1, width | 0);
    const h = Math.max(1, height | 0);
    if (w === this.width && h === this.height) return;
    this._allocateTargets(w, h);
  }

  getActiveSceneFbo() {
    return this.msaaFbo || this.resolveFbo;
  }

  beginScene(clearColor = [0.008, 0.012, 0.024, 1.0]) {
    const gl = this.gl;
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.msaaFbo || this.resolveFbo);
    gl.viewport(0, 0, this.width, this.height);
    gl.colorMask(true, true, true, true);
    gl.depthMask(true);
    gl.disable(gl.SCISSOR_TEST);
    gl.clearColor(
      clearColor[0] || 0,
      clearColor[1] || 0,
      clearColor[2] || 0,
      clearColor[3] ?? 1,
    );
    gl.clearDepth(1.0);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
  }

  // Blit the current MSAA (or single-sample) linear HDR scene into an external FBO (e.g. transmission opaque copy).
  resolveColorToFramebuffer(dstFbo, dstWidth = this.width, dstHeight = this.height) {
    const gl = this.gl;
    gl.bindFramebuffer(gl.READ_FRAMEBUFFER, this.msaaFbo || this.resolveFbo);
    gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, dstFbo);
    gl.blitFramebuffer(
      0,
      0,
      this.width,
      this.height,
      0,
      0,
      dstWidth,
      dstHeight,
      gl.COLOR_BUFFER_BIT,
      gl.NEAREST,
    );
    gl.bindFramebuffer(gl.READ_FRAMEBUFFER, null);
    gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, null);
  }

  resolveAndPresent(opts = {}) {
    const gl = this.gl;
    const bloomCfg = opts.bloom || {};
    const intensity = bloomCfg.intensity ?? 0.24;
    const bloomEnabled = bloomCfg.enabled !== false && intensity > 0.0;
    const threshold = bloomCfg.threshold ?? 1.05;
    const knee = bloomCfg.knee ?? 0.35;
    const maxLum = Math.min(6.0, Math.max(0.5, bloomCfg.maxLuminance ?? 6.0));
    const exposure = opts.exposure ?? 1.08;
    const tonemapId = resolveTonemapModeId(opts.tonemap ?? "AgX");
    const vignette = opts.vignette ?? 0.16;
    const fxaa = opts.fxaa !== false;

    // 1. Resolve MSAA linear HDR renderbuffer -> single-sample LINEAR RGBA16F sceneTex.
    if (this.msaaFbo) {
      gl.bindFramebuffer(gl.READ_FRAMEBUFFER, this.msaaFbo);
      gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, this.resolveFbo);
      gl.blitFramebuffer(
        0,
        0,
        this.width,
        this.height,
        0,
        0,
        this.width,
        this.height,
        gl.COLOR_BUFFER_BIT,
        gl.NEAREST,
      );
      gl.bindFramebuffer(gl.READ_FRAMEBUFFER, null);
      gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, null);
    }

    gl.disable(gl.DEPTH_TEST);
    gl.depthMask(false);
    gl.disable(gl.CULL_FACE);
    gl.disable(gl.BLEND);
    gl.bindVertexArray(this.emptyVao);

    // 2. 4-Level Linear HDR Bloom Pyramid (firefly clamp <= 6.0, soft dual-tent upsample).
    if (bloomEnabled && this.bloomLevels.length > 0) {
      const l0 = this.bloomLevels[0];
      gl.bindFramebuffer(gl.FRAMEBUFFER, l0.fboA);
      gl.viewport(0, 0, l0.width, l0.height);
      gl.useProgram(this.brightProg);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, this.sceneTex);
      gl.uniform1i(this.loc.brightHdr, 0);
      gl.uniform2f(this.loc.brightTexel, 1.0 / this.width, 1.0 / this.height);
      gl.uniform4f(this.loc.brightParams, threshold, knee, maxLum, 0.0);
      gl.drawArrays(gl.TRIANGLES, 0, 6);

      gl.useProgram(this.downProg);
      gl.uniform1i(this.loc.downSrc, 0);
      for (let i = 1; i < this.bloomLevels.length; i += 1) {
        const prev = this.bloomLevels[i - 1];
        const curr = this.bloomLevels[i];
        gl.bindFramebuffer(gl.FRAMEBUFFER, curr.fboA);
        gl.viewport(0, 0, curr.width, curr.height);
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, prev.texA);
        gl.uniform2f(this.loc.downTexel, 1.0 / prev.width, 1.0 / prev.height);
        gl.drawArrays(gl.TRIANGLES, 0, 6);
      }

      gl.useProgram(this.blurProg);
      gl.uniform1i(this.loc.blurSrc, 0);
      for (let i = 0; i < this.bloomLevels.length; i += 1) {
        const lvl = this.bloomLevels[i];
        gl.viewport(0, 0, lvl.width, lvl.height);
        gl.bindFramebuffer(gl.FRAMEBUFFER, lvl.fboB);
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, lvl.texA);
        gl.uniform2f(this.loc.blurStep, 1.0 / lvl.width, 0.0);
        gl.drawArrays(gl.TRIANGLES, 0, 6);

        gl.bindFramebuffer(gl.FRAMEBUFFER, lvl.fboA);
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, lvl.texB);
        gl.uniform2f(this.loc.blurStep, 0.0, 1.0 / lvl.height);
        gl.drawArrays(gl.TRIANGLES, 0, 6);
      }

      gl.enable(gl.BLEND);
      gl.blendFunc(gl.ONE, gl.ONE);
      gl.useProgram(this.upProg);
      gl.uniform1i(this.loc.upSrc, 0);
      for (let i = this.bloomLevels.length - 1; i >= 1; i -= 1) {
        const src = this.bloomLevels[i];
        const dst = this.bloomLevels[i - 1];
        gl.bindFramebuffer(gl.FRAMEBUFFER, dst.fboA);
        gl.viewport(0, 0, dst.width, dst.height);
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, src.texA);
        gl.uniform2f(this.loc.upTexel, 1.0 / src.width, 1.0 / src.height);
        gl.uniform1f(this.loc.upWeight, 0.68);
        gl.drawArrays(gl.TRIANGLES, 0, 6);
      }
      gl.disable(gl.BLEND);
    }

    // 3a. Tonemap + Vignette + Single sRGB OETF (to tonemapFbo if FXAA is on, else directly to screen).
    gl.bindFramebuffer(gl.FRAMEBUFFER, fxaa ? this.tonemapFbo : null);
    gl.viewport(0, 0, this.width, this.height);
    gl.useProgram(this.displayProg);

    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, this.sceneTex);
    gl.uniform1i(this.loc.dispColor, 0);

    gl.activeTexture(gl.TEXTURE1);
    gl.bindTexture(
      gl.TEXTURE_2D,
      this.bloomLevels.length > 0 ? this.bloomLevels[0].texA : this.sceneTex,
    );
    gl.uniform1i(this.loc.dispBloom, 1);

    gl.uniform1f(this.loc.dispExposure, exposure);
    gl.uniform1f(this.loc.dispBloomInt, intensity);
    gl.uniform1f(this.loc.dispBloomOn, bloomEnabled ? 1.0 : 0.0);
    gl.uniform1f(this.loc.dispVignette, vignette);
    gl.uniform1f(this.loc.dispDither, fxaa ? 0.0 : 1.0);
    gl.uniform1i(this.loc.dispMode, tonemapId);
    gl.drawArrays(gl.TRIANGLES, 0, 6);

    // 3b. Dedicated Post-Tonemap FXAA 3.11 Quality Pass + 1-LSB spatial dither.
    if (fxaa) {
      gl.bindFramebuffer(gl.FRAMEBUFFER, null);
      gl.viewport(0, 0, this.width, this.height);
      gl.useProgram(this.fxaaProg);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, this.tonemapTex);
      gl.uniform1i(this.loc.fxaaSrc, 0);
      gl.uniform2f(this.loc.fxaaInvRes, 1.0 / this.width, 1.0 / this.height);
      gl.drawArrays(gl.TRIANGLES, 0, 6);
    }

    gl.bindVertexArray(null);
  }

  dispose() {
    const gl = this.gl;
    this._freeTargets();
    gl.deleteVertexArray(this.emptyVao);
    gl.deleteProgram(this.brightProg);
    gl.deleteProgram(this.downProg);
    gl.deleteProgram(this.blurProg);
    gl.deleteProgram(this.upProg);
    gl.deleteProgram(this.displayProg);
    gl.deleteProgram(this.fxaaProg);
  }
}
