# Hearth tooling: Animation curves, blending and evaluation

## ADDED Requirements

### Requirement: HXT-034 Vector and colour blending

When scalar, vector or LinearRgba, Srgba, Laba, Oklaba or Xyza colour inputs are blended, the Hearth animation module shall start from the default value of the type (zero for scalars and vectors, white for LinearRgba and Srgba, (1, 0, 0, 1) for Laba and Oklaba and (0, 0, 0, 1) for Xyza) and, in input order, add the weight times the value for an additive input and otherwise interpolate linearly, unclamped, toward the value by the weight.

Source: Bevy v0.20.1 `crates/bevy_animation/src/animatable.rs:42`; `crates/bevy_animation/src/animatable.rs:67`; `crates/bevy_animation/src/animatable.rs:106`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** inputs 2 with weight 0.5 and 4 with weight 0.5, both not additive
- **WHEN** they are blended as floats
- **THEN** the result is 2.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that starts from the first input
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-034 fails

### Requirement: HXT-035 Rotation interpolation and blending

When quaternion or 2D rotation values are interpolated or blended, the Hearth animation module shall use shortest-path spherical interpolation and, starting from the identity, interpolate the running value toward each non-additive input by its weight and premultiply it by the identity-to-input interpolation by weight for each additive input.

Source: Bevy v0.20.1 `crates/bevy_animation/src/animatable.rs:178`; `crates/bevy_animation/src/animatable.rs:191`; `crates/bevy_animation/src/animatable.rs:219`; `crates/bevy_math/src/rotation2d.rs:463`.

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

When boolean values are blended, the Hearth animation module shall return the value of the input with the largest weight, taking the last of equally weighted inputs, ranking a NaN weight below every number, and returning false for an empty input list.

Source: Bevy v0.20.1 `crates/bevy_animation/src/animatable.rs:127`; `crates/bevy_math/src/float_ord.rs:42`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** inputs false with weight 0.7 and then true with weight 0.2
- **WHEN** they are blended
- **THEN** the result is false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns the last input
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-036 fails

### Requirement: HXT-037 Transform blending

When transforms are interpolated or blended, the Hearth animation module shall apply the vector rule to translation and scale and the quaternion rule to rotation, blending from a zero translation, a zero scale and an identity rotation.

Source: Bevy v0.20.1 `crates/bevy_animation/src/animatable.rs:134`; `crates/bevy_animation/src/animatable.rs:143`; `crates/bevy_animation/src/animatable.rs:148`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** two transforms with translations 0 and 2, rotations of 0 and 90 degrees about Y and scales 1
- **WHEN** they are interpolated at 0.5
- **THEN** the translation is 1, the rotation is 45 degrees about Y and the scale is 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that interpolates the transform matrices
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-037 fails

### Requirement: HXT-038 Cubic Bezier from endpoint derivatives

When interpolate_with_cubic_bezier is evaluated, the Hearth animation module shall form p1 as p0 plus d0 times the duration over 3 and p2 as p3 minus d3 times the duration over 3 by additive blending, and return the de Casteljau evaluation of the cubic at t.

Source: Bevy v0.20.1 `crates/bevy_animation/src/animatable.rs:262`; `crates/bevy_animation/src/animatable.rs:277`; `crates/bevy_animation/src/animatable.rs:294`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** p0 0, p3 1, d0 1, d3 0 and duration 3
- **WHEN** it is evaluated at t 0.5
- **THEN** the result is 0.875

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that omits the duration factor
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-038 fails

### Requirement: HXT-039 Animated field identity

When an animated field is created from a component type and a field name, the Hearth animation module shall key its curve evaluator by the component type and the field index, reading a tuple struct field name as its decimal index.

Source: Bevy v0.20.1 `crates/bevy_animation/src/animation_curves.rs:253`; `crates/bevy_animation/src/animation_curves.rs:257`; `crates/bevy_animation/src/animation_curves.rs:269`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a tuple struct B with 3 fields and a tuple struct C with 2 fields
- **WHEN** fields 0, 1 and 2 of B and field 1 of C are named
- **THEN** three distinct evaluator ids result for B, field 1 of C has an id distinct from field 1 of B, and two curves on field 1 of B share one id

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keys evaluators by field name hash only
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-039 fails

### Requirement: HXT-040 Invalid animated field names

If an animated field names a field its struct component lacks, a tuple field name that is not a decimal index below the field count, or a component that is not a struct or tuple struct, then the Hearth animation module shall abort the construction.

Source: Bevy v0.20.1 `crates/bevy_animation/src/animation_curves.rs:255`; `crates/bevy_animation/src/animation_curves.rs:259`; `crates/bevy_animation/src/animation_curves.rs:261`; `crates/bevy_animation/src/animation_curves.rs:264`.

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

If a target lacks the component of an animated property when evaluated values are written, then the Hearth animation module shall log an animation-application-failed warning, stop writing to that target for the frame, and continue with the other targets.

Source: Bevy v0.20.1 `crates/bevy_animation/src/animation_curves.rs:235`; `crates/bevy_animation/src/lib.rs:850`; `crates/bevy_animation/src/lib.rs:1304`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a translation curve for a target without a transform and a second animated target
- **WHEN** one frame runs
- **THEN** a warning is logged and the second target still animates

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that aborts the frame
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-041 fails

### Requirement: HXT-042 Blend node evaluation

When a blend node is evaluated for a target, the Hearth animation module shall take the first child value as the running result, interpolate each further child value into it by its weight over the running weight sum, and push the result with the blend node weight, pushing nothing for a blend node none of whose children pushed a value.

Source: Bevy v0.20.1 `crates/bevy_animation/src/animation_curves.rs:506`; `crates/bevy_animation/src/animation_curves.rs:541`; `crates/bevy_animation/src/lib.rs:1191`.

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

When an additive node is evaluated for a target, the Hearth animation module shall accumulate each child value as an additive blend input weighted by its child weight, starting from the first child value times its weight, and push the result with the node weight, pushing nothing for an additive node none of whose children pushed a value.

Source: Bevy v0.20.1 `crates/bevy_animation/src/animation_curves.rs:490`; `crates/bevy_animation/src/animation_curves.rs:522`; `crates/bevy_animation/src/lib.rs:1202`; `crates/bevy_animation/src/lib.rs:1209`.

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

When a clip node whose active animation has nonzero weight and is not masked out for the target is evaluated, the Hearth animation module shall sample each target curve clamped at the seek time and push the value with weight active weight times node weight.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:1228`; `crates/bevy_animation/src/lib.rs:1268`; `crates/bevy_animation/src/lib.rs:1290`; `crates/bevy_animation/src/animation_curves.rs:381`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a clip node of weight 0.5 played with active weight 0.5 at seek time 2 in a clip of duration 3, on a curve of domain 0 to 1
- **WHEN** the target is evaluated
- **THEN** the curve is sampled at 1 with weight 0.25

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the node weight
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-044 fails

### Requirement: HXT-045 Curve adapters

When an animatable curve wraps a curve of property values, the Hearth animation module shall report the curve domain as its domain, sample with the time clamped to that domain, and route its values to the evaluator of its property.

Source: Bevy v0.20.1 `crates/bevy_animation/src/animation_curves.rs:357`; `crates/bevy_animation/src/animation_curves.rs:361`; `crates/bevy_animation/src/animation_curves.rs:381`; `crates/bevy_animation/src/animation_curves.rs:394`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an animatable translation curve over a function curve on domain 0 to 1 returning (t, 0, 0)
- **WHEN** it is sampled at 2
- **THEN** the value is (1, 0, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that samples unclamped
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-045 fails

### Requirement: HXT-046 Animatable keyframe curves

When an animatable keyframe curve is sampled with clamping, the Hearth animation module shall interpolate between the two neighbouring keyframes with the interpolation of the value type and return the first or last keyframe value outside the keyframe times.

Source: Bevy v0.20.1 `crates/bevy_animation/src/animation_curves.rs:739`; `crates/bevy_curve/src/cores.rs:406`; `crates/bevy_curve/src/cores.rs:675`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** keyframes 0 at time 0 and 9001 at time 1
- **WHEN** the curve is sampled with clamping at 0.5 and at 2
- **THEN** the values are 4500.5 and 9001

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that extrapolates past the last keyframe
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-046 fails

### Requirement: HXT-047 Stepped keyframe curves

When a stepped keyframe curve is sampled between two keyframes, the Hearth animation module shall return the earlier keyframe value until the interpolation parameter reaches 1, for single and wide curves.

Source: Bevy v0.20.1 `crates/bevy_animation/src/gltf_curves.rs:27`; `crates/bevy_animation/src/gltf_curves.rs:252`.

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

When a single or wide cubic keyframe curve is sampled, the Hearth animation module shall apply glTF cubic Hermite interpolation from the earlier value and out-tangent to the later in-tangent and value, tangents multiplied by the keyframe interval, element by element for a wide curve, and return the keyframe value, the middle third of each wide keyframe, at or outside the keyframe times.

Source: Bevy v0.20.1 `crates/bevy_animation/src/gltf_curves.rs:69`; `crates/bevy_animation/src/gltf_curves.rs:72`; `crates/bevy_animation/src/gltf_curves.rs:383`; `crates/bevy_animation/src/gltf_curves.rs:297`; `crates/bevy_animation/src/gltf_curves.rs:309`; `crates/bevy_animation/src/gltf_curves.rs:390`.

Deviation from Bevy v0.20.1 (council ruling Q5-rule, fix): the wide cubic curve contradicts its own comment and panics: at or outside the keyframe times it takes the slice from the core width to twice the core width, but the core width is the whole keyframe of 3 times the element count, so the slice runs past the keyframe and the process panics instead of returning the middle third the comment names, and between keyframes it passes the later value as the in-tangent and the later in-tangent as the value; Bevy issue 26646 reports both as bugs; Hearth returns the middle third and passes the later in-tangent and value in glTF order, citing `crates/bevy_animation/src/gltf_curves.rs:302`, `crates/bevy_animation/src/gltf_curves.rs:305`, `crates/bevy_curve/src/cores.rs:620` and `crates/bevy_animation/src/gltf_curves.rs:401`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** keyframes at times 0 and 2 with values 0 and 1, an out-tangent of 1 on the first keyframe and all other tangents 0, built as a cubic curve and as a wide cubic curve of width 1
- **WHEN** both curves are sampled at time 1 and at time 0
- **THEN** both values at time 1 are 0.75 and both values at time 0 are 0, with no failure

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

Source: Bevy v0.20.1 `crates/bevy_animation/src/gltf_curves.rs:195`; `crates/bevy_curve/src/cores.rs:592`.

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

If the value count of a wide cubic keyframe curve is not a multiple of 3 times the number of distinct finite keyframe times, then the Hearth animation module shall refuse the construction with a length mismatch error naming the value count and that divisor.

Source: Bevy v0.20.1 `crates/bevy_animation/src/gltf_curves.rs:352`; `crates/bevy_animation/src/gltf_curves.rs:354`.

Deviation from Bevy v0.20.1 (council ruling Q5-rule, fix): the constructor documents the divisor as 3 times the keyframe time count once sorted, filtered to finite times and deduplicated, but computes it from the raw time count before that step; Hearth counts the distinct finite times, as the documentation and the core it builds do, citing `crates/bevy_animation/src/gltf_curves.rs:343`, `crates/bevy_animation/src/gltf_curves.rs:352` and `crates/bevy_curve/src/cores.rs:584`.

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

When a weights curve is evaluated for a target, the Hearth animation module shall sample every morph target weight clamped at the seek time, blend the weights element by element through the graph and write them to the morph weights of the target up to the shorter list.

Source: Bevy v0.20.1 `crates/bevy_animation/src/morph.rs:107`; `crates/bevy_animation/src/morph.rs:161`; `crates/bevy_animation/src/morph.rs:212`.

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

When an unpaused animation advances forward without wrapping, the Hearth animation module shall fire in ascending time order the clip events at or after the last seek time and before the new seek time, plus every later event in the frame in which it finishes.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:1493`; `crates/bevy_animation/src/lib.rs:1498`; `crates/bevy_animation/src/lib.rs:1495`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a clip of duration 1 with events at 0.25, 0.5 and 0.75
- **WHEN** the animation advances from 0.25 to 0.75
- **THEN** the events at 0.25 and 0.5 fire in that order and the event at 0.75 does not

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that includes the event at the new seek time
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-053 fails

### Requirement: HXT-054 Wrapping and reverse event windows

When an unpaused animation wraps past a clip end within a frame, the Hearth animation module shall fire the events from the last seek time to that end and then the events from the opposite end to the new seek time, in playback direction order.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:1516`; `crates/bevy_animation/src/lib.rs:1526`; `crates/bevy_animation/src/lib.rs:1595`; `crates/bevy_animation/src/lib.rs:1598`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a looping clip of duration 1 with events at 0.1 and 0.9
- **WHEN** the animation advances from 0.8 to 0.2
- **THEN** the event at 0.9 fires and then the event at 0.1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that fires only the events after the wrap
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-054 fails

### Requirement: HXT-173 Reverse event window

When an unpaused animation plays in reverse without wrapping, the Hearth animation module shall fire in descending time order the clip events after the new seek time and at or before the last seek time, plus every earlier event in the frame in which it finishes.

Source: Bevy v0.20.1 `crates/bevy_animation/src/lib.rs:1504`; `crates/bevy_animation/src/lib.rs:1509`; `crates/bevy_animation/src/lib.rs:1548`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a clip of duration 1 with events at 0.25, 0.5 and 0.75 played at speed -1
- **WHEN** the animation moves from 0.75 to 0.25
- **THEN** the events at 0.75 and 0.5 fire in that order and the event at 0.25 does not

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that fires reverse events in ascending order
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-173 fails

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
