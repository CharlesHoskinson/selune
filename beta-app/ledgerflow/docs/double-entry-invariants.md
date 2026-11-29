# Double-Entry Ledger Invariants & Verification Policy

## 1. Conservation of Value

Every posted `Entry` in `packages/ledger` consists of two or more `Posting` records, each carrying a signed `Int64` amount (positive = debit, negative = credit). An entry is valid only if:

1. `entry.postings.length() >= 2`
2. Every posting has `posting.amount != 0L`
3. Every posting references an existing registered `Account`
4. The sum of all posting amounts equals `0L` (balanced double-entry)

**Global Invariant**: At every observable state of `Ledger`, `ledger.trial_balance() == 0L`, where `trial_balance()` is the sum of balances across all registered accounts.

## 2. Idempotent Transaction IDs

Clients retrying timed-out API calls may resubmit the same `tx_id`. `Ledger::post` enforces idempotency:

- If `tx_id` has not been seen before and the entry is valid, the postings are applied atomically and `tx_id` is recorded.
- If `tx_id` was already posted with the exact same normalized postings, `Ledger::post` returns `Ok(existing_entry)` without mutating balances a second time.
- If `tx_id` was already posted with different postings or amounts, `Ledger::post` rejects the request with `Err(DuplicateTransaction(tx_id))` to prevent silent ledger corruption.

## 3. Protected Obligations

All property-based tests (`quickcheck`), contract annotations on `Ledger::post` and `Ledger::trial_balance`, and the external suite under `held_out_tests/` are protected obligations under Integrity Policy (Architecture Sec 9). No implementation candidate may weaken assertions, delete tests, or add unreviewed axioms.
