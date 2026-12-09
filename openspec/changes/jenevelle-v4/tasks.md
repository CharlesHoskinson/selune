# Jenevelle v4 implementation tasks

The proposed implementation root is a Selûne integration checkout based on v0.5.0. The ten assignments below grant disjoint source paths there. The paths named checks/acceptance are relative to the v4 change directory in that checkout. Each worker writes temporary outputs only in its assigned lane scope. Keep the held-out suite, v1–v3 ledgers and the Stage 2 input artifacts read-only. Coordinate shared root build and release registration through the integrator after the wave. This plan describes the implementation fleet. Its acceptance and proof tasks are open.

## Phase 0 — choose the execution profiles

- [ ] **N01 Benchmarks.** Own libs/jenevelle/v4_bench/ and checks/acceptance/runtime-performance. Pin the four workloads and reference oracles. Build the output comparison and run plain JS, MoonBit JS, WasmGC and linear Wasm. Measure packing, allocations, crossing count, bytes, upload and full-frame costs. Probe host-visible staging and isolate shared and transfer-backed paths. Submit an eligible comparison per proposed hot kernel. Keep the baseline for paths with insufficient evidence.
- [ ] **Phase 0 exit.** Select a byte producer, transport and execution target per hot kernel. Freeze the fixture schema, canonical output comparator and benchmark receipt. Hand the measured decision to N02, N03 and N04. Leave the optional command-buffer renderer on the research track until its candidate target and v3 compatibility are established.

## Wave A — MoonBit core, frame bridge and formal models

- [ ] **N02 Scene runtime.** Own libs/jenevelle/v4_scene/ and checks/acceptance/scene-and-animation-runtime. Implement transactional graph edits, ordered transforms, the sample clock, clip blending, palettes and fixed-step simulation. Bind the finite pose, joint-order and replay checks. Add the v3 save compatibility invocation to the lane runner. Supply source-level proof contracts for parent index and pose bounds to N04.
- [ ] **N03 Frame and GPU runtime.** Own libs/jenevelle/v4_render/ and checks/acceptance/frame-staging-and-render-backends. Publish the frame envelope and ticket interfaces first. Wire StagingArena, WorkerPool and BrowserWebGL2Port through a generated host boundary. Implement generation, upload and fallback handling. Run capacity, stale reply, context loss and per-object upload mutants. Export the state events that N10 uses for semantic status, focus and suspension.
- [ ] **N04 Formal chain.** Own spec/jenevelle_v4/, libs/jenevelle/v4_proofs/ and this change's obligations_v4.mars during implementation. State Quint models from the EARS responses. Start scene, worker, arena and renderer transitions in Wave A. Pin the model, invariant order, IR and proof modules. Bind production kernels to the corresponding v3 and v4 call sites without editing inherited ledgers. Verify both MoonBit proof preludes. Use Lean reachability and operation theorems for the selected model claims and production refinements.
- [ ] **Wave A exit.** Verify native, JS and WasmGC public interfaces and targeted control results. Run with frozen resolution and warnings denied. Compare a deterministic native and browser fixture. Offer the stable asset ticket and packed span interfaces to Wave B.

## Wave B — GLB, animator skills and motion review

- [ ] **N05 Runtime GLB.** Own libs/jenevelle/v4_gltf/ and checks/acceptance/runtime-asset-loading. Implement the bounded core parser, accessors and clip admission. Define normalized mesh, skin and clip outputs for the frame bridge. Check valid core GLB, overflow, bad digest and unsupported required extension fixtures. Send the accessor arithmetic and implementation trace to N04.
- [ ] **N06 Animator skills.** Own skills/jenevelle-v4/ and checks/acceptance/animator-skill-library. Add all 16 skill packages with local references and fixture checks. Pin routing, metric and criterion formats. Test malformed package and unavailable optional provider controls. Freeze a shot brief for N07 and N08.
- [ ] **N07 Capture and review.** Own libs/jenevelle/v4_review/, tools/jenevelle-v4-review/ and checks/acceptance/motion-review-and-capture. Implement rational frame capture keys, repeatable browser capture, contact sheets, motion metrics and revision-bound review. Exercise missing approval, bad clip identity, foot slide and discontinuity controls. Send review transitions and witnesses to N04.
- [ ] **Wave B exit.** Demonstrate the skinned GLB fixture on the selected runtime through a repeatable frame capture. Confirm clip IDs and the review clock across N05, N06 and N07. Freeze the publication manifest fields for Wave C.

## Wave C — Blender pipeline, browser QA and MARS closure

- [ ] **N08 Blender jobs.** Own tools/jenevelle-v4-blender/jobs/ and checks/acceptance/blender-authoring-jobs in the external authoring tool tree and change checkout respectively. Pin Blender and implement headless jobs, inspection separation, slotted actions and terminal attempt settlement. Verify repeatability, context failures and cancelled-result refusal.
- [ ] **N09 Export and publication.** Own tools/jenevelle-v4-blender/export/, libs/jenevelle/v4_publish/, checks/acceptance/gltf-export-and-validation and checks/acceptance/asset-publication-and-round-trip. Implement export validation before and after optimization. Bind the final digest, clip map and exporter profile. Implement atomic revision advance, hot reload, rollback and cross-renderer identity checks. Verify injected axis error, invalid GLB, stale result and interrupted commit.
- [ ] **N10 Browser experience and QA.** Own libs/jenevelle/v4_browser/, tools/jenevelle-v4-browser-qa/ and target/visual-qa/. Build the HTML-first interfaces, four surface modes, both themes and interaction semantics against N03’s contract. Exercise D1–D5 and P1–P3 on the specified browsers and Brave. Inspect PNG panels and validate focus, contrast, targets and semantic output. Deliver the CDP trace script and captures to N01. Supply browser case invocations to N03 and N07 through their published runner interface.
- [ ] **N04 formal closure.** Add job settlement, publication and hot-reload models and source pins. Exercise single-fault mutants against named invariants and witnesses. Prove premises and use one drop countermodel per premise. Register reviewed Lean modules through the integrator. Use fresh DrWatt and MARS checks on the integrated candidate. Keep proof claims scoped to the audited declaration and candidate tree.
- [ ] **Wave C exit.** Exercise the first end-to-end fixture from scene spec through human review. Replay the five v3 carry-forward gates and the strict-CSP release build. Check v3 baseline findings F-01–F-05 when reviewing closure. Report actual gate verdicts and open implementation obligations. Preserve L0–L3 boundaries.

## Gate commands and receipt ownership

- [ ] The capability runner takes one SWB4 ID and executes the acceptance and negative-control fixtures at the corresponding anchor. The shared dispatch command invokes checks/acceptance/<capability>. A missing runner exits nonzero. Replace neither the acceptance scenario nor a test run with an anchor existence check.
- [ ] Verify compiler and test result counts. Run MoonBit check and test with --frozen --deny-warn. Run moon prove with the pinned default and machine-int preludes. Pin the package and inspect proof inputs. Use the actual shell and release roots for browser checks.
- [ ] Compare EARS sentences and anchors against the generated manifest. Run DrWatt validate, strict EARS lint and the specification snapshot. Run MARS check --fresh and coverage --fresh. At the release candidate, run exercise with strict mutants and audit with reviewed proof artifacts. Read status --audit and all blockers, stale sources and uncovered sources.
- [ ] Record measured results against the exact tree, artifacts and receipts. Verify witness reachability and refusal behavior with separate controls. Keep unrun implementation checks and proofs NEEDS-RUN.
- [ ] Apply the host disk admission and cap heavy jobs with systemd-run --user --scope -p MemoryMax=6G -p MemorySwapMax=2G. Follow the owner’s coordinator and Warden rulings at dispatch and wave gates.

## Requirement tasks

Each linked task owns the implementation, its acceptance fixture and its negative control. The worker assignments above own the common integration and proof work.

- [ ] [SWB4-001](specs/scene-and-animation-runtime/spec.md#requirement-swb4-001-invalid-scene-graph) invalid scene graph.
- [ ] [SWB4-002](specs/scene-and-animation-runtime/spec.md#requirement-swb4-002-world-transform-propagation) world transform propagation.
- [ ] [SWB4-003](specs/scene-and-animation-runtime/spec.md#requirement-swb4-003-time-indexed-pose-sampling) time indexed pose sampling.
- [ ] [SWB4-004](specs/scene-and-animation-runtime/spec.md#requirement-swb4-004-declared-animation-transitions) declared animation transitions.
- [ ] [SWB4-005](specs/scene-and-animation-runtime/spec.md#requirement-swb4-005-skinning-palette) skinning palette.
- [ ] [SWB4-006](specs/scene-and-animation-runtime/spec.md#requirement-swb4-006-invalid-animation-input) invalid animation input.
- [ ] [SWB4-007](specs/scene-and-animation-runtime/spec.md#requirement-swb4-007-deterministic-simulation-steps) deterministic simulation steps.
- [ ] [SWB4-008](specs/scene-and-animation-runtime/spec.md#requirement-swb4-008-bounded-ik-with-root-motion) bounded ik with root motion.
- [ ] [SWB4-009](specs/scene-and-animation-runtime/spec.md#requirement-swb4-009-legacy-runtime-compatibility) legacy runtime compatibility.
- [ ] [SWB4-021](specs/frame-staging-and-render-backends/spec.md#requirement-swb4-021-generated-abi-admission) generated abi admission.
- [ ] [SWB4-022](specs/frame-staging-and-render-backends/spec.md#requirement-swb4-022-staged-slice-bounds) staged slice bounds.
- [ ] [SWB4-023](specs/frame-staging-and-render-backends/spec.md#requirement-swb4-023-frame-upload-batches) frame upload batches.
- [ ] [SWB4-024](specs/frame-staging-and-render-backends/spec.md#requirement-swb4-024-worker-reply-identity) worker reply identity.
- [ ] [SWB4-025](specs/frame-staging-and-render-backends/spec.md#requirement-swb4-025-renderer-fallback-ordering) renderer fallback ordering.
- [ ] [SWB4-026](specs/frame-staging-and-render-backends/spec.md#requirement-swb4-026-gpu-context-recovery) gpu context recovery.
- [ ] [SWB4-027](specs/frame-staging-and-render-backends/spec.md#requirement-swb4-027-hidden-page-suspension) hidden page suspension.
- [ ] [SWB4-028](specs/frame-staging-and-render-backends/spec.md#requirement-swb4-028-reduced-motion-step-mode) reduced motion step mode.
- [ ] [SWB4-029](specs/frame-staging-and-render-backends/spec.md#requirement-swb4-029-semantic-first-response) semantic first response.
- [ ] [SWB4-030](specs/frame-staging-and-render-backends/spec.md#requirement-swb4-030-progressive-gpu-startup) progressive gpu startup.
- [ ] [SWB4-031](specs/frame-staging-and-render-backends/spec.md#requirement-swb4-031-keyboard-parity) keyboard parity.
- [ ] [SWB4-032](specs/frame-staging-and-render-backends/spec.md#requirement-swb4-032-accessible-scene-state) accessible scene state.
- [ ] [SWB4-033](specs/frame-staging-and-render-backends/spec.md#requirement-swb4-033-theme-and-interaction-states) theme and interaction states.
- [ ] [SWB4-034](specs/frame-staging-and-render-backends/spec.md#requirement-swb4-034-touch-hit-area-and-spacing) touch hit area and spacing.
- [ ] [SWB4-035](specs/frame-staging-and-render-backends/spec.md#requirement-swb4-035-responsive-reading-order) responsive reading order.
- [ ] [SWB4-036](specs/frame-staging-and-render-backends/spec.md#requirement-swb4-036-surface-primary-actions) surface primary actions.
- [ ] [SWB4-037](specs/frame-staging-and-render-backends/spec.md#requirement-swb4-037-production-shell-compatibility) production shell compatibility.
- [ ] [SWB4-038](specs/frame-staging-and-render-backends/spec.md#requirement-swb4-038-arena-ownership-fencing) arena ownership fencing.
- [ ] [SWB4-039](specs/frame-staging-and-render-backends/spec.md#requirement-swb4-039-exact-evidence-badges) exact evidence badges.
- [ ] [SWB4-040](specs/frame-staging-and-render-backends/spec.md#requirement-swb4-040-hidden-gpu-resource-generation) hidden gpu resource generation.
- [ ] [SWB4-041](specs/runtime-asset-loading/spec.md#requirement-swb4-041-glb-envelope-admission) glb envelope admission.
- [ ] [SWB4-042](specs/runtime-asset-loading/spec.md#requirement-swb4-042-accessor-bounds) accessor bounds.
- [ ] [SWB4-043](specs/runtime-asset-loading/spec.md#requirement-swb4-043-core-skinned-asset-profile) core skinned asset profile.
- [ ] [SWB4-044](specs/runtime-asset-loading/spec.md#requirement-swb4-044-required-extension-support) required extension support.
- [ ] [SWB4-045](specs/runtime-asset-loading/spec.md#requirement-swb4-045-active-asset-demand) active asset demand.
- [ ] [SWB4-046](specs/runtime-asset-loading/spec.md#requirement-swb4-046-worker-asset-preparation) worker asset preparation.
- [ ] [SWB4-047](specs/runtime-asset-loading/spec.md#requirement-swb4-047-asset-identity-admission) asset identity admission.
- [ ] [SWB4-048](specs/runtime-asset-loading/spec.md#requirement-swb4-048-static-refusal-presentation) static refusal presentation.
- [ ] [SWB4-061](specs/runtime-performance/spec.md#requirement-swb4-061-phase-zero-workload-matrix) phase zero workload matrix.
- [ ] [SWB4-062](specs/runtime-performance/spec.md#requirement-swb4-062-measured-backend-selection) measured backend selection.
- [ ] [SWB4-063](specs/runtime-performance/spec.md#requirement-swb4-063-gpu-staging-measurements) gpu staging measurements.
- [ ] [SWB4-064](specs/runtime-performance/spec.md#requirement-swb4-064-representative-browser-trace) representative browser trace.
- [ ] [SWB4-065](specs/runtime-performance/spec.md#requirement-swb4-065-release-loader-measurement) release loader measurement.
- [ ] [SWB4-066](specs/runtime-performance/spec.md#requirement-swb4-066-qualified-performance-receipts) qualified performance receipts.
- [ ] [SWB4-067](specs/runtime-performance/spec.md#requirement-swb4-067-staging-feasibility-probe) staging feasibility probe.
- [ ] [SWB4-068](specs/runtime-performance/spec.md#requirement-swb4-068-browser-review-matrix) browser review matrix.
- [ ] [SWB4-101](specs/animator-skill-library/spec.md#requirement-swb4-101-portable-skill-packages) portable skill packages.
- [ ] [SWB4-102](specs/animator-skill-library/spec.md#requirement-swb4-102-shot-brief-skill-routing) shot brief skill routing.
- [ ] [SWB4-103](specs/animator-skill-library/spec.md#requirement-swb4-103-declared-skill-checks) declared skill checks.
- [ ] [SWB4-104](specs/animator-skill-library/spec.md#requirement-swb4-104-unavailable-optional-provider) unavailable optional provider.
- [ ] [SWB4-105](specs/animator-skill-library/spec.md#requirement-swb4-105-scoped-animation-workflow-evidence) scoped animation workflow evidence.
- [ ] [SWB4-121](specs/motion-review-and-capture/spec.md#requirement-swb4-121-deterministic-frame-capture) deterministic frame capture.
- [ ] [SWB4-122](specs/motion-review-and-capture/spec.md#requirement-swb4-122-motion-metric-trace) motion metric trace.
- [ ] [SWB4-123](specs/motion-review-and-capture/spec.md#requirement-swb4-123-stale-review-inputs) stale review inputs.
- [ ] [SWB4-124](specs/motion-review-and-capture/spec.md#requirement-swb4-124-review-stage-progression) review stage progression.
- [ ] [SWB4-125](specs/motion-review-and-capture/spec.md#requirement-swb4-125-readable-evidence-surfaces) readable evidence surfaces.
- [ ] [SWB4-126](specs/motion-review-and-capture/spec.md#requirement-swb4-126-human-final-approval-record) human final approval record.
- [ ] [SWB4-127](specs/motion-review-and-capture/spec.md#requirement-swb4-127-invalid-capture-sample) invalid capture sample.
- [ ] [SWB4-201](specs/blender-authoring-jobs/spec.md#requirement-swb4-201-versioned-scene-job-input) versioned scene job input.
- [ ] [SWB4-202](specs/blender-authoring-jobs/spec.md#requirement-swb4-202-repeatable-headless-authoring) repeatable headless authoring.
- [ ] [SWB4-203](specs/blender-authoring-jobs/spec.md#requirement-swb4-203-slotted-action-binding) slotted action binding.
- [ ] [SWB4-204](specs/blender-authoring-jobs/spec.md#requirement-swb4-204-cancelled-job-output) cancelled job output.
- [ ] [SWB4-205](specs/blender-authoring-jobs/spec.md#requirement-swb4-205-unapproved-authoring-execution) unapproved authoring execution.
- [ ] [SWB4-206](specs/blender-authoring-jobs/spec.md#requirement-swb4-206-job-failure-settlement) job failure settlement.
- [ ] [SWB4-221](specs/gltf-export-and-validation/spec.md#requirement-swb4-221-export-coordinate-contract) export coordinate contract.
- [ ] [SWB4-222](specs/gltf-export-and-validation/spec.md#requirement-swb4-222-exported-clip-identity) exported clip identity.
- [ ] [SWB4-223](specs/gltf-export-and-validation/spec.md#requirement-swb4-223-invalid-export-artifact) invalid export artifact.
- [ ] [SWB4-224](specs/gltf-export-and-validation/spec.md#requirement-swb4-224-publishable-artifact-provenance) publishable artifact provenance.
- [ ] [SWB4-225](specs/gltf-export-and-validation/spec.md#requirement-swb4-225-optional-export-profile) optional export profile.
- [ ] [SWB4-241](specs/asset-publication-and-round-trip/spec.md#requirement-swb4-241-unvalidated-artifact-publication) unvalidated artifact publication.
- [ ] [SWB4-242](specs/asset-publication-and-round-trip/spec.md#requirement-swb4-242-atomic-revision-publication) atomic revision publication.
- [ ] [SWB4-243](specs/asset-publication-and-round-trip/spec.md#requirement-swb4-243-stale-hot-reload) stale hot reload.
- [ ] [SWB4-244](specs/asset-publication-and-round-trip/spec.md#requirement-swb4-244-synchronized-round-trip-review) synchronized round trip review.
- [ ] [SWB4-245](specs/asset-publication-and-round-trip/spec.md#requirement-swb4-245-publication-failure-recovery) publication failure recovery.
- [ ] [SWB4-246](specs/asset-publication-and-round-trip/spec.md#requirement-swb4-246-artifact-rollback-selection) artifact rollback selection.
