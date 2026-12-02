// Frozen values every scene shares. Hand-offs depend on these: do not copy numbers into
// a scene, import them. Only the director edits this file.
import * as math from './math.js';

// ---- world layout -------------------------------------------------------------
// The picture plane is z = 0, x to the right, y up. One camera pose (CAM.FRONT) frames it.
// Real curve stage: curve units are scaled uniformly, so shapes and slopes stay true.
export const CURVE_SCALE = 0.62;
export const CURVE_X0 = 0.6;                                   // curve x that sits on world x = 0
export const CURVE_SMAX = 8;                                   // arc length sampled each side of the vertex
export function curveToWorld(x, y, out) { out.x = (x - CURVE_X0) * CURVE_SCALE; out.y = y * CURVE_SCALE; out.z = 0; return out; }
export const AXIS_X = (0 - CURVE_X0) * CURVE_SCALE;            // world x of the curve's y-axis

// Toy grid stage: F_79 x F_79 as a square lattice centred on the origin.
export const GRID_CELL = 0.088;
export const GRID_HALF = 39;
export function gridToWorld(x, y, out) { out.x = (x - GRID_HALF) * GRID_CELL; out.y = (y - GRID_HALF) * GRID_CELL; out.z = 0; return out; }

// Torus stage: both coordinates are cyclic, so the lattice closes into a torus.
// rollToWorld is the one map every scene uses for it. a rolls the y direction into a tube,
// b bends the tube around the main circle; each is 0..1 and the caller eases them.
//   rollToWorld(x, y, 0, 0) equals gridToWorld(x, y); rollToWorld(x, y, 1, 1) is the torus.
// The sheet bends by true curvature (a strip bent to curvature 2*pi*a / length, as in scene 01)
// while its length eases from the grid's side to the circumference it must close on.
// x and y may be fractional, so lines on the sheet can be rolled with it.
export const TORUS_R = 2.35;
export const TORUS_r = 1.0;
const TAU = Math.PI * 2, SIDE = math.P * GRID_CELL;
export function rollToWorld(x, y, a, b, out) {
  const ly = SIDE + (TAU * TORUS_r - SIDE) * a, s = (y - GRID_HALF) / math.P * ly, ka = TAU * a / ly;
  let q, z;
  if (ka < 1e-5) { q = s; z = 0; } else { q = Math.sin(ka * s) / ka; z = (1 - Math.cos(ka * s)) / ka - a * TORUS_r; }
  const lx = SIDE + (TAU * TORUS_R - SIDE) * b, sx = (x - GRID_HALF) / math.P * lx, kb = TAU * b / lx;
  if (kb < 1e-5) { out.x = sx; out.y = q; } else {
    const th = kb * sx, sn = Math.sin(th), cs = Math.cos(th);
    out.x = sn / kb - q * sn; out.y = (1 - cs) / kb - b * TORUS_R + q * cs;
  }
  out.z = z;
  return out;
}
export function torusToWorld(x, y, out) { return rollToWorld(x, y, 1, 1, out); }

// ---- cameras ------------------------------------------------------------------
// A pose is {pos, look, up, fov}. Use kit.setPose / kit.mixPose. Every chapter boundary
// is CAM.FRONT except 5 -> 6, which is CAM.TORUS.
export const CAM = Object.freeze({
  FRONT: Object.freeze({ pos: [0, 0, 13], look: [0, 0, 0], up: [0, 1, 0], fov: 34 }),
  TORUS: Object.freeze({ pos: [0, -6.9, 10.6], look: [0, -0.25, 0], up: [0, 1, 0], fov: 34 }),
});
// HANDOFF[n] is the state at the boundary between chapter n and chapter n+1 (10 wraps to 1).
// "objects" names builders in core/stage.js; both sides build them the same way, so the
// cross-dissolve shows one continuous object.
export const HANDOFF = Object.freeze({
  1: { cam: 'FRONT', objects: ['axes'] },
  2: { cam: 'FRONT', objects: ['axes', 'curve'] },
  3: { cam: 'FRONT', objects: ['axes', 'curve', 'lawBeads'] },
  4: { cam: 'FRONT', objects: ['axes', 'curve'] },
  5: { cam: 'TORUS', objects: ['toyPoints on the torus', 'torusWire'] },
  6: { cam: 'FRONT', objects: ['toyPoints on the grid'] },
  7: { cam: 'FRONT', objects: ['toyPoints on the grid', 'basePoints'] },
  8: { cam: 'FRONT', objects: ['toyPoints on the grid at opacity 0.35', 'resultMark'] },
  9: { cam: 'FRONT', objects: [] },
  10: { cam: 'FRONT', objects: ['axes, x axis only (yAxis opacity 0)'] },
});

// ---- the two points of the group-law chapter (curve units, upper branch) --------
// Chapter 3 parks its beads here; chapter 4 starts from them. With these values the chord's
// third point, P + Q and 2P all stay inside the frame.
const lawP = { x: -1.0, y: math.realY(-1.0) }, lawQ = { x: 1.6, y: math.realY(1.6) };
export const LAW = Object.freeze({ P: Object.freeze(lawP), Q: Object.freeze(lawQ) });

// ---- the toy signature every chapter uses ---------------------------------------
// Chosen so the GLV halves are all non-trivial and the ladder never passes through infinity
// after its first addition. Everything below d, z, k is computed.
const d = 3, z = 55, k = 22, w = 2;
const Q = math.toyMul(d, math.G);
const sig = math.toySign(d, z, k);
const verify = math.toyVerify(Q, z, sig.r, sig.s, w);
export const TOY = Object.freeze({
  d, z, k, w,
  G: math.G, Q,                    // Q = (15, 8)
  r: sig.r, s: sig.s,              // (45, 33)
  u1: verify.u1, u2: verify.u2,    // 24, 44
  split: verify.split,             // [4, 3, -3, -3]: u1 = 4 + 3*lambda, u2 = -3 - 3*lambda (mod 67)
  verify,                          // .terms, .run.digits, .run.steps, .R = (45, 19), .outcome = 'matches'
  beta: math.BETA, lambda: math.LAMBDA,   // 23, 29
});

// A fixed 256-bit scalar for real-size digit strips (the x coordinate of G; any value would do).
export const DEMO_SCALAR = math.SECP.gx % math.SECP.n;
export const DEMO_SCALAR_2 = math.SECP.gy % math.SECP.n;      // the second scalar of a verification (u2)

// ---- measured timings, microseconds ---------------------------------------------
// Source: README benchmarks and receipts/ecdsa-benchmarks.json. One place, never retyped.
// Rules: x86-64 and ARM never share a comparison. JS is not a lane. P-256 is not shown.
export const TIMINGS = Object.freeze({
  x86: Object.freeze({
    verify: Object.freeze({ openssl: 158.56, native: 76.95, wasmgc: 76.56, wasm: 87.96 }),
    sign: Object.freeze({ openssl: 164.76, native: 137.08 }),    // native only; wasm and js do not sign
  }),
  arm: Object.freeze({ verify: Object.freeze({ openssl: 157.48, native: 94.17 }) }),
  opensslVersion: '3.6.5',
});
