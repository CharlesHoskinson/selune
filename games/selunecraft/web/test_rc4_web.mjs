/**
 * SelûneCraft RC4 deterministic Node verification suite for `web/audio.js` and `web/opfs_regions.js`.
 * Run: `node games/selunecraft/web/test_rc4_web.mjs`
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { SoundMixer } from "./audio.js";
import { GenWorkerClient } from "./gen_worker.js";
import { OpfsRegionStore, createMemoryRegionRoot } from "./opfs_regions.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const AUDIO_ROOT = path.join(__dirname, "audio");

function installAudioMocks({ failFirstManifest = false, deferVariantDecodes = false } = {}) {
  let manifestFailsRemaining = failFirstManifest ? 1 : 0;
  let chokeRamps30ms = 0;
  let lastPanner = null;
  const pendingDecodes = [];

  globalThis.fetch = async (url) => {
    const s = String(url);
    if (s.endsWith("sfx_v3_manifest.json") && manifestFailsRemaining > 0) {
      manifestFailsRemaining--;
      throw Object.assign(new Error("manifest timeout"), { name: "TimeoutError" });
    }
    const rel = s.replace(/^\.\/audio\/?/, "");
    const full = path.join(AUDIO_ROOT, rel);
    if (!fs.existsSync(full)) {
      return {
        ok: false,
        status: 404,
        async json() { throw new Error("404"); },
        async arrayBuffer() { throw new Error("404"); },
      };
    }
    const buf = fs.readFileSync(full);
    return {
      ok: true,
      status: 200,
      async json() { return JSON.parse(buf.toString("utf8")); },
      async arrayBuffer() { return buf.buffer.slice(buf.byteOffset, buf.byteOffset + buf.byteLength); },
    };
  };

  const mkParam = (v = 1) => ({
    value: v,
    setValueAtTime(x) { this.value = x; },
    setTargetAtTime(x) { this.value = x; },
    cancelScheduledValues() {},
    linearRampToValueAtTime(x, t) {
      if (x <= 0.001 && Math.abs((t - 1.0) - 0.03) < 0.002) chokeRamps30ms++;
      this.value = x;
    },
    exponentialRampToValueAtTime(x) { this.value = x; },
  });

  const mkNode = () => ({
    gain: mkParam(1),
    frequency: mkParam(440),
    Q: mkParam(1),
    threshold: mkParam(-1.5),
    knee: mkParam(2),
    ratio: mkParam(12),
    attack: mkParam(0.002),
    release: mkParam(0.08),
    playbackRate: mkParam(1),
    connect() {},
    disconnect() {},
    start() {},
    stop() {},
    onended: null,
  });

  globalThis.window = {
    AudioContext: class {
      constructor() {
        this.state = "running";
        this.currentTime = 1.0;
        this.sampleRate = 48000;
        this.destination = {};
        this.listener = {
          positionX: mkParam(0), positionY: mkParam(0), positionZ: mkParam(0),
          forwardX: mkParam(0), forwardY: mkParam(0), forwardZ: mkParam(-1),
          upX: mkParam(0), upY: mkParam(1), upZ: mkParam(0),
        };
      }
      createGain() { return mkNode(); }
      createBiquadFilter() { return mkNode(); }
      createDynamicsCompressor() { return mkNode(); }
      createOscillator() { return mkNode(); }
      createBufferSource() { return mkNode(); }
      createPanner() {
        lastPanner = {
          ...mkNode(),
          positionX: mkParam(0), positionY: mkParam(0), positionZ: mkParam(0),
          refDistance: 1, maxDistance: 100,
        };
        return lastPanner;
      }
      createBuffer(_ch, len) { return { getChannelData: () => new Float32Array(len) }; }
      decodeAudioData() {
        const decoded = { duration: 0.5, length: 24000, sampleRate: 48000, _tag: Symbol("pcm") };
        if (!deferVariantDecodes) return Promise.resolve(decoded);
        return new Promise((resolve) => pendingDecodes.push(() => resolve(decoded)));
      }
      async resume() { this.state = "running"; }
    },
  };

  return {
    getChokeRamps: () => chokeRamps30ms,
    getLastPanner: () => lastPanner,
    flushDecodes: () => {
      while (pendingDecodes.length > 0) pendingDecodes.shift()();
    },
  };
}

function clearVoices(mixer) {
  for (const v of Array.from(mixer._activeSfxVoices)) {
    v.stopFn();
    mixer._unregisterActiveSfxVoice(v);
  }
}

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function createGate() {
  let resolve;
  const promise = new Promise((r) => { resolve = r; });
  return { promise, open: resolve };
}

function wrapRootWithHooks(baseRoot, hooks) {
  function wrapDir(dir) {
    return {
      _memRootId: dir._memRootId,
      async getDirectoryHandle(name, opts) {
        const sub = await dir.getDirectoryHandle(name, opts);
        return wrapDir(sub);
      },
      async getFileHandle(name, opts) {
        const fh = await dir.getFileHandle(name, opts);
        return {
          async getFile() { return fh.getFile(); },
          async createWritable() {
            const w = await fh.createWritable();
            const callIdx = hooks.nextCall();
            return {
              async write(data) {
                if (hooks.onWrite) await hooks.onWrite(callIdx, name, data);
                return w.write(data);
              },
              async close() {
                if (hooks.onClose) await hooks.onClose(callIdx, name);
                return w.close();
              },
              async abort() {
                if (hooks.onAbort) await hooks.onAbort(callIdx, name);
                if (typeof w.abort === "function") return w.abort();
              },
            };
          },
        };
      },
    };
  }
  return wrapDir(baseRoot);
}

const passed = [];
const failed = [];
async function runTest(name, fn) {
  try {
    await fn();
    passed.push(name);
  } catch (err) {
    failed.push({ name, error: err?.stack || String(err) });
  }
}

// --- Part 1: web/audio.js verification ---

await runTest("audio: 23 replaced legacy aliases + 3 mastered v3 looping ambient beds", async () => {
  const mocks = installAudioMocks();
  const m = new SoundMixer("./audio");
  await m.preloadManifest();
  await m.preloadSfxV3Manifest();
  m.initGraph();
  await m._preloadCoreSfxV3Takes();

  assert.equal(m.sfxV3Loaded, true);
  assert.equal(m.sfxV3Cues.size, 206);
  assert.equal(m.sfxV3Replaces.size, 23);

  // Verify all 3 persistent looping ambient beds upgraded to mastered v3 buffers
  m._ensureLoopingBeds();
  assert.equal(m.ambienceNodes.wind?.source, "v3");
  assert.equal(m.ambienceNodes.wind?.v3CueId, "amb.bed.moonmeadow");
  assert.equal(m.ambienceNodes.cave?.source, "v3");
  assert.equal(m.ambienceNodes.cave?.v3CueId, "amb.bed.cave_depths");
  assert.equal(m.ambienceNodes.shrine?.source, "v3");
  assert.equal(m.ambienceNodes.shrine?.v3CueId, "amb.shrine.hum");

  const shrineMix = m.sfxV3Cues.get("amb.shrine.hum").mix;
  assert.equal(m.ambienceNodes.shrine.panner.refDistance, shrineMix.ref_distance);
  assert.equal(m.ambienceNodes.shrine.panner.maxDistance, shrineMix.max_distance);

  // Verify legacy entry points route through v3
  assert.equal(m.playUiClick(), true);
  assert.equal(m.getDebugInfo().sfxV3.lastCue, "dir.ui.click");
  clearVoices(m);

  assert.equal(m.playSlot(), true);
  assert.equal(m.getDebugInfo().sfxV3.lastCue, "dir.ui.slot_select");
  clearVoices(m);

  m._cachedListenerPose = [0, 0, 0, 0, 0];
  m._lastListenerPose = [0, 0, 0, 0, 0];
  m._listenerInitialized = true;
  m._listenerPoseValid = true;
  assert.equal(m.playStalkerTelegraph({ x: 4, y: 0, z: 0 }), true);
  assert.equal(m.getDebugInfo().sfxV3.lastCue, "mob.shadowstalker.telegraph");
  assert.equal(mocks.getLastPanner().refDistance, 2);
  assert.equal(mocks.getLastPanner().maxDistance, 26);
  clearVoices(m);

  assert.equal(m.playCue("mine_stone"), true);
  assert.equal(m.getDebugInfo().sfxV3.lastCue, "act.mine.stone_hit");
  clearVoices(m);

  assert.equal(m.consumeEvents([{ cue: "step_grass" }, { cue: "combat_swing" }]), 2);
  assert.equal(m.getDebugInfo().sfxV3.lastCue, "fx.combat.weapon_swing");
  clearVoices(m);
});

await runTest("audio: decoded-first round-robin prevents V3 -> LEG -> V3 oscillation", async () => {
  const mocks = installAudioMocks({ deferVariantDecodes: true });
  const m = new SoundMixer("./audio");
  await m.preloadManifest();
  await m.preloadSfxV3Manifest();
  m.initGraph();

  // Seed ONLY take 0 (unflagged) as decoded for dir.ui.click while takes 1..3 remain pending
  const entry = m.sfxV3Cues.get("dir.ui.click");
  const take0 = entry.variants[0].path;
  const take1 = entry.variants[1].path;
  m.sfxV3Buffers.set(take0, { duration: 0.3, length: 14400, sampleRate: 48000 });

  // Rapid triggers while take1 is still decoding MUST stay on decoded v3 take0 (zero fallback bounce)
  assert.equal(m.playV3Cue("dir.ui.click", { ignoreCooldown: true }), true);
  clearVoices(m);
  assert.equal(m.playV3Cue("dir.ui.click", { ignoreCooldown: true }), true);
  clearVoices(m);
  assert.equal(m._sfxV3FallbackPlays, 0);
  assert.equal(m._sfxV3DecodedPlays, 2);
  assert.equal(m._sfxV3LastVariantPath, take0);

  // Once sibling decode finishes, next trigger rotates cleanly to take1
  await sleep(15);
  mocks.flushDecodes();
  await sleep(15);
  assert.equal(m.sfxV3Buffers.has(take1), true);
  assert.equal(m.playV3Cue("dir.ui.click", { ignoreCooldown: true }), true);
  assert.equal(m._sfxV3LastVariantPath, take1);
  assert.equal(m._sfxV3FallbackPlays, 0);
  clearVoices(m);
});

await runTest("audio: zero-taper spatial rolloff + manifest bounds on v3 and kernel plans", async () => {
  installAudioMocks();
  const m = new SoundMixer("./audio");
  await m.preloadManifest();
  await m.preloadSfxV3Manifest();
  m.initGraph();
  await m._preloadCoreSfxV3Takes();

  m._cachedListenerPose = [0, 0, 0, 0, 0];
  m._lastListenerPose = [0, 0, 0, 0, 0];
  m._listenerInitialized = true;
  m._listenerPoseValid = true;

  const kPan = m._resolveSpatialPlan(
    { cueId: "stalker_telegraph", spatial: true, panner: { x: 4, y: 0, z: 0, refDistance: 4.5, maxDistance: 48, rolloffFactor: 0.85 } },
    false,
  );
  assert.equal(kPan.refDistance, 2);
  assert.equal(kPan.maxDistance, 26);

  assert.equal(m._computeSpatialDistanceTaper({ x: 10, y: 0, z: 0, maxDistance: 26 }), 1.0);
  const mid = m._computeSpatialDistanceTaper({ x: 22.75, y: 0, z: 0, maxDistance: 26 });
  assert.ok(mid > 0.45 && mid < 0.55, `expected ~0.5 mid taper, got ${mid}`);
  assert.equal(m._computeSpatialDistanceTaper({ x: 26, y: 0, z: 0, maxDistance: 26 }), 0.0);
  assert.equal(m.playStalkerTelegraph({ x: 30, y: 0, z: 0 }), false);
});

await runTest("audio: high-priority telegraph reservation checked BEFORE category cap + 30ms choke", async () => {
  const mocks = installAudioMocks();
  const m = new SoundMixer("./audio");
  await m.preloadManifest();
  await m.preloadSfxV3Manifest();
  m.initGraph();
  await m._preloadCoreSfxV3Takes();

  // Saturate creature category cap (4 active voices) with low-priority creature idles
  const idleCues = [
    "mob.glowsheep.idle",
    "mob.petalhare.idle",
    "mob.pinehorn.idle",
    "mob.moonwisp.idle",
  ];
  for (const id of idleCues) {
    assert.equal(m.playV3Cue(id, { ignoreCooldown: true }), true);
  }
  assert.equal(m._sfxV3ActiveByCat.get("creature"), 4);

  // Another low-priority creature idle MUST be blocked by category cap
  assert.equal(m.playV3Cue("mob.silverwolf.idle", { ignoreCooldown: true }), false);

  // Priority-10 telegraph (also category "creature") MUST bypass soft category cap and preempt with 30ms choke fade
  m._cachedListenerPose = [0, 0, 0, 0, 0];
  m._lastListenerPose = [0, 0, 0, 0, 0];
  m._listenerInitialized = true;
  m._listenerPoseValid = true;
  assert.equal(m.playV3Cue("mob.shadowstalker.telegraph", { x: 3, y: 0, z: 0, ignoreCooldown: true }), true);
  assert.ok(mocks.getChokeRamps() >= 1, "expected 30ms choke fade on preempted voice");

  // Hardened LOW-2 assertion: inspect live active voices directly (not just category counter).
  // Exactly 4 live voices remain (telegraph + 3 surviving creature idles), with >= 3 distinct audible voices.
  assert.equal(m._activeSfxVoices.size, 4);
  const liveVoices = Array.from(m._activeSfxVoices);
  const distinctAudibleCues = new Set(
    liveVoices
      .filter((v) => Number.isFinite(v.baseGain) && v.baseGain > 0 && Number.isFinite(v.gainNode?.gain?.value) && v.gainNode.gain.value > 0)
      .map((v) => v.cueId),
  );
  assert.equal(distinctAudibleCues.has("mob.shadowstalker.telegraph"), true, "telegraph must be live and audible");
  assert.ok(distinctAudibleCues.size >= 3, `expected >= 3 distinct audible voices, got ${distinctAudibleCues.size}`);
  clearVoices(m);
});

await runTest("audio: fx.combat.contact melee hit alias, v3 event helpers, and sfx_v3_catalog parity", async () => {
  installAudioMocks();
  const m = new SoundMixer("./audio");
  await m.preloadManifest();
  await m.preloadSfxV3Manifest();
  m.initGraph();
  await m._preloadCoreSfxV3Takes();

  // Distinct melee hit impact (`fx.combat.contact`) via helper + aliases
  assert.equal(m.resolveV3CueId("combat_contact"), "fx.combat.contact");
  assert.equal(m.resolveV3CueId("combat_hit"), "fx.combat.contact");
  assert.equal(m.resolveV3CueId("melee_hit"), "fx.combat.contact");
  assert.equal(m.resolveV3CueId("melee_contact"), "fx.combat.contact");
  assert.equal(m.playCombatContact(null, { ignoreCooldown: true }), true);
  assert.equal(m.getDebugInfo().sfxV3.lastCue, "fx.combat.contact");
  clearVoices(m);

  assert.equal(m.playCue("melee_hit", { ignoreCooldown: true }), true);
  assert.equal(m.getDebugInfo().sfxV3.lastCue, "fx.combat.contact");
  clearVoices(m);

  assert.equal(m.playCombatCritical(null, { ignoreCooldown: true }), true);
  assert.equal(m.getDebugInfo().sfxV3.lastCue, "fx.combat.critical");
  clearVoices(m);

  // Creature lifecycle helpers (idle, notice, hurt, death, move) + Moonglow, Forge, Conduit, Stingers
  const lifecycleChecks = [
    [() => m.playCreatureIdle("glowsheep", null, { ignoreCooldown: true }), "mob.glowsheep.idle"],
    [() => m.playCreatureNotice("silverwolf", null, { ignoreCooldown: true }), "mob.silverwolf.notice"],
    [() => m.playCreatureHurt("shadowstalker", null, { ignoreCooldown: true }), "mob.shadowstalker.hurt"],
    [() => m.playCreatureDeath("pinehorn", null, { ignoreCooldown: true }), "mob.pinehorn.death"],
    [() => m.playCreatureMove("petalhare", null, { ignoreCooldown: true }), "mob.petalhare.move"],
    [() => m.playV3Event({ domain: "combat", action: "contact", ignoreCooldown: true }), "fx.combat.contact"],
    [() => m.playV3Event({ domain: "moonglow", action: "spawn", ignoreCooldown: true }), "amb.moonglow.spawn"],
    [() => m.playV3Event({ domain: "forge", action: "ignite", ignoreCooldown: true }), "act.forge.ignite"],
    [() => m.playV3Event({ domain: "conduit", action: "power_on", ignoreCooldown: true }), "act.conduit.power_on"],
    [() => m.playV3Event({ domain: "stinger", action: "full_moon", ignoreCooldown: true }), "dir.stinger.full_moon"],
    [() => m.playV3Event({ domain: "stinger", action: "achievement", ignoreCooldown: true }), "dir.ui.achievement"],
  ];
  for (const [fn, expectedCue] of lifecycleChecks) {
    assert.equal(fn(), true, `failed to play ${expectedCue}`);
    assert.equal(m.getDebugInfo().sfxV3.lastCue, expectedCue);
    clearVoices(m);
  }

  // Parity cross-check between shipped sfx_v3_manifest.json and MoonBit src/audio_kernel/sfx_v3_catalog.mbt
  const catalogSrc = fs.readFileSync(path.join(__dirname, "..", "src", "audio_kernel", "sfx_v3_catalog.mbt"), "utf8");
  const manifest = JSON.parse(fs.readFileSync(path.join(AUDIO_ROOT, "sfx_v3", "sfx_v3_manifest.json"), "utf8"));
  assert.ok(catalogSrc.includes(`SFX_V3_TOTAL_CUES : Int32 = ${manifest.cue_count}`));
  assert.ok(catalogSrc.includes(`SFX_V3_TOTAL_VARIANTS : Int32 = ${manifest.variant_count}`));
  for (const cueId of Object.keys(manifest.cues)) {
    assert.ok(catalogSrc.includes(`"${cueId}"`), `sfx_v3_catalog.mbt missing cue ${cueId}`);
  }
});

await runTest("audio: manifest fetch retries with backoff on transient timeout", async () => {
  installAudioMocks({ failFirstManifest: true });
  const m = new SoundMixer("./audio");
  await m.manifestPromise;
  if (m.sfxV3Promise) await m.sfxV3Promise;
  assert.equal(m.sfxV3Loaded, false);
  // Wait for 300ms exponential backoff retry to land automatically
  await sleep(450);
  if (m.sfxV3Promise) await m.sfxV3Promise;
  assert.equal(m.sfxV3Loaded, true);
  assert.equal(m.sfxV3Cues.size, 206);
});

await runTest("audio: per-emitter cooldown lets simultaneous mobs sound independently", async () => {
  installAudioMocks();
  const m = new SoundMixer("./audio");
  await m.preloadManifest();
  await m.preloadSfxV3Manifest();
  m.initGraph();
  await m.preloadSfxV3Cue("mob.glowsheep.hurt", { all: true });

  // mob.glowsheep.hurt has cooldown_ms > 0 and max_voices >= 2 (check manifest or ensure > 0)
  const hurtCue = m.sfxV3Cues.get("mob.glowsheep.hurt");
  assert.ok(hurtCue && hurtCue.mix.cooldown_ms > 0, "expected mob.glowsheep.hurt to have positive cooldown_ms");
  const prevSkips = m._sfxV3CooldownSkips;

  // Mob A plays cleanly
  assert.equal(m.playV3Cue("mob.glowsheep.hurt", { emitterId: "sheep-1" }), true);
  // Same mob A within cooldown is suppressed
  assert.equal(m.playV3Cue("mob.glowsheep.hurt", { emitterId: "sheep-1" }), false);
  assert.equal(m._sfxV3CooldownSkips, prevSkips + 1);
  // Distinct simultaneous mob B with its own emitterId MUST NOT be silenced by mob A's cooldown
  assert.equal(m.playV3Cue("mob.glowsheep.hurt", { emitterId: "sheep-2" }), true);
  assert.equal(m._sfxV3CooldownSkips, prevSkips + 1);
  clearVoices(m);
});

await runTest("audio: consumeEvents with 2 simultaneous mob_slime packets carrying distinct emitterIds plays both", async () => {
  installAudioMocks();
  const m = new SoundMixer("./audio");
  await m.preloadManifest();
  await m.preloadSfxV3Manifest();
  m.initGraph();
  const slimeCueId = m._resolveReplacedV3Cue("mob_slime");
  assert.ok(slimeCueId, "expected mob_slime to resolve to a mastered v3 cue");
  await m.preloadSfxV3Cue(slimeCueId, { all: true });

  m._cachedListenerPose = [0, 0, 0, 0, 0];
  m._lastListenerPose = [0, 0, 0, 0, 0];
  m._listenerInitialized = true;
  m._listenerPoseValid = true;

  const prevSkips = m._sfxV3CooldownSkips;
  const played = m.consumeEvents([
    { cue: "mob_slime", x: 4.0, y: 0, z: 0, emitterId: "mob_1" },
    { cue: "mob_slime", x: 4.1, y: 0, z: 0, emitterId: "mob_2" },
  ]);
  assert.equal(played, 2, "both nearby mobs with distinct emitterIds must sound simultaneously");
  assert.equal(m._sfxV3CooldownSkips, prevSkips);

  // Repeating mob_1 immediately within cooldown MUST be suppressed
  const dupPlayed = m.consumeEvents([
    { cue: "mob_slime", x: 4.0, y: 0, z: 0, emitterId: "mob_1" },
  ]);
  assert.equal(dupPlayed, 0, "same emitterId within cooldown must be suppressed");
  assert.equal(m._sfxV3CooldownSkips, prevSkips + 1);
  clearVoices(m);
});

await runTest("audio: per-cue max_voices=1 is enforced even for priority>=8 (act.player.hurt)", async () => {
  installAudioMocks();
  const m = new SoundMixer("./audio");
  await m.preloadManifest();
  await m.preloadSfxV3Manifest();
  m.initGraph();
  await m.preloadSfxV3Cue("act.player.hurt", { all: true });

  const hurtEntry = m.sfxV3Cues.get("act.player.hurt");
  assert.ok(hurtEntry, "expected act.player.hurt in v3 manifest");
  assert.ok(hurtEntry.mix.priority >= 8, `expected high priority >= 8, got ${hurtEntry.mix.priority}`);
  assert.equal(hurtEntry.mix.max_voices, 1, "expected act.player.hurt max_voices=1");

  const prevPolySkips = m._sfxV3PolyphonySkips;
  assert.equal(m.playV3Cue("act.player.hurt", { ignoreCooldown: true }), true);
  assert.equal(m._sfxV3ActiveByCue.get("act.player.hurt"), 1);
  // Second overlapping trigger MUST be blocked by per-cue max_voices=1 despite priority >= 8
  assert.equal(m.playV3Cue("act.player.hurt", { ignoreCooldown: true }), false);
  assert.equal(m._sfxV3ActiveByCue.get("act.player.hurt"), 1);
  assert.equal(m._sfxV3PolyphonySkips, prevPolySkips + 1);
  clearVoices(m);

  // Priority-10 telegraphs MUST still allow 3 simultaneous voices using their 4-voice reserved pool
  await m.preloadSfxV3Cue("mob.shadowstalker.telegraph", { all: true });
  m._cachedListenerPose = [0, 0, 0, 0, 0];
  m._lastListenerPose = [0, 0, 0, 0, 0];
  m._listenerInitialized = true;
  m._listenerPoseValid = true;
  assert.equal(m.playV3Cue("mob.shadowstalker.telegraph", { x: 3, y: 0, z: 0, ignoreCooldown: true }), true);
  assert.equal(m.playV3Cue("mob.shadowstalker.telegraph", { x: 4, y: 0, z: 0, ignoreCooldown: true }), true);
  assert.equal(m.playV3Cue("mob.shadowstalker.telegraph", { x: 5, y: 0, z: 0, ignoreCooldown: true }), true);
  assert.equal(m._sfxV3ActiveByCue.get("mob.shadowstalker.telegraph"), 3);
  clearVoices(m);
});

// --- Part 3: web/gen_worker.js verification ---

await runTest("gen_worker: single timeout resolves { ok: false, error: 'timeout' } and valid reply resets streak", async () => {
  let fakeWorker = null;
  const client = new GenWorkerClient({
    genTimeoutMs: 35,
    workerFactory: () => {
      fakeWorker = { onmessage: null, onerror: null, postMessage() {}, terminate() {} };
      return fakeWorker;
    },
  });
  const keepAlive = setTimeout(() => {}, 1000);
  try {
    // 2 timeouts stay below threshold (3) so worker remains available
    const r1 = await client.requestChunk("w-rc7", 0, 0, 1);
    assert.equal(r1.ok, false);
    assert.equal(r1.error, "timeout");
    assert.equal(client.isAvailable, true);

    const r2 = await client.requestChunk("w-rc7", 1, 0, 2);
    assert.equal(r2.ok, false);
    assert.equal(r2.error, "timeout");
    assert.equal(client.isAvailable, true);

    // Valid reply resets _consecutiveTimeouts back to 0
    const p3 = client.requestChunk("w-rc7", 2, 0, 3);
    fakeWorker.onmessage({
      data: {
        type: "gen_reply",
        ok: true,
        worldId: "w-rc7",
        cx: 2,
        cz: 0,
        residency: 3,
        bytes: new Uint8Array([1, 2, 3, 4]),
      },
    });
    const r3 = await p3;
    assert.equal(r3.ok, true);
    assert.equal(client._consecutiveTimeouts, 0);
    assert.equal(client.isAvailable, true);
  } finally {
    clearTimeout(keepAlive);
    client.terminate();
  }
});

await runTest("gen_worker: 3 consecutive timeouts or onerror marks isAvailable=false and rejects immediately", async () => {
  const keepAlive = setTimeout(() => {}, 1500);
  try {
    // Subcase A: 3 consecutive timeouts mark worker dead
    const silentClient = new GenWorkerClient({
      genTimeoutMs: 30,
      workerFactory: () => ({ onmessage: null, onerror: null, postMessage() {}, terminate() {} }),
    });
    assert.equal(silentClient.isAvailable, true);
    for (let i = 0; i < 3; i++) {
      const r = await silentClient.requestChunk("w-rc7-dead", i, 0, i + 1);
      assert.equal(r.ok, false);
      assert.equal(r.error, "timeout");
    }
    assert.equal(silentClient.isAvailable, false, "worker must be marked dead after 3 consecutive timeouts");
    const t0 = Date.now();
    const fastFail = await silentClient.requestChunk("w-rc7-dead", 9, 9, 10);
    assert.equal(fastFail.ok, false);
    assert.ok(Date.now() - t0 < 25, "dead worker must reject future requests immediately");
    silentClient.terminate();

    // Subcase B: onerror marks worker dead immediately and rejects in-flight + future requests
    let errWorker = null;
    const crashClient = new GenWorkerClient({
      genTimeoutMs: 500,
      workerFactory: () => {
        errWorker = { onmessage: null, onerror: null, postMessage() {}, terminate() {} };
        return errWorker;
      },
    });
    assert.equal(crashClient.isAvailable, true);
    const pending = crashClient.requestChunk("w-rc7-err", 3, 4, 1);
    errWorker.onerror({ message: "worker load failed" });
    const res = await pending;
    assert.equal(res.ok, false);
    assert.match(res.error, /worker load failed/);
    assert.equal(crashClient.isAvailable, false);
    const after = await crashClient.requestChunk("w-rc7-err", 5, 6, 2);
    assert.equal(after.ok, false);
    assert.match(after.error, /worker load failed/);
    crashClient.terminate();
  } finally {
    clearTimeout(keepAlive);
  }
});

// --- Part 2: web/opfs_regions.js verification ---

await runTest("opfs: 2-handle concurrent race serializes cleanly and preserves distinct chunks", async () => {
  const baseRoot = createMemoryRegionRoot();
  const write1Entered = createGate();
  const write1Release = createGate();
  let calls = 0;
  const hookedRoot = wrapRootWithHooks(baseRoot, {
    nextCall: () => ++calls,
    async onWrite(idx) {
      if (idx === 1) {
        write1Entered.open();
        await write1Release.promise;
      }
    },
  });

  const h1 = await OpfsRegionStore.open("w-rc4-race", { rootHandle: hookedRoot, lockTimeoutMs: 2000, useWebLocks: false });
  const h2 = await OpfsRegionStore.open("w-rc4-race", { rootHandle: hookedRoot, lockTimeoutMs: 2000, useWebLocks: false });

  const p1 = h1.writeChunk(0, 0, 1n, new Uint8Array([1, 1, 1]));
  await write1Entered.promise;
  const p2 = h2.writeChunk(0, 0, 2n, new Uint8Array([2, 2, 2, 2]));
  const p3 = h2.writeChunk(1, 0, 1n, new Uint8Array([9, 8, 7]));
  write1Release.open();

  const [r1, r2, r3] = await Promise.all([p1, p2, p3]);
  assert.equal(r1.status, "durable");
  assert.equal(r2.status, "durable");
  assert.equal(r3.status, "durable");

  const c0 = await h1.readChunk(0, 0);
  const c1 = await h1.readChunk(1, 0);
  assert.equal(c0.ok, true);
  assert.equal(c0.revision, 2n);
  assert.deepEqual(Array.from(c0.bytes), [2, 2, 2, 2]);
  assert.equal(c1.ok, true);
  assert.deepEqual(Array.from(c1.bytes), [9, 8, 7]);
});

await runTest("opfs: pre-close timeout returns structured failure and allows rev 2 to succeed", async () => {
  const baseRoot = createMemoryRegionRoot();
  const write1Entered = createGate();
  const write1Release = createGate();
  let calls = 0;
  let aborted = 0;
  const hookedRoot = wrapRootWithHooks(baseRoot, {
    nextCall: () => ++calls,
    async onWrite(idx) {
      if (idx === 1) {
        write1Entered.open();
        await write1Release.promise;
      }
    },
    async onAbort() { aborted++; },
  });

  const h1 = await OpfsRegionStore.open("w-rc4-preclose", { rootHandle: hookedRoot, lockTimeoutMs: 60, useWebLocks: false });
  const h2 = await OpfsRegionStore.open("w-rc4-preclose", { rootHandle: hookedRoot, lockTimeoutMs: 500, useWebLocks: false });

  const p1 = h1.writeChunk(0, 0, 1n, new Uint8Array([1, 1]));
  await write1Entered.promise;
  const r1 = await p1;
  assert.equal(r1.status, "failed");
  assert.equal(r1.reason, "timeout");
  assert.ok(aborted >= 1, "expected pre-close timeout to abort writable");

  // Rev 2 succeeds cleanly; late-resuming rev 1 cannot overwrite it
  const r2 = await h2.writeChunk(0, 0, 2n, new Uint8Array([2, 2, 2]));
  assert.equal(r2.status, "durable");
  write1Release.open();
  await sleep(20);

  const check = await h2.readChunk(0, 0);
  assert.equal(check.ok, true);
  assert.equal(check.revision, 2n);
  assert.deepEqual(Array.from(check.bytes), [2, 2, 2]);
});

await runTest("opfs: close-phase barrier holds lock + waiter-queue timeout yields structured errors", async () => {
  const baseRoot = createMemoryRegionRoot();
  const closeEntered = createGate();
  const closeRelease = createGate();
  let calls = 0;
  const hookedRoot = wrapRootWithHooks(baseRoot, {
    nextCall: () => ++calls,
    async onClose(idx) {
      if (idx === 1) {
        closeEntered.open();
        await closeRelease.promise;
      }
    },
  });

  const h1 = await OpfsRegionStore.open("w-rc4-close-barrier", { rootHandle: hookedRoot, lockTimeoutMs: 50, useWebLocks: false });
  const h2 = await OpfsRegionStore.open("w-rc4-close-barrier", { rootHandle: hookedRoot, lockTimeoutMs: 60, useWebLocks: false });

  // Rev 1 enters close() and pauses past 50ms timeout; close barrier MUST keep holding the lock
  const p1 = h1.writeChunk(0, 0, 1n, new Uint8Array([10, 20]));
  await closeEntered.promise;

  // Queued waiters MUST time out on queue acquisition with structured error objects (never hang or reject)
  const [waitWrite, waitRead, waitLoad] = await Promise.all([
    h2.writeChunk(0, 0, 2n, new Uint8Array([30, 40])),
    h2.readChunk(0, 0),
    h2.loadRegion(0, 0),
  ]);
  assert.equal(waitWrite.status, "failed");
  assert.equal(waitWrite.reason, "timeout");
  assert.equal(waitRead.ok, false);
  assert.equal(waitRead.reason, "timeout");
  assert.equal(waitLoad.ok, false);
  assert.equal(waitLoad.reason, "timeout");

  // Once rev 1's close() settles, rev 1 commits cleanly and subsequent writes/reads succeed without rollback
  closeRelease.open();
  const r1 = await p1;
  assert.equal(r1.status, "durable");

  const r2 = await h2.writeChunk(0, 0, 2n, new Uint8Array([30, 40, 50]));
  assert.equal(r2.status, "durable");
  const finalRead = await h2.readChunk(0, 0);
  assert.equal(finalRead.ok, true);
  assert.equal(finalRead.revision, 2n);
  assert.deepEqual(Array.from(finalRead.bytes), [30, 40, 50]);
});

await runTest("opfs: useWebLocks=true serializes across separate handles via navigator.locks.request", async () => {
  const baseRoot = createMemoryRegionRoot();
  const write1Entered = createGate();
  const write1Release = createGate();
  let calls = 0;

  // Wrap root WITHOUT exposing _memRootId so OpfsRegionStore enables Web Locks (`_lockScope === "opfs"`).
  function stripMemId(dir) {
    return {
      async getDirectoryHandle(name, opts) {
        return stripMemId(await dir.getDirectoryHandle(name, opts));
      },
      async getFileHandle(name, opts) {
        const fh = await dir.getFileHandle(name, opts);
        return {
          async getFile() { return fh.getFile(); },
          async createWritable() {
            const w = await fh.createWritable();
            const callIdx = ++calls;
            return {
              async write(data) {
                if (callIdx === 1) {
                  write1Entered.open();
                  await write1Release.promise;
                }
                return w.write(data);
              },
              async close() { return w.close(); },
              async abort() { if (typeof w.abort === "function") return w.abort(); },
            };
          },
        };
      },
    };
  }
  const opfsLikeRoot = stripMemId(baseRoot);

  // Install deterministic exclusive navigator.locks mock
  const lockChains = new Map();
  const lockKeysSeen = [];
  const prevNavDesc = Object.getOwnPropertyDescriptor(globalThis, "navigator");
  Object.defineProperty(globalThis, "navigator", {
    configurable: true,
    writable: true,
    value: {
      locks: {
        request(name, optsOrCb, maybeCb) {
          const cb = typeof optsOrCb === "function" ? optsOrCb : maybeCb;
          lockKeysSeen.push(name);
          const prev = lockChains.get(name) || Promise.resolve();
          let release;
          const next = new Promise((r) => { release = r; });
          lockChains.set(name, prev.then(() => next));
          return prev.then(async () => {
            try {
              return await cb({ name, mode: "exclusive" });
            } finally {
              release();
            }
          });
        },
      },
    },
  });

  try {
    const h1 = await OpfsRegionStore.open("w-rc5-weblocks", { rootHandle: opfsLikeRoot, lockTimeoutMs: 2000, useWebLocks: true });
    const h2 = await OpfsRegionStore.open("w-rc5-weblocks", { rootHandle: opfsLikeRoot, lockTimeoutMs: 2000, useWebLocks: true });
    assert.equal(h1._useWebLocks, true);
    assert.equal(h2._useWebLocks, true);

    const p1 = h1.writeChunk(0, 0, 1n, new Uint8Array([7, 7]));
    await write1Entered.promise;
    const p2 = h2.writeChunk(0, 0, 2n, new Uint8Array([8, 8, 8]));
    write1Release.open();

    const [r1, r2] = await Promise.all([p1, p2]);
    assert.equal(r1.status, "durable");
    assert.equal(r2.status, "durable");
    assert.ok(lockKeysSeen.filter((k) => k === "opfs:w-rc5-weblocks:0:0").length >= 2);

    const finalRead = await h2.readChunk(0, 0);
    assert.equal(finalRead.ok, true);
    assert.equal(finalRead.revision, 2n);
    assert.deepEqual(Array.from(finalRead.bytes), [8, 8, 8]);
  } finally {
    if (prevNavDesc) Object.defineProperty(globalThis, "navigator", prevNavDesc);
    else delete globalThis.navigator;
  }
});

const total = passed.length + failed.length;
console.log(`RC4/RC5 WEB TEST SUITE: ${passed.length}/${total} passed, ${failed.length} failed`);
for (const name of passed) console.log(`  PASS: ${name}`);
for (const f of failed) {
  console.error(`  FAIL: ${f.name}\n${f.error}`);
}
process.exit(failed.length === 0 ? 0 : 1);
