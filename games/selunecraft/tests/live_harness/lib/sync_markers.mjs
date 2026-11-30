#!/usr/bin/env node
/**
 * Audio/PCM synchronization marker driver & cue event timeline recorder.
 *
 * Drives `window.__selunecraftFaultHooks.emitSyncPulsePair()` (two UI pulses 500 ms apart)
 * and records aligned game monotonic timestamps, AudioContext timestamps, active music
 * windows, excluded mute/isolated windows, and isolated/mixed SFX cue windows into
 * `cueEvents.json` for `analyze_pcm.py`.
 */

import fs from "node:fs";
import path from "node:path";
import { performance } from "node:perf_hooks";
import { sleep } from "./cdp_driver.mjs";

export const CUE_TIMELINE_SCHEMA = "selunecraft-cue-timeline/1";
export const DEFAULT_SYNC_SPACING_MS = 500;
export const DEFAULT_CUE_WINDOW_MS = 150;

/**
 * Trigger `window.__selunecraftFaultHooks.emitSyncPulsePair()` inside a CDP page
 * and read back both the immediate return value and `getSyncPulseLog()`.
 */
export async function emitSyncPulsePair(page, { spacingMs = DEFAULT_SYNC_SPACING_MS, settleMs = 350 } = {}) {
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
    let rawReturn = null;
    try {
      rawReturn = hooks.emitSyncPulsePair.length > 0
        ? await hooks.emitSyncPulsePair({ spacingMs: spacing })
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
    await sleep(Math.max(0, spacingMs + settleMs));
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
    measuredSpacingMs: pulses.length >= 2 ? Number((pulses[1].gameMonoMs - pulses[0].gameMonoMs).toFixed(3)) : null,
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

  // Prefer the last 2 structured entries from getSyncPulseLog() if populated
  if (log.length >= 2) {
    const tail = log.slice(-2);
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

  // Fallback to rawReturn formats: array of 2 timestamps/objects, or { pulse1Ms, pulse2Ms }, or { pulses: [...] }
  const rawArr = Array.isArray(raw)
    ? raw
    : (Array.isArray(raw?.pulses) ? raw.pulses : null);
  if (rawArr && rawArr.length >= 2) {
    for (let i = 0; i < 2; i++) {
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

  if (raw && typeof raw === "object") {
    const p1 = Number(raw.pulse1Ms ?? raw.firstMs ?? raw.t1Ms ?? NaN);
    const p2 = Number(raw.pulse2Ms ?? raw.secondMs ?? raw.t2Ms ?? NaN);
    if (Number.isFinite(p1) && Number.isFinite(p2)) {
      return [
        { index: 0, gameMonoMs: p1, audioTimeSec: raw.pulse1AudioSec ?? null, freqHz: raw.freqHz ?? null },
        { index: 1, gameMonoMs: p2, audioTimeSec: raw.pulse2AudioSec ?? null, freqHz: raw.freqHz ?? null },
      ];
    }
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
    this.events = [];
    this._activeMusicStart = null;
    this._activeMusicMeta = null;
    this._excludedStart = null;
    this._excludedReason = null;
    this._eventSeq = 1;
  }

  hostOffsetSec(hostMonoMs = performance.now()) {
    return Number(((hostMonoMs - this.captureStartMonoMs) / 1000).toFixed(4));
  }

  startPhase(name, gameMonoMs = null, meta = {}) {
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
    if (!entry) return;
    entry.endOffsetSec = this.hostOffsetSec();
    entry.endGameMonoMs = gameMonoMs;
    if (extraMeta && Object.keys(extraMeta).length > 0) {
      entry.meta = { ...entry.meta, ...extraMeta };
    }
  }

  beginActiveMusic({ trackId = null, phase = "", reason = "active_ost" } = {}) {
    if (this._activeMusicStart !== null) return;
    this._activeMusicStart = this.hostOffsetSec();
    this._activeMusicMeta = { trackId, phase, reason };
  }

  endActiveMusic({ trackId = null, reason = null } = {}) {
    if (this._activeMusicStart === null) return;
    const endOffsetSec = this.hostOffsetSec();
    this.activeMusicIntervals.push({
      startOffsetSec: this._activeMusicStart,
      endOffsetSec,
      trackId: trackId ?? this._activeMusicMeta?.trackId ?? null,
      phase: this._activeMusicMeta?.phase || "",
      reason: reason ?? this._activeMusicMeta?.reason ?? "active_ost",
    });
    this._activeMusicStart = null;
    this._activeMusicMeta = null;
  }

  beginExcluded(reason) {
    if (this._excludedStart !== null) this.endExcluded();
    this._excludedStart = this.hostOffsetSec();
    this._excludedReason = reason;
  }

  endExcluded() {
    if (this._excludedStart === null) return;
    this.excludedIntervals.push({
      startOffsetSec: this._excludedStart,
      endOffsetSec: this.hostOffsetSec(),
      reason: this._excludedReason || "excluded",
    });
    this._excludedStart = null;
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
    for (const ev of this.events) {
      const bucket = ev.category === "mixed_sfx" ? mixedCounts : isolatedCounts;
      bucket[ev.kind] = (bucket[ev.kind] || 0) + 1;
    }
    return {
      schema: CUE_TIMELINE_SCHEMA,
      seed: this.seed,
      url: this.url,
      captureStartEpochMs: this.captureStartEpochMs,
      captureStartIso: new Date(this.captureStartEpochMs).toISOString(),
      durationSec: this.hostOffsetSec(),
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
  }

  writeCueEvents(outPath) {
    const resolved = path.resolve(outPath);
    fs.mkdirSync(path.dirname(resolved), { recursive: true });
    const data = this.toJSON();
    fs.writeFileSync(resolved, JSON.stringify(data, null, 2) + "\n", "utf8");
    return data;
  }
}
