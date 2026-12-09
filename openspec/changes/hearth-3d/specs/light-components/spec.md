# Hearth 3D: Light components

## ADDED Requirements

### Requirement: HTD-001 Point light defaults

When a point light is created with default values, the Hearth light module shall set white colour, an intensity of 1000000 lumens, a range of 20, a radius of 0, shadow maps off, contact shadows off, lightmapped mesh diffuse contribution on, a shadow depth bias of 0.08, a shadow normal bias of 0.6 and a shadow map near Z of 0.1.

Source: Bevy v0.20.1 `crates/bevy_light/src/point_light.rs:129`, `crates/bevy_light/src/point_light.rs:150`, `crates/bevy_light/src/point_light.rs:152`, `crates/bevy_light/src/point_light.rs:154`, `crates/bevy_light/src/lib.rs:117`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a new default point light
- **WHEN** its fields are read
- **THEN** intensity is 1000000, range is 20, radius is 0, shadow maps and contact shadows are off, depth bias is 0.08, normal bias is 0.6 and near Z is 0.1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default with an intensity of 800
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-001 fails

### Requirement: HTD-002 Point light bounds and cube frusta

When a point light or its global transform changes, the Hearth light module shall set its bounding sphere to its world translation with radius equal to its range and, solely for a view-visible light with shadow maps on, including on a view visibility change, recompute six axis-aligned 90 degree cube-face frusta at its translation with near plane at its shadow map near Z and a far plane at its range along its forward axis.

Source: Bevy v0.20.1 `crates/bevy_light/src/point_light.rs:196`, `crates/bevy_light/src/point_light.rs:213`, `crates/bevy_light/src/point_light.rs:239`, `crates/bevy_light/src/point_light.rs:243`, `crates/bevy_light/src/point_light.rs:259`, `crates/bevy_light/src/lib.rs:232`.

Known Bevy quirk: all six cube-face frusta share one far plane placed at the range along the light's forward axis (normal from the light's back direction, not each face's direction), so only the forward face is range-limited by its frustum; the range sphere test in point light mesh visibility hides the difference, `crates/bevy_light/src/point_light.rs:253`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a view-visible point light at (1, 2, 3) with range 5 and shadow maps on
- **WHEN** it moves and the light bounds and frusta systems run
- **THEN** its bounding sphere has centre (1, 2, 3) and radius 5 and its six cube-face frusta are rebuilt with near plane 0.1

#### Scenario: Shadows off

- **GIVEN** a point light with shadow maps off that moves to (4, 0, 0) with range 7
- **WHEN** the light bounds and frusta systems run
- **THEN** its bounding sphere has centre (4, 0, 0) and radius 7 and its cube-face frusta are left unchanged

#### Scenario: Shared far plane

- **GIVEN** a view-visible point light at the origin with identity rotation, range 5 and shadow maps on
- **WHEN** the point light frusta system runs
- **THEN** the far plane of every cube-face frustum is the plane z = -5 with the light on its inner side

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps the old bounding sphere after a move
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-002 fails

### Requirement: HTD-003 Point light shadow map size

The Hearth light module shall use a default point light shadow map size of 1024 texels per cube face.

Source: Bevy v0.20.1 `crates/bevy_light/src/point_light.rs:180`, `crates/bevy_light/src/point_light.rs:187`, `crates/bevy_light/src/lib.rs:169`.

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

When a spot light is created with default values, the Hearth light module shall set white colour, an intensity of 1000000 lumens, a range of 20, a radius of 0, shadow maps off, contact shadows off, lightmapped mesh diffuse contribution on, a shadow depth bias of 0.02, a shadow normal bias of 1.8, a shadow map near Z of 0.1, an inner angle of 0 and an outer angle of one quarter of pi.

Source: Bevy v0.20.1 `crates/bevy_light/src/spot_light.rs:147`, `crates/bevy_light/src/spot_light.rs:160`, `crates/bevy_light/src/spot_light.rs:140`, `crates/bevy_light/src/spot_light.rs:142`, `crates/bevy_light/src/spot_light.rs:144`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a new default spot light
- **WHEN** its fields are read
- **THEN** the outer angle equals pi divided by 4, the inner angle is 0, intensity is 1000000, range is 20, the depth bias is 0.02, the normal bias is 1.8, near Z is 0.1 and lightmapped mesh diffuse contribution is on

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default outer angle of pi divided by 2
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-004 fails

### Requirement: HTD-005 Spot light view and projection

When a spot light or its global transform changes, the Hearth light module shall set its bounding sphere to its world translation with radius equal to its range and, solely for a view-visible light with shadow maps on, including on a view visibility change, build its frustum from an orthonormal right-handed basis with Z along its backward direction, a square reverse-Z perspective of field of view twice its outer angle and near plane at its shadow map near Z, and a far plane at its range.

Source: Bevy v0.20.1 `crates/bevy_light/src/spot_light.rs:222`, `crates/bevy_light/src/spot_light.rs:178`, `crates/bevy_light/src/spot_light.rs:193`, `crates/bevy_light/src/spot_light.rs:202`, `crates/bevy_light/src/spot_light.rs:238`, `crates/bevy_light/src/spot_light.rs:254`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a view-visible spot light with outer angle 0.5 and shadow maps on
- **WHEN** the spot frustum system runs
- **THEN** the projection field of view is 1.0 with aspect ratio 1 and near plane 0.1, and the view basis is orthonormal with its Z axis opposite the light forward direction

#### Scenario: Shadows off

- **GIVEN** a spot light with shadow maps off that moves to (4, 0, 0) with range 7
- **WHEN** its transform changes and the bounds and spot frustum systems run
- **THEN** its bounding sphere has centre (4, 0, 0) and radius 7 and its frustum is not recomputed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses the outer angle as the full field of view
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-005 fails

### Requirement: HTD-006 Directional light defaults

When a directional light is created with default values, the Hearth light module shall set white colour, an illuminance of 10000 lux, shadow maps off, contact shadows off, lightmapped mesh diffuse contribution on, a shadow depth bias of 0.02 and a shadow normal bias of 1.8.

Source: Bevy v0.20.1 `crates/bevy_light/src/directional_light.rs:147`, `crates/bevy_light/src/directional_light.rs:165`, `crates/bevy_light/src/directional_light.rs:167`, `crates/bevy_light/src/lib.rs:151`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a new default directional light
- **WHEN** its fields are read
- **THEN** illuminance is 10000, the depth bias is 0.02 and the normal bias is 1.8

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default illuminance of 100000
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-006 fails

### Requirement: HTD-007 Directional shadow map size is a power of two

When the directional light shadow map resource changes to a size that is not a power of two, the Hearth light module shall replace the size with the next power of two and log a warning.

Source: Bevy v0.20.1 `crates/bevy_light/src/directional_light.rs:208`, `crates/bevy_light/src/directional_light.rs:202`, `crates/bevy_light/src/lib.rs:186`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a directional shadow map size set to 3000
- **WHEN** the validation system runs
- **THEN** the size is 4096 and one warning is logged

#### Scenario: Power of two kept

- **GIVEN** the default directional shadow map size of 2048
- **WHEN** the validation system runs
- **THEN** the size stays 2048 and no warning is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps 3000
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-007 fails

### Requirement: HTD-008 Sun disk presets

The Hearth light module shall provide sun disk presets with angular sizes of 0.00930842 radians and intensity 1 for Earth, 0.00615 radians and intensity 1 for Mars and 0 with intensity 0 for no disk, with Earth as the default.

Source: Bevy v0.20.1 `crates/bevy_light/src/directional_light.rs:268`, `crates/bevy_light/src/directional_light.rs:283`, `crates/bevy_light/src/directional_light.rs:292`, `crates/bevy_light/src/directional_light.rs:300`, `crates/bevy_light/src/directional_light.rs:306`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the three sun disk presets and the default sun disk
- **WHEN** their angular sizes and intensities are read
- **THEN** they equal 0.00930842 and 1, 0.00615 and 1, 0 and 0, and the default equals the Earth preset

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: an Earth preset of 0.0093
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-008 fails

### Requirement: HTD-009 Rectangular area light

When a view-visible rectangular area light is extracted, the Hearth light module shall treat it as a shadowless area light in its local XY plane facing local negative Z with its colour and range, a width and height scaled by its transform X and Y axis lengths and an intensity divided by pi times that scaled area.

Source: Bevy v0.20.1 `crates/bevy_light/src/rect_light.rs:21`, `crates/bevy_light/src/rect_light.rs:42`, `crates/bevy_pbr/src/render/light.rs:899`, `crates/bevy_pbr/src/render/light.rs:917`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-06, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a visible 2 by 1 rectangular light of intensity 1000 with unit scale facing negative Z
- **WHEN** the light is extracted
- **THEN** the extracted light carries width 2, height 1, intensity 1000 divided by 2 pi and the forward axis negative Z

#### Scenario: Scaled transform

- **GIVEN** a visible 1 by 1 rectangular light whose transform has X scale 3
- **WHEN** the light is extracted
- **THEN** the extracted width is 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops the height
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-009 fails

### Requirement: HTD-010 Ambient light defaults

When an ambient light is created with default values, the Hearth light module shall set white colour, a brightness of 80 and lightmapped mesh contribution on.

Source: Bevy v0.20.1 `crates/bevy_light/src/ambient_light.rs:32`, `crates/bevy_light/src/ambient_light.rs:82`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default ambient light
- **WHEN** its fields are read
- **THEN** brightness is 80 and lightmapped mesh contribution is on

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default brightness of 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-010 fails

### Requirement: HTD-011 Global ambient light and per-camera override

While a camera holds an ambient light component, the Hearth PBR renderer shall use that component instead of the global ambient light resource for the camera view.

Source: Bevy v0.20.1 `crates/bevy_light/src/ambient_light.rs:62`, `crates/bevy_light/src/ambient_light.rs:82`, `crates/bevy_pbr/src/render/light.rs:302`, `crates/bevy_pbr/src/render/light.rs:320`, `crates/bevy_pbr/src/render/light.rs:1758`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a global ambient brightness of 80 and a camera with an ambient light of brightness 5
- **WHEN** the view lights are prepared
- **THEN** the view uses brightness 5

#### Scenario: No override

- **GIVEN** a global ambient brightness of 80 and a camera without an ambient light component
- **WHEN** the view lights are prepared
- **THEN** the view uses brightness 80

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that always uses the global resource
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-011 fails

### Requirement: HTD-012 Photometric constants

The Hearth light module shall expose the Bevy photometric constants, among them 90 lumens per LED watt, 13.8 lumens per incandescent watt, 19.8 lumens per halogen watt, 1000000 lumens for the cinema light constant and illuminance values from 0.0001 lux for a moonless night to 130000 lux for raw sunlight.

Source: Bevy v0.20.1 `crates/bevy_light/src/lib.rs:109`, `crates/bevy_light/src/lib.rs:113`, `crates/bevy_light/src/lib.rs:117`, `crates/bevy_light/src/lib.rs:132`, `crates/bevy_light/src/lib.rs:157`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the photometric constants
- **WHEN** they are read
- **THEN** each equals the Bevy value, including OFFICE at 320, AMBIENT_DAYLIGHT at 10000 and DIRECT_SUNLIGHT at 100000

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build with OFFICE at 300
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-012 fails

### Requirement: HTD-013 Light plugin registration

When the light plugin is added to an app, the Hearth light module shall insert the global ambient light and both shadow map resources, require clusters on 3D cameras and add the light systems to PostUpdate with bounds updated before view frusta, cluster assignment after visibility checks, point and spot light frusta after cluster assignment and light mesh visibility after the light frusta.

Source: Bevy v0.20.1 `crates/bevy_light/src/lib.rs:166`, `crates/bevy_light/src/lib.rs:187`, `crates/bevy_light/src/lib.rs:202`, `crates/bevy_light/src/lib.rs:218`, `crates/bevy_light/src/lib.rs:322`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with the light plugin
- **WHEN** one update runs with a point light
- **THEN** the bounding sphere, cluster assignment, frusta and light visibility systems ran in that order

#### Scenario: Resources

- **GIVEN** an app with the light plugin
- **WHEN** its resources are read
- **THEN** the global ambient light, directional light shadow map and point light shadow map resources exist

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that runs visibility checks before frusta are updated
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-013 fails

### Requirement: HTD-014 Light gizmos

Where the bevy_gizmos feature adds the light gizmo plugin, the Hearth light module shall draw a gizmo for each light that holds the show-light-gizmo component and, with the draw-all setting on (off by default), for every other light, coloured by the colour mode of its marker or, for a marker without one, by the configured mode, which defaults to the light colour.

Source: Bevy v0.20.1 `crates/bevy_light/src/gizmos.rs:133`, `crates/bevy_light/src/gizmos.rs:165`, `crates/bevy_light/src/gizmos.rs:216`, `crates/bevy_light/src/gizmos.rs:269`, `crates/bevy_light/src/lib.rs:248`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-08, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** one spot light with the show-light-gizmo component and one without
- **WHEN** the gizmo systems run with draw-all off
- **THEN** one spot light gizmo is drawn

#### Scenario: Marker colour override

- **GIVEN** a light whose show-light-gizmo component sets a manual colour and a config colour mode of by light type
- **WHEN** the gizmo systems run
- **THEN** its gizmo uses the manual colour

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws both
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-014 fails

### Requirement: HTD-167 Directional light shadow frusta

While a directional light with shadow maps on is view-visible, the Hearth light module shall replace its frusta after its cascades are built in PostUpdate with one frustum per cascade for each camera view, each derived from that cascade's clip-from-world matrix, and leave the frusta of any other directional light unchanged.

Source: Bevy v0.20.1 `crates/bevy_light/src/directional_light.rs:217`, `crates/bevy_light/src/directional_light.rs:235`, `crates/bevy_light/src/directional_light.rs:247`, `crates/bevy_light/src/lib.rs:192`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a view-visible directional light with shadow maps on and two cascades built for one camera
- **WHEN** the directional light frusta system runs
- **THEN** its frusta hold two frusta for that camera, each matching its cascade clip-from-world matrix

#### Scenario: Shadows off

- **GIVEN** a view-visible directional light with shadow maps off
- **WHEN** the directional light frusta system runs
- **THEN** its frusta are left unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that builds frusta for only the first cascade
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-167 fails

### Requirement: HTD-168 Rectangular light uniform fallback

If storage buffers are unavailable for clustered lights, then the Hearth PBR renderer shall write only the first 8 extracted rectangular lights to each view's light uniform and log one warning the first time more than 8 exist.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/light.rs:246`, `crates/bevy_pbr/src/render/light.rs:1178`, `crates/bevy_pbr/src/render/light.rs:1194`, `crates/bevy_pbr/src/render/light.rs:2071`.

Known Bevy quirk: the fallback writes the rectangular lights to every view without checking render layers, `crates/bevy_pbr/src/render/light.rs:2073`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-06, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** storage buffers unavailable and 10 visible rectangular lights
- **WHEN** the view lights are prepared
- **THEN** at most 8 rectangular lights are written to the view uniform and one warning is logged

#### Scenario: Clustered path

- **GIVEN** storage buffers available and 10 visible rectangular lights
- **WHEN** the view lights are prepared
- **THEN** no rectangular light is written to the view uniform and no warning is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that writes all 10 rectangular lights to the uniform
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-168 fails

### Requirement: HTD-169 Rectangular light lookup table warning

If a rectangular light is extracted in a build without the area light lookup tables, then the Hearth PBR renderer shall log one warning for the life of the app and still extract the light.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/light.rs:902`, `crates/bevy_light/src/rect_light.rs:17`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a build without the area light lookup tables and two visible rectangular lights
- **WHEN** the lights are extracted over two frames
- **THEN** exactly one warning is logged and both lights are still extracted

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that logs the warning every frame
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-169 fails
