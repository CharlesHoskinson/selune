# Silverfire v1.0.0 Interoperability Specification — Change-Root Ledger Layout (`Q14-23`..`Q14-27`)

This specification defines the canonical OpenSpec-to-MARS 1.0 obligation ledger layout for Silverfire v1.0.0.

## Canonical Change-Root Layout

Every OpenSpec change stores its single authoritative MARS obligation ledger at the change root:

- **Canonical path:** `openspec/changes/<change>/obligations.mars`
- **DrWatt source binding:** `source drwatt "requirements.json"` resolves relative to the change root (`openspec/changes/<change>/requirements.json`).
- **Ledger generator (`Q14-23`):** All ledger generators emit change ledgers exclusively at `openspec/changes/<change>/obligations.mars` and reject non-canonical output path configurations.

## Rejected Legacy Layouts

To prevent split-brain obligation state across capability directories and delta files, the spec gate (`Q14-24`, `Q14-25`, `Q14-26`) strictly rejects the following legacy layouts:

- **Rejected:** Any ledger placed under `openspec/specs/<capability>/obligations.mars` (or anywhere under `openspec/specs/`).
- **Rejected:** Any `obligations.delta.mars` file (or `*.delta.mars` file) anywhere in the workspace, including legacy `openspec/changes/<change>/specs/<capability>/obligations.delta.mars`.
- **Rejected:** Any nested capability-directory ledger under `openspec/changes/<change>/specs/<capability>/obligations.mars`.

## Enforcement & Executable Fixtures

- **Change-root acceptance fixture (`Q14-25`):** A workspace containing `openspec/changes/demo/obligations.mars` passes the spec gate; adding a stray `obligations.delta.mars` causes immediate rejection.
- **Specs-dir rejection fixture (`Q14-26`):** A workspace containing `openspec/specs/demo/obligations.mars` is rejected with result `failed` identifying the forbidden path.
- **Conformance check (`Q14-27`):** `check_interop_spec_change_root_layout` verifies that published interoperability documentation specifies `openspec/changes/<change>/obligations.mars` and does not prescribe legacy `openspec/specs/` or `obligations.delta.mars` layouts.
- **Machine-checked implementation guard:** `q14_ledger_layout_admissible` and `q14_interop_doc_conforms` in [`libs/validate/proofs/kernel.mbt`](../../libs/validate/proofs/kernel.mbt#L88-L135) are proved under both default and machine-integer `moon prove` preludes.
