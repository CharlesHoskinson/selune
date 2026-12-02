// Production Wasm loader: loads ONLY the pinned embedded MoonBit production
// linear-memory Wasm bytes (zero network requests, connect-src 'none' compatible),
// verifies exact SHA-256 manifest pin, enforces fixed 64-page unshared WebAssembly.Memory,
// validates import closure == [("env", "memory")], and enforces EXACT export set equality
// (memory + 13 ws_* functions) with ZERO extra/debug exports (WASM-SIGN-001, 011, 029, 034).

import {
  ABI_CONSTANTS,
  ErrorCode,
  SigningError,
  bytesToHex,
} from "./types.mjs";
import { sha256 } from "./framing.mjs";
import {
  WASM_ARTIFACT_KIND,
  WASM_SHA256,
  decodeEmbeddedWasmBytes,
} from "../dist/wasm_bytes.mjs";

export const PRODUCTION_ARTIFACT_KIND = "moonbit_production_wasm";

export const REQUIRED_ABI_EXPORTS = Object.freeze([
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

export const EXACT_PRODUCTION_EXPORTS = Object.freeze(
  ["memory", ...REQUIRED_ABI_EXPORTS].sort()
);

export function assertExactWasmSurface(module, { allowedExports = EXACT_PRODUCTION_EXPORTS } = {}) {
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

  const actualExports = WebAssembly.Module.exports(module).map((e) => e.name).sort();
  const expectedExports = [...allowedExports].sort();
  if (
    actualExports.length !== expectedExports.length ||
    actualExports.some((name, idx) => name !== expectedExports[idx])
  ) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      `Wasm export allowlist mismatch: expected ${JSON.stringify(expectedExports)}, got ${JSON.stringify(actualExports)}`
    );
  }
}

let cachedPinnedModulePromise = null;

export async function compilePinnedWasmModule({ cryptoObj = globalThis.crypto } = {}) {
  if (WASM_ARTIFACT_KIND !== PRODUCTION_ARTIFACT_KIND) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      `Refusing non-production Wasm artifact kind: ${String(WASM_ARTIFACT_KIND)}`
    );
  }
  if (cachedPinnedModulePromise && cryptoObj === globalThis.crypto) {
    return cachedPinnedModulePromise;
  }
  const promise = (async () => {
    const wasmBytes = decodeEmbeddedWasmBytes();
    const actualSha256 = bytesToHex(await sha256(wasmBytes, cryptoObj));
    if (actualSha256 !== WASM_SHA256) {
      throw new SigningError(
        ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
        `Pinned Wasm SHA-256 mismatch: expected ${WASM_SHA256}, got ${actualSha256}`
      );
    }
    const module = await WebAssembly.compile(wasmBytes);
    assertExactWasmSurface(module, { allowedExports: EXACT_PRODUCTION_EXPORTS });
    return Object.freeze({
      module,
      wasmSha256: actualSha256,
      artifactKind: PRODUCTION_ARTIFACT_KIND,
    });
  })();
  if (cryptoObj === globalThis.crypto) {
    cachedPinnedModulePromise = promise.catch((err) => {
      cachedPinnedModulePromise = null;
      throw err;
    });
    return cachedPinnedModulePromise;
  }
  return promise;
}

export async function instantiateVerifiedWasmModule({
  module,
  expectedSha256,
  artifactKind,
  allowedExports = EXACT_PRODUCTION_EXPORTS,
}) {
  if (!(module instanceof WebAssembly.Module)) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      "Expected a compiled WebAssembly.Module instance"
    );
  }
  assertExactWasmSurface(module, { allowedExports });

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
    wasmSha256: expectedSha256,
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

export async function instantiateVerifiedWasmBytes({
  wasmBytes,
  expectedSha256,
  artifactKind,
  allowedExports = EXACT_PRODUCTION_EXPORTS,
  cryptoObj = globalThis.crypto,
}) {
  const actualSha256 = bytesToHex(await sha256(wasmBytes, cryptoObj));
  if (actualSha256 !== expectedSha256) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      `Pinned Wasm SHA-256 mismatch: expected ${expectedSha256}, got ${actualSha256}`
    );
  }

  const module = await WebAssembly.compile(wasmBytes);
  return instantiateVerifiedWasmModule({
    module,
    expectedSha256: actualSha256,
    artifactKind,
    allowedExports,
  });
}

export async function instantiatePinnedWasmSigner(options = {}) {
  if (WASM_ARTIFACT_KIND !== PRODUCTION_ARTIFACT_KIND) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      `Refusing non-production Wasm artifact kind: ${String(WASM_ARTIFACT_KIND)}`
    );
  }
  if (options.compiledModule !== undefined && options.compiledModule !== null) {
    if (
      options.compiledWasmSha256 !== undefined &&
      options.compiledWasmSha256 !== null &&
      options.compiledWasmSha256 !== WASM_SHA256
    ) {
      throw new SigningError(
        ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
        `Transferred compiled module SHA-256 mismatch: expected ${WASM_SHA256}, got ${String(options.compiledWasmSha256)}`
      );
    }
    return instantiateVerifiedWasmModule({
      module: options.compiledModule,
      expectedSha256: WASM_SHA256,
      artifactKind: PRODUCTION_ARTIFACT_KIND,
      allowedExports: EXACT_PRODUCTION_EXPORTS,
    });
  }
  const compiled = await compilePinnedWasmModule({
    cryptoObj: options.cryptoObj ?? globalThis.crypto,
  });
  return instantiateVerifiedWasmModule({
    module: compiled.module,
    expectedSha256: compiled.wasmSha256,
    artifactKind: compiled.artifactKind,
    allowedExports: EXACT_PRODUCTION_EXPORTS,
  });
}
