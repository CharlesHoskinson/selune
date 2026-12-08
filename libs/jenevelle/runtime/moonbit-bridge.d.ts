// Strict TypeScript declarations for `@jenevelle/runtime/bridge` (`./moonbit-bridge.mjs`).
// Declares only the exact runtime exports of `./moonbit-bridge.mjs` with zero untyped escapes.

import type { BinaryInput, Mat4Like, Vec3Like, Vec3Tuple } from "./math-entry.js";

export type { BinaryInput, Mat4Like, Vec3Like, Vec3Tuple };

export type GraphicsBackendKind = "webgl2" | "webgpu";
export type ShaderValueType =
  | "float"
  | "int"
  | "uint"
  | "bool"
  | "vec2"
  | "vec3"
  | "vec4"
  | "mat4"
  | "texture2d";
export type ShaderStageName = "vertex" | "fragment" | "compute";

export interface AabbBounds {
  readonly min: Vec3Tuple | Float32Array;
  readonly max: Vec3Tuple | Float32Array;
}

export interface RefusalOptions {
  readonly requirement?: string | null;
  readonly details?: Readonly<Record<string, unknown>> | null;
}

export interface RefusalRecord {
  readonly ok: false;
  readonly refused?: true;
  readonly code: string;
  readonly requirement?: string | null;
  readonly message?: string;
  readonly details?: Readonly<Record<string, unknown>> | null;
  readonly missing?: readonly string[];
  readonly invalid?: readonly string[];
  readonly gpuCallsPermitted?: 0;
}

export type OperationResult<T extends object = Record<string, unknown>> =
  | ({ readonly ok: true } & T)
  | RefusalRecord;

export declare const MOONBIT_BRIDGE_VERSION: string;

export interface EmitProductionShaderOptions {
  readonly variantId: number;
  readonly passKind: number;
  readonly flags?: number;
  readonly alphaMode?: number;
  readonly doubleSided?: boolean;
  readonly skinned?: boolean;
  readonly morphed?: boolean;
  readonly instanced?: boolean;
  readonly enableClipPlane?: boolean;
  readonly packAoInMrR?: boolean;
  readonly packSheenRoughInA?: boolean;
  readonly packSpecularFactorInA?: boolean;
}

export interface EmitPostfxBundleOptions {
  readonly hdrEnabled: boolean;
  readonly formatCode: number;
}

export interface VerifyShaderDigestOptions {
  readonly source: string;
  readonly expectedSha256: string;
}

export interface ShaderNodeDescriptor {
  readonly id?: string;
  readonly op: string;
  readonly stage?: ShaderStageName;
  readonly type?: ShaderValueType;
  readonly [key: string]: unknown;
}

export interface ShaderHookBinding {
  readonly slot: string;
  readonly nodeId: string;
}

export interface ShaderFunctionDescriptor {
  readonly name: string;
  readonly params?: readonly Readonly<Record<string, unknown>>[];
  readonly returnType?: ShaderValueType;
  readonly body?: readonly ShaderNodeDescriptor[];
  readonly [key: string]: unknown;
}

export interface ShaderNodeGraphJson {
  readonly name?: string;
  readonly nodes: readonly ShaderNodeDescriptor[];
  readonly hooks?: readonly ShaderHookBinding[] | Readonly<Record<string, string>>;
  readonly functions?: readonly ShaderFunctionDescriptor[];
  readonly outputs?: readonly Readonly<Record<string, unknown>>[];
  readonly [key: string]: unknown;
}

export interface ValidateAndLowerNodeIROptions {
  readonly graph?: ShaderNodeGraphJson;
  readonly name?: string;
  readonly nodes?: readonly ShaderNodeDescriptor[];
  readonly hooks?: readonly ShaderHookBinding[];
  readonly functions?: readonly ShaderFunctionDescriptor[];
  readonly baseFragmentTextureUnits?: number;
  readonly fragmentUnitLimit?: number;
  readonly cpuInputs?: Readonly<Record<string, unknown>>;
  readonly backend?: GraphicsBackendKind;
  readonly options?: Readonly<Record<string, unknown>>;
}

export interface ValidateMultiStageUnitsOptions {
  readonly fragUnits: number;
  readonly vertUnits: number;
  readonly maxFrag: number;
  readonly maxVert: number;
  readonly maxCombined: number;
  readonly hasAo: boolean;
  readonly hasTransmissionCopy: boolean;
}

export interface LightDescriptor {
  readonly kind?: "directional" | "point" | "spot" | number;
  readonly position?: Vec3Like;
  readonly direction?: Vec3Like;
  readonly color?: Vec3Like;
  readonly intensity?: number;
  readonly range?: number;
  readonly innerConeCos?: number;
  readonly outerConeCos?: number;
  readonly castsShadow?: boolean;
  readonly shadowLayer?: number;
  readonly [key: string]: unknown;
}

export interface PackLights5152Options {
  readonly lights: readonly LightDescriptor[];
  readonly backend?: GraphicsBackendKind;
  readonly activeGeneration?: number;
  readonly ownerGeneration?: number;
}

export interface CanonicalPointFalloffOptions {
  readonly distance: number;
  readonly range: number;
}

export interface PlanShadowBudgetOptions {
  readonly lights: readonly LightDescriptor[];
  readonly backend: GraphicsBackendKind;
  readonly maxShadowLayers?: number;
  readonly maxShadowMapResolution?: number;
  readonly maxShadowBytes?: number;
  readonly csm?: Readonly<Record<string, unknown>>;
  readonly camera?: Readonly<Record<string, unknown>>;
  readonly casters?: readonly Readonly<Record<string, unknown>>[];
  readonly sceneBounds?: AabbBounds;
  readonly poseSampleNum?: number;
  readonly poseSampleDen?: number;
  readonly lightDirection?: Vec3Like | Readonly<Record<string, number>>;
  readonly activeGeneration?: number;
  readonly ownerGeneration?: number;
}

export interface AdmitGlbAssetOptions {
  readonly glbBytes: BinaryInput;
}

export interface AdmitGltfAssetOptions {
  readonly gltfJson: string;
  readonly binBytes?: BinaryInput;
}

export interface DecodeRgbeHdrOptions {
  readonly hdrBytes: BinaryInput;
}

export interface ValidatePostGraphOptions {
  readonly graph?: Readonly<Record<string, unknown>>;
  readonly preset?: string;
  readonly backend?: GraphicsBackendKind;
  readonly width?: number;
  readonly height?: number;
  readonly sceneColorFormat?: string;
  readonly presentationFormat?: string;
  readonly temporalJitterEnabled?: boolean;
  readonly jitterOffsetX?: number;
  readonly jitterOffsetY?: number;
  readonly attachments?: readonly Readonly<Record<string, unknown>>[];
  readonly passes?: readonly Readonly<Record<string, unknown>>[];
  readonly extraAttachments?: readonly Readonly<Record<string, unknown>>[];
  readonly customPasses?: readonly Readonly<Record<string, unknown>>[];
  readonly preserveOrder?: boolean;
  readonly enforceJitterCoherence?: boolean;
}

export interface FrameArenaSpan {
  readonly offset: number;
  readonly length: number;
  readonly label?: string;
  readonly [key: string]: unknown;
}

export interface AdmitFrameEnvelopeOptions {
  readonly abiDigest: string;
  readonly frameRev: number;
  readonly expectedGen: number;
  readonly actualGen: number;
  readonly arenaBytes: number;
  readonly spans: readonly FrameArenaSpan[];
  readonly draws?: readonly Readonly<Record<string, unknown>>[];
  readonly frameIndex?: number;
  readonly deviceLive?: boolean;
}

export interface SceneBatchState {
  readonly nodes?: readonly Readonly<Record<string, unknown>>[];
  readonly revision?: number;
  readonly [key: string]: unknown;
}

export interface SceneEditOperation {
  readonly op: string;
  readonly id?: string;
  readonly parentId?: string | null;
  readonly [key: string]: unknown;
}

export interface ApplySceneEditBatchOptions {
  readonly state: SceneBatchState;
  readonly edits: readonly SceneEditOperation[];
}

export interface CullViewProjectionRecord {
  readonly matrix: Mat4Like;
  readonly backend?: GraphicsBackendKind;
  readonly activeLayerMask?: number;
}

export interface CullCandidateDescriptor {
  readonly id?: string;
  readonly bounds?: AabbBounds;
  readonly min?: Vec3Like;
  readonly max?: Vec3Like;
  readonly layerMask?: number;
  readonly transparent?: boolean;
  readonly sortKey?: number;
  readonly [key: string]: unknown;
}

export interface CullAndSortDrawsOptions {
  readonly viewProj: Mat4Like | CullViewProjectionRecord;
  readonly candidates: readonly CullCandidateDescriptor[];
  readonly backend?: GraphicsBackendKind;
  readonly activeLayerMask?: number;
}

export interface ClassifyBridgeAdapterOptions {
  readonly vendor: string;
  readonly arch: string;
  readonly desc: string;
  readonly isFallback: boolean;
  readonly shadedOk: boolean;
}

export interface LightAbiConstantsRecord {
  readonly [key: string]: string | number | boolean;
}

export interface DecodeGlbPayloadOptions {
  readonly bytes?: BinaryInput;
  readonly glbBytes?: BinaryInput;
}

export interface DecodeGltfPayloadOptions {
  readonly gltfJson: string;
  readonly binBytes?: BinaryInput;
}

export interface DecodedGltfBufferView {
  readonly index: number;
  readonly bufferIndex: number;
  readonly byteLength: number;
  readonly byteStride: number;
  readonly wasMeshoptDecoded: boolean;
  readonly dataB64: string;
  readonly data: Uint8Array;
}

export interface DecodedGltfMorphTarget {
  readonly positionDeltasF32B64: string;
  readonly normalDeltasF32B64: string;
  readonly tangentDeltasF32B64: string;
  readonly positionDeltas: Float32Array;
  readonly normalDeltas: Float32Array;
  readonly tangentDeltas: Float32Array;
}

export interface DecodedGltfPrimitive {
  readonly vertexCount: number;
  readonly indexCount: number;
  readonly triangleCount: number;
  readonly isIndexed: boolean;
  readonly materialIndex: number;
  readonly mode: number;
  readonly isSkinned: boolean;
  readonly boundsMin: Vec3Tuple;
  readonly boundsMax: Vec3Tuple;
  readonly positionsF32B64: string;
  readonly normalsF32B64: string;
  readonly tangentsF32B64: string;
  readonly uv0F32B64: string;
  readonly uv1F32B64: string;
  readonly color0F32B64: string;
  readonly joints0U16B64: string;
  readonly weights0F32B64: string;
  readonly indicesU32B64: string;
  readonly positions: Float32Array;
  readonly normals: Float32Array;
  readonly tangents: Float32Array;
  readonly uv0: Float32Array;
  readonly uv1: Float32Array;
  readonly color0: Float32Array;
  readonly joints0: Uint16Array;
  readonly weights0: Float32Array;
  readonly indices: Uint32Array;
  readonly morphTargets: readonly DecodedGltfMorphTarget[];
}

export interface DecodedGltfMesh {
  readonly name: string;
  readonly defaultMorphWeights: readonly number[];
  readonly defaultMorphWeightsF32B64: string;
  readonly defaultMorphWeightsF32: Float32Array;
  readonly primitives: readonly DecodedGltfPrimitive[];
}

export interface DecodedGltfTrs {
  readonly translation: Vec3Tuple;
  readonly rotation: readonly [number, number, number, number];
  readonly scale: Vec3Tuple;
}

export interface DecodedGltfNode {
  readonly index: number;
  readonly name: string;
  readonly parent: number;
  readonly children: readonly number[];
  readonly mesh: number;
  readonly skin: number;
  readonly light: number;
  readonly hasExplicitMatrix: boolean;
  readonly trs: DecodedGltfTrs;
  readonly matrixF32B64: string;
  readonly matrix: Float32Array;
  readonly morphWeights: readonly number[];
  readonly instanceCount: number;
  readonly instanceTransforms: readonly DecodedGltfTrs[];
  readonly instanceMatricesF32B64: string;
  readonly instanceMatrices: Float32Array;
}

export interface DecodedGltfSkin {
  readonly name: string;
  readonly skeleton: number;
  readonly joints: readonly number[];
  readonly inverseBindMatricesF32B64: string;
  readonly inverseBindMatrices: Float32Array;
}

export interface DecodedGltfAnimSampler {
  readonly interpolation: string;
  readonly strideFloats: number;
  readonly inputTimesF32B64: string;
  readonly outputValuesF32B64: string;
  readonly inputTimes: Float32Array;
  readonly outputValues: Float32Array;
}

export interface DecodedGltfAnimChannel {
  readonly samplerIndex: number;
  readonly targetNode: number;
  readonly path: string;
}

export interface DecodedGltfAnimation {
  readonly clipId: string;
  readonly gltfIndex: number;
  readonly durationSec: number;
  readonly samplerCount: number;
  readonly channelCount: number;
  readonly samplers: readonly DecodedGltfAnimSampler[];
  readonly channels: readonly DecodedGltfAnimChannel[];
}

export interface DecodedGltfImage {
  readonly index: number;
  readonly name: string;
  readonly mimeType: string;
  readonly uri: string;
  readonly bufferView: number;
  readonly byteLength: number;
  readonly dataB64: string;
  readonly data: Uint8Array;
}

export interface DecodedGltfTextureTransform {
  readonly offset: readonly [number, number];
  readonly rotation: number;
  readonly scale: readonly [number, number];
  readonly texCoordOverride: number | null;
}

export interface DecodedGltfTextureRef {
  readonly textureIndex: number;
  readonly texCoord: number;
  readonly baseTexCoord: number;
  readonly transform: DecodedGltfTextureTransform | null;
}

export interface DecodedGltfClearcoatMaterial {
  readonly factor: number;
  readonly texture: DecodedGltfTextureRef | null;
  readonly roughnessFactor: number;
  readonly roughnessTexture: DecodedGltfTextureRef | null;
  readonly normalTexture: DecodedGltfTextureRef | null;
  readonly normalScale: number;
}

export interface DecodedGltfSheenMaterial {
  readonly colorFactor: Vec3Tuple;
  readonly colorTexture: DecodedGltfTextureRef | null;
  readonly roughnessFactor: number;
  readonly roughnessTexture: DecodedGltfTextureRef | null;
}

export interface DecodedGltfSpecularMaterial {
  readonly factor: number;
  readonly texture: DecodedGltfTextureRef | null;
  readonly colorFactor: Vec3Tuple;
  readonly colorTexture: DecodedGltfTextureRef | null;
}

export interface DecodedGltfTransmissionMaterial {
  readonly factor: number;
  readonly texture: DecodedGltfTextureRef | null;
}

export interface DecodedGltfVolumeMaterial {
  readonly thicknessFactor: number;
  readonly thicknessTexture: DecodedGltfTextureRef | null;
  readonly attenuationDistance: number;
  readonly attenuationColor: Vec3Tuple;
}

export interface DecodedGltfMaterial {
  readonly index: number;
  readonly name: string;
  readonly baseColor: readonly [number, number, number, number];
  readonly metallicFactor: number;
  readonly roughnessFactor: number;
  readonly baseColorTexture: DecodedGltfTextureRef | null;
  readonly metallicRoughnessTexture: DecodedGltfTextureRef | null;
  readonly normalTexture: DecodedGltfTextureRef | null;
  readonly normalScale: number;
  readonly occlusionTexture: DecodedGltfTextureRef | null;
  readonly occlusionStrength: number;
  readonly emissiveFactor: Vec3Tuple;
  readonly emissiveTexture: DecodedGltfTextureRef | null;
  readonly emissiveStrength: number;
  readonly alphaMode: string;
  readonly alphaCutoff: number;
  readonly doubleSided: boolean;
  readonly unlit: boolean;
  readonly ior: number;
  readonly hasClearcoat: boolean;
  readonly hasSheen: boolean;
  readonly hasSpecular: boolean;
  readonly hasTransmission: boolean;
  readonly hasVolume: boolean;
  readonly clearcoat: DecodedGltfClearcoatMaterial | null;
  readonly sheen: DecodedGltfSheenMaterial | null;
  readonly specular: DecodedGltfSpecularMaterial | null;
  readonly transmission: DecodedGltfTransmissionMaterial | null;
  readonly volume: DecodedGltfVolumeMaterial | null;
}

export interface DecodedGltfTexture {
  readonly index: number;
  readonly name: string;
  readonly sampler: number;
  readonly baseSource: number;
  readonly webpSource: number;
  readonly avifSource: number;
  readonly basisuSource: number;
  readonly resolvedSource: number;
  readonly resolvedSourceKind: string;
}

export interface DecodedGltfSampler {
  readonly index: number;
  readonly magFilter: number;
  readonly minFilter: number;
  readonly wrapS: number;
  readonly wrapT: number;
}

export interface DecodedGltfLight {
  readonly index: number;
  readonly name: string;
  readonly type: string;
  readonly color: Vec3Tuple;
  readonly intensity: number;
  readonly range: number | null;
  readonly innerConeAngle: number;
  readonly outerConeAngle: number;
}

export interface DecodedGltfPayloadData {
  readonly canonicalDigest: string;
  readonly artifactDigest: string;
  readonly profileName: string;
  readonly sceneRevision: number;
  readonly extensionsUsed: readonly string[];
  readonly extensionsRequired: readonly string[];
  readonly rootNodes: readonly number[];
  readonly topologicalOrder: readonly number[];
  readonly nodeCount: number;
  readonly meshCount: number;
  readonly materialCount: number;
  readonly textureCount: number;
  readonly imageCount: number;
  readonly samplerCount: number;
  readonly animationCount: number;
  readonly skinCount: number;
  readonly lightCount: number;
  readonly instanceCount: number;
  readonly totalVertices: number;
  readonly totalTriangles: number;
  readonly bufferViews: readonly DecodedGltfBufferView[];
  readonly meshes: readonly DecodedGltfMesh[];
  readonly nodes: readonly DecodedGltfNode[];
  readonly skins: readonly DecodedGltfSkin[];
  readonly animations: readonly DecodedGltfAnimation[];
  readonly images: readonly DecodedGltfImage[];
  readonly materials: readonly DecodedGltfMaterial[];
  readonly textures: readonly DecodedGltfTexture[];
  readonly samplers: readonly DecodedGltfSampler[];
  readonly lights: readonly DecodedGltfLight[];
  readonly refusal: null;
}

export interface PinnedProductionShaderDigest {
  readonly variantId: number;
  readonly passKind: number;
  readonly flags: number;
  readonly variantKey: string;
  readonly glslVertexSha256: string;
  readonly glslFragmentSha256: string;
  readonly glslCombinedSha256: string;
  readonly wgslVertexSha256: string;
  readonly wgslFragmentSha256: string;
  readonly wgslCombinedSha256: string;
}

export interface PinnedPostfxShaderDigest {
  readonly variantId: string;
  readonly kind: string;
  readonly enabled: boolean;
  readonly textureBindingCount: number;
  readonly glslSha256: string;
  readonly wgslSha256: string;
  readonly combinedSha256: string;
}

export interface PinnedPostfxToneMapDigest {
  readonly formatCode: number;
  readonly toneMapOperator: string;
  readonly outputEncoding: string;
  readonly glslSha256: string;
  readonly wgslSha256: string;
  readonly combinedSha256: string;
}

export interface PinnedShaderDigestCounts {
  readonly production: number;
  readonly productionBase: number;
  readonly productionDeformed: number;
  readonly postfxHdr: number;
  readonly postfxLdr: number;
}

export interface PinnedShaderDigestManifest {
  readonly schema: "jenevelle-v6-shader-digests/1";
  readonly abiDigest: string;
  readonly bridgeSha256: string;
  readonly counts: PinnedShaderDigestCounts;
  readonly production: Readonly<Record<string, PinnedProductionShaderDigest>>;
  readonly postfx: {
    readonly hdrManifestSha256: string;
    readonly ldrManifestSha256: string;
    readonly hdr: Readonly<Record<string, PinnedPostfxShaderDigest>>;
    readonly ldr: Readonly<Record<string, PinnedPostfxShaderDigest>>;
  };
  readonly postfxToneMapVariants: Readonly<Record<string, PinnedPostfxToneMapDigest>>;
  readonly aliases: Readonly<Record<string, string>>;
}

export type PinnedShaderBackendSpec =
  | "glsl"
  | "webgl2"
  | "glsl_vertex"
  | "glslVertex"
  | "glsl:vs"
  | "webgl2:vs"
  | "glsl_fragment"
  | "glslFragment"
  | "glsl:fs"
  | "webgl2:fs"
  | "glsl_combined"
  | "wgsl"
  | "webgpu"
  | "wgsl_vertex"
  | "wgslVertex"
  | "wgsl:vs"
  | "webgpu:vs"
  | "wgsl_fragment"
  | "wgslFragment"
  | "wgsl:fs"
  | "webgpu:fs"
  | "wgsl_combined"
  | "combined";

export interface VerifyAgainstPinnedManifestOptions {
  readonly key: string;
  readonly backend: PinnedShaderBackendSpec | string;
  readonly source: string;
  readonly stage?: "vertex" | "fragment" | "combined";
  readonly profile?: "hdr" | "ldr";
  readonly formatCode?: number;
  readonly manifest?: PinnedShaderDigestManifest;
}

export interface VerifyAgainstPinnedManifestSuccess {
  readonly ok: true;
  readonly valid: true;
  readonly key: string;
  readonly canonicalKey: string;
  readonly backend: string;
  readonly expectedSha256: string;
  readonly actualSha256: string;
  readonly abiDigest: string;
  readonly bridgeSha256: string;
}

export interface VerifyAgainstPinnedManifestFailure extends RefusalRecord {
  readonly valid: false;
  readonly key?: string;
  readonly canonicalKey?: string;
  readonly backend?: string;
  readonly expectedSha256?: string;
  readonly actualSha256?: string;
}

export type VerifyAgainstPinnedManifestResult =
  | VerifyAgainstPinnedManifestSuccess
  | VerifyAgainstPinnedManifestFailure;

export declare function emitProductionShader(opts: EmitProductionShaderOptions): OperationResult;
export declare function emitPostfxBundle(opts: EmitPostfxBundleOptions): OperationResult;
export declare function verifyShaderDigest(opts: VerifyShaderDigestOptions): OperationResult;
export declare function validateAndLowerNodeIR(opts: ValidateAndLowerNodeIROptions): OperationResult;
export declare function validateMultiStageUnits(opts: ValidateMultiStageUnitsOptions): OperationResult;
export declare function packLights5152(opts: PackLights5152Options): OperationResult;
export declare function canonicalPointFalloff(opts: CanonicalPointFalloffOptions): OperationResult;
export declare function planShadowBudget(opts: PlanShadowBudgetOptions): OperationResult;
export declare function admitGlbAsset(opts: AdmitGlbAssetOptions): OperationResult;
export declare function admitGltfAsset(opts: AdmitGltfAssetOptions): OperationResult;
export declare function decodeGlbPayload(opts: DecodeGlbPayloadOptions): OperationResult<DecodedGltfPayloadData>;
export declare function decodeGltfPayload(opts: DecodeGltfPayloadOptions): OperationResult<DecodedGltfPayloadData>;
export declare function decodeRgbeHdr(opts: DecodeRgbeHdrOptions): OperationResult;
export declare function validatePostGraph(opts: ValidatePostGraphOptions): OperationResult;
export declare function admitFrameEnvelope(opts: AdmitFrameEnvelopeOptions): OperationResult;
export declare function applySceneEditBatch(opts: ApplySceneEditBatchOptions): OperationResult;
export declare function cullAndSortDraws(opts: CullAndSortDrawsOptions): OperationResult;
export declare function classifyAdapter(opts: ClassifyBridgeAdapterOptions): OperationResult;
export declare function getLightAbiConstants(): OperationResult<LightAbiConstantsRecord>;
export declare function loadPinnedShaderDigests(): PinnedShaderDigestManifest;
export declare function verifyAgainstPinnedManifest(opts: VerifyAgainstPinnedManifestOptions): VerifyAgainstPinnedManifestResult;
