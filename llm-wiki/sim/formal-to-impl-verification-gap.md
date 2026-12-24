---
id: formal-to-impl-verification-gap
root_cause: Proved reference kernels verify protocol specs while optimized production implementations rely on test suites until moonc prove #1384 and formal_bridge land
opened: 2026-11-30
aliases: 
---
# formal-to-impl-verification-gap

Disclosed in docs/ECDSA-MODELING-WORKFLOW.md and openspec/changes/selune-ecdsa/receipts/; 12 primary assurance sources curated under docs/crypto-assurance/sources/

## A1 | date=2026-11-30 | audit=v030-pre-3family-audit | lane=formal-bridge | model=selune-maintainer | state=deployed | recorded=2026-12-01T06:44 | deployed_at=2026-12-01T07:42 | written_at=2026-12-01T06:44 | deploy_written_at=2026-12-01T07:42 | commit=d7f5d8f
- edit: Build general-purpose implementation-verification bridge libs/formal_bridge/ paired with upstream moonc prove #1384 and the online Crypto Hard-Gate Checklist under docs/crypto-assurance/
- why: Mechanically linking flat-limb production code to proved reference kernels closes the spec-to-implementation gap without degrading 51x to 57x throughput
- predict: formal_bridge_gap_closed == 1
- observed: 2026-12-01T07:42 | met | formal_bridge_gap_closed=1 | libs/formal_bridge/ shipped with 12/12 L3 proved and 6/6 refuted negative controls, 6 MARS impl-proof lanes (4/4 .mars ledgers 0 diagnostics), 25 Lean 4 bv_decide theorems (0 sorry), 30/30 mont_fe9 moon prove, and 14/14 zero-drift cardano_ledger/kernels moon prove | written_at=2026-12-01T07:42 | uncommitted_prediction=true | src llm-wiki/sim/observations/2026-12-01-warden-cag-milestones.txt
- recheck: 2026-12-03T12:56:00Z | met | formal_bridge_gap_closed=1 | window 2026-12-02T12:44:00Z..2026-12-03T12:56:00Z | streak=2 | written_at=2026-12-03T12:56:00Z | src llm-wiki/sim/observations/2026-12-03-v040-release.txt
- window: 24h
- owner: formal-bridge-lane
- due: 2026-12-04T06:45
- evidence: path:openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json@7211b11d29737ef83675e53433ebef807e67b2558091f6ab3e0b9ac677a416d8
- evidence: path:openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json@aad161911114b7d67103b3d4906ff2616f5817584f5118d2ee9bc0b86af8691c
- evidence: path:openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json@af960ff4b2a9acb648147d813b4debb303bc77b3620434387cb744db52e5dac8
- evidence: path:openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json@0ed03c96c585560d5b65f503bad7f976893e566ab8e60bdb046df5b54c3d349f
- evidence: path:openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json@6534701862eac0696746ed210ab2dc0125719369d1688de7185d8a93d931d739
- evidence: path:openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json@4f14caa22cceb68db7785c943a6a331707641ae96de5a3fa4591934c402e6a99
- evidence: path:openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json@9cca012d4aad5b8e2595f1e0451083060d48386a1a72852a05a1776282cdf242
- evidence: path:openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json@c228a663765d2f9d8c7e6751f34f6cab2eb4df4267350011528ed48eda2d6818
- evidence: path:openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json@7563efbf3cdd5847345354fd5472b89bf03e887b66729506a1a82cc19137ba1f
- evidence: commit:cb96eefc59b0e6b710c2df9add87cea1ba5d1ab3:openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json
