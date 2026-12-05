# Selûne Web v3 implementation tasks

## Part 1. Jenevelle and acceptance fixtures

### Cell 1. Acceptance runner

- [ ] Implement `scripts/verify-web-v3.mjs --requirement SWB3-NNN` before starting the runtime cells.
- [ ] Register each manifest row with an exact named positive case, pinned fixture, and named failing mutant. Include the browser, flavor, and shell root where the case uses them.
- [ ] Reject unknown requirements, duplicate registrations, zero matches, skipped cases, timeouts, and missing fixture or mutation results. Require the mutant to fail its named assertion after setup succeeds.
- [ ] Use the build versions in `toolchain.lock` and `spec/lean-toolchain`. Run repository-relative commands with `SELUNE_REPO` set to the absolute candidate checkout. Pin the runner and fixture digests. Capture exit codes, matched case names, assertion results, and artifact digests.

### Cell 2. Generated boundary, staging arena, and Canvas

- [ ] Implement `SWB3-001` through `SWB3-010` after Cell 1. Publish the ABI schema, handle contract, CSP profiles, and generation manifest for Cells 3 through 6.
- [ ] Wave-0 blocking gate: land the zero-copy Wasm-GC linear staging arena in `libs/jenevelle/wasm_bridge` (`export-memory-name: "memory"`, six inline WAT primitives, cached `{ ab, u8, f32, u32 }` host views, and ABI v3 `arena_register` and `gl_*_arena` overloads, keeping glue overhead under 250 Brotli bytes). Verify zero allocations across 600 frames on fast Wasm-GC, baseline Wasm-GC, and JS before unlocking Cell 3.
- [ ] Extend the positive WebIDL allowlist to include `HTMLMediaElement`, `createMediaElementSource`, and the staging-arena WebGL2 overloads. Generate both Wasm-GC flavors and the JS adapter. Compare two clean generations. Inject wrong version, altered digest, unlisted operation, and changed ownership metadata.
- [ ] Implement canvas resizing, animation frame teardown, and input and pointer-lock events. Exercise expired authorization, late events, and epoch changes.
- [ ] Check public interfaces across all three targets. Verify shell CSP and generated include provenance. Measure the reachable glue budget per flavor.

### Cells 3 through 6. Independent runtime packages

Start these cells after Cell 1 and the interface publication in Cell 2. Use separate package roots and mocks. Integrate browser effects through the generated boundary.

- [ ] Cell 3. Implement `SWB3-011` through `SWB3-021`, `SWB3-076`, and `SWB3-077` in `webgl2`. Check stencil, checked uniform locations (`UnknownUniform`), pure-MoonBit glTF 2.0 `.glb` parsing and GPU upload (`gltf.mbt`, `gltf_gpu.mbt`), packed integer vertices, batching, bloom fallback, restore, and combined application, glue, and HUD allocation instrumentation.
- [ ] Cell 4. Implement `SWB3-022` through `SWB3-032` and `SWB3-078` in `webaudio`. Check activation, decode and cache bounds, four-voice admission, preemption, floating listener origin past 1,000 blocks, `combat_swing` and `fx.combat.contact` routing, 4.0-second equal-power streaming OST crossfade via `HTMLMediaElement`, and teardown.
- [ ] Cell 5. Implement `SWB3-033` through `SWB3-047` in `opfs` and `idb`. Pin `SCR3` binary layout (`16`-byte header, `1,024` slots times `24` bytes, records at byte `24,592`, `24,588`-byte canonical chunk). Exercise local and browser lock queue expiry, async frame-yielding `close()` and fresh-handle readback (`FileSystemSyncAccessHandle` out of scope for v3.0), uncertain-close revalidation, authority, corrupt records, and retries.
- [ ] Cell 6. Implement `SWB3-048` through `SWB3-057` in `worker`. Check startup, `MAX_IN_FLIGHT = 4` admission (replacing the legacy queue in `main.js`), `24,604`-byte envelope parsing, transfer, and stale replies. Use a monotonic fake clock for deadlines. Verify settlement and teardown before a bounded reopen. Check targeted fallback and the unavailable-worker recovery budget.

### Cell 7. Models and kernels

- [ ] Extend the OPFS reference model `spec/jenevelle_v3/opfs.qnt` for fresh-handle readback and Web Lock waiter expiry. Exercise a timed waiter and two concurrent writes. Check the premature-release mutants.
- [ ] Bind or extend `spec/jenevelle_v3/worker.qnt` for admission, settlement, and dead-worker liveness. State clock and scheduling assumptions. Check over-capacity and obsolete-reply mutants.
- [ ] Bind or extend `spec/jenevelle_v3/audio.qnt` for voice limits and choke cleanup. Check the reference mutant that removes the fade. Add and exercise a cleanup witness and a mutant that fails to reap a retiring source.
- [ ] Bind or extend `spec/jenevelle_v3/render.qnt` for handle generations and the submission allocation counter. Check mutants for stale handle admission and allocation during submission.
- [ ] Record reachable positive traces, model bounds, seeds, and mutants. Compile Quint IR and pin the reviewed artifacts. Match the invariant names and order in Quint, Lean, and MARS.
- [ ] Bind or extend the reference kernels in `spec/jenevelle_v3/JenevelleV3Kernels.lean` and `libs/jenevelle/proofs/web_v3_prove.mbt`. Review range arithmetic, revision decisions, capacity, and resource generation.
- [ ] Register the `JenevelleV3Kernels` Lean library in `spec/lakefile.toml` with `srcDir = "jenevelle_v3"`. Import the module in `spec/ProofAudit.lean`. Register the scoped theorem names in its declaration checks.
- [ ] Run both `moon prove` preludes and the Lean build. Exercise named negative controls. Keep evidence scoped to the reference model or pure kernel.

### Cell 8. Browser fixtures and integration

- [ ] Run Cells 2 through 6 on native mock transcripts, browser JS, and both Wasm-GC flavors. Use the existing Jenevelle regression suites.
- [ ] Exercise strict CSP, denied Wasm instantiation, malformed imports, context loss, delayed close and delayed readback, and killed workers. Bind both production shell fixtures to the acceptance runner.
- [ ] Record the foreground browser build, host CPU and GPU, architecture, device scale, clock, and scheduler conditions for live timing. Pin the profile, seed, input trace, viewport, and runner and fixture digests. Collect CSP, console, and page errors. Fail on zero observed frames or zero case assertions.
- [ ] Retain `SWB2-006` at its existing scope. Use a fixed browser, CPU, and network. Record 30 cold starts per path on the same artifact. Check streaming median and p95 against 110 percent of their buffered values. Record the separate incremental bridge size.
- [ ] Exercise `SWB3-018` with varying active gear, particles, and entities on warmed resources across the target matrix. Run the injected-allocation and silent JS-fallback controls for `SWB3-070`.

## Part 2. SelûneCraft retirement and release

### Cells 9 through 15. Retirement

Prepare the replacements in parallel after their prerequisites. Land each replacement after its own parity gate. Remove the matching production module from both shell roots in that change. Update the build input, syntax-check, and mirror lists for each retirement. Use the generated release manifest for those lists once it is available. Reject stale mirrored artifacts after each build.

- [ ] Cell 9, `SWB3-058`. Move `atlas.js` to MoonBit after Cells 2 and 3. Compare atlas dimensions, tiles, and pixel bytes against the pinned fixture.
- [ ] Cell 10, `SWB3-059`. Move `gen_worker.js` after Cell 6. Check pinned startup, request deadlines, canonical payload equality, and stale reply disposal. Check targeted synchronous fallback and unavailable-worker recovery.
- [ ] Cell 11, `SWB3-060`. Move `ui.js` HUD and container screens to MoonBit `kit` after Cell 2 while keeping `index.html` and MoonBit `src/menu_widgets` menus aligned. Replay HUD, hotbar, chest, furnace, journal, settings, and pause input.
- [ ] Cell 12, `SWB3-061`. Move `opfs_regions.js` and consolidate the earlier MoonBit IndexedDB fallback (`src/web/browser_host.mbt`) onto Cell 5. Exercise both authorities, then deny both stores. Check the unsaved marker and menu. Exercise async frame-yielding serialized close and readback. Retain same-revision conflicts for reconciliation and transient failures for retry.
- [ ] Cell 13, `SWB3-062`. Move `webgl.js` after Cells 3 and 9, including `rig_loader.mbt` over the pure-MoonBit glTF 2.0 loader (`SWB3-077`) and checked uniform locations (`SWB3-076`). Check packed vertices, batch order, bloom blits, context loss, and steady-state zero-copy arena submission.
- [ ] Cell 14, `SWB3-063`. Move `main.js` after Cells 9 through 13. Check boot, input, frame dispatch, world switch, and menu save and resume.
- [ ] Cell 15, `SWB3-064`. Move `audio.js` after Cells 4 and 14. Check manifest and cue selection, priority and cooldown, floating listener origin, streaming OST equal-power crossfade (`SWB3-078`), ambient loops, and context lifetime.

### Cell 16. Cutover

- [ ] Complete the v2-to-v3 migrator under `SC3-A-018`. Verify copied terrain, edits, inventory, and position before destination publication. Interrupt a live copy and confirm the source remains readable. Retry and recover the same data.
- [ ] Run `SWB3-065` and the v3.0 cases in the [SC3 traceability table](specs/selunecraft-moonbit-web-migration/spec.md#sc3-traceability). Record the v3.1 deferral for `SC3-B-010`.
- [ ] Run live `SC3-A-010` with revision 2 dirty when revision 1 completes. Keep the chunk resident until revision 2 is durable.
- [ ] Run live `SC3-A-013` with 1,024 committed IndexedDB chunks. Reload with OPFS restored. Verify the exact chunks and unchanged IndexedDB authority.
- [ ] Run live `SC3-A-014` with one quota failure. Verify the edit stays queued, then persists through retry and reload.
- [ ] Run live `SC3-A-015` with both stores denied. Verify the unsaved marker, menu warning, and absence of a recorded authority.
- [ ] Run live `SC3-A-021` with an unavailable stored authority. Restore that backend. Verify saving resumes there.
- [ ] Run `SWB3-066` through `SWB3-068`. Check the menu Save, Reload, and Resume regression case (closed at RC10b `e92bc962`), wide-coordinate edits, and v3 drop, chest, and door isolation.
- [ ] Run `SWB3-069` in v3.0 for the asserted deferral record. In v3.1, verify the reduced-detail cache from 9 through 32 chunks and matching border heights. Reject claims of horizon coverage from the v3.0 fixture.
- [ ] Run `SWB3-070` for the independent `SC3-B-009` receipt. Attest each active Wasm-GC artifact across 600 warmed frames. Require combined application, generated glue, HUD, and Wasm-GC counters to agree on zero allocations and zero per-frame copies. Detect an injected allocation in application, glue, or HUD code and detect a JS fallback run.
- [ ] Run `SWB3-071` through `SWB3-073` and `SWB3-076` through `SWB3-078`. Require zero hand-written production JS, generated include provenance, both shell roots in parity, checked uniform locations, pure-MoonBit glTF 2.0 parsing for all 59 GLB assets, and 4.0-second equal-power streaming soundtrack crossfade.
- [ ] Run `SWB3-074`. Bind receipts to the tree, runner, fixture, browser build, execution architecture, target, shell root, and output hashes. Include live storage outcomes, independent `SC3-B-009` measurements, and the `SC3-B-010` disposition.
- [ ] Run `SWB3-075`. Rehearse rollback to the prior immutable shell with compatible data or a validated pre-migration snapshot.

## Gate commands

Run these examples from the candidate checkout after the corresponding implementation cell. Run each row on the declared targets and fail if its required case or mutant has no result. Keep the MARS rows open until evidence receives review at the declared scope.

```bash
set -euo pipefail
export SELUNE_REPO="$PWD"
drwatt --root openspec/changes/selune-web-v3 validate
drwatt --root openspec/changes/selune-web-v3 ears --strict
node scripts/verify-web-v3.mjs --requirement SWB3-043
node scripts/verify-web-v3.mjs --requirement SWB3-046
node scripts/verify-web-v3.mjs --requirement SWB3-055
node scripts/verify-web-v3.mjs --requirement SWB3-066
node scripts/verify-web-v3.mjs --requirement SWB3-070
```

Check and test both modules on each target. After updating the production script, pin three outputs in its release manifest. Include the JS build, the fast Wasm-GC build, and the baseline Wasm-GC build. Verify staged and mirrored digests for each output.

```bash
set -euo pipefail
export SELUNE_REPO="$PWD"
for target in native js wasm-gc; do
  (cd libs/jenevelle && moon check --frozen --deny-warn --target "$target")
  (cd libs/jenevelle && moon test --frozen --deny-warn --target "$target")
  (cd games/selunecraft && moon check --frozen --deny-warn --target "$target")
  (cd games/selunecraft && moon test --frozen --deny-warn --target "$target")
done
(cd games/selunecraft && ./build_web.sh --frozen)
```

Run the formal and coverage checks at integration. Use the bounded scenario and mutant commands recorded in the MARS ledger.

```bash
set -euo pipefail
export SELUNE_REPO="$PWD"
(cd libs/jenevelle && moon prove --frozen --deny-warn proofs)
(cd libs/jenevelle && MOON_PROVE_PRELUDE_OVERRIDE="$HOME/.moon/lib/prelude_proof_machine_int" \
  moon prove --frozen --deny-warn proofs)
(cd spec && lake build JenevelleV3Kernels ProofAudit)
./bin/selune mars check libs/jenevelle/obligations_v3.mars --fresh --exercise --strict-mutants
./bin/selune mars audit libs/jenevelle/obligations_v3.mars
./bin/selune mars coverage libs/jenevelle/obligations_v3.mars
```

Run the complete row gate against the exact candidate tree before release. In v3.0, `SWB3-069` must assert the deferral case and reject a false horizon claim. Use the enabled horizon case for v3.1.

```bash
set -euo pipefail
export SELUNE_REPO="$PWD"
for n in $(seq 1 78); do
  printf -v requirement 'SWB3-%03d' "$n"
  node scripts/verify-web-v3.mjs --requirement "$requirement"
done
```
