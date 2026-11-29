# LedgerFlow: the Selûne beta-test application

`ledgerflow` is a 7-package MoonBit 1.0 RC1 reference application. It exercises Selûne's compiler-derived indexing, checked formal verification (`moon prove`), semantic edits and replay, integrity gates, and held-out acceptance isolation.

## Package dependency DAG (7 packages)

```text
packages/clock
  ├── packages/auth          (HMAC-SHA256 keyed tokens + trusted-clock expiry)
  ├── packages/ratelimit     (overflow-safe fractional token-bucket limiter)
  └── packages/api           (gateway enforcing auth, scopes, quotas, ledger)
                                   │
packages/ledger/kernel ──► packages/ledger  (zero dependency on auth/ratelimit — clean cache seam)

packages/cli           ──► executable demo exercising all packages end-to-end
```

- `held_out_tests/`: a separate immutable acceptance module (`hoskinson/ledgerflow_held_out`). It stays outside agent context packs.
- `docs/`: architecture rationale, ADR-001, double-entry invariants and the operational runbook.

## Verification commands

```bash
moon check --frozen --deny-warn
moon test --frozen
moon prove --frozen packages/ledger/kernel
MOON_PROVE_PRELUDE_OVERRIDE="$HOME/.moon/lib/prelude_proof_machine_int" moon prove --frozen --target-dir /tmp/lf-mint packages/ledger/kernel
moon run packages/cli
(cd held_out_tests && moon test --frozen)
```
