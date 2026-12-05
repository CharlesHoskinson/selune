# Canvas, input, frame clock, and bridge

The canvas port owns browser bootstrap, frame time, and input. Both browser targets share the typed native port.

## ADDED Requirements

### Requirement: SWB3-001 Target interface parity

When a Jenevelle v3 package builds for native, js, and wasm-gc, the Jenevelle runtime shall expose identical public package signatures on those targets.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-001 fixture
- **WHEN** the acceptance runner executes the case
  > Build each affected package and normalize its generated public MoonBit interface.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > All three interfaces match. The native browser port emits the same typed results under deterministic fault injection.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-001 mutant
- **WHEN** the runner injects the defect
  > Compile a target-private host type into the js public interface.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-001
```

### Requirement: SWB3-002 Explicit browser bootstrap

When a Wasm-GC application lacks an explicit browser bootstrap, the Jenevelle bridge shall expose only the headless host port.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-002 fixture
- **WHEN** the acceptance runner executes the case
  > Instantiate the same artifact before and after admission with browser effects traced.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > No DOM, WebGL2, Worker, IndexedDB, or Web Audio effect occurs before admission.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-002 mutant
- **WHEN** the runner injects the defect
  > Open a live host during module initialization.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-002
```

### Requirement: SWB3-003 Positive operation allowlist

If a WebIDL operation has no approved entry in the v3 operation manifest, then the Jenevelle generator shall reject that operation.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-003 fixture
- **WHEN** the acceptance runner executes the case
  > Request approved methods (including `HTMLMediaElement` streaming OST bindings and ABI v3 linear staging-arena WebGL2 overloads `arena_register` and `gl_*_arena`) and one unlisted method on the same approved interface.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Each approved method generates one exact import with zero hand-written JS game, glTF, or audio deck helpers. The unlisted method fails generation before output publication.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-003 mutant
- **WHEN** the runner injects the defect
  > Admit every method of an allowlisted interface.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-003
```

### Requirement: SWB3-004 Bridge ABI admission

If a generated import manifest differs from its pinned v3 ABI digest, then the Jenevelle bootstrap shall refuse to start the application.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-004 fixture
- **WHEN** the acceptance runner executes the case
  > Flip one digest word or change a capability signature. Include stale ABI 2, malformed versions and both string modes.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The bootstrap returns a typed ABI error before start or any user effect. Matched imports start exactly once.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-004 mutant
- **WHEN** the runner injects the defect
  > Compare only the version or first digest word.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-004
```

### Requirement: SWB3-005 Strict browser policy

While the Jenevelle browser runtime executes its strict CSP profile, the runtime shall use only the declared external same-origin modules and resources.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-005 fixture
- **WHEN** the acceptance runner executes the case
  > Run HTML, loader, worker and network fixtures under the pinned CSP and collect CSP reports and attempted dynamic code.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Both Wasm-GC string modes and js start with zero policy violations. The shell has zero inline script blocks or event attributes.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-005 mutant
- **WHEN** the runner injects the defect
  > Use inline bootstrap, eval, new Function, or an undeclared worker origin.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-005
```

### Requirement: SWB3-006 Generated glue byte budget

When a production web flavor is packaged, the Jenevelle build shall limit its reachable generated JavaScript glue to 16384 Brotli bytes.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-006 fixture
- **WHEN** the acceptance runner executes the case
  > Walk static imports, manifest-resolved dynamic imports, and worker entry edges from the shell and loader. Count each resolved module URL once and compress its entire file with the pinned recipe.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The sum meets the budget for each flavor. A revised budget requires an approved exact digest and numeric replacement cap.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-006 mutant
- **WHEN** the runner injects the defect
  > Omit an imported worker module, or collapse separately served URLs with identical bytes.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-006
```

### Requirement: SWB3-007 Host disposal and callback ownership

When a Jenevelle host is disposed, the runtime shall invalidate its owned handles and callbacks.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-007 fixture
- **WHEN** the acceptance runner executes the case
  > Schedule frames, listeners, workers, microtasks and async resource callbacks. Dispose with live resources and deliver late events.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Every owned effect is cancelled or ignored exactly once. New host generations work independently.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-007 mutant
- **WHEN** the runner injects the defect
  > Recycle a host slot while an old callback can still act.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-007
```

### Requirement: SWB3-008 Monotonic frame clock

When the browser schedules a frame, the Jenevelle canvas port shall deliver one monotonic timestamp to the active frame owner.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-008 fixture
- **WHEN** the acceptance runner executes the case
  > Drive foreground, long pause, duplicate timestamps, tab suspension and resume through a fake clock and Chromium.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > There is a single outstanding frame request. Time is clamped at the application boundary and never steps backward.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-008 mutant
- **WHEN** the runner injects the defect
  > Advance simulation twice from one callback or reissue frames after disposal.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-008
```

### Requirement: SWB3-009 Pointer and gesture arbitration

When a trusted pointer gesture changes canvas input ownership, the Jenevelle canvas port shall commit one transition under the active input epoch.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-009 fixture
- **WHEN** the acceptance runner executes the case
  > Replay pointer lock grant, denial, stale grant, escape, unlocked drag-look, focus loss and a competing menu event.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The owner, look deltas, button state and gesture outcome match the pinned trace. Late grants have no effect.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-009 mutant
- **WHEN** the runner injects the defect
  > Let one drag send both locked and unlocked deltas or acquire lock after a menu takes focus.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-009
```

### Requirement: SWB3-010 Canvas resize and input bounds

When the canvas viewport or device scale changes, the Jenevelle canvas port shall publish a bounded canonical viewport snapshot.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-010 fixture
- **WHEN** the acceptance runner executes the case
  > Exercise fractional device ratios, zero viewport, too-large backing dimensions, and changed pointer positions.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Backing dimensions and hit coordinates share the same snapshot. Invalid sizes leave the last valid state intact.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-010 mutant
- **WHEN** the runner injects the defect
  > Compute hit coordinates using a stale backing size.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-010
```
