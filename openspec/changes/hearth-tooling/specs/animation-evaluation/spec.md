# Hearth tooling: Animation curves, blending and evaluation

## ADDED Requirements

### Requirement: HXT-034 Vector and colour blending

When animatable scalar, vector or colour inputs are blended, the Hearth animation module shall start from zero and, in input order, add the weight times the value for an additive input and interpolate linearly toward the value by the weight for any other input.

Source: Bevy v0.20.1 `crates/bevy_animation/src/animatable.rs:32`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** inputs 2 with weight 1 and 4 with weight 0.5, both not additive
- **WHEN** they are blended as floats
- **THEN** the result is 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that starts from the first input
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-034 fails

### Requirement: HXT-035 Rotation interpolation and blending

When quaternion or 2D rotation values are interpolated or blended, the Hearth animation module shall use shortest-path spherical interpolation from the identity start, with an additive input applied as the spherical interpolation from identity to the input by its weight multiplied onto the accumulated rotation.

Source: Bevy v0.20.1 `crates/bevy_animation/src/animatable.rs:172`, `crates/bevy_animation/src/animatable.rs:200`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** two 2D rotations of 170 degrees and -170 degrees
- **WHEN** they are interpolated at 0.5
- **THEN** the result is 180 degrees, not 0 degrees

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that interpolates rotation angles linearly
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-035 fails

### Requirement: HXT-036 Boolean blending

When boolean values are blended, the Hearth animation module shall return the value of the input with the largest weight, or false for an empty input list.

Source: Bevy v0.20.1 `crates/bevy_animation/src/animatable.rs:119`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** inputs true with weight 0.2 and false with weight 0.7
- **WHEN** they are blended
- **THEN** the result is false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns the last input
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-036 fails

### Requirement: HXT-037 Transform blending

When transforms are interpolated or blended, the Hearth animation module shall treat translation and scale as vectors and rotation as a quaternion, each with its own blending rule.

Source: Bevy v0.20.1 `crates/bevy_animation/src/animatable.rs:133`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** two transforms with translations 0 and 2 and rotations of 0 and 90 degrees about Y
- **WHEN** they are interpolated at 0.5
- **THEN** the translation is 1 and the rotation is 45 degrees about Y

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that interpolates the transform matrices
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-037 fails

### Requirement: HXT-038 Cubic Bezier from endpoint derivatives

When interpolate_with_cubic_bezier is evaluated, the Hearth animation module shall form control points p1 as p0 plus d0 times the duration over 3 and p2 as p3 minus d3 times the duration over 3 and return the de Casteljau evaluation of the cubic at t.

Source: Bevy v0.20.1 `crates/bevy_animation/src/animatable.rs:232`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** p0 0, p3 1, both derivatives 0 and duration 1
- **WHEN** it is evaluated at t 0.5
- **THEN** the result is 0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that omits the duration factor
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-038 fails

### Requirement: HXT-039 Animated field identity

When an animated field is created from a component type and a field name, the Hearth animation module shall key its curve evaluator by the component type and the field index, reading a tuple struct field name as its decimal index.

Source: Bevy v0.20.1 `crates/bevy_animation/src/animation_curves.rs:250`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a tuple struct B with 3 fields
- **WHEN** fields 0, 1 and 2 are named
- **THEN** three distinct evaluator ids result and two curves on field 1 share one id

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keys evaluators by field name hash only
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-039 fails

### Requirement: HXT-040 Invalid animated field names

If an animated field names a field that its struct component lacks, a tuple index at or past the field count, or a component that is not a struct, then the Hearth animation module shall abort the construction with an error.

Source: Bevy v0.20.1 `crates/bevy_animation/src/animation_curves.rs:255`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a tuple struct with 1 field
- **WHEN** an animated field for index 1 is created
- **THEN** construction aborts with the valid tuple index error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that clamps the index
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-040 fails

### Requirement: HXT-041 Missing animated component

If a target lacks the component of an animated property when the evaluated value is written, then the Hearth animation module shall log a component-not-present warning and continue with the other properties and targets.

Source: Bevy v0.20.1 `crates/bevy_animation/src/animation_curves.rs:235`, `crates/bevy_animation/src/lib.rs:1304`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a translation curve for a target without a transform
- **WHEN** one frame runs
- **THEN** a warning is logged and other targets still animate

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that aborts the frame
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-041 fails

### Requirement: HXT-042 Blend node evaluation

When a blend node is evaluated for a target, the Hearth animation module shall combine the values its children pushed, interpolating each into the running result by its weight divided by the running weight sum, and push the result with the weight of the blend node.

Source: Bevy v0.20.1 `crates/bevy_animation/src/animation_curves.rs:464`, `crates/bevy_animation/src/animation_curves.rs:408`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a blend node of weight 1 over clips giving 0 with weight 1 and 4 with weight 3
- **WHEN** the target is evaluated
- **THEN** the value is 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that averages without weights
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-042 fails

### Requirement: HXT-043 Additive node evaluation

When an additive blend node is evaluated for a target, the Hearth animation module shall add each child value scaled by its weight to the running result and push the result with the weight of the node.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:1199`, `crates/bevy_animation/src/animation_curves.rs:520`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an add node over a clip giving 1 with weight 1 and a clip giving 2 with weight 0.5
- **WHEN** the target is evaluated
- **THEN** the value is 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that interpolates in add nodes
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-043 fails

### Requirement: HXT-044 Clip node sampling

When a clip node with a nonzero active weight is evaluated for a target, the Hearth animation module shall sample each curve of the target clamped at the seek time of the active animation and push the value with a weight equal to the active weight times the node weight.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:1098`, `crates/bevy_animation/src/lib.rs:1268`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a clip node of weight 0.5 played with active weight 0.5 at seek time 2 on a curve of domain 0 to 1
- **WHEN** the target is evaluated
- **THEN** the curve is sampled at 1 with weight 0.25

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the node weight
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-044 fails

### Requirement: HXT-045 Curve adapters

When an animatable curve wraps a curve of property values, the Hearth animation module shall report the curve domain as its domain, sample it clamped, and route its values to the evaluator of its property.

Source: Bevy v0.20.1 `crates/bevy_animation/src/animation_curves.rs:347`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a variable curve over a translation keyframe curve from (0, 0, 1) at 0 to (1, 0, 0) at 1
- **WHEN** it is sampled at 0 and at 1
- **THEN** the values are (0, 0, 1) and (1, 0, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that samples unclamped
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-045 fails

### Requirement: HXT-046 Animatable keyframe curves

When an animatable keyframe curve is sampled, the Hearth animation module shall interpolate between the two neighbouring keyframes with the interpolation of the value type and return the first or last keyframe value outside the keyframe times.

Source: Bevy v0.20.1 `crates/bevy_animation/src/animation_curves.rs:723`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** keyframes 0 at time 0 and 9001 at time 1
- **WHEN** the curve is sampled at 0.5 and at 2
- **THEN** the values are 4500.5 and 9001

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that extrapolates past the last keyframe
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-046 fails

### Requirement: HXT-047 Stepped keyframe curves

When a stepped keyframe curve is sampled between two keyframes, the Hearth animation module shall return the earlier keyframe value until the interpolation parameter reaches 1, for single and wide curves.

Source: Bevy v0.20.1 `crates/bevy_animation/src/gltf_curves.rs:27`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** stepped keyframes 1 at 0 and 2 at 1
- **WHEN** the curve is sampled at 0.99 and at 1
- **THEN** the values are 1 and 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that steps at the midpoint
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-047 fails

### Requirement: HXT-048 Cubic spline keyframe curves

When a cubic keyframe curve is sampled between keyframes, the Hearth animation module shall apply glTF cubic spline interpolation using the value and out-tangent of the earlier keyframe and the in-tangent and value of the later keyframe scaled by the keyframe interval, and return the keyframe value at or outside the keyframe times.

Source: Bevy v0.20.1 `crates/bevy_animation/src/gltf_curves.rs:72`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** two keyframes with values 0 and 1 and zero tangents
- **WHEN** the curve is sampled at the midpoint
- **THEN** the value is 0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that swaps in and out tangents
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-048 fails

### Requirement: HXT-049 Cubic rotation curves normalise

When a cubic rotation curve is sampled, the Hearth animation module shall interpolate the four quaternion components as a vector and normalise the result into a unit quaternion.

Source: Bevy v0.20.1 `crates/bevy_animation/src/gltf_curves.rs:136`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** two keyframes of identity and a 90 degree rotation with zero tangents
- **WHEN** the curve is sampled at the midpoint
- **THEN** the result has length 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns the unnormalised vector
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-049 fails

### Requirement: HXT-050 Wide linear keyframe curves

When a wide linear keyframe curve is sampled between keyframes, the Hearth animation module shall interpolate each element of the keyframe group linearly and infer the group width from the value count divided by the keyframe count.

Source: Bevy v0.20.1 `crates/bevy_animation/src/gltf_curves.rs:173`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** 2 keyframes with 3 weights each
- **WHEN** the curve is sampled at the midpoint
- **THEN** 3 values come back, each the midpoint of its pair

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that interpolates only the first element
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-050 fails

### Requirement: HXT-051 Wide cubic length check

If the value count of a wide cubic keyframe curve is not a multiple of 3 times the keyframe count, then the Hearth animation module shall refuse the construction with a length mismatch error naming the value count and that divisor.

Source: Bevy v0.20.1 `crates/bevy_animation/src/gltf_curves.rs:352`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** 2 keyframe times and 5 values
- **WHEN** a wide cubic curve is built
- **THEN** construction fails with values given 5 and divisor 6

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that truncates the values
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-051 fails

### Requirement: HXT-052 Morph weight curves

When a weights curve is evaluated for a target, the Hearth animation module shall sample every morph target weight at the seek time, blend the weights element by element through the graph and write them to the morph weights of the target.

Source: Bevy v0.20.1 `crates/bevy_animation/src/morph.rs:67`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a weights curve with 2 morph targets sampled as 0.2 and 0.8
- **WHEN** the target is evaluated
- **THEN** its morph weights are 0.2 and 0.8

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that writes only the first weight
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-052 fails

### Requirement: HXT-053 Forward event window

When an unpaused animation advances forward without wrapping, the Hearth animation module shall fire, in ascending time order, the clip events with a time at or after the last seek time and before the new seek time, plus every later event in the frame in which the animation finishes.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:1492`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a clip of duration 1 with events at 0.25, 0.5 and 0.75
- **WHEN** the animation advances from 0 to 0.6
- **THEN** the events at 0.25 and 0.5 fire in that order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that includes the event at the new seek time
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-053 fails

### Requirement: HXT-054 Wrapping and reverse event windows

When an animation wraps past a clip end within a frame, the Hearth animation module shall fire the events from the last seek time to that end and then the events from the opposite end to the new seek time, in playback direction order.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:1515`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a looping clip of duration 1 with events at 0.1 and 0.9
- **WHEN** the animation advances from 0.8 to 0.2
- **THEN** the event at 0.9 fires and then the event at 0.1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that fires only the events after the wrap
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-054 fails

### Requirement: HXT-055 No events after finishing

If an animation finished on an earlier frame, then the Hearth animation module shall fire no further events for it.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:1474`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a non-repeating clip with an event at 0.5 that finished last frame
- **WHEN** another frame runs
- **THEN** no event fires

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that refires the final events every frame
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-055 fails
