# Tasks: hearth-assets

## 1. Specification (this change)

- [ ] 1.1 161 EARS requirements (HAS-001..HAS-161) in requirements.json with uid and statement_digest, one spec.md per capability (13). Lint each spec.md with the factory EARS linter `--openspec --require-ids`; run `drwatt --root openspec/changes/hearth-assets validate`. Results in run/receipts/W2-05-ASSETS.json.
- [ ] 1.2 libs/hearth/obligations_assets.mars, one open row per requirement; `./bin/selune mars check`.
- [ ] 1.3 coverage.tsv (one row per row of the five coverage TSVs); `node checks/coverage_check.mjs`: 0 unmapped, 0 unknown ids.
- [ ] 1.4 Positive controls: one requirement deleted shows a count mismatch; one coverage row deleted reports 1 unmapped row.
- [ ] 1.5 Owner sign-off on EXC-HAS-001.
- [ ] 1.6 Owner rulings on BG-01 (fetch op family shared with hearth-3d), BG-06, BG-09. The started-load counts pinned by issues 12756 and 20651 are decided by the council (Q5b, Q5-rule): Hearth fixes both (HAS-077, HAS-158); owner sign-off pending.

## 2. Implementation, one task per requirement

### asset-ids-handles

- [ ] HAS-001 Asset index bit packing: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-ids-handles HAS-001`.
- [ ] HAS-002 Generational index reuse: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-ids-handles HAS-002`.
- [ ] HAS-003 Default and invalid asset ids: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-ids-handles HAS-003`.
- [ ] HAS-004 Untyped asset id conversion: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-ids-handles HAS-004`.
- [ ] HAS-005 Asset id equality order and hash: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-ids-handles HAS-005`.
- [ ] HAS-006 Handle kinds and accessors: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-ids-handles HAS-006`.
- [ ] HAS-007 Handle equality order and hash: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-ids-handles HAS-007`.
- [ ] HAS-008 Untyped handle conversion: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-ids-handles HAS-008`.
- [ ] HAS-009 Strong handle drop and asset release: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-ids-handles HAS-009`.
- [ ] HAS-010 Handle templates: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-ids-handles HAS-010`.
- [ ] HAS-011 Reflected handle round trip: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-ids-handles HAS-011`.
- [ ] HAS-012 Reflected asset access: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-ids-handles HAS-012`.
- [ ] HAS-013 Handle serialisation: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-ids-handles HAS-013`.
- [ ] HAS-014 Render asset usages: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-ids-handles HAS-014`.
- [ ] HAS-159 Reflected handle apply type check: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-ids-handles HAS-159`.

### asset-storage

- [ ] HAS-015 Add asset to collection: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-storage HAS-015`.
- [ ] HAS-016 Insert by id: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-storage HAS-016`.
- [ ] HAS-017 Stale generation rejection: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-storage HAS-017`.
- [ ] HAS-018 Asset lookup and iteration: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-storage HAS-018`.
- [ ] HAS-019 Tracked mutable access: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-storage HAS-019`.
- [ ] HAS-020 Asset removal: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-storage HAS-020`.
- [ ] HAS-021 Strong handle from id: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-storage HAS-021`.
- [ ] HAS-022 Asset events: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-storage HAS-022`.
- [ ] HAS-023 Load failure events: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-storage HAS-023`.
- [ ] HAS-024 Asset tracking pass: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-storage HAS-024`.
- [ ] HAS-025 Asset changed filter: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-storage HAS-025`.
- [ ] HAS-026 World asset shortcuts: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-storage HAS-026`.
- [ ] HAS-027 Asset dependency visiting: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-storage HAS-027`.
- [ ] HAS-028 Asset type registration: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-storage HAS-028`.
- [ ] HAS-160 Mutable iteration events: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-storage HAS-160`.

### asset-paths

- [ ] HAS-029 Asset path parsing: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-paths HAS-029`.
- [ ] HAS-030 Asset path syntax errors: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-paths HAS-030`.
- [ ] HAS-031 Asset path label and source editing: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-paths HAS-031`.
- [ ] HAS-032 Asset path parent: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-paths HAS-032`.
- [ ] HAS-033 Asset path resolution: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-paths HAS-033`.
- [ ] HAS-034 Embedded path resolution: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-paths HAS-034`.
- [ ] HAS-035 Asset path extensions: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-paths HAS-035`.
- [ ] HAS-036 Unapproved path classification: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-paths HAS-036`.

### asset-io

- [ ] HAS-037 Asset reader contract: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-io HAS-037`.
- [ ] HAS-038 Asset writer contract: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-io HAS-038`.
- [ ] HAS-039 Source change events and watchers: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-io HAS-039`.
- [ ] HAS-040 In-memory byte readers: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-io HAS-040`.
- [ ] HAS-041 Meta file path: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-io HAS-041`.
- [ ] HAS-042 Asset source ids: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-io HAS-042`.
- [ ] HAS-043 Asset source builders: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-io HAS-043`.
- [ ] HAS-044 Asset source collection: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-io HAS-044`.
- [ ] HAS-045 Default source on native: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-io HAS-045`.
- [ ] HAS-046 Default source on wasm-gc: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-io HAS-046`.
- [ ] HAS-047 HTTP reader status mapping: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-io HAS-047`.
- [ ] HAS-048 Default file watcher: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-io HAS-048`.
- [ ] HAS-049 In-memory directory: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-io HAS-049`.
- [ ] HAS-050 Gated reader: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-io HAS-050`.
- [ ] HAS-051 Processor-gated reads: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-io HAS-051`.
- [ ] HAS-052 Web asset sources: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-io HAS-052`.
- [ ] HAS-053 Web asset cache: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-io HAS-053`.
- [ ] HAS-054 Embedded asset registry: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-io HAS-054`.
- [ ] HAS-055 Embedded asset paths: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-io HAS-055`.
- [ ] HAS-056 Embedded asset watching: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-io HAS-056`.

### asset-server

- [ ] HAS-057 Asset plugin defaults: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-server HAS-057`.
- [ ] HAS-058 Asset server construction: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-server HAS-058`.
- [ ] HAS-059 Meta check settings: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-server HAS-059`.
- [ ] HAS-060 Unapproved path loading: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-server HAS-060`.
- [ ] HAS-061 Loader registration and resolution: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-server HAS-061`.
- [ ] HAS-062 Loader preregistration: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-server HAS-062`.
- [ ] HAS-063 Path load deduplication: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-server HAS-063`.
- [ ] HAS-064 Load states: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-server HAS-064`.
- [ ] HAS-065 Failure propagation: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-server HAS-065`.
- [ ] HAS-066 Loaded predicates: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-server HAS-066`.
- [ ] HAS-067 Empty path load: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-server HAS-067`.
- [ ] HAS-068 Load errors: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-server HAS-068`.
- [ ] HAS-069 Handle lookup by path and id: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-server HAS-069`.
- [ ] HAS-070 Load cancellation: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-server HAS-070`.
- [ ] HAS-071 Reload and hot reload: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-server HAS-071`.
- [ ] HAS-072 Runtime asset add: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-server HAS-072`.
- [ ] HAS-073 Folder loading: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-server HAS-073`.
- [ ] HAS-074 Load builder: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-server HAS-074`.
- [ ] HAS-075 Waiting for assets: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-server HAS-075`.
- [ ] HAS-076 Default loader meta file: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-server HAS-076`.
- [ ] HAS-077 Labeled sub-asset loads: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-server HAS-077`.
- [ ] HAS-078 Missing handle provider: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-server HAS-078`.
- [ ] HAS-158 Reload guard for a still-alive asset: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-server HAS-158`.

### asset-loading

- [ ] HAS-079 Asset loader contract: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-loading HAS-079`.
- [ ] HAS-080 Loaded asset values: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-loading HAS-080`.
- [ ] HAS-081 Labeled assets in a load context: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-loading HAS-081`.
- [ ] HAS-082 Load context dependencies: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-loading HAS-082`.
- [ ] HAS-083 Nested immediate loads: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-loading HAS-083`.
- [ ] HAS-084 Unapproved nested loads: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-loading HAS-084`.
- [ ] HAS-085 Asset meta files: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-loading HAS-085`.

### asset-processing

- [ ] HAS-086 Processor state: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-processing HAS-086`.
- [ ] HAS-087 Processor registry: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-processing HAS-087`.
- [ ] HAS-088 Asset processing: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-processing HAS-088`.
- [ ] HAS-089 Load transform and save: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-processing HAS-089`.
- [ ] HAS-090 Hash-based reprocessing: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-processing HAS-090`.
- [ ] HAS-091 Processed folder cleanup: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-processing HAS-091`.
- [ ] HAS-092 Processor transaction log: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-processing HAS-092`.
- [ ] HAS-093 Default processor meta files: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-processing HAS-093`.
- [ ] HAS-094 Reading processed and source assets: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-processing HAS-094`.
- [ ] HAS-095 Asset transformers: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-processing HAS-095`.
- [ ] HAS-096 Asset savers: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-processing HAS-096`.
- [ ] HAS-097 Saved asset builder: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement asset-processing HAS-097`.

### image-core

- [ ] HAS-098 Default image: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-core HAS-098`.
- [ ] HAS-099 Image construction: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-core HAS-099`.
- [ ] HAS-100 Image size queries: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-core HAS-100`.
- [ ] HAS-101 Image resize and reinterpretation: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-core HAS-101`.
- [ ] HAS-102 Array texture from stacked images: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-core HAS-102`.
- [ ] HAS-103 Pixel access: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-core HAS-103`.
- [ ] HAS-104 Image clear: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-core HAS-104`.
- [ ] HAS-105 Image format conversion: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-core HAS-105`.
- [ ] HAS-106 Compressed format support: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-core HAS-106`.
- [ ] HAS-107 Image sampler descriptors: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-core HAS-107`.
- [ ] HAS-108 Image plugin: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-core HAS-108`.
- [ ] HAS-109 Image file formats: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-core HAS-109`.
- [ ] HAS-110 Image decode from buffer: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-core HAS-110`.
- [ ] HAS-111 Dynamic image conversion: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-core HAS-111`.
- [ ] HAS-112 Serialised image transfer: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-core HAS-112`.

### image-loaders

- [ ] HAS-113 Image loader settings: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-loaders HAS-113`.
- [ ] HAS-114 Image loader errors: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-loaders HAS-114`.
- [ ] HAS-115 Array layout on load: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-loaders HAS-115`.
- [ ] HAS-116 HDR and EXR loading: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-loaders HAS-116`.
- [ ] HAS-117 KTX2 loading: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-loaders HAS-117`.
- [ ] HAS-118 Basis Universal transcoding: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-loaders HAS-118`.
- [ ] HAS-119 DDS loading: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-loaders HAS-119`.
- [ ] HAS-120 Image saving: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-loaders HAS-120`.
- [ ] HAS-121 Compressed image saver: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-loaders HAS-121`.
- [ ] HAS-122 Compressed image saver defaults: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-loaders HAS-122`.
- [ ] HAS-123 Compressed output format choice: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-loaders HAS-123`.
- [ ] HAS-124 Compressed BC format choice: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement image-loaders HAS-124`.

### texture-atlas

- [ ] HAS-125 Grid atlas layout: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement texture-atlas HAS-125`.
- [ ] HAS-126 Atlas sections: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement texture-atlas HAS-126`.
- [ ] HAS-127 Atlas sources: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement texture-atlas HAS-127`.
- [ ] HAS-128 Atlas builder: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement texture-atlas HAS-128`.
- [ ] HAS-129 Dynamic atlas builder: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement texture-atlas HAS-129`.

### shader

- [ ] HAS-130 Shader constructors: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement shader HAS-130`.
- [ ] HAS-131 WESL import paths: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement shader HAS-131`.
- [ ] HAS-132 Shader references: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement shader HAS-132`.
- [ ] HAS-133 Shader loader: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement shader HAS-133`.
- [ ] HAS-134 Shader definition values: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement shader HAS-134`.
- [ ] HAS-135 Shader cache compilation: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement shader HAS-135`.
- [ ] HAS-136 Shader import availability: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement shader HAS-136`.
- [ ] HAS-137 Shader cache invalidation: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement shader HAS-137`.
- [ ] HAS-138 Library definition scoping: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement shader HAS-138`.
- [ ] HAS-139 Shader compile error names: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement shader HAS-139`.

### clipboard

- [ ] HAS-140 Clipboard plugin: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement clipboard HAS-140`.
- [ ] HAS-141 Clipboard read handle: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement clipboard HAS-141`.
- [ ] HAS-142 Clipboard text: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement clipboard HAS-142`.
- [ ] HAS-143 Clipboard images: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement clipboard HAS-143`.
- [ ] HAS-144 Clipboard errors: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement clipboard HAS-144`.

### audio

- [ ] HAS-145 Audio plugin: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement audio HAS-145`.
- [ ] HAS-146 Playback presets: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement audio HAS-146`.
- [ ] HAS-147 Playback setting builders: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement audio HAS-147`.
- [ ] HAS-148 Start of playback: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement audio HAS-148`.
- [ ] HAS-149 End of playback cleanup: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement audio HAS-149`.
- [ ] HAS-150 Spatial listener and scale: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement audio HAS-150`.
- [ ] HAS-151 Sink controls: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement audio HAS-151`.
- [ ] HAS-152 Spatial sink positions: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement audio HAS-152`.
- [ ] HAS-153 Volume conversion: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement audio HAS-153`.
- [ ] HAS-154 Volume adjustment: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement audio HAS-154`.
- [ ] HAS-155 Volume arithmetic: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement audio HAS-155`.
- [ ] HAS-156 Audio sources and loader: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement audio HAS-156`.
- [ ] HAS-157 Pitch tones: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement audio HAS-157`.
- [ ] HAS-161 Undecodable audio source: implement in libs/hearth with tests on native and wasm-gc; wire `checks/requirement audio HAS-161`.

## 3. Follow-ups

- [ ] 3.1 Quint candidate: load state propagation (HAS-064, HAS-065, HAS-066); invariant: recursive Loaded implies every reachable dependency Loaded.
- [ ] 3.2 Quint candidate: handle lifetime and index recycling (HAS-002, HAS-009, HAS-017); invariant: no live handle refers to a recycled generation.
- [ ] 3.3 Quint candidate: processor transaction log recovery (HAS-092, HAS-090).
- [ ] 3.4 Quint candidate: shader cache invalidation (HAS-137, HAS-136).
- [ ] 3.5 Hand BG-01..BG-12 to the wiring track as proposals; no edit to jenevelle-wasm-gc-wiring here.
- [ ] 3.6 Generator for the Asset and VisitAssetDependencies derives and type ids.
