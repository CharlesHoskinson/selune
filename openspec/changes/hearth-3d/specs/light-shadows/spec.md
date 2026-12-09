# Hearth 3D: Shadows

## ADDED Requirements

### Requirement: HTD-015 Cascade config builder defaults

When a cascade shadow config is built from default builder values, the Hearth light module shall use 4 cascades on native and 1 cascade on the WebGL2 path, a minimum distance of 0.1, a maximum distance of 150, a first cascade far bound of 10 and an overlap proportion of 0.2.

Source: Bevy v0.20.1 `crates/bevy_light/src/cascade.rs:136`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default cascade builder on native
- **WHEN** it is built
- **THEN** the config has 4 far bounds ending at 150 and overlap 0.2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build with 3 cascades on native
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-015 fails

### Requirement: HTD-016 Cascade config validation

If a cascade builder has zero cascades, a negative minimum distance, a maximum distance not above the minimum, or an overlap proportion outside 0 inclusive to 1 exclusive, then the Hearth light module shall reject the build with an error that names the invalid field.

Source: Bevy v0.20.1 `crates/bevy_light/src/cascade.rs:98`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a cascade builder with overlap proportion 1.0
- **WHEN** it is built
- **THEN** the build is rejected naming overlap_proportion

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that accepts overlap 1.0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-016 fails

### Requirement: HTD-017 Cascades per view

When the cascade system runs for a directional light with shadow maps enabled, the Hearth light module shall compute, for each active camera, one cascade per configured far bound whose near bound is the previous far bound scaled by one minus the overlap proportion.

Source: Bevy v0.20.1 `crates/bevy_light/src/cascade.rs:196`, `crates/bevy_light/src/cascade.rs:235`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a light with far bounds 10 and 150, overlap 0.2 and one active camera
- **WHEN** cascades are built
- **THEN** the camera has two cascades with near bounds 0.1 and 8

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build without the overlap factor
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-017 fails

### Requirement: HTD-018 Shadow casters and receivers

While a mesh holds the not-shadow-caster component, the Hearth PBR renderer shall leave the mesh out of every shadow map.

Source: Bevy v0.20.1 `crates/bevy_light/src/lib.rs:264`, `crates/bevy_light/src/lib.rs:342`, `crates/bevy_light/src/lib.rs:517`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-08, BG-09, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a shadowed light and a cube with the not-shadow-caster component
- **WHEN** shadow visibility is computed
- **THEN** the cube is in no shadow view visible list

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the marker
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-018 fails

### Requirement: HTD-019 Shadow receivers

While a mesh holds the not-shadow-receiver component, the Hearth PBR renderer shall shade the mesh without shadow attenuation.

Source: Bevy v0.20.1 `crates/bevy_light/src/lib.rs:272`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-09, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a plane in shadow with the not-shadow-receiver component
- **WHEN** the frame renders
- **THEN** the plane shows no shadow

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that shadows the plane
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-019 fails

### Requirement: HTD-020 Transmitted shadow receivers

While a mesh with diffuse transmission holds the transmitted-shadow-receiver component, the Hearth PBR renderer shall attenuate light transmitted through the mesh by the shadow maps of the far side.

Source: Bevy v0.20.1 `crates/bevy_light/src/lib.rs:282`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-09, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a thin plane with diffuse transmission 1.0, the transmitted-shadow-receiver component and a caster behind it
- **WHEN** the frame renders
- **THEN** the light transmitted to the front face is shadowed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the component
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-020 fails

### Requirement: HTD-021 Shadow filtering method

The Hearth PBR renderer shall filter shadow maps with the shadow filtering method held by the camera, one of hardware 2x2, Gaussian and temporal, with Gaussian as the default.

Source: Bevy v0.20.1 `crates/bevy_light/src/lib.rs:291`, `crates/bevy_pbr/src/render/light.rs:287`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera without a shadow filtering component
- **WHEN** the view key is built
- **THEN** the shadow filter key is Gaussian

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that defaults to hardware 2x2
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-021 fails

### Requirement: HTD-022 Shadow level of detail origin

When a camera selects a shadow level-of-detail origin, the Hearth light module shall choose mesh levels of detail for shadow views from that origin instead of the light position.

Source: Bevy v0.20.1 `crates/bevy_light/src/lib.rs:760`, `crates/bevy_pbr/src/render/light.rs:3145`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with a shadow LOD origin and a mesh with two LOD levels
- **WHEN** shadow views are queued
- **THEN** the LOD is chosen by distance to the origin

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that measures from the light
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-022 fails

### Requirement: HTD-023 Light limits per view

The Hearth PBR renderer shall support at most 10 directional lights with 4 cascades each on native, at most 1 directional light with 1 cascade on the WebGL2 path, and at most 8 rectangular lights per view.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/light.rs:230`, `crates/bevy_pbr/src/render/light.rs:236`, `crates/bevy_pbr/src/render/light.rs:242`, `crates/bevy_pbr/src/render/light.rs:244`, `crates/bevy_pbr/src/render/light.rs:246`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** 11 directional lights on native
- **WHEN** the view lights are prepared
- **THEN** 10 lights are uploaded and a warning is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uploads 11
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-023 fails

### Requirement: HTD-024 Light extraction

When the render world extracts lights, the Hearth PBR renderer shall copy every visible point, spot, rectangular and directional light with its colour scaled by intensity, its range, its shadow settings and its transform.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/light.rs:81`, `crates/bevy_pbr/src/render/light.rs:333`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a visible point light and a hidden spot light
- **WHEN** extraction runs
- **THEN** the render world holds one extracted point light

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that extracts hidden lights
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-024 fails

### Requirement: HTD-025 Shadow views and passes

When lights with shadow maps enabled are prepared, the Hearth PBR renderer shall create six cube-face shadow views per point light, one view per spot light and one view per directional cascade, and render shadow casters into them in an early and a late shadow pass.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/light.rs:1051`, `crates/bevy_pbr/src/render/light.rs:2918`, `crates/bevy_pbr/src/render/light.rs:2924`, `crates/bevy_pbr/src/render/light.rs:2946`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-04, BG-08, BG-09, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** one shadowed point light and one shadowed spot light
- **WHEN** lights are prepared
- **THEN** seven shadow views exist

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that creates one view per point light
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-025 fails

### Requirement: HTD-026 Shadow caster queueing

When shadow views are queued, the Hearth PBR renderer shall queue each visible shadow-casting mesh with its material's shadow pipeline, reusing a specialised pipeline until the light key or the material changes.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/light.rs:2370`, `crates/bevy_pbr/src/render/light.rs:2670`, `crates/bevy_pbr/src/render/light.rs:2800`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-03, BG-08, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** two frames with an unchanged shadow caster
- **WHEN** shadows are queued twice
- **THEN** the pipeline is specialised once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that respecialises every frame
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-026 fails

### Requirement: HTD-027 Contact shadows

While a camera holds the contact shadows component, the Hearth PBR renderer shall ray-march the depth buffer from each fragment toward each light with contact shadows enabled using the configured step count, length and thickness.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/contact_shadows.rs:25`, `crates/bevy_pbr/src/contact_shadows.rs:37`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with contact shadows and a point light with contact shadows enabled
- **WHEN** the frame renders
- **THEN** fragments occluded within the ray length are darkened

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the light flag
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-027 fails
