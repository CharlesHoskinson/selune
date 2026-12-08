// Public barrel entry for `libs/jenevelle/runtime` (`JenevelleRuntime`).
// Uses explicit static imports + local `export { ... }` for full compatibility with
// `bundle_file_demo.mjs` single-file `file://` bundling and strict-CSP ESM hosting.

import {
  SRGB_U8_TO_LINEAR,
  float32ToFloat16,
  float32ToFloat16Array,
  hexToLinearRgb,
  mat4FromQuat,
  mat4FromTRS,
  mat4Identity,
  mat4Invert,
  mat4LookAt,
  mat4Multiply,
  mat4Ortho,
  mat4Perspective,
  mat4RotateX,
  mat4RotateY,
  mat4RotateZ,
  mat4Scale,
  mat4Translate,
  normalMat3FromMat4,
  projectLocalAabb,
  projectPoint,
  sha256Hex,
  sha256HexSync,
  toRationalStr,
} from "./math.mjs";
import {
  computeModelWorldMatrices,
  disposeGlbModel,
  parseAndUploadGlb,
} from "./gltf-pbr.mjs";
import {
  DEFAULT_NOCTURNAL_STUDIO,
  STUDIO_ROOM_IBL,
  createEquirectIbl,
  createStudioIbl,
} from "./ibl-pmrem.mjs";
import { PostFxPipeline, resolveTonemapModeId } from "./postfx-bloom-agx.mjs";
import { JenevelleFlowSystem } from "./flow-system.mjs";
import { JenevelleOrbitController } from "./camera-controller.mjs";
import { JenevelleRuntime, probeWebGpu } from "./jenevelle-runtime.mjs";

export {
  DEFAULT_NOCTURNAL_STUDIO,
  JenevelleFlowSystem,
  JenevelleOrbitController,
  JenevelleRuntime,
  PostFxPipeline,
  SRGB_U8_TO_LINEAR,
  STUDIO_ROOM_IBL,
  computeModelWorldMatrices,
  createEquirectIbl,
  createStudioIbl,
  disposeGlbModel,
  float32ToFloat16,
  float32ToFloat16Array,
  hexToLinearRgb,
  mat4FromQuat,
  mat4FromTRS,
  mat4Identity,
  mat4Invert,
  mat4LookAt,
  mat4Multiply,
  mat4Ortho,
  mat4Perspective,
  mat4RotateX,
  mat4RotateY,
  mat4RotateZ,
  mat4Scale,
  mat4Translate,
  normalMat3FromMat4,
  parseAndUploadGlb,
  probeWebGpu,
  projectLocalAabb,
  projectPoint,
  resolveTonemapModeId,
  sha256Hex,
  sha256HexSync,
  toRationalStr,
};

export default JenevelleRuntime;
