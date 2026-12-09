# Hearth ECS buffered messages

## ADDED Requirements

### Requirement: HRT-017 Each reader reads once

When a message reader reads, the Hearth message store shall yield each unread retained message once to that reader.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/message/message_cursor.rs:79`, `crates/bevy_ecs/src/message/message_cursor.rs:145`.

#### Scenario: Acceptance

- **GIVEN** two messages written and one reader
- **WHEN** the reader reads twice
- **THEN** the first read yields both messages and the second read yields none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that does not advance the reader cursor
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-017 fails

### Requirement: HRT-018 Readers are independent

When one message reader reads a message, the Hearth message store shall keep that message readable by every other reader.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/message/messages.rs:22`.

#### Scenario: Acceptance

- **GIVEN** one written message and readers R1 and R2
- **WHEN** R1 reads
- **THEN** R2 then reads the same message

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that consumes the message for every reader
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-018 fails

### Requirement: HRT-019 Double-buffered retention

When the message buffers are updated, the Hearth message store shall discard every message written before the previous update.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/message/messages.rs:71`, `crates/bevy_ecs/src/message/messages.rs:193`.

#### Scenario: Acceptance

- **GIVEN** message M written before one update
- **WHEN** a second update runs
- **THEN** a new reader yields nothing, while after only the first update it yields M

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that clears both buffers on each update
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-019 fails
