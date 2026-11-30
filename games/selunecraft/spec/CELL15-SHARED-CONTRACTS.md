# SelûneCraft 15-Cell Shared Interface Contracts (v0.2.1 / v0.3.0)

Authoritative spec: `games/selunecraft/spec/SOL-NAV-AUDIO-MODELING-SPEC.md` (`sha256: b65bb31ac90f17df70fee2b6d750f6e1abbcd401861bcef94980930d7d5faf2d`).
All 15 cells MUST preserve these exact signatures and diagnostic hook contracts so `cells_ctl land-batch` compiles and links cleanly on the first merge.

## 1. Pure-Int `@formal_kernels` Contracts (Cells 01 & 02 prove; Cells 03–07 call)

### `src/formal_kernels/nav_prove.mbt` (Cell 01 owns & proves)
1. `pub fn nav_lock_policy(has_activation : Bool, want_raw : Bool, raw_unsupported : Bool, pending : Bool, calls_in_2s : Int, escape_cooldown_remaining_ms : Int) -> Int`
   - Returns: `0` = deny, `1` = allow standard `requestPointerLock()`, `2` = allow raw `requestPointerLock({ unadjustedMovement: true })` (only when `want_raw && !raw_unsupported`).
   - Always returns `0` if `!has_activation || pending || calls_in_2s >= 9 || escape_cooldown_remaining_ms > 0`.
2. `pub fn nav_zero_sample_step(raw_dx : Int, raw_dy : Int, is_finite : Bool, in_grace : Bool, drop_first_nonzero : Bool) -> (Int, Int, Bool, Bool)`
   - Returns `(clamped_dx, clamped_dy, next_drop_first_nonzero, accepted)`.
   - Invalid (`!is_finite`) or `(0, 0)` NEVER spends `drop_first_nonzero` (`next_drop == drop_first_nonzero`, `accepted == false`).
   - Extreme warp (`|raw_dx| > 600 || |raw_dy| > 600`) is rejected (`0, 0, next_drop, false`).
   - During grace (`in_grace`), first finite nonzero sample spends `drop_first_nonzero` (`false`) and is dropped (`accepted == false`); subsequent grace samples clamp to `[-120, 120]`.
   - Outside grace, valid samples clamp via `clamp_delta` to `[-450, 450]`.
3. `pub fn nav_frame_heading(yaw_mrad : Int, pitch_mrad : Int, dx : Int, dy : Int, sens_mrad_per_px : Int, invert_y : Bool, sample_epoch : Int, current_epoch : Int) -> (Int, Int, Bool)`
   - Returns `(next_yaw_mrad, next_pitch_mrad, applied)`.
   - Rejects stale epochs (`sample_epoch != current_epoch`). Wraps yaw into `[-3142, 3142]` (or exact `6283` period) and clamps pitch via `apply_pitch_step_mrad` into `[-1540, 1540]`.
4. `pub fn nav_reset_epoch(current_epoch : Int, yaw_mrad : Int, pitch_mrad : Int) -> (Int, Int, Int, Bool, Bool)`
   - Returns `(next_epoch, kept_yaw_mrad, kept_pitch_mrad, held_cleared=true, press_cleared=true)` advancing epoch monotonically while preserving bounded published angles.
5. `pub fn budgeted_slice_admit(used_us : Int, cost_us : Int, budget_us : Int) -> (Int, Bool)`
   - Returns `(next_used_us, admitted)`. Admits iff `cost_us >= 0 && used_us + cost_us <= budget_us`; preserves `used_us` on refusal.
6. `pub fn water_exit_clearance(in_water : Bool, jump_held : Bool, player_y_mm : Int, bank_top_mm : Int, headroom_clear : Bool, wall_blocked : Bool) -> (Int, Bool)`
   - Returns `(boost_vy_mm_s, assist_applied)`. Assists upward exit ONLY when `in_water && jump_held && headroom_clear && !wall_blocked && bank_top_mm - player_y_mm >= 0 && bank_top_mm - player_y_mm <= 1600`. Preserves blocked-bank collision when `!headroom_clear || wall_blocked`.

### `src/formal_kernels/ost_sfx_prove.mbt` (Cell 02 owns & proves)
7. `pub fn audio_reduce_event(current_attempt : Int, event_attempt : Int, ctx_running : Bool, deck_playing : Bool, event_kind : Int) -> (Bool, Bool, Bool)`
   - `event_kind`: `1` = ctx running, `2` = ctx suspended, `3` = deck playing, `4` = deck stopped/blocked.
   - Stale attempts (`event_attempt != current_attempt`) return `(ctx_running, deck_playing, false)`. Context and deck booleans update independently!
8. `pub fn audio_probe_step(zero_windows : Int, current_route_match : Bool, elapsed_after_grace : Bool, ost_rms_positive : Bool, recovery_tried : Bool) -> (Int, Bool)`
   - Returns `(next_zero_windows, trigger_recovery)`. Stale/non-matching routes or pre-grace never advance `zero_windows`. Three consecutive eligible zero windows arm bounded recovery once (`!recovery_tried`).
9. `pub fn audio_next_action(phase : Int, elapsed_ms : Int, deadline_ms : Int, muted : Bool, retries_used : Int, max_retries : Int) -> Int`
   - Returns next phase (`0`=Off/Muted, `1`=NeedsGesture, `2`=Loading, `3`=Probing, `4`=DirectUnverified, `5`=Verified, `6`=Retry). Respects explicit mute (`muted => 0`), advances on deadline, bounds retries.
10. `pub fn audio_prompt_visible(wants_music : Bool, muted : Bool, status : Int, has_qualified_signal : Bool) -> Bool`
    - `status`: `5` = Verified requires `has_qualified_signal`. `DirectUnverified (4)` keeps Enable/Retry control reachable (`true` when `wants_music && !muted`).
11. `pub fn ost_switch_allowed(elapsed_since_commit_ms : Int, confirm_ms : Int, urgent : Bool, fade_active : Bool, adaptive_in_60s : Int, biome_in_60s : Int, is_biome_switch : Bool) -> Bool`
    - Enforces: `!fade_active`, `confirm_ms >= 6000`, `elapsed_since_commit_ms >= (if urgent { 8000 } else { 20000 })` (both strictly > `4000` fade), `adaptive_in_60s < 3`, and `(!is_biome_switch || urgent || biome_in_60s < 2)`.
12. `pub fn biome_hysteresis_step(temp_milli : Int, moist_milli : Int, prev_biome : Int) -> Int`
    - Biomes: `0` = Moonmeadow, `1` = SilverpineHighlands, `2` = StarlightCanyon.
    - Thresholds with `±45` milli-unit deadband (inclusive edges hold `prev_biome`):
      * Enter Silverpine (`1`): `temp_milli < 315` (exit `1` when `temp_milli > 405`).
      * Enter StarlightCanyon (`2`): `temp_milli > 685 && moist_milli < 495` (exit `2` when `temp_milli < 595 || moist_milli > 585`).
      * Otherwise Moonmeadow (`0`), holding `prev_biome` inside the deadband!
13. `pub fn ost_single_flight(current_attempt : Int, pending_attempt : Int, event_attempt : Int, old_deck_active : Bool, event_kind : Int) -> (Int, Bool, Bool)`
    - `event_kind`: `0`=tick/prepare request, `1`=commit started, `2`=failed/cancelled.
    - Returns `(next_pending_attempt, keep_old_deck, issue_start)`. At most one start per attempt; stale completion/cancel cannot drop `old_deck_active`.
14. `pub fn equal_power_mix_envelope(progress_milli : Int) -> (Int, Int)`
    - Input `progress_milli` in `[0, 1000]` -> returns `(out_gain_milli, in_gain_milli)` each in `[0, 1000]` with equal-power sum of squares in `[950000, 1050000]` (within 5% of unity power).
15. `pub fn lufs_trim_delta(ref_lufs_milli : Int, measured_lufs_milli : Int) -> Int`
    - Returns clamped `ref_lufs_milli - measured_lufs_milli` in `[-15000, 6000]` (strictly monotone: quieter measured -> larger positive trim, louder measured -> negative trim).
16. `pub fn headroom_plan(master_milli : Int, downstream_boost_milli : Int, limiter_thresh_milli_db : Int, limiter_ratio : Int) -> (Int, Int, Bool)`
    - Returns `(clamped_master_milli, clamped_downstream_milli, valid)`. Caps `clamped_master_milli <= 1000`, forces `clamped_downstream_milli == 1000` (no post-compressor boost), checks `limiter_thresh_milli_db <= -1500 && limiter_ratio >= 12`.
17. `pub fn step_footstep_with_grace(walk_accum_mm : Int, horiz_dist_mm : Int, air_frames : Int, active : Bool, on_ground : Bool, in_water : Bool, flying : Bool) -> (Int, Int, Bool)`
    - Returns `(next_accum_mm, next_air_frames, fired)`. Retains `walk_accum_mm` for up to 4 short airborne frames (`air_frames < 4`); resets on `air_frames >= 4` or `!active || flying`; delegates grounded/swimming stride to `step_footstep_stride`.
18. `pub fn validate_panner_coords_mm(x_mm : Int, y_mm : Int, z_mm : Int, ref_dist_mm : Int, max_dist_mm : Int, rolloff_milli : Int) -> Bool`
    - Bounds world coords within `[-1000000, 1000000]` mm, requires `0 < ref_dist_mm && ref_dist_mm < max_dist_mm && rolloff_milli >= 0`.
19. `pub fn listener_sync_valid(listener_frame : Int, current_frame : Int, listener_epoch : Int, current_epoch : Int, listener_finite : Bool, source_finite : Bool, player_origin : Bool) -> (Bool, Bool)`
    - Returns `(use_spatial, valid_order)`. `player_origin` ALWAYS yields `use_spatial == false`. Remote cues require `listener_frame == current_frame && listener_epoch == current_epoch && listener_finite && source_finite`; invalid degrades to non-spatial (`false, false`).
20. `pub fn sfx_queue_step(queue_len : Int, queue_cap : Int, ctx_running : Bool, event_expired : Bool, already_terminal : Bool) -> (Int, Int)`
    - Returns `(next_queue_len, disposition)` where `disposition`: `0`=Rejected(duplicate terminal), `1`=Played, `2`=Queued, `3`=Expired, `4`=OverflowDropped. Enforces `0 <= next_queue_len <= queue_cap` and single terminal disposition.

## 2. Shared Closed 26-Cue Audio Registry (Cells 05, 08, 15)
All 23 existing cues PLUS 3 new combat/telegraph cues (all 48,000 Hz, mono for SFX & `amb_shrine_hum`, stereo for beds/wind/cave):
- Player-origin NON-SPATIAL cues: `step_grass`, `step_stone`, `step_sand`, `step_water`, `mine_stone`, `mine_wood`, `mine_crystal`, `place_block`, `combat_swing`, `combat_glance`, `hurt_impact`, `eat_food`, `craft_anvil`, `smelt_fire`, `chest_open`, `shrine_chime`, `splash_water`, `ui_click`.
- Remote SPATIAL (`equalpower` panner, ZERO `HRTF`): `mob_slime`, `mob_stalker`, `stalker_telegraph`, `amb_shrine_hum` (mono equalpower, NOT stereo HRTF!).
- Ambient/Legacy Beds (non-spatial stereo): `amb_wind_meadow`, `amb_cave_depths`, `music_day_meadow`, `music_astral_midnight`.
- Total registered audio manifest cues: **26**.

## 3. Shared Browser Debug & Fault Hook Contracts (Cells 08, 09, 10, 11, 12, 15)
- `window.__selunecraftAudioDebug()` MUST return:
  `{ schema, manifestLoaded, totalCues: 26, loadedCues, decodedCueIds, missingCueIds, failedDecodeIds, fallbackCount, contextState, effectiveMasterGain, preLimiterMasterGain, downstreamBoost, limiterThresholdDb, limiterRatio, listenerWrites, listenerOrderViolations, eyeUnderwater, underwaterCutoffHz, activeMusicBed, musicActive, musicStarted, musicDayGain, musicNightGain, ambienceStarted, crossfadeDurationSec, footstepStrideBlocks, shrinePannerPos, volumes, muted, buses, ostTransport: "unrouted_dual_deck", ostRouteStatus, ostActiveId, ostDesiredId, ostDeckPlaying, ostDeckTimeSec, ostFullTrackDecodes: 0, ostRoutedNodes: 0, ostSwitchCount, ostSwitches60s, sfxReady, sfxQueueLen, sfxDroppedCount, sfxExpiredCount, duckGainDb, graph: { hasContext, hasMusicBus, hasAmbienceBus, hasSfxBus, hasUnderwaterLowpass, hasDynamicsCompressor, hasMasterGain, spatialPanningModel: "equalpower" }, lastCue, eventsPlayed, meters: { masterRms, masterDb, musicRms, musicDb, ambienceRms, ambienceDb, sfxRms, sfxDb, signalPresent, audible } }`
- `window.__selunecraftInputDebug()` MUST return:
  `{ lockState, domLocked, effectiveLocked, rawUnsupportedLatched, callsIn2s, escapeCooldownMs, inputEpoch, inputOwner, focusedSettingsInput, zombieDetections, recoveryCount, stallHintVisible, yaw, unwrappedYaw, pitch, targetYaw, targetPitch, lastSampleMs, frameP95Ms, lastSaveMs, dirtyChunkCount, combatPressLocked, biome, effectiveBiome, skyLight, x, y, z }`
- `window.__selunecraftFaultHooks` MUST expose narrowly scoped test-only hooks for F1–F9 (`injectDeckPlayErrorOnce`, `injectRoutedZeroFixture`, `injectPointerLockOutcome`, `injectZombieLock`, `injectPointerDeliveryStall`, `emitSyncPulsePair`, `getSyncPulseLog`, `setAudioVolumes`, `setMuted`, `triggerEnableMusic`).
