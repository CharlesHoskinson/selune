# SQLite adapter and agenda audit

Run `audit.sh` from this directory to repeat validation. Set the shell's working directory to the repository root for individual Selune commands. The check runner uses the actual checkout through SELUNE_DBOS_ROOT because DrWatt copies the change directory. Use a single writer. This is a working-tree review, not a release attestation.

## Findings and corrections

| Requirement | Finding | Implementation and check |
|---|---|---|
| DBOS-001 through DBOS-005 | DBOS completion alone could mask failed checks. | The host checks each exit code and the MoonBit decision before producing evidence. The recovery test commits a failed step and checks that execution stops. |
| DBOS-006 through DBOS-012 | Stored arguments and concurrent recovery could run unintended checks. | Reconstruct the plan from the ID, reject invalid operations and take a per-database lock. The smoke test checks duplicate runs, unknown IDs, lock contention and separate workspace files. |
| DBOS-013 through DBOS-020 | A truncated receipt, changed checkout or redirected database could mislead a caller. | Check step order, identity and completeness on read. Recompute the fingerprint after execution. Reject symlinks at the DBOS directory, file and sidecar paths. Run the Go negative cases and crash fixture. |
| DBOS-021 through DBOS-027 and DBOS-033 | A prompt can lose its acknowledgement. | Reserve its key first. Preserve the cursor until acknowledgement. Simulated pane loss, an ambiguous send, file truncation, item deadlines and closure exercise this boundary. |
| DBOS-028 through DBOS-032 and DBOS-034 | A direct journal conversion could lose in-flight work. | Require a drained queue. Transfer delivery state and clock baselines separately. Test both queues, interrupted commands, negative exits and rollback against disposable databases. |

## Evidence boundaries

DrWatt 0.3.0 revision 852be898b99f5d265ee967272c315d19572f2738 validates the EARS records. The Selune MARS 1.0 auditor uses the bundled MarsAudit.lean, identical to the mars-next copy. The proof catalog is LeanRuntime for Lean 4.35.0. The DBOS proof audit permits only propext, Classical.choice and Quot.sound. The workflow and delivery models assume atomic durable transitions and a single executor. The positive prefix lemma includes a witness and a counterexample when its acceptance premise is removed. No claims rely on a new axiom.

## Implementation audit

The ledger retains all 34 DrWatt statements and their original identities. MARS checks 29 implementation contracts and eight model obligations. The three additional model obligations cover successful prefixes, delivery identity and cursor safety. Run `audit.sh` to check current sources and reproduce the results. Its final command requires all 37 rows to close unconditionally. A directory of earlier receipts cannot pass this check on its own.

| Evidence | What it checks |
|---|---|
| `spec/DbosImplementation.lean` | Planner keys and steps, lock and path policy, client effects, receipt validation, recovery, scheduler, state movement, CLI and rollback. Each premise has a satisfying input and a counterexample after removal. Unconditional statements use concrete inputs for the mandatory existence check. |
| `spec/DbosRefinement.lean` | The Veil reachable states bound prior sends plus a new prompt, require acknowledgement for a committed cursor, determine when to reuse a successful test and prove, and exclude false success. The prefix lemma rules out a truncated successful receipt. |
| `spec/DbosProofAudit.lean` | Lean resolves 86 declarations and checks their axiom closures. The MARS implementation catalog adds the four Lean 4.35.0 Prelude compiler hooks for string equality, byte equality and their data projections. The logical axiom policy is unchanged. |
| `extract.mjs` | Checks the selected source digests, extracts command and path literals, queue sizes, polling interval, batch size and registry settings. Checks expected effect sites in order. A source change requires review before refreshing the pinned Lean header. |
| `conformance.mjs` | Invokes the native planner and checks 192 observed decisions with the Lean kernel, including all 60 UTC minutes, delivery flags, reminder branches, result lengths, operation lists and exit handling. |
| `libs/dbos/proofs/decision.mbt` | Moon Prove checks eight production decisions in both integer modes. The five-minute watch and the three lead ticks run through the same slot command. |
| `check.sh` | Runs the executable requirement checks. The private service test kills and resumes the worker. The transfer fixture runs the switcher's rollback branch under a disposable home with a simulated service manager. It refuses an active replay, checks the restored launcher and CLI and compares both retained database hashes. |

## Fidelity review

The proofs quantify over implementation decisions and typed effect traces. For example, the refusal theorem covers every choice of expected agent and observed pane identity. The host checks the configured agent before reserving the key. The routing tests cover absent and incorrect agents. The source extractor checks the reviewed host text and its digest. It does not translate arbitrary Go or shell control flow into Lean. The MARS audit alone checks the pinned contract files. Run the complete audit to check the associated production sources and executable behavior too.

The source key uses the observed fingerprint. It assumes a collision-resistant hash, stable file reads and colon-free fields. Recovery assumes DBOS returns the durable prefix in order. The lock, queue limits, transaction commit, filesystem operations, command execution and pane acknowledgement depend on the host and SDK. Their implementations have no end-to-end machine proof. The planner comparisons are finite. Preserve the independent timing results and repository-wide Warden findings when evaluating a release.

## Delivery recovery after the beta

The delivery model now distinguishes a documented pre-input refusal from a lost acknowledgement. The failed-state witness reaches a retryable key without a send. A mutation releases a reservation after submission and violates the strengthened unique-delivery invariant. The Lean proof checks that a failed state has zero sends and no reservation. No liveness guarantee assumes an operator will return or history will remain available.

A deferred replay keeps its recipient and body. Unsent ticks coalesce. The worker journals each watch batch before submission. It continues past held batches but only advances the committed cursor over a confirmed prefix. A bounded diagnostic classifier retains recognized transport errors and suppresses untrusted output. The owner notification uses herdr's notification command independently of agent input. Only simulated notifications are exercised in tests.
