---
title: Reusable In-Repo Skills and Audit Governance Stack
type: entity
tags: skills, halmos, humanizer, warden, crypto-assurance, bounded-audit, governance, graphify, formal-bridge
sources: skills/halmos/SKILL.md; skills/warden/SKILL.md; skills/crypto-assurance/SKILL.md; docs/audit-governance/BOUNDED-AUDIT-PROTOCOL.md; docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md
last_updated: 2026-12-01
---

## Overview

Selune ships reusable in-repo agent skills, a built-in persistent process watcher, a 36-gate cryptographic checklist, and formal audit governance modules so mathematical exposition, repository hygiene, cryptographic release checks, and multi-model audits obey deterministic, finite-termination gates with zero Python dependencies inside the repository.

## Core Components

- **Selune Warden (`libs/warden/`, `skills/warden/`)**: Persistent Session-Start Protocol watcher (`./bin/selune warden <init|tick|gate|status|brief>`) running 5-minute read-only audit ticks into `docs/warden/WARDEN-LOG.md`, enforcing permanent `WD-CAG-001` to `WD-CAG-003` checklist integrity, `.gitignore`-aware zero-Python hygiene, word-boundary attribution leak scanning, stale `code_pin`/`.mbti`/proof-mirror checks, and `SIM-1` to `SIM-4` promotion (see [[SeluneWarden]], [[selune-warden-skill]]).
- **Cryptographic Assurance Skill and 36-Gate Checklist (`skills/crypto-assurance/`, `docs/crypto-assurance/`)**: Enforces `CAG-01` to `CAG-36` (`CRYPTO-AUDIT-CHECKLIST.md` and `crypto-hard-gate-checklist.json`, indexed in `docs/audit-governance/audit-ontology.json`), the 3-layer implementation-verification ladder, and the non-upgradable L0 to L3 lattice (see [[CryptoAssuranceChecklist]], [[crypto-audit-checklist]], [[crypto-assurance-skill]]).
- **Implementation-Verification Bridge (`libs/formal_bridge/`)**: Provides `./bin/selune formal <probe|dogfood|verify>` and six MARS 1.0 implementation-proof lanes (`lean_bv_decide`, `llvm_ct_smt`, `cbmc`, `binsec_rel`, `cryptoline`, `saw`), discharging `12/12` `L3` proofs and `6/6` negative-control refutations (see [[FormalVerificationBridge]], [[closing-implementation-gap]]).
- **Halmos Mathematical Exposition Skill (`skills/halmos/`) and Zero-Python Humanizer (`skills/humanizer/`)**: Grounds mathematical docs, category-theory diagram captions, and HTML lab cards in a `51,640`-word verified corpus (`skills/halmos/corpus/`, measured), pure-MoonBit `skills/halmos/lint_mbt/`, Rule Zero for diagrams, a 15-point Red-Pencil Rubric, a mandatory fresh-context Twin-Agent workflow (`<= 2` cycles), and a companion zero-Python prose de-slop pass (see [[halmos-skill]]).
- **Bounded Audit Termination (`bounded-audit`, `libs/policy/audit_termination.mbt`, `docs/audit-governance/`)**: Mechanically classifies diffs into risk tiers `T0` to `T3` with hard round caps, strictly disjoint auditor/arbiter families, Root Replication Invariance, `14/14` dual-prelude Lyapunov `moon prove` kernels (`libs/policy/proofs/audit_termination_proofs.mbt`, proved), and a 9-paper `graphify` knowledge graph + `audit-ontology.json` (see [[bounded-audit-protocol]]).

## Related Pages

- Architectural syntheses: [[BoundedAuditAndHalmosCraft]], [[DirectProofEnabledKernels]], [[SelfImprovementMemory]].
- Primary sources: [[selune-warden-skill]], [[crypto-audit-checklist]], [[crypto-assurance-skill]], [[closing-implementation-gap]], [[halmos-skill]], [[bounded-audit-protocol]].
- Platform hub: [[SelunePlatform]], [[WorkstreamStatus]].
