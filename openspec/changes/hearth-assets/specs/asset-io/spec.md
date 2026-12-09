# Hearth assets: Asset I/O and sources

## ADDED Requirements

### Requirement: HAS-037 Asset reader contract

The Hearth asset module shall give each asset reader operations to read an asset, read its meta file, read its meta bytes, list a directory and report whether a path is a directory, returning NotFound with the path for a missing file, Io for I/O failures, HttpError with the code for unhandled HTTP status codes, and a not seekable error for a reader without seek support.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/mod.rs:50`, `crates/bevy_asset/src/io/mod.rs:195`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a memory reader with no file x.png
- **WHEN** x.png and its meta file are read
- **THEN** both reads return NotFound with the requested path

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns an empty reader for a missing file
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-037 fails

### Requirement: HAS-038 Asset writer contract

When an asset writer writes, removes or renames an asset or its meta file or creates or removes a directory, the Hearth asset module shall apply that change to the storage of the source and report failures as asset writer errors.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/mod.rs:323`, `crates/bevy_asset/src/io/mod.rs:337`.

Bridge ops: none (host-free); bridge gaps: BG-12 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a memory writer
- **WHEN** a file is written, renamed and removed
- **THEN** the reader sees the file under the new path and then sees no file

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build whose rename keeps the old path
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-038 fails

### Requirement: HAS-039 Source change events and watchers

While a source watcher is alive, the Hearth asset module shall report added, modified, removed and renamed assets, meta files and folders of that source as asset source events.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/mod.rs:566`, `crates/bevy_asset/src/io/mod.rs:607`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a watched memory source
- **WHEN** an asset is added and then modified
- **THEN** an added event and a modified event for that path are received

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reports modifications as additions
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-039 fails

### Requirement: HAS-040 In-memory byte readers

When bytes are read through the vector reader or the slice reader, the Hearth asset module shall return the bytes in order and support seeking from the start, from the end and from the current position.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/mod.rs:610`, `crates/bevy_asset/src/io/mod.rs:664`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a vector reader over the bytes 0 to 9
- **WHEN** it seeks 3 bytes from the end and reads 3 bytes
- **THEN** the bytes read are 7, 8 and 9

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the seek origin
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-040 fails

### Requirement: HAS-041 Meta file path

The Hearth asset module shall locate the meta file of an asset by appending .meta to the full asset file name.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/mod.rs:806`, `crates/bevy_asset/src/io/mod.rs:814`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `get_meta_path_no_extension` (crates/bevy_asset/src/io/mod.rs:806), `get_meta_path_with_extension` (crates/bevy_asset/src/io/mod.rs:814).

#### Scenario: Acceptance

- **GIVEN** the paths foo and foo.bar
- **WHEN** their meta paths are computed
- **THEN** they are foo.meta and foo.bar.meta

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that replaces the extension with .meta
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-041 fails

### Requirement: HAS-042 Asset source ids

The Hearth asset module shall identify an asset source either as the default source with no name or as a named source.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/source.rs:24`, `crates/bevy_asset/src/io/source.rs:43`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a source id built from no name and one built from the name custom
- **WHEN** their names are read
- **THEN** the first has no name and the second is named custom

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that names the default source default
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-042 fails

### Requirement: HAS-043 Asset source builders

When an asset source is built, the Hearth asset module shall create its reader and its optional writer, processed reader and processed writer from the registered builder functions, create watchers only for a build with watching on, and log the configured watch warning for a watched source without a watcher.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/source.rs:119`, `crates/bevy_asset/src/io/source.rs:170`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a builder with a reader, a processed reader and a watch warning but no watcher
- **WHEN** it is built with watching on
- **THEN** the source has both readers, no writer, and the warning is logged once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that creates watchers with watching off
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-043 fails

### Requirement: HAS-044 Asset source collection

The Hearth asset module shall return the source registered for a source id with its reader and its optional writer, processed reader and processed writer, and return the matching missing source, missing writer, missing processed reader or missing processed writer error for a source id that has none.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/source.rs:600`, `crates/bevy_asset/src/io/source.rs:653`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a source collection with only the default source and no writers
- **WHEN** source custom and the default writer are requested
- **THEN** a missing source error and a missing writer error are returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that falls back to the default source for unknown names
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-044 fails

### Requirement: HAS-045 Default source on native

Where the target is native, the Hearth asset module shall make the default source read and write files under the base path joined with the asset folder, taking as base path BEVY_ASSET_ROOT, else CARGO_MANIFEST_DIR, else the directory of the executable.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/source.rs:303`, `crates/bevy_asset/src/io/source.rs:475`, `crates/bevy_asset/src/io/file/mod.rs:25`.

Bridge ops: none (host-free); bridge gaps: BG-08, BG-12 (groups and gaps are defined in design.md).

Target: native only.

#### Scenario: Acceptance

- **GIVEN** a native app with BEVY_ASSET_ROOT set to a temporary directory holding assets/a.txt
- **WHEN** a.txt is read from the default source
- **THEN** the bytes of that file are returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reads relative to the working directory
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-045 fails

### Requirement: HAS-046 Default source on wasm-gc

Where the target is wasm-gc, the Hearth asset module shall make the default source read assets over HTTP relative to the asset folder, give it no writer, and report the watch warning Web does not currently support watching assets.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/source.rs:505`, `crates/bevy_asset/src/io/wasm.rs:32`, `crates/bevy_asset/src/io/wasm.rs:115`.

Bridge ops: OP-LIFE; bridge gaps: BG-01 (groups and gaps are defined in design.md).

Target: wasm-gc only; the native default source is a separate requirement.

#### Scenario: Acceptance

- **GIVEN** a wasm-gc app whose page serves assets/a.txt
- **WHEN** a.txt is read from the default source and watching is requested
- **THEN** the bytes are returned, no writer exists and the stated warning is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reports a writer on wasm-gc
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-046 fails

### Requirement: HAS-047 HTTP reader status mapping

When the HTTP asset reader receives a response, the Hearth asset module shall return the body for a success status, a NotFound error for status 403 or 404, and an HttpError carrying the status for any other status, after applying the configured request mapper to the URL.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/wasm.rs:48`, `crates/bevy_asset/src/io/wasm.rs:115`.

Bridge ops: OP-LIFE; bridge gaps: BG-01 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a reader with a request mapper that appends ?v=2 and a server that returns 404 for a.png and 500 for b.png
- **WHEN** both files are read
- **THEN** the requested URLs end in ?v=2, a.png gives NotFound and b.png gives HttpError 500

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that maps 403 to HttpError
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-047 fails

### Requirement: HAS-048 Default file watcher

Where the target is native and watching is on, the Hearth asset module shall watch the existing asset folder of the default source and send one source event per changed file after the debounce interval.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/source.rs:540`, `crates/bevy_asset/src/io/file/file_watcher.rs:27`.

Bridge ops: none (host-free); bridge gaps: BG-03 (groups and gaps are defined in design.md).

Target: native only; Bevy does not watch on wasm32 and reports the warning of the wasm-gc default source requirement.

#### Scenario: Acceptance

- **GIVEN** a native app with watching on and an assets folder
- **WHEN** a file in that folder is modified
- **THEN** a modified source event for that path arrives once after the debounce interval

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that sends one event per raw file system notification
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-048 fails

### Requirement: HAS-049 In-memory directory

The Hearth asset module shall provide an in-memory directory tree that stores asset bytes and meta bytes per path, creates intermediate directories on insert, returns stored data with its path, removes assets, meta files and directories, and serves as a reader and a writer source.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/memory.rs:41`, `crates/bevy_asset/src/io/memory.rs:623`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `memory_dir` (crates/bevy_asset/src/io/memory.rs:623).

#### Scenario: Acceptance

- **GIVEN** an empty memory directory
- **WHEN** a/b.txt is inserted with meta bytes and read back
- **THEN** the asset and meta data report path a/b.txt and the inserted bytes

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that stores meta bytes under the asset path
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-049 fails

### Requirement: HAS-050 Gated reader

When a gated reader is asked to read a path, the Hearth asset module shall hold the read until the gate opener opens that path once for each read.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/gated.rs:11`, `crates/bevy_asset/src/io/gated.rs:33`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a gated memory reader for a.txt
- **WHEN** a read starts and then the gate for a.txt is opened
- **THEN** the read completes only after the gate opens

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the gate
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-050 fails

### Requirement: HAS-051 Processor-gated reads

While the asset processor is running, the Hearth asset module shall make reads of a processed asset wait until that path is processed and hold the transaction lock of that path until the returned reader is dropped.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/processor_gated.rs:122`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a processor processing a.txt
- **WHEN** the processed a.txt is read before processing finishes
- **THEN** the read completes after processing and a reprocess of a.txt waits for the reader to drop

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns stale processed bytes
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-051 fails

### Requirement: HAS-052 Web asset sources

When the web asset plugin is added before the asset plugin, the Hearth asset module shall register asset sources named http and https that read the URL formed from the scheme and the asset path and read meta files from that URL with .meta appended, and log a security warning for a plugin whose warning is not silenced.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/web.rs:62`, `crates/bevy_asset/src/io/web.rs:96`.

Bridge ops: OP-LIFE; bridge gaps: BG-01, BG-04 (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `make_http_uri` (crates/bevy_asset/src/io/web.rs:283), `make_https_uri` (crates/bevy_asset/src/io/web.rs:294), `make_http_meta_uri` (crates/bevy_asset/src/io/web.rs:305), `make_https_meta_uri` (crates/bevy_asset/src/io/web.rs:316), `make_https_without_extension_meta_uri` (crates/bevy_asset/src/io/web.rs:327).

#### Scenario: Acceptance

- **GIVEN** the web asset plugin with the warning not silenced
- **WHEN** https://example.com/favicon is requested with its meta file
- **THEN** the URLs are https://example.com/favicon and https://example.com/favicon.meta and the warning is logged once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that requests favicon.png.meta for favicon
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-052 fails

### Requirement: HAS-053 Web asset cache

Where the target is native and the web asset cache is on, the Hearth asset module shall store downloaded web assets in the .web-asset-cache folder under a file named by the hash of the URL and serve later reads of that URL from the cached file.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/web.rs:238`, `crates/bevy_asset/src/io/web.rs:246`, `crates/bevy_asset/src/io/web.rs:264`.

Bridge ops: none (host-free); bridge gaps: BG-04 (groups and gaps are defined in design.md).

Target: native only; Bevy compiles the cache out on wasm32.

#### Scenario: Acceptance

- **GIVEN** a native app with the cache on and a reachable URL
- **WHEN** the URL is read twice and the server is stopped before the second read
- **THEN** the second read returns the cached bytes

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that never reads the cache
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-053 fails

### Requirement: HAS-054 Embedded asset registry

The Hearth asset module shall provide an embedded asset source named embedded whose registry inserts and removes asset and meta bytes by path and registers that source before the asset server is built.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/embedded/mod.rs:31`, `crates/bevy_asset/src/io/embedded/mod.rs:545`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `remove_embedded_asset` (crates/bevy_asset/src/io/embedded/mod.rs:545).

#### Scenario: Acceptance

- **GIVEN** an embedded registry with one inserted asset
- **WHEN** the asset is removed twice
- **THEN** the first removal returns the asset and the second returns none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build whose removal leaves the asset readable
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-054 fails

### Requirement: HAS-055 Embedded asset paths

When an embedded asset path is computed from a crate name, a source folder, the calling source file and an asset path, the Hearth asset module shall return the crate name joined with the folders of the calling file below the last occurrence of the source folder and the asset path, and fail for a calling file that does not contain the source folder.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/embedded/mod.rs:252`, `crates/bevy_asset/src/io/embedded/mod.rs:447`, `crates/bevy_asset/src/io/embedded/mod.rs:533`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `embedded_asset_path_from_local_crate` (crates/bevy_asset/src/io/embedded/mod.rs:447), `embedded_asset_path_from_local_crate_blank_src_path_questionable` (crates/bevy_asset/src/io/embedded/mod.rs:460), `embedded_asset_path_from_local_crate_bad_src` (crates/bevy_asset/src/io/embedded/mod.rs:472), `embedded_asset_path_from_local_example_crate` (crates/bevy_asset/src/io/embedded/mod.rs:482), `embedded_asset_path_from_external_crate` (crates/bevy_asset/src/io/embedded/mod.rs:495), `embedded_asset_path_from_external_crate_root_src_path` (crates/bevy_asset/src/io/embedded/mod.rs:506), `embedded_asset_path_from_external_crate_extraneous_beginning_slashes` (crates/bevy_asset/src/io/embedded/mod.rs:520), `embedded_asset_path_from_external_crate_is_ambiguous` (crates/bevy_asset/src/io/embedded/mod.rs:533).

#### Scenario: Acceptance

- **GIVEN** crate my_crate, folder src, file /path/to/crate/src/foo/plugin.rs and asset the/asset.png
- **WHEN** the embedded path is computed
- **THEN** it is my_crate/foo/the/asset.png

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps the src folder in the result
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-055 fails

### Requirement: HAS-056 Embedded asset watching

Where the target is native and embedded watching is on, the Hearth asset module shall map each embedded asset to its source file path and reload the embedded bytes from that file after it changes.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/embedded/mod.rs:370`, `crates/bevy_asset/src/io/embedded/embedded_watcher.rs:22`.

Bridge ops: none (host-free); bridge gaps: BG-03 (groups and gaps are defined in design.md).

Target: native only.

#### Scenario: Acceptance

- **GIVEN** an embedded asset with a watched source file
- **WHEN** the source file is edited
- **THEN** the embedded registry holds the new bytes and a modified event is sent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps the compiled-in bytes
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-056 fails
