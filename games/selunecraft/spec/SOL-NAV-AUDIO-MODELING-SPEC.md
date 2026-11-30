# SelûneCraft navigation, soundtrack and SFX release specification

v0.2.1 restores input control, stable music and audible interaction sounds on visible Chromium. v0.3.0 closes the corresponding model-to-code obligations. Prove the game decisions in MoonBit and Quint. Measure compositor delivery, frame pacing and audio output on the live host.

## 1. Post-mortem

Both v0.2.0 and draft 1 treated good outcomes inside a model as stronger evidence than the model's premises warranted. v0.2.0 assumed browser and OS success at the transition itself. Draft 1 separated some browser outcomes but left the active music transport, cue pipeline, scheduler and proof call graph outside its scope. The second audit traced those omitted paths to the running game. [Unified audit](../audit/nav-audio-10/UNIFIED-SYNTHESIS.md) · [Formal verification gaps](../audit/nav-audio-10/09-formal-models-verification-gaps.md#L105)

| Confirmed finding and boundary | Why v0.2.0 passed | Why draft 1 missed it |
|---|---|---|
| **Shadow arithmetic.** The audit traced 10 of 11 functions in `camera_prove.mbt` and `audio_prove.mbt` to unused production paths, including all six audio functions. The audio package did not import the proof package. Runtime `lufs_to_trim_gain` at `mixer.mbt:270` used the reversed sign. A post-compressor `MASTER_BOOST=1.35` drove measured peaks into clipping and pumping into the PipeWire LV2 path. Audit assets included eight cues above 0 dBTP. | Proof results applied to isolated arithmetic and had no deployed caller or code pin. They did not specify the sign or signal path. | Pinned proposed camera and autoplay handlers but did not require the shipped code to call the proved arithmetic. Omitted SFX gain, graph order and PCM. [Audit](../audit/nav-audio-10/09-formal-models-verification-gaps.md) · [PipeWire analysis](../audit/nav-audio-10/06-chromium-webaudio-pipewire.md) |
| **Before Chromium.** Hyprland/libinput disable-while-typing suppressed touchpad motion when W was held. The audit counted 10,376 DWT timeouts before disabling it and zero afterward. PixArt `093A:4F02` could still reject palm/thumb input. The running Chromium 153 binary was deleted and older than the installed Chromium 158 package. | The orphan `movement_and_look.qnt` enabled deltas whenever playing without a modal. Synthetic DOM input bypassed suppression. | Modeled suppression and a hint but missed device quirks and live binary identity as gates. A global Hyprland setting is insufficient evidence about a physical device. [Input audit](../audit/nav-audio-10/01-os-hyprland-wayland-input.md#L8) |
| **Zombie Pointer Lock.** Native Wayland's `LIFETIME_ONESHOT` constraint can die after a focus steal or ANR dialog. Chromium can stop relative motion without clearing Blink's `pointerLockElement`. The cursor can escape even while the DOM reports canvas lock. A click then mines instead of restoring control. | Entry granted lock and invented `hoverLookActive`. Even the lock-drop branch assumed a reported drop. | Tracked the DOM result as effective lock. It had no split between compositor and DOM ownership, degraded session or one-action escape. [Wayland audit](../audit/nav-audio-10/01-os-hyprland-wayland-input.md#L13) |
| **Raw requests and warp.** Raw `unadjustedMovement` failed on every sampled Linux attempt. Immediate retry in a promise catch spent another slot of Blink's 10 requests per 2 s limiter and could run without activation. Escape starts a distinct 1250 ms cooldown. Up to 16 post-lock zero deltas consumed the first-sample guard. Later jumps produced up to 51.6° yaw and 40.8° pitch snaps. The 80 ms/180 px gate could discard coalesced valid motion. Runtime bypassed `step_look`, had unbounded target yaw and lacked complete NaN protection. | Atomic lock/turn actions omitted capability memory, rate and cooldown limits, zero packets and accepted-sample order. Clamps were proved on the shadow path. | Used the wrong lock adapter baseline and retained a first-sample abstraction that treated zero as eligible. Lacked a capability latch and bounded real call count. [Live repro](../audit/nav-audio-10/08-live-chromium-repro-traces.md) · [Camera blueprint](../audit/nav-audio-10/10-root-fix-architecture.md#L53) |
| **Focus and frame stalls.** Missing `focusout` left `focused_settings_input` sticky. `SyncWorldSlots` could steal Inventory focus. Ctrl suppressed X/O/E and risked browser Ctrl+W. Drag lacked capture and button reconciliation. Toast/HUD hit testing and a reappearing central audio prompt caught clicks. Parent Escape could replace the live iframe with `about:blank` without saving. The 15 s autosave ran 4–5 full hashes of roughly 602k voxels plus diff, SHA and VDOM work. The report measured 53–78 ms freezes. Per-frame bearing CSS writes preceded canvas size reads, hotbar parsed about 3.7 KB at 10 Hz before its dirty guard, and opaque `discard` disabled Early-Z across 49 chunks. | The model advanced logical frames without host costs or competing input owners. | Added focus epochs but omitted concrete teardown, reactive refocus, dirty-work accounting and render phases. Its tests could prove a fresh ideal frame while the real thread was blocked. [Synthesis](../audit/nav-audio-10/UNIFIED-SYNTHESIS.md#L19) |
| **Physics and combat latches.** Water exit stalled at about y=14.95–15.05 below h=14/15 banks. `combat_press_locked` leaked across mouseup and respawn. Unlocked left-click could neither attack nor mine. | The movement model combined turning with successful displacement and had no wet bank collision or discrete combat press lifetime. | Tested pointer/focus recovery without testing that unlocked actions or the next lifecycle epoch could interact. [Synthesis](../audit/nav-audio-10/UNIFIED-SYNTHESIS.md#L23) |
| **Autoplay and false signal.** Context resume is independent of deck play. Passive frame/tab entry lacks guaranteed activation. Manifest latency outlives the initiating gesture. Deck `NotAllowedError` can occur with running SFX. Status based on `currentTime` and shared RMS can falsely report soundtrack. | A gesture granted both gates and set `audible=true`. | Split the gates but described a routed stream as primary. At the audited revision the ordinary path takes `useWebAudioBuffer`; the routed deck watchdog at `audio.js:869` cannot see buffer failures. A second Enable Music during the legacy fallback latched direct single-deck mode and could hard-cut or lose activation on a later switch. [Verification gaps](../audit/nav-audio-10/09-formal-models-verification-gaps.md#L125) · [Current path selector](../web/audio.js#L753) |
| **False caves, biome churn and asset pressure.** `y<18` classified 52.2% of sunlit Starlight Canyon as cave and biased the music and cave gain. Sharp fBm thresholds and a broad night-edge priority band amplified oscillation. `last_switch_at_ms` was write-only. 3.0/1.2 s hysteresis was shorter than 4.0/2.4 s crossfades. `!has_switched` bypassed dwell. A pending decode could reissue PlayOstTrack about every 100 ms and replace the fade. LRU=2 thrashed across zones. Full OST `decodeAudioData` consumed 77–82 MiB resident PCM per track, with roughly 400 ms typical decode and 340–609 ms measured range. | `sanctuary_and_ost.qnt` modeled valid track ID and pending dwell without coordinates, true sky light, post-switch dwell, in-flight commands or transport costs. | Explicitly deferred adaptive hysteresis to that model and retained full-buffer fallback. It lacked a real transition identity and memory budget. [OST audit](../audit/nav-audio-10/04-biome-ost-churn-analysis.md) · [OST reducer](../src/audio_kernel/ost_state.mbt#L628) |
| **Silent SFX.** Footsteps triggered but measured about −21 dB below OST. One-block step-downs reset stride, dirt could land as stone, and the sampled prior horizontal displacement was zero. Air swings emitted zero events. `combat_swing`, `combat_glance` and `stalker_telegraph` lacked registry coverage. Mining had no stage-0 impact, hid up to 4 s of Marble contact, ratcheted across target changes and was 9–15 dB below music. The drain discarded events while the context was suspended or direct OST was in use. | No cue liveness, registry or signal properties. | Treated SFX as background energy to exclude from the OST meter. It never asked whether a game action produced a playable cue or a visible reason for silence. [SFX audit](../audit/nav-audio-10/05-sfx-footsteps-attack-mining.md) |
| **Spatial and device mismatch.** `playBreak` and `consumeEvents` ran before `updateListener`: origin-to-spawn attenuation measured −23.6 dB. Invalid numbers could become guessed origin positions. A permanent stereo shrine HRTF convolver and frequent parameter writes added overhead and zipper clicks. 44.1 kHz assets fed a 48 kHz graph. Routed media could zero-fill 128-sample blocks. The host recorded 1024↔2048 quantum churn, over 110 SoundWire follower resyncs and eight broken-pipe dropouts. | A string saying “HRTF” and a running context counted as output checks. Headless null sink omitted the PipeWire graph and long walks. | Added browser probes but omitted listener order, real panner values, graph gain and simultaneous PCM, xrun and GPU pacing evidence. The app cannot set the host quantum or prove a speaker emitted sound. [Audio host audit](../audit/nav-audio-10/06-chromium-webaudio-pipewire.md) · [Harness design](../audit/nav-audio-10/12-real-testing-environment-design.md) |

Retain the sanctuary and spawn obligations. Supersede their OST hysteresis claims with the new director. The legacy model, synthetic motion and old routed watchdog remain regression fixtures only. An audited fixture and the current candidate use separate build, model and artifact identities.

## 2. Final EARS requirements

Use foreground monotonic time. Initial limits are lock response **1 s**, stall hint **1.5 s**, total manifest load **12 s**, ready-route start **3 s**, and bounded fallback **5 s**. Tag attempts, ownership epochs and deadline timers. Read the versioned constants from production for conformance traces. Preserve an explicit recovery state when browser or hardware premises fail.

### Navigation

| ID | Requirement | Acceptance |
|---|---|---|
| SC2-NAV-001 | While movement owns input, SelûneCraft shall apply each accepted delivered look delta before the next physics step. | Trusted W plus motion in a clear fixture. Check target and current yaw passed to physics on the same frame. Test locked and unlocked W plus full 360° look. |
| SC2-NAV-002 | When the browser denies or times out pointer lock, SelûneCraft shall expose a supported look path. | Confirm denied, missing API, raw unsupported and timeout outcomes. Standard lock requires current authorization. Drag and keyboard remain available. |
| SC2-NAV-003 | When lock drops, SelûneCraft shall clear lock-specific input and invalidate the previous attempt. | Drop lock during movement and mining. Reject late callbacks. Demonstrate a fresh drag or keyboard movement. |
| SC2-NAV-004 | While unlocked, SelûneCraft shall accept pointer look only for a game-initiated drag. | Passive standalone and iframe entry. Idle pointer has zero yaw change. Capture the pointer, handle lost capture/cancel and reconcile `buttons`. Complete successive drags with W held. |
| SC2-NAV-005 | While gameplay owns focus, SelûneCraft shall support held I/J/K/L look with held movement independently of the pointer. | Suppress touchpad motion. Demonstrate full yaw wrap, bounded pitch and prompt key release. |
| SC2-NAV-006 | When a qualifying input stall lasts 1.5 s, SelûneCraft shall show keyboard look and possible host suppression guidance. | Arm during a recent engaged look episode. Distinguish ordinary idle from suspected suppression. Clear on fresh eligible motion or ownership reset. |
| SC2-NAV-007 | When gameplay loses input ownership, SelûneCraft shall clear held keys, drag, mining and unapplied look from the old epoch. | Exercise modal, blur, editable focus, hidden page, pause, iframe loss and respawn. Discard late events. Require a fresh press. |
| SC2-NAV-008 | When Day/Night, mute or another HUD action runs, SelûneCraft shall preserve the active input owner's routing. | Repeat toggles once. Pointer action returns focus when appropriate. Keyboard Space has one consumer. Keep modal focus, Ctrl+X/O/E gameplay paths and double-tap W sprint separate from browser shortcuts. |
| SC2-NAV-009 | When the camera accepts a sample, SelûneCraft shall publish finite, bounded angles and preserve valid input through a sky or audio toggle. | Check finite inputs, wrap, inversion, pitch ±1.54 rad and per-sample clamp ±450 px. Compare accepted normal motion through the deployed camera path. |
| SC2-NAV-010 | When lock becomes suspect despite DOM ownership, SelûneCraft shall offer one-action recovery to a usable look path. | Reproduce a Wayland focus blip and inject DOM-owned/no-relative-motion state. Clear the stale effective lock and request release. One recovery click or documented hotkey enters usable drag/keyboard or reacquires with consent. The recovery input never mines. |
| SC2-NAV-011 | When requesting pointer lock, SelûneCraft shall honor the raw-capability latch and Escape cooldown. | Raw `NotSupportedError` latches standard mode for that browser session. Allow one pending request. Keep actual calls below 10 per rolling 2 s. Block requests for 1250 ms after an Escape unlock. Programmatic release uses its own state. |
| SC2-NAV-012 | When a zero or invalid sample arrives during first-lock grace, SelûneCraft shall retain the first-nonzero guard. | Feed 16 zero packets, a first nonzero packet, a warp, finite coalesced motion and NaN/Infinity. Consume at most one first valid nonzero guard in grace. After grace, admit normal input. Drop impossible warps and clamp other eligible finite samples. |
| SC2-NAV-013 | While playing, SelûneCraft shall bound save and UI work and preserve movement and interaction across lifecycle transitions. | Save/DOM owned work ≤8 ms per frame. Autosave dirty chunks only. Test `focusout`, slot refresh without modal refocus, click-through HUD, iframe exit with save, unlocked attack/mining, `combat_press_locked` clearing and water exit over both bank heights. |

### Autoplay and audio recovery

| ID | Requirement | Acceptance |
|---|---|---|
| SC2-AUD-001 | When the game enters passively, SelûneCraft shall expose activation without assuming either browser audio gate opened. | Fresh standalone and embedded `?autostart=1`. Prove blocked negative control, child-document activation, correct status and passive save protection. |
| SC2-AUD-002 | When trusted activation reaches a ready music path, SelûneCraft shall attempt each applicable gate during that event. | Call `resume()` and `play()` independently before an await. Log activation at each call. Test both orderings and one-sided denial. Direct OST can run with suspended SFX. |
| SC2-AUD-003 | When activation precedes manifest readiness, SelûneCraft shall keep the current music intent and expose the next usable action. | Preload at boot. Delay the manifest beyond activation, then fail it with 404 in a second test. Independent album metadata never gates playable assets. |
| SC2-AUD-004 | When the player activates Enable Music, SelûneCraft shall run `forceEnableMusic` on the selected attempt. | Reach the control with mouse and keyboard in HUD, Pause and Settings. Retry even with running SFX. An intentional mute or zero-volume slider stays in effect until changed by the player. |
| SC2-AUD-005 | When a promise or callback finishes, SelûneCraft shall apply it only to its current attempt and route. | Resolve old A after B, close context mid-start, and interrupt playback. Verify cleanup and one owner for each source. |
| SC2-AUD-006 | When an active path stalls or an observable route produces qualified zero OST signal, SelûneCraft shall attempt bounded recovery. | In the routed regression fixture, inject zero OST RMS with advancing time and positive SFX. In P0, inject media stall or rejection and retry a fresh unrouted deck. P1 can use its own PCM evidence. No full-track buffer decode in production. |
| SC2-AUD-007 | While enabled music lacks verified output, SelûneCraft shall display its actual transport state and a reachable action. | Context running alone, unrelated RMS and advancing direct transport cannot clear recovery as verified output. A direct deck reports `DirectUnverified` unless a qualified observation exists. Use compact status outside the aim area. |
| SC2-AUD-008 | When an active audio phase reaches its deadline, SelûneCraft shall advance to the next valid phase or expose recovery. | Run foreground deadline tests including no response. A healthy route with non-silent content must meet its success witness. Permission denial may end in retry. |
| SC2-AUD-009 | When a new OST intent arrives, SelûneCraft shall preserve the outgoing playable source through preparation and bound live sources. | Switch A→B→A, repeat enable, change sky and test late completion. At most two voices during one intentional crossfade. Cleanup on every exit. |

### OST director and transport

| ID | Requirement | Acceptance |
|---|---|---|
| SC2-OST-001 | When classifying cave context, SelûneCraft shall use actual overhead `skyLight` from the current world cell. | Traverse sunlit seed-42 Starlight Canyon below y=18, then a verified roofed cave. Open terrain uses its surface OST and ambience. Missing light data cannot select cave. |
| SC2-OST-002 | While crossing biome thresholds, SelûneCraft shall hold the prior effective OST biome within a ±0.045 climate deadband. | Probe both directions at the temperature and moisture edges. Oscillate over the seam for six seconds. No spurious switch. Terrain biome generation stays consistent. |
| SC2-OST-003 | When committing an adaptive switch, SelûneCraft shall require at least 20 s standard or 8 s urgent post-switch dwell. | Guard with the last committed start time and elapsed 4.0 s crossfade. Prove both dwell bounds exceed fade. Apply to the first adaptive replacement after the initial track starts. |
| SC2-OST-004 | While evaluating an adaptive candidate, SelûneCraft shall require at least six seconds of continuous confirmation and cap churn. | Reset confirmation on changed candidate or urgency. At most three adaptive switches and two non-urgent biome switches in any rolling 60 s. Manual track selection is counted separately. |
| SC2-OST-005 | When an OST transition is pending, SelûneCraft shall issue at most one prepare/start command for that attempt. | Emulate 100 ms ticks during network delay. Verify no duplicate play, gain ramp clobber, stale mark-started or cut to legacy bed. Keep the current deck until replacement is ready or the attempt expires. |
| SC2-OST-006 | While playing long OST tracks, SelûneCraft shall stream 48 kHz audio through two unrouted decks with 4.0 s equal-power fades in P0. | Assert no music `MediaElementAudioSourceNode`, no full-track `decodeAudioData`, no OST PCM LRU and zero unexpected PCM gaps. P1 may use a Worker WebCodecs decoder and same-origin AudioWorklet ring only after passing the same gates. |
| SC2-OST-007 | When the player invokes Enable Music, SelûneCraft shall retry the selected track without changing playback mode. | Repeat while a legacy bed plays. No hidden direct-mode latch. A blocked alternate deck leaves current music where possible and shows Retry Music. Manual album controls keep explicit intent. |

### SFX, gain and spatial ordering

| ID | Requirement | Acceptance |
|---|---|---|
| SC2-SFX-001 | While eligible grounded or swimming travel accumulates 1.65 horizontal blocks, SelûneCraft shall emit the material-matched footstep. | Walk grass, dirt, sand, stone and water fixtures. Test a four-frame air grace on step-downs and a longer airborne reset. Check landing material, prior-frame distance, head-bob and audible gain evidence. |
| SC2-SFX-002 | When combat or a stalker telegraph occurs, SelûneCraft shall emit the corresponding registered cue. | Air/sword swing uses `combat_swing`, glance `combat_glance`, hit `hurt_impact`, and telegraph `stalker_telegraph`. Test locked and unlocked presses, a vulnerable mob and invulnerability. Match one event and PCM onset per logical trigger. |
| SC2-SFX-003 | When mining begins, progresses or breaks a block, SelûneCraft shall emit the appropriate contact, stage or break cue. | Contact at stage 0 within one eligible frame. Test stage 1–3, short tap, target-change reset and stone/wood/crystal break. Exercise unlocked capture and held mining without drag. |
| SC2-SFX-004 | When an engine cue reaches the audio host, SelûneCraft shall resolve it through the closed registry and account for its disposition. | Manifest, fallback registry, assets and every emitter agree. Healthy run has zero unregistered, failed or fallback cues. Inject decode failure and require the registered fallback. During unlock or direct OST, emit, queue or explicitly expire each event. No silent drops. |
| SC2-SFX-005 | While building the audio mix, SelûneCraft shall normalize using reference LUFS minus measured LUFS and cap pre-limiter master gain at 1.0. | Quiet tracks get nonnegative trim before caps. Loud cues get nonpositive trim. Use measured 48 kHz assets, a −1.5 dB threshold and 12:1 final limiter configuration. Remove post-compressor boosts. Measure zero clipping at the isolated and mixed outputs. |
| SC2-SFX-006 | Before emitting spatial cues, SelûneCraft shall publish a valid current-frame listener pose and route player-origin cues non-spatially. | Assert listener writes precede all spatial producers at world start, respawn and teleport. Use finite positions and unit, non-collinear orientation. Degrade invalid positions to non-spatial. Inspect actual `equalpower` panners and remove permanent stereo HRTF. |
| SC2-SFX-007 | When footsteps, mining or combat sound over music, SelûneCraft shall apply subtle event-driven music ducking and meet the transient crest target. | Apply −2.5 to −3.5 dB ducking without per-frame graph rewrites. Require ≥+3 dB mixed transient crest on the calibrated tracks. Verify independent SFX-ready/resume state during direct OST. |

## 3. Production contracts

### Input ownership and frame work

Use one controller for effective input ownership. A browser lock event can confirm a current attempt. A focus/visibility interruption or a qualifying motion stall can demote it to Suspect even if the DOM still reports lock. Promote Suspect only through fresh confirmation for a fresh attempt. Begin exit before waiting for the player's recovery gesture when possible. One recovery gesture initiates standard reacquisition if release and activation permit it. Otherwise it activates a usable unlocked path immediately and leaves normal lock available on a later explicit gesture. A stationary pointer alone is not evidence of failure. Distinguish an Escape release, a programmatic exit and an unexplained compositor loss. A short 220 ms Escape routing guard prevents the unlock key from also pausing or closing the parent stage. The 1250 ms browser reacquisition cooldown starts on an observed Escape release. Independently enforce one in-flight request and at most nine actual API calls per rolling 2 s. Use standard mode on the known affected Linux browser. Latch raw unsupported after the first definitive error. A retry requires valid activation at the actual call, even in a promise continuation.

Consume coalesced pointer samples in arrival order when exposed. Otherwise use the delivered event once. Ignore zeros and invalid samples before the first-sample rule. Within the proposed 180 ms grace, drop at most the first finite nonzero sample and apply the grace cap of 120 px to other eligible motion. Reject a per-axis magnitude over 600 px before any angle effect, including after grace. Outside grace, clamp eligible samples to ±450 px. Expire the first-sample guard even when no motion arrived. Calibrate these proposed thresholds on touchpad and high-polling mouse traces. Normalize yaw and clamp pitch without introducing smoothing or a second frame of delay. On capture cancel, button mismatch, lock loss or old input epoch, clear capture and press state.

Route text editing, active dialogs, settings and gameplay through the same ownership decision. On `focusout`, recheck the active element after focus settles. Clear cached input focus for range/checkbox controls and when returning to gameplay. Do not steal focus from Inventory on world-slot refresh. Use a distinct lock/recovery gesture or affordance so unlocked primary tap and hold can attack or mine. A drag cannot also attack. Release the combat latch on up, lost capture, blur, cancellation, lock loss and respawn. Use the real terrain material when landing. Where a bank at h=14 or 15 has a clear, legal exit, a continuous swim/jump command can move the hull above it. Keep obstruction and collision checks.

Separate player and clock metadata dirty flags from voxel dirtiness. Autosave only dirty chunks and changed metadata. Snapshot the dirty generation and retain edits made while its write is in flight. Limit the combined owned save and DOM work to 8 ms in a foreground frame. Move full hashes and save-wide serialization out of periodic rAF work. Use a bounded resumable producer or worker. Publish one committed revision and keep the last readable one on abort. Dirty chunk meshing has its own measured slice. Use at most 2 chunks/2.5 ms in interaction callbacks. Begin with up to 6 chunks/6 ms at startup and 3 chunks/3.5 ms during established play. Split work further when one chunk exceeds budget. Bulk streams remain test-only or offline operations. Use cached resize dimensions, dirty-only DOM writes, and a hotbar signature before serialization/parsing. Separate the opaque shader from cutout discard. Make decorative toast/HUD regions click-through while preserving real controls. The launcher waits for a validated save/exit response before discarding the live iframe. A failure leaves play or an explicit retry/discard decision in place.

### Music and SFX

Sample `World::get_sky_light` at the current eye cell with a valid overhead observation. Classify cave when the configured low-light threshold is met and overhead cover is confirmed. Use `skyLight <= 4` as the initial threshold. Never infer cover from elevation. Use raw climate at the actual X/Z and a separate effective OST biome. Keep the last classification at the inclusive deadband edges. Only change after crossing the relevant entry or exit boundary by more than 0.045. Preserve terrain classification. Gate urgent tension with the actual supported threat/context predicate rather than treating every near-edge sample as a threat. Keep an initial seed selection distinct from an adaptive replacement. Every adaptive replacement requires dwell, confirmation, cap and no active fade. Manual selection can bypass adaptive dwell but cannot add a third voice. A single-flight attempt owns its prepare, start, commit and teardown. Do not update `last_switch_at_ms` until a start is accepted as committed.

In P0, prebuffer a standby 48 kHz deck to a playable state. Start it under policy while the existing deck continues. Fade over 4.0 s with complementary cosine/sine amplitudes. Pause and release the outgoing deck after the fade. Clamp the per-deck gain and reserve headroom for correlated overlap. Output time, `canplay` and resolved `play()` are transport evidence. A direct deck cannot expose its actual output level to the page through the prohibited routing node. Keep its compact unverified status and retry available. The runtime must never claim measured music from a shared music, master or SFX sample. For an observable legacy fixture or P1 route, allow 500 ms startup grace then require three eligible 500 ms observations. Use OST-specific RMS >0.0005 as the initial positive threshold and calibrate it on a non-silent fixture. A silent route uses only its supported alternate transport or returns a user activation affordance. The F5 routed fixture has no production entry point. Its bounded short test buffer is not a full-track decoder fallback. For P1, use a Worker and static same-origin AudioWorklet module, a bounded PCM ring, backpressure, and underrun/restart telemetry. Keep P0 available wherever the P1 APIs or isolation policy fail.

Use two independent readiness states for OST transport and Web Audio SFX. Preserve a bounded sequenced SFX queue while the context resumes. Prefer replay of still-timely effects after activation. Report stale or overflowed effects explicitly and never play a burst of old combat cues. Mark ready only when the context and the selected registered route can execute. All engine producers use one cue registry with a deliberate fallback for every cue category. Cap short-SFX decode concurrency at two and defer legacy music beds. Register `combat_swing`, `combat_glance`, `stalker_telegraph` and all current emitted IDs. Update the verified asset manifest, fallback registry, hashes, measured LUFS and true peak together. Require zero silent drops, unknown IDs or unexpected fallback in the healthy fixture. Track decoded and procedural paths separately under fault injection.

Synchronize the listener after physics and before all eligible spatial effects. Initialize it before the first spawn cue. Publish finite, bounded world coordinates and unit forward/up directions with a non-collinear pair. On invalid source or listener pose, produce a non-spatial SFX plan and count the reason. Use live node metadata for model, pose, rolloff and distances. Require `0 < refDistance < maxDistance` and nonnegative rolloff. Player feet, own sword, own mining and other player-origin cues are non-spatial. Use equal-power panning for remote cues. Replace permanent stereo HRTF and high-rate redundant parameter writes with a bounded ambient route and event-driven gain ramps. Restore head-bob from the real prior horizontal displacement.

Use reference-minus-measured LUFS for trim. Apply an explicit calibrated pre-bus cue gain floor of 0.35 for healthy eligible footsteps, combat and mining where that calibration fits the peak budget. Do not silently exceed the peak budget to meet a floor. Calibrate or reject the asset mix. Cap master gain before the final Web Audio limiter. Configure −1.5 dB threshold and 12:1 ratio. A compressor setting alone cannot prove a true-peak ceiling. Direct OST bypasses this graph. Reserve aggregate peak headroom across the direct decks and the Web Audio mix, with no gain boost downstream. Measure reconstructed true peak and clipping in isolated and mixed output. Duck OST by 2.5–3.5 dB on eligible transients with bounded attack/release and no stacked attenuation. Correlate the measured mixed crest to its actual cue. Use `latencyHint: "balanced"` as the candidate host setting and verify the active graph at both quanta. WirePlumber `api.alsa.headroom=1024` and `disable-batch=true` are owner-controlled mitigations to test on muninn if needed. The game must not change host policy. [Root-fix blueprint](../audit/nav-audio-10/10-root-fix-architecture.md) · [Host audio analysis](../audit/nav-audio-10/06-chromium-webaudio-pipewire.md)

## 4. Tier 1. Four Quint machines and mandatory mutants

Use separate environment and application actions. `step` interleaves these with clock ticks. Supply a bounded queue, timestamp and epoch domain and explicit saturation or rejection. Initialize all grants, flags, attempts, pending work and counters to their inactive or empty values. The schemas use tagged union names as enums and measure time in integer milliseconds. Use milli-radians for modeled angles and milli-units for climate, gain and signal quantities. Browser floats are checked in adapter traces with the pinned conversion and tolerance.

```text
NavState = {
  entry: Title|PassiveTab|PassiveFrame|Active, visible: Bool, windowFocus: Bool,
  inputOwner: Canvas|Modal|Editable|Hud|None, settingsFocus: Option[ControlId],
  modal: None|Menu|Inventory|Death, inputEpoch: Int, frameId: Int, nowMs: Int,
  moveKeys: Set[W|A|S|D|Up|Down|Left|Right|Shift|Ctrl|Space|C],
  lookKeys: Set[I|J|K|L], press: None|Drag|Mine|Attack, pressEpoch: Int,
  captured: Bool, buttons: Int, dragTravelPx: Int,
  domLocked: Bool, compositorRelative: Deliver|Suppressed|Dead,
  lock: None|RawPending|StdPending|Confirmed|Suspect|Releasing,
  raw: Unknown|Supported|Unsupported, lockId: Int, lockDueMs: Int,
  calls2s: List[Int], release: None|Escape|Programmatic|Unexpected,
  escapeUntilMs: Int, lastEligibleLookMs: Int, stallHint: Bool,
  firstNonzero: Bool, graceUntilMs: Int,
  samples: List[{id:Int, epoch:Int, source:Locked|Drag, dx:Int, dy:Int, finite:Bool}],
  usedSamples: Set[Int], yaw: Int, unwrappedYaw: Int, pitch: Int,
  targetYaw: Int, targetPitch: Int, physicsYaw: Int, physicsPitch: Int,
  worldRev: Int, dirtyRev: Map[ChunkId, Int], snapshotDirtyRev: Map[ChunkId, Int],
  metadataRev: Int, snapshotMetaRev: Int,
  savePhase: Idle|Snapshot|Preparing|Commit|Failed, savedRev: Int,
  iframeExit: None|Requested|Saved|UserDiscard|Failed|Closed,
  ownedWorkUs: Int, meshWorkUs: Int, frameReadPhase: Bool, hotbarDirty: Bool,
  toggleCount: Int, uiConsumers: Int, gameConsumers: Int, combatLatch: Bool,
  water: Dry|Swimming|Exiting, bankHeight: Int, clearance: Bool,
  playerYmm: Int, exitRequested: Bool, frameCostWitness: Int
}

AudioState = {
  surface: Standalone|Iframe, passive: Bool, documentEpoch: Int, foreground: Bool,
  wantsMusic: Bool, muted: Bool, gainNonzero: Bool, selected: TrackId,
  activationId: Int, activationUntil: Int, trusted: Bool,
  context: None|Suspended|Resuming|Running|Interrupted|Closed,
  deck: Empty|Loading|Pending|Playing|Waiting|Blocked|Failed,
  manifest: Idle|Pending|Ready|Error, albumInfo: Idle|Pending|Ready|Error,
  attempt: Int, contextId: Int, fetchId: Int, callbackId: Int,
  nowMs: Int, readyDueMs: Int, probeDueMs: Int, recoveryDueMs: Int,
  route: None|DirectDeck|Worklet|RoutedFixture|ShortBufferFixture,
  requestedResume: Bool, requestedPlay: Bool, timeAdvanced: Bool,
  expectedEnergy: Bool, signal: Unknown|Zero|Positive, zeroWindows: Int,
  verifiedAttempt: Option[Int], recoveryTried: Bool, liveVoices: Int,
  status: Off|Mute|NeedsGesture|Loading|Probing|DirectUnverified|Verified|Retry,
  enableReachable: Bool, prompt: Bool, lastAction: ActionTag
}

OstState = {
  nowMs: Int, mode: Adaptive|Album, x: Int, y: Int, z: Int,
  skyLight: Option[Int], overhead: Open|Covered|Unknown, cave: Bool,
  tempMilli: Int, moistureMilli: Int, effectiveBiome: Meadow|Pines|Canyon,
  urgent: Bool, candidate: Option[{track:TrackId, urgent:Bool, sinceMs:Int}],
  desired: TrackId, active: Option[TrackId], lastCommittedMs: Option[Int],
  switches60s: List[{ms:Int, kind:Urgent|Standard|Biome}],
  attempt: Int, stage: Idle|Preparing|PlayRequested|Fading|Failed,
  prepared: Option[TrackId], fadeEndMs: Int, deadlineMs: Int,
  deckA: Empty|Ready|Playing|Retired, deckB: Empty|Ready|Playing|Retired,
  route: UnroutedDeck|WorkerWorklet, rateHz: Int, ringFrames: Int, ringCap: Int,
  outstandingDecode: Int, fullTrackDecodeCalls: Int, routedNodeCount: Int,
  issuedStartIds: Set[Int], committedIds: Set[Int], retryVisible: Bool,
  lastManual: Bool, lastAction: ActionTag
}

SfxState = {
  epoch: Int, frame: Int, nowMs: Int, inputPressId: Int,
  context: Suspended|Running|Interrupted|Closed, directOst: Bool, muted: Bool,
  ready: Bool, resumeVisible: Bool, elapsedDistanceMm: Int, strideMm: Int,
  airFrames: Int, locomotion: Grounded|Swimming|Airborne|Flying,
  material: Grass|Dirt|Stone|Sand|Wood|Crystal|Water,
  combat: None|Swing|Hit|Glance|Telegraph,
  mineTarget: Option[BlockId], mineStage: Int, contactSent: Bool,
  registry: Set[CueId], playable: Set[CueId], fallback: Set[CueId],
  queue: List[{id:Int, cue:CueId, epoch:Int, expiresMs:Int, spatial:Bool}],
  decisions: List[{id:Int, result:Played|Queued|Fallback|Expired|Suppressed|Rejected}],
  terminalIds: Set[Int],
  listenerFrame: Int, listenerEpoch: Int, listenerFinite: Bool,
  sourceFinite: Bool, sourceInBounds: Bool, orientationValid: Bool,
  refDistanceMm: Int, maxDistanceMm: Int, rolloffMilli: Int,
  spatial: Bool, playerOrigin: Bool, panner: None|EqualPower,
  refLufsMilli: Int, measuredLufsMilli: Int, trimDbMilli: Int,
  masterMilli: Int, limiterThresholdMilliDb: Int, limiterRatio: Int,
  plannedPeakMilli: Int, postLimiterBoostMilli: Int, duckDbMilli: Int,
  observedPcm: Absent|Zero|Positive, lastAction: ActionTag
}
```

`navigation_and_input.qnt` permits a compositor to suppress a physical movement attempt or to stop delivery without changing the DOM lock bit. Model direct entry, stale grant, raw error, zero burst, ANR focus loss, drag cancel, blocked banks, save abort, reentrant slot refresh and iframe exit. A save completion can race a new edit. Frame costs are observed finite inputs. The proof covers admission of work against declared costs. The host must measure actual costs.

`audio_autoplay_liveness.qnt` separates gesture, activation expiry, manifest and album outcomes, context resolution, deck resolution, media advance and output sampling. Allow silence with advancing time. A trusted in-document action supplies activation. Expiration and denial remain possible after any await. The production P0 branch uses direct decks. The routed zero-signal branch exists to check the old failure and the adapter's general observation contract.

`ost_antichurn_and_transport.qnt` consumes an authored climate/position trace and delayed media outcomes. Include a low open-air cell, roofed cell, oscillating climate, changed urgency, replacement while an attempt is pending, and continuous 100 ms ticks. Separate initial seed start from the first adaptive replacement. Test all cutoffs including equality. A valid browser stop divides transport continuity from desired-state continuity.

`sfx_gain_and_liveness.qnt` separates game triggers, emission, registry lookup, queue, context/decode outcomes, listener publication and effect execution. A sample with invalid spatial coordinates follows a valid non-spatial disposition. Output power is an observation. Derive emission from runtime data. Never set actual signal as a side effect of emitting a cue.

Model bounded deadline counters with foreground scheduling. Retain witness paths for both success and explicit recovery. For successful audio liveness assume a supported route, non-silent fixture, valid activation where required and scheduled foreground ticks. For successful motion assume a delivered eligible event. Verify safety for the represented adverse outcomes even when those premises fail. Record each premise, a reachable satisfying witness and the appropriate premise-drop counterexample. Replay deterministic prefixes as well as sampled interleavings. Use bounded simulation for exploration and an audited inductive proof for an unbounded model claim.

| Invariant | EARS | Predicate and positive witness | Mandatory violating mutant |
|---|---|---|---|
| `inv_nav_frame` | NAV-001 | Physics uses the camera published from this frame's accepted samples. Witness W plus motion changes heading before step. | `nav_lagged_frame` |
| `inv_nav_lock` | NAV-002–003 | Only a current browser-confirmed request enables lock input. Witness raw denial, drop and usable fallback. | `nav_assume_lock` |
| `inv_nav_drag` | NAV-004 | Unlocked look requires current capture, button and game drag. Witness passive entry, idle no-look and captured turn. | `nav_phantom_hover` |
| `inv_nav_keyboard` | NAV-005 | Held look axes operate without pointer delivery. Witness W+J during OS suppression. | `nav_keyboard_needs_pointer` |
| `inv_nav_stall` | NAV-006 | Qualifying stall meets hint deadline and fresh motion resets it. Witness suppression then recovery. | `nav_stall_no_hint` |
| `inv_nav_focus` | NAV-007–008 | Old epoch has no held or pending actions. UI-consumed input never dispatches twice. Witness blur, modal and a fresh press. | `nav_stale_keys` |
| `inv_nav_camera` | NAV-009 | Angles stay finite and bounded after eligible samples. Toggle cannot rearm drop. Witness wrap, pitch bound and repeat. | `nav_unclamped_camera` |
| `inv_nav_zombie` | NAV-010 | Stale DOM ownership after observed interruption cannot authorize a mine or locked delta. Witness recovery gesture restores a usable path. | `nav_dom_equals_effective_lock` |
| `inv_nav_raw_budget` | NAV-011 | Latch definitive failure, enforce call cap and Escape time. Witness one raw error and subsequent standard request outside cooldown. | `nav_unlatched_raw_reacquire` |
| `inv_nav_warp_zero` | NAV-012 | Zeros cannot spend the guard. Rejected warp preserves angles. Witness 16 zeros, first nonzero, then clipped and accepted motion. | `nav_zero_spends_guard` |
| `inv_nav_save_budget` | NAV-013 | Only scoped dirty generation advances. Per-frame admitted save and DOM cost ≤8000 µs. Witness a mid-save edit survives commit. | `nav_autosave_full_hash` |
| `inv_nav_modal_routing` | NAV-013 | Slot refresh preserves modal focus, focusout clears settings, and iframe discard needs save/explicit discard. Witness each transition. | `nav_sticky_focus_or_unsafe_exit` |
| `inv_nav_combat_press` | NAV-013, SFX-002–003 | Accepted tap/hold works unlocked, drag does not attack, and release/respawn clears combat latch. Witness two consecutive presses. | `nav_leaked_combat_latch` |
| `inv_nav_water_exit` | NAV-013 | Legal clear-bank exit progresses above the bank. Obstructed case preserves collision. Witness h=14 and h=15. | `nav_water_exit_ceiling` |
| `inv_nav_render_work` | NAV-013 | Reads precede owned writes and unchanged hotbar does no parse work. Witness budgeted mesh and skipped clean writes. | `nav_reflow_hotbar_churn` |
| `inv_aud_passive` | AUD-001 | Passive boot grants neither gate. Witness embedded and standalone blocked entry. | `aud_passive_grants` |
| `inv_aud_two_gates` | AUD-002 | Separate calls, outcomes and activation. Witness context running with rejected media. | `aud_context_means_play` |
| `inv_aud_intent` | AUD-003 | Delay and 404 preserve intent. Witness late manifest and fresh gesture. | `aud_lost_manifest_intent` |
| `inv_aud_enable` | AUD-004 | Reachable control retries current route and respects mute. Witness Enable Music while SFX runs. | `aud_disable_retry_when_running` |
| `inv_aud_attempt` | AUD-005, AUD-009 | Old attempts cannot promote or create a third voice. Witness late A after accepted B and teardown. | `aud_accept_stale_finish` |
| `inv_aud_watchdog` | AUD-006 | Current qualifying zeros or transport stall drive bounded recovery. Witness silence with unrelated SFX and alternate route. | `aud_no_watchdog` |
| `inv_aud_hud` | AUD-007 | Only qualified current OST evidence yields Verified. Witness direct unverified and measured positive route. | `aud_hide_before_signal` |
| `inv_aud_progress` | AUD-008 | A foreground deadline leads to valid next phase or actionable retry. Witness unanswered start and timeout. | `aud_no_deadline` |
| `inv_ost_cave` | OST-001 | Cave needs valid light ≤4 and cover. Witness low open-air Canyon then roofed cave. | `ost_elevation_is_cave` |
| `inv_ost_biome` | OST-002 | Effective biome holds inside ±45 milli-units at the relevant boundary. Witness seam oscillation then valid crossing. | `ost_sharp_biome_cutoff` |
| `inv_ost_timing` | OST-003–004 | Every adaptive replacement needs ≥20/8 s dwell, ≥6 s confirmation and completed 4 s fade. Witness first and later replacement. | `ost_dead_dwell_or_boot_bypass` |
| `inv_ost_churn` | OST-004 | In each rolling 60 s window adaptive count ≤3 and non-urgent biome count ≤2. Witness limit and expiry. | `ost_unbounded_biome_churn` |
| `inv_ost_singleflight` | OST-005 | One prepare/start per attempt and no stale commit. Witness repeated 100 ms ticks then accepted start. | `ost_reemit_loading_track` |
| `inv_ost_continuity` | OST-005–006 | Old playable deck survives preparation or blocked replacement. At most two during a single fade. Witness declined standby then a successful switch. | `ost_drop_old_before_ready` |
| `inv_ost_transport` | OST-006 | P0 rate 48000, zero routed nodes and full-track decodes. P1 queue stays bounded. Witness a complete two-deck handoff and a ring backpressure trace. | `ost_legacy_decode_lru2` |
| `inv_ost_override` | OST-007 | Enable preserves mode and intent. Blocked direct play exposes retry. Witness repeat on a legacy bed. | `ost_hidden_direct_toggle` |
| `inv_sfx_footstep` | SFX-001 | Eligible travel ≥1650 mm emits material cue. Four short airborne frames preserve stride. Witness stair and dirt landing. | `sfx_silent_steps_or_no_grace` |
| `inv_sfx_combat` | SFX-002 | Swing, hit, glance and telegraph each emit their typed cue. Witness all four. | `sfx_silent_air_swing` |
| `inv_sfx_mining` | SFX-003 | Target begins at contact and advances only once per stage. Witness tap, changed target, stages and break. | `sfx_missing_contact_or_stuck_stage` |
| `inv_sfx_registry` | SFX-004 | Every emitted cue is in both registries with a typed fallback. Witness healthy and decode-failure dispositions. | `sfx_unregistered_glance` |
| `inv_sfx_queue` | SFX-004, 007 | Suspended context and direct OST cannot drop cues or mark SFX ready. Witness queue, fresh resume and expiry. | `sfx_direct_hides_drop` |
| `inv_sfx_listener` | SFX-006 | Current epoch listener precedes each spatial effect. Witness first post-spawn mine with matching pose. | `sfx_stale_listener_order` |
| `inv_sfx_spatial` | SFX-006 | Player-origin and invalid positions stay non-spatial. Valid remote path uses finite pose and equal-power panner. Witness valid and invalid inputs. | `sfx_coerce_nan_to_origin` |
| `inv_sfx_headroom` | SFX-005 | Trim is monotone in reference minus measured LUFS. Master ≤1000 milli and downstream boost =1000. Witness quiet and loud cues plus overlap. | `sfx_inverted_trim_postboost` |
| `inv_sfx_presence` | SFX-007 | Eligible cue plans one bounded duck envelope. Evidence is required for a measured crest claim. Witness overlapping cue and OST. | `sfx_no_duck_or_fake_crest` |

Each listed mutant must fail its specific invariant on a reachable trace. Add subcases for every alternative in a combined row. Examples include both stale and modal-focus mutations, post-limit and sign mutations, and every missing combat cue. A mutation that changes only a ghost label is insufficient. At least one witness must exercise each terminal or recovery transition. Replay failures as ITF traces against the real callback/reducer adapters.

## 5. Tier 2. MARS ledger, runtime contracts and proof binding

Add `source drwatt "spec/nav_audio_requirements.json"` with native UUIDs and canonical statement digests for all 36 EARS rows. Keep existing source pins and sanctuary/spawn rows. Update the obsolete adaptive OST claim through a reviewed requirement delta. Attach bounded exploration and measured release evidence only to the exact source tree. The following ledger blocks are exact additions except for the marked file hashes, which must come from the implemented bytes. Every model target is an initially `status open`, `scope model`, `priority MUST` row. Bind its `THE` to the named invariant, and use each mapped EARS UUID and digest in `covers`.

```text
quint NavigationAndInput:
  file "spec/navigation_and_input.qnt" sha256 "@NAV_QNT_SHA@"
  main navigation_and_input
  version "0.35.0"
  checks inv_nav_frame, inv_nav_lock, inv_nav_drag, inv_nav_keyboard, inv_nav_stall, inv_nav_focus, inv_nav_camera, inv_nav_zombie, inv_nav_raw_budget, inv_nav_warp_zero, inv_nav_save_budget, inv_nav_modal_routing, inv_nav_combat_press, inv_nav_water_exit, inv_nav_render_work
  ir "spec/navigation_and_input.ir.json" sha256 "@NAV_IR_SHA@"
  witness wit_nav_zombie_recovery
  mode simulation
  bounds { max-steps = 120, max-samples = 20000, seed = 7 }
  mutant "nav_lagged_frame" file "spec/mutants/nav_lagged_frame.qnt" sha256 "@NAV_LAGGED_FRAME_SHA@" expect violates inv_nav_frame
  mutant "nav_assume_lock" file "spec/mutants/nav_assume_lock.qnt" sha256 "@NAV_ASSUME_LOCK_SHA@" expect violates inv_nav_lock
  mutant "nav_phantom_hover" file "spec/mutants/nav_phantom_hover.qnt" sha256 "@NAV_PHANTOM_HOVER_SHA@" expect violates inv_nav_drag
  mutant "nav_keyboard_needs_pointer" file "spec/mutants/nav_keyboard_needs_pointer.qnt" sha256 "@NAV_KEYBOARD_NEEDS_POINTER_SHA@" expect violates inv_nav_keyboard
  mutant "nav_stall_no_hint" file "spec/mutants/nav_stall_no_hint.qnt" sha256 "@NAV_STALL_NO_HINT_SHA@" expect violates inv_nav_stall
  mutant "nav_stale_keys" file "spec/mutants/nav_stale_keys.qnt" sha256 "@NAV_STALE_KEYS_SHA@" expect violates inv_nav_focus
  mutant "nav_unclamped_camera" file "spec/mutants/nav_unclamped_camera.qnt" sha256 "@NAV_UNCLAMPED_CAMERA_SHA@" expect violates inv_nav_camera
  mutant "nav_dom_equals_effective_lock" file "spec/mutants/nav_dom_equals_effective_lock.qnt" sha256 "@NAV_DOM_EQUALS_EFFECTIVE_LOCK_SHA@" expect violates inv_nav_zombie
  mutant "nav_unlatched_raw_reacquire" file "spec/mutants/nav_unlatched_raw_reacquire.qnt" sha256 "@NAV_UNLATCHED_RAW_REACQUIRE_SHA@" expect violates inv_nav_raw_budget
  mutant "nav_zero_spends_guard" file "spec/mutants/nav_zero_spends_guard.qnt" sha256 "@NAV_ZERO_SPENDS_GUARD_SHA@" expect violates inv_nav_warp_zero
  mutant "nav_autosave_full_hash" file "spec/mutants/nav_autosave_full_hash.qnt" sha256 "@NAV_AUTOSAVE_FULL_HASH_SHA@" expect violates inv_nav_save_budget
  mutant "nav_sticky_focus_or_unsafe_exit" file "spec/mutants/nav_sticky_focus_or_unsafe_exit.qnt" sha256 "@NAV_STICKY_FOCUS_OR_UNSAFE_EXIT_SHA@" expect violates inv_nav_modal_routing
  mutant "nav_leaked_combat_latch" file "spec/mutants/nav_leaked_combat_latch.qnt" sha256 "@NAV_LEAKED_COMBAT_LATCH_SHA@" expect violates inv_nav_combat_press
  mutant "nav_water_exit_ceiling" file "spec/mutants/nav_water_exit_ceiling.qnt" sha256 "@NAV_WATER_EXIT_CEILING_SHA@" expect violates inv_nav_water_exit
  mutant "nav_reflow_hotbar_churn" file "spec/mutants/nav_reflow_hotbar_churn.qnt" sha256 "@NAV_REFLOW_HOTBAR_CHURN_SHA@" expect violates inv_nav_render_work
  models inv_nav_frame NavFrame
  models inv_nav_lock NavLock
  models inv_nav_drag NavDrag
  models inv_nav_keyboard NavKeyboard
  models inv_nav_stall NavStall
  models inv_nav_focus NavFocus
  models inv_nav_camera NavCamera
  models inv_nav_zombie NavZombie
  models inv_nav_raw_budget NavRawBudget
  models inv_nav_warp_zero NavWarpZero
  models inv_nav_save_budget NavSaveBudget
  models inv_nav_modal_routing NavModalRouting
  models inv_nav_combat_press NavCombatPress
  models inv_nav_water_exit NavWaterExit
  models inv_nav_render_work NavRenderWork
end

quint AudioAutoplayLiveness:
  file "spec/audio_autoplay_liveness.qnt" sha256 "@AUD_QNT_SHA@"
  main audio_autoplay_liveness
  version "0.35.0"
  checks inv_aud_passive, inv_aud_two_gates, inv_aud_intent, inv_aud_enable, inv_aud_attempt, inv_aud_watchdog, inv_aud_hud, inv_aud_progress
  ir "spec/audio_autoplay_liveness.ir.json" sha256 "@AUD_IR_SHA@"
  witness wit_aud_split_gates
  mode simulation
  bounds { max-steps = 120, max-samples = 20000, seed = 7 }
  mutant "aud_passive_grants" file "spec/mutants/aud_passive_grants.qnt" sha256 "@AUD_PASSIVE_GRANTS_SHA@" expect violates inv_aud_passive
  mutant "aud_context_means_play" file "spec/mutants/aud_context_means_play.qnt" sha256 "@AUD_CONTEXT_MEANS_PLAY_SHA@" expect violates inv_aud_two_gates
  mutant "aud_lost_manifest_intent" file "spec/mutants/aud_lost_manifest_intent.qnt" sha256 "@AUD_LOST_MANIFEST_INTENT_SHA@" expect violates inv_aud_intent
  mutant "aud_disable_retry_when_running" file "spec/mutants/aud_disable_retry_when_running.qnt" sha256 "@AUD_DISABLE_RETRY_WHEN_RUNNING_SHA@" expect violates inv_aud_enable
  mutant "aud_accept_stale_finish" file "spec/mutants/aud_accept_stale_finish.qnt" sha256 "@AUD_ACCEPT_STALE_FINISH_SHA@" expect violates inv_aud_attempt
  mutant "aud_no_watchdog" file "spec/mutants/aud_no_watchdog.qnt" sha256 "@AUD_NO_WATCHDOG_SHA@" expect violates inv_aud_watchdog
  mutant "aud_hide_before_signal" file "spec/mutants/aud_hide_before_signal.qnt" sha256 "@AUD_HIDE_BEFORE_SIGNAL_SHA@" expect violates inv_aud_hud
  mutant "aud_no_deadline" file "spec/mutants/aud_no_deadline.qnt" sha256 "@AUD_NO_DEADLINE_SHA@" expect violates inv_aud_progress
  models inv_aud_passive AudPassive
  models inv_aud_two_gates AudTwoGates
  models inv_aud_intent AudIntent
  models inv_aud_enable AudEnable
  models inv_aud_attempt AudAttempt
  models inv_aud_watchdog AudWatchdog
  models inv_aud_hud AudHud
  models inv_aud_progress AudProgress
end

quint OstAntichurnAndTransport:
  file "spec/ost_antichurn_and_transport.qnt" sha256 "@OST_QNT_SHA@"
  main ost_antichurn_and_transport
  version "0.35.0"
  checks inv_ost_cave, inv_ost_biome, inv_ost_timing, inv_ost_churn, inv_ost_singleflight, inv_ost_continuity, inv_ost_transport, inv_ost_override
  ir "spec/ost_antichurn_and_transport.ir.json" sha256 "@OST_IR_SHA@"
  witness wit_ost_full_handoff
  mode simulation
  bounds { max-steps = 120, max-samples = 20000, seed = 7 }
  mutant "ost_elevation_is_cave" file "spec/mutants/ost_elevation_is_cave.qnt" sha256 "@OST_ELEVATION_IS_CAVE_SHA@" expect violates inv_ost_cave
  mutant "ost_sharp_biome_cutoff" file "spec/mutants/ost_sharp_biome_cutoff.qnt" sha256 "@OST_SHARP_BIOME_CUTOFF_SHA@" expect violates inv_ost_biome
  mutant "ost_dead_dwell_or_boot_bypass" file "spec/mutants/ost_dead_dwell_or_boot_bypass.qnt" sha256 "@OST_DEAD_DWELL_OR_BOOT_BYPASS_SHA@" expect violates inv_ost_timing
  mutant "ost_unbounded_biome_churn" file "spec/mutants/ost_unbounded_biome_churn.qnt" sha256 "@OST_UNBOUNDED_BIOME_CHURN_SHA@" expect violates inv_ost_churn
  mutant "ost_reemit_loading_track" file "spec/mutants/ost_reemit_loading_track.qnt" sha256 "@OST_REEMIT_LOADING_TRACK_SHA@" expect violates inv_ost_singleflight
  mutant "ost_drop_old_before_ready" file "spec/mutants/ost_drop_old_before_ready.qnt" sha256 "@OST_DROP_OLD_BEFORE_READY_SHA@" expect violates inv_ost_continuity
  mutant "ost_legacy_decode_lru2" file "spec/mutants/ost_legacy_decode_lru2.qnt" sha256 "@OST_LEGACY_DECODE_LRU2_SHA@" expect violates inv_ost_transport
  mutant "ost_hidden_direct_toggle" file "spec/mutants/ost_hidden_direct_toggle.qnt" sha256 "@OST_HIDDEN_DIRECT_TOGGLE_SHA@" expect violates inv_ost_override
  models inv_ost_cave OstCave
  models inv_ost_biome OstBiome
  models inv_ost_timing OstTiming
  models inv_ost_churn OstChurn
  models inv_ost_singleflight OstSingleflight
  models inv_ost_continuity OstContinuity
  models inv_ost_transport OstTransport
  models inv_ost_override OstOverride
end

quint SfxGainAndLiveness:
  file "spec/sfx_gain_and_liveness.qnt" sha256 "@SFX_QNT_SHA@"
  main sfx_gain_and_liveness
  version "0.35.0"
  checks inv_sfx_footstep, inv_sfx_combat, inv_sfx_mining, inv_sfx_registry, inv_sfx_queue, inv_sfx_listener, inv_sfx_spatial, inv_sfx_headroom, inv_sfx_presence
  ir "spec/sfx_gain_and_liveness.ir.json" sha256 "@SFX_IR_SHA@"
  witness wit_sfx_mixed_interaction
  mode simulation
  bounds { max-steps = 120, max-samples = 20000, seed = 7 }
  mutant "sfx_silent_steps_or_no_grace" file "spec/mutants/sfx_silent_steps_or_no_grace.qnt" sha256 "@SFX_SILENT_STEPS_OR_NO_GRACE_SHA@" expect violates inv_sfx_footstep
  mutant "sfx_silent_air_swing" file "spec/mutants/sfx_silent_air_swing.qnt" sha256 "@SFX_SILENT_AIR_SWING_SHA@" expect violates inv_sfx_combat
  mutant "sfx_missing_contact_or_stuck_stage" file "spec/mutants/sfx_missing_contact_or_stuck_stage.qnt" sha256 "@SFX_MISSING_CONTACT_OR_STUCK_STAGE_SHA@" expect violates inv_sfx_mining
  mutant "sfx_unregistered_glance" file "spec/mutants/sfx_unregistered_glance.qnt" sha256 "@SFX_UNREGISTERED_GLANCE_SHA@" expect violates inv_sfx_registry
  mutant "sfx_direct_hides_drop" file "spec/mutants/sfx_direct_hides_drop.qnt" sha256 "@SFX_DIRECT_HIDES_DROP_SHA@" expect violates inv_sfx_queue
  mutant "sfx_stale_listener_order" file "spec/mutants/sfx_stale_listener_order.qnt" sha256 "@SFX_STALE_LISTENER_ORDER_SHA@" expect violates inv_sfx_listener
  mutant "sfx_coerce_nan_to_origin" file "spec/mutants/sfx_coerce_nan_to_origin.qnt" sha256 "@SFX_COERCE_NAN_TO_ORIGIN_SHA@" expect violates inv_sfx_spatial
  mutant "sfx_inverted_trim_postboost" file "spec/mutants/sfx_inverted_trim_postboost.qnt" sha256 "@SFX_INVERTED_TRIM_POSTBOOST_SHA@" expect violates inv_sfx_headroom
  mutant "sfx_no_duck_or_fake_crest" file "spec/mutants/sfx_no_duck_or_fake_crest.qnt" sha256 "@SFX_NO_DUCK_OR_FAKE_CREST_SHA@" expect violates inv_sfx_presence
  models inv_sfx_footstep SfxFootstep
  models inv_sfx_combat SfxCombat
  models inv_sfx_mining SfxMining
  models inv_sfx_registry SfxRegistry
  models inv_sfx_queue SfxQueue
  models inv_sfx_listener SfxListener
  models inv_sfx_spatial SfxSpatial
  models inv_sfx_headroom SfxHeadroom
  models inv_sfx_presence SfxPresence
end

```

Implement the four named composite witnesses from post-init actions. Require the individual matrix witnesses through deterministic runs as well. A model check, recorded witness or mutant detection supplies no proof credit by itself.

### Production call binding

Create one implementation row per proved kernel and separate rows for browser and transport call paths. Emit `code_pin "<path>" sha256 "<raw-file-sha256>" symbol "<identifier>"` for both the contract and each runtime anchor. Pin release input, JS ESM and Wasm-GC bundle digests and applicable site mirrors in the receipt. Record each row's requirement UUID and digest. Close with typed `USES` of the relevant model claim only after a refinement proof and audit. A file hash and matching name do not establish a call.

| Runtime path | Required code pins and correspondence |
|---|---|
| Input and frame | `web/main.js` `requestCanvasPointerLock`, `bindEvents`, `clearHeldKeys`, `stepSimulation`, `streamDirtyChunks`. `src/web/browser_host.mbt` live focus and autosave dispatch. `src/web/keyboard_play.mbt` `classify_host_keydown`. `src/web/bridge.mbt` `mc_cam_pointer_lock`, `mc_cam_mouse_delta`, `mc_cam_step`. `src/render_math/camera.mbt` actual locked/drag delta and camera step. |
| Safe interaction | `src/web/bridge.mbt` `mc_attack`, `mc_set_break_held`, `mc_respawn`, mining stage/target paths. `src/physics/physics.mbt` the water-exit step. `web/ui.js` modal/hotbar update and `web/webgl.js` cached sizing and opaque program selection. |
| Audio and director | `web/audio.js` `preloadOstAlbum`, `unlock`, `forceEnableMusic`, the active two-deck start/fade, recovery and status methods. `web/main.js` `enterWorld`, `syncAudioButtonLabel`. `src/world/biomes.mbt` `climate_at` and effective classifier, `src/web/bridge.mbt` actual sky light and context, `src/audio_kernel/ost_state.mbt` `update` and `mark_track_started`. Pin pending-attempt and transport-observation symbols at implementation. |
| SFX pipeline | `src/audio_kernel/mixer.mbt` `lufs_to_trim_gain`, stride, cue registry, listener pose and gain planning. `src/entities/entities.mbt` live swing/hit/glance/telegraph producers. `web/main.js` listener-before-effects dispatch. `web/audio.js` actual cue execution, listener, graph and bus telemetry. Pin manifest, fallbacks and generated asset closure. |
| Entry and evidence | `web/index.html` audio and recovery controls, `../../site/selunecraft-launcher.html` `openEmbeddedStage` and its acknowledged close handler, `web/verify_mbt/verifier.mbt` `js_run_http_and_chromium`, live harness entry point and fixture manifest. |

Remove duplicate production math once each runtime caller uses the proved code. Import `src/formal_kernels` into `src/render_math` and `src/audio_kernel`. Keep a one-way dependency from adapters to the pure kernels. For each of the **11 existing kernels**, record a compiler-resolved deployed caller path and a branch-reaching production test. Exercise the path on both shipped targets where it applies. Negative evidence must fail when the runtime call is bypassed or replaced with the old expression.

| Existing kernels | Required live use |
|---|---|
| `clamp_pitch_mrad`, `clamp_delta`, `apply_pitch_step_mrad` | `camera.mbt` actual camera input policy and angle update. Route checked finite deltas through the proved limits. Use a documented fixed-point conversion that preserves sensitive input and same-frame heading. Test quantization error and fractional sensitivity. |
| `clamp_fov_deg`, `effective_fov_deg` | `camera.mbt` real settings and frame sprint FOV. Test normal, sprint and upper limit inputs. |
| `clamp_volume_pct`, `effective_volume_pct`, `underwater_cutoff_hz` | `mixer.mbt` active settings, mute and underwater filter planning. Verify the graph receives the resulting targets. |
| `step_footstep_stride` | `mixer.mbt` live distance accumulator. The grace wrapper calls the stride step for eligible contact and clears after the grace bound. |
| `wrap_ost_track_index`, `step_ost_track_index` | `ost_state.mbt` manual track navigation and wrap path through the actual browser controls. |

Add **20 pure-Int kernel contracts**. Count contracts, not solver subgoals. Put navigation contracts in `camera_prove.mbt` or named sibling files in `src/formal_kernels`. Put media, director and SFX contracts in `audio_prove.mbt` or its siblings. Each listed production path must use the decision before the corresponding browser effect.

| New kernel | Required claim and production caller |
|---|---|
| `nav_lock_policy` | Reject spent activation, unsupported raw retry, pending attempt, call-cap overflow and pre-boundary Escape retry. Browser host lock controller consumes the result. |
| `nav_zero_sample_step` | Reject invalid samples and preserve the guard for zero. Spend at most one eligible nonzero guard during grace. Reject extreme warp and retain the guarded clamp. `camera.mbt` real delta apply. |
| `nav_frame_heading` | Apply eligible current-epoch samples once in order and publish updated heading before physics. `camera.mbt` and bridge step. |
| `nav_reset_epoch` | Ownership loss clears held controls and press/drag/mining state without erasing published angles. Browser host and bridge. |
| `budgeted_slice_admit` | Declared costs fit the remaining work cap or preserve the budget on refusal. Save/DOM/mesh scheduling uses this decision. Watch measured wall time separately. |
| `water_exit_clearance` | An exit step offers upward motion only for a permitted bank with clearance. It preserves blocked-bank collision conditions. `physics.mbt`. |
| `audio_reduce_event` | Old attempt or graph events cannot update current readiness. Context and deck flags change independently. Audio host adapter. |
| `audio_probe_step` | Current eligible zero observations can arm bounded recovery once. Stale or unrelated samples yield no proof of signal. Audio host watchdog. |
| `audio_next_action` | Checked deadlines advance phase or offer retry. Mute stays explicit and route attempts bounded. Audio host lifecycle. |
| `audio_prompt_visible` | Verified requires an eligible current-route observation. Direct unverified status cannot hide the always-reachable action. HUD view model. |
| `ost_switch_allowed` | Standard/urgent dwell is ≥20/8 s and strictly greater than the 4 s crossfade. Adaptive replacement requires ≥6 s confirmation, completed fade and capacity in the rolling count. `ost_state.mbt`. |
| `biome_hysteresis_step` | Classified domain stays valid and remains stable at the inclusive ±45 milli-unit thresholds. `biomes.mbt` effective OST classifier. |
| `ost_single_flight` | Exactly one issued start per attempt. Stale completion and cancellation cannot discard a still-active old deck. `ost_state.mbt`. |
| `equal_power_mix_envelope` | Quantized fade weights stay in bounds, follow the pinned table and preserve its power/error envelope and peak budget. Active director emits weights used by JS. |
| `lufs_trim_delta` | Bounded reference minus measured LUFS is monotone and sign-correct. Gain conversion and finite/clamp input checks preserve direction. `mixer.mbt` actual trim. |
| `headroom_plan` | Pre-limiter master ≤1.0, no downstream boost, and allowed aggregate peak fits the declared source bounds. `mixer.mbt` graph command. |
| `step_footstep_with_grace` | Retain stride through at most four airborne frames, emit on eligible ≥1650 mm travel, and reset on sustained airborne/flying state. `mixer.mbt` live footstep path. |
| `validate_panner_coords_mm` | Reject non-finite/out-of-bounds inputs before quantization. Valid panner has non-collinear normalized orientation, `0 < ref < max` and nonnegative rolloff. `mixer.mbt` actual spatial plan. |
| `listener_sync_valid` | Spatial effects require listener and frame/ownership epoch equality. Invalid poses use the non-spatial path. `mixer.mbt` and bridge effect dispatch. |
| `sfx_queue_step` | Bounded queues give each ID at most one terminal disposition. Stale effects cannot execute. A valid cue plans at most one bounded duck envelope. `mixer.mbt` SFX admission. |

Run `moon prove --frozen --deny-warn src/formal_kernels` under the default and `prelude_proof_machine_int` configurations in separate capped scopes. Set `MOON_PROVE_PRELUDE_OVERRIDE` to the installed machine-int prelude for the second run. Capture exact proof artifacts, interfaces, source tree and tool versions. Preserve prior proof and triple-target tests. Generate the requirements/IR pins and run `mars1 check --fresh` plus the witness/mutant suite. Register `EV_MOON_PROVE_FORMAL_KERNELS`, `EV_VERIFY_MBT_E2E` and a live-host receipt with distinct claim scopes. Use `mars1 audit` for typed Lean-backed closures with witnesses, premise drops and source fidelity. Mark unproven rows open. Device modes, measured frame costs, backend routing, audibility and actual sound pressure remain operational evidence.

## 6. Tier 3. Live browser and host evidence

Build `./bin/selune playtest-live` with three layers and separate receipts. Use real clocks, a clean profile, a local strict-CSP server and exact release bundles. Record running Chromium image and SHA-256, `Browser.getVersion()`, effective flags, compositor/backend, real WebGL renderer, fixture seed, audio asset manifest, JS/Wasm-CG artifact digests and tool versions. Verify that the executing binary is the intended image. A package version alone does not detect an old deleted executable. Repeat the visible game under standard Chrome autoplay policy in addition to the strict test launch. Require the pre-gesture negative control under `--autoplay-policy=document-user-activation-required` before counting a strict-policy pass.

### Layer 1. PipeWire PCM and DSP

Route only the test browser to a private 48 kHz stereo s16le PipeWire null sink. Use `PULSE_SINK`, `parec` or `pw-record` on its monitor, and `pw-top -b` snapshots at 1 Hz. Run isolated variants at nominal 1024 and 2048 frames. Request 1024/48000 or 2048/48000 per process via `PIPEWIRE_LATENCY`. Record the actual rate and quantum. A process-local latency request alone is insufficient. In the release speaker run, measure the selected browser playback through the real `omarchy_speaker_tuning` and SoundWire graph. Track browser, selected sink, `p14_xover`, `p14_all_speakers` and SoundWire ALSA node errors. A speaker-path monitor provides PCM evidence at its tap. Keep a separate operator observation for physical speaker output.

Sync the game and WAV timelines with two UI pulses 500 ms apart. Match spacing within 25 ms and alignment under 10 ms. Analyze stereo/downmixed RMS at 48 kHz with 20 ms windows and 10 ms hops. Check both channels before calling downmix cancellation an underrun. Evaluate known active intervals, including crossfades. Exclude intentional stops and mute. Report the following gates.

| Measurement | Passing evidence |
|---|---|
| Music continuity | Zero unexpected active dropouts longer than 40 ms below −55 dBFS. Mean active RMS ≥−32 dBFS and p05 ≥−46 dBFS. |
| Zero-fill and CPU/graph underruns | Zero runs of ≥64 zero samples bounded by active PCM. Chromium and selected sink `pw-top` error deltas are zero. A clock/quantum change and relevant kernel/driver resyncs remain in the receipt. |
| Isolated SFX | With music=0, ambience=0 and SFX=100, baseline below −65 dBFS. At least four footsteps above −32 dBFS, air swing above −30, mob impact above −28, and contact/stage/break mining evidence with at least two stage hits and break above −30. Use ≤150 ms cue association windows. |
| Mixed SFX | Default mix. Measure transient energy in 1.5–8 kHz against the local 500 ms OST baseline. Require ≥+3 dB for footsteps and mining and ≥+3.5 dB for combat. Associate each result with a real engine event, measured SFX response and live duck envelope. |
| Gain staging | All shipped cue/OST files match verified 48 kHz metadata and asset SHA-256. Zero clipping in isolated and mixed reconstructed output. Confirm zero steady legacy bed leakage above 0.05 gain after OST commits. A playing flag is transport evidence. |

### Layer 2. Headed Wayland GPU 60 s endurance

Use seed 42 and trusted CDP input. Observe rAF, Long Animation Frames (`long-animation-frame`, `longtask` fallback), GC/long tasks, decode timing, DOM/layout ownership, actual renderer and input ownership. Sample game/audio debug state at 10 Hz and angles and input at rAF. Read current biome, X/Y/Z, sky light, route, attempt, desired/active track, deck times, meters, event counts, listener writes, panner and actual SFX readiness. Diagnostic hooks cannot change a passing gameplay state. Use independently prepared replay fixtures when the itinerary needs a particular valid bank, cue or mob.

| Seconds | Phase and checks |
|---|---|
| 0–4 | Strict-policy negative control. Confirm initially blocked state, then enter with trusted input. Require independent media, context and registry observations. Verify every registered short cue under healthy load. Read the expected count from the new registry. |
| 4–14 | Emit sync pulses and run isolated walking, sword swing/hit and mining. Travel at least eight blocks across the planned material segments. Confirm actual event, calibrated gain and PCM. |
| 14–38 | Traverse Moonmeadow, Silverpine Highlands and Starlight Canyon. Oscillate at the seam for six seconds with 1.5 s direction changes. Observe all three raw biomes and zero spurious OST switches. Extend deterministic trace coverage for the full dwell/rolling limits. |
| 38–46 | Verify low open air versus an actual cave, then swim and exit a clear h=14/15 bank fixture. Check splash cue, near-800 Hz Web Audio underwater cutoff (≤1200 Hz within 1.5 s), and continuous OST. |
| 46–52 | Use trusted KeyT with repeat, open Inventory, craft and close. Verify one sky flip, no sticky focus and no legacy bed bleed. Capture mixed combat, mining and footsteps. |
| 52–60 | Hold W during a 360° unwrapped yaw sweep. Exercise confirmed native Wayland lock, separate unlocked drag and I/J/K/L paths. Check lock ownership and record no unexplained drops. If the timings require separate repetitions for each full turn, retain all three runs. |

Require foreground GPU frame p95 ≤20 ms, p99 ≤33.3 ms, maximum ≤80 ms and fewer than 1% of frames above 33.3 ms. Enforce the separate ≤8 ms save/DOM slice. Require zero full OST decodes and zero decode-correlated >50 ms frames. Short-cue decode-attributed main-thread stall is at most 35 ms. Record LoAF duration, blocking time and attribution. Require frame yaw within 1e-4 rad of target on eligible samples and pitch within ±1.54 rad. Require no synthetic DOM input masquerading as trusted or physical input.

### Layer 3. Deterministic fault matrix and host preflight

Run nine independently identified scenarios in a clean temp profile. Use CDP `Fetch.enable` and narrowly scoped fault hooks. Treat stubbed events and output as reducer-injection evidence. Require each scenario and every listed subcase to pass. Use deadlines from section 2. F5 and F7 preserve the audit's adverse fixtures and exercise the replacement production path separately.

| ID | Fault and exact gate |
|---|---|
| F1 | Strict autoplay negative control in direct and embedded `?autostart=1`. Context stays unstarted/suspended, no deck or output is asserted, Enable Music remains available and passive save protection holds. Then trusted child input starts both supported paths. |
| F2 | Intercept `ost/manifest.json` for 6500 ms and confirm activation expires in the pinned browser. Release HTTP 200. Intent survives. A fresh action starts the ready deck within 3 s. |
| F3 | Return 404 for playable manifest. Expect explicit retry within 12 s. In a second subcase delay or fail `ost/album.json` only and verify working playback. |
| F4 | Inject one deck `NotAllowedError` during context success and audible SFX. Require an available Enable Music or U action. A fresh gesture retries the same intent. Test SFX-resume independently during direct OST. |
| F5 | In the isolated legacy routed fixture, force three eligible zero samples after startup grace while deck time advances and SFX remains positive. Recover within 5 s via the bounded short fixture buffer or fresh unrouted deck. In P0 inject a transport stall/rejection instead. Require bounded retry, teardown, at most two voices and truthful status. Zero production routed nodes and full OST decodes. |
| F6 | Delay attempt A load, select B, release A last. Only B or the previous valid playing track can own output. Check A→B→A, single-flight 100 ms ticks and at most two crossfade voices. |
| F7 | Inject raw NotSupported, standard denial, timeout, confirmed drop and silent stale DOM ownership. Check raw latch, 1250 ms Escape window, fewer than 10 calls per 2 s, 16-zero first-guard case, no recovery mining and one-action usable fallbacks. Allow raw-to-standard continuation only with current activation. |
| F8 | Hold W and drag/mine during modal, focusout, browser blur, hidden and frame exit. Deliver late stale motion/release. Clear input and combat latch. Verify fresh press, Inventory focus retention, and acknowledged or user-authorized iframe discard. |
| F9 | Inject missing pointer delivery for >1.5 s after an active episode. Verify contextual hint, W plus keyboard fallback, and reset. Independently mute then activate Enable Music and check that mute remains explicit. |

Run read-only preflight before the host layers. Record `hyprctl -j version`, session/backend, `hyprctl -j devices`, global `hyprctl -j getoption input:touchpad:disable_while_typing` and matching per-device settings. If querying device scope is unsupported, inspect only relevant active Lua/conf device blocks. Record enabled DWT as a host limit. Require the physical fallback witness. A per-device block without an explicit value produces `WARN_PER_DEVICE_UNSPECIFIED` and requires physical confirmation. Record matching libinput quirks and residual palm/thumb behavior. Inspect PipeWire settings rate/min/max/quantum, `pactl info`, sink topology and baseline error counters. Do not change system config.

With `--physical-check`, run a guided 15 s physical comparison on the live device. Compare touchpad alone, physical W plus touchpad, and physical W plus external mouse. Record only browser-received motion counts, lock state and yaw. Repeat compositor focus interruption with recovery. Never capture microphone input or arbitrary typed text.

| Profile | Required output and evidence gate |
|---|---|
| `./bin/selune verify-selunecraft` and `./bin/selune playtest-live --ci` | Static asset, bundle and cue checks and F1–F9 in headless CDP. Software WebGL is allowed. Host PCM, actual Wayland lock and GPU pacing report `UNSUPPORTED_ENV` and physical input reports `OPEN_HOST_REQUIRED`. |
| `./bin/selune playtest-live` | Read-only preflight, virtual-sink PCM at both quanta, headed real-GPU endurance and F1–F9. Physical input remains open unless requested. The speaker monitor has its own gate. |
| `./bin/selune playtest-live --physical-check --audio-mode=live-speaker-monitor --receipt OUT.json` | Full host gate including baseline virtual-sink checks, monitored SoundWire path and physical input. No required evidence may be open. |

Emit separate results for exactly five evidence classes. Use `reducer_injection`, `trusted_chromium_input`, `physical_host_input`, `in_page_audio_meter`, and `host_pipewire_pcm`. Report `PASS`, `FAIL`, `OPEN_HOST_REQUIRED` or `UNSUPPORTED_ENV` with the observed scope and reason. Attribute subgates for actual pointer lock, GPU, quantum and speakers independently. Require zero unintended console errors, uncaught exceptions, HTTP failures and CSP violations. Expected F1–F9 outcome signatures receive narrow allowlists. Exit 0 only when every applicable gate passes. A CI exit 0 cannot close a host claim. Bind each receipt to source tree, release bundle and asset hashes, fixture versions, backend, graph, proof/tool versions and thresholds. [Harness design and thresholds](../audit/nav-audio-10/12-real-testing-environment-design.md#L130)

Use the host disk preflight and STOP flag before running. Put the browser and capture commands in an 8G memory/2G swap scope. Store scoped temporary profiles and WAV in runtime scratch with available capacity. Terminate the launched children and unload only the temporary sink on all exit paths. Use guarded temporary paths for cleanup. Keep compact receipt artifacts and avoid broad host log capture.

## 7. Ordered file-by-file blueprint

| Order and release | Files | Deliverable and gate |
|---|---|---|
| 0. Establish evidence, v0.2.1 | `tests/live_harness/run_live_playtest.sh`, `pw_sink_capture.sh`, `analyze_pcm.py`, `preflight_host.py`, `verdict.py`, `schemas/report.schema.json`, repo `bin/selune` | Add the three profiles and five independent evidence labels. Prove the analyzer detects injected dropouts, missing/zero-fill audio, masked effects and xrun deltas. Then add `playtest_bot.mjs`, `fault_suite.mjs`, `lib/cdp_driver.mjs`, `lib/fixtures_server.mjs`, `lib/sync_markers.mjs` and versioned scene and audio fixtures. Python tools are test-only. Preserve a baseline with the audited faults visible. |
| 1. Restore input, v0.2.1 | `src/render_math/camera.mbt`, `src/physics/physics.mbt`, `src/web/bridge.mbt`, `src/web/keyboard_play.mbt`, `src/browser/web_api_js.mbt`, target-matched browser stubs, `src/web/browser_host.mbt`, `web/main.js` | Add effective lock, raw latch, cooldown, nonzero guard, coalesced clamp and finite heading. Share focus and press epochs. Restore unlocked interaction and legal water exits. Run F7–F9 and physical lock/recovery cases. |
| 2. Remove frame and modal traps, v0.2.1 | `src/web/browser_host.mbt`, `src/web/world_store_idb.mbt`, save/dirty-generation integration, `src/menu_widgets/menu_widgets.mbt`, `web/main.js`, `web/webgl.js`, `web/ui.js`, `web/index.html`, `web/styles.css`, `../../site/selunecraft-launcher.html` | Commit dirty-chunk save slices and current ownership. Use pre-diffed DOM and cached resize dimensions. Separate opaque from cutout. Harden focusout, overlay hit tests and acknowledged iframe close. Verify protected saves, restore, autosave cadence and frame budget. |
| 3. Restore the music path, v0.2.1 | `src/world/biomes.mbt`, `src/web/bridge.mbt`, `src/audio_kernel/ost_state.mbt`, `web/audio.js`, `web/main.js`, `web/index.html`, `web/styles.css`, `web/audio/ost/` | Use actual overhead light and climate deadband, 20/8 s dwell, 6 s confirmation and single-flight director. Stream the verified 48 kHz assets through P0 decks. Add Enable Music and correct per-route status. Remove full-track PCM LRU, routed nodes and hidden direct override. Pass F1–F6, anti-churn and PCM gates. |
| 4. Restore sound effects and mix, v0.2.1 | `src/audio_kernel/mixer.mbt`, `src/entities/entities.mbt`, `src/web/bridge.mbt`, `web/main.js`, `web/audio.js`, `web/audio/manifest.json`, 48 kHz SFX assets and `build_web.sh` | Use one closed cue pipeline. Restore frame-0 mining, hits/glances/swing/telegraph, material stride and independent resume. Fix LUFS sign and active limiter placement. Synchronize listener first, use equal-power panning and bounded duck. Measure isolated and mixed playback with no clipping or silent drops. Update hashes and mirrored site assets together. |
| 5. Bind proved code, v0.3.0 | `src/formal_kernels/`, `src/render_math/moon.pkg`, `src/audio_kernel/moon.pkg`, the pinned production callers above, `spec/nav_audio_requirements.json`, four named modules and IR, `spec/mutants/`, `obligations.mars`, `web/verify_mbt/verifier.mbt` | Bind all 11 existing and 20 new contracts to production and test both proof preludes. Replace synthetic and vacuous checks. Pin each proof, caller, model and release artifact. Audit model and implementation closures separately. Run the full host receipt on final bundles. |
| 6. Optional measured follow-up, v0.3.0 or later | Static same-origin worker/AudioWorklet modules and `web/audio.js` | Enable P1 only after supported-browser, fixed-memory, same-origin/CSP and PCM evidence. Keep P0 available for unsupported browsers. No release depends on P1. |

A fixed proof or passing headless fixture does not establish physical delivery, live PipeWire continuity or good frame pacing. The v0.2.1 hotfix requires live evidence for the corrected paths. The v0.3.0 gate also requires the source-bound formal claims. Record any missing observation as open.
