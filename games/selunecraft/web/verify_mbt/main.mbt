///|
/// Pure MoonBit 1.0 RC1 (`--target js`) CLI entrypoint for SelûneCraft v2 web & launcher verification.
fn main {
  let ok = run_all_checks()
  if ok {
    println("\nALL SELUNECRAFT v2 PURE-MOONBIT WEB & LAUNCHER CHECKS PASSED!")
  } else {
    println("\nSELUNECRAFT v2 VERIFICATION FAILED!")
    js_exit(1)
  }
}
