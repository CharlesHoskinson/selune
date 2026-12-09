# Hearth extraction between the main world and sub-app worlds

## ADDED Requirements

### Requirement: HRN-020 Extract schedule reads the main world

When the extract step of the sub-app runs, the Hearth extract plugin shall run the ExtractSchedule on the sub-app world after entity sync with read-only Extract access to the main world, deferring its commands to the apply extract commands system in the plugin's extract set.

Source: Bevy v0.20.1 `crates/bevy_extract/src/extract_plugin.rs:83`, `crates/bevy_extract/src/extract_plugin.rs:66`, `crates/bevy_extract/src/extract_plugin.rs:77`, `crates/bevy_extract/src/extract_plugin.rs:113`, `crates/bevy_extract/src/extract_plugin.rs:141`, `crates/bevy_extract/src/extract_param.rs:94`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a main-world resource holding 5 and an extract system that copies it with Extract
- **WHEN** the app updates
- **THEN** the render world holds 5 and the main-world value is unchanged

#### Scenario: Edge case

- **GIVEN** an extract system that spawns a render-world entity through Commands
- **WHEN** only the extract step runs, without the sub-app schedule
- **THEN** the entity does not exist yet, and it exists after the extract set of the sub-app schedule runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-020 fails

### Requirement: HRN-021 Main world handover

While the extract schedule runs, the Hearth extract plugin shall hold the main world as the MainWorld resource of the sub-app world and give it back to the main app at the end of extraction.

Source: Bevy v0.20.1 `crates/bevy_extract/src/extract_plugin.rs:136`, `crates/bevy_extract/src/extract_plugin.rs:139`, `crates/bevy_extract/src/extract_plugin.rs:140`, `crates/bevy_extract/src/extract_plugin.rs:144`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an extract system that reads MainWorld
- **WHEN** extraction runs and ends
- **THEN** the system reads the main world and the main app owns its world again after extraction

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-021 fails

### Requirement: HRN-022 Several extract sub-apps

Where two sub-apps each add an extract plugin, the Hearth extract plugin shall extract into each sub-app world independently from the same main world.

Source: Bevy v0.20.1 `crates/bevy_extract/src/extract_plugin.rs:52`, `crates/bevy_extract/src/extract_plugin.rs:54`, `crates/bevy_extract/src/extract_plugin.rs:96`, `crates/bevy_extract/src/sync_world.rs:91`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** two sub-apps with extract plugins for the same component
- **WHEN** the app updates
- **THEN** both sub-app worlds hold the extracted component

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-022 fails

### Requirement: HRN-023 Entity synchronisation to sub-worlds

When the SyncToSubWorld marker is added to a main-world entity, the Hearth extract plugin shall spawn, in the entity sync step before the next extraction, a sub-world entity holding MainEntity for it and insert SubEntity pointing to it on the main-world entity.

Source: Bevy v0.20.1 `crates/bevy_extract/src/sync_world.rs:95`, `crates/bevy_extract/src/extract_plugin.rs:89`, `crates/bevy_extract/src/sync_world.rs:221`, `crates/bevy_extract/src/sync_world.rs:236`, `crates/bevy_extract/src/sync_world.rs:238`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a main-world entity spawned with the sync marker
- **WHEN** one update runs, then the main entity despawns and a second update runs
- **THEN** after the first update the render world holds one entity whose MainEntity is the main entity and the main entity holds SubEntity pointing to it, and after the second update that render entity no longer exists

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-023 fails

### Requirement: HRN-024 Temporary sub-world entities

When the despawn system set configured for the plugin runs in the schedule named by the plugin's schedule label, the Hearth extract plugin shall despawn every sub-world entity marked TemporaryEntity.

Source: Bevy v0.20.1 `crates/bevy_extract/src/extract_plugin.rs:73`, `crates/bevy_extract/src/extract_plugin.rs:78`, `crates/bevy_extract/src/sync_world.rs:261`, `crates/bevy_extract/src/sync_world.rs:272`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a render-world entity spawned with TemporaryEntity and a sub-app that runs the schedule named by the plugin's schedule label
- **WHEN** the render sub-app update reaches the despawn set
- **THEN** the entity no longer exists

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-024 fails

### Requirement: HRN-025 Synced component plugin

When a component registered with a sync component plugin is removed from a synchronised main-world entity, the Hearth extract plugin shall remove the components listed as its sync target from the linked sub-world entity in the entity sync step before the next extraction.

Source: Bevy v0.20.1 `crates/bevy_extract/src/sync_component.rs:66`, `crates/bevy_extract/src/sync_component.rs:72`, `crates/bevy_extract/src/sync_world.rs:248`, `crates/bevy_extract/src/sync_world.rs:253`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a synced component on a main entity with its render entity
- **WHEN** the component is removed and the app updates
- **THEN** the render entity no longer holds the target components

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-025 fails

### Requirement: HRN-026 Component extraction

When the extract schedule runs, the Hearth extract component plugin shall copy each main-world component that matches its query filter onto the linked sub-world entity in the form returned by the component extract function.

Source: Bevy v0.20.1 `crates/bevy_extract/src/extract_component.rs:87`, `crates/bevy_extract/src/extract_component.rs:101`, `crates/bevy_extract/src/extract_component.rs:107`, `crates/bevy_extract/src/extract_component.rs:115`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a component with value 3 on a synced entity
- **WHEN** the app updates and the component then extracts to none
- **THEN** the render entity holds the value 3 after the first update and no component after the second

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-026 fails

### Requirement: HRN-027 Visible-only component extraction

Where a component extract plugin is created with extract_visible, the Hearth extract component plugin shall extract only entities whose view visibility is visible.

Source: Bevy v0.20.1 `crates/bevy_extract/src/extract_component.rs:91`, `crates/bevy_extract/src/extract_component.rs:119`, `crates/bevy_extract/src/extract_component.rs:126`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** two entities with the component, one visible and one hidden
- **WHEN** extraction runs with extract_visible
- **THEN** only the visible entity has the component in the render world

#### Scenario: Edge case

- **GIVEN** an entity whose component was extracted while visible
- **WHEN** the entity becomes hidden and extraction runs again
- **THEN** the previously extracted component stays on the render entity, because hidden entities are skipped and nothing is removed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-027 fails

### Requirement: HRN-028 Instance extraction

When the extract schedule runs, the Hearth extract instances plugin shall clear the ExtractedInstances map and insert, keyed by main entity, the extracted value of each matching main-world entity for which the extract function returns a value, where created with extract_visible only for entities whose view visibility is visible.

Source: Bevy v0.20.1 `crates/bevy_extract/src/extract_instances.rs:102`, `crates/bevy_extract/src/extract_instances.rs:114`, `crates/bevy_extract/src/extract_instances.rs:121`, `crates/bevy_extract/src/extract_instances.rs:129`, `crates/bevy_extract/src/extract_instances.rs:138`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** three matching entities
- **WHEN** extraction runs
- **THEN** the map holds three entries keyed by main entity

#### Scenario: Edge case

- **GIVEN** three matching entities of which one extracts to none, and a fourth entity in the map from the previous update that no longer matches
- **WHEN** extraction runs
- **THEN** the map holds exactly two entries and the fourth entity has no entry

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-028 fails

### Requirement: HRN-029 Resource extraction

When the extract schedule runs with the source resource present in the main world, the Hearth extract plugin shall write its extracted form into the sub-app world, inserting it through commands where the sub-app resource is absent and otherwise overwriting the sub-app resource only on a changed source.

Source: Bevy v0.20.1 `crates/bevy_extract/src/extract_resource.rs:49`, `crates/bevy_extract/src/extract_resource.rs:62`, `crates/bevy_extract/src/extract_resource.rs:69`, `crates/bevy_extract/src/extract_resource.rs:82`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a registered resource with value 1 that then changes to 2
- **WHEN** two updates run
- **THEN** the render world holds 1 then 2

#### Scenario: Edge case

- **GIVEN** a registered resource extracted once and then removed from the main world
- **WHEN** the app updates
- **THEN** the render world still holds the last extracted value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-029 fails

### Requirement: HRN-030 Extract derives

The Hearth extract code generator shall emit, for each app label in the extract_app attribute of a component, a SyncComponent implementation whose target is the extract_component_sync_target type or else the component, and an ExtractComponent implementation that returns a clone of the component under the extract_component_filter filter or else no filter, emit for the single extract_app label of a resource an ExtractResource implementation that returns a clone of the resource, and reject a type whose extract_app attribute is missing or, for a component, empty at compile time.

Source: Bevy v0.20.1 `crates/bevy_extract/macros/src/extract_component.rs:23`, `crates/bevy_extract/macros/src/extract_component.rs:34`, `crates/bevy_extract/macros/src/extract_component.rs:46`, `crates/bevy_extract/macros/src/extract_component.rs:65`, `crates/bevy_extract/macros/src/extract_component.rs:84`, `crates/bevy_extract/macros/src/extract_component.rs:97`, `crates/bevy_extract/macros/src/extract_resource.rs:18`, `crates/bevy_extract/macros/src/extract_resource.rs:38`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a component type annotated for extraction
- **WHEN** the generator runs and the app extracts it
- **THEN** the render world holds a clone equal to the main-world value

#### Scenario: Edge case

- **GIVEN** a component type deriving the extract component generator with no extract_app attribute
- **WHEN** the generator runs
- **THEN** compilation fails with an error asking for the target sub-app labels

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-030 fails

### Requirement: HRN-031 Synced component requires the sync marker

When a component registered with a sync component plugin is inserted on a main-world entity, the Hearth extract plugin shall insert the sync marker on that entity as a required component.

Source: Bevy v0.20.1 `crates/bevy_extract/src/sync_component.rs:64`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a synced component inserted on an entity without the marker
- **WHEN** the insertion completes
- **THEN** the entity holds the sync marker

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-031 fails

### Requirement: HRN-032 Despawn of synchronised entities

When a synchronised main-world entity is despawned or loses its sync marker, the Hearth extract plugin shall despawn the linked sub-world entity in the entity sync step before the next extraction.

Source: Bevy v0.20.1 `crates/bevy_extract/src/sync_world.rs:100`, `crates/bevy_extract/src/sync_world.rs:104`, `crates/bevy_extract/src/sync_world.rs:243`, `crates/bevy_extract/src/sync_world.rs:245`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a synchronised entity with its render entity
- **WHEN** the main entity despawns and the app updates
- **THEN** the render entity no longer exists

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-032 fails

### Requirement: HRN-033 Component extraction to none

If the component extract function returns none for a matching synchronised entity, then the Hearth extract component plugin shall remove the components listed as its sync target from the linked sub-world entity.

Source: Bevy v0.20.1 `crates/bevy_extract/src/extract_component.rs:108`, `crates/bevy_extract/src/extract_component.rs:111`, `crates/bevy_extract/src/extract_component.rs:130`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a render entity holding the components of the sync target
- **WHEN** the extract function returns none on the next update
- **THEN** the render entity no longer holds those components

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-033 fails
