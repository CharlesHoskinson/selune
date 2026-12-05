#!/usr/bin/env node
/**
 * Audio/PCM synchronization marker driver & cue event timeline recorder.
 *
 * Drives `window.__selunecraftFaultHooks.emitSyncPulsePair()` (two UI pulses 500 ms apart)
 * and records aligned game monotonic timestamps, AudioContext timestamps, active music
 * windows, excluded mute/isolated windows, and isolated/mixed SFX cue windows into
 * `cueEvents.json` for the pure-MoonBit PCM analyzer (`tests/live_harness/mbt/`).
 */

import fs from "node:fs";
import path from "node:path";
import { performance } from "node:perf_hooks";
import { sleep } from "./cdp_driver.mjs";

export const CUE_TIMELINE_SCHEMA = "selunecraft-cue-timeline/1";
export const DEFAULT_SYNC_SPACING_MS = 500;
export const DEFAULT_SYNC_SPACING2_MS = 750;
export const DEFAULT_CUE_WINDOW_MS = 150;

/**
 * Trigger `window.__selunecraftFaultHooks.emitSyncPulsePair()` inside a CDP page
 * (3-pulse asymmetric train: 0, +500 ms, +1250 ms) and read back both the immediate
 * return value and `getSyncPulseLog()`.
 */
export async function emitSyncPulsePair(page, { spacingMs = DEFAULT_SYNC_SPACING_MS, spacing2Ms = DEFAULT_SYNC_SPACING2_MS, settleMs = 350 } = {}) {
  const hostBeforeEpochMs = Date.now();
  const hostBeforeMonoMs = performance.now();

  const triggerResult = await page.evalJs(`(async () => {
    const hooks = window.__selunecraftFaultHooks;
    const gameNowBeforeMs = performance.now();
    const dbgBefore = typeof window.__selunecraftAudioDebug === "function" ? window.__selunecraftAudioDebug() : null;
    if (!hooks || typeof hooks.emitSyncPulsePair !== "function") {
      return {
        available: false,
        reason: "window.__selunecraftFaultHooks.emitSyncPulsePair missing",
        gameNowBeforeMs,
        gameNowAfterMs: performance.now(),
        contextState: dbgBefore?.contextState ?? null,
      };
    }
    const spacing = ${Number(spacingMs)};
    const spacing2 = ${Number(spacing2Ms)};
    let rawReturn = null;
    try {
      rawReturn = hooks.emitSyncPulsePair.length > 0
        ? await hooks.emitSyncPulsePair({ spacingMs: spacing, spacing2Ms: spacing2 })
        : await hooks.emitSyncPulsePair();
    } catch (err) {
      return {
        available: true,
        error: String(err?.message || err),
        gameNowBeforeMs,
        gameNowAfterMs: performance.now(),
      };
    }
    return {
      available: true,
      rawReturn,
      gameNowBeforeMs,
      gameNowAfterMs: performance.now(),
      contextState: dbgBefore?.contextState ?? null,
    };
  })()`);

  if (triggerResult?.available && !triggerResult?.error) {
    const hasThird = Number.isFinite(Number(triggerResult?.rawReturn?.perfPulse3Ms));
    const waitMs = spacingMs + (hasThird ? spacing2Ms : 0) + settleMs;
    await sleep(Math.max(0, waitMs));
  }

  const hostAfterEpochMs = Date.now();
  const hostAfterMonoMs = performance.now();

  const logSnapshot = await page.evalJs(`(() => {
    const hooks = window.__selunecraftFaultHooks;
    const gameNowMs = performance.now();
    const dbg = typeof window.__selunecraftAudioDebug === "function" ? window.__selunecraftAudioDebug() : null;
    let pulseLog = null;
    if (hooks && typeof hooks.getSyncPulseLog === "function") {
      try {
        pulseLog = hooks.getSyncPulseLog();
      } catch {
        pulseLog = null;
      }
    }
    return {
      gameNowMs,
      pulseLog: Array.isArray(pulseLog) ? pulseLog : null,
      contextState: dbg?.contextState ?? null,
      ostDeckTimeSec: dbg?.ostDeckTimeSec ?? null,
    };
  })()`);

  const pulses = normalizePulsePair(triggerResult, logSnapshot, spacingMs);

  return {
    available: Boolean(triggerResult?.available),
    ok: Boolean(triggerResult?.available && !triggerResult?.error && pulses.length >= 2),
    error: triggerResult?.error || (triggerResult?.available ? null : triggerResult?.reason || "hook_unavailable"),
    requestedSpacingMs: spacingMs,
    requestedSpacing2Ms: spacing2Ms,
    measuredSpacingMs: pulses.length >= 2 ? Number((pulses[1].gameMonoMs - pulses[0].gameMonoMs).toFixed(3)) : null,
    measuredSpacing2Ms: pulses.length >= 3 ? Number((pulses[2].gameMonoMs - pulses[1].gameMonoMs).toFixed(3)) : null,
    hostBeforeEpochMs,
    hostAfterEpochMs,
    hostBeforeMonoMs,
    hostAfterMonoMs,
    gameNowBeforeMs: triggerResult?.gameNowBeforeMs ?? null,
    gameNowAfterMs: triggerResult?.gameNowAfterMs ?? null,
    pulses,
    rawReturn: triggerResult?.rawReturn ?? null,
    pulseLog: logSnapshot?.pulseLog ?? null,
    contextState: logSnapshot?.contextState ?? triggerResult?.contextState ?? null,
  };
}

function normalizePulsePair(triggerResult, logSnapshot, requestedSpacingMs) {
  const out = [];
  const raw = triggerResult?.rawReturn;
  const log = Array.isArray(logSnapshot?.pulseLog) ? logSnapshot.pulseLog : [];

  // Prefer explicit structured record returned by emitSyncPulsePair (supports 3-pulse asymmetric train!)
  if (raw && typeof raw === "object" && !Array.isArray(raw)) {
    const p1 = Number(raw.perfPulse1Ms ?? raw.pulse1Ms ?? raw.firstMs ?? raw.t1Ms ?? NaN);
    const p2 = Number(raw.perfPulse2Ms ?? raw.pulse2Ms ?? raw.secondMs ?? raw.t2Ms ?? NaN);
    const p3 = Number(raw.perfPulse3Ms ?? raw.pulse3Ms ?? raw.thirdMs ?? raw.t3Ms ?? NaN);
    if (Number.isFinite(p1) && Number.isFinite(p2)) {
      const list = [
        { index: 0, gameMonoMs: p1, audioTimeSec: raw.ctxPulse1Sec ?? raw.pulse1AudioSec ?? null, freqHz: raw.freqHz ?? null },
        { index: 1, gameMonoMs: p2, audioTimeSec: raw.ctxPulse2Sec ?? raw.pulse2AudioSec ?? null, freqHz: raw.freqHz ?? null },
      ];
      if (Number.isFinite(p3)) {
        list.push({ index: 2, gameMonoMs: p3, audioTimeSec: raw.ctxPulse3Sec ?? raw.pulse3AudioSec ?? null, freqHz: raw.freqHz ?? null });
      }
      return list;
    }
  }

  // Fallback to structured entries from getSyncPulseLog() if populated
  if (log.length >= 2) {
    const tail = log.slice(-3);
    for (let i = 0; i < tail.length; i++) {
      const item = tail[i];
      if (typeof item === "number") {
        out.push({ index: i, gameMonoMs: item, audioTimeSec: null, freqHz: null });
      } else if (item && typeof item === "object") {
        const ms = Number(item.gameMonoMs ?? item.perfMs ?? item.timestampMs ?? item.ts ?? item.timeMs ?? NaN);
        if (Number.isFinite(ms)) {
          out.push({
            index: i,
            gameMonoMs: ms,
            audioTimeSec: Number.isFinite(Number(item.audioTimeSec ?? item.ctxTime))
              ? Number(item.audioTimeSec ?? item.ctxTime)
              : null,
            freqHz: Number.isFinite(Number(item.freqHz ?? item.frequencyHz))
              ? Number(item.freqHz ?? item.frequencyHz)
              : null,
          });
        }
      }
    }
    if (out.length >= 2) return out;
    out.length = 0;
  }

  // Fallback to rawReturn formats: array of 2-3 timestamps/objects, or { pulses: [...] }
  const rawArr = Array.isArray(raw)
    ? raw
    : (Array.isArray(raw?.pulses) ? raw.pulses : null);
  if (rawArr && rawArr.length >= 2) {
    for (let i = 0; i < Math.min(3, rawArr.length); i++) {
      const item = rawArr[i];
      const ms = typeof item === "number"
        ? item
        : Number(item?.gameMonoMs ?? item?.perfMs ?? item?.timestampMs ?? item?.ts ?? NaN);
      if (Number.isFinite(ms)) {
        out.push({
          index: i,
          gameMonoMs: ms,
          audioTimeSec: Number.isFinite(Number(item?.audioTimeSec ?? item?.ctxTime))
            ? Number(item?.audioTimeSec ?? item?.ctxTime)
            : null,
          freqHz: Number.isFinite(Number(item?.freqHz ?? item?.frequencyHz))
            ? Number(item?.freqHz ?? item?.frequencyHz)
            : null,
        });
      }
    }
    if (out.length >= 2) return out;
    out.length = 0;
  }

  // Final synthetic timestamp anchor ONLY if hook ran successfully without returning explicit timestamps
  if (triggerResult?.available && !triggerResult?.error && Number.isFinite(triggerResult.gameNowBeforeMs)) {
    const t0 = triggerResult.gameNowBeforeMs;
    return [
      { index: 0, gameMonoMs: t0, audioTimeSec: null, freqHz: null, inferredFromCall: true },
      { index: 1, gameMonoMs: t0 + requestedSpacingMs, audioTimeSec: null, freqHz: null, inferredFromCall: true },
    ];
  }

  return out;
}

/**
 * Records phases, sync pulses, active/excluded music intervals, and isolated/mixed SFX cue windows.
 */
export class CueTimelineRecorder {
  constructor({ seed = 42, url = "" } = {}) {
    this.seed = seed;
    this.url = url;
    this.captureStartEpochMs = Date.now();
    this.captureStartMonoMs = performance.now();
    this.syncPairs = [];
    this.syncPulses = [];
    this.phases = [];
    this.activeMusicIntervals = [];
    this.excludedIntervals = [];
    this.isolatedWindowMs = null;
    this.isolatedBaselineWindowsMs = [];
    this.ostCrossfadeWindows = [];
    this.maxLegacyBedGainAfterOst = null;
    this.events = [];
    this._activeMusicStart = null;
    this._activeMusicStartGameMs = null;
    this._activeMusicMeta = null;
    this._excludedStart = null;
    this._excludedStartGameMs = null;
    this._excludedReason = null;
    this._eventSeq = 1;
    this._lastGameMonoMs = null;
    this._lastHostMonoMs = null;
  }

  noteGameClock(gameMonoMs, hostMonoMs = performance.now()) {
    if (Number.isFinite(gameMonoMs)) {
      this._lastGameMonoMs = gameMonoMs;
      this._lastHostMonoMs = hostMonoMs;
    }
  }

  estimateGameMonoMs(hostMonoMs = performance.now()) {
    if (Number.isFinite(this._lastGameMonoMs) && Number.isFinite(this._lastHostMonoMs)) {
      return Number((this._lastGameMonoMs + (hostMonoMs - this._lastHostMonoMs)).toFixed(2));
    }
    return Number((hostMonoMs - this.captureStartMonoMs).toFixed(2));
  }

  setIsolatedWindow(startGameMs, endGameMs) {
    if (Number.isFinite(startGameMs) && Number.isFinite(endGameMs) && endGameMs > startGameMs) {
      this.isolatedWindowMs = [Number(startGameMs.toFixed(2)), Number(endGameMs.toFixed(2))];
    }
  }

  addIsolatedBaselineWindow(startGameMs, endGameMs) {
    if (Number.isFinite(startGameMs) && Number.isFinite(endGameMs) && endGameMs > startGameMs) {
      this.isolatedBaselineWindowsMs.push([Number(startGameMs.toFixed(2)), Number(endGameMs.toFixed(2))]);
    }
  }

  setOstCrossfadeWindows(history) {
    if (!Array.isArray(history)) return;
    this.ostCrossfadeWindows = history
      .filter((h) => h && Number.isFinite(Number(h.startPerfMs)) && Number.isFinite(Number(h.endPerfMs)) && Number(h.endPerfMs) > Number(h.startPerfMs))
      .map((h) => ({
        from_track_id: h.fromTrackId || "",
        to_track_id: h.toTrackId || "",
        start_ms: Number(h.startPerfMs),
        end_ms: Number(h.endPerfMs),
        duration_ms: Number(h.durationMs ?? (Number(h.endPerfMs) - Number(h.startPerfMs))),
      }));
  }

  hostOffsetSec(hostMonoMs = performance.now()) {
    return Number(((hostMonoMs - this.captureStartMonoMs) / 1000).toFixed(4));
  }

  startPhase(name, gameMonoMs = null, meta = {}) {
    this.noteGameClock(gameMonoMs);
    const entry = {
      name,
      startOffsetSec: this.hostOffsetSec(),
      endOffsetSec: null,
      startGameMonoMs: gameMonoMs,
      endGameMonoMs: null,
      meta,
    };
    this.phases.push(entry);
    return entry;
  }

  endPhase(entry, gameMonoMs = null, extraMeta = {}) {
    this.noteGameClock(gameMonoMs);
    if (!entry) return;
    entry.endOffsetSec = this.hostOffsetSec();
    entry.endGameMonoMs = gameMonoMs;
    if (extraMeta && Object.keys(extraMeta).length > 0) {
      entry.meta = { ...entry.meta, ...extraMeta };
    }
  }

  beginActiveMusic({ trackId = null, phase = "", reason = "active_ost", gameMonoMs = null } = {}) {
    if (this._activeMusicStart !== null) return;
    this.noteGameClock(gameMonoMs);
    this._activeMusicStart = this.hostOffsetSec();
    this._activeMusicStartGameMs = Number.isFinite(gameMonoMs) ? gameMonoMs : this.estimateGameMonoMs();
    this._activeMusicMeta = { trackId, phase, reason };
  }

  endActiveMusic({ trackId = null, reason = null, gameMonoMs = null } = {}) {
    if (this._activeMusicStart === null) return;
    this.noteGameClock(gameMonoMs);
    const endOffsetSec = this.hostOffsetSec();
    const endGameMs = Number.isFinite(gameMonoMs) ? gameMonoMs : this.estimateGameMonoMs();
    this.activeMusicIntervals.push({
      startOffsetSec: this._activeMusicStart,
      endOffsetSec,
      startGameMonoMs: this._activeMusicStartGameMs,
      endGameMonoMs: endGameMs,
      trackId: trackId ?? this._activeMusicMeta?.trackId ?? null,
      phase: this._activeMusicMeta?.phase || "",
      reason: reason ?? this._activeMusicMeta?.reason ?? "active_ost",
    });
    this._activeMusicStart = null;
    this._activeMusicStartGameMs = null;
    this._activeMusicMeta = null;
  }

  beginExcluded(reason, gameMonoMs = null) {
    if (this._excludedStart !== null) this.endExcluded(gameMonoMs);
    this.noteGameClock(gameMonoMs);
    this._excludedStart = this.hostOffsetSec();
    this._excludedStartGameMs = Number.isFinite(gameMonoMs) ? gameMonoMs : this.estimateGameMonoMs();
    this._excludedReason = reason;
  }

  endExcluded(gameMonoMs = null) {
    if (this._excludedStart === null) return;
    this.noteGameClock(gameMonoMs);
    const endGameMs = Number.isFinite(gameMonoMs) ? gameMonoMs : this.estimateGameMonoMs();
    this.excludedIntervals.push({
      startOffsetSec: this._excludedStart,
      endOffsetSec: this.hostOffsetSec(),
      startGameMonoMs: this._excludedStartGameMs,
      endGameMonoMs: endGameMs,
      reason: this._excludedReason || "excluded",
    });
    this._excludedStart = null;
    this._excludedStartGameMs = null;
    this._excludedReason = null;
  }

  async emitSyncPair(page, { spacingMs = DEFAULT_SYNC_SPACING_MS, label = "sync_pair", phase = "phase2_isolated_sfx" } = {}) {
    const res = await emitSyncPulsePair(page, { spacingMs });
    const hostOffsetStartSec = this.hostOffsetSec(res.hostBeforeMonoMs);
    const pairRecord = {
      index: this.syncPairs.length,
      label,
      phase,
      ...res,
      hostOffsetStartSec,
    };
    this.syncPairs.push(pairRecord);

    for (let i = 0; i < res.pulses.length; i++) {
      const p = res.pulses[i];
      const relOffsetMs = i === 0 ? 0 : (p.gameMonoMs - res.pulses[0].gameMonoMs);
      this.syncPulses.push({
        pairIndex: pairRecord.index,
        pulseIndex: i,
        label: `${label}_${i}`,
        phase,
        gameMonoMs: p.gameMonoMs,
        audioTimeSec: p.audioTimeSec,
        freqHz: p.freqHz,
        hostOffsetSec: Number((hostOffsetStartSec + relOffsetMs / 1000).toFixed(4)),
        pairSpacingMs: res.measuredSpacingMs ?? spacingMs,
      });
    }
    return pairRecord;
  }

  recordCueEvent({
    kind,
    cueId = null,
    category = "isolated_sfx",
    phase = "",
    gameMonoMs = null,
    windowMs = DEFAULT_CUE_WINDOW_MS,
    audioSnapshot = null,
    meta = {},
  }) {
    const offsetSec = this.hostOffsetSec();
    const ev = {
      id: this._eventSeq++,
      kind,
      cueId,
      category,
      phase,
      hostOffsetSec: offsetSec,
      windowStartSec: Number(Math.max(0, offsetSec - 0.02).toFixed(4)),
      windowEndSec: Number((offsetSec + windowMs / 1000).toFixed(4)),
      windowMs,
      gameMonoMs,
      duckGainDb: audioSnapshot?.duckGainDb ?? null,
      duckHoldDb: audioSnapshot?.duckHoldDb ?? null,
      duckPeakDb: audioSnapshot?.duckPeakDb ?? null,
      ostActiveId: audioSnapshot?.ostActiveId ?? null,
      sfxDb: audioSnapshot?.meters?.sfxDb ?? null,
      musicDb: audioSnapshot?.meters?.musicDb ?? null,
      eventsPlayed: audioSnapshot?.eventsPlayed ?? null,
      lastCue: audioSnapshot?.lastCue ?? null,
      meta,
    };
    this.events.push(ev);
    return ev;
  }

  finalize() {
    this.endActiveMusic();
    this.endExcluded();
    return this.toJSON();
  }

  toJSON() {
    const isolatedCounts = {};
    const mixedCounts = {};
    const isoCategoryMap = {
      footstep: "footstep",
      air_swing: "air_swing",
      combat_swing: "air_swing",
      combat_strike: "mob_hit",
      mob_hit: "mob_hit",
      hurt_impact: "mob_hit",
      mine_contact: "mining_contact",
      mining_contact: "mining_contact",
      mine_stage: "mining_stage",
      mining_stage: "mining_stage",
      mine_break: "mining_break",
      mining_break: "mining_break",
    };
    const mixedCategoryMap = {
      mixed_footstep: "footstep",
      footstep: "footstep",
      mixed_combat: "combat",
      combat: "combat",
      mixed_mining: "mining",
      mining: "mining",
    };
    const isolatedCues = [];
    const mixedCues = [];
    for (const ev of this.events) {
      const bucket = ev.category === "mixed_sfx" ? mixedCounts : isolatedCounts;
      bucket[ev.kind] = (bucket[ev.kind] || 0) + 1;
      const tMs = Number.isFinite(ev.gameMonoMs) ? ev.gameMonoMs : Number((ev.hostOffsetSec * 1000).toFixed(2));
      if (ev.category === "mixed_sfx") {
        const mapped = mixedCategoryMap[ev.kind];
        if (mapped) {
          const effDuck =
            (Number.isFinite(ev.duckHoldDb) && ev.duckHoldDb < -0.1)
              ? ev.duckHoldDb
              : ((Number.isFinite(ev.duckPeakDb) && ev.duckPeakDb < -0.1)
                ? ev.duckPeakDb
                : ev.duckGainDb);
          mixedCues.push({
            time_ms: tMs,
            category: mapped,
            cue_id: ev.cueId,
            engine_event: ev.lastCue,
            duck_db: effDuck,
            duck_instant_db: ev.duckGainDb,
            duck_hold_db: ev.duckHoldDb,
            duck_peak_db: ev.duckPeakDb,
          });
        }
      } else {
        const mapped = isoCategoryMap[ev.kind];
        if (mapped) {
          isolatedCues.push({
            time_ms: tMs,
            category: mapped,
            cue_id: ev.cueId,
          });
        }
      }
    }

    const firstPair = this.syncPairs.find((p) => p.ok && Array.isArray(p.pulses) && p.pulses.length >= 2);
    const syncPulsesMs = firstPair
      ? firstPair.pulses.map((p) => Number(p.gameMonoMs))
      : undefined;

    const activeIntervalsMs = this.activeMusicIntervals
      .filter((iv) => Number.isFinite(iv.startGameMonoMs) && Number.isFinite(iv.endGameMonoMs) && iv.endGameMonoMs > iv.startGameMonoMs + 250)
      .map((iv) => ({ start_ms: Number(iv.startGameMonoMs.toFixed(2)), end_ms: Number(iv.endGameMonoMs.toFixed(2)), reason: iv.reason }));

    const excludedIntervalsMs = this.excludedIntervals
      .filter((iv) => Number.isFinite(iv.startGameMonoMs) && Number.isFinite(iv.endGameMonoMs) && iv.endGameMonoMs > iv.startGameMonoMs)
      .map((iv) => ({ start_ms: Number(iv.startGameMonoMs.toFixed(2)), end_ms: Number(iv.endGameMonoMs.toFixed(2)), reason: iv.reason }));

    const out = {
      schema: CUE_TIMELINE_SCHEMA,
      timeline_clock: "game",
      seed: this.seed,
      url: this.url,
      captureStartEpochMs: this.captureStartEpochMs,
      captureStartIso: new Date(this.captureStartEpochMs).toISOString(),
      durationSec: this.hostOffsetSec(),
      sync_search_window_ms: [0, 22000],
      active_intervals_ms: activeIntervalsMs,
      excluded_intervals_ms: excludedIntervalsMs,
      syncPulses: this.syncPulses,
      syncPairs: this.syncPairs,
      phases: this.phases,
      activeMusicIntervals: this.activeMusicIntervals,
      excludedIntervals: this.excludedIntervals,
      events: this.events,
      summary: {
        syncPairCount: this.syncPairs.length,
        syncPairsOk: this.syncPairs.filter((p) => p.ok).length,
        syncPulseCount: this.syncPulses.length,
        eventCount: this.events.length,
        isolatedSfxCounts: isolatedCounts,
        mixedSfxCounts: mixedCounts,
      },
    };
    if (syncPulsesMs) {
      out.sync_pulses_ms = syncPulsesMs;
    }
    if (isolatedCues.length > 0) {
      out.isolated_sfx = {
        window_ms: this.isolatedWindowMs || [isolatedCues[0].time_ms - 500, isolatedCues[isolatedCues.length - 1].time_ms + 300],
        baseline_windows_ms: this.isolatedBaselineWindowsMs,
        cues: isolatedCues,
      };
    }
    if (mixedCues.length > 0) {
      out.mixed_sfx = { cues: mixedCues };
    }
    if (Number.isFinite(this.maxLegacyBedGainAfterOst)) {
      out.max_legacy_bed_gain_after_ost_commit = this.maxLegacyBedGainAfterOst;
    }
    if (this.ostCrossfadeWindows.length > 0) {
      out.ost_crossfade_windows_ms = this.ostCrossfadeWindows;
    }
    return out;
  }

  writeCueEvents(outPath) {
    const resolved = path.resolve(outPath);
    fs.mkdirSync(path.dirname(resolved), { recursive: true });
    const data = this.toJSON();
    fs.writeFileSync(resolved, JSON.stringify(data, null, 2) + "\n", "utf8");
    return data;
  }
}
