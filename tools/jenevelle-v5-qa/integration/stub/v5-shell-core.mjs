// Strict-CSP Jenevelle v5 Eager Shell Core (`N10-A`, Wave 1).
// Zero eval, zero new Function, zero inline scripts, zero innerHTML,
// and ZERO eager import edges into any deferred v5 module.
// Performs semantic paint + TEA control hydration BEFORE firing the single
// post-hydration trigger that validates the canonical deferred manifest root
// SHA-256 and verifies each deferred chunk digest at the asset boundary.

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
  };

  const statusEl = document.getElementById("v5-status-text");
  const setStatus = (msg) => {
    if (statusEl) statusEl.textContent = msg;
  };

  const hydrateControls = () => {
    const playBtn = document.getElementById("btn-play-toggle");
    if (playBtn) {
      playBtn.addEventListener("click", () => {
        if (state.reducedMotion) {
          state.playing = false;
          state.frame = (state.frame + 1) % 25;
          setStatus(`Step mode frame ${state.frame}/24`);
        } else {
          state.playing = !state.playing;
          playBtn.setAttribute("aria-pressed", String(state.playing));
          setStatus(state.playing ? "Playing" : "Paused");
        }
      });
    }
    const stepBtn = document.getElementById("btn-step-next");
    if (stepBtn) {
      stepBtn.addEventListener("click", () => {
        state.frame = (state.frame + 1) % 25;
        setStatus(`Frame ${state.frame}/24`);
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
    document.addEventListener("visibilitychange", () => {
      state.hidden = Boolean(document.hidden);
      if (state.hidden) state.playing = false;
    });
    const vp = document.getElementById("viewport-frame");
    if (vp) vp.setAttribute("data-hydrated", "true");
  };

  // Single post-hydration trigger: fetches canonical manifest, checks exact SHA-256 root
  // against embedded `manifestRootSha256`, verifies each chunk digest at the asset boundary,
  // and dynamically imports only verified same-origin content-addressed deferred modules.
  const runPostHydrationTrigger = async () => {
    recordMark("deferred_manifest_trigger");
    const manifestUrl =
      params.get("tamperManifest") === "1"
        ? `/neg/tampered-manifest?flavor=${encodeURIComponent(flavor)}`
        : `/assets/v5/manifest-${manifestRootSha256}.json`;
    try {
      const resp = await fetch(manifestUrl, { cache: "no-store" });
      if (!resp.ok) {
        throw new Error(`manifest_http_${resp.status}`);
      }
      const rawBuf = await resp.arrayBuffer();
      const observedSha = await sha256Hex(rawBuf);
      if (observedSha !== manifestRootSha256) {
        throw new Error(`manifest_root_digest_mismatch:${observedSha}`);
      }
      const manifest = JSON.parse(new TextDecoder().decode(rawBuf));
      if (!manifest || manifest.schema !== "jenevelle-v5-deferred-manifest/1" || manifest.flavor !== flavor || !Array.isArray(manifest.entries)) {
        throw new Error("manifest_schema_invalid");
      }
      state.manifestVerified = true;
      recordMark("deferred_manifest_verified");

      const bootstrapKinds = new Set(["generation_host", "capability_probe", "recovery"]);
      for (const entry of manifest.entries) {
        if (!bootstrapKinds.has(entry.kind)) continue;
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
        if (entry.kind === "generation_host" && typeof mod.createGenerationHost === "function") {
          const host = mod.createGenerationHost(1);
          state.generation = host.currentGeneration();
        }
        state.admittedDeferred.push({ path: entry.path, kind: entry.kind, sha256: cSha });
      }

      if (typeof Worker === "function") {
        const w = new Worker("/assets/v5/v5-decode-worker.mjs", { type: "module" });
        w.addEventListener("message", (ev) => {
          if (ev.data && ev.data.ready) state.workerReady = true;
        });
        w.postMessage({ kind: "ping", flavor, renderer_generation: state.generation });
      }
      recordMark("deferred_bootstrap_admitted");
      setStatus(`Verified ${flavor} (${state.admittedDeferred.length} deferred chunks)`);
    } catch (err) {
      state.refusal = String(err?.message || err);
      state.manifestVerified = false;
      setStatus(`Static checkpoint retained (${state.refusal})`);
    }
  };

  window.__jenevelleV5State = state;

  const start = () => {
    requestAnimationFrame(() => {
      recordMark("first_semantic_paint");
      hydrateControls();
      recordMark("controls_hydrated");
      if (params.get("deferTrigger") !== "0") {
        setTimeout(() => {
          void runPostHydrationTrigger();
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
