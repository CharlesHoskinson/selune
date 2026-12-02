# Browser and WebAssembly signing design

## 1. Packages and admission

`libs/crypto_wasm_signer/` owns the typed signing state, scalar and projective helpers, strict encodings, and the post-sign verifier. The production signing build targets linear-memory `wasm`. Native builds of this package exist for unit tests. Build configuration and downstream compile-fail fixtures must exclude every secret entry point on `wasm-gc` and `js`.

`bindings/wasm-signer/` owns the signer window, dedicated worker, browser capability probes, WebCrypto calls, IndexedDB and OPFS adapters. The TypeScript host coordinates custody and approval. It does not implement curve or nonce arithmetic. The existing `libs/crypto_ecdsa` module, native C11 vault and managed verification packages retain their manifests and entry points.

A `BrowserHardenedWasmSigner` accepts a request only after it admits the target, origin, browser features, custody mode and algorithm. Validate the emitted module and its import closure against the release manifest before key use. Bundle its bytes into the pinned worker asset so the signing phase needs no application network requests. Require secure contexts. Admit an independently tested browser and feature combination. Unknown or mismatched combinations return typed failures.

| Type | Contract |
| --- | --- |
| `CustodyMode` | `PersistentOpfs` or `EphemeralSessionMode`. The caller selects the mode before enrollment or unlock. |
| `IsolationPosture` | `StrictTopLevelSigner`, `CrossOriginIsolatedFrame`, `StaticPublicClient` or `Unavailable`. Report this field as `isolation_posture`. |
| `SigningProfile` | `P256TranscriptP1363`, `P256TranscriptStrictDer`, `Secp256k1TranscriptP1363`, `Secp256k1TranscriptStrictDer`, `Secp256k1Cip49Digest` or `Bip340Message32`. Closed enums bind curve, algorithm, input semantics and output format. |
| `ApprovedAttempt` | Opaque one-use authorization. Bind origin, window session, request ID, key ID, key epoch, profile, input digest and deadline. |
| `RegisteredKey` | Algorithm, public key, allowed profiles, key ID, epoch and custody mode. Private material remains behind the chosen custody mechanism. |
| `WrappingMethod` | `WebAuthnPrfV1`, `Argon2idV1` or `Pbkdf2Sha256V1`. Record its version and validated parameters in the envelope. |
| `WorkerSecret` | One fixed-budget linear-memory allocation set. It tracks scalar, nonce, random input, point working state and inversion scratch. |

The wasm boundary exposes typed operations equivalent to `begin(ApprovedAttempt)`, `sign_once(TranscriptInput | AuthorizedDigest32)`, `verify_candidate(RegisteredKey)` and `clear()`. The host adapter supplies one bounded entropy buffer at a time. It passes opaque handles to browser crypto calls. It cannot supply a raw nonce, forge an approval or extract a private scalar through the API. The public frame surface returns `Result[VerifiedSignature, SigningError]` with a posture and request identifier. Use stable errors for unsupported target, posture, credential, key mismatch, invalid request, replay, storage failure, entropy failure, malformed envelope, verification failure and worker failure.

## 2. Profiles and request framing

Transmit versioned, bounded records. Cap transcript payloads at 1 MiB and encrypted envelopes at 4 KiB in version 1. Use 128-bit random session and request identifiers, and reject reserved values or a repeated identifier. Domain-separate transcript profiles by algorithm, profile, relying origin and application purpose. Include canonical payload length and bytes. Bind authorization to a digest of the exact input and require the signer to construct the transcript from the approved fields. Reject overflow, trailing data, unknown fields and mismatched types before dispatch.

The P-256 transcript profiles pass the canonical transcript bytes to WebCrypto. WebCrypto hashes the message with SHA-256 internally. The signer runs post-sign verification using the corresponding SHA-256 digest. P-256 does not expose a prehashed signing operation. The `Secp256k1Cip49Digest` profile requires a distinct capability for one 32-byte prehash. This profile consumes that digest directly and emits the 64-byte big-endian low-S signature for the registered compressed public key. It does not hash the digest again.

ECDSA canonicalization accepts exactly two 32-byte components. Reject zero or out-of-range components. Reduce high S to `n - s` and verify the normalized result. If the profile selects strict DER, emit the minimal positive INTEGER encodings and an exact-length sequence. An independent strict decoder must reproduce the same normalized components.

The BIP-340 profile accepts exactly 32 message bytes, uses the specified tagged SHA-256 domains and applies the even-Y rules for the public and nonce points. Its 64-byte result is `x(R) || s`. Apply the BIP-340 range and equation checks. ECDSA low-S normalization applies only to ECDSA.

## 3. Key custody

### P-256

Generate the key pair inside a dedicated worker.

```js
crypto.subtle.generateKey(
  { name: "ECDSA", namedCurve: "P-256" },
  false,
  ["sign", "verify"],
)
```

Require a sign-only non-extractable private key of the selected curve. The private key is an opaque signing capability. A structured clone preserves its use privileges. Keep it inside the signer worker and the signer's IndexedDB. Private export and wrapping must fail. Non-extractability describes the API. It provides no evidence of hardware residency or user approval for a signing call.

For persistent enrollment, flush an inactive enrollment record. Store the handle and its canonical public key in one IndexedDB transaction. Open the identity in a fresh dedicated enrollment worker in the intended storage bucket. Validate the handle type, algorithm, curve, usages, extractability and saved key identity. Reserve the internal enrollment check under the same journal rules. Sign a fresh domain-separated challenge and verify it independently against the saved public key. The challenge signature cannot leave the signer. Activate the identity in the journal only after the reopen check and worker cleanup pass. If either store lacks the matching identity and epoch, refuse key use. Incomplete enrollments remain inactive. Flush journal revocation before deleting the private handle. A crash after revocation leaves an unusable orphan handle that recovery may delete. Neither sequence assumes an atomic commit between IndexedDB and OPFS.

The signing worker calls `crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, message)`. It passes the canonical message preimage. Reject a raw-digest request at this entry point. WebCrypto hashes the message and returns 64-byte P1363 `r || s`. The wasm codec validates component range and configured low-S policy, verifies against the saved public key and emits the selected encoding. No raw P-256 private key bytes cross into JavaScript or wasm. Loss of the private handle means loss of that identity. Passphrase recovery applies only to enrolled secp256k1 envelopes. [Web Cryptography API](https://www.w3.org/TR/webcrypto/) · [IndexedDB structured serialization](https://www.w3.org/TR/IndexedDB/)

### secp256k1 encrypted envelopes

Generate valid secret scalars with a local CSPRNG and bounded rejection sampling in the enrollment worker. Use distinct key enrollments for ECDSA and BIP-340. An envelope binds one algorithm. Persist only authenticated AES-256-GCM ciphertext and bounded metadata. Authenticate the canonical schema version, wrapping suite, vault ID, key ID, epoch, KDF parameters and public identity as additional data. Use a 128-bit authentication tag. Recompute the public key after unlock. Reject a header or key mismatch before signing.

Use a fresh random salt for each envelope generation and a fresh 96-bit IV. Derive a distinct wrapping key per generation and enforce one encryption with each derived encryption key and IV pair. Check for collisions with retained metadata during updates. Use no restored counter as the source of salt or IV uniqueness. Random uniqueness remains conditional on the CSPRNG and the approved key-derivation design. [Web Cryptography API](https://www.w3.org/TR/webcrypto/#aes-gcm)

Pin the relying-party ID to the signer hostname. Request the PRF extension during credential enrollment. Before admission, require a fresh real assertion from that credential in the intended context. Call `navigator.credentials.get` with `userVerification: "required"`, the bound credential and `extensions.prf.eval.first`. Pin the stable input to the credential, key slot and protocol version. Bind the challenge to this local request without changing the stable PRF input.

Verify assertion type, signature, challenge, exact signer origin, RP ID hash, credential ID, user presence and user verification. For a supported framed test, require the cross-origin client-data signal and the expected allowlisted `topOrigin`. Require exactly 32 bytes in `prf.results.first` for the selected input and confirm an authenticated envelope round trip in that vault bucket. Treat absent PRF output, cancellation and failed decryption as errors. A create-time flag is insufficient. A synchronized credential can supply the same PRF from multiple devices. Admit a device-bound policy only with separate evidence. [PRF extension](https://www.w3.org/TR/webauthn-3/#prf-extension) · [Assertion verification](https://www.w3.org/TR/webauthn-3/#sctn-verifying-assertion)

Run credential calls in a signer Window. A supported cross-origin `create()` ceremony requires explicit registration, effective creation permission and signer-frame transient activation. The browser consumes that activation. Reject conditional creation for that route. Separately check effective retrieval permission. Start `get()` from a real signer-owned gesture for browser interoperability. The standard gives the two calls different activation rules. If framed capability fails, use the top-level ceremony and renew approval. Qualify the credential, vault identity and storage bucket together. [Credential creation](https://www.w3.org/TR/webauthn-3/#sctn-createCredential) · [Permissions Policy](https://www.w3.org/TR/webauthn-3/#sctn-permissions-policy)

Derive a non-extractable AES-GCM key in the signer Window through HKDF-SHA-256 using the PRF result, fresh envelope salt and versioned context. Clear the owned PRF buffer in that Window. After approval and reservation, pass only the opaque AES key over a private same-origin channel to the worker. The worker's WebCrypto decrypt call creates one temporary plaintext `ArrayBuffer`. Copy it into the tracked mutable wasm range, clear the owned plaintext and verify the clear. The future alternative of an audited in-wasm unwrap is outside this release. There is no guarantee that scalar plaintext exists only in wasm. No raw secret crosses the dApp channel. [WebCrypto decrypt](https://www.w3.org/TR/webcrypto/#SubtleCrypto-method-decrypt)

A user may explicitly enroll a passphrase recovery wrap while the original identity is unlocked. Enable the managed input path only with separate approval for that exception. A password field can create a managed DOM string that cannot be wiped reliably. Do not put raw scalars or masks in managed strings, object fields or generic byte copies. Clear accessible passphrase-derived buffers where they are owned.

Pin an Argon2id profile to 64 MiB, three passes and four lanes, with a random 128-bit salt and 256-bit output. If the release enables PBKDF2, use a separately selected HMAC-SHA-256 profile with 600,000 iterations, a random 128-bit salt and 256-bit output. Qualify both configurations on supported devices before enabling them. Reject unsupported parameters before KDF execution. Derive or import a non-extractable AES-256-GCM key. Record and disclose the enrolled recovery routes. Failed or denied PRF never selects passphrase recovery automatically. Authenticated ciphertext permits offline passphrase guesses. [Argon2id recommended parameters](https://www.rfc-editor.org/rfc/rfc9106.html#section-4)

## 4. Entropy and blinded arithmetic

Acquire independent draws from `crypto.getRandomValues` for each attempt. Refuse a failed, missing, short or all-zero required entropy block. Use independent rejection sampling for bounded inputs. For a nonzero field mask accept only candidates strictly between zero and the modulus. For a private-key share accept a 256-bit candidate from 1 through the modulus and subtract one. This samples uniformly from zero through modulus minus one while respecting the all-zero entropy check. Avoid modulo reduction of unrestricted random draws. Bound resampling and fail closed on exhaustion. Allow a correctly sampled zero share. The accepted candidate 1 maps to share 0. No caller-selected nonce, fixed entropy fixture or deterministic fallback ships.

### Nonce profiles

Pin the secp256k1 ECDSA profile as `HedgedRfc6979Sha256V1`. Construct the initial seed as `int2octets(d) || bits2octets(H(m)) || a`, where `a` is exactly 32 new bytes. Use that seed after `V || 0x00` and after `V || 0x01` in the two initial HMAC updates. Retain the RFC candidate rejection rule. Test this named additional-data variant separately from deterministic Appendix A vectors. Distinguish an absent extra input from a 32-byte zero fixture in the test code. Neither fixture can enter the release signer. [RFC 6979 section 3.6](https://www.rfc-editor.org/rfc/rfc6979.html#section-3.6)

BIP-340 uses exactly 32 fresh `aux_rand` bytes in its tagged synthetic-nonce derivation. Follow the even-Y signing key rule. Reject a zero reduced nonce. Compute the point using the widened scalar described below. Compute parity from the canonical affine Y of that point. Select the original reduced nonce `k` or `n - k` according to that parity. Never use the widened scalar as the signature scalar. Apply no ECDSA low-S conversion to Schnorr. Bind each private key to one signing algorithm.

Fresh randomness can diversify signatures and traces after snapshot restoration. Replaying all entropy and inputs can reproduce a nonce. Hedging establishes neither snapshot freshness nor exactly-once signing.

### Widened generator multiplication

Let `G` be the generator, `n` its prime order and `p` the coordinate-field prime. Require `[n]G = O` and `1 <= k < n`. Draw independent `r1` with `1 <= r1 < 2^128`. The expanded scalar `K = k + r1*n` satisfies `n+1 <= K <= 2^128*n-1 < 2^384` and `K mod n = k`. Process exactly 384 bits on a fixed schedule, including leading zeros. No 256-bit entry point, truncate or modular reduction may precede multiplication. Then `[K]G = [k]G`. Use a widened kernel and prove each carry and range bound. A 32-bit limb product plus one output limb and one carry fits in 64 bits.

### Homogeneous RCB scaling

In the projective curve `Y²Z = X³ + 7Z³`, accept valid nonzero triples. Finite points have affine coordinates `X/Z` and `Y/Z`. Infinity is `(0:Y:0)` for nonzero `Y`. Rejection-sample a uniform `lambda` in `F_p*` and scale all three coordinates by it. Scale the base and working projective input as applicable. Apply an independent scale before affine conversion. The two ratios and the infinity class stay fixed. Use homogeneous RCB addition and doubling on scaled projective inputs. A mixed formula requires its affine operand to remain at `Z=1`. Such an operand cannot receive the same arbitrary scaling. Jacobian coordinates require different powers of the scale. Check projective minors and cover identity, doubling, inverse pairs and infinity. [Complete addition formulas](https://eprint.iacr.org/2015/1060)

### ECDSA inversion and private-key sharing

Draw an independent uniform nonzero `b` in `F_n`. Compute `u = b*k mod n` and `v = u^(-1) mod n` with the fixed Fermat schedule. Multiplication by nonzero `k` permutes nonzero field elements, so `u` is uniform under the sampling assumption. Separately draw uniform `d0` in `F_n` and set `d1 = d - d0 mod n`. Use a share type that admits zero. Compute the signature scalar as follows.

```text
s0 = v * (z + r*d0) mod n
s1 = (v*r) * d1 mod n
s  = b * (s0 + s1) mod n
```

This equals `k^(-1)*(z + r*d) mod n`. The production path does not materialize standalone `r*d` or `k^(-1)`. Prove the equality and check the emitted artifact for the claimed dataflow. These masks do not establish security against joint leakage, share formation leakage or a malicious runtime. Apply inversion blinding and private-key sharing to the ECDSA signature equation. BIP-340 has no nonce inverse.

Retire the attempt on a zero nonce, zero ECDSA component or invalid factor. Use a fresh approved attempt for retry. Verify the final encoding and signature equation against the registered public key and exact approved input. WebCrypto controls P-256 nonce generation and private arithmetic. These wasm countermeasures apply to secp256k1.

## 5. Signing origin and interprocess boundary

Use a dedicated signer origin and a same-origin dedicated worker. Use a different registrable domain from the dApp for the cross-site profile. Two subdomains can be cross-origin while sharing a schemeful site. Pin the scheme, hostname and port of every authorized origin.

The top-level signer owns approval, enrollment, unlock and signing. Show the operation and destination from the exact canonical transcript used by the worker. A delegated iframe accepts public requests only. An embedding page controls the frame's presentation, so a frame gesture cannot approve the signature. An explicitly supported frame ceremony can qualify credential access. Persistent enrollment and activation happen in the top-level signer and in its selected vault bucket.

| Response | Top-level signer | Embedded request frame |
| --- | --- | --- |
| COOP | `Cross-Origin-Opener-Policy: same-origin` | Opener policy applies at top-level navigation. A frame header does not isolate the frame from its parent. |
| COEP | `Cross-Origin-Embedder-Policy: require-corp` on the document and compatible policy on the worker response | Use compatible `require-corp` on the frame and worker. Test enforcing parents that use `require-corp` or supported `credentialless`. |
| CORP | `Cross-Origin-Resource-Policy: same-origin` on top-level and same-origin worker and private resource responses | Serve the cross-site frame HTML with `Cross-Origin-Resource-Policy: cross-origin`. Limit frame access with HTTP CSP. A `same-origin` frame response fails under an enforcing cross-origin parent. |
| CSP | `frame-ancestors 'none'` | Serve an exact `frame-ancestors` allowlist. The browser checks every ancestor. A CSP meta tag has no effect for this directive. |
| Agent cluster | Request `Origin-Agent-Cluster: ?1` and record the observed value. | Request the same policy on the signer frame and record the observed value. |

Use this baseline CSP on signing documents and corresponding worker fetch and compilation policies. Replace the last directive by the correct route policy.

```http
Content-Security-Policy: default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; worker-src 'self'; connect-src 'none'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'
```

Embed pinned Wasm bytes in the worker so `connect-src 'none'` can remain active. Check the effective worker policy where compilation occurs. Do not use the `credentialless` iframe attribute for a path that carries persistent vault state. That attribute selects an ephemeral context distinct from the COEP header.

Require exact Permissions Policy delegation for `cross-origin-isolated` where an isolated frame is claimed. Grant `publickey-credentials-get` and `publickey-credentials-create` separately to the signer origin on any supported embedded credential path. Test the effective policy on each ancestor and frame. Ancestor policy can deny delegated features.

On a user action, open or navigate to the top-level signer using a public request payload, for example a versioned file or URL fragment. Require a new signer-owned confirmation. Use an opener-independent public result handoff with the same request and transcript identity. No credential, private buffer or handle crosses that handoff. If a popup is blocked, offer direct navigation and require the same admission and confirmation. Reject unsolicited responses and stop on missing or mismatched vault state. Never provision a new key or change the selected wrapping method implicitly.

For the frame channel, pin the exact source `WindowProxy`, origin, session and request ID. Reject opaque origins, malformed schemas, replay and changed transcripts. Bind any message port during validated bootstrap and retire it on navigation, disconnect or session change. Use the exact recipient origin for `postMessage`. Only request data, public result data and authorization metadata cross the channel.

Report `isolation_posture` with the route, origin, served policy, secure-context checks, document and worker `crossOriginIsolated` results and document `originAgentCluster`. Report storage, persistence and unlock capability separately for the exact vault bucket. Claim a cross-origin-isolated route only after all applicable policy and observed probes pass. Header-only or partial results never assert an isolated worker. No property here proves dedicated renderer placement or exclusion of speculative leakage. [HTML navigation and embedder policy](https://html.spec.whatwg.org/multipage/browsing-the-web.html) · [CSP frame ancestors](https://www.w3.org/TR/CSP3/#directive-frame-ancestors)

Use a header-capable static host or a local server for signer routes. Inspect actual responses, redirect destinations and cache paths. A static host without custom headers can serve the public client or demo and report `StaticPublicClient`. Route real signing to a header-capable signer origin. Reject a request for isolated signing if the policy or probes fail. The hosting layer serves assets. All custody and signing operations stay local.

## 6. Worker lifetime and journal

### Vault transaction and recovery

Probe the exact signer origin and storage bucket before key use. Reopen the expected vault identity in that bucket. Do not move a handle or record between a frame and top-level storage partitions. Request `navigator.storage.persist()` in the signer Window and read `persisted()` in the actual bucket. Report granted persistence or best-effort storage separately. A grant affects eviction policy and cannot prevent user clearing, profile deletion, private-session teardown or partition changes. Where a browser applies an interaction-based eviction rule, qualify the exact browser policy. The documented seven-day example counts browser use without interaction and is not a universal expiry timer. [Storage Standard](https://storage.spec.whatwg.org/#persistence)

Acquire one exclusive `navigator.locks` lock per vault and bucket. Hold it through admission, validated reads and writes, every applicable `flush()` and file-handle close. Bound lock waits. A default exclusive `FileSystemSyncAccessHandle` in the dedicated worker provides a separate per-file lock. Refuse incompatible locks or unsupported APIs. A Web Lock is cooperative and scoped to one storage bucket. [Web Locks](https://www.w3.org/TR/web-locks/) · [File System Standard](https://fs.spec.whatwg.org/#dom-filesystemsyncaccesshandle-flush)

Provision two fixed OPFS write-ahead slots A and B. Each record includes its format, vault and key identity, epoch, bounded length, nonwrapping 64-bit generation, nonwrapping attempt counter, previous record identity, approved request and input digest, and state. Bind the encrypted envelope or opaque P-256 handle identity into each authenticated record. Authenticate the complete record with a separate non-extractable journal MAC key held in the signer bucket and available before signing-key unlock. Use a canonical encoding and authenticate the version and complete commit footer. CRC or SHA-256 unkeyed checks may detect accidental damage. They cannot establish record authenticity. Refuse a missing journal key or mismatched vault identity.

Keep the last complete slot intact. Write the next record to the inactive slot. Check exact byte counts, truncate to the exact record length and wait for `flush()` to complete. Accept both synchronous completion and validated Promise completion where the supported API requires it. Use no mutable active-slot pointer, rename or cross-file atomicity assumption. Close the handles before releasing the vault lock.

Before secret ingress or a signing call, validate the live key epoch and permission. Write and flush a `Reserved` state with the next counter. Retain request replay fences across committed slot advances. For replay tracking, each active session also has one monotonically increasing sequence and rejects reused request IDs. A reopened session starts with a new random session identifier and requires fresh user approval. Retain the unresolved reservation as consumed even if the worker never reached secret arithmetic.

Recover under the same exclusive lock. Validate both slots, compare generations and authenticated predecessor identity and enforce a trusted minimum if one is available. Resume from the newest complete authenticated record if the retained history is unambiguous. Reject divergent equal generations, missing vault state, counter wrap, regression and invalid authenticated history. An incomplete inactive slot permits recovery of the previous record only if the recovery rule establishes that no later consumed reservation can be hidden. Otherwise fence the affected request or vault. Never reuse an unresolved attempt. Provision a fresh vault only through an explicit enrollment.

A successful flush reports API completion. It does not establish portable power-loss durability or whole-store freshness. Two valid older slots and their keys may be restored together. A separate freshness authority would be necessary to detect that case. Keep signing entropy independent of the stored counter.

### Cleanup and release order

Use a fresh dedicated worker and one fixed-size unshared linear memory instance per attempt. Set the instance's initial and maximum sizes equal. Reject memory growth after ingress. Validate expected memory length and backing buffer identity at every bridge step. Keep keys, nonces, masks, hash state, stack, spill and allocator scratch in tracked mutable storage. The worker inventories each owned bridge buffer and clears it before acknowledging cleanup.

On a successful signature candidate, independently verify the final encoding against the saved public key and exact approved input. Copy only the public result into an independent buffer. Run the in-module wipe with `memory.fill` or an emitted clearing loop. Inspect the live declared ranges in worker glue before a host fallback can hide an omitted in-module wipe. A trap or recoverable error may still use the host cleanup path. It never permits signature release.

Stop Wasm re-entry. Reacquire the current memory view and clear its entire expected addressable range in trusted worker glue. Read every byte using a fixed-length OR reduction and require the result to be zero. Check each inventoried secret bridge buffer in the realm that owns it. A same-module checksum, sampled ranges and XOR do not satisfy this postcondition. No Wasm calls follow the full clear. [WebAssembly execution](https://www.w3.org/TR/wasm-core-2/) · [Worker termination](https://html.spec.whatwg.org/multipage/workers.html#dom-worker-terminate)

Create a cleanup receipt only after these checks. Bind it to the request, attempt counter or ephemeral instance identifier, worker, exact module and glue identities, memory length and inventory version. The receipt contains only the outcome and public identifiers. In persistent mode the glue writes and flushes the verified completion only after this receipt exists. Then it closes handles and releases the vault lock. The signer window validates the result and accepted receipt, calls `worker.terminate()` and only then publishes the signature. In ephemeral mode it skips only the persistent journal steps.

If the worker dies or times out before acknowledgment, withhold the signature and fence the attempt. A retained reservation is consumed. A crash after committing but before receipt can lose the response. The signer never replays a saved signature. Forced termination cannot produce or substitute for cleanup evidence. Observed zero bytes constrain only that memory instance and the owned buffers tested. Compiler temporaries, JIT registers and spills, runtime copies, swap and crash dumps lie outside the erasure claim.

An explicit `EphemeralSessionMode` uses a new in-memory identity and zero persistent handle, envelope or journal access. For v0.3.1 a secret-bearing ephemeral worker serves one signing attempt. A storage failure on the persistent path returns a typed error and leaves the mode unchanged. No crash recovery or cross-session monotonicity applies in ephemeral mode.

## 7. Evidence and fault controls

| Planned check | Primary evidence and scope |
| --- | --- |
| Package boundaries | Clean native and wasm builds. Expected failure for secret imports on `wasm-gc` and `js`. Confirm unchanged native custody receipts and managed verification-only exports. |
| Blinding laws | Lean kernel obligations for the group action, projective scaling and scalar inverse. Include positive witnesses and premise drops with changed outcomes. No placeholder axioms or guessed proof names. |
| Implementation arithmetic | Direct `moon prove` under both preludes for the widened scalar bounds, checked offsets, bounded draw loops and inversion or conversion interface. Bind implementation rows to exact source symbols. Capture artifact properties separately where the prover cannot model source operators. |
| Attempt and storage protocol | Quint with declared bounds and positive traces for reserve, flush, abort, recovery and release. Require each declared mutant to break its named invariant at a reachable state. |
| Artifact behavior | Inspect the pinned wasm for actual wipes, bounds and the branch/address model. Use an independently specified relational model for a deductive check. A C or LLVM-IR surrogate receipt covers only its declared translation and symbol. Unproved Wasm-to-IR correspondence remains open. |
| Browser conformance | Playwright Chromium windows and workers on a header-capable local server. Test an admitted real PRF device separately from simulated capability tests. Check keys across restart, fresh workers, locked and exhausted storage, opener-independent public handoff and direct-navigation fallback, zero exported private bytes and external request denial. |
| Cryptographic interoperability | Match pinned independent P-256 and secp256k1 ECDSA fixtures, strict DER and CIP-49 vectors, and BIP-340 auxiliary-input known answers. Include high-S, out-of-range and wrong-key negative cases. |

Required controls include secret symbol exposure on a managed target, missing or reused entropy, early modular reduction of the widened scalar, zero projective factor, missing inverse unblind and signature corruption before release. Also include wrong origin or window, replayed approval, epoch substitution, unauthorized prehash, corrupted AES-GCM tag, PRF mismatch, failed flush, torn record, duplicate counter, second worker request and skipped wipe. Give each control a named acceptance check, an expected failure and a clean counterpart. Do not count any control that fails setup.

Record the build tree, toolchain, browser version and policy, asset digests, source pins, input corpus, bounds and exact checked property. Empirical receipts and bounded models remain in the lanes that the checker assigns. L1 records run evidence or bounded models. L2 is a scoped deduction over the pinned implementation artifact. Current open rows and permanent boundaries are L0 in the checker. L3 can describe the audited algebraic theorems after proof. L3 cannot establish equivalence to the native arena or browser engine security.

Name the following as `NonUpgradableEvidence`: browser and operating-system integrity, signer-origin assets, WebCrypto correctness and handle protection, authenticator semantics and lifecycle, entropy quality, storage partition and flush semantics, profile rollback, process placement, microarchitectural leakage and limits of self-verification. Blinding mitigates classes of observable traces under release assumptions. It cannot defend against a malicious JIT that can read memory, modify execution or bypass cleanup. Never promote a browser timing measurement to a proof of constant time.
