// Strict TypeScript declarations for `@jenevelle/runtime` (SWB6-088, SWB6-089).
// Free of untyped escape hatches; structurally compatible with DOM, WebGL2, WebGPU,
// and headless Node consumers under `tsc --noEmit --strict`.

// ============================================================================
// Core Primitives, Structural Host Handles, and Typed Refusal Records
// ============================================================================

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
export type GraphicsBackendKind = "webgl2" | "webgpu";
export type TonemapModeName = "AgX" | "ACES" | "Neutral" | "Reinhard" | "Linear";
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
export type PoseCoherencePassName =
  | "color"
  | "shadow"
  | "prepass"
  | "planarReflection"
  | "velocity"
  | "raycast";
export type InstancedRenderPassName =
  | "color"
  | "shadow"
  | "prepass"
  | "reflection"
  | "velocity";

export interface AabbBounds {
  readonly min: Vec3Tuple | Float32Array;
  readonly max: Vec3Tuple | Float32Array;
}

export interface CanvasLike {
  width: number;
  height: number;
  getContext(contextId: string, options?: Readonly<Record<string, unknown>>): unknown;
}

export interface ElementLike {
  readonly tagName?: string;
  readonly isContentEditable?: boolean;
  getAttribute?(name: string): string | null;
  addEventListener?(
    type: string,
    listener: (event: unknown) => void,
    options?: boolean | Readonly<Record<string, unknown>>,
  ): void;
  removeEventListener?(
    type: string,
    listener: (event: unknown) => void,
    options?: boolean | Readonly<Record<string, unknown>>,
  ): void;
  requestPointerLock?(): void | Promise<void>;
  setPointerCapture?(pointerId: number): void;
  releasePointerCapture?(pointerId: number): void;
  getBoundingClientRect?(): { readonly left: number; readonly top: number; readonly width: number; readonly height: number };
}

export interface AbortSignalLike {
  readonly aborted: boolean;
  readonly reason?: unknown;
  addEventListener?(type: string, listener: () => void, options?: { readonly once?: boolean }): void;
  removeEventListener?(type: string, listener: () => void): void;
}

export interface WebGL2ContextLike {
  readonly drawingBufferWidth?: number;
  readonly drawingBufferHeight?: number;
  [member: string]: unknown;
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

// ============================================================================
// Math Utilities (`./math.mjs` & `@jenevelle/runtime/math`)
// ============================================================================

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

// ============================================================================
// Camera Controller (`./camera-controller.mjs` & `@jenevelle/runtime/controllers`)
// ============================================================================

export declare const DEFAULT_KEY_BINDINGS: Readonly<{
  readonly ArrowLeft: "orbitLeft";
  readonly ArrowRight: "orbitRight";
  readonly ArrowUp: "orbitUp";
  readonly ArrowDown: "orbitDown";
  readonly KeyW: "panForward";
  readonly KeyS: "panBackward";
  readonly KeyA: "panLeft";
  readonly KeyD: "panRight";
  readonly KeyQ: "zoomIn";
  readonly KeyE: "zoomOut";
}>;

export interface OrbitControllerOptions {
  readonly yaw?: number;
  readonly pitch?: number;
  readonly radius?: number;
  readonly minRadius?: number;
  readonly maxRadius?: number;
  readonly minPitch?: number;
  readonly maxPitch?: number;
  readonly target?: Vec3Like;
  readonly fovDeg?: number;
  readonly damping?: number;
  readonly rotateSpeed?: number;
  readonly panSpeed?: number;
  readonly zoomSpeed?: number;
  readonly keyboardOrbitSpeed?: number;
  readonly keyboardPanSpeed?: number;
  readonly keyboardZoomSpeed?: number;
  readonly keyBindings?: Readonly<Record<string, string>>;
  readonly enableKeyboard?: boolean;
  readonly enablePointerLock?: boolean;
}

export interface OrbitTargetPose {
  readonly yaw?: number;
  readonly pitch?: number;
  readonly radius?: number;
  readonly target?: Vec3Like;
}

export interface OrbitCameraState {
  readonly yaw: number;
  readonly pitch: number;
  readonly radius: number;
  readonly target: [number, number, number];
  readonly eye: [number, number, number];
  readonly fovDeg: number;
  readonly settling: boolean;
}

export interface OrbitCameraMatrices {
  readonly eye: [number, number, number];
  readonly target: [number, number, number];
  readonly up: [number, number, number];
  readonly fovDeg: number;
  readonly yaw: number;
  readonly pitch: number;
  readonly radius: number;
}

export interface OrbitInputState {
  readonly activePointers: readonly number[];
  readonly capturedPointers: readonly number[];
  readonly heldKeys: readonly string[];
  readonly pointerLockActive: boolean;
}

export interface PointerLockStatusEvent {
  readonly active: boolean;
  readonly denied?: boolean;
  readonly reason?: string | null;
}

export interface OrbitAttachOptions {
  readonly keyboardTarget?: ElementLike | Readonly<Record<string, unknown>>;
  readonly pointerLockElement?: ElementLike;
  readonly passiveWheel?: boolean;
}

export declare function isEditableElement(el: ElementLike | null | undefined): boolean;

export declare class JenevelleOrbitController {
  constructor(options?: OrbitControllerOptions);
  orbit(deltaYaw: number, deltaPitch: number): void;
  pan(deltaRight: number, deltaUp: number): void;
  panHorizontal(deltaForward: number): void;
  dolly(deltaLogZoom: number): void;
  zoomByFactor(factor: number): void;
  setTarget(targetOrPose: Vec3Like | OrbitTargetPose, options?: { readonly immediate?: boolean }): void;
  setTargetPose(pose?: OrbitTargetPose): void;
  snap(): void;
  update(dt?: number): OrbitCameraState;
  getState(): OrbitCameraState;
  getCamera(): OrbitCameraMatrices;
  getInputState(): OrbitInputState;
  getActivePointerIds(): number[];
  getCapturedPointerIds(): number[];
  getHeldKeys(): string[];
  clearHeldKeys(): void;
  onPointerLockStatus(listener: (status: PointerLockStatusEvent) => void): () => void;
  applyPointerLockDelta(movementX: number, movementY: number): void;
  requestPointerLock(): Promise<PointerLockStatusEvent>;
  exitPointerLock(): void;
  attach(element: ElementLike, attachOptions?: OrbitAttachOptions): () => void;
  detach(): void;
}

// ============================================================================
// Core WebGL2 Studio Runtime, GLTF PBR, IBL PMREM, PostFX & Flow System
// ============================================================================

export interface WebGpuProbeResult {
  readonly supported: boolean;
  readonly available?: boolean;
  readonly adapterInfo?: WebGPUAdapterInfoLike | null;
  readonly isFallbackAdapter?: boolean;
  readonly reason?: string | null;
}

export interface BloomConfigOptions {
  readonly enabled?: boolean;
  readonly threshold?: number;
  readonly knee?: number;
  readonly intensity?: number;
  readonly maxLuminance?: number;
}

export interface ShadowConfigOptions {
  readonly enabled?: boolean;
  readonly size?: number;
  readonly bias?: number;
}

export interface JenevelleRuntimeOptions {
  readonly canvas?: CanvasLike;
  readonly width?: number;
  readonly height?: number;
  readonly pixelRatio?: number;
  readonly preserveDrawingBuffer?: boolean;
  readonly preferWebGpu?: boolean;
  readonly backend?: GraphicsBackendKind;
  readonly bloom?: BloomConfigOptions;
  readonly tonemap?: TonemapModeName | string;
  readonly exposure?: number;
  readonly vignette?: number;
  readonly fxaa?: boolean;
  readonly clearColor?: Vec4Like;
  readonly shadows?: ShadowConfigOptions;
  readonly gtao?: Readonly<Record<string, unknown>>;
  readonly reflection?: Readonly<Record<string, unknown>>;
  readonly haze?: Readonly<Record<string, unknown>>;
  readonly ibl?: StudioIblOptions;
}

export interface RenderFrameParams {
  readonly camera?: Readonly<Record<string, unknown>>;
  readonly viewMatrix?: Mat4Like;
  readonly projMatrix?: Mat4Like;
  readonly lights?: readonly LightDescriptor[];
  readonly meshes?: readonly Readonly<Record<string, unknown>>[];
  readonly instances?: readonly Readonly<Record<string, unknown>>[];
  readonly floorConfig?: Readonly<Record<string, unknown>> | boolean;
  readonly flows?: readonly FlowDescriptor[];
  readonly helpers?: Readonly<Record<string, unknown>> | null;
  readonly time?: number;
  readonly dt?: number;
  readonly exposure?: number;
  readonly tonemap?: TonemapModeName | string;
  readonly bloom?: BloomConfigOptions;
  readonly selectiveBloom?: Readonly<Record<string, unknown>> | null;
  readonly vignette?: number;
  readonly fxaa?: boolean;
  readonly aaMode?: "none" | "fxaa" | "smaa" | "traa" | string;
  readonly smaa?: Readonly<Record<string, unknown>> | boolean | null;
  readonly traa?: Readonly<Record<string, unknown>> | boolean | null;
  readonly ssr?: Readonly<Record<string, unknown>> | boolean | null;
  readonly dof?: Readonly<Record<string, unknown>> | boolean | null;
  readonly outline?: Readonly<Record<string, unknown>> | boolean | null;
  readonly lut3d?: Readonly<Record<string, unknown>> | null;
  readonly shadows?: Readonly<Record<string, unknown>> | boolean;
  readonly floor?: Readonly<Record<string, unknown>> | boolean;
  readonly gtao?: Readonly<Record<string, unknown>> | boolean;
  readonly haze?: Readonly<Record<string, unknown>> | boolean;
  readonly clearColor?: Vec4Like;
  readonly postFx?: Readonly<Record<string, unknown>>;
  readonly envelope?: Readonly<Record<string, unknown>>;
  readonly expectedGeneration?: number;
  readonly [key: string]: unknown;
}

export interface GlbUploadedModel {
  readonly name?: string;
  readonly fileName?: string;
  readonly nodes: readonly Readonly<Record<string, unknown>>[];
  readonly meshes: readonly Readonly<Record<string, unknown>>[];
  readonly materials: readonly Readonly<Record<string, unknown>>[];
  readonly textures: readonly unknown[];
  readonly bounds?: AabbBounds;
  readonly worldMatrices?: readonly Float32Array[];
}

export interface StudioIblLightCard {
  readonly dir?: Vec3Tuple;
  readonly color?: Vec3Tuple;
  readonly intensity?: number;
  readonly size?: number;
  readonly [key: string]: unknown;
}

export interface StudioIblConfig {
  readonly skyColors: Readonly<{
    readonly zenith: Vec3Tuple;
    readonly horizon: Vec3Tuple;
    readonly ground: Vec3Tuple;
    readonly nadirBounce: Vec3Tuple;
  }>;
  readonly lightCards: readonly StudioIblLightCard[];
  readonly [key: string]: unknown;
}

export interface StudioIblOptions {
  readonly preset?: StudioIblConfig;
  readonly size?: number;
  readonly exposure?: number;
  readonly rotationRad?: number;
  readonly [key: string]: unknown;
}

export interface IblBundle {
  readonly envTexture: unknown;
  readonly brdfLut?: unknown;
  readonly maxMip?: number;
  readonly size?: number;
  dispose?(): void;
}

export interface PostFxPipelineOptions {
  readonly width?: number;
  readonly height?: number;
  readonly msaaSamples?: number;
  readonly bloom?: BloomConfigOptions;
  readonly tonemap?: TonemapModeName | string;
  readonly fxaa?: boolean;
  readonly vignette?: number;
}

export interface PostFxResolveOptions {
  readonly exposure?: number;
  readonly tonemap?: TonemapModeName | string;
  readonly bloom?: BloomConfigOptions | boolean;
  readonly bloomEnabled?: boolean;
  readonly bloomThreshold?: number;
  readonly bloomKnee?: number;
  readonly bloomIntensity?: number;
  readonly bloomMaxLuminance?: number;
  readonly selectiveBloom?: Readonly<Record<string, unknown>> | null;
  readonly vignette?: number;
  readonly fxaa?: boolean;
  readonly aaMode?: "none" | "fxaa" | "smaa" | "traa" | string;
  readonly smaa?: Readonly<Record<string, unknown>> | boolean | null;
  readonly traa?: Readonly<Record<string, unknown>> | boolean | null;
  readonly ssr?: Readonly<Record<string, unknown>> | boolean | null;
  readonly dof?: Readonly<Record<string, unknown>> | boolean | null;
  readonly outline?: Readonly<Record<string, unknown>> | boolean | null;
  readonly lut3d?: Readonly<Record<string, unknown>> | null;
  readonly depthTex?: unknown;
  readonly normalTex?: unknown;
  readonly velocityTex?: unknown;
  readonly objectIdTex?: unknown;
  readonly selectiveMaskTex?: unknown;
  readonly gamma?: number;
  readonly [key: string]: unknown;
}

export interface FlowDescriptor {
  readonly points?: readonly Vec3Like[];
  readonly color?: Vec3Like | Vec4Like;
  readonly width?: number;
  readonly speed?: number;
  readonly intensity?: number;
  readonly [key: string]: unknown;
}

export interface FlowRenderOptions {
  readonly maxLuminance?: number;
  readonly opacity?: number;
  readonly depthTest?: boolean;
}

export declare const STUDIO_ROOM_IBL: StudioIblConfig;
export declare const DEFAULT_NOCTURNAL_STUDIO: StudioIblConfig;

export declare function createStudioIbl(gl: WebGL2ContextLike, options?: StudioIblOptions): IblBundle;
export declare function createEquirectIbl(
  gl: WebGL2ContextLike,
  float32Rgba: Float32Array,
  width: number,
  height: number,
  options?: StudioIblOptions,
): IblBundle;

export interface GlbAdmissionErrorOptions {
  readonly code?: string;
  readonly refusal?: RefusalRecord | Readonly<Record<string, unknown>> | null;
  readonly fileName?: string;
}

export declare class GlbAdmissionError extends Error {
  readonly code: string;
  readonly refusal: RefusalRecord | Readonly<Record<string, unknown>> | null;
  readonly fileName: string;
  readonly gpuCallsIssued: 0;
  constructor(message: string, options?: GlbAdmissionErrorOptions);
}

export interface GlbParseOptions {
  readonly fileName?: string;
  readonly skipAdmission?: boolean;
  readonly [key: string]: unknown;
}

export interface ParsedGlbPayload {
  readonly gltf: Readonly<Record<string, unknown>>;
  readonly bin?: Uint8Array | null;
  readonly canonicalDigest?: string;
  readonly admission?: Readonly<Record<string, unknown>>;
  readonly [key: string]: unknown;
}

export declare function selectTextureImageSource(
  gltf: Readonly<Record<string, unknown>>,
  gltfTex: Readonly<Record<string, unknown>>,
  opts?: Readonly<Record<string, unknown>>,
): Readonly<Record<string, unknown>> | null;
export declare function computeUvTransformMatrix3(
  transform?: Readonly<Record<string, unknown>> | null,
): Float32Array;
export declare function admitAndParseGlb(
  inputBytes: BinaryInput,
  opts?: GlbParseOptions,
): ParsedGlbPayload;
export declare function admitAndParseGltf(
  gltfJson: string | Readonly<Record<string, unknown>>,
  binBytes?: BinaryInput | null,
  opts?: GlbParseOptions,
): ParsedGlbPayload;
export declare function parseGlb(
  inputBytes: BinaryInput,
  opts?: GlbParseOptions,
): ParsedGlbPayload;
export declare function computeModelWorldMatrices(
  model: GlbUploadedModel,
  rootMatrix?: Mat4Like | null,
  nodeOverrides?: Readonly<Record<string, Mat4Like>> | null,
): Float32Array[];
export declare function uploadAdmittedGltfModel(
  gl: WebGL2ContextLike,
  parsed: ParsedGlbPayload,
  fileName?: string,
  opts?: Readonly<Record<string, unknown>>,
): Promise<GlbUploadedModel>;
export declare function parseAndUploadGlb(
  gl: WebGL2ContextLike,
  inputBytes: BinaryInput,
  fileName?: string,
  opts?: Readonly<Record<string, unknown>>,
): Promise<GlbUploadedModel>;
export declare function disposeGlbModel(gl: WebGL2ContextLike, model: GlbUploadedModel): void;

export declare function resolveTonemapModeId(name: TonemapModeName | string): number;

export declare class PostFxPipeline {
  readonly width: number;
  readonly height: number;
  constructor(gl: WebGL2ContextLike, options?: PostFxPipelineOptions);
  resize(width: number, height: number): void;
  getActiveSceneFbo(): unknown;
  beginScene(clearColor?: Vec4Like): void;
  resolveColorToFramebuffer(dstFbo: unknown, dstWidth?: number, dstHeight?: number): void;
  resolveAndPresent(opts?: PostFxResolveOptions): void;
  dispose(): void;
}

export declare class JenevelleFlowSystem {
  constructor(gl: WebGL2ContextLike);
  render(
    flows: readonly FlowDescriptor[],
    viewProj: Mat4Like,
    cameraPos: Vec3Like,
    viewportH: number,
    time?: number,
    renderOpts?: FlowRenderOptions | null,
  ): void;
  dispose(): void;
}

export declare function probeWebGpu(
  options?: Readonly<Record<string, unknown>>,
): Promise<WebGpuProbeResult>;

export declare class JenevelleRuntime {
  readonly canvas: CanvasLike;
  readonly gl: WebGL2ContextLike | null;
  readonly backend: GraphicsBackendKind;
  readonly webgpuBackend: JenevelleWebGPUBackend | null;
  readonly generation: number;
  readonly frameRev: number;
  readonly linkedShaderDigests: Readonly<Record<string, Readonly<Record<string, unknown>>>>;
  readonly width: number;
  readonly height: number;
  readonly cssWidth: number;
  readonly cssHeight: number;
  readonly pixelRatio: number;
  readonly drawingBufferWidth: number;
  readonly drawingBufferHeight: number;

  static getLightAbiConstants(): OperationResult<LightAbiConstantsRecord>;
  static create(canvas: CanvasLike, options?: JenevelleRuntimeOptions): JenevelleRuntime;
  static create(options: JenevelleRuntimeOptions & { readonly canvas: CanvasLike }): JenevelleRuntime;
  static createAsync(
    canvasOrOptions?: CanvasLike | JenevelleRuntimeOptions,
    maybeOptions?: JenevelleRuntimeOptions,
  ): Promise<JenevelleRuntime>;
  static probeWebGpu(options?: Readonly<Record<string, unknown>>): Promise<WebGpuProbeResult>;
  constructor(canvas: CanvasLike, options?: JenevelleRuntimeOptions);
  resize(cssWidth: number, cssHeight: number, pixelRatio?: number): void;
  setEnvironmentEquirect(
    float32Rgba: Float32Array,
    width: number,
    height: number,
    options?: StudioIblOptions,
  ): IblBundle;
  setEnvironmentStudio(options?: StudioIblOptions): IblBundle;
  setLights(
    lights: readonly LightDescriptor[],
    options?: Readonly<Record<string, unknown>>,
  ): Readonly<Record<string, unknown>>;
  submitFrameEnvelope(envelope?: Readonly<Record<string, unknown>>): Readonly<Record<string, unknown>>;
  uploadGlb(
    name: string,
    uint8Array: BinaryInput,
    options?: Readonly<Record<string, unknown>>,
  ): Promise<GlbUploadedModel>;
  getModel(name: string): GlbUploadedModel | null | undefined;
  removeModel(name: string): boolean;
  createLinearTexture(
    width: number,
    height: number,
    data: ArrayBufferView | null,
    opts?: Readonly<Record<string, unknown>>,
  ): unknown;
  setParallaxProgram(vertSrc: string, fragSrc: string): unknown;
  drawParallaxDraws(
    draws: readonly Readonly<Record<string, unknown>>[],
    texMap: ReadonlyMap<string, unknown> | Readonly<Record<string, unknown>>,
    skyTex: unknown,
    frameUboData?: ArrayBufferView | null,
  ): void;
  renderFrame(params?: RenderFrameParams): Readonly<Record<string, unknown>>;
  renderFrameAsync(params?: RenderFrameParams): Promise<Readonly<Record<string, unknown>>>;
  getTelemetry(): Readonly<Record<string, unknown>>;
  getDiagnostics(): Readonly<Record<string, unknown>>;
  dispose(): Readonly<Record<string, number>> | void;
}

export default JenevelleRuntime;

// ============================================================================
// MoonBit Verification Bridge (`./moonbit-bridge.mjs` & `@jenevelle/runtime/bridge`)
// ============================================================================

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

export interface VerifyAgainstPinnedManifestOptions {
  readonly key: string;
  readonly backend: string;
  readonly source: string;
  readonly stage?: "vertex" | "fragment" | "combined";
  readonly profile?: "hdr" | "ldr";
  readonly formatCode?: number;
  readonly manifest?: Readonly<Record<string, unknown>>;
}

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
export declare function decodeGlbPayload(opts: DecodeGlbPayloadOptions): OperationResult;
export declare function decodeGltfPayload(opts: DecodeGltfPayloadOptions): OperationResult;
export declare function decodeRgbeHdr(opts: DecodeRgbeHdrOptions): OperationResult;
export declare function validatePostGraph(opts: ValidatePostGraphOptions): OperationResult;
export declare function admitFrameEnvelope(opts: AdmitFrameEnvelopeOptions): OperationResult;
export declare function applySceneEditBatch(opts: ApplySceneEditBatchOptions): OperationResult;
export declare function cullAndSortDraws(opts: CullAndSortDrawsOptions): OperationResult;
export declare function classifyAdapter(opts: ClassifyBridgeAdapterOptions): OperationResult;
export declare const classifyBridgeAdapter: typeof classifyAdapter;
export declare function getLightAbiConstants(): OperationResult<LightAbiConstantsRecord>;
export declare function loadPinnedShaderDigests(): Readonly<Record<string, unknown>>;
export declare function verifyAgainstPinnedManifest(opts: VerifyAgainstPinnedManifestOptions): OperationResult;

// ============================================================================
// Scene Graph, Rational Clock, BVH, Raycaster & WebGL State Cache (`./scene-graph.mjs`)
// ============================================================================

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

// ============================================================================
// Geometry, Instancing, Batching, Curves & Wide Lines (`./geometry.mjs`)
// ============================================================================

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
  addMesh(mesh: ProceduralGeometryData | Readonly<Record<string, unknown>>, options?: Readonly<Record<string, unknown>>): OperationResult;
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

// ============================================================================
// Animation, Skinning, Morph Targets, Pose Coherence & Audio (`./animation-audio.mjs`)
// ============================================================================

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

// ============================================================================
// WebGPU Backend & Compute Executors (`./webgpu-backend.mjs`)
// ============================================================================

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
  readonly baseColor?: Vec4Like;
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
  readonly shaderGate?: ShaderSourceGate | null;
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
  readonly shaderGate?: ShaderSourceGate | null;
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
export declare function classifyWebGPUAdapter(adapter: WebGPUAdapterLike | null | undefined): Readonly<Record<string, unknown>>;
export declare function classifyWebGL2Context(gl: WebGL2ContextLike | null | undefined): Readonly<Record<string, unknown>>;
export declare function verifyHardwareQualificationEvidence(receipt: Readonly<Record<string, unknown>>): OperationResult;
export declare function selectQualifiedBackend(options?: SelectQualifiedBackendOptions): Promise<Readonly<Record<string, unknown>>>;
export declare function createCanonicalPbrWgslBundle(): Readonly<Record<string, unknown>>;
export declare function verifyWebGPUConventions(options?: VerifyWebGPUConventionsOptions): OperationResult;
export declare function createVirtualWebGPUDevice(options?: Readonly<Record<string, unknown>>): Readonly<Record<string, unknown>>;
export declare function packCanonicalUniformBuffers(options?: PackCanonicalUniformBuffersOptions): Readonly<Record<string, unknown>>;
export declare function createCanonicalReductionKernelWGSL(options?: {
  readonly workgroupSize?: number;
  readonly omitBoundsGuard?: boolean;
  readonly omitBarrier?: boolean;
}): string;
export declare function validateComputeSynchronization(
  wgslSource: string,
  options?: Readonly<Record<string, unknown>>,
): OperationResult;
export declare function createVirtualWebGL2Context(options?: Readonly<Record<string, unknown>>): WebGL2ContextLike;
export declare function computeCpuReferencePixelOracle(options?: CpuReferencePixelOracleOptions): Uint8Array;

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

// ============================================================================
// Shader Node IR, Source Gate, Variant Cache & Async Compiler (`./shader-node-ir.mjs`)
// ============================================================================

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

// ============================================================================
// Asset Pipeline, KTX2/Basis, Draco, OpenEXR & Offline CSP Guard (`./asset-pipeline.mjs`)
// ============================================================================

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
  negotiateFormat(adapterFormats: readonly string[] | ReadonlySet<string>, transfer?: "LINEAR" | "SRGB" | string): OperationResult;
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

// ============================================================================
// Devtools, Debug Helpers, Gizmos, Inspector, Replay & Provenance (`./devtools-helpers.mjs`)
// ============================================================================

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
export declare function classifyDevtoolsAdapter(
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
    scene: JenevelleScene | Readonly<Record<string, unknown>>,
    options?: Readonly<Record<string, unknown>>,
  ): OperationResult;
  updateDrag(
    dragDelta: Readonly<Record<string, unknown>>,
    scene: JenevelleScene | Readonly<Record<string, unknown>>,
  ): OperationResult;
  commitDrag(scene: JenevelleScene | Readonly<Record<string, unknown>>): OperationResult;
  cancelDrag(scene: JenevelleScene | Readonly<Record<string, unknown>>): OperationResult;
}

export declare class LiveSceneInspector {
  readonly lastSnapshot: Readonly<Record<string, unknown>> | null;
  readonly refusedMutations: readonly Readonly<Record<string, unknown>>[];
  constructor(runtime?: JenevelleRuntime | Readonly<Record<string, unknown>> | null);
  captureSnapshot(runtime?: JenevelleRuntime | Readonly<Record<string, unknown>> | null): Readonly<Record<string, unknown>>;
  mutateResource(
    handle: string | Readonly<Record<string, unknown>>,
    mutation: Readonly<Record<string, unknown>>,
    runtime?: JenevelleRuntime | Readonly<Record<string, unknown>> | null,
  ): OperationResult;
  refreshAfterRestore(runtime?: JenevelleRuntime | Readonly<Record<string, unknown>> | null): Readonly<Record<string, unknown>>;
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
  static computeModuleDigests(moduleSources: Readonly<Record<string, string | BinaryInput>>): Readonly<Record<string, string>>;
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

// ============================================================================
// Eager Loader (`./eager-loader.mjs` & `@jenevelle/runtime/eager`)
// ============================================================================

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
  createRuntime(canvas: CanvasLike, runtimeOptions?: JenevelleRuntimeOptions): Promise<JenevelleRuntime>;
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
): Promise<JenevelleRuntime>;
export declare function createEagerLoader(options?: EagerLoaderOptions): EagerLoaderHandle;
