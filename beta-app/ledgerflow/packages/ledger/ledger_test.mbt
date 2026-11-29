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
  @quickcheck.check(
    fn(amounts : Array[Int]) -> Bool {
      let ledger = @ledger.Ledger::new()
      let _ = ledger.create_account("a", "A", Asset)
      let _ = ledger.create_account("b", "B", Liability)
      let _ = ledger.create_account("c", "C", Equity)
      for i = 0; i < amounts.length(); i = i + 1 {
        let raw = amounts[i]
        let amt = if raw < 0 { -raw.to_int64() } else { raw.to_int64() }
        let safe_amt = if amt == 0L { 1L } else { amt % 100000L + 1L }
        let from_a = if i % 2 == 0 { "a" } else { "b" }
        let to_a = if i % 3 == 0 { "c" } else { "b" }
        if from_a != to_a {
          let _ = ledger.transfer(
            "qc-" + i.to_string(),
            from_a,
            to_a,
            safe_amt,
            "qc",
            i.to_int64(),
          )
        }
      }
      ledger.verify_conservation()
    },
    count=100U,
    seed=20261128UL,
  )
}
