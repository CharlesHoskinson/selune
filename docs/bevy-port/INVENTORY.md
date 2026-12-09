# Bevy v0.20.1 to MoonBit: crate inventory

Task W1-03-BEVY-API-INVENTORY. Source: `/home/charl/code/selune-cells-bevy/inputs/bevy-v0.20.1` (workspace `version = "0.20.1"`, `rust-version = "1.97.1"`, root `Cargo.toml` lines 3 and 13). Paths below are relative to `inputs/bevy-v0.20.1/crates/` unless they start with `inputs/`. Evidence tier: L0 (read and counted, nothing built or run).

MoonBit facts in this document are checked against code in this repository where a citation is given (toolchain `moonc v1.0.0-rc1+3c0520448`, `toolchain.lock` line 8). Every MoonBit design without a citation is **proposed, unverified on MoonBit 1.0.0-rc1**.

## How the numbers were measured

- **Rust lines**: physical lines of every `*.rs` file under the crate directory, nested macro and `compile_fail` crates included (named in the row). Sum over 62 crates: 534,079, equal to `wc -l $(find crates -name '*.rs') | tail -1`.
- **Code lines**: the same files, without blank lines and lines that start with `//` (doc comments included): `find CRATE -name '*.rs' -print0 | xargs -0 cat | grep -vE '^\s*$|^\s*//' | wc -l`.
- **Internal dependencies**: `bevy*` keys of `[dependencies]` and every `[target.*.dependencies]` table, read with Python `tomllib`; the `bevy_` prefix is dropped. Entries with `optional = true` are listed after "optional". Nested macro crates (`ecs_macros`, `reflect_derive`, `state_macros`, ...) live inside the parent crate directory and are counted in its row. `bevy_mikktspace` (optional dependency of `bevy_mesh`) is not under `crates/`.
- **Phase check**: a script asserts that no crate requires (non-optional) a crate of a later phase. Target-gated `bevy_android` dependencies (`bevy_asset/Cargo.toml:75-76`, `bevy_winit/Cargo.toml:74-75`, both `cfg(target_os = "android")`) are exempt, since the wasm target never selects them. Result on the map below: 0 violations.
- There is **no `bevy_hierarchy` crate** in v0.20.1. The parent/child hierarchy lives in `bevy_ecs`: `bevy_ecs/src/hierarchy.rs:107` (`pub struct ChildOf`), `:152` (`pub struct Children`), built on `bevy_ecs/src/relationship/mod.rs:111` (`pub trait Relationship`). The brief's phase-2 "hierarchy" is therefore already inside phase 1.

## 1. Crate table (62 crates)

| Crate | Purpose (Cargo `description`) | Rust lines | Code lines | Internal dependencies | Phase | MoonBit construct |
|---|---|---:|---:|---|:-:|---|
| bevy_a11y | Provides accessibility support for Bevy Engine | 283 | 97 | app, derive, ecs; optional: reflect | 5 | host DOM ARIA mirror; low priority |
| bevy_android | Provides android functionality for Bevy Engine. | 10 | 5 | - | 6 | not ported (Android only) |
| bevy_animation | Provides animation functionality for Bevy Engine | 5,526 (incl. nested: macros) | 3,501 | animation_macros, app, asset, color, curve, derive, ecs, math, platform, reflect, time, transform, utils; optional: mesh | 6 | curves over components; after 3D |
| bevy_anti_alias | Provides various anti-aliasing implementations for Bevy Engine | 2,909 | 2,329 | app, asset, camera, core_pipeline, derive, diagnostic, ecs, extract, image, math, reflect, render, shader, utils | 6 | post pass; after 3D |
| bevy_app | Provides core App functionality for Bevy Engine | 6,328 | 3,815 | derive, ecs, platform, tasks, utils; optional: reflect | 1 | package `app`: `struct App`, `trait Plugin { build(Self, App) -> Unit }` held as `&Plugin`, schedule labels as enums |
| bevy_asset | Provides asset functionality for Bevy Engine | 24,411 (incl. nested: macros) | 18,380 | android, app, asset_macros, diagnostic, ecs, platform, reflect, tasks, utils | 3 | package `asset`: `Handle[A]` (id + generation), `Assets[A]` resource, loaders as `&AssetLoader` trait objects, async I/O via `async fn` + host fetch |
| bevy_audio | Provides audio functionality for Bevy Engine | 1,893 | 1,157 | app, asset, ecs, math, reflect, transform | 5 | package `audio`: `AudioPlayer` component, playback through Jenevelle WebAudio host ops |
| bevy_camera | Provides a camera abstraction for Bevy Engine | 5,152 | 3,189 | app, asset, color, derive, ecs, image, math, mesh, reflect, shape, transform, utils, window | 4 | package `camera`: `Camera`, `Projection` enum (ortho first), visibility as components |
| bevy_camera_controller | Premade camera controllers for Bevy | 3,619 | 2,483 | app, camera, color, curve, derive, ecs, image, input, log, math, picking, platform, render, time, transform, window; optional: asset, core_pipeline, gizmos, reflect | 6 | example controllers |
| bevy_clipboard | Provides clipboard support for Bevy Engine | 427 | 278 | app, ecs, log, platform; optional: asset, image | 5 | host extern (navigator.clipboard) |
| bevy_color | Types for representing and manipulating color values | 9,859 (incl. nested: crates/gen_tests) | 7,208 | curve, math; optional: reflect | 2 | package `color`: `Srgba`/`LinearRgba`/`Hsla` structs, conversions as methods |
| bevy_core_pipeline | Provides a core render pipeline for Bevy Engine. | 7,851 | 6,264 | app, asset, camera, color, derive, diagnostic, ecs, extract, image, light, log, math, platform, reflect, render, shader, transform, utils, window | 4 | 2D pass only (clear + sprite pass); 3D/skybox parts deferred |
| bevy_curve | Provides curve functionality for Bevy Engine | 8,559 | 5,235 | math; optional: reflect | 2 | package `curve`: `trait Curve[T]`, easing functions as enums |
| bevy_derive | [proc-macro] Provides derive implementations for Bevy Engine | 765 (incl. nested: compile_fail) | 442 | macro_utils | 1 | proc macro: replaced by a MoonBit pre-build code generator (see section 2, F1) |
| bevy_dev_tools | Collection of developer tools for the Bevy Engine | 5,096 | 3,901 | animation, app, asset, audio, camera, color, diagnostic, ecs, extract, image, input, light, log, math, mesh, picking, platform, reflect, shader, sprite, state, text, time, transform, ui, ui_widgets, window, world_serialization; optional: core_pipeline, pbr, render, ui_render, utils | 6 | dev overlays |
| bevy_diagnostic | Provides diagnostic functionality for Bevy Engine | 1,277 | 913 | app, ecs, platform, tasks, time | 2 | package `diagnostic`: frame-time ring buffers as resources |
| bevy_dylib | Force the Bevy Engine to be dynamically linked for faster linking | 62 | 11 | internal | 6 | not ported (dynamic linking) |
| bevy_ecs | Bevy Engine's entity component system | 124,775 (incl. nested: compile_fail, macros, macro_logic) | 75,020 | ecs_macros, platform, ptr, tasks, utils; optional: reflect | 1 | core package `ecs`: `struct World`, generic `Query[D,F]` over a trait `QueryData`, column storage as `Array[T]` per component in a type-erased trait-object column (`&Column`), `Entity` as packed `UInt64` |
| bevy_encase_derive | [proc-macro] Bevy derive macro for encase | 38 | 34 | macro_utils | 4 | proc macro: replaced by generator-emitted std140 packers |
| bevy_extract | Provides extract functionality between ECS worlds for Bevy Engine | 2,076 (incl. nested: macros) | 1,434 | app, camera, derive, ecs, extract_macros, log, platform, reflect, time, utils | 4 | merged into the render package: extract systems copy main-world components to a render world |
| bevy_feathers | A collection of UI widgets for building editors and utilities in Bevy | 11,867 | 9,751 | a11y, app, asset, camera, color, derive, ecs, input, input_focus, log, math, picking, platform, reflect, render, scene, shader, text, ui, ui_render, ui_widgets, window | 5 | styled widget set on top of ui_widgets; low priority |
| bevy_gilrs | Gamepad system made using Gilrs for Bevy Engine | 503 | 417 | app, ecs, input, platform, time | 6 | gamepad via host Gamepad API extern instead of gilrs |
| bevy_gizmos | Provides gizmos for Bevy Engine | 8,760 (incl. nested: macros) | 6,200 | app, asset, camera, color, curve, ecs, gizmos_macros, input, log, math, reflect, shape, time, transform, utils, window; optional: mesh | 6 | immediate-mode debug lines |
| bevy_gizmos_render | Provides gizmos rendering for Bevy Engine | 2,031 | 1,778 | app, asset, camera, color, core_pipeline, ecs, extract, gizmos, image, log, material, math, mesh, reflect, render, shader, shape, transform, utils; optional: pbr, sprite_render | 6 | gizmo line pass |
| bevy_gltf | Bevy Engine GLTF loading | 5,609 | 4,307 | app, asset, camera, color, curve, ecs, image, light, material, math, mesh, platform, reflect, tasks, transform, world_serialization; optional: animation | 6 | glTF loader: Jenevelle `v4_gltf` is prior art |
| bevy_image | Provides image types for Bevy Engine | 8,313 | 6,754 | app, asset, color, ecs, math, platform, reflect, utils | 3 | package `image`: `Image` struct over `Bytes`; decoding delegated to host (createImageBitmap) |
| bevy_input | Provides input functionality for Bevy Engine | 6,910 | 4,318 | app, ecs, math, platform; optional: reflect | 2 | package `input`: `ButtonInput[K]` resource, keyboard/mouse enums fed from Jenevelle canvas events |
| bevy_input_focus | Keyboard focus management | 3,320 | 2,162 | app, camera, ecs, input, math, window; optional: picking, reflect | 5 | focus resource + navigation systems |
| bevy_internal | An internal Bevy crate used to facilitate optional dynamic linking via the 'dynamic_linking' feature | 427 | 352 | android, app, derive, diagnostic, ecs, input, math, platform, ptr, reflect, shape, tasks, time, transform, utils; optional: bevy-settings, a11y, animation, anti_alias, asset, audio, camera, camera_controller, clipboard, color, core_pipeline, curve, dev_tools, extract, feathers, gilrs, gizmos, gizmos_render, gltf, image, input_focus, light, log, material, mesh, pbr, picking, post_process, remote, render, scene, shader, solari, sprite, sprite_render, state, text, ui, ui_render, ui_widgets, window, winit, world_serialization | 6 | not ported (re-export facade); a MoonBit `bevy` facade package instead |
| bevy_light | Keeps the lights on at Bevy Engine | 5,469 | 3,390 | app, asset, camera, color, curve, ecs, image, log, math, mesh, platform, reflect, shape, transform, utils; optional: gizmos | 4 | only the types core_pipeline names (`Skybox`) stubbed; lighting itself phase 6 |
| bevy_log | Provides logging for Bevy Engine | 599 | 324 | app, ecs, platform, utils | 2 | package `log`: `println`/host console extern; no `tracing` spans |
| bevy_macro_utils | A collection of utils for Bevy Engine | 864 | 583 | - | 1 | proc-macro helper: no MoonBit counterpart; logic moves into the generator |
| bevy_material | Provides a material abstraction for Bevy Engine | 1,322 (incl. nested: macros) | 892 | asset, derive, ecs, material_macros, mesh, platform, reflect, shader, utils | 4 | package `material`: `trait Material` + uniform layout records |
| bevy_math | Provides math functionality for Bevy Engine | 7,196 | 4,235 | -; optional: reflect | 2 | package `math`: `Vec2/Vec3/Vec4/Quat/Mat4` structs with `Double`/`Float` fields, operator overloading via `Add`/`Mul` impls |
| bevy_mesh | Provides mesh types for Bevy Engine | 11,927 | 8,549 | app, asset, derive, ecs, encase_derive, math, platform, reflect, shape, transform; optional: mikktspace | 4 | package `mesh`: `Mesh` struct with typed attribute arrays (`FixedArray[Float]`) |
| bevy_pbr | Adds PBR rendering to Bevy Engine | 40,959 | 31,648 | app, asset, camera, color, core_pipeline, derive, diagnostic, ecs, extract, image, light, log, material, math, mesh, platform, reflect, render, shader, shape, tasks, transform, utils; optional: gltf | 6 | 3D PBR: Jenevelle v5 lighting/material packages are prior art |
| bevy_picking | Provides screen picking functionality for Bevy Engine | 5,137 | 3,325 | app, asset, camera, derive, ecs, input, math, platform, reflect, shape, time, transform, window; optional: mesh | 5 | pointer hit tests against sprite/UI bounds |
| bevy_platform | Provides common platform agnostic APIs, as well as platform-specific features for Bevy Engine | 5,672 | 2,809 | - | 1 | not ported: MoonBit core supplies collections/time; host time via Jenevelle extern |
| bevy_post_process | Provides post process effects for Bevy Engine. | 4,252 | 3,107 | app, asset, camera, color, core_pipeline, curve, derive, ecs, extract, image, math, platform, reflect, render, shader, utils | 6 | post passes; Jenevelle `v5_postfx` prior art |
| bevy_ptr | Utilities for working with untyped pointers in a more safe way | 1,676 | 656 | - | 1 | not ported line for line: no raw pointers in MoonBit; replaced by typed `Array[T]` columns behind a trait object |
| bevy_reflect | Dynamically interact with Rust types | 44,578 (incl. nested: compile_fail, derive) | 29,703 | platform, ptr, reflect_derive, utils | 3 | reduced: codegen-emitted `TypeInfo` registry (field names, getters/setters as closures); full dynamic `Reflect` not ported |
| bevy_remote | The Bevy Remote Protocol | 5,547 | 3,667 | app, color, derive, dev_tools, ecs, log, platform, reflect, tasks, utils; optional: asset, render | 6 | BRP JSON-RPC server; needs reflection; not ported |
| bevy_render | Provides rendering functionality for Bevy Engine | 37,678 (incl. nested: macros) | 26,181 | app, asset, camera, color, derive, diagnostic, ecs, encase_derive, extract, extract_macros, image, log, material, material_macros, math, mesh, platform, reflect, render_macros, shader, shape, tasks, time, transform, utils, window | 4 | replaced: render world + extract over Jenevelle WebGL2 ABI ops, not wgpu |
| bevy_scene | Provides scene functionality for Bevy Engine | 9,156 (incl. nested: macros) | 6,348 | app, asset, derive, ecs, log, platform, reflect, scene_macros, utils | 5 | package `scene`: scene descriptions as data, built by generator from `.mbt` templates |
| bevy_settings | User settings framework for Bevy Engine | 1,481 | 1,019 | app, ecs, ecs_macros, log, platform, reflect, tasks, time | 6 | user settings persisted through host storage |
| bevy_shader | Provides shader asset types and import resolution for Bevy | 1,181 | 963 | asset, platform, reflect, utils | 4 | package `shader`: shader source records (GLSL ES 3.00 for WebGL2) |
| bevy_shape | Provides primitive shape data definitions for Bevy Engine | 11,587 | 8,532 | math; optional: reflect | 2 | package `shape`: primitive structs + `trait Bounded2d/Bounded3d` |
| bevy_solari | Provides raytraced lighting for Bevy Engine | 4,995 | 4,085 | anti_alias, app, asset, camera, color, core_pipeline, derive, diagnostic, ecs, image, light, math, mesh, pbr, platform, reflect, render, shader, transform, utils | 6 | ray tracing; not portable to WebGL2 (requires wgpu ray queries) |
| bevy_sprite | Provides sprite functionality for Bevy Engine | 2,063 | 1,517 | app, asset, camera, color, derive, ecs, image, log, math, mesh, reflect, transform; optional: picking, text, window | 4 | package `sprite`: `Sprite`, `TextureAtlas` components |
| bevy_sprite_render | Provides sprite rendering functionality for Bevy Engine | 7,233 | 5,787 | app, asset, camera, color, core_pipeline, derive, ecs, extract, image, material, math, mesh, platform, reflect, render, shader, shape, sprite, transform, utils; optional: text | 4 | sprite batching into Jenevelle arena buffers, one draw per batch |
| bevy_state | Finite state machines for Bevy | 4,641 (incl. nested: macros) | 2,868 | ecs, platform, state_macros, utils; optional: app, reflect | 1 | package `state`: `trait States : Eq + Hash`, `State[S]`/`NextState[S]` resources, transitions as systems |
| bevy_tasks | A task executor for Bevy Engine | 3,564 | 2,245 | platform | 1 | package `tasks` (single-threaded only): `TaskPool` that runs closures inline; `async fn` for futures |
| bevy_text | Provides text functionality for Bevy Engine | 6,328 | 4,448 | app, asset, clipboard, color, derive, ecs, image, log, math, platform, reflect, utils | 5 | package `text`: layout of glyph runs; glyph rasterisation by host canvas 2D |
| bevy_time | Provides time functionality for Bevy Engine | 3,456 | 1,757 | app, ecs, platform; optional: reflect | 1 | package `time`: plain structs `Time[T]`, `Timer`, `Stopwatch` over `Double`/`Int64` nanos; clock from a host extern |
| bevy_transform | Provides transform functionality for Bevy Engine | 2,808 | 1,801 | math, tasks; optional: app, ecs, reflect, utils | 2 | package `transform`: `Transform`/`GlobalTransform` components, propagation system over `ChildOf`/`Children` (from `ecs`) |
| bevy_ui | A custom ECS-driven UI framework built specifically for Bevy Engine | 16,328 | 11,924 | a11y, app, asset, camera, color, derive, ecs, image, input, input_focus, log, math, platform, reflect, sprite, text, time, transform, utils, window; optional: picking | 5 | package `ui`: node tree as ECS entities; flex layout (taffy) to be re-implemented or reduced |
| bevy_ui_render | Provides rendering functionality for Bevy UI | 7,207 | 6,121 | a11y, app, asset, camera, color, core_pipeline, derive, ecs, extract, image, input_focus, math, mesh, platform, reflect, render, shader, sprite, sprite_render, text, transform, ui, utils | 5 | UI quads through the phase-4 sprite batcher |
| bevy_ui_widgets | Unstyled common widgets for Bevy Engine | 6,704 | 5,206 | a11y, app, camera, ecs, input, input_focus, log, math, picking, platform, reflect, text, time, ui, window | 5 | headless widget state machines (Jenevelle `kit` is prior art) |
| bevy_utils | A collection of utils for Bevy Engine | 1,214 | 754 | platform | 1 | small helpers folded into `ecs`/`app` (hash maps from core `Map`/`HashMap`) |
| bevy_window | Provides windowing functionality for Bevy Engine | 3,172 | 1,672 | app, ecs, input, math, platform; optional: asset, image, reflect | 4 | package `window`: `Window` component mirroring the canvas size/DPR |
| bevy_winit | A winit window and input backend for Bevy Engine | 4,928 | 4,063 | a11y, android, app, derive, ecs, input, input_focus, log, math, platform, reflect, tasks, window; optional: asset, image | 6 | not ported: replaced in phase 4 by a Jenevelle canvas/input host plugin |
| bevy_world_serialization | Provides ECS World serialization functionality for Bevy Engine | 4,501 | 3,276 | app, asset, camera, derive, ecs, platform, reflect, transform, utils | 5 | JSON via MoonBit `ToJson`/`FromJson` derives on registered components |

### Phase totals

| Phase | Crates | Rust lines | Code lines |
|:-:|--:|--:|--:|
| 1 | 10 | 152,955 | 90,949 |
| 2 | 8 | 48,795 | 32,566 |
| 3 | 3 | 77,302 | 54,837 |
| 4 | 12 | 85,162 | 59,872 |
| 5 | 12 | 73,151 | 54,093 |
| 6 | 17 | 96,714 | 72,873 |

### Phase changes from the brief, forced by dependencies

- **`bevy_reflect` is phase 3, not phase 5.** It is optional in every phase-1 crate (`bevy_ecs/Cargo.toml:92-95` `optional = true`; `bevy_app/Cargo.toml:86`; `bevy_state/Cargo.toml:52`; `bevy_time/Cargo.toml:53`), but required by `bevy_asset`, `bevy_image`, `bevy_camera`, `bevy_mesh`, `bevy_render` and others. That adds 44,578 Rust lines (36,269 in `src/`) to phase 3 unless the port replaces Reflect with the reduced registry of F6 below. **Coordinator decision needed.**
- **`bevy_diagnostic` is phase 2**: required by `bevy_asset/Cargo.toml:29` and `bevy_render/Cargo.toml:55`; its own dependencies are phase-1 crates only.
- **`bevy_light` is phase 4**: `bevy_core_pipeline/Cargo.toml:28` requires it, only for `Skybox` (`bevy_core_pipeline/src/lib.rs:23`, `src/skybox/mod.rs:11`). Its `bevy_gizmos` dependency is optional (`bevy_light/Cargo.toml:29`). A 2D port can stub `Skybox` and leave lighting in phase 6.
- **`bevy_winit` is phase 6 (not ported)**: it requires `bevy_a11y` and `bevy_input_focus` (phase 5). Phase 4 replaces it with a Jenevelle canvas/input host plugin.
- **`bevy_color`, `bevy_curve`, `bevy_shape`, `bevy_log` are phase 2**: `bevy_image` (phase 3) requires `bevy_color`, which requires `bevy_curve`; all are host-free.
- **Support crates in phase 1**: `bevy_ecs` requires `bevy_ptr`, `bevy_utils`, `bevy_platform` (`bevy_ecs/Cargo.toml:91, 97, 99`) and `bevy_app` requires `bevy_derive` (`bevy_app/Cargo.toml:84`). `bevy_ptr`, `bevy_platform`, `bevy_derive` and `bevy_macro_utils` do not port line for line (see their rows).

## 2. Rust features that do not map directly to MoonBit

MoonBit facts used below, with evidence in this repository: `#derive(Eq, Debug)` before a declaration (`libs/cells/types.mbt:9`; rule in `docs/TOOLCHAIN-FACTS.md:145`); traits and open traits (`libs/crypto_custody/journal.mbt:37`, `libs/ramdisk/pki/vault.mbt:195`); trait objects `&Trait` (`libs/crypto_custody/provider.mbt:167`); generic structs (`libs/crypto_execution/coordinator.mbt:133`); `async fn` with generics (`libs/runtime/async_rt/effect_async.mbt:77`); mutable globals through `Ref[T]` (`libs/silverfire_mt_web/kernel.mbt:34`). Built-in derives are a fixed set; I found no user-defined derive or procedural macro in MoonBit, and no runtime type identifier (`rg 'Any|type_id|TypeId'` over `libs/runtime` finds none).

| ID | Rust feature | Evidence (file:line) | Why it does not map | Proposed MoonBit design |
|---|---|---|---|---|
| F1 | Derive and proc macros (`#[derive(Component)]`, `Resource`, `Event`, `States`, `Bundle`, `SystemParam`) | `bevy_ecs/macros/src/lib.rs:876` (`pub fn derive_component`); use at `bevy_ecs/src/lib.rs:179`; `bevy_state/macros/src/lib.rs:14` (`#[proc_macro_derive(States)]`) | MoonBit has only built-in derives; no user macros | A pre-build generator (a MoonBit CLI run by `moon` pre-build or the Jenevelle `codegen` package pattern, `libs/jenevelle/codegen`) reads `///| @component` style annotations and writes `impl Component for T` files. Hand-written impls are allowed for the first slice. |
| F2 | Function systems via `SystemParam` over fn arity | `bevy_ecs/src/system/system_param.rs:219` (`pub unsafe trait SystemParam`); `bevy_ecs/src/system/function_system.rs:919` (`macro_rules! impl_system_function`), `:995` (`all_tuples!(impl_system_function, 0, 16, F)`); `bevy_ecs/src/system/mod.rs:183` (`pub trait IntoSystem`) | Needs variadic generics or macro expansion over 0..16 tuple arities; MoonBit has neither | Generator emits `system1[P1]` ... `systemN` adaptors for the arities used, or systems take one `SystemContext` and fetch params explicitly (`ctx.query[Pos]()`). Access sets are declared in a returned `Access` record instead of derived from the signature. |
| F3 | `TypeId` and `Any` | `bevy_ecs/src/component/register.rs:165` (`TypeId::of::<T>()` to register a component); `bevy_ecs/src/schedule/schedule.rs:299` (`TypeIdHashMap<Box<dyn Any>>`); `bevy_ecs/src/label.rs:30` (`downcast_ref::<T>()`); `bevy_app/src/plugin.rs:57` (`pub trait Plugin: Downcast + Any + Send + Sync`) | No runtime type id or downcast | Each component type gets a generated `ComponentId` from a global `Ref[Int]` counter at registration (`World::register[T : Component]` calls `T::component_id()`, generated). Heterogeneous stores hold `&ErasedColumn` trait objects; downcast becomes a generated `as_column_of_T` match over an enum of known stores, or a typed store keyed by id. |
| F4 | Unsafe archetype and table storage, untyped pointers | `bevy_ecs/src/storage/table/mod.rs:204` (`pub struct Table`), `:228` (`unsafe fn swap_remove_unchecked`); `bevy_ecs/src/storage/table/column.rs:27` (`pub struct Column`); `bevy_ecs/src/storage/blob_array.rs:25` (`drop: Option<unsafe fn(OwningPtr<'_>)>`); `bevy_ecs/src/archetype.rs:388` (`pub struct Archetype`); `bevy_ptr/src/lib.rs:291` (`pub struct Ptr<'a, ...>(NonNull<u8>, ...)`). 2,373 lines in `bevy_ecs/src` match `unsafe (fn|impl|trait|{)` | No raw pointers or byte-blob columns in safe MoonBit; wasm-gc objects are GC references | Archetype tables keep one `Array[T]` per component behind a `&ErasedColumn` trait (`swap_remove(row)`, `len()`, `move_row_to(other, row)`); typed access goes through generated code from F1. Drop hooks become optional closures. Same archetype/table split, no unsafe. |
| F5 | Lifetimes in queries and system params | `bevy_ecs/src/system/query.rs:487` (`pub struct Query<'world, 'state, D, F>`); `bevy_ecs/src/system/system_param.rs:310` (`type Item<'w, 's> = Query<'w, 's, D, F>`); `bevy_ecs/src/query/world_query.rs:44` (`pub unsafe trait WorldQuery`), `bevy_ecs/src/query/fetch.rs:324` (`pub unsafe trait QueryData`) | MoonBit has no lifetimes or borrow checker; aliasing `&mut` rules cannot be enforced by type | `Query[D, F]` holds the `World` reference and a cached archetype list; conflicting access (two mutable views of one component) is rejected at schedule build time from declared `Access` sets, and at run time by a borrow flag per column in debug builds. |
| F6 | `Reflect` (dynamic type introspection) | `bevy_reflect/src/reflect.rs:106` (`pub trait PartialReflect`), `:429` (`pub trait Reflect: PartialReflect + DynamicTyped + Any`); `bevy_reflect/derive/src/lib.rs:417` (`pub fn derive_reflect`); 44,578 lines | Built on `Any`, derive macros and `dyn` dispatch over unknown types | Reduced registry: generator emits per type a `TypeInfo` (name, fields, getters/setters as closures over `Json`) plus `ToJson`/`FromJson` derives for scenes; no dynamic patching of arbitrary types. Phase-1 crates build with the `bevy_reflect` feature off. |
| F7 | `Send`/`Sync` bounds and the multithreaded executor | `bevy_ecs/src/component/mod.rs:530` (`pub trait Component: Send + Sync + 'static`); `bevy_ecs/src/bundle/mod.rs:202` (`pub unsafe trait Bundle: ... + Send + Sync + 'static`); `bevy_ecs/src/schedule/executor/multi_threaded.rs:86` (`pub struct MultiThreadedExecutor`); `bevy_tasks/src/task_pool.rs:135` (`pub struct TaskPool`) | wasm-gc MoonBit runs on one thread; no thread-safety markers | Drop the bounds. Port only `SingleThreadedExecutor` (`bevy_ecs/src/schedule/executor/single_threaded.rs:32`) and the single-threaded task pool (`bevy_tasks/src/single_threaded_task_pool.rs:84`). Parallel CPU work, if any, goes to Jenevelle workers as message passing in a later phase. |
| F8 | Trait objects with generic methods / `'static` type-keyed traits for events and messages | `bevy_ecs/src/event/mod.rs:89` (`pub trait Event: Send + Sync + Sized + 'static`); `bevy_ecs/src/message/mod.rs:100` (`pub trait Message`); observers store `Box<dyn AnyNamedSystem>` at `bevy_ecs/src/observer/distributed_storage.rs:210` | Type-keyed dispatch relies on F3 | `Messages[M]` resource per message type (double buffer, as in Bevy); observers registered per generated event id holding `(World, Entity, M) -> Unit` closures. |
| F9 | `async`/`Future` executors | `bevy_tasks/src/single_threaded_task_pool.rs:188` (`pub fn spawn<T>`), `:277` (`Fut: Future<Output = T> + 'scope + MaybeSend`) | Rust futures and wakers do not map one to one | MoonBit `async fn` (`libs/runtime/async_rt/effect_async.mbt:77`) for asset I/O; frame systems stay synchronous. |
| F10 | `unsafe` world cells and command queues of erased closures | `bevy_ecs/src/world/command_queue.rs:33` (`unsafe fn(value: OwningPtr<Unaligned>, ...)`); `bevy_ecs/src/system/commands/mod.rs:113` (`unsafe impl Send for Commands`) | Byte-packed command buffer with function pointers | `Commands` as `Array[(World) -> Unit]` closures applied at sync points. |

## 3. Phase-1 size estimate (measured counts)

Brief's phase-1 crates (`bevy_ecs`, `bevy_app`, `bevy_state`, `bevy_time`, `bevy_tasks`):

| Measure | Lines | How |
|---|--:|---|
| All `*.rs` lines | 142,764 | per-crate sums from section 1 |
| Code lines (no blanks, no `//` lines) | 85,705 | `grep -vE` count above |
| `src/` only (no nested macro, `compile_fail`, examples, benches) | 137,845 | nested dirs removed: 4,613 lines |
| minus in-file test tails | 111,195 | 26,650 lines from `#[cfg(test)] mod tests` to end of file (heuristic: assumes tests are the last module in a file) |
| minus multithreaded / reflect code | 106,179 | `wc -l`: `bevy_ecs/src/schedule/executor/multi_threaded.rs` 1,119; `bevy_ecs/src/query/par_iter.rs` 665; `bevy_tasks/src/task_pool.rs` 974; `bevy_tasks/src/thread_executor.rs` 133; `bevy_tasks/src/usages.rs` 109; `bevy_ecs/src/reflect/` 2,016; total 5,016 |
| **Same scope, code lines only** | **58,383** | non-blank, non-`//` lines of that scope, measured by script |

Support crates required by the five (`bevy_ptr`, `bevy_utils`, `bevy_platform`, `bevy_derive`, `bevy_macro_utils`): 10,191 Rust lines, 5,244 code lines. Most of it is replaced by MoonBit core or the generator (F1, F4), not translated.

Phase-1 Rust source to port: about **58,383 code lines** (measured, scope above), out of 142,764 physical lines. The MoonBit size depends on a Rust-to-MoonBit line ratio that has not been measured; any ratio is an assumption. The largest single item is `bevy_ecs`: 124,775 physical lines, 75,020 code lines.

## 4. Positive control: phase assignment against Cargo.toml

**In phase 1: `bevy_time`.** `bevy_time/Cargo.toml` `[dependencies]` (line 49):
```
51:bevy_app = { path = "../bevy_app", version = "0.20.1", default-features = false }
52:bevy_ecs = { path = "../bevy_ecs", version = "0.20.1", default-features = false }
53:bevy_reflect = { path = "../bevy_reflect", version = "0.20.1", default-features = false, optional = true }
54:bevy_platform = { path = "../bevy_platform", version = "0.20.1", default-features = false }
```
Every required internal dependency is phase 1, `bevy_reflect` is optional, and no host library (wgpu, winit, rodio, gilrs) appears among its external dependencies.

**Out of phase 1: `bevy_audio`.** `bevy_audio/Cargo.toml` line 21 `rodio = { version = "0.22", default-features = false, features = [` under `[dependencies]` (line 11), and again for wasm at line 29 under `[target.'cfg(target_arch = "wasm32")'.dependencies]` (line 27). It also requires `bevy_asset` (phase 3) and `bevy_transform` (phase 2). It needs an audio host, so it is not host-free: phase 5.

**Deliberately wrong assignment: `bevy_render` in phase 1.** `bevy_render/Cargo.toml` `[dependencies]` (line 46) holds, with no `optional` key:
```
90:wgpu = { version = "30", default-features = false, features = [
...
96:] }
97:wgpu-types = { version = "30", default-features = false }
```
(line 128 is a second `wgpu` entry, under `[dev-dependencies]` at line 124, for the `noop` test backend). wgpu is a GPU host API, which contradicts "host-free core". Running the phase checker with `bevy_render = 1` reports 16 violations, among them `bevy_render(1) requires bevy_asset(3)`, `bevy_render(1) requires bevy_camera(4)`, `bevy_render(1) requires bevy_window(4)`. With the map in section 1 it reports 0.

## 5. Notes for the coordinator

- Jenevelle prior art for later phases (from `inputs/seat-a-jenevelle.md`): `v4_gltf`, `v5_lighting`, `v5_postfx`, `kit` (headless widgets). Seat A reports that MoonBit wasm-gc cannot yet draw with WebGL through Jenevelle (line 12); phase 4 depends on W1-04 wiring.
- `bevy_solari` requires `wgpu` ray tracing (`bevy_solari` external deps include `wgpu`); treat it as not portable to WebGL2.
