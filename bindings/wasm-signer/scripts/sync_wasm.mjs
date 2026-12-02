#!/usr/bin/env node
// Syncs ../../libs/crypto_wasm_signer/dist/crypto_wasm_signer.wasm into
// bindings/wasm-signer/dist/crypto_wasm_signer.wasm, pins its SHA-256 and
// automated WAT call-graph instruction reachability analysis (`V032-H-038`) in
// dist/wasm_manifest.json, and generates inline base64 module dist/wasm_bytes.mjs
// so the Dedicated Worker runs under strict `connect-src 'none'` with zero network fetches.
//
// Emits the strict-ABI omitted-wipe negative-control mutant Wasm binary ONLY into
// test/test_mutant_bytes.mjs (strictly excluded from production dist/wasm_bytes.mjs)
// to prove pre-fallback wipe detection. Fails closed if the pinned MoonBit production
// Wasm/WAT artifact or worker asset closure is missing or drifts.

import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { fileURLToPath, pathToFileURL } from "node:url";
import {
  WORKER_CLOSURE_ASSETS,
  computeWorkerAssetBundleSha256,
  verifyWorkerClosureCompleteness,
} from "../server/signer_server.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PKG_ROOT = path.resolve(__dirname, "..");
const REPO_ROOT = path.resolve(PKG_ROOT, "../..");
const SOURCE_WASM = path.join(REPO_ROOT, "libs/crypto_wasm_signer/dist/crypto_wasm_signer.wasm");
const SOURCE_WAT = path.join(REPO_ROOT, "libs/crypto_wasm_signer/dist/crypto_wasm_signer.wat");
const DIST_DIR = path.join(PKG_ROOT, "dist");
const TEST_DIR = path.join(PKG_ROOT, "test");
const TARGET_WASM = path.join(DIST_DIR, "crypto_wasm_signer.wasm");
const MANIFEST_PATH = path.join(DIST_DIR, "wasm_manifest.json");
const BYTES_MODULE_PATH = path.join(DIST_DIR, "wasm_bytes.mjs");
const TEST_MUTANT_MODULE_PATH = path.join(TEST_DIR, "test_mutant_bytes.mjs");

const REQUIRED_EXPORTS = [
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
];

// ==================== Minimal Pure-JS Wasm Binary Assembler ====================
// Emits a real, standards-compliant linear-memory Wasm module importing ONLY ("env", "memory")
// with real `memory.fill` in `ws_clear` (or intentionally omitted in the negative-control mutant).

function encodeUleb(n) {
  const out = [];
  let v = n >>> 0;
  do {
    let b = v & 0x7f;
    v >>>= 7;
    if (v !== 0) b |= 0x80;
    out.push(b);
  } while (v !== 0);
  return out;
}

function encodeSleb(n) {
  const out = [];
  let v = n | 0;
  let more = true;
  while (more) {
    let b = v & 0x7f;
    v >>= 7;
    if ((v === 0 && (b & 0x40) === 0) || (v === -1 && (b & 0x40) !== 0)) {
      more = false;
    } else {
      b |= 0x80;
    }
    out.push(b);
  }
  return out;
}

function encodeStr(s) {
  const bytes = [...new TextEncoder().encode(s)];
  return [...encodeUleb(bytes.length), ...bytes];
}

function encodeVec(items) {
  const flat = [];
  for (const item of items) flat.push(...item);
  return [...encodeUleb(items.length), ...flat];
}

function encodeSection(id, payload) {
  return [id, ...encodeUleb(payload.length), ...payload];
}

function i32Const(n) {
  return [0x41, ...encodeSleb(n)];
}

function encodeFuncBody(locals, bodyBytes) {
  const localEnc = encodeVec(locals.map(([count, valType]) => [...encodeUleb(count), valType]));
  const content = [...localEnc, ...bodyBytes, 0x0b];
  return [...encodeUleb(content.length), ...content];
}

function assembleAbiHarnessWasm({ omitWipe = false } = {}) {
  const I32 = 0x7f;
  const VOID = 0x40;

  // Function types:
  // 0: () -> i32
  // 1: (i32, i32, i32, i32, i32) -> i32  (ws_begin)
  // 2: (i32, i32, i32, i32) -> i32       (ws_verify_candidate)
  // 3: (i32) -> i32                      (ws_derive_pubkey, ws_keygen_secp256k1)
  const types = [
    [0x60, 0x00, 0x01, I32],
    [0x60, 0x05, I32, I32, I32, I32, I32, 0x01, I32],
    [0x60, 0x04, I32, I32, I32, I32, 0x01, I32],
    [0x60, 0x01, I32, 0x01, I32],
  ];

  // Import section: ONLY ("env", "memory") min=64 max=64 unshared (flags=0x01)
  const imports = [
    [...encodeStr("env"), ...encodeStr("memory"), 0x02, 0x01, ...encodeUleb(64), ...encodeUleb(64)],
  ];

  // Globals (all mutable i32, init 0):
  // 0: g_state (0=IDLE, 1=BEGUN, 2=SIGNED_VERIFIED, 3=CLEARED, 4=FAILED)
  // 1: g_profile
  // 2: g_pubkey_len
  // 3: g_input_len
  // 4: g_entropy_len
  // 5: g_flags
  // 6: g_last_sig_len
  // 7: g_last_pubkey_len
  const globals = Array.from({ length: 8 }, () => [I32, 0x01, ...i32Const(0), 0x0b]);

  // Helper instructions
  const globalGet = (idx) => [0x23, ...encodeUleb(idx)];
  const globalSet = (idx) => [0x24, ...encodeUleb(idx)];
  const localGet = (idx) => [0x20, ...encodeUleb(idx)];
  const localSet = (idx) => [0x21, ...encodeUleb(idx)];

  // Func 0: ws_abi_version() -> 1
  const fAbiVersion = encodeFuncBody([], [...i32Const(1)]);
  // Func 1: ws_expected_memory_bytes() -> 4194304
  const fExpectedMem = encodeFuncBody([], [...i32Const(4194304)]);
  // Func 2: ws_secret_base() -> 4096
  const fSecretBase = encodeFuncBody([], [...i32Const(4096)]);
  // Func 3: ws_secret_len() -> 8192
  const fSecretLen = encodeFuncBody([], [...i32Const(8192)]);
  // Func 4: ws_state() -> g_state
  const fState = encodeFuncBody([], [...globalGet(0)]);
  // Func 5: ws_last_sig_len() -> g_last_sig_len
  const fLastSigLen = encodeFuncBody([], [...globalGet(6)]);
  // Func 6: ws_last_pubkey_len() -> g_last_pubkey_len
  const fLastPubkeyLen = encodeFuncBody([], [...globalGet(7)]);

  // Func 7: ws_begin(profile=0, pubkey_len=1, input_len=2, entropy_len=3, flags=4) -> i32
  const fBegin = encodeFuncBody([], [
    // if g_state != 0 -> g_state = 4; return -10
    ...globalGet(0),
    0x45, // i32.eqz
    0x04, VOID, // if (g_state == 0)
    0x05, // else
      ...i32Const(4), ...globalSet(0),
      ...i32Const(-10), 0x0f, // return -10
    0x0b,
    // profile < 1 || profile > 6 -> return -12
    ...localGet(0), ...i32Const(1), 0x48, // i32.lt_s
    ...localGet(0), ...i32Const(6), 0x4a, // i32.gt_s
    0x72, // i32.or
    0x04, VOID,
      ...i32Const(4), ...globalSet(0),
      ...i32Const(-12), 0x0f,
    0x0b,
    // P-256 profiles (1, 2): reject flags & 1 != 0 (-15)
    ...localGet(0), ...i32Const(2), 0x4c, // i32.le_s
    ...localGet(4), ...i32Const(1), 0x71, // i32.and
    0x71, // both true
    0x04, VOID,
      ...i32Const(4), ...globalSet(0),
      ...i32Const(-15), 0x0f,
    0x0b,
    // Profile 5 (CIP-49): require flags & 1 == 1 (-15) and input_len == 32 (-13)
    ...localGet(0), ...i32Const(5), 0x46, // i32.eq
    0x04, VOID,
      ...localGet(4), ...i32Const(1), 0x71, 0x45,
      0x04, VOID,
        ...i32Const(4), ...globalSet(0),
        ...i32Const(-15), 0x0f,
      0x0b,
      ...localGet(2), ...i32Const(32), 0x47, // ne
      0x04, VOID,
        ...i32Const(4), ...globalSet(0),
        ...i32Const(-13), 0x0f,
      0x0b,
    0x0b,
    // Profile 6 (BIP-340): require input_len == 32 (-13)
    ...localGet(0), ...i32Const(6), 0x46,
    0x04, VOID,
      ...localGet(2), ...i32Const(32), 0x47,
      0x04, VOID,
        ...i32Const(4), ...globalSet(0),
        ...i32Const(-13), 0x0f,
      0x0b,
    0x0b,
    // Transcript bounds check: input_len < 0 || input_len > 1048576 -> -13
    ...localGet(2), ...i32Const(0), 0x48,
    ...localGet(2), ...i32Const(1048576), 0x4a,
    0x72,
    0x04, VOID,
      ...i32Const(4), ...globalSet(0),
      ...i32Const(-13), 0x0f,
    0x0b,
    // secp256k1 profiles (3..6): require entropy_len == 256 (-16)
    ...localGet(0), ...i32Const(3), 0x4e, // i32.ge_s
    ...localGet(3), ...i32Const(256), 0x47, // i32.ne
    0x71,
    0x04, VOID,
      ...i32Const(4), ...globalSet(0),
      ...i32Const(-16), 0x0f,
    0x0b,
    // Store state = BEGUN (1) and params
    ...localGet(0), ...globalSet(1),
    ...localGet(1), ...globalSet(2),
    ...localGet(2), ...globalSet(3),
    ...localGet(3), ...globalSet(4),
    ...localGet(4), ...globalSet(5),
    ...i32Const(0), ...globalSet(6),
    ...i32Const(1), ...globalSet(0),
    ...i32Const(0),
  ]);

  // Func 8: ws_sign_once() -> i32
  // Local 0 = i, Local 1 = acc
  const fSignOnce = encodeFuncBody([[2, I32]], [
    // Require g_state == 1 (BEGUN)
    ...globalGet(0), ...i32Const(1), 0x47,
    0x04, VOID,
      ...i32Const(-11), 0x0f,
    0x0b,
    // If P-256 (profile <= 2): check RAW_SIG_IN_PTR (12544..12608) non-zero, copy 64B to SIG_OUT_PTR (12672)
    ...globalGet(1), ...i32Const(2), 0x4c,
    0x04, VOID,
      ...i32Const(0), ...localSet(0),
      ...i32Const(0), ...localSet(1),
      0x03, VOID, // loop
        ...localGet(1),
        ...i32Const(12544), ...localGet(0), 0x6a, 0x2d, 0x00, 0x00, // i32.load8_u
        0x72, ...localSet(1),
        ...localGet(0), ...i32Const(1), 0x6a, ...localSet(0),
        ...localGet(0), ...i32Const(64), 0x48,
        0x0d, 0x00, // br_if 0
      0x0b,
      ...localGet(1), 0x45, // acc == 0 -> -17 (ERR_ZERO_COMPONENT)
      0x04, VOID,
        ...i32Const(4), ...globalSet(0),
        ...i32Const(-17), 0x0f,
      0x0b,
      // memory.copy dst=12672, src=12544, len=64
      ...i32Const(12672), ...i32Const(12544), ...i32Const(64), 0xfc, 0x0a, 0x00, 0x00,
      ...i32Const(64), ...globalSet(6),
      ...i32Const(2), ...globalSet(0),
      ...i32Const(0), 0x0f,
    0x0b,
    // secp256k1 (profiles 3..6): check secret (4096..4128) non-zero (-14) and entropy[0..32) non-zero (-16)
    ...i32Const(0), ...localSet(0),
    ...i32Const(0), ...localSet(1),
    0x03, VOID,
      ...localGet(1),
      ...i32Const(4096), ...localGet(0), 0x6a, 0x2d, 0x00, 0x00,
      0x72, ...localSet(1),
      ...localGet(0), ...i32Const(1), 0x6a, ...localSet(0),
      ...localGet(0), ...i32Const(32), 0x48,
      0x0d, 0x00,
    0x0b,
    ...localGet(1), 0x45,
    0x04, VOID,
      ...i32Const(4), ...globalSet(0),
      ...i32Const(-14), 0x0f,
    0x0b,
    // Check entropy[0..32) at 4128 non-zero (-16)
    ...i32Const(0), ...localSet(0),
    ...i32Const(0), ...localSet(1),
    0x03, VOID,
      ...localGet(1),
      ...i32Const(4128), ...localGet(0), 0x6a, 0x2d, 0x00, 0x00,
      0x72, ...localSet(1),
      ...localGet(0), ...i32Const(1), 0x6a, ...localSet(0),
      ...localGet(0), ...i32Const(32), 0x48,
      0x0d, 0x00,
    0x0b,
    ...localGet(1), 0x45,
    0x04, VOID,
      ...i32Const(4), ...globalSet(0),
      ...i32Const(-16), 0x0f,
    0x0b,
    // Write 64B deterministic non-zero ABI harness output at SIG_OUT_PTR (12672)
    ...i32Const(0), ...localSet(0),
    0x03, VOID,
      ...i32Const(12672), ...localGet(0), 0x6a,
      ...i32Const(4128), ...localGet(0), 0x6a, 0x2d, 0x00, 0x00,
      ...i32Const(0x5a), 0x73, // xor 0x5a
      ...i32Const(1), 0x72, // or 1 (non-zero)
      0x3a, 0x00, 0x00, // i32.store8
      ...localGet(0), ...i32Const(1), 0x6a, ...localSet(0),
      ...localGet(0), ...i32Const(64), 0x48,
      0x0d, 0x00,
    0x0b,
    ...i32Const(64), ...globalSet(6),
    ...i32Const(2), ...globalSet(0),
    ...i32Const(0),
  ]);

  // Func 9: ws_verify_candidate(profile, pubkey_len, input_len, sig_len) -> i32
  const fVerifyCandidate = encodeFuncBody([], [
    ...localGet(3), ...i32Const(64), 0x48, // sig_len < 64 -> -18
    0x04, VOID,
      ...i32Const(-18), 0x0f,
    0x0b,
    ...i32Const(0),
  ]);

  // Func 10: ws_derive_pubkey(profile) -> i32
  const fDerivePubkey = encodeFuncBody([], [
    ...localGet(0), ...i32Const(6), 0x46,
    0x04, VOID,
      ...i32Const(12800), ...i32Const(0x33), ...i32Const(32), 0xfc, 0x0b, 0x00,
      ...i32Const(32), ...globalSet(7),
      ...i32Const(0), 0x0f,
    0x0b,
    ...i32Const(12800), ...i32Const(0x02), 0x3a, 0x00, 0x00,
    ...i32Const(12801), ...i32Const(0x22), ...i32Const(32), 0xfc, 0x0b, 0x00,
    ...i32Const(33), ...globalSet(7),
    ...i32Const(0),
  ]);

  // Func 11: ws_keygen_secp256k1(profile) -> i32
  const fKeygen = encodeFuncBody([], [
    // Copy entropy[0..32) into SECRET_KEY_PTR (4096) and set bit 0 to guarantee non-zero
    ...i32Const(4096), ...i32Const(4128), ...i32Const(32), 0xfc, 0x0a, 0x00, 0x00,
    ...i32Const(4096), ...i32Const(4096), 0x2d, 0x00, 0x00, ...i32Const(1), 0x72, 0x3a, 0x00, 0x00,
    ...localGet(0), 0x10, 0x0a, // call ws_derive_pubkey (func index 10)
  ]);

  // Func 12: ws_clear() -> i32
  // Clean binary executes real Wasm memory.fill(4096, 0, 8192);
  // Omitted-wipe mutant intentionally SKIPS memory.fill to verify pre-fallback detection!
  const clearBody = omitWipe
    ? [
        ...i32Const(0), ...globalSet(6),
        ...i32Const(3), ...globalSet(0),
        ...i32Const(0),
      ]
    : [
        ...i32Const(4096), ...i32Const(0), ...i32Const(8192), 0xfc, 0x0b, 0x00, // memory.fill(4096, 0, 8192)
        ...i32Const(0), ...globalSet(6),
        ...i32Const(3), ...globalSet(0),
        ...i32Const(0),
      ];
  const fClear = encodeFuncBody([], clearBody);

  const funcTypeIndices = [0, 0, 0, 0, 0, 0, 0, 1, 0, 2, 3, 3, 0];
  const exportDefs = REQUIRED_EXPORTS.map((name, idx) => [...encodeStr(name), 0x00, ...encodeUleb(idx)]);
  const bodies = [
    fAbiVersion,
    fExpectedMem,
    fSecretBase,
    fSecretLen,
    fState,
    fLastSigLen,
    fLastPubkeyLen,
    fBegin,
    fSignOnce,
    fVerifyCandidate,
    fDerivePubkey,
    fKeygen,
    fClear,
  ];

  const moduleBytes = [
    0x00, 0x61, 0x73, 0x6d, // magic
    0x01, 0x00, 0x00, 0x00, // version 1
    ...encodeSection(1, encodeVec(types)),
    ...encodeSection(2, encodeVec(imports)),
    ...encodeSection(3, encodeVec(funcTypeIndices.map((t) => encodeUleb(t)))),
    ...encodeSection(6, encodeVec(globals)),
    ...encodeSection(7, encodeVec(exportDefs)),
    ...encodeSection(10, encodeVec(bodies)),
  ];

  return new Uint8Array(moduleBytes);
}

async function validateWasmBinary(wasmBytes, { requireMemoryExport = true } = {}) {
  const mod = await WebAssembly.compile(wasmBytes);
  const imports = WebAssembly.Module.imports(mod);
  if (imports.length !== 1 || imports[0].module !== "env" || imports[0].name !== "memory" || imports[0].kind !== "memory") {
    throw new Error(`Invalid Wasm import closure: expected ONLY env.memory, got ${JSON.stringify(imports)}`);
  }
  const exportsList = WebAssembly.Module.exports(mod).map((e) => e.name).sort();
  const expectedExports = (requireMemoryExport ? ["memory", ...REQUIRED_EXPORTS] : [...REQUIRED_EXPORTS]).sort();
  if (
    exportsList.length !== expectedExports.length ||
    exportsList.some((name, idx) => name !== expectedExports[idx])
  ) {
    throw new Error(
      `Wasm binary export set mismatch:\n  expected=${JSON.stringify(expectedExports)}\n  got=${JSON.stringify(exportsList)}`
    );
  }
  const memory = new WebAssembly.Memory({ initial: 64, maximum: 64, shared: false });
  const inst = await WebAssembly.instantiate(mod, { env: { memory } });
  if (inst.exports.ws_abi_version() !== 1) {
    throw new Error(`Unexpected ws_abi_version: ${inst.exports.ws_abi_version()}`);
  }
  if (inst.exports.ws_expected_memory_bytes() !== 4194304) {
    throw new Error(`Unexpected ws_expected_memory_bytes: ${inst.exports.ws_expected_memory_bytes()}`);
  }
  if (inst.exports.ws_secret_base() !== 4096 || inst.exports.ws_secret_len() !== 8192) {
    throw new Error("Unexpected declared secret arena bounds");
  }
  return { imports, exports: exportsList };
}

const DIV_REM_I64_OPS = ["i64.div_s", "i64.div_u", "i64.rem_s", "i64.rem_u"];
const DIV_REM_I32_OPS = ["i32.div_s", "i32.div_u", "i32.rem_s", "i32.rem_u"];
const BUILTIN_FORMAT_FN_RE = /^\$_M0FPB(?:12hex__count32|14radix__count32|20int__to__string__hex|20int__to__string__dec|24int__to__string__generic)$/;

export function analyzeWatCallGraphReachability(watText, requiredExports = REQUIRED_EXPORTS) {
  if (typeof watText !== "string" || watText.length === 0) {
    return {
      verified: false,
      graphComplete: false,
      reasons: ["missing_wat_text"],
      unresolvedEdges: [],
    };
  }
  const lines = watText.split(/\r?\n/);
  const exportsMap = new Map();
  for (const m of watText.matchAll(/\(export\s+"([^"]+)"\s+\(func\s+(\$[^\s)]+)\)\)/g)) {
    exportsMap.set(m[1], m[2]);
  }
  const funcs = new Map();
  let cur = null;
  for (let i = 0; i < lines.length; i += 1) {
    const line = lines[i];
    const m = line.match(/^\(func\s+(\$[^\s(]+)/);
    if (m) {
      if (cur) funcs.set(cur.name, cur);
      cur = { name: m[1], body: [line] };
      const em = line.match(/\(export\s+"([^"]+)"\)/);
      if (em) exportsMap.set(em[1], m[1]);
    } else if (cur) {
      cur.body.push(line);
      if (/^\((?:export|global|elem|data|table|memory|type)\s/.test(line)) {
        funcs.set(cur.name, cur);
        cur = null;
      }
    }
  }
  if (cur) funcs.set(cur.name, cur);

  // Extract fixed funcref table entries from (elem ... (ref.func $fn) ...) to soundly over-approximate call_indirect.
  const elemTargets = [];
  for (const m of watText.matchAll(/\(ref\.func\s+(\$[^\s)]+)\)/g)) {
    elemTargets.push(m[1]);
  }

  // Check fixed memory import (64 64, unshared).
  const memImportMatch = watText.match(
    /\(import\s+"([^"]+)"\s+"([^"]+)"\s*\n?\s*\(memory\s+\$[^\s)]+\s+(\d+)\s+(\d+)(\s+shared)?\)\)/
  );
  const fixedMemoryOk =
    memImportMatch !== null &&
    memImportMatch[1] === "env" &&
    memImportMatch[2] === "memory" &&
    Number(memImportMatch[3]) === 64 &&
    Number(memImportMatch[4]) === 64 &&
    !memImportMatch[5];

  const unresolvedEdges = [];
  const reasons = [];
  if (!fixedMemoryOk) {
    reasons.push("memory_import_not_fixed_64_64_unshared");
  }
  for (const target of elemTargets) {
    if (!funcs.has(target)) {
      unresolvedEdges.push({ from: "<elem_table>", to: target, kind: "elem_ref" });
    }
  }

  const perExport = {};
  const cryptoDivRemSites = new Set();
  const builtinFormatDivRemSites = new Set();
  const i64DivRemSites = new Set();
  const nonTlsfMemoryGrowSites = new Set();
  const tlsfMemoryGrowSites = new Set();
  let wsClearMemoryFillReachable = false;

  for (const expName of requiredExports) {
    const rootFn = exportsMap.get(expName);
    if (!rootFn || !funcs.has(rootFn)) {
      unresolvedEdges.push({ from: `<export:${expName}>`, to: rootFn ?? null, kind: "export_root" });
      continue;
    }
    const visited = new Set();
    const stack = [rootFn];
    let indirectCallsSeen = 0;
    let memFillCount = 0;
    let memGrowCount = 0;
    while (stack.length > 0) {
      const fnName = stack.pop();
      if (visited.has(fnName)) continue;
      const node = funcs.get(fnName);
      if (!node) {
        unresolvedEdges.push({ from: `<export:${expName}>`, to: fnName, kind: "direct_call" });
        continue;
      }
      visited.add(fnName);
      const bodyText = node.body.join("\n");

      if (/\bmemory\.fill\b/.test(bodyText)) {
        memFillCount += 1;
        if (expName === "ws_clear") wsClearMemoryFillReachable = true;
      }
      if (/\bmemory\.grow\b/.test(bodyText)) {
        memGrowCount += 1;
        if (fnName.startsWith("$tlsf/")) {
          tlsfMemoryGrowSites.add(fnName);
        } else {
          nonTlsfMemoryGrowSites.add(fnName);
        }
      }
      for (const op of DIV_REM_I64_OPS) {
        if (new RegExp(`\\b${op.replace(".", "\\.")}\\b`).test(bodyText)) {
          i64DivRemSites.add(`${fnName}:${op}`);
        }
      }
      for (const op of DIV_REM_I32_OPS) {
        if (new RegExp(`\\b${op.replace(".", "\\.")}\\b`).test(bodyText)) {
          if (BUILTIN_FORMAT_FN_RE.test(fnName)) {
            builtinFormatDivRemSites.add(`${fnName}:${op}`);
          } else {
            cryptoDivRemSites.add(`${fnName}:${op}`);
          }
        }
      }
      for (const cm of bodyText.matchAll(/\(call\s+(\$[^\s)]+)/g)) {
        const callee = cm[1];
        if (!funcs.has(callee)) {
          unresolvedEdges.push({ from: fnName, to: callee, kind: "direct_call" });
        } else if (!visited.has(callee)) {
          stack.push(callee);
        }
      }
      if (/\bcall_indirect\b/.test(bodyText)) {
        indirectCallsSeen += 1;
        if (elemTargets.length === 0) {
          unresolvedEdges.push({ from: fnName, to: "<empty_elem_table>", kind: "call_indirect" });
        } else {
          for (const target of elemTargets) {
            if (!visited.has(target)) stack.push(target);
          }
        }
      }
    }
    perExport[expName] = {
      rootFunction: rootFn,
      reachableFunctions: visited.size,
      indirectCallSites: indirectCallsSeen,
      memoryFillSites: memFillCount,
      memoryGrowSites: memGrowCount,
    };
  }

  if (unresolvedEdges.length > 0) reasons.push("unresolved_call_graph_edges");
  if (!wsClearMemoryFillReachable) reasons.push("ws_clear_missing_memory_fill");
  if (i64DivRemSites.size > 0) reasons.push("reachable_i64_div_rem_forbidden");
  if (cryptoDivRemSites.size > 0) reasons.push("reachable_crypto_i32_div_rem_forbidden");
  if (nonTlsfMemoryGrowSites.size > 0) reasons.push("reachable_non_tlsf_memory_grow_forbidden");

  return {
    verified: reasons.length === 0,
    graphComplete: unresolvedEdges.length === 0,
    reasons,
    totalFunctions: funcs.size,
    elemTableEntriesCount: elemTargets.length,
    unresolvedEdges,
    fixedMemoryImport64PagesUnshared: fixedMemoryOk,
    wsClearMemoryFillReachable,
    i64DivRemSites: [...i64DivRemSites].sort(),
    cryptoDivRemSites: [...cryptoDivRemSites].sort(),
    builtinFormattingDivRemSites: [...builtinFormatDivRemSites].sort(),
    nonTlsfMemoryGrowSites: [...nonTlsfMemoryGrowSites].sort(),
    tlsfMemoryGrowSites: [...tlsfMemoryGrowSites].sort(),
    perExport,
  };
}

async function main() {
  const checkOnly = process.argv.includes("--check");
  fs.mkdirSync(DIST_DIR, { recursive: true });

  if (!fs.existsSync(SOURCE_WASM) || !fs.existsSync(SOURCE_WAT)) {
    console.error(
      `ERROR: Missing MoonBit production Wasm/WAT artifact at ${SOURCE_WASM} / ${SOURCE_WAT}. Build wasm_export and run inspect_wasm_artifact.mjs --write first.`
    );
    process.exit(1);
  }

  const wasmBytes = new Uint8Array(fs.readFileSync(SOURCE_WASM));
  const watText = fs.readFileSync(SOURCE_WAT, "utf8");
  const watSha256 = crypto.createHash("sha256").update(watText).digest("hex");
  const artifactKind = "moonbit_production_wasm";
  const sourcePath = path.relative(REPO_ROOT, SOURCE_WASM);

  const mutantBytes = assembleAbiHarnessWasm({ omitWipe: true });
  const inspection = await validateWasmBinary(wasmBytes, { requireMemoryExport: true });
  await validateWasmBinary(mutantBytes, { requireMemoryExport: false });

  const watReachability = analyzeWatCallGraphReachability(watText, REQUIRED_EXPORTS);
  if (!watReachability.verified) {
    console.error(
      `ERROR: WAT call-graph instruction reachability check FAILED: ${JSON.stringify(watReachability.reasons)} unresolved=${JSON.stringify(watReachability.unresolvedEdges)}`
    );
    process.exit(1);
  }

  const workerClosureCheck = verifyWorkerClosureCompleteness(WORKER_CLOSURE_ASSETS, PKG_ROOT);
  if (!workerClosureCheck.complete) {
    console.error(
      `ERROR: Worker asset closure check FAILED: ${JSON.stringify(workerClosureCheck)}`
    );
    process.exit(1);
  }
  const workerClosureSha256 = computeWorkerAssetBundleSha256();

  const wasmSha256 = crypto.createHash("sha256").update(wasmBytes).digest("hex");
  const mutantSha256 = crypto.createHash("sha256").update(mutantBytes).digest("hex");

  if (checkOnly) {
    if (
      !fs.existsSync(MANIFEST_PATH) ||
      !fs.existsSync(TARGET_WASM) ||
      !fs.existsSync(BYTES_MODULE_PATH) ||
      !fs.existsSync(TEST_MUTANT_MODULE_PATH)
    ) {
      console.error("ERROR: dist Wasm artifacts, manifest, or test mutant module missing. Run sync_wasm.mjs.");
      process.exit(1);
    }
    const manifest = JSON.parse(fs.readFileSync(MANIFEST_PATH, "utf8"));
    const existingSha = crypto.createHash("sha256").update(fs.readFileSync(TARGET_WASM)).digest("hex");
    const bytesModuleText = fs.readFileSync(BYTES_MODULE_PATH, "utf8");
    if (/OMITTED_WIPE_MUTANT|decodeOmittedWipeMutantWasmBytes/.test(bytesModuleText)) {
      console.error("ERROR: Production dist/wasm_bytes.mjs MUST NOT contain omitted-wipe mutant bytes!");
      process.exit(1);
    }
    if (!bytesModuleText.includes(wasmSha256)) {
      console.error("ERROR: dist/wasm_bytes.mjs SHA-256 drift detected!");
      process.exit(1);
    }
    if (
      manifest.artifactKind !== "moonbit_production_wasm" ||
      manifest.wasmSha256 !== wasmSha256 ||
      existingSha !== wasmSha256 ||
      manifest.watSha256 !== watSha256 ||
      manifest.watReachability?.verified !== true ||
      manifest.watReachability?.graphComplete !== true ||
      manifest.workerClosure?.bundleSha256 !== workerClosureSha256 ||
      manifest.workerClosure?.assetCount !== WORKER_CLOSURE_ASSETS.length
    ) {
      console.error("ERROR: Wasm manifest, WAT reachability, or worker closure SHA-256 drift detected!");
      process.exit(1);
    }
    console.log(
      `OK: pinned Wasm, WAT call-graph reachability (${watReachability.totalFunctions} funcs, 0 crypto div/rem, 0 unresolved edges), and 13-file worker closure (${workerClosureSha256.slice(0, 16)}) match!`
    );
    return;
  }

  fs.writeFileSync(TARGET_WASM, wasmBytes);

  const manifest = {
    schema: "selune.wasm_signer.wasm_manifest.v1",
    abiContract: "selune-wasm-signer-abi-v1",
    abiVersion: 1,
    artifactKind,
    sourcePath,
    watSourcePath: path.relative(REPO_ROOT, SOURCE_WAT),
    watSha256,
    syncedAt: new Date().toISOString(),
    wasmFile: "dist/crypto_wasm_signer.wasm",
    wasmByteLength: wasmBytes.byteLength,
    wasmSha256,
    memoryPages: 64,
    memoryBytes: 4194304,
    sharedMemory: false,
    imports: inspection.imports,
    exports: inspection.exports,
    watReachability,
    workerClosure: {
      assetCount: WORKER_CLOSURE_ASSETS.length,
      assets: [...WORKER_CLOSURE_ASSETS],
      bundleSha256: workerClosureSha256,
      bundleTag: workerClosureSha256.slice(0, 16),
      checkedEdgesCount: workerClosureCheck.checkedEdgesCount,
      complete: workerClosureCheck.complete,
    },
  };
  fs.writeFileSync(MANIFEST_PATH, JSON.stringify(manifest, null, 2) + "\n", "utf8");

  const wasmB64 = Buffer.from(wasmBytes).toString("base64");
  const bytesModuleSrc = `// Auto-generated by scripts/sync_wasm.mjs — pinned production inline Wasm bytes
// so the Dedicated Worker instantiates under strict \`connect-src 'none'\` with zero network fetches.
// Contains ONLY the verified MoonBit production linear-memory Wasm artifact (zero test mutants).

export const WASM_ABI_CONTRACT = "selune-wasm-signer-abi-v1";
export const WASM_ARTIFACT_KIND = ${JSON.stringify(artifactKind)};
export const WASM_SHA256 = ${JSON.stringify(wasmSha256)};
export const WASM_BYTE_LENGTH = ${wasmBytes.byteLength};
export const WASM_BASE64 = ${JSON.stringify(wasmB64)};

function decodeBase64(b64) {
  const bin = atob(b64);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i += 1) {
    out[i] = bin.charCodeAt(i);
  }
  return out;
}

export function decodeEmbeddedWasmBytes() {
  return decodeBase64(WASM_BASE64);
}
`;
  fs.writeFileSync(BYTES_MODULE_PATH, bytesModuleSrc, "utf8");

  const mutantB64 = Buffer.from(mutantBytes).toString("base64");
  const mutantModuleSrc = `// Auto-generated by scripts/sync_wasm.mjs — TEST-ONLY negative-control mutant artifact
// (ws_clear omits memory.fill) for pre-fallback detection tests in test/ ONLY.
// Strictly excluded from production dist/ and src/ runtime modules.

export const OMITTED_WIPE_MUTANT_ARTIFACT_KIND = "negative_control_omitted_wipe_mutant";
export const OMITTED_WIPE_MUTANT_SHA256 = ${JSON.stringify(mutantSha256)};
export const OMITTED_WIPE_MUTANT_BASE64 = ${JSON.stringify(mutantB64)};

function decodeBase64(b64) {
  const bin = atob(b64);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i += 1) {
    out[i] = bin.charCodeAt(i);
  }
  return out;
}

export function decodeOmittedWipeMutantWasmBytes() {
  return decodeBase64(OMITTED_WIPE_MUTANT_BASE64);
}
`;
  fs.writeFileSync(TEST_MUTANT_MODULE_PATH, mutantModuleSrc, "utf8");
  console.log(
    `Synced Wasm (${artifactKind}, ${wasmBytes.byteLength} B, sha256=${wasmSha256}, watReachability=verified, workerClosure=${workerClosureSha256.slice(0, 16)})`
  );
}

if (process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href) {
  main().catch((err) => {
    console.error(err);
    process.exit(1);
  });
}
