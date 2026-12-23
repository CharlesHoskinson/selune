# `silverfire-cardano` — Cardano Plutus V3 CIP-49 Haskell FFI

Safe GHC (`+RTS -N`) Foreign Function Interface to Silverfire v1.0 (`ffi/c/include/silverfire.h`).

## Design Guarantees
- **1:1 ABI Alignment:** All numeric constants (`SF_ABI_VERSION`, `sf_status_t`, `sf_verify_outcome_t`, `sf_profile_t`, `SF_CAP_*`), `Storable` struct offsets (`sf_context_config_t` = 96B, `sf_mt_pool_limits_t` = 24B, `sf_mt_verify_item_t` = 56B, `sf_mt_batch_receipt_t` = 72B, `sf_abi_layout_info_t` = 64B), and `foreign import ccall safe` signatures match `ffi/c/include/silverfire.h` verbatim.
- **Plutus V3 CIP-49 Fidelity:** Distinguishes `Cip49Valid`, `Cip49InvalidSignature` (Plutus `False`, including high-S), and `Cip49MalformedInput` (Plutus builtin evaluation error: bad lengths, non-compressed or off-curve key).
- **GHC Multi-Threaded Safety:** Every FFI call uses `ccall safe` (releasing the GHC Capability across blocking worker IPC) and pins all `ByteString` spans via `BS.useAsCStringLen` for the full duration of the C call.
- **Resource Safety:** `withContext` and `withMtPool` wrap `open`/`close` in `Control.Exception.bracket` with masked cleanup.

## Building (When GHC/Cabal & `libsilverfire` Are Installed)
```bash
# From the repository root
make -C ffi/c all
cd bindings/haskell
cabal build --extra-include-dirs="$PWD/../../ffi/c/include" --extra-lib-dirs="$PWD/../../ffi/c/build"
```
