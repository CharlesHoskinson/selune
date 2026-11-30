# Dreamscape tenant runtime

## Purpose

Confine Dreamscape effects and resource use to the admitted tenant. Preserve consistent publication, holder fencing, and durable recovery across concurrent workspaces and the v0.2.0 format migration.

## ADDED Requirements

### Requirement: DMT-010 Tenant effect confinement

While tenants use the shared daemon, Dreamscape SHALL confine effects to the authorized tenant's registered roots and mount.

#### Scenario: Tenant effect confinement

- **WHEN** distinct OS principals make requests across registered tenant roots and mounts
- **THEN** unauthorized work leaves both tenants unchanged, including after a symlink or mount change.
- Acceptance controls. Use distinct OS principals. Verify cross-tenant requests and symlink or mount changes leave both tenants unchanged.

### Requirement: DMT-011 Tenant and session resource ceilings

When an operation allocates resources, Dreamscape SHALL enforce both tenant and session limits before allocation.

#### Scenario: Tenant and session resource ceilings

- **WHEN** allocations race at both limits and one tenant reaches its tmpfs limit
- **THEN** both ceilings remain enforced. The other tenant retains access within its own limits.
- Acceptance controls. Race independent requests at capacity. Fill one tenant's tmpfs and verify the other retains its own workspace admission. Check block and inode cutover independently.

### Requirement: DMT-012 Verified tenant projection

When a projection hydrates, Dreamscape SHALL publish only the authorized tenant's verified non-Tier 0 projection.

#### Scenario: Verified tenant projection

- **WHEN** the tenant hydrates a projection and its registered mount disappears or changes
- **THEN** only permitted rows enter the projection. The affected tenant falls back to its SSD authority.
- Acceptance controls. Verify disappearance or replacement of the registered mount forces that tenant's SSD fallback. Verify no Tier 0 row or receipt is published.

### Requirement: DMT-013 Revision-bound read grants

When a grantee reads another tenant's knowledge, Dreamscape SHALL require a current read grant for that recipient and publication revision.

#### Scenario: Revision-bound read grants

- **WHEN** a cross-tenant read changes recipient, publication revision or grant state
- **THEN** only the current read grant admits its intended recipient and revision. Mutation remains denied.
- Acceptance controls. Test another key, another revision, revoked grants, Tier 0 exclusion and all mutation attempts.

### Requirement: DMT-016 Leaf-bound freshness lease

When Dreamscape issues a freshness lease, it SHALL bind the lease to an authorized recall delivery and the active session certificate.

#### Scenario: Leaf-bound freshness lease

- **WHEN** the service delivers an authorized recall and a different leaf or workspace presents its lease
- **THEN** only the bound session may use the lease within the time, turn and token limits.
- Acceptance controls. Reject a lease presented by another tenant, workspace or leaf. Check time, turn and token boundaries.

### Requirement: DMT-017 Lifecycle lease fencing

When a lifecycle event fences a session, Dreamscape SHALL invalidate affected leases and pending deliveries.

#### Scenario: Lifecycle lease fencing

- **WHEN** one of the four lifecycle events fences a session before or after a restart
- **THEN** affected deliveries and leases lose authority. An authorized post-compaction recall issues a new lease.
- Acceptance controls. Exercise all four events. Retry after restart. Confirm post-compaction recall creates a new lease.

### Requirement: DMT-018 Structured denial before effects

When authorization or freshness fails, Dreamscape SHALL return the corresponding structured denial before effects.

#### Scenario: Structured denial before effects

- **WHEN** a request fails authorization, freshness, quota or authority availability
- **THEN** the client receives the corresponding structured outcome and the durable state shows zero effects.
- Acceptance controls. Check exit 3 and exit 5 separately and together. Verify quota exit 4 and unavailable authority exit 1. Inspect durable state for zero effects.

### Requirement: DMT-020 Scoped audit receipts

When an authority decision or publication completes, Dreamscape SHALL emit a scoped audit receipt without secret or context material.

#### Scenario: Scoped audit receipts

- **WHEN** authority decisions and publications are reconciled after restart
- **THEN** receipts match the scoped digests and order. Unrelated tenants and secret material stay outside the receipt view.
- Acceptance controls. Reconcile receipt digests and ordering after restart. Confirm an unrelated tenant cannot inspect the receipt.

### Requirement: DMT-021 Atomic authority format cutover

When an owner migrates v0.2.0 authority, Dreamscape SHALL activate the verified tenant state through one format cutover.

#### Scenario: Atomic authority format cutover

- **WHEN** legacy authority import or activation is interrupted at a publication boundary
- **THEN** the active format is complete and digest-verified. Legacy mutation credentials lose authority after cutover.
- Acceptance controls. Interrupt import and activation. Verify workspace and authority digest parity. Reject legacy HMAC approvals and leases after cutover.

### Requirement: DMT-022 Direct CLI deployment boundary

While direct CLI mode serves trusted local use, Dreamscape SHALL state its same-UID boundary and refuse the hostile-tenant deployment profile.

#### Scenario: Direct CLI deployment boundary

- **WHEN** a host selects direct CLI mode for a hostile-tenant deployment
- **THEN** the deployment check refuses the profile and reports the same-UID boundary.
- Acceptance controls. Check CLI status and deployment validation. Verify the isolated daemon profile requires service and tenant identity separation.

### Requirement: DMT-024 Certified holder transfer

When a certified holder transfer commits, Dreamscape SHALL replace the holder and revoke the outgoing writer at the next holder epoch.

#### Scenario: Certified holder transfer

- **WHEN** the outgoing holder or authorized CA commits a transfer while old work is pending
- **THEN** the new epoch fences old publication and issuance. The incoming holder obtains new delivery authority through recall.
- Acceptance controls. Transfer PFM from Codex to Muse at epoch 0 → 1 using the old holder. Repeat the fixture with an authorized CA. Reject stale head, wrong incoming key and a second commit. Fence pending old writes and deny old issuance. Admit the incoming writer after fresh recall.

#### Scenario: Fence an old writer with unresolved provider work

- **WHEN** the holder transfer commits while the old holder has a pending native signing result
- **THEN** the old holder cannot publish. The provider retains the reservation until reconciliation. The incoming holder must use fresh recall and meet provider policy before resolving the original intent.
- Acceptance controls. Exercise SCR-035, SCR-037 and sign.recover in the same trace.

### Requirement: DMT-025 Atomic tenant and workspace bootstrap

When a provisioning principal runs `tenant bootstrap`, Dreamscape SHALL publish the prepared tenant and workspace as one visible generation.

#### Scenario: Atomic tenant and workspace bootstrap

- **WHEN** a provisioner starts without registrations and faults each preparation or publication boundary
- **THEN** the tenant and workspace become visible in one generation. Retrying preserves identity and refuses a changed origin.
- Acceptance controls. Start with no workspace or mount registration. Use a provisioned tenant tmpfs. Inject failure at each preparation and publication boundary. Verify no partial visibility and idempotent retry. Test optional staging by immediately checkpointing a supplied origin. Check repeat provisioning with a changed origin is refused.

### Requirement: DMT-026 Workspace genesis

When a workspace is first published, Dreamscape SHALL expose valid empty KG state and an anchored K15 genesis.

#### Scenario: Workspace genesis

- **WHEN** a new workspace exposes its first graph and handoff state
- **THEN** the graph is valid and empty. Handoff supplies an epoch-zero holder and verified genesis anchor.
- Acceptance controls. Query the fresh KG and receive an empty result. Run handoff and receive the initial holder at epoch zero and a valid 64-hex anchor. With no origin, verify checkpoint reports `STAGE_NOT_CONFIGURED`.

#### Scenario: Read a migrated and a newly provisioned workspace

- **WHEN** a default-tenant migration and a named tenant bootstrap both finish
- **THEN** the migrated workspace preserves its verified head. A new workspace receives its own empty graph and epoch-zero anchor.
- Acceptance controls. Compare the workspace IDs and anchor digests under DMT-029.

### Requirement: DMT-027 Atomic graph ingest and hydration

When `kg ingest --hydrate` succeeds, Dreamscape SHALL expose the new durable KG and its verified projection at one publication boundary.

#### Scenario: Atomic graph ingest and hydration

- **WHEN** ingest prepares the graph and projection while failures are injected before and after publication
- **THEN** readers see the previous complete generation or the new complete generation. SSD fallback after publication uses the new generation.
- Acceptance controls. Ingest the Crypto 93 KB fixture. Verify the `0400` projection and digest parity. Inject a prepublication projection failure and verify the old generation is still visible. Remove tmpfs after commit and verify same-generation SSD fallback.

### Requirement: DMT-028 Pinned tenant graph readers

While tenant readers query a KG, Dreamscape SHALL let each reader pin one committed revision without holding the application writer lock.

#### Scenario: Pinned tenant graph readers

- **WHEN** ten leaf sessions read while ingest and checkpoint activity continue
- **THEN** each query observes one committed graph without holding the application writer lock. Pinned generations count against the tenant limits.
- Acceptance controls. Run ten separate Crypto leaf sessions during ingest and PFM checkpoint churn. Assert each query observes one complete graph. Enforce per-tenant bytes and inodes, counting pinned generations. At one tenant's 80% cutover, verify the other tenant's quota and projection are unaffected.

### Requirement: DMT-029 Default-tenant migration

When the owner migrates flat v0.2.0 state, Dreamscape SHALL place each existing workspace under `tenant:default` and preserve its registered workspace ID.

#### Scenario: Default-tenant migration

- **WHEN** the owner imports the four existing v0.2.0 workspace fixtures
- **THEN** each retains its ID under the default tenant, with matching authority, graph and K15 state before new tenant enrollment.
- Acceptance controls. Import `pfm`, `ws-selune-crypto`, `ws-jenevelle-v2` and `ws-selunecraft-jenevelle`. Compare authority, KG and K15 state. Rebuild projections and bind a new broker. Bootstrap two named tenants without rebinding default workspaces.

### Requirement: DMT-031 Wire-version admission

When a client connects, Dreamscape SHALL negotiate a supported wire version before decoding commands for that client.

#### Scenario: Wire-version admission

- **WHEN** a client offers supported and unsupported versions or sends malformed frames
- **THEN** the service negotiates first and dispatches only commands that satisfy the selected profile.
- Acceptance controls. Exercise the native socket and any enabled MCP adapter with valid and unsupported versions. Check oversized frames and profile-bound challenge replay. Reject unknown fields and message tags. Verify Codex and Muse receive only the negotiated response schema.
