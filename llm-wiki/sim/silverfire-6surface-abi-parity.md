---
id: silverfire-6surface-abi-parity
root_cause: Hand-maintaining Silverfire wire opcodes, limits, error codes, and READY handshake digests across 6 language surfaces allows bindings and C FFI clients to silently drift out of sync with selune_mcw
opened: 2026-12-01
aliases: 
---
# silverfire-6surface-abi-parity

Evidence: docs/warden/WARDEN-LOG.md:39-42,51,555-558,843-852,868-878 (SIM-4 and SIM-7; Tick 26 caught bindings/ts omitting SF_MAX_BATCH_ITEMS=65536 and Ticks 45 to 46 caught Round-2 regression R2-01 where ffi/c/src/silverfire_client.c failed live selune_mcw handshake with SF_ERR_HANDSHAKE_MISMATCH)

## A1 | date=2026-12-01 | audit=warden-ticks-0-81-process-audit | lane=silverfire-abi | model=selune-maintainer | state=proposed | recorded=2026-12-01T16:01 | written_at=2026-12-01T16:01 | commit=220af05
- edit: Maintain one canonical Silverfire ABI manifest checked across libs/silverfire_mt, ffi/c/include/silverfire.h, and bindings/{cpp,rust,haskell,ts}, paired with a mandatory live SELUNE_MCW_BIN handshake smoke gate whenever wire headers or READY fields change
- why: Generating or parity-checking all 6 surfaces from one ABI table and executing live worker handshake tests before commit eliminates cross-surface constant omissions and handshake regressions
- predict: silverfire_abi_parity_failures == 0
- observed: (pending)
- window: 24h
- owner: cleanup-wave-cell01-08
- due: 2026-12-04T16:00
