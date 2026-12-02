---
id: rfc6979-rejection-branch-and-order-oracle
root_cause: RFC 6979 candidate loops used secret-dependent early-break branches (if valid) and accepted arbitrary caller-supplied group orders without a fixed constant-iteration window, multi-compiler CT assembly gate, or rare-event natural-rejection dudect fixture
opened: 2026-12-02
aliases: 
---
# rfc6979-rejection-branch-and-order-oracle

Evidence: SF-01 audit (libs/crypto_ffi/csrc/mbcrypto.c mbcrypto_rfc6979_sha256_derive_k_domain_impl early-break `if (valid == 1ULL)` + unchecked `order_be32` chosen-order binary-search oracle; libs/crypto_field/secret_rfc6979.mbt secret_derive_rfc6979_u256 and libs/crypto_wasm_signer/hedged_nonce.mbt rfc6979_sha256_core_internal early-break `if is_nonzero.bit_and(is_lt_order).to_bool()`; natural P-256 first-candidate rejection fixture `d=1`, `digest=0000000000000000000000000000000000000000000000000000000094695db3` where `T_0 >= n` missed by uniform random dudect sampling)

## A1 | date=2026-12-02 | audit=sf01-rfc6979-ct-remediation | lane=crypto-assurance | model=selune-maintainer | state=proposed | recorded=2026-12-02T04:40 | written_at=2026-12-02T04:40 | commit=9e25bf3
- edit: Deployed a permanent 4-layer infrastructure fix across C11/MoonBit/WASM RFC 6979 implementations and assurance gates: (1) pure public fixed-iteration branchless Step h schedule (FIXED_EXTRA_ROUNDS=4, retry_idx + 5 rounds, zero secret-dependent tail loop or early break, fail-closed exhaustion <=2^-160 P-256 at retry_idx=0 and <=2^-145.6 at retry_idx=16, <=2^-638 secp256k1) and supported-curve order allowlists (secp256k1, P-256) with non-inlined mbcrypto_rfc6979_select_candidate_ct; (2) fail-closed strict 3-lane multi-compiler -O2 -S + LLVM-IR br i1 checker libs/crypto_ffi/csrc/check_ct_asm.sh (requiring gcc + clang + emit-llvm, covering ARM64 bc.* and x86_64 loop*/j*cxz) paired with libs/silverfire_ct objdump strict-branchless gating and pre-mined natural P-256 rejection dudect fixtures; (3) permanent Warden source-hygiene guard WD-CAG-006 (HIGH) scanning mbcrypto.c, secret_rfc6979.mbt, and hedged_nonce.mbt including post-window tail-loop rejection; (4) hardened CAG-17, CAG-19, and CAG-20 gates in docs/crypto-assurance/ plus selune formal cbmc and selune tribble CLI wiring
- why: Enforcing fixed-window branchless candidate selection, curve-order allowlists, automated gcc+clang assembly and LLVM-IR gates, pre-mined natural rejection dudect vectors, and edit-time Warden WD-CAG-006 checks prevents SF-01 class rejection-loop timing leaks and chosen-order oracles from ever recurring across native or WASM targets
- predict: rfc6979_secret_branch_or_order_oracle_count == 0
- observed: (pending)
- window: 24h
- owner: sf01-remediation-cell4
- due: 2026-12-05T04:40
