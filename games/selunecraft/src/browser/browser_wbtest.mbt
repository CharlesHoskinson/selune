///|
test "MockStorage enforces quota, fault injection, hooks, and deterministic key sorting" {
  let store = MockStorage::new(quota_bytes=64)
  assert_true(store.set_item("b", "hello"))
  assert_true(store.set_item("a", "world"))
  assert_eq(store.keys(), ["a", "b"])
  assert_eq(store.get_item("a"), Some("world"))
  // Exceeding 64-byte quota rejects write without mutating prior entries
  assert_false(
    store.set_item(
      "c", "012345678901234567890123456789012345678901234567890123456789",
    ),
  )
  assert_eq(store.get_item("c"), None)
  assert_eq(store.get_item("a"), Some("world"))
  store.fault = QuotaExceeded
  assert_false(store.set_item("d", "x"))
  store.fault = NoFault
  // Interleaving hook fires on successful set_item
  let seen : Array[String] = []
  store.on_set_hook = Some(fn(m, k, _v) {
    m.on_set_hook = None
    seen.push(k)
  })
  assert_true(store.set_item("k", "v"))
  assert_eq(seen, ["k"])
  assert_true(store.remove_item("k"))
  assert_true(store.remove_item("b"))
  assert_eq(store.keys(), ["a"])
  assert_eq(html_escape("<script>&\"'"), "&lt;script&gt;&amp;&quot;&#39;")
  assert_true(is_input_tag_name("input"))
  assert_true(is_input_tag_name("TEXTAREA"))
  assert_true(is_input_tag_name("Select"))
  assert_false(is_input_tag_name("BUTTON"))
  assert_false(is_input_tag_name(""))
  assert_eq(parse_json_string_array("[\"z\",\"a\"]"), ["a", "z"])
  assert_true(has_class_token("foo hidden bar", "hidden"))
  assert_false(has_class_token("foo hidden-x bar", "hidden"))
  assert_eq(toggle_class_token("foo bar", "hidden", true), ("foo bar hidden", true))
  assert_eq(toggle_class_token("foo hidden bar", "hidden", true), ("foo hidden bar", false))
  assert_eq(toggle_class_token("foo hidden bar", "hidden", false), ("foo bar", true))
  assert_eq(toggle_class_token("foo bar", "hidden", false), ("foo bar", false))
  // Verify with_web_lock executes synchronously on non-browser targets
  let lock_ran : Ref[Bool] = { val: false }
  with_web_lock("selunecraft:test", fn() { lock_ran.val = true })
  assert_true(lock_ran.val)
  // Verify extended removable-handle and host-glue stubs stay deterministic off-browser
  assert_eq(active_dom_listener_count(), 0)
  assert_eq(active_win_interval_count(), 0)
  assert_eq(active_element_id(), "")
  assert_false(active_element_is_editable())
  assert_false(
    trigger_bytes_download(
      "test.slnbk",
      "application/octet-stream",
      Bytes::make(0, b'\x00'),
    ),
  )
  assert_eq(win_on_focus_handle(fn() { () }), 0)
  assert_eq(doc_on_visibility_change_handle(fn(_) { () }), 0)
  assert_eq(win_on_keydown_handle(true, fn(_, _, _, _, _, _, _, _) { 0 }), 0)
  assert_eq(win_set_interval_handle(1000, fn() { () }), 0)
  remove_dom_listener(0)
  clear_win_interval(0)
  assert_false(host_is_playing())
  assert_false(host_is_session_active())
  assert_false(host_is_container_open())
}
