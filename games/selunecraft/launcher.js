/* SelûneCraft v2 Thin Launcher & OST Music Player DOM Shim
 * All seed sanitization, launch URL/badge formatting, theme toggling, and
 * 10-track OST playlist state are compiled from pure MoonBit (`src/launcher/` -> `launcher_mbt.mjs`).
 */
(() => {
  const THEME_KEY = "selunecraft-launcher-theme";

  async function initLauncher() {
    const mbtPath = document.body.getAttribute("data-launcher-mbt") || "./launcher_mbt.mjs";
    const mbt = await import(mbtPath);

    const gameBaseUrl = document.body.getAttribute("data-game-url") || "web/index.html";
    const ostBase = document.body.getAttribute("data-ost-base") || "web/audio/ost";

    const seedInput = document.getElementById("seed-input");
    const presetButtons = Array.from(document.querySelectorAll("[data-seed-preset]"));
    const randomBtn = document.getElementById("btn-random-seed");
    const todInputs = Array.from(document.querySelectorAll('input[name="tod"]'));
    const modeInputs = Array.from(document.querySelectorAll('input[name="mode"]'));
    const diffInputs = Array.from(document.querySelectorAll('input[name="difficulty"]'));
    const benchCheckbox = document.getElementById("opt-bench");
    const previewCode = document.getElementById("launch-url-preview");
    const launchEmbedBtn = document.getElementById("btn-launch-embed");
    const launchEmbedLabel = launchEmbedBtn?.querySelector("span");
    const launchTabLink = document.getElementById("btn-launch-tab");
    const themeToggle = document.getElementById("theme-toggle");

    const stageShell = document.getElementById("stage-shell");
    const stageIframe = document.getElementById("game-iframe");
    const stageExitBtn = document.getElementById("btn-stage-exit");
    const stageOpenTab = document.getElementById("stage-open-tab");
    const stageBadge = document.getElementById("stage-seed-badge");
    const copyFeedback = document.getElementById("copy-status");

    function applyTheme(raw) {
      const next = mbt.lc_normalize_theme(raw || "");
      document.documentElement.setAttribute("data-theme", next);
      try {
        window.localStorage.setItem(THEME_KEY, next);
      } catch {
        // ignore restricted storage contexts
      }
      if (themeToggle) {
        const isVellum = next === "vellum";
        themeToggle.setAttribute("aria-pressed", String(isVellum));
        const lbl = themeToggle.querySelector("[data-theme-label]");
        if (lbl) lbl.textContent = mbt.lc_theme_label(next);
        const sunIcon = themeToggle.querySelector("[data-icon-sun]");
        const moonIcon = themeToggle.querySelector("[data-icon-moon]");
        if (sunIcon) sunIcon.style.display = isVellum ? "none" : "inline-block";
        if (moonIcon) moonIcon.style.display = isVellum ? "inline-block" : "none";
      }
    }

    let storedTheme = "midnight";
    try {
      storedTheme = window.localStorage.getItem(THEME_KEY) || "midnight";
    } catch {
      storedTheme = "midnight";
    }
    applyTheme(storedTheme);

    function readConfig() {
      const seed = mbt.lc_sanitize_seed(seedInput ? seedInput.value : "42");
      const todRadio = todInputs.find((r) => r.checked);
      const modeRadio = modeInputs.find((r) => r.checked);
      const diffRadio = diffInputs.find((r) => r.checked);
      return {
        seed,
        tod: todRadio ? todRadio.value : "day",
        mode: modeRadio ? modeRadio.value : "survival",
        difficulty: diffRadio ? diffRadio.value : "",
        bench: Boolean(benchCheckbox && benchCheckbox.checked),
      };
    }

    function syncLaunchTargets() {
      const cfg = readConfig();
      const url = mbt.lc_build_url(gameBaseUrl, cfg.seed, cfg.mode, cfg.difficulty, cfg.tod, cfg.bench);
      for (const btn of presetButtons) {
        const active = mbt.lc_is_preset_active(btn.getAttribute("data-seed-preset") || "", cfg.seed);
        btn.setAttribute("aria-pressed", String(active));
      }
      if (previewCode) previewCode.textContent = url;
      if (launchTabLink) launchTabLink.setAttribute("href", url);
      return { cfg, url };
    }

    // --- Pure-MoonBit-Driven 10-Track OST Music Player ---
    const ostAudio = document.getElementById("ost-audio");
    const ostArt = document.getElementById("ost-art");
    const ostKicker = document.getElementById("ost-kicker");
    const ostTitle = document.getElementById("ost-title");
    const ostContext = document.getElementById("ost-context");
    const ostChapter = document.getElementById("ost-chapter");
    const ostPlayBtn = document.getElementById("ost-play");
    const ostPrevBtn = document.getElementById("ost-prev");
    const ostNextBtn = document.getElementById("ost-next");
    const ostRepeatBtn = document.getElementById("ost-repeat");
    const ostMuteBtn = document.getElementById("ost-mute");
    const ostVolume = document.getElementById("ost-volume");
    const ostSeek = document.getElementById("ost-seek");
    const ostTimeCur = document.getElementById("ost-time-cur");
    const ostTimeDur = document.getElementById("ost-time-dur");
    const ostTracklist = document.getElementById("ost-tracklist");

    let loadedAudioUrl = "";
    let trackButtons = [];
    let playRequest = 0;
    let waitingForAudio = false;
    let retryAudio = false;
    let startTime = 0;
    let playTimeout = null;

    function showOstPlayback(playing) {
      mbt.lc_ost_set_playing(playing);
      if (!ostPlayBtn) return;
      ostPlayBtn.textContent = playing ? "Pause" : retryAudio ? "Retry" : waitingForAudio ? "Loading…" : "Play";
      ostPlayBtn.setAttribute("aria-label", playing ? "Pause soundtrack" : retryAudio ? "Retry soundtrack" : waitingForAudio ? "Cancel soundtrack loading" : "Play soundtrack");
    }

    function pauseOstPlayer() {
      playRequest += 1;
      clearTimeout(playTimeout);
      waitingForAudio = false;
      if (ostAudio && !ostAudio.paused) ostAudio.pause();
      showOstPlayback(false);
    }

    function onOstFailure() {
      pauseOstPlayer();
      retryAudio = true;
      showOstPlayback(false);
    }

    function waitForOstAudio() {
      clearTimeout(playTimeout);
      waitingForAudio = true;
      startTime = ostAudio.currentTime;
      playTimeout = setTimeout(onOstFailure, 12000);
      showOstPlayback(false);
    }

    function renderOstState(shouldStartAudio) {
      if (!ostAudio) return;
      const st = JSON.parse(mbt.lc_ost_state_json(ostBase));
      const t = st.track;
      const numStr = String(t.number).padStart(2, "0");
      if (ostArt) {
        ostArt.src = t.artUrl;
        ostArt.alt = `${t.title} artwork`;
      }
      if (ostKicker) ostKicker.textContent = `TRACK ${numStr} / ${st.count} · ${t.keyMode} · ${t.bpm} BPM`;
      if (ostTitle) ostTitle.textContent = t.title;
      if (ostContext) ostContext.textContent = t.context;
      if (ostChapter) ostChapter.textContent = t.chapter;
      if (ostRepeatBtn) ostRepeatBtn.setAttribute("aria-pressed", String(st.repeatOne));
      if (ostMuteBtn) {
        ostMuteBtn.setAttribute("aria-pressed", String(st.muted));
        ostMuteBtn.textContent = st.muted ? "Muted" : "Vol";
      }
      ostAudio.volume = st.effectiveVolume;
      for (let i = 0; i < trackButtons.length; i += 1) {
        trackButtons[i].setAttribute("aria-current", i === st.index ? "true" : "false");
      }
      if (loadedAudioUrl !== t.audioUrl) {
        playRequest += 1;
        clearTimeout(playTimeout);
        waitingForAudio = retryAudio = false;
        loadedAudioUrl = t.audioUrl;
        ostAudio.src = t.audioUrl;
        if (ostSeek) ostSeek.value = "0";
        if (ostTimeCur) ostTimeCur.textContent = "0:00";
        if (ostTimeDur) ostTimeDur.textContent = t.durationHint;
      }
      if (shouldStartAudio) {
        const request = ++playRequest;
        if (retryAudio || ostAudio.error) ostAudio.load();
        retryAudio = false;
        waitForOstAudio();
        ostAudio.play().catch((err) => {
          if (request === playRequest && err.name !== "AbortError") onOstFailure();
        });
      } else {
        showOstPlayback(st.playing);
      }
    }

    if (ostTracklist && ostAudio) {
      const catalog = JSON.parse(mbt.lc_ost_catalog_json(ostBase));
      const frag = document.createDocumentFragment();
      trackButtons = catalog.map((t) => {
        const li = document.createElement("li");
        const btn = document.createElement("button");
        btn.type = "button";
        btn.className = "ost-track-btn";
        btn.setAttribute("aria-current", t.index === 0 ? "true" : "false");
        btn.innerHTML =
          `<img class="ost-track-thumb" src="${t.artUrl}" alt="" width="38" height="38" decoding="async">` +
          `<span class="ost-track-num">${String(t.number).padStart(2, "0")}</span>` +
          `<span class="ost-track-info"><span class="ost-track-name"></span><span class="ost-track-ctx"></span></span>` +
          `<span class="ost-track-dur"></span>`;
        btn.querySelector(".ost-track-name").textContent = t.title;
        btn.querySelector(".ost-track-ctx").textContent = t.context;
        btn.querySelector(".ost-track-dur").textContent = t.durationHint;
        btn.addEventListener("click", () => {
          mbt.lc_ost_select(t.index, false);
          renderOstState(true);
        });
        li.appendChild(btn);
        frag.appendChild(li);
        return btn;
      });
      ostTracklist.replaceChildren(frag);
      renderOstState(false);

      if (ostPlayBtn) {
        ostPlayBtn.addEventListener("click", () => {
          if (waitingForAudio || !ostAudio.paused) {
            pauseOstPlayer();
          } else {
            renderOstState(true);
          }
        });
      }
      if (ostPrevBtn) {
        ostPrevBtn.addEventListener("click", () => {
          mbt.lc_ost_step(-1);
          renderOstState(true);
        });
      }
      if (ostNextBtn) {
        ostNextBtn.addEventListener("click", () => {
          mbt.lc_ost_step(1);
          renderOstState(true);
        });
      }
      if (ostRepeatBtn) {
        ostRepeatBtn.addEventListener("click", () => {
          mbt.lc_ost_toggle_repeat();
          renderOstState(false);
        });
      }
      if (ostMuteBtn) {
        ostMuteBtn.addEventListener("click", () => {
          mbt.lc_ost_toggle_mute();
          renderOstState(false);
        });
      }
      if (ostVolume) {
        ostVolume.addEventListener("input", () => {
          mbt.lc_ost_set_volume(Number(ostVolume.value) / 100);
          renderOstState(false);
        });
      }
      if (ostSeek) {
        ostSeek.addEventListener("input", () => {
          if (Number.isFinite(ostAudio.duration) && ostAudio.duration > 0) {
            ostAudio.currentTime = (Number(ostSeek.value) / 1000) * ostAudio.duration;
          }
        });
      }
      ostAudio.addEventListener("timeupdate", () => {
        if (waitingForAudio && !ostAudio.paused && ostAudio.readyState >= HTMLMediaElement.HAVE_CURRENT_DATA && ostAudio.currentTime > startTime) {
          clearTimeout(playTimeout);
          waitingForAudio = false;
          showOstPlayback(true);
        }
        if (ostTimeCur) ostTimeCur.textContent = mbt.lc_ost_format_time(ostAudio.currentTime);
        if (Number.isFinite(ostAudio.duration) && ostAudio.duration > 0) {
          if (ostTimeDur) ostTimeDur.textContent = mbt.lc_ost_format_time(ostAudio.duration);
          if (ostSeek) ostSeek.value = String(Math.round((ostAudio.currentTime / ostAudio.duration) * 1000));
        }
      });
      ostAudio.addEventListener("ended", () => {
        const prevUrl = loadedAudioUrl;
        mbt.lc_ost_ended();
        const st = JSON.parse(mbt.lc_ost_state_json(ostBase));
        if (st.track.audioUrl === prevUrl) {
          ostAudio.currentTime = 0;
        }
        renderOstState(true);
      });
      ostAudio.addEventListener("waiting", () => {
        if (!ostAudio.paused && !waitingForAudio) waitForOstAudio();
      });
      ostAudio.addEventListener("error", () => {
        if (ostAudio.error) onOstFailure();
      });
      ostAudio.addEventListener("pause", () => {
        if (ostAudio.paused && !ostAudio.ended && !waitingForAudio) showOstPlayback(false);
      });
      if (ostPlayBtn) ostPlayBtn.disabled = false;
    }

    if (stageIframe) {
      stageIframe.addEventListener("load", () => {
        if (!stageShell || stageShell.hidden) return;
        const src = stageIframe.getAttribute("src") || "";
        if (!src || src === "about:blank") return;
        if (document.activeElement === stageExitBtn || document.activeElement === document.body || document.activeElement === launchEmbedBtn) {
          try { stageIframe.focus({ preventScroll: true }); } catch {}
          try { stageIframe.contentWindow?.focus?.(); } catch {}
        }
      });
    }

    function openEmbeddedStage() {
      pauseOstPlayer();
      const { cfg, url } = syncLaunchTargets();
      if (!stageShell || !stageIframe) {
        window.location.href = url;
        return;
      }
      if (stageBadge) {
        stageBadge.textContent = mbt.lc_stage_badge(cfg.seed, cfg.mode, cfg.difficulty, cfg.tod, cfg.bench);
      }
      if (stageOpenTab) stageOpenTab.setAttribute("href", url);
      stageIframe.setAttribute("src", url);
      stageShell.hidden = false;
      document.body.classList.add("stage-active");
      try { stageIframe.focus({ preventScroll: true }); } catch {}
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
        applyTheme(mbt.lc_toggle_theme(cur));
      });
    }
    if (seedInput) {
      seedInput.addEventListener("input", () => syncLaunchTargets());
      seedInput.addEventListener("blur", () => {
        seedInput.value = String(mbt.lc_sanitize_seed(seedInput.value));
        syncLaunchTargets();
      });
    }
    for (const btn of presetButtons) {
      btn.addEventListener("click", () => {
        const nextSeed = mbt.lc_preset_seed(btn.getAttribute("data-seed-preset") || "42", Math.random());
        if (seedInput) seedInput.value = String(nextSeed);
        syncLaunchTargets();
      });
    }
    if (randomBtn) {
      randomBtn.addEventListener("click", () => {
        if (seedInput) seedInput.value = String(mbt.lc_preset_seed("random", Math.random()));
        syncLaunchTargets();
      });
    }
    for (const r of [...todInputs, ...modeInputs, ...diffInputs]) {
      r.addEventListener("change", () => syncLaunchTargets());
    }
    if (benchCheckbox) benchCheckbox.addEventListener("change", () => syncLaunchTargets());
    if (launchEmbedBtn) launchEmbedBtn.addEventListener("click", () => openEmbeddedStage());
    if (launchTabLink) launchTabLink.addEventListener("click", () => pauseOstPlayer());
    if (stageExitBtn) stageExitBtn.addEventListener("click", () => closeEmbeddedStage());
    document.addEventListener("keydown", (ev) => {
      if (ev.key === "Escape" && stageShell && !stageShell.hidden) closeEmbeddedStage();
    });

    for (const btn of Array.from(document.querySelectorAll(".copy-btn[data-copy]"))) {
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
        const labelEl = btn.querySelector("[data-copy-label]");
        if (labelEl) {
          labelEl.textContent = ok ? "Copied" : "Copy failed";
          window.setTimeout(() => { labelEl.textContent = "Copy"; }, 1800);
        }
        if (copyFeedback) {
          copyFeedback.textContent = ok ? `Copied command: ${text}` : "Clipboard access blocked; select the command manually.";
        }
      });
    }

    syncLaunchTargets();
    if (launchEmbedLabel) launchEmbedLabel.textContent = "Launch SelûneCraft v2 Here";
    if (launchEmbedBtn) launchEmbedBtn.disabled = false;
  }

  function startLauncher() {
    void initLauncher().catch((error) => {
      const label = document.querySelector("#btn-launch-embed span");
      if (label) label.textContent = "Use Open Fullscreen";
      console.error("SelûneCraft launcher failed to load", error);
    });
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", startLauncher, { once: true });
  } else {
    startLauncher();
  }
})();
