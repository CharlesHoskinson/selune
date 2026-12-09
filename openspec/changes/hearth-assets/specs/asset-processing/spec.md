# Hearth assets: Asset processing, transformers and savers

## ADDED Requirements

### Requirement: HAS-086 Processor state

The Hearth asset module shall report the processor state as Initializing until initialisation ends, then Processing during pending processing tasks and Finished once no task is pending, resolve the initialisation wait on leaving Initializing and the finish wait on reaching Finished, and resolve the wait for one path with Processed or Failed once that path has a status, or with NonExistent for a path the processor does not know.

Source: Bevy v0.20.1 `crates/bevy_asset/src/processor/mod.rs:1413`, `crates/bevy_asset/src/processor/mod.rs:965`, `crates/bevy_asset/src/processor/mod.rs:356`, `crates/bevy_asset/src/processor/mod.rs:406`, `crates/bevy_asset/src/processor/mod.rs:413`, `crates/bevy_asset/src/processor/mod.rs:1449`, `crates/bevy_asset/src/processor/mod.rs:1467`, `crates/bevy_asset/src/processor/mod.rs:1485`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a processor over a source with two files and no other changes
- **WHEN** it starts
- **THEN** the state goes Initializing, Processing, Finished, the finish wait resolves, the wait for each file resolves Processed and the wait for a path with no source file resolves NonExistent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reports Finished before the last pending task ends
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-086 fails

### Requirement: HAS-087 Processor registry

When a processor is looked up by type name, the Hearth asset module shall resolve the name first as a short type path, returning the unique processor or an ambiguous error that lists the full type paths in registration order, then as a full type path, and otherwise return a missing processor error naming the requested name.

Source: Bevy v0.20.1 `crates/bevy_asset/src/processor/mod.rs:806`, `crates/bevy_asset/src/processor/mod.rs:747`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `get_asset_processor_by_name` (crates/bevy_asset/src/processor/tests.rs:79), `missing_processor_returns_error` (crates/bevy_asset/src/processor/tests.rs:98), `ambiguous_short_path_returns_error` (crates/bevy_asset/src/processor/tests.rs:134).

#### Scenario: Acceptance

- **GIVEN** registered processors MyProcessor of Marker and MyProcessor of sneaky Marker, whose short type paths are both MyProcessor<Marker>
- **WHEN** MyProcessor<Marker> is looked up, then each full type path is looked up
- **THEN** an ambiguous error names MyProcessor<Marker> and lists bevy_asset::processor::tests::MyProcessor<bevy_asset::processor::tests::Marker> and bevy_asset::processor::tests::MyProcessor<bevy_asset::processor::tests::sneaky::Marker>, and each full path returns a different processor

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns the first match for an ambiguous short path
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-087 fails

### Requirement: HAS-088 Asset processing

When the processor processes a source asset whose hash or process dependencies differ from its recorded processed info, the Hearth asset module shall follow the action in its meta file (run the named processor, copy the bytes for a load action, or skip the asset for an ignore action), else run the default processor registered for its exact full extension, else copy the bytes under the default meta of the loader for its extension or, with no loader, an ignore meta, and write the output and a meta file holding the new processed info through the processed writer of its source.

Source: Bevy v0.20.1 `crates/bevy_asset/src/processor/mod.rs:1053`, `crates/bevy_asset/src/processor/mod.rs:1075`, `crates/bevy_asset/src/processor/mod.rs:1086`, `crates/bevy_asset/src/processor/mod.rs:1165`, `crates/bevy_asset/src/processor/mod.rs:1225`, `crates/bevy_asset/src/processor/mod.rs:1218`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `no_meta_or_default_processor_copies_asset` (crates/bevy_asset/src/processor/tests.rs:457), `asset_processor_transforms_asset_default_processor` (crates/bevy_asset/src/processor/tests.rs:496), `asset_processor_transforms_asset_with_meta` (crates/bevy_asset/src/processor/tests.rs:550), `asset_processor_transforms_asset_with_short_path_meta` (crates/bevy_asset/src/processor/tests.rs:614), `asset_processor_processes_all_sources` (crates/bevy_asset/src/processor/tests.rs:1082).

#### Scenario: Acceptance

- **GIVEN** a source with abc.cool.ron, no meta file and no default processor
- **WHEN** processing finishes
- **THEN** the processed abc.cool.ron equals the source bytes

#### Scenario: Meta names a processor

- **GIVEN** abc.cool.ron with text abc and a meta file naming the load-transform-and-save processor that appends _def, by full or by short type path
- **WHEN** processing finishes
- **THEN** the processed abc.cool.ron holds text abc_def

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips assets without a processor
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-088 fails

### Requirement: HAS-089 Load transform and save

When the load-transform-and-save processor runs, the Hearth asset module shall load the source with its loader and loader settings, record the load dependencies as process dependencies, pass the loaded asset with its labeled sub-assets and the transformer settings to the transformer, which decides whether to change the root value or any sub-asset, save the asset it returns with its labeled sub-assets using the saver settings, and write a processed meta file whose load action names the saver output loader by full type path with the loader settings returned by the saver.

Source: Bevy v0.20.1 `crates/bevy_asset/src/processor/process.rs:194`, `crates/bevy_asset/src/processor/process.rs:348`, `crates/bevy_asset/src/processor/process.rs:207`, `crates/bevy_asset/src/processor/process.rs:268`, `crates/bevy_asset/src/processor/mod.rs:1218`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `asset_processor_transforms_asset_default_processor` (crates/bevy_asset/src/processor/tests.rs:496).

#### Scenario: Acceptance

- **GIVEN** a default processor for cool.ron that loads CoolText, appends _def to the root asset text only, leaving sub-assets untouched, and saves it with CoolTextSaver
- **WHEN** abc.cool.ron with text abc is processed
- **THEN** the processed file holds text abc_def and its meta has a load action naming the CoolTextSaver output loader

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that saves the untransformed asset
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-089 fails

### Requirement: HAS-090 Hash-based reprocessing

When the processor starts or a source changes, the Hearth asset module shall hash the meta bytes followed by the source bytes, skip an asset whose hash equals its recorded hash and whose recorded process dependencies all keep their recorded full hashes, process it otherwise, queue the dependents of each processed asset for processing, and run the processor of an asset at most once for one change of its source or process dependencies.

Source: Bevy v0.20.1 `crates/bevy_asset/src/processor/mod.rs:1108`, `crates/bevy_asset/src/meta.rs:285`, `crates/bevy_asset/src/processor/mod.rs:1125`, `crates/bevy_asset/src/processor/mod.rs:1641`.

Deviation from Bevy v0.20.1: Bevy can process an asset twice when its startup task and the task queued by a reprocessed dependency both pass the hash check, so dep_changed runs the transformer twice; its own test accepts 2 or 3 runs only until double processing is prevented (`crates/bevy_asset/src/processor/tests.rs:1658`, `crates/bevy_asset/src/processor/mod.rs:1125`, `crates/bevy_asset/src/processor/mod.rs:1641`). Hearth processes each changed asset once (Q5-rule).

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `nested_loads_of_processed_asset_reprocesses_on_reload` (crates/bevy_asset/src/processor/tests.rs:1198), `only_reprocesses_wrong_hash_on_startup` (crates/bevy_asset/src/processor/tests.rs:1490).

#### Scenario: Acceptance

- **GIVEN** a processed source with no_deps, source_changed, dep_unchanged depending on no_deps and dep_changed depending on source_changed, then source_changed rewritten to DIFFERENT
- **WHEN** the processor restarts
- **THEN** only source_changed and dep_changed are transformed again (exactly 2 transformer runs), giving DIFFERENT processed and dep_changed processed DIFFERENT processed, and the other two keep their processed bytes

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reprocesses every asset on start
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-090 fails

### Requirement: HAS-091 Processed folder cleanup

When the processor initialises, the Hearth asset module shall delete the processed file and meta of each processed path whose source asset no longer exists or whose processed meta cannot be read or parsed, and remove empty processed directories, with every removal best-effort.

Source: Bevy v0.20.1 `crates/bevy_asset/src/processor/mod.rs:953`, `crates/bevy_asset/src/processor/mod.rs:940`, `crates/bevy_asset/src/processor/mod.rs:947`, `crates/bevy_asset/src/processor/mod.rs:909`, `crates/bevy_asset/src/processor/mod.rs:975`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `clears_invalid_data_from_processed_dir` (crates/bevy_asset/src/processor/tests.rs:1420).

#### Scenario: Acceptance

- **GIVEN** a processed folder with missing1.cool.ron and its meta, dir/missing2.cool.ron and other_dir/missing3.cool.ron whose sources do not exist, a.cool.ron with no processed meta and an empty directory empty_dir/empty_subdir
- **WHEN** the processor initialises and processing finishes
- **THEN** the three missing files and the meta of missing1 are gone, both empty directories are gone, and a.cool.ron is processed again with a meta file

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps orphaned processed files
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-091 fails

### Requirement: HAS-092 Processor transaction log

The Hearth asset module shall append a Begin entry for a path before writing its processed output and an End entry only after its output and meta are written, in the transaction log, by default imported_assets/log under the asset base path on native targets and as a relative path on wasm32, and at the next processor start treat a missing log as empty, delete the processed asset and meta of each path that began without ending, delete all processed assets of every processed source for a log that cannot be read or parsed, holds an unrecoverable error entry, a duplicate Begin or an End without a Begin, or has an unfinished path whose processed files cannot be removed, then replace the log with a new empty log, and stop the processor with an error, without terminating the process, for a failed deletion of all processed assets, a failed creation of the new log or a failed write of a log entry.

Source: Bevy v0.20.1 `crates/bevy_asset/src/processor/mod.rs:1164`, `crates/bevy_asset/src/processor/mod.rs:1242`, `crates/bevy_asset/src/processor/log.rs:119`, `crates/bevy_asset/src/processor/log.rs:123`, `crates/bevy_asset/src/processor/log.rs:137`, `crates/bevy_asset/src/processor/log.rs:161`, `crates/bevy_asset/src/processor/log.rs:76`, `crates/bevy_asset/src/processor/log.rs:168`, `crates/bevy_asset/src/processor/mod.rs:1277`, `crates/bevy_asset/src/processor/mod.rs:1279`, `crates/bevy_asset/src/processor/mod.rs:1319`.

Deviation from Bevy v0.20.1: Bevy panics when removing all processed assets fails, when the new log cannot be created and when a Begin or End entry cannot be written, which terminates processing (`crates/bevy_asset/src/processor/mod.rs:1329`, `crates/bevy_asset/src/processor/mod.rs:1337`, `crates/bevy_asset/src/processor/mod.rs:237`, `crates/bevy_asset/src/processor/mod.rs:250`). Hearth stops the processor with an error instead (Q5-rule).

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a log with a Begin entry for a.txt and no End entry, and an existing source a.txt
- **WHEN** the processor starts
- **THEN** the processed a.txt and its meta are deleted and a.txt is processed again

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that trusts the processed a.txt
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-092 fails

### Requirement: HAS-093 Default processor meta files

When a default meta file is written for a path through the processor, the Hearth asset module shall return a meta already exists error for a path whose unprocessed source already has a meta file, and otherwise write to the unprocessed source a process meta with default settings that names the default processor for its full extension by short type path for a short path that resolves to one processor and by full type path otherwise, or the default loader meta for an extension with no default processor, and return a missing loader error for an extension with neither, an IO or HTTP error from a failed check for an existing meta, and a missing source or missing writer error.

Source: Bevy v0.20.1 `crates/bevy_asset/src/processor/mod.rs:433`, `crates/bevy_asset/src/processor/mod.rs:448`, `crates/bevy_asset/src/processor/mod.rs:466`, `crates/bevy_asset/src/processor/mod.rs:471`, `crates/bevy_asset/src/server/mod.rs:1659`, `crates/bevy_asset/src/server/mod.rs:1664`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `writes_short_default_meta_for_processor` (crates/bevy_asset/src/processor/tests.rs:1683), `writes_long_default_meta_for_ambiguous_processor` (crates/bevy_asset/src/processor/tests.rs:1738), `write_default_meta_does_not_overwrite` (crates/bevy_asset/src/processor/tests.rs:1795).

#### Scenario: Acceptance

- **GIVEN** two registered processors with the same short type path, the first the default for cool.ron, and abc.cool.ron with no meta
- **WHEN** a default meta is written for abc.cool.ron
- **THEN** the meta names bevy_asset::processor::process::LoadTransformAndSave<bevy_asset::tests::CoolTextLoader, bevy_asset::processor::tests::RootAssetTransformer<bevy_asset::processor::tests::AddText, bevy_asset::tests::CoolText>, bevy_asset::saver::tests::CoolTextSaver>

#### Scenario: Existing meta

- **GIVEN** abc.cool.ron with the meta text hey i'm walkin here!
- **WHEN** a default meta is written for abc.cool.ron
- **THEN** a meta already exists error is returned and the meta text is unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that always writes short paths
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-093 fails

### Requirement: HAS-094 Reading processed and source assets

Where the asset mode is processed and the asset processor is enabled (by default when the asset_processor cargo feature is on), the Hearth asset module shall make each asset or meta read through the processed reader of a source wait until that path is processed and each directory listing or directory check wait until processing finishes, return a not found error for a path whose processing failed or that the processor does not know, hold the transaction lock of the path while reading, read the bytes of the asset being processed from the unprocessed reader of its source, and serve nested loads made during processing from the processed reader.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/processor_gated.rs:49`, `crates/bevy_asset/src/io/processor_gated.rs:72`, `crates/bevy_asset/src/io/processor_gated.rs:103`, `crates/bevy_asset/src/io/processor_gated.rs:114`, `crates/bevy_asset/src/io/source.rs:580`, `crates/bevy_asset/src/processor/mod.rs:166`, `crates/bevy_asset/src/lib.rs:386`, `crates/bevy_asset/src/processor/mod.rs:1179`.

Known Bevy quirk (copied): a processor whose loader makes nested loads of source files that have themselves been processed into another format reads the processed bytes, so xyz.gltfx listing abc.gltf and def.gltf gets no processed output; Bevy tracks this as issue 21269 (`crates/bevy_asset/src/processor/tests.rs:1061`, `crates/bevy_asset/src/processor/tests.rs:1078`).

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `asset_processor_loading_can_read_processed_assets` (crates/bevy_asset/src/processor/tests.rs:811), `asset_processor_loading_can_read_source_assets` (crates/bevy_asset/src/processor/tests.rs:887).

#### Scenario: Acceptance

- **GIVEN** abc.gltf processed into BSN and def.bsn whose parent is abc.gltf, with default processors for gltf and bsn
- **WHEN** processing finishes
- **THEN** the processed def.bsn has no parent and nodes color red, name thing and position 456, read from the processed abc.gltf

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build whose nested loads during processing use the unprocessed reader
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-094 fails

### Requirement: HAS-095 Asset transformers

When an asset transformer runs, the Hearth asset module shall give it the loaded asset with its labeled sub-assets, let it get and mutate the root value and a labeled sub-asset by label or by asset id, insert a labeled sub-asset that replaces any sub-asset with the same label, replace the root value while keeping the labeled sub-assets, and replace its labeled sub-assets with those of another transformed asset, and pass the returned asset with its labeled sub-assets to the saver.

Source: Bevy v0.20.1 `crates/bevy_asset/src/transformer.rs:75`, `crates/bevy_asset/src/transformer.rs:117`, `crates/bevy_asset/src/transformer.rs:148`, `crates/bevy_asset/src/transformer.rs:202`, `crates/bevy_asset/src/transformer.rs:88`, `crates/bevy_asset/src/transformer.rs:98`, `crates/bevy_asset/src/processor/process.rs:207`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the identity transformer and a loaded asset with label x
- **WHEN** it transforms the asset
- **THEN** the result equals the input and still has label x

#### Scenario: Insert replaces

- **GIVEN** a transformed asset with label x
- **WHEN** a sub-asset is inserted under label x with a new handle
- **THEN** label x resolves to the new sub-asset, the old handle id no longer resolves and the label count is unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops labeled sub-assets
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-095 fails

### Requirement: HAS-096 Asset savers

When an asset is saved with save_using_saver, the Hearth asset module shall give the saver the asset with its labeled sub-assets and their handles, write and flush the bytes it produces at the path through the unprocessed writer of the path source, write a meta file whose load action names the saver output loader by full type path with the loader settings the saver returned, and return a missing source, missing writer, writer or saver error for a failed save.

Source: Bevy v0.20.1 `crates/bevy_asset/src/saver.rs:35`, `crates/bevy_asset/src/saver.rs:533`, `crates/bevy_asset/src/saver.rs:552`, `crates/bevy_asset/src/saver.rs:565`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `builds_saved_asset_for_new_asset` (crates/bevy_asset/src/saver.rs:638).

#### Scenario: Acceptance

- **GIVEN** CoolTextSaver and a CoolText with text wassup and sub-assets hiya, goodbye and idk
- **WHEN** it is saved to some/target/path.cool.ron with save_using_saver and then loaded
- **THEN** the written meta names the CoolTextLoader output loader and the loaded asset has sub texts that, sorted, are goodbye, hiya and idk

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that writes no meta
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-096 fails

### Requirement: HAS-097 Saved asset builder

When a saved asset is built from an asset and labeled sub-assets added with new or existing handles, the Hearth asset module shall hold exactly one sub-asset per added label, reserve each new handle for the builder path with its label replaced by the added label, let a later addition under the same label replace the earlier one, and resolve each label and asset id to its sub-asset.

Source: Bevy v0.20.1 `crates/bevy_asset/src/saver.rs:367`, `crates/bevy_asset/src/saver.rs:388`, `crates/bevy_asset/src/saver.rs:457`, `crates/bevy_asset/src/saver.rs:486`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `builds_saved_asset_for_new_asset` (crates/bevy_asset/src/saver.rs:638), `builds_saved_asset_for_existing_asset` (crates/bevy_asset/src/saver.rs:719).

#### Scenario: Acceptance

- **GIVEN** a builder with sub-assets labeled hiya, goodbye and idk
- **WHEN** it is built
- **THEN** its labels, sorted, are goodbye, hiya and idk

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops the last added label
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-097 fails
