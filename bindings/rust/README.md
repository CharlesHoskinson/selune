# Silverfire for Rust

For current builds see the [Silverfire dependency guide](../../docs/SILVERFIRE-DEPENDENCIES.md). Building the worker requires Linux headers with `CLONE_AUTOREAP`. Check them with `scripts/silverfire-doctor.sh worker` from the repository root.

Use `silverfire::Silverfire` for SHA-256 and public ECDSA verification on Linux x86-64.
It supports secp256k1 CIP-49, secp256k1 Bitcoin DER and P-256 DER. A worker runs
in a separate process. A batch pool starts only when you open one.
This interface provides no signing or private key operations.

## Run the example

Use the full repository at the revision containing this adapter. The original
v1.1.0 download omits the bindings. Install Rust, a C11 compiler, GNU Make,
Bash and jq. Cargo compiles the C client under its build directory and links
it statically by default. There are no external Rust dependencies.

From the repository root, build the crypto worker with the repository's MoonBit toolchain.
Skip this step if you have a matching prebuilt worker and set `SELUNE_MCW_BIN` to its absolute path.

```bash
(cd libs/silverfire_mt_crypto && moon build --target native --release --frozen --deny-warn cmd/selune_mcw_crypto)
export SELUNE_MCW_BIN="$PWD/libs/silverfire_mt_crypto/_build/native/release/build/hoskinson/silverfire_mt_crypto/cmd/selune_mcw_crypto/selune_mcw_crypto.exe"
```

```bash
"$SELUNE_MCW_BIN" --self-check
cargo test --manifest-path bindings/rust/Cargo.toml --workspace --locked --offline
bindings/rust/conformance.sh "$SELUNE_MCW_BIN"
```

The last command checks five hashes and 38 signature vectors against the worker,
then checks batch ordering, verdicts and the receipt with two workers. The corpus
includes a 31-byte digest passed through the lower-level slice interface.

## Add the adapter to a Rust application

Adjust the path in your application's Cargo.toml.

```toml
[dependencies]
silverfire = { path = "../selune/bindings/rust/silverfire" }
```

```rust
use silverfire::{Error, Profile, Silverfire, VerifyOutcome};

fn verify_message(sf: &Silverfire, key: &[u8], message: &[u8], sig: &[u8])
    -> Result<VerifyOutcome, Error>
{
    let digest = sf.sha256(message)?;
    sf.verify(Profile::P256Der, key, &digest, sig)
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let sf = Silverfire::open(std::env::var("SELUNE_MCW_BIN")?)?;
    println!("{:02x?}", sf.sha256(b"abc")?);
    sf.close()?;
    Ok(())
}
```

Reuse the handle. Accept only `Ok(VerifyOutcome::Valid)`. Invalid signatures and
malformed inputs have distinct verdicts. A worker or transport error gives no verdict.
For batches, see [the running example](silverfire/examples/verify.rs).
Close pools before closing the handle or let Rust drop the handles.

## Worker and library configuration

Use an absolute worker path you control. By default the C client hashes the opened
executable and checks the worker's build and crypto self-test digests. To pin an
independently verified build, set `ContextConfig::expected_build_digest` and call
`Silverfire::from_config`. The client requests `--crypto-ready`. The crypto worker
must pass both the core and crypto self-tests. The core-only `selune_mcw` will fail
the default handshake.

The safe crate wraps `Context` and `MtPool` over the raw `silverfire-sys` ABI.
For a prebuilt library set `SILVERFIRE_LIB_DIR` to an absolute directory. To link
dynamically also set `SILVERFIRE_LINK_KIND=dylib` and make `libsilverfire.so.1`
available to the runtime loader.
