// MARS 1.0 Celestial Proof Orrery — extracted from read-only resolved graphs and manifests.
// Pure ES module: no imports, no side effects.

export const DIGEST_PREFIX = "sha256-ears-utf8-v1:";
export const DIGEST_DOMAIN = "drwatt:requirement-statement:v1";

export const DATASET_ORDER = ["token_escrow", "selune_commit_queue"];

export const DATASETS = {
  "token_escrow": {
    "key": "token_escrow",
    "module": "TokenEscrow",
    "version": "1.0.0",
    "path": "mars-next/examples/token_escrow/obligations.mars",
    "module_sha256": "f46d2a8bde302e6d4c0d9b12713a15615865b6726df9f7242d07ac16348a4d86",
    "label": "Token escrow",
    "summary": {
      "rows": 12,
      "edges": 16,
      "sources": 10,
      "sources_covered": 10,
      "model_proofs": 4,
      "impl_proofs": 1,
      "outstanding": 3,
      "outstanding_label": "3 typed OWED"
    },
    "nodes": [
      {
        "id": "LeanRuntime",
        "kind": "trust",
        "level": 0,
        "state": "recorded",
        "status": "recorded",
        "scope": null,
        "priority": null,
        "proof": null,
        "the": null,
        "covers": [],
        "row_hash": "44ed9b812e76fbf2657da70c20a2913b6c9f847139cd6fba95196fa1a9f42818",
        "owner": null,
        "note": "Compiler hooks inspected by the Lean 4.35.0 audit of the model proof. The kernel uses standard logical axioms.",
        "detail": "77 compiler hooks (63 extern, 6 implemented_by, 8 unsafe); kernel uses standard logical axioms"
      },
      {
        "id": "Numerals",
        "kind": "constants",
        "level": 0,
        "state": "recorded",
        "status": "recorded",
        "scope": null,
        "priority": null,
        "proof": null,
        "the": null,
        "covers": [],
        "row_hash": "814d8343e89bdd3540b6a5f933a4de59a8de7d48fa2a3e6e64d45c669ea963da",
        "owner": null,
        "note": null,
        "detail": "math 0, 1"
      },
      {
        "id": "JournalRuntime",
        "kind": "trust",
        "level": 0,
        "state": "recorded",
        "status": "recorded",
        "scope": null,
        "priority": null,
        "proof": null,
        "the": null,
        "covers": [],
        "row_hash": "72f6a37c181d05d7724035b2971630dfc2a999dd31caf0df7c95ee68c5428684",
        "owner": null,
        "note": null,
        "detail": "4 compiler hooks (extern Nat.add, Nat.beq, Nat.ble, Nat.decLe)"
      },
      {
        "id": "Protocol",
        "kind": "quint",
        "level": 1,
        "state": "evidence",
        "status": "recorded",
        "scope": null,
        "priority": null,
        "proof": null,
        "the": null,
        "covers": [],
        "row_hash": "3745829d68c09e194cf831164dc1b51fc9e94a625e0049ce33c3fc9bfc199ac6",
        "owner": null,
        "note": null,
        "detail": "mode exhaustive; witness wit_settled; checks inv_conserved, inv_nonnegative, inv_receipted, inv_all; 2 mutants; 12 matrix cells"
      },
      {
        "id": "Conservation",
        "kind": "requirement",
        "level": 2,
        "state": "discharged",
        "status": "stubbed",
        "scope": "model",
        "priority": "MUST",
        "proof": "veil token_escrow.inv_conserved_holds from quint Protocol invariant inv_conserved",
        "the": "THE `inv_conserved` SHALL PROVE `holds% inv_conserved`",
        "covers": [
          "ESC-001",
          "ESC-006"
        ],
        "row_hash": "68f6df5ba3c11ae2d4e37aaf24e0fd87efe0845730b635f434e2b157ae5db198",
        "owner": null,
        "note": null,
        "detail": "Inductive Veil/Lean 4 model proof over all reachable states of Protocol; covers ESC-001, ESC-006"
      },
      {
        "id": "NoOverdraft",
        "kind": "requirement",
        "level": 2,
        "state": "discharged",
        "status": "stubbed",
        "scope": "model",
        "priority": "MUST",
        "proof": "veil token_escrow.inv_nonnegative_holds from quint Protocol invariant inv_nonnegative",
        "the": "THE `inv_nonnegative` SHALL PROVE `holds% inv_nonnegative`",
        "covers": [
          "ESC-002",
          "ESC-007"
        ],
        "row_hash": "7fd20fefa140672fdc7c4f1179492f457cc7c0803deebce877883085d6e727cf",
        "owner": null,
        "note": null,
        "detail": "Inductive Veil/Lean 4 model proof over all reachable states of Protocol; covers ESC-002, ESC-007"
      },
      {
        "id": "DeliveryReceipt",
        "kind": "requirement",
        "level": 2,
        "state": "discharged",
        "status": "stubbed",
        "scope": "model",
        "priority": "MUST",
        "proof": "veil token_escrow.inv_receipted_holds from quint Protocol invariant inv_receipted",
        "the": "THE `inv_receipted` SHALL PROVE `holds% inv_receipted`",
        "covers": [
          "ESC-003"
        ],
        "row_hash": "3da64815388258b1fab4a11c0f2f9e3bc2fc18c91128b6ae7f78e2359fd1b068",
        "owner": null,
        "note": null,
        "detail": "Inductive Veil/Lean 4 model proof over all reachable states of Protocol; covers ESC-003"
      },
      {
        "id": "CombinedSafety",
        "kind": "requirement",
        "level": 2,
        "state": "discharged",
        "status": "stubbed",
        "scope": "model",
        "priority": "MUST",
        "proof": "veil token_escrow.inv_all_holds from quint Protocol invariant inv_all",
        "the": "THE `inv_all` SHALL PROVE `holds% inv_all`",
        "covers": [
          "ESC-004"
        ],
        "row_hash": "5e0aef6590c9213c39e86ba9c79428b9540f5bf8391d5db719f05f4f57f8e04e",
        "owner": null,
        "note": null,
        "detail": "Inductive Veil/Lean 4 conjunction proof (inv_all = inv_conserved, inv_nonnegative, inv_receipted); covers ESC-004"
      },
      {
        "id": "Debit",
        "kind": "requirement",
        "level": 3,
        "state": "discharged",
        "status": "stubbed",
        "scope": "implementation",
        "priority": "MUST",
        "proof": "lean Escrow.withdraw",
        "the": "THE `withdraw` SHALL PROVE `amount - 1 < amount`",
        "covers": [
          "ESC-005"
        ],
        "row_hash": "685940b0bcbacd193a2120f8ea720f70618bb7d25b10dd215de4ac2624ed0148",
        "owner": null,
        "note": null,
        "detail": "subject amount : Nat; WHERE funded : 0 < amount; witness Escrow.fundedWitness; drop funded Escrow.fundedDrop; fidelity exact"
      },
      {
        "id": "JournalMonotone",
        "kind": "requirement",
        "level": 3,
        "state": "owed",
        "status": "signature",
        "scope": "implementation",
        "priority": "MUST",
        "proof": null,
        "the": "THE `JournalMonotone` SHALL PROVE `previous ≤ Escrow.record previous incoming`",
        "covers": [
          "ESC-008"
        ],
        "row_hash": "c746d7b38db8051b918ef189e8a2f1d9f9451f2b338cd3ce500dfb58b4e1ddfd",
        "owner": "Journal maintainers",
        "note": null,
        "detail": "role gap; subject previous, incoming : Nat; typed OWED signature obligation"
      },
      {
        "id": "JournalReplay",
        "kind": "requirement",
        "level": 3,
        "state": "owed",
        "status": "signature",
        "scope": "implementation",
        "priority": "MUST",
        "proof": null,
        "the": "THE `JournalReplay` SHALL PROVE `Escrow.record (Escrow.record previous incoming) incoming = Escrow.record previous incoming`",
        "covers": [
          "ESC-009"
        ],
        "row_hash": "a60e3aa13b9eceeae5b671833bc6ae7df2e4b7760b8b66537cc4ad212f8bd3cf",
        "owner": "Journal maintainers",
        "note": null,
        "detail": "role gap; subject previous, incoming : Nat; typed OWED signature obligation"
      },
      {
        "id": "JournalReorder",
        "kind": "requirement",
        "level": 3,
        "state": "owed",
        "status": "signature",
        "scope": "implementation",
        "priority": "MUST",
        "proof": null,
        "the": "THE `JournalReorder` SHALL PROVE `Escrow.record (Escrow.record previous incoming) other = Escrow.record (Escrow.record previous other) incoming`",
        "covers": [
          "ESC-010"
        ],
        "row_hash": "a68febd0bb91b8c00d6bf47c676f95dca0973a3839a0f9aceac3142a88d64b5d",
        "owner": "Journal maintainers",
        "note": null,
        "detail": "role gap; subject previous, incoming, other : Nat; typed OWED signature obligation"
      }
    ],
    "edges": [
      {
        "from": "Protocol",
        "to": "Conservation",
        "kind": "models"
      },
      {
        "from": "Protocol",
        "to": "NoOverdraft",
        "kind": "models"
      },
      {
        "from": "Protocol",
        "to": "DeliveryReceipt",
        "kind": "models"
      },
      {
        "from": "Protocol",
        "to": "CombinedSafety",
        "kind": "models"
      },
      {
        "from": "Conservation",
        "to": "LeanRuntime",
        "kind": "trust"
      },
      {
        "from": "Conservation",
        "to": "Protocol",
        "kind": "proof"
      },
      {
        "from": "NoOverdraft",
        "to": "LeanRuntime",
        "kind": "trust"
      },
      {
        "from": "NoOverdraft",
        "to": "Protocol",
        "kind": "proof"
      },
      {
        "from": "DeliveryReceipt",
        "to": "LeanRuntime",
        "kind": "trust"
      },
      {
        "from": "DeliveryReceipt",
        "to": "Protocol",
        "kind": "proof"
      },
      {
        "from": "CombinedSafety",
        "to": "LeanRuntime",
        "kind": "trust"
      },
      {
        "from": "CombinedSafety",
        "to": "Protocol",
        "kind": "proof"
      },
      {
        "from": "Debit",
        "to": "LeanRuntime",
        "kind": "trust"
      },
      {
        "from": "JournalMonotone",
        "to": "JournalRuntime",
        "kind": "trust"
      },
      {
        "from": "JournalReplay",
        "to": "JournalRuntime",
        "kind": "trust"
      },
      {
        "from": "JournalReorder",
        "to": "JournalRuntime",
        "kind": "trust"
      },
      {
        "from": "ESC-001",
        "to": "Conservation",
        "kind": "covers"
      },
      {
        "from": "ESC-006",
        "to": "Conservation",
        "kind": "covers"
      },
      {
        "from": "ESC-002",
        "to": "NoOverdraft",
        "kind": "covers"
      },
      {
        "from": "ESC-007",
        "to": "NoOverdraft",
        "kind": "covers"
      },
      {
        "from": "ESC-003",
        "to": "DeliveryReceipt",
        "kind": "covers"
      },
      {
        "from": "ESC-004",
        "to": "CombinedSafety",
        "kind": "covers"
      },
      {
        "from": "ESC-005",
        "to": "Debit",
        "kind": "covers"
      },
      {
        "from": "ESC-008",
        "to": "JournalMonotone",
        "kind": "covers"
      },
      {
        "from": "ESC-009",
        "to": "JournalReplay",
        "kind": "covers"
      },
      {
        "from": "ESC-010",
        "to": "JournalReorder",
        "kind": "covers"
      }
    ],
    "sources": [
      {
        "uid": "96e708c6-1190-4f00-b2f9-90f1dcf85f96",
        "label": "ESC-001",
        "statement": "The escrow model shall conserve one token across the sender, escrow and recipient accounts.",
        "digest": "sha256-ears-utf8-v1:a51aa484d29771291ffc32d175fc77ee086401e95f761b2f2b5fe2c608f02053",
        "covered_by": [
          "Conservation"
        ]
      },
      {
        "uid": "d5ce0655-692c-4c1f-a255-61bd0312e4e2",
        "label": "ESC-002",
        "statement": "The escrow model shall maintain a nonnegative balance in every account.",
        "digest": "sha256-ears-utf8-v1:7e8bb841e0dbfdac969e7af3b00abd4fd65f7c22dff21e0880261bd58af6235b",
        "covered_by": [
          "NoOverdraft"
        ]
      },
      {
        "uid": "f699dbee-ff94-4bbc-a91f-7d753c8ede20",
        "label": "ESC-003",
        "statement": "When the recipient holds a token, the escrow model shall retain a settlement receipt.",
        "digest": "sha256-ears-utf8-v1:2502fb9bb7adc84317afd7cb92e579c13b952cff0acaee7eb210e4bbb380cf9d",
        "covered_by": [
          "DeliveryReceipt"
        ]
      },
      {
        "uid": "deb039ae-2c92-43f1-8f43-e03ae7ec0c41",
        "label": "ESC-004",
        "statement": "The escrow model shall preserve conservation, nonnegative balances and receipted delivery in every reachable state.",
        "digest": "sha256-ears-utf8-v1:8d97805747e18559dbbc7ba0365defd5f354c7a686fb49f618cba4f034e3907f",
        "covered_by": [
          "CombinedSafety"
        ]
      },
      {
        "uid": "ddf5c076-b4ec-46f4-8caa-659763e00abe",
        "label": "ESC-005",
        "statement": "When an account holds a positive balance, the debit operation shall reduce that balance by subtracting one token.",
        "digest": "sha256-ears-utf8-v1:13bebbf8f378159baf4556d69aff02b8507f3c51e379d004d02565985bfbfaa8",
        "covered_by": [
          "Debit"
        ]
      },
      {
        "uid": "97493ae6-eddb-44eb-a0ae-95a3230589d2",
        "label": "ESC-006",
        "statement": "When the sender cancels a locked transfer, the escrow model shall conserve the total token balance.",
        "digest": "sha256-ears-utf8-v1:ee62d638bde380c79cbfc24024da7536be3af992118ba929d5bc764d5424917b",
        "covered_by": [
          "Conservation"
        ]
      },
      {
        "uid": "06e62b38-9336-4e8f-bb29-01874574c24b",
        "label": "ESC-007",
        "statement": "The escrow model shall keep the recipient balance greater than or equal to zero.",
        "digest": "sha256-ears-utf8-v1:6bf6943efecd3abd407c15b966705bfe2260a69cf8245954af871b11cd603060",
        "covered_by": [
          "NoOverdraft"
        ]
      },
      {
        "uid": "63e66275-4a4e-428e-9842-7cdbc48884fd",
        "label": "ESC-008",
        "statement": "When the journal receives a settlement sequence number, the journal shall preserve or increase its acknowledged sequence number.",
        "digest": "sha256-ears-utf8-v1:8e9b131ae6f0f50ab03a34e4612c4790f45512c3aa7a8bd82c6d438456b8ee3f",
        "covered_by": [
          "JournalMonotone"
        ]
      },
      {
        "uid": "60e1e6dc-052c-44db-81ed-d1b65f352a70",
        "label": "ESC-009",
        "statement": "When the journal receives a settlement sequence number twice, the journal shall produce the same acknowledged sequence number as after the first delivery.",
        "digest": "sha256-ears-utf8-v1:22ba8a7e7b2e9c657fb92a0e025e9297214a25077fda97d4077b1b799be7f3eb",
        "covered_by": [
          "JournalReplay"
        ]
      },
      {
        "uid": "00cbb7b4-e37b-4eee-bd7c-7558b660df7b",
        "label": "ESC-010",
        "statement": "When the journal receives two settlement sequence numbers, the journal shall produce the same acknowledged sequence number in either delivery order.",
        "digest": "sha256-ears-utf8-v1:b7d20eb2fb18623103f469455ad813c7b3e68a33d02e8f3e304d0714c1d41a67",
        "covered_by": [
          "JournalReorder"
        ]
      }
    ],
    "mutants": [
      {
        "name": "Duplicated lock",
        "file": "mutants/duplicated.qnt",
        "expect": [
          "inv_conserved",
          "inv_all"
        ],
        "parent": "Protocol"
      },
      {
        "name": "Missing receipt",
        "file": "mutants/unreceipted.qnt",
        "expect": [
          "inv_receipted",
          "inv_all"
        ],
        "parent": "Protocol"
      }
    ]
  },
  "selune_commit_queue": {
    "key": "selune_commit_queue",
    "module": "SeluneQueue",
    "version": "1.0.0",
    "path": "mars-next/examples/selune_commit_queue/obligations.mars",
    "module_sha256": "c4bae9add3919b087e7f72e31aab0fd35c0b9b35e451ffcabbd377faa549da87",
    "label": "Selûne commit queue",
    "summary": {
      "rows": 10,
      "edges": 22,
      "sources": 18,
      "sources_covered": 1,
      "model_proofs": 7,
      "impl_proofs": 0,
      "outstanding": 1,
      "outstanding_label": "1 open refinement"
    },
    "nodes": [
      {
        "id": "LeanRuntime",
        "kind": "trust",
        "level": 0,
        "state": "recorded",
        "status": "recorded",
        "scope": null,
        "priority": null,
        "proof": null,
        "the": null,
        "covers": [],
        "row_hash": "7fa8c65fe3d00bf5313451a289aece379351088e4445667e6b7e8adc42e2f136",
        "owner": null,
        "note": "Compiler hooks inspected by the Lean 4.35.0 audit of the model proof. The kernel uses standard logical axioms.",
        "detail": "78 compiler hooks (64 extern, 6 implemented_by, 8 unsafe; adds extern Int.tdiv); kernel uses standard logical axioms"
      },
      {
        "id": "Queue",
        "kind": "quint",
        "level": 1,
        "state": "evidence",
        "status": "recorded",
        "scope": null,
        "priority": null,
        "proof": null,
        "the": null,
        "covers": [],
        "row_hash": "47c9e15272557bc5a8eed4bc1dd4eca9b643b55d8654064dee07095eac0817dd",
        "owner": null,
        "note": "The finite simulation reaches a cancelled candidate. The seven inductive model proofs quantify over all reachable states.",
        "detail": "mode simulation; bounds { max-steps = 4, max-samples = 100, seed = 2 }; witness w_cancelled; 7 checks; 0 mutants"
      },
      {
        "id": "SafeRevision",
        "kind": "requirement",
        "level": 2,
        "state": "discharged",
        "status": "stubbed",
        "scope": "model",
        "priority": "MUST",
        "proof": "veil commit_queue.inv_no_bad_accepted_revision_holds from quint Queue invariant inv_no_bad_accepted_revision",
        "the": "THE `inv_no_bad_accepted_revision` SHALL PROVE `holds% inv_no_bad_accepted_revision`",
        "covers": [],
        "row_hash": "20169ff0805f1c1f67fc5d5e01e3a809f6db05eef7e93ac2536d1137be3ac8f7",
        "owner": null,
        "note": null,
        "detail": "Inductive Veil/Lean 4 model proof over all reachable states of Queue"
      },
      {
        "id": "ReadSetAtCommit",
        "kind": "requirement",
        "level": 2,
        "state": "discharged",
        "status": "stubbed",
        "scope": "model",
        "priority": "MUST",
        "proof": "veil commit_queue.inv_read_set_matched_at_commit_holds from quint Queue invariant inv_read_set_matched_at_commit",
        "the": "THE `inv_read_set_matched_at_commit` SHALL PROVE `holds% inv_read_set_matched_at_commit`",
        "covers": [],
        "row_hash": "1280d835d0bd86a0adf6544eb128f9dc9c07a49e31da86c5c57582d7fde7c704",
        "owner": null,
        "note": null,
        "detail": "Inductive Veil/Lean 4 model proof over all reachable states of Queue"
      },
      {
        "id": "ClosureEvidence",
        "kind": "requirement",
        "level": 2,
        "state": "discharged",
        "status": "stubbed",
        "scope": "model",
        "priority": "MUST",
        "proof": "veil commit_queue.inv_evidence_matches_closure_holds from quint Queue invariant inv_evidence_matches_closure",
        "the": "THE `inv_evidence_matches_closure` SHALL PROVE `holds% inv_evidence_matches_closure`",
        "covers": [],
        "row_hash": "023410b1e91229f8b430052032dad8ef8ba9961b3b16f933027e4e3103f8fe44",
        "owner": null,
        "note": null,
        "detail": "Inductive Veil/Lean 4 model proof over all reachable states of Queue"
      },
      {
        "id": "AcceptedHistory",
        "kind": "requirement",
        "level": 2,
        "state": "discharged",
        "status": "stubbed",
        "scope": "model",
        "priority": "MUST",
        "proof": "veil commit_queue.inv_no_accepted_commit_lost_holds from quint Queue invariant inv_no_accepted_commit_lost",
        "the": "THE `inv_no_accepted_commit_lost` SHALL PROVE `holds% inv_no_accepted_commit_lost`",
        "covers": [],
        "row_hash": "731fe37089903760300d1c6497b217e405803bbbbce99d18429473fdb69f9932",
        "owner": null,
        "note": null,
        "detail": "Inductive Veil/Lean 4 model proof over all reachable states of Queue"
      },
      {
        "id": "CancelledPublication",
        "kind": "requirement",
        "level": 2,
        "state": "discharged",
        "status": "stubbed",
        "scope": "model",
        "priority": "MUST",
        "proof": "veil commit_queue.inv_cancelled_never_publishes_holds from quint Queue invariant inv_cancelled_never_publishes",
        "the": "THE `inv_cancelled_never_publishes` SHALL PROVE `holds% inv_cancelled_never_publishes`",
        "covers": [],
        "row_hash": "af16d850aedfa1c9e429f43125e9d6d6c06deabc432d1c32cc8d7821410ae4ea",
        "owner": null,
        "note": null,
        "detail": "Inductive Veil/Lean 4 model proof over all reachable states of Queue"
      },
      {
        "id": "FiveInvariants",
        "kind": "requirement",
        "level": 2,
        "state": "discharged",
        "status": "stubbed",
        "scope": "model",
        "priority": "MUST",
        "proof": "veil commit_queue.all_invariants_holds from quint Queue invariant all_invariants",
        "the": "THE `all_invariants` SHALL PROVE `holds% all_invariants`",
        "covers": [],
        "row_hash": "5c2e13951a50e9f44e1e701b08311f44c1c2c99eedc647177abd0bd7875f6df6",
        "owner": null,
        "note": null,
        "detail": "Inductive Veil/Lean 4 model proof of all_invariants over Queue"
      },
      {
        "id": "CombinedSafety",
        "kind": "requirement",
        "level": 2,
        "state": "discharged",
        "status": "stubbed",
        "scope": "model",
        "priority": "MUST",
        "proof": "veil commit_queue.inv_all_holds from quint Queue invariant inv_all",
        "the": "THE `inv_all` SHALL PROVE `holds% inv_all`",
        "covers": [],
        "row_hash": "cc5a600b18e9ff2766f852cb5dbeca86215078e2d172cda43a9e360f66623608",
        "owner": null,
        "note": null,
        "detail": "Inductive Veil/Lean 4 conjunction proof (inv_all over the five queue invariants)"
      },
      {
        "id": "QueueImplementation",
        "kind": "requirement",
        "level": 3,
        "state": "open",
        "status": "open",
        "scope": "implementation",
        "priority": "MUST",
        "proof": null,
        "the": "THE `queueTransitions` SHALL PROVE \"Each implementation transition preserves the five invariants of the commit queue model.\"",
        "covers": [
          "SEL-005"
        ],
        "row_hash": "0ce01db3b14931a612d8af2b13d2583a0945aa3d318ada5dd49dc362c320ed2d",
        "owner": "Merge queue maintainers",
        "note": "The model-level conjunction is @row(CombinedSafety).",
        "detail": "role gap; open prose refinement referencing @row(CombinedSafety); covers SEL-005"
      }
    ],
    "edges": [
      {
        "from": "Queue",
        "to": "SafeRevision",
        "kind": "models"
      },
      {
        "from": "Queue",
        "to": "ReadSetAtCommit",
        "kind": "models"
      },
      {
        "from": "Queue",
        "to": "ClosureEvidence",
        "kind": "models"
      },
      {
        "from": "Queue",
        "to": "AcceptedHistory",
        "kind": "models"
      },
      {
        "from": "Queue",
        "to": "CancelledPublication",
        "kind": "models"
      },
      {
        "from": "Queue",
        "to": "FiveInvariants",
        "kind": "models"
      },
      {
        "from": "Queue",
        "to": "CombinedSafety",
        "kind": "models"
      },
      {
        "from": "SafeRevision",
        "to": "LeanRuntime",
        "kind": "trust"
      },
      {
        "from": "SafeRevision",
        "to": "Queue",
        "kind": "proof"
      },
      {
        "from": "ReadSetAtCommit",
        "to": "LeanRuntime",
        "kind": "trust"
      },
      {
        "from": "ReadSetAtCommit",
        "to": "Queue",
        "kind": "proof"
      },
      {
        "from": "ClosureEvidence",
        "to": "LeanRuntime",
        "kind": "trust"
      },
      {
        "from": "ClosureEvidence",
        "to": "Queue",
        "kind": "proof"
      },
      {
        "from": "AcceptedHistory",
        "to": "LeanRuntime",
        "kind": "trust"
      },
      {
        "from": "AcceptedHistory",
        "to": "Queue",
        "kind": "proof"
      },
      {
        "from": "CancelledPublication",
        "to": "LeanRuntime",
        "kind": "trust"
      },
      {
        "from": "CancelledPublication",
        "to": "Queue",
        "kind": "proof"
      },
      {
        "from": "FiveInvariants",
        "to": "LeanRuntime",
        "kind": "trust"
      },
      {
        "from": "FiveInvariants",
        "to": "Queue",
        "kind": "proof"
      },
      {
        "from": "CombinedSafety",
        "to": "LeanRuntime",
        "kind": "trust"
      },
      {
        "from": "CombinedSafety",
        "to": "Queue",
        "kind": "proof"
      },
      {
        "from": "QueueImplementation",
        "to": "CombinedSafety",
        "kind": "row"
      },
      {
        "from": "SEL-005",
        "to": "QueueImplementation",
        "kind": "covers"
      }
    ],
    "sources": [
      {
        "uid": "60f28257-e024-4520-b40b-68854f9eb6f2",
        "label": "SEL-001",
        "statement": "When the verification suite checks toolchain reproducibility under fixed locale and UTC timezone, the Selune toolchain adapter shall produce byte-identical check diagnostics and interface digests across 3 consecutive clean runs pinned to toolchain.lock.",
        "digest": "sha256-ears-utf8-v1:7024cc2d01f2f13569a95151abbb0f13be570a461f9c7c122e86af4ab769373d",
        "covered_by": []
      },
      {
        "uid": "4cecba7b-cbfe-4400-af5a-579068bf860a",
        "label": "SEL-002",
        "statement": "When a source candidate modifies only function bodies without changing public signatures or trait coherence, the Selune identity engine shall preserve the package InterfaceDigest while updating the definition BodyDigest.",
        "digest": "sha256-ears-utf8-v1:7c4091c6289cd79f35681433c01aa7fc7a2ce53e6aac53567b1c3ae08ba15d6a",
        "covered_by": []
      },
      {
        "uid": "33c3aa94-fa4e-47bd-8c41-0787263d33b2",
        "label": "SEL-003",
        "statement": "When an edit plan conflicts textually with a concurrent symbol rename on a moved head, the Selune edit replay engine shall replay the typed operations semantically and reject incompatible semantic conflicts with explicit LogicalDefId diagnostics.",
        "digest": "sha256-ears-utf8-v1:29ce107cb9f215a20d317a4bb8189115a1adf1a8110b2d6af033de745d6a8b9c",
        "covered_by": []
      },
      {
        "uid": "8f32a41c-769e-49fe-a728-a462752e0aae",
        "label": "SEL-004",
        "statement": "When candidate validation executes in the Bubblewrap sandbox, the Selune evidence cache shall record each outcome strictly within the 10-value status vocabulary without upgrading timeout, failed, cancelled, unsupported, or tool-error results to passed or proved.",
        "digest": "sha256-ears-utf8-v1:7d25809210683dc193e3bbd7e197efcb5378b85627ad35726210dfa50d6090d2",
        "covered_by": []
      },
      {
        "uid": "30bdfc02-3a3f-42da-bcb7-0e076d2ef267",
        "label": "SEL-005",
        "statement": "The Selune merge queue shall uphold all 5 global commit invariants across speculative batches, bisections, read-set replays, cancellations, and reverts with zero accepted bad revisions and zero lost commits.",
        "digest": "sha256-ears-utf8-v1:4de0acdf21343b3880428661d06943a6f094c6a54367ae5fa2ece910fdf6ccc7",
        "covered_by": [
          "QueueImplementation"
        ]
      },
      {
        "uid": "c381eeae-8f4b-426b-aeaa-456887445624",
        "label": "SEL-006",
        "statement": "While managing detached worktree cells under CAS leases, the Selune worktree cell controller shall reclaim abandoned and sealed cells idempotently without deleting live leased cells, losing submitted refs, or modifying unmanaged hand-made worktrees.",
        "digest": "sha256-ears-utf8-v1:bc708221fe90281c2207f1f2776c5f8522e8a7d03fc6c2891c8d0b2562310f7f",
        "covered_by": []
      },
      {
        "uid": "0deef249-be8c-4328-98c2-86da211709fe",
        "label": "SEL-007",
        "statement": "If a candidate weakens tests, snapshots, QuickCheck counts, proof contracts, or operator implementations without a valid spec-only reviewer token, then the Selune integrity gate shall block 100 percent of seeded weakening attacks and report exact violation codes.",
        "digest": "sha256-ears-utf8-v1:03c1b304e2137b0b5d5e251ec0fc533c320b9d2e8166e99113c9134aee571485",
        "covered_by": []
      },
      {
        "uid": "77e00441-f0d9-4482-979c-1e577bc0a075",
        "label": "SEL-008",
        "statement": "If a candidate edit or context query references any path under held_out_tests, then the Selune policy guard shall block the edit and exclude the held-out content from every context pack.",
        "digest": "sha256-ears-utf8-v1:8c3fb16bc0f478d1ed98ecf3296085db81bc649bf0de7db6fe6dbe7a7191b609",
        "covered_by": []
      },
      {
        "uid": "9759e849-bb81-425d-8f73-d822803dc792",
        "label": "SEL-009",
        "statement": "When assembling a moonbit-context-pack/1 bundle, the Selune context builder shall flag 100 percent of prompt-injection canaries, redact 100 percent of secret canaries with 0 false positives on platform SHA-256 digests, and emit byte-identical pack and manifest digests across 3 repeated rebuilds.",
        "digest": "sha256-ears-utf8-v1:f60177f26f0ce4d1ed5fff85f694c379d5bebae1f493a461e217d13796896128",
        "covered_by": []
      },
      {
        "uid": "50598225-2748-4d6b-99e3-5f059b944a6a",
        "label": "SEL-010",
        "statement": "If the optional Graphify knowledge layer is unavailable, stale, or corrupt, then the Selune knowledge adapter shall fail open to compiler-resolved facts without affecting commit correctness and reject all MoonBit source files from non-code extraction.",
        "digest": "sha256-ears-utf8-v1:18bafb50dd74a21f2294360b3a1ae2713e2a0b0fec087cfad28f17ea935fb9f8",
        "covered_by": []
      },
      {
        "uid": "012269c7-c2ce-4321-8d40-8108f6321ba6",
        "label": "SEL-011",
        "statement": "When storing or exporting compiler-resolved facts, the Selune fact store shall enforce all 13 entity types, 12 relation types, and 8 non-merged provenance classes while sharing unchanged package shards across revisions.",
        "digest": "sha256-ears-utf8-v1:f4cb7b3462cb173b5c5a9d5e39495e6e8b5005f6a3afc39830fe3b644dff3ba6",
        "covered_by": []
      },
      {
        "uid": "add8b0a5-c57e-425a-b22d-1a62ab44df0b",
        "label": "SEL-012",
        "statement": "When serving agent queries over CLI or stateless MCP transport, the Selune agent interface shall expose deterministic context, impact, validation, commit, and revert operations backed by volatile-zeroized C crypto FFI.",
        "digest": "sha256-ears-utf8-v1:a938af8930a23d2266d9c9f492182559ae400fc73bf04d0ade5041532e4ee0ad",
        "covered_by": []
      },
      {
        "uid": "1b97b3bf-bd99-4fd5-8075-1eadf92a5a19",
        "label": "SC-001",
        "statement": "When initialized with a 64-bit seed, the SeluneCraft world generator shall construct 49 deterministic chunks totaling 602112 voxels across 13 block types and mark adjacent chunks dirty for every boundary block edit.",
        "digest": "sha256-ears-utf8-v1:f42cd35abc67ca4670c6d9438c27378d4007778ed870a7b6abc03f6126a92ebf",
        "covered_by": []
      },
      {
        "uid": "b36985a9-e72f-4f9e-acfd-3a9a8415fd64",
        "label": "SC-002",
        "statement": "When meshing a dirty chunk, the SeluneCraft chunk mesher shall emit 9-float vertices into separate solid and water buffers, cull internal opaque neighbor faces, and compute 4-corner smooth ambient occlusion with diagonal flip.",
        "digest": "sha256-ears-utf8-v1:893216e2698c545b6d22ef59143ed9f4097ba9d0d3855a7e052e2d820a1d13a7",
        "covered_by": []
      },
      {
        "uid": "c6f0647d-0741-4f1b-98b8-dda8a31990c5",
        "label": "SC-003",
        "statement": "When stepping player movement or raycasting up to 7.0 blocks, the SeluneCraft physics engine shall resolve per-axis swept AABB collisions, reject breaking bedrock block 12, and reject placing a block overlapping the player bounding box.",
        "digest": "sha256-ears-utf8-v1:2ac6162cceb4cd94251897c7247c705fd666134c55ead3a8fb3ef3db1beff1b4",
        "covered_by": []
      },
      {
        "uid": "39692fcc-1af4-4d6a-ae8f-e7586ffe2e18",
        "label": "SC-004",
        "statement": "When compiled for the browser JavaScript target, the SeluneCraft web bridge shall export all 9 engine functions returning JSON HUD state, chunk mesh payloads, and benchmark metrics.",
        "digest": "sha256-ears-utf8-v1:d1ab4d2b8b1c4a08fcecc3fb556b946f568491c636ee614f974f928f089831c2",
        "covered_by": []
      },
      {
        "uid": "675f4ee3-ee11-4044-8f80-8a4ce8a6a491",
        "label": "SC-005",
        "statement": "When the operator toggles the B benchmark hotkey or button, the SeluneCraft benchmark HUD shall display 10 Hz rolling 120-frame FPS, p50/p95/p99 frame time sparkline, MoonBit step and mesh timings, quad counts, culling ratio, draw calls, and verified Selune telemetry.",
        "digest": "sha256-ears-utf8-v1:cd497d1a803d0edfdb1d51f074960caab82e63b85a05bc0a2c7959753ce6659d",
        "covered_by": []
      },
      {
        "uid": "37602cd8-26ea-479e-9ea2-f1ad4c6da8ae",
        "label": "SC-006",
        "statement": "When invoked with a positive iteration count, the SeluneCraft micro-benchmark kernel shall execute deterministic raycasts, physics steps, and chunk remeshes in MoonBit and return exact operation and quad counts as JSON.",
        "digest": "sha256-ears-utf8-v1:92970bde5ace62ea0da4c210b1190a3185c5c2ae4f93f91b4f45c01de7fb2644",
        "covered_by": []
      }
    ],
    "mutants": []
  }
};

export const STALE_DEMO = {
  "token_escrow": {
    "source_label": "ESC-001",
    "statement": "The escrow model shall conserve one token across the sender, escrow and recipient accounts.",
    "digest": "sha256-ears-utf8-v1:a51aa484d29771291ffc32d175fc77ee086401e95f761b2f2b5fe2c608f02053",
    "rows": [
      "Conservation"
    ],
    "line": 123,
    "col": 3,
    "block": "Conservation",
    "message": "Changed requirement ESC-001.",
    "hint": "Review the revised statement and bind its current statement_digest."
  },
  "selune_commit_queue": {
    "source_label": "SEL-005",
    "statement": "The Selune merge queue shall uphold all 5 global commit invariants across speculative batches, bisections, read-set replays, cancellations, and reverts with zero accepted bad revisions and zero lost commits.",
    "digest": "sha256-ears-utf8-v1:4de0acdf21343b3880428661d06943a6f094c6a54367ae5fa2ece910fdf6ccc7",
    "rows": [
      "QueueImplementation"
    ],
    "line": 181,
    "col": 3,
    "block": "QueueImplementation",
    "message": "Changed requirement SEL-005.",
    "hint": "Review the revised statement and bind its current statement_digest."
  }
};

export const LEAN_RUNTIME_HOOKS = {
  "selune_commit_queue": [
    "extern Array.emptyWithCapacity",
    "extern Array.getInternal",
    "extern Array.mk",
    "extern Array.push",
    "extern Array.size",
    "extern Array.toList",
    "extern ByteArray.emptyWithCapacity",
    "extern ByteArray.mk",
    "extern ByteArray.push",
    "extern ByteArray.size",
    "extern Char.ofNatAux",
    "extern Int.add",
    "extern Int.decEq",
    "extern Int.decLe",
    "extern Int.decLt",
    "extern Int.decNonneg",
    "extern Int.ediv",
    "extern Int.emod",
    "extern Int.mul",
    "extern Int.natAbs",
    "extern Int.neg",
    "extern Int.negSucc",
    "extern Int.ofNat",
    "extern Int.sub",
    "extern Int.tdiv",
    "extern Nat.add",
    "extern Nat.beq",
    "extern Nat.ble",
    "extern Nat.decEq",
    "extern Nat.decLe",
    "extern Nat.decLt",
    "extern Nat.div",
    "extern Nat.gcd",
    "extern Nat.gcd._unary",
    "extern Nat.land",
    "extern Nat.mod",
    "extern Nat.modCore",
    "extern Nat.mul",
    "extern Nat.pow",
    "extern Nat.pred",
    "extern Nat.shiftRight",
    "extern Nat.sub",
    "extern String.Internal.append",
    "extern String.hash",
    "extern String.ofByteArray",
    "extern String.ofList",
    "extern String.toByteArray",
    "extern String.utf8ByteSize",
    "extern System.Platform.getNumBits",
    "extern UInt32.ofBitVec",
    "extern UInt32.toBitVec",
    "extern UInt32.toNat",
    "extern UInt64.ofBitVec",
    "extern UInt64.ofNatLT",
    "extern UInt8.ofBitVec",
    "extern UInt8.ofNat",
    "extern USize.ofBitVec",
    "extern USize.ofNat",
    "extern USize.ofNatLT",
    "extern USize.repr",
    "extern USize.toBitVec",
    "extern USize.toNat",
    "extern mixHash",
    "extern panicCore",
    "implemented_by Lean.Name.anonymous",
    "implemented_by Lean.Name.casesOn",
    "implemented_by Lean.Name.hash",
    "implemented_by Lean.Name.num",
    "implemented_by Lean.Name.str",
    "implemented_by Nat.repr",
    "unsafe Lean.Name.anonymous._override",
    "unsafe Lean.Name.casesOn._override",
    "unsafe Lean.Name.hash._override",
    "unsafe Lean.Name.num._override",
    "unsafe Lean.Name.str._override",
    "unsafe lcProof",
    "unsafe unsafeCast",
    "unsafe unsafeCast._proof_1"
  ],
  "token_escrow": [
    "extern Array.emptyWithCapacity",
    "extern Array.getInternal",
    "extern Array.mk",
    "extern Array.push",
    "extern Array.size",
    "extern Array.toList",
    "extern ByteArray.emptyWithCapacity",
    "extern ByteArray.mk",
    "extern ByteArray.push",
    "extern ByteArray.size",
    "extern Char.ofNatAux",
    "extern Int.add",
    "extern Int.decEq",
    "extern Int.decLe",
    "extern Int.decLt",
    "extern Int.decNonneg",
    "extern Int.ediv",
    "extern Int.emod",
    "extern Int.mul",
    "extern Int.natAbs",
    "extern Int.neg",
    "extern Int.negSucc",
    "extern Int.ofNat",
    "extern Int.sub",
    "extern Nat.add",
    "extern Nat.beq",
    "extern Nat.ble",
    "extern Nat.decEq",
    "extern Nat.decLe",
    "extern Nat.decLt",
    "extern Nat.div",
    "extern Nat.gcd",
    "extern Nat.gcd._unary",
    "extern Nat.land",
    "extern Nat.mod",
    "extern Nat.modCore",
    "extern Nat.mul",
    "extern Nat.pow",
    "extern Nat.pred",
    "extern Nat.shiftRight",
    "extern Nat.sub",
    "extern String.Internal.append",
    "extern String.hash",
    "extern String.ofByteArray",
    "extern String.ofList",
    "extern String.toByteArray",
    "extern String.utf8ByteSize",
    "extern System.Platform.getNumBits",
    "extern UInt32.ofBitVec",
    "extern UInt32.toBitVec",
    "extern UInt32.toNat",
    "extern UInt64.ofBitVec",
    "extern UInt64.ofNatLT",
    "extern UInt8.ofBitVec",
    "extern UInt8.ofNat",
    "extern USize.ofBitVec",
    "extern USize.ofNat",
    "extern USize.ofNatLT",
    "extern USize.repr",
    "extern USize.toBitVec",
    "extern USize.toNat",
    "extern mixHash",
    "extern panicCore",
    "implemented_by Lean.Name.anonymous",
    "implemented_by Lean.Name.casesOn",
    "implemented_by Lean.Name.hash",
    "implemented_by Lean.Name.num",
    "implemented_by Lean.Name.str",
    "implemented_by Nat.repr",
    "unsafe Lean.Name.anonymous._override",
    "unsafe Lean.Name.casesOn._override",
    "unsafe Lean.Name.hash._override",
    "unsafe Lean.Name.num._override",
    "unsafe Lean.Name.str._override",
    "unsafe lcProof",
    "unsafe unsafeCast",
    "unsafe unsafeCast._proof_1"
  ],
  "queue_only": [
    "extern Int.tdiv"
  ]
};
