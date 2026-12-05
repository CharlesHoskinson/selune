import { mount } from './core/explore.js';

const THEME_KEY = 'selune-theme';
const ICON_MOON =
  '<svg viewBox="0 0 16 16" aria-hidden="true"><path d="M13.5 9.8A5.8 5.8 0 1 1 6.2 2.5a4.8 4.8 0 0 0 7.3 7.3Z"/></svg>';
const ICON_SUN =
  '<svg viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="2.8"/><path d="M8 1.5v1.6M8 12.9v1.6M1.5 8h1.6M12.9 8h1.6M3.4 3.4l1.1 1.1M11.5 11.5l1.1 1.1M3.4 12.6l1.1-1.1M11.5 4.5l1.1-1.1"/></svg>';

function readSavedTheme() {
  try {
    const saved = window.localStorage.getItem(THEME_KEY);
    if (saved === 'midnight' || saved === 'vellum') return saved;
  } catch (_) {
    /* ignore storage restrictions */
  }
  return document.documentElement.getAttribute('data-theme') === 'vellum' ? 'vellum' : 'midnight';
}

function syncThemeButton(theme) {
  const btn = document.getElementById('theme-toggle');
  if (!btn) return;
  const isVellum = theme === 'vellum';
  btn.setAttribute('aria-pressed', String(isVellum));
  btn.setAttribute(
    'aria-label',
    isVellum ? 'Switch to Astral Midnight dark theme' : 'Switch to Celestial Vellum light theme'
  );
  btn.innerHTML = (isVellum ? ICON_MOON : ICON_SUN) + '<span>' + (isVellum ? 'Midnight' : 'Vellum') + '</span>';
}

function applyTheme(theme, persist) {
  const next = theme === 'vellum' ? 'vellum' : 'midnight';
  document.documentElement.setAttribute('data-theme', next);
  if (persist) {
    try {
      window.localStorage.setItem(THEME_KEY, next);
    } catch (_) {
      /* ignore storage restrictions */
    }
  }
  syncThemeButton(next);
}

applyTheme(readSavedTheme(), false);

const toggleBtn = document.getElementById('theme-toggle');
if (toggleBtn) {
  toggleBtn.addEventListener('click', () => {
    const cur = document.documentElement.getAttribute('data-theme') === 'vellum' ? 'vellum' : 'midnight';
    applyTheme(cur === 'vellum' ? 'midnight' : 'vellum', true);
  });
}

// Keep button label synced if another script or test mutates data-theme directly.
if (typeof MutationObserver === 'function') {
  new MutationObserver(() => {
    const cur = document.documentElement.getAttribute('data-theme') === 'vellum' ? 'vellum' : 'midnight';
    syncThemeButton(cur);
  }).observe(document.documentElement, { attributes: true, attributeFilter: ['data-theme'] });
}

mount(document).catch((e) => {
  console.error(e);
  (window.__film = window.__film || { errors: [] }).errors.push(String((e && e.stack) || e));
  const el = document.getElementById('film');
  if (el) el.classList.add('failed');
});
