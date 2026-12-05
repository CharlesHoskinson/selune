///|
/// 100,000 passes over the same 79 canonical coordinates; one checksum output.
fn main {
  let mut checksum = 0
  for _round = 0; _round < 100000; _round = _round + 1 {
    for x = 0; x < 79; x = x + 1 {
      let fp = @field.Fp79::from_int_checked(x).unwrap()
      checksum = checksum + @field.fp79_to_fn67(fp).to_int()
    }
  }
  println(checksum.to_string())
}
