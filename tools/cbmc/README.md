# Silverfire C11 CBMC Bounded Model Checking Suite

Production CBMC 6.x proof harnesses verifying the C11 cryptographic and
transport TCB files directly (`#include` of the unmodified production `.c`
sources) with `--unwinding-assertions` (zero silent loop truncation) and a
mandatory non-vacuity negative control.

## Harnesses

| Harness | Production C11 Target | Solver (default `auto`) | Properties Proved |
|---|---|---|---|
| `harness_mbcrypto_sf01.c` | `libs/crypto_ffi/csrc/mbcrypto.c` | Bitwuzla SMT2 (CaDiCaL fallback) | Exhaustive `2^256` curve-order allow-list (`mbcrypto_is_supported_curve_order_be32`), `ct_u256_is_nonzero`, algebraic exactness of `ct_sub_u256`, canonical `< order` reduction in `ct_bits2octets_mod_order` and `ct_mod_add_u256` (incl. aliasing), and exact latching/counter/rejection semantics of `mbcrypto_rfc6979_select_candidate_ct` (`cand == 0` and `cand >= order` never accepted). |
| `harness_mbcrypto_arena.c` | `libs/crypto_ffi/csrc/mbcrypto.c` | CaDiCaL SAT | Guarded arena domain isolation (`mbcrypto_secret_get_domain_view`), 256-byte slot & scratch pointer bounds across all 64+16 slots, 256-byte `mbcrypto_secure_zero` + `mbcrypto_volatile_is_all_zero`, retired-token ring modular wraparound, universal `2^64` handle resolution (`mbcrypto_secret_resolve_live_locked`) rejecting zero/forged/cross-domain/stale tokens, universal `(token, gen_epoch, curve_id)` binding (`mbcrypto_secret_resolve_typed_vault_locked`), and teardown retirement with `UINT32_MAX` saturation. |
| `harness_sfmt_pool.c` | `ffi/c/src/silverfire_client.c`, `libs/silverfire_mt/csrc/sfmt_pool.c` | CaDiCaL SAT | Exhaustive fail-closed 32-byte SFMT v1 wire header decoding (`sf_decode_hdr`) & lossless round-trip (`sf_encode_hdr`), tagged handle token decoding & cross-kind rejection (`sf_decode_handle_token` / `sf_encode_handle_token`), overflow-free `size_t` triple framing (`sf_encoded_triple_len` / `sf_write_encoded_triple`), enum decoders, absolute path copy/NUL enforcement (`sfmt_copy_abs_path`), and `sfmt_map_revents` across all `2^16` poll masks. Includes `--unsigned-overflow-check` and `--conversion-check`. |
| `harness_neg_control.c` | `libs/crypto_ffi/csrc/mbcrypto.c` (1-bit mutant) | CaDiCaL SAT | **Negative control (MUST FAIL with exit 10)**: injects a 1-bit off-by-one (`cand <= order` instead of `cand < order`) and verifies CBMC refutes the SF-01 postcondition with the exact 256-bit `secp256k1` order counterexample. |

## Running

```bash
./tools/cbmc/run_cbmc.sh --out /mnt/ai-scratch/selune-cbmc/cbmc-receipt.json
```

Options:
- `--out PATH`: JSON receipt destination (default `/mnt/ai-scratch/selune-cbmc/cbmc-receipt.json`)
- `--cbmc-bin PATH`: Override `cbmc` binary path
- `--bitwuzla-bin PATH`: Override `bitwuzla` binary path
- `--solver auto|cadical|bitwuzla`: Override backend selection
- `--memory-max SIZE`: Per-invocation `systemd-run` memory cap (default `12G`)

## Flag Policy

- Every harness enforces `--c11 --drop-unused-functions --bounds-check --pointer-check --pointer-overflow-check --signed-overflow-check --div-by-zero-check --undefined-shift-check --unwinding-assertions --json-ui`.
- `harness_mbcrypto_arena.c` additionally enforces `--conversion-check`.
- `harness_sfmt_pool.c` additionally enforces `--unsigned-overflow-check --conversion-check` with `--unwind 18`.
- `harness_mbcrypto_sf01.c` omits `--unsigned-overflow-check` and `--conversion-check` because constant-time mask generation (`0ULL - x`), multi-limb borrow arithmetic (`ct_sbb_u64`), and big-endian byte extraction (`(uint8_t)(v >> k)`) intentionally rely on defined ISO C11 unsigned modular arithmetic.
- `run_cbmc.sh` exits `0` only when all 3 positive harnesses report `cProverStatus == "success"` with zero failed properties and zero unwinding failures **and** `harness_neg_control.c` exits `10` (`cProverStatus == "failure"`, zero unwinding failures) on `NEG_CONTROL_EXPECTED_FAILURE`.
