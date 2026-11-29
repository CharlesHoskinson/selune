# TypeScript Effect (v3 & v4) Concurrency Model — Deep Study & MoonBit 1.0 RC1 Adoption Blueprint

**Date**: 28 November 2026  
**Sources studied**: Official Effect documentation and blog (`https://effect.website/docs`, `https://effect.website/blog`, including Effect 4.0 release & RC recaps), TypeScript source and migration files from `Effect-TS/effect@4.1.7` (`https://github.com/Effect-TS/effect/tree/v4.1.7`, MIT License), and local source audit of MoonBit 1.0 RC1 (`moonc v1.0.0-rc1+3c0520448`, `moonbitlang/core/async`, Apache-2.0 License).  
**Third-party notices**: See [`THIRD_PARTY_NOTICES.md`](../../THIRD_PARTY_NOTICES.md). Raw scraped upstream files are intentionally omitted from this distribution.

---

## 1. Executive Summary: Why Effect v4 and MoonBit 1.0 RC1 Converge

The original architecture document made an astute decision: **do not port Effect's `Effect<A, E, R>` monad to MoonBit**. Studying **Effect v4.0/v4.1.7** (released 30 September 2026) alongside MoonBit 1.0 RC1's actual `moonbitlang/core/async` runtime reveals an even deeper truth:

1. **Effect v4 itself threw away much of v3's heavyweight ZIO-era machinery.** Compared to v3, Effect 4.0 achieved **5× smaller minimal bundles** (35.6 kB → 7.1 kB), **6.4× higher concurrent task throughput** (0.71M → 4.57M tasks/s), and **86% less heap per 50,000 fibers** (157.5 MB → 21.8 MB) specifically by:
   - Flattening recursive tree-shaped `Cause` (`Empty | Sequential | Parallel`) into a **flat array of 3 reasons** (`Fail<E> | Die | Interrupt`);
   - Removing `FiberRef`, `FiberRefs`, `FiberRefsPatch`, `Differ`, and `Runtime<R>` + `RuntimeFlags` in favor of plain immutable `Context` / `Context.Reference`;
   - Eliminating intermediate `Exit` allocations in the fiber run loop and unbundling unnecessary scope finalizers;
   - Replacing ambiguous `fork` / `forkDaemon` with explicit lifecycle combinators (`forkChild`, `forkDetach`, `forkScoped`, `forkIn`).
2. **MoonBit 1.0 RC1 already bakes Effect's runtime core into the compiler and `core/async`** — compiler-tracked `async` functions without `await`, checked errors (`raise` / `noraise`), **static cancellation effects (`nocancel` + diagnostic `E0098`)**, structured concurrency (`with_task_group`), intrusive zero-allocation cancellable waiter queues, and a single-threaded cooperative coroutine scheduler with starvation-resistant IO slices and automatic deadlock detection.
3. **However, auditing MoonBit's actual `~/.moon/lib/core/async/*.mbt` exposes 6 concrete, production-critical gaps** where adopting **Effect v4's semantic contracts and data structures as thin, idiomatic MoonBit libraries** (with **zero monad wrapper**) dramatically strengthens MoonBit for large-scale agentic systems.

---

## 2. Complete Anatomy of the TypeScript Effect Concurrency Model (v3 → v4.1.7)

### 2.1 Execution Engine: `FiberImpl`, Cooperative Yielding & Keep-Alive

In Effect v4 (`packages/effect/src/internal/effect.ts`), every computation runs on a **`FiberImpl<A, E>`**, a lightweight virtual thread executing a trampoline over an explicit continuation stack (`_stack: Array<Primitive>`):

- **State of a fiber**: `id`, `context: Context<never>`, `interruptible: boolean`, `currentOpCount: number`, `_stack`, `_observers`, `_exit`, `_children`, `_parent`, `_interruptedCause`, `_deferredInterrupt`, `_running`, `supervisor`, and `cache` (cached hot references: `scheduler`, `maxOpsBeforeYield`, `supervisor`, `runtimeMetrics`, `stackFrame`).
- **Cooperative fairness (`Scheduler.ts`)**: `Scheduler` exposes `executionMode: "sync" | "async"`, `shouldYield(fiber)` (defaulting to `MaxOpsBeforeYield`, overridable via `References.MaxOpsBeforeYield` / `PreventSchedulerYield`), and `makeDispatcher(): SchedulerDispatcher` with prioritized `scheduleTask(task, priority)` + synchronous `flush()` (lower numeric priority runs first; equal priorities FIFO).
- **Automatic process keep-alive (new in v4)**: Core fibers maintain a reference-counted keep-alive handle so waiting on `Deferred.await` or `Latch.await` never causes premature Node/Bun exit without `runMain`.
- **Lifecycle combinators (v4)**:
  - `Effect.forkChild(eff, { startImmediately?, uninterruptible? })`: Child fiber owned by parent; interrupted automatically when parent exits.
  - `Effect.forkDetach(eff, opts)` (v3 `forkDaemon`): Detached from parent lifecycle.
  - `Effect.forkScoped(eff, opts)` / `Effect.forkIn(scope, eff, opts)`: Lifetime bound atomically (interruption-safely!) to a `Scope`. Closing the scope from another fiber interrupts the scoped fiber and awaits all its finalizers; a fiber closing its *own* scope is neither interrupted nor self-awaited.
  - `startImmediately: false` (default) queues start on the dispatcher; `true` runs synchronously until first suspension/yield/completion.
  - `uninterruptible: false` (default) starts interruptible even when forked inside an uninterruptible region (`"inherit"` preserves parent status).

### 2.2 Asynchronous Interruption & Masking Semantics

Effect explicitly rejects cooperative flag polling (where forgetting to poll causes hangs) in favor of **asynchronous, region-masked interruption**:

- **Interruptible by default**: Any fiber can be interrupted at any instruction boundary unless inside an uninterruptible region.
- **Sticky interrupt accumulation**: `interruptUnsafe(fiberId, annotations)` records `Cause.interrupt(fiberId)` into `_interruptedCause` (merging multiple interruptors). If the fiber is currently uninterruptible, interruption is deferred; the moment `setInterruptibleTrue` pops off `_stack` (or `setFiberInterruptible` runs), the fiber immediately fails with `_interruptedCause`.
- **Back-pressuring vs fire-and-forget**:
  - `Fiber.interrupt(fiber)` (v4 returns `Effect<void>`) sends the interrupt AND **waits until all finalizers finish** (back-pressuring so replacements cannot race teardown).
  - `Effect.forkChild(Fiber.interrupt(fiber))` or `fiber.interruptUnsafe()` requests cancellation without waiting.
- **Masking with `restore` (`Effect.uninterruptibleMask`)**: The single most critical primitive for leak-free resource code:
  ```ts
  Effect.uninterruptibleMask((restore) =>
    acquire.pipe(
      Effect.flatMap((res) =>
        restore(use(res)).pipe(Effect.ensuring(release(res)))
      )
    )
  )
  ```
  Acquisition and release run uninterruptibly; `restore(...)` selectively re-enables the *outer* interruptibility state only around `use(res)` (if the outer region was already uninterruptible, `restore` is a no-op!).

### 2.3 Lossless Failure Model: Flat `Cause<E>` & `Exit<A, E>` (v4 Redesign)

- **Three distinct failure classes** (never conflated):
  1. `Fail<E>`: Expected, typed domain error.
  2. `Die`: Unexpected defect / bug / panic (invisible to `E`, never silently caught by ordinary error handlers).
  3. `Interrupt(fiberId?)`: Cancellation carrying who triggered it.
- **v4 Flattening**: `Cause<E> = { readonly reasons: ReadonlyArray<Fail<E> | Die | Interrupt> }`. `Cause.empty` is `reasons.length === 0`. `Cause.combine(a, b)` concatenates reasons—meaning **neither concurrent sibling failures nor finalizer failures ever overwrite the primary failure!**
- **`Exit<A, E>`** = `Success<A> | Failure<Cause<E>>`. Every fiber, finalizer, and `Deferred` settles to a lossless `Exit`.

### 2.4 Composable Resource Lifetimes: `Scope` & `Finalizer`

- **`Scope`** is a first-class, transferable resource container (`Scope.make(strategy?: "sequential" | "parallel")`):
  - `Scope.addFinalizerExit(scope, (exit: Exit<unknown, unknown>) => Effect<void>)` registers cleanup that **receives the exact `Exit`** (enabling commit-on-success vs rollback-on-failure/interrupt!).
  - **Ordering**: `"sequential"` runs finalizers strictly in **reverse (LIFO)** order; `"parallel"` runs them concurrently.
  - **Lossless cleanup error collection**: Closing a scope runs **every** finalizer even if earlier finalizers fail or die, combining all finalizer causes via `Cause.combine`—never discarding an error.
  - **Child scopes (`Scope.fork`)**: Sub-lifetimes that can be closed early (and in v4 detach cleanly from parent without leaking a parent finalizer).

### 2.5 Structured Concurrency Operators & Primitives Inventory

| Layer | Effect v4 Primitives | Key Guarantees & Semantics |
|---|---|---|
| **Combinators** | `Effect.all`, `Effect.forEach`, `Effect.race`, `Effect.raceAll`, `Effect.raceFirst`, `Effect.timeout*`, `Effect.retry`, `Effect.repeat` | Bounded `{ concurrency: N \| "unbounded" \| "inherit" }`, `{ discard }`, fail-fast sibling interruption (with startup-race protection), `mode: "either" \| "validate"` for error accumulation |
| **Dynamic Supervision** | `FiberHandle<A, E>`, `FiberMap<K, A, E>`, `FiberSet<A, E>` | Scoped containers tracking live fibers: `FiberHandle` (single slot, replacing interrupts previous and tracks old interrupting fibers in `fibers: Set`!), `FiberMap` (keyed workers, replace/remove), `FiberSet` (dynamic group), `join`, `awaitEmpty`, auto-interrupt on scope close |
| **Synchronization** | `Deferred<A, E>`, `Latch`, `Semaphore` | `Deferred`: one-shot async promise (`succeed`/`fail`/`failCause`/`interrupt`/`poll`/`completeWith`). `Latch`: reusable open/close gate (`open`/`close`/`release`/`whenOpen`). `Semaphore`: **multi-permit** (`withPermits(n)`, `withPermitsIfAvailable(n)`, `resize(n)`, `takeScoped(n)`), waiter overtaking for smaller fits without reserving permits early |
| **Messaging** | `Queue<A, E = never>`, `PubSub<A>` | `Queue` (v4 unified Queue+Mailbox): 4 backpressure strategies (`unbounded`, `bounded/suspend`, `dropping`, `sliding`), typed `end`/`fail`/`failCause`/`shutdown` + `Done` sentinel, batch `offerAll`/`takeAll`/`takeBetween`. `PubSub`: fan-out broadcast with per-subscriber scoped `Subscription`, replay window, and backpressure |
| **Concurrent State** | `Ref<A>`, `SynchronizedRef<A>`, `SubscriptionRef<A>` | `Ref`: atomic sync CAS/modify. `SynchronizedRef`: serialized *effectful* updates (`updateEffect`/`modifyEffect`) via internal semaphore. `SubscriptionRef`: `SynchronizedRef` + `changes` `Stream` emitting current value + updates |
| **Software Transactional Memory (STM)** | `Effect.tx`, `Effect.txRetry`, `TxRef`, `TxQueue`, `TxPubSub`, `TxSemaphore`, `TxDeferred`, `TxHashMap`, `TxHashSet`, `TxChunk`, `TxPriorityQueue`, `TxReentrantLock`, `TxSubscriptionRef` | Composable atomic multi-variable transactions using an optimistic read/write journal (`TransactionMetaInner`). Retries automatically on conflict or explicit `Effect.txRetry` (waking when any read `TxRef` changes!). Enables composing `take(q1)` + `offer(q2)` atomically without deadlocks! |
| **Resource Sharing & Pooling** | `RcRef<A, E>`, `RcMap<K, A, E>`, `ScopedRef<A>`, `Pool<A, E>`, `ScopedCache` | `RcRef`/`RcMap`: reference-counted shared scoped resources with per-key `idleTimeToLive`, `capacity`, `invalidate`, `touch` (rebuilt lazily on demand). `Pool`: fixed or dynamic TTL pool (`minSize`, `maxSize`, `targetUtilization`, `invalidate`, `use`) |
| **Scheduling & Resilience** | `Schedule<Out, In, E, R>`, `ExecutionPlan`, `RequestResolver` (batching) | Composable schedule algebra (`exponential`, `spaced`, `jittered`, `recurs`, `whileInput`, `union`, `intersect`, `andThen`, `cron`). `ExecutionPlan`: multi-step fallback across providers with per-step `Schedule` + `attempts` + `while` predicates. Automatic request batching & caching |
| **Context, Observation & Testing** | `Context.Service`, `Context.Reference`, `Layer` (memoized), `Supervisor`, `TestClock` | Explicit service environment, scoped immutable defaults (replacing `FiberRef`), `Supervisor` fiber lifecycle hooks (`onStart`, `onEnd`), virtual `TestClock` (`adjust`, `setTime`, `sleep`) for instant deterministic time testing |

### 2.6 Hard-Won Concurrency Bugs Fixed in Effect v4 RC (Aug–Sep 2026 Audit)

From Effect's September & August 2026 RC correctness sweeps—these are the **exact edge cases any MoonBit port MUST test under DST and Quint**:
1. **Taker/offerer parking forever after yield & lost wakeups during taker registration** (race between checking empty/full, registering waiter, and concurrent offer/take).
2. **Batch taker wake loops on partial offers** (waking only one waiter or failing to wake subsequent waiters when a batch partially satisfies them).
3. **Cleanup registration interruption gaps** (interrupt arriving *between* acquiring a resource and registering its finalizer).
4. **`race` losers left running when the race settles during startup** (before loser fibers finish scheduling).
5. **`ScopedRef.set` / `Layer.MemoMap` orphaning or hanging on concurrent interruption or cleanup defects**.
6. **Spans never closing when a traced region is interrupted as it starts**.
7. **Lost failures during concurrent interruption** (fixed by flat `Cause.combine` preserving every reason).

---

## 3. Direct Audit of MoonBit 1.0 RC1 (`moonbitlang/core/async`)

Auditing the actual installed `~/.moon/lib/core/async/` source files (`coroutine.mbt`, `scheduler.mbt`, `task_group.mbt`, `semaphore.mbt`, `aqueue.mbt`, `async.mbt`) gives ground-truth clarity on how MoonBit's runtime works:

### 3.1 What MoonBit 1.0 RC1 Already Provides Natively

| Capability | Actual MoonBit 1.0 RC1 Implementation | Assessment vs. Effect v4 |
|---|---|---|
| **Virtual threads / coroutines** | `Coroutine` (`coro_id`, `state: Done\|Fail(Error)\|Cancelled\|Running\|Suspend(cont)`, `shielded: Bool`, `cancelled: Bool`, `ready: Bool`, `downstream: Set[Coroutine]`, `loc: SourceLoc`) | **Stronger ergonomics & zero monad allocation.** Native CPS/async compilation; no `yield*` generator overhead. |
| **Cooperative scheduler** | Global singleton `scheduler` (`run_later: Deque[Coroutine]`, `all_coros: Set[Coroutine]`). `reschedule()` snapshots `n = run_later.length()` so newly woken tasks wait for next IO poll slice. | Good starvation resistance, **but global singleton** (not swappable per test/DST!). No op-count auto-yield (`pause()` is manual). |
| **Structured concurrency** | `with_task_group(tg => ...)`, `tg.spawn`, `tg.spawn_bg`, `tg.spawn_loop`, `tg.return_immediately`, `all(tasks, max_concurrency?)`, `any(tasks, max_concurrency?, allow_failure?)` | Clean structured nursery. Every spawned coroutine is guaranteed to run its leading `defer` even if cancelled before first step (`coroutine.mbt:170-175`). |
| **Cancellation & static checking** | Level-triggered `coro.cancelled && !coro.shielded`. Static `nocancel` qualifier + warning **E0098 (`cancellable_defer`)** + `protect_from_cancel(f) -> X nocancel` + `handle_cancellation` + `is_being_cancelled()`. | **Static `nocancel` beats TypeScript!** Note: cancellation is *not* a normal `Error` value (requires `handle_cancellation` or `defer`). |
| **Deadlock detection** | Automatic runtime deadlock detection + `set_deadlock_handler((Array[SourceLoc]) -> Unit)` | **Superior to Effect** (which has no runtime deadlock detector, only `TestClock` idle warnings). |
| **Async queues (`aqueue::Queue[X]`)** | All 4 backpressure kinds (`Unbounded`, `Blocking(n)`, `DiscardOldest(n)`, `DiscardLatest(n)`), point-to-point reader/writer handover, `close(error~, clear~)`, cancellation-safe handover (swallows cancel if value already transferred so no message is lost!). | Very close to Effect `Queue`! Missing batch ops (`take_all`/`take_between`/`offer_all`), typed `Done` vs `Error` distinction, and `await_shutdown`. |
| **Sync primitives** | `Mutex`, single-permit `Semaphore(size, initial_value~)`, `Cond` (`wait`/`signal`/`broadcast`), `Lazy[X]`, `Timer`, `sleep`, `with_timeout`, `with_timeout_opt`, `retry(Immediate\|FixedDelay\|ExponentialDelay)` | Solid low-level core, but missing multi-permit `Semaphore`, `Deferred`, `Latch`, `PubSub`, `FiberHandle`/`Map`/`Set`, `RcRef`/`RcMap`, `Pool`, `Schedule` algebra, `Tx*` STM, and `TestClock`. |

### 3.2 Concrete Gaps & Traps Discovered in MoonBit's `core/async` Source

1. **TRAP 1 — Silent Error Overwriting in `TaskGroup` (`task_group.mbt:82-90` and `269-273`)**:
   ```moonbit
   // task_group.mbt:269-273
   while tg.group_defer.pop() is Some(defer_block) {
     defer_block() catch {
       err => tg.state = Fail(err) // <-- OVERWRITES prior primary Fail(err) OR Cancelled!
     }
   }
   ```
   And similarly at lines 82-89, if two siblings fail concurrently, the second `self.state = Fail(err)` overwrites the first! **Primary failures and cancellation states are silently lost.**
2. **TRAP 2 — Returned Errors Do Not Cancel Siblings**:
   `TaskGroup` cancels siblings only when a task *raises* an error (with `allow_failure=false`). Returning `Result::Err(...)` or `Outcome::Failure(...)` completes the coroutine as `Done` and leaves siblings running unless fail-fast code explicitly triggers cancellation.
3. **TRAP 3 — No `uninterruptibleMask(restore)`**:
   `protect_from_cancel` (`coroutine.mbt:238-254`) sets `coro.shielded = true` and restores `false` on exit, with **no mechanism to temporarily unshield** inside an acquire-use-release bracket, and it disables `with_timeout` inside the shielded region. (In fact, `async.mbt:150` explicitly warns about this.)
4. **TRAP 4 — `TaskGroup::add_defer` Is Blind to Exit Outcome & Strictly Sequential**:
   Finalizers registered with `add_defer` have signature `async () -> Unit nocancel` — they cannot distinguish `Success` vs `Failure` vs `Cancelled`, cannot run in parallel (`Parallel` close strategy), cannot outlive or transfer across scopes (`Scope::fork`, `RcMap`), and have no built-in cleanup timeout bound.
5. **TRAP 5 — `E4188`: `async` Cannot Combine with `raise?`**:
   Confirmed live on `moonc v1.0.0-rc1`: `async fn f() -> Unit raise?` is a compile error (`E4188`). Core state machines and business logic that need polymorphic error handling (or pure synchronous DST) must remain non-`async`.
6. **TRAP 6 — Global Hardcoded Clock & Scheduler**:
   `now()`, `sleep()`, `Timer`, and `scheduler` are process-global singletons. Deterministic simulation testing (1M seeded schedules, FoundationDB/TigerBeetle style) cannot run on raw `core/async` without an explicit injected `ClockService` / `SchedulerService` boundary!

---

## 4. Adoption Blueprint: How to Adopt Effect v4 Concurrency Idiomatically in MoonBit

### Design Rule: **Direct-Style Structured Concurrency, Zero Monad Tax**

Do **NOT** create `struct Effect[A, E, R]((R) -> async () -> Exit[A, E])` in MoonBit. In TypeScript, the `Effect<A, E, R>` monad exists only because JavaScript lacks checked errors, lacks `nocancel`, lacks structured task groups, and lacks zero-cost continuations. MoonBit has all four natively!

Instead, adopt Effect v4's **semantic algebra and concurrency library suite** as three clean layers:

```
┌─────────────────────────────────────────────────────────────────────────┐
│ Layer 3: High-Level Resilient Concurrency (pure MoonBit on Layers 1-2)  │
│  FiberHandle / FiberMap / FiberSet · RcRef / RcMap · Pool               │
│  Schedule algebra · ExecutionPlan · PubSub · SubscriptionRef            │
│  Tx* Optimistic STM (TxRef, TxQueue, TxSemaphore, tx, tx_retry)         │
├─────────────────────────────────────────────────────────────────────────┤
│ Layer 2: Structured Runtime & Resource Primitives (isolated async pkg)  │
│  Scope (Sequential/Parallel, Exit-aware, bounded protected cleanup)     │
│  Deferred[A, E] · Latch · Multi-Permit Semaphore · SynchronizedRef      │
│  Typed Queue[A, E] (batch + Done/Fail) · Bounded cleanup helpers        │
├─────────────────────────────────────────────────────────────────────────┤
│ Layer 1: Pure Sync Foundation (NO async, full raise?, 100% DST-ready)   │
│  Flat Cause[E] & Reason[E] (Fail | Die | Interrupt) · Exit[A, E]        │
│  Outcome[A, E] (Success | Failure | Interrupted | Defect | WithCleanup) │
│  Explicit Service Records (ValidationServices: Clock, Process, Trace…)  │
│  Deterministic TestClock & Seeded Virtual Scheduler                     │
└─────────────────────────────────────────────────────────────────────────┘
```

### 4.1 Concrete MoonBit API Blueprint (Idiomatic 1.0 RC1)

#### A. Lossless Flat `Cause[E]` & `Exit[A, E]` (Replaces Single `Error` Overwrite)

```moonbit
///|
pub(all) enum Reason[E] {
  Fail(E)
  Die(String)            // defect / unexpected panic message + loc
  Interrupt(Int32?)      // optional interruptor task/fiber id
} derive(Eq, Debug)

///|
pub(all) struct Cause[E] {
  reasons : Array[Reason[E]]
} derive(Eq, Debug)

///|
pub fn[E] Cause::combine(self : Cause[E], other : Cause[E]) -> Cause[E] {
  let out = self.reasons.copy()
  out.append(other.reasons)
  { reasons: out }
}

///|
pub(all) enum Exit[A, E] {
  Success(A)
  Failure(Cause[E])
} derive(Eq, Debug)
```

Directly bridges to our platform's `Outcome[A, E]` (`Success`, `Failure`, `Interrupted`, `Defect`, `FailureWithCleanup(E, Array[CleanupFailure])`): **zero error overwriting** when siblings or finalizers fail!

#### B. Exit-Aware, Bounded, Lossless `Scope`

```moonbit
///|
pub(all) enum FinalizerStrategy {
  Sequential // LIFO
  Parallel   // concurrent teardown inside bounded protected TaskGroup
}

///|
pub struct Scope {
  strategy : FinalizerStrategy
  cleanup_timeout_ms : Int32
  priv mut closed : Bool
  priv finalizers : Array[async (Exit[Unit, Error]) -> Unit nocancel]
  priv children : Array[Scope]
}
```

Key guarantees adopted verbatim from Effect v4 `Scope.ts`:
- `acquire_release(scope, acquire, release)` wraps acquisition inside `protect_from_cancel` and registers `release` before returning—closing Effect's **cleanup registration interruption gap**.
- `scope.close(exit)` runs **every** finalizer even if one fails, accumulates all cleanup failures into `Cause::combine` / `Outcome::FailureWithCleanup`, wraps each finalizer in a **bounded cleanup timeout** (preventing hung `nocancel` finalizers from deadlocking teardown!), and removes forked child scopes cleanly.

#### C. `Deferred[A, E]`, `Latch`, and Multi-Permit `Semaphore`

- **`Deferred[A, E]`**: One-shot promise built on `@cond_var.Cond` + `Ref[Exit[A, E]?]`. Exposes `succeed`, `fail`, `fail_cause`, `interrupt`, `poll`, `is_done`, `wait` (cancellable!), and `complete_with`.
- **`Latch`**: Reusable gate (`open`, `close`, `release` one-shot wake, `when_open`, `is_open`). Built on `Cond` + `Bool` state.
- **Multi-Permit `Semaphore`**: Replaces MoonBit's single-permit `core/async/semaphore` when variable permits (`n > 1`) or dynamic `resize(new_max)` are needed. Uses Effect v4's **non-reserving waiter queue** (`firstAvailableWaiter`) so a cancelled waiter never leaks permits and smaller requests aren't head-of-line blocked unnecessarily (with optional strict-FIFO flag). `with_permits(n, f)` acquires uninterruptibly, runs `f` interruptibly, and releases in `defer`.

#### D. Structured Dynamic Supervision: `FiberHandle`, `FiberMap`, `FiberSet`

Maps Effect v4's three production supervision containers onto a MoonBit `TaskGroup` + `Scope`:
- **`FiberHandle[A, E]`**: Holds at most one active task; `run(f)` cancels & tracks any previous task (preventing overlap or leaking replaced tasks while their finalizers drain, matching Effect v4 `FiberHandle.ts`!). Ideal for debounced re-indexing or latest-wins speculative runs.
- **`FiberMap[K, A, E]`**: Keyed map of supervised tasks (`run(key, f)` replaces existing key safely; `remove(key)` cancels & awaits teardown; `await_empty()`). Ideal for per-candidate validation workers and per-cell lease supervisors!
- **`FiberSet[A, E]`**: Unkeyed dynamic set of supervised tasks that auto-evict on completion and auto-cancel on `Scope` close.

#### E. Optimistic STM (`TxRef`, `TxQueue`, `TxSemaphore`, `tx`, `tx_retry`)

Because MoonBit's `core/async` runs on a **single-threaded cooperative event loop**, Effect v4's optimistic STM (`Effect.tx` + `TxRef`) is **shockingly clean and fast** to implement in MoonBit:
- A transaction maintains a lightweight `TxJournal` (`reads: Map[TxId, (Version, Any)]`, `writes: Map[TxId, Any]`).
- Because synchronous code between suspension points cannot be preempted by another coroutine, a purely synchronous `tx(body)` commits atomically in **one uncontended pass**!
- When `tx_retry()` is called (e.g., `TxQueue::take` on an empty queue, or `TxSemaphore::acquire(n)` when permits < `n`), the transaction rolls back its write log, attaches a `Cond`/waiter to every `TxRef` in its `reads` set, suspends (cancellably!), and retries the instant *any* read `TxRef` commits a new version!
- **Payoff for our MoonBit Agentic Platform**: Composing multi-structure invariants (e.g., atomically acquiring a hotspot lease + enqueueing a speculative batch + updating cell state) becomes deadlock-free and composable!

#### F. `RcRef` / `RcMap` (Idle-TTL Resource Sharing) & `Pool`

- **`RcMap[K, A, E]`**: Directly solves one of our platform's hardest scaling problems—**reusing warm package SQLite fact stores or validation worktrees across concurrent agents** with automatic ref-counting, `idle_ttl` eviction, `capacity` cap, and `invalidate(key)` when a package's `ManifestDigest` moves!
- **`Pool[A, E]`**: Directly implements the **queue-owned pool of validation worktrees** from *Agent Worktrees* (Section 8: "a small pool of validation worktrees owned by the queue, each a cell with its own lease, reused across batches")!

#### G. `Schedule` Algebra & `ExecutionPlan`

- Replace MoonBit's rigid 3-variant `RetryMethod` enum with a composable pure state-machine **`Schedule[In, Out]`**:
  - Primitives: `recurs(n)`, `spaced(ms)`, `exponential(base, factor, max)`, `jittered(seed_rng)`, `while_input(pred)`, `until_output(pred)`.
  - Combinators: `union` (shortest delay, continue while either continues), `intersect` (longest delay, continue while both continue), `and_then` (sequential phases, e.g., 3 fast retries then exponential backoff).
  - Pure & clock-injected: takes `ClockService` + seeded PRNG so retries are 100% deterministic under DST!

#### H. `TestClock` & Virtual `Scheduler` (Essential for DST!)

- Never call `@async.now()` or `@async.sleep()` directly in platform logic.
- Define a `ClockService` trait (`now_ms() -> Int64`, `sleep_ms(Int32) -> Unit`) with two implementations:
  1. `LiveClock` (delegates to `@async.now` / `@async.sleep`),
  2. `TestClock` (priority-queue of `(wake_at_ms, Deferred/Waiter)` + `adjust(delta_ms)` / `set_time(t)` + deterministic tie-breaking by waiter ID!).
- Pair with a single-threaded deterministic `VirtualScheduler` (mirroring Effect v4 `SchedulerDispatcher::flush()`), enabling **1,000,000+ seeded schedules per minute** with exact fault replay.

### 4.2 Upstream MoonBit Language/Stdlib Proposals (Small, High-Leverage)

To close the remaining runtime gaps at the MoonBit language/stdlib level, three tiny additions to `moonbitlang/core/async` would make MoonBit a first-class Effect-grade concurrency platform:
1. **Fix `TaskGroup` error accumulation (`task_group.mbt:88, 271`)**: Preserve primary error + secondary/defer errors (e.g., `TaskGroupState::Failed(Array[Error])` or `Cause`) instead of overwriting `tg.state = Fail(err)`.
2. **Scoped `unprotect_cancel` / `protect_with_restore`**: Return a lexically scoped `RestoreToken` from `protect_from_cancel` so `acquire_use_release` can re-enable cancellation strictly inside `use` without breaking `with_timeout`.
3. **Pluggable Event Loop / Virtual Clock hook**: Extend `external_loop_integration` so `core/async` tests can run directly against a deterministic `TestClock` + seeded ready-queue order.

---

## 5. Immediate Integration Into Our Swarm

This study directly informs our active 11-agent MoonBit Agentic Platform build:
- **`libs/runtime` (`@runtime-queue`)**: Implements flat `Cause[E]`, `Exit[A, E]`, `Outcome[A, E]` (fixing `task_group.mbt`'s error overwrite!), `Scope` (LIFO + Parallel, Exit-aware, bounded cleanup), `Deferred`, `Latch`, multi-permit `Semaphore`, `FiberHandle`/`FiberMap`/`FiberSet`, `Schedule` algebra, and `TestClock`/`ClockService` — all cleanly layered so `libs/queue` and `libs/sim` stay pure/sync and run 1,000,000 deterministic schedules natively!
- **`libs/cells` (`@worktree-cells`)**: Uses `Pool` semantics for the queue's validation worktree pool, `FiberMap` semantics for per-cell lease supervisors, and `Scope`/protected cleanup for atomic cell sealing.
- **`libs/sim` & `spec/` (`@dst-quint`)**: Incorporates Effect v4's September 2026 concurrency bug classes (lost wakeups, startup race losers, cleanup registration gaps, concurrent failure overwriting) into the DST fault injector and Quint invariants.

---

## 6. Upstream References

All primary sources were reviewed on 2026-11-28 directly from upstream repositories and documentation (raw third-party copies are omitted from this repository; see [`THIRD_PARTY_NOTICES.md`](../../THIRD_PARTY_NOTICES.md)):
- **Effect v4 Documentation**: `https://effect.website/docs/` (`concurrency/*`, `resource-management/*`, `data-types/{cause,exit}`, `error-management/*`, `state-management/*`, `scheduling/*`, `runtime`, `observability/tracking-fibers`, `batching`, `caching/*`, `requirements-management/*`, `stream/*`).
- **Effect v3 Documentation**: `https://effect.website/docs/` (`testing/testclock`, `additional-resources/effect-vs-promise`, `additional-resources/coming-from-zio`).
- **Effect v4 Blog & Release Notes**: `https://effect.website/blog/` (`releases/effect/40`, `releases/effect/40-beta`, `effect-v4beta-{launch-to-may,june,july}-recap`, `effect-v4-rc-{august,september}-recap`, `effect-4-first-week`, `module-of-the-week/*`).
- **Effect v4.1.7 Source & Migration Guides (MIT License)**: `https://github.com/Effect-TS/effect/tree/v4.1.7` (`packages/effect/src/{internal/effect,Fiber,Cause,Exit,Scope,Queue,PubSub,Deferred,Semaphore,Latch,FiberHandle,FiberMap,FiberSet,Pool,RcRef,RcMap,Scheduler,Supervisor,ExecutionPlan,References,SynchronizedRef,SubscriptionRef,TxRef,TxQueue,TxPubSub,TxSemaphore,TxDeferred,TxHashMap,testing/TestClock}.ts`, `MIGRATION.md`, `migration/*.md`).
- **MoonBit 1.0 RC1 Standard Library (Apache-2.0 License)**: `https://github.com/moonbitlang/core` (`async/{pkg.generated.mbti,async.mbt,task_group.mbt,internal/coroutine/{coroutine,scheduler}.mbt,semaphore/semaphore.mbt,aqueue/aqueue.mbt,cond_var/pkg.generated.mbti}`).
