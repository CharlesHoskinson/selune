# SelûneCraft survival depth

## Why

Prospector’s Camp gives a new player a route to the first Moonsteel pickaxe. The next release should let that player recover after losing it, establish an outpost, and return with a reason to explore again.

The [feature diff](feature-diff.md) compares those outcomes with Minecraft Java Survival. It records existing SelûneCraft behavior, gaps, and the proposed response.

## What changes

- Protect each world's save. Keep mob loot when the item pool fills.
- Add an iron-based recovery route. Show recipes and let the journal point to obtainable prerequisites.
- Let players mine, fight, build, and craft without pointer lock.
- Validate fixture supports, show the placement result before committing, and let players register an outpost.
- Add renewable food and readable hostile attacks. Give expeditions a return bearing and persistent rewards.

## Impact

- Reuse MoonBit game rules for keyboard and pointer input.
- Add versioned world state for save slots, pending loot, crops, and discoveries.
- Keep browser audio captions driven by gameplay events.
- Bind each EARS ID to a scenario in the [draft requirements manifest](requirements.json). The matching task remains open until its acceptance evidence passes.
