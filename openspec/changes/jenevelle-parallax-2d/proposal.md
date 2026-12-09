# Jenevelle 2D parallax and multiplane depth

## Why

Jenevelle needs a 2D depth stack that follows an orthographic camera without visual lag or gaps. Distant art should move slowly, while trees and other foreground props pass in front of gameplay. The same scene should keep its depth when the camera zooms or the renderer changes.

## What Changes

| Capability | Requirements | Observable result |
| --- | --- | --- |
| Scroll factor and camera sync | SWBP-001–005 | Each layer follows the committed camera on both axes. Pixel art advances at screen resolution. |
| Foreground layers and depth order | SWBP-006–009 | Faster planes composite in front of gameplay with preserved coverage and elevated margins. |
| Seamless tiling and repeat | SWBP-010–015 | Both repeat axes wrap exactly, including at large signed positions. |
| Chunk recycling and sparse props | SWBP-016–021 | The active window stays bounded and the same index selects the same piece or empty slot. |
| Zoom parallax and pivot stability | SWBP-022–026 | Each plane grows with depth around a stable pivot and keeps covering the view. |
| Atmospheric perspective haze | SWBP-027–037 | Each layer blends toward the sky behind it while preserving alpha and gameplay pixels. |
| Jenevelle integration and proofs | SWBP-038–046 | One MoonBit contract supplies both shader backends. Browser, model and kernel checks retain their evidence tiers. |

## Impact

The planned runtime package is `libs/jenevelle/v5_parallax`. The pure integer kernels live in `libs/jenevelle/v5_parallax_proofs`. Integrate them at the committed camera boundary in `canvas` and the existing render, shader, browser and post-processing paths. Preserve the v5 frame, publication, fallback, accessibility and evidence contracts.

The branch base is commit `83ccb517cef447ba15b18de956dbe6565ae7f891`, tree `fbf50cd157ee37cd8ab1fe37c8f45fbae7b6d328`. The design lists the source and v5 contract pins.

## Scope

The change specifies orthographic 2D layouts with authored sprite art. It excludes an art generator, an editor, a new 3D rendering path and a new cloud launcher. This package defines open obligations and test contracts. Implementation, model execution, theorem checks and live pixel results enter their own receipts when those checks run.

## Delivery

| Stage | Exit |
| --- | --- |
| Specification | Validate requirement text, anchors, controls and MARS coverage. |
| Interfaces and kernels | Pin the canonical frame and shader profile. Implement the integer kernels and run the L1 witnesses and strict mutants. |
| Runtime | Route live plans through the kernels and complete both GPU backends. |
| Evidence | Replay native, JS, wasm-gc and Chromium controls on the candidate. Run the production-path bug hunt before the cut. |

See [design.md](design.md) for coordinate, color and assurance contracts.
