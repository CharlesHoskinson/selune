---
id: v040-silverfire-closure-hardening
root_cause: Cross-layer security boundaries fail subtly across kernel, compiler, storage, and comparator replay layers unless each boundary is enforced atomically and backed by live negative controls (missing-identity startup quarantine drops, OPFS WAL same-ref truncation, ARM64 stack-protector PLT and missing below-workspace guard pages, discarded SafeGCD30 validity masks, run_bench tree_sha vs commit SHA drift, and unverified standalone comparator tree replay)
opened: 2026-12-03
aliases: 
---
# v040-silverfire-closure-hardening

Evidence: libs/silverfire_mt/csrc/sfmt_pool.c, libs/crypto_jasmin/csrc/sf_jasmin_ct_bridge.c, bindings/wasm-signer/src/opfs_wal.mjs, libs/crypto_curve/p256.mbt, tools/jasmin/run_huginn_full_wire_p256.sh (commit 34261109124b)

## A1 | date=2026-12-03 | audit=v040-silverfire-closure | lane=release-closure | model=selune-maintainer | state=deployed | recorded=2026-12-03T12:56:00Z | deployed_at=2026-12-03T12:56:00Z | written_at=2026-12-03T12:56:00Z | commit=3426110 | backfilled=true
- edit: Shipped v0.4.0 Silverfire Closure across five hardened boundaries: (1) Linux clone3(CLONE_PIDFD|CLONE_AUTOREAP, exit_signal=0) across kernel/signal.c:do_notify_parent() with single absolute startup deadline, lossless 64-slot pidfd quarantine, and dedicated unidentified-slot retention until confirmed exit (FIXTURE_F5); (2) ARM64 3456B locked workspace stack trampoline (sfj_arm64_ws_stack.S), per-slot interleaved below-workspace PROT_NONE guard pages, post-return signal posture check, and libc syscall@plt __NR_rt_sigprocmask eliminating __stack_chk_fail@plt; (3) OPFS WAL immutable-ref reservation under lock before staging and existing-vault check before enrollment; (4) Fp::inv_ct_checked propagation into to_affine/to_affine_ct plus Lean 4.35.0 SafeGCD30 algebraic fixed-point proofs; and (5) SFC-013 real git-bundle independent v0.3.2 comparator with exact calibration-XOR reachability and standalone Git tree/commit replay binding.
- why: Binding every security boundary to live host tests, CBMC+Bitwuzla, BINSEC/Rel, Quint controls, and fail-closed standalone receipt replay eliminates silent truncation, orphan workers, dropped validity flags, and spoofed benchmark provenance.
- predict: v040_closure_gate_failures == 0
- observed: 2026-12-03T12:56:00Z | met | v040_closure_gate_failures=0 | Verified on frozen 3426110 / strict evidence 4f45ccc: Warden strict release-cut gate PASS (0C/0H/0M/0I, mars_pins=637/637, cag_ids=36/36, cag_receipts=31/31, mirrors=4/4), 11/11 MARS 0 diagnostics, mars audit 27/27 CHECKED, 4/4 dual-host Admitted CT receipts, live 100-pair huginn SFC-013 PASS (median=29.0830us, ratio=0.9997, BCa UCB 1.0009/1.0016 <= 1.02) + 50/50 repro controls, dual-host 12/12 clone3 fixtures incl FIXTURE_F5 across GCC/Clang/ASan+UBSan, CBMC 1335/1335 PASS, Quint 3/3 safe + 11/11 refuted <=5, and honest OWED preservation for SFC-018/JasminSf018/JasminSf002/SFC-007 | written_at=2026-12-03T12:56:00Z | backfilled=true | uncommitted_prediction=true | src llm-wiki/sim/observations/2026-12-03-v040-release.txt
- window: 24h
- evidence: commit:34261109124b2b3c344d9e87aed6b2b3841a57bf:libs/silverfire_mt/csrc/sfmt_pool.c
