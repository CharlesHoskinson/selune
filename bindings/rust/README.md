# Silverfire Rust Bindings (`silverfire-sys` + `silverfire`)

- **`silverfire-sys`** (`#![no_std]`, zero external crates): exact 1:1 `#[repr(C)]` structs, frozen ABI constants, `sf_abi_layout_local()`, and all 18 `extern "C"` declarations matching `ffi/c/include/silverfire.h`, with compile-time `const` ABI and layout assertions.
- **`silverfire`**: safe RAII wrapper (`Context`, `MtPool`, `VerifyOutcome`, `Profile`, `Capabilities`, `Error`, `MtBatchReceipt`) with zero `unsafe` exposed to callers, deterministic `Drop` (`sf_mt_pool_close` always precedes `sf_context_close` via `Arc`), and `Send + Sync` grounded in the C client transport's internal synchronization and exec-isolated workers.

## Verification

Use a full checkout of the Silverfire tag. The reduced release archive omits the bindings and C client. Run these commands from the repository root on Linux x86-64.

~~~sh
make -C ffi/c all check-exports
cargo test --manifest-path bindings/rust/Cargo.toml --workspace --locked --offline
~~~

The tests call the linked C client to check the ABI version and layout. They do not start a worker. Running cryptographic operations also requires a compatible native worker.
