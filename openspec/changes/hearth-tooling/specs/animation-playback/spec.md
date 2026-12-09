# Hearth tooling: Animation playback, players and transitions

## ADDED Requirements

### Requirement: HXT-007 Active animation defaults

When an active animation is created, the Hearth animation module shall set weight 1, speed 1, repeat mode never, elapsed time 0, seek time 0, no last seek time, 0 completions, the just-completed flag off and paused off.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:545`; `crates/bevy_animation/src/lib.rs:486`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a new active animation
- **WHEN** its fields are read
- **THEN** weight is 1, speed is 1, repeat is never, the seek time is 0, there is no last seek time, completions is 0 and it is not paused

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

When an unpaused active animation with a loaded clip advances by a frame delta, the Hearth animation module shall clear the just-completed flag, store the old seek time as the last seek time and, for an animation not already finished, add the delta to the elapsed time and the delta times the speed to the seek time.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:1073`; `crates/bevy_animation/src/lib.rs:577`; `crates/bevy_animation/src/lib.rs:580`; `crates/bevy_animation/src/lib.rs:584`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an animation with repeat never at seek time 0.2 with speed 2 on a clip of duration 1, and a second animation already finished with 1 completion at seek time 1.2
- **WHEN** both advance by 0.1
- **THEN** the first has seek time 0.4, last seek time 0.2 and elapsed time grown by 0.1, and the second keeps seek time 1.2 and elapsed time but has last seek time 1.2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that adds the delta to the seek time without the speed factor
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-009 fails

### Requirement: HXT-172 Seek time wraps for an unfinished animation

When an advance leaves an active animation unfinished on a clip of nonzero duration, the Hearth animation module shall replace a seek time at or above the clip duration by its remainder modulo the duration and add the duration once to a seek time below 0.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:598`; `crates/bevy_animation/src/lib.rs:601`; `crates/bevy_animation/src/lib.rs:605`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an animation with repeat forever at seek time 0.8 and an animation with repeat never at seek time 0.8, both with speed 1 on a clip of duration 1
- **WHEN** both advance by 0.5
- **THEN** the first has seek time 0.3 and last seek time 0.8, and the second has seek time 1 with 1 completion

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that clamps the seek time to the clip duration instead of wrapping
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-172 fails

### Requirement: HXT-185 Seek time clamps for a finished animation

When an advance finishes an active animation on a clip of nonzero duration, the Hearth animation module shall clamp its seek time to the range from 0 to the clip duration.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:533`; `crates/bevy_animation/src/lib.rs:598`; `crates/bevy_animation/src/lib.rs:704`.

Deviation from Bevy v0.20.1 (council ruling Q5-rule, fix): when an advance finishes an animation, Bevy returns before the wrap and leaves the seek time above the clip duration or below 0 (1.3 on a clip of duration 1), against the field and getter docs that keep it in [0, duration]; Hearth clamps the seek time of an animation that finishes in an advance to that range, and no Bevy test asserts the overshoot, citing `crates/bevy_animation/src/lib.rs:533`; `crates/bevy_animation/src/lib.rs:598`; `crates/bevy_animation/src/lib.rs:704`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a clip of duration 1 and an active animation that plays once with speed 1 at seek time 0.8
- **WHEN** it advances by 0.5
- **THEN** it has 1 completion and seek time 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaves the seek time of a finished animation unclamped, as Bevy v0.20.1 does
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-185 fails

### Requirement: HXT-010 Completion is counted on crossing the clip end

When an advance of an unfinished active animation leaves the seek time at or above the clip duration with speed above 0 or below 0 with speed below 0, the Hearth animation module shall add 1 to the completion count and set the just-completed flag until the next advance of that animation.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:587`; `crates/bevy_animation/src/lib.rs:588`; `crates/bevy_animation/src/lib.rs:590`; `crates/bevy_animation/src/lib.rs:577`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an animation with repeat forever at seek time 0.1 with speed -1 on a clip of duration 1
- **WHEN** it advances by 0.2, then advances by 0.2 again
- **THEN** after the first advance completions is 1, just completed is set, the seek time is 0.9 and the playback is reported as reversed, and after the second advance just completed is clear and completions is still 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that counts completions only at positive speed
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-010 fails

### Requirement: HXT-011 Zero-duration clips stay at time 0

If the clip of an unpaused, unfinished active animation has duration 0, then the Hearth animation module shall set the seek time to 0 after the advance.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:594`; `crates/bevy_animation/src/lib.rs:595`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an animation with repeat forever and speed 1 on a clip of duration 0
- **WHEN** it advances by 0.3
- **THEN** the seek time is 0 and completions is 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaves the seek time at 0.3
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-011 fails

### Requirement: HXT-012 Paused animations do not advance

While an active animation is paused, the Hearth animation module shall leave its elapsed time, seek time, last seek time, completions and just-completed flag unchanged on each advance and trigger none of its clip events.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:1073`; `crates/bevy_animation/src/lib.rs:1018`; `crates/bevy_animation/src/lib.rs:1241`; `crates/bevy_animation/src/lib.rs:632`.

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

When an active animation is replayed or its node is started through the player, the Hearth animation module shall zero its completions, elapsed time and seek time, clear its last seek time and just-completed flag, and keep its weight, speed, repeat mode and paused state.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:611`; `crates/bevy_animation/src/lib.rs:876`; `crates/bevy_animation/src/lib.rs:877`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an animation with 2 completions at seek time 0.5 with speed 2
- **WHEN** start is called for its node
- **THEN** completions is 0, the seek time is 0 and the speed is still 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build where start keeps the seek time
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-013 fails

### Requirement: HXT-014 Set seek time skips events

When the seek time of an active animation is set with set_seek_time, the Hearth animation module shall set both the seek time and the last seek time to the given time, so that no event between the old and the new time is reported.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:714`; `crates/bevy_animation/src/lib.rs:715`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a clip with an event at 0.5 and an unfinished animation with the just-completed flag off at seek time 0
- **WHEN** set_seek_time(0.9) is called and the triggered events are computed before the next advance
- **THEN** the seek time and the last seek time are 0.9 and no event is reported

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps the old last seek time
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-014 fails

### Requirement: HXT-015 Seek to and rewind keep the old time for events

When an active animation is moved with seek_to, rewind, rewind_all or seek_all_by, the Hearth animation module shall store the old seek time as the last seek time and set the seek time to the target without clamping, so that, for an unfinished animation with the just-completed flag off, a read before the next advance reports the events between the two times for a move in the playback direction and none for a move against it.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:725`; `crates/bevy_animation/src/lib.rs:736`; `crates/bevy_animation/src/lib.rs:958`; `crates/bevy_animation/src/lib.rs:982`.

Deviation from Bevy v0.20.1 (council ruling Q5-rule, fix): when the event window runs against the playback direction and an event lies between the new and the old time, Bevy slices the event list with a start above its end and panics, which the frame pipeline also reaches at speed 0 after seek_to past the clip end because the wrap sets no just-completed flag; Hearth reports no events for such a window, citing `crates/bevy_animation/src/lib.rs:1493`; `crates/bevy_animation/src/lib.rs:1498`; `crates/bevy_animation/src/lib.rs:1504`; `crates/bevy_animation/src/lib.rs:1509`; `crates/bevy_animation/src/lib.rs:601`.

Known Bevy quirk (council ruling Q5-rule, copy-bevy): the frame advance overwrites the last seek time with the moved-to time before the event systems run, so the events between the old and the new time do not fire in the frame pipeline although the seek_to and rewind docs promise them on the next update, and the test that seeks to 11 then advances pins this, citing `crates/bevy_animation/src/lib.rs:578`; `crates/bevy_animation/src/lib.rs:721`; `crates/bevy_animation/src/lib.rs:732`; `crates/bevy_animation/src/lib.rs:1817`.

Known Bevy quirk (council ruling Q5-rule, copy-bevy): seek_all_by moves each animation with seek_to and does not clamp although its doc says it clamps, matching the unclamped seek_to that the test seeking to 11 pins, citing `crates/bevy_animation/src/lib.rs:976`; `crates/bevy_animation/src/lib.rs:982`; `crates/bevy_animation/src/lib.rs:1814`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a looping clip of duration 1 with events at 0.2 and 0.6, an unfinished animation with speed 1 and the just-completed flag off at seek time 0.4
- **WHEN** seek_to(0.8) is called and the triggered events are computed, then rewind is called and they are computed again, both before the next advance
- **THEN** the last seek time is 0.4, the seek time is 0.8 and only the event at 0.6 is reported, and after rewind the last seek time is 0.8, the seek time is 0 and no event is reported

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build where seek_to sets the last seek time to the target
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-015 fails

### Requirement: HXT-016 Player play keeps state and stop removes

When play is called for a node or stop is called for a node, the Hearth animation player shall return the active animation of an active node unchanged or insert a default one for an inactive node on play, and remove the node from the active animations on stop.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:883`; `crates/bevy_animation/src/lib.rs:889`.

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

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:967`; `crates/bevy_animation/src/lib.rs:968`.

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

When animation transitions play a new node with a transition duration, the Hearth animation module shall add a transition for an active and unpaused previous main animation at its current weight with a decline of 1 divided by the duration in seconds per second, cancel any transition away from the new node, start the new node and make it the main animation.

Source: Bevy v0.20.1 `crates/bevy_animation/src/transition.rs:84`; `crates/bevy_animation/src/transition.rs:88`; `crates/bevy_animation/src/transition.rs:98`; `crates/bevy_animation/src/transition.rs:100`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** transitions with main animation A at weight 1
- **WHEN** B is played with a 250 millisecond duration
- **THEN** A has a transition declining 4 per second, B is started and B is the main animation

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps a pending transition away from B
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-018 fails

### Requirement: HXT-019 Transition weights are layered

When animation transitions advance by a frame delta, the Hearth animation module shall lower each transition weight by its decline times the delta to no less than 0, give each active transitioning animation from newest to oldest its transition weight times the remaining weight, and give an active main animation the weight that remains.

Source: Bevy v0.20.1 `crates/bevy_animation/src/transition.rs:123`; `crates/bevy_animation/src/transition.rs:125`; `crates/bevy_animation/src/transition.rs:130`; `crates/bevy_animation/src/transition.rs:133`; `crates/bevy_animation/src/transition.rs:134`; `crates/bevy_animation/src/transition.rs:140`.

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

When a transition weight is at or below 0 during transition expiry, the Hearth animation module shall stop the transitioned animation on the player and remove the transition.

Source: Bevy v0.20.1 `crates/bevy_animation/src/transition.rs:151`; `crates/bevy_animation/src/transition.rs:152`; `crates/bevy_animation/src/transition.rs:154`.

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

When the animation plugin is added, the Hearth animation module shall register the clip and graph assets and the graph loader, and run graph threading before asset events, then transition advance, animation advance, target animation, untargeted event triggers and transition expiry as a chain in PostUpdate in the animation system set before transform propagation.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:1316`; `crates/bevy_animation/src/lib.rs:1322`; `crates/bevy_animation/src/lib.rs:1338`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with the animation plugin
- **WHEN** the PostUpdate schedule is built
- **THEN** the six systems run in the listed order, graph threading runs before asset events, and all run before transform propagation

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that runs animation advance after target animation
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-021 fails
