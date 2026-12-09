# Hearth assets: Asset paths

## ADDED Requirements

### Requirement: HAS-029 Asset path parsing

When an asset path string is parsed, the Hearth asset module shall take the text before the first :// as the source, the text after the first # as the label, and the rest as the path.

Source: Bevy v0.20.1 `crates/bevy_asset/src/path.rs:100`, `crates/bevy_asset/src/path.rs:111`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `parse_asset_path` (crates/bevy_asset/src/path.rs:720).

#### Scenario: Acceptance

- **GIVEN** the strings a/b.test, http://a/b.test and http://localhost:80/b.test#Label
- **WHEN** they are parsed
- **THEN** the source, path and label parts match the Bevy test parse_asset_path

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that splits at the last :// instead of the first
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-029 fails

### Requirement: HAS-030 Asset path syntax errors

If an asset path string has a # inside its source, a :// inside its label, an empty source before :// or an empty label after #, then the Hearth asset module shall reject it with the error InvalidSourceSyntax, InvalidLabelSyntax, MissingSource or MissingLabel respectively.

Source: Bevy v0.20.1 `crates/bevy_asset/src/path.rs:84`, `crates/bevy_asset/src/path.rs:771`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `test_serialize` (crates/bevy_asset/src/path.rs:771).

#### Scenario: Acceptance

- **GIVEN** the strings bad#source://file.test, source://file.test#bad://label, ://file.test and file.test#
- **WHEN** each is parsed with the fallible parser
- **THEN** the four errors are returned in that order and deserialising a/b.test# fails

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that accepts an empty label
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-030 fails

### Requirement: HAS-031 Asset path label and source editing

When the label or source of an asset path is replaced, removed or taken, the Hearth asset module shall return a path that keeps every other part unchanged.

Source: Bevy v0.20.1 `crates/bevy_asset/src/path.rs:273`, `crates/bevy_asset/src/path.rs:307`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `test_with_source` (crates/bevy_asset/src/path.rs:795), `test_without_label` (crates/bevy_asset/src/path.rs:801).

#### Scenario: Acceptance

- **GIVEN** the path http://a#Foo
- **WHEN** its source is set to ftp and, separately, its label is removed
- **THEN** the results are ftp://a#Foo and http://a

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops the label when the source is replaced
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-031 fails

### Requirement: HAS-032 Asset path parent

When the parent of an asset path is requested, the Hearth asset module shall drop the label and the last path segment, keep the source, and return no parent for a path with no segment left.

Source: Bevy v0.20.1 `crates/bevy_asset/src/path.rs:316`, `crates/bevy_asset/src/path.rs:777`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `test_parent` (crates/bevy_asset/src/path.rs:777).

#### Scenario: Acceptance

- **GIVEN** the paths a/b.test and http://a#Foo
- **WHEN** parents are taken repeatedly
- **THEN** a/b.test gives a, then the empty path, then none, and http://a#Foo gives http:// and then none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps the label on the parent
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-032 fails

### Requirement: HAS-033 Asset path resolution

When a path is resolved against a base asset path, the Hearth asset module shall replace only the label for a label-only path, root a path that starts with / at the base source, keep a path that names its own source, join a path that starts with ./ or ../ to the base directory, join any other path to the full base path, and then remove . segments and each .. segment that has a preceding segment.

Source: Bevy v0.20.1 `crates/bevy_asset/src/path.rs:373`, `crates/bevy_asset/src/path.rs:433`, `crates/bevy_asset/src/path.rs:1220`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `test_resolve_full` (crates/bevy_asset/src/path.rs:807), `test_resolve_implicit_relative` (crates/bevy_asset/src/path.rs:845), `test_resolve_explicit_relative` (crates/bevy_asset/src/path.rs:883), `test_resolve_trailing_slash` (crates/bevy_asset/src/path.rs:921), `test_resolve_canonicalize` (crates/bevy_asset/src/path.rs:959), `test_resolve_canonicalize_base` (crates/bevy_asset/src/path.rs:1013), `test_resolve_canonicalize_with_source` (crates/bevy_asset/src/path.rs:1067), `test_resolve_absolute` (crates/bevy_asset/src/path.rs:1121), `test_resolve_asset_source` (crates/bevy_asset/src/path.rs:1159), `test_resolve_label` (crates/bevy_asset/src/path.rs:1198), `test_resolve_insufficient_elements` (crates/bevy_asset/src/path.rs:1220), `resolve_relative_to_external_path` (crates/bevy_asset/src/path.rs:1255).

#### Scenario: Acceptance

- **GIVEN** the base path alice/bob#carol
- **WHEN** #dave, /martin/stephan, ./martin/stephan/..#dave and ../../joe/next are resolved against it
- **THEN** the results are alice/bob#dave, martin/stephan, alice/bob/martin#dave and joe/next

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps . segments
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-033 fails

### Requirement: HAS-034 Embedded path resolution

When a path is resolved for embedding against a base asset path, the Hearth asset module shall resolve a plain relative path against the directory that contains the base path rather than against the full base path.

Source: Bevy v0.20.1 `crates/bevy_asset/src/path.rs:410`, `crates/bevy_asset/src/path.rs:1242`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `resolve_embed_relative_to_external_path` (crates/bevy_asset/src/path.rs:1242).

#### Scenario: Acceptance

- **GIVEN** the base path ../../a/b.gltf
- **WHEN** c.bin is resolved for embedding
- **THEN** the result is ../../a/c.bin

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns ../../a/b.gltf/c.bin
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-034 fails

### Requirement: HAS-035 Asset path extensions

When the extension of an asset path is requested, the Hearth asset module shall return the text after the first dot of the file name as the full extension and the text after the last dot as the extension, ignoring any query string and label and returning none for a file name without a dot.

Source: Bevy v0.20.1 `crates/bevy_asset/src/path.rs:506`, `crates/bevy_asset/src/path.rs:525`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `test_get_full_extension` (crates/bevy_asset/src/path.rs:1268), `test_get_extension` (crates/bevy_asset/src/path.rs:1283).

#### Scenario: Acceptance

- **GIVEN** the paths http://a.tar.bz2?foo=bar#Baz and http://a#Foo
- **WHEN** their extensions are requested
- **THEN** the first gives tar.bz2 and bz2 and the second gives none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps the query string in the extension
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-035 fails

### Requirement: HAS-036 Unapproved path classification

The Hearth asset module shall classify an asset path as unapproved for a path that is absolute, has a root or prefix, or has a .. segment that would leave the source root.

Source: Bevy v0.20.1 `crates/bevy_asset/src/path.rs:569`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the paths ../a.png, a/../../b.png, /a.png and a/../b.png
- **WHEN** each is classified
- **THEN** the first three are unapproved and the last is approved

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that approves ../a.png
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-036 fails
