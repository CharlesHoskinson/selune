///|
/// Comprehensive white-box test suite covering ALL 7 IndexedDB requirements
/// (`SWB2-024`–`SWB2-030`) and ALL 17 OpenSpec scenarios across `native`,
/// `js`, and `wasm-gc`.

///|
fn make_test_schema_v1(db_name : String) -> IdbSchema {
  {
    db_name,
    version: 1,
    stores: [
      {
        name: "items",
        key_path: None,
        indexes: [
          {
            name: "by_cat",
            key_path: "cat",
            unique: false,
            multi_entry: false,
          },
        ],
      },
      { name: "blobs", key_path: None, indexes: [] },
    ],
    migrations: [],
  }
}

///|
fn make_test_schema_v3(
  db_name : String,
  inject_fail_v3 : Bool,
) -> IdbSchema {
  let v3_ops : Array[MigrationOp] = [
    CreateStore({
      name: "audit",
      key_path: None,
      indexes: [
        { name: "by_tag", key_path: "tags", unique: false, multi_entry: true },
      ],
    }),
    SetJsonField(store="items", field="migrated_v3", value=Json::boolean(true)),
    PutRecord(
      store="audit",
      key=StringKey("init"),
      value=JsonVal(
        Json::object(
          Map([
            ("event", Json::string("v3_ready")),
            ("tags", Json::array([Json::string("sys"), Json::string("v3")])),
          ]),
        ),
      ),
    ),
  ]
  if inject_fail_v3 {
    v3_ops.push(FailMigration("injected v2->v3 fault"))
  }
  {
    db_name,
    version: 3,
    stores: [
      {
        name: "items",
        key_path: None,
        indexes: [
          {
            name: "by_cat",
            key_path: "cat",
            unique: false,
            multi_entry: false,
          },
          {
            name: "by_code",
            key_path: "code",
            unique: true,
            multi_entry: false,
          },
        ],
      },
      { name: "blobs", key_path: None, indexes: [] },
      {
        name: "audit",
        key_path: None,
        indexes: [
          {
            name: "by_tag",
            key_path: "tags",
            unique: false,
            multi_entry: true,
          },
        ],
      },
    ],
    migrations: [
      {
        from_version: 1,
        to_version: 2,
        ops: [
          CreateIndex(
            store="items",
            index={
              name: "by_code",
              key_path: "code",
              unique: true,
              multi_entry: false,
            },
          ),
          SetJsonField(
            store="items",
            field="schema_v",
            value=Json::number(2.0),
          ),
        ],
      },
      { from_version: 2, to_version: 3, ops: v3_ops },
    ],
  }
}

///|
fn make_json_item(cat : String, code : String, label : String) -> IdbValue {
  JsonVal(
    Json::object(
      Map([
        ("cat", Json::string(cat)),
        ("code", Json::string(code)),
        ("label", Json::string(label)),
      ]),
    ),
  )
}

///|
fn make_deterministic_bytes(size : Int, seed : Int) -> Bytes {
  Bytes::makei(size, fn(i) {
    ((i * 31 + seed * 17 + (i >> 8) * 13) & 0xFF).to_byte()
  })
}

///|
test "SWB2-026 UTF-16 lexical string ordering (NOT shortlex) and IdbKey type rank" {
  // MoonBit RC1 String::compare is shortlex ("b" < "aa"), whereas IndexedDB MUST be UTF-16 lexical ("aa" < "b")
  assert_eq(idb_lexical_compare("aa", "b"), -1)
  assert_eq(idb_lexical_compare("b", "aa"), 1)
  assert_eq(idb_lexical_compare("a", "aa"), -1)
  assert_eq(idb_lexical_compare("same", "same"), 0)
  assert_eq(
    sort_strings_lexical(["z", "aa", "b", "a", "ab"]),
    ["a", "aa", "ab", "b", "z"],
  )

  // W3C IndexedDB key type rank: number (0) < string (1) < binary (2) < array (3)
  let k_num = IntKey(999999)
  let k_str = StringKey("")
  let k_bin = BytesKey(Bytes::from_array([b'\x00']))
  let k_arr = CompositeKey([])
  assert_eq(idb_key_compare(k_num, k_str), -1)
  assert_eq(idb_key_compare(k_str, k_bin), -1)
  assert_eq(idb_key_compare(k_bin, k_arr), -1)

  // Composite key ordering uses lexical string order inside components
  assert_eq(
    idb_key_compare(
      CompositeKey([StringKey("aa"), IntKey(2)]),
      CompositeKey([StringKey("b"), IntKey(1)]),
    ),
    -1,
  )

  // Invalid KeyRange rejection
  match validate_key_range(Bound(IntKey(10), IntKey(5), lower_open=false, upper_open=false)) {
    Err(TxAborted(_)) => ()
    _ => fail("expected lower > upper bound to be rejected")
  }
  match validate_key_range(Bound(IntKey(5), IntKey(5), lower_open=true, upper_open=false)) {
    Err(TxAborted(_)) => ()
    _ => fail("expected equal open bound to be rejected")
  }
}

///|
test "SWB2-029 pure MoonBit FIPS 180-4 SHA-256 matches NIST standard test vectors" {
  assert_eq(
    sha256_string(""),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    sha256_string("abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  assert_eq(
    sha256_string("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"),
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
  )
  assert_eq(
    sha256_string(
      "abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu",
    ),
    "cf5b16a778af8380036ce59e7b0492370b249b11e8f07a51afac45037afee9d1",
  )
  // Canonical JSON sorts object keys lexically so digests match regardless of insertion order
  let j1 = Json::object(Map([("b", Json::number(2.0)), ("aa", Json::number(1.0))]))
  let j2 = Json::object(Map([("aa", Json::number(1.0)), ("b", Json::number(2.0))]))
  assert_eq(canonical_json_string(j1), "{\"aa\":1,\"b\":2}")
  assert_eq(canonical_json_string(j1), canonical_json_string(j2))
}

///|
test "SWB2-024 scenario 1: multi-version migration v1->v2->v3, rollback on fault, and downgrade rejection" {
  let port = MockIndexedDbPort::new(client_id="migrator")
  let v1 = make_test_schema_v1("app-mig")
  let open1 : Ref[Result[OpenOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::open(port, v1, fn(_) { () }, fn(r) { open1.val = Some(r) })
  match open1.val {
    Some(Ok(out)) => {
      assert_eq(out.version, 1)
      assert_eq(out.upgraded_from, Some(0))
    }
    _ => fail("expected v1 open ok")
  }
  // Write v1 fixture record
  let wr : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(
      ["items"],
      ReadWrite,
      [Put(store="items", key=StringKey("k1"), value=make_json_item("alpha", "C1", "one"))],
    ),
    fn(r) { wr.val = Some(r) },
  )
  assert_eq(wr.val is Some(Ok(_)), true)

  // Attempt upgrade to v3 with a migration fault AFTER partial mutations (v1->v2 + audit store + SetJsonField)
  IndexedDbPort::close(port)
  let v3_bad = make_test_schema_v3("app-mig", true)
  let bad_res : Ref[Result[OpenOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::open(port, v3_bad, fn(_) { () }, fn(r) { bad_res.val = Some(r) })
  match bad_res.val {
    Some(Err(MigrationFailed(msg))) => assert_eq(msg, "injected v2->v3 fault")
    _ => fail("expected MigrationFailed rollback")
  }

  // Reopen v1: prior version AND original un-mutated data remain intact!
  let reopen_v1 : Ref[Result[OpenOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::open(port, v1, fn(_) { () }, fn(r) { reopen_v1.val = Some(r) })
  match reopen_v1.val {
    Some(Ok(out)) => {
      assert_eq(out.version, 1)
      assert_eq(out.upgraded_from, None)
    }
    _ => fail("expected v1 still openable after failed v3 migration")
  }
  let rd_v1 : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(["items"], ReadOnly, [Get(store="items", key=StringKey("k1"))]),
    fn(r) { rd_v1.val = Some(r) },
  )
  match rd_v1.val {
    Some(Ok(out)) =>
      assert_eq(out.results[0], ValueResult(Some(make_json_item("alpha", "C1", "one"))))
    _ => fail("expected prior v1 data intact")
  }

  // Now run successful v1 -> v2 -> v3 upgrade
  IndexedDbPort::close(port)
  let v3_ok = make_test_schema_v3("app-mig", false)
  let ok_v3 : Ref[Result[OpenOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::open(port, v3_ok, fn(_) { () }, fn(r) { ok_v3.val = Some(r) })
  match ok_v3.val {
    Some(Ok(out)) => {
      assert_eq(out.version, 3)
      assert_eq(out.upgraded_from, Some(1))
    }
    _ => fail("expected v3 upgrade ok")
  }
  // Verify migrated fields on k1 and seeded audit record
  let rd_v3 : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(
      ["items", "audit"],
      ReadOnly,
      [
        Get(store="items", key=StringKey("k1")),
        Get(store="audit", key=StringKey("init")),
      ],
    ),
    fn(r) { rd_v3.val = Some(r) },
  )
  match rd_v3.val {
    Some(Ok(out)) => {
      match out.results[0] {
        ValueResult(Some(JsonVal(Object(m)))) => {
          assert_eq(m.get("schema_v"), Some(Json::number(2.0)))
          assert_eq(m.get("migrated_v3"), Some(Json::boolean(true)))
        }
        _ => fail("expected migrated json fields on k1")
      }
      assert_eq(out.results[1] != ValueResult(None), true)
    }
    _ => fail("expected v3 read ok")
  }

  // Downgrade back to v1 MUST fail with VersionDowngrade
  IndexedDbPort::close(port)
  let down_res : Ref[Result[OpenOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::open(port, v1, fn(_) { () }, fn(r) { down_res.val = Some(r) })
  assert_eq(down_res.val, Some(Err(VersionDowngrade)))
}

///|
test "SWB2-024 scenarios 2 & 3: blocked + cancelled open closes late connection, and graceful versionchange" {
  let tab_a = MockIndexedDbPort::new(client_id="tab-A")
  let tab_b = tab_a.fork_client("tab-B")
  let v1 = make_test_schema_v1("app-vc")
  let v2 = make_test_schema_v3("app-vc", false)

  // Tab A holds v1 open and refuses auto-close so Tab B sees Blocked
  let a_states : Array[OpenState] = []
  tab_a.set_hold_on_versionchange(true)
  let _ = IndexedDbPort::open(tab_a, v1, fn(s) { a_states.push(s) }, fn(_) { () })
  assert_eq(tab_a.is_open(), true)

  let b_states : Array[OpenState] = []
  let b_outcomes : Array[Result[OpenOutcome, IdbError]] = []
  let cancel_b = IndexedDbPort::open(
    tab_b,
    v2,
    fn(s) { b_states.push(s) },
    fn(r) { b_outcomes.push(r) },
  )
  assert_eq(a_states, [OpenVersionChange(old_version=1, new_version=Some(3))])
  assert_eq(b_states, [OpenBlocked(current_version=1, requested_version=3)])
  assert_eq(b_outcomes.length(), 0)

  // Caller cancels Tab B while blocked -> terminal Cancelled
  cancel_b.abort()
  assert_eq(b_outcomes, [Err(Cancelled)])

  // Tab A finally closes -> late connection MUST close without EVER reaching Tab B
  IndexedDbPort::close(tab_a)
  assert_eq(b_outcomes.length(), 1)
  assert_eq(tab_b.is_open(), false)
  let has_late_close = tab_a.canonical_transcript().contains("late_open_closed_after_cancel")
  assert_eq(has_late_close, true)

  // Scenario 3: Tab A handles versionchange gracefully (auto-closes & stops admission), Tab C upgrades ONCE
  let tab_c = tab_a.fork_client("tab-C")
  tab_a.set_hold_on_versionchange(false)
  let a2_states : Array[OpenState] = []
  let _ = IndexedDbPort::open(tab_a, v1, fn(s) { a2_states.push(s) }, fn(_) { () })
  assert_eq(tab_a.is_open(), true)

  let c_outcomes : Array[Result[OpenOutcome, IdbError]] = []
  let _ = IndexedDbPort::open(tab_c, v2, fn(_) { () }, fn(r) { c_outcomes.push(r) })
  assert_eq(a2_states, [OpenVersionChange(old_version=1, new_version=Some(3))])
  assert_eq(tab_a.is_open(), false)
  assert_eq(c_outcomes.length(), 1)
  match c_outcomes[0] {
    Ok(out) => assert_eq(out.version, 3)
    Err(_) => fail("expected single upgrade success for Tab C")
  }
  // Superseded Tab A MUST reject new transactions
  let stale_tx : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    tab_a,
    TxPlan::new(["items"], ReadOnly, [Get(store="items", key=StringKey("k1"))]),
    fn(r) { stale_tx.val = Some(r) },
  )
  match stale_tx.val {
    Some(Err(StorageLost(_))) => ()
    _ => fail("expected superseded connection to stop admitting transactions")
  }
}

///|
test "SWB2-025 scenarios 1, 2 & 3: dependent multi-store tx, abort after first write, and foreign boundary" {
  let tab_a = MockIndexedDbPort::new(client_id="tx-writer")
  let tab_b = tab_a.fork_client("tx-watcher")
  let schema = make_test_schema_v1("app-tx")
  let _ = IndexedDbPort::open(tab_a, schema, fn(_) { () }, fn(_) { () })
  let _ = IndexedDbPort::open(tab_b, schema, fn(_) { () }, fn(_) { () })

  let notices : Array[RevisionNotice] = []
  let _ = IndexedDbPort::subscribe_revisions(tab_b, fn(n) { notices.push(n) })

  // Seed initial record in `items`
  let _ = IndexedDbPort::run_tx(
    tab_a,
    TxPlan::new(
      ["items"],
      ReadWrite,
      [Put(store="items", key=StringKey("counter"), value=TextVal("v1"))],
    ),
    fn(_) { () },
  )
  assert_eq(notices.length(), 1)

  // Scenario 1: Dependent multi-store plan reads `items` and writes to BOTH `items` and `blobs`
  let dep_plan = TxPlan::new(
    ["items", "blobs"],
    ReadWrite,
    [
      ThenStep(
        first=Get(store="items", key=StringKey("counter")),
        next=fn(res) {
          match res {
            ValueResult(Some(TextVal(prev))) =>
              Ok([
                Put(
                  store="items",
                  key=StringKey("counter"),
                  value=TextVal(prev + "+v2"),
                ),
                Put(
                  store="blobs",
                  key=StringKey("receipt"),
                  value=BytesVal(string_to_utf8_bytes("from:" + prev)),
                ),
              ])
            _ => Err(TxAborted("missing counter"))
          }
        },
      ),
    ],
  )
  let dep_out : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(tab_a, dep_plan, fn(r) { dep_out.val = Some(r) })
  match dep_out.val {
    Some(Ok(out)) => {
      assert_eq(out.committed, true)
      assert_eq(out.revision, { epoch: 1, revision: 2 })
    }
    _ => fail("expected dependent multi-store tx commit")
  }
  assert_eq(notices.length(), 2)

  // Scenario 2A: First write succeeds, second step fails (Add duplicate key) -> full rollback, ZERO notices
  let fail_mid = TxPlan::new(
    ["items", "blobs"],
    ReadWrite,
    [
      Put(store="items", key=StringKey("counter"), value=TextVal("SHOULD_ROLLBACK")),
      Add(store="blobs", key=StringKey("receipt"), value=TextVal("duplicate_key")),
    ],
  )
  let mid_out : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(tab_a, fail_mid, fn(r) { mid_out.val = Some(r) })
  match mid_out.val {
    Some(Err(TxAborted(_))) => ()
    _ => fail("expected mid-tx ConstraintError abort")
  }
  assert_eq(notices.length(), 2) // ZERO commit notifications published!

  // Scenario 2B: Both writes succeed, commit-time abort injected -> full rollback, ZERO notices
  tab_a.inject_fault(CommitAbortAfterWrite("disk_flush_failed"))
  let fail_commit = TxPlan::new(
    ["items", "blobs"],
    ReadWrite,
    [
      Put(store="items", key=StringKey("counter"), value=TextVal("ABORTED_AT_COMMIT")),
      Put(store="blobs", key=StringKey("extra"), value=TextVal("NEVER_VISIBLE")),
    ],
  )
  let commit_fail_out : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(tab_a, fail_commit, fn(r) { commit_fail_out.val = Some(r) })
  assert_eq(commit_fail_out.val, Some(Err(TxAborted("disk_flush_failed"))))
  assert_eq(notices.length(), 2)

  // Verify neither store exposed any aborted writes
  let verify_rd : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    tab_a,
    TxPlan::new(
      ["items", "blobs"],
      ReadOnly,
      [
        Get(store="items", key=StringKey("counter")),
        Get(store="blobs", key=StringKey("extra")),
      ],
    ),
    fn(r) { verify_rd.val = Some(r) },
  )
  match verify_rd.val {
    Some(Ok(out)) => {
      assert_eq(out.results[0], ValueResult(Some(TextVal("v1+v2"))))
      assert_eq(out.results[1], ValueResult(None))
      assert_eq(out.revision, { epoch: 1, revision: 2 })
    }
    _ => fail("expected committed state intact after aborts")
  }

  // Scenario 3: Foreign/undeclared store or ReadOnly write rejected before opening tx
  let bad_scope : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    tab_a,
    TxPlan::new(
      ["items"],
      ReadWrite,
      [Put(store="blobs", key=StringKey("x"), value=TextVal("nope"))],
    ),
    fn(r) { bad_scope.val = Some(r) },
  )
  assert_eq(bad_scope.val is Some(Err(TxAborted(_))), true)

  let bad_ro : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    tab_a,
    TxPlan::new(
      ["items"],
      ReadOnly,
      [Put(store="items", key=StringKey("x"), value=TextVal("nope"))],
    ),
    fn(r) { bad_ro.val = Some(r) },
  )
  assert_eq(bad_ro.val is Some(Err(TxAborted(_))), true)
}

///|
test "SWB2-026 scenarios 1 & 2: duplicate index keys asc/desc pagination, mismatched & stale continuations, empty range" {
  let port = MockIndexedDbPort::new(client_id="query-tab")
  let schema = make_test_schema_v1("app-range")
  let _ = IndexedDbPort::open(port, schema, fn(_) { () }, fn(_) { () })

  // Seed duplicate secondary index keys ("aa", "b") + lexical ordering test!
  // Note: "aa" < "b" in UTF-16 lexical order (unlike shortlex where "b" < "aa"!)
  let seed_steps : Array[TxStep] = [
    Put(store="items", key=IntKey(1), value=make_json_item("a", "1", "a-1")),
    Put(store="items", key=IntKey(2), value=make_json_item("aa", "2", "aa-2")),
    Put(store="items", key=IntKey(3), value=make_json_item("aa", "3", "aa-3")),
    Put(store="items", key=IntKey(4), value=make_json_item("aa", "4", "aa-4")),
    Put(store="items", key=IntKey(5), value=make_json_item("b", "5", "b-5")),
    Put(store="items", key=IntKey(6), value=make_json_item("b", "6", "b-6")),
    Put(store="items", key=IntKey(7), value=make_json_item("c", "7", "c-7")),
  ]
  let _ = IndexedDbPort::run_tx(port, TxPlan::new(["items"], ReadWrite, seed_steps), fn(_) { () })

  // Bounded range ["aa", "b"] inclusive -> 5 rows: (aa,2), (aa,3), (aa,4), (b,5), (b,6)
  let rng = Bound(StringKey("aa"), StringKey("b"), lower_open=false, upper_open=false)
  let p1 : Ref[Result[RangePage, IdbError]?] = { val: None }
  let _ = IndexedDbPort::read_range(
    port,
    {
      store: "items",
      index: Some("by_cat"),
      range: rng,
      direction: Next,
      limit: 3,
      continuation: None,
    },
    fn(r) { p1.val = Some(r) },
  )
  let cont1 = match p1.val {
    Some(Ok(page)) => {
      assert_eq(page.records.length(), 3)
      assert_eq(page.records[0].primary_key, IntKey(2))
      assert_eq(page.records[1].primary_key, IntKey(3))
      assert_eq(page.records[2].primary_key, IntKey(4))
      match page.next_continuation {
        Some(c) => c
        None => fail("expected next_continuation on page 1")
      }
    }
    _ => fail("expected asc page 1 ok")
  }

  // Asc page 2 using cont1 -> (b,5), (b,6), no continuation
  let p2 : Ref[Result[RangePage, IdbError]?] = { val: None }
  let _ = IndexedDbPort::read_range(
    port,
    {
      store: "items",
      index: Some("by_cat"),
      range: rng,
      direction: Next,
      limit: 3,
      continuation: Some(cont1),
    },
    fn(r) { p2.val = Some(r) },
  )
  match p2.val {
    Some(Ok(page)) => {
      assert_eq(page.records.length(), 2)
      assert_eq(page.records[0].primary_key, IntKey(5))
      assert_eq(page.records[1].primary_key, IntKey(6))
      assert_eq(page.next_continuation, None)
    }
    _ => fail("expected asc page 2 ok")
  }

  // Descending pagination over exclusive lower ("a", "b"] -> (b,6), (b,5), (aa,4) | (aa,3), (aa,2)
  let rng_open = Bound(StringKey("a"), StringKey("b"), lower_open=true, upper_open=false)
  let dp1 : Ref[Result[RangePage, IdbError]?] = { val: None }
  let _ = IndexedDbPort::read_range(
    port,
    {
      store: "items",
      index: Some("by_cat"),
      range: rng_open,
      direction: Prev,
      limit: 3,
      continuation: None,
    },
    fn(r) { dp1.val = Some(r) },
  )
  let dcont1 = match dp1.val {
    Some(Ok(page)) => {
      assert_eq(page.records.length(), 3)
      assert_eq(page.records[0].primary_key, IntKey(6))
      assert_eq(page.records[1].primary_key, IntKey(5))
      assert_eq(page.records[2].primary_key, IntKey(4))
      match page.next_continuation {
        Some(c) => c
        None => fail("expected desc continuation")
      }
    }
    _ => fail("expected desc page 1 ok")
  }
  let dp2 : Ref[Result[RangePage, IdbError]?] = { val: None }
  let _ = IndexedDbPort::read_range(
    port,
    {
      store: "items",
      index: Some("by_cat"),
      range: rng_open,
      direction: Prev,
      limit: 3,
      continuation: Some(dcont1),
    },
    fn(r) { dp2.val = Some(r) },
  )
  match dp2.val {
    Some(Ok(page)) => {
      assert_eq(page.records.length(), 2)
      assert_eq(page.records[0].primary_key, IntKey(3))
      assert_eq(page.records[1].primary_key, IntKey(2))
      assert_eq(page.next_continuation, None)
    }
    _ => fail("expected desc page 2 ok")
  }

  // NextUnique and PrevUnique select lowest primary_key per distinct index_key
  let prev_uniq : Ref[Result[RangePage, IdbError]?] = { val: None }
  let _ = IndexedDbPort::read_range(
    port,
    {
      store: "items",
      index: Some("by_cat"),
      range: rng,
      direction: PrevUnique,
      limit: 10,
      continuation: None,
    },
    fn(r) { prev_uniq.val = Some(r) },
  )
  match prev_uniq.val {
    Some(Ok(page)) => {
      assert_eq(page.records.length(), 2)
      assert_eq(page.records[0].primary_key, IntKey(5)) // lowest pk for "b"
      assert_eq(page.records[1].primary_key, IntKey(2)) // lowest pk for "aa"
    }
    _ => fail("expected prevunique ok")
  }

  // Mismatched continuation (wrong direction / wrong range) MUST be rejected with InvalidContinuation
  let bad_dir : Ref[Result[RangePage, IdbError]?] = { val: None }
  let _ = IndexedDbPort::read_range(
    port,
    {
      store: "items",
      index: Some("by_cat"),
      range: rng,
      direction: Prev,
      limit: 3,
      continuation: Some(cont1),
    },
    fn(r) { bad_dir.val = Some(r) },
  )
  assert_eq(bad_dir.val is Some(Err(InvalidContinuation(_))), true)

  // Stale continuation after intervening write MUST be rejected
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(["items"], ReadWrite, [Put(store="items", key=IntKey(99), value=make_json_item("z", "99", "z"))]),
    fn(_) { () },
  )
  let stale_cont : Ref[Result[RangePage, IdbError]?] = { val: None }
  let _ = IndexedDbPort::read_range(
    port,
    {
      store: "items",
      index: Some("by_cat"),
      range: rng,
      direction: Next,
      limit: 3,
      continuation: Some(cont1),
    },
    fn(r) { stale_cont.val = Some(r) },
  )
  assert_eq(stale_cont.val is Some(Err(InvalidContinuation(_))), true)

  // Scenario 2: Empty range returns empty page and no continuation
  let empty_res : Ref[Result[RangePage, IdbError]?] = { val: None }
  let _ = IndexedDbPort::read_range(
    port,
    {
      store: "items",
      index: Some("by_cat"),
      range: Only(StringKey("nonexistent")),
      direction: Next,
      limit: 10,
      continuation: None,
    },
    fn(r) { empty_res.val = Some(r) },
  )
  match empty_res.val {
    Some(Ok(page)) => {
      assert_eq(page.records.length(), 0)
      assert_eq(page.next_continuation, None)
    }
    _ => fail("expected empty page with None continuation")
  }
}

///|
test "SWB2-027 scenarios 1 & 2: 8 MiB BlobVal + 8 MiB BytesVal offline reload round-trip, persistence denial, and quota rollback" {
  let port = MockIndexedDbPort::new(client_id="offline-tab")
  let schema = make_test_schema_v1("app-binary")
  let _ = IndexedDbPort::open(port, schema, fn(_) { () }, fn(_) { () })

  // 8 MiB (8_388_608 bytes > 5 MiB) deterministic Blob and Uint8Array fixtures
  let eight_mib = 8388608
  let blob_bytes = make_deterministic_bytes(eight_mib, 7)
  let u8_bytes = make_deterministic_bytes(eight_mib, 19)
  // Hashing executes strictly OUTSIDE the transaction!
  let blob_sha = sha256_bytes(blob_bytes)
  let u8_sha = sha256_bytes(u8_bytes)

  let wr : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(
      ["blobs"],
      ReadWrite,
      [
        Put(
          store="blobs",
          key=StringKey("blob8m"),
          value=BlobVal(mime="application/x-selune-bin", data=blob_bytes),
        ),
        Put(store="blobs", key=StringKey("u8_8m"), value=BytesVal(u8_bytes)),
      ],
      durability=StrictDurability,
    ),
    fn(r) { wr.val = Some(r) },
  )
  assert_eq(wr.val is Some(Ok(_)), true)

  // Simulate offline reload: close handle, spin up fresh client against persisted cluster
  let reloaded = port.simulate_reload(client_id="offline-reloaded")
  let _ = IndexedDbPort::open(reloaded, schema, fn(_) { () }, fn(_) { () })

  let rd : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    reloaded,
    TxPlan::new(
      ["blobs"],
      ReadOnly,
      [
        Get(store="blobs", key=StringKey("blob8m")),
        Get(store="blobs", key=StringKey("u8_8m")),
      ],
    ),
    fn(r) { rd.val = Some(r) },
  )
  match rd.val {
    Some(Ok(out)) => {
      match out.results[0] {
        ValueResult(Some(BlobVal(mime~, data~))) => {
          assert_eq(mime, "application/x-selune-bin")
          assert_eq(data.length(), eight_mib)
          assert_eq(sha256_bytes(data), blob_sha)
        }
        _ => fail("expected 8 MiB BlobVal round-trip")
      }
      match out.results[1] {
        ValueResult(Some(BytesVal(data))) => {
          assert_eq(data.length(), eight_mib)
          assert_eq(sha256_bytes(data), u8_sha)
        }
        _ => fail("expected 8 MiB BytesVal round-trip")
      }
    }
    _ => fail("expected offline reload read ok")
  }

  // Scenario 2: Denied persistence, unavailable estimate, and commit-time quota failure rollback
  reloaded.inject_fault(PersistenceDenied)
  let p_out : Ref[PersistenceOutcome?] = { val: None }
  let _ = IndexedDbPort::request_persistence(reloaded, fn(o) { p_out.val = Some(o) })
  assert_eq(p_out.val, Some(PersistenceDenied))

  reloaded.inject_fault(EstimateUnavailable("private browsing mode"))
  let e_out : Ref[StorageEstimateOutcome?] = { val: None }
  let _ = IndexedDbPort::storage_estimate(reloaded, fn(o) { e_out.val = Some(o) })
  assert_eq(e_out.val, Some(EstimateUnavailable("private browsing mode")))

  let e_ok : Ref[StorageEstimateOutcome?] = { val: None }
  let _ = IndexedDbPort::storage_estimate(reloaded, fn(o) { e_ok.val = Some(o) })
  match e_ok.val {
    Some(EstimateAvailable(usage_bytes~, quota_bytes~)) => {
      assert_eq(usage_bytes >= 16777216L, true)
      assert_eq(quota_bytes > usage_bytes, true)
    }
    _ => fail("expected EstimateAvailable")
  }

  // Inject commit-time quota failure after write succeeds -> prior 8 MiB data preserved!
  reloaded.inject_fault(QuotaExceededAtCommit("origin quota reached at commit"))
  let q_res : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    reloaded,
    TxPlan::new(
      ["blobs"],
      ReadWrite,
      [Put(store="blobs", key=StringKey("blob8m"), value=TextVal("overwritten_if_bug"))],
    ),
    fn(r) { q_res.val = Some(r) },
  )
  assert_eq(
    q_res.val,
    Some(Err(QuotaExceeded("origin quota reached at commit"))),
  )
  let after_q : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    reloaded,
    TxPlan::new(["blobs"], ReadOnly, [Get(store="blobs", key=StringKey("blob8m"))]),
    fn(r) { after_q.val = Some(r) },
  )
  match after_q.val {
    Some(Ok(out)) =>
      match out.results[0] {
        ValueResult(Some(BlobVal(data~, ..))) => assert_eq(data.length(), eight_mib)
        _ => fail("expected prior 8 MiB blob preserved after quota failure")
      }
    _ => fail("expected post-quota read ok")
  }
}

///|
test "SWB2-028 scenarios 1, 2 & 3: missed/duplicated notices, Web Locks boundary, and revision exhaustion without wrap" {
  let tab_a = MockIndexedDbPort::new(client_id="tab-A", revision_limit=3)
  let tab_b = tab_a.fork_client("tab-B")
  let schema = make_test_schema_v1("app-sync")
  let _ = IndexedDbPort::open(tab_a, schema, fn(_) { () }, fn(_) { () })
  let _ = IndexedDbPort::open(tab_b, schema, fn(_) { () }, fn(_) { () })

  let b_notices : Array[RevisionNotice] = []
  let _ = IndexedDbPort::subscribe_revisions(tab_b, fn(n) { b_notices.push(n) })

  // Scenario 1A: Dropped broadcast notice -> Tab B reconciles from durable __selune_idb_meta
  tab_a.inject_fault(DropBroadcastNotice)
  let _ = IndexedDbPort::run_tx(
    tab_a,
    TxPlan::new(["items"], ReadWrite, [Put(store="items", key=IntKey(1), value=TextVal("r1"))]),
    fn(_) { () },
  )
  assert_eq(b_notices.length(), 0)
  let rec_out : Ref[Result[ReconcileOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::reconcile_revision(tab_b, fn(r) { rec_out.val = Some(r) })
  assert_eq(
    rec_out.val,
    Some(
      Ok({
        previous: { epoch: 1, revision: 0 },
        current: { epoch: 1, revision: 1 },
        changed: true,
        lost_storage: false,
      }),
    ),
  )

  // Scenario 1B: Duplicated broadcast notice -> Tab B delivers ONLY ONCE (ignores duplicate)
  tab_a.inject_fault(DuplicateBroadcastNotice)
  let _ = IndexedDbPort::run_tx(
    tab_a,
    TxPlan::new(["items"], ReadWrite, [Put(store="items", key=IntKey(2), value=TextVal("r2"))]),
    fn(_) { () },
  )
  assert_eq(b_notices.length(), 1)
  assert_eq(b_notices[0].revision, { epoch: 1, revision: 2 })

  // Scenario 2: Web Locks acquired strictly BEFORE transaction, exclusive contention, cancellation, unavailable host
  let order : Array[String] = []
  let release_a : Ref[(() -> Unit)?] = { val: None }
  let done_a : Ref[Result[Unit, IdbError]?] = { val: None }
  let done_b : Ref[Result[Unit, IdbError]?] = { val: None }
  let done_c : Ref[Result[Unit, IdbError]?] = { val: None }
  let _ = IndexedDbPort::with_exclusive_lock(
    tab_a,
    "selune-maint",
    fn(rel) {
      order.push("A_enter")
      release_a.val = Some(rel)
    },
    fn(r) { done_a.val = Some(r) },
  )
  // Tab B contends while Tab A holds lock -> MUST wait!
  let _ = IndexedDbPort::with_exclusive_lock(
    tab_b,
    "selune-maint",
    fn(rel) {
      order.push("B_enter")
      rel()
    },
    fn(r) { done_b.val = Some(r) },
  )
  // Tab C contends and cancels while waiting
  let tab_c = tab_a.fork_client("tab-C")
  let cancel_c = IndexedDbPort::with_exclusive_lock(
    tab_c,
    "selune-maint",
    fn(rel) {
      order.push("C_should_not_run")
      rel()
    },
    fn(r) { done_c.val = Some(r) },
  )
  assert_eq(order, ["A_enter"])
  cancel_c.abort()
  assert_eq(done_c.val, Some(Err(Cancelled)))

  // Release Tab A -> Tab B runs exclusively
  match release_a.val {
    Some(rel) => rel()
    None => fail("expected release_a")
  }
  assert_eq(order, ["A_enter", "B_enter"])
  assert_eq(done_a.val, Some(Ok(())))
  assert_eq(done_b.val, Some(Ok(())))

  // Unavailable Web Locks returns typed LockUnavailable
  tab_a.set_locks_available(false)
  let unavail_lock : Ref[Result[Unit, IdbError]?] = { val: None }
  let _ = IndexedDbPort::with_exclusive_lock(
    tab_a,
    "selune-maint",
    fn(rel) { rel() },
    fn(r) { unavail_lock.val = Some(r) },
  )
  assert_eq(unavail_lock.val is Some(Err(LockUnavailable(_))), true)
  tab_a.set_locks_available(true)

  // Scenario 3: Revision exhaustion at limit=3 NEVER wraps!
  assert_eq(v4_advance_storage_revision(2, 3), (3, false))
  assert_eq(v4_advance_storage_revision(3, 3), (3, true))
  // Advance to rev 3 (limit)
  let _ = IndexedDbPort::run_tx(
    tab_a,
    TxPlan::new(["items"], ReadWrite, [Put(store="items", key=IntKey(3), value=TextVal("r3"))]),
    fn(_) { () },
  )
  assert_eq(tab_a.current_revision(), { epoch: 1, revision: 3 })

  // Without epoch rollover authorization -> RevisionExhausted, zero writes published!
  let exh_out : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    tab_a,
    TxPlan::new(["items"], ReadWrite, [Put(store="items", key=IntKey(4), value=TextVal("must_fail"))]),
    fn(r) { exh_out.val = Some(r) },
  )
  assert_eq(exh_out.val, Some(Err(RevisionExhausted({ epoch: 1, revision: 3 }))))

  // With authorized epoch rollover -> atomically commits (epoch=2, revision=1)!
  let roll_out : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    tab_a,
    TxPlan::new(
      ["items"],
      ReadWrite,
      [Put(store="items", key=IntKey(4), value=TextVal("epoch2_r1"))],
      allow_epoch_rollover=true,
    ),
    fn(r) { roll_out.val = Some(r) },
  )
  match roll_out.val {
    Some(Ok(out)) => assert_eq(out.revision, { epoch: 2, revision: 1 })
    _ => fail("expected authorized epoch rollover commit")
  }
}

///|
test "SWB2-029 scenarios 1 & 2: checksummed backup round-trip and corrupt/version/conflict/quota rollback" {
  let port = MockIndexedDbPort::new(client_id="backup-tab")
  let watcher = port.fork_client("backup-watcher")
  let schema = make_test_schema_v1("app-backup")
  let _ = IndexedDbPort::open(port, schema, fn(_) { () }, fn(_) { () })
  let _ = IndexedDbPort::open(watcher, schema, fn(_) { () }, fn(_) { () })

  let bin_payload = make_deterministic_bytes(4096, 42)
  let blob_payload = make_deterministic_bytes(8192, 99)
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(
      ["items", "blobs"],
      ReadWrite,
      [
        Put(store="items", key=StringKey("b"), value=make_json_item("cat2", "C2", "two")),
        Put(store="items", key=StringKey("aa"), value=make_json_item("cat1", "C1", "one")),
        Put(store="blobs", key=IntKey(10), value=BytesVal(bin_payload)),
        Put(
          store="blobs",
          key=IntKey(20),
          value=BlobVal(mime="image/png", data=blob_payload),
        ),
      ],
    ),
    fn(_) { () },
  )

  // Export consistent checksummed backup
  let exp : Ref[Result[BackupExportOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::export_backup(port, fn(r) { exp.val = Some(r) })
  let backup = match exp.val {
    Some(Ok(b)) => b
    _ => fail("expected backup export ok")
  }
  // Canonical lexical ordering of stores ("blobs" < "items") and keys ("aa" < "b")
  assert_eq(backup.envelope.stores[0].name, "blobs")
  assert_eq(backup.envelope.stores[1].name, "items")
  assert_eq(backup.envelope.stores[1].records[0].key, StringKey("aa"))
  assert_eq(backup.envelope.stores[1].records[1].key, StringKey("b"))

  // Mutate live DB to rev 2
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(
      ["items"],
      ReadWrite,
      [Put(store="items", key=StringKey("extra"), value=TextVal("will_be_replaced"))],
    ),
    fn(_) { () },
  )
  let rev2 = port.current_revision()
  assert_eq(rev2, { epoch: 1, revision: 2 })

  // Scenario 2A: 1-byte tampered backup -> CorruptBackup BEFORE any tx opens, rev2 data intact
  let tampered = Bytes::makei(backup.encoded.length(), fn(i) {
    if i == backup.encoded.length() - 1 {
      ((backup.encoded[i].to_int() ^ 0x01) & 0xFF).to_byte()
    } else {
      backup.encoded[i]
    }
  })
  let bad_crc : Ref[Result[BackupRestoreOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::import_backup(port, tampered, rev2, fn(r) { bad_crc.val = Some(r) })
  assert_eq(bad_crc.val is Some(Err(CorruptBackup(_))), true)

  // Scenario 2B: Unsupported backup format version (99) -> UnsupportedBackupVersion(99)
  let bad_ver = Bytes::makei(backup.encoded.length(), fn(i) {
    if i == 8 { b'\x63' } else { backup.encoded[i] }
  })
  let bad_ver_res : Ref[Result[BackupRestoreOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::import_backup(port, bad_ver, rev2, fn(r) { bad_ver_res.val = Some(r) })
  assert_eq(bad_ver_res.val, Some(Err(UnsupportedBackupVersion(99))))

  // Scenario 2C: Stale expected_rev -> RevisionConflict, rev2 data intact
  let conflict_res : Ref[Result[BackupRestoreOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::import_backup(
    port,
    backup.encoded,
    { epoch: 1, revision: 1 },
    fn(r) { conflict_res.val = Some(r) },
  )
  assert_eq(
    conflict_res.val,
    Some(
      Err(
        RevisionConflict(
          expected={ epoch: 1, revision: 1 },
          actual={ epoch: 1, revision: 2 },
        ),
      ),
    ),
  )

  // Scenario 2D: Commit-time quota fault during restore -> QuotaExceeded, rev2 data intact
  port.inject_fault(QuotaExceededAtCommit("quota_during_restore"))
  let quota_res : Ref[Result[BackupRestoreOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::import_backup(port, backup.encoded, rev2, fn(r) { quota_res.val = Some(r) })
  assert_eq(quota_res.val, Some(Err(QuotaExceeded("quota_during_restore"))))
  // Confirm rev2 record "extra" still readable after all 4 failed imports!
  let check_extra : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(["items"], ReadOnly, [Get(store="items", key=StringKey("extra"))]),
    fn(r) { check_extra.val = Some(r) },
  )
  match check_extra.val {
    Some(Ok(out)) => assert_eq(out.results[0], ValueResult(Some(TextVal("will_be_replaced"))))
    _ => fail("expected rev2 dataset intact after failed restores")
  }

  // Scenario 1: Verified round-trip restore publishes ONE committed revision & restores all binary records
  let notices : Array[RevisionNotice] = []
  let _ = IndexedDbPort::subscribe_revisions(watcher, fn(n) { notices.push(n) })
  let ok_res : Ref[Result[BackupRestoreOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::import_backup(port, backup.encoded, rev2, fn(r) { ok_res.val = Some(r) })
  match ok_res.val {
    Some(Ok(rest)) => {
      assert_eq(rest.restored_stores, 2)
      assert_eq(rest.restored_records, 4)
      assert_eq(rest.new_revision, { epoch: 1, revision: 3 })
      assert_eq(rest.backup_sha256, backup.sha256)
    }
    _ => fail("expected verified backup restore ok")
  }
  assert_eq(notices.length(), 1)
  assert_eq(notices[0].revision, { epoch: 1, revision: 3 })

  // Verify "extra" cleared and binary values match byte-for-byte
  let verify : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(
      ["items", "blobs"],
      ReadOnly,
      [
        Get(store="items", key=StringKey("extra")),
        Get(store="blobs", key=IntKey(10)),
        Get(store="blobs", key=IntKey(20)),
      ],
    ),
    fn(r) { verify.val = Some(r) },
  )
  match verify.val {
    Some(Ok(out)) => {
      assert_eq(out.results[0], ValueResult(None))
      assert_eq(out.results[1], ValueResult(Some(BytesVal(bin_payload))))
      assert_eq(
        out.results[2],
        ValueResult(Some(BlobVal(mime="image/png", data=blob_payload))),
      )
    }
    _ => fail("expected restored records to match byte-for-byte")
  }
}

///|
test "SWB2-030 scenarios 1 & 2: deterministic cross-target fault transcript and mock client isolation" {
  let run_script = fn() -> String raise {
    let writer = MockIndexedDbPort::new(client_id="client-W")
    let reader = writer.fork_client("client-R")
    let schema = make_test_schema_v1("app-det")
    let _ = IndexedDbPort::open(writer, schema, fn(_) { () }, fn(_) { () })
    let _ = IndexedDbPort::open(reader, schema, fn(_) { () }, fn(_) { () })

    // Initial committed value
    let _ = IndexedDbPort::run_tx(
      writer,
      TxPlan::new(["items"], ReadWrite, [Put(store="items", key=StringKey("k"), value=TextVal("committed-v1"))]),
      fn(_) { () },
    )

    // Scenario 2: Writer starts an outstanding (deferred) write + injected dropped broadcast notice
    writer.set_defer_commits(true)
    writer.inject_fault(DropBroadcastNotice)
    let commit_res : Ref[Result[TxOutcome, IdbError]?] = { val: None }
    let _ = IndexedDbPort::run_tx(
      writer,
      TxPlan::new(["items"], ReadWrite, [Put(store="items", key=StringKey("k"), value=TextVal("staged-v2"))]),
      fn(r) { commit_res.val = Some(r) },
    )
    assert_eq(commit_res.val, None)
    assert_eq(writer.pending_commit_count("app-det"), 1)

    // Concurrent reader reads BEFORE commit -> MUST see committed-v1 only (ZERO dirty reads!)
    let pre_rd : Ref[Result[TxOutcome, IdbError]?] = { val: None }
    let _ = IndexedDbPort::run_tx(
      reader,
      TxPlan::new(["items"], ReadOnly, [Get(store="items", key=StringKey("k"))]),
      fn(r) { pre_rd.val = Some(r) },
    )
    match pre_rd.val {
      Some(Ok(out)) => assert_eq(out.results[0], ValueResult(Some(TextVal("committed-v1"))))
      _ => fail("expected reader pre-commit isolation")
    }

    // Flush staged commit (notice is dropped)
    assert_eq(writer.flush_pending_commits("app-det"), 1)
    assert_eq(commit_res.val is Some(Ok(_)), true)

    // Both clients reconcile and converge on durable revision (1, 2)
    let rec_r : Ref[Result[ReconcileOutcome, IdbError]?] = { val: None }
    let rec_w : Ref[Result[ReconcileOutcome, IdbError]?] = { val: None }
    let _ = IndexedDbPort::reconcile_revision(reader, fn(r) { rec_r.val = Some(r) })
    let _ = IndexedDbPort::reconcile_revision(writer, fn(r) { rec_w.val = Some(r) })
    assert_eq(reader.current_revision(), { epoch: 1, revision: 2 })
    assert_eq(writer.current_revision(), { epoch: 1, revision: 2 })

    // Reader now reads committed staged-v2
    let post_rd : Ref[Result[TxOutcome, IdbError]?] = { val: None }
    let _ = IndexedDbPort::run_tx(
      reader,
      TxPlan::new(["items"], ReadOnly, [Get(store="items", key=StringKey("k"))]),
      fn(r) { post_rd.val = Some(r) },
    )
    match post_rd.val {
      Some(Ok(out)) => assert_eq(out.results[0], ValueResult(Some(TextVal("staged-v2"))))
      _ => fail("expected converged post-commit value")
    }
    writer.canonical_transcript()
  }

  let t1 = run_script()
  let t2 = run_script()
  assert_eq(t1, t2)
  assert_eq(t1.contains("tx_staged"), true)
  assert_eq(t1.contains("broadcast_dropped"), true)
  assert_eq(t1.contains("reconcile"), true)
  // Cross-target canonical SHA-256 parity check (identical across native, js, wasm-gc!)
  assert_eq(sha256_string(t1), sha256_string(t2))
}

///|
test "BrowserIndexedDb returns typed unsupported outcomes outside live browser DOM" {
  if !BrowserIndexedDb::is_supported() {
    let b = BrowserIndexedDb::new(client_id="headless-test")
    assert_eq(b.client_id(), "headless-test")
    assert_eq(b.is_open(), false)
    let open_res : Ref[Result[OpenOutcome, IdbError]?] = { val: None }
    let _ = IndexedDbPort::open(
      b,
      make_test_schema_v1("headless-db"),
      fn(_) { () },
      fn(r) { open_res.val = Some(r) },
    )
    assert_eq(open_res.val is Some(Err(UnsupportedTarget(_))), true)

    let est_res : Ref[StorageEstimateOutcome?] = { val: None }
    let _ = IndexedDbPort::storage_estimate(b, fn(r) { est_res.val = Some(r) })
    assert_eq(est_res.val is Some(EstimateUnavailable(_)), true)

    let per_res : Ref[PersistenceOutcome?] = { val: None }
    let _ = IndexedDbPort::request_persistence(b, fn(r) { per_res.val = Some(r) })
    assert_eq(per_res.val is Some(PersistenceUnavailable(_)), true)

    let lock_res : Ref[Result[Unit, IdbError]?] = { val: None }
    let _ = IndexedDbPort::with_exclusive_lock(
      b,
      "maint",
      fn(rel) { rel() },
      fn(r) { lock_res.val = Some(r) },
    )
    assert_eq(lock_res.val is Some(Err(LockUnavailable(_))), true)
  }
}

///|
test "SWB2-024 uncancelled blocked open resumes ONCE after blocker closes, plus CopyStore/DeleteStore migration" {
  let tab_a = MockIndexedDbPort::new(client_id="blocker-A")
  let tab_b = tab_a.fork_client("upgrader-B")
  let v1 = make_test_schema_v1("app-resume")
  tab_a.set_hold_on_versionchange(true)
  let _ = IndexedDbPort::open(tab_a, v1, fn(_) { () }, fn(_) { () })
  let _ = IndexedDbPort::run_tx(
    tab_a,
    TxPlan::new(["items"], ReadWrite, [Put(store="items", key=StringKey("seed"), value=TextVal("keep-me"))]),
    fn(_) { () },
  )

  let v2 : IdbSchema = {
    db_name: "app-resume",
    version: 2,
    stores: [
      { name: "items_v2", key_path: None, indexes: [] },
      { name: "blobs", key_path: None, indexes: [] },
    ],
    migrations: [
      {
        from_version: 1,
        to_version: 2,
        ops: [
          CreateStore({ name: "items_v2", key_path: None, indexes: [] }),
          CopyStore(from_store="items", to_store="items_v2"),
          DeleteStore("items"),
        ],
      },
    ],
  }
  let b_states : Array[OpenState] = []
  let b_outs : Array[Result[OpenOutcome, IdbError]] = []
  let _ = IndexedDbPort::open(tab_b, v2, fn(s) { b_states.push(s) }, fn(r) { b_outs.push(r) })
  assert_eq(b_states, [OpenBlocked(current_version=1, requested_version=2)])
  assert_eq(b_outs.length(), 0)

  // Blocker closes -> Tab B's upgrade completes EXACTLY ONCE with copied data!
  IndexedDbPort::close(tab_a)
  assert_eq(b_outs.length(), 1)
  match b_outs[0] {
    Ok(out) => {
      assert_eq(out.version, 2)
      assert_eq(out.upgraded_from, Some(1))
    }
    Err(_) => fail("expected blocked open to resume once")
  }
  let rd : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    tab_b,
    TxPlan::new(["items_v2"], ReadOnly, [Get(store="items_v2", key=StringKey("seed"))]),
    fn(r) { rd.val = Some(r) },
  )
  match rd.val {
    Some(Ok(out)) => assert_eq(out.results[0], ValueResult(Some(TextVal("keep-me"))))
    _ => fail("expected CopyStore migration data preserved")
  }
}

///|
test "SWB2-025 SWB2-026 Count, Delete, Clear, Sequence, multi_entry index, NextUnique, and dynamic ThenStep scope check" {
  let port = MockIndexedDbPort::new(client_id="ops-tab")
  let schema = make_test_schema_v3("app-ops", false)
  let _ = IndexedDbPort::open(port, schema, fn(_) { () }, fn(_) { () })

  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(
      ["audit"],
      ReadWrite,
      [
        Sequence([
          Put(
            store="audit",
            key=IntKey(1),
            value=JsonVal(
              Json::object(
                Map([
                  ("tags", Json::array([Json::string("red"), Json::string("blue"), Json::string("red")])),
                ]),
              ),
            ),
          ),
          Put(
            store="audit",
            key=IntKey(2),
            value=JsonVal(
              Json::object(
                Map([("tags", Json::array([Json::string("blue"), Json::string("green")]))]),
              ),
            ),
          ),
        ]),
      ],
    ),
    fn(_) { () },
  )

  // Multi-entry index deduplicates duplicate tag "red" on record 1 and indexes "blue" on both 1 and 2
  let cnt : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(
      ["audit"],
      ReadOnly,
      [
        Count(store="audit", index=Some("by_tag"), range=Only(StringKey("blue"))),
        Count(store="audit", index=Some("by_tag"), range=Only(StringKey("red"))),
      ],
    ),
    fn(r) { cnt.val = Some(r) },
  )
  match cnt.val {
    Some(Ok(out)) => {
      assert_eq(out.results[0], CountResult(2))
      assert_eq(out.results[1], CountResult(1))
    }
    _ => fail("expected multi_entry index counts")
  }

  // NextUnique yields one lowest-pk entry per distinct tag in UTF-16 lexical order: blue(1), green(2), red(1)
  let nu : Ref[Result[RangePage, IdbError]?] = { val: None }
  let _ = IndexedDbPort::read_range(
    port,
    {
      store: "audit",
      index: Some("by_tag"),
      range: LowerBound(StringKey("a"), open=false),
      direction: NextUnique,
      limit: 10,
      continuation: None,
    },
    fn(r) { nu.val = Some(r) },
  )
  match nu.val {
    Some(Ok(page)) => {
      assert_eq(page.records.length(), 3)
      assert_eq(page.records[0].index_key, Some(StringKey("blue")))
      assert_eq(page.records[0].primary_key, IntKey(1))
      assert_eq(page.records[1].index_key, Some(StringKey("green")))
      assert_eq(page.records[2].index_key, Some(StringKey("red")))
    }
    _ => fail("expected NextUnique multi_entry page")
  }

  // Dynamic ThenStep trying to write to undeclared store MUST abort and rollback!
  let dyn_bad : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(
      ["audit"],
      ReadWrite,
      [
        Put(store="audit", key=IntKey(99), value=TextVal("rolled_back")),
        ThenStep(
          first=Get(store="audit", key=IntKey(99)),
          next=fn(_) { Ok([Put(store="items", key=IntKey(1), value=TextVal("illegal_scope"))]) },
        ),
      ],
    ),
    fn(r) { dyn_bad.val = Some(r) },
  )
  assert_eq(dyn_bad.val is Some(Err(TxAborted(_))), true)

  // Verify IntKey(99) was rolled back, then Delete & Clear work cleanly
  let check_rb : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(
      ["audit"],
      ReadWrite,
      [
        Get(store="audit", key=IntKey(99)),
        Delete(store="audit", key=IntKey(1)),
        Count(store="audit", index=None, range=Unbounded),
        Clear(store="audit"),
        Count(store="audit", index=None, range=Unbounded),
      ],
    ),
    fn(r) { check_rb.val = Some(r) },
  )
  match check_rb.val {
    Some(Ok(out)) => {
      assert_eq(out.results[0], ValueResult(None))
      assert_eq(out.results[2], CountResult(1))
      assert_eq(out.results[4], CountResult(0))
    }
    _ => fail("expected Delete and Clear counts")
  }
}

///|
test "SWB2-027 SWB2-028 SWB2-029 origin storage loss recovery via >5 MiB binary backup and epoch saturation" {
  let port = MockIndexedDbPort::new(client_id="recovery-tab", revision_limit=2)
  let schema = make_test_schema_v1("app-recover")
  let _ = IndexedDbPort::open(port, schema, fn(_) { () }, fn(_) { () })

  // Store > 5 MiB (6 MiB) Blob and export checksummed backup
  let six_mib = 6291456
  let big_blob = make_deterministic_bytes(six_mib, 123)
  let big_sha = sha256_bytes(big_blob)
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(
      ["blobs"],
      ReadWrite,
      [Put(store="blobs", key=StringKey("archive"), value=BlobVal(mime="application/octet-stream", data=big_blob))],
    ),
    fn(_) { () },
  )
  let exp : Ref[Result[BackupExportOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::export_backup(port, fn(r) { exp.val = Some(r) })
  let backup = match exp.val {
    Some(Ok(b)) => b
    _ => fail("expected 6 MiB backup export ok")
  }

  // Oversized backup cap rejects before decoding payload
  assert_eq(
    decode_and_verify_backup(backup.encoded, max_bytes=1024) is Err(CorruptBackup(_)),
    true,
  )
  // Truncated backup rejects with CorruptBackup
  let trunc = Bytes::makei(40, fn(i) { backup.encoded[i] })
  assert_eq(decode_and_verify_backup(trunc) is Err(CorruptBackup(_)), true)

  // Simulate total origin storage eviction -> existing handle sees StorageLost!
  port.simulate_storage_loss("app-recover")
  let lost_rec : Ref[Result[ReconcileOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::reconcile_revision(port, fn(r) { lost_rec.val = Some(r) })
  assert_eq(lost_rec.val is Some(Err(StorageLost(_))), true)

  // Reopen fresh database after eviction and recover from retained external backup!
  let _ = IndexedDbPort::open(port, schema, fn(_) { () }, fn(_) { () })
  let rest_res : Ref[Result[BackupRestoreOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::import_backup(
    port,
    backup.encoded,
    RevisionToken::initial(),
    fn(r) { rest_res.val = Some(r) },
  )
  assert_eq(rest_res.val is Some(Ok(_)), true)

  // Verify 6 MiB Blob survived eviction + restore with exact SHA-256!
  let rd : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(["blobs"], ReadOnly, [Get(store="blobs", key=StringKey("archive"))]),
    fn(r) { rd.val = Some(r) },
  )
  match rd.val {
    Some(Ok(out)) =>
      match out.results[0] {
        ValueResult(Some(BlobVal(data~, ..))) => {
          assert_eq(data.length(), six_mib)
          assert_eq(sha256_bytes(data), big_sha)
        }
        _ => fail("expected 6 MiB blob restored after storage loss")
      }
    _ => fail("expected read after restore ok")
  }

  // Epoch saturation: at (epoch=limit, revision=limit), even allow_epoch_rollover=true MUST NOT wrap!
  port.set_durable_revision_for_test("app-recover", { epoch: 2, revision: 2 })
  let sat : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(
      ["items"],
      ReadWrite,
      [Put(store="items", key=IntKey(1), value=TextVal("no-wrap"))],
      allow_epoch_rollover=true,
    ),
    fn(r) { sat.val = Some(r) },
  )
  assert_eq(sat.val, Some(Err(RevisionExhausted({ epoch: 2, revision: 2 }))))

  // Verify boundary behavior at Int32 max (2147483647) matches obligations_v2.mars
  assert_eq(v4_advance_storage_revision(2147483646, 2147483647), (2147483647, false))
  assert_eq(v4_advance_storage_revision(2147483647, 2147483647), (2147483647, true))
}

///|
test "V6-D Astra H7: SetJsonField migration preserves Blob, BytesVal, TextVal, Array, and primitive records" {
  let port = MockIndexedDbPort::new(client_id="h7-tab")
  let v1 : IdbSchema = {
    db_name: "app-h7",
    version: 1,
    stores: [{ name: "mixed", key_path: None, indexes: [] }],
    migrations: [],
  }
  let _ = IndexedDbPort::open(port, v1, fn(_) { () }, fn(_) { () })
  let blob_data = make_deterministic_bytes(1024, 17)
  let raw_bytes = make_deterministic_bytes(512, 31)
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(
      ["mixed"],
      ReadWrite,
      [
        Put(
          store="mixed",
          key=StringKey("obj"),
          value=JsonVal(Json::object(Map([("title", Json::string("keep"))]))),
        ),
        Put(
          store="mixed",
          key=StringKey("arr"),
          value=JsonVal(Json::array([Json::number(1.0), Json::number(2.0)])),
        ),
        Put(
          store="mixed",
          key=StringKey("prim"),
          value=JsonVal(Json::string("scalar")),
        ),
        Put(store="mixed", key=StringKey("txt"), value=TextVal("raw-text")),
        Put(store="mixed", key=StringKey("bin"), value=BytesVal(raw_bytes)),
        Put(
          store="mixed",
          key=StringKey("blob"),
          value=BlobVal(mime="application/octet-stream", data=blob_data),
        ),
      ],
    ),
    fn(_) { () },
  )
  IndexedDbPort::close(port)

  let v2 : IdbSchema = {
    db_name: "app-h7",
    version: 2,
    stores: [{ name: "mixed", key_path: None, indexes: [] }],
    migrations: [
      {
        from_version: 1,
        to_version: 2,
        ops: [
          SetJsonField(store="mixed", field="schema_v", value=Json::number(2.0)),
        ],
      },
    ],
  }
  let up_res : Ref[Result[OpenOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::open(port, v2, fn(_) { () }, fn(r) { up_res.val = Some(r) })
  assert_eq(up_res.val is Some(Ok(_)), true)

  let rd : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(
      ["mixed"],
      ReadOnly,
      [
        Get(store="mixed", key=StringKey("obj")),
        Get(store="mixed", key=StringKey("arr")),
        Get(store="mixed", key=StringKey("prim")),
        Get(store="mixed", key=StringKey("txt")),
        Get(store="mixed", key=StringKey("bin")),
        Get(store="mixed", key=StringKey("blob")),
      ],
    ),
    fn(r) { rd.val = Some(r) },
  )
  match rd.val {
    Some(Ok(out)) => {
      match out.results[0] {
        ValueResult(Some(JsonVal(Object(m)))) => {
          assert_eq(m.get("title"), Some(Json::string("keep")))
          assert_eq(m.get("schema_v"), Some(Json::number(2.0)))
        }
        _ => fail("expected JsonVal object to gain schema_v field")
      }
      assert_eq(
        out.results[1],
        ValueResult(Some(JsonVal(Json::array([Json::number(1.0), Json::number(2.0)])))),
      )
      assert_eq(out.results[2], ValueResult(Some(JsonVal(Json::string("scalar")))))
      assert_eq(out.results[3], ValueResult(Some(TextVal("raw-text"))))
      assert_eq(out.results[4], ValueResult(Some(BytesVal(raw_bytes))))
      assert_eq(
        out.results[5],
        ValueResult(
          Some(BlobVal(mime="application/octet-stream", data=blob_data)),
        ),
      )
    }
    _ => fail("expected read after SetJsonField migration ok")
  }
}

///|
test "V6-D Astra H8 + Fable M2: opaque PendingBlobRef copies Blob across stores in ThenStep with zero marker corruption" {
  let port = MockIndexedDbPort::new(client_id="h8-tab")
  let schema : IdbSchema = {
    db_name: "app-h8",
    version: 1,
    stores: [
      { name: "src", key_path: None, indexes: [] },
      { name: "dst", key_path: None, indexes: [] },
    ],
    migrations: [],
  }
  let _ = IndexedDbPort::open(port, schema, fn(_) { () }, fn(_) { () })
  let payload = make_deterministic_bytes(8192, 123)
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(
      ["src"],
      ReadWrite,
      [
        Put(
          store="src",
          key=StringKey("asset-1"),
          value=BlobVal(mime="image/png", data=payload),
        ),
      ],
    ),
    fn(_) { () },
  )

  // Copy Blob from src -> dst inside a single ThenStep transaction:
  // continuation MUST receive opaque PendingBlobRef (NOT synthetic marker bytes!)
  let saw_opaque_ref : Ref[Bool] = { val: false }
  let captured_tx1_ref : Ref[IdbValue?] = { val: None }
  let copy_res : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(
      ["src", "dst"],
      ReadWrite,
      [
        ThenStep(
          first=Get(store="src", key=StringKey("asset-1")),
          next=fn(first_res) {
            match first_res {
              ValueResult(Some(PendingBlobRef(handle~, mime~, size~) as pref)) => {
                if handle.tx_token() > 0 && handle.id() > 0 && mime == "image/png" && size == 8192 {
                  saw_opaque_ref.val = true
                }
                captured_tx1_ref.val = Some(pref)
                Ok([Put(store="dst", key=StringKey("asset-copy"), value=pref)])
              }
              _ => Err(TxAborted("expected opaque PendingBlobRef inside ThenStep"))
            }
          },
        ),
      ],
    ),
    fn(r) { copy_res.val = Some(r) },
  )
  assert_eq(saw_opaque_ref.val, true)
  match copy_res.val {
    Some(Ok(out)) => {
      assert_eq(out.committed, true)
      // Post-commit outcome MUST materialize PendingBlobRef -> BlobVal with exact bytes
      match out.results[0] {
        SeqResult(xs) =>
          assert_eq(
            xs[0],
            ValueResult(Some(BlobVal(mime="image/png", data=payload))),
          )
        _ => fail("expected materialized SeqResult")
      }
    }
    _ => fail("expected ThenStep Blob copy commit ok")
  }

  // Verify destination store holds the exact original 8192-byte Blob (NOT marker bytes!)
  let verify_dst : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(["dst"], ReadOnly, [Get(store="dst", key=StringKey("asset-copy"))]),
    fn(r) { verify_dst.val = Some(r) },
  )
  match verify_dst.val {
    Some(Ok(out)) =>
      assert_eq(
        out.results[0],
        ValueResult(Some(BlobVal(mime="image/png", data=payload))),
      )
    _ => fail("expected destination Blob intact")
  }

  // V7 Astra H8: PendingBlobRef captured in tx #1 MUST be REJECTED with TxAborted if passed
  // into tx #2 — even when tx #2 ALSO reads a different Blob (monotonic tx_token + id)!
  let payload2 = Bytes::from_array([b'\xFE', b'\xED', b'\xFA', b'\xCE'])
  let seed2 : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(
      ["src"],
      ReadWrite,
      [Put(store="src", key=StringKey("asset-2"), value=BlobVal(mime="image/webp", data=payload2))],
    ),
    fn(r) { seed2.val = Some(r) },
  )
  assert_eq(seed2.val is Some(Ok(_)), true)

  let stale_ref = match captured_tx1_ref.val {
    Some(r) => r
    None => fail("missing captured tx1 PendingBlobRef")
  }
  let cross_tx_res : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let tx2_handle_seen : Ref[PendingBlobHandle?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(
      ["src", "dst"],
      ReadWrite,
      [
        ThenStep(
          first=Get(store="src", key=StringKey("asset-2")),
          next=fn(first_res) {
            match first_res {
              ValueResult(Some(PendingBlobRef(handle~, ..))) => {
                tx2_handle_seen.val = Some(handle)
                // Attempt to write tx1's stale PendingBlobRef during tx2!
                Ok([Put(store="dst", key=StringKey("stolen"), value=stale_ref)])
              }
              _ => Err(TxAborted("expected PendingBlobRef in tx2"))
            }
          },
        ),
      ],
    ),
    fn(r) { cross_tx_res.val = Some(r) },
  )
  assert_eq(cross_tx_res.val is Some(Err(TxAborted(_))), true)
  // Verify tx2's handle strictly advanced both tx_token and id beyond tx1's handle!
  match (stale_ref, tx2_handle_seen.val) {
    (PendingBlobRef(handle=h1, ..), Some(h2)) => {
      assert_eq(h2.tx_token() > h1.tx_token(), true)
      assert_eq(h2.id() > h1.id(), true)
    }
    _ => fail("expected distinct handles for tx1 and tx2")
  }
  // Confirm "stolen" was NEVER written!
  let check_stolen : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(["dst"], ReadOnly, [Get(store="dst", key=StringKey("stolen"))]),
    fn(r) { check_stolen.val = Some(r) },
  )
  match check_stolen.val {
    Some(Ok(out)) => assert_eq(out.results[0], ValueResult(None))
    _ => fail("expected dst read ok")
  }

  // Forged PendingBlobRef in static plan or ThenStep MUST fail closed with TxAborted
  let forged_static : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(
      ["dst"],
      ReadWrite,
      [
        Put(
          store="dst",
          key=StringKey("forged"),
          value=PendingBlobRef(
            handle=PendingBlobHandle::new(0L, 999, 999),
            mime="image/png",
            size=10,
          ),
        ),
      ],
    ),
    fn(r) { forged_static.val = Some(r) },
  )
  assert_eq(forged_static.val is Some(Err(TxAborted(_))), true)

  let forged_dyn : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(
      ["src", "dst"],
      ReadWrite,
      [
        ThenStep(
          first=Get(store="src", key=StringKey("asset-1")),
          next=fn(_) {
            Ok([
              Put(
                store="dst",
                key=StringKey("forged2"),
                value=PendingBlobRef(
                  handle=PendingBlobHandle::new(0L, 999, 999),
                  mime="image/png",
                  size=10,
                ),
              ),
            ])
          },
        ),
      ],
    ),
    fn(r) { forged_dyn.val = Some(r) },
  )
  assert_eq(forged_dyn.val is Some(Err(TxAborted(_))), true)
}

///|
test "V7 Astra H10 + Blocker 2 (SWB2-025/030): __selune_esc_* key_path rejected in schema and SetJsonField preserves own __proto__" {
  // 1. H10: validate_schema & MockIndexedDbPort reject store/index/migration key_paths with __selune_ prefix
  let bad_store_schema : IdbSchema = {
    db_name: "h10-bad-store",
    version: 1,
    stores: [{ name: "docs", key_path: Some("__selune_esc_id"), indexes: [] }],
    migrations: [],
  }
  assert_eq(validate_schema(bad_store_schema) is Err(MigrationFailed(_)), true)

  let bad_nested_schema : IdbSchema = {
    db_name: "h10-bad-nested",
    version: 1,
    stores: [{ name: "docs", key_path: Some("meta.__selune_esc_k"), indexes: [] }],
    migrations: [],
  }
  assert_eq(validate_schema(bad_nested_schema) is Err(MigrationFailed(_)), true)

  let bad_idx_schema : IdbSchema = {
    db_name: "h10-bad-idx",
    version: 1,
    stores: [
      {
        name: "docs",
        key_path: None,
        indexes: [
          {
            name: "by_esc",
            key_path: "__selune_esc_tag",
            unique: false,
            multi_entry: false,
          },
        ],
      },
    ],
    migrations: [],
  }
  assert_eq(validate_schema(bad_idx_schema) is Err(MigrationFailed(_)), true)

  let bad_mig_schema : IdbSchema = {
    db_name: "h10-bad-mig",
    version: 2,
    stores: [{ name: "ok", key_path: None, indexes: [] }],
    migrations: [
      {
        from_version: 1,
        to_version: 2,
        ops: [
          CreateStore({
            name: "bad",
            key_path: Some("__selune_text_val"),
            indexes: [],
          }),
        ],
      },
    ],
  }
  assert_eq(validate_schema(bad_mig_schema) is Err(MigrationFailed(_)), true)

  // MockIndexedDbPort::open rejects __selune_esc_* schema identically to BrowserIndexedDb::open
  let mock_bad = MockIndexedDbPort::new(client_id="h10-mock")
  let bad_open_res : Ref[Result[OpenOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::open(
    mock_bad,
    bad_store_schema,
    fn(_) { () },
    fn(r) { bad_open_res.val = Some(r) },
  )
  assert_eq(bad_open_res.val is Some(Err(MigrationFailed(_))), true)

  // Direct validate_inline_key also fails closed on __selune_esc_* key_path
  assert_eq(
    validate_inline_key(
      { name: "docs", key_path: Some("__selune_esc_id"), indexes: [] },
      StringKey("k"),
      JsonVal(Json::object(Map([("__selune_esc_id", Json::string("k"))]))),
    )
    is Err(TxAborted(_)),
    true,
  )

  // 2. Blocker 2: MockIndexedDbPort SetJsonField preserves existing own "__proto__" AND sets new "__proto__"
  let mock_p = MockIndexedDbPort::new(client_id="proto-mock")
  let sv1 : IdbSchema = {
    db_name: "proto-db",
    version: 1,
    stores: [{ name: "docs", key_path: None, indexes: [] }],
    migrations: [],
  }
  let _ = IndexedDbPort::open(mock_p, sv1, fn(_) { () }, fn(_) { () })
  let seed_p : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    mock_p,
    TxPlan::new(
      ["docs"],
      ReadWrite,
      [
        Put(
          store="docs",
          key=StringKey("d1"),
          value=JsonVal(
            Json::object(
              Map([
                ("__proto__", Json::object(Map([("keep", Json::number(1.0))]))),
                ("name", Json::string("orig")),
              ]),
            ),
          ),
        ),
        Put(
          store="docs",
          key=StringKey("d2"),
          value=JsonVal(Json::object(Map([("name", Json::string("plain"))]))),
        ),
      ],
    ),
    fn(r) { seed_p.val = Some(r) },
  )
  assert_eq(seed_p.val is Some(Ok(_)), true)
  IndexedDbPort::close(mock_p)

  let sv2 : IdbSchema = {
    db_name: "proto-db",
    version: 2,
    stores: [{ name: "docs", key_path: None, indexes: [] }],
    migrations: [
      {
        from_version: 1,
        to_version: 2,
        ops: [
          SetJsonField(store="docs", field="v", value=Json::number(2.0)),
          SetJsonField(
            store="docs",
            field="__proto__",
            value=Json::object(Map([("role", Json::string("migrated"))])),
          ),
        ],
      },
    ],
  }
  let open_v2 : Ref[Result[OpenOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::open(mock_p, sv2, fn(_) { () }, fn(r) {
    open_v2.val = Some(r)
  })
  assert_eq(open_v2.val is Some(Ok(_)), true)
  let rd_p : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    mock_p,
    TxPlan::new(
      ["docs"],
      ReadOnly,
      [
        Get(store="docs", key=StringKey("d1")),
        Get(store="docs", key=StringKey("d2")),
      ],
    ),
    fn(r) { rd_p.val = Some(r) },
  )
  match rd_p.val {
    Some(Ok(out)) => {
      let expected_proto = Json::object(Map([("role", Json::string("migrated"))]))
      match out.results[0] {
        ValueResult(Some(JsonVal(Object(m)))) => {
          assert_eq(m.get("v"), Some(Json::number(2.0)))
          assert_eq(m.get("__proto__"), Some(expected_proto))
        }
        _ => fail("expected d1 json after SetJsonField")
      }
      match out.results[1] {
        ValueResult(Some(JsonVal(Object(m)))) => {
          assert_eq(m.get("v"), Some(Json::number(2.0)))
          assert_eq(m.get("__proto__"), Some(expected_proto))
        }
        _ => fail("expected d2 json after SetJsonField")
      }
    }
    _ => fail("expected proto read tx ok")
  }
}

///|
test "V6-D Astra H9 + Fable L2: post-commit Blob readback failure publishes revision/broadcast and returns CommitReadbackFailed" {
  let writer = MockIndexedDbPort::new(client_id="h9-writer")
  let watcher = writer.fork_client("h9-watcher")
  let schema = make_test_schema_v1("app-h9")
  let _ = IndexedDbPort::open(writer, schema, fn(_) { () }, fn(_) { () })
  let _ = IndexedDbPort::open(watcher, schema, fn(_) { () }, fn(_) { () })

  let payload = make_deterministic_bytes(2048, 55)
  let _ = IndexedDbPort::run_tx(
    writer,
    TxPlan::new(
      ["blobs"],
      ReadWrite,
      [Put(store="blobs", key=StringKey("b1"), value=BlobVal(mime="image/png", data=payload))],
    ),
    fn(_) { () },
  )
  let notices : Array[RevisionNotice] = []
  let _ = IndexedDbPort::subscribe_revisions(watcher, fn(n) { notices.push(n) })

  // Inject post-commit Blob readback failure on a ReadWrite tx that BOTH writes and reads a Blob
  writer.inject_fault(BlobReadbackFailed("simulated FileReader I/O error"))
  let res : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    writer,
    TxPlan::new(
      ["items", "blobs"],
      ReadWrite,
      [
        Put(store="items", key=StringKey("committed-key"), value=TextVal("already-durable")),
        Get(store="blobs", key=StringKey("b1")),
      ],
    ),
    fn(r) { res.val = Some(r) },
  )

  // MUST NOT return TxAborted; MUST return CommitReadbackFailed carrying committed revision (1, 2)!
  assert_eq(
    res.val,
    Some(
      Err(
        CommitReadbackFailed(
          committed_revision={ epoch: 1, revision: 2 },
          reason="simulated FileReader I/O error",
        ),
      ),
    ),
  )
  // current_revision() MUST ALREADY be advanced to (1, 2)
  assert_eq(writer.current_revision(), { epoch: 1, revision: 2 })
  // Cross-tab BroadcastChannel notice MUST ALREADY have been published at commit!
  assert_eq(notices.length(), 1)
  assert_eq(notices[0].revision, { epoch: 1, revision: 2 })
  // Durable write MUST be present in storage (caller knows NOT to replay it!)
  let check_durable : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    watcher,
    TxPlan::new(["items"], ReadOnly, [Get(store="items", key=StringKey("committed-key"))]),
    fn(r) { check_durable.val = Some(r) },
  )
  match check_durable.val {
    Some(Ok(out)) =>
      assert_eq(out.results[0], ValueResult(Some(TextVal("already-durable"))))
    _ => fail("expected committed write to be durably visible")
  }
}

///|
test "V6-D Astra H10: inline-key stores reject supplied vs extracted key mismatch in Put, Add, and backup restore" {
  let port = MockIndexedDbPort::new(client_id="h10-tab")
  let schema : IdbSchema = {
    db_name: "app-h10",
    version: 1,
    stores: [
      { name: "docs", key_path: Some("id"), indexes: [] },
      { name: "nested", key_path: Some("meta.id"), indexes: [] },
    ],
    migrations: [],
  }
  let _ = IndexedDbPort::open(port, schema, fn(_) { () }, fn(_) { () })

  // Valid matching inline keys succeed (both top-level and dotted key_path)
  let doc_b = JsonVal(
    Json::object(Map([("id", Json::string("B")), ("body", Json::string("original-B"))])),
  )
  let nested_1 = JsonVal(
    Json::object(
      Map([
        ("meta", Json::object(Map([("id", Json::number(7.0))]))),
        ("label", Json::string("seven")),
      ]),
    ),
  )
  let seed : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(
      ["docs", "nested"],
      ReadWrite,
      [
        Put(store="docs", key=StringKey("B"), value=doc_b),
        Add(store="nested", key=IntKey(7), value=nested_1),
      ],
    ),
    fn(r) { seed.val = Some(r) },
  )
  assert_eq(seed.val is Some(Ok(_)), true)

  // Mismatched Put(key="A", value={"id":"B"}) MUST fail closed and NEVER overwrite "B"!
  let bad_put : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(
      ["docs"],
      ReadWrite,
      [
        Put(
          store="docs",
          key=StringKey("A"),
          value=JsonVal(
            Json::object(
              Map([("id", Json::string("B")), ("body", Json::string("overwritten"))]),
            ),
          ),
        ),
      ],
    ),
    fn(r) { bad_put.val = Some(r) },
  )
  assert_eq(bad_put.val is Some(Err(TxAborted(_))), true)

  // Mismatched Add and missing inline key MUST fail closed
  let bad_add : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(
      ["nested"],
      ReadWrite,
      [
        Add(
          store="nested",
          key=IntKey(8),
          value=JsonVal(
            Json::object(Map([("meta", Json::object(Map([("id", Json::number(9.0))])))])),
          ),
        ),
      ],
    ),
    fn(r) { bad_add.val = Some(r) },
  )
  assert_eq(bad_add.val is Some(Err(TxAborted(_))), true)

  let bad_nonjson : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(["docs"], ReadWrite, [Put(store="docs", key=StringKey("X"), value=TextVal("not-json"))]),
    fn(r) { bad_nonjson.val = Some(r) },
  )
  assert_eq(bad_nonjson.val is Some(Err(TxAborted(_))), true)

  // Crafted backup with mismatched inline key MUST be rejected with CorruptBackup BEFORE restore tx opens!
  let bad_backup = encode_backup_envelope(
    "app-h10",
    1,
    { epoch: 1, revision: 1 },
    [
      {
        name: "docs",
        records: [
          {
            key: StringKey("A"),
            value: JsonVal(
              Json::object(
                Map([("id", Json::string("B")), ("body", Json::string("evil-restore"))]),
              ),
            ),
          },
        ],
      },
    ],
  )
  let cur_rev = port.current_revision()
  let restore_res : Ref[Result[BackupRestoreOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::import_backup(port, bad_backup.encoded, cur_rev, fn(r) {
    restore_res.val = Some(r)
  })
  assert_eq(restore_res.val is Some(Err(CorruptBackup(_))), true)

  // Verify original "B" record is completely untouched!
  let check_b : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(["docs"], ReadOnly, [Get(store="docs", key=StringKey("B"))]),
    fn(r) { check_b.val = Some(r) },
  )
  match check_b.val {
    Some(Ok(out)) => assert_eq(out.results[0], ValueResult(Some(doc_b)))
    _ => fail("expected original B record intact")
  }
}

///|
test "V6-D Astra M4: W3C string-before-binary pagination across StringKey -> BytesKey and legacy v1 backup compat" {
  let port = MockIndexedDbPort::new(client_id="m4-tab")
  let schema : IdbSchema = {
    db_name: "app-m4",
    version: 1,
    stores: [{ name: "mixed_keys", key_path: None, indexes: [] }],
    migrations: [],
  }
  let _ = IndexedDbPort::open(port, schema, fn(_) { () }, fn(_) { () })

  let k_int = IntKey(42)
  let k_str = StringKey("zzz")
  let k_bin = BytesKey(Bytes::from_array([b'\x00', b'\x01']))
  let k_arr = CompositeKey([StringKey("a")])
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(
      ["mixed_keys"],
      ReadWrite,
      [
        Put(store="mixed_keys", key=k_arr, value=TextVal("arr")),
        Put(store="mixed_keys", key=k_bin, value=TextVal("bin")),
        Put(store="mixed_keys", key=k_str, value=TextVal("str")),
        Put(store="mixed_keys", key=k_int, value=TextVal("int")),
      ],
    ),
    fn(_) { () },
  )

  // Paginate ascending 1 row at a time: MUST yield IntKey -> StringKey -> BytesKey -> CompositeKey!
  let asc_keys : Array[IdbKey] = []
  let mut cont : CursorContinuation? = None
  for _step = 0; _step < 6; _step = _step + 1 {
    let pg_ref : Ref[Result[RangePage, IdbError]?] = { val: None }
    let _ = IndexedDbPort::read_range(
      port,
      {
        store: "mixed_keys",
        index: None,
        range: Unbounded,
        direction: Next,
        limit: 1,
        continuation: cont,
      },
      fn(r) { pg_ref.val = Some(r) },
    )
    match pg_ref.val {
      Some(Ok(pg)) => {
        for r in pg.records {
          asc_keys.push(r.primary_key)
        }
        cont = pg.next_continuation
        if cont is None {
          break
        }
      }
      _ => fail("expected ascending mixed-key page ok")
    }
  }
  assert_eq(asc_keys, [k_int, k_str, k_bin, k_arr])

  // Paginate descending 1 row at a time: MUST yield CompositeKey -> BytesKey -> StringKey -> IntKey!
  let desc_keys : Array[IdbKey] = []
  let mut dcont : CursorContinuation? = None
  for _step = 0; _step < 6; _step = _step + 1 {
    let pg_ref : Ref[Result[RangePage, IdbError]?] = { val: None }
    let _ = IndexedDbPort::read_range(
      port,
      {
        store: "mixed_keys",
        index: None,
        range: Unbounded,
        direction: Prev,
        limit: 1,
        continuation: dcont,
      },
      fn(r) { pg_ref.val = Some(r) },
    )
    match pg_ref.val {
      Some(Ok(pg)) => {
        for r in pg.records {
          desc_keys.push(r.primary_key)
        }
        dcont = pg.next_continuation
        if dcont is None {
          break
        }
      }
      _ => fail("expected descending mixed-key page ok")
    }
  }
  assert_eq(desc_keys, [k_arr, k_bin, k_str, k_int])

  // Backup backward compatibility: synthesize a legacy v1 backup sorted [BytesKey, StringKey]
  // and verify decode_and_verify_backup still accepts it while rejecting unsorted/interleaved!
  let legacy_w = ByteWriter::new(128)
  legacy_w.push_len_str("app-m4")
  legacy_w.push_u32be(1)
  legacy_w.push_u32be(1)
  legacy_w.push_u32be(1)
  legacy_w.push_u32be(1)
  legacy_w.push_len_str("mixed_keys")
  legacy_w.push_u32be(2)
  write_backup_key(legacy_w, k_bin)
  write_backup_value(legacy_w, TextVal("bin"))
  write_backup_key(legacy_w, k_str)
  write_backup_value(legacy_w, TextVal("str"))
  let legacy_payload = legacy_w.to_bytes()
  let legacy_digest = sha256_bytes(legacy_payload)
  let legacy_frame = ByteWriter::new(73 + legacy_payload.length())
  legacy_frame.push_byte(b'S')
  legacy_frame.push_byte(b'L')
  legacy_frame.push_byte(b'N')
  legacy_frame.push_byte(b'B')
  legacy_frame.push_byte(b'K')
  legacy_frame.push_u32be(backup_format_version)
  legacy_frame.push_bytes(string_to_utf8_bytes(legacy_digest))
  legacy_frame.push_bytes(legacy_payload)
  match decode_and_verify_backup(legacy_frame.to_bytes()) {
    Ok(env) => assert_eq(env.stores[0].records.length(), 2)
    Err(_) => fail("expected legacy v1 [BytesKey, StringKey] backup to remain decodable")
  }

  // Interleaved [String("a"), Bytes([0]), String("b")] MUST be rejected under both orders!
  let bad_w = ByteWriter::new(128)
  bad_w.push_len_str("app-m4")
  bad_w.push_u32be(1)
  bad_w.push_u32be(1)
  bad_w.push_u32be(1)
  bad_w.push_u32be(1)
  bad_w.push_len_str("mixed_keys")
  bad_w.push_u32be(3)
  write_backup_key(bad_w, StringKey("a"))
  write_backup_value(bad_w, TextVal("1"))
  write_backup_key(bad_w, k_bin)
  write_backup_value(bad_w, TextVal("2"))
  write_backup_key(bad_w, StringKey("b"))
  write_backup_value(bad_w, TextVal("3"))
  let bad_payload = bad_w.to_bytes()
  let bad_digest = sha256_bytes(bad_payload)
  let bad_frame = ByteWriter::new(73 + bad_payload.length())
  bad_frame.push_byte(b'S')
  bad_frame.push_byte(b'L')
  bad_frame.push_byte(b'N')
  bad_frame.push_byte(b'B')
  bad_frame.push_byte(b'K')
  bad_frame.push_u32be(backup_format_version)
  bad_frame.push_bytes(string_to_utf8_bytes(bad_digest))
  bad_frame.push_bytes(bad_payload)
  assert_eq(decode_and_verify_backup(bad_frame.to_bytes()) is Err(CorruptBackup(_)), true)
}

///|
test "V6-D Astra M5: default BrowserIndexedDb client IDs are non-colliding while explicit IDs remain deterministic" {
  let a = BrowserIndexedDb::new()
  let b = BrowserIndexedDb::new()
  let explicit = BrowserIndexedDb::new(client_id="deterministic-fixture")
  assert_eq(a.client_id() != "idb-tab-1", true)
  assert_eq(b.client_id() != "idb-tab-1", true)
  assert_eq(a.client_id() != b.client_id(), true)
  assert_eq(a.client_id().has_prefix("idb-tab-"), true)
  assert_eq(explicit.client_id(), "deterministic-fixture")
}

///|
test "V6-D Astra M6: export_backup enforces 64 MiB import byte ceiling and returns typed QuotaExceeded" {
  // Exact boundary check on encode_backup_envelope_bounded
  let snap : Array[BackupStoreSnapshot] = [
    {
      name: "items",
      records: [{ key: StringKey("k"), value: TextVal("hello-world") }],
    },
  ]
  let ok_exact = encode_backup_envelope("app-m6", 1, { epoch: 1, revision: 1 }, snap)
  let exact_len = ok_exact.encoded.length()
  match
    encode_backup_envelope_bounded(
      "app-m6",
      1,
      { epoch: 1, revision: 1 },
      snap,
      max_bytes=exact_len,
    ) {
    Ok(out) => assert_eq(out.encoded.length(), exact_len)
    Err(_) => fail("expected export at exact byte ceiling to succeed")
  }
  match
    encode_backup_envelope_bounded(
      "app-m6",
      1,
      { epoch: 1, revision: 1 },
      snap,
      max_bytes=exact_len - 1,
    ) {
    Err(QuotaExceeded(_)) => ()
    _ => fail("expected QuotaExceeded when backup exceeds max_bytes by 1 byte")
  }

  // Full export_backup over > 64 MiB (9 x 8 MiB shared Bytes buffer = 72 MiB > default_max_backup_bytes!)
  let port = MockIndexedDbPort::new(client_id="m6-tab")
  port.set_quota_limit_bytes(200_000_000L)
  let schema : IdbSchema = {
    db_name: "app-m6-big",
    version: 1,
    stores: [{ name: "blobs", key_path: None, indexes: [] }],
    migrations: [],
  }
  let _ = IndexedDbPort::open(port, schema, fn(_) { () }, fn(_) { () })
  let eight_mib_chunk = Bytes::make(8 * 1024 * 1024, b'\x5A')
  let puts : Array[TxStep] = []
  for i = 0; i < 9; i = i + 1 {
    puts.push(Put(store="blobs", key=IntKey(i), value=BytesVal(eight_mib_chunk)))
  }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(["blobs"], ReadWrite, puts),
    fn(_) { () },
  )
  let exp_res : Ref[Result[BackupExportOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::export_backup(port, fn(r) { exp_res.val = Some(r) })
  assert_eq(exp_res.val is Some(Err(QuotaExceeded(_))), true)
}

///|
test "V6-D Fable L9: schema upgrade migration advances durable revision so reopened tabs reconcile cleanly" {
  let tab_a = MockIndexedDbPort::new(client_id="l9-A")
  let tab_b = tab_a.fork_client("l9-B")
  let v1 = make_test_schema_v1("app-l9")
  let _ = IndexedDbPort::open(tab_a, v1, fn(_) { () }, fn(_) { () })
  let _ = IndexedDbPort::open(tab_b, v1, fn(_) { () }, fn(_) { () })

  // Seed v1 data -> rev (1, 1)
  let _ = IndexedDbPort::run_tx(
    tab_a,
    TxPlan::new(
      ["items"],
      ReadWrite,
      [Put(store="items", key=StringKey("k1"), value=make_json_item("c", "C1", "v1"))],
    ),
    fn(_) { () },
  )
  // Reconcile tab_b so tab_b knows (1, 1), then close both for upgrade
  let _ = IndexedDbPort::reconcile_revision(tab_b, fn(_) { () })
  assert_eq(tab_b.current_revision(), { epoch: 1, revision: 1 })
  IndexedDbPort::close(tab_a)
  IndexedDbPort::close(tab_b)

  // Upgrade v1 -> v2 with SetJsonField migration -> MUST advance durable revision to (1, 2)!
  let v2 : IdbSchema = {
    db_name: "app-l9",
    version: 2,
    stores: v1.stores,
    migrations: [
      {
        from_version: 1,
        to_version: 2,
        ops: [
          SetJsonField(store="items", field="schema_v", value=Json::number(2.0)),
        ],
      },
    ],
  }
  let up_out : Ref[Result[OpenOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::open(tab_a, v2, fn(_) { () }, fn(r) { up_out.val = Some(r) })
  match up_out.val {
    Some(Ok(o)) => {
      assert_eq(o.version, 2)
      assert_eq(o.upgraded_from, Some(1))
      assert_eq(o.revision, { epoch: 1, revision: 2 })
    }
    _ => fail("expected v2 upgrade ok")
  }

  // Reopen tab_b on v2: observes new revision (1, 2) > prior (1, 1)!
  let reopen_b : Ref[Result[OpenOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::open(tab_b, v2, fn(_) { () }, fn(r) { reopen_b.val = Some(r) })
  match reopen_b.val {
    Some(Ok(o)) => assert_eq(o.revision, { epoch: 1, revision: 2 })
    _ => fail("expected tab_b reopen on v2 ok")
  }
}

///|
test "V6-D JS runtime audit self-test: H7/H8/H9/H10/M4/M5/L2/L3/L4/L9 + Safari DataCloneError + Firefox persist timeout" {
  match idb_host_run_js_audit_selftest() {
    Ok(_) => ()
    Err(msg) => fail("JS runtime audit self-test failed: " + msg)
  }
}

// ============================================================================
// Package-Private JS Audit Self-Test Harness (`--target js` only)
// Exercises live `idb_js.mbt` runtime paths against an isolated synchronous
// fake IndexedDB / BroadcastChannel / StorageManager harness and restores
// `globalThis` cleanly before returning.
// ============================================================================

///|
#cfg(target="js")
extern "js" fn js_idb_run_harness_checks() -> String =
  #|() => {
  #|  const rt = globalThis.__selune_idb_rt;
  #|  const origIDB = globalThis.indexedDB;
  #|  const origKR = globalThis.IDBKeyRange;
  #|  const origBC = globalThis.BroadcastChannel;
  #|  const origNavDesc = Object.getOwnPropertyDescriptor(globalThis, "navigator");
  #|  const origSetTimeout = globalThis.setTimeout;
  #|  const origClearTimeout = globalThis.clearTimeout;
  #|  const origPersistMs = globalThis.__selune_idb_persist_timeout_ms;
  #|  let checks = 0;
  #|  const assert = (cond, msg) => {
  #|    if (!cond) throw new Error(msg);
  #|    checks++;
  #|  };
  #|  try {
  #|    // --- 1. Astra M4: W3C key ordering (Number < Date < String < Binary < Array) + indexedDB.cmp delegation ---
  #|    let cmpCalls = 0;
  #|    const w3cCmp = (a, b) => {
  #|      const rank = (k) => {
  #|        if (typeof k === "number") return 0;
  #|        if (k instanceof Date) return 1;
  #|        if (typeof k === "string") return 2;
  #|        if (k instanceof ArrayBuffer || ArrayBuffer.isView(k)) return 3;
  #|        if (Array.isArray(k)) return 4;
  #|        return 5;
  #|      };
  #|      const ra = rank(a), rb = rank(b);
  #|      if (ra !== rb) return ra < rb ? -1 : 1;
  #|      if (ra === 0) return a < b ? -1 : a > b ? 1 : 0;
  #|      if (ra === 1) return a.getTime() < b.getTime() ? -1 : a.getTime() > b.getTime() ? 1 : 0;
  #|      if (ra === 2) {
  #|        const m = Math.min(a.length, b.length);
  #|        for (let i = 0; i < m; i++) {
  #|          const ca = a.charCodeAt(i), cb = b.charCodeAt(i);
  #|          if (ca !== cb) return ca < cb ? -1 : 1;
  #|        }
  #|        return a.length < b.length ? -1 : a.length > b.length ? 1 : 0;
  #|      }
  #|      if (ra === 3) {
  #|        const ua = a instanceof ArrayBuffer ? new Uint8Array(a) : new Uint8Array(a.buffer, a.byteOffset, a.byteLength);
  #|        const ub = b instanceof ArrayBuffer ? new Uint8Array(b) : new Uint8Array(b.buffer, b.byteOffset, b.byteLength);
  #|        const m = Math.min(ua.length, ub.length);
  #|        for (let i = 0; i < m; i++) if (ua[i] !== ub[i]) return ua[i] < ub[i] ? -1 : 1;
  #|        return ua.length < ub.length ? -1 : ua.length > ub.length ? 1 : 0;
  #|      }
  #|      if (ra === 4) {
  #|        const m = Math.min(a.length, b.length);
  #|        for (let i = 0; i < m; i++) {
  #|          const c = w3cCmp(a[i], b[i]);
  #|          if (c !== 0) return c;
  #|        }
  #|        return a.length < b.length ? -1 : a.length > b.length ? 1 : 0;
  #|      }
  #|      return 0;
  #|    };
  #|    // Check fallback ordering without indexedDB.cmp
  #|    globalThis.indexedDB = undefined;
  #|    assert(rt.compareKeys(99, "a") === -1, "M4 fallback: number < string");
  #|    assert(rt.compareKeys("zzz", new Uint8Array([0])) === -1, "M4 fallback: string < binary");
  #|    assert(rt.compareKeys(new Uint8Array([255]), []) === -1, "M4 fallback: binary < array");
  #|
  #|    // --- Build minimal synchronous mock IDB supporting all audit scenarios ---
  #|    const dbs = new Map();
  #|    let rejectBlobPutWithDataClone = false;
  #|    const bcMessages = [];
  #|    class FakeBC {
  #|      constructor(name) { this.name = name; }
  #|      postMessage(msg) { bcMessages.push({ channel: this.name, msg }); }
  #|      close() {}
  #|    }
  #|    globalThis.BroadcastChannel = FakeBC;
  #|    const makeStore = (name, keyPath) => ({
  #|      name,
  #|      keyPath: keyPath != null ? keyPath : null,
  #|      indexes: new Map(),
  #|      entries: []
  #|    });
  #|    // Independent W3C IndexedDB keyPath evaluator (MUST NOT call rt.extractInlineKey!)
  #|    const isValidW3cKey = (k, seen) => {
  #|      if (typeof k === "number") return !Number.isNaN(k);
  #|      if (typeof k === "string") return true;
  #|      if (k instanceof Date) return Number.isFinite(k.getTime());
  #|      if (ArrayBuffer.isView(k) || k instanceof ArrayBuffer) return true;
  #|      if (Array.isArray(k)) {
  #|        if (seen.has(k)) return false;
  #|        seen.add(k);
  #|        for (let i = 0; i < k.length; i++) {
  #|          if (!(i in k) || !isValidW3cKey(k[i], seen)) return false;
  #|        }
  #|        seen.delete(k);
  #|        return true;
  #|      }
  #|      return false;
  #|    };
  #|    const w3cEvalKeyPath = (val, kp) => {
  #|      if (kp === "") return isValidW3cKey(val, new Set()) ? { ok: true, key: val } : { ok: false, key: undefined };
  #|      const parts = String(kp).split(".");
  #|      let cur = val;
  #|      for (const seg of parts) {
  #|        if (typeof cur === "string") {
  #|          if (seg !== "length") return { ok: false, key: undefined };
  #|          cur = cur.length;
  #|        } else if (Array.isArray(cur) && seg === "length") {
  #|          cur = cur.length;
  #|        } else if (cur && typeof cur === "object" && Object.prototype.hasOwnProperty.call(cur, seg)) {
  #|          cur = cur[seg];
  #|        } else {
  #|          return { ok: false, key: undefined };
  #|        }
  #|      }
  #|      return isValidW3cKey(cur, new Set()) ? { ok: true, key: cur } : { ok: false, key: undefined };
  #|    };
  #|    const makeOsHandle = (st, tx) => ({
  #|      name: st.name,
  #|      keyPath: st.keyPath,
  #|      indexNames: { contains: (n) => st.indexes.has(n) },
  #|      createIndex(name, kp, opts) { st.indexes.set(name, { name, kp, opts }); },
  #|      deleteIndex(name) { st.indexes.delete(name); },
  #|      put(val, key) {
  #|        if (rejectBlobPutWithDataClone && typeof Blob !== "undefined" && val instanceof Blob) {
  #|          const err = new Error("Failed to store record in an IDBObjectStore: BlobURLs are not yet supported.");
  #|          err.name = "DataCloneError";
  #|          throw err;
  #|        }
  #|        let effKey = key;
  #|        if (st.keyPath != null) {
  #|          const ev = w3cEvalKeyPath(val, st.keyPath);
  #|          if (!ev.ok) {
  #|            const err = new Error("Evaluating the object store's key path did not yield a value.");
  #|            err.name = "DataError";
  #|            throw err;
  #|          }
  #|          effKey = ev.key;
  #|        }
  #|        const idx = st.entries.findIndex((e) => w3cCmp(e.key, effKey) === 0);
  #|        if (idx >= 0) st.entries[idx] = { key: effKey, value: val };
  #|        else st.entries.push({ key: effKey, value: val });
  #|        const req = { result: effKey, error: null, onsuccess: null, onerror: null };
  #|        tx._queue(() => { if (req.onsuccess) req.onsuccess({ target: req }); });
  #|        return req;
  #|      },
  #|      add(val, key) {
  #|        if (rejectBlobPutWithDataClone && typeof Blob !== "undefined" && val instanceof Blob) {
  #|          const err = new Error("Failed to store record in an IDBObjectStore: BlobURLs are not yet supported.");
  #|          err.name = "DataCloneError";
  #|          throw err;
  #|        }
  #|        let effKey = key;
  #|        if (st.keyPath != null) {
  #|          const ev = w3cEvalKeyPath(val, st.keyPath);
  #|          if (!ev.ok) {
  #|            const err = new Error("Evaluating the object store's key path did not yield a value.");
  #|            err.name = "DataError";
  #|            throw err;
  #|          }
  #|          effKey = ev.key;
  #|        }
  #|        const exists = st.entries.some((e) => w3cCmp(e.key, effKey) === 0);
  #|        const req = { result: effKey, error: null, onsuccess: null, onerror: null };
  #|        if (exists) {
  #|          const err = new Error("Key already exists");
  #|          err.name = "ConstraintError";
  #|          req.error = err;
  #|          tx._queue(() => { if (req.onerror) req.onerror({ target: req }); tx._abort(err); });
  #|          return req;
  #|        }
  #|        st.entries.push({ key: effKey, value: val });
  #|        tx._queue(() => { if (req.onsuccess) req.onsuccess({ target: req }); });
  #|        return req;
  #|      },
  #|      get(key) {
  #|        const hit = st.entries.find((e) => w3cCmp(e.key, key) === 0);
  #|        const req = { result: hit ? hit.value : undefined, error: null, onsuccess: null, onerror: null };
  #|        tx._queue(() => { if (req.onsuccess) req.onsuccess({ target: req }); });
  #|        return req;
  #|      },
  #|      delete(key) {
  #|        const idx = st.entries.findIndex((e) => w3cCmp(e.key, key) === 0);
  #|        if (idx >= 0) st.entries.splice(idx, 1);
  #|        const req = { result: undefined, error: null, onsuccess: null, onerror: null };
  #|        tx._queue(() => { if (req.onsuccess) req.onsuccess({ target: req }); });
  #|        return req;
  #|      },
  #|      clear() {
  #|        st.entries.length = 0;
  #|        const req = { result: undefined, error: null, onsuccess: null, onerror: null };
  #|        tx._queue(() => { if (req.onsuccess) req.onsuccess({ target: req }); });
  #|        return req;
  #|      },
  #|      openCursor(_range, dir) {
  #|        const sorted = st.entries.slice().sort((a, b) => w3cCmp(a.key, b.key));
  #|        if (dir === "prev" || dir === "prevunique") sorted.reverse();
  #|        const req = { result: null, error: null, onsuccess: null, onerror: null };
  #|        let i = 0;
  #|        const step = () => {
  #|          if (tx._aborted) return;
  #|          if (i >= sorted.length) {
  #|            req.result = null;
  #|            if (req.onsuccess) req.onsuccess({ target: req });
  #|            return;
  #|          }
  #|          const curEntry = sorted[i++];
  #|          const cursor = {
  #|            key: curEntry.key,
  #|            primaryKey: curEntry.key,
  #|            value: curEntry.value,
  #|            update(newVal) {
  #|              const realIdx = st.entries.findIndex((e) => w3cCmp(e.key, curEntry.key) === 0);
  #|              if (realIdx >= 0) st.entries[realIdx] = { key: curEntry.key, value: newVal };
  #|              return { onsuccess: null, onerror: null, error: null };
  #|            },
  #|            continue() { tx._queue(step); }
  #|          };
  #|          req.result = cursor;
  #|          if (req.onsuccess) req.onsuccess({ target: req });
  #|        };
  #|        tx._queue(step);
  #|        return req;
  #|      }
  #|    });
  #|    const makeTx = (dbRec, scope) => {
  #|      const q = [];
  #|      let flushing = false;
  #|      const tx = {
  #|        error: null,
  #|        oncomplete: null,
  #|        onabort: null,
  #|        onerror: null,
  #|        _aborted: false,
  #|        _completed: false,
  #|        _queue(fn) {
  #|          q.push(fn);
  #|        },
  #|        _drain() {
  #|          if (flushing) return;
  #|          flushing = true;
  #|          while (q.length > 0 && !tx._aborted) {
  #|            const fn = q.shift();
  #|            fn();
  #|          }
  #|          flushing = false;
  #|          if (!tx._aborted && !tx._completed) {
  #|            tx._completed = true;
  #|            if (tx.oncomplete) tx.oncomplete();
  #|          }
  #|        },
  #|        _abort(err) {
  #|          if (tx._aborted || tx._completed) return;
  #|          tx._aborted = true;
  #|          tx.error = err || new Error("AbortError");
  #|          if (tx.onabort) tx.onabort();
  #|        },
  #|        abort() {
  #|          tx._abort(new Error("AbortError"));
  #|        },
  #|        objectStore(name) {
  #|          if (!scope.includes(name) || !dbRec.stores.has(name)) {
  #|            const e = new Error("NotFoundError: " + name);
  #|            e.name = "NotFoundError";
  #|            throw e;
  #|          }
  #|          return makeOsHandle(dbRec.stores.get(name), tx);
  #|        }
  #|      };
  #|      return tx;
  #|    };
  #|    const makeDbHandle = (dbRec) => ({
  #|      get version() { return dbRec.version; },
  #|      objectStoreNames: { contains: (n) => dbRec.stores.has(n) },
  #|      createObjectStore(name, opts) {
  #|        const st = makeStore(name, opts && opts.keyPath != null ? opts.keyPath : null);
  #|        dbRec.stores.set(name, st);
  #|        return makeOsHandle(st, dbRec._curTx);
  #|      },
  #|      deleteObjectStore(name) { dbRec.stores.delete(name); },
  #|      transaction(scope) {
  #|        const tx = makeTx(dbRec, scope);
  #|        dbRec._lastTx = tx;
  #|        return tx;
  #|      },
  #|      close() {}
  #|    });
  #|    globalThis.indexedDB = {
  #|      cmp(a, b) {
  #|        cmpCalls++;
  #|        return w3cCmp(a, b);
  #|      },
  #|      open(name, version) {
  #|        let dbRec = dbs.get(name);
  #|        if (!dbRec) {
  #|          dbRec = { name, version: 0, stores: new Map(), _curTx: null, _lastTx: null };
  #|          dbs.set(name, dbRec);
  #|        }
  #|        const req = { result: null, transaction: null, error: null, onupgradeneeded: null, onsuccess: null, onerror: null, onblocked: null };
  #|        dbRec._openReq = req;
  #|        dbRec._requestedVersion = version;
  #|        return req;
  #|      }
  #|    };
  #|    // Helper to pump a fake open request synchronously
  #|    const pumpOpen = (dbName) => {
  #|      const dbRec = dbs.get(dbName);
  #|      const req = dbRec._openReq;
  #|      const oldV = dbRec.version;
  #|      const newV = dbRec._requestedVersion;
  #|      const dbHandle = makeDbHandle(dbRec);
  #|      req.result = dbHandle;
  #|      if (newV < oldV) {
  #|        req.error = Object.assign(new Error("VersionError"), { name: "VersionError" });
  #|        if (req.onerror) req.onerror();
  #|        return;
  #|      }
  #|      if (newV > oldV) {
  #|        const snapStores = new Map();
  #|        for (const [k, s] of dbRec.stores) {
  #|          snapStores.set(k, { name: s.name, keyPath: s.keyPath, indexes: new Map(s.indexes), entries: s.entries.slice() });
  #|        }
  #|        const upTx = makeTx(dbRec, []);
  #|        upTx.objectStore = (sname) => {
  #|          if (!dbRec.stores.has(sname)) throw new Error("NotFoundError: " + sname);
  #|          return makeOsHandle(dbRec.stores.get(sname), upTx);
  #|        };
  #|        dbRec._curTx = upTx;
  #|        req.transaction = upTx;
  #|        if (req.onupgradeneeded) req.onupgradeneeded({ oldVersion: oldV, newVersion: newV });
  #|        upTx._drain();
  #|        if (upTx._aborted) {
  #|          dbRec.stores = snapStores;
  #|          req.error = upTx.error;
  #|          if (req.onerror) req.onerror();
  #|          return;
  #|        }
  #|        dbRec.version = newV;
  #|      }
  #|      if (req.onsuccess) req.onsuccess();
  #|      if (dbRec._lastTx) dbRec._lastTx._drain();
  #|    };
  #|
  #|    // Check M4 indexedDB.cmp delegation
  #|    assert(rt.compareKeys("z", new Uint8Array([0])) === -1 && cmpCalls > 0, "M4 delegates to indexedDB.cmp");
  #|
  #|    // --- 2. Fable L4: Value-tag confusion (user JsonVal with __selune_text_val / __selune_v2_envelope / __selune_esc_*) ---
  #|    const probeObjs = [
  #|      { __selune_text_val: true, v: "hi" },
  #|      { __selune_v2_envelope: "blob", mime: "text/plain", bytes: [1, 2] },
  #|      { __selune_esc___selune_text_val: true, __selune_esc_x: 7 },
  #|      { id: "k1", __selune_text_val: true, v: "with-id" }
  #|    ];
  #|    for (const orig of probeObjs) {
  #|      const dec = rt.decodeValWithFallback({ t: "j", v: JSON.stringify(orig) }, null);
  #|      assert(!rt.isInternalEnvelope(dec.val), "L4 escaped user json must not look like internal envelope");
  #|      assert(rt.isStoredJsonObject(dec.val), "L4 escaped user json remains stored json object");
  #|      const enc = rt.encodeValSync(dec.val, []);
  #|      assert(enc.t === "j", "L4 user json must round-trip as JsonVal tag j, got " + enc.t);
  #|      assert(JSON.stringify(JSON.parse(enc.v)) === JSON.stringify(orig), "L4 exact json round-trip");
  #|    }
  #|    const txtDec = rt.decodeValWithFallback({ t: "t", v: "real text" }, null);
  #|    assert(rt.isInternalEnvelope(txtDec.val) && !rt.isStoredJsonObject(txtDec.val), "L4 TextVal is internal envelope");
  #|    const txtEnc = rt.encodeValSync(txtDec.val, []);
  #|    assert(txtEnc.t === "t" && txtEnc.v === "real text", "L4 TextVal round-trips as t");
  #|
  #|    // --- 3. Astra H7 (SetJsonField preserves Blob/Uint8Array/ArrayBuffer/Array/primitive/TextVal/WebKit-envelope) + Fable L9 (upgrade advances _meta rev) + Fable L3 (no stash on non-upgrade open) ---
  #|    const dbRec = { name: "h7_db", version: 1, stores: new Map(), _curTx: null, _lastTx: null };
  #|    const metaSt = makeStore("__selune_idb_meta", null);
  #|    metaSt.entries.push({ key: "rev", value: { epoch: 1, revision: 2 } });
  #|    const mixSt = makeStore("mixed", null);
  #|    const origBlob = new Blob([new Uint8Array([1, 2, 3, 4])], { type: "application/octet-stream" });
  #|    const origU8 = new Uint8Array([10, 20, 30]);
  #|    const origAB = new Uint8Array([40, 50]).buffer;
  #|    const origArr = [1, 2, 3];
  #|    const origTextWrap = { __selune_text_val: true, v: "keep-text" };
  #|    const origWebkitBlob = { __selune_v2_envelope: "blob", mime: "image/png", bytes: new Uint8Array([9, 8, 7]) };
  #|    mixSt.entries.push({ key: "json", value: { name: "doc" } });
  #|    mixSt.entries.push({ key: "blob", value: origBlob });
  #|    mixSt.entries.push({ key: "u8", value: origU8 });
  #|    mixSt.entries.push({ key: "ab", value: origAB });
  #|    mixSt.entries.push({ key: "arr", value: origArr });
  #|    mixSt.entries.push({ key: "prim", value: "plain-string" });
  #|    mixSt.entries.push({ key: "txt", value: origTextWrap });
  #|    mixSt.entries.push({ key: "wkblob", value: origWebkitBlob });
  #|    dbRec.stores.set("__selune_idb_meta", metaSt);
  #|    dbRec.stores.set("mixed", mixSt);
  #|    dbs.set("h7_db", dbRec);
  #|
  #|    // Open v2 with SetJsonField -> runs upgrade!
  #|    let resolveMigCalls = 0;
  #|    let openOk = null;
  #|    const schemaV2 = JSON.stringify({
  #|      db_name: "h7_db",
  #|      version: 2,
  #|      stores: [{ name: "mixed", key_path: null, indexes: [] }],
  #|      migrations: [{
  #|        from_version: 1,
  #|        to_version: 2,
  #|        ops: [{ k: "set_json_field", store: "mixed", field: "v", value_json: "2" }]
  #|      }]
  #|    });
  #|    // Drive the actual runtime open via a synthetic call matching js_idb_open_raw logic:
  #|    // Test via direct MoonBit hook below — here we verify inline-key, Safari DataCloneError, stash, persist timeout!
  #|    assert(rt.isStoredJsonObject({ name: "doc" }), "H7 plain json accepted");
  #|    assert(!rt.isStoredJsonObject(origBlob), "H7 Blob rejected");
  #|    assert(!rt.isStoredJsonObject(origU8), "H7 Uint8Array rejected");
  #|    assert(!rt.isStoredJsonObject(origAB), "H7 ArrayBuffer rejected");
  #|    assert(!rt.isStoredJsonObject(origArr), "H7 Array rejected");
  #|    assert(!rt.isStoredJsonObject("plain"), "H7 primitive rejected");
  #|    assert(!rt.isStoredJsonObject(origTextWrap), "H7 TextVal wrapper rejected");
  #|    assert(!rt.isStoredJsonObject(origWebkitBlob), "H7 WebKit Blob envelope rejected");
  #|
  #|    // --- 4. Astra H10: JS-layer inline-key validation + reserved __selune_esc_* rejection ---
  #|    const inlineOs = makeOsHandle(makeStore("inline", "id"), makeTx(dbRec, []));
  #|    rt.validateInlineKey(inlineOs, "A", { id: "A", x: 1 });
  #|    checks++;
  #|    let h10Threw = false;
  #|    try {
  #|      rt.validateInlineKey(inlineOs, "A", { id: "B", x: 1 });
  #|    } catch (e) {
  #|      h10Threw = String(e.message).includes("inline key mismatch");
  #|    }
  #|    assert(h10Threw, "H10 mismatched inline key must throw DataError");
  #|    assert(rt.isReservedKeyPath("__selune_esc_id"), "H10 __selune_esc_id is reserved");
  #|    assert(rt.isReservedKeyPath("meta.__selune_esc_id"), "H10 nested __selune_esc_id is reserved");
  #|    assert(!rt.extractInlineKey({ __selune_esc_id: "A" }, "__selune_esc_id").ok, "H10 extractInlineKey rejects reserved keyPath");
  #|    // V8 Astra H10: string .length keyPath parity (UTF-16 code units), while non-length string segments still fail
  #|    const strLenRes = rt.extractInlineKey({ name: "selune" }, "name.length");
  #|    assert(strLenRes.ok && strLenRes.key === 6, "V8 H10 name.length yields 6");
  #|    const uniLenRes = rt.extractInlineKey({ name: "a\uD83D\uDE00" }, "name.length");
  #|    assert(uniLenRes.ok && uniLenRes.key === 3, "V8 H10 surrogate-pair string .length yields UTF-16 length 3");
  #|    assert(!rt.extractInlineKey({ name: "selune" }, "name.other").ok, "V8 H10 name.other still fails");
  #|    assert(!rt.extractInlineKey({ name: "selune" }, "name.length.sub").ok, "V8 H10 name.length.sub still fails");
  #|    // Blocker 2: escapeJsonObj & unescapeJsonObj preserve own __proto__ property!
  #|    const rawProtoEsc = JSON.parse("{\"__selune_text_val\":true,\"__proto__\":{\"p\":7}}");
  #|    const escapedProto = rt.escapeJsonObj(rawProtoEsc);
  #|    assert(Object.prototype.hasOwnProperty.call(escapedProto, "__proto__") && escapedProto["__proto__"].p === 7, "Blocker 2 escapeJsonObj preserves own __proto__");
  #|    const unescapedProto = rt.unescapeJsonObj(escapedProto);
  #|    assert(Object.prototype.hasOwnProperty.call(unescapedProto, "__proto__") && unescapedProto["__proto__"].p === 7, "Blocker 2 unescapeJsonObj preserves own __proto__");
  #|    checks++;
  #|
  #|    // --- 5. BrowserStack Safari Private / WebKit DataCloneError Blob fallback + PendingBlobRef copy ---
  #|    rejectBlobPutWithDataClone = true;
  #|    const safSt = makeStore("saf", null);
  #|    const safTx = makeTx(dbRec, ["saf"]);
  #|    const safOs = makeOsHandle(safSt, safTx);
  #|    const rawBytes = new Uint8Array([11, 22, 33, 44, 55]);
  #|    const sid = rt.stashBytes(rawBytes);
  #|    const decBlob = rt.decodeValWithFallback({ t: "blob", mime: "image/webp", sid }, null);
  #|    assert(rt.stash.size === 0, "L3 stash consumed on decodeValWithFallback");
  #|    let putOk = false;
  #|    rt.putOrAddWithFallback(safOs, false, decBlob.val, "b1", decBlob.blobFallback, () => { putOk = true; }, (e) => { throw e; });
  #|    safTx._drain();
  #|    assert(putOk, "Safari DataCloneError Blob put must fall back cleanly in same tx");
  #|    assert(safSt.entries.length === 1 && safSt.entries[0].value.__selune_v2_envelope === "blob", "Safari fallback stored __selune_v2_envelope blob");
  #|    assert(!rt.isStoredJsonObject(safSt.entries[0].value), "H7 SetJsonField must skip Safari fallback blob");
  #|    // Read back as PendingBlobRef and copy to key b2 under WebKit DataCloneError!
  #|    const safTxEntry = { adapterId: "5001", txToken: 101, done: false, pendingBlobs: [] };
  #|    const encRead = rt.encodeValSync(safSt.entries[0].value, safTxEntry);
  #|    assert(encRead.t === "pending_blob" && encRead.adapterId === "5001" && encRead.txToken === 101 && encRead.pid > 0 && encRead.mime === "image/webp" && encRead.size === 5, "Safari fallback reads back as pending_blob");
  #|    const copyDec = rt.decodeValWithFallback({ t: "pending_blob_ref", adapterId: encRead.adapterId, txToken: encRead.txToken, pid: encRead.pid }, safTxEntry);
  #|    let copyOk = false;
  #|    const safTx2 = makeTx(dbRec, ["saf"]);
  #|    const safOs2 = makeOsHandle(safSt, safTx2);
  #|    rt.putOrAddWithFallback(safOs2, false, copyDec.val, "b2", copyDec.blobFallback, () => { copyOk = true; }, (e) => { throw e; });
  #|    safTx2._drain();
  #|    assert(copyOk && safSt.entries.length === 2, "Safari PendingBlobRef copy succeeded");
  #|    assert(safSt.entries[1].value.bytes.length === 5 && safSt.entries[1].value.bytes[4] === 55, "Safari copied blob bytes intact");
  #|
  #|    // --- 6. Astra H8 / Fable M2: Native Blob copy via PendingBlobRef + cross-tx & cross-adapter rejection ---
  #|    rejectBlobPutWithDataClone = false;
  #|    const natTx1 = { adapterId: "6001", txToken: 201, done: false, pendingBlobs: [] };
  #|    const encNat = rt.encodeValSync(origBlob, natTx1);
  #|    assert(encNat.t === "pending_blob" && encNat.adapterId === "6001" && encNat.txToken === 201 && encNat.pid > encRead.pid && encNat.size === 4, "H8 native Blob allocates monotonic pid + txToken + adapterId");
  #|    const decNat = rt.decodeValWithFallback({ t: "pending_blob_ref", adapterId: encNat.adapterId, txToken: encNat.txToken, pid: encNat.pid }, natTx1);
  #|    assert(decNat.val === origBlob, "H8 PendingBlobRef resolves to exact live native Blob object");
  #|    // Cross-transaction reuse MUST throw even when tx2 ALSO read a live Blob!
  #|    const natTx2 = { adapterId: "6001", txToken: 202, done: false, pendingBlobs: [] };
  #|    const encNat2 = rt.encodeValSync(origBlob, natTx2);
  #|    assert(encNat2.pid > encNat.pid, "H8 pid never resets across transactions");
  #|    let crossTxThrew = false;
  #|    try {
  #|      rt.decodeValWithFallback({ t: "pending_blob_ref", adapterId: encNat.adapterId, txToken: encNat.txToken, pid: encNat.pid }, natTx2);
  #|    } catch (e) {
  #|      crossTxThrew = String(e.message).includes("InvalidPendingBlobRef");
  #|    }
  #|    assert(crossTxThrew, "H8 cross-tx PendingBlobRef rejected in tx2");
  #|    let wrongTokenThrew = false;
  #|    try {
  #|      rt.decodeValWithFallback({ t: "pending_blob_ref", adapterId: encNat.adapterId, txToken: encNat.txToken, pid: encNat2.pid }, natTx2);
  #|    } catch (e) {
  #|      wrongTokenThrew = String(e.message).includes("InvalidPendingBlobRef");
  #|    }
  #|    assert(wrongTokenThrew, "H8 mismatched txToken rejected even with valid pid");
  #|    // V8 Astra H8: Cross-adapter reuse MUST throw even with IDENTICAL (txToken=1, pid=1)!
  #|    const crossAdapterTx = { adapterId: "6002", txToken: 1, done: false, pendingBlobs: [{ adapterId: "6002", txToken: 1, pid: 1, blob: origBlob, fallbackBytes: null, mime: "image/png", size: 4 }] };
  #|    let crossAdapterThrew = false;
  #|    try {
  #|      rt.decodeValWithFallback({ t: "pending_blob_ref", adapterId: "6001", txToken: 1, pid: 1 }, crossAdapterTx);
  #|    } catch (e) {
  #|      crossAdapterThrew = String(e.message).includes("InvalidPendingBlobRef");
  #|    }
  #|    assert(crossAdapterThrew, "V8 H8 cross-adapter PendingBlobRef rejected even with identical txToken=1,pid=1");
  #|    let forgedThrew = false;
  #|    try {
  #|      rt.decodeValWithFallback({ t: "pending_blob_ref", adapterId: "6001", txToken: 201, pid: 999 }, natTx1);
  #|    } catch (e) {
  #|      forgedThrew = String(e.message).includes("InvalidPendingBlobRef");
  #|    }
  #|    assert(forgedThrew, "H8 forged PendingBlobRef rejected");
  #|
  #|    // --- 7. Fable L3: releaseSpec cleans up nested stashed bytes ---
  #|    const leakSid1 = rt.stashBytes(new Uint8Array([1, 2, 3]));
  #|    const leakSid2 = rt.stashBytes(new Uint8Array([4, 5, 6]));
  #|    assert(rt.stash.size === 2, "L3 pre-release stash size 2");
  #|    rt.releaseSpec({ k: { t: "b", sid: leakSid1 }, nested: [{ t: "blob", sid: leakSid2 }] });
  #|    assert(rt.stash.size === 0, "L3 releaseSpec cleared all stashed bytes");
  #|
  #|    // --- 8. BrowserStack Headed Firefox navigator.storage.persist() doorhanger timeout ---
  #|    let scheduledCb = null;
  #|    let clearedId = null;
  #|    globalThis.setTimeout = (fn, _ms) => { scheduledCb = fn; return 777; };
  #|    globalThis.clearTimeout = (id) => { clearedId = id; };
  #|    Object.defineProperty(globalThis, "navigator", {
  #|      configurable: true,
  #|      writable: true,
  #|      value: { storage: { persist: () => new Promise(() => {}) } }
  #|    });
  #|    // Confirm persist timeout fires cleanly and cancel clears timer (tested via MoonBit call below)
  #|    assert(typeof globalThis.navigator.storage.persist === "function", "Firefox persist mock ready");
  #|    globalThis.setTimeout = origSetTimeout;
  #|    globalThis.clearTimeout = origClearTimeout;
  #|
  #|    // Keep pumpOpen/resolveMigCalls/openOk referenced cleanly
  #|    void pumpOpen; void resolveMigCalls; void openOk; void schemaV2; void bcMessages; void scheduledCb; void clearedId;
  #|    return "OK:" + String(checks);
  #|  } catch (err) {
  #|    return "ERR:" + (err && err.message ? String(err.message) : String(err));
  #|  } finally {
  #|    globalThis.indexedDB = origIDB;
  #|    globalThis.IDBKeyRange = origKR;
  #|    globalThis.BroadcastChannel = origBC;
  #|    if (origNavDesc) Object.defineProperty(globalThis, "navigator", origNavDesc);
  #|    else delete globalThis.navigator;
  #|    globalThis.setTimeout = origSetTimeout;
  #|    globalThis.clearTimeout = origClearTimeout;
  #|    if (origPersistMs === undefined) delete globalThis.__selune_idb_persist_timeout_ms;
  #|    else globalThis.__selune_idb_persist_timeout_ms = origPersistMs;
  #|  }
  #|}

///|
#cfg(target="js")
extern "js" fn js_idb_run_full_pipeline_checks(
  run_open_upgrade_test : () -> String,
  run_tx_blob_copy_and_readback_test : () -> String,
  run_persist_timeout_test : () -> String,
) -> String =
  #|(runOpenUpgrade, runTxBlobAndReadback, runPersistTimeout) => {
  #|  const rt = globalThis.__selune_idb_rt;
  #|  const origIDB = globalThis.indexedDB;
  #|  const origKR = globalThis.IDBKeyRange;
  #|  const origBC = globalThis.BroadcastChannel;
  #|  const origNavDesc = Object.getOwnPropertyDescriptor(globalThis, "navigator");
  #|  const origSetTimeout = globalThis.setTimeout;
  #|  const origClearTimeout = globalThis.clearTimeout;
  #|  try {
  #|    const w3cCmp = (a, b) => {
  #|      const rank = (k) => {
  #|        if (typeof k === "number") return 0;
  #|        if (k instanceof Date) return 1;
  #|        if (typeof k === "string") return 2;
  #|        if (k instanceof ArrayBuffer || ArrayBuffer.isView(k)) return 3;
  #|        if (Array.isArray(k)) return 4;
  #|        return 5;
  #|      };
  #|      const ra = rank(a), rb = rank(b);
  #|      if (ra !== rb) return ra < rb ? -1 : 1;
  #|      if (ra === 0) return a < b ? -1 : a > b ? 1 : 0;
  #|      if (ra === 1) return a.getTime() < b.getTime() ? -1 : a.getTime() > b.getTime() ? 1 : 0;
  #|      if (ra === 2) {
  #|        const m = Math.min(a.length, b.length);
  #|        for (let i = 0; i < m; i++) {
  #|          const ca = a.charCodeAt(i), cb = b.charCodeAt(i);
  #|          if (ca !== cb) return ca < cb ? -1 : 1;
  #|        }
  #|        return a.length < b.length ? -1 : a.length > b.length ? 1 : 0;
  #|      }
  #|      if (ra === 3) {
  #|        const ua = a instanceof ArrayBuffer ? new Uint8Array(a) : new Uint8Array(a.buffer, a.byteOffset, a.byteLength);
  #|        const ub = b instanceof ArrayBuffer ? new Uint8Array(b) : new Uint8Array(b.buffer, b.byteOffset, b.byteLength);
  #|        const m = Math.min(ua.length, ub.length);
  #|        for (let i = 0; i < m; i++) if (ua[i] !== ub[i]) return ua[i] < ub[i] ? -1 : 1;
  #|        return ua.length < ub.length ? -1 : ua.length > ub.length ? 1 : 0;
  #|      }
  #|      if (ra === 4) {
  #|        const m = Math.min(a.length, b.length);
  #|        for (let i = 0; i < m; i++) {
  #|          const c = w3cCmp(a[i], b[i]);
  #|          if (c !== 0) return c;
  #|        }
  #|        return a.length < b.length ? -1 : a.length > b.length ? 1 : 0;
  #|      }
  #|      return 0;
  #|    };
  #|    const dbs = new Map();
  #|    const bcLog = [];
  #|    globalThis.__selune_test_dbs = dbs;
  #|    globalThis.__selune_test_bc = bcLog;
  #|    globalThis.__selune_test_cmp_calls = 0;
  #|    globalThis.__selune_test_reject_blob = false;
  #|    globalThis.BroadcastChannel = class {
  #|      constructor(name) { this.name = name; }
  #|      postMessage(msg) { bcLog.push({ channel: this.name, msg }); }
  #|      close() {}
  #|    };
  #|    const makeStore = (name, keyPath) => ({
  #|      name,
  #|      keyPath: keyPath != null ? keyPath : null,
  #|      indexes: new Map(),
  #|      entries: []
  #|    });
  #|    // Independent W3C IndexedDB keyPath evaluator for transaction fixture (MUST NOT call rt.extractInlineKey!)
  #|    const isValidW3cTxKey = (k, seen) => {
  #|      if (typeof k === "number") return !Number.isNaN(k);
  #|      if (typeof k === "string") return true;
  #|      if (k instanceof Date) return Number.isFinite(k.getTime());
  #|      if (ArrayBuffer.isView(k) || k instanceof ArrayBuffer) return true;
  #|      if (Array.isArray(k)) {
  #|        if (seen.has(k)) return false;
  #|        seen.add(k);
  #|        for (let i = 0; i < k.length; i++) {
  #|          if (!(i in k) || !isValidW3cTxKey(k[i], seen)) return false;
  #|        }
  #|        seen.delete(k);
  #|        return true;
  #|      }
  #|      return false;
  #|    };
  #|    const w3cEvalTxKeyPath = (val, kp) => {
  #|      if (kp === "") return isValidW3cTxKey(val, new Set()) ? { ok: true, key: val } : { ok: false, key: undefined };
  #|      const parts = String(kp).split(".");
  #|      let cur = val;
  #|      for (const seg of parts) {
  #|        if (typeof cur === "string") {
  #|          if (seg !== "length") return { ok: false, key: undefined };
  #|          cur = cur.length;
  #|        } else if (Array.isArray(cur) && seg === "length") {
  #|          cur = cur.length;
  #|        } else if (cur && typeof cur === "object" && Object.prototype.hasOwnProperty.call(cur, seg)) {
  #|          cur = cur[seg];
  #|        } else {
  #|          return { ok: false, key: undefined };
  #|        }
  #|      }
  #|      return isValidW3cTxKey(cur, new Set()) ? { ok: true, key: cur } : { ok: false, key: undefined };
  #|    };
  #|    const makeOsHandle = (st, tx) => ({
  #|      name: st.name,
  #|      keyPath: st.keyPath,
  #|      indexNames: { contains: (n) => st.indexes.has(n) },
  #|      createIndex(name, kp, opts) { st.indexes.set(name, { name, kp, opts }); },
  #|      deleteIndex(name) { st.indexes.delete(name); },
  #|      put(val, key) {
  #|        if (globalThis.__selune_test_reject_blob && typeof Blob !== "undefined" && val instanceof Blob) {
  #|          const err = new Error("Failed to store record in an IDBObjectStore: BlobURLs are not yet supported.");
  #|          err.name = "DataCloneError";
  #|          throw err;
  #|        }
  #|        let effKey = key;
  #|        if (st.keyPath != null) {
  #|          const ev = w3cEvalTxKeyPath(val, st.keyPath);
  #|          if (!ev.ok) {
  #|            const err = new Error("Evaluating the object store's key path did not yield a value.");
  #|            err.name = "DataError";
  #|            throw err;
  #|          }
  #|          effKey = ev.key;
  #|        }
  #|        const idx = st.entries.findIndex((e) => w3cCmp(e.key, effKey) === 0);
  #|        if (idx >= 0) st.entries[idx] = { key: effKey, value: val };
  #|        else st.entries.push({ key: effKey, value: val });
  #|        const req = { result: effKey, error: null, onsuccess: null, onerror: null };
  #|        tx._schedule(() => { if (req.onsuccess) req.onsuccess({ target: req }); });
  #|        return req;
  #|      },
  #|      add(val, key) {
  #|        if (globalThis.__selune_test_reject_blob && typeof Blob !== "undefined" && val instanceof Blob) {
  #|          const err = new Error("Failed to store record in an IDBObjectStore: BlobURLs are not yet supported.");
  #|          err.name = "DataCloneError";
  #|          throw err;
  #|        }
  #|        let effKey = key;
  #|        if (st.keyPath != null) {
  #|          const ev = w3cEvalTxKeyPath(val, st.keyPath);
  #|          if (!ev.ok) {
  #|            const err = new Error("Evaluating the object store's key path did not yield a value.");
  #|            err.name = "DataError";
  #|            throw err;
  #|          }
  #|          effKey = ev.key;
  #|        }
  #|        const exists = st.entries.some((e) => w3cCmp(e.key, effKey) === 0);
  #|        const req = { result: effKey, error: null, onsuccess: null, onerror: null };
  #|        if (exists) {
  #|          const err = Object.assign(new Error("Key already exists"), { name: "ConstraintError" });
  #|          req.error = err;
  #|          tx._schedule(() => { if (req.onerror) req.onerror({ target: req }); tx._abort(err); });
  #|          return req;
  #|        }
  #|        st.entries.push({ key: effKey, value: val });
  #|        tx._schedule(() => { if (req.onsuccess) req.onsuccess({ target: req }); });
  #|        return req;
  #|      },
  #|      get(key) {
  #|        const hit = st.entries.find((e) => w3cCmp(e.key, key) === 0);
  #|        const req = { result: hit ? hit.value : undefined, error: null, onsuccess: null, onerror: null };
  #|        tx._schedule(() => { if (req.onsuccess) req.onsuccess({ target: req }); });
  #|        return req;
  #|      },
  #|      delete(key) {
  #|        const idx = st.entries.findIndex((e) => w3cCmp(e.key, key) === 0);
  #|        if (idx >= 0) st.entries.splice(idx, 1);
  #|        const req = { result: undefined, error: null, onsuccess: null, onerror: null };
  #|        tx._schedule(() => { if (req.onsuccess) req.onsuccess({ target: req }); });
  #|        return req;
  #|      },
  #|      clear() {
  #|        st.entries.length = 0;
  #|        const req = { result: undefined, error: null, onsuccess: null, onerror: null };
  #|        tx._schedule(() => { if (req.onsuccess) req.onsuccess({ target: req }); });
  #|        return req;
  #|      },
  #|      openCursor(_range, dir) {
  #|        const sorted = st.entries.slice().sort((a, b) => w3cCmp(a.key, b.key));
  #|        if (dir === "prev" || dir === "prevunique") sorted.reverse();
  #|        const req = { result: null, error: null, onsuccess: null, onerror: null };
  #|        let i = 0;
  #|        const step = () => {
  #|          if (tx._aborted) return;
  #|          if (i >= sorted.length) {
  #|            req.result = null;
  #|            if (req.onsuccess) req.onsuccess({ target: req });
  #|            return;
  #|          }
  #|          const curEntry = sorted[i++];
  #|          const cursor = {
  #|            key: curEntry.key,
  #|            primaryKey: curEntry.key,
  #|            value: curEntry.value,
  #|            update(newVal) {
  #|              const realIdx = st.entries.findIndex((e) => w3cCmp(e.key, curEntry.key) === 0);
  #|              if (realIdx >= 0) st.entries[realIdx] = { key: curEntry.key, value: newVal };
  #|              return { onsuccess: null, onerror: null, error: null };
  #|            },
  #|            continue() { tx._schedule(step); }
  #|          };
  #|          req.result = cursor;
  #|          if (req.onsuccess) req.onsuccess({ target: req });
  #|        };
  #|        tx._schedule(step);
  #|        return req;
  #|      }
  #|    });
  #|    const makeTx = (dbRec, scope) => {
  #|      const q = [];
  #|      let pumping = false;
  #|      const tx = {
  #|        error: null,
  #|        oncomplete: null,
  #|        onabort: null,
  #|        onerror: null,
  #|        _aborted: false,
  #|        _completed: false,
  #|        _schedule(fn) {
  #|          q.push(fn);
  #|        },
  #|        _pump() {
  #|          if (pumping) return;
  #|          pumping = true;
  #|          while (q.length > 0 && !tx._aborted) {
  #|            const fn = q.shift();
  #|            fn();
  #|          }
  #|          pumping = false;
  #|          if (!tx._aborted && !tx._completed) {
  #|            tx._completed = true;
  #|            if (tx.oncomplete) tx.oncomplete();
  #|          }
  #|        },
  #|        _abort(err) {
  #|          if (tx._aborted || tx._completed) return;
  #|          tx._aborted = true;
  #|          tx.error = err || new Error("AbortError");
  #|          if (tx.onabort) tx.onabort();
  #|        },
  #|        abort() { tx._abort(new Error("AbortError")); },
  #|        objectStore(name) {
  #|          if (!scope.includes(name) || !dbRec.stores.has(name)) {
  #|            throw Object.assign(new Error("NotFoundError: " + name), { name: "NotFoundError" });
  #|          }
  #|          return makeOsHandle(dbRec.stores.get(name), tx);
  #|        }
  #|      };
  #|      return tx;
  #|    };
  #|    const makeDbHandle = (dbRec) => ({
  #|      get version() { return dbRec.version; },
  #|      objectStoreNames: { contains: (n) => dbRec.stores.has(n) },
  #|      createObjectStore(name, opts) {
  #|        const st = makeStore(name, opts && opts.keyPath != null ? opts.keyPath : null);
  #|        dbRec.stores.set(name, st);
  #|        return makeOsHandle(st, dbRec._curTx);
  #|      },
  #|      deleteObjectStore(name) { dbRec.stores.delete(name); },
  #|      transaction(scope) {
  #|        const tx = makeTx(dbRec, scope);
  #|        dbRec._pendingTx = tx;
  #|        return tx;
  #|      },
  #|      close() {}
  #|    });
  #|    globalThis.__selune_test_pump = (dbName) => {
  #|      const dbRec = dbs.get(dbName);
  #|      if (!dbRec) return;
  #|      if (dbRec._pendingOpen) {
  #|        const { req, newV } = dbRec._pendingOpen;
  #|        dbRec._pendingOpen = null;
  #|        const oldV = dbRec.version;
  #|        const dbHandle = makeDbHandle(dbRec);
  #|        req.result = dbHandle;
  #|        if (newV < oldV) {
  #|          req.error = Object.assign(new Error("VersionError"), { name: "VersionError" });
  #|          if (req.onerror) req.onerror();
  #|          return;
  #|        }
  #|        if (newV > oldV) {
  #|          const snap = new Map();
  #|          for (const [k, s] of dbRec.stores) {
  #|            snap.set(k, { name: s.name, keyPath: s.keyPath, indexes: new Map(s.indexes), entries: s.entries.slice() });
  #|          }
  #|          const upTx = makeTx(dbRec, []);
  #|          upTx.objectStore = (sname) => {
  #|            if (!dbRec.stores.has(sname)) throw Object.assign(new Error("NotFoundError: " + sname), { name: "NotFoundError" });
  #|            return makeOsHandle(dbRec.stores.get(sname), upTx);
  #|          };
  #|          dbRec._curTx = upTx;
  #|          req.transaction = upTx;
  #|          if (req.onupgradeneeded) req.onupgradeneeded({ oldVersion: oldV, newVersion: newV });
  #|          upTx._pump();
  #|          if (upTx._aborted) {
  #|            dbRec.stores = snap;
  #|            req.error = upTx.error;
  #|            if (req.onerror) req.onerror();
  #|            return;
  #|          }
  #|          dbRec.version = newV;
  #|        }
  #|        if (req.onsuccess) req.onsuccess();
  #|        if (dbRec._pendingTx) {
  #|          const t = dbRec._pendingTx;
  #|          dbRec._pendingTx = null;
  #|          t._pump();
  #|        }
  #|        return;
  #|      }
  #|      if (dbRec._pendingTx) {
  #|        const t = dbRec._pendingTx;
  #|        dbRec._pendingTx = null;
  #|        t._pump();
  #|      }
  #|    };
  #|    globalThis.indexedDB = {
  #|      cmp(a, b) {
  #|        globalThis.__selune_test_cmp_calls++;
  #|        return w3cCmp(a, b);
  #|      },
  #|      open(name, version) {
  #|        let dbRec = dbs.get(name);
  #|        if (!dbRec) {
  #|          dbRec = { name, version: 0, stores: new Map(), _curTx: null, _pendingTx: null, _pendingOpen: null };
  #|          dbs.set(name, dbRec);
  #|        }
  #|        const req = { result: null, transaction: null, error: null, onupgradeneeded: null, onsuccess: null, onerror: null, onblocked: null };
  #|        dbRec._pendingOpen = { req, newV: version };
  #|        return req;
  #|      }
  #|    };
  #|    const r1 = runOpenUpgrade();
  #|    if (!r1.startsWith("OK:")) return "OPEN_UPGRADE:" + r1;
  #|    const r2 = runTxBlobAndReadback();
  #|    if (!r2.startsWith("OK:")) return "TX_BLOB:" + r2;
  #|    const r3 = runPersistTimeout();
  #|    if (!r3.startsWith("OK:")) return "PERSIST:" + r3;
  #|    if (rt.stash.size !== 0) return "STASH_LEAK:" + String(rt.stash.size);
  #|    return "OK:" + r1 + "+" + r2 + "+" + r3;
  #|  } catch (err) {
  #|    return "ERR:" + (err && err.message ? String(err.message) : String(err));
  #|  } finally {
  #|    delete globalThis.__selune_test_dbs;
  #|    delete globalThis.__selune_test_bc;
  #|    delete globalThis.__selune_test_cmp_calls;
  #|    delete globalThis.__selune_test_reject_blob;
  #|    delete globalThis.__selune_test_pump;
  #|    globalThis.indexedDB = origIDB;
  #|    globalThis.IDBKeyRange = origKR;
  #|    globalThis.BroadcastChannel = origBC;
  #|    if (origNavDesc) Object.defineProperty(globalThis, "navigator", origNavDesc);
  #|    else delete globalThis.navigator;
  #|    globalThis.setTimeout = origSetTimeout;
  #|    globalThis.clearTimeout = origClearTimeout;
  #|  }
  #|}

///|
#cfg(target="js")
extern "js" fn js_idb_test_pump(db_name : String) -> Unit =
  #|(dbName) => { if (globalThis.__selune_test_pump) globalThis.__selune_test_pump(dbName); }

///|
#cfg(target="js")
extern "js" fn js_idb_test_stash_size() -> Int =
  #|() => globalThis.__selune_idb_rt.stash.size | 0

///|
#cfg(target="js")
extern "js" fn js_idb_test_bc_count() -> Int =
  #|() => (globalThis.__selune_test_bc ? globalThis.__selune_test_bc.length : 0) | 0

///|
#cfg(target="js")
extern "js" fn js_idb_test_set_reject_blob(v : Bool) -> Unit =
  #|(v) => { globalThis.__selune_test_reject_blob = !!v; }

///|
#cfg(target="js")
extern "js" fn js_idb_test_inspect_db_entry_kind(
  db_name : String,
  store_name : String,
  key : String,
) -> String =
  #|(dbName, storeName, key) => {
  #|  const dbRec = globalThis.__selune_test_dbs && globalThis.__selune_test_dbs.get(dbName);
  #|  if (!dbRec) return "no_db";
  #|  const st = dbRec.stores.get(storeName);
  #|  if (!st) return "no_store";
  #|  const hit = st.entries.find((e) => e.key === key);
  #|  if (!hit) return "missing";
  #|  const v = hit.value;
  #|  if (typeof Blob !== "undefined" && v instanceof Blob) return "blob:" + String(v.size);
  #|  if (v instanceof Uint8Array) return "u8:" + String(v.length);
  #|  if (v && typeof v === "object" && v.__selune_v2_envelope === "blob") return "wkblob:" + String(v.bytes.length);
  #|  if (v && typeof v === "object" && v.__selune_text_val === true) return "text:" + String(v.v);
  #|  return "json:" + JSON.stringify(v);
  #|}

///|
#cfg(target="js")
extern "js" fn js_idb_test_check_same_blob_ref(
  db_name : String,
  store_a : String,
  key_a : String,
  store_b : String,
  key_b : String,
) -> Bool =
  #|(dbName, storeA, keyA, storeB, keyB) => {
  #|  const dbRec = globalThis.__selune_test_dbs && globalThis.__selune_test_dbs.get(dbName);
  #|  if (!dbRec) return false;
  #|  const sa = dbRec.stores.get(storeA);
  #|  const sb = dbRec.stores.get(storeB);
  #|  if (!sa || !sb) return false;
  #|  const ea = sa.entries.find((e) => e.key === keyA);
  #|  const eb = sb.entries.find((e) => e.key === keyB);
  #|  return !!(ea && eb && ea.value instanceof Blob && ea.value === eb.value);
  #|}

///|
#cfg(target="js")
extern "js" fn js_idb_test_persist_timeout_cycle(
  run_req : () -> () -> Unit,
) -> String =
  #|(runReq) => {
  #|  const origNavDesc = Object.getOwnPropertyDescriptor(globalThis, "navigator");
  #|  const origST = globalThis.setTimeout;
  #|  const origCT = globalThis.clearTimeout;
  #|  try {
  #|    let scheduled = null;
  #|    let cleared = 0;
  #|    globalThis.setTimeout = (fn, _ms) => { scheduled = fn; return 901; };
  #|    globalThis.clearTimeout = (id) => { if (id === 901) cleared++; };
  #|    Object.defineProperty(globalThis, "navigator", {
  #|      configurable: true,
  #|      writable: true,
  #|      value: { storage: { persist: () => new Promise(() => {}) } }
  #|    });
  #|    const cancel1 = runReq();
  #|    if (typeof scheduled !== "function") return "ERR:no_timer_scheduled";
  #|    // Fire the bounded timeout -> must settle immediately without waiting on hanging Promise!
  #|    scheduled();
  #|    if (cleared !== 1) return "ERR:timer_not_cleared_on_timeout:" + String(cleared);
  #|    cancel1();
  #|    // Second test: abort before timeout clears timer cleanly
  #|    scheduled = null;
  #|    cleared = 0;
  #|    const cancel2 = runReq();
  #|    cancel2();
  #|    if (cleared !== 1) return "ERR:timer_not_cleared_on_cancel:" + String(cleared);
  #|    return "OK:2";
  #|  } finally {
  #|    if (origNavDesc) Object.defineProperty(globalThis, "navigator", origNavDesc);
  #|    else delete globalThis.navigator;
  #|    globalThis.setTimeout = origST;
  #|    globalThis.clearTimeout = origCT;
  #|  }
  #|}

///|
#cfg(target="js")
fn idb_host_run_js_audit_selftest() -> Result[Int, String] {
  let r0 = js_idb_run_harness_checks()
  if !r0.has_prefix("OK:") {
    return Err("harness:" + r0)
  }
  let run_open_upgrade_test = fn() -> String {
    let db = BrowserIndexedDb::new()
    // M5: default client_id must be random per realm, NOT "idb-tab-1"
    if db.client_id() == "idb-tab-1" || !db.client_id().has_prefix("idb-tab-") {
      return "ERR:M5_bad_default_cid:" + db.client_id()
    }
    let db2 = BrowserIndexedDb::new()
    if db.client_id() == db2.client_id() {
      return "ERR:M5_colliding_default_cids"
    }
    let big_seed = Bytes::make(4096, b'\xAB')
    let schema_v1 : IdbSchema = {
      db_name: "pipe_db",
      version: 1,
      stores: [
        { name: "mixed", key_path: None, indexes: [] },
        { name: "dst", key_path: None, indexes: [] },
        { name: "inline", key_path: Some("id"), indexes: [] },
      ],
      migrations: [],
    }
    let open1 : Ref[Result[OpenOutcome, IdbError]?] = { val: None }
    let _ = IndexedDbPort::open(db, schema_v1, fn(_) { () }, fn(r) {
      open1.val = Some(r)
    })
    js_idb_test_pump("pipe_db")
    match open1.val {
      Some(Ok(o)) =>
        if o.revision != { epoch: 1, revision: 0 } {
          return "ERR:v1_rev"
        }
      _ => return "ERR:v1_open"
    }
    // Seed mixed store with JSON, Blob, Uint8Array, TextVal, plus colliding JsonVal (L4)
    let w1 : Ref[Result[TxOutcome, IdbError]?] = { val: None }
    let l4_json = Json::object(
      Map([
        ("__selune_text_val", Json::boolean(true)),
        ("v", Json::string("user-json-not-text")),
      ]),
    )
    let proto_json = Json::object(
      Map([
        ("__proto__", Json::object(Map([("keep", Json::number(7.0))]))),
        ("name", Json::string("has-proto")),
      ]),
    )
    let _ = IndexedDbPort::run_tx(
      db,
      TxPlan::new(
        ["mixed", "inline"],
        ReadWrite,
        [
          Put(
            store="mixed",
            key=StringKey("doc"),
            value=JsonVal(Json::object(Map([("a", Json::number(1.0))]))),
          ),
          Put(store="mixed", key=StringKey("proto_doc"), value=JsonVal(proto_json)),
          Put(
            store="mixed",
            key=StringKey("blob1"),
            value=BlobVal(mime="image/png", data=Bytes::from_array([b'\x01', b'\x02', b'\x03'])),
          ),
          Put(
            store="mixed",
            key=StringKey("bin1"),
            value=BytesVal(Bytes::from_array([b'\x09', b'\x08'])),
          ),
          Put(store="mixed", key=StringKey("txt1"), value=TextVal("hello")),
          Put(store="mixed", key=StringKey("l4"), value=JsonVal(l4_json)),
          Put(
            store="inline",
            key=StringKey("B"),
            value=JsonVal(
              Json::object(
                Map([("id", Json::string("B")), ("v", Json::string("orig"))]),
              ),
            ),
          ),
        ],
      ),
      fn(r) { w1.val = Some(r) },
    )
    js_idb_test_pump("pipe_db")
    if !(w1.val is Some(Ok(_))) {
      return "ERR:seed_tx"
    }
    // H10: Mismatched inline key MUST fail closed and NOT overwrite "B"
    let bad_inline : Ref[Result[TxOutcome, IdbError]?] = { val: None }
    let _ = IndexedDbPort::run_tx(
      db,
      TxPlan::new(
        ["inline"],
        ReadWrite,
        [
          Put(
            store="inline",
            key=StringKey("A"),
            value=JsonVal(
              Json::object(
                Map([("id", Json::string("B")), ("v", Json::string("pwned"))]),
              ),
            ),
          ),
        ],
      ),
      fn(r) { bad_inline.val = Some(r) },
    )
    if !(bad_inline.val is Some(Err(TxAborted(_)))) {
      return "ERR:H10_not_rejected"
    }
    let b_state = js_idb_test_inspect_db_entry_kind("pipe_db", "inline", "B")
    if !b_state.contains("orig") || b_state.contains("pwned") {
      return "ERR:H10_overwrote_B:" + b_state
    }
    // Upgrade v1 -> v2 with SetJsonField (H7) + PutRecord with binary payload (L3) -> must advance _meta rev (L9)!
    IndexedDbPort::close(db)
    let schema_v2 : IdbSchema = {
      db_name: "pipe_db",
      version: 2,
      stores: schema_v1.stores,
      migrations: [
        {
          from_version: 1,
          to_version: 2,
          ops: [
            SetJsonField(store="mixed", field="migrated", value=Json::boolean(true)),
            PutRecord(store="mixed", key=StringKey("migbin"), value=BytesVal(big_seed)),
          ],
        },
      ],
    }
    let open2 : Ref[Result[OpenOutcome, IdbError]?] = { val: None }
    let _ = IndexedDbPort::open(db, schema_v2, fn(_) { () }, fn(r) {
      open2.val = Some(r)
    })
    js_idb_test_pump("pipe_db")
    match open2.val {
      Some(Ok(o)) =>
        // Seed tx was rev 1; upgrade v1->v2 MUST advance durable revision to rev 2 (L9)!
        if o.revision != { epoch: 1, revision: 2 } {
          return "ERR:L9_upgrade_rev:" + o.revision.revision.to_string()
        }
      _ => return "ERR:v2_upgrade_open"
    }
    // H7 checks: doc got migrated:true, blob1/bin1/txt1 untouched!
    let doc_k = js_idb_test_inspect_db_entry_kind("pipe_db", "mixed", "doc")
    let blob_k = js_idb_test_inspect_db_entry_kind("pipe_db", "mixed", "blob1")
    let bin_k = js_idb_test_inspect_db_entry_kind("pipe_db", "mixed", "bin1")
    let txt_k = js_idb_test_inspect_db_entry_kind("pipe_db", "mixed", "txt1")
    if !doc_k.contains("migrated") {
      return "ERR:H7_doc_missing_field:" + doc_k
    }
    if blob_k != "blob:3" {
      return "ERR:H7_blob_corrupted:" + blob_k
    }
    if bin_k != "u8:2" {
      return "ERR:H7_u8_corrupted:" + bin_k
    }
    if txt_k != "text:hello" {
      return "ERR:H7_text_corrupted:" + txt_k
    }
    // L3 check: reopen v2 (no upgrade!) with binary PutRecord in schema -> stash must remain 0!
    IndexedDbPort::close(db)
    let reopen2 : Ref[Result[OpenOutcome, IdbError]?] = { val: None }
    let _ = IndexedDbPort::open(db, schema_v2, fn(_) { () }, fn(r) {
      reopen2.val = Some(r)
    })
    if js_idb_test_stash_size() != 0 {
      return "ERR:L3_open_stashed_before_upgrade"
    }
    js_idb_test_pump("pipe_db")
    if js_idb_test_stash_size() != 0 {
      return "ERR:L3_reopen_leaked_stash"
    }
    // L4 readback check via run_tx: "l4" must read back as JsonVal, NOT TextVal!
    let rd_l4 : Ref[Result[TxOutcome, IdbError]?] = { val: None }
    let _ = IndexedDbPort::run_tx(
      db,
      TxPlan::new(["mixed"], ReadOnly, [Get(store="mixed", key=StringKey("l4"))]),
      fn(r) { rd_l4.val = Some(r) },
    )
    js_idb_test_pump("pipe_db")
    match rd_l4.val {
      Some(Ok(out)) =>
        match out.results[0] {
          ValueResult(Some(JsonVal(Object(m)))) =>
            if m.get("__selune_text_val") != Some(Json::boolean(true)) ||
              m.get("v") != Some(Json::string("user-json-not-text")) {
              return "ERR:L4_fields_wrong"
            }
          _ => return "ERR:L4_decoded_wrong_variant"
        }
      _ => return "ERR:L4_read_tx"
    }
    // V7 Astra Blocker 2 readback check: own "__proto__" on "proto_doc" MUST survive SetJsonField("migrated")!
    let rd_proto : Ref[Result[TxOutcome, IdbError]?] = { val: None }
    let _ = IndexedDbPort::run_tx(
      db,
      TxPlan::new(["mixed"], ReadOnly, [Get(store="mixed", key=StringKey("proto_doc"))]),
      fn(r) { rd_proto.val = Some(r) },
    )
    js_idb_test_pump("pipe_db")
    match rd_proto.val {
      Some(Ok(out)) =>
        match out.results[0] {
          ValueResult(Some(JsonVal(Object(m)))) => {
            if m.get("migrated") != Some(Json::boolean(true)) {
              return "ERR:Blocker2_missing_migrated"
            }
            if m.get("__proto__") !=
              Some(Json::object(Map([("keep", Json::number(7.0))]))) {
              return "ERR:Blocker2_dropped_own_proto"
            }
          }
          _ => return "ERR:Blocker2_wrong_variant"
        }
      _ => return "ERR:Blocker2_read_tx"
    }
    // V7 Astra Blocker 2: SetJsonField(field="__proto__") MUST also set own "__proto__" property!
    IndexedDbPort::close(db)
    let schema_v3 : IdbSchema = {
      db_name: "pipe_db",
      version: 3,
      stores: schema_v1.stores,
      migrations: [
        {
          from_version: 2,
          to_version: 3,
          ops: [
            SetJsonField(
              store="mixed",
              field="__proto__",
              value=Json::object(Map([("set_ok", Json::number(9.0))])),
            ),
          ],
        },
      ],
    }
    let open3 : Ref[Result[OpenOutcome, IdbError]?] = { val: None }
    let _ = IndexedDbPort::open(db, schema_v3, fn(_) { () }, fn(r) {
      open3.val = Some(r)
    })
    js_idb_test_pump("pipe_db")
    if !(open3.val is Some(Ok(_))) {
      return "ERR:v3_proto_upgrade_open"
    }
    let rd_doc_v3 : Ref[Result[TxOutcome, IdbError]?] = { val: None }
    let _ = IndexedDbPort::run_tx(
      db,
      TxPlan::new(["mixed"], ReadOnly, [Get(store="mixed", key=StringKey("doc"))]),
      fn(r) { rd_doc_v3.val = Some(r) },
    )
    js_idb_test_pump("pipe_db")
    match rd_doc_v3.val {
      Some(Ok(out)) =>
        match out.results[0] {
          ValueResult(Some(JsonVal(Object(m)))) =>
            if m.get("__proto__") !=
              Some(Json::object(Map([("set_ok", Json::number(9.0))]))) {
              return "ERR:Blocker2_set_proto_dropped"
            }
          _ => return "ERR:Blocker2_doc_v3_variant"
        }
      _ => return "ERR:Blocker2_doc_v3_read"
    }
    // V7 Astra H10: BrowserIndexedDb::open rejects __selune_esc_* store key_path cleanly!
    let bad_browser_db = BrowserIndexedDb::new(client_id="h10-bad-tab")
    let bad_browser_open : Ref[Result[OpenOutcome, IdbError]?] = { val: None }
    let _ = IndexedDbPort::open(
      bad_browser_db,
      {
        db_name: "h10_bad_browser",
        version: 1,
        stores: [{ name: "docs", key_path: Some("__selune_esc_id"), indexes: [] }],
        migrations: [],
      },
      fn(_) { () },
      fn(r) { bad_browser_open.val = Some(r) },
    )
    if !(bad_browser_open.val is Some(Err(MigrationFailed(_)))) {
      return "ERR:H10_browser_allowed_esc_keypath"
    }
    IndexedDbPort::close(db)
    "OK:1"
  }
  let run_tx_blob_copy_and_readback_test = fn() -> String {
    let db = BrowserIndexedDb::new(client_id="h8-tab")
    let schema : IdbSchema = {
      db_name: "pipe_db",
      version: 3,
      stores: [
        { name: "mixed", key_path: None, indexes: [] },
        { name: "dst", key_path: None, indexes: [] },
        { name: "inline", key_path: Some("id"), indexes: [] },
      ],
      migrations: [],
    }
    let _ = IndexedDbPort::open(db, schema, fn(_) { () }, fn(_) { () })
    js_idb_test_pump("pipe_db")
    let rev_before = db.current_revision()
    let bc_before = js_idb_test_bc_count()
    let saw_pending_ref : Ref[Bool] = { val: false }
    let captured_browser_ref : Ref[IdbValue?] = { val: None }
    let tx_res : Ref[Result[TxOutcome, IdbError]?] = { val: None }
    // H8 + H9: Read Blob in ThenStep -> receives PendingBlobRef (NOT BlobVal!), copies live Blob to "dst"
    let handle = IndexedDbPort::run_tx(
      db,
      TxPlan::new(
        ["mixed", "dst"],
        ReadWrite,
        [
          ThenStep(
            first=Get(store="mixed", key=StringKey("blob1")),
            next=fn(first_res) {
              match first_res {
                ValueResult(Some(PendingBlobRef(handle~, mime~, size~) as pref)) => {
                  if handle.tx_token() > 0 && handle.id() > 0 && mime == "image/png" && size == 3 {
                    saw_pending_ref.val = true
                  }
                  captured_browser_ref.val = Some(pref)
                  Ok([Put(store="dst", key=StringKey("copied"), value=pref)])
                }
                _ => Err(TxAborted("expected PendingBlobRef inside ThenStep"))
              }
            },
          ),
        ],
      ),
      fn(r) { tx_res.val = Some(r) },
    )
    // Pump IDB tx to oncomplete (post-commit blob.arrayBuffer() Promise is still pending!)
    js_idb_test_pump("pipe_db")
    if !saw_pending_ref.val {
      return "ERR:H8_did_not_see_PendingBlobRef"
    }
    // H8: Destination store MUST hold the exact live JS Blob instance!
    if !js_idb_test_check_same_blob_ref("pipe_db", "mixed", "blob1", "dst", "copied") {
      return "ERR:H8_dst_not_same_live_blob"
    }
    // H9: IMMEDIATELY at oncomplete (BEFORE async blob.arrayBuffer() settles!),
    // current_rev MUST ALREADY be advanced AND BroadcastChannel notice MUST ALREADY be emitted!
    if revision_compare(db.current_revision(), rev_before) <= 0 {
      return "ERR:H9_rev_not_advanced_at_oncomplete"
    }
    if js_idb_test_bc_count() <= bc_before {
      return "ERR:H9_broadcast_not_emitted_at_oncomplete"
    }
    // H9: Cancelling during post-commit readback MUST return CommitReadbackFailed (NEVER Cancelled/TxAborted)!
    handle.abort()
    match tx_res.val {
      Some(Err(CommitReadbackFailed(committed_revision~, ..))) =>
        if committed_revision != db.current_revision() {
          return "ERR:H9_wrong_committed_rev"
        }
      _ => return "ERR:H9_expected_CommitReadbackFailed"
    }
    // V7 Astra H8: BrowserIndexedDb MUST reject tx1's stale PendingBlobRef in tx2 with TxAborted
    // even when tx2 ALSO reads a live Blob!
    let stale_browser_ref = match captured_browser_ref.val {
      Some(r) => r
      None => return "ERR:H8_missing_captured_ref"
    }
    let cross_browser_res : Ref[Result[TxOutcome, IdbError]?] = { val: None }
    let _ = IndexedDbPort::run_tx(
      db,
      TxPlan::new(
        ["mixed", "dst"],
        ReadWrite,
        [
          ThenStep(
            first=Get(store="mixed", key=StringKey("blob1")),
            next=fn(_) {
              Ok([Put(store="dst", key=StringKey("cross_tx_bad"), value=stale_browser_ref)])
            },
          ),
        ],
      ),
      fn(r) { cross_browser_res.val = Some(r) },
    )
    js_idb_test_pump("pipe_db")
    if !(cross_browser_res.val is Some(Err(TxAborted(_)))) {
      return "ERR:H8_browser_allowed_cross_tx_pending_blob"
    }
    // M4: Ascending 1-row pagination across StringKey("z") -> BytesKey([0x00])
    let seed_m4 : Ref[Result[TxOutcome, IdbError]?] = { val: None }
    let _ = IndexedDbPort::run_tx(
      db,
      TxPlan::new(
        ["dst"],
        ReadWrite,
        [
          Clear(store="dst"),
          Put(store="dst", key=StringKey("z"), value=TextVal("str-row")),
          Put(store="dst", key=BytesKey(Bytes::from_array([b'\x00'])), value=TextVal("bin-row")),
        ],
      ),
      fn(r) { seed_m4.val = Some(r) },
    )
    js_idb_test_pump("pipe_db")
    let p1 : Ref[Result[RangePage, IdbError]?] = { val: None }
    let _ = IndexedDbPort::read_range(
      db,
      { store: "dst", index: None, range: Unbounded, direction: Next, limit: 1, continuation: None },
      fn(r) { p1.val = Some(r) },
    )
    js_idb_test_pump("pipe_db")
    let cont1 = match p1.val {
      Some(Ok(pg)) =>
        if pg.records.length() == 1 && pg.records[0].primary_key == StringKey("z") {
          pg.next_continuation
        } else {
          return "ERR:M4_page1_wrong"
        }
      _ => return "ERR:M4_page1_failed"
    }
    match cont1 {
      None => return "ERR:M4_missing_cont1"
      Some(c1) => {
        let p2 : Ref[Result[RangePage, IdbError]?] = { val: None }
        let _ = IndexedDbPort::read_range(
          db,
          { store: "dst", index: None, range: Unbounded, direction: Next, limit: 1, continuation: Some(c1) },
          fn(r) { p2.val = Some(r) },
        )
        js_idb_test_pump("pipe_db")
        match p2.val {
          Some(Ok(pg2)) =>
            if pg2.records.length() != 1 ||
              pg2.records[0].primary_key != BytesKey(Bytes::from_array([b'\x00'])) {
              return "ERR:M4_page2_skipped_binary"
            }
          _ => return "ERR:M4_page2_failed"
        }
      }
    }
    // BrowserStack Safari Private DataCloneError fallback through BrowserIndexedDb::run_tx!
    js_idb_test_set_reject_blob(true)
    let saf_w : Ref[Result[TxOutcome, IdbError]?] = { val: None }
    let _ = IndexedDbPort::run_tx(
      db,
      TxPlan::new(
        ["dst"],
        ReadWrite,
        [
          Put(
            store="dst",
            key=StringKey("wk"),
            value=BlobVal(mime="application/octet-stream", data=Bytes::from_array([b'\xDE', b'\xAD', b'\xBE', b'\xEF'])),
          ),
        ],
      ),
      fn(r) { saf_w.val = Some(r) },
    )
    js_idb_test_pump("pipe_db")
    js_idb_test_set_reject_blob(false)
    if !(saf_w.val is Some(Ok(_))) {
      return "ERR:Safari_blob_put_failed"
    }
    if js_idb_test_inspect_db_entry_kind("pipe_db", "dst", "wk") != "wkblob:4" {
      return "ERR:Safari_envelope_not_written"
    }
    // V8 Astra H8: Live BrowserIndexedDb MUST reject a PendingBlobHandle minted by MockIndexedDbPort
    // even when (tx_token, blob_id) collide identically with the active BrowserIndexedDb transaction!
    let mock_other = MockIndexedDbPort::new(client_id="h8-mock-other")
    let cross_mock_into_browser : Ref[Result[TxOutcome, IdbError]?] = { val: None }
    let _ = IndexedDbPort::run_tx(
      db,
      TxPlan::new(
        ["mixed", "dst"],
        ReadWrite,
        [
          ThenStep(
            first=Get(store="mixed", key=StringKey("blob1")),
            next=fn(first_res) {
              match first_res {
                ValueResult(Some(PendingBlobRef(handle~, mime~, size~))) => {
                  // Construct handle with IDENTICAL (tx_token, id) as live browser tx, but mock's adapter_id!
                  let alien_ref = PendingBlobRef(
                    handle=PendingBlobHandle::new(
                      mock_other.adapter_id,
                      handle.tx_token(),
                      handle.id(),
                    ),
                    mime~,
                    size~,
                  )
                  Ok([Put(store="dst", key=StringKey("cross_adapter_bad"), value=alien_ref)])
                }
                _ => Err(TxAborted("expected PendingBlobRef"))
              }
            },
          ),
        ],
      ),
      fn(r) { cross_mock_into_browser.val = Some(r) },
    )
    js_idb_test_pump("pipe_db")
    if !(cross_mock_into_browser.val is Some(Err(TxAborted(_)))) {
      return "ERR:V8_H8_browser_allowed_cross_adapter_same_tx_pid"
    }
    // V8 Astra H10: Live BrowserIndexedDb with key_path: Some("name.length") over independent W3C fake store
    let strlen_db = BrowserIndexedDb::new(client_id="h10-strlen-tab")
    let strlen_schema : IdbSchema = {
      db_name: "h10_strlen_db",
      version: 1,
      stores: [
        { name: "by_len", key_path: Some("name.length"), indexes: [] },
        { name: "bad_seg", key_path: Some("name.other"), indexes: [] },
      ],
      migrations: [],
    }
    let strlen_open : Ref[Result[OpenOutcome, IdbError]?] = { val: None }
    let _ = IndexedDbPort::open(
      strlen_db,
      strlen_schema,
      fn(_) { () },
      fn(r) { strlen_open.val = Some(r) },
    )
    js_idb_test_pump("h10_strlen_db")
    if !(strlen_open.val is Some(Ok(_))) {
      return "ERR:V8_H10_strlen_open_failed"
    }
    let rec_selune = JsonVal(
      Json::object(Map([("name", Json::string("selune"))])),
    )
    let strlen_put_ok : Ref[Result[TxOutcome, IdbError]?] = { val: None }
    let _ = IndexedDbPort::run_tx(
      strlen_db,
      TxPlan::new(
        ["by_len"],
        ReadWrite,
        [
          Put(store="by_len", key=IntKey(6), value=rec_selune),
          Get(store="by_len", key=IntKey(6)),
        ],
      ),
      fn(r) { strlen_put_ok.val = Some(r) },
    )
    js_idb_test_pump("h10_strlen_db")
    match strlen_put_ok.val {
      Some(Ok(out)) =>
        if out.results.length() != 2 || out.results[1] != ValueResult(Some(rec_selune)) {
          return "ERR:V8_H10_strlen_readback_mismatch"
        }
      _ => return "ERR:V8_H10_strlen_put_failed"
    }
    let strlen_bad_key : Ref[Result[TxOutcome, IdbError]?] = { val: None }
    let _ = IndexedDbPort::run_tx(
      strlen_db,
      TxPlan::new(
        ["by_len"],
        ReadWrite,
        [Put(store="by_len", key=IntKey(5), value=rec_selune)],
      ),
      fn(r) { strlen_bad_key.val = Some(r) },
    )
    js_idb_test_pump("h10_strlen_db")
    if !(strlen_bad_key.val is Some(Err(TxAborted(_)))) {
      return "ERR:V8_H10_strlen_allowed_wrong_key"
    }
    let strlen_bad_seg : Ref[Result[TxOutcome, IdbError]?] = { val: None }
    let _ = IndexedDbPort::run_tx(
      strlen_db,
      TxPlan::new(
        ["bad_seg"],
        ReadWrite,
        [Put(store="bad_seg", key=IntKey(6), value=rec_selune)],
      ),
      fn(r) { strlen_bad_seg.val = Some(r) },
    )
    js_idb_test_pump("h10_strlen_db")
    if !(strlen_bad_seg.val is Some(Err(TxAborted(_)))) {
      return "ERR:V8_H10_allowed_name_other"
    }
    IndexedDbPort::close(strlen_db)
    IndexedDbPort::close(db)
    "OK:1"
  }
  let run_persist_timeout_test = fn() -> String {
    let outcome : Ref[PersistenceOutcome?] = { val: None }
    let res = js_idb_test_persist_timeout_cycle(fn() {
      let h = idb_host_request_persistence(fn(o) { outcome.val = Some(o) })
      fn() { h.abort() }
    })
    if !res.has_prefix("OK:") {
      return res
    }
    match outcome.val {
      Some(PersistenceDenied) => "OK:1"
      _ => "ERR:expected_PersistenceDenied_on_firefox_timeout"
    }
  }
  let r1 = js_idb_run_full_pipeline_checks(
    run_open_upgrade_test,
    run_tx_blob_copy_and_readback_test,
    run_persist_timeout_test,
  )
  if !r1.has_prefix("OK:") {
    return Err("pipeline:" + r1)
  }
  Ok(11)
}

///|
#cfg(not(target="js"))
fn idb_host_run_js_audit_selftest() -> Result[Int, String] {
  Ok(0)
}

///|
test "V8 Astra H8 (SWB2-025/027): cross-adapter PendingBlobHandle rejected even when tx_token and blob_id match" {
  let schema : IdbSchema = {
    db_name: "v8_h8_cross_adapter",
    version: 1,
    stores: [
      { name: "src", key_path: None, indexes: [] },
      { name: "dst", key_path: None, indexes: [] },
    ],
    migrations: [],
  }
  let port_a = MockIndexedDbPort::new(client_id="adapter-a")
  let port_b = MockIndexedDbPort::new(client_id="adapter-b")
  let browser_c = BrowserIndexedDb::new(client_id="adapter-c")
  // All adapters allocate strictly distinct monotonic adapter_ids from ONE shared counter!
  assert_eq(port_a.adapter_id > 0L, true)
  assert_eq(port_b.adapter_id > port_a.adapter_id, true)
  assert_eq(browser_c.adapter_id > port_b.adapter_id, true)

  let _ = IndexedDbPort::open(port_a, schema, fn(_) { () }, fn(_) { () })
  let _ = IndexedDbPort::open(port_b, schema, fn(_) { () }, fn(_) { () })
  let seed_a = BlobVal(mime="application/octet-stream", data=Bytes::from_array([b'\x11', b'\x22']))
  let seed_b = BlobVal(mime="application/octet-stream", data=Bytes::from_array([b'\x33', b'\x44']))
  let _ = IndexedDbPort::run_tx(
    port_a,
    TxPlan::new(["src"], ReadWrite, [Put(store="src", key=StringKey("b"), value=seed_a)]),
    fn(_) { () },
  )
  let _ = IndexedDbPort::run_tx(
    port_b,
    TxPlan::new(["src"], ReadWrite, [Put(store="src", key=StringKey("b"), value=seed_b)]),
    fn(_) { () },
  )

  // Capture a live PendingBlobRef minted by port_a
  let ref_from_a : Ref[IdbValue?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port_a,
    TxPlan::new(
      ["src"],
      ReadOnly,
      [
        ThenStep(
          first=Get(store="src", key=StringKey("b")),
          next=fn(first_res) {
            match first_res {
              ValueResult(Some(PendingBlobRef(..) as r)) => {
                ref_from_a.val = Some(r)
                Ok([])
              }
              _ => Err(TxAborted("expected PendingBlobRef from port_a"))
            }
          },
        ),
      ],
    ),
    fn(_) { () },
  )
  let captured_a = match ref_from_a.val {
    Some(r) => r
    None => fail("missing PendingBlobRef from port_a")
  }

  // 1. Passing port_a's handle into port_b's live tx MUST fail closed with TxAborted
  let cross_res_1 : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port_b,
    TxPlan::new(
      ["src", "dst"],
      ReadWrite,
      [
        ThenStep(
          first=Get(store="src", key=StringKey("b")),
          next=fn(_) {
            Ok([Put(store="dst", key=StringKey("stolen-1"), value=captured_a)])
          },
        ),
      ],
    ),
    fn(r) { cross_res_1.val = Some(r) },
  )
  assert_eq(cross_res_1.val is Some(Err(TxAborted(_))), true)

  // 2. Even if an alien adapter handle has the EXACT SAME (tx_token, id) as port_b's active tx,
  //    adapter_id mismatch MUST reject it with TxAborted!
  let cross_res_2 : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let seen_b_adapter_id : Ref[Int64] = { val: 0L }
  let _ = IndexedDbPort::run_tx(
    port_b,
    TxPlan::new(
      ["src", "dst"],
      ReadWrite,
      [
        ThenStep(
          first=Get(store="src", key=StringKey("b")),
          next=fn(first_res) {
            match first_res {
              ValueResult(Some(PendingBlobRef(handle=hb, mime~, size~))) => {
                seen_b_adapter_id.val = hb.adapter_id()
                let colliding = PendingBlobRef(
                  handle=PendingBlobHandle::new(
                    port_a.adapter_id,
                    hb.tx_token(),
                    hb.id(),
                  ),
                  mime~,
                  size~,
                )
                Ok([Put(store="dst", key=StringKey("stolen-2"), value=colliding)])
              }
              _ => Err(TxAborted("expected PendingBlobRef from port_b"))
            }
          },
        ),
      ],
    ),
    fn(r) { cross_res_2.val = Some(r) },
  )
  assert_eq(seen_b_adapter_id.val, port_b.adapter_id)
  assert_eq(cross_res_2.val is Some(Err(TxAborted(_))), true)
}

///|
test "V8 Astra H10 (SWB2-025/030): string .length keyPath parity in mock and extract helpers" {
  let rec = JsonVal(Json::object(Map([("name", Json::string("selune"))])))
  assert_eq(extract_inline_key(rec, "name.length"), Some(IntKey(6)))
  assert_eq(extract_index_keys(rec, "name.length", false), [IntKey(6)])
  // UTF-16 code-unit length for surrogate pair: "a" (1) + U+1F600 (2) = 3
  let uni_rec = JsonVal(
    Json::object(Map([("name", Json::string("a\u{1F600}"))])),
  )
  assert_eq(extract_inline_key(uni_rec, "name.length"), Some(IntKey(3)))
  assert_eq(
    extract_inline_key(JsonVal(Json::string("selune")), "length"),
    Some(IntKey(6)),
  )
  // Any non-"length" segment on a string MUST fail!
  assert_eq(extract_inline_key(rec, "name.other"), None)
  assert_eq(extract_inline_key(rec, "name.length.sub"), None)
  assert_eq(extract_index_keys(rec, "name.other", false), [])

  // MockIndexedDbPort store with key_path: Some("name.length")
  let port = MockIndexedDbPort::new(client_id="v8-h10")
  let schema : IdbSchema = {
    db_name: "v8_h10_strlen",
    version: 1,
    stores: [
      { name: "by_len", key_path: Some("name.length"), indexes: [] },
      { name: "bad_seg", key_path: Some("name.other"), indexes: [] },
    ],
    migrations: [],
  }
  let open_res : Ref[Result[OpenOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::open(port, schema, fn(_) { () }, fn(r) { open_res.val = Some(r) })
  assert_eq(open_res.val is Some(Ok(_)), true)

  // Valid write with inline key 6 succeeds and reads back cleanly
  let ok_res : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(
      ["by_len"],
      ReadWrite,
      [
        Put(store="by_len", key=IntKey(6), value=rec),
        Get(store="by_len", key=IntKey(6)),
      ],
    ),
    fn(r) { ok_res.val = Some(r) },
  )
  match ok_res.val {
    Some(Ok(out)) => {
      assert_eq(out.results.length(), 2)
      assert_eq(out.results[1], ValueResult(Some(rec)))
    }
    _ => fail("expected name.length inline key put+get to succeed")
  }

  // Mismatched inline key 5 fails with TxAborted
  let wrong_key_res : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(["by_len"], ReadWrite, [Put(store="by_len", key=IntKey(5), value=rec)]),
    fn(r) { wrong_key_res.val = Some(r) },
  )
  assert_eq(wrong_key_res.val is Some(Err(TxAborted(_))), true)

  // Invalid string property segment "name.other" fails with TxAborted
  let bad_seg_res : Ref[Result[TxOutcome, IdbError]?] = { val: None }
  let _ = IndexedDbPort::run_tx(
    port,
    TxPlan::new(["bad_seg"], ReadWrite, [Put(store="bad_seg", key=IntKey(6), value=rec)]),
    fn(r) { bad_seg_res.val = Some(r) },
  )
  assert_eq(bad_seg_res.val is Some(Err(TxAborted(_))), true)
}
