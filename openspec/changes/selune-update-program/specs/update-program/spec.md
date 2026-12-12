# Selune update program requirements

## ADDED Requirements

### Requirement: UPD-001 Scan read-only lag report

When a scan is requested, the Selune update program shall report the pinned, installed and upstream version and lag state for every tool in toolchain.lock without modifying toolchain.lock or any installed tool.

This requirement MUST hold for every scan, and a scan MUST NOT write.

#### Scenario: Acceptance

- **GIVEN** a checkout with the pinned toolchain.lock and the lag table dated 2026-12-11
- **WHEN** the operator runs a scan
- **THEN** the report lists pinned, installed and upstream versions with a behind, current, unpinned or unknown state per tool and the toolchain.lock digest is unchanged

#### Scenario: Negative control

- **GIVEN** a scan harness that records file digests and PATH tool digests before the scan
- **WHEN** the operator runs a scan and then compares the digests
- **THEN** any change to toolchain.lock or to an installed tool fails the check

### Requirement: UPD-002 Scan unpinned tools and separate lockfiles

When a scan is requested, the Selune update program shall report every unpinned tool and every separate lockfile as unpinned instead of current.

This requirement MUST hold for every scan, and an unpinned tool MUST NOT be reported as current.

#### Scenario: Acceptance

- **GIVEN** a checkout that has tools with no toolchain.lock pin and separate lockfiles outside toolchain.lock
- **WHEN** the operator runs a scan
- **THEN** each such tool and lockfile is reported as unpinned with its source path

#### Scenario: Negative control

- **GIVEN** a scan report that labels an unpinned tool as current
- **WHEN** the freshness and scan checks consume that report
- **THEN** the mislabelled report fails the check

### Requirement: UPD-003 Candidate side-by-side install

When a candidate is requested, the Selune update program shall install the candidate side by side under the per-tool candidate directory without replacing any tool on PATH.

This requirement MUST hold for every candidate install, and the tool on PATH MUST remain unchanged.

#### Scenario: Acceptance

- **GIVEN** z3 5.3.3 installed on PATH and no z3 5.5.0 candidate directory
- **WHEN** the operator requests the z3 5.5.0 candidate
- **THEN** the candidate is installed under the candidate cache for z3 5.5.0 and the tool on PATH still reports 5.3.3

#### Scenario: Negative control

- **GIVEN** a candidate request that would install over the tool on PATH
- **WHEN** the operator requests that candidate
- **THEN** the request is refused and the tool on PATH is unchanged

### Requirement: UPD-004 Minimum release age gate

If an upstream release is younger than the minimum release age of 7 days (owner ruling 2026-12-11), then the Selune update program shall refuse to vet or pin that release.

This requirement MUST hold for every vet and pin request, with the 7-day value confirmed by owner ruling 2026-12-11.

#### Scenario: Acceptance

- **GIVEN** an upstream release published fewer than 7 days before the check date
- **WHEN** the operator requests vet or pin for that release
- **THEN** the request is refused with the release date and its age in days

#### Scenario: Negative control

- **GIVEN** an upstream release published 7 days or more before the check date
- **WHEN** the operator requests vet for that release
- **THEN** the age check passes and vet may proceed to the gate stage

### Requirement: UPD-005 Vet through explicit overlay lock

When a candidate is vetted, the Selune update program shall run the repository gates and every in-scope negative control against the candidate through an explicit overlay lock without modifying toolchain.lock.

This requirement MUST hold for every vet run, and vet MUST NOT modify toolchain.lock.

#### Scenario: Acceptance

- **GIVEN** a z3 5.5.0 candidate and an explicit overlay lock that names that candidate
- **WHEN** the operator runs vet
- **THEN** the gates and every in-scope negative control run against the candidate named by the overlay lock and toolchain.lock is unchanged

#### Scenario: Negative control

- **GIVEN** a vet run with no overlay lock or with a defective negative-control fixture that the gates accept
- **WHEN** the operator runs vet
- **THEN** vet refuses without an overlay lock and a negative control that passes its gate fails vet

#### Scenario: Negative control dirty tree

- **GIVEN** a checkout with an uncommitted change to a file that vet consumes
- **WHEN** the operator runs vet
- **THEN** vet refuses to issue a passing receipt, records the dirty state, and leaves toolchain.lock unchanged

### Requirement: UPD-006 Vet receipt binding

When vetting completes on a clean git tree, the Selune update program shall issue a vet receipt that binds the clean git tree, the pre-vet toolchain.lock digest, the overlay lock digest, the candidate digest and every gate and negative-control result.

This requirement MUST hold for every completed vet, and an incomplete receipt MUST NOT support a pin.

#### Scenario: Acceptance

- **GIVEN** a completed vet run on a clean git tree with a known candidate digest, a known pre-vet toolchain.lock digest and a known overlay lock
- **WHEN** the operator reads the vet receipt
- **THEN** the receipt records the clean git tree, the pre-vet toolchain.lock digest, the overlay lock digest, the candidate digest and one result per gate and negative control

#### Scenario: Negative control

- **GIVEN** a vet receipt with a missing gate result or a candidate digest that differs from the vetted candidate
- **WHEN** the operator validates the receipt
- **THEN** receipt validation fails

#### Scenario: Negative control unclean or unbound vet

- **GIVEN** a vet run on a dirty tree, or a receipt with no pre-vet toolchain.lock digest, or a receipt with no overlay lock digest
- **WHEN** the operator validates the receipt
- **THEN** receipt validation fails and the receipt cannot support a pin

### Requirement: UPD-007 Pin only from bound vet receipt

When a pin is requested, the Selune update program shall change toolchain.lock only from a vet receipt that binds the current clean git tree, the current pre-vet toolchain.lock digest, the overlay lock digest and the candidate digest.

This requirement MUST hold for every pin, and pin MUST refuse a receipt whose tree, baseline lock, overlay lock or candidate binding differs.

#### Scenario: Acceptance

- **GIVEN** a vet receipt that binds the current clean git tree, the current pre-vet toolchain.lock digest, the overlay lock digest and the z3 5.5.0 candidate digest, on a clean checkout whose toolchain.lock still has that pre-vet digest
- **WHEN** the operator requests a pin from that receipt
- **THEN** toolchain.lock changes only to the vetted candidate version

#### Scenario: Negative control changed tree

- **GIVEN** a vet receipt whose recorded clean git tree differs from the current git tree, or a checkout that is dirty at pin time
- **WHEN** the operator requests a pin from that receipt
- **THEN** the pin is refused and toolchain.lock is unchanged

#### Scenario: Negative control changed baseline lock

- **GIVEN** a vet receipt whose pre-vet toolchain.lock digest differs from the digest of toolchain.lock at pin time
- **WHEN** the operator requests a pin from that receipt
- **THEN** the pin is refused and toolchain.lock is unchanged

#### Scenario: Negative control changed overlay lock

- **GIVEN** a vet receipt whose overlay lock digest differs from the digest of the overlay lock presented at pin time, or no overlay lock presented at pin time
- **WHEN** the operator requests a pin from that receipt
- **THEN** the pin is refused and toolchain.lock is unchanged

#### Scenario: Negative control changed candidate

- **GIVEN** a vet receipt bound to another candidate digest
- **WHEN** the operator requests a pin from that receipt
- **THEN** the pin is refused and toolchain.lock is unchanged

### Requirement: UPD-008 Pin lists historical receipts

When a pin changes toolchain.lock, the Selune update program shall list every receipt whose previous ToolchainDigest the new ToolchainDigest makes historical.

This requirement MUST hold for every pin, and the historical receipt list MUST be complete.

#### Scenario: Acceptance

- **GIVEN** existing receipts that carry the ToolchainDigest of the lock before the pin
- **WHEN** the operator pins a vetted candidate
- **THEN** the pin output lists each receipt made historical by the new ToolchainDigest

#### Scenario: Negative control

- **GIVEN** a pin output that omits a receipt carrying the previous ToolchainDigest
- **WHEN** the operator checks the pin output against the receipt set
- **THEN** the omission fails the check

### Requirement: UPD-009 Hold dated evidenced record

When a hold is recorded, the Selune update program shall record the tool, the pinned version, the upstream version it covers, the reason, the evidence reference with its evidence digest and the recheck date in the hold record.

This requirement MUST hold for every hold, and an incomplete hold MUST NOT be recorded as live.

#### Scenario: Acceptance

- **GIVEN** a tool that must stay pinned past its freshness budget, pinned at a known version with a known latest eligible upstream version
- **WHEN** the operator records a hold with the pinned version, the upstream version it covers, a reason, an evidence reference and a recheck date
- **THEN** the hold record carries the tool, pinned version, covered upstream version, reason, evidence reference, evidence digest, record date and recheck date

#### Scenario: Negative control

- **GIVEN** a hold request with no pinned version, no covered upstream version, no reason, no evidence reference or no recheck date
- **WHEN** the operator records that hold
- **THEN** the hold is refused

### Requirement: UPD-010 Freshness gate without live hold

If a pinned tool lags upstream past the freshness budget of 30 days (owner ruling 2026-12-11) and has no live hold that names its current pinned version, its current upstream version and its evidence digest, then the Selune update program shall fail the freshness gate for that tool.

This requirement MUST hold for every freshness run, with the 30-day value confirmed by owner ruling 2026-12-11.

#### Scenario: Acceptance

- **GIVEN** a pinned tool whose latest eligible upstream release is older than 30 days and that has no live hold
- **WHEN** the operator runs the freshness gate
- **THEN** the gate fails and names the tool, the upstream release date and the lag in days

#### Scenario: Negative control

- **GIVEN** the same tool with a live hold whose recheck date has not passed, whose pinned version and covered upstream version still match, and whose evidence digest still matches, and the same tool with only an expired hold
- **WHEN** the operator runs the freshness gate for each case
- **THEN** the live hold keeps the gate from failing for lag and the expired hold does not

#### Scenario: Negative control hold lapses on pin change

- **GIVEN** an overdue tool with a hold that names a pinned version different from the version now in toolchain.lock
- **WHEN** the operator runs the freshness gate
- **THEN** the hold is not live and the gate fails for that tool

#### Scenario: Negative control hold lapses on upstream change

- **GIVEN** an overdue tool with a hold that names an upstream version different from the latest eligible upstream version at gate time
- **WHEN** the operator runs the freshness gate
- **THEN** the hold is not live and the gate fails for that tool

#### Scenario: Negative control hold lapses on evidence change

- **GIVEN** an overdue tool with a hold whose stored evidence digest differs from the digest of the evidence file at gate time
- **WHEN** the operator runs the freshness gate
- **THEN** the hold is not live and the gate fails for that tool

#### Scenario: Unknown upstream date (lead 2026-12-11 14:33, provisional)

- **GIVEN** a pinned tool whose upstream release date is unknown
- **WHEN** the operator runs the freshness gate without `--strict` (as hygiene does) and with `--strict`
- **THEN** the tool is reported `unknown` and listed, the non-strict run does not fail, and the `--strict` run fails
