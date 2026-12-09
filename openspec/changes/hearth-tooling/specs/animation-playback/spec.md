# Hearth tooling: Animation playback, players and transitions

## ADDED Requirements

### Requirement: HXT-007 Active animation defaults

When an active animation is created, the Hearth animation module shall set weight 1, speed 1, repeat mode never, elapsed time 0, seek time 0, no last seek time, 0 completions, the just-completed flag off and paused off.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:545`, `crates/bevy_animation/src/lib.rs:484`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a new active animation
- **WHEN** its fields are read
- **THEN** weight is 1, speed is 1, repeat is never and completions is 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default speed of 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-007 fails

### Requirement: HXT-008 Finish rule by repeat mode

The Hearth animation module shall report an active animation as finished for repeat mode never with at least 1 completion and for repeat mode count n with at least n completions, and never for repeat mode forever.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:566`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an animation with repeat count 2 on a clip of duration 1
- **WHEN** it advances by 1 twice
- **THEN** it reports 2 completions and finished after the second advance only

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that finishes count n after n minus 1 completions
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-008 fails

### Requirement: HXT-009 Advance moves the seek time

When an unpaused and unfinished active animation advances by a frame delta, the Hearth animation module shall store the old seek time as the last seek time, add the delta to the elapsed time, add the delta times the speed to the seek time, and wrap the seek time into the range 0 to the clip duration.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:576`, `crates/bevy_animation/src/lib.rs:1047`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an animation with repeat forever at seek time 0.8 on a clip of duration 1
- **WHEN** it advances by 0.5
- **THEN** the seek time is 0.3, the last seek time is 0.8 and the elapsed time grew by 0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that clamps instead of wrapping
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-009 fails

### Requirement: HXT-010 Completion is counted on crossing the clip end

When an advance moves the seek time to or past the clip duration at positive speed or below 0 at negative speed, the Hearth animation module shall add 1 to the completion count and set the just-completed flag for that frame only.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:587`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an animation at seek time 0.1 with speed -1 on a clip of duration 1
- **WHEN** it advances by 0.2
- **THEN** completions is 1, just completed is set and the playback is reported as reversed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that counts completions only at positive speed
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-010 fails

### Requirement: HXT-011 Zero-duration clips stay at time 0

If the clip of an advancing active animation has duration 0, then the Hearth animation module shall set the seek time to 0 after the advance.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:594`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an animation on a clip of duration 0
- **WHEN** it advances by 0.3
- **THEN** the seek time is 0 and completions is 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaves the seek time at 0.3
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-011 fails

### Requirement: HXT-012 Paused animations do not advance

While an active animation is paused, the Hearth animation module shall leave its elapsed time, seek time and completions unchanged on each advance.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:1073`, `crates/bevy_animation/src/lib.rs:631`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a paused animation at seek time 0.4
- **WHEN** three frames advance
- **THEN** the seek time is still 0.4, and after resume the next frame moves it

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that advances paused animations
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-012 fails

### Requirement: HXT-013 Replay and start reset playback

When an active animation is replayed or started again through the player, the Hearth animation module shall set its completions, elapsed time and seek time to 0 and clear its last seek time and just-completed flag.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:611`, `crates/bevy_animation/src/lib.rs:875`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an animation with 2 completions at seek time 0.5
- **WHEN** start is called for its node
- **THEN** completions is 0 and the seek time is 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build where start keeps the seek time
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-013 fails

### Requirement: HXT-014 Set seek time skips events

When the seek time of an active animation is set with set_seek_time, the Hearth animation module shall set both the seek time and the last seek time to the given time, so that no event between the old and the new time fires.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:713`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a clip with an event at 0.5 and an animation at seek time 0
- **WHEN** set_seek_time(0.9) is called and one frame with delta 0 runs
- **THEN** the event does not fire

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps the old last seek time
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-014 fails

### Requirement: HXT-015 Seek to and rewind fire skipped events

When an active animation is moved with seek_to, rewind, rewind_all or seek_all_by, the Hearth animation module shall keep the old seek time as the last seek time, so that the events between the old and the new time fire on the next update.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:724`, `crates/bevy_animation/src/lib.rs:979`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a looping clip of duration 1 with events at 0.2 and 0.6, an animation at seek time 0.4
- **WHEN** seek_to(0.8) is called and one frame runs
- **THEN** the event at 0.6 fires once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build where seek_to sets the last seek time to the target
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-015 fails

### Requirement: HXT-016 Player play keeps state and stop removes

When play is called for an active node or stop is called for a node, the Hearth animation player shall return the active animation of that node unchanged for play and remove the node from the active animations for stop.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:882`, `crates/bevy_animation/src/lib.rs:888`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a player with node 1 active at seek time 0.5
- **WHEN** play(1) is called, then stop(1)
- **THEN** the seek time stays 0.5 after play and is_playing_animation(1) is false after stop

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build where play restarts the animation
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-016 fails

### Requirement: HXT-017 Player speed adjustment

When adjust_speeds is called with a factor, the Hearth animation player shall multiply the speed of every active animation by that factor.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:965`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a player with animations at speeds 1 and -2
- **WHEN** adjust_speeds(0.5) is called
- **THEN** the speeds are 0.5 and -1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that sets all speeds to the factor
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-017 fails

### Requirement: HXT-018 Transition play fades out the previous animation

When animation transitions play a new node with a transition duration, the Hearth animation module shall add a transition for an unpaused previous main animation at its current weight with a decline of 1 divided by the duration in seconds per second, cancel any transition away from the new node, start the new node and make it the main animation.

Source: Bevy v0.20.1 `crates/bevy_animation/src/transition.rs:78`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** transitions with main animation A at weight 1
- **WHEN** B is played with a 250 millisecond duration
- **THEN** A has a transition declining 4 per second and B is the main animation

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps a pending transition away from B
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-018 fails

### Requirement: HXT-019 Transition weights are layered

When animation transitions advance by a frame delta, the Hearth animation module shall lower each transition weight by its decline times the delta to no less than 0, give each transitioning animation from newest to oldest its transition weight times the remaining weight, and give the main animation the weight that remains.

Source: Bevy v0.20.1 `crates/bevy_animation/src/transition.rs:111`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** main animation B and one transition for A at weight 1 declining 4 per second
- **WHEN** a frame of 0.125 seconds advances
- **THEN** A has weight 0.5 and B has weight 0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that gives the main animation weight 1
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-019 fails

### Requirement: HXT-020 Completed transitions stop their animation

When a transition weight has reached 0, the Hearth animation module shall stop the transitioned animation on the player and remove the transition.

Source: Bevy v0.20.1 `crates/bevy_animation/src/transition.rs:147`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a transition for A at weight 0
- **WHEN** the expiry system runs
- **THEN** A is not playing and the transition list is empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps A playing at weight 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-020 fails

### Requirement: HXT-021 Animation plugin schedule

When the animation plugin is added, the Hearth animation module shall register the clip and graph assets and the graph loader and run graph threading, transition advance, animation advance, target animation, untargeted event triggers and transition expiry as a chain in PostUpdate in the animation system set before transform propagation.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:1314`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with the animation plugin
- **WHEN** the PostUpdate schedule is built
- **THEN** the six systems run in the listed order before transform propagation

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that runs animation advance after target animation
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-021 fails
