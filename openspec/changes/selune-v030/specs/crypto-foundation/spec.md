# Crypto foundation

## Purpose

Provide canonical bytes, scalar arithmetic, typed custody, and deterministic effects for Selûne cryptographic applications. Bind every native or Wasm behavior to a supported profile.

## ADDED Requirements

### Requirement: SCR-001 Secret handles

The native provider SHALL restrict node access to secret operations to opaque key handles.

#### Scenario: Use a signing key

- **WHEN** the shell creates, uses, rotates or closes a key
- **THEN** test that every allowed operation accepts an opaque handle and returns no key bytes.
- Exercise attempts to format, serialize, clone and compare a handle or expose it through an error. Inspect the public type surface and trace output. Use a distinct provider-owned path for importing key material.

### Requirement: SCR-002 Constant-time release evidence

When a target executes a secret primitive, the release gate SHALL require its target-specific constant-time evidence.

#### Scenario: Change an optimizer or target

- **WHEN** the source, build flags, toolchain, target or shipped binary changes
- **THEN** require a fresh evidence receipt for that exact tuple.
- Inspect secret-dependent branch and address traces under the stated leakage model. Check operand-sensitive instructions for the target. Run empirical timing tests on declared hardware against fixed and randomized input classes. Require a positive control with observable leakage and a clean baseline. Record tool limitations and CPU features. Admit native provider paths only after they pass their gate.

### Requirement: SCR-004 Wide arithmetic

The limb library SHALL implement exact widening multiplication, addition with carry and subtraction with borrow.

#### Scenario: Exercise a carry chain

- **WHEN** the corpus supplies maximum limbs, zero, carry-in, borrow-in and alternating bit patterns
- **THEN** compare the returned limbs and carry or borrow bits with an independent unbounded-integer oracle.
- Compare native, linear-memory Wasm, Wasm-GC and JavaScript results on the same vectors. Use a portable split-limb reference. State bounds at each intermediate operation. Require that a deliberate lost carry fails the corpus. Admit native specializations by measured benefit and parity.

### Requirement: SCR-007 Consensus capabilities

The consensus package gate SHALL reject every undeclared runtime capability in the transitive dependency graph.

#### Scenario: Import an effect through a dependency

- **WHEN** a package reaches time, entropy, I/O, threading, reflection, dynamic loading or unrestricted FFI
- **THEN** reject it before deployment, including when an indirect dependency introduces the import.
- Test a prohibited operation through each import mechanism. Reject a forbidden instruction even in unreachable code. Gate the compiled Wasm imports against the host ABI. Allow only explicit input values and bounded host calls with deterministic semantics. Treat manifest and artifact scanning as the v0.3.0 enforcement boundary. Submit the compiler profile upstream.

### Requirement: SCR-008 Cross-target determinism

For identical protocol inputs, the deterministic package SHALL produce identical bytes and stable error codes on all supported targets.

#### Scenario: Compare state transitions

- **WHEN** native, JavaScript and Wasm-GC execute the shared corpus
- **THEN** compare outputs, state roots, events and error codes byte for byte.
- Test integer boundaries, malformed encodings, duplicate keys and order-dependent collection traversal. Pin explicit-width integer behavior and stable ordering. Admit floating point and platform text normalization only after a protocol semantics proposal and parity evidence.

### Requirement: SCR-009 Metered Wasm

When a contract reaches a protocol resource limit, the consensus VM SHALL return the specified trap without committing writes.

#### Scenario: Exhaust a resource

- **WHEN** an accepted module exhausts gas, memory, stack, host-call budget or output capacity
- **THEN** compare the trap, charged cost and unchanged committed state with an independent reference.
- Test one unit below, at and above each boundary. Reject unknown Wasm features and imports before execution. Meter each instruction and any ABI byte work with a versioned cost. Debit the full cost before execution. Fix memory pages, guest call depth and output capacity at admission. Use an instrumented interpreter as the reference for the first prototype. Treat a JIT as a separate backend with its own conformance gate.

### Requirement: SCR-014 Deterministic effects and replay

Given a versioned replay file, the simulator SHALL reproduce the same normalized trace and invariant verdict.

#### Scenario: Replay a failing schedule

- **WHEN** another process runs the same simulator, scenario, seed, schedule and fault script
- **THEN** compare the trace digest, first failing event and invariant verdict.
- Compare canonical trace bytes on aarch64 and x86-64. Inject clock, timers, entropy, network and disk through explicit interfaces. Pin scheduler and trace formats. Use distinct random streams for scheduler and actors. Save a minimized schedule beside the original seed. Preserve failure identity through minimization.

### Requirement: SCR-015 Crash recovery and bounded concurrency

When a fault occurs, the node SHALL preserve safety invariants and keep queues within their configured bounds.

#### Scenario: Crash during a commit

- **WHEN** a partition, Byzantine message, queue stall or crash interrupts a commit or recovery
- **THEN** assert that committed roots remain valid and all queues respect backpressure.
- Inject crash points before and after journal write, synchronization, publish and acknowledgment. Model process and power loss, delayed writes, torn data and duplicate messages. Check cancellation releases resources. State liveness assumptions and test eventual progress only under the corresponding schedules. Check the real adapter on the supported filesystem and database configuration.

### Requirement: SCR-016 Scoped foreign byte access

The native FFI adapter SHALL confine every borrowed byte view to its synchronous foreign call.

#### Scenario: Attempt to retain a view

- **WHEN** a consumer retains, returns, stores or passes a borrowed view to another thread
- **THEN** reject the operation at the narrowest enforceable boundary.
- Pass the borrowed backing Bytes, absolute offset and length through the native shim. Check len against total minus offset before pointer arithmetic. Exercise empty views, aliases and errors. Prohibit callback reentry across this ABI. Use an owned copy when retention is necessary. Keep the zero-copy entry point internal until tests establish pointer validity and the adapter can enforce the scope. Run memory sanitizers and pinned dependency vectors on supported adapters.

### Requirement: SCR-017 Canonical encoding and transcripts

When the canonical decoder accepts bytes, its encoder SHALL reproduce those bytes exactly.

#### Scenario: Parse an alternate representation

- **WHEN** the decoder receives map encodings, trailing bytes, invalid field order or non-minimal lengths
- **THEN** reject the input with its specified error.
- Test both directions of the round trip. Test input, nesting and allocation limits. Frame the protocol ID, version, role, message type and field boundaries into each hashed or signed transcript. Test that changing a role, field boundary or version changes the framed bytes. Adopt SSZ as a separate versioned profile when an integration requires it.

### Requirement: SCR-018 Authenticated state

When the state store opens a committed version, it SHALL verify that reads and proofs match its declared root.

#### Scenario: Recover a committed version

- **WHEN** a reader loads state after a simulated crash or receives a stale or malformed proof
- **THEN** compare the recovered root with the committed root and reject the invalid proof.
- Use a SHA-256 sparse Merkle tree with logical depth 256. Verify consulted nodes and proofs against the trusted version root. Exercise inclusion and non-inclusion. Define ordering, empty hashes and node framing. Use SQLite with WAL and FULL synchronous commits for the first native adapter. Test the filesystem and database durability contract before deployment.

### Requirement: SCR-022 Key-provider isolation

The key provider SHALL enforce each key's allowed operations and export policy.

#### Scenario: Rotate a key or lose the provider

- **WHEN** a caller requests export, an unauthorized operation, a stale key handle or a failed provider session
- **THEN** require an explicit error and verify that no provider secret appears in logs, traces or replay files.
- Define key purpose, algorithm, version, authorization, rotation, revocation and recovery policy. Exercise unavailable, revoked and duplicate-provider cases. Wrap hardware and software providers behind the same capability types. Pilot one PKCS #11 mechanism. Bind each request ID to its authorized intent and key generation. Persist an unresolved post-dispatch outcome across restart and refuse automatic redispatch. Give FIDO2 user authorization, HSM signing and enclave attestation distinct capabilities. Document provider and attestation trust.
