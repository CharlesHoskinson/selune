---
id: round2-crypto-multicore-hardening
root_cause: Cryptographic custody, multicore worker launch, release-manifest verification, MARS vacuity checks, and headless multi-lane audits require defense-in-depth hardening against binary swap, non-durable custody, arena/startup races, and unverified release receipts
opened: 2026-12-01
aliases: 
---
# round2-crypto-multicore-hardening

Refreshed Round-2 receipts pinned in llm-wiki/sim/observations/2026-12-01-r2-hardening.txt (ecdsa-native-ct-receipt.json, ecdsa-native-ct-saturated-receipt.json, formal-bridge-impl-receipt.json, multicore obligations.mars, selune_mcw/moon.pkg)

## A1 | date=2026-12-01 | audit=v030-r2-hardening | lane=crypto-multicore | model=selune-maintainer | state=deployed | recorded=2026-12-01T11:23 | deployed_at=2026-12-01T11:23 | written_at=2026-12-01T11:23 | commit=912a0b3
- edit: Closed Round-2 hardening items: R2-01 dynamic worker binary SHA-256 pinning (selune_mcw), mandatory durable custody sink, strict guarded arena vault and C11 RFC 6979, replacement-generation startup quiescence, independent release manifest with live proof replay, unconditional MARS witness/drop checks with explicit evidence levels and Lean #mars_audit_impl, and headless subagent audit ceiling configuration
- why: Pinning worker binary digests, enforcing fail-closed durable custody and guarded arena quiescence, requiring live proof replay and unconditional MARS witness/drop checks, and removing headless subagent wait truncation closes all Round-2 crypto, multicore, and audit-harness gaps
- predict: r2_hardening_gate_failures == 0
- observed: 2026-12-01T11:23 | met | r2_hardening_gate_failures=0 | Round-2 hardening verified with refreshed idle and saturated dudect CT receipts (db68627fd25ec172 and 9bf49f427ca486cd), formal-bridge-impl-receipt.json (aad161911114b7d6), multicore obligations.mars (47ba782fc35934e1, 29 rows 0 diagnostics), and selune_mcw/moon.pkg (873f70406c899b7a) | written_at=2026-12-01T11:23 | uncommitted_prediction=true | src llm-wiki/sim/observations/2026-12-01-r2-hardening.txt
- recheck: 2026-12-03T12:56:00Z | met | r2_hardening_gate_failures=0 | window 2026-12-02T12:44:00Z..2026-12-03T12:56:00Z | streak=2 | written_at=2026-12-03T12:56:00Z | src llm-wiki/sim/observations/2026-12-03-v040-release.txt
- window: 24h
- evidence: path:openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json@db68627fd25ec1724bf8719e03b7f66288e8bcd6268ea3f397ccbc5c8dfaee04
- evidence: path:openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json@a3858b086e339bbbcbba4a704b26d6ed799b419440434ddf94dd919891623562
- evidence: path:openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json@b1c1f6ebf145c539dd97ac54af0e4936818efc516ea03f74feca9fd648b09e46
- evidence: path:openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json@7ada65950c19238d54751dc6add53c60b454cedc5a3390616dfa30a7c619778e
- evidence: path:openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json@da13a357ca1b3cade8dfb6a2a4506dd306b758e9ea0f4e49e737fa36b27900cf
- evidence: path:openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json@b2c7e99b659df9b12841cc8993fd19250eb27baf92b598115a1dc12ac76696fd
- evidence: path:openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json@a8ff4a7d3e17d097790f3f480d1c4438e8807c1fc1b8a2deec1f20651928c50d
- evidence: path:openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json@0d6489dd17c9d8e599622ece93d82df8d6563a782ce4cdec5dae4e319abaaa9e
- evidence: path:openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json@36e2905251a1f4d9e61944be50e8b113bacaac112e8770703f35544cff0933d3
- evidence: path:openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json@8c469f0960637a831e8547e332f247e6250870df712833661ba6a2b138326126
