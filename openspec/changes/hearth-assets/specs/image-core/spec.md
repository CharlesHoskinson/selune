# Hearth assets: Image data

## ADDED Requirements

### Requirement: HAS-098 Default image

The Hearth image module shall create the default image as a 1 by 1 by 1 two-dimensional Rgba8UnormSrgb texture whose bytes are all 255, and the transparent image as the same texture with a zero alpha byte.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:1101`, `crates/bevy_image/src/image.rs:1174`, `crates/bevy_image/src/image.rs:1192`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `image_default_size` (crates/bevy_image/src/image.rs:2542).

#### Scenario: Acceptance

- **GIVEN** a default image
- **WHEN** its size, format and bytes are read
- **THEN** size is 1 by 1, format Rgba8UnormSrgb and bytes 255, 255, 255, 255

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that fills the default image with zeros
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-098 fails

### Requirement: HAS-099 Image construction

The Hearth image module shall construct an image from an extent, a texture dimension, data, a format and asset usages, fill every pixel with the given pixel bytes for a filled construction, leave the data absent for an uninitialised construction, and reject raw data that does not hold exactly the byte size of its extent and format.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:1123`, `crates/bevy_image/src/image.rs:1143`, `crates/bevy_image/src/image.rs:1206`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a 2 by 2 Rgba8Unorm extent and 15 bytes of data
- **WHEN** an image is constructed from them
- **THEN** construction is rejected

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that pads short data with zeros
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-099 fails

### Requirement: HAS-100 Image size queries

The Hearth image module shall report the width, height, size and floating point size of a two-dimensional image from its extent, and its aspect ratio as width divided by height for a non-zero extent.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:1304`, `crates/bevy_image/src/image.rs:1316`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `image_size` (crates/bevy_image/src/image.rs:2522).

#### Scenario: Acceptance

- **GIVEN** an image of 20 by 10 pixels
- **WHEN** its size queries are read
- **THEN** width 20, height 10, aspect ratio 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns height divided by width
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-100 fails

### Requirement: HAS-101 Image resize and reinterpretation

When an image is resized, the Hearth image module shall truncate or zero-extend its data to the new extent, keep the pixels anchored at the top left for an in-place resize, and change the extent without touching data for a reinterpretation only for an extent with the same pixel count.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:1338`, `crates/bevy_image/src/image.rs:1368`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `resize_in_place_2d_grow_and_shrink` (crates/bevy_image/src/image.rs:2622), `resize_in_place_array_grow_and_shrink` (crates/bevy_image/src/image.rs:2689).

#### Scenario: Acceptance

- **GIVEN** a 2 by 2 image with a white pixel at 1,1
- **WHEN** it is resized in place to 4 by 4 and back to 1 by 1
- **THEN** the pixel stays at 1,1 after growing and reading 1,1 fails after shrinking

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that scales the pixels
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-101 fails

### Requirement: HAS-102 Array texture from stacked images

When a two-dimensional image of vertically stacked layers or a grid of tiles is converted to an array texture, the Hearth image module shall produce one array layer per stacked image or per tile in row order, and reject a layer count or tile size that does not divide the image.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:1416`, `crates/bevy_image/src/image.rs:1454`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `create_array_from_2d_grid` (crates/bevy_image/src/image.rs:2781).

#### Scenario: Acceptance

- **GIVEN** a 4 by 4 image made of four 2 by 2 tiles
- **WHEN** an array is created from the 2 by 2 grid
- **THEN** the array has 4 layers of 2 by 2 in row order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that orders tiles by column
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-102 fails

### Requirement: HAS-103 Pixel access

When a pixel is read or written by coordinates, the Hearth image module shall locate its bytes for the texture dimension and layer, or return an out of bounds error for coordinates outside the extent or an unsupported format error for compressed or unsupported formats.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:1687`, `crates/bevy_image/src/image.rs:1804`, `crates/bevy_image/src/image.rs:2272`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `on_edge_pixel_is_invalid` (crates/bevy_image/src/image.rs:2549), `compressed_texture_format_is_reported_correctly` (crates/bevy_image/src/image.rs:2573), `get_set_pixel_2d_with_layers` (crates/bevy_image/src/image.rs:2601).

#### Scenario: Acceptance

- **GIVEN** a 5 by 10 black image
- **WHEN** pixels 4,9 and 0,10 are read
- **THEN** 4,9 is black and 0,10 gives out of bounds with x 0, y 10, z 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that wraps coordinates
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-103 fails

### Requirement: HAS-104 Image clear

When an image is cleared with a pixel value, the Hearth image module shall write that pixel to every pixel of the image data.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:1746`, `crates/bevy_image/src/image.rs:2886`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `image_clear` (crates/bevy_image/src/image.rs:2886).

#### Scenario: Acceptance

- **GIVEN** an image filled with 0
- **WHEN** it is cleared with a pixel of 255 bytes
- **THEN** every byte is 255

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that clears only the first row
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-104 fails

### Requirement: HAS-105 Image format conversion

When an image is converted to another texture format, the Hearth image module shall convert through the decoded colour data and keep the channel count for single and two channel formats.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:1556`, `crates/bevy_image/src/image.rs:2499`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `convert_keeps_single_channel` (crates/bevy_image/src/image.rs:2499).

#### Scenario: Acceptance

- **GIVEN** a 2 by 2 R8Unorm image
- **WHEN** it is converted to R8Unorm and to Rg8Unorm
- **THEN** the formats are R8Unorm with 4 bytes and Rg8Unorm with 8 bytes

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that expands to RGBA
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-105 fails

### Requirement: HAS-106 Compressed format support

The Hearth image module shall report an image as compressed for formats that need the ASTC, ASTC HDR, BC or ETC2 texture compression features, and derive the supported compressed formats of a device from those features.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:1665`, `crates/bevy_image/src/image.rs:2390`, `crates/bevy_image/src/image.rs:2431`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a device feature set with BC only
- **WHEN** support for Bc7RgbaUnorm and Astc 4x4 is queried
- **THEN** BC7 is supported and ASTC is not

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reports ASTC as supported
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-106 fails

### Requirement: HAS-107 Image sampler descriptors

The Hearth image module shall default a sampler descriptor to ClampToEdge addressing, Nearest filters, a level of detail range of 0 to 32, no comparison, an anisotropy clamp of 1 and no border colour, and make anisotropic filtering set the clamp and switch all three filters to Linear.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:881`, `crates/bevy_image/src/image.rs:945`, `crates/bevy_image/src/image.rs:2924`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `get_or_init_sampler_modifications` (crates/bevy_image/src/image.rs:2907), `get_or_init_sampler_anisotropy` (crates/bevy_image/src/image.rs:2924).

#### Scenario: Acceptance

- **GIVEN** a default sampler that is initialised and given anisotropic filtering 8
- **WHEN** its fields are read
- **THEN** min filter is Linear and anisotropy clamp is 8

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaves filters nearest
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-107 fails

### Requirement: HAS-108 Image plugin

When the image plugin is added, the Hearth image module shall register the image asset and the image loaders for the enabled formats, with a linear default sampler for a plugin built with default values.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:163`, `crates/bevy_image/src/image.rs:178`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with the default image plugin
- **WHEN** a png file is loaded
- **THEN** it loads as an image with the linear default sampler

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build with a nearest default sampler
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-108 fails

### Requirement: HAS-109 Image file formats

The Hearth image module shall map each image format to its file extensions and MIME types and back, including jpg and jpeg for JPEG, ff and farbfeld for Farbfeld, and pam, pbm, pgm and ppm for PNM.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:329`, `crates/bevy_image/src/image.rs:379`, `crates/bevy_image/src/image.rs:470`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the extensions jpeg, ppm and ff
- **WHEN** formats are looked up
- **THEN** they map to Jpeg, Pnm and Farbfeld

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that maps jpeg to no format
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-109 fails

### Requirement: HAS-110 Image decode from buffer

When an image is decoded from a byte buffer, the Hearth image module shall detect or use the given format, decode it to the matching texture format, and report a decoding error for bytes that are not a valid image of that format.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:1589`.

Bridge ops: none (host-free); bridge gaps: BG-11 (groups and gaps are defined in design.md).

BG-11 is optional: the primary strategy decodes in MoonBit on both targets.

#### Scenario: Acceptance

- **GIVEN** a valid PNG buffer and a truncated PNG buffer
- **WHEN** both are decoded
- **THEN** the first gives an image of its size and the second a decoding error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns a blank image for a truncated buffer
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-110 fails

### Requirement: HAS-111 Dynamic image conversion

When a decoded image is converted to an image and back, the Hearth image module shall expand grayscale to RGBA for an expanding conversion, keep single channel data for a non-expanding conversion, and keep 16-bit and 32-bit float data without loss.

Source: Bevy v0.20.1 `crates/bevy_image/src/image_texture_conversion.rs:11`, `crates/bevy_image/src/image_texture_conversion.rs:180`, `crates/bevy_image/src/image_texture_conversion.rs:296`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `two_way_conversion` (crates/bevy_image/src/image_texture_conversion.rs:260), `grayscale_expands_to_rgba` (crates/bevy_image/src/image_texture_conversion.rs:296), `grayscale_unexpanded` (crates/bevy_image/src/image_texture_conversion.rs:336), `rgba16float_to_dynamic_keeps_hdr_range` (crates/bevy_image/src/image_texture_conversion.rs:370), `rgba32float_to_dynamic_is_lossless` (crates/bevy_image/src/image_texture_conversion.rs:395).

#### Scenario: Acceptance

- **GIVEN** a Luma8 pixel of 77 and a LumaA8 pixel of 100 with alpha 50
- **WHEN** they are converted with expansion
- **THEN** the bytes are 77, 77, 77, 255 and 100, 100, 100, 50 in Rgba8Unorm

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops alpha
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-111 fails

### Requirement: HAS-112 Serialised image transfer

When an image is serialised for short-term transfer and deserialised, the Hearth image module shall return an image equal to the original in data, extent, format, sampler and usage.

Source: Bevy v0.20.1 `crates/bevy_image/src/serialized_image.rs:27`, `crates/bevy_image/src/serialized_image.rs:158`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `serialize_deserialize_image` (crates/bevy_image/src/serialized_image.rs:158).

#### Scenario: Acceptance

- **GIVEN** an image with custom sampler settings
- **WHEN** it is serialised and deserialised
- **THEN** the result equals the original

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops the sampler
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-112 fails
