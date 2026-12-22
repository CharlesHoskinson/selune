# Comparing the CEK evaluator with Plutus

Run from `libs/cardano_cek` with a trusted copy of
[the upstream test cases](https://github.com/IntersectMBO/plutus/tree/0485f672f6de12df4132d87779671a37a87bc1b2/plutus-conformance/test-cases/uplc).

```sh
moon run cmd/conformance --target js -- --tests /path/to/uplc --strict-budget --require --with-flat
```

The runner checks text outcomes, available FLAT pairs and the adjacent
`.budget.expected` files. BLS cases are skipped unless `--include-bls` is set.
This revision has 923 non-BLS text cases and 846 non-BLS FLAT pairs.

Only `parse_upstream_test_program`, `decode_upstream_test_program` and
`eval_upstream_test_program` select the upstream testing rules. Evaluation
uses unlimited budget and is intended for trusted fixtures. Keep ledger
validation on `decode_flat_program_strict` and `eval_program_value_for_version`.
They retain the existing Conway costs, 65,536-bit default integer bound,
UPLC version cap and builtin limits.

The public `DefaultFunction` enumeration now represents tags 101 through 105
for the test corpus. Downstream exhaustive matches must handle these five
new cases. The ledger rejects them for all currently supported versions.

To check the runner's rejection paths from the repository root, run
`scripts/test-cek-conformance.sh /absolute/path/to/conformance.exe` with the
native executable produced by `moon build --target native cmd/conformance`.
