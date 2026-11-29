# LedgerFlow — Selûne Beta-Test Application

`ledgerflow` is a 7-package MoonBit 1.0 RC1 reference application exercising Selûne's compiler-derived indexing, checked formal verification (`moon prove`), semantic edits & replay, integrity gates, and held-out acceptance isolation.

## Package Dependency DAG (7 Packages)

```text
packages/clock
  ├── packages/auth          (HMAC-SHA256 keyed tokens + trusted-clock expiry)
  ├── packages/ratelimit     (overflow-safe fractional token-bucket limiter)
  └── packages/api           (gateway enforcing auth, scopes, quotas, ledger)
                                   │
packages/ledger/kernel ──► packages/ledger  (zero dependency on auth/ratelimit — clean cache seam)

packages/cli           ──► executable demo exercising all packages end-to-end
```

- `held_out_tests/`: Separate immutable acceptance module (`hoskinson/ledgerflow_held_out`) strictly outside agent context packs.
- `docs/`: Architecture rationale, ADR-001, double-entry invariants, and operational runbook.

## Verification Commands

```bash
moon check --frozen --deny-warn
moon test --frozen
moon prove --frozen packages/ledger/kernel
MOON_PROVE_PRELUDE_OVERRIDE="$HOME/.moon/lib/prelude_proof_machine_int" moon prove --frozen --target-dir /tmp/lf-mint packages/ledger/kernel
moon run packages/cli
(cd held_out_tests && moon test --frozen)
```
