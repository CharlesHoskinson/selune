// Strict TypeScript declarations for `@jenevelle/runtime/shaders` (`./shader-node-ir.mjs`).
// Declares only the exact runtime exports of `./shader-node-ir.mjs` with zero untyped escapes.

import type {
  OperationResult,
  RefusalRecord,
  ShaderFunctionDescriptor,
  ShaderHookBinding,
  ShaderNodeDescriptor,
  ShaderNodeGraphJson,
  ShaderStageName,
  ShaderValueType,
} from "./moonbit-bridge.js";
import type { WebGL2ContextLike } from "./scene-graph.js";

export type {
  OperationResult,
  RefusalRecord,
  ShaderFunctionDescriptor,
  ShaderHookBinding,
  ShaderNodeDescriptor,
  ShaderNodeGraphJson,
  ShaderStageName,
  ShaderValueType,
  WebGL2ContextLike,
};

export declare const SHADER_TYPES: readonly ShaderValueType[];
export declare const SHADER_STAGES: readonly ShaderStageName[];
export declare const SHADER_SLOT_HOOKS: Readonly<
  Record<
    string,
    Readonly<{
      readonly slot: string;
      readonly stage: ShaderStageName;
      readonly type: ShaderValueType;
      readonly allowSrgbEncode: boolean;
    }>
  >
>;
export declare const DEFAULT_NODE_GRAPH_LIMITS: Readonly<{
  readonly maxFragmentTextureUnits: number;
  readonly maxVertexTextureUnits: number;
  readonly maxComputeTextureUnits: number;
  readonly maxLoopIterations: number;
}>;

export interface SpecularAndCreviceMetricsOptions {
  readonly specularPeak?: number;
  readonly referenceSpecularPeak?: number;
  readonly specularTolerance?: number;
  readonly openPlaneOcclusion?: number;
  readonly creviceOcclusion?: number;
  readonly minCreviceContrastRatio?: number;
}

export declare function detectScaffoldStub(
  source: string,
  options?: Readonly<Record<string, unknown>>,
): Readonly<Record<string, unknown>>;
export declare function verifyShaderSourceDigest(
  source: string,
  expectedSha256: string,
  options?: Readonly<Record<string, unknown>>,
): OperationResult;
export declare function evaluateSpecularAndCreviceMetrics(
  options?: SpecularAndCreviceMetricsOptions,
): OperationResult;
export declare function computeGraphDigest(graphOrJson: ShaderNodeGraph | ShaderNodeGraphJson): string;
export declare function validateNodeGraph(
  graphOrJson: ShaderNodeGraph | ShaderNodeGraphJson,
  limits?: Partial<typeof DEFAULT_NODE_GRAPH_LIMITS>,
): OperationResult;
export declare function lowerNodeGraphDual(
  graphOrJson: ShaderNodeGraph | ShaderNodeGraphJson,
  options?: Readonly<Record<string, unknown>>,
): OperationResult;
export declare function evaluateNodeGraphCpu(
  graphOrJson: ShaderNodeGraph | ShaderNodeGraphJson,
  inputs?: Readonly<Record<string, unknown>>,
  options?: Readonly<Record<string, unknown>>,
): Readonly<Record<string, unknown>>;
export declare function compareBackendOutputs(
  reference: Readonly<Record<string, unknown>> | Float32Array | readonly number[],
  candidate: Readonly<Record<string, unknown>> | Float32Array | readonly number[],
  tolerance?: number,
): OperationResult;
export declare function createInstrumentedWebGL2CompilerProxy(gl: WebGL2ContextLike): Readonly<Record<string, unknown>>;

export declare class ShaderSourceGate {
  constructor(options?: Readonly<Record<string, unknown>>);
  register(programId: string, expectedDigestOrSpec: string | Readonly<Record<string, unknown>>): void;
  registerFromSource(
    programId: string,
    source: string,
    meta?: Readonly<Record<string, unknown>>,
  ): string;
  getExpectedDigest(programId: string): string | null;
  detectScaffoldStub(source: string, options?: Readonly<Record<string, unknown>>): Readonly<Record<string, unknown>>;
  verify(programId: string, source: string, options?: Readonly<Record<string, unknown>>): OperationResult;
  verifySource(programId: string, source: string, options?: Readonly<Record<string, unknown>>): OperationResult;
  getVerifiedDigests(): Readonly<Record<string, string>>;
}

export declare class ShaderNodeGraph {
  constructor(name?: string, options?: Readonly<Record<string, unknown>>);
  addNode(node: ShaderNodeDescriptor): string;
  stageInput(name: string, type: ShaderValueType, stage?: ShaderStageName, opts?: Readonly<Record<string, unknown>>): string;
  uniformInput(name: string, type: ShaderValueType, opts?: Readonly<Record<string, unknown>>): string;
  paramRef(name: string, type: ShaderValueType, opts?: Readonly<Record<string, unknown>>): string;
  texture2d(name: string, unitIndex: number, opts?: Readonly<Record<string, unknown>>): string;
  add(lhs: string | number, rhs: string | number, type?: ShaderValueType, opts?: Readonly<Record<string, unknown>>): string;
  sub(lhs: string | number, rhs: string | number, type?: ShaderValueType, opts?: Readonly<Record<string, unknown>>): string;
  mul(lhs: string | number, rhs: string | number, type?: ShaderValueType, opts?: Readonly<Record<string, unknown>>): string;
  matMul(matNode: string, rhsNode: string, type?: ShaderValueType, opts?: Readonly<Record<string, unknown>>): string;
  div(lhs: string | number, rhs: string | number, type?: ShaderValueType, opts?: Readonly<Record<string, unknown>>): string;
  neg(src: string, type?: ShaderValueType, opts?: Readonly<Record<string, unknown>>): string;
  abs(src: string, type?: ShaderValueType, opts?: Readonly<Record<string, unknown>>): string;
  sin(src: string, type?: ShaderValueType, opts?: Readonly<Record<string, unknown>>): string;
  cos(src: string, type?: ShaderValueType, opts?: Readonly<Record<string, unknown>>): string;
  sqrt(src: string, type?: ShaderValueType, opts?: Readonly<Record<string, unknown>>): string;
  normalize(src: string, type?: ShaderValueType, opts?: Readonly<Record<string, unknown>>): string;
  length(src: string, opts?: Readonly<Record<string, unknown>>): string;
  dot(lhs: string, rhs: string, opts?: Readonly<Record<string, unknown>>): string;
  cross(lhs: string, rhs: string, opts?: Readonly<Record<string, unknown>>): string;
  min(lhs: string | number, rhs: string | number, type?: ShaderValueType, opts?: Readonly<Record<string, unknown>>): string;
  max(lhs: string | number, rhs: string | number, type?: ShaderValueType, opts?: Readonly<Record<string, unknown>>): string;
  pow(base: string | number, exp: string | number, type?: ShaderValueType, opts?: Readonly<Record<string, unknown>>): string;
  clamp(val: string | number, lo: string | number, hi: string | number, type?: ShaderValueType, opts?: Readonly<Record<string, unknown>>): string;
  mix(a: string | number, b: string | number, t: string | number, type?: ShaderValueType, opts?: Readonly<Record<string, unknown>>): string;
  vec2(...rawArgs: (string | number | Readonly<Record<string, unknown>>)[]): string;
  vec3(...rawArgs: (string | number | Readonly<Record<string, unknown>>)[]): string;
  vec4(...rawArgs: (string | number | Readonly<Record<string, unknown>>)[]): string;
  swizzle(src: string, components: string, opts?: Readonly<Record<string, unknown>>): string;
  sample2d(samplerNode: string, uvNode: string, opts?: Readonly<Record<string, unknown>>): string;
  sample2dLod(samplerNode: string, uvNode: string, lodNode: string | number, opts?: Readonly<Record<string, unknown>>): string;
  dFdx(src: string, opts?: Readonly<Record<string, unknown>>): string;
  dFdy(src: string, opts?: Readonly<Record<string, unknown>>): string;
  linearToSrgb(src: string, opts?: Readonly<Record<string, unknown>>): string;
  srgbToLinear(src: string, opts?: Readonly<Record<string, unknown>>): string;
  lt(lhs: string | number, rhs: string | number, opts?: Readonly<Record<string, unknown>>): string;
  le(lhs: string | number, rhs: string | number, opts?: Readonly<Record<string, unknown>>): string;
  gt(lhs: string | number, rhs: string | number, opts?: Readonly<Record<string, unknown>>): string;
  ge(lhs: string | number, rhs: string | number, opts?: Readonly<Record<string, unknown>>): string;
  eq(lhs: string | number, rhs: string | number, opts?: Readonly<Record<string, unknown>>): string;
  callFunction(
    fnName: string,
    args: readonly (string | number)[],
    returnType?: ShaderValueType,
    opts?: Readonly<Record<string, unknown>>,
  ): string;
  defineFunction(
    spec: ShaderFunctionDescriptor,
    buildCallback: (builder: ShaderNodeGraph) => string,
  ): void;
  bindHook(slot: string, nodeId: string): void;
  addOutput(name: string, nodeId: string, stage?: ShaderStageName): void;
  toJSON(): ShaderNodeGraphJson;
  static fromJSON(json: ShaderNodeGraphJson | string): ShaderNodeGraph;
}

export declare class PipelineVariantCache<TPipeline = unknown> {
  constructor(options?: Readonly<Record<string, unknown>>);
  computeShortHash(descriptor: Readonly<Record<string, unknown>>): string;
  get(descriptor: Readonly<Record<string, unknown>>): TPipeline | undefined;
  set(descriptor: Readonly<Record<string, unknown>>, pipeline: TPipeline): void;
  getOrCreate(
    descriptor: Readonly<Record<string, unknown>>,
    createFn: (descriptor: Readonly<Record<string, unknown>>) => TPipeline,
  ): TPipeline;
  setDeviceGeneration(newGeneration: number): void;
  clear(): void;
  getStats(): Readonly<Record<string, number>>;
}

export declare class AsyncShaderCompiler {
  constructor(options?: Readonly<Record<string, unknown>>);
  warmupVariants(variants?: readonly Readonly<Record<string, unknown>>[]): Promise<Readonly<Record<string, unknown>>>;
  getMetrics(): Readonly<Record<string, unknown>>;
  auditWarmupMetrics(options?: Readonly<Record<string, unknown>>): OperationResult;
}
