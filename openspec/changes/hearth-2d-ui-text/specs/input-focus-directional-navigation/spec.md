# Hearth directional navigation map and auto edges (bevy_input_focus)

## ADDED Requirements

### Requirement: HUI-263 Navigation map edge editing

The Hearth directional navigation map shall store per-entity neighbours for eight octants that read Auto until set, set the opposite-octant edge back for symmetric edges, link each consecutive pair symmetrically for add-edges, add a symmetric last-to-first edge for looping edges of two or more entities, and on removal drop the removed entity entry and reset to Auto every edge that targets it.

#### Scenario: Acceptance

- **GIVEN** entities A, B and C with looping edges added East
- **WHEN** neighbours are read, then B is removed
- **THEN** A East is B, C East is A, and after removal A East reads Auto

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves a dangling edge to the removed entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-263 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/directional_navigation.rs:269`, `crates/bevy_input_focus/src/directional_navigation.rs:315`, `crates/bevy_input_focus/src/directional_navigation.rs:342`, `crates/bevy_input_focus/src/directional_navigation.rs:359`, `crates/bevy_input_focus/src/directional_navigation.rs:368`, `crates/bevy_input_focus/src/directional_navigation.rs:378`.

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

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/directional_navigation.rs:414`, `crates/bevy_input_focus/src/directional_navigation.rs:416`, `crates/bevy_input_focus/src/directional_navigation.rs:425`, `crates/bevy_input_focus/src/directional_navigation.rs:431`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-265 Auto edges respect manual overrides

When navigation edges are generated from focusable areas, the Hearth directional navigation shall add for each origin and each of the eight octants not already Set or Blocked a one-way edge to the candidate with the strictly lowest finite score, keeping the earliest candidate in input order on ties and adding no edge for an octant whose scores are all infinite.

#### Scenario: Acceptance

- **GIVEN** A at 0,0 blocked East and B at 50,0, both 50 by 50, default config
- **WHEN** edges are generated
- **THEN** A East still reads Blocked and B West reads A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that overwrites the blocked edge with B
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-265 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/directional_navigation.rs:518`, `crates/bevy_input_focus/src/directional_navigation.rs:536`, `crates/bevy_input_focus/src/directional_navigation.rs:553`, `crates/bevy_input_focus/src/navigator.rs:170`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-266 Candidate scoring uses edge distance

The Hearth directional navigation shall score a candidate as the edge-to-edge rectangle distance plus, with prefer-aligned set, twice that distance times one minus the clamped cosine between center offset and octant direction, and score infinity for a candidate whose center offset has a non-positive dot product with the octant direction, whose cardinal perpendicular overlap ratio is below the minimum alignment factor, or whose distance exceeds the maximum search distance.

#### Scenario: Acceptance

- **GIVEN** left node at 100,200 size 100 by 100, wide node at 350,150 size 300 by 80, bottom node at 270,300 size 100 by 80
- **WHEN** edges are generated with default config
- **THEN** left East is the wide node with score about 51.94, beating the bottom node with score about 90.24 though its center is closer

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that scores by center distance
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-266 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/navigator.rs:86`, `crates/bevy_input_focus/src/navigator.rs:99`, `crates/bevy_input_focus/src/navigator.rs:106`, `crates/bevy_input_focus/src/navigator.rs:115`, `crates/bevy_input_focus/src/navigator.rs:123`, `crates/bevy_input_focus/src/navigator.rs:131`, `crates/bevy_math/src/compass.rs:236`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-451 Auto navigation config defaults

When the directional navigation plugin is added, the Hearth directional navigation plugin shall initialise the auto navigation config with minimum alignment factor 0, no maximum search distance and prefer-aligned true.

#### Scenario: Acceptance

- **GIVEN** an app with the directional navigation plugin
- **WHEN** the auto navigation config resource is read
- **THEN** it holds minimum alignment factor 0, no maximum search distance and prefer-aligned true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults prefer-aligned to false
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-451 fails

Source: Bevy v0.20.1 `crates/bevy_input_focus/src/directional_navigation.rs:79`, `crates/bevy_input_focus/src/directional_navigation.rs:145`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
