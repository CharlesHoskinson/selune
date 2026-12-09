# Hearth assets: Clipboard

## ADDED Requirements

### Requirement: HAS-140 Clipboard plugin

When the clipboard plugin is added, the Hearth clipboard module shall initialize a clipboard resource that opens the system clipboard where the system_clipboard feature is enabled on native, keeping no system clipboard after a failed open, and otherwise uses an empty in-process buffer or, on wasm-gc, no state.

Source: Bevy v0.20.1 `crates/bevy_clipboard/src/lib.rs:59`, `crates/bevy_clipboard/src/lib.rs:218`, `crates/bevy_clipboard/src/lib.rs:223`.

Bridge ops: none (host-free); bridge gaps: BG-07 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with the clipboard plugin
- **WHEN** the app is built
- **THEN** the clipboard resource exists

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build without the resource
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-140 fails

### Requirement: HAS-141 Clipboard read handle

When a clipboard read result is polled, the Hearth clipboard module shall return no result for a pending read that has not completed, the result once for a ready or completed read, and no result on every later poll, including polls through clones of the same pending read.

Source: Bevy v0.20.1 `crates/bevy_clipboard/src/lib.rs:100`, `crates/bevy_clipboard/src/lib.rs:101`, `crates/bevy_clipboard/src/lib.rs:105`, `crates/bevy_clipboard/src/lib.rs:110`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a ready clipboard read with text hi
- **WHEN** it is polled twice
- **THEN** the first poll gives hi and the second gives none

#### Scenario: Shared pending read

- **GIVEN** a pending read and its clone whose shared result completes with hi
- **WHEN** the original is polled and then the clone
- **THEN** the original gives hi and the clone gives none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns the text on every poll
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-141 fails

### Requirement: HAS-142 Clipboard text

The Hearth clipboard module shall write and read UTF-8 text through the system clipboard where the system_clipboard feature is enabled on native, returning clipboard not supported for a system clipboard that failed to open, through the browser clipboard on wasm-gc, returning clipboard not supported without a browser window, with a write that is not awaited and whose browser rejection is logged as a warning, and a pending read that completes with content not available on a browser rejection, and otherwise through an in-process buffer that returns the last written text with one warning on the first read and one on the first write on Windows and Unix.

Source: Bevy v0.20.1 `crates/bevy_clipboard/src/lib.rs:235`, `crates/bevy_clipboard/src/lib.rs:238`, `crates/bevy_clipboard/src/lib.rs:252`, `crates/bevy_clipboard/src/lib.rs:258`, `crates/bevy_clipboard/src/lib.rs:260`, `crates/bevy_clipboard/src/lib.rs:312`, `crates/bevy_clipboard/src/lib.rs:315`, `crates/bevy_clipboard/src/lib.rs:317`, `crates/bevy_clipboard/src/lib.rs:270`, `crates/bevy_clipboard/src/lib.rs:274`, `crates/bevy_clipboard/src/lib.rs:329`, `crates/bevy_clipboard/src/lib.rs:333`.

Bridge ops: OP-LIFE; bridge gaps: BG-02, BG-07 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a clipboard without the system_clipboard feature on Linux
- **WHEN** hello is written and read twice
- **THEN** both reads return hello and exactly one write warning and one read warning are logged

#### Scenario: Empty fallback

- **GIVEN** a fresh clipboard without the system_clipboard feature
- **WHEN** text is read before any write
- **THEN** the read returns the empty string

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build whose fallback read ignores the written text
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-142 fails

### Requirement: HAS-143 Clipboard images

Where the image feature is enabled on native, the Hearth clipboard module shall read clipboard images as Rgba8UnormSrgb images and write only packed RGBA8 images, returning clipboard not supported without a system clipboard before any image check, a conversion failure for a read image whose width or height does not fit 32 bits, and a conversion failure for a written image that is not Rgba8Unorm or Rgba8UnormSrgb, has no data, or has data whose length is not width times height times 4.

Source: Bevy v0.20.1 `crates/bevy_clipboard/src/lib.rs:283`, `crates/bevy_clipboard/src/lib.rs:118`, `crates/bevy_clipboard/src/lib.rs:126`, `crates/bevy_clipboard/src/lib.rs:348`, `crates/bevy_clipboard/src/lib.rs:136`, `crates/bevy_clipboard/src/lib.rs:149`.

Bridge ops: none (host-free); bridge gaps: BG-07 (groups and gaps are defined in design.md).

Target: native only; Bevy has no image clipboard on wasm32.

#### Scenario: Acceptance

- **GIVEN** a native host with the image feature whose system clipboard opened, and a Bgra8Unorm image
- **WHEN** it is written to the clipboard
- **THEN** a conversion failure is returned

#### Scenario: Short data

- **GIVEN** a native host with the image feature whose system clipboard opened, and a 2 by 2 Rgba8Unorm image with 15 bytes of data
- **WHEN** it is written to the clipboard
- **THEN** a conversion failure is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that writes BGRA bytes as RGBA
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-143 fails

### Requirement: HAS-144 Clipboard errors

If a clipboard operation fails, then the Hearth clipboard module shall report content not available, clipboard not supported, clipboard occupied, conversion failure or an unknown error, mapping each system clipboard error to the same kind and an unrecognized one to an unknown error with a fixed description.

Source: Bevy v0.20.1 `crates/bevy_clipboard/src/lib.rs:362`, `crates/bevy_clipboard/src/lib.rs:417`, `crates/bevy_clipboard/src/lib.rs:422`, `crates/bevy_clipboard/src/lib.rs:238`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a native host with the system_clipboard feature where the system clipboard cannot be opened
- **WHEN** text is read
- **THEN** clipboard not supported is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns an empty string
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-144 fails
