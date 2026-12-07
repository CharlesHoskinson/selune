# Selûne v0.6.0 — Starlight Depth

*Jenevelle v5 PBR, Dual-Backend Shaders, Post-Processing, and 2D Parallax with Linear Atmospheric Perspective.*

This release adds the Jenevelle v5 rendering stack and the Jenevelle 2D parallax subsystem to `libs/jenevelle`. Every package compiles cleanly across `native`, `js`, and `wasm-gc` with byte-identical public `.mbti` interfaces and zero external MoonBit dependencies.

## Jenevelle 2D Parallax and Atmospheric Perspective

Two new packages implement multi-plane 2D parallax and linear atmospheric perspective:

- `libs/jenevelle/v5_parallax_proofs` provides seven pure-integer verified kernels. They cover Euclidean floor phase, strip divisibility, overflow-safe strip offsets, inclusive chunk windows, capacity bounds, and foreground margin policy.
- `libs/jenevelle/v5_parallax` implements exact `BigInt`-backed rational coordinates, independent scroll transforms, and `O(old + new)` transactional chunk recycling with strictly bounded memory. It also provides deterministic sparse props, depth-coupled zoom with an invariant center pivot, and linear atmospheric perspective haze. Haze blends against a 1px linear RGB sky LUT with half-open alpha bounds, aligned and screen-row lookup, atlas sub-rectangle UV packing, and gameplay bypass. Layer shaders stay strictly linear and pair with a dedicated post-composition single-encode sRGB display pass under both WGSL and GLSL ES 3.00.
- `libs/jenevelle/v5_parallax/js_export` compiles to a strict-CSP deferred ES module (`parallax-2d-bridge.mjs`) paired with `parallax-2d-renderer.mjs` in `manifest.app_fast.json` and `manifest.app_baseline.json`. Both modules stay un-fetched on default 3D boot until feature activation via `#btn-parallax-2d` or `window.__jenevelleV5Parallax.activate()`.

See [docs/JENEVELLE-PARALLAX-2D-GUIDE.md](docs/JENEVELLE-PARALLAX-2D-GUIDE.md) for API usage, uniform layouts, shader bindings, and verification commands.

## Jenevelle v5 3D Rendering Stack

Ten packages deliver the pure-MoonBit Jenevelle v5 PBR and rendering architecture:

- `libs/jenevelle/v5_proofs`: eight dual-prelude verified pure-integer kernels for alignment, checked record offsets, disjoint arena slices, byte budgets, and pass graph admission.
- `libs/jenevelle/v5_material`: glTF metallic-roughness PBR decoding, tangent basis generation, texture transforms, and KHR material extensions.
- `libs/jenevelle/v5_shader`: canonical WGSL and GLSL ES 3.00 emission, std140 UBO packing, reflected ABI layout verification, and portable fragment unit budgets.
- `libs/jenevelle/v5_lighting`: multi-light arena packing, cascaded shadow depth projection, and deterministic light selection.
- `libs/jenevelle/v5_ibl`: RGBE decoding, PMREM prefiltering, irradiance generation, and analytic environment fallback.
- `libs/jenevelle/v5_postfx`: linear HDR bloom pyramid, SSAO single-sample replay, six tone-mapping operators (`AgX`, `ACESFilmic`, `Neutral`, `Reinhard`, `Cineon`, `Linear`), and single sRGB display encoding.
- `libs/jenevelle/v5_lookdev`: ROI metric comparison, tolerance profiles, and JS export bridge.
- `libs/jenevelle/v5_webgpu_hw`: hardware WebGPU adapter qualification under the four-condition rule and graceful WebGL2 and static checkpoint fallback.
- `libs/jenevelle/v5_render` and `libs/jenevelle/v5_browser`: frame authority, upload orchestration, coverage sorting, byte-verified evidence admission, strict-CSP semantic shell, and content-addressed deferred manifests.

## Verification Evidence and Scope

The tables below separate what rests on machine-checked proofs, bounded models, and live browser pixel runs from items left open on this host.

### 2D Parallax (`SWBP-001`–`SWBP-046`)

| Evidence tier | Artifact | Result |
|---|---|---|
| **L2 Dual-Prelude SMT Proofs** | `libs/jenevelle/v5_parallax_proofs` | `24/24` goals `proved` on default math-Int prelude and `24/24` goals `proved` on `prelude_proof_machine_int` (`0` axioms, `0` `sorry`). |
| **L1 Bounded Quint Model** | `spec/jenevelle_parallax/chunk_zoom_lifecycle/` | `5/5` invariants + `inv_all` `passed` (2,000 samples × 12 steps), `5/5` witnesses reached including overlapping return (`0 -> 64 -> 0`), `5/5` single-fault mutants isolated on the exact diagonal, and `3/3` behavioral negative controls (`double_release`, `unintended_replace`, syntax `tool-error`) verified. |
| **L0 Cross-Target Tests & `.mbti`** | `libs/jenevelle/v5_parallax`, `v5_parallax_proofs` | All tests `passed` with `--frozen --deny-warn` on `native`, `js`, and `wasm-gc` with byte-identical `pkg.generated.mbti`. |
| **L0 Deferred Loader Budget** | `tools/jenevelle-v5-qa/loader-budget.mjs` | `passed` (`0` violations) with `--with-browser`. Both `app_fast` (`3,741` B) and `app_baseline` (`3,740` B) stay within the 16,384-byte Brotli q11/w22 cap (`122` B / `121` B root stubs) with zero eager edges and zero parallax fetches on default 3D boot. |
| **L0 Live Chromium WebGL2 & Production Routes** | `tools/jenevelle-v5-qa/parallax/run_parallax_chromium.mjs` | `passed` under strict CSP (`0` CSP, console, or page errors). Verified linear `RGBA16F` FBO compositing + single sRGB display pass (half-alpha white over black = `[188, 188, 188, 255]`), SpriteCook slide (`max_err = 0`), negative-phase repeat-vs-chunk parity (`0` u8 diff), `1.75x` zoom growth and center pivot, linear mountain-top haze (`max_err = 0.0000915 <= 1/255`), planner-driven atlas `ScreenRow` parity (`0` u8 diff vs unpacked), gameplay bypass, live `/app_fast` and `/app_baseline` persistent-planner pan/reversal/zoom/resize routes, and byte-bound sealed receipt admission (`1` positive + `7` negative controls). |
| **L0 WebGPU Pipeline & Hardware Qualification (`SWBP-045`)** | Headless WSL2 Chromium (Dawn SwiftShader) | The real WGSL `GPURenderPipeline` (`rgba16float` linear + `rgba8unorm` display + `queue.submit` + `mapAsync` readback = `[188, 188, 188, 255]`, `0` validation errors) executed on SwiftShader and classified honestly as `software_webgpu`. Hardware WebGPU receives zero credit from software adapters and remains `unknown` pending a native-GPU browser run. |

### Specification and Ledger Checks

- `openspec/changes/jenevelle-parallax-2d/obligations_parallax.mars`: `mars check --fresh` reports `ok: true` with `0` diagnostics, and `mars coverage` reports `46/46` covered with `0` stale sources.
- `openspec@2.2.0 validate jenevelle-parallax-2d --strict --json`: `valid: true` with `0` issues.
- Pinned upstream EARS linter (`--manifest --drwatt --strict` and `--openspec --require-ids --strict`): `46/46` passed with `0` defects. `drwatt validate` did not run because `drwatt` is not installed on this host.

## Upgrading and Quick Verification

Clone or pull the release tag and run the verification commands with the pinned MoonBit `1.0.0-rc1+3c0520448` toolchain from `toolchain.lock`:

```bash
git fetch --tags
git checkout v0.6.0
./bin/selune doctor --strict-tier 1
bash tools/jenevelle-v5-qa/parallax/run_acceptance_sweep.sh
```
