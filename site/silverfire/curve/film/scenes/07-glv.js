// Chapter 7, "Endomorphism" (66-77 s).
//
// What it shows, and what is computed:
//   phi(x, y) = (beta*x, y) acts on the 66 points of E(F_79): every point moves along its own row
//   to beta*x mod 79. Each occupied row holds exactly three points (math.toyPoints() grouped by y),
//   and phi permutes them in a 3-cycle; after three applications every point is home (beta^3 = 1).
//   The arcs are the edges x -> beta*x of those cycles, bowed up when they run right and down when
//   they run left, so each row's cycle reads as one closed loop.
//   Then G and phi(G): the walk of chapter 5 (math.toyMultiples() 1..LAMBDA) drawn faintly all at
//   once, and phi's single sideways step. Last, a real 256-bit scalar (consts.DEMO_SCALAR) divides
//   into |k1| and |k2| of math.glvSplit256, each in 128 cells, aligned by place value; the toy
//   split of consts.TOY.split appears as a mono label beside the lattice.
//
// Hand-off in:  CAM.FRONT, stage.toyPoints('grid') default.
// Hand-off out: CAM.FRONT, stage.toyPoints('grid') and stage.basePoints() default. Bars gone.
import { FatLine, GlowPoints, seg, smooth, smoother, window4, lerp, mixPose, setPose, disposeTree } from '../core/kit.js';
import * as math from '../core/math.js';
import { CAM, TOY, DEMO_SCALAR, GRID_CELL, gridToWorld } from '../core/constants.js';
import { toyPoints as buildToyPoints, basePoints as buildBasePoints } from '../core/stage.js';
import { palette, colors } from '../core/palette.js';

const ARC_S = 33;
const CAPTION_Y = -2.1;                // rows below this world y sit behind the caption: their arcs stay faint                      // samples per cycle arc
const BOW = 0.05, BOW_C = 0.03, BOW_MAX = 0.22;
// phi applied three times (local seconds); the first one draws the arcs.
const PHI_T = [[1.0, 1.85], [2.05, 2.9], [3.1, 3.95]];
const PUSH = Object.freeze({ pos: [-0.6, -0.4, 12.6], look: [-0.6, -0.4, 0], up: [0, 1, 0], fov: 34 });

// Bars: real-size scalar, 256 cells; halves of 128 cells aligned by place value (low bits right).
const BAR_N = 256, HALF_N = 128;
const BAR_X0 = -5.2, BAR_X1 = 5.2, CELL = (BAR_X1 - BAR_X0) / BAR_N;
const BAR_Y = 3.45, BAR_DY = 0.25, BAR_H = 0.11, CELL_GAP = 0.18;   // CELL_GAP: fraction of a cell left dark
const BAR_XM = BAR_X0 + HALF_N * CELL;

const ST_PHI = Object.freeze({ cls: 'mono', anchor: 'l', dx: 0, color: palette.violet });
const ST_BETA = Object.freeze({ cls: 'mono', anchor: 'l', dx: 0, color: palette.textDim });
const ST_G = Object.freeze({ cls: 'mono', anchor: 'b', dy: -14, color: palette.teal });
const ST_PG = Object.freeze({ cls: 'mono', anchor: 'b', dy: -14, color: palette.violet });
const ST_K = Object.freeze({ cls: 'mono', anchor: 'r', dx: -12, color: palette.silver });
const ST_K1 = Object.freeze({ cls: 'mono', anchor: 'r', dx: -12, color: palette.teal });
const ST_K2 = Object.freeze({ cls: 'mono', anchor: 'r', dx: -12, color: palette.violet });
const ST_TOY = Object.freeze({ cls: 'mono', anchor: 'l', dx: 0, color: palette.silver });

const BAR_VS = 'attribute vec3 aColor; attribute float aAlpha; varying vec3 vColor; varying float vAlpha;\n' +
  'void main() { vColor = aColor; vAlpha = aAlpha; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }';
const BAR_FS = 'varying vec3 vColor; varying float vAlpha;\n' +
  'void main() { gl_FragColor = vec4(vColor, vAlpha);\n#include <colorspace_fragment>\n}';

const abs = (v) => (v < 0n ? -v : v);
const bitsOf = (v, n) => { const out = new Uint8Array(n); for (let i = 0; i < n; i++) out[n - 1 - i] = Number((v >> BigInt(i)) & 1n); return out; };   // MSB first
const signed = (v, name) => (v < 0 ? ' − ' + (-v === 1 ? '' : -v + '·') + name : ' + ' + (v === 1 ? '' : v + '·') + name);

export default {
  id: 'glv', start: 66, end: 77,
  cueTimes: { phi: [0.6, 5.8], split: [6.2, 10.4] },

  init(ctx) {
    const THREE = ctx.THREE;
    const S = (ctx.shared = {});
    const g = (S.root = new THREE.Group());
    ctx.scene.add(g);
    const v = new THREE.Vector3();

    // ---- the lattice points and phi on them
    const pts = math.toyPoints(), n = pts.length;
    S.n = n;
    S.pts = buildToyPoints('grid');
    S.next = new Int32Array(n);                                   // index of phi(P)
    for (let i = 0; i < n; i++) S.next[i] = math.toyIndex(math.toyPhi(pts[i]));
    S.gRow = new Uint8Array(n);
    for (let i = 0; i < n; i++) S.gRow[i] = pts[i][1] === TOY.G[1] ? 1 : 0;
    S.home = new Float32Array(n * 2);
    for (let i = 0; i < n; i++) { gridToWorld(pts[i][0], pts[i][1], v); S.home[i * 2] = v.x; S.home[i * 2 + 1] = v.y; }

    // One arc per edge P -> phi(P). Samples and cumulative arc length, so a point rides its arc
    // at the same arc-length fraction the line is drawn to.
    S.arcXY = new Float32Array(n * ARC_S * 2);
    S.arcU = new Float32Array(n * ARC_S);
    S.arcs = [];
    const buf = new Float32Array(ARC_S * 3);
    for (let i = 0; i < n; i++) {
      const j = S.next[i], xa = S.home[i * 2], xb = S.home[j * 2], y = S.home[i * 2 + 1];
      const span = xb - xa, h = Math.sign(span) * Math.min(BOW * Math.abs(span) + BOW_C, BOW_MAX);
      let len = 0;
      for (let s = 0; s < ARC_S; s++) {
        const f = s / (ARC_S - 1), x = lerp(xa, xb, f), yy = y + h * Math.sin(Math.PI * f);
        const o = (i * ARC_S + s);
        if (s > 0) len += Math.hypot(x - S.arcXY[(o - 1) * 2], yy - S.arcXY[(o - 1) * 2 + 1]);
        S.arcXY[o * 2] = x; S.arcXY[o * 2 + 1] = yy; S.arcU[o] = len;
        buf[s * 3] = x; buf[s * 3 + 1] = yy; buf[s * 3 + 2] = 0;
      }
      for (let s = 0; s < ARC_S; s++) S.arcU[i * ARC_S + s] /= len;
      const line = new FatLine(ARC_S, { color: palette.violet, width: 1.4, opacity: 0, soft: 0.8 });
      line.setPoints(buf);
      S.arcs.push(line);
      g.add(line);
    }

    // ---- G, phi(G), and the walk of chapter 5 from G to LAMBDA*G
    const mult = math.toyMultiples(), L = math.LAMBDA;
    S.hops = [];
    for (let k = 1; k < L; k++) {
      const a = mult[k], b = mult[k + 1], pa = new THREE.Vector3(), pb = new THREE.Vector3();
      gridToWorld(a[0], a[1], pa); gridToWorld(b[0], b[1], pb);
      const line = new FatLine(2, { color: palette.sky, width: 1.2, opacity: 0, soft: 0.8 });
      line.setSegment(pa.x, pa.y, 0, pb.x, pb.y, 0);
      S.hops.push(line); g.add(line);
    }
    S.gi = math.toyIndex(TOY.G);
    S.pgi = S.next[S.gi];
    if (S.pgi !== math.toyIndex(mult[L])) throw new Error('scene 07: phi(G) is not LAMBDA*G');
    S.step = new FatLine(ARC_S, { color: palette.violet, width: 2.4, opacity: 0, soft: 0.6 });
    for (let s = 0; s < ARC_S; s++) { const o = S.gi * ARC_S + s; buf[s * 3] = S.arcXY[o * 2]; buf[s * 3 + 1] = S.arcXY[o * 2 + 1]; buf[s * 3 + 2] = 0; }
    S.step.setPoints(buf);
    S.marks = new GlowPoints(3, { size: 26 });                 // 0: G, 1: phi(G), 2: the head of phi's step
    S.marks.setColor(0, colors.teal); S.marks.setColor(1, colors.violet); S.marks.setColor(2, colors.violet);
    S.marks.setSize(2, 18);
    S.marks.setPos(0, S.home[S.gi * 2], S.home[S.gi * 2 + 1], 0);
    S.marks.setPos(1, S.home[S.pgi * 2], S.home[S.pgi * 2 + 1], 0);
    S.marks.commit();

    // ---- the bars
    const split = math.glvSplit256(DEMO_SCALAR);
    S.bitsK = bitsOf(DEMO_SCALAR, BAR_N);
    S.bitsK1 = bitsOf(abs(split.k1), HALF_N);
    S.bitsK2 = bitsOf(abs(split.k2), HALF_N);
    const cells = BAR_N + 2 * HALF_N;
    const bg = new THREE.BufferGeometry();
    bg.setAttribute('position', new THREE.BufferAttribute(new Float32Array(cells * 4 * 3), 3));
    bg.setAttribute('aColor', new THREE.BufferAttribute(new Float32Array(cells * 4 * 3), 3));
    bg.setAttribute('aAlpha', new THREE.BufferAttribute(new Float32Array(cells * 4), 1));
    const idx = new Uint16Array(cells * 6);
    for (let c = 0; c < cells; c++) idx.set([c * 4, c * 4 + 1, c * 4 + 2, c * 4 + 2, c * 4 + 1, c * 4 + 3], c * 6);
    bg.setIndex(new THREE.BufferAttribute(idx, 1));
    const col = bg.attributes.aColor.array;
    for (let c = 0; c < cells; c++) {
      const cc = c < BAR_N ? colors.silver : c < BAR_N + HALF_N ? colors.teal : colors.violet;
      for (let k = 0; k < 4; k++) { col[(c * 4 + k) * 3] = cc.r; col[(c * 4 + k) * 3 + 1] = cc.g; col[(c * 4 + k) * 3 + 2] = cc.b; }
    }
    S.bars = new THREE.Mesh(bg, new THREE.ShaderMaterial({
      vertexShader: BAR_VS, fragmentShader: BAR_FS, transparent: true, depthWrite: false, depthTest: false,
      blending: THREE.AdditiveBlending, side: THREE.DoubleSide,
    }));
    S.bars.frustumCulled = false;
    S.frame = [0, 1, 2].map((k) => new FatLine(5, { color: k === 0 ? palette.silver : k === 1 ? palette.teal : palette.violet, width: 1.2, opacity: 0, soft: 0.8 }));
    S.rect = new Float32Array(15);

    // ---- hand-off out
    S.base = buildBasePoints();

    g.add(S.step, S.bars, ...S.frame, S.pts, S.marks, S.base);

    // ---- label texts, built once
    S.txtPhi = ['φ', 'φ²', 'φ³ = 1'];
    S.txtBeta = 'β = ' + math.BETA;
    S.txtG = 'G';
    S.txtPG = 'φ(G) = ' + L + '·G';
    const sp = TOY.split;
    if (math.mod(sp[0] + sp[1] * L, math.N) !== TOY.u1) throw new Error('scene 07: toy split');
    S.txtToy = TOY.u1 + ' = ' + sp[0] + signed(sp[1], 'λ') + ' (mod ' + math.N + ')';
    S.toyY = S.home[S.gi * 2 + 1];
    S.toyX = gridToWorld(math.P - 1, 0, v).x + 0.42;
  },

  update(ctx, t) {
    const S = ctx.shared, n = S.n;

    // ---- phi, three times. Each point rides the arc that starts where it is.
    const k0 = smoother(seg(t, PHI_T[0][0], PHI_T[0][1]));
    const k1 = smoother(seg(t, PHI_T[1][0], PHI_T[1][1]));
    const k2 = smoother(seg(t, PHI_T[2][0], PHI_T[2][1]));
    const app = t < PHI_T[0][1] ? 0 : t < PHI_T[1][1] ? 1 : 2;
    const f = app === 0 ? k0 : app === 1 ? k1 : k2;
    for (let i = 0; i < n; i++) {
      let e = i;
      for (let a = 0; a < app; a++) e = S.next[e];
      // find f on the arc's arc-length table
      const base = e * ARC_S;
      let s = 1;
      while (s < ARC_S - 1 && S.arcU[base + s] < f) s++;
      const u0 = S.arcU[base + s - 1], u1 = S.arcU[base + s], w = u1 > u0 ? (f - u0) / (u1 - u0) : 0;
      const o0 = (base + s - 1) * 2, o1 = (base + s) * 2;
      S.pts.setPos(i, lerp(S.arcXY[o0], S.arcXY[o1], w), lerp(S.arcXY[o0 + 1], S.arcXY[o1 + 1], w), 0);
    }
    S.pts.commit('p');
    const arcsOn = window4(t, PHI_T[0][0], PHI_T[0][0] + 0.25, PHI_T[2][1], PHI_T[2][1] + 0.55);
    for (let i = 0; i < n; i++) {
      S.arcs[i].draw(0, k0);
      S.arcs[i].opacity = (S.gRow[i] ? 0.85 : S.home[i * 2 + 1] < CAPTION_Y ? 0.07 : 0.2) * arcsOn;
    }
    const phiLbl = window4(t, PHI_T[0][0], PHI_T[0][0] + 0.3, PHI_T[2][1] + 0.3, PHI_T[2][1] + 0.8);
    const lx = S.toyX, ly = 2.95;
    ctx.labels.put('phi', S.txtPhi[t < PHI_T[1][0] ? 0 : t < PHI_T[2][0] ? 1 : 2], lx, ly, 0, phiLbl, ST_PHI);
    ctx.labels.put('beta', S.txtBeta, lx, ly - 0.32, 0, phiLbl, ST_BETA);

    // ---- G and phi(G): lambda hops of the walk, or one sideways step
    const gBeat = window4(t, 4.0, 4.45, 5.75, 6.3);
    const hops = smooth(seg(t, 4.3, 4.95));
    const hopsOut = 1 - smooth(seg(t, 5.55, 6.1));
    for (let k = 0; k < S.hops.length; k++) { S.hops[k].draw(0, hops); S.hops[k].opacity = 0.18 * hopsOut * (hops > 0 ? 1 : 0); }
    const stepK = smoother(seg(t, 4.95, 5.55));
    S.step.draw(0, stepK);
    S.step.opacity = 0.95 * gBeat * (stepK > 0 ? 1 : 0);
    S.marks.setAlpha(0, gBeat);
    S.marks.setAlpha(1, gBeat * smooth(seg(t, 5.4, 5.6)));
    // the head rides the step at the drawn fraction
    const base = S.gi * ARC_S;
    let s = 1;
    while (s < ARC_S - 1 && S.arcU[base + s] < stepK) s++;
    const u0 = S.arcU[base + s - 1], u1 = S.arcU[base + s], w = u1 > u0 ? (stepK - u0) / (u1 - u0) : 0;
    S.marks.setPos(2, lerp(S.arcXY[(base + s - 1) * 2], S.arcXY[(base + s) * 2], w), lerp(S.arcXY[(base + s - 1) * 2 + 1], S.arcXY[(base + s) * 2 + 1], w), 0);
    S.marks.setAlpha(2, gBeat * window4(t, 4.9, 5.0, 5.5, 5.65));
    S.marks.commit('pa');
    ctx.labels.put('g', S.txtG, S.home[S.gi * 2], S.home[S.gi * 2 + 1], 0, gBeat, ST_G);
    ctx.labels.put('pg', S.txtPG, S.home[S.pgi * 2], S.home[S.pgi * 2 + 1], 0, gBeat * smooth(seg(t, 5.45, 5.75)), ST_PG);

    // ---- the lattice recedes behind each construction and is back at full strength for the hand-off
    const dimG = window4(t, 4.0, 4.45, 5.75, 6.3), dimS = window4(t, 6.0, 6.5, 9.7, 10.4);
    S.pts.opacity = 1 - 0.62 * Math.max(dimG, dimS);

    // ---- split: k (256 cells) divides into |k1| and |k2| (128 cells each, low bits aligned)
    const barIn = seg(t, 6.3, 7.2);                         // left-to-right sweep
    const split = smoother(seg(t, 7.5, 8.6));
    const resolve = seg(t, 8.0, 9.0);                       // bits resolve from the low end
    const barsOut = 1 - smooth(seg(t, 9.75, 10.35));
    const posA = S.bars.geometry.attributes.position.array, alA = S.bars.geometry.attributes.aAlpha.array;
    const y2 = BAR_Y - BAR_DY * split;
    for (let c = 0; c < BAR_N + 2 * HALF_N; c++) {
      let col, y, a;
      if (c < BAR_N) {
        col = c; y = BAR_Y;
        const sweep = smooth((barIn - (c / BAR_N) * 0.8) * 5);
        const keep = 1 - smooth(seg(split, 0.0, 0.6));
        const cede = c < HALF_N ? 1 : 1 - smooth((resolve * 1.3 - (BAR_N - 1 - c) / HALF_N * 0.3) * 3);
        a = sweep * (c < HALF_N ? keep : cede) * (S.bitsK[c] ? 0.6 : 0.1);
      } else {
        const h = c < BAR_N + HALF_N ? 0 : 1, j = c - BAR_N - h * HALF_N;
        col = HALF_N + j; y = h === 0 ? BAR_Y : y2;
        const show = smooth((resolve * 1.3 - (HALF_N - 1 - j) / HALF_N * 0.3) * 3);
        const bit = h === 0 ? S.bitsK1[j] : S.bitsK2[j];
        a = show * (bit ? 0.7 : 0.1);
        if (h === 1) a = Math.max(a, (S.bitsK[col] ? 0.45 : 0.07) * smooth(seg(split, 0, 0.25)) * (1 - show));
      }
      a *= barsOut;
      const x0 = BAR_X0 + col * CELL + CELL * CELL_GAP * 0.5, x1 = x0 + CELL * (1 - CELL_GAP);
      const o = c * 12;
      posA[o] = x0; posA[o + 1] = y - BAR_H * 0.5; posA[o + 2] = 0;
      posA[o + 3] = x0; posA[o + 4] = y + BAR_H * 0.5; posA[o + 5] = 0;
      posA[o + 6] = x1; posA[o + 7] = y - BAR_H * 0.5; posA[o + 8] = 0;
      posA[o + 9] = x1; posA[o + 10] = y + BAR_H * 0.5; posA[o + 11] = 0;
      alA[c * 4] = alA[c * 4 + 1] = alA[c * 4 + 2] = alA[c * 4 + 3] = a;
    }
    S.bars.geometry.attributes.position.needsUpdate = true;
    S.bars.geometry.attributes.aAlpha.needsUpdate = true;
    S.bars.visible = t > 6.25 && t < 10.4;
    // outlines: k's left end retracts to the middle as it becomes k1; k2's outline slides down
    const pad = 0.035, frameK = smooth(seg(t, 6.3, 7.2)) * barsOut;
    setRect(S.rect, lerp(BAR_X0, BAR_XM, smoother(seg(split, 0, 0.7))) - pad, BAR_X1 + pad, BAR_Y - BAR_H * 0.5 - pad, BAR_Y + BAR_H * 0.5 + pad);
    S.frame[0].setPoints(S.rect);
    S.frame[0].draw(0, smooth(seg(t, 6.3, 7.2)));
    S.frame[0].opacity = 0.35 * frameK * (1 - smooth(seg(resolve, 0.2, 0.9)));
    S.frame[1].setPoints(S.rect);
    S.frame[1].opacity = 0.4 * smooth(seg(resolve, 0.2, 0.9)) * barsOut;
    setRect(S.rect, BAR_XM - pad, BAR_X1 + pad, y2 - BAR_H * 0.5 - pad, y2 + BAR_H * 0.5 + pad);
    S.frame[2].setPoints(S.rect);
    S.frame[2].opacity = 0.4 * smooth(seg(split, 0.1, 0.6)) * barsOut;
    const kLbl = smooth(seg(t, 6.6, 7.2)) * (1 - smooth(seg(t, 7.5, 7.9)));
    ctx.labels.put('k', 'k', BAR_X0 - pad, BAR_Y, 0, kLbl, ST_K);
    const hLbl = smooth(seg(t, 8.3, 8.9)) * barsOut;
    ctx.labels.put('k1', 'k₁', BAR_XM - pad, BAR_Y, 0, hLbl, ST_K1);
    ctx.labels.put('k2', 'k₂', BAR_XM - pad, y2, 0, hLbl, ST_K2);

    // ---- the same split at toy size, beside the toy points; the bases come in for the hand-off
    ctx.labels.put('toy', S.txtToy, S.toyX, S.toyY, 0, window4(t, 8.7, 9.2, 9.8, 10.35), ST_TOY);
    S.base.opacity = smooth(seg(t, 8.7, 9.6));

    // ---- camera: a slight push toward the G row while G and phi(G) are on, home by 6.8 s
    if (ctx.reducedMotion) setPose(ctx.camera, CAM.FRONT);
    else mixPose(ctx.camera, CAM.FRONT, PUSH, window4(t, 3.7, 5.0, 5.7, 6.8));
  },

  dispose(ctx) {
    disposeTree(ctx.shared.root);
    ctx.scene.remove(ctx.shared.root);
  },
};

function setRect(r, x0, x1, y0, y1) {
  r[0] = x0; r[1] = y0; r[2] = 0; r[3] = x1; r[4] = y0; r[5] = 0; r[6] = x1; r[7] = y1; r[8] = 0;
  r[9] = x0; r[10] = y1; r[11] = 0; r[12] = x0; r[13] = y0; r[14] = 0;
}
