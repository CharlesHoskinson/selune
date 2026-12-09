# Hearth font assets, font collection and font family resolution

## ADDED Requirements

### Requirement: HUI-055 Font loader reads ttf and otf bytes

When a ttf or otf file is loaded, the Hearth font loader shall produce a font asset holding the file bytes and an empty alias.

#### Scenario: Acceptance

- **GIVEN** a file named mono.ttf with font bytes
- **WHEN** the asset server loads it
- **THEN** one font asset holds the same bytes with an empty alias, and the loader lists the extensions ttf and otf

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that registers the loader for woff files
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-055 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/font_loader.rs:38`, `crates/bevy_text/src/font_loader.rs:26`, `crates/bevy_text/src/font.rs:39`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-056 Font assets registered with asset alias

When the font collection system finds a font asset it has not registered, the Hearth font collection shall set its alias to asset_id followed by the debug form of its id and register the font under both its embedded family name and that alias.

#### Scenario: Acceptance

- **GIVEN** a font asset made from the Fira Mono subset
- **WHEN** the font collection system runs
- **THEN** the alias equals asset_id: plus the asset id debug text and the family ids for Fira Mono and for the alias both resolve

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that registers only the embedded family name
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-056 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/font.rs:79`, `crates/bevy_text/src/font.rs:85`, `crates/bevy_text/src/font.rs:93`, `crates/bevy_text/src/font.rs:153`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-057 Font removal rebuilds the collection

If a previously loaded font asset is removed, then the Hearth font collection shall clear the collection, reregister the remaining fonts, restore the generic family mappings and mark every text font changed.

#### Scenario: Acceptance

- **GIVEN** a registered font asset with alias A
- **WHEN** the asset is removed and the font collection system runs
- **THEN** the family id for A no longer resolves

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the removed font family registered
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-057 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/font.rs:58`, `crates/bevy_text/src/font.rs:61`, `crates/bevy_text/src/font.rs:102`, `crates/bevy_text/src/font.rs:107`, `crates/bevy_text/src/font.rs:189`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-058 Only affected text fonts marked changed

When a font asset is inserted, the Hearth font collection shall mark changed only the text fonts whose flattened font sources reference that asset or a family it registered, leaving other text fonts unchanged.

#### Scenario: Acceptance

- **GIVEN** two text fonts with reserved handles H1 and H2 and no loaded fonts
- **WHEN** H1 is inserted and the app updates, then H2 is inserted and the app updates
- **THEN** the first update changes only the H1 text font and the second only the H2 text font

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that marks every text font changed on any insert
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-058 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/font.rs:106`, `crates/bevy_text/src/font.rs:113`, `crates/bevy_text/src/font.rs:202`, `crates/bevy_text/src/font.rs:252`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-059 Font source flattening order

When a font source is flattened, the Hearth font resolver shall return the non-list sources depth first in list order, dropping empty lists.

#### Scenario: Acceptance

- **GIVEN** the list Fira Sans, a nested list of emoji, an empty list, families Mona Sans and Garamond and a nested list of fantasy and ui monospace, then Fira Mono
- **WHEN** the source is flattened
- **THEN** the result is Fira Sans, emoji, the families string, fantasy, ui monospace and Fira Mono

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that flattens breadth first
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-059 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text.rs:308`, `crates/bevy_text/src/text.rs:315`, `crates/bevy_text/src/text.rs:320`, `crates/bevy_text/src/text.rs:329`, `crates/bevy_text/src/text.rs:335`, `crates/bevy_text/src/text.rs:546`, `crates/bevy_text/src/text.rs:570`, `crates/bevy_text/src/text.rs:1676`, `crates/bevy_text/src/text.rs:1683`, `crates/bevy_text/src/text.rs:1701`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-060 Generic font source constructors

The Hearth font resolver shall map each generic font source constructor to its generic family, from serif through fang song, with serif as the generic family default.

#### Scenario: Acceptance

- **GIVEN** the generic constructors
- **WHEN** monospace, ui rounded and fang song are built
- **THEN** they hold the monospace, ui rounded and fang song generic families

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that maps ui monospace to monospace
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-060 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text.rs:350`, `crates/bevy_text/src/text.rs:426`, `crates/bevy_text/src/text.rs:597`, `crates/bevy_text/src/text.rs:647`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-061 List like and recursive font sources

The Hearth font resolver shall report a font source as list-like for families and list variants, and as recursive only for a list that contains a list-like source.

#### Scenario: Acceptance

- **GIVEN** a family source, a families source and a list holding a families source
- **WHEN** is list-like and is recursive are queried
- **THEN** is list-like returns false, true and true, and is recursive returns false, false and true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports a flat list as recursive
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-061 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text.rs:431`, `crates/bevy_text/src/text.rs:436`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-062 Font source resolution to families

When a font source is resolved, the Hearth font resolver shall resolve a handle to the single family named by its font alias, a family to that named family, a families source to its CSS source text, a generic source to that generic family, a list that flattens to nothing to an empty family list, a list that flattens to one source to that source resolved alone, and a longer list to the ordered family list with each families entry expanded from its CSS list up to its first parse error.

#### Scenario: Acceptance

- **GIVEN** a font asset whose alias is Dummy Font
- **WHEN** a list holding only its handle and an empty list are resolved
- **THEN** the results are the single named family Dummy Font and an empty family list

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns a one-entry family list for a singleton
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-062 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text.rs:444`, `crates/bevy_text/src/text.rs:449`, `crates/bevy_text/src/text.rs:458`, `crates/bevy_text/src/text.rs:459`, `crates/bevy_text/src/text.rs:463`, `crates/bevy_text/src/text.rs:464`, `crates/bevy_text/src/text.rs:493`, `crates/bevy_text/src/text.rs:513`, `crates/bevy_text/src/text.rs:1727`, `crates/bevy_text/src/text.rs:1737`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-063 Unloaded font handle is refused

If a font source references a font handle with no loaded asset, then the Hearth font resolver shall not resolve a family and return the no such font error instead.

#### Scenario: Acceptance

- **GIVEN** a text font whose handle has no asset
- **WHEN** the font source is resolved
- **THEN** the result is the no such font error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that resolves an unloaded handle to the default font
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-063 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text.rs:453`, `crates/bevy_text/src/pipeline.rs:128`, `crates/bevy_text/src/error.rs:9`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-064 Generic families without system discovery

Where the system font discovery feature is disabled, the Hearth font resolver shall log the missing feature error at most once per resolution site and still pass a generic font source through as a generic family name.

#### Scenario: Acceptance

- **GIVEN** a build without system font discovery
- **WHEN** a monospace font source is resolved
- **THEN** the result is the generic monospace family and one error is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops the generic family from the family list
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-064 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text.rs:481`, `crates/bevy_text/src/text.rs:521`, `crates/bevy_text/src/text.rs:536`, `crates/bevy_text/src/text.rs:540`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-065 Generic family mapping and restore

When a generic family is set to a family name registered in the collection, the Hearth font context shall map that generic family to the family, record the name so a restore after a collection clear maps it again, and report that family name from get family for a generic source of that generic family.

#### Scenario: Acceptance

- **GIVEN** a font context with Fira Mono registered
- **WHEN** the monospace family is set to Fira Mono
- **THEN** get family for the monospace generic source returns Fira Mono, and after a collection clear, reregistration and restore it returns Fira Mono again

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that forgets the mapping after a collection clear
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-065 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/parley_context.rs:72`, `crates/bevy_text/src/parley_context.rs:81`, `crates/bevy_text/src/parley_context.rs:83`, `crates/bevy_text/src/parley_context.rs:154`, `crates/bevy_text/src/parley_context.rs:57`, `crates/bevy_text/src/font.rs:102`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-066 Unregistered generic family name refused

If a generic family is set to a family name absent from the collection, then the Hearth font context shall not change the mapping and return the no such font family error with that name instead.

#### Scenario: Acceptance

- **GIVEN** a font context without a family named Missing
- **WHEN** the serif family is set to Missing
- **THEN** the result is no such font family with Missing and the serif mapping is unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that accepts the unregistered name
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-066 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/parley_context.rs:79`, `crates/bevy_text/src/error.rs:13`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
