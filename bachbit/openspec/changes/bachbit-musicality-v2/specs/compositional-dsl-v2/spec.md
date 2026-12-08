# Compositional DSL v2

## ADDED Requirements

### Requirement: BB2-015 DSL v2 Lossless CST Signals and Fuel Safety

If a BachBit DSL v2 script contains cyclic motif bindings, unknown references, invalid signal ranges, or adversarial exponential expansion bombs exceeding the configured fuel budget, then the DSL v2 compiler shall reject the offending construct with structured typed diagnostics carrying exact byte spans while preserving lossless CST roundtrip fidelity and 100 percent backwards compatibility with all valid v1 scripts.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** all 8 existing `examples/*.wzr` v1 files plus a `.wzr` v2 score using `tempo_map`, `harmony`, `motif`, `let`, `fugue`, `canon`, `section`, `arrange`, `+` / `|` combinators, OMN sticky dynamics, LilyPond postfixes/slurs/hairpins, and continuous `sine`/`perlin2`/`ramp`/`env` signal controls
- **WHEN** the zero-eval `src/dsl` pipeline parses CST, resolves topological dependencies, lowers signals to `ScoreV3::AutoCurve`, and compiles through `src/engine`
- **THEN** `cst_print(parse_cst(src).root) == src` holds byte-for-byte across all valid and malformed buffers, all 8 v1 examples compile cleanly without warnings, v2 compositions emit validated non-empty `EventV3.curves`, non-uniform gate ratios (`staccato < 0.55`, `slurred > 0.95`), and velocity dynamic range `>= 0.35`, and bidirectional lenses preserve unrelated comments and tracks

#### Scenario: Negative control

- **GIVEN** an adversarial `.wzr` v2 buffer containing a cyclic definition (`motif a = b; motif b = a`), an exponential DAG bomb (`motif m0 = m1 + m1; ...; m18 = m19 + m19`), or an unbounded trill flood exceeding `FuelMeter <= 100_000`
- **WHEN** `resolve.mbt` and `eval.mbt` compile the adversarial input
- **THEN** cyclic definitions fail with `DiagnosticCode::CyclicReference` (`W0015`) and multi-span cycle trace, exponential DAG/ornament floods halt deterministically with `FuelExhausted` without OOM or hang, and invalid signal bounds emit `W0020` (`InvalidSignalRange`) with exact `TextSpan`
