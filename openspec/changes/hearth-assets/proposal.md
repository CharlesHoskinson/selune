# Proposal: hearth-assets

## Why

Hearth, the MoonBit port of Bevy v0.20.1 (change `selune-bevy-port`), has phase-1 requirements HRT-001..HRT-068 for the host-free ECS, app, state and time core only; none of them covers assets, images, shaders, the clipboard or audio. Wave 2 sets a full-parity target: Hearth must show Bevy's public behaviour on both MoonBit targets, native and wasm-gc. This change states that behaviour for five crates in EARS form, traces every requirement to a Bevy file and line under `inputs/bevy-v0.20.1`, and maps every public item and every `#[test]` of those crates to a requirement, a NOT-API reason or an exception.

Parity here means observable behaviour, not Rust names or API shape. Names may follow MoonBit idiom. Wave 1 reductions (reduced Reflect, single-threaded executor, phase 6 out of scope) are not carried over: reflected asset access and handle serialisation are written as requirements (HAS-011..HAS-013).

## Scope

Crates: `bevy_asset` (with `bevy_asset/macros`), `bevy_image`, `bevy_shader`, `bevy_clipboard`, `bevy_audio`. Coverage denominator: `run/coverage/<crate>.tsv` from `run/coordinator/coverage_index.py`, 909 rows (748 public items, 161 tests): bevy_asset 634, bevy_image 174, bevy_shader 31, bevy_clipboard 9, bevy_audio 61. The mapping is in `coverage.tsv` (one row per source row).

GPU upload of images (render assets), shader module creation on a device and the audio output device's mixer internals belong to the `bevy_render` owner or to the host; this change states what the five crates themselves expose.

## Capabilities

| Capability | Bevy crates | Requirements | Count |
| --- | --- | --- | --: |
| `asset-ids-handles` (Asset ids and handles) | bevy_asset | HAS-001..HAS-014, HAS-159 | 15 |
| `asset-storage` (Asset storage and events) | bevy_asset | HAS-015..HAS-028, HAS-160 | 15 |
| `asset-paths` (Asset paths) | bevy_asset | HAS-029..HAS-036 | 8 |
| `asset-io` (Asset I/O and sources) | bevy_asset | HAS-037..HAS-056 | 20 |
| `asset-server` (Asset server) | bevy_asset | HAS-057..HAS-078, HAS-158 | 23 |
| `asset-loading` (Asset loaders and meta) | bevy_asset | HAS-079..HAS-085 | 7 |
| `asset-processing` (Asset processing, transformers and savers) | bevy_asset | HAS-086..HAS-097 | 12 |
| `image-core` (Image data) | bevy_image | HAS-098..HAS-112 | 15 |
| `image-loaders` (Image loaders and savers) | bevy_image | HAS-113..HAS-124 | 12 |
| `texture-atlas` (Texture atlases) | bevy_image | HAS-125..HAS-129 | 5 |
| `shader` (Shader assets and cache) | bevy_shader | HAS-130..HAS-139 | 10 |
| `clipboard` (Clipboard) | bevy_clipboard | HAS-140..HAS-144 | 5 |
| `audio` (Audio) | bevy_audio | HAS-145..HAS-157, HAS-161 | 14 |
| Total | | HAS-001..HAS-161 | 161 |

Coverage by mapped kind: 888 rows map to HAS requirements, 0 to HRT requirements, 20 to NOT-API (test fixtures inside `#[cfg(test)]` modules, the doc(hidden) `AssetChanged` query plumbing and a method of a private enum), and 1 to an exception. 3 requirements (HAS-122, HAS-124, HAS-161) state behaviour that no single public item carries and receive no coverage row. Second correction pass (W4): named deviations from Bevy v0.20.1 under council rulings Q5b and Q5-rule are recorded in the requirements themselves (Deviation lines); copied Bevy quirks carry a Known Bevy quirk line.

## Targets

- **native**: MoonBit native (C backend). Files through `moonbitlang/x/fs` plus host externs for the gaps in design.md (file watching, HTTP, audio output, system clipboard, texture encoders).
- **wasm-gc**: host behaviour goes through the Jenevelle ABI v3 bridge (`selune.web.v3`, `docs/jenevelle-wasm-gc/WIRING-GAPS.md`). ABI v3 has the Web Audio ops (rows 70-102) but no network fetch and no clipboard; both are bridge gaps. Where Bevy has its own `wasm32` branch (default source over HTTP with no writer and no watcher, clipboard text as a pending read, no image clipboard, no web asset cache), that branch is the parity reference for wasm-gc.

## Parity exceptions

Every exception waits for owner sign-off.

| ID | Bevy file:line | Behaviour lost | Reason (measured host limit) | Proposed substitute | Owner sign-off |
| --- | --- | --- | --- | --- | --- |
| EXC-HAS-001 | `crates/bevy_asset/src/io/android.rs:19` | Reading assets from the APK through the Android `AAssetManager` (`AndroidAssetReader`, the Android default source, `io/source.rs:475`). | Hearth targets are MoonBit native and wasm-gc. `moon build --help` (moon 0.1.20261126, run 2026-12-09 in this cell) lists the targets wasm, wasm-gc, js, native, llvm; there is no Android target, and `AAssetManager` exists only inside an Android application process with the NDK, which no Hearth target links. | Native file reader (HAS-045); an Android target would be a native C cross-compile with an `AAssetManager` extern, a new target the owner may add later. | council accepted (ruling Q1/EXC-HAS-001, 2026-12-09, 2-1); owner sign-off pending |

## Owner decisions requested

- EXC-HAS-001 sign-off (the council accepted it as written, ruling Q1/EXC-HAS-001; no requirement added).
- Known Bevy bugs pinned by Bevy tests, now decided by the council: `loading_two_subassets_does_not_start_two_loads` (`crates/bevy_asset/src/lib.rs:2844`, issue 12756) is fixed in HAS-077 (ruling Q5b: one root load, started load count 1), and `get_strong_handle_prevents_reload_when_asset_still_alive` (`lib.rs:2912`, issue 20651) is fixed in the new HAS-158 (rule Q5-rule: no second load while the asset is alive). Both are recorded as named deviations; owner sign-off pending.
- Bridge gaps BG-01..BG-12 (design.md), in particular BG-01 (fetch, shared with hearth-3d BG-13) and BG-06 (PCM playback on wasm-gc).

## Not in this change

Implementation code, Quint models (candidates in tasks.md section 3), and any edit to `selune-bevy-port`, `jenevelle-wasm-gc-wiring` or `docs/`.
