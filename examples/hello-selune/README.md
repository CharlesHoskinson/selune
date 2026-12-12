# `hello-selune`: 60-second guided starter

A self-contained MoonBit 1.0 RC1 starter that runs Selûne's core workflow in under 60 seconds:

- Checked MoonBit implementation (`counter.mbt`): a bounded escrow counter and an atomic transfer step with overflow-free 64-bit arithmetic and no external dependencies.
- Formal `moon prove` contracts (`counter_spec.mbtp` + `moon.pkg` `proof_enabled = true`): SMT-verified bounds and conservation invariants under both the default `prelude_proof` and `prelude_proof_machine_int`.
- Multi-target whitebox tests (`counter_wbtest.mbt`): pass on `wasm`, `native`, and `js` with `--deny-warn`.
- Typed MARS obligations (`obligations.mars`, a `mars 1.0` module): machine-checked obligation signatures validated by the native MoonBit MARS compiler (`mars1 1.1.0`, accepts `mars 1.0` and `mars 1.1`; `./bin/selune mars`).

## Run in 60 seconds

From the repository root (or using `./bin/selune hello`):

```bash
export PATH="$HOME/.moon/bin:$HOME/.local/bin:$PATH"
export LC_ALL=C TZ=UTC

# 1. Type-check and test across all three MoonBit targets
(cd examples/hello-selune && moon check --deny-warn)
(cd examples/hello-selune && moon test --deny-warn --target wasm)
(cd examples/hello-selune && moon test --deny-warn --target native)
(cd examples/hello-selune && moon test --deny-warn --target js)

# 2. Discharge formal bounds & conservation proofs via moon prove (Why3 + Z3/CVC5)
(cd examples/hello-selune && moon prove)

# 3. Validate MARS formal obligations (native MoonBit libs/mars compiler, mars1 1.1.0)
./bin/selune mars check examples/hello-selune/obligations.mars --fresh
```

## Files

| File | Role |
|---|---|
| `moon.mod` | Self-contained MoonBit 1.0 RC1 module manifest (`selune/hello_selune`) |
| `moon.pkg` | Package manifest enabling `proof_enabled = true` |
| `counter_spec.mbtp` | Formal predicates (`add_in_range`, `valid_bounds`, `can_deposit`, `can_withdraw`, `conserves_total`) |
| `counter.mbt` | Proved checked arithmetic, bounded deposit/withdraw/transfer, and immutable `EscrowCounter` |
| `counter_wbtest.mbt` | Unit tests covering happy paths, `Int64.max_value` boundaries, overdrafts, and conservation |
| `obligations.mars` | Valid `mars 1.0` obligation module (`HelloSelune`) |
