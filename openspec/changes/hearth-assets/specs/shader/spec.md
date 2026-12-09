# Hearth assets: Shader assets and cache

## ADDED Requirements

### Requirement: HAS-130 Shader constructors

When a shader is created from WGSL, WESL or SPIR-V source with a path, the Hearth shader module shall store the source kind, the path, validation turned off and no shader definitions except those given to the WGSL with-definitions constructor, and for WGSL and SPIR-V use the path as asset import path with no imports.

Source: Bevy v0.20.1 `crates/bevy_shader/src/shader.rs:135`, `crates/bevy_shader/src/shader.rs:150`, `crates/bevy_shader/src/shader.rs:162`, `crates/bevy_shader/src/shader.rs:176`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a WGSL source with path shaders/a.wgsl
- **WHEN** a shader is created from it
- **THEN** its import path is the asset path shaders/a.wgsl, its imports and shader definitions are empty and validation is Disabled

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that enables validation by default
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-130 fails

### Requirement: HAS-131 WESL import paths

When a WESL shader is created, the Hearth shader module shall derive its import path from the path without its extension, as a custom path joining the non-empty folders with :: for an embedded:// path and as an asset path prefixed with / otherwise, and collect without duplicates the absolute and package import candidates of its parsed source, skipping relative imports, shortening a package name that contains / to its last segment, and collecting none for a source that does not parse.

Source: Bevy v0.20.1 `crates/bevy_shader/src/shader.rs:176`, `crates/bevy_shader/src/shader.rs:204`, `crates/bevy_shader/src/shader.rs:8`, `crates/bevy_shader/src/shader.rs:31`, `crates/bevy_shader/src/shader.rs:60`, `crates/bevy_shader/src/shader.rs:76`, `crates/bevy_shader/src/shader_cache.rs:11`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a WESL shader at embedded://bevy_pbr/render/lighting.wesl
- **WHEN** it is created
- **THEN** its import path is the custom path bevy_pbr::render::lighting

#### Scenario: Asset path

- **GIVEN** a WESL shader at shaders/root.wesl
- **WHEN** it is created
- **THEN** its import path is the asset path /shaders/root

#### Scenario: Item import candidates

- **GIVEN** a WESL shader at shaders/root.wesl whose source holds import bevy_pbr::render::lighting::brighten;
- **WHEN** it is created
- **THEN** its imports are the custom paths bevy_pbr::render::lighting and bevy_pbr::render::lighting::brighten, in that order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps the extension in the import path
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-131 fails

### Requirement: HAS-132 Shader references

The Hearth shader module shall treat a shader reference as the default shader of the context, a handle to a shader asset, or an asset path, with the default shader as the default value.

Source: Bevy v0.20.1 `crates/bevy_shader/src/shader.rs:357`, `crates/bevy_shader/src/shader.rs:367`, `crates/bevy_shader/src/shader.rs:379`.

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

When a file with the extension spv, wgsl or wesl is loaded, the Hearth shader module shall create a shader of the matching kind, apply the shader definitions from its settings only to a WESL shader and log a warning for definitions given to another kind, add as file dependencies the asset path imports of a WESL shader whose wesl file can be read, fail with an I/O error for a file that cannot be read, and fail with a parse error for a wgsl or wesl file that is not UTF-8.

Source: Bevy v0.20.1 `crates/bevy_shader/src/shader.rs:268`, `crates/bevy_shader/src/shader.rs:287`, `crates/bevy_shader/src/shader.rs:288`, `crates/bevy_shader/src/shader.rs:294`, `crates/bevy_shader/src/shader.rs:307`, `crates/bevy_shader/src/shader.rs:341`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a file a.wgsl with invalid UTF-8 bytes
- **WHEN** it is loaded
- **THEN** the load fails with a parse error

#### Scenario: Shader definitions ignored for WGSL

- **GIVEN** a valid file a.wgsl loaded with settings that hold the definition FOO
- **WHEN** it is loaded
- **THEN** the shader has no shader definitions and a warning is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that replaces invalid bytes
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-133 fails

### Requirement: HAS-134 Shader definition values

The Hearth shader module shall represent a shader definition as a named boolean, signed integer or unsigned integer value, make a bare name a boolean true definition, and render the value as its decimal or true and false text.

Source: Bevy v0.20.1 `crates/bevy_shader/src/shader_cache.rs:115`, `crates/bevy_shader/src/shader_cache.rs:121`, `crates/bevy_shader/src/shader_cache.rs:127`, `crates/bevy_shader/src/shader_cache.rs:135`.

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

When a pipeline requests a shader with a list of definitions, the Hearth shader module shall return the shader not loaded error for a shader that is not set, and otherwise record the pipeline as a user of that shader, compose a WESL shader with its imports and those definitions, turning boolean definitions into condition flags and integer definitions into true flags and constants of the virtual constants module, pass WGSL and SPIR-V source through unchanged, and cache the loaded module per shader and ordered definition list.

Source: Bevy v0.20.1 `crates/bevy_shader/src/shader_cache.rs:178`, `crates/bevy_shader/src/shader_cache.rs:187`, `crates/bevy_shader/src/shader_cache.rs:208`, `crates/bevy_shader/src/shader_cache.rs:212`, `crates/bevy_shader/src/shader_cache.rs:256`, `crates/bevy_shader/src/shader_cache.rs:262`, `crates/bevy_shader/src/shader_cache.rs:280`, `crates/bevy_shader/src/shader_cache.rs:338`, `crates/bevy_shader/src/shader_cache.rs:485`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `import_resolution` (crates/bevy_shader/src/shader_cache.rs:559), `constants_module` (crates/bevy_shader/src/shader_cache.rs:578).

#### Scenario: Acceptance

- **GIVEN** a WESL root shader that imports brighten from a lighting module, calls double from a maths module by its full path and brightens under the BRIGHT condition
- **WHEN** the root shader is requested with the definition BRIGHT true
- **THEN** the composed source contains fn fragment, * 2.0 and + 0.1

#### Scenario: Constants module

- **GIVEN** a WESL shader at shaders/constants_user.wesl with its own definition UInt BATCH_SIZE 4 that reads constants::MATERIAL_BIND_GROUP and constants::BATCH_SIZE
- **WHEN** it is requested with the definition UInt MATERIAL_BIND_GROUP 2
- **THEN** the composed source contains = 2; and = 4;

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaves imports unresolved
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-135 fails

### Requirement: HAS-136 Shader import availability

If a requested shader has an import that is not yet set in the cache, then the Hearth shader module shall return the shader import not yet available error, log one unresolved import warning per shader until the next shader is set, and compile the shader on a later request after the import is set.

Source: Bevy v0.20.1 `crates/bevy_shader/src/shader_cache.rs:192`, `crates/bevy_shader/src/shader_cache.rs:294`, `crates/bevy_shader/src/shader_cache.rs:295`, `crates/bevy_shader/src/shader_cache.rs:39`, `crates/bevy_shader/src/shader_cache.rs:379`, `crates/bevy_shader/src/shader_cache.rs:383`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `import_retry` (crates/bevy_shader/src/shader_cache.rs:632).

#### Scenario: Acceptance

- **GIVEN** a WESL root shader whose lighting and maths imports are not set
- **WHEN** it is requested before and after both imports are set
- **THEN** the first request returns the not yet available error and the second succeeds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that compiles without the import
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-136 fails

### Requirement: HAS-137 Shader cache invalidation

When a shader is set or removed in the shader cache, the Hearth shader module shall clear the cached modules of that shader, of every shader that imports it, including through cyclic imports, and, on set, of a different shader previously registered at the same WESL module path, and return the ids of the pipelines that used them.

Source: Bevy v0.20.1 `crates/bevy_shader/src/shader_cache.rs:356`, `crates/bevy_shader/src/shader_cache.rs:361`, `crates/bevy_shader/src/shader_cache.rs:349`, `crates/bevy_shader/src/shader_cache.rs:378`, `crates/bevy_shader/src/shader_cache.rs:411`, `crates/bevy_shader/src/shader_cache.rs:437`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `import_resolution` (crates/bevy_shader/src/shader_cache.rs:559), `cyclic_import_invalidation` (crates/bevy_shader/src/shader_cache.rs:727).

#### Scenario: Acceptance

- **GIVEN** pipeline 0 that uses a shader importing lighting
- **WHEN** lighting is set again
- **THEN** the returned ids contain 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that invalidates only the changed shader
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-137 fails

### Requirement: HAS-138 Library definition scoping

When a WESL shader is composed, the Hearth shader module shall apply the shader definitions of every shader in its transitive import closure, then the requested definitions, then its own definitions, a later definition of the same name replacing an earlier one, so that a library definition reaches only shaders that import that library.

Source: Bevy v0.20.1 `crates/bevy_shader/src/shader_cache.rs:230`, `crates/bevy_shader/src/shader_cache.rs:240`, `crates/bevy_shader/src/shader_cache.rs:249`, `crates/bevy_shader/src/shader_cache.rs:250`, `crates/bevy_shader/src/shader_cache.rs:485`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `library_def_scoping` (crates/bevy_shader/src/shader_cache.rs:681).

#### Scenario: Acceptance

- **GIVEN** library a with definition UInt BATCH_SIZE 3, library b with UInt BATCH_SIZE 7, a root shader that imports a and a root shader that imports b
- **WHEN** both root shaders are composed
- **THEN** the root of a contains = 3 and not = 7, and the root of b contains = 7 and not = 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that applies every loaded library definition to every shader
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-138 fails

### Requirement: HAS-139 Shader compile error names

If WESL composition fails for a reason other than a missing module, then the Hearth shader module shall return a process shader error whose plain diagnostic message names the failing module by its shader asset path.

Source: Bevy v0.20.1 `crates/bevy_shader/src/shader_cache.rs:304`, `crates/bevy_shader/src/shader_cache.rs:523`.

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
