///|
/// Portable (`wasm`, `wasm-gc`, `js`) chunked crypto evaluator for
/// `hoskinson/silverfire_mt_crypto`, delegating directly to the pure-MoonBit
/// Montgomery batch inversion and exact per-index evaluators.

///|
fn eval_chunk_crypto_accel(
  op : @mt.MtOpKind,
  items : Array[Bytes],
  _flags : Int,
) -> Array[(Int, Bytes)] {
  eval_chunk_crypto_portable(op, items)
}
