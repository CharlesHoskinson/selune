# SQLite Databases and Dreamscape 16 GiB Ramdisk

Bootstrap verifies three distinct SQLite database families and the 16 GiB Dreamscape ramdisk without modifying live services, breaking single-writer locks, or placing Tier-0 secrets on swap-eligible or world-writable storage.

## 1. Dreamscape 16 GiB ramdisk verification

Kernel state is authoritative. The file `mount_registry.json` serves only as secondary provenance because tmpfs device numbers change across mounts and WSL restarts.

A ramdisk is reported `mounted` (`passed`) only when all five checks pass:
1. The command `findmnt -n -o FSTYPE,OPTIONS,SIZE /mnt/ai-scratch` reports `tmpfs`, contains `noswap`, and meets the requested `16G` budget.
2. The device check `stat -c %d /mnt/ai-scratch` differs from `stat -c %d /mnt`.
3. The mount directory `/mnt/ai-scratch` is writable by the current user and below 80% block and inode occupancy.
4. The registry file `mount_registry.json` matches the live `dev_id` (if stale, report `registry=stale` and print the owner `--register-mount` remedy; never hand-edit `mount_registry.json`).
5. The telemetry check `./bin/selune dreamscape status --mount /mnt/ai-scratch --json` confirms healthy tmpfs status.

When `/mnt/ai-scratch` is not mounted:
- Run `./bin/selune dreamscape setup --size-gib 16 --mount /mnt/ai-scratch --dry-run --json`. On RC3 this returns exit `0` with `mode=plan_only` and `owner_action_required=true` on stdout without mounting anything.
- Keep stdout and stderr separate for all Dreamscape commands. Under an active or corrupt v0.3 cutover marker (`libs/ramdisk/cmd/v030_authority_cli.mbt`), legacy `context hydrate` returns exit `3` (`AUTHORIZATION_DENIED`) and `context recall --issue-lease` returns exit `5` (`LEASE_TAMPERED`), both emitting JSON on **stderr** under `.error.code`.
- Record `ramdisk=unsupported` (`plan-only`) and route ordinary build/temp scratch to `/tmp/bootstrap-tmp/<run-id>` (`0700`, non-symlink, capped at `8` GiB).
- **Never hydrate Dreamscape SQLite DBs into `/tmp`**, because `/tmp` is not verified `noswap` and Tier-0-derived context must not reach swap.

Owner mount and registration commands (printed on demand, never executed via `sudo` by bootstrap):

```bash
sudo mount -t tmpfs -o size=16G,noswap,mode=0700,uid="$(id -u)",gid="$(id -g)" tmpfs /mnt/ai-scratch
./bin/selune dreamscape setup --register-mount --mount /mnt/ai-scratch --owner-ack "<OWNER_ACK_TOKEN>" --json
```

## 2. Three SQLite database families

Every live SQLite file is probed read-only with spill redirected to RAM scratch (`SQLITE_TMPDIR=/tmp/bootstrap-tmp/<run-id>`):

```bash
timeout 120 sqlite3 -readonly -cmd '.timeout 5000' "file:${DB:?}?mode=ro" \
  'PRAGMA quick_check; SELECT count(*) FROM sqlite_master;'
```

Pass requires line 1 to equal `ok` and line 2 to be a positive integer. Pass `--deep` before a freeze or after an unclean WSL shutdown to run `PRAGMA integrity_check` and `PRAGMA foreign_key_check`. Never use `immutable=1` on a live WAL database (it ignores `-wal` commits); use `immutable=1` only on finalized `0400` tmpfs projections.

| Family | Paths | Mode in bootstrap | Blocking |
| --- | --- | --- | --- |
| Dreamscape workspaces | `~/.local/share/dreamscape/workspaces/<ws>/{authority,kg}.sqlite` (`ws-selune`, `ws-jenevelle`, `ws-selune-v060`, `frontier18-rules`) | Probe all registered workspaces; hydrate only active `--workspace` (default `ws-selune`) when `/mnt/ai-scratch` is live `noswap` tmpfs and v0.3 cutover is inactive; issue one lead recall lease after checks pass | Active workspace blocking; inactive workspaces advisory |
| DBOS | `~/.local/share/dreamscape/dbos/{workflows,agenda,agenda-state}.sqlite` | Observe-only: record `systemctl --user is-active agenda-dbos.service` and run read-only SQLite probes on existing files only (omit `dbos agenda status` on RC3, where `bin/selune` supports `dbos plan` only and mutating wrappers can call `MkdirAll`) | Non-blocking (loss degrades replay reuse only) |
| Cells | `$CELLS_ROOT/registry.db` | Two-phase: pre-init probe on resume; post-`create-batch` `quick_check` plus `fleet_live_check.sh --registry` | Blocking after `init-hub` |

## 3. Hydration, leases, and v0.3 cutover rules

1. **Check cutover marker first:** test for `"$DREAMSCAPE_STATE_DIR/format_version.v030.marker"`. If active, skip legacy `context hydrate` and `context recall --issue-lease`, report `cutover=v030-active`, and do not confuse exit `3`/`5` denials with a missing mount.
2. **Order is fixed:** verify source DBs -> verify `noswap` mount -> budget local SSD staging space (must not breach `/` 50 GiB floor) -> `context hydrate --workspace "$WS" --mount /mnt/ai-scratch` -> verify `0700`/`0400` projection -> `context recall --workspace "$WS" --budget 8192 --issue-lease --session "$SID"`.
3. **One lead lease only:** bootstrap issues only the lead session lease. Each worker session issues its own lease upon staggered start (or consumes distilled facts + record IDs placed in its brief by the coordinator).
4. **Token accounting flag:** pass `--observed-tokens N` on consuming commands (`flush`, `worktree commit`, `purge`), not on `context recall`.
5. **No auto-repair:** bootstrap never runs `VACUUM`, WAL checkpointing, or schema creation on missing or corrupt databases. Report `failed` or `unknown` and stop for owner action.
