# Worker process ownership

See the [design](../../design.md) for the admission contract.

## ADDED Requirements

### Requirement: SFC-014 Worker exit ownership model

While the host uses a default-class child reaper, the worker lifecycle SHALL retain exclusive ownership of each admitted worker exit status.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** Check ownership in the pinned finite Quint model with explicit states, bounds and checker configuration. A bounded result retains L1 evidence.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** The default wait-class and delayed pidfd mutants violate their respective invariants.

### Requirement: SFC-015 Atomic worker creation

When creating an admitted Linux worker, the pool SHALL acquire its pidfd in the same process-creation operation.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** An immediately exiting worker already has an owned pidfd when creation returns.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** Delayed acquisition under PID churn fails qualification. No two-step route is admitted.

### Requirement: SFC-016 Unavailable worker route isolation

If atomic worker ownership is unavailable, then the pool SHALL report the isolated worker route as unavailable.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** The outcome distinguishes kernel absence, filtering and unsupported arguments. Serial execution requires explicit configuration and emits route=serial.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** Seccomp returns ENOSYS. The launcher reports the isolated route unavailable and never falls back to numeric PID signaling.

### Requirement: SFC-031 Worker pidfd signaling

When signaling an admitted worker, the pool SHALL use pidfd_send_signal on the owned pidfd.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** A call-site and linked scan show no numeric-PID signaling path, including failed launch.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A numeric kill or killpg path fails qualification. PID churn never causes an unrelated process to receive a signal.

### Requirement: SFC-038 Worker exit class and reap ownership

While owning an admitted Linux worker, the pool SHALL retain its non-SIGCHLD exit class through confirmed pidfd reaping.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** The worker uses exit_signal=0 and the owner consumes status with waitid(P_PIDFD) and __WALL. An ordinary reaper cannot take that status.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A SIGCHLD-class launch or conflicting __WALL reaper defeats ownership and the route is refused or fenced.
