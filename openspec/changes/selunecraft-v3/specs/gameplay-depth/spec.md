# Spec Delta: SelûneCraft v3 Gameplay depth and feature parity

## Purpose

Survival progression tiers, Astral Forge smelting, Moonwell attunement bound to the lunar phase, lunar conduit power networks, data-defined creature ecology, the eight-phase Selûne cycle and validated data packs. Genre mechanics only; all names are SelûneCraft originals.

## ADDED Requirements

### Requirement: SC3-C-001 Tiered tool progression

The SelûneCraft game shall drop each non-starter tier material in Survival only for tools of the preceding tier or a higher tier.

#### Scenario: Acceptance

- **GIVEN** the tier table from wood to Silverfire
- **WHEN** each tier material is mined in Survival with each tool
- **THEN** each non-starter material drops only for the preceding tier or higher and starter materials drop for every tool

#### Scenario: Negative control

- **GIVEN** a tier table where moonsteel ore drops for a wooden tool
- **WHEN** the progression check runs
- **THEN** it reports the skipped tier

### Requirement: SC3-C-002 Astral forge smelting

When an Astral Forge has fuel, a smeltable input and room for the recipe output, the SelûneCraft game shall convert the input into the recipe output after the recipe cook time.

#### Scenario: Acceptance

- **GIVEN** an Astral Forge with one Moonsteel Ore and one coal
- **WHEN** the recipe cook time passes
- **THEN** the output slot holds one Moonsteel Ingot

#### Scenario: Negative control

- **GIVEN** the same forge without fuel
- **WHEN** the cook time passes
- **THEN** the input stays unchanged

### Requirement: SC3-C-003 Phase-bound attunement

When the player attunes a tool at a Moonwell, the SelûneCraft game shall choose the attunement only from the table of the current lunar phase.

#### Scenario: Acceptance

- **GIVEN** a full-moon phase and a Moonwell
- **WHEN** the player attunes a sword
- **THEN** the attunement is one of the full-moon entries

#### Scenario: Negative control

- **GIVEN** a new-moon phase
- **WHEN** the player attunes the same sword
- **THEN** no full-moon-only attunement is possible

### Requirement: SC3-C-004 Lunar conduit decay

The SelûneCraft game shall set each lunar conduit block to the maximum of zero and the source strength minus path length over all paths from active sources.

#### Scenario: Acceptance

- **GIVEN** a line of 10 conduit blocks and a branch that joins a stronger path, from sources of strength 8
- **WHEN** the network settles
- **THEN** each block holds the greatest value over its paths and never more than 8

#### Scenario: Negative control

- **GIVEN** a branch that is cut from its source, and a network with a cycle
- **WHEN** each network settles
- **THEN** the cut blocks fall to 0, the cycle holds no extra strength, and a mutant that keeps stale strength fails

### Requirement: SC3-C-005 Deterministic conduit updates

When two or more conduit blocks change in one tick, the SelûneCraft game shall apply the updates in an order that depends only on the block positions.

#### Scenario: Acceptance

- **GIVEN** a tick with 3 conduit changes queued in two different insertion orders
- **WHEN** the tick runs
- **THEN** the resulting network states are identical

#### Scenario: Negative control

- **GIVEN** a build that applies updates in insertion order
- **WHEN** the two orders run
- **THEN** the states differ and the test fails

### Requirement: SC3-C-006 Data-defined creature spawning

The SelûneCraft game shall spawn each creature only in the biomes, light levels and lunar phases that its creature definition lists.

#### Scenario: Acceptance

- **GIVEN** a ShadowStalker definition limited to dark Silverpine nights and a seeded fixture that produces both permitted and forbidden spawn attempts
- **WHEN** spawning runs over many ticks
- **THEN** at least one ShadowStalker spawns and every spawn matches the listed biome, light and phase

#### Scenario: Negative control

- **GIVEN** a definition without a lunar phase list
- **WHEN** the pack is loaded
- **THEN** the definition is rejected

### Requirement: SC3-C-007 Eight-phase lunar cycle

When the world clock crosses in-game midnight, the SelûneCraft game shall advance the lunar phase by one step of its eight-phase cycle.

#### Scenario: Acceptance

- **GIVEN** day 0 at the new moon on the production clock, and the save loader
- **WHEN** 16 midnights and 16 day wraps pass, and a save made just before midnight and one made just after are each reloaded through the save loader
- **THEN** the phase advances once per midnight, never at the day wrap, the sequence repeats exactly twice, and each reloaded save resumes with the phase it was saved with

#### Scenario: Negative control

- **GIVEN** a save made just before midnight and a loader mutant that applies the transition twice
- **WHEN** the save reloads and midnight passes
- **THEN** the phase advances by two and the test fails

### Requirement: SC3-C-008 Full-moon spawn weights

While the moon is full, the SelûneCraft game shall apply the full-moon spawn weights from the lunar phase table.

#### Scenario: Acceptance

- **GIVEN** the full-moon phase and a seeded spawn fixture
- **WHEN** spawning runs
- **THEN** observed spawn counts match the full-moon weights within the fixture tolerance

#### Scenario: Negative control

- **GIVEN** the waning gibbous phase
- **WHEN** the same fixture runs
- **THEN** the full-moon weights are not used

### Requirement: SC3-C-009 Validated data packs

The SelûneCraft game shall load blocks, items, recipes, creatures and loot tables only from versioned data packs that pass schema validation.

#### Scenario: Acceptance

- **GIVEN** a data pack with a valid manifest and schema version
- **WHEN** the game loads it
- **THEN** its blocks and recipes are available

#### Scenario: Negative control

- **GIVEN** a data pack with a recipe that names an unknown item
- **WHEN** the game loads it
- **THEN** the pack is rejected with the item name and nothing from it loads

### Requirement: SC3-C-010 Configurable day length

The SelûneCraft game shall run the day and night cycle at the day length that the world settings define.

#### Scenario: Acceptance

- **GIVEN** world settings with a day length of 24 real minutes as an example
- **WHEN** one in-game day passes
- **THEN** 24 real minutes have elapsed within one tick

#### Scenario: Negative control

- **GIVEN** world settings without a day length
- **WHEN** the world loads
- **THEN** the documented default day length applies and is reported in the settings

### Requirement: SC3-C-011 Recipe unlocks for tools

When a player crafts a tool, the SelûneCraft crafting system shall require an unlocked recipe and all of its listed ingredients.

#### Scenario: Acceptance

- **GIVEN** an unlocked Moonsteel pickaxe recipe and its ingredients
- **WHEN** the player crafts it
- **THEN** the pickaxe is made and the ingredients are consumed

#### Scenario: Negative control

- **GIVEN** a locked recipe with all ingredients present
- **WHEN** the player crafts it
- **THEN** nothing is made and no ingredient is consumed

### Requirement: SC3-C-012 Forge output blocked

If the forge output slot cannot accept the recipe output, then the SelûneCraft game shall keep the input in the forge.

#### Scenario: Acceptance

- **GIVEN** a fuelled Astral Forge with a smeltable input, and two blocked outputs: a full stack of the same output and an unrelated item
- **WHEN** the cook time passes, then the output slot is emptied
- **THEN** the input stays unchanged while blocked, and after the slot is emptied exactly one output is made and the input is consumed once

#### Scenario: Negative control

- **GIVEN** a forge that consumes input regardless of the output slot
- **WHEN** the same state runs
- **THEN** the input is consumed with no output and the test fails

### Requirement: SC3-C-013 Lunar switches drive actuators

When a player toggles a lunar switch, the SelûneCraft game shall update each connected actuator after the conduit network settles.

#### Scenario: Acceptance

- **GIVEN** a lunar switch wired to a moonlit door and a lamp
- **WHEN** the player toggles the switch
- **THEN** both actuators change state once after the network settles

#### Scenario: Negative control

- **GIVEN** an actuator that reads the network before it settles
- **WHEN** the switch toggles
- **THEN** the actuator flickers or misses the change and the test fails

### Requirement: SC3-C-014 Creature stimulus behaviour

When a creature detects one or more listed stimuli on a tick, the SelûneCraft creature controller shall enter the state that the priority order of its behaviour definition selects.

#### Scenario: Acceptance

- **GIVEN** a GlowSheep definition where a nearby player with wheat (follow) outranks a passing UmbraSlime (flee)
- **WHEN** both stimuli happen on one tick
- **THEN** the sheep enters the follow state

#### Scenario: Negative control

- **GIVEN** a definition with two stimuli of equal priority and different states
- **WHEN** the pack is loaded
- **THEN** the definition is rejected as ambiguous

### Requirement: SC3-C-015 Default day length

If a world save has no day-length setting, then the SelûneCraft game shall use the v2 default of 20 real minutes per in-game day.

#### Scenario: Acceptance

- **GIVEN** a save without a day-length setting
- **WHEN** it loads and one in-game day passes
- **THEN** 20 real minutes have elapsed within one tick

#### Scenario: Negative control

- **GIVEN** a loader that uses 0 for a missing setting
- **WHEN** the save loads
- **THEN** time does not advance and the test fails

### Requirement: SC3-C-016 Invalid day length

If a day-length setting is zero, negative or malformed, then the SelûneCraft game shall reject the setting and keep the previous day length or, at initial load, the 20-minute default.

#### Scenario: Acceptance

- **GIVEN** a live edit to 0, -5 and "abc" minutes with a previous day length of 30 minutes, and a save whose stored day length is "abc" loaded at startup
- **WHEN** each setting is applied and the save is loaded
- **THEN** each live edit is rejected and the day length stays 30 minutes, and the startup load uses the 20-minute default and reports the invalid value

#### Scenario: Negative control

- **GIVEN** a build that accepts 0
- **WHEN** the setting is applied
- **THEN** time stops and the test fails

### Requirement: SC3-C-017 Moonglows spawn with the player

When the player spawns or respawns, the SelûneCraft game shall place the two Moonglows within 2 blocks of the player.

#### Scenario: Acceptance

- **GIVEN** the production new-world, load and respawn paths in src/web
- **WHEN** the player appears in each case
- **THEN** both Moonglows are within 2 blocks of the player on the first tick

#### Scenario: Negative control

- **GIVEN** each of the three production hooks removed in turn
- **WHEN** the matching path runs
- **THEN** no Moonglow is within 2 blocks and the test fails

### Requirement: SC3-C-018 Moonglows follow slowly

While the shared centre of the Moonglows is more than 2.5 blocks and at most 24 blocks from the player, the SelûneCraft game shall move that centre toward the player at no more than 3.0 metres per second.

#### Scenario: Acceptance

- **GIVEN** a player who walks 20 blocks at 5.4 metres per second and then stops, driven through the production game tick, and a pair at exactly 24 blocks
- **WHEN** the walk and 10 further seconds pass
- **THEN** the centre never moves faster than 3.0 metres per second, falls behind during the walk, settles 2.5 blocks from the player, and the pair at 24 blocks follows normally

#### Scenario: Negative control

- **GIVEN** a build that snaps the Moonglows to the player each tick
- **WHEN** the same walk runs
- **THEN** the centre moves at the player speed and the test fails

### Requirement: SC3-C-019 Moonglows catch up when left behind

If the shared centre of the Moonglows is more than 24 blocks from the player, then the SelûneCraft game shall return the Moonglows to within 2 blocks of the player.

#### Scenario: Acceptance

- **GIVEN** a player who sprints away and a player who falls 40 blocks, through the production game tick, and a pair placed 24.1 blocks away
- **WHEN** the distance exceeds 24 blocks
- **THEN** the Moonglows are placed within 2 blocks of the player within one second in every case

#### Scenario: Negative control

- **GIVEN** a build without the catch-up rule
- **WHEN** the player sprints for 60 seconds
- **THEN** the Moonglows are left far behind and the test fails

### Requirement: SC3-C-020 Moonglows are not creatures

The SelûneCraft game shall exclude the Moonglows from the mob cap, from damage and from block collision.

#### Scenario: Acceptance

- **GIVEN** 63 counted mobs and both Moonglows present, with the production attack and movement paths
- **WHEN** one mob spawn, then another, then an attack on a Moonglow and a Moonglow path through a wall
- **THEN** the 64th mob spawns, the next spawn fails at the cap, the Moonglow takes no damage, and it passes through the wall

#### Scenario: Negative control

- **GIVEN** a build that charges both Moonglows to the mob pool
- **WHEN** 62 counted mobs exist and a 63rd spawn is attempted
- **THEN** the spawn fails at the cap and the test fails
