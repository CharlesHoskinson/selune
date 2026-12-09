# Hearth 3D: Shadows

## ADDED Requirements

### Requirement: HTD-015 Cascade config builder defaults

When a cascade shadow config is built from default builder values, the Hearth light module shall use a minimum distance of 0.1, a maximum distance of 150, a first cascade far bound of 10, an overlap proportion of 0.2, 4 cascades on every render backend other than WebGL2, and far bounds spaced geometrically from the first cascade far bound to the maximum distance.

Source: Bevy v0.20.1 `crates/bevy_light/src/cascade.rs:136`, `crates/bevy_light/src/cascade.rs:98`, `crates/bevy_light/src/cascade.rs:41`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default cascade builder on native
- **WHEN** it is built
- **THEN** the config has far bounds 10, about 24.66, about 60.82 and 150, minimum distance 0.1 and overlap 0.2

#### Scenario: Single cascade

- **GIVEN** a default cascade builder with the cascade count set to 1
- **WHEN** it is built
- **THEN** the config has the single far bound 150 and the first cascade far bound is ignored

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build with 3 cascades on native
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-015 fails

### Requirement: HTD-016 Cascade config validation

If a cascade builder has zero cascades, a negative minimum distance, more than one cascade with a minimum distance not below the first cascade far bound, a maximum distance not above the minimum distance, or an overlap proportion outside 0 inclusive to 1 exclusive, with NaN values counted as invalid, then the Hearth light module shall abort the build with a failed assertion and produce no config.

Source: Bevy v0.20.1 `crates/bevy_light/src/cascade.rs:98`, `crates/bevy_light/src/cascade.rs:104`, `crates/bevy_light/src/cascade.rs:109`, `crates/bevy_light/src/cascade.rs:119`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a cascade builder with overlap proportion 1.0
- **WHEN** it is built
- **THEN** the build aborts with the assertion message overlap_proportion must be in [0.0, 1.0) but was 1 and no config is returned

#### Scenario: First bound check

- **GIVEN** a builder with 4 cascades, minimum distance 10 and first cascade far bound 10
- **WHEN** it is built
- **THEN** the build aborts; the same values with 1 cascade build without error

#### Scenario: NaN overlap

- **GIVEN** a cascade builder with overlap proportion NaN
- **WHEN** it is built
- **THEN** the build aborts

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that accepts overlap 1.0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-016 fails

### Requirement: HTD-017 Cascades per view

When the cascade system runs for a directional light with shadow maps enabled, the Hearth light module shall replace the light cascades with, for each active camera, one cascade per configured far bound whose near bound is the minimum distance for the first cascade and the previous far bound scaled by one minus the overlap proportion for each later cascade.

Source: Bevy v0.20.1 `crates/bevy_light/src/cascade.rs:196`, `crates/bevy_light/src/cascade.rs:209`, `crates/bevy_light/src/cascade.rs:218`, `crates/bevy_light/src/cascade.rs:235`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a light with far bounds 10 and 150, minimum distance 0.1, overlap 0.2 and one active camera
- **WHEN** cascades are built
- **THEN** the camera has two cascades with near bounds 0.1 and 8

#### Scenario: Inactive camera

- **GIVEN** the same light and a second camera that is not active
- **WHEN** cascades are built
- **THEN** the light holds cascades for the active camera only

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build without the overlap factor
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-017 fails

### Requirement: HTD-018 Shadow casters and receivers

While a mesh holds the not-shadow-caster component, the Hearth PBR renderer shall leave the mesh out of every shadow map.

Source: Bevy v0.20.1 `crates/bevy_light/src/lib.rs:365`, `crates/bevy_light/src/lib.rs:545`, `crates/bevy_pbr/src/render/mesh.rs:1180`, `crates/bevy_pbr/src/render/light.rs:2562`, `crates/bevy_pbr/src/render/light.rs:2744`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-08, BG-09, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a shadowed light and a cube with the not-shadow-caster component
- **WHEN** shadow visibility is computed and shadows are queued
- **THEN** the cube is in no shadow view visible list and in no shadow phase

#### Scenario: No CPU culling

- **GIVEN** a cube with the not-shadow-caster and no-CPU-culling components
- **WHEN** shadows are queued
- **THEN** the cube is skipped because its render mesh instance lacks the shadow caster flag

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the marker
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-018 fails

### Requirement: HTD-019 Shadow receivers

While a mesh holds the not-shadow-receiver component, the Hearth PBR renderer shall shade the mesh without shadow map, transmitted shadow or contact shadow attenuation.

Source: Bevy v0.20.1 `crates/bevy_light/src/lib.rs:272`, `crates/bevy_pbr/src/render/mesh.rs:774`, `crates/bevy_pbr/src/render/pbr_functions.wesl:478`, `crates/bevy_pbr/src/render/pbr_functions.wesl:484`, `crates/bevy_pbr/src/render/pbr_functions.wesl:505`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-09, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a plane in shadow with the not-shadow-receiver component
- **WHEN** the frame renders
- **THEN** the plane shows no shadow and its mesh flags lack the shadow receiver bit

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that shadows the plane
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-019 fails

### Requirement: HTD-020 Transmitted shadow receivers

While a mesh whose material has diffuse transmission above 0 holds the transmitted-shadow-receiver component and lacks the not-shadow-receiver component, the Hearth PBR renderer shall attenuate the transmitted light of each shadowed light by a shadow lookup at the fragment position moved inward by the material thickness along the inverted normal.

Source: Bevy v0.20.1 `crates/bevy_light/src/lib.rs:282`, `crates/bevy_pbr/src/render/mesh.rs:785`, `crates/bevy_pbr/src/render/pbr_functions.wesl:378`, `crates/bevy_pbr/src/render/pbr_functions.wesl:505`, `crates/bevy_pbr/src/pbr_material.rs:1310`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-09, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a thin plane with diffuse transmission 1.0, the transmitted-shadow-receiver component and a caster behind it
- **WHEN** the frame renders
- **THEN** the light transmitted to the front face is shadowed

#### Scenario: Receiver override

- **GIVEN** the same plane that also holds the not-shadow-receiver component
- **WHEN** the frame renders
- **THEN** the transmitted light is not shadowed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the component
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-020 fails

### Requirement: HTD-021 Shadow filtering method

The Hearth PBR renderer shall filter shadow maps with the shadow filtering method held by the camera, one of hardware 2x2, Gaussian and temporal, with Gaussian as the default for a camera without one.

Source: Bevy v0.20.1 `crates/bevy_light/src/lib.rs:291`, `crates/bevy_pbr/src/render/mesh.rs:473`, `crates/bevy_pbr/src/render/mesh.rs:3689`, `crates/bevy_pbr/src/render/shadow_sampling.wesl:259`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera without a shadow filtering component
- **WHEN** the view key is built
- **THEN** the shadow filter key is Gaussian and the shader def SHADOW_FILTER_METHOD_GAUSSIAN is set

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that defaults to hardware 2x2
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-021 fails

### Requirement: HTD-022 Shadow level of detail origin

The Hearth light module shall resolve visibility ranges for point and spot light shadow views from the shadow LOD origin, which is the lowest entity holding the shadow LOD origin component, else the lowest camera rendering to a window, else the lowest camera, cull every mesh with a visibility range from those views in the absence of any origin, and resolve directional light shadow views from the position of their associated camera.

Source: Bevy v0.20.1 `crates/bevy_light/src/lib.rs:760`, `crates/bevy_light/src/lib.rs:614`, `crates/bevy_light/src/lib.rs:707`, `crates/bevy_camera/src/camera.rs:858`, `crates/bevy_pbr/src/render/light.rs:3145`, `crates/bevy_render/src/view/mod.rs:1244`.

Known Bevy quirk: with no shadow LOD origin entity and no camera, the origin is None and every point and spot light shadow caster that has a visibility range fails the range check and is culled, `crates/bevy_light/src/lib.rs:614`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera rendering to a window, an entity with the shadow LOD origin component 50 units away and a mesh with a visibility range of 0 to 10 around that entity
- **WHEN** point light shadow visibility is computed
- **THEN** the mesh is in the point light shadow lists, judged from the origin entity

#### Scenario: Window camera fallback

- **GIVEN** no shadow LOD origin component, one camera rendering to an image and one rendering to a window
- **WHEN** the origin is resolved
- **THEN** the window camera is the origin

#### Scenario: No origin culls ranged casters

- **GIVEN** no camera and no shadow LOD origin component, a shadowed point light and a shadowed spot light, a mesh with a visibility range of 0 to 1000 and an unrestricted mesh without a visibility range, both inside both lights' range
- **WHEN** point and spot light shadow visibility is computed
- **THEN** the mesh with the visibility range is in neither light's shadow lists and the unrestricted mesh is in both

#### Scenario: Directional view

- **GIVEN** a directional light shadow cascade of a camera and a shadow LOD origin elsewhere
- **WHEN** the cascade view uniform is prepared
- **THEN** its LOD position is the camera position

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that measures point light shadow LOD from the light
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-022 fails

### Requirement: HTD-023 Light limits per view

The Hearth PBR renderer shall keep at most 10 directional lights per view on every render backend other than WebGL2, choosing volumetric lights first, then shadowed lights, then the lowest entity, use at most 4 cascades per light on those backends, cap rectangular lights at 8 on the non-clustered uniform path used without storage buffers, and log one warning the first time each of the directional light, cascade and rectangular light caps is exceeded.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/light.rs:236`, `crates/bevy_pbr/src/render/light.rs:242`, `crates/bevy_pbr/src/render/light.rs:246`, `crates/bevy_pbr/src/render/light.rs:1182`, `crates/bevy_pbr/src/render/light.rs:1206`, `crates/bevy_pbr/src/render/light.rs:1289`, `crates/bevy_pbr/src/render/light.rs:1773`, `crates/bevy_pbr/src/render/light.rs:2072`.

Deviation from Bevy v0.20.1: Bevy sorts directional lights ascending by the key (volumetric, shadow maps enabled, entity), which puts volumetric and shadowed lights last although its comment says first and point lights negate the same flags, so over the cap Bevy drops shadowed lights first; Hearth keeps them first, citing crates/bevy_pbr/src/render/light.rs:1289.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** 11 directional lights on native
- **WHEN** the view lights are prepared
- **THEN** 10 lights are uploaded and one warning is logged

#### Scenario: Shadowed lights kept first

- **GIVEN** 11 directional lights on native where only the light with the highest entity has shadow maps enabled
- **WHEN** the view lights are prepared
- **THEN** the shadowed light is among the 10 uploaded lights and has its shadow cascades

#### Scenario: Clustered rect lights

- **GIVEN** 9 rectangular lights with storage buffers available
- **WHEN** the view lights are prepared
- **THEN** no rectangular light warning is logged and the lights are clustered

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uploads 11
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-023 fails

### Requirement: HTD-024 Light extraction

When the render world extracts lights, the Hearth PBR renderer shall copy each changed point, spot and rectangular light, and each changed directional light without a spot light component, whose view visibility is set, with point and spot intensity divided by 4 pi, rectangular intensity divided by pi times its scaled area, and spot outer angles clamped below pi over 2, and remove the extracted data of each light that is not visible.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/light.rs:333`, `crates/bevy_pbr/src/render/light.rs:403`, `crates/bevy_pbr/src/render/light.rs:482`, `crates/bevy_pbr/src/render/light.rs:574`, `crates/bevy_pbr/src/render/light.rs:713`, `crates/bevy_pbr/src/render/light.rs:690`, `crates/bevy_pbr/src/render/light.rs:926`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a visible point light of 1000 lumens and a hidden spot light
- **WHEN** extraction runs
- **THEN** the render world holds one extracted point light with intensity about 79.58 and no extracted spot light

#### Scenario: Directional light with a spot light component

- **GIVEN** a visible entity holding both a directional light and a spot light
- **WHEN** extraction runs
- **THEN** the entity is extracted as a spot light and holds no extracted directional light

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that extracts hidden lights
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-024 fails

### Requirement: HTD-025 Shadow views and passes

When lights with shadow maps enabled are prepared, the Hearth PBR renderer shall create six cube-face shadow views per shadowed point light and one shared view per shadowed spot light, within the device texture array layer limit, and a sixth of it for cubes, on render backends other than WebGL2, plus one view per cascade of each shadowed directional light for each camera view, and render them in an early shadow pass followed by a late shadow pass that draws only views with occlusion culling.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/light.rs:1164`, `crates/bevy_pbr/src/render/light.rs:1582`, `crates/bevy_pbr/src/render/light.rs:1641`, `crates/bevy_pbr/src/render/light.rs:1678`, `crates/bevy_pbr/src/render/light.rs:1947`, `crates/bevy_pbr/src/render/light.rs:3038`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-04, BG-08, BG-09, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** one shadowed point light, one shadowed spot light and one camera
- **WHEN** lights are prepared
- **THEN** seven shadow views exist

#### Scenario: Directional per camera

- **GIVEN** one shadowed directional light with 4 cascades and two cameras
- **WHEN** lights are prepared
- **THEN** eight directional shadow views exist

#### Scenario: Late pass skipped

- **GIVEN** a shadow view without occlusion culling
- **WHEN** the late shadow pass runs
- **THEN** no render pass is recorded for that view

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that creates one view per point light
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-025 fails

### Requirement: HTD-026 Shadow caster queueing

When shadow views are queued, the Hearth PBR renderer shall queue each visible mesh that is a shadow caster, whose material has shadows enabled and whose render layers intersect the light layers, with its material prepass pipeline specialised for the light key, reusing the cached pipeline until the light key changes or the mesh is marked for respecialisation.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/light.rs:2370`, `crates/bevy_pbr/src/render/light.rs:2441`, `crates/bevy_pbr/src/render/light.rs:2520`, `crates/bevy_pbr/src/render/light.rs:2556`, `crates/bevy_pbr/src/render/light.rs:2670`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-03, BG-08, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** two frames with an unchanged shadow caster
- **WHEN** shadows are queued twice
- **THEN** the pipeline is specialised once

#### Scenario: Material without shadows

- **GIVEN** a mesh whose material has shadows disabled
- **WHEN** shadows are specialised and queued
- **THEN** the mesh is in no shadow phase

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that respecialises every frame
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-026 fails

### Requirement: HTD-027 Contact shadows

While a camera holds the contact shadows component, which requires the depth prepass, the Hearth PBR renderer shall ray-march the depth prepass from each shadow-receiving fragment toward each point, spot or directional light with contact shadows enabled and a shadow factor above 0, using the configured step count, length and thickness, which default to 16, 0.3 and 0.1, and multiply that shadow factor by the result.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/contact_shadows.rs:36`, `crates/bevy_pbr/src/contact_shadows.rs:50`, `crates/bevy_pbr/src/render/pbr_functions.wesl:289`, `crates/bevy_pbr/src/render/pbr_functions.wesl:460`, `crates/bevy_pbr/src/render/pbr_functions.wesl:484`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with contact shadows and a point light with contact shadows enabled
- **WHEN** the frame renders
- **THEN** fragments occluded within the ray length are darkened

#### Scenario: Zero steps

- **GIVEN** a camera with contact shadows set to 0 steps
- **WHEN** the frame renders
- **THEN** no contact shadow is applied

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the light flag
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-027 fails

### Requirement: HTD-170 WebGL2 default cascade count

Where the render backend is WebGL2, which Bevy selects for a wasm32 build with the webgl feature and without the webgpu feature, when a cascade shadow config is built from default builder values, the Hearth light module shall use 1 cascade whose single far bound is the maximum distance.

Source: Bevy v0.20.1 `crates/bevy_light/src/cascade.rs:144`, `crates/bevy_light/src/cascade.rs:46`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default cascade builder in a WebGL2 build
- **WHEN** it is built
- **THEN** the config has the single far bound 150, minimum distance 0.1 and overlap 0.2

#### Scenario: WebGPU feature

- **GIVEN** a default cascade builder in a wasm32 build with both the webgl and webgpu features
- **WHEN** it is built
- **THEN** the config has 4 far bounds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a WebGL2 build that defaults to 4 cascades
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-170 fails

### Requirement: HTD-171 WebGL2 light and shadow limits

Where the render backend is WebGL2, which Bevy selects for a wasm32 build with the webgl feature and without the webgpu feature, the Hearth PBR renderer shall keep at most 1 directional light per view with at most 1 cascade, and limit shadow maps to 1 texture array layer and 1 point light cube, sampled as one 2D depth texture and one cube depth texture.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/light.rs:229`, `crates/bevy_pbr/src/render/light.rs:243`, `crates/bevy_pbr/src/render/light.rs:1171`, `crates/bevy_pbr/src/render/light.rs:1521`, `crates/bevy_pbr/src/render/light.rs:1566`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a WebGL2 build with 2 directional lights, one of them shadowed with 4 configured cascades
- **WHEN** the view lights are prepared
- **THEN** 1 directional light is uploaded with at most 1 cascade, and the directional and cascade warnings are each logged once

#### Scenario: Point light shadows

- **GIVEN** a WebGL2 build with 2 shadowed point lights
- **WHEN** lights are prepared
- **THEN** only the first point light in light order gets its 6 cube-face shadow views

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a WebGL2 build that uploads 2 directional lights
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-171 fails
