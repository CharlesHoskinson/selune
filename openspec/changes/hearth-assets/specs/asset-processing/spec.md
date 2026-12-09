# Hearth assets: Asset processing, transformers and savers

## ADDED Requirements

### Requirement: HAS-086 Processor state

The Hearth asset module shall report the asset processor state as Initializing, Processing or Finished and resolve waits for initialisation, for one path and for the end of processing as those states are reached.

Source: Bevy v0.20.1 `crates/bevy_asset/src/processor/mod.rs:98`, `crates/bevy_asset/src/processor/mod.rs:1809`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a processor over a source with two files
- **WHEN** it starts
- **THEN** the state goes Initializing, Processing, Finished and the finish wait resolves

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reports Finished before the last file
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-086 fails

### Requirement: HAS-087 Processor registry

When a processor is looked up by type name, the Hearth asset module shall find it by its full type path or by an unambiguous short type path, and return a missing processor error for an unknown name or an ambiguous error that lists the full paths for an ambiguous short path.

Source: Bevy v0.20.1 `crates/bevy_asset/src/processor/mod.rs:806`, `crates/bevy_asset/src/processor/tests.rs:134`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `get_asset_processor_by_name` (crates/bevy_asset/src/processor/tests.rs:79), `missing_processor_returns_error` (crates/bevy_asset/src/processor/tests.rs:98), `ambiguous_short_path_returns_error` (crates/bevy_asset/src/processor/tests.rs:134).

#### Scenario: Acceptance

- **GIVEN** two registered processors whose short type paths are both MyProcessor<Marker>
- **WHEN** MyProcessor<Marker> is looked up
- **THEN** an ambiguous error is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns the first match
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-087 fails

### Requirement: HAS-088 Asset processing

When the processor processes a source asset, the Hearth asset module shall run the processor named in its meta file, else the default processor for its extension, else a plain copy, and write the output and its meta to the processed source.

Source: Bevy v0.20.1 `crates/bevy_asset/src/processor/mod.rs:254`, `crates/bevy_asset/src/processor/process.rs:31`, `crates/bevy_asset/src/processor/tests.rs:457`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `no_meta_or_default_processor_copies_asset` (crates/bevy_asset/src/processor/tests.rs:457), `asset_processor_transforms_asset_default_processor` (crates/bevy_asset/src/processor/tests.rs:496), `asset_processor_transforms_asset_with_meta` (crates/bevy_asset/src/processor/tests.rs:550), `asset_processor_transforms_asset_with_short_path_meta` (crates/bevy_asset/src/processor/tests.rs:614), `asset_processor_processes_all_sources` (crates/bevy_asset/src/processor/tests.rs:1082).

#### Scenario: Acceptance

- **GIVEN** a source with a.txt, no meta and no default processor
- **WHEN** processing finishes
- **THEN** the processed a.txt equals the source bytes

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips assets without a processor
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-088 fails

### Requirement: HAS-089 Load transform and save

When the load-transform-and-save processor runs, the Hearth asset module shall load the source with its loader settings, transform the asset with its transformer settings, and save it with the saver, whose output loader and settings become the meta of the processed asset.

Source: Bevy v0.20.1 `crates/bevy_asset/src/processor/process.rs:66`, `crates/bevy_asset/src/processor/process.rs:93`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a processor that loads text, upper-cases it and saves it
- **WHEN** a.txt with abc is processed
- **THEN** the processed file holds ABC and its meta names the output loader

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that saves the untransformed asset
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-089 fails

### Requirement: HAS-090 Hash-based reprocessing

When the processor starts or a source changes, the Hearth asset module shall reprocess an asset only for a hash of its source bytes, its meta or the processed info of its process dependencies that differs from the recorded processed info.

Source: Bevy v0.20.1 `crates/bevy_asset/src/meta.rs:94`, `crates/bevy_asset/src/processor/tests.rs:1490`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `nested_loads_of_processed_asset_reprocesses_on_reload` (crates/bevy_asset/src/processor/tests.rs:1198), `only_reprocesses_wrong_hash_on_startup` (crates/bevy_asset/src/processor/tests.rs:1490).

#### Scenario: Acceptance

- **GIVEN** a processed source where one asset has a stale recorded hash
- **WHEN** the processor restarts
- **THEN** only that asset is processed again

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reprocesses every asset on start
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-090 fails

### Requirement: HAS-091 Processed folder cleanup

When the processor initialises, the Hearth asset module shall delete processed files and meta files whose source asset no longer exists.

Source: Bevy v0.20.1 `crates/bevy_asset/src/processor/mod.rs:1570`, `crates/bevy_asset/src/processor/tests.rs:1420`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `clears_invalid_data_from_processed_dir` (crates/bevy_asset/src/processor/tests.rs:1420).

#### Scenario: Acceptance

- **GIVEN** a processed folder with a file whose source was deleted
- **WHEN** the processor initialises
- **THEN** that processed file and its meta are gone and the others remain

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps orphaned processed files
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-091 fails

### Requirement: HAS-092 Processor transaction log

The Hearth asset module shall record a Begin entry before and an End entry after processing each path in the transaction log at imported_assets/log, and at the next processor start delete the processed assets of paths that began without ending, or delete all processed assets for a log that cannot be read or validated.

Source: Bevy v0.20.1 `crates/bevy_asset/src/processor/log.rs:54`, `crates/bevy_asset/src/processor/log.rs:119`, `crates/bevy_asset/src/processor/mod.rs:1247`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a log with a begin entry for a.txt and no end entry
- **WHEN** the processor starts
- **THEN** a.txt is processed again

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that trusts the processed a.txt
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-092 fails

### Requirement: HAS-093 Default processor meta files

When a default meta file is written for a path through the processor, the Hearth asset module shall name the processor by its short type path for an unambiguous short path and by its full type path otherwise, or return a meta already exists error for an existing meta file.

Source: Bevy v0.20.1 `crates/bevy_asset/src/processor/mod.rs:433`, `crates/bevy_asset/src/processor/tests.rs:1683`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `writes_short_default_meta_for_processor` (crates/bevy_asset/src/processor/tests.rs:1683), `writes_long_default_meta_for_ambiguous_processor` (crates/bevy_asset/src/processor/tests.rs:1738), `write_default_meta_does_not_overwrite` (crates/bevy_asset/src/processor/tests.rs:1795).

#### Scenario: Acceptance

- **GIVEN** two processors with the same short type path
- **WHEN** a default meta is written for one of them
- **THEN** the meta names the processor by its full type path

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that always writes short paths
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-093 fails

### Requirement: HAS-094 Reading processed and source assets

Where the asset mode is processed, the Hearth asset module shall load assets from the processed reader of each source after processing of that path finishes, and give processors their source assets from the unprocessed reader.

Source: Bevy v0.20.1 `crates/bevy_asset/src/processor/tests.rs:811`, `crates/bevy_asset/src/processor/tests.rs:887`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `asset_processor_loading_can_read_processed_assets` (crates/bevy_asset/src/processor/tests.rs:811), `asset_processor_loading_can_read_source_assets` (crates/bevy_asset/src/processor/tests.rs:887).

#### Scenario: Acceptance

- **GIVEN** a processed app where processing upper-cases text
- **WHEN** a.txt is loaded through the server
- **THEN** the loaded value is the upper-cased text

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that loads from the unprocessed reader
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-094 fails

### Requirement: HAS-095 Asset transformers

When an asset transformer runs, the Hearth asset module shall give it the loaded asset with its labeled sub-assets, let it read, replace, insert and take sub-assets by label or id, and pass the result to the saver.

Source: Bevy v0.20.1 `crates/bevy_asset/src/transformer.rs:28`, `crates/bevy_asset/src/transformer.rs:49`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the identity transformer and a loaded asset with label x
- **WHEN** it transforms the asset
- **THEN** the result equals the input and still has label x

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops labeled sub-assets
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-095 fails

### Requirement: HAS-096 Asset savers

When an asset saver saves an asset, the Hearth asset module shall give it the asset with its labeled sub-assets and their handles, write the bytes produced by the saver, and return the settings of the output loader for the meta file.

Source: Bevy v0.20.1 `crates/bevy_asset/src/saver.rs:35`, `crates/bevy_asset/src/saver.rs:533`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a saver for text
- **WHEN** an asset is saved with save_using_saver
- **THEN** the written bytes come from the saver and the returned meta names its output loader

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that writes no meta
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-096 fails

### Requirement: HAS-097 Saved asset builder

When a saved asset is built from an asset and labeled sub-assets added with new or existing handles, the Hearth asset module shall list exactly the added labels and resolve each label and handle to its sub-asset.

Source: Bevy v0.20.1 `crates/bevy_asset/src/saver.rs:344`, `crates/bevy_asset/src/saver.rs:638`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `builds_saved_asset_for_new_asset` (crates/bevy_asset/src/saver.rs:638), `builds_saved_asset_for_existing_asset` (crates/bevy_asset/src/saver.rs:719).

#### Scenario: Acceptance

- **GIVEN** a builder with sub-assets labeled hiya, goodbye and idk
- **WHEN** it is built
- **THEN** the sorted labels are goodbye, hiya and idk

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps insertion order
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-097 fails
