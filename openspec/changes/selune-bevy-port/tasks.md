# Tasks: selune-bevy-port

## 1. Specification (this change)

- [x] 1.1 Write 68 phase-1 EARS requirements (HRT-001..HRT-068) in requirements.json with uid and statement_digest, one spec.md per capability. Lint: factory EARS linter `--openspec --require-ids` on each spec.md, total 68 requirements, 0 defects; `--manifest --drwatt requirements.json`, 68 requirements, 0 defects; `drwatt --root . validate`, "Validated 68 requirements."; `drwatt --root . ears --strict`, 68 requirements, 0 defects. Count 68 equals manifest length 68.
- [x] 1.2 Write libs/hearth/obligations.mars, one open row per requirement with its covers line. `./bin/selune mars check libs/hearth/obligations.mars --fresh`: "OK module=HearthCore rows=68 diagnostics=0 stale_sources=0".
- [x] 1.3 Positive control: a copy of the change with one requirement section deleted from a spec.md lints to a total of 67 against a manifest of 68 (mismatch), recorded in run/receipts/W1-02-BEVY-PORT-SPEC.json.
- [x] 1.4 Quint model quint/hearth_phase1.qnt: typecheck exit 0; `quint run --invariant inv_all` (2000 samples, 12 steps) found no violation; witness `wit_reentered` reached; each of the three mutants violates its named invariant. Bounded simulation only.

## 2. Implementation (wave 2), one task per requirement


<!-- ecs-world -->
- [ ] HRT-001 Spawn creates the bundle: implement in libs/hearth with a native test, wire `checks/requirement ecs-world HRT-001`. Spec: [specs/ecs-world/spec.md#requirement-hrt-001-spawn-creates-the-bundle](specs/ecs-world/spec.md#requirement-hrt-001-spawn-creates-the-bundle)
- [ ] HRT-002 Despawn invalidates old identifiers: implement in libs/hearth with a native test, wire `checks/requirement ecs-world HRT-002`. Spec: [specs/ecs-world/spec.md#requirement-hrt-002-despawn-invalidates-old-identifiers](specs/ecs-world/spec.md#requirement-hrt-002-despawn-invalidates-old-identifiers)
- [ ] HRT-003 Despawn of a dead identifier: implement in libs/hearth with a native test, wire `checks/requirement ecs-world HRT-003`. Spec: [specs/ecs-world/spec.md#requirement-hrt-003-despawn-of-a-dead-identifier](specs/ecs-world/spec.md#requirement-hrt-003-despawn-of-a-dead-identifier)
- [ ] HRT-004 Resource insert overwrites: implement in libs/hearth with a native test, wire `checks/requirement ecs-world HRT-004`. Spec: [specs/ecs-world/spec.md#requirement-hrt-004-resource-insert-overwrites](specs/ecs-world/spec.md#requirement-hrt-004-resource-insert-overwrites)
- [ ] HRT-005 Resource removal returns the value: implement in libs/hearth with a native test, wire `checks/requirement ecs-world HRT-005`. Spec: [specs/ecs-world/spec.md#requirement-hrt-005-resource-removal-returns-the-value](specs/ecs-world/spec.md#requirement-hrt-005-resource-removal-returns-the-value)
- [ ] HRT-006 Required components are inserted: implement in libs/hearth with a native test, wire `checks/requirement ecs-world HRT-006`. Spec: [specs/ecs-world/spec.md#requirement-hrt-006-required-components-are-inserted](specs/ecs-world/spec.md#requirement-hrt-006-required-components-are-inserted)

<!-- ecs-query -->
- [ ] HRT-007 With filter: implement in libs/hearth with a native test, wire `checks/requirement ecs-query HRT-007`. Spec: [specs/ecs-query/spec.md#requirement-hrt-007-with-filter](specs/ecs-query/spec.md#requirement-hrt-007-with-filter)
- [ ] HRT-008 Without filter: implement in libs/hearth with a native test, wire `checks/requirement ecs-query HRT-008`. Spec: [specs/ecs-query/spec.md#requirement-hrt-008-without-filter](specs/ecs-query/spec.md#requirement-hrt-008-without-filter)
- [ ] HRT-009 Or filter: implement in libs/hearth with a native test, wire `checks/requirement ecs-query HRT-009`. Spec: [specs/ecs-query/spec.md#requirement-hrt-009-or-filter](specs/ecs-query/spec.md#requirement-hrt-009-or-filter)
- [ ] HRT-010 Single query errors: implement in libs/hearth with a native test, wire `checks/requirement ecs-query HRT-010`. Spec: [specs/ecs-query/spec.md#requirement-hrt-010-single-query-errors](specs/ecs-query/spec.md#requirement-hrt-010-single-query-errors)
- [ ] HRT-011 Get on a non-matching entity: implement in libs/hearth with a native test, wire `checks/requirement ecs-query HRT-011`. Spec: [specs/ecs-query/spec.md#requirement-hrt-011-get-on-a-non-matching-entity](specs/ecs-query/spec.md#requirement-hrt-011-get-on-a-non-matching-entity)
- [ ] HRT-012 Conflicting access is rejected: implement in libs/hearth with a native test, wire `checks/requirement ecs-query HRT-012`. Spec: [specs/ecs-query/spec.md#requirement-hrt-012-conflicting-access-is-rejected](specs/ecs-query/spec.md#requirement-hrt-012-conflicting-access-is-rejected)
- [ ] HRT-013 Missing resource parameter: implement in libs/hearth with a native test, wire `checks/requirement ecs-query HRT-013`. Spec: [specs/ecs-query/spec.md#requirement-hrt-013-missing-resource-parameter](specs/ecs-query/spec.md#requirement-hrt-013-missing-resource-parameter)
- [ ] HRT-014 Local parameter state: implement in libs/hearth with a native test, wire `checks/requirement ecs-query HRT-014`. Spec: [specs/ecs-query/spec.md#requirement-hrt-014-local-parameter-state](specs/ecs-query/spec.md#requirement-hrt-014-local-parameter-state)

<!-- ecs-commands -->
- [ ] HRT-015 Commands apply in queue order: implement in libs/hearth with a native test, wire `checks/requirement ecs-commands HRT-015`. Spec: [specs/ecs-commands/spec.md#requirement-hrt-015-commands-apply-in-queue-order](specs/ecs-commands/spec.md#requirement-hrt-015-commands-apply-in-queue-order)
- [ ] HRT-016 Automatic apply-deferred insertion: implement in libs/hearth with a native test, wire `checks/requirement ecs-commands HRT-016`. Spec: [specs/ecs-commands/spec.md#requirement-hrt-016-automatic-apply-deferred-insertion](specs/ecs-commands/spec.md#requirement-hrt-016-automatic-apply-deferred-insertion)

<!-- ecs-messages -->
- [ ] HRT-017 Each reader reads once: implement in libs/hearth with a native test, wire `checks/requirement ecs-messages HRT-017`. Spec: [specs/ecs-messages/spec.md#requirement-hrt-017-each-reader-reads-once](specs/ecs-messages/spec.md#requirement-hrt-017-each-reader-reads-once)
- [ ] HRT-018 Readers are independent: implement in libs/hearth with a native test, wire `checks/requirement ecs-messages HRT-018`. Spec: [specs/ecs-messages/spec.md#requirement-hrt-018-readers-are-independent](specs/ecs-messages/spec.md#requirement-hrt-018-readers-are-independent)
- [ ] HRT-019 Double-buffered retention: implement in libs/hearth with a native test, wire `checks/requirement ecs-messages HRT-019`. Spec: [specs/ecs-messages/spec.md#requirement-hrt-019-double-buffered-retention](specs/ecs-messages/spec.md#requirement-hrt-019-double-buffered-retention)

<!-- ecs-observers -->
- [ ] HRT-020 Trigger runs observers synchronously: implement in libs/hearth with a native test, wire `checks/requirement ecs-observers HRT-020`. Spec: [specs/ecs-observers/spec.md#requirement-hrt-020-trigger-runs-observers-synchronously](specs/ecs-observers/spec.md#requirement-hrt-020-trigger-runs-observers-synchronously)
- [ ] HRT-021 Add runs before Insert: implement in libs/hearth with a native test, wire `checks/requirement ecs-observers HRT-021`. Spec: [specs/ecs-observers/spec.md#requirement-hrt-021-add-runs-before-insert](specs/ecs-observers/spec.md#requirement-hrt-021-add-runs-before-insert)
- [ ] HRT-022 Overwrite runs Insert only: implement in libs/hearth with a native test, wire `checks/requirement ecs-observers HRT-022`. Spec: [specs/ecs-observers/spec.md#requirement-hrt-022-overwrite-runs-insert-only](specs/ecs-observers/spec.md#requirement-hrt-022-overwrite-runs-insert-only)
- [ ] HRT-023 Despawn handler order: implement in libs/hearth with a native test, wire `checks/requirement ecs-observers HRT-023`. Spec: [specs/ecs-observers/spec.md#requirement-hrt-023-despawn-handler-order](specs/ecs-observers/spec.md#requirement-hrt-023-despawn-handler-order)
- [ ] HRT-024 Entity event propagation: implement in libs/hearth with a native test, wire `checks/requirement ecs-observers HRT-024`. Spec: [specs/ecs-observers/spec.md#requirement-hrt-024-entity-event-propagation](specs/ecs-observers/spec.md#requirement-hrt-024-entity-event-propagation)

<!-- ecs-change-detection -->
- [ ] HRT-025 Added filter: implement in libs/hearth with a native test, wire `checks/requirement ecs-change-detection HRT-025`. Spec: [specs/ecs-change-detection/spec.md#requirement-hrt-025-added-filter](specs/ecs-change-detection/spec.md#requirement-hrt-025-added-filter)
- [ ] HRT-026 Changed filter: implement in libs/hearth with a native test, wire `checks/requirement ecs-change-detection HRT-026`. Spec: [specs/ecs-change-detection/spec.md#requirement-hrt-026-changed-filter](specs/ecs-change-detection/spec.md#requirement-hrt-026-changed-filter)
- [ ] HRT-027 Set if not equal: implement in libs/hearth with a native test, wire `checks/requirement ecs-change-detection HRT-027`. Spec: [specs/ecs-change-detection/spec.md#requirement-hrt-027-set-if-not-equal](specs/ecs-change-detection/spec.md#requirement-hrt-027-set-if-not-equal)
- [ ] HRT-028 Change tick clamping: implement in libs/hearth with a native test, wire `checks/requirement ecs-change-detection HRT-028`. Spec: [specs/ecs-change-detection/spec.md#requirement-hrt-028-change-tick-clamping](specs/ecs-change-detection/spec.md#requirement-hrt-028-change-tick-clamping)

<!-- schedule -->
- [ ] HRT-029 System order: implement in libs/hearth with a native test, wire `checks/requirement schedule HRT-029`. Spec: [specs/schedule/spec.md#requirement-hrt-029-system-order](specs/schedule/spec.md#requirement-hrt-029-system-order)
- [ ] HRT-030 System set order: implement in libs/hearth with a native test, wire `checks/requirement schedule HRT-030`. Spec: [specs/schedule/spec.md#requirement-hrt-030-system-set-order](specs/schedule/spec.md#requirement-hrt-030-system-set-order)
- [ ] HRT-031 Chained systems: implement in libs/hearth with a native test, wire `checks/requirement schedule HRT-031`. Spec: [specs/schedule/spec.md#requirement-hrt-031-chained-systems](specs/schedule/spec.md#requirement-hrt-031-chained-systems)
- [ ] HRT-032 Dependency cycle: implement in libs/hearth with a native test, wire `checks/requirement schedule HRT-032`. Spec: [specs/schedule/spec.md#requirement-hrt-032-dependency-cycle](specs/schedule/spec.md#requirement-hrt-032-dependency-cycle)
- [ ] HRT-033 Hierarchy cycle: implement in libs/hearth with a native test, wire `checks/requirement schedule HRT-033`. Spec: [specs/schedule/spec.md#requirement-hrt-033-hierarchy-cycle](specs/schedule/spec.md#requirement-hrt-033-hierarchy-cycle)
- [ ] HRT-034 Cross dependency: implement in libs/hearth with a native test, wire `checks/requirement schedule HRT-034`. Spec: [specs/schedule/spec.md#requirement-hrt-034-cross-dependency](specs/schedule/spec.md#requirement-hrt-034-cross-dependency)
- [ ] HRT-035 Ordered sets must not intersect: implement in libs/hearth with a native test, wire `checks/requirement schedule HRT-035`. Spec: [specs/schedule/spec.md#requirement-hrt-035-ordered-sets-must-not-intersect](specs/schedule/spec.md#requirement-hrt-035-ordered-sets-must-not-intersect)
- [ ] HRT-036 System run condition: implement in libs/hearth with a native test, wire `checks/requirement schedule HRT-036`. Spec: [specs/schedule/spec.md#requirement-hrt-036-system-run-condition](specs/schedule/spec.md#requirement-hrt-036-system-run-condition)
- [ ] HRT-037 System set run condition: implement in libs/hearth with a native test, wire `checks/requirement schedule HRT-037`. Spec: [specs/schedule/spec.md#requirement-hrt-037-system-set-run-condition](specs/schedule/spec.md#requirement-hrt-037-system-set-run-condition)
- [ ] HRT-038 False set condition skips members: implement in libs/hearth with a native test, wire `checks/requirement schedule HRT-038`. Spec: [specs/schedule/spec.md#requirement-hrt-038-false-set-condition-skips-members](specs/schedule/spec.md#requirement-hrt-038-false-set-condition-skips-members)
- [ ] HRT-039 Startup schedules run first: implement in libs/hearth with a native test, wire `checks/requirement schedule HRT-039`. Spec: [specs/schedule/spec.md#requirement-hrt-039-startup-schedules-run-first](specs/schedule/spec.md#requirement-hrt-039-startup-schedules-run-first)
- [ ] HRT-040 Frame schedule order: implement in libs/hearth with a native test, wire `checks/requirement schedule HRT-040`. Spec: [specs/schedule/spec.md#requirement-hrt-040-frame-schedule-order](specs/schedule/spec.md#requirement-hrt-040-frame-schedule-order)

<!-- app-plugins -->
- [ ] HRT-041 Duplicate unique plugin: implement in libs/hearth with a native test, wire `checks/requirement app-plugins HRT-041`. Spec: [specs/app-plugins/spec.md#requirement-hrt-041-duplicate-unique-plugin](specs/app-plugins/spec.md#requirement-hrt-041-duplicate-unique-plugin)
- [ ] HRT-042 Plugin finish and cleanup: implement in libs/hearth with a native test, wire `checks/requirement app-plugins HRT-042`. Spec: [specs/app-plugins/spec.md#requirement-hrt-042-plugin-finish-and-cleanup](specs/app-plugins/spec.md#requirement-hrt-042-plugin-finish-and-cleanup)
- [ ] HRT-043 No update while building: implement in libs/hearth with a native test, wire `checks/requirement app-plugins HRT-043`. Spec: [specs/app-plugins/spec.md#requirement-hrt-043-no-update-while-building](specs/app-plugins/spec.md#requirement-hrt-043-no-update-while-building)
- [ ] HRT-044 App exit reports the first error: implement in libs/hearth with a native test, wire `checks/requirement app-plugins HRT-044`. Spec: [specs/app-plugins/spec.md#requirement-hrt-044-app-exit-reports-the-first-error](specs/app-plugins/spec.md#requirement-hrt-044-app-exit-reports-the-first-error)
- [ ] HRT-045 App exit reports success: implement in libs/hearth with a native test, wire `checks/requirement app-plugins HRT-045`. Spec: [specs/app-plugins/spec.md#requirement-hrt-045-app-exit-reports-success](specs/app-plugins/spec.md#requirement-hrt-045-app-exit-reports-success)

<!-- states -->
- [ ] HRT-046 Transition schedule order: implement in libs/hearth with a native test, wire `checks/requirement states HRT-046`. Spec: [specs/states/spec.md#requirement-hrt-046-transition-schedule-order](specs/states/spec.md#requirement-hrt-046-transition-schedule-order)
- [ ] HRT-047 Same-state guard: implement in libs/hearth with a native test, wire `checks/requirement states HRT-047`. Spec: [specs/states/spec.md#requirement-hrt-047-same-state-guard](specs/states/spec.md#requirement-hrt-047-same-state-guard)
- [ ] HRT-048 Set reenters the same state: implement in libs/hearth with a native test, wire `checks/requirement states HRT-048`. Spec: [specs/states/spec.md#requirement-hrt-048-set-reenters-the-same-state](specs/states/spec.md#requirement-hrt-048-set-reenters-the-same-state)
- [ ] HRT-049 Transition event: implement in libs/hearth with a native test, wire `checks/requirement states HRT-049`. Spec: [specs/states/spec.md#requirement-hrt-049-transition-event](specs/states/spec.md#requirement-hrt-049-transition-event)
- [ ] HRT-050 Previous state: implement in libs/hearth with a native test, wire `checks/requirement states HRT-050`. Spec: [specs/states/spec.md#requirement-hrt-050-previous-state](specs/states/spec.md#requirement-hrt-050-previous-state)
- [ ] HRT-051 In-state condition true: implement in libs/hearth with a native test, wire `checks/requirement states HRT-051`. Spec: [specs/states/spec.md#requirement-hrt-051-in-state-condition-true](specs/states/spec.md#requirement-hrt-051-in-state-condition-true)
- [ ] HRT-052 In-state condition false: implement in libs/hearth with a native test, wire `checks/requirement states HRT-052`. Spec: [specs/states/spec.md#requirement-hrt-052-in-state-condition-false](specs/states/spec.md#requirement-hrt-052-in-state-condition-false)
- [ ] HRT-053 State transition placement: implement in libs/hearth with a native test, wire `checks/requirement states HRT-053`. Spec: [specs/states/spec.md#requirement-hrt-053-state-transition-placement](specs/states/spec.md#requirement-hrt-053-state-transition-placement)
- [ ] HRT-054 Computed state value: implement in libs/hearth with a native test, wire `checks/requirement states HRT-054`. Spec: [specs/states/spec.md#requirement-hrt-054-computed-state-value](specs/states/spec.md#requirement-hrt-054-computed-state-value)
- [ ] HRT-055 Computed state removal: implement in libs/hearth with a native test, wire `checks/requirement states HRT-055`. Spec: [specs/states/spec.md#requirement-hrt-055-computed-state-removal](specs/states/spec.md#requirement-hrt-055-computed-state-removal)

<!-- time -->
- [ ] HRT-056 Default fixed timestep: implement in libs/hearth with a native test, wire `checks/requirement time HRT-056`. Spec: [specs/time/spec.md#requirement-hrt-056-default-fixed-timestep](specs/time/spec.md#requirement-hrt-056-default-fixed-timestep)
- [ ] HRT-057 Fixed step accumulation: implement in libs/hearth with a native test, wire `checks/requirement time HRT-057`. Spec: [specs/time/spec.md#requirement-hrt-057-fixed-step-accumulation](specs/time/spec.md#requirement-hrt-057-fixed-step-accumulation)
- [ ] HRT-058 Time resource inside FixedMain: implement in libs/hearth with a native test, wire `checks/requirement time HRT-058`. Spec: [specs/time/spec.md#requirement-hrt-058-time-resource-inside-fixedmain](specs/time/spec.md#requirement-hrt-058-time-resource-inside-fixedmain)
- [ ] HRT-059 Time resource after FixedMain: implement in libs/hearth with a native test, wire `checks/requirement time HRT-059`. Spec: [specs/time/spec.md#requirement-hrt-059-time-resource-after-fixedmain](specs/time/spec.md#requirement-hrt-059-time-resource-after-fixedmain)
- [ ] HRT-060 Virtual delta clamp: implement in libs/hearth with a native test, wire `checks/requirement time HRT-060`. Spec: [specs/time/spec.md#requirement-hrt-060-virtual-delta-clamp](specs/time/spec.md#requirement-hrt-060-virtual-delta-clamp)
- [ ] HRT-061 Default maximum delta: implement in libs/hearth with a native test, wire `checks/requirement time HRT-061`. Spec: [specs/time/spec.md#requirement-hrt-061-default-maximum-delta](specs/time/spec.md#requirement-hrt-061-default-maximum-delta)
- [ ] HRT-062 Paused virtual clock: implement in libs/hearth with a native test, wire `checks/requirement time HRT-062`. Spec: [specs/time/spec.md#requirement-hrt-062-paused-virtual-clock](specs/time/spec.md#requirement-hrt-062-paused-virtual-clock)
- [ ] HRT-063 Repeating timer: implement in libs/hearth with a native test, wire `checks/requirement time HRT-063`. Spec: [specs/time/spec.md#requirement-hrt-063-repeating-timer](specs/time/spec.md#requirement-hrt-063-repeating-timer)
- [ ] HRT-064 Once timer: implement in libs/hearth with a native test, wire `checks/requirement time HRT-064`. Spec: [specs/time/spec.md#requirement-hrt-064-once-timer](specs/time/spec.md#requirement-hrt-064-once-timer)
- [ ] HRT-065 Finished once timer: implement in libs/hearth with a native test, wire `checks/requirement time HRT-065`. Spec: [specs/time/spec.md#requirement-hrt-065-finished-once-timer](specs/time/spec.md#requirement-hrt-065-finished-once-timer)
- [ ] HRT-066 Paused timer: implement in libs/hearth with a native test, wire `checks/requirement time HRT-066`. Spec: [specs/time/spec.md#requirement-hrt-066-paused-timer](specs/time/spec.md#requirement-hrt-066-paused-timer)

<!-- tasks -->
- [ ] HRT-067 Scope completes its tasks: implement in libs/hearth with a native test, wire `checks/requirement tasks HRT-067`. Spec: [specs/tasks/spec.md#requirement-hrt-067-scope-completes-its-tasks](specs/tasks/spec.md#requirement-hrt-067-scope-completes-its-tasks)
- [ ] HRT-068 Single thread count: implement in libs/hearth with a native test, wire `checks/requirement tasks HRT-068`. Spec: [specs/tasks/spec.md#requirement-hrt-068-single-thread-count](specs/tasks/spec.md#requirement-hrt-068-single-thread-count)

## 3. Follow-up rows

- [ ] 3.1 Bind the Quint model to MARS: compile and pin the IR (`quint compile --target json --flatten=false --main hearth_phase1 --init init --step step --invariant inv_system_order,inv_set_order,inv_transition_order,inv_same_state_guard,inv_all`), add a `quint` block with the three mutants, and write the Lean proofs or operation rows (see design.md, Quint model).
- [ ] 3.2 Extend the Quint model to run conditions (HRT-036, HRT-037, HRT-038) and to the apply-deferred points (HRT-016).
- [ ] 3.3 `moon prove` kernels for HRT-057, HRT-063..HRT-066 and HRT-002 (L2), and `./bin/selune mars prove` rows for them.
- [ ] 3.4 Phase-1 items deferred inside the phase: sub-states, state-scoped entities, relationships beyond the parent link, entity disabling, delayed commands, system stepping, multi-threaded executor. Each gets requirements before it gets code.
- [ ] 3.5 libs/hearth/README.md with the upstream attribution block from design.md, and a THIRD_PARTY_NOTICES.md entry for Bevy v0.20.1.
- [ ] 3.6 Changes for phases 2 to 6 (proposal.md, Phase plan), with phase 6 scope or out-of-scope reasons decided by the owner.
