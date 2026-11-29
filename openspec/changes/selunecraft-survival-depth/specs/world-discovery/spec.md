## ADDED Requirements

### Requirement: SCG-008 Return to the shrine

While the shrine bearing is enabled, SelûneCraft SHALL display the direction from the player to the Moonstone Shrine.

#### Scenario: Return after reload
- **GIVEN** a completed camp and a saved position with the shrine out of sight.
- **WHEN** the player reloads and turns.
- **THEN** the active bearing continues to point to the shrine.

### Requirement: SCG-013 Reach optional destinations

When a new Survival world generates, SelûneCraft SHALL place a reachable highland observatory and a reachable canyon lightwell.

#### Scenario: Distinct rewards
- **GIVEN** each of the presets 42, 1337 and 777 in a new Survival world.
- **WHEN** the player follows the shrine trail cues.
- **THEN** the player can walk to both destinations and recover a different reward at each.

#### Scenario: Round trip
- **GIVEN** a marked prospect cave and a suitable pickaxe.
- **WHEN** the player follows the route, mines its deposit and returns.
- **THEN** the player reaches the surface without Creative flight.

### Requirement: SCG-014 Keep discovery rewards spent

When the player reloads a world after claiming a destination reward, SelûneCraft SHALL preserve that reward's claimed state.

#### Scenario: Revisit the observatory
- **GIVEN** an observatory reward claimed before save.
- **WHEN** the player reloads and returns.
- **THEN** the discovery remains in the journal and its reward is unavailable.
