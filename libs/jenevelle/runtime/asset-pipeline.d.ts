// Strict TypeScript declarations for `@jenevelle/runtime/assets` (`./asset-pipeline.mjs`).
// Declares only the exact runtime exports of `./asset-pipeline.mjs` with zero untyped escapes.

import type { BinaryInput } from "./math-entry.js";
import type { OperationResult, RefusalRecord } from "./moonbit-bridge.js";

export type { BinaryInput, OperationResult, RefusalRecord };

export interface AbortSignalLike {
  readonly aborted: boolean;
  readonly reason?: unknown;
  addEventListener?(type: string, listener: () => void, options?: { readonly once?: boolean }): void;
  removeEventListener?(type: string, listener: () => void): void;
}

export declare const STRICT_OFFLINE_CSP: string;
export declare const KTX2_MAGIC: readonly number[];
export declare const KTX2_SUPERCOMPRESSION: Readonly<{
  readonly NONE: 0;
  readonly BASIS_LZ: 1;
  readonly ZSTANDARD: 2;
  readonly ZLIB: 3;
}>;
export declare const KTX2_COLOR_MODEL: Readonly<{
  readonly UNSPECIFIED: 0;
  readonly RGBSDA: 1;
  readonly ETC1S: 163;
  readonly UASTC: 166;
}>;
export declare const KTX2_TRANSFER: Readonly<{
  readonly UNSPECIFIED: 0;
  readonly LINEAR: 1;
  readonly SRGB: 2;
}>;
export declare const DRACO_MAGIC: readonly number[];
export declare const DRACO_SEMANTIC_TYPE: Readonly<{
  readonly POSITION: 0;
  readonly NORMAL: 1;
  readonly COLOR: 2;
  readonly TEX_COORD: 3;
  readonly GENERIC: 4;
}>;
export declare const DRACO_DATA_TYPE: Readonly<{
  readonly INT8: 1;
  readonly UINT8: 2;
  readonly INT16: 3;
  readonly UINT16: 4;
  readonly INT32: 5;
  readonly UINT32: 6;
  readonly FLOAT32: 9;
}>;
export declare const EXR_MAGIC: readonly number[];
export declare const EXR_FLAGS: Readonly<{
  readonly TILED_BIT: 0x00000200;
  readonly LONG_NAMES_BIT: 0x00000400;
  readonly DEEP_BIT: 0x00000800;
  readonly MULTIPART_BIT: 0x00001000;
}>;
export declare const EXR_COMPRESSION: Readonly<{
  readonly NO_COMPRESSION: 0;
  readonly RLE_COMPRESSION: 1;
  readonly ZIPS_COMPRESSION: 2;
  readonly ZIP_COMPRESSION: 3;
  readonly PIZ_COMPRESSION: 4;
  readonly PXR24_COMPRESSION: 5;
  readonly B44_COMPRESSION: 6;
  readonly B44A_COMPRESSION: 7;
  readonly DWAA_COMPRESSION: 8;
  readonly DWAB_COMPRESSION: 9;
}>;
export declare const EXR_PIXEL_TYPE: Readonly<{
  readonly UINT: 0;
  readonly HALF: 1;
  readonly FLOAT: 2;
}>;

export declare function float16ToFloat32(halfBits: number): number;

export interface AssetLoadRequest {
  readonly slotName?: string;
  readonly assetId?: string;
  readonly signal?: AbortSignalLike;
  readonly loadFn?: (signal: AbortSignalLike) => Promise<unknown>;
  readonly disposeFn?: (resource: unknown) => void;
  readonly [key: string]: unknown;
}

export declare class OfflineCspPolicyGuard {
  constructor(options?: Readonly<Record<string, unknown>>);
  checkFetch(url: string): OperationResult;
  assertFetchAllowed(url: string): void;
  checkWorker(scriptUrl: string): OperationResult;
  assertWorkerAllowed(scriptUrl: string): void;
  assertBufferSource(source: unknown): Uint8Array;
  wrapFetch<TResult = unknown>(
    fetchFn: (url: string, init?: Readonly<Record<string, unknown>>) => Promise<TResult>,
  ): (url: string, init?: Readonly<Record<string, unknown>>) => Promise<TResult>;
  wrapWorkerConstructor<TWorker = unknown>(
    WorkerCtor: new (scriptUrl: string, options?: Readonly<Record<string, unknown>>) => TWorker,
  ): new (scriptUrl: string, options?: Readonly<Record<string, unknown>>) => TWorker;
  scanSourceForViolations(sourceText: string): readonly Readonly<Record<string, unknown>>[];
  getViolations(): readonly Readonly<Record<string, unknown>>[];
  clearViolations(): void;
}

export declare class TransactionalAssetLoader {
  constructor(options?: Readonly<Record<string, unknown>>);
  getPublished(slotName?: string): Readonly<Record<string, unknown>> | null;
  getActiveTicketId(slotName?: string): number;
  startLoad(request?: AssetLoadRequest): {
    readonly ticketId: number;
    readonly abort: () => void;
    readonly promise: Promise<OperationResult>;
  };
  load(request?: AssetLoadRequest): Promise<OperationResult>;
}

export declare class Ktx2BasisLoader {
  constructor(options?: Readonly<Record<string, unknown>>);
  verifyTranscoderDigest(transcoderBytes?: BinaryInput, pinnedDigest?: string): OperationResult;
  negotiateFormat(
    adapterFormats: readonly string[] | ReadonlySet<string>,
    transfer?: "LINEAR" | "SRGB" | string,
  ): OperationResult;
  parseContainer(input: BinaryInput): OperationResult;
  load(input: BinaryInput, options?: Readonly<Record<string, unknown>>): OperationResult;
}

export declare class DracoOptionalDecoder {
  constructor(options?: Readonly<Record<string, unknown>>);
  decodePrimitive(
    payload: BinaryInput,
    declaredAttributeIds: Readonly<Record<string, number>>,
    options?: Readonly<Record<string, unknown>>,
  ): OperationResult;
}

export declare class OpenExrScanlineDecoder {
  constructor(options?: Readonly<Record<string, unknown>>);
  decode(input: BinaryInput, options?: Readonly<Record<string, unknown>>): OperationResult;
}
