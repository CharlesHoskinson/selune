---
id: mont-mul-jump-table-lowering
root_cause: Loop-indexed match expressions in constant-time MoonBit field kernels (mont_mul_u256) lower under GCC x86-64 to indirect jump tables (jmp *%rdx) that fail branchless objdump CT auditing while missing straight-line ARM64 umaddl unrolling
opened: 2026-12-02
aliases: 
---
# mont-mul-jump-table-lowering

Evidence: libs/crypto_field/mont.mbt (commit 29dfe2d3e11f) and openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-huginn-receipt.json

## A1 | date=2026-12-02 | audit=v032-r3-ct-unroll | lane=ct-field | model=selune-maintainer | state=deployed | recorded=2026-12-03T03:52:33.677006791Z | deployed_at=2026-12-03T03:52:33.677006791Z | written_at=2026-12-03T03:52:33.677006791Z | commit=c9485ff | backfilled=true
- edit: Fully unrolled all 8 CIOS passes in libs/crypto_field/mont.mbt::mont_mul_u256 and synced proofs/crypto/mont_fe9_kernels.mbt to emit straight-line branchless code on x86-64 and ARM64 umaddl without match-on-index loops
- why: Static full unrolling removes the loop counter and match dispatch completely, guaranteeing zero GCC x86-64 jump tables, uniform straight-line ARM64 umaddl scheduling, and dual-host ct-gate/dudect parity
- predict: ct_unrolled_kernel_jump_table_leaks == 0
- observed: 2026-12-03T03:52:33.720152904Z | met | ct_unrolled_kernel_jump_table_leaks=0 | Unrolled mont_mul_u256 passed ./bin/selune ct-gate 4/4 stages on ARM64 and x86-64 (17/17 negative controls, 0 leaks) and 4/4 dual-host Admitted dudect CT receipts pinned at sha256:7916034f (max |t| <= 4.347 < 4.5, 120 x86-64 and 125 ARM64 objdump CT symbols, 35 branchless kernels, 0 leaks) with 48/48 dual-prelude proofs/crypto moon prove | written_at=2026-12-03T03:52:33.720152904Z | backfilled=true | uncommitted_prediction=true | src llm-wiki/sim/observations/2026-12-02-v032-r3-ct-unroll.txt
- window: 24h
- recheck: 2026-12-06T01:20:00Z | met | ct_unrolled_kernel_jump_table_leaks=0 | window 2026-12-03T03:52:33Z..2026-12-06T01:20:00Z RC16 pre-freeze recheck: libs/crypto_field/mont.mbt unchanged since 29dfe2d3e11f; 20/20 MARS --fresh PASS (selune-ecdsa 97/97, 0 diagnostics); Warden cag_ids=36/36, cag_receipts=31/31, mirrors=4/4, WD-CAG-001..006=0 | streak=2 | written_at=2026-12-06T01:20:00Z | src llm-wiki/sim/observations/2026-12-06-rc16-sim-recheck.txt
- evidence: commit:29dfe2d3e11fc74d1458724cc93e63937b90e5ec:libs/crypto_field/mont.mbt
