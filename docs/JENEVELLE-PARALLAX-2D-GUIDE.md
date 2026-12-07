# Jenevelle 2D Parallax and Atmospheric Perspective Guide

Jenevelle provides a pure MoonBit 2D parallax and atmospheric perspective renderer in `libs/jenevelle/v5_parallax`. The package exposes byte-identical public interfaces on `native`, `js`, and `wasm-gc`. It pairs exact `BigInt`-backed rational coordinates with dual-prelude verified integer kernels in `libs/jenevelle/v5_parallax_proofs`. Layer compositing runs in linear space and converts to sRGB once in a dedicated display pass.

## Capabilities

The package provides six integrated rendering capabilities:

- **Independent axis scroll and camera sync.** Each layer reads its horizontal and vertical placement from one committed `ParallaxCameraSnapshot`.
- **Foreground planes and linear alpha occlusion.** Layers sort back to front across `Sky`, `Background`, `Gameplay`, and `Foreground` planes with linear premultiplied source-over compositing.
- **Continuous tiling and signed Euclidean wrap.** Repeating layers wrap independently on X and Y with arbitrary-precision phase that stays drift-free past `2^53`.
- **Bounded chunk recycling and sparse props.** Dense strip layers and sparse prop layers reconcile active slots in `O(old + new)` work within a viewport-derived capacity bound.
- **Depth-coupled zoom parallax and center-pivot stability.** Camera zoom scales each layer by `1 + (zoom - 1) * scroll_x` while keeping the screen-center layer point fixed.
- **Linear atmospheric perspective haze.** A 1px-wide linear RGB sky lookup texture blends distant art toward the sky gradient with bit-exact alpha and automatic gameplay bypass.

## 1. Import the Packages

Add `hoskinson/jenevelle/v5_parallax` and its sibling Jenevelle packages to your `moon.pkg` file.

```moonbit
import {
  "hoskinson/jenevelle/canvas" @canvas,
  "hoskinson/jenevelle/v5_parallax" @vp,
  "hoskinson/jenevelle/v5_postfx" @v5p,
  "hoskinson/jenevelle/v5_render" @v5r,
  "hoskinson/jenevelle/v5_shader" @v5s,
}
```

## 2. Build the Sky Lookup Texture and Alpha Bounds

Build one immutable `SkyRowLut` from your sky backdrop before committing frames. Call `build_sky_row_lut_from_srgb_u8` for 8-bit sRGB RGBA data or `build_sky_row_lut_linear` for linear RGBA data. Each row averages its linear RGB samples and binds a SHA-256 digest to the frame plan.

Call `detect_vertical_alpha_bounds` on each hazed sprite to compute its half-open vertical coverage `[art_top, art_bottom)`. When every texel has zero alpha, the function returns `(false, 0, 0)` and the planner skips haze and draw submission for that layer.

```moonbit
let sky_lut = match @vp.build_sky_row_lut_from_srgb_u8("sky-dawn", sky_w, sky_h, sky_rgba_u8) {
  Ok(lut) => lut
  Err(e) => abort("sky LUT failed: " + e.code())
}

let (has_art, art_top, art_bottom) = match @vp.detect_vertical_alpha_bounds(art_w, art_h, alpha_u8) {
  Ok(bounds) => bounds
  Err(e) => abort("alpha scan failed: " + e.code())
}
```

Choose `AlignedArtRow` when the sprite height aligns directly with viewport rows. Choose `ScreenRow` for cropped, atlas-packed, or vertically shifted layers. Under `ScreenRow`, set `atlas_offset_y` and `atlas_tex_height` on `LayerHazeConfig`. The planner packs the vertical UV sub-rectangle, keeps local art rows for mist, and samples sky rows from viewport Y.

## 3. Configure Layers and the Viewport Profile

Create a `ParallaxViewportProfile` to declare the maximum visible viewport width, maximum chunk margin, and gameplay reference depth. Every layer with `scroll_x > 1` or `scroll_y > 1` must sit on the `Foreground` plane with `z_order > gameplay_z` and a margin strictly greater than the gameplay margin. Any violation fails closed at planner construction.

```moonbit
let profile : @vp.ParallaxViewportProfile = {
  max_visible_width: 4096,
  max_ahead: 16,
  gameplay_z: 0,
  gameplay_ahead: 2,
  gameplay_repeat_spares: 2,
}

let far_scroll_x = @vp.Rational::from_decimal_string("0.08").unwrap()
let far_scroll_y = @vp.Rational::from_decimal_string("0.02").unwrap()

let far_haze : @vp.LayerHazeConfig = {
  mode: @vp.AlignedArtRow,
  amount: 0.80,
  mist: 0.20,
  strength: 1.0,
  art_top,
  art_bottom,
  art_height: 180,
  atlas_offset_y: 0,
  atlas_tex_height: 180,
  has_visible_art: has_art,
}

let far_mountains : @vp.ParallaxLayerConfig = {
  layer_id: "far_mountains",
  asset_id: "far-mtn",
  asset_sha256: asset_digest_hex,
  plane: @vp.Background,
  z_order: -30,
  authored_ordinal: 1,
  scroll_x: far_scroll_x,
  scroll_y: far_scroll_y,
  art_scale: 3,
  art_width: 256,
  art_height: 180,
  vertical_offset_px: @vp.Rational::zero(),
  mode: @vp.Repeat(
    period_x=256,
    period_y=180,
    repeat_x=true,
    repeat_y=false,
    spare_copies=2,
  ),
  haze: far_haze,
  bypass_haze: false,
}
```

Use one of four `ParallaxMode` variants for each layer:

| Mode | Use case | Key invariants |
|---|---|---|
| `Anchored` | Full-frame sky or single world quad | Rejects faster-than-world scroll without elevated coverage |
| `Repeat` | Seamless 1-axis or 2-axis scrolling art | Positive period per enabled axis and `spare_copies >= 2` |
| `StripChunks` | Wide strip sliced into pooled horizontal chunks | `strip_w % chunk_w == 0` and `ahead >= 2` |
| `SparseChunks` | Deterministic scattered props along infinite travel | Empty slots emit no draw and allocate no sprite |

The planner bypasses atmospheric haze on the `Gameplay` plane regardless of `bypass_haze` or frame strength overrides.

## 4. Commit Camera Snapshots Each Frame

Construct a `ParallaxPlanner` once with your profile and layer list. On each frame, build one `ParallaxCameraSnapshot` that binds the `v5_render.FrameInput`, the `canvas.ViewportSnapshot`, the exact rational camera center, and the positive zoom factor. Call `commit_frame` to obtain an immutable, back-to-front sorted `ParallaxFramePlan`.

```moonbit
let planner = match @vp.ParallaxPlanner::new(profile, layers) {
  Ok(p) => p
  Err(e) => abort("invalid parallax scene: " + e.code())
}

let snapshot : @vp.ParallaxCameraSnapshot = {
  frame: frame_input,
  viewport: viewport_snapshot,
  center_x: @vp.Rational::from_decimal_string("260").unwrap(),
  center_y: @vp.Rational::from_decimal_string("90").unwrap(),
  zoom: @vp.Rational::from_decimal_string("1.75").unwrap(),
  haze_strength_override: Some(1.0),
}

let plan = match planner.commit_frame(snapshot, sky_lut) {
  Ok(p) => p
  Err(e) => abort("frame rejected: " + e.code())
}
```

`commit_frame` runs transactionally. It validates all draw records, UBO packing, and pool capacity before mutating any state. It refuses stale scene tickets, stale renderer generations, stale viewport snapshot IDs, non-finite inputs, and non-positive zoom values. It also refuses any layer whose growth `1 + (zoom - 1) * scroll_x` is non-positive. On any rejection, `commit_frame` returns an error and leaves the previous active plan and chunk pools unchanged.

For integer pixel-art scaling (`art_scale > 1`), read `backing_offset_x` and `backing_offset_y` from `plan.placements` and render at viewport backing resolution with nearest sampling. Do not snap layer displacement to source-art pixels, because slow layers such as `0.08` then step visibly instead of sliding smoothly.

## 5. Emit Shaders and Bind Uniforms on WebGPU or WebGL2

Call `emit_parallax_shader_program` with `@v5_shader.WebGpu` or `@v5_shader.WebGl2` and your observed stage limits. The function returns four sources pinned to `v5_shader.ABI_DESCRIPTOR_SHA256`:

- `vertex_source` and `fragment_source` render each parallax layer strictly in linear space with premultiplied alpha.
- `display_vertex_source` and `display_fragment_source` run once after all layers finish compositing to encode linear color to sRGB.

```moonbit
let glsl = match
  @vp.emit_parallax_shader_program(
    @v5s.WebGl2,
    @v5s.portable_webgl2_stage_limits(),
  ) {
  Ok(prog) => prog
  Err(e) => abort("shader emit failed: " + e.code())
}
```

Bind resources using this layout for the linear layer pass on both backends:

| Resource | WGSL binding | GLSL ES 3.00 binding | Byte size |
|---|---|---|---|
| `ParallaxFrameUniforms` | `@group(0) @binding(0)` | UBO binding point `0` | 64 bytes |
| `ParallaxLayerUniforms` | `@group(1) @binding(0)` | UBO binding point `4` | 64 bytes |
| `layer_tex` + nearest sampler | `@group(2) @binding(0..1)` | Texture unit `0` (`NEAREST`) | Layer RGBA |
| `sky_lut_tex` + nearest sampler | `@group(2) @binding(2..3)` | Texture unit `1` (`1 x H`, `NEAREST`) | Linear RGB |

Render all layers into a linear target (`rgba16float` on WebGPU, or `RGBA16F` with `EXT_color_buffer_float` on WebGL2). Enable premultiplied source-over blending (`ONE`, `ONE_MINUS_SRC_ALPHA`). Each `ParallaxDrawRecord` in `plan.draws` carries its packed 64-byte `layer_ubo_bytes` ready for upload. Then bind that target as `t_linear_scene` (`@group(0) @binding(0)` in WGSL) or `u_linear_scene` (unit `0` in GLSL). Execute the display-transfer pass once with blending disabled.

## 6. Load Deferred Parallax in Strict-CSP Browsers

Do not import the parallax modules into your initial eager loader. Register both `parallax-2d-bridge.mjs` (`kind: "parallax_2d"`) and `parallax-2d-renderer.mjs` (`kind: "parallax_renderer"`) in the content-addressed deferred manifests (`manifest.app_fast.json` and `manifest.app_baseline.json`). On the production `/app_fast` and `/app_baseline` routes, default 3D startup skips both parallax chunks until the user clicks `#btn-parallax-2d` or calls `window.__jenevelleV5Parallax.activate()`.

```javascript
const controller = await window.__jenevelleV5Parallax.activate({ treeHex });
const frame = await controller.commitSnapshot({
  cx: "260",
  cy: "90",
  zoom: "1.75",
  haze: 1.0,
  width: 320,
  height: 180,
  viewportSnapshotId: 1,
  ticket: 2,
  generation: 1,
  treeHex,
});
```

When using the compiled bridge directly, keep one persistent session across pan, reversal, zoom, and resize snapshots:

```javascript
const sessionId = bridge.parallax_session_create(true);
const plan = JSON.parse(
  bridge.parallax_session_commit(sessionId, treeHex, "260", "90", "1.75", 1.0, 320, 180, 1, 1, 1),
);
```

Validate sealed browser receipts with `admit_verified_parallax_evidence` or `bridge.parallax_session_admit_verified_receipt`. The gate re-hashes the receipt bytes via SHA-256 and checks separate observed and claimed verdicts. It enforces candidate tree and renderer generation equality, and rejects software or static fallbacks claiming hardware WebGPU.

## 7. Run the Verification Suite

Run the commands below from the repository root to verify proofs, cross-target parity, bounded models, loader budget, production routes, and live Chromium rendering.

```bash
# Dual-prelude L2 kernel proofs (24/24 goals on default and machine-int preludes)
(cd libs/jenevelle && moon prove --frozen --deny-warn v5_parallax_proofs)
(cd libs/jenevelle && MOON_PROVE_PRELUDE_OVERRIDE="$HOME/.moon/lib/prelude_proof_machine_int" \
  moon prove --frozen --deny-warn v5_parallax_proofs)

# Cross-target tests and byte-identical .mbti parity (native, js, wasm-gc)
for t in native js wasm-gc; do
  (cd libs/jenevelle && moon test --frozen --deny-warn --target "$t" v5_parallax_proofs v5_parallax)
done

# L1 Quint invariants, reachability witnesses, 5x5 mutants, and negative controls
bash spec/jenevelle_parallax/run_parallax_quint.sh

# MARS 1.0 ledger and strict OpenSpec validation
./bin/selune mars check openspec/changes/jenevelle-parallax-2d/obligations_parallax.mars --fresh --format json
npx -y @fission-ai/openspec@2.2.0 validate jenevelle-parallax-2d --strict --json

# Deferred loader Brotli q11/w22 budget and full 46-requirement acceptance sweep
node tools/jenevelle-v5-qa/loader-budget.mjs --json
bash tools/jenevelle-v5-qa/parallax/run_acceptance_sweep.sh
```
