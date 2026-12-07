# Jenevelle 2D parallax design

## Source pins

Paths beginning with `workflow/` are relative to the parent Jenevelle workspace. The other paths are relative to the change worktree. SpriteCook provides geometry and pixel vectors. Jenevelle defines exact arithmetic, linear color and integration contracts.

| Source path | SHA-256 | Use |
| --- | --- | --- |
| `workflow/sources/spritecook-parallax.md`, lines 1–328 | `f9530cce220c9fbc075d5b7d9ab782eb0b3951bb5214625cb7c9c45819510581` | Axis transforms, overlap, repeat, recycling, zoom and art scale. |
| `workflow/sources/spritecook-atmospheric.md`, lines 1–337 | `b0aa088b20dde7bfa872fb35c7f30c623902ede2ef2f256610c0e1451c92c390` | Haze weights, row lookup, alpha bounds, endpoints and top-row tolerance. |
| `workflow/x-2129651748625424400-thread.md` | `5dc0759ba88d5d515283b717d0ef994c4ddfe9d1c3758846280b1061e52caf5c` | Six capabilities and author write-up. |
| `workflow/x-2129651748625424400-video-analysis.md` | `67654270214b0538fe44387ab5a9e1440b76f3a1094c214bb7c226d4f62a756c` | Observed foreground alpha and independent two-axis movement. |
| `openspec/changes/jenevelle-v5/proposal.md` | `4d695926a0b395e2dbbcdf6fabf28d83ae995b844df2c9c74801b86489d01572` | Frame identity, fallback, deferred browser behavior and loader carry-forward. |
| `openspec/changes/jenevelle-v5/design.md` | `94b703f639a8b0fb30c4902cbe754b084f34734fef07ea2548402532e33c94a0` | Render and color pipeline, shader ABI and receipt contracts. |
| `libs/jenevelle/canvas/pkg.generated.mbti` | `cb5f508b9cbc399bc5f988717ef106abac1d7b5a8e9e3248b50358d0e4e3f0bd` | Signed floor arithmetic and viewport identity. |
| `libs/jenevelle/v5_render/pkg.generated.mbti` | `43ec41bbdb7c4c211c28e995da0b31d1694134ca4c68a0edbdf8fe39de68f128` | ABI, loader bounds, frame identity and evidence admission. |
| `tools/jenevelle-v5-qa/shader/abi-descriptor.json` | `3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146` | v5 shader ABI and binding limits. |

[2D parallax scrolling](https://www.spritecook.ai/blog/2d-parallax-scrolling-infinite-background) · [Atmospheric perspective](https://www.spritecook.ai/blog/2d-parallax-background-atmospheric-perspective) · [Six-capability post](https://x.com/asynkimo/status/2129651748625424400)

## Frame ownership and coordinates

1. Commit the camera center, zoom, viewport and renderer generation as one frame snapshot. Bind the viewport geometry to the `canvas` viewport snapshot ID.
2. Prepare layer transforms, phases, chunk changes and draw records from that snapshot. Validate the full plan and resource capacity before publication.
3. Publish through the v5 frame authority. Refuse stale revisions and renderer generation replies. Keep the prior active plan if validation or preparation fails.
4. Apply the admitted plan to the active backend. Retain scene and camera identity through WebGPU, WebGL2 and static checkpoint transitions.

World positions retain signed integer precision and a rational fractional part. Normalize authored decimal scroll and zoom into exact rational values at the planner boundary. Refuse non-finite inputs and values that fail checked representation or capacity arithmetic. Reduce absolute positions to quotient, remainder and local differences before floating-point conversion. GPU draw records use viewport-local coordinates.

### Scroll and rasterization

For each axis, let `s` be its scroll factor and `C` the camera edge at unity zoom. The layer coordinate at that edge is `layer_left = C * s`. The layer world origin is `layer.x = C - layer_left = C * (1 - s)`. The signed screen translation is `-delta * s` for a camera delta at unity zoom. Apply the same transform vertically using the top edge and `scroll_y`.

The factors are `0, 0.08, 0.27, 0.60, 1.00, 1.45`. A rightward move of `100 px` produces translations `0, -8, -27, -60, -100, -145 px` within `0.001 px`. A factor of zero anchors that axis to the screen. A factor of one gives the ordinary world transform on that axis.

Draw integer-scaled art at the viewport backing resolution. Use nearest texel sampling. Maintain the displacement in screen or backing coordinates through rasterization. Snapping at source-art resolution makes the `0.08` layer move in whole art pixels and fails the slow-layer control.

### Depth and alpha

Use the ordered planes sky, background, gameplay and foreground. Sort back to front by plane, authored depth and authored ordinal. The descriptor supplies a stable ordinal for equal-depth draws. A layer with either factor above `1` must have `z_order > gameplay_z`. Validate its spare margin against the gameplay margin before admission.

Composite source-over in linear space. Resolve source alpha through the existing `v5_render` coverage contract. With premultiplied inputs, `rgb_out = rgb_fg + rgb_bg * (1 - alpha_fg)` and `alpha_out = alpha_fg + alpha_bg * (1 - alpha_fg)`. Convert straight RGBA to premultiplied color at the compositor boundary. Transparent foreground texels expose gameplay. Partial alpha retains its authored coverage.

### Repeat and chunk ownership

For signed integer position `x` and positive period `p`, use `q = floor_div(x, p)` and `r = floor_mod(x, p)`. The decomposition is `x = q * p + r` with `0 <= r < p`. Reuse `canvas::floor_div_i64` and `canvas::floor_mod_i64` where operands fit. Preserve the fractional residue for a rational coordinate. Use checked or widened intermediate arithmetic.

Repeat wraps each enabled axis independently. Horizontal chunk slices can share vertical wrap sampling. For strip width `P` and chunk width `W`, compute the strip offset of chunk `k` as `floor_mod(k, P / W) * W`. Require `W > 0`, `P > 0` and `P % W = 0` before using that formula. This avoids forming the large absolute product `k * W` just to find its residue.

Compare repeat and chunk art positions by shortest cyclic distance. For positions `u` and `v`, let `d = floor_mod(u - v, P)` in exact pixel units. Require `min(d, P - d) <= 0.01 px`. Use asymmetric tiles and both travel directions to detect phase, seam and axis errors.

The horizontal live window is inclusive.

    first = floor(layer_left / chunk_width) - ahead
    last  = floor((layer_left + vis_w) / chunk_width) + ahead

Use checked floor, addition and subtraction at exact endpoints and negative origins. Admit `ahead >= 2`. A production foreground layer with a factor above `1` uses a configured margin above gameplay. Apply the same elevation rule to repeat coverage, measured in spare copies.

A viewport profile has a finite maximum visible width and maximum permitted margin. The bound is `ceil(max_visible_width / W) + 1 + 2 * max_ahead`. It is independent of total travel. Reconcile the old and new sets directly. Retain their intersection, release old-only slots and populate new-only slots by index. Work is proportional to the two windows. Validate capacity and stage the new resources before changing the live set. Return each rejected staging allocation to its pool.

Sparse layers map `layer_id`, seed and signed chunk index to a tagged piece or empty result. Include empty slots in the logical window. An empty slot submits no sprite and acquires no draw resource. Maintain separate slot and sprite ledgers. Release each exiting slot exactly once. Rebuild backend resources from the same logical identities after renderer recovery.

### Recycling profile

Use a `320 px` view at unity zoom, `64 px` chunks and `ahead = 2`. Sample the camera center from `0 px` to `3997 px` every `7 px`. Sample the return leg from `3997 px` to `0 px`. Both legs include both endpoints. The trace has `1144` samples and `1142` moving updates. The repeated turn sample changes no indices.

Measure dense strip slots independently of sparse sprite allocations. Count spawns after the initial fill. For `scroll = 0, 1, 1.45`, totals are `0, 124, 180`. Outbound and return counts are each `0, 62, 90`, derived from the pinned trace and floor formula. Every sample has `10` live slots and at least `128 px` of margin on each edge. Each outbound allocation is freed by the end of the return. The return frees the outbound allocations that are still live at the turn. Each leg frees as many slots as it spawns after initial fill. The return restores the initial index set. This fixture uses `ahead = 2` for all three factors. The elevated production foreground margin has its own control.

### Zoom and coverage

Use uniform growth with `s = scroll_x` for this profile. Vertical scroll still controls vertical displacement. Let `V` be the unzoomed viewport extent on an axis, `M` the camera center, and `s_axis` the scroll factor on that axis. The layer point under the center is `mid = M * s_axis + (V / 2) * (1 - s_axis)`.

Compute `grow = 1 + (zoom - 1) * s` and `layer_scale = grow / zoom`. Keep `mid` at the screen center. The visible interval is `[mid - V / (2 * grow), mid + V / (2 * grow)]`. Supply this interval to the repeat and chunk planners. Validate finite positive zoom and growth before division. Check the resulting interval against the admitted capacity before drawing.

| Scroll | Exact growth at zoom 1.75 | Display rounded to two places |
| --- | --- | --- |
| 0 | 1.00 | 1.00 |
| 0.08 | 1.06 | 1.06 |
| 0.27 | 1.2025 | 1.20 |
| 0.60 | 1.45 | 1.45 |
| 1.00 | 1.75 | 1.75 |
| 1.45 | 2.0875 | 2.09 |

Use the exact value in transforms and coverage. Round the display value only.

## Atmospheric perspective

Build an immutable one-pixel-wide sky texture in the linear working space. Average the decoded linear RGB samples in each sky row. Use nearest filtering and sample at row centers. Bind texture size and asset identity with the draw plan. Apply the v5 texture decode before the blend.

For visible art, `art_top` is the first local row with positive alpha. `art_bottom` is one past the last such row. The interval is half-open. A fully transparent layer skips haze and submits no draw. Determine bounds and row positions in local art coordinates, with any crop or atlas offset accounted for.

Use art coordinates for the gradient and sky coordinates for the lookup.

    y = clamp((art_row + 0.5 - art_top) / (art_bottom - art_top), 0, 1)
    k = clamp(strength, 0, 1) * clamp(amount + mist * y, 0, 1)
    rgb = color.rgb * (1 - k) + sky_rows[sky_row].rgb * k
    alpha = color.a

Aligned layers use the same index for `art_row` and `sky_row`. Cropped, atlas-packed and vertically shifted layers derive `sky_row` from the fragment's viewport screen row mapped to the sky LUT. Apply the v5 backend origin conversion once. Keep the local art row for the mist calculation. Each layer owns its immutable amount, mist and bounds. Shader code, lookup data and source textures can be shared.

Use finite authored amount and mist in the SpriteCook range `[0, 1]`. Apply the strength clamp as written. Use exact endpoint paths at zero and unit weight. The gameplay ground and player bypass haze. Compare their RGBA before compositing and unoccluded opaque gameplay pixels in the final image. Preserve alpha bits at the haze output.

With `amount = 0, mist = 0` or `strength = 0`, require exact source bits. With `amount = 1, strength = 1`, require exact sky RGB and unchanged layer alpha. For `amount = 0.80, mist = 0.20` and unit strength, the top row uses `k = 0.80 + 0.20 * 0.5 / (art_bottom - art_top)`. Require agreement with that blend within `1/255` per normalized RGB channel. Apply the `v5_postfx` display conversion once after linear blending and composition.

## Jenevelle integration

Keep policy, draw planning and kernel interfaces in pure MoonBit. Use DSL manifests and the pinned toolchain. Compare byte-identical generated `.mbti` on native, JS and wasm-gc. Place host resource work at the existing browser and renderer boundary.

Use one canonical parallax draw profile for `v5_shader` and `v5_render`. Emit WGSL and GLSL ES 3.00 with matching logical bindings, offsets, source-over semantics and row lookup. Retain the v5 ABI descriptor, backend-specific depth projection and single vertical-origin conversion. Validate emitted layouts and live pixels using asymmetric fixtures.

Use the existing v5 semantic shell, strict CSP and content-addressed deferred manifest on `app_fast` and `app_baseline`. Activate the heavy parallax assets through the verified deferred request path. Carry forward `SWB5-123` through `SWB5-125`. The initial closure has at most `16,384 B` per flavor at Brotli q11/w22. The per-flavor eager delta is at most the smaller of `147 B` and the headroom of its verified RC4 closure. Compare actual cold requests with the graph. Inherit the v5 requirement runner timeout of `180` seconds as a test-runner setting.

The Chromium harness exercises real WebGPU and WebGL2 shader compilation, draw submission and readback separately. Capture the camera and renderer generation, candidate commit and tree, asset hashes, selected backend, execution evidence and pixel verdict. Test controls that draw wrong pixels and supply stale evidence. Preserve v5 fallback semantics and evidence classification. Software execution earns no hardware credit. An unavailable backend remains `unknown` or `unsupported` according to its observation and leaves its live-pixel obligation open.

## Assurance plan

| Tier | Owner | Objective | Admission evidence |
| --- | --- | --- | --- |
| L0 | Parallax runtime and browser maintainers | Exercise each requirement with positive and fault-injected negative controls. | Same-tree receipts with requirement ID, production entry point, observation, verdict and SHA-256. |
| L1 | Parallax model maintainers | Check chunk lifecycle and zoom coverage. | Pinned Quint source and IR, reached witnesses and strict single-fault mutant receipts. |
| L2 | Parallax kernel maintainers | Establish integer floor, phase, interval, capacity and machine-range properties. | Dual-prelude `moon prove` results, witness and drop controls, and compiler-confirmed calls from the shipped planner. |

Each planned model invariant maps to one source requirement. Require the witness and exact mutant kill set for bounded coverage. Derive bounds from a named fixture or record the exploration parameters with the model and its receipt.

| Source | State invariant | Witness | Single fault |
| --- | --- | --- | --- |
| SWBP-016 | `inv_inclusive_window` | Negative and exact-boundary interval with a nonempty window. | Drop the inclusive last slot. |
| SWBP-017 | `inv_bounded_live_window` | A disjoint jump whose intervening indices exceed the profile window. | Allocate the traversed indices. |
| SWBP-018 | `inv_bidirectional_live_set` | Forward then reverse across a chunk boundary. | Skip an exiting slot during reversal. |
| SWBP-021 | `inv_return_lifetime_balance` | Complete a return with an outbound allocation. | Retain one outbound instance on return. |
| SWBP-024 | `inv_zoom_adjusted_coverage` | Change to a positive zoom that widens the layer interval. | Keep the unzoomed extent. |

Prove the pure-Int kernels under the default and `prelude_proof_machine_int` preludes. Cover Euclidean decomposition, non-negative phase, exact inclusive endpoints, viewport-derived capacity and checked arithmetic. Give the kernels positive witnesses and premise-drop controls. Verify that the production phase and window paths call those kernels. Keep model and kernel results within their evidence scopes.

The ledger starts with open model and implementation obligations. This design makes no L3 claim. Register any future Lean or Veil claims in an isolated parallax audit target with zero `sorry` and no custom axioms. Preserve upstream and Jenevelle v5 audit pins. Bind evidence to the candidate. Run the Silverfire production-path bug hunt before a release cut.
