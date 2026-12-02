// Shared drawing primitives, so ten scenes look like one film.
//   FatLine    screen-space ribbon with constant pixel width, soft edges, draw-on range
//   GlowPoints soft round points with per-point colour, size and alpha
//   easing and camera helpers, disposeTree
// three r170 core has no Line2; do not use THREE.Line for anything the viewer should see.
import * as THREE from '../../../../mars-3d/vendor/three.module.min.js';

// Shared by every kit material. The engine updates both on resize.
export const uResolution = { value: new THREE.Vector2(1920, 1080) };   // drawing-buffer pixels
export const uPx = { value: 1 };                                       // buffer pixels per 1080p pixel

// ---------------------------------------------------------------- easing
export const clamp01 = (x) => (x < 0 ? 0 : x > 1 ? 1 : x);
export const lerp = (a, b, k) => a + (b - a) * k;
export const seg = (t, a, b) => clamp01((t - a) / (b - a));            // linear 0..1 over [a, b]
export const smooth = (x) => { x = clamp01(x); return x * x * (3 - 2 * x); };
export const smoother = (x) => { x = clamp01(x); return x * x * x * (x * (x * 6 - 15) + 10); };
export const easeOut = (x) => { x = clamp01(x); return 1 - (1 - x) * (1 - x) * (1 - x); };
export const easeIn = (x) => { x = clamp01(x); return x * x * x; };
export const easeInOut = (x) => { x = clamp01(x); return x < 0.5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2; };
// 0 -> 1 over [a, b], hold, 1 -> 0 over [c, d]. The usual envelope for an element.
export const window4 = (t, a, b, c, d) => Math.min(smooth(seg(t, a, b)), 1 - smooth(seg(t, c, d)));
// Deterministic hash in [0, 1). Use instead of Math.random().
export const hash = (n) => { const s = Math.sin(n * 127.1 + 311.7) * 43758.5453123; return s - Math.floor(s); };

// ---------------------------------------------------------------- camera
const _a = new THREE.Vector3(), _b = new THREE.Vector3();
export const REF_ASPECT = 16 / 9;
export function effectiveFov(baseFov, aspect) {
  if (!aspect || aspect >= REF_ASPECT) return baseFov;
  const rad = THREE.MathUtils.degToRad(baseFov);
  return THREE.MathUtils.radToDeg(2 * Math.atan(Math.tan(rad * 0.5) * (REF_ASPECT / aspect)));
}
export function setPose(camera, pose) { mixPose(camera, pose, pose, 0); }
// Interpolates position, target, up and fov. k is already eased by the caller.
export function mixPose(camera, p0, p1, k) {
  camera.position.set(lerp(p0.pos[0], p1.pos[0], k), lerp(p0.pos[1], p1.pos[1], k), lerp(p0.pos[2], p1.pos[2], k));
  _a.set(lerp(p0.look[0], p1.look[0], k), lerp(p0.look[1], p1.look[1], k), lerp(p0.look[2], p1.look[2], k));
  _b.set(lerp(p0.up[0], p1.up[0], k), lerp(p0.up[1], p1.up[1], k), lerp(p0.up[2], p1.up[2], k)).normalize();
  camera.up.copy(_b);
  camera.lookAt(_a);
  const baseFov = lerp(p0.fov, p1.fov, k);
  camera.userData.baseFov = baseFov;
  const fov = effectiveFov(baseFov, camera.aspect);
  if (camera.fov !== fov) { camera.fov = fov; camera.updateProjectionMatrix(); }
}

// ---------------------------------------------------------------- FatLine
const LINE_VS = `
attribute vec3 aPrev; attribute vec3 aNext; attribute float aSide; attribute float aU;
uniform vec2 uResolution; uniform float uPx; uniform float uWidth;
varying float vSide; varying float vU; varying float vHalf;
void main() {
  mat4 m = projectionMatrix * modelViewMatrix;
  vec4 c = m * vec4(position, 1.0), p = m * vec4(aPrev, 1.0), n = m * vec4(aNext, 1.0);
  vec2 d = (n.xy / max(n.w, 1e-5) - p.xy / max(p.w, 1e-5)) * uResolution;
  float l = length(d);
  d = l > 1e-5 ? d / l : vec2(1.0, 0.0);
  // The ribbon is never narrower than one buffer pixel, plus a one-pixel margin each side for
  // the edge falloff. Thinner lines get dimmer instead, so a hairline on a pixel boundary stays visible.
  vHalf = max(uWidth * uPx, 1.0) * 0.5 + 1.0;
  c.xy += vec2(-d.y, d.x) * aSide * (2.0 * vHalf) / uResolution * c.w;
  vSide = aSide; vU = aU;
  gl_Position = c;
}`;
const LINE_FS = `
uniform vec3 uColor; uniform float uOpacity; uniform vec2 uDraw; uniform float uFeather;
uniform float uSoft; uniform float uDash; uniform float uHead; uniform float uWidth; uniform float uPx;
varying float vSide; varying float vU; varying float vHalf;
void main() {
  float w = uWidth * uPx, we = max(w, 1.0), dpx = abs(vSide) * vHalf;
  float e = 1.0 - abs(vSide);
  float a = uSoft >= 1.0 ? e * e : 1.0 - smoothstep(we * 0.5 * (1.0 - uSoft), we * 0.5 + 0.75, dpx);
  a *= min(w, 1.0);
  a *= smoothstep(uDraw.x - uFeather, uDraw.x + 1e-4, vU) * (1.0 - smoothstep(uDraw.y - uFeather, uDraw.y + 1e-4, vU));
  if (uDash > 0.0) a *= smoothstep(0.42, 0.5, abs(fract(vU * uDash) - 0.5) * 2.0 * 0.5 + 0.25);
  float head = uHead * (1.0 - smoothstep(0.0, 0.06, uDraw.y - vU)) * step(vU, uDraw.y);
  gl_FragColor = vec4(uColor * (1.0 + head * 1.5), a * uOpacity);
  #include <colorspace_fragment>
}`;

// A polyline drawn as a camera-facing ribbon. Capacity is fixed at construction;
// setPoints() rewrites the buffers in place and never allocates.
//   opts: {color, width (1080p pixels, default 2), opacity, soft (0..1 edge fraction, 1 = glow falloff),
//          additive (default true), dash (number of dashes along the line, 0 = solid)}
export class FatLine extends THREE.Mesh {
  constructor(capacity, opts = {}) {
    const n = capacity, g = new THREE.BufferGeometry();
    const mk = (size) => new THREE.BufferAttribute(new Float32Array(n * 2 * size), size);
    g.setAttribute('position', mk(3)); g.setAttribute('aPrev', mk(3)); g.setAttribute('aNext', mk(3));
    g.setAttribute('aSide', mk(1)); g.setAttribute('aU', mk(1));
    const side = g.attributes.aSide.array;
    for (let i = 0; i < n; i++) { side[i * 2] = -1; side[i * 2 + 1] = 1; }
    const idx = new (n * 2 > 65535 ? Uint32Array : Uint16Array)((n - 1) * 6);
    for (let i = 0; i < n - 1; i++) {
      const a = i * 2;
      idx.set([a, a + 1, a + 2, a + 2, a + 1, a + 3], i * 6);
    }
    g.setIndex(new THREE.BufferAttribute(idx, 1));
    const additive = opts.additive !== false;
    const m = new THREE.ShaderMaterial({
      vertexShader: LINE_VS, fragmentShader: LINE_FS, transparent: true, depthWrite: false, depthTest: opts.depthTest === true,
      side: THREE.DoubleSide, blending: additive ? THREE.AdditiveBlending : THREE.NormalBlending,
      uniforms: {
        uResolution, uPx,
        uColor: { value: new THREE.Color(opts.color || '#DCE7F5') },
        uWidth: { value: opts.width || 2 }, uOpacity: { value: opts.opacity === undefined ? 1 : opts.opacity },
        uDraw: { value: new THREE.Vector2(-1, 2) }, uFeather: { value: 0.004 },
        uSoft: { value: opts.soft === undefined ? 0.5 : opts.soft }, uDash: { value: opts.dash || 0 }, uHead: { value: 0 },
      },
    });
    super(g, m);
    this.capacity = n; this.count = 0; this.frustumCulled = false;
    this.u = m.uniforms;
  }
  // xyz: flat array (x, y, z, x, y, z, ...) of count points. Arc length becomes the draw parameter.
  setPoints(xyz, count = xyz.length / 3) {
    if (count > this.capacity) throw new Error('FatLine capacity ' + this.capacity + ' < ' + count);
    const g = this.geometry, P = g.attributes.position.array, A = g.attributes.aPrev.array;
    const Nx = g.attributes.aNext.array, U = g.attributes.aU.array;
    let total = 0;
    for (let i = 0; i < count; i++) {
      const i0 = Math.max(0, i - 1) * 3, i1 = i * 3, i2 = Math.min(count - 1, i + 1) * 3;
      if (i > 0) total += Math.hypot(xyz[i1] - xyz[i0], xyz[i1 + 1] - xyz[i0 + 1], xyz[i1 + 2] - xyz[i0 + 2]);
      for (let s = 0; s < 2; s++) {
        const o = (i * 2 + s) * 3;
        P[o] = xyz[i1]; P[o + 1] = xyz[i1 + 1]; P[o + 2] = xyz[i1 + 2];
        A[o] = xyz[i0]; A[o + 1] = xyz[i0 + 1]; A[o + 2] = xyz[i0 + 2];
        Nx[o] = xyz[i2]; Nx[o + 1] = xyz[i2 + 1]; Nx[o + 2] = xyz[i2 + 2];
      }
      U[i * 2] = U[i * 2 + 1] = total;
    }
    const inv = total > 0 ? 1 / total : 0;
    for (let i = 0; i < count * 2; i++) U[i] *= inv;
    for (const k of ['position', 'aPrev', 'aNext', 'aU']) g.attributes[k].needsUpdate = true;
    g.setDrawRange(0, Math.max(0, count - 1) * 6);
    this.count = count; this.length = total;
    return this;
  }
  // Two-point segment, the common case. No allocation.
  setSegment(x0, y0, z0, x1, y1, z1) {
    const s = FatLine._seg; s[0] = x0; s[1] = y0; s[2] = z0; s[3] = x1; s[4] = y1; s[5] = z1;
    return this.setPoints(s, 2);
  }
  // Visible part of the line as fractions of its length. draw(0, 1) shows all of it.
  draw(a, b) { this.u.uDraw.value.set(a <= 0 ? -1 : a, b >= 1 ? 2 : b); return this; }
  set opacity(v) { this.u.uOpacity.value = v; this.visible = v > 0.002; }
  get opacity() { return this.u.uOpacity.value; }
  set width(v) { this.u.uWidth.value = v; }
  dispose() { this.geometry.dispose(); this.material.dispose(); }
}
FatLine._seg = new Float32Array(6);

// ---------------------------------------------------------------- GlowPoints
const PT_VS = `
attribute vec3 aColor; attribute float aSize; attribute float aAlpha;
uniform float uPx; uniform float uOpacity; uniform float uAtten;
varying vec3 vColor; varying float vAlpha;
void main() {
  vec4 mv = modelViewMatrix * vec4(position, 1.0);
  gl_Position = projectionMatrix * mv;
  float s = aSize * uPx;
  if (uAtten > 0.0) s *= uAtten / max(-mv.z, 0.1);
  gl_PointSize = max(s, 0.0);
  vColor = aColor; vAlpha = aAlpha * uOpacity;
}`;
const PT_FS = `
uniform float uCore;
varying vec3 vColor; varying float vAlpha;
void main() {
  float d = length(gl_PointCoord - 0.5) * 2.0;
  if (d > 1.0 || vAlpha <= 0.001) discard;
  float core = 1.0 - smoothstep(uCore * 0.7, uCore, d);
  float halo = pow(1.0 - d, 2.4) * 0.55;
  gl_FragColor = vec4(vColor * (core + halo), (core + halo) * vAlpha);
  #include <colorspace_fragment>
}`;

// A fixed set of soft points. size is the full sprite diameter in 1080p pixels; the bright
// core is the inner third, the rest is halo. Set attributes with the setters, then commit().
//   opts: {color, size (default 14), alpha (default 1), atten (0 = constant pixel size, else
//          the camera distance at which the size is exact), core (0..1, default 0.34)}
export class GlowPoints extends THREE.Points {
  constructor(count, opts = {}) {
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.BufferAttribute(new Float32Array(count * 3), 3));
    g.setAttribute('aColor', new THREE.BufferAttribute(new Float32Array(count * 3), 3));
    g.setAttribute('aSize', new THREE.BufferAttribute(new Float32Array(count), 1));
    g.setAttribute('aAlpha', new THREE.BufferAttribute(new Float32Array(count), 1));
    const m = new THREE.ShaderMaterial({
      vertexShader: PT_VS, fragmentShader: PT_FS, transparent: true, depthWrite: false, depthTest: false,
      blending: THREE.AdditiveBlending,
      uniforms: { uPx, uOpacity: { value: 1 }, uAtten: { value: opts.atten || 0 }, uCore: { value: opts.core || 0.34 } },
    });
    super(g, m);
    this.count = count; this.frustumCulled = false; this.u = m.uniforms;
    const c = new THREE.Color(opts.color || '#DCE7F5');
    for (let i = 0; i < count; i++) { this.setColor(i, c); this.setSize(i, opts.size || 14); this.setAlpha(i, opts.alpha === undefined ? 1 : opts.alpha); }
  }
  setPos(i, x, y, z) { const a = this.geometry.attributes.position.array; a[i * 3] = x; a[i * 3 + 1] = y; a[i * 3 + 2] = z; }
  setColor(i, c) { const a = this.geometry.attributes.aColor.array; a[i * 3] = c.r; a[i * 3 + 1] = c.g; a[i * 3 + 2] = c.b; }
  setRGB(i, r, g, b) { const a = this.geometry.attributes.aColor.array; a[i * 3] = r; a[i * 3 + 1] = g; a[i * 3 + 2] = b; }
  setSize(i, s) { this.geometry.attributes.aSize.array[i] = s; }
  setAlpha(i, v) { this.geometry.attributes.aAlpha.array[i] = v; }
  // Mark what changed this frame: any of 'p', 'c', 's', 'a'. commit() with no argument marks all.
  commit(what = 'pcsa') {
    const at = this.geometry.attributes;
    if (what.includes('p')) at.position.needsUpdate = true;
    if (what.includes('c')) at.aColor.needsUpdate = true;
    if (what.includes('s')) at.aSize.needsUpdate = true;
    if (what.includes('a')) at.aAlpha.needsUpdate = true;
  }
  set opacity(v) { this.u.uOpacity.value = v; this.visible = v > 0.002; }
  get opacity() { return this.u.uOpacity.value; }
  dispose() { this.geometry.dispose(); this.material.dispose(); }
}

// Disposes every geometry, material and texture below an object. Call from dispose(ctx).
export function disposeTree(root) {
  root.traverse((o) => {
    if (o.geometry) o.geometry.dispose();
    const mats = o.material ? (Array.isArray(o.material) ? o.material : [o.material]) : [];
    for (const m of mats) {
      for (const k in m) { const v = m[k]; if (v && v.isTexture) v.dispose(); }
      if (m.uniforms) for (const k in m.uniforms) { const v = m.uniforms[k].value; if (v && v.isTexture) v.dispose(); }
      m.dispose();
    }
  });
  while (root.children.length) root.remove(root.children[0]);
}
