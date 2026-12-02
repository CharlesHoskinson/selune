// Explore-only chapter 11, "Keys" (local 0-12 s, looped on its own in the explore page).
//
// What it shows, and what is computed:
//   A private key is a scalar d in F_67, marked on the scalar ring (the ring style of scene 01,
//   small, to the left of the lattice). The public key is the point Q = d*G on the F_79 grid:
//   the head walks G -> 2G -> ... -> dG over math.toyMultiples() while a marker on the ring
//   steps 1 -> 2 -> ... -> d in time with it. Q lights where the walk lands.
//   Then the way back: d is hidden. The whole walk of multiples is ghosted faintly (every candidate
//   a search could try), and a trial head steps through it from G, one multiple at a time, until a
//   trial lands on Q; only then does d light again. At toy size the search ends on trial d.
//   Every position comes from TOY, math.toyMultiples() and consts.gridToWorld.
//
// Loop seam: before 0.6 s and after 11.4 s only stage.toyPoints('grid') shows, at its default look.
// Local helper: the radial tick ribbons (makeTicks, setTick, commitTicks) are copied from
// scenes/01-fields.js, which does not export them.
import { FatLine, GlowPoints, seg, smooth, smoother, window4, lerp, setPose, disposeTree, uResolution, uPx } from '../core/kit.js';
import * as math from '../core/math.js';
import { CAM, TOY, GRID_CELL, GRID_HALF, gridToWorld } from '../core/constants.js';
import { toyPoints as buildToyPoints } from '../core/stage.js';
import { palette, colors } from '../core/palette.js';

const TAU = Math.PI * 2;
const N = math.N;
const RR = 1.0;                         // scalar ring radius (tick spacing close to the grid cell)
const RING_Y = 2.2;                     // ring centre height; x follows the frame width
const TICK = 0.075, TICK0 = 0.13;
const RING_SAMPLES = 129;
const D = TOY.d;

// Forward walk: G appears, then D - 1 hops, each HOP_T long, one every HOP_DT.
const T_RING = [0.6, 1.8], T_D = [1.6, 2.3], T_G = [2.5, 3.1];
const T_HOP0 = 3.4, HOP_T = 0.7, HOP_DT = 1.0;
const T_FWD_END = T_HOP0 + (D - 2) * HOP_DT + HOP_T;          // the head lands on Q
const T_FWD_OUT = [6.4, 7.0];                                  // forward construction and d fade
// The way back: ghost of every multiple, then trials from G.
const T_GHOST = [7.0, 7.8];
const T_TRY0 = 7.9, TRY_T = 0.5, TRY_DT = 0.8;                 // under 2 trials per second
const T_HIT = T_TRY0 + (D - 1) * TRY_DT;                       // the trial head lands on Q
const T_OUT = [10.6, 11.4];                                    // everything but the lattice fades
export const poster = 6.0;                                     // the forward walk complete: d, G, the hops, Q = d·G

const TXT_D = 'd', TXT_G = 'G', TXT_Q = 'Q = d·G', TXT_2G = '2G', TXT_FN = 'Fₙ';
const ST_D = Object.freeze({ cls: 'mono', anchor: 'b', dy: -18, color: palette.violet });
const ST_FN = Object.freeze({ cls: 'serif', anchor: 't', dy: 14, color: palette.violet });
const ST_G = Object.freeze({ cls: 'mono', anchor: 'r', dx: -14, color: palette.teal });
const ST_2G = Object.freeze({ cls: 'mono', anchor: 'b', dy: -12, color: palette.textDim });
const ST_Q = Object.freeze({ cls: 'mono', anchor: 'l', dx: 16, dy: 6, color: palette.sky });

// ---- radial ticks (copied from scenes/01-fields.js)
const TICK_VS = `
attribute vec3 aFoot; attribute vec3 aDir; attribute float aLen; attribute float aAlpha; attribute vec2 aCorner;
uniform vec2 uRes; uniform float uPx; uniform float uWidth;
varying float vAlpha; varying float vAcross;
void main() {
  vec4 a = projectionMatrix * modelViewMatrix * vec4(aFoot, 1.0);
  vec4 b = projectionMatrix * modelViewMatrix * vec4(aFoot + aDir * aLen, 1.0);
  vec2 sa = a.xy / a.w * uRes * 0.5, sb = b.xy / b.w * uRes * 0.5;
  vec2 d = sb - sa; float l = length(d); d = l > 1e-4 ? d / l : vec2(1.0, 0.0);
  float hw = max(uWidth * uPx, 1.0) * 0.5 + 1.0;
  vec4 p = mix(a, b, aCorner.y);
  p.xy += vec2(-d.y, d.x) * aCorner.x * hw / (uRes * 0.5) * p.w;
  vAcross = aCorner.x * hw; vAlpha = aAlpha * min(1.0, uWidth * uPx);
  gl_Position = p;
}`;
const TICK_FS = `
uniform vec3 uColor; uniform float uOpacity; uniform float uWidth; uniform float uPx;
varying float vAlpha; varying float vAcross;
void main() {
  float hw = max(uWidth * uPx, 1.0) * 0.5;
  float a = vAlpha * uOpacity * clamp(hw + 0.5 - abs(vAcross), 0.0, 1.0);
  gl_FragColor = vec4(uColor, a);
  #include <colorspace_fragment>
}`;
function makeTicks(THREE, count, color, width) {
  const g = new THREE.BufferGeometry();
  const corner = new Float32Array(count * 8), idx = new Uint16Array(count * 6);
  for (let i = 0; i < count; i++) {
    corner.set([-1, 0, 1, 0, -1, 1, 1, 1], i * 8);
    idx.set([i * 4, i * 4 + 1, i * 4 + 2, i * 4 + 2, i * 4 + 1, i * 4 + 3], i * 6);
  }
  g.setAttribute('position', new THREE.BufferAttribute(new Float32Array(count * 12), 3));
  g.setAttribute('aFoot', new THREE.BufferAttribute(new Float32Array(count * 12), 3));
  g.setAttribute('aDir', new THREE.BufferAttribute(new Float32Array(count * 12), 3));
  g.setAttribute('aLen', new THREE.BufferAttribute(new Float32Array(count * 4), 1));
  g.setAttribute('aAlpha', new THREE.BufferAttribute(new Float32Array(count * 4), 1));
  g.setAttribute('aCorner', new THREE.BufferAttribute(corner, 2));
  g.setIndex(new THREE.BufferAttribute(idx, 1));
  const m = new THREE.ShaderMaterial({
    vertexShader: TICK_VS, fragmentShader: TICK_FS, transparent: true, depthWrite: false, depthTest: false, side: THREE.DoubleSide,
    blending: THREE.AdditiveBlending,
    uniforms: { uRes: uResolution, uPx, uWidth: { value: width }, uOpacity: { value: 1 }, uColor: { value: new THREE.Color(color) } },
  });
  const mesh = new THREE.Mesh(g, m);
  mesh.frustumCulled = false;
  return mesh;
}
function setTick(mesh, i, x, y, dx, dy, len, alpha) {
  const at = mesh.geometry.attributes, f = at.aFoot.array, d = at.aDir.array, l = at.aLen.array, a = at.aAlpha.array;
  for (let v = i * 4; v < i * 4 + 4; v++) {
    f[v * 3] = x; f[v * 3 + 1] = y; f[v * 3 + 2] = 0;
    d[v * 3] = dx; d[v * 3 + 1] = dy; d[v * 3 + 2] = 0;
    l[v] = len; a[v] = alpha;
  }
}
function commitTicks(mesh) {
  const at = mesh.geometry.attributes;
  at.aFoot.needsUpdate = true; at.aDir.needsUpdate = true; at.aLen.needsUpdate = true; at.aAlpha.needsUpdate = true;
}

// Residue j (may be fractional) on the closed scalar ring, as in scene 01: 0 at the top.
const _r = { x: 0, y: 0, th: 0 };
let _rr = RR;                          // ring radius for this frame (fits narrow frames)
function ringAt(j, cx, cy) {
  const th = ((j + 0.5) / N - 0.5) * TAU;
  _r.x = cx + _rr * Math.sin(th); _r.y = cy - _rr * Math.cos(th); _r.th = th;
  return _r;
}
// Walk parameter at time t for a walk that starts at 1 (on G) and makes hops 1 -> 2 -> ... -> d.
function walkAt(t, t0, hopT, hopDt) {
  let u = 1;
  for (let i = 1; i < D; i++) u += smoother(seg(t, t0 + (i - 1) * hopDt, t0 + (i - 1) * hopDt + hopT));
  return u;
}

export default {
  id: 'keys', start: 200, end: 212,
  poster,

  init(ctx) {
    const THREE = ctx.THREE;
    const S = (ctx.shared = {});
    const g = (S.root = new THREE.Group());
    ctx.scene.add(g);
    const v = new THREE.Vector3();

    // multiples kG, k = 1 .. N-1, in world coordinates; entry N is infinity (the walk closes)
    const mult = math.toyMultiples();
    if (!math.toyEq(mult[D], TOY.Q)) throw new Error('keys: d·G is not Q');
    S.wx = new Float32Array(N); S.wy = new Float32Array(N);
    for (let k = 1; k < N; k++) { gridToWorld(mult[k][0], mult[k][1], v); S.wx[k] = v.x; S.wy[k] = v.y; }

    S.pts = buildToyPoints('grid');

    // the scalar ring
    S.ringLine = new FatLine(RING_SAMPLES, { color: palette.violet, width: 1.3, opacity: 0, soft: 0.8 });
    S.ringBuf = new Float32Array(RING_SAMPLES * 3);
    S.ticks = makeTicks(THREE, N, palette.violet, 1.3);
    S.dots = new GlowPoints(N, { color: palette.violet, size: 7 });
    S.ringMarks = new GlowPoints(2, { size: 26 });                 // 0: d, 1: the stepping marker
    S.ringMarks.setColor(0, colors.violet); S.ringMarks.setColor(1, colors.silver); S.ringMarks.setSize(1, 15);

    // the forward walk: one chord per hop, drawn on
    S.hops = [];
    for (let i = 1; i < D; i++) {
      const l = new FatLine(2, { color: palette.sky, width: 1.6, opacity: 0, soft: 0.8 });
      l.setSegment(S.wx[i], S.wy[i], 0, S.wx[i + 1], S.wy[i + 1], 0);
      S.hops.push(l);
    }
    // the way back: every multiple as one faint polyline, and the trial hops lit along it
    const gb = new Float32Array((N - 1) * 3);
    for (let k = 1; k < N; k++) { gb[(k - 1) * 3] = S.wx[k]; gb[(k - 1) * 3 + 1] = S.wy[k]; }
    S.ghost = new FatLine(N - 1, { color: palette.silver, width: 1.0, opacity: 0, soft: 0.8 });
    S.ghost.setPoints(gb);
    S.trials = [];
    for (let i = 1; i < D; i++) {
      const l = new FatLine(2, { color: palette.silver, width: 1.4, opacity: 0, soft: 0.8 });
      l.setSegment(S.wx[i], S.wy[i], 0, S.wx[i + 1], S.wy[i + 1], 0);
      S.trials.push(l);
    }
    S.trialDots = new GlowPoints(D, { color: palette.silver, size: 16 });   // trial i at iG (index i - 1)
    for (let i = 1; i <= D; i++) S.trialDots.setPos(i - 1, S.wx[i], S.wy[i], 0);
    S.trialDots.commit('p');

    // G, Q and the walking head
    S.marks = new GlowPoints(3, { size: 26 });                    // 0: G, 1: Q, 2: head
    S.marks.setColor(0, colors.teal); S.marks.setColor(1, colors.sky); S.marks.setColor(2, colors.text);
    S.marks.setPos(0, S.wx[1], S.wy[1], 0); S.marks.setPos(1, S.wx[D], S.wy[D], 0);
    S.qc = colors.sky.clone(); S.qa = colors.amber.clone(); S.qmix = colors.sky.clone();

    g.add(S.pts, S.ghost, S.ringLine, S.ticks, S.dots, ...S.hops, ...S.trials, S.trialDots, S.ringMarks, S.marks);
  },

  update(ctx, t) {
    const S = ctx.shared;
    setPose(ctx.camera, CAM.FRONT);

    // ring centre follows the frame width so it stays left of the lattice and inside the frame
    const halfW = Math.tan(ctx.camera.fov * Math.PI / 360) * CAM.FRONT.pos[2] * ctx.viewport.aspect;
    // the space left of the lattice (half width GRID_HALF cells) holds the ring; in narrow frames it shrinks
    const avail = halfW - (GRID_HALF + 1) * GRID_CELL - 0.1;
    _rr = Math.min(RR, Math.max(0.6, avail * 0.5 - 0.12));
    const sc = _rr / RR;
    const cx = -(halfW - avail * 0.5), cy = RING_Y;

    const out = 1 - smooth(seg(t, T_OUT[0], T_OUT[1]));
    const story = window4(t, 0.6, 1.4, T_OUT[0], T_OUT[1]);

    // ---- lattice: default at the seam, dimmed while the story runs
    S.pts.opacity = 1 - 0.45 * story;

    // ---- scalar ring
    const ringOn = smooth(seg(t, T_RING[0], T_RING[1])) * out;
    for (let i = 0; i < RING_SAMPLES; i++) {
      const p = ringAt((i / (RING_SAMPLES - 1)) * N - 0.5, cx, cy);
      S.ringBuf[i * 3] = p.x; S.ringBuf[i * 3 + 1] = p.y; S.ringBuf[i * 3 + 2] = 0;
    }
    S.ringLine.setPoints(S.ringBuf);
    S.ringLine.opacity = 0.45 * ringOn;
    for (let j = 0; j < N; j++) {
      const p = ringAt(j, cx, cy);
      const a = smooth(seg(t, T_RING[0] + 0.6 * j / N, T_RING[0] + 0.4 + 0.6 * j / N)) * out;
      S.dots.setPos(j, p.x, p.y, 0); S.dots.setAlpha(j, 0.8 * a);
      setTick(S.ticks, j, p.x, p.y, -Math.sin(p.th), Math.cos(p.th), (j === 0 ? TICK0 : TICK) * sc, a * (j === 0 ? 0.8 : 0.45));
    }
    S.dots.commit('pa'); commitTicks(S.ticks);
    ctx.labels.put('fn', TXT_FN, cx, cy - _rr - 0.05, 0, 0.8 * ringOn, ST_FN);

    // d: shown, hidden for the search, shown again when a trial lands on Q
    const hit = smooth(seg(t, T_HIT, T_HIT + 0.5));
    const dOn = Math.max(smooth(seg(t, T_D[0], T_D[1])) * (1 - smooth(seg(t, T_FWD_OUT[0], T_FWD_OUT[1]))), hit) * out;
    let p = ringAt(D, cx, cy);
    const dx = p.x, dy = p.y;
    S.ringMarks.setPos(0, dx, dy, 0); S.ringMarks.setAlpha(0, dOn);
    ctx.labels.put('d', TXT_D, dx, dy, 0, dOn, ST_D);

    // ---- forward walk
    const fwdOut = 1 - smooth(seg(t, T_FWD_OUT[0], T_FWD_OUT[1]));
    const gOn = smooth(seg(t, T_G[0], T_G[1])) * out;
    const fwdOn = gOn * fwdOut;
    const u = walkAt(t, T_HOP0, HOP_T, HOP_DT);
    for (let i = 1; i < D; i++) {
      const k = smoother(seg(t, T_HOP0 + (i - 1) * HOP_DT, T_HOP0 + (i - 1) * HOP_DT + HOP_T));
      S.hops[i - 1].draw(0, k);
      S.hops[i - 1].opacity = 0.7 * fwdOn * (k > 0 ? 1 : 0);
    }
    const ku = Math.min(D - 1, Math.floor(u)), fu = u - ku;
    const hx = lerp(S.wx[ku], S.wx[ku + 1 > D ? D : ku + 1], ku >= D ? 0 : fu);
    const hy = lerp(S.wy[ku], S.wy[ku + 1 > D ? D : ku + 1], ku >= D ? 0 : fu);
    const landed = smooth(seg(t, T_FWD_END - 0.1, T_FWD_END + 0.4));
    S.marks.setPos(2, hx, hy, 0);
    S.marks.setAlpha(2, fwdOn * (1 - landed) * 0.9);
    // the stepping marker on the ring: residue u, in step with the head, ending on d
    p = ringAt(u, cx, cy);
    S.ringMarks.setPos(1, p.x, p.y, 0);

    // ---- the way back: ghost of all multiples, trial head from G
    const ghostOn = window4(t, T_GHOST[0], T_GHOST[1], T_OUT[0], T_OUT[1]);
    S.ghost.opacity = 0.018 * ghostOn;
    const v = walkAt(t, T_TRY0 + 0.3, TRY_T, TRY_DT);
    const tryOn = window4(t, T_TRY0 - 0.3, T_TRY0, T_OUT[0], T_OUT[1]);
    for (let i = 1; i < D; i++) {
      const k = smoother(seg(t, T_TRY0 + 0.3 + (i - 1) * TRY_DT, T_TRY0 + 0.3 + (i - 1) * TRY_DT + TRY_T));
      S.trials[i - 1].draw(0, k);
      S.trials[i - 1].opacity = 0.6 * tryOn * (k > 0 ? 1 : 0);
    }
    // each trial point lights when the head reaches it; a miss dims, the hit stays (it is Q)
    for (let i = 1; i <= D; i++) {
      const ti = i === 1 ? T_TRY0 : T_TRY0 + 0.3 + (i - 2) * TRY_DT + TRY_T;
      const flash = smooth(seg(t, ti - 0.15, ti + 0.1));
      const miss = i < D ? 1 - 0.7 * smooth(seg(t, ti + 0.25, ti + 0.6)) : 0;
      S.trialDots.setAlpha(i - 1, (i < D ? flash * miss : 0) * tryOn);
    }
    S.trialDots.commit('a');
    const tryHead = tryOn * (1 - smooth(seg(t, T_HIT, T_HIT + 0.4)));
    const kv = Math.min(D - 1, Math.floor(v)), fv = v - kv;

    // ring marker: walks with the forward head, then with the trial head
    const stepFwd = smooth(seg(t, T_G[0], T_G[1])) * (1 - smooth(seg(t, T_FWD_END, T_FWD_END + 0.5)));
    if (t < T_GHOST[0]) {
      S.ringMarks.setAlpha(1, 0.85 * stepFwd * out);
    } else {
      p = ringAt(v, cx, cy);
      S.ringMarks.setPos(1, p.x, p.y, 0);
      S.ringMarks.setAlpha(1, 0.85 * tryHead);
    }
    S.ringMarks.commit('pa');

    // ---- G, Q (amber once, at the hit), and the head
    S.marks.setAlpha(0, gOn);
    const qOn = smooth(seg(t, T_FWD_END - 0.1, T_FWD_END + 0.4)) * out;
    S.marks.setAlpha(1, qOn);
    const amb = window4(t, T_HIT - 0.05, T_HIT + 0.3, T_HIT + 0.7, T_HIT + 1.3);
    S.qmix.copy(S.qc).lerp(S.qa, amb);
    S.marks.setColor(1, S.qmix);
    S.marks.setSize(1, 26 + 6 * amb);
    if (t >= T_GHOST[0]) {
      S.marks.setPos(2, lerp(S.wx[kv], S.wx[kv + 1], kv >= D ? 0 : fv), lerp(S.wy[kv], S.wy[kv + 1], kv >= D ? 0 : fv), 0);
      S.marks.setAlpha(2, 0.8 * tryHead);
    }
    S.marks.commit('pcsa');

    ctx.labels.put('g', TXT_G, S.wx[1], S.wy[1], 0, gOn, ST_G);
    if (D > 2) ctx.labels.put('2g', TXT_2G, S.wx[2], S.wy[2], 0, fwdOn * smooth(seg(t, T_HOP0 + HOP_T - 0.1, T_HOP0 + HOP_T + 0.3)), ST_2G);
    ctx.labels.put('q', TXT_Q, S.wx[D], S.wy[D], 0, qOn, ST_Q);
  },

  dispose(ctx) {
    disposeTree(ctx.shared.root);
    ctx.scene.remove(ctx.shared.root);
  },
};
