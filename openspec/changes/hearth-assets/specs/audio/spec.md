# Hearth assets: Audio

## ADDED Requirements

### Requirement: HAS-145 Audio plugin

When the audio plugin is added, the Hearth audio module shall insert its global volume, default Linear 1.0, and its default spatial scale, default 1 on every axis, as resources, register the pitch source and, only where the mp3, flac, wav or vorbis feature is enabled, the audio source asset and its loader, and gate the playback, cleanup and position systems, run in PostUpdate after transform propagation, on an available audio output device.

Source: Bevy v0.20.1 `crates/bevy_audio/src/lib.rs:82`, `crates/bevy_audio/src/lib.rs:97`, `crates/bevy_audio/src/lib.rs:108`, `crates/bevy_audio/src/audio_output.rs:326`, `crates/bevy_audio/src/volume.rs:96`, `crates/bevy_audio/src/audio.rs:220`.

Bridge ops: OP-LIFE, OP-AUDIO; bridge gaps: BG-05 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with the default audio plugin
- **WHEN** its resources are read
- **THEN** the global volume is Linear 1.0, the default spatial scale is 1,1,1 and the pitch asset type is registered

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build with a global volume of 0.5
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-145 fails

### Requirement: HAS-146 Playback presets

The Hearth audio module shall define the playback presets ONCE, LOOP, DESPAWN and REMOVE with volume Linear 1.0, speed 1.0, not paused, not muted, not spatial, and no spatial scale, start position or duration, differing only in playback mode, with ONCE as the default.

Source: Bevy v0.20.1 `crates/bevy_audio/src/audio.rs:73`, `crates/bevy_audio/src/audio.rs:87`, `crates/bevy_audio/src/audio.rs:100`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the default playback settings
- **WHEN** they are compared with ONCE
- **THEN** they are equal

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build whose default loops
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-146 fails

### Requirement: HAS-147 Playback setting builders

When a playback settings value is modified through its builder methods, the Hearth audio module shall return a copy with only the named field changed, setting paused or muted to true, the volume, speed or spatial flag to the given value, and the spatial scale, start position or duration to Some of the given value.

Source: Bevy v0.20.1 `crates/bevy_audio/src/audio.rs:118`, `crates/bevy_audio/src/audio.rs:160`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** ONCE settings
- **WHEN** with_speed 2.0 is applied
- **THEN** only the speed differs and equals 2.0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that also resets volume
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-147 fails

### Requirement: HAS-148 Start of playback

When an audio output device is available and an audio player entity has neither an audio sink nor a spatial audio sink and its source asset is loaded, the Hearth audio module shall append its decoder skipped to the start position, limited to the duration and repeated forever in Loop mode, then apply mute, speed, the settings volume multiplied by the global volume and pause in that order, and insert an audio sink, or a spatial audio sink for spatial settings, together with a despawn or remove marker in Despawn or Remove mode.

Source: Bevy v0.20.1 `crates/bevy_audio/src/audio_output.rs:84`, `crates/bevy_audio/src/audio_output.rs:103`, `crates/bevy_audio/src/audio_output.rs:144`, `crates/bevy_audio/src/audio_output.rs:188`, `crates/bevy_audio/src/audio_output.rs:214`, `crates/bevy_audio/src/audio_output.rs:258`, `crates/bevy_audio/src/audio_output.rs:269`.

Bridge ops: OP-LIFE, OP-AUDIO, OP-AUDIO-DECODE; bridge gaps: BG-05, BG-06 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an available audio output device and an entity with an audio player of a loaded 1 second source, non-spatial settings with volume Linear 0.5 and a global volume of Linear 0.5
- **WHEN** the playback system runs
- **THEN** the entity has an audio sink whose volume is Linear 0.25 and no spatial audio sink

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the global volume
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-148 fails

### Requirement: HAS-149 End of playback cleanup

When the audio sink or spatial audio sink of an audio player that carries a despawn or remove marker is empty, the Hearth audio module shall despawn the entity for the despawn marker or remove the player, that sink, the playback settings and the remove marker for the remove marker.

Source: Bevy v0.20.1 `crates/bevy_audio/src/audio_output.rs:284`, `crates/bevy_audio/src/audio_output.rs:295`, `crates/bevy_audio/src/audio_output.rs:303`, `crates/bevy_audio/src/audio_output.rs:313`.

Bridge ops: OP-AUDIO; bridge gaps: BG-05 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** two players of a short source with modes Despawn and Remove
- **WHEN** both finish
- **THEN** the first entity is despawned and the second still exists without its audio player, audio sink, playback settings and remove marker

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps the Remove components
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-149 fails

### Requirement: HAS-150 Spatial listener and scale

The Hearth audio module shall place the ear offsets of a spatial listener created with gap g at minus g over 2 and plus g over 2 on the x axis, transform them by the global transform of the first listener or, with no listener, use the default gap 4 offsets, and multiply emitter and ear positions component-wise by the spatial scale of the settings or else the default spatial scale, where a two-dimensional scale s is s, s, 0.

Source: Bevy v0.20.1 `crates/bevy_audio/src/audio.rs:191`, `crates/bevy_audio/src/audio.rs:215`, `crates/bevy_audio/src/audio_output.rs:53`, `crates/bevy_audio/src/audio_output.rs:126`, `crates/bevy_audio/src/audio_output.rs:339`, `crates/bevy_audio/src/audio_output.rs:370`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a listener with gap 4 and an identity global transform, and a spatial player whose settings have a 2D scale of 0.5
- **WHEN** playback starts and its ear positions are read
- **THEN** the ear offsets are -2,0,0 and 2,0,0 and the scaled ears are at -1,0,0 and 1,0,0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that puts both ears at the listener origin
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-150 fails

### Requirement: HAS-151 Sink controls

When an audio sink or spatial audio sink is controlled, the Hearth audio module shall report the set volume and speed, pause, play and toggle playback, mute by setting the sink volume to 0 while keeping the volume held before muting, store a volume set on a muted sink without unmuting it, report that kept volume as the volume of a muted sink, and restore it on unmute.

Source: Bevy v0.20.1 `crates/bevy_audio/src/sinks.rs:83`, `crates/bevy_audio/src/sinks.rs:119`, `crates/bevy_audio/src/sinks.rs:167`, `crates/bevy_audio/src/sinks.rs:172`, `crates/bevy_audio/src/sinks.rs:220`, `crates/bevy_audio/src/sinks.rs:225`, `crates/bevy_audio/src/sinks.rs:271`.

Bridge ops: OP-AUDIO; bridge gaps: BG-05 (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `test_audio_sink` (crates/bevy_audio/src/sinks.rs:414).

#### Scenario: Acceptance

- **GIVEN** a sink with volume Linear 0.5 that is muted
- **WHEN** its volume is read and it is unmuted
- **THEN** the volume reads Linear 0.5 both times and the sink is not muted after unmute

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reports 0 while muted
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-151 fails

### Requirement: HAS-152 Spatial sink positions

When a spatial audio sink is moved, the Hearth audio module shall set the emitter position and the ear positions, placing the ears of a listener transform at its translation plus its left and right axes times half the gap.

Source: Bevy v0.20.1 `crates/bevy_audio/src/sinks.rs:338`, `crates/bevy_audio/src/sinks.rs:344`, `crates/bevy_audio/src/sinks.rs:352`, `crates/bevy_audio/src/audio_output.rs:342`.

Bridge ops: OP-AUDIO, OP-AUDIO-SPATIAL; bridge gaps: BG-05, BG-06 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a spatial sink and a listener transform at the origin facing minus z with gap 2
- **WHEN** the listener position is set
- **THEN** the ears are at -1,0,0 and 1,0,0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that swaps the ears
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-152 fails

### Requirement: HAS-153 Volume conversion

The Hearth audio module shall convert a decibel volume d to a linear volume of 10 to the power d over 20, report a linear volume l as the absolute value of l and as 20 times log10 of the absolute value of l decibels, so that minus infinity decibels gives linear 0, a zero linear volume gives minus infinity decibels, infinite inputs give infinite outputs and NaN gives NaN, and compare two linear volumes by absolute value, two decibel volumes directly and mixed volumes in decibels.

Source: Bevy v0.20.1 `crates/bevy_audio/src/volume.rs:103`, `crates/bevy_audio/src/volume.rs:115`, `crates/bevy_audio/src/volume.rs:127`, `crates/bevy_audio/src/volume.rs:132`, `crates/bevy_audio/src/volume.rs:138`, `crates/bevy_audio/src/volume.rs:149`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `volume_conversion` (crates/bevy_audio/src/volume.rs:336), `volume_conversion_special` (crates/bevy_audio/src/volume.rs:358), `test_decibel_math_properties` (crates/bevy_audio/src/volume.rs:453).

#### Scenario: Acceptance

- **GIVEN** the volumes Decibels 20 and Linear 0
- **WHEN** they are converted
- **THEN** they give Linear 10 and minus infinity decibels

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses 10 times log10
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-153 fails

### Requirement: HAS-154 Volume adjustment

The Hearth audio module shall increase a volume by p percent to its linear value times 1 plus p over 100 without clamping p, decrease it by p percent to its linear value times 1 minus p over 100 with p over 100 clamped to 0 to 1, scale it to its linear value times a factor, and fade it towards a target by linear interpolation of the linear values with the factor clamped to 0 to 1, each returning a linear volume.

Source: Bevy v0.20.1 `crates/bevy_audio/src/volume.rs:175`, `crates/bevy_audio/src/volume.rs:196`, `crates/bevy_audio/src/volume.rs:218`, `crates/bevy_audio/src/volume.rs:240`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `test_increase_by_percentage` (crates/bevy_audio/src/volume.rs:398), `test_decrease_by_percentage` (crates/bevy_audio/src/volume.rs:411), `test_scale_to_factor` (crates/bevy_audio/src/volume.rs:428), `test_fade_towards` (crates/bevy_audio/src/volume.rs:435).

#### Scenario: Acceptance

- **GIVEN** a Linear 1.0 volume
- **WHEN** it is decreased by 150 percent and faded half way to Linear 0
- **THEN** the results are Linear 0.0 and Linear 0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that does not clamp the percentage
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-154 fails

### Requirement: HAS-155 Volume arithmetic

The Hearth audio module shall multiply two linear volumes to their product and two decibel volumes to their sum, divide them to their quotient and difference, apply the same rules for the compound assignment forms, and convert the right operand to the kind of the left operand for mixed kinds.

Source: Bevy v0.20.1 `crates/bevy_audio/src/volume.rs:253`, `crates/bevy_audio/src/volume.rs:269`, `crates/bevy_audio/src/volume.rs:277`, `crates/bevy_audio/src/volume.rs:293`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `volume_ops_mul` (crates/bevy_audio/src/volume.rs:481), `volume_ops_mul_assign` (crates/bevy_audio/src/volume.rs:498), `volume_ops_div` (crates/bevy_audio/src/volume.rs:519), `volume_ops_div_assign` (crates/bevy_audio/src/volume.rs:536).

#### Scenario: Acceptance

- **GIVEN** Decibels 6 and Decibels 6
- **WHEN** they are multiplied
- **THEN** the result is Decibels 12

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that multiplies decibel values
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-155 fails

### Requirement: HAS-156 Audio sources and loader

When a file with the extension mp3, flac, wav, oga, ogg or spx is loaded and the audio format feature for that extension is enabled, the Hearth audio module shall store its unmodified bytes as an audio source, decode those bytes with the rodio decoder at playback, and play it, and any decodable asset type registered as an audio source, through the same playback systems.

Source: Bevy v0.20.1 `crates/bevy_audio/src/audio_source.rs:46`, `crates/bevy_audio/src/audio_source.rs:59`, `crates/bevy_audio/src/audio_source.rs:96`, `crates/bevy_audio/src/lib.rs:97`, `crates/bevy_audio/src/lib.rs:108`.

Bridge ops: OP-AUDIO, OP-AUDIO-DECODE; bridge gaps: BG-05, BG-06 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a build with the wav feature enabled and a short wav file
- **WHEN** it is loaded and played
- **THEN** the source holds the file bytes and the sink plays its samples

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build with the vorbis feature that rejects the oga extension
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-156 fails

### Requirement: HAS-157 Pitch tones

When a pitch asset with frequency f and duration t is played, the Hearth audio module shall play a sine wave of frequency f for duration t.

Source: Bevy v0.20.1 `crates/bevy_audio/src/pitch.rs:20`, `crates/bevy_audio/src/pitch.rs:31`, `crates/bevy_audio/src/lib.rs:103`.

Bridge ops: OP-AUDIO; bridge gaps: BG-05, BG-06 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a pitch of 440 Hz for 0.5 s
- **WHEN** it is decoded
- **THEN** the samples form a 440 Hz sine that ends after 0.5 s

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that plays a square wave
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-157 fails
