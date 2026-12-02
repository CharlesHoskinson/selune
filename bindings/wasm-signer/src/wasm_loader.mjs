// Loads pinned embedded Wasm bytes (zero network requests, connect-src 'none' compatible),
// verifies SHA-256 manifest pin, enforces fixed 64-page unshared WebAssembly.Memory,
// validates import closure == [("env", "memory")], and enforces strict ABI invariants
// (WASM-SIGN-001, 011, 029, 034).

import {
  ABI_CONSTANTS,
  ErrorCode,
  SigningError,
  bytesToHex,
} from "./types.mjs";
import { sha256 } from "./framing.mjs";
import {
  OMITTED_WIPE_MUTANT_SHA256,
  WASM_ARTIFACT_KIND,
  WASM_SHA256,
  decodeEmbeddedWasmBytes,
  decodeOmittedWipeMutantWasmBytes,
} from "../dist/wasm_bytes.mjs";

const REQUIRED_ABI_EXPORTS = Object.freeze([
  "ws_abi_version",
  "ws_expected_memory_bytes",
  "ws_secret_base",
  "ws_secret_len",
  "ws_state",
  "ws_last_sig_len",
  "ws_last_pubkey_len",
  "ws_begin",
  "ws_sign_once",
  "ws_verify_candidate",
  "ws_derive_pubkey",
  "ws_keygen_secp256k1",
  "ws_clear",
]);

export async function instantiatePinnedWasmSigner(options = {}) {
  const useOmittedWipeMutant = Boolean(options.useOmittedWipeMutant);
  const cryptoObj = options.cryptoObj ?? globalThis.crypto;
  const wasmBytes =
    options.customWasmBytes ??
    (useOmittedWipeMutant ? decodeOmittedWipeMutantWasmBytes() : decodeEmbeddedWasmBytes());
  const expectedSha256 =
    options.expectedSha256 ?? (useOmittedWipeMutant ? OMITTED_WIPE_MUTANT_SHA256 : WASM_SHA256);
  const artifactKind = useOmittedWipeMutant
    ? "negative_control_omitted_wipe_mutant"
    : options.artifactKind ?? WASM_ARTIFACT_KIND;

  const actualSha256 = bytesToHex(await sha256(wasmBytes, cryptoObj));
  if (actualSha256 !== expectedSha256) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      `Pinned Wasm SHA-256 mismatch: expected ${expectedSha256}, got ${actualSha256}`
    );
  }

  const module = await WebAssembly.compile(wasmBytes);
  const imports = WebAssembly.Module.imports(module);
  if (
    imports.length !== 1 ||
    imports[0].module !== "env" ||
    imports[0].name !== "memory" ||
    imports[0].kind !== "memory"
  ) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      `Wasm import closure violation: expected ONLY env.memory, got ${JSON.stringify(imports)}`
    );
  }

  const exportNames = new Set(WebAssembly.Module.exports(module).map((e) => e.name));
  for (const name of REQUIRED_ABI_EXPORTS) {
    if (!exportNames.has(name)) {
      throw new SigningError(ErrorCode.ERR_WASM_MANIFEST_MISMATCH, `Wasm module missing required export: ${name}`);
    }
  }

  // Fixed-size unshared linear memory: initial === maximum === 64 pages (4,194,304 B)
  const memory = new WebAssembly.Memory({
    initial: ABI_CONSTANTS.WASM_MEMORY_PAGES,
    maximum: ABI_CONSTANTS.WASM_MEMORY_PAGES,
    shared: false,
  });
  const initialBuffer = memory.buffer;
  if (typeof SharedArrayBuffer !== "undefined" && initialBuffer instanceof SharedArrayBuffer) {
    throw new SigningError(ErrorCode.ERR_WASM_MEMORY_INVARIANT, "SharedArrayBuffer linear memory is forbidden");
  }
  if (!(initialBuffer instanceof ArrayBuffer) || initialBuffer.byteLength !== ABI_CONSTANTS.WASM_MEMORY_BYTES) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MEMORY_INVARIANT,
      `Expected ${ABI_CONSTANTS.WASM_MEMORY_BYTES}-byte linear memory, got ${initialBuffer.byteLength}`
    );
  }

  const instance = await WebAssembly.instantiate(module, { env: { memory } });
  const exp = instance.exports;

  if (exp.ws_abi_version() !== ABI_CONSTANTS.ABI_VERSION) {
    throw new SigningError(ErrorCode.ERR_WASM_MANIFEST_MISMATCH, `Unsupported ws_abi_version: ${exp.ws_abi_version()}`);
  }
  if (exp.ws_expected_memory_bytes() !== ABI_CONSTANTS.WASM_MEMORY_BYTES) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MEMORY_INVARIANT,
      `ws_expected_memory_bytes mismatch: ${exp.ws_expected_memory_bytes()}`
    );
  }

  const secretBase = exp.ws_secret_base();
  const secretLen = exp.ws_secret_len();
  if (
    secretBase !== ABI_CONSTANTS.SECRET_ARENA_PTR ||
    secretLen !== ABI_CONSTANTS.SECRET_ARENA_LEN ||
    secretBase + secretLen > ABI_CONSTANTS.WASM_MEMORY_BYTES
  ) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MEMORY_INVARIANT,
      `Invalid declared secret arena: base=${secretBase}, len=${secretLen}`
    );
  }

  let disposed = false;

  function assertMemoryStable() {
    if (memory.buffer !== initialBuffer || memory.buffer.byteLength !== ABI_CONSTANTS.WASM_MEMORY_BYTES) {
      throw new SigningError(
        ErrorCode.ERR_WASM_MEMORY_INVARIANT,
        "Linear memory grew, detached, or replaced backing ArrayBuffer"
      );
    }
    return new Uint8Array(memory.buffer);
  }

  function assertActive() {
    if (disposed) {
      throw new SigningError(ErrorCode.ERR_SINGLE_ATTEMPT_VIOLATION, "Wasm instance re-entry forbidden after clear");
    }
    return assertMemoryStable();
  }

  return {
    exports: exp,
    memory,
    initialBuffer,
    wasmSha256: actualSha256,
    artifactKind,
    secretBase,
    secretLen,
    assertMemoryStable,
    assertActive,
    lockOutReentry() {
      disposed = true;
    },
    isDisposed() {
      return disposed;
    },
  };
}
