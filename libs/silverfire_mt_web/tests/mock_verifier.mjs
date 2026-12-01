// Pluggable custom verifier fixture simulating `ecdsa_mbt.mjs` / `cardano_mbt.mjs`
// drop-in verification inside isolated worker threads (pure ESM, zero SharedArrayBuffer).

import { loadMoonBitKernel } from "../host/sfmt_codec.mjs";

let kernel = null;

export async function warmup() {
  if (!kernel) {
    kernel = await loadMoonBitKernel({ backend: "wasm-gc" });
  }
}

export async function verifyItem(opKind, itemBytes) {
  if (!kernel) {
    await warmup();
  }
  // Deterministic app-level rejection using canonical verdict codes:
  // code 1 (VERDICT_INVALID_SIG) when first byte is divisible by 11,
  // code 2 (VERDICT_MALFORMED_CRYPTO) when divisible by 29;
  // otherwise return SHA-256 digest with code 0 (VERDICT_OK).
  if (itemBytes.byteLength > 0 && itemBytes[0] % 11 === 0) {
    return {
      code: 1,
      payload: new Uint8Array([opKind & 0xff, itemBytes[0], 0xee]),
    };
  }
  if (itemBytes.byteLength > 0 && itemBytes[0] % 29 === 0) {
    return {
      code: 2,
      payload: new Uint8Array([opKind & 0xff, itemBytes[0], 0xff]),
    };
  }
  return {
    code: 0,
    payload: kernel.sha256Item(itemBytes),
  };
}
