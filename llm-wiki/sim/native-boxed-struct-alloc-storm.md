---
id: native-boxed-struct-alloc-storm
root_cause: Native MoonBit boxed-struct field limbs trigger ~1.36M mi_malloc allocations per ECDSA verify, throttling single-core throughput by 51x to 57x
opened: 2026-11-30
aliases: 
---
# native-boxed-struct-alloc-storm

Measured in openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json; fixed via 9x29 flat zero-allocation limbs while preserving N=20,000 dudect CT Admitted receipt

## A1 | date=2026-11-30 | audit=v030-ecdsa-hillclimb | lane=crypto-field | model=selune-maintainer | state=deployed | recorded=2026-11-30T23:24 | deployed_at=2026-11-30T23:24 | written_at=2026-12-01T06:44 | commit=d7f5d8f | backfilled=true
- edit: Replaced boxed-struct field limbs in libs/crypto_field and libs/crypto_curve with flat 9x29 zero-allocation limbs, 16x16 CT comb tables, and Solinas reduction, verified against 1,938/1,938 Wycheproof vectors and N=20,000 dudect CT admission
- why: Eliminating per-operation heap allocations removes mi_malloc allocator overhead without reintroducing secret-dependent branches or udiv/sdiv instructions
- predict: secp256k1_verify_median_us <= 100
- observed: 2026-11-30T23:35 | met | secp256k1_verify_median_us=94.17 | Native secp256k1_verify measured 94.17 us (wasm-gc 89.32 us vs OpenSSL 157.48 us), secp256k1_sign_ct 155.80 us, p256_verify 160.67 us, sha256_32b 0.11 us, and N=20,000 dudect CT Admitted (max |t|=3.525 < 4.5, 0 udiv/sdiv) | written_at=2026-12-01T06:44 | backfilled=true | uncommitted_prediction=true | src llm-wiki/sim/observations/2026-11-30-v030-milestones.txt
- recheck: 2026-12-02T23:46 | met | secp256k1_verify_median_us=18.07 | window 2026-11-30T23:35..2026-12-02T23:46 Wave 2 integrated master: native_runner secp256k1_verify 18.07 us median (<=100 us), p256_verify 33.86 us, ct-gate 4/4 stages + 11/11 negative controls passed | streak=2 | written_at=2026-12-02T23:46 | src llm-wiki/sim/observations/2026-12-02-v032-w2-recheck.txt
- window: 24h
- evidence: path:openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json@a0d41064c44c85c2cf1278686d450ef4621132d50c9ad2f89e6dbce728fd3dbc
- evidence: path:openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json@53e22c0b70050cab07ec3075b79e1eb55e163c8356a160b92d991bce47b72ea9
- evidence: path:openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json@ccaffbe700f670b6237c661b56028153417ee0af3502c51f753de5831dc3ebdd
- evidence: path:openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json@6d5dc6ce21f252b4b6ed86509d59584f07902ebc85304ca4926d07a91a8f522c
