// DOM overlays. Captions come from core/script.js and are driven by the engine as a pure
// function of time. Labels are small pieces of text pinned to a world position; a scene
// places the ones it wants on every update, and any label not placed that frame is hidden.
import * as THREE from '../../../../mars-3d/vendor/three.module.min.js';
import { smooth, seg } from './kit.js';

const FADE = 0.55;

export class Captions {
  constructor(root, chapters, cues) {
    this.items = [];
    for (const ch of chapters) {
      for (const cue of cues[ch.id] || []) {
        const el = document.createElement('div');
        el.className = 'cap cap-' + (cue.pos || 'bl');
        const add = (cls, text) => { if (!text) return; const d = document.createElement('div'); d.className = cls; d.textContent = text; el.appendChild(d); };
        add('cap-kicker', cue.kicker); add(cue.math ? 'cap-title cap-math' : 'cap-title', cue.title); add('cap-body', cue.body);
        el.style.opacity = '0'; el.style.visibility = 'hidden';
        root.appendChild(el);
        this.items.push({ el, ch, cue, t0: cue.t0, t1: cue.t1, shown: -1 });
      }
    }
  }
  // Scenes may retime a cue (never reword it) by exporting cueTimes: {key: [t0, t1]}.
  retime(chapterId, times) {
    for (const it of this.items) if (it.ch.id === chapterId && times[it.cue.key]) { it.t0 = times[it.cue.key][0]; it.t1 = times[it.cue.key][1]; }
  }
  // localOf(ch) returns the chapter's local time, or NaN when the chapter is not active.
  update(localOf) {
    for (const it of this.items) {
      const lt = localOf(it.ch);
      let o = 0, rise = 0;
      if (lt === lt && lt > it.t0 && lt < it.t1) {
        const a = smooth(seg(lt, it.t0, it.t0 + FADE));
        o = Math.min(a, 1 - smooth(seg(lt, it.t1 - FADE, it.t1)));
        rise = (1 - a) * 8;
      }
      const q = Math.round(o * 200) / 200;
      if (q !== it.shown) {
        it.shown = q;
        it.el.style.opacity = String(q);
        it.el.style.visibility = q > 0 ? 'visible' : 'hidden';
        it.el.style.setProperty('--rise', rise.toFixed(1) + 'px');
      }
    }
  }
}

const _v = new THREE.Vector3();
export class Labels {
  constructor(root) { this.root = root; this.pool = new Map(); this.frame = 0; this.w = 1; this.h = 1; }
  resize(w, h) { this.w = w; this.h = h; }
  begin() { this.frame++; }
  // Called through ctx.labels.put by a scene, every frame the label should be visible.
  //   key: unique within the scene. text: plain string. x, y, z: world position.
  //   opacity: 0..1 (the engine multiplies in the scene's cross-fade weight).
  //   style: optional constant object {cls: 'mono' | 'serif' | 'sans', anchor: 'c' | 'l' | 'r' | 't' | 'b',
  //          dx, dy (CSS pixels), color (CSS colour)}. Pass the same object each frame.
  put(camera, key, text, x, y, z, opacity, style) {
    let it = this.pool.get(key);
    if (!it) {
      const el = document.createElement('div');
      el.className = 'lbl';
      this.root.appendChild(el);
      it = { el, text: null, style: null, frame: 0, o: -1, x: NaN, y: NaN };
      this.pool.set(key, it);
    }
    it.frame = this.frame;
    if (it.text !== text) { it.text = text; it.el.textContent = text; }
    if (it.style !== style) {
      it.style = style;
      const s = style || {};
      it.el.className = 'lbl lbl-' + (s.cls || 'mono') + ' lbl-a' + (s.anchor || 'c');
      it.el.style.color = s.color || '';
    }
    _v.set(x, y, z).project(camera);
    const behind = _v.z > 1 || _v.z < -1;
    const o = behind ? 0 : Math.round(Math.max(0, Math.min(1, opacity)) * 100) / 100;
    if (o !== it.o) { it.o = o; it.el.style.opacity = String(o); it.el.style.visibility = o > 0 ? 'visible' : 'hidden'; }
    if (o > 0) {
      const s = style || {};
      const offsetScale = this.w < 720 ? Math.max(0.45, this.w / 900) : 1;
      const px = Math.round(((_v.x + 1) * 0.5 * this.w + (s.dx || 0) * offsetScale) * 2) / 2;
      const py = Math.round(((1 - _v.y) * 0.5 * this.h + (s.dy || 0) * offsetScale) * 2) / 2;
      if (px !== it.x || py !== it.y) { it.x = px; it.y = py; it.el.style.transform = 'translate3d(' + px + 'px,' + py + 'px,0)'; }
    }
  }
  end() {
    for (const it of this.pool.values()) {
      if (it.frame !== this.frame && it.o !== 0) { it.o = 0; it.el.style.opacity = '0'; it.el.style.visibility = 'hidden'; }
    }
  }
}
