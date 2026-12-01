# Primary Source: GitHub Issue `moonbitlang/moonbit-docs#1384`

- **URL:** https://github.com/moonbitlang/moonbit-docs/issues/1384
- **Retrieved via:** `gh api`

## moonc prove: support unsigned bitwise operators (&, |, ^, <<, >>, lnot) in contracted function bodies

- **State:** open
- **Created:** 2026-12-01T04:52:09Z

## Summary

`moonc prove` rejects standard unsigned bitwise operators (`&`, `|`, `^`, `>>`, `<<`, and `.lnot()`) inside contracted function bodies with `Error: [4207]` (`unresolved method calls are not supported in contracted function bodies` / `unsupported expression in contracted function body` / `unsupported primitive operator in contracted function body`).

In cryptographic and systems code (e.g., constant-time 256-bit/512-bit limb arithmetic, limb splitting, branchless mask-and-select, and wide-multiply carries), bitwise masking and shifting on `UInt` / `UInt64` are fundamental. Today, authors must maintain separate division/modulo-based proof kernels alongside the shipped bitwise constant-time routines and bridge them via differential tests rather than proving the shipped constant-time routines directly.

## Reproduction

`moon.mod`:
```
name = "repro/prove_bitwise"
version = "0.1.0"
```

`moon.pkg`:
```
proof_enabled = true
```

`repro.mbt`:
```moonbit
///|
/// Low 32-bit limb extraction via bitwise AND.
pub fn low32(x : UInt64) -> UInt64 where {
  proof_ensure: result => result <= 0xFFFFFFFFUL,
} {
  x & 0xFFFFFFFFUL
}

///|
/// High 32-bit limb extraction via logical right shift.
pub fn high32(x : UInt64) -> UInt64 where {
  proof_ensure: result => result <= 0xFFFFFFFFUL,
} {
  x >> 32
}

///|
/// Constant-time branchless select via bitwise mask (`mask` is 0 or all-ones).
pub fn ct_select_u64(mask : UInt64, a : UInt64, b : UInt64) -> UInt64 where {
  proof_require: mask == 0UL || mask == 0xFFFFFFFFFFFFFFFFUL,
  proof_ensure: result => (mask == 0UL && result == b) ||
    (mask == 0xFFFFFFFFFFFFFFFFUL && result == a),
} {
  (a & mask) | (b & mask.lnot())
}
```

Run `moon check` (succeeds cleanly), then `moon prove`.

## Expected Behavior

`moonc prove` lowers fixed-width unsigned bitwise operators (`&`, `|`, `^`, `<<`, `>>`, `.lnot()`) on `UInt` / `UInt64` (and signed `Int` / `Int64` where well-defined, especially under the machine-int prelude) to WhyML bitvector or bounded-integer semantics so contracts over constant-time limb masking, shifting, and branchless selection can be proved directly.

## Actual Behavior

```text
Error: [4207]
  x & 0xFFFFFFFFUL
  unresolved method calls are not supported in contracted function bodies
  unsupported expression in contracted function body

Error: [4207]
  x >> 32
  unresolved method calls are not supported in contracted function bodies
  unsupported expression in contracted function body

Error: [4207]
  (a & mask) | (b & mask.lnot())
  unresolved method calls are not supported in contracted function bodies
  unsupported expression in contracted function body
  unsupported primitive operator in contracted function body
```

## Workaround

Split proof kernels into pure arithmetic equivalents (using division/modulo or explicit range-guarded limb arithmetic without `&`, `|`, `>>`, or `.lnot()`) and verify equivalence against the shipped constant-time bitwise implementation via differential testing.

## Environment

- OS: Linux (Arch Linux ARM), aarch64
- `moon 0.1.20261126 (ccd306a 2026-11-26)`
- `moonc v1.0.0-rc1+3c0520448 (2026-11-26)`
- Z3 version 5.3.3 - 64 bit - build hashcode 430d19e697e2ec9bad79ff210d41b4a7a5fcfa3e

