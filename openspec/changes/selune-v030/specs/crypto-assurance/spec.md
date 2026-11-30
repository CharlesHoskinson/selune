# Crypto assurance

## Purpose

Bind proof results and release evidence to the exact source, dependency, toolchain, and artifact that each claim covers.

## ADDED Requirements

### Requirement: SCR-023 Release audit and reproducibility

The release gate SHALL require digest-bound build provenance and passing checks for every selected target.

#### Scenario: Replace evidence or a dependency

- **WHEN** a build input, binary, vector set, proof receipt or independent audit record changes
- **THEN** invalidate the affected release evidence and repeat its checks before publication.
- Build twice in independent clean environments and compare unsigned release artifact digests. Record sources, toolchains, dependencies, flags, candidates, target artifacts and test corpus digests. Verify each signed attestation against the artifact digest. Require applicable known-answer vectors, differential tests, timing evidence and independent audit before claiming production support for secret operations. Include a release artifact threat model and parser resource budget. [in-toto](../papers/10-framework-architecture/in-toto-usenix2019.pdf)

### Requirement: SCR-010 Proof receipts and verdicts

When moon prove runs, Selûne SHALL bind per-goal verdicts to the exact inputs and transitive proof dependencies.

#### Scenario: Stale or incomplete proof evidence

- **WHEN** a verification condition changes, the solver times out, or the generated Why3 is unavailable
- **THEN** refuse to reuse the previous receipt and retain the actual outcome.
- Record the toolchain, core library, Why3 drivers and solver versions. Pin the package configuration, target, machine-integer prelude and generated Why3 digests. Record source spans, symbol and goal IDs, assumptions and the candidate digest. Preserve unknown, unsupported, timeout, disproved and tool-error outcomes. A strict proof gate accepts only a complete receipt with the expected nonempty goal set proved under the selected policy. Reject the default unbounded prelude as evidence for the machine profile. Require each proof dependency to discharge the contracts used by its caller. Test an imported false contract, a target symbol with zero goals, an unrelated proved sibling, and a changed or missing prelude.
