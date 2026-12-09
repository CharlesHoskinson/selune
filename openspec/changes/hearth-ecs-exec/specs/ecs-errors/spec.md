# Hearth error handling

## ADDED Requirements

### Requirement: HEB-130 Severity-driven fallback handling

When an error reaches the default fallback error handler, the Hearth error handler shall drop it for Ignore severity, log it at the trace, debug, info, warn or error level for Trace, Debug, Info, Warning or Error severity, and panic for Panic severity, where with the std feature an error that carries a panic payload resumes that panic.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/error/handler.rs:129`, `crates/bevy_ecs/src/error/handler.rs:155`, `crates/bevy_ecs/src/error/handler.rs:121`.

#### Scenario: Acceptance

- **GIVEN** three errors with severities Ignore, Warning and Panic
- **WHEN** each reaches the default fallback handler
- **THEN** the first is dropped, the second is logged as a warning and the third panics

#### Scenario: Error severity log line

- **GIVEN** an error with severity Error and message boom from system load_level
- **WHEN** it reaches the default fallback handler
- **THEN** it is logged at error level with the text Encountered an error in system, the name load_level in backquotes, a colon and boom, and no panic occurs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-130
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-130 fails

### Requirement: HEB-131 Default error severity

When an ordinary error value is converted into a Hearth error, the Hearth error type shall assign it the Panic severity.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/error/bevy_error.rs:545`, `crates/bevy_ecs/src/error/bevy_error.rs:640`.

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

Source: Bevy v0.20.1 `crates/bevy_ecs/src/error/bevy_error.rs:205`, `crates/bevy_ecs/src/error/bevy_error.rs:828`.

#### Scenario: Acceptance

- **GIVEN** a Hearth error wrapping a parse error
- **WHEN** it is downcast to the parse error type and to an I/O error type
- **THEN** the first returns the parse error and the second returns none

#### Scenario: Downcast after context

- **GIVEN** a Hearth error wrapping a parse error with two context messages added
- **WHEN** it is downcast to the parse error type
- **THEN** the parse error is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-132
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-132 fails

### Requirement: HEB-133 Error context

When context is added to a Hearth error, the Hearth error type shall display one context message as that message, a colon and the original error message, and two or more context messages as the newest one, a Caused by heading, the older ones newest first and then the original error message.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/error/bevy_error.rs:557`, `crates/bevy_ecs/src/error/bevy_error.rs:512`.

#### Scenario: Acceptance

- **GIVEN** an error with message Oh no! and added context Failed
- **WHEN** the error is displayed
- **THEN** the text starts with Failed: Oh no!

#### Scenario: Several contexts

- **GIVEN** the error above with further context Something went wrong
- **WHEN** the error is displayed
- **THEN** the text starts with Something went wrong, a blank line, Caused by:, then indented Failed and indented Oh no!

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-133
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-133 fails

### Requirement: HEB-134 Error context for handlers

When an error handler is called, the Hearth error handler shall receive the kind and the name of the system, run condition, command or observer that produced the error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/error/handler.rs:84`, `crates/bevy_ecs/src/error/handler.rs:72`, `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:143`.

#### Scenario: Acceptance

- **GIVEN** a failing system named load_level
- **WHEN** its error reaches a handler that records the context
- **THEN** the recorded kind is system and the name is load_level

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-134
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-134 fails
