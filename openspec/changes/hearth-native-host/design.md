# Design: hearth-native-host

## Decision (council Q2)

One C host library, `hearth_host`, compiled as the native stub of one MoonBit package and linked through MoonBit's native C FFI (`extern "c"` declarations plus `native-stub` and `link` options in `moon.pkg`, as `libs/crypto_codec/moon.pkg` does in this tree). MoonBit code calls only `hearth_host_*` symbols; the C library alone calls SDL3, wgpu-native and pthreads (HNH-039).

- SDL3: windows, the event loop, keyboard, mouse, touch, IME, monitors, cursors, gamepads, rumble and clipboard. All SDL3 video, event and clipboard calls stay on the process main thread (HNH-002), which is also the thread that runs the MoonBit app and its schedules.
- wgpu-native on Vulkan: instance, surface, adapter, device, queue and every GPU call that Hearth's RenderDevice, render context and tracked render pass make, as a thin binding with no state of its own (HNH-030). Handles are MoonBit external objects whose finalizer releases the wgpu-native object (HNH-031, `~/.moon/include/moonbit.h:235`).
- Raw Vulkan: the instance, physical device, device and queue behind the wgpu-native device, plus Bevy's raw Vulkan creation callbacks (HNH-032, Bevy `crates/bevy_render/src/renderer/raw_vulkan_init.rs:12`). See finding HNH-F2.
- pthreads: named threads with stack sizes, spawn and destroy callbacks, a bounded channel, a barrier and a wake-up event (HNH-034..HNH-036), used for pipelined rendering (HRN-011, HRN-012) and the native task pools (HEB-266..HEB-271), behind the probe gate (HNH-038).

Bevy behaviour that wgpu or winit supplies inside Bevy (adapter choice, feature and limit selection, surface acquire retries, fullscreen fallback) is restated from Bevy v0.20.1 source in HNH-023, HNH-024, HNH-028, HNH-011 and HNH-043, so the host reproduces Bevy's choices rather than wgpu-native's defaults.

## Bridge gaps closed by this change

| Bridge gap (hearth-render-core design.md) | Host requirements |
| --- | --- |
| `native-window-host` | HNH-001..HNH-013, HNH-043 |
| `native-gpu-host` | HNH-022..HNH-033 |
| `native-thread-spawn` | HNH-034, HNH-035, HNH-037, HNH-038 |
| `native-channel` | HNH-036 |

Input and gamepad host externs named in hearth-foundations design.md (keyboard, mouse, touch, gilrs replacement) map to HNH-014..HNH-020; the clipboard gap of hearth-2d-ui-text design.md maps to HNH-021.

## Hearth requirements served

| Hearth id | Host requirements |
| --- | --- |
| HEA-205 | HNH-036, HNH-037, HNH-038 |
| HEA-209 | HNH-037 |
| HEA-210 | HNH-036, HNH-037 |
| HEA-216 | HNH-036, HNH-037 |
| HEB-266 | HNH-037, HNH-038 |
| HEB-267 | HNH-037 |
| HEB-268 | HNH-037 |
| HEB-269 | HNH-034, HNH-037, HNH-038, HNH-039 |
| HEB-270 | HNH-035, HNH-037 |
| HEB-271 | HNH-037 |
| HFD-140 | HNH-014, HNH-018 |
| HFD-141 | HNH-014 |
| HFD-142 | HNH-016 |
| HFD-144 | HNH-017 |
| HFD-148 | HNH-019 |
| HFD-149 | HNH-019 |
| HFD-154 | HNH-020 |
| HFD-155 | HNH-001, HNH-019 |
| HFD-157 | HNH-020 |
| HRN-006 | HNH-024 |
| HRN-007 | HNH-022, HNH-023, HNH-024, HNH-039, HNH-040, HNH-041 |
| HRN-010 | HNH-026 |
| HRN-011 | HNH-034, HNH-036, HNH-037, HNH-038 |
| HRN-012 | HNH-035, HNH-036, HNH-037 |
| HRN-014 | HNH-025, HNH-030, HNH-031 |
| HRN-015 | HNH-030 |
| HRN-017 | HNH-029, HNH-030 |
| HRN-018 | HNH-032 |
| HRN-096 | HNH-030 |
| HRN-097 | HNH-025 |
| HRN-128 | HNH-008, HNH-022, HNH-027, HNH-028, HNH-029 |
| HRN-157 | HNH-007 |
| HRN-160 | HNH-009 |
| HRN-162 | HNH-010 |
| HRN-163 | HNH-007, HNH-010, HNH-013 |
| HRN-164 | HNH-012 |
| HRN-165 | HNH-003, HNH-005, HNH-015 |
| HRN-166 | HNH-006 |
| HRN-167 | HNH-005 |
| HRN-168 | HNH-005 |
| HRN-169 | HNH-011, HNH-013, HNH-043 |
| HRN-170 | HNH-008 |
| HRN-171 | HNH-012 |
| HRN-172 | HNH-005 |
| HRN-174 | HNH-001, HNH-002, HNH-003, HNH-039, HNH-040, HNH-041, HNH-042 |
| HRN-175 | HNH-003, HNH-004, HNH-006 |
| HRN-176 | HNH-004 |
| HRN-177 | HNH-001, HNH-002, HNH-007 |
| HRN-178 | HNH-002, HNH-010, HNH-011, HNH-043 |
| HRN-179 | HNH-009 |
| HRN-180 | HNH-014, HNH-016, HNH-017 |
| HRN-181 | HNH-018 |
| HRN-182 | HNH-002, HNH-013 |
| HRN-183 | HNH-012 |
| HTD-130 | HNH-032 |
| HTD-131 | HNH-032 |
| HTD-150 | HNH-025, HNH-032 |
| HTD-151 | HNH-025 |
| HTD-156 | HNH-033 |
| HTD-157 | HNH-033 |
| HTD-158 | HNH-033 |
| HTD-163 | HNH-033 |
| HUI-083 | HNH-021 |
| HUI-312 | HNH-014, HNH-015, HNH-021 |
| HUI-411 | HNH-016 |
| HUI-412 | HNH-017 |

## Thread probe (HNH-037, HNH-038)

Purpose: decide the native halves of EXC-HEA-003 and EXC-HEB-001 by measurement, as rulings Q1 and Q2 require.

Cases (each run 10 times, under ThreadSanitizer, on a native build of the probe):

| Case | What runs | Hearth ids |
| --- | --- | --- |
| P1 single foreign thread | one pthread created in C calls a MoonBit closure that allocates, builds reference cycles through Ref fields and drops them until the cycle collector has run on that thread (more than 64 chunks of 256 possible roots, `~/.moon/lib/runtime/runtime.c:70`, `runtime.c:87`), observed by an external-object finalizer count | HEB-269 |
| P2 concurrent disjoint | MoonBit code on 2 or more pthreads at once (the compute pool size of HEB-216 on the probe machine), each on objects only it can reach, with allocation and cycle collection as in P1 | HEB-266, HEB-268 |
| P3 handoff | an object graph built on thread A, sent through the host channel, read and dropped on thread B | HRN-011, HRN-012, HEA-216 |
| P4 shared read | one immutable object read by two threads at once, each taking and dropping references | HEB-266, HEB-268 |
| P5 thread setup | spawn and destroy callbacks, thread names and stack sizes as HEB-269 and HEB-270 state | HEB-269, HEB-270, HEB-271 |
| P6 blocking waits | barrier across 3 threads, blocking channel send and receive, block_on of a future that another thread completes, sleep | HEA-205, HEA-209, HEA-210, HEA-216 |
| P7 pipelined frames | main and render threads exchange a sub-app through a capacity 1 channel for 1000 frames | HRN-011, HRN-012 |

Clean criterion per case: crash count 0, ThreadSanitizer report count 0, wrong-result count 0 (each case checks its own expected values, for example final counters and the set of leaders), and external-object finalizer mismatch count 0 (every created external object finalized exactly once), over all 10 runs. The receipt records the tree, the MoonBit toolchain version, the runtime.c digest, and per case the run count and the four failure counts.

Outcomes:

- All cases clean: the native halves of EXC-HEA-003 and EXC-HEB-001 cover nothing; HEB-266..HEB-271 and the native halves of HEA-205, HEA-209, HEA-210 and HEA-216 stay required as written.
- Some cases unclean: HNH-038 keeps MoonBit code off host-created threads, and the EXC rows name exactly the unclean cases with the receipt, as ruling Q1 requires ("scope any native exception to measured failures").

Source reading before the probe (L0, not a measurement): in the runtime source on this machine (`~/.moon/lib/runtime/runtime.c`, sha256 be462b73946e28981ce792a0b214fef7cdd74847f89f0f86d990f677038ec693, moon 0.1.20261126), `moonbit_incref` and `moonbit_decref` (lines 586-604) update the reference count with plain loads and stores, and the possible-root buffer of the cycle collector (`moonbit_cycle`, line 77) and its deferred list (line 611) are file-level statics with no lock or thread-local storage. The collector can also run from the mimalloc deferred-free hook (line 125) on whichever thread allocates. This predicts unclean results for P2, P3 and P4 unless the probe finds a runtime build that differs; only the probe decides.

## Pinning and licences

Sources not pinned in this tree: the versions below were read from upstream through `gh` on 2026-12-09. Nothing was built or downloaded into the tree; header files were read in the private scratch folder only.

| Library | Version | Tag | Commit | Licence | Check |
| --- | --- | --- | --- | --- | --- |
| SDL3 | 3.4.22 (latest release, 2026-12-01) | release-3.4.22 | 4efb4a0d95e8187a77f2574d197e6843e483c5bf | zlib (`LICENSE.txt`; GitHub reports Zlib) | every SDL3 function and event named in specs/ exists in `include/SDL3/*.h` at this tag |
| wgpu-native | 29.0.1.1 (latest release, 2026-06-23) | v29.0.1.1 (lightweight tag) | 6aed50955d934ac36049ba8d002034841633ae02 | MIT OR Apache-2.0 (Cargo.toml `license`; `LICENSE.MIT`, `LICENSE.APACHE`) | `ffi/wgpu.h` blob 4f7d4e0d41e4611457df380faacac90d1177b454; webgpu-headers submodule 673658bc2bd70ec39fc55ebe6bb0173cf6d0a603 |

## Considered alternative (Q2 dissent, codex)

A thin Rust host with a C ABI that pins Bevy's own dependency versions (wgpu 30 at `crates/bevy_render/Cargo.toml:90`, winit 0.30 at `crates/bevy_winit/Cargo.toml:66`, gilrs 0.11.0 at `crates/bevy_gilrs/Cargo.toml:24`), keeps the OS event loop on the main thread, and uses host threads and bounded queues. Strengths: the same wgpu major version as Bevy (no HNH-F1 skew), the wgpu-hal `as_hal` path to raw Vulkan objects and creation hooks that Bevy itself uses (closes HNH-F2), and wgpu's acceleration structure API (closes HNH-F3). Costs: a Rust toolchain in the native build and a Rust crate graph to audit. The ruling chose SDL3 plus wgpu-native; findings HNH-F1..HNH-F3 are the points where the dissent would differ, and they are left for the owner.

## Findings

- HNH-F1 wgpu version skew. Bevy v0.20.1 uses wgpu 30 (`crates/bevy_render/Cargo.toml:90`); wgpu-native v29.0.1.1 and its default branch build on wgpu-core 29.0.1 (Cargo.toml at the tag). Behaviour that differs between wgpu 29 and 30 is not checked here. Owner decision: accept the skew, wait for a wgpu-native release on wgpu 30, or adopt the dissent.
- HNH-F2 no raw Vulkan access in the pinned C API. `ffi/wgpu.h` at v29.0.1.1 exports native getters for Metal only (`wgpuDeviceGetNativeMetalDevice`, `wgpuQueueGetNativeMetalCommandQueue`, `wgpuTextureGetNativeMetalTexture`) and no Vulkan getter or instance and device creation hook. HNH-032 (HRN-018, HTD-130, HTD-131) therefore needs a wgpu-native extension that the host maintains, or a later release; as written it cannot be met against the pin.
- HNH-F3 no acceleration structure calls and no mesh shader feature. The pinned headers define `WGPUNativeFeature_RayQuery` and `WGPUNativeFeature_AccelerationStructureBindingArray` but no call that creates or builds a bottom-level or top-level acceleration structure, and `WGPUNativeFeature_MeshShader` is commented out (wgpu.h:640). HNH-033 (HTD-156..HTD-158, HTD-163) has the same status as HNH-032; HNH-025 makes mesh shaders report absent, so HRN-097 issues no mesh draw.
- HNH-F4 runtime thread safety, predicted from source (see Thread probe). Not a probe result. The probe verdict is NEEDS-RUN.
- HNH-F5 the run count 10 in HNH-037 and the 1000 frames of P7 are chosen by this pass, not taken from a source or a ruling. Owner to confirm or replace before the probe runs.
- HNH-F6 native host needs outside this change: interrupt signal handler (HEB-217), stack capture and panic hook (HEB-272..HEB-275, HEB-278), system information (HFD-165, sysinfo replacement), accessibility adapter (HRN-184), preferences directories (HEA-211..HEA-214). They belong in the same C host per hearth-ecs-exec design.md:74 but have no HNH requirement yet.
- HNH-F7 frozen cross-references. hearth-render-core design.md:8 still describes "a small C window shim" and its tasks.md 1.6 still asks for the native host ruling (F-1). Both are frozen here; the coordinator should update them to point at this change.
- HNH-F8 licence metadata. The GitHub licence API reports Apache-2.0 for wgpu-native; the crate declares MIT OR Apache-2.0 and ships both texts. HNH-042 requires both texts.

## Evidence ceiling

All rows are `open` with `role gap`: no host code exists. What this pass can show is L0: lint, DrWatt shape and digest validation, and MARS ledger binding. Each requirement can reach L1 (native tests through `checks/requirement`) once the host exists; the probe receipt is an L1 measurement that feeds HNH-037 and HNH-038.
