# Hearth native host build, pinning and licences

## ADDED Requirements

### Requirement: HNH-039 One C host library

The Hearth native host build shall compile the host as one C library linked through MoonBit native stubs, with every SDL3, wgpu-native and pthread call made from that library and no MoonBit extern declaration naming an SDL3 or wgpu-native symbol.

Source: MoonBit `moon.pkg` options native-stub and link (example `libs/crypto_codec/moon.pkg` in this tree); Council Q2.

Serves: HRN-174, HRN-007, HEB-269.

#### Scenario: Acceptance

- **GIVEN** the host package of a native build
- **WHEN** its MoonBit sources are scanned for extern "c" symbol names
- **THEN** none names an SDL_ or wgpu symbol and the C library holds every such call

#### Scenario: Edge case

- **GIVEN** a MoonBit file that adds an extern for SDL_GetTicks
- **WHEN** the build check runs
- **THEN** the check reports that file

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-039 fails

### Requirement: HNH-040 Pinned SDL3 and wgpu-native versions

The Hearth native host build shall link SDL3 3.4.22 from tag release-3.4.22 at commit 4efb4a0d95e8187a77f2574d197e6843e483c5bf and wgpu-native 29.0.1.1 from tag v29.0.1.1 at commit 6aed50955d934ac36049ba8d002034841633ae02 with webgpu-headers at commit 673658bc2bd70ec39fc55ebe6bb0173cf6d0a603.

Source: GitHub releases libsdl-org/SDL release-3.4.22 (2026-12-01) and gfx-rs/wgpu-native v29.0.1.1 (2026-06-23), read through gh on 2026-12-09; sources not pinned in this tree.

Serves: HRN-007, HRN-174.

#### Scenario: Acceptance

- **GIVEN** a native build
- **WHEN** the build records its dependency pins
- **THEN** the recorded SDL3 and wgpu-native commits equal the commits in this sentence

#### Scenario: Edge case

- **GIVEN** a later wgpu-native release
- **WHEN** no ruling moves the pin
- **THEN** the build keeps 29.0.1.1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-040 fails

### Requirement: HNH-041 Version check at start

If the SDL3 version from SDL_GetVersion or the wgpu-native version from wgpuGetVersion at host start differs from the pinned version, then the Hearth native host shall stop with an error that names the found and the pinned version.

Source: SDL3 release-3.4.22 `SDL_version.h` (SDL_GetVersion); wgpu-native v29.0.1.1 `ffi/wgpu.h` and `ffi/webgpu-headers/webgpu.h` (wgpuGetVersion).

Serves: HRN-174, HRN-007.

#### Scenario: Acceptance

- **GIVEN** a host linked against the pinned libraries
- **WHEN** the host starts
- **THEN** no version error occurs

#### Scenario: Edge case

- **GIVEN** a system SDL3 3.2.0 found first by the loader
- **WHEN** the host starts
- **THEN** the host stops with an error naming 3.2.0 and 3.4.22

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-041 fails

### Requirement: HNH-042 Third party licence notices

The Hearth native host build shall ship the SDL3 zlib licence text and the wgpu-native MIT and Apache-2.0 licence texts with every native binary and list both libraries with their pinned versions and licences in THIRD_PARTY_NOTICES.md.

Source: SDL3 `LICENSE.txt` at release-3.4.22 (zlib); wgpu-native `LICENSE.MIT`, `LICENSE.APACHE` and Cargo.toml `license = "MIT OR Apache-2.0"` at v29.0.1.1.

Serves: HRN-174.

#### Scenario: Acceptance

- **GIVEN** a native release bundle
- **WHEN** its notices are checked
- **THEN** it holds the zlib text and both wgpu-native licence texts, and THIRD_PARTY_NOTICES.md lists SDL3 3.4.22 zlib and wgpu-native 29.0.1.1 MIT OR Apache-2.0

#### Scenario: Edge case

- **GIVEN** a bundle missing the Apache-2.0 text
- **WHEN** its notices are checked
- **THEN** the check reports the missing text

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-042 fails
