# Hearth ECS templates

## ADDED Requirements

### Requirement: HEA-156 Templates build values for an entity

When a template is built for an entity, the Hearth template context shall produce the output value of the template from the world and that entity.

Source: Bevy v0.20.1 `bevy_ecs/src/template.rs:37` (behaviour); type or entry point `bevy_ecs/src/template.rs:65`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a function template that reads resource R and the target entity
- **WHEN** the template is built for entity E
- **THEN** the output holds the value of R and E

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that builds the value for the world instead of E
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-156 fails

Bevy tests used as scenario evidence: `option_template`.

### Requirement: HEA-157 Scene entity references

When a scene entity reference is resolved, the Hearth template context shall return the entity recorded for that reference, spawning a new empty entity on the first resolution.

Source: Bevy v0.20.1 `bevy_ecs/src/template.rs:54` (behaviour); type or entry point `bevy_ecs/src/template.rs:95`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a template context and a scene entity reference N
- **WHEN** N is resolved twice and a second reference M once
- **THEN** both resolutions of N return one entity and M returns a different entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that spawns a new entity on every resolution
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-157 fails
