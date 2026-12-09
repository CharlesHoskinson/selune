# Hearth assets: Asset I/O and sources

## ADDED Requirements

### Requirement: HAS-037 Asset reader contract

The Hearth asset module shall give each asset reader operations to read an asset, read its meta file, read its meta bytes, list a directory and report whether a path is a directory, returning NotFound with the missing path for a missing file, Io for I/O failures, HttpError with the code for unhandled HTTP status codes, and a not seekable error for a reader without seek support.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/mod.rs:50`, `crates/bevy_asset/src/io/mod.rs:81`, `crates/bevy_asset/src/io/mod.rs:144`, `crates/bevy_asset/src/io/mod.rs:158`, `crates/bevy_asset/src/io/mod.rs:195`, `crates/bevy_asset/src/io/mod.rs:232`, `crates/bevy_asset/src/io/memory.rs:402`, `crates/bevy_asset/src/io/memory.rs:412`.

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

When an asset writer writes, removes or renames an asset or its meta file or creates, removes or empties a directory, the Hearth asset module shall apply that change to the storage of the source, store written bytes on flush or close, and report failures as Io asset writer errors.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/mod.rs:323`, `crates/bevy_asset/src/io/mod.rs:337`, `crates/bevy_asset/src/io/mod.rs:396`, `crates/bevy_asset/src/io/memory.rs:464`, `crates/bevy_asset/src/io/memory.rs:508`, `crates/bevy_asset/src/io/memory.rs:523`.

Bridge ops: none (host-free); bridge gaps: BG-12 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a memory writer
- **WHEN** a.txt is written with its bytes flushed, renamed to b.txt, removed, and then removed again
- **THEN** the reader sees the bytes under b.txt and none under a.txt, then finds no b.txt, and the second removal fails with an Io NotFound error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build whose rename keeps the old path
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-038 fails

### Requirement: HAS-039 Source change events and watchers

While a watcher built for a source is alive, the Hearth asset module shall deliver its added, modified, removed and renamed asset and meta events, its added, removed and renamed folder events and its removed events of unknown type to the event receiver of that source.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/mod.rs:566`, `crates/bevy_asset/src/io/source.rs:196`, `crates/bevy_asset/src/io/file/file_watcher.rs:107`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a source built with watching on whose watcher function sends on the given sender
- **WHEN** the watcher sends an added asset event for a.txt and then a modified asset event for a.txt
- **THEN** the event receiver of the source yields the added event and then the modified event for a.txt

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reports modifications as additions
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-039 fails

### Requirement: HAS-040 In-memory byte readers

When bytes are read through the vector reader or the slice reader, the Hearth asset module shall return the remaining bytes in order, seek from the start, the end or the current position to any target position that is not negative, including past the end where reads return no bytes, and return an invalid input error for a seek before the start, a start offset above the largest signed 64-bit value or a target position that overflows.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/mod.rs:610`, `crates/bevy_asset/src/io/mod.rs:664`, `crates/bevy_asset/src/io/mod.rs:713`, `crates/bevy_asset/src/io/mod.rs:724`, `crates/bevy_asset/src/io/mod.rs:757`.

Deviation from Bevy v0.20.1: Bevy adds the seek origin and offset with unchecked signed 64-bit addition, which panics on overflow in debug builds (for example a seek of the largest signed 64-bit offset from the end of a non-empty reader) and wraps to an invalid input error in release builds, citing `crates/bevy_asset/src/io/mod.rs:746`. Hearth returns the invalid input error in every build (Q5-rule).

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a vector reader over the bytes 0 to 9
- **WHEN** it seeks 3 bytes from the end and reads 3 bytes, then seeks 11 bytes back from the current position
- **THEN** the bytes read are 7, 8 and 9 and the second seek fails with an invalid input error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the seek origin
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-040 fails

### Requirement: HAS-041 Meta file path

The Hearth asset module shall locate the meta file of an asset by appending .meta to the full asset file name, except that a file name ending in a dot has that dot replaced, so foo. gives foo.meta.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/mod.rs:777`, `crates/bevy_asset/src/io/mod.rs:806`, `crates/bevy_asset/src/io/mod.rs:814`.

Known Bevy quirk (copied): the doc comment says get_meta_path appends .meta, but an empty extension is replaced, so a trailing-dot file name foo. becomes foo.meta rather than foo..meta, citing `crates/bevy_asset/src/io/mod.rs:774`, `crates/bevy_asset/src/io/mod.rs:779`, `crates/bevy_asset/src/io/mod.rs:784`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `get_meta_path_no_extension` (crates/bevy_asset/src/io/mod.rs:806), `get_meta_path_with_extension` (crates/bevy_asset/src/io/mod.rs:814).

#### Scenario: Acceptance

- **GIVEN** the paths foo, foo.bar and foo.
- **WHEN** their meta paths are computed
- **THEN** they are foo.meta, foo.bar.meta and foo.meta

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that replaces the extension with .meta
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-041 fails

### Requirement: HAS-042 Asset source ids

The Hearth asset module shall identify an asset source either as the default source with no name or as a named source.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/source.rs:43`, `crates/bevy_asset/src/io/source.rs:52`, `crates/bevy_asset/src/io/source.rs:111`.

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

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/source.rs:170`, `crates/bevy_asset/src/io/source.rs:196`, `crates/bevy_asset/src/io/source.rs:211`.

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

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/source.rs:600`, `crates/bevy_asset/src/io/source.rs:422`, `crates/bevy_asset/src/io/source.rs:430`, `crates/bevy_asset/src/io/source.rs:447`.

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

Where the target is native and not Android, the Hearth asset module shall make the default source read and write files under the base path joined with the asset folder, taking as base path BEVY_ASSET_ROOT, else CARGO_MANIFEST_DIR, else the directory of the executable.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/source.rs:303`, `crates/bevy_asset/src/io/source.rs:479`, `crates/bevy_asset/src/io/source.rs:494`, `crates/bevy_asset/src/io/file/mod.rs:25`.

Bridge ops: none (host-free); bridge gaps: BG-08, BG-12 (groups and gaps are defined in design.md).

Target: native only; Android uses its own reader and has no default writer.

#### Scenario: Acceptance

- **GIVEN** a native app with BEVY_ASSET_ROOT set to a temporary directory holding assets/a.txt
- **WHEN** a.txt is read from the default source
- **THEN** the bytes of that file are returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reads relative to the working directory
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-045 fails

### Requirement: HAS-046 Default source on wasm-gc

Where the target is wasm-gc, the Hearth asset module shall make the default source read assets over HTTP relative to the asset folder, give it no writer, and, for a build with watching on, log that the source has no watcher with the watch warning Web does not currently support watching assets.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/source.rs:482`, `crates/bevy_asset/src/io/source.rs:499`, `crates/bevy_asset/src/io/source.rs:507`, `crates/bevy_asset/src/io/source.rs:205`, `crates/bevy_asset/src/io/wasm.rs:122`.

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

When the wasm-gc HTTP asset reader fetches a path, the Hearth asset module shall apply the configured request mapper to the path and return the body for status 200, NotFound with the mapped path for status 403 or 404, and HttpError carrying the status for any other status.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/wasm.rs:72`, `crates/bevy_asset/src/io/wasm.rs:100`, `crates/bevy_asset/src/io/wasm.rs:115`.

Bridge ops: OP-LIFE; bridge gaps: BG-01 (groups and gaps are defined in design.md).

Target: wasm-gc only; the native web reader maps only 404 to NotFound.

#### Scenario: Acceptance

- **GIVEN** a reader for the asset folder with a request mapper that appends ?v=2 and a server that returns 404 for a.png and 500 for b.png
- **WHEN** both files are read
- **THEN** the requested paths are assets/a.png?v=2 and assets/b.png?v=2, a.png gives NotFound with assets/a.png?v=2 and b.png gives HttpError 500

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that maps 403 to HttpError
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-047 fails

### Requirement: HAS-048 Default file watcher

Where the target is native and not Android and the file_watcher feature and watching are on, the Hearth asset module shall watch the existing asset folder of the default source, warn and build no watcher for a missing folder, and send source events from batches debounced over 300 ms, dropping an event equal to the one sent just before it in the same batch.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/source.rs:308`, `crates/bevy_asset/src/io/source.rs:546`, `crates/bevy_asset/src/io/source.rs:565`, `crates/bevy_asset/src/io/file/file_watcher.rs:88`, `crates/bevy_asset/src/io/file/file_watcher.rs:259`, `crates/bevy_asset/src/io/file/file_watcher.rs:266`.

Bridge ops: none (host-free); bridge gaps: BG-03 (groups and gaps are defined in design.md).

Target: native only; Bevy rejects the file_watcher feature on wasm32 with a compile error (`crates/bevy_asset/src/io/mod.rs:6`), does not watch there and reports the warning of the wasm-gc default source requirement.

#### Scenario: Acceptance

- **GIVEN** a native app with the file_watcher feature, watching on and an assets folder
- **WHEN** a file in that folder is written twice within 300 ms
- **THEN** modified asset events for that path arrive only after the debounce interval and no event in the batch repeats the event sent just before it

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that sends one event per raw file system notification
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-048 fails

### Requirement: HAS-049 In-memory directory

The Hearth asset module shall provide an in-memory directory tree that stores asset bytes and meta bytes per path, creates intermediate directories on insert, returns stored data with its path, removes assets, meta files and directories, and serves as a reader and a writer source.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/memory.rs:70`, `crates/bevy_asset/src/io/memory.rs:147`, `crates/bevy_asset/src/io/memory.rs:401`, `crates/bevy_asset/src/io/memory.rs:486`, `crates/bevy_asset/src/io/memory.rs:623`.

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

Where the build is a test build, when the test-support gated reader is asked to read an asset at a path, the Hearth asset module shall hold the read until the gate opener has opened that path, consume one opening per read, keep openings made before the read, and pass meta and directory requests to the wrapped reader without gating.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/mod.rs:25`, `crates/bevy_asset/src/io/gated.rs:33`, `crates/bevy_asset/src/io/gated.rs:58`, `crates/bevy_asset/src/io/gated.rs:71`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a gated memory reader holding a.txt and its meta
- **WHEN** a read of a.txt starts and then the gate for a.txt is opened, and the meta of a.txt is read with no gate opened
- **THEN** the asset read completes only after the gate opens and the meta read completes at once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the gate
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-050 fails

### Requirement: HAS-051 Processor-gated reads

While the asset processor gates the processed readers, the Hearth asset module shall make asset and meta reads of a path wait until that path is processed, return NotFound for a path whose processing failed or that does not exist, hold the transaction lock of that path until the returned reader is dropped, and make directory listing and is-directory requests wait until all processing finishes.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/processor_gated.rs:49`, `crates/bevy_asset/src/io/processor_gated.rs:72`, `crates/bevy_asset/src/io/processor_gated.rs:95`, `crates/bevy_asset/src/io/processor_gated.rs:109`, `crates/bevy_asset/src/io/processor_gated.rs:122`, `crates/bevy_asset/src/processor/mod.rs:166`, `crates/bevy_asset/src/processor/mod.rs:1158`, `crates/bevy_asset/src/processor/mod.rs:1431`, `crates/bevy_asset/src/processor/mod.rs:1449`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a processor processing a.txt with gated processed readers
- **WHEN** the processed a.txt is read before processing finishes and b.txt, which does not exist, is read
- **THEN** the a.txt read completes after processing, a reprocess of a.txt waits for that reader to drop, and b.txt gives NotFound

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns stale processed bytes
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-051 fails

### Requirement: HAS-052 Web asset sources

When the web asset plugin is built, the Hearth asset module shall log a security warning for a plugin whose warning is not silenced, log an ordering warning for an asset plugin added before it, and register sources named http and https, each where its feature is on, whose readers read the URL formed from the scheme and the asset path and read meta files from that URL with .meta appended, with native reads returning NotFound with the URL for status 404 and HttpError for any other status of 400 or more, and wasm-gc reads returning NotFound for status 403 or 404 and HttpError for any other status than 200.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/web.rs:68`, `crates/bevy_asset/src/io/web.rs:102`, `crates/bevy_asset/src/io/web.rs:111`, `crates/bevy_asset/src/io/web.rs:117`, `crates/bevy_asset/src/io/web.rs:180`, `crates/bevy_asset/src/io/web.rs:198`.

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

Where the target is native and the web_asset_cache feature is on, the Hearth asset module shall save each successfully downloaded web asset in the .web-asset-cache folder of the working directory under a file named by the hex hash of the URL and serve every later read of that URL from that file without invalidation, and fail with an Io error a read whose downloaded bytes cannot be written to the cache.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/web.rs:145`, `crates/bevy_asset/src/io/web.rs:175`, `crates/bevy_asset/src/io/web.rs:240`, `crates/bevy_asset/src/io/web.rs:246`, `crates/bevy_asset/src/io/web.rs:264`.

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

The Hearth asset module shall provide an embedded asset source named embedded whose registry inserts asset and meta bytes under an embedded asset path and removes the asset stored under the given embedded asset path, and register that source, with memory readers over the registry as its reader and processed reader, before the asset sources are built.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/embedded/mod.rs:50`, `crates/bevy_asset/src/io/embedded/mod.rs:95`, `crates/bevy_asset/src/io/embedded/mod.rs:100`, `crates/bevy_asset/src/lib.rs:364`, `crates/bevy_asset/src/io/embedded/mod.rs:545`.

Known Bevy quirk (copied): the doc comment of remove_asset says it removes the asset inserted with the given full source path, but the code removes the entry keyed by that path as an embedded asset path; the embedded_asset macro passes an empty full path when embedded_watcher is off, so the documented lookup has no data to use, citing `crates/bevy_asset/src/io/embedded/mod.rs:92`, `crates/bevy_asset/src/io/embedded/mod.rs:96`, `crates/bevy_asset/src/io/embedded/mod.rs:363`, `crates/bevy_asset/src/io/embedded/mod.rs:382`.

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

When an embedded asset path is computed from a crate name, a source folder, the calling source file and an asset path, the Hearth asset module shall return the crate name joined with the folders of the calling file below the last occurrence of the source folder and the asset path, after replacing backslashes in the calling file path with slashes on targets other than Windows, and panic with the message Failed to find src_prefix for a calling file that does not contain the source folder.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/embedded/mod.rs:252`, `crates/bevy_asset/src/io/embedded/mod.rs:258`, `crates/bevy_asset/src/io/embedded/mod.rs:266`, `crates/bevy_asset/src/io/embedded/mod.rs:447`, `crates/bevy_asset/src/io/embedded/mod.rs:533`.

Known Bevy quirk (copied): on targets other than Windows every backslash in the calling file path becomes a slash, a workaround for issue 14246 that breaks Linux and macOS paths containing a backslash, citing `crates/bevy_asset/src/io/embedded/mod.rs:259`; a calling file below a folder named like the source folder inside the crate source folder is ambiguous and resolves to the innermost match, which the Bevy test notes should really keep the inner src, citing `crates/bevy_asset/src/io/embedded/mod.rs:540`.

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

Where the target is native and the embedded_watcher feature and watching are on, the Hearth asset module shall map each embedded asset to the absolute path of its source file, watch the base path, and after a debounced modification of a mapped file under it, replace the embedded bytes with the contents of a readable file and send a modified asset event for the embedded path, forwarding other events of mapped files with the embedded path and logging a not-supported warning for a mapped meta file whose change is then handled as an asset change.

Source: Bevy v0.20.1 `crates/bevy_asset/src/io/embedded/mod.rs:370`, `crates/bevy_asset/src/io/embedded/mod.rs:124`, `crates/bevy_asset/src/io/embedded/mod.rs:136`, `crates/bevy_asset/src/io/embedded/embedded_watcher.rs:34`, `crates/bevy_asset/src/io/embedded/embedded_watcher.rs:65`, `crates/bevy_asset/src/io/embedded/embedded_watcher.rs:79`.

Known Bevy quirk (copied): after warning that meta file hot reloading is not supported, the handler reports a mapped meta file as an asset path, so a modified meta file overwrites the embedded asset bytes with the meta contents, citing `crates/bevy_asset/src/io/embedded/embedded_watcher.rs:74`, `crates/bevy_asset/src/io/embedded/embedded_watcher.rs:76`, `crates/bevy_asset/src/io/embedded/embedded_watcher.rs:89`.

Bridge ops: none (host-free); bridge gaps: BG-03 (groups and gaps are defined in design.md).

Target: native only; the embedded_watcher feature needs the file_watcher feature, which Bevy rejects on wasm32 with a compile error (`crates/bevy_asset/src/io/mod.rs:6`).

#### Scenario: Acceptance

- **GIVEN** an embedded asset with the embedded_watcher feature and watching on
- **WHEN** its source file is edited
- **THEN** after the 300 ms debounce the embedded registry holds the new bytes and a modified asset event for its embedded path is sent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps the compiled-in bytes
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-056 fails
