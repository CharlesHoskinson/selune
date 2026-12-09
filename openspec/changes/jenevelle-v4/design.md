# Jenevelle v4 design

## Scene and animation runtime

Use MoonBit 1.0 RC1 and pin the Selûne toolchain. Keep domain values in MoonBit and platform calls behind generated, target-private adapters. Declare packages with MOON DSL manifests. Keep existing native, JS and WasmGC port signatures compatible. Publish generated interfaces and compare the cross-target signatures before release.

A scene snapshot has a scene revision and stable node IDs. It stores parent indices and TRS data in flat arrays. Validate and topologically order an edited hierarchy before committing its revision. Compute world matrices as parent world times local. Propagate dirtiness to descendants and generate the same deterministic order for packed buffers. Preserve finite values through composition. Each benchmark profile pins its floating-point comparator.

The sampler takes a clip ID and explicit rational sample time. Normalize quaternion rotations and apply the interpolation mode declared by the track. Compute skin palettes from the declared joint order and inverse bind matrices. Evaluate guarded blends at an explicit clock, with the endpoints and transition duration in the profile. Extract root motion once. For IK, pin the solver, iteration cap, joint constraints and error metric in the fixture. For springs, procedural motion, voxel meshing and particles, pin the step, update order and seed. A replay hashes the canonical outputs or compares them through the named numeric tolerance. Compile-time SIMD and GPU compute are profile-specific choices selected by the benchmark and conformance gates.

Keep v3 OPFS save authority and worker fences. The v4 asset publisher uses its own storage namespace and revision stream. Preserve the v2-to-v3 migration route and test terrain, edit, inventory and position through the production Save, Reload and Resume entry points.

## Worker, staging and GPU boundary

Reuse the observable v3 interfaces before extending them. StagingArena owns checked slices and the existing begin/validate/end lifecycle. WorkerPool owns dispatch, cancellation and epoch checks. BrowserWebGL2Port owns fallback rendering. BrowserOpfsPort supplies the existing authority and durable storage boundary. Keep the current .mbti interfaces visible to callers. Inspect the implementations to confirm reuse of v3_upload_fits, v3_worker_admit and v3_next_revision in the applicable gates.

A v4 worker ticket adds scene revision, clip ID, artifact digest when known, and a monotonic request generation. Retain the existing world epoch, chunk key, residency and request generation where the job uses the v3 world path. A reply may settle only the exact active ticket. Release leases by their original ticket even if the reply is stale. Bound the queue and terminate a timed-out attempt through the same settlement reducer.

A frame envelope carries the scene revision, frame index, renderer generation, arena generation and a bounded list of buffer spans and draw commands. A span identifies its destination buffer, byte offset, byte count and alignment. Validate the entire envelope before submitting any command. Check spans with subtraction from a validated capacity before computing an end index. Reject resource handles from an earlier renderer generation.

The producer leases a writable byte span. Publication makes it immutable until the matching consumer acknowledges or retires the lease. Recreate views after memory growth and invalidate them on generation changes. On the main thread, replay one generated host batch for each uploaded frame. A batch can issue multiple GPUQueue.writeBuffer calls for distinct declared destinations. Measure host invocations and destination writes separately.

Start with host-visible byte buffers and measure the pinned WasmGC direct-write path. Do not assume a GC array is a typed byte view. If the toolchain cannot expose the required storage safely, test a linear Wasm byte producer and a transfer-backed packet. Use shared bytes only in a cross-origin isolated profile with the required COOP and COEP headers. Keep a transfer-backed path otherwise. Keep MoonBit heap values local to their worker. Reuse initialized buffers and prewarm pipelines where the measured profile benefits. Use the three.js reference as a conformance and benchmark oracle. Production dependencies and generated glue remain subject to the v3 release gates.

On startup choose WebGPU, then BrowserWebGL2Port, then the static keyframe Step view. An unavailable adapter and a failed context are explicit backend states. On device or context loss, render the static checkpoint while recovering or trying the next backend. Preserve scene revision, clip ID, timestamp, selected object, camera bookmark and visible focus in TEA state. Retire old GPU handles before accepting a replacement context. Restore the matching playback snapshot after the new context is ready. Show the reason with Retry GPU Context or Continue in Step View. Pause requestAnimationFrame and WebAudioMixer activity while the document is hidden.

## GLB runtime admission

The first shipping profile is self-contained GLB 2.0. Support indexed triangle geometry, node TRS, skinned joints with core four influences, morph targets, and the selected animation paths and interpolation modes. Require finite decoded numbers and normalized skin weights within the profile tolerance. Verify parent references, inverse bind counts, clip identities and joint index bounds before constructing a live scene. Reject features outside the selected profile with a typed refusal.

Parse the header before allocating from declared data. Validate magic, format version, total length, chunk order, chunk padding, buffer views, alignment, accessor shape and stride. Check every multiplication and addition used in a byte span. Specify a positive fixture at the boundary and a mutation that exceeds it by one element. Verify the publication manifest and payload digest before decoding. Where optional capabilities are admitted, pin the exact support matrix for meshopt, Draco, KTX2/Basis and KHR_animation_pointer. Check required extension support before loading the selected decoder. Keep optional payloads and secondary clips out of the first request.

WorkerPool decodes and prepares buffers for the selected asset ticket. StagingArena validates the packed result at the host boundary. Activate an admitted revision at the next frame boundary. Preserve the previous asset and checkpoint across refusal, cancellation or late decode. Expose the exact reason in the workbench and viewport.

## Animator skill library and motion review

Supply a named SKILL.md directory for each skill. Use the portable name and description frontmatter, with scripts, references and assets loaded on demand. Require local references to resolve in the package, and validate the published format. Keep Blender Python scripts in the external authoring tool tree. Keep Python files out of MoonBit repositories. Author motion checks against a named shot criterion and pinned fixture. Route optional external services through explicit profiles and use normalized interchange clips for verification.

| Skill | Trigger and technique check |
| --- | --- |
| anim-director | Build a shot list from beats and staged intent. Record human approval of criteria. |
| anim-principles | Audit the twelve principles against reference poses, measured heuristics and a reviewer checklist. |
| anim-spacing-curves | Plot spacing and derivatives. Check key reduction against a pose error bound. |
| anim-blocking-to-polish | Record stepped blocking, spline and polish checkpoints and their gate evidence. |
| anim-locomotion | Check foot contact, root motion and loop continuity on a pinned gait. |
| anim-secondary-physics | Measure spring or Verlet response for overshoot and settling. |
| anim-camera-cinematography | Render framing and motion overlays. Check subject bounds and screen direction. |
| anim-lighting-lookdev | Produce a value map and silhouette comparison for the shot. |
| rig-and-skin | Validate naming, rest pose, weight sums, influence limits and test deformations. |
| mocap-cleanup-retarget | Compare mapping, jerk and root drift before and after filtering. |
| facial-lipsync | Compare paired viseme and phoneme timing on the clip clock. |
| voxel-stylized-anim | Verify hold counts and snap rules against the stepped bake profile. |
| vfx-particles-tsl | Check particle and VAT replay and capture the specified shader or GPU timing. |
| blender-pipeline | Execute the approved headless job and compare the validated re-import. |
| web-runtime-capture | Capture deterministic browser frames and build a captioned contact sheet. |
| moonbit-webgpu-engine | Exercise command-buffer layout and benchmark profiles against the engine fixture. |

Use a rational frame index and rate to select equivalent Blender and browser samples. Record the numeric conversion and round only at the renderer boundary. For motion review, report velocity, acceleration, jerk, contact velocity, penetration, root drift and loop or transition discontinuities. Include units, thresholds, the sample interval and frames that triggered each finding. Produce contact sheets, trail overlays and metric plots. Technical review detects defects in the pinned shot. Humans approve blocking, spline and final polish for the current revision. Record approvals and manual interventions against the shot, including any authored correction or repair. The ten-second fixture and two-intervention ceiling are measurement candidates.

## Blender jobs, export and publication

Keep the versioned text scene spec as the input of record. It provides the scene revision, asset digests, rigs, shots, cameras, clips, rate and seed. Define two cleanly separated named Blender toolchain profiles, together with their executable, exporter preset, validator and script digests: (1) `blender-5.3.0-odin-release` is the active verified release profile on `odin`, pinning exact Blender 5.3.0 (`build 02f0899d78e3`, binary SHA-256 `baaa36cb5d7a35092388e6d123739b0829012c252b0705bc2debec292e4ebffb`), slotted Actions (`action -> layer -> strip -> channelbag`), and Khronos `gltf-validator` `2.0.0-dev.3.10`; (2) `blender-5.2-lts-baseline` is maintained strictly as a separate compatibility target, recorded honestly as `NEEDS-RUN` (`unknown` / unverified) on hosts without Blender 5.2 LTS installed and never conflated with `blender-5.3.0-odin-release`. Use fixed headless bpy entry points for build, rig, animate, bake and export. Read slotted action data through action, layer, strip and channel bag. Treat action slot and clip ID as identity. Use Blender Lab for inspection and documentation against the running version. Keep execution in an isolated job directory with a fixed script profile.

Each result carries the job ID, attempt, cancellation epoch, source input digest, stage and diagnostics. Settle a matching active attempt once. A retry increments the attempt and uses fresh output staging. Cancellation or supersession prevents later publication. Normalize output before repeatability comparison. Keep source paths and generated binaries inspectable through digest-addressed records.

Export meters, the pinned Blender-to-glTF axis transform and explicit profile metadata. Verify a known asymmetric rig, transforms, camera and clip mapping after re-import. Run the pinned Khronos validator on exported bytes. If optimization changes them, validate the final bytes again. Require the named core and extension profiles in both exporter and loader before publishing an optional format. Version baked skeleton, morph and VAT profiles separately if adopted. The artifact manifest records scene revision, GLB digest, validation digest, extension profile, clip IDs to animation indices, duration, sample rate and tool digests.

Write and verify immutable artifact bytes before updating the active reference. Use the BrowserOpfsPort authority boundary for browser storage isolation. Keep publication files in a separate asset namespace. Use one transactional IndexedDB metadata update for the revision compare-and-swap in the browser profile. Apply the update only after readback verifies the bytes. On failure leave the previous reference active. Treat hot reload as an offer to load a validated revision. Verify the offer again at publish time and the decode ticket at activation time. Restore a known-good payload through a new validated monotonic publication. Record a typed reason and recovery action on the workbench when storage or admission refuses the candidate.

| Handoff | Producer and consumer | Required identity |
| --- | --- | --- |
| Scene spec to job | Part 2 selects the shot. Part 3 owns job input and execution. | Scene revision, input digest, clip ID, job ID, attempt and cancellation epoch |
| Job to validated GLB | Part 3 export and validation pass the artifact to Part 3 publication. | Scene revision, artifact digest, validation digest, clip map and profile |
| Validated GLB to runtime | Part 3 publishes. Part 1 checks admission. | Scene revision, artifact digest, clip ID, selected profile and activation ticket |
| Runtime and Blender to capture | Part 1 supplies browser output. Part 3 supplies Blender output. Part 2 owns comparison. | Scene revision, artifact digest, clip ID and rational sample time |
| Capture to review | Part 2 compares and records the approval. | Both capture digests, scene revision, artifact digest, clip ID, sample clock and criteria version |

The artifact digest enters the chain at validation. Before that point, the scene and input digests identify the job. For round-trip comparison, match joint positions and silhouette metrics with declared units and tolerances. Keep renderer-specific shading outside the silhouette comparator.

## Browser surfaces and semantic controls

Use the project design principles and incumbent Selûne brand token system. Preserve ref → sys → comp resolution and style controls through --selune-sys-* roles. Use Astral Midnight as the default (midnight). Use Celestial Vellum for the light theme (vellum). Pin the theme roles and full tonal ramps to the incumbent token files. Use Moonglow for primary action, Silverfire for secondary action, Astral Amethyst for optional guidance, Waxing Amber for warning, and Shar’s Umbra for refusal. Use on-role tokens for foregrounds, including container variants and disabled states. Check Trust-Hue Separation for evidence.

| Theme | Surface | Lowest–highest container | On-surface | On-surface variant |
| --- | --- | --- | --- | --- |
| Astral Midnight | `#070B16` | `#050811`–`#1D2D4F` | `#F0F5FC` | `#B8C8DF` |
| Celestial Vellum | `#F7F9FC` | `#FFFFFF`–`#D4E0EE` | `#0B1324` | `#2E4260` |

The accent pairs for Midnight and Vellum are Moonglow `#38E8C6` and `#08665E`, Silverfire `#38BDF8` and `#035E91`, Astral Amethyst `#B79CFF` and `#6324C9`, Waxing Amber `#FBBF24` and `#8A3B0B`, and Shar’s Umbra `#FF758F` and `#AD1237`. Apply these values through the semantic role tokens.

Use Cinzel for flagship wordmarks and Space Grotesk with balanced wrapping for headings. Use Inter for body and Operate controls. Set JetBrains Mono with tabular numbers and slashed zeros on evidence IDs, digests, frame times and timestamps. Bundle fonts locally with system fallbacks. Use authored 16×16 SVG icons with 1.5 px strokes, including the six lunar worktree indicators where that view presents worktree state. Pair verdict words with distinct shapes. Map all ten exact values to the canonical evidence badge variants. Use one elevation treatment per surface and preserve the Zero-Halo Rule.

| Surface | Impeccable mode and action | Layout |
| --- | --- | --- |
| Scene and animation viewport | Experience. Play, pause or step the active clip. | Dominant canvas at desktop scale, compact bottom timeline and collapsible inspector. Use the available 100dvh viewport. Keep chrome clear of the focused rig. |
| Asset, rig, Blender job and evidence workbench | Operate. Inspect or validate the selected revision or job. | Flat tonal panes, 16 px outer padding, 12–16 px gutters, sticky headers and tabular values. Keep panes free of nested cards. Use Tabs, VirtualList, Form, Menu, Popover, Dialog, FocusTrap, ModalStack and Toast. |
| Shot brief, skill docs, contact sheets and reports | Read. Read and verify the stated criteria or evidence. | Semantic tables and captioned figures in one 65–75ch column, with 32–48 px heading separation. |
| Optional scene entry | Persuade. Open Scene. | One entry action with a concrete scene description. |

Use exact verb-object labels and keep copy for navigation, action or status. Place fixture scope, active backend and open evidence gates beside metrics. Keep primary buttons filled with on-primary labels. Use a tonal or outline treatment for secondary actions. Use a native range input with a Material track, active fill, visible thumb, and elapsed and total time. Give each icon-only control, canvas region, timeline and inspector an accessible name. Set range aria-valuetext to frame, timestamp and checkpoint. Link validation errors and primary-action refusals with descriptive semantics.

Verify default, hover, focus-visible, pressed, selected, disabled, loading, empty and error treatments without layout shift. Use a 2 px focus-visible ring with 2 px offset, Silverfire in Midnight and vellum-secondary in Vellum. Preserve focus through resize, theme and inspector changes. Verify 4.5:1 body, label, caption and muted text contrast. Verify 3:1 outlines, icons, slider tracks and control boundaries against adjoining surfaces in both themes. Disabled controls retain a distinct accessible state and at least 3:1 legibility. Use 48×48 CSS px hit areas with 8 px gaps, including the thumb and compact desktop bars. Where desktop controls use 36–40 px visual chrome, expand the hit area without overlapping its neighbors. Test the actual interactive target bounds.

Preserve native button, link, input and select affordances. Use roving tabindex and linked aria-controls and aria-selected on tabs, with arrows and Home/End. Use arrows, typeahead and Escape for menu and popover, with aria-expanded and aria-haspopup. Modal dialogs trap focus and return it to the trigger on dismissal. Allow Escape except in a declared blocking recovery. On the timeline, Space or Enter activates a focused button, arrows move one frame, and PageUp/PageDown jump checkpoints. Provide named previous and next keyframe buttons.

## HTML-first delivery and degradation

Use HtmlServer with RouteTable and Hydrator. The first response includes the heading, navigation, shot, clip and checkpoint links, description or transcript, revision digest, validation summary and static checkpoint image. Preserve this markup and a reading route with scripts disabled. Hydrate TEA controls before starting heavy work. Order renderer and decoder work after first content paint. Mark actual first paint, control hydration, module instantiation, context creation, decode and activation in browser traces. Instantiate only the selected app_fast or app_baseline flavor. Defer secondary clips, contact sheets and optional decoders until requested. Keep strict CSP with zero eval, new Function, inline scripts and innerHTML, and preserve the inherited Wasm profile allowances.

Use responsive CSS Grid with Compact <600 px, Medium 600–839 px, Expanded 840–1199 px, Large 1200–1599 px and Extra-Large ≥1600 px. Keep a single-column fallback. Dock the inspector right on large desktop and the timeline below. On phone use heading, viewport or preview, playback, scene-state caption and inspector drawer in DOM order. Use container queries for inspector controls. Verify zero horizontal overflow and unobstructed focused geometry.

Read the reduced-motion preference before creating the render loop. Subscribe to preference changes. Start reduced-motion sessions in deterministic Step mode, with no autoplay, sway or idle particle drift. Set spatial transitions to 0 ms and preserve instant state cues. Gate optional UI spring motion behind no-preference. Mirror revision, clip, checkpoint, selected bone or node, backend and refusal reason in HTML. Use polite status for discrete checkpoints and backend changes. Use assertive status for validation refusal and context loss. Keep frame counters and continuously changing times out of live regions.

## Desktop, phone and Brave review

Run the desktop cases at 1280×720 and 1920×1080. Run the phone cases at 390×844 and 844×390 with touch emulation. Cover Midnight and Vellum on Chromium, Firefox and WebKit. Include the Brave Chromium release path. Record actual backend availability and injected faults. Save PNG panels under target/visual-qa/ and inspect the rendered frames directly.

| Case | Acceptance observations |
| --- | --- |
| D1 | With scripts disabled, the heading, navigation, static keyframe and provenance are legible and the layout stays intact. |
| D2 | Initial HTML paints before GPU or GLB work. Canvas stays dominant and inspector changes preserve playback control placement and rig visibility. |
| D3 | Keyboard traversal, tabs, timeline and dialog focus return work. Checkpoint announcements exclude per-frame chatter. |
| D4 | Reduced motion uses Step mode and 0 ms spatial transitions. Trigger unavailable WebGPU, context loss and unavailable WebGL. Observe the fallback and context restoration at the prior scene state and focus. |
| D5 | Refuse a malformed required extension and stale hot reload. Expose the exact reason and the actual recorded failed or counterexample verdict in the two presentation surfaces. |
| P1 | Portrait and landscape preserve single-column reading order, zero horizontal overflow and unclipped controls. |
| P2 | Hit bounds and spacing meet 48×48 px and 8 px across playback, slider, tabs, menu and dialog. Control contrast meets 3:1. |
| P3 | Touch scrub updates canvas and elapsed-time display. In Step and static fallback, checkpoints, transcripts and digests remain accessible. |

## Measurements and formal evidence

Trace cold navigation, first HTML paint, progressive startup and worker GLB decode with Chromium DevTools or Playwright CDP. Include 60 playback frames, five keyframe seeks, a clip switch, VirtualList inspection and tab changes. Capture desktop 1280×720 and throttled mobile 390×844. Record browser version, OS, CPU, GPU, viewport, graphics backend, JS/Wasm target, scene revision SHA-256, sample count, warmup, p50, p95 and p99. Keep browser lab interaction latency distinct from field INP.

| Metric | Candidate target or inherited limit |
| --- | --- |
| First content and largest content paint | Measure FCP and LCP. Target LCP ≤2500 ms. |
| Long tasks and total blocking time | Count tasks over 50 ms. Target zero during steady-state playback and scrubbing. |
| Lab interaction-to-next-paint | Target p95 below 100 ms for play, seek, tab and dialog controls. |
| Steady-state playback | Target ≤16.67 ms per frame on pinned desktop, zero idle-frame JS heap allocations and at most one host upload batch per uploaded frame. |
| Generated loader closure | Enforce 16,384 Brotli bytes per flavor, using v3 distinct-module accounting, quality 11 and window 22. Apply any approved exception by digest. |

Take correctness controls before selecting a faster backend. Publish measured rows with the raw command, receipt digest and matching candidate tree. Browser measurements and test results are L0. Quint reachability and strict single-fault mutants are L1. Verified dual-prelude MoonBit kernel receipts are L2. Use Lean and MARS audit for L3 credit at the stated scope.

Bind the arena, accessors, worker admission and revision arithmetic to pinned production calls for MoonBit proofs. Prove both mathematical and machine-integer versions. For each Quint model pin ordered invariants, raw IR, a reachability witness and a focused mutant per invariant. State Lean propositions over the same inputs and operations as the requirement. Use a separate witness and a drop countermodel for each necessary premise. Model and code rows have distinct scopes. Close a code refinement only with pinned implementation steps and a representation relation covering initial states and transitions. Keep MARS rows open pending these runs. Do not use audit findings F-01 through F-05 or old bounded runs as v4 proof credit.

Sources: [Jenevelle v4 design principles](../../../DESIGN-PRINCIPLES.md) and [Selûne brand implementation guide](../../../../../../selune/docs/brand/DESIGN-LANGUAGE-GUIDE.md).
