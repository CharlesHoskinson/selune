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

- **GIVEN** the debug feature enabled and an error with severity Error and message boom from system load_level
- **WHEN** it reaches the default fallback handler
- **THEN** it is logged at error level with the text Encountered an error in system, the type path of load_level in backquotes, a colon and boom, and no panic occurs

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

When an error handler is called, the Hearth error handler shall receive the kind and the name of the system, run condition, command or observer that produced the error, where the name is the full type path with the debug feature enabled and a fixed placeholder text without it.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/error/handler.rs:84`, `crates/bevy_ecs/src/error/handler.rs:72`, `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:143`, `crates/bevy_utils/src/debug_info.rs:79`.

#### Scenario: Acceptance

- **GIVEN** the debug feature enabled and a failing system named load_level
- **WHEN** its error reaches a handler that records the context
- **THEN** the recorded kind is system and the name is the type path ending in load_level

#### Scenario: Name without the debug feature

- **GIVEN** the debug feature disabled and a failing system named load_level
- **WHEN** its error reaches a handler that records the context
- **THEN** the recorded kind is system and the name is the text Enable the debug feature to see the name in angle brackets

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-134
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-134 fails

### Requirement: HEB-272 Opt-in error stack capture

Where the backtrace feature is enabled, when an error is created, the Hearth error type shall store the stack supplied to new_with_backtrace, or otherwise the host call stack captured at the creation point, through the C host on native and through JavaScript Error.stack via the bridge on wasm-gc.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/error/bevy_error.rs:31`, `crates/bevy_ecs/src/error/bevy_error.rs:106`, `crates/bevy_ecs/src/error/bevy_error.rs:548`.

Ruling: council Q1/EXC-HEB-002 (modify); replaces the exception. Without the backtrace feature no stack is kept and new_with_backtrace discards the supplied stack (bevy_error.rs:114).

#### Scenario: Acceptance

- **GIVEN** the backtrace feature enabled and a function f that creates an error
- **WHEN** f is called and the error is displayed
- **THEN** the printed stack contains a frame for f

#### Scenario: Supplied stack

- **GIVEN** the backtrace feature enabled and a stack S captured in function g
- **WHEN** new_with_backtrace is called with S from function h
- **THEN** the printed stack contains g and not h

#### Scenario: Feature disabled

- **GIVEN** the backtrace feature disabled
- **WHEN** an error is created and displayed
- **THEN** no stack lines are printed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-272
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-272 fails

### Requirement: HEB-273 Filtered error stack printing

Where the backtrace feature is enabled, when an error holding a captured stack is displayed, the Hearth error type shall print the stack after the message and, with BEVY_BACKTRACE set to anything but full, leave out the frames of stack capture and error conversion, stop at the first runner entry or observer invoke frame, and end with the filter note.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/error/bevy_error.rs:208`, `crates/bevy_ecs/src/error/bevy_error.rs:215`, `crates/bevy_ecs/src/error/bevy_error.rs:245`, `crates/bevy_ecs/src/error/bevy_error.rs:593`, `crates/bevy_ecs/src/error/bevy_error.rs:720`.

Ruling: council Q1/EXC-HEB-002 (modify). On wasm-gc, BEVY_BACKTRACE is read from the host settings the bridge exposes in place of the process environment.

#### Scenario: Acceptance

- **GIVEN** the backtrace feature enabled, BEVY_BACKTRACE unset and an error created in i_fail called from a test function
- **WHEN** the error is displayed
- **THEN** the stack starts at i_fail, has no capture or conversion frames, stops before the runner entry frame and ends with the note naming BEVY_BACKTRACE=full (Bevy test filtered_backtrace_test)

#### Scenario: Full mode

- **GIVEN** the same error with BEVY_BACKTRACE set to full
- **WHEN** the error is displayed
- **THEN** every captured frame is printed and the note is absent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-273
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-273 fails

### Requirement: HEB-274 Error panic hook after a printed stack

Where the backtrace feature is enabled, when a panic occurs on a thread right after that thread printed a filtered error stack while panicking, the Hearth error panic hook shall print only the panic message and skip the previously installed hook for that panic.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/error/bevy_error.rs:254`, `crates/bevy_ecs/src/error/bevy_error.rs:604`.

Ruling: council Q1/EXC-HEB-002 (modify).

#### Scenario: Acceptance

- **GIVEN** the backtrace feature enabled, the error panic hook wrapping a hook that counts its calls, and the default error handler for Panic severity
- **WHEN** a Panic-severity error with a captured stack reaches the handler
- **THEN** the filtered stack is printed once, the panic message is printed, and the wrapped hook is called 0 times

#### Scenario: Ordinary panic

- **GIVEN** the same hooks and no error stack printed
- **WHEN** a plain panic occurs
- **THEN** the wrapped hook is called once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-274
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-274 fails

### Requirement: HEB-275 Error location fallback

If the host reports no call stack for an error, then the Hearth error type shall keep the creation source location and the context chain of the error and print them where the stack would be printed.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/error/bevy_error.rs:213`, `crates/bevy_ecs/src/error/bevy_error.rs:556`.

Ruling: council Q1/EXC-HEB-002 (modify): SourceLoc plus the context chain is the fallback when the host reports none. Deviation from Bevy v0.20.1: Bevy prints nothing when no stack was captured (bevy_error.rs:213); Hearth prints the location record instead, by council ruling.

#### Scenario: Acceptance

- **GIVEN** a host that reports no stack and an error created at file a.mbt line 12 with one added context entry
- **WHEN** the error is displayed
- **THEN** the output contains a.mbt:12 and the context entry

#### Scenario: Stack available

- **GIVEN** a host that reports a stack
- **WHEN** the same error is displayed
- **THEN** the stack is printed as in HEB-273

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-275
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-275 fails
