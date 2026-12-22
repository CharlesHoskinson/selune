## ADDED Requirements

### Requirement: REG-01 Derived local workspace closure

When the provisional RC verifier builds a tool in an isolated workspace, the verifier shall populate the workspace with every local module in the tool's transitive dependency closure derived from moon.mod files at the approved tree, never from a hand-kept list.

Priority MUST. Evidence ceiling L2.

#### Scenario: Acceptance for A transitive import

- **GIVEN** Warden imports the coordinator and the coordinator imports libs/toolchain
- **WHEN** the verifier plans the Warden build
- **THEN** the workspace contains libs/toolchain exactly once

#### Scenario: Negative control

- **GIVEN** a dependency reachable only through another module is removed from the plan
- **WHEN** the check runs
- **THEN** it refuses the affected record and reports the mismatch

### Requirement: REG-02 Fail closed on missing or mismatched workspace module

If a local module in a tool's moon.mod dependency closure is missing, untracked, or fails name or version matching at the approved tree, then the provisional RC verifier shall fail with a specific diagnostic before invoking any build.

Priority MUST. Evidence ceiling L2.

#### Scenario: Acceptance for Reject an untracked replacement

- **GIVEN** a required module is absent from the approved tree and present on disk
- **WHEN** the verifier resolves the dependency
- **THEN** it identifies the missing tracked module and invokes no build

#### Scenario: Negative control

- **GIVEN** a local module has the wrong version
- **WHEN** the check runs
- **THEN** it refuses the affected record and reports the mismatch

### Requirement: REG-03 Eliminate hardcoded member lists and record workspace receipts

When the provisional RC verifier builds or caches a local tool, the verifier shall derive every workspace member list and source-tree cache key from the approved tree's moon.mod closure and record the source root, raw temporary moon.work, sha256, exact command and terminal receipt for each tool.

Priority MUST. Evidence ceiling L2.

#### Scenario: Acceptance for Invalidate a stale cache entry

- **GIVEN** a dependency changed while the tool sources stayed the same
- **WHEN** the verifier computes the cache key
- **THEN** the key changes and the receipt identifies the workspace bytes and command

#### Scenario: Negative control

- **GIVEN** a cached receipt refers to a different dependency tree
- **WHEN** the check runs
- **THEN** it refuses the affected record and reports the mismatch

### Requirement: WF-01 Full gate set on exact final tree before release decision

When evaluating a Silverfire v1.1 release decision, the coordinator and replay runner shall execute the full gate set, including provisional RC --live-tools, on the exact candidate tree and record implementation, independent review, replay and release eligibility separately.

Priority MUST. Evidence ceiling L1.

#### Scenario: Acceptance for Exclude an earlier success

- **GIVEN** a successful live replay belongs to another tree
- **WHEN** the coordinator evaluates eligibility
- **THEN** the earlier result receives no release credit and the current live replay remains required

#### Scenario: Negative control

- **GIVEN** the live result names an earlier revision
- **WHEN** the check runs
- **THEN** it refuses the affected record and reports the mismatch
