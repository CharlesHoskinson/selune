## ADDED Requirements

### Requirement: SWB-004 Host-agnostic renderer boundary

When an application mounts a component tree onto any implementation of the `Host` trait, Selûne Web SHALL execute all DOM mutations and event lookups exclusively through `Host` operations.

#### Scenario: Swap BrowserHost for TestHost
- **GIVEN** an application component tree compiled without target-specific conditionals.
- **WHEN** the same component mounts on `TestHost` on `native` and on `BrowserHost` on `js`.
- **THEN** both hosts render identical element hierarchies, retain identical keyed node identities across updates, and dispatch the same messages on interaction.

### Requirement: SWB-005 Component-bounded keyed diff

When a component updates its model, Selûne Web SHALL re-render only dirty components in parent-before-child flush order and reconcile keyed children without duplicating or dropping nodes.

#### Scenario: Reorder and prune keyed children
- **GIVEN** a parent component rendering keyed child items `[A, B, C, D]` with handles `[hA, hB, hC, hD]`.
- **WHEN** an update reorders and updates the list to `[C, A, E]`.
- **THEN** handles `hC` and `hA` are retained and moved to positions `0` and `1`, `hB` and `hD` are removed and released, `E` is inserted once at position `2`, and total mounted child count equals `3`.

### Requirement: SWB-006 Explicit commands with switch-mode cancellation

When an `update` transition emits a keyed command in `Latest` cancellation mode for a component-scoped key while a prior command with that same owner and key is still running, Selûne Web SHALL invoke the prior command's abort handle, discard any stale completion separately from cancellation, and advance a wrapping epoch or reject generation exhaustion without silently saturating.

#### Scenario: Superseded async search command aborts and discards stale completion
- **GIVEN** an in-flight `Latest("search")` command owned by component `C1` at `(epoch=0, gen=1)` with an active abort handle, and a separate component `C2` running `Latest("search")`.
- **WHEN** `C1` emits a new `Latest("search")` command at `(epoch=0, gen=2)` and the superseded `(0, 1)` callback still fires late after abort.
- **THEN** `C1`'s generation `1` abort handle is invoked once, `C2`'s command is unaffected, the late `(0, 1)` completion is discarded, and only `C1`'s `(0, 2)` completion updates `C1`'s model once.

#### Scenario: Generation wrap and exhaustion fail closed
- **GIVEN** a per-`(owner, key)` gate at `(epoch=0, gen=1_000_000)` and separately at `(epoch=1_000_000, gen=1_000_000)`.
- **WHEN** a new `Latest` command requests the next token in each state.
- **THEN** `(0, 1_000_000)` wraps cleanly to `(1, 1)` so `(0, 1_000_000)` is strictly rejected, while `(1_000_000, 1_000_000)` returns a typed exhaustion error without silently reissuing the same token, and an unissued gate (`gen=0`) never accepts a zero completion.

### Requirement: SWB-007 Post-commit ref commands and focus preservation

When a render commit preserves an existing focused node or an `update` transition emits a DOM ref command such as `Focus`, `Blur`, `ScrollIntoView`, `Measure`, or `Select`, Selûne Web SHALL preserve focus across non-replacing updates and execute ref commands immediately after the render commit in the same browser task and synchronously after commit on `TestHost`, ignoring stale unmounted refs without crashing.

#### Scenario: Focus preserved on reorder and newly rendered slot focused post-commit
- **GIVEN** a mounted list with focus on keyed item `A` and an inventory modal whose keyboard activation replaces the rendered slot list and emits `Focus(slot_ref)` alongside a stale ref command for a previously unmounted node.
- **WHEN** the render flush commits on `BrowserHost` and on `TestHost`.
- **THEN** non-replacing updates retain focus on `A`, `Focus(slot_ref)` lands focus on the newly committed slot element immediately after commit in the same task without falling back to `document.body`, and the stale ref command resolves as a safe typed miss without throwing.

### Requirement: SWB-023 Complete Host trait boundary and opaque handle safety

When the renderer mutates, moves, removes, sets attributes or DOM properties, registers listeners, queries selection, measures, or scrolls through the `Host` trait, Selûne Web SHALL enforce opaque host-scoped generation-tagged `NodeId` handles, preserve surviving node identities on keyed reorder, and reject foreign handles, freed handles, duplicate sibling keys, and tree cycles before mutation.

#### Scenario: Foreign handle, freed handle, and cycle rejection
- **GIVEN** two distinct `TestHost` instances `H1` and `H2`, a node `n1` created on `H1`, a released node `n_old` on `H1`, and a parent-child pair `(p, c)` on `H1`.
- **WHEN** operations pass `n1` to `H2`, pass `n_old` to `H1`, or attempt `append_child(c, p)` creating a cycle.
- **THEN** every invalid call returns a typed `HostError` before mutating either host's tree, and reparenting a valid child moves it from its old parent to the new parent cleanly without duplicating it.

#### Scenario: Duplicate sibling keys rejected before mutation
- **GIVEN** a mounted container holding valid children `[A, B]` and a next `VNode` list containing duplicate sibling keys `["k1", "k1"]`.
- **WHEN** keyed reconciliation runs on `TestHost` and `BrowserHost`.
- **THEN** reconciliation returns a typed duplicate-key error before mutating the mounted DOM and leaves `[A, B]` intact.

### Requirement: SWB-024 Command modes, unmount teardown, and subscription lifecycle

When a component runs `Latest`, `Queue`, or `Concurrent` commands, changes its active subscriptions, flushes dirty updates, or unmounts, Selûne Web SHALL enforce FIFO ordering for `Queue` and per-instance delivery for `Concurrent`, tear down removed subscriptions before starting added ones, execute defined deterministic flush scheduling, and cancel and discard all post-unmount completions.

#### Scenario: Queue FIFO, Concurrent overlap, and unmount cancellation
- **GIVEN** a mounted component issuing two `Queue("save")` commands `[q1, q2]` and two overlapping `Concurrent("fetch")` commands `[c1, c2]`.
- **WHEN** `q1` settles before `q2` starts, both `c1` and `c2` complete, and a subsequent unmount occurs while a third command `c3` is still in flight.
- **THEN** `q2` starts strictly after `q1` completes, `c1` and `c2` each deliver once, and unmount invokes `c3`'s abort handle and discards any late `c3` completion.

#### Scenario: Subscription diff tears down removed before starting added
- **GIVEN** a mounted component with active subscriptions `[S_keep, S_old]` whose next render declares `[S_keep, S_new]`.
- **WHEN** the deterministic flush runs (microtask/frame batch on `BrowserHost`, explicit `flush()`/`settle(max_steps)` on `TestHost`) and later the component unmounts.
- **THEN** `S_keep` continues uninterrupted, `S_old` is torn down before `S_new` starts, and unmount disposes `S_keep` and `S_new` exactly once.
