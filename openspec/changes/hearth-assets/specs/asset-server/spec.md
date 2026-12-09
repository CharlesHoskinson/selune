# Hearth assets: Asset server

## ADDED Requirements

### Requirement: HAS-057 Asset plugin defaults

When the asset plugin is created with default values, the Hearth asset module shall use the asset folder assets, the processed folder imported_assets/Default, the unprocessed mode, the meta check Always and the unapproved path mode Forbid, and watch for changes only where the watch feature is on.

Source: Bevy v0.20.1 `crates/bevy_asset/src/lib.rs:235`, `crates/bevy_asset/src/lib.rs:277`, `crates/bevy_asset/src/lib.rs:332`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default asset plugin
- **WHEN** its fields are read
- **THEN** they equal assets, imported_assets/Default, Unprocessed, Always, Forbid and the watch feature flag

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that defaults the unapproved path mode to Deny
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-057 fails

### Requirement: HAS-058 Asset server construction

When the asset plugin builds, the Hearth asset module shall insert an asset server in the plugin mode over the built sources, an embedded registry, and the loaded folder, loaded untyped and unit asset types, plus an asset processor that shares the server loaders and starts in Startup for processed mode with the processor enabled.

Source: Bevy v0.20.1 `crates/bevy_asset/src/lib.rs:352`, `crates/bevy_asset/src/server/mod.rs:66`, `crates/bevy_asset/src/server/mod.rs:97`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with the asset plugin in processed mode with the processor enabled
- **WHEN** the app is built and started
- **THEN** the server mode is Processed and an asset processor resource exists and starts in Startup

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaves the processor out
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-058 fails

### Requirement: HAS-059 Meta check settings

Where the meta check setting is Never or is a path set that excludes the requested path, the Hearth asset server shall load the asset with the default loader settings without reading its meta file.

Source: Bevy v0.20.1 `crates/bevy_asset/src/lib.rs:321`, `crates/bevy_asset/src/server/mod.rs:115`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a source with a.txt and an a.txt.meta that selects other settings, and meta check Never
- **WHEN** a.txt is loaded
- **THEN** the asset is loaded with default settings and the meta file is never read

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that always reads meta files
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-059 fails

### Requirement: HAS-060 Unapproved path loading

If a load requests an unapproved path while the unapproved path mode is Forbid, or Deny without the override, then the Hearth asset server shall start no load and return the default handle, or an unapproved path error for an asynchronous untyped load.

Source: Bevy v0.20.1 `crates/bevy_asset/src/lib.rs:277`, `crates/bevy_asset/src/lib.rs:2210`, `crates/bevy_asset/src/lib.rs:2324`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `unapproved_path_forbid_does_not_load_even_with_override` (crates/bevy_asset/src/lib.rs:2210), `unapproved_path_deny_does_not_load` (crates/bevy_asset/src/lib.rs:2224), `unapproved_path_deny_loads_with_override` (crates/bevy_asset/src/lib.rs:2235), `unapproved_path_allow_loads` (crates/bevy_asset/src/lib.rs:2312), `unapproved_path_deny_async_untyped_loads` (crates/bevy_asset/src/lib.rs:2324).

#### Scenario: Acceptance

- **GIVEN** a server in Deny mode and the path ../a.cool.ron
- **WHEN** it is loaded without and then with the override, and in Forbid mode with the override
- **THEN** only the Deny load with the override starts, the others return the default handle

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that lets the override bypass Forbid
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-060 fails

### Requirement: HAS-061 Loader registration and resolution

When a loader is looked up for a load, the Hearth asset server shall select by the requested asset type and the path extension where both are known, by the full extension and then by each shorter secondary extension where only the path is known, and among equal matches by the most recently registered loader.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:244`, `crates/bevy_asset/src/server/loaders.rs:558`, `crates/bevy_asset/src/server/loaders.rs:723`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `basic` (crates/bevy_asset/src/server/loaders.rs:372), `type_resolution` (crates/bevy_asset/src/server/loaders.rs:400), `type_resolution_shadow` (crates/bevy_asset/src/server/loaders.rs:442), `extension_resolution` (crates/bevy_asset/src/server/loaders.rs:468), `path_resolution` (crates/bevy_asset/src/server/loaders.rs:510), `total_resolution` (crates/bevy_asset/src/server/loaders.rs:558), `ambiguity_resolution` (crates/bevy_asset/src/server/loaders.rs:723).

#### Scenario: Acceptance

- **GIVEN** three loaders for asset type A and extension a registered in order 1, 2, 3
- **WHEN** asset.a is loaded as type A
- **THEN** loader 3 is used and loaders 1 and 2 are never constructed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that selects the first registered loader
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-061 fails

### Requirement: HAS-062 Loader preregistration

While a loader is preregistered for an extension and not yet registered, the Hearth asset server shall hold loads that need it and run them with that loader once it is registered.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:1338`, `crates/bevy_asset/src/server/loaders.rs:372`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a server with a loader preregistered for extension a
- **WHEN** asset.a is loaded and the loader is registered afterwards
- **THEN** the load completes with that loader

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that fails the load with a missing loader error
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-062 fails

### Requirement: HAS-063 Path load deduplication

When a path is loaded while a handle to that path and asset type is still alive, the Hearth asset server shall return a handle to the same asset without starting a second load, and count each started load in the started load count diagnostic.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:364`, `crates/bevy_asset/src/server/mod.rs:93`, `crates/bevy_asset/src/lib.rs:2787`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `load_dependencies` (crates/bevy_asset/src/lib.rs:1064), `same_asset_different_settings` (crates/bevy_asset/src/lib.rs:2787).

#### Scenario: Acceptance

- **GIVEN** a server with a loader for cool.ron files
- **WHEN** a.cool.ron is loaded twice and then once with other settings
- **THEN** all three handles are equal and the started load count is 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that starts a load per call
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-063 fails

### Requirement: HAS-064 Load states

The Hearth asset server shall report for each managed asset id a load state of NotLoaded, Loading, Loaded or Failed with the error, a dependency load state for its direct dependencies, and a recursive dependency load state for its whole dependency tree.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:2114`, `crates/bevy_asset/src/server/mod.rs:2149`, `crates/bevy_asset/src/server/mod.rs:2184`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `dependency_load_states` (crates/bevy_asset/src/lib.rs:1513).

#### Scenario: Acceptance

- **GIVEN** asset a with dependency b that depends on c, where c loads last
- **WHEN** b finishes loading
- **THEN** a reads Loaded, dependencies Loaded and recursive dependencies Loading

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reports recursive Loaded when direct dependencies finish
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-064 fails

### Requirement: HAS-065 Failure propagation

If an asset or one of its dependencies fails to load, then the Hearth asset server shall set the load state of that asset to Failed and set the dependency or recursive dependency load state of every dependent asset to Failed with the same error.

Source: Bevy v0.20.1 `crates/bevy_asset/src/lib.rs:1375`, `crates/bevy_asset/src/lib.rs:3298`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `failure_load_states` (crates/bevy_asset/src/lib.rs:1375), `load_failure` (crates/bevy_asset/src/lib.rs:3298).

#### Scenario: Acceptance

- **GIVEN** asset a that depends on b, where b fails to parse
- **WHEN** loading settles
- **THEN** b is Failed, and a is Loaded with dependency and recursive dependency states Failed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaves a dependency state Loading
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-065 fails

### Requirement: HAS-066 Loaded predicates

The Hearth asset server shall report an asset as loaded, loaded with direct dependencies or loaded with dependencies exactly for an asset whose load state, dependency state and recursive dependency state are Loaded, and report the dependencies of a value as loaded only for a value whose every visited id is loaded with dependencies.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:1163`, `crates/bevy_asset/src/server/mod.rs:1177`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `asset_dependency_is_tracked_when_not_loaded` (crates/bevy_asset/src/lib.rs:3112), `resource_are_dependencies_loaded` (crates/bevy_asset/src/lib.rs:3426).

#### Scenario: Acceptance

- **GIVEN** a resource that holds handles to two assets, one still loading
- **WHEN** its dependencies are checked before and after the second load finishes
- **THEN** the check is false and then true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that checks only direct dependencies
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-066 fails

### Requirement: HAS-067 Empty path load

If a load is requested for an empty path, then the Hearth asset server shall start no load and return the default handle of the requested type.

Source: Bevy v0.20.1 `crates/bevy_asset/src/lib.rs:3354`, `crates/bevy_asset/src/server/mod.rs:2239`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `load_empty_path_returns_default` (crates/bevy_asset/src/lib.rs:3354).

#### Scenario: Acceptance

- **GIVEN** a server and the paths empty and no_path://#WithALabel
- **WHEN** each is loaded through every load variant
- **THEN** every variant returns the default handle

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that starts a load for the empty path
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-067 fails

### Requirement: HAS-068 Load errors

If a load fails, then the Hearth asset server shall report one of the asset load errors, including an empty or unapproved path, a requested type mismatch, a missing loader for the type, extension or type name, a reader error, a missing source or processed reader, a meta read or meta deserialise error, and a loader error carrying the path.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:2238`, `crates/bevy_asset/src/server/mod.rs:2299`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a server with no loader for the extension xyz
- **WHEN** a.xyz is loaded
- **THEN** the failure is a missing loader for extension xyz

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reports an I/O error instead
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-068 fails

### Requirement: HAS-069 Handle lookup by path and id

When a handle or id is looked up by path or id, the Hearth asset server shall return the live handle or id of an asset whose load has started or whose handle is alive, report whether an id is managed by the server, and return the path of a managed id.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:1226`, `crates/bevy_asset/src/server/mod.rs:1255`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `keep_gotten_strong_handles` (crates/bevy_asset/src/lib.rs:1622), `get_strong_handle_prevents_reload_when_asset_still_alive` (crates/bevy_asset/src/lib.rs:2912).

#### Scenario: Acceptance

- **GIVEN** a loaded asset whose original handle was dropped after another strong handle was fetched by path
- **WHEN** the asset tracking pass runs
- **THEN** the asset is still present after the tracking pass

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that frees the asset when the original handle drops
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-069 fails

### Requirement: HAS-070 Load cancellation

When every handle to an asset or sub-asset that is still loading is dropped, the Hearth asset server shall cancel that load, report no load state for its id and send no load event for it.

Source: Bevy v0.20.1 `crates/bevy_asset/src/lib.rs:2473`, `crates/bevy_asset/src/lib.rs:2531`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `dropping_handle_while_loading_cancels_load` (crates/bevy_asset/src/lib.rs:2473), `dropping_subasset_handle_while_loading_cancels_load` (crates/bevy_asset/src/lib.rs:2531).

#### Scenario: Acceptance

- **GIVEN** a gated load of a.cool.ron
- **WHEN** its only handle is dropped and the gate is opened
- **THEN** no load state exists for the id and the asset is never added

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that finishes the load and adds the asset
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-070 fails

### Requirement: HAS-071 Reload and hot reload

When a source event reports a change to a loaded asset, its meta file, a previously failed path or a loaded folder, the Hearth asset server shall reload that asset, path or folder into the same id.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:776`, `crates/bevy_asset/src/server/mod.rs:1890`, `crates/bevy_asset/src/lib.rs:3469`.

Bridge ops: none (host-free); bridge gaps: BG-03 (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `reloads_asset_after_source_event` (crates/bevy_asset/src/lib.rs:2643), `added_asset_reloads_previously_missing_asset` (crates/bevy_asset/src/lib.rs:2702), `hot_reload_folder` (crates/bevy_asset/src/lib.rs:3469).

#### Scenario: Acceptance

- **GIVEN** a watched memory source with folder f holding abc and def
- **WHEN** a third file is added to f
- **THEN** the folder asset lists 3 handles

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores additions to loaded folders
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-071 fails

### Requirement: HAS-072 Runtime asset add

When an asset value is added through the asset server, the Hearth asset server shall return a strong handle and insert the value into its collection on the next internal event pass, or for an asynchronous add once the future resolves, reporting an add error for a failed future.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:832`, `crates/bevy_asset/src/server/mod.rs:878`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `manual_asset_management` (crates/bevy_asset/src/lib.rs:1657).

#### Scenario: Acceptance

- **GIVEN** a server and a text asset hello
- **WHEN** it is added through the server and one update runs
- **THEN** the collection holds hello, an Added event and a LoadedWithDependencies event are sent and no load is counted

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that counts the add as a started load
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-072 fails

### Requirement: HAS-073 Folder loading

When a folder path is loaded, the Hearth asset server shall load every file below it recursively that has a matching loader and produce a loaded folder asset that holds a handle to each loaded file.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:947`, `crates/bevy_asset/src/server/mod.rs:990`, `crates/bevy_asset/src/folder.rs:12`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `load_folder` (crates/bevy_asset/src/lib.rs:1769).

#### Scenario: Acceptance

- **GIVEN** a folder with a.cool.ron and c.cool.ron and a file without a loader
- **WHEN** the folder is loaded
- **THEN** the loaded folder holds 2 handles, for a and c

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that does not recurse into subfolders
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-073 fails

### Requirement: HAS-074 Load builder

When a load is started through the load builder, the Hearth asset server shall apply the settings override, the unapproved path override and the held guard to typed, type-id, untyped and asynchronous untyped loads with the same path deduplication.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:1705`, `crates/bevy_asset/src/server/mod.rs:1851`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `load_untyped_async_loads_with_settings` (crates/bevy_asset/src/lib.rs:2343).

#### Scenario: Acceptance

- **GIVEN** a load builder with a settings closure that sets a flag
- **WHEN** an asynchronous untyped load runs
- **THEN** the loaded asset was produced with the flag set

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops the settings for untyped loads
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-074 fails

### Requirement: HAS-075 Waiting for assets

When a caller waits for an asset, the Hearth asset server shall resolve the wait once the asset and its dependencies are loaded, or end it with an error for a failed load, a failed dependency or a dropped asset.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:1527`, `crates/bevy_asset/src/server/mod.rs:2376`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a handle to an asset that fails to load
- **WHEN** the caller waits for it
- **THEN** the wait ends with a failed error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build whose wait never resolves on failure
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-075 fails

### Requirement: HAS-076 Default loader meta file

When a default meta file is written for a path, the Hearth asset server shall write the meta of the matching loader with its default settings next to the asset, or return a meta already exists error without changing an existing meta file.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:1659`, `crates/bevy_asset/src/lib.rs:3065`, `crates/bevy_asset/src/lib.rs:3089`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `writes_default_meta_for_loader` (crates/bevy_asset/src/lib.rs:3065), `write_default_meta_does_not_overwrite` (crates/bevy_asset/src/lib.rs:3089).

#### Scenario: Acceptance

- **GIVEN** a writable source with a.cool.ron and no meta
- **WHEN** the default meta is written twice
- **THEN** the first write creates a.cool.ron.meta and the second returns the exists error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that overwrites the meta file
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-076 fails

### Requirement: HAS-077 Labeled sub-asset loads

When a path with a label is loaded, the Hearth asset server shall load the root file and return a handle that resolves to the labeled sub-asset produced by its loader.

Source: Bevy v0.20.1 `crates/bevy_asset/src/lib.rs:2844`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `loading_two_subassets_does_not_start_two_loads` (crates/bevy_asset/src/lib.rs:2844).

#### Scenario: Acceptance

- **GIVEN** a root file that produces labeled sub-assets A and B
- **WHEN** a.cool.ron#A and a.cool.ron#B are loaded
- **THEN** both handles resolve to the sub-assets of the root file

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns the root asset for a labeled path
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-077 fails

### Requirement: HAS-078 Missing handle provider

If a handle is requested for an asset type that was never initialised, then the Hearth asset server shall return a missing handle provider error naming that type.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/info.rs:844`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a server without the asset type T initialised
- **WHEN** a handle for a path of type T is requested
- **THEN** a missing handle provider error is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that creates a provider on demand
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-078 fails
