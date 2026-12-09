# Hearth parallel batching

## ADDED Requirements

### Requirement: HEB-138 Batch size calculation

When a batch size is calculated for a thread count and an item count, the Hearth batching strategy shall return the minimum batch size for a size range whose minimum is not below its maximum, and otherwise panic on a thread count of 0 or return the item count divided by the product of the thread count and the batches per thread, rounded up and clamped to the minimum and maximum batch sizes.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/batching.rs:95`, `crates/bevy_ecs/src/batching.rs:98`, `crates/bevy_ecs/src/batching.rs:104`, `crates/bevy_ecs/src/batching.rs:105`.

Known Bevy quirk: an empty size range, as in a fixed strategy, returns before the documented thread count 0 panic, `crates/bevy_ecs/src/batching.rs:92`.

#### Scenario: Acceptance

- **GIVEN** a strategy with limits 1 to 64 and 1 batch per thread
- **WHEN** the batch size for 100 items on 4 threads is calculated
- **THEN** the result is 25

#### Scenario: Fixed size and zero threads

- **GIVEN** a fixed strategy of size 10 and a default strategy
- **WHEN** a batch size for 100 items on 0 threads is calculated for each
- **THEN** the fixed strategy returns 10 and the default strategy panics because the thread count is 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-138
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-138 fails
