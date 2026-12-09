# Hearth app, plugins and main schedules

## ADDED Requirements

### Requirement: HEB-185 Default app structure

When an app is created with new, the Hearth app shall set Main as the update schedule, add the main schedule plugin, register the AppExit message and schedule the cleanup of unused registered systems in Last.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:139`, `crates/bevy_app/src/app.rs:85`.

#### Scenario: Acceptance

- **GIVEN** an app created with new
- **WHEN** the app is inspected
- **THEN** Main is the update schedule, the AppExit message store exists and Last holds the cleanup system

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-185
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-185 fails

### Requirement: HEB-186 Empty app

When an app is created with empty, the Hearth app shall hold one main sub-app with no update schedule, no plugins and the run-once runner.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:146`.

#### Scenario: Acceptance

- **GIVEN** an app created with empty
- **WHEN** update is called
- **THEN** no schedule runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-186
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-186 fails

### Requirement: HEB-187 App update order

When an app updates, the Hearth app shall run the default schedule of the main sub-app, then extract into and update each other sub-app, then clear the change trackers of the main world.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:158`, `crates/bevy_app/src/sub_app.rs:565`.

#### Scenario: Acceptance

- **GIVEN** an app with a sub-app whose extract function and schedule append to a log, and a main schedule that appends too
- **WHEN** the app updates once
- **THEN** the log reads main, extract, sub-app

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-187
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-187 fails

### Requirement: HEB-188 Sub-app extraction

When a sub-app with an extract function is updated, the Hearth app shall call the extract function with the main world before the update of that sub-app.

Source: Bevy v0.20.1 `crates/bevy_app/src/sub_app.rs:165`, `crates/bevy_app/src/sub_app.rs:174`.

#### Scenario: Acceptance

- **GIVEN** a sub-app whose extract function copies resource R from the main world
- **WHEN** R changes in the main world and the app updates
- **THEN** the sub-app world holds the new R value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-188
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-188 fails

### Requirement: HEB-189 Sub-app without extract function

When a sub-app without an extract function is updated, the Hearth app shall update it without changing its world from the main world.

Source: Bevy v0.20.1 `crates/bevy_app/src/sub_app.rs:165`.

#### Scenario: Acceptance

- **GIVEN** a sub-app with no extract function and a resource R that changes in the main world
- **WHEN** the app updates
- **THEN** the sub-app world does not receive R

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-189
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-189 fails

### Requirement: HEB-190 App run and runner

When an app is run, the Hearth app shall finish and clean up its plugins, pass the app to its runner and return the exit value that the runner returns.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:185`, `crates/bevy_app/src/app.rs:224`.

#### Scenario: Acceptance

- **GIVEN** an app whose runner writes AppExit error code 3 and returns it
- **WHEN** the app is run
- **THEN** run returns the error exit with code 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-190
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-190 fails

### Requirement: HEB-191 Run refused during plugin build

If an app is run while a plugin is building, then the Hearth app shall refuse the run.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:185`.

#### Scenario: Acceptance

- **GIVEN** a plugin whose build calls run on the app
- **WHEN** the plugin is added
- **THEN** the run is refused

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-191
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-191 fails

### Requirement: HEB-192 Plugin lifecycle state

The Hearth app shall report the plugin state as Adding until every plugin is ready, then Ready, then Finished after finish and Cleaned after cleanup.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:233`, `crates/bevy_app/src/plugin.rs:104`.

#### Scenario: Acceptance

- **GIVEN** an app with one plugin whose ready returns false once
- **WHEN** the plugin state is read before and after finish and cleanup
- **THEN** the states read Adding, Ready, Finished and Cleaned in that order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-192
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-192 fails

### Requirement: HEB-193 Plugin queries during setup

When a plugin asks whether a plugin is added or lists added plugins during finish or cleanup, the Hearth app shall answer from every plugin added so far, excluding the plugin whose build is still running.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:570`, `crates/bevy_app/src/app.rs:596`.

#### Scenario: Acceptance

- **GIVEN** plugins A and B where finish of B asks whether A is added
- **WHEN** the app finishes
- **THEN** the answer is true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-193
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-193 fails

### Requirement: HEB-194 Non-unique plugins

When a plugin that is not unique is added twice, the Hearth app shall build both instances.

Source: Bevy v0.20.1 `crates/bevy_app/src/plugin.rs:57`.

#### Scenario: Acceptance

- **GIVEN** a non-unique plugin P that counts its builds
- **WHEN** P is added twice
- **THEN** the count is 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-194
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-194 fails

### Requirement: HEB-195 App world delegation

When systems, sets, resources, non-send resources, observers, messages or schedules are added through the app, the Hearth app shall add them to the world and schedules of the main sub-app.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:321`, `crates/bevy_app/src/app.rs:451`.

#### Scenario: Acceptance

- **GIVEN** an app to which a resource R and a system in Update are added
- **WHEN** the app updates
- **THEN** the main world holds R and the system ran once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-195
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-195 fails

### Requirement: HEB-196 Required and disabling component registration

When required components or a disabling component are registered through the app, the Hearth app shall register them in the main world with the same effect as the world calls.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:952`, `crates/bevy_app/src/app.rs:1160`.

#### Scenario: Acceptance

- **GIVEN** an app where B is registered as required by A
- **WHEN** an entity with A is spawned
- **THEN** the entity also holds B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-196
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-196 fails

### Requirement: HEB-197 Type registration

When a type, type data, type conversion or function is registered through the app, the Hearth app shall add it to the type registry or function registry of the main world.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:664`, `crates/bevy_app/src/app.rs:812`.

#### Scenario: Acceptance

- **GIVEN** an app where type T is registered
- **WHEN** the type registry is queried for T
- **THEN** the registry returns the type information of T

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-197
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-197 fails

### Requirement: HEB-198 App error handler

When a fallback error handler is set on an app, the Hearth app shall use that handler for errors from every schedule of the app that has no handler of its own.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:1493`, `crates/bevy_app/src/app.rs:1467`.

#### Scenario: Acceptance

- **GIVEN** an app with a fallback handler that records errors and a failing system
- **WHEN** the app updates
- **THEN** the handler records one error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-198
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-198 fails

### Requirement: HEB-199 Exit codes

When an app exit value is created from a code, the Hearth app shall create a success exit for code 0 and an error exit that carries the code for any other value.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:1583`, `crates/bevy_app/src/app.rs:1550`.

#### Scenario: Acceptance

- **GIVEN** codes 0 and 5
- **WHEN** exit values are created from them
- **THEN** the first is a success and the second is an error with code 5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-199
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-199 fails

### Requirement: HEB-200 Main schedule order editing

When a schedule label is inserted after or before another label in the main or startup schedule order, the Hearth app shall run the inserted schedule directly after or before that label in each run of Main.

Source: Bevy v0.20.1 `crates/bevy_app/src/main_schedule.rs:240`, `crates/bevy_app/src/main_schedule.rs:214`.

#### Scenario: Acceptance

- **GIVEN** a custom schedule C inserted after Update
- **WHEN** the app updates
- **THEN** C runs after Update and before SpawnScene

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-200
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-200 fails

### Requirement: HEB-201 Fixed main order

When FixedMain runs, the Hearth app shall run FixedFirst, FixedPreUpdate, FixedUpdate, FixedPostUpdate and FixedLast in that order.

Source: Bevy v0.20.1 `crates/bevy_app/src/main_schedule.rs:350`, `crates/bevy_app/src/main_schedule.rs:393`.

#### Scenario: Acceptance

- **GIVEN** systems in each fixed schedule that append their schedule name to a log
- **WHEN** FixedMain runs once
- **THEN** the log lists the five schedules in that order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-201
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-201 fails

### Requirement: HEB-202 Fixed main loop sets

When RunFixedMainLoop runs, the Hearth app shall run the BeforeFixedMainLoop set once, then the fixed main loop set, then the AfterFixedMainLoop set once.

Source: Bevy v0.20.1 `crates/bevy_app/src/main_schedule.rs:414`.

#### Scenario: Acceptance

- **GIVEN** systems in the three sets that append to a log and a frame in which the fixed loop runs twice
- **WHEN** the frame runs
- **THEN** the log reads before, fixed, fixed, after

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-202
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-202 fails

### Requirement: HEB-203 Shared system set labels

The Hearth app shall define the AnimationSystems, SceneSpawnerSystems and TransformGizmoRenderStep system set labels so that other crates can order systems against them.

Source: Bevy v0.20.1 `crates/bevy_app/src/main_schedule.rs:200`, `crates/bevy_app/src/main_schedule.rs:204`.

#### Scenario: Acceptance

- **GIVEN** a system ordered after AnimationSystems in PostUpdate and a system in that set
- **WHEN** PostUpdate runs
- **THEN** the ordered system runs after the set member

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-203
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-203 fails

### Requirement: HEB-204 Schedule runner once

Where the schedule runner is in once mode, the Hearth schedule runner shall update the app one time and return the exit value that the app reports after that update, or a success exit in the absence of a reported exit value.

Source: Bevy v0.20.1 `crates/bevy_app/src/schedule_runner.rs:20`, `crates/bevy_app/src/schedule_runner.rs:57`.

#### Scenario: Acceptance

- **GIVEN** an app with the schedule runner in once mode
- **WHEN** the app is run
- **THEN** one update ran and run returns success

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-204
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-204 fails

### Requirement: HEB-205 Schedule runner loop

Where the schedule runner is in loop mode with a wait duration, the Hearth schedule runner shall start updates at most once per wait duration until an exit message is written.

Source: Bevy v0.20.1 `crates/bevy_app/src/schedule_runner.rs:64`.

#### Scenario: Acceptance

- **GIVEN** a loop-mode runner with a wait of 10 milliseconds and a system that writes AppExit on its fifth run
- **WHEN** the app is run
- **THEN** run returns after five updates spanning at least 40 milliseconds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-205
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-205 fails

### Requirement: HEB-206 Plugin group order

When a plugin group is finished, the Hearth plugin group builder shall add its enabled plugins to the app in builder order.

Source: Bevy v0.20.1 `crates/bevy_app/src/plugin_group.rs:282`, `crates/bevy_app/src/plugin_group.rs:567`.

#### Scenario: Acceptance

- **GIVEN** a group builder with plugins A, B and C added in order
- **WHEN** the group is added to an app
- **THEN** A, B and C build in that order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-206
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-206 fails

### Requirement: HEB-207 Plugin group positions

When a plugin is added before or after a target plugin in a group, the Hearth plugin group builder shall place it directly before or after the target and remove it from any earlier position.

Source: Bevy v0.20.1 `crates/bevy_app/src/plugin_group.rs:437`, `crates/bevy_app/src/plugin_group.rs:487`.

#### Scenario: Acceptance

- **GIVEN** a group with A, B and C
- **WHEN** A is added after C
- **THEN** the order is B, C, A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-207
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-207 fails

### Requirement: HEB-208 Plugin group missing target

If a plugin is added before or after a target plugin that is not in the group, then the Hearth plugin group builder shall refuse the addition.

Source: Bevy v0.20.1 `crates/bevy_app/src/plugin_group.rs:451`.

#### Scenario: Acceptance

- **GIVEN** a group without plugin X
- **WHEN** plugin P is added after X
- **THEN** the addition is refused and the try variant returns P

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-208
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-208 fails

### Requirement: HEB-209 Plugin group disable

When a plugin group in which a plugin is disabled is added to an app, the Hearth plugin group builder shall build every enabled plugin of the group and skip the disabled plugin.

Source: Bevy v0.20.1 `crates/bevy_app/src/plugin_group.rs:551`, `crates/bevy_app/src/plugin_group.rs:537`.

#### Scenario: Acceptance

- **GIVEN** a group with A, B and C where B is disabled
- **WHEN** the group is added to an app
- **THEN** A and C build and B does not

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-209
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-209 fails

### Requirement: HEB-210 Nested plugin groups

When a plugin group is added to another plugin group, the Hearth plugin group builder shall insert the plugins of the inner group in their order and move plugins that appear in both groups to the later position.

Source: Bevy v0.20.1 `crates/bevy_app/src/plugin_group.rs:412`.

#### Scenario: Acceptance

- **GIVEN** group G1 with A and B and group G2 with B and C, where G2 is added to G1
- **WHEN** the order is read
- **THEN** the order is A, B, C

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-210
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-210 fails

### Requirement: HEB-211 Hierarchy propagation

When an entity holds a Propagate component, the Hearth propagation plugin shall insert the propagated value as an inherited component on every descendant reachable through the relationship.

Source: Bevy v0.20.1 `crates/bevy_app/src/propagate.rs:44`, `crates/bevy_app/src/propagate.rs:77`.

#### Scenario: Acceptance

- **GIVEN** a parent with Propagate of C(1) and a child and grandchild
- **WHEN** the propagation systems run
- **THEN** the child and grandchild hold C(1)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-211
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-211 fails

### Requirement: HEB-212 Propagation removal

When a Propagate source is removed or a descendant leaves the propagating tree, the Hearth propagation plugin shall remove the inherited component from the entities that no longer receive it.

Source: Bevy v0.20.1 `crates/bevy_app/src/propagate.rs:253`, `crates/bevy_app/src/propagate.rs:264`.

#### Scenario: Acceptance

- **GIVEN** a parent with Propagate of C and a child that holds the inherited C
- **WHEN** the child is detached from the parent
- **THEN** the child no longer holds C

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-212
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-212 fails

### Requirement: HEB-213 Propagation stop

While an entity holds PropagateStop, the Hearth propagation plugin shall not propagate the value to the descendants of that entity.

Source: Bevy v0.20.1 `crates/bevy_app/src/propagate.rs:122`.

#### Scenario: Acceptance

- **GIVEN** a chain parent, middle and leaf with Propagate on the parent and PropagateStop on the middle
- **WHEN** the propagation systems run
- **THEN** the middle holds the component and the leaf does not

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-213
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-213 fails

### Requirement: HEB-214 Propagation over

While an entity holds PropagateOver, the Hearth propagation plugin shall leave that entity without the propagated component and propagate the value to its descendants.

Source: Bevy v0.20.1 `crates/bevy_app/src/propagate.rs:114`.

#### Scenario: Acceptance

- **GIVEN** a chain parent, middle and leaf with Propagate on the parent and PropagateOver on the middle
- **WHEN** the propagation systems run
- **THEN** the middle lacks the component and the leaf holds it

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-214
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-214 fails

### Requirement: HEB-215 Parent component validation

If an entity receives a component that its parent lacks and the parent still lacks it at the later check, then the Hearth validation plugin shall log a warning that names the entity and the component.

Source: Bevy v0.20.1 `crates/bevy_app/src/hierarchy.rs:24`.

#### Scenario: Acceptance

- **GIVEN** a child with component C under a parent without C
- **WHEN** the validation systems run
- **THEN** one warning names the child and C

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-215
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-215 fails

### Requirement: HEB-216 Default task pool sizing

When the default task pools are created, the Hearth task pool plugin shall give the IO and async compute pools 25 percent of the available cores each, at least 1 and at most 4 threads, and give the compute pool the remaining cores with at least 1 thread.

Source: Bevy v0.20.1 `crates/bevy_app/src/task_pool_plugin.rs:97`, `crates/bevy_app/src/task_pool_plugin.rs:161`.

#### Scenario: Acceptance

- **GIVEN** a host reporting 16 available cores and default task pool options
- **WHEN** the default pools are created
- **THEN** IO gets 4, async compute gets 4 and compute gets 8 threads

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-216
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-216 fails

### Requirement: HEB-217 Interrupt signal exit

Where the native target is used, when the process receives an interrupt signal, the Hearth interrupt plugin shall write an AppExit error with code 130 at the next update.

Source: Bevy v0.20.1 `crates/bevy_app/src/terminal_ctrl_c_handler.rs:48`, `crates/bevy_app/src/terminal_ctrl_c_handler.rs:78`.

#### Scenario: Acceptance

- **GIVEN** a native app with the interrupt plugin
- **WHEN** the process receives one interrupt signal
- **THEN** the next update writes an AppExit error with code 130 and the app returns it

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-217
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-217 fails

### Requirement: HEB-218 Panic reporting on the web

Where the wasm-gc target is used, the Hearth panic handler plugin shall write the message of a panic to the browser console before the module stops.

Source: Bevy v0.20.1 `crates/bevy_app/src/panic_handler.rs:38`.

#### Scenario: Acceptance

- **GIVEN** a wasm-gc app with the panic handler plugin and a system that panics with message boom
- **WHEN** the app updates in a browser
- **THEN** the console holds one error line containing boom

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-218
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-218 fails
