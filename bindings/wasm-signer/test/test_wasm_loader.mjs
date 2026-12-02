// TEST-ONLY Wasm loader for negative controls (omitted-wipe mutant & custom export-surface tests).
// Strictly excluded from production src/ and dist/ runtime modules.

import {
  REQUIRED_ABI_EXPORTS,
  instantiatePinnedWasmSigner,
  instantiateVerifiedWasmBytes,
} from "../src/wasm_loader.mjs";
import {
  OMITTED_WIPE_MUTANT_ARTIFACT_KIND,
  OMITTED_WIPE_MUTANT_SHA256,
  decodeOmittedWipeMutantWasmBytes,
} from "./test_mutant_bytes.mjs";

export async function instantiateTestWasmSigner(options = {}) {
  const cryptoObj = options.cryptoObj ?? globalThis.crypto;
  if (options.useOmittedWipeMutant) {
    return instantiateVerifiedWasmBytes({
      wasmBytes: decodeOmittedWipeMutantWasmBytes(),
      expectedSha256: OMITTED_WIPE_MUTANT_SHA256,
      artifactKind: OMITTED_WIPE_MUTANT_ARTIFACT_KIND,
      allowedExports: REQUIRED_ABI_EXPORTS,
      cryptoObj,
    });
  }
  if (options.customWasmBytes) {
    return instantiateVerifiedWasmBytes({
      wasmBytes: options.customWasmBytes,
      expectedSha256: options.expectedSha256,
      artifactKind: options.artifactKind ?? "test_custom_wasm",
      allowedExports: options.allowedExports,
      cryptoObj,
    });
  }
  return instantiatePinnedWasmSigner({ cryptoObj });
}
