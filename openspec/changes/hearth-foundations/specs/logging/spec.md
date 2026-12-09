# Hearth logging (bevy_log)

## ADDED Requirements

### Requirement: HFD-166 Log plugin levels and filters

The Hearth log plugin shall install one global logger at the configured level, INFO by default, apply the filter string with the default filter that lowers wgpu, naga, symphonia and calloop noise, let an environment filter override both on native, and log a warning instead of failing for an already installed logger.

#### Scenario: Acceptance

- **GIVEN** the default log plugin and messages at debug and info levels
- **WHEN** the app starts and logs both
- **THEN** only the info message is written, and a second plugin instance logs one warning

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that writes debug messages at the default level
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-166 fails

Source: Bevy v0.20.1 `crates/bevy_log/src/lib.rs:218`, `crates/bevy_log/src/lib.rs:278`.

Bridge ops: none in ABI v3 for the wasm-gc console sink: console logging is a bridge gap (design.md); native writes to stderr.

### Requirement: HFD-167 Custom and replacement log sinks

The Hearth log plugin shall accept a custom sink factory that adds a sink beside the default output and a formatter factory that replaces the default formatter, each called once with the app at build time.

#### Scenario: Acceptance

- **GIVEN** a log plugin with a custom sink that counts messages
- **WHEN** three info messages are logged
- **THEN** the count is 3 and the default output also shows the three messages

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that replaces the default output with the custom sink
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-167 fails

Source: Bevy v0.20.1 `crates/bevy_log/src/lib.rs:261`, `crates/bevy_log/src/lib.rs:275`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
