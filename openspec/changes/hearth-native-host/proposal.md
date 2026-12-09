# Proposal: hearth-native-host

## Why

Council ruling Q2 (run/council/DECISIONS.md, 2026-12-09, majority grok and muse) fixes the native host for Hearth, the MoonBit port of Bevy v0.20.1: one C host library linked through MoonBit's native C FFI. SDL3 serves windows, input, monitors, gamepads and clipboard. wgpu-native (`webgpu.h`) on Vulkan serves the GPU behind Hearth's RenderDevice, with the raw Vulkan device exposed for NGX (DLSS) and ray queries. pthreads serve the render and task threads. The ruling also sets a condition: before the native halves of EXC-HEA-003 (hearth-ecs-data) and EXC-HEB-001 (hearth-ecs-exec) are accepted, a probe runs MoonBit code and its memory manager on a C-created OS thread.

Until now the Hearth changes named the native host only as bridge gaps (`native-gpu-host`, `native-window-host`, `native-thread-spawn`, `native-channel`, hearth-render-core design.md finding F-1) or as "host extern" in prose. This change states the host as EARS requirements, each citing the Hearth requirements it serves, so that the native halves of those requirements have a stated, checkable foundation.

## What changes

| Capability | Requirements | Spec |
| --- | --- | --- |
| native-host-loop | HNH-001, HNH-002, HNH-003, HNH-004, HNH-005, HNH-006 (6) | specs/native-host-loop/spec.md |
| native-window | HNH-007, HNH-008, HNH-009, HNH-010, HNH-011, HNH-012, HNH-013, HNH-043 (8) | specs/native-window/spec.md |
| native-input | HNH-014, HNH-015, HNH-016, HNH-017, HNH-018, HNH-019, HNH-020, HNH-021 (8) | specs/native-input/spec.md |
| native-gpu | HNH-022, HNH-023, HNH-024, HNH-025, HNH-026, HNH-027, HNH-028, HNH-029, HNH-030, HNH-031, HNH-032, HNH-033 (12) | specs/native-gpu/spec.md |
| native-threads | HNH-034, HNH-035, HNH-036, HNH-037, HNH-038 (5) | specs/native-threads/spec.md |
| native-build | HNH-039, HNH-040, HNH-041, HNH-042 (4) | specs/native-build/spec.md |

Total: 43 requirements (HNH-001..HNH-043). HNH-043 is the fallback case split out of HNH-011 during lint and sits at the end of native-window.

- Ledger: `libs/hearth/obligations_native_host.mars` (module HearthNativeHost), one open row per requirement plus one planned evidence block for the thread probe.
- Checks: `checks/requirement` reports `unsupported` (exit 69) for every id until the host exists.

## Rulings applied

- Q2: the whole change (host shape, libraries, raw Vulkan exposure, pthreads, probe first).
- Q1/EXC-HEA-003 and Q1/EXC-HEB-001 (modify): the native halves wait for the probe; HNH-037 states the probe and its clean criterion, HNH-038 states the gate.
- Q2 dissent (codex, a thin Rust C-ABI host pinning Bevy's own wgpu and winit) is recorded in design.md as the considered alternative.

## Impact

- Serves 66 Hearth requirements across hearth-render-core, hearth-foundations, hearth-ecs-exec, hearth-ecs-data, hearth-2d-ui-text and hearth-3d (table in design.md). No requirement in those changes is edited; they stay frozen.
- Native builds gain two pinned third-party C libraries (SDL3 zlib; wgpu-native MIT OR Apache-2.0).

## Non-goals

- No build, download or vendoring of SDL3 or wgpu-native in this pass.
- No wasm-gc behaviour: the browser host stays the Jenevelle bridge (council Q3, separate change).
- Native host needs outside the Q2 list (interrupt signal HEB-217, stack capture HEB-272..HEB-275 and HEB-278, system information HFD-165, the accessibility adapter HRN-184) are not specified here; design.md lists them as open.
- No probe run in this pass. Its verdict is NEEDS-RUN.

## Open items for the owner

Findings HNH-F1..HNH-F8 in design.md. The three that touch the ruling itself: HNH-F1 (wgpu-native is on wgpu 29, Bevy on wgpu 30), HNH-F2 (the pinned C API has no raw Vulkan getter or creation hooks) and HNH-F3 (no acceleration structure calls and no mesh shader feature in the pinned C API).
