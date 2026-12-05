// Chapter 3, "Curve" (21-32 s).
//
// What it shows, and what is computed:
//   Candidate pairs (x, y) drift in from outside the frame as dim silver points. Every pair is
//   tested with the equalizer itself, y^2 against x^3 + 7, and the size of the difference drives
//   its fade: the pairs that fail fade out before they reach the curve, the pairs that pass land
//   on it and turn teal. About one third of the candidates are exact samples of
//   stage.curveSample(); the rest are those samples pushed off the curve along its normal.
//   The admitted points then travel the curve at constant arc-length speed (math.realAtArc,
//   u linear in t), each tied to its mirror image (x, -y). One bead carries its tangent, slope
//   3x^2 / 2y, which turns vertical as it passes the vertex. At the end two beads slide along the
//   curve (in arc length) to consts.LAW.P and consts.LAW.Q and become stage.lawBeads().
//
// Hand-off in:  CAM.FRONT, stage.axes() and stage.curve() at their default look.
// Hand-off out: CAM.FRONT, axes and curve default, stage.lawBeads() default. Nothing else.
import { FatLine, GlowPoints, seg, smooth, smoother, lerp, hash, mixPose, setPose, disposeTree } from '../core/kit.js';
import { realAtArc } from '../core/math.js';
import { CAM, LAW, CURVE_SCALE, curveToWorld } from '../core/constants.js';
import { axes as buildAxes, curve as buildCurve, curveSample, lawBeads as buildLawBeads } from '../core/stage.js';
import { palette, colors } from '../core/palette.js';

// ---- candidates
const N_ON = 13;                     // pairs that pass (exact samples of the curve)
const N_OFF = 26;                    // pairs that fail (samples displaced along the normal)
const N_CAND = N_ON + N_OFF;
const ARC_STEP = 1.0;                // arc spacing of the admitted points (curve units)
// Offset by a quarter step from the vertex, so each mirror image falls half way between two beads.
const ARC_FIRST = -ARC_STEP / 4 - 6 * ARC_STEP;
const TOL = 0.25;                    // |y^2 - x^3 - 7| / |grad| above which a pair has fully failed

// ---- travel (curve units of arc length per second, and the beat times)
const SPEED = 0.55;
const RAMP = 0.8;                    // the speed eases up to SPEED over RAMP
// Beat times are derived in init from the two captions (ctx.cue), so motion follows the words.
const TANGENT_ARC = -1.25;           // the tangent bead starts below the vertex and climbs through it

const PUSH = Object.freeze({ pos: [0, 0, 11.6], look: [0, 0, 0], up: [0, 1, 0], fov: 34 });

const TXT_XY = '(x, y)', TXT_XNY = '(x, −y)', TXT_SLOPE = 'dy/dx = 3x² / 2y';
const ST_XY = Object.freeze({ cls: 'mono', anchor: 'l', dx: 18, dy: -4, color: palette.teal });
const ST_XNY = Object.freeze({ cls: 'mono', anchor: 'l', dx: 18, dy: 4, color: palette.textDim });
const ST_SLOPE = Object.freeze({ cls: 'mono', anchor: 'r', dx: -18, color: palette.sky });

const _c = { x: 0, y: 0 }, _w = { x: 0, y: 0, z: 0 };

// Distance travelled by an admitted bead at local time t: zero before T_GO, then an eased start
// (the integral of smoothstep over RAMP), then exactly linear in t.
function travel(t, go) {
  const x = seg(t, go, go + RAMP);
  return SPEED * (RAMP * (x * x * x - 0.5 * x * x * x * x) + Math.max(0, t - go - RAMP));
}
// Wrap a signed arc length into the sampled range [-sMax, sMax).
function wrapArc(u, sMax) { const L = 2 * sMax; return u - L * Math.floor((u + sMax) / L); }
// Index of the sample nearest to a curve point (for the arc length of LAW.P and LAW.Q).
function arcOf(sample, x, y) {
  let best = 0, bd = Infinity;
  for (let i = 0; i < sample.count; i++) {
    const dx = sample.xy[i * 2] - x, dy = sample.xy[i * 2 + 1] - y, dd = dx * dx + dy * dy;
    if (dd < bd) { bd = dd; best = i; }
  }
  return sample.s[best];
}

export default {
  id: 'curve', start: 21, end: 32,

  init(ctx) {
    const S = (ctx.shared = {});
    const g = (S.root = new ctx.THREE.Group());
    ctx.scene.add(g);
    const sample = (S.sample = curveSample());
    // ---- beats, from the captions: 'equation' (admission) and 'points' (travel, mirror, tangent, park)
    const eq = ctx.cue('equation'), pt = ctx.cue('points');
    const e1 = eq ? eq.t1 : 5.0, p0 = pt ? pt.t0 : 5.5, p1 = pt ? pt.t1 : 10.4;
    S.arriveBy = e1 - 0.4;                    // every candidate has been tested by then
    S.go = p0 - 0.5;                          // the admitted points start to travel
    S.mirror0 = p0 - 0.2; S.tie0 = p0; S.lab0 = p0 + 0.4; S.lab1 = p0 + 1.9;
    S.tan0 = p0 + 0.7; S.tan1 = p1 - 1.5;     // the tangent bead's beat
    S.out0 = p1 - 2.0;                        // all other beads, mirrors and ties leave
    S.park0 = p1 - 1.8; S.park1 = p1 - 0.2;   // two beads slide (in arc length) to LAW.P and LAW.Q
    S.hand0 = p1 - 0.5; S.hand1 = p1;         // they become stage.lawBeads()
    S.cam1 = p1;                              // camera home
    const sMax = sample.sMax;

    S.axes = buildAxes();
    S.curve = buildCurve();
    S.law = buildLawBeads();
    S.cand = new GlowPoints(N_CAND, { color: palette.silver, size: 16 });
    S.mirror = new GlowPoints(N_ON, { color: palette.teal, size: 15 });
    S.ties = [];
    for (let i = 0; i < N_ON; i++) S.ties.push(new FatLine(2, { color: palette.sky, width: 1.1, opacity: 0, soft: 0.8 }));
    S.tangent = new FatLine(2, { color: palette.sky, width: 1.6, opacity: 0, soft: 0.7 });
    g.add(S.axes, S.curve, ...S.ties, S.tangent, S.cand, S.mirror, S.law);

    // ---- the candidate list, fixed once (kit.hash only)
    S.tx = new Float32Array(N_CAND); S.ty = new Float32Array(N_CAND);     // target, world
    S.sx = new Float32Array(N_CAND); S.sy = new Float32Array(N_CAND);     // start, world
    S.t0 = new Float32Array(N_CAND); S.dur = new Float32Array(N_CAND);
    S.fail = new Float32Array(N_CAND);                                    // 0 = passes, 1 = fails
    S.u0 = new Float32Array(N_ON);                                        // arc length where each passer lands
    let seed = 1, off = 0;
    for (let i = 0; i < N_CAND; i++) {
      const on = i < N_ON;
      let x, y, nx, ny, side;
      for (;;) {
        const u = on ? ARC_FIRST + i * ARC_STEP + 0.12 * (hash(seed * 3.1) - 0.5) : -6.4 + 12.8 * hash(seed * 5.7);
        realAtArc(sample, u, _c);
        // unit normal of the curve: the gradient of y^2 - x^3 - 7, which is (-3x^2, 2y)
        const gx = -3 * _c.x * _c.x, gy = 2 * _c.y, gn = Math.hypot(gx, gy) || 1;
        nx = gx / gn; ny = gy / gn;
        side = hash(seed * 9.3) < 0.5 ? -1 : 1;
        const delta = on ? 0 : side * (0.45 + 0.85 * hash(seed * 11.9));
        x = _c.x + nx * delta; y = _c.y + ny * delta;
        seed++;
        if (on) { S.u0[i] = u; break; }
        curveToWorld(x, y, _w);
        const quiet = _w.x < -2.3 && _w.y < -1.4;                         // the caption sits there
        const res = Math.abs(y * y - (x * x * x + 7));
        const grad = Math.hypot(3 * x * x, 2 * y) || 1;
        if (!quiet && Math.abs(_w.y) < 3.3 && _w.x < 4.2 && res / grad > TOL * 1.2) { off++; break; }
      }
      // The equalizer: y^2 against x^3 + 7. Its normalised difference drives the fade.
      const res = Math.abs(y * y - (x * x * x + 7)) / (Math.hypot(3 * x * x, 2 * y) || 1);
      S.fail[i] = smooth(res / TOL);
      curveToWorld(x, y, _w);
      S.tx[i] = _w.x; S.ty[i] = _w.y;
      // Drift in along the normal from the side the pair is on, from beyond the frame edge.
      let dx = side * nx, dy = side * ny;
      if (dx < -0.2 && dy < -0.2) { dx = 0.25; dy = -1; }                 // never through the caption
      const dn = Math.hypot(dx, dy); dx /= dn; dy /= dn;
      // start just beyond the frame edge (half-frame 7.1 x 4.0 at 16:9), so each pair drifts in
      let D = 0.5;
      while (Math.abs(_w.x + dx * D) < 7.4 && Math.abs(_w.y + dy * D) < 4.2) D += 0.1;
      D += 1.2 * hash(i * 13.7 + 2);
      S.sx[i] = _w.x + dx * D; S.sy[i] = _w.y + dy * D;
      S.dur[i] = 2.4 + 0.3 * hash(i * 4.1 + 9);
      S.t0[i] = 0.15 + (S.arriveBy - S.dur[i] - 0.15) * hash(i * 7.3 + 0.5);
      S.cand.setPos(i, S.sx[i], S.sy[i], 0); S.cand.setAlpha(i, 0);
    }
    S.cand.commit();

    // ---- roles: the tangent bead, the labelled pair, and the two that park
    const nearest = (target, at, skip) => {
      let best = -1, bd = Infinity;
      for (let i = 0; i < N_ON; i++) {
        if (i === skip) continue;
        const d = Math.abs(S.u0[i] + travel(at, S.go) - target);
        if (d < bd) { bd = d; best = i; }
      }
      return best;
    };
    S.uP = arcOf(sample, LAW.P.x, LAW.P.y);
    S.uQ = arcOf(sample, LAW.Q.x, LAW.Q.y);
    S.iTan = nearest(TANGENT_ARC, 0, -1);
    S.iP = nearest(S.uP, S.park0, -1);
    S.iQ = nearest(S.uQ, S.park0, S.iP);
    S.iLab = nearest(4.6, 0, S.iTan);
    S.sMax = sMax;
    S.tealR = colors.teal.r; S.tealG = colors.teal.g; S.tealB = colors.teal.b;
    S.silR = colors.silver.r; S.silG = colors.silver.g; S.silB = colors.silver.b;
  },

  update(ctx, t) {
    const S = ctx.shared, sample = S.sample, sMax = S.sMax;
    S.axes.opacity = 0.22;
    S.curve.opacity = 1; S.curve.draw(0, 1);

    const T_GO = S.go, go = travel(t, T_GO);
    const beadsOut = 1 - smooth(seg(t, S.out0, S.out0 + 1.0));   // every bead but the two that park
    const park = smoother(seg(t, S.park0, S.park1));
    const hand = smooth(seg(t, S.hand0, S.hand1));
    const mirrorIn = smooth(seg(t, S.mirror0, S.mirror0 + 0.8)) * (1 - smooth(seg(t, S.out0 - 0.1, S.out0 + 0.7)));
    const tieIn = smooth(seg(t, S.tie0, S.tie0 + 0.9));          // ties draw on, from the bead to its mirror
    const tieOut = 1 - smooth(seg(t, S.out0 - 0.1, S.out0 + 0.7));

    let tanX = 0, tanY = 0, tanA = 0, labX = 0, labY = 0, labA = 0;
    for (let i = 0; i < N_CAND; i++) {
      // ---- arrival: an eased drift along the normal, then the test
      const p = smoother(seg(t, S.t0[i], S.t0[i] + S.dur[i]));
      const fadeIn = smooth(seg(t, S.t0[i], S.t0[i] + 0.9));
      const fail = S.fail[i];
      const tested = smooth(seg(p, 0.5, 0.88));             // the test acts on the last part of the approach
      const lock = (1 - fail) * smooth(seg(t, S.t0[i] + S.dur[i] - 0.35, S.t0[i] + S.dur[i] + 0.35));
      let x = lerp(S.sx[i], S.tx[i], p), y = lerp(S.sy[i], S.ty[i], p);
      let alpha = fadeIn * lerp(0.7, 1, lock) * (1 - fail * tested);
      let size = lerp(16, 28, lock);
      let cr = lerp(S.silR, S.tealR, lock), cg = lerp(S.silG, S.tealG, lock), cb = lerp(S.silB, S.tealB, lock);

      if (i < N_ON) {
        // ---- travel along the curve at constant arc-length speed, and the mirror image
        const parks = i === S.iP || i === S.iQ;
        let u = S.u0[i] + go;
        let env;
        if (parks) {
          u = lerp(u, i === S.iP ? S.uP : S.uQ, park);       // the slide is in arc length, so it stays on the curve
          env = 1;
        } else {
          u = wrapArc(u, sMax);
          env = (1 - smooth(seg(Math.abs(u), 6.9, 7.8))) * beadsOut;
        }
        if (t > T_GO) {
          realAtArc(sample, u, _c);
          curveToWorld(_c.x, _c.y, _w);
          x = _w.x; y = _w.y;
          alpha *= env;
        }
        if (parks) {
          // becomes a law bead: silver, size 26; then the stage builder's object takes over
          const k = smooth(seg(t, S.park1 - 0.6, S.hand0));
          cr = lerp(cr, S.silR, k); cg = lerp(cg, S.silG, k); cb = lerp(cb, S.silB, k);
          size = lerp(size, 26, k); alpha = lerp(alpha, 1, k) * (1 - hand);
        }
        const ma = 0.55 * mirrorIn * (t > T_GO ? alpha : 0) * (parks ? 1 - park : 1);
        S.mirror.setPos(i, x, -y, 0); S.mirror.setAlpha(i, ma);
        const tie = S.ties[i];
        tie.setSegment(x, y, 0, x, -y, 0).draw(0, tieIn);
        tie.opacity = 0.15 * tieIn * tieOut * (t > T_GO ? alpha : 0) * (parks ? 1 - park : 1);
        if (i === S.iTan) { tanX = _c.x; tanY = _c.y; tanA = alpha; }
        if (i === S.iLab) { labX = x; labY = y; labA = alpha; }
      }
      S.cand.setPos(i, x, y, 0); S.cand.setAlpha(i, alpha); S.cand.setSize(i, size);
      S.cand.setRGB(i, cr, cg, cb);
    }
    S.cand.commit('pcsa'); S.mirror.commit('pa');

    // ---- the tangent, carried by one bead: direction (2y, 3x^2), slope 3x^2 / 2y, vertical at the vertex
    const tanIn = smooth(seg(t, S.tan0, S.tan0 + 0.8)) * (1 - smooth(seg(t, S.tan1, S.tan1 + 0.6)));
    if (tanIn > 0.002) {
      const dx = 2 * tanY, dy = 3 * tanX * tanX, dn = Math.hypot(dx, dy) || 1;
      const h = 1.25 / CURVE_SCALE;                          // half length, curve units
      const ax = tanX - dx / dn * h, ay = tanY - dy / dn * h, bx = tanX + dx / dn * h, by = tanY + dy / dn * h;
      curveToWorld(ax, ay, _w); const wax = _w.x, way = _w.y;
      curveToWorld(bx, by, _w);
      S.tangent.setSegment(wax, way, 0, _w.x, _w.y, 0);
      const k = smooth(seg(t, S.tan0, S.tan0 + 0.8));
      S.tangent.draw(0.5 - 0.5 * k, 0.5 + 0.5 * k);
      curveToWorld(tanX, tanY, _w);
      ctx.labels.put('slope', TXT_SLOPE, _w.x, _w.y, 0, tanIn * tanA * smooth(seg(t, S.tan0 + 0.4, S.tan0 + 1.0)), ST_SLOPE);
    }
    S.tangent.opacity = 0.75 * tanIn * tanA;

    // ---- one pair named, while the mirror is the new idea
    const lab = smooth(seg(t, S.lab0, S.lab0 + 0.6)) * (1 - smooth(seg(t, S.lab1, S.lab1 + 0.5))) * labA;
    ctx.labels.put('xy', TXT_XY, labX, labY, 0, lab, ST_XY);
    ctx.labels.put('xny', TXT_XNY, labX, -labY, 0, lab, ST_XNY);

    // ---- the hand-off object
    S.law.opacity = hand;

    // ---- camera: a slow push in and out, exactly CAM.FRONT outside [0.3, end of 'points']
    if (ctx.reducedMotion) setPose(ctx.camera, CAM.FRONT);
    else {
      const k = seg(t, 0.3, S.cam1);
      mixPose(ctx.camera, CAM.FRONT, PUSH, 0.5 - 0.5 * Math.cos(2 * Math.PI * k));
    }
  },

  dispose(ctx) {
    disposeTree(ctx.shared.root);
    ctx.scene.remove(ctx.shared.root);
  },
};
