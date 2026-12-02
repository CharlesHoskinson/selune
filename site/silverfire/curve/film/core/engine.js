// One renderer, one clock, one seekable timeline. Scenes are pure functions of time:
// the engine may call update() with any t in any order.
//
// URL parameters:
//   ?t=SECONDS  start at this time        ?pause=1  do not advance
//   ?post=0     skip the post chain       ?ui=0     hide the controls
//   ?dpr=N      force the pixel ratio     ?only=N   render chapter N alone (no cross-fade partner)
// window.__film: {ready (Promise), t, playing, seek(t), play(), pause(), errors[], chapters, duration}
import * as THREE from '../../../../mars-3d/vendor/three.module.min.js';
import { palette, colors } from './palette.js';
import * as math from './math.js';
import * as kit from './kit.js';
import * as stage from './stage.js';
import * as consts from './constants.js';
import { CHAPTERS, EXTRA_CHAPTERS, EXPLORE_ORDER, CUES, DURATION, XFADE } from './script.js';
import { Captions, Labels } from './captions.js';

const params = new URLSearchParams(location.search);
const num = (k, d) => (params.has(k) && isFinite(parseFloat(params.get(k))) ? parseFloat(params.get(k)) : d);
const errors = [];
function report(where, e) {
  const msg = where + ': ' + (e && e.stack ? e.stack : e);
  errors.push(msg);
  console.error(msg);
}

// Explore mode (boot(host, {explore: true}) or ?chapter=ID): every chapter, including the
// explore-only ones, is loaded; exactly one is shown at a time and its own range loops.
// ?chapter=ID selects it at load, and then ?t= is LOCAL seconds inside that chapter.
// window.__film.show(id) switches chapter at run time. Captions are not drawn in explore mode.
export async function boot(host, opts = {}) {
  const explore = !!opts.explore || params.has('chapter');
  // Wonder mode (boot(host, {wonder: true}) or ?wonder=1): every chapter in the story order of the
  // explore page, laid end to end with long dissolves, looping, with no labels, captions or controls.
  const wonder = !explore && (!!opts.wonder || params.get('wonder') === '1');
  const XF = wonder ? 2.4 : XFADE;
  let LIST = explore ? CHAPTERS.concat(EXTRA_CHAPTERS) : CHAPTERS;
  let DUR = DURATION;
  if (wonder) {
    const all = CHAPTERS.concat(EXTRA_CHAPTERS);
    let at = 0;
    LIST = EXPLORE_ORDER.map((id, i) => { const c = all.find((x) => x.id === id); const d = c.end - c.start; const r = { ...c, n: i + 1, start: at, end: at + d }; at += d; return r; });
    DUR = at;
  }
  let focus = 0;
  math.selfCheck();
  const canvas = host.querySelector('canvas');
  const reduced = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  const usePostParam = params.get('post') !== '0';
  const only = num('only', 0);

  const renderer = new THREE.WebGLRenderer({ canvas, antialias: !usePostParam, alpha: false, powerPreference: 'high-performance' });
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  renderer.setClearColor(colors.surface, 1);
  renderer.autoClear = true;
  let post = null;
  if (usePostParam) {
    // Loaded on demand and guarded: post.js is being worked on by another animator, and a
    // broken copy must not stop the film. ?post=0 skips it entirely.
    try { const m = await import('./post.js'); post = new m.Post(renderer); if (!post.ok) post = null; } catch (e) { report('core/post.js', e); post = null; }
  }

  const captions = new Captions(host.querySelector('.captions'), CHAPTERS, CUES);
  const labels = new Labels(host.querySelector('.labels'));
  const viewport = { w: 1, h: 1, aspect: 1, dpr: 1 };

  // ---- scenes
  const slots = [];
  for (const ch of LIST) {
    const slot = { ch, mod: null, ctx: null, ok: false, weight: 0, local: NaN };
    slots.push(slot);
    if (only && ch.n !== only) continue;          // ?only=N: the other scenes are not even loaded
    try {
      const m = await import('../scenes/' + ch.file);
      const mod = m.default || m;
      if (mod.id !== ch.id || mod.start !== ch.start || mod.end !== ch.end) {
        console.warn('scene ' + ch.file + ': id/start/end differ from core/script.js; the script wins');
      }
      const scene = new THREE.Scene();
      const camera = new THREE.PerspectiveCamera(consts.CAM.FRONT.fov, 1, 0.1, 200);
      kit.setPose(camera, consts.CAM.FRONT);
      const cues = Object.fromEntries((CUES[ch.id] || []).map((c) => [c.key, c]));
      if (mod.cueTimes) {
        captions.retime(ch.id, mod.cueTimes);
        for (const k in mod.cueTimes) if (cues[k]) cues[k] = { ...cues[k], t0: mod.cueTimes[k][0], t1: mod.cueTimes[k][1] };
      }
      const ctx = {
        THREE, scene, camera, renderer, palette, colors, math, kit, stage, consts, viewport,
        chapter: ch, duration: ch.end - ch.start, xfade: XFADE, reducedMotion: reduced,
        fade: 0,
        cue: (key) => cues[key],
        // 0..1 presence of a cue at local time lt, with the same fades the caption uses.
        cueLevel: (key, lt) => { const c = cues[key]; return c ? kit.window4(lt, c.t0, c.t0 + 0.55, c.t1 - 0.55, c.t1) : 0; },
        labels: {
          put: (key, text, x, y, z, opacity, style) => labels.put(camera, ch.id + ':' + key, text, x, y, z, (opacity === undefined ? 1 : opacity) * ctx.fade, style),
        },
        shared: {},     // free scratch space for the scene itself
      };
      slot.mod = mod; slot.ctx = ctx;
      // Explore page: local time of a still frame for reduced motion (default export or named export).
      slot.poster = typeof mod.poster === 'number' ? mod.poster : (typeof m.poster === 'number' ? m.poster : null);
      await mod.init(ctx);
      slot.ok = true;
    } catch (e) { report('scene ' + ch.file + ' init', e); }
  }

  // ---- size
  function resize() {
    const w = Math.max(1, host.clientWidth), h = Math.max(1, host.clientHeight);
    const dpr = Math.min(num('dpr', window.devicePixelRatio || 1), 2);
    renderer.setPixelRatio(dpr);
    renderer.setSize(w, h, false);
    const bw = renderer.domElement.width, bh = renderer.domElement.height;
    const aspect = w / h;
    viewport.w = w; viewport.h = h; viewport.aspect = aspect; viewport.dpr = dpr;
    kit.uResolution.value.set(bw, bh);
    kit.uPx.value = Math.max(0.65 * dpr, Math.min(bh / 1080, bw / 1920));
    host.style.setProperty('--u', Math.min(h / 1080, w / 1920).toFixed(4));
    labels.resize(w, h);
    if (post) post.setSize(bw, bh);
    const portraitLift = (!explore && !wonder && aspect < 1) ? Math.round(h * 0.11) : 0;
    for (const s of slots) {
      if (!s.ctx) continue;
      const cam = s.ctx.camera;
      cam.aspect = aspect;
      const baseFov = (cam.userData && typeof cam.userData.baseFov === 'number') ? cam.userData.baseFov : consts.CAM.FRONT.fov;
      cam.fov = kit.effectiveFov(baseFov, aspect);
      if (portraitLift > 0) cam.setViewOffset(w, h, 0, portraitLift, w, h);
      else if (cam.view && cam.view.enabled) cam.clearViewOffset();
      cam.updateProjectionMatrix();
      if (s.ok && s.mod.resize) { try { s.mod.resize(s.ctx); } catch (e) { report('scene ' + s.ch.file + ' resize', e); } }
    }
    dirty = true;
  }

  // ---- time
  const defaultT = (!explore && reduced && !params.has('t')) ? 5.8 : 0;
  let t = ((num('t', defaultT) % DUR) + DUR) % DUR;
  if (explore) {
    const want = LIST.find((c) => c.id === (params.get('chapter') || opts.chapter)) || LIST[0];
    focus = want.n;
    t = want.start + Math.max(0, Math.min(want.end - want.start - 1e-3, num('t', 0)));
  }
  const focusCh = () => LIST.find((c) => c.n === focus);
  let playing = params.get('pause') !== '1' && !reduced;
  let last = 0, dirty = true;
  let stopAt = null;                // explore: local time at which play stops and holds (null: loop)

  // Weight and local time of a chapter at time t, with the 10 -> 1 wrap.
  function place(slot, time) {
    if (explore) {
      if (slot.ch.n !== focus) { slot.weight = 0; slot.local = NaN; return; }
      slot.weight = 1; slot.local = time - slot.ch.start; return;
    }
    const { start, end } = slot.ch, h = XF / 2;
    let tt = time;
    if (tt < start - h) tt += DUR; else if (tt > end + h) tt -= DUR;
    if (tt < start - h || tt > end + h) { slot.weight = 0; slot.local = NaN; return; }
    slot.local = tt - start;
    slot.weight = Math.min(kit.smooth((tt - (start - h)) / XF), kit.smooth(((end + h) - tt) / XF));
    if (only) { slot.weight = slot.ch.n === only ? 1 : 0; if (slot.ch.n !== only) slot.local = NaN; }
  }

  const active = [];
  function frame() {
    active.length = 0;
    for (const s of slots) { place(s, t); if (s.ok && s.weight > 0) active.push(s); }
    active.sort((a, b) => b.weight - a.weight);
    if (active.length > 2) active.length = 2;
    labels.begin();
    for (const s of active) {
      s.ctx.fade = s.weight;
      try { s.mod.update(s.ctx, s.local, t); } catch (e) { report('scene ' + s.ch.file + ' update', e); s.ok = false; }
    }
    labels.end();
    if (!explore && !wonder) captions.update((ch) => slots[ch.n - 1].local);
    if (post) {
      const a = active[0], b = active[1];
      for (let i = 0; i < 2; i++) {
        const s = i === 0 ? a : b, target = i === 0 ? post.targetA : post.targetB;
        if (!s || !s.ok) continue;
        renderer.setRenderTarget(target); renderer.clear();
        renderer.render(s.ctx.scene, s.ctx.camera);
      }
      const wa = a && a.ok ? a.weight : 0, wb = b && b.ok ? b.weight : 0;
      if (wa + wb === 0) { renderer.setRenderTarget(post.targetA); renderer.clear(); }
      post.render(wa + wb === 0 ? 1 : wa, wb, t);
    } else {
      renderer.setRenderTarget(null); renderer.clear();
      if (active[0] && active[0].ok) renderer.render(active[0].ctx.scene, active[0].ctx.camera);
    }
    ui.sync();
  }

  function loop(now) {
    requestAnimationFrame(loop);
    const dt = Math.min(0.1, Math.max(0, (now - last) / 1000)); last = now;
    if (playing) {
      if (explore) {
        const c = focusCh(); t += dt;
        if (stopAt !== null && t >= c.start + stopAt) { t = c.start + stopAt; playing = false; }
        else if (t >= c.end) t = c.start + ((t - c.start) % (c.end - c.start));
      }
      else t = (t + dt) % DUR;
      dirty = true;
    }
    if (dirty) { dirty = false; frame(); }
  }

  // ---- controls
  const ui = makeUI(host, explore, {
    get t() { return t; }, get playing() { return playing; },
    seek(v) { t = ((v % DUR) + DUR) % DUR; dirty = true; },
    toggle() { playing = !playing; dirty = true; },
  });
  if (params.get('ui') === '0' || explore) host.classList.add('no-ui');
  if (explore) host.classList.add('explore');
  if (wonder) host.classList.add('wonder');

  const film = {
    get t() { return t; }, get playing() { return playing; },
    seek(v) {
      if (explore) { const c = focusCh(); t = c.start + Math.max(0, Math.min(c.end - c.start - 1e-3, v)); }
      else t = ((v % DUR) + DUR) % DUR;
      // twice: some scenes place labels before they pose the camera, so a jump needs one settling frame
      frame(); frame();
    },
    // Explore mode only: show chapter id from local time lt (default 0), keep play state.
    show(id, lt = 0) {
      const c = LIST.find((x) => x.id === id); if (!c || !explore) return false;
      focus = c.n; t = c.start + Math.max(0, Math.min(c.end - c.start - 1e-3, lt)); stopAt = null; frame(); frame(); return true;
    },
    // Explore mode only: show chapter id at local t0 and play to local t1 (default: the end), then hold.
    segment(id, t0 = 0, t1 = Infinity) {
      if (!film.show(id, t0)) return false;
      const c = focusCh(); stopAt = Math.max(0, Math.min(c.end - c.start - 1e-3, t1)); playing = true; return true;
    },
    get local() { return explore ? t - focusCh().start : t; },
    get stopAt() { return stopAt; },
    get chapter() { return explore ? focusCh().id : null; },
    // Local time of chapter id's still frame: the scene's poster, else the middle.
    posterOf(id) { const s = slots.find((x) => x.ch.id === id); if (!s) return 0; return s.poster != null ? s.poster : (s.ch.end - s.ch.start) / 2; },
    explore, list: LIST,
    play() { playing = true; }, pause() { playing = false; },
    errors, chapters: CHAPTERS, duration: DUR, post, renderer, slots,
    ready: null,
  };
  window.__film = film;
  window.addEventListener('resize', resize);
  if (window.ResizeObserver) new ResizeObserver(resize).observe(host);
  window.addEventListener('pagehide', () => {
    for (const s of slots) if (s.mod && s.mod.dispose && s.ctx) { try { s.mod.dispose(s.ctx); } catch (e) { /* closing */ } }
    if (post) post.dispose();
    renderer.dispose();
  });

  resize();
  film.ready = (document.fonts ? document.fonts.ready : Promise.resolve()).then(() => {
    frame();
    host.classList.add('ready');
    requestAnimationFrame((now) => { last = now; requestAnimationFrame(loop); });
    return true;
  });
  return film;
}

// Minimal transport: play/pause, a scrubber with chapter marks, the chapter name.
function makeUI(host, explore, api) {
  const bar = host.querySelector('.transport');
  const btn = bar.querySelector('.tp-play'), track = bar.querySelector('.tp-track');
  const fill = bar.querySelector('.tp-fill'), name = bar.querySelector('.tp-name'), marks = bar.querySelector('.tp-marks');
  for (const ch of CHAPTERS) {
    if (ch.start === 0) continue;
    const m = document.createElement('i'); m.style.left = (ch.start / DURATION * 100) + '%'; marks.appendChild(m);
  }
  btn.addEventListener('click', () => api.toggle());
  let drag = false, idle = 0;
  const at = (e) => { const r = track.getBoundingClientRect(); api.seek(Math.max(0, Math.min(0.9999, (e.clientX - r.left) / r.width)) * DURATION); };
  track.addEventListener('pointerdown', (e) => { drag = true; track.setPointerCapture(e.pointerId); at(e); });
  track.addEventListener('pointermove', (e) => { if (drag) at(e); });
  track.addEventListener('pointerup', () => { drag = false; });
  track.addEventListener('keydown', (e) => {
    if (e.key === 'ArrowRight') { api.seek(api.t + 2); e.preventDefault(); }
    if (e.key === 'ArrowLeft') { api.seek(api.t - 2); e.preventDefault(); }
  });
  // In explore mode the page (core/explore.js) owns the keyboard; the film-mode seek would
  // also leave the focused chapter's time range.
  if (!explore) window.addEventListener('keydown', (e) => {
    if (e.target === track || e.target === btn) return;
    if (e.key === ' ') { api.toggle(); e.preventDefault(); }
    if (e.key === 'ArrowRight') api.seek(api.t + 2);
    if (e.key === 'ArrowLeft') api.seek(api.t - 2);
  });
  const wake = () => { host.classList.remove('idle'); clearTimeout(idle); idle = setTimeout(() => { if (api.playing) host.classList.add('idle'); }, 2600); };
  host.addEventListener('pointermove', wake); host.addEventListener('pointerdown', wake); host.addEventListener('keydown', wake);
  wake();
  let wasPlaying = null, wasName = '', wasPct = -1;
  return {
    sync() {
      if (api.playing !== wasPlaying) {
        wasPlaying = api.playing;
        btn.setAttribute('aria-label', wasPlaying ? 'Pause' : 'Play');
        btn.classList.toggle('is-playing', wasPlaying);
        if (!wasPlaying) host.classList.remove('idle');
      }
      const pct = Math.round(api.t / DURATION * 2000) / 20;
      if (pct !== wasPct) { wasPct = pct; fill.style.width = pct + '%'; track.setAttribute('aria-valuenow', String(Math.round(api.t))); }
      let n = '';
      for (const ch of CHAPTERS) if (api.t >= ch.start && api.t < ch.end) n = ch.name;
      if (n !== wasName) { wasName = n; name.textContent = n; }
    },
  };
}
