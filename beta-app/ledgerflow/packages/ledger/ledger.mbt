///|
#derive(Eq, Debug)
pub(all) enum AccountKind {
  Asset
  Liability
  Equity
  Revenue
  Expense
}

///|
pub struct Account {
  id : String
  name : String
  kind : AccountKind
  mut balance : Int64
}

///|
#derive(Eq, Debug)
pub struct Posting {
  account_id : String
  amount : Int64
}

///|
pub fn Posting::new(account_id : String, amount : Int64) -> Posting {
  { account_id, amount }
}

///|
fn clone_postings(src : Array[Posting]) -> Array[Posting] {
  let out : Array[Posting] = []
  for p in src {
    out.push({ account_id: p.account_id, amount: p.amount })
  }
  out
}

///|
/// Immutable journal entry snapshot. Postings are defensively copied on
/// construction, ingestion, and read-out so external mutation cannot corrupt
/// the committed journal or idempotency checks.
#derive(Eq, Debug)
pub struct Entry {
  tx_id : String
  memo : String
  timestamp_ms : Int64
  priv postings : Array[Posting]
}

///|
pub fn Entry::new(
  tx_id : String,
  memo : String,
  timestamp_ms : Int64,
  postings : Array[Posting],
) -> Entry {
  { tx_id, memo, timestamp_ms, postings: clone_postings(postings) }
}

///|
pub fn Entry::postings_copy(self : Entry) -> Array[Posting] {
  clone_postings(self.postings)
}

///|
fn clone_entry(e : Entry) -> Entry {
  {
    tx_id: e.tx_id,
    memo: e.memo,
    timestamp_ms: e.timestamp_ms,
    postings: clone_postings(e.postings),
  }
}

///|
#derive(Eq, Debug)
pub(all) enum LedgerError {
  UnbalancedEntry(String)
  TooFewPostings
  ZeroPosting(String)
  UnknownAccount(String)
  DuplicateAccount(String)
  DuplicateTransaction(String)
  EmptyTxId
  InvalidTransferAmount(Int64)
  ArithmeticOverflow(String)
}

///|
/// Double-entry accounting ledger maintaining exact mathematical conservation
/// of value (`trial_balance_exact() == 0N`) and overflow-free account balances.
pub struct Ledger {
  priv accounts : Map[String, Account]
  priv entries : Array[Entry]
  priv entries_by_tx : Map[String, Entry]
}

///|
pub fn Ledger::new() -> Ledger {
  { accounts: Map([]), entries: [], entries_by_tx: Map([]) }
}

///|
/// Produces a guaranteed zero-sum `(debit, credit)` pair checked by the
/// `moon prove`-verified kernel. Returns `Err(InvalidTransferAmount)` if
/// `amount <= 0` or `Err(ArithmeticOverflow)` if negation overflows.
pub fn balanced_delta(amount : Int64) -> Result[(Int64, Int64), LedgerError] {
  if amount <= 0L {
    return Err(InvalidTransferAmount(amount))
  }
  match @kernel.checked_neg_i64(amount) {
    Some(credit) =>
      if @kernel.is_balanced_pair(amount, credit) {
        let verified_step = @kernel.apply_balanced_step(0L, amount)
        if verified_step == 0L {
          Ok((amount, credit))
        } else {
          Err(ArithmeticOverflow("conservation_step"))
        }
      } else {
        Err(ArithmeticOverflow("unbalanced_pair"))
      }
    None => Err(ArithmeticOverflow("neg_overflow"))
  }
}

///|
pub fn Ledger::create_account(
  self : Ledger,
  id : String,
  name : String,
  kind : AccountKind,
) -> Result[Unit, LedgerError] {
  if self.accounts.contains(id) {
    return Err(DuplicateAccount(id))
  }
  self.accounts[id] = { id, name, kind, balance: 0L }
  Ok(())
}

///|
fn postings_equal(a : Array[Posting], b : Array[Posting]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i = 0; i < a.length(); i = i + 1 {
    if a[i] != b[i] {
      return false
    }
  }
  true
}

///|
/// Atomically posts a balanced double-entry transaction with:
/// - defensive copying of postings at input and return boundaries
/// - exact mathematical (`BigInt`) entry zero-sum verification (no Int64 wraparound)
/// - precomputed overflow-checked per-account staged balances via `@kernel.apply_delta`
/// - idempotent `tx_id` handling (identical postings -> `Ok(copy)`, differing -> `Err(DuplicateTransaction)`)
pub fn Ledger::post(self : Ledger, entry : Entry) -> Result[Entry, LedgerError] {
  if entry.tx_id.trim().to_owned().length() == 0 {
    return Err(EmptyTxId)
  }
  let owned_entry = clone_entry(entry)
  match self.entries_by_tx.get(owned_entry.tx_id) {
    Some(existing) =>
      if postings_equal(existing.postings, owned_entry.postings) {
        return Ok(clone_entry(existing))
      } else {
        return Err(DuplicateTransaction(owned_entry.tx_id))
      }
    None => ()
  }
  if owned_entry.postings.length() < 2 {
    return Err(TooFewPostings)
  }

  // 1. Validate all postings and compute exact mathematical sum in BigInt
  let mut exact_sum = @bigint.BigInt::from_int(0)
  let staged : Map[String, Int64] = Map([])
  for p in owned_entry.postings {
    if p.amount == 0L {
      return Err(ZeroPosting(p.account_id))
    }
    let cur_bal = match staged.get(p.account_id) {
      Some(b) => b
      None =>
        match self.accounts.get(p.account_id) {
          Some(acct) => acct.balance
          None => return Err(UnknownAccount(p.account_id))
        }
    }
    // 2. Precompute overflow-checked resulting account balance via verified kernel
    match @kernel.apply_delta(cur_bal, p.amount) {
      Some(next_bal) => staged[p.account_id] = next_bal
      None => return Err(ArithmeticOverflow(p.account_id))
    }
    exact_sum = exact_sum + @bigint.BigInt::from_int64(p.amount)
  }

  // For 2-posting entries also confirm via verified kernel pair predicate
  if owned_entry.postings.length() == 2 {
    if !@kernel.is_balanced_pair(
        owned_entry.postings[0].amount,
        owned_entry.postings[1].amount,
      ) {
      return Err(UnbalancedEntry(exact_sum.to_string()))
    }
  }
  if exact_sum != @bigint.BigInt::from_int(0) {
    return Err(UnbalancedEntry(exact_sum.to_string()))
  }

  // 3. Apply all pre-validated staged balances atomically
  for acct_id, next_bal in staged {
    match self.accounts.get(acct_id) {
      Some(acct) => acct.balance = next_bal
      None => ()
    }
  }
  self.entries.push(owned_entry)
  self.entries_by_tx[owned_entry.tx_id] = owned_entry
  Ok(clone_entry(owned_entry))
}

///|
/// Convenience helper creating and posting a balanced 2-posting transfer.
pub fn Ledger::transfer(
  self : Ledger,
  tx_id : String,
  from_account : String,
  to_account : String,
  amount : Int64,
  memo : String,
  timestamp_ms : Int64,
) -> Result[Entry, LedgerError] {
  let (debit, credit) = match balanced_delta(amount) {
    Ok(pair) => pair
    Err(e) => return Err(e)
  }
  let entry = Entry::new(tx_id, memo, timestamp_ms, [
    Posting::new(to_account, debit),
    Posting::new(from_account, credit),
  ])
  self.post(entry)
}

///|
pub fn Ledger::balance(
  self : Ledger,
  account_id : String,
) -> Result[Int64, LedgerError] {
  match self.accounts.get(account_id) {
    Some(acct) => Ok(acct.balance)
    None => Err(UnknownAccount(account_id))
  }
}

///|
/// Exact mathematical (`BigInt`) sum of all registered account balances.
/// Immune to signed 64-bit wraparound.
pub fn Ledger::trial_balance_exact(self : Ledger) -> @bigint.BigInt {
  let mut total = @bigint.BigInt::from_int(0)
  for _, acct in self.accounts {
    total = total + @bigint.BigInt::from_int64(acct.balance)
  }
  total
}

///|
/// Checked `Int64` trial balance; returns `Err(ArithmeticOverflow)` if exact sum
/// exceeds signed 64-bit bounds.
pub fn Ledger::trial_balance_checked(self : Ledger) -> Result[Int64, LedgerError] {
  let exact = self.trial_balance_exact()
  let min_b = @bigint.BigInt::from_int64(-9223372036854775808L)
  let max_b = @bigint.BigInt::from_int64(9223372036854775807L)
  if exact < min_b || exact > max_b {
    return Err(ArithmeticOverflow("trial_balance"))
  }
  Ok(exact.to_int64())
}

///|
/// Convenience `Int64` trial balance for balanced ledgers (returns `0L` when conserved).
pub fn Ledger::trial_balance(self : Ledger) -> Int64 {
  match self.trial_balance_checked() {
    Ok(v) => v
    Err(_) => -1L
  }
}

///|
pub fn Ledger::verify_conservation(self : Ledger) -> Bool {
  self.trial_balance_exact() == @bigint.BigInt::from_int(0)
}

///|
pub fn Ledger::entry_count(self : Ledger) -> Int {
  self.entries.length()
}

///|
pub fn Ledger::entries_snapshot(self : Ledger) -> Array[Entry] {
  let out : Array[Entry] = []
  for e in self.entries {
    out.push(clone_entry(e))
  }
  out
}
