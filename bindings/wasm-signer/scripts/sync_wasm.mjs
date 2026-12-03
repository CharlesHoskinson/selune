#!/usr/bin/env node
// Syncs ../../libs/crypto_wasm_signer/dist/crypto_wasm_signer.wasm into
// bindings/wasm-signer/dist/crypto_wasm_signer.wasm, verifies binary-derived Wasm
// call-graph instruction reachability + exact 1-to-1 binary-to-WAT correspondence
// (`R1-13`, `V032-H-038`), pins SHA-256 digests in dist/wasm_manifest.json, emits
// inline base64 module dist/wasm_bytes.mjs and dist/worker_bundle_pin.mjs so the
// Dedicated Worker runs under strict `connect-src 'none'` and attests its exact
// 256-bit closure digest in every handshake (`B-10`).
//
// Emits the strict-ABI omitted-wipe negative-control mutant Wasm binary ONLY into
// test/test_mutant_bytes.mjs (strictly excluded from production dist/wasm_bytes.mjs).

import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { fileURLToPath, pathToFileURL } from "node:url";
import {
  WORKER_BUNDLE_PIN_ASSET,
  WORKER_CLOSURE_ASSETS,
  computeWorkerAssetBundleSha256,
  formatCanonicalWorkerBundlePinModule,
  verifyCanonicalWorkerBundlePinBytes,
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
const WORKER_PIN_MODULE_PATH = path.join(PKG_ROOT, WORKER_BUNDLE_PIN_ASSET);
const TEST_MUTANT_MODULE_PATH = path.join(TEST_DIR, "test_mutant_bytes.mjs");

export const REQUIRED_EXPORTS = [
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
  // 3: (i32) -> i32                      (ws_derive_pubkey, ws_keygen_secp256k1, ws_unwrap_secp256k1_envelope)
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

  const globals = Array.from({ length: 8 }, () => [I32, 0x01, ...i32Const(0), 0x0b]);

  const globalGet = (idx) => [0x23, ...encodeUleb(idx)];
  const globalSet = (idx) => [0x24, ...encodeUleb(idx)];
  const localGet = (idx) => [0x20, ...encodeUleb(idx)];
  const localSet = (idx) => [0x21, ...encodeUleb(idx)];

  const fAbiVersion = encodeFuncBody([], [...i32Const(1)]);
  const fExpectedMem = encodeFuncBody([], [...i32Const(4194304)]);
  const fSecretBase = encodeFuncBody([], [...i32Const(4096)]);
  const fSecretLen = encodeFuncBody([], [...i32Const(8192)]);
  const fState = encodeFuncBody([], [...globalGet(0)]);
  const fLastSigLen = encodeFuncBody([], [...globalGet(6)]);
  const fLastPubkeyLen = encodeFuncBody([], [...globalGet(7)]);

  const fBegin = encodeFuncBody([], [
    ...globalGet(0), 0x45, 0x04, VOID, 0x05, ...i32Const(4), ...globalSet(0), ...i32Const(-10), 0x0f, 0x0b,
    ...localGet(0), ...i32Const(1), 0x48, ...localGet(0), ...i32Const(6), 0x4a, 0x72,
    0x04, VOID, ...i32Const(4), ...globalSet(0), ...i32Const(-12), 0x0f, 0x0b,
    ...localGet(0), ...i32Const(2), 0x4c, ...localGet(4), ...i32Const(1), 0x71, 0x71,
    0x04, VOID, ...i32Const(4), ...globalSet(0), ...i32Const(-15), 0x0f, 0x0b,
    ...localGet(0), ...i32Const(5), 0x46, 0x04, VOID,
      ...localGet(4), ...i32Const(1), 0x71, 0x45, 0x04, VOID, ...i32Const(4), ...globalSet(0), ...i32Const(-15), 0x0f, 0x0b,
      ...localGet(2), ...i32Const(32), 0x47, 0x04, VOID, ...i32Const(4), ...globalSet(0), ...i32Const(-13), 0x0f, 0x0b,
    0x0b,
    ...localGet(0), ...i32Const(6), 0x46, 0x04, VOID,
      ...localGet(2), ...i32Const(32), 0x47, 0x04, VOID, ...i32Const(4), ...globalSet(0), ...i32Const(-13), 0x0f, 0x0b,
    0x0b,
    ...localGet(2), ...i32Const(0), 0x48, ...localGet(2), ...i32Const(1048576), 0x4a, 0x72,
    0x04, VOID, ...i32Const(4), ...globalSet(0), ...i32Const(-13), 0x0f, 0x0b,
    ...localGet(0), ...i32Const(3), 0x4e, ...localGet(3), ...i32Const(256), 0x47, 0x71,
    0x04, VOID, ...i32Const(4), ...globalSet(0), ...i32Const(-16), 0x0f, 0x0b,
    ...localGet(0), ...globalSet(1), ...localGet(1), ...globalSet(2), ...localGet(2), ...globalSet(3),
    ...localGet(3), ...globalSet(4), ...localGet(4), ...globalSet(5), ...i32Const(0), ...globalSet(6),
    ...i32Const(1), ...globalSet(0), ...i32Const(0),
  ]);

  const fSignOnce = encodeFuncBody([[2, I32]], [
    ...globalGet(0), ...i32Const(1), 0x47, 0x04, VOID, ...i32Const(-11), 0x0f, 0x0b,
    ...globalGet(1), ...i32Const(2), 0x4c, 0x04, VOID,
      ...i32Const(0), ...localSet(0), ...i32Const(0), ...localSet(1),
      0x03, VOID,
        ...localGet(1), ...i32Const(12544), ...localGet(0), 0x6a, 0x2d, 0x00, 0x00, 0x72, ...localSet(1),
        ...localGet(0), ...i32Const(1), 0x6a, ...localSet(0), ...localGet(0), ...i32Const(64), 0x48, 0x0d, 0x00,
      0x0b,
      ...localGet(1), 0x45, 0x04, VOID, ...i32Const(4), ...globalSet(0), ...i32Const(-17), 0x0f, 0x0b,
      ...i32Const(12672), ...i32Const(12544), ...i32Const(64), 0xfc, 0x0a, 0x00, 0x00,
      ...i32Const(64), ...globalSet(6), ...i32Const(2), ...globalSet(0), ...i32Const(0), 0x0f,
    0x0b,
    ...i32Const(0), ...localSet(0), ...i32Const(0), ...localSet(1),
    0x03, VOID,
      ...localGet(1), ...i32Const(4096), ...localGet(0), 0x6a, 0x2d, 0x00, 0x00, 0x72, ...localSet(1),
      ...localGet(0), ...i32Const(1), 0x6a, ...localSet(0), ...localGet(0), ...i32Const(32), 0x48, 0x0d, 0x00,
    0x0b,
    ...localGet(1), 0x45, 0x04, VOID, ...i32Const(4), ...globalSet(0), ...i32Const(-14), 0x0f, 0x0b,
    ...i32Const(0), ...localSet(0), ...i32Const(0), ...localSet(1),
    0x03, VOID,
      ...localGet(1), ...i32Const(4128), ...localGet(0), 0x6a, 0x2d, 0x00, 0x00, 0x72, ...localSet(1),
      ...localGet(0), ...i32Const(1), 0x6a, ...localSet(0), ...localGet(0), ...i32Const(32), 0x48, 0x0d, 0x00,
    0x0b,
    ...localGet(1), 0x45, 0x04, VOID, ...i32Const(4), ...globalSet(0), ...i32Const(-16), 0x0f, 0x0b,
    ...i32Const(0), ...localSet(0),
    0x03, VOID,
      ...i32Const(12672), ...localGet(0), 0x6a,
      ...i32Const(4128), ...localGet(0), 0x6a, 0x2d, 0x00, 0x00,
      ...i32Const(0x5a), 0x73, ...i32Const(1), 0x72, 0x3a, 0x00, 0x00,
      ...localGet(0), ...i32Const(1), 0x6a, ...localSet(0), ...localGet(0), ...i32Const(64), 0x48, 0x0d, 0x00,
    0x0b,
    ...i32Const(64), ...globalSet(6), ...i32Const(2), ...globalSet(0), ...i32Const(0),
  ]);

  const fVerifyCandidate = encodeFuncBody([], [
    ...localGet(3), ...i32Const(64), 0x48, 0x04, VOID, ...i32Const(-18), 0x0f, 0x0b, ...i32Const(0),
  ]);

  const fDerivePubkey = encodeFuncBody([], [
    ...localGet(0), ...i32Const(6), 0x46, 0x04, VOID,
      ...i32Const(12800), ...i32Const(0x33), ...i32Const(32), 0xfc, 0x0b, 0x00,
      ...i32Const(32), ...globalSet(7), ...i32Const(0), 0x0f,
    0x0b,
    ...i32Const(12800), ...i32Const(0x02), 0x3a, 0x00, 0x00,
    ...i32Const(12801), ...i32Const(0x22), ...i32Const(32), 0xfc, 0x0b, 0x00,
    ...i32Const(33), ...globalSet(7), ...i32Const(0),
  ]);

  const fKeygen = encodeFuncBody([], [
    ...i32Const(4096), ...i32Const(4128), ...i32Const(32), 0xfc, 0x0a, 0x00, 0x00,
    ...i32Const(4096), ...i32Const(4096), 0x2d, 0x00, 0x00, ...i32Const(1), 0x72, 0x3a, 0x00, 0x00,
    ...localGet(0), 0x10, 0x0a,
  ]);

  // Func 12: ws_unwrap_secp256k1_envelope(aad_len) -> i32 (test mutant stub)
  const fUnwrapEnvelope = encodeFuncBody([], [
    ...i32Const(4096), ...i32Const(4736), ...i32Const(32), 0xfc, 0x0a, 0x00, 0x00,
    ...i32Const(4096), ...i32Const(4096), 0x2d, 0x00, 0x00, ...i32Const(1), 0x72, 0x3a, 0x00, 0x00,
    ...i32Const(4736), ...i32Const(0), ...i32Const(4480), 0xfc, 0x0b, 0x00,
    ...i32Const(0),
  ]);

  // Func 13: ws_clear() -> i32
  const clearBody = omitWipe
    ? [...i32Const(0), ...globalSet(6), ...i32Const(3), ...globalSet(0), ...i32Const(0)]
    : [
        ...i32Const(4096), ...i32Const(0), ...i32Const(8192), 0xfc, 0x0b, 0x00,
        ...i32Const(0), ...globalSet(6), ...i32Const(3), ...globalSet(0), ...i32Const(0),
      ];
  const fClear = encodeFuncBody([], clearBody);

  const funcTypeIndices = [0, 0, 0, 0, 0, 0, 0, 1, 0, 2, 3, 3, 3, 0];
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
    fUnwrapEnvelope,
    fClear,
  ];

  const moduleBytes = [
    0x00, 0x61, 0x73, 0x6d,
    0x01, 0x00, 0x00, 0x00,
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

// ==================== Binary Wasm Decoder & Reachability Analyzer (`R1-13`) ====================

const DIV_REM_I64_OPCODES = new Map([
  [0x7f, "i64.div_s"],
  [0x80, "i64.div_u"],
  [0x81, "i64.rem_s"],
  [0x82, "i64.rem_u"],
]);
const DIV_REM_I32_OPCODES = new Map([
  [0x6d, "i32.div_s"],
  [0x6e, "i32.div_u"],
  [0x6f, "i32.rem_s"],
  [0x70, "i32.rem_u"],
]);
// Binary-only instruction exemptions (`R1-13`): strictly keyed by exact binary function
// index + exact binary function body length + exact binary function body SHA-256 (ZERO
// reliance on WAT function names for any instruction exemption!).
export const PINNED_TLSF_MEMORY_GROW_EXEMPTIONS = new Map([
  [
    4,
    Object.freeze({
      role: "tlsf_initialize",
      bodyByteLength: 174,
      bodySha256: "d026555a84990d9e12d50d941e4289e1e9e8c3c071c01182fc406303488f614b",
    }),
  ],
  [
    6,
    Object.freeze({
      role: "tlsf_grow_memory",
      bodyByteLength: 128,
      bodySha256: "d85ae630faa5d26425c6e8ccfc900c926b101cf0653737fe4f1442c95716c4e9",
    }),
  ],
]);
export const PINNED_BUILTIN_FORMAT_I32_DIV_REM_EXEMPTIONS = new Map([
  [
    484,
    Object.freeze({
      role: "builtin_radix_count32",
      bodyByteLength: 59,
      bodySha256: "b729d5d0725c877193cbe6ac69313bdb1384230f17d44f600aacb27249382a8d",
      allowedOps: Object.freeze(["i32.div_u"]),
    }),
  ],
  [
    485,
    Object.freeze({
      role: "builtin_hex_count32",
      bodyByteLength: 35,
      bodySha256: "0f7037902a8fcea3cb6f59d87d88bd58cf7fdd6676440726c99b22335265d964",
      allowedOps: Object.freeze(["i32.div_s"]),
    }),
  ],
  [
    487,
    Object.freeze({
      role: "builtin_int_to_string_dec",
      bodyByteLength: 544,
      bodySha256: "37dab6d68b831dabe46fcfc9d05458ad9bc073f445b530f1e99ea37c02acaa73",
      allowedOps: Object.freeze(["i32.div_s", "i32.div_u", "i32.rem_s", "i32.rem_u"]),
    }),
  ],
  [
    488,
    Object.freeze({
      role: "builtin_int_to_string_generic",
      bodyByteLength: 236,
      bodySha256: "cbb72215893141890cd0a1de3ebb99bad8473d665b00567a40a82bdd6867b3e5",
      allowedOps: Object.freeze(["i32.div_u"]),
    }),
  ],
  [
    489,
    Object.freeze({
      role: "builtin_int_to_string_hex",
      bodyByteLength: 199,
      bodySha256: "a6f84b9c94036febbee815b7dbf3e8d9ddd7d6ea823119ae703e5aa983a78c69",
      allowedOps: Object.freeze(["i32.div_s", "i32.rem_s"]),
    }),
  ],
]);
const HEAP_START_MIN_OFFSET = 1310720;

class WasmReader {
  constructor(bytes, offset = 0, end = bytes.length) {
    this.bytes = bytes;
    this.pos = offset;
    this.end = end;
  }
  remaining() {
    return this.end - this.pos;
  }
  u8() {
    if (this.pos >= this.end) throw new Error("unexpected EOF in Wasm binary");
    return this.bytes[this.pos++];
  }
  skip(n) {
    if (this.pos + n > this.end) throw new Error("unexpected EOF skipping bytes in Wasm binary");
    this.pos += n;
  }
  uleb() {
    let result = 0;
    let shift = 0;
    for (let i = 0; i < 5; i += 1) {
      const b = this.u8();
      result |= (b & 0x7f) << shift;
      if ((b & 0x80) === 0) return result >>> 0;
      shift += 7;
    }
    throw new Error("overlong u32 LEB128 in Wasm binary");
  }
  sleb32() {
    let result = 0;
    let shift = 0;
    for (let i = 0; i < 5; i += 1) {
      const b = this.u8();
      result |= (b & 0x7f) << shift;
      shift += 7;
      if ((b & 0x80) === 0) {
        if (shift < 32 && (b & 0x40) !== 0) result |= (~0) << shift;
        return result | 0;
      }
    }
    throw new Error("overlong s32 LEB128 in Wasm binary");
  }
  sleb64Skip() {
    for (let i = 0; i < 10; i += 1) {
      const b = this.u8();
      if ((b & 0x80) === 0) return;
    }
    throw new Error("overlong s64 LEB128 in Wasm binary");
  }
  str() {
    const len = this.uleb();
    if (this.pos + len > this.end) throw new Error("unexpected EOF reading Wasm string");
    const s = new TextDecoder().decode(this.bytes.subarray(this.pos, this.pos + len));
    this.pos += len;
    return s;
  }
  limits() {
    const flags = this.u8();
    const min = this.uleb();
    const max = (flags & 0x01) !== 0 ? this.uleb() : null;
    const shared = (flags & 0x02) !== 0;
    return { flags, min, max, shared };
  }
  readConstI32Expr() {
    const op = this.u8();
    if (op !== 0x41) return { ok: false, value: null, opcode: op };
    const value = this.sleb32();
    const endOp = this.u8();
    if (endOp !== 0x0b) return { ok: false, value: null, opcode: endOp };
    return { ok: true, value };
  }
  skipInitExpr() {
    let depth = 0;
    while (this.pos < this.end) {
      const op = this.u8();
      if (op === 0x0b) {
        if (depth === 0) return;
        depth -= 1;
      } else if (op === 0x41) {
        this.sleb32();
      } else if (op === 0x42) {
        this.sleb64Skip();
      } else if (op === 0x43) {
        this.skip(4);
      } else if (op === 0x44) {
        this.skip(8);
      } else if (op === 0x23 || op === 0xd2) {
        this.uleb();
      } else if (op === 0xd0) {
        this.u8();
      } else {
        throw new Error(`unsupported init-expr opcode 0x${op.toString(16)}`);
      }
    }
    throw new Error("unterminated init-expr in Wasm binary");
  }
}

function decodeFunctionBody(bodyBytes, funcIdx) {
  const r = new WasmReader(bodyBytes);
  const localGroups = r.uleb();
  for (let g = 0; g < localGroups; g += 1) {
    r.uleb(); // count
    r.u8(); // valtype
  }

  const directCalls = [];
  const indirectCalls = [];
  const unsupportedEdges = [];
  const i32DivRemOps = new Set();
  const i64DivRemOps = new Set();
  let memoryFillCount = 0;
  let memoryGrowCount = 0;

  let blockDepth = 0;
  while (r.remaining() > 0) {
    const op = r.u8();
    if (op === 0x00 || op === 0x01) {
      // unreachable, nop
    } else if (op === 0x02 || op === 0x03 || op === 0x04) {
      // block, loop, if (blocktype: 0x40, valtype, or signed LEB32 typeidx)
      const bt = r.bytes[r.pos];
      if (bt === 0x40 || bt === 0x7f || bt === 0x7e || bt === 0x7d || bt === 0x7c || bt === 0x7b || bt === 0x70 || bt === 0x6f) {
        r.u8();
      } else {
        r.sleb32();
      }
      blockDepth += 1;
    } else if (op === 0x05) {
      // else
    } else if (op === 0x0b) {
      if (blockDepth === 0) {
        if (r.remaining() !== 0) {
          unsupportedEdges.push({ from: funcIdx, kind: "trailing_code_bytes", detail: `remaining=${r.remaining()}` });
        }
        break;
      }
      blockDepth -= 1;
    } else if (op === 0x0c || op === 0x0d) {
      r.uleb(); // br, br_if
    } else if (op === 0x0e) {
      const cnt = r.uleb();
      for (let k = 0; k < cnt; k += 1) r.uleb();
      r.uleb(); // default label
    } else if (op === 0x0f) {
      // return
    } else if (op === 0x10) {
      directCalls.push(r.uleb());
    } else if (op === 0x11) {
      const typeIdx = r.uleb();
      const tableIdx = r.uleb();
      indirectCalls.push({ typeIdx, tableIdx });
    } else if (op === 0x12 || op === 0x13 || op === 0x14 || op === 0x15) {
      // Tail calls / typed funcref call_ref: fail closed as unsupported edge (`R1-13`)
      unsupportedEdges.push({ from: funcIdx, kind: "unsupported_call_opcode", detail: `0x${op.toString(16)}` });
      break;
    } else if (op === 0x1a || op === 0x1b) {
      // drop, select
    } else if (op === 0x1c) {
      const n = r.uleb();
      for (let k = 0; k < n; k += 1) r.u8();
    } else if (op >= 0x20 && op <= 0x24) {
      r.uleb(); // local.get/set/tee, global.get/set
    } else if (op === 0x25 || op === 0x26) {
      const tIdx = r.uleb();
      unsupportedEdges.push({ from: funcIdx, kind: "unsupported_table_access", detail: `op=0x${op.toString(16)} table=${tIdx}` });
    } else if (op >= 0x28 && op <= 0x3e) {
      r.uleb(); // align
      r.uleb(); // offset
    } else if (op === 0x3f) {
      r.u8(); // memory.size memidx
    } else if (op === 0x40) {
      r.u8(); // memory.grow memidx
      memoryGrowCount += 1;
    } else if (op === 0x41) {
      r.sleb32();
    } else if (op === 0x42) {
      r.sleb64Skip();
    } else if (op === 0x43) {
      r.skip(4);
    } else if (op === 0x44) {
      r.skip(8);
    } else if (op >= 0x45 && op <= 0xc4) {
      if (DIV_REM_I32_OPCODES.has(op)) {
        i32DivRemOps.add(DIV_REM_I32_OPCODES.get(op));
      } else if (DIV_REM_I64_OPCODES.has(op)) {
        i64DivRemOps.add(DIV_REM_I64_OPCODES.get(op));
      }
    } else if (op === 0xd0) {
      r.u8(); // ref.null
    } else if (op === 0xd1) {
      // ref.is_null
    } else if (op === 0xd2) {
      const refIdx = r.uleb();
      unsupportedEdges.push({ from: funcIdx, kind: "unsupported_ref_func_in_code", detail: `func=${refIdx}` });
    } else if (op === 0xfc) {
      const sub = r.uleb();
      if (sub >= 0 && sub <= 7) {
        // saturating truncations
      } else if (sub === 8) {
        r.uleb(); // memory.init dataidx
        r.u8(); // memidx
      } else if (sub === 9) {
        r.uleb(); // data.drop dataidx
      } else if (sub === 10) {
        r.u8(); // memory.copy dst
        r.u8(); // src
      } else if (sub === 11) {
        r.u8(); // memory.fill memidx
        memoryFillCount += 1;
      } else if (sub >= 12 && sub <= 17) {
        // table.init / elem.drop / table.copy / table.grow / table.size / table.fill -> fail closed!
        unsupportedEdges.push({ from: funcIdx, kind: "unsupported_table_bulk_op", detail: `0xfc:${sub}` });
        break;
      } else {
        unsupportedEdges.push({ from: funcIdx, kind: "unsupported_fc_opcode", detail: `0xfc:${sub}` });
        break;
      }
    } else if (op === 0xfd) {
      // WebAssembly 2.0 128-bit SIMD opcodes (zero control flow, zero div/rem, zero table/memory grow)
      const sub = r.uleb();
      if (sub <= 11 || sub === 92 || sub === 93) {
        r.uleb(); // align
        r.uleb(); // offset
      } else if (sub === 12 || sub === 13) {
        r.skip(16); // v128.const / i8x16.shuffle 16-byte immediate
      } else if (sub >= 21 && sub <= 34) {
        r.u8(); // laneidx
      } else if (sub >= 84 && sub <= 91) {
        r.uleb(); // align
        r.uleb(); // offset
        r.u8(); // laneidx
      } else if (sub > 255) {
        unsupportedEdges.push({ from: funcIdx, kind: "unsupported_simd_opcode", detail: `0xfd:${sub}` });
        break;
      }
    } else {
      unsupportedEdges.push({ from: funcIdx, kind: "unsupported_wasm_opcode", detail: `0x${op.toString(16)}` });
      break;
    }
  }

  const bodySha256 = crypto.createHash("sha256").update(bodyBytes).digest("hex");

  return {
    funcIdx,
    bodyByteLength: bodyBytes.byteLength,
    bodySha256,
    directCalls,
    indirectCalls,
    unsupportedEdges,
    i32DivRemOps: [...i32DivRemOps].sort(),
    i64DivRemOps: [...i64DivRemOps].sort(),
    memoryFillCount,
    memoryGrowCount,
  };
}

function parseWasmBinaryModule(wasmBytes) {
  const bytes = wasmBytes instanceof Uint8Array ? wasmBytes : new Uint8Array(wasmBytes);
  if (
    bytes.length < 8 ||
    bytes[0] !== 0x00 ||
    bytes[1] !== 0x61 ||
    bytes[2] !== 0x73 ||
    bytes[3] !== 0x6d ||
    bytes[4] !== 0x01 ||
    bytes[5] !== 0x00 ||
    bytes[6] !== 0x00 ||
    bytes[7] !== 0x00
  ) {
    throw new Error("Invalid Wasm magic/version header");
  }

  const r = new WasmReader(bytes, 8, bytes.length);
  const types = [];
  const imports = [];
  let numImportedFuncs = 0;
  let numImportedTables = 0;
  const funcTypeIndices = [];
  const tables = [];
  const definedMemories = [];
  const exportsMap = new Map();
  let startFuncIdx = null;
  const elemFuncIndices = [];
  const elemErrors = [];
  const dataErrors = [];
  const funcBodies = [];

  while (r.remaining() > 0) {
    const secId = r.u8();
    const secLen = r.uleb();
    const secEnd = r.pos + secLen;
    if (secEnd > bytes.length) throw new Error(`Section ${secId} overflows Wasm binary`);
    const sr = new WasmReader(bytes, r.pos, secEnd);

    if (secId === 1) {
      const cnt = sr.uleb();
      for (let i = 0; i < cnt; i += 1) {
        const tag = sr.u8();
        if (tag !== 0x60) throw new Error(`Unsupported type tag 0x${tag.toString(16)}`);
        const pCnt = sr.uleb();
        const params = [];
        for (let j = 0; j < pCnt; j += 1) params.push(sr.u8());
        const rCnt = sr.uleb();
        const results = [];
        for (let j = 0; j < rCnt; j += 1) results.push(sr.u8());
        types.push({ params, results });
      }
    } else if (secId === 2) {
      const cnt = sr.uleb();
      for (let i = 0; i < cnt; i += 1) {
        const mod = sr.str();
        const name = sr.str();
        const kind = sr.u8();
        if (kind === 0x00) {
          const typeIdx = sr.uleb();
          numImportedFuncs += 1;
          imports.push({ mod, name, kind: "function", typeIdx });
        } else if (kind === 0x01) {
          const elemType = sr.u8();
          const lim = sr.limits();
          numImportedTables += 1;
          imports.push({ mod, name, kind: "table", elemType, limits: lim });
        } else if (kind === 0x02) {
          const lim = sr.limits();
          imports.push({ mod, name, kind: "memory", limits: lim });
        } else if (kind === 0x03) {
          const vt = sr.u8();
          const mut = sr.u8();
          imports.push({ mod, name, kind: "global", valType: vt, mutable: mut === 1 });
        } else {
          throw new Error(`Unknown import kind 0x${kind.toString(16)}`);
        }
      }
    } else if (secId === 3) {
      const cnt = sr.uleb();
      for (let i = 0; i < cnt; i += 1) funcTypeIndices.push(sr.uleb());
    } else if (secId === 4) {
      const cnt = sr.uleb();
      for (let i = 0; i < cnt; i += 1) {
        const elemType = sr.u8();
        const lim = sr.limits();
        tables.push({ elemType, limits: lim });
      }
    } else if (secId === 5) {
      const cnt = sr.uleb();
      for (let i = 0; i < cnt; i += 1) definedMemories.push(sr.limits());
    } else if (secId === 6) {
      const cnt = sr.uleb();
      for (let i = 0; i < cnt; i += 1) {
        sr.u8(); // valtype
        sr.u8(); // mut
        sr.skipInitExpr();
      }
    } else if (secId === 7) {
      const cnt = sr.uleb();
      for (let i = 0; i < cnt; i += 1) {
        const name = sr.str();
        const kind = sr.u8();
        const index = sr.uleb();
        exportsMap.set(name, { kind, index });
      }
    } else if (secId === 8) {
      startFuncIdx = sr.uleb();
    } else if (secId === 9) {
      const cnt = sr.uleb();
      for (let i = 0; i < cnt; i += 1) {
        const flags = sr.uleb();
        if (flags === 0) {
          const offExpr = sr.readConstI32Expr();
          if (!offExpr.ok) {
            elemErrors.push(`elem_${i}_non_const_offset`);
            break;
          }
          const fnCnt = sr.uleb();
          for (let j = 0; j < fnCnt; j += 1) elemFuncIndices.push(sr.uleb());
        } else if (flags === 2) {
          const tableIdx = sr.uleb();
          const offExpr = sr.readConstI32Expr();
          const elemKind = sr.u8();
          if (tableIdx !== 0 || !offExpr.ok || elemKind !== 0x00) {
            elemErrors.push(`elem_${i}_unsupported_active_table_${tableIdx}`);
            break;
          }
          const fnCnt = sr.uleb();
          for (let j = 0; j < fnCnt; j += 1) elemFuncIndices.push(sr.uleb());
        } else {
          elemErrors.push(`elem_${i}_unsupported_flags_${flags}`);
          break;
        }
      }
    } else if (secId === 10) {
      const cnt = sr.uleb();
      for (let i = 0; i < cnt; i += 1) {
        const bodyLen = sr.uleb();
        const bodySlice = bytes.subarray(sr.pos, sr.pos + bodyLen);
        sr.skip(bodyLen);
        funcBodies.push(decodeFunctionBody(bodySlice, numImportedFuncs + i));
      }
    } else if (secId === 11) {
      const cnt = sr.uleb();
      for (let i = 0; i < cnt; i += 1) {
        const flags = sr.uleb();
        if (flags === 0) {
          const offExpr = sr.readConstI32Expr();
          const dlen = sr.uleb();
          sr.skip(dlen);
          if (!offExpr.ok || offExpr.value < HEAP_START_MIN_OFFSET) {
            dataErrors.push(`data_${i}_offset_${String(offExpr.value)}_below_heap_start`);
          }
        } else if (flags === 1) {
          const dlen = sr.uleb();
          sr.skip(dlen);
        } else {
          dataErrors.push(`data_${i}_unsupported_flags_${flags}`);
          break;
        }
      }
    }
    r.pos = secEnd;
  }

  return {
    types,
    imports,
    numImportedFuncs,
    numImportedTables,
    funcTypeIndices,
    tables,
    definedMemories,
    exportsMap,
    startFuncIdx,
    elemFuncIndices,
    elemErrors,
    dataErrors,
    funcBodies,
  };
}

function parseWatSummaryForCorrespondence(watText) {
  const lines = watText.split(/\r?\n/);
  const orderedFuncs = [];
  const nameToIndex = new Map();
  const exportsMap = new Map();

  for (const m of watText.matchAll(/\(export\s+"([^"]+)"\s+\(func\s+(\$[^\s)]+)\)\)/g)) {
    exportsMap.set(m[1], m[2]);
  }
  let cur = null;
  for (let i = 0; i < lines.length; i += 1) {
    const line = lines[i];
    const m = line.match(/^\(func\s+(\$[^\s(]+)/);
    if (m) {
      if (cur) orderedFuncs.push(cur);
      const idx = orderedFuncs.length;
      cur = { idx, name: m[1], body: [line] };
      nameToIndex.set(m[1], idx);
      const em = line.match(/\(export\s+"([^"]+)"\)/);
      if (em) exportsMap.set(em[1], m[1]);
    } else if (cur) {
      cur.body.push(line);
      if (/^\((?:export|global|elem|data|table|memory|type)\s/.test(line)) {
        orderedFuncs.push(cur);
        cur = null;
      }
    }
  }
  if (cur) orderedFuncs.push(cur);

  const elemTargets = [];
  for (const m of watText.matchAll(/\(ref\.func\s+(\$[^\s)]+)\)/g)) {
    elemTargets.push(m[1]);
  }

  const funcSummaries = orderedFuncs.map((f) => {
    const text = f.body.join("\n");
    return {
      idx: f.idx,
      name: f.name,
      hasMemoryFill: /\bmemory\.fill\b/.test(text),
      hasMemoryGrow: /\bmemory\.grow\b/.test(text),
      hasI32DivRem: /\bi32\.(?:div|rem)_[su]\b/.test(text),
      hasI64DivRem: /\bi64\.(?:div|rem)_[su]\b/.test(text),
      hasCallIndirect: /\bcall_indirect\b/.test(text),
    };
  });

  return { orderedFuncs: funcSummaries, nameToIndex, exportsMap, elemTargets };
}

export function analyzeWasmBinaryReachability(
  wasmBytes,
  watText = null,
  requiredExports = REQUIRED_EXPORTS
) {
  if (!(wasmBytes instanceof Uint8Array) || wasmBytes.byteLength === 0) {
    return {
      verified: false,
      graphComplete: false,
      binaryDerived: true,
      binaryToWatVerified: false,
      reasons: ["missing_wasm_bytes"],
      unresolvedEdges: [],
    };
  }

  let mod;
  try {
    mod = parseWasmBinaryModule(wasmBytes);
  } catch (err) {
    return {
      verified: false,
      graphComplete: false,
      binaryDerived: true,
      binaryToWatVerified: false,
      reasons: [`wasm_binary_decode_error:${String(err?.message ?? err)}`],
      unresolvedEdges: [],
    };
  }

  const reasons = [];
  const unresolvedEdges = [];

  // 1. Validate exact import closure & fixed 64-page unshared memory directly from binary.
  const fixedMemoryOk =
    mod.imports.length === 1 &&
    mod.imports[0].mod === "env" &&
    mod.imports[0].name === "memory" &&
    mod.imports[0].kind === "memory" &&
    mod.imports[0].limits.min === 64 &&
    mod.imports[0].limits.max === 64 &&
    mod.imports[0].limits.shared === false &&
    mod.definedMemories.length === 0 &&
    mod.numImportedFuncs === 0 &&
    mod.numImportedTables === 0;
  if (!fixedMemoryOk) reasons.push("memory_import_not_fixed_64_64_unshared");

  // 2. Validate fixed funcref table & element/data sections directly from binary.
  if (mod.tables.length > 1) {
    reasons.push("multiple_tables_unsupported");
  }
  for (let ti = 0; ti < mod.tables.length; ti += 1) {
    const tbl = mod.tables[ti];
    if (tbl.elemType !== 0x70 || tbl.limits.max === null || tbl.limits.min !== tbl.limits.max) {
      reasons.push(`table_${ti}_not_fixed_funcref`);
    }
  }
  if (mod.elemErrors.length > 0) {
    reasons.push(...mod.elemErrors);
    unresolvedEdges.push({ from: "<elem_section>", to: mod.elemErrors.join(","), kind: "unsupported_elem" });
  }
  if (mod.dataErrors.length > 0) {
    reasons.push(...mod.dataErrors);
  }
  if (mod.funcBodies.length !== mod.funcTypeIndices.length) {
    reasons.push("function_code_section_count_mismatch");
  }
  for (const elemFnIdx of mod.elemFuncIndices) {
    if (elemFnIdx < 0 || elemFnIdx >= mod.funcBodies.length) {
      unresolvedEdges.push({ from: "<elem_table>", to: `func#${elemFnIdx}`, kind: "elem_ref_oob" });
    }
  }

  // 3. Verify exact 1-to-1 binary-to-WAT correspondence when WAT text is supplied (`R1-13`).
  let binaryToWatVerified = false;
  let idxToName = (idx) => `func#${idx}`;
  if (typeof watText === "string" && watText.length > 0) {
    const wat = parseWatSummaryForCorrespondence(watText);
    const corrErrors = [];
    if (wat.orderedFuncs.length !== mod.funcBodies.length) {
      corrErrors.push(`func_count_mismatch:bin=${mod.funcBodies.length},wat=${wat.orderedFuncs.length}`);
    }
    for (const expName of requiredExports) {
      const binExp = mod.exportsMap.get(expName);
      const watFnName = wat.exportsMap.get(expName);
      const watIdx = watFnName !== undefined ? wat.nameToIndex.get(watFnName) : undefined;
      if (!binExp || binExp.kind !== 0 || watIdx === undefined || binExp.index !== watIdx) {
        corrErrors.push(`export_mismatch:${expName}:bin=${binExp?.index ?? "none"},wat=${watIdx ?? "none"}`);
      }
    }
    const watElemIndices = wat.elemTargets.map((nm) => wat.nameToIndex.get(nm));
    if (
      watElemIndices.length !== mod.elemFuncIndices.length ||
      watElemIndices.some((idx, i) => idx !== mod.elemFuncIndices[i])
    ) {
      corrErrors.push("elem_table_mismatch");
    }
    if (corrErrors.length === 0) {
      for (let i = 0; i < mod.funcBodies.length; i += 1) {
        const bf = mod.funcBodies[i];
        const wf = wat.orderedFuncs[i];
        if (
          (bf.memoryFillCount > 0) !== wf.hasMemoryFill ||
          (bf.memoryGrowCount > 0) !== wf.hasMemoryGrow ||
          (bf.i32DivRemOps.length > 0) !== wf.hasI32DivRem ||
          (bf.i64DivRemOps.length > 0) !== wf.hasI64DivRem ||
          (bf.indirectCalls.length > 0) !== wf.hasCallIndirect
        ) {
          corrErrors.push(`func_body_mismatch:idx=${i}:${wf.name}`);
          break;
        }
      }
    }
    if (corrErrors.length > 0) {
      reasons.push("wasm_wat_correspondence_mismatch");
      unresolvedEdges.push({ from: "<binary_wat_check>", to: corrErrors.join(";"), kind: "crossed_artifact" });
    } else {
      binaryToWatVerified = true;
      idxToName = (idx) => wat.orderedFuncs[idx]?.name ?? `func#${idx}`;
    }
  }

  // 4. Traverse binary call graph from ALL required exports (plus binary `start` if present).
  const perExport = {};
  const cryptoDivRemSites = new Set();
  const builtinFormatDivRemSites = new Set();
  const i64DivRemSites = new Set();
  const nonTlsfMemoryGrowSites = new Set();
  const tlsfMemoryGrowSites = new Set();
  const binaryExemptionBindings = new Map();
  let wsClearMemoryFillReachable = false;

  const matchesPinnedTlsfExemption = (fIdx, body) => {
    const pin = PINNED_TLSF_MEMORY_GROW_EXEMPTIONS.get(fIdx);
    if (!pin) return null;
    if (body.bodyByteLength === pin.bodyByteLength && body.bodySha256 === pin.bodySha256) {
      return pin;
    }
    return null;
  };

  const matchesPinnedFormatDivExemption = (fIdx, body, op) => {
    const pin = PINNED_BUILTIN_FORMAT_I32_DIV_REM_EXEMPTIONS.get(fIdx);
    if (!pin) return null;
    if (
      body.bodyByteLength === pin.bodyByteLength &&
      body.bodySha256 === pin.bodySha256 &&
      pin.allowedOps.includes(op)
    ) {
      return pin;
    }
    return null;
  };

  const rootSpecs = requiredExports.map((expName) => {
    const exp = mod.exportsMap.get(expName);
    return { label: expName, rootIdx: exp && exp.kind === 0 ? exp.index : null, isExport: true };
  });
  if (mod.startFuncIdx !== null) {
    rootSpecs.push({ label: "<start>", rootIdx: mod.startFuncIdx, isExport: false });
  }

  for (const rootSpec of rootSpecs) {
    if (rootSpec.rootIdx === null || rootSpec.rootIdx < 0 || rootSpec.rootIdx >= mod.funcBodies.length) {
      unresolvedEdges.push({ from: `<root:${rootSpec.label}>`, to: String(rootSpec.rootIdx), kind: "missing_root" });
      continue;
    }
    const visited = new Set();
    const stack = [rootSpec.rootIdx];
    let indirectCallsSeen = 0;
    let memFillCount = 0;
    let memGrowCount = 0;

    while (stack.length > 0) {
      const fIdx = stack.pop();
      if (visited.has(fIdx)) continue;
      if (fIdx < 0 || fIdx >= mod.funcBodies.length) {
        unresolvedEdges.push({ from: `<root:${rootSpec.label}>`, to: `func#${fIdx}`, kind: "direct_call_oob" });
        continue;
      }
      visited.add(fIdx);
      const body = mod.funcBodies[fIdx];
      const fnLabel = idxToName(fIdx);

      for (const ue of body.unsupportedEdges) {
        unresolvedEdges.push({ from: fnLabel, to: ue.detail, kind: ue.kind });
      }
      if (body.memoryFillCount > 0) {
        memFillCount += body.memoryFillCount;
        if (rootSpec.label === "ws_clear") wsClearMemoryFillReachable = true;
      }
      if (body.memoryGrowCount > 0) {
        memGrowCount += body.memoryGrowCount;
        // R1-13: Strictly binary-only exemption by exact (funcIdx, bodyByteLength, bodySha256);
        // ZERO reliance on WAT function names!
        const tlsfPin = matchesPinnedTlsfExemption(fIdx, body);
        if (tlsfPin) {
          tlsfMemoryGrowSites.add(`func#${fIdx}:${tlsfPin.role}:${body.bodySha256.slice(0, 16)}`);
          binaryExemptionBindings.set(`memory_grow:${fIdx}`, {
            kind: "tlsf_memory_grow",
            funcIdx: fIdx,
            role: tlsfPin.role,
            bodyByteLength: body.bodyByteLength,
            bodySha256: body.bodySha256,
          });
        } else {
          nonTlsfMemoryGrowSites.add(`func#${fIdx}:${fnLabel}:${body.bodySha256.slice(0, 16)}`);
        }
      }
      for (const op of body.i64DivRemOps) {
        i64DivRemSites.add(`func#${fIdx}:${fnLabel}:${op}`);
      }
      for (const op of body.i32DivRemOps) {
        // R1-13: Strictly binary-only exemption by exact (funcIdx, bodyByteLength, bodySha256, op);
        // ZERO reliance on WAT function names!
        const fmtPin = matchesPinnedFormatDivExemption(fIdx, body, op);
        if (fmtPin) {
          builtinFormatDivRemSites.add(`func#${fIdx}:${fmtPin.role}:${op}:${body.bodySha256.slice(0, 16)}`);
          binaryExemptionBindings.set(`i32_div_rem:${fIdx}`, {
            kind: "builtin_format_i32_div_rem",
            funcIdx: fIdx,
            role: fmtPin.role,
            bodyByteLength: body.bodyByteLength,
            bodySha256: body.bodySha256,
            allowedOps: [...fmtPin.allowedOps],
          });
        } else {
          cryptoDivRemSites.add(`func#${fIdx}:${fnLabel}:${op}:${body.bodySha256.slice(0, 16)}`);
        }
      }
      for (const callee of body.directCalls) {
        if (callee < 0 || callee >= mod.funcBodies.length) {
          unresolvedEdges.push({ from: fnLabel, to: `func#${callee}`, kind: "direct_call_oob" });
        } else if (!visited.has(callee)) {
          stack.push(callee);
        }
      }
      for (const ic of body.indirectCalls) {
        indirectCallsSeen += 1;
        if (ic.tableIdx !== 0 || mod.elemFuncIndices.length === 0) {
          unresolvedEdges.push({
            from: fnLabel,
            to: `table=${ic.tableIdx}:type=${ic.typeIdx}`,
            kind: "call_indirect_unknown_table",
          });
          continue;
        }
        const expectedSig = mod.types[ic.typeIdx];
        const sigKey = (t) => (t ? `${t.params.join(",")}->${t.results.join(",")}` : "");
        const expectedKey = sigKey(expectedSig);
        const matchingTargets = expectedKey
          ? mod.elemFuncIndices.filter(
              (tIdx) => sigKey(mod.types[mod.funcTypeIndices[tIdx]]) === expectedKey
            )
          : [];
        if (matchingTargets.length === 0) {
          unresolvedEdges.push({
            from: fnLabel,
            to: `type=${ic.typeIdx}`,
            kind: "call_indirect_no_matching_elem",
          });
        } else {
          for (const tIdx of matchingTargets) {
            if (!visited.has(tIdx)) stack.push(tIdx);
          }
        }
      }
    }

    if (rootSpec.isExport) {
      perExport[rootSpec.label] = {
        rootFunction: idxToName(rootSpec.rootIdx),
        rootFuncIndex: rootSpec.rootIdx,
        reachableFunctions: visited.size,
        indirectCallSites: indirectCallsSeen,
        memoryFillSites: memFillCount,
        memoryGrowSites: memGrowCount,
      };
    }
  }

  if (unresolvedEdges.length > 0) reasons.push("unresolved_call_graph_edges");
  if (!wsClearMemoryFillReachable) reasons.push("ws_clear_missing_memory_fill");
  if (i64DivRemSites.size > 0) reasons.push("reachable_i64_div_rem_forbidden");
  if (cryptoDivRemSites.size > 0) reasons.push("reachable_crypto_i32_div_rem_forbidden");
  if (nonTlsfMemoryGrowSites.size > 0) reasons.push("reachable_non_tlsf_memory_grow_forbidden");

  return {
    verified: reasons.length === 0,
    graphComplete: unresolvedEdges.length === 0,
    binaryDerived: true,
    binaryOnlyExemptions: true,
    binaryToWatVerified,
    reasons,
    totalFunctions: mod.funcBodies.length,
    elemTableEntriesCount: mod.elemFuncIndices.length,
    startFuncIndex: mod.startFuncIdx,
    unresolvedEdges,
    fixedMemoryImport64PagesUnshared: fixedMemoryOk,
    wsClearMemoryFillReachable,
    i64DivRemSites: [...i64DivRemSites].sort(),
    cryptoDivRemSites: [...cryptoDivRemSites].sort(),
    builtinFormattingDivRemSites: [...builtinFormatDivRemSites].sort(),
    nonTlsfMemoryGrowSites: [...nonTlsfMemoryGrowSites].sort(),
    tlsfMemoryGrowSites: [...tlsfMemoryGrowSites].sort(),
    binaryExemptionBindings: [...binaryExemptionBindings.values()].sort((a, b) => a.funcIdx - b.funcIdx),
    perExport,
  };
}

// Backwards-compatible helper: requires binary Wasm when passed, or delegates cleanly.
export function analyzeWatCallGraphReachability(
  watText,
  requiredExports = REQUIRED_EXPORTS,
  wasmBytes = null
) {
  if (wasmBytes instanceof Uint8Array) {
    return analyzeWasmBinaryReachability(wasmBytes, watText, requiredExports);
  }
  const shippedBytes = fs.existsSync(SOURCE_WASM) ? new Uint8Array(fs.readFileSync(SOURCE_WASM)) : null;
  if (!shippedBytes) {
    return {
      verified: false,
      graphComplete: false,
      binaryDerived: true,
      binaryToWatVerified: false,
      reasons: ["missing_wasm_bytes"],
      unresolvedEdges: [],
    };
  }
  return analyzeWasmBinaryReachability(shippedBytes, watText, requiredExports);
}

// Inert negative-control fixture builder (`R1-13`): constructs a minimal valid Wasm module
// containing an unknown/unsupported edge (`call_indirect` with empty table, or `table.set`),
// OR an unpinned `i32.div_u` / `memory.grow` paired with deceptive WAT names (`$_M0FPB12hex__count32`
// / `$tlsf/growMemory`) proving exemptions NEVER trust WAT function names!
export function assembleUnknownEdgeControlWasm({ mode = "empty_call_indirect" } = {}) {
  const I32 = 0x7f;
  const types = [[0x60, 0x00, 0x01, I32]];
  const imports = [
    [...encodeStr("env"), ...encodeStr("memory"), 0x02, 0x01, ...encodeUleb(64), ...encodeUleb(64)],
  ];
  const tables = [[0x70, 0x01, ...encodeUleb(1), ...encodeUleb(1)]];
  if (mode === "fake_wat_i32_div" || mode === "fake_wat_memory_grow") {
    const fClear = encodeFuncBody([], [
      ...i32Const(4096), ...i32Const(0), ...i32Const(8192), 0xfc, 0x0b, 0x00,
      0x10, 0x01, // call func#1
    ]);
    const fTarget =
      mode === "fake_wat_i32_div"
        ? encodeFuncBody([], [...i32Const(10), ...i32Const(3), 0x6e]) // i32.div_u
        : encodeFuncBody([], [...i32Const(0), 0x40, 0x00]); // memory.grow 0
    return new Uint8Array([
      0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00,
      ...encodeSection(1, encodeVec(types)),
      ...encodeSection(2, encodeVec(imports)),
      ...encodeSection(3, encodeVec([encodeUleb(0), encodeUleb(0)])),
      ...encodeSection(7, encodeVec([[...encodeStr("ws_clear"), 0x00, 0x00]])),
      ...encodeSection(10, encodeVec([fClear, fTarget])),
    ]);
  }
  const body =
    mode === "table_set"
      ? encodeFuncBody([], [...i32Const(0), 0xd0, 0x70, 0x26, 0x00, ...i32Const(0)])
      : encodeFuncBody([], [...i32Const(0), 0x11, 0x00, 0x00]); // call_indirect type 0 table 0 (no elem!)
  return new Uint8Array([
    0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00,
    ...encodeSection(1, encodeVec(types)),
    ...encodeSection(2, encodeVec(imports)),
    ...encodeSection(3, encodeVec([encodeUleb(0)])),
    ...encodeSection(4, encodeVec(tables)),
    ...encodeSection(7, encodeVec([[...encodeStr("ws_clear"), 0x00, 0x00]])),
    ...encodeSection(10, encodeVec([body])),
  ]);
}

export function buildDeceptiveWatForFakeControl(mode) {
  if (mode === "fake_wat_i32_div") {
    return `(module
(func $ws_clear (export "ws_clear") (result i32)
  i32.const 4096
  i32.const 0
  i32.const 8192
  memory.fill
  call $_M0FPB12hex__count32)
(func $_M0FPB12hex__count32 (result i32)
  i32.const 10
  i32.const 3
  i32.div_u)
)`;
  }
  return `(module
(func $ws_clear (export "ws_clear") (result i32)
  i32.const 4096
  i32.const 0
  i32.const 8192
  memory.fill
  call $tlsf/growMemory)
(func $tlsf/growMemory (result i32)
  i32.const 0
  memory.grow)
)`;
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

  // Binary-derived reachability + exact 1-to-1 binary-to-WAT correspondence (`R1-13`)
  const watReachability = analyzeWasmBinaryReachability(wasmBytes, watText, REQUIRED_EXPORTS);
  if (!watReachability.verified || !watReachability.binaryToWatVerified) {
    console.error(
      `ERROR: Binary Wasm call-graph reachability / WAT correspondence FAILED: ${JSON.stringify(watReachability.reasons)} unresolved=${JSON.stringify(watReachability.unresolvedEdges)}`
    );
    process.exit(1);
  }

  // Built-in negative controls (`R1-13`): crossed-artifact mismatch, deceptive WAT naming
  // on unpinned binary functions, and unknown indirect/table edges MUST fail closed!
  const crossedCheck = analyzeWasmBinaryReachability(mutantBytes, watText, REQUIRED_EXPORTS);
  if (crossedCheck.verified || !crossedCheck.reasons.includes("wasm_wat_correspondence_mismatch")) {
    console.error("ERROR: Crossed-artifact negative control did not fail closed!");
    process.exit(1);
  }
  const fakeDivCheck = analyzeWasmBinaryReachability(
    assembleUnknownEdgeControlWasm({ mode: "fake_wat_i32_div" }),
    buildDeceptiveWatForFakeControl("fake_wat_i32_div"),
    ["ws_clear"]
  );
  if (
    fakeDivCheck.verified ||
    !fakeDivCheck.reasons.includes("reachable_crypto_i32_div_rem_forbidden") ||
    fakeDivCheck.builtinFormattingDivRemSites.length !== 0
  ) {
    console.error("ERROR: Deceptive WAT i32.div_u name exemption control did not fail closed!");
    process.exit(1);
  }
  const fakeGrowCheck = analyzeWasmBinaryReachability(
    assembleUnknownEdgeControlWasm({ mode: "fake_wat_memory_grow" }),
    buildDeceptiveWatForFakeControl("fake_wat_memory_grow"),
    ["ws_clear"]
  );
  if (
    fakeGrowCheck.verified ||
    !fakeGrowCheck.reasons.includes("reachable_non_tlsf_memory_grow_forbidden") ||
    fakeGrowCheck.tlsfMemoryGrowSites.length !== 0
  ) {
    console.error("ERROR: Deceptive WAT memory.grow name exemption control did not fail closed!");
    process.exit(1);
  }
  const unknownIndirect = analyzeWasmBinaryReachability(
    assembleUnknownEdgeControlWasm({ mode: "empty_call_indirect" }),
    null,
    ["ws_clear"]
  );
  if (unknownIndirect.verified || unknownIndirect.graphComplete) {
    console.error("ERROR: Unknown call_indirect negative control did not fail closed!");
    process.exit(1);
  }
  const unknownTableMut = analyzeWasmBinaryReachability(
    assembleUnknownEdgeControlWasm({ mode: "table_set" }),
    null,
    ["ws_clear"]
  );
  if (unknownTableMut.verified || unknownTableMut.graphComplete) {
    console.error("ERROR: Unknown table.set negative control did not fail closed!");
    process.exit(1);
  }

  const wasmSha256 = crypto.createHash("sha256").update(wasmBytes).digest("hex");
  const mutantSha256 = crypto.createHash("sha256").update(mutantBytes).digest("hex");

  if (checkOnly) {
    if (
      !fs.existsSync(MANIFEST_PATH) ||
      !fs.existsSync(TARGET_WASM) ||
      !fs.existsSync(BYTES_MODULE_PATH) ||
      !fs.existsSync(WORKER_PIN_MODULE_PATH) ||
      !fs.existsSync(TEST_MUTANT_MODULE_PATH)
    ) {
      console.error("ERROR: dist Wasm artifacts, manifest, worker bundle pin, or test mutant module missing. Run sync_wasm.mjs.");
      process.exit(1);
    }
    const workerClosureCheck = verifyWorkerClosureCompleteness(WORKER_CLOSURE_ASSETS, PKG_ROOT, {
      verifyCanonicalPin: true,
    });
    if (!workerClosureCheck.complete) {
      console.error(`ERROR: Worker asset closure check FAILED: ${JSON.stringify(workerClosureCheck)}`);
      process.exit(1);
    }
    const workerClosureSha256 = computeWorkerAssetBundleSha256();
    const manifest = JSON.parse(fs.readFileSync(MANIFEST_PATH, "utf8"));
    const existingSha = crypto.createHash("sha256").update(fs.readFileSync(TARGET_WASM)).digest("hex");
    const bytesModuleText = fs.readFileSync(BYTES_MODULE_PATH, "utf8");
    const pinModuleBytes = fs.readFileSync(WORKER_PIN_MODULE_PATH);
    if (/OMITTED_WIPE_MUTANT|decodeOmittedWipeMutantWasmBytes/.test(bytesModuleText)) {
      console.error("ERROR: Production dist/wasm_bytes.mjs MUST NOT contain omitted-wipe mutant bytes!");
      process.exit(1);
    }
    if (!bytesModuleText.includes(wasmSha256)) {
      console.error("ERROR: dist/wasm_bytes.mjs SHA-256 drift detected!");
      process.exit(1);
    }
    // R1-12: Enforce EXACT canonical full-file bytes SHA-256 on dist/worker_bundle_pin.mjs!
    const pinCheck = verifyCanonicalWorkerBundlePinBytes(pinModuleBytes, workerClosureSha256, wasmSha256);
    if (!pinCheck.ok) {
      console.error(
        `ERROR: dist/worker_bundle_pin.mjs exact canonical digest mismatch (expected=${pinCheck.expectedSha256}, actual=${pinCheck.actualSha256})!`
      );
      process.exit(1);
    }
    // Built-in negative control (`R1-12`): 1-byte mutation of pin module MUST fail verification!
    const mutatedPin = Buffer.from(pinModuleBytes);
    mutatedPin[mutatedPin.length - 1] ^= 0x01;
    if (verifyCanonicalWorkerBundlePinBytes(mutatedPin, workerClosureSha256, wasmSha256).ok) {
      console.error("ERROR: R1-12 1-byte pin mutation negative control did not fail closed!");
      process.exit(1);
    }
    if (
      manifest.artifactKind !== "moonbit_production_wasm" ||
      manifest.wasmSha256 !== wasmSha256 ||
      existingSha !== wasmSha256 ||
      manifest.watSha256 !== watSha256 ||
      manifest.watReachability?.verified !== true ||
      manifest.watReachability?.graphComplete !== true ||
      manifest.watReachability?.binaryDerived !== true ||
      manifest.watReachability?.binaryOnlyExemptions !== true ||
      manifest.watReachability?.binaryToWatVerified !== true ||
      manifest.workerClosure?.bundleSha256 !== workerClosureSha256 ||
      manifest.workerClosure?.bundlePinSha256 !== pinCheck.expectedSha256 ||
      manifest.workerClosure?.assetCount !== WORKER_CLOSURE_ASSETS.length
    ) {
      console.error("ERROR: Wasm manifest, binary reachability, or worker closure SHA-256 drift detected!");
      process.exit(1);
    }
    console.log(
      `OK: pinned Wasm, binary-only exemptions & reachability (${watReachability.totalFunctions} funcs, binaryToWat=true, 0 crypto div/rem, 0 unresolved edges, crossed/deceptive-WAT/unknown-edge/pin-mutation controls passed), and 13-file worker closure (${workerClosureSha256.slice(0, 16)}, pin=${pinCheck.expectedSha256.slice(0, 16)}) match!`
    );
    return;
  }

  // 1. Write binary Wasm & inline base64 module FIRST (both belong to WORKER_CLOSURE_ASSETS)
  fs.writeFileSync(TARGET_WASM, wasmBytes);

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

  // 2. Compute live 13-file worker closure SHA-256 and emit canonical leaf attestation pin dist/worker_bundle_pin.mjs (`R1-12`)
  const workerClosureSha256 = computeWorkerAssetBundleSha256();
  const pinModuleSrc = formatCanonicalWorkerBundlePinModule(workerClosureSha256, wasmSha256);
  fs.writeFileSync(WORKER_PIN_MODULE_PATH, pinModuleSrc, "utf8");
  const pinCheck = verifyCanonicalWorkerBundlePinBytes(
    fs.readFileSync(WORKER_PIN_MODULE_PATH),
    workerClosureSha256,
    wasmSha256
  );
  if (!pinCheck.ok) {
    console.error("ERROR: Newly emitted dist/worker_bundle_pin.mjs failed canonical self-verification!");
    process.exit(1);
  }

  // 3. Verify complete ES-module dependency graph + exact canonical pin digest over WORKER_CLOSURE_ASSETS + leaf pin
  const workerClosureCheck = verifyWorkerClosureCompleteness(WORKER_CLOSURE_ASSETS, PKG_ROOT, {
    verifyCanonicalPin: true,
  });
  if (!workerClosureCheck.complete) {
    console.error(`ERROR: Worker asset closure check FAILED: ${JSON.stringify(workerClosureCheck)}`);
    process.exit(1);
  }

  // 4. Write pinned manifest & test-only mutant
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
      bundlePinAsset: WORKER_BUNDLE_PIN_ASSET,
      bundlePinSha256: pinCheck.expectedSha256,
      bundlePinByteLength: pinCheck.expectedByteLength,
      bundleSha256: workerClosureSha256,
      bundleTag: workerClosureSha256,
      checkedEdgesCount: workerClosureCheck.checkedEdgesCount,
      complete: workerClosureCheck.complete,
    },
  };
  fs.writeFileSync(MANIFEST_PATH, JSON.stringify(manifest, null, 2) + "\n", "utf8");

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
    `Synced Wasm (${artifactKind}, ${wasmBytes.byteLength} B, sha256=${wasmSha256}, binaryReachability=verified[${watReachability.totalFunctions} funcs, binaryToWat=true], workerClosure=${workerClosureSha256})`
  );
}

if (process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href) {
  main().catch((err) => {
    console.error(err);
    process.exit(1);
  });
}
