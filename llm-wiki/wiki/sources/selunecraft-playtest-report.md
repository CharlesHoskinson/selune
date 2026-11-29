---
title: SeluneCraft Playtest and Performance Report
type: source
date: 2026-11-28
source_file: games/selunecraft/PLAYTEST-REPORT.md
source_url: local
tags: selunecraft, webgl2, moonbit, wasm, playtest, performance
sources: games/selunecraft/PLAYTEST-REPORT.md
last_updated: 2026-11-28
---

## Summary

`games/selunecraft/PLAYTEST-REPORT.md` documents the headless Chromium playtest and performance audit of SeluneCraft, Selune's pure-MoonBit WebAssembly + WebGL2 voxel showcase running on the RTX Spark N1X laptop (`aarch64`). It records measured chunk generation timing, frame pacing, zero runtime errors, and 10 ranked visual and gameplay upgrades.

## Key Claims

- **World generation timing (measured)**: Initial 49 chunks (`7x7` radius) for seed `42` generate and mesh in 1.0 to 1.5 seconds on RTX Spark N1X.
- **Frame rate and stability (measured)**: Sustains the 60 FPS vsync cap in Chromium with 0 console errors, 0 uncaught page errors, and 0 failed HTTP requests.
- **Browser compatibility and recovery (measured)**: Play launcher enables `Enter World` once all 49/49 chunks initialize and displays an explicit recovery link (`../selunecraft.html`) if WebGL2 initialization fails.
- **10 ranked upgrades**: Prioritizes P0 visual and immersion improvements including alpha-blended translucent glass, underwater `eyeInWater` camera tint/fog, and BFS emissive voxel lighting, alongside URL launcher query presets (`seed`, `tod`, `mode`, `bench`, `autostart`).

## Key Quotes

- Seed 42 initializes 49 chunks in 1.0 to 1.5 seconds and holds the 60 FPS vsync cap with zero console or page errors.

## Connections

- Primary evaluation source for [[SeluneCraft]] and Tier 0 showcase in [[devex-onboarding]].
- Follows UI and recovery standards from [[design-system]] and feeds status into [[WorkstreamStatus]].

## Contradictions

- None; measurements are explicitly scoped to Chromium on RTX Spark N1X and should not be extrapolated to low-power mobile GPUs without fresh measurements.
