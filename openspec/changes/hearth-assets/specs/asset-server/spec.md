# Hearth assets: Asset server

## ADDED Requirements

### Requirement: HAS-057 Asset plugin defaults

When the asset plugin is created with default values, the Hearth asset module shall use the asset folder assets, the processed folder imported_assets/Default, the unprocessed mode, the meta check Always, the unapproved path mode Forbid and no watch or processor override, so that at build watching follows the watch feature and the processor follows the asset_processor feature.

Source: Bevy v0.20.1 `crates/bevy_asset/src/lib.rs:332`, `crates/bevy_asset/src/lib.rs:346`, `crates/bevy_asset/src/lib.rs:349`, `crates/bevy_asset/src/lib.rs:285`, `crates/bevy_asset/src/lib.rs:324`, `crates/bevy_asset/src/lib.rs:367`, `crates/bevy_asset/src/lib.rs:384`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default asset plugin
- **WHEN** its fields are read
- **THEN** they equal assets, imported_assets/Default, Unprocessed, Always, Forbid, and None for both the watch override and the processor override

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that defaults the unapproved path mode to Deny
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-057 fails

### Requirement: HAS-058 Asset server construction

When the asset plugin builds, the Hearth asset module shall insert an asset server over the built sources in the plugin mode, with the plugin meta check in unprocessed mode and meta check Always in processed mode, register the embedded registry and the loaded folder, loaded untyped and unit asset types, and, in processed mode with the processor enabled by override or the asset_processor feature, insert an asset processor that shares the server loaders and starts in Startup.

Source: Bevy v0.20.1 `crates/bevy_asset/src/lib.rs:353`, `crates/bevy_asset/src/lib.rs:375`, `crates/bevy_asset/src/lib.rs:391`, `crates/bevy_asset/src/lib.rs:400`, `crates/bevy_asset/src/lib.rs:404`, `crates/bevy_asset/src/lib.rs:415`, `crates/bevy_asset/src/server/mod.rs:132`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with the asset plugin in processed mode with the processor override set to true
- **WHEN** the app is built and started
- **THEN** the server mode is Processed, an asset processor resource exists and its start system runs in Startup

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaves the processor out
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-058 fails

### Requirement: HAS-059 Meta check settings

Where the asset server meta check is Never or is a path set that excludes the requested path, the Hearth asset server shall skip reading the meta file and load the asset with the loader found by asset type and path and that loader default meta, with any load builder settings override still applied.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:1396`, `crates/bevy_asset/src/server/mod.rs:1464`, `crates/bevy_asset/src/server/mod.rs:581`, `crates/bevy_asset/src/lib.rs:321`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an unprocessed-mode source with a.txt and an a.txt.meta that selects other settings, and meta check Never
- **WHEN** a.txt is loaded without a settings override
- **THEN** the asset is loaded with the default settings of the loader for txt and the meta file is never read

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that always reads meta files
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-059 fails

### Requirement: HAS-060 Unapproved path loading

If a load through load or the load builder requests an unapproved path, one that is rooted, has a drive prefix or climbs above its source root, and the unapproved path mode is Forbid, or Deny without the override, then the Hearth asset server shall start no load and, for a deferred load, log the error and return the default handle of the requested type, or the default loaded untyped handle for an untyped load, and for an asynchronous untyped load return an unapproved path error without logging it.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:2075`, `crates/bevy_asset/src/server/mod.rs:2084`, `crates/bevy_asset/src/server/mod.rs:385`, `crates/bevy_asset/src/server/mod.rs:458`, `crates/bevy_asset/src/server/mod.rs:1856`, `crates/bevy_asset/src/path.rs:569`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `unapproved_path_forbid_does_not_load_even_with_override` (crates/bevy_asset/src/lib.rs:2210), `unapproved_path_deny_does_not_load` (crates/bevy_asset/src/lib.rs:2224), `unapproved_path_deny_loads_with_override` (crates/bevy_asset/src/lib.rs:2235), `unapproved_path_allow_loads` (crates/bevy_asset/src/lib.rs:2312), `unapproved_path_deny_async_untyped_loads` (crates/bevy_asset/src/lib.rs:2324).

#### Scenario: Acceptance

- **GIVEN** a server with a loader for cool.ron files and the path ../a.cool.ron
- **WHEN** it is loaded in Deny mode without and then with the override, in Forbid mode with the override, and asynchronously untyped in Forbid mode
- **THEN** only the Deny load with the override starts and reaches Loaded, the other deferred loads return the default handle, and the asynchronous load returns an unapproved path error for ../a.cool.ron

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that lets the override bypass Forbid
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-060 fails

### Requirement: HAS-061 Loader registration and resolution

When a loader is looked up for a load, the Hearth asset server shall find no loader for a typed unlabeled path whose type has no loaders, pick the sole loader of the type for a typed unlabeled path whose type has exactly one, and otherwise pick the most recently registered loader for the full extension and then for each shorter secondary extension, among loaders of the requested type for a typed unlabeled path and among all loaders for an untyped or labeled path, falling back to the most recently registered loader of the requested type for a typed unlabeled path and finding none otherwise.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/loaders.rs:155`, `crates/bevy_asset/src/server/loaders.rs:164`, `crates/bevy_asset/src/server/loaders.rs:177`, `crates/bevy_asset/src/server/loaders.rs:184`, `crates/bevy_asset/src/server/loaders.rs:204`, `crates/bevy_asset/src/server/loaders.rs:218`, `crates/bevy_asset/src/server/mod.rs:1465`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `type_resolution_shadow` (crates/bevy_asset/src/server/loaders.rs:442), `path_resolution` (crates/bevy_asset/src/server/loaders.rs:510), `total_resolution` (crates/bevy_asset/src/server/loaders.rs:558), `ambiguity_resolution` (crates/bevy_asset/src/server/loaders.rs:723).

#### Scenario: Acceptance

- **GIVEN** three loaders for asset type A and extension a registered in order 1, 2, 3, and loaders for types B and C
- **WHEN** a loader is found for type A with paths asset.a, asset.x and asset, and for type C with path asset.a where C has loaders for extensions a, b and c
- **THEN** loader 3 is returned for all three type A lookups, loaders 1 and 2 are not invoked, and the type C loader for extension a is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that selects the first registered loader
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-061 fails

### Requirement: HAS-062 Loader preregistration

While a loader is preregistered for a set of extensions and not yet registered, the Hearth asset server shall hold every load that resolves to it by extension, asset type or meta loader name, and complete those loads with that loader once it is registered under the same type path.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:1338`, `crates/bevy_asset/src/server/loaders.rs:100`, `crates/bevy_asset/src/server/loaders.rs:141`, `crates/bevy_asset/src/server/loaders.rs:39`, `crates/bevy_asset/src/server/loaders.rs:79`, `crates/bevy_asset/src/server/loaders.rs:283`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a server with a loader preregistered for extension a
- **WHEN** asset.a is loaded and the loader is registered afterwards
- **THEN** the load waits and then completes with that loader

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that fails the load with a missing loader error
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-062 fails

### Requirement: HAS-063 Path load deduplication

When a path is loaded with an asset type that the server already tracks for that path in the Loading or Loaded state, the Hearth asset server shall return a strong handle to the same id without starting a load task and ignore the settings override of the later load, and count every started load task, including a retry of a NotLoaded or Failed asset, in the started load count diagnostic.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/info.rs:265`, `crates/bevy_asset/src/server/info.rs:267`, `crates/bevy_asset/src/server/info.rs:281`, `crates/bevy_asset/src/server/mod.rs:401`, `crates/bevy_asset/src/server/mod.rs:415`, `crates/bevy_asset/src/server/mod.rs:2069`.

Known Bevy quirk (copied): a later load of a tracked path with other settings returns the first handle and the first settings win; the code comment defers a fix to issue 11111 and the Bevy test asserts the shared handle and value until PR 21564 lands, citing `crates/bevy_asset/src/server/info.rs:267`, `crates/bevy_asset/src/lib.rs:2814`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `failure_load_states` (crates/bevy_asset/src/lib.rs:1375), `same_asset_different_settings` (crates/bevy_asset/src/lib.rs:2787).

#### Scenario: Acceptance

- **GIVEN** a server with a loader for u8 files whose asset value comes from its settings, and test.u8
- **WHEN** test.u8 is loaded with settings value 1 and then with settings value 2 before the load completes
- **THEN** both handles are equal, the loaded asset value is 1 and the started load count is 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that starts a load per call
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-063 fails

### Requirement: HAS-064 Load states

The Hearth asset server shall report for each tracked asset id a load state of NotLoaded, Loading, Loaded or Failed with the error, a dependency load state for its direct dependencies and a recursive dependency load state for its whole dependency tree, returning none for an untracked or UUID id from the optional getters and NotLoaded from the plain getters.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:1053`, `crates/bevy_asset/src/server/mod.rs:1057`, `crates/bevy_asset/src/server/mod.rs:1123`, `crates/bevy_asset/src/server/info.rs:531`, `crates/bevy_asset/src/server/info.rs:537`, `crates/bevy_asset/src/server/info.rs:600`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `load_dependencies` (crates/bevy_asset/src/lib.rs:1064).

#### Scenario: Acceptance

- **GIVEN** asset a with dependencies b and c, each behind a gate
- **WHEN** the gate of a is opened and then the gate of b
- **THEN** after a loads, a reads Loaded with dependencies Loading and recursive dependencies Loading, and after b loads, a still reads dependencies Loading and recursive dependencies Loading

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reports dependencies Loaded when the root finishes
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-064 fails

### Requirement: HAS-065 Failure propagation

If an asset fails to load, then the Hearth asset server shall set all three of its load states to Failed with the error, set the dependency load state of each direct dependent to Failed, keeping an earlier failure already held there, and set the recursive dependency load state of every transitive dependent to Failed, leaving each dependent load state Loaded and not clearing a failure on a later dependency load.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/info.rs:685`, `crates/bevy_asset/src/server/info.rs:701`, `crates/bevy_asset/src/server/info.rs:713`, `crates/bevy_asset/src/server/info.rs:718`, `crates/bevy_asset/src/server/info.rs:661`, `crates/bevy_asset/src/server/info.rs:495`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `failure_load_states` (crates/bevy_asset/src/lib.rs:1375), `dependency_load_states` (crates/bevy_asset/src/lib.rs:1513).

#### Scenario: Acceptance

- **GIVEN** asset a that depends on b and c, where b fails to parse and c loads after b
- **WHEN** loading settles
- **THEN** b is Failed, and a is Loaded with dependency and recursive dependency states Failed even after c loads

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaves a dependency state Loading
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-065 fails

### Requirement: HAS-066 Loaded predicates

The Hearth asset server shall report an asset as loaded for a Loaded load state, as loaded with direct dependencies for Loaded load and dependency states, and as loaded with dependencies for all three states Loaded, and report the dependencies of a value as loaded only for a value whose every visited tracked id has a Loaded recursive dependency state, or a Loaded dependency state for the direct variant, counting UUID ids as loaded and untracked ids as not loaded.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:1149`, `crates/bevy_asset/src/server/mod.rs:1154`, `crates/bevy_asset/src/server/mod.rs:1163`, `crates/bevy_asset/src/server/mod.rs:1177`, `crates/bevy_asset/src/server/mod.rs:1202`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `failure_load_states` (crates/bevy_asset/src/lib.rs:1375), `asset_dependency_is_tracked_when_not_loaded` (crates/bevy_asset/src/lib.rs:3112), `resource_are_dependencies_loaded` (crates/bevy_asset/src/lib.rs:3426).

#### Scenario: Acceptance

- **GIVEN** a resource that holds handles to three assets that are still loading
- **WHEN** its dependencies and direct dependencies are checked before and after all three loads finish
- **THEN** both checks are false before and true after

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reports a value as loaded while one of its handles is still loading
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-066 fails

### Requirement: HAS-067 Empty path load

If a load through load or the load builder is requested for a path whose file part is empty, then the Hearth asset server shall start no load, checking this before the unapproved path rule, and for a deferred load log the error and return the default handle of the requested type, or the default loaded untyped handle for an untyped load, and for an asynchronous untyped load return an empty path error for that path.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:2080`, `crates/bevy_asset/src/server/mod.rs:389`, `crates/bevy_asset/src/server/mod.rs:462`, `crates/bevy_asset/src/server/mod.rs:1856`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `load_empty_path_returns_default` (crates/bevy_asset/src/lib.rs:3354).

#### Scenario: Acceptance

- **GIVEN** a server and the paths empty and no_path://#WithALabel
- **WHEN** each is loaded through every load builder variant
- **THEN** every deferred variant returns the default handle and the asynchronous untyped load returns an empty path error for that path

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that starts a load for the empty path
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-067 fails

### Requirement: HAS-068 Load errors

If a load fails, then the Hearth asset server shall report one of the asset load errors: an empty or unapproved path, a requested type mismatch, a missing loader for the requested type and path, a missing loader for an extension, for a type name named by the meta file or for a type id, a reader error, a missing source or processed reader, a meta read error, a meta deserialise error, an asset configured to be processed or ignored, a loader panic, a loader error carrying the path and loader name, an add async error or a missing label that lists the labels the file holds.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:2238`, `crates/bevy_asset/src/server/mod.rs:1452`, `crates/bevy_asset/src/server/mod.rs:1438`, `crates/bevy_asset/src/server/mod.rs:1419`, `crates/bevy_asset/src/server/mod.rs:1507`, `crates/bevy_asset/src/server/mod.rs:1512`, `crates/bevy_asset/src/server/mod.rs:737`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `load_failure` (crates/bevy_asset/src/lib.rs:3298).

#### Scenario: Acceptance

- **GIVEN** a server where asset type LoaderlessAsset is initialised but no loader produces it and no loader matches the path loaderless
- **WHEN** loaderless is loaded as LoaderlessAsset
- **THEN** the load state is Failed with a missing loader error for that type and path

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reports a reader error instead
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-068 fails

### Requirement: HAS-069 Handle lookup by path and id

When a handle, id or path is looked up, the Hearth asset server shall return a handle only for a tracked asset that still has a live strong handle, return the ids tracked for a path, report an id as managed only for an id the server tracks, and return the path of a tracked id, answering none or false for UUID ids.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:1226`, `crates/bevy_asset/src/server/info.rs:353`, `crates/bevy_asset/src/server/info.rs:405`, `crates/bevy_asset/src/server/mod.rs:1255`, `crates/bevy_asset/src/server/mod.rs:1269`, `crates/bevy_asset/src/server/mod.rs:1319`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `load_folder` (crates/bevy_asset/src/lib.rs:1769).

#### Scenario: Acceptance

- **GIVEN** a.cool.ron loaded as a cool text with its handle kept
- **WHEN** a handle for a.cool.ron as cool text is looked up, and again after every handle is dropped and an update runs
- **THEN** the first lookup returns a handle equal to the load handle, and the second returns none and the id is no longer managed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps returning a handle after the asset is freed
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-069 fails

### Requirement: HAS-070 Load cancellation

When every handle to an asset or sub-asset that is still loading is dropped and the asset tracking pass runs, the Hearth asset server shall drop the pending load task, report no load state for its id, and add no asset and send no Added, Modified or LoadedWithDependencies event for it.

Source: Bevy v0.20.1 `crates/bevy_asset/src/assets.rs:579`, `crates/bevy_asset/src/server/info.rs:778`, `crates/bevy_asset/src/server/info.rs:782`, `crates/bevy_asset/src/server/info.rs:470`, `crates/bevy_asset/src/server/mod.rs:596`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `dropping_handle_while_loading_cancels_load` (crates/bevy_asset/src/lib.rs:2473), `dropping_subasset_handle_while_loading_cancels_load` (crates/bevy_asset/src/lib.rs:2531).

#### Scenario: Acceptance

- **GIVEN** a gated load of abc.ron
- **WHEN** its only handle is dropped, an update runs and the gate is opened
- **THEN** no load state exists for the id, the asset is never added and only Unused events are sent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that finishes the load and adds the asset
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-070 fails

### Requirement: HAS-071 Reload and hot reload

While the asset server watches for changes, when a source event reports an added, modified or meta-modified asset, the Hearth asset server shall reload into their existing ids the live assets at that path and the assets that used it, directly or transitively, as a loader dependency, and reload every live loaded folder above a path whose asset or folder was added or removed or whose folder was renamed, counting each reload as a started load.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:1946`, `crates/bevy_asset/src/server/mod.rs:1989`, `crates/bevy_asset/src/server/mod.rs:1964`, `crates/bevy_asset/src/server/mod.rs:780`, `crates/bevy_asset/src/server/info.rs:419`.

Bridge ops: none (host-free); bridge gaps: BG-03 (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `reloads_asset_after_source_event` (crates/bevy_asset/src/lib.rs:2643), `added_asset_reloads_previously_missing_asset` (crates/bevy_asset/src/lib.rs:2702), `hot_reload_folder` (crates/bevy_asset/src/lib.rs:3469).

#### Scenario: Acceptance

- **GIVEN** a watched memory source with folder dir holding abc.cool.ron and def.cool.ron, loaded as a folder
- **WHEN** ghi.cool.ron is added to dir and an added asset event is sent
- **THEN** the folder asset lists 3 handles and the handles for abc and def are unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores additions to loaded folders
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-071 fails

### Requirement: HAS-072 Runtime asset add

When an asset value is added through the asset server, the Hearth asset server shall return a strong handle at once without counting a started load, insert the value and track its dependencies on the internal event pass that handles it, or for an asynchronous add after the future resolves, and mark the asset Failed with an add async error for a failed future.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:832`, `crates/bevy_asset/src/server/mod.rs:844`, `crates/bevy_asset/src/server/mod.rs:865`, `crates/bevy_asset/src/server/mod.rs:878`, `crates/bevy_asset/src/server/mod.rs:899`, `crates/bevy_asset/src/server/mod.rs:909`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `manual_asset_management` (crates/bevy_asset/src/lib.rs:1657).

#### Scenario: Acceptance

- **GIVEN** a server-added cool text a that depends on a gated load of dep.cool.ron
- **WHEN** two updates run, then the gate is opened
- **THEN** an Added event is sent for a, LoadedWithDependencies for a follows only after dep loads, and the started load count stays 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that counts the add as a started load
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-072 fails

### Requirement: HAS-073 Folder loading

When a folder path is loaded, the Hearth asset server shall return the existing handle for a folder already loading or loaded, otherwise load every file below it recursively as an asynchronous untyped load and produce a loaded folder asset that holds a handle to each loaded file, skipping a file for which no loader is found by its extension or by the loader name in its meta file and failing the folder load on any other file error.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:947`, `crates/bevy_asset/src/server/mod.rs:973`, `crates/bevy_asset/src/server/mod.rs:989`, `crates/bevy_asset/src/server/mod.rs:992`, `crates/bevy_asset/src/server/mod.rs:1031`, `crates/bevy_asset/src/folder.rs:12`.

Deviation from Bevy v0.20.1: Bevy skips only the missing loader for type name and missing loader for extension errors under the comment skip assets that cannot be loaded (`crates/bevy_asset/src/server/mod.rs:991`, `crates/bevy_asset/src/server/mod.rs:993`), but an untyped load reports a file with no loader for its extension as the general missing loader error (`crates/bevy_asset/src/server/mod.rs:1465`, `crates/bevy_asset/src/server/mod.rs:1467`), so that arm never matches and one such file fails the whole folder; Hearth skips that file as the comment states (council rule Q5-rule: code contradicts its own comment).

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `load_folder` (crates/bevy_asset/src/lib.rs:1769).

#### Scenario: Acceptance

- **GIVEN** folder text with a.cool.ron and c.cool.ron, where a depends on b.cool.ron outside the folder
- **WHEN** text is loaded as a folder and loading settles
- **THEN** the loaded folder holds 2 handles, for a and c, and the started load count is 4

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that also lists files loaded as dependencies from outside the folder
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-073 fails

### Requirement: HAS-074 Load builder

When a load is started through the load builder, the Hearth asset server shall apply the chained settings overrides and the unapproved path override to typed, type id, untyped and asynchronous untyped loads, and hold only the last guard, for typed, type id and untyped loads, until the started load task ends.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:1737`, `crates/bevy_asset/src/server/mod.rs:1757`, `crates/bevy_asset/src/server/mod.rs:1770`, `crates/bevy_asset/src/server/mod.rs:1834`, `crates/bevy_asset/src/server/mod.rs:1851`, `crates/bevy_asset/src/server/mod.rs:1878`, `crates/bevy_asset/src/server/mod.rs:434`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `load_untyped_async_loads_with_settings` (crates/bevy_asset/src/lib.rs:2343).

#### Scenario: Acceptance

- **GIVEN** a load builder with a settings closure that sets the u8 loader value to 123
- **WHEN** an asynchronous untyped load of abc.u8 runs
- **THEN** the loaded asset holds the value 123

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops the settings for untyped loads
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-074 fails

### Requirement: HAS-075 Waiting for assets

When a caller waits for an asset, the Hearth asset server shall resolve the wait once the asset and its recursive dependencies are loaded, end it with a failed error for a failed load or a dependency failed error once a dependency failure reaches the asset, and end it with a not loaded error for a UUID id or an id that is not tracked or not loading.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:1527`, `crates/bevy_asset/src/server/mod.rs:1571`, `crates/bevy_asset/src/server/mod.rs:1583`, `crates/bevy_asset/src/server/mod.rs:1594`, `crates/bevy_asset/src/server/mod.rs:1640`, `crates/bevy_asset/src/server/mod.rs:2376`.

Deviation from Bevy v0.20.1: Bevy wakes a waiting task only on the asset own failure (`crates/bevy_asset/src/server/info.rs:704`) and on its loaded with dependencies event (`crates/bevy_asset/src/server/mod.rs:1915`), not when a dependency failure sets its recursive state to Failed (`crates/bevy_asset/src/server/info.rs:547`, `crates/bevy_asset/src/server/info.rs:670`), so a wait on an asset whose dependency fails never ends, contradicting the documented error (`crates/bevy_asset/src/server/mod.rs:1525`); Hearth wakes the waiting tasks whenever the recursive dependency state becomes Failed (council rule Q5-rule: code contradicts its own documentation).

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a handle to asset c whose file fails to parse, and a handle to asset a that depends on b, where b fails to parse after a has loaded
- **WHEN** the caller waits for c and for a
- **THEN** the wait on c ends with a failed error and the wait on a ends with a dependency failed error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that does not wake waiters when a dependency failure reaches the asset, as Bevy v0.20.1 does
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-075 fails

### Requirement: HAS-076 Default loader meta file

When a default meta file is written for a path, the Hearth asset server shall write the default meta of the loader chosen by the path extension next to the asset through the source writer, return a missing loader for extension error for a path that no loader matches, or return a meta already exists error without changing an existing meta file.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:1659`, `crates/bevy_asset/src/server/mod.rs:1664`, `crates/bevy_asset/src/server/mod.rs:1672`, `crates/bevy_asset/src/server/mod.rs:1685`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `writes_default_meta_for_loader` (crates/bevy_asset/src/lib.rs:3065), `write_default_meta_does_not_overwrite` (crates/bevy_asset/src/lib.rs:3089).

#### Scenario: Acceptance

- **GIVEN** a writable source with abc.cool.ron and no meta, and the cool text loader registered
- **WHEN** the default meta is written twice
- **THEN** the first write creates a meta with meta_format_version 1.0 and a Load action naming the loader bevy_asset::tests::CoolTextLoader with settings (), and the second returns the exists error and leaves that meta unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that overwrites the meta file
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-076 fails

### Requirement: HAS-077 Labeled sub-asset loads

When a path with a label is loaded, the Hearth asset server shall load the root file with the loader chosen by its extension, starting no second load task for a root file whose load task is already running, and return a handle that resolves to the labeled sub-asset, failing the load with a missing label error for a label the loader does not produce or a type mismatch error for a labeled asset of another type.

Deviation from Bevy v0.20.1: Bevy starts one load task per labeled path, so loading test.txt#A and test.txt#B starts two loads of test.txt; its own test marks this as bug 12756 and keeps the wrong count only until the fix (`crates/bevy_asset/src/lib.rs:2881`, `crates/bevy_asset/src/server/mod.rs:401`, `crates/bevy_asset/src/server/mod.rs:415`). Hearth starts one load (council ruling Q5b).

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/mod.rs:666`, `crates/bevy_asset/src/server/mod.rs:701`, `crates/bevy_asset/src/server/mod.rs:707`, `crates/bevy_asset/src/server/mod.rs:737`, `crates/bevy_asset/src/lib.rs:2881`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `load_failure` (crates/bevy_asset/src/lib.rs:3298), `loading_two_subassets_does_not_start_two_loads` (crates/bevy_asset/src/lib.rs:2844).

#### Scenario: Acceptance

- **GIVEN** a root file test.txt whose loader produces labeled sub-assets A and B
- **WHEN** test.txt#A and test.txt#B are loaded and one update runs
- **THEN** both handles are for sub-assets of test.txt, they resolve to the sub-assets A and B, and the started load count is 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that starts one root load per labeled path, as Bevy v0.20.1 does
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-077 fails

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns the root asset for a labeled path
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-077 fails

### Requirement: HAS-078 Missing handle provider

If a handle is requested for an asset type that was never initialised, then the Hearth asset server shall panic with a message that names the type name or, lacking one, the type id, and says the asset type has not been initialized.

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/info.rs:187`, `crates/bevy_asset/src/server/info.rs:863`, `crates/bevy_asset/src/server/info.rs:865`, `crates/bevy_asset/src/server/info.rs:869`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a server without the asset type T initialised
- **WHEN** a handle for a path of type T is requested
- **THEN** the call panics with a message that names T

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that creates a provider on demand
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-078 fails

### Requirement: HAS-158 Reload guard for a still-alive asset

When a path is loaded whose asset of the requested type is still stored and held by a strong handle obtained from the asset collection, the Hearth asset server shall return a strong handle to that asset without starting a load task.

Deviation from Bevy v0.20.1: Bevy forgets the path once the handles that the server issued are dropped, even while a handle from `Assets::get_strong_handle` keeps the asset alive, and starts a second load; its own test marks this as bug 20651 and keeps the wrong count only until the fix (`crates/bevy_asset/src/lib.rs:2953`, `crates/bevy_asset/src/server/info.rs:315`). Hearth starts no second load (council rule Q5-rule: extra work that a Bevy test marks as a bug).

Source: Bevy v0.20.1 `crates/bevy_asset/src/server/info.rs:245`, `crates/bevy_asset/src/server/info.rs:315`, `crates/bevy_asset/src/server/mod.rs:401`, `crates/bevy_asset/src/lib.rs:2912`, `crates/bevy_asset/src/lib.rs:2953`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `get_strong_handle_prevents_reload_when_asset_still_alive` (crates/bevy_asset/src/lib.rs:2912).

#### Scenario: Acceptance

- **GIVEN** test.txt loaded with a loader that returns a test asset at once, a started load count of 1, and a second strong handle taken from the asset collection by the id of the load handle
- **WHEN** the load handle is dropped, an update runs, test.txt is loaded again and another update runs
- **THEN** the asset is still stored and the started load count is 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops the path entry when the last server-issued handle is dropped, as Bevy v0.20.1 does
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-158 fails
