# Chunk recycling and sparse props

## ADDED Requirements

### Requirement: SWBP-016 Inclusive chunk window

The Jenevelle parallax chunk planner shall construct the exact inclusive window for the visible layer interval.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** Positive chunk width, a valid ahead value and intervals that start on and between boundaries on either side of zero.
- **WHEN** Compute the windows from the signed visible interval.
- **THEN** First and last equal the profiled floor quotients minus and plus ahead, respectively.

#### Scenario: Negative control

- **GIVEN** A control excludes the upper endpoint or truncates negative division toward zero.
- **WHEN** Run the exact boundary and negative-origin cases. Submit a separate profile with ahead below 2.
- **THEN** Each mutated endpoint disagrees with the integer oracle. The planner refuses the insufficient margin.

### Requirement: SWBP-017 Bounded active capacity

The Jenevelle parallax chunk planner shall bound active capacity by the admitted viewport profile.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A profile with a finite maximum visible width and largest permitted ahead value.
- **WHEN** Pan near the origin, jump across a distant span and repeat the jumps at the negative edge of the supported coordinate range.
- **THEN** The live slot count stays within the derived window bound and work depends on old and new windows.

#### Scenario: Negative control

- **GIVEN** A control allocates an intervening slot for each crossed index.
- **WHEN** Jump far enough that crossed indices exceed the derived capacity.
- **THEN** The live allocator or the work counter detects the violation.

### Requirement: SWBP-018 Bidirectional recycling

When a viewport update changes a chunk window, the Jenevelle parallax chunk planner shall reconcile the active slots to the new window.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** Overlapping and disjoint windows with forward and reverse moves.
- **WHEN** Compare the identity and lifetime trace after each update.
- **THEN** Retained indices stay active, entering indices acquire one slot and exiting indices free one slot with no gap or duplicate.

#### Scenario: Negative control

- **GIVEN** A control skips an exit on reversal or inserts the entering index twice.
- **WHEN** Replay the boundary reversal and compare slot and release counts.
- **THEN** The checker detects the leak or duplicate.

### Requirement: SWBP-019 Sparse deterministic mapping

Where a layer uses sparse props, the Jenevelle parallax chunk planner shall map each chunk index to its deterministic piece or empty slot.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A fixed layer and seed, with a map that includes empty and occupied indices.
- **WHEN** Visit the same signed indices in different orders and after a backend replacement.
- **THEN** Each index returns the same piece or empty result, and empty slots submit no sprite.

#### Scenario: Negative control

- **GIVEN** A control uses the order of entry to pick a prop or allocates a sprite for an empty slot.
- **WHEN** Run the reversed visit order.
- **THEN** The piece identity or draw count fails.

### Requirement: SWBP-020 Recycling distance vector

When the camera follows the SpriteCook recycling trace, the Jenevelle parallax chunk planner shall match the profiled coverage and spawn counts.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The pinned 320 px view, 64 px chunks, ahead 2 and scroll 0, 1 and 1.45.
- **WHEN** Sample 0 to 3997 to 0 px in 7 px increments with both endpoints included for each leg.
- **THEN** The 1144 samples retain 10 active slots and at least 128 px of coverage per edge, with 0, 124 and 180 spawns after initial fill.

#### Scenario: Negative control

- **GIVEN** A control adds or removes an inclusive endpoint from the window.
- **WHEN** Replay all samples and compare live counts and margins.
- **THEN** The control detects the first deviation from 10 slots or the required margins.

### Requirement: SWBP-021 Return lifetime balance

When the camera completes the SpriteCook return trace, the Jenevelle parallax chunk planner shall restore the initial set of live indices.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** The same trace with a ledger of allocations made after the initial fill.
- **WHEN** Inspect the active set and the allocation and release counts at the original camera position.
- **THEN** Each outbound allocation is freed exactly once by the end of the return. Each leg frees as many slots as it spawns after initial fill. The final indices and counts match the initial fill.

#### Scenario: Negative control

- **GIVEN** A control leaves one outbound slot live at the turn return.
- **WHEN** Compare the final live set and outstanding allocation identities.
- **THEN** The checker identifies the surplus slot or leaked instance.
