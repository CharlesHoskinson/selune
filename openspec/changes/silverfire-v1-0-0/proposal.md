# Proposal: Silverfire v1.0.0

## Why

Silverfire began as a verified elliptic-curve cryptography library inside Selune, coupling core assurance mechanics to cryptographic packages, ad hoc receipt formats, and split orchestration state. Silverfire v1.0.0 abstracts that assurance machinery into a domain-neutral MoonBit formal-methods platform inside the Selune repository under `libs/` and the Apache-2.0 license (`OWNER-2026-12-19`), with one verified receipt envelope, one core evidence lattice, one shared identity library, one Backend interface, one lock model, one cell and Warden state machine, pluggable domain packs, a contract-row model, an x86-64 Jasmin rewrite gate, and a six-stage pipeline controller.

## What Changes

This change introduces the complete Silverfire v1.0.0 specification across 14 capabilities (290 base council requirement IDs `Q01-01` through `Q14-30`, plus 9 binding errata fixture and reset requirement IDs, for 299 total requirements):

| Capability | Requirement IDs | Scope |
|---|---|---|
| `receipt-envelope` | `Q01-01` to `Q01-16` | Schema `silverfire-evidence/2`, sha256 attachments, issuer roles (`evidence`, `gate`, `run-open`), replay verification, read-set cache invalidation |
| `evidence-levels` | `Q02-01` to `Q02-58` | Two-axis closure and `EvidenceLevel`, ordered tests 1–9 (Erratum E1), Backend caps, `USES ANY` selection, `lean_bv_decide` L2 lane audit, SMT/BMC exhaustive mode test, `moon prove` overflow rules |
| `sentence-layer` | `Q03-01` to `Q03-15` | MoonBit identity library (`uid`, slug, `sha256-ears-utf8-v1`), byte-exact `spec.md` sync, separate priority paragraph outside digest, 500-character limit, fail-closed validator gating |
| `auditor-interface` | `Q04-01` to `Q04-09` | Unified `Backend` plugin interface, core cap clamping, coordinator `prove-all`, `NEEDS-RUN` reporting, unified Quint plugin |
| `lock-model` | `Q05-01` to `Q05-09` | Core lock plus scoped lane locks under one `ToolchainDigest`, per-architecture binary sha256 verification, CI and container lock enforcement |
| `packaging-location` | `Q06-01` to `Q06-09` | Selune repository `libs/` layout under Apache-2.0 (`OWNER-2026-12-19`), zero crypto/cardano/domain-pack core imports, `--frozen` core modules, pinned in-tree dependencies, staged CLI install, in-tree DBOS `ReplayVerifier` adapter outside core |
| `host-language-ir` | `Q07-01` to `Q07-09` | MoonBit control plane, `LanguageAdapter` interface, MoonBit and Jasmin v1.0.0 adapters, language-neutral contract row IR (non-WhyML) |
| `cells-scope-holds` | `Q08-01` to `Q08-29` | Unified `Cell` record (plan state + runtime state), total state map, ordered dispatch predicate, scoped repair cells, same-tree fresh-tick clearing, native lint checks |
| `warden` | `Q09-01` to `Q09-08` | Single check registry, immutable core checks, generated Markdown/JSON catalogs, native gated `WD-SF` handlers, `unknown`/L0 overlay cap, tick Receipts |
| `domain-packs` | `Q10-01` to `Q10-11` | `silverfire-domain-pack/1` format, pack-to-Backend mapping, no pack L3 or cap elevation, crypto-free core engines, pack-registered `x-*` fields |
| `contract-model` | `Q11-01` to `Q11-28` | Proposition-scoped witnesses, joint `GIVEN` witnesses, release path precedence (Errata E4 and E5), contract-digest stability, planted-fault matrix, append-only `SoundnessRecord` |
| `jasmin-lane` | `Q12-01` to `Q12-20` | Named `FFIBoundary` foreign contracts, EasyCrypt discharge and `jasmin2ec` equivalence gate at L2, mandatory CT/safety/SLH/erasure/reproducibility observations, counterexample feedback, x86-64 on `jasminc 2026.09.1` |
| `pipeline-stages` | `Q13-01` to `Q13-48` | Six typed stages with `run-open` root and parent-linked gate Receipts, split 4a correctness and 4b performance phases (Erratum E3), paired ABBA benchmark protocol (`N >= 21`, `p95` inequality), 3-consecutive-candidate checker fault rule with reset event (Erratum E2), ordered stop precedence |
| `v1-scope` | `Q14-01` to `Q14-30` | Immutable minimum requirement set (121 IDs), clean-install crypto pack plus bounded non-crypto example (one x86-64 `.jazz` kernel up to 200 lines), `--frozen` builds, Receipt-backed manuals, versioned TrustCatalog imports, change-root `obligations.mars` layout, `moon prove` upstream defect containment |

## Impact

- Establishes the Silverfire v1.0.0 specification inside the Selune repository under `libs/` and the Apache-2.0 license (`OWNER-2026-12-19`) with zero core dependency on cryptographic, cardano, or domain-pack packages.
- Requires all 121 minimum-set requirements to close with passing check Receipts before dependent interfaces freeze.
- Defers weakening receipts, a second Lean kernel, a general C adapter, AArch64 above L1 or rewrite lanes, RV64/Thumb-2, an automatic whole-program MoonBit-to-Jasmin translator, Coq/Lean Jasmin validators, `native_decide` as a lane, Apalache until pinned, and uncited `WD-SF` checks out of v1.0.0.
- Preserves the remaining five owner resource and publication items as open questions in `design.md` (repository placement in Selune and Apache-2.0 license are settled by `OWNER-2026-12-19`).
