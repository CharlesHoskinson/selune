#!/usr/bin/env node
import { createCipheriv, createHash, generateKeyPairSync, randomBytes, sign as cryptoSign, verify as cryptoVerify } from "node:crypto";
import { execFileSync } from "node:child_process";
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = dirname(fileURLToPath(import.meta.url));
const pkgRoot = resolve(__dirname, "..");
const exportRoot = join(pkgRoot, "wasm_export");
const distDir = join(pkgRoot, "dist");
const builtDir = join(
  exportRoot,
  "_build",
  "wasm",
  "release",
  "build",
  "hoskinson",
  "agentic_crypto_wasm_signer_export",
);
const builtWasm = join(builtDir, "agentic_crypto_wasm_signer_export.wasm");
const builtWat = join(builtDir, "agentic_crypto_wasm_signer_export.wat");
const distWasm = join(distDir, "crypto_wasm_signer.wasm");
const distWat = join(distDir, "crypto_wasm_signer.wat");
const manifestPath = join(distDir, "artifact_manifest.json");
const compileFailReceiptPath = join(distDir, "compile_fail_receipt.json");

const EXPECTED_EXPORTS = [
  "memory",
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
  "ws_unwrap_secp256k1_envelope",
  "ws_clear",
].sort();

const FORBIDDEN_EXPORT_PATTERNS = [
  /debug/i,
  /deterministic/i,
  /extract/i,
  /raw_nonce/i,
  /appendix/i,
  /dump/i,
  /leak/i,
];

const ABI = {
  PAGES: 64,
  MEMORY_BYTES: 4194304,
  SECRET_BASE: 0x1000,
  SECRET_LEN: 0x2000,
  SECRET_KEY_PTR: 0x1000,
  ENTROPY_PTR: 0x1020,
  ENTROPY_LEN: 256,
  SENTINEL_PTR: 0x1200,
  SENTINEL_LEN: 64,
  ENVELOPE_KEY_PTR: 4736,
  ENVELOPE_IV_PTR: 4800,
  ENVELOPE_CT_PTR: 4864,
  ENVELOPE_AAD_PTR: 5120,
  ENVELOPE_SCRATCH_END: 9216,
  PUBKEY_IN_PTR: 12288,
  DIGEST_IN_PTR: 12416,
  RAW_SIG_IN_PTR: 12544,
  SIG_OUT_PTR: 12672,
  PUBKEY_OUT_PTR: 12800,
  TRANSCRIPT_PTR: 16384,
  HEAP_START: 1310720,
};

function assert(cond, msg) {
  if (!cond) {
    throw new Error(`Artifact verification failed: ${msg}`);
  }
}

function sha256Hex(buf) {
  return createHash("sha256").update(buf).digest("hex");
}

function getMoonBin() {
  const home = process.env.HOME || "";
  const candidate = join(home, ".moon", "bin", "moon");
  return existsSync(candidate) ? candidate : "moon";
}

function getToolVersion(bin, args) {
  try {
    return execFileSync(bin, args, { encoding: "utf8" }).trim();
  } catch {
    return "unknown";
  }
}

function parseWatFunctions(watText) {
  const lines = watText.split(/\r?\n/);
  const funcs = [];
  let current = null;
  for (let i = 0; i < lines.length; i += 1) {
    const line = lines[i];
    const m = line.match(/^\(func\s+(\$[^\s(]+)/);
    if (m) {
      if (current) {
        current.endLine = i;
        funcs.push(current);
      }
      current = { name: m[1], startLine: i + 1, endLine: i + 1, body: [line] };
    } else if (current) {
      current.body.push(line);
      if (line.startsWith("(export ") || line.startsWith("(global ") || line.startsWith("(elem ")) {
        current.endLine = i;
        funcs.push(current);
        current = null;
      }
    }
  }
  if (current) {
    current.endLine = lines.length;
    funcs.push(current);
  }
  return funcs;
}

function inspectWat(watText) {
  // 1. Check imported unshared fixed memory (64 64)
  const memImportMatch = watText.match(
    /\(import\s+"([^"]+)"\s+"([^"]+)"\s*\n?\s*\(memory\s+\$[^\s)]+\s+(\d+)\s+(\d+)(\s+shared)?\)\)/,
  );
  assert(memImportMatch !== null, "expected fixed (import \"env\" \"memory\" (memory $... 64 64))");
  const memModule = memImportMatch[1];
  const memName = memImportMatch[2];
  const minPages = Number(memImportMatch[3]);
  const maxPages = Number(memImportMatch[4]);
  const isShared = Boolean(memImportMatch[5]);
  assert(memModule === "env" && memName === "memory", `unexpected memory import ${memModule}.${memName}`);
  assert(minPages === ABI.PAGES && maxPages === ABI.PAGES, `expected memory limits 64..64, got ${minPages}..${maxPages}`);
  assert(!isShared, "shared memory declaration is strictly forbidden");
  assert(!/\(memory\b[^)]*\bshared\b/.test(watText), "found forbidden shared memory declaration in WAT");

  // 2. Check all static data segments stay at or above HEAP_START (1310720)
  const dataOffsets = [];
  for (const m of watText.matchAll(/\(data\b[^\n]*\(offset\s+\(i32\.const\s+(\d+)\)\)/g)) {
    const off = Number(m[1]);
    dataOffsets.push(off);
    assert(off >= ABI.HEAP_START, `data segment offset ${off} overlaps ABI region below ${ABI.HEAP_START}`);
  }
  assert(dataOffsets.length > 0, "expected at least one static data segment at or above HEAP_START");

  // 3. Check real Wasm `memory.fill` reachable from ws_clear with exact args (4096, 0, 8192)
  const funcs = parseWatFunctions(watText);
  const fnByName = new Map(funcs.map((f) => [f.name, f]));
  const wsClearFn = funcs.find((f) => /ws__clear$/.test(f.name));
  const memFillFn = funcs.find((f) => /wasm__mem__fill$/.test(f.name));
  const wsSecretBaseFn = funcs.find((f) => /ws__secret__base$/.test(f.name));
  const wsSecretLenFn = funcs.find((f) => /ws__secret__len$/.test(f.name));
  assert(wsClearFn !== undefined, "ws_clear function not found in WAT");
  assert(wsSecretBaseFn !== undefined, "ws_secret_base function not found in WAT");
  assert(wsSecretLenFn !== undefined, "ws_secret_len function not found in WAT");
  const wsClearBody = wsClearFn.body.join("\n");
  assert(
    wsSecretBaseFn.body.join("\n").includes(`(i32.const ${ABI.SECRET_BASE})`),
    `ws_secret_base WAT does not match ${ABI.SECRET_BASE}`,
  );
  assert(
    wsSecretLenFn.body.join("\n").includes(`(i32.const ${ABI.SECRET_LEN})`),
    `ws_secret_len WAT does not match ${ABI.SECRET_LEN}`,
  );
  const hasMemoryFill = (fn, depth = 0) => {
    if (!fn || depth > 3) return { found: false, target: null };
    const body = fn.body.join("\n");
    if (/\(memory\.fill\b/.test(body)) {
      return { found: true, target: fn.name };
    }
    for (const m of body.matchAll(/\(call\s+(\$[^\s)]+)/g)) {
      const res = hasMemoryFill(fnByName.get(m[1]), depth + 1);
      if (res.found) return res;
    }
    return { found: false, target: null };
  };
  const memFillInClearDirect =
    /\(memory\.fill\b/.test(wsClearBody) &&
    wsClearBody.includes(`(i32.const ${ABI.SECRET_BASE})`) &&
    wsClearBody.includes(`(i32.const ${ABI.SECRET_LEN})`);
  const helperFillCheck = hasMemoryFill(memFillFn);
  const memFillViaHelper =
    memFillFn !== undefined &&
    helperFillCheck.found &&
    wsClearBody.includes(memFillFn.name) &&
    wsClearBody.includes(`(i32.const ${ABI.SECRET_BASE})`) &&
    wsClearBody.includes("(i32.const 0)") &&
    wsClearBody.includes(`(i32.const ${ABI.SECRET_LEN})`);
  assert(
    memFillInClearDirect || memFillViaHelper,
    `real Wasm memory.fill(${ABI.SECRET_BASE}, 0, ${ABI.SECRET_LEN}) not found in ws_clear call graph`,
  );

  // 4. Audit every memory.grow occurrence in WAT
  const userMemoryGrowSites = [];
  const runtimeTlsfMemoryGrowSites = [];
  for (const fn of funcs) {
    const body = fn.body.join("\n");
    if (/\bmemory\.grow\b/.test(body)) {
      if (fn.name.startsWith("$tlsf/")) {
        runtimeTlsfMemoryGrowSites.push(fn.name);
      } else {
        userMemoryGrowSites.push(fn.name);
      }
    }
  }
  assert(
    userMemoryGrowSites.length === 0,
    `forbidden memory.grow in signer functions: ${userMemoryGrowSites.join(", ")}`,
  );

  return {
    memory_import: {
      module: memModule,
      name: memName,
      min_pages: minPages,
      max_pages: maxPages,
      fixed_equal_limits: minPages === maxPages && minPages === ABI.PAGES,
      shared: isShared,
    },
    data_segment_min_offset: dataOffsets.length > 0 ? Math.min(...dataOffsets) : null,
    ws_clear_function: wsClearFn.name,
    ws_clear_memory_fill_helper: memFillFn ? memFillFn.name : null,
    ws_clear_memory_fill_inline_opcode_fn: helperFillCheck.target,
    ws_clear_memory_fill_verified: true,
    ws_clear_wipe_args: { base: 4096, value: 0, length: 8192 },
    user_function_memory_grow_count: userMemoryGrowSites.length,
    runtime_tlsf_memory_grow_sites: runtimeTlsfMemoryGrowSites,
    runtime_growth_structurally_impossible: minPages === maxPages && minPages === ABI.PAGES,
  };
}

function makeFreshInstance(wasmMod) {
  const memory = new WebAssembly.Memory({
    initial: ABI.PAGES,
    maximum: ABI.PAGES,
    shared: false,
  });
  const initialBuffer = memory.buffer;
  const instance = new WebAssembly.Instance(wasmMod, { env: { memory } });
  return { memory, initialBuffer, exports: instance.exports };
}

function freshEntropy256() {
  const buf = randomBytes(256);
  // Guarantee no 32-byte slice is accidentally all-zero
  for (let off = 0; off < 256; off += 16) {
    if (buf[off] === 0) buf[off] = 1;
  }
  return buf;
}

function runLiveWasmVerification(wasmMod) {
  // 1. Verify mismatched memory size is rejected at instantiation time
  let rejectedSmallMem = false;
  try {
    const smallMem = new WebAssembly.Memory({ initial: 32, maximum: 32, shared: false });
    new WebAssembly.Instance(wasmMod, { env: { memory: smallMem } });
  } catch {
    rejectedSmallMem = true;
  }
  assert(rejectedSmallMem, "Wasm module MUST reject memory smaller than 64 pages");

  // 2. Keygen + derive pubkey + verify ABI metadata
  const instKg = makeFreshInstance(wasmMod);
  const u8Kg = new Uint8Array(instKg.memory.buffer);
  assert(instKg.exports.ws_abi_version() === 1, "ws_abi_version != 1");
  assert(instKg.exports.ws_expected_memory_bytes() === ABI.MEMORY_BYTES, "ws_expected_memory_bytes mismatch");
  assert(instKg.exports.ws_secret_base() === ABI.SECRET_BASE, "ws_secret_base mismatch");
  assert(instKg.exports.ws_secret_len() === ABI.SECRET_LEN, "ws_secret_len mismatch");
  assert(instKg.exports.ws_state() === 0, "initial ws_state != IDLE");

  u8Kg.set(freshEntropy256(), ABI.ENTROPY_PTR);
  assert(instKg.exports.ws_keygen_secp256k1(3) === 0, "ws_keygen_secp256k1(3) failed");
  assert(instKg.exports.ws_last_pubkey_len() === 33, "expected 33B compressed pubkey");
  // Entropy MUST be consumed and wiped to 0 immediately after ws_keygen_secp256k1!
  let entOrAfterKg = 0;
  for (let i = ABI.ENTROPY_PTR; i < ABI.ENTROPY_PTR + ABI.ENTROPY_LEN; i += 1) {
    entOrAfterKg |= u8Kg[i];
  }
  assert(entOrAfterKg === 0, "ws_keygen_secp256k1 failed to wipe ENTROPY_PTR after consuming it");
  // Calling ws_derive_pubkey WITHOUT refilling ENTROPY_PTR MUST fail closed with -16!
  assert(instKg.exports.ws_derive_pubkey(6) === -16, "ws_derive_pubkey without entropy refill MUST fail with -16");
  const sk32 = Uint8Array.from(u8Kg.subarray(ABI.SECRET_KEY_PTR, ABI.SECRET_KEY_PTR + 32));
  const pk33 = Uint8Array.from(u8Kg.subarray(ABI.PUBKEY_OUT_PTR, ABI.PUBKEY_OUT_PTR + 33));
  // Refill fresh entropy before ws_derive_pubkey(6)
  u8Kg.set(freshEntropy256(), ABI.ENTROPY_PTR);
  assert(instKg.exports.ws_derive_pubkey(6) === 0, "ws_derive_pubkey(6) failed");
  let entOrAfterDp = 0;
  for (let i = ABI.ENTROPY_PTR; i < ABI.ENTROPY_PTR + ABI.ENTROPY_LEN; i += 1) {
    entOrAfterDp |= u8Kg[i];
  }
  assert(entOrAfterDp === 0, "ws_derive_pubkey failed to wipe ENTROPY_PTR after consuming it");
  assert(instKg.exports.ws_last_pubkey_len() === 32, "expected 32B x-only pubkey");
  const pk32 = Uint8Array.from(u8Kg.subarray(ABI.PUBKEY_OUT_PTR, ABI.PUBKEY_OUT_PTR + 32));

  // Verify sentinel + secret wipe on ws_clear(), and CLEARED (3) remains terminal on ws_begin!
  u8Kg.fill(0xa5, ABI.SENTINEL_PTR, ABI.SENTINEL_PTR + ABI.SENTINEL_LEN);
  assert(instKg.exports.ws_clear() === 0, "ws_clear failed");
  assert(instKg.exports.ws_state() === 3, "ws_state after clear != CLEARED");
  let orRed = 0;
  for (let i = ABI.SECRET_BASE; i < ABI.SECRET_BASE + ABI.SECRET_LEN; i += 1) {
    orRed |= u8Kg[i];
  }
  assert(orRed === 0, "ws_clear left non-zero bytes in secret arena [0x1000, 0x3000)");
  assert(instKg.memory.buffer === instKg.initialBuffer, "memory.buffer identity changed during keygen");
  assert(instKg.exports.ws_begin(3, 33, 10, 256, 0) === -10, "post-clear ws_begin must return -10");
  assert(instKg.exports.ws_state() === 3, "ws_state MUST stay terminal CLEARED (3) after post-clear ws_begin");
  assert(instKg.exports.ws_sign_once() === -10, "post-clear ws_sign_once must return -10");

  // 2b. Verify keygen followed by ws_begin + ws_sign_once WITHOUT refilling ENTROPY_PTR fails closed (-16)
  const instNoRefill = makeFreshInstance(wasmMod);
  const u8Nr = new Uint8Array(instNoRefill.memory.buffer);
  u8Nr.set(freshEntropy256(), ABI.ENTROPY_PTR);
  assert(instNoRefill.exports.ws_keygen_secp256k1(3) === 0, "no-refill control keygen failed");
  const nrPk33 = Uint8Array.from(u8Nr.subarray(ABI.PUBKEY_OUT_PTR, ABI.PUBKEY_OUT_PTR + 33));
  const nrMsg = Buffer.from("entropy-consumption-negative-control");
  u8Nr.set(nrPk33, ABI.PUBKEY_IN_PTR);
  u8Nr.set(nrMsg, ABI.TRANSCRIPT_PTR);
  assert(instNoRefill.exports.ws_begin(3, 33, nrMsg.length, 256, 0) === 0, "no-refill ws_begin failed");
  assert(instNoRefill.exports.ws_sign_once() === -16, "ws_sign_once after keygen without entropy refill MUST fail with -16");
  assert(instNoRefill.exports.ws_clear() === 0, "no-refill ws_clear failed");

  // 2c. Verify in-WASM authenticated AES-256-GCM envelope unwrap (`R1-14`) + scratch wipe + tamper rejection
  const dek32 = randomBytes(32);
  dek32[0] |= 1;
  const envIv12 = randomBytes(12);
  envIv12[0] |= 1;
  const envAad = Buffer.from('{"domain":"SELUNE-ENVELOPE-AAD-V1","epoch":1,"keyId":"inspect"}', "utf8");
  const cipher = createCipheriv("aes-256-gcm", dek32, envIv12);
  cipher.setAAD(envAad);
  const envCt48 = Buffer.concat([cipher.update(sk32), cipher.final(), cipher.getAuthTag()]);
  assert(envCt48.length === 48, "AES-256-GCM envelope ciphertext+tag must be 48B");

  const instUnwrap = makeFreshInstance(wasmMod);
  const u8Unwrap = new Uint8Array(instUnwrap.memory.buffer);
  u8Unwrap.set(dek32, ABI.ENVELOPE_KEY_PTR);
  u8Unwrap.set(envIv12, ABI.ENVELOPE_IV_PTR);
  u8Unwrap.set(envCt48, ABI.ENVELOPE_CT_PTR);
  u8Unwrap.set(envAad, ABI.ENVELOPE_AAD_PTR);
  assert(instUnwrap.exports.ws_unwrap_secp256k1_envelope(envAad.length) === 0, "ws_unwrap_secp256k1_envelope failed");
  let envScratchOr = 0;
  for (let i = ABI.ENVELOPE_KEY_PTR; i < ABI.ENVELOPE_SCRATCH_END; i += 1) {
    envScratchOr |= u8Unwrap[i];
  }
  assert(envScratchOr === 0, "ws_unwrap_secp256k1_envelope failed to wipe envelope scratch arena");
  assert(
    Buffer.compare(Buffer.from(u8Unwrap.subarray(ABI.SECRET_KEY_PTR, ABI.SECRET_KEY_PTR + 32)), Buffer.from(sk32)) === 0,
    "in-WASM unwrapped secp256k1 scalar mismatch",
  );
  assert(instUnwrap.exports.ws_clear() === 0, "unwrap instance ws_clear failed");

  const badCt48 = Buffer.from(envCt48);
  badCt48[47] ^= 0x01;
  const instBadUnwrap = makeFreshInstance(wasmMod);
  const u8BadUnwrap = new Uint8Array(instBadUnwrap.memory.buffer);
  u8BadUnwrap.fill(0xaa, ABI.SECRET_KEY_PTR, ABI.SECRET_KEY_PTR + 32);
  u8BadUnwrap.set(dek32, ABI.ENVELOPE_KEY_PTR);
  u8BadUnwrap.set(envIv12, ABI.ENVELOPE_IV_PTR);
  u8BadUnwrap.set(badCt48, ABI.ENVELOPE_CT_PTR);
  u8BadUnwrap.set(envAad, ABI.ENVELOPE_AAD_PTR);
  assert(
    instBadUnwrap.exports.ws_unwrap_secp256k1_envelope(envAad.length) === -20,
    "tampered envelope tag MUST fail closed with -20",
  );
  let badSecretOr = 0;
  for (let i = ABI.SECRET_KEY_PTR; i < ABI.SECRET_KEY_PTR + 32; i += 1) {
    badSecretOr |= u8BadUnwrap[i];
  }
  assert(badSecretOr === 0, "failed envelope unwrap MUST zero SECRET_KEY_PTR");
  assert(instBadUnwrap.exports.ws_clear() === 0, "bad-unwrap instance ws_clear failed");

  // 3. Profiles 3, 4, 5, 6 live signing + self-verify + ws_verify_candidate + wipe
  const transcript = Buffer.from("selune-live-wasm-signing-test-v0.3.1");
  const digest32 = createHash("sha256").update(transcript).digest();
  const profileResults = {};

  for (const cfg of [
    { id: 3, name: "Secp256k1TranscriptP1363", pk: pk33, input: transcript, ptr: ABI.TRANSCRIPT_PTR, flags: 0, expectLen: 64 },
    { id: 4, name: "Secp256k1TranscriptStrictDer", pk: pk33, input: transcript, ptr: ABI.TRANSCRIPT_PTR, flags: 0, expectLen: null },
    { id: 5, name: "Secp256k1Cip49Digest", pk: pk33, input: digest32, ptr: ABI.DIGEST_IN_PTR, flags: 1, expectLen: 64 },
    { id: 6, name: "Bip340Message32", pk: pk32, input: digest32, ptr: ABI.DIGEST_IN_PTR, flags: 0, expectLen: 64 },
  ]) {
    const inst = makeFreshInstance(wasmMod);
    const u8 = new Uint8Array(inst.memory.buffer);
    u8.set(sk32, ABI.SECRET_KEY_PTR);
    u8.set(freshEntropy256(), ABI.ENTROPY_PTR);
    u8.fill(0x5a, ABI.SENTINEL_PTR, ABI.SENTINEL_PTR + ABI.SENTINEL_LEN);
    u8.set(cfg.pk, ABI.PUBKEY_IN_PTR);
    u8.set(cfg.input, cfg.ptr);

    assert(inst.exports.ws_begin(cfg.id, cfg.pk.length, cfg.input.length, 256, cfg.flags) === 0, `ws_begin(${cfg.id}) failed`);
    assert(inst.exports.ws_sign_once() === 0, `ws_sign_once(${cfg.id}) failed`);
    assert(inst.exports.ws_state() === 2, `ws_state(${cfg.id}) != SIGNED_VERIFIED`);
    const sigLen = inst.exports.ws_last_sig_len();
    if (cfg.expectLen !== null) {
      assert(sigLen === cfg.expectLen, `profile ${cfg.id} expected sigLen ${cfg.expectLen}, got ${sigLen}`);
    } else {
      assert(sigLen >= 68 && sigLen <= 72, `profile ${cfg.id} unexpected DER len ${sigLen}`);
    }
    assert(
      inst.exports.ws_verify_candidate(cfg.id, cfg.pk.length, cfg.input.length, sigLen) === 0,
      `ws_verify_candidate(${cfg.id}) failed`,
    );
    // Single-attempt enforcement before clear
    assert(inst.exports.ws_sign_once() === -10, `profile ${cfg.id} second ws_sign_once must return -10`);
    // Clear and full OR-reduction check
    assert(inst.exports.ws_clear() === 0, `profile ${cfg.id} ws_clear failed`);
    let acc = 0;
    for (let i = ABI.SECRET_BASE; i < ABI.SECRET_BASE + ABI.SECRET_LEN; i += 1) {
      acc |= u8[i];
    }
    assert(acc === 0, `profile ${cfg.id} secret arena not fully zeroed`);
    assert(inst.memory.buffer === inst.initialBuffer, `profile ${cfg.id} memory.buffer identity changed`);
    assert(inst.memory.buffer.byteLength === ABI.MEMORY_BYTES, `profile ${cfg.id} memory length changed`);
    profileResults[cfg.name] = { passed: true, sig_len: sigLen, secret_arena_or_reduce: acc };
  }

  // 4. Profiles 1 & 2 (P-256 post-processing with real node:crypto P-256 signature!)
  const { publicKey, privateKey } = generateKeyPairSync("ec", { namedCurve: "prime256v1" });
  const spki = publicKey.export({ type: "spki", format: "der" });
  // Uncompressed 65B P-256 point is the final 65 bytes of SPKI DER (0x04 || x || y)
  const pkP256Uncomp = spki.subarray(spki.length - 65);
  assert(pkP256Uncomp[0] === 0x04 && pkP256Uncomp.length === 65, "failed to extract P-256 uncompressed pubkey");
  const rawP1363 = cryptoSign("sha256", transcript, { key: privateKey, dsaEncoding: "ieee-p1363" });
  assert(rawP1363.length === 64, "node:crypto P-256 ieee-p1363 sig must be 64B");

  for (const cfg of [
    { id: 1, name: "P256TranscriptP1363", expectLen: 64 },
    { id: 2, name: "P256TranscriptStrictDer", expectLen: null },
  ]) {
    const inst = makeFreshInstance(wasmMod);
    const u8 = new Uint8Array(inst.memory.buffer);
    u8.set(pkP256Uncomp, ABI.PUBKEY_IN_PTR);
    u8.set(transcript, ABI.TRANSCRIPT_PTR);
    u8.set(rawP1363, ABI.RAW_SIG_IN_PTR);
    assert(inst.exports.ws_begin(cfg.id, 65, transcript.length, 0, 0) === 0, `ws_begin(${cfg.id}) failed`);
    assert(inst.exports.ws_sign_once() === 0, `ws_sign_once(${cfg.id}) failed`);
    const sigLen = inst.exports.ws_last_sig_len();
    const sigOut = Buffer.from(u8.subarray(ABI.SIG_OUT_PTR, ABI.SIG_OUT_PTR + sigLen));
    assert(
      inst.exports.ws_verify_candidate(cfg.id, 65, transcript.length, sigLen) === 0,
      `ws_verify_candidate(${cfg.id}) failed`,
    );
    // Cross-verify emitted signature with OpenSSL/node:crypto!
    const dsaEncoding = cfg.id === 1 ? "ieee-p1363" : "der";
    assert(
      cryptoVerify("sha256", transcript, { key: publicKey, dsaEncoding }, sigOut),
      `node:crypto cross-verify failed for profile ${cfg.id}`,
    );
    assert(inst.exports.ws_clear() === 0, `profile ${cfg.id} ws_clear failed`);
    assert(inst.memory.buffer === inst.initialBuffer, `profile ${cfg.id} memory.buffer identity changed`);
    profileResults[cfg.name] = { passed: true, sig_len: sigLen, node_crypto_cross_verified: true };
  }

  return {
    rejected_mismatched_small_memory: rejectedSmallMem,
    memory_buffer_identity_invariant: true,
    profiles: profileResults,
  };
}

function runCompileFailFixtures() {
  const moonBin = getMoonBin();
  const fixtures = [
    { name: "wasm_gc_reject", target: "wasm-gc", dir: join(pkgRoot, "compile_fail_fixtures", "wasm_gc_reject") },
    { name: "js_reject", target: "js", dir: join(pkgRoot, "compile_fail_fixtures", "js_reject") },
  ];
  const results = {};
  for (const fx of fixtures) {
    let exitCode = 0;
    let stdout = "";
    let stderr = "";
    try {
      stdout = execFileSync(moonBin, ["check", "--target", fx.target], {
        cwd: fx.dir,
        encoding: "utf8",
        stdio: ["ignore", "pipe", "pipe"],
      });
    } catch (err) {
      exitCode = typeof err.status === "number" ? err.status : 1;
      stdout = String(err.stdout || "");
      stderr = String(err.stderr || "");
    }
    const combined = `${stdout}\n${stderr}`.trim();
    assert(exitCode !== 0, `compile-fail fixture ${fx.name} unexpectedly succeeded on --target ${fx.target}!`);
    assert(
      /\bWasmSignerEngine\b/.test(combined) && /\bis not found\b/i.test(combined),
      `compile-fail fixture ${fx.name} failed for unexpected reason (must report WasmSignerEngine is not found):\n${combined}`,
    );
    results[fx.name] = {
      target: fx.target,
      command: `moon check --target ${fx.target}`,
      expected_failure: true,
      exit_code: exitCode,
      unresolved_secret_symbol_confirmed: true,
      diagnostic_excerpt: combined.replaceAll(pkgRoot, "libs/crypto_wasm_signer").slice(0, 1200),
    };
  }
  return results;
}

function main() {
  const writeMode = process.argv.includes("--write");

  if (writeMode) {
    assert(existsSync(builtWasm), `missing built .wasm at ${builtWasm}; run moon build --target wasm --release --deny-warn first`);
    assert(existsSync(builtWat), `missing built .wat at ${builtWat}; run moon build --target wasm --release --output-wat --deny-warn first`);
    mkdirSync(distDir, { recursive: true });
    copyFileSync(builtWasm, distWasm);
    copyFileSync(builtWat, distWat);
  } else {
    assert(existsSync(distWasm), `missing shipped .wasm at ${distWasm}`);
    assert(existsSync(distWat), `missing shipped .wat at ${distWat}`);
    assert(
      existsSync(builtWasm),
      `missing freshly built .wasm at ${builtWasm}; build wasm_export (--target wasm --release --deny-warn) before running artifact inspection`,
    );
    assert(
      existsSync(builtWat),
      `missing freshly built .wat at ${builtWat}; build wasm_export (--target wasm --release --output-wat --deny-warn) before running artifact inspection`,
    );
    assert(
      sha256Hex(readFileSync(builtWasm)) === sha256Hex(readFileSync(distWasm)),
      "built .wasm differs from shipped dist/crypto_wasm_signer.wasm; rerun with --write to sync",
    );
    assert(
      sha256Hex(readFileSync(builtWat)) === sha256Hex(readFileSync(distWat)),
      "built .wat differs from shipped dist/crypto_wasm_signer.wat; rerun with --write to sync",
    );
  }

  const wasmBytes = readFileSync(distWasm);
  const watText = readFileSync(distWat, "utf8");
  const wasmSha256 = sha256Hex(wasmBytes);
  const watSha256 = sha256Hex(Buffer.from(watText, "utf8"));

  // Binary Wasm validation via WebAssembly.Module
  const wasmMod = new WebAssembly.Module(wasmBytes);
  const imports = WebAssembly.Module.imports(wasmMod);
  const exportsList = WebAssembly.Module.exports(wasmMod);

  assert(imports.length === 1, `expected exactly 1 import (env.memory), got ${imports.length}: ${JSON.stringify(imports)}`);
  assert(
    imports[0].module === "env" && imports[0].name === "memory" && imports[0].kind === "memory",
    `unexpected import: ${JSON.stringify(imports[0])}`,
  );

  const exportNames = exportsList.map((e) => e.name).sort();
  assert(
    JSON.stringify(exportNames) === JSON.stringify(EXPECTED_EXPORTS),
    `export allowlist mismatch:\nexpected=${JSON.stringify(EXPECTED_EXPORTS)}\ngot=${JSON.stringify(exportNames)}`,
  );
  for (const name of exportNames) {
    for (const pat of FORBIDDEN_EXPORT_PATTERNS) {
      assert(!pat.test(name), `forbidden export pattern matched: ${name}`);
    }
  }

  const watReport = inspectWat(watText);
  const runtimeReport = runLiveWasmVerification(wasmMod);
  const compileFailReport = runCompileFailFixtures();

  // Remove ephemeral compile-fail fixture build caches so the repo stays clean.
  for (const fixtureName of ["wasm_gc_reject", "js_reject"]) {
    const buildDir = join(pkgRoot, "compile_fail_fixtures", fixtureName, "_build");
    if (existsSync(buildDir)) {
      rmSync(buildDir, { recursive: true, force: true });
    }
  }

  const moonBin = getMoonBin();
  const sortedExports = exportsList
    .map((e) => ({ name: e.name, kind: e.kind }))
    .sort((a, b) => a.name.localeCompare(b.name));

  if (writeMode) {
    const manifest = {
      schema: "selune-wasm-signer-artifact-manifest-v1",
      abi_version: 1,
      timestamp_utc: new Date().toISOString(),
      toolchain: {
        moon: getToolVersion(moonBin, ["version"]),
        node: process.version,
      },
      artifacts: {
        wasm: {
          path: "libs/crypto_wasm_signer/dist/crypto_wasm_signer.wasm",
          bytes: wasmBytes.length,
          sha256: wasmSha256,
        },
        wat: {
          path: "libs/crypto_wasm_signer/dist/crypto_wasm_signer.wat",
          bytes: Buffer.byteLength(watText, "utf8"),
          sha256: watSha256,
        },
      },
      imports,
      exports: sortedExports,
      wat_inspection: watReport,
      live_runtime_verification: runtimeReport,
      status: "PASS",
    };

    const compileFailReceipt = {
      schema: "selune-wasm-signer-compile-fail-receipt-v1",
      timestamp_utc: new Date().toISOString(),
      toolchain: {
        moon: getToolVersion(moonBin, ["version"]),
        node: process.version,
      },
      fixtures: compileFailReport,
      status: "PASS",
    };

    writeFileSync(manifestPath, `${JSON.stringify(manifest, null, 2)}\n`, "utf8");
    writeFileSync(compileFailReceiptPath, `${JSON.stringify(compileFailReceipt, null, 2)}\n`, "utf8");
  } else {
    assert(existsSync(manifestPath), `missing pinned artifact manifest at ${manifestPath}; rerun with --write`);
    assert(existsSync(compileFailReceiptPath), `missing pinned compile-fail receipt at ${compileFailReceiptPath}; rerun with --write`);
    const pinnedManifest = JSON.parse(readFileSync(manifestPath, "utf8"));
    const pinnedCompileFail = JSON.parse(readFileSync(compileFailReceiptPath, "utf8"));
    assert(pinnedManifest.status === "PASS", "pinned artifact_manifest.json status is not PASS");
    assert(
      pinnedManifest.artifacts?.wasm?.sha256 === wasmSha256,
      `pinned manifest wasm sha256 mismatch: expected=${wasmSha256} got=${pinnedManifest.artifacts?.wasm?.sha256}`,
    );
    assert(
      pinnedManifest.artifacts?.wat?.sha256 === watSha256,
      `pinned manifest wat sha256 mismatch: expected=${watSha256} got=${pinnedManifest.artifacts?.wat?.sha256}`,
    );
    assert(
      JSON.stringify(pinnedManifest.imports) === JSON.stringify(imports),
      "pinned manifest imports mismatch",
    );
    assert(
      JSON.stringify(pinnedManifest.exports) === JSON.stringify(sortedExports),
      "pinned manifest exports mismatch",
    );
    assert(pinnedCompileFail.status === "PASS", "pinned compile_fail_receipt.json status is not PASS");
    assert(
      pinnedCompileFail.fixtures?.wasm_gc_reject?.unresolved_secret_symbol_confirmed === true &&
        pinnedCompileFail.fixtures?.js_reject?.unresolved_secret_symbol_confirmed === true,
      "pinned compile_fail_receipt.json missing confirmed compile-fail fixtures",
    );
  }

  console.log(
    `ARTIFACT_INSPECT_OK wasm_bytes=${wasmBytes.length} wasm_sha256=${wasmSha256} wat_sha256=${watSha256} imports=${imports.length} exports=${exportsList.length} compile_fail=2/2`,
  );
}

main();
