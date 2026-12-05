// Chapter 5, "Finite field" (44-55 s).
//
// What it shows, and what is computed:
//   The plane becomes the lattice F_79 x F_79. A test front sweeps it column by column; a site
//   lights teal where math.mapSquare(x, y) === math.mapCubic(x, y), evaluated here on all
//   79 x 79 pairs (the result is checked against math.toyPoints()). The mirror y <-> 79 - y
//   survives. Then the walk k*G over math.toyMultiples(): each hop leaves a fading chord and the
//   visited point brighter, while the lattice rolls up into a torus through consts.rollToWorld
//   (a: the y direction into a tube, b: the tube around the main circle). The last step lands on
//   infinity: the head fades out and the whole set glows once.
//
// Hand-off in (from chapter 4):  CAM.FRONT, stage.axes() and stage.curve() at their default look.
// Hand-off out (to chapter 6):   CAM.TORUS, stage.toyPoints('torus') and stage.torusWire(), default.
import { FatLine, GlowPoints, seg, smooth, smoother, window4, lerp, mixPose, setPose, disposeTree } from '../core/kit.js';
import { P, N, mapSquare, mapCubic, toyPoints, toyMultiples, toyIndex } from '../core/math.js';
import { CAM, GRID_HALF, rollToWorld } from '../core/constants.js';
import { axes as buildAxes, curve as buildCurve, toyPoints as buildToyPoints, torusWire as buildWire } from '../core/stage.js';
import { palette, colors } from '../core/palette.js';

const SITES = P * P;
const CHORD_SAMPLES = 24;          // samples along one hop, so a chord rolls with the sheet
const SLOTS = 16;                  // chords alive at once (older ones have faded)
const LINE_SAMPLES = 97;           // the front and the mirror line
const HOPS = N - 1;                // hops between affine points: kG -> (k+1)G for k = 1 .. N - 2, then (N-1)G -> O

// ---- timings (local seconds)
const T_SITES = [0.15, 1.3];       // lattice appears
const T_FRONT = [1.15, 4.3];       // test front sweeps x = 0 .. 78
const T_ROLL_A = [5.0, 7.3];       // roll the y direction into a tube
const T_ROLL_B = [6.7, 9.0];       // bend the tube into the torus
const T_SLOW = 5.55, SLOW_HOP = 0.5;   // hops 1..3 one at a time (G, 2G, 3G)
const T_FAST = [T_SLOW + 3 * SLOW_HOP, 9.35];   // hops 4 .. N-2, eased
const T_CLOSE = [9.35, 9.9];      // the last hop: (N-1)G + G = O
const T_GLOW = [9.75, 10.6];
const CHORD_FADE = 0.45;

const ST_K = Object.freeze({ cls: 'mono', anchor: 'l', dx: 12, dy: -10, color: palette.text });
const ST_F = Object.freeze({ cls: 'serif', anchor: 'r', dx: -14, color: palette.teal });
const ST_M = Object.freeze({ cls: 'mono', anchor: 'r', dx: -12, color: palette.sky });
// While the lattice is flat the frame pans left so the square clears the caption (lower left).
const CAM_LATTICE = Object.freeze({ pos: [-2.5, 0, 13], look: [-2.5, 0, 0], up: [0, 1, 0], fov: 34 });
const TXT_K = Object.freeze(['', 'G', '2G', '3G']), KEY_K = Object.freeze(['', 'k1', 'k2', 'k3']);
const TXT_FIELD = 'F₇₉ × F₇₉', TXT_MIRROR = 'y ↔ ' + P + ' − y';

// Walk parameter u(t): the head sits at u*G between hops (floor(u) -> floor(u) + 1).
function walkU(t) {
  if (t <= T_SLOW) return 1;
  if (t < T_FAST[0]) { const h = (t - T_SLOW) / SLOW_HOP, k = Math.floor(h); return 1 + k + smoother(h - k); }
  if (t < T_FAST[1]) return 4 + (HOPS - 4) * smooth(seg(t, T_FAST[0], T_FAST[1]));
  return HOPS + smooth(seg(t, T_CLOSE[0], T_CLOSE[1]));
}

const _v = { x: 0, y: 0, z: 0 };

export default {
  id: 'finite-field', start: 44, end: 55,

  init(ctx) {
    const S = (ctx.shared = {});
    const g = (S.root = new ctx.THREE.Group());
    ctx.scene.add(g);

    // ---- the computation: test every pair, keep the ones on which the two maps agree
    const lit = [];
    for (let x = 0; x < P; x++) for (let y = 0; y < P; y++) if (mapSquare(x, y) === mapCubic(x, y)) lit.push(x, y);
    const ref = toyPoints();
    if (lit.length !== ref.length * 2) throw new Error('lattice test disagrees with math.toyPoints()');
    for (let i = 0; i < ref.length; i++) if (lit[2 * i] !== ref[i][0] || lit[2 * i + 1] !== ref[i][1]) throw new Error('lattice test disagrees with math.toyPoints()');
    S.nPts = ref.length;
    S.litXY = new Int16Array(lit);

    // ---- the walk: multiples 1..N of G; visit[k] = index of kG in toyPoints() (k = 1 .. N-1)
    const mult = toyMultiples();
    S.walkXY = new Float32Array((N + 1) * 2);
    S.visitIdx = new Int16Array(N + 1).fill(-1);
    S.visitK = new Int16Array(ref.length);
    for (let k = 1; k < N; k++) {
      S.walkXY[k * 2] = mult[k][0]; S.walkXY[k * 2 + 1] = mult[k][1];
      const i = toyIndex(mult[k]);
      S.visitIdx[k] = i; S.visitK[i] = k;
    }
    // time at which the head reaches kG (bisection on the monotone walkU), for chord fades
    S.reach = new Float32Array(N + 1);
    for (let k = 1; k <= N; k++) {
      let lo = 0, hi = 11.5;
      for (let it = 0; it < 40; it++) { const m = (lo + hi) / 2; if (walkU(m) >= k - 1e-6) hi = m; else lo = m; }
      S.reach[k] = hi;
    }
    S.reach[1] = T_SLOW - 0.3;        // the head appears at G just before the first hop

    // ---- hand-off in objects
    S.axes = buildAxes();
    S.curve = buildCurve();
    // ---- the lattice
    S.sites = new GlowPoints(SITES, { color: palette.silver, size: 5, alpha: 0, core: 0.45 });
    // ---- the 66 points: the hand-off-out object itself, restyled while the chapter runs
    S.pts = buildToyPoints('torus');
    S.wire = buildWire();
    S.front = new FatLine(LINE_SAMPLES, { color: palette.sky, width: 1.5, opacity: 0, soft: 0.8 });
    S.mirror = new FatLine(LINE_SAMPLES, { color: palette.sky, width: 1.3, opacity: 0, soft: 0.8 });
    S.chords = [];
    for (let j = 0; j < SLOTS; j++) S.chords.push(new FatLine(CHORD_SAMPLES, { color: palette.sky, width: 1.5, opacity: 0, soft: 0.8 }));
    S.head = new GlowPoints(1, { color: palette.text, size: 26 });
    g.add(S.axes, S.curve, S.wire, S.sites, ...S.chords, S.front, S.mirror, S.pts, S.head);

    S.bufLine = new Float32Array(LINE_SAMPLES * 3);
    S.bufChord = new Float32Array(CHORD_SAMPLES * 3);
  },

  update(ctx, t) {
    const S = ctx.shared;

    // ---- roll-up: a first, then b; every position below goes through rollToWorld(x, y, a, b)
    const a = smoother(seg(t, T_ROLL_A[0], T_ROLL_A[1]));
    const b = smoother(seg(t, T_ROLL_B[0], T_ROLL_B[1]));

    // ---- hand-off in: the real curve and the axes give way to the lattice
    S.curve.opacity = 1 - smooth(seg(t, 1.0, 3.6));
    S.axes.opacity = 0.22 * (1 - smooth(seg(t, 0.6, 2.4)));

    // ---- the test front, column by column
    const xf = lerp(-1.5, P + 0.5, smoother(seg(t, T_FRONT[0], T_FRONT[1])));
    const frontOn = window4(t, T_FRONT[0] - 0.2, T_FRONT[0] + 0.3, T_FRONT[1] - 0.3, T_FRONT[1] + 0.1);
    for (let i = 0; i < LINE_SAMPLES; i++) {
      rollToWorld(xf, (i / (LINE_SAMPLES - 1)) * P - 0.5, 0, 0, _v);
      S.bufLine[i * 3] = _v.x; S.bufLine[i * 3 + 1] = _v.y; S.bufLine[i * 3 + 2] = 0;
    }
    S.front.setPoints(S.bufLine);
    S.front.opacity = 0.45 * frontOn;

    // ---- lattice sites: appear from the centre, brighten as the front tests them, fade as the
    //      torus forms (only the points on the curve are kept)
    const sitesOut = 1 - smooth(seg(t, 8.2, 10.0));
    const sitesBase = 0.27 * sitesOut;
    const sitesA = S.sites.geometry.attributes.position.array;
    for (let x = 0, i = 0; x < P; x++) {
      const dx = xf - x, test = frontOn * Math.max(0, 1 - Math.abs(dx) / 2.5);
      for (let y = 0; y < P; y++, i++) {
        rollToWorld(x, y, a, b, _v);
        sitesA[i * 3] = _v.x; sitesA[i * 3 + 1] = _v.y; sitesA[i * 3 + 2] = _v.z;
        const r = Math.max(Math.abs(x - GRID_HALF), Math.abs(y - GRID_HALF)) / GRID_HALF;
        const inA = smooth(seg(t, T_SITES[0] + 0.7 * r, T_SITES[0] + 0.7 * r + 0.45));
        S.sites.setAlpha(i, sitesBase * inA + 0.5 * test * sitesOut);
      }
    }
    S.sites.commit('pa');

    // ---- the mirror y <-> P - y, while the lattice is still flat
    const mir = window4(t, 3.9, 4.5, 5.0, 5.6) * (1 - a);
    for (let i = 0; i < LINE_SAMPLES; i++) {
      rollToWorld((i / (LINE_SAMPLES - 1)) * P - 0.5, P / 2, a, b, _v);   // fixed line of y <-> P - y
      S.bufLine[i * 3] = _v.x; S.bufLine[i * 3 + 1] = _v.y; S.bufLine[i * 3 + 2] = _v.z;
    }
    S.mirror.setPoints(S.bufLine).draw(0, smoother(seg(t, 3.9, 4.7)));
    S.mirror.opacity = 0.4 * mir;
    rollToWorld(-0.5, P / 2, a, b, _v);
    ctx.labels.put('mirror', TXT_MIRROR, _v.x, _v.y, _v.z, mir, ST_M);
    rollToWorld(-0.5, P - 0.5, 0, 0, _v);
    ctx.labels.put('field', TXT_FIELD, _v.x, _v.y, 0, window4(t, 1.0, 1.6, 4.6, 5.2), ST_F);

    // ---- the walk
    const u = walkU(t), ku = Math.floor(u), fu = u - ku;
    const walkOn = smooth(seg(t, T_SLOW - 0.45, T_SLOW));
    const gs = smooth(seg(t, T_GLOW[0], T_GLOW[1])), glow = gs > 0 && gs < 1 ? Math.sin(Math.PI * gs) : 0;
    for (let i = 0; i < S.nPts; i++) {
      const x = S.litXY[i * 2], y = S.litXY[i * 2 + 1];
      rollToWorld(x, y, a, b, _v);
      S.pts.setPos(i, _v.x, _v.y, _v.z);
      const litK = smooth(seg(xf, x - 0.3, x + 0.9));          // lit when the front has tested its column
      const k = S.visitK[i];
      const visited = t >= T_SLOW - 0.45 ? smooth(seg(t, S.reach[k], S.reach[k] + 0.3)) : 0;
      const done = smooth(seg(t, T_GLOW[0], T_GLOW[1]));       // all equal again for the hand-off
      const al = lerp(lerp(0.55 * litK, 1, visited), 1, done);
      S.pts.setAlpha(i, al);
      S.pts.setSize(i, lerp(lerp(10, 13, visited), 13, done) + 7 * glow);
      const cb = 1 + 0.35 * glow;
      S.pts.setRGB(i, colors.teal.r * cb, colors.teal.g * cb, colors.teal.b * cb);
    }
    S.pts.commit('pcsa');

    // chords: slot j holds the latest hop k (from kG to (k+1)G) with k mod SLOTS == j
    for (let j = 0; j < SLOTS; j++) {
      const line = S.chords[j];
      let k = ku - ((ku - j) % SLOTS + SLOTS) % SLOTS;
      if (k < 1 || k >= HOPS || t < T_SLOW) { line.opacity = 0; continue; }
      const draw = k === ku ? fu : 1;
      const age = k === ku ? 0 : smooth(seg(t, S.reach[k + 1], S.reach[k + 1] + CHORD_FADE));
      const x0 = S.walkXY[k * 2], y0 = S.walkXY[k * 2 + 1], x1 = S.walkXY[k * 2 + 2], y1 = S.walkXY[k * 2 + 3];
      for (let s = 0; s < CHORD_SAMPLES; s++) {
        const f = s / (CHORD_SAMPLES - 1);
        rollToWorld(lerp(x0, x1, f), lerp(y0, y1, f), a, b, _v);
        S.bufChord[s * 3] = _v.x; S.bufChord[s * 3 + 1] = _v.y; S.bufChord[s * 3 + 2] = _v.z;
      }
      line.setPoints(S.bufChord).draw(0, draw);
      // reduced motion: the fast hops would flash many times a second, so only the first three draw
      line.opacity = (k <= 3 ? 0.6 : ctx.reducedMotion ? 0 : 0.32) * (1 - age) * walkOn;
    }

    // the head: at u*G between hops; on the last hop it stays at (N-1)G = -G and fades (O has no place)
    // (the head moves at the chord's draw fraction, so it sits on the tip of the line being drawn)
    let hx, hy;
    if (ku >= HOPS) { hx = S.walkXY[HOPS * 2]; hy = S.walkXY[HOPS * 2 + 1]; }
    else { hx = lerp(S.walkXY[ku * 2], S.walkXY[ku * 2 + 2], fu); hy = lerp(S.walkXY[ku * 2 + 1], S.walkXY[ku * 2 + 3], fu); }
    rollToWorld(hx, hy, a, b, _v);
    S.head.setPos(0, _v.x, _v.y, _v.z);
    S.head.setAlpha(0, walkOn * (1 - smooth(seg(t, T_CLOSE[0], T_CLOSE[1]))));
    S.head.commit('pa');

    // labels G, 2G, 3G on the first three hops only
    for (let k = 1; k <= 3; k++) {
      const x = S.walkXY[k * 2], y = S.walkXY[k * 2 + 1];
      rollToWorld(x, y, a, b, _v);
      const op = window4(t, S.reach[k] - 0.15, S.reach[k] + 0.2, T_FAST[0] + 0.3, T_FAST[0] + 0.9);
      ctx.labels.put(KEY_K[k], TXT_K[k], _v.x, _v.y, _v.z, op, ST_K);
    }

    // ---- the torus wire fades in as the surface forms
    const wireOn = smooth(seg(t, 7.0, 9.4));
    S.wire.roll(a, b);
    S.wire.opacity = 0.06 * wireOn;

    // ---- camera
    const pan = smoother(seg(t, 0.6, 2.0)), cam = smoother(seg(t, 5.0, 9.0));
    if (cam >= 1) setPose(ctx.camera, CAM.TORUS);
    else if (cam > 0) mixPose(ctx.camera, CAM_LATTICE, CAM.TORUS, cam);
    else mixPose(ctx.camera, CAM.FRONT, CAM_LATTICE, pan);
  },

  dispose(ctx) {
    disposeTree(ctx.shared.root);
    ctx.scene.remove(ctx.shared.root);
  },
};
