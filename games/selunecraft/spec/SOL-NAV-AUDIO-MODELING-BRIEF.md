Goal: Produce an EARS requirements and formal modeling specification (Quint + MARS 1.0 + code-pin + browser/OS contract) that closes the modeling blind spots in SelûneCraft navigation/mouse-look concurrency and Chromium audio/music autoplay & playback liveness, written to `/home/hoskinson/moonbit-agentic-platform/games/selunecraft/spec/SOL-NAV-AUDIO-MODELING-SPEC.md`.

Context (what escaped the v0.2.0 formal models and broke live Chromium playtesting on Omarchy/Hyprland):
1. Mouse-look locks when `W` is held:
   - On muninn (Omarchy/Hyprland Wayland), `input:touchpad:disable_while_typing` defaulted to `true`, so libinput dropped all touchpad pointer motion events the instant `W` was held before Chromium ever received `mousemove`.
   - `games/selunecraft/spec/movement_and_look.qnt` proved look-while-moving only because it assumed `mouse_look_delta` is always enabled when `playing && !modalOpen`, modeled a phantom `hoverLookActive: true` mode that does not exist in `web/main.js`, omitted host/compositor/pointer-lock failure states (`unadjustedMovement`, Wayland lock denial, palm-rejection suppression, `?autostart=1` unlocked entry), and was never wired into `games/selunecraft/obligations.mars`.
   - `web/verify_mbt/verifier.mbt` synthesized `MouseEvent("mousemove")` via JS (`L526-533`, `L754-781`), masking real compositor/OS input suppression and real Chromium pointer-lock behavior.
2. Chromium music / audio fails or stays silent despite "passing" formal checks:
   - `movement_and_look.qnt` collapsed audio unlock into one atomic step (`audioCtxState = "running"`, `ostPlaying = true`, `audible = true`) on any gesture, ignoring Chromium's split two-gate activation (`AudioContext.resume()` vs `HTMLAudioElement.play()`), `?autostart=1` (`passiveAutostart: true`, zero gesture on load), the async `preloadOstAlbum()` `ost/manifest.json` fetch race (gesture fires before manifest loads -> deferred `el.play()` rejected with `NotAllowedError` after `navigator.userActivation.isActive` expires), premature hiding of `#audio-unlock-banner` once `AudioContext` runs for SFX while OST is silent/blocked/loading, and `MediaElementAudioSourceNode` silent-output (0 RMS) failure modes on Chromium Linux/PipeWire.
   - `sanctuary_and_ost.qnt` only modeled pure 10-track selection hysteresis; `obligations.mars` had no rows for navigation/look concurrency, pointer-lock degradation, autoplay liveness, or an explicit user "Enable Music" override control.

Read (paths, in this order — follow `tokenoptimizer`, use `rg` and windowed reads, do not read whole large files):
- `/home/hoskinson/moonbit-agentic-platform/games/selunecraft/obligations.mars` (L1-65, L168-200, L370-402)
- `/home/hoskinson/moonbit-agentic-platform/games/selunecraft/spec/movement_and_look.qnt` (L1-90, L185-270, L405-560)
- `/home/hoskinson/moonbit-agentic-platform/games/selunecraft/spec/sanctuary_and_ost.qnt` (L1-90, L245-400)
- `/home/hoskinson/moonbit-agentic-platform/games/selunecraft/src/formal_kernels/camera_prove.mbt` (L1-110)
- `/home/hoskinson/moonbit-agentic-platform/games/selunecraft/src/formal_kernels/audio_prove.mbt` (L1-153)
- `/home/hoskinson/moonbit-agentic-platform/games/selunecraft/web/main.js` (L110-165, L508-735)
- `/home/hoskinson/moonbit-agentic-platform/games/selunecraft/web/audio.js` (L120-250, L680-855, L995-1100, L1260-1347)
- `/home/hoskinson/moonbit-agentic-platform/site/selunecraft-launcher.html` (L1840-1865, L2155-2175)

Deliverables inside `/home/hoskinson/moonbit-agentic-platform/games/selunecraft/spec/SOL-NAV-AUDIO-MODELING-SPEC.md`:
1. **Root-Cause Taxonomy of Formal Blind Spots (Why v0.2.0 Passed While Real Play Failed):** Map each live failure to the exact missing environment assumption, abstraction gap, model-to-code drift (`hoverLookActive`), and unpinned obligation.
2. **EARS Requirements (`SC2-NAV-001..` and `SC2-AUD-001..`):** Crisp, testable, machine-checkable requirements covering:
   - Navigation & simultaneous movement + 360° look under pointer-lock, drag fallback, unlocked/autostart entry, keyboard-look fallback (`I/J/K/L`), compositor palm-rejection detection/remediation, and focus/blur invariants.
   - Chromium audio/music liveness: two-gate activation (`AudioContext` + media deck), zero-race manifest preload, `?autostart=1` embedded-iframe & standalone entry, explicit always-available "Enable Music" override button (`forceEnableMusic`), `MediaElementAudioSourceNode` 0-RMS watchdog + automatic fallback (`AudioBufferSourceNode` / direct unrouted `<audio>`), and honest HUD visibility invariants (never hide the prompt/indicator until real music signal is verified).
3. **Formal Modeling Architecture (3-Tier Refinement Plan):**
   - **Tier 1 (Quint state machines + adversarial environment models + mutants):** Exact `State` schemas, adversarial environment actions (OS palm-rejection suppression, pointer-lock denial/drop, async manifest latency, expired `userActivation`, `NotAllowedError`, `MediaElementAudioSourceNode` 0-RMS fault), safety + liveness/bounded-progress invariants, reachability witnesses, and mandatory mutants that MUST fail each invariant.
   - **Tier 2 (MARS 1.0 + `code_pin` + `moon prove`):** Exact `obligations.mars` additions (`quint NavigationAndInput`, `quint AudioAutoplayLiveness`), `code_pin` anchors binding JS/MoonBit state transitions to the spec so phantom modes like `hoverLookActive` cannot drift, and pure-Int `moon prove` kernel obligations for input/audio state machines.
   - **Tier 3 (Non-vacuous Chromium E2E & Host Preflight Verification):** Concrete Playwright/CDP and host-level verification gates that close the gap synthetic `dispatchEvent` missed (testing `?autostart=1` with `--autoplay-policy=document-user-activation-required`, artificially delayed/404 `ost/manifest.json`, simulated 0-RMS routed deck failover, and Wayland/Hyprland `disable_while_typing` host preflight / runtime stall telemetry).
4. **Prioritized Implementation Sequence:** Minimal diffs to land in v0.2.1 (immediate hotfix vs v0.3.0 formal closure), with zero over-claiming about what formal models can vs cannot prove across the OS/hardware boundary.

Routing: structure questions -> `rg` then 40-line windows; do not read whole large files.
Shell safety: write every `rm` target as `"${VAR:?}"` or a literal path (never bare `$VAR`).
Do not: spawn subagents for one-step questions; modify existing source files (spec document only); paste whole file contents into the hand-back.

Write output to: `/home/hoskinson/moonbit-agentic-platform/games/selunecraft/spec/SOL-NAV-AUDIO-MODELING-SPEC.md`
Hand-back: at most 5 lines, plus the output path and its sha256.

Model and effort (chosen by the owner): gpt-6.2-sol, high
On a 429, quota or limit error: wait for the reset and resume the same model. Never swap the model inside a running session. Tell the lead, who may reassign the task to a Claude lane.

Run id: selunecraft-nav-audio-modeling-20261129
