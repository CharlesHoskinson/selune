# README & Site Documentation Depth TODO

*Last updated: 2026-11-29 (top-level README depth pass)*

Tracking file for Selûne platform features, architectures, benchmarks, logos, and specs that need full depth in the top-level `README.md`, module READMEs, `site/`, and release notes.

> **Honesty rule:** Keep **Built & Verified** items strictly separate from **In Progress** and **Roadmap / Coming Soon** items. Never over-claim a specced feature as shipped before its code, tests, proofs, and audits pass.

`[x]` below means the top-level `README.md` now covers the item. Every item also names `site/`, which this pass did not touch.

---

## 0. Pre-tag refresh (cleared for `v0.2.0 — Morning Reverie`)

- [x] **Land the sources the README links.** `libs/ramdisk/`, `libs/jenevelle/`, `design/art/dreamscape/`, `design/art/jenevelle/`, `openspec/changes/selune-ramdisk-context/`, `openspec/changes/selune-web/`, `openspec/changes/selune-web-v2/`, and hardened `libs/cells/` are integrated on `master`.
- [x] **Land SelûneCraft Survival Depth + PR #6.** Survival Depth, PR #6 (`154e23d`), and Jenevelle v2 integration are merged into `games/selunecraft/`, `site/play/`, and `site/launcher_mbt.mjs`.
- [x] **Swap SelûneCraft onto `libs/jenevelle`.** `games/selunecraft/src/browser/` and `src/web/` run on `hoskinson/jenevelle` (Transactional IndexedDB, `kit/` widgets, strict zero-unsafe CSP, `465/465` × 3 targets, `40/40` dual proofs, live Chromium E2E PASS).
- [x] **Jenevelle v2 Safari.** BrowserStack Automate `4/4` FULL GREEN (`chrome-win11`, `edge-win11`, `firefox-macos`, `webkit-macos`); README Safari v2 row updated to `passed`.
- [x] **Dreamscape proofs & verification.** `17/17` default & `47/47` `machine-int` `moon prove`, `304/304` debug & release tests, MARS `83` rows `70/70` covered (`0` diagnostics), README updated.
- [x] **Dreamscape bench rerun.** Updated README table with release SSD/tmpfs benchmark (`10,000` KG queries `p50 268 µs / p95 508 µs`; `500` RAG queries over `10,000` chunks `p50 129 µs / p95 479 µs`).
- [x] **Repo-wide verification.** `./bin/selune prove all`, `./bin/selune mars self-test`, `./bin/selune wiki lint`, `./bin/selune test cells`, `./bin/selune test --all-targets jenevelle` all passed on the release tree.
- [x] **Jenevelle v2 glue bytes.** README section 11 updated to `8,876` bytes Brotli under the 16 KiB cap.

---

## 1. Dreamscape — RAM-disk scratch planner, tiered context recall, knowledge graph and hand-offs (`libs/ramdisk`)
- **Status:** Spec validated (`70` EARS `SRC-001`–`SRC-070`, `160` OpenSpec scenarios). `mars check --fresh` on 2026-11-29: `OK module=SeluneRamdiskContext rows=83 diagnostics=0 stale_sources=0`, coverage `70/70`. All 83 rows are `status open`, and no proof closure is recorded. Both Confirm1 audits (Sol, Fable) returned `changes_requested`.
- **Correction:** `setup`, `resize` and `teardown` are plan-only (exit 3 owner plan, exit 4 capacity denial). Dreamscape does not mount tmpfs. The scratch default is 16 GiB with a 32 GiB ceiling (component README), not `min(32 GiB, 30% MemTotal)`. `k15 migrate` is preview-only, and the supervisor prompt hooks are library primitives.
- **Brand asset:** **Concept B — Dreamcatcher Orrery & Memory Prism** at `design/art/dreamscape/01-dreamscape-hero-emblem.png`, `docs/brand/art/01-dreamscape-hero-emblem.png`, `site/assets/01-dreamscape-hero-emblem.png` (`sha256: d0a8a8b245df...`).
- **What needs deep README / site coverage:**
  - [x] **Hero & architecture overview:** README section 10 embeds the emblem at 360 px and describes the SSD authority, the verified read-only tmpfs projection and the SSD fallback. The README has no ASCII architecture diagram for Dreamscape yet.
  - [x] **RAM-disk planning and privilege boundary (`SRC-001`–`010`):** Plan-only mount lifecycle, owner HMAC tokens, RAM caps and lease-gated mutations are in README section 10. The hard-restart survival table and the systemd unit and `agent-env.sh` hooks are not.
  - [x] **Hybrid RAG + Knowledge Graph & Domain Ontology:** The README table uses `RELEASE-BENCH-H5.json`: RAG **p50 `130 µs` / p95 `483 µs`** (warm SSD identical), cache `4.67 MiB`, KG **p50 `193 µs` / p95 `540 µs`**, per-kind rows, 0 errors. The old figures in this file (`129/509`, `190/524`) were stale. The cyclic `subClassOf`/`partOf` rejection is in the README. The `~80k`-node K15 partitioning and the `ontology-v2.yaml` importer are not.
  - [x] **Anti-rot recall, leases and hand-offs:** Tier order and budgets, canonical prefix, freshness lease limits, exit 5, `context handoff` and `kg settled`, and the `TR-01`–`TR-16` suite are in README sections 10 and Verification. The pane, model-drift and Luna-fallback guards and the DUST spend ledger are not.
  - [ ] **Formal verification table:** Blocked on per-prelude `moon prove` evidence (see section 0).
  - [ ] **K15 migration & operator runbook:** Not in the README. It belongs in `libs/ramdisk/README.md` or a runbook under `docs/`.

---

## 2. Jenevelle v1 — MoonBit WebIDL, Keyed VDOM & EffectUI-Inspired Web Runtime (`libs/jenevelle`)
- **Status:** v1 BrowserStack 4/4 PASS (`browserstack-confirm4.out`: Chrome Win11, Edge Win11, Firefox macOS, WebKit macOS). `moon prove proofs` on 2026-11-29: 14 goals proved (default prelude, v1 + v2 kernels). `mars check --fresh`: `OK module=Jenevelle rows=38`, coverage `28/28`. Behavioral rows are `status open`.
- **Brand asset:** **Concept C — Braided Silver Circlet & Night Orchid Crescent** at `design/art/jenevelle/01-jenevelle-hero-emblem.png`, `docs/brand/art/01-jenevelle-hero-emblem.png`, `site/assets/01-jenevelle-hero-emblem.png` (`sha256: 20d757bada4c...`).
- **What needs deep README / site coverage:**
  - [x] **Brand hero & EffectUI attribution:** README section 11.
  - [x] **Curated WebIDL codegen & triple-target `.mbti` parity:** README section 11.
  - [x] **Shared XSS & CSP security policy (`safety.mbt`):** README section 11.
  - [x] **Host trait, LIS keyed VDOM, TEA runtime, SSR & Router:** README section 11 covers LIS moves, SSR adoption, router normalization and `ReplayLog`. IME caret handling and `<dialog>`/`popover` focus restoration are not covered.
  - [x] **Performance table:** The README shows the current medians of the release build. It leaves out the before/after speedup ratios (`33.1×`, `8.0×`, and the rest) because `my-voice` bans before-and-after scores in READMEs. The ratios stay in `JENEVELLE-PERF-HILLCLIMB.md`.
  - [x] **BrowserStack matrix:** README Verification → Jenevelle, v1 and v2 columns.
  - [x] **Browser ports, DevTools & `kit` widgets:** Summarized in README section 11.
  - [ ] **Quickstarts:** The proof distinction is in the README. The SPA, SSR+hydrate and `TestHost` quickstarts belong in `libs/jenevelle/README.md`.

---

## 3. Jenevelle v2 — Wasm-GC Direct Browser DOM, Typed Networking, Query Cache & IndexedDB
- **Status:** Built (see `libs/jenevelle/README.md`). `mars check --fresh`: `OK module=JenevelleV2 rows=35`, coverage `30/30`. The `30/30` is coverage. Those rows are `status open`, and only the `x-moonprove` kernels carry proof credit. BrowserStack v2 is 3 of 4 (Safari fails HTTP and IDB). Final audit wave V6 is in progress.
- **What needs deep README / site coverage:**
  - [x] **Wasm-GC direct browser DOM bridge:** README section 11 covers the dual builds, the ABI check, the `8,191`-byte Brotli glue under the 16 KiB cap and the streaming startup ratio.
  - [x] **Typed networking ports:** README section 11.
  - [x] **Pure-TEA `QueryCache`:** README section 11.
  - [x] **IndexedDB transactional storage:** README section 11 covers the transaction rule and the 8 MiB offline reload. Schema upgrades and `versionchange`/`blocked` recovery are in the component README only.
  - [ ] **Dogfood case study:** Left out of the top-level README, because `my-voice` bans the journey (how a thing was built) in READMEs. The cells metrics appear as verification evidence instead. A case study fits a release note or a blog post.

---

## 4. SelûneCraft — Survival Depth, PR #6 Icons, Jenevelle Migration & Performance (`games/selunecraft`)
- **Status:** Survival Depth re-audit PASS (`SOL-REAUDIT3.md`). The work is staged in a worktree, not merged (see section 0). PR #6 (`colll78`, 27 icons of 61 Survival items) is merged on `origin/master`. `PERF-HILLCLIMB.md` final matrix: 290 tests on 3 targets, 40 proved goals in both preludes, `verify_mbt` PASS. The brief's `392/392` and "64/64 distinct" have no source in the lane reports, so the README uses neither.
- **What needs deep README / site coverage:**
  - [x] **Survival Depth systems (`SCG-001`–`SCG-020`):** README SelûneCraft section. The 3 walkable expeditions and the 10-track OST with cover art are not mentioned.
  - [x] **Accessibility & community icons:** README SelûneCraft section, crediting PR #6 and `colll78`.
  - [x] **Jenevelle integration:** README SelûneCraft section (handle cache, 25 handles, no growth). The `-279` lines and `-60` externs are not in the README.
  - [x] **Performance table:** The README shows current times only (save, load, 49-chunk mesh, entity pack, live frame CPU, live mesh p95). The ratios are left out under the same `my-voice` rule as Jenevelle.

---

## 5. Selûne Worktree Cells — Hardening (`libs/cells`)
- **Status:** Hardening code present in `libs/cells/cmd/{main,manager}.mbt` (uncommitted).
- **What needs deep README / site coverage:**
  - [x] **Production metrics:** README Verification → Worktree cells cites `CELL-DOGFOOD-METRICS.json`: 34 clean merges, 0 textual conflicts, 5 failed validation runs, 16 cells reclaimed at 234 ms average and 641 ms max. The earlier figures in this file (`0.67 s`, `1.83 MB`, `141–171 ms`, `254 ms`) have no receipt in the lane directory and are not used. Add them only with a source.
  - [x] **Hardening improvements:** README section 5 covers `create-batch`, `land-batch` halving and `failure_receipts`, `--allow-mbti-theirs`, the toolchain bind (`--moon-home`, `MOON_HOME`, `$HOME/.moon`) and the `init-hub` author flags.

---

## 6. Site, Brand Gallery & MoonBit 1.0 RC1 Practicum
- **What needs deep README / site coverage:**
  - [ ] **Unified brand family showcase:** The README shows each emblem at 360 px at the top of its own section (Selûne hero, section 10, section 11). A single row with all three, and the `site/` gallery and release notes, are still to do.
  - [ ] **MoonBit 1.0 RC1 Practicum (`docs/`):** Not started.
  - [ ] **Full-stack voice & accuracy pass:** Done for the new top-level README sections (style scan, link check, rhythm check). Still to do for `libs/jenevelle/README.md`, `libs/ramdisk/README.md`, `games/selunecraft/README.md` and `site/`.

---

## 7. Status Pointer (`2026-12-23`, `28fdeb4c` — MoonBit 1.0 RC3)

Sections 0–6 above remain preserved as historical `2026-11-29` tracking notes. At `28fdeb4c` (`2026-12-23`), `master` is ahead of tags `v0.7.0` (`2026-12-12`) and `silverfire-v1.1.0` (`2026-12-22`) on MoonBit 1.0 RC3 (`moonc v1.0.0-rc3+59b6157b9`, `moon 0.1.20261218`, `moonbitlang/x@0.5.10`), with `52` `libs/` directories (`51` MoonBit modules + native `libs/crypto_jasmin`), `84` tracked `moon.mod` modules, `34` `.mars` modules (`mars1 1.1.0`), `13` first-party skills including `skills/bootstrap/SKILL.md`, and refreshed `graphify-out/` (`38,343` nodes / `71,790` edges at `d742cbd9`). The `site/` catalog and HTML pages were updated in this wave to replace stale Python commands and old solver pins while preserving historical receipts. Native constant-time requalification of the RC3-touched crypto sources is separate work; earlier receipts do not cover it.
