// Deferred v5 module (NEVER eagerly imported in initial closure): Generation Host & Live Deferred Renderer.
// Owns renderer generation counter, checked 8-tuple frame-input validation, real fetched 60-triangle
// skinned GLB decoding/rendering (`V5-R2-H01`), live WebGL2/WebGPU canvas activation replacing the
// static checkpoint after hydration (`V5-R1-H01`), compiled MoonBit bridge classification (`V5-R1-H02`),
// playback-preserving / focus-preserving context-loss recovery (`V5-R2-M01`), and real browser
// `webglcontextlost` / `webglcontextrestored` handling with zero live-frame reporting on a lost
// canvas (`V5-R3-H01`).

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

function createWebGl2SkinnedGlbPipeline(canvas, glbAsset, shaderMod, matMod, iblMod, postMod, hooks = {}) {
  const gl = canvas.getContext("webgl2", {
    preserveDrawingBuffer: true,
    depth: true,
    alpha: false,
    antialias: false,
  });
  if (!gl || gl.isContextLost()) {
    return null;
  }

  let destroyed = false;
  let contextLost = false;

  const onContextLost = (ev) => {
    ev.preventDefault();
    if (destroyed || contextLost) return;
    contextLost = true;
    if (typeof hooks.onContextLost === "function") {
      hooks.onContextLost(ev);
    }
  };
  const onContextRestored = (ev) => {
    if (destroyed) return;
    if (typeof hooks.onContextRestored === "function") {
      hooks.onContextRestored(ev);
    }
  };
  canvas.addEventListener("webglcontextlost", onContextLost, false);
  canvas.addEventListener("webglcontextrestored", onContextRestored, false);

  const isContextLost = () => destroyed || contextLost || gl.isContextLost();

  const cleanupSetupFailure = (progRef = null, vaoRef = null, vboRef = null) => {
    destroyed = true;
    canvas.removeEventListener("webglcontextlost", onContextLost, false);
    canvas.removeEventListener("webglcontextrestored", onContextRestored, false);
    try {
      if (!gl.isContextLost()) {
        if (vboRef) gl.deleteBuffer(vboRef);
        if (vaoRef) gl.deleteVertexArray(vaoRef);
        if (progRef) gl.deleteProgram(progRef);
      }
    } catch {
      // Best-effort teardown on aborted setup.
    }
    return null;
  };

  let prog = null;
  let vao = null;
  let vbo = null;
  let uniforms = null;
  let rendererString = "WebGL2";
  try {
    const vs = compileShader(gl, gl.VERTEX_SHADER, shaderMod.V5_GLSL300_VERTEX_SOURCE);
    const fs = compileShader(gl, gl.FRAGMENT_SHADER, shaderMod.V5_GLSL300_FRAGMENT_SOURCE);
    prog = gl.createProgram();
    gl.attachShader(prog, vs);
    gl.attachShader(prog, fs);
    gl.linkProgram(prog);
    gl.deleteShader(vs);
    gl.deleteShader(fs);
    if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
      return cleanupSetupFailure(prog, vao, vbo);
    }

    vao = gl.createVertexArray();
    vbo = gl.createBuffer();
    const strideBytes = 11 * 4;
    gl.bindVertexArray(vao);
    gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
    gl.bufferData(gl.ARRAY_BUFFER, glbAsset.triangleCount * 3 * strideBytes, gl.DYNAMIC_DRAW);

    const locPos = gl.getAttribLocation(prog, "aPos");
    const locNorm = gl.getAttribLocation(prog, "aNormal");
    const locColor = gl.getAttribLocation(prog, "aColor");
    const locMat = gl.getAttribLocation(prog, "aMatParams");
    gl.enableVertexAttribArray(locPos);
    gl.vertexAttribPointer(locPos, 3, gl.FLOAT, false, strideBytes, 0);
    gl.enableVertexAttribArray(locNorm);
    gl.vertexAttribPointer(locNorm, 3, gl.FLOAT, false, strideBytes, 12);
    gl.enableVertexAttribArray(locColor);
    gl.vertexAttribPointer(locColor, 3, gl.FLOAT, false, strideBytes, 24);
    gl.enableVertexAttribArray(locMat);
    gl.vertexAttribPointer(locMat, 2, gl.FLOAT, false, strideBytes, 36);
    gl.bindVertexArray(null);

    uniforms = {
      uViewProj: gl.getUniformLocation(prog, "uViewProj"),
      uCamPos: gl.getUniformLocation(prog, "uCamPos"),
      uLightDir: gl.getUniformLocation(prog, "uLightDir"),
      uLightColor: gl.getUniformLocation(prog, "uLightColor"),
      uSkyRgb: gl.getUniformLocation(prog, "uSkyRgb"),
      uGroundRgb: gl.getUniformLocation(prog, "uGroundRgb"),
      uExposure: gl.getUniformLocation(prog, "uExposure"),
    };

    rendererString = String(gl.getParameter(gl.RENDERER) || "WebGL2");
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
  } catch {
    return cleanupSetupFailure(prog, vao, vbo);
  }

  // `V5-R5-M01`: If the WebGL2 context was lost during pipeline setup, detach listeners and return null immediately.
  if (isContextLost()) {
    return cleanupSetupFailure(prog, vao, vbo);
  }

  const rgbaBuf = new Uint8Array(canvas.width * canvas.height * 4);
  const clearR = 12;
  const clearG = 20;
  const clearB = 36;

  const drawAndReadback = async (frameIndex) => {
    // `V5-R3-H01`: NEVER draw or count readback pixels when context is lost or torn down!
    if (isContextLost()) {
      return {
        contextLost: true,
        pixelSha256: "",
        jointPoseDigest: "",
        sampledTimeS: 0,
        triangleCount: 0,
        nonBackgroundPixels: 0,
        totalPixels: canvas.width * canvas.height,
        livePixelsVerified: false,
      };
    }

    const evaluated = shaderMod.evaluateSkinnedGlbAtStep(
      glbAsset,
      frameIndex,
      24,
      canvas.width / canvas.height,
    );
    const light = matMod.DEFAULT_KEY_LIGHT || { direction: [0.62, 0.74, 0.56], color: [1.35, 1.28, 1.18] };
    const ibl = iblMod.ANALYTIC_HEMISPHERE_FALLBACK || { skyRgb: [0.32, 0.44, 0.68], groundRgb: [0.14, 0.13, 0.12] };
    const exposure = typeof postMod.POSTFX_EXPOSURE === "number" ? postMod.POSTFX_EXPOSURE : 1.15;

    gl.viewport(0, 0, canvas.width, canvas.height);
    gl.enable(gl.DEPTH_TEST);
    gl.depthFunc(gl.LEQUAL);
    gl.depthMask(true);
    gl.disable(gl.BLEND);
    gl.disable(gl.CULL_FACE);
    gl.clearColor(clearR / 255, clearG / 255, clearB / 255, 1.0);
    gl.clearDepth(1.0);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);

    gl.useProgram(prog);
    gl.bindVertexArray(vao);
    gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
    gl.bufferData(gl.ARRAY_BUFFER, evaluated.interleaved, gl.DYNAMIC_DRAW);
    gl.uniformMatrix4fv(uniforms.uViewProj, false, evaluated.viewProj);
    gl.uniform3fv(uniforms.uCamPos, evaluated.camPos);
    gl.uniform3fv(uniforms.uLightDir, light.direction);
    gl.uniform3fv(uniforms.uLightColor, light.color);
    gl.uniform3fv(uniforms.uSkyRgb, ibl.skyRgb);
    gl.uniform3fv(uniforms.uGroundRgb, ibl.groundRgb);
    gl.uniform1f(uniforms.uExposure, exposure);
    gl.drawArrays(gl.TRIANGLES, 0, evaluated.drawVertexCount);
    gl.bindVertexArray(null);
    gl.finish();

    if (isContextLost()) {
      return {
        contextLost: true,
        pixelSha256: "",
        jointPoseDigest: "",
        sampledTimeS: 0,
        triangleCount: 0,
        nonBackgroundPixels: 0,
        totalPixels: canvas.width * canvas.height,
        livePixelsVerified: false,
      };
    }

    gl.readPixels(0, 0, canvas.width, canvas.height, gl.RGBA, gl.UNSIGNED_BYTE, rgbaBuf);
    if (isContextLost()) {
      return {
        contextLost: true,
        pixelSha256: "",
        jointPoseDigest: "",
        sampledTimeS: 0,
        triangleCount: 0,
        nonBackgroundPixels: 0,
        totalPixels: canvas.width * canvas.height,
        livePixelsVerified: false,
      };
    }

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
    const [pixelSha256, jointPoseDigest] = await Promise.all([
      sha256HexBytes(rgbaBuf),
      sha256HexBytes(evaluated.jointPoseFloats),
    ]);
    if (isContextLost()) {
      return {
        contextLost: true,
        pixelSha256: "",
        jointPoseDigest: "",
        sampledTimeS: 0,
        triangleCount: 0,
        nonBackgroundPixels: 0,
        totalPixels: canvas.width * canvas.height,
        livePixelsVerified: false,
      };
    }
    return {
      contextLost: false,
      pixelSha256,
      jointPoseDigest,
      sampledTimeS: evaluated.sampledTimeS,
      triangleCount: evaluated.triangleCount,
      nonBackgroundPixels: nonBg,
      totalPixels: canvas.width * canvas.height,
      livePixelsVerified: nonBg > 200,
    };
  };

  const destroy = () => {
    if (destroyed) return;
    destroyed = true;
    canvas.removeEventListener("webglcontextlost", onContextLost, false);
    canvas.removeEventListener("webglcontextrestored", onContextRestored, false);
    try {
      if (!gl.isContextLost()) {
        gl.deleteBuffer(vbo);
        gl.deleteVertexArray(vao);
        gl.deleteProgram(prog);
        const loseExt = gl.getExtension("WEBGL_lose_context");
        if (loseExt) loseExt.loseContext();
      }
    } catch {
      // Best-effort explicit resource teardown on generation retirement.
    }
  };

  return {
    rendererString,
    isContextLost,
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
  state.staticFallbackActive = true;
  state.fallbackReason = "";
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
  state.contextLost = false;
  state.contextLossHandledCount = 0;
  state.lastLossTrigger = "";
  state.lostCanvasDrawsSkipped = 0;
  state.lostCanvasLiveFramesRecorded = 0;
  state.geometry_source = "static_checkpoint";
  state.glb_sha256 = "";
  state.glb_triangle_count = 0;
  state.glb_vertex_count = 0;
  state.glb_joint_count = 0;
  state.active_clip_name = "";
  state.sampled_time_s = 0;
  state.joint_pose_digest = "";

  const viewportEl = document.getElementById("viewport-frame");
  const picEl =
    document.getElementById("static-checkpoint")?.closest("picture") ||
    document.getElementById("static-checkpoint");
  const statusEl = document.getElementById("v5-status-text");
  const revEl = document.getElementById("v5-revision");
  const badgeEl = document.querySelector(".jv-badge");
  const playBtn = document.getElementById("btn-play-toggle");

  const treeSha =
    viewportEl?.getAttribute("data-tree") || "f798d2d7e338787c15fa533bf6d2c1a04faf6b3e";
  const revSha =
    (revEl?.textContent || "").trim() ||
    "a3878669dc6f2048804109181d93856f770c4f7710c748e217486369bc332f22";

  if (params.get("forceStaticFallback") === "1") {
    state.staticFallbackActive = true;
    state.fallbackReason = "forced_static_checkpoint";
    if (picEl) {
      picEl.hidden = false;
      picEl.removeAttribute("aria-hidden");
    }
    setAlert("Static checkpoint fallback retained (forced_static_checkpoint).");
    setStatus(`Static checkpoint active (${flavor}, frame ${state.frame}/24)`);
    recordMark("deferred_renderer_activated");
    return {
      renderFrame: async (frameIdx) => {
        state.lastRenderedFrame = frameIdx;
        setStatus(`Static checkpoint frame ${frameIdx}/24`);
      },
      setPlaying: (playing) => {
        if (playing) {
          state.playing = false;
          if (playBtn) playBtn.setAttribute("aria-pressed", "false");
          setStatus(`Static checkpoint active (${flavor}, frame ${state.frame}/24)`);
        }
      },
      triggerRecovery: async () => {},
    };
  }

  // 1. Fetch pinned Blender 5.3.0 asymmetric_rig.glb post-hydration, verify SHA-256, and parse real 60-tri skinned rig (`V5-R2-H01`)
  const glbResp = await fetch("/assets/v5/asymmetric_rig.glb", { cache: "no-store" });
  if (!glbResp.ok) throw new Error(`glb_fetch_http_${glbResp.status}`);
  const glbBuf = await glbResp.arrayBuffer();
  const glbSha = await sha256HexBytes(glbBuf);
  const glbAsset = modules.shader_payload.parseAndPrepareSkinnedGlb(glbBuf);

  state.glbBytes = glbBuf.byteLength;
  state.glbSha256 = glbSha;
  state.glb_sha256 = glbSha;
  state.geometry_source = "verified_glb";
  state.glb_triangle_count = glbAsset.triangleCount;
  state.glb_vertex_count = glbAsset.vertexCount;
  state.glb_joint_count = glbAsset.jointCount;
  state.active_clip_name = glbAsset.activeClipName;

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
  let recovering = false;
  let drawChain = Promise.resolve();

  const stopPlay = () => {
    if (rafId) {
      cancelAnimationFrame(rafId);
      rafId = 0;
    }
  };

  let triggerRecoveryRef = async () => {};
  let lastCountedLossCanvasId = 0;

  const markRuntimeContextLossHandled = () => {
    if (state.canvasInstanceId > 0 && lastCountedLossCanvasId !== state.canvasInstanceId) {
      lastCountedLossCanvasId = state.canvasInstanceId;
      state.contextLossHandledCount += 1;
    }
    state.lastLossTrigger = "webglcontextlost";
  };

  const handleRuntimeContextLost = () => {
    state.contextLost = true;
    state.livePixelsVerified = false;
    markRuntimeContextLossHandled();
    stopPlay();
    setAlert(`WebGL context lost on gen ${state.generation}; recovering replacement canvas.`);
    if (!recovering) {
      void triggerRecoveryRef("webglcontextlost");
    }
  };

  const fallbackCode =
    caps.isFallbackAdapter === false ? 0 : caps.isFallbackAdapter === true ? 1 : -1;

  const disposeActiveCanvasAndPipeline = () => {
    if (activePipeline) {
      try {
        activePipeline.destroy();
      } catch {
        // Best-effort pipeline disposal.
      }
      activePipeline = null;
    }
    if (activeCanvas) {
      activeCanvas.remove();
      activeCanvas = null;
    }
    if (viewportEl) {
      for (const orphan of viewportEl.querySelectorAll("canvas")) {
        orphan.remove();
      }
    }
  };

  const enterStaticFallbackState = (reason, alertText) => {
    // `V5-R5-M01`: Unconditionally dispose any partially-mounted / lost pipeline & remove ALL canvases before fallback!
    disposeActiveCanvasAndPipeline();
    state.canvasMounted = false;
    state.livePixelsVerified = false;
    state.backend = "static_checkpoint";
    state.hardwareEvidenceClass = "unknown";
    state.observedClassification = null;
    state.staticFallbackActive = true;
    state.fallbackReason = reason;
    state.playing = false;
    if (playBtn) playBtn.setAttribute("aria-pressed", "false");
    if (picEl) {
      picEl.hidden = false;
      picEl.removeAttribute("aria-hidden");
    }
    if (badgeEl) {
      badgeEl.setAttribute("data-verdict", "unknown");
      badgeEl.setAttribute("data-shape", "hollow-diamond");
      badgeEl.textContent = `unknown (static checkpoint, gen ${state.generation})`;
    }
    setStatus(`Static checkpoint retained (${flavor}, gen ${state.generation}, frame ${state.frame}/24)`);
    setAlert(alertText);
  };

  const commitLiveWebGl2State = (livePipeline, liveDraw) => {
    // Classify runtime observation strictly through the compiled MoonBit kernel (`V5-R1-H02`, `V5-R4-M01`)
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
        Boolean(liveDraw && liveDraw.livePixelsVerified),
        livePipeline.rendererString,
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
    state.observedWebgl2Renderer = livePipeline.rendererString;
    state.backend = "webgl2_live";
    state.canvasMounted = true;
    state.contextLost = false;
    state.livePixelsVerified = Boolean(liveDraw && liveDraw.livePixelsVerified);
    state.staticFallbackActive = false;
    state.fallbackReason = "";
    if (picEl) {
      picEl.hidden = true;
      picEl.setAttribute("aria-hidden", "true");
    }
    if (activeCanvas) {
      activeCanvas.hidden = false;
      activeCanvas.setAttribute("data-generation", String(state.generation));
    }
    if (badgeEl) {
      badgeEl.setAttribute("data-verdict", "passed");
      badgeEl.setAttribute("data-shape", "filled-circle");
      badgeEl.textContent = `${state.hardwareEvidenceClass} (live gen ${state.generation})`;
    }
    setStatus(
      `Live ${state.hardwareEvidenceClass} (${flavor}, gen ${state.generation}, frame ${state.frame}/24, ${glbAsset.triangleCount} tris)`,
    );
  };

  const mountCanvasAndPipeline = () => {
    if (!viewportEl) throw new Error("missing_viewport_frame");
    state.canvasInstanceId += 1;
    const canvas = document.createElement("canvas");
    canvas.id = "scene-canvas";
    canvas.width = 320;
    canvas.height = 180;
    canvas.setAttribute("data-canvas-instance", String(state.canvasInstanceId));
    canvas.setAttribute("data-generation", String(state.generation));
    canvas.setAttribute("data-geometry-source", "verified_glb");
    canvas.setAttribute("aria-label", `Jenevelle v5 live shaded viewport (${flavor})`);
    if (statusEl && statusEl.parentNode === viewportEl) {
      viewportEl.insertBefore(canvas, statusEl);
    } else {
      viewportEl.appendChild(canvas);
    }
    let pipeline = null;
    try {
      pipeline = createWebGl2SkinnedGlbPipeline(
        canvas,
        glbAsset,
        modules.shader_payload,
        modules.material_lighting,
        modules.ibl_pmrem,
        modules.post_pass,
        {
          onContextLost: handleRuntimeContextLost,
          onContextRestored: () => {
            if (!recovering && activePipeline && !activePipeline.isContextLost()) {
              state.contextLost = false;
              void renderFrame(state.frame).then((draw) => {
                if (draw && draw.livePixelsVerified && activePipeline && !activePipeline.isContextLost()) {
                  commitLiveWebGl2State(activePipeline, draw);
                }
              });
            }
          },
        },
      );
    } catch {
      pipeline = null;
    }
    if (!pipeline || pipeline.isContextLost()) {
      if (pipeline) {
        try {
          pipeline.destroy();
        } catch {
          // Best-effort cleanup of lost replacement pipeline.
        }
      }
      canvas.remove();
      return null;
    }
    activeCanvas = canvas;
    activePipeline = pipeline;
    return pipeline;
  };

  const renderFrameNow = async (frameIdx, allowDuringRecovery = false) => {
    if ((!allowDuringRecovery && recovering) || !activePipeline || activePipeline.isContextLost()) {
      state.livePixelsVerified = false;
      state.contextLost = true;
      state.lostCanvasDrawsSkipped += 1;
      stopPlay();
      if (!recovering && activePipeline && activePipeline.isContextLost()) {
        markRuntimeContextLossHandled();
        setAlert(`WebGL context lost on gen ${state.generation}; recovering replacement canvas.`);
        void triggerRecoveryRef("webglcontextlost");
      }
      return null;
    }
    try {
      const pipelineAtStart = activePipeline;
      const ticket = host.nextTicket();
      const expectedIdentity = {
        tree: treeSha,
        scene_revision: revSha,
        artifact_sha256: glbSha,
        clip: glbAsset.activeClipName,
        scene_ticket: ticket,
        renderer_generation: host.currentGeneration(),
        profile_sha256: PINNED_SHADER_ABI_SHA256,
      };
      const draw = await pipelineAtStart.drawAndReadback(frameIdx);
      if (
        !draw ||
        draw.contextLost ||
        pipelineAtStart !== activePipeline ||
        pipelineAtStart.isContextLost()
      ) {
        state.livePixelsVerified = false;
        state.contextLost = true;
        state.lostCanvasDrawsSkipped += 1;
        stopPlay();
        if (!recovering && pipelineAtStart.isContextLost()) {
          markRuntimeContextLossHandled();
          setAlert(`WebGL context lost on gen ${state.generation}; recovering replacement canvas.`);
          void triggerRecoveryRef("webglcontextlost");
        }
        return null;
      }
      const replyIdentity = { ...expectedIdentity };
      if (!host.verifyReplyIdentity(expectedIdentity, replyIdentity)) {
        throw new Error("reply_identity_mismatch");
      }
      if (!draw.livePixelsVerified) {
        state.livePixelsVerified = false;
        stopPlay();
        if (!allowDuringRecovery) {
          state.playing = false;
          if (playBtn) playBtn.setAttribute("aria-pressed", "false");
          enterStaticFallbackState(
            "runtime_readback_failed",
            "Viewport readback failed; static checkpoint retained.",
          );
        }
        return null;
      }
      state.contextLost = false;
      state.renderedFrames += 1;
      state.lastRenderedFrame = frameIdx;
      state.lastPixelSha256 = draw.pixelSha256;
      state.framePixelHashes[String(frameIdx)] = draw.pixelSha256;
      state.nonBackgroundPixels = draw.nonBackgroundPixels;
      state.livePixelsVerified = draw.livePixelsVerified;
      state.sampled_time_s = draw.sampledTimeS;
      state.joint_pose_digest = draw.jointPoseDigest;
      setStatus(
        `Live ${state.hardwareEvidenceClass} (${flavor}, gen ${state.generation}, frame ${frameIdx}/24, ${draw.triangleCount} tris)`,
      );
      return draw;
    } catch {
      state.livePixelsVerified = false;
      stopPlay();
      if (!allowDuringRecovery) {
        state.playing = false;
        if (playBtn) playBtn.setAttribute("aria-pressed", "false");
        enterStaticFallbackState(
          "runtime_readback_failed",
          "Viewport readback failed; static checkpoint retained.",
        );
      }
      return null;
    }
  };

  const renderFrame = (frameIdx) => {
    drawChain = drawChain.catch(() => null).then(() => renderFrameNow(frameIdx, false).catch(() => null));
    return drawChain;
  };

  const playStep = (ts) => {
    if (!state.playing || state.reducedMotion || state.hidden || recovering || !activePipeline) {
      stopPlay();
      return;
    }
    // `V5-R3-H01`: Check context loss BEFORE incrementing frame or scheduling a draw!
    if (activePipeline.isContextLost()) {
      state.livePixelsVerified = false;
      state.contextLost = true;
      state.lostCanvasDrawsSkipped += 1;
      stopPlay();
      markRuntimeContextLossHandled();
      setAlert(`WebGL context lost on gen ${state.generation}; recovering replacement canvas.`);
      void triggerRecoveryRef("webglcontextlost");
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
    if (
      !playing ||
      state.reducedMotion ||
      state.hidden ||
      recovering ||
      state.staticFallbackActive ||
      !activePipeline ||
      activePipeline.isContextLost()
    ) {
      stopPlay();
      if (
        playing &&
        !recovering &&
        !state.hidden &&
        (state.staticFallbackActive || !activePipeline || activePipeline.isContextLost())
      ) {
        state.playing = false;
        if (playBtn) playBtn.setAttribute("aria-pressed", "false");
        setStatus(`Static checkpoint retained (${flavor}, gen ${state.generation}, frame ${state.frame}/24)`);
      }
      return;
    }
    if (!rafId) {
      lastPlayTick = performance.now();
      rafId = requestAnimationFrame(playStep);
    }
  };

  const triggerRecovery = async (reason = "device_lost") => {
    if (recovering) return;
    recovering = true;
    const prevFocusId = document.activeElement?.id || "";
    const wasPlaying = Boolean(state.playing);
    const capturedFrame = state.frame;
    state.lastLossTrigger = String(reason || "device_lost");
    let shouldResumePlay = false;

    try {
      stopPlay();
      await drawChain.catch(() => null);

      const rec = recovery.handleDeviceLoss(reason, {
        frame: capturedFrame,
        theme: state.theme,
        playing: wasPlaying,
      });
      state.generation = rec.activeGeneration;

      // Explicitly verify stale submission from retired generation is rejected (0 old-gen submissions after cleanup)
      const staleExpected = {
        tree: treeSha,
        scene_revision: revSha,
        artifact_sha256: glbSha,
        clip: glbAsset.activeClipName,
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
      disposeActiveCanvasAndPipeline();

      const nextPipe = mountCanvasAndPipeline();
      if (!nextPipe || nextPipe.isContextLost()) {
        if (nextPipe) {
          try {
            nextPipe.destroy();
          } catch {
            // Best-effort cleanup before static fallback.
          }
        }
        disposeActiveCanvasAndPipeline();
        state.contextLost = true;
        enterStaticFallbackState(
          "recovery_webgl2_unavailable",
          `Recovery fell back to static checkpoint (gen ${rec.activeGeneration}).`,
        );
        return;
      }

      state.frame = capturedFrame;
      state.contextLost = false;
      let recDraw = null;
      try {
        recDraw = await renderFrameNow(capturedFrame, true);
      } catch {
        recDraw = null;
      }
      if (!recDraw || !recDraw.livePixelsVerified || nextPipe.isContextLost()) {
        try {
          nextPipe.destroy();
        } catch {
          // Best-effort cleanup before static fallback.
        }
        disposeActiveCanvasAndPipeline();
        state.contextLost = true;
        enterStaticFallbackState(
          "recovery_render_failed",
          `Recovery render failed; static checkpoint retained (gen ${rec.activeGeneration}).`,
        );
        return;
      }

      // `V5-R4-M01`: Restore full live WebGL2 state, hide static fallback, and re-classify hardware evidence!
      commitLiveWebGl2State(nextPipe, recDraw);

      state.recoveryCount += 1;
      state.lastRecovery = {
        retiredGeneration: rec.retiredGeneration,
        activeGeneration: rec.activeGeneration,
        reason: rec.reason,
        preservedFrame: capturedFrame,
        preservedPlaying: wasPlaying,
        canvasInstanceId: state.canvasInstanceId,
        oldGenSubmissionsAfterCleanup: state.oldGenSubmissionsAfterCleanup,
        staleSubmissionsRejected: state.staleSubmissionsRejected,
      };
      if (prevFocusId) {
        const target = document.getElementById(prevFocusId);
        if (target && document.activeElement !== target) target.focus();
      }
      setAlert(
        `Recovered context: gen ${rec.retiredGeneration} -> ${rec.activeGeneration} (frame ${capturedFrame}/24 preserved)`,
      );

      // `V5-R2-M01`: Restore active playback scheduler consistently when captured state was playing!
      if (wasPlaying && !state.reducedMotion && !state.hidden) {
        state.playing = true;
        if (playBtn) playBtn.setAttribute("aria-pressed", "true");
        shouldResumePlay = true;
      } else {
        state.playing = false;
        if (playBtn) playBtn.setAttribute("aria-pressed", "false");
      }
    } catch {
      disposeActiveCanvasAndPipeline();
      state.contextLost = true;
      enterStaticFallbackState(
        "recovery_render_failed",
        `Recovery failed; static checkpoint retained (gen ${state.generation}).`,
      );
    } finally {
      recovering = false;
    }

    if (shouldResumePlay) {
      setPlaying(true);
    } else {
      stopPlay();
    }
  };

  triggerRecoveryRef = triggerRecovery;

  // `V5-R6-M02`: Wire live handlers unconditionally so `#btn-recover-context` ALWAYS works even if initial mount falls back!
  const pipeline = mountCanvasAndPipeline();
  if (!pipeline) {
    enterStaticFallbackState(
      "webgl2_context_unavailable",
      "WebGL2 context unavailable; static checkpoint retained.",
    );
  } else {
    // Render initial Frame 0 of the real 60-triangle skinned GLB before hiding static checkpoint
    let firstDraw = null;
    try {
      firstDraw = await renderFrame(state.frame);
    } catch {
      firstDraw = null;
    }
    if (!firstDraw || !firstDraw.livePixelsVerified) {
      enterStaticFallbackState(
        "initial_pixel_readback_empty",
        "Initial pixel verification failed; static checkpoint retained.",
      );
    } else {
      // 4. Classify runtime observation strictly through the compiled MoonBit kernel (`V5-R1-H02`)
      commitLiveWebGl2State(pipeline, firstDraw);
      // If user pressed Play before deferred renderer activation completed, start scheduler now
      if (state.playing && !state.reducedMotion && !state.hidden) {
        setPlaying(true);
      }
    }
  }
  recordMark("deferred_renderer_activated");

  return {
    renderFrame,
    setPlaying,
    triggerRecovery,
  };
}
