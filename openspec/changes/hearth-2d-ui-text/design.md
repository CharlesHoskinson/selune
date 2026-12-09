# Design: hearth-2d-ui-text

Evidence ceiling for every requirement here: L0 (spec only). No Quint model is bound yet; candidates are follow-up rows in tasks.md.

## Common MoonBit strategy

- Rust derive macros (Component, Resource, Event, Message, Bundle, SystemSet, Reflect; INVENTORY.md F1, F6): the pre-build generator emits the impls. Behaviour that Bevy gets from a derive (defaults, required components, hooks) is stated in the requirements and generated, not hand-written per type.
- Send/Sync bounds and Arc/atomics (F7): dropped; wasm-gc runs one thread. Shared flags (Arc<AtomicBool>) become a shared Ref cell so clones observe writes (HUI requirements state the observable sharing).
- dyn Any, trait objects and type-keyed registries (F3, F8): generated component ids and typed stores; widget callbacks are closures or one-shot system ids.
- Render-world extraction: Hearth keeps Bevy's split (main world, extract, prepare, queue, draw) as plain MoonBit phases on one thread; on wasm-gc the draw phase issues the Jenevelle gl_* ops named per requirement; on native the same phase drives the native renderer behind the same op interface.
- Shaders: Bevy WGSL is translated to GLSL ES 3.00 for WebGL2 at build time (naga is not ported); uniforms go through gl_uniform_* and gl_buffer_data_arena.

## Group sprite

- Sprites are drawn as Mesh2d. SpriteMeshPlugin gives every Sprite a shared unit quad and a cached SpriteMeshMaterial. Only Text2d fills ExtractedSprites (text2d/mod.rs is the only pusher), so the instanced sprite batcher in render/mod.rs is the Text2d glyph path.
- The material cache relies on Weak<StrongHandle> upgrade failing once every strong handle drops (sprite_mesh/mod.rs:130). wasm-gc has no deterministic drop, so Hearth must keep explicit strong-handle reference counts from bevy_asset; a GC-finalizer design would break HUI-020/HUI-024 test timing.
- Material2d, MaterialExtension2d and ExtendedMaterial2d use generics plus derive(AsBindGroup) (F1, F3). In MoonBit, use a trait with default methods for the shader refs, depth bias and alpha mode, and a generator for the bind-group layout. The ExtendedMaterial2d fallback order is extension, then base.
- Pipeline keys are bit-exact UInt64 or UInt values so that specialization caches key identically. The MSAA bits hold log2 of the sample count.
- WebGL2 path: no storage buffers, so Mesh2d per-object data goes into uniform-buffer batches (mesh.rs:196, :202) and bindless is off (bindless_supported false). Both are fallbacks Bevy already has, so neither is an exception.
- Shaders are WESL. Hearth needs GLSL ES 3.00 equivalents of sprite_material.wesl, functions.wesl (alpha discard, tiling, slicing), color_material.wesl, mesh2d.wesl and tilemap_chunk_material.wesl. Flag constants must match the Rust bit layout.
- 2D wireframes: selection (HUI-033) holds on every target. Edge drawing in the wireframe color is HUI-034 on native (line polygon mode, as Bevy) and HUI-445/HUI-446 on wasm-gc. Council ruling Q1/EXC-HUI-001 (modify): on wasm-gc Hearth probes WEBGL_polygon_mode at startup with gl_has_extension_arena; when present it draws in line polygon mode with the slope bias (HUI-445), and only when absent does it draw the line-list substitute (HUI-446), losing just the exact line raster and the slope depth bias (EXC-HUI-001, narrowed).
- Picking (HUI-011) and bounds (HUI-008, HUI-014) need no host and can be fully unit-tested with the Bevy test vectors.
- Reflect, FromTemplate and Component hooks are F1/F6. SpriteMaterial on_add/on_remove hooks keep a per-entity count (SpriteMaterialCount); keep that count semantics.

## Group text

Strategy: shaping, line layout and glyph raster are ported in MoonBit (parley 0.11 layout and PlainEditor, fontique collection, swash scaler) and run identically on native and wasm-gc.
Why not canvas 2D: the public surface exposes glyph ids (GlyphCacheKey), per-run underline and strikethrough metrics, variation-coordinate hashes in FontAtlasKey and 0-glyph advances for caret reveal; canvas 2D measureText and fillText give none of these, and native has no canvas.
Parity anchors: the embedded FiraMono-subset.ttf, the 1021 px raster of M at size 1479 (font_atlas.rs:299) and the text_edit.rs caret tests; port the font parser (OpenType tables: cmap, hmtx, glyf, CFF, COLR, CBDT) far enough to reproduce them.
Rendering on wasm-gc: atlases stay CPU-side RGBA images as in Bevy; uploading them is the UI and sprite render groups' job through gl_tex_image_2d_arena and gl_tex_sub_image_2d_arena.
Rust-only features (INVENTORY F1-F10): Component, Resource and Reflect derives come from the F1 generator; require attributes become generated required-component lists. EditableTextFilter wraps a closure (Char) -> Bool instead of Arc dyn Fn (F3, F7). TextSection becomes a trait with get_text and set_text; TextWriter returns change-tracked handles instead of Mut. TextIterScratch keeps one reusable Array stack.
Async paste (F9): ClipboardRead is a pollable handle; the pending-paste barrier is kept exactly, so native (synchronous) and wasm (asynchronous) orderings match.
Fonts: Font holds bytes plus alias; the collection registers each face twice (family name and asset_id alias) so handles resolve unambiguously.
System font discovery stays an opt-in feature as in Bevy; native backends (fontconfig, CoreText, DirectWrite) are host externs; wasm-gc has no op (bridge gap).

## Group uicore

- All items here are plain data plus pure functions; they port as MoonBit structs and enums with derive(Eq, Show, Default) where Bevy derives them; Val PartialEq and CornerRadius PartialEq are hand-written to keep the zero-across-units and Auto-axis rules (HUI-098, HUI-110).
- Rust generic constructor traits (ValNum, T: From<GridTrack>, impl Into<CornerRadius>) become overloaded helpers: px(Double) plus px_int(Int), and explicit GridTrack to RepeatedGridTrack or Array conversions. Observable values stay identical (HUI-103, HUI-122, HUI-123).
- const items (Val::ZERO, UiRect::DEFAULT, LinearGradient::TO_RIGHT) become top-level let bindings; f32 semantics: MoonBit Float is 32-bit, use it for Val payloads so f32::MAX and clamps match.
- GridPlacement uses Int with 0 as invalid; constructors call abort with the Bevy panic text (HUI-125), matching panic semantics on native and wasm-gc.
- Required components (Node, UiTransform, FixedNode) come from the F1 generator: the Component impl lists the required set so insertion adds defaults (HUI-117, HUI-154, HUI-118).
- Interaction-state observers (HUI-157..HUI-160) are registered by the UI plugin as F8 observer closures on Add and Remove of the marker components; Pressed has none.
- Affine2, Rot2, Mat2 and Rect come from the Hearth math port; UiGlobalTransform wraps Affine2 and try_inverse checks the 2x2 determinant against 0 exactly.
- Nothing here needs a Jenevelle op: rendering of gradients, shadows, outlines and borders belongs to the ui-render group; this group only fixes the values those renderers read.
- Reflect and serde derives are covered by the reduced Reflect registry (F6) and are not requirements here.

## Group uilayout

- Components (Text, ImageNode, ViewportNode, markers) use the F1 generator; #[require] lists become generated required-component tables checked by L-/W- scenarios.
- NodeMeasure is a MoonBit enum Fixed | Text | Image | Custom(&Measure trait object); Custom covers TextInputMeasure.
- UiSurface holds a ported taffy tree keyed by Entity in a Map; NodeId is an Int slot key. No Send/Sync wrappers (F7).
- UiChildren and UiRootNodes are plain functions over the world with a ghost_nodes build flag (two implementations behind one interface, matching the Bevy cfg split).
- Systems are registered with explicit Access sets (F2); set ordering per HUI-182.
- Rendering path on wasm-gc is outside this group: layout output is ComputedNode and UiGlobalTransform, consumed by the ui-render group via gl_* ops. Viewport target resize (HUI-196) resizes an Image asset; the GPU upload belongs to the render group.
- Deprecated Interaction and Button are kept for parity in 0.20.1 and marked deprecated in MoonBit docs.

## Group uirender

- Extraction is pure data: MainEntity -> (camera render entity, ordered map render entity -> ExtractedUiNode). Port as typed MoonBit structs; ExtractedUiItem as an enum (Node | Glyphs). These are host-free and testable on native without a GPU (HUI-209-R11, HUI-228-R19).
- Generics over UiMaterial (trait with associated Data, AsBindGroup) become a MoonBit trait plus a per-material plugin instance; AsBindGroup derive (INVENTORY F1) is replaced by a generator emitting the bind layout; Send/Sync/dyn Any are design-only.
- Shaders: ui.wesl, gradient.wesl, box_shadow.wesl, ui_texture_slice.wesl, ui_material.wesl must be translated to GLSL ES 3.00 for wasm-gc/WebGL2; shader_defs ANTI_ALIAS and SHADOW_SAMPLES become #define lines. Flag constants (HUI-222) must match the GLSL side.
- Vertex attribute 'flags' is u32: needs gl_vertex_attrib_i_pointer (present).
- Index format is u32 (draw_indexed Uint32): WebGL2 supports UNSIGNED_INT indices natively; use gl_draw_elements with type UNSIGNED_INT.
- Clipping is CPU side, so wasm-gc needs no scissor/stencil; batching is a pure function over the sorted phase and can be unit-tested by asserting batch ranges.
- Text glyph atlases arrive from the text group; this crate only samples them.
- bevy_ui_debug is a default cargo feature: Hearth ships the overlay on by default (GlobalUiDebugOptions resource always present).
- Scissor/stencil: none needed. rg over src (.rs and .wesl) finds no scissor or stencil use; clipping is CPU Sutherland-Hodgman (clipping.rs:16) and the UI pass has depth_stencil_attachment None (render_pass.rs:59). gl_viewport covers set_camera_viewport.
- Glyph atlas pixels come from the text group; no canvas-2D dependency in this crate (JWG-008 was dropped by council ruling Q4).
- Debug option ignore_border_radius is stored and converted but never read by extract_debug_overlay in v0.20.1 (no effect), against its doc (debug_overlay.rs:60,128); under council rule Q5-rule Hearth honours it and draws sharp corners (HUI-243 names the deviation).

## Group widgets

- Widgets are controlled: interaction emits ValueChange/Activate events and state changes only through the opt-in self-update observers (checkbox_self_update, radio_self_update, slider_self_update, tablist_self_update, listbox_update_selection). Keep that split; tests must run with and without them.
- ValueChange<T> is generic over bool, f32, Entity and Option<Entity>: in MoonBit use one generic event struct ValueChange[T] registered per T with the observer registry from Wave 1 ECS.
- #[require(...)] component requirements (accessibility roles, TabGroup::modal on MenuPopup, Selectable on Tab) become explicit on-add hooks that insert defaults; derive(Component/Reflect) are F-rows in INVENTORY section 2 and need no exception.
- Observers with propagate(false) depend on the ECS entity-event bubbling (WindowTraversal: parent, then window). Port Traversal as a function on the event type.
- IsFocused is implemented for World and IsFocusedHelper: one MoonBit trait with two impls.
- AddObserver uses unsafe Bundle impls; in MoonBit, model observe() as a spawn-time command that attaches the observer and inserts no component.
- mac_host is compile-time on native and a runtime query on wasm; expose it as a platform function fed by a bridge op (see bridge_gaps).
- Rendering: these crates draw nothing; the popover and scrollbar write UiTransform/ComputedNode that the UI renderer consumes, so no gl_* op is needed here.
- Bevy quirk kept for parity: in a Row menu ArrowRight sets focus to the next item and then clears it (menu.rs:310-311).

## Group feathers

## MoonBit strategy for bevy_feathers
- Tokens: ThemeToken and SemanticToken become newtypes over String with derive(Eq, Hash, Show); Show prints the bare text and a Debug-style helper prints ThemeToken("...") (HUI-327). The 150 design tokens and 33 semantic tokens become top-level let constants generated from tokens.rs by the F1 pre-build generator, so names and strings stay byte-identical (note the Bevy string feathers.switch.border.hover.pressed for SWITCH_BORDER_PRESSED is kept as is).
- ThemeProps is three Maps: token to semantic, semantic to Color, SurfaceLevel to (semantic to Color). context_color is a pure function; the fuchsia fallback and warn_once go through bevy_log port.
- create_dark_theme is a pure function returning ThemeProps; Color.lighter and with_alpha come from the bevy_color port, so expected values in tests are computed through the same functions rather than hard-coded sRGB.
- Widgets: Bevy SceneComponent plus bsn! scenes map to MoonBit scene builder functions returning entity templates (F1 generator for the component impls). Props structs are plain records with Default impls matching Bevy defaults.
- Style systems (set_button_styles and siblings) are pure token-selection functions plus a thin system; port them as pure functions first so state-to-token tables are testable without a World.
- Observers (menu events, value changes, request close) use the F8 observer closures; event propagation stop is a flag on the event record.
- Trait objects: UnitsFormat becomes a MoonBit trait with &UnitsFormat objects in the registry; StandardUnitKind blanket impl becomes a struct StandardUnits holding the table and indices, implementing UnitsFormat. FeathersLazyMenu.popup is a closure () -> Scene.
- VirtualKeyboard[T] generic over key type: MoonBit generic struct with T : Show; PhantomData disappears.
- Send/Sync bounds (UnitsFormat, lazy menu closure) are dropped (F7). Reflect derives use the reduced registry (F6).
## Rendering on wasm-gc
- Three WESL shaders (alpha_pattern, color_plane, color_wheel) are UI materials; they must be rewritten as GLSL ES 3.00 and drawn through the bevy_ui_render material path with gl_* ops. Gradients and box shadows come from the UI renderer group.
- Number formatting must match Rust Display for f32/f64 (shortest round-trip, 100 not 100.0) because unit tests compare strings (HUI-400): port a shortest-float formatter rather than using MoonBit default to_string.

## Group picking

## MoonBit strategy for picking
- Components and resources (PointerId, PointerLocation, PointerPressState, PointerInteraction, Pickable, Hovered, DirectlyHovered, PickingInteraction, HoverMap, PointerMap, RayMap, PointerState) come from the F1 generator; PointerId is a MoonBit enum Mouse | Touch(UInt64) | Custom(UInt128-like id) with derived Eq and Hash.
- PointerId on_insert/on_remove hooks maintain PointerMap (HUI-405): use the Wave 1 component hook mechanism; immutability of PointerId and Hovered means replacement only by insert.
- HitData.extra (dyn HitDataExtra plus downcast) has no MoonBit analogue (F3). Use a closed enum HitExtra or a type-keyed slot: extra_as[T] returns Some only for the registered type id; equality ignores extra (HUI-415).
- The 17 pointer event types are EntityEvents with PointerTraversal (F8): one generated event id each, observers as closures, plus a Messages[T] per type (HUI-431). Traversal: ChildOf parent, else window of the target unless the entity is a window, and no propagation when Pointer.propagate is false.
- Hash-map iteration order: Bevy iterates HashMap/EntityHashMap in pointer_events and the cursor search; observable event order across entities within one phase is unspecified. Hearth uses insertion-ordered maps and tests only per-entity sequences and totals.
- Hover layering uses FloatOrd keys in a BTreeMap: an ordered MoonBit map keyed by Double with total order (NaN last) reproduces it.
- MeshRayCast: drop par_iter and crossbeam (F7); a single loop over the culling query, then sort. MeshRayCastSettings filter and early-exit closures become (Entity) -> Bool fields.
- Ray math (Moller Trumbore, AABB slab test with NaN-safe min/max) is pure Float32 code; keep f32 arithmetic and f32 epsilon to match Bevy results bit for bit where tests compare to epsilon.
- Rendering path: picking is host-free except input (canvas_add_pointer_listener, canvas_get_rect for CSS-pixel mapping) and cursor style (bridge gap). Mesh picking reads CPU-side Mesh attributes, never the GPU.
- Native target: input comes from the Hearth window layer events (winit not ported, Wave 1); the same WindowEvent message shapes feed HUI-411 and HUI-412.

## Group a11y

AccessibilityRequested wraps a shared mutable cell (Ref[Bool]) so every clone observes writes, replacing Arc<AtomicBool>. AccessibilityNode stores a MoonBit record mirroring the accesskit node fields used by bevy_ui and bevy_ui_widgets (role, label, value, toggled, numeric value range, actions). The tree builder runs in the accessibility update set and links nodes to the nearest parent that has a node, else to the primary window node.

## External crate boundary

glam, wgpu and naga, image, encase and the other engine-wide crates reach these crates through Bevy crates owned by other cells (bevy_math, bevy_render, bevy_image); their boundary rows are in those changes. Rows below come from the [dependencies] and target-specific dependency sections of the ten owned Cargo.toml files.

| Crate | Version (Cargo.toml) | Requirements | Port strategy | Note |
| --- | --- | --- | --- | --- |
| accesskit | 0.24 | HUI-157..HUI-160, HUI-206..HUI-208, HUI-282, HUI-359, HUI-367..HUI-368, HUI-443..HUI-444 | port in MoonBit; replace | Only the node property model (disabled, toggled, selected) is needed here; source not pinned, relies on documented accesskit Node setters. / Replace with a Hearth accessibility node record (role, label, value, bounds, transform); host publication is a bridge gap. / Only Role values and node numeric/orientation setters are used; source not pinned. / Only the Role enum and Node constructor are used here; a MoonBit role enum covers it. Source not pinned. / Hearth keeps an accesskit-shaped node tree (role, label, children, actions) as MoonBit data; platform adapters (accesskit_winit and per-OS adapters) are host side. Source not pinned. |
| bitflags | 2.3 | HUI-017, HUI-021, HUI-026, HUI-030 | replace | Use UInt/UInt64 constants with the same bit positions. |
| bytemuck | 1 | HUI-021, HUI-032, HUI-034, HUI-037 | replace | Packs POD structs into little-endian bytes (instance buffers, PackedTileData, wireframe color). Replace with explicit byte writers that keep field order and padding. |
| bytemuck | 1.5 | HUI-224 | replace | Vertex structs packed into byte arrays by a generated MoonBit writer with the same field order and f32/u32 layout. |
| crossbeam-channel | 0.5 | HUI-437 | replace | Used only to collect parallel AABB culling results; single-threaded Hearth (F7) uses a plain array, then the same sort by entry distance. |
| derive_more | 2 | HUI-238 | replace | Only From for MaterialNode; written by hand. |
| fixedbitset | 0.5 | HUI-018 | port in MoonBit | A visible-entity index bitset in queue_sprites. |
| indexmap | 2 | HUI-211, HUI-223, HUI-226 | port in MoonBit | Insertion-ordered map; phase sort is a stable sort_by_key, so equal sort keys (text shadow vs text, both 0.06) keep extraction order. Source not pinned. |
| log | 0.4 (bevy_input_focus) | none | replace | warn! in tab_navigation.rs:43 maps to the Hearth log facade; no other behaviour. |
| nonmax | 0.5 | HUI-032 | replace | Use Option[UInt]. |
| parley | 0.11.0 | HUI-062, HUI-065..HUI-068, HUI-071..HUI-073, HUI-075, HUI-081..HUI-086, HUI-088..HUI-091, HUI-188..HUI-190, HUI-192..HUI-195, HUI-312..HUI-313, HUI-317, HUI-319..HUI-320 | port in MoonBit | Ranged builder, line breaking and alignment, PlainEditor driver and fontique collection; source not pinned (not in inputs), behaviour taken from Bevy call sites and tests. / Shared with the text group; editor styles and layout generation are taffy-independent. Source not pinned. / TextEdit and the editor live in bevy_text; this crate only queues edits and reads ime_cursor_area. Shared with the text group. |
| radsort | 0.1 | HUI-011 | port in MoonBit | Only its stable sort by key is used (sprites by descending z). Any stable sort gives the same order. Source not pinned. |
| serde | 1 (features derive; not optional) | none | replace | Serialize and Deserialize derives on text types (text.rs:14); generator-emitted ToJson and FromJson. Source not pinned. |
| serde | 1 (optional, feature serialize) | HUI-442 | replace | Serialize and Deserialize derives behind feature serialize (Cargo.toml:63); generator-emitted ToJson and FromJson. Source not pinned. / ToJson/FromJson derives; source not pinned. |
| smallvec | 1 | HUI-028, HUI-059, HUI-067, HUI-123, HUI-145, HUI-170, HUI-200, HUI-228 | replace | Use plain Array. / MoonBit Array. / Use MoonBit Array; inline capacity is not observable. / Plain MoonBit Array. / Inline capacity 16 is an allocation detail; MoonBit Array gives the same vertex order. |
| smol_str | 0.2 | HUI-059, HUI-087, HUI-314, HUI-326..HUI-327 | replace | MoonBit String. / Use MoonBit String for key text. / Theme and semantic tokens and units ids hold short immutable strings; MoonBit String gives the same equality, hashing and display. |
| static_assertions | 1 | none | replace | Compile-time size and layout assertions on GPU structs; become generator-time checks of the byte writers. No run-time behaviour. |
| swash | 0.2.6 | HUI-073, HUI-078..HUI-080, HUI-089..HUI-090, HUI-192, HUI-194 | port in MoonBit | Outline and color glyph scaling to alpha masks, charmap and glyph metrics; source not pinned. The font_atlas.rs:299 1021 px raster is the parity anchor. / Glyph metrics (advance width) and glyph rasterisation for the editable text path. Source not pinned. |
| sys-locale | 0.3.0 | none | replace | No call site in bevy_text/src; replaced by nothing until a caller exists. |
| taffy | 0.14 (features std, block_layout, flexbox, grid, content_size, taffy_tree) | HUI-161..HUI-162, HUI-164..HUI-169, HUI-172..HUI-179 | port in MoonBit | Block margin collapse, align content, grid min-content and pixel rounding tests depend on the taffy algorithms; validate the port with differential fixtures against taffy 0.14. Source not pinned in inputs. |
| thiserror | 2 | HUI-100, HUI-125 | replace | Error enums become MoonBit suberror or enum types with the same variants and messages. |
| tracing | 0.1 | HUI-226, HUI-412..HUI-413, HUI-424 | replace | error! on phase render failure maps to the Hearth log facade. / debug and span logging only; no observable behaviour. |
| uuid | 1.21.0 | HUI-205, HUI-404 | replace | Only v4 ids for viewport pointer ids; a MoonBit random 128-bit id generator suffices. / Only the 128-bit value type of PointerId Custom is used in this crate; no generation here. A MoonBit 128-bit id type suffices. |
| uuid | 1.21.0 (target wasm32: default-features off, feature js) | HUI-404 | replace | The js feature only selects the browser random source for v4 generation; bevy_picking stores 128-bit ids and generates none, so no op is needed. |
| web-sys | 0.3 (target wasm32 only; features Window, Navigator) | HUI-312..HUI-313 | host extern through Jenevelle | Reads the navigator platform to choose the command key (text_input.rs:46); ABI v3 has no navigator op (bridge gap). Source not pinned. |
| wgpu-types | 30 | HUI-016..HUI-017, HUI-029..HUI-030, HUI-034, HUI-078 | replace | Use Hearth render descriptors: blend state, depth compare, texture format codes, polygon mode. / Only the Rgba8UnormSrgb format and 2D extent enums are used. |

## Bridge ops by capability

Op names are from docs/jenevelle-wasm-gc/WIRING-GAPS.md (ABI v3, 123 ops). Native targets use the same op interface on the native renderer. Main-world behaviour of bevy_ui, bevy_text, bevy_ui_widgets and bevy_feathers (layout, style, measurement, viewport and image node sizing, widget state) is host-free; the draw calls for UI and text are named under the ui-render and sprite capabilities.

| Capability | Ops used by its requirements |
| --- | --- |
| sprite-core | none (host-free) |
| sprite-picking | none (host-free) |
| sprite-text2d | none (host-free) |
| sprite-render | gl_active_texture, gl_bind_buffer, gl_bind_texture, gl_bind_vertex_array, gl_blend_func, gl_buffer_data_arena, gl_depth_func, gl_depth_mask, gl_draw_elements, gl_enable, gl_uniform_f32v_arena, gl_use_program, gl_vertex_attrib_divisor, gl_vertex_attrib_pointer |
| sprite-mesh2d | gl_active_texture, gl_has_extension_arena, gl_bind_buffer, gl_bind_texture, gl_bind_vertex_array, gl_blend_func, gl_buffer_data_arena, gl_create_buffer, gl_depth_func, gl_depth_mask, gl_draw_elements, gl_enable, gl_uniform_f32v_arena, gl_use_program, gl_vertex_attrib_divisor, gl_vertex_attrib_pointer |
| sprite-tilemap | none (host-free) |
| text-model | none (host-free) |
| text-font | none (host-free) |
| text-layout | none (host-free) |
| text-atlas | none (host-free) |
| text-editing | none (host-free) |
| text-scroll | none (host-free) |
| ui-geometry | none (host-free) |
| ui-node-style | none (host-free) |
| ui-node-computed | none (host-free) |
| ui-gradient | none (host-free) |
| ui-transform | none (host-free) |
| ui-node-interaction | none (host-free) |
| ui-layout | none (host-free) |
| ui-widgets-basic | none (host-free) |
| ui-stack-focus | none (host-free) |
| ui-picking-backend | none (host-free) |
| ui-accessibility | none (host-free) |
| ui-render-extract | gl_framebuffer_texture_2d |
| ui-render-batch | gl_bind_framebuffer, gl_bind_texture, gl_blend_func, gl_buffer_data_arena, gl_compile_shader, gl_create_program, gl_draw_elements, gl_enable, gl_link_program, gl_vertex_attrib_i_pointer, gl_vertex_attrib_pointer, gl_viewport |
| ui-render-clip | none (host-free) |
| ui-render-effects | gl_bind_texture, gl_buffer_data_arena, gl_compile_shader, gl_create_program, gl_draw_elements, gl_link_program |
| ui-render-material | gl_buffer_data_arena, gl_create_program, gl_draw_arrays, gl_uniform_f32v_arena |
| ui-render-debug | none (host-free) |
| input-focus-core | canvas_add_key_listener, canvas_add_pointer_listener |
| input-focus-tab-navigation | canvas_add_key_listener |
| input-focus-directional-navigation | none (host-free) |
| widgets-controls | none (host-free) |
| widgets-containers | none (host-free) |
| widgets-text-input | none (host-free) |
| feathers-theme | none (host-free) |
| feathers-core | gl_attach_shader, gl_compile_shader, gl_create_program, gl_create_shader, gl_draw_elements, gl_link_program, gl_shader_source_arena, gl_uniform_f32v_arena, gl_use_program |
| feathers-controls | none (host-free) |
| feathers-color | gl_attach_shader, gl_compile_shader, gl_create_program, gl_create_shader, gl_draw_elements, gl_link_program, gl_shader_source_arena, gl_uniform_f32v_arena, gl_use_program |
| feathers-number-input | none (host-free) |
| picking-pointer | none (host-free) |
| picking-input | canvas_add_pointer_listener, canvas_get_rect |
| picking-backend | none (host-free) |
| picking-hover | none (host-free) |
| picking-events | none (host-free) |
| picking-mesh | none (host-free) |
| a11y | none (host-free) |

## Bridge gaps

Host capabilities these requirements need that ABI v3 has no op for. Council ruling Q3 (run/council/DECISIONS.md) moves every gap to a separate Jenevelle bridge-ops change, WebGL2 slice first (uniform buffers, MRT/drawBuffers, instanced indexed draws, samplers, raster state, 3D and array textures, mipmaps, readback and fences, wheel, focus, fullscreen, monotonic clock, timer, console, fetch), then storage, clipboard, crypto random, PCM audio, gamepad, cursor image and download; WebGPU is deferred to its own change. Ruling Q4 drops JWG-008 and JWG-009 (canvas 2D), so no row depends on a canvas 2D context; a custom cursor image uses a MoonBit PNG encoder and the canvas-set-cursor (data URL) op. Each row names its op group from ruling Q3.

| Need | Requirements | Nearest existing ops | Note |
| --- | --- | --- | --- |
| Instanced indexed draw (drawElementsInstanced) | HUI-019, HUI-032 | gl_draw_elements, gl_draw_arrays_instanced | Text sprite batches draw a 6-index quad per instance, and batched Mesh2d draws are indexed and instanced. Add a gl_draw_elements_instanced op, or expand the quad to 6 vertices and use gl_draw_arrays_instanced. Bridge change op group (council ruling Q3): instanced indexed draws. |
| Separate color and alpha blend factors (blendFuncSeparate) | HUI-016, HUI-029 | gl_blend_func | BlendState::ALPHA_BLENDING uses SrcAlpha/OneMinusSrcAlpha for color and One/OneMinusSrcAlpha for alpha. gl_blend_func cannot express that, so alpha written to the target would differ. Bridge change op group (council ruling Q3): raster state. |
| Uniform buffer objects (bindBufferRange, uniformBlockBinding, getUniformBlockIndex) | HUI-021, HUI-025, HUI-032, HUI-448 | gl_bind_buffer, gl_buffer_data_arena, gl_uniform_f32v_arena | The Mesh2d per-object uniform batches (PER_OBJECT_BUFFER_BATCH_SIZE) and material uniforms are uniform blocks on WebGL2. Without block binding every value goes through gl_uniform_f32v_arena per draw, which breaks batching. Bridge change op group (council ruling Q3): uniform buffers. |
| 2D array texture upload (texImage3D or texStorage3D, texSubImage3D) | HUI-036..HUI-037, HUI-449 | gl_tex_image_2d_arena, gl_tex_sub_image_2d_arena | The tilemap tileset is bound as texture_2d_array (tilemap_chunk_material.rs:31). No 3D or array upload op exists. Bridge change op group (council ruling Q3): 3D and array textures. |
| Unsigned integer texture formats (RGBA16UI with RGBA_INTEGER) | HUI-037, HUI-449 | gl_tex_image_2d_arena | The tile data image is Rgba16Uint, read with textureLoad. Confirm gl_tex_image_2d_arena passes internalformat, format and type through unchanged. If it does not, this is a gap. Bridge change op group (council ruling Q3): 3D and array textures. |
| System clipboard read and write for copy, cut and paste (async read on wasm) | HUI-083 | none | No clipboard op in ABI v3. Bevy defaults to an in-process clipboard buffer (lib.rs:96), which is host-free and covers HUI-083 parity; OS clipboard needs navigator.clipboard readText and writeText ops returning a pollable read, matching the pending paste barrier (editing.rs:127-135). Bridge change op group (council ruling Q3): clipboard. |
| IME preedit and commit events from the host | HUI-088, HUI-091 | canvas_add_key_listener | Key events exist but composition events do not; needs compositionstart, compositionupdate and compositionend listeners plus a hidden input element focus op. The text edits themselves are host-free. Bridge change op group (council ruling Q3): focus. |
| System font enumeration for generic families on wasm-gc | HUI-064..HUI-065 | none | Bevy gates discovery behind the opt-in system_font_discovery feature (Cargo.toml features; text.rs:481). With it off, Hearth matches Bevy on every target (HUI-064). A wasm-gc substitute would need a queryLocalFonts op returning font bytes; browser availability of that API is not verified here (owner to confirm), so this is recorded as a gap, not an exception. Not in the op groups named by council ruling Q3; carried to the separate bridge change as a further gap. |
| Host locale for sys-locale | none | none | sys-locale 0.3.0 is a Cargo dependency but bevy_text/src has no call site, so no requirement depends on it. A navigator.language read op would be the wasm-gc counterpart if a later crate needs it. Not in the op groups named by council ruling Q3; carried to the separate bridge change as a further gap. |
| accessibility tree delivery to the host (disabled, toggled and selected node properties) | HUI-157, HUI-159..HUI-160 | none | The properties are set on the in-world accessibility node host-free; publishing them to assistive technology on wasm-gc needs an accessibility-tree op that the Jenevelle op table lacks (same gap as the a11y group). Not in the op groups named by council ruling Q3; carried to the separate bridge change as a further gap. |
| accessibility tree publication to the host (screen readers) | HUI-206..HUI-208 | none | No accessibility-tree op exists; the AccessibilityNode contents are computed host-free, but exposing them on wasm-gc needs a new op (DOM shadow tree or ARIA mirror). Not in the op groups named by council ruling Q3; carried to the separate bridge change as a further gap. |
| system font enumeration for editable text digit advance and text measurement | HUI-188, HUI-192 | opfs_* (for bundled font files only) | No font/locale op; Hearth must ship fonts as assets. Digit-zero advance then comes from the bundled font via the swash port. Not in the op groups named by council ruling Q3; carried to the separate bridge change as a further gap. |
| Separate color and alpha blend factors (wgpu BlendState::ALPHA_BLENDING is color src-alpha/one-minus-src-alpha, alpha one/one-minus-src-alpha) | HUI-225..HUI-226, HUI-229, HUI-231..HUI-232, HUI-238 | gl_blend_func, gl_enable | Missing gl_blend_func_separate; with gl_blend_func alone the destination alpha of a non-opaque render target (viewport-node image targets, transparent canvas) differs from Bevy. Bridge change op group (council ruling Q3): raster state. |
| Uniform buffer objects with dynamic offset for the view uniform bind group | HUI-213, HUI-226 | gl_uniform_mat4_arena, gl_uniform_f32v_arena, gl_get_uniform_location_arena | No gl_bind_buffer_range or gl_uniform_block_binding / gl_get_uniform_block_index; view uniforms must be set as plain uniforms per draw, a substitute not a behaviour change. Bridge change op group (council ruling Q3): uniform buffers. |
| host OS detection on wasm (navigator.platform or user agent) to choose Super or Control as the command key | HUI-312..HUI-313 | none | No navigator op in the Op table; Bevy reads web_sys Navigator at text_input.rs:46. Add a nav_platform op or pass the platform string at startup. Not in the op groups named by council ruling Q3; carried to the separate bridge change as a further gap. |
| IME enable flag, IME cursor position and IME preedit/commit events from the browser | HUI-319..HUI-320 | canvas_add_key_listener | There is no IME op; composition events need a hidden input element or compositionstart/update/end listeners. Bridge change op group (council ruling Q3): focus. |
| system clipboard read and write for copy, cut and paste edits | HUI-312 | none | There is no clipboard op; this crate only queues the edits, but executing them on wasm-gc needs navigator.clipboard. Bridge change op group (council ruling Q3): clipboard. |
| set the host pointer cursor shape (pointer, not allowed, text, east west resize, column resize, default) | HUI-344, HUI-354, HUI-357..HUI-360, HUI-365, HUI-367 | none (canvas_add_pointer_listener only reads pointer input) | No cursor-style op exists; a canvas_set_cursor style op is missing. Hearth state still records the cursor component, so the requirement checks the component value; the visible host cursor needs the new op. Bridge change op group (council ruling Q3): cursor image (canvas-set-cursor). |
| glyph rasterisation for the embedded Fira Sans and Fira Mono fonts | HUI-330, HUI-334, HUI-350, HUI-356, HUI-366, HUI-378 | gl_tex_image_2d_arena, gl_tex_sub_image_2d_arena (upload a glyph atlas) | No font text op; rasterisation runs in MoonBit (swash/parley port owned by the text group); the canvas 2D route was dropped with JWG-008 by council ruling Q4. Not in the op groups named by council ruling Q3; carried to the separate bridge change as a further gap. |
| IME composition state for text and number inputs | HUI-365, HUI-395 | canvas_add_key_listener | No IME op; number_input.rs:1062 defers to the IME while composing. Without an op, composition is never active on wasm-gc. Bridge change op group (council ruling Q3): focus. |
| publish accessibility roles (ListBox, ListItem, Switch) to the host accessibility tree | HUI-359, HUI-367..HUI-368 | none | No accessibility-tree op; nodes are kept in ECS state only (shared gap with the a11y group). Not in the op groups named by council ruling Q3; carried to the separate bridge change as a further gap. |
| Set the CSS cursor style of the canvas from the window cursor icon | HUI-432 | none | No cursor-style op in the op table; HUI-432 chooses the icon host-free, applying it on wasm-gc needs a canvas_set_cursor op (system icon names, and a URL for the custom cursor feature). Bridge change op group (council ruling Q3): cursor image (canvas-set-cursor, data URL for a custom cursor image). |
| Wheel events with delta mode (pixel or line) from the canvas | HUI-411, HUI-428 | canvas_add_pointer_listener | The pointer listener carries PointerEvent only; WheelEvent deltaX, deltaY and deltaMode need a canvas_add_wheel_listener op or an extension of the pointer listener. Bridge change op group (council ruling Q3): wheel. |
| Touch pointer identity and phases (pointerId, pointerType touch, pointercancel) | HUI-412..HUI-413 | canvas_add_pointer_listener | Unverified whether the existing listener forwards pointerType, pointerId and pointercancel; if not, the listener payload needs those fields to build Touch(id) pointers and Cancel actions. Not in the op groups named by council ruling Q3; carried to the separate bridge change as a further gap. |
| Monotonic clock for click duration and multi-click interval | HUI-426 | raf_request | Instant::now in pointer_events; no clock op in the table; reuse whatever monotonic source Wave 1 time (HRT-056..066) uses, else add a performance_now op. Bridge change op group (council ruling Q3): monotonic clock. |
| Publish the accessibility node tree to the browser assistive technology layer (ARIA or DOM mirror) and receive action requests | HUI-443..HUI-444 | none | ABI v3 has no DOM or accessibility op; needs new ops (tree update push, action request callback). Native: platform adapter outside Hearth. Not in the op groups named by council ruling Q3; carried to the separate bridge change as a further gap. |
| Set the polygon mode to line through the WEBGL_polygon_mode extension (polygonModeWEBGL) after the startup probe | HUI-445 | gl_has_extension_arena (probe only) | ABI v3 can probe the extension but has no op to call polygonModeWEBGL(FRONT_AND_BACK, LINE_WEBGL); without it HUI-445 cannot draw and HUI-446 (line-list substitute) applies. Council ruling Q1/EXC-HUI-001. Bridge change op group (council ruling Q3): raster state. |
