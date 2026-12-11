// Strict TypeScript declarations for `@jenevelle/runtime/eager` (`./eager-loader.mjs`).
// Declares only the exact runtime exports of `./eager-loader.mjs` with zero untyped escapes.

import type { JenevelleRuntime as JenevelleRuntimeInstance, JenevelleRuntimeOptions } from "./index.js";
import type { CanvasLike, WebGPUAdapterInfoLike } from "./webgpu-backend.js";

export type { CanvasLike, JenevelleRuntimeOptions, WebGPUAdapterInfoLike };

export type SubsystemName =
  | "runtime"
  | "webgpu"
  | "assets"
  | "devtools"
  | "controllers"
  | "math"
  | "scene"
  | "geometry"
  | "animation"
  | "shaders"
  | "bridge"
  | "full";

export declare const EAGER_LOADER_MAX_COMPRESSED_BYTES: 16384;
export declare const EAGER_LOADER_VERSION: string;
export declare const SUBSYSTEM_SPECIFIERS: Readonly<Record<SubsystemName, string>>;

export interface ProbeCapabilitiesOptions {
  readonly requestAdapter?: boolean;
  readonly probeWebGL2?: boolean;
  readonly canvas?: CanvasLike;
}

export interface HostCapabilitiesReport {
  readonly loaderVersion: string;
  readonly maxCompressedBytes: number;
  readonly webgpuApi: boolean;
  readonly webgpuAdapter: boolean;
  readonly webgpuIsFallback: boolean;
  readonly webgpuInfo: WebGPUAdapterInfoLike | null;
  readonly webgl2: boolean;
  readonly wasm: boolean;
  readonly audio: boolean;
  readonly offscreenCanvas: boolean;
  readonly crossOriginIsolated: boolean;
  readonly devicePixelRatio: number;
  readonly recommendedBackend: "webgpu" | "webgl2" | "none";
}

export interface EagerLoaderOptions {
  readonly probeOptions?: ProbeCapabilitiesOptions;
}

export interface EagerLoaderHandle {
  readonly version: string;
  readonly maxCompressedBytes: number;
  probeCapabilities(probeOpts?: ProbeCapabilitiesOptions): Promise<HostCapabilitiesReport>;
  loadSubsystem(name: SubsystemName): Promise<Readonly<Record<string, unknown>>>;
  loadRuntime(): Promise<Readonly<Record<string, unknown>>>;
  loadWebGpuBackend(): Promise<Readonly<Record<string, unknown>>>;
  loadAssetPipeline(): Promise<Readonly<Record<string, unknown>>>;
  loadDevtools(): Promise<Readonly<Record<string, unknown>>>;
  loadControllers(): Promise<Readonly<Record<string, unknown>>>;
  loadMath(): Promise<Readonly<Record<string, unknown>>>;
  createRuntime(canvas: CanvasLike, runtimeOptions?: JenevelleRuntimeOptions): Promise<JenevelleRuntimeInstance>;
  isLoaded(name: SubsystemName): boolean;
  listLoaded(): SubsystemName[];
  resetCache(): void;
}

export declare function probeCapabilities(options?: ProbeCapabilitiesOptions): Promise<HostCapabilitiesReport>;
export declare function loadSubsystem(name: SubsystemName): Promise<Readonly<Record<string, unknown>>>;
export declare function loadRuntime(): Promise<Readonly<Record<string, unknown>>>;
export declare function loadWebGpuBackend(): Promise<Readonly<Record<string, unknown>>>;
export declare function loadAssetPipeline(): Promise<Readonly<Record<string, unknown>>>;
export declare function loadDevtools(): Promise<Readonly<Record<string, unknown>>>;
export declare function loadControllers(): Promise<Readonly<Record<string, unknown>>>;
export declare function loadMath(): Promise<Readonly<Record<string, unknown>>>;
export declare function createRuntimeLazy(
  canvas: CanvasLike,
  options?: JenevelleRuntimeOptions,
): Promise<JenevelleRuntimeInstance>;
export declare function createEagerLoader(options?: EagerLoaderOptions): EagerLoaderHandle;
