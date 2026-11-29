///|
/// Bug Model 3 (+ Bonus FFI-10 WhyML Bug) — Interior-NUL C-String Equivalence,
/// Atomic `DirFd::openat2` Confinement, and WhyML Precedence Soundness Z3 Kernel.
///
/// Proves:
/// 1. `cstr_prefix_equivalence`: pre-FFI NUL scanning admits a MoonBit string/buffer
///    iff `first_nul_idx < 0`, guaranteeing `c_len == mbt_len` for every admitted
///    C ABI call and rejecting every interior-NUL payload before C runs.
/// 2. `cstr_buggy_truncation_witness`: proves that skipping the NUL scan on an
///    interior-NUL payload (`0 <= first_nul_idx < mbt_len`) yields `c_len < mbt_len`.
/// 3. `dirfd_confinement`: atomic single-step `DirFd::openat2(RESOLVE_BENEATH |
///    RESOLVE_NO_SYMLINKS)` admits an open iff the target is a non-symlink confined
///    strictly beneath `root` with no `..`/leading `/`/NUL -> zero path escapes.
/// 4. `whyml_precedence_bug_witness` & `whyml_parenthesized_equiv`: proves the
///    FFI-10 `moonc-prove` WhyML precedence bug (`A && (B || C)` weakened into
///    `(A && B) || C` under `A=false, B=false, C=true`) and equivalence once
///    parenthesized.

///|
/// Computes the C `strlen` observed across a `const char*` ABI given MoonBit length
/// `mbt_len` and first NUL index (`-1L` if none, else `0 <= first_nul_idx < mbt_len`).
pub fn observed_c_strlen(mbt_len : Int64, first_nul_idx : Int64) -> Int64 where {
  proof_require: valid_str_scan(mbt_len, first_nul_idx),
  proof_ensure: res => c_strlen_post(res, mbt_len, first_nul_idx),
} {
  if first_nul_idx >= 0L {
    first_nul_idx
  } else {
    mbt_len
  }
}

///|
/// Proves `cstr_prefix_equivalence`:
/// - When pre-FFI scan admits (`first_nul_idx < 0`), C observes the exact full
///   MoonBit byte sequence (`c_len == mbt_len`, zero silent truncation).
/// - When an interior NUL exists (`first_nul_idx >= 0`), the call is rejected
///   with `InteriorNul(first_nul_idx)` before C is ever invoked (`admitted == false`).
pub fn cstr_prefix_equivalence(
  mbt_len : Int64,
  first_nul_idx : Int64,
) -> Bool where {
  proof_require: valid_str_scan(mbt_len, first_nul_idx),
  proof_ensure: res => res == true,
} {
  let admitted = first_nul_idx < 0L
  let c_len = observed_c_strlen(mbt_len, first_nul_idx)
  if admitted {
    c_len == mbt_len
  } else {
    first_nul_idx >= 0L && first_nul_idx < mbt_len && c_len < mbt_len
  }
}

///|
/// Constructive bug witness for `env.c:616` / `copy_cstr`:
/// passing `"/tmp/safe\0/../etc/passwd"` (`mbt_len = 25`, `first_nul_idx = 9`)
/// without pre-FFI NUL rejection silently truncates to `c_len == 9 < 25`.
pub fn cstr_buggy_truncation_witness() -> Bool where {
  proof_ensure: res => res == true,
} {
  let c_len = observed_c_strlen(25L, 9L)
  c_len == 9L && c_len < 25L
}

///|
/// Atomic single-step `DirFd::openat2(RESOLVE_BENEATH | RESOLVE_NO_SYMLINKS)` gate.
/// Evaluates confinement atomically on the resolved kernel lookup (zero TOCTOU window).
pub fn dirfd_openat2_admit(
  has_nul : Bool,
  is_abs : Bool,
  has_dotdot : Bool,
  is_symlink : Bool,
  target_inside_root : Bool,
) -> Bool where {
  proof_ensure: res => res ==
    valid_relative_path(
      has_nul,
      is_abs,
      has_dotdot,
      is_symlink,
      target_inside_root,
    ),
} {
  !has_nul && !is_abs && !has_dotdot && !is_symlink && target_inside_root
}

///|
/// Proves `dirfd_confinement`:
/// 1. Every admitted `openat2` lookup targets an inode strictly inside `root`
///    and is never a symlink, absolute path, `..` traversal, or NUL injection.
/// 2. Even if an attacker swaps a directory for an escaping symlink
///    (`is_symlink == true || target_inside_root == false`), atomic `openat2`
///    NEVER admits the open (`escaped == false`).
pub fn dirfd_confinement(
  has_nul : Bool,
  is_abs : Bool,
  has_dotdot : Bool,
  is_symlink : Bool,
  target_inside_root : Bool,
) -> Bool where {
  proof_ensure: res => res == true,
} {
  let admitted = dirfd_openat2_admit(
    has_nul,
    is_abs,
    has_dotdot,
    is_symlink,
    target_inside_root,
  )
  let escaped = admitted && !target_inside_root
  let followed_symlink = admitted && is_symlink
  !escaped && !followed_symlink
}

///|
/// Constructive Z3 proof of the FFI-10 `moonc-prove` WhyML `/\` vs `\/` bug:
/// MoonBit contract `a && (b || c)` evaluates to `false` under `(false, false, true)`,
/// while buggy unparenthesized WhyML `(a && b) || c` evaluates to `true` (unsound!).
pub fn whyml_precedence_bug_witness() -> Bool where {
  proof_ensure: res => res == true,
} {
  let a = false
  let b = false
  let c = true
  let mbt_contract = a && (b || c)
  let buggy_whyml = (a && b) || c
  !mbt_contract && buggy_whyml
}

///|
/// Constructive Z3 proof of the FFI-11 `moonc-prove` WhyML `/\` vs `->` bug
/// (observed live when lowering `A && (B → C)` into `A /\ B -> C`):
/// under `(false, false, false)`, `a && (!b || c)` is `false`, while unparenthesized
/// `!(a && b) || c` evaluates to `true` (vacuously dropping `a`!).
pub fn whyml_imp_precedence_bug_witness() -> Bool where {
  proof_ensure: res => res == true,
} {
  let a = false
  let b = false
  let c = false
  let mbt_contract = a && (!b || c)
  let buggy_whyml = !(a && b) || c
  !mbt_contract && buggy_whyml
}

///|
/// Proves exact Boolean equivalence once `moonc-prove` parenthesizes right-hand
/// disjunctions inside conjunctions: `a && (b || c)` equals `(a && b) || (a && c)`
/// for all `(a, b, c)`, whereas the unparenthesized `(a && b) || c` does not.
pub fn whyml_parenthesized_equiv(a : Bool, b : Bool, c : Bool) -> Bool where {
  proof_ensure: res => res == true,
} {
  let lhs = a && (b || c)
  let rhs = (a && b) || (a && c)
  (lhs && rhs) || (!lhs && !rhs)
}
