# Dreamscape

![Dreamscape](../../design/art/dreamscape/01-dreamscape-hero-emblem.png)

Dreamscape (`hoskinson/agentic_ramdisk`, MoonBit 1.0 RC3 `v1.0.0-rc3+59b6157b9`, `preferred_target = "native"`) plans tmpfs scratch configuration, stores local-SSD workspace authority, projects read-only knowledge graphs, and enforces signed freshness leases on mutating CLI operations.

## Toolchain and Bootstrap integration

Multi-cell session setup in [`skills/bootstrap/SKILL.md`](../../skills/bootstrap/SKILL.md) (details in [`skills/bootstrap/references/databases.md`](../../skills/bootstrap/references/databases.md)) integrates directly with Dreamscape and DBOS on MoonBit 1.0 RC3 (`v1.0.0-rc3+59b6157b9`):

- **16 GiB Dreamscape ramdisk preflight:** Verifies kernel `findmnt` (`tmpfs`, `noswap`, `16G`), distinct device ID, writability, `<80%` block and inode occupancy, and `mount_registry.json` parity. When `/mnt/ai-scratch` is unmounted, `bootstrap` runs `./bin/selune dreamscape setup --size-gib 16 --mount /mnt/ai-scratch --dry-run --json` (returning `mode=plan_only` and `owner_action_required=true`), records `unsupported`, prints the owner mount command, and routes ordinary scratch to `/tmp/bootstrap-tmp/<run-id>` without hydrating SQLite databases into `/tmp`.
- **Read-only SQLite probes:** Probes all three SQLite families read-only (`mode=ro`, `PRAGMA quick_check`, nonzero table count; `--deep` adds `integrity_check` and `foreign_key_check`): Dreamscape workspaces (`~/.local/share/dreamscape/workspaces/<ws>/{authority,kg}.sqlite`), DBOS (`~/.local/share/dreamscape/dbos/*.sqlite`, observe-only alongside [`./bin/selune dbos plan`](../dbos/README.md)), and cells (`$CELLS_ROOT/registry.db`).
- **v0.3 cutover guard:** Checks `"$DREAMSCAPE_STATE_DIR/format_version.v030.marker"` before legacy hydration or lease issuance. When the marker is active or unreadable (`cmd/v030_authority_cli.mbt`), legacy `context hydrate` returns exit `3` (`AUTHORIZATION_DENIED`) and `context recall --issue-lease` returns exit `5` (`LEASE_TAMPERED`) with JSON on stderr, so `bootstrap` skips legacy hydration and lease issuance rather than misreading the denial as a missing mount.

## Storage, authority, trust boundaries, and what `cmd.exe` executes vs plans

- **Host mount lifecycle (`setup`, `resize`, `teardown`) — plan-only:** `cmd.exe` checks host memory, shrink safety, dirty workspaces, and live active mount PIDs (via `/usr/bin/fuser` with `/proc` maps fallback), then returns an owner-action preview plan (exit code 3) or capacity denial (exit code 4). `cmd.exe` does **not** execute privileged host `mount(2)` or `umount(2)` syscalls. After an owner mounts a `tmpfs` with `noswap`, `setup --register-mount --mount PATH --owner-ack TOKEN` verifies the live `tmpfs` magic, positive `dev_id`, AND the `noswap` mount option directly from `/proc/self/mountinfo` before persisting `dev_id` in `state_dir/mount_registry.json`.
- **Live local storage and Git worktrees:** `stage`, `diff`, `checkpoint`, `flush`, `worktree {add, commit, remove, prune, list}`, `render-units`, `link`, and `purge` execute directly on local filesystems. Linked worktrees keep Git objects on SSD and are bound to their workspace in `state_dir/worktree_registry.json` (`worktree add [--workspace ID]`). All CLI Git invocations resolve the trusted Git executable via `resolve_trusted_git()` rather than bare `"git"` on `PATH`. `worktree commit` requires both `--workspace ID` and `--lease LEASE_JSON`, verifies `lease.workspace_id == ID`, and verifies that the canonicalized `--worktree` path belongs to a registered worktree of that workspace (refusing unregistered or cross-workspace commits). Staged workspaces publish verified SSD generations and retain SSD checkpoints.
- **Local-SSD authority, private hydration (`0700`/`0400`), and Tier 0 recall:**
  - `context pin` validates `workspace`, `record_id`, `title`, and `body` against the Tier 0 framing rules and dry-runs Tier 0 store hydration **before** committing, verifies a single-use `PrivilegeDispatcher` HMAC `--owner-ack`, registers the workspace, writes `OwnerAuthenticated` Tier 0 pins into the workspace's local-SSD SQLite WAL `AuthorityDb` (`PRAGMA synchronous = FULL`), and revokes active leases for that workspace. (Lower-level in-process `AuthorityDb` library constructors accept caller-supplied `OwnerAuthenticatedCaller` credentials directly; CLI provenance enforcement lives at the `context pin` boundary.)
  - `kg ingest` parses JSON with `reject_duplicate_keys=true`, validates closed-world ontology classes, typed relations, nodes, properties, and edges from a bounded (`<= 4 MiB`) JSON file, rejects empty `{}` or missing required collections unless explicit `--allow-empty-reset --owner-ack TOKEN` is verified, and commits transactionally to `state_dir/workspaces/<ws>/kg.sqlite`.
  - `context hydrate` verifies workspace registration, persisted `mount_registry.json` `dev_id`, and `<80%` tmpfs occupancy; checks via `stat_mount` that the local staging parent directory is **not** on `tmpfs` (failing closed if `DREAMSCAPE_STATE_DIR` or fallback points at tmpfs so unstripped Tier 0 rows never touch tmpfs); creates `<mount>/context` and `<mount>/context/<ws>` with owner-only `0700` permissions; strips all Tier 0 rows and `op_receipts` on private local SSD (`VACUUM`); and publishes sidecar-free `journal_mode=DELETE` SQLite projections with owner read-only `0400` permissions (`authority.sqlite` and `kg.sqlite`).
  - `context recall` refuses unregistered workspaces (never synthesizes a trusted scope) and always hydrates Tier 0 authority pins, Tier 1 workflow state, and Tier 2 checkpoints strictly from local-SSD `AuthorityDb`. Derived Tier 3 and `kg query` reads open ONLY `<mount>/context/<ws>/{authority,kg}.sqlite` read-only after verifying workspace registration, non-symlink parent/file `stat_mount` binding to the registered `dev_id`, `<80%` block/inode occupancy, generation match, zero Tier 0 rows in tmpfs `authority.sqlite`, derived Tier 1/2/3 digest parity, and — for `kg query` — holding a single `BEGIN DEFERRED` read snapshot (`KgQuerySession::pin_read_view`) spanning `kg_meta` existence verification (rejecting missing metadata without hashing), zero extra-workspace row checks across all KG/ontology tables, live recomputed `compute_graph_digest` parity against SSD, and query execution under an explicit bounded `max_time_us` deadline (`--deadline-ms`, default 250 ms, max 5000 ms) before `COMMIT`; otherwise they fall back cleanly to SSD.
- **Owner-ack provisioning & honest trust boundary:**
  - `cmd.exe` **never** auto-creates the owner-ack HMAC key during verification; if the key file is absent, symlinked, foreign-owned, or has group/other permission bits (anything wider than `0400`/`0600`), verification fails closed with `AUTHORIZATION_DENIED` (exit code 3). Owners provision the key explicitly out-of-band at `state_dir/owner_auth/signing.key` or point to an owner-provisioned `0400`/`0600` file via `DREAMSCAPE_OWNER_KEY_FILE`.
  - **Trust boundary:** `--owner-ack` uses symmetric HMAC-SHA-256 against that local key file. Any same-UID process that can read the signing key file can forge a valid HMAC; cryptographic separation between owner and agent requires keeping the signing key outside the agent's sandbox/UID (for example, an external owner signer issuing short-lived tokens to a sandboxed CLI that cannot read the signing secret, or a future asymmetric public-key scheme). Under an unisolated same-UID setup, `--owner-ack` provides explicit plan-digest binding, `flock`-serialized single-use nonce replay protection, and accidental-mutation prevention rather than same-UID adversarial isolation.
  - All state-directory read-modify-write mutations (`consumed_nonces.json`, `workspace_registry.json`, `mount_registry.json`, `worktree_registry.json`, and `broker/state.json`) are serialized by an OS `flock` (`LOCK_EX`) on `state_dir/.state.lock`. If `HOME` is unavailable and the CLI falls back to `/tmp/dreamscape-state-<uid>`, it enforces `0700` mode and verifies the directory is non-symlink and owned by the current UID. CLI broker key generation uses kernel CSPRNG (`getrandom(2)` via `os_random_hex(32)`) fail-closed with zero PID/clock fallback.
- **Freshness leases, persisted pre-render deliveries, lifecycle fences, token accounting, and exit code 5:**
  - `context recall --workspace ID --issue-lease --session SID [--client-profile PROFILE]` atomically verifies or binds `(session_id, workspace_id, launch_id)` under `state_dir/.state.lock` BEFORE rendering (failing closed without rebinding if `session_id` is already bound to another workspace or launch), calls `begin_recall_delivery` once, and persists the pending delivery record (`delivery_id`, `workspace_id`, `session_id`, `launch_id`, `expected_epoch`, `authority_generation`, `authority_view_rev`) in `state_dir/broker/state.json`. At completion, under the same lock, it reloads `broker/state.json`, re-verifies session `(workspace_id, launch_id)` binding, live SSD `(authority_generation, authority_view_rev)`, and `compaction_epoch`, completes that exact pre-render `delivery_id` without minting a second delivery record, consumes it single-use, and persists actual `AdapterCapabilities`, `compaction_epoch`, `lifecycle_fence_epoch`, and `last_delivery_id`.
  - `context fence --workspace ID --session SID --event {pre_compact,post_compact,disconnect,close} [--checkpoint-path FILE --checkpoint-digest SHA] [--json]` is the production CLI entrypoint for adapter lifecycle fences. It runs under `state_dir/.state.lock`, verifies on-disk checkpoint files (`O_NOFOLLOW` confined read, SHA-256 parity, and `fsync`) when checkpoint flags are provided, routes the normalized event through `apply_normalized_event_tracked` with a durable `persist_transition` callback into `state_dir/broker/state.json`, and immediately revokes active leases so subsequent lease-gated commands exit 5.
  - Mutating managed CLI operations (`flush`, `worktree commit`, `purge`) require `--lease <LEASE_JSON>`, verify live SSD authority revision fail-closed (any SSD open/prepare/read error fails closed with `STORAGE_ERROR`), reconstruct the broker from persisted session capabilities/fences, and return exit code 5 (`LEASE_EXPIRED` or `LEASE_TAMPERED`) with structured JSON stderr diagnostics and zero side effects on missing, expired, fenced, superseded, authority-stale, or tampered leases.
  - **CLI turn and token accounting:** Each admitted lease-gated CLI dispatch increments persisted `current_turns` by 1. Passing optional `--observed-tokens N` enforces monotonic high-water verification (`N >= persisted current_tokens` and `N >= wire.issued_tokens`), enforces the 64,000-token freshness window against `wire.issued_tokens`, and persists `N` as the session's new `current_tokens` high-water mark. When `--observed-tokens` is omitted, CLI dispatch evaluates the last persisted `current_tokens` high-water mark (the CLI process itself does not observe the external model context window unless the host/adapter passes `--observed-tokens N`).
- **Destructive approvals:** Destructive `flush` (deletions or conflicts), `purge --caches`, and `kg ingest --allow-empty-reset` require a single-use `PrivilegeDispatcher`-signed `--owner-ack` bound to the reviewed plan/input digest and target (`flush` and `purge` also require a fresh `--lease`). `purge` refuses mounts that are not registered verified `tmpfs` mounts.
- **K15 handoff, graph queries, and deterministic pattern-based secret screening (`SRC-068`):** `context handoff` anchors strictly to the registered keyed-MAC durable event store under `state_dir/workspaces/<ws>/k15_events.json`, verifying replayed head and holder authority and rejecting unanchored or stale `--input` JSON. `kg settled` reads settled programs at an exact tree SHA and event head. `k15 migrate` returns a preview manifest without activating it. K15 and CLI inputs enforce bounded strict reads (4 MiB limit, no silent truncation), duplicate-key rejection, schema allowlists, and **deterministic pattern- and key-name-based secret screening** (`check_no_secrets`) with fixed non-echoing JSON diagnostics on stderr. `SRC-068` screening is explicitly a **deterministic pattern-based defense-in-depth** control covering known secret key names and token formats (e.g., API key prefixes, private key headers, JWTs, bearer credentials); it does **not** constitute an absolute zero-secret guarantee over arbitrary unstructured or unknown custom secret formats in free-form strings, so callers must keep raw secrets outside managed context inputs.

## Native CLI

The native executable is `cmd.exe`. Pass `--json` for machine-readable output.

| Command | Mode | Arguments |
| --- | --- | --- |
| `status` | Live telemetry | `[--mount PATH] [--json]` |
| `setup` | Plan-only mount / live registry | `[--size-gib N] [--mount PATH] [--dry-run] [--register-mount --owner-ack TOKEN] [--json]` |
| `resize` | Plan-only validation | `--size-gib N [--mount PATH] [--json]` |
| `teardown` | Plan-only safety check | `[--mount PATH] [--accept-loss] [--json]` |
| `stage` | Live local | `--origin DIR --dest DIR [--json]` |
| `diff` | Live read-only | `--workspace ID [--json]` |
| `flush` | Live lease-gated | `--workspace ID --lease LEASE_JSON [--observed-tokens N] [--delete-manifest DIGEST --owner-ack TOKEN] [--json]` |
| `worktree add` | Live Git + registry | `--repo DIR --branch NAME [--name NAME] [--workspace ID] [--mount PATH] [--base REF] [--json]` |
| `worktree commit` | Live Git, lease + workspace bound | `--worktree PATH --workspace ID --message MSG --lease LEASE_JSON [--observed-tokens N] [--push] [--json]` |
| `worktree remove` | Live Git + registry | `--worktree PATH [--force] [--delete-branch] [--json]` |
| `worktree prune` | Live Git | `[--repo DIR] [--mount PATH] [--dry-run] [--json]` |
| `worktree list` | Live Git | `[--repo DIR] [--mount PATH] [--json]` |
| `checkpoint` | Live SSD | `[--workspace ID] [--keep N] [--json]` |
| `purge` | Live lease + owner-ack gated | `--caches [--mount PATH] [--owner-ack TOKEN --lease LEASE_JSON [--observed-tokens N]] [--json]` |
| `render-units` | Live deterministic | `--out DIR [--mount PATH] [--size-gib N] [--json]` |
| `link` | Live reversible | `--target DIR [--unlink] [--mount PATH] [--json]` |
| `context pin` | Live SSD, owner-ack gated | `--workspace ID --record-id RID --title TEXT --body TEXT --owner-ack TOKEN [--json]` |
| `context hydrate` | Live private (`0700`/`0400`) tmpfs projection | `--workspace ID [--mount PATH] [--json]` |
| `context recall` | Live SSD-anchored recall | `--workspace ID [--budget N] [--query TEXT] [--issue-lease --session SID [--client-profile PROFILE]] [--json]` |
| `context fence` | Live lifecycle fence | `--workspace ID --session SID --event {pre_compact,post_compact,disconnect,close} [--checkpoint-path FILE --checkpoint-digest SHA] [--json]` |
| `context handoff` | Live durable-store anchored | `--workspace ID [--input FILE] [--ruling-cursor N] [--page-budget N] [--json]` |
| `kg ingest` | Live SSD closed-world ingest | `--workspace ID --input FILE [--allow-empty-reset --owner-ack TOKEN] [--json]` |
| `kg query` | Live read-only (single-tx verified) | `--workspace ID --kind KIND [--node ID] [--dst ID] [--class NAME] [--relation REL] [--hops N] [--limit N] [--deadline-ms N] [--json]` |
| `kg settled` | Live read-only | `--workspace ID --tree-sha SHA --event-head ID [--json]` |
| `k15 migrate` | Live preview-only | `--workspace ID --input FILE [--json]` |
| `bench` | Live benchmark | `[--chunks N] [--queries N] [--mount PATH] [--json]` |
| `help` | Live usage | `[COMMAND]` |

Graph query kinds are `neighborhood`, `path`, `class`, and `entities`. `worktree add` rejects leading `-` on `--branch` and `--base`. `context handoff` reads the registered durable store at `state_dir/workspaces/<ws>/k15_events.json` (and when `--input FILE` is supplied, verifies it matches the durable anchor). `k15 migrate` reads the JSON representation of `K15LegacySourceInput`.

Environment variables:
- `DREAMSCAPE_STATE_DIR`: absolute path to select an isolated state directory (defaults to `~/.local/share/dreamscape`, or `0700` UID-verified `/tmp/dreamscape-state-<uid>` if home is unavailable).
- `DREAMSCAPE_OWNER_KEY_FILE`: absolute path to an owner-provisioned `0400`/`0600` HMAC verification key file (never auto-created by verification).

| Exit code | Meaning |
| --- | --- |
| 0 | Success |
| 1 | Runtime, storage, mount-identity, or conflict failure |
| 2 | Invalid command or input |
| 3 | Owner action or authorization required / denied |
| 4 | Admission, capacity, or pinned-budget denied |
| 5 | Freshness lease missing, expired, fenced, superseded, or tampered |

## Operating limits

| Limit | Profile |
| --- | --- |
| Scratch | `/mnt/ai-scratch`, verified `tmpfs` with `noswap` (confirmed via `/proc/self/mountinfo`) registered in `mount_registry.json`. Default request is 16 GiB; default ceiling is 32 GiB. |
| Context RAM | Aggregate cap is the least of 512 MiB, 1/128 of `MemTotal`, and 1/32 of mount capacity. A workspace uses at most 64 MiB. |
| SSD fallback | At 80 percent block or inode use, when `tmpfs` is absent or unregistered, on `dev_id` change, on Tier 0 rows present in tmpfs, or on derived/KG projection digest mismatch. |
| Staged checkpoints | A 15-minute unit timer period and configurable retention (`--keep`, default 8 in CLI, 3 in unit defaults). |
| Recall | 8,192 tokens. Tier 0 uses up to 4,096, Tier 1 up to 1,536, Tier 2 and Tier 3 up to 1,024 each, and framing up to 512. |
| Freshness | Expires at 30 completed turns, 64,000 consumed context tokens, or 30 minutes of `CLOCK_BOOTTIME`. |
| Hot graph query | Four hops, 128 visited nodes, 512 examined edges, and 64 results. |

## Verification

- **Specification and MARS ledger:** The OpenSpec defines 70 EARS requirements and 160 acceptance scenarios. `libs/ramdisk/obligations.mars` tracks 83 MARS rows (13 arithmetic/guard kernel contracts and 70 behavioral rows). **All 83 MARS rows (including all behavioral rows) currently remain `status open` in `obligations.mars` until audit closure**; MARS proof closure has not yet been recorded.
- **Native proof package (`libs/ramdisk/proofs`) and per-prelude source-bound receipts:** Contains 17 proof-contract functions in `proofs/ramdisk_context_prove.mbt` covering pure arithmetic/guard kernels (proving these kernels does not by itself close behavioral MARS rows). To produce attributable per-prelude evidence, run `moon prove` separately under both the default `prelude_proof` and `prelude_proof_machine_int` configurations and archive each run's JSON proof receipt alongside the exact source tree commit SHA and `sha256sum` of `proofs/ramdisk_context_prove.mbt`:
  ```bash
  # 1. Default prelude_proof (mathematical integers)
  git rev-parse HEAD && sha256sum libs/ramdisk/proofs/ramdisk_context_prove.mbt
  (cd libs/ramdisk && moon prove --deny-warn proofs)
  # Archive libs/ramdisk/_build/verif/proofs/proofs.proof.json with commit SHA and per-run .mlw SHA-256 as prelude_proof receipt

  # 2. Machine-integer prelude_proof_machine_int
  (cd libs/ramdisk && MOON_PROVE_PRELUDE_OVERRIDE="$HOME/.moon/lib/prelude_proof_machine_int" moon prove --deny-warn proofs)
  # Archive libs/ramdisk/_build/verif/proofs/proofs.proof.json with commit SHA and per-run .mlw SHA-256 as prelude_proof_machine_int receipt
  ```
- **Benchmarks (`cmd.exe bench` and `hybrid_rag_bench_wbtest.mbt`):** Run SQLite FTS5+vector+graph (`run_hot_rag_benchmark`) and KG ontology (`run_hot_kg_benchmark`) fixtures. `cmd.exe bench` targets `<mount>/bench` (default `/mnt/ai-scratch/bench`) when writable, falling back to `/tmp/ds_bench_hot_*`, while the SSD comparison DB runs under `state_dir/bench` (or `/var/tmp` / `/tmp` in unit tests). Always archive the source commit SHA and executable SHA-256 alongside benchmark JSON outputs (the JSON `source_identity` identifies the workload and mounts, not the binary digest), and note that `ssd_verified` confirms the comparison DB resides on a non-tmpfs filesystem while `tmpfs_verified` and `storage_origin` (`ram_tmpfs_projection` vs `ssd_direct`) report whether the hot DB is backed by `tmpfs`.
- **Adversarial recall and CLI tests:** `task_recall_adversarial_wbtest.mbt` exercises 16 scenarios (`TR-01` through `TR-16`), including WAL recovery after writer `SIGKILL` (`TR-04`) and a freshly compiled `cmd.exe` binary tested for Tier 0 wire contract, zero-secret rejection, unregistered workspace refusal, and real exit-code-5 lease denial (`TR-12`). When overriding the TR-12 executable with `DREAMSCAPE_CMD_BIN`, `DREAMSCAPE_CMD_BIN_SHA256` must also be set to the exact 64-hex SHA-256 digest of the non-symlink binary (otherwise TR-12 fails closed); by default TR-12 compiles a fresh binary into an isolated temp directory. `cmd/cmd_wbtest.mbt` covers CLI parsing, pre-commit Tier 0 framing/budget validation, `0700`/`0400` Tier-0-stripped tmpfs hydration (plus non-tmpfs staging enforcement), `flock`-serialized state mutations, fail-closed CSPRNG keygen, `noswap` `/proc/self/mountinfo` enforcement, fail-closed live SSD authority verification during dispatch, persisted pre-render `delivery_id` single-use consumption and concurrent first-recall session-binding defense, production `context fence` lifecycle invalidation and checkpoint verification, `--observed-tokens` high-water/budget checks, resolved trusted Git for `worktree commit --push`, single-transaction `BEGIN DEFERRED` KG projection verification with explicit `--deadline-ms` deadlines and missing-meta/extra-workspace rejection, duplicate-key and empty-reset KG ingest guards, durable K15 anchoring, and active-PID teardown blocking.
