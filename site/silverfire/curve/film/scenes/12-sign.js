// Chapter 12, "Signing" (explore only, 212-224 s; local 0..12 loops).
//
// What it shows, and what is computed (toy ECDSA, the signature every chapter uses):
//   1. k, the nonce, is a mark on the F_67 ring (scalars).
//   2. R = k*G: the multiples 1G..kG of math.toyMultiples() are walked on the F_79 grid as a quick
//      trace, and R lights where the walk stops (it equals math.toyMul(k, G)).
//   3. r = x(R) mod n: x(R) drops from R to the grid's lower edge, travels to the teal F_79 ring,
//      then crosses by a tie to the violet F_67 ring (mod n), as in chapter 1. The value keeps its
//      name (x(R) < n at this size) but changes field: the mark turns from teal to violet.
//   4. s = k^-1 (z + r*d) mod n on the F_67 ring: z enters from the side, d appears; ties from z, r
//      and d meet at z + r*d, then ties from that point and from k meet at s.
//   5. r and s lift off the ring and sit together as the signature (r, s).
//   The first and last 0.6 s are the same quiet state: grid points, G, and the two faint rings.
//   Every value is read from consts.TOY or computed with math (mod, fadd, fmul, finv, toyMul).
//
// Camera: CAM.FRONT. For a frame narrower than 16:9 the camera only pulls back along z until the
// whole layout fits (the explore page may give the picture a narrower box).
import { FatLine, GlowPoints, seg, smooth, smoother, window4, lerp, setPose, disposeTree } from '../core/kit.js';
import * as math from '../core/math.js';
import { CAM, TOY, gridToWorld } from '../core/constants.js';
import { toyPoints as buildToyPoints } from '../core/stage.js';
import { palette, colors } from '../core/palette.js';

const TAU = Math.PI * 2;
const { P, N } = math;
const XG = -2.6;                        // the grid sits left of centre, the rings to its right
const CX = 4.3, CY = 0.55;              // centre of the two rings
const RP = 1.85, RN = RP * N / P;       // same residue spacing on both rings, as in chapter 1
const RING_S = 161;
const FIT_HALF_W = 6.95;                // world half-width the layout needs at z = 0
const EQ_Y = CY - RP - 0.62;            // where the equations stand, under the rings
const PAIR_Y = EQ_Y - 0.78, PAIR_DX = 0.55;
const HOLD = 0.6;                       // still frames at both ends of the loop

// ---- the toy values (none typed)
const { d, z, k, G } = TOY;
const MULT = math.toyMultiples();
const R = math.toyMul(k, G);
const XR = R[0];                         // x(R) in F_79
const R_MOD = math.mod(XR, N);           // r in F_67
const RD = math.fmul(R_MOD, d, N);
const ZRD = math.fadd(z, RD, N);
const KINV = math.finv(k, N);
const S_RAW = math.fmul(KINV, ZRD, N);
const SUB = '₀₁₂₃₄₅₆₇₈₉';
const sub = (v) => String(v).replace(/[0-9]/g, (c) => SUB[+c]);

const TXT = Object.freeze({
  G: 'G', k: 'k', d: 'd', z: 'z', R: 'R = k·G', x: String(XR), r: 'r', s: 's',
  rEq: 'r = x(R) mod n', sEq: 's = k⁻¹(z + r·d)', pair: '(r, s)', pairV: '(' + R_MOD + ', ' + S_RAW + ')',
  zrd: 'z + r·d', fp: 'F' + sub(P), fn: 'F' + sub(N), modn: 'mod n', xR: 'x(R)',
});
const ST = (cls, anchor, dx, dy, color) => Object.freeze({ cls, anchor, dx, dy, color });
const ST_G = ST('mono', 'r', -12, 0, palette.teal);
const ST_R = ST('mono', 'l', 16, -2, palette.silver);
const ST_XR = ST('mono', 'r', -10, 0, palette.sky);
const ST_VIO_OUT = ST('mono', 'l', 14, 0, palette.violet);
const ST_VIO_IN = ST('mono', 'c', 0, 0, palette.violet);
const ST_TEAL_OUT = ST('mono', 'l', 14, 0, palette.teal);
const ST_MOD = ST('sans', 'r', -10, 0, palette.sky);
const ST_VIO_R = ST('mono', 'r', -10, 0, palette.violet);
const ST_EQ = ST('mono', 'c', 0, 0, palette.text);
const ST_PAIR = ST('mono', 't', 0, 14, palette.violet);
const ST_FP = ST('serif', 'l', 12, 0, palette.teal);
const ST_FN = ST('serif', 'c', 0, 0, palette.violet);

// Residue j on a ring of the given count and radius: residue 0 at the top, increasing
// counter-clockwise (the closed ring of chapter 1).
const _o = { x: 0, y: 0, nx: 0, ny: 0 };
function ring(j, count, rad) {
  const th = ((j + 0.5) / count - 0.5) * TAU;
  _o.nx = Math.sin(th); _o.ny = -Math.cos(th);
  _o.x = CX + rad * _o.nx; _o.y = CY + rad * _o.ny;
  return _o;
}
const _v = { x: 0, y: 0, z: 0 };
function grid(x, y) { gridToWorld(x, y, _v); _v.x += XG; return _v; }

// Marks (GlowPoints indices)
const M_G = 0, M_HEAD = 1, M_R = 2, M_FOOT = 3, M_X = 4, M_Z = 5, M_D = 6, M_K = 7, M_SUM = 8, M_S = 9, M_COUNT = 10;

export const poster = 10.6;

export default {
  id: 'sign', start: 212, end: 224,
  poster,

  init(ctx) {
    const THREE = ctx.THREE;
    const S = (ctx.shared = {});
    const g = (S.root = new THREE.Group());
    ctx.scene.add(g);
    if (!math.toyEq(R, MULT[k]) || R_MOD !== TOY.r || S_RAW !== TOY.s) console.error('12-sign: toy values disagree with consts.TOY');

    // grid of E(F_79), shifted left
    S.pts = buildToyPoints('grid');
    S.pts.position.x = XG;

    // the two rings
    S.ringP = new FatLine(RING_S, { color: palette.teal, width: 1.4, opacity: 0.25, soft: 0.8 });
    S.ringN = new FatLine(RING_S, { color: palette.violet, width: 1.4, opacity: 0.25, soft: 0.8 });
    const buf = new Float32Array(RING_S * 3);
    for (const [line, rad] of [[S.ringP, RP], [S.ringN, RN]]) {
      for (let i = 0; i < RING_S; i++) { const a = (i / (RING_S - 1)) * TAU; buf[i * 3] = CX + rad * Math.sin(a); buf[i * 3 + 1] = CY - rad * Math.cos(a); buf[i * 3 + 2] = 0; }
      line.setPoints(buf);
    }
    S.dotsP = new GlowPoints(P, { color: palette.teal, size: 6 });
    S.dotsN = new GlowPoints(N, { color: palette.violet, size: 6 });
    for (let j = 0; j < P; j++) { const p = ring(j, P, RP); S.dotsP.setPos(j, p.x, p.y, 0); }
    for (let j = 0; j < N; j++) { const p = ring(j, N, RN); S.dotsN.setPos(j, p.x, p.y, 0); }
    S.dotsP.commit(); S.dotsN.commit();

    // the walk 1G .. kG, with its cumulative arc length so the head follows the drawn trace
    S.trace = new FatLine(k, { color: palette.sky, width: 1.3, opacity: 0, soft: 0.8 });
    const tb = new Float32Array(k * 3);
    S.cum = new Float32Array(k);
    for (let i = 0; i < k; i++) {
      const q = grid(MULT[i + 1][0], MULT[i + 1][1]);
      tb[i * 3] = q.x; tb[i * 3 + 1] = q.y; tb[i * 3 + 2] = 0;
      if (i > 0) S.cum[i] = S.cum[i - 1] + Math.hypot(tb[i * 3] - tb[i * 3 - 3], tb[i * 3 + 1] - tb[i * 3 - 2]);
    }
    S.traceXY = tb;
    S.trace.setPoints(tb);

    // fixed world positions of everything that has a home
    const W = (S.W = {});
    let q = grid(G[0], G[1]); W.G = [q.x, q.y];
    q = grid(R[0], R[1]); W.R = [q.x, q.y];
    q = grid(XR, -1.2); W.foot = [q.x, q.y];
    let p = ring(XR, P, RP); W.xP = [p.x, p.y, p.nx, p.ny];
    p = ring(R_MOD, N, RN); W.xN = [p.x, p.y, p.nx, p.ny];
    p = ring(k, N, RN); W.k = [p.x, p.y, p.nx, p.ny];
    p = ring(d, N, RN); W.d = [p.x, p.y, p.nx, p.ny];
    p = ring(z, N, RN); W.z = [p.x, p.y, p.nx, p.ny];
    p = ring(ZRD, N, RN); W.sum = [p.x, p.y, p.nx, p.ny];
    p = ring(S_RAW, N, RN); W.s = [p.x, p.y, p.nx, p.ny];
    W.zIn = [CX + RP + 2.4, W.z[1]];                     // z arrives from the right edge
    W.pr = [CX - PAIR_DX, PAIR_Y]; W.ps = [CX + PAIR_DX, PAIR_Y];

    const tie = (a, b, color, width, dash) => {
      const l = new FatLine(2, { color, width, opacity: 0, soft: 0.8, dash: dash || 0 });
      l.setSegment(a[0], a[1], 0, b[0], b[1], 0);
      return l;
    };
    S.drop = tie(W.R, W.foot, palette.sky, 1.3, 14);
    S.carry = tie(W.foot, W.xP, palette.teal, 1.3);
    S.tieMod = tie(W.xP, W.xN, palette.sky, 1.6);
    S.tieZ = tie(W.z, W.sum, palette.sky, 1.3);
    S.tieR = tie(W.xN, W.sum, palette.sky, 1.3);
    S.tieD = tie(W.d, W.sum, palette.sky, 1.3);
    S.tieSum = tie(W.sum, W.s, palette.sky, 1.3);
    S.tieK = tie(W.k, W.s, palette.sky, 1.3);
    S.ties = [S.tieZ, S.tieR, S.tieD, S.tieSum, S.tieK];

    S.marks = new GlowPoints(M_COUNT, { color: palette.violet, size: 20 });
    S.marks.setColor(M_G, colors.teal); S.marks.setSize(M_G, 20);
    S.marks.setColor(M_HEAD, colors.silver); S.marks.setSize(M_HEAD, 16);
    S.marks.setColor(M_R, colors.silver); S.marks.setSize(M_R, 28);
    S.marks.setColor(M_FOOT, colors.teal); S.marks.setSize(M_FOOT, 13);
    S.marks.setSize(M_X, 22); S.marks.setSize(M_K, 22); S.marks.setSize(M_SUM, 15); S.marks.setSize(M_S, 24);
    S.marks.commit();

    g.add(S.pts, S.ringP, S.ringN, S.dotsP, S.dotsN, S.trace, S.drop, S.carry, S.tieMod, S.tieZ, S.tieR, S.tieD, S.tieSum, S.tieK, S.marks);
  },

  update(ctx, t) {
    const S = ctx.shared, W = S.W, M = S.marks, L = ctx.labels;
    const end = ctx.duration - HOLD;                                   // back to the quiet state here
    const out = 1 - smooth(seg(t, end - 0.4, end));                   // closing fade of what was built

    // ---- base: grid, G, rings (the same at both ends of the loop)
    S.pts.opacity = 0.42;
    M.setPos(M_G, W.G[0], W.G[1], 0); M.setAlpha(M_G, 0.95);
    L.put('G', TXT.G, W.G[0], W.G[1], 0, 0.9, ST_G);
    const teal = 0.22 + 0.4 * window4(t, 4.2, 4.8, 6.0, 6.6);         // F_79 ring is lit while x(R) lives there
    const viol = 0.22 + 0.25 * window4(t, 5.8, 6.4, end - 0.4, end);
    S.ringP.opacity = teal; S.ringN.opacity = viol;
    S.dotsP.opacity = teal * 2.2; S.dotsN.opacity = viol * 2.2;
    L.put('fp', TXT.fp, CX + RP * 0.72, CY + RP * 0.72, 0, 0.75, ST_FP);
    L.put('fn', TXT.fn, CX, CY, 0, 0.75, ST_FN);

    // ---- 1. k on the F_67 ring
    const kIn = smooth(seg(t, 0.6, 1.1)) * out;
    M.setPos(M_K, W.k[0], W.k[1], 0); M.setAlpha(M_K, kIn); M.setSize(M_K, 22 + 10 * (1 - smooth(seg(t, 0.6, 1.2))));
    L.put('k', TXT.k, W.k[0] - W.k[2] * 0.32, W.k[1] - W.k[3] * 0.32, 0, kIn, ST_VIO_IN);

    // ---- 2. R = k·G: the walk 1G .. kG as a quick trace, then R lit
    const walk = smoother(seg(t, 1.4, 3.0));
    S.trace.draw(0, walk);
    S.trace.opacity = 0.32 * smooth(seg(t, 1.3, 1.5)) * (1 - smooth(seg(t, 3.3, 3.9)));
    const len = walk * S.cum[S.cum.length - 1];
    let i = 0;
    while (i < S.cum.length - 2 && S.cum[i + 1] < len) i++;
    const f = S.cum[i + 1] > S.cum[i] ? Math.min(1, (len - S.cum[i]) / (S.cum[i + 1] - S.cum[i])) : 1;
    const X = S.traceXY;
    M.setPos(M_HEAD, lerp(X[i * 3], X[i * 3 + 3], f), lerp(X[i * 3 + 1], X[i * 3 + 4], f), 0);
    M.setAlpha(M_HEAD, window4(t, 1.3, 1.5, 2.9, 3.2));
    const rIn = smooth(seg(t, 2.85, 3.3));
    M.setPos(M_R, W.R[0], W.R[1], 0); M.setAlpha(M_R, rIn * out);
    L.put('R', TXT.R, W.R[0], W.R[1], 0, rIn * out, ST_R);

    // ---- 3. r = x(R) mod n: drop to the grid's edge, carry to F_79, cross to F_67
    const drop = smoother(seg(t, 3.6, 4.2));
    S.drop.draw(0, drop); S.drop.opacity = 0.55 * smooth(seg(t, 3.6, 3.7)) * (1 - smooth(seg(t, 4.9, 5.4)));
    const footA = window4(t, 4.1, 4.3, 5, 5.3);
    M.setPos(M_FOOT, W.foot[0], W.foot[1], 0); M.setAlpha(M_FOOT, footA);
    L.put('xR', TXT.xR, (W.R[0] + W.foot[0]) * 0.5, (W.R[1] + W.foot[1]) * 0.5, 0, window4(t, 3.9, 4.2, 4.9, 5.3), ST_XR);
    const carry = smoother(seg(t, 4.3, 5.1));
    S.carry.draw(0, carry); S.carry.opacity = 0.3 * smooth(seg(t, 4.3, 4.4)) * (1 - smooth(seg(t, 5.2, 5.7)));
    const cross = smoother(seg(t, 5.45, 6.15));
    S.tieMod.draw(0, smooth(seg(t, 5.2, 5.6))); S.tieMod.opacity = 0.6 * smooth(seg(t, 5.2, 5.3)) * (1 - smooth(seg(t, 6.3, 6.8)));
    L.put('mod', TXT.modn, (W.xP[0] + W.xN[0]) * 0.5, (W.xP[1] + W.xN[1]) * 0.5, 0, window4(t, 5.25, 5.6, 6.3, 6.7), ST_MOD);
    let mx = lerp(W.foot[0], W.xP[0], carry), my = lerp(W.foot[1], W.xP[1], carry);
    mx = lerp(mx, W.xN[0], cross); my = lerp(my, W.xN[1], cross);
    const lift = smoother(seg(t, 9.3, 9.95));                          // r and s lift to the pair in step 5
    mx = lerp(mx, W.pr[0], lift); my = lerp(my, W.pr[1], lift);
    M.setPos(M_X, mx, my, 0);
    M.setRGB(M_X, lerp(colors.teal.r, colors.violet.r, cross), lerp(colors.teal.g, colors.violet.g, cross), lerp(colors.teal.b, colors.violet.b, cross));
    const xA = smooth(seg(t, 4.15, 4.4)) * out;
    M.setAlpha(M_X, xA);
    // the value keeps its name across the crossing (teal label outside, violet label inside), then
    // takes the name r once it lives in F_67
    const rName = smooth(seg(t, 6.5, 6.9));
    const lo = -0.3, nx = W.xN[2], ny = W.xN[3];
    L.put('x', TXT.x, mx, my, 0, xA * (1 - smooth(cross * 2)), ST_TEAL_OUT);
    L.put('xN', TXT.x, mx + nx * lo, my + ny * lo, 0, xA * smooth(cross * 2 - 1) * (1 - rName), ST_VIO_IN);
    L.put('r', TXT.r, mx + nx * lo, my + ny * lo, 0, xA * rName * (1 - lift), ST_VIO_IN);
    L.put('rEq', TXT.rEq, CX, EQ_Y, 0, window4(t, 4.5, 5, 6.7, 7.1), ST_EQ);

    // ---- 4. s = k⁻¹(z + r·d) on the F_67 ring
    const zMove = smoother(seg(t, 6.3, 7.2));
    const zA = smooth(seg(t, 6.3, 6.7)) * (1 - smooth(seg(t, 8.9, 9.5)));
    const zx = lerp(W.zIn[0], W.z[0], zMove), zy = lerp(W.zIn[1], W.z[1], zMove);
    M.setPos(M_Z, zx, zy, 0); M.setAlpha(M_Z, zA * out);
    L.put('z', TXT.z, zx, zy, 0, zA * out, ST_VIO_OUT);
    const dA = smooth(seg(t, 6.7, 7.2)) * (1 - smooth(seg(t, 8.9, 9.5)));
    M.setPos(M_D, W.d[0], W.d[1], 0); M.setAlpha(M_D, dA * out);
    L.put('d', TXT.d, W.d[0] - W.d[2] * 0.32, W.d[1] - W.d[3] * 0.32, 0, dA * out, ST_VIO_IN);
    const meet = smoother(seg(t, 7.3, 7.9)), fin = smoother(seg(t, 8.05, 8.65));
    const tiesOut = 1 - smooth(seg(t, 8.8, 9.3));
    S.tieZ.draw(0, meet); S.tieR.draw(0, meet); S.tieD.draw(0, meet);
    for (let j = 0; j < 3; j++) S.ties[j].opacity = 0.5 * smooth(seg(t, 7.3, 7.4)) * tiesOut;
    S.tieSum.draw(0, fin); S.tieK.draw(0, fin);
    S.tieSum.opacity = S.tieK.opacity = 0.6 * smooth(seg(t, 8.05, 8.15)) * tiesOut;
    const sumA = smooth(seg(t, 7.75, 8)) * tiesOut;
    M.setPos(M_SUM, W.sum[0], W.sum[1], 0); M.setAlpha(M_SUM, sumA);
    L.put('sum', TXT.zrd, W.sum[0] - W.sum[2] * 0.12, W.sum[1] - W.sum[3] * 0.12, 0, sumA * (1 - smooth(seg(t, 8.3, 8.6))), ST_VIO_R);
    L.put('sEq', TXT.sEq, CX, EQ_Y, 0, window4(t, 7.2, 7.7, 8.85, 9.2), ST_EQ);
    const sA = smooth(seg(t, 8.5, 8.8)) * out;
    const sx = lerp(W.s[0], W.ps[0], lift), sy = lerp(W.s[1], W.ps[1], lift);
    M.setPos(M_S, sx, sy, 0); M.setAlpha(M_S, sA); M.setSize(M_S, 24 + 10 * (1 - smooth(seg(t, 8.5, 9))));
    L.put('s', TXT.s, sx - W.s[2] * 0.3, sy - W.s[3] * 0.3, 0, sA * (1 - lift), ST_VIO_IN);

    // ---- 5. the pair (r, s)
    const pairA = smooth(seg(t, 9.7, 10.1)) * out;
    L.put('pair', TXT.pair, CX, EQ_Y, 0, pairA, ST_EQ);
    L.put('pairV', TXT.pairV, CX, PAIR_Y, 0, pairA, ST_PAIR);
    M.commit('pcsa');

    // ---- camera: CAM.FRONT; pull back only when the frame is narrower than the layout
    setPose(ctx.camera, CAM.FRONT);
    const need = FIT_HALF_W / (Math.tan((ctx.camera.fov * Math.PI) / 360) * ctx.viewport.aspect);
    if (need > CAM.FRONT.pos[2]) { ctx.camera.position.z = need; ctx.camera.updateMatrixWorld(); }
  },

  dispose(ctx) {
    disposeTree(ctx.shared.root);
    ctx.scene.remove(ctx.shared.root);
  },
};
