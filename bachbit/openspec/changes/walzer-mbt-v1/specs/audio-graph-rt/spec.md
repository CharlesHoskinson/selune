# Audio Graph DAG and Voice Allocation

## ADDED Requirements

### Requirement: WM-015 Audio Graph Zero Delay Cycle Rejection

If an audio graph submission introduces a directed cycle without an explicit positive-delay feedback edge, then the audio graph compiler shall reject the submission with GraphError::ZeroDelayCycle and preserve the previous valid schedule.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** an acyclic synth-to-filter-to-orbit-to-master graph and a candidate cyclic mutation A -> B -> A
- **WHEN** the graph compiler validates topological order and liveness buffer coloring
- **THEN** the acyclic graph compiles with non-aliasing live buffers and the cyclic mutation returns ZeroDelayCycle leaving the active schedule intact

#### Scenario: Negative control

- **GIVEN** a defective compiler accepts a zero-delay directed cycle into the active schedule
- **WHEN** the cycle test and Quint mutant check inspect graph_acyclic
- **THEN** the cyclic acceptance violates inv_dag_acyclic

### Requirement: WM-016 Bounded Polyphony and Block Size Invariance

When note onsets saturate configured maximum polyphony or arrive mid-block, the audio voice scheduler shall keep active plus fading voices within maxPolyphony plus fadeReserve and produce output invariant across block sizes from 1 to 1024 frames within 1e-5 peak error.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** a dense chord arpeggio exceeding maxPolyphony rendered at block sizes 1, 64, 128, and 512
- **WHEN** the real-time engine schedules mid-block onsets and voice steals across each block size
- **THEN** voice counts stay within maxPolyphony + fadeReserve and rendered stereo buffers match within 1e-5 peak absolute difference

#### Scenario: Negative control

- **GIVEN** an engine ignores sub-block event frame offsets and quantizes onsets to block starts
- **WHEN** the invariance test diffs block-size-1 against block-size-512 renders
- **THEN** quantized onset timing drift exceeds 1e-5 peak error and fails

