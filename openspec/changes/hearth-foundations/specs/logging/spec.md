# Hearth logging (bevy_log)

## ADDED Requirements

### Requirement: HFD-166 Log plugin levels and filters

The Hearth log plugin shall build its filter from the configured level, INFO by default, then the filter string, by default wgpu=error, naga=warn, symphonia demuxers at warn, calloop::loop_logic=error and calloop::sources=debug, dropping malformed directives of either, on native add each directive of a well-formed RUST_LOG value on top and fall back to the defaults with a stderr message for a malformed one, install one global logger, and log an error without failing for an already installed logger or subscriber.

#### Scenario: Acceptance

- **GIVEN** the default log plugin and messages at debug and info levels
- **WHEN** the app starts and logs both, and a second log plugin instance is built
- **THEN** only the info message is written, and the second instance logs one error and does not fail

#### Scenario: Environment override

- **GIVEN** RUST_LOG set to wgpu=info on native
- **WHEN** the default log plugin starts and an info message with target wgpu is logged
- **THEN** the wgpu info message is written

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that writes debug messages at the default level
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-166 fails

Source: Bevy v0.20.1 `crates/bevy_log/src/lib.rs:218`, `crates/bevy_log/src/lib.rs:278`, `crates/bevy_log/src/lib.rs:292`, `crates/bevy_log/src/lib.rs:306`, `crates/bevy_log/src/lib.rs:401`, `crates/bevy_log/src/lib.rs:410`, `crates/bevy_log/src/lib.rs:422`.

Bridge ops: none in ABI v3 for the wasm-gc console sink: console logging is a bridge gap (design.md); native writes to stderr.

### Requirement: HFD-167 Custom and replacement log sinks

The Hearth log plugin shall call a custom sink factory once at build time with the app and add any returned sink beside the default output, and on native call a formatter factory likewise and use the returned formatter, or the default stderr formatter for a factory that returns none, never calling it on wasm-gc as Bevy does on wasm32.

#### Scenario: Acceptance

- **GIVEN** a log plugin on native with a custom sink that counts messages
- **WHEN** three info messages are logged
- **THEN** the count is 3 and the default output also shows the three messages

#### Scenario: Formatter replacement

- **GIVEN** a log plugin on native with a formatter factory that omits timestamps
- **WHEN** one info message is logged
- **THEN** the factory was called once and the stderr line has no timestamp

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that replaces the default output with the custom sink
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-167 fails

Source: Bevy v0.20.1 `crates/bevy_log/src/lib.rs:236`, `crates/bevy_log/src/lib.rs:249`, `crates/bevy_log/src/lib.rs:261`, `crates/bevy_log/src/lib.rs:275`, `crates/bevy_log/src/lib.rs:323`, `crates/bevy_log/src/lib.rs:363`.

Bridge ops: none for the custom sink (host-free); the default formatter is native-only (stderr) and wasm-gc output goes through the console sink, a bridge gap in ABI v3 (design.md).
