// Dedicated strict-CSP Web Worker importing REAL compiled MoonBit
// `/assets/v4_browser_bridge.mjs` (`v4_gltf` + `v4_scene` + `v4_render`).
// Fetches actual binary GLB bytes over HTTP, computes SHA-256 via SubtleCrypto,
// validates & decodes through compiled MoonBit `v4_gltf` using the authoritative
// publication manifest clip_map (R2-H02), evaluates rational-time skinned vertices
// & world joint poses through compiled MoonBit `v4_scene`, validates single-batch
// upload spans through compiled MoonBit `v4_render`, and transfers real packed
// Float32/Uint16 ArrayBuffers to the main thread.

import * as moonBridge from "/assets/v4_browser_bridge.mjs";

const glbBase64Cache = new Map();

function bytesToBase64(uint8) {
  let binary = "";
  const chunk = 0x8000;
  for (let i = 0; i < uint8.length; i += chunk) {
    binary += String.fromCharCode.apply(null, uint8.subarray(i, i + chunk));
  }
  return btoa(binary);
}

async function sha256Hex(arrayBuffer) {
  if (self.crypto && self.crypto.subtle) {
    const digest = await self.crypto.subtle.digest("SHA-256", arrayBuffer);
    return Array.from(new Uint8Array(digest))
      .map((b) => b.toString(16).padStart(2, "0"))
      .join("");
  }
  return "";
}

async function loadGlbCached(glbUrl) {
  if (glbBase64Cache.has(glbUrl)) {
    return glbBase64Cache.get(glbUrl);
  }
  const resp = await fetch(glbUrl, { cache: "no-store" });
  if (!resp.ok) {
    throw new Error(`HTTP ${resp.status} fetching ${glbUrl}`);
  }
  const buf = await resp.arrayBuffer();
  const u8 = new Uint8Array(buf);
  const entry = {
    b64: bytesToBase64(u8),
    byteLength: u8.byteLength,
    subtleSha256: await sha256Hex(buf),
  };
  glbBase64Cache.set(glbUrl, entry);
  return entry;
}

self.addEventListener("message", async (event) => {
  const req = event.data || {};
  const {
    requestId,
    ticketId,
    generation,
    sceneRevision,
    glbUrl,
    expectedSha256,
    clipId,
    frameNum,
    rateNum,
    rateDen,
    manifestClipMapJson,
    delayMs,
  } = req;
  const t0 = performance.now();

  try {
    if (delayMs && Number(delayMs) > 0) {
      await new Promise((r) => setTimeout(r, Number(delayMs)));
    }
    const targetUrl = String(glbUrl || "/assets/asymmetric_rig.glb");
    const cached = await loadGlbCached(targetUrl);

    // Invoke REAL compiled MoonBit v4_gltf + v4_scene + v4_render pipeline
    // Pass exact requested clipId, frameNum, rateNum, rateDen, and authoritative manifestClipMapJson
    // (NEVER fabricate clip aliases or clamp negative/out-of-range frames!)
    const rawJson = moonBridge.v4_glb_admit_and_evaluate(
      cached.b64,
      String(expectedSha256 || ""),
      String(clipId ?? ""),
      Number(frameNum),
      Number(rateNum),
      Number(rateDen),
      Number(sceneRevision || 1),
      String(manifestClipMapJson || ""),
    );
    const parsed = JSON.parse(rawJson);
    const decodeMs = performance.now() - t0;

    if (!parsed.ok) {
      self.postMessage({
        requestId,
        ticketId: Number(ticketId || requestId || 1),
        generation: Number(generation || 1),
        sceneRevision: Number(sceneRevision || 1),
        ok: false,
        code: parsed.code || "GLB_ADMISSION_REFUSED",
        verdict: parsed.verdict || "failed",
        reason: parsed.reason || "MoonBit v4_gltf rejected GLB",
        requirementId: parsed.requirement_id || "SWB4-044",
        glbSha256: parsed.glb_sha256 || cached.subtleSha256,
        clipId: String(clipId ?? ""),
        decodeMs,
      });
      return;
    }

    // Pack real MoonBit-evaluated skinned vertices into interleaved [x,y,z, nx,ny,nz, r,g,b]
    const vCount = Number(parsed.vertex_count || 0);
    const packedVerts = new Float32Array(vCount * 9);
    const pos = parsed.positions || [];
    const nrm = parsed.normals || [];
    const col = parsed.colors || [];
    for (let i = 0; i < vCount; i += 1) {
      const dst = i * 9;
      const src = i * 3;
      packedVerts[dst] = pos[src];
      packedVerts[dst + 1] = pos[src + 1];
      packedVerts[dst + 2] = pos[src + 2];
      packedVerts[dst + 3] = nrm[src];
      packedVerts[dst + 4] = nrm[src + 1];
      packedVerts[dst + 5] = nrm[src + 2];
      packedVerts[dst + 6] = col[src];
      packedVerts[dst + 7] = col[src + 1];
      packedVerts[dst + 8] = col[src + 2];
    }
    const packedIndices = new Uint16Array(parsed.indices || []);

    self.postMessage(
      {
        requestId,
        ticketId: Number(ticketId || requestId || 1),
        generation: Number(generation || 1),
        sceneRevision: Number(sceneRevision || 1),
        ok: true,
        glbUrl: targetUrl,
        glbBytes: cached.byteLength,
        glbSha256: parsed.glb_sha256,
        subtleSha256: cached.subtleSha256,
        clipId: parsed.clip_id,
        animationIndex: parsed.animation_index,
        frameNum: parsed.frame_num,
        rateNum: parsed.rate_num,
        rateDen: parsed.rate_den,
        timeSec: parsed.time_sec,
        nodeCount: parsed.node_count,
        skinCount: parsed.skin_count,
        vertexCount: vCount,
        triangleCount: parsed.triangle_count,
        singleBatchEnvelopeValid: Boolean(parsed.single_batch_envelope_valid),
        joints: parsed.joints || [],
        decodeMs,
        vertexBuffer: packedVerts.buffer,
        indexBuffer: packedIndices.buffer,
      },
      [packedVerts.buffer, packedIndices.buffer],
    );
  } catch (err) {
    self.postMessage({
      requestId,
      ticketId: Number(ticketId || requestId || 1),
      generation: Number(generation || 1),
      sceneRevision: Number(sceneRevision || 1),
      ok: false,
      code: "WORKER_DECODE_ERROR",
      verdict: "tool-error",
      reason: String(err?.message || err),
      glbSha256: "",
      clipId: String(clipId ?? ""),
      decodeMs: performance.now() - t0,
    });
  }
});
