# Web Audio runtime

The Web Audio port owns browser audio effects. The mixer owns deterministic admission, cue selection, and voice lifetime.

## ADDED Requirements

### Requirement: SWB3-022 Web Audio gesture admission

When the player performs a trusted audio gesture, the Jenevelle Web Audio port shall resume one context for the active session.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-022 fixture
- **WHEN** the acceptance runner executes the case
  > Exercise first gesture, denial, suspend, resume, reset, and stale decode callbacks.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The typed phase and context count match the trace. Disposed contexts stay silent.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-022 mutant
- **WHEN** the runner injects the defect
  > Create an additional context on each gesture or play before unlock.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-022
```

### Requirement: SWB3-023 SFX manifest integrity

When the mixer loads a v3 sound bank, the Jenevelle audio runtime shall verify the declared cue and take inventory.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-023 fixture
- **WHEN** the acceptance runner executes the case
  > Validate 206 cue identities and 554 takes, declared replacement routes, selectors, digests and sample metadata.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The accepted bank matches the pinned manifest with no missing and no duplicated declared take.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-023 mutant
- **WHEN** the runner injects the defect
  > Drop a variant or substitute an unpinned audio file.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-023
```

### Requirement: SWB3-024 Decoded first variation selection

When a cue has more than one decoded take, the Jenevelle mixer shall choose the next eligible take in deterministic round-robin order.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-024 fixture
- **WHEN** the acceptance runner executes the case
  > Delay decodes out of order across the same fixed cue list, then repeat the trigger sequence.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Selection uses decoded takes and keeps one cursor per cue. Undecoded takes never stall playback.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-024 mutant
- **WHEN** the runner injects the defect
  > Wait for an undecoded take before using a ready variant.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-024
```

### Requirement: SWB3-025 Per emitter cooldown

When two emitters request the same cue, the Jenevelle mixer shall apply cooldown independently to each emitter identity.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-025 fixture
- **WHEN** the acceptance runner executes the case
  > Replay adjacent mobs and repeat the first emitter within its cooldown.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Both distinct emitters play once. The repeated emitter is suppressed without advancing another cursor.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-025 mutant
- **WHEN** the runner injects the defect
  > Use one cooldown clock per cue or derive source identity by proximity.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-025
```

### Requirement: SWB3-026 Priority voice reservation

When eligible requests with priority at least ten compete with lower-priority audio, the Jenevelle mixer shall apply the four-voice reserved admission policy.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-026 fixture
- **WHEN** the acceptance runner executes the case
  > Start lower-priority voices and request three simultaneous priority-10 telegraphs with independently ready variants. Also test priority nine and eleven at the reservation boundary.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > All three telegraphs are admitted and reserved active count never exceeds four. Priority nine obeys the ordinary category limit. Priority eleven uses the priority admission path.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-026 mutant
- **WHEN** the runner injects the defect
  > Enforce category cap before priority reservation or admit a fifth reserved voice.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-026
```

### Requirement: SWB3-027 Per cue voice cap

While a player hurt voice is active, the Jenevelle mixer shall suppress overlapping requests for that cue.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-027 fixture
- **WHEN** the acceptance runner executes the case
  > Send two act.player.hurt triggers at priority 8 with cooldown bypassed.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Only one player hurt voice is active. Priority bypass applies only to the soft category cap.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-027 mutant
- **WHEN** the runner injects the defect
  > Apply priority reservation before the hard per-cue cap.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-027
```

### Requirement: SWB3-028 Thirty millisecond choke

When an admitted cue displaces an owned voice, the Jenevelle mixer shall schedule a thirty millisecond choke fade.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-028 fixture
- **WHEN** the acceptance runner executes the case
  > Trigger replacement at a controlled AudioContext time while recording parameter ramps and stop times. Fill the four retiring slots and request another preemption.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > One ramp reaches zero at thirty milliseconds before stop and cleanup. A full retiring pool refuses another preemption until a tail releases its slot.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-028 mutant
- **WHEN** the runner injects the defect
  > Hard-stop the displaced voice or allocate a fifth retiring slot.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-028
```

### Requirement: SWB3-029 Spatial attenuation

When a sound source moves across local or distant world coordinates, the Jenevelle audio runtime shall apply listener-relative spatial positioning with the pinned zero-taper rolloff curve.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-029 fixture
- **WHEN** the acceptance runner executes the case
  > Sample reference distance, maximum distance, one point beyond each boundary, and a floating listener origin past 1,000 blocks (including `x = 2147483656` with a cue 5 blocks away) under a fixed listener orientation.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Relative panner offset, gain, and channel orientation match the reference curve at both local and wide coordinates. Gain is zero beyond the maximum distance.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-029 mutant
- **WHEN** the runner injects the defect
  > Retain nonzero distant gain, swap listener axes, or fall back to non-spatial audio past a 1,000-block coordinate limit.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-029
```

### Requirement: SWB3-030 Ambient loop ownership

When the world changes its active ambient bed, the Jenevelle mixer shall transfer the loop under the current world epoch.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-030 fixture
- **WHEN** the acceptance runner executes the case
  > Start two biome beds, change world, deliver late decodes and dispose the old mixer.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > One permitted loop per bed remains. The old world cannot restart its loop.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-030 mutant
- **WHEN** the runner injects the defect
  > Start a stale ambient loop when its promise finally resolves.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-030
```

### Requirement: SWB3-031 Gameplay cue routing

When a player melee strike damages a mob, the Selunecraft audio router shall emit the combat swing cue for that strike.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-031 fixture
- **WHEN** the acceptance runner executes the case
  > Record real outgoing hit events, incoming hurt, invulnerable glance and air swing in separate cases.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The hit routes to `combat_swing` and `fx.combat.contact`, incoming damage routes to `act.player.hurt`, and glance uses its distinct cue.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-031 mutant
- **WHEN** the runner injects the defect
  > Route outgoing melee damage to act.player.hurt.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-031
```

### Requirement: SWB3-032 Typed audio lifetime

When an audio buffer finishes or faults, the Jenevelle mixer shall settle its ownership once.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-032 fixture
- **WHEN** the acceptance runner executes the case
  > Inject interrupted decodes, stopped sources, duplicate ended callbacks and late callbacks after reset.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The typed port reports the exact failure and all live node and byte counters return to baseline.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-032 mutant
- **WHEN** the runner injects the defect
  > Release a counted voice twice or retain a detached AudioNode.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-032
```

### Requirement: SWB3-078 Streaming soundtrack crossfade

When the soundtrack switches tracks, the Jenevelle Web Audio port shall crossfade the outgoing and incoming media elements with equal-power gain curves over four seconds.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-078 fixture
- **WHEN** the acceptance runner executes the case
  > Switch between two streaming OST tracks using allowlisted `HTMLMediaElement` and `MediaElementAudioSourceNode` bindings driven exclusively from MoonBit across AudioContext time `t` to `t + 4.0` seconds.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Outgoing and incoming gains follow equal-power curves over 4.0 seconds (`4,000` ms) with zero hand-written JavaScript music deck code.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-078 mutant
- **WHEN** the runner injects the defect
  > Use a linear gain ramp that dips summed power at the midpoint or ship hand-written JS music deck logic.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-078
```
