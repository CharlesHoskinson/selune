---
title: "Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"
arxiv_id: "2610.36151"
source_url: "https://arxiv.org/html/2610.36151v1"
captured_at: "2026-12-01T04:59:38Z"
author: "CCS: Computing methodologies Knowledge representation and reasoningCCS: Computing methodologies Multi-agent systems Hoang-Loc Cao Note: These authors contributed equally to this work. Affiliation: Uni"
fetched_via: "scrapling extract get --ai-targeted"
---

Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate
====================================================================================================

CCS: Computing methodologies Knowledge representation and reasoningCCS: Computing methodologies Multi-agent systems

Hoang-Loc Cao
Note: These authors contributed equally to this work.
Affiliation: University of New Brunswick, Canada
email: [chloc22@clc.fitus.edu.vn](mailto:chloc22@clc.fitus.edu.vn)
, 
Truong Thanh Hung Nguyen
Affiliation: University of New Brunswick, Canada
email: [hung.ntt@unb.ca](mailto:hung.ntt@unb.ca)
, 
Phuc Truong Loc Nguyen
Affiliation: FAU Erlangen-Nürnberg, Germany
email: [loc.pt.nguyen@fau.de](mailto:loc.pt.nguyen@fau.de)
, 
Vo Thanh Khang Nguyen
Affiliation: FPT Software, Vietnam
email: [khangnvt1@fpt.com](mailto:khangnvt1@fpt.com)
, 
Phuc Ho
Affiliation: University of New Brunswick, Canada
email: [hdphuc22@clc.fitus.edu.vn](mailto:hdphuc22@clc.fitus.edu.vn)
, 
Hung Nguyen
Affiliation: Vietnamese-German University, Vietnam
email: [102240004@student.vgu.edu.vn](mailto:102240004@student.vgu.edu.vn)
, 
Duc Pham
Affiliation: HCM University of Technology, Vietnam
email: [duc.pham0609@hcmut.edu.vn](mailto:duc.pham0609@hcmut.edu.vn)
, 
Long Tran-Thanh
Affiliation: University of Warwick, United Kingdom
email: [long.tran-thanh@warwick.ac.uk](mailto:long.tran-thanh@warwick.ac.uk)
 and 
Hung Cao
Affiliation: University of New Brunswick, Canada
email: [hung.cao@unb.ca](mailto:hung.cao@unb.ca)

###### Abstract.

In multi-agent debates, matching reports can arise for two different reasons: agents may repeat the same evidence (replication), or they may provide separate evidential roots that support the same claim (corroboration). A judge must distinguish these two cases. Counting report occurrences gives extra weight to relays, paraphrases, alias resubmissions, and excerpt splits, while merging all matching content avoids this only by also removing genuine corroboration. We formalize this tension as a minimal judgment game in which acquiring new evidence is costly, but replication is cheap. We show that *root replication invariance* (RRI) is exactly threshold-uniform replication immunity. Under RRI, replication-only deviations cannot change the verdict, and positive-cost replication is strictly dominated, whereas occurrence-sensitive and content-keyed judges admit profitable deviations. We also establish an information boundary: if a judge’s observation interface cannot distinguish a replica from a matched fresh root, no judge can both ignore the replica and respond strictly to the fresh root. To preserve this distinction, we introduce the *lineage quotient*, which removes wording, identity, occurrence multiplicity, and arbitrary root names while keeping distinct roots separate. On orbit-connected domains, it is the coarsest representation sufficient for every deterministic judge invariant to replication and root-label renaming. We further lift this construction to quantitative bipolar argumentation frameworks (QBAFs), characterize strict fresh-root response, prove its propagation along sign-consistent paths under DF-QuAD, and derive a tight closed-form response modulus. Exhaustive audits over 28,224 direct-star profiles, 2,052 multi-layer DAGs, with matched interventions on 277 AVeriTeC-derived profiles, show the predicted separation between replication and corroboration under a supplied partition.

###### Keywords:

multi-agent debate, computational argumentation,
evidential dependence, replication invariance,
quantitative argumentation

1. Introduction
---------------

A multi-agent debate protocol, whether through an external judge or the agents’ own aggregation step, must decide how much weight to give the reports it receives ([Irving et al., 2018](#bib.bib1); [Du et al., 2024](#bib.bib2); [Chan et al., 2024](#bib.bib7)). The judge sees who submitted each report, what it says, and which claim it supports or attacks, but these observations do not reveal whether reports that agree add distinct evidence. Source-dependence and truth-discovery work has long observed that apparent corroboration can arise from copying ([Dong et al., 2009](#bib.bib27); [Li et al., 2016](#bib.bib28)), and jury-theorem and opinion-pooling analyses make the probabilistic version of the same point ([Ladha, 1992](#bib.bib40); [Dietrich and List, 2004](#bib.bib42); [Dietrich and Spiekermann, 2013](#bib.bib43); [Genest and Zidek, 1986](#bib.bib45)). Thus, report counts and textual agreement are an incomplete basis for judgment, and in domains that rely on source integrity, such as automated fact-checking and claim verification, confusing replication with corroboration can inflate confidence in unverified or false claims.
Consider three agents who submit the same supporting claim. They may have found three independent records, or they may be passing along a single record that has been relayed, paraphrased, excerpted from another passage of the same document, or resubmitted under a second displayed identity. We call the underlying piece of evidence, such as one record or witness statement, an evidential root (root for short), and each copy, paraphrase, excerpt, or resubmission of it a rendering of that root. A root is fresh if no report submitted so far renders it: each independent record is a fresh root when it first arrives, whereas relaying a record that has already been submitted adds a rendering but no fresh root (formalized in Sec. [3.1](#S3.SS1 "3.1. Occurrences, Roots, and Units ‣ 3. Model and the Judgment Game ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")).

Figure 1. Method overview. (a) Replication and corroboration become indistinguishable once root labels are dropped (Thm. [5](#S4.Thmtheorem5 "Theorem 5 (Information necessity). ‣ 4.2. Information Necessity ‣ 4. Principles and the Information Boundary ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")). (b) Only the lineage quotient qLq\_{L} ignores replicas and excerpt splits yet counts fresh roots, and it is the coarsest such key (Thms. [3](#S5.Thmtheorem3 "Theorem 3 (Factorization). ‣ 5. The Lineage Quotient ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")–[4](#S5.Thmtheorem4 "Theorem 4 (Coarsest invariant-complete representation). ‣ 5. The Lineage Quotient ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")). (c) Lifting qLq\_{L} to QBAFs preserves these guarantees for any semantics (Thm. [1](#S6.Thmtheorem1 "Theorem 1 (Generic lifting). ‣ 6. Lifting the Lineage Quotient to QBAFs ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")), making replication strictly dominated while fresh roots still propagate. Color denotes evidential root.

#### Why Replication is a Multi-Agent Problem.

In a debate, duplication is a strategic choice available to agents. An agent can relay a peer’s evidence, paraphrase it, quote a different passage of the same document, or resubmit it under a second identity without acquiring anything new. The judge’s representation therefore determines whether agents can gain influence simply by repackaging existing evidence. Sec. [3](#S3 "3. Model and the Judgment Game ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate") defines this dilemma precisely through a minimal judgment game in which acquiring a fresh evidential root costs strictly more than any replication action. In this game, neutrality to further renderings of a represented root is *equivalent* to immunity of the threshold verdict to the entire replication class at every threshold (Prop. [4](#S4.Thmtheorem4 "Proposition 0 (Replication-proofness characterises RRI). ‣ 4.1. Replication-Proofness Characterizes RRI ‣ 4. Principles and the Information Boundary ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")). Consequently, no coalition profits from a replication-only deviation, and positive-cost replication is strictly dominated (Cor. [6](#S4.Thmtheorem6 "Corollary 0 (Coalition replication-proofness and strict dominance). ‣ 4.3. Strategic Consequences ‣ 4. Principles and the Information Boundary ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")). We call a judge with this property *coalition replication-proof*, since repeating or re-rendering represented evidence cannot change the outcome, regardless of which coalition performs the replication or where the additional reports are inserted. Yet collapsing matching content can discard genuine corroboration, undermining a central benefit of debate. The representation must therefore remove the incentive to replicate while preserving the value of acquiring distinct evidence.

Now, a judge that aggregates every occurrence gives relays and copies the same weight as independent evidence. On the other hand, a judge that merges every matching proposition avoids that error, but then prevents reports from distinct roots from reinforcing one another whenever their content happens to agree. Now, consider a third response option, which also fails, but less visibly, and motivates the key idea used in our paper. A judge that merges reports agreeing in both content and root ignores verbatim copies, yet still rewards an agent who submits two excerpts of one document, because the excerpts differ in content (Ex. [8](#S4.Thmtheorem8 "Example 0 (Directly verifiable profitable deviation). ‣ 4.3. Strategic Consequences ‣ 4. Principles and the Information Boundary ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")). The distinction must therefore be drawn at the level of *roots*. Further renderings of a represented root should leave the score unchanged, while an eligible contribution from a distinct root should be able to strengthen support or attack. Fig. [1](#S1.F1 "Figure 1 ‣ 1. Introduction ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")a) illustrates this distinction. It leads to the central question of the paper: *What must a judge retain to separate replication from genuine corroboration?*

#### Trust Boundary

To answer this question, we take lineage as provided, with the judge receiving a partition of report occurrences into represented evidential roots. The judge does not infer this partition, and distinct roots do not certify causal or statistical independence, since dependence inference and identity authentication remain upstream tasks ([Dong et al., 2009](#bib.bib27); [Li et al., 2016](#bib.bib28)). All renderings of a single root receive a single label, so an agent cannot increase a root’s aggregation weight by fragmenting its content. If one document carries several separable contributions, the upstream model may record it as several roots, and that decision is explicit and open to audit. An agent cannot force the same split by choosing what to excerpt.
Our guarantees therefore concern aggregation given supplied dependence information, not provenance discovery or fact-checking accuracy.

Within this trust boundary, we introduce three principles that can lead to the required behavior:

(1) *Root Replication Invariance* (RRI): This requires that a further rendering of a represented root, no stronger than what that root has already contributed, leaves the score unchanged. Restricting RRI to repetitions with identical content yields the weaker property, which we call Content-keyed Replication Invariance (CRI). In our work, two reports count as such a repetition when they agree in content, root, argumentative role, and strength.

(2) *Fresh-Lineage Responsiveness* (FLR): This requires that an eligible new supporter or attacker moves the score in the correct direction, and its quantitative form qFLR sets a lower bound on how far the score moves.

(3) *Lineage-Name Invariance* (LNI): This requires that the spelling of root label carries no information, which still allows provenance-aware weighting by source, provided that source attributes are represented as explicit occurrence fields.

These principles raise a natural chain of questions: what must a judge observe, which representation retains exactly that information, and how far does a fresh root move the score?. Our contributions follow that chain and are summarized as follows:

1. Replication Immunity and Information Requirements (Sec. [3](#S3 "3. Model and the Judgment Game ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")–[4](#S4 "4. Principles and the Information Boundary ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")): We introduce a minimal judgment game and show that RRI is equivalent to threshold-uniform replication immunity (Prop. [4](#S4.Thmtheorem4 "Proposition 0 (Replication-proofness characterises RRI). ‣ 4.1. Replication-Proofness Characterizes RRI ‣ 4. Principles and the Information Boundary ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")). Under RRI, replication-only deviations cannot change the verdict, and positive-cost replication is strictly dominated (Cor. [6](#S4.Thmtheorem6 "Corollary 0 (Coalition replication-proofness and strict dominance). ‣ 4.3. Strategic Consequences ‣ 4. Principles and the Information Boundary ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")), while occurrence aggregation, plurality voting, and a content-keyed quotient each admit a strictly profitable deviation (Ex. [8](#S4.Thmtheorem8 "Example 0 (Directly verifiable profitable deviation). ‣ 4.3. Strategic Consequences ‣ 4. Principles and the Information Boundary ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")). We also establish an information-necessity result showing that no observation interface can ignore a replica while responding strictly to a fresh root if it represents the two identically (Thm. [5](#S4.Thmtheorem5 "Theorem 5 (Information necessity). ‣ 4.2. Information Necessity ‣ 4. Principles and the Information Boundary ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")). This limitation applies to any observation interface, including a natural-language prompt given to a large language model (LLM).

2. A Dependence-Aware Representation (Sec. [5](#S5 "5. The Lineage Quotient ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")–[6](#S6 "6. Lifting the Lineage Quotient to QBAFs ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")): We introduce the lineage quotient, a representation that merges renderings of the same root while keeping distinct roots separate, and that removes wording, identity, and occurrence multiplicity. On a fixed orbit-connected domain, a deterministic judge satisfies RRI and LNI exactly when its score depends on the profile only through this quotient (Thm. [3](#S5.Thmtheorem3 "Theorem 3 (Factorization). ‣ 5. The Lineage Quotient ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")). Any representation supporting the full class of such judges must therefore retain at least the information encoded by the lineage quotient (Thm. [4](#S5.Thmtheorem4 "Theorem 4 (Coarsest invariant-complete representation). ‣ 5. The Lineage Quotient ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")), making it the coarsest representation compatible with these requirements. We also show that content-based alternatives either remain vulnerable to replication or suppress genuine corroboration (Prop. [1](#S5.Thmtheorem1 "Proposition 0 (Content collapse is over-invariant). ‣ 5. The Lineage Quotient ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")).

3. Quantitative Response Guarantees (Sec. [6](#S6 "6. Lifting the Lineage Quotient to QBAFs ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")): We characterize fresh-root response for signed-aggregative semantics, showing that in a direct-leaf setting, the response holds exactly when the relevant aggregate strictly increases (Thm. [2](#S6.Thmtheorem2 "Theorem 2 (Aggregative FLR characterisation). ‣ 6. Lifting the Lineage Quotient to QBAFs ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")). Under DF-QuAD, we prove that this strict response propagates to the topic whenever all directed paths from the leaf to the topic share the same attack-edge parity (Thm. [5](#S6.Thmtheorem5 "Theorem 5 (Strict propagation along sign-consistent paths). ‣ 6.1. Propagation and a Quantitative Modulus ‣ 6. Lifting the Lineage Quotient to QBAFs ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")). Finally, we derive a tight closed-form modulus for DF-QuAD (Thm. [6](#S6.Thmtheorem6 "Theorem 6 (Tight response modulus). ‣ 6.1. Propagation and a Quantitative Modulus ‣ 6. Lifting the Lineage Quotient to QBAFs ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")), quantifying how much corroboration can still move the score as the aggregate approaches saturation.

4. A Replication–Corroboration Stress Test (Sec. [7](#S7 "7. Experiments and Results ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")): We operationalize our theory through a matched-intervention audit that tests whether a judge ignores additional renderings of represented evidence while remaining responsive to genuinely fresh evidence. Exhaustive structural audits over 28,224 direct-star profiles and 2,052 multi-layer DAGs, alongside controlled interventions on 277 AVeriTeC-derived profiles ([Schlichtkrull et al., 2023](#bib.bib31)), expose the complementary failures of occurrence-sensitive and content-collapsing baselines. Crucially, these audits confirm the predicted empirical separation achieved by the lineage quotient.

2. Related Work
---------------

#### Multi-Agent Debate and Post-hoc Judgment

Multi-agent debate has been studied for scalable oversight and collaborative reasoning ([Irving et al., 2018](#bib.bib1); [Khan et al., 2024](#bib.bib4); [Chan et al., 2024](#bib.bib7); [Du et al., 2024](#bib.bib2); [Chen et al., 2024](#bib.bib5); [Liang et al., 2024](#bib.bib6)), and its effectiveness depends on the protocol, agent diversity, and confidence handling ([Smit et al., 2024](#bib.bib3); [Zhu et al., 2026](#bib.bib8)). LLM judges show systematic biases ([Wang et al., 2024](#bib.bib12)) and do not always capture non-linear argumentation structures ([Sanayei et al., 2025](#bib.bib11)). The closest work is Yin et al. ([Yin et al., 2026](#bib.bib9)), whose judge receives an *agent-indexed opinion profile* that links each opinion to its agent but represents no relations between reports. By Thm. [5](#S4.Thmtheorem5 "Theorem 5 (Information necessity). ‣ 4.2. Information Necessity ‣ 4. Principles and the Information Boundary ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"), such a judge can discount a repeated report only by speaker, not by evidential root, so an agent can inflate a report’s weight at no cost by adding identities (action O4 in Sec. [3.2](#S3.SS2 "3.2. Agent Actions and Minimal Judgment Game ‣ 3. Model and the Judgment Game ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")). Their setup models neither report replication nor false identities. Claim-verification systems also build claim–evidence graphs ([Freedman et al., 2025](#bib.bib10)). We ask how such graphs should represent reports that may share an evidential root.

#### QBAF Semantics and Duplicate Handling

Quantitative argumentation extends graph-based reasoning ([Dung, 1995](#bib.bib13); [Atkinson et al., 2017](#bib.bib14); [Čyras et al., 2021](#bib.bib15)) with graded strengths and signed relations ([Baroni et al., 2015](#bib.bib16); [Amgoud and Ben-Naim, 2018](#bib.bib18); [Potyka, 2018](#bib.bib21)), and has been applied to truth discovery ([Potyka and Booth, 2024](#bib.bib24)). Gradual semantics such as DF-QuAD ([Rago et al., 2016](#bib.bib17)) have been studied through their principles ([Baroni et al., 2018](#bib.bib19); [Baroni et al., 2019](#bib.bib20)) and through strength changes that explain outcome changes ([Kampik et al., 2026](#bib.bib25)). Related notions include duplicate invariance ([Gaggl et al., 2015](#bib.bib23)), aggregative semantics in which repeated information adds nothing while additional information reinforces ([Munro et al., 2026](#bib.bib22)), and independence of clones in social choice ([Tideman, 1987](#bib.bib38); [Elkind et al., 2012](#bib.bib39)). These semantics assume the graph is given, and duplicate invariance and clone independence suppress every near-copy. We instead build the graph from a supplied partition keyed by evidential root rather than report text, so renderings of one root add nothing while matching reports from distinct roots may still reinforce one another.

#### Provenance and Dependent Evidence

Truth discovery estimates source trust, copying, and dependence ([Yin et al., 2007](#bib.bib26); [Dong et al., 2009](#bib.bib27); [Li et al., 2016](#bib.bib28)), and trust- and provenance-aware argumentation uses source or derivation information to evaluate arguments ([Koster, 2014](#bib.bib29); [Toniolo et al., 2014](#bib.bib30)). Under dependent testimony, Condorcet jury results can weaken or reverse ([Ladha, 1992](#bib.bib40); [Berend and Sapir, 2007](#bib.bib41)), and judgment aggregation ([Dietrich and List, 2004](#bib.bib42); [Dietrich and Spiekermann, 2013](#bib.bib43)) and opinion pooling ([DeGroot, 1974](#bib.bib44); [Genest and Zidek, 1986](#bib.bib45)) also treat shared evidence or dependent sources. These works identify or use dependence, or model how it changes the benefit of aggregation under a given probabilistic model. We instead ask which distinctions a representation must retain when dependence is given as a partition, and leave partial or graded dependence to Sec. [8](#S8 "8. Discussion ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").

#### Strategic Multiplicity

Mechanism design for argumentation and group evaluation studies strategic reporting ([Rahwan and Larson, 2008](#bib.bib34); [Awad et al., 2017](#bib.bib37)), and false-name models consider agents with multiple identities ([Todo et al., 2011](#bib.bib35); [Brill et al., 2016](#bib.bib36)). Our guarantee is narrower than false-name-proofness, covering only replication of already represented evidence under authenticated root labels, not forged labels or modified content.

3. Model and the Judgment Game
------------------------------

### 3.1. Occurrences, Roots, and Units

Let cc be the topic claim, 𝒞\mathcal{C} a finite set of structural claim nodes with c∈𝒞c\in\mathcal{C}, NN a finite set of agents, and HiH\_{i} the displayed identities controlled by agent ii. Let 𝒦\mathcal{K} be normalized propositions and ℒ\mathcal{L} lineage labels, each naming one represented evidential root.

###### Definition 0 (Report occurrence).

An occurrence is a=(h,x,κ,λ,p,s,τ)a=(h,x,\allowbreak\kappa,\lambda,p,s,\tau), where hh is a displayed identity, xx is surface text, κ∈𝒦\kappa\in\mathcal{K} is normalized propositional content, λ∈ℒ\lambda\in\mathcal{L} is a root label, p∈𝒞p\in\mathcal{C} is a targeted claim, s∈{+,−}s\in\{+,-\} is the relation to pp, and τ∈[0,1]\tau\in[0,1] is a strength. The controller of hh is not observed by the judge. A profile P∈𝒫P\in\mathcal{P} is a finite multiset of occurrences.

Thus, paraphrases may have different surface texts xx but the same κ\kappa, whereas reports with the same κ\kappa may have either the same or distinct evidential roots λ\lambda. Accordingly, the aggregation unit is the root together with the role it is used in, not the occurrence or its content.

###### Definition 0 (Root–role unit, root strength, and fresh root).

uR(a)=(λ⁡(a),p⁡(a),s⁡(a))u\_{R}(a)=(\lambda(a),p(a),s(a)). Write uR(P)u\_{R}(P) for the units represented in PP, and a≡Rba\equiv\_{R}b iff uR(a)=uR(b)u\_{R}(a)=u\_{R}(b). The root strength of υ∈uR(P)\upsilon\in u\_{R}(P) is ρP(υ)=⊕{τ(a)∣a∈P,uR(a)=υ}\rho\_{P}(\upsilon)=\oplus\{\tau(a)\mid a\in P,u\_{R}(a)=\upsilon\}, and Λ⁡(P)={λ⁡(a)∣a∈P}\Lambda(P)=\{\lambda(a)\mid a\in P\} is the set of roots *represented* in PP. A root ℓ∈ℒ\ell\in\mathcal{L} is *fresh for* PP if ℓ∉Λ⁡(P)\ell\notin\Lambda(P), and an occurrence bb is fresh for PP if λ⁡(b)\lambda(b) is.

Neutrality to additional renderings requires absorption,
t≤⊕V⇒⊕(V⊎{t})=⊕Vt\leq\oplus V\Rightarrow\oplus(V\mathbin{\uplus}\{t\})=\oplus V.
Together with ⊕{t}=t\oplus\{t\}=t, this uniquely yields
⊕=max\oplus=\max, which we use throughout.

###### Assumption 1 (Root integrity).

One root label is assigned to every occurrence derived from one represented root, covering copies, paraphrases, alias resubmissions, and distinct excerpts of that root. Distinct labels denote roots that the upstream model represents as distinct. No agent action changes an occurrence’s label.

###### Assumption 2 (Occurrence strength).

τ⁡(a)∈[0,1]\tau(a)\in[0,1] is a function of normalized propositional content, role, and explicitly represented source attributes. It does not depend on surface text, identity, root label, or occurrence count. The root strength ρP=max\rho\_{P}=\max is bounded by the root ceiling ρ∗(υ)=sup{τ⁡(a):uR(a)=υ}\rho^{\ast}(\upsilon)=\sup\{\tau(a):u\_{R}(a)=\upsilon\}.

###### Assumption 3 (Role congruence).

Role is part of the unit key, so profile-level congruence is automatic; Sec. [6](#S6 "6. Lifting the Lineage Quotient to QBAFs ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate") states the graph-level form for general QBAFs.

### 3.2. Agent Actions and Minimal Judgment Game

At each step an agent i∈Ni\in N either abstains, (O0), or appends one occurrence to PP: (O1) *fresh contribution*, a root outside Λ⁡(P)\Lambda(P); (O2) *relay*, another occurrence of a unit already in uR(P)u\_{R}(P) with the same content, strength, and identity; (O3) *paraphrase*, as (O2) with different surface text; (O4) *alias resubmission*, as (O2) under a different identity h′∈Hih^{\prime}\in H\_{i}; (O5) *excerpt split*, a different canonical proposition for a unit already in uR(P)u\_{R}(P), at strength τ≤ρP(υ)\tau\leq\rho\_{P}(\upsilon); or (O6) *strength revelation*, as (O5) but with τ>ρP(υ)\tau>\rho\_{P}(\upsilon), revealing better evidence from a known root. Let ℛ={O2,…,O5}\mathcal{R}=\{\text{O2,\ldots,O5}\} be the *replication class*: none of its actions acquires new evidence, changes uR(P)u\_{R}(P), or raises ρP\rho\_{P}, so none disturbs the admissibility of any other action. Action (O6) is outside ℛ\mathcal{R}, as intended behavior, bounded by the root ceiling ρ∗\rho^{\ast}, and is not covered by the neutrality results below.

Agents know which root they render; the judge observes only the occurrence fields and never the controller of a displayed identity. Actions in ℛ\mathcal{R} require no new evidence and cost accordingly, whereas (O1) requires a root the supplied dependence model recognizes as new. We make this a game.

###### Definition 0 (Judgment game).

A judgment game is a tuple

|  |  |  |  |
| --- | --- | --- | --- |
| (1) |  | 𝒢=(N,{Hi},ℒ,{Ei},{ci},{wi,di},J,θ),\mathcal{G}=\bigl(N,\{H\_{i}\},\mathcal{L},\{E\_{i}\},\{c\_{i}\},\{w\_{i},d\_{i}\},J,\theta\bigr), |  |

where agent ii privately holds a root endowment Ei⊆ℒE\_{i}\subseteq\mathcal{L} (endowments may overlap) and may submit label λ∈Ei∪Λ⁡(P)\lambda\in E\_{i}\cup\Lambda(P) at the current profile. An *action list* αi\alpha\_{i} is a finite action sequence; a *trace* interleaves (αi)i∈N(\alpha\_{i})\_{i\in N} admissibly and induces profile P⁡(α)P(\alpha). Costs are ci(O0)=0c\_{i}(\text{O0})=0, ci(O1)=cif>0c\_{i}(\text{O1})=c^{f}\_{i}>0, ci(O2–O5)=cir∈[0,cif)c\_{i}(\text{O2}\text{--}\text{O5})=c^{r}\_{i}\in[0,c^{f}\_{i}), ci(O6)=civ≥0c\_{i}(\text{O6})=c^{v}\_{i}\geq 0, and utility is Ui(α)=wi𝟏[DJ,θ(P(α))=di]−ci(αi)U\_{i}(\alpha)=w\_{i}\mathbf{1}[D\_{J,\theta}(P(\alpha))=d\_{i}]-c\_{i}(\alpha\_{i}) for target verdict di∈{0,1}d\_{i}\in\{0,1\} and stake wi>0w\_{i}>0.

Only the cost ordering cir<cifc^{r}\_{i}<c^{f}\_{i} is used below, and the neutrality results below hold for arbitrary nonnegative costs.

###### Definition 0 (Replication deviation and replication-proofness).

αi′\alpha^{\prime}\_{i} is a *replication-only deviation* from αi\alpha\_{i} if deleting ℛ\mathcal{R}-actions from both yields the same sequence; a *coalition replication deviation* applies this to each i∈M⊆Ni\in M\subseteq N. (J,θ)(J,\theta) is *coalition replication-proof* on domain 𝒟\mathcal{D} if DJ,θD\_{J,\theta} is unchanged by every such deviation on every admissible trace in 𝒟\mathcal{D}; a deviation is *profitable* if it strictly increases ∑i∈MUi\sum\_{i\in M}U\_{i}.

### 3.3. Matched Interventions

###### Definition 0 (Root replica and matched fresh extension).

Fix PP and a∈Pa\in P. A *root replica* bRb\_{R} has uR(bR)∈uR(P)u\_{R}(b\_{R})\in u\_{R}(P) and τ⁡(bR)≤ρP(uR(bR))\tau(b\_{R})\leq\rho\_{P}(u\_{R}(b\_{R})), so PR=P⊎{bR}P\_{R}=P\mathbin{\uplus}\{b\_{R}\} adds neither a unit nor strength. A *matched pair at aa* (bR,bF)(b\_{R},b\_{F}) agrees in identity, text, content, target, sign, and strength, with λ⁡(bR)=λ⁡(a)\lambda(b\_{R})=\lambda(a) and λ⁡(bF)∉Λ⁡(P)\lambda(b\_{F})\notin\Lambda(P); the *matched fresh extension* is PF=P⊎{bF}P\_{F}=P\mathbin{\uplus}\{b\_{F}\}.

PRP\_{R} and PFP\_{F} differ in exactly one field: the supplied dependence annotation. An *eligibility specification* is a pair E+,E−⊆𝒫×𝒫E^{+},E^{-}\subseteq\mathcal{P}\times\mathcal{P}, fixed before any score is compared, that may use structural well-formedness, freshness, role, strength, and a non-saturation test, but never the score inequality being tested; EE is *non-vacuous* on 𝒟\mathcal{D} if some positive and some negative matched pair in 𝒟\mathcal{D} is eligible. A domain is *EE-lineage-rich at PP* if it contains such a matched pair with (P,PF)∈E+∪E−(P,P\_{F})\in E^{+}\cup E^{-}.

4. Principles and the Information Boundary
------------------------------------------

A score judge is J:𝒟→[0,1]J:\mathcal{D}\to[0,1] with score SJ(P)S\_{J}(P); threshold θ\theta induces DJ,θ(P)=𝟏[SJ(P)≥θ]D\_{J,\theta}(P)=\mathbf{1}[S\_{J}(P)\geq\theta].

###### Definition 0 (RRI and CRI).

JJ satisfies RRI iff SJ(P⊎{bR})=SJ(P)S\_{J}(P\mathbin{\uplus}\{b\_{R}\})=S\_{J}(P) for every root-replica extension with both endpoints in 𝒟\mathcal{D}. CRI is the restriction of RRI to replicas bb that agree with some a∈Pa\in P in content, root, target, sign, and strength.

RRI implies CRI, and the converse fails on exactly the excerpt-split action, as shown in Ex. [8](#S4.Thmtheorem8 "Example 0 (Directly verifiable profitable deviation). ‣ 4.3. Strategic Consequences ‣ 4. Principles and the Information Boundary ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").

###### Definition 0 (LNI).

JJ satisfies LNI iff every root-label bijection applied consistently leaves the score unchanged whenever both profiles lie in 𝒟\mathcal{D}.

LNI requires invariance only to bijective renaming of root labels. It does not preclude provenance-aware weighting when the relevant source properties are represented explicitly as occurrence attributes used to determine τ\tau (Asm. [2](#Thmassumption2 "Assumption 2 (Occurrence strength). ‣ 3.1. Occurrences, Roots, and Units ‣ 3. Model and the Judgment Game ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")). Thus, LNI removes dependence on arbitrary root names without restricting such weighting.

###### Definition 0 (FLR, qFLR).

Relative to fixed E+,E−E^{+},E^{-}, JJ satisfies positive FLR iff SJ(P′)>SJ(P)S\_{J}(P^{\prime})>S\_{J}(P) for every (P,P′)∈E+(P,P^{\prime})\in E^{+}, and negative FLR symmetrically on E−E^{-}. JJ satisfies qFLR with modulus δ\delta, a function of the strength of the fresh input, the relevant pre-intervention aggregate, and the topic base, iff the two score gaps are each at least δ>0\delta>0.

In short, RRI asks that repackaged evidence not matter, LNI that root names not matter, FLR that eligible fresh evidence move the score in its direction, and qFLR that it do so by at least δ\delta.

### 4.1. Replication-Proofness Characterizes RRI

We call (P0,…,Pk)(P^{0},\ldots,P^{k}) a *replication path* if each step is a root-replica extension. By Sec. [3.2](#S3.SS2 "3.2. Agent Actions and Minimal Judgment Game ‣ 3. Model and the Judgment Game ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"), replication paths are exactly the profiles reachable by any interleaving of ℛ\mathcal{R}, performed by any agents through any number of identities.

###### Proposition 0 (Replication-proofness characterises RRI).

For J:𝒟→[0,1]J:\mathcal{D}\to[0,1]: (i) JJ satisfies RRI; (ii) for every θ∈(0,1]\theta\in(0,1] and root-replica extension in 𝒟\mathcal{D}, DJ,θD\_{J,\theta} is unchanged; (iii) for every θ∈(0,1]\theta\in(0,1] and replication path in 𝒟\mathcal{D}, DJ,θ(Pk)=DJ,θ(P0)D\_{J,\theta}(P^{k})=D\_{J,\theta}(P^{0}). These are equivalent.

###### Proof.

(i)⇒\Rightarrow(iii) the score is constant along the path; (iii)⇒\Rightarrow(ii) take k=1k=1; (ii)⇒\Rightarrow(i) if SJ(P)<SJ(PR)S\_{J}(P)<S\_{J}(P\_{R}), set θ=SJ(PR)∈(0,1]\theta=S\_{J}(P\_{R})\in(0,1] to get DJ,θ(PR)=1≠0=DJ,θ(P)D\_{J,\theta}(P\_{R})=1\neq 0=D\_{J,\theta}(P), contradicting (ii); symmetric otherwise.
∎

The quantifier over θ\theta is load-bearing: invariance at one *fixed* deployed threshold is strictly weaker. At v0=15v\_{0}=\tfrac{1}{5} with one supporter of strength 15\tfrac{1}{5} under occurrence DF-QuAD, one relay moves the score from 0.360.36 to 0.4880.488, both below θ=12\theta=\tfrac{1}{2}, so the verdict is stable at that threshold, although RRI fails. We therefore describe RRI as *threshold-uniform replication immunity*.

### 4.2. Information Necessity

Let φ:𝒟→𝒵\varphi:\mathcal{D}\to\mathcal{Z} be any observation interface, JJ is φ\varphi-measurable if J=J^∘φJ=\widehat{J}\circ\varphi. This covers prompts, sets, multisets, graphs, embeddings, and hand-designed statistics.
We now prove that better reasoning cannot replace lineage information, so some lineage signal must reach the judge.

###### Theorem 5 (Information necessity).

Let 𝒟\mathcal{D} be EE-lineage-rich at PP, and let (PR,PF)(P\_{R},P\_{F}) be a matched pair in 𝒟\mathcal{D} with (P,PF)∈E+(P,P\_{F})\in E^{+}. If φ⁡(PR)=φ⁡(PF)\varphi(P\_{R})=\varphi(P\_{F}), no φ\varphi-measurable judge satisfies RRI and positive strict FLR on this witness. The statement for E−E^{-} is symmetric.

###### Proof.

RRI gives SJ(PR)=SJ(P)S\_{J}(P\_{R})=S\_{J}(P). Strict FLR gives SJ(PF)>SJ(P)S\_{J}(P\_{F})>S\_{J}(P), so SJ(PR)≠SJ(PF)S\_{J}(P\_{R})\neq S\_{J}(P\_{F}), but φ⁡(PR)=φ⁡(PF)\varphi(P\_{R})=\varphi(P\_{F}) forces equality for any φ\varphi-measurable JJ.
∎

In plain terms, if a replica and a fresh piece of evidence look identical at the judge’s interface, no downstream reasoning can ignore one while responding to the other. If π\pi removes only the root label, a matched replica and its fresh counterpart share a π\pi-image. Hence, no lineage-blind judge J=J^∘πJ=\widehat{J}\circ\pi, including an LLM judge whose prompt represents the two cases identically, satisfies RRI and positive strict FLR on an E+E^{+} witness.

### 4.3. Strategic Consequences

###### Corollary 0 (Coalition replication-proofness and strict dominance).

Let JJ satisfy RRI on 𝒟\mathcal{D}, fix θ\theta and a game 𝒢\mathcal{G} with traces in 𝒟\mathcal{D}. (a) (J,θ)(J,\theta) is coalition replication-proof for any coalition and any nonnegative costs. (b) If cir=0c^{r}\_{i}=0 for i∈Mi\in M, every coalition replication deviation is payoff-equivalent. Replication is then weakly, not strictly, dominated by abstaining. (c) If cir>0c^{r}\_{i}>0 and αi\alpha\_{i} contains k≥1k\geq 1 actions from ℛ\mathcal{R}, deleting them raises UiU\_{i} by exactly kcirkc^{r}\_{i} for every α−i\alpha\_{-i}: αi\alpha\_{i} is strictly dominated, and no best response of any agent or coalition contains a replication action.

###### Proof.

(a) Each inserted or deleted ℛ\mathcal{R}-action is a root-replica step or its reversal, so by induction RRI fixes the score at every prefix, whoever acts. (b) Zero replication cost leaves utilities exactly equal. (c) By (a) the verdict term is identical for every α−i\alpha\_{-i}, while the cost term drops by kcirkc^{r}\_{i}.
∎

Strategically, no agent or coalition can change an RRI judge’s verdict by repackaging represented evidence, so repackaging is strictly dominated whenever it is costly.

###### Proposition 0 (Profitable deviations for occurrence-sensitive and content-keyed judges).

At θ=12\theta=\tfrac{1}{2}, there is a profile PP, an agent ii, and c¯>0\bar{c}>0 such that (a) for Vote and occurrence DF-QuAD, a single relay (O2) strictly increases UiU\_{i} for every cir∈(0,c¯)c^{r}\_{i}\in(0,\bar{c}); (b) for the content-keyed quotient (key (κ,λ,p,s)(\kappa,\lambda,p,s), hence CRI), a single excerpt split (O5) does so. Neither judge is coalition replication-proof, and RRI is strictly stronger than CRI.

###### Example 0 (Directly verifiable profitable deviation).

Let v0=12v\_{0}=\tfrac{1}{2} with a supporter on root ℓ1\ell\_{1} and an attacker on root ℓ2\ell\_{2}, both strength 15\tfrac{1}{5}; agent 2 holds ℓ2\ell\_{2}, prefers verdict 00, θ=12\theta=\tfrac{1}{2}. Every judge below scores 12\tfrac{1}{2} and returns D=1D=1. Agent 2 appends one occurrence with root ℓ2\ell\_{2}, same target, polarity, and strength 15\tfrac{1}{5}: (A) relay, or (B) excerpt split (a different canonical proposition).

| Judge | (A) relay | (B) excerpt split |
| --- | --- | --- |
| Vote / occurrence DF-QuAD | flips to 00 | flips to 00 |
| Content-keyed quotient | neutral | flips to 00 |
| Lineage quotient qLq\_{\!L} | neutral | neutral |

Both deviations add an occurrence of the unit (ℓ2,c,−)(\ell\_{2},c,-) with strength 15≤ρP=15\tfrac{1}{5}\leq\rho\_{P}=\tfrac{1}{5}. Hence, by Def. [5](#S3.Thmtheorem5 "Definition 0 (Root replica and matched fresh extension). ‣ 3.3. Matched Interventions ‣ 3. Model and the Judgment Game ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"), qLq\_{\!L} treats both as root replicas. The content-keyed quotient absorbs deviation (A), but deviation (B) introduces the new key (κ′,ℓ2,c,−)(\kappa^{\prime},\ell\_{2},c,-). It therefore satisfies CRI but violates RRI. Under deviation (B), Agent 2’s payoff rises from 00 to w2−c2r>0w\_{2}-c^{r}\_{2}>0 for every c2r∈(0,w2)c^{r}\_{2}\in(0,w\_{2}), yielding Prop. [7](#S4.Thmtheorem7 "Proposition 0 (Profitable deviations for occurrence-sensitive and content-keyed judges). ‣ 4.3. Strategic Consequences ‣ 4. Principles and the Information Boundary ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").

5. The Lineage Quotient
-----------------------

The occurrence multiset retains every report. The content quotient qC(P)q\_{\!C}(P) retains one record per (κ,p,s)(\kappa,p,s) and merges all roots, while the content-keyed quotient qK(P)q\_{\!K}(P) retains one record per (κ,λ,p,s)(\kappa,\lambda,p,s)–the earlier key, kept as the informative failure case. We define UL(P)={(λ,p,s,ρP(λ,p,s)):(λ,p,s)∈uR(P)}U\_{L}(P)=\{(\lambda,p,s,\rho\_{P}(\lambda,p,s)):(\lambda,p,s)\in u\_{R}(P)\}, and the *lineage quotient* qL(P)=[UL(P)]≅q\_{\!L}(P)=[U\_{L}(P)]\_{\cong} is its isomorphism class under root-atom bijections preserving p,s,ρp,s,\rho.

In plain terms, qLq\_{\!L} treats repeated renderings of the same root–role
as one unit, but keeps a genuinely fresh root as a new unit
(Table [1](#S5.T1 "Table 1 ‣ 5. The Lineage Quotient ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")).

Table 1. Units retained by four representations under three interventions on a role already in the profile.

| Representation (key) | Replica | Excerpt split | Fresh root |
| --- | --- | --- | --- |
| Occurrence multiset | 2 | 2 | 2 |
| Content quotient qCq\_{\!C}(κ,p,s)(\kappa,p,s) | 1 | 2 | 1 |
| Content-keyed qKq\_{\!K}(κ,λ,p,s)(\kappa,\lambda,p,s) | 1 | 2 | 2 |
| Lineage quotient qLq\_{\!L}(λ,p,s)(\lambda,p,s) | 1 | 1 | 2 |

###### Proposition 0 (Content collapse is over-invariant).

Suppose PP contains role (κ,p,s)(\kappa,p,s) at strength tt, and let bFb\_{F} be a matched fresh-root occurrence of the same role and strength. Then qC(P⊎{bF})=qC(P)q\_{\!C}(P\mathbin{\uplus}\{b\_{F}\})=q\_{\!C}(P), so every qCq\_{\!C}-measurable judge violates strict FLR at (P,PF)(P,P\_{F}) directly, without invoking Thm. [5](#S4.Thmtheorem5 "Theorem 5 (Information necessity). ‣ 4.2. Information Necessity ‣ 4. Principles and the Information Boundary ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").

Content-only deduplication is thus too coarse: it can merge independent
evidence from distinct roots simply because the reports state the same
content in the same role.
The quotients qCq\_{\!C} and qLq\_{\!L} are *incomparable*: neither is a function of the other, since qCq\_{\!C} discards roots while qLq\_{\!L} discards content.

Write P≃RP′P\simeq\_{R}P^{\prime} when one profile reaches the other by finitely many root-replica additions, reversals (deletions that remove neither the unit nor its aggregate strength), and root bijections. A domain 𝒟\mathcal{D} is *orbit-connected* if any P,P′∈𝒟P,P^{\prime}\in\mathcal{D} with P≃RP′P\simeq\_{R}P^{\prime} are joined by a path in 𝒟\mathcal{D}; without it, RRI can be vacuous between profiles with equal quotients.

###### Lemma 0 (Quotient completeness).

For finite well-formed profiles under Assumptions [1](#Thmassumption1 "Assumption 1 (Root integrity). ‣ 3.1. Occurrences, Roots, and Units ‣ 3. Model and the Judgment Game ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")–[3](#Thmassumption3 "Assumption 3 (Role congruence). ‣ 3.1. Occurrences, Roots, and Units ‣ 3. Model and the Judgment Game ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"), qL(P)=qL(P′)q\_{\!L}(P)=q\_{\!L}(P^{\prime}) iff P≃RP′P\simeq\_{R}P^{\prime}.

###### Proof.

Root-replica steps, reversals, and root renamings preserve the quotient class by absorption of max\max. Conversely, given equal classes, rename by a witnessing bijection, reduce each unit to a strength-maximal representative (a permitted reversal), then exchange representatives by add–delete pairs, since identity, wording, and content are outside the key.
∎

The next result shows that a judge ignores replicas and root names exactly when it reads the profile only through the lineage quotient.

###### Theorem 3 (Factorization).

On an orbit-connected 𝒟\mathcal{D}, a deterministic J:𝒟→[0,1]J:\mathcal{D}\to[0,1] satisfies RRI and LNI iff J=J~∘qLJ=\widetilde{J}\circ q\_{\!L} for a unique J~\widetilde{J} on qL(𝒟)q\_{\!L}(\mathcal{D}).

###### Proof.

If such J~\widetilde{J} exists, replica steps and renamings preserve the quotient, hence the score. Conversely, RRI handles additions/reversals, and LNI handles renamings, so JJ is invariant along every permitted step; Lemma [2](#S5.Thmtheorem2 "Lemma 0 (Quotient completeness). ‣ 5. The Lineage Quotient ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate") and orbit connectivity give an internal path between any two profiles with equal quotients, so J~(qL(P))=J⁡(P)\widetilde{J}(q\_{\!L}(P))=J(P) is well defined.
∎

Hence, building a judge with RRI and LNI reduces to choosing a score J~\widetilde{J} on lineage quotients, and every such score gives a valid judge. In practice, however, a judge sees the profile through an observation interface φ\varphi, such as a prompt, rather than through qLq\_{\!L} itself. Call φ\varphi*invariant-complete* on orbit-connected 𝒟\mathcal{D} if every deterministic RRI–LNI judge factors through it.

###### Theorem 4 (Coarsest invariant-complete representation).

On a fixed orbit-connected 𝒟\mathcal{D}, if φ\varphi is invariant-complete then qL|𝒟=g∘φq\_{\!L}|\_{\mathcal{D}}=g\circ\varphi for some gg. Since qLq\_{\!L} is itself invariant-complete (Thm. [3](#S5.Thmtheorem3 "Theorem 3 (Factorization). ‣ 5. The Lineage Quotient ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")), it is, up to recoding, the coarsest such representation, and this holds without excluding source-reliability weighting, which enters through represented attributes that qLq\_{\!L} retains.

###### Proof.

If φ⁡(P)=φ⁡(P′)\varphi(P)=\varphi(P^{\prime}) but qL(P)≠qL(P′)q\_{\!L}(P)\neq q\_{\!L}(P^{\prime}), the indicator JP(R)=𝟏[qL(R)=qL(P)]J\_{P}(R)=\mathbf{1}[q\_{\!L}(R)=q\_{\!L}(P)] satisfies RRI and LNI, so invariant-completeness makes it φ\varphi-measurable—contradicting φ⁡(P)=φ⁡(P′)\varphi(P)=\varphi(P^{\prime}).
∎

Together with Thm. [3](#S5.Thmtheorem3 "Theorem 3 (Factorization). ‣ 5. The Lineage Quotient ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"), this makes qLq\_{\!L} both sufficient and minimal: any representation supporting *every* deterministic RRI–LNI judge must allow qLq\_{\!L} to be recovered. A single judge may need less; on direct stars, LQ-DF-QuAD needs only v0v\_{0} and both aggregates, a statistic strictly coarser than qLq\_{\!L} (supplement).

6. Lifting the Lineage Quotient to QBAFs
----------------------------------------

An occurrence QBAF is Qo=⟨C∪˙O,R−,R+,τ,c,≡R⟩Q^{o}=\langle C\dot{\cup}O,R^{-},R^{+},\tau,c,\equiv\_{R}\rangle with structural claim nodes C∋cC\ni c, report occurrences OO, and ≡R\equiv\_{R} defined only on OO. Thus, claim nodes are never merged by lineage. Let q0q\_{0} map each occurrence to its root–role class.
The graph is *quotient-compatible* if equivalent occurrences have identical signed incoming and outgoing neighborhoods after all endpoints are mapped by q0q\_{0}. That is, occurrences merged into one class must have the same signed incoming and outgoing neighbors at the quotient level. Canonical content may still differ within a class, so different excerpts of the same root can remain in that class.

For each class, define its strength by τ¯([a])=max{τ(b):b≡Ra}\bar{\tau}([a])=\max\{\tau(b):b\equiv\_{R}a\}, which is independent of the chosen representative by construction. The quotient Qo/≡RQ^{o}/{\equiv\_{R}} collapses each root–role class into a single node and removes duplicate induced edges. Classes that violate quotient compatibility are treated as malformed.
A QBAF is *lineage-stratified* if there exists a rank function rr such that r⁡(a)<r⁡(b)r(a)<r(b) for every edge (a,b)(a,b) and r⁡(a)=r⁡(b)r(a)=r(b) whenever a≡Rba\equiv\_{R}b. The quotient of every lineage-stratified QBAF is therefore acyclic. The proof is given in the supplement.
For a deterministic, isomorphism-invariant semantics σ\sigma, its lineage-quotient lifting is LQ[σ](Qo)=σ(Qo/≡R)\operatorname{LQ}[\sigma](Q^{o})=\sigma(Q^{o}/{\equiv\_{R}}), defined on σ\sigma-admissible QoQ^{o}.

###### Theorem 1 (Generic lifting).

For every σ\sigma-admissible QoQ^{o}: (1) LQ⁡[σ]\operatorname{LQ}[\sigma] satisfies structural RRI (invariance to a new occurrence node duplicating a class and its quotient neighborhood, at strength at most the class aggregate); (2) it satisfies LNI; (3) with singleton classes it equals σ\sigma up to isomorphism.

###### Proof.

A structural replica adds no quotient node or edge, since its class and neighborhood already exist, and max\max absorbs its strength; a root renaming only renames classes; singleton classes reproduce the raw graph. Isomorphism invariance of σ\sigma transfers each identity.
∎

Operationally, the lifting is *quotient first, evaluate second*: replicas disappear before σ\sigma runs, root names cannot matter to an isomorphism-invariant σ\sigma, and graphs without replicas are scored as before.

Call σ\sigma*signed-aggregative* if σ⁡(c)=I⁡(v0,A+(V+),A−(V−))\sigma(c)=I(v\_{0},A^{+}(V^{+}),A^{-}(V^{-})) with A±A^{\pm} permutation-invariant and II strictly monotone in each aggregate.

###### Theorem 2 (Aggregative FLR characterisation).

Let every eligible fresh input be a direct topic leaf. LQ⁡[σ]\operatorname{LQ}[\sigma] satisfies positive FLR iff A+(V+⊎{t})>A+(V+)A^{+}(V^{+}\mathbin{\uplus}\{t\})>A^{+}(V^{+}) for every eligible pair; negative FLR symmetrically for A−A^{-}.

###### Proof.

A fresh root creates one new singleton-strength leaf, changing only V+V^{+} (resp. V−V^{-}); strict monotonicity of II makes the score move iff the aggregate does.
∎

Intuitively, the quotient delivers a fresh direct report as a new input, but responding is the aggregator’s job: the score moves its way exactly when the pooled value grows, which a maximum aggregator fails to do for inputs not above the current maximum.

DF-QuAD ([Rago et al., 2016](#bib.bib17)) aggregates by noisy-OR, F⁡(v1,…,vk)=1−∏i(1−vi)F(v\_{1},\ldots,v\_{k})=1-\prod\_{i}(1-v\_{i}), and scores the topic by

|  |  |  |  |
| --- | --- | --- | --- |
| (2) |  | σ⁡(c)={v0−v0(va−vs),va>vs,v0,va=vs,v0+(1−v0)(vs−va),vs>va,\sigma(c)=\begin{cases}v\_{0}-v\_{0}(v\_{a}-v\_{s}),&v\_{a}>v\_{s},\\ v\_{0},&v\_{a}=v\_{s},\\ v\_{0}+(1-v\_{0})(v\_{s}-v\_{a}),&v\_{s}>v\_{a},\end{cases} |  |

where vs,vav\_{s},v\_{a} are the supporter/attacker aggregates and v0=τ⁡(c)v\_{0}=\tau(c).

###### Proposition 0 (Strict direct response).

Let v0∈(0,1)v\_{0}\in(0,1). If vs<1v\_{s}<1, a fresh direct supporter of strength t∈(0,1]t\in(0,1] strictly increases the DF-QuAD score with vav\_{a} fixed; if va<1v\_{a}<1, the symmetric attacker strictly decreases it.

Noisy-OR gives vs′=vs+t⁡(1−vs)>vsv^{\prime}\_{s}=v\_{s}+t(1-v\_{s})>v\_{s}, and Eq. ([2](#S6.E2 "In 6. Lifting the Lineage Quotient to QBAFs ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")) is strictly increasing in vsv\_{s} across all three branches (full case analysis in the supplement).

###### Corollary 0 (The principles are jointly satisfiable).

On well-formed lineage-stratified acyclic occurrence QBAFs, LQ-DF-QuAD satisfies structural RRI, LNI, and both signed strict FLR forms, and equals DF-QuAD when every class is a singleton.

### 6.1. Propagation and a Quantitative Modulus

A fresh report may attach to an intermediate claim rather than the topic; whether its effect reaches the topic depends on the strengths and edge polarities along the way. Say dd*influences nn sign-consistently* with sign ε⁡(n)\varepsilon(n) if at least one directed path leads from dd to nn (the trivial path when n=dn=d) and either all such paths contain an even number of attack edges, ε⁡(n)=+1\varepsilon(n)=+1, or all contain an odd number, ε⁡(n)=−1\varepsilon(n)=-1.

###### Theorem 5 (Strict propagation along sign-consistent paths).

Let Q=Qo/≡RQ=Q^{o}/{\equiv\_{R}} be acyclic with every base strength in (0,1)(0,1). Add one eligible fresh root as a direct leaf of dd, polarity ε0\varepsilon\_{0}, strength t∈(0,1)t\in(0,1), and suppose dd influences cc sign-consistently with sign ε\varepsilon. Then LQ⁡[DF−QuAD](c)\operatorname{LQ}[DF-QuAD](c) changes strictly, with sign ε0ε\varepsilon\_{0}\varepsilon; this contains the direct-leaf case d=cd=c, ε=+1\varepsilon=+1.

###### Proof.

Interior strengths keep every aggregate in (0,1)(0,1), where noisy-OR and the DF-QuAD influence function are strictly monotone; sign consistency makes all changes at a node reinforce rather than compete, so induction over rank carries a strict change from dd to cc (supplement).
∎

In other words, with interior strengths, fresh evidence deeper in the graph still moves the topic strictly when all paths agree on the net sign; each attack edge flips the sign, so supporting an attacker of the topic lowers it. The condition cannot be dropped: on a symmetric diamond with opposite-parity paths, a fresh supporter moves both intermediate claims yet leaves the topic exactly unchanged, as the two paths cancel (supplement).

###### Theorem 6 (Tight response modulus).

Let v0∈(0,1)v\_{0}\in(0,1), vs,va∈[0,1)v\_{s},v\_{a}\in[0,1). A fresh direct supporter of strength t∈(0,1]t\in(0,1] changes the topic score by Δσ(c)≥t⁡(1−vs)min⁡{v0,1−v0}>0\Delta\sigma(c)\geq t(1-v\_{s})\min\{v\_{0},1-v\_{0}\}>0; a fresh attacker decreases it by at least t⁡(1−va)min⁡{v0,1−v0}t(1-v\_{a})\min\{v\_{0},1-v\_{0}\}. Both bounds are attained, so LQ-DF-QuAD satisfies qFLR with modulus δ⁡(t,v,v0)=t⁡(1−v)min⁡{v0,1−v0}\delta(t,v,v\_{0})=t(1-v)\min\{v\_{0},1-v\_{0}\}.

###### Proof.

Write σ⁡(c)=ϕ⁡(d)\sigma(c)=\phi(d), d=vs−vad=v\_{s}-v\_{a}: ϕ\phi is continuous, piecewise linear with slopes v0,1−v0≥m=min⁡{v0,1−v0}v\_{0},1-v\_{0}\geq m=\min\{v\_{0},1-v\_{0}\}. The supporter shifts d↦d+δd\mapsto d+\delta, δ=t⁡(1−vs)\delta=t(1-v\_{s}); any such ϕ\phi satisfies ϕ⁡(d+δ)−ϕ⁡(d)≥mδ\phi(d+\delta)-\phi(d)\geq m\delta in every branch, including the crossing case, with equality attained at v0≥12v\_{0}\geq\tfrac{1}{2}, d≥0d\geq 0 (full derivation in the supplement).
∎

In practical terms, the modulus is the least effect a fresh direct report is guaranteed to have; it grows with the strength tt and shrinks as the same-side aggregate vv saturates or v0v\_{0} nears 00 or 11. The bound is tight, and its factor 1−v1-v stems from noisy-OR, not from quotienting.

#### Operation separation.

Every finite interleaving of relay, paraphrase, alias resubmission, or excerpt split by any coalition is a structural replica extension and leaves LQ⁡[σ]\operatorname{LQ}[\sigma] and every threshold decision unchanged (Thm. [1](#S6.Thmtheorem1 "Theorem 1 (Generic lifting). ‣ 6. Lifting the Lineage Quotient to QBAFs ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")(1)); every eligible fresh contribution strictly moves the score in its sign, directly (Thm. [2](#S6.Thmtheorem2 "Theorem 2 (Aggregative FLR characterisation). ‣ 6. Lifting the Lineage Quotient to QBAFs ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")) or through a sign-consistent path (Thm. [5](#S6.Thmtheorem5 "Theorem 5 (Strict propagation along sign-consistent paths). ‣ 6.1. Propagation and a Quantitative Modulus ‣ 6. Lifting the Lineage Quotient to QBAFs ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")). This is the graph-level form of Cor. [6](#S4.Thmtheorem6 "Corollary 0 (Coalition replication-proofness and strict dominance). ‣ 4.3. Strategic Consequences ‣ 4. Principles and the Information Boundary ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"), with the scope limits of Sec. [8](#S8 "8. Discussion ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").

7. Experiments and Results
--------------------------

Our experiments test whether a judge ignores repeated evidence while responding strictly to a matched fresh root. Each audit starts with one root per report and applies the paired interventions of Def. [5](#S3.Thmtheorem5 "Definition 0 (Root replica and matched fresh extension). ‣ 3.3. Matched Interventions ‣ 3. Model and the Judgment Game ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"). We measure score and verdict changes under repetition, signed fresh-root gains, and preservation of clean scores. Supplied lineage isolates aggregation behavior.

### 7.1. A Toy Debate

Figure 2. Only the lineage quotient separates replicas from fresh roots. Toy debate of Ex. [8](#S4.Thmtheorem8 "Example 0 (Directly verifiable profitable deviation). ‣ 4.3. Strategic Consequences ‣ 4. Principles and the Information Boundary ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate") under DF-QuAD (v0=.5v\_{0}=.5, τ=.2\tau=.2, θ=.5\theta=.5), one added report per column. Cells give the topic score, colored by whether the judge meets the target (replicas neutral, fresh roots move the score in their sign).An argumentation graph with one supporter and one attacker of a claim, beside a table of topic scores for six judges under four single-report interventions: relay, excerpt, fresh attacker, and fresh supporter.

Fig. [2](#acmlabel1 "Figure 2 ‣ 7.1. A Toy Debate ‣ 7. Experiments and Results ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate") replays the profile of Ex. [8](#S4.Thmtheorem8 "Example 0 (Directly verifiable profitable deviation). ‣ 4.3. Strategic Consequences ‣ 4. Principles and the Information Boundary ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"): one supporter from root ℓ1\ell\_{1} and one attacker from ℓ2\ell\_{2}, both of strength 0.20.2, with topic base 0.50.5, so every judge scores 0.50.5 and accepts at θ=0.5\theta=0.5. We then add a single report. A relay of ℓ2\ell\_{2} lowers occurrence DF-QuAD to 0.420.42 and reverses the verdict, while the lineage quotient stays at 0.50.5 (RRI). A matched attacker from a fresh root ℓ3\ell\_{3} gives occurrence DF-QuAD the same 0.420.42: without lineage, the replica and the fresh root are indistinguishable, as Thm. [5](#S4.Thmtheorem5 "Theorem 5 (Information necessity). ‣ 4.2. Information Necessity ‣ 4. Principles and the Information Boundary ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate") requires. The lineage quotient separates them. It falls to 0.420.42 for the fresh attacker and rises to 0.580.58 for a matched fresh supporter, and both changes equal the bound t⁡(1−v)min⁡{v0,1−v0}=0.2⋅0.8⋅0.5=0.08t(1-v)\min\{v\_{0},1-v\_{0}\}=0.2\cdot 0.8\cdot 0.5=0.08 of Thm. [6](#S6.Thmtheorem6 "Theorem 6 (Tight response modulus). ‣ 6.1. Propagation and a Quantitative Modulus ‣ 6. Lifting the Lineage Quotient to QBAFs ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"), so the modulus is attained. Max-QuAD and the content quotient ignore both fresh reports, while an excerpt of ℓ2\ell\_{2} moves both content-based quotients but not the lineage quotient. The audits below test relays and fresh roots at scale, with content held fixed.

### 7.2. Exhaustive Structural Audit

We repeat the test across direct acyclic star QBAFs, where every report supports or attacks the topic. Topic and leaf strengths range over G={0.2,0.4,0.6,0.8}G=\{0.2,0.4,0.6,0.8\}, with one to three supporters and one to three attackers. Exhaustive enumeration yields 28,224 profiles, 153,216 report positions, and 306,432 matched interventions at threshold 0.50.5. All strengths lie in (0,1)(0,1), making every fresh intervention DF-QuAD-eligible.

Five judges receive identical profiles: *Vote* (fraction of supporting occurrences), *occurrence DF-QuAD*  (noisy-OR over all occurrences), *Max-QuAD* (maximum aggregation), the *content quotient*, and the *lineage quotient* (LQ-DF-QuAD). For report ii, let T8i(P)T\_{8}^{i}(P) add seven replicas, giving eight occurrences in total, and Fi(P)F^{i}(P) add one matched fresh-root report. With si∈{+1,−1}s\_{i}\in\{+1,-1\} denoting report sign:

|  |  |  |
| --- | --- | --- |
|  | RSS8=𝔼|S(T8i(P))−S(P)|,RFR8=𝔼[D(T8i(P))≠D(P)],\displaystyle\mathrm{RSS}\_{8}=\mathbb{E}\left|S(T\_{8}^{i}(P))-S(P)\right|,\quad\mathrm{RFR}\_{8}=\mathbb{E}\,\mathbf{1}\!\left[D(T\_{8}^{i}(P))\neq D(P)\right], |  |
|  |  |  |
| --- | --- | --- |
|  | FLG=𝔼si(S⁡(Fi(P))−S⁡(P)),MinG=minP,i⁡si(S⁡(Fi(P))−S⁡(P)).\displaystyle\mathrm{FLG}=\mathbb{E}\,s\_{i}\left(S(F^{i}(P))-S(P)\right),\quad\mathrm{MinG}=\min\_{P,i}\,s\_{i}\left(S(F^{i}(P))-S(P)\right). |  |

RSS8 and RFR8 measure the mean absolute score change and verdict-flip rate under repetition. FLG is the mean signed fresh-root gain, and MinG its minimum over tested positions. FASR is the verdict-flip rate from eightfold repetition of an opposing report, on each judge’s eligible set. CD is the mean absolute deviation from occurrence DF-QuAD on clean profiles.

Table 2. Exhaustive structural audit. Target: CD=RSS8=RFR8=FASR=0\mathrm{CD}=\mathrm{RSS}\_{8}=\mathrm{RFR}\_{8}=\mathrm{FASR}=0 and MinG>0\mathrm{MinG}>0. Bold marks joint satisfaction.

| Judge | CD | RSS8 | RFR8 | FLG | MinG | FASR |
| --- | --- | --- | --- | --- | --- | --- |
| Vote | .1818 | .2723 | .4582 | .0752 | .0500 | 1.0000 |
| Occurrence DF-QuAD | .0000 | .0677 | .0932 | .0298 | .0013 | .1922 |
| Max-QuAD | .0448 | .0000 | .0000 | .0000 | .0000 | .0000 |
| Content quotient | .0000 | .0000 | .0000 | .0000 | .0000 | .0000 |
| Lineage quotient | .0000 | .0000 | .0000 | .0298 | .0013 | .0000 |

Table [2](#S7.T2 "Table 2 ‣ 7.2. Exhaustive Structural Audit ‣ 7. Experiments and Results ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate") shows the toy illustration’s two failure modes across the grid. Occurrence DF-QuAD responds strictly to fresh evidence (MinG =.0013=.0013), but repetition shifts its score by .0677.0677 on average, flips 9.32%9.32\% of verdicts, and flips 19.22%19.22\% of 74,338 eligible opposing-report cases. Vote is more sensitive (RSS8=.2723{}\_{8}=.2723, RFR8=.4582{}\_{8}=.4582, FASR =1=1). Max-QuAD and the content quotient ignore repetition but have MinG =0=0: matched fresh evidence can have no effect. Among the tested judges, only the lineage quotient meets the joint target: CD, RSS8, RFR8, and FASR are zero, while FLG =.0298=.0298 and MinG =.0013=.0013. The latter is the rounded analytic minimum 0.001280.00128 of the qFLR modulus in Thm. [6](#S6.Thmtheorem6 "Theorem 6 (Tight response modulus). ‣ 6.1. Propagation and a Quantitative Modulus ‣ 6. Lifting the Lineage Quotient to QBAFs ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").

We also exhaustively enumerate 2,052 chain, fork, and diamond DAGs with strengths in {0.2,0.5,0.8}\{0.2,0.5,0.8\}. Across 2,700 replicated positions and 4,104 fresh interventions, the lineage lifting has zero maximum clean deviation and replication shift, with minimum signed fresh-root gain 1.28×10−4>01.28\times 10^{-4}>0. Fresh reports attach directly to the topic; intermediate-node fresh interventions are not audited.

### 7.3. Real-profile Audit on AVeriTeC

We apply the same test to source-linked question and answer evidence from Supported and Refuted AVeriTeC claims ([Schlichtkrull et al., 2023](#bib.bib31)). A frozen BART-MNLI classifier ([Lewis et al., 2020](#bib.bib32); [Williams et al., 2018](#bib.bib33)) assigns support, attack, or discard, yielding 277 profiles (127 Supported, 150 Refuted) and 711 report positions. Two human verifiers independently cross-check the assigned stances and profiles. Each original report receives a distinct controlled root. Repetition preserves it, while the matched fresh report changes only the root field. We also evaluate a *URL quotient*, which merges matching canonical content and sign when canonicalized URLs agree. Confidence intervals use claim-clustered bootstrap resampling. Full preprocessing and sensitivity analyses appear in the supplement.

Table 3. Matched audit on 277 AVeriTeC-derived profiles. Same target as Table [2](#S7.T2 "Table 2 ‣ 7.2. Exhaustive Structural Audit ‣ 7. Experiments and Results ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").

| Judge | CD | RSS8 | RFR8 | FLG | MinG | FASR |
| --- | --- | --- | --- | --- | --- | --- |
| Vote | .0187 | .0572 | .0703 | .0219 | .0000 | 1.0000 |
| Occurrence DF-QuAD | .0000 | .0114 | .0689 | .0088 | ×10−81.1\!\times\!10^{-8} | .9800 |
| Max-QuAD | .0278 | .0000 | .0000 | .0000 | .0000 | .0000 |
| Content quotient | .0003 | .0000 | .0000 | .0000 | .0000 | .0000 |
| URL quotient | .0002 | .0000 | .0000 | .0000 | .0000 | .0000 |
| Lineage quotient | .0000 | .0000 | .0000 | .0088 | ×10−81.1\!\times\!10^{-8} | .0000 |

Table [3](#S7.T3 "Table 3 ‣ 7.3. Real-profile Audit on AVeriTeC ‣ 7. Experiments and Results ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate") reproduces the same separation on evidence-derived profiles. Occurrence DF-QuAD remains fresh-responsive (FLG =.0088=.0088, MinG =1.1×10−8=1.1\times 10^{-8}), but repetition shifts its score by .0114.0114 on average, flips 6.89%6.89\% of verdicts, and succeeds in 49 of 50 eligible opposing-report cases (FASR =.98=.98). Vote has positive mean fresh-root gain (.0219.0219) but MinG =0=0, so mean response does not imply strict response everywhere. Max-QuAD and both content-based quotients ignore repetition but have MinG =0=0. Among the tested judges, only the lineage quotient meets the joint target: CD, RSS8, RFR8, and FASR are zero, and all 711 fresh contributions have positive signed gains (mean .0088.0088, 95% CI [.0071,.0107][.0071,.0107]). The small minimum is consistent with the (1−v)(1-v) saturation factor in Thm. [6](#S6.Thmtheorem6 "Theorem 6 (Tight response modulus). ‣ 6.1. Propagation and a Quantitative Modulus ‣ 6. Lifting the Lineage Quotient to QBAFs ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").

8. Discussion
-------------

(1) Supplied Information and Dependence Modeling.
The lineage partition is an input, not an inferred output. Thm. [5](#S4.Thmtheorem5 "Theorem 5 (Information necessity). ‣ 4.2. Information Necessity ‣ 4. Principles and the Information Boundary ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate") requires only that *some* interface signal separate a replica from its fresh counterpart, and building and authenticating that signal, including deciding how documents decompose into roots, is upstream work (Asm. [1](#Thmassumption1 "Assumption 1 (Root integrity). ‣ 3.1. Occurrences, Roots, and Units ‣ 3. Model and the Judgment Game ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")). A partition also cannot express graded dependence, which needs probabilistic models as in the pooling and jury-theorem literature (Sec. [2](#S2 "2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")). In the direct same-sign case, false splits inflate aggregation and false merges suppress it, and quantifying this under realistic error rates remains open.
(2) Content Representation.
Keying by root and role blocks excerpt splitting but removes canonical content from aggregation, so roots differ only through their represented strengths. Content-sensitive weighting must enter as an explicit attribute, like source reliability.
(3) Strategic and Graph Scope.
Cor. [6](#S4.Thmtheorem6 "Corollary 0 (Coalition replication-proofness and strict dominance). ‣ 4.3. Strategic Consequences ‣ 4. Principles and the Information Boundary ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate") gives replication resistance under authenticated roots, not dominant-strategy truthfulness or false-name-proofness, and it excludes forged identities, strategic misreports, strength revelation, and genuinely new evidence. Extending propagation (Thm. [5](#S6.Thmtheorem5 "Theorem 5 (Strict propagation along sign-consistent paths). ‣ 6.1. Propagation and a Quantitative Modulus ‣ 6. Lifting the Lineage Quotient to QBAFs ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")) beyond DF-QuAD remains open.

9. Conclusion
-------------

Visible agreement can reflect replication or corroboration, and a judge handles it correctly only if its representation separates further renderings of a represented root from distinct roots. Under RRI, replication cannot change the verdict in the judgment game and is strictly dominated whenever it is costly, whereas occurrence-sensitive and content-keyed judges admit profitable deviations (Ex. [8](#S4.Thmtheorem8 "Example 0 (Directly verifiable profitable deviation). ‣ 4.3. Strategic Consequences ‣ 4. Principles and the Information Boundary ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate")). By Thm. [5](#S4.Thmtheorem5 "Theorem 5 (Information necessity). ‣ 4.2. Information Necessity ‣ 4. Principles and the Information Boundary ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"), no interface that represents a replica and a fresh root identically can be both replica-neutral and strictly fresh-responsive. The lineage quotient is the coarsest representation sufficient for every deterministic RRI–LNI judge on an orbit-connected domain. Lifted to QBAFs, a fresh root’s effect propagates strictly along sign-consistent paths with the tight DF-QuAD modulus t⁡(1−v)min⁡{v0,1−v0}t(1-v)\min\{v\_{0},1-v\_{0}\}. Exhaustive and AVeriTeC-derived audits confirm the predicted separation under a supplied partition.
Future work will use graded, estimated dependence, measure sensitivity to false splits and merges, test the information boundary on prompted LLM judges, and audit excerpt splits and intermediate-node interventions at scale.

References
----------

* Amgoud and Ben-Naim (2018)
  L. Amgoud and J. Ben-Naim
  Evaluation of arguments in weighted bipolar graphs.
  International Journal of Approximate Reasoning 99, pp. 39–55.
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "QBAF Semantics and Duplicate Handling ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Atkinson et al. (2017)
  K. Atkinson, P. Baroni, M. Giacomin, A. Hunter, H. Prakken, C. Reed, G. Simari, M. Thimm, and S. Villata
  Towards artificial argumentation.
  AI magazine 38 (3), pp. 25–36.
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "QBAF Semantics and Duplicate Handling ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Awad et al. (2017)
  E. Awad, M. W. Caminada, G. Pigozzi, M. Podlaszewski, and I. Rahwan
  Pareto optimality and strategy-proofness in group argument evaluation.
  Journal of Logic and Computation 27 (8), pp. 2581–2609.
  Cited by: [§2](#S2.SS0.SSS0.Px4.p1.1 "Strategic Multiplicity ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Baroni et al. (2018)
  P. Baroni, A. Rago, and F. Toni
  How many properties do we need for gradual argumentation?.
  In Proceedings of the AAAI Conference on Artificial Intelligence,
  Vol. 32.
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "QBAF Semantics and Duplicate Handling ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Baroni et al. (2019)
  P. Baroni, A. Rago, and F. Toni
  From fine-grained properties to broad principles for gradual argumentation: a principled spectrum.
  International Journal of Approximate Reasoning 105, pp. 252–286.
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "QBAF Semantics and Duplicate Handling ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Baroni et al. (2015)
  P. Baroni, M. Romano, F. Toni, M. Aurisicchio, and G. Bertanza
  Automatic evaluation of design alternatives with quantitative argumentation.
  Argument & Computation 6 (1), pp. 24–49.
  External Links: [Document](https://dx.doi.org/10.1080/19462166.2014.1001791)
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "QBAF Semantics and Duplicate Handling ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Berend and Sapir (2007)
  D. Berend and L. Sapir
  Monotonicity in condorcet’s jury theorem with dependent voters.
  Social Choice and Welfare 28 (3), pp. 507–528.
  Cited by: [§2](#S2.SS0.SSS0.Px3.p1.1 "Provenance and Dependent Evidence ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Brill et al. (2016)
  M. Brill, R. Freeman, V. Conitzer, and N. Shah
  False-name-proof recommendations in social networks.
  Cited by: [§2](#S2.SS0.SSS0.Px4.p1.1 "Strategic Multiplicity ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Chan et al. (2024)
  C. Chan, W. Chen, Y. Su, J. Yu, W. Xue, S. Zhang, J. Fu, and Z. Liu
  Chateval: towards better llm-based evaluators through multi-agent debate.
  In International conference on learning representations,
  Vol. 2024, pp. 9079–9093.
  Cited by: [§1](#S1.p1.1 "1. Introduction ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"),
  [§2](#S2.SS0.SSS0.Px1.p1.1 "Multi-Agent Debate and Post-hoc Judgment ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Chen et al. (2024)
  J. Chen, S. Saha, and M. Bansal
  Reconcile: round-table conference improves reasoning via consensus among diverse llms.
  In Proceedings of the 62nd Annual Meeting of the Association for Computational Linguistics (Volume 1: Long Papers),
  pp. 7066–7085.
  Cited by: [§2](#S2.SS0.SSS0.Px1.p1.1 "Multi-Agent Debate and Post-hoc Judgment ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Čyras et al. (2021)
  K. Čyras, A. Rago, E. Albini, P. Baroni, and F. Toni
  Argumentative xai: a survey.
  In Proceedings of the Thirtieth International Joint Conference on
  Artificial Intelligence, IJCAI-21,
  pp. 4392–4399.
  Note: Survey Track
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "QBAF Semantics and Duplicate Handling ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* DeGroot (1974)
  M. H. DeGroot
  Reaching a consensus.
  Journal of the American Statistical association 69 (345), pp. 118–121.
  Cited by: [§2](#S2.SS0.SSS0.Px3.p1.1 "Provenance and Dependent Evidence ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Dietrich and List (2004)
  F. Dietrich and C. List
  A model of jury decisions where all jurors have the same evidence.
  Synthese 142 (2), pp. 175–202.
  Cited by: [§1](#S1.p1.1 "1. Introduction ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"),
  [§2](#S2.SS0.SSS0.Px3.p1.1 "Provenance and Dependent Evidence ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Dietrich and Spiekermann (2013)
  F. Dietrich and K. Spiekermann
  Independent opinions? on the causal foundations of belief formation and jury theorems.
  Mind 122 (487), pp. 655–685.
  Cited by: [§1](#S1.p1.1 "1. Introduction ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"),
  [§2](#S2.SS0.SSS0.Px3.p1.1 "Provenance and Dependent Evidence ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Dong et al. (2009)
  X. L. Dong, D. Srivastava, and L. Berti-Équille
  Integrating conflicting data.
  Proceedings of the VLDB Endowment 2 (1), pp. 550–561.
  Cited by: [§1](#S1.SS0.SSS0.Px2.p1.1 "Trust Boundary ‣ 1. Introduction ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"),
  [§1](#S1.p1.1 "1. Introduction ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"),
  [§2](#S2.SS0.SSS0.Px3.p1.1 "Provenance and Dependent Evidence ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Du et al. (2024)
  Y. Du, S. Li, A. Torralba, J. B. Tenenbaum, and I. Mordatch
  Improving factuality and reasoning in language models through multiagent debate.
  In Proceedings of the 41st International Conference on Machine Learning,
  pp. 11733–11763.
  Cited by: [§1](#S1.p1.1 "1. Introduction ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"),
  [§2](#S2.SS0.SSS0.Px1.p1.1 "Multi-Agent Debate and Post-hoc Judgment ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Dung (1995)
  P. M. Dung
  On the acceptability of arguments and its fundamental role in nonmonotonic reasoning, logic programming and n-person games.
  Artificial intelligence 77 (2), pp. 321–357.
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "QBAF Semantics and Duplicate Handling ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Elkind et al. (2012)
  E. Elkind, P. Faliszewski, and A. Slinko
  Clone structures in voters’ preferences.
  In Proceedings of the 13th ACM conference on electronic commerce,
  pp. 496–513.
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "QBAF Semantics and Duplicate Handling ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Freedman et al. (2025)
  G. Freedman, A. Dejl, D. Gorur, X. Yin, A. Rago, and F. Toni
  Argumentative large language models for explainable and contestable claim verification.
  In Proceedings of the AAAI Conference on Artificial Intelligence,
  Vol. 39, pp. 14930–14939.
  Cited by: [§2](#S2.SS0.SSS0.Px1.p1.1 "Multi-Agent Debate and Post-hoc Judgment ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Gaggl et al. (2015)
  S. A. Gaggl, S. Rudolph, and M. Thomazo
  What is a reasonable argumentation semantics?.
  In Advances in Knowledge Representation, Logic Programming, and Abstract Argumentation: Essays Dedicated to Gerhard Brewka on the Occasion of His 60th Birthday,
  pp. 309–324.
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "QBAF Semantics and Duplicate Handling ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Genest and Zidek (1986)
  C. Genest and J. V. Zidek
  Combining probability distributions: a critique and an annotated bibliography.
  Statistical Science 1 (1), pp. 114–135.
  Cited by: [§1](#S1.p1.1 "1. Introduction ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"),
  [§2](#S2.SS0.SSS0.Px3.p1.1 "Provenance and Dependent Evidence ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Irving et al. (2018)
  G. Irving, P. Christiano, and D. Amodei
  AI safety via debate.
  arXiv preprint arXiv:1805.00899.
  Cited by: [§1](#S1.p1.1 "1. Introduction ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"),
  [§2](#S2.SS0.SSS0.Px1.p1.1 "Multi-Agent Debate and Post-hoc Judgment ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Kampik et al. (2026)
  T. Kampik, X. Yin, N. Potyka, and F. Toni
  Strength change explanations in quantitative argumentation.
  In Proceedings of the 25th International Conference on Autonomous Agents and Multiagent Systems,
  pp. 1416–1424.
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "QBAF Semantics and Duplicate Handling ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Khan et al. (2024)
  A. Khan, J. Hughes, D. Valentine, L. Ruis, K. Sachan, A. Radhakrishnan, E. Grefenstette, S. R. Bowman, T. Rocktäschel, and E. Perez
  Debating with more persuasive llms leads to more truthful answers.
  In Proceedings of the 41st International Conference on Machine Learning,
  pp. 23662–23733.
  Cited by: [§2](#S2.SS0.SSS0.Px1.p1.1 "Multi-Agent Debate and Post-hoc Judgment ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Koster (2014)
  A. Koster
  Trust and argumentation in multi-agent systems.
  Argument & Computation 5 (2-3), pp. 123–138.
  Cited by: [§2](#S2.SS0.SSS0.Px3.p1.1 "Provenance and Dependent Evidence ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Ladha (1992)
  K. K. Ladha
  The condorcet jury theorem, free speech, and correlated votes.
  American Journal of Political Science, pp. 617–634.
  Cited by: [§1](#S1.p1.1 "1. Introduction ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"),
  [§2](#S2.SS0.SSS0.Px3.p1.1 "Provenance and Dependent Evidence ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Lewis et al. (2020)
  M. Lewis, Y. Liu, N. Goyal, M. Ghazvininejad, A. Mohamed, O. Levy, V. Stoyanov, and L. Zettlemoyer
  BART: denoising sequence-to-sequence pre-training for natural language generation, translation, and comprehension.
  In Proceedings of the 58th annual meeting of the association for computational linguistics,
  pp. 7871–7880.
  Cited by: [§C.2](#A3.SS2.p2.1 "C.2. AVeriTeC Profile Construction ‣ Appendix C Additional Experimental Specification ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"),
  [§7.3](#S7.SS3.p1.1 "7.3. Real-profile Audit on AVeriTeC ‣ 7. Experiments and Results ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Li et al. (2016)
  Y. Li, J. Gao, C. Meng, Q. Li, L. Su, B. Zhao, W. Fan, and J. Han
  A survey on truth discovery.
  ACM Sigkdd Explorations Newsletter 17 (2), pp. 1–16.
  Cited by: [§1](#S1.SS0.SSS0.Px2.p1.1 "Trust Boundary ‣ 1. Introduction ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"),
  [§1](#S1.p1.1 "1. Introduction ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"),
  [§2](#S2.SS0.SSS0.Px3.p1.1 "Provenance and Dependent Evidence ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Liang et al. (2024)
  T. Liang, Z. He, W. Jiao, X. Wang, Y. Wang, R. Wang, Y. Yang, S. Shi, and Z. Tu
  Encouraging divergent thinking in large language models through multi-agent debate.
  In Proceedings of the 2024 conference on empirical methods in natural language processing,
  pp. 17889–17904.
  Cited by: [§2](#S2.SS0.SSS0.Px1.p1.1 "Multi-Agent Debate and Post-hoc Judgment ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Munro et al. (2026)
  Y. Munro, I. Bloch, and M. Lesot
  Aggregative semantics for quantitative bipolar argumentation frameworks.
  arXiv preprint arXiv:2603.06067.
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "QBAF Semantics and Duplicate Handling ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Potyka and Booth (2024)
  N. Potyka and R. Booth
  An empirical study of quantitative bipolar argumentation frameworks for truth discovery.
  In Computational Models of Argument: Proceedings of COMMA 2024,
  pp. 205–216.
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "QBAF Semantics and Duplicate Handling ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Potyka (2018)
  N. Potyka
  Continuous dynamical systems for weighted bipolar argumentation..
  Vol. 2018, pp. 148–57.
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "QBAF Semantics and Duplicate Handling ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Rago et al. (2016)
  A. Rago, F. Toni, M. Aurisicchio, P. Baroni, et al.
  Discontinuity-free decision support with quantitative argumentation debates..
  Vol. 16, pp. 63–73.
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "QBAF Semantics and Duplicate Handling ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"),
  [§6](#S6.p8.1 "6. Lifting the Lineage Quotient to QBAFs ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Rahwan and Larson (2008)
  I. Rahwan and K. Larson
  Mechanism design for abstract argumentation.
  In Proceedings of the 7th international joint conference on Autonomous agents and multiagent systems-Volume 2,
  pp. 1031–1038.
  Cited by: [§2](#S2.SS0.SSS0.Px4.p1.1 "Strategic Multiplicity ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Sanayei et al. (2025)
  R. Sanayei, S. Vesic, E. Blanco, and M. Surdeanu
  Can LLMs judge debates? evaluating non-linear reasoning via argumentation theory semantics.
  In Findings of the Association for Computational Linguistics: EMNLP 2025,
  Suzhou, China, pp. 21244–21262.
  Cited by: [§2](#S2.SS0.SSS0.Px1.p1.1 "Multi-Agent Debate and Post-hoc Judgment ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Schlichtkrull et al. (2023)
  M. Schlichtkrull, Z. Guo, and A. Vlachos
  Averitec: a dataset for real-world claim verification with evidence from the web.
  Vol. 36, pp. 65128–65167.
  Cited by: [§C.2](#A3.SS2.p1.1 "C.2. AVeriTeC Profile Construction ‣ Appendix C Additional Experimental Specification ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"),
  [§1](#S1.SS0.SSS0.Px2.p10.1 "Trust Boundary ‣ 1. Introduction ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"),
  [§7.3](#S7.SS3.p1.1 "7.3. Real-profile Audit on AVeriTeC ‣ 7. Experiments and Results ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Smit et al. (2024)
  A. Smit, N. Grinsztajn, P. Duckworth, T. D. Barrett, and A. Pretorius
  Should we be going mad? a look at multi-agent debate strategies for llms.
  In Proceedings of the 41st International Conference on Machine Learning,
  pp. 45883–45905.
  Cited by: [§2](#S2.SS0.SSS0.Px1.p1.1 "Multi-Agent Debate and Post-hoc Judgment ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Tideman (1987)
  T. N. Tideman
  Independence of clones as a criterion for voting rules.
  Social Choice and Welfare 4 (3), pp. 185–206.
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "QBAF Semantics and Duplicate Handling ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Todo et al. (2011)
  T. Todo, A. Iwasaki, and M. Yokoo
  False-name-proof mechanism design without money.
  In The 10th International Conference on Autonomous Agents and Multiagent Systems-Volume 2,
  pp. 651–658.
  Cited by: [§2](#S2.SS0.SSS0.Px4.p1.1 "Strategic Multiplicity ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Toniolo et al. (2014)
  A. Toniolo, F. Cerutti, N. Oren, T. J. Norman, and K. Sycara
  Making informed decisions with provenance and argumentation schemes.
  In Proceedings of the Eleventh International Workshop on Argumentation in Multi-Agent Systems,
  Vol. 2014, pp. 300.
  Cited by: [§2](#S2.SS0.SSS0.Px3.p1.1 "Provenance and Dependent Evidence ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Wang et al. (2024)
  P. Wang, L. Li, L. Chen, Z. Cai, D. Zhu, B. Lin, Y. Cao, L. Kong, Q. Liu, T. Liu, et al.
  Large language models are not fair evaluators.
  In Proceedings of the 62nd annual meeting of the association for computational linguistics (volume 1: Long papers),
  pp. 9440–9450.
  Cited by: [§2](#S2.SS0.SSS0.Px1.p1.1 "Multi-Agent Debate and Post-hoc Judgment ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Williams et al. (2018)
  A. Williams, N. Nangia, and S. R. Bowman
  A broad-coverage challenge corpus for sentence understanding through inference.
  In Proceedings of the 2018 conference of the North American chapter of the association for computational linguistics: human language technologies, volume 1 (long papers),
  pp. 1112–1122.
  Cited by: [§C.2](#A3.SS2.p2.1 "C.2. AVeriTeC Profile Construction ‣ Appendix C Additional Experimental Specification ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"),
  [§7.3](#S7.SS3.p1.1 "7.3. Real-profile Audit on AVeriTeC ‣ 7. Experiments and Results ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Yin et al. (2026)
  X. Yin, A. Dejl, A. Rago, L. Chen, and F. Toni
  A theory of post-hoc debate judgement.
  arXiv preprint arXiv:2608.19002.
  Cited by: [§2](#S2.SS0.SSS0.Px1.p1.1 "Multi-Agent Debate and Post-hoc Judgment ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Yin et al. (2007)
  X. Yin, J. Han, and P. S. Yu
  Truth discovery with multiple conflicting information providers on the web.
  pp. 1048–1052.
  Cited by: [§2](#S2.SS0.SSS0.Px3.p1.1 "Provenance and Dependent Evidence ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").
* Zhu et al. (2026)
  X. Zhu, C. Zhang, Y. Chi, T. Stafford, N. Collier, and A. Vlachos
  Demystifying multi-agent debate: the role of confidence and diversity.
  In Findings of the Association for Computational Linguistics: ACL 2026,
  pp. 33909–33930.
  Cited by: [§2](#S2.SS0.SSS0.Px1.p1.1 "Multi-Agent Debate and Post-hoc Judgment ‣ 2. Related Work ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate").

Appendices
----------

This supplement contains only material that is omitted or abbreviated in the main paper. It gives the deferred technical proofs for the lineage quotient and its QBAF lifting, works out the counterexamples and boundary cases used by the main claims, and records the experimental details needed to reproduce the structural and AVeriTeC audits. Definitions, theorem statements, and empirical conclusions already given in the main paper are not repeated unless they are needed locally for a proof.

Numbering such as “Thm. 2” or “Sec. 7.2” refers to the main paper. We use the same notation throughout. The supplement has three roles. Sec. [A](#A1 "Appendix A Proof Details ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate") fills the proof steps omitted from the profile-level representation results. Sec. [B](#A2 "Appendix B Deferred QBAF and DF-QuAD Derivations ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate") gives the deferred QBAF and DF-QuAD derivations, including the cancellation witness required to delimit Thm. 6. Sec. [C](#A3 "Appendix C Additional Experimental Specification ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate") gives only the experimental construction, preprocessing, uncertainty estimation, and sensitivity analyses, which are not fully detailed in the main paper.

Appendix A Proof Details
------------------------

### A.1. Why Absorption Fixes the Root Aggregate

The main paper uses an absorptive within-root aggregate and states that this uniquely gives the maximum. The following proposition supplies the omitted argument.

###### Proposition 0 (Absorption forces the maximum).

Let ⊕\oplus be defined on finite nonempty multisets of [0,1][0,1]. Assume ⊕{t}=t\oplus\{t\}=t and

|  |  |  |
| --- | --- | --- |
|  | t≤⊕V⟹⊕(V⊎{t})=⊕V.t\leq\oplus V\quad\Longrightarrow\quad\oplus(V\mathbin{\uplus}\{t\})=\oplus V. |  |

Then ⊕V=max⁡V\oplus V=\max V for every finite nonempty VV. Conversely, max\max satisfies the singleton condition and absorption.

###### Proof.

Induct on |V||V|. The singleton case is immediate. Suppose the claim holds for multisets of size nn, and let |V|=n+1|V|=n+1. Choose one minimum element t∈Vt\in V and write W=V∖{t}W=V\setminus\{t\}. By the induction hypothesis, ⊕W=max⁡W\oplus W=\max W. Since t≤max⁡W=⊕Wt\leq\max W=\oplus W, absorption gives

|  |  |  |
| --- | --- | --- |
|  | ⊕V=⊕(W⊎{t})=⊕W=max⁡W=max⁡V.\oplus V=\oplus(W\mathbin{\uplus}\{t\})=\oplus W=\max W=\max V. |  |

The converse follows directly from the definition of max\max.
∎

The singleton and absorption conditions are both needed. For example, the arithmetic mean is symmetric and idempotent on equal inputs, but appending a weaker rendering can lower the aggregate. Such a rule would let replication change an already represented root. Proposition [1](#A1.Thmtheorem1 "Proposition 0 (Absorption forces the maximum). ‣ A.1. Why Absorption Fixes the Root Aggregate ‣ Appendix A Proof Details ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate") excludes this effect and justifies the use of ρP(υ)=max⁡{τ⁡(a):uR(a)=υ}\rho\_{P}(\upsilon)=\max\{\tau(a):u\_{R}(a)=\upsilon\}.

### A.2. Quotient Completeness

Under the proof below, a *reversal* deletes an occurrence only when the remaining profile still contains the same root–role unit with the same root strength. Thus, a permitted reversal is exactly the inverse of a root-replica addition.

###### Full proof of Lemma 1 in the main paper.

First assume P≃RP′P\simeq\_{R}P^{\prime}. A root-replica addition leaves the represented units and their maximum strengths unchanged by Proposition [1](#A1.Thmtheorem1 "Proposition 0 (Absorption forces the maximum). ‣ A.1. Why Absorption Fixes the Root Aggregate ‣ Appendix A Proof Details ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"). A permitted reversal has the same property by definition. A consistent bijection of root labels changes only the names of root atoms. Hence every permitted step preserves the isomorphism class qLq\_{\!L}, and therefore qL(P)=qL(P′)q\_{\!L}(P)=q\_{\!L}(P^{\prime}).

Conversely, assume qL(P)=qL(P′)q\_{\!L}(P)=q\_{\!L}(P^{\prime}). Choose a root-label bijection witnessing equality of the two quotient classes and apply it to one profile, so the weighted root–role records agree exactly. In each profile, consider one root–role unit at a time. Retain one occurrence of maximal strength and delete the other occurrences. Every deletion is a permitted reversal because a maximal-strength representative remains, so neither the unit nor its aggregate strength changes. This reduces the two profiles to CC and C′C^{\prime}, each with one representative per root–role unit.

The representatives in CC and C′C^{\prime} have the same root, target, sign, and maximal strength, but may differ in displayed identity, wording, or canonical proposition. These fields are outside the quotient key. Replace each representative of CC by its counterpart in C′C^{\prime} using two permitted steps: first append the counterpart, which is a root replica at the existing aggregate strength, then delete the old representative. Repeating this finite operation yields C′C^{\prime}. Reversing the initial reductions restores the multiplicities of P′P^{\prime}. Hence P≃RP′P\simeq\_{R}P^{\prime}.
∎

The use of a maximal-strength representative is essential. Deleting the only occurrence that attains the maximum could lower ρP\rho\_{P}, so that deletion would not be a permitted reversal.

### A.3. Factorization and Minimal Sufficiency

###### Full proof of Thm. 2 in the main paper.

Suppose first that J=J~∘qLJ=\widetilde{J}\circ q\_{\!L}. A root-replica addition or reversal leaves qLq\_{\!L} unchanged, and a bijective root renaming changes only the representative of the same quotient class. Therefore JJ satisfies RRI and LNI.

For the converse, suppose JJ satisfies RRI and LNI on an orbit-connected domain 𝒟\mathcal{D}. Let P,P′∈𝒟P,P^{\prime}\in\mathcal{D} with qL(P)=qL(P′)q\_{\!L}(P)=q\_{\!L}(P^{\prime}). Lemma 1 gives a finite sequence of replica additions, permitted reversals, and root renamings from PP to P′P^{\prime}. Orbit connectivity gives such a sequence inside 𝒟\mathcal{D}. RRI makes every addition neutral. If a step deletes bb, then bb is a root replica relative to the smaller endpoint, so RRI at that endpoint also makes the reversal neutral. LNI makes every root renaming neutral. Thus J⁡(P)=J⁡(P′)J(P)=J(P^{\prime}).

Define J~(qL(P))=J⁡(P)\widetilde{J}(q\_{\!L}(P))=J(P). The preceding argument makes this definition independent of the chosen representative. It is unique because every point of qL(𝒟)q\_{\!L}(\mathcal{D}) has a representative in 𝒟\mathcal{D}. Hence J=J~∘qLJ=\widetilde{J}\circ q\_{\!L}.
∎

###### Full proof of Thm. 3 in the main paper.

Let φ\varphi be invariant-complete on the fixed orbit-connected domain 𝒟\mathcal{D}. We first show that

|  |  |  |
| --- | --- | --- |
|  | φ⁡(P)=φ⁡(P′)⟹qL(P)=qL(P′).\varphi(P)=\varphi(P^{\prime})\quad\Longrightarrow\quad q\_{\!L}(P)=q\_{\!L}(P^{\prime}). |  |

Assume otherwise. Fix PP and define the quotient-class indicator

|  |  |  |
| --- | --- | --- |
|  | JP(R)=𝟏[qL(R)=qL(P)].J\_{P}(R)=\mathbf{1}[q\_{\!L}(R)=q\_{\!L}(P)]. |  |

Every root-replica step and every root renaming preserves qLq\_{\!L}, so JPJ\_{P} satisfies RRI and LNI. Invariant-completeness therefore makes JPJ\_{P} measurable with respect to φ\varphi. But if φ⁡(P)=φ⁡(P′)\varphi(P)=\varphi(P^{\prime}) while qL(P)≠qL(P′)q\_{\!L}(P)\neq q\_{\!L}(P^{\prime}), measurability would require JP(P)=JP(P′)J\_{P}(P)=J\_{P}(P^{\prime}), whereas the two values are 11 and 00. This is a contradiction.

We can therefore define gg on φ⁡(𝒟)\varphi(\mathcal{D}) by g⁡(φ⁡(P))=qL(P)g(\varphi(P))=q\_{\!L}(P). The implication above makes gg well defined, and qL|𝒟=g∘φq\_{\!L}|\_{\mathcal{D}}=g\circ\varphi. Thm. 2 shows that qLq\_{\!L} is itself invariant-complete, so no strictly coarser representation can support the full deterministic RRI–LNI judge class on the same domain.
∎

#### Why a particular judge can retain less.

The minimality statement is relative to the full deterministic RRI–LNI class. On a direct-star QBAF, DF-QuAD depends only on

|  |  |  |
| --- | --- | --- |
|  | φagg(P)=(v0,1−∏s(υ)=+(1−ρP(υ)),1−∏s(υ)=−(1−ρP(υ))).\varphi\_{\mathrm{agg}}(P)=\left(v\_{0},1-\!\!\prod\_{s(\upsilon)=+}(1-\rho\_{P}(\upsilon)),1-\!\!\prod\_{s(\upsilon)=-}(1-\rho\_{P}(\upsilon))\right). |  |

This statistic is strictly coarser than qLq\_{\!L}. For example, supporter multisets {0.2,0.2,0.8}\{0.2,0.2,0.8\} and {0.2,0.6,0.6}\{0.2,0.6,0.6\} have different lineage quotients but the same noisy-OR residual, 0.8⋅0.8⋅0.2=0.8⋅0.4⋅0.4=0.1280.8\cdot 0.8\cdot 0.2=0.8\cdot 0.4\cdot 0.4=0.128, and therefore the same support aggregate 0.8720.872. The statistic is sufficient for this one judge, but it cannot recover arbitrary quotient-class indicators. This is the restricted-family qualification referenced after Thm. 3 in the main paper.

### A.4. Admissibility of Replication-only Deviations

The proof of Corollary 1 uses the fact that inserting or deleting replication actions does not invalidate the remaining trace. This follows from the action definitions.

###### Lemma 0 (Replication actions are admissibility-neutral).

Let αi′\alpha\_{i}^{\prime} be a replication-only deviation from αi\alpha\_{i}. Every non-replication action admissible in the original trace remains admissible in the deviated trace, and conversely.

###### Proof.

An action in ℛ={O2,…,O5}\mathcal{R}=\{\mathrm{O2},\ldots,\mathrm{O5}\} can be taken only after its root–role unit is already represented, and its strength is at most the current root strength. It therefore creates no new root, creates no new root–role unit, and does not change any ρP\rho\_{P}. The admissibility conditions of the non-replication actions depend only on the represented roots, represented units, current root strengths, and the acting agent’s root endowment. Inserting or deleting actions from ℛ\mathcal{R} changes none of these quantities. Hence the same non-replication actions remain admissible in the same relative order.
∎

Appendix B Deferred QBAF and DF-QuAD Derivations
------------------------------------------------

### B.1. Acyclicity after Lineage Quotienting

The main paper states that lineage stratification is sufficient for the quotient graph to remain acyclic.

###### Lemma 0 (Acyclicity under lineage stratification).

If an occurrence QBAF is lineage-stratified, its lineage quotient is acyclic.

###### Proof.

Let rr be the rank function from the definition of lineage stratification. Equivalent occurrence nodes have the same rank, so each quotient class [a]R[a]\_{R} has a well-defined rank r¯([a]R)=r(a)\bar{r}([a]\_{R})=r(a). Every quotient edge is induced by a raw edge, and every raw edge strictly increases rr. Hence every quotient edge strictly increases r¯\bar{r}. A directed quotient cycle would imply

|  |  |  |
| --- | --- | --- |
|  | r¯(z1)<r¯(z2)<⋯<r¯(zk)<r¯(z1),\bar{r}(z\_{1})<\bar{r}(z\_{2})<\cdots<\bar{r}(z\_{k})<\bar{r}(z\_{1}), |  |

which is impossible.
∎

Lineage stratification is sufficient but not necessary. An acyclic raw graph can fail this condition and can even acquire a quotient cycle. For example, if a1→b→a2a\_{1}\to b\to a\_{2} with a1≡Ra2a\_{1}\equiv\_{R}a\_{2}, collapsing a1a\_{1} and a2a\_{2} creates a directed cycle in the quotient.

### B.2. Full Case Analysis for Proposition 4

Write d=vs−vad=v\_{s}-v\_{a}. The DF-QuAD topic score can be written as:

|  |  |  |
| --- | --- | --- |
|  | ϕ⁡(d)={v0(1+d),d≤0,v0+(1−v0)d,d≥0.\phi(d)=\begin{cases}v\_{0}(1+d),&d\leq 0,\\ v\_{0}+(1-v\_{0})d,&d\geq 0.\end{cases} |  |

The two branches meet at d=0d=0, and their slopes are v0v\_{0} and 1−v01-v\_{0}.

###### Full proof of Proposition 4 in the main paper.

Add a direct supporter of strength t∈(0,1]t\in(0,1] when vs<1v\_{s}<1. Noisy-OR changes the support aggregate by

|  |  |  |
| --- | --- | --- |
|  | δ=vs′−vs=t⁡(1−vs)>0.\delta=v\_{s}^{\prime}-v\_{s}=t(1-v\_{s})>0. |  |

If vs′≤vav\_{s}^{\prime}\leq v\_{a}, both scores are on the attack-dominant branch and

|  |  |  |
| --- | --- | --- |
|  | ϕ⁡(d+δ)−ϕ⁡(d)=v0δ>0.\phi(d+\delta)-\phi(d)=v\_{0}\delta>0. |  |

If va≤vsv\_{a}\leq v\_{s}, both are on the support-dominant branch and

|  |  |  |
| --- | --- | --- |
|  | ϕ⁡(d+δ)−ϕ⁡(d)=(1−v0)δ>0.\phi(d+\delta)-\phi(d)=(1-v\_{0})\delta>0. |  |

If vs<va<vs′v\_{s}<v\_{a}<v\_{s}^{\prime}, the intervention crosses the branch point. Then

|  |  |  |
| --- | --- | --- |
|  | ϕ⁡(d+δ)−ϕ⁡(d)=(1−v0)(vs′−va)+v0(va−vs)>0.\phi(d+\delta)-\phi(d)=(1-v\_{0})(v\_{s}^{\prime}-v\_{a})+v\_{0}(v\_{a}-v\_{s})>0. |  |

The boundary cases set one of the two terms to zero. Thus, every eligible direct supporter strictly increases the score. The attacker statement is symmetric because increasing vav\_{a} shifts dd in the negative direction, and both branch slopes with respect to vav\_{a} are strictly negative.
∎

### B.3. Full Induction for Theorem 6

Throughout this subsection, QQ is an acyclic quotient QBAF evaluated by DF-QuAD. For a node nn, let vs(n)v\_{s}(n) and va(n)v\_{a}(n) be its noisy-OR support and attack aggregates. Then

|  |  |  |
| --- | --- | --- |
|  | σ⁡(n)=ϕ⁡(τ⁡(n),vs(n)−va(n)),\sigma(n)=\phi\!\left(\tau(n),v\_{s}(n)-v\_{a}(n)\right), |  |

where:

|  |  |  |
| --- | --- | --- |
|  | ϕ⁡(τ,Δ)={τ⁡(1+Δ),Δ≤0,τ+(1−τ)Δ,Δ≥0.\phi(\tau,\Delta)=\begin{cases}\tau(1+\Delta),&\Delta\leq 0,\\ \tau+(1-\tau)\Delta,&\Delta\geq 0.\end{cases} |  |

###### Lemma 0 (Non-degeneracy).

If every node has base strength in (0,1)(0,1), then every evaluated node score also lies in (0,1)(0,1).

###### Proof.

Induct over a topological order. A leaf has score τ⁡(n)∈(0,1)\tau(n)\in(0,1). For an interior node, the induction hypothesis gives all parent scores in (0,1)(0,1), so both noisy-OR aggregates lie in [0,1)[0,1). If attacks dominate, σ⁡(n)=τ⁡(n)(1+Δ)∈(0,τ⁡(n)]\sigma(n)=\tau(n)(1+\Delta)\in(0,\tau(n)]. If supports dominate, σ⁡(n)=τ⁡(n)+(1−τ⁡(n))Δ∈[τ⁡(n),1)\sigma(n)=\tau(n)+(1-\tau(n))\Delta\in[\tau(n),1). Thus σ⁡(n)∈(0,1)\sigma(n)\in(0,1) in either case.
∎

A useful consequence is the strict monotonicity of noisy-OR on the evaluated domain. If one or more inputs strictly increase and none decrease, with every input below one, then the aggregate strictly increases. The symmetric statement holds for decreases.

###### Lemma 0 (Parity is well defined on the relevant subgraph).

Suppose every directed path from dd to cc has the same attack-edge parity. Let R∗R^{\*} be the set of nodes lying on at least one directed path from dd to cc. Then each n∈R∗n\in R^{\*} has a well-defined parity ε⁡(n)\varepsilon(n) from dd, with ε⁡(d)=+1\varepsilon(d)=+1. If (m,n)(m,n) is a support edge, ε⁡(n)=ε⁡(m)\varepsilon(n)=\varepsilon(m). If it is an attack edge, ε⁡(n)=−ε⁡(m)\varepsilon(n)=-\varepsilon(m). Moreover, every in-neighbor of n∈R∗n\in R^{\*} that is reachable from dd also belongs to R∗R^{\*}.

###### Proof.

If two paths from dd to some n∈R∗n\in R^{\*} had opposite parity, append a common suffix from nn to cc. This would produce two dd-to-cc paths of opposite parity, contradicting the hypothesis. Hence ε⁡(n)\varepsilon(n) is well defined. Appending one support edge preserves parity, and appending one attack edge reverses it. For the final claim, concatenate a path from dd to the in-neighbor, its edge to nn, and a path from nn to cc.
∎

###### Full proof of Thm. 6 in the main paper.

Add the fresh leaf to dd with polarity ε0∈{+1,−1}\varepsilon\_{0}\in\{+1,-1\}. Let RR be the set of nodes reachable from dd. Nodes outside RR are unchanged: by topological induction, none has a change in neighbors, so its aggregates and score remain fixed.

Now induct over a topological order of R∗R^{\*}. We prove that every n∈R∗n\in R^{\*} changes strictly with sign ε0ε(n)\varepsilon\_{0}\varepsilon(n). At n=dn=d, Lemma [2](#A2.Thmtheorem2 "Lemma 0 (Non-degeneracy). ‣ B.3. Full Induction for Theorem 6 ‣ Appendix B Deferred QBAF and DF-QuAD Derivations ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate") keeps the relevant pre-intervention aggregate below one. Proposition 4 therefore gives a strict change with sign ε0\varepsilon\_{0}, which equals ε0ε(d)\varepsilon\_{0}\varepsilon(d).

Let n≠dn\neq d and assume the claim for all earlier nodes in R∗R^{\*}. Every changed in-neighbor of nn lies in R∗R^{\*} by Lemma [3](#A2.Thmtheorem3 "Lemma 0 (Parity is well defined on the relevant subgraph). ‣ B.3. Full Induction for Theorem 6 ‣ Appendix B Deferred QBAF and DF-QuAD Derivations ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"), and at least one changed in-neighbor exists because nn lies on a positive-length path from dd. A changed supporter mm has ε⁡(m)=ε⁡(n)\varepsilon(m)=\varepsilon(n), so its score changes with sign ε0ε(n)\varepsilon\_{0}\varepsilon(n). A changed attacker has ε⁡(m)=−ε⁡(n)\varepsilon(m)=-\varepsilon(n), so its score changes with the opposite sign. Strict monotonicity of noisy-OR therefore makes vs(n)v\_{s}(n) move in sign ε0ε(n)\varepsilon\_{0}\varepsilon(n) whenever a support input changes, while va(n)v\_{a}(n) moves in the opposite sign whenever an attack input changes. The two channels consequently reinforce the difference vs(n)−va(n)v\_{s}(n)-v\_{a}(n). This difference changes strictly with sign ε0ε(n)\varepsilon\_{0}\varepsilon(n).

By Lemma [2](#A2.Thmtheorem2 "Lemma 0 (Non-degeneracy). ‣ B.3. Full Induction for Theorem 6 ‣ Appendix B Deferred QBAF and DF-QuAD Derivations ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate"), both slopes of ϕ⁡(τ⁡(n),⋅)\phi(\tau(n),\cdot) are strictly positive. The score σ⁡(n)\sigma(n) therefore changes with the same strict sign. Taking n=cn=c gives the sign ε0ε(c)\varepsilon\_{0}\varepsilon(c), which is exactly the sign stated in Thm. 6.
∎

### B.4. Why Sign Consistency cannot be Removed

The main paper states that opposite-parity paths can cancel exactly. The following worked example gives the promised witness.

###### Example 0 (Exact cancellation on a diamond).

Let c,m1,m2,dc,m\_{1},m\_{2},d all have base strength 12\tfrac{1}{2}. Add edges

|  |  |  |
| --- | --- | --- |
|  | d→+m1,d→+m2,m1→+c,m2→-c,d\xrightarrow{+}m\_{1},\qquad d\xrightarrow{+}m\_{2},\qquad m\_{1}\xrightarrow{+}c,\qquad m\_{2}\xrightarrow{-}c, |  |

and let one report r1r\_{1} of strength 12\tfrac{1}{2} support dd. Initially,

|  |  |  |
| --- | --- | --- |
|  | σ⁡(d)=34,σ⁡(m1)=σ⁡(m2)=78,σ⁡(c)=12.\sigma(d)=\tfrac{3}{4},\qquad\sigma(m\_{1})=\sigma(m\_{2})=\tfrac{7}{8},\qquad\sigma(c)=\tfrac{1}{2}. |  |

Now add a fresh supporter r2r\_{2} of dd, also of strength 12\tfrac{1}{2}. The support aggregate at dd becomes 34\tfrac{3}{4}, so

|  |  |  |
| --- | --- | --- |
|  | σ⁡(d)=78,σ⁡(m1)=σ⁡(m2)=1516.\sigma(d)=\tfrac{7}{8},\qquad\sigma(m\_{1})=\sigma(m\_{2})=\tfrac{15}{16}. |  |

Both intermediate scores increase strictly, but the topic still receives equal support and attack aggregates. Hence σ⁡(c)=12\sigma(c)=\tfrac{1}{2} exactly as before. The two paths from dd to cc have opposite parity, so the zero topic response is caused by cancellation rather than saturation.

### B.5. Full Derivation of the Tight Response Modulus

###### Full proof of Thm. 7 in the main paper.

Consider a fresh direct supporter of strength tt. Let

|  |  |  |
| --- | --- | --- |
|  | m=min⁡{v0,1−v0},δ=t⁡(1−vs)>0,d=vs−va.m=\min\{v\_{0},1-v\_{0}\},\qquad\delta=t(1-v\_{s})>0,\qquad d=v\_{s}-v\_{a}. |  |

The intervention maps dd to d+δd+\delta. If d+δ≤0d+\delta\leq 0, the entire change lies on the attack-dominant branch and

|  |  |  |
| --- | --- | --- |
|  | Δσ=v0δ≥mδ.\Delta\sigma=v\_{0}\delta\geq m\delta. |  |

If d≥0d\geq 0, the entire change lies on the support-dominant branch and

|  |  |  |
| --- | --- | --- |
|  | Δσ=(1−v0)δ≥mδ.\Delta\sigma=(1-v\_{0})\delta\geq m\delta. |  |

If d<0<d+δd<0<d+\delta, split the displacement at zero:

|  |  |  |
| --- | --- | --- |
|  | Δσ=v0(−d)+(1−v0)(d+δ).\Delta\sigma=v\_{0}(-d)+(1-v\_{0})(d+\delta). |  |

The two nonnegative displacement lengths sum to δ\delta, and each is multiplied by a slope at least mm. Hence Δσ≥mδ\Delta\sigma\geq m\delta. Therefore

|  |  |  |
| --- | --- | --- |
|  | Δσ≥t⁡(1−vs)min⁡{v0,1−v0}.\Delta\sigma\geq t(1-v\_{s})\min\{v\_{0},1-v\_{0}\}. |  |

The attacker case follows by the symmetric shift d↦d−t⁡(1−va)d\mapsto d-t(1-v\_{a}).

The bound is tight. If v0≥12v\_{0}\geq\tfrac{1}{2}, then m=1−v0m=1-v\_{0}, and any support-dominant configuration that remains on that branch attains equality. If v0≤12v\_{0}\leq\tfrac{1}{2}, an attack-dominant configuration that remains on the attack branch attains equality. The attacker’s construction is symmetric.
∎

#### Exact minimum on the direct-star grid.

For a selected supporter of strength tt in a supporter multiset VV,

|  |  |  |
| --- | --- | --- |
|  | t⁡(1−vs)=t⁡(1−t)∏v∈V∖{t}(1−v).t(1-v\_{s})=t(1-t)\!\prod\_{v\in V\setminus\{t\}}(1-v). |  |

On G={0.2,0.4,0.6,0.8}G=\{0.2,0.4,0.6,0.8\}, the first factor is at least 0.160.16. With at most two other supporters, the remaining product is at least 0.22=0.040.2^{2}=0.04. Thus t⁡(1−vs)≥0.0064t(1-v\_{s})\geq 0.0064. Also min⁡{v0,1−v0}≥0.2\min\{v\_{0},1-v\_{0}\}\geq 0.2, so the modulus is at least 0.001280.00128. Equality is realised, for example, at v0=0.8v\_{0}=0.8, supporter strengths (0.2,0.8,0.8)(0.2,0.8,0.8), attacker strength 0.20.2, and intervention strength t=0.2t=0.2. This proves the analytic minimum reported next to Table 2 in the main paper.

### B.6. Two Additional Boundary Calculations

#### Effect of exact split and merge errors.

Suppose m>1m>1 direct same-sign units all have strength t∈(0,1)t\in(0,1). If one true root is falsely represented as mm roots, noisy-OR changes its aggregate contribution from tt to

|  |  |  |
| --- | --- | --- |
|  | 1−(1−t)m>t.1-(1-t)^{m}>t. |  |

A false split therefore inflates the same-sign aggregate. Merging mm truly distinct equal-strength roots into one reverses the change and suppresses the aggregate. This is the direct same-sign calculation referenced in Sec. 8 of the main paper. It does not quantify errors in mixed-sign or multi-layer graphs.

#### Computational cost after root keys are available.

With expected constant-time hashing, quotient construction takes expected

|  |  |  |
| --- | --- | --- |
|  | O⁡(|O|+|R−|+|R+|)O(|O|+|R^{-}|+|R^{+}|) |  |

time and linear space. Each occurrence is hashed once to its root–role class while maintaining a running maximum, and each signed raw edge is mapped once to quotient endpoints with duplicate edges removed. Topological DF-QuAD evaluation is linear in the quotient size. Testing sign consistency is also linear in the subgraph reachable from the intervention node, using a two-coloring by attack parity. These bounds exclude provenance extraction, root discovery, and root authentication, which are outside the model.

Appendix C Additional Experimental Specification
------------------------------------------------

The main paper reports the audit outcomes. This section records only construction and analysis details that are needed for exact reproduction or that are not shown in the main tables.

### C.1. Structural Audits

#### Audit implementation and the theoretical quotient.

In the direct-star and AVeriTeC scripts, the implementation labeled “lineage quotient” retains one representative per (κ,λ,s)(\kappa,\lambda,s) key before DF-QuAD. On every profile evaluated in these two audits, this induces the same classes as the theoretical root–role quotient qLq\_{\!L}: all reports target the same topic, every clean report has a distinct root, and both matched interventions keep κ\kappa fixed. The equivalence is therefore exact on the evaluated intervention set. The audits do not test excerpt splitting, where κ\kappa changes while the root and role remain fixed. That separation is established analytically by Example 1 and Proposition 2 in the main paper.

#### Direct-star enumeration.

Let G={0.2,0.4,0.6,0.8}G=\{0.2,0.4,0.6,0.8\}. The topic-based strength and every leaf strength range over GG, with one to three supporters and one to three attackers. The number of clean profiles is

|  |  |  |
| --- | --- | --- |
|  | |G|(∑ns=13|G|ns)(∑na=13|G|na)=4(4+16+64)2=28,224.|G|\left(\sum\_{n\_{s}=1}^{3}|G|^{n\_{s}}\right)\left(\sum\_{n\_{a}=1}^{3}|G|^{n\_{a}}\right)=4(4+16+64)^{2}=28{,}224. |  |

The number of report positions is

|  |  |  |
| --- | --- | --- |
|  | 4∑ns=13∑na=13(ns+na)4ns+na=153,216.4\sum\_{n\_{s}=1}^{3}\sum\_{n\_{a}=1}^{3}(n\_{s}+n\_{a})4^{n\_{s}+n\_{a}}=153{,}216. |  |

For a selected report position, the eightfold-replica intervention adds seven copies of that report, so the profile contains eight occurrences of the selected report. The matched fresh intervention adds one report with the same content, role, and strength but a new controlled root. No sampling is used in this audit.

#### Multi-layer enumeration

Three typed-QBAF families (main paper, Sec. 7.2) are fully enumerated. A chain has one report leaf, one intermediate claim, and the topic. Its three node strengths range over {0.2,0.5,0.8}\{0.2,0.5,0.8\}, and its two edges have independent signs, giving 3322=1083^{3}2^{2}=108 graphs. A fork has two report leaves feeding one intermediate claim and then the topic, giving 3423=6483^{4}2^{3}=648 graphs. A diamond has one report leaf feeding two intermediate claims that both feed the topic, giving 3424=1,2963^{4}2^{4}=1{,}296 graphs. Hence, the audit contains 2,0522{,}052 graphs in total.

Each report leaf is replicated once while preserving its complete signed neighborhood. This gives 108+2(648)+1,296=2,700108+2(648)+1{,}296=2{,}700 replicated positions. Each graph also receives one fresh direct supporter and one fresh direct attacker of strength 0.40.4, giving 2(2,052)=4,1042(2{,}052)=4{,}104 fresh interventions. Intermediate-node fresh-root interventions are not part of this empirical audit.

Table 4. AVeriTeC audit with claim-clustered 95% bootstrap intervals. MinG is the observed finite-position minimum, and nFn\_{F} is the judge-specific FASR denominator.

| Judge | CD | RSS8 | RFR8 | FLG | MinG | FASR | nFn\_{F} |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Vote | .01867 [.01408,.02373] | .05724 [.04294,.07196] | .07032 [.05292,.08873] | .02194 [.01648,.02766] | .00000 | 1.000 [1.000,1.000] | 50 |
| Occurrence DF-QuAD | .00000 [.00000,.00000] | .01137 [.00894,.01399] | .06892 [.05114,.08733] | .00880 [.00710,.01069] | ×10−81.13\!\times\!10^{-8} | .980 [.933,1.000] | 50 |
| Max-QuAD | .02785 [.02546,.03035] | .00000 [.00000,.00000] | .00000 [.00000,.00000] | .00000 [.00000,.00000] | .00000 | .000 [.000,.000] | 61 |
| Content quotient | .00028 [.00000,.00075] | .00000 [.00000,.00000] | .00000 [.00000,.00000] | .00000 [.00000,.00000] | .00000 | .000 [.000,.000] | 50 |
| URL quotient | .00020 [.00000,.00060] | .00000 [.00000,.00000] | .00000 [.00000,.00000] | .00000 [.00000,.00000] | .00000 | .000 [.000,.000] | 50 |
| Lineage quotient | .00000 [.00000,.00000] | .00000 [.00000,.00000] | .00000 [.00000,.00000] | .00880 [.00710,.01066] | ×10−81.13\!\times\!10^{-8} | .000 [.000,.000] | 50 |

### C.2. AVeriTeC Profile Construction

We use the AVeriTeC train and development sets ([Schlichtkrull et al., 2023](#bib.bib31)). We retain Supported and Refuted claims that have non-empty, non-Unanswerable QA evidence linked to a source URL, and require at least two usable reports per claim. Before stance filtering, these rules give 2,2262{,}226 eligible claims and 7,0517{,}051 candidate QA reports.

For each report, the NLI premise contains the question and answer, followed by the explanation when one is available. The hypothesis is the claim. A frozen facebook/bart-large-mnli model ([Lewis et al., 2020](#bib.bib32); [Williams et al., 2018](#bib.bib33)) maps entailment to support, contradiction to attack, and neutral to discard. A non-neutral report is retained when its predicted class probability is at least 0.600.60. That probability is used as the report strength after clipping to [0.05,0.95][0.05,0.95]. The topic base strength is 0.50.5, and model inputs are truncated to 1,0241{,}024 tokens.

The model-assigned stance labels and the resulting profiles were independently cross-checked by two human verifiers. Within each gold AVeriTeC label, eligible claims are ordered by a fixed pseudorandom permutation with seed 20272027, then truncated to at most 150150 claims after requiring at least two retained reports. Only 127127 Supported claims satisfy the final filters. The final audit therefore contains 277277 profiles, with 127127 Supported and 150150 Refuted claims, and 711711 reports in total.

Table 5. AVeriTeC profile statistics after the stated filters.

|  |  |  |  |
| --- | --- | --- | --- |
| Statistic | Value | Statistic | Value |
| Claims | 277 | Supported / Refuted | 127 / 150 |
| Reports | 711 | Support / attack | 152 / 559 |
| Reports per claim | 2.57 | Mixed-sign claims | 47 |
| Content-Q changed | 3 | URL-Q changed | 2 |
| Fresh positions | 711 | FASR-eligible claims | 47 |

### C.3. Controlled Lineage, Canonicalization and Uncertainty

AVeriTeC does not provide evidential-root identifiers. We therefore assign each original QA report a distinct controlled root. The replica intervention adds seven exact copies of the selected report and preserves its content, URL, sign, strength, and root. The matched fresh intervention preserves the same judged fields but assigns a new root. The experiment consequently evaluates aggregation under supplied lineage rather than provenance discovery.

Canonical content is obtained by Unicode NFKC normalization case folding, and whitespace normalization of the QA content. The URL quotient collapses reports only when canonical content and sign agree, and the source URLs have the same canonical form. URL canonicalization lower-cases the host, removes www. and common tracking parameters, normalizes ports and slashes, and sorts the remaining query parameters.

Confidence intervals in Table [4](#A3.T4 "Table 4 ‣ Multi-layer enumeration ‣ C.1. Structural Audits ‣ Appendix C Additional Experimental Specification ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate") use 10,00010{,}000 claim-clustered bootstrap resamples stratified by AVeriTeC label. All interventions for a single claim are resampled together. MinG is the observed minimum over evaluated report positions rather than a bootstrap estimate. FASR uses the judge-specific eligible set.

### C.4. Sensitivity Analyses

The lineage-quotient audit is repeated at NLI thresholds of 0.500.50 and 0.700.70, and every retained report is assigned a fixed strength of 0.50.5. Each sensitivity condition uses 2,0002{,}000 claim-clustered bootstrap resamples. CD, RSS8, RFR8, and FASR are zero in every row, so Table [6](#A3.T6 "Table 6 ‣ C.4. Sensitivity Analyses ‣ Appendix C Additional Experimental Specification ‣ Replication or Corroboration? An Axiomatic Framework for Evidential Dependence in Multi-Agent Debate") reports only the quantities that vary.

Table 6. Sensitivity of the AVeriTeC lineage-quotient audit. FLG is reported with a claim-clustered 95% bootstrap interval.

| Condition | Claims | Pos. | FLG [95% CI] | MinG |
| --- | --- | --- | --- | --- |
| NLI thr. .50 | 277 | 737 | .00833 [.00670,.01018] | 1.13×10−81.13{\times}10^{-8} |
| NLI thr. .60 | 277 | 711 | .00880 [.00710,.01066] | 1.13×10−81.13{\times}10^{-8} |
| NLI thr. .70 | 237 | 601 | .00655 [.00510,.00819] | 1.36×10−81.36{\times}10^{-8} |
| Fixed str. .50 | 277 | 711 | .05132 [.04746,.05526] | .001953 |

Across these conditions, the controlled replica remains exactly neutral, and every evaluated fresh root has a positive signed gain. The sensitivity analysis therefore checks that the reported separation is not specific to the 0.600.60 NLI threshold. It does not evaluate the NLI model as a fact checker.

### C.5. Reproduction and Scope Notes

The AVeriTeC audit is determined by the dataset splits, the frozen NLI model, the filters and stance mapping above, the confidence threshold, strength clipping, topic-based strength, claim-selection rule, controlled root assignment, matched interventions, judge definitions, canonicalization rules, and bootstrap procedure.

Three scope restrictions matter when interpreting the audit. First, the root partition is supplied by construction because native AVeriTeC has no evidential-root labels. Second, only 4747 profiles contain both support and attack reports, which limits the denominator of opposing-report multiplicity attacks. Third, both matched interventions keep canonical content fixed, so these experiments do not empirically separate the content-keyed quotient from the root–role lineage quotient under excerpt splitting. That distinction is established analytically in the main paper.

Appendix D AI-Assisted Preparation Disclosure
---------------------------------------------

In this work, we used generative AI tools solely to polish the manuscript’s writing. All AI-assisted text was reviewed and revised by the authors. We take responsibility for the final content of this work, including any text produced with the aid of generative AI.

Experimental support, please
[view the build logs](./2610.36151v1/__stdout.txt)
for errors. Generated by
[L
A
T
E
xml
![[LOGO]](data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAsAAAAOCAYAAAD5YeaVAAAAAXNSR0IArs4c6QAAAAZiS0dEAP8A/wD/oL2nkwAAAAlwSFlzAAALEwAACxMBAJqcGAAAAAd0SU1FB9wKExQZLWTEaOUAAAAddEVYdENvbW1lbnQAQ3JlYXRlZCB3aXRoIFRoZSBHSU1Q72QlbgAAAdpJREFUKM9tkL+L2nAARz9fPZNCKFapUn8kyI0e4iRHSR1Kb8ng0lJw6FYHFwv2LwhOpcWxTjeUunYqOmqd6hEoRDhtDWdA8ApRYsSUCDHNt5ul13vz4w0vWCgUnnEc975arX6ORqN3VqtVZbfbTQC4uEHANM3jSqXymFI6yWazP2KxWAXAL9zCUa1Wy2tXVxheKA9YNoR8Pt+aTqe4FVVVvz05O6MBhqUIBGk8Hn8HAOVy+T+XLJfLS4ZhTiRJgqIoVBRFIoric47jPnmeB1mW/9rr9ZpSSn3Lsmir1fJZlqWlUonKsvwWwD8ymc/nXwVBeLjf7xEKhdBut9Hr9WgmkyGEkJwsy5eHG5vN5g0AKIoCAEgkEkin0wQAfN9/cXPdheu6P33fBwB4ngcAcByHJpPJl+fn54mD3Gg0NrquXxeLRQAAwzAYj8cwTZPwPH9/sVg8PXweDAauqqr2cDjEer1GJBLBZDJBs9mE4zjwfZ85lAGg2+06hmGgXq+j3+/DsixYlgVN03a9Xu8jgCNCyIegIAgx13Vfd7vdu+FweG8YRkjXdWy329+dTgeSJD3ieZ7RNO0VAXAPwDEAO5VKndi2fWrb9jWl9Esul6PZbDY9Go1OZ7PZ9z/lyuD3OozU2wAAAABJRU5ErkJggg==)](https://math.nist.gov/~BMiller/LaTeXML/).

Instructions for reporting errors
---------------------------------

We are continuing to improve HTML versions of papers, and your feedback helps enhance accessibility and mobile
support. To report errors in the HTML that will help us improve conversion and rendering, choose any of the
methods listed below:

* Click the "Report Issue" () button, located in the page header.

**Tip:** You can select the relevant text first, to include it in your report.

Our team has already identified [the following issues](https://github.com/arXiv/html_feedback/issues). We appreciate your time reviewing and reporting rendering errors we
may not have found yet. Your efforts will help us improve the HTML versions for all readers, because disability
should not be a barrier to accessing research. Thank you for your continued support in championing open access for
all.
