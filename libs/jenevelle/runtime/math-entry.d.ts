// Strict TypeScript declarations for `@jenevelle/runtime/math` (`./math-entry.mjs`).
// Declares only the exact runtime exports of `./math-entry.mjs` with zero untyped escapes.

export type Vec2Tuple = readonly [number, number];
export type Vec3Tuple = readonly [number, number, number];
export type Vec4Tuple = readonly [number, number, number, number];
export type QuatTuple = readonly [number, number, number, number];
export type Vec3Like = Vec3Tuple | Float32Array | readonly number[];
export type Vec4Like = Vec4Tuple | Float32Array | readonly number[];
export type QuatLike = QuatTuple | Float32Array | readonly number[];
export type Mat3Like = Float32Array | readonly number[];
export type Mat4Like = Float32Array | readonly number[];
export type BinaryInput = Uint8Array | ArrayBuffer | ArrayBufferView;

export interface ProjectedPoint {
  readonly x: number;
  readonly y: number;
  readonly z: number;
  readonly w: number;
  readonly ndcX: number;
  readonly ndcY: number;
  readonly ndcZ: number;
  readonly visible: boolean;
}

export interface ProjectedAabb {
  readonly minX: number;
  readonly minY: number;
  readonly maxX: number;
  readonly maxY: number;
  readonly width: number;
  readonly height: number;
  readonly visible: boolean;
}

export declare const SRGB_U8_TO_LINEAR: Float32Array;

export declare function hexToLinearRgb(hex: string | number): [number, number, number];
export declare function mat4Identity(out?: Float32Array): Float32Array;
export declare function mat4Multiply(a: Mat4Like, b: Mat4Like, out?: Float32Array): Float32Array;
export declare function mat4Translate(x: number, y: number, z: number): Float32Array;
export declare function mat4Scale(x: number, y: number, z: number): Float32Array;
export declare function mat4RotateX(rad: number): Float32Array;
export declare function mat4RotateY(rad: number): Float32Array;
export declare function mat4RotateZ(rad: number): Float32Array;
export declare function mat4FromQuat(q: QuatLike, out?: Float32Array): Float32Array;
export declare function mat4FromTRS(
  t: Vec3Like,
  r: QuatLike,
  s: Vec3Like,
  out?: Float32Array,
): Float32Array;
export declare function mat4Perspective(
  fovYRad: number,
  aspect: number,
  near: number,
  far: number,
  out?: Float32Array,
): Float32Array;
export declare function mat4Ortho(
  left: number,
  right: number,
  bottom: number,
  top: number,
  near: number,
  far: number,
  out?: Float32Array,
): Float32Array;
export declare function mat4LookAt(
  eye: Vec3Like,
  target: Vec3Like,
  up?: Vec3Like,
  out?: Float32Array,
): Float32Array;
export declare function mat4Invert(a: Mat4Like, out?: Float32Array): Float32Array;
export declare function normalMat3FromMat4(m: Mat4Like, out?: Float32Array): Float32Array;
export declare function projectPoint(
  p: Vec3Like,
  mvp: Mat4Like,
  width?: number,
  height?: number,
): ProjectedPoint;
export declare function projectLocalAabb(
  min: Vec3Like,
  max: Vec3Like,
  mvp: Mat4Like,
  width?: number,
  height?: number,
): ProjectedAabb;
export declare function float32ToFloat16(val: number): number;
export declare function float32ToFloat16Array(src: Float32Array | readonly number[]): Uint16Array;
export declare function toRationalStr(value: number, decimals?: number): string;
export declare function sha256HexSync(data: string | BinaryInput): string;
export declare function sha256Hex(data: string | BinaryInput): Promise<string>;
