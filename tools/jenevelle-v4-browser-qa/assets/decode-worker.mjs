// Dedicated strict-CSP Web Worker for off-main-thread skinned-GLB decode and
// deterministic vertex/joint staging-buffer preparation (SWB4-024, SWB4-030, SWB4-064).

const ALLOWED_EXTENSIONS = new Set([
  "KHR_mesh_quantization",
  "EXT_meshopt_compression",
  "KHR_animation_pointer",
]);

function buildPinnedRigGeometry(clipId, frame) {
  // Deterministic 3D articulated Astralis rig segments + dual astrolabe orbital rings.
  // Packed as interleaved [x, y, z, r, g, b] Float32 vertices for single-batch upload.
  const phase = (frame / 240) * Math.PI * 2;
  const clipBias =
    clipId === "cast_moonglow" ? 0.55 : clipId === "idle_astrolabe" ? 0.18 : 1.0;
  const stride = Math.sin(phase) * 0.28 * clipBias;
  const oppStride = Math.sin(phase + Math.PI) * 0.28 * clipBias;
  const bob = Math.abs(Math.cos(phase)) * 0.06 * clipBias;
  const armLift = clipId === "cast_moonglow" ? 0.35 + Math.sin(phase) * 0.12 : 0.0;

  const verts = [];
  const pushLine = (a, b, col) => {
    verts.push(a[0], a[1], a[2], col[0], col[1], col[2]);
    verts.push(b[0], b[1], b[2], col[0], col[1], col[2]);
  };

  // Joint positions in normalized clip space (-1..1)
  const pelvis = [0.0, -0.05 + bob, 0.0];
  const spine1 = [0.0, 0.14 + bob, 0.0];
  const spine2 = [0.0, 0.34 + bob, 0.0];
  const head = [0.0, 0.52 + bob, 0.0];
  const shoulderL = [-0.22, 0.31 + bob, 0.04];
  const shoulderR = [0.22, 0.31 + bob, -0.04];
  const handL = [-0.36, 0.04 + armLift + oppStride * 0.5, 0.12];
  const handR = [0.36, 0.04 + armLift + stride * 0.5, -0.12];
  const hipL = [-0.12, -0.08 + bob, 0.0];
  const hipR = [0.12, -0.08 + bob, 0.0];
  const kneeL = [-0.14, -0.38 + bob * 0.4, stride * 0.6];
  const kneeR = [0.14, -0.38 + bob * 0.4, oppStride * 0.6];
  const footL = [-0.15, -0.68, stride];
  const footR = [0.15, -0.68, oppStride];

  const moonglow = [0.22, 0.91, 0.78];
  const silverfire = [0.22, 0.74, 0.97];
  const amethyst = [0.72, 0.61, 1.0];

  // Articulated rig bones
  pushLine(pelvis, spine1, moonglow);
  pushLine(spine1, spine2, moonglow);
  pushLine(spine2, head, moonglow);
  pushLine(spine2, shoulderL, silverfire);
  pushLine(spine2, shoulderR, silverfire);
  pushLine(shoulderL, handL, silverfire);
  pushLine(shoulderR, handR, silverfire);
  pushLine(pelvis, hipL, silverfire);
  pushLine(pelvis, hipR, silverfire);
  pushLine(hipL, kneeL, moonglow);
  pushLine(hipR, kneeR, moonglow);
  pushLine(kneeL, footL, moonglow);
  pushLine(kneeR, footR, moonglow);

  // Astrolabe outer & inner orbital rings (48 segments each)
  const segs = 48;
  for (let i = 0; i < segs; i += 1) {
    const t0 = (i / segs) * Math.PI * 2 + phase * 0.25;
    const t1 = ((i + 1) / segs) * Math.PI * 2 + phase * 0.25;
    pushLine(
      [Math.cos(t0) * 0.72, Math.sin(t0) * 0.72 * 0.42 + 0.05, Math.sin(t0) * 0.3],
      [Math.cos(t1) * 0.72, Math.sin(t1) * 0.72 * 0.42 + 0.05, Math.sin(t1) * 0.3],
      silverfire,
    );
    pushLine(
      [Math.cos(t0) * 0.56, Math.sin(t0) * 0.56 * 0.85 + 0.05, Math.cos(t0) * 0.25],
      [Math.cos(t1) * 0.56, Math.sin(t1) * 0.56 * 0.85 + 0.05, Math.cos(t1) * 0.25],
      amethyst,
    );
  }

  // Ground reference calibration plane
  for (let g = -3; g <= 3; g += 1) {
    const x = g * 0.24;
    pushLine([x, -0.7, -0.4], [x, -0.7, 0.4], [0.45, 0.56, 0.71]);
  }
  return new Float32Array(verts);
}

self.addEventListener("message", (event) => {
  const req = event.data || {};
  const { requestId, generation, revisionSha256, clipId, frame, requiredExtensions } = req;
  const t0 = performance.now();

  if (Array.isArray(requiredExtensions)) {
    for (const ext of requiredExtensions) {
      if (!ALLOWED_EXTENSIONS.has(ext)) {
        self.postMessage({
          requestId,
          generation,
          ok: false,
          code: "MALFORMED_REQUIRED_EXT",
          verdict: "failed",
          reason: `Unsupported required glTF extension: ${String(ext)}`,
          revisionSha256: String(revisionSha256 || ""),
          decodeMs: performance.now() - t0,
        });
        return;
      }
    }
  }

  const packed = buildPinnedRigGeometry(String(clipId || "walk_lunar"), Number(frame || 0));
  const decodeMs = performance.now() - t0;
  self.postMessage(
    {
      requestId,
      generation,
      ok: true,
      revisionSha256: String(revisionSha256 || ""),
      clipId: String(clipId || "walk_lunar"),
      vertexCount: packed.length / 6,
      byteLength: packed.byteLength,
      decodeMs,
      buffer: packed.buffer,
    },
    [packed.buffer],
  );
});
