// Non-native (wasm / wasm-gc / js) FileJournalSink fail-closed test.

///|
test "non-native targets: FileJournalSink::open fails closed with native_filesystem_unavailable" {
  assert_false(FileJournalSink::is_native_supported())
  let mut denied = false
  try {
    let _ = FileJournalSink::open("/tmp/selune-v030-custody-nonnative")
  } catch {
    CustodyRejected(code~, reason~, ..) =>
      denied = code == @crypto_types.ForbiddenCapability &&
        reason == "native_filesystem_unavailable"
    _ => ()
  }
  assert_true(denied)
}
