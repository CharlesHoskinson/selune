// Chapter 9, "Measured" (89-103 s).
//
// What it shows, and what is computed:
//   One verification as four lanes: OpenSSL (silver), Silverfire native (teal), wasm-gc and wasm
//   (sky). Every pulse runs on one shared clock u (in microseconds of measured work), so lane i is
//   at clamp(u / time_i) of its length: speed is inversely proportional to the measured time. The
//   clock stops when the slowest Silverfire target arrives; OpenSSL is then about half way. The
//   lanes settle into bars of length time / time_OpenSSL (x86-64 group), with the times as static
//   labels. ARMv9 is a separate pair with its own baseline and its own scale. Signing: the native
//   and OpenSSL bars re-scale to the signing times (lengths only). JavaScript: four result marks
//   (native, wasm-gc, wasm, js) resolve to the R of math.toyVerify, computed once in init.
//   Every length comes from consts.TIMINGS; no number is typed here.
//
// Hand-off in:  CAM.FRONT, stage.toyPoints('grid') at opacity 0.35, stage.resultMark() default.
// Hand-off out: CAM.FRONT, empty frame (all at opacity 0 by local 13.6 s).
import { FatLine, GlowPoints, seg, smooth, smoother, window4, lerp, setPose, disposeTree } from '../core/kit.js';
import { toyVerify } from '../core/math.js';
import { CAM, TOY, TIMINGS, gridToWorld } from '../core/constants.js';
import { toyPoints as buildToyPoints, resultMark as buildResultMark } from '../core/stage.js';
import { palette, colors } from '../core/palette.js';

// ---- layout (world units on z = 0; CAM.FRONT shows about +-7.0 by +-3.97)
const XS = -3.3;                    // start of every lane (x86-64 baseline)
const L = 6.6;                      // lane length = one verification; the OpenSSL bar length
const LANE_Y0 = 2.0, LANE_DY = 0.52;
const ARM_Y0 = -0.68, ARM_DY = 0.42, ARM_L = L * 0.62; // the ARMv9 pair: its own baseline and scale
const BAR_W = 6, ARM_BAR_W = 4.5;

const ST_NAME = Object.freeze({ cls: 'mono', anchor: 'r', dx: -16 });
const ST_TIME = Object.freeze({ cls: 'mono', anchor: 'l', dx: 14, color: palette.textDim });
const ST_GROUP = Object.freeze({ cls: 'sans', anchor: 'l', dx: 0, dy: 0, color: palette.textDim });
const ST_MARK = Object.freeze({ cls: 'mono', anchor: 'b', dy: -14, color: palette.textDim });
const ST_R = Object.freeze({ cls: 'mono', anchor: 'l', dx: 22, color: palette.text });
const NAME_STYLES = [
  Object.freeze({ ...ST_NAME, color: palette.silver }), Object.freeze({ ...ST_NAME, color: palette.teal }),
  Object.freeze({ ...ST_NAME, color: palette.sky }), Object.freeze({ ...ST_NAME, color: palette.sky }),
];

const fmt = (us) => us.toFixed(2) + ' µs';

// The shared race clock: 0 -> 1 with eased ends and constant speed in between. Every pulse is a
// function of this one clock, so the ratio of any two speeds is fixed at every instant.
const RAMP = 0.14;
function clock(x) {
  x = x < 0 ? 0 : x > 1 ? 1 : x;
  const a = RAMP, n = 1 - a;                      // n: normaliser (area of the speed profile)
  if (x < a) return (x * x / (2 * a)) / n;
  if (x > 1 - a) { const y = 1 - x; return (n - y * y / (2 * a)) / n; }
  return (x - a / 2) / n;
}

export default {
  id: 'race', start: 89, end: 103,

  init(ctx) {
    const S = (ctx.shared = {});
    const g = (S.root = new ctx.THREE.Group());
    ctx.scene.add(g);
    const V = TIMINGS.x86.verify, SG = TIMINGS.x86.sign, A = TIMINGS.arm.verify;

    // Beats follow the captions.
    const cv = ctx.cue('verify'), ct = ctx.cue('twice'), cs = ctx.cue('sign'), cj = ctx.cue('js');
    S.cue = { v0: cv.t0, v1: cv.t1, t0: ct.t0, t1: ct.t1, s0: cs.t0, s1: cs.t1, j0: cj.t0, j1: cj.t1 };

    // ---- hand-off in
    S.toy = buildToyPoints('grid'); S.toy.opacity = 0.35;
    S.mark = buildResultMark();

    // ---- x86-64 lanes: 0 OpenSSL, 1 native, 2 wasm-gc, 3 wasm
    S.times = [V.openssl, V.native, V.wasmgc, V.wasm];
    S.uMax = Math.max(V.native, V.wasmgc, V.wasm);  // the clock stops when the last Silverfire target arrives
    S.laneCol = [palette.silver, palette.teal, palette.sky, palette.sky];
    S.names = ['OpenSSL ' + TIMINGS.opensslVersion, 'Silverfire native', 'wasm-gc', 'wasm'];
    S.timeTxt = S.times.map(fmt);
    S.y = [0, 1, 2, 3].map((i) => LANE_Y0 - i * LANE_DY);
    S.verifyLen = S.times.map((tm) => L * tm / V.openssl);
    S.signTimes = [SG.openssl, SG.native];
    S.signTxt = S.signTimes.map(fmt);
    S.signLen = [L * SG.openssl / SG.openssl, L * SG.native / SG.openssl];
    S.guide = []; S.trail = []; S.bar = [];
    for (let i = 0; i < 4; i++) {
      const gl = new FatLine(2, { color: S.laneCol[i], width: 1.2, opacity: 0, soft: 0.8 }).setSegment(XS, S.y[i], 0, XS + L, S.y[i], 0);
      const tr = new FatLine(2, { color: S.laneCol[i], width: 2.2, opacity: 0, soft: 0.7 });
      const br = new FatLine(2, { color: S.laneCol[i], width: BAR_W, opacity: 0, soft: 0.35 });
      S.guide.push(gl); S.trail.push(tr); S.bar.push(br); g.add(gl, tr, br);
    }
    S.pulse = new GlowPoints(4, { size: 20 });
    for (let i = 0; i < 4; i++) { S.pulse.setColor(i, new ctx.THREE.Color(S.laneCol[i])); S.pulse.setAlpha(i, 0); }
    S.pulse.commit();
    const yTop = S.y[0] + 0.3, yBot = S.y[3] - 0.3;
    S.base = new FatLine(2, { color: palette.silver, width: 1.3, opacity: 0, soft: 0.8 }).setSegment(XS, yTop, 0, XS, yBot, 0);
    S.finish = new FatLine(2, { color: palette.silver, width: 1.3, opacity: 0, soft: 0.8, dash: 9 }).setSegment(XS + L, yTop, 0, XS + L, yBot, 0);
    S.groupY = yTop + 0.12;

    // ---- ARMv9: native against OpenSSL on that host, its own baseline and scale
    S.armTimes = [A.openssl, A.native];
    S.armTxt = S.armTimes.map(fmt);
    S.armY = [ARM_Y0, ARM_Y0 - ARM_DY];
    S.armLen = S.armTimes.map((tm) => ARM_L * tm / A.openssl);
    S.armBar = [];
    for (let i = 0; i < 2; i++) {
      const br = new FatLine(2, { color: i ? palette.teal : palette.silver, width: ARM_BAR_W, opacity: 0, soft: 0.35 })
        .setSegment(XS, S.armY[i], 0, XS + S.armLen[i], S.armY[i], 0);
      S.armBar.push(br); g.add(br);
    }
    S.armBase = new FatLine(2, { color: palette.silver, width: 1.3, opacity: 0, soft: 0.8 })
      .setSegment(XS, S.armY[0] + 0.24, 0, XS, S.armY[1] - 0.24, 0);
    S.armGroupY = S.armY[0] + 0.36;

    // ---- JavaScript: one toy verification, computed once, R shown for all four targets
    const ver = toyVerify(TOY.Q, TOY.z, TOY.r, TOY.s, TOY.w);
    const v = new ctx.THREE.Vector3();
    gridToWorld(ver.R[0], ver.R[1], v);
    S.rx = v.x; S.ry = v.y;
    S.rTxt = 'R = (' + ver.R[0] + ', ' + ver.R[1] + ')';
    S.tgtNames = ['native', 'wasm-gc', 'wasm', 'js'];
    S.tgtX = [-2.1, -0.7, 0.7, 2.1].map((dx) => S.rx + dx);
    S.tgtY = S.ry + 2.3;
    S.tgt = new GlowPoints(4, { size: 18 });
    const tcol = [colors.teal, colors.sky, colors.sky, colors.silver];
    for (let i = 0; i < 4; i++) { S.tgt.setColor(i, tcol[i]); S.tgt.setAlpha(i, 0); S.tgt.setPos(i, S.tgtX[i], S.tgtY, 0); }
    S.tgt.commit();
    S.tie = [];
    for (let i = 0; i < 4; i++) {
      const tie = new FatLine(2, { color: palette.sky, width: 1.2, opacity: 0, soft: 0.8 }).setSegment(S.tgtX[i], S.tgtY, 0, S.rx, S.ry, 0);
      S.tie.push(tie); g.add(tie);
    }

    g.add(S.base, S.finish, S.armBase, S.toy, S.pulse, S.tgt, S.mark);
  },

  update(ctx, t) {
    const S = ctx.shared, C = S.cue;
    setPose(ctx.camera, CAM.FRONT);
    // On narrow portrait viewports, give asymmetric room for left lane names ("Silverfire native")
    // and right microsecond figures so zero labels clip past the viewport edge.
    const vw = ctx.viewport.w;
    if (vw < 640) {
      const leftPad = 128, rightPad = 80;
      const barPx = Math.max(120, vw - leftPad - rightPad);
      const halfW = (vw * 0.5) / (barPx / L);
      const baseHalfW = Math.tan(ctx.camera.fov * Math.PI / 360) * CAM.FRONT.pos[2] * ctx.viewport.aspect;
      const z = CAM.FRONT.pos[2] * Math.max(1, halfW / Math.max(0.1, baseHalfW));
      const lookX = ((vw * 0.5) - (leftPad + barPx * 0.5)) / (barPx / L);
      ctx.camera.position.set(lookX, 0, z);
      ctx.camera.lookAt(lookX, 0, 0);
      ctx.camera.updateMatrixWorld();
    }

    // ---- hand-off in: the lattice and R withdraw; R returns for the JavaScript beat
    S.toy.opacity = 0.35 * (1 - smooth(seg(t, 0.1, 0.9)));
    const rIn = smooth(seg(t, C.j0 + 1.0, C.j0 + 1.6));             // the four marks have merged
    const allOut = 1 - smooth(seg(t, C.j1 - 0.6, C.j1));           // empty frame by the end of the js cue
    S.mark.opacity = Math.max(1 - smooth(seg(t, 0.1, 0.9)), rIn * allOut);

    // ---- one verification: lanes draw on, pulses race on one clock
    const lanesIn = smooth(seg(t, C.v0 - 0.2, C.v0 + 0.7));
    const r0 = C.v0 + 0.8, r1 = C.v1 - 0.4;                          // the race
    const u = S.uMax * clock((t - r0) / (r1 - r0));                 // microseconds of work done
    const settle = smoother(seg(t, C.v1, C.v1 + 0.9));               // lanes become bars
    const raceShow = lanesIn * (1 - smooth(seg(t, C.v1 + 0.1, C.v1 + 0.8)));
    const x86Out = 1 - smooth(seg(t, C.t1 - 0.2, C.t1 + 0.4));       // wasm lanes leave before signing
    const keepOut = 1 - smooth(seg(t, C.s1 - 0.3, C.s1 + 0.3));      // native and OpenSSL leave after signing
    const toSign = smoother(seg(t, C.s0 + 0.1, C.s0 + 1.0));
    const start = seg(t, r0 - 0.05, r0 + 0.1);

    for (let i = 0; i < 4; i++) {
      const y = S.y[i];
      const k = Math.min(1, u / S.times[i]);                         // clamp(t * L / time)
      const px = XS + L * k;
      S.guide[i].draw(0, lanesIn);
      const keep = i < 2 ? keepOut : x86Out;
      S.guide[i].opacity = 0.16 * lanesIn * (1 - smooth(seg(t, C.v1 + 0.2, C.v1 + 1.0)) * 0.6) * x86Out;
      S.trail[i].setSegment(XS, y, 0, Math.max(px, XS + 1e-4), y, 0);
      S.trail[i].opacity = 0.75 * raceShow * start;
      S.pulse.setPos(i, px, y, 0);
      // an arrived pulse holds bright; the one still running dims a little when the clock stops
      const done = k >= 1 ? 1 : 0.7 + 0.3 * (1 - smooth(seg(t, r1, r1 + 0.4)));
      S.pulse.setAlpha(i, raceShow * start * done);
      // bars: verification lengths, and for native and OpenSSL the signing lengths after toSign
      const len = i < 2 ? lerp(S.verifyLen[i], S.signLen[i], toSign) : S.verifyLen[i];
      S.bar[i].setSegment(XS, y, 0, XS + len, y, 0).draw(0, settle);
      S.bar[i].opacity = (i ? 0.85 : 0.55) * smooth(seg(t, C.v1, C.v1 + 0.3)) * keep;
      // labels: lane names; measured verification times, then settled signing times
      ctx.labels.put('n' + i, S.names[i], XS, y, 0, lanesIn * keep, NAME_STYLES[i]);
      const timeShow = smooth(seg(t, C.v1 + 0.8, C.v1 + 1.3)) * (i < 2 ? 1 - smooth(seg(t, C.s0 - 0.4, C.s0 + 0.1)) : x86Out);
      ctx.labels.put('t' + i, S.timeTxt[i], XS + S.verifyLen[i], y, 0, timeShow, ST_TIME);
      if (i < 2) {
        const signTimeShow = smooth(seg(t, C.s0 + 0.85, C.s0 + 1.25)) * keepOut;
        ctx.labels.put('st' + i, S.signTxt[i], XS + S.signLen[i], y, 0, signTimeShow, ST_TIME);
      }
    }
    S.pulse.commit('pa');
    S.base.opacity = 0.35 * lanesIn * keepOut;
    // the baseline shortens to the two remaining lanes for signing
    S.base.draw(0, lanesIn * (1 - 0.62 * smoother(seg(t, C.t1 - 0.1, C.s0 + 0.6))));
    S.finish.opacity = 0.32 * lanesIn * (1 - smooth(seg(t, C.v1, C.v1 + 0.6)));
    // the group label says what is being timed: verify, then sign once the bars switch
    ctx.labels.put('x86', 'x86-64 · verify', XS, S.groupY, 0, lanesIn * keepOut * (1 - toSign), ST_GROUP);
    ctx.labels.put('x86s', 'x86-64 · sign', XS, S.groupY, 0, lanesIn * keepOut * toSign, ST_GROUP);

    // ---- ARMv9: its own pair, its own baseline
    const armIn = smoother(seg(t, C.t0 + 0.7, C.t0 + 1.6));
    const armShow = smooth(seg(t, C.t0 + 0.5, C.t0 + 1.0)) * x86Out;
    S.armBase.opacity = 0.35 * armShow; S.armBase.draw(0, armShow);
    for (let i = 0; i < 2; i++) {
      S.armBar[i].draw(0, armIn);
      S.armBar[i].opacity = (i ? 0.8 : 0.5) * armShow;
      ctx.labels.put('an' + i, S.names[i], XS, S.armY[i], 0, armShow, NAME_STYLES[i]);
      ctx.labels.put('at' + i, S.armTxt[i], XS + S.armLen[i], S.armY[i], 0, smooth(seg(t, C.t0 + 1.4, C.t0 + 1.9)) * x86Out, ST_TIME);
    }
    ctx.labels.put('arm', 'ARMv9 · verify', XS, S.armGroupY, 0, armShow, ST_GROUP);

    // ---- JavaScript: four targets, one answer
    const marksIn = smooth(seg(t, C.j0 - 0.1, C.j0 + 0.5));
    const travel = smoother(seg(t, C.j0 + 0.5, C.j0 + 1.4));
    for (let i = 0; i < 4; i++) {
      const x = lerp(S.tgtX[i], S.rx, travel), y = lerp(S.tgtY, S.ry, travel);
      S.tgt.setPos(i, x, y, 0);
      S.tgt.setAlpha(i, marksIn * (1 - smooth(seg(t, C.j0 + 1.25, C.j0 + 1.6))));
      S.tie[i].draw(0, travel);
      S.tie[i].opacity = 0.32 * marksIn * (1 - smooth(seg(t, C.j0 + 1.3, C.j0 + 1.9)));
      ctx.labels.put('m' + i, S.tgtNames[i], S.tgtX[i], S.tgtY, 0, marksIn * (1 - smooth(seg(t, C.j0 + 0.5, C.j0 + 1.0))), ST_MARK);
    }
    S.tgt.commit('pa');
    ctx.labels.put('r', S.rTxt, S.rx, S.ry, 0, rIn * allOut, ST_R);
  },

  dispose(ctx) {
    disposeTree(ctx.shared.root);
    ctx.scene.remove(ctx.shared.root);
  },
};
