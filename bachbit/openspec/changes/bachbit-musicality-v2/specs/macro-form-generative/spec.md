# Macro-Form and Generative Engines

## ADDED Requirements

### Requirement: BB2-007 Narrative Form Wundt Novelty and Golden Climax

When the narrative form planner compiles a multi-minute Sonata, Rondo, Theme and Variations, Passacaglia, or Through-Composed blueprint into GTTM prolongational phrases, the narrative form planner shall place the primary climax inside the golden-ratio band preceded by a contrastive breath, keep rolling novelty within the Berlyne Wundt window, and contrast antecedent and consequent phrase cadences.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** a `NarrativeFormPlanner` request spanning `64..160` bars (`>= 120 s`) with `MacroFormKind::Sonata` or `Rondo(episodes=2)` and Caplin `Sentence` / `Period` phrase archetypes
- **WHEN** the form planner and `MotivicPhraseEngine` synthesize `ProlongNode` trees, motivic continuations, and hypermetric velocity curves
- **THEN** the global tension peak lands inside `[0.55, 0.72]` of total duration (`phi ~ 0.618`) with `pre_arrival_breath_beats >= 0.5`, rolling 4-bar Jaccard novelty stays inside `[0.22, 0.55]` (targeting `~0.382`), `Period` phrases contrast `HalfCadence` against `PerfectAuth` or `Deceptive`, and `Sentence` continuations exhibit `>= 1.5x` fragmentation or harmonic-rhythm acceleration

#### Scenario: Negative control

- **GIVEN** a flat 16-bar rectangular `.during(a, b)` loop stack with verbatim 4-bar clones (`N < 0.05`), zero pre-climax breath, and an outro louder than its climax
- **WHEN** the form planner invariants and Quint mutant checks evaluate the plan
- **THEN** the loop-trap and inverted-outro mutants violate the Wundt novelty and golden-climax invariants (`failed` / `counterexample`)

### Requirement: BB2-008 Bark Orchestration and Eno Adaptive Director

When the algorithmic orchestrator and adaptive director schedule concurrent instrument layers, coprime ambient loops, and section transitions, the algorithmic orchestrator and adaptive director shall enforce Bark-band register partitioning, traverse contrasting texture states, maintain coprime silence duty ratios, and fire beat-quantized stinger pickups at structural boundaries.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** a multi-track arrangement assigned across Bark bands `B0..B5` (`Sub`, `Bass`, `Low-Mid`, `Core Mid`, `Presence`, `Air`) with `Klangfarbenmelodie` handoffs, pairwise coprime `CoprimeVoiceLoop` periods (`17.7, 19.7, 21.3` beats), and `@score.AdaptiveGraph` transitions
- **WHEN** the orchestrator and `EnoAdaptiveDirector` schedule active voices across multiple sections and passes
- **THEN** `B0 Sub` carries at most `1` active mono voice, `B3 Core Mid` admits at most `1` foreground spotlight plus `1` recessed support, every `CoprimeVoiceLoop` enforces `silence_duty in [0.35, 0.85]`, consecutive passes mutate via deterministic `MotivicOp` rather than repeating bit-identically, and section seams trigger quantized `Stinger` pickups landing sample-accurately on the target downbeat

#### Scenario: Negative control

- **GIVEN** an unpartitioned wall-to-wall arrangement piling five full-bandwidth voices simultaneously into `200–2000 Hz` with `silence_duty = 0.0` or an `AdaptiveGraph::empty()` stub dropping section stingers
- **WHEN** the Bark-band masking linter and adaptive director audit check the schedule
- **THEN** the linter rejects critical-band collision and zero-silence crowding defects (`failed`)

### Requirement: BB2-009 Pink Fractal Lsystem Factor Oracle and Sieves

When the generative composition engine synthesizes pink-noise fractal melodies, parametric L-systems, Factor Oracle improvisations, Xenakis sieves, or constrained Tonnetz beam paths, the generative composition engine shall conserve exact rational durations across L-system generations, bound Factor Oracle suffix invariants with anti-loop taboo masking, and maintain positive least-common-multiple sieve periods.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** a deterministic `SplitMix64` seed driving `generate_fractal_melody(alpha=1.0)`, `expand_lsystem(generations=4)` with sequential rule ratios summing to `1`, `FactorOracle::build` + `improvise(p_continuity=0.75, min_lrs=2, taboo_window=6)`, `SieveExpr` `"(3@0 & !4@0) | 7@2"`, and `beam_search_tonnetz`
- **WHEN** the generators run across `native` and `js` targets and pass `verify_kernels` checks
- **THEN** the fractal melody periodogram slope falls in `[0.70, 1.35]` with strong-beat chord tones, L-system output preserves exact total `@time.Rat` duration, every Factor Oracle state satisfies `0 <= sfx[i] < i` and `0 <= lrs[i] <= i` while respecting beat-phase and `TabooMask`, `sieve_period` returns exact `lcm = 84`, and `native`/`js` outputs are bit-identical

#### Scenario: Negative control

- **GIVEN** an L-system rule whose child rational ratios sum to `7/8 != 1`, a Factor Oracle run with `taboo_window = 0` stuck in a 2-bar jump cycle, white-noise `alpha = 0.0` control, or a sieve residue with modulus `<= 0`
- **WHEN** the generator validators and spectral/complexity controls evaluate each fault
- **THEN** invalid rule sums and non-positive sieve moduli return typed validation errors, white noise measures slope `~ 0.0` outside `[0.70, 1.35]`, and unmasked oracle loops trigger the loop-stagnation failure
