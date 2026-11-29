/* SelûneCraft v2 Website & Launcher Controller
 * - Theme persistence (Astral Midnight <-> Celestial Vellum) in localStorage["selunecraft-launcher-theme"]
 * - Live URL query-param builder (?seed=&mode=survival|creative&difficulty=moonmeadow|astral&tod=&bench=&autostart=1)
 * - Embedded full-viewport iframe stage + direct fullscreen launch
 * - Accessible copy buttons with verified fallback
 */
(() => {
  const THEME_KEY = "selunecraft-launcher-theme";
  const TOD_LABELS = {
    night: "Astral Midnight",
    day: "Lunar Noon",
    twilight: "Twilight",
  };
  const MODE_LABELS = {
    survival: "Survival",
    creative: "Creative",
    walk: "Walk",
    fly: "Fly",
  };
  const DIFF_LABELS = {
    moonmeadow: "Moonmeadow",
    astral: "Astral",
  };

  function getStoredTheme() {
    try {
      const v = window.localStorage.getItem(THEME_KEY);
      return v === "vellum" ? "vellum" : "midnight";
    } catch {
      return "midnight";
    }
  }

  function applyTheme(theme) {
    const next = theme === "vellum" ? "vellum" : "midnight";
    document.documentElement.setAttribute("data-theme", next);
    try {
      window.localStorage.setItem(THEME_KEY, next);
    } catch {
      // ignore storage errors in restricted contexts
    }
    const btn = document.getElementById("theme-toggle");
    if (btn) {
      const isVellum = next === "vellum";
      btn.setAttribute("aria-pressed", String(isVellum));
      const lbl = btn.querySelector("[data-theme-label]");
      if (lbl) lbl.textContent = isVellum ? "Midnight" : "Vellum";
      const sunIcon = btn.querySelector("[data-icon-sun]");
      const moonIcon = btn.querySelector("[data-icon-moon]");
      if (sunIcon) sunIcon.style.display = isVellum ? "none" : "inline-block";
      if (moonIcon) moonIcon.style.display = isVellum ? "inline-block" : "none";
    }
  }

  function sanitizeSeed(raw) {
    const cleaned = String(raw ?? "").replace(/[^\d-]/g, "");
    const parsed = Number.parseInt(cleaned, 10);
    if (!Number.isFinite(parsed)) return 42;
    return Math.max(0, Math.min(2147483647, Math.abs(parsed)));
  }

  function initLauncher() {
    applyTheme(getStoredTheme());

    const gameBaseUrl = document.body.getAttribute("data-game-url") || "web/index.html";
    const seedInput = document.getElementById("seed-input");
    const presetButtons = Array.from(document.querySelectorAll("[data-seed-preset]"));
    const randomBtn = document.getElementById("btn-random-seed");
    const todInputs = Array.from(document.querySelectorAll('input[name="tod"]'));
    const modeInputs = Array.from(document.querySelectorAll('input[name="mode"]'));
    const diffInputs = Array.from(document.querySelectorAll('input[name="difficulty"]'));
    const benchCheckbox = document.getElementById("opt-bench");
    const previewCode = document.getElementById("launch-url-preview");
    const launchEmbedBtn = document.getElementById("btn-launch-embed");
    const launchTabLink = document.getElementById("btn-launch-tab");
    const themeToggle = document.getElementById("theme-toggle");

    const stageShell = document.getElementById("stage-shell");
    const stageIframe = document.getElementById("game-iframe");
    const stageExitBtn = document.getElementById("btn-stage-exit");
    const stageOpenTab = document.getElementById("stage-open-tab");
    const stageBadge = document.getElementById("stage-seed-badge");
    const copyFeedback = document.getElementById("copy-status");

    function readConfig() {
      const seed = sanitizeSeed(seedInput ? seedInput.value : 42);
      const todRadio = todInputs.find((r) => r.checked);
      const tod = todRadio ? todRadio.value : "night";
      const modeRadio = modeInputs.find((r) => r.checked);
      const mode = modeRadio ? modeRadio.value : "survival";
      const diffRadio = diffInputs.find((r) => r.checked);
      const difficulty = diffRadio ? diffRadio.value : null;
      const bench = Boolean(benchCheckbox && benchCheckbox.checked);
      return { seed, tod, mode, difficulty, bench };
    }

    function buildLaunchUrl(cfg) {
      const params = new URLSearchParams();
      params.set("seed", String(cfg.seed));
      params.set("mode", cfg.mode);
      if (cfg.difficulty) params.set("difficulty", cfg.difficulty);
      params.set("tod", cfg.tod);
      if (cfg.bench) params.set("bench", "1");
      params.set("autostart", "1");
      return `${gameBaseUrl}?${params.toString()}`;
    }

    function syncPresetHighlights(seed) {
      const seedStr = String(seed);
      for (const btn of presetButtons) {
        const active = btn.getAttribute("data-seed-preset") === seedStr;
        btn.setAttribute("aria-pressed", String(active));
      }
    }

    function syncLaunchTargets() {
      const cfg = readConfig();
      const url = buildLaunchUrl(cfg);
      syncPresetHighlights(cfg.seed);
      if (previewCode) previewCode.textContent = url;
      if (launchTabLink) launchTabLink.setAttribute("href", url);
      return { cfg, url };
    }

    function openEmbeddedStage() {
      const { cfg, url } = syncLaunchTargets();
      if (!stageShell || !stageIframe) {
        window.location.href = url;
        return;
      }
      if (stageBadge) {
        const todTxt = TOD_LABELS[cfg.tod] || cfg.tod;
        const modeTxt = MODE_LABELS[cfg.mode] || cfg.mode;
        const diffTxt = cfg.difficulty ? ` · ${DIFF_LABELS[cfg.difficulty] || cfg.difficulty}` : "";
        stageBadge.textContent = `Seed ${cfg.seed} · ${modeTxt}${diffTxt} · ${todTxt}${cfg.bench ? " · Bench" : ""}`;
      }
      if (stageOpenTab) stageOpenTab.setAttribute("href", url);
      stageIframe.setAttribute("src", url);
      stageShell.hidden = false;
      document.body.classList.add("stage-active");
      if (stageExitBtn) stageExitBtn.focus();
    }

    function closeEmbeddedStage() {
      if (!stageShell || stageShell.hidden) return;
      stageShell.hidden = true;
      document.body.classList.remove("stage-active");
      if (stageIframe) stageIframe.setAttribute("src", "about:blank");
      if (launchEmbedBtn) launchEmbedBtn.focus();
    }

    if (themeToggle) {
      themeToggle.addEventListener("click", () => {
        const cur = document.documentElement.getAttribute("data-theme") || "midnight";
        applyTheme(cur === "midnight" ? "vellum" : "midnight");
      });
    }

    if (seedInput) {
      seedInput.addEventListener("input", () => syncLaunchTargets());
      seedInput.addEventListener("blur", () => {
        seedInput.value = String(sanitizeSeed(seedInput.value));
        syncLaunchTargets();
      });
    }

    for (const btn of presetButtons) {
      btn.addEventListener("click", () => {
        const val = btn.getAttribute("data-seed-preset") || "42";
        const nextSeed = val === "random" ? String(100 + Math.floor(Math.random() * 999899)) : val;
        if (seedInput) seedInput.value = nextSeed;
        syncLaunchTargets();
      });
    }

    if (randomBtn) {
      randomBtn.addEventListener("click", () => {
        const nextSeed = 100 + Math.floor(Math.random() * 999899);
        if (seedInput) seedInput.value = String(nextSeed);
        syncLaunchTargets();
      });
    }

    for (const r of [...todInputs, ...modeInputs, ...diffInputs]) {
      r.addEventListener("change", () => syncLaunchTargets());
    }

    if (benchCheckbox) {
      benchCheckbox.addEventListener("change", () => syncLaunchTargets());
    }

    if (launchEmbedBtn) {
      launchEmbedBtn.addEventListener("click", () => openEmbeddedStage());
    }

    if (stageExitBtn) {
      stageExitBtn.addEventListener("click", () => closeEmbeddedStage());
    }

    document.addEventListener("keydown", (ev) => {
      if (ev.key === "Escape" && stageShell && !stageShell.hidden) {
        closeEmbeddedStage();
      }
    });

    const copyBtns = Array.from(document.querySelectorAll(".copy-btn[data-copy]"));
    for (const btn of copyBtns) {
      btn.addEventListener("click", async () => {
        const text = btn.getAttribute("data-copy") || "";
        let ok = false;
        if (navigator.clipboard && window.isSecureContext) {
          try {
            await navigator.clipboard.writeText(text);
            ok = true;
          } catch {
            ok = false;
          }
        }
        if (!ok) {
          try {
            const ta = document.createElement("textarea");
            ta.value = text;
            ta.setAttribute("readonly", "");
            ta.style.position = "fixed";
            ta.style.opacity = "0";
            document.body.appendChild(ta);
            ta.select();
            ok = document.execCommand("copy");
            document.body.removeChild(ta);
          } catch {
            ok = false;
          }
        }
        const labelEl = btn.querySelector("[data-copy-label]");
        if (labelEl) {
          labelEl.textContent = ok ? "Copied" : "Copy failed";
          window.setTimeout(() => {
            labelEl.textContent = "Copy";
          }, 1800);
        }
        if (copyFeedback) {
          copyFeedback.textContent = ok
            ? `Copied command: ${text}`
            : "Clipboard access blocked; select the command manually.";
        }
      });
    }

    syncLaunchTargets();
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", initLauncher);
  } else {
    initLauncher();
  }
})();
