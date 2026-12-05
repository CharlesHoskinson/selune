/**
 * SelûneCraft v0.2.1 — Dual-Deck Unrouted 48 kHz OST Streaming & Closed 26-Cue Web Audio Engine (`web/audio.js`)
 * - P0 OST transport streams 48 kHz MP3 tracks through two unrouted HTMLAudioElement decks (`deckA`, `deckB`)
 *   with 4.0 s equal-power (cos/sin) rAF volume crossfades, single-flight attempt IDs, bounded deadlines,
 *   truthful transport status, zero routed media nodes, and zero full-track OST PCM decodes.
 * - Independent Web Audio SFX/ambience graph uses `latencyHint: "balanced"`, pre-limiter `masterGain <= 1.0`,
 *   brickwall `DynamicsCompressorNode` (`-1.5 dB`, `knee 2`, `12:1`, `2 ms` attack, `80 ms` release),
 *   correct-sign LUFS normalization (`refLufs - measuredLufs`), non-spatial player-origin cues,
 *   validated `equalpower` panners for remote cues, bounded sequenced SFX queue (`max 24`, `600 ms` TTL),
 *   and event-driven `-3.0 dB` non-stacking OST ducking.
 */

import {
  mc_audio_init, mc_audio_register_cue, mc_audio_register_cue_lufs,
  mc_audio_set_volumes, mc_audio_toggle_mute,
  mc_audio_listener_pose, mc_audio_listener_pose_frame,
  mc_audio_update_ambient, mc_audio_plan_cue,
  mc_audio_footstep, mc_audio_ost_cmd, mc_audio_rms_db,
  mc_audio_headroom_plan, mc_audio_fade_weights,
  mc_audio_reduce_event, mc_audio_probe_step,
  mc_audio_next_action, mc_audio_prompt_visible,
  mc_audio_begin_frame, mc_audio_advance_epoch,
  mc_audio_admit_sfx, mc_audio_drain_sfx, mc_audio_drain_sfx_ready,
} from "./selunecraft_mbt.mjs";

const INIT = JSON.parse(mc_audio_init());
const INITIAL_HEADROOM = INIT.headroom || JSON.parse(mc_audio_headroom_plan());
const setP = (p, v, t) => {
  if (!p || !Number.isFinite(v)) return;
  try { p.setValueAtTime(v, t); } catch { try { p.value = v; } catch {} }
};
const clamp = (v, lo, hi) => (Number.isFinite(v) ? Math.max(lo, Math.min(hi, v)) : lo);
const nowPerfMs = () => (typeof performance !== "undefined" && typeof performance.now === "function" ? performance.now() : Date.now());

const OST_CROSSFADE_SEC = INIT.crossfadeSec || 4.0;
const OST_MANIFEST_DEADLINE_MS = 12000;
const OST_READY_START_DEADLINE_MS = 3000;
const OST_RECOVERY_DEADLINE_MS = 5000;
const MAX_DECODE_CONCURRENCY = 2;
const LEGACY_BED_DEFER_MS = 120;
const MAX_OST_RETRIES = 2;

const SFX_QUEUE_MAX = 16;
const SFX_QUEUE_TTL_MS = 350;
const SFX_CHOKE_FADE_SEC = 0.030;
const SFX_MAX_RUNTIME_TRIM = 0.95;
const SFX_V3_MANIFEST_MAX_RETRIES = 3;
const SFX_V3_MANIFEST_RETRY_BASE_MS = 300;
const SFX_V3_HIGH_PRIORITY_RESERVATION = 8;

const SFX_V3_AMBIENT_BED_SLOTS = {
  amb_wind_meadow: { slot: "wind", v3CueId: "amb.bed.moonmeadow", spatial: false },
  amb_cave_depths: { slot: "cave", v3CueId: "amb.bed.cave_depths", spatial: false },
  amb_shrine_hum: { slot: "shrine", v3CueId: "amb.shrine.hum", spatial: true },
};

// Core interaction + telegraph + 3 looping ambient bed cues pre-decoded (1 unflagged take each) on manifest load / audio unlock.
const SFX_V3_CORE_PRELOAD_CUES = [
  "dir.ui.click",
  "dir.ui.slot_select",
  "mob.shadowstalker.telegraph",
  "mob.shadowstalker.attack",
  "mob.umbraslime_large.attack",
  "fx.combat.weapon_swing",
  "fx.combat.contact",
  "fx.combat.critical",
  "fx.combat.glance",
  "act.player.hurt",
  "act.step.grass",
  "act.step.stone",
  "act.step.sand",
  "act.step.water_wade",
  "act.mine.stone_hit",
  "act.mine.wood_hit",
  "act.mine.crystal_hit",
  "act.place.stone",
  "act.craft.complete",
  "act.smelt.ignite",
  "act.chest.open",
  "act.eat.bite",
  "fx.water.entry",
  "amb.moonglow.spawn",
  "act.forge.ignite",
  "act.conduit.power_on",
  "amb.bed.moonmeadow",
  "amb.bed.cave_depths",
  "amb.shrine.hum",
];

const SFX_V2_PRIORITY_BY_CUE = {
  stalker_telegraph: 10,
  combat_swing: 9,
  combat_glance: 9,
  hurt_impact: 8,
  mob_stalker: 7,
  mob_slime: 6,
  eat_food: 6,
  splash_water: 6,
  mine_crystal: 5,
  mine_stone: 5,
  mine_wood: 5,
  craft_anvil: 5,
  smelt_fire: 5,
  shrine_chime: 5,
  place_block: 4,
  chest_open: 4,
  step_grass: 3,
  step_stone: 3,
  step_sand: 3,
  step_water: 3,
  ui_click: 3,
};

const DUCK_DEPTH_DB = -3.0;
const DUCK_ATTACK_MS = 15;
const DUCK_HOLD_MS = 85;
const DUCK_RELEASE_MS = 220;

const PHASE_CODE = {
  Off: 0,
  Mute: 0,
  NeedsGesture: 1,
  Loading: 2,
  Probing: 3,
  DirectUnverified: 4,
  Verified: 5,
  Retry: 6,
};
const PHASE_FROM_CODE = [
  "Off",
  "NeedsGesture",
  "Loading",
  "Probing",
  "DirectUnverified",
  "Verified",
  "Retry",
];

const WORLD_COORD_LIMIT = 1000.0;
const LISTENER_EPSILON = 1e-4;

const SPATIAL_REMOTE_CUES = new Set([
  "amb_shrine_hum", "mob_slime", "mob_stalker", "stalker_telegraph",
]);
const LEGACY_MUSIC_BEDS = new Set([
  "music_day_meadow", "music_astral_midnight",
]);
const DUCK_ELIGIBLE_CATEGORIES = new Set(["footstep", "mining", "combat"]);

const BUILTIN_OST_CUES = [
  { id: "ost_01_awakening_in_the_dream", filename: "ost_01_awakening_in_the_dream.mp3", loop: false, measured_lufs: -15.7, target_lufs: -16.8, true_peak_dbtp: -2.5, sample_rate_hz: 48000, channels: 2 },
  { id: "ost_02_sunlit_moonmeadow", filename: "ost_02_sunlit_moonmeadow.mp3", loop: true, measured_lufs: -16.3, target_lufs: -16.3, true_peak_dbtp: -3.7, sample_rate_hz: 48000, channels: 2 },
  { id: "ost_03_silverpine_highlands", filename: "ost_03_silverpine_highlands.mp3", loop: true, measured_lufs: -16.5, target_lufs: -16.5, true_peak_dbtp: -4.4, sample_rate_hz: 48000, channels: 2 },
  { id: "ost_04_starlight_canyon", filename: "ost_04_starlight_canyon.mp3", loop: true, measured_lufs: -16.1, target_lufs: -16.1, true_peak_dbtp: -2.3, sample_rate_hz: 48000, channels: 2 },
  { id: "ost_05_caverns_of_liquid_starlight", filename: "ost_05_caverns_of_liquid_starlight.mp3", loop: true, measured_lufs: -18.6, target_lufs: -18.6, true_peak_dbtp: -4.0, sample_rate_hz: 48000, channels: 2 },
  { id: "ost_06_hands_of_silverfire", filename: "ost_06_hands_of_silverfire.mp3", loop: true, measured_lufs: -16.3, target_lufs: -16.3, true_peak_dbtp: -2.2, sample_rate_hz: 48000, channels: 2 },
  { id: "ost_07_turning_of_the_eight_moons", filename: "ost_07_turning_of_the_eight_moons.mp3", loop: true, measured_lufs: -16.4, target_lufs: -16.4, true_peak_dbtp: -2.3, sample_rate_hz: 48000, channels: 2 },
  { id: "ost_08_astral_midnight", filename: "ost_08_astral_midnight.mp3", loop: true, measured_lufs: -16.6, target_lufs: -16.6, true_peak_dbtp: -2.7, sample_rate_hz: 48000, channels: 2 },
  { id: "ost_09_ripples_at_the_edge_of_sleep", filename: "ost_09_ripples_at_the_edge_of_sleep.mp3", loop: true, measured_lufs: -15.1, target_lufs: -15.1, true_peak_dbtp: -1.7, sample_rate_hz: 48000, channels: 2 },
  { id: "ost_10_silver_dawn", filename: "ost_10_silver_dawn.mp3", loop: false, measured_lufs: -15.4, target_lufs: -15.4, true_peak_dbtp: -2.1, sample_rate_hz: 48000, channels: 2 },
];

const BUILTIN_SFX_CUES = [
  { id: "amb_cave_depths", filename: "amb_cave_depths.mp3", category: "ambience", kind: "sfx", loop: true, spatial: false, target_lufs: -24, measured_lufs: -24.57, true_peak_dbtp: -11.36, sample_rate_hz: 48000, channels: 2 },
  { id: "amb_shrine_hum", filename: "amb_shrine_hum.mp3", category: "ambience", kind: "sfx", loop: true, spatial: true, target_lufs: -24, measured_lufs: -24.68, true_peak_dbtp: -14.4, sample_rate_hz: 48000, channels: 1 },
  { id: "amb_wind_meadow", filename: "amb_wind_meadow.mp3", category: "ambience", kind: "sfx", loop: true, spatial: false, target_lufs: -24, measured_lufs: -25.04, true_peak_dbtp: -13.48, sample_rate_hz: 48000, channels: 2 },
  { id: "chest_open", filename: "chest_open.mp3", category: "container", kind: "sfx", loop: false, spatial: false, target_lufs: -16, measured_lufs: -21.8, true_peak_dbtp: -2.91, sample_rate_hz: 48000, channels: 1 },
  { id: "combat_glance", filename: "combat_glance.mp3", category: "combat", kind: "sfx", loop: false, spatial: false, target_lufs: -15, measured_lufs: -16.6, true_peak_dbtp: -2.74, sample_rate_hz: 48000, channels: 1 },
  { id: "combat_swing", filename: "combat_swing.mp3", category: "combat", kind: "sfx", loop: false, spatial: false, target_lufs: -15, measured_lufs: -17.6, true_peak_dbtp: -2.84, sample_rate_hz: 48000, channels: 1 },
  { id: "craft_anvil", filename: "craft_anvil.mp3", category: "crafting", kind: "sfx", loop: false, spatial: false, target_lufs: -15, measured_lufs: -26.55, true_peak_dbtp: -2.92, sample_rate_hz: 48000, channels: 1 },
  { id: "eat_food", filename: "eat_food.mp3", category: "survival", kind: "sfx", loop: false, spatial: false, target_lufs: -16, measured_lufs: -24.21, true_peak_dbtp: -2.83, sample_rate_hz: 48000, channels: 1 },
  { id: "hurt_impact", filename: "hurt_impact.mp3", category: "combat", kind: "sfx", loop: false, spatial: false, target_lufs: -14, measured_lufs: -17.4, true_peak_dbtp: -2.68, sample_rate_hz: 48000, channels: 1 },
  { id: "mine_crystal", filename: "mine_crystal.mp3", category: "mining", kind: "sfx", loop: false, spatial: false, target_lufs: -15, measured_lufs: -17.35, true_peak_dbtp: -2.91, sample_rate_hz: 48000, channels: 1 },
  { id: "mine_stone", filename: "mine_stone.mp3", category: "mining", kind: "sfx", loop: false, spatial: false, target_lufs: -15, measured_lufs: -18.55, true_peak_dbtp: -2.8, sample_rate_hz: 48000, channels: 1 },
  { id: "mine_wood", filename: "mine_wood.mp3", category: "mining", kind: "sfx", loop: false, spatial: false, target_lufs: -15, measured_lufs: -21.6, true_peak_dbtp: -2.8, sample_rate_hz: 48000, channels: 1 },
  { id: "mob_slime", filename: "mob_slime.mp3", category: "mob", kind: "sfx", loop: false, spatial: true, target_lufs: -16, measured_lufs: -28.1, true_peak_dbtp: -3.56, sample_rate_hz: 48000, channels: 1 },
  { id: "mob_stalker", filename: "mob_stalker.mp3", category: "mob", kind: "sfx", loop: false, spatial: true, target_lufs: -15, measured_lufs: -15.51, true_peak_dbtp: -2.86, sample_rate_hz: 48000, channels: 1 },
  { id: "music_astral_midnight", filename: "music_astral_midnight.mp3", category: "music", kind: "music", loop: true, spatial: false, target_lufs: -22, measured_lufs: -22.19, true_peak_dbtp: -9.96, sample_rate_hz: 48000, channels: 2 },
  { id: "music_day_meadow", filename: "music_day_meadow.mp3", category: "music", kind: "music", loop: true, spatial: false, target_lufs: -22, measured_lufs: -24.11, true_peak_dbtp: -7.81, sample_rate_hz: 48000, channels: 2 },
  { id: "place_block", filename: "place_block.mp3", category: "building", kind: "sfx", loop: false, spatial: false, target_lufs: -16, measured_lufs: -21.7, true_peak_dbtp: -2.7, sample_rate_hz: 48000, channels: 1 },
  { id: "shrine_chime", filename: "shrine_chime.mp3", category: "world", kind: "sfx", loop: false, spatial: false, target_lufs: -16, measured_lufs: -16.46, true_peak_dbtp: -6.82, sample_rate_hz: 48000, channels: 1 },
  { id: "smelt_fire", filename: "smelt_fire.mp3", category: "crafting", kind: "sfx", loop: false, spatial: false, target_lufs: -16, measured_lufs: -17.72, true_peak_dbtp: -2.87, sample_rate_hz: 48000, channels: 1 },
  { id: "splash_water", filename: "splash_water.mp3", category: "movement", kind: "sfx", loop: false, spatial: false, target_lufs: -15, measured_lufs: -19.81, true_peak_dbtp: -2.75, sample_rate_hz: 48000, channels: 1 },
  { id: "stalker_telegraph", filename: "stalker_telegraph.mp3", category: "mob", kind: "sfx", loop: false, spatial: true, target_lufs: -15, measured_lufs: -15.57, true_peak_dbtp: -2.75, sample_rate_hz: 48000, channels: 1 },
  { id: "step_grass", filename: "step_grass.mp3", category: "footstep", kind: "sfx", loop: false, spatial: false, target_lufs: -20, measured_lufs: -19.5, true_peak_dbtp: -2.81, sample_rate_hz: 48000, channels: 1 },
  { id: "step_sand", filename: "step_sand.mp3", category: "footstep", kind: "sfx", loop: false, spatial: false, target_lufs: -20, measured_lufs: -16.8, true_peak_dbtp: -3.01, sample_rate_hz: 48000, channels: 1 },
  { id: "step_stone", filename: "step_stone.mp3", category: "footstep", kind: "sfx", loop: false, spatial: false, target_lufs: -20, measured_lufs: -19.4, true_peak_dbtp: -2.89, sample_rate_hz: 48000, channels: 1 },
  { id: "step_water", filename: "step_water.mp3", category: "footstep", kind: "sfx", loop: false, spatial: false, target_lufs: -20, measured_lufs: -22.5, true_peak_dbtp: -2.93, sample_rate_hz: 48000, channels: 1 },
  { id: "ui_click", filename: "ui_click.mp3", category: "ui", kind: "sfx", loop: false, spatial: false, target_lufs: -18, measured_lufs: -24.9, true_peak_dbtp: -3.06, sample_rate_hz: 48000, channels: 1 },
];

const FALLBACK_TONE_BY_CUE = {
  ui_click: { startHz: 540, endHz: 660, durationSec: 0.04, amplitude: 0.07, waveform: "sine" },
  craft_anvil: { startHz: 740, endHz: 980, durationSec: 0.14, amplitude: 0.10, waveform: "triangle" },
  shrine_chime: { startHz: 880, endHz: 1320, durationSec: 0.28, amplitude: 0.08, waveform: "sine" },
  mine_crystal: { startHz: 1200, endHz: 1760, durationSec: 0.16, amplitude: 0.11, waveform: "triangle" },
  mine_wood: { startHz: 220, endHz: 120, durationSec: 0.08, amplitude: 0.12, waveform: "triangle" },
  mine_stone: { startHz: 185, endHz: 85, durationSec: 0.09, amplitude: 0.12, waveform: "triangle" },
  place_block: { startHz: 190, endHz: 260, durationSec: 0.06, amplitude: 0.10, waveform: "triangle" },
  combat_swing: { startHz: 480, endHz: 170, durationSec: 0.11, amplitude: 0.13, waveform: "triangle" },
  combat_glance: { startHz: 960, endHz: 620, durationSec: 0.10, amplitude: 0.12, waveform: "sawtooth" },
  hurt_impact: { startHz: 135, endHz: 52, durationSec: 0.13, amplitude: 0.16, waveform: "triangle" },
  eat_food: { startHz: 380, endHz: 260, durationSec: 0.09, amplitude: 0.08, waveform: "triangle" },
  chest_open: { startHz: 260, endHz: 190, durationSec: 0.12, amplitude: 0.09, waveform: "triangle" },
  smelt_fire: { startHz: 240, endHz: 360, durationSec: 0.16, amplitude: 0.08, waveform: "triangle" },
  splash_water: { startHz: 310, endHz: 140, durationSec: 0.18, amplitude: 0.10, waveform: "triangle" },
  mob_slime: { startHz: 290, endHz: 420, durationSec: 0.14, amplitude: 0.10, waveform: "sine" },
  mob_stalker: { startHz: 210, endHz: 120, durationSec: 0.22, amplitude: 0.11, waveform: "sawtooth" },
  stalker_telegraph: { startHz: 260, endHz: 620, durationSec: 0.28, amplitude: 0.12, waveform: "sawtooth" },
  step_grass: { startHz: 170, endHz: 95, durationSec: 0.065, amplitude: 0.11, waveform: "triangle" },
  step_stone: { startHz: 240, endHz: 115, durationSec: 0.06, amplitude: 0.11, waveform: "triangle" },
  step_sand: { startHz: 210, endHz: 130, durationSec: 0.07, amplitude: 0.10, waveform: "triangle" },
  step_water: { startHz: 340, endHz: 165, durationSec: 0.08, amplitude: 0.11, waveform: "sine" },
  amb_wind_meadow: { startHz: 260, endHz: 220, durationSec: 0.25, amplitude: 0.04, waveform: "sine" },
  amb_cave_depths: { startHz: 92, endHz: 78, durationSec: 0.25, amplitude: 0.04, waveform: "sine" },
  amb_shrine_hum: { startHz: 196, endHz: 196, durationSec: 0.25, amplitude: 0.04, waveform: "sine" },
  music_day_meadow: { startHz: 293.66, endHz: 329.63, durationSec: 0.25, amplitude: 0.04, waveform: "sine" },
  music_astral_midnight: { startHz: 220.0, endHz: 196.0, durationSec: 0.25, amplitude: 0.04, waveform: "sine" },
};

const FALLBACK_TONE_BY_CATEGORY = {
  footstep: { startHz: 185, endHz: 100, durationSec: 0.065, amplitude: 0.11, waveform: "triangle" },
  combat: { startHz: 320, endHz: 120, durationSec: 0.12, amplitude: 0.14, waveform: "triangle" },
  mining: { startHz: 200, endHz: 95, durationSec: 0.09, amplitude: 0.12, waveform: "triangle" },
  building: { startHz: 190, endHz: 260, durationSec: 0.06, amplitude: 0.10, waveform: "triangle" },
  crafting: { startHz: 680, endHz: 900, durationSec: 0.14, amplitude: 0.09, waveform: "triangle" },
  container: { startHz: 260, endHz: 190, durationSec: 0.12, amplitude: 0.09, waveform: "triangle" },
  movement: { startHz: 300, endHz: 150, durationSec: 0.15, amplitude: 0.10, waveform: "triangle" },
  survival: { startHz: 360, endHz: 250, durationSec: 0.09, amplitude: 0.08, waveform: "triangle" },
  mob: { startHz: 250, endHz: 420, durationSec: 0.18, amplitude: 0.11, waveform: "sawtooth" },
  world: { startHz: 880, endHz: 1320, durationSec: 0.25, amplitude: 0.08, waveform: "sine" },
  ui: { startHz: 540, endHz: 660, durationSec: 0.04, amplitude: 0.07, waveform: "sine" },
  ambience: { startHz: 196, endHz: 196, durationSec: 0.22, amplitude: 0.04, waveform: "sine" },
  music: { startHz: 261.63, endHz: 293.66, durationSec: 0.22, amplitude: 0.04, waveform: "sine" },
  item: { startHz: 460, endHz: 680, durationSec: 0.09, amplitude: 0.08, waveform: "sine" },
  vfx: { startHz: 520, endHz: 840, durationSec: 0.18, amplitude: 0.09, waveform: "sine" },
  stinger: { startHz: 440, endHz: 660, durationSec: 0.28, amplitude: 0.08, waveform: "sine" },
  creature: { startHz: 250, endHz: 390, durationSec: 0.16, amplitude: 0.10, waveform: "sawtooth" },
};

const SFX_V3_CATEGORY_MAX_VOICES = {
  ui: 2,
  stinger: 1,
  footstep: 2,
  mining: 2,
  building: 2,
  crafting: 2,
  item: 2,
  survival: 2,
  combat: 3,
  world: 3,
  ambience: 4,
  vfx: 3,
  creature: 4,
};

const SFX_V3_ENV_ALIASES = {
  "env.wind": "amb.bed.moonmeadow",
  "env.wind_gust": "amb.emitter.wind_gust",
  "env.cave": "amb.bed.cave_depths",
  "env.cave_drip": "amb.emitter.cave_drip",
  "env.forest": "amb.bed.silverpine",
  "env.canyon": "amb.bed.starlight_canyon",
  "env.rain": "amb.weather.rain",
  "env.river": "amb.water.river",
  "env.water": "amb.water.river",
  "env.shrine": "amb.shrine.hum",
  "env.day": "amb.layer.day",
  "env.crickets": "amb.emitter.crickets",
  "env.leaves": "amb.emitter.leaves_rustle",
  "env.owl": "amb.emitter.owl_far",
  "env.chimes": "amb.emitter.wind_chimes",
  "env.horizon": "amb.horizon.far_air",
  "combat_contact": "fx.combat.contact",
  "combat_hit": "fx.combat.contact",
  "melee_hit": "fx.combat.contact",
  "melee_contact": "fx.combat.contact",
  "combat_critical": "fx.combat.critical",
  "combat_crit": "fx.combat.critical",
  "combat_hand_swing": "fx.combat.hand_swing",
  "combat_tool_swing": "fx.combat.tool_swing",
  "stinger_dawn": "dir.stinger.dawn",
  "stinger_dusk": "dir.stinger.dusk",
  "stinger_full_moon": "dir.stinger.full_moon",
  "stinger_new_moon": "dir.stinger.new_moon",
  "stinger_phase_change": "dir.stinger.phase_change",
  "stinger_death": "dir.stinger.death",
  "stinger_respawn": "dir.stinger.respawn",
};

function resolveSfxV3CueId(rawId, cuesMap) {
  if (!rawId || typeof rawId !== "string" || !cuesMap || cuesMap.size === 0) return null;
  const id = rawId.trim();
  if (!id) return null;
  if (cuesMap.has(id)) return id;
  if (Object.prototype.hasOwnProperty.call(SFX_V3_ENV_ALIASES, id)) {
    const mapped = SFX_V3_ENV_ALIASES[id];
    if (cuesMap.has(mapped)) return mapped;
  }
  const dot = id.indexOf(".");
  if (dot > 0) {
    const head = id.slice(0, dot);
    const rest = id.slice(dot + 1);
    const candidates = [];
    if (head === "moonglow") candidates.push(`amb.moonglow.${rest}`);
    else if (head === "forge") candidates.push(`act.forge.${rest}`);
    else if (head === "conduit") candidates.push(`act.conduit.${rest}`);
    else if (head === "env") candidates.push(`amb.${rest}`, `amb.bed.${rest}`, `amb.emitter.${rest}`, `amb.weather.${rest}`, `amb.water.${rest}`);
    else if (head === "ui") candidates.push(`dir.ui.${rest}`);
    else if (head === "stinger") candidates.push(`dir.stinger.${rest}`);
    else if (head === "combat") candidates.push(`fx.combat.${rest}`);
    else if (head === "lunar") candidates.push(`fx.lunar.${rest}`);
    else if (head === "solar") candidates.push(`fx.solar.${rest}`);
    else if (head === "water") candidates.push(`fx.water.${rest}`, `amb.water.${rest}`);
    else if (head === "shrine") candidates.push(`amb.shrine.${rest}`, `fx.shrine.${rest}`);
    else if (head === "crystal") candidates.push(`amb.crystal.${rest}`, `fx.crystal.${rest}`);
    else if (head === "moonlit_door") candidates.push(`act.moonlit_door.${rest}`);
    else if (head === "lamp") candidates.push(`act.lamp.${rest}`);
    else if (head === "attune") candidates.push(`act.attune.${rest}`);
    else if (head === "door") candidates.push(`act.door.${rest}`);
    for (const cand of candidates) {
      if (cuesMap.has(cand)) return cand;
    }
  }
  return null;
}

function isFiniteInBounds(v) {
  return typeof v === "number" && Number.isFinite(v) && Math.abs(v) <= WORLD_COORD_LIMIT;
}

function validatePannerConfig(cfg) {
  if (!cfg || !isFiniteInBounds(cfg.x) || !isFiniteInBounds(cfg.y) || !isFiniteInBounds(cfg.z)) return null;
  const refDistance = Number.isFinite(cfg.refDistance) ? cfg.refDistance : 4.5;
  const maxDistance = Number.isFinite(cfg.maxDistance) ? cfg.maxDistance : 48.0;
  const rolloffFactor = Number.isFinite(cfg.rolloffFactor) ? cfg.rolloffFactor : 0.85;
  if (!(refDistance > 0 && refDistance < maxDistance && rolloffFactor >= 0)) return null;
  return { x: cfg.x, y: cfg.y, z: cfg.z, refDistance, maxDistance, rolloffFactor };
}

function normalizeUnitOrientation(fx, fy, fz, ux, uy, uz) {
  const fl = Math.hypot(fx, fy, fz);
  const ul = Math.hypot(ux, uy, uz);
  if (!(fl > 1e-5 && ul > 1e-5 && Number.isFinite(fl) && Number.isFinite(ul))) return null;
  const nfx = fx / fl, nfy = fy / fl, nfz = fz / fl;
  const nux = ux / ul, nuy = uy / ul, nuz = uz / ul;
  const cx = nfy * nuz - nfz * nuy;
  const cy = nfz * nux - nfx * nuz;
  const cz = nfx * nuy - nfy * nux;
  if (Math.hypot(cx, cy, cz) <= 1e-3) return null;
  return [nfx, nfy, nfz, nux, nuy, nuz];
}

async function loadAudioAsset(url, read, timeoutMs = OST_MANIFEST_DEADLINE_MS) {
  for (let attempt = 0; ; attempt++) {
    try {
      const response = await fetch(url, { signal: globalThis.AbortSignal?.timeout?.(timeoutMs) });
      if (response.ok) return await read(response);
      const retryable = response.status >= 500 || response.status === 408 || response.status === 429;
      throw Object.assign(new Error(`HTTP ${response.status}`), { retryable, status: response.status });
    } catch (error) {
      const noRetry = error?.retryable === false || error?.name === "TimeoutError" || error?.name === "AbortError";
      if (attempt === 1 || noRetry) throw error;
      await new Promise((resolve) => setTimeout(resolve, 400));
    }
  }
}

function isCrossOriginUrl(url) {
  try {
    if (typeof window === "undefined" || !window.location?.href) return false;
    return new URL(url, window.location.href).origin !== window.location.origin;
  } catch {
    return false;
  }
}

function createUnroutedDeck(name) {
  const el = typeof Audio === "function" ? new Audio() : null;
  if (el) {
    el.preload = "auto";
    el.volume = 0.0;
    el.muted = false;
  }
  return {
    name,
    el,
    state: "Empty",
    trackId: "",
    attemptId: 0,
    trim: 0.6,
    looping: true,
    started: false,
    weight: 0.0,
    loadTimer: null,
    stallTimer: null,
    lastObservedTime: 0,
    cleanupListeners: null,
  };
}

export class SoundMixer {
  constructor(baseUrl = "./audio") {
    this.baseUrl = baseUrl.replace(/\/$/, "");
    this.ctx = this.underwaterFilter = this.compressor = this.masterGain = this._meterBuf = null;
    this.buses = { music: null, ambience: null, sfx: null };
    this.analysers = { master: null, music: null, ambience: null, sfx: null };
    this.manifestSchema = "selunecraft-audio-manifest/2";
    this.manifestPromise = this.decodePromise = this.ostPromise = this.ostAlbumPromise = null;
    this.manifestLoaded = false;
    this.procWindStarted = false;
    this.procShrineStarted = false;

    // Closed 26-cue registry
    this.cueMeta = new Map();
    this.cueGains = new Map();
    this._kernelCueTrim = new Map();
    this.buffers = new Map();
    this.bufferUrlKey = new Map();
    this.inFlightDecodes = new Set();
    this.failedDecodeIds = new Set();
    this._decodeWorkersActive = 0;
    this._decodeQueue = [];
    this._decodeQueuedIds = new Set();
    this._legacyDeferTimer = null;

    this.musicNodes = { day: null, night: null };
    this.ambienceNodes = { wind: null, cave: null, shrine: null };
    this.longNoiseBuffer = this.procWindGain = this.procShrineGain = null;

    // OST dual-deck unrouted state (zero routed nodes, zero full-track OST decodes)
    this.ostAlbum = { title: INIT.ost.title, subtitle: INIT.ost.subtitle, tracks: [] };
    this.ostTrackMap = new Map();
    this.ostManifestCues = new Map();
    this._builtinOstCatalog = new Map();
    this._ostManifestState = "Idle"; // Idle | Pending | Ready | Error
    this._ostAlbumState = "Idle";    // Idle | Pending | Ready | Error
    this.ostManifestFailed = false;
    this._ostManifestFetchSeq = 0;

    this._ostDecks = [createUnroutedDeck("deckA"), createUnroutedDeck("deckB")];
    this._ostActiveDeck = null;
    this._ostStandbyDeck = null;
    this._ostFadingOutDeck = null;
    this._ostCrossfade = null;
    this._ostAnimHandle = null;
    this._ostAnimIsRaf = false;

    this._ostAttemptSeq = 0;
    this._ostPendingAttemptId = 0;
    this._ostDirectorAttemptId = 0;
    this._ostWantsMusic = false;
    this._userActivationSeen = false;
    this._reducedCtxRunning = false;
    this._reducedDeckPlaying = false;
    this._ostRouteStatus = "Off"; // Off | Mute | NeedsGesture | Loading | Probing | DirectUnverified | Verified | Retry
    this._headroomPlan = { ...INITIAL_HEADROOM };
    this.ostDesiredTrack = null;
    this.ostBlockedTrackId = null;
    this._ostStandbyFailedTrackId = null;
    this._ostStandbyError = null;
    this.ostFailedTrackId = null;
    this.ostRetryCounts = new Map();
    this.ostRetryTimer = null;
    this._ostSwitchCount = 0;
    this._ostSwitchTimestamps = [];
    this._ostActiveIdsSeen = new Set();
    this._ostCrossfadeHistory = [];
    this._ostFullTrackDecodes = 0;
    this._ostRoutedNodes = 0;

    // Event-driven -3.0 dB non-stacking OST ducking
    this._duckCurrentDb = 0.0;
    this._duckPeakDb = 0.0;
    this._duckLastHoldDb = 0.0;
    this._duckPhase = "idle"; // idle | attack | hold | release
    this._duckPhaseStartMs = 0;
    this._duckStartDb = 0.0;

    // Independent SFX readiness, single MoonBit-owned SFX queue & polyphony-bounded voices
    this._sfxPendingPayloads = new Map();
    this._sfxQueueLen = 0;
    this._activeSfxVoices = new Set();
    this._sfxSeq = 0;
    this._sfxEpoch = 1;
    this._sfxDroppedCount = 0;
    this._sfxExpiredCount = 0;
    this._sfxDecodedPlays = 0;
    this._sfxFallbackPlays = 0;
    this._sfxUnknownCues = 0;
    this._sfxLocalEventsPlayed = 0;
    this._sfxLastCue = "";
    this._sfxDispositions = [];

    // Additive v3 mastered SFX catalog (206 cues, 554 variants; lazy-decoded, non-repeating)
    this.sfxV3Schema = "selunecraft-sfx-v3-manifest/1";
    this.sfxV3Promise = null;
    this.sfxV3Loaded = false;
    this._sfxV3ManifestRetries = 0;
    this._sfxV3ManifestRetryTimer = null;
    this.sfxV3Cues = new Map();
    this.sfxV3Replaces = new Map();
    this.sfxV3Buffers = new Map();
    this.sfxV3InFlight = new Map();
    this.sfxV3FailedPaths = new Set();
    this._sfxV3LastVariant = new Map();
    this._sfxV3RoundRobin = new Map();
    this._sfxV3LastPlayedMs = new Map();
    this._sfxV3ActiveByCue = new Map();
    this._sfxV3ActiveByCat = new Map();
    this._sfxV3DecodedPlays = 0;
    this._sfxV3FallbackPlays = 0;
    this._sfxV3CooldownSkips = 0;
    this._sfxV3PolyphonySkips = 0;
    this._sfxV3LastCue = "";
    this._sfxV3LastVariantPath = "";

    this._resumeInFlight = null;
    this._lastResumeAt = 0;
    this._resumeAttempts = 0;
    this._lastListenerPose = null;
    this._cachedListenerPose = null;
    this._listenerWrites = 0;
    this._listenerInitialized = false;
    this._listenerPoseValid = false;
    this._invalidListenerPoseCount = 0;
    this._listenerFrame = 0;
    this._listenerEpoch = 1;
    this._currentFrame = 0;
    this._currentEpoch = 1;
    this._listenerOrderViolations = 0;
    this._invalidSpatialDegrades = 0;
    this.lastError = "";
    this._lastVol = { master: 1.0, music: 0.75, ambience: 0.80, sfx: 0.90 };

    this._seedBuiltinSfxManifest();
    this._seedBuiltinOstManifest();
    if (typeof window !== "undefined") {
      // Read-only telemetry snapshot; zero production fault/mutation hooks exist (`SOL-R1-07`).
      window.__selunecraftAudioDebug = () => this.getDebugInfo();
    }
    this.preloadManifest();
    this.preloadOstAlbum();
    this.preloadSfxV3Manifest();
  }

  get ostDirectMode() { return false; }
  get muted() { return this._info().muted; }

  _info() { return JSON.parse(mc_audio_ost_cmd("info", "", 0, false, 0)); }

  _reduceAudioEvent(eventKind, eventAttempt = this._ostAttemptSeq) {
    const bits = mc_audio_reduce_event(
      this._ostAttemptSeq | 0,
      eventAttempt | 0,
      Boolean(this._reducedCtxRunning),
      Boolean(this._reducedDeckPlaying),
      eventKind | 0,
    );
    const applied = Boolean(bits & 4);
    if (applied) {
      this._reducedCtxRunning = Boolean(bits & 1);
      this._reducedDeckPlaying = Boolean(bits & 2);
    }
    return {
      ctxRunning: this._reducedCtxRunning,
      deckPlaying: this._reducedDeckPlaying,
      applied,
    };
  }

  _nextPhaseOnDeadline(phaseName, elapsedMs, deadlineMs, retriesUsed = 0) {
    const info = this._info();
    const curCode = PHASE_CODE[phaseName] ?? 1;
    const nextCode = mc_audio_next_action(
      curCode | 0,
      Math.max(0, Math.round(elapsedMs)) | 0,
      Math.max(0, Math.round(deadlineMs)) | 0,
      Boolean(info.muted),
      Math.max(0, retriesUsed | 0),
      MAX_OST_RETRIES | 0,
    );
    return PHASE_FROM_CODE[nextCode] || "NeedsGesture";
  }

  _recordError(tag, err) {
    const msg = err?.name ? `${err.name}: ${err.message || ""}` : String(err || "unknown");
    this.lastError = `${tag}: ${msg}`.trim();
  }

  _seedBuiltinSfxManifest() {
    for (const c of BUILTIN_SFX_CUES) {
      const spatial = SPATIAL_REMOTE_CUES.has(c.id);
      const meas = Number.isFinite(c.measured_lufs) ? c.measured_lufs : c.target_lufs;
      const tp = Number.isFinite(c.true_peak_dbtp) ? c.true_peak_dbtp : -2.8;
      const trim = mc_audio_register_cue_lufs(
        c.id, c.filename, c.category, c.kind, Boolean(c.loop), spatial,
        c.target_lufs, meas, tp,
      );
      this.cueMeta.set(c.id, { ...c, spatial });
      this.cueGains.set(c.id, trim);
      this._kernelCueTrim.set(c.id, trim);
    }
  }

  _seedBuiltinOstManifest() {
    for (const c of BUILTIN_OST_CUES) {
      this._builtinOstCatalog.set(c.id, c);
      if (!this.ostManifestCues.has(c.id)) {
        this.ostManifestCues.set(c.id, c);
      }
      mc_audio_ost_cmd("mark_rendered", c.id, 0, false, c.measured_lufs ?? c.target_lufs);
    }
  }

  _getOstCatalogEntry(trackId, allowBuiltin = false) {
    if (this._ostManifestState === "Ready" && this.ostManifestCues.has(trackId)) {
      return this.ostManifestCues.get(trackId);
    }
    if (allowBuiltin && this._ostManifestState !== "Error") {
      return this.ostManifestCues.get(trackId) || this._builtinOstCatalog.get(trackId) || null;
    }
    return this.ostManifestCues.get(trackId) || null;
  }

  _computeOstTrackTrim(trackId, kernelTrim = null) {
    if (Number.isFinite(kernelTrim) && kernelTrim > 0) {
      return clamp(kernelTrim, 0.25, 0.95);
    }
    const meta = this.ostManifestCues.get(trackId) || this._builtinOstCatalog.get(trackId);
    if (meta) {
      const meas = meta.measured_lufs ?? meta.integrated_lufs ?? meta.target_lufs ?? -16.5;
      if (Number.isFinite(meas)) {
        // Aligned with OstPlaylistState::ost_lufs_to_trim_gain (-21.0 ref * 0.92, clamped [0.35, 1.15])
        const deltaDb = clamp(-21.0 - meas, -15.0, 6.0);
        return clamp(Math.pow(10, deltaDb / 20) * 0.92, 0.35, 0.95);
      }
    }
    return 0.65;
  }

  _computeOstSteadyVolume(trim = 0.6) {
    const info = this._info();
    if (info.muted) return 0;
    const v = info.volumes || this._lastVol;
    const m = clamp(typeof v.master === "number" ? v.master : this._lastVol.master, 0, 1);
    const mu = clamp(typeof v.music === "number" ? v.music : this._lastVol.music, 0, 1);
    if (m <= 0 || mu <= 0) return 0;
    const maxDirect = Number.isFinite(this._headroomPlan?.directOstMaxVolume)
      ? this._headroomPlan.directOstMaxVolume
      : 0.28;
    return clamp(m * mu * clamp(trim, 0.25, 0.95) * 0.72, 0, maxDirect);
  }

  _countLiveVoices() {
    let n = 0;
    for (const d of this._ostDecks) {
      if (d.el && !d.el.paused && !d.el.ended && d.state !== "Empty" && d.state !== "Retired") {
        n++;
      }
    }
    return n;
  }

  _isDeckActivelyPlaying(deck) {
    const el = deck?.el;
    return Boolean(
      deck && el && deck.started && !el.paused && !el.ended &&
      (deck.state === "Playing" || deck.state === "FadingOut") &&
      (el.readyState >= 2 || el.currentTime > 0)
    );
  }

  _isOstDeckActivelyPlaying() {
    return Boolean(this._reducedDeckPlaying && this._isDeckActivelyPlaying(this._ostActiveDeck));
  }

  _ostOwnsMusicBus() {
    return this._isOstDeckActivelyPlaying() || Boolean(this._ostStandbyDeck) ||
      (this._ostWantsMusic && this._ostManifestState !== "Error" && !this.ostFailedTrackId);
  }

  isAudioRunning() {
    return Boolean(this._reducedCtxRunning && this.ctx && this.ctx.state === "running");
  }

  _isSfxReady() {
    return Boolean(this._reducedCtxRunning && this.ctx && this.ctx.state === "running" && this.buses.sfx && this.compressor && this.masterGain);
  }

  _isEnableReachable() {
    const i = this._info();
    const v = i.volumes || this._lastVol;
    const wants = Boolean(this._ostWantsMusic || ((v.master ?? 1) > 0 && (v.music ?? 0.75) > 0));
    const effMuted = Boolean(i.muted || (v.master ?? 1) <= 0 || (v.music ?? 0.75) <= 0);
    const statusCode = PHASE_CODE[this._ostRouteStatus] ?? 1;
    const hasQualifiedSignal = Boolean(
      this._ostRouteStatus === "Verified" && this._rms(this.analysers.music) > 0.0005,
    );
    return Boolean(mc_audio_prompt_visible(wants, effMuted, statusCode | 0, hasQualifiedSignal));
  }

  _recomputeOstStatus() {
    const i = this._info();
    const v = i.volumes || this._lastVol;
    if (i.muted) {
      this._ostRouteStatus = "Mute";
      return this._ostRouteStatus;
    }
    if ((v.master ?? 1) <= 0 || (v.music ?? 0.75) <= 0 || !this._ostWantsMusic) {
      this._ostRouteStatus = "Off";
      return this._ostRouteStatus;
    }
    if (this._ostManifestState === "Error" || this.ostManifestFailed) {
      this._ostRouteStatus = "Retry";
      return this._ostRouteStatus;
    }
    if (this._isOstDeckActivelyPlaying()) {
      this._ostRouteStatus = "DirectUnverified";
      return this._ostRouteStatus;
    }
    if (this._ostStandbyDeck || this._ostManifestState === "Pending") {
      this._ostRouteStatus = "Loading";
      return this._ostRouteStatus;
    }
    if (this.ostFailedTrackId && this.ostDesiredTrack?.trackId === this.ostFailedTrackId) {
      this._ostRouteStatus = "Retry";
      return this._ostRouteStatus;
    }
    if (this.ostBlockedTrackId && this.ostDesiredTrack?.trackId === this.ostBlockedTrackId) {
      this._ostRouteStatus = "NeedsGesture";
      return this._ostRouteStatus;
    }
    this._ostRouteStatus = "NeedsGesture";
    return this._ostRouteStatus;
  }

  _applyDeckVolumes() {
    const info = this._info();
    const muted = Boolean(info.muted);
    const duckLinear = Math.pow(10, clamp(this._duckCurrentDb, DUCK_DEPTH_DB, 0.0) / 20);
    const maxDirect = Number.isFinite(this._headroomPlan?.directOstMaxVolume)
      ? this._headroomPlan.directOstMaxVolume
      : 0.28;
    for (const d of this._ostDecks) {
      if (!d.el) continue;
      if (d.state === "Empty" || d.state === "Retired") {
        d.el.volume = 0;
        continue;
      }
      // Steady volume is strictly <= maxDirect (0.28) BEFORE equal-power weight multiplication so
      // two overlapping crossfade decks satisfy deckA + deckB <= maxDirect * sqrt(2) (`SOL-R1-02`).
      const steady = clamp(this._computeOstSteadyVolume(d.trim), 0, maxDirect);
      const w = clamp(d.weight, 0, 1);
      const vol = muted || steady <= 0 ? 0 : clamp(steady * w * duckLinear, 0, maxDirect);
      d.el.muted = muted || steady <= 0;
      try { d.el.volume = vol; } catch {}
    }
  }

  _scheduleOstAnimation() {
    if (this._ostAnimHandle !== null) return;
    const step = () => {
      this._ostAnimHandle = null;
      const tNow = nowPerfMs();
      let needMore = false;

      // 1. Advance active equal-power crossfade using MoonBit proved mc_audio_fade_weights
      if (this._ostCrossfade) {
        const cf = this._ostCrossfade;
        const p = clamp((tNow - cf.startMs) / Math.max(1, cf.durationMs), 0, 1);
        const weights = mc_audio_fade_weights(p);
        const wOut = Number.isFinite(weights?.[0]) ? weights[0] : Math.cos(p * Math.PI * 0.5);
        const wIn = Number.isFinite(weights?.[1]) ? weights[1] : Math.sin(p * Math.PI * 0.5);
        if (cf.inDeck) cf.inDeck.weight = wIn;
        if (cf.outDeck) cf.outDeck.weight = wOut;
        if (p >= 1) {
          if (cf.inDeck) cf.inDeck.weight = 1.0;
          const out = cf.outDeck;
          if (cf.historyEntry) cf.historyEntry.endPerfMs = Math.round(tNow);
          this._ostCrossfade = null;
          if (out && out !== this._ostActiveDeck) {
            this._retireDeck(out);
          }
          if (this._ostFadingOutDeck === out) this._ostFadingOutDeck = null;
        } else {
          needMore = true;
        }
      }

      // 2. Advance event-driven -3.0 dB non-stacking OST ducking
      if (this._duckPhase !== "idle") {
        const elapsed = Math.max(0, tNow - this._duckPhaseStartMs);
        if (this._duckPhase === "attack") {
          const p = clamp(elapsed / DUCK_ATTACK_MS, 0, 1);
          this._duckCurrentDb = this._duckStartDb + (DUCK_DEPTH_DB - this._duckStartDb) * p;
          if (this._duckCurrentDb < this._duckPeakDb) this._duckPeakDb = this._duckCurrentDb;
          if (p >= 1) {
            this._duckCurrentDb = DUCK_DEPTH_DB;
            this._duckPeakDb = DUCK_DEPTH_DB;
            this._duckLastHoldDb = DUCK_DEPTH_DB;
            this._duckPhase = "hold";
            this._duckPhaseStartMs = tNow;
          }
          needMore = true;
        } else if (this._duckPhase === "hold") {
          this._duckCurrentDb = DUCK_DEPTH_DB;
          this._duckPeakDb = DUCK_DEPTH_DB;
          this._duckLastHoldDb = DUCK_DEPTH_DB;
          if (elapsed >= DUCK_HOLD_MS) {
            this._duckPhase = "release";
            this._duckPhaseStartMs = tNow;
            this._duckStartDb = DUCK_DEPTH_DB;
          }
          needMore = true;
        } else if (this._duckPhase === "release") {
          const p = clamp(elapsed / DUCK_RELEASE_MS, 0, 1);
          this._duckCurrentDb = this._duckStartDb * (1 - p);
          if (p >= 1) {
            this._duckCurrentDb = 0.0;
            this._duckPhase = "idle";
          } else {
            needMore = true;
          }
        }
      }

      this._applyDeckVolumes();

      if (needMore) {
        if (typeof requestAnimationFrame === "function" && (typeof document === "undefined" || !document.hidden)) {
          this._ostAnimIsRaf = true;
          this._ostAnimHandle = requestAnimationFrame(step);
        } else {
          this._ostAnimIsRaf = false;
          this._ostAnimHandle = setTimeout(step, 16);
        }
      }
    };

    if (typeof requestAnimationFrame === "function" && (typeof document === "undefined" || !document.hidden)) {
      this._ostAnimIsRaf = true;
      this._ostAnimHandle = requestAnimationFrame(step);
    } else {
      this._ostAnimIsRaf = false;
      this._ostAnimHandle = setTimeout(step, 16);
    }
  }

  _stopOstAnimation() {
    if (this._ostAnimHandle === null) return;
    if (this._ostAnimIsRaf && typeof cancelAnimationFrame === "function") {
      cancelAnimationFrame(this._ostAnimHandle);
    } else {
      clearTimeout(this._ostAnimHandle);
    }
    this._ostAnimHandle = null;
  }

  _triggerOstDuck(duckDb = DUCK_DEPTH_DB) {
    if (!this._isOstDeckActivelyPlaying() && !this._ostFadingOutDeck) return;
    const tNow = nowPerfMs();
    const targetDb = clamp(Number.isFinite(duckDb) ? duckDb : DUCK_DEPTH_DB, -3.5, -2.5);
    if (this._duckPhase === "idle" || this._duckPhase === "release") {
      this._duckStartDb = this._duckCurrentDb;
      this._duckPeakDb = targetDb;
      this._duckLastHoldDb = targetDb;
      this._duckPhase = "attack";
      this._duckPhaseStartMs = tNow;
    } else if (this._duckPhase === "hold") {
      // Non-stacking: stay clamped at -3.0 dB and refresh hold window
      this._duckCurrentDb = targetDb;
      this._duckPeakDb = targetDb;
      this._duckLastHoldDb = targetDb;
      this._duckPhaseStartMs = tNow;
    }
    this._scheduleOstAnimation();
  }

  _clearDeckTimersAndListeners(deck) {
    if (!deck) return;
    if (deck.loadTimer) { clearTimeout(deck.loadTimer); deck.loadTimer = null; }
    if (deck.stallTimer) { clearInterval(deck.stallTimer); deck.stallTimer = null; }
    if (deck.cleanupListeners) {
      try { deck.cleanupListeners(); } catch {}
      deck.cleanupListeners = null;
    }
    if (deck.el) {
      deck.el.onplaying = deck.el.onwaiting = deck.el.onstalled = deck.el.onended = deck.el.onerror = deck.el.oncanplay = null;
    }
  }

  _retireDeck(deck) {
    if (!deck) return;
    this._clearDeckTimersAndListeners(deck);
    deck.weight = 0.0;
    deck.started = false;
    deck.attemptId = 0;
    deck.directorAttemptId = 0;
    deck.stallZeroWindows = 0;
    deck.stallRecoveryTried = false;
    deck.trackId = "";
    deck.state = "Retired";
    if (deck.el) {
      try { deck.el.volume = 0.0; } catch {}
      try { deck.el.pause(); } catch {}
      try {
        deck.el.removeAttribute?.("src");
        if (typeof deck.el.load === "function") deck.el.load();
      } catch {}
    }
  }

  _cancelStandbyDeck() {
    if (!this._ostStandbyDeck) return;
    const d = this._ostStandbyDeck;
    this._ostStandbyDeck = null;
    this._ostPendingAttemptId = 0;
    this._retireDeck(d);
    d.state = "Empty";
  }

  _recordOstSwitch() {
    const tNow = nowPerfMs();
    this._ostSwitchCount++;
    this._ostSwitchTimestamps.push(tNow);
    this._pruneOstSwitches60s(tNow);
  }

  _pruneOstSwitches60s(tNow = nowPerfMs()) {
    const cutoff = tNow - 60000;
    while (this._ostSwitchTimestamps.length > 0 && this._ostSwitchTimestamps[0] < cutoff) {
      this._ostSwitchTimestamps.shift();
    }
    return this._ostSwitchTimestamps.length;
  }

  preloadManifest() {
    if (this.manifestPromise || typeof fetch !== "function") {
      return this.manifestPromise || Promise.resolve(this.cueMeta.size);
    }
    this.manifestPromise = loadAudioAsset(`${this.baseUrl}/manifest.json`, (r) => r.json(), OST_MANIFEST_DEADLINE_MS)
      .then((doc) => {
        this.manifestSchema = doc.schema || "selunecraft-audio-manifest/2";
        const entries = Array.isArray(doc.cues) ? doc.cues : Object.values(doc.cues || {});
        if (entries.length > 0) {
          for (const c of entries) {
            if (!c?.id) continue;
            const fname = c.filename || `${c.id}.mp3`;
            const spatial = SPATIAL_REMOTE_CUES.has(c.id);
            const prevMeta = this.cueMeta.get(c.id) || {};
            const merged = { ...prevMeta, ...c, filename: fname, spatial };
            const meas = Number.isFinite(merged.measured_lufs) ? merged.measured_lufs : (merged.target_lufs ?? -16.0);
            const tp = Number.isFinite(merged.true_peak_dbtp) ? merged.true_peak_dbtp : -2.8;
            const trim = mc_audio_register_cue_lufs(
              c.id, fname, c.category || "sfx", c.kind || "sfx", Boolean(c.loop), spatial,
              merged.target_lufs ?? -16.0, meas, tp,
            );
            this.cueMeta.set(c.id, merged);
            this.cueGains.set(c.id, trim);
            this._kernelCueTrim.set(c.id, trim);
            if (this.bufferUrlKey.get(c.id) && this.bufferUrlKey.get(c.id) !== fname) {
              this.buffers.delete(c.id);
              this.failedDecodeIds.delete(c.id);
            }
          }
        }
        this.manifestLoaded = true;
        if (this.ctx && this.ctx.state !== "closed") this._decodePendingCues();
        return this.cueMeta.size;
      })
      .catch((err) => {
        this._recordError("manifest", err);
        this.manifestPromise = null;
        return this.cueMeta.size;
      });
    return this.manifestPromise;
  }

  preloadSfxV3Manifest() {
    if (this.sfxV3Promise || typeof fetch !== "function") {
      return this.sfxV3Promise || Promise.resolve(this.sfxV3Cues.size);
    }
    if (this._sfxV3ManifestRetryTimer) {
      clearTimeout(this._sfxV3ManifestRetryTimer);
      this._sfxV3ManifestRetryTimer = null;
    }
    this._sfxV3LastPlayedMs.clear();
    this.sfxV3Promise = loadAudioAsset(`${this.baseUrl}/sfx_v3/sfx_v3_manifest.json`, (r) => r.json(), OST_MANIFEST_DEADLINE_MS)
      .then((doc) => {
        if (!doc || typeof doc !== "object") return this.sfxV3Cues.size;
        this.sfxV3Schema = doc.schema || "selunecraft-sfx-v3-manifest/1";
        const entries = Array.isArray(doc.cues) ? doc.cues : Object.values(doc.cues || {});
        for (const c of entries) {
          if (!c?.cue_id || !Array.isArray(c.variants) || c.variants.length === 0) continue;
          this.sfxV3Cues.set(c.cue_id, c);
          if (c.replaces) this.sfxV3Replaces.set(c.replaces, c.cue_id);
        }
        if (doc.replaces_map && typeof doc.replaces_map === "object") {
          for (const [legacyId, v3Id] of Object.entries(doc.replaces_map)) {
            if (legacyId && v3Id && this.sfxV3Cues.has(v3Id)) {
              this.sfxV3Replaces.set(legacyId, v3Id);
            }
          }
        }
        this._sfxV3ManifestRetries = 0;
        this.sfxV3Loaded = true;
        if (this.ctx && this.ctx.state !== "closed") {
          this._preloadCoreSfxV3Takes();
          this._ensureLoopingBeds();
        }
        return this.sfxV3Cues.size;
      })
      .catch(() => {
        // Retry manifest fetch with bounded exponential backoff on transient error/timeout (`LOW-3`).
        this.sfxV3Promise = null;
        if (!this.sfxV3Loaded && this._sfxV3ManifestRetries < SFX_V3_MANIFEST_MAX_RETRIES) {
          const attempt = this._sfxV3ManifestRetries++;
          const delayMs = SFX_V3_MANIFEST_RETRY_BASE_MS * Math.pow(2, attempt);
          const timer = setTimeout(() => {
            this._sfxV3ManifestRetryTimer = null;
            if (!this.sfxV3Loaded) void this.preloadSfxV3Manifest();
          }, delayMs);
          if (typeof timer?.unref === "function") timer.unref();
          this._sfxV3ManifestRetryTimer = timer;
        }
        return this.sfxV3Cues.size;
      });
    return this.sfxV3Promise;
  }

  resolveV3CueId(id) {
    return resolveSfxV3CueId(id, this.sfxV3Cues);
  }

  hasV3Cue(id) {
    return this.resolveV3CueId(id) !== null;
  }

  listV3Cues(filter = "") {
    const out = [];
    const f = typeof filter === "string" ? filter.trim() : "";
    for (const [cueId, entry] of this.sfxV3Cues.entries()) {
      if (!f || cueId.startsWith(f) || entry.category === f) out.push(cueId);
    }
    return out.sort();
  }

  _selectSfxV3Variant(cueId, entry, preferDecoded = false) {
    const variants = entry?.variants;
    if (!Array.isArray(variants) || variants.length === 0) return null;
    const n = variants.length;
    if (n === 1) {
      this._sfxV3LastVariant.set(cueId, 0);
      return { index: 0, variant: variants[0] };
    }
    const lastIdx = this._sfxV3LastVariant.has(cueId) ? this._sfxV3LastVariant.get(cueId) : -1;
    let cursor = this._sfxV3RoundRobin.get(cueId) ?? 0;

    // Prefer unflagged takes (no `audition_flag`) in round-robin, avoiding immediate repeats and failed paths.
    const pickPass = (requireUnflagged, requireDecoded, allowRepeat) => {
      for (let step = 0; step < n; step++) {
        const idx = (cursor + step) % n;
        if (!allowRepeat && idx === lastIdx) continue;
        const v = variants[idx];
        if (!v?.path || this.sfxV3FailedPaths.has(v.path)) continue;
        if (requireUnflagged && v.audition_flag) continue;
        if (requireDecoded && !this.sfxV3Buffers.has(v.path)) continue;
        this._sfxV3LastVariant.set(cueId, idx);
        this._sfxV3RoundRobin.set(cueId, (idx + 1) % n);
        return { index: idx, variant: v };
      }
      return null;
    };

    // 1. Strictly prefer already-decoded unflagged takes first so rapid triggers never alternate V3 -> LEG -> V3 (`MEDIUM-6`).
    if (preferDecoded) {
      const decUnflagged = pickPass(true, true, false);
      if (decUnflagged) return decUnflagged;
      const decUnflaggedReuse = pickPass(true, true, true);
      if (decUnflaggedReuse) return decUnflaggedReuse;
    }
    const freshUnflagged = pickPass(true, false, false);
    if (freshUnflagged) return freshUnflagged;
    const singleUnflagged = pickPass(true, false, true);
    if (singleUnflagged) return singleUnflagged;

    // 2. Fallback to flagged takes only when all healthy takes carry audition_flag (still decoded-first)
    if (preferDecoded) {
      const dec = pickPass(false, true, false);
      if (dec) return dec;
      const decReuse = pickPass(false, true, true);
      if (decReuse) return decReuse;
    }
    const fresh = pickPass(false, false, false);
    if (fresh) return fresh;

    // 3. Final fallback if all other variants failed
    const fallbackIdx = (lastIdx >= 0 && lastIdx < n && !this.sfxV3FailedPaths.has(variants[lastIdx].path)) ? lastIdx : 0;
    this._sfxV3LastVariant.set(cueId, fallbackIdx);
    this._sfxV3RoundRobin.set(cueId, (fallbackIdx + 1) % n);
    return { index: fallbackIdx, variant: variants[fallbackIdx] };
  }

  _decodeSfxV3Variant(variantPath) {
    if (!variantPath || this.sfxV3FailedPaths.has(variantPath)) return Promise.resolve(null);
    if (this.sfxV3Buffers.has(variantPath)) return Promise.resolve(this.sfxV3Buffers.get(variantPath));
    if (this.sfxV3InFlight.has(variantPath)) return this.sfxV3InFlight.get(variantPath);
    if (!this.ctx || this.ctx.state === "closed" || typeof fetch !== "function") return Promise.resolve(null);

    const url = `${this.baseUrl}/sfx_v3/${variantPath}`;
    const p = loadAudioAsset(url, (r) => r.arrayBuffer(), OST_MANIFEST_DEADLINE_MS)
      .then((ab) => (this.ctx && this.ctx.state !== "closed" ? this.ctx.decodeAudioData(ab) : null))
      .then((buf) => {
        if (buf) {
          this.sfxV3Buffers.set(variantPath, buf);
          this._onSfxV3VariantDecoded(variantPath);
          return buf;
        }
        this.sfxV3FailedPaths.add(variantPath);
        return null;
      })
      .catch(() => {
        this.sfxV3FailedPaths.add(variantPath);
        return null;
      })
      .finally(() => {
        this.sfxV3InFlight.delete(variantPath);
      });
    this.sfxV3InFlight.set(variantPath, p);
    return p;
  }

  preloadSfxV3Cue(id, { all = false } = {}) {
    const cueId = this.resolveV3CueId(id);
    if (!cueId) return Promise.resolve(0);
    const entry = this.sfxV3Cues.get(cueId);
    if (!entry?.variants?.length) return Promise.resolve(0);
    const targets = all ? entry.variants : [this._pickFirstUnflaggedVariant(entry)].filter(Boolean);
    return Promise.all(targets.map((v) => this._decodeSfxV3Variant(v.path)))
      .then((bufs) => bufs.filter(Boolean).length);
  }

  _pickFirstUnflaggedVariant(entry) {
    if (!Array.isArray(entry?.variants) || entry.variants.length === 0) return null;
    for (const v of entry.variants) {
      if (v?.path && !v.audition_flag && !this.sfxV3FailedPaths.has(v.path)) return v;
    }
    return entry.variants[0] || null;
  }

  _preloadCoreSfxV3Takes() {
    if (!this.sfxV3Loaded || !this.ctx || this.ctx.state === "closed" || typeof fetch !== "function") {
      return Promise.resolve(0);
    }
    if (this._sfxV3CorePreloadPromise) return this._sfxV3CorePreloadPromise;
    const queue = [];
    for (const cueId of SFX_V3_CORE_PRELOAD_CUES) {
      const entry = this.sfxV3Cues.get(cueId);
      const picked = this._pickFirstUnflaggedVariant(entry);
      if (picked?.path && !this.sfxV3Buffers.has(picked.path) && !this.sfxV3FailedPaths.has(picked.path) && !this.sfxV3InFlight.has(picked.path)) {
        queue.push(picked.path);
      }
    }
    if (queue.length === 0) return Promise.resolve(0);
    let decoded = 0;
    const workers = [];
    const concurrency = Math.min(MAX_DECODE_CONCURRENCY, queue.length);
    for (let w = 0; w < concurrency; w++) {
      workers.push((async () => {
        while (queue.length > 0 && this.ctx && this.ctx.state !== "closed") {
          const p = queue.shift();
          const buf = await this._decodeSfxV3Variant(p);
          if (buf) decoded++;
        }
      })());
    }
    this._sfxV3CorePreloadPromise = Promise.all(workers)
      .then(() => decoded)
      .finally(() => { this._sfxV3CorePreloadPromise = null; });
    return this._sfxV3CorePreloadPromise;
  }

  _onSfxV3VariantDecoded(variantPath) {
    if (!variantPath || !this.ctx || this.ctx.state === "closed") return;
    for (const [legacyId, cfg] of Object.entries(SFX_V3_AMBIENT_BED_SLOTS)) {
      if (variantPath.startsWith(`${cfg.v3CueId}/`)) {
        this._upgradeAmbientBedToV3(legacyId);
        break;
      }
    }
  }

  _getAmbientBedBuffer(legacyId) {
    const cfg = SFX_V3_AMBIENT_BED_SLOTS[legacyId];
    if (cfg && this.sfxV3Loaded) {
      const v3Id = this.sfxV3Replaces.get(legacyId) || cfg.v3CueId;
      const entry = this.sfxV3Cues.get(v3Id);
      if (entry?.variants?.length) {
        for (const v of entry.variants) {
          if (v?.path && !v.audition_flag && this.sfxV3Buffers.has(v.path)) {
            return { buf: this.sfxV3Buffers.get(v.path), isV3: true, v3Id, mix: entry.mix || null };
          }
        }
        for (const v of entry.variants) {
          if (v?.path && this.sfxV3Buffers.has(v.path)) {
            return { buf: this.sfxV3Buffers.get(v.path), isV3: true, v3Id, mix: entry.mix || null };
          }
        }
        // Trigger background decode of mastered v3 ambient bed if not yet decoded
        const first = this._pickFirstUnflaggedVariant(entry);
        if (first?.path && !this.sfxV3FailedPaths.has(first.path) && !this.sfxV3InFlight.has(first.path)) {
          void this._decodeSfxV3Variant(first.path);
        }
      }
    }
    const legacyBuf = this.buffers.get(legacyId) || null;
    if (legacyBuf) {
      const v3Id = cfg ? (this.sfxV3Replaces.get(legacyId) || cfg.v3CueId) : null;
      const mix = v3Id ? (this.sfxV3Cues.get(v3Id)?.mix || null) : null;
      return { buf: legacyBuf, isV3: false, v3Id, mix };
    }
    return null;
  }

  _upgradeAmbientBedToV3(legacyId) {
    const cfg = SFX_V3_AMBIENT_BED_SLOTS[legacyId];
    if (!cfg || !this.ctx || this.ctx.state === "closed" || !this.buses.ambience) return false;
    const resolved = this._getAmbientBedBuffer(legacyId);
    if (!resolved?.buf || !resolved.isV3) return false;
    const existing = this.ambienceNodes[cfg.slot];
    if (existing?.source === "v3") return true;
    const currentGain = existing?.gain?.gain?.value ?? 0.0;
    let panCfg = null;
    if (cfg.spatial) {
      const sp = INIT.shrinePos;
      panCfg = {
        x: sp[0],
        y: sp[1],
        z: sp[2],
        refDistance: Number.isFinite(resolved.mix?.ref_distance) ? resolved.mix.ref_distance : 3.5,
        maxDistance: Number.isFinite(resolved.mix?.max_distance) ? resolved.mix.max_distance : 28.0,
        rolloffFactor: 0.85,
      };
    }
    if (existing) {
      try { existing.src?.stop(); } catch {}
      try { existing.src?.disconnect(); existing.panner?.disconnect(); existing.gain?.disconnect(); } catch {}
    }
    this.ambienceNodes[cfg.slot] = {
      ...this._startLoop(resolved.buf, this.buses.ambience, currentGain, panCfg),
      source: "v3",
      v3CueId: resolved.v3Id,
    };
    mc_audio_ost_cmd("mark_ambience_started", "", 0, true, 0);
    if (cfg.slot === "wind" && this.procWindGain) {
      this.procWindGain.gain.setTargetAtTime(0.0, this.ctx.currentTime, 0.2);
    } else if (cfg.slot === "shrine" && this.procShrineGain) {
      this.procShrineGain.gain.setTargetAtTime(0.0, this.ctx.currentTime, 0.2);
    }
    return true;
  }

  _resolveReplacedV3Cue(legacyId) {
    if (!this.sfxV3Loaded || !legacyId) return null;
    const v3Id = this.sfxV3Replaces.get(legacyId);
    if (!v3Id || !this.sfxV3Cues.has(v3Id)) return null;
    return v3Id;
  }

  _computeSpatialDistanceTaper(panCfg) {
    if (!panCfg || !Number.isFinite(panCfg.maxDistance) || panCfg.maxDistance <= 0) return 1.0;
    const pose = this._cachedListenerPose || this._lastListenerPose;
    if (!pose) return 1.0;
    const dist = Math.hypot(panCfg.x - pose[0], panCfg.y - pose[1], panCfg.z - pose[2]);
    if (!Number.isFinite(dist)) return 1.0;
    if (dist >= panCfg.maxDistance) return 0.0;
    const taperStart = panCfg.maxDistance * 0.75;
    if (dist > taperStart) {
      return clamp((panCfg.maxDistance - dist) / Math.max(0.001, panCfg.maxDistance - taperStart), 0.0, 1.0);
    }
    return 1.0;
  }

  playV3Cue(id, opts = {}) {
    const cueId = this.resolveV3CueId(id);
    if (!cueId) return false;
    const entry = this.sfxV3Cues.get(cueId);
    if (!entry) return false;

    const info = this._info();
    const v = info.volumes || this._lastVol;
    if (info.muted || (v.master ?? 1) <= 0 || (v.sfx ?? 0.9) <= 0) return false;

    const mix = entry.mix || {};
    const cat = entry.category || "sfx";
    const nowMs = nowPerfMs();
    const cooldownMs = Number.isFinite(mix.cooldown_ms) ? mix.cooldown_ms : 0;
    const rawEmitterId = opts?.emitterId ?? opts?.sourceId ?? opts?.entityId ?? null;
    const emitterId = rawEmitterId === 0 ? null : rawEmitterId;
    const cooldownKey =
      emitterId !== null && emitterId !== undefined && String(emitterId).length > 0
        ? `${cueId}:${emitterId}`
        : cueId;
    const prevMs = this._sfxV3LastPlayedMs.get(cooldownKey) ?? -Infinity;
    if (cooldownMs > 0 && (nowMs - prevMs) < cooldownMs && !opts?.ignoreCooldown) {
      this._sfxV3CooldownSkips++;
      return false;
    }

    const priority = Number.isFinite(mix.priority) ? mix.priority : 5;
    const highPriorityReserved = priority >= SFX_V3_HIGH_PRIORITY_RESERVATION;
    const cueActive = this._sfxV3ActiveByCue.get(cueId) || 0;
    const cueLimit = Math.max(1, mix.max_voices ?? 2);
    const catActive = this._sfxV3ActiveByCat.get(cat) || 0;
    const catLimit = SFX_V3_CATEGORY_MAX_VOICES[cat] ?? 4;
    const telegraphReserved = priority >= 10 && cueLimit > 1;
    const effectiveCueLimit = telegraphReserved ? Math.max(cueLimit, 4) : cueLimit;
    // Enforce strict per-cue max_voices (including max_voices === 1 for act.player.hurt),
    // while letting priority-10 telegraphs use their 4-voice reserved pool and letting
    // priority >= 8 cues bypass only the soft category cap.
    if (cueActive >= effectiveCueLimit || (!highPriorityReserved && catActive >= catLimit)) {
      this._sfxV3PolyphonySkips++;
      return false;
    }

    if (!this.ctx || this.ctx.state === "closed") {
      if (opts?.fromGesture) this.initGraph();
    }
    const busName = cat === "ambience" ? "ambience" : "sfx";
    const bus = this.buses[busName] || this.buses.sfx;
    if (!this._isSfxReady() || !bus) {
      // Trigger manifest/decode warm-up if context exists, otherwise degrade silently.
      return false;
    }

    const picked = this._selectSfxV3Variant(cueId, entry, true);
    if (!picked?.variant) return false;
    const variant = picked.variant;
    const buf = this.sfxV3Buffers.get(variant.path) || null;
    if (!buf && !this.sfxV3FailedPaths.has(variant.path)) {
      // Kick off lazy async decode so subsequent plays use the mastered MP3.
      void this._decodeSfxV3Variant(variant.path);
    }

    // Lazily pre-warm the next undecoded unflagged sibling so round-robin rotates without ever bouncing to legacy.
    if (entry.variants.length > 1) {
      for (let step = 1; step < entry.variants.length; step++) {
        const cand = entry.variants[(picked.index + step) % entry.variants.length];
        if (!cand?.path || cand.audition_flag) continue;
        if (!this.sfxV3Buffers.has(cand.path) && !this.sfxV3FailedPaths.has(cand.path) && !this.sfxV3InFlight.has(cand.path)) {
          void this._decodeSfxV3Variant(cand.path);
          break;
        }
      }
    }

    if (this._sfxV3LastPlayedMs.size > 512) {
      for (const [k, ts] of this._sfxV3LastPlayedMs.entries()) {
        if (nowMs - ts > 120000) this._sfxV3LastPlayedMs.delete(k);
      }
    }
    this._sfxV3LastPlayedMs.set(cooldownKey, nowMs);
    this._sfxV3LastCue = cueId;
    this._sfxV3LastVariantPath = variant.path;
    this._sfxLastCue = cueId;
    this._sfxLastCuePerfMs = nowMs;
    this._sfxLocalEventsPlayed++;

    if (
      mix.duck_eligible ||
      DUCK_ELIGIBLE_CATEGORIES.has(cat) ||
      cueId === "mob.shadowstalker.telegraph" ||
      entry.replaces === "stalker_telegraph"
    ) {
      this._triggerOstDuck();
    }

    const hasCoords = typeof opts?.x === "number" && typeof opts?.y === "number" && typeof opts?.z === "number";
    const validPos = hasCoords && isFiniteInBounds(opts.x) && isFiniteInBounds(opts.y) && isFiniteInBounds(opts.z);
    let panCfg = null;
    if (mix.spatial && validPos && !opts?.forceNonSpatial) {
      const cand = {
        x: opts.x,
        y: opts.y,
        z: opts.z,
        refDistance: Number.isFinite(mix.ref_distance) ? mix.ref_distance : 4.0,
        maxDistance: Number.isFinite(mix.max_distance) ? mix.max_distance : 32.0,
        rolloffFactor: 0.85,
      };
      if (validatePannerConfig(cand)) panCfg = cand;
    }

    const targetLufs = Number.isFinite(mix.target_lufs) ? mix.target_lufs : -18.0;
    const measuredLufs = Number.isFinite(variant.measured_lufs) ? variant.measured_lufs : targetLufs;
    const lufsTrim = Math.pow(10, clamp(targetLufs - measuredLufs, -12, 12) / 20);
    const gainJitterDb = Number.isFinite(mix.gain_jitter_db) ? mix.gain_jitter_db : 0.0;
    const gainJitter = gainJitterDb > 0 ? Math.pow(10, ((Math.random() * 2 - 1) * gainJitterDb) / 20) : 1.0;
    const pitchJitterCents = Number.isFinite(mix.pitch_jitter_cents) ? mix.pitch_jitter_cents : 0.0;
    const pitchJitter = pitchJitterCents > 0 ? Math.pow(2, ((Math.random() * 2 - 1) * pitchJitterCents) / 1200) : 1.0;

    // Leveling lives in mastering; runtime trim is strictly capped at 0.95 with zero x1.45 boost on ui_click.
    const distTaper = panCfg ? this._computeSpatialDistanceTaper(panCfg) : 1.0;
    if (panCfg && distTaper <= 0.0001) return false;
    const gainScale = Number.isFinite(opts?.gain) && opts.gain > 0 ? opts.gain : 0.85;
    const baseGain = clamp(gainScale * lufsTrim * gainJitter * distTaper, 0.001, SFX_MAX_RUNTIME_TRIM);
    const rate = clamp((Number.isFinite(opts?.playbackRate) && opts.playbackRate > 0 ? opts.playbackRate : 1.0) * pitchJitter, 0.5, 2.0);
    const now = this.ctx.currentTime;

    const releaseCounts = () => {
      this._sfxV3ActiveByCue.set(cueId, Math.max(0, (this._sfxV3ActiveByCue.get(cueId) || 1) - 1));
      this._sfxV3ActiveByCat.set(cat, Math.max(0, (this._sfxV3ActiveByCat.get(cat) || 1) - 1));
    };

    // Graceful fallback if MP3 buffer is still decoding or failed: prefer mapped v2 decoded cue, else v2 synthesis.
    const activeBuf = buf || (entry.replaces ? this.buffers.get(entry.replaces) : null);
    if (!activeBuf) {
      const tone = (entry.replaces && FALLBACK_TONE_BY_CUE[entry.replaces])
        || FALLBACK_TONE_BY_CATEGORY[cat]
        || FALLBACK_TONE_BY_CATEGORY.ui;
      const osc = this.ctx.createOscillator();
      const g = this.ctx.createGain();
      const normG = this.ctx.createGain();
      const dur = clamp(tone.durationSec || 0.1, 0.03, 0.5);
      osc.type = tone.waveform || "triangle";
      osc.frequency.setValueAtTime(Math.max(24, (tone.startHz || 220) * rate), now);
      osc.frequency.exponentialRampToValueAtTime(Math.max(24, (tone.endHz || 140) * rate), now + dur);
      const amp = clamp((tone.amplitude || 0.1) * clamp(baseGain, 0.25, SFX_MAX_RUNTIME_TRIM) * 1.4, 0.02, 0.38);
      g.gain.setValueAtTime(0.0008, now);
      g.gain.linearRampToValueAtTime(amp, now + 0.008);
      g.gain.exponentialRampToValueAtTime(0.0008, now + dur);
      normG.gain.setValueAtTime(1.0, now);
      const pan = panCfg ? this._createPanner(panCfg) : null;
      if (pan) { osc.connect(pan); pan.connect(g); } else { osc.connect(g); }
      g.connect(normG);
      normG.connect(bus);
      this._sfxV3ActiveByCue.set(cueId, cueActive + 1);
      this._sfxV3ActiveByCat.set(cat, catActive + 1);
      let released = false;
      const cleanup = () => {
        if (!released) { released = true; releaseCounts(); }
        try { osc.disconnect(); pan?.disconnect(); g.disconnect(); normG.disconnect(); } catch {}
      };
      const voiceEntry = this._registerActiveSfxVoice(cueId, normG, 1.0, () => {
        try { osc.stop(); } catch {}
        cleanup();
      }, priority, cooldownKey);
      if (!voiceEntry) {
        this._sfxV3PolyphonySkips++;
        return false;
      }
      this._sfxV3FallbackPlays++;
      this._sfxFallbackPlays++;
      osc.onended = () => {
        this._unregisterActiveSfxVoice(voiceEntry);
        cleanup();
      };
      osc.start(now);
      osc.stop(now + dur + 0.015);
      return true;
    }

    const src = this.ctx.createBufferSource();
    const cg = this.ctx.createGain();
    src.buffer = activeBuf;
    src.loop = Boolean(opts?.loop ?? entry.loop);
    if (rate !== 1) src.playbackRate.setValueAtTime(rate, now);
    cg.gain.setValueAtTime(baseGain, now);
    const pan = panCfg ? this._createPanner(panCfg) : null;
    if (pan) { src.connect(pan); pan.connect(cg); } else { src.connect(cg); }
    cg.connect(bus);
    this._sfxV3ActiveByCue.set(cueId, cueActive + 1);
    this._sfxV3ActiveByCat.set(cat, catActive + 1);
    let released = false;
    const cleanup = () => {
      if (!released) { released = true; releaseCounts(); }
      try { src.disconnect(); pan?.disconnect(); cg.disconnect(); } catch {}
    };
    const voiceEntry = this._registerActiveSfxVoice(cueId, cg, baseGain, () => {
      try { src.stop(); } catch {}
      cleanup();
    }, priority, cooldownKey);
    if (!voiceEntry) {
      this._sfxV3PolyphonySkips++;
      return false;
    }
    if (buf) {
      this._sfxV3DecodedPlays++;
      this._sfxDecodedPlays++;
    } else {
      this._sfxV3FallbackPlays++;
      this._sfxDecodedPlays++;
    }
    src.onended = () => {
      this._unregisterActiveSfxVoice(voiceEntry);
      cleanup();
    };
    src.start(now);
    return true;
  }

  playCombatContact(pos = null, opts = {}) {
    return this.playV3Cue("fx.combat.contact", { ...(pos || {}), ...(opts || {}) });
  }

  playCombatCritical(pos = null, opts = {}) {
    return this.playV3Cue("fx.combat.critical", { ...(pos || {}), ...(opts || {}) });
  }

  playMoonglow(action = "spawn", pos = null, opts = {}) {
    return this.playV3Cue(`moonglow.${action}`, { ...(pos || {}), ...(opts || {}) });
  }

  playForge(action = "open", pos = null, opts = {}) {
    return this.playV3Cue(`forge.${action}`, { ...(pos || {}), ...(opts || {}) });
  }

  playConduit(action = "power_on", pos = null, opts = {}) {
    return this.playV3Cue(`conduit.${action}`, { ...(pos || {}), ...(opts || {}) });
  }

  playCreature(species, action = "idle", pos = null, opts = {}) {
    return this.playV3Cue(`mob.${species}.${action}`, { ...(pos || {}), ...(opts || {}) });
  }

  playCreatureIdle(species, pos = null, opts = {}) {
    return this.playCreature(species, "idle", pos, opts);
  }

  playCreatureNotice(species, pos = null, opts = {}) {
    return this.playCreature(species, "notice", pos, opts);
  }

  playCreatureHurt(species, pos = null, opts = {}) {
    return this.playCreature(species, "hurt", pos, opts);
  }

  playCreatureDeath(species, pos = null, opts = {}) {
    return this.playCreature(species, "death", pos, opts);
  }

  playCreatureMove(species, pos = null, opts = {}) {
    return this.playCreature(species, "move", pos, opts);
  }

  playEnv(name, pos = null, opts = {}) {
    return this.playV3Cue(`env.${name}`, { ...(pos || {}), ...(opts || {}) });
  }

  playStinger(name, opts = {}) {
    if (name === "achievement") return this.playV3Cue("dir.ui.achievement", opts);
    return this.playV3Cue(`dir.stinger.${name}`, opts);
  }

  playV3Event(event = {}) {
    if (!event || typeof event !== "object") return false;
    const domain = String(event.domain || "").toLowerCase();
    const pos = event.pos || (typeof event.x === "number" ? { x: event.x, y: event.y, z: event.z } : null);
    const opts = { ...(event.opts || {}), ...(event.emitterId != null ? { emitterId: event.emitterId } : {}), ...(event.gain != null ? { gain: event.gain } : {}), ...(event.ignoreCooldown ? { ignoreCooldown: true } : {}) };
    if (domain === "combat") return this.playV3Cue(`combat.${event.action || "contact"}`, { ...(pos || {}), ...opts });
    if (domain === "moonglow") return this.playMoonglow(event.action || "spawn", pos, opts);
    if (domain === "forge") return this.playForge(event.action || "open", pos, opts);
    if (domain === "conduit") return this.playConduit(event.action || "power_on", pos, opts);
    if (domain === "stinger") return this.playStinger(event.action || "phase_change", opts);
    if (domain === "creature" && event.species) return this.playCreature(event.species, event.action || "idle", pos, opts);
    if (domain === "env") return this.playEnv(event.action || "wind", pos, opts);
    if (event.cue) return this.playCue(event.cue, { ...(pos || {}), ...opts });
    return false;
  }

  preloadOstAlbum() {
    if (this.ostPromise || typeof fetch !== "function") {
      return this.ostPromise || Promise.resolve(this.ostManifestCues.size);
    }
    // Album metadata loads completely independently and NEVER gates playable OST assets (SC2-AUD-003 / F3)
    if (!this.ostAlbumPromise) {
      this._ostAlbumState = "Pending";
      this.ostAlbumPromise = loadAudioAsset(`${this.baseUrl}/ost/album.json`, (r) => r.json(), OST_MANIFEST_DEADLINE_MS)
        .then((doc) => {
          if (Array.isArray(doc?.tracks)) {
            this.ostAlbum = { title: doc.title || this.ostAlbum.title, subtitle: doc.subtitle || this.ostAlbum.subtitle, tracks: doc.tracks };
            this.ostTrackMap.clear();
            for (const tr of doc.tracks) if (tr?.id) this.ostTrackMap.set(tr.id, tr);
          }
          this._ostAlbumState = "Ready";
        })
        .catch(() => {
          this._ostAlbumState = "Error";
          this.ostAlbumPromise = null;
        });
    }

    const fetchSeq = ++this._ostManifestFetchSeq;
    this._ostManifestState = "Pending";
    this.ostManifestFailed = false;
    this.ostPromise = loadAudioAsset(`${this.baseUrl}/ost/manifest.json`, (r) => r.json(), OST_MANIFEST_DEADLINE_MS)
      .then((doc) => {
        if (fetchSeq !== this._ostManifestFetchSeq) return this.ostManifestCues.size;
        const entries = Array.isArray(doc?.cues) ? doc.cues : Object.values(doc?.cues || {});
        const valid = entries.filter((c) => c?.id && c.filename && (c.bytes === undefined || c.bytes > 1024));
        if (valid.length === 0) throw new Error("No playable soundtrack entries");
        for (const c of valid) {
          this.ostManifestCues.set(c.id, c);
          const lufs = c.measured_lufs ?? c.integrated_lufs ?? c.target_lufs ?? -16.5;
          mc_audio_ost_cmd("mark_rendered", c.id, 0, false, lufs);
        }
        this._ostManifestState = "Ready";
        this.ostManifestFailed = false;
        // If user-activated music intent arrived while manifest was pending (F2), preserve
        // director attempt-ID ownership (or request a fresh owned attempt if none was issued; SOL-R1-06).
        // Never attempt playback passively before user activation (preserves F1 negative control).
        if (this._userActivationSeen && this._ostWantsMusic && this.ostDesiredTrack && !this._isOstDeckActivelyPlaying() && !this._ostStandbyDeck) {
          const d = this.ostDesiredTrack;
          let dirId = Number.isFinite(d.directorAttemptId) && d.directorAttemptId > 0 ? (d.directorAttemptId | 0) : 0;
          if (dirId <= 0) {
            const retryRes = JSON.parse(mc_audio_ost_cmd("request_retry", d.trackId, 0, true, d.crossfadeSec || OST_CROSSFADE_SEC));
            dirId = retryRes.action?.attemptId | 0;
          }
          if (dirId > 0) {
            this._playOstTrack(d.trackId, d.crossfadeSec, d.trimGain, d.looping, d.fadeLegacySec, {
              fromGesture: false,
              directorAttemptId: dirId,
            });
          }
        }
        this._recomputeOstStatus();
        return this.ostManifestCues.size;
      })
      .catch((err) => {
        if (fetchSeq !== this._ostManifestFetchSeq) return this.ostManifestCues.size;
        this._recordError("ost_manifest", err);
        this._ostManifestState = "Error";
        this.ostManifestFailed = true;
        this.ostPromise = null;
        this._recomputeOstStatus();
        return 0;
      });
    return this.ostPromise;
  }

  _resetGraph() {
    this._ostAttemptSeq++;
    this._ostPendingAttemptId = 0;
    this._clearOstRetry();
    this._stopOstAnimation();
    this._ostCrossfade = null;
    this._cancelStandbyDeck();
    if (this._ostFadingOutDeck) {
      this._retireDeck(this._ostFadingOutDeck);
      this._ostFadingOutDeck = null;
    }
    if (this._ostActiveDeck) {
      const out = this._ostActiveDeck;
      this._retireDeck(out);
      this._ostActiveDeck = null;
    }
    this._reduceAudioEvent(4, this._ostAttemptSeq);
    this._reduceAudioEvent(2, this._ostAttemptSeq);
    mc_audio_ost_cmd("mark_stopped", "", 0, false, 0);
    for (const v of this._activeSfxVoices) {
      try { v.stopFn(); } catch {}
    }
    this._activeSfxVoices.clear();
    if (this._legacyDeferTimer) {
      clearTimeout(this._legacyDeferTimer);
      this._legacyDeferTimer = null;
    }
    if (this._sfxV3ManifestRetryTimer) {
      clearTimeout(this._sfxV3ManifestRetryTimer);
      this._sfxV3ManifestRetryTimer = null;
    }
    this._sfxV3LastPlayedMs.clear();
    if (this.ctx) {
      try { this.ctx.onstatechange = null; } catch {}
      try { if (this.ctx.state !== "closed") this.ctx.close?.(); } catch {}
    }
    this.ctx = this.underwaterFilter = this.compressor = this.masterGain = this._meterBuf = null;
    this.buses = { music: null, ambience: null, sfx: null };
    this.analysers = { master: null, music: null, ambience: null, sfx: null };
    this.musicNodes = { day: null, night: null };
    this.ambienceNodes = { wind: null, cave: null, shrine: null };
    this.longNoiseBuffer = this.procWindGain = this.procShrineGain = null;
    this.procWindStarted = this.procShrineStarted = false;
    this._resumeInFlight = null;
    this._lastListenerPose = null;
    this._sfxEpoch++;
    this._currentEpoch = this._sfxEpoch;
    mc_audio_ost_cmd("mark_music_started", "", 0, false, 0);
    mc_audio_ost_cmd("mark_ambience_started", "", 0, false, 0);
    this._recomputeOstStatus();
  }

  initGraph() {
    if (this.ctx && this.ctx.state === "closed") this._resetGraph();
    if (this.ctx || typeof window === "undefined") return Boolean(this.ctx);
    const AudioCtx = window.AudioContext || window.webkitAudioContext;
    if (!AudioCtx) return false;
    try {
      try {
        this.ctx = new AudioCtx({ latencyHint: "balanced" });
      } catch {
        this.ctx = new AudioCtx();
      }
      const now = this.ctx.currentTime;
      this.buses = {
        music: this.ctx.createGain(),
        ambience: this.ctx.createGain(),
        sfx: this.ctx.createGain(),
      };
      this.underwaterFilter = this.ctx.createBiquadFilter();
      this.underwaterFilter.type = "lowpass";
      this.underwaterFilter.frequency.setValueAtTime(INIT.airCutoffHz, now);
      this.underwaterFilter.Q.setValueAtTime(INIT.filterQ, now);

      // Gain staging driven directly by MoonBit headroom plan (`mc_audio_headroom_plan()`):
      // buses -> underwaterFilter -> masterGain (<= 1.0) -> brickwall limiter (-1.5 dB / 12:1) -> destination
      this._headroomPlan = JSON.parse(mc_audio_headroom_plan());
      const hr = this._headroomPlan;
      this.masterGain = this.ctx.createGain();
      this.masterGain.gain.setValueAtTime(clamp(hr.preLimiterMaster ?? this._lastVol.master, 0, 1.0), now);

      this.compressor = this.ctx.createDynamicsCompressor();
      this.compressor.threshold.setValueAtTime(hr.limiterThresholdDb ?? -1.5, now);
      this.compressor.knee.setValueAtTime(hr.limiterKneeDb ?? 2.0, now);
      this.compressor.ratio.setValueAtTime(hr.limiterRatio ?? 12.0, now);
      this.compressor.attack.setValueAtTime(hr.limiterAttackSec ?? 0.002, now);
      this.compressor.release.setValueAtTime(hr.limiterReleaseSec ?? 0.08, now);

      for (const b of Object.values(this.buses)) b.connect(this.underwaterFilter);
      this.underwaterFilter.connect(this.masterGain);
      this.masterGain.connect(this.compressor);
      this.compressor.connect(this.ctx.destination);

      if (typeof this.ctx.createAnalyser === "function") {
        const tap = (n) => { const an = this.ctx.createAnalyser(); an.fftSize = 512; n.connect(an); return an; };
        this.analysers = {
          master: tap(this.compressor),
          music: tap(this.buses.music),
          ambience: tap(this.buses.ambience),
          sfx: tap(this.buses.sfx),
        };
        this._meterBuf = new Float32Array(512);
      }

      this._applyBusTargets(mc_audio_set_volumes(-1, -1, -1, -1, 0.01));

      const len = Math.floor(this.ctx.sampleRate * 2.5);
      const nbuf = this.ctx.createBuffer(1, len, this.ctx.sampleRate);
      const ch = nbuf.getChannelData(0);
      let b0 = 0, b1 = 0, b2 = 0;
      for (let i = 0; i < len; i++) {
        const w = Math.random() * 2 - 1;
        b0 = 0.997 * b0 + w * 0.029;
        b1 = 0.985 * b1 + w * 0.032;
        b2 = 0.950 * b2 + w * 0.048;
        ch[i] = clamp((b0 + b1 + b2 + w * 0.02) * 0.7, -1, 1);
      }
      this.longNoiseBuffer = nbuf;

      if (this._cachedListenerPose) {
        const [lx, ly, lz, lyaw, lpitch] = this._cachedListenerPose;
        this._writeListenerToContext(lx, ly, lz, lyaw, lpitch, true);
      }

      this.ctx.onstatechange = () => {
        if (this.ctx?.state === "running") {
          this._reduceAudioEvent(1, this._ostAttemptSeq);
          this._reconcileOnRunning();
        } else {
          this._reduceAudioEvent(2, this._ostAttemptSeq);
        }
      };
      this._decodePendingCues();
      if (this.sfxV3Loaded) this._preloadCoreSfxV3Takes();
      if (this.ctx.state === "running") {
        this._reduceAudioEvent(1, this._ostAttemptSeq);
        this._reconcileOnRunning();
      }
      return true;
    } catch (err) {
      this._recordError("init_graph", err);
      this._resetGraph();
      return false;
    }
  }

  _applyBusTargets(t) {
    const info = this._info();
    this._headroomPlan = JSON.parse(mc_audio_headroom_plan());
    if (this.ctx && this.ctx.state !== "closed" && this.masterGain) {
      const now = this.ctx.currentTime;
      const o = t && t.length === 6 ? 1 : 0;
      const tau = t && Number.isFinite(t[o + 4]) ? Math.max(0.005, Math.min(0.05, t[o + 4])) : 0.02;
      const targetMaster = t && Number.isFinite(t[o]) ? clamp(t[o], 0, 1.0) : clamp(this._headroomPlan.preLimiterMaster ?? 1.0, 0, 1.0);
      const targetMusic = t && Number.isFinite(t[o + 1]) ? clamp(t[o + 1], 0, 1.0) : 0.54;
      const targetAmb = t && Number.isFinite(t[o + 2]) ? clamp(t[o + 2], 0, 1.0) : 0.52;
      const targetSfx = t && Number.isFinite(t[o + 3]) ? clamp(t[o + 3], 0, 1.0) : 0.72;
      // Authoritative MoonBit gain targets (pre-limiter masterGain <= 1.0, zero post-compressor boost)
      this.masterGain.gain.setTargetAtTime(targetMaster, now, tau);
      this.buses.music?.gain.setTargetAtTime(targetMusic, now, tau);
      this.buses.ambience?.gain.setTargetAtTime(targetAmb, now, tau);
      this.buses.sfx?.gain.setTargetAtTime(targetSfx, now, tau);
    }
    this._applyDeckVolumes();
    this._recomputeOstStatus();
  }

  setVolumes(p = {}) {
    this._lastVol = {
      master: p.master !== undefined ? clamp(p.master, 0, 1) : this._lastVol.master,
      music: p.music !== undefined ? clamp(p.music, 0, 1) : this._lastVol.music,
      ambience: p.ambience !== undefined ? clamp(p.ambience, 0, 1) : this._lastVol.ambience,
      sfx: p.sfx !== undefined ? clamp(p.sfx, 0, 1) : this._lastVol.sfx,
    };
    this._applyBusTargets(mc_audio_set_volumes(
      p.master !== undefined ? this._lastVol.master : -1,
      p.music !== undefined ? this._lastVol.music : -1,
      p.ambience !== undefined ? this._lastVol.ambience : -1,
      p.sfx !== undefined ? this._lastVol.sfx : -1,
      0.02,
    ));
  }

  getVolumes() { return this._info().volumes; }

  toggleMute() {
    const t = mc_audio_toggle_mute();
    this._applyBusTargets(t);
    return t[0] > 0.5;
  }

  setUnderwater(sub) {
    if (this.ctx && this.ctx.state !== "closed" && this.underwaterFilter) {
      this.underwaterFilter.frequency.setTargetAtTime(sub ? INIT.underwaterCutoffHz : INIT.airCutoffHz, this.ctx.currentTime, 0.08);
    }
  }

  beginFrame(frameId, epoch = null) {
    const f = Number.isFinite(frameId) && frameId > 0 ? (frameId | 0) : this._currentFrame;
    this._currentFrame = f;
    let e = -1;
    if (Number.isFinite(epoch) && epoch > 0) {
      e = epoch | 0;
      if (e !== this._currentEpoch) {
        this._currentEpoch = e;
        this._sfxEpoch = e;
      }
    }
    mc_audio_begin_frame(f | 0, e | 0);
  }

  advanceSfxEpoch(epoch = null) {
    const targetEp = Number.isFinite(epoch) && epoch > 0 ? (epoch | 0) : -1;
    const nextEp = mc_audio_advance_epoch(targetEp);
    this._sfxEpoch = nextEp > 0 ? nextEp : (this._sfxEpoch + 1);
    this._currentEpoch = this._sfxEpoch;
    this._listenerPoseValid = false;
    this._pruneSfxQueue(nowPerfMs());
    return this._sfxEpoch;
  }

  _writeListenerToContext(x, eyeY, z, yaw, pitch, forceWrite = false, precomputed = null) {
    if (!this.ctx?.listener || this.ctx.state === "closed") return false;
    const prev = this._lastListenerPose;
    if (!forceWrite && prev &&
      Math.abs(prev[0] - x) < LISTENER_EPSILON &&
      Math.abs(prev[1] - eyeY) < LISTENER_EPSILON &&
      Math.abs(prev[2] - z) < LISTENER_EPSILON &&
      Math.abs(prev[3] - yaw) < LISTENER_EPSILON &&
      Math.abs(prev[4] - pitch) < LISTENER_EPSILON) {
      return true;
    }
    const p = precomputed || mc_audio_listener_pose(x, eyeY, z, yaw, pitch);
    const off = precomputed ? 1 : 0;
    if (!p || p.length < off + 9 || !isFiniteInBounds(p[off]) || !isFiniteInBounds(p[off + 1]) || !isFiniteInBounds(p[off + 2])) {
      this._listenerPoseValid = false;
      this._invalidListenerPoseCount++;
      return false;
    }
    const orient = normalizeUnitOrientation(p[off + 3], p[off + 4], p[off + 5], p[off + 6], p[off + 7], p[off + 8]);
    if (!orient) {
      this._listenerPoseValid = false;
      this._invalidListenerPoseCount++;
      return false;
    }
    this._lastListenerPose = [x, eyeY, z, yaw, pitch];
    this._listenerWrites++;
    const l = this.ctx.listener;
    const now = this.ctx.currentTime;
    if (l.positionX) {
      setP(l.positionX, p[off], now); setP(l.positionY, p[off + 1], now); setP(l.positionZ, p[off + 2], now);
      setP(l.forwardX, orient[0], now); setP(l.forwardY, orient[1], now); setP(l.forwardZ, orient[2], now);
      setP(l.upX, orient[3], now); setP(l.upY, orient[4], now); setP(l.upZ, orient[5], now);
    } else if (typeof l.setPosition === "function") {
      try { l.setPosition(p[off], p[off + 1], p[off + 2]); l.setOrientation?.(orient[0], orient[1], orient[2], orient[3], orient[4], orient[5]); } catch {}
    }
    return true;
  }

  updateListener(x, eyeY, z, yaw, pitch, frameId = null, epoch = null) {
    let effFrame = this._currentFrame;
    let effEpoch = this._currentEpoch;
    if (frameId && typeof frameId === "object") {
      if (Number.isFinite(frameId.frameSeq) && frameId.frameSeq > 0) effFrame = frameId.frameSeq | 0;
      if (Number.isFinite(frameId.epoch) && frameId.epoch > 0) effEpoch = frameId.epoch | 0;
    } else {
      if (Number.isFinite(frameId) && frameId > 0) effFrame = frameId | 0;
      if (Number.isFinite(epoch) && epoch > 0) effEpoch = epoch | 0;
    }
    this._currentFrame = effFrame;
    this._currentEpoch = effEpoch;
    this._sfxEpoch = effEpoch;

    // Validate in MoonBit WITHOUT pre-sanitizing invalid coordinates (SOL-R1-08)
    const rawPose = mc_audio_listener_pose_frame(
      typeof x === "number" ? x : NaN,
      typeof eyeY === "number" ? eyeY : NaN,
      typeof z === "number" ? z : NaN,
      typeof yaw === "number" ? yaw : NaN,
      typeof pitch === "number" ? pitch : NaN,
      effFrame | 0,
      effEpoch | 0,
    );
    const valid = Boolean(
      rawPose && rawPose.length >= 10 && rawPose[0] > 0.5 &&
      isFiniteInBounds(x) && isFiniteInBounds(eyeY) && isFiniteInBounds(z) &&
      Number.isFinite(yaw) && Number.isFinite(pitch),
    );
    if (!valid) {
      this._listenerPoseValid = false;
      this._invalidListenerPoseCount++;
      return false;
    }
    this._cachedListenerPose = [x, eyeY, z, yaw, pitch];
    this._listenerInitialized = true;
    this._listenerPoseValid = true;
    this._listenerFrame = effFrame;
    this._listenerEpoch = effEpoch;
    if (!this.ctx?.listener || this.ctx.state !== "running") return true;
    return this._writeListenerToContext(x, eyeY, z, yaw, pitch, false, rawPose);
  }

  _createPanner(cfg) {
    const valid = validatePannerConfig(cfg);
    if (!valid || !this.ctx) return null;
    const pan = this.ctx.createPanner();
    const now = this.ctx.currentTime;
    pan.panningModel = "equalpower";
    pan.distanceModel = "inverse";
    pan.refDistance = valid.refDistance;
    pan.maxDistance = valid.maxDistance;
    pan.rolloffFactor = valid.rolloffFactor;
    pan.coneInnerAngle = pan.coneOuterAngle = 360;
    if (pan.positionX) {
      setP(pan.positionX, valid.x, now);
      setP(pan.positionY, valid.y, now);
      setP(pan.positionZ, valid.z, now);
    } else {
      pan.setPosition?.(valid.x, valid.y, valid.z);
    }
    return pan;
  }

  _decodePendingCues(includeDeferredLegacy = false) {
    if (!this.ctx || this.ctx.state === "closed" || typeof fetch !== "function") {
      return Promise.resolve(this.buffers.size);
    }
    const priorityOrder = [
      "ui_click",
      "step_grass", "step_stone", "step_sand", "step_water",
      "combat_swing", "combat_glance", "hurt_impact",
      "mine_stone", "mine_wood", "mine_crystal", "place_block",
      "splash_water", "eat_food", "craft_anvil", "smelt_fire", "chest_open",
      "shrine_chime", "mob_slime", "mob_stalker", "stalker_telegraph",
      "amb_wind_meadow", "amb_cave_depths", "amb_shrine_hum",
      "music_day_meadow", "music_astral_midnight",
    ];
    const prioIdx = new Map(priorityOrder.map((id, i) => [id, i]));
    let added = false;
    let hasDeferredLegacy = false;

    for (const id of this.cueMeta.keys()) {
      if (this.buffers.has(id) || this.inFlightDecodes.has(id) || this.failedDecodeIds.has(id) || this._decodeQueuedIds.has(id)) {
        continue;
      }
      if (LEGACY_MUSIC_BEDS.has(id) && !includeDeferredLegacy) {
        hasDeferredLegacy = true;
        continue;
      }
      this._decodeQueuedIds.add(id);
      this._decodeQueue.push(id);
      added = true;
    }

    if (added) {
      this._decodeQueue.sort((a, b) => (prioIdx.get(a) ?? 99) - (prioIdx.get(b) ?? 99));
    }
    if (this._decodeQueue.length === 0) {
      if (hasDeferredLegacy && !this._legacyDeferTimer) {
        this._legacyDeferTimer = setTimeout(() => {
          this._legacyDeferTimer = null;
          if (this.ctx && this.ctx.state !== "closed") this._decodePendingCues(true);
        }, LEGACY_BED_DEFER_MS);
      }
      return this.decodePromise || Promise.resolve(this.buffers.size);
    }

    const runOne = (id, cue) => {
      this.inFlightDecodes.add(id);
      const url = `${this.baseUrl}/${cue.filename}`;
      return loadAudioAsset(url, (r) => r.arrayBuffer(), OST_MANIFEST_DEADLINE_MS)
        .then((ab) => (this.ctx && this.ctx.state !== "closed" ? this.ctx.decodeAudioData(ab) : null))
        .then((buf) => {
          if (buf && this.cueMeta.get(id)?.filename === cue.filename) {
            this.buffers.set(id, buf);
            this.bufferUrlKey.set(id, cue.filename);
            this._startDecodedBedIfEligible(id);
            this._drainSfxQueueForCue(id);
          }
        })
        .catch((err) => {
          if (this.cueMeta.get(id)?.filename !== cue.filename) return;
          this.failedDecodeIds.add(id);
          this._recordError(`decode:${id}`, err);
          this._drainSfxQueueForCue(id);
        })
        .finally(() => {
          this.inFlightDecodes.delete(id);
          if (this.cueMeta.get(id)?.filename !== cue.filename) this._decodePendingCues();
        });
    };

    const workers = [];
    while (this._decodeWorkersActive < MAX_DECODE_CONCURRENCY && this._decodeQueue.length > 0) {
      this._decodeWorkersActive++;
      workers.push((async () => {
        try {
          while (this._decodeQueue.length > 0) {
            const id = this._decodeQueue.shift();
            this._decodeQueuedIds.delete(id);
            const cue = this.cueMeta.get(id);
            if (!cue || this.buffers.has(id) || this.inFlightDecodes.has(id) || this.failedDecodeIds.has(id)) continue;
            await runOne(id, cue);
          }
        } finally {
          this._decodeWorkersActive--;
          // Once all short SFX and ambience cues finish decoding, schedule deferred legacy music beds
          if (this._decodeWorkersActive === 0 && this._decodeQueue.length === 0 && !includeDeferredLegacy) {
            const needsLegacy = Array.from(LEGACY_MUSIC_BEDS).some(
              (lid) => this.cueMeta.has(lid) && !this.buffers.has(lid) && !this.failedDecodeIds.has(lid) && !this.inFlightDecodes.has(lid)
            );
            if (needsLegacy && !this._legacyDeferTimer && this.ctx && this.ctx.state !== "closed") {
              this._legacyDeferTimer = setTimeout(() => {
                this._legacyDeferTimer = null;
                if (this.ctx && this.ctx.state !== "closed") this._decodePendingCues(true);
              }, LEGACY_BED_DEFER_MS);
            }
          }
        }
      })());
    }

    if (workers.length > 0) {
      const prev = this.decodePromise || Promise.resolve(0);
      this.decodePromise = Promise.all([prev, ...workers]).then(() => this.buffers.size);
    }
    return this.decodePromise || Promise.resolve(this.buffers.size);
  }

  _startLoop(buf, dest, initGain, panCfg = null) {
    const now = this.ctx.currentTime;
    const src = this.ctx.createBufferSource();
    const gain = this.ctx.createGain();
    src.buffer = buf;
    src.loop = true;
    gain.gain.setValueAtTime(initGain, now);
    let panner = null;
    if (panCfg) {
      panner = this._createPanner(panCfg);
    }
    if (panner) {
      src.connect(panner);
      panner.connect(gain);
    } else {
      src.connect(gain);
    }
    gain.connect(dest);
    src.start(now);
    return { src, gain, panner };
  }

  _ensureProceduralAmbience() {
    if (!this.ctx || this.ctx.state !== "running" || !this.buses.ambience || !this.longNoiseBuffer) return;
    const now = this.ctx.currentTime;
    if (!this.ambienceNodes.wind && !this.procWindStarted) {
      this.procWindStarted = true;
      const ws = this.ctx.createBufferSource(), wf = this.ctx.createBiquadFilter();
      ws.buffer = this.longNoiseBuffer; ws.loop = true;
      wf.type = "bandpass"; wf.frequency.setValueAtTime(320, now);
      this.procWindGain = this.ctx.createGain();
      this.procWindGain.gain.setValueAtTime(0.05, now);
      ws.connect(wf); wf.connect(this.procWindGain); this.procWindGain.connect(this.buses.ambience);
      ws.start(now);
    }
    if (!this.ambienceNodes.shrine && !this.procShrineStarted) {
      this.procShrineStarted = true;
      const osc = this.ctx.createOscillator();
      osc.type = "sine"; osc.frequency.setValueAtTime(196, now);
      this.procShrineGain = this.ctx.createGain();
      this.procShrineGain.gain.setValueAtTime(0.0, now);
      osc.connect(this.procShrineGain); this.procShrineGain.connect(this.buses.ambience);
      osc.start(now);
    }
  }

  _startDecodedBedIfEligible(id) {
    if (!this.ctx || this.ctx.state === "closed" || !this.buses.music || !this.buses.ambience) return;
    const info = this._info();
    const ostOwns = this._ostOwnsMusicBus();
    if (id === "music_day_meadow" && !this.musicNodes.day) {
      const buf = this.buffers.get(id);
      if (buf) {
        const trim = this.cueGains.get(id) ?? 0.85;
        const initG = !ostOwns && info.musicActive && info.activeMusicBed !== "night" ? trim : 0.0;
        this.musicNodes.day = { ...this._startLoop(buf, this.buses.music, initG), trim };
        mc_audio_ost_cmd("mark_music_started", "", 0, true, 0);
        if (ostOwns) this._fadeLegacyBeds(0.05);
      }
    } else if (id === "music_astral_midnight" && !this.musicNodes.night) {
      const buf = this.buffers.get(id);
      if (buf) {
        const trim = this.cueGains.get(id) ?? 0.85;
        const initG = !ostOwns && info.musicActive && info.activeMusicBed === "night" ? trim : 0.0;
        this.musicNodes.night = { ...this._startLoop(buf, this.buses.music, initG), trim };
        mc_audio_ost_cmd("mark_music_started", "", 0, true, 0);
        if (ostOwns) this._fadeLegacyBeds(0.05);
      }
    } else if (id === "amb_wind_meadow" && (!this.ambienceNodes.wind || this.ambienceNodes.wind.source !== "v3")) {
      const resolved = this._getAmbientBedBuffer(id);
      if (resolved?.buf && (!this.ambienceNodes.wind || resolved.isV3)) {
        if (this.ambienceNodes.wind && resolved.isV3) {
          this._upgradeAmbientBedToV3(id);
        } else {
          this.ambienceNodes.wind = {
            ...this._startLoop(resolved.buf, this.buses.ambience, 0.0),
            source: resolved.isV3 ? "v3" : "v2",
            v3CueId: resolved.isV3 ? resolved.v3Id : null,
          };
          mc_audio_ost_cmd("mark_ambience_started", "", 0, true, 0);
          if (this.procWindGain) this.procWindGain.gain.setTargetAtTime(0.0, this.ctx.currentTime, 0.2);
        }
      }
    } else if (id === "amb_cave_depths" && (!this.ambienceNodes.cave || this.ambienceNodes.cave.source !== "v3")) {
      const resolved = this._getAmbientBedBuffer(id);
      if (resolved?.buf && (!this.ambienceNodes.cave || resolved.isV3)) {
        if (this.ambienceNodes.cave && resolved.isV3) {
          this._upgradeAmbientBedToV3(id);
        } else {
          this.ambienceNodes.cave = {
            ...this._startLoop(resolved.buf, this.buses.ambience, 0.0),
            source: resolved.isV3 ? "v3" : "v2",
            v3CueId: resolved.isV3 ? resolved.v3Id : null,
          };
          mc_audio_ost_cmd("mark_ambience_started", "", 0, true, 0);
        }
      }
    } else if (id === "amb_shrine_hum" && (!this.ambienceNodes.shrine || this.ambienceNodes.shrine.source !== "v3")) {
      const resolved = this._getAmbientBedBuffer(id);
      if (resolved?.buf && (!this.ambienceNodes.shrine || resolved.isV3)) {
        if (this.ambienceNodes.shrine && resolved.isV3) {
          this._upgradeAmbientBedToV3(id);
        } else {
          const sp = INIT.shrinePos;
          const refDistance = Number.isFinite(resolved.mix?.ref_distance) ? resolved.mix.ref_distance : 3.5;
          const maxDistance = Number.isFinite(resolved.mix?.max_distance) ? resolved.mix.max_distance : 28.0;
          // Mono 48 kHz shrine ambience routed through equalpower panner with manifest spatial bounds
          this.ambienceNodes.shrine = {
            ...this._startLoop(resolved.buf, this.buses.ambience, 0.0, {
              x: sp[0], y: sp[1], z: sp[2], refDistance, maxDistance, rolloffFactor: 0.85,
            }),
            source: resolved.isV3 ? "v3" : "v2",
            v3CueId: resolved.isV3 ? resolved.v3Id : null,
          };
          mc_audio_ost_cmd("mark_ambience_started", "", 0, true, 0);
          if (this.procShrineGain) this.procShrineGain.gain.setTargetAtTime(0.0, this.ctx.currentTime, 0.2);
        }
      }
    }
  }

  _ensureLoopingBeds() {
    if (!this.ctx || this.ctx.state === "closed" || !this.buses.music || !this.buses.ambience) return;
    for (const id of ["music_day_meadow", "music_astral_midnight", "amb_wind_meadow", "amb_cave_depths", "amb_shrine_hum"]) {
      if (this.buffers.has(id) || Boolean(this._getAmbientBedBuffer(id)?.buf)) this._startDecodedBedIfEligible(id);
    }
    this._ensureProceduralAmbience();
  }

  _applyMusicCmd(cmd) {
    if (!this.ctx || this.ctx.state === "closed" || !cmd?.changed || cmd.ramp === "hold") return;
    // Never bleed legacy beds when OST owns music!
    if (this._ostOwnsMusicBus()) {
      this._fadeLegacyBeds(0.06);
      return;
    }
    const now = this.ctx.currentTime;
    let dayTarget = clamp(cmd.dayTarget, 0, 0.85);
    let nightTarget = clamp(cmd.nightTarget, 0, 0.85);
    if (nightTarget > 0.01 && !this.musicNodes.night && this.musicNodes.day && cmd.musicActive !== false) {
      dayTarget = clamp(this.musicNodes.day.trim ?? 0.85, 0, 0.85);
    } else if (dayTarget > 0.01 && !this.musicNodes.day && this.musicNodes.night && cmd.musicActive !== false) {
      nightTarget = clamp(this.musicNodes.night.trim ?? 0.85, 0, 0.85);
    }
    for (const [node, target] of [[this.musicNodes.day, dayTarget], [this.musicNodes.night, nightTarget]]) {
      if (!node) continue;
      const g = node.gain.gain;
      g.cancelScheduledValues(now);
      if (cmd.ramp === "linear") {
        g.setValueAtTime(g.value, now);
        g.linearRampToValueAtTime(target, now + Math.max(0.05, cmd.rampParam));
      } else {
        g.setTargetAtTime(target, now, Math.max(0.05, cmd.rampParam));
      }
    }
  }

  _fadeLegacyBeds(fadeSec = 0.08) {
    if (!this.ctx || this.ctx.state === "closed") return;
    const now = this.ctx.currentTime;
    const dur = Math.max(0.02, Math.min(0.12, fadeSec));
    for (const n of [this.musicNodes.day, this.musicNodes.night]) {
      if (n) {
        const g = n.gain.gain;
        g.cancelScheduledValues(now);
        if (g.value <= 0.005) {
          g.setValueAtTime(0.0, now);
        } else {
          g.setValueAtTime(g.value, now);
          g.linearRampToValueAtTime(0.0, now + dur);
        }
      }
    }
  }

  _clearOstRetry() {
    if (!this.ostRetryTimer) return;
    clearTimeout(this.ostRetryTimer.handle);
    this.ostRetryTimer = null;
  }

  _scheduleOstRetry(trackId, elapsedMs = OST_READY_START_DEADLINE_MS, deadlineMs = OST_READY_START_DEADLINE_MS) {
    this._clearOstRetry();
    const prevRetries = this.ostRetryCounts.get(trackId) || 0;
    const nextPhase = this._nextPhaseOnDeadline(this._ostRouteStatus, elapsedMs, deadlineMs, prevRetries);
    const retries = prevRetries + 1;
    this.ostRetryCounts.set(trackId, retries);
    if (nextPhase !== "Retry" || retries > MAX_OST_RETRIES) {
      this.ostFailedTrackId = trackId;
      this._ostRouteStatus = nextPhase === "Off" ? "Mute" : "Retry";
      this._recomputeOstStatus();
      return;
    }
    const delayMs = retries * 1200;
    const handle = setTimeout(() => {
      this.ostRetryTimer = null;
      if (this.ostDesiredTrack?.trackId === trackId && !this._isOstDeckActivelyPlaying()) {
        const d = this.ostDesiredTrack;
        // Request a fresh MoonBit-owned single-flight attempt for this retry (`SOL-R1-06`).
        const retryRes = JSON.parse(mc_audio_ost_cmd("request_retry", d.trackId, 0, true, d.crossfadeSec || OST_CROSSFADE_SEC));
        const dirId = retryRes.action?.attemptId | 0;
        if (dirId > 0) {
          this._ostDirectorAttemptId = dirId;
          this._playOstTrack(d.trackId, d.crossfadeSec, d.trimGain, d.looping, d.fadeLegacySec, {
            force: true,
            fromGesture: false,
            directorAttemptId: dirId,
          });
        }
      }
    }, delayMs);
    this.ostRetryTimer = { trackId, handle };
    this._recomputeOstStatus();
  }

  _invokeDeckPlay(deck) {
    if (!deck?.el || typeof deck.el.play !== "function") {
      return Promise.reject(new Error("Audio deck unavailable"));
    }
    try {
      const p = deck.el.play();
      return p && typeof p.then === "function" ? p : Promise.resolve();
    } catch (err) {
      return Promise.reject(err);
    }
  }

  _playOstTrack(trackId, crossfadeSec, trimGain, looping, fadeLegacySec, opts = null) {
    const info = this._info();
    const effectiveLoop = info.mode === "album" ? false : Boolean(looping);
    const computedTrim = this._computeOstTrackTrim(trackId, trimGain);
    const fadeSec = Number.isFinite(crossfadeSec) && crossfadeSec > 0 ? crossfadeSec : OST_CROSSFADE_SEC;
    const incomingDirId = Number.isFinite(opts?.directorAttemptId) && opts.directorAttemptId > 0
      ? (opts.directorAttemptId | 0)
      : 0;
    this._ostWantsMusic = true;
    this.ostDesiredTrack = {
      trackId,
      crossfadeSec: fadeSec,
      trimGain: computedTrim,
      looping: effectiveLoop,
      fadeLegacySec,
      directorAttemptId: incomingDirId,
    };

    const v = info.volumes || this._lastVol;
    if (info.muted || (v.master ?? 1) <= 0 || (v.music ?? 0.75) <= 0) {
      this._recomputeOstStatus();
      return;
    }
    if (this._ostManifestState === "Error" || this.ostManifestFailed) {
      this._recomputeOstStatus();
      return;
    }
    if (this._ostManifestState === "Pending" && !opts?.fromForceEnable) {
      // Preserve intent + directorAttemptId while manifest loads (F2); do not start prematurely before manifest resolves
      this._recomputeOstStatus();
      return;
    }

    const meta = this._getOstCatalogEntry(trackId, Boolean(opts?.fromForceEnable));
    if (!meta?.filename) {
      this.ostFailedTrackId = trackId;
      this._recomputeOstStatus();
      return;
    }

    if (!opts?.force) {
      // Already playing this exact track?
      if (this._ostActiveDeck && this._ostActiveDeck.trackId === trackId) {
        if (this._ostStandbyDeck && this._ostStandbyDeck.trackId !== trackId) {
          // A -> B -> A while B is preparing: cancel B, preserve A seamlessly!
          this._ostAttemptSeq++;
          this._cancelStandbyDeck();
        }
        const active = this._ostActiveDeck;
        active.looping = effectiveLoop;
        active.trim = computedTrim;
        if (active.el) active.el.loop = effectiveLoop;
        if (!this._ostCrossfade) active.weight = 1.0;
        this._applyDeckVolumes();
        this._recomputeOstStatus();
        return;
      }
      // Single-flight: exact same track already in-flight on standby deck!
      if (this._ostStandbyDeck && this._ostStandbyDeck.trackId === trackId && this._ostPendingAttemptId === this._ostStandbyDeck.attemptId) {
        this._ostStandbyDeck.looping = effectiveLoop;
        this._ostStandbyDeck.trim = computedTrim;
        if (this._ostStandbyDeck.el) this._ostStandbyDeck.el.loop = effectiveLoop;
        return;
      }
      // Don't churn retries on 100 ms ticks while blocked or waiting for explicit retry
      if (this.ostRetryTimer?.trackId === trackId || this.ostFailedTrackId === trackId || this.ostBlockedTrackId === trackId) {
        return;
      }
    }

    this._clearOstRetry();
    this.ostFailedTrackId = null;
    this.ostBlockedTrackId = null;

    // Require an explicit positive MoonBit director attemptId; never fall back to a stale global ID (`SOL-R1-06`).
    let directorAttemptId = incomingDirId;
    if (directorAttemptId <= 0) {
      const retryRes = JSON.parse(mc_audio_ost_cmd("request_retry", trackId, 0, true, fadeSec));
      directorAttemptId = retryRes.action?.attemptId | 0;
    }
    if (directorAttemptId <= 0) {
      this._recomputeOstStatus();
      return;
    }
    this._ostDirectorAttemptId = directorAttemptId;
    this.ostDesiredTrack.directorAttemptId = directorAttemptId;

    const attemptId = ++this._ostAttemptSeq;
    this._ostPendingAttemptId = attemptId;
    this._cancelStandbyDeck();

    // Never exceed 2 live voices: if a previous fade-out deck is still draining, retire it now
    if (this._ostFadingOutDeck && this._ostFadingOutDeck !== this._ostActiveDeck) {
      this._retireDeck(this._ostFadingOutDeck);
      this._ostFadingOutDeck = null;
    }
    if (this._ostCrossfade) {
      const oldOut = this._ostCrossfade.outDeck;
      this._ostCrossfade = null;
      if (oldOut && oldOut !== this._ostActiveDeck) this._retireDeck(oldOut);
      if (this._ostActiveDeck) this._ostActiveDeck.weight = 1.0;
    }

    const prev = this._ostActiveDeck;
    const slot = this._ostDecks[0] === prev ? this._ostDecks[1] : this._ostDecks[0];
    if (!slot?.el) {
      this.ostFailedTrackId = trackId;
      this._ostPendingAttemptId = 0;
      this._recomputeOstStatus();
      return;
    }

    this._clearDeckTimersAndListeners(slot);
    const el = slot.el;
    try { el.pause(); } catch {}
    const url = `${this.baseUrl}/ost/${meta.filename}`;
    if (isCrossOriginUrl(url)) el.crossOrigin = "anonymous";
    else el.removeAttribute?.("crossorigin");

    slot.state = "Preparing";
    slot.trackId = trackId;
    slot.attemptId = attemptId;
    slot.directorAttemptId = directorAttemptId;
    slot.stallZeroWindows = 0;
    slot.stallRecoveryTried = false;
    slot.trim = computedTrim;
    slot.looping = effectiveLoop;
    slot.started = false;
    slot.weight = 0.0;
    slot.lastObservedTime = 0;

    el.loop = effectiveLoop;
    el.muted = false;
    el.volume = 0.0;
    el.src = url;
    try { el.currentTime = 0; } catch {}

    this._ostStandbyDeck = slot;
    if (!prev) this._recomputeOstStatus();

    let playRequested = false;
    let committed = false;

    const failAttempt = (tag, err) => {
      if (slot.attemptId !== attemptId || attemptId !== this._ostAttemptSeq) {
        // Stale attempt failure: only clean up if slot still carries this stale attempt; never touch active or reassigned deck!
        if (slot.attemptId === attemptId && this._ostActiveDeck !== slot) {
          if (this._ostStandbyDeck === slot) {
            this._ostStandbyDeck = null;
            this._ostPendingAttemptId = 0;
          }
          this._retireDeck(slot);
          slot.state = "Empty";
        }
        return;
      }
      this._clearDeckTimersAndListeners(slot);
      if (this._ostStandbyDeck === slot) {
        this._ostStandbyDeck = null;
        this._ostPendingAttemptId = 0;
      }
      const wasActive = this._ostActiveDeck === slot;
      const activeStillPlaying = Boolean(!wasActive && this._isDeckActivelyPlaying(this._ostActiveDeck));
      if (wasActive) {
        this._ostActiveDeck = null;
        this._reduceAudioEvent(4, attemptId);
        mc_audio_ost_cmd("mark_stopped", trackId, directorAttemptId, false, nowPerfMs());
      } else {
        // Standby replacement failure: preserve the committed active deck's playing bit while
        // the outgoing deck is still playing (`SOL-R3-03`) so readiness never flips false.
        if (!activeStillPlaying) {
          this._reduceAudioEvent(4, attemptId);
        }
        mc_audio_ost_cmd("mark_failed", trackId, directorAttemptId, false, nowPerfMs());
      }
      this._retireDeck(slot);
      slot.state = "Empty";
      this._recordError(`${tag}:${trackId}`, err);

      if (activeStillPlaying) {
        this._ostStandbyFailedTrackId = trackId;
        this._ostStandbyError = `${tag}:${trackId}: ${err?.name || err?.message || "failed"}`;
      } else if (err?.name === "NotAllowedError") {
        this.ostBlockedTrackId = trackId;
      } else if (this.ostDesiredTrack?.trackId === trackId) {
        this._scheduleOstRetry(trackId, OST_READY_START_DEADLINE_MS, OST_READY_START_DEADLINE_MS);
      }
      this._recomputeOstStatus();
    };

    const armStallWatchdog = () => {
      if (slot.stallTimer || slot.attemptId !== attemptId) return;
      slot.lastObservedTime = el.currentTime || 0;
      slot.stallZeroWindows = 0;
      const stallStartMs = nowPerfMs();
      // Production P0 stall watchdog routed directly through proved `@formal_kernels.audio_probe_step` (`Fable R-1`).
      slot.stallTimer = setInterval(() => {
        if (this._ostActiveDeck !== slot || slot.attemptId !== attemptId) {
          if (slot.stallTimer) { clearInterval(slot.stallTimer); slot.stallTimer = null; }
          return;
        }
        const liveInfo = this._info();
        if (liveInfo.muted || (liveInfo.volumes?.master ?? 1) <= 0 || (liveInfo.volumes?.music ?? 0.75) <= 0) return;
        if (el.paused || el.ended) return;
        const curTime = el.currentTime || 0;
        const progressed = Math.abs(curTime - slot.lastObservedTime) >= 0.02;
        slot.lastObservedTime = curTime;
        const graceElapsed = (nowPerfMs() - stallStartMs) >= 500;
        const packed = mc_audio_probe_step(
          slot.stallZeroWindows | 0,
          slot.attemptId === attemptId && this._ostActiveDeck === slot,
          graceElapsed,
          progressed,
          Boolean(slot.stallRecoveryTried),
        );
        slot.stallZeroWindows = packed & 3;
        const triggerRecovery = Boolean(packed & 8);
        if (progressed && slot.stallZeroWindows === 0) {
          if (slot.stallTimer) { clearInterval(slot.stallTimer); slot.stallTimer = null; }
          return;
        }
        if (triggerRecovery && !slot.stallRecoveryTried) {
          slot.stallRecoveryTried = true;
          if (slot.stallTimer) { clearInterval(slot.stallTimer); slot.stallTimer = null; }
          failAttempt("ost_stalled", new Error("Unrouted deck playback stalled"));
        }
      }, 500);
    };

    const commitStart = () => {
      if (committed) return;
      if (slot.attemptId !== attemptId || attemptId !== this._ostAttemptSeq || this._ostStandbyDeck !== slot) {
        // Stale attempt completed after a newer attempt superseded it (SC2-AUD-005 / F6):
        // only retire slot if it still carries this stale attempt!
        if (slot.attemptId === attemptId && this._ostActiveDeck !== slot) {
          this._retireDeck(slot);
          slot.state = "Empty";
        }
        return;
      }
      const commitNowMs = nowPerfMs();
      // Require strict MoonBit director acceptance BEFORE promoting the new deck owner (`SOL-R1-06`).
      const commitRes = JSON.parse(
        mc_audio_ost_cmd("mark_started", trackId, directorAttemptId | 0, false, commitNowMs),
      );
      if (!commitRes?.accepted) {
        this._clearDeckTimersAndListeners(slot);
        if (this._ostStandbyDeck === slot) {
          this._ostStandbyDeck = null;
          this._ostPendingAttemptId = 0;
        }
        if (this._ostActiveDeck !== slot) {
          this._retireDeck(slot);
          slot.state = "Empty";
        }
        this._recomputeOstStatus();
        return;
      }

      committed = true;
      if (slot.loadTimer) { clearTimeout(slot.loadTimer); slot.loadTimer = null; }
      this._ostStandbyDeck = null;
      this._ostPendingAttemptId = 0;

      const prevTrackId = prev?.trackId || "";
      slot.started = true;
      slot.state = "Playing";
      this._ostActiveDeck = slot;
      this._ostActiveIdsSeen.add(trackId);
      this.ostBlockedTrackId = null;
      this.ostFailedTrackId = null;
      this._ostStandbyFailedTrackId = null;
      this._ostStandbyError = null;
      this.ostRetryCounts.delete(trackId);
      this._reduceAudioEvent(3, attemptId);

      // Immediately suppress legacy beds so zero bleed occurs when OST owns playback
      this._fadeLegacyBeds(0.05);
      if (prevTrackId && prevTrackId !== trackId) {
        this._recordOstSwitch();
      }

      // ALWAYS apply the 4.0 s equal-power crossfade when replacing an outgoing playing deck (SOL-R1-06)
      if (prev && prev !== slot && this._isDeckActivelyPlaying(prev)) {
        this._clearDeckTimersAndListeners(prev);
        prev.state = "FadingOut";
        this._ostFadingOutDeck = prev;
        const durSec = Math.max(OST_CROSSFADE_SEC, fadeSec);
        const durMs = Math.round(durSec * 1000);
        const historyEntry = {
          fromTrackId: prevTrackId,
          toTrackId: trackId,
          startPerfMs: Math.round(commitNowMs),
          endPerfMs: Math.round(commitNowMs + durMs),
          durationMs: durMs,
          attemptId,
          directorAttemptId,
        };
        this._ostCrossfadeHistory.push(historyEntry);
        if (this._ostCrossfadeHistory.length > 16) this._ostCrossfadeHistory.shift();
        this._ostCrossfade = {
          startMs: commitNowMs,
          durationMs: durMs,
          inDeck: slot,
          outDeck: prev,
          attemptId,
          historyEntry,
        };
        slot.weight = 0.0;
        prev.weight = 1.0;
        this._scheduleOstAnimation();
      } else {
        if (prev && prev !== slot) this._retireDeck(prev);
        // Smooth short fade-in from silence (no outgoing playable deck)
        const fadeInMs = opts?.quickFade ? 180 : 300;
        this._ostCrossfade = {
          startMs: commitNowMs,
          durationMs: fadeInMs,
          inDeck: slot,
          outDeck: null,
          attemptId,
        };
        slot.weight = 0.0;
        this._scheduleOstAnimation();
      }
      this._recomputeOstStatus();
    };

    const requestPlayNow = () => {
      if (playRequested || committed || slot.attemptId !== attemptId || attemptId !== this._ostAttemptSeq || this._ostStandbyDeck !== slot) return;
      playRequested = true;
      if (slot.loadTimer) clearTimeout(slot.loadTimer);
      slot.loadTimer = setTimeout(() => {
        if (!committed && this._ostStandbyDeck === slot && slot.attemptId === attemptId && attemptId === this._ostAttemptSeq) {
          failAttempt("ost_timeout", new Error("Ready-route start deadline exceeded"));
        }
      }, el.readyState >= 2 ? OST_READY_START_DEADLINE_MS : OST_RECOVERY_DEADLINE_MS);

      this._invokeDeckPlay(slot)
        .then(() => {
          if (committed && this._ostActiveDeck === slot && slot.attemptId === attemptId) return;
          if (slot.attemptId !== attemptId || attemptId !== this._ostAttemptSeq || this._ostStandbyDeck !== slot) {
            if (slot.attemptId === attemptId && this._ostActiveDeck !== slot) {
              this._retireDeck(slot);
              slot.state = "Empty";
            }
            return;
          }
          commitStart();
        })
        .catch((err) => failAttempt("ost_play", err));
    };

    const onCanPlay = () => {
      if (committed && this._ostActiveDeck === slot && slot.attemptId === attemptId) return;
      if (slot.attemptId !== attemptId || attemptId !== this._ostAttemptSeq || this._ostStandbyDeck !== slot) {
        if (slot.attemptId === attemptId && this._ostActiveDeck !== slot) {
          this._retireDeck(slot);
          slot.state = "Empty";
        }
        return;
      }
      slot.state = "Ready";
      if (!playRequested) requestPlayNow();
    };

    const onPlaying = () => {
      if (slot.attemptId !== attemptId) return;
      if (slot.stallTimer) { clearInterval(slot.stallTimer); slot.stallTimer = null; }
      if (!committed && attemptId === this._ostAttemptSeq && this._ostStandbyDeck === slot) commitStart();
    };

    const onWaitingOrStalled = () => {
      if (this._ostActiveDeck === slot && slot.attemptId === attemptId) {
        armStallWatchdog();
      }
    };

    const onError = () => {
      if (slot.attemptId !== attemptId) return;
      if (el.error) failAttempt("ost_media", new Error(el.error.message || `MediaError code ${el.error.code}`));
    };

    const onEnded = () => {
      if (this._ostActiveDeck !== slot || slot.attemptId !== attemptId) return;
      const endedDirId = slot.directorAttemptId | 0;
      this._clearDeckTimersAndListeners(slot);
      this._ostActiveDeck = null;
      this._reduceAudioEvent(4, attemptId);
      this._retireDeck(slot);
      slot.state = "Empty";
      mc_audio_ost_cmd("mark_stopped", trackId, endedDirId, false, 0);
      this._recomputeOstStatus();
      if (attemptId !== this._ostAttemptSeq) return;
      const res = JSON.parse(mc_audio_ost_cmd("on_ended", trackId, 0, false, 0));
      this._applyOstAction(res.action);
    };

    el.addEventListener("canplay", onCanPlay);
    el.addEventListener("playing", onPlaying);
    el.addEventListener("waiting", onWaitingOrStalled);
    el.addEventListener("stalled", onWaitingOrStalled);
    el.addEventListener("error", onError);
    el.addEventListener("ended", onEnded);
    slot.cleanupListeners = () => {
      el.removeEventListener("canplay", onCanPlay);
      el.removeEventListener("playing", onPlaying);
      el.removeEventListener("waiting", onWaitingOrStalled);
      el.removeEventListener("stalled", onWaitingOrStalled);
      el.removeEventListener("error", onError);
      el.removeEventListener("ended", onEnded);
    };

    // Bounded preparation deadline while waiting for standby `canplay`
    slot.loadTimer = setTimeout(() => {
      if (!committed && this._ostStandbyDeck === slot && slot.attemptId === attemptId) {
        failAttempt("ost_prepare_timeout", new Error("Standby deck preparation timed out"));
      }
    }, OST_RECOVERY_DEADLINE_MS);

    // Call deck.play() synchronously inside user gesture BEFORE any await;
    // for background adaptive transitions while prev plays, wait for standby `canplay` first!
    if (opts?.fromGesture || opts?.force || !prev || el.readyState >= 2) {
      requestPlayNow();
    } else if (typeof el.load === "function") {
      try { el.load(); } catch {}
    }
  }

  _applyOstAction(act, opts = null) {
    if (!act || act.kind === "none") return;
    if (act.kind === "play") {
      const dirId = Number.isFinite(act.attemptId) && act.attemptId > 0 ? (act.attemptId | 0) : 0;
      if (dirId > 0) this._ostDirectorAttemptId = dirId;
      this._playOstTrack(act.trackId, act.crossfadeSec, act.trimGain, act.looping, act.fadeLegacySec, {
        ...(opts || {}),
        directorAttemptId: dirId,
      });
    } else if (act.kind === "fade_out") {
      this._ostAttemptSeq++;
      this._ostPendingAttemptId = 0;
      this._clearOstRetry();
      this._cancelStandbyDeck();
      this.ostDesiredTrack = null;
      this._ostWantsMusic = false;
      this._fadeLegacyBeds(act.fadeLegacySec || 0.15);
      if (this._ostActiveDeck) {
        const out = this._ostActiveDeck;
        const outDirId = out.directorAttemptId | 0;
        this._ostActiveDeck = null;
        this._clearDeckTimersAndListeners(out);
        out.state = "FadingOut";
        this._ostFadingOutDeck = out;
        this._reduceAudioEvent(4, this._ostAttemptSeq);
        mc_audio_ost_cmd("mark_stopped", outDirId > 0 ? out.trackId : "", outDirId, false, 0);
        this._ostCrossfade = {
          startMs: nowPerfMs(),
          durationMs: Math.round(Math.max(0.25, (act.tauSec || 0.3) * 2) * 1000),
          inDeck: null,
          outDeck: out,
          attemptId: this._ostAttemptSeq,
        };
        this._scheduleOstAnimation();
      }
      this._recomputeOstStatus();
    } else if (act.kind === "fallback_bed") {
      this._ostAttemptSeq++;
      this._ostPendingAttemptId = 0;
      this._clearOstRetry();
      this._cancelStandbyDeck();
      if (this._ostActiveDeck) {
        const out = this._ostActiveDeck;
        const outDirId = out.directorAttemptId | 0;
        const id = out.trackId;
        this._ostActiveDeck = null;
        this._reduceAudioEvent(4, this._ostAttemptSeq);
        this._retireDeck(out);
        out.state = "Empty";
        mc_audio_ost_cmd("mark_stopped", outDirId > 0 ? id : "", outDirId, false, 0);
      }
      this._ensureLoopingBeds();
      if (this.ctx?.state === "running") {
        this._applyMusicCmd(JSON.parse(mc_audio_ost_cmd("update_music", "", Math.round(this.ctx.currentTime * 1000), true, act.bed === "night" ? 0.75 : 0.25)));
      }
      this._recomputeOstStatus();
    }
  }

  _reconcileOnRunning() {
    if (!this.ctx || this.ctx.state !== "running") return;
    if (this._cachedListenerPose && !this._lastListenerPose) {
      const [lx, ly, lz, lyaw, lpitch] = this._cachedListenerPose;
      this._writeListenerToContext(lx, ly, lz, lyaw, lpitch, true);
    }
    this._applyBusTargets(mc_audio_set_volumes(-1, -1, -1, -1, 0.02));
    this._ensureLoopingBeds();
    this._decodePendingCues();
    if (this.sfxV3Loaded) this._preloadCoreSfxV3Takes();
    this._drainSfxQueue();
    if (this._ostOwnsMusicBus()) {
      this._fadeLegacyBeds(0.05);
    }
    this._recomputeOstStatus();
  }

  startPlaying(tod = 0.25, fromUserGesture = false, initialOstTrack = "") {
    if (initialOstTrack) {
      mc_audio_ost_cmd("seed_track", initialOstTrack, 0, false, 0);
    }
    this._ostWantsMusic = true;
    const res = JSON.parse(mc_audio_ost_cmd("start_playing", "", Math.round((this.ctx?.currentTime || 0) * 1000), true, tod));
    if (res.action?.kind === "play") {
      const dirId = Number.isFinite(res.action.attemptId) && res.action.attemptId > 0 ? (res.action.attemptId | 0) : 0;
      if (dirId > 0) this._ostDirectorAttemptId = dirId;
      this.ostDesiredTrack = {
        trackId: res.action.trackId,
        crossfadeSec: res.action.crossfadeSec || OST_CROSSFADE_SEC,
        trimGain: this._computeOstTrackTrim(res.action.trackId, res.action.trimGain),
        looping: res.action.looping,
        fadeLegacySec: res.action.fadeLegacySec,
        directorAttemptId: dirId,
      };
    }

    // Strict passive entry (F1 / SC2-AUD-001): never assume either browser gate opened without user gesture!
    const hasActivation = Boolean(fromUserGesture) && (typeof navigator === "undefined" || (navigator.userActivation?.isActive ?? true));
    if (!hasActivation) {
      if (this.ctx?.state === "running") {
        this._reduceAudioEvent(1, this._ostAttemptSeq);
        this._reconcileOnRunning();
      }
      this._recomputeOstStatus();
      return;
    }

    // Trusted activation: attempt both independent gates synchronously before any await
    this._userActivationSeen = true;
    this.unlock(true);
    if (res.action && res.action.kind !== "none" && !this._isOstDeckActivelyPlaying() && !this._ostStandbyDeck) {
      this._applyOstAction(res.action, { fromGesture: true });
    }
    if (this.isAudioRunning() && !this._ostOwnsMusicBus()) {
      this._applyMusicCmd(res.music);
    }
    this._recomputeOstStatus();
  }

  retryMusic() {
    this._clearOstRetry();
    this.ostRetryCounts.clear();
    this.ostFailedTrackId = null;
    this.ostBlockedTrackId = null;
    this.failedDecodeIds.clear();
    if (this._ostManifestState === "Error") {
      this.ostPromise = null;
      this.ostManifestFailed = false;
      this.preloadOstAlbum();
    }
    this.preloadManifest();
    return this.forceEnableMusic(0.25, this.ostDesiredTrack?.trackId || "");
  }

  isMusicVerified() {
    return this._ostRouteStatus === "Verified";
  }

  isDirectTransportPlaying() {
    return this._ostRouteStatus === "DirectUnverified" && this._isOstDeckActivelyPlaying();
  }

  isMusicAudible() {
    const i = this._info();
    if (i.muted || (i.volumes?.master ?? this._lastVol.master) <= 0 || (i.volumes?.music ?? this._lastVol.music) <= 0) {
      return false;
    }
    // Truthful AUD-007 / Fable L-2: DirectUnverified is NEVER reported as verified audible!
    if (this._ostRouteStatus === "Verified") return true;
    const ost = this.getOstInfo();
    return ost.playbackStatus === "fallback";
  }

  forceEnableMusic(tod = 0.25, initialOstTrack = "", opts = null) {
    // Respect explicit user mute and zero-volume sliders (SC2-AUD-004 / F9)!
    const info = this._info();
    const v = info.volumes || this._lastVol;
    const selectedId = this.ostDesiredTrack?.trackId || info.currentTrackId || initialOstTrack || (tod >= 0.5 ? "ost_08_astral_midnight" : "ost_02_sunlit_moonmeadow");
    if (info.muted) {
      this._recomputeOstStatus();
      return { mode: "unrouted_dual_deck", trackId: selectedId, status: "Mute", muted: true };
    }
    if ((v.master ?? 1) <= 0 || (v.music ?? 0.75) <= 0) {
      if ((v.master ?? 1) > 0 && (v.sfx ?? 0.9) > 0) this.unlock(true);
      this._recomputeOstStatus();
      return { mode: "unrouted_dual_deck", trackId: selectedId, status: "Off", muted: false, zeroVolume: true };
    }

    this._ostWantsMusic = true;
    this._userActivationSeen = true;
    this._clearOstRetry();
    this.ostRetryCounts.clear();
    this.ostFailedTrackId = null;
    this.ostBlockedTrackId = null;
    this.failedDecodeIds.clear();

    // Gate 1: synchronously initialize & resume Web Audio SFX context inside the user gesture BEFORE any await!
    if (this.ctx && this.ctx.state === "closed") this._resetGraph();
    if (!this.ctx) this.initGraph();
    if (this.ctx && this.ctx.state !== "running") {
      this._resumeAttempts++;
      this._lastResumeAt = nowPerfMs();
      const ctx = this.ctx;
      this._resumeInFlight = ctx.resume()
        .then(() => {
          if (ctx === this.ctx && ctx.state === "running") {
            this._reduceAudioEvent(1, this._ostAttemptSeq);
            this._reconcileOnRunning();
          }
        })
        .catch((err) => { if (ctx === this.ctx) this._recordError("force_ctx_resume", err); });
    } else if (this.ctx && this.ctx.state === "running") {
      this._reduceAudioEvent(1, this._ostAttemptSeq);
    }
    this._applyBusTargets(mc_audio_set_volumes(-1, -1, -1, -1, 0.02));
    this._decodePendingCues();

    // If manifest previously returned 404 (F3), retry manifest fetch without masking 404
    if (this._ostManifestState === "Error") {
      this.ostPromise = null;
      this.preloadOstAlbum();
      this._recomputeOstStatus();
      return { mode: "unrouted_dual_deck", trackId: selectedId, status: this._ostRouteStatus };
    }

    // Retry currently selected track via fresh MoonBit-owned single-flight attempt (SC2-OST-007 / SOL-R1-06)
    if (!this.ostDesiredTrack && initialOstTrack) {
      mc_audio_ost_cmd("seed_track", initialOstTrack, 0, false, 0);
    }
    const targetId = this.ostDesiredTrack?.trackId || selectedId;
    const retryRes = JSON.parse(mc_audio_ost_cmd("request_retry", targetId, 0, true, OST_CROSSFADE_SEC));
    const act = retryRes.action?.kind === "play"
      ? retryRes.action
      : { kind: "play", trackId: targetId, crossfadeSec: OST_CROSSFADE_SEC, trimGain: this._computeOstTrackTrim(targetId), looping: true, fadeLegacySec: 0.15, attemptId: 0 };

    // Gate 2: synchronously invoke unrouted deck.play() inside the user gesture BEFORE any await!
    const directorAttemptId = Number.isFinite(act.attemptId) && act.attemptId > 0 ? (act.attemptId | 0) : 0;
    if (directorAttemptId > 0) this._ostDirectorAttemptId = directorAttemptId;
    this._playOstTrack(act.trackId, act.crossfadeSec || OST_CROSSFADE_SEC, act.trimGain, act.looping, 0.1, {
      force: true,
      fromGesture: true,
      fromForceEnable: true,
      quickFade: !this._isOstDeckActivelyPlaying(),
      directorAttemptId,
    });
    return { mode: "unrouted_dual_deck", trackId: act.trackId, status: this._ostRouteStatus };
  }

  unlock(fromUserGesture = true) {
    if (typeof window === "undefined") return;
    const hasGesture = Boolean(fromUserGesture) && (typeof navigator === "undefined" || (navigator.userActivation?.isActive ?? true));
    if (hasGesture) this._userActivationSeen = true;
    if (this.ctx && this.ctx.state === "closed") this._resetGraph();
    if (!this.ctx && hasGesture) this.initGraph();

    const ctx = this.ctx;
    if (ctx?.state === "running") {
      this._reduceAudioEvent(1, this._ostAttemptSeq);
      if (this.sfxV3Loaded) this._preloadCoreSfxV3Takes();
      const needsReconcile =
        this._sfxPendingPayloads.size > 0 ||
        (this.buffers.size < this.cueMeta.size && this.inFlightDecodes.size === 0 && this._decodeQueue.length === 0 && this.failedDecodeIds.size === 0);
      if (needsReconcile) this._reconcileOnRunning();
    } else if (hasGesture && (ctx?.state === "suspended" || ctx?.state === "interrupted")) {
      const now = nowPerfMs();
      if (!this._resumeInFlight || now - this._lastResumeAt >= 250) {
        this._resumeAttempts++;
        this._lastResumeAt = now;
        const attempt = ctx.resume()
          .then(() => {
            if (ctx === this.ctx && ctx.state === "running") {
              this._reduceAudioEvent(1, this._ostAttemptSeq);
              this._reconcileOnRunning();
            }
          })
          .catch((err) => {
            if (ctx === this.ctx) this._recordError("ctx_resume", err);
          })
          .finally(() => {
            if (this._resumeInFlight === attempt) this._resumeInFlight = null;
          });
        this._resumeInFlight = attempt;
      }
    }

    // Independent OST gate retry on fresh user gesture (SC2-AUD-002 / F2 / F4 / SOL-R1-06)
    const info = this._info();
    const v = info.volumes || this._lastVol;
    if (hasGesture && this._ostWantsMusic && !info.muted && (v.master ?? 1) > 0 && (v.music ?? 0.75) > 0 &&
      this._ostManifestState === "Ready" && this.ostDesiredTrack && !this._isOstDeckActivelyPlaying() && !this._ostStandbyDeck) {
      this.ostBlockedTrackId = null;
      const d = this.ostDesiredTrack;
      let dirId = Number.isFinite(d.directorAttemptId) && d.directorAttemptId > 0 ? (d.directorAttemptId | 0) : 0;
      if (dirId <= 0) {
        const retryRes = JSON.parse(mc_audio_ost_cmd("request_retry", d.trackId, 0, true, d.crossfadeSec || OST_CROSSFADE_SEC));
        dirId = retryRes.action?.attemptId | 0;
      }
      if (dirId > 0) {
        this._playOstTrack(d.trackId, d.crossfadeSec, d.trimGain, d.looping, d.fadeLegacySec, {
          fromGesture: true,
          force: true,
          quickFade: true,
          directorAttemptId: dirId,
        });
      }
    }
    this._recomputeOstStatus();
  }

  updateMusic(tod, active = true) {
    this._applyMusicCmd(JSON.parse(mc_audio_ost_cmd("update_music", "", Math.round((this.ctx?.currentTime || 0) * 1000), Boolean(active), typeof tod === "number" ? tod : 0.25)));
  }

  updateAmbient(o = {}) {
    const nowSec = this.ctx ? this.ctx.currentTime : 0;
    const nowMs = nowPerfMs();
    const cmds = JSON.parse(mc_audio_update_ambient(
      o.distToShrine ?? 30, Boolean(o.isNight), typeof o.tod === "number" ? o.tod : -1, Boolean(o.eyeInWater),
      o.playerY ?? 20, (o.skyLight ?? 15) | 0, o.biome || "Moonmeadow", o.openScreen || "",
      Boolean(o.nearbyHostile), Boolean(o.nearWorldEdge), o.moonbitOstTrack || "", o.active ?? true,
      nowSec, nowMs, this.musicNodes.day ? this.musicNodes.day.gain.gain.value : 0, this.musicNodes.night ? this.musicNodes.night.gain.gain.value : 0,
    ));

    if (this.ctx && this.ctx.state !== "closed" && this.underwaterFilter && cmds.filter.changed) {
      this.underwaterFilter.frequency.setTargetAtTime(cmds.filter.cutoffHz, nowSec, cmds.filter.tauSec);
    }

    if (cmds.ostAction?.kind === "play") {
      const dirId = Number.isFinite(cmds.ostAction.attemptId) && cmds.ostAction.attemptId > 0
        ? (cmds.ostAction.attemptId | 0)
        : 0;
      if (dirId > 0) this._ostDirectorAttemptId = dirId;
      this._ostWantsMusic = true;
      this.ostDesiredTrack = {
        trackId: cmds.ostAction.trackId,
        crossfadeSec: cmds.ostAction.crossfadeSec || OST_CROSSFADE_SEC,
        trimGain: this._computeOstTrackTrim(cmds.ostAction.trackId, cmds.ostAction.trimGain),
        looping: cmds.ostAction.looping,
        fadeLegacySec: cmds.ostAction.fadeLegacySec,
        directorAttemptId: dirId,
      };
    }

    // Only drive unrouted OST transitions once either a deck is active, AudioContext is running, or fade_out is requested
    // (preserves F1 strict passive negative control before first user activation!)
    const canDriveOst = this._isOstDeckActivelyPlaying() || this.isAudioRunning() || cmds.ostAction?.kind === "fade_out";
    if (canDriveOst && cmds.ostAction && cmds.ostAction.kind !== "none") {
      this._applyOstAction(cmds.ostAction);
    }

    if (!this.isAudioRunning()) return;
    if (this._ostOwnsMusicBus()) {
      this._fadeLegacyBeds(0.05);
    } else {
      this._applyMusicCmd(cmds.music);
    }

    const a = cmds.ambience;
    this.ambienceNodes.wind?.gain.gain.setTargetAtTime(a.windGain, nowSec, a.windTau);
    this.ambienceNodes.cave?.gain.gain.setTargetAtTime(a.caveGain, nowSec, a.caveTau);
    this.ambienceNodes.shrine?.gain.gain.setTargetAtTime(a.shrineGain, nowSec, a.shrineTau);
    if (this.procWindGain) {
      this.procWindGain.gain.setTargetAtTime(this.ambienceNodes.wind ? 0.0 : Math.max(0.02, a.procWindGain), nowSec, a.procTau);
    }
    if (this.procShrineGain) {
      this.procShrineGain.gain.setTargetAtTime(this.ambienceNodes.shrine ? 0.0 : a.procShrineGain, nowSec, a.procTau);
    }
  }

  _recordDisposition(seqId, cueId, result) {
    this._sfxDispositions.push({ id: seqId, cue: cueId, result, tsMs: Math.round(nowPerfMs()) });
    if (this._sfxDispositions.length > 64) this._sfxDispositions.shift();
  }

  _pruneSfxQueue(tNow = nowPerfMs()) {
    // Single authoritative SFX queue owned by MoonBit @formal_kernels.sfx_queue_step (`SOL-R1-02`).
    const drained = JSON.parse(mc_audio_drain_sfx(tNow, false));
    if (Array.isArray(drained)) {
      for (const item of drained) {
        const meta = this._sfxPendingPayloads.get(item.id);
        this._sfxPendingPayloads.delete(item.id);
        if (item?.disposition === "Expired") {
          this._sfxExpiredCount++;
          this._recordDisposition(item.id, meta?.cueId || "", "Expired");
        }
      }
    }
    this._sfxQueueLen = this._sfxPendingPayloads.size;
  }

  _enqueueSfx(cmd, forceNonSpatial = false, existingSeqId = 0) {
    const tNow = nowPerfMs();
    this._pruneSfxQueue(tNow);
    const seqId = existingSeqId || ++this._sfxSeq;
    const info = this._info();
    const v = info.volumes || this._lastVol;
    if (info.muted || (v.master ?? 1) <= 0 || (v.sfx ?? 0.9) <= 0) {
      this._recordDisposition(seqId, cmd.cueId, "Suppressed");
      return false;
    }
    const pos = cmd.panner;
    const hasPos = Boolean(!forceNonSpatial && pos && isFiniteInBounds(pos.x) && isFiniteInBounds(pos.y) && isFiniteInBounds(pos.z));
    // Single authoritative queue admission via MoonBit `mc_audio_admit_sfx` -> `@formal_kernels.sfx_queue_step` (`SOL-R1-02`).
    const admit = JSON.parse(mc_audio_admit_sfx(
      seqId | 0, cmd.cueId, tNow, false,
      1.0, cmd.playbackRate || 1.0,
      hasPos, hasPos ? pos.x : 0, hasPos ? pos.y : 0, hasPos ? pos.z : 0,
    ));
    this._sfxQueueLen = Number.isFinite(admit?.queueLen) ? admit.queueLen : this._sfxPendingPayloads.size;
    if (admit?.disposition === "OverflowDropped") {
      this._sfxDroppedCount++;
      this._recordDisposition(seqId, cmd.cueId, "OverflowDropped");
      return false;
    }
    if (admit?.disposition === "Expired") {
      this._sfxExpiredCount++;
      this._recordDisposition(seqId, cmd.cueId, "Expired");
      return false;
    }
    if (admit?.disposition !== "Queued") {
      this._recordDisposition(seqId, cmd.cueId, admit?.disposition || "Rejected");
      return false;
    }
    this._sfxPendingPayloads.set(seqId, {
      seqId,
      cmd,
      cueId: cmd.cueId,
      forceNonSpatial,
    });
    this._sfxQueueLen = this._sfxPendingPayloads.size;
    this._recordDisposition(seqId, cmd.cueId, "Queued");
    return true;
  }

  _pendingDecodeCuesCsv() {
    const pending = [];
    for (const cueId of this.inFlightDecodes) {
      if (!this.buffers.has(cueId) && !this.failedDecodeIds.has(cueId)) pending.push(cueId);
    }
    for (const cueId of this._decodeQueuedIds) {
      if (!this.buffers.has(cueId) && !this.failedDecodeIds.has(cueId) && !pending.includes(cueId)) {
        pending.push(cueId);
      }
    }
    return pending.join(",");
  }

  _drainSfxQueue() {
    if (!this._isSfxReady()) return 0;
    const tNow = nowPerfMs();
    const pendingCsv = this._pendingDecodeCuesCsv();
    // Play EXCLUSIVELY the playable items emitted by MoonBit `mc_audio_drain_sfx_ready`;
    // cues still actively decoding stay inside MoonBit's queue with their ORIGINAL ID and
    // IMMUTABLE 350 ms deadline (`SOL-R1-02`, `SOL-R3-02`).
    const drained = JSON.parse(mc_audio_drain_sfx_ready(tNow, true, pendingCsv));
    let played = 0;
    if (Array.isArray(drained)) {
      for (const item of drained) {
        const meta = this._sfxPendingPayloads.get(item.id);
        this._sfxPendingPayloads.delete(item.id);
        if (item?.disposition === "Played") {
          const playCmd = item.command || meta?.cmd;
          if (playCmd && this._executeParsedCue(playCmd, Boolean(meta?.forceNonSpatial), item.id)) {
            played++;
          }
        } else if (item?.disposition === "Expired") {
          this._sfxExpiredCount++;
          this._recordDisposition(item.id, meta?.cueId || "", "Expired");
        }
      }
    }
    this._sfxQueueLen = this._sfxPendingPayloads.size;
    return played;
  }

  _drainSfxQueueForCue(_cueId) {
    if (!this._isSfxReady() || this._sfxPendingPayloads.size === 0) return;
    this._drainSfxQueue();
  }

  _rescaleActiveSfxVoices() {
    const count = this._activeSfxVoices.size;
    if (count <= 0 || !this.ctx || this.ctx.state === "closed") return;
    const now = this.ctx.currentTime;
    const scale = 1.0 / count;
    for (const v of this._activeSfxVoices) {
      setP(v.gainNode.gain, v.baseGain * scale, now);
    }
  }

  _chokeVoiceWithFade(voice) {
    if (!voice) return;
    if (voice._choked) return;
    voice._choked = true;
    const g = voice.gainNode?.gain;
    if (this.ctx && this.ctx.state === "running" && g && typeof g.linearRampToValueAtTime === "function") {
      const now = this.ctx.currentTime;
      try {
        if (typeof g.cancelScheduledValues === "function") g.cancelScheduledValues(now);
        const cur = Number.isFinite(g.value) ? Math.max(0.0001, g.value) : Math.max(0.0001, voice.baseGain || 0.25);
        g.setValueAtTime(cur, now);
        g.linearRampToValueAtTime(0.0001, now + SFX_CHOKE_FADE_SEC);
      } catch {}
      setTimeout(() => {
        try { voice.stopFn(); } catch {}
      }, Math.round(SFX_CHOKE_FADE_SEC * 1000) + 2);
      return;
    }
    try { voice.stopFn(); } catch {}
  }

  _registerActiveSfxVoice(cueId, gainNode, baseGain, stopFn, priority = null, emitterKey = null) {
    const prio = Number.isFinite(priority)
      ? priority
      : (this.sfxV3Cues.get(cueId)?.mix?.priority ?? SFX_V2_PRIORITY_BY_CUE[cueId] ?? 5);
    const voiceKey = emitterKey || cueId;

    // Choke any active voice of the same emitter (or same cue when no distinct emitterId is given)
    // with a 30 ms fade instead of a hard cut so repeated hits do not click or self-attenuate (`SOL-R1-02`).
    for (const existing of Array.from(this._activeSfxVoices)) {
      if ((existing.emitterKey || existing.cueId) === voiceKey) {
        this._activeSfxVoices.delete(existing);
        this._chokeVoiceWithFade(existing);
      }
    }
    const maxVoices = Math.max(1, this._headroomPlan?.sfxMaxConcurrentVoices || 4);
    while (this._activeSfxVoices.size >= maxVoices) {
      // Priority-aware voice stealing: preempt lowest-priority active voice (oldest on tie) with 30 ms fade.
      let victim = null;
      for (const candidate of this._activeSfxVoices) {
        if (
          !victim ||
          candidate.priority < victim.priority ||
          (candidate.priority === victim.priority && candidate.startedAtMs < victim.startedAtMs)
        ) {
          victim = candidate;
        }
      }
      if (!victim) break;
      if (prio < victim.priority) {
        // Reserve budget for higher-priority combat/telegraph/hurt voices.
        try { stopFn(); } catch {}
        return null;
      }
      this._activeSfxVoices.delete(victim);
      this._chokeVoiceWithFade(victim);
    }
    const entry = { cueId, emitterKey: voiceKey, gainNode, baseGain, stopFn, priority: prio, startedAtMs: nowPerfMs(), _choked: false };
    this._activeSfxVoices.add(entry);
    this._rescaleActiveSfxVoices();
    return entry;
  }

  _unregisterActiveSfxVoice(entry) {
    if (!entry || !this._activeSfxVoices.has(entry)) return;
    this._activeSfxVoices.delete(entry);
    this._rescaleActiveSfxVoices();
  }

  _computeCalibratedCueGain(cmd) {
    // Single authoritative cue gain computed by MoonBit (lufs_trim_delta + floor + -1.5 dBTP cap; SOL-R1-02)
    return clamp(Number.isFinite(cmd?.gain) && cmd.gain > 0 ? cmd.gain : 0.35, 0.02, 0.95);
  }

  _resolveSpatialPlan(cmd, forceNonSpatial) {
    // Player-origin cues are ALWAYS non-spatial (Section 2 contract)
    if (forceNonSpatial || !SPATIAL_REMOTE_CUES.has(cmd.cueId)) {
      return null;
    }
    if (!cmd.spatial || !cmd.panner) return null;

    // Validate listener-before-spatial ordering (SC2-SFX-006)
    const frameMismatch = this._currentFrame > 0 && this._listenerFrame !== this._currentFrame;
    const epochMismatch = this._listenerEpoch !== this._currentEpoch;
    if (!this._listenerInitialized || !this._listenerPoseValid || frameMismatch || epochMismatch) {
      this._listenerOrderViolations++;
      return null;
    }

    const validPanner = validatePannerConfig(cmd.panner);
    if (!validPanner) {
      this._invalidSpatialDegrades++;
      return null;
    }
    // Inherit manifest ref_distance / max_distance for kernel-planned spatial cues as well.
    const v3Id = this.sfxV3Replaces.get(cmd.cueId) || this.resolveV3CueId(cmd.cueId);
    const v3Mix = v3Id ? this.sfxV3Cues.get(v3Id)?.mix : null;
    if (v3Mix) {
      if (Number.isFinite(v3Mix.ref_distance) && v3Mix.ref_distance > 0) validPanner.refDistance = v3Mix.ref_distance;
      if (Number.isFinite(v3Mix.max_distance) && v3Mix.max_distance > validPanner.refDistance) validPanner.maxDistance = v3Mix.max_distance;
    }
    return validPanner;
  }

  _buildFallbackCueCmd(cueId, opts = {}) {
    const meta = this.cueMeta.get(cueId);
    if (!meta) return null;
    const bus = meta.kind === "music" ? "music" : (meta.category === "ambience" ? "ambience" : "sfx");
    const spatial = SPATIAL_REMOTE_CUES.has(cueId);
    const hasPos = typeof opts?.x === "number" && typeof opts?.y === "number" && typeof opts?.z === "number";
    const gainScale = Number.isFinite(opts?.gain) && opts.gain > 0 ? opts.gain : 0.85;
    const trim = this.cueGains.get(cueId) ?? 1.0;
    const tone = FALLBACK_TONE_BY_CUE[cueId] || FALLBACK_TONE_BY_CATEGORY[meta.category] || FALLBACK_TONE_BY_CATEGORY.ui;
    const v3Id = this.sfxV3Replaces.get(cueId);
    const v3Mix = v3Id ? this.sfxV3Cues.get(v3Id)?.mix : null;
    const refDistance = Number.isFinite(v3Mix?.ref_distance) ? v3Mix.ref_distance : 4.5;
    const maxDistance = Number.isFinite(v3Mix?.max_distance) ? v3Mix.max_distance : 48.0;
    return {
      cueId,
      bus,
      gain: clamp(gainScale * trim, 0.02, SFX_MAX_RUNTIME_TRIM),
      playbackRate: Number.isFinite(opts?.playbackRate) && opts.playbackRate > 0 ? opts.playbackRate : 1.0,
      spatial: spatial && hasPos,
      panner: spatial && hasPos ? { x: opts.x, y: opts.y, z: opts.z, refDistance, maxDistance, rolloffFactor: 0.85 } : null,
      fallbackTone: tone,
    };
  }

  _executeParsedCue(cmd, forceNonSpatial = false, existingSeqId = 0) {
    const seqId = existingSeqId || ++this._sfxSeq;
    if (!cmd?.cueId || !this.cueMeta.has(cmd.cueId)) {
      this._sfxUnknownCues++;
      this._sfxDroppedCount++;
      this._recordDisposition(seqId, cmd?.cueId || "", "Rejected");
      return false;
    }
    const info = this._info();
    const v = info.volumes || this._lastVol;
    if (info.muted || (v.master ?? 1) <= 0 || (v.sfx ?? 0.9) <= 0) {
      this._recordDisposition(seqId, cmd.cueId, "Suppressed");
      return false;
    }
    const bus = this.buses[cmd.bus] || this.buses.sfx;
    if (!this._isSfxReady() || !bus) {
      return this._enqueueSfx(cmd, forceNonSpatial, seqId);
    }

    // Route all replaced legacy one-shot cues through mastered sfx_v3 when loaded (legacy buffer kept as fallback).
    const v3Repl = this._resolveReplacedV3Cue(cmd.cueId);
    if (v3Repl) {
      const v3Entry = this.sfxV3Cues.get(v3Repl);
      if (v3Entry && !v3Entry.loop) {
        const panCfgV3 = this._resolveSpatialPlan(cmd, forceNonSpatial);
        const v3Opts = {
          gain: cmd.gain,
          playbackRate: cmd.playbackRate,
          forceNonSpatial: forceNonSpatial || !panCfgV3,
          ...(panCfgV3 ? { x: panCfgV3.x, y: panCfgV3.y, z: panCfgV3.z } : {}),
        };
        const played = this.playV3Cue(v3Repl, v3Opts);
        this._recordDisposition(seqId, cmd.cueId, played ? "Played" : "Suppressed");
        return played;
      }
    }

    const buf = this.buffers.get(cmd.cueId);
    // If cue is actively decoding during healthy startup (not failed) and this is a fresh
    // unqueued call (`existingSeqId === 0`), admit ONCE into MoonBit's queue with its
    // immutable 350 ms deadline (`SOL-R3-02`); drained items (`existingSeqId > 0`) NEVER re-enqueue.
    if (existingSeqId === 0 && !buf && !this.failedDecodeIds.has(cmd.cueId) && (this.inFlightDecodes.has(cmd.cueId) || this._decodeQueuedIds.has(cmd.cueId))) {
      return this._enqueueSfx(cmd, forceNonSpatial, seqId);
    }

    const now = this.ctx.currentTime;
    const panCfg = this._resolveSpatialPlan(cmd, forceNonSpatial);
    const meta = this.cueMeta.get(cmd.cueId);
    const category = meta?.category || "";
    const shouldDuck = Boolean(cmd.duck?.active) || DUCK_ELIGIBLE_CATEGORIES.has(category) ||
      cmd.cueId.startsWith("step_") || cmd.cueId.startsWith("mine_") ||
      cmd.cueId.startsWith("combat_") || cmd.cueId === "hurt_impact" ||
      cmd.cueId === "stalker_telegraph" || cmd.cueId === "mob.shadowstalker.telegraph";

    if (shouldDuck) this._triggerOstDuck(cmd.duck?.gainDb);

    this._sfxLastCue = cmd.cueId;
    this._sfxLastCuePerfMs = nowPerfMs();
    this._sfxLocalEventsPlayed++;

    if (!buf) {
      this._sfxFallbackPlays++;
      mc_audio_ost_cmd("record_fallback", "", 0, false, 0);
      const t = FALLBACK_TONE_BY_CUE[cmd.cueId] || cmd.fallbackTone || FALLBACK_TONE_BY_CATEGORY[category] || FALLBACK_TONE_BY_CATEGORY.ui;
      const osc = this.ctx.createOscillator();
      const g = this.ctx.createGain();
      const normG = this.ctx.createGain();
      const rate = clamp(cmd.playbackRate || 1.0, 0.5, 2.0);
      const dur = clamp(t.durationSec || 0.1, 0.03, 0.5);
      osc.type = t.waveform || "triangle";
      osc.frequency.setValueAtTime(Math.max(24, (t.startHz || 220) * rate), now);
      osc.frequency.exponentialRampToValueAtTime(Math.max(24, (t.endHz || 140) * rate), now + dur);
      const amp = clamp((t.amplitude || 0.1) * clamp(this._computeCalibratedCueGain(cmd), 0.25, 0.95) * 1.6, 0.02, 0.42);
      g.gain.setValueAtTime(0.0008, now);
      g.gain.linearRampToValueAtTime(amp, now + 0.008);
      g.gain.exponentialRampToValueAtTime(0.0008, now + dur);
      normG.gain.setValueAtTime(1.0, now);
      let pan = null;
      if (panCfg) {
        pan = this._createPanner(panCfg);
      }
      if (pan) { osc.connect(pan); pan.connect(g); } else { osc.connect(g); }
      g.connect(normG);
      normG.connect(bus);
      // Pool, choke, normalize, and retire fallback voices through the EXACT SAME 4-voice pool
      // as decoded SFX while keeping the ADSR envelope intact on `g` (`SOL-R3-01`).
      const voiceEntry = this._registerActiveSfxVoice(cmd.cueId, normG, 1.0, () => {
        try { osc.stop(); } catch {}
        try { osc.disconnect(); pan?.disconnect(); g.disconnect(); normG.disconnect(); } catch {}
      });
      if (!voiceEntry) {
        this._recordDisposition(seqId, cmd.cueId, "Suppressed");
        return false;
      }
      osc.onended = () => {
        this._unregisterActiveSfxVoice(voiceEntry);
        try { osc.disconnect(); pan?.disconnect(); g.disconnect(); normG.disconnect(); } catch {}
      };
      osc.start(now);
      osc.stop(now + dur + 0.015);
      this._recordDisposition(seqId, cmd.cueId, "Fallback");
      return true;
    }

    const src = this.ctx.createBufferSource();
    const cg = this.ctx.createGain();
    src.buffer = buf;
    const rate = clamp(cmd.playbackRate || 1.0, 0.5, 2.0);
    if (rate !== 1) src.playbackRate.setValueAtTime(rate, now);
    const baseGain = clamp(
      this._computeCalibratedCueGain(cmd) * (panCfg ? this._computeSpatialDistanceTaper(panCfg) : 1.0),
      0.001,
      SFX_MAX_RUNTIME_TRIM,
    );
    if (panCfg && this._computeSpatialDistanceTaper(panCfg) <= 0.0001) {
      this._recordDisposition(seqId, cmd.cueId, "Suppressed");
      return false;
    }
    cg.gain.setValueAtTime(baseGain, now);
    let pan = null;
    if (panCfg) {
      pan = this._createPanner(panCfg);
    }
    if (pan) { src.connect(pan); pan.connect(cg); } else { src.connect(cg); }
    cg.connect(bus);
    // Polyphony-normalized voice registration guarantees sum of concurrent SFX voice gains <= single-voice ceiling (`SOL-R1-02`).
    const voiceEntry = this._registerActiveSfxVoice(cmd.cueId, cg, baseGain, () => {
      try { src.stop(); } catch {}
      try { src.disconnect(); pan?.disconnect(); cg.disconnect(); } catch {}
    });
    if (!voiceEntry) {
      this._recordDisposition(seqId, cmd.cueId, "Suppressed");
      return false;
    }
    this._sfxDecodedPlays++;
    src.onended = () => {
      this._unregisterActiveSfxVoice(voiceEntry);
      try { src.disconnect(); pan?.disconnect(); cg.disconnect(); } catch {}
    };
    src.start(now);
    this._recordDisposition(seqId, cmd.cueId, "Played");
    return true;
  }

  _execCue(raw, fromGesture = false, forceNonSpatial = false) {
    if (!raw) return false;
    let cmd;
    try { cmd = typeof raw === "string" ? JSON.parse(raw) : raw; } catch { return false; }
    if (!cmd?.cueId) return false;

    if (!this.ctx || this.ctx.state === "closed") {
      if (fromGesture) this.initGraph();
      if (!this.ctx) return this._enqueueSfx(cmd, forceNonSpatial);
    }
    if (!this.isAudioRunning()) {
      if (fromGesture) this.unlock(true);
      if (!this.isAudioRunning()) return this._enqueueSfx(cmd, forceNonSpatial);
    }
    return this._executeParsedCue(cmd, forceNonSpatial);
  }

  _plan(kind, argStr = "", argInt = 0, opts = {}, fromGesture = false, forceNonSpatial = false) {
    const hasCoords = typeof opts?.x === "number" && typeof opts?.y === "number" && typeof opts?.z === "number";
    const validPos = hasCoords && isFiniteInBounds(opts.x) && isFiniteInBounds(opts.y) && isFiniteInBounds(opts.z);
    if (hasCoords && !validPos && SPATIAL_REMOTE_CUES.has(argStr)) {
      this._invalidSpatialDegrades++;
    }
    const raw = mc_audio_plan_cue(
      kind, argStr, argInt | 0,
      opts?.gain ?? -1, opts?.playbackRate ?? -1,
      validPos, validPos ? opts.x : 0, validPos ? opts.y : 0, validPos ? opts.z : 0,
    );
    if (raw) return this._execCue(raw, fromGesture, forceNonSpatial);
    // Fallback resolution if kernel returned empty for a newly registered cue (e.g. combat_swing/combat_glance/stalker_telegraph)
    if ((kind === "cue" || kind === "frame_event") && argStr && this.cueMeta.has(argStr) && !this.muted) {
      const built = this._buildFallbackCueCmd(argStr, validPos ? opts : { ...opts, x: undefined, y: undefined, z: undefined });
      if (built) return this._execCue(built, fromGesture, forceNonSpatial);
    }
    if ((kind === "cue" || kind === "frame_event") && argStr && !this.cueMeta.has(argStr)) {
      this._sfxUnknownCues++;
      this._sfxDroppedCount++;
      this._recordDisposition(++this._sfxSeq, argStr, "Rejected");
    }
    return false;
  }

  playCue(id, opts = {}) {
    if (id && this._isSfxReady()) {
      const v3Repl = this._resolveReplacedV3Cue(id);
      if (v3Repl) return this.playV3Cue(v3Repl, opts);
    }
    if (id && !this.cueMeta.has(id) && this.hasV3Cue(id)) {
      return this.playV3Cue(id, opts);
    }
    return this._plan("cue", id, 0, opts, false);
  }
  playBreak(bid, pos = null, opts = null) { this.unlock(true); return this._plan("break", "", bid, { ...(pos || {}), ...(opts || {}) }, true, true); }
  playPlace(bid, pos = null) { this.unlock(true); return this._plan("place", "", bid, pos || {}, true, true); }
  playSplash(entering = true, pos = null) { return this._plan("splash", "", entering ? 1 : 0, pos || {}, false, true); }
  playLand(spd = 5) { return this._plan("land", "", 0, { gain: spd }, false, true); }
  playSlot() {
    this.unlock(true);
    if (this._isSfxReady() && this.sfxV3Loaded && this.sfxV3Cues.has("dir.ui.slot_select")) {
      return this.playV3Cue("dir.ui.slot_select", { fromGesture: true, forceNonSpatial: true });
    }
    return this._plan("cue", "ui_click", 0, { gain: 1.0 }, true, true);
  }
  playUiClick() {
    this.unlock(true);
    if (this._isSfxReady()) {
      const v3Repl = this._resolveReplacedV3Cue("ui_click");
      if (v3Repl) return this.playV3Cue(v3Repl, { fromGesture: true, forceNonSpatial: true });
    }
    return this._plan("cue", "ui_click", 0, { gain: 1.0 }, true, true);
  }
  playCraft() { this.unlock(true); return this._plan("craft", "", 0, {}, true, true); }
  playChestOpen(pos = null) { this.unlock(true); return this._plan("chest_open", "", 0, pos || {}, true, true); }
  playSmelt(pos = null) { this.unlock(true); return this._plan("smelt", "", 0, pos || {}, true, true); }
  playEat() { this.unlock(true); return this._plan("eat", "", 0, {}, true, true); }
  playHurt() { return this._plan("hurt", "", 0, {}, false, true); }
  playCombatSwing() { this.unlock(true); return this._plan("cue", "combat_swing", 0, { gain: 0.85 }, true, true); }
  playCombatGlance() { return this._plan("cue", "combat_glance", 0, { gain: 0.85 }, false, true); }
  playStalkerTelegraph(pos = null) {
    if (this._isSfxReady()) {
      const v3Repl = this._resolveReplacedV3Cue("stalker_telegraph");
      if (v3Repl) return this.playV3Cue(v3Repl, { gain: 0.9, ...(pos || {}) });
    }
    return this._plan("cue", "stalker_telegraph", 0, { gain: 0.9, ...(pos || {}) }, false, false);
  }
  playShrineChime(pos = null) { this.unlock(true); return this._plan("shrine_chime", "", 0, pos || {}, true, true); }

  playToggleTime(isMid) {
    this.unlock(true);
    const res = JSON.parse(mc_audio_plan_cue("toggle_time", "", isMid ? 1 : 0, 1, 1, false, this.ctx?.currentTime || 0, 0, 0));
    if (this._ostOwnsMusicBus()) {
      this._fadeLegacyBeds(0.04);
    } else {
      this._applyMusicCmd(res.music);
    }
    return res.cue ? this._execCue(res.cue, true, true) : false;
  }

  consumeEvents(raw) {
    if (!raw) return 0;
    let list = raw;
    if (typeof raw === "string") {
      if (raw.length < 3) return 0;
      try { list = JSON.parse(raw); } catch { return 0; }
    }
    let n = 0;
    if (Array.isArray(list)) {
      for (const ev of list) {
        if (!ev?.cue) continue;
        const evOpts = ev.emitterId ? { ...ev, emitterId: ev.emitterId } : ev;
        const v3Repl = this._isSfxReady() ? this._resolveReplacedV3Cue(ev.cue) : null;
        if (v3Repl) {
          if (this.playV3Cue(v3Repl, evOpts)) n++;
        } else if (!this.cueMeta.has(ev.cue) && this.hasV3Cue(ev.cue)) {
          if (this.playV3Cue(ev.cue, evOpts)) n++;
        } else if (this._plan("frame_event", ev.cue, 0, evOpts, false)) {
          n++;
        }
      }
    }
    return n;
  }

  updateFootsteps(d, o = {}) {
    const raw = mc_audio_footstep(
      d, Boolean(o.inWater), o.onGround ?? true, Boolean(o.flying),
      (o.groundBlockId ?? 1) | 0, o.active ?? true, 0, false, false,
    );
    return raw ? this._execCue(raw, false, true) : false;
  }

  playStep(inW = false, spr = false, bid = 1) {
    const raw = mc_audio_footstep(
      0, inW, true, false, bid | 0, true, nowPerfMs(), true, spr,
    );
    return raw ? this._execCue(raw, false, true) : false;
  }

  setOstMode(mode) {
    const info = JSON.parse(mc_audio_ost_cmd("set_mode", mode === "album" ? "album" : "adaptive", 0, false, 0));
    if (this._ostActiveDeck?.el) {
      this._ostActiveDeck.looping = Boolean(info.shouldLoop);
      this._ostActiveDeck.el.loop = Boolean(info.shouldLoop);
    }
    if (this._ostStandbyDeck?.el) {
      this._ostStandbyDeck.looping = Boolean(info.shouldLoop);
      this._ostStandbyDeck.el.loop = Boolean(info.shouldLoop);
    }
    return info.mode;
  }

  selectOstTrack(idOrIdx, { preview = false } = {}) {
    this.unlock(true);
    const res = JSON.parse(typeof idOrIdx === "number"
      ? mc_audio_ost_cmd("select_index", "", idOrIdx | 0, Boolean(preview), 0)
      : mc_audio_ost_cmd("select_id", String(idOrIdx || ""), 0, Boolean(preview), 0));
    this._applyOstAction(res.action, { fromGesture: true, force: true });
    return this.ostTrackMap.get(res.info.currentTrackId) || { id: res.info.currentTrackId, title: res.info.currentTrackTitle };
  }

  stepOstTrack(delta = 1, { preview = false } = {}) {
    this.unlock(true);
    const res = JSON.parse(mc_audio_ost_cmd("step", "", delta | 0, Boolean(preview), 0));
    this._applyOstAction(res.action, { fromGesture: true, force: true });
    return this.ostTrackMap.get(res.info.currentTrackId) || { id: res.info.currentTrackId, title: res.info.currentTrackTitle };
  }

  getOstInfo() {
    const i = this._info();
    const cur = this.ostTrackMap.get(i.currentTrackId) || null;
    const deck = this._ostActiveDeck;
    const deckEl = deck?.el;
    const deckPlaying = this._isOstDeckActivelyPlaying();
    const status = this._recomputeOstStatus();
    const playingTrackId = deckPlaying ? deck.trackId : "";

    let playbackStatus = "idle";
    if (status === "Mute") playbackStatus = "muted";
    else if (status === "Retry") playbackStatus = "retry";
    else if (status === "Verified") playbackStatus = "soundtrack";
    else if (status === "DirectUnverified") playbackStatus = "direct_unverified";
    else if (status === "Loading" || status === "Probing") playbackStatus = "loading";
    else if (status === "NeedsGesture") playbackStatus = "idle";
    else if (this.isAudioRunning() && !this._ostOwnsMusicBus() && this._rms(this.analysers.music) > 0.0005) playbackStatus = "fallback";

    return {
      title: this.ostAlbum.title || i.title,
      subtitle: this.ostAlbum.subtitle || i.subtitle,
      trackCount: this.ostAlbum.tracks.length || i.trackCount,
      renderedCount: i.renderedCount,
      mode: i.mode,
      usingAlbumAudio: i.usingAlbumAudio,
      currentTrackId: i.currentTrackId,
      currentTrackNumber: i.currentTrackNumber,
      currentTrackTitle: cur?.title || i.currentTrackTitle,
      currentTrackSubtitle: cur?.subtitle || "",
      currentKeyMode: cur?.key_mode || i.currentKeyMode,
      currentChapter: cur?.chapter || "",
      tracks: this.ostAlbum.tracks,
      playbackStatus,
      routeStatus: status,
      enableReachable: this._isEnableReachable(),
      liveVoices: this._countLiveVoices(),
      attemptId: this._ostAttemptSeq,
      playingTrackId,
      deckPlaying,
      deckTimeSec: deckEl?.currentTime ?? 0,
      deckRouted: false,
      deckReadyState: deckEl ? deckEl.readyState : 0,
      deckPaused: deckEl ? deckEl.paused : true,
    };
  }

  _rms(an) {
    if (!an || !this._meterBuf) return 0;
    try {
      an.getFloatTimeDomainData(this._meterBuf);
      let s = 0;
      for (let i = 0; i < this._meterBuf.length; i++) s += this._meterBuf[i] * this._meterBuf[i];
      return Math.sqrt(s / this._meterBuf.length);
    } catch {
      return 0;
    }
  }

  getDebugInfo() {
    const i = this._info();
    const all = Array.from(this.cueMeta.keys()).sort();
    const mR = this._rms(this.analysers.master);
    const muR = this._rms(this.analysers.music);
    const aR = this._rms(this.analysers.ambience);
    const sR = this._rms(this.analysers.sfx);
    const ost = this.getOstInfo();
    const effMaster = this.masterGain ? Number(clamp(this.masterGain.gain.value, 0, 1.0).toFixed(3)) : 0;
    const hr = this._headroomPlan || INITIAL_HEADROOM;
    const limiterThresholdDb = this.compressor ? Number(this.compressor.threshold.value.toFixed(2)) : (hr.limiterThresholdDb ?? -1.5);
    const limiterRatio = this.compressor ? Number(this.compressor.ratio.value.toFixed(1)) : (hr.limiterRatio ?? 12.0);
    const limiterKneeDb = this.compressor ? Number(this.compressor.knee.value.toFixed(2)) : (hr.limiterKneeDb ?? 2.0);
    const limiterAttackSec = this.compressor ? Number(this.compressor.attack.value.toFixed(4)) : (hr.limiterAttackSec ?? 0.002);
    const signalPresent = mR > 0.0005 || ost.routeStatus === "Verified";
    const audible = signalPresent && !i.muted && effMaster > 0.001;
    this._pruneSfxQueue(nowPerfMs());

    return {
      schema: this.manifestSchema || "selunecraft-audio-manifest/2",
      manifestLoaded: this.manifestLoaded,
      totalCues: this.cueMeta.size,
      loadedCues: this.buffers.size,
      decodedCueIds: Array.from(this.buffers.keys()).sort(),
      missingCueIds: all.filter((id) => !this.buffers.has(id)),
      failedDecodeIds: Array.from(this.failedDecodeIds).sort(),
      fallbackCount: Math.max(i.fallbackCount || 0, this._sfxFallbackPlays),
      decodedPlays: this._sfxDecodedPlays,
      unknownCueCount: this._sfxUnknownCues,
      contextState: this.ctx ? this.ctx.state : "uninitialized",
      effectiveMasterGain: effMaster,
      preLimiterMasterGain: effMaster,
      downstreamBoost: hr.downstreamBoost ?? 1.0,
      limiterThresholdDb,
      limiterKneeDb,
      limiterRatio,
      limiterAttackSec,
      headroomPlan: hr,
      listenerWrites: this._listenerWrites,
      listenerOrderViolations: this._listenerOrderViolations,
      invalidListenerPoseCount: this._invalidListenerPoseCount,
      invalidSpatialDegrades: this._invalidSpatialDegrades,
      listenerFrame: this._listenerFrame,
      listenerEpoch: this._listenerEpoch,
      currentFrame: this._currentFrame,
      currentEpoch: this._currentEpoch,
      eyeUnderwater: i.eyeUnderwater,
      underwaterCutoffHz: this.underwaterFilter ? Math.round(this.underwaterFilter.frequency.value) : (i.eyeUnderwater ? INIT.underwaterCutoffHz : INIT.airCutoffHz),
      underwaterTargetHz: INIT.underwaterCutoffHz,
      airCutoffHz: INIT.airCutoffHz,
      activeMusicBed: i.activeMusicBed,
      musicActive: Boolean(
        this.ostDeckPlaying ||
        (this.ctx?.state === "running" &&
          i.musicActive &&
          ((this.musicNodes.day?.gain?.gain?.value ?? 0) > 0.01 ||
            (this.musicNodes.night?.gain?.gain?.value ?? 0) > 0.01)),
      ),
      musicStarted: Boolean(this.ostDeckPlaying || (this.ctx?.state === "running" && i.musicStarted)),
      musicDayGain: this.musicNodes.day ? Number(this.musicNodes.day.gain.gain.value.toFixed(3)) : 0,
      musicNightGain: this.musicNodes.night ? Number(this.musicNodes.night.gain.gain.value.toFixed(3)) : 0,
      ambienceStarted: i.ambienceStarted,
      crossfadeDurationSec: OST_CROSSFADE_SEC,
      footstepStrideBlocks: INIT.footstepStrideBlocks,
      shrinePannerPos: [...INIT.shrinePos],
      volumes: i.volumes,
      muted: i.muted,
      buses: ["music", "ambience", "sfx"],
      ostTransport: "unrouted_dual_deck",
      ostDirectMode: false,
      ostRouteStatus: ost.routeStatus,
      ostActiveId: ost.playingTrackId || this._ostActiveDeck?.trackId || "",
      ostDesiredId: this.ostDesiredTrack?.trackId || "",
      ostDeckPlaying: ost.deckPlaying,
      ostStandbyFailedTrackId: this._ostStandbyFailedTrackId || null,
      ostStandbyError: this._ostStandbyError || null,
      ostDeckTimeSec: Number((ost.deckTimeSec || 0).toFixed(3)),
      ostFullTrackDecodes: this._ostFullTrackDecodes,
      ostRoutedNodes: this._ostRoutedNodes,
      ostSwitchCount: this._ostSwitchCount,
      ostSwitches60s: this._pruneOstSwitches60s(),
      ostActiveIdsSeen: Array.from(this._ostActiveIdsSeen),
      ostCrossfadeHistory: this._ostCrossfadeHistory.slice(),
      liveVoices: ost.liveVoices,
      attemptId: this._ostAttemptSeq,
      directorAttemptId: this._ostDirectorAttemptId,
      reducedCtxRunning: this._reducedCtxRunning,
      reducedDeckPlaying: this._reducedDeckPlaying,
      manifestState: this._ostManifestState,
      albumState: this._ostAlbumState,
      enableReachable: ost.enableReachable,
      sfxReady: this._isSfxReady(),
      sfxQueueLen: this._sfxPendingPayloads.size,
      activeSfxVoices: this._activeSfxVoices.size,
      sfxDroppedCount: this._sfxDroppedCount,
      sfxExpiredCount: this._sfxExpiredCount,
      sfxV3: {
        schema: this.sfxV3Schema,
        manifestLoaded: this.sfxV3Loaded,
        totalCues: this.sfxV3Cues.size,
        decodedVariants: this.sfxV3Buffers.size,
        failedVariants: this.sfxV3FailedPaths.size,
        decodedPlays: this._sfxV3DecodedPlays,
        fallbackPlays: this._sfxV3FallbackPlays,
        cooldownSkips: this._sfxV3CooldownSkips,
        polyphonySkips: this._sfxV3PolyphonySkips,
        lastCue: this._sfxV3LastCue,
        lastVariantPath: this._sfxV3LastVariantPath,
      },
      duckGainDb: Number(this._duckCurrentDb.toFixed(2)),
      duckHoldDb: Number(this._duckLastHoldDb.toFixed(2)),
      duckPeakDb: Number(this._duckPeakDb.toFixed(2)),
      duckPhase: this._duckPhase,
      graph: {
        hasContext: Boolean(this.ctx),
        hasMusicBus: Boolean(this.buses.music),
        hasAmbienceBus: Boolean(this.buses.ambience),
        hasSfxBus: Boolean(this.buses.sfx),
        hasUnderwaterLowpass: Boolean(this.underwaterFilter),
        hasDynamicsCompressor: Boolean(this.compressor),
        hasMasterGain: Boolean(this.masterGain),
        spatialPanningModel: "equalpower",
      },
      lastCue: this._sfxLastCue || i.lastCue,
      lastCuePerfMs: Number.isFinite(this._sfxLastCuePerfMs) ? this._sfxLastCuePerfMs : null,
      eventsPlayed: Math.max(i.eventsPlayed || 0, this._sfxLocalEventsPlayed),
      lastError: this.lastError,
      resumeAttempts: this._resumeAttempts,
      ost,
      meters: {
        masterRms: +mR.toFixed(5),
        masterDb: +mc_audio_rms_db(mR).toFixed(1),
        musicRms: +muR.toFixed(5),
        musicDb: +mc_audio_rms_db(muR).toFixed(1),
        ambienceRms: +aR.toFixed(5),
        ambienceDb: +mc_audio_rms_db(aR).toFixed(1),
        sfxRms: +sR.toFixed(5),
        sfxDb: +mc_audio_rms_db(sR).toFixed(1),
        signalPresent,
        audible,
      },
    };
  }
}

export { SoundMixer as SoundSynth };
