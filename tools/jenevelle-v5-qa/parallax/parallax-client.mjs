// Strict-CSP deferred browser client for Jenevelle 2D Parallax live WebGL2 & WebGPU verification.
// Loads BOTH compiled MoonBit `v5_parallax/js_export` (`parallax_2d`) AND `parallax-2d-renderer.mjs`
// (`parallax_renderer`) strictly AFTER hydration via the content-addressed v5 deferred manifest,
// executes ALL WebGL2 rendering through a linear FBO + dedicated post-composition single-encode
// sRGB display pass (`P2D-R1-H06`), drives atlas & multi-layer checks from a persistent MoonBit
// `ParallaxPlanner` session (`P2D-R1-H01`, `P2D-R1-M05`), executes the real WebGPU WGSL render
// pipeline + queue.submit + mapAsync readback (`P2D-R1-H02`), and exposes byte-bound receipt
// admission on the live session (`P2D-R1-H03`).

const mainEl = document.querySelector("main.shell");
const statusEl = document.getElementById("status");
const glCanvas = document.getElementById("gl-test");
const showcaseCanvas = document.getElementById("showcase");
const activateBtn = document.getElementById("activate-parallax");

if (mainEl) mainEl.dataset.hydrated = "true";
if (statusEl) statusEl.textContent = "Shell hydrated (parallax deferred — not yet fetched).";

async function sha256Hex(bufOrView) {
  const digest = await crypto.subtle.digest("SHA-256", bufOrView);
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, "0")).join("");
}

async function fetchVerifiedDeferredModule(entry) {
  const resp = await fetch(entry.path, { cache: "no-store" });
  if (!resp.ok) throw new Error(`Deferred chunk HTTP ${resp.status}: ${entry.path}`);
  const buf = await resp.arrayBuffer();
  if (buf.byteLength !== entry.size_bytes) {
    throw new Error(`Deferred chunk size mismatch for ${entry.path}: ${buf.byteLength} != ${entry.size_bytes}`);
  }
  const actualSha = await sha256Hex(buf);
  if (actualSha !== entry.sha256) {
    throw new Error(`Deferred chunk SHA-256 mismatch for ${entry.path}`);
  }
  return import(entry.path);
}

// Render 640x360 side-by-side showcase (Left: haze OFF, Right: haze ON) via the linear FBO +
// dedicated post-composition single-encode sRGB display pass (`P2D-R1-H06`).
async function renderShowcaseScene(bridge, renderer) {
  const W = 640;
  const H = 360;
  const HALF = 320;
  const gl = showcaseCanvas.getContext("webgl2", {
    antialias: false,
    alpha: false,
    preserveDrawingBuffer: true,
  });
  if (!gl) return { ok: false, pixel_sha256: null };

  const engine = renderer.createLinearWebGl2ParallaxEngine(gl, bridge, W, H);
  const skyData = renderer.buildSkyLutFloat(H);
  const skyTex = renderer.makeGlFloatTexture(gl, 1, H, skyData);
  engine.setSkyLut(skyTex, H);

  const skyLayerData = new Float32Array(2 * H * 4);
  for (let y = 0; y < H; y += 1) {
    for (let x = 0; x < 2; x += 1) {
      const o = (y * 2 + x) * 4;
      skyLayerData[o] = skyData[y * 4];
      skyLayerData[o + 1] = skyData[y * 4 + 1];
      skyLayerData[o + 2] = skyData[y * 4 + 2];
      skyLayerData[o + 3] = 1.0;
    }
  }
  const skyLayerTex = renderer.makeGlFloatTexture(gl, 2, H, skyLayerData);

  function makeSilhouetteTex(w, h, ridgeFn, baseColor, shadeColor, accentFn = null) {
    const buf = new Float32Array(w * h * 4);
    for (let y = 0; y < h; y += 1) {
      for (let x = 0; x < w; x += 1) {
        const ridge = ridgeFn(x);
        const o = (y * w + x) * 4;
        if (y >= ridge) {
          const depth = Math.min(1, (y - ridge) / Math.max(1, h - ridge));
          const isRim = y - ridge < 3;
          let r = baseColor[0] * (1 - depth * 0.45) + shadeColor[0] * (depth * 0.45);
          let g = baseColor[1] * (1 - depth * 0.45) + shadeColor[1] * (depth * 0.45);
          let b = baseColor[2] * (1 - depth * 0.45) + shadeColor[2] * (depth * 0.45);
          let a = 1.0;
          if (isRim) {
            r *= 1.15;
            g *= 1.15;
            b *= 1.15;
          }
          if (accentFn) {
            const acc = accentFn(x, y, ridge);
            if (acc) {
              r = acc[0];
              g = acc[1];
              b = acc[2];
              a = acc[3];
            }
          }
          buf[o] = r;
          buf[o + 1] = g;
          buf[o + 2] = b;
          buf[o + 3] = a;
        }
      }
    }
    return renderer.makeGlFloatTexture(gl, w, h, buf);
  }

  const farMtnTex = makeSilhouetteTex(
    256,
    H,
    (x) => Math.floor(132 - 58 * Math.abs(Math.sin((x / 256) * Math.PI * 2)) - 22 * Math.sin((x / 256) * Math.PI * 6)),
    [0.05, 0.08, 0.16],
    [0.03, 0.04, 0.09],
  );
  const midHillTex = makeSilhouetteTex(
    256,
    H,
    (x) => Math.floor(196 - 42 * Math.sin((x / 256) * Math.PI * 2 + 0.8) - 14 * Math.cos((x / 256) * Math.PI * 8)),
    [0.04, 0.14, 0.12],
    [0.02, 0.07, 0.07],
  );
  const forestTex = makeSilhouetteTex(
    256,
    H,
    (x) => {
      const tree = (x % 32) - 16;
      const pine = Math.max(0, 38 - Math.abs(tree) * 2.5);
      return Math.floor(244 - pine - 10 * Math.sin((x / 256) * Math.PI * 4));
    },
    [0.03, 0.18, 0.07],
    [0.01, 0.08, 0.03],
  );
  const gameplayTex = makeSilhouetteTex(
    256,
    H,
    (x) => Math.floor(294 + 4 * Math.sin((x / 256) * Math.PI * 4)),
    [0.14, 0.09, 0.05],
    [0.06, 0.04, 0.02],
    (x, y, ridge) => (y >= ridge && y < ridge + 6 ? [0.10, 0.42, 0.12, 1.0] : null),
  );
  const playerBuf = new Float32Array(32 * 48 * 4);
  for (let y = 0; y < 48; y += 1) {
    for (let x = 0; x < 32; x += 1) {
      const o = (y * 32 + x) * 4;
      const head = Math.hypot(x - 16, y - 12) <= 7;
      const body = x >= 10 && x <= 22 && y >= 19 && y <= 44;
      const cape = x >= 6 && x <= 14 && y >= 22 && y <= 40;
      if (head) {
        playerBuf[o] = 0.92;
        playerBuf[o + 1] = 0.72;
        playerBuf[o + 2] = 0.42;
        playerBuf[o + 3] = 1.0;
      } else if (cape) {
        playerBuf[o] = 0.85;
        playerBuf[o + 1] = 0.16;
        playerBuf[o + 2] = 0.10;
        playerBuf[o + 3] = 1.0;
      } else if (body) {
        playerBuf[o] = 0.16;
        playerBuf[o + 1] = 0.36;
        playerBuf[o + 2] = 0.82;
        playerBuf[o + 3] = 1.0;
      }
    }
  }
  const playerTex = renderer.makeGlFloatTexture(gl, 32, 48, playerBuf);

  const fgBuf = new Float32Array(256 * H * 4);
  for (let y = 0; y < H; y += 1) {
    for (let x = 0; x < 256; x += 1) {
      const o = (y * 256 + x) * 4;
      const stalk = (x >= 28 && x <= 44 && y >= 250) || (x >= 200 && x <= 220 && y >= 230);
      const canopy = Math.hypot(x - 36, y - 245) < 28 || Math.hypot(x - 210, y - 228) < 34;
      if (stalk) {
        fgBuf[o] = 0.02;
        fgBuf[o + 1] = 0.04;
        fgBuf[o + 2] = 0.03;
        fgBuf[o + 3] = 1.0;
      } else if (canopy) {
        fgBuf[o] = 0.02;
        fgBuf[o + 1] = 0.07;
        fgBuf[o + 2] = 0.04;
        fgBuf[o + 3] = 0.75;
      }
    }
  }
  const fgTex = renderer.makeGlFloatTexture(gl, 256, H, fgBuf);

  engine.beginLinearPass(0, 0, 0, 1);
  const camX = 180;
  for (const [halfIdx, hazeStrength] of [
    [0, 0.0],
    [1, 1.0],
  ]) {
    const x0 = halfIdx * HALF;
    gl.enable(gl.SCISSOR_TEST);
    gl.scissor(x0, 0, HALF, H);
    engine.drawLayerUbo(skyLayerTex, [x0, 0, HALF, H, 0, 0, 1, 1, 0, 0, 0, 0, 0, H, H, 0]);
    engine.drawLayerUbo(farMtnTex, [x0, 0, HALF, H, (camX * 0.08) / 256, 0, HALF / 256, 1, 0.80, 0.20, hazeStrength, 1, 52, H, H, 1]);
    engine.drawLayerUbo(midHillTex, [x0, 0, HALF, H, (camX * 0.27) / 256, 0, HALF / 256, 1, 0.45, 0.20, hazeStrength, 1, 140, H, H, 1]);
    engine.drawLayerUbo(forestTex, [x0, 0, HALF, H, (camX * 0.60) / 256, 0, HALF / 256, 1, 0.20, 0.15, hazeStrength, 2, 196, H, H, 1]);
    engine.drawLayerUbo(gameplayTex, [x0, 0, HALF, H, (camX * 1.0) / 256, 0, HALF / 256, 1, 0, 0, 0, 0, 0, H, H, 1]);
    engine.drawLayerUbo(playerTex, [x0 + 144, 246, 32, 48, 0, 0, 1, 1, 0, 0, 0, 0, 0, 48, 48, 0]);
    engine.drawLayerUbo(fgTex, [x0, 0, HALF, H, (camX * 1.45) / 256, 0, HALF / 256, 1, 0, 0, 0, 0, 0, H, H, 1]);
    gl.disable(gl.SCISSOR_TEST);
  }
  engine.presentLinearToSrgb();
  const showcasePixels = engine.readDisplayFullTopDown();
  const pixelSha = await sha256Hex(showcasePixels);

  gl.deleteTexture(skyTex);
  gl.deleteTexture(skyLayerTex);
  gl.deleteTexture(farMtnTex);
  gl.deleteTexture(midHillTex);
  gl.deleteTexture(forestTex);
  gl.deleteTexture(gameplayTex);
  gl.deleteTexture(playerTex);
  gl.deleteTexture(fgTex);
  engine.destroy();
  return { ok: true, pixel_sha256: pixelSha };
}

let activeBridge = null;
let activeSessionId = -1;
let activeRendererGeneration = 3;

async function runLiveParallaxVerification(manifestUrl, candidateTreeHex) {
  const treeHex = candidateTreeHex || "0000000000000000000000000000000000000000";
  const manifestRes = await fetch(manifestUrl, { cache: "no-store" });
  if (!manifestRes.ok) throw new Error(`Deferred manifest fetch failed: ${manifestRes.status}`);
  const manifest = await manifestRes.json();
  const bridgeEntry = (manifest.entries || []).find((e) => e.kind === "parallax_2d");
  const rendererEntry = (manifest.entries || []).find((e) => e.kind === "parallax_renderer");
  if (!bridgeEntry || !rendererEntry) {
    throw new Error("Manifest missing deferred parallax_2d or parallax_renderer entry");
  }

  const bridge = await fetchVerifiedDeferredModule(bridgeEntry);
  const renderer = await fetchVerifiedDeferredModule(rendererEntry);
  activeBridge = bridge;

  const abiSha = bridge.parallax_abi_sha256();
  const sessionId = bridge.parallax_session_create(true);
  if (sessionId <= 0) throw new Error("parallax_session_create failed");
  activeSessionId = sessionId;

  const W = 320;
  const H = 180;
  const gl = glCanvas.getContext("webgl2", {
    antialias: false,
    alpha: true,
    premultipliedAlpha: true,
    preserveDrawingBuffer: true,
  });
  if (!gl) throw new Error("WebGL2 context unavailable");

  const rendererStr = String(gl.getParameter(gl.RENDERER) || "");
  const engine = renderer.createLinearWebGl2ParallaxEngine(gl, bridge, W, H);
  const skyData = renderer.buildSkyLutFloat(H);
  const skyTex = renderer.makeGlFloatTexture(gl, 1, H, skyData);
  engine.setSkyLut(skyTex, H);

  const stripW = 384;
  const stripBuf = renderer.buildAsymmetricStripFloat(stripW, H);
  const atlasBuf = new Float32Array(160 * 4);
  const srcR = 0.12;
  const srcG = 0.25;
  const srcB = 0.18;
  for (let y = 40; y < 80; y += 1) {
    atlasBuf[y * 4] = srcR;
    atlasBuf[y * 4 + 1] = srcG;
    atlasBuf[y * 4 + 2] = srcB;
    atlasBuf[y * 4 + 3] = 1.0;
  }

  const fixtureAssetHashes = {
    abi_descriptor_sha256: abiSha,
    sky_lut_f32_sha256: await sha256Hex(new Uint8Array(skyData.buffer)),
    asymmetric_strip_f32_sha256: await sha256Hex(new Uint8Array(stripBuf.buffer)),
    atlas_160_f32_sha256: await sha256Hex(new Uint8Array(atlasBuf.buffer)),
  };

  const checks = {};

  // 1. SWBP-003 & SWBP-005: Slide vector (0, -8, -27, -60, -100, -145 px) on persistent session + live GPU readback
  const plan0 = JSON.parse(
    bridge.parallax_session_commit(sessionId, treeHex, "160", "90", "1", 0.0, W, H, 1, 1, activeRendererGeneration),
  );
  const plan1 = JSON.parse(
    bridge.parallax_session_commit(sessionId, treeHex, "260", "90", "1", 0.0, W, H, 1, 2, activeRendererGeneration),
  );
  {
    const expectedDx = [0, -8, -27, -60, -100, -145];
    const ids = ["sky", "far_mountains", "mid_hills", "near_forest", "gameplay", "fg_canopy"];
    let maxErr = 0;
    for (let i = 0; i < ids.length; i += 1) {
      const p0 = plan0.placements.find((p) => p.layer_id === ids[i]);
      const p1 = plan1.placements.find((p) => p.layer_id === ids[i]);
      const dx = p1.screen_offset_x - p0.screen_offset_x;
      maxErr = Math.max(maxErr, Math.abs(dx - expectedDx[i]));
    }
    const markerBuf = new Float32Array(256 * 1 * 4);
    for (let x = 0; x < 256; x += 1) {
      markerBuf[x * 4 + 0] = x === 128 ? 1.0 : 0.0;
      markerBuf[x * 4 + 1] = x === 128 ? 1.0 : 0.0;
      markerBuf[x * 4 + 2] = x === 128 ? 1.0 : 0.0;
      markerBuf[x * 4 + 3] = 1.0;
    }
    const markerTex = renderer.makeGlFloatTexture(gl, 256, 1, markerBuf);
    engine.beginLinearPass(0, 0, 0, 1);
    engine.drawLayerUbo(markerTex, [0, 0, W, H, 0, 0, W / 256, 1, 0, 0, 0, 0, 0, 1, 1, 1]);
    engine.presentLinearToSrgb();
    const pxBefore = engine.readDisplayPixelTopDown(128, 10);

    engine.beginLinearPass(0, 0, 0, 1);
    engine.drawLayerUbo(markerTex, [0, 0, W, H, 8 / 256, 0, W / 256, 1, 0, 0, 0, 0, 0, 1, 1, 1]);
    engine.presentLinearToSrgb();
    const pxAfter = engine.readDisplayPixelTopDown(120, 10);
    const pxOldSpot = engine.readDisplayPixelTopDown(128, 10);
    gl.deleteTexture(markerTex);
    checks.slide_vector = {
      ok: maxErr <= 0.001 && pxBefore[0] === 255 && pxAfter[0] === 255 && pxOldSpot[0] === 0,
      max_err_px: maxErr,
      gpu_marker_before: pxBefore,
      gpu_marker_after_shift_neg8: pxAfter,
    };
  }

  // 2. P2D-R1-H06: Linear-space premultiplied source-over + post-composition single-encode sRGB display pass!
  // Half-alpha linear white (1,1,1,0.5) over opaque black (0,0,0,1) MUST yield linear 0.5 and display sRGB ~188 (NEVER 127!).
  {
    const whiteHalfTex = renderer.makeGlFloatTexture(gl, 1, 1, new Float32Array([1.0, 1.0, 1.0, 0.5]));
    engine.beginLinearPass(0, 0, 0, 1);
    engine.drawLayerUbo(whiteHalfTex, [0, 0, 8, 8, 0, 0, 1, 1, 0, 0, 0, 0, 0, 1, 1, 0]);
    const linPx = engine.readLinearPixelFloatTopDown(2, 2);
    engine.presentLinearToSrgb();
    const dispPx = engine.readDisplayPixelTopDown(2, 2);
    gl.deleteTexture(whiteHalfTex);
    const linearMidOk = Math.abs(linPx[0] - 0.5) <= 0.01 && Math.abs(linPx[1] - 0.5) <= 0.01 && Math.abs(linPx[2] - 0.5) <= 0.01;
    const displaySrgbOk =
      Math.abs(dispPx[0] - 188) <= 1 &&
      Math.abs(dispPx[1] - 188) <= 1 &&
      Math.abs(dispPx[2] - 188) <= 1 &&
      dispPx[3] === 255;
    const notPrematureSrgb = Math.abs(dispPx[0] - 127) >= 50;
    checks.linear_blend_single_srgb = {
      ok: linearMidOk && displaySrgbOk && notPrematureSrgb,
      linear_fbo_format: engine.getLinearFboFormat(),
      linear_fbo_rgba: linPx,
      display_srgb_rgba: dispPx,
      expected_srgb_rgb: 188,
    };
  }

  // 3. SWBP-007 & SWBP-008: Foreground alpha occlusion (alpha = 0, 0.5, 1.0) in linear FBO + single display pass
  {
    const bgTex = renderer.makeGlFloatTexture(gl, 1, 1, new Float32Array([0.2, 0.4, 0.8, 1.0]));
    const fgBuf = new Float32Array(3 * 1 * 4);
    fgBuf.set([0.9, 0.1, 0.1, 0.0], 0);
    fgBuf.set([0.9, 0.1, 0.1, 0.5], 4);
    fgBuf.set([0.9, 0.1, 0.1, 1.0], 8);
    const fgTex = renderer.makeGlFloatTexture(gl, 3, 1, fgBuf);
    engine.beginLinearPass(0, 0, 0, 1);
    engine.drawLayerUbo(bgTex, [0, 0, 3, 1, 0, 0, 1, 1, 0, 0, 0, 0, 0, 1, 1, 0]);
    engine.drawLayerUbo(fgTex, [0, 0, 3, 1, 0, 0, 1, 1, 0, 0, 0, 0, 0, 1, 1, 0]);
    const lin1 = engine.readLinearPixelFloatTopDown(1, 0);
    engine.presentLinearToSrgb();
    const p0 = engine.readDisplayPixelTopDown(0, 0);
    const p1 = engine.readDisplayPixelTopDown(1, 0);
    const p2 = engine.readDisplayPixelTopDown(2, 0);
    gl.deleteTexture(bgTex);
    gl.deleteTexture(fgTex);
    const okLin = Math.abs(lin1[0] - 0.55) <= 0.01 && Math.abs(lin1[1] - 0.25) <= 0.01 && Math.abs(lin1[2] - 0.45) <= 0.01;
    const ok0 =
      Math.abs(p0[0] - renderer.linearToSrgbU8(0.2)) <= 1 &&
      Math.abs(p0[2] - renderer.linearToSrgbU8(0.8)) <= 1;
    const ok1 =
      Math.abs(p1[0] - renderer.linearToSrgbU8(0.55)) <= 1 &&
      Math.abs(p1[1] - renderer.linearToSrgbU8(0.25)) <= 1 &&
      Math.abs(p1[2] - renderer.linearToSrgbU8(0.45)) <= 1;
    const ok2 =
      Math.abs(p2[0] - renderer.linearToSrgbU8(0.9)) <= 1 &&
      Math.abs(p2[2] - renderer.linearToSrgbU8(0.1)) <= 1;
    checks.foreground_alpha_occlusion = { ok: okLin && ok0 && ok1 && ok2, lin1, p0, p1, p2 };
  }

  // 4. SWBP-010 & SWBP-013: Live GPU pixel-for-pixel Repeat vs StripChunks parity at negative phase -713.0
  {
    const chunkW = 64;
    const stripTex = renderer.makeGlFloatTexture(gl, stripW, H, stripBuf);
    const visLeft = -713.0;
    const repeatPhase = ((visLeft % stripW) + stripW) % stripW;

    engine.beginLinearPass(0, 0, 0, 1);
    engine.drawLayerUbo(stripTex, [0, 0, W, H, repeatPhase / stripW, 0, W / stripW, 1, 0, 0, 0, 0, 0, H, H, 1]);
    engine.presentLinearToSrgb();
    const imgRepeat = engine.readDisplayFullTopDown();

    engine.beginLinearPass(0, 0, 0, 1);
    const firstChunk = Math.floor(visLeft / chunkW) - 2;
    const lastChunk = Math.floor((visLeft + W) / chunkW) + 2;
    const chunksPerStrip = stripW / chunkW;
    for (let k = firstChunk; k <= lastChunk; k += 1) {
      const slot = ((k % chunksPerStrip) + chunksPerStrip) % chunksPerStrip;
      const localX = k * chunkW - visLeft;
      engine.drawLayerUbo(stripTex, [
        localX,
        0,
        chunkW,
        H,
        (slot * chunkW) / stripW,
        0,
        chunkW / stripW,
        1,
        0,
        0,
        0,
        0,
        0,
        H,
        H,
        0,
      ]);
    }
    engine.presentLinearToSrgb();
    const imgChunks = engine.readDisplayFullTopDown();
    gl.deleteTexture(stripTex);
    let maxDiff = 0;
    for (let i = 0; i < imgRepeat.length; i += 1) {
      const d = Math.abs(imgRepeat[i] - imgChunks[i]);
      if (d > maxDiff) maxDiff = d;
    }
    checks.repeat_vs_chunk_gpu_parity = {
      ok: maxDiff === 0,
      max_channel_diff_u8: maxDiff,
      vis_left: visLeft,
    };
  }

  // 5. SWBP-022..025: Zoom 1.75x growth vector & screen-center pivot stability on persistent session
  {
    const planZ1 = JSON.parse(
      bridge.parallax_session_commit(sessionId, treeHex, "160", "90", "1", 0.0, W, H, 1, 3, activeRendererGeneration),
    );
    const planZ175 = JSON.parse(
      bridge.parallax_session_commit(sessionId, treeHex, "160", "90", "1.75", 0.0, W, H, 1, 4, activeRendererGeneration),
    );
    const ids = ["sky", "far_mountains", "mid_hills", "near_forest", "gameplay", "fg_canopy"];
    const expected2dp = ["1.00", "1.06", "1.20", "1.45", "1.75", "2.09"];
    const got2dp = ids.map((id) => planZ175.placements.find((p) => p.layer_id === id).grow_2dp);
    const pivotStable = ids.every((id) => {
      const a = planZ1.placements.find((p) => p.layer_id === id);
      const b = planZ175.placements.find((p) => p.layer_id === id);
      return Math.abs(a.pivot_x - b.pivot_x) < 1e-9;
    });
    const centerBuf = new Float32Array(W * H * 4);
    for (let y = 89; y <= 91; y += 1) {
      for (let x = 159; x <= 161; x += 1) {
        const o = (y * W + x) * 4;
        centerBuf[o] = 1.0;
        centerBuf[o + 1] = 1.0;
        centerBuf[o + 2] = 0.0;
        centerBuf[o + 3] = 1.0;
      }
    }
    const centerTex = renderer.makeGlFloatTexture(gl, W, H, centerBuf);
    const grow = 1.45;
    const uvScaleX = 1 / grow;
    const uvOffX = 0.5 - uvScaleX * 0.5;
    engine.beginLinearPass(0, 0, 0, 1);
    engine.drawLayerUbo(centerTex, [0, 0, W, H, uvOffX, uvOffX, uvScaleX, uvScaleX, 0, 0, 0, 0, 0, H, H, 0]);
    engine.presentLinearToSrgb();
    const centerPx = engine.readDisplayPixelTopDown(160, 90);
    gl.deleteTexture(centerTex);
    checks.zoom_growth_and_pivot = {
      ok: JSON.stringify(got2dp) === JSON.stringify(expected2dp) && pivotStable && centerPx[0] === 255 && centerPx[1] === 255,
      grows_2dp: got2dp,
      pivot_stable: pivotStable,
      center_pixel_at_1_75x: centerPx,
    };
  }

  // 6. SWBP-027..037 & P2D-R1-M05: Atmospheric Perspective Haze + Planner-Driven Atlas vs Unpacked Parity
  {
    const unpackedBuf = new Float32Array(40 * 4);
    for (let y = 0; y < 40; y += 1) {
      unpackedBuf[y * 4] = srcR;
      unpackedBuf[y * 4 + 1] = srcG;
      unpackedBuf[y * 4 + 2] = srcB;
      unpackedBuf[y * 4 + 3] = 1.0;
    }
    const srcTex = renderer.makeGlFloatTexture(gl, 1, 40, unpackedBuf);

    // 6a. Zero haze bit-exact linear identity
    engine.beginLinearPass(0, 0, 0, 1);
    engine.drawLayerUbo(srcTex, [0, 0, 10, 40, 0, 0, 1, 1, 0.0, 0.0, 1.0, 1, 10, 30, 40, 0]);
    const zeroLin = engine.readLinearPixelFloatTopDown(2, 10);
    engine.presentLinearToSrgb();
    const zeroDisp = engine.readDisplayPixelTopDown(2, 10);
    const zeroOk =
      Math.abs(zeroLin[0] - srcR) <= 1 / 255 &&
      Math.abs(zeroDisp[0] - renderer.linearToSrgbU8(srcR)) <= 1 &&
      Math.abs(zeroDisp[1] - renderer.linearToSrgbU8(srcG)) <= 1 &&
      Math.abs(zeroDisp[2] - renderer.linearToSrgbU8(srcB)) <= 1;

    // 6b. Full haze exact sky RGB
    engine.beginLinearPass(0, 0, 0, 1);
    engine.drawLayerUbo(srcTex, [0, 0, 10, 40, 0, 0, 1, 1, 1.0, 0.0, 1.0, 1, 10, 30, 40, 0]);
    const fullLin = engine.readLinearPixelFloatTopDown(2, 10);
    const skyRow10 = [skyData[10 * 4], skyData[10 * 4 + 1], skyData[10 * 4 + 2]];
    const fullOk =
      Math.abs(fullLin[0] - skyRow10[0]) <= 1 / 255 &&
      Math.abs(fullLin[1] - skyRow10[1]) <= 1 / 255 &&
      Math.abs(fullLin[2] - skyRow10[2]) <= 1 / 255;

    // 6c. Mountain top row blend vs MoonBit CPU oracle (linear FBO + single post-composition sRGB display pass)
    engine.beginLinearPass(0, 0, 0, 1);
    engine.drawLayerUbo(srcTex, [0, 0, 10, 40, 0, 0, 1, 1, 0.80, 0.20, 1.0, 1, 10, 30, 40, 0]);
    const mtnLin = engine.readLinearPixelFloatTopDown(2, 10);
    engine.presentLinearToSrgb();
    const mtnSrgb = engine.readDisplayPixelTopDown(2, 10);
    const oracle = JSON.parse(
      bridge.parallax_eval_haze_json(
        srcR,
        srcG,
        srcB,
        1.0,
        255,
        10,
        10,
        skyRow10[0],
        skyRow10[1],
        skyRow10[2],
        0.80,
        0.20,
        1.0,
        10,
        30,
        40,
        1,
        false,
      ),
    );
    const mtnMaxErr = Math.max(
      Math.abs(mtnLin[0] - oracle.r),
      Math.abs(mtnLin[1] - oracle.g),
      Math.abs(mtnLin[2] - oracle.b),
    );
    const mtnOk = mtnMaxErr <= 1 / 255 + 1e-6;
    const srgbOk =
      Math.abs(mtnSrgb[0] - oracle.srgb_r) <= 1 &&
      Math.abs(mtnSrgb[1] - oracle.srgb_g) <= 1 &&
      Math.abs(mtnSrgb[2] - oracle.srgb_b) <= 1;
    const doubleSrgbR = renderer.linearToSrgbU8(oracle.srgb_r / 255);
    const notDoubleEncoded = Math.abs(mtnSrgb[0] - doubleSrgbR) >= 20;

    // 6d. P2D-R1-M05: Planner-driven Atlas ScreenRow draw (`atlas_cloud` ubo_floats) vs unpacked 40px standalone reference!
    const planAtlas = JSON.parse(
      bridge.parallax_session_commit(sessionId, treeHex, "160", "90", "1", 1.0, W, H, 1, 5, activeRendererGeneration),
    );
    const atlasDraw = planAtlas.draws.find((d) => d.layer_id === "atlas_cloud");
    const plannerAtlasUvOk =
      Boolean(atlasDraw) &&
      Math.abs(atlasDraw.uv_off_y - 0.25) < 1e-6 &&
      Math.abs(atlasDraw.uv_scale_y - 0.25) < 1e-6 &&
      atlasDraw.atlas_offset_y === 40 &&
      atlasDraw.atlas_tex_height === 160 &&
      Math.abs(atlasDraw.local_y - 120) < 1e-6 &&
      Math.abs(atlasDraw.draw_h - 40) < 1e-6;

    const atlasTex = renderer.makeGlFloatTexture(gl, 1, 160, atlasBuf);
    engine.beginLinearPass(0, 0, 0, 1);
    engine.drawLayerUbo(atlasTex, atlasDraw.ubo_floats);
    const packedLin = engine.readLinearPixelFloatTopDown(16, 130);
    engine.presentLinearToSrgb();
    const packedSrgb = engine.readDisplayPixelTopDown(16, 130);
    gl.deleteTexture(atlasTex);

    // Unpacked reference: same draw_y=120, draw_h=40, ScreenRow mode=2, but uv_off_y=0, uv_scale_y=1 on 40px srcTex
    const unpackedUbo = atlasDraw.ubo_floats.slice();
    unpackedUbo[5] = 0.0;
    unpackedUbo[7] = 1.0;
    engine.beginLinearPass(0, 0, 0, 1);
    engine.drawLayerUbo(srcTex, unpackedUbo);
    engine.presentLinearToSrgb();
    const unpackedSrgb = engine.readDisplayPixelTopDown(16, 130);

    const packedVsUnpackedMaxDiff = Math.max(
      Math.abs(packedSrgb[0] - unpackedSrgb[0]),
      Math.abs(packedSrgb[1] - unpackedSrgb[1]),
      Math.abs(packedSrgb[2] - unpackedSrgb[2]),
      Math.abs(packedSrgb[3] - unpackedSrgb[3]),
    );
    const skyRow130 = [skyData[130 * 4], skyData[130 * 4 + 1], skyData[130 * 4 + 2]];
    const scrOracle = JSON.parse(
      bridge.parallax_eval_haze_json(
        srcR,
        srcG,
        srcB,
        1.0,
        255,
        10,
        130,
        skyRow130[0],
        skyRow130[1],
        skyRow130[2],
        0.80,
        0.20,
        1.0,
        10,
        30,
        40,
        2,
        false,
      ),
    );
    const scrOk =
      plannerAtlasUvOk &&
      packedVsUnpackedMaxDiff <= 1 &&
      Math.abs(packedLin[0] - scrOracle.r) <= 1 / 255 + 1e-6 &&
      Math.abs(packedSrgb[0] - scrOracle.srgb_r) <= 1 &&
      Math.abs(packedSrgb[1] - scrOracle.srgb_g) <= 1 &&
      Math.abs(packedSrgb[2] - scrOracle.srgb_b) <= 1 &&
      Math.abs(packedSrgb[0] - mtnSrgb[0]) > 35;

    // 6e. Gameplay bypass (mode=0)
    engine.beginLinearPass(0, 0, 0, 1);
    engine.drawLayerUbo(srcTex, [0, 0, 10, 40, 0, 0, 1, 1, 1.0, 1.0, 0.0, 0, 10, 30, 40, 0]);
    engine.presentLinearToSrgb();
    const gpOff = engine.readDisplayPixelTopDown(2, 10);
    engine.beginLinearPass(0, 0, 0, 1);
    engine.drawLayerUbo(srcTex, [0, 0, 10, 40, 0, 0, 1, 1, 1.0, 1.0, 1.0, 0, 10, 30, 40, 0]);
    engine.presentLinearToSrgb();
    const gpOn = engine.readDisplayPixelTopDown(2, 10);
    const gpBypassOk = JSON.stringify(gpOff) === JSON.stringify(gpOn);

    gl.deleteTexture(srcTex);
    checks.atmospheric_haze_gpu = {
      ok: zeroOk && fullOk && mtnOk && scrOk && srgbOk && notDoubleEncoded && gpBypassOk,
      zero_ok: zeroOk,
      full_ok: fullOk,
      mountain_top_ok: mtnOk,
      mountain_max_err: mtnMaxErr,
      planner_atlas_uv_ok: plannerAtlasUvOk,
      packed_vs_unpacked_max_diff_u8: packedVsUnpackedMaxDiff,
      screen_row_ok: scrOk,
      single_srgb_ok: srgbOk && notDoubleEncoded,
      gameplay_bypass_ok: gpBypassOk,
    };
  }

  // 7. SWBP-045 & SWBP-046: Negative pixel control (byte-bound sealed receipt gate runs in Phase C via __ADMIT_SEALED_RECEIPT__)
  {
    const wrongTex = renderer.makeGlFloatTexture(gl, 1, 1, new Float32Array([0.0, 1.0, 0.0, 1.0]));
    engine.beginLinearPass(0, 0, 0, 1);
    engine.drawLayerUbo(wrongTex, [0, 0, 4, 4, 0, 0, 1, 1, 0, 0, 0, 0, 0, 1, 1, 0]);
    engine.presentLinearToSrgb();
    const wrongPx = engine.readDisplayPixelTopDown(1, 1);
    gl.deleteTexture(wrongTex);
    const wrongPixelDetected = !(wrongPx[0] === 255 && wrongPx[1] === 0);

    // Quick inline smoke check of stale viewport snapshot refusal (`P2D-R1-M02`)
    const snap2Ok = JSON.parse(
      bridge.parallax_session_commit(sessionId, treeHex, "160", "90", "1", 1.0, W, H, 2, 6, activeRendererGeneration),
    );
    const staleVp = JSON.parse(
      bridge.parallax_session_commit(sessionId, treeHex, "160", "90", "1", 1.0, W, H, 1, 7, activeRendererGeneration),
    );
    checks.evidence_and_negative_controls = {
      ok:
        wrongPixelDetected &&
        snap2Ok.ok === true &&
        staleVp.ok === false &&
        staleVp.error === "STALE_VIEWPORT_SNAPSHOT",
      wrong_pixel_detected: wrongPixelDetected,
      stale_viewport_refused: staleVp,
    };
  }

  // Real end-to-end WebGPU WGSL pipeline probe (`P2D-R1-H02`)
  const webgpuObs = await renderer.runRealWebGpuParallaxPipeline(bridge, plan1.draws);

  const showcase = await renderShowcaseScene(bridge, renderer);
  gl.deleteTexture(skyTex);
  engine.destroy();

  const allWebgl2Ok = Object.values(checks).every((c) => c.ok === true) && showcase.ok;

  const summary = {
    abi_sha256: abiSha,
    renderer_generation: activeRendererGeneration,
    session_id: sessionId,
    fixture_asset_hashes: fixtureAssetHashes,
    pixel_sha256: showcase.pixel_sha256,
    deferred_chunk_path: bridgeEntry.path,
    deferred_chunk_sha256: bridgeEntry.sha256,
    deferred_renderer_path: rendererEntry.path,
    deferred_renderer_sha256: rendererEntry.sha256,
    webgl2: {
      live: true,
      linear_fbo_format: checks.linear_blend_single_srgb.linear_fbo_format,
      renderer: rendererStr,
      verdict: allWebgl2Ok ? "passed" : "failed",
      checks,
      showcase_rendered: showcase.ok,
    },
    webgpu: webgpuObs,
  };
  if (statusEl) {
    statusEl.textContent = allWebgl2Ok
      ? `PASS WebGL2 live (${rendererStr}, ${summary.webgl2.linear_fbo_format} -> sRGB); WebGPU=${webgpuObs.classification}`
      : "FAIL WebGL2 parallax check";
  }
  window.__PARALLAX_RESULT__ = summary;
  return summary;
}

// Phase C (`P2D-R1-H03`): Runs the real MoonBit `parallax_session_admit_verified_receipt` gate on
// the active persistent session against the exact serialized receipt bytes + all 7 negative controls.
function runSealedReceiptGate(receiptPath, receiptBodyUtf8, receiptSha256, treeHex, obsGen) {
  if (!activeBridge || activeSessionId <= 0) {
    throw new Error("No active persistent parallax session for sealed receipt gate");
  }
  const wrongTree = "deadbeefdeadbeefdeadbeefdeadbeefdeadbeef";
  const tamperedBody = receiptBodyUtf8.replace("{", "{ ");

  const admitValid = JSON.parse(
    activeBridge.parallax_session_admit_verified_receipt(
      activeSessionId,
      receiptPath,
      receiptBodyUtf8,
      receiptSha256,
      treeHex,
      obsGen,
      false,
      -1,
      false,
      false,
      false,
      true,
      false,
      false,
      "passed",
      "passed",
    ),
  );
  const rejectEmpty = JSON.parse(
    activeBridge.parallax_session_admit_verified_receipt(
      activeSessionId,
      receiptPath,
      "",
      receiptSha256,
      treeHex,
      obsGen,
      false,
      -1,
      false,
      false,
      false,
      true,
      false,
      false,
      "passed",
      "passed",
    ),
  );
  const rejectTampered = JSON.parse(
    activeBridge.parallax_session_admit_verified_receipt(
      activeSessionId,
      receiptPath,
      tamperedBody,
      receiptSha256,
      treeHex,
      obsGen,
      false,
      -1,
      false,
      false,
      false,
      true,
      false,
      false,
      "passed",
      "passed",
    ),
  );
  const rejectVerdictMismatch = JSON.parse(
    activeBridge.parallax_session_admit_verified_receipt(
      activeSessionId,
      receiptPath,
      receiptBodyUtf8,
      receiptSha256,
      treeHex,
      obsGen,
      false,
      -1,
      false,
      false,
      false,
      true,
      false,
      false,
      "unknown",
      "passed",
    ),
  );
  const rejectStaleGen = JSON.parse(
    activeBridge.parallax_session_admit_verified_receipt(
      activeSessionId,
      receiptPath,
      receiptBodyUtf8,
      receiptSha256,
      treeHex,
      obsGen - 1,
      false,
      -1,
      false,
      false,
      false,
      true,
      false,
      false,
      "passed",
      "passed",
    ),
  );
  const rejectMismatchedTree = JSON.parse(
    activeBridge.parallax_session_admit_verified_receipt(
      activeSessionId,
      receiptPath,
      receiptBodyUtf8,
      receiptSha256,
      wrongTree,
      obsGen,
      false,
      -1,
      false,
      false,
      false,
      true,
      false,
      false,
      "passed",
      "passed",
    ),
  );
  const rejectSwWebGpuHw = JSON.parse(
    activeBridge.parallax_session_admit_verified_receipt(
      activeSessionId,
      receiptPath,
      receiptBodyUtf8,
      receiptSha256,
      treeHex,
      obsGen,
      true,
      1,
      true,
      true,
      false,
      true,
      false,
      true,
      "passed",
      "passed",
    ),
  );
  const rejectStaticLive = JSON.parse(
    activeBridge.parallax_session_admit_verified_receipt(
      activeSessionId,
      receiptPath,
      receiptBodyUtf8,
      receiptSha256,
      treeHex,
      obsGen,
      false,
      -1,
      false,
      false,
      false,
      false,
      true,
      false,
      "passed",
      "passed",
    ),
  );

  const ok =
    admitValid.ok === true &&
    admitValid.classification === "webgl2_fallback" &&
    admitValid.rehashed_sha256 === receiptSha256 &&
    rejectEmpty.ok === false &&
    rejectTampered.ok === false &&
    rejectVerdictMismatch.ok === false &&
    rejectStaleGen.ok === false &&
    rejectStaleGen.error === "STALE_RENDERER_GENERATION" &&
    rejectMismatchedTree.ok === false &&
    rejectSwWebGpuHw.ok === false &&
    rejectStaticLive.ok === false;

  return {
    ok,
    admit_valid: admitValid,
    reject_empty: rejectEmpty,
    reject_tampered: rejectTampered,
    reject_verdict_mismatch: rejectVerdictMismatch,
    reject_stale_gen: rejectStaleGen,
    reject_mismatched_tree: rejectMismatchedTree,
    reject_sw_webgpu_hw: rejectSwWebGpuHw,
    reject_static_live: rejectStaticLive,
  };
}

window.__RUN_PARALLAX__ = runLiveParallaxVerification;
window.__ADMIT_SEALED_RECEIPT__ = runSealedReceiptGate;
if (activateBtn) {
  activateBtn.addEventListener("click", () => {
    void runLiveParallaxVerification("/parallax/manifest.app_fast.json");
  });
}
