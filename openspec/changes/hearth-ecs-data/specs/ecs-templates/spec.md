# Hearth ECS templates

## ADDED Requirements

### Requirement: HEA-156 Templates build values for an entity

When a template is built for an entity, the Hearth template context shall produce the output value of the template from the world and that entity, or the first error that the template or a nested template returns.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/world_mut.rs:1696` (behaviour); type or entry point `bevy_ecs/src/template.rs:37`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a function template that reads resource R and the target entity, and an option template that wraps a template producing a handle with path handle_path
- **WHEN** both templates are built for entity E
- **THEN** the first output holds the value of R and E, and the second output holds a handle with path handle_path

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that builds the value for the world instead of E
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-156 fails

Bevy tests used as scenario evidence: `option_template`.

### Requirement: HEA-157 Scene entity references

When a scene entity reference is resolved, the Hearth template context shall return the entity recorded for that reference, or spawn, record and return a new empty entity for a reference with no entry.

Source: Bevy v0.20.1 `bevy_ecs/src/template.rs:100` (behaviour); type or entry point `bevy_ecs/src/template.rs:65`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a template context and scene entity references N and M
- **WHEN** N is resolved twice, M is set to entity X and resolved, and N is then set to entity Y
- **THEN** both resolutions of N return one new empty entity, M returns X, and N still returns its first entity after the set

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that spawns a new entity on every resolution
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-157 fails
