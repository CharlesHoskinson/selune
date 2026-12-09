# Hearth assets: Shader assets and cache

## ADDED Requirements

### Requirement: HAS-130 Shader constructors

When a shader is created from WGSL, WESL or SPIR-V source with a path, the Hearth shader module shall store the source kind, the path, the given shader definitions and validation turned off, with the path as import path for WGSL and SPIR-V.

Source: Bevy v0.20.1 `crates/bevy_shader/src/shader.rs:95`, `crates/bevy_shader/src/shader.rs:135`, `crates/bevy_shader/src/shader.rs:162`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a WGSL source with path shaders/a.wgsl
- **WHEN** a shader is created from it
- **THEN** its import path is the asset path shaders/a.wgsl and validation is Disabled

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that enables validation by default
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-130 fails

### Requirement: HAS-131 WESL import paths

When a WESL shader is created, the Hearth shader module shall derive its import path as the module path of the file without its extension, joining the folders of an embedded path with ::, and collect its import statements.

Source: Bevy v0.20.1 `crates/bevy_shader/src/shader.rs:176`, `crates/bevy_shader/src/shader.rs:348`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a WESL shader at embedded://bevy_pbr/render/lighting.wesl
- **WHEN** it is created
- **THEN** its import path is bevy_pbr::render::lighting

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps the extension in the import path
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-131 fails

### Requirement: HAS-132 Shader references

The Hearth shader module shall treat a shader reference as the default shader of the context, a handle to a shader asset, or an asset path, with the default shader as the default value.

Source: Bevy v0.20.1 `crates/bevy_shader/src/shader.rs:357`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default shader reference
- **WHEN** it is read
- **THEN** it is the default shader variant

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that defaults to a path
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-132 fails

### Requirement: HAS-133 Shader loader

When a file with the extension spv, wgsl or wesl is loaded, the Hearth shader module shall create a shader of the matching kind with the shader definitions from its settings and its imports as file dependencies, or fail with a parse error for a text shader that is not UTF-8.

Source: Bevy v0.20.1 `crates/bevy_shader/src/shader.rs:244`, `crates/bevy_shader/src/shader.rs:341`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a file a.wgsl with invalid UTF-8 bytes
- **WHEN** it is loaded
- **THEN** the load fails with a parse error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that replaces invalid bytes
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-133 fails

### Requirement: HAS-134 Shader definition values

The Hearth shader module shall represent a shader definition as a named boolean, signed integer or unsigned integer value, make a bare name a boolean true definition, and render the value as its decimal or true and false text.

Source: Bevy v0.20.1 `crates/bevy_shader/src/shader_cache.rs:115`, `crates/bevy_shader/src/shader_cache.rs:121`, `crates/bevy_shader/src/shader_cache.rs:135`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the definitions FOO, Int BAR -3 and UInt BAZ 7
- **WHEN** their values are rendered
- **THEN** they are true, -3 and 7

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that renders booleans as 1
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-134 fails

### Requirement: HAS-135 Shader cache compilation

When a pipeline requests a shader with a set of definitions, the Hearth shader module shall resolve its imports, compose the module with those definitions, cache the result per definition set and record the pipeline as a user of that shader.

Source: Bevy v0.20.1 `crates/bevy_shader/src/shader_cache.rs:96`, `crates/bevy_shader/src/shader_cache.rs:178`, `crates/bevy_shader/src/shader_cache.rs:559`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `import_resolution` (crates/bevy_shader/src/shader_cache.rs:559), `constants_module` (crates/bevy_shader/src/shader_cache.rs:578).

#### Scenario: Acceptance

- **GIVEN** a fragment shader that imports a lighting module that imports a maths module
- **WHEN** the fragment shader is requested
- **THEN** the composed source contains fn fragment, * 2.0 and + 0.1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaves imports unresolved
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-135 fails

### Requirement: HAS-136 Shader import availability

If a requested shader has an import that is not yet loaded, then the Hearth shader module shall return the shader import not yet available error and compile the shader once the import is set.

Source: Bevy v0.20.1 `crates/bevy_shader/src/shader_cache.rs:534`, `crates/bevy_shader/src/shader_cache.rs:632`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `import_retry` (crates/bevy_shader/src/shader_cache.rs:632).

#### Scenario: Acceptance

- **GIVEN** a shader whose import is not set
- **WHEN** it is requested before and after the import is set
- **THEN** the first request returns the not yet available error and the second succeeds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that compiles without the import
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-136 fails

### Requirement: HAS-137 Shader cache invalidation

When a shader is set or removed in the shader cache, the Hearth shader module shall clear the cached modules of that shader and of every shader that imports it, including through cyclic imports, and return the ids of the pipelines that used them.

Source: Bevy v0.20.1 `crates/bevy_shader/src/shader_cache.rs:378`, `crates/bevy_shader/src/shader_cache.rs:437`, `crates/bevy_shader/src/shader_cache.rs:727`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `cyclic_import_invalidation` (crates/bevy_shader/src/shader_cache.rs:727).

#### Scenario: Acceptance

- **GIVEN** pipeline 0 that uses a shader importing lighting
- **WHEN** lighting is set again
- **THEN** the returned ids contain 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that invalidates only the changed shader
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-137 fails

### Requirement: HAS-138 Library definition scoping

When two shaders import one library with different definitions, the Hearth shader module shall compose the library with the definitions of each importing shader.

Source: Bevy v0.20.1 `crates/bevy_shader/src/shader_cache.rs:456`, `crates/bevy_shader/src/shader_cache.rs:681`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `library_def_scoping` (crates/bevy_shader/src/shader_cache.rs:681).

#### Scenario: Acceptance

- **GIVEN** shaders a with definition value 3 and b with value 7 that import one library
- **WHEN** both are composed
- **THEN** a contains = 3 and not = 7, and b contains = 7 and not = 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that caches the library with the first definitions
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-138 fails

### Requirement: HAS-139 Shader compile error names

If shader composition fails, then the Hearth shader module shall return a process shader error whose message names the failing module by its asset path.

Source: Bevy v0.20.1 `crates/bevy_shader/src/shader_cache.rs:610`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `compile_error_display_names` (crates/bevy_shader/src/shader_cache.rs:610).

#### Scenario: Acceptance

- **GIVEN** a WESL module embedded://bevy_pbr/render/lighting.wesl with a syntax error
- **WHEN** a shader that imports it is requested
- **THEN** the error message contains embedded://bevy_pbr/render/lighting.wesl

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reports an internal module id
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-139 fails
