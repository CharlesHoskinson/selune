// Hand-written post chain (three r170 core has no EffectComposer).
//   scene A, scene B -> [bright pass + dissolve, 1/2 res] -> down 1/4 .. 1/32 -> tent up to 1/2
//   -> [dissolve + bloom + highlight roll-off + vignette + sRGB + grain + dither, full res].
// Full-resolution passes: one (the final). Everything else runs at 1/2 res or smaller.
// Owner: animator 01-POLISH. The engine depends on this interface only:
//   new Post(renderer); post.setSize(w, h); post.targetA, post.targetB (WebGLRenderTarget);
//   post.render(weightA, weightB, t); post.dispose(); post.ok (false: engine draws direct).
// Everything here is a function of t. No Math.random, no frame counters. render() allocates nothing.
import * as THREE from '../../../../mars-3d/vendor/three.module.min.js';
import { colors } from './palette.js';

const LEVELS = 5;                                   // 1/2, 1/4, 1/8, 1/16, 1/32
// How much each level adds on the way up. The finest level is kept low so hairlines stay hairlines;
// the wide levels carry the glow.
const LEVEL_W = [0.22, 0.45, 0.7, 0.85, 1.0];

const VS = `
varying vec2 vUv;
void main() { vUv = uv; gl_Position = vec4(position.xy, 0.0, 1.0); }`;

// Dissolve, soft-knee threshold and the first down-sample in one pass. Five bilinear taps
// (centre and four diagonals one source texel out) cover a 4x4 footprint, so a 1 px hairline
// never aliases into the half-res level; each tap is weighted by 1 / (1 + luma) so overlapping
// additive points do not make fireflies.
// Bloom levels in 8-bit targets (no half-float colour buffers) are stored as sqrt(c): the glow
// values are small, and linear 8-bit steps would band into visible rectangles.
const CODEC = `
#ifdef ENC8
vec3 enc(vec3 c) { return sqrt(max(c, 0.0)); }
vec3 dec(vec3 c) { return c * c; }
#else
vec3 enc(vec3 c) { return c; }
vec3 dec(vec3 c) { return c; }
#endif
`;

const BRIGHT_FS = CODEC + `
uniform sampler2D tA; uniform sampler2D tB; uniform float wA; uniform float wB;
uniform vec2 uTexel; uniform float uThreshold; uniform float uKnee;
varying vec2 vUv;
vec3 src(vec2 uv) { return texture2D(tA, uv).rgb * wA + texture2D(tB, uv).rgb * wB; }
vec4 tap(vec2 uv, float w) { vec3 c = src(uv); float k = w / (1.0 + max(c.r, max(c.g, c.b))); return vec4(c * k, k); }
void main() {
  vec4 s = tap(vUv, 0.5);
  s += tap(vUv + vec2(-uTexel.x, -uTexel.y), 0.125); s += tap(vUv + vec2(uTexel.x, -uTexel.y), 0.125);
  s += tap(vUv + vec2(-uTexel.x, uTexel.y), 0.125);  s += tap(vUv + vec2(uTexel.x, uTexel.y), 0.125);
  vec3 c = s.rgb / s.a;
  float l = max(c.r, max(c.g, c.b));
  float k = min(uKnee, uThreshold);                 // a knee wider than the threshold would lift the ground
  float q = clamp(l - uThreshold + k, 0.0, 2.0 * k);
  q = q * q / (4.0 * k + 1e-4);
  gl_FragColor = vec4(enc(c * max(q, l - uThreshold) / max(l, 1e-4)), 1.0);
}`;

const DOWN_FS = CODEC + `
uniform sampler2D tSrc; uniform vec2 uTexel;
varying vec2 vUv;
void main() {
  vec3 c = dec(texture2D(tSrc, vUv).rgb) * 0.5;
  c += (dec(texture2D(tSrc, vUv + vec2(-uTexel.x, -uTexel.y)).rgb) + dec(texture2D(tSrc, vUv + vec2(uTexel.x, -uTexel.y)).rgb)
      + dec(texture2D(tSrc, vUv + vec2(-uTexel.x, uTexel.y)).rgb) + dec(texture2D(tSrc, vUv + vec2(uTexel.x, uTexel.y)).rgb)) * 0.125;
  gl_FragColor = vec4(enc(c), 1.0);
}`;

// 3x3 tent over the coarser level, plus this level's own down-sample with weight uW.
const UP_FS = CODEC + `
uniform sampler2D tSrc; uniform sampler2D tAdd; uniform vec2 uTexel; uniform float uW; uniform float uSrcW;
varying vec2 vUv;
void main() {
  vec2 d = uTexel;
  vec3 c = dec(texture2D(tSrc, vUv).rgb) * 4.0;
  c += (dec(texture2D(tSrc, vUv + vec2(d.x, 0.0)).rgb) + dec(texture2D(tSrc, vUv - vec2(d.x, 0.0)).rgb)
      + dec(texture2D(tSrc, vUv + vec2(0.0, d.y)).rgb) + dec(texture2D(tSrc, vUv - vec2(0.0, d.y)).rgb)) * 2.0;
  c += dec(texture2D(tSrc, vUv + d).rgb) + dec(texture2D(tSrc, vUv - d).rgb)
     + dec(texture2D(tSrc, vUv + vec2(d.x, -d.y)).rgb) + dec(texture2D(tSrc, vUv + vec2(-d.x, d.y)).rgb);
  gl_FragColor = vec4(enc(c * (uSrcW / 16.0) + dec(texture2D(tAdd, vUv).rgb) * uW), 1.0);
}`;

const FINAL_FS = CODEC + `
uniform sampler2D tA; uniform sampler2D tB; uniform float wA; uniform float wB;
uniform sampler2D tBloom; uniform vec2 uBloomTexel;
uniform float uBloom; uniform float uVignette; uniform float uGrain; uniform float uTime; uniform float uShoulder;
uniform vec2 uRes; uniform vec3 uFloor;
varying vec2 vUv;
uint pcg(uint v) { uint s = v * 747796405u + 2891336453u; uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u; return (w >> 22u) ^ w; }
float rnd(uvec2 p, uint f, uint ch) { return float(pcg(p.x + pcg(p.y + pcg(f * 4u + ch)))) * (1.0 / 4294967296.0); }
void main() {
  vec3 c = texture2D(tA, vUv).rgb * wA + texture2D(tB, vUv).rgb * wB;
  // last tent on the way up, at full res: no blocky half-res texels
  vec2 d = uBloomTexel * 0.5;
  vec3 b = dec(texture2D(tBloom, vUv + d).rgb) + dec(texture2D(tBloom, vUv - d).rgb)
         + dec(texture2D(tBloom, vUv + vec2(d.x, -d.y)).rgb) + dec(texture2D(tBloom, vUv + vec2(-d.x, d.y)).rgb);
  c += b * (0.25 * uBloom);
  // highlight roll-off: hue-preserving shoulder above uShoulder, asymptote 1, so overlapping
  // additive lines do not clip to white
  float m = max(c.r, max(c.g, c.b));
  if (m > uShoulder) { float r = 1.0 - uShoulder; c *= (uShoulder + r * (1.0 - exp(-(m - uShoulder) / r))) / m; }
  // vignette toward surfaceLow
  vec2 q = (vUv - 0.5) * vec2(uRes.x / uRes.y, 1.0);
  float v = smoothstep(0.3, 1.15, length(q));
  c = mix(c, uFloor, v * v * uVignette);
  gl_FragColor = vec4(c, 1.0);
  #include <colorspace_fragment>
  // grain: monochrome, a function of (pixel, floor(t * 24)), strongest in the mid-tones and faint
  // on the dark ground; then a triangular dither of one 8-bit step against banding
  uvec2 p = uvec2(gl_FragCoord.xy);
  uint f = uint(floor(uTime * 24.0 + 0.0001)) & 0xffffu;
  vec3 s = gl_FragColor.rgb;
  float lum = dot(s, vec3(0.2126, 0.7152, 0.0722));
  float g = (rnd(p, f, 0u) + rnd(p, f, 1u) - 1.0) * uGrain * (0.3 + 2.8 * lum * (1.0 - lum));
  vec3 dither = vec3(rnd(p, f, 2u), rnd(p, f, 3u), rnd(p, f, 4u)) + vec3(rnd(p, f, 5u), rnd(p, f, 6u), rnd(p, f, 7u)) - 1.0;
  gl_FragColor.rgb = s + g + dither * (1.0 / 255.0);
}`;

export class Post {
  constructor(renderer) {
    this.renderer = renderer;
    this.ok = false;
    this.settings = { bloom: 1.2, threshold: 0.2, knee: 0.15, shoulder: 0.78, vignette: 0.55, grain: 0.03 };
    this.targets = [];
    this.mats = [];
    try { this.build(renderer); this.probe(); this.ok = true; } catch (e) { console.warn('post chain unavailable, drawing direct', e); this.dispose(); }
  }
  build(renderer) {
    const gl = renderer.getContext();
    if (!gl || (gl.isContextLost && gl.isContextLost())) throw new Error('no context');
    const half = renderer.capabilities.isWebGL2 !== false && (gl.getExtension('EXT_color_buffer_float') || gl.getExtension('EXT_color_buffer_half_float'));
    this.type = half ? THREE.HalfFloatType : THREE.UnsignedByteType;
    const rt = (samples, depth) => {
      const t = new THREE.WebGLRenderTarget(4, 4, {
        type: this.type, format: THREE.RGBAFormat, depthBuffer: depth, samples,
        minFilter: THREE.LinearFilter, magFilter: THREE.LinearFilter, generateMipmaps: false,
      });
      this.targets.push(t);
      return t;
    };
    this.targetA = rt(4, true); this.targetB = rt(4, true);
    this.down = []; this.up = [];
    for (let i = 0; i < LEVELS; i++) this.down.push(rt(0, false));
    for (let i = 0; i < LEVELS - 1; i++) this.up.push(rt(0, false));
    this.cam = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 1);
    this.quad = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), null);
    this.quad.frustumCulled = false;
    this.scene = new THREE.Scene(); this.scene.add(this.quad);
    const mat = (fs, uniforms) => {
      const m = new THREE.ShaderMaterial({ vertexShader: VS, fragmentShader: fs, uniforms, depthTest: false, depthWrite: false, blending: THREE.NoBlending });
      if (!half) m.defines = { ENC8: 1 };
      this.mats.push(m);
      return m;
    };
    const pair = () => ({ tA: { value: null }, tB: { value: null }, wA: { value: 1 }, wB: { value: 0 } });
    this.mBright = mat(BRIGHT_FS, { ...pair(), uTexel: { value: new THREE.Vector2() }, uThreshold: { value: 0.2 }, uKnee: { value: 0.35 } });
    this.mDown = mat(DOWN_FS, { tSrc: { value: null }, uTexel: { value: new THREE.Vector2() } });
    this.mUp = mat(UP_FS, { tSrc: { value: null }, tAdd: { value: null }, uTexel: { value: new THREE.Vector2() }, uW: { value: 1 }, uSrcW: { value: 1 } });
    this.mFinal = mat(FINAL_FS, {
      ...pair(), tBloom: { value: null }, uBloomTexel: { value: new THREE.Vector2() },
      uBloom: { value: 1 }, uVignette: { value: 0.5 }, uGrain: { value: 0.03 }, uTime: { value: 0 }, uShoulder: { value: 0.78 },
      uRes: { value: new THREE.Vector2(1, 1) }, uFloor: { value: colors.surfaceLow.clone() },
    });
    this.wSum = 0;
    for (let i = 0; i < LEVELS; i++) this.wSum += LEVEL_W[i];
    this.w = 4; this.h = 4;
  }
  // One tiny render through every pass, so a shader that fails to compile or a colour buffer the
  // driver cannot render to is found here (three compiles and allocates lazily) and not mid-film.
  probe() {
    const r = this.renderer, gl = r.getContext();
    this.ok = true; this.setSize(4, 4);
    const prev = r.getRenderTarget();
    for (const t of [this.targetA, this.targetB]) { r.setRenderTarget(t); r.clear(); }
    this.renderTo(1, 0, 0, this.down[LEVELS - 1]);
    for (const t of [this.targetA, this.down[0], this.up[0]]) {
      r.setRenderTarget(t);
      if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE) throw new Error('incomplete framebuffer');
    }
    r.setRenderTarget(prev);
    for (const p of r.info.programs || []) if (p.diagnostics && p.diagnostics.runnable === false) throw new Error('post shader failed');
    this.ok = false;
  }
  setSize(w, h) {
    if (!this.ok) return;
    this.w = w; this.h = h;
    this.targetA.setSize(w, h); this.targetB.setSize(w, h);
    for (let i = 0; i < LEVELS; i++) {
      const lw = Math.max(1, Math.round(w / (2 << i))), lh = Math.max(1, Math.round(h / (2 << i)));
      this.down[i].setSize(lw, lh);
      if (i < LEVELS - 1) this.up[i].setSize(lw, lh);
    }
    this.mFinal.uniforms.uRes.value.set(w, h);
  }
  pass(material, target) {
    this.quad.material = material;
    this.renderer.setRenderTarget(target);
    this.renderer.render(this.scene, this.cam);
  }
  // Scenes are already drawn into targetA and targetB. Weights are the cross-fade weights.
  render(wA, wB, t) { this.renderTo(wA, wB, t, null); }
  renderTo(wA, wB, t, out) {
    const s = this.settings;
    const b = this.mBright.uniforms;
    b.tA.value = this.targetA.texture; b.tB.value = this.targetB.texture; b.wA.value = wA; b.wB.value = wB;
    b.uTexel.value.set(1 / this.w, 1 / this.h); b.uThreshold.value = s.threshold; b.uKnee.value = Math.max(1e-3, s.knee);
    this.pass(this.mBright, this.down[0]);
    const dn = this.mDown.uniforms;
    for (let i = 1; i < LEVELS; i++) {
      const src = this.down[i - 1];
      dn.tSrc.value = src.texture; dn.uTexel.value.set(1 / src.width, 1 / src.height);
      this.pass(this.mDown, this.down[i]);
    }
    const up = this.mUp.uniforms;
    let src = this.down[LEVELS - 1];
    for (let i = LEVELS - 2; i >= 0; i--) {
      // the coarsest level enters with its own weight at the first step; the weights sum to 1
      up.tSrc.value = src.texture; up.uTexel.value.set(1 / src.width, 1 / src.height);
      up.uSrcW.value = i === LEVELS - 2 ? LEVEL_W[LEVELS - 1] / this.wSum : 1;
      up.tAdd.value = this.down[i].texture; up.uW.value = LEVEL_W[i] / this.wSum;
      this.pass(this.mUp, this.up[i]);
      src = this.up[i];
    }
    const f = this.mFinal.uniforms;
    f.tA.value = this.targetA.texture; f.tB.value = this.targetB.texture; f.wA.value = wA; f.wB.value = wB;
    f.tBloom.value = this.up[0].texture; f.uBloomTexel.value.set(1 / this.up[0].width, 1 / this.up[0].height);
    f.uBloom.value = s.bloom; f.uVignette.value = s.vignette; f.uGrain.value = s.grain;
    f.uShoulder.value = s.shoulder; f.uTime.value = t;
    this.pass(this.mFinal, out);
  }
  dispose() {
    for (const t of this.targets) t.dispose();
    for (const m of this.mats) m.dispose();
    if (this.quad) this.quad.geometry.dispose();
    this.targets.length = 0; this.mats.length = 0;
  }
}
