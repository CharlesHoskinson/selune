# Hearth tooling: Camera controllers

## ADDED Requirements

### Requirement: HXT-133 Free camera defaults

When a free camera is created with default values, the Hearth camera controller module shall use sensitivity 0.2, W, S, A, D, E and Q for forward, back, left, right, up and down, left Shift to run, the right mouse button and the M key to grab the cursor, walk speed 5, run speed 15, scroll factor 0.04879016, friction 40, Numpad 7, 3 and 1 for axis views with left Control to reverse them and a rotation speed of 60 times pi over 16 radians per second.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/free_camera.rs:138`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default free camera
- **WHEN** its fields are read
- **THEN** the walk speed is 5 and the run speed is 15

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default run speed of 10
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-133 fails

### Requirement: HXT-134 Free camera state defaults

When a free camera state is created with default values, the Hearth camera controller module shall set it enabled with pitch, yaw and velocity 0 and speed multiplier 1.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/free_camera.rs:242`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default free camera state
- **WHEN** its fields are read
- **THEN** it is enabled and the speed multiplier is 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default speed multiplier of 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-134 fails

### Requirement: HXT-135 Free camera speed from scroll

When the mouse wheel scrolls by a number of lines while a free camera is enabled, the Hearth camera controller module shall multiply the speed multiplier by e to the power of the scroll factor times the lines and keep it at the smallest positive float or more.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/free_camera.rs:311`.

Bridge ops: OP-INPUT; bridge gaps: BG-02 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a free camera with speed multiplier 1
- **WHEN** the wheel scrolls by 10 lines
- **THEN** the multiplier is e to the power 0.4879016

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that adds the scroll to the multiplier
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-135 fails

### Requirement: HXT-136 Free camera movement

While movement keys are held, the Hearth camera controller module shall set the free camera velocity to the normalised input direction times the run speed for a held run key or else the walk speed, times the speed multiplier.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/free_camera.rs:360`, `crates/bevy_camera_controller/src/free_camera.rs:264`.

Bridge ops: OP-INPUT; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default free camera
- **WHEN** W and D are held for one frame
- **THEN** the velocity has length 5 along the forward-right diagonal

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that moves diagonally faster than straight
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-136 fails

### Requirement: HXT-137 Free camera friction

While no movement key is held, the Hearth camera controller module shall decay the free camera velocity toward 0 by exponential smoothing with the friction as decay rate and set it to 0 once its squared length is below 0.000001.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/free_camera.rs:361`.

Bridge ops: OP-INPUT; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a free camera moving at 5 with friction 40
- **WHEN** keys are released and 1 second passes
- **THEN** the velocity is 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps the velocity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-137 fails

### Requirement: HXT-138 Free camera look

While the cursor is grabbed, the Hearth camera controller module shall lower the pitch by the vertical mouse or touch motion times 1/180 times the sensitivity, clamped to plus or minus pi over 2, lower the yaw by the horizontal motion times the same factor, and set the rotation from yaw and pitch.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/free_camera.rs:59`.

Bridge ops: OP-INPUT; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a grabbed free camera with sensitivity 0.2
- **WHEN** the mouse moves 900 pixels up
- **THEN** the pitch is clamped to pi over 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build without the pitch clamp
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-138 fails

### Requirement: HXT-139 Free camera cursor grab

When the grab button is held or the grab toggle key turns grabbing on with the window focused, the Hearth camera controller module shall lock and hide the cursor.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/free_camera.rs:388`.

Bridge ops: OP-INPUT; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a focused window and a free camera
- **WHEN** M is pressed
- **THEN** the cursor is locked and hidden

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that grabs on an unfocused window
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-139 fails

### Requirement: HXT-140 Free camera cursor release

When cursor grabbing of a free camera ends, the Hearth camera controller module shall release and show the cursor.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/free_camera.rs:298`.

Bridge ops: OP-INPUT; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a grabbed cursor
- **WHEN** M is pressed again
- **THEN** the cursor is free and visible

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps the cursor locked
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-140 fails

### Requirement: HXT-141 Free camera axis snap

When an axis view key is pressed, the Hearth camera controller module shall rotate the free camera from its rotation to look along minus Z, plus X or plus Y, or along the opposite axis with the reverse key held, over the angle divided by the rotation speed, and update yaw and pitch from the result.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/free_camera.rs:462`.

Bridge ops: OP-INPUT; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a free camera looking along minus Z
- **WHEN** Numpad 3 is pressed
- **THEN** after pi over 2 divided by the rotation speed seconds the camera looks along plus X

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that snaps instantly
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-141 fails

### Requirement: HXT-142 Pan camera defaults

When a pan camera is created with default values, the Hearth camera controller module shall set it enabled with zoom factor 1, zoom limits 0.1 and 5, zoom speed 0.1, centre zoom target, Equal and Minus for zoom in and out, pan speed 500, W, S, A and D for panning, rotation speed pi with Q and E, and primary-button mouse panning.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_camera.rs:124`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default pan camera
- **WHEN** its fields are read
- **THEN** the zoom limits are 0.1 and 5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default maximum zoom of 10
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-142 fails

### Requirement: HXT-143 Pan camera keyboard motion

While a pan camera is enabled, the Hearth camera controller module shall move it in its local right and up plane by the normalised key direction times the pan speed and the frame time and rotate it about Z by the rotation speed times the frame time for each held rotation key.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_camera.rs:219`.

Bridge ops: OP-INPUT; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default pan camera
- **WHEN** D is held for 0.1 seconds
- **THEN** the camera moves 50 units right

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the frame time
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-143 fails

### Requirement: HXT-144 Pan camera zoom

When zoom keys are held or the wheel scrolls, the Hearth camera controller module shall set the pan camera zoom factor to the old factor minus the zoom amount clamped to the zoom limits, set the uniform scale to that factor, and with the cursor zoom target move the camera toward the cursor by 1 minus the new to old factor ratio times the cursor offset.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_camera.rs:307`, `crates/bevy_camera_controller/src/pan_camera.rs:191`.

Bridge ops: OP-INPUT; bridge gaps: BG-02 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a pan camera at the origin with zoom 1 and cursor zoom target, the cursor at world (10, 0)
- **WHEN** the zoom changes to 0.5
- **THEN** the camera moves to (5, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that zooms around the centre with the cursor target
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-144 fails

### Requirement: HXT-145 Pan camera mouse drag

When the configured mouse button drags on the window of an enabled pan camera with mouse panning on, the Hearth camera controller module shall move the camera to the world point under its screen position offset by the negated drag delta.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_camera.rs:371`.

Bridge ops: OP-INPUT; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled pan camera at scale 1
- **WHEN** the primary button drags 10 pixels right
- **THEN** the camera moves 10 world units left

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that does not negate the delta
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-145 fails

### Requirement: HXT-146 Pan-orbit camera defaults

When a pan-orbit camera is created with default values, the Hearth camera controller module shall use a fixed Y-up orbit constraint without passing the poles, sensitivity 1, all motions enabled, smoothing of 10 milliseconds for pan, 30 for orbit and 60 for zoom, momentum damping 160, friction 0.2, momentum windows of 40 and 60 milliseconds, zoom limits of 0.000001 and 10 to the power 27 per pixel, an input debounce of 80 milliseconds and an anchor depth of -2.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:85`, `crates/bevy_camera_controller/src/pan_orbit_camera/controller/momentum.rs:29`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default pan-orbit camera
- **WHEN** its fields are read
- **THEN** the orbit smoothing is 30 milliseconds and the anchor depth is -2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default orbit smoothing of 10 milliseconds
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-146 fails

### Requirement: HXT-147 Pan-orbit motion start

When an enabled orbit, pan or zoom motion starts with an optional view-space anchor, the Hearth camera controller module shall use a finite anchor longer than the float epsilon as given, else the anchor direction or the view axis at the last anchor depth, record its depth and enter a user-controlled motion of that kind.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:143`, `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:207`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a pan-orbit camera with last anchor depth -2
- **WHEN** start_orbit is called without an anchor
- **THEN** the anchor is (0, 0, -2) and the camera is orbiting

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses the origin as fallback anchor
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-147 fails

### Requirement: HXT-148 Pan-orbit input smoothing

When an input sample enters a pan-orbit input queue, the Hearth camera controller module shall compute its smoothed value as an equal-share average over the samples inside the smoothing window, consuming each older sample by its remaining fraction, so that the sum of smoothed values equals the sum of raw inputs, and keep at most 256 entries.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/controller/smoothing.rs:103`.

Bridge ops: none (host-free); bridge gaps: BG-07 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an empty queue with a smoothing window of 30 milliseconds
- **WHEN** three inputs of 1 arrive within 10 milliseconds and then many inputs of 0 arrive over 100 milliseconds
- **THEN** the smoothed values sum to 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops leftover fractions
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-148 fails

### Requirement: HXT-149 Pan-orbit motion end and momentum

When a pan-orbit motion ends, the Hearth camera controller module shall enter momentum with the average smoothed orbit or pan velocity over the momentum window, none for zoom-only motion, and each frame reduce the speed by the damping over 256 times the speed times 10 plus the friction times 40, times the frame time, ending momentum at a speed of 0.001 or less.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:290`, `crates/bevy_camera_controller/src/pan_orbit_camera/controller/momentum.rs:86`.

Bridge ops: none (host-free); bridge gaps: BG-07 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an orbit motion with a smoothed average velocity of (100, 0) over the last 60 milliseconds
- **WHEN** end_move is called and one frame of 16 milliseconds passes
- **THEN** the speed is 100 minus (625 plus 8) times 0.016, which is 89.872

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build without the friction term
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-149 fails

### Requirement: HXT-150 Pan-orbit motion state queries

The Hearth camera controller module shall report a pan-orbit camera as moving in a user motion or in momentum with velocity, as actively controlled in a user motion other than zoom-only or in momentum younger than the input debounce, and report the momentum duration since the last motion ended.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/controller/motion.rs:41`, `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:195`.

Bridge ops: none (host-free); bridge gaps: BG-07 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera whose motion ended 50 milliseconds ago with momentum and a debounce of 80 milliseconds
- **WHEN** is_actively_controlled is read
- **THEN** it is true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that treats zoom-only as active control
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-150 fails

### Requirement: HXT-151 Pan-orbit pan and zoom

When a pan-orbit camera updates, the Hearth camera controller module shall move it by the pan velocity scaled to view space at the anchor depth and along the anchor direction by the zoom velocity times the world length per pixel at the anchor over the field of view, refusing zoom in at the minimum and zoom out at the maximum length per pixel for a camera without zoom through objects.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:362`, `crates/bevy_camera_controller/src/pan_orbit_camera/controller/zoom.rs:52`.

Bridge ops: OP-FRAME; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a pan-orbit camera at the minimum length per pixel
- **WHEN** a zoom-in input arrives
- **THEN** the camera does not move

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the zoom limits
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-151 fails

### Requirement: HXT-152 Pan-orbit orbit constraint

When a pan-orbit camera with a fixed orbit constraint orbits, the Hearth camera controller module shall yaw about the up axis and pitch about the camera left axis around the anchor by 0.005 radians per input unit, stop the pitch 0.001 radians before either pole for a constraint that does not allow passing the poles, and keep the camera upright.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:540`, `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:639`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a fixed-constraint camera looking 0.0005 radians from straight down
- **WHEN** an orbit input that pitches further down arrives
- **THEN** the pitch does not cross the pole

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that lets the camera flip over the pole
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-152 fails

### Requirement: HXT-153 Pan-orbit free orbit

When a pan-orbit camera with a free orbit constraint orbits, the Hearth camera controller module shall rotate it around the anchor about the axis perpendicular to the input direction by 0.005 radians per input unit.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:597`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a free-constraint camera
- **WHEN** an orbit input of (100, 0) arrives
- **THEN** the camera turns 0.5 radians about the camera up axis

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that applies the fixed constraint pitch limit
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-153 fails

### Requirement: HXT-154 Pan-orbit projection clipping

When a pan-orbit camera updates its projection, the Hearth camera controller module shall set the perspective near plane to the anchor depth times 0.05 clamped to the near clip limits, and for orthographic projections move the camera so that the anchor lies at the scale times 1000000 clamped to 1 to 1000000, with near 0 and far equal to twice that anchor distance.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/controller/projections.rs:46`, `crates/bevy_camera_controller/src/pan_orbit_camera/controller/projections.rs:94`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a perspective pan-orbit camera with anchor depth 10
- **WHEN** the projection updates
- **THEN** the near plane is 0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build with a fixed near plane
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-154 fails

### Requirement: HXT-155 Pan-orbit plugin groups

When the default pan-orbit camera plugins are added, the Hearth camera controller module shall add the minimal controller, dolly zoom and look-to plugins, the anchor indicator and independent skybox plugins for their enabled features, and run the camera update and projection systems in PreUpdate after picking.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/mod.rs:196`, `crates/bevy_camera_controller/src/pan_orbit_camera/controller/mod.rs:19`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with the default plugins and no extension features
- **WHEN** the plugin list is read
- **THEN** it holds the minimal, dolly zoom and look-to plugins

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that omits the look-to plugin
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-155 fails

### Requirement: HXT-156 Dolly zoom transition

When a dolly zoom trigger names a camera and a different target projection, the Hearth camera controller module shall stop its motion, disable its pan, orbit and zoom, and over 300 milliseconds eased by the cubic Bezier (0.65, 0) (0.35, 1) change the field of view while moving the camera to keep the anchor width constant, then set the target projection and restore the enabled motions.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/extensions/dolly_zoom.rs:166`, `crates/bevy_camera_controller/src/pan_orbit_camera/extensions/dolly_zoom.rs:52`.

Bridge ops: OP-INPUT; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a perspective camera with anchor depth 10 and a trigger for an orthographic projection
- **WHEN** 300 milliseconds pass
- **THEN** the camera uses the orthographic projection and its motions are enabled again

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that switches projection at once
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-156 fails

### Requirement: HXT-157 Look-to transition

When a look-to trigger names a camera, the Hearth camera controller module shall stop its motion and over 400 milliseconds eased by the cubic Bezier (0.25, 0) (0.25, 1) turn it about the anchor from its facing and up directions to the target facing and up directions.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/extensions/look_to.rs:166`, `crates/bevy_camera_controller/src/pan_orbit_camera/extensions/look_to.rs:96`.

Bridge ops: OP-INPUT; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera looking along minus Z and a trigger to face plus X
- **WHEN** 400 milliseconds pass
- **THEN** the camera faces plus X

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that turns about the camera position
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-157 fails

### Requirement: HXT-158 Look-to up direction snap

When auto_snap_up_direction builds a look-to trigger, the Hearth camera controller module shall use the up axis of a fixed constraint that differs from the facing direction by more than 0.01 radians from parallel, and otherwise the world axis direction whose look rotation is closest to the current rotation.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/extensions/look_to.rs:52`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a fixed Y-up camera
- **WHEN** auto_snap_up_direction is called with facing plus Y
- **THEN** the up direction is the world axis nearest the current orientation

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses Y up when facing plus Y
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-158 fails

### Requirement: HXT-159 Anchor indicator

While a pan-orbit camera orbits and its anchor indicator is enabled or absent, the Hearth camera controller module shall draw a white circle of 8 pixels radius at the anchor with four short rays pointing left, right, up and down.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/extensions/anchor_indicator.rs:45`.

Bridge ops: OP-GL-LINES; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an orbiting pan-orbit camera without an anchor indicator component
- **WHEN** one frame runs
- **THEN** a white circle and four rays are drawn at the anchor

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws while panning
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-159 fails

### Requirement: HXT-160 Independent skybox camera

When a camera holds an independent skybox without a skybox camera, the Hearth camera controller module shall clear its clear colour, make it HDR and spawn an HDR skybox camera at the camera order minus 1000 that draws only the skybox at brightness 500 by default, follows the camera transform and viewport, uses the fixed or camera field of view, and is despawned with it.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/extensions/independent_skybox.rs:127`, `crates/bevy_camera_controller/src/pan_orbit_camera/extensions/independent_skybox.rs:86`.

Bridge ops: OP-GL-TEX; bridge gaps: BG-06 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera of order 0 with an independent skybox
- **WHEN** one frame runs
- **THEN** a skybox camera of order -1000 exists and follows the camera

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that renders the skybox camera after the main camera
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-160 fails
