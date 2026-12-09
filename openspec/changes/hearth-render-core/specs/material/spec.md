# Hearth material descriptors, layouts, keys and shader layout derivation

## ADDED Requirements

### Requirement: HRN-238 Material properties registry

The Hearth material library shall hold per material its alpha mode, render method, phase type, depth bias, flags and the shaders and draw functions registered under each label, returning the first entry registered under a label and none for an unregistered label.

Source: Bevy v0.20.1 `crates/bevy_material/src/lib.rs:53`, `crates/bevy_material/src/lib.rs:102`, `crates/bevy_material/src/lib.rs:110`, `crates/bevy_material/src/lib.rs:114`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** material properties with a fragment shader added under the label main
- **WHEN** get_shader runs for main and for other
- **THEN** it returns the shader for main and none for other

#### Scenario: Edge case

- **GIVEN** material properties with shader A and then shader B added under the same label main
- **WHEN** get_shader runs for main
- **THEN** it returns shader A, the first entry registered under main

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-238 fails

### Requirement: HRN-239 Alpha, render method and phase defaults

The Hearth material library shall default the alpha mode to Opaque, the opaque renderer method to Forward and the render phase type to Opaque.

Source: Bevy v0.20.1 `crates/bevy_material/src/alpha.rs:11`, `crates/bevy_material/src/opaque.rs:24`, `crates/bevy_material/src/phase.rs:4`, `crates/bevy_material/src/lib.rs:52`.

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

The Hearth material library shall build bind group layout entries from typed binding builders for uniform and storage buffers, textures of each dimension and sample type, samplers, storage textures and acceleration structures, numbering sequential entries from 0, applying the default visibility to any entry without its own visibility, and setting a typed buffer's minimum binding size to the type's minimum size.

Source: Bevy v0.20.1 `crates/bevy_material/src/bind_group_layout_entries.rs:147`, `crates/bevy_material/src/bind_group_layout_entries.rs:163`, `crates/bevy_material/src/bind_group_layout_entries.rs:376`, `crates/bevy_material/src/bind_group_layout_entries.rs:410`, `crates/bevy_material/src/bind_group_layout_entries.rs:435`, `crates/bevy_material/src/bind_group_layout_entries.rs:539`, `crates/bevy_material/src/bind_group_layout_entries.rs:543`, `crates/bevy_material/src/bind_group_layout_entries.rs:579`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a sequential list of a uniform buffer and a 2D texture with fragment visibility
- **WHEN** the entries are built
- **THEN** binding 0 is the uniform and binding 1 is the 2D texture, both fragment-visible

#### Scenario: Edge case

- **GIVEN** a sequential list with fragment default visibility whose second entry sets vertex visibility
- **WHEN** the entries are built
- **THEN** binding 0 is fragment-visible and binding 1 is vertex-visible

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-242 fails

### Requirement: HRN-243 Erased pipeline keys

The Hearth material library shall store a mesh pipeline key as its u64 bits with its type id and a material key as a boxed value with its type id and hash, treat two erased keys as equal only when their type ids and values match, return the typed key for a downcast to the stored type and panic for a downcast to any other type.

Source: Bevy v0.20.1 `crates/bevy_material/src/key.rs:16`, `crates/bevy_material/src/key.rs:27`, `crates/bevy_material/src/key.rs:39`, `crates/bevy_material/src/key.rs:94`, `crates/bevy_material/src/key.rs:119`, `crates/bevy_material/src/key.rs:126`.

Known Bevy quirk: downcasting an erased key to a type other than the stored one panics (a programmer-error assertion); kept as Bevy behaviour pending lead confirmation under council ruling Q5-rule, `crates/bevy_material/src/key.rs:27`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an erased key built from a key of type K
- **WHEN** it is downcast to K and to another type
- **THEN** the K downcast returns the key and the downcast to the other type panics

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-243 fails

### Requirement: HRN-244 Specialization functions

When a material mesh pipeline is specialized, the Hearth material library shall build the descriptor with the base specialization function for the main pass or the prepass specialization function for prepass and shadow passes, then apply any user specialization function the material defines to that descriptor, and skip any item whose properties lack the needed base or prepass function.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/material.rs:1167`, `crates/bevy_pbr/src/material.rs:574`, `crates/bevy_pbr/src/prepass/mod.rs:1231`, `crates/bevy_pbr/src/prepass/mod.rs:380`, `crates/bevy_pbr/src/render/light.rs:2617`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a material whose user function adds a shader def
- **WHEN** its main-pass pipeline is specialized
- **THEN** the descriptor holds the base pipeline's settings with the user shader def applied after them

#### Scenario: Edge case

- **GIVEN** a material whose properties have no prepass specialization function
- **WHEN** prepass pipelines are specialized
- **THEN** that material's item is skipped and no prepass pipeline id is recorded for it

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-244 fails

### Requirement: HRN-245 Draw function ids

The Hearth material library shall identify each draw function added to a phase's draw functions by a DrawFunctionId equal to the number of draw functions added before it, and map the draw function's type to that id.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/draw.rs:77`, `crates/bevy_material/src/labels.rs:32`.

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

The Hearth shader layout generator shall implement the encase ShaderType trait for each type annotated as a shader type, so that a uniform buffer writes the value with WGSL uniform (std140-style) layout and a storage buffer with WGSL storage layout, each field at its WGSL alignment and offset.

Source: Bevy v0.20.1 `crates/bevy_encase_derive/src/lib.rs:38`, `crates/bevy_render/src/render_resource/uniform_buffer.rs:130`, `crates/bevy_render/src/render_resource/storage_buffer.rs:132`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a type of one vec3 of f32 and one f32 annotated as a shader type
- **WHEN** its std140 encoding is written
- **THEN** the f32 sits at offset 12 and the encoded size is 16

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-246 fails

### Requirement: HRN-256 Ray tracing feature gate

Where the render device does not report every one of the EXPERIMENTAL_RAY_QUERY, BUFFER_BINDING_ARRAY, TEXTURE_BINDING_ARRAY, SAMPLED_TEXTURE_AND_STORAGE_BUFFER_ARRAY_NON_UNIFORM_INDEXING and PARTIALLY_BOUND_BINDING_ARRAY features, as on WebGL2, the Hearth renderer shall log a warning naming the missing features and register none of the ray tracing scene, lighting or path tracer resources and systems, so that no acceleration structure binding or bind group layout entry is created.

Source: Bevy v0.20.1 `crates/bevy_solari/src/lib.rs:51`, `crates/bevy_solari/src/scene/mod.rs:52`, `crates/bevy_solari/src/realtime/mod.rs:71`, `crates/bevy_solari/src/pathtracer/mod.rs:40`, `crates/bevy_solari/src/scene/binder/mod.rs:80`, `crates/bevy_material/src/bind_group_layout_entries.rs:579`.

Bridge ops: none (host-free); bridge gaps: `native-gpu-host`.

#### Scenario: Acceptance

- **GIVEN** a WebGL2 device, which reports none of the required ray tracing features, and the ray tracing scene plugin added
- **WHEN** the app finishes plugin setup and one update runs
- **THEN** a warning names the missing features and no ray tracing scene bindings resource or acceleration structure binding exists

#### Scenario: Edge case

- **GIVEN** a native device that reports every required feature except PARTIALLY_BOUND_BINDING_ARRAY
- **WHEN** the app finishes plugin setup
- **THEN** the warning names only PARTIALLY_BOUND_BINDING_ARRAY and no ray tracing resources or systems are registered

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-256 fails
