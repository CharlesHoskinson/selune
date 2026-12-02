// Selûne palette (design/DESIGN.md: "Our Lady of Silver"; House of the Moon: white marble,
// deep sea-blue, moonglow aquamarine; Tears of Selûne: silver-aquamarine shards; Shar's Umbra:
// crimson eclipse). The film is moonlight: pale silver and pearl carry most of the frame, and
// the chromatic accents stay pale and rare (Moonlight Restraint Rule). Key names are semantic
// roles kept from the first cut so scenes need no edits; the values are what changed.
// The previous teal-forward values are in core/palette.js.teal-bak.
import * as THREE from '../../../../mars-3d/vendor/three.module.min.js';

export const palette = Object.freeze({
  surface: '#070B16',   // Nightgloom: the night sky
  surfaceLow: '#050811',
  teal: '#A8F9E7',      // moonglow, pale aquamarine: F_p, the curve, Silverfire
  sky: '#8CC8F0',       // sea-blue moonlight: construction lines, WebAssembly
  violet: '#C9B8FF',    // Tears of Selûne, pale amethyst: F_n, scalars, the endomorphism
  silver: '#DCE7F5',    // Argentum: axes, markers, OpenSSL lane
  amber: '#F2CC7A',     // waxing gold: the one thing still unexplained (R)
  umbra: '#FF758F',     // Shar's Umbra: a rejected check, a failure
  pearl: '#F6F8FF',     // full-moon white: a point that has just been settled
  text: '#F0F5FC',
  textDim: '#B8C8DF',
  outline: '#2A3E63',
});

// Linear-space THREE.Color instances, shared and read-only. Copy before you mutate.
export const colors = Object.freeze(Object.fromEntries(
  Object.entries(palette).map(([k, v]) => [k, new THREE.Color(v)])
));
