# Live Dreamscape Multi-Swarm Field Observations (2026-11-29)

Observed live across **PFM (`w1:p1R` Codex + `w1:p1T` Muse, workspace `pfm`)** and **Crypto (`w1:p1S` Codex 10-agent swarm, workspace `ws-selune-crypto`)**, co-resident alongside `ws-jenevelle-v2` and `ws-selunecraft-jenevelle` on `/mnt/ai-scratch` and `~/.local/share/dreamscape/`.

## Six Concrete Multi-Tenant Patterns & Friction Points Observed Live

### 1. Coordinator-to-Seat Per-Session Fan-Out (`PFM-MUSE`, `w1:p1T`)
- **Observed:** Coordinator (`pfm-swarm-muse-r1-20261129`) issued **6 distinct per-seat session leases** before spawning seats `M1`–`M6` (`pfm-M1-r1-20261129`..`pfm-M6-r1-20261129`, all exit 0 with distinct packet digests `60e0fba6…`..`fb5b8db3…`), recording every exit code and digest in `swarm/STATUS.md`.
- **Capability split observed:** Coordinator owns `checkpoint`, `context fence`, `kg ingest`, and `context handoff`; seats only need `context recall`, `context hydrate`, and read-only `kg query`.
- **Design requirement:** Support an **Intermediate Coordinator/Tenant CA certificate** (`PathLenConstraint=0`, X.509 `NameConstraints` scoped to `tenant:pfm/*`) so a coordinator can mint short-lived, capability-attenuated **per-seat Leaf Session Certificates** on the fly without invoking the Master CA or human owner for every worker spawn.

### 2. Cross-Model Coordinator Handoff / Active Holder Transfer (`PFM` Codex -> `PFM-MUSE`)
- **Observed:** `PFM` started under Codex (`pfm-coord`), stopped cleanly after R0, and handed off the live workspace `pfm` to a Muse coordinator (`pfm-muse`). Moving `active_holder` in `workspaces/pfm/k15_events.json` (`HandoffEpochTransferEvent`, `prev_epoch=0 -> next_epoch=1`) required re-signing `store_mac_hex` with the owner key, forcing an out-of-band round-trip (`TO-MOONBIT.md` / `FROM-MOONBIT.md`) because the swarm refused to touch owner-key actions.
- **Design requirement:** Make **certified holder transfer** a first-class pure-MoonBit CLI flow (`selune dreamscape cert transfer-holder` / `context transfer-holder`) where an authorized outgoing coordinator (holding `holder:transfer`) OR the Tenant/Master CA signs an epoch transfer directly to the incoming coordinator's public key, automatically revoking the outgoing coordinator's write certificate and advancing `holder_epoch`.

### 3. Four-Step Cold-Start Bootstrapping Wall (`PFM` + `Crypto`)
- **Observed:** Both swarms hit four separate initialization walls on a fresh workspace:
  1. Unregistered `/mnt/ai-scratch` mount (`mount_registry.json` absent) -> `context hydrate` failed.
  2. Unregistered workspace (`context pin` needed a hand-crafted `--owner-ack` JSON HMAC) -> `Crypto` burned ~6 minutes writing a throwaway Python helper (`dreamscape-init.py`) that failed on `Int64`-as-string JSON schema (`invalid --owner-ack schema`).
  3. `checkpoint --workspace pfm` failed (`missing staged/pfm.reg`) because `context pin` registered the SQLite authority DB but did NOT create a staged directory registration (`stage --origin ... --dest ...`).
  4. `context handoff --workspace pfm` failed (`missing k15_events.json`), then a 0-event `"genesis"` store tripped `durable_anchor_head_hash` validation; and `kg query` fails with `STORAGE_ERROR` (missing `kg.sqlite`) until the first `kg ingest`.
- **Design requirement:** Provide **one pure-MoonBit atomic bootstrap command** (zero Python, zero hand-crafted JSON!):
  - First-boot Master CA creation (`init-ca`, vault-backed private key), plus
  - Single-command tenant/workspace provisioning (`tenant bootstrap --tenant <T> --workspace <W> [--origin <DIR>] --holder <ID> --cert <CERT>`) that atomically creates the tenant namespace, `authority.sqlite`, empty valid `kg.sqlite` schema (so `kg query` returns empty results rather than `STORAGE_ERROR`), valid genesis `k15_events.json`, and optional `staged/<ws>.reg`.

### 4. Heavy Concurrent KG Ingestion + Read-Mostly Tmpfs Queries (`Crypto`, `w1:p1S`)
- **Observed:** `Crypto` (`10` parallel `GPT-6.2-Sol high` subagents) already authored a **93 KB** closed-world KG (`kg/dreamscape-ingest.json`, `84 KB` `entities.jsonl`), ingested a live **409 KB** `kg.sqlite`, hydrated it to `/mnt/ai-scratch/context/ws-selune-crypto/kg.sqlite` (`0400`), and actively queried it concurrently (`kg.sqlite-shm` active at `22:07`) while running Quint concurrency tests (`crypto_concurrency_test.qnt`) in parallel. Meanwhile `PFM-MUSE` wrote **5 checkpoints in 4 minutes** (`ckpt-000001`..`000005`) and plans post-round `kg ingest` + `kg query`.
- **Design requirement:**
  - Support an atomic **`kg ingest --hydrate`** (or auto-hydrate on ingest) so 6–10 concurrent reader seats immediately see the new `0400` tmpfs projection without a separate coordinator round-trip.
  - Enforce **per-tenant tmpfs byte/inode quotas** and isolated mount subtrees (`/mnt/ai-scratch/tenants/<tenant>/context/<ws>/`) so rapid checkpointing or large KG ingestion in one swarm cannot starve another tenant's 80% cutover.
  - Allow lock-free concurrent reads across N Leaf Session Certs while serializing coordinator mutations (`kg:ingest`, `checkpoint`, `context:hydrate`).

### 5. Four Co-Resident Workspaces Sharing Flat v0.2.0 State Today
- **Observed:** `ws-jenevelle-v2`, `ws-selunecraft-jenevelle`, `pfm`, and `ws-selune-crypto` are ALREADY co-resident under one flat `~/.local/share/dreamscape/workspaces/`, one global `owner_auth/signing.key`, and one shared `broker/` and `/mnt/ai-scratch/context/`.
- **Design requirement:** Confirm the migration/compatibility path cleanly isolates existing v0.2.0 flat workspaces into a default tenant (e.g., `tenant:default`) while all new swarms provision isolated tenant CAs, brokers, and directories cleanly.

### 6. Pure-MoonBit Credential-Vault Signing & Clean Client Interfaces
- **Observed:** Zero Python belongs anywhere in Dreamscape or its onboarding flow; the owner explicitly requires Master CA private keys to be storable in any credential vault (`vault`, OS keyring, YubiKey/FIDO2/PKCS#11, KMS) while Dreamscape itself runs 100% in native MoonBit.
- **Observed adjacent note:** Strict MCP clients (`Codex`/`Muse`) rejected `selune mcp` draft `2026-07-28` fields (`Unexpected response type`) — if Dreamscape exposes a local daemon/RPC/MCP interface in v0.3.0, design strict version-negotiated wire framing from day one.
