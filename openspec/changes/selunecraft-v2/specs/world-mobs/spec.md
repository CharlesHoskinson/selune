# Spec Delta: SeluneCraft v2 World, Blocks, Mobs and Sky

## Purpose
Seeded biomes, caves and ore veins, flowing water, gravity sand and functional blocks, passive and hostile mobs with melee combat, and the day and night cycle with 8 lunar phases, block light and sky light for `games/selunecraft/src/world/`, `games/selunecraft/src/mesher/` and `games/selunecraft/src/entities/`.

## ADDED Requirements

### Requirement: Biomes, caves and ore veins (SC2-010)
When generating a world from a 64-bit seed, the SeluneCraft v2 world generator SHALL produce identical voxels for identical seeds with Moonmeadow, Silverpine Highlands, and Starlight Canyon biomes, surface cave entrances, and coal, iron, moonsteel, and Tears Crystal ore veins at fixed depth bands.

#### Scenario: Identical seeds give identical world hashes
- **GIVEN** two calls to `World::generate` with seed `20261128UL`
- **WHEN** the generator finishes both worlds and computes `World::world_hash`
- **THEN** both hashes are identical and each world is `112 x 48 x 112` voxels in 49 chunks

#### Scenario: All 3 biomes and 2 cave mouths appear
- **GIVEN** a world generated from the Shrine Vista seed preset
- **WHEN** the held-out worldgen suite classifies each surface column by biome and scans for caves
- **THEN** Moonmeadow, Silverpine Highlands and Starlight Canyon columns each occur
- **AND** at least 2 cave mouths break the surface

#### Scenario: Ores stay inside their depth bands
- **GIVEN** a world generated from any of the 4 seed presets
- **WHEN** the held-out worldgen suite records the `y` of every ore voxel
- **THEN** coal lies in `5..40`, iron in `4..28`, moonsteel in `2..14`, and Tears Crystal in `1..10` in clusters of 1 to 4 voxels

#### Scenario: Silverpine snow caps start above y = 38
- **GIVEN** a Silverpine Highlands column whose surface is at `y = 42`
- **WHEN** the generator places the surface block
- **THEN** the surface block is snow, and Silverpine columns with surface at or below `y = 38` carry grass or stone

### Requirement: Flowing water, gravity sand and functional blocks (SC2-011)
The SeluneCraft v2 block simulation SHALL spread flowing water up to 7 blocks horizontally from each source block, drop each unsupported sand block by 1 voxel per 50 ms simulation tick, and toggle placed doors between open and closed states on use.

#### Scenario: Water flows 7 blocks and stops
- **GIVEN** a flat stone floor and 1 water source block placed on it
- **WHEN** the scheduled-update queue runs until it is empty
- **THEN** flowing water with level nibbles 1 to 7 covers the voxels up to 7 blocks from the source and the 8th voxel stays Air

#### Scenario: The update queue processes at most 512 updates per tick
- **GIVEN** a flood that schedules 2000 block updates
- **WHEN** one 50 ms simulation tick runs
- **THEN** the block simulation processes 512 updates and keeps 1488 queued for later ticks

#### Scenario: Unsupported sand falls 1 voxel per tick
- **GIVEN** a Sand block at `y = 30` with Air below it down to a stone floor at `y = 25`
- **WHEN** 4 simulation ticks of 50 ms pass
- **THEN** the sand is a falling block entity at `y = 26` and lands as a Sand block at `y = 26` on the next tick

#### Scenario: A door toggles and changes collision
- **GIVEN** a closed 2-block-tall Moonwood Door
- **WHEN** the player uses the door
- **THEN** the door state is open and the player AABB passes through the door voxels
- **AND** a second use closes the door and restores its collision

#### Scenario: The block table holds 32 IDs
- **GIVEN** the v2 block table in `src/world/blocks.mbt`
- **WHEN** the held-out worldgen suite enumerates block IDs
- **THEN** it finds 32 IDs, including Torch with light 14, Moonwood Door, Moonstone Crafting Table, Silverfire Furnace and Moonstone Chest

### Requirement: Passive and hostile mobs with melee combat (SC2-012)
The SeluneCraft v2 entity system SHALL spawn Moon-Wisp and Glow-Sheep passive mobs on lit grass, spawn Umbra-Slime and Shadow-Stalker hostile mobs at night on blocks with light level below 8, and resolve each melee hit with damage, knockback, 500 ms invulnerability frames, and defined loot drops.

#### Scenario: Hostile mobs spawn only in the dark at night
- **GIVEN** a seeded night with `tod = 0.75` and two candidate grass blocks with light levels 7 and 8
- **WHEN** the entity system runs its hostile spawn pass
- **THEN** hostile mobs spawn only on the block with light level 7

#### Scenario: A sword hit applies damage, knockback and invulnerability
- **GIVEN** a Glow-Sheep with health 8 within 3 blocks of a player who holds a Wood Sword
- **WHEN** the player hits the sheep twice within 500 ms
- **THEN** the sheep takes 3 damage once, moves 0.4 blocks horizontally and 0.36 blocks vertically away, and ignores the second hit

#### Scenario: A killed mob drops its defined loot
- **GIVEN** a Shadow-Stalker with health 4
- **WHEN** the player hits it with a Stone Sword
- **THEN** the Shadow-Stalker is removed and 0 to 2 Shade Bone item entities spawn at its position

#### Scenario: The entity table stays within capacity
- **GIVEN** an entity table that holds 64 mobs and 256 item entities
- **WHEN** the spawn pass and a block break each request one more entity
- **THEN** the entity system refuses both requests and the table still holds 64 mobs and 256 item entities

#### Scenario: Pathfinding respects the node budget
- **GIVEN** a Shadow-Stalker chasing a player 16 blocks away behind a wall
- **WHEN** one simulation tick runs A* for that mob
- **THEN** the search expands at most 256 nodes within a 16-block radius

### Requirement: Day and night cycle, lunar phases and block light (SC2-013)
The SeluneCraft v2 sky system SHALL advance a continuous 20-minute day and night cycle through 8 Selune lunar phases that scale night brightness and hostile spawn rate, and propagate block light from torches, lanterns, and Tears Crystal from level 15 down by 1 per voxel.

#### Scenario: One day lasts 24000 ticks
- **GIVEN** `tod = 0.0` and lunar phase 0 (New Moon)
- **WHEN** 24000 simulation ticks of 50 ms pass
- **THEN** 20 minutes of game time have passed, `tod` is back at 0.0, and the lunar phase is 1

#### Scenario: Lunar phase scales night brightness and spawn rate
- **GIVEN** a night in New Moon and a night in Full Selune
- **WHEN** the sky system computes the night parameters
- **THEN** New Moon gives night brightness 0.15 and hostile spawn rate x1.5, and Full Selune gives 0.45 and x0.5

#### Scenario: Torch light decreases by 1 per voxel
- **GIVEN** a dark cave with no other light source
- **WHEN** the player places a Torch
- **THEN** the torch voxel has block light 14 and a voxel 5 steps away along open air has block light 9

#### Scenario: A block edit relights only nearby chunks
- **GIVEN** a world with all chunk dirty flags cleared
- **WHEN** the player places a block in chunk `(3, 3)`
- **THEN** only chunk `(3, 3)` and its neighbour chunks are relit and marked dirty

#### Scenario: Sky light reaches the mesher
- **GIVEN** an open-sky grass surface and a sealed cave floor
- **WHEN** the mesher packs vertices with the 11-float stride
- **THEN** the surface vertices carry sky light 15 and the cave floor vertices carry sky light 0
