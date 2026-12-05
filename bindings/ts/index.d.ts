export declare const SF_ABI_MAJOR: 1;
export declare const SF_ABI_MINOR: 0;
export declare const SF_ABI_VERSION: 0x00010000;

export declare const SF_CAP_SHA256: 1n;
export declare const SF_CAP_ECDSA_VERIFY: 2n;
export declare const SF_CAP_MT_POOL: 4n;
export declare const SF_CAP_CUSTODY_SIGN: 8n;
export declare const SF_CAP_PROVISIONED_HMAC: 16n;
export declare const SF_WEB_CAPABILITIES: bigint;

export declare const SfStatus: {
  readonly OK: 0;
  readonly ERR_BAD_ABI: -1;
  readonly ERR_BAD_ARG: -2;
  readonly ERR_BUFFER_TOO_SMALL: -3;
  readonly ERR_CLOSED: -4;
  readonly ERR_DEADLINE: -5;
  readonly ERR_WORKER_FAULT: -6;
  readonly ERR_UNSUPPORTED: -7;
  readonly ERR_SPAWN_FAILED: -8;
  readonly ERR_HANDSHAKE_MISMATCH: -9;
  readonly ERR_CANCELLED: -10;
};
export type SfStatusCode = (typeof SfStatus)[keyof typeof SfStatus];

export declare const SfVerifyOutcome: {
  readonly VALID: 0;
  readonly INVALID_SIGNATURE: 1;
  readonly MALFORMED_INPUT: 2;
};
export type SfVerifyOutcomeCode = (typeof SfVerifyOutcome)[keyof typeof SfVerifyOutcome];

export declare const SfProfile: {
  readonly SECP256K1_CIP49: 1;
  readonly SECP256K1_BITCOIN_DER: 2;
  readonly P256_DER: 3;
};
export type SfProfileCode = (typeof SfProfile)[keyof typeof SfProfile];

export declare const MtOpKind: {
  readonly Sha256: 1;
  readonly Ed25519Verify: 2;
  readonly EcdsaSecp256k1Cip49: 3;
  readonly EcdsaSecp256k1Der: 4;
  readonly EcdsaP256Der: 5;
  readonly ConwayUtxoPrecheck: 6;
};
export type MtOpKindCode = (typeof MtOpKind)[keyof typeof MtOpKind];

export declare const VERDICT_INVALID_ITEM: 251;

export declare const HostToWorkerMsgType: {
  readonly INIT: "INIT";
  readonly CHUNK_REQ: "CHUNK_REQ";
  readonly DRAIN: "DRAIN";
  readonly SHUTDOWN: "SHUTDOWN";
};

export declare const WorkerToHostMsgType: {
  readonly READY: "READY";
  readonly CHUNK_RESP: "CHUNK_RESP";
  readonly DRAINED: "DRAINED";
  readonly ERROR: "ERROR";
};

export type HostToWorkerMessage =
  | {
      readonly type: "INIT";
      readonly workerId: number;
      readonly generation: number;
      readonly backend: "wasm-gc" | "js";
      readonly wasmUrl?: string;
      readonly wasmBytes: Uint8Array | null;
      readonly jsModuleUrl?: string;
      readonly verifyModuleUrl: string | null;
      readonly verifyExportName: string;
      readonly epoch: bigint;
    }
  | {
      readonly type: "CHUNK_REQ";
      readonly generation: number | null;
      readonly epoch: bigint;
      readonly frame: Uint8Array;
    }
  | {
      readonly type: "DRAIN";
      readonly generation: number | null;
    }
  | {
      readonly type: "SHUTDOWN";
      readonly generation: number | null;
    };

export type WorkerToHostMessage =
  | {
      readonly type: "READY";
      readonly workerId: number;
      readonly generation: number;
      readonly frame: Uint8Array;
    }
  | {
      readonly type: "CHUNK_RESP";
      readonly workerId: number;
      readonly generation: number;
      readonly epoch: bigint | null;
      readonly frame: Uint8Array;
    }
  | {
      readonly type: "DRAINED";
      readonly workerId: number;
      readonly generation: number;
    }
  | {
      readonly type: "ERROR";
      readonly workerId: number;
      readonly generation: number;
      readonly code: number;
      readonly message: string;
    };

export type VerifyOutcome = "Valid" | "InvalidSignature" | "MalformedInput";

export type ByteInput = Uint8Array | ArrayBuffer | string;

export interface VerifyResult {
  readonly outcome: VerifyOutcome;
  readonly outcomeCode: SfVerifyOutcomeCode;
  readonly protocolCode: number;
  readonly reason: string;
  readonly valid: boolean;
}

export interface MtSlotVerdict {
  readonly slot: number;
  readonly code: number;
  readonly payload: Uint8Array;
}

export interface MtBatchReceipt {
  readonly workersUsed: number;
  readonly chunkSize: number;
  readonly epoch: bigint;
  readonly itemCount: number;
  readonly firstErrorSlot: number;
  readonly canonicalDigest: Uint8Array;
  readonly canonicalDigestHex: string;
  readonly verdicts: ReadonlyArray<MtSlotVerdict>;
}

export interface MtPoolConfig {
  readonly workers?: number;
  readonly chunkSize?: number;
  readonly deadlineMs?: number;
  readonly backend?: "wasm-gc" | "js";
  readonly runtime?: "node" | "browser";
  readonly mode?: "sha256" | "ecdsa";
  readonly wasmUrl?: string;
  readonly jsModuleUrl?: string;
  readonly expectedBuildDigest?: Uint8Array | string;
  readonly expectedTableDigest?: Uint8Array | string;
  readonly expectedArtifactDigest?: Uint8Array | string;
  readonly expectedVerifierDigest?: Uint8Array | string;
  readonly verifyModuleUrl?: string;
  readonly verifyExportName?: string;
}

export interface MtBatchRunOptions {
  readonly chunkSize?: number;
  readonly deadlineMs?: number;
  readonly signal?: AbortSignal;
}

export declare class SilverfireError extends Error {
  readonly status: SfStatusCode;
  readonly kind: string;
  readonly details: unknown;
  constructor(status: SfStatusCode, kind: string, message: string, details?: unknown);
}

export interface SilverfireMtPool {
  readonly workers: number;
  readonly activeWorkers: number;
  readonly backend: "wasm-gc" | "js";
  readonly runtime: "node" | "browser";
  readonly closed: boolean;
  readonly buildDigest: Uint8Array;
  readonly artifactDigest: Uint8Array;
  readonly tableDigest: Uint8Array;
  readonly verifierDigest: Uint8Array | null;
  runBatch(
    opKind: MtOpKindCode,
    items: ReadonlyArray<Uint8Array | ArrayBuffer>,
    options?: MtBatchRunOptions,
  ): Promise<MtBatchReceipt>;
  runSha256Batch(
    items: ReadonlyArray<Uint8Array | ArrayBuffer>,
    options?: MtBatchRunOptions,
  ): Promise<MtBatchReceipt>;
  runEcdsaBatch(
    opKind:
      | typeof MtOpKind.EcdsaSecp256k1Cip49
      | typeof MtOpKind.EcdsaSecp256k1Der
      | typeof MtOpKind.EcdsaP256Der,
    encodedItems: ReadonlyArray<Uint8Array>,
    options?: MtBatchRunOptions,
  ): Promise<MtBatchReceipt>;
  cancelActiveBatch(): Promise<void>;
  close(): Promise<void>;
}

export declare function getAbiVersion(): typeof SF_ABI_VERSION;
export declare function getWebCapabilities(): bigint;
export declare function hexToBytes(hex: string): Uint8Array;
export declare function bytesToHex(bytes: Uint8Array): string;
export declare function sha256(message: ByteInput): Promise<Uint8Array>;
export declare function sha256Hex(message: ByteInput): Promise<string>;

export declare function verifyEcdsaCip49(
  publicKey33: Uint8Array | string,
  digest32: Uint8Array | string,
  signature64: Uint8Array | string,
): VerifyResult;

export declare function verifyEcdsaBitcoinDer(
  publicKey: Uint8Array | string,
  digest32: Uint8Array | string,
  derSignature: Uint8Array | string,
): VerifyResult;

/**
 * Verify a secp256k1 DER signature under strict low-S canonical DER rules
 * (`Secp256k1BitcoinDer`), matching `verifyEcdsaBitcoinDer`,
 * `SfProfile.SECP256K1_BITCOIN_DER`, and batch op 4 (`MtOpKind.EcdsaSecp256k1Der`).
 */
export declare function verifyEcdsaSecp256k1Der(
  publicKey: Uint8Array | string,
  digest32: Uint8Array | string,
  derSignature: Uint8Array | string,
): VerifyResult;

export declare function verifyEcdsaP256Der(
  publicKey: Uint8Array | string,
  digest32: Uint8Array | string,
  derSignature: Uint8Array | string,
): VerifyResult;

export declare function verifyEcdsa(
  profile: SfProfileCode,
  publicKey: Uint8Array | string,
  digest32: Uint8Array | string,
  signature: Uint8Array | string,
): VerifyResult;

export declare function encodeEcdsaBatchItem(
  profile: SfProfileCode,
  publicKey: Uint8Array | string,
  digest32: Uint8Array | string,
  signature: Uint8Array | string,
): Uint8Array;

export declare function decodeHostToWorker(msg: unknown): HostToWorkerMessage;
export declare function decodeWorkerToHost(msg: unknown): WorkerToHostMessage;
export declare function normalizeCustomVerdict(slot: number, res: unknown): MtSlotVerdict;

export declare function openMtPool(config?: MtPoolConfig): Promise<SilverfireMtPool>;
