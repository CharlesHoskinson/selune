---
id: moonbit-nonatomic-rc-multicore
root_cause: Sharing MoonBit non-atomic reference-counted heap across C pthreads or raw fork() risks RC corruption and secret-arena leakage into worker memory
opened: 2026-11-30
aliases: 
---
# moonbit-nonatomic-rc-multicore

Unanimous 3-0 decision recorded in openspec/changes/selune-v030/verification/multicore/obligations.mars (24 rows, 0 diagnostics) and models/quint/silverfire_multicore.qnt (6/6 invariants, 6/6 mutants)

## A1 | date=2026-11-30 | audit=v030-multicore-usp | lane=silverfire-mt | model=selune-maintainer | state=deployed | recorded=2026-11-30T23:32 | deployed_at=2026-11-30T23:32 | written_at=2026-12-01T06:44 | commit=d7f5d8f | backfilled=true
- edit: Implemented persistent posix_spawn+exec verify-only selune-mcw workers (nm zero-secret gate), libs/crypto_ffi/ guarded page-aligned mmap arena (PROT_NONE, MADV_DONTFORK, MADV_DONTDUMP, live fork SIGSEGV canary), and zero-SharedArrayBuffer libs/silverfire_mt_web/ framing
- why: Process-isolated verify-only helpers eliminate cross-thread non-atomic RC races and prevent custody secret pages from ever mapping into multicore workers
- predict: multicore_isolation_gate_failures == 0
- observed: 2026-11-30T23:35 | met | multicore_isolation_gate_failures=0 | Multicore MARS 24 rows 0 diagnostics, silverfire_multicore.qnt 6/6 invariants and 6/6 mutants killed, live fork SIGSEGV secret-canary and PROT_NONE guard-page tests pass, and 4-epoch Conway SMT final_root matches across W=1..16 | written_at=2026-12-01T06:44 | backfilled=true | uncommitted_prediction=true | src llm-wiki/sim/observations/2026-11-30-v030-milestones.txt
- recheck: 2026-12-02T23:46 | met | multicore_isolation_gate_failures=0 | window 2026-11-30T23:35..2026-12-02T23:46 Wave 2 integrated master: silverfire_mt 411/411, multicore MARS 32/32 (0 diagnostics), silverfire_multicore.qnt 8/8 mutants refuted, crypto_ffi 273/273 + C 2241/2241 | streak=2 | written_at=2026-12-02T23:46 | src llm-wiki/sim/observations/2026-12-02-v032-w2-recheck.txt
- window: 24h
- evidence: path:openspec/changes/selune-v030/verification/multicore/obligations.mars@8d407781d0a8f4619744d82904b17276606f7dec1167abffcb69abe45af8ef21
- evidence: path:openspec/changes/selune-v030/verification/multicore/obligations.mars@47ba782fc35934e16122ff53aaf05d3265e53ab239b9e61409518c8795cb70f7
- evidence: path:openspec/changes/selune-v030/verification/multicore/obligations.mars@ef3c8e9b5beade8c0b849ea2b2459516d9fc7fa874b1680063823b1ae3a1f9d4
- evidence: path:openspec/changes/selune-v030/verification/multicore/obligations.mars@d869059de633ba3063134bcdd736020c918fba8967dcc696f27270ed665685da
- evidence: path:openspec/changes/selune-v030/verification/multicore/obligations.mars@ee06dd2f46e3ec5f63722490c873df20dc100d31e6d06a9443731682b71b40a3
- evidence: path:openspec/changes/selune-v030/verification/multicore/obligations.mars@042a68a37e829caed3c086087a52c5e1b80a271a0511a6a206c8b9d14f93a839
- evidence: path:openspec/changes/selune-v030/verification/multicore/obligations.mars@ea0e6169d4e6160b964f17df3de0e666f77803ed85a3f1682a73d1f1eed6ce94
- evidence: path:openspec/changes/selune-v030/verification/multicore/obligations.mars@1f2c708528a606e7b07a5b58646a95ddffa9f93365a84a2c67b5746e2576e767
- evidence: path:openspec/changes/selune-v030/verification/multicore/obligations.mars@182a95175071e3c8f3ee21a9964f1d7a54b53599a22f80d1c34212dbc1ea0e27
- evidence: path:openspec/changes/selune-v030/verification/multicore/obligations.mars@cccc271b5a6fc0db13642c266398725ae2551797730e60f99bac610a88d6b4df
- evidence: path:openspec/changes/selune-v030/verification/multicore/obligations.mars@0493360010db8df6e5ca97927c3309416902891f1d1a698a39b46d757a66233b
- evidence: path:openspec/changes/selune-v030/verification/multicore/obligations.mars@25e12417aff5bd39ccd5675119a12f4a3496136958199d1a207123a3e7ff6a41
- evidence: path:openspec/changes/selune-v030/verification/multicore/obligations.mars@26a53b3d5e52ccba5275b80fd585919756a170f91023e142dcae6195491fd537
- evidence: path:openspec/changes/selune-v030/verification/multicore/obligations.mars@adefe47065ca1177fcb6e516ed06d78b8959fd3d816b8e1748b12a4270e26233
- evidence: path:openspec/changes/selune-v030/verification/multicore/obligations.mars@257a0c7e3d2824107771594c0d0164b999e2e06280c2c75d2a35889cd3b8bde2
- evidence: commit:cb96eefc59b0e6b710c2df9add87cea1ba5d1ab3:openspec/changes/selune-v030/verification/multicore/obligations.mars
