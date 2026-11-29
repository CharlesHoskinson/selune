# Delivery milestones

## 1. Recovery and conservation

- [ ] SCG-001. Add independent world slots. Migrate the existing browser save with its voxel edits and inventory.
- [ ] SCG-002, SCG-007. Make the iron-fitted pick available in legacy and depleted worlds. Recompute the next obtainable step after a loss.
- [ ] SCG-003. Persist pending mob loot. Test capacity before and after reload.
- [ ] SCG-017. Validate support for both door halves. Exercise placement rejection and floor removal.
- [ ] Run the loss scenarios on the exact release bundle. Keep writes and inventory transfer atomic.

## 2. First-night play

- [ ] SCG-004, SCG-005, SCG-015. Complete keyboard play and inventory. Verify muted gameplay captions in the browser.
- [ ] SCG-006. Build the recipe journal from the real crafting and smelting rules.
- [ ] SCG-008, SCG-009. Add a return bearing and a named outpost that reports shelter conditions.
- [ ] SCG-010, SCG-018, SCG-019. Preview placement. Separate use from place. Check collision for the first partial block.
- [ ] Finish a Survival session from camp supplies to a built outpost with pointer lock unavailable.

## 3. Encounters and expeditions

- [ ] SCG-011. Add Starroot cultivation. Test harvest and reload.
- [ ] SCG-012, SCG-020. Separate combat outcomes from mining. Add a readable and avoidable Stalker strike.
- [ ] SCG-013, SCG-014. Generate a surface route and a cave round trip on each preset. Persist discovery rewards.
- [ ] SCG-016. Restore the shrine workshop. Prove bounded durability and check material consumption in the real repair path.
- [ ] Playtest one expedition, a return after reload, and a second expedition with the repaired tool.

## Verification

- [ ] Use moon prove for pure bounds and conservation contracts. Exercise application state and rollback through MoonBit tests.
- [ ] Record an exact candidate revision, preset seed, and browser result for each milestone. Promote requirements into the release manifest with their executable checks when the checks exist.
