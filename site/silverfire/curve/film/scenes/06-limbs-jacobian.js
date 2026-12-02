// Chapter 6, "Representation" (55-66 s).
//
// What it shows, and what is computed:
//   Limbs. The x coordinate of the secp256k1 generator, as its 256 real bits, parts into the
//   nine 29-bit limbs of math.limbs29 (the top limb holds 24), each in a 64-bit word. The square
//   x(G)^2 runs as a 9 x 9 schoolbook product: the 17 column sums are computed here (BigInt, once)
//   and their bits rise into the headroom; the level drawn in column i is the bound
//   58 + log2(min(i + 1, 17 - i)) bits against 64. One carry pass then reduces every column,
//   low to high, to 29 bits (the carry out of the top column needs an 18th word).
//   Jacobian. The torus unrolls (constants.rollToWorld run backwards: b to 0, then a to 0) into
//   the lattice, the slice Z = 1. Slices for other Z stack above it; slice Z = l holds the
//   representatives (l^2 x, l^3 y, l) of every point. G is shown on each slice. An accumulator
//   starts at G and doubles with math.jacDbl; each triple sits on the slice of its own Z, and the
//   stack is ordered by visit, so it never returns to Z = 1. One math.jacToAffine drops it there.
//
// Hand-off in (from chapter 5): CAM.TORUS, stage.toyPoints('torus'), stage.torusWire(), defaults.
// Hand-off out (to chapter 7):  CAM.FRONT, stage.toyPoints('grid') at its default look.
import * as THREE from '../../../../mars-3d/vendor/three.module.min.js';
import { FatLine, GlowPoints, seg, smooth, smoother, window4, lerp, mixPose, setPose, disposeTree, clamp01 } from '../core/kit.js';
import { P, G, SECP, limbs29, toJac, jacDbl, jacToAffine, toyPoints as toyList, toyIndex, fmul, fpow } from '../core/math.js';
import { CAM, rollToWorld, gridToWorld, GRID_HALF } from '../core/constants.js';
import { toyPoints as buildToyPoints, torusWire as buildTorusWire } from '../core/stage.js';
import { palette, colors } from '../core/palette.js';

// ---- limbs layout (world units, on the plane z = LZ)
const LZ = 1.5;
const COLS = 18;                     // 17 product columns and the word the last carry lands in
const LIMBS = 9, LIMB_BITS = 29, WORD = 64;
const H = 3.4, CELL = H / WORD, YB = -0.55;
const SP = 0.5, HALFW = 0.17;        // column spacing, half width of a word outline
const SW = 0.033, YS = 1.25, GAP = 0.16;   // strip cell spacing, strip height, gap between parted groups
const CELL_S = 0.026, CELL_W = 0.038;      // cell square size in the strip and in a word
const SHIFT = (COLS / 2 - LIMBS / 2) * SP; // the nine words slide right to make room for the product
// Pose for the limbs: frontal, close.
const CAM_LIMB = Object.freeze({ pos: [0, 0.6, LZ + 10.5], look: [0, 0.6, LZ], up: [0, 1, 0], fov: 34 });
// Oblique view of the stacked slices.
const CAM_OBL = Object.freeze({ pos: [3.6, -14.2, 10.6], look: [-1.5, -1.2, 0.5], up: [0, 0, 1], fov: 34 });

// ---- Jacobian layout
const DOUBLINGS = 4;
const SLICES = DOUBLINGS + 1;        // Z = 1, then the Z of each doubling, in the order visited
const HS = 0.62;                     // height between slices
const SQ = (GRID_HALF + 0.5) * 0.088 + 0.0;  // half side of a slice frame (gridToWorld of -0.5 .. 78.5)

// ---- beats (local seconds)
const T = Object.freeze({
  cam1: [0.1, 1.4], fall: [0.1, 1.2, 4.3, 4.95],
  strip: 0.55, part: [1.35, 1.75], settle: [1.7, 2.45], outline: [2.1, 2.6], line29: [2.3, 2.7],
  ext: [2.65, 3.05], extLine: [2.75, 3.2], rise: [3.05, 3.75], carry: [3.85, 4.4], limbsOut: [4.5, 4.95],
  cam2: [4.5, 6.0], unb: [4.8, 5.55], una: [5.45, 6.15], wireOut: [5.7, 6.2],
  slices: [6.0, 6.5], scatter: [6.2, 6.7], reps: [6.45, 7.15], repsOut: [7.3, 7.6],
  acc0: 7.4, hop0: 7.55, hopDt: 0.34, hopLen: 0.28, proj: [8.95, 9.4], accOut: [9.6, 10.0],
  cam3: [9.2, 10.4], stackOut: [9.35, 9.85], dim: [6.3, 6.8, 9.5, 10.2],
});

const colX9 = (c) => (LIMBS / 2 - 0.5 - c) * SP;          // limb word c in the nine-word layout
const colX18 = (c) => (COLS / 2 - 0.5 - c) * SP;          // column c in the eighteen-column layout
const colX = (c, sh) => (c < LIMBS ? colX9(c) + sh * SHIFT : colX18(c));
const occ = (c) => (c < LIMBS - 1 ? LIMB_BITS : 256 - LIMB_BITS * (LIMBS - 1));   // 29, top limb 24

const ST_NAME = Object.freeze({ cls: 'serif', anchor: 'r', dx: -14, color: palette.teal });
const ST_LEVEL = Object.freeze({ cls: 'mono', anchor: 'l', dx: 12, color: palette.sky });
const ST_SLICE = Object.freeze({ cls: 'mono', anchor: 'l', dx: 12, color: palette.sky });
const ST_REP = Object.freeze({ cls: 'mono', anchor: 'l', dx: 14, dy: -10, color: palette.silver });
const ST_ACC = Object.freeze({ cls: 'mono', anchor: 'l', dx: 16, dy: -12, color: palette.text });
const ST_PROJ = Object.freeze({ cls: 'mono', anchor: 'l', dx: 16, dy: -12, color: palette.amber });

export default {
  id: 'limbs-jacobian', start: 55, end: 66,

  init(ctx) {
    const S = (ctx.shared = {});
    const g = (S.root = new THREE.Group());
    ctx.scene.add(g);
    const v = new THREE.Vector3();

    // ---- hand-off objects
    S.pts = buildToyPoints('torus');
    S.wire = buildTorusWire();
    S.list = toyList();
    g.add(S.wire, S.pts);

    // ---- limb data, all computed here once
    const limbs = limbs29(SECP.gx).map(BigInt);
    S.xBit = new Uint8Array(COLS * WORD);       // x(G) in nine limbs
    S.sBit = new Uint8Array(COLS * WORD);       // the 17 column sums of x(G)^2, before carrying
    S.cBit = new Uint8Array(COLS * WORD);       // after the one carry pass
    for (let c = 0; c < LIMBS; c++) for (let b = 0; b < WORD; b++) S.xBit[c * WORD + b] = Number((limbs[c] >> BigInt(b)) & 1n);
    const sums = [];
    for (let i = 0; i < 2 * LIMBS - 1; i++) {
      let s = 0n;
      for (let j = 0; j < LIMBS; j++) { const k = i - j; if (k >= 0 && k < LIMBS) s += limbs[j] * limbs[k]; }
      sums.push(s);
    }
    sums.push(0n);
    let carry = 0n;
    const mask = (1n << BigInt(LIMB_BITS)) - 1n;
    for (let c = 0; c < COLS; c++) {
      const val = sums[c] + carry, low = val & mask; carry = val >> BigInt(LIMB_BITS);
      for (let b = 0; b < WORD; b++) {
        S.sBit[c * WORD + b] = Number((sums[c] >> BigInt(b)) & 1n);
        S.cBit[c * WORD + b] = Number((low >> BigInt(b)) & 1n);
      }
    }
    if (carry !== 0n) throw new Error('scene 06: carry out of the last word');
    // The headroom bound of each product column: min(i + 1, 17 - i) terms, each below 2^58.
    S.bound = new Float32Array(COLS);
    for (let i = 0; i < 2 * LIMBS - 1; i++) S.bound[i] = 2 * LIMB_BITS + Math.log2(Math.min(i + 1, 2 * LIMBS - 1 - i));

    // ---- limb drawing
    const n = COLS * WORD;
    S.cells = new THREE.InstancedMesh(new THREE.PlaneGeometry(1, 1),
      new THREE.MeshBasicMaterial({ color: 0xffffff, transparent: true, depthWrite: false, depthTest: false, blending: THREE.AdditiveBlending }), n);
    S.cells.frustumCulled = false;
    S.cells.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    S.cells.setColorAt(0, new THREE.Color(0, 0, 0));
    S.cells.instanceColor.setUsage(THREE.DynamicDrawUsage);
    S.outlines = []; S.levels = [];
    for (let c = 0; c < COLS; c++) {
      const o = new FatLine(5, { color: palette.silver, width: 1.2, opacity: 0, soft: 0.8 });
      S.outlines.push(o); g.add(o);
      if (c < 2 * LIMBS - 1) { const l = new FatLine(2, { color: palette.sky, width: 1.8, opacity: 0, soft: 0.7 }); S.levels.push(l); g.add(l); }
    }
    S.line29 = new FatLine(2, { color: palette.sky, width: 1.1, opacity: 0, soft: 0.8, dash: 60 });
    S.cursor = new FatLine(2, { color: palette.sky, width: 1.8, opacity: 0, soft: 0.7 });
    g.add(S.cells, S.line29, S.cursor);
    S.buf5 = new Float32Array(15);
    S.m4 = new THREE.Matrix4(); S.col = new THREE.Color();
    S.cTeal = colors.teal.clone(); S.cSilver = colors.silver.clone();

    // ---- Jacobian data: G, then DOUBLINGS doublings with jacDbl. Slice s holds Z = zs[s].
    S.acc = [toJac(G)];
    for (let i = 0; i < DOUBLINGS; i++) S.acc.push(jacDbl(S.acc[i]));
    S.zs = S.acc.map((j) => j[2]);
    for (let s = 1; s < SLICES; s++) if (S.zs[s] === 1 || S.zs.indexOf(S.zs[s]) !== s) throw new Error('scene 06: slice order');
    S.final = jacToAffine(S.acc[DOUBLINGS]);
    S.finalIndex = toyIndex(S.final);
    if (S.finalIndex < 0) throw new Error('scene 06: projection is not a toy point');

    // slice frames
    S.frames = [];
    for (let s = 0; s < SLICES; s++) {
      const f = new FatLine(5, { color: palette.sky, width: 1.2, opacity: 0, soft: 0.8 });
      const z = s * HS, b = new Float32Array([-SQ, -SQ, z, SQ, -SQ, z, SQ, SQ, z, -SQ, SQ, z, -SQ, -SQ, z]);
      f.setPoints(b); S.frames.push(f); g.add(f);
    }
    // every point on every slice above Z = 1: (l^2 x, l^3 y) at Z = l
    const np = S.list.length;
    S.scatter = new GlowPoints(np * (SLICES - 1), { color: palette.teal, size: 7, alpha: 0 });
    for (let s = 1; s < SLICES; s++) {
      const l = S.zs[s], l2 = fmul(l, l), l3 = fmul(l2, l);
      for (let i = 0; i < np; i++) {
        gridToWorld(fmul(l2, S.list[i][0]), fmul(l3, S.list[i][1]), v);
        S.scatter.setPos((s - 1) * np + i, v.x, v.y, s * HS);
      }
    }
    S.scatter.commit();
    // the representatives of G, one per slice, joined by a thin line
    S.repXYZ = new Float32Array(SLICES * 3); S.repTxt = [];
    for (let s = 0; s < SLICES; s++) {
      const l = S.zs[s], X = fmul(fpow(l, 2), G[0]), Y = fmul(fpow(l, 3), G[1]);
      gridToWorld(X, Y, v); S.repXYZ[s * 3] = v.x; S.repXYZ[s * 3 + 1] = v.y; S.repXYZ[s * 3 + 2] = s * HS;
      S.repTxt.push('(' + X + ' : ' + Y + ' : ' + l + ')');
    }
    S.reps = new GlowPoints(SLICES, { color: palette.silver, size: 16, alpha: 0 });
    for (let s = 0; s < SLICES; s++) S.reps.setPos(s, S.repXYZ[s * 3], S.repXYZ[s * 3 + 1], S.repXYZ[s * 3 + 2]);
    S.reps.commit();
    S.repLine = new FatLine(SLICES, { color: palette.silver, width: 1.2, opacity: 0, soft: 0.8 });
    S.repLine.setPoints(S.repXYZ);
    // the accumulator's path: each triple on the slice of its own Z
    S.accXYZ = new Float32Array(SLICES * 3); S.accTxt = []; S.sliceTxt = []; S.sliceKey = [];
    for (let s = 0; s < SLICES; s++) {
      const j = S.acc[s];
      gridToWorld(j[0], j[1], v); S.accXYZ[s * 3] = v.x; S.accXYZ[s * 3 + 1] = v.y; S.accXYZ[s * 3 + 2] = s * HS;
      S.accTxt.push((s === 0 ? 'G' : (1 << s) + 'G') + ' = (' + j[0] + ' : ' + j[1] + ' : ' + j[2] + ')');
      S.sliceTxt.push('Z = ' + S.zs[s]); S.sliceKey.push('z' + s);
    }
    S.accCum = new Float32Array(SLICES);
    let tot = 0;
    for (let s = 1; s < SLICES; s++) tot += Math.hypot(S.accXYZ[s * 3] - S.accXYZ[s * 3 - 3], S.accXYZ[s * 3 + 1] - S.accXYZ[s * 3 - 2], S.accXYZ[s * 3 + 2] - S.accXYZ[s * 3 - 1]), S.accCum[s] = tot;
    for (let s = 1; s < SLICES; s++) S.accCum[s] /= tot;
    S.accTrail = new FatLine(SLICES, { color: palette.sky, width: 1.5, opacity: 0, soft: 0.7 });
    S.accTrail.setPoints(S.accXYZ);
    S.accMark = new GlowPoints(1, { color: palette.text, size: 22, alpha: 0 });
    gridToWorld(S.final[0], S.final[1], v);
    S.landX = v.x; S.landY = v.y;
    S.drop = new FatLine(2, { color: palette.amber, width: 1.8, opacity: 0, soft: 0.7 });
    S.drop.setSegment(S.accXYZ[DOUBLINGS * 3], S.accXYZ[DOUBLINGS * 3 + 1], S.accXYZ[DOUBLINGS * 3 + 2], S.landX, S.landY, 0);
    S.projTxt = (1 << DOUBLINGS) + 'G = (' + S.final[0] + ', ' + S.final[1] + ')';
    g.add(S.scatter, S.repLine, S.reps, S.accTrail, S.drop, S.accMark);
    S.v = v;
  },

  update(ctx, t) {
    const S = ctx.shared, D = ctx.duration, v = S.v;

    // ================================================================ torus, unrolled
    const fall = window4(t, T.fall[0], T.fall[1], T.fall[2], T.fall[3]);
    const b = 1 - smoother(seg(t, T.unb[0], T.unb[1]));
    const a = 1 - smoother(seg(t, T.una[0], T.una[1]));
    const zBack = -3.5 * fall;
    for (let i = 0; i < S.list.length; i++) {
      rollToWorld(S.list[i][0], S.list[i][1], a, b, v);
      S.pts.setPos(i, v.x, v.y, v.z);
    }
    S.pts.commit('p');
    S.pts.position.z = zBack; S.wire.position.z = zBack;
    S.wire.roll(a, b);
    const dim = window4(t, T.dim[0], T.dim[1], T.dim[2], T.dim[3]);
    S.pts.opacity = (1 - 0.95 * fall) * (1 - 0.45 * dim);
    S.wire.opacity = 0.06 * (1 - fall) * (1 - smooth(seg(t, T.wireOut[0], T.wireOut[1])));

    // ================================================================ limbs
    const limbsOn = t > 0.3 && t < T.limbsOut[1] + 0.05;
    const gL = 1 - smooth(seg(t, T.limbsOut[0], T.limbsOut[1]));
    const part = smoother(seg(t, T.part[0], T.part[1]));
    const sh = smoother(seg(t, T.ext[0], T.ext[1]));
    const outl = smooth(seg(t, T.outline[0], T.outline[1]));
    const ext = smooth(seg(t, T.extLine[0], T.extLine[1]));
    const riseK = smoother(seg(t, T.rise[0], T.rise[1]));
    const sweep = smoother(seg(t, T.carry[0], T.carry[1]));
    const xR = colX18(0) + 0.3, xL = colX18(COLS - 1) - 0.3, xCur = lerp(xR, xL, sweep);
    const cells = S.cells, m4 = S.m4, col = S.col;
    cells.visible = limbsOn;
    if (limbsOn) {
      for (let c = 0; c < COLS; c++) {
        const cx = colX(c, sh), oc = occ(c);
        const colVis = (c < LIMBS ? outl : ext) * gL;
        const carried = smooth((colX18(c) + 0.15 - xCur) / 0.35) * (sweep > 0 ? 1 : 0);
        const rise = riseK * (c < 2 * LIMBS - 1 ? S.bound[c] : LIMB_BITS);
        for (let bb = 0; bb < WORD; bb++) {
          const idx = c * WORD + bb;
          let px = cx, py = YB + (bb + 0.5) * CELL, sz = CELL_W;
          let vt = 0, vs = 0;
          // x(G) state: strip, parted, settled
          let wx = 0;
          if (c < LIMBS && bb < oc) {
            const i = c * LIMB_BITS + bb;                            // bit index in the 256-bit number
            const kg = smoother(seg(t, T.settle[0] + c * 0.035, T.settle[1] - (LIMBS - 1 - c) * 0.035));
            const appear = smooth(seg(t, T.strip + 0.55 * (255 - i) / 255, T.strip + 0.55 * (255 - i) / 255 + 0.22));
            // pivot of the group: its least significant cell, in the parted strip and in the word
            const p0x = (127.5 - c * LIMB_BITS) * SW + (LIMBS / 2 - 0.5 - c) * GAP * part, p0y = YS;
            const p1x = cx, p1y = YB + 0.5 * CELL;
            const th = kg * Math.PI * 0.5, s = lerp(SW, CELL, kg);
            px = lerp(p0x, p1x, kg) - Math.cos(th) * bb * s;
            py = lerp(p0y, p1y, kg) + Math.sin(th) * bb * s;
            sz = lerp(CELL_S, CELL_W, kg);
            wx = appear * gL;
          }
          // the product's bits rise from the bottom of each column and replace x(G)
          const rv = clamp01(rise - bb);
          const ws = rv * (1 - carried) * gL * (c < LIMBS ? 1 : ext);
          const wc = rv * carried * gL * (c < LIMBS ? 1 : ext);
          wx *= 1 - rv;
          if (wx > 0) { if (S.xBit[idx]) vt += 0.95 * wx; else vs += 0.13 * wx; }
          if (ws > 0) { if (S.sBit[idx]) vt += 0.95 * ws; else vs += 0.13 * ws; }
          if (wc > 0 && bb < LIMB_BITS) { if (S.cBit[idx]) vt += 0.95 * wc; else vs += 0.13 * wc; }
          // empty headroom: a trace of the 64 slots
          const occupied = Math.max(c < LIMBS && bb < oc ? 1 - rv : 0, ws, bb < LIMB_BITS ? wc : 0);
          vs += 0.024 * colVis * (1 - Math.min(1, occupied));
          m4.makeScale(sz, sz, 1); m4.setPosition(px, py, LZ);
          cells.setMatrixAt(idx, m4);
          col.setRGB(S.cTeal.r * vt + S.cSilver.r * vs, S.cTeal.g * vt + S.cSilver.g * vs, S.cTeal.b * vt + S.cSilver.b * vs);
          cells.setColorAt(idx, col);
        }
      }
      cells.instanceMatrix.needsUpdate = true; cells.instanceColor.needsUpdate = true;
    }
    // word outlines, the 29-bit line, the headroom levels, the carry cursor
    const top = YB + WORD * CELL, buf = S.buf5;
    for (let c = 0; c < COLS; c++) {
      const cx = colX(c, sh), o = S.outlines[c];
      buf[0] = cx - HALFW; buf[1] = YB; buf[3] = cx + HALFW; buf[4] = YB; buf[6] = cx + HALFW; buf[7] = top;
      buf[9] = cx - HALFW; buf[10] = top; buf[12] = cx - HALFW; buf[13] = YB;
      buf[2] = buf[5] = buf[8] = buf[11] = buf[14] = LZ;
      o.setPoints(buf);
      const k = c < LIMBS ? outl : ext;
      o.draw(0, k); o.opacity = 0.32 * gL * (k > 0 ? 1 : 0);
      if (c < 2 * LIMBS - 1) {
        const y = YB + riseK * S.bound[c] * CELL, l = S.levels[c];
        l.setSegment(cx - HALFW + 0.03, y, LZ, cx + HALFW - 0.03, y, LZ);
        l.opacity = 0.85 * gL * smooth(seg(t, T.rise[0], T.rise[0] + 0.2)) * (1 - smooth((colX18(c) + 0.1 - xCur) / 0.3) * (sweep > 0 ? 1 : 0));
      }
    }
    const y29 = YB + LIMB_BITS * CELL;
    S.line29.setSegment(lerp(colX9(LIMBS - 1), colX18(COLS - 1), sh) - 0.28, y29, LZ, colX(0, sh) + 0.28, y29, LZ);
    S.line29.draw(0, smooth(seg(t, T.line29[0], T.line29[1])));
    S.line29.opacity = 0.45 * gL * (t > T.line29[0] ? 1 : 0);
    S.cursor.setSegment(xCur, YB - 0.12, LZ, xCur, top + 0.12, LZ);
    S.cursor.opacity = 0.75 * window4(t, T.carry[0] - 0.1, T.carry[0] + 0.05, T.carry[1] - 0.05, T.carry[1] + 0.12);

    // labels of the limb beat
    const stripName = window4(t, T.strip + 0.2, T.strip + 0.6, T.part[1], T.settle[1]);
    ctx.labels.put('x', 'x(G)', -128 * SW - (LIMBS / 2) * GAP * part, YS, LZ, stripName, ST_NAME);
    const lvl = smooth(seg(t, T.outline[1] - 0.1, T.outline[1] + 0.25)) * gL;
    const rx = colX(0, sh) + HALFW;
    ctx.labels.put('l29', '29 bits', rx + 0.11, y29, LZ, lvl, ST_LEVEL);
    ctx.labels.put('l64', '64 bits', rx + 0.11, top, LZ, lvl, ST_LEVEL);

    // ================================================================ Jacobian slices
    const stackOut = 1 - smooth(seg(t, T.stackOut[0], T.stackOut[1]));
    for (let s = 0; s < SLICES; s++) {
      const k = smooth(seg(t, T.slices[0] + s * 0.1, T.slices[0] + s * 0.1 + 0.4));
      S.frames[s].draw(0, k);
      S.frames[s].opacity = (s === 0 ? 0.3 : 0.24) * stackOut * (k > 0 ? 1 : 0);
      ctx.labels.put(S.sliceKey[s], S.sliceTxt[s], SQ, -SQ, s * HS, k * stackOut, ST_SLICE);
    }
    S.scatter.opacity = 0.26 * smooth(seg(t, T.scatter[0], T.scatter[1])) * stackOut;
    // one point, many triples
    const repIn = smooth(seg(t, T.reps[0], T.reps[0] + 0.3)), repOut = 1 - smooth(seg(t, T.repsOut[0], T.repsOut[1]));
    for (let s = 0; s < SLICES; s++) S.reps.setAlpha(s, smooth(seg(t, T.reps[0] + s * 0.12, T.reps[0] + s * 0.12 + 0.25)));
    S.reps.commit('a');
    S.reps.opacity = repIn * repOut;
    S.repLine.draw(0, smoother(seg(t, T.reps[0] + 0.1, T.reps[1])));
    S.repLine.opacity = 0.55 * repIn * repOut;
    ctx.labels.put('rep0', S.repTxt[0], S.repXYZ[0], S.repXYZ[1], 0, repIn * repOut, ST_REP);
    ctx.labels.put('repN', S.repTxt[SLICES - 1], S.repXYZ[DOUBLINGS * 3], S.repXYZ[DOUBLINGS * 3 + 1], S.repXYZ[DOUBLINGS * 3 + 2],
      smooth(seg(t, T.reps[1] - 0.2, T.reps[1] + 0.1)) * repOut, ST_REP);

    // the accumulator doubles from slice to slice
    let hop = 0, cur = 0;
    for (let s = 1; s < SLICES; s++) {
      const h0 = T.hop0 + (s - 1) * T.hopDt, kk = smoother(seg(t, h0, h0 + T.hopLen));
      if (kk > 0) { hop = s - 1 + kk; if (kk >= 0.5) cur = s; }
    }
    const hs = Math.min(DOUBLINGS - 1, Math.floor(hop)), hf = hop - hs;
    let ax = lerp(S.accXYZ[hs * 3], S.accXYZ[hs * 3 + 3], hf);
    let ay = lerp(S.accXYZ[hs * 3 + 1], S.accXYZ[hs * 3 + 4], hf);
    let az = lerp(S.accXYZ[hs * 3 + 2], S.accXYZ[hs * 3 + 5], hf);
    const pk = smoother(seg(t, T.proj[0], T.proj[1]));
    ax = lerp(ax, S.landX, pk); ay = lerp(ay, S.landY, pk); az = lerp(az, 0, pk);
    const accIn = smooth(seg(t, T.acc0, T.acc0 + 0.25)), accOut = 1 - smooth(seg(t, T.accOut[0], T.accOut[1]));
    S.accMark.setPos(0, ax, ay, az); S.accMark.setAlpha(0, 1); S.accMark.commit('pa');
    S.accMark.opacity = accIn * accOut;
    S.accTrail.draw(0, lerp(S.accCum[hs], S.accCum[hs + 1], hf));
    S.accTrail.opacity = 0.5 * accIn * stackOut;
    S.drop.draw(0, pk);
    S.drop.opacity = 0.85 * smooth(seg(t, T.proj[0], T.proj[0] + 0.1)) * accOut;
    const accTxtOn = accIn * (1 - smooth(seg(t, T.proj[0], T.proj[0] + 0.25)));
    ctx.labels.put('acc', S.accTxt[cur], ax, ay, az, accTxtOn, ST_ACC);
    ctx.labels.put('proj', S.projTxt, S.landX, S.landY, 0, smooth(seg(t, T.proj[1] - 0.15, T.proj[1] + 0.15)) * accOut, ST_PROJ);

    // ================================================================ camera
    if (t < T.cam2[0]) mixPose(ctx.camera, CAM.TORUS, CAM_LIMB, smoother(seg(t, T.cam1[0], T.cam1[1])));
    else if (t < T.cam3[0]) mixPose(ctx.camera, CAM_LIMB, CAM_OBL, smoother(seg(t, T.cam2[0], T.cam2[1])));
    else if (t < D) mixPose(ctx.camera, CAM_OBL, CAM.FRONT, smoother(seg(t, T.cam3[0], T.cam3[1])));
    else setPose(ctx.camera, CAM.FRONT);
  },

  dispose(ctx) {
    disposeTree(ctx.shared.root);
    ctx.scene.remove(ctx.shared.root);
  },
};
