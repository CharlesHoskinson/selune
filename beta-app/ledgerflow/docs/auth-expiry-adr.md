# ADR-001: Keyed HMAC Authentication and Explicit `Clock` Expiry in `auth.verify`

- **Status**: Implemented in distributable `packages/auth` (historical pre-clock migration fixture lives strictly inside scratch E2E verification harnesses, never in production code)
- **Target Symbol**: `def:auth/fn/verify`
- **Affected Dependents**: `packages/ratelimit` (`RateLimiter::allow`), `packages/api` (`Gateway::handle_transfer`, `Gateway::handle_balance`), `packages/cli`

## Context

An unauthenticated public digest or a 1-arg `verify(token)` lacking a `Clock` cannot verify issuer authenticity or reject expired credentials against current time.

## Decision

1. Authenticate tokens with a private `SigningKey` (>= 16 UTF-8 bytes) using keyed HMAC-SHA256 (`moonbitlang/x/crypto::hmac`) and constant-time tag comparison.
2. Enforce strict canonical parsing rejecting duplicate claim fields, malformed delimiters, and signed 64-bit integer overflow.
3. Require an explicit `[C : @clock.Clock]` parameter on `auth.verify(key, token, clock)` and reject tokens whenever `clock.now_ms() >= claims.expires_at_ms`.

## Consequences

1. `packages/auth` depends directly on `packages/clock`.
2. `packages/ledger` and `packages/ledger/kernel` have zero dependency on `packages/auth` or `packages/ratelimit`, preserving cache seam isolation.
3. The immutable external suite in `held_out_tests/` verifies wrong-key rejection and exact expiry boundaries (`now = exp - 1`, `now = exp`, `now = exp + 1`).
