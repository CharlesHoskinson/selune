// Strict TypeScript declarations for `@jenevelle/runtime/scene` (`./scene-graph.mjs`).
// Declares only the exact runtime exports of `./scene-graph.mjs` with zero untyped escapes.

import type {
  Mat4Like,
  ProjectedPoint,
  QuatLike,
  Vec2Tuple,
  Vec3Like,
  Vec3Tuple,
} from "./math-entry.js";
import type {
  AabbBounds,
  GraphicsBackendKind,
  OperationResult,
  RefusalRecord,
  SceneEditOperation,
} from "./moonbit-bridge.js";

export type {
  AabbBounds,
  GraphicsBackendKind,
  Mat4Like,
  OperationResult,
  ProjectedPoint,
  QuatLike,
  RefusalRecord,
  SceneEditOperation,
  Vec2Tuple,
  Vec3Like,
  Vec3Tuple,
};

export interface WebGL2ContextLike {
  readonly drawingBufferWidth?: number;
  readonly drawingBufferHeight?: number;
  [member: string]: unknown;
}

export interface RationalTick {
  readonly num: number;
  readonly den: number;
}

export type RationalTickInput = RationalTick | number | string;

export interface TrsTransform {
  readonly translation?: Vec3Like;
  readonly rotation?: QuatLike;
  readonly scale?: Vec3Like;
}

export interface RationalClockOptions {
  readonly num?: number | bigint;
  readonly den?: number | bigint;
  readonly paused?: boolean;
}

export interface SceneNodeSpec {
  readonly id?: string;
  readonly parentId?: string | null;
  readonly translation?: Vec3Like;
  readonly rotation?: QuatLike;
  readonly scale?: Vec3Like;
  readonly visible?: boolean;
  readonly layerMask?: number;
  readonly bounds?: AabbBounds;
  readonly lods?: readonly Readonly<Record<string, unknown>>[];
  readonly mesh?: Readonly<Record<string, unknown>> | null;
  readonly metadata?: Readonly<Record<string, unknown>>;
}

export interface CameraProjectionSpec {
  readonly kind?: "perspective" | "orthographic";
  readonly fovYRad?: number;
  readonly fovDeg?: number;
  readonly aspect?: number;
  readonly near: number;
  readonly far: number;
  readonly left?: number;
  readonly right?: number;
  readonly bottom?: number;
  readonly top?: number;
}

export interface RayDescriptor {
  readonly origin: Vec3Tuple | Float32Array;
  readonly direction: Vec3Tuple | Float32Array;
}

export interface RayHitResult {
  readonly hit: boolean;
  readonly distance?: number;
  readonly t?: number;
  readonly point?: Vec3Tuple;
  readonly normal?: Vec3Tuple;
  readonly nodeId?: string;
  readonly triangleIndex?: number;
  readonly uv?: Vec2Tuple;
}

export interface ViewportRect {
  readonly x?: number;
  readonly y?: number;
  readonly width: number;
  readonly height: number;
}

export interface PointerEventDispatcherOptions {
  readonly scene: JenevelleScene;
  readonly raycaster?: JenevelleRaycaster;
  readonly bvh?: DynamicBVH | null;
  readonly rayMask?: number;
  readonly backend?: GraphicsBackendKind;
}

export interface PointerDispatchInput {
  readonly type: string;
  readonly clientX: number;
  readonly clientY: number;
  readonly viewport: ViewportRect;
  readonly viewMatrix: Mat4Like;
  readonly projMatrix: Mat4Like;
  readonly rayMask?: number;
  readonly backend?: GraphicsBackendKind;
}

export { normalMat3FromMat4 } from "./math-entry.js";

export declare function transformPointMat4(p: Vec3Like, m: Mat4Like, out?: Float32Array): Float32Array;
export declare function transformAabbMat4(localBounds: AabbBounds, m: Mat4Like): AabbBounds;
export declare function createProjectionMatrix(
  camera: CameraProjectionSpec,
  backend?: GraphicsBackendKind,
  out?: Float32Array,
): Float32Array;
export declare function projectPointForBackend(
  p: Vec3Like,
  mvp: Mat4Like,
  backend?: GraphicsBackendKind,
  width?: number,
  height?: number,
): ProjectedPoint;
export declare function extractFrustumPlanes(
  viewProj: Mat4Like,
  backend?: GraphicsBackendKind,
): readonly Float32Array[];
export declare function aabbIntersectsFrustum(
  bounds: AabbBounds,
  planes: readonly (Float32Array | readonly number[])[],
): boolean;
export declare function cullSceneForView(
  scene: JenevelleScene,
  viewProj: Mat4Like,
  options?: Readonly<Record<string, unknown>>,
): Readonly<Record<string, unknown>>;
export declare function intersectRayAabb(
  origin: Vec3Like,
  dir: Vec3Like,
  bounds: AabbBounds,
  tMin?: number,
  tMax?: number,
): number | null;
export declare function intersectRayTriangle(
  origin: Vec3Like,
  dir: Vec3Like,
  v0: Vec3Like,
  v1: Vec3Like,
  v2: Vec3Like,
  options?: { readonly cullBackface?: boolean; readonly epsilon?: number },
): RayHitResult | null;
export declare function evaluateSkinnedPositions(
  mesh: Readonly<Record<string, unknown>>,
  skin: Readonly<Record<string, unknown>>,
): Float32Array;
export declare function sortDrawList<T extends Readonly<Record<string, unknown>>>(
  draws: readonly T[],
  cameraPos?: Vec3Like,
  options?: Readonly<Record<string, unknown>>,
): T[];

export declare class RationalClock {
  readonly num: number;
  readonly den: number;
  readonly numBigInt: bigint;
  readonly denBigInt: bigint;
  readonly paused: boolean;
  readonly poseRevision: number;
  readonly stepCount: number;
  constructor(options?: RationalClockOptions);
  sample(posePayload?: Readonly<Record<string, unknown>> | null): Readonly<Record<string, unknown>>;
  pause(): void;
  resume(): void;
  reset(num?: number | bigint, den?: number | bigint): void;
  advance(
    deltaTicks: RationalTickInput,
    poseEvaluator?: ((tick: RationalTick) => Readonly<Record<string, unknown>>) | null,
  ): Readonly<Record<string, unknown>>;
  replay(
    tickSequence: readonly RationalTickInput[],
    poseEvaluator?: ((tick: RationalTick) => Readonly<Record<string, unknown>>) | null,
  ): readonly Readonly<Record<string, unknown>>[];
}

export declare class JenevelleScene {
  readonly revision: number;
  readonly nodeCount: number;
  readonly lastMatrixMulCount: number;
  readonly recomputedNodeIds: readonly string[];
  constructor();
  getLastPerNodeMulCount(nodeId: string): number;
  hasNode(id: string): boolean;
  getNode(id: string): Readonly<Record<string, unknown>> | null;
  getNodeIds(): string[];
  createNode(spec?: SceneNodeSpec): Readonly<Record<string, unknown>>;
  removeNode(id: string, options?: { readonly recursive?: boolean }): OperationResult;
  reparentNode(id: string, parentId: string | null): OperationResult;
  setTransform(id: string, trs?: TrsTransform): OperationResult;
  updateNode(id: string, props?: Readonly<Record<string, unknown>>): OperationResult;
  commitBatch(edits: readonly SceneEditOperation[]): OperationResult;
  updateWorldMatrices(): Readonly<Record<string, unknown>>;
  selectLod(nodeId: string, cameraPos: Vec3Like, viewMask?: number): Readonly<Record<string, unknown>> | null;
  getSnapshot(): Readonly<Record<string, unknown>>;
}

export declare class DynamicBVH {
  readonly primitiveCount: number;
  readonly buildRevision: number;
  readonly buildCount: number;
  readonly refitCount: number;
  constructor(options?: Readonly<Record<string, unknown>>);
  isStale(scene: JenevelleScene): boolean;
  rebuild(scene: JenevelleScene): Readonly<Record<string, unknown>>;
  refit(scene: JenevelleScene): Readonly<Record<string, unknown>>;
  syncWithScene(scene: JenevelleScene, options?: Readonly<Record<string, unknown>>): Readonly<Record<string, unknown>>;
  queryRay(ray: RayDescriptor, options?: Readonly<Record<string, unknown>>): readonly RayHitResult[];
}

export declare class JenevelleRaycaster {
  constructor(options?: Readonly<Record<string, unknown>>);
  static createRay(origin: Vec3Like, direction: Vec3Like): RayDescriptor;
  static rayFromScreen(
    clientX: number,
    clientY: number,
    viewport: ViewportRect,
    viewMatrix: Mat4Like,
    projMatrix: Mat4Like,
    backend?: GraphicsBackendKind,
  ): RayDescriptor;
  intersectSceneExhaustive(
    scene: JenevelleScene,
    ray: RayDescriptor,
    options?: Readonly<Record<string, unknown>>,
  ): readonly RayHitResult[];
  intersectScene(
    scene: JenevelleScene,
    ray: RayDescriptor,
    options?: Readonly<Record<string, unknown>>,
  ): readonly RayHitResult[];
}

export declare class PointerEventDispatcher {
  constructor(options: PointerEventDispatcherOptions);
  on(eventType: string, handler: (event: Readonly<Record<string, unknown>>) => void): () => void;
  off(eventType: string, handler: (event: Readonly<Record<string, unknown>>) => void): void;
  dispatch(input: PointerDispatchInput): readonly Readonly<Record<string, unknown>>[];
}

export declare class WebGLStateCache {
  constructor(gl?: WebGL2ContextLike | null, options?: Readonly<Record<string, unknown>>);
  resetStats(): void;
  getState(): Readonly<Record<string, unknown>>;
  setBlend(enabled: boolean): void;
  setBlendFuncSeparate(srcRgb: number, dstRgb: number, srcAlpha?: number, dstAlpha?: number): void;
  setDepthTest(enabled: boolean): void;
  setDepthWrite(enabled: boolean): void;
  setDepthFunc(func: number): void;
  setCullFace(enabled: boolean, mode?: number | null): void;
  useProgram(program: unknown): void;
  bindVertexArray(vao: unknown): void;
  activeTexture(unit: number): void;
  bindTexture(target: number, texture: unknown, unit?: number | null): void;
  applyDrawState(desc: Readonly<Record<string, unknown>>): void;
  resyncFromDevice(gl?: WebGL2ContextLike | null): Readonly<Record<string, unknown>>;
  detectExternalMutation(gl?: WebGL2ContextLike | null): Readonly<Record<string, unknown>>;
  auditAgainstDevice(gl?: WebGL2ContextLike | null): Readonly<Record<string, unknown>>;
}
