// Pure ESM SFMT v1 binary codec & dual-backend MoonBit kernel loader (`wasm-gc` + `js`).
// Works in both Node.js and Browsers with ZERO SharedArrayBuffer and ZERO external dependencies.
//
// SECURITY BOUNDARY: Web/Node `mt_web` kernels and workers are STRICTLY VERIFY-ONLY —
// zero signing keys, custody arenas, or secret handles are linked or accessible here.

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

export const VERDICT_OK = 0;
export const VERDICT_INVALID_SIG = 1;
export const VERDICT_MALFORMED_CRYPTO = 2;
export const VERDICT_NOT_LINKED_YET = 250;
export const VERDICT_INVALID_ITEM = 251;
export const VALID_VERDICT_CODES = Object.freeze(
  new Set([
    VERDICT_OK,
    VERDICT_INVALID_SIG,
    VERDICT_MALFORMED_CRYPTO,
    VERDICT_NOT_LINKED_YET,
    VERDICT_INVALID_ITEM,
  ]),
);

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

export const HostToWorkerMsgType = Object.freeze({
  INIT: "INIT",
  CHUNK_REQ: "CHUNK_REQ",
  DRAIN: "DRAIN",
  SHUTDOWN: "SHUTDOWN",
});

export const WorkerToHostMsgType = Object.freeze({
  READY: "READY",
  CHUNK_RESP: "CHUNK_RESP",
  DRAINED: "DRAINED",
  ERROR: "ERROR",
});

const VALID_OPS = new Set(Object.values(MtOpKind));
const VALID_MSG_TYPES = new Set(Object.values(MtMsgType));
const UTF8_DECODER = new TextDecoder("utf-8", { fatal: true });
const UTF8_ENCODER = new TextEncoder();
const MALFORMED_VERDICT_PAYLOAD = UTF8_ENCODER.encode("malformed_verifier_verdict");
const WEB_BUILD_DIGEST_DOMAIN = UTF8_ENCODER.encode("SFMT-WEB-BUILD-V2\0");
const WEB_VERIFIER_DIGEST_DOMAIN = UTF8_ENCODER.encode("SFMT-WEB-VERIFIER-V1\0");
const WEB_ARTIFACT_WITH_VERIFIER_DOMAIN = UTF8_ENCODER.encode(
  "SFMT-WEB-ARTIFACT-WITH-VERIFIER-V1\0",
);
const HEX64_RE = /^[0-9a-fA-F]{64}$/;

export class MtBatchError extends Error {
  constructor(kind, message, details = null) {
    super(message);
    this.name = "MtBatchError";
    this.kind = kind;
    this.details = details;
  }
}

export function isAllZero32(bytes) {
  if (!(bytes instanceof Uint8Array) || bytes.byteLength !== 32) return true;
  let acc = 0;
  for (let i = 0; i < 32; i++) {
    acc |= bytes[i];
  }
  return acc === 0;
}

export function parseExpectedDigest32(value, fieldName) {
  if (value === undefined || value === null) return null;
  let bytes;
  if (typeof value === "string") {
    const clean =
      value.startsWith("0x") || value.startsWith("0X") ? value.slice(2) : value;
    if (!HEX64_RE.test(clean)) {
      throw new MtBatchError(
        "InvalidConfig",
        `${fieldName} must be a 32-byte Uint8Array or 64-char hex string`,
      );
    }
    bytes = new Uint8Array(32);
    for (let i = 0; i < 32; i++) {
      bytes[i] = Number.parseInt(clean.slice(i * 2, i * 2 + 2), 16);
    }
  } else if (value instanceof Uint8Array || value instanceof ArrayBuffer || ArrayBuffer.isView(value)) {
    bytes = asUint8Array(value).slice();
    if (bytes.byteLength !== 32) {
      throw new MtBatchError(
        "InvalidConfig",
        `${fieldName} must be exactly 32 bytes, got ${bytes.byteLength}`,
      );
    }
  } else {
    throw new MtBatchError(
      "InvalidConfig",
      `${fieldName} must be a 32-byte Uint8Array or 64-char hex string`,
    );
  }
  if (isAllZero32(bytes)) {
    throw new MtBatchError(
      "InvalidConfig",
      `${fieldName} must be a non-zero 32-byte SHA-256 digest`,
    );
  }
  return bytes;
}

/**
 * Strictly validate a pluggable custom verifier return value.
 * Fails closed to `VERDICT_INVALID_ITEM` (`251`) on any non-object, null, array,
 * non-integer code, or code outside `{0, 1, 2, 250, 251}`, or malformed payload.
 * Never coerces missing/non-numeric codes to `0` (`VERDICT_OK`).
 */
export function normalizeCustomVerdict(slot, res) {
  let code;
  let rawPayload;
  try {
    if (res === null || typeof res !== "object" || Array.isArray(res)) {
      return {
        slot,
        code: VERDICT_INVALID_ITEM,
        payload: MALFORMED_VERDICT_PAYLOAD,
      };
    }
    code = res.code;
    if (
      typeof code !== "number" ||
      !Number.isFinite(code) ||
      !Number.isInteger(code) ||
      !VALID_VERDICT_CODES.has(code)
    ) {
      return {
        slot,
        code: VERDICT_INVALID_ITEM,
        payload: MALFORMED_VERDICT_PAYLOAD,
      };
    }
    rawPayload = res.payload === undefined || res.payload === null
      ? new Uint8Array(0)
      : asUint8Array(res.payload);
  } catch {
    return {
      slot,
      code: VERDICT_INVALID_ITEM,
      payload: MALFORMED_VERDICT_PAYLOAD,
    };
  }
  return {
    slot,
    code: code === 0 ? 0 : code,
    payload: rawPayload,
  };
}

function makeChannelDecodeError(message) {
  return new MtBatchError("ProtocolError", message, {
    verdictCode: VERDICT_INVALID_ITEM,
  });
}

function requireChannelNonNegInt(value, field, ctx) {
  if (
    typeof value !== "number" ||
    !Number.isFinite(value) ||
    !Number.isSafeInteger(value) ||
    value < 0
  ) {
    throw makeChannelDecodeError(
      `${ctx}: ${field} must be a finite non-negative safe integer, got ${String(value)}`,
    );
  }
  return value;
}

function requireChannelEpoch(value, ctx) {
  try {
    return requireValidEpoch(value, ctx);
  } catch (err) {
    throw makeChannelDecodeError(String(err?.message ?? `${ctx}: invalid epoch`));
  }
}

function requireChannelFrameBytes(value, field, ctx) {
  if (
    !(value instanceof Uint8Array) &&
    !(value instanceof ArrayBuffer) &&
    !ArrayBuffer.isView(value)
  ) {
    throw makeChannelDecodeError(
      `${ctx}: ${field} must be an ArrayBuffer or Uint8Array view`,
    );
  }
  return asUint8Array(value);
}

/**
 * Exhaustive typed decoder for Host -> Worker channel messages (`A8` / `E2`).
 * Rejects `null`, `undefined`, `false`, `{}`, arrays, reverse-direction worker
 * messages (`READY`, `CHUNK_RESP`, `DRAINED`, `ERROR`), unknown message types,
 * missing fields, and non-integer/non-finite numeric fields fail-closed with
 * `ProtocolError` carrying `details.verdictCode = VERDICT_INVALID_ITEM (251)`.
 */
export function decodeHostToWorker(msg) {
  if (msg === null || typeof msg !== "object" || Array.isArray(msg)) {
    throw makeChannelDecodeError("decodeHostToWorker: expected non-null message object");
  }
  const type = msg.type;
  if (typeof type !== "string") {
    throw makeChannelDecodeError("decodeHostToWorker: missing or non-string message type");
  }
  switch (type) {
    case HostToWorkerMsgType.INIT: {
      const workerId = requireChannelNonNegInt(msg.workerId, "workerId", "decodeHostToWorker(INIT)");
      const generation = requireChannelNonNegInt(msg.generation, "generation", "decodeHostToWorker(INIT)");
      const backend = msg.backend === undefined ? "wasm-gc" : msg.backend;
      if (backend !== "wasm-gc" && backend !== "js") {
        throw makeChannelDecodeError(`decodeHostToWorker(INIT): invalid backend '${String(backend)}'`);
      }
      const epoch = msg.epoch === undefined
        ? 0n
        : requireChannelEpoch(msg.epoch, "decodeHostToWorker(INIT)");
      let wasmBytes = null;
      if (msg.wasmBytes !== undefined && msg.wasmBytes !== null) {
        wasmBytes = requireChannelFrameBytes(msg.wasmBytes, "wasmBytes", "decodeHostToWorker(INIT)");
      }
      return {
        type: HostToWorkerMsgType.INIT,
        workerId,
        generation,
        backend,
        wasmUrl: msg.wasmUrl,
        wasmBytes,
        jsModuleUrl: msg.jsModuleUrl,
        verifyModuleUrl: msg.verifyModuleUrl ?? null,
        verifyExportName: msg.verifyExportName ?? "verifyItem",
        epoch,
      };
    }
    case HostToWorkerMsgType.CHUNK_REQ: {
      const generation = msg.generation === undefined
        ? null
        : requireChannelNonNegInt(msg.generation, "generation", "decodeHostToWorker(CHUNK_REQ)");
      const epoch = requireChannelEpoch(msg.epoch, "decodeHostToWorker(CHUNK_REQ)");
      const frame = requireChannelFrameBytes(msg.frame, "frame", "decodeHostToWorker(CHUNK_REQ)");
      return {
        type: HostToWorkerMsgType.CHUNK_REQ,
        generation,
        epoch,
        frame,
      };
    }
    case HostToWorkerMsgType.DRAIN: {
      const generation = msg.generation === undefined
        ? null
        : requireChannelNonNegInt(msg.generation, "generation", "decodeHostToWorker(DRAIN)");
      return {
        type: HostToWorkerMsgType.DRAIN,
        generation,
      };
    }
    case HostToWorkerMsgType.SHUTDOWN: {
      const generation = msg.generation === undefined
        ? null
        : requireChannelNonNegInt(msg.generation, "generation", "decodeHostToWorker(SHUTDOWN)");
      return {
        type: HostToWorkerMsgType.SHUTDOWN,
        generation,
      };
    }
    default:
      throw makeChannelDecodeError(
        `decodeHostToWorker: rejected unknown or wrong-direction message type '${type}'`,
      );
  }
}

/**
 * Exhaustive typed decoder for Worker -> Host channel messages (`A8` / `E2`).
 * Rejects `null`, `undefined`, `false`, `{}`, arrays, reverse-direction host
 * messages (`INIT`, `CHUNK_REQ`, `DRAIN`, `SHUTDOWN`), unknown message types,
 * missing fields, and non-integer/non-finite numeric fields/codes fail-closed with
 * `ProtocolError` carrying `details.verdictCode = VERDICT_INVALID_ITEM (251)`.
 */
export function decodeWorkerToHost(msg) {
  if (msg === null || typeof msg !== "object" || Array.isArray(msg)) {
    throw makeChannelDecodeError("decodeWorkerToHost: expected non-null message object");
  }
  const type = msg.type;
  if (typeof type !== "string") {
    throw makeChannelDecodeError("decodeWorkerToHost: missing or non-string message type");
  }
  switch (type) {
    case WorkerToHostMsgType.READY: {
      const workerId = requireChannelNonNegInt(msg.workerId, "workerId", "decodeWorkerToHost(READY)");
      const generation = requireChannelNonNegInt(msg.generation, "generation", "decodeWorkerToHost(READY)");
      const frame = requireChannelFrameBytes(msg.frame, "frame", "decodeWorkerToHost(READY)");
      return {
        type: WorkerToHostMsgType.READY,
        workerId,
        generation,
        frame,
      };
    }
    case WorkerToHostMsgType.CHUNK_RESP: {
      const workerId = requireChannelNonNegInt(msg.workerId, "workerId", "decodeWorkerToHost(CHUNK_RESP)");
      const generation = requireChannelNonNegInt(msg.generation, "generation", "decodeWorkerToHost(CHUNK_RESP)");
      const epoch = msg.epoch === undefined
        ? null
        : requireChannelEpoch(msg.epoch, "decodeWorkerToHost(CHUNK_RESP)");
      const frame = requireChannelFrameBytes(msg.frame, "frame", "decodeWorkerToHost(CHUNK_RESP)");
      return {
        type: WorkerToHostMsgType.CHUNK_RESP,
        workerId,
        generation,
        epoch,
        frame,
      };
    }
    case WorkerToHostMsgType.DRAINED: {
      const workerId = requireChannelNonNegInt(msg.workerId, "workerId", "decodeWorkerToHost(DRAINED)");
      const generation = requireChannelNonNegInt(msg.generation, "generation", "decodeWorkerToHost(DRAINED)");
      return {
        type: WorkerToHostMsgType.DRAINED,
        workerId,
        generation,
      };
    }
    case WorkerToHostMsgType.ERROR: {
      const workerId = requireChannelNonNegInt(msg.workerId, "workerId", "decodeWorkerToHost(ERROR)");
      const generation = requireChannelNonNegInt(msg.generation, "generation", "decodeWorkerToHost(ERROR)");
      const code = requireChannelNonNegInt(msg.code, "code", "decodeWorkerToHost(ERROR)");
      if (typeof msg.message !== "string") {
        throw makeChannelDecodeError("decodeWorkerToHost(ERROR): message must be a string");
      }
      return {
        type: WorkerToHostMsgType.ERROR,
        workerId,
        generation,
        code,
        message: msg.message,
      };
    }
    default:
      throw makeChannelDecodeError(
        `decodeWorkerToHost: rejected unknown or wrong-direction message type '${type}'`,
      );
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

/**
 * Strictly decode an SFMT `CHUNK_RESP` wire frame, rejecting any verdict status
 * code outside `VALID_VERDICT_CODES` (`{0, 1, 2, 250, 251}`) fail-closed.
 */
export function decodeChunkResponseFrame(rawBytes) {
  const u8 = asUint8Array(rawBytes);
  const hdr = decodeHeader(u8);
  if (hdr.msgType !== MtMsgType.ChunkResp) {
    throw makeChannelDecodeError("expected SFMT CHUNK_RESP frame");
  }
  if (u8.byteLength !== SFMT_HEADER_BYTES + hdr.payloadLen) {
    throw makeChannelDecodeError("CHUNK_RESP exact length mismatch");
  }
  if (!VALID_OPS.has(hdr.opKind)) {
    throw makeChannelDecodeError(`unknown opKind in CHUNK_RESP: ${hdr.opKind}`);
  }
  if (hdr.itemCount < 1 || hdr.itemCount > MAX_CHUNK_SIZE) {
    throw makeChannelDecodeError(`invalid CHUNK_RESP item_count: ${hdr.itemCount}`);
  }
  const view = new DataView(u8.buffer, u8.byteOffset, u8.byteLength);
  const verdicts = new Array(hdr.itemCount);
  let pos = SFMT_HEADER_BYTES;
  for (let i = 0; i < hdr.itemCount; i++) {
    if (pos + 5 > u8.byteLength) {
      throw makeChannelDecodeError("truncated verdict header in CHUNK_RESP");
    }
    const code = u8[pos++];
    if (!VALID_VERDICT_CODES.has(code)) {
      throw makeChannelDecodeError(`unknown verdict code in CHUNK_RESP: ${code}`);
    }
    const dlen = view.getUint32(pos, true);
    pos += 4;
    if (dlen > MAX_FRAME_BYTES || pos + dlen > u8.byteLength) {
      throw makeChannelDecodeError("truncated verdict payload in CHUNK_RESP");
    }
    verdicts[i] = {
      slot: hdr.startSlot + i,
      code,
      payload: u8.slice(pos, pos + dlen),
    };
    pos += dlen;
  }
  if (pos !== u8.byteLength) {
    throw makeChannelDecodeError("trailing bytes in CHUNK_RESP");
  }
  return { epoch: hdr.epoch, opKind: hdr.opKind, startSlot: hdr.startSlot, verdicts };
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

export async function loadWasmBytes(wasmUrl) {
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

async function loadJsModuleBytes(jsModuleUrl) {
  const isNode =
    typeof process === "object" &&
    process !== null &&
    process.versions &&
    typeof process.versions.node === "string";
  if (isNode && (jsModuleUrl.startsWith("file://") || jsModuleUrl.startsWith("/"))) {
    const [{ readFile }, { fileURLToPath }] = await Promise.all([
      import("node:fs/promises"),
      import("node:url"),
    ]);
    const fsPath = jsModuleUrl.startsWith("file://") ? fileURLToPath(jsModuleUrl) : jsModuleUrl;
    const buf = await readFile(fsPath);
    return new Uint8Array(buf.buffer, buf.byteOffset, buf.byteLength);
  }
  if (typeof fetch === "function") {
    const res = await fetch(jsModuleUrl);
    if (!res.ok) {
      throw new MtBatchError("SpawnFailed", `failed to fetch js kernel (${res.status}): ${jsModuleUrl}`);
    }
    return new Uint8Array(await res.arrayBuffer());
  }
  throw new MtBatchError(
    "HandshakeMismatch",
    `cannot compute artifact SHA-256 for js kernel URL: ${jsModuleUrl}`,
  );
}

async function normalizeModuleUrl(moduleUrl) {
  if (moduleUrl instanceof URL) {
    return moduleUrl.href;
  }
  if (typeof moduleUrl !== "string" || moduleUrl.length === 0) {
    throw new MtBatchError("InvalidConfig", "module URL must be a non-empty string or URL");
  }
  const isNode =
    typeof process === "object" &&
    process !== null &&
    process.versions &&
    typeof process.versions.node === "string";
  if (isNode && moduleUrl.startsWith("/")) {
    const { pathToFileURL } = await import("node:url");
    return pathToFileURL(moduleUrl).href;
  }
  try {
    return new URL(moduleUrl).href;
  } catch {
    throw new MtBatchError("InvalidConfig", `invalid module URL: ${moduleUrl}`);
  }
}

function stripJsComments(source) {
  let out = "";
  let i = 0;
  const len = source.length;
  let quote = 0;
  while (i < len) {
    const ch = source.charCodeAt(i);
    if (quote !== 0) {
      out += source[i];
      if (ch === 92 /* \\ */ && i + 1 < len) {
        out += source[i + 1];
        i += 2;
        continue;
      }
      if (ch === quote) {
        quote = 0;
      }
      i += 1;
      continue;
    }
    if (ch === 34 /* " */ || ch === 39 /* ' */ || ch === 96 /* ` */) {
      quote = ch;
      out += source[i];
      i += 1;
      continue;
    }
    if (ch === 47 /* / */ && i + 1 < len) {
      const next = source.charCodeAt(i + 1);
      if (next === 47 /* // */) {
        i += 2;
        while (i < len && source.charCodeAt(i) !== 10 && source.charCodeAt(i) !== 13) {
          i += 1;
        }
        continue;
      }
      if (next === 42 /* /* */) {
        i += 2;
        while (i + 1 < len && !(source.charCodeAt(i) === 42 && source.charCodeAt(i + 1) === 47)) {
          i += 1;
        }
        i = Math.min(len, i + 2);
        out += " ";
        continue;
      }
    }
    out += source[i];
    i += 1;
  }
  return out;
}

const RELATIVE_STATIC_IMPORT_RE =
  /(?:^|[;\n\r{}])\s*(?:import|export)\s+(?:[^"'`;]+?\s+from\s+)?["'](\.\.?\/[^"']+)["']/g;

function extractRelativeEsSpecifiers(source) {
  const cleaned = stripJsComments(source);
  const specs = new Set();
  RELATIVE_STATIC_IMPORT_RE.lastIndex = 0;
  let match;
  while ((match = RELATIVE_STATIC_IMPORT_RE.exec(cleaned)) !== null) {
    specs.add(match[1]);
  }
  return [...specs].sort();
}

export async function computeModuleGraphDigest(sha256ItemFn, entryModuleUrl) {
  const entryUrl = await normalizeModuleUrl(entryModuleUrl);
  const seen = new Set([entryUrl]);
  const queue = [{ url: entryUrl, label: "entry" }];
  const records = [];
  const textDecoder = new TextDecoder("utf-8", { fatal: false });

  while (queue.length > 0) {
    const cur = queue.shift();
    const modBytes = await loadJsModuleBytes(cur.url);
    const labelBytes = UTF8_ENCODER.encode(cur.label);
    records.push({ labelBytes, modBytes });
    const specs = extractRelativeEsSpecifiers(textDecoder.decode(modBytes));
    for (const spec of specs) {
      const childUrl = new URL(spec, cur.url).href;
      if (!seen.has(childUrl)) {
        seen.add(childUrl);
        queue.push({ url: childUrl, label: `${cur.label}->${spec}` });
      }
    }
  }

  let totalBytes = WEB_VERIFIER_DIGEST_DOMAIN.byteLength + 4;
  for (let i = 0; i < records.length; i++) {
    totalBytes += 4 + records[i].labelBytes.byteLength + 4 + records[i].modBytes.byteLength;
  }
  const buf = new ArrayBuffer(totalBytes);
  const combined = new Uint8Array(buf);
  const view = new DataView(buf);
  let pos = 0;
  combined.set(WEB_VERIFIER_DIGEST_DOMAIN, pos);
  pos += WEB_VERIFIER_DIGEST_DOMAIN.byteLength;
  view.setUint32(pos, records.length >>> 0, true);
  pos += 4;
  for (let i = 0; i < records.length; i++) {
    const rec = records[i];
    view.setUint32(pos, rec.labelBytes.byteLength >>> 0, true);
    pos += 4;
    combined.set(rec.labelBytes, pos);
    pos += rec.labelBytes.byteLength;
    view.setUint32(pos, rec.modBytes.byteLength >>> 0, true);
    pos += 4;
    combined.set(rec.modBytes, pos);
    pos += rec.modBytes.byteLength;
  }

  const digest = asUint8Array(sha256ItemFn(combined)).slice();
  if (isAllZero32(digest)) {
    throw new MtBatchError("HandshakeMismatch", "derived verifier module digest is invalid");
  }
  return digest;
}

function deriveCompositeArtifactDigest(sha256ItemFn, kernelArtifactDigest, verifierDigest) {
  if (isAllZero32(kernelArtifactDigest) || isAllZero32(verifierDigest)) {
    throw new MtBatchError(
      "HandshakeMismatch",
      "kernel or verifier artifact digest is empty or all-zero",
    );
  }
  const combined = new Uint8Array(
    WEB_ARTIFACT_WITH_VERIFIER_DOMAIN.byteLength + 32 + 32,
  );
  combined.set(WEB_ARTIFACT_WITH_VERIFIER_DOMAIN, 0);
  combined.set(kernelArtifactDigest, WEB_ARTIFACT_WITH_VERIFIER_DOMAIN.byteLength);
  combined.set(verifierDigest, WEB_ARTIFACT_WITH_VERIFIER_DOMAIN.byteLength + 32);
  const digest = asUint8Array(sha256ItemFn(combined)).slice();
  if (isAllZero32(digest)) {
    throw new MtBatchError("HandshakeMismatch", "derived composite artifact_digest is invalid");
  }
  return digest;
}

function deriveArtifactBoundBuildDigest(sha256ItemFn, kernelTagDigest, artifactDigest) {
  if (isAllZero32(kernelTagDigest) || isAllZero32(artifactDigest)) {
    throw new MtBatchError(
      "HandshakeMismatch",
      "kernel build_digest or artifact_digest is empty or all-zero",
    );
  }
  const combined = new Uint8Array(
    WEB_BUILD_DIGEST_DOMAIN.byteLength + 32 + 32,
  );
  combined.set(WEB_BUILD_DIGEST_DOMAIN, 0);
  combined.set(kernelTagDigest, WEB_BUILD_DIGEST_DOMAIN.byteLength);
  combined.set(artifactDigest, WEB_BUILD_DIGEST_DOMAIN.byteLength + 32);
  const digest = asUint8Array(sha256ItemFn(combined)).slice();
  if (isAllZero32(digest)) {
    throw new MtBatchError("HandshakeMismatch", "derived build_digest is invalid");
  }
  return digest;
}

function patchReadyBuildDigest(rawReadyFrame, boundBuildDigest) {
  const frame = asUint8Array(rawReadyFrame).slice();
  if (frame.byteLength !== SFMT_HEADER_BYTES + SFMT_READY_PAYLOAD_BYTES) {
    throw new MtBatchError(
      "HandshakeMismatch",
      `worker READY warmup failed closed (unexpected frame length ${frame.byteLength})`,
    );
  }
  frame.set(boundBuildDigest, SFMT_HEADER_BYTES + 8);
  return frame;
}

/**
 * Instantiate an isolated verify-only MoonBit kernel (`wasm-gc` or `js`) in the current
 * thread/worker. Zero SharedArrayBuffer requirement; operates purely on dedicated
 * Uint8Array / ArrayBuffer frames with zero signing or custody access.
 *
 * Computes the SHA-256 digest over the exact loaded `.wasm` / `.mjs` artifact bytes
 * (plus any configured `verifyModuleUrl` and its static local ESM import closure,
 * such as `ecdsa_worker_verifier.mjs` -> `ecdsa_mbt.mjs`), asserts kernel positive+negative
 * KAT warmup (`tableDigest()`), and binds `buildDigest()`, `artifactDigest()`, and
 * `warmupReadyFrame()` to the combined artifact fingerprint.
 */
export async function loadMoonBitKernel({
  backend = "wasm-gc",
  wasmUrl = defaultWasmUrl(),
  wasmBytes = null,
  jsModuleUrl = defaultJsModuleUrl(),
  verifyModuleUrl = null,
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

    const sha256Item = (itemBytes) => callWithIn(exp.sfmt_sha256_item, itemBytes);
    const verifiedTableDigest = callNoIn(exp.sfmt_kernel_table_digest);
    if (isAllZero32(verifiedTableDigest)) {
      throw new MtBatchError("HandshakeMismatch", "wasm-gc kernel table_digest is invalid");
    }
    const rawKernelBuildDigest = callNoIn(exp.sfmt_kernel_build_digest);
    const kernelArtifactDigest = sha256Item(rawWasm).slice();
    const verifierDigest = verifyModuleUrl
      ? await computeModuleGraphDigest(sha256Item, verifyModuleUrl)
      : null;
    const artifactDigest = verifierDigest
      ? deriveCompositeArtifactDigest(sha256Item, kernelArtifactDigest, verifierDigest)
      : kernelArtifactDigest;
    const boundBuildDigest = deriveArtifactBoundBuildDigest(
      sha256Item,
      rawKernelBuildDigest,
      artifactDigest,
    );

    return {
      backend: "wasm-gc",
      buildDigest() {
        return boundBuildDigest.slice();
      },
      artifactDigest() {
        return artifactDigest.slice();
      },
      kernelArtifactDigest() {
        return kernelArtifactDigest.slice();
      },
      verifierDigest() {
        return verifierDigest ? verifierDigest.slice() : null;
      },
      tableDigest() {
        return verifiedTableDigest.slice();
      },
      warmupReadyFrame(epoch, workerId, pid) {
        const [lo, hi] = splitEpochU64(epoch);
        outBuf = new Uint8Array(0);
        exp.sfmt_worker_warmup_ready(lo, hi, workerId | 0, pid | 0);
        const res = outBuf;
        outBuf = new Uint8Array(0);
        return patchReadyBuildDigest(res, boundBuildDigest);
      },
      executeChunkFrame(reqBytes) {
        return callWithIn(exp.sfmt_execute_chunk_frame, reqBytes);
      },
      mergeResponseBundle(bundleBytes) {
        return callWithIn(exp.sfmt_merge_response_bundle, bundleBytes);
      },
      sha256Item,
    };
  }

  if (backend === "js") {
    const [mod, jsBytes] = await Promise.all([
      import(jsModuleUrl),
      loadJsModuleBytes(jsModuleUrl),
    ]);
    const sha256Item = (itemBytes) =>
      asUint8Array(mod.sfmt_sha256_item(asUint8Array(itemBytes))).slice();
    const verifiedTableDigest = asUint8Array(mod.sfmt_kernel_table_digest()).slice();
    if (isAllZero32(verifiedTableDigest)) {
      throw new MtBatchError("HandshakeMismatch", "js kernel table_digest is invalid");
    }
    const rawKernelBuildDigest = asUint8Array(mod.sfmt_kernel_build_digest()).slice();
    const kernelArtifactDigest = sha256Item(jsBytes).slice();
    const verifierDigest = verifyModuleUrl
      ? await computeModuleGraphDigest(sha256Item, verifyModuleUrl)
      : null;
    const artifactDigest = verifierDigest
      ? deriveCompositeArtifactDigest(sha256Item, kernelArtifactDigest, verifierDigest)
      : kernelArtifactDigest;
    const boundBuildDigest = deriveArtifactBoundBuildDigest(
      sha256Item,
      rawKernelBuildDigest,
      artifactDigest,
    );

    return {
      backend: "js",
      buildDigest() {
        return boundBuildDigest.slice();
      },
      artifactDigest() {
        return artifactDigest.slice();
      },
      kernelArtifactDigest() {
        return kernelArtifactDigest.slice();
      },
      verifierDigest() {
        return verifierDigest ? verifierDigest.slice() : null;
      },
      tableDigest() {
        return verifiedTableDigest.slice();
      },
      warmupReadyFrame(epoch, workerId, pid) {
        const [lo, hi] = splitEpochU64(epoch);
        const raw = asUint8Array(
          mod.sfmt_worker_warmup_ready(lo, hi, workerId | 0, pid | 0),
        ).slice();
        return patchReadyBuildDigest(raw, boundBuildDigest);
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
      sha256Item,
    };
  }

  throw new MtBatchError("InvalidConfig", `unsupported backend: ${backend}`);
}
