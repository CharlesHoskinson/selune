# Hearth tooling: Animation clips, targets and events

## ADDED Requirements

### Requirement: HXT-001 Clip duration grows with finite curves

When a curve is added to an animation clip, the Hearth animation module shall set the clip duration to the larger of the current duration and the end of the curve domain, leaving the duration unchanged for a curve whose domain end is infinite.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:284`, `crates/bevy_animation/src/lib.rs:305`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an empty clip
- **WHEN** a curve with domain 2 to 5 and then a curve with domain -10 to infinity are added
- **THEN** the clip duration is 5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that sets the duration to the last added curve end
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-001 fails

### Requirement: HXT-002 Clip events are kept in time order

When an event is added to an animation clip at a time, the Hearth animation module shall insert it into the event list of its target in ascending time order and set the clip duration to the larger of the current duration and that time.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:446`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an empty clip
- **WHEN** events are added at times 2, 1 and 3
- **THEN** the root event list holds times 1, 2, 3 and the duration is 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that appends events without sorting
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-002 fails

### Requirement: HXT-003 Clip sampling by property

When an animation clip is sampled for a property of a target at a time, the Hearth animation module shall return the clamped sample of the first curve of that target whose evaluator id matches the property, or an empty result for a target or property without a matching curve.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:382`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a clip with a translation keyframe curve from (0, 0, 1) at 0 to (1, 0, 0) at 1 for target 1
- **WHEN** the clip is sampled for translation of target 1 at 1, for scale of target 1 and for translation of target 2
- **THEN** the results are (1, 0, 0), empty and empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns the first curve of the target regardless of property
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-003 fails

### Requirement: HXT-004 Animation target id hashing

When an animation target id is built from a path of names, the Hearth animation module shall take the first 16 bytes of the BLAKE3 hash of the 16 namespace bytes 3179f519d9274ff2b5966fd077023911 followed by, for each name, its UTF-8 byte length as a little-endian integer of 8 bytes on native 64-bit hosts and 4 bytes on wasm-gc and then its UTF-8 bytes, and set the UUID version 5 and variant bits on them.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:75`, `crates/bevy_animation/src/lib.rs:1365`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the 14 name paths of the Bevy test, including empty, ["a", "b"] and ["ab"], and the reference ids that Bevy v0.20.1 computes for them on x86_64 and on wasm32
- **WHEN** a target id is built from each path as strings and as names on native and on wasm-gc
- **THEN** no two paths give the same id, the string and name forms agree and each id equals the Bevy reference id for the same target width

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that hashes names without their lengths
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-004 fails

### Requirement: HXT-005 Animated-by link selects the player

While an entity holds an animation target id and an animated-by link to a player entity, the Hearth animation module shall animate that entity only from the active animations and graph of the linked player.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:215`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** two players A and B playing different clips that both animate target T, with T linked to B
- **WHEN** one frame runs
- **THEN** T takes the values of the clip played by B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that evaluates targets against the first player found
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-005 fails

### Requirement: HXT-006 Animation events reach the player or the target

When an animation event fires, the Hearth animation module shall trigger a clone of the event with an animation event trigger whose target is the player entity for an event added without a target id and the animated entity for an event added with a target id.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:326`, `crates/bevy_animation/src/animation_event.rs:21`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a clip with an untargeted event at 0.5 and an event for target T at 0.5, played by player P
- **WHEN** playback passes 0.5
- **THEN** one observer on P and one observer on T each receive one event

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that triggers targeted events on the player
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-006 fails
