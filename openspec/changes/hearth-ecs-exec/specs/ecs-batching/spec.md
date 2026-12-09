# Hearth parallel batching

## ADDED Requirements

### Requirement: HEB-138 Batch size calculation

When a batch size is calculated for a thread count and an item count, the Hearth batching strategy shall return the fixed batch size of a strategy that has one, and otherwise the item count divided by the thread count times the batches per thread, rounded up and clamped to the minimum and maximum batch sizes.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/batching.rs:94`, `crates/bevy_ecs/src/batching.rs:24`.

#### Scenario: Acceptance

- **GIVEN** a strategy with limits 1 to 64 and 1 batch per thread
- **WHEN** the batch size for 100 items on 4 threads is calculated
- **THEN** the result is 25

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-138
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-138 fails
