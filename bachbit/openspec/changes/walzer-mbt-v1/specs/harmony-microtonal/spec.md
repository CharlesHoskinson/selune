# Harmony Voice Leading and Microtonality

## ADDED Requirements

### Requirement: WM-003 Scala Microtonal Table Determinism

When the microtonal tuning loader parses a valid Scala scale and keyboard mapping, the tuning table shall return strictly positive frequencies in hertz for every MIDI index from 0 to 127 matching formal-octave extension within 1e-9 relative error.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** standard 12-EDO, 19-EDO, and 5-limit just intonation Scala .scl inputs
- **WHEN** the tuning loader builds a 512-entry lookup table and queries frequencies across MIDI 0..127
- **THEN** every queried frequency is strictly positive and matches analytical formal-octave ratios within 1e-9

#### Scenario: Negative control

- **GIVEN** a malformed Scala input contains a zero ratio, negative cent count, or invalid note count
- **WHEN** the tuning loader validates the input stream
- **THEN** the loader returns a typed TuningError and leaves any existing table unchanged

### Requirement: WM-004 Neo Riemannian Involution and Voice Leading

When the harmony engine applies any basic Neo-Riemannian transformation twice consecutively to a major or minor triad, the harmony engine shall return the original triad pitch-class set and mode unchanged.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** all 24 major and minor triads and a 4-chord progression under Viterbi voice leading
- **WHEN** the harmony engine applies P, L, and R twice each and solves minimum-distance voice leading
- **THEN** each doubled transformation equals the identity triad and voiced chords remain strictly ascending within register bounds

#### Scenario: Negative control

- **GIVEN** a broken transformation mutates mode parity or drops a chord tone on the second step
- **WHEN** the involution check compares the round-tripped triad against the input triad
- **THEN** the negative control fails with a pitch-class mismatch

