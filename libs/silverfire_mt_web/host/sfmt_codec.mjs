// Pure ESM SFMT v1 binary codec & dual-backend MoonBit kernel loader (`wasm-gc` + `js`).
// Works in both Node.js and Browsers with ZERO SharedArrayBuffer and ZERO external dependencies.

export const SFMT_MAGIC = 0x53464d54;
export const SFMT_VERSION = 1;
export const SFMT_HEADER_BYTES = 32;
export const SFMT_READY_PAYLOAD_BYTES = 72;
export const MAX_FRAME_BYTES = 4 * 1024 * 1024;
export const SFMR_RECEIPT_MAGIC = 0x53464d52;

export const MIN_WORKERS = 1;
export const MAX_WORKERS = 32;
export const DEFAULT_CHUNK_SIZE = 16;
export const MIN_CHUNK_SIZE = 1;
export const MAX_CHUNK_SIZE = 256;
export const DEFAULT_DEADLINE_MS = 30_000;

export const MtOpKind = Object.freeze({
  Sha256: 1,
  Ed25519Verify: 2,
  EcdsaSecp256k1Cip49: 3,
  EcdsaSecp256k1Der: 4,
  EcdsaP256Der: 5,
  ConwayUtxoPrecheck: 6,
});

export const MtMsgType = Object.freeze({
  Ready: 1,
  ChunkReq: 2,
  ChunkResp: 3,
  Shutdown: 4,
  Error: 5,
});

const VALID_OPS = new Set(Object.values(MtOpKind));
const VALID_MSG_TYPES = new Set(Object.values(MtMsgType));
const UTF8_DECODER = new TextDecoder("utf-8", { fatal: true });
const UTF8_ENCODER = new TextEncoder();

export class MtBatchError extends Error {
  constructor(kind, message, details = null) {
    super(message);
    this.name = "MtBatchError";
    this.kind = kind;
    this.details = details;
  }
}

export function bytesToHex(bytes) {
  let out = "";
  for (let i = 0; i < bytes.length; i++) {
    out += bytes[i].toString(16).padStart(2, "0");
  }
  return out;
}

export function bytesEqual(a, b) {
  if (!(a instanceof Uint8Array) || !(b instanceof Uint8Array)) return false;
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff === 0;
}

export function asUint8Array(input) {
  if (input instanceof Uint8Array) return input;
  if (input instanceof ArrayBuffer) return new Uint8Array(input);
  if (ArrayBuffer.isView(input)) {
    return new Uint8Array(input.buffer, input.byteOffset, input.byteLength);
  }
  throw new MtBatchError("InvalidConfig", "expected Uint8Array or ArrayBuffer");
}

const MAX_U64 = (1n << 64n) - 1n;
const MAX_U32 = 0xffffffff;
const MAX_INT31 = 0x7fffffff;

function requireValidEpoch(epoch, ctx) {
  if (typeof epoch === "bigint") {
    if (epoch < 0n || epoch > MAX_U64) {
      throw new MtBatchError("ProtocolError", `${ctx}: epoch out of u64 range [0, 2^64-1]: ${epoch}`);
    }
    return epoch;
  }
  if (typeof epoch === "number") {
    if (!Number.isSafeInteger(epoch) || epoch < 0) {
      throw new MtBatchError(
        "ProtocolError",
        `${ctx}: epoch must be a u64 BigInt or non-negative safe integer, got ${String(epoch)}`,
      );
    }
    return BigInt(epoch);
  }
  throw new MtBatchError(
    "ProtocolError",
    `${ctx}: epoch must be a u64 BigInt or non-negative safe integer, got ${typeof epoch}`,
  );
}

function requireSafeIntRange(value, min, max, name, ctx) {
  if (typeof value !== "number" || !Number.isSafeInteger(value) || value < min || value > max) {
    throw new MtBatchError(
      "ProtocolError",
      `${ctx}: ${name} must be a safe integer in [${min}, ${max}], got ${String(value)}`,
    );
  }
  return value;
}

function writeHeader(view, msgType, epoch, opKind, startSlot, itemCount, payloadLen) {
  const safeEpoch = requireValidEpoch(epoch, "writeHeader");
  const safeMsgType = requireSafeIntRange(msgType, 1, 5, "msgType", "writeHeader");
  const safeOpKind = requireSafeIntRange(opKind, 0, MAX_U32, "opKind", "writeHeader");
  const safeStartSlot = requireSafeIntRange(startSlot, 0, MAX_INT31, "startSlot", "writeHeader");
  const safeItemCount = requireSafeIntRange(itemCount, 0, MAX_INT31, "itemCount", "writeHeader");
  const safePayloadLen = requireSafeIntRange(payloadLen, 0, MAX_FRAME_BYTES, "payloadLen", "writeHeader");
  view.setUint32(0, SFMT_MAGIC, true);
  view.setUint16(4, SFMT_VERSION, true);
  view.setUint16(6, safeMsgType, true);
  view.setBigUint64(8, safeEpoch, true);
  view.setUint32(16, safeOpKind >>> 0, true);
  view.setUint32(20, safeStartSlot >>> 0, true);
  view.setUint32(24, safeItemCount >>> 0, true);
  view.setUint32(28, safePayloadLen >>> 0, true);
}

export function encodeHeader({ msgType, epoch, opKind = 0, startSlot = 0, itemCount = 0, payloadLen = 0 } = {}) {
  const safeMsgType = requireSafeIntRange(msgType, 1, 5, "msgType", "encodeHeader");
  if (!VALID_MSG_TYPES.has(safeMsgType)) {
    throw new MtBatchError("ProtocolError", `unknown SFMT msg_type on encode: ${safeMsgType}`);
  }
  const safeEpoch = requireValidEpoch(epoch, "encodeHeader");
  const safeOpKind = requireSafeIntRange(opKind, 0, MAX_U32, "opKind", "encodeHeader");
  if ((safeMsgType === MtMsgType.ChunkReq || safeMsgType === MtMsgType.ChunkResp) && !VALID_OPS.has(safeOpKind)) {
    throw new MtBatchError("ProtocolError", `unknown SFMT op_kind on encode: ${safeOpKind}`);
  }
  const safeStartSlot = requireSafeIntRange(startSlot, 0, MAX_INT31, "startSlot", "encodeHeader");
  const safeItemCount = requireSafeIntRange(itemCount, 0, MAX_INT31, "itemCount", "encodeHeader");
  const safePayloadLen = requireSafeIntRange(payloadLen, 0, MAX_FRAME_BYTES, "payloadLen", "encodeHeader");
  const buf = new ArrayBuffer(SFMT_HEADER_BYTES);
  const view = new DataView(buf);
  writeHeader(view, safeMsgType, safeEpoch, safeOpKind, safeStartSlot, safeItemCount, safePayloadLen);
  return new Uint8Array(buf);
}

export function decodeHeader(rawBytes) {
  const u8 = asUint8Array(rawBytes);
  if (u8.byteLength < SFMT_HEADER_BYTES) {
    throw new MtBatchError(
      "ProtocolError",
      `truncated SFMT header: ${u8.byteLength} bytes`,
    );
  }
  const view = new DataView(u8.buffer, u8.byteOffset, u8.byteLength);
  const magic = view.getUint32(0, true);
  if (magic !== SFMT_MAGIC) {
    throw new MtBatchError("ProtocolError", `invalid SFMT magic: 0x${magic.toString(16)}`);
  }
  const version = view.getUint16(4, true);
  if (version !== SFMT_VERSION) {
    throw new MtBatchError("ProtocolError", `unsupported SFMT version: ${version}`);
  }
  const msgType = view.getUint16(6, true);
  if (!VALID_MSG_TYPES.has(msgType)) {
    throw new MtBatchError("ProtocolError", `unknown SFMT msg_type: ${msgType}`);
  }
  const epoch = view.getBigUint64(8, true);
  const opKind = view.getUint32(16, true);
  if ((msgType === MtMsgType.ChunkReq || msgType === MtMsgType.ChunkResp) && !VALID_OPS.has(opKind)) {
    throw new MtBatchError("ProtocolError", `unknown SFMT op_kind: ${opKind}`);
  }
  const startSlot = view.getUint32(20, true);
  if (startSlot > 0x7fffffff) {
    throw new MtBatchError("ProtocolError", `SFMT start_slot exceeds Int31 bound: ${startSlot}`);
  }
  const itemCount = view.getUint32(24, true);
  if (itemCount > 0x7fffffff) {
    throw new MtBatchError("ProtocolError", `SFMT item_count exceeds Int31 bound: ${itemCount}`);
  }
  const payloadLen = view.getUint32(28, true);
  if (payloadLen > MAX_FRAME_BYTES) {
    throw new MtBatchError("ProtocolError", `SFMT payload_len exceeds MAX_FRAME_BYTES: ${payloadLen}`);
  }
  return { magic, version, msgType, epoch, opKind, startSlot, itemCount, payloadLen };
}

export function encodeVerifyTripleItem(pubkey, msgOrDigest, signature) {
  const pk = asUint8Array(pubkey);
  const msg = asUint8Array(msgOrDigest);
  const sig = asUint8Array(signature);
  const buf = new ArrayBuffer(12 + pk.byteLength + msg.byteLength + sig.byteLength);
  const out = new Uint8Array(buf);
  const view = new DataView(buf);
  let pos = 0;
  view.setUint32(pos, pk.byteLength >>> 0, true);
  pos += 4;
  out.set(pk, pos);
  pos += pk.byteLength;
  view.setUint32(pos, msg.byteLength >>> 0, true);
  pos += 4;
  out.set(msg, pos);
  pos += msg.byteLength;
  view.setUint32(pos, sig.byteLength >>> 0, true);
  pos += 4;
  out.set(sig, pos);
  return out;
}

export function decodeVerifyTripleItem(rawBytes) {
  const u8 = asUint8Array(rawBytes);
  const total = u8.byteLength;
  const view = new DataView(u8.buffer, u8.byteOffset, u8.byteLength);
  let pos = 0;
  if (total - pos < 4) {
    throw new MtBatchError("ProtocolError", "truncated verify item pk_len");
  }
  const l0 = view.getUint32(pos, true);
  pos += 4;
  if (l0 > total - pos) {
    throw new MtBatchError("ProtocolError", "truncated verify item pk");
  }
  const pubkey = u8.subarray(pos, pos + l0);
  pos += l0;
  if (total - pos < 4) {
    throw new MtBatchError("ProtocolError", "truncated verify item msg_len");
  }
  const l1 = view.getUint32(pos, true);
  pos += 4;
  if (l1 > total - pos) {
    throw new MtBatchError("ProtocolError", "truncated verify item msg");
  }
  const msgOrDigest = u8.subarray(pos, pos + l1);
  pos += l1;
  if (total - pos < 4) {
    throw new MtBatchError("ProtocolError", "truncated verify item sig_len");
  }
  const l2 = view.getUint32(pos, true);
  pos += 4;
  if (l2 > total - pos) {
    throw new MtBatchError("ProtocolError", "truncated verify item sig");
  }
  const signature = u8.subarray(pos, pos + l2);
  pos += l2;
  if (pos !== total) {
    throw new MtBatchError("ProtocolError", "trailing bytes in verify triple item");
  }
  return { pubkey, msgOrDigest, signature };
}

export function decodeReadyFrame(rawBytes) {
  const u8 = asUint8Array(rawBytes);
  const hdr = decodeHeader(u8);
  if (hdr.msgType !== MtMsgType.Ready) {
    throw new MtBatchError("ProtocolError", "expected SFMT READY frame");
  }
  if (
    hdr.payloadLen !== SFMT_READY_PAYLOAD_BYTES ||
    u8.byteLength !== SFMT_HEADER_BYTES + SFMT_READY_PAYLOAD_BYTES ||
    hdr.itemCount !== 0 ||
    hdr.startSlot !== 0
  ) {
    throw new MtBatchError("ProtocolError", "malformed SFMT READY frame");
  }
  const view = new DataView(u8.buffer, u8.byteOffset, u8.byteLength);
  const workerId = view.getUint32(SFMT_HEADER_BYTES, true);
  const pid = view.getUint32(SFMT_HEADER_BYTES + 4, true);
  const buildDigest = u8.slice(SFMT_HEADER_BYTES + 8, SFMT_HEADER_BYTES + 40);
  const tableDigest = u8.slice(SFMT_HEADER_BYTES + 40, SFMT_HEADER_BYTES + 72);
  return { epoch: hdr.epoch, workerId, pid, buildDigest, tableDigest };
}

export function encodeChunkRequestFrame(epoch, opKind, startSlot, items) {
  if (!VALID_OPS.has(opKind)) {
    throw new MtBatchError("InvalidConfig", `unknown opKind: ${opKind}`);
  }
  const count = items.length;
  if (count < 1 || count > MAX_CHUNK_SIZE) {
    throw new MtBatchError("ProtocolError", `CHUNK_REQ item_count outside [1, 256]: ${count}`);
  }
  let payloadLen = 0;
  for (let i = 0; i < count; i++) {
    const it = items[i];
    if (!(it instanceof Uint8Array)) {
      throw new MtBatchError("InvalidConfig", `item ${startSlot + i} must be Uint8Array`);
    }
    payloadLen += 4 + it.byteLength;
    if (payloadLen > MAX_FRAME_BYTES) {
      throw new MtBatchError("ProtocolError", "CHUNK_REQ payload exceeds 4 MiB MAX_FRAME_BYTES");
    }
  }
  const buf = new ArrayBuffer(SFMT_HEADER_BYTES + payloadLen);
  const out = new Uint8Array(buf);
  const view = new DataView(buf);
  writeHeader(view, MtMsgType.ChunkReq, epoch, opKind, startSlot, count, payloadLen);
  let pos = SFMT_HEADER_BYTES;
  for (let i = 0; i < count; i++) {
    const it = items[i];
    view.setUint32(pos, it.byteLength >>> 0, true);
    pos += 4;
    out.set(it, pos);
    pos += it.byteLength;
  }
  return out;
}

export function decodeChunkRequestFrame(rawBytes) {
  const u8 = asUint8Array(rawBytes);
  const hdr = decodeHeader(u8);
  if (hdr.msgType !== MtMsgType.ChunkReq) {
    throw new MtBatchError("ProtocolError", "expected SFMT CHUNK_REQ frame");
  }
  if (u8.byteLength !== SFMT_HEADER_BYTES + hdr.payloadLen) {
    throw new MtBatchError("ProtocolError", "CHUNK_REQ exact length mismatch");
  }
  if (!VALID_OPS.has(hdr.opKind)) {
    throw new MtBatchError("ProtocolError", `unknown opKind in CHUNK_REQ: ${hdr.opKind}`);
  }
  if (hdr.itemCount < 1 || hdr.itemCount > MAX_CHUNK_SIZE) {
    throw new MtBatchError("ProtocolError", `invalid CHUNK_REQ item_count: ${hdr.itemCount}`);
  }
  const view = new DataView(u8.buffer, u8.byteOffset, u8.byteLength);
  const items = new Array(hdr.itemCount);
  let pos = SFMT_HEADER_BYTES;
  for (let i = 0; i < hdr.itemCount; i++) {
    if (pos + 4 > u8.byteLength) {
      throw new MtBatchError("ProtocolError", "truncated item length in CHUNK_REQ");
    }
    const len = view.getUint32(pos, true);
    pos += 4;
    if (len > MAX_FRAME_BYTES || pos + len > u8.byteLength) {
      throw new MtBatchError("ProtocolError", "truncated item bytes in CHUNK_REQ");
    }
    items[i] = u8.slice(pos, pos + len);
    pos += len;
  }
  if (pos !== u8.byteLength) {
    throw new MtBatchError("ProtocolError", "trailing bytes in CHUNK_REQ");
  }
  return { epoch: hdr.epoch, opKind: hdr.opKind, startSlot: hdr.startSlot, items };
}

export function encodeChunkResponseFrame(epoch, opKind, startSlot, verdicts) {
  if (!VALID_OPS.has(opKind)) {
    throw new MtBatchError("InvalidConfig", `unknown opKind: ${opKind}`);
  }
  const count = verdicts.length;
  if (count < 1 || count > MAX_CHUNK_SIZE) {
    throw new MtBatchError("ProtocolError", `CHUNK_RESP item_count outside [1, 256]: ${count}`);
  }
  let payloadLen = 0;
  for (let i = 0; i < count; i++) {
    const v = verdicts[i];
    if (!Number.isInteger(v.code) || v.code < 0 || v.code > 255) {
      throw new MtBatchError("ProtocolError", `verdict code outside u8 [0, 255]: ${v.code}`);
    }
    const payload = asUint8Array(v.payload);
    payloadLen += 5 + payload.byteLength;
    if (payloadLen > MAX_FRAME_BYTES) {
      throw new MtBatchError("ProtocolError", "CHUNK_RESP exceeds 4 MiB MAX_FRAME_BYTES");
    }
  }
  const buf = new ArrayBuffer(SFMT_HEADER_BYTES + payloadLen);
  const out = new Uint8Array(buf);
  const view = new DataView(buf);
  writeHeader(view, MtMsgType.ChunkResp, epoch, opKind, startSlot, count, payloadLen);
  let pos = SFMT_HEADER_BYTES;
  for (let i = 0; i < count; i++) {
    const v = verdicts[i];
    const payload = asUint8Array(v.payload);
    out[pos++] = v.code & 0xff;
    view.setUint32(pos, payload.byteLength >>> 0, true);
    pos += 4;
    out.set(payload, pos);
    pos += payload.byteLength;
  }
  return out;
}

export function decodeErrorFrame(rawBytes) {
  const u8 = asUint8Array(rawBytes);
  const hdr = decodeHeader(u8);
  if (hdr.msgType !== MtMsgType.Error) {
    throw new MtBatchError("ProtocolError", "expected SFMT ERROR frame");
  }
  if (u8.byteLength !== SFMT_HEADER_BYTES + hdr.payloadLen || hdr.payloadLen < 12) {
    throw new MtBatchError("ProtocolError", "malformed SFMT ERROR frame");
  }
  const view = new DataView(u8.buffer, u8.byteOffset, u8.byteLength);
  const workerId = view.getUint32(SFMT_HEADER_BYTES, true);
  const errorCode = view.getUint32(SFMT_HEADER_BYTES + 4, true);
  const msgLen = view.getUint32(SFMT_HEADER_BYTES + 8, true);
  if (12 + msgLen !== hdr.payloadLen) {
    throw new MtBatchError("ProtocolError", "ERROR frame message length mismatch");
  }
  const message = UTF8_DECODER.decode(
    u8.subarray(SFMT_HEADER_BYTES + 12, SFMT_HEADER_BYTES + 12 + msgLen),
  );
  return {
    epoch: hdr.epoch,
    workerId,
    startSlot: hdr.startSlot,
    itemCount: hdr.itemCount,
    errorCode,
    message,
  };
}

export function encodeErrorFrame(epoch, workerId, startSlot, itemCount, errorCode, message) {
  const safeWorkerId = requireSafeIntRange(workerId, 0, MAX_U32, "workerId", "encodeErrorFrame");
  const safeErrorCode = requireSafeIntRange(errorCode, 0, MAX_U32, "errorCode", "encodeErrorFrame");
  const msgBytes = UTF8_ENCODER.encode(String(message ?? ""));
  const payloadLen = 12 + msgBytes.byteLength;
  const buf = new ArrayBuffer(SFMT_HEADER_BYTES + payloadLen);
  const out = new Uint8Array(buf);
  const view = new DataView(buf);
  writeHeader(view, MtMsgType.Error, epoch, 0, startSlot, itemCount, payloadLen);
  view.setUint32(SFMT_HEADER_BYTES, safeWorkerId >>> 0, true);
  view.setUint32(SFMT_HEADER_BYTES + 4, safeErrorCode >>> 0, true);
  view.setUint32(SFMT_HEADER_BYTES + 8, msgBytes.byteLength >>> 0, true);
  out.set(msgBytes, SFMT_HEADER_BYTES + 12);
  return out;
}

export function encodeMergeBundle(epoch, opKind, totalItems, workersUsed, chunkSize, frames) {
  const safeEpoch = requireValidEpoch(epoch, "encodeMergeBundle");
  const safeOpKind = requireSafeIntRange(opKind, 1, 6, "opKind", "encodeMergeBundle");
  if (!VALID_OPS.has(safeOpKind)) {
    throw new MtBatchError("ProtocolError", `encodeMergeBundle: unknown opKind ${safeOpKind}`);
  }
  const safeTotalItems = requireSafeIntRange(totalItems, 0, MAX_INT31, "totalItems", "encodeMergeBundle");
  const safeWorkersUsed = requireSafeIntRange(workersUsed, MIN_WORKERS, MAX_WORKERS, "workersUsed", "encodeMergeBundle");
  const safeChunkSize = requireSafeIntRange(chunkSize, MIN_CHUNK_SIZE, MAX_CHUNK_SIZE, "chunkSize", "encodeMergeBundle");
  let totalBytes = 28;
  for (let i = 0; i < frames.length; i++) {
    totalBytes += 4 + frames[i].byteLength;
  }
  const buf = new ArrayBuffer(totalBytes);
  const out = new Uint8Array(buf);
  const view = new DataView(buf);
  view.setBigUint64(0, safeEpoch, true);
  view.setUint32(8, safeOpKind >>> 0, true);
  view.setUint32(12, safeTotalItems >>> 0, true);
  view.setUint32(16, safeWorkersUsed >>> 0, true);
  view.setUint32(20, safeChunkSize >>> 0, true);
  view.setUint32(24, frames.length >>> 0, true);
  let pos = 28;
  for (let i = 0; i < frames.length; i++) {
    const f = frames[i];
    view.setUint32(pos, f.byteLength >>> 0, true);
    pos += 4;
    out.set(f, pos);
    pos += f.byteLength;
  }
  return out;
}

export function decodeBatchReceipt(rawBytes) {
  const u8 = asUint8Array(rawBytes);
  if (u8.byteLength >= SFMT_HEADER_BYTES) {
    const view0 = new DataView(u8.buffer, u8.byteOffset, u8.byteLength);
    if (view0.getUint32(0, true) === SFMT_MAGIC) {
      const err = decodeErrorFrame(u8);
      throw new MtBatchError("ProtocolError", `MoonBit merge rejected batch: ${err.message}`, err);
    }
  }
  if (u8.byteLength < 60) {
    throw new MtBatchError("ProtocolError", `truncated SFMR receipt: ${u8.byteLength} bytes`);
  }
  const view = new DataView(u8.buffer, u8.byteOffset, u8.byteLength);
  if (view.getUint32(0, true) !== SFMR_RECEIPT_MAGIC) {
    throw new MtBatchError("ProtocolError", "invalid SFMR receipt magic");
  }
  const workersUsed = view.getUint32(4, true);
  const chunkSize = view.getUint32(8, true);
  const epoch = view.getBigUint64(12, true);
  const itemCount = view.getUint32(20, true);
  const firstErrorSlot = view.getInt32(24, true);
  const canonicalDigest = u8.slice(28, 60);
  const verdicts = new Array(itemCount);
  let pos = 60;
  for (let i = 0; i < itemCount; i++) {
    if (pos + 9 > u8.byteLength) {
      throw new MtBatchError("ProtocolError", "truncated verdict in SFMR receipt");
    }
    const slot = view.getUint32(pos, true);
    pos += 4;
    const code = u8[pos++];
    const plen = view.getUint32(pos, true);
    pos += 4;
    if (slot !== i || pos + plen > u8.byteLength) {
      throw new MtBatchError("ProtocolError", "corrupted verdict in SFMR receipt");
    }
    verdicts[i] = { slot, code, payload: u8.slice(pos, pos + plen) };
    pos += plen;
  }
  if (pos !== u8.byteLength) {
    throw new MtBatchError("ProtocolError", "trailing bytes in SFMR receipt");
  }
  return {
    workersUsed,
    chunkSize,
    epoch,
    itemCount,
    firstErrorSlot,
    canonicalDigest,
    canonicalDigestHex: bytesToHex(canonicalDigest),
    verdicts,
  };
}

export function defaultWasmUrl() {
  return new URL("../dist/sfmt_kernel.wasm", import.meta.url).href;
}

export function defaultJsModuleUrl() {
  return new URL("../dist/sfmt_kernel.mjs", import.meta.url).href;
}

function splitEpochU64(epoch) {
  const e = BigInt(epoch);
  const lo = Number(e & 0xffffffffn) | 0;
  const hi = Number((e >> 32n) & 0xffffffffn) | 0;
  return [lo, hi];
}

async function loadWasmBytes(wasmUrl) {
  const isNode =
    typeof process === "object" &&
    process !== null &&
    process.versions &&
    typeof process.versions.node === "string";
  if (isNode && (wasmUrl.startsWith("file://") || wasmUrl.startsWith("/"))) {
    const [{ readFile }, { fileURLToPath }] = await Promise.all([
      import("node:fs/promises"),
      import("node:url"),
    ]);
    const fsPath = wasmUrl.startsWith("file://") ? fileURLToPath(wasmUrl) : wasmUrl;
    const buf = await readFile(fsPath);
    return new Uint8Array(buf.buffer, buf.byteOffset, buf.byteLength);
  }
  const res = await fetch(wasmUrl);
  if (!res.ok) {
    throw new MtBatchError("SpawnFailed", `failed to fetch wasm-gc kernel (${res.status}): ${wasmUrl}`);
  }
  return new Uint8Array(await res.arrayBuffer());
}

/**
 * Instantiate an isolated MoonBit kernel (`wasm-gc` or `js`) in the current thread/worker.
 * Zero SharedArrayBuffer requirement; operates purely on dedicated Uint8Array / ArrayBuffer frames.
 */
export async function loadMoonBitKernel({
  backend = "wasm-gc",
  wasmUrl = defaultWasmUrl(),
  wasmBytes = null,
  jsModuleUrl = defaultJsModuleUrl(),
} = {}) {
  if (backend === "wasm-gc") {
    const rawWasm = wasmBytes ? asUint8Array(wasmBytes) : await loadWasmBytes(wasmUrl);
    let inBuf = new Uint8Array(0);
    let inU32 = new Uint32Array(0);
    let inFullWords = 0;
    let outBuf = new Uint8Array(0);
    let outU32 = new Uint32Array(0);
    let outFullWords = 0;

    const setInBuf = (u8) => {
      inBuf = u8;
      inFullWords = u8.byteLength >>> 2;
      if ((u8.byteOffset & 3) === 0) {
        inU32 = new Uint32Array(u8.buffer, u8.byteOffset, inFullWords);
      } else {
        inU32 = null;
      }
    };

    const imports = {
      sfmt_io: {
        in_len() {
          return inBuf.byteLength | 0;
        },
        in_word(wordIdx) {
          if (inU32 !== null && wordIdx < inFullWords) {
            return inU32[wordIdx] | 0;
          }
          const off = wordIdx << 2;
          const b0 = off < inBuf.byteLength ? inBuf[off] : 0;
          const b1 = off + 1 < inBuf.byteLength ? inBuf[off + 1] : 0;
          const b2 = off + 2 < inBuf.byteLength ? inBuf[off + 2] : 0;
          const b3 = off + 3 < inBuf.byteLength ? inBuf[off + 3] : 0;
          return (b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)) | 0;
        },
        out_begin(len) {
          const n = len >>> 0;
          outBuf = new Uint8Array(n);
          outFullWords = n >>> 2;
          outU32 = new Uint32Array(outBuf.buffer, 0, outFullWords);
        },
        out_word(wordIdx, word) {
          if (wordIdx < outFullWords) {
            outU32[wordIdx] = word >>> 0;
            return;
          }
          const off = wordIdx << 2;
          const u = word >>> 0;
          if (off < outBuf.byteLength) outBuf[off] = u & 0xff;
          if (off + 1 < outBuf.byteLength) outBuf[off + 1] = (u >>> 8) & 0xff;
          if (off + 2 < outBuf.byteLength) outBuf[off + 2] = (u >>> 16) & 0xff;
          if (off + 3 < outBuf.byteLength) outBuf[off + 3] = (u >>> 24) & 0xff;
        },
      },
    };

    const { instance } = await WebAssembly.instantiate(rawWasm, imports);
    const exp = instance.exports;

    const callNoIn = (fn) => {
      outBuf = new Uint8Array(0);
      outFullWords = 0;
      fn();
      const res = outBuf;
      outBuf = new Uint8Array(0);
      outU32 = new Uint32Array(0);
      return res;
    };
    const callWithIn = (fn, bytes) => {
      setInBuf(asUint8Array(bytes));
      outBuf = new Uint8Array(0);
      outFullWords = 0;
      fn();
      const res = outBuf;
      inBuf = new Uint8Array(0);
      inU32 = new Uint32Array(0);
      inFullWords = 0;
      outBuf = new Uint8Array(0);
      outU32 = new Uint32Array(0);
      outFullWords = 0;
      return res;
    };

    return {
      backend: "wasm-gc",
      buildDigest() {
        return callNoIn(exp.sfmt_kernel_build_digest);
      },
      tableDigest() {
        return callNoIn(exp.sfmt_kernel_table_digest);
      },
      warmupReadyFrame(epoch, workerId, pid) {
        const [lo, hi] = splitEpochU64(epoch);
        outBuf = new Uint8Array(0);
        exp.sfmt_worker_warmup_ready(lo, hi, workerId | 0, pid | 0);
        const res = outBuf;
        outBuf = new Uint8Array(0);
        return res;
      },
      executeChunkFrame(reqBytes) {
        return callWithIn(exp.sfmt_execute_chunk_frame, reqBytes);
      },
      mergeResponseBundle(bundleBytes) {
        return callWithIn(exp.sfmt_merge_response_bundle, bundleBytes);
      },
      sha256Item(itemBytes) {
        return callWithIn(exp.sfmt_sha256_item, itemBytes);
      },
    };
  }

  if (backend === "js") {
    const mod = await import(jsModuleUrl);
    return {
      backend: "js",
      buildDigest() {
        return asUint8Array(mod.sfmt_kernel_build_digest()).slice();
      },
      tableDigest() {
        return asUint8Array(mod.sfmt_kernel_table_digest()).slice();
      },
      warmupReadyFrame(epoch, workerId, pid) {
        const [lo, hi] = splitEpochU64(epoch);
        return asUint8Array(
          mod.sfmt_worker_warmup_ready(lo, hi, workerId | 0, pid | 0),
        ).slice();
      },
      executeChunkFrame(reqBytes) {
        const out = asUint8Array(mod.sfmt_execute_chunk_frame(asUint8Array(reqBytes)));
        return out.byteOffset === 0 && out.byteLength === out.buffer.byteLength
          ? out
          : out.slice();
      },
      mergeResponseBundle(bundleBytes) {
        return asUint8Array(
          mod.sfmt_merge_response_bundle(asUint8Array(bundleBytes)),
        ).slice();
      },
      sha256Item(itemBytes) {
        return asUint8Array(mod.sfmt_sha256_item(asUint8Array(itemBytes))).slice();
      },
    };
  }

  throw new MtBatchError("InvalidConfig", `unsupported backend: ${backend}`);
}
