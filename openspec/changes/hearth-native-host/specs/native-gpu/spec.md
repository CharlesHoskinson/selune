# Hearth native host GPU through wgpu-native

## ADDED Requirements

### Requirement: HNH-022 Instance and primary surface

When the renderer initialises on the native target, the Hearth native host shall create a wgpu-native instance whose backends are limited to Vulkan, and create the surface of the primary window from its raw handle pair before it requests an adapter.

Source: wgpu-native v29.0.1.1 `ffi/wgpu.h` and `ffi/webgpu-headers/webgpu.h` (wgpuCreateInstance, wgpuInstanceCreateSurface); Bevy v0.20.1 `crates/bevy_render/src/renderer/mod.rs:199`, `crates/bevy_render/src/renderer/mod.rs:244`.

Serves: HRN-007, HRN-128.

#### Scenario: Acceptance

- **GIVEN** a native app with a primary window
- **WHEN** the renderer initialises
- **THEN** the instance enumerates only Vulkan adapters and the adapter request names the primary surface as compatible

#### Scenario: Edge case

- **GIVEN** a headless app with no primary window
- **WHEN** the renderer initialises
- **THEN** no surface is created and the adapter request has no compatible surface

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-022 fails

### Requirement: HNH-023 Adapter selection

When the renderer requests an adapter, the Hearth native host shall take the first enumerated adapter that supports the compatible surface and whose lowercased name contains the lowercased adapter name from WGPU_ADAPTER_NAME or the settings, and otherwise request an adapter with the configured power preference and the fallback flag of WGPU_FORCE_FALLBACK_ADAPTER or the settings, logging a warning for a CPU adapter.

Source: wgpu-native v29.0.1.1 `ffi/wgpu.h` and `ffi/webgpu-headers/webgpu.h` (wgpuInstanceEnumerateAdapters, wgpuInstanceRequestAdapter); Bevy v0.20.1 `crates/bevy_render/src/renderer/mod.rs:166`, `crates/bevy_render/src/renderer/mod.rs:261`, `crates/bevy_render/src/renderer/mod.rs:312`.

Serves: HRN-007.

#### Scenario: Acceptance

- **GIVEN** two adapters "NVIDIA GeForce" and "Intel Arc" and WGPU_ADAPTER_NAME set to "arc"
- **WHEN** the renderer requests an adapter
- **THEN** the Intel Arc adapter is chosen

#### Scenario: Edge case

- **GIVEN** WGPU_FORCE_FALLBACK_ADAPTER set to "false"
- **WHEN** the request is made
- **THEN** the fallback flag is off

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-023 fails

### Requirement: HNH-024 Device feature and limit checks

When the renderer requests a device, the Hearth native host shall start from the adapter features and limits under the Functionality priority, without mappable primary buffers on a discrete GPU, or from no features and the configured limits otherwise, then remove the disabled features, add the configured features and lower each limit to any constrained limit before calling wgpu-native device request.

Source: wgpu-native v29.0.1.1 `ffi/wgpu.h` and `ffi/webgpu-headers/webgpu.h` (wgpuAdapterGetFeatures, wgpuAdapterGetLimits, wgpuAdapterRequestDevice); Bevy v0.20.1 `crates/bevy_render/src/renderer/mod.rs:319`, `crates/bevy_render/src/renderer/mod.rs:336`, `crates/bevy_render/src/renderer/mod.rs:343`.

Serves: HRN-007, HRN-006.

#### Scenario: Acceptance

- **GIVEN** a discrete GPU, Functionality priority and a constrained max texture dimension of 4096
- **WHEN** the device is requested
- **THEN** the request holds the adapter features without mappable primary buffers and a max texture dimension of 4096

#### Scenario: Edge case

- **GIVEN** a configured feature that the adapter lacks
- **WHEN** the device is requested
- **THEN** wgpu-native rejects the request and the error reaches the caller

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-024 fails

### Requirement: HNH-025 Feature name mapping

The Hearth native host shall map each Hearth device feature flag to the wgpu-native feature of the same meaning in the pinned headers and report a flag with no wgpu-native counterpart as absent from the device.

Source: wgpu-native v29.0.1.1 `ffi/wgpu.h` and `ffi/webgpu-headers/webgpu.h` (WGPUFeatureName, WGPUNativeFeature; `WGPUNativeFeature_MeshShader` is commented out at wgpu.h:640).

Serves: HRN-014, HRN-097, HTD-150, HTD-151.

#### Scenario: Acceptance

- **GIVEN** a Vulkan adapter with ray query support
- **WHEN** Hearth reads device features
- **THEN** RayQuery is reported present through WGPUNativeFeature_RayQuery

#### Scenario: Edge case

- **GIVEN** the mesh shader flag, which has no enabled entry in the pinned wgpu.h
- **WHEN** Hearth reads device features
- **THEN** mesh shaders are reported absent, so the Where clause of HRN-097 never issues a mesh draw

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-025 fails

### Requirement: HNH-026 Device loss and uncaptured errors

When wgpu-native reports a lost device or an uncaptured validation, out-of-memory or internal error, the Hearth native host shall pass the error kind and message to the render error handler of HRN-010 on the next render frame.

Source: wgpu-native v29.0.1.1 `ffi/wgpu.h` and `ffi/webgpu-headers/webgpu.h` (WGPUDeviceLostCallbackInfo, WGPUUncapturedErrorCallbackInfo).

Serves: HRN-010.

#### Scenario: Acceptance

- **GIVEN** a device with an uncaptured validation error from a bad bind group
- **WHEN** the next render frame starts
- **THEN** the error handler receives kind validation and the wgpu-native message

#### Scenario: Edge case

- **GIVEN** a device lost through destruction
- **WHEN** the next frame starts
- **THEN** the handler receives kind device lost

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-026 fails

### Requirement: HNH-027 Surface configuration

When the renderer configures a window surface, the Hearth native host shall configure the wgpu-native surface with the physical size clamped to at least 1 in each dimension, the chosen texture format, present mode, alpha mode and view formats, and reconfigure it after any physical size or present mode change.

Source: wgpu-native v29.0.1.1 `ffi/wgpu.h` and `ffi/webgpu-headers/webgpu.h` (wgpuSurfaceGetCapabilities, wgpuSurfaceConfigure); Bevy v0.20.1 `crates/bevy_render/src/view/window/mod.rs:285`.

Serves: HRN-128.

#### Scenario: Acceptance

- **GIVEN** a window resized from 800 by 600 to 1024 by 768 physical
- **WHEN** the renderer runs
- **THEN** the surface is reconfigured once at 1024 by 768

#### Scenario: Edge case

- **GIVEN** a window minimised to 0 by 0
- **WHEN** the renderer runs
- **THEN** the surface is configured at 1 by 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-027 fails

### Requirement: HNH-028 Swap chain texture acquire

When the renderer acquires a swap chain texture, the Hearth native host shall return the texture on a success or suboptimal status, reconfigure the surface and try once more on an outdated status, skip the window for the frame on an occluded status or a second failure, and log an error for any other status.

Source: wgpu-native v29.0.1.1 `ffi/wgpu.h` and `ffi/webgpu-headers/webgpu.h` (wgpuSurfaceGetCurrentTexture, WGPUSurfaceGetCurrentTextureStatus); Bevy v0.20.1 `crates/bevy_render/src/view/window/mod.rs:315`, `crates/bevy_render/src/view/window/mod.rs:327`.

Serves: HRN-128.

#### Scenario: Acceptance

- **GIVEN** a surface that reports outdated once and then success
- **WHEN** the renderer acquires
- **THEN** the surface is reconfigured once and the second texture is returned

#### Scenario: Edge case

- **GIVEN** a surface that reports outdated twice
- **WHEN** the renderer acquires
- **THEN** a warning is logged and the window is skipped for the frame

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-028 fails

### Requirement: HNH-029 Present after submit

When a frame has written a swap chain texture, the Hearth native host shall present that window surface once, after the queue submission of the command buffers of that frame.

Source: wgpu-native v29.0.1.1 `ffi/wgpu.h` and `ffi/webgpu-headers/webgpu.h` (wgpuQueueSubmit, wgpuSurfacePresent).

Serves: HRN-128, HRN-017.

#### Scenario: Acceptance

- **GIVEN** one window written by one camera
- **WHEN** the frame ends
- **THEN** one queue submit precedes one present for that surface

#### Scenario: Edge case

- **GIVEN** a window whose texture no camera wrote and which needs no initial present
- **WHEN** the frame ends
- **THEN** no present is issued for that window

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-029 fails

### Requirement: HNH-030 Thin GPU call binding

The Hearth native host shall expose each wgpu-native call that the Hearth render device, render context and tracked render pass use, covering resource and pipeline creation, buffer mapping, queue writes, command encoding, render and compute passes, direct, indirect and multi-draw calls and submission, as one C function that forwards the same arguments and keeps no state of its own.

Source: wgpu-native v29.0.1.1 `ffi/wgpu.h` and `ffi/webgpu-headers/webgpu.h` (wgpuDeviceCreate*, wgpuQueueWriteBuffer, wgpuCommandEncoder*, wgpuRenderPassEncoderMultiDrawIndirectCount).

Serves: HRN-014, HRN-017, HRN-096, HRN-015.

#### Scenario: Acceptance

- **GIVEN** a tracked render pass issuing a multi-draw indirect count call
- **WHEN** the call reaches the host
- **THEN** wgpuRenderPassEncoderMultiDrawIndirectCount runs with the same buffer, offsets, count buffer and maximum count

#### Scenario: Edge case

- **GIVEN** a copy of 1 row of 257 bytes
- **WHEN** the render device pads the row as HRN-015 states
- **THEN** the host forwards a row pitch of 512 unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-030 fails

### Requirement: HNH-031 GPU handle release

When a MoonBit handle to a wgpu-native object becomes unreachable, the Hearth native host shall release that object once through the finalizer of its MoonBit external object.

Source: MoonBit `~/.moon/include/moonbit.h:235` (moonbit_make_external_object); wgpu-native v29.0.1.1 `ffi/wgpu.h` and `ffi/webgpu-headers/webgpu.h` (wgpu*Release).

Serves: HRN-014.

#### Scenario: Acceptance

- **GIVEN** a buffer handle created in a scope
- **WHEN** the scope ends and the handle is dropped
- **THEN** the wgpu-native buffer release count rises by 1

#### Scenario: Edge case

- **GIVEN** a buffer handle shared by two MoonBit values
- **WHEN** one value is dropped
- **THEN** no release runs until the second is dropped

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-031 fails

### Requirement: HNH-032 Raw Vulkan objects

Where the adapter backend is Vulkan, the Hearth native host shall return the Vulkan instance, physical device, device, graphics queue and queue family index behind the wgpu-native device and run the registered Vulkan instance and device creation callbacks with the extensions and features they add.

Source: Bevy v0.20.1 `crates/bevy_render/src/renderer/raw_vulkan_init.rs:12`, `crates/bevy_render/src/renderer/raw_vulkan_init.rs:138`; wgpu-native v29.0.1.1 `ffi/wgpu.h` and `ffi/webgpu-headers/webgpu.h` (no Vulkan getter in the pinned release: design.md finding HNH-F2).

Serves: HRN-018, HTD-130, HTD-131, HTD-150.

#### Scenario: Acceptance

- **GIVEN** a Vulkan adapter and one registered device callback adding a DLSS device extension
- **WHEN** the device is created
- **THEN** the extension is enabled on the Vulkan device and the host returns non-null instance, physical device, device and queue handles

#### Scenario: Edge case

- **GIVEN** no registered callbacks
- **WHEN** the device is created
- **THEN** the handles are returned and no extra extension is enabled

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-032 fails

### Requirement: HNH-033 Acceleration structures

Where the device reports ray query support, the Hearth native host shall create, build and compact bottom-level acceleration structures, create and build top-level acceleration structures, and bind them in bind groups.

Source: wgpu-native v29.0.1.1 `ffi/wgpu.h` and `ffi/webgpu-headers/webgpu.h` (WGPUNativeFeature_RayQuery and WGPUNativeFeature_AccelerationStructureBindingArray exist; no acceleration structure create or build entry point in the pinned release: design.md finding HNH-F3).

Serves: HTD-156, HTD-157, HTD-158, HTD-163.

#### Scenario: Acceptance

- **GIVEN** a ray query device and one triangle mesh
- **WHEN** Solari extracts the mesh
- **THEN** one compacted bottom-level structure is built and one top-level structure binds it

#### Scenario: Edge case

- **GIVEN** a device without ray query
- **WHEN** Solari plugins are added
- **THEN** no acceleration structure call is made, as HTD-151 states

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-033 fails
