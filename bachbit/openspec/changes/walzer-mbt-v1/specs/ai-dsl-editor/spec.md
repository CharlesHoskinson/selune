# AI First Music DSL and Live Diagnostics

## ADDED Requirements

### Requirement: WM-019 Fuel Bounded Zero Eval DSL Compilation

When the music DSL compiler evaluates untrusted .wzr source code, the DSL compiler shall compile tracks into a Score v3 IR within its deterministic fuel budget without invoking dynamic host code evaluation.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** multi-track .wzr song source with labels, mini-notation, chords, intensity layers, and effects
- **WHEN** the pure-MoonBit lexer, lossless CST parser, and fuel-bounded evaluator compile the source
- **THEN** compilation produces a validated Score v3 IR with source-span mappings and zero dynamic eval

#### Scenario: Negative control

- **GIVEN** an adversarial .wzr script triggers excessive repetition exceeding the fuel ceiling
- **WHEN** the evaluator decrements fuel on each evaluation step
- **THEN** the evaluator halts cleanly with a structured FuelExhausted diagnostic

### Requirement: WM-020 Structured Diagnostics and Last Valid Score Retention

If a live-edited .wzr buffer contains a syntax error or unknown control name, then the DSL diagnostic engine shall emit structured multi-span diagnostics with canonical error codes and retain the last valid sounding score.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** an active live session holding a valid compiled score followed by an edited buffer with a typo control
- **WHEN** the live compiler evaluates the broken buffer and queries the active score
- **THEN** structured diagnostics include exact byte spans, canonical code, and suggested edit while the active score remains unchanged

#### Scenario: Negative control

- **GIVEN** a broken edit is allowed to clear the live score slot
- **WHEN** the live-session test checks active generation after a syntax error
- **THEN** a cleared score fails the retention assertion

