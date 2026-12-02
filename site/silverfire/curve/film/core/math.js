// Mathematics for the film. Everything a scene draws comes from here or is computed
// in the scene from these functions. No keyframed fake geometry.
//
// Part 1: F_79 and the toy curve E(F_79): y^2 = x^3 + 7, order 67, G = (1, 18)
//         (libs/crypto_field/toy79.mbt, curve-params.json toy_f79_b7). Plain Number
//         arithmetic, exact: every product is below 79*79.
// Part 2: the same engine steps the shipped code takes, at toy size: Jacobian doubling
//         and mixed addition, the GLV map, signed wNAF, joint Straus, the r check.
// Part 3: the real curve y^2 = x^3 + 7 over R: arc-length sampling, chord and tangent.
// Part 4: 256-bit display data (limbs, GLV split, wNAF). BigInt is used here only.

// ---------------------------------------------------------------- Part 1: F_p
export const P = 79;
export const N = 67;
export const B = 7;
export const G = Object.freeze([1, 18]);

export function mod(a, m = P) { a %= m; return a < 0 ? a + m : a; }
export function fadd(a, b, m = P) { return mod(a + b, m); }
export function fsub(a, b, m = P) { return mod(a - b, m); }
export function fmul(a, b, m = P) { return mod(a, m) * mod(b, m) % m; }
export function fpow(a, e, m = P) {
  let r = 1; a = mod(a, m);
  while (e > 0) { if (e & 1) r = r * a % m; a = a * a % m; e >>= 1; }
  return r;
}
export function finv(a, m = P) {
  if (mod(a, m) === 0) throw new Error('finv(0)');
  return fpow(a, m - 2, m);
}
// Square root in F_79 (79 = 3 mod 4). Returns -1 when a is not a square.
export function fsqrt(a) {
  const r = fpow(a, (P + 1) / 4);
  return r * r % P === mod(a) ? r : -1;
}
// The two maps of the equalizer.
export const mapSquare = (x, y) => fmul(y, y);
export const mapCubic = (x, y) => fadd(fmul(fmul(x, x), x), B);

// Affine points are [x, y]; the point at infinity is null.
export function toyOn(pt) { return pt === null || mapSquare(pt[0], pt[1]) === mapCubic(pt[0], pt[1]); }
export function toyEq(a, b) { return a === b || (a !== null && b !== null && a[0] === b[0] && a[1] === b[1]); }
export function toyNeg(a) { return a === null ? null : [a[0], mod(-a[1])]; }
export function toyAdd(a, b) {
  if (a === null) return b;
  if (b === null) return a;
  let m;
  if (a[0] === b[0]) {
    if ((a[1] + b[1]) % P === 0) return null;          // P + (-P), includes y = 0
    m = fmul(3 * a[0] * a[0], finv(2 * a[1]));          // tangent
  } else {
    m = fmul(b[1] - a[1], finv(b[0] - a[0]));           // chord
  }
  const x = mod(m * m - a[0] - b[0]);
  return [x, mod(m * (a[0] - x) - a[1])];
}
export function toyMul(k, pt) {
  k = mod(k, N);
  let acc = null, base = pt;
  while (k > 0) { if (k & 1) acc = toyAdd(acc, base); base = toyAdd(base, base); k >>= 1; }
  return acc;
}

// The 66 affine points, sorted by x then y. With infinity that is the whole group.
let _pts = null;
export function toyPoints() {
  if (_pts) return _pts;
  const out = [];
  for (let x = 0; x < P; x++) for (let y = 0; y < P; y++) {
    if (mapSquare(x, y) === mapCubic(x, y)) out.push(Object.freeze([x, y]));
  }
  return (_pts = Object.freeze(out));
}
// MULTIPLES[k] = k*G for k = 0..67. Entries 0 and 67 are null (infinity): the walk closes.
let _mult = null, _log = null;
export function toyMultiples() {
  if (_mult) return _mult;
  const out = [null]; let acc = null;
  for (let k = 1; k <= N; k++) { acc = toyAdd(acc, G); out.push(acc === null ? null : Object.freeze(acc)); }
  return (_mult = Object.freeze(out));
}
// Discrete log to base G (table lookup; the toy group is tiny). Infinity gives 0.
export function toyLog(pt) {
  if (pt === null) return 0;
  if (!_log) { _log = new Map(); toyMultiples().forEach((q, k) => { if (q) _log.set(q[0] * P + q[1], k); }); }
  const k = _log.get(pt[0] * P + pt[1]);
  if (k === undefined) throw new Error('not on the toy curve');
  return k;
}
// Index of an affine point inside toyPoints().
export function toyIndex(pt) {
  const pts = toyPoints();
  for (let i = 0; i < pts.length; i++) if (pts[i][0] === pt[0] && pts[i][1] === pt[1]) return i;
  return -1;
}

// ---------------------------------------------------------------- Part 2: the engine at toy size
// Jacobian points are [X, Y, Z] with x = X/Z^2, y = Y/Z^3. Infinity has Z = 0.
export const JAC_INF = Object.freeze([1, 1, 0]);
export function toJac(pt) { return pt === null ? JAC_INF : [pt[0], pt[1], 1]; }
export function jacToAffine(j) {
  if (j[2] === 0) return null;
  const zi = finv(j[2]), zi2 = fmul(zi, zi);
  return [fmul(j[0], zi2), fmul(j[1], fmul(zi2, zi))];
}
// dbl-2009-l (a = 0), the formula named in fast_secp256k1.mbt. No inversion.
export function jacDbl(j) {
  const [X, Y, Z] = j;
  if (Z === 0 || Y === 0) return JAC_INF;
  const A = fmul(X, X), Bq = fmul(Y, Y), C = fmul(Bq, Bq);
  const xb = fadd(X, Bq);
  const D = fmul(2, fsub(fsub(fmul(xb, xb), A), C));
  const E = fmul(3, A), F = fmul(E, E);
  const X3 = fsub(F, fmul(2, D));
  return [X3, fsub(fmul(E, fsub(D, X3)), fmul(8, C)), fmul(2, fmul(Y, Z))];
}
// madd-2007-bl: Jacobian + affine. No inversion.
export function jacAddMixed(j, q) {
  if (q === null) return j;
  const [X1, Y1, Z1] = j;
  if (Z1 === 0) return [q[0], q[1], 1];
  const Z1Z1 = fmul(Z1, Z1);
  const U2 = fmul(q[0], Z1Z1), S2 = fmul(q[1], fmul(Z1, Z1Z1));
  const H = fsub(U2, X1), rr = fmul(2, fsub(S2, Y1));
  if (H === 0) return rr === 0 ? jacDbl(j) : JAC_INF;
  const HH = fmul(H, H), I = fmul(4, HH), J = fmul(H, I), V = fmul(X1, I);
  const X3 = fsub(fsub(fmul(rr, rr), J), fmul(2, V));
  const zh = fadd(Z1, H);
  return [X3, fsub(fmul(rr, fsub(V, X3)), fmul(2, fmul(Y1, J))), fsub(fsub(fmul(zh, zh), Z1Z1), HH)];
}

// GLV. beta has order 3 in F_79, lambda has order 3 in F_67, and
// phi(x, y) = (beta*x, y) equals multiplication by lambda on the whole group.
// 23 and 55 are the two cube roots of unity mod 79; LAMBDA is the matching one of 29, 37.
export const BETA = 23;
export function toyPhi(pt) { return pt === null ? null : [fmul(BETA, pt[0]), pt[1]]; }
export const LAMBDA = toyLog(toyPhi(G));
// k = k1 + k2*lambda (mod 67) with both halves short. The shipped code finds the pair
// with Babai rounding; at this size an exhaustive search gives the same kind of answer.
export function glvSplitToy(k) {
  k = mod(k, N);
  let best = null;
  for (let k2 = -8; k2 <= 8; k2++) {
    let k1 = mod(k - k2 * LAMBDA, N); if (k1 > N >> 1) k1 -= N;
    const cost = Math.max(Math.abs(k1), Math.abs(k2)) * 100 + Math.abs(k1) + Math.abs(k2);
    if (best === null || cost < best.cost) best = { k1, k2, cost };
  }
  return { k1: best.k1, k2: best.k2 };
}

// Signed width-w wNAF of a non-negative integer, least significant digit first.
// Same recurrence as wnaf_encode_u256: odd digits in (-2^(w-1), 2^(w-1)), at most one
// non-zero digit in any w consecutive positions.
export function wnaf(k, w) {
  const out = [], two = 1 << w, half = two >> 1;
  while (k > 0) {
    if (k & 1) { let d = k & (two - 1); if (d >= half) d -= two; out.push(d); k -= d; }
    else out.push(0);
    k = Math.floor(k / 2);
  }
  return out;
}

// Joint Straus on the toy curve. terms: [{k, base, w}] with signed integer k.
// One shared doubling per digit position, then one mixed addition for each non-zero digit.
// Returns every step so a scene can replay the walk: {i, op, term, digit, acc, affine}.
export function strausToy(terms) {
  const T = terms.map((t) => {
    const sign = t.k < 0 ? -1 : 1;
    const digits = wnaf(Math.abs(t.k), t.w);
    const table = []; const twoB = toyAdd(t.base, t.base); let cur = t.base;
    for (let i = 0; i < (1 << (t.w - 2)) || i < 1; i++) { table.push(cur); cur = toyAdd(cur, twoB); }
    return { sign, digits, table };
  });
  const len = Math.max(0, ...T.map((t) => t.digits.length));
  const steps = []; let acc = JAC_INF;
  for (let i = len - 1; i >= 0; i--) {
    acc = jacDbl(acc);
    steps.push({ i, op: 'dbl', term: -1, digit: 0, acc, affine: jacToAffine(acc) });
    for (let n = 0; n < T.length; n++) {
      const d = (T[n].digits[i] || 0) * T[n].sign;
      if (d === 0) continue;
      const e = T[n].table[(Math.abs(d) - 1) >> 1];
      acc = jacAddMixed(acc, d < 0 ? toyNeg(e) : e);
      steps.push({ i, op: 'add', term: n, digit: d, acc, affine: jacToAffine(acc) });
    }
  }
  return { digits: T.map((t) => t.digits.map((d) => d * t.sign)), tables: T.map((t) => t.table), steps, len, result: acc };
}

// Toy ECDSA. The scalar field is F_67, the coordinate field is F_79: two moduli, never mixed.
export function toySign(d, z, k) {
  const R = toyMul(k, G);
  const r = R[0] % N;
  let s = fmul(finv(k, N), fadd(z, fmul(r, d, N), N), N);
  if (s > N >> 1) s = N - s;                        // low-S
  return { r, s, R };
}
// Inversion-free r check on a Jacobian result: X == r*Z^2, or X == (r+n)*Z^2 when r+n < p.
// Both cases occur on the toy curve because x ranges to 78 and r only to 66.
export function xMatchesR(j, r) {
  if (j[2] === 0) return 'infinity';
  const z2 = fmul(j[2], j[2]);
  if (j[0] === fmul(r, z2)) return 'matches';
  if (r + N < P && j[0] === fmul(r + N, z2)) return 'matches-wrapped';
  return 'mismatch';
}
// Full toy verification through the same steps as secp_verify_linear_comb_jac:
// u1, u2 -> GLV split of each -> 4-way joint Straus over G, phi(G), Q, phi(Q) -> r check.
export function toyVerify(Q, z, r, s, w = 3) {
  const si = finv(s, N), u1 = fmul(z, si, N), u2 = fmul(r, si, N);
  const a = glvSplitToy(u1), b = glvSplitToy(u2);
  const terms = [
    { name: 'G', k: a.k1, base: G, w }, { name: 'phi(G)', k: a.k2, base: toyPhi(G), w },
    { name: 'Q', k: b.k1, base: Q, w }, { name: 'phi(Q)', k: b.k2, base: toyPhi(Q), w },
  ];
  const run = strausToy(terms);
  return { u1, u2, split: [a.k1, a.k2, b.k1, b.k2], terms, run, R: jacToAffine(run.result), outcome: xMatchesR(run.result, r) };
}

// ---------------------------------------------------------------- Part 3: the real curve
// Points are {x, y}; infinity is null.
export const REAL_ROOT = -Math.cbrt(B);                 // the vertex (-7^(1/3), 0)
export function realY(x) { const v = x * x * x + B; return v < 0 ? NaN : Math.sqrt(v); }
export function realNeg(p) { return p === null ? null : { x: p.x, y: -p.y }; }
// Chord-and-tangent data for P and Q: slope m, the third intersection, and the sum.
// Returns {vertical: true, sum: null} when the line is vertical (P = -Q, or doubling at y = 0).
export function realLine(p, q, eps = 1e-9) {
  let m;
  if (Math.abs(p.x - q.x) < eps) {
    if (Math.abs(p.y + q.y) < eps) return { vertical: true, x: p.x, sum: null, third: null, m: Infinity };
    m = 3 * p.x * p.x / (2 * p.y);
  } else {
    m = (q.y - p.y) / (q.x - p.x);
  }
  const x3 = m * m - p.x - q.x, y3 = m * (x3 - p.x) + p.y;   // third point, on the line
  return { vertical: false, m, c: p.y - m * p.x, third: { x: x3, y: y3 }, sum: { x: x3, y: -y3 } };
}
export function realAdd(p, q) {
  if (p === null) return q;
  if (q === null) return p;
  return realLine(p, q).sum;
}
export function realMul(k, p) {
  let acc = null;
  for (let i = 0; i < k; i++) acc = realAdd(acc, p);
  return acc;
}
// Arc-length sampling. The tangent field (2y, 3x^2) is integrated with RK4 from the vertex
// in both directions and each step is pulled back onto the curve, so the samples are evenly
// spaced and clean through the vertical tangent at y = 0 and the flat point at x = 0.
// Returns {xy: Float32Array(2*count), s: Float32Array(count), count}; index 0 is the far end
// of the lower branch, the middle index is the vertex, the last is the far end of the upper.
export function realCurveSample(half = 256, sMax = 8) {
  const count = 2 * half + 1, xy = new Float32Array(count * 2), s = new Float32Array(count);
  const h = sMax / half;
  const tx = (x, y) => { const a = 2 * y, b = 3 * x * x, n = Math.hypot(a, b) || 1; return [a / n, b / n]; };
  let x = REAL_ROOT, y = 0;
  xy[half * 2] = x; xy[half * 2 + 1] = 0; s[half] = 0;
  for (let i = 1; i <= half; i++) {
    // On the vertex the field is (0, 1): step up the upper branch.
    const k1 = i === 1 ? [0, 1] : tx(x, y);
    const k2 = tx(x + 0.5 * h * k1[0], y + 0.5 * h * k1[1]);
    const k3 = tx(x + 0.5 * h * k2[0], y + 0.5 * h * k2[1]);
    const k4 = tx(x + h * k3[0], y + h * k3[1]);
    x += h * (k1[0] + 2 * k2[0] + 2 * k3[0] + k4[0]) / 6;
    y += h * (k1[1] + 2 * k2[1] + 2 * k3[1] + k4[1]) / 6;
    for (let n = 0; n < 2; n++) {                       // Newton pull-back along the gradient
      const f = y * y - x * x * x - B, gx = -3 * x * x, gy = 2 * y, g2 = gx * gx + gy * gy || 1;
      x -= f * gx / g2; y -= f * gy / g2;
    }
    xy[(half + i) * 2] = x; xy[(half + i) * 2 + 1] = y; s[half + i] = i * h;
    xy[(half - i) * 2] = x; xy[(half - i) * 2 + 1] = -y; s[half - i] = -i * h;
  }
  return { xy, s, count, half, sMax };
}
// Point at signed arc length u in [-sMax, sMax] on a sample (linear interpolation). Writes into out.
export function realAtArc(sample, u, out) {
  const f = Math.min(sample.count - 1.0001, Math.max(0, (u / sample.sMax + 1) * sample.half));
  const i = Math.floor(f), a = f - i;
  out.x = sample.xy[i * 2] * (1 - a) + sample.xy[i * 2 + 2] * a;
  out.y = sample.xy[i * 2 + 1] * (1 - a) + sample.xy[i * 2 + 3] * a;
  return out;
}

// ---------------------------------------------------------------- Part 4: 256-bit display data
export const SECP = Object.freeze({
  p: 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEFFFFFC2Fn,
  n: 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141n,
  gx: 0x79BE667EF9DCBBAC55A06295CE870B07029BFCDB2DCE28D959F2815B16F81798n,
  gy: 0x483ADA7726A3C4655DA4FBFC0E1108A8FD17B448A68554199C47D08FFB10D4B8n,
  beta: 0x7AE96A2B657C07106E64479EAC3434E99CF0497512F58995C1396C28719501EEn,     // make_secp_beta_fe9
  lambda: 0x5363AD4CC05C30E0A5261C028812645A122E22EA20816678DF02967C1B23BD72n,   // k_secp_glv_lam
});
// The Fe9 layout: nine limbs, 29 bits each (the top limb holds 24), least significant first.
export function limbs29(v) {
  const out = []; let x = BigInt(v);
  for (let i = 0; i < 9; i++) { out.push(Number(x & 0x1FFFFFFFn)); x >>= 29n; }
  return out;
}
// GLV split of a 256-bit scalar: k = k1 + k2*lambda (mod n), |k1|, |k2| < 2^128.
export function glvSplit256(k) {
  const n = SECP.n;
  const a1 = 0x3086D221A7D46BCDE86C90E49284EB15n, b1 = -0xE4437ED6010E88286F547FA90ABFE4C3n;
  const a2 = 0x114CA50F7A8E2F3F657C1108D9D44CFD8n, b2 = a1;
  const rdiv = (a, b) => (2n * a + b) / (2n * b);
  const c1 = rdiv(b2 * k, n), c2 = rdiv(-b1 * k, n);
  return { k1: k - c1 * a1 - c2 * a2, k2: -c1 * b1 - c2 * b2 };
}
export function wnafBig(k, w) {
  const out = [], two = 1n << BigInt(w), half = two >> 1n; let sign = 1;
  if (k < 0n) { k = -k; sign = -1; }
  while (k > 0n) {
    if (k & 1n) { let d = k & (two - 1n); if (d >= half) d -= two; out.push(Number(d) * sign); k -= d; }
    else out.push(0);
    k >>= 1n;
  }
  return out;
}

// ---------------------------------------------------------------- self-check
// Runs once at load. A scene may rely on every fact asserted here.
export function selfCheck() {
  const pts = toyPoints(), mult = toyMultiples();
  const ok = (c, m) => { if (!c) throw new Error('math self-check: ' + m); };
  ok(pts.length === 66, 'point list');
  ok(mult[N] === null && mult.slice(1, N).every((q) => q !== null && toyOn(q)), 'walk closes');
  ok(fpow(BETA, 3) === 1 && BETA !== 1, 'beta');
  ok((LAMBDA * LAMBDA + LAMBDA + 1) % N === 0, 'lambda');
  ok(pts.every((q) => toyEq(toyPhi(q), toyMul(LAMBDA, q))), 'phi = [lambda]');
  for (let k = 0; k < N; k++) {
    const { k1, k2 } = glvSplitToy(k);
    ok(mod(k1 + k2 * LAMBDA, N) === k, 'split');
    let j = JAC_INF; for (let i = 0; i < k; i++) j = jacAddMixed(j, G);
    ok(toyEq(jacToAffine(j), mult[k]), 'jacobian add');
    ok(k === 0 || toyEq(jacToAffine(jacDbl(toJac(mult[k]))), toyMul(2 * k, G)), 'jacobian dbl');
  }
  const s = glvSplit256(SECP.gx % SECP.n);
  ok(((s.k1 + s.k2 * SECP.lambda - SECP.gx) % SECP.n) === 0n, 'split256');
  ok((s.k1 < 0n ? -s.k1 : s.k1) < (1n << 128n) && (s.k2 < 0n ? -s.k2 : s.k2) < (1n << 128n), 'split256 size');
  ok((SECP.beta ** 3n) % SECP.p === 1n, 'beta256');
  return true;
}
