# LedgerFlow Architecture & Invariants

## Authentication Boundary

The `auth.verify` function validates signed tokens before any request enters the router.
To eliminate ambient wall-clock nondeterminism, `auth.verify` depends on the `clock.now_ms` service.
Helper `auth.normalize_subject` canonicalizes principal identifiers before comparison.

## Rate Limiting Policy

`ratelimit.allow` enforces a per-subject token bucket using `clock.now_ms` and rejects expired tokens verified by `auth.verify`.

## Double-Entry Conservation

`ledger.post` requires every transaction to balance (sum of debits equals sum of credits).
Violations are caught both by unit tests and by `held_out_tests` acceptance checks.

## Request Routing

`api.handle` coordinates `auth.verify`, `ratelimit.allow`, and `ledger.post` in strict order.
