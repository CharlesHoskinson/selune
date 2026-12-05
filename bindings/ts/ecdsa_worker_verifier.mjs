// Pluggable ESM worker verifier bridging the bundled `mt_web` worker threads
// directly to compiled Silverfire ECDSA (`./runtime/ecdsa_mbt.mjs`).
// Zero SharedArrayBuffer, zero signing/custody exports.

import { ecdsa_verify_profile } from "./runtime/ecdsa_mbt.mjs";

const UTF8_ENCODER = new TextEncoder();

function toHex(u8) {
  let out = "";
  for (let i = 0; i < u8.byteLength; i++) {
    out += u8[i].toString(16).padStart(2, "0");
  }
  return out;
}

function profileIdFromCode(profileCode) {
  if (profileCode === 1) return "Secp256k1Cip49";
  if (profileCode === 2) return "Secp256k1BitcoinDer";
  if (profileCode === 3) return "P256Der";
  return null;
}

function expectedProfileCodeForOp(opKind) {
  if (opKind === 3) return 1;
  if (opKind === 4) return 2;
  if (opKind === 5) return 3;
  return null;
}

let lastWarmupStatus = Object.freeze({
  ok: false,
  warmed: false,
  status: "NotWarmed",
  error: null,
});

export function getWarmupStatus() {
  return lastWarmupStatus;
}

export async function warmup() {
  // Warm MoonBit ECDSA JS kernel tables once per worker, requiring the EXACT
  // expected malformed-input self-test rejection (`MalformedInputError`, code 1001,
  // reason `MalformedPubkey33`) and catching any kernel exception or malformed
  // response fail-closed while keeping warmup status strictly separate from
  // per-item signature verification verdicts (`V032-H-036`, `R1-25`, `B-04`).
  try {
    const rawText = ecdsa_verify_profile("Secp256k1Cip49", "", "", "");
    if (typeof rawText !== "string") {
      lastWarmupStatus = Object.freeze({
        ok: false,
        warmed: false,
        status: "WarmupFailed",
        error: "NonStringWarmupResponse",
      });
      return lastWarmupStatus;
    }
    const parsed = JSON.parse(rawText);
    if (
      !parsed ||
      typeof parsed !== "object" ||
      Array.isArray(parsed) ||
      parsed.outcome !== "MalformedInputError" ||
      parsed.code !== 1001 ||
      parsed.reason !== "MalformedPubkey33"
    ) {
      lastWarmupStatus = Object.freeze({
        ok: false,
        warmed: false,
        status: "WarmupFailed",
        error: "UnexpectedWarmupResponse",
      });
      return lastWarmupStatus;
    }
    lastWarmupStatus = Object.freeze({
      ok: true,
      warmed: true,
      status: "WarmupOk",
      error: null,
    });
    return lastWarmupStatus;
  } catch (err) {
    lastWarmupStatus = Object.freeze({
      ok: false,
      warmed: false,
      status: "WarmupFailed",
      error: String(err?.message ?? "WarmupException"),
    });
    return lastWarmupStatus;
  }
}

/**
 * Decodes a binary ECDSA batch item:
 *   `profile_u32_le || pub_len_u32_le || pub || digest_len_u32_le || digest || sig_len_u32_le || sig`
 * Enforces exact opKind <-> profileCode agreement (D3-07) and returns
 * `{ code: 0=Valid | 1=InvalidSignature | 2=MalformedInput, payload: utf8(reason) }`.
 */
export function verifyItem(opKind, itemBytes) {
  const expectedProfile = expectedProfileCodeForOp(opKind);
  if (expectedProfile === null) {
    return { code: 2, payload: UTF8_ENCODER.encode("UnsupportedOpKind") };
  }
  if (!(itemBytes instanceof Uint8Array) || itemBytes.byteLength < 16) {
    return { code: 2, payload: UTF8_ENCODER.encode("TruncatedBatchItem") };
  }
  const view = new DataView(itemBytes.buffer, itemBytes.byteOffset, itemBytes.byteLength);
  let pos = 0;
  const profileCode = view.getUint32(pos, true);
  pos += 4;
  const profileId = profileIdFromCode(profileCode);
  if (!profileId) {
    return { code: 2, payload: UTF8_ENCODER.encode("UnknownProfileCode") };
  }
  if (profileCode !== expectedProfile) {
    return { code: 2, payload: UTF8_ENCODER.encode("OpKindProfileMismatch") };
  }

  const readSpan = () => {
    if (pos + 4 > itemBytes.byteLength) return null;
    const len = view.getUint32(pos, true);
    pos += 4;
    if (pos + len > itemBytes.byteLength) return null;
    const span = itemBytes.subarray(pos, pos + len);
    pos += len;
    return span;
  };

  const pub = readSpan();
  const digest = readSpan();
  const sig = readSpan();
  if (!pub || !digest || !sig || pos !== itemBytes.byteLength) {
    return { code: 2, payload: UTF8_ENCODER.encode("MalformedBatchItemSpan") };
  }

  let raw;
  try {
    raw = JSON.parse(
      ecdsa_verify_profile(profileId, toHex(pub), toHex(digest), toHex(sig)),
    );
    if (!raw || typeof raw !== "object") {
      return { code: 2, payload: UTF8_ENCODER.encode("VerifierInternalError") };
    }
  } catch {
    return { code: 2, payload: UTF8_ENCODER.encode("VerifierInternalError") };
  }
  const code =
    raw.outcome === "Valid"
      ? 0
      : raw.outcome === "InvalidSignature"
        ? 1
        : 2;
  return {
    code,
    payload: UTF8_ENCODER.encode(String(raw.reason ?? raw.outcome)),
  };
}
