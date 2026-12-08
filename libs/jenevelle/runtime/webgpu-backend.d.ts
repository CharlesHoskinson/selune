// Strict TypeScript declarations for `@jenevelle/runtime/webgpu` (`./webgpu-backend.mjs`).
// Declares only the exact runtime exports of `./webgpu-backend.mjs` with zero untyped escapes.

import type { BinaryInput, Mat4Like, Vec3Like } from "./math-entry.js";
import type { OperationResult, RefusalRecord } from "./moonbit-bridge.js";
import type { WebGL2ContextLike } from "./scene-graph.js";
import type { ShaderSourceGate as ShaderSourceGateInstance } from "./shader-node-ir.js";

export type {
  BinaryInput,
  Mat4Like,
  OperationResult,
  RefusalRecord,
  Vec3Like,
  WebGL2ContextLike,
};

export interface CanvasLike {
  width: number;
  height: number;
  getContext(contextId: string, options?: Readonly<Record<string, unknown>>): unknown;
}

export interface WebGPUAdapterInfoLike {
  readonly vendor?: string;
  readonly architecture?: string;
  readonly device?: string;
  readonly description?: string;
}

export interface WebGPUAdapterLike {
  readonly isFallbackAdapter?: boolean;
  readonly info?: WebGPUAdapterInfoLike;
  readonly features?: ReadonlySet<string> | Iterable<string>;
  readonly limits?: Readonly<Record<string, number>>;
  requestAdapterInfo?(): Promise<WebGPUAdapterInfoLike>;
  requestDevice(descriptor?: Readonly<Record<string, unknown>>): Promise<WebGPUDeviceLike>;
}

export interface WebGPUQueueLike {
  writeBuffer(
    buffer: WebGPUBufferLike,
    bufferOffset: number,
    data: BinaryInput,
    dataOffset?: number,
    size?: number,
  ): void;
  submit(commandBuffers: readonly unknown[]): void;
  onSubmittedWorkDone?(): Promise<void>;
}

export interface WebGPUBufferLike {
  readonly size?: number;
  readonly usage?: number;
  mapAsync?(mode: number, offset?: number, size?: number): Promise<void>;
  getMappedRange?(offset?: number, size?: number): ArrayBuffer;
  unmap?(): void;
  destroy?(): void;
}

export interface WebGPUDeviceLike {
  readonly queue: WebGPUQueueLike;
  readonly features?: ReadonlySet<string> | Iterable<string>;
  readonly limits?: Readonly<Record<string, number>>;
  readonly lost?: Promise<{ readonly reason: string; readonly message: string }>;
  createBuffer(descriptor: Readonly<Record<string, unknown>>): WebGPUBufferLike;
  createTexture?(descriptor: Readonly<Record<string, unknown>>): unknown;
  createSampler?(descriptor?: Readonly<Record<string, unknown>>): unknown;
  createShaderModule(descriptor: { readonly code: string; readonly label?: string }): unknown;
  createCommandEncoder?(descriptor?: Readonly<Record<string, unknown>>): unknown;
  destroy?(): void;
}

export declare const ABI_CONSTANTS: Readonly<{
  readonly SCHEMA_VERSION: string;
  readonly ABI_DESCRIPTOR_SHA256: string;
  readonly ABI_ENDIANNESS: "little";
  readonly VEC4_BYTES: 16;
  readonly PORTABLE_UNIFORM_OFFSET_ALIGNMENT: 256;
  readonly ABSENT_SLOT_SENTINEL: 0xffffffff;
  readonly MATERIAL_UBO_BYTES: 256;
  readonly MATERIAL_UBO_VEC4_COUNT: 16;
  readonly UV_ENTRY_BYTES: 48;
  readonly UV_TABLE_MAX_ENTRIES: 14;
  readonly UV_TABLE_MAX_BYTES: 672;
  readonly UV_TABLE_ALIGNED_DYNAMIC_STRIDE_256: 768;
  readonly LIGHT_HEADER_BYTES: 32;
  readonly LIGHT_HEADER_VEC4_COUNT: 2;
  readonly LIGHT_RECORD_BYTES: 80;
  readonly LIGHT_RECORD_VEC4_COUNT: 5;
  readonly LIGHT_MAX_COUNT: 64;
  readonly LIGHT_FIRST_RECORD_OFFSET: 32;
  readonly LIGHT_FINAL_RECORD_OFFSET: 5072;
  readonly LIGHT_BUFFER_TOTAL_BYTES: 5152;
  readonly JOINT_MAX_COUNT: 256;
  readonly JOINT_MATRIX_BYTES: 64;
  readonly JOINT_PALETTE_BYTES: 16384;
}>;

export declare const GPU_BUFFER_USAGE: Readonly<{
  readonly MAP_READ: 0x0001;
  readonly MAP_WRITE: 0x0002;
  readonly COPY_SRC: 0x0004;
  readonly COPY_DST: 0x0008;
  readonly INDEX: 0x0010;
  readonly VERTEX: 0x0020;
  readonly UNIFORM: 0x0040;
  readonly STORAGE: 0x0080;
  readonly INDIRECT: 0x0100;
  readonly QUERY_RESOLVE: 0x0200;
}>;

export declare const GPU_TEXTURE_USAGE: Readonly<{
  readonly COPY_SRC: 0x01;
  readonly COPY_DST: 0x02;
  readonly TEXTURE_BINDING: 0x04;
  readonly STORAGE_BINDING: 0x08;
  readonly RENDER_ATTACHMENT: 0x10;
}>;

export declare const GPU_MAP_MODE: Readonly<{
  readonly READ: 0x0001;
  readonly WRITE: 0x0002;
}>;

export declare const GPU_SHADER_STAGE: Readonly<{
  readonly VERTEX: 0x1;
  readonly FRAGMENT: 0x2;
  readonly COMPUTE: 0x4;
}>;

export interface CpuReferencePixelOracleOptions {
  readonly passKind?: string;
  readonly baseColor?: readonly [number, number, number, number] | Float32Array | readonly number[];
  readonly lights?: readonly Readonly<Record<string, unknown>>[];
  readonly assetFactor?: number;
  readonly clipDepthConvention?: string;
  readonly renderTargetYOrientation?: string;
  readonly width?: number;
  readonly height?: number;
}

export interface WebGPUMeshUploadDescriptor {
  readonly id?: string;
  readonly meshId?: string;
  readonly name?: string;
  readonly vertices?: Float32Array | readonly number[];
  readonly positions?: Float32Array | readonly number[];
  readonly POSITION?: Float32Array | readonly number[];
  readonly normals?: Float32Array | readonly number[];
  readonly NORMAL?: Float32Array | readonly number[];
  readonly uvs?: Float32Array | readonly number[];
  readonly uv0?: Float32Array | readonly number[];
  readonly TEXCOORD_0?: Float32Array | readonly number[];
  readonly indices?: Uint32Array | Uint16Array | readonly number[];
  readonly material?: Readonly<Record<string, unknown>>;
  readonly baseColor?: readonly number[] | Float32Array;
  readonly metallicFactor?: number;
  readonly roughnessFactor?: number;
  readonly emissiveFactor?: readonly number[] | Float32Array;
}

export declare const SUPPORTED_WEBGL2_COMPUTE_OPS: readonly [
  "ping_pong_stencil_2d",
  "ping_pong_reduction_2d",
  "ping_pong_map_2d",
];

export interface SelectQualifiedBackendOptions {
  readonly canvas?: CanvasLike | null;
  readonly preferWebGPU?: boolean;
  readonly allowSoftwareWebGPU?: boolean;
  readonly webgpuFactory?: Readonly<Record<string, unknown>> | null;
  readonly webgl2Factory?: Readonly<Record<string, unknown>> | null;
  readonly staticCheckpointFactory?: (() => unknown) | null;
  readonly requiredFeatures?: readonly string[];
  readonly requiredLimits?: Readonly<Record<string, number>>;
  readonly generation?: number;
}

export interface VerifyWebGPUConventionsOptions {
  readonly backend?: string;
  readonly deviceRetained?: boolean;
  readonly clipDepthConvention?: string;
  readonly renderTargetYOrientation?: string;
  readonly expectedTopRowBrighter?: boolean | null;
  readonly topRowLuma?: number | null;
  readonly bottomRowLuma?: number | null;
}

export interface PackCanonicalUniformBuffersOptions {
  readonly material?: Readonly<Record<string, unknown>>;
  readonly lights?: readonly Readonly<Record<string, unknown>>[];
  readonly ambientRgb?: Vec3Like;
  readonly exposure?: number;
  readonly joints?: readonly Mat4Like[];
  readonly uvEntries?: readonly (Readonly<Record<string, unknown>> | null)[];
  readonly layoutOverrides?: Readonly<Record<string, unknown>> | null;
}

export interface JenevelleWebGPUBackendOptions {
  readonly canvas?: CanvasLike | null;
  readonly adapter?: WebGPUAdapterLike | null;
  readonly device: WebGPUDeviceLike;
  readonly context?: unknown;
  readonly adapterClass?: string;
  readonly webgpuFactory?: Readonly<Record<string, unknown>> | null;
  readonly shaderGate?: ShaderSourceGateInstance | null;
  readonly shaderBundle?: Readonly<Record<string, unknown>> | null;
  readonly width?: number;
  readonly height?: number;
  readonly preferredFormat?: string;
  readonly generation?: number;
}

export interface WebGPUSubmitUploadOptions {
  readonly generation?: number;
  readonly assetId?: string;
  readonly data?: BinaryInput;
  readonly asyncPrepare?: (() => Promise<BinaryInput>) | null;
}

export interface WebGPUComputeExecutorOptions {
  readonly device: WebGPUDeviceLike;
  readonly backend?: JenevelleWebGPUBackend | null;
  readonly generation?: number;
  readonly shaderGate?: ShaderSourceGateInstance | null;
}

export interface WebGPUComputeDispatchOptions {
  readonly wgsl: string;
  readonly entryPoint?: string;
  readonly expectedSha256?: string | null;
  readonly programId?: string;
  readonly workgroupSize?: number | readonly [number, number, number];
  readonly elementCount?: number | readonly [number, number, number];
  readonly inputData?: Uint32Array | Float32Array;
  readonly canarySentinel?: number;
  readonly canaryCount?: number;
  readonly skipStaticValidation?: boolean;
  readonly generation?: number;
}

export declare const VALID_READBACK_PASSES: ReadonlySet<string>;
export declare function classifyWebGPUAdapter(
  adapter: WebGPUAdapterLike | null | undefined,
): Readonly<Record<string, unknown>>;
export declare function classifyWebGL2Context(
  gl: WebGL2ContextLike | null | undefined,
): Readonly<Record<string, unknown>>;
export declare function verifyHardwareQualificationEvidence(
  receipt: Readonly<Record<string, unknown>>,
): OperationResult;
export declare function selectQualifiedBackend(
  options?: SelectQualifiedBackendOptions,
): Promise<Readonly<Record<string, unknown>>>;
export declare function createCanonicalPbrWgslBundle(): Readonly<Record<string, unknown>>;
export declare function verifyWebGPUConventions(
  options?: VerifyWebGPUConventionsOptions,
): OperationResult;
export declare function createVirtualWebGPUDevice(
  options?: Readonly<Record<string, unknown>>,
): Readonly<Record<string, unknown>>;
export declare function packCanonicalUniformBuffers(
  options?: PackCanonicalUniformBuffersOptions,
): Readonly<Record<string, unknown>>;
export declare function createCanonicalReductionKernelWGSL(options?: {
  readonly workgroupSize?: number;
  readonly omitBoundsGuard?: boolean;
  readonly omitBarrier?: boolean;
}): string;
export declare function validateComputeSynchronization(
  wgslSource: string,
  options?: Readonly<Record<string, unknown>>,
): OperationResult;
export declare function createVirtualWebGL2Context(
  options?: Readonly<Record<string, unknown>>,
): WebGL2ContextLike;
export declare function computeCpuReferencePixelOracle(
  options?: CpuReferencePixelOracleOptions,
): Uint8Array;

export declare class JenevelleWebGPUBackend {
  readonly device: WebGPUDeviceLike;
  readonly adapter: WebGPUAdapterLike | null;
  readonly adapterClass: string;
  readonly generation: number;
  readonly deviceRetained: boolean;
  readonly disposed: boolean;
  readonly isLost: boolean;
  readonly liveObjectCounts: Readonly<Record<string, number>>;

  constructor(options: JenevelleWebGPUBackendOptions);
  getLiveObjectCounts(): Readonly<Record<string, number>>;
  onDeviceLost(cb: (event: Readonly<Record<string, unknown>>) => void): () => void;
  commitAsset(assetId: string, payload: BinaryInput): Readonly<Record<string, unknown>>;
  submitUpload(options?: WebGPUSubmitUploadOptions): Promise<OperationResult>;
  recoverFromDeviceLoss(options?: Readonly<Record<string, unknown>>): Promise<OperationResult>;
  negotiateRenderTargets(requirements?: Readonly<Record<string, unknown>>): Promise<OperationResult>;
  createCanonicalBuffers(): Readonly<Record<string, unknown>>;
  verifyUniformSentinels(options?: Readonly<Record<string, unknown>>): Promise<OperationResult>;
  uploadMesh(meshDesc?: WebGPUMeshUploadDescriptor): OperationResult;
  removeMesh(id: string): boolean;
  getUploadedMeshes(): string[];
  executeFrame(options?: Readonly<Record<string, unknown>>): Promise<OperationResult>;
  dispose(): void;
}

export declare class WebGPUComputeExecutor {
  constructor(options: WebGPUComputeExecutorOptions);
  computeDispatchDimensions(
    elementCount: number | readonly [number, number, number],
    workgroupSize?: number | readonly [number, number, number],
  ): OperationResult;
  dispatch(options: WebGPUComputeDispatchOptions): Promise<OperationResult>;
}

export declare class WebGL2ComputeSubset {
  readonly liveObjectCount: number;
  constructor(gl?: WebGL2ContextLike | null);
  dispatch(request?: Readonly<Record<string, unknown>>): OperationResult;
  dispose(): void;
}
