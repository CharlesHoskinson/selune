// Strict-CSP Jenevelle v5 Worker Bootstrap (`N10-A`, Wave 1).
// Validates the checked v5 frame-input 8-tuple identity and computes SubtleCrypto SHA-256.

const HEX64_RE = /^[0-9a-f]{64}$/;
const TREE_RE = /^[0-9a-f]{40}(?:[0-9a-f]{24})?$/;

async function sha256Hex(buf) {
  const digest = await self.crypto.subtle.digest("SHA-256", buf);
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, "0")).join("");
}

function validateFrameTuple(f) {
  return Boolean(
    f &&
      TREE_RE.test(String(f.tree || "")) &&
      HEX64_RE.test(String(f.scene_revision || "")) &&
      HEX64_RE.test(String(f.artifact_sha256 || "")) &&
      typeof f.clip === "string" &&
      f.clip.length > 0 &&
      f.rational_sample &&
      Number.isInteger(f.rational_sample.num) &&
      f.rational_sample.num >= 0 &&
      Number.isInteger(f.rational_sample.den) &&
      f.rational_sample.den > 0 &&
      Number.isInteger(f.scene_ticket) &&
      f.scene_ticket >= 0 &&
      Number.isInteger(f.renderer_generation) &&
      f.renderer_generation >= 0 &&
      HEX64_RE.test(String(f.profile_sha256 || "")),
  );
}

self.addEventListener("message", async (event) => {
  const msg = event.data || {};
  if (msg.kind === "ping") {
    self.postMessage({
      ready: true,
      flavor: String(msg.flavor || ""),
      renderer_generation: Number(msg.renderer_generation || 0),
    });
    return;
  }
  if (msg.kind === "verify_frame") {
    const ok = validateFrameTuple(msg.frame);
    const digest = msg.payload instanceof ArrayBuffer ? await sha256Hex(msg.payload) : "";
    self.postMessage({ ok, frame: msg.frame, payload_sha256: digest });
  }
});
