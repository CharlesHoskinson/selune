# OpenSpec proposal for browser signing in Selûne v0.3.1

Add local, single-user key custody and signing. A signer-owned top-level page controls approval, enrollment and key use. A delegated cross-origin iframe carries public requests. The signer runs without an application signing or custody backend.

## Scope

- Add `libs/crypto_wasm_signer/` for linear-memory `wasm` and native unit tests. Put browser integration under `bindings/wasm-signer/`.
- Persist P-256 signing capabilities as non-extractable WebCrypto handles. Reopen and verify the saved public identity before activation. Flush revocation before deleting a handle.
- Store encrypted secp256k1 keys in OPFS. Admit WebAuthn PRF with a verified assertion. Admit a passphrase recovery wrap only by explicit enrollment.
- Use one fixed-memory worker for each secp256k1 signing attempt. Apply independent entropy, nonce and scalar blinding. Share the ECDSA private scalar for the signature equation.
- Reserve and flush before key use. Verify the final signature and observe full-memory cleanup before committing. Flush the completion, terminate the worker and then release the signature.
- Preserve the existing native `GuardedSecretVault` and managed verification-only surfaces. Exclude secret signing builds on `wasm-gc` and `js`.

## Threat model

| Boundary | Browser signer | Native `GuardedSecretVault` |
| --- | --- | --- |
| Key exposure | P-256 uses opaque capabilities. The secp256k1 worker checks owned plaintext buffers and the full addressable memory before release. | C11 arena controls include `mlock`, `MADV_DONTDUMP`, `MADV_DONTFORK` and `PROT_NONE` guard pages. |
| Caller isolation | Exact-origin transport and top-level confirmation bind the request. Report the observed document, worker and served policy. OS process placement remains a separate boundary. | The native process and kernel mediate guarded memory and process inheritance. |
| Timing and faults | Fresh entropy and blinding constrain selected computations. Verify the final encoding and signature. Browser engine and hardware guarantees require separate evidence. | `objdump` inspection and `dudect` receipts describe the pinned binary and observed hardware. |
| Durability | An exclusive vault lock and authenticated A/B journal retain local ordering. OPFS flush reports API completion. Whole-store freshness requires an independent authority. | The durable sink uses file and directory synchronization with its documented recovery checks. |
| Erasure | Cleanup receipts cover observed linear memory and owned buffers. Browser and OS copies remain outside the erasure claim. | Native cleanup and arena evidence retain their original target scope. |

## Deployment and release

Serve the signer from a header-capable static origin. Qualify top-level and embedded routes separately. Headerless static hosting can serve a public client or demo with its observed posture. Persistent and ephemeral modes require separate admission. The release excludes multi-user custody, synchronized key stores and remote signing.

The [capability specification](specs/wasm-signing/spec.md) defines acceptance. The [design](design.md) describes the browser boundaries and the [tasks](tasks.md) define verification order.
