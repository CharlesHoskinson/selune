/**
 * Selûne Documentation Site — Interactive Controller (ES Module, Zero Dependencies)
 * - Astral Midnight / Celestial Vellum theme toggle persisted in localStorage
 * - Unified token-matching search across global dropdown (#site-search) & tools.html
 * - Semantic <ul aria-label="Search results"> with Tab/Enter/Arrow/Escape focus return
 * - Auto-reveal hidden/filtered rows when following a search result on tools.html
 * - Dynamic header height tracking (ResizeObserver -> --selune-header-h)
 * - Collapsible mobile TOC (<details class="mobile-toc">) after page intro
 * - Reading-line scrollspy with aria-current="location" (zero stale highlights)
 * - Recoverable Copy buttons verifying execCommand fallback + live status announcements
 * - Normalized 16x16 (1.5px stroke) geometric inline SVG icons ([data-icon])
 */

const THEME_KEY = "selune-theme";

/* Crisp 16x16, 1.5px-stroke geometric SVGs matching DESIGN.md astrolabe grammar */
const ICONS = {
  astrolabe:
    '<svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="6"/><circle cx="8" cy="8" r="2.5"/><path d="M8 1v2M8 13v2M1 8h2M13 8h2"/></svg>',
  moon:
    '<svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true"><path d="M13.5 9.8A5.8 5.8 0 1 1 6.2 2.5a4.8 4.8 0 0 0 7.3 7.3Z"/></svg>',
  sun:
    '<svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="2.8"/><path d="M8 1.5v1.6M8 12.9v1.6M1.5 8h1.6M12.9 8h1.6M3.4 3.4l1.1 1.1M11.5 11.5l1.1 1.1M3.4 12.6l1.1-1.1M11.5 4.5l1.1-1.1"/></svg>',
  star:
    '<svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true"><path d="M8 2l1.6 4.4L14 8l-4.4 1.6L8 14l-1.6-4.4L2 8l4.4-1.6Z"/></svg>',
  shield:
    '<svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true"><path d="M8 2l5 2v4c0 3-2 5.2-5 6-3-.8-5-3-5-6V4l5-2Z"/><path d="M6 8.2l1.3 1.3 2.7-2.8"/></svg>',
  proof:
    '<svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true"><path d="M2.5 4h11M2.5 8h6.5M2.5 12h4.5"/><path d="M9.8 11l1.5 1.5 2.7-2.8"/></svg>',
  search:
    '<svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true"><circle cx="7.2" cy="7.2" r="4.7"/><path d="M13.8 13.8l-3-3"/></svg>',
  copy:
    '<svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true"><rect x="6" y="6" width="7.5" height="7.5" rx="1.4"/><path d="M3.5 10H3a1.4 1.4 0 0 1-1.4-1.4V3A1.4 1.4 0 0 1 3 1.6h5.6A1.4 1.4 0 0 1 10 3v.5"/></svg>',
  check:
    '<svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true"><path d="M3.2 8.5l3 3 6.6-6.8"/></svg>',
  play:
    '<svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true"><polygon points="4.5,3 13,8 4.5,13"/></svg>',
  terminal:
    '<svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true"><rect x="2" y="2.8" width="12" height="10.4" rx="1.5"/><path d="M4.8 6l2.2 2-2.2 2M8.2 10h3"/></svg>',
  layers:
    '<svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true"><polygon points="8,2 14,5.5 8,9 2,5.5"/><path d="M2 8.5L8 12l6-3.5M2 11.2L8 14.5l6-3.3"/></svg>',
  git:
    '<svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true"><circle cx="4.2" cy="4.2" r="1.7"/><circle cx="11.8" cy="4.2" r="1.7"/><circle cx="4.2" cy="11.8" r="1.7"/><path d="M4.2 5.9v4.2M11.8 5.9c0 2.6-2 3.3-7.6 3.3"/></svg>',
  external:
    '<svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true"><path d="M9.5 2.5h4v4M6.8 9.2l6.7-6.7M12.5 9.2v3.3a1 1 0 0 1-1 1h-8a1 1 0 0 1-1-1v-8a1 1 0 0 1 1-1h3.3"/></svg>',
  filter:
    '<svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true"><path d="M2 3.2h12l-4.6 5.2v3.6l-2.8 1.2V8.4L2 3.2Z"/></svg>',
  menu:
    '<svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true"><path d="M2.5 4.5h11M2.5 8h11M2.5 11.5h11"/></svg>',
  chevron:
    '<svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true"><path d="M4.5 6.2L8 9.8l3.5-3.6"/></svg>',
};

function hydrateIcons(root = document) {
  root.querySelectorAll("[data-icon]").forEach((el) => {
    const key = el.getAttribute("data-icon");
    if (key && ICONS[key] && !el.querySelector("svg")) {
      el.innerHTML = ICONS[key];
    }
  });

  // Normalize all inline .icon SVGs (including authored glyphs) to 16x16 and uniform 1.5px stroke
  root.querySelectorAll(".icon svg").forEach((svg) => {
    svg.setAttribute("width", "16");
    svg.setAttribute("height", "16");
    if (svg.getAttribute("viewBox") !== "0 0 16 16") {
      svg.querySelectorAll("path, circle, rect, line, polyline, polygon").forEach((node) => {
        if (!node.getAttribute("vector-effect")) {
          node.setAttribute("vector-effect", "non-scaling-stroke");
        }
      });
    }
  });
}

/* ==========================================================================
   Accessible Live Status Announcer
   ========================================================================== */
function announceStatus(message) {
  let el = document.getElementById("site-live-status");
  if (!el) {
    el = document.createElement("div");
    el.id = "site-live-status";
    el.className = "sr-only";
    el.setAttribute("role", "status");
    el.setAttribute("aria-live", "polite");
    el.setAttribute("aria-atomic", "true");
    document.body.appendChild(el);
  }
  el.textContent = "";
  if (typeof requestAnimationFrame === "function") {
    requestAnimationFrame(() => {
      el.textContent = message;
    });
  } else {
    el.textContent = message;
  }
}

/* ==========================================================================
   Dynamic Header Height & Scroll Offset (ResizeObserver)
   ========================================================================== */
let currentHeaderHeight = 64;
let scrollspyRefresh = null;

function initHeaderOffset() {
  const header = document.querySelector(".site-header");
  if (!header) return;

  const update = () => {
    const h = Math.ceil(header.getBoundingClientRect().height);
    if (h > 0 && h !== currentHeaderHeight) {
      currentHeaderHeight = h;
      document.documentElement.style.setProperty("--selune-header-h", `${h}px`);
      if (scrollspyRefresh) scrollspyRefresh();
    } else if (h > 0) {
      document.documentElement.style.setProperty("--selune-header-h", `${h}px`);
    }
  };

  update();
  if ("ResizeObserver" in window) {
    const ro = new ResizeObserver(update);
    ro.observe(header);
  }
  window.addEventListener("resize", update, { passive: true });
}

/* ==========================================================================
   Theme Switcher (Astral Midnight <-> Celestial Vellum)
   ========================================================================== */
function getInitialTheme() {
  try {
    const saved = localStorage.getItem(THEME_KEY);
    if (saved === "midnight" || saved === "vellum") return saved;
  } catch (_) {
    /* ignore storage errors */
  }
  const attr = document.documentElement.getAttribute("data-theme");
  return attr === "vellum" ? "vellum" : "midnight";
}

function applyTheme(theme) {
  const next = theme === "vellum" ? "vellum" : "midnight";
  document.documentElement.setAttribute("data-theme", next);
  try {
    localStorage.setItem(THEME_KEY, next);
  } catch (_) {
    /* ignore */
  }
  const btn = document.getElementById("theme-toggle");
  if (btn) {
    const isLight = next === "vellum";
    btn.setAttribute("aria-pressed", String(isLight));
    btn.setAttribute(
      "aria-label",
      isLight ? "Switch to Astral Midnight dark theme" : "Switch to Celestial Vellum light theme"
    );
    btn.innerHTML = `<span class="icon">${isLight ? ICONS.moon : ICONS.sun}</span><span>${
      isLight ? "Midnight" : "Vellum"
    }</span>`;
  }
}

function initThemeToggle() {
  applyTheme(getInitialTheme());
  const btn = document.getElementById("theme-toggle");
  if (btn) {
    btn.addEventListener("click", () => {
      const current = document.documentElement.getAttribute("data-theme") || "midnight";
      applyTheme(current === "midnight" ? "vellum" : "midnight");
    });
  }
}

/* ==========================================================================
   Unified Catalog Loader & Token-Matching Scorer
   ========================================================================== */
let cachedCatalog = null;
let catalogById = new Map();

async function loadCatalog() {
  if (cachedCatalog !== null) return cachedCatalog;
  try {
    const mod = await import("../data/catalog.js");
    const items = mod.CATALOG || mod.TOOLS || mod.default || [];
    cachedCatalog = Array.isArray(items) ? items : [];
  } catch (_) {
    cachedCatalog = [];
  }
  catalogById = new Map();
  for (const item of cachedCatalog) {
    if (item && item.id) catalogById.set(String(item.id), item);
  }
  return cachedCatalog;
}

function escapeHtml(str) {
  return String(str ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

function normalizeText(str) {
  return String(str ?? "")
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .toLowerCase();
}

function tokenizeQuery(query) {
  const norm = normalizeText(query).trim();
  return norm ? norm.split(/\s+/).filter(Boolean) : [];
}

/**
 * Single unified token-matching scorer used for BOTH the global search dropdown
 * and the tools.html catalog filter so multi-word queries (e.g. "git replay")
 * and doc queries (e.g. "selunecraft") match identically everywhere.
 */
function scoreEntry(entry, tokens) {
  if (!tokens || tokens.length === 0) return 1;

  const id = normalizeText(entry.id || "");
  const name = normalizeText(entry.name || entry.title || entry.id || "");
  const pkg = normalizeText(entry.pkg || "");
  const cat = normalizeText(entry.category || entry.group || "");
  const tier = normalizeText(entry.tier || "");
  const trust = normalizeText(entry.trust || "");
  const summary = normalizeText(entry.summary || "");
  const prob = normalizeText(entry.problem || entry.problemSolved || "");
  const how = normalizeText(entry.how || entry.howItWorks || "");
  const cmd = normalizeText(entry.command || entry.usage || "");
  const href = normalizeText(entry.href || "");
  const tags = Array.isArray(entry.tags) ? normalizeText(entry.tags.join(" ")) : "";
  const haystack = `${id} ${name} ${pkg} ${cat} ${tier} ${trust} ${summary} ${prob} ${how} ${cmd} ${href} ${tags}`;

  let score = 0;
  for (const tok of tokens) {
    if (name === tok || id === tok) score += 100;
    else if (name.startsWith(tok) || id.startsWith(tok)) score += 60;
    else if (name.includes(tok) || pkg.includes(tok)) score += 35;
    else if (cat.includes(tok) || tags.includes(tok) || tier.includes(tok) || href.includes(tok)) score += 20;
    else if (cmd.includes(tok)) score += 15;
    else if (haystack.includes(tok)) score += 8;
    else return 0;
  }
  return score;
}

function entryFromDomElement(el) {
  const id = el.id || "";
  if (id && catalogById.has(id)) {
    return catalogById.get(id);
  }
  const heading = el.querySelector("h3, h2")?.textContent || "";
  const summary = el.querySelector("p")?.textContent || "";
  const details = Array.from(el.querySelectorAll("dd"))
    .map((d) => d.textContent || "")
    .join(" ");
  const cmd = el.querySelector(".cmd-row code")?.textContent || "";
  const badges = Array.from(el.querySelectorAll(".badge"))
    .map((b) => b.textContent || "")
    .join(" ");
  return {
    id,
    name: heading,
    category: el.getAttribute("data-category") || "",
    summary,
    howItWorks: details,
    usage: cmd,
    tags: badges ? badges.split(/\s+/) : [],
  };
}

function isToolsPagePath() {
  const p = window.location.pathname;
  return p.endsWith("/tools.html") || p === "tools.html" || document.body?.dataset?.page === "tools";
}

function getCatalogCountElements() {
  const els = [];
  const a = document.getElementById("catalog-count");
  const b = document.getElementById("tool-count");
  if (a) els.push(a);
  if (b && b !== a) els.push(b);
  return els;
}

function ensureLiveCountAttributes() {
  for (const el of getCatalogCountElements()) {
    el.setAttribute("role", "status");
    el.setAttribute("aria-live", "polite");
    el.setAttribute("aria-atomic", "true");
  }
}

/* ==========================================================================
   Category Filter Chips ([data-filter]) & Row Reveal on tools.html
   ========================================================================== */
let activeFilter = "all";

function syncFilterChipButtons(nextCategory) {
  document.querySelectorAll("[data-filter]").forEach((btn) => {
    const val = btn.getAttribute("data-filter") || "all";
    const on = val.toLowerCase() === String(nextCategory).toLowerCase();
    btn.classList.toggle("active", on);
    btn.setAttribute("aria-pressed", String(on));
  });
}

function filterToolsPage(nextCategory, searchText) {
  if (nextCategory !== null && nextCategory !== undefined) {
    activeFilter = nextCategory;
    syncFilterChipButtons(activeFilter);
  }
  const qRaw =
    searchText !== undefined
      ? searchText
      : document.getElementById("site-search")?.value || "";
  const tokens = tokenizeQuery(qRaw);

  const items = document.querySelectorAll("[data-category]");
  if (items.length === 0) return;

  ensureLiveCountAttributes();

  let visible = 0;
  items.forEach((el) => {
    const cat = normalizeText(el.getAttribute("data-category") || "");
    const activeNorm = normalizeText(activeFilter);
    const catOk =
      activeNorm === "all" || cat === activeNorm || cat.split(/\s+/).includes(activeNorm);
    const entry = entryFromDomElement(el);
    const textOk = tokens.length === 0 || scoreEntry(entry, tokens) > 0;
    const show = catOk && textOk;
    el.classList.toggle("hidden-by-filter", !show);
    if (show) visible++;
  });

  const label = `${visible} of ${items.length}`;
  for (const counter of getCatalogCountElements()) {
    counter.textContent = label;
  }

  const emptyEl = document.getElementById("tools-empty");
  if (emptyEl) emptyEl.classList.toggle("hidden-by-filter", visible > 0);
}

function revealToolById(targetId, { updateHash = true } = {}) {
  if (!targetId) return false;
  const target = document.getElementById(targetId);
  if (!target) return false;

  if (target.hasAttribute("data-category")) {
    // Reset category filter if target is hidden or a category filter is active
    if (activeFilter !== "all" || target.classList.contains("hidden-by-filter")) {
      filterToolsPage("all");
    }
    // If the active search query still hides this target, clear search so the row is guaranteed visible
    if (target.classList.contains("hidden-by-filter")) {
      const searchInput = document.getElementById("site-search");
      if (searchInput) searchInput.value = "";
      filterToolsPage("all", "");
    }
  }

  if (updateHash && window.location.hash !== `#${targetId}`) {
    try {
      history.pushState(null, "", `#${targetId}`);
    } catch (_) {
      window.location.hash = `#${targetId}`;
    }
  }

  const reduced = window.matchMedia?.("(prefers-reduced-motion: reduce)")?.matches;
  target.scrollIntoView({ behavior: reduced ? "auto" : "smooth", block: "start" });

  // Brief visual & focus highlight
  target.classList.remove("search-target-flash");
  void target.offsetWidth;
  target.classList.add("search-target-flash");
  if (!target.hasAttribute("tabindex")) {
    target.setAttribute("tabindex", "-1");
  }
  target.focus({ preventScroll: true });
  setTimeout(() => target.classList.remove("search-target-flash"), 1800);
  return true;
}

function initFilters() {
  ensureLiveCountAttributes();
  const buttons = document.querySelectorAll("[data-filter]");
  if (buttons.length === 0) return;

  buttons.forEach((btn) => {
    btn.addEventListener("click", () => {
      const filterVal = btn.getAttribute("data-filter") || "all";
      filterToolsPage(filterVal);
    });
  });

  // Load catalog immediately on tools.html so DOM rows share exact CATALOG metadata/tags
  loadCatalog().then(() => {
    filterToolsPage(activeFilter);
    if (window.location.hash.length > 1) {
      const id = decodeURIComponent(window.location.hash.slice(1));
      revealToolById(id, { updateHash: false });
    }
  });

  filterToolsPage("all", "");

  window.addEventListener("hashchange", () => {
    if (window.location.hash.length > 1) {
      const id = decodeURIComponent(window.location.hash.slice(1));
      revealToolById(id, { updateHash: false });
    }
  });
}

/* ==========================================================================
   Global Search Dropdown (#site-search + #search-results)
   ========================================================================== */
function initSearch() {
  const input = document.getElementById("site-search");
  const resultsEl = document.getElementById("search-results");
  if (!input || !resultsEl) return;

  // Anchor #search-results directly to .header-controls so mobile dropdown spans full controls row
  const controls = input.closest(".header-controls");
  if (controls && resultsEl.parentElement !== controls) {
    controls.appendChild(resultsEl);
  }

  // Replace legacy role="listbox" wrapper around links with semantic <ul aria-label="Search results">
  const isNativeList = resultsEl.tagName.toLowerCase() === "ul";
  resultsEl.removeAttribute("role");
  if (isNativeList) {
    if (!resultsEl.getAttribute("aria-label")) {
      resultsEl.setAttribute("aria-label", "Search results");
    }
  } else {
    resultsEl.removeAttribute("aria-label");
  }
  resultsEl.hidden = true;
  input.setAttribute("aria-controls", "search-results");
  input.setAttribute("aria-expanded", "false");

  const isToolsPage = isToolsPagePath();

  function closeResults() {
    resultsEl.classList.remove("open");
    resultsEl.hidden = true;
    input.setAttribute("aria-expanded", "false");
  }

  function openResults() {
    resultsEl.hidden = false;
    resultsEl.classList.add("open");
    input.setAttribute("aria-expanded", "true");
  }

  function getResultLinks() {
    return Array.from(resultsEl.querySelectorAll(".search-result-item"));
  }

  async function renderResults(query) {
    const tokens = tokenizeQuery(query);
    if (tokens.length === 0) {
      resultsEl.innerHTML = "";
      closeResults();
      if (isToolsPage) filterToolsPage(null, "");
      return;
    }

    const items = await loadCatalog();
    const ranked = items
      .map((item) => ({ item, score: scoreEntry(item, tokens) }))
      .filter((r) => r.score > 0)
      .sort((a, b) => b.score - a.score)
      .slice(0, 12);

    if (isToolsPage) {
      filterToolsPage(null, query);
    }

    if (ranked.length === 0) {
      const emptyMsg = `No matching tools or docs for "${escapeHtml(
        query.trim()
      )}". Try <code>git replay</code>, <code>moon prove</code>, <code>mars</code>, or <code>selunecraft</code>.`;
      resultsEl.innerHTML = isNativeList
        ? `<li class="search-empty" role="status" aria-live="polite">${emptyMsg}</li>`
        : `<div class="search-empty" role="status" aria-live="polite">${emptyMsg}</div>`;
      openResults();
      return;
    }

    const listItems = ranked
      .map(({ item }) => {
        const id = item.id || "";
        const href = item.href || (id ? `tools.html#${encodeURIComponent(id)}` : "tools.html");
        const title = item.name || item.title || id;
        const cat = item.category || item.group || "doc";
        const desc = item.summary || item.problem || item.problemSolved || "";
        return `<li><a class="search-result-item" href="${escapeHtml(href)}" data-result-id="${escapeHtml(id)}">
          <div class="search-result-title">
            <span>${escapeHtml(title)}</span>
            <span class="badge">${escapeHtml(cat)}</span>
          </div>
          <div class="search-result-meta">${escapeHtml(desc)}</div>
        </a></li>`;
      })
      .join("");

    resultsEl.innerHTML = isNativeList
      ? listItems
      : `<ul class="search-results-list" aria-label="Search results">${listItems}</ul>`;
    openResults();
  }

  // Clicking a result targeting an anchor on the current page reveals hidden/filtered rows cleanly
  resultsEl.addEventListener("click", (e) => {
    const link = e.target.closest("a.search-result-item");
    if (!link) return;
    const rawHref = link.getAttribute("href") || "";
    try {
      const resolved = new URL(rawHref, window.location.href);
      if (resolved.pathname === window.location.pathname && resolved.hash.length > 1) {
        const targetId = decodeURIComponent(resolved.hash.slice(1));
        if (document.getElementById(targetId)) {
          e.preventDefault();
          closeResults();
          revealToolById(targetId, { updateHash: true });
          return;
        }
      }
    } catch (_) {
      /* allow default navigation */
    }
    closeResults();
  });

  input.addEventListener("input", () => {
    renderResults(input.value);
  });

  input.addEventListener("focus", () => {
    if (input.value.trim()) renderResults(input.value);
  });

  input.addEventListener("keydown", (e) => {
    if (e.key === "ArrowDown" && resultsEl.classList.contains("open")) {
      const links = getResultLinks();
      if (links.length > 0) {
        e.preventDefault();
        links[0].focus();
      }
    }
  });

  resultsEl.addEventListener("keydown", (e) => {
    const links = getResultLinks();
    const idx = links.indexOf(document.activeElement);
    if (e.key === "ArrowDown" && links.length > 0) {
      e.preventDefault();
      links[(idx + 1) % links.length].focus();
    } else if (e.key === "ArrowUp" && links.length > 0) {
      e.preventDefault();
      if (idx <= 0) input.focus();
      else links[idx - 1].focus();
    } else if (e.key === "Escape") {
      e.preventDefault();
      closeResults();
      input.focus();
    }
  });

  document.addEventListener("keydown", (e) => {
    const active = document.activeElement;
    const tag = (active?.tagName || "").toLowerCase();
    const isEditable = tag === "input" || tag === "textarea" || tag === "select" || active?.isContentEditable;
    if (e.key === "/" && !isEditable) {
      e.preventDefault();
      input.focus();
      input.select();
    } else if (e.key === "Escape") {
      if (resultsEl.classList.contains("open") || resultsEl.contains(active)) {
        e.preventDefault();
        closeResults();
        input.focus();
      }
    }
  });

  document.addEventListener("click", (e) => {
    if (!resultsEl.contains(e.target) && e.target !== input) {
      closeResults();
    }
  });

  document.addEventListener("focusin", (e) => {
    if (resultsEl.classList.contains("open") && !resultsEl.contains(e.target) && e.target !== input) {
      closeResults();
    }
  });
}

/* ==========================================================================
   Recoverable One-Click Code Copy Buttons
   ========================================================================== */
async function copyText(text) {
  if (navigator.clipboard && typeof navigator.clipboard.writeText === "function") {
    try {
      await navigator.clipboard.writeText(text);
      return true;
    } catch (_) {
      /* Fall back to execCommand below before reporting failure */
    }
  }
  const ta = document.createElement("textarea");
  ta.value = text;
  ta.setAttribute("readonly", "");
  ta.style.position = "fixed";
  ta.style.top = "-9999px";
  ta.style.left = "-9999px";
  ta.style.opacity = "0";
  document.body.appendChild(ta);
  ta.focus();
  ta.select();
  let ok = false;
  try {
    ok = Boolean(document.execCommand("copy"));
  } catch (_) {
    ok = false;
  } finally {
    document.body.removeChild(ta);
  }
  return ok;
}

function bindCopyButton(btn, getTextFn) {
  if (!btn.dataset.origHtml) {
    btn.dataset.origHtml = btn.innerHTML;
  }

  btn.addEventListener("click", async () => {
    const txt = getTextFn();
    if (!txt) return;
    if (btn._copyTimer) {
      clearTimeout(btn._copyTimer);
      btn._copyTimer = null;
    }

    const ok = await copyText(txt);
    if (ok) {
      btn.classList.remove("copy-failed");
      btn.classList.add("copied");
      btn.innerHTML = `<span class="icon">${ICONS.check}</span><span>Copied</span>`;
      announceStatus("Copied");
    } else {
      btn.classList.remove("copied");
      btn.classList.add("copy-failed");
      btn.innerHTML = `<span class="icon">${ICONS.copy}</span><span>Copy failed</span>`;
      announceStatus("Copy failed");
    }

    btn._copyTimer = setTimeout(() => {
      btn.classList.remove("copied", "copy-failed");
      btn.innerHTML = btn.dataset.origHtml;
      btn._copyTimer = null;
    }, 1800);
  });
}

function initCopyButtons() {
  // Bind explicit .copy-btn buttons authored in HTML
  document.querySelectorAll(".copy-btn").forEach((btn) => {
    if (btn.dataset.boundCopy) return;
    btn.dataset.boundCopy = "1";
    bindCopyButton(btn, () => {
      const explicit = btn.getAttribute("data-copy");
      if (explicit) return explicit;
      const container = btn.closest(".cmd-row, .code-block, pre");
      const code = container?.querySelector("code");
      return (code ? code.innerText : container?.innerText || "").trim();
    });
  });

  // Auto-enhance standalone <pre><code> blocks (skipping ASCII diagrams)
  // Wrap in .code-block so ONLY <pre> scrolls horizontally while Copy stays pinned!
  document.querySelectorAll("pre").forEach((pre) => {
    if (pre.classList.contains("diagram-ascii")) return;
    const parentIsCodeBlock = pre.parentElement?.classList.contains("code-block");
    if (pre.querySelector(".copy-btn") || (parentIsCodeBlock && pre.parentElement.querySelector(".copy-btn"))) {
      return;
    }
    const code = pre.querySelector("code");
    if (!code) return;

    let wrapper = parentIsCodeBlock ? pre.parentElement : null;
    if (!wrapper) {
      wrapper = document.createElement("div");
      wrapper.className = "code-block";
      pre.parentNode.insertBefore(wrapper, pre);
      wrapper.appendChild(pre);
    }

    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "copy-btn";
    btn.setAttribute("aria-label", "Copy code to clipboard");
    btn.innerHTML = `<span class="icon">${ICONS.copy}</span><span>Copy</span>`;
    btn.dataset.boundCopy = "1";
    bindCopyButton(btn, () => code.innerText.trim());
    wrapper.appendChild(btn);
  });
}

/* ==========================================================================
   Collapsible Mobile TOC (<details class="mobile-toc">) After Page Intro
   ========================================================================== */
function initMobileToc() {
  const main = document.getElementById("main-content") || document.querySelector("main");
  const desktopToc = document.querySelector("aside.toc, aside.doc-toc");
  if (!main) return;

  let mobileToc = main.querySelector("details.mobile-toc");

  // If an author placed details.mobile-toc inside <aside>, build an accessible mobile copy after intro
  if (!mobileToc && desktopToc) {
    const sourceList = desktopToc.querySelector("ul");
    if (sourceList) {
      mobileToc = document.createElement("details");
      mobileToc.className = "mobile-toc";
      mobileToc.setAttribute("aria-label", "On this page");

      const summary = document.createElement("summary");
      summary.innerHTML = `<span>On this page</span><span class="icon mobile-toc-chevron">${ICONS.chevron}</span>`;
      mobileToc.appendChild(summary);
      mobileToc.appendChild(sourceList.cloneNode(true));

      // Place cleanly after page intro (h1 + .lead)
      const h1 = main.querySelector("h1");
      const lead = main.querySelector(":scope > p.lead, :scope > .lead");
      const anchor = lead || h1;
      if (anchor && anchor.parentElement === main) {
        anchor.insertAdjacentElement("afterend", mobileToc);
      } else {
        main.prepend(mobileToc);
      }
    }
  }

  if (mobileToc) {
    // Ensure summary has chevron icon if authored without one
    const summary = mobileToc.querySelector(":scope > summary");
    if (summary && !summary.querySelector(".mobile-toc-chevron")) {
      const iconWrap = document.createElement("span");
      iconWrap.className = "icon mobile-toc-chevron";
      iconWrap.innerHTML = ICONS.chevron;
      summary.appendChild(iconWrap);
    }

    // Collapse mobile TOC once reader taps a section link
    mobileToc.addEventListener("click", (e) => {
      if (e.target.closest("a[href^='#']")) {
        mobileToc.open = false;
      }
    });
  }
}

/* ==========================================================================
   Reading-Line TOC Scrollspy (aria-current="location", zero stale highlights)
   ========================================================================== */
function initScrollspy() {
  const tocLinks = Array.from(
    document.querySelectorAll(".toc a[href^='#'], .doc-toc a[href^='#'], .mobile-toc a[href^='#']")
  );
  if (tocLinks.length === 0) return;

  const byId = new Map();
  for (const a of tocLinks) {
    const id = a.getAttribute("href")?.slice(1);
    if (!id) continue;
    const target = document.getElementById(id);
    if (!target) continue;
    if (!byId.has(id)) {
      byId.set(id, { id, target, links: [] });
    }
    byId.get(id).links.push(a);
  }
  if (byId.size === 0) return;

  const ordered = Array.from(byId.values());

  function updateActive() {
    const readingLine = currentHeaderHeight + 40;
    const atBottom =
      window.scrollY > 0 &&
      window.scrollY + window.innerHeight >= document.documentElement.scrollHeight - 4;

    let activeId = null;
    if (atBottom) {
      activeId = ordered[ordered.length - 1].id;
    } else {
      for (const item of ordered) {
        const top = item.target.getBoundingClientRect().top;
        if (top <= readingLine) {
          activeId = item.id;
        }
      }
    }

    for (const item of ordered) {
      const isActive = item.id === activeId;
      for (const link of item.links) {
        link.classList.toggle("active", isActive);
        if (isActive) {
          link.setAttribute("aria-current", "location");
        } else {
          link.removeAttribute("aria-current");
        }
      }
    }
  }

  let rafPending = false;
  const scheduleUpdate = () => {
    if (rafPending) return;
    rafPending = true;
    requestAnimationFrame(() => {
      rafPending = false;
      updateActive();
    });
  };

  scrollspyRefresh = scheduleUpdate;
  window.addEventListener("scroll", scheduleUpdate, { passive: true });
  window.addEventListener("resize", scheduleUpdate, { passive: true });
  window.addEventListener("hashchange", scheduleUpdate);
  updateActive();
}

/* ==========================================================================
   Boot
   ========================================================================== */
function boot() {
  hydrateIcons();
  initHeaderOffset();
  initThemeToggle();
  initSearch();
  initFilters();
  initCopyButtons();
  initMobileToc();
  initScrollspy();
}

if (document.readyState === "loading") {
  document.addEventListener("DOMContentLoaded", boot);
} else {
  boot();
}

/* Export helpers so pages dynamically rendering catalog items can re-bind cleanly */
export {
  hydrateIcons,
  initCopyButtons,
  initFilters,
  filterToolsPage,
  revealToolById,
  scoreEntry,
  tokenizeQuery,
  applyTheme,
  ICONS,
};
