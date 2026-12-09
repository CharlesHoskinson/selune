# Hearth owner questions: council record and second-pass review (2026-12-09)

This folder holds the record that the Hearth OpenSpec changes cite as `run/council/DECISIONS.md` (the run folder copy). It is copied here so the branch carries it.

- QUESTIONS.md, HTD-QUESTIONS.md: the question packet the three blinded seats answered (52 questions).
- DECISIONS.md: the ruling for each question, the three seat answers and the recorded dissent. The rulings are advisory council output adopted by the lead under the owner's instruction to answer the questions by council; merge and release stay with the owner.

## Review after the second pass

A fresh seeded sample (seed 20261211, 20 requirements from each of the nine Hearth changes, 180 in all) was checked against Bevy v0.20.1 source by two model families.

| Reviewer | Statement correct | Partial | Wrong | Unverifiable | Citation correct |
|---|---|---|---|---|---|
| Codex (GPT-6.2 Sol high) | 120 | 53 | 5 | 2 | 160 |
| Muse (Wonder high) | 167 | 9 | 4 | 0 | 176 |

The reviewers judge fidelity to Bevy, so a requirement that states a fixed Bevy bug ("Deviation from Bevy v0.20.1", council rule Q5-rule) scores partial or wrong by design. 20 of the 180 sampled requirements carry such a line, and every one of them was scored non-correct by Codex, including all five Codex "wrong" verdicts (HRF-221, HRF-240, HRF-242, HRF-247, HXT-185). Without them, Codex scored 120 of 160 correct, 38 partial, 2 unverifiable and 0 wrong.

Codex per change (statements):

| Change | Verdicts |
|---|---|
| HEA | {"correct":12,"partial":6,"unverifiable":2} |
| HEB | {"partial":5,"correct":15} |
| HFD | {"partial":7,"correct":13} |
| HRF | {"correct":10,"partial":6,"wrong":4} |
| HAS | {"correct":15,"partial":5} |
| HRN | {"correct":14,"partial":6} |
| HUI | {"correct":12,"partial":8} |
| HTD | {"correct":15,"partial":5} |
| HXT | {"correct":14,"partial":5,"wrong":1} |

Earlier samples (different seeds, Codex): after the first draft 105 of 180 correct; after the first correction pass 128 of 180.
