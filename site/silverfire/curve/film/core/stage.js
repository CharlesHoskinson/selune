// Builders for the objects that cross chapter boundaries. Both sides of a hand-off call the
// same builder with default options, so the cross-dissolve shows one continuous object.
// Each call returns a new object owned by the caller's scene (dispose it with the scene).
import * as THREE from '../../../../mars-3d/vendor/three.module.min.js';
import * as math from './math.js';
import { FatLine, GlowPoints } from './kit.js';
import { palette } from './palette.js';
import { CURVE_SMAX, AXIS_X, LAW, TOY, curveToWorld, gridToWorld, torusToWorld, rollToWorld } from './constants.js';

const HALF = 256;
let _sample = null;
// The shared arc-length sample of y^2 = x^3 + 7 (513 points, vertex in the middle).
export function curveSample() { return _sample || (_sample = math.realCurveSample(HALF, CURVE_SMAX)); }

// The real curve on the picture plane. Standard look: teal, 2.6 px, full opacity.
export function curve(opts = {}) {
  const s = curveSample(), xyz = new Float32Array(s.count * 3), v = new THREE.Vector3();
  for (let i = 0; i < s.count; i++) { curveToWorld(s.xy[i * 2], s.xy[i * 2 + 1], v); xyz[i * 3] = v.x; xyz[i * 3 + 1] = v.y; xyz[i * 3 + 2] = 0; }
  const line = new FatLine(s.count, { color: palette.teal, width: 2.6, soft: 0.6, ...opts });
  line.setPoints(xyz);
  line.userData.xyz = xyz;
  return line;
}

// The two axes of the plane. Standard look: silver hairlines at opacity 0.22.
// Returns a Group with .xAxis and .yAxis (FatLine) and an .opacity setter.
export function axes(opts = {}) {
  const g = new THREE.Group(), o = { color: palette.silver, width: 1.3, opacity: 0.22, soft: 0.8, ...opts };
  g.xAxis = new FatLine(2, o).setSegment(-14, 0, 0, 14, 0, 0);
  g.yAxis = new FatLine(2, o).setSegment(AXIS_X, -9, 0, AXIS_X, 9, 0);
  g.add(g.xAxis, g.yAxis);
  Object.defineProperty(g, 'opacity', { set(v) { g.xAxis.opacity = v; g.yAxis.opacity = v; g.visible = v > 0.002; } });
  g.opacity = o.opacity;
  return g;
}

// The 66 affine points of E(F_79). Point i is math.toyPoints()[i].
// layout: 'grid' or 'torus'. Standard look: teal, size 13.
export function toyPoints(layout = 'grid', opts = {}) {
  const pts = math.toyPoints(), gp = new GlowPoints(pts.length, { color: palette.teal, size: 13, ...opts });
  const v = new THREE.Vector3(), map = layout === 'torus' ? torusToWorld : gridToWorld;
  for (let i = 0; i < pts.length; i++) { map(pts[i][0], pts[i][1], v); gp.setPos(i, v.x, v.y, v.z); }
  gp.commit();
  return gp;
}

// The torus as a faint wire: meridians and parallels of the rolled lattice, so the 66 points
// read as lying on a surface. Standard look: silver, 1 px, opacity 0.06.
// Returns a Group with an .opacity setter and .roll(a, b), which re-rolls the wire with
// constants.rollToWorld (a, b as there; no allocation).
export function torusWire(opts = {}) {
  const g = new THREE.Group(), o = { color: palette.silver, width: 1, opacity: 0.06, soft: 0.8, ...opts };
  const SEG = 97, lines = [], buf = new Float32Array(SEG * 3), v = new THREE.Vector3();
  for (let i = 0; i < 16; i++) lines.push({ line: new FatLine(SEG, o), fixX: i < 12, at: i < 12 ? (i + 0.5) * math.P / 12 - 0.5 : (i - 12) * math.P / 4 - 0.5 });
  for (const l of lines) g.add(l.line);
  g.roll = (a, b) => {
    for (const l of lines) {
      for (let j = 0; j < SEG; j++) {
        const f = (j / (SEG - 1)) * math.P - 0.5;
        rollToWorld(l.fixX ? l.at : f, l.fixX ? f : l.at, a, b, v);
        buf[j * 3] = v.x; buf[j * 3 + 1] = v.y; buf[j * 3 + 2] = v.z;
      }
      l.line.setPoints(buf);
    }
  };
  Object.defineProperty(g, 'opacity', { set(val) { for (const l of lines) l.line.opacity = val; g.visible = val > 0.002; } });
  g.roll(1, 1); g.opacity = o.opacity;
  return g;
}

// Markers that cross chapter boundaries. Each is a GlowPoints; use .opacity to fade it.
// lawBeads: P (index 0) and Q (index 1) of the group-law chapter, on the real curve. Silver, size 26.
export function lawBeads() {
  const gp = new GlowPoints(2, { color: palette.silver, size: 26 }), v = new THREE.Vector3();
  curveToWorld(LAW.P.x, LAW.P.y, v); gp.setPos(0, v.x, v.y, 0);
  curveToWorld(LAW.Q.x, LAW.Q.y, v); gp.setPos(1, v.x, v.y, 0);
  gp.commit();
  return gp;
}
// basePoints: the four bases of the ladder on the grid, size 26.
// 0: G teal, 1: phi(G) violet, 2: Q sky, 3: phi(Q) violet.
export function basePoints() {
  const gp = new GlowPoints(4, { size: 26 }), v = new THREE.Vector3();
  const pts = [TOY.G, math.toyPhi(TOY.G), TOY.Q, math.toyPhi(TOY.Q)];
  const cols = [palette.teal, palette.violet, palette.sky, palette.violet];
  for (let i = 0; i < 4; i++) { gridToWorld(pts[i][0], pts[i][1], v); gp.setPos(i, v.x, v.y, 0); gp.setColor(i, new THREE.Color(cols[i])); }
  gp.commit();
  return gp;
}
// resultMark: R of the toy verification on the grid. Silver, size 30.
export function resultMark() {
  const gp = new GlowPoints(1, { color: palette.silver, size: 30 }), v = new THREE.Vector3();
  gridToWorld(TOY.verify.R[0], TOY.verify.R[1], v); gp.setPos(0, v.x, v.y, 0); gp.commit();
  return gp;
}
