# Hearth app, plugins and main schedules

## ADDED Requirements

### Requirement: HEB-185 Default app structure

When an app is created with new, the Hearth app shall set Main as the update schedule, insert the type and function registry resources where their reflection features are enabled, add the main schedule plugin, schedule the cleanup of unused registered systems in Last and register the AppExit message.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:111`, `crates/bevy_app/src/app.rs:116`, `crates/bevy_app/src/app.rs:123`, `crates/bevy_app/src/app.rs:125`, `crates/bevy_app/src/app.rs:130`.

#### Scenario: Acceptance

- **GIVEN** an app created with new
- **WHEN** the app is inspected
- **THEN** Main is the update schedule, the AppExit message store exists and Last holds the cleanup system

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-185
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-185 fails

### Requirement: HEB-186 Empty app

When an app is created with empty, the Hearth app shall hold one main sub-app with no update schedule, no plugins, no other sub-apps and a world whose schedules resource holds only the message update system in First, and the run-once runner.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:149`, `crates/bevy_app/src/app.rs:152`, `crates/bevy_app/src/sub_app.rs:96`, `crates/bevy_app/src/sub_app.rs:108`.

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

Source: Bevy v0.20.1 `crates/bevy_app/src/sub_app.rs:581`, `crates/bevy_app/src/sub_app.rs:586`, `crates/bevy_app/src/sub_app.rs:590`.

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

Source: Bevy v0.20.1 `crates/bevy_app/src/sub_app.rs:586`, `crates/bevy_app/src/sub_app.rs:166`.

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

Source: Bevy v0.20.1 `crates/bevy_app/src/sub_app.rs:166`.

#### Scenario: Acceptance

- **GIVEN** a sub-app with no extract function and a resource R that changes in the main world
- **WHEN** the app updates
- **THEN** the sub-app world does not receive R

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-189
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-189 fails

### Requirement: HEB-190 App run and runner

When an app is run, the Hearth app shall leave an empty app in its place, pass the original app to its runner and return the exit value that the runner returns.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:192`, `crates/bevy_app/src/app.rs:194`, `crates/bevy_app/src/app.rs:1526`.

#### Scenario: Acceptance

- **GIVEN** an app whose runner writes AppExit error code 3 and returns it
- **WHEN** the app is run
- **THEN** run returns the error exit with code 3

#### Scenario: Default runner

- **GIVEN** an app with the default run-once runner and an Update system that writes AppExit success, error code 4 and error code 73
- **WHEN** the app is run
- **THEN** plugins are finished and cleaned up, one update runs and run returns the error exit with code 4

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-190
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-190 fails

### Requirement: HEB-191 Run refused during plugin build

If an app is run or updated while a plugin is building, then the Hearth app shall refuse the call.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:189`, `crates/bevy_app/src/app.rs:160`.

#### Scenario: Acceptance

- **GIVEN** a plugin whose build calls run on the app
- **WHEN** the plugin is added
- **THEN** the run is refused

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-191
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-191 fails

### Requirement: HEB-192 Plugin lifecycle state

The Hearth app shall report the plugin state as the earliest state over its sub-apps, each of which is Adding until all its plugins report ready, then Ready, then Finished after finish and Cleaned after cleanup.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:240`, `crates/bevy_app/src/app.rs:275`, `crates/bevy_app/src/app.rs:295`.

#### Scenario: Acceptance

- **GIVEN** an app with one plugin whose ready returns false once
- **WHEN** the plugin state is read before and after finish and cleanup
- **THEN** the states read Adding, Ready, Finished and Cleaned in that order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-192
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-192 fails

### Requirement: HEB-193 Plugin queries during setup

When a plugin asks during finish or cleanup whether a plugin type is added or lists the added plugins of a type, the Hearth app shall answer from every plugin whose build has returned, omitting from the list the plugin whose own finish or cleanup is running.

Source: Bevy v0.20.1 `crates/bevy_app/src/sub_app.rs:413`, `crates/bevy_app/src/sub_app.rs:421`, `crates/bevy_app/src/app.rs:557`, `crates/bevy_app/src/app.rs:268`.

#### Scenario: Acceptance

- **GIVEN** plugins A and B where finish of B asks whether A is added
- **WHEN** the app finishes
- **THEN** the answer is true

#### Scenario: Own plugin hidden during finish

- **GIVEN** a unique plugin F whose finish lists the added plugins of type F
- **WHEN** the app finishes
- **THEN** the list is empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-193
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-193 fails

### Requirement: HEB-194 Non-unique plugins

When a plugin that is not unique is added twice, the Hearth app shall build both instances.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:529`, `crates/bevy_app/src/app.rs:557`.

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

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:326`, `crates/bevy_app/src/app.rs:452`, `crates/bevy_app/src/app.rs:428`.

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

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:955`, `crates/bevy_app/src/app.rs:1161`.

#### Scenario: Acceptance

- **GIVEN** an app where B is registered as required by A
- **WHEN** an entity with A is spawned
- **THEN** the entity also holds B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-196
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-196 fails

### Requirement: HEB-197 Type registration

Where reflection is enabled, when a type, type data, type conversion or function is registered through the app, the Hearth app shall add it to the type registry or function registry of the main world and refuse a function without a name or with a name already registered.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:665`, `crates/bevy_app/src/app.rs:816`, `crates/bevy_app/src/sub_app.rs:543`, `crates/bevy_reflect/src/func/registry.rs:115`, `crates/bevy_reflect/src/func/registry.rs:119`.

#### Scenario: Acceptance

- **GIVEN** an app where type T is registered
- **WHEN** the type registry is queried for T
- **THEN** the registry returns the type information of T

#### Scenario: Duplicate function name

- **GIVEN** an app with function reflection where a function named f is registered
- **WHEN** a second function named f is registered through the app
- **THEN** the registration is refused

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-197
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-197 fails

### Requirement: HEB-198 App error handler

When a fallback error handler is set on an app, the Hearth app shall insert it into every current and later sub-app world that has no fallback error handler yet and refuse any second set on the same app.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:1502`, `crates/bevy_app/src/app.rs:1495`, `crates/bevy_app/src/app.rs:1239`.

#### Scenario: Acceptance

- **GIVEN** an app with a fallback handler that records errors and a failing system
- **WHEN** the app updates
- **THEN** the handler records one error

#### Scenario: Second handler refused

- **GIVEN** an app on which a fallback error handler is already set
- **WHEN** a second fallback error handler is set
- **THEN** the second set is refused

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-198
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-198 fails

### Requirement: HEB-199 Exit codes

When an app exit value is created from a code, the Hearth app shall create a success exit for code 0 and an error exit that carries the code for any other value.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:1585`, `crates/bevy_app/src/app.rs:1586`.

#### Scenario: Acceptance

- **GIVEN** codes 0 and 5
- **WHEN** exit values are created from them
- **THEN** the first is a success and the second is an error with code 5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-199
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-199 fails

### Requirement: HEB-200 Main schedule order editing

When a schedule label is inserted after or before an existing label in the main or startup order, the Hearth app shall run it directly after or before that label, on every run of Main for the main order and on the first run of Main only for the startup order.

Source: Bevy v0.20.1 `crates/bevy_app/src/main_schedule.rs:246`, `crates/bevy_app/src/main_schedule.rs:301`, `crates/bevy_app/src/main_schedule.rs:293`.

#### Scenario: Acceptance

- **GIVEN** a custom schedule C inserted after Update
- **WHEN** the app updates
- **THEN** C runs after Update and before SpawnScene

#### Scenario: Missing anchor label

- **GIVEN** a main order without label X
- **WHEN** a schedule is inserted after X
- **THEN** the insertion is refused

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-200
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-200 fails

### Requirement: HEB-201 Fixed main order

When FixedMain runs, the Hearth app shall run FixedFirst, FixedPreUpdate, FixedUpdate, FixedPostUpdate and FixedLast in that order.

Source: Bevy v0.20.1 `crates/bevy_app/src/main_schedule.rs:359`, `crates/bevy_app/src/main_schedule.rs:395`.

#### Scenario: Acceptance

- **GIVEN** systems in each fixed schedule that append their schedule name to a log
- **WHEN** FixedMain runs once
- **THEN** the log lists the five schedules in that order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-201
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-201 fails

### Requirement: HEB-202 Fixed main loop sets

When RunFixedMainLoop runs, the Hearth app shall run the systems of the BeforeFixedMainLoop set, then those of the FixedMainLoop set, then those of the AfterFixedMainLoop set.

Source: Bevy v0.20.1 `crates/bevy_app/src/main_schedule.rs:332`, `crates/bevy_app/src/main_schedule.rs:336`.

#### Scenario: Acceptance

- **GIVEN** systems in the after, fixed and before sets, added in that order, that append their set name to a log
- **WHEN** RunFixedMainLoop runs once
- **THEN** the log reads before, fixed, after

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-202
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-202 fails

### Requirement: HEB-203 Shared system set labels

The Hearth app shall define the AnimationSystems, SceneSpawnerSystems with variants WorldInstanceSpawn and SceneSpawn, and TransformGizmoRenderStep system set labels, configuring TransformGizmoRenderStep in PostUpdate, so that other crates can order systems against them.

Source: Bevy v0.20.1 `crates/bevy_app/src/main_schedule.rs:200`, `crates/bevy_app/src/main_schedule.rs:204`, `crates/bevy_app/src/main_schedule.rs:328`.

#### Scenario: Acceptance

- **GIVEN** a system ordered after AnimationSystems in PostUpdate and a system in that set
- **WHEN** PostUpdate runs
- **THEN** the ordered system runs after the set member

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-203
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-203 fails

### Requirement: HEB-204 Schedule runner once

Where the schedule runner is in once mode, the Hearth schedule runner shall finish and clean up any plugins that are not yet cleaned, update the app one time and return the first error exit reported in that update, or a success exit otherwise.

Source: Bevy v0.20.1 `crates/bevy_app/src/schedule_runner.rs:88`, `crates/bevy_app/src/schedule_runner.rs:91`, `crates/bevy_app/src/schedule_runner.rs:78`.

#### Scenario: Acceptance

- **GIVEN** an app with the schedule runner in once mode
- **WHEN** the app is run
- **THEN** one update ran and run returns success

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-204
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-204 fails

### Requirement: HEB-205 Schedule runner loop

Where the schedule runner is in loop mode with a wait duration on a native target, the Hearth schedule runner shall update the app repeatedly, sleep after each update for the part of the wait duration that the update did not use, and return the exit value as soon as an update reports one.

Source: Bevy v0.20.1 `crates/bevy_app/src/schedule_runner.rs:114`, `crates/bevy_app/src/schedule_runner.rs:163`, `crates/bevy_app/src/schedule_runner.rs:105`.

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

Source: Bevy v0.20.1 `crates/bevy_app/src/plugin_group.rs:568`, `crates/bevy_app/src/plugin_group.rs:574`.

#### Scenario: Acceptance

- **GIVEN** a group builder with plugins A, B and C added in order
- **WHEN** the group is added to an app
- **THEN** A, B and C build in that order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-206
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-206 fails

### Requirement: HEB-207 Plugin group positions

When a plugin is added before or after a target plugin in a group, the Hearth plugin group builder shall place it directly before or after the target and remove it from any earlier position, except that the try variants refuse a plugin already in the group.

Source: Bevy v0.20.1 `crates/bevy_app/src/plugin_group.rs:475`, `crates/bevy_app/src/plugin_group.rs:527`, `crates/bevy_app/src/plugin_group.rs:352`.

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

Source: Bevy v0.20.1 `crates/bevy_app/src/plugin_group.rs:471`, `crates/bevy_app/src/plugin_group.rs:521`.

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

Source: Bevy v0.20.1 `crates/bevy_app/src/plugin_group.rs:570`, `crates/bevy_app/src/plugin_group.rs:556`.

#### Scenario: Acceptance

- **GIVEN** a group with A, B and C where B is disabled
- **WHEN** the group is added to an app
- **THEN** A and C build and B does not

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-209
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-209 fails

### Requirement: HEB-210 Nested plugin groups

When a plugin group is added to another plugin group, the Hearth plugin group builder shall append the plugins of the inner group in their order, replace the entries of plugins that appear in both groups with the inner ones and keep only their later position.

Source: Bevy v0.20.1 `crates/bevy_app/src/plugin_group.rs:418`, `crates/bevy_app/src/plugin_group.rs:424`, `crates/bevy_app/src/plugin_group.rs:352`.

#### Scenario: Acceptance

- **GIVEN** group G1 with A and B and group G2 with B and C, where G2 is added to G1
- **WHEN** the order is read
- **THEN** the order is A, B, C

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-210
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-210 fails

### Requirement: HEB-211 Hierarchy propagation

When an entity holds Propagate of a value, the Hearth propagation plugin shall insert that value as component C on the entity and on every descendant reachable through the plugin relationship whose path entities all match the plugin filter, until a descendant with its own Propagate overrides the value for its subtree.

Source: Bevy v0.20.1 `crates/bevy_app/src/propagate.rs:210`, `crates/bevy_app/src/propagate.rs:338`, `crates/bevy_app/src/propagate.rs:360`.

#### Scenario: Acceptance

- **GIVEN** a parent with Propagate of C(1), a child and a grandchild
- **WHEN** the propagation systems run
- **THEN** the parent, the child and the grandchild hold C(1)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-211
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-211 fails

### Requirement: HEB-212 Propagation removal

When a Propagate source is removed or a descendant leaves the propagating tree, the Hearth propagation plugin shall remove the propagated component from the entities that no longer receive a value from any ancestor.

Source: Bevy v0.20.1 `crates/bevy_app/src/propagate.rs:225`, `crates/bevy_app/src/propagate.rs:259`, `crates/bevy_app/src/propagate.rs:366`.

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

Source: Bevy v0.20.1 `crates/bevy_app/src/propagate.rs:326`.

#### Scenario: Acceptance

- **GIVEN** a chain parent, middle and leaf with Propagate on the parent and PropagateStop on the middle
- **WHEN** the propagation systems run
- **THEN** the middle holds the component and the leaf does not

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-213
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-213 fails

### Requirement: HEB-214 Propagation over

While an entity holds PropagateOver, the Hearth propagation plugin shall leave the component of that entity unchanged while propagating the value to its descendants.

Source: Bevy v0.20.1 `crates/bevy_app/src/propagate.rs:350`, `crates/bevy_app/src/propagate.rs:338`.

#### Scenario: Acceptance

- **GIVEN** a chain parent, middle and leaf with Propagate of C(1) on the parent and PropagateOver and C(2) on the middle
- **WHEN** the propagation systems run
- **THEN** the middle holds C(2) and the leaf holds C(1)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-214
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-214 fails

### Requirement: HEB-215 Parent component validation

If an entity with a parent receives a component C that the parent lacks and, at the later validation run in Last by default, the entity still has C and that parent still lacks C, then the Hearth validation plugin shall log one warning that names the entity, C and the parent.

Source: Bevy v0.20.1 `crates/bevy_app/src/hierarchy.rs:122`, `crates/bevy_app/src/hierarchy.rs:78`, `crates/bevy_app/src/hierarchy.rs:31`.

#### Scenario: Acceptance

- **GIVEN** a child with component C under a parent without C
- **WHEN** the validation systems run in Last
- **THEN** one warning names the child, C and the parent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-215
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-215 fails

### Requirement: HEB-216 Default task pool sizing

When the default task pools are created, the Hearth task pool plugin shall give the IO pool and then the async compute pool each 25 percent of the available cores rounded half up, capped by the unassigned cores and clamped to 1 to 4 threads, and give the compute pool the remaining cores with at least 1 thread.

Source: Bevy v0.20.1 `crates/bevy_app/src/task_pool_plugin.rs:80`, `crates/bevy_app/src/task_pool_plugin.rs:85`, `crates/bevy_app/src/task_pool_plugin.rs:90`.

#### Scenario: Acceptance

- **GIVEN** a host reporting 16 available cores and default task pool options
- **WHEN** the default pools are created
- **THEN** IO gets 4, async compute gets 4 and compute gets 8 threads

#### Scenario: Two cores

- **GIVEN** a host reporting 2 available cores and default task pool options
- **WHEN** the default pools are created
- **THEN** IO gets 1, async compute gets 1 and compute gets 1 thread

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-216
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-216 fails

### Requirement: HEB-217 Interrupt signal exit

Where the native target is used, when the process receives an interrupt signal, the Hearth interrupt plugin shall write an AppExit error with code 130 in every later Update run and exit the process at once with code 130 on a second interrupt.

Source: Bevy v0.20.1 `crates/bevy_app/src/terminal_ctrl_c_handler.rs:80`, `crates/bevy_app/src/terminal_ctrl_c_handler.rs:56`, `crates/bevy_app/src/terminal_ctrl_c_handler.rs:58`.

#### Scenario: Acceptance

- **GIVEN** a native app with the interrupt plugin
- **WHEN** the process receives one interrupt signal
- **THEN** the next update writes an AppExit error with code 130 and the app returns it

#### Scenario: Second interrupt

- **GIVEN** a native app with the interrupt plugin that already received one interrupt signal
- **WHEN** the process receives a second interrupt signal
- **THEN** the process exits at once with code 130

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-217
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-217 fails

### Requirement: HEB-218 Panic reporting on the web

Where the wasm-gc target is used, the Hearth panic handler plugin shall write the message of a panic to the browser console before the module stops.

Source: Bevy v0.20.1 `crates/bevy_app/src/panic_handler.rs:49`, `crates/bevy_app/src/panic_handler.rs:45`.

#### Scenario: Acceptance

- **GIVEN** a wasm-gc app with the panic handler plugin and a system that panics with message boom
- **WHEN** the app updates in a browser
- **THEN** the console holds one error line containing boom

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-218
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-218 fails

### Requirement: HEB-278 Error panic hook on native targets

Where the std and error_panic_hook features are enabled on a target other than the web, when the panic handler plugin is built for the first time in the process, the Hearth panic handler plugin shall replace the current panic hook with the error panic hook wrapping that hook.

Source: Bevy v0.20.1 `crates/bevy_app/src/panic_handler.rs:41`, `crates/bevy_app/src/panic_handler.rs:53`, `crates/bevy_app/src/panic_handler.rs:55`, `crates/bevy_ecs/src/error/bevy_error.rs:604`.

Ruling: council Q1/EXC-HEB-002 (modify), with Q2: on native the hook is installed through the C host. Split from HEB-218 in pass 2.

#### Scenario: Acceptance

- **GIVEN** a native app with the std and error_panic_hook features and a panic hook H that counts its calls
- **WHEN** the panic handler plugin is added and a plain panic occurs
- **THEN** H is called once through the error panic hook

#### Scenario: Built twice

- **GIVEN** two apps in one process that each add the panic handler plugin
- **WHEN** both apps build
- **THEN** the hook is replaced only once, so H is wrapped once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-278
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-278 fails

### Requirement: HEB-279 Schedule runner loop on the web

Where the wasm-gc target is used, when the schedule runner runs in loop mode, the Hearth schedule runner shall return the success exit value at once and then update the app from host timer callbacks until an update reports an exit, scheduling each next update after the unused part of the wait duration, or after 1 millisecond with no wait left.

Source: Bevy v0.20.1 `crates/bevy_app/src/schedule_runner.rs:120`, `crates/bevy_app/src/schedule_runner.rs:131`, `crates/bevy_app/src/schedule_runner.rs:140`, `crates/bevy_app/src/schedule_runner.rs:158`.

Known Bevy quirk: run returns AppExit::Success before any update, so an exit value reported by a later update never reaches the caller of run (crates/bevy_app/src/schedule_runner.rs:158). Split from HEB-205 in pass 2; uses bridge ops timer_set_timeout and timer_clear_timeout (design.md bridge gaps).

#### Scenario: Acceptance

- **GIVEN** a wasm-gc app with a loop-mode runner, a wait of 10 milliseconds and a system that writes AppExit with code 3 on its fifth run
- **WHEN** the app is run in a browser
- **THEN** run returns success before the first update, five updates then run at least 10 milliseconds apart, and no sixth update is scheduled

#### Scenario: No wait

- **GIVEN** a loop-mode runner without a wait duration
- **WHEN** the app is run in a browser
- **THEN** each next update is scheduled 1 millisecond after the previous one ends

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-279
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-279 fails
