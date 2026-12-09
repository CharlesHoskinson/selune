# Hearth error handling

## ADDED Requirements

### Requirement: HEB-130 Severity-driven fallback handling

When an error reaches the default fallback error handler, the Hearth error handler shall ignore it, log it at the matching level or panic according to the severity of the error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/error/handler.rs:117`, `crates/bevy_ecs/src/error/handler.rs:128`.

#### Scenario: Acceptance

- **GIVEN** three errors with severities Ignore, Warning and Panic
- **WHEN** each reaches the default fallback handler
- **THEN** the first is dropped, the second is logged as a warning and the third panics

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-130
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-130 fails

### Requirement: HEB-131 Default error severity

When an ordinary error value is converted into a Hearth error, the Hearth error type shall assign it the Panic severity.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/error/bevy_error.rs:64`, `crates/bevy_ecs/src/error/bevy_error.rs:94`.

#### Scenario: Acceptance

- **GIVEN** an ordinary error value with no severity
- **WHEN** it is converted into a Hearth error
- **THEN** the severity reads Panic

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-131
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-131 fails

### Requirement: HEB-132 Error downcasting

When a Hearth error that wraps a typed error is downcast, the Hearth error type shall return the typed error for its own type and none for any other type.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/error/bevy_error.rs:204`.

#### Scenario: Acceptance

- **GIVEN** a Hearth error wrapping a parse error
- **WHEN** it is downcast to the parse error type and to an I/O error type
- **THEN** the first returns the parse error and the second returns none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-132
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-132 fails

### Requirement: HEB-133 Error context

When context is added to a Hearth error, the Hearth error type shall include each context message together with the original error message in its display text.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/error/bevy_error.rs:458`.

#### Scenario: Acceptance

- **GIVEN** an error with message failed and added context loading level
- **WHEN** the error is displayed
- **THEN** the text contains both loading level and failed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-133
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-133 fails

### Requirement: HEB-134 Error context for handlers

When an error handler is called, the Hearth error handler shall receive the kind and the name of the system, run condition, command or observer that produced the error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/error/handler.rs:10`, `crates/bevy_ecs/src/error/handler.rs:71`.

#### Scenario: Acceptance

- **GIVEN** a failing system named load_level
- **WHEN** its error reaches a handler that records the context
- **THEN** the recorded kind is system and the name is load_level

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-134
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-134 fails
