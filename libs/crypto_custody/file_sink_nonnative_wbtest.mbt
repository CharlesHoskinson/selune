// Non-native (wasm / wasm-gc / js) fail-closed tests for FileJournalSink and unseeded providers.

///|
test "non-native targets: FileJournalSink::open and unseeded new_software fail closed" {
  assert_false(FileJournalSink::is_native_supported())
  let mut fs_denied = false
  try {
    let _ = FileJournalSink::open("/tmp/selune-v030-custody-nonnative")
  } catch {
    CustodyRejected(code~, reason~, ..) =>
      fs_denied = code == @crypto_types.ForbiddenCapability &&
        reason == "native_filesystem_unavailable"
    _ => ()
  }
  assert_true(fs_denied)

  // Non-native targets have no OS CSPRNG so unseeded new_software MUST fail closed!
  let mut unseeded_denied = false
  try {
    let _ = KeyProvider::new_software(
      "nonnative-prov",
      "s",
      MemoryJournalSink::new(),
    )
  } catch {
    CustodyRejected(code~, reason~, ..) =>
      unseeded_denied = code == @crypto_types.ForbiddenCapability &&
        reason == "missing_journal_auth_seed"
    _ => ()
  }
  assert_true(unseeded_denied)
}
