# Hearth assets: Clipboard

## ADDED Requirements

### Requirement: HAS-140 Clipboard plugin

When the clipboard plugin is added, the Hearth clipboard module shall insert a clipboard resource that connects to the system clipboard where one is available.

Source: Bevy v0.20.1 `crates/bevy_clipboard/src/lib.rs:55`, `crates/bevy_clipboard/src/lib.rs:191`.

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

When a clipboard read result is polled, the Hearth clipboard module shall return no result for a pending read that has not completed, the result for a ready read, and no result on every later poll.

Source: Bevy v0.20.1 `crates/bevy_clipboard/src/lib.rs:81`, `crates/bevy_clipboard/src/lib.rs:97`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a ready clipboard read with text hi
- **WHEN** it is polled twice
- **THEN** the first poll gives hi and the second gives none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns the text on every poll
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-141 fails

### Requirement: HAS-142 Clipboard text

When text is written to the clipboard and read back, the Hearth clipboard module shall return the same UTF-8 text, through the system clipboard on native, through the browser clipboard as a pending read on wasm-gc, and through an in-process buffer with a one-time warning where no system clipboard is enabled.

Source: Bevy v0.20.1 `crates/bevy_clipboard/src/lib.rs:232`, `crates/bevy_clipboard/src/lib.rs:299`.

Bridge ops: OP-LIFE; bridge gaps: BG-02, BG-07 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a clipboard on a host without a system clipboard
- **WHEN** hello is written and read
- **THEN** the read returns hello and one warning is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build whose fallback read returns an empty string
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-142 fails

### Requirement: HAS-143 Clipboard images

Where the target is native and a system clipboard is available, the Hearth clipboard module shall read and write clipboard images as packed RGBA8 images, rejecting with a conversion failure an image that is not Rgba8Unorm or Rgba8UnormSrgb.

Source: Bevy v0.20.1 `crates/bevy_clipboard/src/lib.rs:282`, `crates/bevy_clipboard/src/lib.rs:347`, `crates/bevy_clipboard/src/lib.rs:131`.

Bridge ops: none (host-free); bridge gaps: BG-07 (groups and gaps are defined in design.md).

Target: native only; Bevy has no image clipboard on wasm32.

#### Scenario: Acceptance

- **GIVEN** a Bgra8Unorm image
- **WHEN** it is written to the clipboard
- **THEN** a conversion failure is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that writes BGRA bytes as RGBA
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-143 fails

### Requirement: HAS-144 Clipboard errors

If a clipboard operation fails, then the Hearth clipboard module shall report content not available, clipboard not supported, clipboard occupied, conversion failure or an unknown error with the backend message.

Source: Bevy v0.20.1 `crates/bevy_clipboard/src/lib.rs:362`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a host where the system clipboard cannot be opened
- **WHEN** text is read
- **THEN** clipboard not supported is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns an empty string
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-144 fails
