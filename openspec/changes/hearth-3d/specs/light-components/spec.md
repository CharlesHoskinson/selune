# Hearth 3D: Light components

## ADDED Requirements

### Requirement: HTD-001 Point light defaults

When a point light is created with default values, the Hearth light module shall set white colour, an intensity of 1000000 lumens, a range of 20, a radius of 0, shadow maps off and a shadow depth bias of 0.08.

Source: Bevy v0.20.1 `crates/bevy_light/src/point_light.rs:129`, `crates/bevy_light/src/point_light.rs:150`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a new default point light
- **WHEN** its fields are read
- **THEN** intensity is 1000000, range is 20, radius is 0 and shadow maps are off

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default with an intensity of 800
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-001 fails

### Requirement: HTD-002 Point light bounds and cube frusta

When a point light with shadow maps enabled moves or changes range, the Hearth light module shall recompute its bounding sphere at its world position with radius equal to its range and six cube-face frusta from its global transform.

Source: Bevy v0.20.1 `crates/bevy_light/src/point_light.rs:196`, `crates/bevy_light/src/point_light.rs:213`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a point light at (1, 2, 3) with range 5 and shadow maps on
- **WHEN** the light frusta systems run
- **THEN** its bounding sphere has centre (1, 2, 3) and radius 5 and it has six frusta

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps the old bounding sphere after a move
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-002 fails

### Requirement: HTD-003 Point light shadow map size

The Hearth light module shall use a default point light shadow map size of 1024 texels per cube face.

Source: Bevy v0.20.1 `crates/bevy_light/src/point_light.rs:187`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a new app with the light plugin
- **WHEN** the point light shadow map resource is read
- **THEN** its size is 1024

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build with a default of 512
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-003 fails

### Requirement: HTD-004 Spot light defaults

When a spot light is created with default values, the Hearth light module shall set an intensity of 1000000 lumens, a range of 20, an inner angle of 0 and an outer angle of one quarter of pi.

Source: Bevy v0.20.1 `crates/bevy_light/src/spot_light.rs:147`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a new default spot light
- **WHEN** its fields are read
- **THEN** the outer angle equals pi divided by 4 and the inner angle is 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default outer angle of pi divided by 2
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-004 fails

### Requirement: HTD-005 Spot light view and projection

When a spot light with shadow maps enabled changes, the Hearth light module shall build its shadow view from a right-handed orthonormal basis around its forward axis and a perspective projection whose field of view is twice its outer angle.

Source: Bevy v0.20.1 `crates/bevy_light/src/spot_light.rs:178`, `crates/bevy_light/src/spot_light.rs:193`, `crates/bevy_light/src/spot_light.rs:202`, `crates/bevy_light/src/spot_light.rs:238`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a spot light with outer angle 0.5 and shadow maps on
- **WHEN** the spot frustum system runs
- **THEN** the projection field of view is 1.0 and the view basis is orthonormal

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses the outer angle as the full field of view
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-005 fails

### Requirement: HTD-006 Directional light defaults

When a directional light is created with default values, the Hearth light module shall set white colour, an illuminance of 10000 lux, shadow maps off and a shadow depth bias of 0.02.

Source: Bevy v0.20.1 `crates/bevy_light/src/directional_light.rs:147`, `crates/bevy_light/src/directional_light.rs:165`, `crates/bevy_light/src/lib.rs:151`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a new default directional light
- **WHEN** its fields are read
- **THEN** illuminance is 10000 and the depth bias is 0.02

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default illuminance of 100000
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-006 fails

### Requirement: HTD-007 Directional shadow map size is a power of two

When the directional light shadow map resource changes to a size that is not a power of two, the Hearth light module shall replace the size with the next power of two and log a warning.

Source: Bevy v0.20.1 `crates/bevy_light/src/directional_light.rs:202`, `crates/bevy_light/src/directional_light.rs:208`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a directional shadow map size set to 3000
- **WHEN** the validation system runs
- **THEN** the size is 4096 and one warning is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps 3000
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-007 fails

### Requirement: HTD-008 Sun disk presets

The Hearth light module shall provide sun disk presets with angular sizes of 0.00930842 radians for Earth, 0.00615 radians for Mars and 0 for no disk.

Source: Bevy v0.20.1 `crates/bevy_light/src/directional_light.rs:268`, `crates/bevy_light/src/directional_light.rs:284`, `crates/bevy_light/src/directional_light.rs:293`, `crates/bevy_light/src/directional_light.rs:301`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the three sun disk presets
- **WHEN** their angular sizes are read
- **THEN** they equal 0.00930842, 0.00615 and 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: an Earth preset of 0.0093
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-008 fails

### Requirement: HTD-009 Rectangular area light

When a rectangular area light is spawned, the Hearth light module shall treat it as an area light of the given width, height, colour, intensity and range facing along its local forward axis.

Source: Bevy v0.20.1 `crates/bevy_light/src/rect_light.rs:21`, `crates/bevy_light/src/rect_light.rs:36`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-06, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a 2 by 1 rectangular light facing negative Z
- **WHEN** the light is extracted
- **THEN** the extracted light carries width 2, height 1 and the forward axis negative Z

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops the height
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-009 fails

### Requirement: HTD-010 Ambient light defaults

When an ambient light is created with default values, the Hearth light module shall set white colour, a brightness of 80 and lightmapped mesh contribution on.

Source: Bevy v0.20.1 `crates/bevy_light/src/ambient_light.rs:32`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default ambient light
- **WHEN** its fields are read
- **THEN** brightness is 80

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default brightness of 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-010 fails

### Requirement: HTD-011 Global ambient light and per-camera override

While a camera holds an ambient light component, the Hearth PBR renderer shall use that component instead of the global ambient light resource for the camera view.

Source: Bevy v0.20.1 `crates/bevy_light/src/ambient_light.rs:62`, `crates/bevy_pbr/src/render/light.rs:302`, `crates/bevy_pbr/src/render/light.rs:320`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a global ambient brightness of 80 and a camera with an ambient light of brightness 5
- **WHEN** the view lights are prepared
- **THEN** the view uses brightness 5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that always uses the global resource
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-011 fails

### Requirement: HTD-012 Photometric constants

The Hearth light module shall expose the Bevy photometric constants, among them 90 lumens per LED watt, 13.8 lumens per incandescent watt, 19.8 lumens per halogen watt and illuminance values from 0.0001 lux for a moonless night to 130000 lux for raw sunlight.

Source: Bevy v0.20.1 `crates/bevy_light/src/lib.rs:109`, `crates/bevy_light/src/lib.rs:111`, `crates/bevy_light/src/lib.rs:113`, `crates/bevy_light/src/lib.rs:132`, `crates/bevy_light/src/lib.rs:157`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the photometric constants
- **WHEN** they are read
- **THEN** each equals the Bevy value, including OFFICE at 320 and DIRECT_SUNLIGHT at 100000

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build with OFFICE at 300
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-012 fails

### Requirement: HTD-013 Light plugin registration

When the light plugin is added to an app, the Hearth light module shall register the light components, the shadow map resources and the light simulation systems in the PostUpdate schedule ordered by the light system sets.

Source: Bevy v0.20.1 `crates/bevy_light/src/lib.rs:163`, `crates/bevy_light/src/lib.rs:173`, `crates/bevy_light/src/lib.rs:322`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with the light plugin
- **WHEN** one update runs with a point light
- **THEN** the bounding sphere, frusta and visibility systems ran in their set order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that runs visibility checks before frusta are updated
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-013 fails

### Requirement: HTD-014 Light gizmos

Where the light gizmo plugin is enabled, the Hearth light module shall draw a gizmo for each light that holds the show-light-gizmo component or that the draw-all setting of the light gizmo config covers, coloured by the configured light gizmo colour mode.

Source: Bevy v0.20.1 `crates/bevy_light/src/gizmos.rs:130`, `crates/bevy_light/src/gizmos.rs:150`, `crates/bevy_light/src/gizmos.rs:165`, `crates/bevy_light/src/gizmos.rs:209`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-08, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** one spot light with the show-light-gizmo component and one without
- **WHEN** the gizmo system runs with draw-all off
- **THEN** one spot light gizmo is drawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws both
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-014 fails
