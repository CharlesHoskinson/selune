# Asset pipeline compression and HDR environments

## ADDED Requirements

### Requirement: SWB6-073 Unified glTF binary and external admission

The Jenevelle glTF loader shall admit binary GLB and external glTF scenes through one canonical typed decoder supporting matrix nodes, sparse accessors and non-indexed meshes and refuse malformed bounds before GPU upload.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** Equivalent binary GLB and external glTF scene fixtures covering matrix and TRS nodes, sparse and dense accessors, and indexed and non-indexed meshes.
- **WHEN** Decode every fixture through the unified glTF loader and compare the admitted typed arena digests and decoded geometry buffers.
- **THEN** Each valid binary GLB and external glTF equivalent produces the same canonical typed asset digest through the single decoder with overflow-safe bounds checks.

#### Scenario: Negative control

- **GIVEN** Paired matrix and TRS, sparse and dense, and indexed and non-indexed fixtures alongside a malformed-accessor corpus with a corrupted declared buffer length, index overflow or non-finite attribute value.
- **WHEN** Submit both the valid twins and the corrupted fixtures to the unified glTF loader while recording all GPU API calls.
- **THEN** Every valid twin matches its counterpart digest and every malformed fixture yields a typed refusal diagnostic with zero GPU calls logged.

### Requirement: SWB6-074 Meshopt vertex and index buffer decoding

Where a glTF asset declares Meshopt compressed buffer views, the Jenevelle asset decoder shall reconstruct the pinned uncompressed vertex attributes and index buffers through the public asset loader.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A corpus of glTF assets using EXT_meshopt_compression buffer views across vertex, index, octahedral, quaternion, exponential and color filter modes paired with pinned uncompressed reference buffers.
- **WHEN** Load each asset through the public asset loader and hash the decoded vertex attribute and index buffers.
- **THEN** Every decoded vertex attribute and index buffer digest equals the pinned uncompressed reference decoder output.

#### Scenario: Negative control

- **GIVEN** Three mutated Meshopt assets where one alters the filter tag, one corrupts a single encoded payload byte, and one exceeds the declared decompressed byte cap.
- **WHEN** Submit each mutated asset through the public asset loader while tracking GPU draw calls.
- **THEN** The loader rejects the altered filter tag, corrupted byte and oversized output with a typed refusal or digest mismatch before any draw call executes.

### Requirement: SWB6-075 Draco compressed primitive decoding

Where an optional Draco decoder module is enabled for legacy assets, the Jenevelle glTF loader shall reconstruct the reference mesh geometry and semantic attribute mapping matching the uncompressed twin.

Priority SHOULD.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A glTF asset containing KHR_draco_mesh_compression primitives paired with its uncompressed reference twin and the optional self-hosted Draco decoder module enabled.
- **WHEN** Load both assets through the glTF loader and compare positions, normals, texture coordinates, indices and semantic attribute bindings.
- **THEN** The decoded Draco primitive matches the uncompressed twin geometry and semantic attribute mapping within the pinned tolerance.

#### Scenario: Negative control

- **GIVEN** A mutated Draco primitive whose attribute identifiers are permuted while preserving identical byte lengths across attributes.
- **WHEN** Load the mutated primitive and validate its decoded semantic attribute mapping against the reference schema.
- **THEN** The loader detects the semantic attribute mismatch and refuses admission rather than binding swapped attributes.

### Requirement: SWB6-076 KTX2 Basis transcoding and bounded RGBA fallback

Where a texture uses KTX2 Basis compression, the Jenevelle texture loader shall verify the pinned transcoder digest, upload the negotiated GPU compressed mip chain or bounded RGBA fallback, and preserve the declared color transfer.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** KTX2 Basis-compressed textures in sRGB color and linear data transfer modes paired with uncompressed source images and a pinned transcoder module digest.
- **WHEN** Load each texture on a GPU adapter supporting compressed block formats and inspect the verified transcoder digest, chosen GPU format, uploaded mip chain, byte footprint and rendered color error.
- **THEN** The loader verifies the pinned transcoder digest, records the negotiated compressed GPU format at lower texture memory than the PNG path, uploads the complete mip chain and preserves the declared color transfer within the pinned tolerance.

#### Scenario: Negative control

- **GIVEN** Three control conditions: an adapter with all hardware compressed block formats stripped, a KTX2 payload containing a truncated final mip level, and a transcoder module carrying an unpinned digest.
- **WHEN** Run texture loading under each control condition and record upload calls and refusal status.
- **THEN** The stripped adapter routes through the bounded RGBA fallback with preserved color transfer, while both the truncated final mip level and the unpinned transcoder digest are refused before GPU upload.

### Requirement: SWB6-077 Radiance RGBE HDR environment decoding

The Jenevelle HDR loader shall decode supported Radiance RGBE orientations and run-length encodings from raw bytes into linear floating-point environment arrays matching the canonical MoonBit decoder.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Raw Radiance RGBE HDR byte fixtures covering uncompressed and run-length encoded scanlines across all eight supported Radiance axis orientations.
- **WHEN** Decode each fixture through the runtime HDR loader and compare the resulting linear Float32Array RGBA environment arrays against the canonical MoonBit RGBE decoder.
- **THEN** Every orientation and scanline encoding reproduces the canonical MoonBit linear floating-point environment array and clamped irradiance values within the pinned tolerance.

#### Scenario: Negative control

- **GIVEN** Three faulted Radiance RGBE fixtures: one with a flipped scanline axis orientation, one injected with an extra pi yaw offset, and one with a truncated scanline run.
- **WHEN** Decode each faulted fixture and compare outputs and refusal diagnostics against the canonical reference.
- **THEN** The flipped scanline axis and extra pi yaw offset fail orientation comparison against the canonical reference, and the truncated scanline run returns a typed decode refusal before environment publication.

### Requirement: SWB6-078 Bounded OpenEXR scanline HDR decoding

Where an optional OpenEXR scanline module is enabled, the Jenevelle HDR loader shall decode admitted half-float and float scanline images within the declared memory budget and refuse unsupported deep or oversized inputs.

Priority SHOULD.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Admitted half-float and float scanline OpenEXR fixtures across the supported scanline compression modes with the optional OpenEXR module enabled and a declared decode memory budget.
- **WHEN** Decode each OpenEXR fixture from raw bytes and measure peak decode allocation and linear RGBA output channels.
- **THEN** Every admitted scanline fixture reproduces the pinned linear floating-point channel values while keeping decode allocation within the declared memory budget.

#### Scenario: Negative control

- **GIVEN** An unsupported deep OpenEXR image and a scanline OpenEXR header declaring dimensions that exceed the decode allocation cap.
- **WHEN** Submit both inputs to the HDR loader while recording memory allocations and active environment state.
- **THEN** The loader refuses both the deep OpenEXR file and the oversized dimensions before allocating image buffers or altering the active environment.

### Requirement: SWB6-079 Punctual lights instancing quantization and image selection

Where a glTF asset uses admitted punctual lights, GPU instancing, quantized attributes or WebP and AVIF image sources, the Jenevelle loader shall realize those extension semantics and refuse unknown required extensions without altering the active scene.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** glTF fixtures exercising KHR_lights_punctual emitters, EXT_mesh_gpu_instancing non-identity instance transforms, KHR_mesh_quantization normalized integer attributes, and EXT_texture_webp and EXT_texture_avif image source selectors.
- **WHEN** Load each fixture and compare the realized scene lights, instance transforms, decoded vertex positions and resolved textures against reference twins.
- **THEN** The loader realizes punctual light parameters, GPU instance transforms, quantized vertex attributes within the pinned tolerance of the float twin, and WebP or AVIF extension image sources in the committed scene.

#### Scenario: Negative control

- **GIVEN** An active rendered scene and three control assets: a quantized asset with its normalization flag dropped, a texture asset supplying only an EXT_texture_webp or EXT_texture_avif image source with no base source field, and an asset listing an unknown required extension paired with an optional-extension twin.
- **WHEN** Process each control asset through the glTF loader and inspect vertex accuracy, texture resolution, refusal diagnostics and the active scene frame hash.
- **THEN** Dropping the normalization flag fails position verification against the float twin, the extension-only image source resolves without rejecting an absent base source, and the unknown required extension yields a typed refusal with the active scene frame hash unchanged while the optional-extension twin loads.

### Requirement: SWB6-080 Transactional asset loading cancellation and cache verification

When an asynchronous asset load completes or cancels, the Jenevelle asset publisher shall expose only fully admitted assets matching the active request ticket and verified content digest.

Priority MUST.

Evidence ceiling L3m.

#### Scenario: Acceptance

- **GIVEN** An asynchronous asset loading pipeline backed by content-addressed OPFS and IndexedDB cache storage with request tickets, monotonic progress reporting and SHA-256 content digests.
- **WHEN** Complete an initial asset load followed by a repeated request for the same digest and inspect progress monotonicity, cache network requests, ticket alignment and published state.
- **THEN** The publisher verifies the content digest before atomic publication, exposes only the fully admitted asset matching the active ticket, reports monotonic progress and serves verified cache hits with zero network requests.

#### Scenario: Negative control

- **GIVEN** Three transactional fault scenarios: cancelling an in-flight load via its abort handle mid-decode, completing an older request ticket after a newer active ticket has settled, and tampering with bytes stored in a cached entry.
- **WHEN** Run all three fault scenarios through the asset publisher while recording GPU uploads and active scene asset bindings.
- **THEN** Mid-decode cancellation halts all subsequent uploads, the late older ticket is discarded without overwriting the active asset, and the tampered cached entry fails digest verification and is refused without publication.

### Requirement: SWB6-081 Offline file URL and strict CSP asset decoding

While running from a local file URL under the pinned strict Content Security Policy, the Jenevelle asset pipeline shall decode admitted assets from in-memory buffers without network requests, blob workers or policy violations.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A packaged single-file offline HTML bundle opened from a local file URL under the pinned strict Content Security Policy with embedded glTF, compressed codec, texture and HDR payloads in the embedded-assets block.
- **WHEN** Launch the bundle in Chromium with networking disabled and decode the embedded assets from in-memory buffers while capturing network events and Content Security Policy violations.
- **THEN** Every admitted asset decodes and renders from in-memory buffers via self-hosted WASM instantiation with zero network requests, zero blob workers and zero Content Security Policy violations.

#### Scenario: Negative control

- **GIVEN** Two faulted offline bundle variants running under the same pinned Content Security Policy: one planting a blob URL worker and one issuing an external fetch request.
- **WHEN** Execute both variants in Chromium and capture securitypolicyviolation events and pipeline refusal diagnostics.
- **THEN** The pinned policy blocks both the blob worker and the external fetch and records policy violations alongside typed pipeline refusal.
