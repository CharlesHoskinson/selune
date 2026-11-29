# Spec Delta: SeluneCraft v2 Persistence and Audio

## Purpose
Deterministic world save and load in the `selunecraft-save/2` format, the pause and settings screens, and the ElevenLabs Studio audio cue sheet with its Web Audio mixer for `games/selunecraft/src/web/`, `games/selunecraft/web/` and `games/selunecraft/audio-cue-sheet.json`.

## ADDED Requirements

### Requirement: Deterministic world save, load and settings (SC2-014)
When the player saves a world, the SeluneCraft v2 persistence system SHALL write a versioned JSON delta of changed voxels, inventory, containers, entities, time, and seed to localStorage and to an exportable file, so that loading the delta onto the same seed reproduces an identical world hash.

#### Scenario: Save and load reproduce the world hash
- **GIVEN** a world from seed `20261128` with 300 edited voxels, 2 chests and 1 furnace
- **WHEN** the player saves, closes the world, and loads the save
- **THEN** `World::world_hash` after loading equals the hash before saving
- **AND** inventory, containers, furnace progress, entities, `tod` and `lunar_phase` equal their saved values

#### Scenario: An unedited world saves in under 2 KiB
- **GIVEN** a fresh world from `World::generate(seed)` with no edits
- **WHEN** the persistence system writes the save
- **THEN** the JSON has `schema` equal to `selunecraft-save/2`, an empty `voxel_delta`, and a size under 2048 bytes

#### Scenario: The voxel delta is sorted
- **GIVEN** a world with edits at voxel indexes 900, 12 and 450
- **WHEN** the persistence system writes the save
- **THEN** `voxel_delta` holds the `[index, id, meta]` triples in the order 12, 450, 900

#### Scenario: Autosave runs every 60 seconds and on visibilitychange
- **GIVEN** an open world with autosave on
- **WHEN** 60 seconds of play pass and later the page fires `visibilitychange`
- **THEN** the persistence system writes the save to localStorage twice

#### Scenario: Export and import round-trip a file
- **GIVEN** a saved world
- **WHEN** the player exports it and imports the downloaded `.selunecraft.json` file
- **THEN** the imported world hash equals the exported world hash

#### Scenario: R asks for confirmation before regenerating
- **GIVEN** an open world with unsaved edits
- **WHEN** the player presses `R`
- **THEN** the game shows a confirmation dialog and keeps the world unchanged until the player confirms

### Requirement: ElevenLabs Studio audio cue sheet and mixer (SC2-015)
The SeluneCraft v2 audio mixer SHALL play the 23 cues of `audio-cue-sheet.json` through separate music, ambience, and effects buses at each cue's target loudness, crossfade the day and midnight music beds over 4 seconds at dusk and dawn, and pan each spatial cue by listener position.

#### Scenario: The cue sheet holds 23 cues in 3 groups
- **GIVEN** `games/selunecraft/audio-cue-sheet.json`
- **WHEN** `games/selunecraft/tools/mbt` (`moon run --target native . -- validate`) reads it
- **THEN** it finds 2 music beds for `music_v2_5`, 3 looping ambience beds and 18 one-shot effects for `eleven_text_to_sound_v3`

#### Scenario: Music beds crossfade over 4 seconds at dusk
- **GIVEN** the day bed `music_day_meadow.mp3` playing on the music bus
- **WHEN** `tod` crosses dusk
- **THEN** the mixer ramps the day bed gain to 0 and the midnight bed `music_astral_midnight.mp3` gain to its target over 4 seconds

#### Scenario: Each cue routes to its own bus
- **GIVEN** the mixer graph built in `web/audio.js`
- **WHEN** the mixer plays a music cue, an ambience cue and an effect cue
- **THEN** each source connects to the music, ambience or effects bus gain that matches its category, and each bus connects to the underwater low-pass filter, the compressor and the master gain

#### Scenario: Underwater low-pass follows the eye test
- **GIVEN** a player whose eye voxel enters water
- **WHEN** the mixer reads the eye-in-water signal
- **THEN** the underwater BiquadFilter low-pass cutoff is 800 Hz until the eye voxel leaves water

#### Scenario: Spatial cues pan by listener position
- **GIVEN** an Umbra-Slime 6 blocks to the left of the listener
- **WHEN** the mixer plays `mob_slime`
- **THEN** the cue passes through a PannerNode at the slime position and the left channel is louder than the right channel

#### Scenario: Footsteps follow the surface block
- **GIVEN** a player walking on Sand
- **WHEN** the player walks 0.45 blocks
- **THEN** the mixer plays `step_sand` with a playback rate between 0.92 and 1.08
