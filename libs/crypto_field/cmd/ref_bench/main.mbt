///|
/// 100,000 passes over the same 79 canonical coordinates; one checksum output.
fn main {
  let inputs : Array[@field.Fp79] = []
  for x = 0; x < 79; x = x + 1 {
    inputs.push(@field.Fp79::from_int_checked(x).unwrap())
  }
  let mut checksum = 0
  for _round = 0; _round < 100000; _round = _round + 1 {
    for fp in inputs {
      checksum = checksum + @field.fp79_to_fn67(fp).to_int()
    }
  }
  println(checksum.to_string())
}
