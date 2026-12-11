---
id: compliance-only-reviews-miss-visual-defects
root_cause: Compliance-only reviews checking unit tests, formal proofs, zero-alloc counters, and console errors miss severe live 3D rendering and world-quality failures (flat plastic terrain without u_atlas sampling, 3x3 floating island at 18 subchunks, barren spawn missing Moonstone Shrine, trees, and water, sideways held-block UVs, oversized Moonglow occluding the top-right HUD, multiplied ungrounded creatures, and clipped 720p title modal)
opened: 2026-12-05
aliases: 
---
# compliance-only-reviews-miss-visual-defects

Evidence: 2026-12-05 live visual inspection of site/play/ after 14 compliance-only audits exposed 7 rendering and world-generation failures plus inverted mouse axes and hollow flower X-ray holes (v2-to-v3 root cause: skipped live_harness, read unused selunecraft_mbt.mjs, accepted weak self-reported counters, and approved without opening frames); permanent contract in docs/SELUNECRAFT-V3-VISUAL-QUALITY-GATE.md and suites in games/selunecraft/tests/

## A1 | date=2026-12-05 | audit=selunecraft-v3-visual-hold | lane=spec-auditor | model=selune-maintainer | state=proposed | recorded=2026-12-05T22:59:14.624839896Z | written_at=2026-12-05T22:59:14.624839896Z | commit=8c245ba
- edit: Enforce all 7 SeluneCraft QA suites (verify-web-v3 --strict-clean, live_harness fault_suite F1-F9 + test_kernel_bypass + playtest_bot, visual_world_suite SC3-VIS-001..010, block_biome_qa_suite 31 blocks and 5 biomes, visual_world_mutants), wire CI + Warden WD-SCQA-001 master receipt (games/selunecraft/spec/receipts/selunecraftqa-latest.json), and enforce Controls C.1 to C.4 (before/after same-seed pose comparison, repo-resident approved reference scene with no weak witnesses, actual page-fetched module URL check for selunecraft_app_mbt.mjs, and mandatory reviewer frame opening of all 9 PNG panels plus both stitched sheets)
- why: Pairing all 7 executable browser and mutant suites with Controls C.1 to C.4, CI gating, and Warden WD-SCQA-001 closes every escape path where compliance-only reviews pass broken 3D visuals or broken camera input
- predict: selunecraft_visual_quality_gate_failures == 0
- observed: (pending)
- window: 24h
- owner: selunecraft-visual-overhaul-cells-v1-v3
- due: 2026-12-08T22:59:14.624839896Z
