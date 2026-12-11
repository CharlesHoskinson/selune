///|
/// 100,000 passes over the same 79 canonical coordinates; one checksum output.
fn main {
  let inputs : Array[UInt64] = []
  for x = 0; x < 79; x = x + 1 {
    inputs.push(x.to_uint64())
  }
  let mut checksum = 0UL
  for _round = 0; _round < 100000; _round = _round + 1 {
    for x in inputs {
      checksum = checksum + x % 67UL
    }
  }
  println(checksum.to_string())
}
