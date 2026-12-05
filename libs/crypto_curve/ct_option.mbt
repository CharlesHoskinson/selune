///|
/// Constant-time optional value (`D11`): carries an explicit 64-bit presence mask
/// (`0UL` for None, `0xFFFF_FFFF_FFFF_FFFFUL` for Some) alongside a valid payload `val : T`.
///
/// Operations on `CtOption[T]` (`map`, `is_some_mask`, `is_some_choice`, `ct_unwrap_or`)
/// perform zero secret-dependent branches on the presence bit.
pub struct CtOption[T] {
  priv is_some_mask : UInt64
  priv val : T
}

///|
/// Construct a `CtOption[T]` from a payload and a constant-time `@core.Choice`.
pub fn[T] CtOption::new(val : T, choice : @core.Choice) -> CtOption[T] {
  { is_some_mask: choice.mask_u64(), val }
}

///|
/// Construct a `CtOption[T]` from a payload and a 64-bit presence mask.
/// Branchlessly normalizes any non-zero mask to `0xFFFF_FFFF_FFFF_FFFFUL` and `0UL` to `0UL`.
pub fn[T] CtOption::from_mask(val : T, mask : UInt64) -> CtOption[T] {
  let nonzero_bit = (mask | (0UL - mask)) >> 63
  { is_some_mask: 0UL - nonzero_bit, val }
}

///|
/// Return the raw constant-time presence mask (`0UL` or `0xFFFF_FFFF_FFFF_FFFFUL`).
pub fn[T] CtOption::is_some_mask(self : CtOption[T]) -> UInt64 {
  self.is_some_mask
}

///|
/// Return the presence bit as a branchless `@core.Choice`.
pub fn[T] CtOption::is_some_choice(self : CtOption[T]) -> @core.Choice {
  @core.Choice::from_bit(self.is_some_mask & 1UL)
}

///|
/// Convert the presence mask to a `Bool` at an explicit public control boundary.
pub fn[T] CtOption::is_some(self : CtOption[T]) -> Bool {
  self.is_some_mask != 0UL
}

///|
/// Unwrap the payload or return `default` at a public control boundary.
/// For branchless selection on secret paths, use `ct_unwrap_or` with a CT selector.
pub fn[T] CtOption::unwrap_or(self : CtOption[T], default : T) -> T {
  if self.is_some_mask != 0UL {
    self.val
  } else {
    default
  }
}

///|
/// Branchless constant-time unwrap using an explicit CT selector `select(is_some, val, default)`.
pub fn[T] CtOption::ct_unwrap_or(
  self : CtOption[T],
  default : T,
  select : (@core.Choice, T, T) -> T,
) -> T {
  select(self.is_some_choice(), self.val, default)
}

///|
/// Map a function unconditionally over the payload, preserving the constant-time presence mask
/// with zero branch on `is_some_mask`.
pub fn[T, U] CtOption::map(self : CtOption[T], f : (T) -> U) -> CtOption[U] {
  { is_some_mask: self.is_some_mask, val: f(self.val) }
}

///|
/// Convert to standard `Option[T]` at an explicit public control boundary.
pub fn[T] CtOption::to_option(self : CtOption[T]) -> T? {
  if self.is_some_mask != 0UL {
    Some(self.val)
  } else {
    None
  }
}
