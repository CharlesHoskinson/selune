# Hearth cameras, projections, primitives and visibility

## ADDED Requirements

### Requirement: HRN-131 Camera defaults

The Hearth camera system shall create a camera as active with order 0, no viewport, the default clear colour config, MSAA writeback Auto and culling not inverted, targeting the primary window.

Source: Bevy v0.20.1 `crates/bevy_camera/src/camera.rs:385`, `crates/bevy_camera/src/camera.rs:416`, `crates/bevy_camera/src/camera.rs:893`.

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

When a camera, its projection or its render target changes, the Hearth camera system shall recompute the target info, clip-from-view matrix and old viewport size of that camera in the CameraUpdateSystems set.

Source: Bevy v0.20.1 `crates/bevy_camera/src/camera.rs:219`, `crates/bevy_camera/src/camera.rs:198`, `crates/bevy_camera/src/lib.rs:44`, `crates/bevy_render/src/camera.rs:354`.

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

When a viewport is clamped to a target size, the Hearth camera system shall shrink the viewport to end at the target edge and move an origin outside the target to the last pixel inside it with size 1, or to 0 with size 0 for a zero-sized target.

Source: Bevy v0.20.1 `crates/bevy_camera/src/camera.rs:92`, `crates/bevy_camera/src/camera.rs:63`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a viewport at x 90 of width 20 and a target 100 wide
- **WHEN** it is clamped
- **THEN** its width is 10; at x 120 it moves to x 99 with width 1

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

If a viewport conversion runs for a camera without a computed viewport size, or the computed coordinate lies past the near or far plane or holds NaN, then the Hearth camera system shall return the matching NoViewportSize, PastNearPlane, PastFarPlane or InvalidData error.

Source: Bevy v0.20.1 `crates/bevy_camera/src/camera.rs:332`.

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

The Hearth camera system shall normalise a camera render target of the primary window, a window entity, an image or a manual texture view into a normalised render target, returning none for a primary-window target in a world without a primary window.

Source: Bevy v0.20.1 `crates/bevy_camera/src/camera.rs:893`, `crates/bevy_camera/src/camera.rs:924`, `crates/bevy_camera/src/camera.rs:944`, `crates/bevy_camera/src/camera.rs:1155`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a camera with the default window target and a primary window entity 7
- **WHEN** the target is normalised
- **THEN** it is the window target for entity 7

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-139 fails

### Requirement: HRN-140 Clear colour

The Hearth camera system shall default the ClearColor resource to the sRGB colour 43, 44, 47 and apply a camera clear colour config of Default, Custom or None to choose the resource colour, the custom colour or no clear.

Source: Bevy v0.20.1 `crates/bevy_camera/src/clear_color.rs:13`, `crates/bevy_camera/src/clear_color.rs:56`, `crates/bevy_camera/src/clear_color.rs:59`.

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

The Hearth camera system shall give entities with Camera2d or Camera3d the required camera components of their kind, default the 3D depth load op to a clear with 0 as the reverse-z far plane, and render a camera with Hdr to a floating-point main texture.

Source: Bevy v0.20.1 `crates/bevy_camera/src/components.rs:16`, `crates/bevy_camera/src/components.rs:25`, `crates/bevy_camera/src/components.rs:60`, `crates/bevy_camera/src/components.rs:89`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a Camera3d entity with Hdr
- **WHEN** it spawns
- **THEN** it has a camera with a 3D projection and its main texture format is a float format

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

The Hearth camera system shall default a perspective projection to a vertical field of view of pi divided by 4, near 0.1, far 1000 and aspect ratio 1, and update the aspect ratio to width divided by height on a target resize.

Source: Bevy v0.20.1 `crates/bevy_camera/src/projection.rs:284`, `crates/bevy_camera/src/projection.rs:418`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a default perspective projection on a 1600 by 900 target
- **WHEN** the projection updates
- **THEN** fov is pi divided by 4, near 0.1, far 1000 and the aspect ratio is 16 to 9

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-143 fails

### Requirement: HRN-144 Custom near clip plane

Where a perspective projection holds a custom near clip plane, the Hearth camera system shall build its clip-from-view matrix with that oblique near plane.

Source: Bevy v0.20.1 `crates/bevy_camera/src/projection.rs:424`, `crates/bevy_camera/src/projection.rs:801`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a perspective projection with a custom near plane
- **WHEN** a point in front of that plane is projected
- **THEN** its depth lies inside the clip range and a point behind the plane is clipped

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-144 fails

### Requirement: HRN-145 Orthographic projection

The Hearth camera system shall default a 2D orthographic projection to scale 1, near -1000, far 1000, viewport origin 0.5, 0.5 and scaling mode WindowSize, and a 3D one to the same values with near 0.

Source: Bevy v0.20.1 `crates/bevy_camera/src/projection.rs:580`, `crates/bevy_camera/src/projection.rs:771`, `crates/bevy_camera/src/projection.rs:782`, `crates/bevy_camera/src/projection.rs:533`.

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

Source: Bevy v0.20.1 `crates/bevy_camera/src/projection.rs:217`, `crates/bevy_camera/src/projection.rs:276`, `crates/bevy_camera/src/projection.rs:112`, `crates/bevy_camera/src/projection.rs:44`.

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

The Hearth camera system shall compute a mesh axis-aligned bounding box from its position attribute and build boxes from min and max points or as the box enclosing a set of points.

Source: Bevy v0.20.1 `crates/bevy_camera/src/primitives.rs:10`, `crates/bevy_camera/src/primitives.rs:62`, `crates/bevy_camera/src/primitives.rs:69`, `crates/bevy_camera/src/primitives.rs:93`, `crates/bevy_camera/src/primitives.rs:685`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the points 1, 2, 3 and -1, 0, 5
- **WHEN** enclosing runs
- **THEN** the box min is -1, 0, 3 and max is 1, 2, 5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-147 fails

### Requirement: HRN-148 Frustum tests

The Hearth camera system shall report whether a sphere, an oriented box or an axis-aligned box intersects a frustum, treating a shape on the inside of every plane as contained and a shape fully outside any plane as outside.

Source: Bevy v0.20.1 `crates/bevy_camera/src/primitives.rs:247`, `crates/bevy_camera/src/primitives.rs:252`, `crates/bevy_camera/src/primitives.rs:269`, `crates/bevy_camera/src/primitives.rs:311`.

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

The Hearth camera system shall hold six frusta for cubemap views in the face order of CUBE_MAP_FACES, default the cubemap layout to CrossVertical and hold one frustum per shadow cascade.

Source: Bevy v0.20.1 `crates/bevy_camera/src/primitives.rs:333`, `crates/bevy_camera/src/primitives.rs:345`, `crates/bevy_camera/src/primitives.rs:392`, `crates/bevy_camera/src/primitives.rs:407`, `crates/bevy_camera/src/primitives.rs:443`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** cubemap frusta
- **WHEN** face_index_to_name runs for face 0
- **THEN** it returns the first face name of CUBE_MAP_FACES

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-149 fails

### Requirement: HRN-150 Visibility component

The Hearth visibility system shall default Visibility to Inherited and toggle between the two named states of each toggle function, leaving a value outside that pair unchanged.

Source: Bevy v0.20.1 `crates/bevy_camera/src/visibility/mod.rs:83`, `crates/bevy_camera/src/visibility/mod.rs:102`, `crates/bevy_camera/src/visibility/mod.rs:1285`.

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

When visibility or parent links change, the Hearth visibility system shall set InheritedVisibility of each entity to visible only for an entity whose Visibility is Visible, or Inherited under a visible parent, treating an entity with a missing parent as a root.

Source: Bevy v0.20.1 `crates/bevy_camera/src/visibility/mod.rs:164`, `crates/bevy_camera/src/visibility/mod.rs:950`, `crates/bevy_camera/src/visibility/mod.rs:1039`, `crates/bevy_camera/src/visibility/mod.rs:1267`.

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

When visibility checks run, the Hearth visibility system shall mark ViewVisibility visible for each inherited-visible entity whose render layers intersect a camera layers and whose bounds intersect that camera frustum, skipping the frustum test for entities with NoFrustumCulling.

Source: Bevy v0.20.1 `crates/bevy_camera/src/visibility/mod.rs:226`, `crates/bevy_camera/src/visibility/mod.rs:318`, `crates/bevy_camera/src/visibility/mod.rs:748`.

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

The Hearth visibility system shall record per view the visible entities of each visibility class and add the component type to the class list of its entity through the visibility class hook, including on a cloned entity.

Source: Bevy v0.20.1 `crates/bevy_camera/src/visibility/mod.rs:211`, `crates/bevy_camera/src/visibility/mod.rs:344`, `crates/bevy_camera/src/visibility/mod.rs:933`, `crates/bevy_camera/src/visibility/mod.rs:1297`.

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

The Hearth visibility system shall compute an Aabb for each mesh entity without NoAutoAabb from its mesh and update the frustum of each camera from its projection and transform in the visibility systems.

Source: Bevy v0.20.1 `crates/bevy_camera/src/visibility/mod.rs:551`, `crates/bevy_camera/src/visibility/mod.rs:557`, `crates/bevy_camera/src/visibility/mod.rs:627`, `crates/bevy_camera/src/visibility/mod.rs:469`.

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

The Hearth camera system shall default render layers to layer 0, treat two layer sets as intersecting only for a shared layer, and compute union, intersection and symmetric difference as bitwise set operations with trailing empty words dropped.

Source: Bevy v0.20.1 `crates/bevy_camera/src/visibility/render_layers.rs:5`, `crates/bevy_camera/src/visibility/render_layers.rs:20`, `crates/bevy_camera/src/visibility/render_layers.rs:121`, `crates/bevy_camera/src/visibility/render_layers.rs:180`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** layers 1 and 2 and layers 2 and 3
- **WHEN** their intersection and union are computed
- **THEN** the intersection is layer 2 and the union is layers 1, 2 and 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-156 fails
