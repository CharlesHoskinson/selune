# Pipeline stage contract

## ADDED Requirements

### Requirement: Q13-01 Six Stage Execution Order

The pipeline controller shall execute the six typed stages in fixed order from stage 1 through stage 6.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A pipeline run initialized with a valid run-open Receipt for a release target
- **WHEN** The pipeline controller executes the run to completion
- **THEN** The stage sequence runs in exact order 1, 2, 3, 4a, 4b, 5, and 6 with no skipped or reordered stage

#### Scenario: Negative control

- **GIVEN** A pipeline run that completed stage 3 and requests direct transition to stage 4b or stage 5
- **WHEN** The pipeline controller evaluates the requested transition
- **THEN** The pipeline controller rejects the out-of-order transition and keeps the run before stage 4a

### Requirement: Q13-02 Gate Receipt Required For Advancement

While a stage has no gate Receipt from the master coordinator, the pipeline controller shall not advance to the next stage.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A completed stage whose evidence Receipts exist on disk with no gate Receipt from the master coordinator
- **WHEN** The pipeline controller checks eligibility to start the next stage
- **THEN** The pipeline controller refuses advancement until the master coordinator issues the stage gate Receipt

#### Scenario: Negative control

- **GIVEN** A completed stage whose transition is authorized only by a worker cell Receipt instead of a master coordinator gate Receipt
- **WHEN** The pipeline controller checks eligibility to start the next stage
- **THEN** The pipeline controller rejects advancement and reports a missing master coordinator gate Receipt

### Requirement: Q13-03 Gate Receipt Requires Matching Replay

While a stage has no matching replay on the same tree and ToolchainDigest, the master coordinator shall not issue a stage gate Receipt.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A stage whose evidence Receipts pass and whose replay matches both the tree digest and ToolchainDigest
- **WHEN** The master coordinator evaluates gate issuance with an APPROVED audit line
- **THEN** The master coordinator issues the stage gate Receipt recording the matching replay digest

#### Scenario: Negative control

- **GIVEN** A stage whose replay ran against a different tree digest or a different ToolchainDigest
- **WHEN** The master coordinator evaluates gate issuance
- **THEN** The master coordinator refuses to issue the stage gate Receipt

### Requirement: Q13-04 Gate Receipt Requires Approved Audit

While a stage has no APPROVED line from the audit lane, the master coordinator shall not issue a stage gate Receipt.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A stage with a matching replay and an audit lane record containing an APPROVED line
- **WHEN** The master coordinator evaluates gate issuance
- **THEN** The master coordinator issues the stage gate Receipt carrying the APPROVED audit reference

#### Scenario: Negative control

- **GIVEN** A stage with a matching replay whose audit lane record is pending or lacks an APPROVED line
- **WHEN** The master coordinator evaluates gate issuance
- **THEN** The master coordinator refuses to issue the stage gate Receipt

### Requirement: Q13-05 Run-Open Receipt As Stage 1 Parent

The master coordinator shall issue one run-open Receipt as the parent of the stage 1 gate Receipt.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A clean repository tree, target, claim, compute budget, and toolchain lock
- **WHEN** The master coordinator opens a pipeline run and completes stage 1
- **THEN** Exactly one run-open Receipt exists and the stage 1 gate Receipt names that run-open Receipt as its parent

#### Scenario: Negative control

- **GIVEN** A stage 1 gate Receipt whose parent field is empty or points to a non-existent Receipt digest
- **WHEN** The receipt chain validator checks the stage 1 gate Receipt
- **THEN** The validator rejects the stage 1 gate Receipt for a broken parent link

### Requirement: Q13-06 Stage Gate Receipt Evidence Binding

The master coordinator shall bind the digests of all evidence Receipts of a stage into that stage gate Receipt.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A completed stage producing three evidence Receipts and a prior parent gate Receipt
- **WHEN** The master coordinator constructs the stage gate Receipt
- **THEN** The gate Receipt names the parent gate Receipt and binds the digest of every evidence Receipt produced in that stage

#### Scenario: Negative control

- **GIVEN** A candidate stage gate Receipt that omits the digest of one evidence Receipt produced in that stage
- **WHEN** The receipt chain validator checks the stage gate Receipt
- **THEN** The validator rejects the stage gate Receipt for incomplete evidence binding

### Requirement: Q13-07 Stage 2 Attainable Target Computation

The obligation checker shall compute the attainable target of each release obligation from the row graph at stage 2.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A stage 2 obligation row graph with Backend caps, plain USES edges, and USES ANY groups
- **WHEN** The obligation checker evaluates attainable targets across the graph
- **THEN** Each row receives min of its Backend cap and attainable USES floor, using L3 as the attainable USES floor for rows with no USES edge

#### Scenario: Negative control

- **GIVEN** A release obligation with Backend cap L3 that depends via plain USES on a row capped at L1
- **WHEN** The obligation checker computes attainable targets at stage 2
- **THEN** The obligation checker does not report L3 and instead computes attainable target L1

### Requirement: Q13-08 Listed Named Assumption Exclusion

When the link Receipt lists a named assumption, the obligation checker shall exclude that assumption from the release obligations and from the unsatisfied count u.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A release path containing a named assumption explicitly listed in the link Receipt
- **WHEN** The obligation checker computes stage 2 release obligations and stage 4a unsatisfied count u
- **THEN** The listed named assumption is excluded from stage 2 testing and contributes 0 to u

#### Scenario: Negative control

- **GIVEN** A release path containing a named assumption not listed in the link Receipt
- **WHEN** The obligation checker computes stage 2 release obligations and stage 4a unsatisfied count u
- **THEN** The unlisted assumption remains a release obligation and counts in u until satisfied

### Requirement: Q13-09 Assumed Given Premise Stage 4a Fixture

While other non-provisional obligations are satisfied and no checker fault is open, the fixture with a listed assumed GIVEN premise shall reach 4a done.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The pipeline fixture configured with one assumed GIVEN premise listed in its link Receipt, all other non-provisional release obligations satisfied, and no open checker fault in SoundnessRecord
- **WHEN** The pipeline fixture runner executes through stage 4a
- **THEN** Stage 4a completes with u equal to 0 and emits a gate Receipt with stop reason done

#### Scenario: Higher-priority checker fault blocks done

- **GIVEN** The same pipeline fixture with one listed assumed GIVEN premise and all other non-provisional release obligations satisfied, plus an open checker fault in SoundnessRecord
- **WHEN** The pipeline fixture runner evaluates stage 4a exit conditions
- **THEN** Stage 4a refuses stop reason done and stops with soundness block

#### Scenario: Negative control

- **GIVEN** The same pipeline fixture with no open checker fault but with the assumed GIVEN premise removed from the link Receipt and left undischarged
- **WHEN** The pipeline fixture runner executes stage 4a
- **THEN** The unsatisfied count u stays positive and stage 4a does not exit with stop reason done

### Requirement: Q13-10 Stage 2 Rejects Attainable Target L0

If a release obligation has attainable target L0, then the stage 2 gate shall fail.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A stage 2 row graph where one release obligation has Backend cap L0 or a plain USES dependency capped at L0
- **WHEN** The stage 2 gate validates attainable targets
- **THEN** The stage 2 gate returns result failed and identifies the row with attainable target L0

#### Scenario: Negative control

- **GIVEN** A stage 2 row graph where every release obligation has attainable target L1 or higher and meets its pack floor
- **WHEN** The stage 2 gate validates attainable targets
- **THEN** The attainable target check returns result passed and does not fail on L0

### Requirement: Q13-11 Stage 2 Rejects Floor Above Target

If a pack floor exceeds the attainable target of a release obligation, then the stage 2 gate shall fail.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A stage 2 release obligation with attainable target L1 and a pack floor set to L2
- **WHEN** The stage 2 gate validates pack floors against attainable targets
- **THEN** The stage 2 gate returns result failed and names the infeasible obligation row

#### Scenario: Negative control

- **GIVEN** A stage 2 release obligation with attainable target L2 and a pack floor set to L2
- **WHEN** The stage 2 gate validates pack floors against attainable targets
- **THEN** The pack floor check returns result passed

### Requirement: Q13-12 Stage 4a Done Exit Satisfaction Rule

While any non-provisional release obligation remains unsatisfied or a checker fault remains open, the stage 4a controller shall not exit with stop reason done.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A stage 4a search state where every non-provisional release obligation is satisfied and no checker fault is open, while one stage 5 foreign contract remains provisional
- **WHEN** The stage 4a controller evaluates exit conditions
- **THEN** The stage 4a controller sets u equal to 0 and exits with stop reason done

#### Scenario: Negative control

- **GIVEN** A stage 4a search state where one non-provisional release obligation has result failed or wrong polarity despite matching its level, or where u equals 0 while a checker fault remains open in SoundnessRecord
- **WHEN** The stage 4a controller evaluates exit conditions
- **THEN** The stage 4a controller refuses to exit with stop reason done

### Requirement: Q13-13 Stage 4a Excludes Speed Comparison

The stage 4a controller shall not compare candidate speed.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A stage 4a candidate that reduces u without losing any satisfied obligation, verdict, level, or security gate, while running slower than the incumbent
- **WHEN** The stage 4a controller evaluates the candidate
- **THEN** The stage 4a controller accepts the candidate without executing a speed comparison

#### Scenario: Negative control

- **GIVEN** A stage 4a candidate that leaves u unchanged while running faster than the incumbent
- **WHEN** The stage 4a controller evaluates the candidate
- **THEN** The stage 4a controller does not accept the candidate on speed grounds

### Requirement: Q13-14 Stage 4b Requires Stage 4a Done Gate

While no stage 4a gate Receipt carries stop reason done, the pipeline controller shall not start stage 4b.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A valid stage 4a gate Receipt carrying stop reason done and a valid benchmark configuration
- **WHEN** The pipeline controller prepares stage 4b entry
- **THEN** The pipeline controller starts stage 4b using the stage 4a implementation as the initial incumbent

#### Scenario: Negative control

- **GIVEN** A stage 4a Receipt whose stop reason is plateau, budget, or soundness block
- **WHEN** The pipeline controller evaluates stage 4b entry
- **THEN** The pipeline controller refuses to start stage 4b

### Requirement: Q13-15 Stage 5 Requires Stage 4b Gate Receipt

The stage 5 entry gate shall require the stage 4b gate Receipt.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A pipeline run presenting a valid stage 4b gate Receipt, authored .jazz sources, foreign contracts, and jasminc 2026.09.1
- **WHEN** The stage 5 entry gate validates entry prerequisites
- **THEN** The stage 5 entry gate accepts the stage 4b gate Receipt and enters stage 5

#### Scenario: Negative control

- **GIVEN** A pipeline run attempting to enter stage 5 directly from a stage 4a gate Receipt with no stage 4b gate Receipt
- **WHEN** The stage 5 entry gate validates entry prerequisites
- **THEN** The stage 5 entry gate rejects entry to stage 5

### Requirement: Q13-16 Stage 4b Advancing Fallback To Stage 4a

When stage 4b stops without an accepted candidate and produces an advancing gate Receipt, the pipeline controller shall advance the stage 4a implementation.

Priority MUST.

Evidence ceiling L3.

Council erratum E3.

#### Scenario: Acceptance

- **GIVEN** A stage 4b search that accepts zero candidates and stops on plateau or budget, producing an advancing stage 4b gate Receipt
- **WHEN** The pipeline controller selects the incumbent to pass to stage 5
- **THEN** The pipeline controller advances the stage 4a implementation rather than reverting to stage 3

#### Scenario: Negative control

- **GIVEN** A stage 4b search that accepts zero candidates and stops on soundness block with no advancing gate Receipt
- **WHEN** The pipeline controller evaluates advancement to stage 5
- **THEN** The pipeline controller keeps the stage 4a implementation and does not advance to stage 5

### Requirement: Q13-17 Stage 5 Discharges Every Foreign Contract

While any foreign contract has no EasyCrypt discharge, the stage 5 gate shall not issue a stage 5 gate Receipt.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A stage 5 run with a safe x86-64 reference, Q12 observations, linked-artifact manifest, and EasyCrypt discharge Receipts with result proved for every foreign contract
- **WHEN** The stage 5 gate evaluates exit criteria
- **THEN** The stage 5 gate authorizes issuance of the stage 5 gate Receipt

#### Scenario: Negative control

- **GIVEN** A stage 5 run where one provisional foreign contract remains undischarged or has result failed
- **WHEN** The stage 5 gate evaluates exit criteria
- **THEN** The stage 5 gate refuses to issue the stage 5 gate Receipt

### Requirement: Q13-18 Reject Candidate Lowering Verdict Or Level

When a candidate lowers any obligation verdict or evidence level in stage 4a or 4b or 6, the hill-climb evaluator shall reject that candidate.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A hill-climb candidate in stage 4a, 4b, or 6 that drops one row from L2 to L1 or from proved to unknown while improving another metric
- **WHEN** The hill-climb evaluator checks candidate admissibility
- **THEN** The hill-climb evaluator rejects the candidate and keeps the incumbent

#### Scenario: Negative control

- **GIVEN** A hill-climb candidate in stage 4b that preserves every obligation verdict and evidence level and improves speed above the threshold
- **WHEN** The hill-climb evaluator checks candidate admissibility
- **THEN** The monotonicity check passes and does not reject the candidate

### Requirement: Q13-19 Reject Candidate Adding New Axiom

When a candidate adds any new axiom in stage 4a or 4b or 6, the hill-climb evaluator shall reject that candidate.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A hill-climb candidate in stage 4a, 4b, or 6 whose proof closure introduces one axiom absent from the incumbent
- **WHEN** The hill-climb evaluator audits the candidate axiom set
- **THEN** The hill-climb evaluator rejects the candidate and keeps the incumbent

#### Scenario: Negative control

- **GIVEN** A hill-climb candidate whose axiom set is a subset of the incumbent axiom set
- **WHEN** The hill-climb evaluator audits the candidate axiom set
- **THEN** The no-new-axiom check returns result passed

### Requirement: Q13-20 Reject Candidate Failing Security Gate

When a candidate fails any security gate in stage 4a or 4b or 6, the hill-climb evaluator shall reject that candidate.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A hill-climb candidate in stage 4a, 4b, or 6 whose security gate check returns result failed
- **WHEN** The hill-climb evaluator checks security gate status
- **THEN** The hill-climb evaluator rejects the candidate regardless of correctness or speed gain

#### Scenario: Negative control

- **GIVEN** A hill-climb candidate in stage 4b where every security gate returns result passed
- **WHEN** The hill-climb evaluator checks security gate status
- **THEN** The security gate check passes and allows downstream selection evaluation

### Requirement: Q13-21 Benchmark Configuration Receipt Recording

When a benchmark session initializes, the benchmark runner shall record its configuration in a Receipt ahead of the first timed run.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A stage 4b or stage 6 benchmark run configured with host id, CPU model, frequency policy, core affinity, compiler flags, monotonic nanosecond clock, warm-up pairs W, sample count N, and calls per run C
- **WHEN** The benchmark runner starts the benchmark session
- **THEN** The benchmark runner writes and seals the benchmark configuration Receipt with all required fields ahead of the first timed measurement

#### Scenario: Negative control

- **GIVEN** A benchmark execution attempt that invokes timed runs with no sealed benchmark configuration Receipt
- **WHEN** The benchmark verifier audits the session artifacts
- **THEN** The benchmark verifier rejects the session for missing its pre-run configuration Receipt

### Requirement: Q13-22 Benchmark Rejects Invalid Sample Count

If the benchmark sample count N is even or below 21, then the benchmark configuration validator shall reject the configuration Receipt.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A benchmark configuration specifying N equal to 20 or N equal to 19
- **WHEN** The benchmark configuration validator checks the configuration Receipt
- **THEN** The validator rejects the configuration Receipt and blocks benchmark execution

#### Scenario: Negative control

- **GIVEN** A benchmark configuration specifying odd sample count N equal to 21 with valid calls per run C taking at least 10 ms per run
- **WHEN** The benchmark configuration validator checks the configuration Receipt
- **THEN** The validator accepts the configuration Receipt

### Requirement: Q13-23 Benchmark ABBA Interleaving On Pinned Host

The benchmark runner shall interleave baseline and candidate pairs in ABBA order on one pinned host.

Priority MUST.

Evidence ceiling L0.

#### Scenario: ABBA interleaving on pinned cores

- **GIVEN** A valid benchmark configuration with sample count N equal to 21 and calls per run C on one pinned host
- **WHEN** The benchmark runner executes the 21 timed benchmark pairs
- **THEN** The runner alternates baseline and candidate in ABBA order on the pinned cores

#### Scenario: Sample calculation per run

- **GIVEN** A timed benchmark run executing C calls on one pinned host under a valid benchmark configuration
- **WHEN** The timed run completes
- **THEN** The runner records the run sample as total nanoseconds divided by C

#### Scenario: Warm-up pairs discarded

- **GIVEN** A valid benchmark configuration with warm-up pairs W equal to 3 and sample count N equal to 21
- **WHEN** The benchmark runner completes the warm-up phase ahead of timed sampling
- **THEN** The runner discards all 3 warm-up pairs so none enter the 21 timed samples

#### Scenario: Negative control

- **GIVEN** A benchmark run that executes all baseline runs consecutively in one block before all candidate runs or includes warm-up pairs in N
- **WHEN** The benchmark protocol verifier audits the run log
- **THEN** The verifier rejects the benchmark Receipt for violating ABBA interleaving or warm-up exclusion

### Requirement: Q13-24 Benchmark Output Verification Per Call

The benchmark runner shall check the output of every timed call.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A timed benchmark run executing C calls of the candidate and baseline implementations
- **WHEN** Every call finishes inside the timed loop
- **THEN** The benchmark runner compares each call output against the expected output and records result passed only when all C outputs match

#### Scenario: Negative control

- **GIVEN** A candidate whose final call inside a timed run produces a wrong output byte while earlier calls match
- **WHEN** The benchmark runner executes the timed run
- **THEN** The benchmark runner catches the mismatch and fails the candidate run

### Requirement: Q13-25 Benchmark Noise Floor From AA Run

The benchmark runner shall compute the noise floor nf from an A/A baseline-against-baseline run under the same configuration.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A benchmark search start or configuration change with sample count N
- **WHEN** The benchmark runner runs baseline against baseline with the same N and configuration
- **THEN** The runner computes ratios a_i and sets nf equal to abs(1 - median(a)) + median(abs(a_i - median(a)))

#### Scenario: Negative control

- **GIVEN** A benchmark search that hardcodes a fixed nf without an A/A run or reuses an old nf across a changed configuration
- **WHEN** The benchmark verifier audits the benchmark Receipts
- **THEN** The verifier rejects the benchmark Receipts for a missing or stale A/A noise floor

### Requirement: Q13-26 Selector Uses Current Incumbent Baseline

The candidate selector shall use the current incumbent as the acceptance baseline.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A stage 4b or stage 6 search after at least one incumbent update where the current incumbent is faster than the stage-start reference
- **WHEN** The candidate selector evaluates a new candidate
- **THEN** The selector pairs the candidate against the current incumbent rather than the stage-start reference for the acceptance decision

#### Scenario: Negative control

- **GIVEN** A candidate that is faster than the stage-start reference but slower than the current incumbent
- **WHEN** The candidate selector evaluates the candidate against the current incumbent
- **THEN** The selector rejects the candidate and keeps the current incumbent

### Requirement: Q13-27 Selector Acceptance Inequality Rule

If g <= 2 * nf or p95(candidate) > p95(baseline) * (1 + nf), then the candidate selector shall reject the candidate.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A paired benchmark result with odd N where g equals 1 - median(r) and p95 is the ceil(0.95 * N)-th smallest sample
- **WHEN** The candidate selector applies the acceptance inequality with g > 2 * nf and p95(candidate) <= p95(baseline) * (1 + nf)
- **THEN** The selector accepts the candidate and updates the incumbent

#### Scenario: Negative control

- **GIVEN** A paired benchmark result where g equals 2 * nf or where p95(candidate) exceeds p95(baseline) * (1 + nf)
- **WHEN** The candidate selector applies the acceptance inequality
- **THEN** The selector rejects the candidate as a tie or tail regression and retains the incumbent

### Requirement: Q13-28 Reference Gain Measurement On Update

When the incumbent updates, the pipeline controller shall measure the reference gain G against the stage-start reference under the benchmark protocol.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A stage 4b or stage 6 search starting at G equal to 0 where a candidate beats the current incumbent
- **WHEN** The pipeline controller promotes the candidate to incumbent
- **THEN** The controller runs a paired benchmark of the new incumbent against the stage-start reference under the same protocol and updates G to 1 - median(r)

#### Scenario: Negative control

- **GIVEN** An incumbent update that estimates G by multiplying prior incremental gains instead of running a paired benchmark against the stage-start reference
- **WHEN** The benchmark verifier checks the incumbent update Receipt
- **THEN** The verifier rejects the update Receipt for missing the direct stage-start paired reference run

### Requirement: Q13-29 Selector Fixture Accepts Valid Gain

When the selector fixture supplies nf 0.02 and g 0.06 with baseline p95 100 and candidate p95 101, the candidate selector shall accept the candidate.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The selector fixture vector with nf equal to 0.02, g equal to 0.06, baseline p95 equal to 100, and candidate p95 equal to 101
- **WHEN** The candidate selector evaluates the vector
- **THEN** Since 0.06 > 0.04 and 101 <= 102, the selector returns accept

#### Scenario: Negative control

- **GIVEN** A mutated selector rule that requires strict p95 improvement below 100
- **WHEN** The selector fixture evaluates the same vector with candidate p95 equal to 101
- **THEN** The fixture fails because the mutated rule wrongly rejects a valid candidate within 1 + nf

### Requirement: Q13-30 Selector Fixture Rejects Gain Tie

When the selector fixture supplies nf 0.02 and g 0.04, the candidate selector shall reject the candidate as a tie.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The selector fixture vector with nf equal to 0.02 and g equal to 0.04
- **WHEN** The candidate selector evaluates the vector
- **THEN** Since g equals 2 * nf rather than exceeding it, the selector rejects the candidate as a tie and retains the incumbent

#### Scenario: Negative control

- **GIVEN** A mutated selector rule using g >= 2 * nf instead of strict g > 2 * nf
- **WHEN** The selector fixture evaluates nf 0.02 and g 0.04
- **THEN** The fixture fails because the mutated rule wrongly accepts the boundary tie

### Requirement: Q13-31 Selector Fixture Rejects P95 Regression

When the selector fixture supplies nf 0.02 and g 0.06 with baseline p95 100 and candidate p95 103, the candidate selector shall reject the candidate.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The selector fixture vector with nf equal to 0.02, g equal to 0.06, baseline p95 equal to 100, and candidate p95 equal to 103
- **WHEN** The candidate selector evaluates the vector
- **THEN** Since 103 exceeds 100 * 1.02, the selector rejects the candidate and retains the incumbent

#### Scenario: Negative control

- **GIVEN** A mutated selector rule that ignores the p95 inequality and checks only g > 2 * nf
- **WHEN** The selector fixture evaluates the vector with candidate p95 equal to 103
- **THEN** The fixture fails because the mutated rule wrongly accepts a tail latency regression

### Requirement: Q13-32 Retry Cap On Tool Error Or Timeout

When a check or benchmark returns tool-error or timeout, the pipeline controller shall retry the same inputs at most 2 times.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A candidate evaluation whose first attempt returns tool-error or timeout under the default retry cap of 2
- **WHEN** The pipeline controller retries the exact same inputs
- **THEN** The controller runs at most 3 total attempts and stops retrying if attempt 2 or 3 produces a non-retryable result

#### Scenario: Negative control

- **GIVEN** A candidate evaluation whose first attempt returns failed, disproved, or counterexample
- **WHEN** The pipeline controller inspects the attempt result
- **THEN** The controller executes 0 retries and immediately handles the definitive verdict

### Requirement: Q13-33 Reject Candidate On Third Failed Attempt

The pipeline controller shall reject a candidate after its third failed attempt.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A candidate whose initial attempt and 2 retries all return tool-error or timeout on the same inputs
- **WHEN** The third attempt finishes
- **THEN** The pipeline controller rejects that candidate and updates the consecutive checker tool-error candidate streak separately from single-candidate retry exhaustion

#### Scenario: Negative control

- **GIVEN** A candidate whose initial attempt returns tool-error and whose first retry returns passed on the same inputs
- **WHEN** The first retry finishes
- **THEN** The pipeline controller does not reject that candidate for retry exhaustion

### Requirement: Q13-34 Open Checker Fault After Three Candidates

The controller shall open a checker fault when the trusted checker returns tool-error on 3 consecutive candidates.

Priority MUST.

Evidence ceiling L3.

Council erratum E2.

#### Scenario: Acceptance

- **GIVEN** Three consecutive distinct candidates each exhausting retries on trusted-checker tool-error for a Backend used by the stage
- **WHEN** The third consecutive candidate finishes with tool-error
- **THEN** The pipeline controller opens a checker fault in SoundnessRecord and only soundness block applies even when u equals 0

#### Scenario: Negative control

- **GIVEN** Two consecutive candidates returning trusted-checker tool-error followed by a third candidate returning passed, then a fourth candidate returning tool-error
- **WHEN** The pipeline controller evaluates the fourth candidate
- **THEN** The consecutive checker tool-error count is 1 and no checker fault opens in SoundnessRecord

### Requirement: Q13-35 Stage 4a Stop Trigger Set

The pipeline controller shall evaluate done, plateau, budget, and soundness block as the stage 4a stop triggers.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Stage 4a plateau triggers after K rounds

- **GIVEN** A stage 4a correctness search configured with K equal to 3, u equal to 2, no open checker fault, and remaining budget
- **WHEN** Three consecutive search rounds complete with u unchanged at 2
- **THEN** The pipeline controller detects plateau as the single holding stage 4a stop trigger

#### Scenario: Stage 4a ignores target met

- **GIVEN** A stage 4a correctness search configured with K equal to 3 after 1 completed round (fewer than K), u equal to 1, no open checker fault, remaining budget, and a candidate exceeding a configured target speed gain while u remains 1
- **WHEN** The pipeline controller evaluates stage 4a stop triggers
- **THEN** The controller ignores target met and no stop trigger holds

#### Scenario: Negative control fewer than K rounds

- **GIVEN** A stage 4a correctness search configured with K equal to 3, u equal to 2, no open checker fault, and remaining budget after only 2 completed search rounds with unchanged u
- **WHEN** The pipeline controller evaluates stage 4a stop triggers
- **THEN** Plateau does not trigger and no stop trigger holds

### Requirement: Q13-36 Stage 4b And Stage 6 Stop Trigger Set

The pipeline controller shall evaluate target met, plateau, budget, and soundness block as the stage 4b and stage 6 stop triggers.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Performance plateau triggers after K rounds

- **GIVEN** A stage 4b or stage 6 search configured with K equal to 3, nf equal to 0.02 (threshold 0.04), target gain disabled (no target gain configured), no open checker fault, remaining budget, and G equal to 0.05
- **WHEN** Three consecutive search rounds finish with G equal to 0.07 (rise 0.02 below 0.04)
- **THEN** The pipeline controller detects plateau as the single holding performance stop trigger

#### Scenario: Performance target met triggers

- **GIVEN** A stage 4b or stage 6 search configured with K equal to 3, target gain 0.10, no open checker fault, remaining budget, and 1 completed search round (fewer than K)
- **WHEN** An incumbent update in round 2 (fewer than K) measures reference gain G equal to 0.12
- **THEN** The pipeline controller detects target met as the single holding performance stop trigger

#### Scenario: Negative control fewer than K rounds

- **GIVEN** A stage 4b or stage 6 search configured with K equal to 3, target gain disabled, no open checker fault, remaining budget, and zero accepted candidates after only 2 completed search rounds
- **WHEN** The pipeline controller evaluates performance stop triggers
- **THEN** Plateau does not trigger and no stop trigger holds

### Requirement: Q13-37 Stop Trigger Precedence Order

When multiple stop triggers hold in one round, the controller shall apply the first in order soundness block, done, target met, budget, plateau.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance soundness block outranks budget

- **GIVEN** A single search round where an open checker fault (soundness block) and budget exhaustion hold simultaneously
- **WHEN** The pipeline controller resolves the applied stop reason for the round
- **THEN** The controller applies soundness block ahead of budget

#### Scenario: Acceptance done outranks budget

- **GIVEN** A single stage 4a search round where done (u equal to 0 and no open checker fault) and budget exhaustion hold simultaneously
- **WHEN** The pipeline controller resolves the applied stop reason for the round
- **THEN** The controller applies done ahead of budget

#### Scenario: Acceptance budget outranks plateau

- **GIVEN** A single search round where budget exhaustion and plateau hold simultaneously with u equal to 2 and no open checker fault
- **WHEN** The pipeline controller resolves the applied stop reason for the round
- **THEN** The controller applies budget ahead of plateau

#### Scenario: Retry exhaustion rejected in budget round

- **GIVEN** A single search round where a candidate exhausts 2 retries while budget exhaustion holds with u equal to 2 and no open checker fault
- **WHEN** The third failed attempt completes
- **THEN** The controller rejects the retry-exhausted candidate

#### Scenario: Budget applied in retry-exhaustion round

- **GIVEN** A single search round where a candidate is rejected by retry exhaustion while budget exhaustion holds alongside plateau with u equal to 2 and no open checker fault
- **WHEN** The pipeline controller resolves the applied stop reason for the round
- **THEN** The controller applies budget ahead of plateau

#### Scenario: Negative control

- **GIVEN** A search round where budget and soundness block both hold
- **WHEN** A non-compliant controller selects budget instead of soundness block
- **THEN** The precedence check fails because soundness block outranks budget

### Requirement: Q13-38 Final Receipt Records All Holding Triggers

When a search stage stops, the pipeline controller shall record every stop trigger that held in the final stage Receipt.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A stage 4b round in which both budget and plateau hold at round end
- **WHEN** The pipeline controller emits the final stage 4b Receipt
- **THEN** The final Receipt lists both budget and plateau in its holding-triggers field

#### Scenario: Negative control

- **GIVEN** A final stage Receipt from a round where budget and plateau both held that records only budget and drops plateau
- **WHEN** The receipt validator audits the final stage Receipt
- **THEN** The validator rejects the final Receipt for omitting a holding stop trigger

### Requirement: Q13-39 Final Receipt Records Applied Stop Reason

When a search stage stops, the pipeline controller shall record the applied stop reason in the final stage Receipt.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A stage 4a, 4b, or 6 search that terminates on a precedence-selected stop trigger
- **WHEN** The pipeline controller writes the final stage Receipt
- **THEN** The final stage Receipt explicitly stores the single applied stop reason matching the precedence order

#### Scenario: Negative control

- **GIVEN** A final stage Receipt that lists holding triggers with an empty or mismatched applied stop reason
- **WHEN** The receipt validator audits the final stage Receipt
- **THEN** The validator rejects the final stage Receipt

### Requirement: Q13-40 Controller Fixture Gives Done At Zero Unsatisfied

When a fixture round ends at u equal to 0 with one retry-exhausted candidate and no open fault, the controller shall apply done.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The controller fixture at u equal to 0 with initial streak 0, one candidate rejected by retry exhaustion, and no open checker fault in SoundnessRecord
- **WHEN** The pipeline controller resolves stop triggers at round end
- **THEN** The controller rejects the retry-exhausted candidate and applies stop reason done

#### Scenario: Negative control

- **GIVEN** The same fixture state at u equal to 0 after an open checker fault is inserted in SoundnessRecord
- **WHEN** The pipeline controller resolves stop triggers at round end
- **THEN** Done does not hold and only soundness block applies

### Requirement: Q13-41 Non-Done Stage 4a Stop Blocks Stage 4b

When stage 4a stops without stop reason done, the controller shall block advancement to stage 4b.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Block advancement to stage 4b

- **GIVEN** A stage 4a run that stops on budget with remaining unsatisfied obligations
- **WHEN** The pipeline controller evaluates stage transition out of stage 4a
- **THEN** The controller blocks advancement to stage 4b

#### Scenario: Route failed 4a run back to stage 3

- **GIVEN** A stage 4a run that stops on plateau with remaining unsatisfied obligations requiring no contract edit
- **WHEN** The pipeline controller selects the return stage after the non-done stop
- **THEN** The controller routes the run back to stage 3

#### Scenario: Route failed 4a run needing contract edit to stage 2

- **GIVEN** A stage 4a run that stops on plateau where a listed unsatisfied obligation requires a contract edit
- **WHEN** The pipeline controller selects the return stage after the non-done stop
- **THEN** The controller routes the run back to stage 2

#### Scenario: Stage 4a Receipt records failed

- **GIVEN** A stage 4a run that stops on budget with remaining unsatisfied obligations
- **WHEN** The pipeline controller writes the final stage 4a Receipt
- **THEN** The stage 4a Receipt carries result failed

#### Scenario: Stage 4a Receipt lists unsatisfied rows

- **GIVEN** A stage 4a run that stops on budget with remaining unsatisfied obligations
- **WHEN** The pipeline controller writes the final stage 4a Receipt
- **THEN** The stage 4a Receipt lists every remaining unsatisfied obligation row

#### Scenario: Negative control

- **GIVEN** A stage 4a run stopped on budget that attempts to issue an advancing Receipt into stage 4b
- **WHEN** The pipeline controller validates the transition
- **THEN** The transition is rejected because only stop reason done advances from stage 4a to stage 4b

### Requirement: Q13-42 Contract Digest Change Returns To Stage 2

When a candidate changes any contract digest, the pipeline controller shall return the run to stage 2.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Return run to stage 2

- **GIVEN** A stage 4a, 4b, or 6 candidate whose specification or obligation contract digest differs from the stage 2 sealed contract digest
- **WHEN** The pipeline controller evaluates the contract digest mismatch
- **THEN** The controller blocks in-place weakening and routes the run back to stage 2

#### Scenario: Reject candidate on contract digest change

- **GIVEN** A stage 4a, 4b, or 6 candidate whose specification or obligation contract digest differs from the stage 2 sealed contract digest
- **WHEN** The pipeline controller checks contract digest invariance
- **THEN** The controller rejects that candidate before acceptance

#### Scenario: Negative control

- **GIVEN** A stage 4b candidate that leaves every contract digest identical to the stage 2 sealed digests
- **WHEN** The pipeline controller checks contract digest invariance
- **THEN** The digest check returns result passed and keeps the run in stage 4b

### Requirement: Q13-43 Stage 6 Unaccepted Search Keeps Reference

When a stage 6 search ends without an accepted candidate, the pipeline controller shall keep the frozen stage 5 reference.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A stage 6 Jasmin rewrite search starting from the frozen stage 5 x86-64 reference that stops on plateau or budget with zero accepted candidates
- **WHEN** The pipeline controller finalizes stage 6
- **THEN** The pipeline controller retains the frozen stage 5 reference alongside the search log and leaves the stage 4a tree untouched

#### Scenario: Negative control

- **GIVEN** A stage 4b stop without an accepted candidate where an erroneous fallback tries to invoke the stage 6 reference rule or overwrite the stage 4a tree
- **WHEN** The pipeline controller validates stage 4b fallback
- **THEN** The stage 6 reference rule does not apply to stage 4b and the stage 4a tree remains preserved

### Requirement: Q13-44 Six Stage Pipeline Fixture With Foreign Contract

The end-to-end pipeline fixture shall execute all six stages with one foreign contract and one USES chain from L3 to L2.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The end-to-end pipeline fixture configured with one provisional stage 5 foreign contract and one L3-to-L2 USES dependency chain
- **WHEN** The fixture runs stages 1, 2, 3, 4a, 4b, 5, and 6
- **THEN** Every stage emits a chained gate Receipt, stage 5 discharges the foreign contract, and the release linker verifies all release obligations including the discharged foreign contract

#### Scenario: Negative control

- **GIVEN** The same six-stage fixture with the stage 5 foreign contract left undischarged
- **WHEN** The fixture reaches the stage 5 gate and release linker
- **THEN** Stage 5 refuses its gate Receipt and the release linker fails on the undischarged provisional obligation

### Requirement: Q13-45 Reset Consecutive Checker Tool Error Count

When the trusted checker finishes a candidate with a result other than tool-error, the controller shall reset the consecutive tool-error count to 0.

Priority MUST.

Evidence ceiling L3.

Council erratum E2.

#### Scenario: Acceptance

- **GIVEN** A controller state with consecutive checker tool-error count equal to 2 after two failed candidates
- **WHEN** The trusted checker finishes evaluating the next candidate with result passed, proved, failed, or counterexample
- **THEN** The pipeline controller resets the consecutive checker tool-error count to 0

#### Scenario: Negative control

- **GIVEN** A controller state with consecutive checker tool-error count equal to 2 where the next candidate also exhausts retries with tool-error
- **WHEN** The third candidate evaluation completes
- **THEN** The counter does not reset, increments to 3, and opens a checker fault in SoundnessRecord

### Requirement: Q13-46 Fixture Three Attempts On One Candidate

When 3 trusted-checker tool-error attempts exhaust 1 candidate from streak 0, the controller shall not open a checker fault.

Priority MUST.

Evidence ceiling L0.

Council erratum E2.

#### Scenario: No checker fault from initial streak 0

- **GIVEN** The fault fixture initialized with consecutive checker tool-error count 0 and 1 candidate whose initial run and 2 retries all return tool-error
- **WHEN** The fault fixture executes the candidate round
- **THEN** The pipeline controller opens no checker fault in SoundnessRecord

#### Scenario: Consecutive counter advances to 1

- **GIVEN** The fault fixture initialized with consecutive checker tool-error count 0 and 1 candidate whose initial run and 2 retries all return tool-error
- **WHEN** The candidate exhausts retries on trusted-checker tool-error
- **THEN** The pipeline controller sets the consecutive candidate tool-error count to 1

#### Scenario: Candidate rejection on exhaustion

- **GIVEN** The fault fixture initialized with consecutive checker tool-error count 0 and 1 candidate whose initial run and 2 retries all return tool-error
- **WHEN** The third attempt completes
- **THEN** The pipeline controller rejects that candidate for retry exhaustion

#### Scenario: Negative control

- **GIVEN** A buggy controller that counts individual attempt tool-errors rather than consecutive candidates from initial streak 0
- **WHEN** The fault fixture runs 3 tool-error attempts on 1 candidate
- **THEN** The fixture fails because the buggy controller wrongly opens a checker fault on the first candidate

### Requirement: Q13-47 Fixture Three Consecutive Tool Error Candidates

When 3 consecutive candidates exhaust retries on trusted-checker tool-error at u equal to 0, the controller shall stop with soundness block.

Priority MUST.

Evidence ceiling L0.

Council erratum E2.

#### Scenario: Open checker fault on third exhausted candidate

- **GIVEN** The fault fixture at u equal to 0 after 2 consecutive candidates already exhausted retries on trusted-checker tool-error, followed by a third consecutive candidate exhausting retries on trusted-checker tool-error
- **WHEN** The third consecutive candidate finishes
- **THEN** The pipeline controller opens a checker fault in SoundnessRecord

#### Scenario: Apply soundness block at u equal to 0

- **GIVEN** The fault fixture at u equal to 0 immediately after the third consecutive tool-error candidate opens a checker fault in SoundnessRecord
- **WHEN** The pipeline controller evaluates stage 4a stop triggers
- **THEN** Done does not hold, only soundness block applies, and the controller stops the stage with applied stop reason soundness block

#### Scenario: Negative control

- **GIVEN** A buggy controller that fails to open a checker fault on the third consecutive tool-error candidate or applies done at u equal to 0
- **WHEN** The fault fixture runs with u equal to 0
- **THEN** The fixture fails because soundness block is not applied

### Requirement: Q13-48 Fixture Stage 4b Soundness Block Stops Entry

When the stage 4b fallback fixture stops with soundness block, the controller shall block entry to stage 5.

Priority MUST.

Evidence ceiling L0.

Council erratum E3.

#### Scenario: Block entry to stage 5

- **GIVEN** The stage 4b fallback fixture starting from a verified stage 4a implementation that encounters an open checker fault during stage 4b
- **WHEN** Stage 4b stops with soundness block
- **THEN** The pipeline controller blocks entry to stage 5

#### Scenario: Emit no advancing stage 4b gate Receipt

- **GIVEN** The stage 4b fallback fixture starting from a verified stage 4a implementation that encounters an open checker fault during stage 4b
- **WHEN** Stage 4b stops with soundness block
- **THEN** The pipeline controller emits no advancing stage 4b gate Receipt

#### Scenario: Preserve stage 4a implementation

- **GIVEN** The stage 4b fallback fixture starting from a verified stage 4a implementation that encounters an open checker fault during stage 4b
- **WHEN** Stage 4b stops with soundness block
- **THEN** The pipeline controller keeps the stage 4a implementation intact as incumbent

#### Scenario: Negative control

- **GIVEN** A buggy controller that applies stage 4b fallback on every non-accepted stop including soundness block
- **WHEN** The stage 4b fallback fixture stops with soundness block
- **THEN** The fixture fails because the buggy controller emits an advancing gate Receipt into stage 5
