# Rate Limiter & API Gateway Operational Runbook

## 1. Subject Canonicalization

External identity headers can arrive with mixed casing, leading/trailing spaces, or redundant delimiters (e.g., `"  Alice:Ops  "`). `packages/auth` normalizes subjects through `normalize_subject` (planned rename: `canonicalize_subject`) before signature verification and rate-limit bucket lookup so two casing variants cannot bypass per-subject rate limits.

## 2. Token-Bucket Mechanics (`packages/ratelimit`)

Each canonical subject receives a token bucket configured by `BucketConfig { capacity, refill_per_sec }`:

- Elapsed time since `last_refill_ms` is computed using `clock.now_ms()` (monotonically clamped at `>= 0`).
- Refilled tokens equal `(elapsed_ms * refill_per_sec) / 1000L`, capped at `capacity`.
- If `tokens >= cost`, the bucket debits `cost` and returns `Allowed(remaining)`.
- Otherwise the bucket does not debit tokens and returns `Throttled(retry_after_ms)`.

## 3. Gateway Authorization Order (`packages/api`)

`Gateway::handle_transfer` and `Gateway::handle_balance` execute in strict order:
1. Authenticate bearer token via `@auth.verify`.
2. Check required scope (`"ledger:write"` for transfers, `"ledger:read"` for balance queries).
3. Enforce token-bucket quota via `RateLimiter::allow`.
4. Execute the double-entry ledger operation (`Ledger::post` or `Ledger::balance`).

Never reorder step 3 ahead of step 1 using an untrusted unverified subject string; unauthenticated traffic must fail fast with `ErrAuth`.
