# Hearth directional navigation map and auto edges (bevy_input_focus)

## ADDED Requirements

### Requirement: HUI-263 Navigation map edge editing

The Hearth directional navigation map shall store per-entity neighbours for eight octants that default to Auto, set symmetric edges in the opposite octant, link consecutive entities for add-edges, add a last-to-first edge for looping edges, and reset to Auto every edge that targets a removed entity.

#### Scenario: Acceptance

- **GIVEN** entities A, B and C with looping edges added East
- **WHEN** neighbours are read, then B is removed
- **THEN** A East is B, C East is A, and after removal A East reads Auto

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves a dangling edge to the removed entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-263 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/directional_navigation.rs:205`, `crates/bevy_input_focus/src/directional_navigation.rs:342`, `crates/bevy_input_focus/src/directional_navigation.rs:359`, `crates/bevy_input_focus/src/directional_navigation.rs:368`, `crates/bevy_input_focus/src/directional_navigation.rs:269`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-264 Directional navigate follows set edges

When directional navigation is requested, the Hearth directional navigation shall move focus to the set neighbour with cause Navigated, and return the no-focus, no-neighbour or blocked error with focus unchanged otherwise.

#### Scenario: Acceptance

- **GIVEN** A focused with B set as its East neighbour
- **WHEN** navigate East is called through the system parameter
- **THEN** the result is B and input focus holds B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that moves focus for an Auto neighbour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-264 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/directional_navigation.rs:410`, `crates/bevy_input_focus/src/directional_navigation.rs:438`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-265 Auto edges respect manual overrides

When navigation edges are generated from focusable areas with a config that defaults to minimum alignment 0, no search distance limit and prefer-aligned true, the Hearth directional navigation shall add an edge per octant to the lowest-scoring candidate and keep every octant already set or blocked.

#### Scenario: Acceptance

- **GIVEN** A at 0,0 blocked East and B at 50,0, all 50 by 50, default config
- **WHEN** edges are generated
- **THEN** A East still reads Blocked

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that overwrites the blocked edge with B
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-265 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/directional_navigation.rs:518`, `crates/bevy_input_focus/src/directional_navigation.rs:536`, `crates/bevy_input_focus/src/directional_navigation.rs:145`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-266 Candidate scoring uses edge distance

The Hearth directional navigation shall score a candidate as the edge-to-edge distance plus a misalignment penalty of twice the distance times one minus the alignment, and give an infinite score to candidates outside the octant, below the minimum alignment factor or beyond the search distance.

#### Scenario: Acceptance

- **GIVEN** left node at 100,200 size 100, wide node at 350,150 size 300 by 80, bottom node at 270,300 size 100 by 80
- **WHEN** edges are generated with default config
- **THEN** left East is the wide node though the bottom center is closer

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that scores by center distance
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-266 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/navigator.rs:70`, `crates/bevy_input_focus/src/navigator.rs:106`, `crates/bevy_input_focus/src/navigator.rs:131`, `crates/bevy_input_focus/src/navigator.rs:144`, `crates/bevy_input_focus/src/navigator.rs:18`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
