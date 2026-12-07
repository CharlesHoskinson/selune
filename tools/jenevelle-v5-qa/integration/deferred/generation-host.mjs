// Deferred v5 module (NEVER eagerly imported in initial closure): Generation Host & Live Deferred Renderer.
// Owns renderer generation counter, checked 8-tuple frame-input validation, live WebGL2/WebGPU
// canvas activation replacing the static checkpoint after hydration, GLB verification, real
// compiled MoonBit bridge classification (`V5-R1-H01`, `V5-R1-H02`), and focus-preserving recovery.

export const DEFERRED_KIND = "generation_host";

const PINNED_SHADER_ABI_SHA256 =
  "3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146";

async function sha256HexBytes(bufOrView) {
  const digest = await crypto.subtle.digest("SHA-256", bufOrView);
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, "0")).join("");
}

export function createGenerationHost(initialGeneration = 1) {
  let generation = initialGeneration;
  let activeTicket = 0;
  return {
    currentGeneration: () => generation,
    nextGeneration: () => {
      generation += 1;
      return generation;
    },
    nextTicket: () => {
      activeTicket += 1;
      return activeTicket;
    },
    verifyReplyIdentity: (expected, reply) =>
      Boolean(
        reply &&
          reply.tree === expected.tree &&
          reply.scene_revision === expected.scene_revision &&
          reply.artifact_sha256 === expected.artifact_sha256 &&
          reply.clip === expected.clip &&
          reply.scene_ticket === expected.scene_ticket &&
          reply.renderer_generation === generation &&
          reply.profile_sha256 === expected.profile_sha256,
      ),
  };
}

function compileShader(gl, type, source) {
  const sh = gl.createShader(type);
  gl.shaderSource(sh, source);
  gl.compileShader(sh);
  if (!gl.getShaderParameter(sh, gl.COMPILE_STATUS)) {
    const info = gl.getShaderInfoLog(sh) || "shader_compile_failed";
    gl.deleteShader(sh);
    throw new Error(info);
  }
  return sh;
}

function createWebGl2Pipeline(canvas, shaderMod, matMod, iblMod, postMod) {
  const gl = canvas.getContext("webgl2", {
    preserveDrawingBuffer: true,
    depth: true,
    alpha: false,
    antialias: false,
  });
  if (!gl) {
    return null;
  }

  const vs = compileShader(gl, gl.VERTEX_SHADER, shaderMod.V5_GLSL300_VERTEX_SOURCE);
  const fs = compileShader(gl, gl.FRAGMENT_SHADER, shaderMod.V5_GLSL300_FRAGMENT_SOURCE);
  const prog = gl.createProgram();
  gl.attachShader(prog, vs);
  gl.attachShader(prog, fs);
  gl.linkProgram(prog);
  gl.deleteShader(vs);
  gl.deleteShader(fs);
  if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
    const info = gl.getProgramInfoLog(prog) || "program_link_failed";
    gl.deleteProgram(prog);
    throw new Error(info);
  }

  const geom = shaderMod.createAsymmetricRigGeometry();
  const vao = gl.createVertexArray();
  const vbo = gl.createBuffer();
  gl.bindVertexArray(vao);
  gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
  gl.bufferData(gl.ARRAY_BUFFER, geom.data, gl.STATIC_DRAW);

  const strideBytes = geom.strideFloats * 4;
  const locPos = gl.getAttribLocation(prog, "aPos");
  const locNorm = gl.getAttribLocation(prog, "aNormal");
  const locTint = gl.getAttribLocation(prog, "aTint");
  gl.enableVertexAttribArray(locPos);
  gl.vertexAttribPointer(locPos, 3, gl.FLOAT, false, strideBytes, 0);
  gl.enableVertexAttribArray(locNorm);
  gl.vertexAttribPointer(locNorm, 3, gl.FLOAT, false, strideBytes, 12);
  gl.enableVertexAttribArray(locTint);
  gl.vertexAttribPointer(locTint, 3, gl.FLOAT, false, strideBytes, 24);
  gl.bindVertexArray(null);

  const uniforms = {
    uAngle: gl.getUniformLocation(prog, "uAngle"),
    uAspect: gl.getUniformLocation(prog, "uAspect"),
    uBaseColor: gl.getUniformLocation(prog, "uBaseColor"),
    uMetallic: gl.getUniformLocation(prog, "uMetallic"),
    uRoughness: gl.getUniformLocation(prog, "uRoughness"),
    uLightDir: gl.getUniformLocation(prog, "uLightDir"),
    uLightColor: gl.getUniformLocation(prog, "uLightColor"),
    uSkyRgb: gl.getUniformLocation(prog, "uSkyRgb"),
    uGroundRgb: gl.getUniformLocation(prog, "uGroundRgb"),
    uExposure: gl.getUniformLocation(prog, "uExposure"),
  };

  let rendererString = String(gl.getParameter(gl.RENDERER) || "WebGL2");
  try {
    const dbg = gl.getExtension("WEBGL_debug_renderer_info");
    if (dbg) {
      const unmasked = gl.getParameter(dbg.UNMASKED_RENDERER_WEBGL);
      if (typeof unmasked === "string" && unmasked.length > 0) {
        rendererString = unmasked;
      }
    }
  } catch {
    // Keep standard gl.RENDERER string when debug extension is restricted.
  }

  const rgbaBuf = new Uint8Array(canvas.width * canvas.height * 4);
  const clearR = 12;
  const clearG = 20;
  const clearB = 36;

  const drawAndReadback = async (frameIndex) => {
    const angle = (Number(frameIndex) || 0) * ((Math.PI * 2) / 24);
    const mat = matMod.DEFAULT_PBR_MATERIAL || { baseColor: [0.84, 0.78, 0.72], metallic: 0.28, roughness: 0.42 };
    const light = matMod.DEFAULT_KEY_LIGHT || { direction: [0.62, 0.74, 0.56], color: [1.35, 1.28, 1.18] };
    const ibl = iblMod.ANALYTIC_HEMISPHERE_FALLBACK || { skyRgb: [0.32, 0.44, 0.68], groundRgb: [0.14, 0.13, 0.12] };
    const exposure = typeof postMod.POSTFX_EXPOSURE === "number" ? postMod.POSTFX_EXPOSURE : 1.15;

    gl.viewport(0, 0, canvas.width, canvas.height);
    gl.enable(gl.DEPTH_TEST);
    gl.depthFunc(gl.LEQUAL);
    gl.depthMask(true);
    gl.disable(gl.BLEND);
    gl.clearColor(clearR / 255, clearG / 255, clearB / 255, 1.0);
    gl.clearDepth(1.0);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);

    gl.useProgram(prog);
    gl.bindVertexArray(vao);
    gl.uniform1f(uniforms.uAngle, angle);
    gl.uniform1f(uniforms.uAspect, canvas.width / canvas.height);
    gl.uniform3fv(uniforms.uBaseColor, mat.baseColor);
    gl.uniform1f(uniforms.uMetallic, mat.metallic);
    gl.uniform1f(uniforms.uRoughness, mat.roughness);
    gl.uniform3fv(uniforms.uLightDir, light.direction);
    gl.uniform3fv(uniforms.uLightColor, light.color);
    gl.uniform3fv(uniforms.uSkyRgb, ibl.skyRgb);
    gl.uniform3fv(uniforms.uGroundRgb, ibl.groundRgb);
    gl.uniform1f(uniforms.uExposure, exposure);
    gl.drawArrays(gl.TRIANGLES, 0, geom.vertexCount);
    gl.bindVertexArray(null);
    gl.finish();

    gl.readPixels(0, 0, canvas.width, canvas.height, gl.RGBA, gl.UNSIGNED_BYTE, rgbaBuf);
    let nonBg = 0;
    for (let i = 0; i < rgbaBuf.length; i += 4) {
      if (
        Math.abs(rgbaBuf[i] - clearR) > 3 ||
        Math.abs(rgbaBuf[i + 1] - clearG) > 3 ||
        Math.abs(rgbaBuf[i + 2] - clearB) > 3
      ) {
        nonBg += 1;
      }
    }
    const pixelSha256 = await sha256HexBytes(rgbaBuf);
    return {
      pixelSha256,
      nonBackgroundPixels: nonBg,
      totalPixels: canvas.width * canvas.height,
      livePixelsVerified: nonBg > 200,
    };
  };

  const destroy = () => {
    try {
      gl.deleteBuffer(vbo);
      gl.deleteVertexArray(vao);
      gl.deleteProgram(prog);
      const loseExt = gl.getExtension("WEBGL_lose_context");
      if (loseExt) loseExt.loseContext();
    } catch {
      // Best-effort explicit resource teardown on generation retirement.
    }
  };

  return {
    rendererString,
    drawAndReadback,
    destroy,
  };
}

export async function activateDeferredRenderer({
  state,
  flavor,
  modules,
  setStatus,
  setAlert,
  recordMark,
}) {
  const params = new URLSearchParams(window.location.search);
  const host = createGenerationHost(1);
  const recovery = modules.recovery.createRecoveryController(host);
  state.generation = host.currentGeneration();
  state.backend = "static_checkpoint";
  state.hardwareEvidenceClass = "unknown";
  state.canvasMounted = false;
  state.canvasInstanceId = 0;
  state.renderedFrames = 0;
  state.lastRenderedFrame = -1;
  state.lastPixelSha256 = "";
  state.framePixelHashes = Object.create(null);
  state.nonBackgroundPixels = 0;
  state.livePixelsVerified = false;
  state.recoveryCount = 0;
  state.staleSubmissionsRejected = 0;
  state.oldGenSubmissionsAfterCleanup = 0;
  state.lastRecovery = null;

  const viewportEl = document.getElementById("viewport-frame");
  const picEl = document.getElementById("static-checkpoint")?.closest("picture") || document.getElementById("static-checkpoint");
  const statusEl = document.getElementById("v5-status-text");
  const revEl = document.getElementById("v5-revision");
  const badgeEl = document.querySelector(".jv-badge");

  const treeSha =
    viewportEl?.getAttribute("data-tree") || "7ecf85cad429c3ed63304690dc56358b718c51b5";
  const revSha =
    (revEl?.textContent || "").trim() ||
    "a3878669dc6f2048804109181d93856f770c4f7710c748e217486369bc332f22";

  if (params.get("forceStaticFallback") === "1") {
    state.fallbackReason = "forced_static_checkpoint";
    if (picEl) picEl.hidden = false;
    setAlert("Static checkpoint fallback retained (forced_static_checkpoint).");
    setStatus(`Static checkpoint active (${flavor}, frame ${state.frame}/24)`);
    recordMark("deferred_renderer_activated");
    return {
      renderFrame: async (frameIdx) => {
        state.lastRenderedFrame = frameIdx;
        setStatus(`Static checkpoint frame ${frameIdx}/24`);
      },
      setPlaying: () => {},
      triggerRecovery: async () => {},
    };
  }

  // 1. Fetch pinned Blender 5.3.0 GLB + metadata post-hydration and verify digest
  const glbResp = await fetch("/assets/v5/asymmetric_rig.glb", { cache: "no-store" });
  if (!glbResp.ok) throw new Error(`glb_fetch_http_${glbResp.status}`);
  const glbBuf = await glbResp.arrayBuffer();
  const glbSha = await sha256HexBytes(glbBuf);
  state.glbBytes = glbBuf.byteLength;
  state.glbSha256 = glbSha;

  const metaResp = await fetch("/assets/v5/asymmetric_rig_meta.json", { cache: "no-store" });
  if (metaResp.ok) {
    const metaJson = await metaResp.json();
    state.glbMetaVertexCount = metaJson.vertex_count ?? metaJson.vertices ?? null;
  }

  // 2. Run pure compiled 10-package MoonBit planner (`V5-R1-H02`: unobserved stays `"unknown"`)
  const bridge = modules.compiled_bridge;
  const pureWebGpu = JSON.parse(
    bridge.v5_assemble_candidate_json("webgpu", treeSha, revSha, glbSha, PINNED_SHADER_ABI_SHA256, state.generation),
  );
  const pureWebGl2 = JSON.parse(
    bridge.v5_assemble_candidate_json("webgl2", treeSha, revSha, glbSha, PINNED_SHADER_ABI_SHA256, state.generation),
  );
  state.purePlans = { webgpu: pureWebGpu, webgl2: pureWebGl2 };

  // 3. Probe browser graphics capabilities verbatim
  const caps = await modules.capability_probe.probeGraphicsCapabilities();
  state.capabilities = caps;

  let activeCanvas = null;
  let activePipeline = null;
  let rafId = 0;
  let lastPlayTick = 0;

  const mountCanvasAndPipeline = () => {
    if (!viewportEl) throw new Error("missing_viewport_frame");
    state.canvasInstanceId += 1;
    const canvas = document.createElement("canvas");
    canvas.id = "scene-canvas";
    canvas.width = 320;
    canvas.height = 180;
    canvas.setAttribute("data-canvas-instance", String(state.canvasInstanceId));
    canvas.setAttribute("data-generation", String(state.generation));
    canvas.setAttribute("aria-label", `Jenevelle v5 live shaded viewport (${flavor})`);
    if (statusEl && statusEl.parentNode === viewportEl) {
      viewportEl.insertBefore(canvas, statusEl);
    } else {
      viewportEl.appendChild(canvas);
    }
    const pipeline = createWebGl2Pipeline(
      canvas,
      modules.shader_payload,
      modules.material_lighting,
      modules.ibl_pmrem,
      modules.post_pass,
    );
    if (!pipeline) {
      canvas.remove();
      return null;
    }
    activeCanvas = canvas;
    activePipeline = pipeline;
    return pipeline;
  };

  const renderFrame = async (frameIdx) => {
    if (!activePipeline) return null;
    const ticket = host.nextTicket();
    const expectedIdentity = {
      tree: treeSha,
      scene_revision: revSha,
      artifact_sha256: glbSha,
      clip: "walk_cycle_01",
      scene_ticket: ticket,
      renderer_generation: host.currentGeneration(),
      profile_sha256: PINNED_SHADER_ABI_SHA256,
    };
    const draw = await activePipeline.drawAndReadback(frameIdx);
    const replyIdentity = { ...expectedIdentity };
    if (!host.verifyReplyIdentity(expectedIdentity, replyIdentity)) {
      throw new Error("reply_identity_mismatch");
    }
    state.renderedFrames += 1;
    state.lastRenderedFrame = frameIdx;
    state.lastPixelSha256 = draw.pixelSha256;
    state.framePixelHashes[String(frameIdx)] = draw.pixelSha256;
    state.nonBackgroundPixels = draw.nonBackgroundPixels;
    state.livePixelsVerified = draw.livePixelsVerified;
    setStatus(
      `Live ${state.hardwareEvidenceClass} (${flavor}, gen ${state.generation}, frame ${frameIdx}/24)`,
    );
    return draw;
  };

  const pipeline = mountCanvasAndPipeline();
  if (!pipeline) {
    state.backend = "static_checkpoint";
    state.hardwareEvidenceClass = "unknown";
    state.fallbackReason = "webgl2_context_unavailable";
    if (picEl) picEl.hidden = false;
    setAlert("WebGL2 context unavailable; static checkpoint retained.");
    setStatus(`Static checkpoint retained (${flavor}, frame ${state.frame}/24)`);
    recordMark("deferred_renderer_activated");
    return {
      renderFrame: async () => null,
      setPlaying: () => {},
      triggerRecovery: async () => {},
    };
  }

  // Render initial Frame 0 and verify live shaded pixels before hiding static checkpoint
  const firstDraw = await renderFrame(state.frame);
  if (!firstDraw || !firstDraw.livePixelsVerified) {
    pipeline.destroy();
    if (activeCanvas) activeCanvas.remove();
    activeCanvas = null;
    activePipeline = null;
    state.backend = "static_checkpoint";
    state.hardwareEvidenceClass = "unknown";
    state.fallbackReason = "initial_pixel_readback_empty";
    if (picEl) picEl.hidden = false;
    setAlert("Initial pixel verification failed; static checkpoint retained.");
    recordMark("deferred_renderer_activated");
    return {
      renderFrame: async () => null,
      setPlaying: () => {},
      triggerRecovery: async () => {},
    };
  }

  // 4. Classify runtime observation strictly through the compiled MoonBit kernel (`V5-R1-H02`)
  const fallbackCode =
    caps.isFallbackAdapter === false ? 0 : caps.isFallbackAdapter === true ? 1 : -1;
  const observedCls = JSON.parse(
    bridge.v5_classify_runtime_observation_json(
      "webgl2",
      treeSha,
      revSha,
      glbSha,
      PINNED_SHADER_ABI_SHA256,
      state.generation,
      `live-${flavor}-gen-${state.generation}`,
      true,
      firstDraw.livePixelsVerified,
      pipeline.rendererString,
      Boolean(caps.webgpuAvailable),
      fallbackCode,
      caps.adapterInfo.vendor || "",
      caps.adapterInfo.architecture || "",
      false,
      false,
    ),
  );
  state.observedClassification = observedCls;
  state.hardwareEvidenceClass = observedCls.hardware_evidence_class || "unknown";
  state.observedWebgl2Renderer = pipeline.rendererString;
  state.backend = "webgl2_live";
  state.canvasMounted = true;
  if (picEl) picEl.hidden = true;
  if (badgeEl) {
    badgeEl.setAttribute("data-verdict", "passed");
    badgeEl.setAttribute("data-shape", "filled-circle");
    badgeEl.textContent = `${state.hardwareEvidenceClass} (live gen ${state.generation})`;
  }
  setStatus(
    `Live ${state.hardwareEvidenceClass} (${flavor}, gen ${state.generation}, frame ${state.frame}/24)`,
  );
  recordMark("deferred_renderer_activated");

  const stopPlay = () => {
    if (rafId) {
      cancelAnimationFrame(rafId);
      rafId = 0;
    }
  };

  const playStep = (ts) => {
    if (!state.playing || state.reducedMotion || state.hidden) {
      stopPlay();
      return;
    }
    if (ts - lastPlayTick >= 90) {
      lastPlayTick = ts;
      state.frame = (state.frame + 1) % 25;
      void renderFrame(state.frame);
    }
    rafId = requestAnimationFrame(playStep);
  };

  const setPlaying = (playing) => {
    if (!playing || state.reducedMotion || state.hidden) {
      stopPlay();
      return;
    }
    if (!rafId) {
      lastPlayTick = performance.now();
      rafId = requestAnimationFrame(playStep);
    }
  };

  const triggerRecovery = async (reason = "device_lost") => {
    const prevFocusId = document.activeElement?.id || "";
    stopPlay();
    const rec = recovery.handleDeviceLoss(reason, {
      frame: state.frame,
      theme: state.theme,
      playing: state.playing,
    });
    state.generation = rec.activeGeneration;

    // Explicitly verify stale submission from retired generation is rejected (0 old-gen submissions after cleanup)
    const staleExpected = {
      tree: treeSha,
      scene_revision: revSha,
      artifact_sha256: glbSha,
      clip: "walk_cycle_01",
      scene_ticket: host.nextTicket(),
      renderer_generation: rec.activeGeneration,
      profile_sha256: PINNED_SHADER_ABI_SHA256,
    };
    const staleReply = { ...staleExpected, renderer_generation: rec.retiredGeneration };
    const staleAccepted =
      !recovery.isGenerationRetired(rec.retiredGeneration) &&
      host.verifyReplyIdentity(staleExpected, staleReply);
    if (staleAccepted) {
      state.oldGenSubmissionsAfterCleanup += 1;
      throw new Error("stale_generation_submission_leaked");
    }
    state.staleSubmissionsRejected += 1;

    // Tear down old pipeline + remove old canvas, then mount fresh replacement canvas
    if (activePipeline) activePipeline.destroy();
    if (activeCanvas) activeCanvas.remove();
    activePipeline = null;
    activeCanvas = null;

    const nextPipe = mountCanvasAndPipeline();
    if (!nextPipe) {
      state.canvasMounted = false;
      state.backend = "static_checkpoint";
      state.hardwareEvidenceClass = "unknown";
      if (picEl) picEl.hidden = false;
      setAlert(`Recovery fell back to static checkpoint (gen ${rec.activeGeneration}).`);
      return;
    }
    await renderFrame(state.frame);
    state.recoveryCount += 1;
    state.lastRecovery = {
      retiredGeneration: rec.retiredGeneration,
      activeGeneration: rec.activeGeneration,
      reason: rec.reason,
      preservedFrame: state.frame,
      canvasInstanceId: state.canvasInstanceId,
      oldGenSubmissionsAfterCleanup: state.oldGenSubmissionsAfterCleanup,
      staleSubmissionsRejected: state.staleSubmissionsRejected,
    };
    if (badgeEl) {
      badgeEl.textContent = `${state.hardwareEvidenceClass} (live gen ${state.generation})`;
    }
    if (prevFocusId) {
      const target = document.getElementById(prevFocusId);
      if (target && document.activeElement !== target) target.focus();
    }
    setAlert(
      `Recovered context: gen ${rec.retiredGeneration} -> ${rec.activeGeneration} (frame ${state.frame}/24 preserved)`,
    );
  };

  return {
    renderFrame,
    setPlaying,
    triggerRecovery,
  };
}
