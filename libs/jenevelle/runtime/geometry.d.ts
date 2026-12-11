// Strict TypeScript declarations for `@jenevelle/runtime/geometry` (`./geometry.mjs`).
// Declares only the exact runtime exports of `./geometry.mjs` with zero untyped escapes.

import type { Mat4Like, Vec3Like, Vec3Tuple, Vec4Like } from "./math-entry.js";
import type { AabbBounds, OperationResult, RefusalRecord } from "./moonbit-bridge.js";
import type { WebGL2ContextLike } from "./scene-graph.js";

export type {
  AabbBounds,
  Mat4Like,
  OperationResult,
  RefusalRecord,
  Vec3Like,
  Vec3Tuple,
  Vec4Like,
  WebGL2ContextLike,
};

export type InstancedRenderPassName =
  | "color"
  | "shadow"
  | "prepass"
  | "reflection"
  | "velocity";

export interface VertexComponentTypeSpec {
  readonly name: string;
  readonly glEnum: number;
  readonly bytes: number;
}

export interface VertexAttributeLayout {
  readonly name: string;
  readonly componentType: string | number;
  readonly components: number;
  readonly byteOffset: number;
  readonly byteStride?: number;
  readonly normalized?: boolean;
  readonly divisor?: number;
}

export interface ProceduralGeometryData {
  readonly positions: Float32Array;
  readonly normals: Float32Array;
  readonly uvs: Float32Array;
  readonly indices: Uint16Array | Uint32Array;
  readonly vertexCount: number;
  readonly indexCount: number;
  readonly bounds?: AabbBounds;
}

export interface Curve3Like {
  getPoint(t: number): Vec3Tuple;
  getTangent(t: number): Vec3Tuple;
  getPoints(divisions?: number): Vec3Tuple[];
}

export interface ParallelTransportFrames {
  readonly tangents: readonly Vec3Tuple[];
  readonly normals: readonly Vec3Tuple[];
  readonly binormals: readonly Vec3Tuple[];
}

export declare const DEFAULT_MAX_PROCEDURAL_VERTICES: number;
export declare const INSTANCED_RENDER_PASSES: readonly InstancedRenderPassName[];
export declare const VERTEX_COMPONENT_TYPES: Readonly<Record<string, VertexComponentTypeSpec>>;

export declare function validateVertexLayout(
  layout: readonly VertexAttributeLayout[],
  vertexCount: number,
  bufferByteLength: number,
  options?: Readonly<Record<string, unknown>>,
): OperationResult;

export declare class InstancedMesh {
  readonly revision: number;
  readonly totalCount: number;
  readonly visibleCount: number;
  readonly instanceIds: readonly string[];
  readonly transformBufferHandle: unknown;
  readonly colorBufferHandle: unknown;
  readonly idBufferHandle: unknown;
  constructor(options?: Readonly<Record<string, unknown>>);
  addInstance(spec?: Readonly<Record<string, unknown>>): string;
  removeInstance(instanceId: string): boolean;
  setVisible(instanceId: string, visible: boolean): boolean;
  isVisible(instanceId: string): boolean;
  setTransform(instanceId: string, mat4: Mat4Like): boolean;
  getTransform(instanceId: string): Float32Array | null;
  setColor(instanceId: string, rgba: Vec4Like): boolean;
  getColor(instanceId: string): Float32Array | null;
  compactVisible(): Readonly<Record<string, unknown>>;
  getSlotForInstanceId(instanceId: string): number;
  getInstanceIdForSlot(slot: number): string | null;
  getVisibleInstances(): readonly Readonly<Record<string, unknown>>[];
  validateInstanceLayouts(): OperationResult;
  buildPassDrawDescriptor(
    passName: InstancedRenderPassName,
    options?: Readonly<Record<string, unknown>>,
  ): Readonly<Record<string, unknown>>;
  buildAllPassDrawDescriptors(
    options?: Readonly<Record<string, unknown>>,
  ): Readonly<Record<InstancedRenderPassName, Readonly<Record<string, unknown>>>>;
}

export declare class BatchedMesh {
  readonly revision: number;
  readonly vertexCount: number;
  readonly indexCount: number;
  readonly vertexArena: Float32Array;
  readonly indexArena: Uint32Array;
  constructor(options?: Readonly<Record<string, unknown>>);
  addMesh(
    mesh: ProceduralGeometryData | Readonly<Record<string, unknown>>,
    options?: Readonly<Record<string, unknown>>,
  ): OperationResult;
  removeRange(sourceId: string): boolean;
  removeMesh(sourceId: string): boolean;
  setRangeVisible(sourceId: string, visible: boolean): boolean;
  getRange(sourceId: string): Readonly<Record<string, unknown>> | null;
  getVisibleRanges(): readonly Readonly<Record<string, unknown>>[];
  buildMultiDrawArrays(): Readonly<Record<string, unknown>>;
  execute(gl: WebGL2ContextLike, options?: Readonly<Record<string, unknown>>): Readonly<Record<string, unknown>>;
}

export declare function createPlaneGeometry(options?: Readonly<Record<string, unknown>>): ProceduralGeometryData;
export declare function createBoxGeometry(options?: Readonly<Record<string, unknown>>): ProceduralGeometryData;
export declare function createSphereGeometry(options?: Readonly<Record<string, unknown>>): ProceduralGeometryData;
export declare function createCylinderGeometry(options?: Readonly<Record<string, unknown>>): ProceduralGeometryData;
export declare function createConeGeometry(options?: Readonly<Record<string, unknown>>): ProceduralGeometryData;
export declare function createTorusGeometry(options?: Readonly<Record<string, unknown>>): ProceduralGeometryData;

export declare class LineCurve3 implements Curve3Like {
  constructor(v1: Vec3Like, v2: Vec3Like);
  getPoint(t: number): Vec3Tuple;
  getTangent(t?: number): Vec3Tuple;
  getPoints(divisions?: number): Vec3Tuple[];
}

export declare class CubicBezierCurve3 implements Curve3Like {
  constructor(v0: Vec3Like, v1: Vec3Like, v2: Vec3Like, v3: Vec3Like);
  getPoint(t: number): Vec3Tuple;
  getTangent(t: number): Vec3Tuple;
  getPoints(divisions?: number): Vec3Tuple[];
}

export declare class CatmullRomCurve3 implements Curve3Like {
  constructor(points: readonly Vec3Like[], options?: Readonly<Record<string, unknown>>);
  getPoint(t: number): Vec3Tuple;
  getTangent(t: number): Vec3Tuple;
  getPoints(divisions?: number): Vec3Tuple[];
}

export declare function computeParallelTransportFrames(
  curve: Curve3Like,
  segments?: number,
  closed?: boolean,
): ParallelTransportFrames;
export declare function createTubeGeometry(
  curve: Curve3Like,
  opts?: Readonly<Record<string, unknown>>,
): ProceduralGeometryData;
export declare function buildWideLineQuadData(
  segments: readonly Readonly<Record<string, unknown>>[],
  opts?: Readonly<Record<string, unknown>>,
): Readonly<Record<string, unknown>>;

export declare class Line2Geometry {
  readonly segmentCount: number;
  constructor(options?: Readonly<Record<string, unknown>>);
  setPolyline(points: readonly Vec3Like[]): void;
  setSegments(segments: readonly Readonly<Record<string, unknown>>[]): void;
  setColors(colors: readonly Vec4Like[]): void;
  getInstanceBuffers(): Readonly<Record<string, unknown>>;
  buildQuadData(opts?: Readonly<Record<string, unknown>>): Readonly<Record<string, unknown>>;
}

export declare function createEdgesGeometry(
  mesh: ProceduralGeometryData | Readonly<Record<string, unknown>>,
  creaseAngleDeg?: number,
): Readonly<Record<string, unknown>>;
