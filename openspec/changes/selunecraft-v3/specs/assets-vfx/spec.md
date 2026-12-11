# Spec Delta: SelûneCraft v3 Blender asset and VFX contracts

## Purpose

Scale, axis, texel density, triangle budgets, export formats, rigs, twin-pole colour tokens, VFX budgets, emissive rules, origins, import verification and viewmodels. Asset cards live in the handoff packet `selune-audit/2026-12-04-selunecraft-v3-handoff/outputs/02-BLENDER-ASSET-AND-VFX-SPECS.md`.

## ADDED Requirements

### Requirement: SC3-D-001 Scale and axis contract

If a model export does not use 1.0 metre per block and +Y up, then the SelûneCraft asset pipeline shall reject the model.

#### Scenario: Acceptance

- **GIVEN** an export whose metadata states 1 block = 1.0 m and +Y up
- **WHEN** the import check runs
- **THEN** the model is accepted

#### Scenario: Negative control

- **GIVEN** an export in centimetres with +Y up, and an export in metres with +Z up
- **WHEN** each is checked
- **THEN** each is rejected and names its own error

### Requirement: SC3-D-002 Texel density contract

If a textured model has a texel density that differs from 16 texels per block by more than 1 texel, then the SelûneCraft asset pipeline shall reject the model.

#### Scenario: Acceptance

- **GIVEN** a creature atlas of declared size whose UV texels per world-space metre measure 16 per block, and exports at exactly 15 and 17
- **WHEN** the density check runs
- **THEN** all three are accepted

#### Scenario: Negative control

- **GIVEN** exports measuring 14 and 18 texels per block
- **WHEN** the density check runs
- **THEN** both are rejected

### Requirement: SC3-D-003 Triangle budgets

If a model exceeds the triangle budget of its asset class, then the SelûneCraft asset pipeline shall reject the model.

#### Scenario: Acceptance

- **GIVEN** a shipping Citrine Solar Orb at its card budget of 96 triangles
- **WHEN** the budget check runs
- **THEN** it passes, and the same orb with one more triangle fails

#### Scenario: Negative control

- **GIVEN** a creature of 6,000 triangles and a budget of 1,500
- **WHEN** the budget check runs
- **THEN** the model is rejected with both numbers

### Requirement: SC3-D-004 Runtime package format

The SelûneCraft asset pipeline shall export every asset as a glTF 2.0 binary source and as a runtime package that holds one tri6 triangle list for a static model or one tri6 list per part plus a versioned parts manifest for a rigid-part model.

#### Scenario: Acceptance

- **GIVEN** a finished static orb and a finished rigid-part GlowSheep
- **WHEN** the export recipe runs
- **THEN** the orb has one .tri6.bin, its .tri6.json and a .glb; the sheep has one .tri6.bin per part, a parts manifest with parent, rest offset and clips, and a .glb

#### Scenario: Negative control

- **GIVEN** a rigid-part export without its parts manifest
- **WHEN** the import check runs
- **THEN** the package is rejected for the missing manifest

### Requirement: SC3-D-005 Creature rigs and clips

The SelûneCraft asset pipeline shall export each creature with the parts and animation clips that its asset card lists.

#### Scenario: Acceptance

- **GIVEN** the GlowSheep asset card and its export
- **WHEN** the rig check composes each clip pose, including one pitch pose and one roll pose
- **THEN** every listed part and clip exists with the listed frame count and the composed poses match the card

#### Scenario: Negative control

- **GIVEN** an export without the graze clip
- **WHEN** the rig check runs
- **THEN** the export is rejected

### Requirement: SC3-D-006 Twin pole colour tokens

The SelûneCraft asset pipeline shall build the Citrine Solar Orb and the Bluish-White Lunar Orb only from the colour tokens of their own design pole.

#### Scenario: Acceptance

- **GIVEN** the two orb exports and their palettes
- **WHEN** the token check runs
- **THEN** every solar colour is a waxing token and every lunar colour is a silverfire, silver or midnight token

#### Scenario: Negative control

- **GIVEN** a lunar orb that uses the moonglow aquamarine #38E8C6
- **WHEN** the token check runs
- **THEN** the export is rejected

### Requirement: SC3-D-007 VFX budgets

The SelûneCraft VFX system shall keep each effect within the particle count and overdraw budget of its effect card.

#### Scenario: Acceptance

- **GIVEN** the Moonglow ribbon effect card
- **WHEN** the effect plays for 10 seconds
- **THEN** the live particle count and overdraw stay within the card budget

#### Scenario: Negative control

- **GIVEN** a ribbon effect that spawns without a cap
- **WHEN** it plays for 10 seconds
- **THEN** the budget check fails

### Requirement: SC3-D-008 Emissive bloom threshold

While bloom is enabled, the SelûneCraft VFX system shall render Moonglow and shrine emissives above the bloom threshold and all terrain below that threshold.

#### Scenario: Acceptance

- **GIVEN** a bloom-enabled night frame with the Moonglows, a shrine beacon and lit terrain
- **WHEN** the luminance buffer is read
- **THEN** only emissive pixels exceed the bloom threshold

#### Scenario: Negative control

- **GIVEN** a terrain material with emissive strength 1.0
- **WHEN** the same frame renders
- **THEN** terrain pixels exceed the threshold and the test fails

### Requirement: SC3-D-009 Model origins

The SelûneCraft asset pipeline shall place the origin of each grounded model at its base centre and the origin of each floating model at the centre of its core body.

#### Scenario: Acceptance

- **GIVEN** a GlowSheep export and a Lunar Orb export
- **WHEN** the origin check runs
- **THEN** the sheep origin is at its foot plane centre and the orb origin is at the centre of its core body, with shards and wake excluded

#### Scenario: Negative control

- **GIVEN** a GlowSheep export with its origin at the head
- **WHEN** the origin check runs
- **THEN** the export is rejected

### Requirement: SC3-D-010 Import matches export metadata

If the recomputed triangle count or bounds of an imported asset differ from its pinned export metadata, then the SelûneCraft asset pipeline shall reject that asset.

#### Scenario: Acceptance

- **GIVEN** a Moonglow runtime buffer whose recomputed count and bounds equal its .tri6.json
- **WHEN** the import check runs
- **THEN** the asset is accepted

#### Scenario: Negative control

- **GIVEN** a buffer with one triangle removed, still under the card budget, and a buffer with one vertex moved past the recorded bounds, both with metadata unchanged
- **WHEN** each is imported
- **THEN** each is rejected for the metadata mismatch

### Requirement: SC3-D-011 Viewmodel layout

The SelûneCraft asset pipeline shall export each first-person viewmodel in the gear mesh layout with the grip pivot at the model origin.

#### Scenario: Acceptance

- **GIVEN** a new Moonsteel spear viewmodel
- **WHEN** the viewmodel check runs
- **THEN** its buffer length is a multiple of 18 floats and the grip point is at the origin

#### Scenario: Negative control

- **GIVEN** a viewmodel with the pivot at the blade tip
- **WHEN** the check runs
- **THEN** it is rejected

### Requirement: SC3-D-012 Release inventory check

When an asset release is checked, the SelûneCraft asset pipeline shall validate exactly one shipping entry for every concrete asset, variant and effect in the v3 inventory.

#### Scenario: Acceptance

- **GIVEN** the v3 inventory of concrete assets, variants and effects
- **WHEN** the release check runs
- **THEN** each member has one entry with card and member id, package or effect definition, recomputed digest, original-asset provenance and passing receipts

#### Scenario: Negative control

- **GIVEN** an inventory missing the small UmbraSlime variant while the UmbraSlime family is present
- **WHEN** the release check runs
- **THEN** the check fails and names the missing member

### Requirement: SC3-D-013 Moonglow orbit choreography

The SelûneCraft VFX system shall keep the two Moonglows 180 degrees apart in phase around their shared centre.

#### Scenario: Acceptance

- **GIVEN** the twin orbit fixture in a browser at varying frame times
- **WHEN** it runs for 60 seconds while the submitted orb poses are recorded
- **THEN** the phase difference of the submitted poses stays at 180 degrees within the fixture tolerance

#### Scenario: Negative control

- **GIVEN** one orb clock skewed by one frame
- **WHEN** the same fixture runs
- **THEN** the phase assertion fails

### Requirement: SC3-D-014 Simultaneous effects budget

While the simultaneous-effects fixture runs, the SelûneCraft VFX system shall admit every particle request within the 512-particle pool without recycling a live particle.

#### Scenario: Acceptance

- **GIVEN** both spell families, ambient motes, water splashes, weather, Moonglow wakes, shrine beacons, crystal resonance and mining and hit feedback at synchronized peaks, with every emitter cap on
- **WHEN** the fixture plays for 10 seconds while demand after emitter caps and before pool admission, admitted particles and recycled live slots are recorded per frame
- **THEN** admitted equals demand, demand stays within 512 and no live slot is recycled

#### Scenario: Negative control

- **GIVEN** the same fixture with the weather limit during spells removed, so uncapped demand exceeds 512
- **WHEN** it plays
- **THEN** the record shows demand above the pool or a recycled live slot and the check fails

### Requirement: SC3-D-015 Reject non-finite or out-of-range data

If an imported asset contains a non-finite position or colour value or a colour outside 0 to 1, then the SelûneCraft asset pipeline shall reject that asset.

#### Scenario: Acceptance

- **GIVEN** a Moonglow runtime buffer with finite positions and colours of 0.0 and 1.0
- **WHEN** the import check runs
- **THEN** the asset is accepted

#### Scenario: Negative control

- **GIVEN** buffers with a NaN position, an infinite colour, a colour of -0.01 and a colour of 1.01
- **WHEN** each is imported
- **THEN** the non-finite buffers are rejected before any colour or bounds comparison, the out-of-range colours are rejected during colour validation, and every error is raised before the metadata comparison
