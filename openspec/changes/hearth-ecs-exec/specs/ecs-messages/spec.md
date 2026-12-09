# Hearth messages

## ADDED Requirements

### Requirement: HEB-104 Message identifiers

When a message is written, the Hearth message store shall return a message identifier one greater than the identifier of the previous message of that type.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/message/messages.rs:131`, `crates/bevy_ecs/src/message/messages.rs:144`, `crates/bevy_ecs/src/message/messages.rs:376`.

#### Scenario: Acceptance

- **GIVEN** a message store whose last written message has identifier 4
- **WHEN** two messages are written in one batch
- **THEN** they get identifiers 5 and 6

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-104
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-104 fails

### Requirement: HEB-105 Message mutation in place

When a message mutator reads a message, the Hearth message store shall let the system change that message in place so that readers that have not read it yet see the change.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/message/message_mutator.rs:68`, `crates/bevy_ecs/src/message/mut_iterators.rs:72`.

#### Scenario: Acceptance

- **GIVEN** a message M(1) unread by reader R and a mutator system that sets it to M(2)
- **WHEN** the mutator runs and then R reads
- **THEN** R reads M(2)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-105
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-105 fails

### Requirement: HEB-106 Missed messages

If a reader falls behind so that messages it has not read are discarded, then the Hearth message store shall report the number of missed messages and resume from the oldest retained message.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/message/message_cursor.rs:132`, `crates/bevy_ecs/src/message/iterators.rs:57`.

#### Scenario: Acceptance

- **GIVEN** a reader that has read nothing while two updates discard three messages
- **WHEN** the reader reads
- **THEN** missed_messages reports 3 and the reader yields only retained messages

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-106
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-106 fails

### Requirement: HEB-107 Drain messages

When messages are drained, the Hearth message store shall return every retained message in write order and leave the store empty.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/message/messages.rs:247`, `crates/bevy_ecs/src/message/messages.rs:251`.

#### Scenario: Acceptance

- **GIVEN** a store holding M1 in the previous buffer and M2 in the current buffer
- **WHEN** the store is drained
- **THEN** the drain yields M1 then M2 and the store is empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-107
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-107 fails

### Requirement: HEB-108 Clear messages

When a reader is cleared, the Hearth message store shall mark every retained message as read for that reader.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/message/message_cursor.rs:144`, `crates/bevy_ecs/src/message/message_reader.rs:129`.

#### Scenario: Acceptance

- **GIVEN** a reader with three unread messages
- **WHEN** the reader is cleared
- **THEN** the reader then yields no message and its length is 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-108
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-108 fails

### Requirement: HEB-109 Unread message count

The Hearth message reader shall report as its length the number of retained messages it has not read.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/message/message_cursor.rs:120`, `crates/bevy_ecs/src/message/message_reader.rs:94`.

#### Scenario: Acceptance

- **GIVEN** a reader that read one of three retained messages
- **WHEN** its length and emptiness are read
- **THEN** the length is 2 and is_empty is false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-109
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-109 fails

### Requirement: HEB-110 Parallel message reading

Where the multi_threaded feature is enabled, when a reader reads in parallel, the Hearth message store shall call the given function exactly once for each unread message, in no guaranteed order, and then mark those messages read.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/message/iterators.rs:221`, `crates/bevy_ecs/src/message/iterators.rs:246`, `crates/bevy_ecs/src/message/message_cursor.rs:105`.

#### Scenario: Acceptance

- **GIVEN** a reader with 100 unread messages holding the values 0 to 99
- **WHEN** par_read calls a function that adds each value to a shared counter
- **THEN** the counter is 4950 and the reader then has length 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-110
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-110 fails

### Requirement: HEB-111 Message registry update

When the message update system runs, the Hearth message store shall swap the buffers of each registered message type whose store changed since the previous run of that system or whose buffers that previous run swapped because the store had changed.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/message/message_registry.rs:73`, `crates/bevy_ecs/src/message/message_registry.rs:80`, `crates/bevy_ecs/src/message/update.rs:29`.

#### Scenario: Acceptance

- **GIVEN** two registered message types each holding one message in the current buffer
- **WHEN** the message update system runs twice
- **THEN** both stores are empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-111
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-111 fails

### Requirement: HEB-112 Message update waits for fixed main

While the message update signal system has run at least once and has not run again since the previous message update, the Hearth message store shall not swap the message buffers.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/message/update.rs:53`, `crates/bevy_ecs/src/message/update.rs:36`, `crates/bevy_ecs/src/message/update.rs:22`.

#### Scenario: Acceptance

- **GIVEN** a message registry whose signal system ran before the previous message update and has not run since
- **WHEN** the message update condition is evaluated
- **THEN** it returns false and messages written in the frame stay readable

#### Scenario: Never signalled

- **GIVEN** a world without a message registry, or with a registry whose signal system never ran
- **WHEN** the message update condition is evaluated
- **THEN** it returns true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-112
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-112 fails

### Requirement: HEB-113 Message type deregistration

When a message type is deregistered, the Hearth message store shall remove the store of that type and stop updating it.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/message/message_registry.rs:87`.

#### Scenario: Acceptance

- **GIVEN** a registered message type M
- **WHEN** M is deregistered and the world updates
- **THEN** no store for M exists

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-113
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-113 fails

### Requirement: HEB-114 Current-update messages

When the messages of the current update are listed, the Hearth message store shall yield only the messages written since the last buffer swap.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/message/messages.rs:265`, `crates/bevy_ecs/src/message/messages.rs:270`.

#### Scenario: Acceptance

- **GIVEN** message M1 written before a swap and M2 after it
- **WHEN** the current-update messages are listed
- **THEN** only M2 is yielded, and get_message of the id of M2 returns M2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-114
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-114 fails

### Requirement: HEB-115 Populated message reader

If a populated message reader has no unread message, then the Hearth scheduler shall skip the system without reporting an error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/message/message_reader.rs:183`, `crates/bevy_ecs/src/system/system.rs:400`, `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:138`.

#### Scenario: Acceptance

- **GIVEN** a system with a populated message reader and no message written
- **WHEN** the schedule runs, one message is written and the schedule runs again
- **THEN** the system body does not run on the first run, no error reaches the error handler, and the body runs on the second run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-115
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-115 fails
