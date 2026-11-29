## ADDED Requirements

### Requirement: SCG-004 Play without pointer lock

While pointer lock is unavailable, the game SHALL accept keyboard controls for aiming, attacking, mining and using fixtures.

#### Scenario: Unlocked survival
- **GIVEN** a browser that refuses pointer lock.
- **WHEN** the player looks at a stone block, mines it and uses a nearby chest through the assigned keys.
- **THEN** stone drops and the chest opens without an accepted pointer-lock request.

#### Scenario: Cancel held input
- **GIVEN** a held mining key and a partly mined block.
- **WHEN** the player opens a modal or the browser loses focus.
- **THEN** mining stops until a new press.

### Requirement: SCG-005 Operate inventory with the keyboard

When the player activates a focused inventory slot with Enter or Space, the inventory SHALL apply the same transfer as a primary click.

#### Scenario: Craft without a mouse
- **GIVEN** a keyboard-focused crafting grid with the required items in the bag.
- **WHEN** the player transfers each ingredient and activates the output.
- **THEN** one item is crafted and focus remains on a usable slot.

### Requirement: SCG-015 Caption gameplay cues

While gameplay captions are enabled, SelûneCraft SHALL display eligible audio events as text even with audio muted.

#### Scenario: Directional warning
- **GIVEN** a muted game with captions enabled.
- **WHEN** a hostile warning occurs on the player's left.
- **THEN** the caption names the warning and points left without starting an audio stream.
