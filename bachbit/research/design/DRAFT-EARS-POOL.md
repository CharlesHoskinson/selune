# Wave 1 Draft EARS Pool (from W1-01..W1-12)


## W1-01 — Rational Time, Pattern Algebra & Mini-Notation

- **REQ-TIME-001**: When the rational time kernel evaluates floor or cycle position for any normalized rational number, the rational time kernel shall return an exact integer quotient satisfying zero less than or equal to cycle position strictly less than one without floating-point rounding.
- **REQ-TIME-002**: If an arithmetic operation on small rational integers exceeds signed sixty-four-bit bounds, then the rational time kernel shall promote both numerator and denominator to arbitrary-precision integers and return the exact reduced fraction.
- **REQ-PAT-001**: When the pattern evaluator queries any discrete pattern over a valid time span, the pattern evaluator shall return only haps whose active part span is contained within both the query span and the hap whole span.
- **REQ-PAT-002**: When the pattern evaluator splits a query span at arbitrary rational cut points and queries a pure pattern on each sub-span, the pattern evaluator shall emit the identical multiset of onset haps as querying the unsplit span.
- **REQ-EUCLID-001**: When the Euclidean rhythm engine computes a pulse bit for valid pulse count, step count, and step index, the Euclidean rhythm engine shall return the exact bit produced by Bjorklund pairing in logarithmic time without heap allocation.
- **REQ-MINI-001**: If a mini-notation input specifies a numeric range, replication count, nesting depth, or non-positive step weight violating parser resource bounds, then the mini-notation parser shall reject the input with a typed diagnostic error naming the offending source position.

## W1-02 — Harmony, Voice Leading, Microtonality & Generative Composition

1. **REQ-W2-HARM-01 (Scala Parser Validation):** If a Scala `.scl` or `.kbm` input contains a negative ratio, a malformed pitch entry, or an unmapped reference MIDI key, then the `walzer/tuning` parser shall return a typed `TuningError` without modifying any active `TuningTable`.
2. **REQ-W2-HARM-02 (Microtonal Table Determinism):** When `TuningTable::freq_hz(midi)` is queried for any MIDI key in `-256..<=255`, the `walzer/tuning` engine shall return a strictly positive frequency matching formal-octave extension from the `.kbm` reference pitch within `1e-9` relative error across all supported targets.
3. **REQ-W2-HARM-03 (Optimal Voice Leading):** When `voice_progression(chords, config)` evaluates a chord sequence with register bounds and low-interval limits, the `walzer/voicing` solver shall return a deterministic sequence of strictly ascending voicings that minimizes cumulative Tymoczko orbifold distance plus configured contrapuntal penalties.
4. **REQ-W2-HARM-04 (Neo-Riemannian Involution):** When any basic Neo-Riemannian transformation (`P`, `L`, or `R`) is applied twice consecutively to a major or minor triad, the `walzer/harmony` transformer shall return the original triad pitch-class set and mode unchanged.
5. **REQ-W2-HARM-05 (Stateless Rational RNG Purity):** When any stochastic signal or permutation is evaluated at a canonical rational `Time` under an explicit `EvalCtx`, the `walzer/gen` evaluator shall return bit-identical output independent of query-window splitting, evaluation order, or concurrent contexts.
6. **REQ-W2-HARM-06 (Constrained Generative Composition):** When `generate_constrained(model, constraints, tension_target, ctx)` runs on a finite-state harmonic Markov model with unary, terminal, and Spiral Array tension objectives, the `walzer/gen` engine shall return either a sequence satisfying every hard constraint or an explicit `GenError::Infeasible` error.

## W1-03 — Score IR v3, Adaptive Game Music & In-Place Hot-Swap Transitions

- **`SIR-001` (Handover Partition Exactness):** When the score scheduler crosses a quantized hot-swap boundary frame, the in-place hot-swap engine shall dispatch every event of the active generation before the boundary and every event of the replacement generation at or after the boundary with zero dropped or duplicated events.
- **`SIR-002` (Audio-Thread Zero Allocation):** While the audio engine renders an output block, the real-time render loop shall perform zero heap allocations and zero deallocations on the audio thread.
- **`SIR-003` (Persistent Orbit Tail Preservation):** When the in-place hot-swap engine commits a score patch with an unchanged orbit configuration hash, the in-place hot-swap engine shall preserve that orbit's live delay and reverb tail buffers across the generation switch.
- **`SIR-004` (Deterministic Transition Rule Selection):** When an adaptive state change matches multiple transition rules at a quantization point, the adaptive transition planner shall select the unique matching rule with the lowest numeric priority index.
- **`SIR-005` (Stinger Pickup Apex Synchronization):** When a game trigger activates a quantized stinger with a positive pickup duration, the adaptive stinger scheduler shall schedule the stinger pre-entry onset at the earliest reachable quantization boundary minus the pickup duration.
- **`SIR-006` (Score IR v3 Validation Refusal):** If a Score IR v3 payload contains a non-finite automation breakpoint or non-monotonic curve timestamps, then the Score IR v3 validator shall reject the payload with a typed validation error.

## W1-04 — Anti-Aliased Oscillators, Wavetable, TZFM & Additive Synthesis

1. **W2-SYNTH-001 (Signed TZFM Discontinuity):** When a band-limited oscillator advances with a negative phase increment during through-zero frequency modulation, the oscillator engine shall apply sign-inverted discontinuity correction across the wrapped phase transition.
2. **W2-SYNTH-002 (Octave-Mipmapped Wavetable):** While rendering a mipmapped wavetable voice at fundamental frequency f0, the wavetable synthesizer shall select and crossfade octave-band-limited subtables whose harmonic content terminates below half the sample rate.
3. **W2-SYNTH-003 (ADAA Ill-Conditioning Guard):** If consecutive waveshaper inputs satisfy |x_n - x_{n-1}| < eps_adaa, then the ADAA waveshaper shall evaluate the analytical midpoint limit f((x_n + x_{n-1}) / 2) without dividing by the sample difference.
4. **W2-SYNTH-004 (JP-8000 Supersaw Detune):** When a supersaw voice is configured in JP-8000 mode, the unison synthesizer shall compute the seven oscillator frequencies from the asymmetric Szabo offset table scaled by the eleventh-order detune polynomial.
5. **W2-SYNTH-005 (MPE Per-Note Routing):** When an active MPE member channel receives a per-note Pitch Bend, CC74, or Channel Pressure message, the MPE voice router shall update only that member channel's active voice modulation state.
6. **W2-SYNTH-006 (Real-Time Finite Zero-Alloc Render):** While rendering any audio block of active synthesis voices, the synthesis engine shall emit exclusively finite IEEE-754 samples without performing heap allocations.

## W1-05 — Physical Modeling, Granular, Modal & Procedural Drum Synthesis

- **PM-01:** While the waveguide synthesizer processes a feedback loop block, the waveguide synthesizer shall maintain a per-frequency damping loop magnitude of at most 1.0.
- **PM-02:** When the waveguide synthesizer computes a fractional delay from a target pitch and sample rate, the waveguide synthesizer shall partition the delay into an integer ring-buffer offset and a Thiran allpass delay within [0.1, 1.1] samples.
- **PM-03:** When the modal resonator bank instantiates or retunes modes for a voice, the modal resonator bank shall clamp every mode pole radius strictly below 1.0.
- **PM-04:** While the granular synthesizer renders an audio block, the granular synthesizer shall operate exclusively within its pre-allocated grain pool without heap allocation.
- **PM-05:** When the WSOLA time-scale modifier selects the next analysis frame offset, the WSOLA time-scale modifier shall constrain the lag adjustment to the bounded tolerance window [-delta_max, +delta_max] samples around the nominal analysis hop.
- **PM-06:** When a procedural drum voice receives a retrigger while prior energy remains, the procedural drum synthesizer shall inject the shaped trigger pulse into the existing resonator filter state without zeroing resonator memory.

## W1-06 — Zero-Delay Feedback (ZDF) Filters & Nonlinear Analog Modeling

1. **REQ-ZDF-001 (Unwanted behavior):** If a filter input sample or modulation value is non-finite, then the filter engine shall substitute a finite clamped default before updating integrator state.
2. **REQ-ZDF-002 (Event-driven):** When a filter processing block completes, the filter engine shall flush every internal integrator state variable with magnitude below `1.0e-18` to exact `0.0`.
3. **REQ-ZDF-003 (State-driven):** While audio-rate cutoff modulation is active, the ZDF filter kernel shall update trapezoidal coefficients per sample with peak output magnitude remaining below `4.0` for unit-amplitude inputs.
4. **REQ-ZDF-004 (State-driven):** While the nonlinear 4-pole transistor ladder operates at self-oscillating feedback (`k >= 4.0`) with zero external input after impulse excitation, the ladder filter shall sustain a bounded oscillation whose peak magnitude stays within `[0.1, 2.0]`.
5. **REQ-ZDF-005 (Ubiquitous):** The ZDF DC blocker shall attenuate 0 Hz steady-state input by at least `80 dB` while maintaining magnitude gain not exceeding `1.0` at every frequency up to Nyquist.
6. **REQ-ZDF-006 (Event-driven):** When the active vowel preset or formant-shift ratio changes during an active voice, the TPT formant bank shall interpolate formant center frequencies and bandwidths across samples without generating transient peaks exceeding `6 dB` above the target steady-state formant gain.

## W1-07 — Spatial FX, FDN Reverb, Partitioned Convolution & Mastering Dynamics

   While the FDN reverberator operates in active decay mode with finite RT60 parameters, the FDN reverberator shall produce strictly finite, asymptotically decaying output energy governed by an orthogonal mixing matrix with per-line loop gain below unity.
   When the partitioned convolver processes a 128-frame input block against any loaded impulse response up to 10.0 seconds, the partitioned convolver shall output zero-latency linear convolution matching direct time-domain convolution within 1e-6 peak absolute error.
   When an impulse response replacement is committed during playback, the partitioned convolver shall crossfade each active convolution tier over one block duration with zero audio-thread heap allocations.
   When consecutive input sample differences fall below the numerical tolerance during ADAA waveshaping, the ADAA waveshaper shall evaluate the midpoint fallback nonlinearity to produce a finite, continuous output sample.
   Where stereo modulation or Mid-Side width processing is active on an input voice, the spatial processor shall output a decorrelated stereo signal whose low-frequency side energy below the bass-anchor crossover is attenuated to mono.
   While the mastering limiter operates in true-peak brickwall mode with a configured ceiling in dBTP, the mastering limiter shall limit all stereo-linked 4x ITU-R BS.1770 reconstructed output peaks to at most the configured ceiling.

## W1-08 — Arbitrary Audio Graph DAG, Lock-Free RT Engine & Voice Allocation

1. **REQ-W2-08-01 (Cycle & Feedback Validation):** If a submitted audio graph contains a directed cycle without an explicit `Feedback(delay_frames >= 1)` edge, then the graph compiler shall reject the graph with `GraphError::ZeroDelayCycle` without modifying the active RT schedule.
2. **REQ-W2-08-02 (Buffer Non-Aliasing & Liveness):** When compiling any acyclic audio graph, the buffer allocator shall assign planar buffer indices such that no live producer output buffer is overwritten before all downstream consumers complete execution within the same block.
3. **REQ-W2-08-03 (Wait-Free Zero-Allocation RT Callback):** While rendering audio blocks in `RtEngine::process_planar`, the RT engine shall execute zero heap allocations, zero deallocations, and zero blocking lock acquisitions across both `native` and linear-memory `wasm` targets.
4. **REQ-W2-08-04 (Sample-Accurate Slicing & Block-Size Invariance):** When timestamped score or control events arrive inside a render block, the RT engine shall split processing at exact event frame offsets so rendered output remains invariant across host block sizes from 1 to 1024 frames within `1e-6` peak error.
5. **REQ-W2-08-05 (Priority-Aware Click-Free Voice Stealing):** When a note onset arrives while active voices equal `active_cap`, the voice allocator shall select a victim preferring releasing and lowest-RMS non-protected voices and fade the stolen voice over `steal_fade_frames` using the precomputed declick curve.
6. **REQ-W2-08-06 (In-Place Wait-Free Live Graph Swap):** When a new compiled audio graph arrives on the SPSC command ring, the RT engine shall migrate matching stateful nodes by `NodeKey`, crossfade changed outputs click-free, and enqueue the retired schedule descriptor onto the RT-to-control reclamation ring.

## W1-09 — MoonBit 1.0 RC1 Multi-Target Runtime (Linear WASM, JS, Native C ABI)

1. **REQ-RT-001 (Ubiquitous — Linear-Memory Wasm Zero-Alloc Render):** The linear-memory WebAssembly runtime (`rt_wasm`) shall render each audio block of up to `4096` frames directly into its fixed pre-allocated planar output slab below `heap-start-address` without invoking `memory.grow` or heap allocation.
2. **REQ-RT-002 (Event-Driven — ABI Handshake Rejection):** When a native or WebAssembly host invokes `walzer_abi_handshake` with an incompatible major ABI version, the runtime shall return `ERR_ABI_MISMATCH` without mutating engine state.
3. **REQ-RT-003 (Ubiquitous — Native Non-Atomic RC Thread Isolation):** The native C ABI bridge (`c_abi`) shall restrict all MoonBit heap allocations and `moonbit_incref`/`moonbit_decref` operations exclusively to the owning audio thread while transferring cross-thread events and sample pools through C11 atomic lock-free structures.
4. **REQ-RT-004 (Event-Driven — Sample-Accurate Live MIDI Ingestion):** When a `MIDIInput` message arrives in the Web MIDI worker or native MIDI callback, the runtime host shall map its timestamp into a bounded `[0, frames - 1]` sample offset inside the wait-free SPSC event ring before the next render quantum.
5. **REQ-RT-005 (State-Driven — Cross-Origin Isolation Transport Selection):** While the browser execution context is not cross-origin isolated (`SharedArrayBuffer` unavailable), the JavaScript host shell (`web_host`) shall route real-time control and MIDI event batches to the `AudioWorkletProcessor` via transferable `MessagePort` buffers without failing playback.
6. **REQ-RT-006 (Unwanted Behavior — Malformed Codec & Bounds Defense):** If a WAV, FLAC, SMF, or binary `WZR2` input payload contains truncated chunks, invalid channel counts, or out-of-range block sizes, then the decoder shall return a typed error status and leave active audio output silent or unaltered without trapping.

## W1-10 — AI-First Music DSL, Ergonomics, Live Coding & Interactive Editor

- **W1-10-REQ-01:** The Walzer DSL compiler shall evaluate untrusted music source code inside a fuel-bounded pure MoonBit interpreter without invoking dynamic host code evaluation.
- **W1-10-REQ-02:** When a user or agent submits a music source buffer containing syntax or domain errors, the Walzer diagnostic engine shall return structured multi-span diagnostics with canonical error codes and applicability-tagged text edits.
- **W1-10-REQ-03:** While live playback is active and a newer source edit fails compilation, the Walzer live runtime shall retain the last valid sounding score without interrupting audio output.
- **W1-10-REQ-04:** When a timeline clip drag or inline control widget emits a parameter update on an editable track, the Walzer bidirectional lens engine shall emit a minimal undo-atomic text edit that preserves comments and unrelated syntax.
- **W1-10-REQ-05:** When the editor applies a text edit during playback, the Walzer live span mapper shall project every active source span through the edit changeset into either its monotonic shifted range or an invalidated state.
- **W1-10-REQ-06:** If an AI agent submits a score mutation whose document revision digest does not match the current buffer, then the Walzer MCP bridge shall reject the mutation with a stale-revision diagnostic.

## W1-11 — Sample Engine, SoundFonts, Lossless Codecs & Zero-Dep Synthesis Fallbacks

1. **REQ-W11-01 (Codec Integrity):** If a FLAC stream fails frame CRC-8 verification, frame CRC-16 verification, non-zero STREAMINFO MD5 verification, or RFC 9639 partition-order divisibility bounds, then the codec package shall reject the stream with a typed `CodecError` without emitting PCM frames.
2. **REQ-W11-02 (Multi-Axis Zone Mapping):** When a note event with MIDI pitch, velocity, and round-robin step targets a multisample instrument, the sample registry shall return every zone whose inclusive key range, velocity range, and round-robin predicate match the event together with its equal-power crossfade gain.
3. **REQ-W11-03 (Anti-Aliased Loop-Wrapped Resampling):** While a sample voice plays at a playback ratio greater than `1.0` or crosses a sustain loop boundary, the resampler shall evaluate a bandlimited windowed-sinc kernel with cutoff scaled to the output Nyquist frequency and tap indices wrapped modulo the loop span.
4. **REQ-W11-04 (Zero-Dep Procedural Fallback):** If a resolved sample asset is unavailable, unloaded, or exceeds the score sample budget, then the fallback synthesizer shall substitute a deterministic class-matched zero-dependency procedural voice for that event instead of dropping the event or emitting an unshaped sine wave.
5. **REQ-W11-05 (BS.1770-4 Loudness & True-Peak Metering):** When an audio stream completes ingestion into the loudness meter, the meter package shall report integrated LUFS gated at `-70.0` LUFS absolute and `-10.0` LU relative thresholds alongside 4x oversampled true peak in dBTP within `0.1` LU of EBU Tech 3341 reference vectors.
6. **REQ-W11-06 (Unverified License Cache Isolation):** While an asset carries an unverified or opt-in license classification, the asset loader shall request its bytes with no-store semantics and exclude the asset from persistent cache storage.

## W1-12 — Formal Verification, DSP Safety Proofs, Golden Parity & Audio QA

   The Walzer master output stage shall emit finite samples with magnitude at most the configured ceiling and zero subnormal values on every rendered frame.
   When the Walzer pattern engine evaluates a rational cycle position, the Walzer rational kernel shall return a coprime fraction with a strictly positive denominator and exact Euclidean floor without integer wraparound.
   While the Walzer orbit delay line processes audio frames, the Walzer delay kernel shall confine every circular read and write index strictly below the preallocated buffer capacity.
   If an edge insertion introduces a directed cycle between audio nodes, then the Walzer audio graph compiler shall reject the edge insertion and preserve the previous acyclic schedule.
   When a note onset reaches maxPolyphony, the Walzer voice allocator shall initiate a fade-out on the oldest non-fading voice and keep active voices at or below maxPolyphony plus the fade reserve.
   When a live score hot-swap commits for a playing engine, the Walzer transport coordinator shall switch event scheduling to the new generation at the next cycle boundary without double-triggering events or dropping frames.
