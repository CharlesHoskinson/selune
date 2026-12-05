///|
/// Emit every canonical Fp79 -> Fn67 crossing as one decimal value per line.
fn main {
  for i = 0; i < 79; i = i + 1 {
    let x = @field.Fp79::from_int_checked(i).unwrap()
    println(@field.fp79_to_fn67(x).to_int().to_string())
  }
}
