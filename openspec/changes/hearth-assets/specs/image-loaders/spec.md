# Hearth assets: Image loaders and savers

## ADDED Requirements

### Requirement: HAS-113 Image loader settings

When an image is loaded with default loader settings, the Hearth image module shall take the format from the file extension, treat colour data as sRGB, use the default sampler, keep the image in both the main and render worlds and expand grayscale images to RGBA, except under a texture_format override of at most 2 components, and relabel the decoded image with any texture_format override.

Source: Bevy v0.20.1 `crates/bevy_image/src/image_loader.rs:171`, `crates/bevy_image/src/image_loader.rs:163`, `crates/bevy_image/src/image_loader.rs:212`, `crates/bevy_image/src/image_loader.rs:239`, `crates/bevy_image/src/image_loader.rs:255`, `crates/bevy_image/src/image_texture_conversion.rs:27`, `crates/bevy_image/src/image.rs:1656`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `missing_expand_grayscale_defaults_to_true` (crates/bevy_image/src/image_loader.rs:303), `load_grayscale_png` (crates/bevy_image/src/saver.rs:348).

#### Scenario: Acceptance

- **GIVEN** default loader settings serialised to JSON with the expand_grayscale key removed
- **WHEN** the value is deserialised back into loader settings
- **THEN** expand_grayscale is true and is_srgb is true

#### Scenario: Grayscale expansion

- **GIVEN** a 2 by 2 8-bit grayscale PNG with the values 10, 20, 30 and 40
- **WHEN** it is loaded with default settings and again with texture_format R8Unorm
- **THEN** the default load is Rgba8UnormSrgb with 16 data bytes and the R8Unorm load holds the bytes 10, 20, 30 and 40

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that defaults expand_grayscale to false
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-113 fails

### Requirement: HAS-114 Image loader errors

If an image file fails to load, then the Hearth image module shall return an I/O error for unreadable bytes, a file texture error naming the path and the texture error for an undetermined format or undecodable data, and an array layout error for an array layout that cannot be applied.

Source: Bevy v0.20.1 `crates/bevy_image/src/image_loader.rs:211`, `crates/bevy_image/src/image_loader.rs:226`, `crates/bevy_image/src/image_loader.rs:250`, `crates/bevy_image/src/image_loader.rs:262`, `crates/bevy_image/src/image_loader.rs:292`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a file corrupt.png whose bytes are not a valid PNG
- **WHEN** it is loaded with default settings
- **THEN** the failure is a file texture error whose message names the path corrupt.png

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reports success with an empty image
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-114 fails

### Requirement: HAS-115 Array layout on load

When an image is loaded with an array layout, the Hearth image module shall make a 2D array texture whose layer count is the RowCount rows or the image height divided by RowHeight pixels rounded down for a vertical stack, or one layer per tile in row-major order for a GridCount of columns and rows or a GridSize whose columns and rows are the image width and height divided by the tile size rounded down, and return an array layout error for fewer than 2 layers, a height or width the row or column count does not divide, an already layered or non-2D image, or a grid over a block-compressed image with pixel data.

Source: Bevy v0.20.1 `crates/bevy_image/src/image_loader.rs:259`, `crates/bevy_image/src/image_loader.rs:266`, `crates/bevy_image/src/image_loader.rs:269`, `crates/bevy_image/src/image_loader.rs:275`, `crates/bevy_image/src/image.rs:1416`, `crates/bevy_image/src/image.rs:1454`, `crates/bevy_image/src/image.rs:1503`, `crates/bevy_image/src/image.rs:1509`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `create_array_from_2d_grid` (crates/bevy_image/src/image.rs:2781).

#### Scenario: Acceptance

- **GIVEN** a 2 by 8 image loaded with a RowCount layout of 4
- **WHEN** it is loaded
- **THEN** it is an array texture of 4 layers of 2 by 2

#### Scenario: Row height

- **GIVEN** a 2 by 8 image loaded with a RowHeight layout of 2 pixels
- **WHEN** it is loaded
- **THEN** it is an array texture of 4 layers of 2 by 2

#### Scenario: Indivisible height

- **GIVEN** a 2 by 8 image loaded with a RowCount layout of 3
- **WHEN** it is loaded
- **THEN** the load fails with an array layout error because a height of 8 is not divisible by 3 layers

#### Scenario: Grid count

- **GIVEN** a 9 by 2 PNG loaded with texture_format Rgba8Snorm and a GridCount layout of 3 columns and 1 row
- **WHEN** it is loaded
- **THEN** it is an Rgba8Snorm array texture of 3 layers of 3 by 2 with 72 data bytes

#### Scenario: Grid order

- **GIVEN** a 2 by 2 image whose pixels are A and B in the top row and C and D in the bottom row, loaded with a GridSize layout of 1 by 1 pixel tiles
- **WHEN** it is loaded
- **THEN** it is an array texture of 4 layers of 1 by 1 holding A, B, C and D in that order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the layout
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-115 fails

### Requirement: HAS-116 HDR and EXR loading

When a Radiance HDR file (hdr feature) or OpenEXR file (exr feature) is loaded, the Hearth image module shall produce an Rgba32Float image with alpha 1 for HDR input and an alpha channel always present for EXR input, keep the asset usage from the loader settings, and return an I/O error for unreadable bytes or an image decode error for undecodable data.

Source: Bevy v0.20.1 `crates/bevy_image/src/hdr_texture_loader.rs:43`, `crates/bevy_image/src/hdr_texture_loader.rs:59`, `crates/bevy_image/src/hdr_texture_loader.rs:24`, `crates/bevy_image/src/exr_texture_loader.rs:46`, `crates/bevy_image/src/exr_texture_loader.rs:56`, `crates/bevy_image/src/exr_texture_loader.rs:26`.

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

When a KTX2 file is loaded (ktx2 feature), the Hearth image module shall take its size, layer, face and mip level counts from the header, decompress zlib (zlib feature) or zstd (zstd_rust or zstd_c feature, zstd_c taking precedence) supercompressed levels, take the format from the header format or else the first basic data format descriptor, convert R8 and RG8 data loaded with is_srgb true from sRGB to linear R8Unorm or Rg8Unorm, expand RGB8 data to RGBA8, and return an error for an unsupported supercompression scheme or a format the device does not support.

Source: Bevy v0.20.1 `crates/bevy_image/src/ktx2.rs:30`, `crates/bevy_image/src/ktx2.rs:53`, `crates/bevy_image/src/ktx2.rs:55`, `crates/bevy_image/src/ktx2.rs:69`, `crates/bevy_image/src/ktx2.rs:85`, `crates/bevy_image/src/ktx2.rs:107`, `crates/bevy_image/src/ktx2.rs:112`, `crates/bevy_image/src/ktx2.rs:146`, `crates/bevy_image/src/ktx2.rs:248`, `crates/bevy_image/src/ktx2.rs:396`, `crates/bevy_image/src/ktx2.rs:1205`.

Bridge ops: none (host-free); bridge gaps: BG-10 (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `test_ktx_levels` (crates/bevy_image/src/ktx2.rs:1564).

#### Scenario: Acceptance

- **GIVEN** the 4 by 4 R8_SRGB KTX2 file with 3 mip levels, no compressed format support and is_srgb true
- **WHEN** it is loaded
- **THEN** the image is 4 by 4 R8Unorm with mip_level_count 3 and 21 data bytes

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reads only level 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-117 fails

### Requirement: HAS-118 Basis Universal transcoding

When a Basis Universal file or a UASTC KTX2 texture is loaded (basis-universal feature), the Hearth image module shall transcode it to the first of ASTC 4x4, BC7, ETC2 RGBA8 and uncompressed RGBA8 that the device supports, choosing sRGB variants from is_srgb, except that a UASTC KTX2 texture with a red-only or red-green layout goes to BC4 or BC5, then EAC R11 or RG11, then R8Unorm or Rg8Unorm, and validate Basis file checksums only in debug builds.

Source: Bevy v0.20.1 `crates/bevy_image/src/basis.rs:8`, `crates/bevy_image/src/basis.rs:15`, `crates/bevy_image/src/basis.rs:122`, `crates/bevy_image/src/ktx2.rs:172`, `crates/bevy_image/src/ktx2.rs:310`.

Bridge ops: none (host-free); bridge gaps: BG-10 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a UASTC Basis Universal file, a device without compressed formats and is_srgb true
- **WHEN** it is loaded
- **THEN** the image is Rgba8UnormSrgb with the source width and height

#### Scenario: Red-green layout

- **GIVEN** a UASTC KTX2 texture with a red-green channel layout and a device that supports BC
- **WHEN** it is loaded
- **THEN** the image format is Bc5RgUnorm

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that fails the load
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-118 fails

### Requirement: HAS-119 DDS loading

When a DDS file is loaded (dds feature), the Hearth image module shall map its D3D or DXGI pixel format to the matching texture format with the sRGB variant chosen by is_srgb, expand 24-bit RGB data to RGBA8, load its mip levels (a count of 0 becoming 1), array layers or depth slices and cube faces, and return an error for an unsupported format, a format the device does not support or an incomplete cube map.

Source: Bevy v0.20.1 `crates/bevy_image/src/dds.rs:20`, `crates/bevy_image/src/dds.rs:30`, `crates/bevy_image/src/dds.rs:40`, `crates/bevy_image/src/dds.rs:52`, `crates/bevy_image/src/dds.rs:70`, `crates/bevy_image/src/dds.rs:105`, `crates/bevy_image/src/dds.rs:134`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `dds_skybox` (crates/bevy_image/src/dds.rs:396).

#### Scenario: Acceptance

- **GIVEN** the 4 by 4 DXT5 cube map skybox DDS file, a device that supports BC and is_srgb true
- **WHEN** it is loaded
- **THEN** the image is Bc3RgbaUnormSrgb with a Cube view dimension and 96 data bytes

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that loads only the first face
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-119 fails

### Requirement: HAS-120 Image saving

When an image is saved with the image saver, the Hearth image module shall encode R8Unorm, Rgba8Unorm and Rgba8UnormSrgb images as PNG (png feature) in the format from the settings or the file extension, return loader settings that restore the texture format, and return an error for a missing or unknown extension, an image without pixel data, a format other than PNG or any other texture format, without converting the image.

Source: Bevy v0.20.1 `crates/bevy_image/src/saver.rs:29`, `crates/bevy_image/src/saver.rs:36`, `crates/bevy_image/src/saver.rs:45`, `crates/bevy_image/src/saver.rs:50`, `crates/bevy_image/src/saver.rs:60`, `crates/bevy_image/src/saver.rs:96`.

Known Bevy quirk (copied): the ImageSaver documentation says it converts the image in some cases so it can be written, but the code converts nothing and an Rg8Unorm image fails with UnsupportedSaveColorTypeForFormat, citing `crates/bevy_image/src/saver.rs:17` and `crates/bevy_image/src/saver.rs:60`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `roundtrip_png_r8_unorm` (crates/bevy_image/src/saver.rs:335), `roundtrip_png_rgba8_unorm_srgb` (crates/bevy_image/src/saver.rs:339), `roundtrip_png_rgba8_unorm` (crates/bevy_image/src/saver.rs:343).

#### Scenario: Acceptance

- **GIVEN** a 5 by 5 Rgba8UnormSrgb image
- **WHEN** it is saved to image.png and loaded again
- **THEN** the loaded image is 5 by 5 Rgba8UnormSrgb with the same colour at every pixel

#### Scenario: Unsupported texture format

- **GIVEN** an Rg8Unorm image
- **WHEN** it is saved to image.png
- **THEN** the UnsupportedSaveColorTypeForFormat error is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that saves sRGB data as linear
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-120 fails

### Requirement: HAS-121 Compressed image saver

The Hearth image module shall compress an image with the compressed image saver to a zstd-supercompressed KTX2 file with the ctt backend, which takes precedence, or else to a UASTC Basis file with the universal backend reading the pixel data as 4 channels, return loader settings naming that file format and the input sRGB state, and return the NormalMapMustBeLinear error for an sRGB image marked as a normal map, the UninitializedImage error for an image without pixel data and, with ctt, a CompressionFailed error for a mip level count other than 1.

Source: Bevy v0.20.1 `crates/bevy_image/src/compressed_image_saver/mod.rs:129`, `crates/bevy_image/src/compressed_image_saver/mod.rs:137`, `crates/bevy_image/src/compressed_image_saver/ctt.rs:19`, `crates/bevy_image/src/compressed_image_saver/ctt.rs:30`, `crates/bevy_image/src/compressed_image_saver/ctt.rs:26`, `crates/bevy_image/src/compressed_image_saver/ctt.rs:87`, `crates/bevy_image/src/compressed_image_saver/universal.rs:14`, `crates/bevy_image/src/compressed_image_saver/universal.rs:44`, `crates/bevy_image/src/compressed_image_saver/mod.rs:5`.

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

Where the ctt backend is used and the environment variable BEVY_COMPRESSED_IMAGE_SAVER_ASTC is set, the Hearth image module shall compress normal maps, R8Unorm, Rg8Unorm, Rgba8Unorm, Bgra8Unorm, their sRGB variants and Rgb10a2Unorm to the ASTC unorm block size its trimmed value names, 16-bit float and packed float formats to the ASTC float block of that size, pass R8Snorm and Rg8Snorm through uncompressed, use 4x4 for an empty value or 1, and return a CompressionFailed error for an unknown block size.

Source: Bevy v0.20.1 `crates/bevy_image/src/compressed_image_saver/ctt_helpers.rs:16`, `crates/bevy_image/src/compressed_image_saver/ctt_helpers.rs:21`, `crates/bevy_image/src/compressed_image_saver/ctt_helpers.rs:71`, `crates/bevy_image/src/compressed_image_saver/ctt_helpers.rs:137`.

Bridge ops: none (host-free); bridge gaps: BG-08, BG-09 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** BEVY_COMPRESSED_IMAGE_SAVER_ASTC set to 6x6
- **WHEN** an Rgba8Unorm image is compressed
- **THEN** the output format is ASTC 6x6 unorm

#### Scenario: Unknown block size

- **GIVEN** BEVY_COMPRESSED_IMAGE_SAVER_ASTC set to 7x7
- **WHEN** an Rgba8Unorm image is compressed
- **THEN** the CompressionFailed error is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the variable
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-123 fails

### Requirement: HAS-124 Compressed BC format choice

Where the ctt backend is used and the environment variable BEVY_COMPRESSED_IMAGE_SAVER_ASTC is not set, the Hearth image module shall compress normal maps and Rg8Unorm to BC5 unorm, R8Unorm to BC4 unorm, R8Snorm to BC4 snorm, Rg8Snorm to BC5 snorm, 16-bit float and packed float formats to BC6H ufloat, Rgba8Unorm, Bgra8Unorm, their sRGB variants and Rgb10a2Unorm to BC7, pass integer, Rgba8Snorm, 16-bit normalised and 32-bit float formats through uncompressed, re-encode block-compressed input formats to the same format, and return an UnsupportedFormat error for depth, stencil and video input formats.

Source: Bevy v0.20.1 `crates/bevy_image/src/compressed_image_saver/ctt_helpers.rs:74`, `crates/bevy_image/src/compressed_image_saver/ctt_helpers.rs:92`, `crates/bevy_image/src/compressed_image_saver/ctt_helpers.rs:184`, `crates/bevy_image/src/compressed_image_saver/ctt_helpers.rs:157`, `crates/bevy_image/src/compressed_image_saver/ctt_helpers.rs:184`, `crates/bevy_image/src/compressed_image_saver/ctt_helpers.rs:221`, `crates/bevy_image/src/compressed_image_saver/ctt.rs:55`.

Deviation from Bevy v0.20.1: Bevy chooses the same format for block-compressed input, as its comment and its documentation table say (re-encoded to the same format), but then fails with UnsupportedFormat because the per-pixel size check rejects block formats; Hearth re-encodes such input to the same format as documented, citing `crates/bevy_image/src/compressed_image_saver/ctt.rs:55`, `crates/bevy_image/src/compressed_image_saver/ctt_helpers.rs:157` and `crates/bevy_image/src/compressed_image_saver/mod.rs:70`.

Bridge ops: none (host-free); bridge gaps: BG-09 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an Rgba16Float image without the ASTC variable
- **WHEN** it is compressed
- **THEN** the output format is BC6H ufloat

#### Scenario: Already compressed

- **GIVEN** a Bc7RgbaUnorm image with pixel data and without the ASTC variable
- **WHEN** it is compressed
- **THEN** the output format is BC7 unorm and no UnsupportedFormat error is returned

#### Scenario: Depth format

- **GIVEN** a Depth32Float image without the ASTC variable
- **WHEN** it is compressed
- **THEN** the UnsupportedFormat error is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that always chooses BC7
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-124 fails
