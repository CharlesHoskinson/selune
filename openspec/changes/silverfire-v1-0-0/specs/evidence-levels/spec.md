# Evidence levels

## ADDED Requirements

### Requirement: Q02-01 Separate Closure And Level Functions

The MARS checker shall compute row closure and EvidenceLevel in separate functions.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A formal obligation row with bindings and a current evidence Receipt.
- **WHEN** The MARS checker evaluates the row.
- **THEN** The closure function outputs one closure status first and passes that status to the separate EvidenceLevel function.

#### Scenario: Negative control

- **GIVEN** A checker path that hard-codes L2 directly during a dependency demotion to owed instead of calling the EvidenceLevel function.
- **WHEN** The architecture invariant check inspects closure and level evaluation.
- **THEN** The check fails because closure and EvidenceLevel are coupled.

### Requirement: Q02-02 Deterministic Formal Row Classification

The declared Backend shall provide one deterministic classification function that maps a formal obligation row, its bindings and its current Receipt to one closure status.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A formal obligation row, its bindings and its current Backend Receipt.
- **WHEN** The declared Backend classification function evaluates those inputs repeatedly.
- **THEN** It returns the identical single closure status on every run while L0 required observation rows bypass tests 1 through 9.

#### Scenario: Negative control

- **GIVEN** An L0 required observation row carrying a current empirical passed Receipt.
- **WHEN** A defective checker routes the observation row through formal closure tests 1 through 9.
- **THEN** The empirical row falsely receives closure status failed instead of keeping passed under Q02-24.

### Requirement: Q02-03 Ordered Nine Test Closure Sequence

The classification function shall evaluate blocked, assumed, open, binding owed, stale-source, not-audited, failed, dependency owed and closed in strict sequential order.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A formal obligation row matching multiple earlier and later conditions such as written status blocked and missing bindings.
- **WHEN** The classification function executes tests 1 through 9 in order.
- **THEN** The first matching test wins and returns blocked at test 1.

#### Scenario: Negative control

- **GIVEN** A formal obligation row satisfying test 5 stale-source and test 6 missing current Receipt simultaneously.
- **WHEN** An out-of-order classifier checks test 6 first and returns not-audited.
- **THEN** The ordering invariant check fails.

### Requirement: Q02-04 Failed Status Outside Backend Accept Set

When tests 1-5 fall through and a current Receipt word lies outside the Backend accept set, the classifier shall return failed.

Priority MUST.

Evidence ceiling L3.

Council erratum E1.

#### Scenario: Acceptance

- **GIVEN** A bound formal obligation row whose tests 1-5 fall through and whose current moon prove Receipt carries result word timeout.
- **WHEN** The classification function executes.
- **THEN** The first matching test is test 7 and the classifier returns failed.

#### Scenario: Negative control

- **GIVEN** A formal obligation row marked blocked at test 1 or an L0 required observation row carrying passed.
- **WHEN** The classifier evaluates each row.
- **THEN** Test 7 does not preempt tests 1-5 and does not mark the L0 observation row failed.

### Requirement: Q02-05 Not Audited Status For Missing Receipt

When tests 1-5 fall through on a bound formal row without a current Receipt, the classifier shall return not-audited instead of owed.

Priority MUST.

Evidence ceiling L3.

Council erratum E1.

#### Scenario: Acceptance

- **GIVEN** A fully bound formal obligation row whose tests 1-5 fall through and that has no current-tree evidence Receipt from its declared Backend.
- **WHEN** The classification function executes.
- **THEN** The first matching test is test 6 and the classifier returns not-audited rather than owed.

#### Scenario: Negative control

- **GIVEN** A partially bound row with one existing binding, missing a required binding role and lacking a current Receipt, where tests 1-3 fall through.
- **WHEN** The classification function evaluates ordered tests 1-6.
- **THEN** Test 4 returns owed as the first matching test and test 6 does not preempt it with not-audited.

### Requirement: Q02-06 Minimum Evidence Level Formula

The MARS checker shall set EvidenceLevel to the minimum of closure eligibility, the declared Backend cap and the USES floor.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A closed Lean row with closure eligibility L3, Backend cap L3 and USES floor L2.
- **WHEN** The MARS checker computes EvidenceLevel.
- **THEN** The checker outputs L2 as the minimum of the three inputs.

#### Scenario: Strict Lean implementation row reaches L3

- **GIVEN** A stage 3 implementation-scope row closed as implementation-proved under the strict Lean 4 Backend with passing strict axiom audit (Backend cap L3) and no USES dependencies (USES floor L3).
- **WHEN** The MARS checker computes EvidenceLevel.
- **THEN** The checker outputs EvidenceLevel L3 as min(L3, L3, L3) without applying any scope-based L2 cap.

#### Scenario: L2-capped Backend implementation row caps at L2

- **GIVEN** A stage 3 implementation-scope row closed as implementation-proved under an L2-capped Backend (moon prove, EasyCrypt, or lean_bv_decide under its lane audit) with no USES dependencies (USES floor L3).
- **WHEN** The MARS checker computes EvidenceLevel.
- **THEN** The checker outputs EvidenceLevel L2 as min(L3, L2, L3) because of the declared Backend cap.

#### Scenario: Negative control

- **GIVEN** A closed row with closure eligibility L3, Backend cap L2 and USES floor L3.
- **WHEN** A defective checker returns L3 prior to applying the Backend cap.
- **THEN** The lattice minimum check fails.

### Requirement: Q02-07 USES Floor Computation

The MARS checker shall compute the USES floor from plain USES dependencies and the selected member of each USES ANY group.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A row with one plain USES dependency at L2 and one USES ANY group whose selected member holds level L1.
- **WHEN** The MARS checker computes the USES floor.
- **THEN** The checker returns L1.

#### Scenario: Negative control

- **GIVEN** A row whose unselected USES ANY member is at L0 while its selected member is at L2 and its plain USES edge is at L3.
- **WHEN** A defective checker folds the unselected member into the USES floor and outputs L0.
- **THEN** The USES floor calculation test fails.

### Requirement: Q02-08 Neutral USES Floor Without Dependencies

When a row declares no plain USES dependency and no USES ANY group, the MARS checker shall set its USES floor to L3.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A standalone closed row with zero plain USES edges and zero USES ANY groups.
- **WHEN** The MARS checker computes its USES floor.
- **THEN** The USES floor equals L3 as the neutral identity of the minimum.

#### Scenario: Negative control

- **GIVEN** A standalone closed Lean row with no USES edges.
- **WHEN** A defective checker initializes the USES floor to L0.
- **THEN** The row wrongly drops to L0 and fails the neutral floor test.

### Requirement: Q02-09 Highest Level Qualifying Group Member

The MARS checker shall select the highest-level non-refuted closed USES ANY member whose external premises all reside in the consumer GIVEN set.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A USES ANY group with a refuted L3 member, a proved L2 member whose external premises are in GIVEN, and a proved L1 member.
- **WHEN** The MARS checker selects the discharging member.
- **THEN** The checker excludes the refuted L3 member and selects the proved L2 member.

#### Scenario: Negative control

- **GIVEN** A USES ANY group containing a refuted L3 member and a proved L1 member.
- **WHEN** A defective checker treats the refuted L3 member as qualifying and selects it.
- **THEN** Group selection validation fails.

### Requirement: Q02-10 Byte Order Tie Break For Group Selection

When qualifying USES ANY members tie at the highest level, the MARS checker shall select the smallest qualified identifier in byte order.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** Two qualifying non-refuted closed members pkg.alpha and pkg.beta both at L2.
- **WHEN** The MARS checker resolves the USES ANY group.
- **THEN** The checker deterministically selects pkg.alpha regardless of declaration order.

#### Scenario: Negative control

- **GIVEN** The same two tied members declared with pkg.beta listed first.
- **WHEN** A declaration-order checker selects pkg.beta.
- **THEN** The byte-order determinism check fails.

### Requirement: Q02-11 Record Selected Group Member On Receipt

When evaluating a USES ANY group, the MARS checker shall record the selected member and its premises on the consumer Receipt.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A consumer row whose USES ANY group selects qualifying member pkg.alpha with external premise P1.
- **WHEN** The MARS checker writes the consumer evidence Receipt metadata.
- **THEN** The consumer evidence Receipt binds pkg.alpha and premise P1 for that USES ANY group.

#### Scenario: Negative control

- **GIVEN** A consumer evidence Receipt for a row with a USES ANY group that omits the selected member or records a refuted member.
- **WHEN** The Gate validates the consumer Receipt.
- **THEN** The Gate rejects the incomplete or invalid group binding.

### Requirement: Q02-12 Dependency Demotion Scope

The MARS checker shall demote closure to owed only for an unclosed plain USES dependency or an undischarged USES ANY group.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A row whose own proof passes test 7 while one plain USES dependency is open or one USES ANY group has no qualifying member.
- **WHEN** The MARS checker evaluates test 8.
- **THEN** The checker demotes the row closure to owed.

#### Scenario: Negative control

- **GIVEN** A row whose plain USES edges are closed and whose USES ANY groups are discharged while an unrelated sibling row is open.
- **WHEN** A defective checker demotes the row to owed.
- **THEN** The dependency demotion check fails.

### Requirement: Q02-13 Closed Statuses On Plain USES Edge

The MARS checker shall accept model-proved, implementation-proved and proved as closed statuses on a plain USES edge.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** Three plain USES dependencies carrying statuses model-proved, implementation-proved and proved respectively.
- **WHEN** The MARS checker checks test 8 closure propagation.
- **THEN** The checker accepts all three plain USES edges as closed.

#### Scenario: Negative control

- **GIVEN** A plain USES dependency targeting a statement row whose closure status is refuted.
- **WHEN** The MARS checker checks test 8 closure propagation.
- **THEN** The checker treats the refuted dependency as unclosed and demotes the consumer row to owed.

### Requirement: Q02-14 No Closure Demotion From Premises

The MARS checker shall not demote row closure because of an unclosed GIVEN premise, a named assumption or a foreign contract.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A proved row with closed USES edges that also declares an unclosed GIVEN premise, a cataloged named assumption and a foreign contract.
- **WHEN** The MARS checker evaluates closure.
- **THEN** The row remains closed and defers premise checking to the release linker.

#### Scenario: Negative control

- **GIVEN** The same proved row with an unclosed GIVEN premise.
- **WHEN** A legacy checker demotes the consumer row to owed at test 8.
- **THEN** The premise non-demotion test fails.

### Requirement: Q02-15 No Level Reduction From Premises

The MARS checker shall not lower EvidenceLevel because of a GIVEN premise, a named assumption or a foreign contract.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A closed L3 Lean consumer row referencing a listed named assumption, an L2 discharged foreign contract, and a GIVEN premise with no lower USES edge.
- **WHEN** The MARS checker computes EvidenceLevel.
- **THEN** The closed consumer retains EvidenceLevel L3 without demotion while the link Receipt tracks path minima separately.

#### Scenario: Negative control

- **GIVEN** A closed L3 Lean consumer row referencing a listed named assumption or an L2 foreign contract.
- **WHEN** A defective checker caps the consumer at L0 for the listed named assumption or lowers it to L2 for the foreign contract.
- **THEN** The premise level-invariance test fails.

### Requirement: Q02-16 Dependency Cycle Rejection

When the dependency graph contains a cycle across USES, USES ANY or GIVEN edges, the MARS checker shall reject the graph.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** An acyclic dependency graph combining USES, USES ANY and GIVEN edges.
- **WHEN** The MARS checker runs cycle detection.
- **THEN** Cycle detection passes without error.

#### Scenario: Negative control

- **GIVEN** A dependency cycle traversing a USES edge, a USES ANY member edge and a GIVEN edge back to the starting row.
- **WHEN** The MARS checker runs cycle detection.
- **THEN** The checker rejects the graph with a dependency cycle error.

### Requirement: Q02-17 Zero Eligibility For Unclosed Statuses

The MARS checker shall set closure eligibility to L0 for assumed, open, owed, not-audited, failed, stale-source and blocked rows.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** Seven rows holding closure statuses assumed, open, owed, not-audited, failed, stale-source and blocked respectively.
- **WHEN** The MARS checker evaluates closure eligibility.
- **THEN** All seven rows receive closure eligibility L0.

#### Scenario: Negative control

- **GIVEN** An owed or stale-source row carrying a prior binding.
- **WHEN** A defective checker assigns closure eligibility above L0.
- **THEN** The closure eligibility table test fails.

### Requirement: Q02-18 Full Eligibility For Closed Statuses

The MARS checker shall set closure eligibility to L3 for model-proved, implementation-proved, proved and refuted rows.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** Four closed rows carrying statuses model-proved, implementation-proved, proved and refuted respectively.
- **WHEN** The MARS checker evaluates closure eligibility.
- **THEN** All four rows receive closure eligibility L3 prior to Backend cap and USES floor clamping.

#### Scenario: Negative control

- **GIVEN** A statement row closed as refuted by a Lean REFUTE binding.
- **WHEN** A defective checker assigns closure eligibility L0 instead of L3 for the negated proposition.
- **THEN** The closed eligibility test fails.

### Requirement: Q02-19 Obligation Polarity Matching

When a release obligation closure polarity fails to match its required polarity, the MARS checker shall mark the obligation unsatisfied.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A prove-polarity obligation closed as proved and a refute-polarity obligation closed as refuted, each with current accepted Receipts meeting target and floor.
- **WHEN** The MARS checker evaluates release obligation satisfaction.
- **THEN** Both obligations pass the polarity requirement.

#### Scenario: Negative control

- **GIVEN** A release obligation with default required polarity prove whose row closed as refuted.
- **WHEN** The MARS checker evaluates release obligation satisfaction.
- **THEN** The checker marks the obligation unsatisfied.

### Requirement: Q02-20 Obligation Current Accepted Receipt

When a release obligation lacks a current Receipt with a word inside the Backend accept set, the checker shall mark it unsatisfied.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A closed release obligation backed by a current-tree Receipt whose result word lies in the declared Backend accept set.
- **WHEN** The MARS checker evaluates obligation condition 2.
- **THEN** Condition 2 passes.

#### Scenario: Negative control

- **GIVEN** A release obligation whose only Receipt belongs to an older tree or carries result word unknown.
- **WHEN** The MARS checker evaluates obligation satisfaction.
- **THEN** The checker marks the obligation unsatisfied.

### Requirement: Q02-21 Obligation Target And Pack Floor

When a release obligation EvidenceLevel falls below either its target level or its pack floor, the MARS checker shall mark the obligation unsatisfied.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A closed release obligation with EvidenceLevel L2, target level L2 and pack floor L1.
- **WHEN** The MARS checker checks target and floor conditions.
- **THEN** Both level thresholds pass.

#### Scenario: Negative control

- **GIVEN** A closed release obligation with EvidenceLevel L1, target level L1 and pack floor L2.
- **WHEN** The MARS checker evaluates obligation satisfaction.
- **THEN** The checker marks the obligation unsatisfied.

### Requirement: Q02-22 Unsatisfied Zero Eligibility Rows

The MARS checker shall not mark a row with closure eligibility L0 as satisfied.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** An open or failed row whose target level is L0 and whose closure eligibility is L0.
- **WHEN** The MARS checker evaluates satisfaction.
- **THEN** The checker reports the row unsatisfied.

#### Scenario: Negative control

- **GIVEN** A failed row at L0 with target level L0.
- **WHEN** A level-only evaluator marks the row satisfied because L0 meets target L0.
- **THEN** The eligibility satisfaction check fails.

### Requirement: Q02-23 No Formal Closure From Empirical Backends

The MARS checker shall not close a formal obligation row whose declared Backend has cap L0.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A formal obligation row declaring an empirical Backend with cap L0 and a passed Receipt.
- **WHEN** The MARS checker evaluates closure.
- **THEN** The empty empirical accept set prevents closure and the row never reaches closed.

#### Scenario: Negative control

- **GIVEN** A formal obligation row backed only by a passed unit-test Receipt.
- **WHEN** A defective checker closes the row as implementation-proved.
- **THEN** The empirical Backend cap test fails.

### Requirement: Q02-24 Required Observation Pass Condition

When a required observation has a current evidence Receipt carrying result word passed, the Gate shall pass the required observation.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A pack gate with lattice floor L0 backed by a current-tree empirical Receipt carrying result word passed.
- **WHEN** The Gate evaluates the required observation.
- **THEN** The Gate passes the required observation.

#### Scenario: Negative control

- **GIVEN** A required observation carrying a current Receipt with result word failed or timeout.
- **WHEN** The Gate evaluates the required observation.
- **THEN** The Gate refuses to pass the required observation.

### Requirement: Q02-25 Release Gate Block On Required Observation

When a required observation lacks a current evidence Receipt or carries a result word other than passed, the release Gate shall block the release.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A release candidate whose required L0 observation has no current Receipt.
- **WHEN** The release Gate evaluates release readiness.
- **THEN** The release Gate blocks the release and reports the missing observation.

#### Scenario: Negative control

- **GIVEN** A release candidate whose required L0 observation holds result word unknown or a stale older-tree passed Receipt.
- **WHEN** A permissive Gate permits release.
- **THEN** The required observation blocking test fails.

### Requirement: Q02-26 No Backing Upgrade On Zero Eligibility

The MARS checker shall not allow any backing Receipt to raise the EvidenceLevel of a row with closure eligibility L0.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** An owed or failed row with closure eligibility L0 that carries an auxiliary valid L2 backing Receipt.
- **WHEN** The MARS checker computes EvidenceLevel.
- **THEN** The row remains at L0.

#### Scenario: Negative control

- **GIVEN** An unclosed row with a backing proof Receipt attached.
- **WHEN** A defective checker promotes its EvidenceLevel to L2.
- **THEN** The non-upgradability test fails.

### Requirement: Q02-27 Current Tree And Source Digest Binding

The MARS checker shall count only evidence Receipts bound to the current tree and current source digest.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** An evidence Receipt whose tree hash and source digest match the active repository tree.
- **WHEN** The MARS checker evaluates the bound row.
- **THEN** The checker accepts the Receipt as current evidence.

#### Scenario: Negative control

- **GIVEN** A historically valid Receipt bound to a previous tree or modified source digest.
- **WHEN** The MARS checker evaluates the bound row.
- **THEN** The checker disregards the stale Receipt for closure and level computation.

### Requirement: Q02-28 Exclusions Preceding Positive Level

The MARS checker shall apply written status assumed, written status blocked, and non-upgradable exclusions before computing any positive EvidenceLevel.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A row carrying written status assumed or written status blocked alongside a Lean Backend declaration.
- **WHEN** The MARS checker computes EvidenceLevel.
- **THEN** Exclusions fire first and cap that row at L0.

#### Scenario: Closed consumer with listed named assumption

- **GIVEN** A closed L3 Lean consumer row whose own written status is not assumed and that references an authorized listed named assumption via GIVEN.
- **WHEN** The MARS checker evaluates exclusions and computes EvidenceLevel.
- **THEN** The written-status assumed exclusion does not apply to the consumer and the consumer retains EvidenceLevel L3.

#### Scenario: Negative control

- **GIVEN** A row carrying written status assumed alongside an auxiliary proof Receipt.
- **WHEN** A defective checker evaluates positive Backend caps first and emits L2 or L3.
- **THEN** The exclusion precedence test fails.

### Requirement: Q02-29 L3 Restriction To Strict Lean Or Veil

The MARS checker shall assign L3 exclusively to a closed Lean or Veil-through-Lean row that passes the strict axiom audit.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A closed model-scope or implementation-scope Lean or Veil-through-Lean row passing the strict axiom audit with USES floor L3.
- **WHEN** The MARS checker computes EvidenceLevel.
- **THEN** The checker assigns EvidenceLevel L3.

#### Scenario: Negative control

- **GIVEN** A closed EasyCrypt, moon prove or lean_bv_decide row claiming L3.
- **WHEN** The MARS checker computes EvidenceLevel.
- **THEN** The checker denies L3 and enforces the L2 cap or rejects the claim.

### Requirement: Q02-30 Strict Axiom Audit Rejects Native Axioms

When auditing a Lean or Veil-through-Lean row, the strict axiom audit shall reject every native axiom.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A Lean or Veil-through-Lean Receipt whose axiom audit lists only propext, Classical.choice and Quot.sound.
- **WHEN** The strict axiom audit runs.
- **THEN** The strict axiom audit passes.

#### Scenario: Negative control

- **GIVEN** Lean or Veil-through-Lean Receipts listing a _native.bv_decide axiom, _native.native_decide, Lean.ofReduceBool, Lean.trustCompiler, or sorryAx.
- **WHEN** The strict axiom audit runs.
- **THEN** The strict axiom audit rejects every such Receipt.

### Requirement: Q02-31 L2 Cap On Lean Bv Decide Lane

The MARS checker shall cap the lean_bv_decide Backend lane at L2.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A closed lean_bv_decide row passing its lane audit with USES floor L3.
- **WHEN** The MARS checker computes EvidenceLevel.
- **THEN** The checker caps the row at L2.

#### Scenario: Negative control

- **GIVEN** A lean_bv_decide Receipt claiming EvidenceLevel L3.
- **WHEN** The MARS checker validates the claimed level.
- **THEN** The checker rejects the L3 claim from the lean_bv_decide lane.

### Requirement: Q02-32 Mandatory Lean Bv Decide Audit At Every Level

The MARS checker shall run the lean_bv_decide lane audit on every lean_bv_decide Receipt regardless of claimed EvidenceLevel.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** Two lean_bv_decide Receipts claiming L1 and L2 respectively.
- **WHEN** The MARS checker evaluates both Receipts.
- **THEN** The checker runs the lean_bv_decide lane audit on both Receipts.

#### Scenario: Negative control

- **GIVEN** A lean_bv_decide Receipt claiming L2 that contains sorryAx.
- **WHEN** A defective checker invokes the axiom audit only for L3 claims.
- **THEN** The unconditional lane audit check fails.

### Requirement: Q02-33 Lean Bv Decide Axiom Allow List

The lean_bv_decide lane audit shall accept exclusively propext, Classical.choice, Quot.sound and bv_decide native axioms scoped to the audited declaration.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A lean_bv_decide Receipt for declaration D whose axioms_audit lists propext, Classical.choice, Quot.sound and D._native.bv_decide.ax_1_5.
- **WHEN** The lean_bv_decide lane audit runs.
- **THEN** The lane audit accepts the Receipt.

#### Scenario: Negative control

- **GIVEN** A lean_bv_decide Receipt for declaration D listing a custom axiom or a bv_decide native axiom belonging to a different declaration.
- **WHEN** The lean_bv_decide lane audit runs.
- **THEN** The lane audit rejects the Receipt.

### Requirement: Q02-34 Lean Bv Decide Forbidden Axioms

The lean_bv_decide lane audit shall reject sorryAx, native_decide axioms, Lean.ofReduceBool and Lean.trustCompiler.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A lean_bv_decide Receipt whose axioms_audit contains none of sorryAx, _native.native_decide, Lean.ofReduceBool or Lean.trustCompiler.
- **WHEN** The forbidden-axiom filter runs.
- **THEN** No forbidden-axiom error is raised.

#### Scenario: Negative control

- **GIVEN** Four lean_bv_decide Receipts containing sorryAx, _native.native_decide, Lean.ofReduceBool and Lean.trustCompiler respectively.
- **WHEN** The lean_bv_decide lane audit runs.
- **THEN** The lane audit rejects all four Receipts.

### Requirement: Q02-35 Lean Bv Decide Non Empty Axiom Audit

When a lean_bv_decide Receipt carries an empty or missing axioms_audit field, the lean_bv_decide lane audit shall reject the Receipt.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A lean_bv_decide Receipt with a non-empty axioms_audit listing allowed axioms.
- **WHEN** The lean_bv_decide lane audit runs.
- **THEN** The audit accepts the non-empty axiom list.

#### Scenario: Negative control

- **GIVEN** A lean_bv_decide Receipt with an empty string, empty array or omitted axioms_audit field.
- **WHEN** The lean_bv_decide lane audit runs.
- **THEN** The lane audit rejects the Receipt.

### Requirement: Q02-36 L2 Cap On EasyCrypt And Moon Prove

The MARS checker shall cap EasyCrypt and moon prove Receipts at L2.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** Closed EasyCrypt and moon prove rows carrying proved Receipts and L3 USES floors.
- **WHEN** The MARS checker computes EvidenceLevel.
- **THEN** Both rows receive EvidenceLevel L2.

#### Scenario: Negative control

- **GIVEN** An EasyCrypt or moon prove Receipt claiming L3.
- **WHEN** The MARS checker computes EvidenceLevel.
- **THEN** The checker caps the level at L2 rather than assigning L3.

### Requirement: Q02-37 Exhaustive SMT And BMC L2 Cap

While plan mode, recorded mode, and the Backend exhaustive predicate affirm exhaustive, the MARS checker shall cap SMT or BMC at L2.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A cbmc Receipt with plan mode exhaustive, recorded mode exhaustive and all unwinding assertions passed.
- **WHEN** The MARS checker computes the Backend cap.
- **THEN** The checker assigns cap L2.

#### Scenario: Negative control

- **GIVEN** A cbmc Receipt with plan mode exhaustive and recorded mode exhaustive whose unwinding assertions failed or were disabled.
- **WHEN** The MARS checker computes the Backend cap.
- **THEN** The exhaustive predicate returns false and denies cap L2.

### Requirement: Q02-38 Bounded SMT And BMC L1 Cap

If plan mode, recorded mode, or the Backend exhaustive predicate fails exhaustive, then the MARS checker shall cap SMT or BMC at L1.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** An SMT or BMC Receipt where plan mode is bounded, recorded mode is bounded, or the exhaustive predicate returns false.
- **WHEN** The MARS checker computes the Backend cap.
- **THEN** The checker caps the Receipt at L1.

#### Scenario: Negative control

- **GIVEN** A bounded plan paired with an SMT Receipt recording exhaustive mode.
- **WHEN** A defective checker grants L2 based only on the Receipt mode.
- **THEN** The bounded mode cap test fails.

### Requirement: Q02-39 Total Exhaustive Predicate Per Solver Backend

The SMT or BMC Backend adapter shall define a total exhaustive predicate over its Receipt fields returning false on any missing predicate field.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Exhaustive cases return true

- **GIVEN** Receipts meeting each Backend exhaustive condition: cbmc with unwinding assertions enabled and all passed, binsec_rel with zero paths cut by depth, time, or path budget, llvm_ct_smt with every query unsat and no loop bound, cryptoline with both algebraic and range goals proved and no bounded option, and saw with every goal proved and no bounded unrolling (exact Receipt field names remain NEEDS-RUN until per-Backend exhaustive and bounded fixtures lock them before first stage 2 exit).
- **WHEN** Each Backend exhaustive predicate evaluates its exhaustive Receipt.
- **THEN** Each of the five predicates returns true.

#### Scenario: Bounded cases return false

- **GIVEN** Receipts violating each Backend exhaustive condition: cbmc with disabled or failed unwinding assertions, binsec_rel with nonzero budget-cut paths, llvm_ct_smt with a loop bound or non-unsat query, cryptoline with a bounded option or unproved goal, and saw with bounded unrolling or an unproved goal.
- **WHEN** Each Backend exhaustive predicate evaluates its bounded Receipt.
- **THEN** Each of the five predicates returns false.

#### Scenario: Negative control missing predicate field

- **GIVEN** An SMT or BMC Receipt omitting a field read by its exhaustive predicate such as unwinding status or path-budget cut count.
- **WHEN** The Backend exhaustive predicate evaluates the Receipt.
- **THEN** The predicate fails closed and returns false without crashing or defaulting true.

### Requirement: Q02-40 L1 Cap On Quint And Jasmin Checks

The MARS checker shall cap Quint checks, jasmin-ct and jasmin-checksafety Receipts at L1.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** Closed Quint, jasmin-ct and jasmin-checksafety rows carrying passed Receipts and L3 USES floors.
- **WHEN** The MARS checker computes EvidenceLevel.
- **THEN** Each row receives EvidenceLevel L1.

#### Scenario: Negative control

- **GIVEN** A Quint, jasmin-ct or jasmin-checksafety Receipt claiming L2.
- **WHEN** The MARS checker computes EvidenceLevel.
- **THEN** The checker clamps the level to L1.

### Requirement: Q02-41 L0 Cap On Empirical Checks

The MARS checker shall cap empirical check Receipts including unit tests, differential tests, fuzz, dudect, ASan and benchmarks at L0.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** Receipts produced by unit tests, differential tests, fuzz, dudect, ASan or benchmarks.
- **WHEN** The MARS checker looks up Backend caps.
- **THEN** Every empirical Receipt receives cap L0.

#### Scenario: Negative control

- **GIVEN** A dudect, fuzz or ASan Receipt evaluated by a legacy lattice table assigning L1.
- **WHEN** The empirical cap conformance check runs.
- **THEN** The check fails because empirical Backends are capped at L0.

### Requirement: Q02-42 Generate Derived Lattice And Rank Tables

The build pipeline shall generate the skill lattice tables and the CAG rank table from the single core lattice table in code.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The single authoritative core lattice table in source code.
- **WHEN** The build generator executes.
- **THEN** The generator emits matching skill lattice tables and the CAG rank table from that core table.

#### Scenario: Negative control

- **GIVEN** A change to a Backend cap in the core lattice table with stale hand-edited downstream tables.
- **WHEN** The generator compares fresh output to committed tables.
- **THEN** The build identifies the drift between source and generated tables.

### Requirement: Q02-43 CI Drift Gate For Lattice Tables

When any committed skill lattice table or CAG rank table differs from the table generated from the core lattice table, the CI pipeline shall fail.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Committed skill lattice tables and CAG rank table matching freshly generated output byte for byte.
- **WHEN** The CI drift gate executes.
- **THEN** The CI drift gate passes.

#### Scenario: Negative control

- **GIVEN** A committed skill lattice table or CAG rank table edited out of sync with the core lattice table.
- **WHEN** The CI drift gate executes.
- **THEN** The CI pipeline fails and blocks merge.

### Requirement: Q02-44 Fixture Stale Older Tree Receipt On Owed Row

When an owed row holds a valid L2 Receipt from an older tree, the checker fixture suite shall verify that the MARS checker assigns L0.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A fixture owed row paired with an otherwise valid L2 Receipt bound to an older commit tree.
- **WHEN** The checker fixture runs.
- **THEN** The MARS checker outputs EvidenceLevel L0.

#### Scenario: Negative control

- **GIVEN** The same owed row fixture with an older-tree L2 Receipt.
- **WHEN** A defective checker grants L2 from the older Receipt.
- **THEN** The fixture assertion fails.

### Requirement: Q02-45 Fixture Failed Row At Target L0 Unsatisfied

When a formal obligation row has closure failed and target L0, the fixture shall verify that the checker marks it unsatisfied.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A fixture formal obligation row in closure status failed with target level L0.
- **WHEN** The checker fixture runs.
- **THEN** The MARS checker reports the obligation unsatisfied.

#### Scenario: Negative control

- **GIVEN** The same failed target-L0 fixture row.
- **WHEN** A level-only evaluator marks the obligation satisfied.
- **THEN** The fixture assertion fails.

### Requirement: Q02-46 Fixture Open Row At Target L0 Unsatisfied

When a formal obligation row has closure open and target L0, the fixture shall verify that the checker marks it unsatisfied.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A fixture formal obligation row with no bindings, closure status open and target level L0.
- **WHEN** The checker fixture runs.
- **THEN** The MARS checker reports the obligation unsatisfied.

#### Scenario: Negative control

- **GIVEN** The same open target-L0 fixture row.
- **WHEN** A level-only evaluator marks the obligation satisfied.
- **THEN** The fixture assertion fails.

### Requirement: Q02-47 Fixture Refuted Row Against Prove Polarity

When a release obligation requires polarity prove on a refuted statement, the fixture shall verify that the checker marks it unsatisfied.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A fixture statement row closed as refuted at L3 under an obligation requiring polarity prove.
- **WHEN** The checker fixture runs.
- **THEN** The MARS checker reports the obligation unsatisfied.

#### Scenario: Negative control

- **GIVEN** The same refuted row under a prove-polarity obligation.
- **WHEN** A polarity-blind checker marks the obligation satisfied.
- **THEN** The fixture assertion fails.

### Requirement: Q02-48 Fixture Passing Quint Model Proved L1

When a model-scope formal obligation row holds a current passing Quint Receipt with killed mutants, the checker fixture suite shall verify closure model-proved at L1.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A fixture model-scope formal obligation row backed by a current passed Quint Receipt with a killed-mutant matrix.
- **WHEN** The checker fixture runs.
- **THEN** The MARS checker outputs closure model-proved and EvidenceLevel L1.

#### Scenario: Negative control

- **GIVEN** The same passing Quint fixture row.
- **WHEN** A defective checker outputs L2, L3 or failed.
- **THEN** The fixture assertion fails.

### Requirement: Q02-49 Fixture Missing Required Binding Owed

When tests 1-3 fall through on a partially bound row lacking a required binding, the fixture shall verify owed at test 4.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A fixture formal obligation row not marked blocked or assumed that carries at least one existing binding while missing a required binding role.
- **WHEN** The checker fixture runs ordered tests 1-9.
- **THEN** The first matching test is test 4 and the MARS checker classifies the row as owed with EvidenceLevel L0.

#### Scenario: Unbound row falls at test 3

- **GIVEN** A fixture formal obligation row not marked blocked or assumed that has zero bindings in any role.
- **WHEN** The checker fixture runs ordered tests 1-9.
- **THEN** The first matching test is test 3 and the MARS checker classifies the unbound row as open rather than owed.

#### Scenario: Blocked partial row falls at test 1

- **GIVEN** A fixture formal obligation row carrying written status blocked alongside partial bindings missing a required binding role.
- **WHEN** The checker fixture runs ordered tests 1-9.
- **THEN** The first matching test is test 1 and the MARS checker classifies the row as blocked rather than owed.

#### Scenario: Negative control

- **GIVEN** The same partially bound non-blocked, non-assumed fixture row with one existing binding and a missing required binding role.
- **WHEN** A defective checker classifies it as open or not-audited.
- **THEN** The fixture assertion fails.

### Requirement: Q02-50 Fixture Exhaustive Receipt Under Bounded Plan

When an exhaustive SMT or BMC Receipt runs against a bounded plan, the fixture shall verify that the checker assigns L1.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A fixture row with bounded stage 2 plan mode paired with a current SMT Receipt recording exhaustive mode and a passing exhaustive predicate.
- **WHEN** The checker fixture runs.
- **THEN** The MARS checker caps EvidenceLevel at L1.

#### Scenario: Negative control

- **GIVEN** The same bounded-plan fixture row.
- **WHEN** A defective checker grants L2 from the Receipt mode alone.
- **THEN** The fixture assertion fails.

### Requirement: Q02-51 Fixture Unselected Owed Group Member

When a discharged USES ANY group contains an unselected owed member, the fixture shall verify that release status remains known.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A fixture consumer row whose USES ANY group selects a qualifying closed L2 member while an unselected alternative member is owed.
- **WHEN** The checker fixture computes release status.
- **THEN** Release status remains known rather than unknown.

#### Scenario: Negative control

- **GIVEN** The same fixture graph with an owed unselected USES ANY member.
- **WHEN** A defective release evaluator treats unselected group members as blocking and emits unknown.
- **THEN** The fixture assertion fails.

### Requirement: Q02-52 Fixture Reject Unmatched Group Member Premises

When a USES ANY member has an external premise outside consumer GIVEN, the fixture shall verify that the checker rejects it.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A fixture USES ANY member closed at L3 whose external premise P_ext is absent from the consumer GIVEN set.
- **WHEN** The checker fixture runs.
- **THEN** The MARS checker excludes that member from qualifying candidates.

#### Scenario: Negative control

- **GIVEN** The same fixture where no other group member qualifies.
- **WHEN** A defective checker discharges the group using the member with missing GIVEN premise.
- **THEN** The fixture assertion fails.

### Requirement: Q02-53 Fixture Ct Select Bv Decide Passes At L2

When auditing the ct_select bv_decide proof in the lean_bv_decide lane, the checker fixture suite shall verify that the MARS checker passes the row at L2.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The ct_select bv_decide theorem depending on propext, Classical.choice, Quot.sound and its declaration-scoped bv_decide native axiom in the lean_bv_decide lane.
- **WHEN** The checker fixture runs.
- **THEN** The lane audit passes and assigns EvidenceLevel L2.

#### Scenario: Negative control

- **GIVEN** The same ct_select proof in the lean_bv_decide lane with an extra forbidden native axiom injected.
- **WHEN** The checker fixture runs.
- **THEN** The lane audit rejects the Receipt.

### Requirement: Q02-54 Fixture Ct Select Bv Decide Rejected At L3

When auditing the ct_select bv_decide proof in the strict Lean lane, the checker fixture suite shall verify that the MARS checker rejects the L3 claim.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The ct_select bv_decide theorem depending on its bv_decide native axiom submitted to the strict Lean lane at L3.
- **WHEN** The checker fixture runs.
- **THEN** The strict axiom audit rejects the native axiom and refuses L3.

#### Scenario: Negative control

- **GIVEN** The same ct_select proof in the strict Lean lane.
- **WHEN** A defective strict audit admits bv_decide native axioms and grants L3.
- **THEN** The fixture assertion fails.

### Requirement: Q02-55 Moon Prove Counterexample Witness Replay

The moon-prove runner shall emit counterexample exclusively alongside a concrete witness input confirmed by replay execution.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A falsified moon prove goal yielding a concrete witness input whose replay reproduces the property violation.
- **WHEN** The moon-prove runner emits the Receipt.
- **THEN** The Receipt records result word counterexample with the replay-confirmed witness attached.

#### Scenario: Negative control

- **GIVEN** A failed moon prove goal without a replay-confirmed concrete witness input.
- **WHEN** A defective runner emits result word counterexample.
- **THEN** The Gate rejects the unconfirmed counterexample claim.

### Requirement: Q02-56 Moon Prove In Bounds Timeout Reason Code

When a moon prove in_bounds goal terminates by timeout without a concrete witness, the moon-prove runner shall report timeout with reason_code machine-int-in-bounds.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A moon prove run whose task_pretty output reports an in_bounds timeout with no concrete witness.
- **WHEN** The moon-prove runner writes the evidence Receipt.
- **THEN** It records result word timeout and reason_code machine-int-in-bounds, leaving the row failed without claiming disproof.

#### Scenario: Negative control

- **GIVEN** The same witnessless in_bounds timeout from moon prove.
- **WHEN** A defective runner maps the timeout to counterexample or disproved.
- **THEN** The runner conformance check rejects the fabricated disproof.

### Requirement: Q02-57 Fixture Partially Bound Missing Receipt Owed

When tests 1-3 fall through on a partially bound row missing a required binding and Receipt, the fixture shall verify owed at test 4.

Priority MUST.

Evidence ceiling L0.

Council erratum E1.

#### Scenario: Acceptance

- **GIVEN** A formal obligation row where tests 1-3 fall through (neither blocked nor assumed, with at least one existing binding) that misses a required binding role and lacks a current-tree evidence Receipt.
- **WHEN** The checker fixture runs ordered tests 1-9.
- **THEN** The first matching test is test 4 and the MARS checker classifies the row as owed rather than not-audited.

#### Scenario: Negative control

- **GIVEN** The same partially bound fixture row with one existing binding and no current Receipt after tests 1-3 fall through.
- **WHEN** A defective checker tests missing Receipts first and returns not-audited.
- **THEN** The Erratum E1 fixture assertion fails.

### Requirement: Q02-58 Fixture Stale Evidence Without Replacement Receipt

When tests 1-4 fall through on a stale bound row without a replacement Receipt, the fixture shall verify stale-source at test 5.

Priority MUST.

Evidence ceiling L0.

Council erratum E1.

#### Scenario: Acceptance

- **GIVEN** A formal obligation row where tests 1-4 fall through (neither blocked nor assumed, all required bindings present) whose bound evidence Receipt records a changed read digest and that lacks any current replacement Receipt.
- **WHEN** The checker fixture runs ordered tests 1-9.
- **THEN** The first matching test is test 5 and the MARS checker classifies the row as stale-source rather than not-audited.

#### Scenario: Negative control

- **GIVEN** The same stale-evidence fixture row without a replacement Receipt after tests 1-4 fall through.
- **WHEN** A defective checker evaluates test 6 first and returns not-audited.
- **THEN** The Erratum E1 fixture assertion fails.
