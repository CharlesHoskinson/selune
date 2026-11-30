# Categorical cryptography, Midnight ContractDSL, and Linear Leios

## Source lineage

Pooya Farshim, Martti Karvonen, Andre Knispel, Markulf Kohlweiss, and Philip Wadler give a categorical formulation of secure emulation for static UC systems. Definition III.4 quantifies over an adversary and calls for a simulator on the ideal interface. Theorems III.11 and III.12 establish secure composition under the paper's setup. [UC, Categorically, pp. 7–8](https://arxiv.org/pdf/2608.04521v1#page=7)

The Input Output `categorical-crypto` Agda library develops a locally graded formulation and general machine constructions. An adversarial interface is a grade. The environment determines the observation relation. `Abstract2` closes observation under prefix contexts and gives an explicit premise for identifying this relation with the environment kernel. Parallel and feedback extensions have their own compatibility laws. The generic Mealy machine layer specifies explicit state and a step morphism. [Abstract UC layer](https://github.com/input-output-hk/categorical-crypto/blob/8c0197db8130d711406fe59926d00af2e4f49669/README.md#2-abstract-uc-layer-srccategoricalcrypto), [Abstract2](https://github.com/input-output-hk/categorical-crypto/blob/8c0197db8130d711406fe59926d00af2e4f49669/src/CategoricalCrypto/Abstract2.agda#L39-L62), [Machine Core](https://github.com/input-output-hk/categorical-crypto/blob/8c0197db8130d711406fe59926d00af2e4f49669/src/CategoricalCrypto/Machines/Core.agda#L57-L67)

Midnight's ContractDSL uses a typed program of ledger effects, assertions, publications, and deferred time conditions. Its evaluator returns a value, working state, and journal on success. A transaction records the input, evaluation view, and successful evaluation witness. Admission checks the target and replays recorded results and time conditions against the current state. The rejection theorem preserves the admitted state. [Program](https://github.com/input-output-hk/arc-passport-formal-spec/blob/ee3f03062c8a455bc321c4a3518380b642152237/src/Midnight/ContractDSL/Program.agda#L36-L104), [Contract admission](https://github.com/input-output-hk/arc-passport-formal-spec/blob/ee3f03062c8a455bc321c4a3518380b642152237/src/Midnight/ContractDSL/Contract.agda#L18-L61), [AdmissionProperties](https://github.com/input-output-hk/arc-passport-formal-spec/blob/ee3f03062c8a455bc321c4a3518380b642152237/src/Midnight/ContractDSL/AdmissionProperties.agda#L40-L58)

The separate observed evaluator can record attempts before abort. `Lifecycle` attaches each history to a deployment witness and labels runtime calls with their outcomes. Passport instantiates the lifecycle with `Account.Transition`. Its proof report distinguishes local results from the top-level security promises and records open correspondence obligations. [ObservedExecution](https://github.com/input-output-hk/arc-passport-formal-spec/blob/ee3f03062c8a455bc321c4a3518380b642152237/src/Midnight/ContractDSL/ObservedExecution.agda#L16-L57), [Lifecycle](https://github.com/input-output-hk/arc-passport-formal-spec/blob/ee3f03062c8a455bc321c4a3518380b642152237/src/Midnight/ContractDSL/Lifecycle.agda#L13-L48), [Passport instantiation](https://github.com/input-output-hk/arc-passport-formal-spec/blob/ee3f03062c8a455bc321c4a3518380b642152237/src/Passport/AccountLifecycle.agda#L61-L90), [Proof status](https://github.com/input-output-hk/arc-passport-formal-spec/blob/ee3f03062c8a455bc321c4a3518380b642152237/docs/proof-status-report.md)

`PrivacyReplacement` fixes the simulator at the resource boundary before choosing either challenge context. Its two-world transfer combines the simulation in each world with a separate ideal-world privacy premise. The closed-observer form also requires admissible environments to stay closed under simulator-induced regrading. Passport pins `categorical-crypto` at `dc8633866a5ccba9cc27d640c3a8bf4a47295647`. [PrivacyReplacement](https://github.com/input-output-hk/arc-passport-formal-spec/blob/ee3f03062c8a455bc321c4a3518380b642152237/src/Midnight/ContractDSL/PrivacyReplacement.agda#L31-L88), [Passport dependency lock](https://github.com/input-output-hk/arc-passport-formal-spec/blob/ee3f03062c8a455bc321c4a3518380b642152237/flake.lock)

Linear Leios instantiates `CategoricalCrypto.Machine.Trace` with a step checker for an action, input, and current state. The generic verifier checks expected output through a separate observation interface. Its decision procedure requires refutations for errors and a condition that a hint determines the output and target state. The operational verifier accepts simulator or node traces. Leios pins `categorical-crypto` at `df0bdd55ba5ec5f7a32479dbd41714ff22944409`. [Generic trace verifier](https://github.com/input-output-hk/categorical-crypto/blob/df0bdd55ba5ec5f7a32479dbd41714ff22944409/src/CategoricalCrypto/Machine/Trace.agda#L71-L117), [Leios adapter](https://github.com/input-output-hk/ouroboros-leios-formal-spec/blob/1eb399ff4e1525860b9a27309c5090790b9abfc3/formal-spec/Leios/Linear/Trace/Verifier.lagda.md#L400-L429), [Leios dependency pin](https://github.com/input-output-hk/ouroboros-leios-formal-spec/blob/1eb399ff4e1525860b9a27309c5090790b9abfc3/flake.nix#L12), [Operational verifier](https://github.com/input-output-hk/ouroboros-leios/blob/9ab18f6051f973af4b947915acb95a8f3160cbd8/leios-trace-verifier/ReadMe.md)

## Selûne design consequences

### ALG-006 Interpreted protocol semantics

Give the checked description an explicit interpretation. Its contract identifies the state, typed primitive results, effects, failure behavior, and supported composition operators. Model projections and implementations use a stated correspondence over that interpretation. Shared state, coupled randomness, and feedback require the declared profile laws before they support rewrites.

### ALG-007 Current-view admission

Keep the deterministic evaluator separate from admission. Bind the prepared journal to its description and original view. Validate its operation results and deferred conditions against the authoritative view, or re-evaluate there. Provider work remains subject to its own request identity and recovery policy.

### ALG-008 Trace conformance

Start trace checking from an authorized initialization witness or verified checkpoint derived from it. Validate typed inputs, rule labels, state transitions, and declared outputs. For supported fragments, establish soundness of an accepted trace separately from completeness of the checker. Report unsupported or insufficient evidence as such.

### ALG-009 Claim-scoped observations

Define the allowed observations for each claim independently of the durable commit journal. Include claim-relevant outcomes and effects from accepted, rejected, and unresolved attempts. The disclosure policy governs which observers can receive each field. Compare joint histories when observations depend on earlier steps.

### ALG-010 Contextual replacement and security claims

Record the admitted contexts and observations, adversarial interfaces, resource assumptions, and equivalence or bound. A proposed real-to-ideal replacement needs a simulator under that profile. A privacy transfer also needs the ideal privacy statement under the regraded observer or the appropriate closure premise. A finite conformance result serves as evidence for its own trace statement.

The Agda results justify the shape of these requirements. Selûne's MoonBit, Quint, and Lean bindings need their own correspondence and proof evidence. The release starts with bounded interpretations for its existing execution profiles.
