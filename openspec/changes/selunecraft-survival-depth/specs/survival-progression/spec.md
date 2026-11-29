## ADDED Requirements

### Requirement: SCG-002 Recover the Moonsteel upgrade

When a Survival player finishes mining Moonsteel ore with an iron-fitted pickaxe, SelûneCraft SHALL drop Raw Moonsteel.

#### Scenario: Legacy world bootstrap
- **GIVEN** a legacy Survival save with a stone pickaxe, reachable iron and no Moonsteel equipment.
- **WHEN** the player mines iron, smelts it and fits a pickaxe at a crafting table.
- **THEN** that pickaxe can harvest Moonsteel without camp supplies.

#### Scenario: Successful upgrade
- **GIVEN** a depleted camp with no eligible pickaxe and reachable iron.
- **WHEN** the player repeats the iron route and mines the marked Moonsteel seam.
- **THEN** the mined block produces its usual drop and the camp can complete.

### Requirement: SCG-006 Inspect available recipes

When the player opens the recipe journal at a fixture, SelûneCraft SHALL display the recipes that can use that fixture.

#### Scenario: Find Moonsteel Pickaxe
- **GIVEN** a player at a crafting table with three ingots and one stick.
- **WHEN** the player opens the Moonsteel Pickaxe entry.
- **THEN** the journal shows the pattern and the missing stick without changing inventory.

#### Scenario: Check a primed furnace
- **GIVEN** a furnace primed with iron for Silverfire.
- **WHEN** the player inspects its current recipe.
- **THEN** the UI identifies the Tears Shard input and expected Silverfire output.

### Requirement: SCG-007 Recover a blocked objective

When the tracked survival objective loses an available prerequisite, the journal SHALL show an obtainable recovery step.

#### Scenario: Lost pickaxe
- **GIVEN** a player on the Moonsteel mining step with no eligible pickaxe or camp supplies.
- **WHEN** the player reloads the world.
- **THEN** the journal directs the player to the iron recovery route.

### Requirement: SCG-016 Repair equipment at the shrine

When the player confirms a valid repair at the restored shrine workshop, SelûneCraft SHALL restore the tool's durability within its tier limit.

#### Scenario: Valid repair
- **GIVEN** a worn tool, the matching repair material and a restored workshop.
- **WHEN** the player confirms repair.
- **THEN** the material is consumed once and durability increases without exceeding the maximum.

#### Scenario: Invalid repair
- **GIVEN** a worn tool and too little material.
- **WHEN** the player tries to confirm repair.
- **THEN** inventory and durability remain unchanged.
