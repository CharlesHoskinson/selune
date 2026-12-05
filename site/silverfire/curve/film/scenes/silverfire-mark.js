// The Silverfire mark, drawn by the engine: a brushed-silver bezel with graduated ticks, a thin
// moonglow ring, an inner silver ring, crossing orbit arcs (one of them is the real curve
// y^2 = x^3 + 7, shrunk into the ring for an instant) and a faceted crystal of three shards
// around a lit core. Every stroke is a FatLine, a tick ribbon or a flat facet; no image is used.
//
//   const mark = makeMark(ctx);            // build once (ctx: THREE, palette, colors, labels)
//   scene.add(mark.group);                 // mark units: bezel radius 1, centred on the origin
//   mark.update(t01, fade, labelsOn);      // t01 in 0..1 runs the whole drawing; deterministic in t01
//   mark.dispose();
//
// The sequence over t01 (seconds of the nominal SEQ = 9 s): bezel rings draw on (0-1.6), ticks
// sweep round like an astrolabe being calibrated (0.6-2.6), the curve traces and the orbit arcs
// swing into place (1.7-3.8), the crystal facets assemble (3.4-5.0), the core lights (4.8-5.6),
// one rim-light sweep passes over the silver (5.4-7.0), the words appear (5.9-6.9), then it holds.
// Labels: "Built with", "Silverfire", "secp256k1 ECDSA in MoonBit", set through ctx.labels in the
// caption styles, under the mark. update() allocates nothing.
import { FatLine, GlowPoints, seg, smooth, smoother, lerp, disposeTree, uResolution, uPx } from '../core/kit.js';
import { realY } from '../core/math.js';

export const SEQ = 9;
const TAU = Math.PI * 2;
const RING_N = 241;
// Ring radii in mark units (bezel outer edge = 1), read off the hero logo.
const R_OUT = 1.0, R_OUT2 = 0.962, R_TEAL = 0.918, R_BAND_O = 0.862, R_BAND_I = 0.735, R_INNER = 0.668;
const ORB_N = 161;
const dr = (s, a, b) => smoother(seg(s, a, b));

// ---- tick ribbons: one screen-space quad per tick, revealed by an angular sweep in the shader
const TICK_VS = `
attribute vec3 aA; attribute vec3 aB; attribute vec2 aCorner; attribute float aF; attribute float aW;
uniform vec2 uResolution; uniform float uPx;
varying float vSide; varying float vHalf; varying float vF; varying float vW;
void main() {
  mat4 m = projectionMatrix * modelViewMatrix;
  vec4 a = m * vec4(aA, 1.0), b = m * vec4(aB, 1.0);
  vec2 d = (b.xy / b.w - a.xy / a.w) * uResolution;
  float l = length(d); d = l > 1e-5 ? d / l : vec2(1.0, 0.0);
  vec4 c = aCorner.x < 0.5 ? a : b;
  vHalf = max(aW * uPx, 1.0) * 0.5 + 1.0;
  c.xy += vec2(-d.y, d.x) * aCorner.y * (2.0 * vHalf) / uResolution * c.w;
  vSide = aCorner.y; vF = aF; vW = aW * uPx;
  gl_Position = c;
}`;
const TICK_FS = `
uniform vec3 uColor; uniform vec3 uHeadColor; uniform float uOpacity; uniform float uSweep;
varying float vSide; varying float vHalf; varying float vF; varying float vW;
void main() {
  float we = max(vW, 1.0), dpx = abs(vSide) * vHalf;
  float a = (1.0 - smoothstep(we * 0.5 - 0.5, we * 0.5 + 0.75, dpx)) * min(vW, 1.0);
  float lag = uSweep - vF;
  a *= smoothstep(0.0, 0.012, lag);
  float head = exp(-max(lag, 0.0) * 22.0) * step(0.0, lag) * step(uSweep, 1.0);
  gl_FragColor = vec4(mix(uColor, uHeadColor, head), a * uOpacity * (1.0 + 0.8 * head));
  #include <colorspace_fragment>
}`;

function makeTicks(THREE, ticks, colorHex, headHex) {
  // ticks: array of [angle, r0, r1, widthPx]; angle measured clockwise from 12 o'clock
  const n = ticks.length, g = new THREE.BufferGeometry();
  const A = new Float32Array(n * 12), B = new Float32Array(n * 12), C = new Float32Array(n * 8);
  const F = new Float32Array(n * 4), W = new Float32Array(n * 4), idx = new Uint16Array(n * 6);
  const corners = [0, -1, 0, 1, 1, -1, 1, 1];
  for (let i = 0; i < n; i++) {
    const [th, r0, r1, w] = ticks[i], sx = Math.sin(th), cy = Math.cos(th);
    for (let k = 0; k < 4; k++) {
      const o = i * 4 + k;
      A[o * 3] = sx * r0; A[o * 3 + 1] = cy * r0; B[o * 3] = sx * r1; B[o * 3 + 1] = cy * r1;
      C[o * 2] = corners[k * 2]; C[o * 2 + 1] = corners[k * 2 + 1];
      F[o] = (((th / TAU) % 1) + 1) % 1; W[o] = w;
    }
    idx.set([i * 4, i * 4 + 1, i * 4 + 2, i * 4 + 2, i * 4 + 1, i * 4 + 3], i * 6);
  }
  g.setAttribute('position', new THREE.BufferAttribute(A.slice(), 3));
  g.setAttribute('aA', new THREE.BufferAttribute(A, 3)); g.setAttribute('aB', new THREE.BufferAttribute(B, 3));
  g.setAttribute('aCorner', new THREE.BufferAttribute(C, 2)); g.setAttribute('aF', new THREE.BufferAttribute(F, 1));
  g.setAttribute('aW', new THREE.BufferAttribute(W, 1)); g.setIndex(new THREE.BufferAttribute(idx, 1));
  const m = new THREE.ShaderMaterial({
    vertexShader: TICK_VS, fragmentShader: TICK_FS, transparent: true, depthWrite: false, depthTest: false,
    blending: THREE.AdditiveBlending, side: THREE.DoubleSide,
    uniforms: { uResolution, uPx, uColor: { value: new THREE.Color(colorHex) }, uHeadColor: { value: new THREE.Color(headHex) },
      uOpacity: { value: 0 }, uSweep: { value: 0 } },
  });
  const mesh = new THREE.Mesh(g, m); mesh.frustumCulled = false;
  mesh.u = m.uniforms;
  return mesh;
}

// Points of a circle of radius r starting at 12 o'clock, clockwise (dir = 1) or anticlockwise (-1).
function circlePts(r, n, dir, a0 = 0) {
  const p = new Float32Array(n * 3);
  for (let i = 0; i < n; i++) { const th = a0 + dir * TAU * i / (n - 1); p[i * 3] = Math.sin(th) * r; p[i * 3 + 1] = Math.cos(th) * r; }
  return p;
}

// ---- the crystal: three shards (centre, left, right) and the facets that wrap the core.
// Vertices in mark units, read off the hero logo; the right half mirrors the left.
const V = {
  apex: [0, 0.60], cTop: [0, 0.19], cL: [-0.172, -0.19], cBot: [0, -0.37],
  shL: [-0.16, 0.12],                 // where the centre shard meets the left shard
  lApex: [-0.255, 0.27], lOut: [-0.385, -0.05], lMid: [-0.235, -0.07], lLow: [-0.27, -0.29],
  bot: [0, -0.58],
};
const mir = (p) => [-p[0], p[1]];
const L_FACETS = [
  // [vertices, shard id (0 centre, 1 side, 2 lower), base brightness]
  [[V.apex, V.shL, V.cTop], 0, 0.95],
  [[V.lApex, V.lOut, V.lMid], 1, 0.55],
  [[V.lApex, V.lMid, V.shL], 1, 0.85],
  [[V.shL, V.lMid, V.cL, V.cTop], 1, 0.4],
  [[V.lOut, V.lLow, V.lMid], 2, 0.7],
  [[V.lMid, V.lLow, V.cL], 2, 0.45],
  [[V.lLow, V.bot, V.cBot, V.cL], 2, 0.8],
];
const FACETS = [];
for (const [vs, shard, b] of L_FACETS) FACETS.push({ vs, shard, b, side: -1 });
for (const [vs, shard, b] of L_FACETS) FACETS.push({ vs: vs.map(mir).reverse(), shard, b: b * (shard === 0 ? 0.62 : 0.82), side: 1 });
const CORE = [V.cTop, mir(V.cL), V.cBot, V.cL];

// Text styles: the caption classes of film.css, so the words sit in the film's own type.
export function makeMark(ctx, opts = {}) {
  const THREE = ctx.THREE, pal = ctx.palette;
  const keyp = opts.key || 'mark';
  const K_KICK = keyp + '-kicker', K_NAME = keyp + '-name', K_LINE = keyp + '-line';
  const ST_KICK = Object.freeze({ cls: 'mark cap-kicker', anchor: 'c', color: pal.teal });
  const ST_NAME = Object.freeze({ cls: 'mark cap-title', anchor: 'c', color: pal.pearl });
  const ST_LINE = Object.freeze({ cls: 'mark cap-body', anchor: 'c', color: pal.textDim });
  const group = new THREE.Group();
  group.renderOrder = 1;  // over whatever the host scene drew before it (the mask hides it)
  const S = {};

  // A dark disc inside the bezel, the colour of the ground, so what lies behind the mark steps back.
  S.mask = new THREE.Mesh(new THREE.CircleGeometry(R_OUT + 0.02, 160),
    new THREE.MeshBasicMaterial({ color: pal.surface, transparent: true, opacity: 0, depthTest: false, depthWrite: false }));
  S.mask.renderOrder = -2;
  group.add(S.mask);

  // ---- bezel rings
  const ring = (r, color, width, dir, a0 = 0, soft = 0.55) => {
    const l = new FatLine(RING_N, { color, width, opacity: 0, soft });
    l.setPoints(circlePts(r, RING_N, dir, a0)); group.add(l); return l;
  };
  S.rOut = ring(R_OUT, pal.silver, 2.4, 1);
  S.rOut2 = ring(R_OUT2, pal.silver, 1.2, 1);
  S.rTeal = ring(R_TEAL, pal.teal, 1.7, -1);
  S.rBandO = ring(R_BAND_O, pal.silver, 1.5, 1, Math.PI);
  S.rBandI = ring(R_BAND_I, pal.silver, 1.3, -1, Math.PI);
  S.rInner = ring(R_INNER, pal.silver, 1.6, 1);

  // ---- graduated ticks: 120 fine along the outer edge of the band (every fifth longer, every tenth
  // a major bar across the band), 60 fine along its inner edge.
  const tk = [];
  for (let i = 0; i < 120; i++) {
    const th = TAU * i / 120;
    if (i % 10 === 0) tk.push([th, R_BAND_O - 0.004, R_BAND_I + 0.004, 2.2]);
    else tk.push([th, R_BAND_O - 0.006, R_BAND_O - (i % 5 === 0 ? 0.052 : 0.03), 1.1]);
  }
  for (let i = 0; i < 60; i++) { if (i % 5 === 0) continue; tk.push([TAU * (i + 0.5) / 60, R_BAND_I + 0.006, R_BAND_I + 0.03, 1.0]); }
  S.ticks = makeTicks(THREE, tk, pal.silver, pal.pearl);
  group.add(S.ticks);

  // ---- orbit arcs. Each is an elliptical arc (semi-axes a, b, tilt, centre, angular span); the
  // first begins as the real curve y^2 = x^3 + 7, sampled with math.realY and shrunk into the ring.
  S.orbits = [
    { a: 0.56, b: 0.43, tilt: 0, cx: 0.06, cy: -0.02, s0: 0.62, s1: TAU - 0.62, color: pal.teal, w: 1.7, op: 0.85, swing: 0 },
    { a: 0.56, b: 0.43, tilt: Math.PI, cx: -0.06, cy: -0.02, s0: 0.62, s1: TAU - 0.62, color: pal.teal, w: 1.7, op: 0.85, swing: 0.9 },
    { a: 0.6, b: 0.27, tilt: 0.62, cx: 0, cy: 0.0, s0: 0, s1: TAU, color: pal.silver, w: 1.0, op: 0.55, swing: -1.1 },
    { a: 0.6, b: 0.27, tilt: -0.62, cx: 0, cy: 0.0, s0: 0, s1: TAU, color: pal.silver, w: 1.0, op: 0.55, swing: 1.1 },
    { a: 0.52, b: 0.5, tilt: Math.PI / 2, cx: 0, cy: 0.04, s0: 0.9, s1: TAU - 0.9, color: pal.silver, w: 1.0, op: 0.4, swing: -0.8 },
  ];
  S.orbBuf = new Float32Array(ORB_N * 3);
  for (const o of S.orbits) { o.line = new FatLine(ORB_N, { color: o.color, width: o.w, opacity: 0, soft: 0.6 }); group.add(o.line); }
  // The real curve, parametrised so that index i matches the arc of orbit 0 at the same index:
  // the upper branch end, through the vertex, to the lower branch end.
  {
    const x0 = -Math.cbrt(7), x1 = 2.35, sc = 0.105, mx = 0.5 * (x0 + x1);
    S.curvePts = new Float32Array(ORB_N * 2);
    for (let i = 0; i < ORB_N; i++) {
      const s = 1 - 2 * i / (ORB_N - 1);                   // +1 .. -1
      const x = x0 + (x1 - x0) * s * s;
      const y = Math.sign(s) * (realY(x) || 0);
      S.curvePts[i * 2] = (x - mx) * sc - 0.04; S.curvePts[i * 2 + 1] = y * sc - 0.02;
    }
  }

  // ---- crystal facets: a flat fill (the facet's own shade of silver) and a pearl edge, each in
  // its own group so it can fly in along its own path.
  S.facets = [];
  for (let i = 0; i < FACETS.length; i++) {
    const f = FACETS[i];
    let cx = 0, cy = 0; for (const p of f.vs) { cx += p[0]; cy += p[1]; } cx /= f.vs.length; cy /= f.vs.length;
    const shape = new THREE.Shape(f.vs.map((p) => new THREE.Vector2(p[0] - cx, p[1] - cy)));
    const fill = new THREE.Mesh(new THREE.ShapeGeometry(shape),
      new THREE.MeshBasicMaterial({ color: pal.surface, transparent: true, opacity: 0, depthTest: false, depthWrite: false }));
    fill.renderOrder = 2;
    const pts = new Float32Array((f.vs.length + 1) * 3);
    for (let k = 0; k <= f.vs.length; k++) { const p = f.vs[k % f.vs.length]; pts[k * 3] = p[0] - cx; pts[k * 3 + 1] = p[1] - cy; }
    const edge = new FatLine(f.vs.length + 1, { color: pal.pearl, width: 1.3, opacity: 0, soft: 0.5 });
    edge.setPoints(pts); edge.renderOrder = 3;
    const g = new THREE.Group(); g.add(fill, edge); group.add(g);
    g.renderOrder = 2;    // a group's renderOrder orders its children: the crystal draws over the orbits
    const d = Math.hypot(cx, cy) || 1;
    // order of assembly: centre shard first, then the side shards, then the lower facets
    const order = f.shard === 0 ? 0 : f.shard === 1 ? 1 : 2;
    S.facets.push({ g, fill, edge, cx, cy, ux: cx / d, uy: cy / d, b: f.b,
      t0: 3.4 + order * 0.38 + (f.side > 0 ? 0.12 : 0) + 0.06 * (i % 7), rot: (f.side > 0 ? -1 : 1) * (0.5 + 0.12 * order) });
  }

  // ---- the core: a sky kite, a paler inner kite, and one soft point of light
  const kite = (vs, k) => { const sh = new THREE.Shape(vs.map((p) => new THREE.Vector2(p[0] * k, p[1] * k + (1 - k) * -0.09))); return new THREE.ShapeGeometry(sh); };
  S.core = new THREE.Mesh(kite(CORE, 1), new THREE.MeshBasicMaterial({ color: pal.sky, transparent: true, opacity: 0, depthTest: false, depthWrite: false, blending: THREE.AdditiveBlending }));
  S.coreIn = new THREE.Mesh(kite(CORE, 0.52), new THREE.MeshBasicMaterial({ color: pal.teal, transparent: true, opacity: 0, depthTest: false, depthWrite: false, blending: THREE.AdditiveBlending }));
  const cpts = new Float32Array(15);
  for (let k = 0; k < 5; k++) { const p = CORE[k % 4]; cpts[k * 3] = p[0]; cpts[k * 3 + 1] = p[1]; }
  S.coreEdge = new FatLine(5, { color: pal.sky, width: 1.6, opacity: 0, soft: 0.6 }); S.coreEdge.setPoints(cpts);
  S.glow = new GlowPoints(1, { color: pal.sky, size: 120, core: 0.12 });
  S.glow.setPos(0, 0, -0.09, 0); S.glow.commit('p');
  group.add(S.core, S.coreIn, S.coreEdge, S.glow);

  // ---- rim light: short pearl arcs that ride the silver rings where one diagonal band crosses them
  S.glints = [];
  for (const r of [R_OUT, R_BAND_O, R_BAND_I, R_INNER]) {
    for (let s = 0; s < 2; s++) {
      const l = new FatLine(25, { color: pal.pearl, width: r === R_OUT ? 2.8 : 1.8, opacity: 0, soft: 0.6 });
      l.u.uFeather.value = 0.42; l.draw(0.42, 0.58);
      group.add(l); S.glints.push({ l, r, s });
    }
  }
  S.gbuf = new Float32Array(25 * 3);
  S.cGround = new THREE.Color(pal.surface); S.cSilver = new THREE.Color(pal.silver);
  S.core.renderOrder = S.coreIn.renderOrder = S.coreEdge.renderOrder = S.glow.renderOrder = 4;
  for (const gl of S.glints) gl.l.renderOrder = 5;
  S.lp = new THREE.Vector3();

  // Sweep direction: from upper left to lower right.
  const DX = Math.SQRT1_2, DY = -Math.SQRT1_2;

  function setArc(line, r, th, half) {
    const b = S.gbuf;
    for (let k = 0; k < 25; k++) { const a = th - half + 2 * half * k / 24; b[k * 3] = Math.sin(a) * r; b[k * 3 + 1] = Math.cos(a) * r; b[k * 3 + 2] = 0; }
    line.setPoints(b, 25);
  }

  function update(t01, fade = 1, labelsOn = true) {
    const s = t01 * SEQ;
    group.visible = t01 > 0 && fade > 0.002;
    if (!group.visible) return;
    const F = fade;

    S.mask.material.opacity = 0.9 * smooth(seg(s, 0, 0.9)) * F;

    // 1. rings draw on; 2. ticks sweep round while the band settles from a small rotation
    S.rOut.draw(0, dr(s, 0.0, 1.3)); S.rOut.opacity = 0.72 * F * smooth(seg(s, 0, 0.15));
    S.rOut2.draw(0, dr(s, 0.15, 1.4)); S.rOut2.opacity = 0.45 * F * smooth(seg(s, 0.15, 0.3));
    S.rTeal.draw(0, dr(s, 0.25, 1.5)); S.rTeal.opacity = 0.85 * F * smooth(seg(s, 0.25, 0.4));
    S.rBandO.draw(0, dr(s, 0.35, 1.5)); S.rBandO.opacity = 0.7 * F * smooth(seg(s, 0.35, 0.5));
    S.rBandI.draw(0, dr(s, 0.45, 1.6)); S.rBandI.opacity = 0.6 * F * smooth(seg(s, 0.45, 0.6));
    S.rInner.draw(0, dr(s, 0.6, 1.7)); S.rInner.opacity = 0.75 * F * smooth(seg(s, 0.6, 0.75));
    const sweep = smoother(seg(s, 0.7, 2.5));
    S.ticks.u.uSweep.value = sweep < 1 ? sweep : 1.05;
    S.ticks.u.uOpacity.value = 0.62 * F;
    S.ticks.rotation.z = 0.21 * (1 - smoother(seg(s, 0.7, 2.7)));
    S.ticks.visible = sweep > 0;

    // 3. orbits: the first traces the real curve, holds an instant, then opens into its arc;
    // the others swing in from a turned position as they draw.
    const trace = smoother(seg(s, 1.7, 2.45));
    const morph = smoother(seg(s, 2.75, 3.5));
    for (let j = 0; j < S.orbits.length; j++) {
      const o = S.orbits[j], b = S.orbBuf;
      const t0 = j === 0 ? 1.7 : 2.2 + 0.18 * (j - 1);
      const k = smoother(seg(s, t0, t0 + 1.35));
      const tilt = o.tilt + o.swing * (1 - k), ct = Math.cos(tilt), st = Math.sin(tilt);
      for (let i = 0; i < ORB_N; i++) {
        const a = o.s0 + (o.s1 - o.s0) * i / (ORB_N - 1);
        const ex = Math.cos(a) * o.a, ey = Math.sin(a) * o.b;
        let x = o.cx + ex * ct - ey * st, y = o.cy + ex * st + ey * ct;
        if (j === 0) { x = lerp(S.curvePts[i * 2], x, morph); y = lerp(S.curvePts[i * 2 + 1], y, morph); }
        b[i * 3] = x; b[i * 3 + 1] = y; b[i * 3 + 2] = 0;
      }
      o.line.setPoints(b, ORB_N);
      if (j === 0) {
        // drawn from the vertex outward along both branches, like the curve in the film
        o.line.draw(0.5 - 0.5 * trace, 0.5 + 0.5 * trace);
        o.line.opacity = o.op * F * smooth(seg(s, 1.7, 1.85)) * lerp(1.15, 1, morph);
        o.line.width = lerp(2.0, o.w, morph);
      } else {
        o.line.draw(0, k);
        o.line.opacity = o.op * F * smooth(seg(s, t0, t0 + 0.2));
      }
    }

    // 6 (prepared here). the rim-light band: its signed distance across the mark, upper left to lower right
    const sw = smoother(seg(s, 5.4, 7.0));
    const band = lerp(-1.35, 1.35, sw), bandOn = sw > 0 && sw < 1 ? 1 : 0;

    // 4. facets fly in and settle
    for (let i = 0; i < S.facets.length; i++) {
      const f = S.facets[i];
      const k = smoother(seg(s, f.t0, f.t0 + 0.9));
      const off = 0.32 * (1 - k);
      f.g.position.set(f.cx + f.ux * off, f.cy + f.uy * off, 0);
      f.g.rotation.z = f.rot * (1 - k);
      f.g.scale.setScalar(lerp(0.82, 1, k));
      const dd = (f.cx * DX + f.cy * DY - band) / 0.2;
      const glint = bandOn * Math.exp(-dd * dd);
      const on = smooth(seg(s, f.t0, f.t0 + 0.5));
      // the fill is the ground lifted toward silver by the facet's shade: it hides the orbits behind it
      f.fill.material.color.copy(S.cGround).lerp(S.cSilver, 0.05 + 0.1 * f.b + 0.22 * glint);
      f.fill.material.opacity = 0.96 * on * F;
      f.edge.opacity = (0.36 + 0.2 * f.b + 0.35 * glint) * on * F;
      f.g.visible = on > 0;
    }

    // 5. the core lights
    const lit = smoother(seg(s, 4.8, 5.6));
    S.core.material.opacity = 0.42 * lit * F;
    S.coreIn.material.opacity = 0.26 * smoother(seg(s, 5.05, 5.8)) * F;
    S.coreEdge.opacity = 0.9 * lit * F;
    S.glow.opacity = 0.55 * lit * F;
    S.core.visible = S.coreIn.visible = lit > 0;

    // 6. rim light on the rings: the band crosses a ring of radius r at two angles about its direction
    for (let i = 0; i < S.glints.length; i++) {
      const gl = S.glints[i];
      const c = band / gl.r;
      if (!bandOn || c <= -1 || c >= 1) { gl.l.opacity = 0; continue; }
      const half = Math.acos(c), dirTh = Math.atan2(DX, DY);         // clockwise-from-top angle of the band normal
      setArc(gl.l, gl.r, dirTh + (gl.s ? half : -half), 0.2);
      gl.l.opacity = 0.42 * Math.sin(half) * smooth(seg(sw, 0, 0.12)) * (1 - smooth(seg(sw, 0.88, 1))) * F;
    }

    // 7. the words, under the mark
    if (labelsOn && ctx.labels) {
      const gp = group.position, sc = group.scale.y, lp = S.lp;
      const w0 = smooth(seg(s, 5.9, 6.5)), w1 = smooth(seg(s, 6.15, 6.85)), w2 = smooth(seg(s, 6.5, 7.2));
      lp.set(gp.x, gp.y - sc * 1.2, gp.z); ctx.labels.put(K_KICK, 'Built with', lp.x, lp.y, lp.z, w0 * F, ST_KICK);
      lp.set(gp.x, gp.y - sc * 1.4, gp.z); ctx.labels.put(K_NAME, 'Silverfire', lp.x, lp.y, lp.z, w1 * F, ST_NAME);
      lp.set(gp.x, gp.y - sc * 1.53, gp.z); ctx.labels.put(K_LINE, 'secp256k1 ECDSA in MoonBit', lp.x, lp.y, lp.z, w2 * F, ST_LINE);
    }
  }

  function dispose() {
    disposeTree(group);
    if (group.parent) group.parent.remove(group);
  }

  return { group, update, dispose };
}
