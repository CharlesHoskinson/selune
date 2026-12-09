# Hearth material descriptors, layouts, keys and shader layout derivation

## ADDED Requirements

### Requirement: HRN-238 Material properties registry

The Hearth material library shall hold per material its alpha mode, render method, phase type, depth bias, flags and the shaders and draw functions registered under each label, returning none for an unregistered label.

Source: Bevy v0.20.1 `crates/bevy_material/src/lib.rs:53`, `crates/bevy_material/src/lib.rs:102`, `crates/bevy_material/src/lib.rs:110`, `crates/bevy_material/src/lib.rs:114`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** material properties with a fragment shader added under the label main
- **WHEN** get_shader runs for main and for other
- **THEN** it returns the shader for main and none for other

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-238 fails

### Requirement: HRN-239 Alpha, render method and phase defaults

The Hearth material library shall default the alpha mode to Opaque, the opaque renderer method to Forward and the render phase type to Opaque.

Source: Bevy v0.20.1 `crates/bevy_material/src/alpha.rs:9`, `crates/bevy_material/src/opaque.rs:23`, `crates/bevy_material/src/phase.rs:3`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** default material settings
- **WHEN** they are read
- **THEN** alpha is Opaque, the method is Forward and the phase is Opaque

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-239 fails

### Requirement: HRN-240 Pipeline descriptors

The Hearth material library shall describe render, compute and mesh pipelines by layout, immediate size, shader stages with entry points and shader defs, primitive, depth-stencil and multisample state, and return a NoFragmentStateError for fragment access on a descriptor without a fragment stage.

Source: Bevy v0.20.1 `crates/bevy_material/src/descriptor.rs:30`, `crates/bevy_material/src/descriptor.rs:55`, `crates/bevy_material/src/descriptor.rs:58`, `crates/bevy_material/src/descriptor.rs:104`, `crates/bevy_material/src/descriptor.rs:141`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a render pipeline descriptor without a fragment stage
- **WHEN** fragment_mut runs
- **THEN** it returns NoFragmentStateError

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-240 fails

### Requirement: HRN-241 Cached pipeline ids

The Hearth material library shall represent cached render and compute pipeline ids as integers with the reserved INVALID id equal to the maximum value.

Source: Bevy v0.20.1 `crates/bevy_material/src/descriptor.rs:192`, `crates/bevy_material/src/descriptor.rs:196`, `crates/bevy_material/src/descriptor.rs:215`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the INVALID cached render pipeline id
- **WHEN** its id is read
- **THEN** it equals the maximum integer value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-241 fails

### Requirement: HRN-242 Bind group layout entry builders

The Hearth material library shall build bind group layout entries from typed binding builders for uniform and storage buffers, textures of each dimension and sample type, samplers, storage textures and acceleration structures, numbering sequential entries from 0 and applying the default visibility.

Source: Bevy v0.20.1 `crates/bevy_material/src/bind_group_layout_entries.rs:130`, `crates/bevy_material/src/bind_group_layout_entries.rs:157`, `crates/bevy_material/src/bind_group_layout_entries.rs:163`, `crates/bevy_material/src/bind_group_layout_entries.rs:410`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a sequential list of a uniform buffer and a 2D texture with fragment visibility
- **WHEN** the entries are built
- **THEN** binding 0 is the uniform and binding 1 is the 2D texture, both fragment-visible

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-242 fails

### Requirement: HRN-243 Erased pipeline keys

The Hearth material library shall store a material or mesh pipeline key in type-erased form and return the typed key only for a downcast to the stored type.

Source: Bevy v0.20.1 `crates/bevy_material/src/key.rs:9`, `crates/bevy_material/src/key.rs:27`, `crates/bevy_material/src/key.rs:80`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an erased key built from a key of type K
- **WHEN** it is downcast to K and to another type
- **THEN** the K downcast returns the key and the other returns none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-243 fails

### Requirement: HRN-244 Specialization functions

The Hearth material library shall apply the base, prepass and user specialization functions of a material to its pipeline descriptor in that order.

Source: Bevy v0.20.1 `crates/bevy_material/src/specialize.rs:18`, `crates/bevy_material/src/specialize.rs:30`, `crates/bevy_material/src/specialize.rs:42`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a material whose user function adds a shader def
- **WHEN** the pipeline is specialized
- **THEN** the descriptor holds the base changes and the added shader def

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-244 fails

### Requirement: HRN-245 Draw function ids

The Hearth material library shall identify each registered draw function by a DrawFunctionId equal to its registration index.

Source: Bevy v0.20.1 `crates/bevy_material/src/labels.rs:32`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** two draw functions registered in order
- **WHEN** their ids are read
- **THEN** they are 0 and 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-245 fails

### Requirement: HRN-246 Shader type layout derivation

The Hearth shader layout generator shall emit, for each type annotated as a shader type, a std140 uniform and std430 storage encoder that writes each field at its WGSL alignment and size with the struct size rounded up to its alignment.

Source: Bevy v0.20.1 `crates/bevy_encase_derive/src/lib.rs:38`, `crates/bevy_render/src/render_resource/uniform_buffer.rs:39`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a type of one vec3 of f32 and one f32 annotated as a shader type
- **WHEN** its std140 encoding is written
- **THEN** the f32 sits at offset 12 and the encoded size is 16

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-246 fails
