# Hearth tooling: Camera controllers

## ADDED Requirements

### Requirement: HXT-133 Free camera defaults

When a free camera is created with default values, the Hearth camera controller module shall use sensitivity 0.2, W, S, A, D, E and Q for forward, back, left, right, up and down, left Shift to run, the right mouse button and the M key to grab the cursor, walk speed 5, run speed 15, scroll factor 0.04879016, friction 40, Numpad 7, 3 and 1 for the top, right and front axis views with left Control to reverse them, a rotation speed of 60 times pi over 16 radians per second and world-aligned vertical movement.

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

When the mouse wheel scrolls while the single free camera is enabled, the Hearth camera controller module shall multiply its speed multiplier by e to the power of the scroll factor times the vertical scroll in lines and clamp the result between the f32 machine epsilon and the largest finite f32.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/free_camera.rs:311`; `crates/bevy_camera_controller/src/free_camera.rs:313`.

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

While the net movement key input of the single enabled free camera is not zero, the Hearth camera controller module shall set its velocity to the normalised input direction times the run speed with the run key held or else the walk speed, times the speed multiplier, and move it each update by the velocity times the frame time along its right axis, the world up axis (its own up axis with local vertical movement) and its forward axis.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/free_camera.rs:353`; `crates/bevy_camera_controller/src/free_camera.rs:375`.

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

While the net movement key input of the single enabled free camera is zero, including opposing keys held together, the Hearth camera controller module shall decay its velocity toward 0 by exponential smoothing over the frame time with the friction clamped to 0 or more as decay rate and set it to 0 once its squared length is below 0.000001.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/free_camera.rs:361`; `crates/bevy_camera_controller/src/free_camera.rs:362`.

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

When mouse motion arrives while the cursor of the single enabled free camera is grabbed, or a touch moves with or without a grab, the Hearth camera controller module shall lower the pitch by the vertical motion times 1/180 times the sensitivity, clamped to plus or minus pi over 2, lower the yaw by the horizontal motion times the same factor, and set the rotation to the yaw about Y followed by the pitch about X with no roll.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/free_camera.rs:400`; `crates/bevy_camera_controller/src/free_camera.rs:410`.

Bridge ops: OP-INPUT; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a grabbed level free camera with sensitivity 0.2
- **WHEN** the mouse moves 1800 pixels up in one update
- **THEN** the pitch is clamped to pi over 2 instead of 2 radians

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build without the pitch clamp
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-138 fails

### Requirement: HXT-139 Free camera cursor grab

When the grab mouse button of the single enabled free camera is just pressed or just released or its grab toggle key is just pressed and either grab is on afterwards, the Hearth camera controller module shall lock and hide the cursor of every focused window and leave unfocused windows unchanged.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/free_camera.rs:337`; `crates/bevy_camera_controller/src/free_camera.rs:342`; `crates/bevy_camera_controller/src/free_camera.rs:345`; `crates/bevy_camera_controller/src/free_camera.rs:388`.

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

When the grab state of the single free camera changes with neither the button grab nor the toggle grab on, or the free camera is disabled while either grab is on, the Hearth camera controller module shall release and show the cursor of every window.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/free_camera.rs:393`; `crates/bevy_camera_controller/src/free_camera.rs:298`.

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

When an axis view key is just pressed on the single enabled free camera, the Hearth camera controller module shall turn it from its current rotation to look along minus Z for front, plus X for right or plus Y with up plus Z for top, or along plus Z, minus X or minus Y with up minus Z with the reverse key held, the top key winning over right and right over front, over the angle between the rotations divided by the rotation speed, doing nothing for a zero angle, and update yaw and pitch from each sampled rotation.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/free_camera.rs:420`; `crates/bevy_camera_controller/src/free_camera.rs:442`; `crates/bevy_camera_controller/src/free_camera.rs:476`.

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

While the single pan camera is enabled, the Hearth camera controller module shall move it in X and Y by the normalised sum of its right axis times the horizontal key input and its up axis times the vertical key input, times the pan speed and the frame time, and rotate it about Z by the rotation speed times the frame time, positively for the counter-clockwise key and negatively for the clockwise key.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_camera.rs:264`; `crates/bevy_camera_controller/src/pan_camera.rs:273`; `crates/bevy_camera_controller/src/pan_camera.rs:278`.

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

While the single pan camera is enabled, the Hearth camera controller module shall set its zoom factor each update to the old factor minus the zoom speed times the wheel lines plus 1 for a held zoom-out key minus 1 for a held zoom-in key, clamped to the zoom limits, set its uniform scale to that factor, and with the cursor zoom target and the cursor over the window move it by 1 minus the new to old factor ratio times the offset from the camera to the cursor world point.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_camera.rs:302`; `crates/bevy_camera_controller/src/pan_camera.rs:306`; `crates/bevy_camera_controller/src/pan_camera.rs:312`; `crates/bevy_camera_controller/src/pan_camera.rs:206`.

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

When the configured mouse button drags on the window that an enabled pan camera with mouse panning on renders to, the Hearth camera controller module shall move the camera in X and Y to the world point under its own screen position offset by the negated drag delta, keeping its Z.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_camera.rs:389`; `crates/bevy_camera_controller/src/pan_camera.rs:324`.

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

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:85`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:685`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:704`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:725`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/momentum.rs:29`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/smoothing.rs:25`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/zoom.rs:38`.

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

When an orbit, pan or zoom motion starts on a pan-orbit camera with that motion enabled, the Hearth camera controller module shall use a finite view-space anchor of length at least the f32 epsilon as given, else a finite anchor with its Z set to minus the absolute last anchor depth that passes the same length check, else (0, 0, minus the absolute last anchor depth), store the anchor Z as last anchor depth and replace the current motion with a user motion of that kind, a zoom keeping the current zoom inputs.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:143`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:207`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:237`.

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

When an input sample enters a pan-orbit input queue, the Hearth camera controller module shall set its smoothed value to the sample over n, n being one plus the number of queued samples no older than the smoothing window, or 1 for a queue holding no sample older than the window, plus from each such sample the smaller of its remaining fraction and 1 over n, plus the whole remaining fraction of each older sample, leave 1 minus 1 over n of the new sample for later, and keep at most 256 entries.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/controller/smoothing.rs:108`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/smoothing.rs:113`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/smoothing.rs:139`.

Bridge ops: none (host-free); bridge gaps: BG-07 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a new input queue with a smoothing window of 30 milliseconds
- **WHEN** three inputs of 1 arrive within 10 milliseconds and then ten inputs of 0 arrive 10 milliseconds apart
- **THEN** the smoothed values sum to 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops leftover fractions
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-148 fails

### Requirement: HXT-149 Pan-orbit motion end and momentum

When a pan-orbit motion ends, the Hearth camera controller module shall enter momentum with the mean of the smoothed orbit or pan samples younger than the orbit or pan momentum window, zero for an empty window or a non-finite result and none for zoom-only motion, and each update reduce the speed by the damping over 256 times the speed times 10 plus the friction times 40, times the frame time, floored at 0, ending momentum at a speed of 0.001 or less.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:290`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/smoothing.rs:166`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/momentum.rs:43`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/momentum.rs:86`.

Deviation from Bevy v0.20.1 (council ruling Q5-rule, fix): Bevy documents average_smoothed_value as the smoothed average over the window, but its count is raised only inside reduce, so it divides the sum by one less than the number of samples, overstating momentum and turning a single sample into an infinite and then zero velocity; Hearth divides by the sample count, citing `crates/bevy_camera_controller/src/pan_orbit_camera/controller/smoothing.rs:165` and `crates/bevy_camera_controller/src/pan_orbit_camera/controller/smoothing.rs:178`.

Bridge ops: none (host-free); bridge gaps: BG-07 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a pan-orbit camera in orbit momentum with velocity (100, 0) and default momentum settings
- **WHEN** one update of 16 milliseconds runs
- **THEN** the speed is 100 minus (625 plus 8) times 0.016, which is 89.872

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build without the friction term
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-149 fails

### Requirement: HXT-150 Pan-orbit motion state queries

The Hearth camera controller module shall report a pan-orbit camera as moving in a user motion or in momentum with velocity, as actively controlled in a user motion other than zoom-only or in momentum younger than the input debounce, and report the momentum duration since the last motion ended.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/controller/motion.rs:41`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:195`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/motion.rs:100`.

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

While a pan-orbit camera with a perspective projection is in a user motion or in pan momentum, the Hearth camera controller module shall move it in view space by the pan velocity times the view size of one pixel at the anchor depth and, with zoom through objects off, along the anchor direction by the smoothed zoom input times the zoom sensitivity times the length per pixel at the anchor over the field of view, refusing zoom in at or below the minimum and zoom out at or above the maximum length per pixel.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:451`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:473`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:481`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/zoom.rs:52`.

Bridge ops: OP-FRAME; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a perspective pan-orbit camera without zoom through objects at the minimum length per pixel
- **WHEN** a zoom-in input arrives
- **THEN** the camera does not move

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the zoom limits
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-151 fails

### Requirement: HXT-182 Pan-orbit orthographic pan and zoom

While a pan-orbit camera with an orthographic projection is in a user motion or in pan momentum, the Hearth camera controller module shall move it in view space by the pan velocity times minus the scale in X and the scale in Y, multiply the scale by 1 minus 0.0015 times the bounded zoom input, the smoothed zoom input times the zoom sensitivity, and move it in X and Y by the anchor direction times that bounded zoom input times the anchor depth times 0.0015, zoom in being refused at or below the minimum and zoom out at or above the maximum length per pixel.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:446`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:473`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:499`.

Bridge ops: OP-FRAME; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an orthographic pan-orbit camera of scale 1 whose length per pixel at the anchor lies between the zoom limits
- **WHEN** a smoothed zoom input of 100 applies for one update
- **THEN** the scale is 0.85

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that multiplies the orthographic scale by 1 plus 0.0015 times the zoom input
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-182 fails

### Requirement: HXT-183 Pan-orbit zoom through objects

While a pan-orbit camera with a perspective projection and zoom through objects on is in a user motion or in pan momentum, the Hearth camera controller module shall move it along the anchor direction by the unbounded smoothed zoom input times the zoom sensitivity times the length per pixel at the anchor clamped to the zoom limits over the field of view, moving the anchor forward with the camera for a positive zoom input at a length per pixel below the minimum.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:483`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:516`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/zoom.rs:35`.

Bridge ops: OP-FRAME; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a perspective pan-orbit camera with zoom through objects on whose length per pixel at the anchor is below the minimum
- **WHEN** a zoom-in input arrives
- **THEN** the camera moves forward along the anchor direction and its distance to the anchor does not change

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that applies the zoom-in refusal at the minimum even with zoom through objects on
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-183 fails

### Requirement: HXT-152 Pan-orbit orbit constraint

When a pan-orbit camera with a fixed orbit constraint orbits, the Hearth camera controller module shall turn it around the anchor by a yaw about the up axis of minus 0.005 radians per horizontal input unit and a pitch about the camera left axis of 0.005 radians per vertical input unit after the orbit sensitivity, skip angles of 0.00001 radians or less, stop the pitch 0.001 radians before either pole for a constraint that forbids passing the poles, and then roll it upright about the up axis, or its opposite for an upside-down camera.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:540`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:546`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:588`.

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

When a pan-orbit camera with a free orbit constraint orbits, the Hearth camera controller module shall turn it around the anchor by 0.005 radians per unit of orbit input length after the orbit sensitivity about the normalised camera-space axis (minus the vertical input, minus the horizontal input, 0).

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:529`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/component.rs:597`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a free-constraint camera
- **WHEN** an orbit input of (100, 0) arrives
- **THEN** the camera turns 0.5 radians about its own down axis around the anchor

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that applies the fixed constraint pitch limit
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-153 fails

### Requirement: HXT-154 Pan-orbit projection clipping

When the pan-orbit projection systems run, the Hearth camera controller module shall set a perspective near plane to the absolute last anchor depth times the near clip multiplier, 0.05 by default, clamped to the perspective near clip limits, 0.000000001 to infinity by default, and for an orthographic projection move the camera along its view axis so the anchor lies at the scale times the scale-to-near-clip factor, 1000000 by default, clamped to the orthographic near clip limits, 1 to 1000000 by default, shift the anchor depth by the same amount, set near to 0 and set far to the anchor distance before the move times 1 plus the far clip multiplier, 1 by default.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/controller/projections.rs:36`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/projections.rs:53`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/projections.rs:83`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/projections.rs:107`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/projections.rs:129`.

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

When the default pan-orbit camera plugins are added, the Hearth camera controller module shall add the minimal controller, dolly zoom and look-to plugins, the anchor indicator plugin with the extension_anchor_indicator feature and the independent skybox plugin with the extension_independent_skybox feature, and run the camera position, orthographic and perspective systems in that order in PreUpdate after picking.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/mod.rs:198`; `crates/bevy_camera_controller/src/pan_orbit_camera/controller/mod.rs:21`.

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

When a dolly zoom trigger names a pan-orbit camera and a projection that differs from its own in field of view or in kind, the Hearth camera controller module shall stop its motion and momentum, disable pan, orbit and zoom, and over the dolly zoom duration (300 milliseconds by default) eased by the cubic Bezier (0.65, 0) (0.35, 1) blend the field of view, 0.001 for orthographic, while moving the camera along its view axis to keep the half view height at the anchor, then set the target projection with a matching orthographic scale and restore the motions enabled before the first trigger.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/extensions/dolly_zoom.rs:75`; `crates/bevy_camera_controller/src/pan_orbit_camera/extensions/dolly_zoom.rs:130`; `crates/bevy_camera_controller/src/pan_orbit_camera/extensions/dolly_zoom.rs:225`; `crates/bevy_camera_controller/src/pan_orbit_camera/extensions/dolly_zoom.rs:246`.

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

When a look-to trigger names a pan-orbit camera, the Hearth camera controller module shall stop its motion and momentum and over the look-to duration, 400 milliseconds by default, eased by the cubic Bezier (0.25, 0) (0.25, 1) slerp its rotation from its facing and up directions to the target ones, turning about its anchor or, with no active motion, about the point at the last anchor depth on its view axis.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/extensions/look_to.rs:139`; `crates/bevy_camera_controller/src/pan_orbit_camera/extensions/look_to.rs:215`; `crates/bevy_camera_controller/src/pan_orbit_camera/extensions/look_to.rs:229`.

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

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/extensions/look_to.rs:59`; `crates/bevy_camera_controller/src/pan_orbit_camera/extensions/look_to.rs:68`.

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

While a pan-orbit camera is in a user orbit motion and its anchor indicator is enabled or absent, the Hearth camera controller module shall draw, facing the camera, a white circle of 8 screen pixels radius at the anchor shifted toward the camera by that radius, and four white rays starting 1.5 radii from the centre to the left, right, up and down, each 0.6 radii long.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/extensions/anchor_indicator.rs:56`; `crates/bevy_camera_controller/src/pan_orbit_camera/extensions/anchor_indicator.rs:71`; `crates/bevy_camera_controller/src/pan_orbit_camera/extensions/anchor_indicator.rs:77`.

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

When a camera holds an independent skybox whose skybox camera is missing, the Hearth camera controller module shall set its clear colour to none, make it HDR and spawn an HDR skybox camera at its order plus the order offset, -1000 by default, that renders only the skybox at the set brightness, 500 by default, and rotation, then copy its transform, viewport and perspective projection with the fixed or camera field of view on each change, and despawn that camera once the camera loses its independent skybox.

Source: Bevy v0.20.1 `crates/bevy_camera_controller/src/pan_orbit_camera/extensions/independent_skybox.rs:140`; `crates/bevy_camera_controller/src/pan_orbit_camera/extensions/independent_skybox.rs:148`; `crates/bevy_camera_controller/src/pan_orbit_camera/extensions/independent_skybox.rs:211`; `crates/bevy_camera_controller/src/pan_orbit_camera/extensions/independent_skybox.rs:177`.

Bridge ops: OP-GL-TEX; bridge gaps: BG-06 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera of order 0 with an independent skybox
- **WHEN** one frame runs
- **THEN** a skybox camera of order -1000 exists and follows the camera

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that renders the skybox camera after the main camera
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-160 fails
