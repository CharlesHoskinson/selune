# Design: hearth-assets

## Shape of the port

Hearth assets are packages under `libs/hearth` named after the capabilities: `asset` (ids, handles, storage, paths, I/O, server, loaders, processor), `image`, `shader`, `clipboard` and `audio`. Each package has two layers:

- **Host-free layer**: ids and handles, asset collections and events, path parsing and resolution, the in-memory, gated and embedded sources, loader selection, load states, meta files (RON), the processor and its transaction log over the reader and writer traits, image data and pixel access, image decoders, KTX2 and DDS parsing, atlas packing, shader preprocessing and caching, volume arithmetic and playback settings. It uses no `extern` and builds for `native` and `wasm-gc` with the same `.mbti`. 132 of 157 requirements live only here ("Bridge ops: none (host-free); bridge gaps: none").
- **Host layer**: the default asset source, web sources, file and embedded watchers, the system clipboard and the audio output device. Each sits behind a MoonBit trait (`AssetReader`, `AssetWriter`, `AssetWatcher`, `ClipboardHost`, `AudioHost`) with one implementation per target: Jenevelle ABI v3 ops on wasm-gc, and `moonbitlang/x/fs` plus C FFI host externs on native.

Asynchronous loading uses MoonBit `async` over a single-threaded executor on both targets. Bevy's task-pool parallelism shows only in completion order, which the requirements do not fix. GPU upload of images, `RenderAssetUsages` handling in the render world and shader module creation on a device are owned by the `bevy_render` port; HAS-014 states only the flag values.

## Rust features without a MoonBit counterpart (INVENTORY.md section 2)

These are design work, not exceptions. The behaviour is in the requirements; the strategy is here.

| Rust feature | Example | MoonBit strategy |
| --- | --- | --- |
| Derive macros `Asset`, `VisitAssetDependencies` with `#[dependency]` fields (F1) | `crates/bevy_asset/macros/src/lib.rs:18`, `:37` | Pre-build generator (the `libs/jenevelle/codegen` pattern) emits `impl Asset` and a `visit_dependencies` method that walks every field marked as a dependency, through `Option`, `Array`, `FixedArray`, `Map` values and sets (HAS-027). |
| `TypeId`, `dyn Any` downcasts, type-erased loaders, savers and processors (F3) | `ErasedAssetLoader` (`crates/bevy_asset/src/loader.rs:55`) | Generated `AssetTypeId` (stable integer plus type path string) per asset type; erased values are trait objects carrying that id; a downcast compares ids and returns `Result` (HAS-080). Lookup by type path and short type path uses the generated strings (HAS-087). |
| `Reflect` for handles and `ReflectAsset` (F2) | `crates/bevy_asset/src/reflect.rs` | Uses the reflection port of W2-04; the generator registers `ReflectAsset` and `ReflectHandle` type data per asset type (HAS-012, HAS-011). |
| `Arc` strong counts, `Drop` of the last strong handle (F5) | `StrongHandle` (`crates/bevy_asset/src/handle.rs`) | MoonBit has no destructor. Strong handles hold a shared counter cell; release is explicit (`Handle::drop`) with scoped helpers; the tracking pass reads the drop queue as Bevy does (HAS-009, HAS-070). Implicit drop is not reproducible; behaviour after an explicit release is. |
| `Send`/`Sync`, `Mutex`, channels (F7) | `AssetIndexAllocator` (`crates/bevy_asset/src/assets.rs`) | Single-threaded queues; the recycle order stays FIFO as in Bevy (HAS-002). |
| `async fn` traits, `StackFuture`, `AsyncRead`/`AsyncSeek` (F9) | `AssetReader` (`crates/bevy_asset/src/io/mod.rs`) | MoonBit `async fn` in traits; a `Reader` trait with `read`, `seek` and `read_to_end`. `STACK_FUTURE_SIZE` has no behaviour of its own and maps to the reader contract requirement. |
| `bitflags!` | `RenderAssetUsages` (`crates/bevy_asset/src/render_asset.rs`) | `UInt` constants with the same bit positions. |
| `cfg(feature)` and `cfg(target_arch)` | image formats, audio formats, clipboard backends | Build options in `moon.pkg.json` per target; target-specific behaviour is stated with EARS "Where the target is ..." sentences. |

## External crate boundary

Versions are from each crate's `Cargo.toml` in `inputs/bevy-v0.20.1`. No external source was downloaded: every row is "source not pinned".

| Crate | Version | Used by | Requirements that depend on it | Port strategy |
| --- | --- | --- | --- | --- |
| ron | 0.12 | bevy_asset | HAS-085 | Port a RON reader and writer for the meta subset. Source not pinned. |
| serde | 1 | bevy_asset, bevy_image, bevy_shader | HAS-085, HAS-013, HAS-112, HAS-113 | Generated RON and JSON codecs with per-field defaults. Source not pinned. |
| uuid | 1.21.0 | bevy_asset | HAS-003, HAS-006 | `moonbitlang/x/uuid` or a port of parse, format and the 128-bit value. Source not pinned. |
| blake3 | 1.8 | bevy_asset | HAS-090 | Port BLAKE3 so processed-info hashes match Bevy byte for byte. Source not pinned. |
| async-broadcast, async-channel, crossbeam-channel, async-lock, async-fs, async-io, futures-util, futures-io, futures-lite, blocking, stackfuture, atomicow, either | 0.7.2, 2, 0.5, 3.0, 2.0, 2.6, 0.3, 0.3, 2.0.1, 1.6, 0.3, 1.1, 1.13 | bevy_asset, bevy_image | none directly (scheduling and storage) | MoonBit `async`, single-threaded queues and `Bytes`. Source not pinned. |
| downcast-rs, disqualified | 2, 1.0 | bevy_asset | HAS-080, HAS-087 | Generated type ids and short type paths. Source not pinned. |
| notify-debouncer-full | 0.7.0 (optional) | bevy_asset | HAS-048, HAS-056 | Native host watcher with a MoonBit debouncer (BG-03). Source not pinned. |
| ureq | 3 (optional) | bevy_asset | HAS-052, HAS-053 | Native host HTTP client (BG-04); wasm-gc uses fetch (BG-01). Source not pinned. |
| wasm-bindgen, web-sys, js-sys, wasm-bindgen-futures | 0.2, 0.3, 0.3, 0.4 | bevy_asset, bevy_clipboard | HAS-046, HAS-047, HAS-142 | Jenevelle ABI v3 ops and gaps BG-01, BG-02. Source not pinned. |
| bitflags | 2.3 | bevy_asset, bevy_image | HAS-014, HAS-106 | `UInt` constants. Source not pinned. |
| thiserror, derive_more | 2, 2 | all five | every error requirement | MoonBit `suberror` types with the same messages. Source not pinned. |
| tracing | 0.1 | all five | warning requirements (HAS-052, HAS-142, HAS-043) | The `bevy_log` port. Source not pinned. |
| image | 0.25.2 | bevy_image | HAS-109, HAS-110, HAS-111, HAS-120, HAS-116 | Port the decoders (PNG, JPEG, BMP, TGA, QOI, PNM, Farbfeld, HDR, GIF, ICO, TIFF, WebP, OpenEXR) and the PNG encoder; same code on both targets. Source not pinned. |
| wgpu-types | 30 | bevy_image, bevy_shader, bevy_clipboard | HAS-099, HAS-103, HAS-107, HAS-106 | MoonBit enums for texture formats, extents, sampler descriptors and features. Source not pinned. |
| bytemuck, half | 1.5, 2.4.1 | bevy_image | HAS-103, HAS-111 | Explicit little-endian packing; port f16 conversion. Source not pinned. |
| guillotiere | 0.7.0 | bevy_image | HAS-129 | Port the guillotine allocator so allocations match Bevy. Source not pinned. |
| rectangle-pack | 0.4 | bevy_image | HAS-128 | Port the packer so placements match. Source not pinned. |
| ddsfile | 0.6.0 (optional) | bevy_image | HAS-119 | Port DDS header parsing. Source not pinned. |
| ktx2 | 0.5.0 (optional) | bevy_image | HAS-117 | Port KTX2 header, level index and DFD parsing. Source not pinned. |
| flate2, zstd, ruzstd | 1.0.22, 0.13.3, 0.9.0 (optional) | bevy_image | HAS-117 | Port inflate and zstd decode. Source not pinned. |
| basis-universal | 0.3.0 (optional) | bevy_image | HAS-118, HAS-121 | Transcoder: port or host (BG-10). Encoder: native host (BG-09). Source not pinned. |
| ctt | 0.5 (optional) | bevy_image | HAS-121, HAS-122, HAS-123, HAS-124 | Native host BCn and ASTC encoders (BG-09); format choice logic ported. Source not pinned. |
| serde_json | 1.0.140 | bevy_image | HAS-112 | MoonBit `@json`. Source not pinned. |
| wesl | 0.6.0 (naga-ext) | bevy_shader | HAS-131, HAS-135, HAS-138, HAS-139 | Port the WESL and WGSL preprocessor (imports, conditional compilation, constants). Validation and translation belong to the render device (hearth-3d). Source not pinned. |
| arboard | 3.6.1 (optional) | bevy_clipboard | HAS-142, HAS-143, HAS-144 | Native host clipboard (BG-07). Source not pinned. |
| rodio | 0.22 (with cpal; decoder features mp3, claxon, hound, lewton, symphonia) | bevy_audio | HAS-148, HAS-151, HAS-152, HAS-156, HAS-157, HAS-149 | Port decoders (WAV, Vorbis, FLAC, MP3), sources and the player and spatial player mixing; output PCM to the host device (BG-05 native, BG-06 wasm-gc). Source not pinned. |

## Bridge ops (ABI v3, `selune.web.v3`)

Op names are those of `docs/jenevelle-wasm-gc/WIRING-GAPS.md`. Each spec entry lists the groups it needs.

| Group | Ops | Requirements |
| --- | --- | --- |
| OP-LIFE | `bridge_handshake_v3`, `bridge_dispose_v3`, `handle_release_v3`, `arena_register` | HAS-046, HAS-047, HAS-052, HAS-142, HAS-145, HAS-148 |
| OP-AUDIO | `audio_ctx_create`, `audio_ctx_resume`, `audio_ctx_suspend`, `audio_ctx_close`, `audio_ctx_state`, `audio_ctx_current_time`, `audio_create_gain`, `audio_create_buffer_source`, `audio_node_connect`, `audio_node_disconnect`, `audio_param_set_value`, `audio_param_set_value_at_time`, `audio_param_linear_ramp`, `audio_source_set_buffer`, `audio_source_set_loop`, `audio_source_start`, `audio_source_stop`, `audio_source_on_ended` | HAS-145, HAS-148, HAS-149, HAS-151, HAS-152, HAS-156, HAS-157, HAS-161 |
| OP-AUDIO-DECODE | `audio_ctx_decode_arena` | HAS-148, HAS-156, HAS-161 |
| OP-AUDIO-SPATIAL | `audio_create_panner`, `audio_listener_set_pose_arena` | HAS-152 |

Only `handle_release_v3` and the OPFS and Web Locks ops have a MoonBit `extern` today (WIRING-GAPS.md summary); the audio ops need the wiring track before a wasm-gc audio requirement can run. Bevy decodes and mixes audio itself (rodio over cpal), so OP-AUDIO-DECODE and OP-AUDIO-SPATIAL are a fallback that would change decoded sample rates and panning; the parity path is MoonBit decoding and mixing plus BG-06.

## Bridge gaps

Capabilities that ABI v3 or the MoonBit native runtime lacks. Proposed op names follow the ABI v3 style and are proposals for the wiring track, not edits to it.

| ID | Missing capability | Proposed ops or host | Requirements that need it |
| --- | --- | --- | --- |
| BG-01 | Network fetch on wasm-gc for the default, processed, http and https sources (ABI v3 has OPFS only). Same capability as hearth-3d BG-13. | `fetch_into_arena`, `fetch_status`, `fetch_abort` | HAS-046, HAS-047, HAS-052 |
| BG-02 | Browser clipboard text on wasm-gc (`navigator.clipboard.readText`, `writeText`) | `clipboard_read_text_start`, `clipboard_read_text_poll_arena`, `clipboard_write_text_arena` | HAS-142 |
| BG-03 | Native file watching | native `extern "C"` watcher (inotify, kqueue, ReadDirectoryChangesW) | HAS-048, HAS-056, HAS-071 |
| BG-04 | Native HTTP and HTTPS client with TLS | native `extern "C"` client | HAS-052, HAS-053 |
| BG-05 | Native audio output device (PCM stream) | native `extern "C"` device | HAS-145, HAS-148, HAS-149, HAS-151, HAS-152, HAS-156, HAS-157, HAS-161 |
| BG-06 | PCM playback of MoonBit-decoded and mixed samples on wasm-gc (ABI v3 plays only browser-decoded buffers) | `audio_buffer_from_pcm_arena`, or `audio_worklet_create` plus `audio_worklet_write_arena` | HAS-148, HAS-152, HAS-156, HAS-157, HAS-161 |
| BG-07 | Native system clipboard, text and RGBA images | native `extern "C"` clipboard | HAS-140, HAS-142, HAS-143 |
| BG-08 | Native environment variables and executable directory (`BEVY_ASSET_ROOT`, `CARGO_MANIFEST_DIR`, `current_exe`, `BEVY_COMPRESSED_IMAGE_SAVER_ASTC`) | `moonbitlang/x/sys` plus a native `extern "C"` for the executable path | HAS-045, HAS-123 |
| BG-09 | Native texture encoders (BCn, ASTC, Basis Universal encode) | native `extern "C"` encoders | HAS-121, HAS-123, HAS-124 |
| BG-10 | Basis Universal and UASTC transcoder | MoonBit port, or native `extern "C"` plus `basis_transcode_arena` on wasm-gc | HAS-117, HAS-118 |
| BG-11 | Optional browser image decode through `createImageBitmap` and 2D canvas `getImageData`; depended on JWG-008 (canvas 2D ops), which council ruling Q4 dropped; this optional path is therefore not available, and the primary strategy decodes in MoonBit and needs no op. | `image_decode_arena` plus canvas 2D readback | HAS-110 |
| BG-12 | Native rename and seekable reads: `moonbitlang/x/fs` (read_file_to_bytes, write_bytes_to_file, read_dir, create_dir, remove_dir, remove_file, path_exists, is_dir, is_file) has no rename and no seek | native `extern "C"` `rename` and `fseek` | HAS-038, HAS-045 |

Canvas 2D (JWG-008): only the optional BG-11 path depended on it; council ruling Q4 dropped JWG-008, so BG-11 is not pursued.

## Evidence ceiling

| Tier | What can reach it |
| --- | --- |
| L0 | Every requirement once `libs/hearth` tests exist; today no code exists. Host requirements reach L0 on native only after BG-03, BG-04, BG-05, BG-07, BG-08, BG-09, BG-12, and on wasm-gc only after the wiring track and BG-01, BG-02, BG-06. |
| L1 | Candidate Quint models (tasks.md section 3). |
| L2 | Pure kernels through `moon prove`: HAS-001, HAS-033, HAS-035, HAS-153, HAS-154, HAS-125. |
| L3 | Not planned. |

## Checks

Each manifest record runs `bash checks/requirement <capability> <id>`, which prints `verdict=unsupported` and exits 69 until the implementation exists. `checks/coverage_check.mjs` (Node, run under the memory cap) checks `coverage.tsv` against the coverage denominator.

## MARS ledger

`libs/hearth/obligations_assets.mars`, module `HearthAssets`, `source drwatt` bound to this change's `requirements.json`, one row per requirement, `status open`, `scope implementation`, `role gap`, with `covers "<uid>" digest "<digest>"`. Verbs: `REFUSE` for HAS-017, HAS-030, HAS-060, HAS-067, HAS-068, HAS-078, HAS-084, HAS-114, HAS-136, HAS-139, HAS-144; `PROVE` for the rest. Subjects: `hearth_asset`, `hearth_image`, `hearth_shader`, `hearth_clipboard`, `hearth_audio`.
