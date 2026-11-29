# Spec Delta: SeluneCraft v2 Survival and Crafting

## Purpose
Survival and Creative rule sets, bounded health and hunger, oxygen and fall damage, death and respawn at the Moonstone Shrine, the 36-slot inventory, Moonstone Chest storage, hand and table crafting, Silverfire Furnace smelting, and hold-to-break mining with tool tiers for `games/selunecraft/src/survival/` and `games/selunecraft/src/survival/kernel/`.

## ADDED Requirements

### Requirement: Survival and Creative game modes (SC2-001)
When the player creates a world with the Survival or Creative rule set, the SeluneCraft v2 game kernel SHALL apply the selected rule set's damage, hunger, block drop, item consumption, and flight rules until the world is closed.

#### Scenario: Survival applies damage, hunger and item consumption
- **GIVEN** a world created with `GameMode::Survival` and a hotbar slot that holds 10 Stone
- **WHEN** the player places 1 Stone and later lands after a fall of 6 blocks
- **THEN** the slot holds 9 Stone and player health decreases by 3
- **AND** flight stays off and the `F` double-tap does not start flight

#### Scenario: Creative ignores damage except the deep void
- **GIVEN** a world created with `GameMode::Creative`
- **WHEN** the player lands after a fall of 20 blocks and then places 1 Stone
- **THEN** player health stays unchanged, hunger stays fixed at 20, and the slot count stays unchanged
- **AND** the player takes void damage only below `y = -64`

#### Scenario: Creative breaks instantly and drops nothing
- **GIVEN** a world created with `GameMode::Creative` and a Stone block in reach
- **WHEN** the player presses the break input on the Stone block
- **THEN** the block becomes Air in the same tick and no item entity spawns

### Requirement: Bounded health and hunger (SC2-002)
The SeluneCraft v2 survival kernel SHALL keep player health and player hunger as integers within the closed range 0 to 20 after every damage, healing, eating, and starvation update.

#### Scenario: Damage never drives health below 0
- **GIVEN** a Survival player with health 3
- **WHEN** the kernel applies 4 points of Shadow-Stalker damage through `@kernel.clamp_vital`
- **THEN** player health is 0 and the player enters the death state

#### Scenario: Eating never raises hunger above 20
- **GIVEN** a Survival player with hunger 17
- **WHEN** the player eats 1 Glow-Mutton that restores 6 hunger
- **THEN** player hunger is 20

#### Scenario: Starvation stops at 1 health in Moonmeadow difficulty
- **GIVEN** a Survival player in Moonmeadow difficulty with hunger 0 and health 3
- **WHEN** 12 seconds of game time pass
- **THEN** player health is 1 and stays at 1 while hunger stays at 0

### Requirement: Oxygen and fall damage (SC2-003)
If the player's eye voxel stays in water for more than 10 seconds or the player lands after a fall of more than 3 blocks in Survival mode, then the SeluneCraft v2 survival kernel SHALL apply 2 health points of drowning damage per second after oxygen reaches 0 and 1 health point of fall damage per block fallen beyond 3 blocks.

#### Scenario: Drowning starts after 10 bubbles drain
- **GIVEN** a Survival player with health 20 and 10 oxygen bubbles whose voxel at `floor(eyeY)` is `WATER`
- **WHEN** 13 seconds of game time pass with the eye voxel in water
- **THEN** oxygen is 0 and player health is 14

#### Scenario: Fall damage counts blocks beyond 3
- **GIVEN** a Survival player whose highest `y` since last standing on ground is 7.4 blocks above the landing `y`
- **WHEN** the player lands on solid ground
- **THEN** the kernel applies `max(0, floor(7.4) - 3)` = 4 health points of fall damage

#### Scenario: Landing in water resets fall distance
- **GIVEN** a Survival player falling 12 blocks toward a water surface
- **WHEN** the player enters the water voxel
- **THEN** fall distance resets to 0 and the kernel applies no fall damage

### Requirement: Death and respawn at the Moonstone Shrine (SC2-004)
If player health reaches 0 or the player falls below y = -16, then the SeluneCraft v2 survival kernel SHALL drop the backpack and hotbar contents as item entities at the death position and respawn the player at the Moonstone Shrine with 20 health, 20 hunger, and 10 oxygen.

#### Scenario: Death conserves every carried item
- **GIVEN** a Survival player with 5 non-empty slots that hold 140 items in total
- **WHEN** player health reaches 0
- **THEN** 5 item entities with the same item kinds and counts spawn at the death position and the inventory is empty
- **AND** the world item count plus the inventory item count is still 140

#### Scenario: The void below y = -16 kills and respawns the player
- **GIVEN** a Survival player who walks past the world edge with no invisible wall
- **WHEN** the player falls below `y = -16`
- **THEN** the death screen shows the cause and a Respawn button
- **AND** the Respawn button places the player at `(56.5, spawn_height(56, 56) + 0.1, 56.5)` with 20 health, 20 hunger and 10 oxygen

#### Scenario: Dropped item entities despawn after 5 minutes
- **GIVEN** item entities dropped at a death position
- **WHEN** 5 minutes of game time pass and no player picks them up
- **THEN** the entity system removes those item entities

### Requirement: Backpack and hotbar inventory with item conservation (SC2-005)
The SeluneCraft v2 inventory SHALL hold 27 backpack slots and 9 hotbar slots with at most 64 items per stack and 1 item per tool stack, and conserve the total count of each item kind across every pickup, drop, split, merge, and slot move.

#### Scenario: Pickup fills a partial stack first and leaves the remainder
- **GIVEN** slot 3 holds 60 Cobblestone, all other slots hold items of other kinds, and an item entity of 10 Cobblestone lies 1.2 blocks from the player
- **WHEN** the player walks within 1.5 blocks of the item entity
- **THEN** slot 3 holds 64 Cobblestone and the item entity holds 6 Cobblestone

#### Scenario: Merge keeps the item total and the stack cap
- **GIVEN** two slots that hold 40 and 50 Planks
- **WHEN** the player left-clicks to merge them through `@kernel.merge_stacks(40, 50, 64)`
- **THEN** the result is `(64, 26)` and the Planks total stays 90

#### Scenario: Tools never stack
- **GIVEN** a hotbar slot that holds 1 Stone Pickaxe
- **WHEN** the player places a second Stone Pickaxe onto that slot
- **THEN** the slot still holds 1 Stone Pickaxe and the second pickaxe stays on the cursor

### Requirement: Moonstone Chest storage (SC2-006)
When the player transfers items between the inventory and a Moonstone Chest, the SeluneCraft v2 container system SHALL move whole or partial stacks into the 27 chest slots without creating or destroying items and persist the chest contents with the chest block position.

#### Scenario: Shift-click moves a whole stack into the chest
- **GIVEN** an open Moonstone Chest with 27 empty slots and an inventory slot that holds 64 Coal
- **WHEN** the player shift-clicks the Coal slot
- **THEN** the first chest slot holds 64 Coal and the inventory slot is empty

#### Scenario: Chest contents persist by block position
- **GIVEN** a Moonstone Chest at `(40, 20, 41)` that holds 12 Raw Iron
- **WHEN** the player saves the world and loads the save
- **THEN** the chest at `(40, 20, 41)` holds 12 Raw Iron

#### Scenario: Breaking a chest drops its contents
- **GIVEN** a Moonstone Chest that holds 3 non-empty slots
- **WHEN** the player breaks the chest block
- **THEN** 3 item entities with the same kinds and counts spawn and the container entry for that position is removed

### Requirement: Hand and Moonstone Crafting Table recipes (SC2-007)
When the player confirms a recipe in the 2x2 hand grid or the 3x3 Moonstone Crafting Table, the SeluneCraft v2 crafting system SHALL consume exactly the recipe inputs and add exactly the recipe output in one atomic step, and refuse a craft whose output lacks a free inventory slot.

#### Scenario: Hand grid crafts planks from a log
- **GIVEN** the 2x2 hand grid holds 1 Wood log and the inventory has a free slot
- **WHEN** the player confirms the planks recipe
- **THEN** the grid holds 0 Wood logs and the inventory gains 4 Planks in the same step

#### Scenario: Tier 3 pickaxe needs the crafting table
- **GIVEN** the player holds 3 moonsteel ingots and 2 sticks and no Moonstone Crafting Table is open
- **WHEN** the player arranges the pickaxe pattern
- **THEN** the 2x2 hand grid shows no output, because the pattern needs the 3x3 grid

#### Scenario: Full inventory refuses the craft
- **GIVEN** all 36 inventory slots hold full stacks of other item kinds
- **WHEN** the player confirms a Torch recipe
- **THEN** the crafting system consumes no input and adds no output

#### Scenario: The recipe book covers the 4 tool tiers
- **GIVEN** the recipe data in `src/survival/recipes.mbt`
- **WHEN** the held-out crafting suite counts the recipes
- **THEN** the book holds at least 24 recipes, including a pickaxe, axe, shovel and sword for each of Wood, Stone, Moonsteel and Silverfire

### Requirement: Silverfire Furnace smelting (SC2-008)
While a Silverfire Furnace holds fuel and a smeltable input, the SeluneCraft v2 furnace system SHALL burn fuel and convert 1 input item into 1 output item after each 10 seconds of burn time, and stop smelting at a full 64-item output slot.

#### Scenario: One coal smelts 8 raw iron
- **GIVEN** a Silverfire Furnace with 8 Raw Iron in the input slot and 1 Coal in the fuel slot
- **WHEN** 80 seconds of burn time pass with the chunk loaded and the game not paused
- **THEN** the output slot holds 8 Iron Ingots, the input slot is empty, and the furnace state is `Idle`

#### Scenario: A full output slot stops smelting
- **GIVEN** a Burning furnace whose output slot holds 64 Glass and whose input slot holds Sand
- **WHEN** 10 more seconds of burn time pass
- **THEN** the output slot still holds 64 Glass and the input slot count is unchanged

#### Scenario: Pausing freezes furnace progress
- **GIVEN** a Burning furnace 4 seconds into a 10-second smelt
- **WHEN** the player opens the pause menu for 30 seconds and then resumes
- **THEN** the smelt progress is still 4 seconds

### Requirement: Hold-to-break mining with tool tiers and durability (SC2-009)
While the player holds the break input on a breakable block, the SeluneCraft v2 mining system SHALL advance break progress through 4 crack stages over the block hardness divided by the held tool speed, then drop the tier-gated item for that block and decrease the held tool durability by 1.

#### Scenario: A Stone Pickaxe mines iron ore in stages
- **GIVEN** a Survival player who holds a Stone Pickaxe with durability 132 and aims at Iron ore
- **WHEN** the player holds the break input for the block hardness divided by tool speed 4
- **THEN** the crack decal shows stages at 25 %, 50 %, 75 % and 100 %, the block drops 1 Raw Iron, and the pickaxe durability is 131

#### Scenario: Moving the crosshair resets progress
- **GIVEN** a `BreakProgress` record at 60 % on a Stone block
- **WHEN** the player moves the crosshair to a different block
- **THEN** the elapsed break time for the new block starts at 0

#### Scenario: An under-tier tool takes 5 times as long and drops nothing
- **GIVEN** a Survival player who holds a Wood Pickaxe and aims at Moonsteel ore
- **WHEN** the player holds the break input until the block breaks
- **THEN** the break takes 5 times the tier-matched time and no item entity spawns

#### Scenario: A tool at 0 durability leaves its slot
- **GIVEN** a Wood Pickaxe with durability 1
- **WHEN** the player breaks 1 Stone block with it
- **THEN** the hotbar slot is empty and 1 Cobblestone item entity spawns
