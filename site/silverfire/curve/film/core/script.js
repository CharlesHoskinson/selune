// The film's timeline and every word that appears as a caption. Only the director edits
// this file. A scene reads its cue times with ctx.cue(key) and may ask the director to move
// one; it never changes the text. Times inside a chapter are local seconds.
export const DURATION = 118;
export const XFADE = 1.2;          // cross-dissolve centred on each boundary

export const CHAPTERS = [
  { n: 1, id: 'fields', file: '01-fields.js', start: 0, end: 10, name: 'Fields' },
  { n: 2, id: 'equalizer', file: '02-equalizer.js', start: 10, end: 21, name: 'Two maps' },
  { n: 3, id: 'curve', file: '03-curve.js', start: 21, end: 32, name: 'Curve' },
  { n: 4, id: 'group-law', file: '04-group-law.js', start: 32, end: 44, name: 'Adding points' },
  { n: 5, id: 'finite-field', file: '05-finite-field.js', start: 44, end: 55, name: 'Finite field' },
  { n: 6, id: 'limbs-jacobian', file: '06-limbs-jacobian.js', start: 55, end: 66, name: 'Storage' },
  { n: 7, id: 'glv', file: '07-glv.js', start: 66, end: 77, name: 'Split' },
  { n: 8, id: 'ladder', file: '08-ladder.js', start: 77, end: 89, name: 'Ladder' },
  { n: 9, id: 'race', file: '09-race.js', start: 89, end: 103, name: 'Timing' },
  { n: 10, id: 'resolve', file: '10-resolve.js', start: 103, end: 118, name: 'Silverfire' },
];

// Chapters that exist only in the explore page (explore.html), not in the film timeline.
// Their start/end are a private time range past the film; in explore mode the engine loops
// each chapter's own range, so local time runs 0..(end - start) as usual.
export const EXTRA_CHAPTERS = [
  { n: 11, id: 'keys', file: '11-keys.js', start: 200, end: 212, name: 'Keys' },
  { n: 12, id: 'sign', file: '12-sign.js', start: 212, end: 224, name: 'Signing' },
  { n: 13, id: 'verify', file: '13-verify.js', start: 224, end: 236, name: 'Verifying' },
];

// Reading order of the explore page.
export const EXPLORE_ORDER = ['fields', 'equalizer', 'curve', 'group-law', 'finite-field', 'keys', 'sign', 'verify',
  'limbs-jacobian', 'glv', 'ladder', 'race', 'resolve'];

// pos: 'bl' bottom left (default), 'center'. kicker is the small label above the title.
// math: true sets the title in Inter, because Cinzel has no lower case and x, y, r, k need theirs.
export const CUES = {
  'fields': [
    { key: 'field', t0: 0.6, t1: 3.6, kicker: 'Fields', title: 'A field', body: 'Numbers that add, multiply and divide, and wrap around at a prime.' },
    { key: 'two', t0: 4.0, t1: 6.9, kicker: 'Fields', title: 'Two fields, two types', body: 'Coordinates live in Fₚ, scalars in Fₙ. At toy size: p\u00A0=\u00A079, n\u00A0=\u00A067.' },
    { key: 'apart', t0: 7.1, t1: 9.6, kicker: 'Fields', body: 'Reduce, then add. Or add, then reduce. The answers differ, so the compiler keeps the two apart.' },
  ],
  'equalizer': [
    { key: 'maps', t0: 0.8, t1: 4.8, kicker: 'Equalizer', title: 'Two maps on one plane', body: 'One sends (x, y) to y². The other sends it to x³ + 7.' },
    { key: 'agree', t0: 5.2, t1: 10.4, kicker: 'Equalizer', title: 'Where they agree', body: 'The curve is every point where the two maps are equal.' },
  ],
  'curve': [
    { key: 'equation', t0: 0.8, t1: 5.0, kicker: 'Curve', math: true, title: 'y² = x³ + 7', body: 'A pair of numbers becomes a point only by passing this equation, once, where it enters the code.' },
    { key: 'points', t0: 5.5, t1: 10.4, kicker: 'Curve', body: 'From there on the code handles points, not pairs of numbers.' },
  ],
  'group-law': [
    { key: 'chord', t0: 0.6, t1: 4.4, kicker: 'Group law', title: 'Chord', body: 'A line through two points meets the curve once more. Reflect that point: it is P + Q.' },
    { key: 'tangent', t0: 4.8, t1: 8.4, kicker: 'Group law', title: 'Tangent', body: 'When the two points meet, the chord becomes the tangent. The result is 2P.' },
    { key: 'identity', t0: 8.8, t1: 11.6, kicker: 'Group law', body: 'Add a point to its mirror image: the line meets no third point. The sum is the identity, O.' },
  ],
  'finite-field': [
    { key: 'modp', t0: 0.6, t1: 4.8, kicker: 'Finite field', title: 'The same law, modulo a prime', body: 'Over F₇₉ the curve is a scatter of points. The formulas do not change.' },
    { key: 'walk', t0: 5.2, t1: 10.4, kicker: 'Finite field', math: true, title: 'k · G', body: 'Add G to itself, again and again. The walk visits every point, then closes.' },
  ],
  'limbs-jacobian': [
    { key: 'limbs', t0: 0.6, t1: 5.0, kicker: 'Representation', title: 'Nine limbs of 29 bits', body: 'A 256-bit coordinate sits in nine machine words. Spare bits in each word let carries wait.' },
    { key: 'jacobian', t0: 5.4, t1: 10.4, kicker: 'Representation', title: 'Jacobian coordinates', body: 'A point becomes a ray (X : Y : Z). Doubling and adding need no division.' },
  ],
  'glv': [
    { key: 'phi', t0: 0.6, t1: 5.0, kicker: 'Endomorphism', math: true, title: 'φ(x, y) = (βx, y)', body: 'One field multiplication sends a point to λ times itself.' },
    { key: 'split', t0: 5.4, t1: 10.4, kicker: 'Endomorphism', title: 'Two halves', body: 'A 256-bit scalar splits into two 128-bit halves: k = k₁ + k₂·λ.' },
  ],
  'ladder': [
    { key: 'wnaf', t0: 0.6, t1: 4.2, kicker: 'Ladder', title: 'Signed windows', body: 'Each half is rewritten in sparse signed digits. Most positions cost nothing.' },
    { key: 'straus', t0: 4.6, t1: 8.4, kicker: 'Ladder', title: 'Four scalars, one ladder', body: 'G, φ(G), Q and φ(Q) share every doubling. The G tables are built in advance; the Q tables share one inversion.' },
    { key: 'rcheck', t0: 8.8, t1: 11.6, kicker: 'Ladder', math: true, title: 'X = r · Z²', body: 'The last comparison stays in Jacobian form. No inversion at the end either.' },
  ],
  'race': [
    { key: 'verify', t0: 0.6, t1: 4.4, kicker: 'Measured', title: 'One verification', body: 'Silverfire, native and WebAssembly, against OpenSSL 3.6.5 on the same x86-64 machine.' },
    { key: 'twice', t0: 4.7, t1: 7.7, kicker: 'Measured', title: 'About 2× faster', body: 'Portable MoonBit: no assembly, no SIMD, no SHA instructions.' },
    { key: 'sign', t0: 8.0, t1: 10.8, kicker: 'Measured', title: 'Signing in constant time', body: 'A fixed comb and complete addition formulas: no secret branch, no secret index. Ahead of OpenSSL, self-check and journal entry included.' },
    { key: 'js', t0: 11.1, t1: 13.6, kicker: 'Measured', title: 'JavaScript, the fourth target', body: 'Same source, same answer, bit for bit. Shown for agreement, not for speed.' },
  ],
  'resolve': [
    { key: 'algebra', t0: 0.7, t1: 4.4, kicker: 'Silverfire', title: 'Algebra first', body: 'The structure fixes what a point is. The engine only changes how it is stored.' },
  ],
};
