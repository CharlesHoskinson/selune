// Chapter 4, "Group law" (32-44 s).
//
// What it shows, and what is computed:
//   Chord: the line through P and Q (consts.LAW) meets the curve a third time; its mirror image is
//   P + Q. Tangent: Q slides toward P by arc length on the shared curve sample (math.realAtArc);
//   math.realLine is evaluated on every frame, so the third point and the sum move continuously,
//   and when Q reaches P the chord is the tangent and the sum is 2P. Identity: Q jumps to -P; the
//   line through P and -P is vertical (realLine reports vertical: true) and meets nothing more.
//   Every drawn line is the real line y = m x + c, clipped to the frame.
//
// Hand-off in (from chapter 3): CAM.FRONT, axes and curve default, stage.lawBeads() default.
// Hand-off out (to chapter 5):  CAM.FRONT, axes and curve default. Nothing else.
import { FatLine, GlowPoints, seg, smooth, smoother, window4, lerp, mixPose, setPose, disposeTree } from '../core/kit.js';
import { realLine, realAtArc } from '../core/math.js';
import { CAM, LAW, curveToWorld, CURVE_SCALE, CURVE_X0 } from '../core/constants.js';
import { axes as buildAxes, curve as buildCurve, curveSample, lawBeads } from '../core/stage.js';
import { palette, colors } from '../core/palette.js';

const PUSH = Object.freeze({ pos: [0, 0, 12.2], look: [0, 0, 0], up: [0, 1, 0], fov: 34 });
const XB = 7.8, YB = 4.6;           // clip box in world units, just outside the widest frame
const DASH_LEN = 0.16;              // world length of one dash period

const TXT_P = 'P', TXT_Q = 'Q', TXT_SUM = 'P + Q', TXT_2P = '2P', TXT_NEG = '−P', TXT_O = 'O';
const ST_PT = Object.freeze({ cls: 'serif', anchor: 'b', dy: -16, color: palette.text });
const ST_NEG = Object.freeze({ cls: 'serif', anchor: 'l', dx: 18, color: palette.text });
const ST_SUM = Object.freeze({ cls: 'serif', anchor: 'l', dx: 14, dy: -16, color: palette.text });
const ST_O = Object.freeze({ cls: 'serif', anchor: 't', dy: 12, color: palette.sky });

// Signed arc length of a point on the upper branch of the shared sample (found once, in init).
function arcOf(sample, x) {
  for (let i = sample.half; i < sample.count - 1; i++) {
    const x0 = sample.xy[i * 2], x1 = sample.xy[i * 2 + 2];
    if (x >= x0 && x <= x1) return lerp(sample.s[i], sample.s[i + 1], (x - x0) / (x1 - x0));
  }
  return sample.sMax;
}

// Clip the curve-unit line y = m x + c to the world box; writes the two ends into out[0..5].
function clipLine(m, c, out) {
  // world: X = (x - X0) S, Y = y S  ->  Y = m X + (m X0 + c) S
  const cw = (m * CURVE_X0 + c) * CURVE_SCALE;
  let x0 = -XB, x1 = XB;
  if (Math.abs(m) > 1e-6) {
    const xa = (-YB - cw) / m, xb = (YB - cw) / m;
    x0 = Math.max(x0, Math.min(xa, xb)); x1 = Math.min(x1, Math.max(xa, xb));
  }
  out[0] = x0; out[1] = m * x0 + cw; out[2] = 0;
  out[3] = x1; out[4] = m * x1 + cw; out[5] = 0;
  return out;
}

export default {
  id: 'group-law', start: 32, end: 44,

  init(ctx) {
    const S = (ctx.shared = {});
    const g = (S.root = new ctx.THREE.Group());
    ctx.scene.add(g);

    S.axes = buildAxes();
    S.curve = buildCurve();
    S.beads = lawBeads();                                            // 0: P, 1: Q (later -P)
    S.chord = new FatLine(2, { color: palette.sky, width: 1.8, opacity: 0, soft: 0.8 });
    S.drop = new FatLine(2, { color: palette.sky, width: 1.5, opacity: 0, soft: 0.8, dash: 10 });
    S.vert = new FatLine(2, { color: palette.sky, width: 1.8, opacity: 0, soft: 0.8 });
    S.marks = new GlowPoints(2, { color: palette.silver, size: 18 });  // 0: third point, 1: the sum
    S.marks.setColor(1, colors.text);
    g.add(S.axes, S.curve, S.chord, S.drop, S.vert, S.marks, S.beads);

    S.sample = curveSample();
    S.uP = arcOf(S.sample, LAW.P.x);
    S.uQ = arcOf(S.sample, LAW.Q.x);
    S.q = { x: 0, y: 0 };
    S.w = { x: 0, y: 0, z: 0 };
    S.ends = new Float32Array(6);
  },

  update(ctx, t) {
    const S = ctx.shared, w = S.w;

    // ---- beats (local seconds; captions: chord 0.6-4.4, tangent 4.8-8.4, identity 8.8-11.6)
    const lineOn = smoother(seg(t, 0.9, 2.3));                       // the chord draws on from P
    const thirdOn = smooth(seg(t, 2.0, 2.5));
    const dropOn = smoother(seg(t, 2.6, 3.4));
    const sumOn = smooth(seg(t, 3.2, 3.7));
    const slide = smoother(seg(t, 5.0, 7.6));                        // Q travels to P by arc length
    const merged = t >= 7.6;
    const lawOut = 1 - smooth(seg(t, 8.0, 8.7));                     // chord / tangent construction fades
    const negOn = smooth(seg(t, 8.8, 9.3));                          // Q reappears as -P
    const vertOn = smoother(seg(t, 9.4, 10.6));
    const oOn = smooth(seg(t, 10.3, 10.8));
    const allOut = 1 - smooth(seg(t, 10.9, 11.7));

    // ---- Q: on its parked point, sliding along the curve, then -P
    const P = LAW.P, q = S.q;
    if (slide <= 0) { q.x = LAW.Q.x; q.y = LAW.Q.y; }
    else if (slide >= 1) { q.x = P.x; q.y = P.y; }
    else realAtArc(S.sample, lerp(S.uQ, S.uP, slide), q);

    curveToWorld(P.x, P.y, w); const px = w.x, py = w.y;
    S.beads.setPos(0, px, py, 0);
    S.beads.setAlpha(0, allOut);
    let qx, qy, qAlpha;
    if (t < 8.75) {
      curveToWorld(q.x, q.y, w); qx = w.x; qy = w.y;
      qAlpha = 1 - smooth(seg(t, 7.2, 7.6));                         // Q merges into P
    } else {
      qx = px; qy = -py; qAlpha = negOn * allOut;
    }
    S.beads.setPos(1, qx, qy, 0);
    S.beads.setAlpha(1, qAlpha);
    S.beads.setSize(1, t < 8.75 ? 26 : 26 * lerp(0.6, 1, negOn));
    S.beads.commit('pas');

    // ---- the chord (then the tangent), recomputed from P and Q on every frame
    const L = realLine(P, q);
    const ends = clipLine(L.m, L.c, S.ends);
    S.chord.setPoints(ends, 2);
    const span = ends[3] - ends[0], fP = span > 0 ? (px - ends[0]) / span : 0.5;
    S.chord.draw(fP * (1 - lineOn), fP + (1 - fP) * lineOn);         // from P outward, both ways
    S.chord.opacity = 0.75 * smooth(seg(t, 0.9, 1.1)) * lawOut;

    curveToWorld(L.third.x, L.third.y, w); const tx = w.x, ty = w.y;
    curveToWorld(L.sum.x, L.sum.y, w); const sx = w.x, sy = w.y;
    // The third point appears once the drawing front has passed it (thirdOn is timed after lineOn).
    const thirdA = thirdOn * lawOut;
    S.marks.setPos(0, tx, ty, 0); S.marks.setAlpha(0, 0.9 * thirdA);
    S.marks.setPos(1, sx, sy, 0); S.marks.setAlpha(1, sumOn * lawOut);
    S.marks.setSize(1, lerp(14, 26, sumOn));
    S.marks.commit('pas');

    // dashed drop from the third point to its mirror image
    S.drop.setSegment(tx, ty, 0, sx, sy, 0);
    S.drop.u.uDash.value = Math.max(1, Math.abs(ty - sy) / DASH_LEN);
    S.drop.draw(0, dropOn);
    S.drop.opacity = 0.6 * smooth(seg(t, 2.6, 2.75)) * lawOut;

    // ---- the vertical line through P and -P: drawn from between them out of the frame both ways
    S.vert.setSegment(px, -YB, 0, px, YB, 0);
    S.vert.draw(0.5 - 0.5 * vertOn, 0.5 + 0.5 * vertOn);
    S.vert.opacity = 0.75 * smooth(seg(t, 9.4, 9.6)) * allOut;

    S.axes.opacity = 0.22;
    S.curve.opacity = 1;

    // ---- camera: a slight push during chord and tangent, home well before the hand-off
    const push = ctx.reducedMotion ? 0 : window4(t, 0.8, 4.4, 6.4, 9.0);
    mixPose(ctx.camera, CAM.FRONT, PUSH, push);

    // ---- labels: names only
    const named = smooth(seg(t, 0.2, 0.8));
    ctx.labels.put('p', TXT_P, px, py, 0, named * allOut, ST_PT);
    if (t < 8.75) ctx.labels.put('q', TXT_Q, qx, qy, 0, named * (1 - smooth(seg(t, 6.6, 7.2))), ST_PT);
    else ctx.labels.put('neg', TXT_NEG, qx, qy, 0, negOn * allOut, ST_NEG);
    ctx.labels.put('sum', merged ? TXT_2P : TXT_SUM, sx, sy, 0,
      sumOn * lawOut * (1 - window4(t, 7.3, 7.5, 7.6, 7.8)), ST_SUM);
    const top = CAM.FRONT.pos[2] * Math.tan(CAM.FRONT.fov * Math.PI / 360);
    ctx.labels.put('o', TXT_O, px, top, 0, oOn * allOut, ST_O);
  },

  dispose(ctx) {
    disposeTree(ctx.shared.root);
    ctx.scene.remove(ctx.shared.root);
  },
};
