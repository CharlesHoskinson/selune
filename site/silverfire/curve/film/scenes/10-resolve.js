// Chapter 10, "Resolve" (103-118 s).
//
// What it shows, and what is computed:
//   The real curve y^2 = x^3 + 7 draws itself once more from the vertex outward along both
//   branches (stage.curve(), draw(0.5 - k/2, 0.5 + k/2): the vertex is the middle sample).
//   Behind it the 66 points of E(F_79) hold still on the grid, faint. Beads travel the curve
//   at constant arc-length speed (math.realAtArc), and the chord through two of them is
//   recomputed every frame (math.realLine): the line, its third point and the sum P + Q.
//   After the "Algebra first" caption the curve dims beneath the Silverfire mark
//   (scenes/silverfire-mark.js), which draws itself and holds with "Built with Silverfire";
//   then everything fades but the x axis.
//
// Hand-off in (from chapter 9):  CAM.FRONT, empty frame.
// Hand-off out (to chapter 1):   CAM.FRONT, stage.axes() with x axis 0.22, y axis 0.
import { FatLine, GlowPoints, seg, smooth, smoother, window4, lerp, hash, setPose, mixPose, disposeTree } from '../core/kit.js';
import { realAtArc, realLine } from '../core/math.js';
import { CAM, LAW, CURVE_SMAX, curveToWorld } from '../core/constants.js';
import { axes as buildAxes, curve as buildCurve, curveSample, toyPoints as buildToyPoints } from '../core/stage.js';
import { palette, colors } from '../core/palette.js';
import { makeMark } from './silverfire-mark.js';

const NB = 6;                       // beads on the curve
const SPAN = 2 * CURVE_SMAX;        // arc length of the sampled curve
const SPEED = 0.42;                 // curve units of arc length per second
const T_CHORD = 2.9;                // the chord pair sits at LAW.P and LAW.Q at this local time
const GRID_ALPHA = 0.16;            // the lattice points, faint behind the curve
const BEAD_ALPHA = 0.85;
const MARK_T0 = 4.6, MARK_T1 = 12.6;  // the mark's drawing runs over these local seconds, then holds
const MARK_Y = 0.6, MARK_R = 1.9;   // its centre and bezel radius, world units

const ST_PT = Object.freeze({ cls: 'serif', anchor: 'b', dy: -14, color: palette.text });
const ST_SUM = Object.freeze({ cls: 'serif', anchor: 'l', dx: 16, dy: 2, color: palette.text });
const TXT_P = 'P', TXT_Q = 'Q', TXT_SUM = 'P + Q';

// Signed arc length of the sample point nearest to (x, y): the parking spots of chapter 3.
function arcOf(sample, x, y) {
  let best = 0, bd = Infinity;
  for (let i = 0; i < sample.count; i++) {
    const dx = sample.xy[i * 2] - x, dy = sample.xy[i * 2 + 1] - y, dd = dx * dx + dy * dy;
    if (dd < bd) { bd = dd; best = i; }
  }
  return sample.s[best];
}
const wrapArc = (u) => { let v = (u + CURVE_SMAX) % SPAN; if (v < 0) v += SPAN; return v - CURVE_SMAX; };

export default {
  id: 'resolve', start: 103, end: 118,

  init(ctx) {
    const S = (ctx.shared = {});
    const g = (S.root = new ctx.THREE.Group());
    ctx.scene.add(g);

    S.sample = curveSample();
    S.axes = buildAxes();
    S.curve = buildCurve();
    S.grid = buildToyPoints('grid');
    S.beads = new GlowPoints(NB, { color: palette.teal, size: 18 });
    S.chord = new FatLine(2, { color: palette.sky, width: 1.5, opacity: 0, soft: 0.8 });
    S.tie = new FatLine(2, { color: palette.sky, width: 1.3, opacity: 0, soft: 0.8, dash: 16 });
    S.marks = new GlowPoints(2, { color: palette.silver, size: 22 });   // 0: third point, 1: P + Q
    S.marks.setSize(0, 14); S.marks.setColor(0, colors.sky);
    S.beads.setSize(0, 22); S.beads.setSize(1, 22);                  // the chord pair, a little larger
    g.add(S.grid, S.axes, S.curve, S.chord, S.tie, S.beads, S.marks);

    S.mark = makeMark(ctx, { key: 'mark' });
    S.mark.group.position.set(0, MARK_Y, 0.02);
    S.mark.group.scale.setScalar(MARK_R);
    g.add(S.mark.group);

    // The lattice stays where chapter 6 to 8 left it; keep the caption corner (lower left) quiet.
    S.gridBase = new Float32Array(S.grid.count);
    const pos = S.grid.geometry.attributes.position.array;
    for (let i = 0; i < S.grid.count; i++) {
      const x = pos[i * 3], y = pos[i * 3 + 1];
      S.gridBase[i] = 1 - 0.85 * smooth(seg(-x, 0.5, 1.0)) * smooth(seg(-y, 1.3, 1.8));
    }

    // Bead phases (arc length at local t = 0). Beads 0 and 1 are the chord pair: at T_CHORD
    // they stand on LAW.P and LAW.Q, the points chapter 3 parked and chapter 4 added.
    const sP = arcOf(S.sample, LAW.P.x, LAW.P.y), sQ = arcOf(S.sample, LAW.Q.x, LAW.Q.y);
    S.phase = new Float32Array(NB);
    S.phase[0] = sP - SPEED * T_CHORD;
    S.phase[1] = sQ - SPEED * T_CHORD;
    const gap = SPAN - (sQ - sP);
    for (let i = 2; i < NB; i++) S.phase[i] = S.phase[1] + gap * (i - 1) / (NB - 1) + 0.25 * (hash(i) - 0.5);

    S.bp = [{ x: 0, y: 0 }, { x: 0, y: 0 }];         // the chord pair, curve units
    S.v = new ctx.THREE.Vector3(); S.w = new ctx.THREE.Vector3();
    S.pose = { pos: [0, 0, CAM.FRONT.pos[2]], look: CAM.FRONT.look, up: CAM.FRONT.up, fov: CAM.FRONT.fov };
  },

  update(ctx, t) {
    const S = ctx.shared, v = S.v, w = S.w;

    // ---- beats
    const draw = smoother(seg(t, 0.35, 3.1));                       // the curve grows from the vertex
    const dimTitle = smooth(seg(t, 4.5, 5.4));                       // under the mark: a quarter
    const out = smoother(seg(t, 13.7, 14.7));                          // everything but the x axis goes
    const beadsOn = window4(t, 1.1, 2.0, 4.3, 5.2);
    const chordOn = window4(t, 1.9, 2.3, 3.9, 4.4);

    // ---- axes: both draw on from the origin; the y axis leaves, the x axis is the hand-off
    const ax = smoother(seg(t, 0.0, 1.4));
    S.axes.xAxis.draw(0.5 - 0.5 * ax, 0.5 + 0.5 * ax);
    S.axes.yAxis.draw(0.5 - 0.5 * ax, 0.5 + 0.5 * ax);
    // Under the mark both hairlines step back; the x axis returns to 0.22 for the hand-off.
    const quiet = window4(t, 4.5, 5.3, 13.8, 14.7);
    S.axes.xAxis.opacity = 0.22 * smooth(seg(t, 0.0, 0.6)) * (1 - 0.55 * quiet);
    S.axes.yAxis.opacity = 0.22 * smooth(seg(t, 0.0, 0.6)) * (1 - quiet) * (1 - out);
    S.axes.visible = t > 0;

    // ---- the curve, from the vertex outward along both branches
    S.curve.draw(0.5 - 0.5 * draw, 0.5 + 0.5 * draw);
    S.curve.opacity = (t > 0.35 ? 1 : 0) * lerp(1, 0.16, dimTitle) * lerp(1, 0.55, smooth(seg(t, 10.3, 11.3))) * (1 - out);

    // ---- the 66 lattice points, still and faint
    S.grid.opacity = GRID_ALPHA * smooth(seg(t, 0.6, 2.2)) * lerp(1, 0.5, dimTitle) * (1 - out);
    if (S.grid.visible) { for (let i = 0; i < S.grid.count; i++) S.grid.setAlpha(i, S.gridBase[i]); S.grid.commit('a'); }

    // ---- beads at constant arc-length speed; each shows only where the curve is drawn
    const reach = draw * CURVE_SMAX;
    for (let i = 0; i < NB; i++) {
      const u = wrapArc(S.phase[i] + SPEED * t);
      realAtArc(S.sample, u, v);
      if (i < 2) { S.bp[i].x = v.x; S.bp[i].y = v.y; }
      curveToWorld(v.x, v.y, w);
      S.beads.setPos(i, w.x, w.y, 0);
      const au = Math.abs(u);
      S.beads.setAlpha(i, BEAD_ALPHA * beadsOn * smooth(seg(reach - au, 0, 0.6)) * (1 - smooth(seg(au, 6.4, 7.4))));
    }
    S.beads.commit('pa');

    // ---- the chord through beads 0 and 1, recomputed each frame: third point and P + Q
    const P0 = S.bp[0], Q0 = S.bp[1];
    const L = chordOn > 0.002 ? realLine(P0, Q0) : null;   // computed only while the chord shows
    if (L !== null && !L.vertical) {
      const lo = Math.min(P0.x, Q0.x, L.third.x) - 0.6, hi = Math.max(P0.x, Q0.x, L.third.x) + 0.6;
      curveToWorld(lo, L.m * lo + L.c, v); curveToWorld(hi, L.m * hi + L.c, w);
      // draw from the P end so the line runs through P and Q and on to the third point
      const fromP = L.third.x < P0.x;
      if (fromP) S.chord.setSegment(w.x, w.y, 0, v.x, v.y, 0); else S.chord.setSegment(v.x, v.y, 0, w.x, w.y, 0);
      S.chord.draw(0, smoother(seg(t, 1.9, 2.6)));
      S.chord.opacity = 0.6 * chordOn;
      const tie = smoother(seg(t, 2.6, 3.0));
      curveToWorld(L.third.x, L.third.y, v); curveToWorld(L.sum.x, L.sum.y, w);
      S.tie.setSegment(v.x, v.y, 0, w.x, w.y, 0).draw(0, tie);
      S.tie.opacity = 0.55 * chordOn * smooth(seg(t, 2.55, 2.7));
      S.marks.setPos(0, v.x, v.y, 0); S.marks.setAlpha(0, 0.7 * chordOn * smooth(seg(t, 2.45, 2.65)));
      S.marks.setPos(1, w.x, w.y, 0); S.marks.setAlpha(1, chordOn * smooth(seg(t, 2.9, 3.15)));
      S.marks.commit('pa'); S.marks.opacity = 1;
      const lab = chordOn * smooth(seg(t, 2.0, 2.4));
      curveToWorld(P0.x, P0.y, v); ctx.labels.put('p', TXT_P, v.x, v.y, 0, lab, ST_PT);
      curveToWorld(Q0.x, Q0.y, v); ctx.labels.put('q', TXT_Q, v.x, v.y, 0, lab, ST_PT);
      ctx.labels.put('sum', TXT_SUM, w.x, w.y, 0, chordOn * smooth(seg(t, 3.0, 3.3)), ST_SUM);
    } else {
      S.chord.opacity = 0; S.tie.opacity = 0; S.marks.opacity = 0;
    }

    // ---- the Silverfire mark: draws on after the caption, holds, and leaves with everything else
    S.mark.update(seg(t, MARK_T0, MARK_T1), 1 - out);

    // ---- camera: CAM.FRONT at the hand-off in, a slow pull-back (z 12.2 -> 13), exactly CAM.FRONT from 7.5 s
    if (t <= 0 || ctx.reducedMotion) setPose(ctx.camera, CAM.FRONT);
    else {
      S.pose.pos[2] = lerp(12.2, CAM.FRONT.pos[2], smoother(seg(t, 0, 7.5)));
      setPose(ctx.camera, S.pose);
    }
  },

  dispose(ctx) {
    ctx.shared.mark.dispose();
    disposeTree(ctx.shared.root);
    ctx.scene.remove(ctx.shared.root);
  },
};
