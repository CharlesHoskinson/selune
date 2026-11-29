---
title: SeluneCraft
type: entity
tags: selunecraft, showcase, wasm, webgl2, moonbit, game
sources: games/selunecraft/PLAYTEST-REPORT.md; docs/DEVEX-ONBOARDING.md; design/DESIGN.md
last_updated: 2026-11-28
---

## Overview

SeluneCraft (`games/selunecraft/`) is Selune's interactive voxel-world showcase written in pure MoonBit compiled to WebAssembly and rendered via WebGL2 in the browser. It demonstrates zero-install Tier 0 usability, real-time MoonBit WASM performance, and Selune Design Language v2 UI ergonomics.

## Measured Performance and Stability

- **Chunk generation (measured)**: Seed `42` generates and meshes 49 chunks (`7x7` grid) in 1.0 to 1.5 seconds on the RTX Spark N1X laptop (`aarch64`).
- **Frame rate (measured)**: Holds the 60 FPS Chromium vsync cap during headless and interactive playtests.
- **Zero-error verification (measured)**: Headless Chromium verification (`site/verify_site.py`) confirms 49/49 chunks initialize with 0 console errors, 0 page errors, and 0 failed HTTP responses across desktop (`1280x800`) and mobile (`375x812`) viewports.

## Launcher and Visual Roadmap

- **Launcher URL query contract**: Supports `?seed=<int>` (default `42`), `?tod=night|day|twilight` (default `night`), `?mode=walk|fly` (default `walk`), `?bench=1`, and `?autostart=1`, degrading gracefully when optional parameters are omitted.
- **Graceful WebGL2 fallback**: When WebGL2 initialization fails, `Enter World` stays disabled and a visible recovery link routes users back to `../selunecraft.html`.
- **Top ranked P0 upgrades**: Alpha-blended translucent glass, underwater `eyeInWater` camera tint/fog, and BFS emissive voxel lighting (see [[selunecraft-playtest-report]]).

## Related Pages

- Primary report: [[selunecraft-playtest-report]].
- Onboarding and styling: [[devex-onboarding]], [[design-system]], [[SelunePlatform]], [[WorkstreamStatus]].
