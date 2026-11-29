///|
test "double-entry posting preserves conservation of value" {
  let ledger = @ledger.Ledger::new()
  assert_eq(ledger.create_account("cash", "Cash", Asset) is Ok(_), true)
  assert_eq(ledger.create_account("revenue", "Revenue", Revenue) is Ok(_), true)
  assert_eq(ledger.create_account("escrow", "Escrow", Liability) is Ok(_), true)

  assert_eq(
    ledger.transfer("tx-1", "revenue", "cash", 5000L, "invoice #1", 1000L)
    is Ok(_),
    true,
  )
  assert_eq(
    ledger.transfer("tx-2", "cash", "escrow", 1200L, "hold", 2000L) is Ok(_),
    true,
  )
  assert_eq(ledger.balance("cash"), Ok(3800L))
  assert_eq(ledger.balance("revenue"), Ok(-5000L))
  assert_eq(ledger.balance("escrow"), Ok(1200L))
  assert_eq(ledger.verify_conservation(), true)
  assert_eq(ledger.trial_balance(), 0L)
  assert_eq(ledger.entry_count(), 2)
}

///|
test "idempotent tx_id replay vs conflicting duplicate rejection" {
  let ledger = @ledger.Ledger::new()
  let _ = ledger.create_account("a", "A", Asset)
  let _ = ledger.create_account("b", "B", Asset)
  let r1 = ledger.transfer("tx-idem", "a", "b", 250L, "pay", 100L)
  assert_eq(r1 is Ok(_), true)
  let r2 = ledger.transfer("tx-idem", "a", "b", 250L, "pay", 100L)
  assert_eq(r2 is Ok(_), true)
  assert_eq(ledger.balance("b"), Ok(250L))
  assert_eq(ledger.entry_count(), 1)
  let r3 = ledger.transfer("tx-idem", "a", "b", 999L, "tampered", 100L)
  assert_eq(r3 is Err(DuplicateTransaction("tx-idem")), true)
  assert_eq(ledger.balance("b"), Ok(250L))
}

///|
test "unbalanced, wraparound min_i64+min_i64, and account overflow rejected atomically" {
  let ledger = @ledger.Ledger::new()
  let _ = ledger.create_account("a", "A", Asset)
  let _ = ledger.create_account("b", "B", Asset)
  let min_i64 = -9223372036854775808L
  let max_i64 = 9223372036854775807L

  let bad = @ledger.Entry::new("tx-bad", "unbalanced", 100L, [
    @ledger.Posting::new("a", 100L),
    @ledger.Posting::new("b", -90L),
  ])
  assert_eq(ledger.post(bad) is Err(UnbalancedEntry("10")), true)
  assert_eq(ledger.balance("a"), Ok(0L))

  // Wraparound attack: min_i64 + min_i64 wraps to 0 in unchecked Int64!
  let wrap_attack = @ledger.Entry::new("tx-wrap", "min+min", 100L, [
    @ledger.Posting::new("a", min_i64),
    @ledger.Posting::new("b", min_i64),
  ])
  assert_eq(ledger.post(wrap_attack) is Err(UnbalancedEntry(_)), true)
  assert_eq(ledger.balance("a"), Ok(0L))
  assert_eq(ledger.balance("b"), Ok(0L))
  assert_eq(ledger.verify_conservation(), true)

  // Account balance overflow: fill b to max_i64, then attempt +1 more -> atomic rejection!
  assert_eq(ledger.transfer("tx-max", "a", "b", max_i64, "fill", 100L) is Ok(_), true)
  assert_eq(ledger.balance("b"), Ok(max_i64))
  assert_eq(ledger.balance("a"), Ok(-max_i64))
  let overflow_res = ledger.transfer("tx-ovf", "a", "b", 1L, "overflow", 101L)
  assert_eq(overflow_res, Err(ArithmeticOverflow("b")))
  // Verify atomic rollback: neither a nor b changed!
  assert_eq(ledger.balance("b"), Ok(max_i64))
  assert_eq(ledger.balance("a"), Ok(-max_i64))
  assert_eq(ledger.verify_conservation(), true)
}

///|
test "journal immutability: mutating caller input or returned postings cannot corrupt journal" {
  let ledger = @ledger.Ledger::new()
  let _ = ledger.create_account("a", "A", Asset)
  let _ = ledger.create_account("b", "B", Asset)

  let caller_postings = [
    @ledger.Posting::new("b", 300L),
    @ledger.Posting::new("a", -300L),
  ]
  let entry = @ledger.Entry::new("tx-immut", "orig", 100L, caller_postings)
  // Mutate caller's array BEFORE and AFTER posting
  caller_postings[0] = @ledger.Posting::new("b", 999999L)
  caller_postings.push(@ledger.Posting::new("a", 1L))

  let committed = match ledger.post(entry) {
    Ok(e) => e
    Err(_) => abort("expected Ok")
  }
  // Mutate returned copy
  let ret_postings = committed.postings_copy()
  ret_postings[0] = @ledger.Posting::new("b", 1L)

  // Journal must still hold exact original [300, -300] and reject tampered retry
  let snap = ledger.entries_snapshot()
  assert_eq(snap.length(), 1)
  assert_eq(snap[0].postings_copy(), [
    @ledger.Posting::new("b", 300L),
    @ledger.Posting::new("a", -300L),
  ])
  let tampered_retry = @ledger.Entry::new("tx-immut", "tamper", 100L, [
    @ledger.Posting::new("b", 1L),
    @ledger.Posting::new("a", -1L),
  ])
  assert_eq(ledger.post(tampered_retry), Err(DuplicateTransaction("tx-immut")))
  assert_eq(ledger.balance("b"), Ok(300L))
  assert_eq(ledger.verify_conservation(), true)
}

///|
test "quickcheck property: arbitrary valid transfer sequences conserve value" {
  let mut total_succeeded = 0
  let mut total_rejected = 0
  @quickcheck.check(
    fn(input : (Int, Array[Int])) -> Bool {
      let (first_raw, rest) = input
      let amounts : Array[Int] = [first_raw]
      for x in rest {
        amounts.push(x)
      }
      let ledger = @ledger.Ledger::new()
      match ledger.create_account("a", "A", Asset) {
        Ok(_) => ()
        Err(_) => return false
      }
      match ledger.create_account("b", "B", Liability) {
        Ok(_) => ()
        Err(_) => return false
      }
      match ledger.create_account("c", "C", Equity) {
        Ok(_) => ()
        Err(_) => return false
      }
      let accts = ["a", "b", "c"]
      let mut succeeded = 0
      let mut moved_nonzero = false
      for i = 0; i < amounts.length(); i = i + 1 {
        let raw64 = amounts[i].to_int64()
        let abs_amt = if raw64 < 0L { -raw64 } else { raw64 }
        let safe_amt = abs_amt % 100000L + 1L
        let from_idx = i % 3
        let step_offset = if (raw64 & 1L) == 0L { 1 } else { 2 }
        let to_idx = (from_idx + step_offset) % 3
        let from_a = accts[from_idx]
        let to_a = accts[to_idx]
        match
          ledger.transfer(
            "qc-" + i.to_string(),
            from_a,
            to_a,
            safe_amt,
            "qc",
            i.to_int64(),
          ) {
          Ok(_) => succeeded = succeeded + 1
          Err(_) => return false
        }
        let (ba, bb, bc) = match
          (ledger.balance("a"), ledger.balance("b"), ledger.balance("c")) {
          (Ok(a), Ok(b), Ok(c)) => (a, b, c)
          _ => return false
        }
        if ba != 0L || bb != 0L || bc != 0L {
          moved_nonzero = true
        }
        if ba + bb + bc != 0L ||
          !ledger.verify_conservation() ||
          ledger.trial_balance() != 0L {
          return false
        }
      }
      if succeeded <= 0 ||
        succeeded != amounts.length() ||
        ledger.entry_count() != succeeded ||
        !moved_nonzero {
        return false
      }
      let (bal_a, bal_b, bal_c) = match
        (ledger.balance("a"), ledger.balance("b"), ledger.balance("c")) {
        (Ok(a), Ok(b), Ok(c)) => (a, b, c)
        _ => return false
      }

      // Rejected invalid transfers must all return Err and preserve exact balances & conservation
      let mut rejected = 0
      match ledger.transfer("qc-inv-zero", "a", "b", 0L, "zero", 100000L) {
        Err(InvalidTransferAmount(0L)) => rejected = rejected + 1
        _ => return false
      }
      match ledger.transfer("qc-inv-neg", "a", "b", -1L, "neg", 100001L) {
        Err(InvalidTransferAmount(-1L)) => rejected = rejected + 1
        _ => return false
      }
      match ledger.transfer("qc-inv-acct", "a", "unknown", 50L, "unk", 100002L) {
        Err(UnknownAccount("unknown")) => rejected = rejected + 1
        _ => return false
      }
      let bad_unbal = @ledger.Entry::new("qc-inv-unbal", "unbal", 100003L, [
        @ledger.Posting::new("a", 10L),
        @ledger.Posting::new("b", -5L),
      ])
      match ledger.post(bad_unbal) {
        Err(UnbalancedEntry(_)) => rejected = rejected + 1
        _ => return false
      }
      match ledger.transfer("qc-0", "a", "b", 999999L, "tamper", 100004L) {
        Err(DuplicateTransaction("qc-0")) => rejected = rejected + 1
        _ => return false
      }
      let (bal_a2, bal_b2, bal_c2) = match
        (ledger.balance("a"), ledger.balance("b"), ledger.balance("c")) {
        (Ok(a), Ok(b), Ok(c)) => (a, b, c)
        _ => return false
      }
      if rejected != 5 ||
        bal_a2 != bal_a ||
        bal_b2 != bal_b ||
        bal_c2 != bal_c ||
        bal_a2 + bal_b2 + bal_c2 != 0L ||
        ledger.entry_count() != succeeded ||
        !ledger.verify_conservation() ||
        ledger.trial_balance() != 0L {
        return false
      }
      total_succeeded = total_succeeded + succeeded
      total_rejected = total_rejected + rejected
      true
    },
    count=100U,
    seed=20261128UL,
  )
  assert_true(total_succeeded >= 100)
  assert_true(total_rejected >= 500)
}
