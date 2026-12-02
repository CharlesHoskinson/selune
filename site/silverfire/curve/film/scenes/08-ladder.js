// Chapter 8, "Ladder" (77-89 s).
//
// What it shows, and what is computed:
//   Signed windows: the GLV halves of two real 256-bit scalars (consts.DEMO_SCALAR, DEMO_SCALAR_2,
//   split by math.glvSplit256) rewritten by math.wnafBig at the shipped widths (8 for G and phi(G),
//   5 for Q and phi(Q)). Each non-zero digit is a tick above (positive) or below (negative) the
//   strip, longer for a larger digit; a zero is a dim dot. One cursor sweeps all four strips from
//   the most significant end.
//   Below, the toy ladder of consts.TOY.verify.run.steps plays on the lattice (window 2 at toy size;
//   the toy halves are three bits long): a doubling hops the accumulator; a digit draws a line from
//   its base point (dashed for a negative digit) and the accumulator hops again.
//   Before the sweep, the Q table at the shipped width (Q, 3Q, ..., 15Q in Jacobian form) is
//   normalised by Montgomery's trick: prefix products of Z forward, one math.finv, unwind back.
//   The r check: the result triple (X : Y : Z) and X = r * Z^2 (mod 79) from the data
//   (math.xMatchesR must return 'matches'), then R lights.
//
// Hand-off in:  CAM.FRONT, stage.toyPoints('grid') and stage.basePoints(), both default.
// Hand-off out: CAM.FRONT, stage.toyPoints('grid') at opacity 0.35, stage.resultMark() default.
import { FatLine, GlowPoints, seg, smooth, smoother, window4, lerp, setPose, disposeTree } from '../core/kit.js';
import * as math from '../core/math.js';
import { CAM, TOY, DEMO_SCALAR, DEMO_SCALAR_2, gridToWorld } from '../core/constants.js';
import { toyPoints, basePoints, resultMark } from '../core/stage.js';
import { palette } from '../core/palette.js';

// ---- layout (world units at CAM.FRONT)
const STRIP_Y = [3.42, 2.84, 2.26, 1.68];          // G, phi(G), Q, phi(Q)
const X_MSB = -5.5, X_LSB = 5.5;                   // most significant digit on the left
const TICK_MIN = 0.05, TICK_MAX = 0.22;
const LAT_SC = 0.6, LAT_PX = 2.2, LAT_PY = -3.75;  // the lattice withdraws below the strips, clear of the caption
const COL_X = 4.45, COL_Y0 = -3.05, COL_DY = 0.3;  // the Q table column
const TAB_N = 1 << (5 - 2);                        // odd multiples of Q at the shipped width 5

// ---- beats (local seconds)
const T_SHRINK0 = 0.5, T_SHRINK1 = 1.9;
const T_STRIP0 = 0.8, T_STRIP1 = 2.2, T_STRIP_STAGGER = 0.2;
const T_TAB_IN = 4.45, T_FWD0 = 4.7, T_FWD1 = 5.2, T_FLASH = 5.3, T_BACK0 = 5.4, T_BACK1 = 5.9;
const T_TAB_OUT0 = 6.0, T_TAB_OUT1 = 6.6;
const T_SW0 = 5.85, T_SW1 = 8.45;                    // the ladder: cursor sweep and toy steps
const T_OUT0 = 8.5, T_OUT1 = 9.1;                  // strips and bases leave
const T_GROW0 = 8.6, T_GROW1 = 9.8;                // the lattice returns to its hand-off place
const T_TRIPLE = 9.4, T_EQ1 = 9.75, T_EQ2 = 10.1, T_EQ3 = 10.45, T_R0 = 10.5, T_R1 = 11.0, T_LBL_OUT0 = 11.35, T_LBL_OUT1 = 11.85;

const KEY_S = ['s0', 's1', 's2', 's3'], KEY_W = ['w0', 'w1', 'w2', 'w3'], KEY_B = ['b0', 'b1', 'b2', 'b3'];
const tw = (w) => 'w = ' + w;

// ---- the real-size strips
function buildStrips() {
  const a = math.glvSplit256(DEMO_SCALAR), b = math.glvSplit256(DEMO_SCALAR_2);
  const halves = [a.k1, a.k2, b.k1, b.k2], widths = [8, 8, 5, 5];   // as shipped: fast_secp256k1.mbt wnaf_encode_u256(abs1, 8, ...) for G and phi(G)
  return halves.map((k, n) => ({ w: widths[n], digits: math.wnafBig(k, widths[n]) }));
}

// ---- Montgomery batch inversion of the Q table at the shipped width (2^(5-2) = 8 odd multiples)
function buildTable() {
  const Q = TOY.Q, twoQ = math.toyAdd(Q, Q), ent = [];
  let j = math.toJac(Q);
  for (let k = 0; k < TAB_N; k++) { ent.push(j); j = math.jacAddMixed(j, twoQ); }
  const pre = []; let c = 1;
  for (let k = 0; k < TAB_N; k++) { c = math.fmul(c, ent[k][2]); pre.push(c); }
  const inv = math.finv(c); let acc = inv;
  const zinv = new Array(TAB_N);
  for (let k = (TAB_N - 1); k > 0; k--) { zinv[k] = math.fmul(acc, pre[k - 1]); acc = math.fmul(acc, ent[k][2]); }
  zinv[0] = acc;
  for (let k = 0; k < TAB_N; k++) {                     // the unwound inverses normalise every entry
    const zi = zinv[k], zi2 = math.fmul(zi, zi);
    const aff = [math.fmul(ent[k][0], zi2), math.fmul(ent[k][1], math.fmul(zi2, zi))];
    if (math.fmul(zi, ent[k][2]) !== 1 || !math.toyEq(aff, math.toyMul(2 * k + 1, Q))) throw new Error('ladder: batch inversion');
  }
  return { prod: c, inv };
}

export default {
  id: 'ladder', start: 77, end: 89,

  init(ctx) {
    const THREE = ctx.THREE;
    const S = (ctx.shared = {});
    const root = (S.root = new THREE.Group());
    ctx.scene.add(root);
    const v = new THREE.Vector3();
    const stripCol = [palette.teal, palette.violet, palette.sky, palette.violet];

    // ---- strips
    S.strips = buildStrips();
    S.ncol = 128;
    for (const s of S.strips) S.ncol = Math.max(S.ncol, s.digits.length);
    S.dx = (X_LSB - X_MSB) / (S.ncol - 1);
    let nDots = 0;
    for (const s of S.strips) nDots += s.digits.length;
    S.dots = new GlowPoints(nDots, { size: 4.5, alpha: 0 });
    S.dotStrip = new Uint8Array(nDots); S.dotF = new Float32Array(nDots); S.dotZero = new Uint8Array(nDots);
    S.ticks = []; S.tickStrip = []; S.tickF = [];
    let di = 0;
    for (let n = 0; n < 4; n++) {
      const s = S.strips[n], c = new THREE.Color(stripCol[n]), dmax = (1 << (s.w - 1)) - 1;
      for (let i = 0; i < s.digits.length; i++) {
        const x = X_LSB - i * S.dx, d = s.digits[i], f = (S.ncol - 1 - i) / (S.ncol - 1);
        S.dots.setPos(di, x, STRIP_Y[n], 0); S.dots.setColor(di, c);
        S.dotStrip[di] = n; S.dotF[di] = f; S.dotZero[di] = d === 0 ? 1 : 0; di++;
        if (d === 0) continue;
        const len = TICK_MIN + (TICK_MAX - TICK_MIN) * (Math.abs(d) - 1) / (dmax - 1);
        const t = new FatLine(2, { color: stripCol[n], width: 2.0, opacity: 0, soft: 0.6 });
        t.setSegment(x, STRIP_Y[n], 0, x, STRIP_Y[n] + Math.sign(d) * len, 0);
        S.ticks.push(t); S.tickStrip.push(n); S.tickF.push(f);
        root.add(t);
      }
    }
    S.dots.commit();
    S.cursor = new FatLine(2, { color: palette.sky, width: 1.4, opacity: 0, soft: 0.8 });
    S.cursor.setSegment(0, STRIP_Y[0] + 0.36, 0, 0, STRIP_Y[3] - 0.36, 0);
    root.add(S.dots, S.cursor);
    S.txtStrip = ['G', 'φ(G)', 'Q', 'φ(Q)'];
    S.txtW = S.strips.map((s) => tw(s.w));
    S.stStrip = stripCol.map((c) => Object.freeze({ cls: 'mono', anchor: 'r', dx: -12, color: c }));
    S.stW = Object.freeze({ cls: 'mono', anchor: 'l', dx: 12, color: palette.textDim });

    // ---- the Q table and its one inversion
    const tab = buildTable();
    S.colPts = new GlowPoints(TAB_N, { color: palette.sky, size: 14, alpha: 0 });
    const colBuf = new Float32Array(TAB_N * 3), colRev = new Float32Array(TAB_N * 3);
    for (let k = 0; k < TAB_N; k++) {
      const y = COL_Y0 + k * COL_DY;
      S.colPts.setPos(k, COL_X, y, 0);
      colBuf[k * 3] = COL_X; colBuf[k * 3 + 1] = y;
      colRev[((TAB_N - 1) - k) * 3] = COL_X; colRev[((TAB_N - 1) - k) * 3 + 1] = y;
    }
    S.colPts.commit();
    S.fwd = new FatLine(TAB_N, { color: palette.sky, width: 1.6, opacity: 0, soft: 0.7 }).setPoints(colBuf);
    S.back = new FatLine(TAB_N, { color: palette.sky, width: 1.6, opacity: 0, soft: 0.7 }).setPoints(colRev);
    S.fwd.u.uHead.value = 1; S.back.u.uHead.value = 1;
    S.flash = new GlowPoints(1, { color: palette.amber, size: 44, alpha: 0 });
    S.flash.setPos(0, COL_X, COL_Y0 + (TAB_N - 1) * COL_DY, 0); S.flash.commit();
    root.add(S.fwd, S.back, S.colPts, S.flash);
    S.txtTop = (2 * TAB_N - 1) + 'Q';                 // the last odd multiple in the table
    S.txtProd = '∏ Z = ' + tab.prod;
    S.txtInv = '(∏ Z)⁻¹ = ' + tab.inv;
    S.stColL = Object.freeze({ cls: 'mono', anchor: 'r', dx: -14, color: palette.sky });
    S.stProd = Object.freeze({ cls: 'mono', anchor: 'l', dx: 16, color: palette.textDim });
    S.stInv = Object.freeze({ cls: 'mono', anchor: 'l', dx: 16, color: palette.amber });

    // ---- the lattice group: hand-off objects plus the toy ladder, scaled as one
    const lat = (S.lat = new THREE.Group());
    root.add(lat);
    S.pts = toyPoints('grid'); S.bases = basePoints(); S.rmark = resultMark();
    S.rmark.opacity = 0;
    const baseAff = [TOY.G, math.toyPhi(TOY.G), TOY.Q, math.toyPhi(TOY.Q)];
    S.baseXY = new Float32Array(8);
    for (let n = 0; n < 4; n++) { gridToWorld(baseAff[n][0], baseAff[n][1], v); S.baseXY[n * 2] = v.x; S.baseXY[n * 2 + 1] = v.y; }

    const steps = TOY.verify.run.steps, ns = steps.length;
    const slot0 = 0.12, slot = (T_SW1 - T_SW0 - slot0) / (ns - 1);
    S.ns = ns;
    S.st0 = new Float32Array(ns); S.st1 = new Float32Array(ns); S.stHop = new Float32Array(ns);
    S.from = new Float32Array(ns * 2); S.to = new Float32Array(ns * 2); S.has = new Uint8Array(ns);
    S.hops = []; S.joins = [];
    let t = T_SW0, px = NaN, py = NaN, first = -1;
    for (let s = 0; s < ns; s++) {
      const st = steps[s], dur = s === 0 ? slot0 : slot;
      S.st0[s] = t; S.st1[s] = t + dur; S.stHop[s] = st.op === 'add' ? t + 0.45 * dur : t + 0.1 * dur;
      t += dur;
      let hop = null, join = null;
      if (st.affine !== null) {
        gridToWorld(st.affine[0], st.affine[1], v);
        const nx = v.x, ny = v.y;
        if (first < 0) { first = s; px = nx; py = ny; }
        S.from[s * 2] = px; S.from[s * 2 + 1] = py; S.to[s * 2] = nx; S.to[s * 2 + 1] = ny; S.has[s] = 1;
        if (s !== first) {
          hop = new FatLine(2, { color: palette.sky, width: 1.5, opacity: 0, soft: 0.7 }).setSegment(px, py, 0, nx, ny, 0);
          if (st.op === 'add') {
            const bx = S.baseXY[st.term * 2], by = S.baseXY[st.term * 2 + 1], L = Math.hypot(px - bx, py - by);
            join = new FatLine(2, { color: stripCol[st.term], width: 1.6, opacity: 0, soft: 0.7, dash: st.digit < 0 ? Math.max(4, Math.round(L / 0.1)) : 0 })
              .setSegment(bx, by, 0, px, py, 0);
          }
        }
        px = nx; py = ny;
      }
      S.hops.push(hop); S.joins.push(join);
      if (join) lat.add(join);
      if (hop) lat.add(hop);
    }
    S.first = first;
    S.acc = new GlowPoints(1, { color: palette.text, size: 20, alpha: 0 });
    lat.add(S.pts, S.bases, S.acc, S.rmark);
    S.stBase = stripCol.map((c) => Object.freeze({ cls: 'mono', anchor: 'b', dy: -14, color: c }));

    // ---- the r check, from the data
    const J = TOY.verify.run.result, X = J[0], Y = J[1], Z = J[2], r = TOY.r;
    const z2 = math.fmul(Z, Z), rz2 = math.fmul(r, z2);
    S.match = math.xMatchesR(J, r) === 'matches' && rz2 === X;
    S.txtTriple = '(' + X + ' : ' + Y + ' : ' + Z + ')';
    S.txtEq1 = 'X = r · Z²  (mod ' + math.P + ')';
    S.txtEq2 = X + ' = ' + r + ' · ' + Z + '²';
    S.txtEq3 = X + ' = ' + rz2;
    S.txtR = 'R';
    gridToWorld(TOY.verify.R[0], TOY.verify.R[1], v); S.rx = v.x; S.ry = v.y;
    S.stTriple = Object.freeze({ cls: 'mono', anchor: 'l', dx: 20, dy: 0, color: palette.text });
    S.stEq = Object.freeze({ cls: 'mono', anchor: 'l', color: palette.silver });
    S.stEqOk = Object.freeze({ cls: 'mono', anchor: 'l', color: palette.teal });
    S.stR = Object.freeze({ cls: 'mono', anchor: 'b', dy: -18, color: palette.silver });
  },

  update(ctx, t) {
    const S = ctx.shared, rm = ctx.reducedMotion, L = ctx.labels;
    setPose(ctx.camera, CAM.FRONT);

    // ---- the lattice withdraws below the strips, and returns for the r check
    const k = smoother(seg(t, T_SHRINK0, T_SHRINK1)) * (1 - smoother(seg(t, T_GROW0, T_GROW1)));
    const sc = lerp(1, LAT_SC, k), ox = LAT_PX * (1 - sc), oy = LAT_PY * (1 - sc);
    S.lat.scale.set(sc, sc, 1); S.lat.position.set(ox, oy, 0);
    S.pts.opacity = 1 - 0.55 * smooth(seg(t, T_SHRINK0, T_SHRINK1)) - 0.1 * smooth(seg(t, T_GROW0, T_GROW1));
    const baseOut = 1 - smooth(seg(t, T_OUT0, T_OUT1));
    S.bases.opacity = baseOut;

    // ---- strips: drawn on from the most significant end, then swept by one cursor
    const out = 1 - smooth(seg(t, T_OUT0, T_OUT1));
    const cur = smoother(seg(t, T_SW0, T_SW1));
    const curOn = window4(t, T_SW0 - 0.35, T_SW0, T_SW1, T_SW1 + 0.35) * out;
    const curCol = cur * (S.ncol - 1);
    S.cursor.position.x = lerp(X_MSB, X_LSB, cur);
    S.cursor.opacity = 0.55 * curOn;
    for (let i = 0; i < S.dots.count; i++) {
      const n = S.dotStrip[i], r = smoother(seg(t, T_STRIP0 + n * T_STRIP_STAGGER, T_STRIP1 + n * T_STRIP_STAGGER));
      const a = smooth((r * 1.08 - S.dotF[i]) / 0.08);
      const g = rm ? 0 : curOn * Math.max(0, 1 - Math.abs(curCol - S.dotF[i] * (S.ncol - 1)) / 3);
      S.dots.setAlpha(i, a * out * (S.dotZero[i] ? 0.3 + 0.4 * g : 0.5));
    }
    S.dots.commit('a');
    for (let j = 0; j < S.ticks.length; j++) {
      const n = S.tickStrip[j], f = S.tickF[j];
      const r = smoother(seg(t, T_STRIP0 + n * T_STRIP_STAGGER, T_STRIP1 + n * T_STRIP_STAGGER));
      const a = smooth((r * 1.08 - f) / 0.08);
      const g = rm ? 0 : curOn * Math.max(0, 1 - Math.abs(curCol - f * (S.ncol - 1)) / 3);
      S.ticks[j].draw(0, a);
      S.ticks[j].opacity = (0.7 + 0.3 * g) * Math.min(1, a * 4) * out;
      S.ticks[j].width = 2.0 + 1.0 * g;
    }
    for (let n = 0; n < 4; n++) {
      const show = smooth(seg(t, T_STRIP0 + n * T_STRIP_STAGGER, T_STRIP0 + 0.5 + n * T_STRIP_STAGGER)) * out;
      L.put(KEY_S[n], S.txtStrip[n], X_MSB, STRIP_Y[n], 0, show, S.stStrip[n]);
      L.put(KEY_W[n], S.txtW[n], X_LSB + 0.12, STRIP_Y[n], 0, show * 0.8, S.stW);
    }

    // ---- the Q table: prefix products forward, one inversion, unwind back
    const tabOn = window4(t, T_TAB_IN, T_FWD0, T_TAB_OUT0, T_TAB_OUT1);
    const fwd = smoother(seg(t, T_FWD0, T_FWD1)), back = smoother(seg(t, T_BACK0, T_BACK1));
    for (let kk = 0; kk < TAB_N; kk++) {
      const passed = smooth((back - ((TAB_N - 1) - kk) / (TAB_N - 1)) / 0.12 + 1);
      S.colPts.setAlpha(kk, tabOn * (0.5 + 0.5 * passed));
    }
    S.colPts.commit('a');
    S.fwd.draw(0, fwd); S.fwd.opacity = 0.65 * smooth(seg(t, T_FWD0, T_FWD0 + 0.1)) * (1 - smooth(seg(t, T_BACK0, T_BACK1)));
    S.back.draw(0, back); S.back.opacity = 0.65 * smooth(seg(t, T_BACK0, T_BACK0 + 0.1)) * (1 - smooth(seg(t, T_BACK1 + 0.05, T_TAB_OUT1)));
    S.fwd.u.uHead.value = 1 - fwd * fwd; S.back.u.uHead.value = 1 - back * back;
    const fl = window4(t, T_FLASH - 0.12, T_FLASH, T_FLASH + 0.08, T_FLASH + 0.4);
    S.flash.setAlpha(0, fl); S.flash.opacity = fl; S.flash.commit('a');
    L.put('q1', 'Q', COL_X, COL_Y0, 0, tabOn, S.stColL);
    L.put('q15', S.txtTop, COL_X, COL_Y0 + (TAB_N - 1) * COL_DY, 0, tabOn, S.stColL);
    L.put('prod', S.txtProd, COL_X, COL_Y0 + (TAB_N - 1) * COL_DY, 0, window4(t, T_FWD1 - 0.2, T_FWD1, T_FLASH - 0.15, T_FLASH) * tabOn, S.stProd);
    L.put('inv', S.txtInv, COL_X, COL_Y0 + (TAB_N - 1) * COL_DY, 0, smooth(seg(t, T_FLASH, T_FLASH + 0.2)) * tabOn, S.stInv);

    // ---- the toy ladder on the lattice
    let ax = 0, ay = 0, seen = 0;
    for (let s = 0; s < S.ns; s++) {
      if (!S.has[s] || t < S.st0[s]) continue;
      const h = smoother(seg(t, S.stHop[s], S.st1[s]));
      ax = lerp(S.from[s * 2], S.to[s * 2], h); ay = lerp(S.from[s * 2 + 1], S.to[s * 2 + 1], h); seen = 1;
      const hop = S.hops[s], join = S.joins[s];
      if (hop) { hop.draw(0, h); hop.opacity = 0.6 * Math.min(1, h * 5) * (1 - smooth(seg(t, S.st1[s] + 0.1, S.st1[s] + 0.7))); }
      if (join) {
        const jd = smoother(seg(t, S.st0[s], S.stHop[s]));
        join.draw(0, jd); join.opacity = 0.75 * Math.min(1, jd * 5) * (1 - smooth(seg(t, S.st1[s], S.st1[s] + 0.45)));
      }
    }
    for (let s = 0; s < S.ns; s++) if (t < S.st0[s]) { if (S.hops[s]) S.hops[s].opacity = 0; if (S.joins[s]) S.joins[s].opacity = 0; }
    if (!seen) { ax = S.to[S.first * 2]; ay = S.to[S.first * 2 + 1]; }
    const accA = smooth(seg(t, S.st0[S.first], S.st1[S.first])) * (1 - smooth(seg(t, T_R0, T_R1)));
    S.acc.setPos(0, ax, ay, 0); S.acc.setAlpha(0, 1); S.acc.commit('pa'); S.acc.opacity = accA;
    const baseLbl = window4(t, T_TAB_IN, T_SW0 - 0.3, T_OUT0, T_OUT1);
    for (let n = 0; n < 4; n++) {
      L.put(KEY_B[n], S.txtStrip[n], ox + sc * S.baseXY[n * 2], oy + sc * S.baseXY[n * 2 + 1], 0, baseLbl, S.stBase[n]);
    }

    // ---- the r check: the triple stays a triple, X is compared with r * Z^2
    const lblOut = 1 - smooth(seg(t, T_LBL_OUT0, T_LBL_OUT1));
    const wx = ox + sc * S.rx, wy = oy + sc * S.ry;
    L.put('triple', S.txtTriple, wx, wy, 0, smooth(seg(t, T_TRIPLE, T_TRIPLE + 0.4)) * (1 - smooth(seg(t, T_R0, T_R1))), S.stTriple);
    const ok = S.match ? smooth(seg(t, T_EQ3, T_EQ3 + 0.3)) : 0;
    L.put('eq1', S.txtEq1, 3.75, 0.62, 0, smooth(seg(t, T_EQ1, T_EQ1 + 0.4)) * lblOut, S.stEq);
    L.put('eq2', S.txtEq2, 3.75, 0.2, 0, smooth(seg(t, T_EQ2, T_EQ2 + 0.4)) * lblOut, S.stEq);
    L.put('eq3', S.txtEq3, 3.75, -0.22, 0, ok * lblOut, S.stEqOk);
    const rOn = S.match ? smooth(seg(t, T_R0, T_R1)) : 0;
    S.rmark.opacity = rOn;
    L.put('R', S.txtR, wx, wy, 0, rOn * lblOut, S.stR);
  },

  dispose(ctx) {
    disposeTree(ctx.shared.root);
    ctx.scene.remove(ctx.shared.root);
  },
};
