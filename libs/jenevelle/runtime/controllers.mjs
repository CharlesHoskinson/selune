// Tree-shaking isolated controller entrypoint for `@jenevelle/runtime/controllers` (SWB6-089).
// Re-exports strictly from `./camera-controller.mjs` with zero renderer, postfx, asset,
// WebGPU, or MoonBit bridge imports.

import {
  DEFAULT_KEY_BINDINGS,
  JenevelleOrbitController,
  isEditableElement,
} from "./camera-controller.mjs";

export {
  DEFAULT_KEY_BINDINGS,
  JenevelleOrbitController,
  isEditableElement,
};

export default JenevelleOrbitController;
