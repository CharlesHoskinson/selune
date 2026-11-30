///|
/// Non-native target stub (`wasm`, `wasm-gc`, `js`) for native SQLite WAL capability detection.

///|
/// Report whether the real native SQLite WAL + FULL adapter is compiled in this target.
pub fn native_sqlite_wal_available() -> Bool {
  false
}
