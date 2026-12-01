# Dreamscape v0.3.0 multi-tenant certificate authority

On first activation, the spawning owner initializes a Dreamscape Master CA. The owner controls the signing key through a credential vault. Dreamscape admits later sessions with short-lived certificates that bind a session key to a tenant, namespace, resource limits and operations. Run independent tenants through a daemon with an isolated service identity. Use direct CLI mode for trusted local use.

PFM-COORD-B's six seats supply the coordinator, delegation and holder-transfer fixtures. Crypto's ten concurrent readers supply the publication and quota fixtures. The four co-resident workspaces supply the v0.2.0 migration fixture. [Live field observations](FIELD-OBSERVATIONS-20261129.md)

## 1. Bootstrap, ownership and trust boundary

1. Run `selune dreamscape init-ca` from a trusted owner context, or invoke the same initialization from the first authorized launch. Derive the owner principal from the configured OS identity or the authenticated fleet control plane. Record the immutable instance ID and initial ownership policy. Do not elect the first socket caller as owner.
2. Under an exclusive bootstrap guard, create a random 128-bit instance ID and request an Ed25519 key from the configured signer. Record a pending intent with an idempotent vault key label. Obtain the public key, create the self-signed Master certificate and verify its signature and profile. Record the SHA-256 of its exact DER and the policy digest in an owner-protected trust registry. Synchronize files and their parent directories before reporting success.
3. On repeat initialization, return the existing fingerprint. On interrupted initialization, resume the pending intent with the same key or require owner recovery. Fail closed if the established key or trust registry is missing. Treat a public certificate carried in a request, a writable environment variable and a workspace file as untrusted inputs.
4. On a laptop, let the spawning owner authorize bootstrap and tenant creation alone. For fleets, allow a Team CA to issue Tenant CAs within its delegated tenants and ceilings. Require M distinct approvals from a configured set of N administrator keys for each protected Team CA action. Bind approvals to the exact intent, deployment and expiry. A signer may enforce this rule in its custody service or use a compatible threshold signer. Validate the result as one CA signature.

The runtime retains the pinned Master public certificate and protected public policy, intermediate, revocation and issuance records. The runtime has no Master private key and no permission to invoke its signer. An offline Master signs CA certificates and trust changes. A distinct issuer service uses Tenant CA keys for routine session enrollment. A session leaf cannot mint a certificate. A coordinator can use a separate, vault-backed Tenant CA credential with constrained issuance authority.

### Coordinator issuance and per-seat admission

For PFM, provision a Coordinator CA at the Tenant CA tier. Give it critical `CA=TRUE,pathLen=0`, permitted URI host `pfm.<instance-hex>.dreamscape.invalid` and critical namespace `tenant:pfm/*`. The Master or Team CA authorizes this issuer once. The Tenant CA tier issues leaves directly. A Tenant CA with path length zero cannot create a subordinate Coordinator CA. A deployment can designate the existing Tenant CA signer or authorize a parallel CA at that tier.

The coordinator uses two credentials. Its session leaf authorizes workspace operations. Its signer handle authorizes issuance for approved profiles. Keep the Coordinator CA key in the vault and grant only the current authorized coordinator access to that signing handle. The issuer validates the live holder and launch before approving a seat issuance batch. Release each seat certificate only after its issuance record commits. Reject a signing result if the holder changes before that commit. Require a verified, active issuance record at admission.

A PFM reader profile grants only `context:recall`, `context:hydrate` and `kg:query`. Its default hydrate action opens or requests the current verified projection. Explicit hydrate publication requires a current holder write credential. The check distinguishes these two command modes. The coordinator's leaf holds its scoped checkpoint, fence, graph ingest and handoff rights. Each of M1 through M6 receives a fresh key, distinct session ID, serial and short-lived leaf. Before starting each seat's workload, run initial recall through its isolated signing context. Give each seat a separate lease and delivery receipt. Record exit status, receipt ID and packet digest for the batch. Bind the delivery digest to the seat and delivery ID. Identical payload bytes can still have the same content hash. Keep keys and lease handles outside the swarm status file. Apply the same flow to a ten-seat Crypto launch.

| Deployment | Trust boundary |
|---|---|
| Direct CLI | Pin the Master at an owner-protected location where available. Verify scope, signatures, freshness and destructive approvals. A same-UID process with access to state or session keys can bypass the CLI or impersonate a session. Direct mode provides no hostile-tenant isolation. |
| Isolated daemon | Use a dedicated service UID and an owner-managed Unix socket. Use `SO_PEERCRED` to resolve peers against enrolled principals. Run mutually untrusted tenants under separate UIDs or equivalent OS-enforced confinement. Keep service state and signer endpoints outside client access. Verify certificate possession in addition to the peer binding. |
| Fleet | Keep the same boundary per host. Bind certificates to the Dreamscape instance. Enroll new hosts through the owner control plane. Restrict host paths and authority stores to one daemon on one host. |

Threats in scope are a malicious or stale tab, compromised session, replay, concurrent mutation, malformed wire input, cross-tenant paths and queries, quota exhaustion, and crashes during authorization or publication. Root or kernel compromise, compromise of the configured signing quorum, and denial of service by the physical host are outside the trust boundary. The present `PrivilegeDispatcher` verifier reads the symmetric signing key, so same-UID key readers can sign owner approvals. The current CLI also persists mount identity, workspace registration and freshness state. Preserve those checks at the new entry point. [Current trust boundary](/home/hoskinson/moonbit-agentic-platform/libs/ramdisk/README.md:23) · [Owner key loader](/home/hoskinson/moonbit-agentic-platform/libs/ramdisk/cmd/main.mbt:1461) · [Privilege dispatcher](/home/hoskinson/moonbit-agentic-platform/libs/ramdisk/privilege.mbt:128) · [Linux peer credentials](https://man7.org/linux/man-pages/man7/unix.7.html)

### Vault contract

Write first-boot, signer adapter and onboarding code in native MoonBit. Use a signer adapter with `create_or_resume(label)`, `public_key(handle)` and `sign(handle, purpose, bytes)`. Limit signer inputs to validated issuance, revocation and trust records for that key role. Verify the returned signature locally. Store an opaque key handle and public metadata in the issuer configuration. Keep private material, vault grants and unlock operations outside the Dreamscape runtime and agent processes.

| Backend | Integration |
|---|---|
| Owner vault CLI or OS keyring | Use an isolated signer process. The owner provisions a dedicated signer-only vault profile. For the local vault CLI, use `vault run --profile NAME -- SIGNER`. A locked vault stops issuance. Existing sessions can continue only while public trust and revocation state remain valid. |
| YubiKey, FIDO2 and PKCS#11 | Use a PIV or PKCS#11 signer only after verifying raw Ed25519 support on the actual device and provider. Use FIDO2/WebAuthn as an owner approval or vault unlock factor. WebAuthn signs a structured assertion and cannot substitute for an X.509 TBS signature. |
| AWS or GCP KMS | Bind the adapter to an explicit key and version. Require PureEdDSA over the original bytes. AWS uses `ED25519_SHA_512` with `RAW`. GCP uses `EC_SIGN_ED25519` with raw data. Reject providers that only offer prehashed Ed25519 or exceed the signing input limit. |
| Root-owned file | Accept an owner-provisioned `0400` regular file in a protected directory as a local signer backend. Open it by descriptor without following links. Give read access only to the separate signer identity or its privileged custodian. |

A vault that stores secrets without providing compatible signing can custody or wrap an Ed25519 key for the isolated signer. A non-exportable key has provider-specific recovery. Test the recovery method at enrollment. Avoid secrets in arguments, environment passed to Dreamscape, managed context, SQLite receipts and logs. A vault escape or access grant to the runtime violates the isolation design. [Local vault workflow](/home/hoskinson/.agents/skills/vault/SKILL.md:13) · [YubiKey PIV](https://docs.yubico.com/software/yubikey/tools/ykman/PIV_Commands.html) · [WebAuthn](https://www.w3.org/TR/webauthn-2/) · [AWS Sign](https://docs.aws.amazon.com/kms/latest/APIReference/API_Sign.html) · [Cloud KMS algorithms](https://cloud.google.com/kms/docs/algorithms)

## 2. Certificate and request wire profiles

### X.509 profile

Use X.509 v3 DER as authority. Use RFC 7468 `CERTIFICATE` PEM for interchange. `cert inspect --json` emits a read-only view from validated DER. Use Ed25519 OID `1.3.101.112` for the subject key and both signature algorithm fields. Omit algorithm parameters. The SPKI key has 32 octets. The signature has 64 octets. Both BIT STRINGs have zero unused bits. Reject trailing bytes, multiple PEM blocks in a single-certificate position, duplicate extensions, unknown critical extensions and structures outside the profile. Deduplicate chains by exact DER. Verify a bounded, explicitly ordered chain to the pinned anchor. Disable ambient CA selection and certificate-controlled network fetches.

| Certificate | Critical Basic Constraints and Key Usage | Scope |
|---|---|---|
| Master | `CA=TRUE,pathLen=2`. `keyCertSign,cRLSign,digitalSignature`. | One instance. Issue Team or Tenant CAs. No session RPCs. |
| Team CA | `CA=TRUE,pathLen=1`. `keyCertSign,cRLSign,digitalSignature`. | Issue Tenant CAs for the enumerated tenants only. Apply the configured quorum to specified operations. |
| Tenant CA | `CA=TRUE,pathLen=0`. `keyCertSign,cRLSign,digitalSignature`. | Issue only the matching tenant's session and approval leaves. Apply critical Name Constraints for the exact tenant URI host. |
| Session leaf | `CA=FALSE`. `digitalSignature`. | A session-specific key, tenant and scope. Require the session extended key usage. |
| Approval leaf | `CA=FALSE`. `digitalSignature`. | Owner-controlled key. Require the approval extended key usage and `plan:approve`. No session RPCs. |

Use critical Basic Constraints, Key Usage and the capabilities extension on every certificate. Include noncritical SKI, AKI and SAN. Include critical Name Constraints on Team and Tenant CAs. Require one critical EKU on each leaf. Use an exact single-RDN subject DN `CN=dmt-<role>-<id-hex>` encoded as UTF8String. The issuer DN is the parent's exact subject DN. Use a random 128-bit CA or approval ID. A session uses the ID in its capabilities extension. Team CA Name Constraints list the exact allowed tenant URI hosts. Explicit role checks enforce either Master → Tenant → leaf or Master → Team → Tenant → leaf. Verify issuer and subject binding, SKI and AKI consistency, path length and the inner and outer signature algorithms. Use `SHA-256(SPKI DER)` for SKI and the issuing key's SKI for AKI. Use positive, nonzero, random 16-octet serial values with a unique issuance index per issuer key. Require X.509 UTC time encoding appropriate to the year. Define `not_before <= trusted UTC < not_after`. Limit initial lifetimes to ten years for Master, one year for Team, 90 days for Tenant and 15 minutes for leaves. A child interval lies within all parent intervals. Use trusted UTC with persistent high-water checks. Refuse admission on clock rollback or unavailable trusted time. Use monotonic deadlines within a boot. Cap DER certificates at 4608 bytes, TBS certificates at 4096 bytes and chains at four certificates. [X.509 and Name Constraints](https://www.rfc-editor.org/rfc/rfc5280.html#section-4.2.1.10) · [Ed25519 PKIX profile](https://www.rfc-editor.org/rfc/rfc8410.html) · [PEM encoding](https://www.rfc-editor.org/rfc/rfc7468.html#section-5)

### Scope and extensions

Use Dreamscape URI identifiers of the form `dreamscape://<tenant>.<instance-hex>.dreamscape.invalid/<role>/<id>`. Master and Team identities use `<instance-hex>.dreamscape.invalid` with the role component `master` or `team`. Other role components are `tenant`, `session` and `approval`. Encode IDs as 32 lowercase hex characters. Require one URI SAN, ASCII components and an exact spelling. Reject userinfo, ports, query, fragment, percent escapes and alternate slash conventions. Apply X.509 URI Name Constraints to the host. Apply the Dreamscape scope extension to the URI path and the resource namespace. The URI is an identifier and needs no DNS resolution.

Assign these v1 UUID-derived OIDs under the UUID OID arc. Freeze them in test vectors.

| Field | OID |
|---|---|
| Critical capabilities extension | `2.25.290601597065443059144398305514487621363` |
| Session extended key usage | `2.25.33864149296759060962847417945913343695` |
| Approval extended key usage | `2.25.234610354163111520848377863554533343250` |

The critical extension's `extnValue` contains the DER encoding of one inner OCTET STRING. That inner string contains the exact deterministic CBOR array. The terms below describe exact field order. An empty optional value is CBOR null. IDs, selectors and masks use the grammar below.

```text
capabilities = [1, role, instance_id, tenant, namespace, session_id, quotas, rules]
role         = 0 Master / 1 Team / 2 Tenant / 3 Session / 4 Approval
instance_id  = byte string of length 16
tenant       = tenant label or null on Master and Team
namespace    = "tenant:<tenant>/*" or "tenant:<tenant>/<workspace>", null on Master and Team
session_id   = byte string of length 16 for a Session, null otherwise
quotas       = [tmpfs_bytes, tmpfs_inodes, ssd_bytes, kg_nodes, rag_nodes, lease_ms]
rule         = [tenant, workspace, kind, resource_id, mask]
rules        = array of at most 24 rules, sorted by deterministic encoded bytes
kind         = 0 tenant / 1 workspace / 2 mount / 3 worktree / 4 published view / 5 host
```

Quotas are nonnegative 63-bit integers. Zero denies consumption of that dimension. Parse selectors to typed components. Tenant labels are lowercase DNS labels of at most 32 characters. Workspace and resource IDs are ASCII `[A-Za-z0-9_-][A-Za-z0-9_.-]{0,63}`. Use null for fields absent in a resource kind. Tenant uses neither workspace nor resource ID. Workspace uses a workspace ID. Mount and host use a registered resource ID. Worktree and published view use both workspace and resource IDs. Host rules are reserved to host policy. In rules only, null in a present position means any registered value in the approved namespace. Permit a null tenant wildcard only for the Master under host policy. Permit a workspace wildcard on a leaf only under its approved template. Match parent and child rules of the same kind. Requests use concrete IDs in all positions that their resource kind requires. Validate the role-specific namespace against all rules. Examples are `tenant:pfm/*`, `tenant:crypto/ws-selune-crypto` and `tenant:k15/*`. Match exact components. Compute the effective mask and quotas by intersection through the chain and live policy. Verify that each child rule and its mask fit a parent rule within the same resource scope. Reject a certificate that expands scope, validity or quotas even if the parent signature is correct.

| Bit | Capability | Bit | Capability |
|---:|---|---:|---|
| 0 | `context:recall` | 11 | `cert:issue` |
| 1 | `context:hydrate` | 12 | `session:spawn` |
| 2 | `context:fence` | 13 | `share:grant` |
| 3 | `context:pin` | 14 | `share:read` |
| 4 | `kg:ingest` | 15 | `plan:approve` |
| 5 | `kg:query` | 16 | `cert:revoke` |
| 6 | `kg:reset` | 17 | `worktree:manage` |
| 7 | `flush:write` | 18 | `worktree:commit` |
| 8 | `flush:delete` | 19 | `checkpoint:write` |
| 9 | `purge:caches` | 20 | `workspace:stage` |
| 10 | `mount:register` | 21 | `workspace:read` |
| 22 | `holder:transfer` | 23 | `context:handoff` |
| 24 | `tenant:bootstrap` | | |

Reject unknown bits and unrouted operations. `cert:issue` applies only to a CA with an authorized issuer role. `session:spawn` allows a request to the issuer for a narrower credential. It does not allow certificate signing. Require separate owner approval for Tier 0 pinning, graph reset, destructive flush, cache purge and mount registration. A bootstrap grant can bind that approval to one reviewed mount and provisioning plan. Preserve the plan-only host mount lifecycle. Keep remote Git push outside the v0.3.0 multi-tenant execution path. Keep trusted local Git hooks and remote push in owner workflows.

### Proof of possession, approval and share objects

Use deterministic CBOR per RFC 8949. Use definite lengths, shortest integer encodings and fixed-position arrays. Reject maps, tags, floats, indefinite lengths, trailing bytes and noncanonical encodings in signed objects. Re-encode and compare exact bytes before verification. The envelope is `[body_bytes, signature_bytes]`. Sign the UTF-8 domain, one zero octet and the exact canonical body. Domains are `dreamscape.request.v1`, `dreamscape.approval.v1`, `dreamscape.share.v1` `dreamscape.revocation.v1`, `dreamscape.enroll.v1`, `dreamscape.trust-transition.v1`, `dreamscape.holder-transfer.v1` and `dreamscape.holder-accept.v1`. Use fixed-length byte strings for hashes and random IDs. Cap each signed preimage at 4096 bytes. Cap lengths and nesting before allocation. The daemon hashes separately framed command arguments and input files. [Deterministic CBOR](https://www.rfc-editor.org/rfc/rfc8949.html#section-4.2.1)

```text
request  = [1, instance, cert_der_sha256, session_id, connection_challenge,
            request_id, operation, target, args_sha256, expires_utc_s,
            lease_id?, approval_sha256?, share_sha256?]
approval = [1, instance, approval_id, approval_cert_der_sha256, session_cert_der_sha256,
            operation, target, args_sha256, reviewed_plan_sha256,
            target_revision_sha256, expires_utc_s]
share    = [1, instance, grant_id, issuer_cert_der_sha256, origin_tenant,
            publication_id, publication_revision_sha256, grantee_tenant,
            grantee_spki_sha256, read_mask, expires_utc_s]
revoke   = [1, instance, issuer_cert_der_sha256, sequence, previous_sha256,
            issued_utc_s, next_update_utc_s, entries]
enroll   = [1, instance, ticket_id, enrollment_challenge, candidate_spki_der,
            requested_scope_sha256, expires_utc_s]
rotate   = [1, instance, old_anchor_sha256, new_anchor_sha256, next_trust_epoch,
            activate_utc_s, retire_utc_s, policy_sha256]
transfer = [1, instance, tenant, workspace, transfer_id,
            expected_epoch, next_epoch, expected_k15_head_sha256,
            outgoing_writer_cert_sha256, incoming_writer_cert_sha256,
            incoming_spki_sha256, authorizing_cert_sha256, expires_utc_s]
accept   = [1, instance, transfer_body_sha256, incoming_challenge]
operation = [capability_bit, canonical_command_verb]
target   = [tenant, workspace_or_null, kind, resource_id]
```

Here `?` marks slots that carry null when unused. Hashes and challenges are 32 bytes. Instance, session, request, approval, grant and transfer IDs are 16 bytes. A lease ID is 32 bytes. Ticket IDs are 32 bytes. The command verb is the exact registered verb, such as `worktree:remove` under `worktree:manage`. Reject verb and bit mismatches. Compute arguments and plan hashes over deterministic, per-verb arrays of normalized parameters and content hashes. Read masks permit only the projection reads defined for a share. Clock fields are UTC seconds. A revoke entry is `[kind, id, reason]`, sorted and unique, with kinds 0 certificate, 1 session, 2 grant and 3 tenant CA version. Kind 0 uses `[issuer_ski, serial]` as its ID. Kinds 1 and 2 use the 16-byte ID. Kind 3 uses the CA certificate's DER SHA-256. Use a bounded numeric reason code. Bind the record to the authority permitted to revoke each target. Exact versioned command schemas use typed canonical arguments. Seal or copy bounded file input once before hashing and use those same bytes during the effect.

Issue a random, single-use connection challenge with a maximum 60-second lifetime, also bounded by monotonic time. Bind it server-side to the authenticated peer principal, instance, boot ID, connection and negotiated profile. In direct mode bind it to the protected local authority and caller principal. Reject any request whose signature, certificate, verb, arguments, target or challenge fails. Use a durable replay receipt for a mutation. Treat a retry with the same request ID and intent as a receipt lookup. Bind intent to principal, certificate, operation, target and immutable input digests. Retries use a fresh challenge. Reject changed intent for that ID. A destructive approval has a maximum five-minute lifetime. Bind it to the requesting leaf and a reviewed target revision. Consume it once under the publication guard. Revalidate the target state before publication.

On swarm launch, generate an ephemeral key in each cell's agent process or scoped credential helper. Use a single-use opaque enrollment ticket from the launcher. Bind the ticket server-side to the launch, peer, allowed template and expiry. Verify the candidate key's signature on the canonical enrollment record. Check the issuer challenge and requested scope digest against the ticket. Resolve the owner-approved template and launch identity in the issuer. Derive the narrower rules and quotas there. Bind the resulting certificate to the launch and peer in the issuance registry. Attach the public chain and the signing handle to the session automatically. Renew before expiry using that same issuance policy and a fresh key. A renewal cannot clear a closed or revoked session. A new launch requires a new session ID. Normal CLI use needs no owner token or hand-built JSON.

### Daemon wire negotiation

Keep the local Unix-socket protocol independent of MCP. Start with a bounded handshake that selects one mutually supported version before accepting any command. Frame messages as a 32-bit big-endian length followed by one bounded canonical CBOR message. Negotiate a configured frame maximum with a hard ceiling. Stream large files through the existing bounded input path. Define separate closed schemas for hello, selected version, request, result and error. Bind replies to the request ID. Reject unknown fields, message types and unnegotiated extensions.

An optional MCP adapter negotiates the exact client-supported protocol at initialization. Encode only the selected version's request and response fields. Return a version error or require the client to disconnect when no profile is shared. Test supported external MCP client profiles and the rejected draft `2026-07-28` response shape. Keep the native CLI usable without MCP.

## 3. Tenant storage, quota and sharing

Keep authoritative files on local SSD. Use `state_dir/tenants/<tenant>/workspaces/<ws>/` for workspace databases, generations and registered worktrees. Store the tenant's SQLite WAL metadata and lease broker under `state_dir/tenants/<tenant>/`. Keep per-tenant audit logs and a service-owned control WAL for admission, registered mount identities, revocations, replay receipts and publication intents. Pin the trust anchor and policy outside tenant-controlled directories. Use `synchronous=FULL` for acknowledged authority commits.

Hydrate a tenant's projections under `<mount>/tenants/<tenant>/context/<ws>/`. Give each hostile tenant a separate registered tmpfs at `<mount>/tenants/<tenant>` with explicit byte and inode limits. Verify the registered mount ID, device ID, tmpfs magic and `noswap`. Resolve workspace paths by descriptor beneath the registered root. Forbid symlinks, magic links and nested mounts. Recheck bound objects before publication or deletion. Hold SSD and scratch directory descriptors across the operation. Prepare Tier 0-bearing staging on private SSD. Publish only projections with Tier 0 removed. Preserve digest and generation parity checks. Avoid daemon execution of tenant-controlled Git hooks and configuration. [Current mount record](/home/hoskinson/moonbit-agentic-platform/libs/ramdisk/cmd/main.mbt:688) · [Current projection checks](/home/hoskinson/moonbit-agentic-platform/libs/ramdisk/README.md:15) · [Linux descriptor confinement](https://man7.org/linux/man-pages/man2/openat2.2.html)

Account tenant and session use in bytes, inodes, graph nodes, retrieval records and lease time. Charge growth against both limits before allocation. Account SQLite WAL, index and staging growth. Reserve capacity for admitted in-flight operations. Reconcile real usage at restart. Bound total tenant tmpfs allocations against the host memory reserve and storage budget. Apply the 80% block and inode cutover per registered tenant mount. Fall back to that tenant's SSD when either threshold is reached. One tenant filling its own mount cannot change another tenant's occupancy. System-wide memory pressure can still require fallback. Use an enforced filesystem quota or a service-only writer and bounded allocation reservations for hard SSD limits.

Allow an explicit cross-tenant read grant from the source Tenant CA or Master CA. Bind the grant to one published projection revision, the recipient tenant and recipient public key. Require `share:read` on a published-view handle in the recipient's namespace. Resolve the source object through the verified grant. Verify grant expiry and revocation independently. Never share live authority databases or Tier 0, including Tier 0-derived text or metadata that discloses private authority. Copy or query a filtered, immutable published projection through the daemon. Authorize each page. The source tenant can revoke the grant. Revocation stops future reads and cannot retract data already delivered.

### One-command workspace bootstrap

Authorize `tenant bootstrap` from a scoped provisioning certificate. If no Master exists, allow the trusted owner activation path to perform `init-ca` as part of that invocation. A normal swarm launch uses an existing anchor. Resolve the holder ID to an enrolled principal and public key. For a new tenant, prepare its tenant-tier CA, broker, audit log and reserved quota. Reuse existing tenant policy for an additional workspace.

Resolve an owner-approved tenant mount or an available isolated tmpfs slot from the host's provisioned pool. Verify its identity, limits and `noswap`. Include its registration in bootstrap. An owner-operated host provisioner can create slots before tenant admission. The Dreamscape CLI continues to plan host mount operations. If no valid slot exists, fail without publishing the workspace. An explicit `--ssd-only` bootstrap can provision a workspace with deferred hydration.

Prepare the authority WAL database, an empty KG with valid ontology and metadata, a K15 genesis, and any optional staged copy under private paths. If `--origin` is present, validate its scope and prepare `staged/<ws>.reg` for checkpoint at publication. If it is absent, report `stage=disabled`. Checkpoint then returns `STAGE_NOT_CONFIGURED` and identifies the required origin. An empty KG query returns an empty result. A handoff query returns the genesis holder at epoch zero without requiring an ingest or a fabricated workload event.

Create a typed K15 workspace genesis entry that binds instance, tenant, workspace, initial holder key and epoch zero. Use the replay start sentinel only for the first parent field. Compute the genesis entry's canonical SHA-256 and put its 64-hex value in `durable_anchor_head_hash`. Bind the genesis to the authorized bootstrap request and a committed receipt. Materialize the verified log as `k15_events.json` from the committed generation. Preserve a verification path for legacy journals during authorized migration. [Existing K15 head handling](/home/hoskinson/moonbit-agentic-platform/libs/ramdisk/cmd/main.mbt:9610)

Use one durable workspace registry publication decision for the prepared bundle. Sync SSD files, directory links and staged registration before committing its visible pointer. Hold the provisioning guard through publication. Prepared vault handles, directories and reservations remain unusable before that decision. A crash or failure leaves no partially visible workspace. Retry under the original intent ID. Reconcile unused preparations through the intent record. Reject a duplicate invocation that changes immutable workspace inputs. Return the mount identity, holder epoch, authority generation, stage status and receipt ID.

### Combined KG ingest and hydration

`kg ingest --hydrate` validates input once and prepares one new KG generation on SSD. Build and verify its tenant-scoped `0400` read-only projection before publishing. Charge SSD staging and both old and new tmpfs generations to quota. Recheck mount identity, graph digest, authority generation and authorization under the workspace writer guard. Commit one authoritative generation pointer that binds both artifacts. Never publish an SSD generation early and then report hydration success separately. If preparation, quota or prepublication verification fails, retain the prior visible generation. If tmpfs disappears after commit, read the same committed generation from SSD.

Each reader verifies its own leaf and pins a single committed generation and read-only SQLite snapshot. Readers take no application writer lock. A reader already pinned at publication can finish on its previous complete generation. A reader admitted after command success sees the new generation or its identical SSD copy. Keep retired projections until readers release their handles or their bounded read lifetime ends. Close each read transaction before releasing its pin. Serialize the publication of graph ingest, checkpoint and hydration under the workspace writer guard. Keep tenant I/O and accounting independent. Exercise ten concurrent Crypto readers while PFM produces five checkpoints in four minutes. Check byte and inode limits, 80% cutover and SSD fallback for each tenant.

## 4. Revocation, fencing and recovery

Use a monotonic local revocation journal as the v0.3.0 CRL. Import signed, bounded, hash-linked revocation batches per issuer. Accept the next contiguous sequence for the recognized issuer or an exact duplicate receipt. A gap, stale dependency or invalid previous digest stops use of that imported trust view. Retain effective denials independently of future batches until no affected credential can remain valid. Maintain the local control epoch in the SSD WAL. Keep protected high-water values outside any restorable tenant snapshot. A full-host rollback requires an independent witness, such as a protected controller or TPM-backed record. A second file in the restored snapshot cannot detect that rollback. Converge offline fleet mirrors only under a signed revocation freshness policy. A daemon without a sufficiently fresh view denies affected requests. Enforce both the signed next-update time and the configured maximum sync age. Expiring a view never removes known denials.

A locally authorized revoker can commit a deny immediately with its signed management request. This path works when the Master signer is offline. Schedule publication of the signed issuer batch for other verifiers. Acknowledgment means the local denial is durable and enforced. It makes no claim about other hosts that have yet to receive it. Revoke a leaf by issuer and serial or all leaves for a session. Revoke a tenant CA version by identity and invalidate every dependent chain. Revoke the entire launch lineage when the owner selects cascade. Revoke child grants when their issuer or source publication retires.

An authenticated session is eligible to request a recall delivery. A successful recall still issues a freshness lease through the tenant broker. Store opaque lease IDs and the authoritative lease record server-side. Bind the record to tenant, workspace, launch, session, certificate, boot ID, policy, authority revision, packet digest and lifecycle and revocation epochs. Preserve the present turn, token and time ceilings, including measured high-water checks. Use the lesser of certificate lifetime, quota and policy lease window. A replacement certificate requires a fresh recall for lease-gated effects.

- `pre_compact` advances the fence and invalidates current leases and incomplete deliveries.
- `post_compact` requires the matching outstanding compaction event. It records the verified checkpoint and opens a new recall epoch. It never revives a lease.
- `disconnect` fences the connection and cancels pending deliveries. Reconnect requires authenticated attachment and fresh recall.
- `close` marks the session closed and disables renewal. A later authorized launch uses a new identity.
- Issuer, session or leaf revocation invalidates related leases without waiting for certificate expiry. A lease check sees current authority and revocation state.

Return exit **3** for missing, untrusted, expired or revoked credentials at admission and for denied scope or owner approval. Return exit **5** for a missing, expired, revoked, fenced, superseded or stale lease on an otherwise authorized request. If both checks fail, report admission failure with exit 3. Return exit **4** for quota or admission limits. Return exit **1** for unavailable verification state or unconfirmed durability. Use fixed structured error codes. Redact certificate bodies, secrets, raw context and private resource names that the requesting principal cannot read. [Current lease payload](/home/hoskinson/moonbit-agentic-platform/libs/ramdisk/lease_broker.mbt:278) · [Current CLI exit codes](/home/hoskinson/moonbit-agentic-platform/libs/ramdisk/README.md:66)

### Certified cross-model holder transfer

Bind each exclusive writer leaf to one workspace, the verified holder key and the active `holder_epoch`. The outgoing holder can authorize a transfer only while it has `holder:transfer` on that workspace. An authorized Tenant or Master CA signer can sign the transfer record directly under its ownership policy. The incoming coordinator signs the acceptance record with the incoming writer key. The incoming coordinator presents its designated writer leaf and proves possession of its key in the transfer ceremony. The issuer can prepare that leaf in advance. It cannot act as holder before activation.

Use the signed transfer record to bind the current durable K15 head, expected epoch, outgoing writer leaf and incoming public key. Verify `next_epoch = expected_epoch + 1` without wrap. Append a typed `HandoffEpochTransferEvent`. In one service control WAL transaction, publish the workspace-scoped K15 event and head, active holder, epoch, outgoing write certificate revocation and lease fence. If an exported `k15_events.json` view needs regeneration, recover it from that committed event log. Ensure every K15 and writer admission resolves the authoritative transaction state. It never uses an earlier JSON export as authority. Revoke any old-holder signing delegation for this workspace in the same transaction. Seats keep independent read leaves until their expiry or revocation.

A signed transfer is single-use. Reject stale epoch, stale head or mismatched incoming key. An outgoing operation staged before handoff must pass the current holder check again before publication. The incoming coordinator obtains a fresh recall lease. Replay the PFM Coordinator-A-to-Coordinator-B transfer from 0 to 1. Check the stored head, accepted new writer, denied old writer and idempotent restart. This flow replaces manual re-signing of `store_mac_hex`. Historical events validate against their recorded admission policy and receipt. Current expiry or revocation cannot erase a committed transfer. [Current K15 transfer event](/home/hoskinson/moonbit-agentic-platform/libs/ramdisk/k15_facts_handoff.mbt:4179)

### Publication and crash boundary

Stage long-running work without granting publication. Under the same service-side guard used by revocation, re-read current authority, policy, mount binding, revocation, quota, lease and plan revision. Persist the request and approval consumption and a publication intent before irreversible effects. Publish the effect and store its receipt. On a restart, reconcile a pending intent against the committed generation, transaction receipt or effect identity. Refuse automatic replay when the durable effect is uncertain. Apply denial before the next publication guard acquires the affected scope. A revoke does not undo an effect that already crossed the publication boundary. Never claim atomic commit across separate SQLite WAL databases. [SQLite WAL atomicity boundary](https://sqlite.org/wal.html)

Audit bootstrap, issuance, renewal, delegation, revocation, credential and lease denials, quota changes, plan approvals and publications. Record decision code, principal and scope identifiers, certificate fingerprint, policy digest, epoch, plan or effect hash and receipt ID. Use per-tenant append-only sequence and hash chaining. Anchor audit heads in an independent protected sink when tamper evidence across disk restore is required.

### Rotation and disaster recovery

Rotate Tenant CAs within the existing authority ceilings. Enroll the replacement and stop issuance under the retired key. Revoke that CA version at cutover or immediately after compromise. For planned Master rotation, pin a signed transition that binds the old and new DER fingerprints, instance, activation time, next trust epoch and retirement time. Sign the canonical transition with both keys and require the configured owner policy before activation. A temporary cross-certificate can distribute the transition. Accept only explicitly pinned anchors during overlap. Remove the old anchor at the durable retirement boundary.

For a lost or compromised Master, use an independent, pre-enrolled owner recovery authority or an offline owner re-pin ceremony. A compromised key cannot approve its own replacement. Restore encrypted vault backup where export is supported. For non-exportable custody, use the provider recovery arrangement or the independent recovery ceremony. Restore signed policy, revocation and audit data from consistent SSD backups. Compare the restored epoch with the independent high-water record. If that comparison is unavailable or rolls back, fail closed and re-enroll under a newer trust epoch. Invalidate live sessions and freshness leases after disaster recovery.

### CLI workflows

Commands below use the native executable through `selune dreamscape`. The launcher passes the signing handle through its protected session channel. `--cert` identifies a public certificate or chain. It carries no key. Supply a registered key handle or the active session context for proof of possession.

| Task | CLI |
|---|---|
| Initialize the owner anchor | `init-ca --vault-profile PROFILE` |
| Provision one tenant and workspace | `tenant bootstrap --tenant T --workspace W --holder ID --cert CERT [--origin DIR] [--mount PATH]` |
| Issue seat credentials through the active Coordinator CA | `cert issue-seat --tenant T --workspace W --seat ID --profile reader --enrollment-fd FD` |
| Obtain the seat's initial freshness lease and packet receipt before launch | `context recall --tenant T --workspace W --issue-lease --json` |
| Transfer from PFM Coordinator A to PFM Coordinator B | `cert transfer-holder --tenant T --workspace W --incoming-cert CERT --expected-epoch 0` |
| Ingest and publish Crypto's new projection | `kg ingest --tenant T --workspace W --input FILE --hydrate --json` |
| Query as an independent Crypto reader | `kg query --tenant T --workspace W --kind entities --class CLASS --json` |
| Checkpoint a bootstrapped staged origin | `checkpoint --tenant T --workspace W --json` |
| Import flat v0.2.0 state | `tenant migrate-v02 --tenant default --source DIR --cert CERT` |

The transfer command creates the typed intent from the live K15 head and collects outgoing or CA authorization and incoming proof through the signer. The CA override uses the same command with an authorized signer profile. The boot and issue commands consume scope from trusted policy. They do not ask agents to construct or sign JSON by hand.

## 5. EARS requirements and acceptance

| ID | Requirement | Acceptance |
|---|---|---|
| DMT-001 | When an authorized owner first activates an instance, Dreamscape shall pin one self-signed Master certificate and its ownership policy. | Race two initializations. Crash after key creation and before anchor publication. Recover one fingerprint without granting an unregistered peer ownership. |
| DMT-002 | While Dreamscape verifies requests, it shall have no access to the Master signing key or signer authorization. | Run the runtime under its service identity. Verify with the anchor while the vault is locked. Demonstrate that an agent or runtime identity cannot request a Master signature. |
| DMT-003 | When a protected Team CA action requests approval, the signer shall require the configured number of distinct approvals. | Test single-owner mode at one and a fleet threshold at M. Reject duplicate, expired and wrong-intent approvals. |
| DMT-004 | When Dreamscape accepts a certificate chain, it shall validate the pinned anchor, DER profile and allowed role order. | Accept both permitted chain shapes. Reject noncanonical DER, wrong issuer, duplicate critical extensions, wrong EKU and excess CA depth. |
| DMT-005 | When an issuer certifies a child, it shall restrict the child's namespaces, operations, validity and quotas to the issuer's effective authority. | Reject a correctly signed child with a broader tenant prefix, rule, action, quota or time window. |
| DMT-006 | When a launcher starts a session, the issuer shall bind enrollment to a one-use launch intent and a proven session public key. | Enroll two new sessions independently without owner tokens. Reject reused tickets, different public keys and a revoked parent launch. |
| DMT-007 | When a request reaches the service, it shall validate proof of possession against its peer, challenge, concrete target and canonical arguments. | Change one signed field at a time. Reject a request from the wrong peer or launch. Reject a request on a different connection. |
| DMT-008 | When a mutation retries after interruption, Dreamscape shall resolve the request against its durable receipt or publication intent. | Restart at each write boundary. Repeat the same request and prove at most one effect. Return uncertainty when evidence cannot establish the outcome. |
| DMT-009 | When an operation requires owner approval, Dreamscape shall consume one valid approval of the live reviewed plan before publication. | Reject a changed plan, target revision or requesting leaf. Race two requests against one approval. |
| DMT-010 | While tenants use the shared daemon, Dreamscape shall confine effects to the authorized tenant's registered roots and mount. | Use distinct OS principals. Verify cross-tenant requests and symlink or mount changes leave both tenants unchanged. |
| DMT-011 | When an operation allocates resources, Dreamscape shall enforce both tenant and session limits before allocation. | Race independent requests at capacity. Fill one tenant's tmpfs and verify the other retains its own workspace admission. Check block and inode cutover independently. |
| DMT-012 | When a projection hydrates, Dreamscape shall publish only the authorized tenant's verified non-Tier 0 projection. | Verify disappearance or replacement of the registered mount forces that tenant's SSD fallback. Verify no Tier 0 row or receipt is published. |
| DMT-013 | When a grantee reads another tenant's knowledge, Dreamscape shall require a current read grant for that recipient and publication revision. | Test another key, another revision, revoked grants, Tier 0 exclusion and all mutation attempts. |
| DMT-014 | When a revocation is durably recorded, Dreamscape shall deny affected sessions and issuer chains at the next publication boundary. | Interleave revocation and flush on both sides of the guard. Restart and reject revoked credentials without relying on expiry. |
| DMT-015 | When a verifier updates its revocation view, it shall enforce issuer sequence and the protected high-water record. | Reject old or reordered batches, omissions that would restore a denial, and a restored lower control epoch. |
| DMT-016 | When Dreamscape issues a freshness lease, it shall bind the lease to an authorized recall delivery and the active session certificate. | Reject a lease presented by another tenant, workspace or leaf. Check time, turn and token boundaries. |
| DMT-017 | When a lifecycle event fences a session, Dreamscape shall invalidate affected leases and pending deliveries. | Exercise all four events. Retry after restart. Confirm post-compaction recall creates a new lease. |
| DMT-018 | When authorization or freshness fails, Dreamscape shall return the corresponding structured denial before effects. | Check exit 3 and exit 5 separately and together. Verify quota exit 4 and unavailable authority exit 1. Inspect durable state for zero effects. |
| DMT-019 | When an owner rotates or recovers a trust anchor, Dreamscape shall enforce the authorized transition and increasing trust epoch. | Test overlap, retirement, backup restore and lost-key recovery. Reject a request chain carrying its own unpinned root. |
| DMT-020 | When an authority decision or publication completes, Dreamscape shall emit a scoped audit receipt without secret or context material. | Reconcile receipt digests and ordering after restart. Confirm an unrelated tenant cannot inspect the receipt. |
| DMT-021 | When an owner migrates v0.2.0 authority, Dreamscape shall activate the verified tenant state through one format cutover. | Interrupt import and activation. Verify workspace and authority digest parity. Reject legacy HMAC approvals and leases after cutover. |
| DMT-022 | While direct CLI mode serves trusted local use, Dreamscape shall state its same-UID boundary and refuse the hostile-tenant deployment profile. | Check CLI status and deployment validation. Verify the isolated daemon profile requires service and tenant identity separation. |
| DMT-023 | When a coordinator launches a seat, its Tenant-tier Coordinator CA shall issue one short-lived leaf limited to the approved seat profile. | Launch PFM Coordinator-B seats M1–M6 under a pathLen=0 issuer with the PFM Name Constraints. Verify six distinct keys, certificates, leases and delivery digests. Capture each exit status and packet digest before the seat starts. Require zero Master sign calls during the batch. Deny seat checkpoint, fence, ingest, handoff, transfer and issuance. |
| DMT-024 | When a certified holder transfer commits, Dreamscape shall replace the holder and revoke the outgoing writer at the next holder epoch. | Transfer PFM from Coordinator A to Coordinator B at epoch 0 → 1 using the old holder. Repeat the fixture with an authorized CA. Reject stale head, wrong incoming key and a second commit. Fence pending old writes and deny old issuance. Admit the incoming writer after fresh recall. |
| DMT-025 | When a provisioning principal runs `tenant bootstrap`, Dreamscape shall publish the prepared tenant and workspace as one visible generation. | Start with no workspace or mount registration. Use a provisioned tenant tmpfs. Inject failure at each preparation and publication boundary. Verify no partial visibility and idempotent retry. Test optional staging by immediately checkpointing a supplied origin. Check repeat provisioning with a changed origin is refused. |
| DMT-026 | When a workspace is first published, Dreamscape shall expose valid empty KG state and an anchored K15 genesis. | Query the fresh KG and receive an empty result. Run handoff and receive the initial holder at epoch zero and a valid 64-hex anchor. With no origin, verify checkpoint reports `STAGE_NOT_CONFIGURED`. |
| DMT-027 | When `kg ingest --hydrate` succeeds, Dreamscape shall expose the new durable KG and its verified projection at one publication boundary. | Ingest the Crypto 93 KB fixture. Verify the `0400` projection and digest parity. Inject a prepublication projection failure and verify the old generation is still visible. Remove tmpfs after commit and verify same-generation SSD fallback. |
| DMT-028 | While tenant readers query a KG, Dreamscape shall let each reader pin one committed revision without holding the application writer lock. | Run ten separate Crypto leaf sessions during ingest and PFM checkpoint churn. Assert each query observes one complete graph. Enforce per-tenant bytes and inodes, counting pinned generations. At one tenant's 80% cutover, verify the other tenant's quota and projection are unaffected. |
| DMT-029 | When the owner migrates flat v0.2.0 state, Dreamscape shall place each existing workspace under `tenant:default` and preserve its registered workspace ID. | Import `pfm`, `ws-selune-crypto`, `ws-jenevelle-v2` and `ws-selunecraft-jenevelle`. Compare authority, KG and K15 state. Rebuild projections and bind a new broker. Bootstrap two named tenants without rebinding default workspaces. |
| DMT-030 | When an owner initializes a CA or an agent enrolls, Dreamscape shall complete the CLI flow through native MoonBit and the selected vault signer. | Execute init, bootstrap, seat issuance, transfer and renewal on a host without Python. Confirm there is no owner-ack JSON, external signing script or private key in service state. Test a locked vault and representative provider adapters. |
| DMT-031 | When a client connects, Dreamscape shall negotiate a supported wire version before decoding commands for that client. | Exercise the native socket and any enabled MCP adapter with valid and unsupported versions. Check oversized frames and profile-bound challenge replay. Reject unknown fields and message tags. Verify external MCP clients receive only the negotiated response schema. |

## 6. Primitives, proof obligations and delivery

Use native MoonBit for the CA, CLI, strict bounded DER profile, canonical wire, policy, admission, quotas, audit and migration. Use the existing OS and SQLite bindings for host operations and custody transports. Perform private signing through the selected vault provider. Verify the original TBS bytes with a reviewed native MoonBit PureEdDSA implementation. Do not ship a provisional verifier. The release requires an audited dependency or port with standard vectors, strict signature checks and independent validation. Use OpenSSL for independent X.509 and Ed25519 interoperability tests. Libsodium can cross-check detached Ed25519 signatures. Neither is a CLI subprocess dependency. Check minimal DER lengths and integers, canonical ordering, complete consumption and profile constraints. Reject unknown critical extensions. Test key and signature validation, malformed DER, clock limits and provider compatibility. [Ed25519 PKIX profile](https://www.rfc-editor.org/rfc/rfc8410.html) · [OpenSSL interoperability reference](https://docs.openssl.org/3.5/man7/EVP_SIGNATURE-ED25519/)

| Proposed `moon prove` kernel | Required claim | EARS |
|---|---|---|
| `capability_attenuates` | A child mask, typed selector and limits within its parent cannot authorize an operation outside the parent. Check mask widths and namespace length. | 004–005, 013, 023 |
| `quota_reserve` | Successful reservation preserves both ceilings and safe integer bounds. Rejection preserves counters. | 011, 028 |
| `epoch_advance` and `current_at_publish` | Revisions only advance or fail at the bound. Publication requires equality with the checked live revision and fences. | 008–009, 014–015, 017, 024, 027 |
| `lease_admit` | Accepted expiry, turn, token and ID checks satisfy all ceilings. Boundary rejection performs no state transition. | 016–018 |
| `consume_once` | A used approval or request ID cannot advance a second publication in the abstract receipt state. | 007–009, 024 |
| `publish_generation` | Approved generation and readiness checks authorize one pointer change. Failed preparation preserves the active generation. | 025–027 |
| `validate_frame_length` | Accept only a bounded nonzero frame length for the negotiated version before dispatch. | 031 |

Run `moon prove` under both default and machine-int preludes. Bind each receipt to the exact source and generated obligations. Prove selector normalization and attenuation against the implementation types. Make the signature result an explicit verified-input premise. Use a Quint transition model for issue, admit, holder transfer, revoke, consume, bootstrap, graph publication, crash and restart. Model pinned readers and a coordinator writer. Check that old holder work cannot publish after transfer and that no reader sees a mixed generation. Check schedules that race a publication with fencing or revocation. Add real service crash and reboot tests, two-UID isolation tests, canonical wire vectors, vault denial tests and state restore tests. Test across supported signers. The arithmetic proofs do not establish cryptographic correctness, kernel confinement, SQLite durability or deployment policy.

Add a DrWatt/OpenSpec requirement for each DMT ID. Create separate MARS 1.0 rows for model and implementation claims. Keep rows `open` until evidence and proofs exist. Bind each row with the requirement UUID and statement digest. Pin the implementation file, hash and symbol. Add reachable witnesses and premise-drop controls. Track kernel contracts separately from the production bindings that call them. Use `mars1 check --fresh` and `mars1 coverage` for source binding, then `mars1 audit` for Lean kernel proof credit. Record `moon prove`, Quint, verifier tests and production-path observations as scoped receipts. Preserve an open implementation gap when the evidence proves only a model or a pure kernel. [Current open MARS obligations](/home/hoskinson/moonbit-agentic-platform/libs/ramdisk/obligations.mars:1) · [MARS closure rules](/home/hoskinson/.agents/skills/mars/SKILL.md:63)

### Migration and disjoint cells

1. Ship issuance and verification offline against fixtures. Freeze certificate, request and authority interfaces. Preserve the v0.2.0 runtime and its data format during this phase.
2. Quiesce v0.2.0 writes. Verify an owner-approved source snapshot and map all four flat workspace IDs into `tenant:default`. Preserve IDs, authorities, KGs, verified K15 heads, stage registrations and checkpoint histories in a shadow tree. Verify legacy data with an isolated owner-authorized reader. Do not copy the owner HMAC key, live leases, nonce state or the shared broker into v0.3.0. Create a default-tenant broker and fresh issuers. Revalidate a private mount registration and rebuild projections from SSD. Resolve an old unqualified ID to default only in explicit compatibility mode. New swarms use named tenants and explicit scopes. Moving a default workspace to a named tenant requires a separate owner-authorized migration.
3. Atomically publish the v0.3.0 format marker after the imported state is durable. Serve one authority mode per state tree. Allow an explicitly selected v0.2.0 read-only compatibility path to inspect the old tree. Keep v0.3.0 mutations closed to HMAC `--owner-ack` and old `--lease` values. Resume or roll back before cutover from the verified shadow state. After new writes, require an owner-reviewed export and restore for rollback.
4. Enable the isolated daemon for multiple tenants only after the revocation, crash, quota, key custody and cross-UID gates pass. Document signer availability and unsupported operations in CLI help.

Paths below are relative to `libs/ramdisk/` unless specified. New package boundaries keep shared files out of parallel edits. Freeze shared interfaces before dispatch. The CLI cell owns final integration.

| Cell | Owned paths | Delivery |
|---|---|---|
| A. PKI and vault | New `pki/` package and its tests | Native MoonBit DER and Ed25519 verification, canonical records, coordinator issuance profiles and vault adapters. |
| B. Tenant storage and leases | New `tenant_store/` package and its tests, `lease_broker.mbt`, `k15_facts_handoff.mbt` | Scoped storage, genesis and holder events, quota accounting, KG generation publication and reader retention. |
| C. Service | New `service/` package and its tests | Peer mapping, PoP, holder transfer transaction, revocation, durable receipts and publication guard. Own version-negotiated transport, optional MCP adapter and concurrent cross-UID tests. |
| D. CLI and migration | `cmd/`, `privilege.mbt`, `README.md` | Bootstrap, vault-backed onboarding, holder transfer and ingest CLI. Own default-tenant migration, cutover and zero-Python integration tests. |
| E. Assurance | `proofs/`, `obligations.mars`, new repo-level `openspec/changes/dreamscape-multitenant-ca/` | Requirement sources, proof kernels, model, evidence gates and fidelity audit. |

Expose the proof decisions and typed interfaces through the agreed package signatures. Keep generated interfaces with their owning package. Share only read access to other cells. Run the existing single-tenant regression suite and new multi-tenant gates on the integrated tree before v0.3.0 publication.
