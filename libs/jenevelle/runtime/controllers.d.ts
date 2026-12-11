// Strict TypeScript declarations for `@jenevelle/runtime/controllers` (`./controllers.mjs`).
// Declares only the exact runtime exports of `./controllers.mjs` with zero untyped escapes.

import type { Vec3Like } from "./math-entry.js";

export type { Vec3Like };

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
  getBoundingClientRect?(): {
    readonly left: number;
    readonly top: number;
    readonly width: number;
    readonly height: number;
  };
}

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

export default JenevelleOrbitController;
