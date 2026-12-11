// Strict TypeScript declarations for `@jenevelle/runtime/animation` (`./animation-audio.mjs`).
// Declares only the exact runtime exports of `./animation-audio.mjs` with zero untyped escapes.

import type { Mat4Like, QuatLike, Vec3Like } from "./math-entry.js";
import type { AabbBounds, OperationResult, RefusalOptions, RefusalRecord } from "./moonbit-bridge.js";
import type { RationalTick, RationalTickInput, RayHitResult, WebGL2ContextLike } from "./scene-graph.js";
import type { WebGPUBufferLike, WebGPUQueueLike } from "./webgpu-backend.js";

export type {
  AabbBounds,
  Mat4Like,
  OperationResult,
  QuatLike,
  RationalTick,
  RationalTickInput,
  RayHitResult,
  RefusalOptions,
  RefusalRecord,
  Vec3Like,
  WebGL2ContextLike,
  WebGPUBufferLike,
  WebGPUQueueLike,
};

export type PoseCoherencePassName =
  | "color"
  | "shadow"
  | "prepass"
  | "planarReflection"
  | "velocity"
  | "raycast";

export interface AudioContextLike {
  readonly state: string;
  readonly sampleRate: number;
  readonly currentTime: number;
  readonly destination: unknown;
  resume?(): Promise<void>;
  close?(): Promise<void>;
}

export interface AnalyserNodeLike {
  fftSize: number;
  readonly frequencyBinCount: number;
  smoothingTimeConstant?: number;
  getFloatFrequencyData?(target: Float32Array): void;
  getFloatTimeDomainData?(target: Float32Array): void;
  getByteFrequencyData?(target: Uint8Array): void;
}

export declare const V4_CORE_MAX_JOINTS: 256;
export declare const V6_MAX_MORPH_TARGETS: 32;
export declare const JOINT_PALETTE_TEXELS_PER_JOINT: 4;
export declare const JOINT_PALETTE_BYTE_LENGTH: 16384;
export declare const POSE_COHERENCE_PASSES: readonly PoseCoherencePassName[];

export declare class JenevelleRefusalError extends Error {
  readonly code: string;
  readonly requirement: string | null;
  readonly details: Readonly<Record<string, unknown>> | null;
  readonly refused: true;
  readonly ok: false;
  constructor(code: string, message: string, options?: RefusalOptions);
  toResult(): RefusalRecord;
}

export declare function createRefusal(code: string, message: string, options?: RefusalOptions): RefusalRecord;
export declare function normalizeRationalTick(tick: RationalTickInput): RationalTick;
export declare function rationalTickToSeconds(tick: RationalTickInput): number;
export declare function addRationalTicks(a: RationalTickInput, b: RationalTickInput): RationalTick;
export declare function subRationalTicks(a: RationalTickInput, b: RationalTickInput): RationalTick;
export declare function compareRationalTicks(a: RationalTickInput, b: RationalTickInput): -1 | 0 | 1;
export declare function resolveClipKey(clip: Readonly<Record<string, unknown>>, index?: number): string;
export declare function quatNormalize(q: QuatLike, out?: Float32Array): Float32Array;
export declare function quatSlerp(q0: QuatLike, q1: QuatLike, t: number, out?: Float32Array): Float32Array;
export declare function evalCubicSpline(
  v0: readonly number[] | Float32Array,
  outTangent0: readonly number[] | Float32Array,
  v1: readonly number[] | Float32Array,
  inTangent1: readonly number[] | Float32Array,
  dt: number,
  s: number,
  out?: Float32Array,
): Float32Array;

export declare class AnimationClipSampler {
  constructor(clip: Readonly<Record<string, unknown>>, options?: Readonly<Record<string, unknown>>);
  sampleChannelAtSeconds(channel: Readonly<Record<string, unknown>>, seconds: number): Float32Array;
  sampleAtSeconds(seconds: number, bindPoseOverride?: Readonly<Record<string, unknown>> | null): Readonly<Record<string, unknown>>;
  sample(rationalTick: RationalTickInput, bindPoseOverride?: Readonly<Record<string, unknown>> | null): Readonly<Record<string, unknown>>;
}

export declare function serializePoseBytes(pose: Readonly<Record<string, unknown>>): Uint8Array;
export declare function poseDigestHex(pose: Readonly<Record<string, unknown>>): string;

export declare class AnimationMixer {
  constructor(options?: Readonly<Record<string, unknown>>);
  registerClip(clip: Readonly<Record<string, unknown>>, index?: number): string;
  canTransition(fromId: string, toId: string): boolean;
  play(clipId: string, options?: Readonly<Record<string, unknown>>): OperationResult;
  loop(mode: string): void;
  crossfade(
    fromId: string,
    toId: string,
    durationTicks: RationalTickInput,
    options?: Readonly<Record<string, unknown>>,
  ): OperationResult;
  pause(atTick?: RationalTickInput): void;
  resume(atTick?: RationalTickInput): void;
  seek(rationalTick: RationalTickInput): void;
  evaluate(rationalTick: RationalTickInput): Readonly<Record<string, unknown>>;
}

export declare class SkinningRig {
  constructor(options?: Readonly<Record<string, unknown>>);
  static admit(options?: Readonly<Record<string, unknown>>): OperationResult<{ readonly rig: SkinningRig }>;
  resetPaletteToIdentity(): void;
  validateVertexJoints(
    joints: Uint16Array | Uint8Array | readonly number[],
    weights?: Float32Array | readonly number[] | null,
  ): OperationResult;
  computeJointPalette(
    worldJointMatrices: readonly Mat4Like[],
    meshWorldInverse?: Mat4Like | null,
  ): Float32Array;
  uploadPaletteToWebGL2(
    gl: WebGL2ContextLike,
    texture: unknown,
    vertexJoints?: Uint16Array | Uint8Array | readonly number[] | null,
  ): OperationResult;
  uploadPaletteToWebGPU(
    queue: WebGPUQueueLike,
    buffer: WebGPUBufferLike,
    vertexJoints?: Uint16Array | Uint8Array | readonly number[] | null,
  ): OperationResult;
  skinMesh(
    mesh: Readonly<Record<string, unknown>>,
    options?: Readonly<Record<string, unknown>>,
  ): Readonly<Record<string, unknown>>;
}

export declare class MorphTargetSet {
  constructor(options?: Readonly<Record<string, unknown>>);
  static admit(options?: Readonly<Record<string, unknown>>): OperationResult<{ readonly morphSet: MorphTargetSet }>;
  setWeight(index: number, value: number): void;
  setWeights(weightsArray: Float32Array | readonly number[]): void;
  packWeightsUniform(): Float32Array;
  packDeltaAtlasWebGL2(): Readonly<Record<string, unknown>>;
  packDeltaStorageWebGPU(): Readonly<Record<string, unknown>>;
  applyMorphs(
    baseMesh: Readonly<Record<string, unknown>>,
    weightsOverride?: Float32Array | readonly number[] | null,
    options?: Readonly<Record<string, unknown>>,
  ): Readonly<Record<string, unknown>>;
}

export interface DeformMorphThenSkinOptions {
  readonly baseMesh: {
    readonly positions: Float32Array | readonly number[];
    readonly normals?: Float32Array | readonly number[] | null;
    readonly tangents?: Float32Array | readonly number[] | null;
    readonly joints?: Uint16Array | Uint8Array | readonly number[] | null;
    readonly weights?: Float32Array | readonly number[] | null;
  };
  readonly morphSet?: MorphTargetSet | null;
  readonly morphWeights?: Float32Array | readonly number[] | null;
  readonly skinRig?: SkinningRig | null;
  readonly modelMatrix?: Mat4Like | null;
  readonly rawNormalMutant?: boolean;
  readonly ignoreMorphMutant?: boolean;
}

export declare function deformMorphThenSkin(options: DeformMorphThenSkinOptions): Readonly<Record<string, unknown>>;
export declare function computeConservativePosedBounds(
  positions: Float32Array | readonly number[],
  options?: Readonly<Record<string, unknown>>,
): AabbBounds;
export declare function aabbContainsPoint(bounds: AabbBounds, point: Vec3Like): boolean;
export declare function rayIntersectsAabb(origin: Vec3Like, direction: Vec3Like, bounds: AabbBounds): boolean;
export declare function raycastDeformedMesh(
  origin: Vec3Like,
  direction: Vec3Like,
  positions: Float32Array | readonly number[],
  indices: Uint16Array | Uint32Array | readonly number[],
  bounds?: AabbBounds | null,
): RayHitResult | null;

export declare class PoseCoherenceState {
  constructor(options?: Readonly<Record<string, unknown>>);
  commitPose(commitInput?: Readonly<Record<string, unknown>>): Readonly<Record<string, unknown>>;
  readForPass(passName: PoseCoherencePassName, expectedRevision?: number): Readonly<Record<string, unknown>>;
  recordObservedPass(
    passName: PoseCoherencePassName,
    observedRevision: number,
    observedBounds: AabbBounds,
  ): void;
  verifyCoherence(passes?: readonly PoseCoherencePassName[]): OperationResult;
}

export declare class JenevelleAudioManager {
  constructor(options?: Readonly<Record<string, unknown>>);
  queueVoice(descriptor?: Readonly<Record<string, unknown>>): Readonly<Record<string, unknown>>;
  triggerVoice(descriptor?: Readonly<Record<string, unknown>>): Readonly<Record<string, unknown>>;
  handleUserActivation(): Promise<Readonly<Record<string, unknown>>>;
  activate(): Promise<Readonly<Record<string, unknown>>>;
  stopVoice(handleId: string): boolean;
  setMuted(muted: boolean): void;
  getActiveVoices(): readonly Readonly<Record<string, unknown>>[];
  getHeadroomTelemetry(): Readonly<Record<string, unknown>>;
  getRefusedVoices(): readonly Readonly<Record<string, unknown>>[];
  dispose(): void;
}

export declare class SpatialAudioEmitter {
  constructor(options?: Readonly<Record<string, unknown>>);
  updateFromSceneMatrices(
    emitterTransform: Mat4Like,
    listenerTransform: Mat4Like,
    options?: Readonly<Record<string, unknown>>,
  ): Readonly<Record<string, unknown>>;
}

export declare class JenevelleAudioAnalyser {
  constructor(options?: Readonly<Record<string, unknown>>);
  bindAnalyserNode(analyserNode: AnalyserNodeLike): void;
  expectedBinForFrequency(frequencyHz: number): number;
  feedSamples(samples: Float32Array | readonly number[]): void;
  inspect(): Readonly<Record<string, unknown>>;
}
