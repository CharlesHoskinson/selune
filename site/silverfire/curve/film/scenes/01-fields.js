// Chapter 1, "Fields" (0-10 s). Reference scene: read this before writing your own.
//
// What it shows, and what is computed:
//   A number line closes into a ring: the residues of F_79 (coordinates). A second line closes
//   into the residues of F_67 (scalars). Both keep their tick spacing, so the scalar ring is
//   smaller by exactly 67/79. Then the example from docs/ALGEBRAIC-CRYPTO-SKELETON.md, bone 1:
//   78 + 1 = 0 in F_79, and 0 reduces to 0 in F_67; but 78 reduces to 11, and 11 + 1 = 12.
//   Every position below is math.mod() of an integer, placed on a circle of true curvature.
//
// Hand-off in (from chapter 10, loop): CAM.FRONT, one hairline along the x axis.
// Hand-off out (to chapter 2):        CAM.FRONT, stage.axes() at its default look.
import { FatLine, GlowPoints, seg, smooth, smoother, window4, lerp, mixPose, setPose, disposeTree, uResolution, uPx } from '../core/kit.js';
import { P, N, mod } from '../core/math.js';
import { CAM } from '../core/constants.js';
import { axes as buildAxes } from '../core/stage.js';
import { palette, colors } from '../core/palette.js';

const TAU = Math.PI * 2;
const RP = 2.5;                    // radius of the F_79 ring
const RN = RP * N / P;             // same tick spacing, so the F_67 ring is smaller
const LP = TAU * RP, LN = TAU * RN;
const RATIO = N / P;
// The F_67 line is the image of the F_79 line under a scaling by n/p about a centre C(k) on the
// y axis, C(0) = (0, YC0) and C(1) = the origin. Both lines share k, so at every instant the scalar
// line is a smaller copy of the coordinate line, nested inside it: the two close together and never
// cross. (C stays inside the circle of the coordinate line for every k, so the copy stays inside.)
const YN = 0.42;                    // where the second line lies before it closes (above the first)
const YC0 = YN / (1 - RATIO);
const TICK = 0.075, TICK0 = 0.13;   // radial tick length in world units; residue 0 is marked longer
const RING_SAMPLES = 181;
const DRIFT = Object.freeze({ pos: [1.5, -2.3, 12.5], look: [0, 0, 0], up: [0, 1, 0], fov: 34 });

// Residues of the example (bone 1 of the skeleton document).
const A = P - 1;                   // 78
const A_RED = mod(A, N);           // 11
const SUM_P = mod(A + 1, P);       // 0
const SUM_P_RED = mod(SUM_P, N);   // 0
const SUM_N = mod(A_RED + 1, N);   // 12

// Label texts are built once: update() allocates nothing (CONTRACT rule 2).
const TXT_A = String(A), TXT_A_RED = String(A_RED);
const TXT_SUM_P = A + ' + 1 = ' + SUM_P, TXT_SUM_N = A_RED + ' + 1 = ' + SUM_N;
const TXT_NEQ = SUM_P_RED + ' ≠ ' + SUM_N;
const TXT_FP = 'Fₚ', TXT_FN = 'Fₙ', TXT_MOD = 'mod n';

const ST_OUT = Object.freeze({ cls: 'mono', anchor: 'b', dy: -30, color: palette.teal });
const ST_IN = Object.freeze({ cls: 'mono', anchor: 'l', dx: 18, dy: 6, color: palette.violet });
const ST_NEQ = Object.freeze({ cls: 'mono', anchor: 'l', dx: 16, dy: 8, color: palette.amber });
const ST_FP = Object.freeze({ cls: 'serif', anchor: 'l', dx: 16, color: palette.teal });
const ST_FN = Object.freeze({ cls: 'serif', anchor: 'r', dx: -14, color: palette.violet });
const ST_MOD = Object.freeze({ cls: 'sans', anchor: 'l', dx: 12, color: palette.sky });

// A line of length L bent to curvature k/R (k = 0 straight, k = 1 closed), tangent to its
// lowest point, which slides from y = yLine to y = -R so the closed ring is centred on the origin.
// j may be fractional; residue j sits at the centre of its tick.
const _o = { x: 0, y: 0, th: 0 };
function bent(j, count, L, R, yLine, k) {
  const s = ((j + 0.5) / count - 0.5) * L, y0 = lerp(yLine, -R, k), c = k / R;
  if (c < 1e-5) { _o.x = s; _o.y = y0; _o.th = 0; return _o; }
  const th = s * c;
  _o.x = Math.sin(th) / c; _o.y = y0 + (1 - Math.cos(th)) / c; _o.th = th;
  return _o;
}
// Position j on the F_67 line at closure k: the F_79 line at the same tangent angle, scaled by n/p
// about C(k). Arc length n/p * L_79 = L_67 and curvature k/R_67, so it is the same construction.
// At k = 1 this equals bent(j, N, LN, RN, *, 1).
function bentN(j, k) {
  const sN = ((j + 0.5) / N - 0.5) * LN;
  const cy = YC0 * (1 - k);
  if (k < 1e-5) { _o.x = sN; _o.y = cy + (0 - cy) * RATIO; _o.th = 0; return _o; }
  const th = sN * k / RN, rP = RP / k;
  const x = Math.sin(th) * rP, y = -RP * k + (1 - Math.cos(th)) * rP;
  _o.x = x * RATIO; _o.y = cy + (y - cy) * RATIO; _o.th = th;
  return _o;
}

// Radial tick marks: one screen-space ribbon per residue, constant pixel width like FatLine.
// Feet and directions are written in place each frame; nothing is allocated after construction.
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
// Tick i: foot (x, y), unit direction (dx, dy), length, alpha. Writes the four vertices in place.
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

export default {
  id: 'fields', start: 0, end: 10,

  init(ctx) {
    const S = (ctx.shared = {});
    const g = (S.root = new ctx.THREE.Group());
    ctx.scene.add(g);

    S.axes = buildAxes();                                           // the hand-off object, both ends
    S.lineP = new FatLine(RING_SAMPLES, { color: palette.teal, width: 1.4, opacity: 0.5, soft: 0.8 });
    S.lineN = new FatLine(RING_SAMPLES, { color: palette.violet, width: 1.4, opacity: 0.5, soft: 0.8 });
    S.ticksP = makeTicks(ctx.THREE, P, palette.teal, 1.3);
    S.ticksN = makeTicks(ctx.THREE, N, palette.violet, 1.3);
    S.dotsP = new GlowPoints(P, { color: palette.teal, size: 8 });
    S.dotsN = new GlowPoints(N, { color: palette.violet, size: 8 });
    S.marks = new GlowPoints(3, { color: palette.text, size: 30 });  // 0: in F_79, 1: in F_67, 2: where 0 reduces to
    S.tieA = new FatLine(2, { color: palette.sky, width: 1.5, opacity: 0, soft: 0.8 });
    S.tieB = new FatLine(2, { color: palette.sky, width: 1.5, opacity: 0, soft: 0.8 });
    S.gap = new FatLine(49, { color: palette.amber, width: 3.2, opacity: 0, soft: 0.7 });
    S.marks.setColor(2, colors.amber);
    g.add(S.axes, S.lineP, S.lineN, S.ticksP, S.ticksN, S.gap, S.tieA, S.tieB, S.dotsP, S.dotsN, S.marks);

    S.bufP = new Float32Array(RING_SAMPLES * 3);
    S.bufN = new Float32Array(RING_SAMPLES * 3);
    S.bufGap = new Float32Array(49 * 3);
    // The amber arc is fixed once the ring is closed: residues SUM_P_RED .. SUM_N on the F_67 ring.
    for (let i = 0; i < 49; i++) {
      const p = bentN(lerp(SUM_P_RED, SUM_N, i / 48), 1);
      S.bufGap[i * 3] = p.x; S.bufGap[i * 3 + 1] = p.y; S.bufGap[i * 3 + 2] = 0;
    }
    S.gap.setPoints(S.bufGap);
  },

  update(ctx, t) {
    const S = ctx.shared;

    // ---- the two lines close together, and at the end the first one opens again into the x axis.
    // One closure k for both lines: the scalar line is always the coordinate line scaled by n/p
    // (see bentN), so the rings nest as they close. The opening is the same gesture played back.
    const open = smoother(seg(t, 8.65, 9.8));
    const close = smoother(seg(t, 1.4, 4.2));
    const kP = close * (1 - open), kN = close;
    const showN = smooth(seg(t, 0.5, 1.5)) * (1 - smooth(seg(t, 8.2, 8.95)));
    const rN = 1 - 0.12 * smooth(seg(t, 8.2, 8.95));                // the scalar ring withdraws slightly

    for (let i = 0; i < RING_SAMPLES; i++) {
      const f = i / (RING_SAMPLES - 1);
      let p = bent(f * P - 0.5, P, LP, RP, 0, kP);
      S.bufP[i * 3] = p.x; S.bufP[i * 3 + 1] = p.y;
      p = bentN(f * N - 0.5, kN);
      S.bufN[i * 3] = p.x * rN; S.bufN[i * 3 + 1] = p.y * rN;
    }
    S.lineP.setPoints(S.bufP); S.lineN.setPoints(S.bufN);
    const lineIn = smooth(seg(t, 0.0, 1.1));
    const lineOut = 1 - smooth(seg(t, 9.3, 9.95));                  // the teal line hands over to the axis once flat
    S.lineP.opacity = 0.5 * lineIn * lineOut;
    S.lineN.opacity = 0.5 * showN;
    // The infinite hairline of the hand-off: present at both ends, absent while the ring is closed.
    S.axes.xAxis.opacity = 0.22 * Math.max(1 - lineIn, smooth(seg(t, 9.25, 9.95)));
    S.axes.yAxis.opacity = 0.22;
    const yDraw = 0.5 * smooth(seg(t, 9.2, 10.0));
    S.axes.yAxis.draw(0.5 - yDraw, 0.5 + yDraw);
    S.axes.yAxis.visible = t > 9.2;

    // ---- residues appear from the centre outward, each a point with a short radial tick:
    // outward on the coordinate ring, inward on the scalar ring, so the gap between them stays clear.
    const dotsOut = 1 - smooth(seg(t, 9.0, 9.8));
    for (let j = 0; j < P; j++) {
      const p = bent(j, P, LP, RP, 0, kP);
      const a = smooth(seg(t, 0.25 + 0.9 * Math.abs(j - 39) / 39, 0.7 + 0.9 * Math.abs(j - 39) / 39)) * dotsOut;
      S.dotsP.setPos(j, p.x, p.y, 0);
      S.dotsP.setAlpha(j, a * 0.9);
      setTick(S.ticksP, j, p.x, p.y, Math.sin(p.th), -Math.cos(p.th), j === 0 ? TICK0 : TICK, a * (j === 0 ? 0.8 : 0.5));
    }
    for (let j = 0; j < N; j++) {
      const p = bentN(j, kN);
      const a = smooth(seg(t, 0.7 + 0.8 * Math.abs(j - 33) / 33, 1.2 + 0.8 * Math.abs(j - 33) / 33)) * showN;
      S.dotsN.setPos(j, p.x * rN, p.y * rN, 0);
      S.dotsN.setAlpha(j, a * 0.9);
      setTick(S.ticksN, j, p.x * rN, p.y * rN, -Math.sin(p.th), Math.cos(p.th), (j === 0 ? TICK0 : TICK) * rN, a * (j === 0 ? 0.8 : 0.5));
    }
    S.dotsP.commit('pa'); S.dotsN.commit('pa');
    commitTicks(S.ticksP); commitTicks(S.ticksN);

    // ---- the example: 78 + 1 in each field (everything on the scalar ring follows its withdrawal, rN)
    const demo = window4(t, 5.0, 5.5, 8.45, 8.9);
    const step = smoother(seg(t, 6.4, 7.1));                        // both markers advance by one residue
    const tieA = smooth(seg(t, 5.5, 6.2)), tieB = smooth(seg(t, 7.1, 7.5));
    let p = bent(A + step, P, LP, RP, 0, 1);
    const mpx = p.x, mpy = p.y;
    p = bentN(A_RED + step, 1);
    const mnx = p.x * rN, mny = p.y * rN;
    p = bentN(SUM_P_RED, 1);
    const zx = p.x * rN, zy = p.y * rN;
    S.marks.setPos(0, mpx, mpy, 0); S.marks.setAlpha(0, demo);
    S.marks.setPos(1, mnx, mny, 0); S.marks.setAlpha(1, demo * tieA);
    S.marks.setPos(2, zx, zy, 0); S.marks.setAlpha(2, demo * tieB); S.marks.setSize(2, 22);
    S.marks.commit('pas');

    // "reduce mod n": first from 78 to 11, then (after the step) from 0 to 0
    p = bent(A, P, LP, RP, 0, 1);
    const ax = p.x, ay = p.y;
    p = bentN(A_RED, 1);
    const bx = p.x * rN, by = p.y * rN;
    S.tieA.setSegment(ax, ay, 0, bx, by, 0).draw(0, tieA);
    S.tieA.opacity = 0.55 * demo * (1 - 0.6 * step) * (1 - smooth(seg(t, 7.2, 7.7)));
    S.tieB.setSegment(mpx, mpy, 0, zx, zy, 0).draw(0, tieB);
    S.tieB.opacity = 0.7 * demo * tieB;
    S.gap.scale.setScalar(rN);
    S.gap.draw(0, smooth(seg(t, 7.4, 7.9)));
    S.gap.opacity = 0.9 * demo * smooth(seg(t, 7.4, 7.6));

    // ---- labels
    const names = window4(t, 4.3, 4.9, 8.4, 8.9);
    ctx.labels.put('fp', TXT_FP, RP * 0.94, -RP * 0.52, 0, names, ST_FP);
    ctx.labels.put('fn', TXT_FN, RN * 0.60 * rN, -RN * 0.42 * rN, 0, names, ST_FN);
    ctx.labels.put('p', step < 0.5 ? TXT_A : TXT_SUM_P, mpx, mpy, 0, demo, ST_OUT);
    ctx.labels.put('n', step < 0.5 ? TXT_A_RED : TXT_SUM_N, mnx, mny, 0, demo * tieA, ST_IN);
    ctx.labels.put('mod', TXT_MOD, (ax + bx) * 0.5, (ay + by) * 0.5, 0, demo * tieA * (1 - step), ST_MOD);
    p = bentN((SUM_P_RED + SUM_N) * 0.5, 1);
    ctx.labels.put('neq', TXT_NEQ, p.x * rN, p.y * rN, 0, demo * smooth(seg(t, 7.7, 8.0)), ST_NEQ);

    // ---- camera: a small drift off axis while the rings are closed, home again for the hand-off
    if (ctx.reducedMotion) setPose(ctx.camera, CAM.FRONT);
    else mixPose(ctx.camera, CAM.FRONT, DRIFT, window4(t, 3.6, 6.4, 7.8, 9.4));
  },

  dispose(ctx) {
    disposeTree(ctx.shared.root);
    ctx.scene.remove(ctx.shared.root);
  },
};
