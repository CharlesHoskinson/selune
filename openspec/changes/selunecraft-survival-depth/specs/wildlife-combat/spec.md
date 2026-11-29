## ADDED Requirements

### Requirement: SCG-003 Keep mob loot when item storage is full

When a lethal hit produces more loot than the item pool can hold, SelûneCraft SHALL record each undelivered drop.

#### Scenario: Full item pool
- **GIVEN** a Glow-Sheep and a full item pool with no compatible stack.
- **WHEN** the player kills the sheep, saves, reloads and frees two item slots.
- **THEN** the undelivered meat and fleece enter the world exactly once.

### Requirement: SCG-011 Grow Starroot

When a planted and watered Starroot bed reaches moonrise, SelûneCraft SHALL advance its growth by one stage.

#### Scenario: Repeat harvest
- **GIVEN** a mature Starroot bed.
- **WHEN** the player harvests it and replants the cutting.
- **THEN** the harvest provides food and the cutting starts a new growth cycle.

#### Scenario: Save a crop
- **GIVEN** a seedling in an intact bed.
- **WHEN** the player saves and reloads before moonrise.
- **THEN** growth resumes from the saved stage without an extra harvest.

### Requirement: SCG-012 Classify an attack before mining

When an attack selects a temporarily invulnerable mob, SelûneCraft SHALL keep the input in combat until the press ends.

#### Scenario: Invulnerable target in front of ore
- **GIVEN** a mob in its invulnerability window with a mineable block behind it.
- **WHEN** the player presses and holds attack.
- **THEN** the game shows a glance and gives the block no mining progress.

### Requirement: SCG-020 Signal a Stalker strike

When a Shadow-Stalker commits to a strike, SelûneCraft SHALL show the attack direction before impact.

#### Scenario: Read and evade
- **GIVEN** a Stalker in range on a flat path.
- **WHEN** the player sees the cue and leaves the attack path before impact.
- **THEN** the strike misses.
