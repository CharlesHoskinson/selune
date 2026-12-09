# Hearth assets: Image data

## ADDED Requirements

### Requirement: HAS-098 Default image

The Hearth image module shall create the default image as a 1 by 1 by 1 two-dimensional Rgba8UnormSrgb texture with one mip level, one sample and data of four 255 bytes, and the transparent image as the same texture with the bytes 255, 255, 255 and 0.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:1101`, `crates/bevy_image/src/image.rs:1174`, `crates/bevy_image/src/image.rs:1192`, `crates/bevy_image/src/image.rs:1143`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `image_default_size` (crates/bevy_image/src/image.rs:2542).

#### Scenario: Acceptance

- **GIVEN** a default image and a transparent image
- **WHEN** their size, format and bytes are read
- **THEN** both are 1 by 1 Rgba8UnormSrgb, the default bytes are 255, 255, 255, 255 and the transparent bytes are 255, 255, 255, 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that fills the default image with zeros
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-098 fails

### Requirement: HAS-099 Image construction

The Hearth image module shall construct an image from an extent, a texture dimension, data, a format and asset usages with one mip level, one sample and texture binding, copy source and copy destination usages, fill the data by repeating the given pixel bytes up to the byte size of the extent for a filled construction of a format with a non-zero per-pixel size and leave the data absent for a filled construction of any other format, leave the data absent for an uninitialised construction, and, only in builds with debug assertions, panic for raw data of a format with a per-pixel size whose length differs from the byte size of its extent and format or for fill bytes that are not a whole number of pixels or exceed that byte size.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:1123`, `crates/bevy_image/src/image.rs:1131`, `crates/bevy_image/src/image.rs:1143`, `crates/bevy_image/src/image.rs:1206`, `crates/bevy_image/src/image.rs:1214`, `crates/bevy_image/src/image.rs:1218`, `crates/bevy_image/src/image.rs:2377`.

Known Bevy quirk (copied): the doc comments of Image::new and Image::new_fill say they panic on mismatched data, but the checks are debug assertions only, so release builds accept data of any length, citing `crates/bevy_image/src/image.rs:1120`, `crates/bevy_image/src/image.rs:1131`, `crates/bevy_image/src/image.rs:1204`, `crates/bevy_image/src/image.rs:1218`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a 2 by 2 Rgba8Unorm extent and the pixel bytes 1, 2, 3, 4
- **WHEN** a filled image is constructed from them
- **THEN** its data is 16 bytes repeating 1, 2, 3, 4 and an uninitialised image of the same extent has no data

#### Scenario: Debug assertion

- **GIVEN** a build with debug assertions, a 2 by 2 Rgba8Unorm extent and 15 bytes of raw data
- **WHEN** an image is constructed from them
- **THEN** construction panics

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that pads short raw data with zeros under debug assertions
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-099 fails

### Requirement: HAS-100 Image size queries

The Hearth image module shall report the width, height, unsigned size and floating point size of an image from the width and height of its extent, and its aspect ratio as width divided by height, panicking for a zero width or height.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:1304`, `crates/bevy_image/src/image.rs:1310`, `crates/bevy_image/src/image.rs:1316`, `crates/bevy_image/src/image.rs:1324`, `crates/bevy_image/src/image.rs:1330`, `crates/bevy_math/src/aspect_ratio.rs:36`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `image_size` (crates/bevy_image/src/image.rs:2522).

#### Scenario: Acceptance

- **GIVEN** an image of 20 by 10 pixels
- **WHEN** its size queries are read
- **THEN** width 20, height 10, floating point size 20.0 by 10.0 and aspect ratio 2

#### Scenario: Zero extent

- **GIVEN** an image of 0 by 10 pixels
- **WHEN** its aspect ratio is read
- **THEN** the call panics

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns height divided by width
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-100 fails

### Requirement: HAS-101 Image resize and reinterpretation

When an image is resized, the Hearth image module shall set the new extent and, for a format with a per-pixel size, truncate or zero-extend initialised data to its byte size, keep the pixels anchored at the top left with zero-filled new space for an in-place resize of initialised data, set the new extent and mark the image to copy on resize for an in-place resize of an image without data, leave an image of a format without a per-pixel size unchanged by an in-place resize, and change only the extent for a reinterpretation, returning an incompatible sizes error for a new extent with a different pixel count.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:1338`, `crates/bevy_image/src/image.rs:1349`, `crates/bevy_image/src/image.rs:1368`, `crates/bevy_image/src/image.rs:1374`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `resize_in_place_2d_grow_and_shrink` (crates/bevy_image/src/image.rs:2622), `resize_in_place_array_grow_and_shrink` (crates/bevy_image/src/image.rs:2689).

#### Scenario: Acceptance

- **GIVEN** a 2 by 2 Rgba8Unorm image with a green pixel at 1,1
- **WHEN** it is resized in place to 4 by 4 and then to 1 by 1
- **THEN** the pixel stays green at 1,1 and pixel 3,3 is all zero after growing, and reading 1,1 fails after shrinking

#### Scenario: Reinterpretation

- **GIVEN** a 4 by 4 image
- **WHEN** its size is reinterpreted as 2 by 8 and then as 3 by 3
- **THEN** the first succeeds with unchanged data and the second returns an incompatible sizes error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that scales the pixels
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-101 fails

### Requirement: HAS-102 Array texture from stacked images

When a two-dimensional single-layer image of vertically stacked layers or a grid of tiles is converted to an array texture, the Hearth image module shall produce one array layer per stacked image or per tile in row-major order, checking in this order and returning a not enough layers error for fewer than two layers, a wrong dimension error for a non two-dimensional image, an invalid layer count error for a layered image, a not divisible error for a height or width not divisible by the layer, row or column count, and, only for a grid conversion of an image with data, an invalid texture format error for a format without a per-pixel size such as a compressed format.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:1416`, `crates/bevy_image/src/image.rs:1454`, `crates/bevy_image/src/image.rs:1503`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `create_array_from_2d_grid` (crates/bevy_image/src/image.rs:2781).

#### Scenario: Acceptance

- **GIVEN** a 4 by 4 image made of four 2 by 2 tiles
- **WHEN** an array is created from a grid of 2 rows and 2 columns
- **THEN** the array has 4 layers of 2 by 2 in row-major order, left to right then top to bottom

#### Scenario: Rejection

- **GIVEN** a 6 by 5 image
- **WHEN** an array is created from a grid of 2 rows and 2 columns
- **THEN** a grid height not divisible error is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that orders tiles by column
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-102 fails

### Requirement: HAS-103 Pixel access

When a pixel is read or written by coordinates, the Hearth image module shall locate its bytes at the row-major offset for the texture dimension and layer, or return an out of bounds error for coordinates outside the extent, a wrong dimension error for an accessor that does not match the dimension, an unsupported format error for compressed or unsupported formats, and an uninitialised error for an image without data.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:1687`, `crates/bevy_image/src/image.rs:1721`, `crates/bevy_image/src/image.rs:1804`, `crates/bevy_image/src/image.rs:1815`, `crates/bevy_image/src/image.rs:2022`, `crates/bevy_image/src/image.rs:2381`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `on_edge_pixel_is_invalid` (crates/bevy_image/src/image.rs:2549), `compressed_texture_format_is_reported_correctly` (crates/bevy_image/src/image.rs:2573), `get_set_pixel_2d_with_layers` (crates/bevy_image/src/image.rs:2601).

#### Scenario: Acceptance

- **GIVEN** a 5 by 10 Rgba8Unorm image filled with 0, 0, 0, 255
- **WHEN** pixels 4,9 and 0,10 are read
- **THEN** 4,9 is black and 0,10 gives out of bounds with x 0, y 10, z 0

#### Scenario: Compressed format

- **GIVEN** a 4 by 4 uninitialised Bc1RgbaUnorm image
- **WHEN** pixel 0,0 is read and written
- **THEN** both give an unsupported format error for Bc1RgbaUnorm

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that wraps coordinates
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-103 fails

### Requirement: HAS-104 Image clear

When an initialised image of a format with a non-zero per-pixel size is cleared with the bytes of one pixel, the Hearth image module shall write those bytes into every pixel of the image data, and leave an image without data unchanged.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:1746`, `crates/bevy_image/src/image.rs:1762`, `crates/bevy_image/src/image.rs:2377`.

Known Bevy quirk (copied): the doc comment asks for one pixel, and Bevy copies the given bytes into each pixel-sized chunk with copy_from_slice, so bytes of any other length panic, although its debug assertions accept any whole number of pixels up to the image byte size; this panic marks misuse of a documented precondition, so Hearth keeps it (council rule Q5-rule), citing `crates/bevy_image/src/image.rs:1742`, `crates/bevy_image/src/image.rs:1751`, `crates/bevy_image/src/image.rs:1757`, `crates/bevy_image/src/image.rs:1763`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `image_clear` (crates/bevy_image/src/image.rs:2886).

#### Scenario: Acceptance

- **GIVEN** a 32 by 32 Rgba8Snorm image filled with 0
- **WHEN** it is cleared with the pixel 255, 255, 255, 255
- **THEN** every byte is 255

#### Scenario: Two-pixel input

- **GIVEN** a 2 by 1 Rgba8Unorm image filled with 0
- **WHEN** it is cleared with the bytes 1, 2, 3, 4, 5, 6, 7, 8
- **THEN** the call panics, as in Bevy v0.20.1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that clears only the first row
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-104 fails

### Requirement: HAS-105 Image format conversion

When an image is converted to another texture format, the Hearth image module shall convert it through the decoded image data to R8Unorm, Rg8Unorm or Rgba8UnormSrgb without expanding grayscale to RGBA, and return no image for any other target, for a source format that cannot be decoded, for an image without data, and for Rgba16Float or Rgba32Float sources.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:1556`, `crates/bevy_image/src/image_texture_conversion.rs:19`, `crates/bevy_image/src/image_texture_conversion.rs:180`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `convert_keeps_single_channel` (crates/bevy_image/src/image.rs:2499).

#### Scenario: Acceptance

- **GIVEN** a 2 by 2 Rgba8UnormSrgb image filled with 10, 20, 30, 255
- **WHEN** it is converted to R8Unorm and to Rg8Unorm
- **THEN** the formats are R8Unorm with 4 bytes and Rg8Unorm with 8 bytes

#### Scenario: Unsupported target

- **GIVEN** the same image
- **WHEN** it is converted to Rgba8Unorm
- **THEN** no image is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that expands to RGBA
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-105 fails

### Requirement: HAS-106 Compressed format support

The Hearth image module shall report an image as compressed for formats that need the ASTC, ASTC HDR, BC or ETC2 texture compression features, derive the supported compressed formats of a device from those features, and report uncompressed formats and formats whose compression family is in the supported set as supported, with ASTC HDR channels needing ASTC HDR support.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:1665`, `crates/bevy_image/src/image.rs:2431`, `crates/bevy_image/src/image.rs:2452`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a device feature set with BC only
- **WHEN** support for Bc7RgbaUnorm, ASTC 4x4 with the unorm channel and Rgba8Unorm is queried
- **THEN** BC7 and Rgba8Unorm are supported and ASTC is not

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reports ASTC as supported
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-106 fails

### Requirement: HAS-107 Image sampler descriptors

The Hearth image module shall default a sampler descriptor to ClampToEdge addressing, Nearest filters, a level of detail range of 0 to 32, no comparison, an anisotropy clamp of 1 and no border colour, and make anisotropic filtering set the clamp and switch all three filters to Linear.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:881`, `crates/bevy_image/src/image.rs:945`, `crates/bevy_image/src/image.rs:722`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `get_or_init_sampler_modifications` (crates/bevy_image/src/image.rs:2907), `get_or_init_sampler_anisotropy` (crates/bevy_image/src/image.rs:2924).

#### Scenario: Acceptance

- **GIVEN** a default sampler that is initialised and given anisotropic filtering 8
- **WHEN** its fields are read
- **THEN** min, mag and mipmap filters are Linear and anisotropy clamp is 8

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaves filters nearest
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-107 fails

### Requirement: HAS-108 Image plugin

When the image plugin is added, the Hearth image module shall register the EXR and HDR loaders where their features are enabled, the image asset, the default image at the default handle and the transparent image at the transparent handle, register the compressed image processor and make it the default processor for the configured extensions, png, jpeg and jpg by default, where a compressed image saver feature is enabled and an asset processor exists, and preregister the image loader for its supported extensions, with a linear default sampler for a plugin built with default values.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:178`, `crates/bevy_image/src/image.rs:204`, `crates/bevy_image/src/image.rs:209`, `crates/bevy_image/src/image.rs:215`, `crates/bevy_image/src/image.rs:239`, `crates/bevy_image/src/image.rs:258`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with the default image plugin
- **WHEN** the image assets and the plugin default sampler are read
- **THEN** the default handle holds the default image, the transparent handle holds the transparent image and the default sampler is the linear descriptor

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build with a nearest default sampler
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-108 fails

### Requirement: HAS-109 Image file formats

The Hearth image module shall map each image format enabled by its feature to its file extensions and MIME types and back, matching case-insensitively and returning no format for unknown or disabled names, including jpg and jpeg for JPEG, ff and farbfeld for Farbfeld with no MIME type, tif and tiff for TIFF, and pam, pbm, pgm and ppm for PNM.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:329`, `crates/bevy_image/src/image.rs:379`, `crates/bevy_image/src/image.rs:434`, `crates/bevy_image/src/image.rs:470`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the extensions JPEG, ppm and ff and the extension xyz
- **WHEN** formats are looked up
- **THEN** they map to Jpeg, Pnm and Farbfeld, and xyz maps to no format

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that maps jpeg to no format
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-109 fails

### Requirement: HAS-110 Image decode from buffer

When an image is decoded from a byte buffer, the Hearth image module shall resolve the format from the given MIME type, extension or format, decode formats read by the image crate through the dynamic image conversion with grayscale expanded to RGBA, decode Basis, DDS and KTX2 buffers with their own readers for the given compressed format support without grayscale expansion, so that KTX2 can keep R8Unorm, apply the given sampler and asset usages, and return an invalid MIME type or invalid extension error for an unknown or disabled MIME type or extension, an image error for bytes that the image crate cannot decode, and the reader error, such as invalid data for a malformed KTX2 file, for Basis, DDS and KTX2 buffers.

Source: Bevy v0.20.1 `crates/bevy_image/src/image.rs:1589`, `crates/bevy_image/src/image.rs:1608`, `crates/bevy_image/src/image.rs:1629`, `crates/bevy_image/src/image.rs:1655`, `crates/bevy_image/src/image.rs:2353`, `crates/bevy_image/src/ktx2.rs:36`, `crates/bevy_image/src/ktx2.rs:1216`.

Bridge ops: none (host-free); bridge gaps: BG-11 (groups and gaps are defined in design.md).

BG-11 is optional: the primary strategy decodes in MoonBit on both targets.

#### Scenario: Acceptance

- **GIVEN** a valid PNG buffer and a truncated PNG buffer, both given with the extension png
- **WHEN** both are decoded
- **THEN** the first gives an image of its size and the second an image decoding error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns a blank image for a truncated buffer
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-110 fails

### Requirement: HAS-111 Dynamic image conversion

When a decoded image is converted to an image and back, the Hearth image module shall expand 8-bit grayscale to Rgba8Unorm or Rgba8UnormSrgb and 16-bit grayscale to Rgba16Unorm for an expanding conversion, keep grayscale as R or RG formats for a non-expanding conversion, add an opaque alpha to RGB data, convert back only R8Unorm, Rg8Unorm, Rgba8UnormSrgb, Bgra8Unorm, Bgra8UnormSrgb, Rgba16Float and Rgba32Float images, the two float formats to 32-bit float data without loss, and return an unsupported format error for any other format, including Rgba8Unorm and Rgba16Unorm, and an uninitialised image error for an image without data.

Source: Bevy v0.20.1 `crates/bevy_image/src/image_texture_conversion.rs:11`, `crates/bevy_image/src/image_texture_conversion.rs:19`, `crates/bevy_image/src/image_texture_conversion.rs:180`, `crates/bevy_image/src/image_texture_conversion.rs:228`.

Known Bevy quirk (copied): an image converted from 8-bit data without sRGB or from 16-bit data gets Rgba8Unorm or Rgba16Unorm, which the reverse conversion rejects, so it does not round-trip, citing `crates/bevy_image/src/image_texture_conversion.rs:267`, `crates/bevy_image/src/image_texture_conversion.rs:228`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `two_way_conversion` (crates/bevy_image/src/image_texture_conversion.rs:260), `grayscale_expands_to_rgba` (crates/bevy_image/src/image_texture_conversion.rs:296), `grayscale_unexpanded` (crates/bevy_image/src/image_texture_conversion.rs:336), `rgba16float_to_dynamic_keeps_hdr_range` (crates/bevy_image/src/image_texture_conversion.rs:370), `rgba32float_to_dynamic_is_lossless` (crates/bevy_image/src/image_texture_conversion.rs:395).

#### Scenario: Acceptance

- **GIVEN** a Luma8 pixel of 77 and a LumaA8 pixel of 100 with alpha 50
- **WHEN** they are converted with expansion and without sRGB
- **THEN** the bytes are 77, 77, 77, 255 and 100, 100, 100, 50 in Rgba8Unorm

#### Scenario: Unexpanded

- **GIVEN** a Luma8 pixel of 77 and a LumaA8 pixel of 100 with alpha 50
- **WHEN** they are converted without expansion
- **THEN** the results are R8Unorm with byte 77 and Rg8Unorm with bytes 100, 50

#### Scenario: Unsupported reverse format

- **GIVEN** the Rgba8Unorm image from the Luma8 pixel of 77 converted with expansion and without sRGB
- **WHEN** it is converted back to a decoded image
- **THEN** an unsupported format error for Rgba8Unorm is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops alpha
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-111 fails

### Requirement: HAS-112 Serialised image transfer

Where serialisation is enabled, when an image is serialised for short-term transfer and deserialised, the Hearth image module shall restore its data, data order, extent, mip and sample counts, dimension, format, texture usages, sampler and view descriptor fields, drop the labels and view formats, and set the asset usages to the render world and copy on resize to false.

Source: Bevy v0.20.1 `crates/bevy_image/src/serialized_image.rs:27`, `crates/bevy_image/src/serialized_image.rs:103`, `crates/bevy_image/src/serialized_image.rs:125`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests as scenario evidence: `serialize_deserialize_image` (crates/bevy_image/src/serialized_image.rs:158).

#### Scenario: Acceptance

- **GIVEN** a 3 by 1 Rgba8UnormSrgb image with render world asset usages
- **WHEN** it is serialised to JSON and deserialised
- **THEN** the result equals the original

#### Scenario: Asset usage reset

- **GIVEN** an image with main world asset usages
- **WHEN** it is serialised and deserialised
- **THEN** the result has render world asset usages

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops the sampler
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HAS-112 fails
