# Update program: specification

## Why

The lag table dated 2026-12-11 shows most pinned tools behind upstream, several tools with no pin, and separate lockfiles outside `toolchain.lock`. No gate fails on that lag, so an old tool can stay in place with no dated, evidenced reason. This change specifies an update program in which lag is reported, a candidate is vetted beside the installed tool, a pin changes only from a bound vet receipt, and any decision to stay behind is a dated hold with a recheck date.

## What changes

- Add five verbs to a proposed `./bin/selune update` command: `scan`, `candidate`, `vet`, `pin` and `hold`, plus a `freshness` gate (UPD-001 to UPD-010).
- `scan` is read-only. It reports pinned, installed and upstream versions, lag state, unpinned tools and separate lockfiles.
- `candidate` installs side by side under `~/.cache/selune-candidates/<tool>-<version>/`. It never replaces a tool on PATH.
- `vet` runs the repository gates and every in-scope negative control against the candidate through an explicit overlay lock. It does not change `toolchain.lock`.
- `pin` changes `toolchain.lock` only from a vet receipt bound to the current git tree and the candidate digest. The pin lists every receipt that the new ToolchainDigest makes historical.
- `hold` records a dated hold with reason, evidence reference and recheck date. An expired hold is not live.
- The freshness gate fails when a pin lags upstream past its budget and has no live hold.

| Capability | EARS id range | Delivery |
| --- | --- | --- |
| update-program | UPD-001 to UPD-010 | Specification only in this change; implementation is a later change |

## Confirmed values

| Value | Value | Status |
| --- | --- | --- |
| Freshness budget | 30 days | owner ruling 2026-12-11 |
| Minimum release age | 7 days | owner ruling 2026-12-11 |

UPD-004 and UPD-010 name these values with that ruling.

## Scope

This change covers tools named in `toolchain.lock`, tools with no pin that the doctor or docs name, and the separate lockfiles listed in the lag table. It covers the `ToolchainDigest` rule already in `toolchain.lock`: `tc:sha256:` plus the sha256 of the exact lock bytes.

## Non-goals

- No implementation, no pin change and no tool install in this change.
- No change to `toolchain.lock`, `scripts/doctor.sh` or any existing gate.
- No MARS row in this change. Rows are added when an implementation exists to bind.
- No weakening of any existing gate, test or negative control.

## Impact

Affected, when implemented: `bin/selune` (new `update` subcommand), `toolchain.lock` (changed only by `pin`), receipts that carry a ToolchainDigest, and a hold record file named in the design. Until implementation, every `check` in `requirements.json` is NEEDS-RUN.
