# Hearth assets: Image loaders and savers

## ADDED Requirements

### Requirement: HAS-113 Image loader settings

When an image is loaded with default loader settings, the Hearth image module shall take the format from the file extension, treat colour data as sRGB, use the default sampler, keep the image in both worlds and expand grayscale to RGBA.

Source: Bevy v0.20.1 `crates/bevy_image/src/image_loader.rs:171`, `crates/bevy_image/src/image_loader.rs:303`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `missing_expand_grayscale_defaults_to_true` (crates/bevy_image/src/image_loader.rs:303).

#### Scenario: Acceptance

- **GIVEN** loader settings deserialised from a RON value without expand_grayscale
- **WHEN** the settings are read
- **THEN** expand_grayscale is true and is_srgb is true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that defaults expand_grayscale to false
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-113 fails

### Requirement: HAS-114 Image loader errors

If an image file fails to load, then the Hearth image module shall report the I/O error or the file texture error with the path and the decoding error.

Source: Bevy v0.20.1 `crates/bevy_image/src/image_loader.rs:188`, `crates/bevy_image/src/image_loader.rs:293`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a png file with corrupt data
- **WHEN** it is loaded
- **THEN** the failure is a file texture error naming the path

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reports success with an empty image
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-114 fails

### Requirement: HAS-115 Array layout on load

When an image is loaded with an array layout of a row count or a row height, the Hearth image module shall reinterpret the loaded image as an array texture of that many vertically stacked layers.

Source: Bevy v0.20.1 `crates/bevy_image/src/image_loader.rs:105`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a 2 by 8 image loaded with a row count of 4
- **WHEN** it is loaded
- **THEN** it is an array of 4 layers of 2 by 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the layout
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-115 fails

### Requirement: HAS-116 HDR and EXR loading

When a Radiance HDR or OpenEXR file is loaded, the Hearth image module shall produce an Rgba32Float image with alpha 1 for HDR input and keep the asset usage from the loader settings.

Source: Bevy v0.20.1 `crates/bevy_image/src/hdr_texture_loader.rs:43`, `crates/bevy_image/src/exr_texture_loader.rs:46`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a 2 by 2 HDR file
- **WHEN** it is loaded
- **THEN** the image format is Rgba32Float with 64 data bytes

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that loads HDR as Rgba16Float
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-116 fails

### Requirement: HAS-117 KTX2 loading

When a KTX2 file is loaded, the Hearth image module shall read its levels, layers, faces and format from the header and data format descriptor, decompress zlib or zstd supercompression, and map the format to the matching texture format.

Source: Bevy v0.20.1 `crates/bevy_image/src/ktx2.rs:30`, `crates/bevy_image/src/ktx2.rs:396`, `crates/bevy_image/src/ktx2.rs:1564`.

Bridge ops: none (host-free); bridge gaps: BG-10 (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `test_ktx_levels` (crates/bevy_image/src/ktx2.rs:1564).

#### Scenario: Acceptance

- **GIVEN** a KTX2 file with several mip levels
- **WHEN** it is loaded
- **THEN** loading succeeds with the level count from the header

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reads only level 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-117 fails

### Requirement: HAS-118 Basis Universal transcoding

When a Basis Universal or UASTC texture is loaded, the Hearth image module shall transcode it to the first compressed format in the Bevy preference order that the device supports for its channel layout, and to Rgba8 for a device with no supported compressed format.

Source: Bevy v0.20.1 `crates/bevy_image/src/basis.rs:8`, `crates/bevy_image/src/ktx2.rs:310`.

Bridge ops: none (host-free); bridge gaps: BG-10 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a UASTC texture and a device without compressed formats
- **WHEN** it is loaded
- **THEN** the image is Rgba8 with the source size

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that fails the load
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-118 fails

### Requirement: HAS-119 DDS loading

When a DDS file is loaded, the Hearth image module shall map its pixel format to the matching texture format and load its mip levels, array layers and cube faces.

Source: Bevy v0.20.1 `crates/bevy_image/src/dds.rs:20`, `crates/bevy_image/src/dds.rs:134`, `crates/bevy_image/src/dds.rs:396`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `dds_skybox` (crates/bevy_image/src/dds.rs:396).

#### Scenario: Acceptance

- **GIVEN** a DDS cube map skybox
- **WHEN** it is loaded
- **THEN** loading succeeds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that loads only the first face
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-119 fails

### Requirement: HAS-120 Image saving

When an image is saved with the image saver, the Hearth image module shall encode it in the configured format or the format of the file extension, so that loading the saved file returns the same pixels and format for R8Unorm, Rgba8Unorm and Rgba8UnormSrgb PNG files.

Source: Bevy v0.20.1 `crates/bevy_image/src/saver.rs:21`, `crates/bevy_image/src/saver.rs:335`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `roundtrip_png_r8_unorm` (crates/bevy_image/src/saver.rs:335), `roundtrip_png_rgba8_unorm_srgb` (crates/bevy_image/src/saver.rs:339), `roundtrip_png_rgba8_unorm` (crates/bevy_image/src/saver.rs:343), `load_grayscale_png` (crates/bevy_image/src/saver.rs:348).

#### Scenario: Acceptance

- **GIVEN** an Rgba8UnormSrgb image
- **WHEN** it is saved as PNG and loaded again
- **THEN** the loaded image equals the original

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that saves sRGB data as linear
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-120 fails

### Requirement: HAS-121 Compressed image saver

The Hearth image module shall compress an image with the compressed image saver to a zstd-supercompressed KTX2 file with the ctt backend or to a UASTC Basis file with the universal backend, load the result with the image loader, and return the NormalMapMustBeLinear error for an image marked as a normal map whose format is sRGB.

Source: Bevy v0.20.1 `crates/bevy_image/src/compressed_image_saver/mod.rs:122`, `crates/bevy_image/src/compressed_image_saver/mod.rs:137`, `crates/bevy_image/src/compressed_image_saver/ctt.rs:87`, `crates/bevy_image/src/compressed_image_saver/universal.rs:25`.

Bridge ops: none (host-free); bridge gaps: BG-09 (groups and gaps are defined in design.md).

Target: native; on wasm-gc the processor has no default writer, as in Bevy.

#### Scenario: Acceptance

- **GIVEN** an Rgba8UnormSrgb image and settings with is_normal_map true
- **WHEN** it is saved with the compressed image saver
- **THEN** the NormalMapMustBeLinear error is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that compresses the sRGB normal map
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-121 fails

### Requirement: HAS-122 Compressed image saver defaults

When the compressed image saver settings are created with default values, the Hearth image module shall set is_normal_map to false, the input alpha mode to Straight, the output alpha mode to Premultiplied and mip generation to on.

Source: Bevy v0.20.1 `crates/bevy_image/src/compressed_image_saver/mod.rs:182`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** default compressed image saver settings
- **WHEN** their fields are read
- **THEN** they are false, Straight, Premultiplied and true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build whose output alpha defaults to Straight
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-122 fails

### Requirement: HAS-123 Compressed output format choice

Where the environment variable BEVY_COMPRESSED_IMAGE_SAVER_ASTC is set, the Hearth image module shall compress to the ASTC block size it names, using 4x4 for an empty value or the value 1.

Source: Bevy v0.20.1 `crates/bevy_image/src/compressed_image_saver/ctt_helpers.rs:16`, `crates/bevy_image/src/compressed_image_saver/ctt_helpers.rs:67`.

Bridge ops: none (host-free); bridge gaps: BG-08, BG-09 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** BEVY_COMPRESSED_IMAGE_SAVER_ASTC set to 6x6
- **WHEN** an Rgba8Unorm image is compressed
- **THEN** the output format is ASTC 6x6 unorm

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the variable
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-123 fails

### Requirement: HAS-124 Compressed BC format choice

Where the environment variable BEVY_COMPRESSED_IMAGE_SAVER_ASTC is not set, the Hearth image module shall compress normal maps and Rg8Unorm to BC5 unorm, R8Unorm to BC4 unorm, R8Snorm to BC4 snorm, Rg8Snorm to BC5 snorm, 16-bit float and packed float formats to BC6H ufloat, Rgba8, Bgra8 and Rgb10a2Unorm formats to BC7, keep already compressed formats, and pass integer, 16-bit normalised and 32-bit float formats through uncompressed.

Source: Bevy v0.20.1 `crates/bevy_image/src/compressed_image_saver/ctt_helpers.rs:67`.

Bridge ops: none (host-free); bridge gaps: BG-09 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an Rgba16Float image without the ASTC variable
- **WHEN** it is compressed
- **THEN** the output format is BC6H ufloat

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that always chooses BC7
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-124 fails
