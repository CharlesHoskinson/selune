// Chapter 2, "Equalizer" (10-21 s).
//
// What it shows, and what is computed:
//   Two maps on the curve window: z = y^2 (sky, a trough) and z = x^3 + 7 (violet, a rising sheet),
//   drawn as line meshes of their true graphs, height = value * HS. Both sheets share their
//   constant-x stations, so every sky parabola meets its violet level line exactly at
//   y = +-sqrt(x^3 + 7). The teal space curve is stage.curveSample() lifted to z = y^2 * HS: the
//   set where the two maps agree. The heights then collapse (one scale k for sheets and curve),
//   and the space curve lands on the plane as the hand-off curve y^2 = x^3 + 7.
//
// Hand-off in (from chapter 1): CAM.FRONT, stage.axes() default.
// Hand-off out (to chapter 3):  CAM.FRONT, stage.axes() and stage.curve() default. Sheets gone.
import { FatLine, seg, smooth, smoother, window4, lerp, mixPose, setPose, disposeTree } from '../core/kit.js';
import { B } from '../core/math.js';
import { CAM, curveToWorld } from '../core/constants.js';
import { axes as buildAxes, curve as buildCurve, curveSample } from '../core/stage.js';
import { palette } from '../core/palette.js';

const X0 = -2.2, X1 = 3.0, Y0 = -5.6, Y1 = 5.6;   // the curve window, in curve units
const HS = 0.09;                                    // world height per unit of map value
const NX = 11, NY = 11;                             // stations of each line family
const SAMPLES = 65;                                 // samples along a curved grid line
const OBLIQUE = Object.freeze({ pos: [5.5, -8.5, 7.5], look: [-0.75, -0.95, 1.15], up: [0, 0, 1], fov: 34 });

const mapSq = (x, y) => y * y;                      // (x, y) -> y^2
const mapCu = (x, y) => x * x * x + B;              // (x, y) -> x^3 + 7

// Label texts are built once from the values (CONTRACT rules 2 and 6).
const TXT_SQ = 'y²', TXT_CU = 'x³ + ' + B;
const ST_SQ = Object.freeze({ cls: 'mono', anchor: 'b', dy: -10, color: palette.sky });
const ST_CU = Object.freeze({ cls: 'mono', anchor: 'l', dx: 12, color: palette.violet });

// The sign of y^2 - x^3 - B on the plane: sky where the trough is higher, violet where the sheet is.

// One grid line of a sheet at full height. along: 'x' runs over x at fixed y = c, 'y' over y at fixed x = c.
function sheetLine(map, along, c, color) {
  const n = SAMPLES, xyz = new Float32Array(n * 3), v = { x: 0, y: 0, z: 0 };
  for (let i = 0; i < n; i++) {
    const f = i / (n - 1);
    const x = along === 'x' ? lerp(X0, X1, f) : c, y = along === 'y' ? lerp(Y0, Y1, f) : c;
    curveToWorld(x, y, v);
    xyz[i * 3] = v.x; xyz[i * 3 + 1] = v.y; xyz[i * 3 + 2] = map(x, y) * HS;
  }
  return new FatLine(n, { color, width: 1.15, opacity: 0, soft: 0.8 }).setPoints(xyz);
}

export default {
  id: 'equalizer', start: 10, end: 21,

  init(ctx) {
    const THREE = ctx.THREE, S = (ctx.shared = {});
    const g = (S.root = new THREE.Group());
    ctx.scene.add(g);

    S.axes = buildAxes();                                 // hand-off objects, both ends
    S.curve = buildCurve();
    S.flat = S.curve.userData.xyz;                        // the default (flat) geometry
    S.sample = curveSample();
    S.lift = new Float32Array(S.sample.count * 3);

    // Sheets: constant-x lines then constant-y lines; same x stations on both sheets.
    S.sky = new THREE.Group(); S.vio = new THREE.Group();
    S.skyLines = []; S.vioLines = [];
    for (let i = 0; i < NX; i++) {
      const x = lerp(X0, X1, i / (NX - 1));
      S.skyLines.push(sheetLine(mapSq, 'y', x, palette.sky));
      S.vioLines.push(sheetLine(mapCu, 'y', x, palette.violet));
    }
    for (let j = 0; j < NY; j++) {
      const y = lerp(Y0, Y1, j / (NY - 1));
      S.skyLines.push(sheetLine(mapSq, 'x', y, palette.sky));
      S.vioLines.push(sheetLine(mapCu, 'x', y, palette.violet));
    }
    S.sky.add(...S.skyLines); S.vio.add(...S.vioLines);

    S.v = { x: 0, y: 0, z: 0 };

    g.add(S.axes, S.sky, S.vio, S.curve);
  },

  update(ctx, t) {
    const S = ctx.shared;
    const maps = ctx.cue('maps'), agree = ctx.cue('agree');

    // ---- heights: one scale for both sheets and the space curve
    const k = 1 - smoother(seg(t, agree.t0 + 1.8, agree.t0 + 3.8));
    S.sky.scale.z = k; S.vio.scale.z = k;
    const sheetsOut = 1 - smooth(seg(t, agree.t0 + 2.1, agree.t0 + 3.3));
    const dim = 1 - 0.5 * smooth(seg(t, agree.t0, agree.t0 + 0.8));

    // ---- sky sheet (y^2) draws on first, the violet sheet (x^3 + 7) after it
    const skyT = maps.t0 + 0.2, vioT = maps.t0 + 1.8;
    const nL = NX + NY;
    for (let i = 0; i < nL; i++) {
      const st = (i < NX ? i / (NX - 1) : (i - NX) / (NY - 1)) * 0.45 + (i < NX ? 0 : 0.35);
      const ds = smoother(seg(t, skyT + st, skyT + st + 1.1));
      const dv = smoother(seg(t, vioT + st, vioT + st + 1.1));
      const ls = S.skyLines[i], lv = S.vioLines[i];
      // lines along y draw from y = 0 outward (the bottom of the trough first); lines along x from x0
      if (i < NX) { ls.draw(0.5 - 0.5 * ds, 0.5 + 0.5 * ds); lv.draw(0.5 - 0.5 * dv, 0.5 + 0.5 * dv); }
      else { ls.draw(0, ds); lv.draw(0, dv); }
      ls.opacity = 0.34 * smooth(seg(t, skyT + st, skyT + st + 0.3)) * dim * sheetsOut;
      lv.opacity = 0.34 * smooth(seg(t, vioT + st, vioT + st + 0.3)) * dim * sheetsOut;
    }

    // ---- the space curve: the sample lifted to y^2, drawn from the vertex outward
    const s = S.sample, v = S.v, xy = s.xy, L = S.lift, F = S.flat;
    if (k > 0) {
      for (let i = 0; i < s.count; i++) {
        const y = xy[i * 2 + 1];
        L[i * 3] = F[i * 3]; L[i * 3 + 1] = F[i * 3 + 1]; L[i * 3 + 2] = k * HS * mapSq(xy[i * 2], y);
      }
      S.curve.setPoints(L);
    } else {
      S.curve.setPoints(F);                               // exactly the default geometry
    }
    const dc = smoother(seg(t, agree.t0 + 0.2, agree.t0 + 1.8));
    S.curve.draw(0.5 - 0.5 * dc, 0.5 + 0.5 * dc);
    S.curve.opacity = smooth(seg(t, agree.t0 + 0.1, agree.t0 + 0.4));


    // ---- labels: the two maps, at the far ends of their sheets
    const lab = sheetsOut * (1 - smooth(seg(t, agree.t0 + 1.8, agree.t0 + 2.6)));
    curveToWorld(X0, Y1, v);
    ctx.labels.put('sq', TXT_SQ, v.x, v.y, k * HS * mapSq(X0, Y1), smooth(seg(t, skyT + 1.0, skyT + 1.5)) * lab, ST_SQ);
    curveToWorld(X1, Y1, v);
    ctx.labels.put('cu', TXT_CU, v.x, v.y, k * HS * mapCu(X1, Y1), smooth(seg(t, vioT + 1.0, vioT + 1.5)) * lab, ST_CU);

    // ---- camera: up to the oblique view, home once the curve has landed
    const cam = smoother(seg(t, 0.4, 3.0)) * (1 - smoother(seg(t, agree.t0 + 3.0, agree.t0 + 5.0)));
    if (cam <= 0) setPose(ctx.camera, CAM.FRONT);
    else mixPose(ctx.camera, CAM.FRONT, OBLIQUE, cam);
  },

  dispose(ctx) {
    disposeTree(ctx.shared.root);
    ctx.scene.remove(ctx.shared.root);
  },
};
