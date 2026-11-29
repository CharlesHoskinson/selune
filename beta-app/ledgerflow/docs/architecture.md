# LedgerFlow Architecture & Seam Boundaries

## 1. Purpose

LedgerFlow is an internal multi-tenant double-entry ledger gateway. Every external transfer or balance request passes through authentication (`packages/auth`), per-principal token-bucket rate limiting (`packages/ratelimit`), and atomic double-entry posting (`packages/ledger`), orchestrated by `packages/api` and demonstrated via `packages/cli`.

## 2. Package Boundaries and Dependency Seams

| Package | Logical Responsibility | Direct Dependencies | Cache Seam Rationale |
|---|---|---|---|
| `packages/clock` | Deterministic fake clock and wall-clock abstraction (`Clock` trait, `FakeClock`, `WallClock`) | none | Leaf utility; interface changes affect time-dependent services only |
| `packages/auth` | Signed bearer token parsing, subject canonicalization (`normalize_subject`), scope verification (`verify`) | none initially (`packages/clock` after ADR-001) | Isolated security boundary; callers depend only on `.mbti` interface |
| `packages/ledger` | Double-entry accounting engine (`Ledger`, `Account`, `Posting`, `Entry`, conservation invariant) | none | Pure accounting kernel; zero dependency on `auth` or `ratelimit` so auth migrations never invalidate ledger evidence |
| `packages/ratelimit` | Token-bucket rate limiter keyed by authenticated subject | `packages/clock`, `packages/auth` | Enforces burst and sustained quotas before hitting the ledger |
| `packages/api` | Request gateway (`handle_transfer`, `handle_balance`) enforcing auth, scopes, rate limits, and posting | `packages/clock`, `packages/auth`, `packages/ratelimit`, `packages/ledger` | Thin orchestration layer; delegates business invariants downward |
| `packages/cli` | End-to-end deterministic demonstration binary | all packages | Exercises full happy-path and error-path flows |

## 3. Concurrency and Seam-Aware Scheduling

Because `packages/ledger` and `packages/auth` share no dependency closure, an agent modifying `packages/ledger` (for example, adding a posting validation rule or tuning trial-balance diagnostics) and an agent modifying `packages/auth` (for example, migrating `auth.verify` or renaming `normalize_subject`) have disjoint read sets and can validate and commit concurrently without conflict or unnecessary re-execution of untouched package tests.
