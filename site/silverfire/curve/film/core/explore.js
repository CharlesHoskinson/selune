// The "Explore an Elliptic Curve" page (explore.html): one film stage, sticky on the left, and
// a reading column of ten phases on the right (story/DECISION.md). The prose comes from
// content/*.html through the generated content/index.js (tools/build-content.mjs).
//
// Paragraph anchors: a block in a phase fragment may carry data-chapter="<id>" and
// data-t="<local seconds>". When it reaches the reading line the player shows that chapter
// at t, plays to the next anchor of the same chapter in the section (or to the chapter's
// end) and holds. A block without them inherits the previous block's anchor; the first
// blocks of a section default to the phase's first chapter at 0.
import { boot } from './engine.js';
import { CHAPTERS, EXTRA_CHAPTERS } from './script.js';
import CONTENT from '../content/index.js';

export const PHASES = [
  { id: 'phase-01', title: 'Where numbers wrap', chapters: ['fields'] },
  { id: 'phase-02', title: 'Which pairs belong', chapters: ['equalizer', 'curve'] },
  { id: 'phase-03', title: 'Adding points', chapters: ['group-law'] },
  { id: 'phase-04', title: 'A walk that closes', chapters: ['finite-field'] },
  { id: 'phase-05', title: 'The public key', chapters: ['keys'] },
  { id: 'phase-06', title: 'What the signer sends', chapters: ['sign'] },
  { id: 'phase-07', title: 'Checking the release', chapters: ['verify'], fork: true },
  { id: 'phase-08', title: 'Keeping division out of the walk', chapters: ['limbs-jacobian'], inside: true },
  { id: 'phase-09', title: 'Sharing the doublings', chapters: ['glv', 'ladder'], inside: true },
  { id: 'phase-10', title: 'The time for one check', chapters: ['race', 'resolve'], inside: true },
];
const INTRO = { id: 'intro', title: 'Explore an Elliptic Curve', chapters: ['verify'], intro: true };
const INSIDE = 'Inside the calculation';
const LARR = '←', RARR = '→';
const ALL = CHAPTERS.concat(EXTRA_CHAPTERS);
const chapterName = (id) => (ALL.find((c) => c.id === id) || { name: id }).name;
// Formulas never wrap: when one is wider than its box, its type shrinks to fit (down to 60 %).
function fitFormulas(root) {
  const fit = () => {
    for (const e of root.querySelectorAll('.eq')) {
      e.style.fontSize = '';
      const room = e.clientWidth - parseFloat(getComputedStyle(e).paddingLeft) - parseFloat(getComputedStyle(e).paddingRight);
      const need = Math.max(...[...(e.querySelectorAll('.eq-line').length ? e.querySelectorAll('.eq-line') : [e])].map((l) => l === e ? e.scrollWidth - (e.clientWidth - room) : l.scrollWidth));
      if (need > room + 0.5) e.style.fontSize = (Math.max(0.6, room / need) * parseFloat(getComputedStyle(e).fontSize)) + 'px';
    }
  };
  fit(); (document.fonts ? document.fonts.ready : Promise.resolve()).then(fit);
  addEventListener('resize', fit);
}
const durationOf = (id) => { const c = ALL.find((x) => x.id === id); return c ? c.end - c.start : 0; };

const h = (tag, attrs = {}, kids = []) => {
  const e = document.createElement(tag);
  for (const k in attrs) { if (k === 'text') e.textContent = attrs[k]; else if (k === 'html') e.innerHTML = attrs[k]; else e.setAttribute(k, attrs[k]); }
  for (const c of [].concat(kids)) if (c) e.appendChild(c);
  return e;
};

export async function mount(doc = document) {
  const reduced = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  const stage = doc.getElementById('film');
  const stageCol = doc.querySelector('.stage');
  const host = doc.querySelector('.phases');
  const indexList = doc.querySelector('.index ul');
  const btnPlay = doc.querySelector('.control-play'), btnReplay = doc.querySelector('.control-replay');
  const btnPrev = doc.querySelector('.control-prev'), btnNext = doc.querySelector('.control-next');
  const tabs = doc.querySelector('.chapter-tabs');

  // ---- assemble the sections
  const order = [INTRO].concat(PHASES);
  const sections = [];
  const beats = [];                 // every block of prose, in document order, with its anchor
  for (let i = 0; i < order.length; i++) {
    const ph = order[i];
    const sec = h('section', { id: ph.id, class: 'phase' + (ph.intro ? ' phase-intro' : '') + (ph.inside ? ' phase-inside' : ''), 'aria-labelledby': ph.id + '-h' });
    if (ph.intro) { const head = doc.querySelector('.page-header'); if (head) sec.appendChild(head); }
    const prose = h('div', { class: 'prose ex-prose', html: CONTENT[ph.id] || ('<h2>' + ph.title + '</h2>') });
    const h2 = prose.querySelector('h2'); if (h2) h2.id = ph.id + '-h';
    // brand hooks (brand/brand.css): the phase's moon on its heading, maths classes
    const num = PHASES.indexOf(ph) + 1;
    if (h2 && num > 0) { h2.classList.add('ex-h'); if (h2.classList.contains('math')) h2.classList.add('ex-h--plain'); h2.setAttribute('data-ex-phase', String(num)); }
    for (const e of prose.querySelectorAll('.eq')) e.classList.add('ex-eq');
    fitFormulas(prose);
    for (const e of prose.querySelectorAll('.m')) e.classList.add('ex-m');
    // the "Inside the calculation" note sits under the heading, not above it (no eyebrows)
    if (ph.inside) { const note = h('p', { class: 'phase-badge ex-note', text: INSIDE }); if (h2) h2.after(note); else sec.appendChild(note); }
    sec.appendChild(prose);
    if (ph.intro) {
      const ul = h('ul', { class: 'contents ex-toc' });
      for (const p of PHASES) ul.appendChild(h('li', { class: p.inside ? 'is-inside' : '' }, [h('a', { href: '#' + p.id, text: p.title, 'data-ex-phase': String(PHASES.indexOf(p) + 1) }), p.inside && !(PHASES[PHASES.indexOf(p) - 1] || {}).inside ? h('span', { class: 'contents-badge', text: INSIDE }) : null]));
      sec.appendChild(h('nav', { class: 'contents-nav', 'aria-label': 'Contents' }, ul));
    }
    if (ph.fork) {
      sec.appendChild(h('nav', { class: 'fork', 'aria-label': 'Where next' }, [
        h('a', { class: 'fork-option', href: '#phase-08' }, [h('span', { class: 'fork-label', text: 'Go inside the calculation' }), h('span', { class: 'fork-note', text: PHASES[7].title })]),
        h('a', { class: 'fork-option', href: '#phase-10' }, [h('span', { class: 'fork-label', text: 'Skip to the timing' }), h('span', { class: 'fork-note', text: PHASES[9].title })]),
      ]));
    }
    const prev = order[i - 1], next = order[i + 1];
    if (!ph.intro) {
      sec.appendChild(h('nav', { class: 'pager', 'aria-label': 'Previous and next' }, [
        prev ? h('a', { class: 'pager-prev', href: '#' + prev.id, rel: 'prev', text: LARR + ' ' + (prev.intro ? 'Introduction' : prev.title) }) : null,
        next ? h('a', { class: 'pager-next', href: '#' + next.id, rel: 'next', text: next.title + ' ' + RARR }) : null,
      ]));
    }
    host.appendChild(sec);
    sections.push({ ph, el: sec });
    let chapter = ph.chapters[0], t = 0;
    const list = [];
    for (const b of Array.from(prose.children)) {
      if (b.hasAttribute('data-chapter')) { chapter = b.getAttribute('data-chapter'); t = 0; }
      if (b.hasAttribute('data-t')) t = parseFloat(b.getAttribute('data-t')) || 0;
      list.push({ el: b, sec: ph, chapter, t, end: Infinity, key: ph.id + '|' + chapter + '|' + t });
    }
    if (!list.length) list.push({ el: sec, sec: ph, chapter, t: 0, end: Infinity, key: ph.id + '|' + chapter + '|0' });
    for (let k = 0; k < list.length; k++) {
      const b = list[k];
      for (let m = k + 1; m < list.length; m++) {
        const o = list[m];
        if (o.key === b.key) continue;
        if (o.chapter === b.chapter && o.t > b.t) b.end = o.t;
        break;
      }
      if (!isFinite(b.end)) b.end = durationOf(b.chapter);
      beats.push(b);
    }
    if (!ph.intro) {
      const a = h('a', { href: '#' + ph.id, 'data-name': ph.title, 'data-ex-phase': String(PHASES.indexOf(ph) + 1) }, h('span', { class: 'index-label', text: ph.title }));
      indexList.appendChild(h('li', { class: ph.inside ? 'is-inside' : '' }, a));
    }
  }

  // ---- closing: "Built with Silverfire". The Silverfire mark (scenes/silverfire-mark.js, makeMark)
  // is drawn by the film's resolve chapter, so this section anchors the stage there at the moment
  // the mark begins (local t = 4.6) and holds on it. It belongs to phase 10 for the index.
  {
    const close = h('section', { id: 'closing', class: 'ex-closing', 'aria-labelledby': 'closing-h' }, [
      h('div', { class: 'ex-divider', role: 'separator' }),
      h('h2', { id: 'closing-h', class: 'ex-h', text: 'Built with Silverfire' }),
      h('p', { class: 'ex-lede', text: 'secp256k1 ECDSA in MoonBit: native, WebAssembly, JavaScript.' }),
      h('nav', { class: 'ex-closing-links', 'aria-label': 'Continue exploring Selûne' }, [
        h('a', { href: '../index.html', text: 'Silverfire Overview' }),
        h('span', { class: 'ex-closing-sep', 'aria-hidden': 'true', text: '·' }),
        h('a', { href: '../../ecdsa-lab/index.html', text: 'ECDSA Lab' }),
        h('span', { class: 'ex-closing-sep', 'aria-hidden': 'true', text: '·' }),
        h('a', { href: '../../silverfire-cat/index.html', text: 'Category Studio' }),
      ]),
    ]);
    host.appendChild(close);
    beats.push({ el: close, sec: PHASES[9], chapter: 'resolve', t: 4.6, end: 13.4 /* hold on the finished mark, before the scene's fade-out at 13.7 */, key: 'closing|resolve|4.6' });
  }

  // ---- the player
  let film = null, cur = null, curSec = null, want = null;
  const setPlayIcon = () => {
    const p = !!(film && film.playing);
    btnPlay.classList.toggle('is-paused', !p);
    btnPlay.setAttribute('aria-label', p ? 'Pause' : 'Play');
  };
  function renderTabs(ph, chapter) {
    if (tabs.dataset.phase !== ph.id) {
      tabs.dataset.phase = ph.id;
      tabs.textContent = '';
      if (ph.chapters.length > 1) tabs.setAttribute('role', 'tablist'); else tabs.removeAttribute('role');
      for (const id of ph.chapters) {
        if (ph.chapters.length > 1) {
          const b = h('button', { type: 'button', role: 'tab', class: 'chapter-tab ex-tab', 'data-chapter': id, text: chapterName(id) });
          b.addEventListener('click', () => { cur = { sec: ph, chapter: id, t: 0, end: durationOf(id), key: 'tab|' + id }; apply(cur); });
          tabs.appendChild(b);
        } // a single-chapter phase shows no second name under the stage (brand review)
      }
    }
    for (const b of tabs.querySelectorAll('.chapter-tab')) {
      const on = b.dataset.chapter === chapter;
      b.setAttribute('aria-selected', on ? 'true' : 'false');
      b.tabIndex = on ? 0 : -1;
    }
  }
  function apply(beat) {
    renderTabs(beat.sec, beat.chapter);
    if (!film) { want = beat; return; }
    if (reduced) film.show(beat.chapter, film.posterOf(beat.chapter));
    else film.segment(beat.chapter, beat.t, beat.end);
    stage.setAttribute('aria-label', 'Animation: ' + chapterName(beat.chapter));
    setPlayIcon();
  }
  function activate(beat) {
    if (cur && cur.key === beat.key) return;
    cur = beat;
    if (curSec !== beat.sec) {
      curSec = beat.sec;
      for (const s of sections) s.el.classList.toggle('is-active', s.ph === beat.sec);
      for (const a of indexList.querySelectorAll('a')) a.setAttribute('aria-current', a.getAttribute('href') === '#' + beat.sec.id ? 'true' : 'false');
      const i = order.indexOf(beat.sec);
      btnPrev.disabled = i <= 0; btnNext.disabled = i >= order.length - 1;
    }
    apply(beat);
  }

  // ---- reading line: on wide screens 45 % down the viewport; on narrow ones, a third of the
  // way down the area below the sticky stage. A 1 px band there is the observer's root margin.
  const narrow = () => window.matchMedia('(max-width: 899px)').matches;
  let io = null;
  function line() {
    const vh = window.innerHeight;
    if (!narrow()) return Math.round(vh * 0.45);
    const b = stageCol.getBoundingClientRect().bottom;
    return Math.round(b + (vh - b) * 0.3);
  }
  function current() {
    const y = line();
    let best = beats[0];
    for (const b of beats) { if (b.el.getBoundingClientRect().top <= y) best = b; else break; }
    return best;
  }
  function observe() {
    if (io) io.disconnect();
    doc.documentElement.style.setProperty('--stage-h', Math.round(stageCol.getBoundingClientRect().height) + 'px');
    const y = line(), vh = window.innerHeight;
    io = new IntersectionObserver((entries) => {
      if (entries.some((e) => e.isIntersecting)) activate(current());
    }, { rootMargin: (-y) + 'px 0px ' + (-(vh - y - 1)) + 'px 0px' });
    for (const b of beats) io.observe(b.el);
    for (const s of sections) io.observe(s.el);     // the line may fall between short blocks
  }
  let rt = 0;
  window.addEventListener('resize', () => { clearTimeout(rt); rt = setTimeout(() => { observe(); activate(current()); }, 150); });

  // ---- controls
  const go = (delta) => {
    const i = Math.max(0, order.indexOf(curSec || INTRO));
    const n = order[Math.max(0, Math.min(order.length - 1, i + delta))];
    doc.getElementById(n.id).scrollIntoView({ behavior: reduced ? 'auto' : 'smooth', block: 'start' });
  };
  // Replay plays the current beat again, also under reduced motion (the reader asked for it).
  const replay = () => { if (!film || !cur) return; film.segment(cur.chapter, cur.t, cur.end); setPlayIcon(); };
  const toggle = () => {
    if (!film) return;
    if (film.playing) film.pause();
    else if (film.stopAt !== null && film.local >= film.stopAt - 1e-3) return replay();
    else if (film.stopAt === null) return replay();
    else film.play();
    setPlayIcon();
  };
  btnPlay.addEventListener('click', toggle);
  btnReplay.addEventListener('click', replay);
  btnPrev.addEventListener('click', () => go(-1));
  btnNext.addEventListener('click', () => go(1));
  window.addEventListener('keydown', (e) => {
    if (e.altKey || e.ctrlKey || e.metaKey || e.shiftKey) return;
    const tag = (e.target && e.target.tagName) || '';
    if (/INPUT|TEXTAREA|SELECT/.test(tag)) return;
    if (e.key === 'j' || e.key === 'ArrowRight') { go(1); e.preventDefault(); }
    else if (e.key === 'k' || e.key === 'ArrowLeft') { go(-1); e.preventDefault(); }
    else if (e.key === 'r') replay();
    else if (e.key === ' ' && e.target === stage) { toggle(); e.preventDefault(); }
  });

  // ---- start
  observe();
  activate(current());
  film = await boot(stage, { explore: true, chapter: (want || cur).chapter });
  await film.ready;
  if (reduced) film.pause();
  apply(want || cur); want = null;
  setInterval(setPlayIcon, 250);    // play stops by itself at the end of a beat
  window.__explore = { get beat() { return cur && { phase: cur.sec.id, chapter: cur.chapter, t: cur.t, end: cur.end }; }, sections: order.map((p) => p.id) };
  return film;
}
