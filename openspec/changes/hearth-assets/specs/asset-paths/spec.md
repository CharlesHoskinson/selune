# Hearth assets: Asset paths

## ADDED Requirements

### Requirement: HAS-029 Asset path parsing

When an asset path string is parsed, the Hearth asset module shall take the text before the first :// as the source name, or the default source for a string without ://, the text after the last # as the label, and the text between them as the path.

Source: Bevy v0.20.1 `crates/bevy_asset/src/path.rs:125`, `crates/bevy_asset/src/path.rs:138`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `parse_asset_path` (crates/bevy_asset/src/path.rs:720).

#### Scenario: Acceptance

- **GIVEN** the strings a/b.test, http://a/b.test#Foo, localhost:80/b.test, http://localhost:80/b.test#Foo, s://x://y and a#b#c
- **WHEN** they are parsed
- **THEN** the parts match the Bevy test parse_asset_path for the first four, s://x://y has source s and path x://y, and a#b#c has path a#b and label c

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that splits at the last :// instead of the first
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-029 fails

### Requirement: HAS-030 Asset path syntax errors

If an asset path string has a # before its first ://, a :// inside its label, nothing before its first :// or nothing after its last #, then the Hearth asset module shall reject it with the error InvalidSourceSyntax, InvalidLabelSyntax, MissingSource or MissingLabel respectively, checked in that order.

Source: Bevy v0.20.1 `crates/bevy_asset/src/path.rs:84`, `crates/bevy_asset/src/path.rs:138`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `parse_asset_path` (crates/bevy_asset/src/path.rs:720), `test_serialize` (crates/bevy_asset/src/path.rs:771).

#### Scenario: Acceptance

- **GIVEN** the strings bad#source://file.test, source://file.test#bad://label, ://file.test and file.test#
- **WHEN** each is parsed with the fallible parser
- **THEN** the four errors are returned in that order and deserialising a/b.test# fails

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that accepts an empty label
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-030 fails

### Requirement: HAS-031 Asset path label and source editing

When the label or source of an asset path is replaced, a copy without its label is requested, or its label is removed or taken in place, the Hearth asset module shall change only that part and keep every other part unchanged, returning a new path for a replacement or a copy, editing the path in place for a removal or a take, and returning the old label, or none, from a take.

Source: Bevy v0.20.1 `crates/bevy_asset/src/path.rs:273`, `crates/bevy_asset/src/path.rs:283`, `crates/bevy_asset/src/path.rs:289`, `crates/bevy_asset/src/path.rs:296`, `crates/bevy_asset/src/path.rs:307`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `test_with_source` (crates/bevy_asset/src/path.rs:795), `test_without_label` (crates/bevy_asset/src/path.rs:801).

#### Scenario: Acceptance

- **GIVEN** the path http://a#Foo
- **WHEN** its source is set to ftp, a copy without its label is requested, and, separately, its label is taken in place
- **THEN** the results are ftp://a#Foo and http://a, and the take returns Foo and leaves the path as http://a

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops the label when the source is replaced
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-031 fails

### Requirement: HAS-032 Asset path parent

When the parent of an asset path is requested, the Hearth asset module shall drop the label and the last path segment, keep the source, and return no parent for a path with no segment left.

Source: Bevy v0.20.1 `crates/bevy_asset/src/path.rs:316`.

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

When a path is resolved against a base asset path, the Hearth asset module shall replace only the base label for a label-only path, and otherwise take the label of the resolved path, root a path that starts with / at the base source, root a path that names its own source at that source, append any other path, including ./ and ../ paths, to the full base path, and then remove . segments and each .. segment that has a preceding segment to remove, keeping the other .. segments, and resolve a string by first parsing it as an asset path, returning any parse error.

Source: Bevy v0.20.1 `crates/bevy_asset/src/path.rs:373`, `crates/bevy_asset/src/path.rs:433`, `crates/bevy_asset/src/path.rs:447`, `crates/bevy_asset/src/path.rs:488`, `crates/bevy_asset/src/path.rs:691`.

Deviation from Bevy v0.20.1: resolve_str and resolve_embed_str are documented to parse the string as an asset path and return an error if parsing fails (`crates/bevy_asset/src/path.rs:428`), but the code treats any string that starts with # as a label-only path without parsing it (`crates/bevy_asset/src/path.rs:493`), so # resolves to an empty label instead of MissingLabel and #a://b to label a://b instead of InvalidSourceSyntax; Hearth parses first, as documented (council rule Q5-rule: code contradicts its own documentation).

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `test_resolve_full` (crates/bevy_asset/src/path.rs:807), `test_resolve_implicit_relative` (crates/bevy_asset/src/path.rs:845), `test_resolve_explicit_relative` (crates/bevy_asset/src/path.rs:883), `test_resolve_trailing_slash` (crates/bevy_asset/src/path.rs:921), `test_resolve_canonicalize` (crates/bevy_asset/src/path.rs:959), `test_resolve_canonicalize_base` (crates/bevy_asset/src/path.rs:1013), `test_resolve_canonicalize_with_source` (crates/bevy_asset/src/path.rs:1067), `test_resolve_absolute` (crates/bevy_asset/src/path.rs:1121), `test_resolve_asset_source` (crates/bevy_asset/src/path.rs:1159), `test_resolve_label` (crates/bevy_asset/src/path.rs:1198), `test_resolve_insufficient_elements` (crates/bevy_asset/src/path.rs:1220), `resolve_relative_to_external_path` (crates/bevy_asset/src/path.rs:1255).

#### Scenario: Acceptance

- **GIVEN** the base path alice/bob#carol
- **WHEN** #dave, /martin/stephan, ./martin/stephan/..#dave, ../martin#dave and ../../joe/next are resolved against it
- **THEN** the results are alice/bob#dave, martin/stephan, alice/bob/martin#dave, alice/martin#dave and joe/next, and resolving the string # fails with MissingLabel

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that joins ./ and ../ paths to the base directory instead of the full base path
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-033 fails

### Requirement: HAS-034 Embedded path resolution

When a path is resolved for embedding against a base asset path, the Hearth asset module shall resolve it as for plain resolution except that a path without a leading /, without its own source and not label-only is appended to the base path after removing the last segment of a base path that does not end with /.

Source: Bevy v0.20.1 `crates/bevy_asset/src/path.rs:410`, `crates/bevy_asset/src/path.rs:443`, `crates/bevy_asset/src/path.rs:447`, `crates/bevy_asset/src/path.rs:455`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `resolve_embed_relative_to_external_path` (crates/bevy_asset/src/path.rs:1242), `test_resolve_trailing_slash` (crates/bevy_asset/src/path.rs:921), `test_resolve_insufficient_elements` (crates/bevy_asset/src/path.rs:1220).

#### Scenario: Acceptance

- **GIVEN** the base paths ../../a/b.gltf and alice/bob/
- **WHEN** c.bin is resolved for embedding against the first and ../martin#dave against the second
- **THEN** the results are ../../a/c.bin and alice/martin#dave

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns ../../a/b.gltf/c.bin
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-034 fails

### Requirement: HAS-035 Asset path extensions

When the extension of an asset path is requested, the Hearth asset module shall return as the full extension the text of the file name after its first dot up to any ?, and as the extension the part of the full extension after its last dot, or the whole full extension for a full extension without a dot, and return none for a path with no file name or a file name without a dot.

Source: Bevy v0.20.1 `crates/bevy_asset/src/path.rs:506`, `crates/bevy_asset/src/path.rs:525`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `test_get_full_extension` (crates/bevy_asset/src/path.rs:1268), `test_get_extension` (crates/bevy_asset/src/path.rs:1283).

#### Scenario: Acceptance

- **GIVEN** the paths http://a.tar.bz2?foo=bar#Baz, asset.Custom and http://a#Foo
- **WHEN** their extensions are requested
- **THEN** the first gives tar.bz2 and bz2, the second gives Custom for both and the third gives none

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
