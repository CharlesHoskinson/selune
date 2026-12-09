# Hearth app and plugins

## ADDED Requirements

### Requirement: HRT-041 Duplicate unique plugin

If a unique plugin is added to an app that already holds a plugin of the same name, then the Hearth app shall reject the addition with a duplicate plugin error.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:529`, `crates/bevy_app/src/plugin.rs:89`.

#### Scenario: Acceptance

- **GIVEN** an app with unique plugin P
- **WHEN** P is added again
- **THEN** the addition fails with a duplicate plugin error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that builds the plugin twice
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-041 fails

### Requirement: HRT-042 Plugin finish and cleanup

When plugin setup completes, the Hearth app shall call finish on every plugin in registration order before it calls cleanup on any plugin.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:261`, `crates/bevy_app/src/app.rs:281`, `crates/bevy_app/src/app.rs:1521`.

#### Scenario: Acceptance

- **GIVEN** plugins P1 and P2 that log finish and cleanup
- **WHEN** the app runs once
- **THEN** the log reads P1 finish, P2 finish, P1 cleanup, P2 cleanup

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that interleaves finish and cleanup per plugin
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-042 fails

### Requirement: HRT-043 No update while building

If an update is requested while a plugin is building, then the Hearth app shall refuse the update.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:158`, `crates/bevy_app/src/app.rs:159`.

#### Scenario: Acceptance

- **GIVEN** a plugin whose build requests an app update
- **WHEN** the plugin is added
- **THEN** the update is refused

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that runs the update during plugin build
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-043 fails

### Requirement: HRT-044 App exit reports the first error

When AppExit messages that include an error exit were written since the last update, the Hearth app shall report the first error exit.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:1401`, `crates/bevy_app/src/app.rs:1406`.

#### Scenario: Acceptance

- **GIVEN** an update that writes AppExit success then AppExit error 3
- **WHEN** the app checks for exit
- **THEN** it reports error 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports the last exit message
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-044 fails

### Requirement: HRT-045 App exit reports success

When AppExit messages that are all success exits were written since the last update, the Hearth app shall report success.

Source: Bevy v0.20.1 `crates/bevy_app/src/app.rs:1406`, `crates/bevy_app/src/app.rs:1417`.

#### Scenario: Acceptance

- **GIVEN** an update that writes two AppExit success messages
- **WHEN** the app checks for exit
- **THEN** it reports success

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports no exit when every message is a success
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-045 fails
