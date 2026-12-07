// Strict-CSP Jenevelle v5 Eager Shell Core (`SWB5-123`, `SWB5-124`, `SWB5-125`, `V5-R1-H01`).
// Zero eval, zero new Function, zero inline scripts, zero innerHTML,
// and ZERO eager import edges into any deferred v5 module.
// Performs semantic paint + TEA control hydration BEFORE firing the single
// post-hydration trigger that validates the canonical deferred manifest root
// SHA-256, verifies every deferred chunk digest at the asset boundary, and
// activates the live deferred WebGL2/WebGPU renderer + compiled MoonBit bridge.

async function sha256Hex(buf) {
  const digest = await crypto.subtle.digest("SHA-256", buf);
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, "0")).join("");
}

function isSameOriginDeferredPath(p) {
  return (
    typeof p === "string" &&
    p.startsWith("/assets/v5/deferred/") &&
    !p.includes("..") &&
    !p.includes("://") &&
    !p.includes("?") &&
    !p.includes("#")
  );
}

export function boot(flavor, manifestRootSha256, useJsStringBuiltins) {
  const params = new URLSearchParams(window.location.search);
  const reducedMotion =
    params.get("reducedMotion") === "1" ||
    Boolean(window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches);

  const marks = [];
  const markMap = Object.create(null);
  const recordMark = (stage) => {
    const t = Number(performance.now().toFixed(3));
    if (markMap[stage] === undefined) {
      markMap[stage] = t;
      marks.push({ stage, elapsed_ms: t });
    }
    return t;
  };

  // Pure JSON-serializable state exported on window.__jenevelleV5State
  const state = {
    flavor,
    manifestRootSha256,
    wasmOptions: useJsStringBuiltins
      ? { builtins: ["js-string"], importedStringConstants: "_" }
      : {},
    theme: document.documentElement.getAttribute("data-theme") || "midnight",
    reducedMotion,
    playbackMode: reducedMotion ? "Step" : "Continuous",
    playing: false,
    frame: 0,
    hidden: Boolean(document.hidden),
    manifestVerified: false,
    admittedDeferred: [],
    refusal: null,
    marks,
    markMap,
    workerReady: false,
    generation: 0,
    backend: "static_checkpoint",
    hardwareEvidenceClass: "unknown",
    canvasMounted: false,
    parallaxActive: false,
    parallaxBackend: null,
    parallaxFrameCount: 0,
    parallaxGeneration: 0,
    parallaxAdmitted: [],
  };

  let activeRenderer = null;
  let parallaxController = null;
  let verifiedManifest = null;
  let bootstrapPromise = null;
  let playBtn = null;
  let parallaxBtn = null;
  const loadedModules = Object.create(null);

  const isFeatureGatedParallaxKind = (kind) => kind === "parallax_2d" || kind === "parallax_renderer";

  const fetchAndVerifyDeferredEntry = async (entry) => {
    if (!isSameOriginDeferredPath(entry.path)) {
      throw new Error(`invalid_deferred_path:${entry.path}`);
    }
    const cResp = await fetch(entry.path, { cache: "no-store" });
    if (!cResp.ok) throw new Error(`chunk_http_${cResp.status}`);
    const cBuf = await cResp.arrayBuffer();
    if (cBuf.byteLength !== entry.size_bytes) {
      throw new Error(`chunk_size_mismatch:${entry.path}`);
    }
    const cSha = await sha256Hex(cBuf);
    if (cSha !== entry.sha256) {
      throw new Error(`chunk_digest_mismatch:${entry.path}`);
    }
    const mod = await import(entry.path);
    loadedModules[entry.kind] = mod;
    return { mod, sha256: cSha };
  };

  const statusEl = document.getElementById("v5-status-text");
  const alertEl = document.getElementById("v5-alert-text");
  const setStatus = (msg) => {
    if (statusEl) statusEl.textContent = msg;
  };
  const setAlert = (msg) => {
    if (alertEl) alertEl.textContent = msg;
  };

  const hydrateControls = () => {
    playBtn = document.getElementById("btn-play-toggle");
    if (playBtn) {
      playBtn.addEventListener("click", () => {
        if (state.reducedMotion) {
          state.playing = false;
          state.frame = (state.frame + 1) % 25;
          setStatus(`Step mode frame ${state.frame}/24`);
          if (activeRenderer) void activeRenderer.renderFrame(state.frame);
        } else if (!state.refusal) {
          const next = !state.playing;
          state.playing = next;
          if (activeRenderer) activeRenderer.setPlaying(next);
          playBtn.setAttribute("aria-pressed", String(state.playing));
          if (state.playing === next) setStatus(next ? "Playing" : "Paused");
        }
      });
    }
    const stepBtn = document.getElementById("btn-step-next");
    if (stepBtn) {
      stepBtn.addEventListener("click", () => {
        state.playing = false;
        if (playBtn) playBtn.setAttribute("aria-pressed", "false");
        if (activeRenderer) activeRenderer.setPlaying(false);
        state.frame = (state.frame + 1) % 25;
        setStatus(`Frame ${state.frame}/24`);
        if (activeRenderer) void activeRenderer.renderFrame(state.frame);
      });
    }
    const themeBtn = document.getElementById("btn-theme-toggle");
    if (themeBtn) {
      themeBtn.addEventListener("click", () => {
        state.theme = state.theme === "midnight" ? "vellum" : "midnight";
        document.documentElement.setAttribute("data-theme", state.theme);
        setStatus(`Theme ${state.theme}`);
      });
    }
    const recoverBtn = document.getElementById("btn-recover-context");
    if (recoverBtn) {
      recoverBtn.addEventListener("click", () => {
        if (activeRenderer) void activeRenderer.triggerRecovery("user_recovery_trigger");
      });
    }
    parallaxBtn = document.getElementById("btn-parallax-2d");
    if (parallaxBtn) {
      parallaxBtn.addEventListener("click", () => {
        void activateParallax2D();
      });
    }
    document.addEventListener("visibilitychange", () => {
      state.hidden = Boolean(document.hidden);
      if (state.hidden) {
        state.playing = false;
        if (playBtn) playBtn.setAttribute("aria-pressed", "false");
        if (activeRenderer) activeRenderer.setPlaying(false);
      }
    });
    const vp = document.getElementById("viewport-frame");
    if (vp) vp.setAttribute("data-hydrated", "true");
  };

  // Single post-hydration trigger: validates canonical manifest root SHA-256,
  // verifies every deferred chunk digest & size at the asset boundary, imports
  // all verified chunks (including the compiled MoonBit bridge), starts the
  // decode worker, and activates live WebGL2/WebGPU rendering on `<canvas>`.
  const runPostHydrationTrigger = async () => {
    recordMark("deferred_manifest_trigger");
    const manifestUrl =
      params.get("tamperManifest") === "1"
        ? `/neg/tampered-manifest?flavor=${encodeURIComponent(flavor)}`
        : `/assets/v5/manifest-${manifestRootSha256}.json`;
    try {
      const resp = await fetch(manifestUrl, { cache: "no-store" });
      if (!resp.ok) throw new Error(`manifest_http_${resp.status}`);
      const rawBuf = await resp.arrayBuffer();
      const observedSha = await sha256Hex(rawBuf);
      if (observedSha !== manifestRootSha256) {
        throw new Error(`manifest_root_digest_mismatch:${observedSha}`);
      }
      const manifest = JSON.parse(new TextDecoder().decode(rawBuf));
      if (
        !manifest ||
        manifest.schema !== "jenevelle-v5-deferred-manifest/1" ||
        manifest.flavor !== flavor ||
        !Array.isArray(manifest.entries)
      ) {
        throw new Error("manifest_schema_invalid");
      }
      state.manifestVerified = true;
      verifiedManifest = manifest;
      recordMark("deferred_manifest_verified");

      for (const entry of manifest.entries) {
        if (isFeatureGatedParallaxKind(entry.kind)) {
          continue;
        }
        const { sha256: cSha } = await fetchAndVerifyDeferredEntry(entry);
        state.admittedDeferred.push({ path: entry.path, kind: entry.kind, sha256: cSha });
      }

      if (typeof Worker === "function") {
        const w = new Worker("/assets/v5/v5-decode-worker.mjs", { type: "module" });
        w.addEventListener("message", (ev) => {
          if (ev.data && ev.data.ready) state.workerReady = true;
        });
        w.postMessage({ kind: "ping", flavor, renderer_generation: 1 });
      }

      if (loadedModules.generation_host && typeof loadedModules.generation_host.activateDeferredRenderer === "function") {
        activeRenderer = await loadedModules.generation_host.activateDeferredRenderer({
          state,
          flavor,
          manifest,
          modules: loadedModules,
          setStatus,
          setAlert,
          recordMark,
        });
      }
      recordMark("deferred_bootstrap_admitted");
    } catch (err) {
      state.playing = false;
      if (playBtn) playBtn.setAttribute("aria-pressed", "false");
      state.refusal = String(err?.message || err);
      state.manifestVerified = false;
      setAlert(`Static checkpoint retained (${state.refusal})`);
      setStatus(`Static checkpoint retained (${state.refusal})`);
    }
  };

  const activateParallax2D = async (options = {}) => {
    try {
      if (!verifiedManifest) {
        if (!bootstrapPromise) bootstrapPromise = runPostHydrationTrigger();
        await bootstrapPromise;
      }
      if (!verifiedManifest || !state.manifestVerified) {
        throw new Error(state.refusal || "manifest_unverified");
      }
      if (!parallaxController) {
        recordMark("parallax_2d_activation_requested");
        for (const kind of ["parallax_2d", "parallax_renderer"]) {
          const entry = verifiedManifest.entries.find((e) => e.kind === kind);
          if (!entry) throw new Error(`missing_deferred_entry:${kind}`);
          if (!loadedModules[kind]) {
            const { sha256: cSha } = await fetchAndVerifyDeferredEntry(entry);
            state.parallaxAdmitted.push({ path: entry.path, kind: entry.kind, sha256: cSha });
          }
        }
        parallaxController = await loadedModules.parallax_renderer.activateParallax2D({
          state,
          bridge: loadedModules.parallax_2d,
          activeRenderer,
          setStatus,
          setAlert,
          recordMark,
          options,
        });
      }
      if (parallaxBtn) parallaxBtn.setAttribute("aria-pressed", "true");
      return parallaxController;
    } catch (err) {
      const msg = String(err?.message || err);
      state.refusal = msg;
      setAlert(`2D Parallax activation refused (${msg})`);
      setStatus(`2D Parallax activation refused (${msg})`);
      throw err;
    }
  };

  window.__jenevelleV5State = state;
  window.__jenevelleV5Parallax = {
    activate: activateParallax2D,
    getController: () => parallaxController,
  };

  const start = () => {
    requestAnimationFrame(() => {
      recordMark("first_semantic_paint");
      hydrateControls();
      recordMark("controls_hydrated");
      if (params.get("deferTrigger") !== "0") {
        setTimeout(() => {
          bootstrapPromise = runPostHydrationTrigger();
          void bootstrapPromise;
        }, 0);
      }
    });
  };

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", start, { once: true });
  } else {
    start();
  }
}
