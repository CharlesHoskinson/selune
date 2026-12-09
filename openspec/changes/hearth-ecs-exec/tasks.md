# Tasks: hearth-ecs-exec

## Specification

- [x] Write 265 EARS requirements in 19 capability specs (HEB-001..HEB-265); command and counts in `run/receipts/W2-02-ECS-EXEC.json`.
- [x] Second correction pass (W4-HEB-PASS2): council rulings Q1/EXC-HEB-001..004, Q2 and Q5-rule applied, HEB-266..HEB-279 added (279 requirements); per-requirement log in `corrections2.tsv`, command outputs in `run/receipts/W4-HEB-PASS2.json`.
- [x] Lint each spec.md with the factory EARS linter (`--openspec --require-ids`): 0 defects; command and output in the receipt.
- [x] `drwatt --root openspec/changes/hearth-ecs-exec validate`: count equals the heading count; output in the receipt.
- [x] Ledger `libs/hearth/obligations_ecs_exec.mars` with one open row per requirement; `./bin/selune mars check` output in the receipt.
- [x] `coverage.tsv` and `checks/coverage_check.mjs`; run `node checks/coverage_check.mjs coverage.tsv ../../../../../run/coverage . ../selune-bevy-port/requirements.json` from this folder (or with absolute paths); output and positive controls in the receipt.
- [x] W3-HEB-CORRECT: every requirement rechecked against Bevy v0.20.1 source; statements, scenarios and Source lines corrected with stable ids; `corrections.tsv` has one row per requirement (`node checks/corrections_check.mjs .`); commands and counts in `run/receipts/W3-HEB-CORRECT.json`.
- [x] Council rulings (owner-delegated) on EXC-HEB-001..EXC-HEB-004 applied in W4-HEB-PASS2 (proposal.md, Parity exceptions).
- [ ] Run the Q2 C FFI thread and GC probe; record measured failures under EXC-HEB-001 or close it.
- [ ] Bridge gaps in design.md (perf_now, timer_set_timeout, timer_clear_timeout, console_log, error_stack, navigator_hardware_concurrency) go to the separate Jenevelle bridge change ruled by council Q3.

## Implementation (one task per requirement)

Each task links its requirement anchor. A task is done when `bash checks/requirement <capability> <id>` runs a native and a wasm-gc test and reports `passed` on the tree being reviewed.

### ecs-query

- [ ] HEB-001 [Query iteration visits each match once](specs/ecs-query/spec.md#requirement-heb-001-query-iteration-visits-each-match-once)
- [ ] HEB-002 [Read-only query view](specs/ecs-query/spec.md#requirement-heb-002-read-only-query-view)
- [ ] HEB-003 [Query state tracks new archetypes](specs/ecs-query/spec.md#requirement-heb-003-query-state-tracks-new-archetypes)
- [ ] HEB-004 [Query state bound to one world](specs/ecs-query/spec.md#requirement-heb-004-query-state-bound-to-one-world)
- [ ] HEB-005 [Query get on a matching entity](specs/ecs-query/spec.md#requirement-heb-005-query-get-on-a-matching-entity)
- [ ] HEB-006 [Query get many in input order](specs/ecs-query/spec.md#requirement-heb-006-query-get-many-in-input-order)
- [ ] HEB-007 [Mutable get many rejects duplicates](specs/ecs-query/spec.md#requirement-heb-007-mutable-get-many-rejects-duplicates)
- [ ] HEB-008 [Query count emptiness and membership](specs/ecs-query/spec.md#requirement-heb-008-query-count-emptiness-and-membership)
- [ ] HEB-009 [Query combinations](specs/ecs-query/spec.md#requirement-heb-009-query-combinations)
- [ ] HEB-010 [Query over an entity list](specs/ecs-query/spec.md#requirement-heb-010-query-over-an-entity-list)
- [ ] HEB-011 [Matched entity-list iteration](specs/ecs-query/spec.md#requirement-heb-011-matched-entity-list-iteration)
- [ ] HEB-012 [Unwrapped entity list iteration](specs/ecs-query/spec.md#requirement-heb-012-unwrapped-entity-list-iteration)
- [ ] HEB-013 [Sorted query iteration](specs/ecs-query/spec.md#requirement-heb-013-sorted-query-iteration)
- [ ] HEB-014 [Sort after advancing](specs/ecs-query/spec.md#requirement-heb-014-sort-after-advancing)
- [ ] HEB-015 [Parallel query iteration](specs/ecs-query/spec.md#requirement-heb-015-parallel-query-iteration)
- [ ] HEB-016 [Contiguous query iteration](specs/ecs-query/spec.md#requirement-heb-016-contiguous-query-iteration)
- [ ] HEB-017 [Contiguous iteration of a sparse query](specs/ecs-query/spec.md#requirement-heb-017-contiguous-iteration-of-a-sparse-query)
- [ ] HEB-018 [Query transmute to a subset](specs/ecs-query/spec.md#requirement-heb-018-query-transmute-to-a-subset)
- [ ] HEB-019 [Query transmute beyond the original access](specs/ecs-query/spec.md#requirement-heb-019-query-transmute-beyond-the-original-access)
- [ ] HEB-020 [Query join](specs/ecs-query/spec.md#requirement-heb-020-query-join)
- [ ] HEB-021 [Query join beyond the combined access](specs/ecs-query/spec.md#requirement-heb-021-query-join-beyond-the-combined-access)
- [ ] HEB-022 [Dynamic query builder](specs/ecs-query/spec.md#requirement-heb-022-dynamic-query-builder)
- [ ] HEB-023 [Optional query data](specs/ecs-query/spec.md#requirement-heb-023-optional-query-data)
- [ ] HEB-024 [Has query data](specs/ecs-query/spec.md#requirement-heb-024-has-query-data)
- [ ] HEB-025 [AnyOf query data](specs/ecs-query/spec.md#requirement-heb-025-anyof-query-data)
- [ ] HEB-026 [Spawn details query data](specs/ecs-query/spec.md#requirement-heb-026-spawn-details-query-data)
- [ ] HEB-027 [Spawned filter](specs/ecs-query/spec.md#requirement-heb-027-spawned-filter)
- [ ] HEB-028 [Allow filter bypasses default filters](specs/ecs-query/spec.md#requirement-heb-028-allow-filter-bypasses-default-filters)
- [ ] HEB-029 [Nested query data](specs/ecs-query/spec.md#requirement-heb-029-nested-query-data)
- [ ] HEB-030 [Query data records](specs/ecs-query/spec.md#requirement-heb-030-query-data-records)
- [ ] HEB-031 [Single parameter](specs/ecs-query/spec.md#requirement-heb-031-single-parameter)
- [ ] HEB-032 [Populated parameter](specs/ecs-query/spec.md#requirement-heb-032-populated-parameter)
- [ ] HEB-268 [Native parallel query batches](specs/ecs-query/spec.md#requirement-heb-268-native-parallel-query-batches)

### ecs-access

- [ ] HEB-033 [Read and write compatibility](specs/ecs-access/spec.md#requirement-heb-033-read-and-write-compatibility)
- [ ] HEB-034 [Access conflict report](specs/ecs-access/spec.md#requirement-heb-034-access-conflict-report)
- [ ] HEB-035 [Filter-disjoint accesses](specs/ecs-access/spec.md#requirement-heb-035-filter-disjoint-accesses)
- [ ] HEB-036 [System access set](specs/ecs-access/spec.md#requirement-heb-036-system-access-set)
- [ ] HEB-037 [Component identifier sets](specs/ecs-access/spec.md#requirement-heb-037-component-identifier-sets)
- [ ] HEB-038 [Unbounded access iteration](specs/ecs-access/spec.md#requirement-heb-038-unbounded-access-iteration)
- [ ] HEB-039 [Whole-entity access conflicts](specs/ecs-access/spec.md#requirement-heb-039-whole-entity-access-conflicts)
- [ ] HEB-040 [System-level access](specs/ecs-access/spec.md#requirement-heb-040-system-level-access)
- [ ] HEB-041 [Required shared or exclusive access](specs/ecs-access/spec.md#requirement-heb-041-required-shared-or-exclusive-access)

### ecs-system

- [ ] HEB-042 [Function system run](specs/ecs-system/spec.md#requirement-heb-042-function-system-run)
- [ ] HEB-043 [System last-run tick](specs/ecs-system/spec.md#requirement-heb-043-system-last-run-tick)
- [ ] HEB-044 [System names](specs/ecs-system/spec.md#requirement-heb-044-system-names)
- [ ] HEB-045 [Exclusive systems](specs/ecs-system/spec.md#requirement-heb-045-exclusive-systems)
- [ ] HEB-046 [Run a system once](specs/ecs-system/spec.md#requirement-heb-046-run-a-system-once)
- [ ] HEB-047 [Run once with invalid parameters](specs/ecs-system/spec.md#requirement-heb-047-run-once-with-invalid-parameters)
- [ ] HEB-048 [System input](specs/ecs-system/spec.md#requirement-heb-048-system-input)
- [ ] HEB-049 [Stored system input](specs/ecs-system/spec.md#requirement-heb-049-stored-system-input)
- [ ] HEB-050 [Piped systems](specs/ecs-system/spec.md#requirement-heb-050-piped-systems)
- [ ] HEB-051 [Piped system validation](specs/ecs-system/spec.md#requirement-heb-051-piped-system-validation)
- [ ] HEB-052 [Combined systems](specs/ecs-system/spec.md#requirement-heb-052-combined-systems)
- [ ] HEB-053 [Adapter systems](specs/ecs-system/spec.md#requirement-heb-053-adapter-systems)
- [ ] HEB-054 [Param set access](specs/ecs-system/spec.md#requirement-heb-054-param-set-access)
- [ ] HEB-055 [Conflicting system parameters](specs/ecs-system/spec.md#requirement-heb-055-conflicting-system-parameters)
- [ ] HEB-056 [Deferred system buffers](specs/ecs-system/spec.md#requirement-heb-056-deferred-system-buffers)
- [ ] HEB-057 [Non-send resources](specs/ecs-system/spec.md#requirement-heb-057-non-send-resources)
- [ ] HEB-058 [Parameter validation skip](specs/ecs-system/spec.md#requirement-heb-058-parameter-validation-skip)
- [ ] HEB-059 [Parameter validation failure](specs/ecs-system/spec.md#requirement-heb-059-parameter-validation-failure)
- [ ] HEB-060 [If parameter](specs/ecs-system/spec.md#requirement-heb-060-if-parameter)
- [ ] HEB-061 [Optional and fallible parameters](specs/ecs-system/spec.md#requirement-heb-061-optional-and-fallible-parameters)
- [ ] HEB-062 [Dynamic system parameters](specs/ecs-system/spec.md#requirement-heb-062-dynamic-system-parameters)
- [ ] HEB-063 [Record system parameters](specs/ecs-system/spec.md#requirement-heb-063-record-system-parameters)
- [ ] HEB-064 [System state outside a schedule](specs/ecs-system/spec.md#requirement-heb-064-system-state-outside-a-schedule)
- [ ] HEB-065 [Parameter builders](specs/ecs-system/spec.md#requirement-heb-065-parameter-builders)
- [ ] HEB-066 [Filtered resource parameters](specs/ecs-system/spec.md#requirement-heb-066-filtered-resource-parameters)
- [ ] HEB-067 [Registered system run](specs/ecs-system/spec.md#requirement-heb-067-registered-system-run)
- [ ] HEB-068 [Registered system errors](specs/ecs-system/spec.md#requirement-heb-068-registered-system-errors)
- [ ] HEB-069 [Cached systems](specs/ecs-system/spec.md#requirement-heb-069-cached-systems)
- [ ] HEB-070 [Tracked system handle release](specs/ecs-system/spec.md#requirement-heb-070-tracked-system-handle-release)

### ecs-commands

- [ ] HEB-071 [Spawn command identity](specs/ecs-commands/spec.md#requirement-heb-071-spawn-command-identity)
- [ ] HEB-072 [Missing entity for a command handle](specs/ecs-commands/spec.md#requirement-heb-072-missing-entity-for-a-command-handle)
- [ ] HEB-073 [Insert and remove commands](specs/ecs-commands/spec.md#requirement-heb-073-insert-and-remove-commands)
- [ ] HEB-074 [Insert-if-new command](specs/ecs-commands/spec.md#requirement-heb-074-insert-if-new-command)
- [ ] HEB-075 [Insert-if-not-equal command](specs/ecs-commands/spec.md#requirement-heb-075-insert-if-not-equal-command)
- [ ] HEB-076 [Entity command on a missing entity](specs/ecs-commands/spec.md#requirement-heb-076-entity-command-on-a-missing-entity)
- [ ] HEB-077 [Try variants ignore missing entities](specs/ecs-commands/spec.md#requirement-heb-077-try-variants-ignore-missing-entities)
- [ ] HEB-078 [Command error handlers](specs/ecs-commands/spec.md#requirement-heb-078-command-error-handlers)
- [ ] HEB-079 [Resource commands](specs/ecs-commands/spec.md#requirement-heb-079-resource-commands)
- [ ] HEB-080 [Remove with required components](specs/ecs-commands/spec.md#requirement-heb-080-remove-with-required-components)
- [ ] HEB-081 [Retain and clear commands](specs/ecs-commands/spec.md#requirement-heb-081-retain-and-clear-commands)
- [ ] HEB-082 [Despawn-all commands](specs/ecs-commands/spec.md#requirement-heb-082-despawn-all-commands)
- [ ] HEB-083 [Entry commands](specs/ecs-commands/spec.md#requirement-heb-083-entry-commands)
- [ ] HEB-084 [Clone and move commands](specs/ecs-commands/spec.md#requirement-heb-084-clone-and-move-commands)
- [ ] HEB-085 [Batch commands](specs/ecs-commands/spec.md#requirement-heb-085-batch-commands)
- [ ] HEB-086 [World operation commands](specs/ecs-commands/spec.md#requirement-heb-086-world-operation-commands)
- [ ] HEB-087 [Despawn command](specs/ecs-commands/spec.md#requirement-heb-087-despawn-command)
- [ ] HEB-088 [Log components command](specs/ecs-commands/spec.md#requirement-heb-088-log-components-command)
- [ ] HEB-089 [Log component count](specs/ecs-commands/spec.md#requirement-heb-089-log-component-count)
- [ ] HEB-090 [Command queue order](specs/ecs-commands/spec.md#requirement-heb-090-command-queue-order)
- [ ] HEB-091 [Unapplied command queue warning](specs/ecs-commands/spec.md#requirement-heb-091-unapplied-command-queue-warning)
- [ ] HEB-092 [Parallel commands](specs/ecs-commands/spec.md#requirement-heb-092-parallel-commands)
- [ ] HEB-093 [Deferred world](specs/ecs-commands/spec.md#requirement-heb-093-deferred-world)
- [ ] HEB-276 [Recoverable command panic errors](specs/ecs-commands/spec.md#requirement-heb-276-recoverable-command-panic-errors)

### ecs-change-detection

- [ ] HEB-094 [Wrapping tick comparison](specs/ecs-change-detection/spec.md#requirement-heb-094-wrapping-tick-comparison)
- [ ] HEB-095 [Change-detecting references](specs/ecs-change-detection/spec.md#requirement-heb-095-change-detecting-references)
- [ ] HEB-096 [Added detection](specs/ecs-change-detection/spec.md#requirement-heb-096-added-detection)
- [ ] HEB-097 [Mutation marks changed](specs/ecs-change-detection/spec.md#requirement-heb-097-mutation-marks-changed)
- [ ] HEB-098 [Bypass change detection](specs/ecs-change-detection/spec.md#requirement-heb-098-bypass-change-detection)
- [ ] HEB-099 [Mapped mutable references](specs/ecs-change-detection/spec.md#requirement-heb-099-mapped-mutable-references)
- [ ] HEB-100 [Untyped mutable references](specs/ecs-change-detection/spec.md#requirement-heb-100-untyped-mutable-references)
- [ ] HEB-101 [Change source locations](specs/ecs-change-detection/spec.md#requirement-heb-101-change-source-locations)
- [ ] HEB-102 [Contiguous change ticks](specs/ecs-change-detection/spec.md#requirement-heb-102-contiguous-change-ticks)
- [ ] HEB-103 [Summary ticks](specs/ecs-change-detection/spec.md#requirement-heb-103-summary-ticks)

### ecs-messages

- [ ] HEB-104 [Message identifiers](specs/ecs-messages/spec.md#requirement-heb-104-message-identifiers)
- [ ] HEB-105 [Message mutation in place](specs/ecs-messages/spec.md#requirement-heb-105-message-mutation-in-place)
- [ ] HEB-106 [Missed messages](specs/ecs-messages/spec.md#requirement-heb-106-missed-messages)
- [ ] HEB-107 [Drain messages](specs/ecs-messages/spec.md#requirement-heb-107-drain-messages)
- [ ] HEB-108 [Clear messages](specs/ecs-messages/spec.md#requirement-heb-108-clear-messages)
- [ ] HEB-109 [Unread message count](specs/ecs-messages/spec.md#requirement-heb-109-unread-message-count)
- [ ] HEB-110 [Parallel message reading](specs/ecs-messages/spec.md#requirement-heb-110-parallel-message-reading)
- [ ] HEB-111 [Message registry update](specs/ecs-messages/spec.md#requirement-heb-111-message-registry-update)
- [ ] HEB-112 [Message update waits for fixed main](specs/ecs-messages/spec.md#requirement-heb-112-message-update-waits-for-fixed-main)
- [ ] HEB-113 [Message type deregistration](specs/ecs-messages/spec.md#requirement-heb-113-message-type-deregistration)
- [ ] HEB-114 [Current-update messages](specs/ecs-messages/spec.md#requirement-heb-114-current-update-messages)
- [ ] HEB-115 [Populated message reader](specs/ecs-messages/spec.md#requirement-heb-115-populated-message-reader)

### ecs-observers

- [ ] HEB-116 [Entity observer routing](specs/ecs-observers/spec.md#requirement-heb-116-entity-observer-routing)
- [ ] HEB-117 [Component-scoped observers](specs/ecs-observers/spec.md#requirement-heb-117-component-scoped-observers)
- [ ] HEB-118 [Dynamic triggers](specs/ecs-observers/spec.md#requirement-heb-118-dynamic-triggers)
- [ ] HEB-119 [Observer removal](specs/ecs-observers/spec.md#requirement-heb-119-observer-removal)
- [ ] HEB-120 [Despawn of a watched entity](specs/ecs-observers/spec.md#requirement-heb-120-despawn-of-a-watched-entity)
- [ ] HEB-121 [Observer run conditions](specs/ecs-observers/spec.md#requirement-heb-121-observer-run-conditions)
- [ ] HEB-122 [Propagation halt](specs/ecs-observers/spec.md#requirement-heb-122-propagation-halt)
- [ ] HEB-123 [Trigger by reference](specs/ecs-observers/spec.md#requirement-heb-123-trigger-by-reference)
- [ ] HEB-124 [Fallible observers](specs/ecs-observers/spec.md#requirement-heb-124-fallible-observers)
- [ ] HEB-125 [Exclusive systems are not observers](specs/ecs-observers/spec.md#requirement-heb-125-exclusive-systems-are-not-observers)
- [ ] HEB-126 [Observer parameter validation](specs/ecs-observers/spec.md#requirement-heb-126-observer-parameter-validation)
- [ ] HEB-127 [Observer commands flush](specs/ecs-observers/spec.md#requirement-heb-127-observer-commands-flush)
- [ ] HEB-128 [Trigger source location](specs/ecs-observers/spec.md#requirement-heb-128-trigger-source-location)
- [ ] HEB-129 [Observers follow cloned entities](specs/ecs-observers/spec.md#requirement-heb-129-observers-follow-cloned-entities)

### ecs-errors

- [ ] HEB-130 [Severity-driven fallback handling](specs/ecs-errors/spec.md#requirement-heb-130-severity-driven-fallback-handling)
- [ ] HEB-131 [Default error severity](specs/ecs-errors/spec.md#requirement-heb-131-default-error-severity)
- [ ] HEB-132 [Error downcasting](specs/ecs-errors/spec.md#requirement-heb-132-error-downcasting)
- [ ] HEB-133 [Error context](specs/ecs-errors/spec.md#requirement-heb-133-error-context)
- [ ] HEB-134 [Error context for handlers](specs/ecs-errors/spec.md#requirement-heb-134-error-context-for-handlers)
- [ ] HEB-272 [Opt-in error stack capture](specs/ecs-errors/spec.md#requirement-heb-272-opt-in-error-stack-capture)
- [ ] HEB-273 [Filtered error stack printing](specs/ecs-errors/spec.md#requirement-heb-273-filtered-error-stack-printing)
- [ ] HEB-274 [Error panic hook after a printed stack](specs/ecs-errors/spec.md#requirement-heb-274-error-panic-hook-after-a-printed-stack)
- [ ] HEB-275 [Error location fallback](specs/ecs-errors/spec.md#requirement-heb-275-error-location-fallback)

### ecs-labels

- [ ] HEB-135 [Label interning](specs/ecs-labels/spec.md#requirement-heb-135-label-interning)
- [ ] HEB-136 [Schedule and system set labels](specs/ecs-labels/spec.md#requirement-heb-136-schedule-and-system-set-labels)
- [ ] HEB-137 [System type sets](specs/ecs-labels/spec.md#requirement-heb-137-system-type-sets)

### ecs-batching

- [ ] HEB-138 [Batch size calculation](specs/ecs-batching/spec.md#requirement-heb-138-batch-size-calculation)

### ecs-schedule

- [ ] HEB-139 [Schedule creation on first use](specs/ecs-schedule/spec.md#requirement-heb-139-schedule-creation-on-first-use)
- [ ] HEB-140 [Temporarily removed schedules](specs/ecs-schedule/spec.md#requirement-heb-140-temporarily-removed-schedules)
- [ ] HEB-141 [System removal keeps order](specs/ecs-schedule/spec.md#requirement-heb-141-system-removal-keeps-order)
- [ ] HEB-142 [Schedule errors](specs/ecs-schedule/spec.md#requirement-heb-142-schedule-errors)
- [ ] HEB-143 [Ambiguity detection](specs/ecs-schedule/spec.md#requirement-heb-143-ambiguity-detection)
- [ ] HEB-144 [Ambiguity exemptions](specs/ecs-schedule/spec.md#requirement-heb-144-ambiguity-exemptions)
- [ ] HEB-145 [Hierarchy redundancy detection](specs/ecs-schedule/spec.md#requirement-heb-145-hierarchy-redundancy-detection)
- [ ] HEB-146 [System type set ambiguity](specs/ecs-schedule/spec.md#requirement-heb-146-system-type-set-ambiguity)
- [ ] HEB-147 [Weak ordering](specs/ecs-schedule/spec.md#requirement-heb-147-weak-ordering)
- [ ] HEB-148 [Ignore-deferred edges](specs/ecs-schedule/spec.md#requirement-heb-148-ignore-deferred-edges)
- [ ] HEB-149 [Explicit sync point reuse](specs/ecs-schedule/spec.md#requirement-heb-149-explicit-sync-point-reuse)
- [ ] HEB-150 [Final apply-deferred](specs/ecs-schedule/spec.md#requirement-heb-150-final-apply-deferred)
- [ ] HEB-151 [Seeded shuffle](specs/ecs-schedule/spec.md#requirement-heb-151-seeded-shuffle)
- [ ] HEB-152 [Schedule build passes](specs/ecs-schedule/spec.md#requirement-heb-152-schedule-build-passes)
- [ ] HEB-153 [Schedule graph inspection](specs/ecs-schedule/spec.md#requirement-heb-153-schedule-graph-inspection)
- [ ] HEB-154 [Schedule-wide settings](specs/ecs-schedule/spec.md#requirement-heb-154-schedule-wide-settings)
- [ ] HEB-155 [Chain configuration](specs/ecs-schedule/spec.md#requirement-heb-155-chain-configuration)

### ecs-executor

- [ ] HEB-156 [Executor selection](specs/ecs-executor/spec.md#requirement-heb-156-executor-selection)
- [ ] HEB-157 [Multi-threaded executor ordering](specs/ecs-executor/spec.md#requirement-heb-157-multi-threaded-executor-ordering)
- [ ] HEB-158 [Apply-deferred system](specs/ecs-executor/spec.md#requirement-heb-158-apply-deferred-system)
- [ ] HEB-159 [Pipe parameter failure](specs/ecs-executor/spec.md#requirement-heb-159-pipe-parameter-failure)
- [ ] HEB-160 [System panic propagation](specs/ecs-executor/spec.md#requirement-heb-160-system-panic-propagation)
- [ ] HEB-266 [Native concurrent system execution](specs/ecs-executor/spec.md#requirement-heb-266-native-concurrent-system-execution)
- [ ] HEB-267 [Native main thread executor for non-send systems](specs/ecs-executor/spec.md#requirement-heb-267-native-main-thread-executor-for-non-send-systems)
- [ ] HEB-277 [Fatal panics stop the app](specs/ecs-executor/spec.md#requirement-heb-277-fatal-panics-stop-the-app)

### ecs-stepping

- [ ] HEB-161 [Stepping disabled](specs/ecs-stepping/spec.md#requirement-heb-161-stepping-disabled)
- [ ] HEB-162 [Stepping waits](specs/ecs-stepping/spec.md#requirement-heb-162-stepping-waits)
- [ ] HEB-163 [Step frame](specs/ecs-stepping/spec.md#requirement-heb-163-step-frame)
- [ ] HEB-164 [Continue frame](specs/ecs-stepping/spec.md#requirement-heb-164-continue-frame)
- [ ] HEB-165 [Never-run systems](specs/ecs-stepping/spec.md#requirement-heb-165-never-run-systems)
- [ ] HEB-166 [Clearing stepping marks](specs/ecs-stepping/spec.md#requirement-heb-166-clearing-stepping-marks)

### ecs-conditions

- [ ] HEB-167 [Run once condition](specs/ecs-conditions/spec.md#requirement-heb-167-run-once-condition)
- [ ] HEB-168 [Resource presence conditions](specs/ecs-conditions/spec.md#requirement-heb-168-resource-presence-conditions)
- [ ] HEB-169 [Resource change conditions](specs/ecs-conditions/spec.md#requirement-heb-169-resource-change-conditions)
- [ ] HEB-170 [Message condition](specs/ecs-conditions/spec.md#requirement-heb-170-message-condition)
- [ ] HEB-171 [Entity conditions](specs/ecs-conditions/spec.md#requirement-heb-171-entity-conditions)
- [ ] HEB-172 [Negated condition](specs/ecs-conditions/spec.md#requirement-heb-172-negated-condition)
- [ ] HEB-173 [Condition edge detection](specs/ecs-conditions/spec.md#requirement-heb-173-condition-edge-detection)
- [ ] HEB-174 [Short-circuit combinators](specs/ecs-conditions/spec.md#requirement-heb-174-short-circuit-combinators)
- [ ] HEB-175 [Eager combinators](specs/ecs-conditions/spec.md#requirement-heb-175-eager-combinators)
- [ ] HEB-176 [Several run conditions](specs/ecs-conditions/spec.md#requirement-heb-176-several-run-conditions)
- [ ] HEB-177 [Distributed run conditions](specs/ecs-conditions/spec.md#requirement-heb-177-distributed-run-conditions)
- [ ] HEB-178 [Condition change ticks](specs/ecs-conditions/spec.md#requirement-heb-178-condition-change-ticks)

### ecs-graph

- [ ] HEB-179 [Topological sort](specs/ecs-graph/spec.md#requirement-heb-179-topological-sort)
- [ ] HEB-180 [Graph node order](specs/ecs-graph/spec.md#requirement-heb-180-graph-node-order)
- [ ] HEB-181 [Directed acyclic graph analysis](specs/ecs-graph/spec.md#requirement-heb-181-directed-acyclic-graph-analysis)
- [ ] HEB-182 [Dirty tracking of sorted graphs](specs/ecs-graph/spec.md#requirement-heb-182-dirty-tracking-of-sorted-graphs)
- [ ] HEB-183 [Node grouping](specs/ecs-graph/spec.md#requirement-heb-183-node-grouping)
- [ ] HEB-184 [Overlapping ordered groups](specs/ecs-graph/spec.md#requirement-heb-184-overlapping-ordered-groups)

### app

- [ ] HEB-185 [Default app structure](specs/app/spec.md#requirement-heb-185-default-app-structure)
- [ ] HEB-186 [Empty app](specs/app/spec.md#requirement-heb-186-empty-app)
- [ ] HEB-187 [App update order](specs/app/spec.md#requirement-heb-187-app-update-order)
- [ ] HEB-188 [Sub-app extraction](specs/app/spec.md#requirement-heb-188-sub-app-extraction)
- [ ] HEB-189 [Sub-app without extract function](specs/app/spec.md#requirement-heb-189-sub-app-without-extract-function)
- [ ] HEB-190 [App run and runner](specs/app/spec.md#requirement-heb-190-app-run-and-runner)
- [ ] HEB-191 [Run refused during plugin build](specs/app/spec.md#requirement-heb-191-run-refused-during-plugin-build)
- [ ] HEB-192 [Plugin lifecycle state](specs/app/spec.md#requirement-heb-192-plugin-lifecycle-state)
- [ ] HEB-193 [Plugin queries during setup](specs/app/spec.md#requirement-heb-193-plugin-queries-during-setup)
- [ ] HEB-194 [Non-unique plugins](specs/app/spec.md#requirement-heb-194-non-unique-plugins)
- [ ] HEB-195 [App world delegation](specs/app/spec.md#requirement-heb-195-app-world-delegation)
- [ ] HEB-196 [Required and disabling component registration](specs/app/spec.md#requirement-heb-196-required-and-disabling-component-registration)
- [ ] HEB-197 [Type registration](specs/app/spec.md#requirement-heb-197-type-registration)
- [ ] HEB-198 [App error handler](specs/app/spec.md#requirement-heb-198-app-error-handler)
- [ ] HEB-199 [Exit codes](specs/app/spec.md#requirement-heb-199-exit-codes)
- [ ] HEB-200 [Main schedule order editing](specs/app/spec.md#requirement-heb-200-main-schedule-order-editing)
- [ ] HEB-201 [Fixed main order](specs/app/spec.md#requirement-heb-201-fixed-main-order)
- [ ] HEB-202 [Fixed main loop sets](specs/app/spec.md#requirement-heb-202-fixed-main-loop-sets)
- [ ] HEB-203 [Shared system set labels](specs/app/spec.md#requirement-heb-203-shared-system-set-labels)
- [ ] HEB-204 [Schedule runner once](specs/app/spec.md#requirement-heb-204-schedule-runner-once)
- [ ] HEB-205 [Schedule runner loop](specs/app/spec.md#requirement-heb-205-schedule-runner-loop)
- [ ] HEB-206 [Plugin group order](specs/app/spec.md#requirement-heb-206-plugin-group-order)
- [ ] HEB-207 [Plugin group positions](specs/app/spec.md#requirement-heb-207-plugin-group-positions)
- [ ] HEB-208 [Plugin group missing target](specs/app/spec.md#requirement-heb-208-plugin-group-missing-target)
- [ ] HEB-209 [Plugin group disable](specs/app/spec.md#requirement-heb-209-plugin-group-disable)
- [ ] HEB-210 [Nested plugin groups](specs/app/spec.md#requirement-heb-210-nested-plugin-groups)
- [ ] HEB-211 [Hierarchy propagation](specs/app/spec.md#requirement-heb-211-hierarchy-propagation)
- [ ] HEB-212 [Propagation removal](specs/app/spec.md#requirement-heb-212-propagation-removal)
- [ ] HEB-213 [Propagation stop](specs/app/spec.md#requirement-heb-213-propagation-stop)
- [ ] HEB-214 [Propagation over](specs/app/spec.md#requirement-heb-214-propagation-over)
- [ ] HEB-215 [Parent component validation](specs/app/spec.md#requirement-heb-215-parent-component-validation)
- [ ] HEB-216 [Default task pool sizing](specs/app/spec.md#requirement-heb-216-default-task-pool-sizing)
- [ ] HEB-217 [Interrupt signal exit](specs/app/spec.md#requirement-heb-217-interrupt-signal-exit)
- [ ] HEB-218 [Panic reporting on the web](specs/app/spec.md#requirement-heb-218-panic-reporting-on-the-web)
- [ ] HEB-278 [Error panic hook on native targets](specs/app/spec.md#requirement-heb-278-error-panic-hook-on-native-targets)
- [ ] HEB-279 [Schedule runner loop on the web](specs/app/spec.md#requirement-heb-279-schedule-runner-loop-on-the-web)

### states

- [ ] HEB-219 [Insert state overrides init state](specs/states/spec.md#requirement-heb-219-insert-state-overrides-init-state)
- [ ] HEB-220 [Set if different](specs/states/spec.md#requirement-heb-220-set-if-different)
- [ ] HEB-221 [Reset pending state](specs/states/spec.md#requirement-heb-221-reset-pending-state)
- [ ] HEB-222 [State resources](specs/states/spec.md#requirement-heb-222-state-resources)
- [ ] HEB-223 [Sub-state existence](specs/states/spec.md#requirement-heb-223-sub-state-existence)
- [ ] HEB-224 [Multiple-source states](specs/states/spec.md#requirement-heb-224-multiple-source-states)
- [ ] HEB-225 [Same-state transitions propagate](specs/states/spec.md#requirement-heb-225-same-state-transitions-propagate)
- [ ] HEB-226 [Dependent transition order](specs/states/spec.md#requirement-heb-226-dependent-transition-order)
- [ ] HEB-227 [State conditions](specs/states/spec.md#requirement-heb-227-state-conditions)
- [ ] HEB-228 [Set state command](specs/states/spec.md#requirement-heb-228-set-state-command)
- [ ] HEB-229 [Last transition](specs/states/spec.md#requirement-heb-229-last-transition)
- [ ] HEB-230 [Despawn on state exit or enter](specs/states/spec.md#requirement-heb-230-despawn-on-state-exit-or-enter)
- [ ] HEB-231 [Despawn by transition predicate](specs/states/spec.md#requirement-heb-231-despawn-by-transition-predicate)
- [ ] HEB-232 [Disable and enable by state](specs/states/spec.md#requirement-heb-232-disable-and-enable-by-state)
- [ ] HEB-233 [State-scoped messages](specs/states/spec.md#requirement-heb-233-state-scoped-messages)
- [ ] HEB-234 [Reflected state access](specs/states/spec.md#requirement-heb-234-reflected-state-access)

### time

- [ ] HEB-235 [Clock advance](specs/time/spec.md#requirement-heb-235-clock-advance)
- [ ] HEB-236 [Clock advance backwards](specs/time/spec.md#requirement-heb-236-clock-advance-backwards)
- [ ] HEB-237 [Wrapped elapsed time](specs/time/spec.md#requirement-heb-237-wrapped-elapsed-time)
- [ ] HEB-238 [Real clock updates](specs/time/spec.md#requirement-heb-238-real-clock-updates)
- [ ] HEB-239 [Virtual clock speed](specs/time/spec.md#requirement-heb-239-virtual-clock-speed)
- [ ] HEB-240 [Virtual clock effective speed](specs/time/spec.md#requirement-heb-240-virtual-clock-effective-speed)
- [ ] HEB-241 [Virtual clock pause state](specs/time/spec.md#requirement-heb-241-virtual-clock-pause-state)
- [ ] HEB-242 [Zero fixed timestep](specs/time/spec.md#requirement-heb-242-zero-fixed-timestep)
- [ ] HEB-243 [Fixed overstep fraction](specs/time/spec.md#requirement-heb-243-fixed-overstep-fraction)
- [ ] HEB-244 [Discard fixed overstep](specs/time/spec.md#requirement-heb-244-discard-fixed-overstep)
- [ ] HEB-245 [Stopwatch](specs/time/spec.md#requirement-heb-245-stopwatch)
- [ ] HEB-246 [Timer progress queries](specs/time/spec.md#requirement-heb-246-timer-progress-queries)
- [ ] HEB-247 [Timer finish and reset](specs/time/spec.md#requirement-heb-247-timer-finish-and-reset)
- [ ] HEB-248 [Timer run conditions](specs/time/spec.md#requirement-heb-248-timer-run-conditions)
- [ ] HEB-249 [Paused condition](specs/time/spec.md#requirement-heb-249-paused-condition)
- [ ] HEB-250 [Paused condition while running](specs/time/spec.md#requirement-heb-250-paused-condition-while-running)
- [ ] HEB-251 [Manual time update strategies](specs/time/spec.md#requirement-heb-251-manual-time-update-strategies)
- [ ] HEB-252 [Automatic time source](specs/time/spec.md#requirement-heb-252-automatic-time-source)
- [ ] HEB-253 [Delayed commands](specs/time/spec.md#requirement-heb-253-delayed-commands)

### tasks

- [ ] HEB-254 [Scope results in spawn order](specs/tasks/spec.md#requirement-heb-254-scope-results-in-spawn-order)
- [ ] HEB-255 [Single-threaded pool builder settings](specs/tasks/spec.md#requirement-heb-255-single-threaded-pool-builder-settings)
- [ ] HEB-256 [Nested scopes](specs/tasks/spec.md#requirement-heb-256-nested-scopes)
- [ ] HEB-257 [Local tasks](specs/tasks/spec.md#requirement-heb-257-local-tasks)
- [ ] HEB-258 [Executor ticking](specs/tasks/spec.md#requirement-heb-258-executor-ticking)
- [ ] HEB-259 [Executor shutdown](specs/tasks/spec.md#requirement-heb-259-executor-shutdown)
- [ ] HEB-260 [Poll a future once](specs/tasks/spec.md#requirement-heb-260-poll-a-future-once)
- [ ] HEB-261 [Parallel slice mapping](specs/tasks/spec.md#requirement-heb-261-parallel-slice-mapping)
- [ ] HEB-262 [Parallel iterator adapters](specs/tasks/spec.md#requirement-heb-262-parallel-iterator-adapters)
- [ ] HEB-263 [Global task pools](specs/tasks/spec.md#requirement-heb-263-global-task-pools)
- [ ] HEB-264 [Main-thread task ticking](specs/tasks/spec.md#requirement-heb-264-main-thread-task-ticking)
- [ ] HEB-265 [Available parallelism](specs/tasks/spec.md#requirement-heb-265-available-parallelism)
- [ ] HEB-269 [Native task pool threads](specs/tasks/spec.md#requirement-heb-269-native-task-pool-threads)
- [ ] HEB-270 [Native task pool thread callbacks and shutdown](specs/tasks/spec.md#requirement-heb-270-native-task-pool-thread-callbacks-and-shutdown)
- [ ] HEB-271 [Native thread executor ownership](specs/tasks/spec.md#requirement-heb-271-native-thread-executor-ownership)

## Follow-up: candidate Quint models

- [ ] `quint/schedule_build.qnt`: ordering, sets, weak ordering, ignore-deferred edges and auto sync points (HEB-147, HEB-148, HEB-149, HRT-029..HRT-035).
- [ ] `quint/stepping.qnt`: stepping modes, cursor and breakpoints (HEB-161..HEB-166).
- [ ] `quint/state_transitions.qnt`: dependent state exit and enter order, sub-state existence and same-state propagation (HEB-226, HEB-223, HEB-225, HRT-046..HRT-055).
- [ ] `quint/message_buffers.qnt`: double buffering, cursors, missed messages and the fixed-main wait (HEB-104..HEB-115, HRT-017..HRT-019).
- [ ] `quint/observer_propagation.qnt`: propagation, halt and no double dispatch (HEB-122, HRT-024).
- [ ] `quint/fixed_time.qnt`: virtual clock clamping, fixed overstep and timer finishes (HEB-239, HRT-056..HRT-066).
