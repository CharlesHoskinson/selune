import { boot } from './core/engine.js';

boot(document.getElementById('film')).catch((e) => {
  console.error(e);
  (window.__film = window.__film || { errors: [] }).errors.push(String((e && e.stack) || e));
  const el = document.getElementById('film');
  if (el) el.classList.add('failed');
});
