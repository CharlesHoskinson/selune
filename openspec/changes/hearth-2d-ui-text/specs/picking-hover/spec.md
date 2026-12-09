# Hearth hover map, pointer capture and hover state components (bevy_picking hover)

## ADDED Requirements

### Requirement: HUI-418 Hover map from ordered hits

When the hover map is generated, the Hearth picking hover shall move the current hover map into the previous hover map, drop hover entries and captures of pointers that no longer have a pointer entity, ignore hits of pointers canceled this frame, and for each live pointer visit hits from the highest order to the lowest and by ascending depth within one order with NaN depths first, insert each hoverable hit, and stop at the first hit whose entity blocks lower entities, where an entity without a pickable component counts as hoverable and blocking.

#### Scenario: Acceptance

- **GIVEN** mouse hits at order 1: A depth 2 with pickable ignore, B depth 1 with should block lower false, and at order 0: C depth 0 with no pickable, D depth 1
- **WHEN** the hover map is generated
- **THEN** the mouse hover set is B and C, and the default pickable reads block true and hoverable true while the ignore constant reads both false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that lets an entity without a pickable component pass hits to lower entities
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-418 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/hover.rs:141`, `crates/bevy_picking/src/hover.rs:207`, `crates/bevy_picking/src/hover.rs:218`, `crates/bevy_picking/src/hover.rs:231`, `crates/bevy_picking/src/hover.rs:242`, `crates/bevy_picking/src/hover.rs:257`, `crates/bevy_picking/src/hover.rs:276`, `crates/bevy_picking/src/hover.rs:285`, `crates/bevy_picking/src/lib.rs:242`, `crates/bevy_picking/src/lib.rs:248`, `crates/bevy_math/src/float_ord.rs:42`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-419 Pointer capture overrides hover

While a pointer is captured, the Hearth picking hover shall make the captured entity the only hover map entry of that pointer and release the capture on a release or cancel input of that pointer or on removal of that pointer entity.

#### Scenario: Acceptance

- **GIVEN** a hover map with mouse over A and Touch 0 over B, and a capture of Touch 0 on A
- **WHEN** captures are applied, then a release primary input for Touch 0 is processed
- **THEN** the mouse set is A, the Touch 0 set is exactly A, and after the release Touch 0 is not captured and a second release returns none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the original hover entries next to the captured entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-419 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/hover.rs:85`, `crates/bevy_picking/src/hover.rs:90`, `crates/bevy_picking/src/hover.rs:96`, `crates/bevy_picking/src/hover.rs:101`, `crates/bevy_picking/src/hover.rs:106`, `crates/bevy_picking/src/hover.rs:172`, `crates/bevy_picking/src/hover.rs:188`, `crates/bevy_picking/src/hover.rs:220`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-420 Picking interaction aggregation

When interactions update, the Hearth picking hover shall store the hover set sorted by ascending depth as the interaction record of each pointer that has a hover map entry, set each hovered entity to pressed for an entity hovered by a pointer with any button pressed and to hovered otherwise with pressed taking precedence, inserting the interaction component on hovered entities that lack it, and set entities hovered last frame but not now that hold the component to none.

#### Scenario: Acceptance

- **GIVEN** entity E hovered by the mouse with no button pressed and by Touch 1 with primary pressed, and entity F holding hovered and hovered last frame only
- **WHEN** interactions update
- **THEN** E holds pressed, F holds none, and the nearest hit of each pointer interaction record is its hit with the lowest depth

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that lets a hovered pointer downgrade a pressed entity to hovered
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-420 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/hover.rs:315`, `crates/bevy_picking/src/hover.rs:332`, `crates/bevy_picking/src/hover.rs:343`, `crates/bevy_picking/src/hover.rs:358`, `crates/bevy_picking/src/hover.rs:369`, `crates/bevy_picking/src/pointer.rs:90`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-421 Hovered marks hovered subtrees

When hovered states update, the Hearth picking hover shall set the hovered component of an entity to true exactly for an entity that is in the mouse hover set or has a descendant in it, to false for other entities, and write the component only on a change of value.

#### Scenario: Acceptance

- **GIVEN** entity P with hovered false and its child C, and a mouse hover map containing C
- **WHEN** the update runs, then runs again with an empty hover map
- **THEN** P reads hovered true and changed after the first run, and hovered false and changed after the second run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that marks only directly hovered entities as hovered
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-421 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/hover.rs:417`, `crates/bevy_picking/src/hover.rs:421`, `crates/bevy_picking/src/hover.rs:445`, `crates/bevy_picking/src/hover.rs:525`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-422 Directly hovered marks hit entities only

When directly hovered states update, the Hearth picking hover shall set the directly hovered component of an entity to true exactly for an entity that is itself in the mouse hover set, and to false for every other entity including all entities in a frame with no mouse hover set.

#### Scenario: Acceptance

- **GIVEN** entity P with directly hovered false and child C, and a mouse hover map containing only C
- **WHEN** the update runs
- **THEN** P still reads directly hovered false, and an entity that is itself in the hover map reads true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that marks a parent directly hovered for a hovered child
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-422 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/hover.rs:435`, `crates/bevy_picking/src/hover.rs:439`, `crates/bevy_picking/src/hover.rs:487`, `crates/bevy_picking/src/hover.rs:579`, `crates/bevy_picking/src/hover.rs:641`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
