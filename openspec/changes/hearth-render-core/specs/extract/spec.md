# Hearth extraction between the main world and sub-app worlds

## ADDED Requirements

### Requirement: HRN-020 Extract schedule reads the main world

When the extract stage runs, the Hearth extract plugin shall run the ExtractSchedule on the sub-app world with read-only access to the main world through Extract parameters and apply its commands to the sub-app world.

Source: Bevy v0.20.1 `crates/bevy_extract/src/extract_plugin.rs:18`, `crates/bevy_extract/src/extract_plugin.rs:108`, `crates/bevy_extract/src/extract_param.rs:51`, `crates/bevy_extract/src/extract_plugin.rs:218`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a main-world resource holding 5 and an extract system that copies it with Extract
- **WHEN** the app updates
- **THEN** the render world holds 5 and the main-world value is unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-020 fails

### Requirement: HRN-021 Main world handover

While the extract schedule runs, the Hearth extract plugin shall hold the main world as the MainWorld resource of the sub-app world and give it back to the main app at the end of extraction.

Source: Bevy v0.20.1 `crates/bevy_extract/src/extract_plugin.rs:127`, `crates/bevy_extract/src/extract_plugin.rs:136`.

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

Source: Bevy v0.20.1 `crates/bevy_extract/src/extract_plugin.rs:393`.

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

When an entity with the SyncToSubWorld marker is spawned in the main world, the Hearth extract plugin shall spawn a matching sub-world entity and link the two with MainEntity and SubEntity components.

Source: Bevy v0.20.1 `crates/bevy_extract/src/sync_world.rs:89`, `crates/bevy_extract/src/sync_world.rs:123`, `crates/bevy_extract/src/sync_world.rs:130`, `crates/bevy_extract/src/sync_world.rs:159`, `crates/bevy_extract/src/sync_world.rs:587`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a main-world entity spawned with the sync marker
- **WHEN** two updates run and then the main entity despawns
- **THEN** the render world holds a linked entity after the first update and none after the despawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-023 fails

### Requirement: HRN-024 Temporary sub-world entities

The Hearth extract plugin shall despawn every sub-world entity marked TemporaryEntity in the despawn system set configured for that plugin, once per sub-app update.

Source: Bevy v0.20.1 `crates/bevy_extract/src/sync_world.rs:197`, `crates/bevy_extract/src/extract_plugin.rs:78`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a render-world entity spawned with TemporaryEntity
- **WHEN** the render sub-app update reaches the despawn set
- **THEN** the entity no longer exists

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-024 fails

### Requirement: HRN-025 Synced component plugin

When a component registered with a sync component plugin is removed from a main-world entity, the Hearth extract plugin shall remove the components listed as its sync target from the linked sub-world entity.

Source: Bevy v0.20.1 `crates/bevy_extract/src/sync_component.rs:31`, `crates/bevy_extract/src/sync_component.rs:49`, `crates/bevy_extract/src/sync_component.rs:104`.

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

Source: Bevy v0.20.1 `crates/bevy_extract/src/extract_component.rs:28`, `crates/bevy_extract/src/extract_component.rs:58`.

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

Source: Bevy v0.20.1 `crates/bevy_extract/src/extract_component.rs:73`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** two entities with the component, one visible and one hidden
- **WHEN** extraction runs with extract_visible
- **THEN** only the visible entity has the component in the render world

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-027 fails

### Requirement: HRN-028 Instance extraction

When the extract schedule runs, the Hearth extract instances plugin shall rebuild the ExtractedInstances map from main entity to extracted value for every matching entity, visible-only where created with extract_visible.

Source: Bevy v0.20.1 `crates/bevy_extract/src/extract_instances.rs:31`, `crates/bevy_extract/src/extract_instances.rs:47`, `crates/bevy_extract/src/extract_instances.rs:58`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** three matching entities
- **WHEN** extraction runs
- **THEN** the map holds three entries keyed by main entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-028 fails

### Requirement: HRN-029 Resource extraction

When a main-world resource registered with a resource extract plugin is added or changed, the Hearth extract plugin shall insert its extracted form into the sub-app world.

Source: Bevy v0.20.1 `crates/bevy_extract/src/extract_resource.rs:18`, `crates/bevy_extract/src/extract_resource.rs:33`, `crates/bevy_extract/src/extract_resource.rs:62`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a registered resource with value 1 that then changes to 2
- **WHEN** two updates run
- **THEN** the render world holds 1 then 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-029 fails

### Requirement: HRN-030 Extract derives

The Hearth extract code generator shall emit an ExtractComponent implementation that clones the component and an ExtractResource implementation that clones the resource for each type annotated for extraction.

Source: Bevy v0.20.1 `crates/bevy_extract/macros/src/lib.rs:15`, `crates/bevy_extract/macros/src/lib.rs:52`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a component type annotated for extraction
- **WHEN** the generator runs and the app extracts it
- **THEN** the render world holds a clone equal to the main-world value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-030 fails

### Requirement: HRN-031 Synced component requires the sync marker

When a component registered with a sync component plugin is inserted on a main-world entity, the Hearth extract plugin shall insert the sync marker on that entity as a required component.

Source: Bevy v0.20.1 `crates/bevy_extract/src/sync_component.rs:31`.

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

When a synchronised main-world entity is despawned or loses its sync marker, the Hearth extract plugin shall despawn the linked sub-world entity at the next extraction.

Source: Bevy v0.20.1 `crates/bevy_extract/src/sync_world.rs:89`, `crates/bevy_extract/src/sync_world.rs:587`.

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

If the component extract function returns none for an entity, then the Hearth extract component plugin shall remove the extracted component from the linked sub-world entity.

Source: Bevy v0.20.1 `crates/bevy_extract/src/extract_component.rs:28`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a render entity holding an extracted component
- **WHEN** the extract function returns none on the next update
- **THEN** the render entity no longer holds the component

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-033 fails
