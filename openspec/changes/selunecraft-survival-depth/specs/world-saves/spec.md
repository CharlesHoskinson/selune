## ADDED Requirements

### Requirement: SCG-001 Independent world saves

When SelûneCraft autosaves a world, the browser SHALL write to that world's save slot.

#### Scenario: Independent worlds with the same seed
- **GIVEN** a saved Survival world and a new world with the same seed in the same browser.
- **WHEN** the player edits the new world and an autosave runs.
- **THEN** both worlds appear in the world list with their own inventory and voxel edits.

#### Scenario: Failed replacement
- **GIVEN** a readable save and an unavailable storage quota.
- **WHEN** the player saves an edit.
- **THEN** the prior save remains readable and the player can export the edited world.
