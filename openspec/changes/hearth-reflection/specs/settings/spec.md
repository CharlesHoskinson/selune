# Hearth settings: persisted user settings groups

## ADDED Requirements

### Requirement: HRF-204 Settings load on plugin build

When the settings plugin is built, the Hearth settings plugin shall load every registered settings group from its settings file and insert the loaded values as resources before any later plugin builds.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:131`, `crates/bevy_settings/src/lib.rs:138`.

Host: native: filesystem read under the preferences directory through a C FFI host extern (no Jenevelle op); wasm-gc: local storage read, bridge gap local_storage_get.

#### Scenario: Acceptance

- **GIVEN** an app type registry with a settings group type CounterSettings registered with settings group and default type data, and a stored settings file whose counter_settings section sets count to 5
- **WHEN** the settings plugin for application name com.example.test is added
- **THEN** the CounterSettings resource exists and its count is 5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-204
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-204 fails

### Requirement: HRF-205 Missing settings file yields defaults

If a settings file named by a registered settings group does not exist in storage, then the Hearth settings plugin shall insert the default value of each settings group of that file and log a warning that names the file.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:131`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registered settings group AudioSettings with file audio and no stored audio file
- **WHEN** the settings plugin is built
- **THEN** the AudioSettings resource holds its default value and one warning names audio.toml

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-205
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-205 fails

### Requirement: HRF-206 Settings group naming and file grouping

The Hearth settings plugin shall store each settings group as a top-level TOML section named by its group name, in the file named by its settings source or, for a group without a source, in the file named settings.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:195`, `crates/bevy_settings/src/lib.rs:223`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** settings groups CounterSettings with no file attribute and AudioSettings with file audio
- **WHEN** the settings registry is built
- **THEN** CounterSettings maps to file settings and section counter_settings, and AudioSettings maps to file audio

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-206
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-206 fails

### Requirement: HRF-207 Settings groups sharing a section merge

When two settings groups declare the same group name, the Hearth settings plugin shall write the fields of both groups into one merged TOML section and load each group from that section.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:850`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** CounterSettings with field count and ExtraCounterSettings with field enabled, both in group counter_settings
- **WHEN** the resources are written to TOML
- **THEN** one counter_settings table holds both count and enabled

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-207
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-207 fails

### Requirement: HRF-208 Enum settings groups use a key

Where a settings group is an enum with a settings key name, the Hearth settings plugin shall store the enum value as a single key-value pair under that key inside the group section.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:228`, `crates/bevy_settings/src/lib.rs:798`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an enum settings group CounterRefreshRateSettings in group counter_settings with key refresh_rate and value Fast
- **WHEN** the settings are saved and then loaded into a fresh world
- **THEN** the counter_settings section holds refresh_rate = Fast and the loaded resource equals Fast

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-208
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-208 fails

### Requirement: HRF-209 Partial settings keep missing fields

When a settings section omits a field of its settings group, the Hearth settings plugin shall keep the current value of that field and apply only the fields present in the section.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:1153`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a settings group with fields a and b whose current values are 1 and 2, and a section that sets only a to 7
- **WHEN** the section is applied
- **THEN** a is 7 and b is still 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-209
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-209 fails

### Requirement: HRF-210 Optional settings fields

When a settings section holds an empty table for an optional field, the Hearth settings plugin shall set that field to none.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:1233`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** OptionalSettings whose value is some 3 and a section where value is an empty table
- **WHEN** the section is applied
- **THEN** value is none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-210
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-210 fails

### Requirement: HRF-211 Settings round trip

When settings resources are saved and the saved TOML is loaded into a world without those resources, the Hearth settings plugin shall recreate resources equal to the saved values.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:895`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** CounterSettings with count 42 and AudioSettings with volume 0.5 in a world
- **WHEN** the settings are saved to TOML and loaded into a new world
- **THEN** the new world holds CounterSettings with count 42 and AudioSettings with volume 0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-211
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-211 fails

### Requirement: HRF-212 Save only changed settings files

When a save-if-changed command runs, the Hearth settings plugin shall write only the settings files that hold a settings resource changed since the last load or save.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:296`, `crates/bevy_settings/src/lib.rs:278`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** two settings files settings and audio, where only a resource of audio changed since load
- **WHEN** a save-if-changed command runs
- **THEN** storage receives a write for audio and none for settings

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-212
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-212 fails

### Requirement: HRF-213 Save always writes every file

When a save-always command runs, the Hearth settings plugin shall write every settings file whether or not its resources changed.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:278`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** two settings files with no changed resource
- **WHEN** a save-always command runs
- **THEN** storage receives a write for both files

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-213
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-213 fails

### Requirement: HRF-214 Deferred save debounce

When a deferred save command with delay D is issued, the Hearth settings plugin shall restart its one-shot save timer with duration D, measured on the unscaled app clock.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:316`, `crates/bevy_settings/src/lib.rs:1201`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a running deferred save timer with 0.6 seconds elapsed of 1 second
- **WHEN** a second deferred save of 1 second is issued
- **THEN** the timer restarts from zero with duration 1 second

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-214
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-214 fails

### Requirement: HRF-215 Deferred save timer fires a save

When the deferred save timer finishes, the Hearth settings plugin shall run one save-if-changed command.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:1201`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a deferred save of 1 second issued while virtual time is paused
- **WHEN** the unscaled app clock advances by more than 1 second across PostUpdate runs
- **THEN** one save-if-changed command runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-215
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-215 fails

### Requirement: HRF-216 Settings group without default is rejected

If a registered type carries settings group type data without default type data, then the Hearth settings plugin shall stop building with an error that names every such type.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:195`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** two types registered with settings group type data and no default type data
- **WHEN** the settings plugin is built
- **THEN** the build stops with one error message naming both types

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-216
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-216 fails

### Requirement: HRF-217 Native settings file location and atomic write

Where the target is MoonBit native, the Hearth settings plugin shall write each settings file to a temporary file named after the file with suffix toml.new under the application directory of the preferences directory and then rename it over the settings file.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:131`.

Host: native only: C FFI host extern for preferences_dir, write and rename; no Jenevelle op.

#### Scenario: Acceptance

- **GIVEN** application name com.example.myapp on Linux with XDG_CONFIG_HOME unset
- **WHEN** the settings file settings is saved
- **THEN** the file ~/.config/com.example.myapp/settings.toml holds the new TOML and no settings.toml.new file remains

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-217
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-217 fails

### Requirement: HRF-218 Browser settings storage key

Where the target is wasm-gc, the Hearth settings plugin shall store each settings file as a TOML string in browser local storage under the key made of the application name, a hyphen and the file name.

Source: Bevy v0.20.1 `crates/bevy_settings/src/store_wasm.rs:15`.

Host: wasm-gc: bridge gap local_storage_get and local_storage_set (no ABI v3 op).

#### Scenario: Acceptance

- **GIVEN** application name com.example.myapp on wasm-gc
- **WHEN** the settings file settings is saved
- **THEN** local storage key com.example.myapp-settings holds the TOML text

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-218
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-218 fails

### Requirement: HRF-219 Malformed settings text

If stored settings text does not parse as a TOML table, then the Hearth settings plugin shall log an error and load the file as missing.

Source: Bevy v0.20.1 `crates/bevy_settings/src/store_wasm.rs:15`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a stored settings value that is not valid TOML
- **WHEN** the settings plugin is built
- **THEN** an error is logged and every group of that file holds its default value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-219
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-219 fails
