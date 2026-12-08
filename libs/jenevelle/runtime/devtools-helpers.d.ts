// Strict TypeScript declarations for `@jenevelle/runtime/devtools` (`./devtools-helpers.mjs`).
// Declares only the exact runtime exports of `./devtools-helpers.mjs` with zero untyped escapes.

import type { JenevelleRuntime as JenevelleRuntimeInstance } from "./index.js";
import type { BinaryInput, Mat4Like } from "./math-entry.js";
import type { OperationResult, RefusalRecord } from "./moonbit-bridge.js";
import type { JenevelleScene as JenevelleSceneInstance, RayDescriptor, RayHitResult } from "./scene-graph.js";

export type {
  BinaryInput,
  Mat4Like,
  OperationResult,
  RayDescriptor,
  RayHitResult,
  RefusalRecord,
};

export declare const HELPER_ISOLATION_CONTRACT: Readonly<{
  readonly depthWrite: false;
  readonly depthTest: false;
  readonly bloomContribution: false;
  readonly pickable: false;
  readonly passStage: "post-tonemap-overlay";
  readonly blendMode: "alpha";
}>;

export declare const REQUIRED_GPU_RESOURCE_KEYS: readonly [
  "buffers",
  "textures",
  "framebuffers",
  "renderbuffers",
  "vertexArrays",
  "pipelines",
  "programs",
];

export interface DevtoolsAdapterVerbatim {
  readonly isFallbackAdapter?: boolean;
  readonly vendor?: string;
  readonly architecture?: string;
  readonly device?: string;
  readonly description?: string;
  readonly renderer?: string;
  readonly unmaskedRenderer?: string;
  readonly unmaskedVendor?: string;
  readonly name?: string;
  readonly driver?: string;
}

export interface DevtoolsAdapterClassification {
  readonly adapterClass: "hardware" | "software" | "unknown";
  readonly isHardware: boolean;
  readonly matchedSignature: string | null;
}

export declare function canonicalJson(value: unknown): string;
export declare function computeStateDigest(state: unknown): string;
export declare function classifyAdapter(
  adapterVerbatim: DevtoolsAdapterVerbatim | null | undefined,
): DevtoolsAdapterClassification;

export declare class DebugHelperOverlay {
  constructor(options?: Readonly<Record<string, unknown>>);
  addHelper(kind: string, spec?: Readonly<Record<string, unknown>>): string;
  addAxes(spec?: Readonly<Record<string, unknown>>): string;
  addGrid(spec?: Readonly<Record<string, unknown>>): string;
  addBounds(spec?: Readonly<Record<string, unknown>>): string;
  addCameraFrustum(spec?: Readonly<Record<string, unknown>>): string;
  addLightIcon(spec?: Readonly<Record<string, unknown>>): string;
  addSkeleton(spec?: Readonly<Record<string, unknown>>): string;
  removeHelper(id: string): boolean;
  setHelperEnabled(id: string, enabled: boolean): boolean;
  setVisible(visible: boolean): void;
  clear(): void;
  listHelpers(): readonly Readonly<Record<string, unknown>>[];
  buildBatch(): Readonly<Record<string, unknown>>;
  filterPickCandidates<T extends Readonly<Record<string, unknown>>>(candidates: readonly T[]): T[];
  pickRayThroughOverlay(
    ray: RayDescriptor,
    sceneObjects: readonly Readonly<Record<string, unknown>>[],
    intersectFn: (ray: RayDescriptor, obj: Readonly<Record<string, unknown>>) => RayHitResult | null,
  ): RayHitResult | null;
  compositeOverlay(
    frameBuffers: Readonly<Record<string, unknown>>,
    viewProjectionMatrix: Mat4Like,
  ): Readonly<Record<string, unknown>>;
  static verifyIsolation(
    baselineFrame: Readonly<Record<string, unknown>>,
    overlayFrame: Readonly<Record<string, unknown>>,
    pickResult?: Readonly<Record<string, unknown>> | null,
  ): OperationResult;
}

export declare class TransformGizmoController {
  readonly activeDrag: Readonly<Record<string, unknown>> | null;
  constructor(options?: Readonly<Record<string, unknown>>);
  setMode(mode: "translate" | "rotate" | "scale"): void;
  setSpace(space: "world" | "local"): void;
  beginDrag(
    objectId: string,
    scene: JenevelleSceneInstance | Readonly<Record<string, unknown>>,
    options?: Readonly<Record<string, unknown>>,
  ): OperationResult;
  updateDrag(
    dragDelta: Readonly<Record<string, unknown>>,
    scene: JenevelleSceneInstance | Readonly<Record<string, unknown>>,
  ): OperationResult;
  commitDrag(scene: JenevelleSceneInstance | Readonly<Record<string, unknown>>): OperationResult;
  cancelDrag(scene: JenevelleSceneInstance | Readonly<Record<string, unknown>>): OperationResult;
}

export declare class LiveSceneInspector {
  readonly lastSnapshot: Readonly<Record<string, unknown>> | null;
  readonly refusedMutations: readonly Readonly<Record<string, unknown>>[];
  constructor(runtime?: JenevelleRuntimeInstance | Readonly<Record<string, unknown>> | null);
  captureSnapshot(runtime?: JenevelleRuntimeInstance | Readonly<Record<string, unknown>> | null): Readonly<Record<string, unknown>>;
  mutateResource(
    handle: string | Readonly<Record<string, unknown>>,
    mutation: Readonly<Record<string, unknown>>,
    runtime?: JenevelleRuntimeInstance | Readonly<Record<string, unknown>> | null,
  ): OperationResult;
  refreshAfterRestore(runtime?: JenevelleRuntimeInstance | Readonly<Record<string, unknown>> | null): Readonly<Record<string, unknown>>;
}

export declare class ReplayDiagnosticsEngine {
  constructor(options?: Readonly<Record<string, unknown>>);
  reset(initialCheckpoint?: Readonly<Record<string, unknown>> | null): void;
  record(entry: Readonly<Record<string, unknown>>): Readonly<Record<string, unknown>>;
  getLog(): readonly Readonly<Record<string, unknown>>[];
  exportBundle(): Readonly<Record<string, unknown>>;
  replay(
    log: readonly Readonly<Record<string, unknown>>[],
    applyFn: (entry: Readonly<Record<string, unknown>>) => Readonly<Record<string, unknown>>,
    options?: Readonly<Record<string, unknown>>,
  ): Readonly<Record<string, unknown>>;
  diffReplay(
    recordedLog: readonly Readonly<Record<string, unknown>>[],
    candidateLog: readonly Readonly<Record<string, unknown>>[],
  ): Readonly<Record<string, unknown>>;
  static diffReplay(
    recordedLog: readonly Readonly<Record<string, unknown>>[],
    candidateLog: readonly Readonly<Record<string, unknown>>[],
  ): Readonly<Record<string, unknown>>;
}

export declare class ProvenanceReceiptBuilder {
  static computeModuleDigests(
    moduleSources: Readonly<Record<string, string | BinaryInput>>,
  ): Readonly<Record<string, string>>;
  static computeMedian(values: readonly number[]): number;
  static build(input?: Readonly<Record<string, unknown>>): Readonly<Record<string, unknown>>;
  build(input?: Readonly<Record<string, unknown>>): Readonly<Record<string, unknown>>;
  static verifyModuleDigests(
    receipt: Readonly<Record<string, unknown>>,
    currentSources: Readonly<Record<string, string | BinaryInput>>,
  ): OperationResult;
  verifyModuleDigests(
    receipt: Readonly<Record<string, unknown>>,
    currentSources: Readonly<Record<string, string | BinaryInput>>,
  ): OperationResult;
  static validateDisposeHygiene(receiptOrCounts: Readonly<Record<string, unknown>>): OperationResult;
  validateDisposeHygiene(receiptOrCounts: Readonly<Record<string, unknown>>): OperationResult;
  static validateHardwareReceipt(
    receipt: Readonly<Record<string, unknown>>,
    options?: Readonly<Record<string, unknown>>,
  ): OperationResult;
  validateHardwareReceipt(
    receipt: Readonly<Record<string, unknown>>,
    options?: Readonly<Record<string, unknown>>,
  ): OperationResult;
}

export declare class LikeForLikeComparator {
  static compareReferenceEngines(
    leftReceipt: Readonly<Record<string, unknown>>,
    rightReceipt: Readonly<Record<string, unknown>>,
    options?: Readonly<Record<string, unknown>>,
  ): OperationResult;
  compareReferenceEngines(
    leftReceipt: Readonly<Record<string, unknown>>,
    rightReceipt: Readonly<Record<string, unknown>>,
    options?: Readonly<Record<string, unknown>>,
  ): OperationResult;
}
