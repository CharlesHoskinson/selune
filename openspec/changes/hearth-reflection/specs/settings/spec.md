# Hearth settings: persisted user settings groups

## ADDED Requirements

### Requirement: HRF-204 Settings load on plugin build

When the settings plugin is built with an app type registry present, the Hearth settings plugin shall load each settings file of the registered settings groups during the build and apply its values to each group resource, starting from the default value for a group with no resource.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:152`, `crates/bevy_settings/src/lib.rs:159`, `crates/bevy_settings/src/lib.rs:164`, `crates/bevy_settings/src/lib.rs:588`, `crates/bevy_settings/src/lib.rs:611`.

Host: native: filesystem read under the preferences directory through a C FFI host extern (no Jenevelle op); wasm-gc: local storage read, bridge gap local_storage_get.

#### Scenario: Acceptance

- **GIVEN** an app type registry with a settings group type CounterSettings registered with settings group and default type data, and a stored settings file whose counter_settings section sets count to 5
- **WHEN** the settings plugin for application name com.example.test is added
- **THEN** the CounterSettings resource exists and its count is 5

#### Scenario: Existing resource is updated in place

- **GIVEN** a world that already holds CounterSettings with count 100 and a stored counter_settings section that sets count to 5
- **WHEN** the settings plugin is built
- **THEN** the existing CounterSettings resource now has count 5

#### Scenario: No type registry

- **GIVEN** a world without an app type registry resource
- **WHEN** the settings plugin is built
- **THEN** no settings file is read, no settings resource is inserted and no settings file registry is inserted

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-204
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-204 fails

### Requirement: HRF-205 Missing settings file yields defaults

If the settings file of a registered settings group is not found in storage, then the Hearth settings plugin shall log a warning naming the file with its toml extension, insert the default value of each group of that file that has no resource, and leave existing resources unchanged.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:556`, `crates/bevy_settings/src/lib.rs:557`, `crates/bevy_settings/src/lib.rs:588`, `crates/bevy_settings/src/lib.rs:611`, `crates/bevy_settings/src/store_fs.rs:133`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registered settings group AudioSettings with file audio, no AudioSettings resource and no stored audio file
- **WHEN** the settings plugin is built
- **THEN** the AudioSettings resource holds its default value with volume 0.0 and one warning reads Filename audio.toml not found

#### Scenario: Existing resource kept

- **GIVEN** a world that already holds AudioSettings with volume 0.5 and no stored audio file
- **WHEN** the settings plugin is built
- **THEN** AudioSettings still has volume 0.5 and the warning names audio.toml

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-205
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-205 fails

### Requirement: HRF-206 Settings group naming and file grouping

The Hearth settings plugin shall place each settings group in the file named by its settings source, or in the file named settings by default, as a top-level TOML section named by its group name, which defaults to the snake case type name.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:527`, `crates/bevy_settings/src/lib.rs:480`, `crates/bevy_ecs/macros/src/lib.rs:740`, `crates/bevy_settings/src/lib.rs:830`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** settings groups CounterSettings with no file attribute and AudioSettings with file audio
- **WHEN** the settings registry is built
- **THEN** the registry holds two files, CounterSettings maps to file settings and section counter_settings, and AudioSettings maps to file audio and section audio_settings

#### Scenario: Group name override

- **GIVEN** ExtraCounterSettings declared with group counter_settings
- **WHEN** its section name is read
- **THEN** the section name is counter_settings rather than extra_counter_settings

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-206
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-206 fails

### Requirement: HRF-207 Settings groups sharing a section merge

When two settings groups declare the same group name and both serialize to tables, the Hearth settings plugin shall merge their keys into one TOML section and load each group from that shared section, ignoring keys that match none of its fields.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:467`, `crates/bevy_settings/src/lib.rs:473`, `crates/bevy_settings/src/lib.rs:596`, `crates/bevy_settings/src/lib.rs:850`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** CounterSettings with count 42, ExtraCounterSettings with enabled true and CounterRefreshRateSettings Fast with key refresh_rate, all in group counter_settings
- **WHEN** the resources are written to TOML
- **THEN** one counter_settings table holds count 42, enabled true and refresh_rate Fast

#### Scenario: Load from shared section

- **GIVEN** a counter_settings section holding count 7 and enabled true
- **WHEN** the section is applied to CounterSettings and ExtraCounterSettings
- **THEN** CounterSettings has count 7 and ExtraCounterSettings has enabled true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-207
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-207 fails

### Requirement: HRF-208 Keyed settings group serialization

Where a settings group has a settings key name, the Hearth settings plugin shall save its serialized value as the single entry under that key inside the group section and load it from that key, or from the whole section for a section lacking that key.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:456`, `crates/bevy_settings/src/lib.rs:601`, `crates/bevy_ecs/macros/src/lib.rs:726`, `crates/bevy_ecs/macros/src/lib.rs:729`, `crates/bevy_settings/src/lib.rs:850`.
Known Bevy quirk: the docs say only enums have a key name, but the derive also gives tuple and unit structs one, and saved files depend on it, `crates/bevy_settings/src/lib.rs:216`, `crates/bevy_ecs/macros/src/lib.rs:726`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an enum settings group CounterRefreshRateSettings in group counter_settings with key refresh_rate and value Fast
- **WHEN** the settings are saved and then loaded into a fresh world
- **THEN** the counter_settings section holds refresh_rate = Fast and the loaded resource equals Fast

#### Scenario: Default key for enums and tuple structs

- **GIVEN** an enum or tuple struct settings group named SingleFieldTupleStruct with no key attribute
- **WHEN** its key name is read
- **THEN** the key name is single_field_tuple_struct, while a struct with named fields has no key name

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-208
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-208 fails

### Requirement: HRF-209 Partial settings keep missing fields

When a settings section is applied to a struct settings group, the Hearth settings plugin shall set each field whose name appears in the section and deserializes, and keep the current value of every other field.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:652`, `crates/bevy_settings/src/lib.rs:653`, `crates/bevy_settings/src/lib.rs:668`, `crates/bevy_settings/src/lib.rs:1153`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** CounterSettings with count 50, ExtraCounterSettings with enabled true and CounterRefreshRateSettings Fast, all in group counter_settings, and a counter_settings section that sets only count to 999
- **WHEN** the section is applied
- **THEN** CounterSettings has count 999, ExtraCounterSettings still has enabled true and CounterRefreshRateSettings is still Fast

#### Scenario: Value of wrong type is ignored

- **GIVEN** CounterSettings with count 50 and a counter_settings section where count is the string abc
- **WHEN** the section is applied
- **THEN** count is still 50 and no error stops the load

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-209
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-209 fails

### Requirement: HRF-210 Optional settings fields

When a settings section holds an empty table for an optional field of a struct settings group, the Hearth settings plugin shall set that field to none, matching the empty table it writes for a saved none value.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:658`, `crates/bevy_settings/src/lib.rs:663`, `crates/bevy_settings/src/lib.rs:408`, `crates/bevy_settings/src/lib.rs:1233`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** OptionalSettings with value none saved to TOML, and a second world holding OptionalSettings with value some 12
- **WHEN** the saved TOML is applied to the second world
- **THEN** the saved section holds value as an empty table and the second world has value none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-210
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-210 fails

### Requirement: HRF-211 Settings round trip

When settings resources are saved to TOML and that TOML is applied to a world, the Hearth settings plugin shall leave each settings resource equal to its saved value, whether the resource was absent or held another value.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:417`, `crates/bevy_settings/src/lib.rs:569`, `crates/bevy_settings/src/lib.rs:895`, `crates/bevy_settings/src/lib.rs:1118`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** CounterSettings with count 123, CounterRefreshRateSettings Fast and MultiFieldTupleStruct holding 2 and a nested struct with a 1 and b 2 in a world
- **WHEN** the settings are saved to TOML and applied to a new empty world
- **THEN** the new world holds CounterSettings with count 123, CounterRefreshRateSettings Fast and MultiFieldTupleStruct with the same values

#### Scenario: Existing resources restored

- **GIVEN** CounterSettings with count 100 saved to TOML and then changed to 999
- **WHEN** the saved TOML is applied to the same world
- **THEN** CounterSettings has count 100

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-211
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-211 fails

### Requirement: HRF-212 Save only changed settings files

When a save-if-changed command runs, the Hearth settings plugin shall write only the settings files holding a resource changed since that file was last loaded or saved, and then mark every settings file as saved at the current tick.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:351`, `crates/bevy_settings/src/lib.rs:369`, `crates/bevy_settings/src/lib.rs:376`, `crates/bevy_settings/src/lib.rs:365`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** two settings files settings and audio, where only a resource of audio changed since load
- **WHEN** a save-if-changed command runs
- **THEN** storage receives a write for audio and none for settings

#### Scenario: Second save writes nothing

- **GIVEN** the state right after the acceptance save, with no resource changed since
- **WHEN** a second save-if-changed command runs
- **THEN** storage receives no write

#### Scenario: Plugin not installed

- **GIVEN** a world without the settings file registry
- **WHEN** a save-if-changed command runs
- **THEN** a warning about the missing settings registry is logged and nothing is written

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-212
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-212 fails

### Requirement: HRF-213 Save always writes every file

When a save-always command runs, the Hearth settings plugin shall write every settings file whether or not its resources changed.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:290`, `crates/bevy_settings/src/lib.rs:308`, `crates/bevy_settings/src/lib.rs:351`.
Known Bevy quirk: the asynchronous save spawns its writes in a task pool scope that waits for them, so it returns only after the writes finish, `crates/bevy_settings/src/store_fs.rs:66`, `crates/bevy_tasks/src/task_pool.rs:317`.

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

When a deferred save command with delay D is issued, the Hearth settings plugin shall set its one-shot save timer to duration D, reset its elapsed time to zero and unpause it, with D defaulting to 1 second.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:320`, `crates/bevy_settings/src/lib.rs:332`, `crates/bevy_settings/src/lib.rs:333`, `crates/bevy_settings/src/lib.rs:334`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a running deferred save timer with 0.6 seconds elapsed of 1 second
- **WHEN** a second deferred save of 1 second is issued
- **THEN** the timer restarts from zero with duration 1 second and is not paused

#### Scenario: Plugin not installed

- **GIVEN** a world without the settings file registry
- **WHEN** a deferred save command is issued
- **THEN** nothing happens and no error is raised

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-214
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-214 fails

### Requirement: HRF-215 Deferred save timer fires a save

When the deferred save timer, ticked in each PostUpdate run by the real-time clock delta, finishes, the Hearth settings plugin shall queue one asynchronous save-if-changed command.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:172`, `crates/bevy_settings/src/lib.rs:729`, `crates/bevy_settings/src/lib.rs:731`, `crates/bevy_settings/src/lib.rs:1201`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an unpaused one-shot save timer of 0.5 seconds while virtual time is paused
- **WHEN** the real-time clock advances by 0.6 seconds and the delayed save system runs
- **THEN** the timer reports just finished and one save-if-changed command is queued

#### Scenario: Fires once

- **GIVEN** a save timer that finished on the previous run
- **WHEN** the delayed save system runs again
- **THEN** no further save command is queued

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-215
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-215 fails

### Requirement: HRF-216 Settings group without default is rejected

If any registered type carries settings group type data without default type data, then the Hearth settings plugin shall abort the build with one error message holding one line per such type that names its type path.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:516`, `crates/bevy_settings/src/lib.rs:519`, `crates/bevy_settings/src/lib.rs:539`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** two types registered with settings group type data and no default type data
- **WHEN** the settings plugin is built
- **THEN** the build stops with one error message of two newline-separated lines, each saying the type requires reflect Default in order to save or load

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-216
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-216 fails

### Requirement: HRF-217 Native settings file location and atomic write

Where the target is MoonBit native and a preferences directory exists, the Hearth settings plugin shall ensure the application directory under it exists, write each settings file to a sibling file with suffix toml.new, and rename that file over the file with suffix toml.

Source: Bevy v0.20.1 `crates/bevy_settings/src/store_fs.rs:19`, `crates/bevy_settings/src/store_fs.rs:40`, `crates/bevy_settings/src/store_fs.rs:46`, `crates/bevy_settings/src/store_fs.rs:53`, `crates/bevy_platform/src/dirs/linux.rs:23`.
Known Bevy quirk: if writing the toml.new file fails, an error is logged and the rename is still attempted, `crates/bevy_settings/src/store_fs.rs:47`.

Host: native only: C FFI host extern for preferences_dir, write and rename; no Jenevelle op.

#### Scenario: Acceptance

- **GIVEN** application name com.example.myapp on Linux with XDG_CONFIG_HOME unset
- **WHEN** the settings file settings is saved
- **THEN** the file ~/.config/com.example.myapp/settings.toml holds the new TOML and no settings.toml.new file remains

#### Scenario: Directory creation fails

- **GIVEN** an application directory that cannot be created
- **WHEN** the settings file settings is saved
- **THEN** a warning is logged and no file is written

#### Scenario: No preferences directory

- **GIVEN** a platform where the preferences directory is unknown
- **WHEN** the settings file settings is saved
- **THEN** a warning about missing user configuration directories is logged and nothing is written

#### Scenario: Temporary file write fails

- **GIVEN** an application directory where writing settings.toml.new fails
- **WHEN** the settings file settings is saved
- **THEN** an error about saving the settings file is logged and a rename of settings.toml.new over settings.toml is still attempted

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-217
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-217 fails

### Requirement: HRF-218 Browser settings storage key

Where the target is wasm-gc, the Hearth settings plugin shall store each settings file as a TOML string in browser local storage under the key made of the application name, a hyphen and the file name.

Source: Bevy v0.20.1 `crates/bevy_settings/src/store_wasm.rs:24`, `crates/bevy_settings/src/store_wasm.rs:36`, `crates/bevy_settings/src/store_wasm.rs:67`.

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

If stored settings text does not parse as a TOML table, then the Hearth settings plugin shall log an error and treat the file as not found, so groups without a resource get defaults and existing resources keep their values.

Source: Bevy v0.20.1 `crates/bevy_settings/src/store_fs.rs:118`, `crates/bevy_settings/src/store_fs.rs:121`, `crates/bevy_settings/src/store_wasm.rs:71`, `crates/bevy_settings/src/store_wasm.rs:74`, `crates/bevy_settings/src/lib.rs:557`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a stored settings value that is not valid TOML and no settings resource in the world
- **WHEN** the settings plugin is built
- **THEN** an error about parsing the settings file is logged and every group of that file holds its default value

#### Scenario: Existing resource kept

- **GIVEN** a stored settings value that is not valid TOML and an existing CounterSettings with count 100
- **WHEN** the settings plugin is built
- **THEN** CounterSettings still has count 100

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-219
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-219 fails

### Requirement: HRF-247 Unserializable settings value

If a settings group value cannot be converted to TOML during a save, then the Hearth settings plugin shall log an error naming the group, leave that group out of the written file and keep running.

Source: Bevy v0.20.1 `crates/bevy_settings/src/lib.rs:456`, `crates/bevy_settings/src/lib.rs:460`, `crates/bevy_settings/src/lib.rs:464`.
Deviation from Bevy v0.20.1: Bevy unwraps the TOML conversion and panics, ending the process, on a value TOML cannot hold such as a u64 above the i64 maximum; Hearth logs and skips the group, citing `crates/bevy_settings/src/lib.rs:460` and `crates/bevy_settings/src/lib.rs:464`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a settings file holding CounterSettings with count 42 and a struct group BigSettings in group big_settings whose u64 field value holds 18446744073709551615
- **WHEN** the settings file is saved
- **THEN** an error naming big_settings is logged, the written TOML holds counter_settings with count 42 and no big_settings section, and the app keeps running

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-247
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-247 fails

### Requirement: HRF-248 Browser settings storage failure

If browser local storage is unavailable or rejects a settings write on wasm-gc, then the Hearth settings plugin shall log an error, write nothing and keep running.

Source: Bevy v0.20.1 `crates/bevy_settings/src/store_wasm.rs:33`, `crates/bevy_settings/src/store_wasm.rs:37`, `crates/bevy_settings/src/store_wasm.rs:53`, `crates/bevy_settings/src/store_wasm.rs:65`.
Deviation from Bevy v0.20.1: Bevy unwraps the window lookup and the local storage set_item result, so a missing window or a full storage panics and ends the app; Hearth logs and continues, citing `crates/bevy_settings/src/store_wasm.rs:33` and `crates/bevy_settings/src/store_wasm.rs:37`.

Host: wasm-gc: bridge gap local_storage_get and local_storage_set (no ABI v3 op).

#### Scenario: Acceptance

- **GIVEN** application name com.example.myapp on wasm-gc with local storage full so that setting an item fails
- **WHEN** the settings file settings is saved
- **THEN** an error about saving the settings file is logged and the app keeps running

#### Scenario: No window

- **GIVEN** a wasm-gc context with no browser window
- **WHEN** the settings file settings is loaded and then saved
- **THEN** the load gives no settings, the save writes nothing, and neither panics

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-248
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-248 fails
