# Query caching

## ADDED Requirements

### Requirement: SWB2-016 Canonical Typed Query Keys

When an application creates a QueryCache key, Selûne Web SHALL derive a canonical structural identity scoped by query schema, decoder version and application-defined data partition.

#### Scenario: Canonical identity

- **GIVEN** equivalent parameters encoded in different map orders and the same parameters scoped to different accounts
- **WHEN** the keys are constructed
- **THEN** equivalent parameters share identity, the account scopes are distinct, and incompatible codec versions cannot reuse the cached value

#### Scenario: Key collision

- **GIVEN** distinct canonical keys with the same injected hash
- **WHEN** the cache stores and retrieves both
- **THEN** canonical equality keeps their data and flights separate

### Requirement: SWB2-017 One Shared Query Flight

When consumers request the same available query, Selûne Web SHALL share one current flight per canonical key and apply completions only to the matching entry generation and flight.

#### Scenario: Shared consumers and cancellation

- **GIVEN** two observers and a pinned prefetch share a miss
- **WHEN** both observers detach and the prefetch is later cancelled
- **THEN** one request starts, it remains while pinned, and it aborts once the final owner leaves

#### Scenario: Obsolete completion

- **GIVEN** an invalidated flight and its replacement
- **WHEN** the old flight completes last
- **THEN** only the replacement can update the entry

### Requirement: SWB2-018 Query Freshness and Collection

When a read or collector checks a cache entry, Selûne Web SHALL use injected monotonic time to apply staleTime and gcTime and serve stale data during one background revalidation where data exists.

#### Scenario: Freshness boundary

- **GIVEN** a cached result, an active observer and a fake clock
- **WHEN** reads occur just before and exactly at staleTime
- **THEN** the first emits no refresh and the second returns stale data and schedules one refresh

#### Scenario: Idle collection

- **GIVEN** an entry has no waiter, pin or pending mutation
- **WHEN** time reaches the idle gcTime boundary
- **THEN** the entry is removed and expired callbacks cannot recreate it

### Requirement: SWB2-019 Query Tag and Prefix Invalidation

When an application invalidates an exact key, tag or structural key prefix, Selûne Web SHALL mark only matching entries stale, reject superseded flight completions and schedule at most one replacement per active key when refetch is permitted.

#### Scenario: Scoped invalidation

- **GIVEN** active and inactive entries sharing a tag or tuple prefix and similar textual prefixes in another partition
- **WHEN** the caller invalidates the tag and prefix in one turn
- **THEN** only matched entries in scope become stale, active requests deduplicate, and inactive entries wait for demand

#### Scenario: Exact match

- **GIVEN** two distinct keys in one partition with a shared prefix
- **WHEN** the caller invalidates one exact key
- **THEN** only that key becomes stale

### Requirement: SWB2-020 Optimistic Patch Rollback

When concurrent optimistic mutations affect a cached key, Selûne Web SHALL keep the confirmed base and deterministic ordered patches, serialize writes with overlapping affected keys, and reapply remaining patches over the accepted base when a mutation settles.

#### Scenario: Overlapping changes

- **GIVEN** two optimistic patches for the same record are visible in issue order
- **WHEN** the first write fails and the second write settles successfully after it
- **THEN** the failed patch alone is removed, the newer patch stays visible until settlement, and a late callback from the first write cannot replace the accepted base

#### Scenario: Refetch race

- **GIVEN** a query response arrives while a patch is pending
- **WHEN** the reducer admits the new base
- **THEN** the pending patch remains visible and is reapplied in the same order

### Requirement: SWB2-021 Dependent and Paginated Queries

When a query depends on another query or requests a new page, Selûne Web SHALL require resolved dependency inputs, reject registered dependency cycles and scope bounded pages by base key and page or cursor identity.

#### Scenario: Dependency gating

- **GIVEN** an unresolved dependency and a cyclic specification
- **WHEN** both are evaluated
- **THEN** the unresolved query schedules no request, and the cycle returns a typed configuration error without I/O

#### Scenario: Cursor scope

- **GIVEN** a previously paginated key and a new filter
- **WHEN** the old page completes after the filter changes
- **THEN** the result stays in its old key and cursor scope, and the new key's ordered pages stay within its configured cap

### Requirement: SWB2-022 Focus and Reconnect Refresh

When the application regains focus or connectivity, Selûne Web SHALL deduplicate enabled refresh work for stale active keys under the current visibility and connectivity inputs.

#### Scenario: Coalesced wakeups

- **GIVEN** stale active, fresh active and inactive keys
- **WHEN** focus and online transitions arrive together and are then repeated
- **THEN** each eligible stale active key starts at most one current flight and the other keys start none

#### Scenario: Visibility gate

- **GIVEN** a hidden offline page with stale active keys
- **WHEN** it comes online while hidden and subsequently becomes visible
- **THEN** it waits while hidden and refreshes each eligible stale key once when visible

### Requirement: SWB2-023 Bounded Pure Query State

When QueryCache processes an input or reaches a configured resource cap, Selûne Web SHALL compute state and commands in MoonBit without host promises or handles and enforce entry, page and charged-byte budgets through deterministic eviction or typed admission failure.

#### Scenario: Pure replay

- **GIVEN** the same actions, decoded values and injected times on native, js and wasm-gc
- **WHEN** the reducer runs with effects captured
- **THEN** the state and command traces agree and can be inspected without a host object

#### Scenario: Resource pressure

- **GIVEN** the cache holds protected entries and idle removable entries
- **WHEN** a result or optimistic patch needs more capacity
- **THEN** idle entries are evicted by a stable rule where possible, active and pinned data stay intact, and an over-budget admission has a typed result
