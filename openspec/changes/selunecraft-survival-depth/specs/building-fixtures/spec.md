## ADDED Requirements

### Requirement: SCG-009 Register a player-built outpost

When a Survival player registers a lit and enclosed room, SelûneCraft SHALL save the outpost name and position.

#### Scenario: Named outpost
- **GIVEN** an enclosed lit room with a closed door.
- **WHEN** the player registers it, leaves, saves and reloads.
- **THEN** the outpost name and return marker persist.

#### Scenario: Opened shelter
- **GIVEN** a registered lit room with an operable door.
- **WHEN** the player opens the door.
- **THEN** the room reports exposed and its marker remains available.

### Requirement: SCG-010 Preview build placement

When the player aims a placeable item at a surface, SelûneCraft SHALL preview the target face and the placement validity.

#### Scenario: Obstructed fixture
- **GIVEN** a selected fixture and a target occupied by the player.
- **WHEN** the player tries to place it.
- **THEN** the preview indicates blocked placement and inventory stays unchanged.

#### Scenario: Wall-mounted light
- **GIVEN** a torch and a valid side face.
- **WHEN** the player aims at the face and places the torch.
- **THEN** the preview and the resulting torch use the same face.

### Requirement: SCG-017 Reject unsupported doors

If a door placement has no solid floor, then SelûneCraft SHALL reject the placement without consuming the door.

#### Scenario: Wall face above air
- **GIVEN** a selected door aimed at a valid wall face with Air below the lower cell.
- **WHEN** the player attempts placement.
- **THEN** both target cells remain unchanged and the held door count stays the same.

#### Scenario: Floor removed
- **GIVEN** an intact door on a solid floor.
- **WHEN** the floor is mined in Survival.
- **THEN** both halves are removed and at most one door item is recovered.

### Requirement: SCG-018 Choose placement on an interactive block

When the player uses explicit placement on a valid fixture face, SelûneCraft SHALL place the selected item in the previewed cell.

#### Scenario: Build against a chest
- **GIVEN** a chest face, a valid adjacent cell and a selected plank.
- **WHEN** the player invokes explicit placement.
- **THEN** one plank is placed and the chest stays closed.

### Requirement: SCG-019 Build with partial-height blocks

When the player places a Moonwood half block, SelûneCraft SHALL use half the height of a full block for collision.

#### Scenario: Half-height roof and floor
- **GIVEN** a new half block placed below a full-height opening.
- **WHEN** the player saves, reloads and walks over it.
- **THEN** its shape and head clearance match the preview.
