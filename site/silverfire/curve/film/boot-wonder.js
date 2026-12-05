import { boot } from './core/engine.js';

window.addEventListener('keydown', (e) => {
  if (e.key === 'Escape' && !e.altKey && !e.ctrlKey && !e.metaKey) {
    window.location.href = './index.html';
  }
});

boot(document.getElementById('film'), { wonder: true }).catch((e) => {
  console.error(e);
  (window.__film = window.__film || { errors: [] }).errors.push(String((e && e.stack) || e));
  const el = document.getElementById('film');
  if (el) el.classList.add('failed');
});
