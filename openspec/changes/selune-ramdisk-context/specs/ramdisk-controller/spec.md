# RAM disk controller

## ADDED Requirements

### Requirement: SRC-001 Unified Memory Telemetry

When an operator requests status, Selûne SHALL report host memory, PSI, scratch usage, GPU process observations and their availability.

#### Scenario: Healthy status

- **GIVEN** valid meminfo, memory PSI, mount and GPU process fixtures
- **WHEN** the operator requests text and machine-readable status
- **THEN** both report consistent amounts, units, sample times and severity

#### Scenario: Unavailable GPU counters

- **GIVEN** a supported unified-memory host without aggregate or per-process GPU counters
- **WHEN** status runs
- **THEN** it uses kernel host telemetry, marks the GPU observation unavailable and excludes unavailable values from admission arithmetic

### Requirement: SRC-002 Memory and Disk Admission

When an operation requests scratch resources, Selûne SHALL check fresh host telemetry, disk governor state, current usage and configured CPU and GPU headroom.

#### Scenario: Pressure thresholds

- **GIVEN** fresh telemetry below the critical MemAvailable floor or above the critical PSI threshold and a declared GPU job
- **WHEN** a new RAM growth operation is requested
- **THEN** the controller rejects unsafe growth and reports the limiting observation

#### Scenario: Unregistered demand

- **GIVEN** stale memory telemetry or an unknown GPU budget during a high-memory job
- **WHEN** a worktree or context index requests extra RAM
- **THEN** it denies growth until telemetry and a budget are available

#### Scenario: Stage copy ceiling

- **GIVEN** the mount has a known amount of free scratch bytes
- **WHEN** stage requests more than 80 percent of that amount
- **THEN** admission fails without creating a workspace

### Requirement: SRC-003 Owner Authorized Privilege

When a request changes the mount or invokes a destructive override, Selûne SHALL require explicit owner authorization for that action and its parameters.

#### Scenario: Owner acks

- **GIVEN** an owner-authorized resize for one mount and a different requested size
- **WHEN** the operator reuses the authorization
- **THEN** the helper rejects the request before a system change

#### Scenario: Agent role

- **GIVEN** an agent session requests setup, resize, teardown or force
- **WHEN** the dispatcher receives the request
- **THEN** it returns an owner action outcome without prompting for sudo or changing system units

### Requirement: SRC-004 Tmpfs Mount and Resize

When the owner configures scratch storage, Selûne SHALL verify mount identity, bounded size and noswap or an explicit owner-approved swap policy.

#### Scenario: Default mount

- **GIVEN** a supported kernel and no installed scratch mount
- **WHEN** the owner approves the generated default plan
- **THEN** the effective tmpfs is noswap and its size is at most the lesser of 32 GiB and 30 percent of MemTotal

#### Scenario: Resize guard

- **GIVEN** a populated mount with byte and inode usage
- **WHEN** the user proposes a shrink below usage or an incompatible swap remount
- **THEN** the helper rejects it and the original mount and data remain available

### Requirement: SRC-005 Worktree Lifecycle

When a Git workspace uses scratch, Selûne SHALL use a linked worktree and keep its Git objects and refs in the registered SSD repository.

#### Scenario: Worktree persistence

- **GIVEN** a linked worktree and a configured durable repository
- **WHEN** the owner or agent under repo policy commits reviewed changes
- **THEN** the commit is reachable on the SSD after loss of the RAM mount

#### Scenario: Worktree retirement

- **GIVEN** a clean merged worktree and a separate dirty or busy worktree
- **WHEN** the controller receives remove or prune
- **THEN** it retires the eligible registration and reports the ineligible worktree without removing its changes

### Requirement: SRC-006 Staged Workspace Baseline

When a supported non-Git directory is staged, Selûne SHALL register its canonical roots and content baseline and provide a read-only change preview.

#### Scenario: Baseline preview

- **GIVEN** a registered origin, changed staged file and added disk file
- **WHEN** the operator requests diff
- **THEN** it distinguishes additions, modifications, conflicts and proposed deletions with no writes to the origin

#### Scenario: Unsupported source

- **GIVEN** a Git directory, nested mount or escaping path in the source
- **WHEN** the operator tries to stage it in unmanaged copy mode
- **THEN** registration fails and source files remain untouched

### Requirement: SRC-007 Conflict Checked Flush

When a staged workspace flushes, Selûne SHALL publish a complete SSD generation only after checking the source baseline and syncing the prepared tree.

#### Scenario: Disk conflict

- **GIVEN** the registered SSD origin changed after stage
- **WHEN** the operator requests a normal flush
- **THEN** the controller reports the mismatch, keeps the prior durable tree and retains the staged changes

#### Scenario: Publication and recovery

- **GIVEN** an eligible managed origin with both scratch and SSD writer exclusion and a crash at each publication barrier
- **WHEN** the next controller starts
- **THEN** it distinguishes the complete prior and proposed generations and never treats a partial tree as committed

#### Scenario: Deletion scope

- **GIVEN** a plan removes a file or replaces an externally changed baseline
- **WHEN** an owner authorizes a specific reviewed manifest
- **THEN** the helper applies only that authorized plan and retains the previous complete generation for recovery

### Requirement: SRC-008 Periodic Staged Checkpoints

When a staged workspace has unsaved changes, Selûne SHALL periodically save a verified SSD checkpoint without replacing the live origin.

#### Scenario: Checkpoint and restart

- **GIVEN** a dirty workspace and the default 15 minute timer
- **WHEN** the timer fires and the mount is subsequently lost
- **THEN** restore selects the latest verified complete checkpoint and reports changes after that generation as unsaved

#### Scenario: Shutdown interruption

- **GIVEN** a graceful shutdown runs during checkpoint publication
- **WHEN** the save is interrupted before completion
- **THEN** the prior checkpoint remains usable and any incomplete generation is ignored

#### Scenario: Verified retention

- **GIVEN** four complete checkpoints and one interrupted checkpoint for a workspace
- **WHEN** default retention runs
- **THEN** the latest three verified complete generations remain and the interrupted copy cannot retire a good checkpoint

### Requirement: SRC-009 Purge and Teardown Safety

When scratch data is selected for purge or teardown, Selûne SHALL verify scope, unsaved work, active users and the required owner decisions.

#### Scenario: Cache scope

- **GIVEN** rebuildable caches beside active worktrees and context data
- **WHEN** a scoped cache purge is confirmed
- **THEN** only eligible cache entries are removed and active data stays accessible

#### Scenario: Busy teardown

- **GIVEN** a registered dirty workspace or active process holds scratch data
- **WHEN** the owner requests teardown
- **THEN** the controller reports blocked or checkpoints and quiesces before unmounting, with no lazy unmount

### Requirement: SRC-010 Controller Setup Artifacts

When an operator requests installation or configuration output, Selûne SHALL render deterministic units and integrate only explicitly selected hook and timer profiles.

#### Scenario: Render and inspect

- **GIVEN** a validated mount and timer configuration
- **WHEN** render-units runs in an operator-selected output directory
- **THEN** the preview lists the exact files and no running system unit changes

#### Scenario: Install and unlink

- **GIVEN** an owner-approved user configuration with unrelated hooks
- **WHEN** the operator selects installation and later removal
- **THEN** the installer preserves user hooks and makes only the selected changes after publishing a recoverable configuration backup
