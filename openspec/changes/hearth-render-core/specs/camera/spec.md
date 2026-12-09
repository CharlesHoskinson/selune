# Hearth cameras, projections, primitives and visibility

## ADDED Requirements

### Requirement: HRN-131 Camera defaults

The Hearth camera system shall create a camera as active with order 0, no viewport, the default clear colour config, MSAA writeback Auto and culling not inverted, targeting the primary window.

Source: Bevy v0.20.1 `crates/bevy_camera/src/camera.rs:383`, `crates/bevy_camera/src/camera.rs:417`, `crates/bevy_camera/src/clear_color.rs:37`, `crates/bevy_camera/src/camera.rs:895`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a camera with default fields
- **WHEN** its fields are read
- **THEN** it is active, order is 0, viewport is none and the target is the primary window

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-131 fails

### Requirement: HRN-132 Computed camera values

When a camera is added, its projection changes, its viewport size or sub-camera view changes, or its target window is created, resized or rescaled or its target image is added or modified, the Hearth camera system shall recompute the target info of that camera in the CameraUpdateSystems set and, for a nonzero logical viewport size, update its projection and clip-from-view matrix.

Source: Bevy v0.20.1 `crates/bevy_render/src/camera.rs:74`, `crates/bevy_render/src/camera.rs:390`, `crates/bevy_render/src/camera.rs:427`, `crates/bevy_render/src/camera.rs:428`, `crates/bevy_render/src/camera.rs:440`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a camera on a window resized from 800 by 600 to 400 by 300
- **WHEN** the camera update systems run
- **THEN** the computed physical target size is 400 by 300 and the projection aspect ratio is 4 to 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-132 fails

### Requirement: HRN-133 Viewport and target sizes

The Hearth camera system shall report the physical and logical viewport rectangle and size of a camera from its viewport, or from the full render target for a camera without a viewport, with logical size equal to physical size divided by the target scale factor.

Source: Bevy v0.20.1 `crates/bevy_camera/src/camera.rs:444`, `crates/bevy_camera/src/camera.rs:458`, `crates/bevy_camera/src/camera.rs:480`, `crates/bevy_camera/src/camera.rs:521`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a camera without a viewport on a 1600 by 1200 physical target with scale factor 2
- **WHEN** the logical viewport size is read
- **THEN** it is 800 by 600

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-133 fails

### Requirement: HRN-134 Viewport clamping

When a viewport is clamped to a target size, for each axis where viewport position plus size exceeds the target size, the Hearth camera system shall shrink the size to end at the target edge for a position inside the target, else move the position to the last pixel with size 1, or set both to 0 for a zero target size.

Source: Bevy v0.20.1 `crates/bevy_camera/src/camera.rs:92`, `crates/bevy_camera/src/camera.rs:95`, `crates/bevy_camera/src/camera.rs:106`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a viewport at x 90 of width 20 and a target 100 wide
- **WHEN** it is clamped
- **THEN** its width is 10; at x 120 it moves to x 99 with width 1

#### Scenario: Edge case

- **GIVEN** a viewport at x 100 of width 0 and a target 100 wide
- **WHEN** it is clamped
- **THEN** it stays at x 100 with width 0, because position plus size does not exceed the target width

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-134 fails

### Requirement: HRN-135 World and viewport conversions

The Hearth camera system shall convert world positions to viewport positions and normalised device coordinates and convert viewport positions to world rays and 2D world points, using the camera computed projection and global transform.

Source: Bevy v0.20.1 `crates/bevy_camera/src/camera.rs:580`, `crates/bevy_camera/src/camera.rs:648`, `crates/bevy_camera/src/camera.rs:710`, `crates/bevy_camera/src/camera.rs:737`, `crates/bevy_camera/src/camera.rs:1142`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a perspective camera at the origin looking down negative z on a 100 by 100 target
- **WHEN** viewport_to_world runs for the centre point 50, 50
- **THEN** the ray direction is forward, negative z

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-135 fails

### Requirement: HRN-136 Viewport conversion errors

If a viewport conversion runs for a camera without a computed logical viewport rectangle, a world-to-viewport conversion yields an NDC depth above 1 or below 0, or a computed point or ray direction is NaN, then the Hearth camera system shall return the NoViewportSize, PastNearPlane, PastFarPlane or InvalidData error respectively.

Source: Bevy v0.20.1 `crates/bevy_camera/src/camera.rs:545`, `crates/bevy_camera/src/camera.rs:550`, `crates/bevy_camera/src/camera.rs:552`, `crates/bevy_camera/src/camera.rs:555`, `crates/bevy_camera/src/camera.rs:670`, `crates/bevy_camera/src/camera.rs:806`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a camera whose target info is not computed yet
- **WHEN** world_to_viewport runs
- **THEN** it returns the no-viewport-size error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-136 fails

### Requirement: HRN-137 Exposure

The Hearth camera system shall default camera exposure to EV100 9.7 and compute the exposure multiplier as 2 to the power of minus EV100 divided by 1.2, with presets sunlight 15, overcast 12 and indoor 7.

Source: Bevy v0.20.1 `crates/bevy_camera/src/camera.rs:233`, `crates/bevy_camera/src/camera.rs:256`, `crates/bevy_camera/src/camera.rs:264`, `crates/bevy_camera/src/camera.rs:275`, `crates/bevy_camera/src/camera.rs:280`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the default exposure
- **WHEN** its multiplier is computed
- **THEN** it equals 2 to the power -9.7 divided by 1.2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-137 fails

### Requirement: HRN-138 Physical camera EV100

The Hearth camera system shall compute EV100 from physical camera parameters as log2 of aperture squared times 100 divided by shutter time times sensitivity.

Source: Bevy v0.20.1 `crates/bevy_camera/src/camera.rs:289`, `crates/bevy_camera/src/camera.rs:309`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** aperture f/1, shutter 1 second and ISO 100
- **WHEN** ev100 is computed
- **THEN** it equals 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-138 fails

### Requirement: HRN-139 Render targets

The Hearth camera system shall normalise a camera render target of a window reference, an image, a manual texture view or no colour target with a size into the matching normalised render target, returning none for a primary-window target in a world without a primary window.

Source: Bevy v0.20.1 `crates/bevy_camera/src/camera.rs:895`, `crates/bevy_camera/src/camera.rs:924`, `crates/bevy_window/src/window.rs:88`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a camera with the default window target and a primary window entity 7
- **WHEN** the target is normalised
- **THEN** it is the window target for entity 7

#### Scenario: Edge case

- **GIVEN** a camera with the default window target and no primary window
- **WHEN** the target is normalised
- **THEN** the result is none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-139 fails

### Requirement: HRN-140 Clear colour

The Hearth camera system shall default the ClearColor resource to the sRGB colour 43, 44, 47 and apply a camera clear colour config of Default, Custom or None to choose the resource colour, the custom colour or no clear.

Source: Bevy v0.20.1 `crates/bevy_camera/src/clear_color.rs:15`, `crates/bevy_camera/src/clear_color.rs:61`, `crates/bevy_render/src/view/mod.rs:1434`.

Bridge ops: `gl_clear_color`, `gl_clear`.

#### Scenario: Acceptance

- **GIVEN** a camera with ClearColorConfig Default and the default ClearColor
- **WHEN** the main pass clears
- **THEN** the target is cleared to sRGB 43, 44, 47

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-140 fails

### Requirement: HRN-141 Camera kinds and HDR

The Hearth camera system shall give a Camera2d entity a Camera with the default 2D orthographic projection and a Camera3d entity a Camera with the default perspective projection, default the 3D depth load op to a clear with 0 as the reverse-z far plane, and select an Rgba16Float main texture for a camera with Hdr.

Source: Bevy v0.20.1 `crates/bevy_camera/src/components.rs:11`, `crates/bevy_camera/src/components.rs:24`, `crates/bevy_camera/src/components.rs:70`, `crates/bevy_render/src/camera.rs:619`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a Camera3d entity with Hdr
- **WHEN** it spawns and its camera is extracted
- **THEN** it has a Camera, a perspective Projection, a depth load op of Clear(0.0) and an Rgba16Float main texture format

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-141 fails

### Requirement: HRN-142 Compositing space request

The Hearth camera system shall default the compositing space request of a camera to Srgb and report Linear as the only linear space.

Source: Bevy v0.20.1 `crates/bevy_camera/src/components.rs:94`, `crates/bevy_camera/src/components.rs:107`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the default compositing space
- **WHEN** is_linear is queried for it and for Linear
- **THEN** it is false for Srgb and true for Linear

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-142 fails

### Requirement: HRN-143 Perspective projection

The Hearth camera system shall default a perspective projection to a vertical field of view of pi divided by 4, near 0.1, far 1000 and aspect ratio 1, and set the aspect ratio to the logical viewport width divided by height on each camera recompute with a nonzero logical viewport size.

Source: Bevy v0.20.1 `crates/bevy_camera/src/projection.rs:418`, `crates/bevy_camera/src/projection.rs:388`, `crates/bevy_render/src/camera.rs:428`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a camera without a viewport and a default perspective projection on a 1600 by 900 target
- **WHEN** the camera update systems run
- **THEN** fov is pi divided by 4, near 0.1, far 1000 and the aspect ratio is 16 to 9

#### Scenario: Edge case

- **GIVEN** a camera whose logical viewport size has a zero dimension
- **WHEN** the camera update systems run
- **THEN** the projection aspect ratio is left unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-143 fails

### Requirement: HRN-144 Custom near clip plane

Where a perspective projection holds a near clip plane whose normal differs from 0, 0, -1, the Hearth camera system shall adjust its clip-from-view matrix to that oblique near plane, so that geometry on the side opposite the plane normal is clipped.

Source: Bevy v0.20.1 `crates/bevy_camera/src/projection.rs:338`, `crates/bevy_camera/src/projection.rs:437`, `crates/bevy_camera/src/projection.rs:439`, `crates/bevy_camera/src/projection.rs:493`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a perspective projection with a unit near clip plane normal other than 0, 0, -1
- **WHEN** a view-space point on the normal side of the plane and one on the opposite side are projected
- **THEN** the first has an NDC depth of at most 1 and the second an NDC depth above 1

#### Scenario: Edge case

- **GIVEN** a perspective projection whose near clip plane normal is 0, 0, -1 with any distance component
- **WHEN** its clip-from-view matrix is built
- **THEN** it equals the unadjusted infinite reverse-z perspective matrix

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-144 fails

### Requirement: HRN-145 Orthographic projection

The Hearth camera system shall default a 2D orthographic projection to scale 1, near -1000, far 1000, viewport origin 0.5, 0.5 and scaling mode WindowSize, and a 3D one to the same values with near 0.

Source: Bevy v0.20.1 `crates/bevy_camera/src/projection.rs:771`, `crates/bevy_camera/src/projection.rs:782`, `crates/bevy_camera/src/projection.rs:533`, `crates/bevy_camera/src/projection.rs:693`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the default 2D orthographic projection on an 800 by 600 window
- **WHEN** its area is computed
- **THEN** the area spans -400 to 400 by -300 to 300

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-145 fails

### Requirement: HRN-146 Projection variants and custom projections

The Hearth camera system shall default the Projection component to a perspective projection and dispatch a custom projection to its user-defined clip-from-view, far plane and frustum corner functions.

Source: Bevy v0.20.1 `crates/bevy_camera/src/projection.rs:276`, `crates/bevy_camera/src/projection.rs:256`, `crates/bevy_camera/src/projection.rs:71`, `crates/bevy_camera/src/visibility/mod.rs:634`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a camera with a custom projection whose far plane is 50
- **WHEN** the frustum updates
- **THEN** the frustum far plane lies at distance 50

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-146 fails

### Requirement: HRN-147 Axis-aligned bounding boxes

The Hearth camera system shall take a mesh axis-aligned bounding box from its precomputed final bounds first, else enclose its Float32x3 position attribute, returning none for a missing or empty attribute, and build boxes from min and max points or as the box enclosing a set of points.

Source: Bevy v0.20.1 `crates/bevy_camera/src/primitives.rs:20`, `crates/bevy_camera/src/primitives.rs:69`, `crates/bevy_camera/src/primitives.rs:93`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the points 1, 2, 3 and -1, 0, 5
- **WHEN** enclosing runs
- **THEN** the box min is -1, 0, 3 and max is 1, 2, 5

#### Scenario: Edge case

- **GIVEN** an empty set of points
- **WHEN** enclosing runs
- **THEN** it returns none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-147 fails

### Requirement: HRN-148 Frustum tests

The Hearth camera system shall report a sphere or oriented box lying fully outside any tested half-space as not intersecting a frustum, testing the near and far planes only on request, and report an axis-aligned box as contained only for a box inside every half-space.

Source: Bevy v0.20.1 `crates/bevy_camera/src/primitives.rs:252`, `crates/bevy_camera/src/primitives.rs:269`, `crates/bevy_camera/src/primitives.rs:296`, `crates/bevy_camera/src/primitives.rs:311`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a frustum and a sphere fully outside one plane
- **WHEN** intersects_sphere runs
- **THEN** it returns false; a sphere straddling three planes returns true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-148 fails

### Requirement: HRN-149 Cubemap and cascade frusta

The Hearth camera system shall hold six frusta for cubemap views, name face indices 0 to 5 as +x, -x, +y, -y, +z and -z and any other index as invalid, default the cubemap layout to CrossVertical, and hold per view a list of shadow cascade frusta.

Source: Bevy v0.20.1 `crates/bevy_camera/src/primitives.rs:345`, `crates/bevy_camera/src/primitives.rs:378`, `crates/bevy_camera/src/primitives.rs:393`, `crates/bevy_camera/src/primitives.rs:415`, `crates/bevy_camera/src/primitives.rs:444`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** cubemap frusta
- **WHEN** face_index_to_name runs for face 0 and face 6
- **THEN** it returns +x and invalid

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-149 fails

### Requirement: HRN-150 Visibility component

The Hearth visibility system shall default Visibility to Inherited and toggle between the two named states of each toggle function, leaving a value outside that pair unchanged.

Source: Bevy v0.20.1 `crates/bevy_camera/src/visibility/mod.rs:87`, `crates/bevy_camera/src/visibility/mod.rs:102`, `crates/bevy_camera/src/visibility/mod.rs:112`, `crates/bevy_camera/src/visibility/mod.rs:122`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a Visibility of Hidden
- **WHEN** toggle_inherited_visible runs
- **THEN** it stays Hidden; toggle_inherited_hidden turns it into Inherited

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-150 fails

### Requirement: HRN-151 Inherited visibility propagation

When visibility or parent links change, the Hearth visibility system shall set InheritedVisibility visible for an entity whose Visibility is Visible, or Inherited with no parent, a parent lacking visibility components or an inherited-visible parent, and hidden otherwise, propagating to descendants.

Source: Bevy v0.20.1 `crates/bevy_camera/src/visibility/mod.rs:651`, `crates/bevy_camera/src/visibility/mod.rs:678`, `crates/bevy_camera/src/visibility/mod.rs:712`, `crates/bevy_camera/src/visibility/mod.rs:1267`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a hidden parent with an Inherited child and a Visible grandchild
- **WHEN** propagation runs
- **THEN** the child is not inherited-visible and the grandchild is inherited-visible

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-151 fails

### Requirement: HRN-152 View visibility and culling

When visibility checks run for an active camera, the Hearth visibility system shall mark ViewVisibility visible for each inherited-visible entity without NoCpuCulling whose render layers intersect the camera layers, that is in visibility range, and whose Aabb or sphere intersects the frustum ignoring the far plane, skipping the frustum test for entities with NoFrustumCulling or neither bound and for NoCpuCulling cameras.

Source: Bevy v0.20.1 `crates/bevy_camera/src/visibility/mod.rs:780`, `crates/bevy_camera/src/visibility/mod.rs:804`, `crates/bevy_camera/src/visibility/mod.rs:809`, `crates/bevy_camera/src/visibility/mod.rs:814`, `crates/bevy_camera/src/visibility/mod.rs:823`, `crates/bevy_camera/src/visibility/mod.rs:846`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a camera and two visible meshes, one inside and one outside the frustum
- **WHEN** visibility checks run
- **THEN** only the inside mesh is view-visible

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-152 fails

### Requirement: HRN-153 Visible entity lists and classes

The Hearth visibility system shall record per active view the sorted visible entities of each visibility class and, through the visibility class hook, add the component type to the VisibilityClass held by its entity, including on a cloned entity.

Source: Bevy v0.20.1 `crates/bevy_camera/src/visibility/mod.rs:211`, `crates/bevy_camera/src/visibility/mod.rs:861`, `crates/bevy_camera/src/visibility/mod.rs:872`, `crates/bevy_camera/src/visibility/mod.rs:933`, `crates/bevy_camera/src/visibility/mod.rs:1297`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with a component whose on-add hook is add_visibility_class, cloned once
- **WHEN** the class lists are read
- **THEN** both entities hold a class list of length 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-153 fails

### Requirement: HRN-154 Automatic bounds and frusta

The Hearth visibility system shall insert an Aabb computed from the mesh for each Mesh3d entity without an Aabb, NoFrustumCulling or NoAutoAabb, recompute it on a mesh handle or asset change, and recompute the frustum of each entity with a projection whose GlobalTransform or Projection changed.

Source: Bevy v0.20.1 `crates/bevy_camera/src/visibility/mod.rs:557`, `crates/bevy_camera/src/visibility/mod.rs:577`, `crates/bevy_camera/src/visibility/mod.rs:585`, `crates/bevy_camera/src/visibility/mod.rs:627`, `crates/bevy_camera/src/projection.rs:24`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a mesh entity without an Aabb
- **WHEN** one update runs
- **THEN** the entity holds an Aabb that encloses its mesh positions

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-154 fails

### Requirement: HRN-155 Visibility ranges

The Hearth visibility system shall treat an entity with a visibility range as visible from a camera at distance d only for d at least the start margin start and below the end margin end, with abrupt ranges having zero-width margins.

Source: Bevy v0.20.1 `crates/bevy_camera/src/visibility/range.rs:80`, `crates/bevy_camera/src/visibility/range.rs:137`, `crates/bevy_camera/src/visibility/range.rs:159`, `crates/bevy_camera/src/visibility/range.rs:230`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an abrupt range of 5 to 10
- **WHEN** visibility is tested at distances 4, 5 and 10
- **THEN** only distance 5 is visible

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-155 fails

### Requirement: HRN-156 Render layers

The Hearth camera system shall default render layers to layer 0, treat two layer sets as intersecting only for a shared layer, and compute union, intersection and symmetric difference as bitwise block operations, dropping trailing zero blocks beyond the first from intersection and symmetric difference.

Source: Bevy v0.20.1 `crates/bevy_camera/src/visibility/render_layers.rs:49`, `crates/bevy_camera/src/visibility/render_layers.rs:121`, `crates/bevy_camera/src/visibility/render_layers.rs:173`, `crates/bevy_camera/src/visibility/render_layers.rs:180`, `crates/bevy_camera/src/visibility/render_layers.rs:192`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** layers 1 and 2 and layers 2 and 3
- **WHEN** their intersection and union are computed
- **THEN** the intersection is layer 2 and the union is layers 1, 2 and 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-156 fails
