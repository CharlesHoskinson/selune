# MARS project checklist verification

10/10 checklist steps passed. Run started at 2026-11-28T23:50:17+00:00. The graph covers 10 source identities. Veil verifies 3 invariants and their conjunction. The audit leaves 3 implementation obligations open.

Reproduce the fixture, scratch mutations and transcript with the command below.

```bash
/usr/bin/python3 -B /home/hoskinson/moonbit-agentic-platform/mars-next/examples/verify_checklist.py /home/hoskinson/moonbit-agentic-platform/mars-next/examples/token_escrow/checklist.toml --report /home/hoskinson/moonbit-agentic-platform/mars-next/examples/VERIFY-REPORT.md
```

The transcript lists stdout followed by stderr. Each scratch copy is removed after the run.

## 1. Validate ten DrWatt identities


```console
$ cd /home/hoskinson/moonbit-agentic-platform/mars-next/examples/token_escrow
$ /home/hoskinson/software-factory/tools/drwatt/drwatt --root . validate
Validated 10 requirements.
[exit 0]
```

```console
$ cd /home/hoskinson/moonbit-agentic-platform/mars-next/examples/token_escrow
$ /home/hoskinson/software-factory/tools/drwatt/drwatt --root . ears --strict
ESC-001: ubiquitous
ESC-002: ubiquitous
ESC-003: event-driven
ESC-004: ubiquitous
ESC-005: event-driven
ESC-006: event-driven
ESC-007: ubiquitous
ESC-008: event-driven
ESC-009: event-driven
ESC-010: event-driven
10 requirements, 0 with defects (0 defects, 0 warnings)
[exit 0]
```

## 2. Explore the model, witness and two mutants


```console
$ cd /home/hoskinson/moonbit-agentic-platform/mars-next/examples/token_escrow
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- /usr/bin/python3 -B /home/hoskinson/moonbit-agentic-platform/mars-next/tools/mars1/mars1.py emit-graph obligations.mars > /mnt/ai-scratch/mars-next/examples/mars-checklist-jenwpp1_/graph.json
Running as unit: run-p794947-i72018893.scope; invocation ID: 26cfe6e697b14311b7fd4ffd143e0395
[exit 0]
```

Resolved graph SHA-256: `e6e525f3b4ee46e92720a35834972751646e4e438e4eeb79607d73106e6e5117`.

```console
$ cd /home/hoskinson/moonbit-agentic-platform/mars-next/examples/token_escrow
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- quint typecheck token_escrow.qnt
Running as unit: run-p795783-i72035151.scope; invocation ID: 754cf05cde2d46f0affa24e3e7dd6c23
[exit 0]
```

```console
$ cd /home/hoskinson/moonbit-agentic-platform/mars-next/examples/token_escrow
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- quint verify token_escrow.qnt --backend veil --main token_escrow --invariants inv_conserved inv_nonnegative inv_receipted inv_all
[Veil] Running Veil's model checker, which is compiled at the first check of a spec...
[Veil] Explored 3 states.
[ok] No violation found (8832ms).
Use --verbosity to produce more (or less) output.
Running as unit: run-p795851-i72011653.scope; invocation ID: d1818255ebdb4a94a4be27719281234d
[exit 0]
```

```console
$ cd /home/hoskinson/moonbit-agentic-platform/mars-next/examples/token_escrow
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- quint verify token_escrow.qnt --backend veil --main token_escrow --no-invariant --observation wit_settled
[Veil] Running Veil's model checker, which is compiled at the first check of a spec...
An example execution:

[State 0] { escrow: 0, receipt: false, recipient: 0, sender: 1 }

[State 1] { escrow: 1, receipt: false, recipient: 0, sender: 0 }

[State 2] { escrow: 0, receipt: true, recipient: 1, sender: 0 }

[observed] Observed wit_settled, which stopped the run (40ms).
Running as unit: run-p798916-i72053652.scope; invocation ID: b05255b624c84d089a972ae30ff50028
[exit 0]
```

```console
$ cd /home/hoskinson/moonbit-agentic-platform/mars-next/examples/token_escrow
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- quint verify mutants/duplicated.qnt --backend veil --main token_escrow --invariants inv_conserved
[Veil] Running Veil's model checker, which is compiled at the first check of a spec...
An example execution:

[State 0] { escrow: 0, receipt: false, recipient: 0, sender: 1 }

[State 1] { escrow: 1, receipt: false, recipient: 0, sender: 1 }

[violation] Found an issue (8280ms).
Running as unit: run-p799108-i72069214.scope; invocation ID: 8f71d1691495436ea140a101d298e851
error: found a counterexample
[exit 1]
```

```console
$ cd /home/hoskinson/moonbit-agentic-platform/mars-next/examples/token_escrow
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- quint verify mutants/duplicated.qnt --backend veil --main token_escrow --invariants inv_nonnegative
[Veil] Running Veil's model checker, which is compiled at the first check of a spec...
[Veil] Explored 4 states.
[ok] No violation found (9020ms).
Use --verbosity to produce more (or less) output.
Running as unit: run-p803191-i72057687.scope; invocation ID: 98f91026dd1644edb2fb94fcd2e8568b
[exit 0]
```

```console
$ cd /home/hoskinson/moonbit-agentic-platform/mars-next/examples/token_escrow
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- quint verify mutants/duplicated.qnt --backend veil --main token_escrow --invariants inv_receipted
[Veil] Running Veil's model checker, which is compiled at the first check of a spec...
[Veil] Explored 4 states.
[ok] No violation found (7522ms).
Use --verbosity to produce more (or less) output.
Running as unit: run-p804320-i72043466.scope; invocation ID: 3d4918bba5a349289482b7cab0ead262
[exit 0]
```

```console
$ cd /home/hoskinson/moonbit-agentic-platform/mars-next/examples/token_escrow
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- quint verify mutants/duplicated.qnt --backend veil --main token_escrow --invariants inv_all
[Veil] Running Veil's model checker, which is compiled at the first check of a spec...
An example execution:

[State 0] { escrow: 0, receipt: false, recipient: 0, sender: 1 }

[State 1] { escrow: 1, receipt: false, recipient: 0, sender: 1 }

[violation] Found an issue (10913ms).
Running as unit: run-p806253-i72027957.scope; invocation ID: 7b47c86ae46142c1b563b0ab011d1e1c
error: found a counterexample
[exit 1]
```

```console
$ cd /home/hoskinson/moonbit-agentic-platform/mars-next/examples/token_escrow
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- quint verify mutants/unreceipted.qnt --backend veil --main token_escrow --invariants inv_conserved
[Veil] Running Veil's model checker, which is compiled at the first check of a spec...
[Veil] Explored 3 states.
[ok] No violation found (8533ms).
Use --verbosity to produce more (or less) output.
Running as unit: run-p807165-i72032170.scope; invocation ID: 67e35085349c4075ab35ccd4aad837f6
[exit 0]
```

```console
$ cd /home/hoskinson/moonbit-agentic-platform/mars-next/examples/token_escrow
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- quint verify mutants/unreceipted.qnt --backend veil --main token_escrow --invariants inv_nonnegative
[Veil] Running Veil's model checker, which is compiled at the first check of a spec...
[Veil] Explored 3 states.
[ok] No violation found (7989ms).
Use --verbosity to produce more (or less) output.
Running as unit: run-p807981-i72032240.scope; invocation ID: 161230d42155486a92dcda6e1d09932e
[exit 0]
```

```console
$ cd /home/hoskinson/moonbit-agentic-platform/mars-next/examples/token_escrow
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- quint verify mutants/unreceipted.qnt --backend veil --main token_escrow --invariants inv_receipted
[Veil] Running Veil's model checker, which is compiled at the first check of a spec...
An example execution:

[State 0] { escrow: 0, receipt: false, recipient: 0, sender: 1 }

[State 1] { escrow: 1, receipt: false, recipient: 0, sender: 0 }

[State 2] { escrow: 0, receipt: false, recipient: 1, sender: 0 }

[violation] Found an issue (8061ms).
Running as unit: run-p810845-i72093830.scope; invocation ID: 17d4dc01348249e587094eeab8d9ef11
error: found a counterexample
[exit 1]
```

```console
$ cd /home/hoskinson/moonbit-agentic-platform/mars-next/examples/token_escrow
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- quint verify mutants/unreceipted.qnt --backend veil --main token_escrow --invariants inv_all
[Veil] Running Veil's model checker, which is compiled at the first check of a spec...
An example execution:

[State 0] { escrow: 0, receipt: false, recipient: 0, sender: 1 }

[State 1] { escrow: 1, receipt: false, recipient: 0, sender: 0 }

[State 2] { escrow: 0, receipt: false, recipient: 1, sender: 0 }

[violation] Found an issue (7404ms).
Running as unit: run-p814572-i72066163.scope; invocation ID: eefbae6858084a0bac4ded1b7a0b7818
error: found a counterexample
[exit 1]
```

## 3. Resolve the graph and cover every source statement


```console
$ cd /home/hoskinson/moonbit-agentic-platform/mars-next/examples/token_escrow
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- /usr/bin/python3 -B /home/hoskinson/moonbit-agentic-platform/mars-next/tools/mars1/mars1.py check obligations.mars --fresh
OK TokenEscrow
Running as unit: run-p817798-i72066289.scope; invocation ID: be8b4914de784146a837152d96b2892c
[exit 0]
```

```console
$ cd /home/hoskinson/moonbit-agentic-platform/mars-next/examples/token_escrow
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- /usr/bin/python3 -B /home/hoskinson/moonbit-agentic-platform/mars-next/tools/mars1/mars1.py coverage obligations.mars --format json
[
  {
    "id": "ESC-001",
    "uid": "96e708c6-1190-4f00-b2f9-90f1dcf85f96",
    "module": "TokenEscrow",
    "digest": "sha256-ears-utf8-v1:a51aa484d29771291ffc32d175fc77ee086401e95f761b2f2b5fe2c608f02053",
    "rows": [
      "Conservation"
    ],
    "observations": [],
    "priorities": [
      "MUST"
    ]
  },
  {
    "id": "ESC-002",
    "uid": "d5ce0655-692c-4c1f-a255-61bd0312e4e2",
    "module": "TokenEscrow",
    "digest": "sha256-ears-utf8-v1:7e8bb841e0dbfdac969e7af3b00abd4fd65f7c22dff21e0880261bd58af6235b",
    "rows": [
      "NoOverdraft"
    ],
    "observations": [],
    "priorities": [
      "MUST"
    ]
  },
  {
    "id": "ESC-003",
    "uid": "f699dbee-ff94-4bbc-a91f-7d753c8ede20",
    "module": "TokenEscrow",
    "digest": "sha256-ears-utf8-v1:2502fb9bb7adc84317afd7cb92e579c13b952cff0acaee7eb210e4bbb380cf9d",
    "rows": [
      "DeliveryReceipt"
    ],
    "observations": [],
    "priorities": [
      "MUST"
    ]
  },
  {
    "id": "ESC-004",
    "uid": "deb039ae-2c92-43f1-8f43-e03ae7ec0c41",
    "module": "TokenEscrow",
    "digest": "sha256-ears-utf8-v1:8d97805747e18559dbbc7ba0365defd5f354c7a686fb49f618cba4f034e3907f",
    "rows": [
      "CombinedSafety"
    ],
    "observations": [],
    "priorities": [
      "MUST"
    ]
  },
  {
    "id": "ESC-005",
    "uid": "ddf5c076-b4ec-46f4-8caa-659763e00abe",
    "module": "TokenEscrow",
    "digest": "sha256-ears-utf8-v1:13bebbf8f378159baf4556d69aff02b8507f3c51e379d004d02565985bfbfaa8",
    "rows": [
      "Debit"
    ],
    "observations": [],
    "priorities": [
      "MUST"
    ]
  },
  {
    "id": "ESC-006",
    "uid": "97493ae6-eddb-44eb-a0ae-95a3230589d2",
    "module": "TokenEscrow",
    "digest": "sha256-ears-utf8-v1:ee62d638bde380c79cbfc24024da7536be3af992118ba929d5bc764d5424917b",
    "rows": [
      "Conservation"
    ],
    "observations": [],
    "priorities": [
      "MUST"
    ]
  },
  {
    "id": "ESC-007",
    "uid": "06e62b38-9336-4e8f-bb29-01874574c24b",
    "module": "TokenEscrow",
    "digest": "sha256-ears-utf8-v1:6bf6943efecd3abd407c15b966705bfe2260a69cf8245954af871b11cd603060",
    "rows": [
      "NoOverdraft"
    ],
    "observations": [],
    "priorities": [
      "MUST"
    ]
  },
  {
    "id": "ESC-008",
    "uid": "63e66275-4a4e-428e-9842-7cdbc48884fd",
    "module": "TokenEscrow",
    "digest": "sha256-ears-utf8-v1:8e9b131ae6f0f50ab03a34e4612c4790f45512c3aa7a8bd82c6d438456b8ee3f",
    "rows": [
      "JournalMonotone"
    ],
    "observations": [],
    "priorities": [
      "MUST"
    ]
  },
  {
    "id": "ESC-009",
    "uid": "60e1e6dc-052c-44db-81ed-d1b65f352a70",
    "module": "TokenEscrow",
    "digest": "sha256-ears-utf8-v1:22ba8a7e7b2e9c657fb92a0e025e9297214a25077fda97d4077b1b799be7f3eb",
    "rows": [
      "JournalReplay"
    ],
    "observations": [],
    "priorities": [
      "MUST"
    ]
  },
  {
    "id": "ESC-010",
    "uid": "00cbb7b4-e37b-4eee-bd7c-7558b660df7b",
    "module": "TokenEscrow",
    "digest": "sha256-ears-utf8-v1:b7d20eb2fb18623103f469455ad813c7b3e68a33d02e8f3e304d0714c1d41a67",
    "rows": [
      "JournalReorder"
    ],
    "observations": [],
    "priorities": [
      "MUST"
    ]
  }
]
Running as unit: run-p820262-i72094435.scope; invocation ID: a9f85a12d0a9414bba5733f11d21f35c
[exit 0]
```

## 4. Audit the inductive model proofs


```console
$ cd /home/hoskinson/moonbit-agentic-platform/mars-next/examples/token_escrow
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- quint verify token_escrow.qnt --backend veil --main token_escrow --proofs token_escrow_proofs.lean --invariants inv_conserved inv_nonnegative inv_receipted inv_all
[Veil] Checking the proofs of token_escrow_proofs.lean...
✓ inv_conserved is proved
✓ inv_nonnegative is proved
✓ inv_receipted is proved
✓ inv_all is proved
[ok] Every proof checks (5581ms).
Running as unit: run-p821398-i72039397.scope; invocation ID: 3c6b410ae9124b9d9cb5c7ec1e2d4804
[exit 0]
```

## 5. Edit one source statement


Replace ESC-001 with “The escrow model shall conserve two tokens across the sender, escrow and recipient accounts.” and recompute its DrWatt digest.

```console
$ cd /mnt/ai-scratch/mars-next/examples/mars-checklist-jenwpp1_/stale-source
$ /home/hoskinson/software-factory/tools/drwatt/drwatt --root . validate
Validated 10 requirements.
[exit 0]
```

```console
$ cd /mnt/ai-scratch/mars-next/examples/mars-checklist-jenwpp1_/stale-source
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- /usr/bin/python3 -B /home/hoskinson/moonbit-agentic-platform/mars-next/tools/mars1/mars1.py check obligations.mars --fresh --format json
{
  "ok": false,
  "diagnostics": [
    {
      "file": "/mnt/ai-scratch/mars-next/examples/mars-checklist-jenwpp1_/stale-source/obligations.mars",
      "line": 123,
      "col": 3,
      "code": "stale-source",
      "block": "Conservation",
      "severity": "error",
      "message": "Changed requirement ESC-001.",
      "hint": "Review the revised statement and bind its current statement_digest."
    }
  ]
}
Running as unit: run-p824044-i72082655.scope; invocation ID: dfa0faa272bc4961ac7ea3d47477434c
[exit 1]
```

```console
$ cd /mnt/ai-scratch/mars-next/examples/mars-checklist-jenwpp1_/stale-source
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- /usr/bin/python3 -B /home/hoskinson/moonbit-agentic-platform/mars-next/tools/mars1/mars1.py emit-graph obligations.mars > /mnt/ai-scratch/mars-next/examples/mars-checklist-jenwpp1_/stale-graph.json
Running as unit: run-p824383-i72078373.scope; invocation ID: be6f355009364476a60cd748b08def11
[exit 1]
```

Rows marked stale: Conservation.

## 6. Remove a premise and weaken its drop certificate


In `EscrowFacts.lean`, replace the following text once.

```text
theorem withdraw (amount : Nat) (funded : 0 < amount)
```

with

```text
theorem withdraw (amount : Nat)
```

Update the input pin to `33387801809a4e685516a3b73fcf4ffd051d4577eeccbe94d7a43230f554f3a7`.

```console
$ cd /mnt/ai-scratch/mars-next/examples/mars-checklist-jenwpp1_/remove_premise
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- lean +leanprover/lean4:v4.35.0 -DwarningAsError=true EscrowFacts.lean
EscrowFacts.lean:4:60: error: omega could not prove the goal:
No usable constraints found. You may need to unfold definitions so `omega` can see linear arithmetic facts about `Nat` and `Int`, which may also involve multiplication, division, and modular remainder by constants.
Running as unit: run-p825658-i72082797.scope; invocation ID: 4997140985104ba5b5952291a8d8fd3a
[exit 1]
```

In `EscrowFacts.lean`, replace the following text once.

```text
(¬ (0 < amount)) ∧ (¬ (amount - 1 < amount)) :=
  ⟨0, by decide, by decide⟩
```

with

```text
(¬ (0 < amount)) :=
  ⟨0, by decide⟩
```

Update the input pin to `3f88612df87288c7841fdc94527b7d8805ebc76eea039dcf66e17f3f13a71489`.

```console
$ cd /mnt/ai-scratch/mars-next/examples/mars-checklist-jenwpp1_/drop_certificate
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- lean +leanprover/lean4:v4.35.0 -DwarningAsError=true EscrowFacts.lean
Running as unit: run-p825746-i72075120.scope; invocation ID: 2e9d2201403a4e78b3aa50192eb11db6
[exit 0]
```

```console
$ cd /mnt/ai-scratch/mars-next/examples/mars-checklist-jenwpp1_/drop_certificate
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- /usr/bin/python3 -B /home/hoskinson/moonbit-agentic-platform/mars-next/tools/mars1/mars1.py audit obligations.mars
Running as unit: run-p825841-i72075129.scope; invocation ID: eed7ab1ced5449d4ba2427c798f7acba
/mnt/ai-scratch/mars-next/examples/mars-checklist-jenwpp1_/drop_certificate/obligations.mars:166:3 fidelity [Debit] CHECKED Debit Escrow.withdraw against marsRow_4465626974 axioms=#[propext, Quot.sound] trust=#[axiom Quot.sound, axiom propext, extern Array.emptyWithCapacity, extern Array.getInternal, extern Array.mk, extern Array.push, extern Array.size, extern Array.toList, extern ByteArray.emptyWithCapacity, extern ByteArray.mk, extern ByteArray.push, extern ByteArray.size, extern Char.ofNatAux, extern Int.add, extern Int.decEq, extern Int.decLe, extern Int.decLt, extern Int.decNonneg, extern Int.ediv, extern Int.emod, extern Int.mul, extern Int.natAbs, extern Int.neg, extern Int.negSucc, extern Int.ofNat, extern Int.sub, extern Nat.add, extern Nat.beq, extern Nat.ble, extern Nat.decEq, extern Nat.decLe, extern Nat.decLt, extern Nat.div, extern Nat.gcd, extern Nat.gcd._unary, extern Nat.land, extern Nat.mod, extern Nat.modCore, extern Nat.mul, extern Nat.pow, extern Nat.pred, extern Nat.shiftRight, extern Nat.sub, extern String.Internal.append, extern String.hash, extern String.ofByteArray, extern String.ofList, extern String.toByteArray, extern String.utf8ByteSize, extern System.Platform.getNumBits, extern UInt32.ofBitVec, extern UInt32.toBitVec, extern UInt32.toNat, extern UInt64.ofBitVec, extern UInt64.ofNatLT, extern UInt8.ofBitVec, extern UInt8.ofNat, extern USize.ofBitVec, extern USize.ofNat, extern USize.ofNatLT, extern USize.repr, extern USize.toBitVec, extern USize.toNat, extern mixHash, extern panicCore, implemented_by Lean.Name.anonymous, implemented_by Lean.Name.casesOn, implemented_by Lean.Name.hash, implemented_by Lean.Name.num, implemented_by Lean.Name.str, implemented_by Nat.repr, unsafe Lean.Name.anonymous._override, unsafe Lean.Name.casesOn._override, unsafe Lean.Name.hash._override, unsafe Lean.Name.num._override, unsafe Lean.Name.str._override, unsafe lcProof, unsafe unsafeCast, unsafe unsafeCast._proof_1]
CHECKED Debit/witness Escrow.fundedWitness against marsRow_4465626974Witness axioms=#[] trust=#[extern Nat.add, extern Nat.beq, extern Nat.ble, extern Nat.decLe, extern Nat.decLt]
/mnt/ai-scratch/mars-next/examples/mars-lean-cnn9y8p0/MarsGenerated.lean:29:0: error: MARS Debit/drop/funded: type mismatch for Escrow.fundedDrop against marsRow_4465626974Drop66756e646564
OWED JournalMonotone marsRow_4a6f75726e616c4d6f6e6f746f6e65 : ∀ (previous incoming : Nat), previous ≤ Escrow.record previous incoming
OWED JournalReplay marsRow_4a6f75726e616c5265706c6179 : ∀ (previous incoming : Nat), Escrow.record (Escrow.record previous incoming) incoming = Escrow.record previous incoming
OWED JournalReorder marsRow_4a6f75726e616c52656f72646572 : ∀ (previous incoming other : Nat),
  Escrow.record (Escrow.record previous incoming) other = Escrow.record (Escrow.record previous other) incoming Correct the indicated field and rerun the checker.
[exit 1]
```

## 7. Substitute a closed conclusion


In `obligations.mars`, replace the following text once.

```text
THE `withdraw` SHALL PROVE `amount - 1 < amount`
```

with

```text
THE `withdraw` SHALL PROVE `True`
```

```console
$ cd /mnt/ai-scratch/mars-next/examples/mars-checklist-jenwpp1_/closed_prop
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- /usr/bin/python3 -B /home/hoskinson/moonbit-agentic-platform/mars-next/tools/mars1/mars1.py check obligations.mars --fresh --format json
{
  "ok": false,
  "diagnostics": [
    {
      "file": "/mnt/ai-scratch/mars-next/examples/mars-checklist-jenwpp1_/closed_prop/obligations.mars",
      "line": 165,
      "col": 3,
      "code": "closed-prop",
      "severity": "error",
      "block": "Debit",
      "message": "The conclusion has no subject dependency.",
      "hint": "Correct the indicated field and rerun the checker."
    }
  ]
}
Running as unit: run-p827026-i72110780.scope; invocation ID: 8e5e2cf8327e41808259cc55a2ce2bb1
[exit 1]
```

## 8. Weaken a WHERE premise


In `obligations.mars`, replace the following text once.

```text
WHERE funded : `0 < amount`
```

with

```text
WHERE funded : `0 ≤ amount`
```

```console
$ cd /mnt/ai-scratch/mars-next/examples/mars-checklist-jenwpp1_/weaken_where
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- /usr/bin/python3 -B /home/hoskinson/moonbit-agentic-platform/mars-next/tools/mars1/mars1.py audit obligations.mars
Running as unit: run-p827354-i72075238.scope; invocation ID: e6be4de8005d4e13b59b7caacac56948
/mnt/ai-scratch/mars-next/examples/mars-checklist-jenwpp1_/weaken_where/obligations.mars:166:3 fidelity [Debit] /mnt/ai-scratch/mars-next/examples/mars-lean-_q1notyq/MarsGenerated.lean:16:0: error: MARS Debit: type mismatch for Escrow.withdraw against marsRow_4465626974
/mnt/ai-scratch/mars-next/examples/mars-lean-_q1notyq/MarsGenerated.lean:24:0: error: MARS Debit/witness: type mismatch for Escrow.fundedWitness against marsRow_4465626974Witness
/mnt/ai-scratch/mars-next/examples/mars-lean-_q1notyq/MarsGenerated.lean:29:0: error: MARS Debit/drop/funded: type mismatch for Escrow.fundedDrop against marsRow_4465626974Drop66756e646564
OWED JournalMonotone marsRow_4a6f75726e616c4d6f6e6f746f6e65 : ∀ (previous incoming : Nat), previous ≤ Escrow.record previous incoming
OWED JournalReplay marsRow_4a6f75726e616c5265706c6179 : ∀ (previous incoming : Nat), Escrow.record (Escrow.record previous incoming) incoming = Escrow.record previous incoming
OWED JournalReorder marsRow_4a6f75726e616c52656f72646572 : ∀ (previous incoming other : Nat),
  Escrow.record (Escrow.record previous incoming) other = Escrow.record (Escrow.record previous other) incoming Correct the indicated field and rerun the checker.
[exit 1]
```

## 9. Audit a partial module with three typed obligations


```console
$ cd /home/hoskinson/moonbit-agentic-platform/mars-next/examples/token_escrow
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- /usr/bin/python3 -B /home/hoskinson/moonbit-agentic-platform/mars-next/tools/mars1/mars1.py emit-lean obligations.mars -o /mnt/ai-scratch/mars-next/examples/mars-checklist-jenwpp1_/Obligations.lean
Running as unit: run-p828539-i72075317.scope; invocation ID: 35b3e6cc174c4af9b4a429a23abce402
[exit 0]
```

```console
$ cd /home/hoskinson/moonbit-agentic-platform/mars-next/examples/token_escrow
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- /usr/bin/python3 -B /home/hoskinson/moonbit-agentic-platform/mars-next/tools/mars1/mars1.py audit obligations.mars
CHECKED Debit Escrow.withdraw against marsRow_4465626974 axioms=#[propext, Quot.sound] trust=#[axiom Quot.sound, axiom propext, extern Array.emptyWithCapacity, extern Array.getInternal, extern Array.mk, extern Array.push, extern Array.size, extern Array.toList, extern ByteArray.emptyWithCapacity, extern ByteArray.mk, extern ByteArray.push, extern ByteArray.size, extern Char.ofNatAux, extern Int.add, extern Int.decEq, extern Int.decLe, extern Int.decLt, extern Int.decNonneg, extern Int.ediv, extern Int.emod, extern Int.mul, extern Int.natAbs, extern Int.neg, extern Int.negSucc, extern Int.ofNat, extern Int.sub, extern Nat.add, extern Nat.beq, extern Nat.ble, extern Nat.decEq, extern Nat.decLe, extern Nat.decLt, extern Nat.div, extern Nat.gcd, extern Nat.gcd._unary, extern Nat.land, extern Nat.mod, extern Nat.modCore, extern Nat.mul, extern Nat.pow, extern Nat.pred, extern Nat.shiftRight, extern Nat.sub, extern String.Internal.append, extern String.hash, extern String.ofByteArray, extern String.ofList, extern String.toByteArray, extern String.utf8ByteSize, extern System.Platform.getNumBits, extern UInt32.ofBitVec, extern UInt32.toBitVec, extern UInt32.toNat, extern UInt64.ofBitVec, extern UInt64.ofNatLT, extern UInt8.ofBitVec, extern UInt8.ofNat, extern USize.ofBitVec, extern USize.ofNat, extern USize.ofNatLT, extern USize.repr, extern USize.toBitVec, extern USize.toNat, extern mixHash, extern panicCore, implemented_by Lean.Name.anonymous, implemented_by Lean.Name.casesOn, implemented_by Lean.Name.hash, implemented_by Lean.Name.num, implemented_by Lean.Name.str, implemented_by Nat.repr, unsafe Lean.Name.anonymous._override, unsafe Lean.Name.casesOn._override, unsafe Lean.Name.hash._override, unsafe Lean.Name.num._override, unsafe Lean.Name.str._override, unsafe lcProof, unsafe unsafeCast, unsafe unsafeCast._proof_1]
CHECKED Debit/witness Escrow.fundedWitness against marsRow_4465626974Witness axioms=#[] trust=#[extern Nat.add, extern Nat.beq, extern Nat.ble, extern Nat.decLe, extern Nat.decLt]
CHECKED Debit/drop/funded Escrow.fundedDrop against marsRow_4465626974Drop66756e646564 axioms=#[] trust=#[extern Nat.add, extern Nat.beq, extern Nat.ble, extern Nat.decLe, extern Nat.decLt, extern Nat.pred, extern Nat.sub]
OWED JournalMonotone marsRow_4a6f75726e616c4d6f6e6f746f6e65 : ∀ (previous incoming : Nat), instLENat.le previous (Escrow.record previous incoming)
OWED JournalReplay marsRow_4a6f75726e616c5265706c6179 : ∀ (previous incoming : Nat),
  Eq (Escrow.record (Escrow.record previous incoming) incoming) (Escrow.record previous incoming)
OWED JournalReorder marsRow_4a6f75726e616c52656f72646572 : ∀ (previous incoming other : Nat),
  Eq (Escrow.record (Escrow.record previous incoming) other) (Escrow.record (Escrow.record previous other) incoming)

CHECKED Conservation token_escrow.inv_conserved_holds
CHECKED NoOverdraft token_escrow.inv_nonnegative_holds
CHECKED DeliveryReceipt token_escrow.inv_receipted_holds
CHECKED CombinedSafety token_escrow.inv_all_holds
Running as unit: run-p828908-i72099051.scope; invocation ID: 34b480ffac964b8da52a81dc245caee0
[exit 0]
```

```console
$ cd /home/hoskinson/moonbit-agentic-platform/mars-next/examples/token_escrow
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- /usr/bin/python3 -B /home/hoskinson/moonbit-agentic-platform/mars-next/tools/mars1/mars1.py status obligations.mars --json --audit
{
  "counts": {
    "MUST": {
      "model": {
        "model-proved": 4
      },
      "implementation": {
        "implementation-proved": 1,
        "owed": 3
      }
    }
  },
  "release_ready": false,
  "blockers": [
    "JournalMonotone",
    "JournalReplay",
    "JournalReorder"
  ],
  "gates": [],
  "closure": {
    "unconditional": [
      "CombinedSafety",
      "Conservation",
      "Debit",
      "DeliveryReceipt",
      "NoOverdraft"
    ],
    "under_premises": []
  }
}
Running as unit: run-p840456-i72076129.scope; invocation ID: a6128ec255174c1caccab33b269337af
[exit 0]
```

## 10. Run from a renamed project with no Python glue


```console
$ cd /mnt/ai-scratch/mars-next/examples/mars-checklist-jenwpp1_/fresh-project
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- /usr/bin/python3 -B /home/hoskinson/moonbit-agentic-platform/mars-next/tools/mars1/mars1.py check obligations.mars --fresh
OK IndependentProject
Running as unit: run-p848723-i72076690.scope; invocation ID: ea41d09b37874ed6a2ba295353e4ba90
[exit 0]
```

```console
$ cd /mnt/ai-scratch/mars-next/examples/mars-checklist-jenwpp1_/fresh-project
$ systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- /usr/bin/python3 -B /home/hoskinson/moonbit-agentic-platform/mars-next/tools/mars1/mars1.py coverage obligations.mars --format json
[
  {
    "id": "ESC-001",
    "uid": "96e708c6-1190-4f00-b2f9-90f1dcf85f96",
    "module": "IndependentProject",
    "digest": "sha256-ears-utf8-v1:a51aa484d29771291ffc32d175fc77ee086401e95f761b2f2b5fe2c608f02053",
    "rows": [
      "Conservation"
    ],
    "observations": [],
    "priorities": [
      "MUST"
    ]
  },
  {
    "id": "ESC-002",
    "uid": "d5ce0655-692c-4c1f-a255-61bd0312e4e2",
    "module": "IndependentProject",
    "digest": "sha256-ears-utf8-v1:7e8bb841e0dbfdac969e7af3b00abd4fd65f7c22dff21e0880261bd58af6235b",
    "rows": [
      "NoOverdraft"
    ],
    "observations": [],
    "priorities": [
      "MUST"
    ]
  },
  {
    "id": "ESC-003",
    "uid": "f699dbee-ff94-4bbc-a91f-7d753c8ede20",
    "module": "IndependentProject",
    "digest": "sha256-ears-utf8-v1:2502fb9bb7adc84317afd7cb92e579c13b952cff0acaee7eb210e4bbb380cf9d",
    "rows": [
      "DeliveryReceipt"
    ],
    "observations": [],
    "priorities": [
      "MUST"
    ]
  },
  {
    "id": "ESC-004",
    "uid": "deb039ae-2c92-43f1-8f43-e03ae7ec0c41",
    "module": "IndependentProject",
    "digest": "sha256-ears-utf8-v1:8d97805747e18559dbbc7ba0365defd5f354c7a686fb49f618cba4f034e3907f",
    "rows": [
      "CombinedSafety"
    ],
    "observations": [],
    "priorities": [
      "MUST"
    ]
  },
  {
    "id": "ESC-005",
    "uid": "ddf5c076-b4ec-46f4-8caa-659763e00abe",
    "module": "IndependentProject",
    "digest": "sha256-ears-utf8-v1:13bebbf8f378159baf4556d69aff02b8507f3c51e379d004d02565985bfbfaa8",
    "rows": [
      "Debit"
    ],
    "observations": [],
    "priorities": [
      "MUST"
    ]
  },
  {
    "id": "ESC-006",
    "uid": "97493ae6-eddb-44eb-a0ae-95a3230589d2",
    "module": "IndependentProject",
    "digest": "sha256-ears-utf8-v1:ee62d638bde380c79cbfc24024da7536be3af992118ba929d5bc764d5424917b",
    "rows": [
      "Conservation"
    ],
    "observations": [],
    "priorities": [
      "MUST"
    ]
  },
  {
    "id": "ESC-007",
    "uid": "06e62b38-9336-4e8f-bb29-01874574c24b",
    "module": "IndependentProject",
    "digest": "sha256-ears-utf8-v1:6bf6943efecd3abd407c15b966705bfe2260a69cf8245954af871b11cd603060",
    "rows": [
      "NoOverdraft"
    ],
    "observations": [],
    "priorities": [
      "MUST"
    ]
  },
  {
    "id": "ESC-008",
    "uid": "63e66275-4a4e-428e-9842-7cdbc48884fd",
    "module": "IndependentProject",
    "digest": "sha256-ears-utf8-v1:8e9b131ae6f0f50ab03a34e4612c4790f45512c3aa7a8bd82c6d438456b8ee3f",
    "rows": [
      "JournalMonotone"
    ],
    "observations": [],
    "priorities": [
      "MUST"
    ]
  },
  {
    "id": "ESC-009",
    "uid": "60e1e6dc-052c-44db-81ed-d1b65f352a70",
    "module": "IndependentProject",
    "digest": "sha256-ears-utf8-v1:22ba8a7e7b2e9c657fb92a0e025e9297214a25077fda97d4077b1b799be7f3eb",
    "rows": [
      "JournalReplay"
    ],
    "observations": [],
    "priorities": [
      "MUST"
    ]
  },
  {
    "id": "ESC-010",
    "uid": "00cbb7b4-e37b-4eee-bd7c-7558b660df7b",
    "module": "IndependentProject",
    "digest": "sha256-ears-utf8-v1:b7d20eb2fb18623103f469455ad813c7b3e68a33d02e8f3e304d0714c1d41a67",
    "rows": [
      "JournalReorder"
    ],
    "observations": [],
    "priorities": [
      "MUST"
    ]
  }
]
Running as unit: run-p851293-i72100602.scope; invocation ID: f3ed70fab4e548e881328b680847a950
[exit 0]
```

The renamed project passed with its original Quint, Lean and DrWatt files.

## Release input hashes

The SHA-256 values matched before and after the complete run. Paths are relative to the repository root.

```text
60d93a1b61aaab508e47b8d437554ce716b2b5b2e6e2670ec7a1fe32322e2e48  mars-next/tools/mars1/checker.py
4903ade95fe68ad52f7d5511014d02c795a1dea62b2af8ef1fa30090dc72cfe1  mars-next/tools/mars1/interop.py
4f89a8f2d2d204bda91c90a6cbc19314b903ce4499e59165c8aa1452aaab041d  mars-next/tools/mars1/lean_emit.py
f6854c1c45dcdb8cefc0d4c66185a4bcc121843b3175abd9a9523c636cff0549  mars-next/tools/mars1/lexer.py
61c8c4a95890e88dc359a2ffe86c9938b6609f6ba1e36ecea67b13ff0618e53b  mars-next/tools/mars1/mars1.py
60c0140c68994a3b9e6029944028006a56ef2dc28eab5f789d5b2e3601c7ba41  mars-next/tools/mars1/parser.py
90e42c7c2d1c4e0a76239e27ab595facfdeab6d07fe4beff7957b1333ffaa0a8  mars-next/tools/mars1/quint_bind.py
81f462412c167caece317498cfff88290bc6ae7e93fec8aac0c026fb58b9f9c7  mars-next/tools/mars1/quint_exercise.py
d3c29630a2ed0d93c652a01d68d1438849ef8c5052957acc908a54faa6458989  mars-next/tools/mars1/quint_itf.py
30727c4b5452d2357efaea359cbc61b275200f7906412a49131a7beb7d6fcd1d  mars-next/tools/mars1/test_mars1.py
cfcb6873c9170bcb301c470e43370c48deee8ffa95080bdeb6b8fa6b5ab70228  mars-next/tools/mars1/veil_bind.py
57148956c31523a0f0e1817c0b638fb716880dad15eb679005b19edd23cfe78a  mars-next/lean/MarsAudit.lean
1957c29e1d7066ce77d123a4e3a8fb4d6d52fe22315833d9dfe9a9c53d3a04ba  mars-next/examples/verify_checklist.py
```
