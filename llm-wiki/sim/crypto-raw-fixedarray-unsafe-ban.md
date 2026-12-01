---
id: crypto-raw-fixedarray-unsafe-ban
root_cause: Without a static edit-time guard, low-level cryptographic modules can expose public functions accepting raw FixedArray parameters or unchecked unsafe_get/unsafe_set calls that escape until late pre-audit
opened: 2026-12-01
aliases: 
---
# crypto-raw-fixedarray-unsafe-ban

Evidence: docs/warden/WARDEN-LOG.md:141-145,163-166 (SIM-5; pre-audit CAG-02 gate caught 35 pub fn fe9_* functions in libs/crypto_field/fe9.mbt exposing raw FixedArray[UInt64] with unchecked .unsafe_get/.unsafe_set before opaque Fe9 wrapper encapsulation closed F-01)

## A1 | date=2026-12-01 | audit=warden-ticks-0-81-process-audit | lane=crypto-warden | model=selune-maintainer | state=proposed | recorded=2026-12-01T16:01 | written_at=2026-12-01T16:01 | commit=220af05
- edit: Add a permanent static libs/warden rule scanning libs/crypto_* for any pub fn accepting raw FixedArray parameters or invoking unchecked .unsafe_get or .unsafe_set outside opaque validated wrapper types
- why: Detecting raw-array public crypto APIs automatically on every Warden tick and pre-commit gate catches CAG-02 encapsulation defects at edit time rather than waiting for manual pre-audit
- predict: crypto_unsafe_pub_api_count == 0
- observed: (pending)
- window: 24h
- owner: cleanup-wave-cell01
- due: 2026-12-04T16:00
