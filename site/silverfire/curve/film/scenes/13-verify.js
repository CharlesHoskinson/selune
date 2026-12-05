// Chapter 13, "Verifying" (explore only, 0-12 s local; loops on its own, no captions).
//
// What it shows, and what is computed (all from consts.TOY and core/math.js):
//   1. The scalar ring F_67. The signature (r, s) and the hash z are marked; s^-1 lights, then
//      u1 = z * s^-1 and u2 = r * s^-1 light, each tied to the value it came from.
//   2. Two walks on the F_79 grid: G, 2G, 3G, ... up to u1*G, and Q, 2Q, ... up to u2*Q
//      (repeated toyAdd, a fast trace with a short fading tail).
//   3. The chord: the sites of the line through u1*G and u2*Q over F_79 (y = m*x + c mod 79,
//      one site per column). It meets the curve a third time at -R; the mirror tie y -> -y gives
//      R = u1*G + u2*Q. R drops onto the bottom edge, where r is marked: x mod n = r.
//   4. The rejected case: s is changed to the next value s' (searched in init) for which the sum is
//      an ordinary chord sum with x < n and x != r. The same construction, dim and crimson (umbra), lands
//      elsewhere and its drop misses r.
// Seam (lt <= 0.6 and lt >= 11.4): CAM.FRONT, stage.toyPoints('grid') at 0.35, G and Q marked.
import { FatLine, GlowPoints, seg, smooth, smoother, window4, lerp, setPose, disposeTree } from '../core/kit.js';
import { N, P, mod, fmul, finv, toyAdd, toyMul, toyNeg } from '../core/math.js';
import { CAM, TOY, gridToWorld } from '../core/constants.js';
import { toyPoints as buildToyPoints, resultMark as buildResultMark } from '../core/stage.js';
import { palette, colors } from '../core/palette.js';

export const poster = 8.9;
const DUR = 12;
const TAU = Math.PI * 2;
const RING_R = 2.0;            // radius of the F_67 ring (world units, centred on the origin)
const TAIL = 3.5;              // hops of the walk tail that stay visible
const BASE_Y = -1.6;           // grid row (fractional) of the bottom edge used for the x check

const _v = { x: 0, y: 0, z: 0 };
function W(x, y) { return gridToWorld(x, y, _v); }

// ---- the toy verification, computed once
const { z, r, s, G, Q } = TOY;
function verifyParts(sv) {
  const si = finv(sv, N), u1 = fmul(z, si, N), u2 = fmul(r, si, N);
  const A1 = toyMul(u1, G), A2 = toyMul(u2, Q);
  if (!A1 || !A2 || A1[0] === A2[0]) return null;           // keep to the plain chord case
  const R = toyAdd(A1, A2);
  const m = fmul(A2[1] - A1[1], finv(A2[0] - A1[0]));
  return { s: sv, si, u1, u2, A1, A2, R, m, c: mod(A1[1] - m * A1[0]) };
}
const OK = verifyParts(s);                                    // OK.R equals TOY.verify.R
let BAD = null;
for (let d = 1; d < N && !BAD; d++) {
  const sv = mod(s + d, N);
  if (sv === 0) continue;
  const v = verifyParts(sv);
  if (v && v.R && v.R[0] < N && v.R[0] !== r) BAD = v;
}

const ST = (cls, anchor, color, dx = 0, dy = 0) => Object.freeze({ cls, anchor, color, dx, dy });
const ST_G = ST('mono', 'r', palette.teal, -14, 0);
const ST_Q = ST('mono', 'r', palette.sky, -14, 0);
const ST_FN = ST('serif', 'c', palette.violet);
const ST_U1G = ST('mono', 'l', palette.teal, 14, -4);
const ST_U2Q = ST('mono', 'l', palette.sky, 14, -4);
const ST_SUM = ST('mono', 'l', palette.silver, 18, -6);
const ST_CHK = ST('mono', 'l', palette.silver, 12, 0);
const ST_R = ST('mono', 'r', palette.violet, -10, -30);
const ST_BAD = ST('mono', 'l', palette.umbra, 12, 0);

// Point of residue j on the F_67 ring: 0 at the top, increasing clockwise.
function ringXY(j, rad, out) { const a = Math.PI / 2 - TAU * j / N; out.x = Math.cos(a) * rad; out.y = Math.sin(a) * rad; return out; }
// An arc tie from residue a to residue b, bowed toward the centre.
function tiePoints(a, b, n) {
  const pa = ringXY(a, RING_R, { x: 0, y: 0 }), pb = ringXY(b, RING_R, { x: 0, y: 0 });
  // control point on the mid-angle ray: near the rim for close residues, near the centre for far ones
  let da = Math.abs(a - b) / N; if (da > 0.5) da = 1 - da;
  const mx = pa.x + pb.x, my = pa.y + pb.y, ml = Math.hypot(mx, my) || 1, k = RING_R * (1 - 0.8 * Math.sin(Math.PI * da));
  const cx = mx / ml * k, cy = my / ml * k, buf = new Float32Array(n * 3);
  for (let i = 0; i < n; i++) {
    const u = i / (n - 1), w0 = (1 - u) * (1 - u), w1 = 2 * u * (1 - u), w2 = u * u;
    buf[i * 3] = w0 * pa.x + w1 * cx + w2 * pb.x; buf[i * 3 + 1] = w0 * pa.y + w1 * cy + w2 * pb.y;
  }
  return buf;
}
// A walk base, 2*base, ..., k*base as a polyline with cumulative arc-length fractions.
function walk(k, base) {
  const xyz = new Float32Array(k * 3), frac = new Float64Array(k);
  let acc = null, len = 0;
  for (let j = 0; j < k; j++) {
    acc = toyAdd(acc, base);
    W(acc[0], acc[1]); xyz[j * 3] = _v.x; xyz[j * 3 + 1] = _v.y;
    if (j > 0) len += Math.hypot(xyz[j * 3] - xyz[j * 3 - 3], xyz[j * 3 + 1] - xyz[j * 3 - 2]);
    frac[j] = len;
  }
  for (let j = 0; j < k; j++) frac[j] /= len;
  return { xyz, frac, k };
}
function fracAt(w, h) { if (h <= 0) return 0; if (h >= w.k - 1) return 1; const i = Math.floor(h); return lerp(w.frac[i], w.frac[i + 1], h - i); }

// Everything of one chord construction: line sites, third point, mirror tie, sum, drop.
function makeChord(THREE, g, v, color, dim) {
  const o = {};
  o.sites = new GlowPoints(P, { color, size: dim ? 7 : 9, alpha: 0 });
  for (let x = 0; x < P; x++) { W(x, mod(v.m * x + v.c)); o.sites.setPos(x, _v.x, _v.y, 0); }
  o.sites.commit();
  const T = toyNeg(v.R);
  o.third = new GlowPoints(1, { color, size: dim ? 16 : 20, alpha: 0 });
  W(T[0], T[1]); o.third.setPos(0, _v.x, _v.y, 0); o.third.commit();
  const tx = _v.x, ty = _v.y;
  W(v.R[0], v.R[1]);
  o.rx = _v.x; o.ry = _v.y;
  o.tie = new FatLine(2, { color, width: 1.4, opacity: 0, soft: 0.8, dash: 14 }).setSegment(tx, ty, 0, o.rx, o.ry, 0);
  const by = W(v.R[0], BASE_Y).y;
  o.drop = new FatLine(2, { color: dim ? color : palette.silver, width: 1.3, opacity: 0, soft: 0.8 }).setSegment(o.rx, o.ry, 0, o.rx, by, 0);
  o.foot = { x: o.rx, y: by };
  o.mid = { x: o.rx, y: (o.ry + by) * 0.5 };
  g.add(o.sites, o.tie, o.drop, o.third);
  return o;
}

export default {
  id: 'verify', start: 224, end: 236, poster,

  init(ctx) {
    const THREE = ctx.THREE;
    const S = (ctx.shared = {});
    const g = (S.root = new THREE.Group());
    ctx.scene.add(g);
    S.ok = OK; S.bad = BAD;

    S.grid = buildToyPoints('grid');

    // ---- the F_67 ring
    const RS = 161, rb = new Float32Array(RS * 3);
    for (let i = 0; i < RS; i++) { ringXY(i * N / (RS - 1), RING_R, _v); rb[i * 3] = _v.x; rb[i * 3 + 1] = _v.y; }
    S.ring = new FatLine(RS, { color: palette.violet, width: 1.3, opacity: 0, soft: 0.8 }).setPoints(rb);
    S.ringDots = new GlowPoints(N, { color: palette.violet, size: 6, alpha: 0 });
    for (let j = 0; j < N; j++) { ringXY(j, RING_R, _v); S.ringDots.setPos(j, _v.x, _v.y, 0); }
    S.ringDots.commit();
    // marks: 0 s, 1 z, 2 r (silver: what the verifier is given); 3 s^-1, 4 u1, 5 u2 (violet)
    S.ringVals = [s, z, r, OK.si, OK.u1, OK.u2];
    S.ringMarks = new GlowPoints(6, { color: palette.silver, size: 18, alpha: 0 });
    S.ringLab = [];
    for (let i = 0; i < 6; i++) {
      ringXY(S.ringVals[i], RING_R, _v); S.ringMarks.setPos(i, _v.x, _v.y, 0);
      if (i >= 3) S.ringMarks.setColor(i, colors.violet);
      // givens are named outside the ring, results inside it
      const out = i < 3, rad = out ? RING_R + 0.28 : RING_R - 0.26;
      const p = ringXY(S.ringVals[i], rad, { x: 0, y: 0 });
      const side = Math.abs(p.x) < 0.35 ? 'c' : (p.x > 0) === out ? 'l' : 'r';
      S.ringLab.push({ x: p.x, y: p.y, st: ST('mono', side, i < 3 ? palette.silver : palette.violet) });
    }
    S.ringMarks.commit();
    S.ringTxt = ['s', 'z', 'r', 's⁻¹', 'u₁ = z·s⁻¹', 'u₂ = r·s⁻¹'];
    S.tieInv = new FatLine(33, { color: palette.sky, width: 1.4, opacity: 0, soft: 0.8 }).setPoints(tiePoints(s, OK.si, 33));
    S.tieU1 = new FatLine(33, { color: palette.sky, width: 1.4, opacity: 0, soft: 0.8 }).setPoints(tiePoints(z, OK.u1, 33));
    S.tieU2 = new FatLine(33, { color: palette.sky, width: 1.4, opacity: 0, soft: 0.8 }).setPoints(tiePoints(r, OK.u2, 33));

    // ---- the two walks
    S.w1 = walk(OK.u1, G); S.w2 = walk(OK.u2, Q);
    S.trail1 = new FatLine(S.w1.k, { color: palette.teal, width: 1.3, opacity: 0, soft: 0.8 }).setPoints(S.w1.xyz);
    S.trail2 = new FatLine(S.w2.k, { color: palette.sky, width: 1.3, opacity: 0, soft: 0.8 }).setPoints(S.w2.xyz);
    S.heads = new GlowPoints(2, { color: palette.teal, size: 16, alpha: 0 });
    S.heads.setColor(1, colors.sky);
    // bases G, Q and the walk ends u1*G, u2*Q
    S.marks = new GlowPoints(4, { color: palette.teal, size: 22, alpha: 0 });
    S.marks.setColor(1, colors.sky); S.marks.setColor(3, colors.sky);
    S.mk = [G, Q, OK.A1, OK.A2].map((pt) => { W(pt[0], pt[1]); return { x: _v.x, y: _v.y }; });
    for (let i = 0; i < 4; i++) S.marks.setPos(i, S.mk[i].x, S.mk[i].y, 0);
    S.marks.commit();

    // ---- the chord, the sum and the r check
    S.cOk = makeChord(THREE, g, OK, palette.sky, false);
    S.cBad = BAD ? makeChord(THREE, g, BAD, palette.umbra, true) : null;
    S.R = buildResultMark();
    const x0 = W(-0.5, BASE_Y).x, x1 = W(P - 0.5, BASE_Y).x, by = _v.y;
    S.base = new FatLine(2, { color: palette.silver, width: 1.2, opacity: 0, soft: 0.8 }).setSegment(x0, by, 0, x1, by, 0);
    W(r, BASE_Y);
    S.rTick = new FatLine(2, { color: palette.violet, width: 2.4, opacity: 0, soft: 0.6 }).setSegment(_v.x, by - 0.16, 0, _v.x, by + 0.16, 0);
    S.rLab = { x: _v.x, y: by - 0.16 };
    S.badMarks = new GlowPoints(3, { color: palette.umbra, size: 16, alpha: 0 });   // u1'G, u2'Q, R'
    if (BAD) {
      const pts = [BAD.A1, BAD.A2, BAD.R];
      for (let i = 0; i < 3; i++) { W(pts[i][0], pts[i][1]); S.badMarks.setPos(i, _v.x, _v.y, 0); }
      S.badMarks.setSize(2, 24); S.badMarks.commit();
    }

    g.add(S.grid, S.ring, S.ringDots, S.tieInv, S.tieU1, S.tieU2, S.ringMarks,
      S.trail1, S.trail2, S.base, S.rTick, S.marks, S.heads, S.badMarks, S.R);
  },

  update(ctx, lt) {
    const S = ctx.shared, L = ctx.labels;
    const t = lt < 0 ? 0 : lt > DUR ? DUR : lt;
    const rm = ctx.reducedMotion;

    // ---- the grid: dims under the ring, otherwise at the hand-off level 0.35
    const ringOn = window4(t, 0.6, 1.2, 3.0, 3.5);
    S.grid.opacity = 0.35 - 0.25 * ringOn;

    // ---- 1. the F_67 ring: givens, then s^-1, then u1 and u2
    S.ring.opacity = 0.35 * ringOn; S.ring.draw(0, smooth(seg(t, 0.6, 1.3)));
    for (let j = 0; j < N; j++) S.ringDots.setAlpha(j, 0.7 * ringOn * smooth(seg(t, 0.7 + 0.5 * j / N, 0.9 + 0.5 * j / N)));
    S.ringDots.commit('a');
    const givens = smooth(seg(t, 1.2, 1.5)), inv = smooth(seg(t, 1.6, 1.95)), us = smooth(seg(t, 2.05, 2.5));
    const lv = [givens, givens, givens, inv, us, us];
    // narrow stages: the labels u1 and u2 sit at nearly the same height inside a small ring and
    // would run into each other, so u2 moves up and u1 moves down by most of a line
    const vh = ctx.viewport.h;
    if (S.labVh !== vh) {
      S.labVh = vh;
      const em = 8.5 + 5 * vh / 1080, k = vh < 420 ? 0.8 * em : 0;
      S.ringSt = S.ringLab.map((l, i) => (i === 4 ? ST(l.st.cls, l.st.anchor, l.st.color, 0, k) : i === 5 ? ST(l.st.cls, l.st.anchor, l.st.color, 0, -k) : l.st));
    }
    for (let i = 0; i < 6; i++) {
      // s fades back once its inverse is in hand; z and r once u1 and u2 are
      const keep = i === 0 ? 1 - 0.6 * inv : i < 3 ? 1 - 0.5 * us : 1;
      S.ringMarks.setAlpha(i, lv[i] * keep * ringOn);
      L.put('ring' + i, S.ringTxt[i], S.ringLab[i].x, S.ringLab[i].y, 0, lv[i] * ringOn * (i < 3 ? 0.4 + 0.6 * keep : 1), S.ringSt[i]);
    }
    S.ringMarks.commit('a');
    S.tieInv.draw(0, smooth(seg(t, 1.55, 1.9))); S.tieInv.opacity = 0.55 * ringOn * (1 - 0.5 * us);
    S.tieU1.draw(0, smooth(seg(t, 2.0, 2.4))); S.tieU1.opacity = 0.55 * ringOn;
    S.tieU2.draw(0, smooth(seg(t, 2.0, 2.4))); S.tieU2.opacity = 0.55 * ringOn;
    L.put('fn', 'Fₙ', 0, 0, 0, ringOn * 0.8, ST_FN);

    // ---- 2. the walks u1*G and u2*Q
    const w1 = seg(t, 3.5, 5.0), w2 = seg(t, 4.6, 6.3);
    const h1 = smoother(w1) * (S.w1.k - 1), h2 = smoother(w2) * (S.w2.k - 1);
    const tail = rm ? 1e3 : TAIL;
    const end1 = smooth(seg(t, 5.0, 5.3)), end2 = smooth(seg(t, 6.3, 6.6));
    S.trail1.draw(fracAt(S.w1, h1 - tail), fracAt(S.w1, h1));
    S.trail1.opacity = (w1 > 0 ? 0.5 : 0) * (1 - end1) * (rm ? 0.6 : 1);
    S.trail2.draw(fracAt(S.w2, h2 - tail), fracAt(S.w2, h2));
    S.trail2.opacity = (w2 > 0 ? 0.5 : 0) * (1 - end2) * (rm ? 0.6 : 1);
    for (let i = 0; i < 2; i++) {
      const w = i === 0 ? S.w1 : S.w2, h = i === 0 ? h1 : h2, on = i === 0 ? w1 : w2;
      const k = Math.min(Math.floor(h), w.k - 2), f = h - k;
      S.heads.setPos(i, lerp(w.xyz[k * 3], w.xyz[k * 3 + 3], f), lerp(w.xyz[k * 3 + 1], w.xyz[k * 3 + 4], f), 0);
      S.heads.setAlpha(i, rm ? 0 : (on > 0 && on < 1 ? 0.9 : 0));
    }
    S.heads.commit('pa');

    // bases G, Q: present at both seams, dimmed under the ring and during the rejected case
    const badOn = window4(t, 9.3, 9.6, 10.7, 11.2);
    const baseVis = (1 - ringOn) * (1 - 0.6 * smooth(seg(t, 7.0, 7.5)) * (1 - smooth(seg(t, 10.8, 11.3))));
    S.marks.setAlpha(0, 0.9 * baseVis); S.marks.setAlpha(1, 0.9 * baseVis);
    L.put('G', 'G', S.mk[0].x, S.mk[0].y, 0, baseVis, ST_G);
    L.put('Q', 'Q', S.mk[1].x, S.mk[1].y, 0, baseVis, ST_Q);
    // walk ends u1*G, u2*Q: stay through the chord, dim in the rejected case
    const endVis = Math.min(1, end1 + 0) * (1 - smooth(seg(t, 10.8, 11.3)));
    const endVis2 = end2 * (1 - smooth(seg(t, 10.8, 11.3)));
    const dimBad = 1 - 0.65 * smooth(seg(t, 9.0, 9.4));
    S.marks.setAlpha(2, endVis * dimBad); S.marks.setAlpha(3, endVis2 * dimBad);
    S.marks.commit('a');
    const endLab = 1 - smooth(seg(t, 9.0, 9.35));
    L.put('u1G', 'u₁·G', S.mk[2].x, S.mk[2].y, 0, end1 * endLab, ST_U1G);
    L.put('u2Q', 'u₂·Q', S.mk[3].x, S.mk[3].y, 0, end2 * endLab, ST_U2Q);

    // ---- 3. the chord through u1*G and u2*Q, the third point, the mirror, R, and x mod n = r
    const C = S.cOk;
    const chordOn = window4(t, 6.6, 7.0, 8.3, 8.8);
    for (let x = 0; x < P; x++) C.sites.setAlpha(x, 0.9 * chordOn * smooth(seg(t, 6.7 + 0.6 * x / P, 6.85 + 0.6 * x / P)));
    C.sites.commit('a');
    const third = window4(t, 7.35, 7.6, 8.3, 8.8);
    C.third.setAlpha(0, third); C.third.commit('a');
    C.tie.draw(0, smooth(seg(t, 7.6, 8.0))); C.tie.opacity = 0.7 * window4(t, 7.6, 7.65, 8.4, 8.9);
    const rOn = smooth(seg(t, 7.9, 8.2)) * (1 - smooth(seg(t, 10.8, 11.3)));
    S.R.opacity = rOn;
    L.put('sum', 'u₁·G + u₂·Q', C.rx, C.ry, 0, rOn * (1 - 0.5 * badOn), ST_SUM);
    const chk = window4(t, 8.2, 8.5, 10.8, 11.3);
    S.base.opacity = 0.35 * chk; S.rTick.opacity = 0.9 * chk;
    L.put('r', 'r', S.rLab.x, S.rLab.y, 0, chk, ST_R);
    C.drop.draw(0, smooth(seg(t, 8.35, 8.7))); C.drop.opacity = 0.6 * chk;
    L.put('chk', 'x mod n = r', C.mid.x, C.mid.y, 0, window4(t, 8.6, 8.85, 10.8, 11.3), ST_CHK);

    // ---- 4. the rejected case: s changed, the same construction, dim and crimson
    const B = S.cBad;
    if (B) {
      for (let x = 0; x < P; x++) B.sites.setAlpha(x, 0.45 * badOn * smooth(seg(t, 9.5 + 0.5 * x / P, 9.65 + 0.5 * x / P)));
      B.sites.commit('a');
      const bt = window4(t, 9.95, 10.1, 10.6, 11.0);
      B.third.setAlpha(0, 0.5 * bt); B.third.commit('a');
      B.tie.draw(0, smooth(seg(t, 10.05, 10.3))); B.tie.opacity = 0.3 * bt;
      S.badMarks.setAlpha(0, 0.55 * badOn); S.badMarks.setAlpha(1, 0.55 * badOn);
      const bR = window4(t, 10.25, 10.45, 10.8, 11.3);
      S.badMarks.setAlpha(2, 0.5 * bR); S.badMarks.commit('a');
      B.drop.draw(0, smooth(seg(t, 10.35, 10.6))); B.drop.opacity = 0.32 * bR;
      L.put('bad', 'x mod n ≠ r', B.mid.x, B.mid.y, 0, 0.85 * window4(t, 10.45, 10.6, 10.8, 11.3), ST_BAD);
    }

    setPose(ctx.camera, CAM.FRONT);
  },

  dispose(ctx) {
    disposeTree(ctx.shared.root);
    ctx.scene.remove(ctx.shared.root);
  },
};
