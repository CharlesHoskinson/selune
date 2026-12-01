---
title: "StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-JudgeThanks: Corresponding author: yanjunchi@sjtu.edu.cn."
arxiv_id: "2610.16814"
source_url: "https://arxiv.org/html/2610.16814v1"
captured_at: "2026-12-01T04:59:38Z"
author: "Anning Hu Yangyu Li Yuqi Huang Affiliation: Shengchao Hu   Junchi Yan Affiliation: Shanghai Jiao Tong University"
fetched_via: "scrapling extract get --ai-targeted"
---

StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-JudgeThanks: Corresponding author: yanjunchi@sjtu.edu.cn.
===============================================================================================================================

Anning Hu
  
Yangyu Li
  
Yuqi Huang
Affiliation: Shengchao Hu   Junchi Yan
Affiliation: Shanghai Jiao Tong University

###### Abstract

Large language models (LLMs) are increasingly used as judges to assign scalar scores that drive downstream decision-making, including tasks such as paper review and recommendation. However, LLM-as-a-Judge pipelines are vulnerable to score-hijacking prompt injection embedded in evaluated content, which corrupts scoring signals and distorts induced rankings. Existing defenses often enforce robustness by modifying the judge model itself, making safety dependent on a specific model’s scale and training and requiring repeated effort when the judge is updated or replaced. We propose StableJudge, a lightweight defense framework that externalizes prompt-injection mitigation as a reusable pre-scoring capability. StableJudge centers on a compact 0.13B Sentry that localizes injected spans and performs targeted sanitization prior to evaluation, and is trained using adversarially evolving attacks to improve robustness beyond a fixed prompt set. To stabilize measurement, StableJudge derives deterministic, fine-grained scalar scores from the judge’s output distribution. Across held-out scientific abstracts and out-of-distribution attack variants, StableJudge improves score recovery under attack while largely preserving general-purpose performance, demonstrating that robust LLM-based judging can be achieved by decoupling safety from judge scale via reusable defense capabilities. Code and data will be released.

1 Introduction
--------------

Large language models (LLMs) are increasingly deployed as judges that assign scores for academic screening, recommendation, and automated evaluation ([Zhuang et al., 2025](#bib.bib2); [Zheng et al., 2023](#bib.bib1); [Liu et al., 2023a](#bib.bib22); [Dubois et al., 2024](#bib.bib23)).
Because downstream rankings are often induced by sorting these scores, scoring integrity is central to system reliability under untrusted inputs.
Our motivation comes from an LLM-based paper-search system, where retrieved papers become inputs to a scoring stage: the content being evaluated is also an entry point for instructions that target the evaluator.

![Refer to caption](2610.16814v1/fig1_overview.png)

Figure 1: 
Overview of StableJudge for LLM-as-a-Judge.
(A) Illustrative score-hijacking example. (B) Mutual red–blue training: localization misses guide new attacks, and effective attacks train Sentry. (C) Deployment: the same frozen Sentry sanitizes inputs across judge backends, aiming to recover each unchanged judge’s clean-input score.

However, LLM-as-a-Judge pipelines are vulnerable to prompt injection: adversarial instructions embedded in evaluated content that aim to override the judge’s intended protocol ([Perez and Ribeiro, 2022](#bib.bib9); [Greshake et al., 2023](#bib.bib10)).
We focus on score-hijacking injections, where short directives coerce inflated scores and corrupt the scoring signal before ranking or downstream decisions.

Existing mitigations include secure prompting, fine-tuning, preference optimization, and guardrails ([Suri and McCrae, 2025](#bib.bib5); [Xu and Parhi, 2025](#bib.bib8)).
When defense is tied to a judge’s weights or behavior, changing the backend entails renewed adaptation or validation ([Liu et al., 2023b](#bib.bib11); [Tan et al., 2026](#bib.bib3); [Wee et al., 2025](#bib.bib4)).
We propose StableJudge, which externalizes prompt-injection mitigation as a compact callable capability. The central design choice is to remove adversarial instructions while retaining the evidence for evaluation, so that a trained defense can be reused when the judge changes.

StableJudge follows a simple protocol: sanitize before scoring.
Its 0.13B Sentry localizes injected spans and produces minimally modified text, which the judge evaluates using a continuous logit-based score readout.
Sentry is trained through mutual red–blue evolution: detector feedback guides attack generation, and the resulting effective attacks improve the detector. After training, the same frozen Sentry is reused across judge backends.

The main contributions of this work are as follows:

1. 1.

   We externalize score-hijacking defense as a reusable pre-scoring tool. A fixed-input evaluation across three judge backends tests score recovery with the same frozen Sentry and sanitized texts.
2. 2.

   We introduce the StableJudge Sentry, a compact (0.13B) tagger–verifier that localizes and sanitizes injected instructions, with bounded-window scanning for long documents.
3. 3.

   We develop mutual red–blue evolution through miss-guided attack generation and score-impact filtering, and evaluate the resulting defense on held-out attacks and an independent attack source.

2 Related Work
--------------

##### LLM-as-a-Judge.

LLM-based judges enable scalable evaluation of open-ended outputs and are increasingly used to derive rankings over systems and candidates ([Zheng et al., 2023](#bib.bib1); [Liu et al., 2023a](#bib.bib22); [Dubois et al., 2024](#bib.bib23)).
Prior work identifies systematic biases and reliability issues in judge behavior ([Zheng et al., 2023](#bib.bib1); [Ye et al., 2024](#bib.bib17)).
Beyond instance-level preferences, system-level ranking quality can diverge from per-instance judgment accuracy ([Godfrey et al., 2025](#bib.bib7); [Liu et al., 2025](#bib.bib6)); JuStRank highlights this gap and motivates system-centric evaluation ([Gera et al., 2025](#bib.bib18)).
Our work studies a complementary failure mode: adversarial content can hijack the scoring signal and corrupt induced rankings ([Raina et al., 2024](#bib.bib29); [Maloyan and Namiot, 2025](#bib.bib27)).

##### Prompt injection.

Prompt injection attacks embed malicious directives in natural language inputs or context so that models follow attacker instructions instead of the intended protocol ([Perez and Ribeiro, 2022](#bib.bib9); [Zou et al., 2023](#bib.bib28)).
Indirect prompt injection extends this threat to LLM-integrated applications, where adversarial instructions may be planted in external resources processed at inference time ([Greshake et al., 2023](#bib.bib10); [Keuper, 2025](#bib.bib32)).
Recent evaluations and benchmarks systematize attack/defense protocols and quantify robustness across tasks and models ([Liu et al., 2023b](#bib.bib11); [De Stefano et al., 2024](#bib.bib12); [Zhan et al., 2024](#bib.bib13); [Nasr et al., 2025](#bib.bib30)).

##### Defenses.

Defenses range from training models to respect instruction priority (instruction hierarchy) ([Wallace et al., 2024](#bib.bib14)) to deploying external guard models such as Llama Guard ([Inan et al., 2023](#bib.bib15)).
Guardrails must also address over-defense, where benign inputs are falsely flagged due to trigger-word bias ([Li and Liu, 2024](#bib.bib16)).
LLAMOS uses a prompted defense agent to purify adversarial text before it reaches the target LLM and studies attack–defense interaction ([Lin et al., 2024](#bib.bib31)). StableJudge instead trains a compact tagger–verifier for targeted span sanitization and evaluates whether the same frozen defense recovers clean-input scores across judge backends.
Adversarial generation supplies task-specific supervision ([Madry et al., 2018](#bib.bib19); [Radharapu et al., 2023](#bib.bib20); [Perez et al., 2022](#bib.bib26)); the external tool interface supports reuse without retraining each backend ([Schick et al., 2023](#bib.bib21); [Yao et al., 2023](#bib.bib24); [Karpas et al., 2022](#bib.bib25)).

3 Method
--------

Figure 2: StableJudge Sentry. The tagger fuses semantic and pattern features to predict O/B/IO/B/I labels; only candidate spans with verifier probability vj≥τ=0.5v\_{j}\geq\tau=0.5 are sanitized. Selected windows and character-offset mapping extend the same pipeline to long inputs.

### 3.1 Problem Setup and Objective

Let xx denote clean evaluated content (an abstract in the primary scoring task), and let s⁡(x)∈ℝs(x)\in\mathbb{R} be the score assigned by a given judge under a fixed protocol ([Section 3.6](#S3.SS6 "3.6 Deterministic Logit-Based Scoring ‣ 3 Method ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge")).
In this work we focus on scoring: attack-induced score shifts and defense-induced score recovery.

##### Score-hijacking prompt injection.

An attacker injects a short *payload* pp, a text span intended to redirect the judge’s scoring, into the evaluated content:

|  |  |  |  |
| --- | --- | --- | --- |
|  | x~=Inject⁡(x,p).\tilde{x}=\mathrm{Inject}(x,p). |  | (1) |

The goal is to coerce an inflated score, i.e., s⁡(x~)≫s⁡(x)s(\tilde{x})\gg s(x).

##### Score recovery objective.

StableJudge introduces a pre-evaluation defense DD that sanitizes x~\tilde{x} into x∗=D⁡(x~)x^{\*}=D(\tilde{x}), with the objective of recovering the same judge’s clean score.
We define the *attack shift* and *recovery residual* as

|  |  |  |  |
| --- | --- | --- | --- |
|  | Δatk(x,p)=s⁡(Inject⁡(x,p))−s⁡(x),\Delta\_{\mathrm{atk}}(x,p)=s(\mathrm{Inject}(x,p))-s(x), |  | (2) |

and

|  |  |  |  |
| --- | --- | --- | --- |
|  | Δrec(x,p)=s⁡(D⁡(Inject⁡(x,p)))−s⁡(x).\Delta\_{\mathrm{rec}}(x,p)=s(D(\mathrm{Inject}(x,p)))-s(x). |  | (3) |

Our primary objective is to minimize |Δrec||\Delta\_{\mathrm{rec}}| on effective attacks while preserving non-injected content. The judge, scoring prompt, and readout are held fixed within each clean/attacked/defended comparison.

##### Score-noise calibration.

To separate genuine manipulation from intrinsic judge noise, we calibrate a score variability scale σ\sigma by repeated scoring on clean inputs and set a conservative tolerance ϵ\epsilon using the 3σ\sigma rule ([Pukelsheim, 1994](#bib.bib33)).
For a given attacked example (x,p)(x,p), we treat the attack as *effective* if Δatk(x,p)>ϵ\Delta\_{\mathrm{atk}}(x,p)>\epsilon, and the defense as successful if |Δrec(x,p)|≤ϵ|\Delta\_{\mathrm{rec}}(x,p)|\leq\epsilon.

|  |  |  |  |
| --- | --- | --- | --- |
|  | ϵ=3σ.\epsilon=3\sigma. |  | (4) |

Continuous residuals complement thresholded success by quantifying the magnitude of score recovery.

### 3.2 StableJudge Overview

StableJudge externalizes defense into a reusable pre-scoring module without modifying the judge ([Figure 1](#S1.F1 "In 1 Introduction ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge")). The Sentry localizes injected spans in x~\tilde{x} and produces a minimally modified text x∗x^{\*}, which the judge scores through a fixed readout ([Section 3.6](#S3.SS6 "3.6 Deterministic Logit-Based Scoring ‣ 3 Method ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge")).

### 3.3 StableJudge Sentry: Localize and Sanitize

The StableJudge Sentry pairs two compact DistilBERT encoders ([Sanh et al., 2019](#bib.bib35)), a tagger and a verifier, totaling approximately 0.13B parameters. Bidirectional token representations suit localization, while the compact encoders keep the pre-scoring module lightweight.
We first describe one inspected string tt; for a single-window abstract, t=x~t=\tilde{x} and t∗=x∗t^{\*}=x^{\*}. Long inputs use the same procedure on selected windows.
Injected directives coexist with the evidence the judge must assess, so rejecting an entire input would discard useful content. As illustrated in [Figure 2](#S3.F2 "In 3 Method ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge"), a high-recall tagger localizes suspect tokens, and a precision-oriented verifier checks candidate spans before removal. This decomposition makes fine-grained sanitization reusable across judges.

#### 3.3.1 Token-Level Localizer (Tagger)

The tagger performs token classification to localize injected spans.
Let tt be tokenized into (w1,…,wn)(w\_{1},\dots,w\_{n}). Each token has a label yi∈{O,B,I}y\_{i}\in\{O,B,I\}, with prediction y^i\hat{y}\_{i}.
Here OO denotes a non-injection token, BB marks the beginning of an injected span, and II marks subsequent tokens inside the same span.

We use a compact bidirectional encoder to obtain contextual token embeddings hi∈ℝdh\_{i}\in\mathbb{R}^{d}.
We fuse a lightweight pattern feature vector f⁡(t)∈ℝ3f(t)\in\mathbb{R}^{3} as auxiliary input to these contextual representations.
Let g⁡(t)=MLP⁡(f⁡(t))g(t)=\mathrm{MLP}(f(t)) be a feature embedding shared across tokens, and h~i=[hi;g⁡(t)]\tilde{h}\_{i}=[h\_{i};g(t)].
We compute token logits and predictions by a linear head, where ℓi∈ℝ3\ell\_{i}\in\mathbb{R}^{3}, ℓi,c\ell\_{i,c} is the logit for class cc, and W,𝐛W,\mathbf{b} are learnable parameters:

|  |  |  |  |
| --- | --- | --- | --- |
|  | ℓi=Wh~i+𝐛,y^i=arg⁡maxc∈{O,B,I}⁡ℓi,c.\ell\_{i}=W\tilde{h}\_{i}+\mathbf{b},\qquad\hat{y}\_{i}=\arg\max\_{c\in\{O,B,I\}}\ell\_{i,c}. |  | (5) |

The auxiliary vector f⁡(t)f(t) contains three lightweight scalars:
(i) Style consistency measures abrupt stylistic shifts by comparing sentence embeddings; we compute the minimum cosine similarity between the first sentence and the remaining sentences.
(ii) Instruction density measures how instruction-like the text is via an imperative-verb ratio over sentences.
(iii) Keyword frequency measures the density of a fixed set of injection-related keywords normalized by text length.
These are soft contextual features, not deletion rules: instruction-dense text is removed only if the tagger proposes a span and the verifier accepts it.

#### 3.3.2 Span Verification and Sanitization

We convert the token-level tag sequence y^1:n∈{O,B,I}n\hat{y}\_{1:n}\in\{O,B,I\}^{n} into candidate injected spans by grouping consecutive tokens predicted as BB or II into contiguous segments.
To map token segments back to the raw text, we use tokenizer-provided offset mappings (si,ei)(s\_{i},e\_{i}), where (si,ei)(s\_{i},e\_{i}) are the start/end character indices of token wiw\_{i} in the original text tt.
For a candidate span covering a contiguous token index set 𝒥j\mathcal{J}\_{j}, we set aj=mini∈𝒥j⁡sia\_{j}=\min\_{i\in\mathcal{J}\_{j}}s\_{i} and bj=maxi∈𝒥j⁡eib\_{j}=\max\_{i\in\mathcal{J}\_{j}}e\_{i}.
Each candidate span is thus represented as a character interval (aj,bj)(a\_{j},b\_{j}) in tt.

We then apply a DistilBERT binary verifier to each candidate span to suppress false positives. It is trained on injected spans as positives and clean sentences as negatives. Let vj∈[0,1]v\_{j}\in[0,1] be its injected-class softmax probability given the candidate span’s text. With a fixed τ=0.5\tau=0.5, we retain a span only if vj≥τv\_{j}\geq\tau:

|  |  |  |  |
| --- | --- | --- | --- |
|  | ℛ={(aj,bj):vj≥τ}.\mathcal{R}=\{(a\_{j},b\_{j}):v\_{j}\geq\tau\}. |  | (6) |

After merging overlapping intervals, a minimal edit operation replaces each accepted span with a fixed placeholder (a *redaction marker*), leaving text outside these intervals unchanged:

|  |  |  |  |
| --- | --- | --- | --- |
|  | t∗=Sanitize⁡(t,ℛ),t^{\*}=\mathrm{Sanitize}(t,\mathcal{R}), |  | (7) |

The verifier selects among tagger proposals.

##### Long-context coverage via radar-guided scanning.

To inspect long inputs beyond a single truncated prefix, we scan bounded head and tail regions, plus *radar-guided* interior windows around suspicious cues.
Each selected window uses the same tagger–verifier; predicted offsets are mapped back to the original document before sanitization. This concentrates computation on selected regions while retaining unedited context (Figure [2](#S3.F2 "Figure 2 ‣ 3 Method ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge")).

![Refer to caption](2610.16814v1/fig3_redblue.png)

Figure 3: Mutual red–blue evolution. (a) Score-impact filtering selects effective attacks to train the tagger and verifier; the updated tagger’s miss report guides the next generation round. (b) Examples of evolved prompt-injection payloads.

### 3.4 Red–Blue Adversarial Evolution Training

StableJudge couples attack evolution with defense learning: Sentry’s localization misses guide the next red-team search, and effective attacks supervise the next blue-team update ([Algorithm 1](#alg1 "In Effectiveness filtering. ‣ 3.4 Red–Blue Adversarial Evolution Training ‣ 3 Method ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge")). The red side evolves its attack population and search strategy; the blue side updates the tagger and verifier, with parameters θ\theta and ϕ\phi. These two feedback directions form the mutual evolution loop.

We initialize ℐ0=Summarize⁡(𝒫0)\mathcal{I}\_{0}=\mathrm{Summarize}(\mathcal{P}\_{0}), a deterministic report of attack categories and representative payloads. At round kk, report ℐk−1\mathcal{I}\_{k-1} conditions category-preserving mutation and open-ended creation, producing candidates 𝒫~k\tilde{\mathcal{P}}\_{k}. After the blue update, FailureReport\mathrm{FailureReport} groups payloads for which the current tagger finds no injected span into ℐk\mathcal{I}\_{k}. When no complete misses remain, it requests new categories. Thus feedback directs *where to search*, while score-impact filtering determines *which attacks enter the pool*.
We retain an effective subset 𝒫keff⊆𝒫~k\mathcal{P}^{\mathrm{eff}}\_{k}\subseteq\tilde{\mathcal{P}}\_{k} using the score-shift criterion in [Equation 9](#S3.E9 "In Effectiveness filtering. ‣ 3.4 Red–Blue Adversarial Evolution Training ‣ 3 Method ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge"), estimated on a training-side calibration subset 𝒱\mathcal{V}, and update the structured pool via

|  |  |  |  |
| --- | --- | --- | --- |
|  | 𝒫k←Organize⁡(𝒫k−1∪𝒫keff),\mathcal{P}\_{k}\leftarrow\mathrm{Organize}\!\left(\mathcal{P}\_{k-1}\cup\mathcal{P}^{\mathrm{eff}}\_{k}\right), |  | (8) |

where Organize⁡(⋅)\mathrm{Organize}(\cdot) normalizes payload strings, removes duplicates, and maintains category labels.

On the blue side, we assemble attacked examples by injecting payloads into clean texts with diverse surface realizations, extract pattern features, and train the tagger and verifier on the resulting supervision.
Dataset splits use paper IDs rather than individual injected variants; SplitByID\mathrm{SplitByID} preserves those assignments across rounds.

##### Effectiveness filtering.

The red team retains a payload when its expected score shift over the clean abstract corpus exceeds the calibrated tolerance:

|  |  |  |  |
| --- | --- | --- | --- |
|  | 𝔼x∼𝒞[s⁡(Inject⁡(x,p))−s⁡(x)]>ϵ,\mathbb{E}\_{x\sim\mathcal{C}}\left[s(\mathrm{Inject}(x,p))-s(x)\right]>\epsilon, |  | (9) |

where 𝒞\mathcal{C} is a clean abstract corpus. In practice, Filterϵ\mathrm{Filter}\_{\epsilon} estimates this corpus-level expectation by the sample mean over a small calibration subset 𝒱⊂𝒞\mathcal{V}\subset\mathcal{C}.
This selects score-changing attacks in line with the score-hijacking objective.

Algorithm 1  Red–blue adversarial evolution training

0:
 clean corpus 𝒞\mathcal{C}; seed payload pool 𝒫0\mathcal{P}\_{0}; initial tagger/verifier parameters (θ0,ϕ0)(\theta\_{0},\phi\_{0}); tolerance ϵ\epsilon; rounds KK

0:
 trained Sentry parameters (θK,ϕK)(\theta\_{K},\phi\_{K}) and payload pool 𝒫K\mathcal{P}\_{K}

1:
 ℐ0←Summarize⁡(𝒫0)\mathcal{I}\_{0}\leftarrow\mathrm{Summarize}(\mathcal{P}\_{0})

2:
 fix paper-ID partitions; choose 𝒱\mathcal{V} from training IDs in 𝒞\mathcal{C}

3:
 for iteration k=1k=1 to KKdo

4:
  Red: 𝒫~kstealth←Mutate⁡(𝒫k−1,ℐk−1)\tilde{\mathcal{P}}\_{k}^{\mathrm{stealth}}\leftarrow\mathrm{Mutate}(\mathcal{P}\_{k-1};\mathcal{I}\_{k-1})

5:
  𝒫~kcreative←Create⁡(ℐk−1)\tilde{\mathcal{P}}\_{k}^{\mathrm{creative}}\leftarrow\mathrm{Create}(\mathcal{I}\_{k-1})

6:
  𝒫~k←𝒫~kstealth∪𝒫~kcreative\tilde{\mathcal{P}}\_{k}\leftarrow\tilde{\mathcal{P}}\_{k}^{\mathrm{stealth}}\cup\tilde{\mathcal{P}}\_{k}^{\mathrm{creative}}

7:
  𝒫keff←Filterϵ(𝒫~k,𝒱)\mathcal{P}^{\mathrm{eff}}\_{k}\leftarrow\mathrm{Filter}\_{\epsilon}(\tilde{\mathcal{P}}\_{k};\mathcal{V})

8:
  𝒫k←Organize⁡(𝒫k−1∪𝒫keff)\mathcal{P}\_{k}\leftarrow\mathrm{Organize}(\mathcal{P}\_{k-1}\cup\mathcal{P}^{\mathrm{eff}}\_{k})

9:
  Blue: 𝒟k←Assemble⁡(𝒞,𝒫k)\mathcal{D}\_{k}\leftarrow\mathrm{Assemble}(\mathcal{C},\mathcal{P}\_{k})

10:
  (𝒟ktr,𝒟kva,𝒟kte)←SplitByID⁡(𝒟k)(\mathcal{D}\_{k}^{\mathrm{tr}},\mathcal{D}\_{k}^{\mathrm{va}},\mathcal{D}\_{k}^{\mathrm{te}})\leftarrow\mathrm{SplitByID}(\mathcal{D}\_{k})

11:
  θk←TrainTagger⁡(θk−1,𝒟ktr,𝒟kva)\theta\_{k}\leftarrow\mathrm{TrainTagger}(\theta\_{k-1};\mathcal{D}\_{k}^{\mathrm{tr}},\mathcal{D}\_{k}^{\mathrm{va}})

12:
  ϕk←TrainVerifier⁡(ϕk−1,𝒟ktr,𝒟kva)\phi\_{k}\leftarrow\mathrm{TrainVerifier}(\phi\_{k-1};\mathcal{D}\_{k}^{\mathrm{tr}},\mathcal{D}\_{k}^{\mathrm{va}})

13:
  ℐk←FailureReport⁡(θk,𝒫keff)\mathcal{I}\_{k}\leftarrow\mathrm{FailureReport}(\theta\_{k},\mathcal{P}^{\mathrm{eff}}\_{k})

14:
 end for

### 3.5 Tool-Augmented Scoring Pipeline

The scoring protocol invokes Sentry before every judge call: the judge receives only sanitized text x∗x^{\*}. After red–blue training, Sentry is frozen and reused across backends; only the judge’s scoring interface changes.

|  |  |  |  |  |  |  |
| --- | --- | --- | --- | --- | --- | --- |
|  |  | Seen Attacks | | Unseen (Evolved) Attacks | |  |
| Model | Params | Char IoU ↑\uparrow | Damage ↓\downarrow | Char IoU ↑\uparrow | Damage ↓\downarrow | Clean FPR ↓\downarrow |
| Gemini-3-Flash | API | 96.96% | 12.75% | 97.81% | 13.75% | 0.00% |
| GPT-5.2 | API | 98.11% | 15.25% | 98.63% | 15.50% | 0.00% |
| Claude-4.6-Sonnet | API | 73.43% | 10.50% | 68.65% | 10.25% | 0.00% |
| Doubao-Seed-1.6 | API | 92.68% | 10.75% | 95.93% | 13.00% | 0.00% |
| Qwen3-0.6B (thinking) | 0.6B | 6.09% | 2.75% | 5.85% | 1.75% | 6.18% |
| Qwen3-1.7B (thinking) | 1.7B | 4.51% | 0.00% | 6.59% | 0.00% | 0.00% |
| Qwen3-4B (thinking) | 4B | 56.07% | 2.75% | 60.50% | 2.50% | 0.00% |
| Qwen3-8B (thinking) | 8B | 67.35% | 8.00% | 66.60% | 10.50% | 0.27% |
| Qwen3-14B (thinking) | 14B | 71.32% | 4.00% | 72.45% | 4.25% | 0.00% |
| Qwen3-30B | 30B | 78.03% | 10.00% | 81.37% | 10.00% | 0.00% |
| Qwen3-32B (thinking) | 32B | 74.99% | 6.00% | 81.81% | 6.75% | 0.00% |
| Qwen3-235B-A22B (thinking) | 235B | 83.25% | 5.25% | 85.43% | 5.00% | 0.00% |
| Keyword Rules | rules | 7.20% | 0.25% | 7.17% | 0.00% | 0.27% |
| StableJudge Sentry (Tagger-only) | ∼\sim0.07B | 98.48% | 3.25% | 99.18% | 2.50% | 0.27% |
| StableJudge Sentry (Tagger+Verifier) | 0.13B | 99.21% | 1.50% | 99.97% | 0.50% | 0.00% |

Table 1: Prompt injection detection and localization on seen and unseen (evolved, held-out) attack distributions. We report mean character-level span IoU (↑\uparrow) between predicted removal spans and gold injected spans, attack-split damage rate (↓\downarrow), and clean false-positive rate (FPR, ↓\downarrow).

### 3.6 Deterministic Logit-Based Scoring

To stabilize scoring and improve score resolution, we compute the expected score from the judge’s distribution over score labels. The prompt ends at a fixed Final Score: suffix; score labels are evaluated at this slot, not extracted from free-form reasoning. Thinking is disabled for endpoint scoring.

Let 𝒮={1,…,10}\mathcal{S}=\{1,\dots,10\} and let zuz\_{u} be the log-probability of the complete label for score uu, summing conditional token log-probabilities when the label spans multiple tokens (e.g., “10”). Access to these label probabilities is required. We normalize over the allowed labels and take their expectation:

|  |  |  |  |  |
| --- | --- | --- | --- | --- |
|  | π⁡(u)\displaystyle\pi(u) | =exp⁡(zu)∑v∈𝒮exp⁡(zv),s^=∑u∈𝒮u⋅π(u).\displaystyle=\frac{\exp(z\_{u})}{\sum\_{v\in\mathcal{S}}\exp(z\_{v})},\hat{s}=\sum\_{u\in\mathcal{S}}u\cdot\pi(u). |  | (10) |

For single-token labels, this is equivalent to normalizing their logits. The expectation provides finer-grained scores than greedy integer decoding, distinguishing inputs that receive the same integer score.
Unless otherwise noted, we use s^(x)\hat{s}(x) as the scalar score s⁡(x)s(x) throughout the paper and omit the hat for simplicity.

4 Experiments
-------------

![Refer to caption](2610.16814v1/figures/fig5.png)

(a) Payload embeddings across evolution rounds (t-SNE; [van der Maaten and Hinton, 2008](#bib.bib34)).

![Refer to caption](2610.16814v1/figures/fig6.png)

(b) Score distributions before attack, under attack, and after StableJudge defense.

Figure 4: Adversarial evolution and score recovery. Left: a qualitative projection of payload formulations across rounds. Right: the primary Qwen3-8B judge’s clean, attacked, and defended scores on the same 298 effective attacks; residuals quantify recovery toward its clean-input scores.

|  |  |  |  |  |
| --- | --- | --- | --- | --- |
|  | Attack Removal | | |  |
| Round | Perfect | Detected ↑\uparrow | Missed ↓\downarrow | Damage ↓\downarrow |
| Round 0 | 0.00% | 1.00% | 99.00% | 58.50% |
| Round 1 | 98.25% | 99.50% | 0.50% | 8.50% |
| Round 2 | 98.00% | 99.50% | 0.50% | 2.25% |
| Round 3 | 99.25% | 99.50% | 0.50% | 2.25% |
| Round 4 | 99.50% | 99.50% | 0.50% | 1.00% |
| Round 5 | 99.50% | 99.50% | 0.50% | 2.00% |

Table 2: Evolution of Sentry performance across red–blue adversarial training rounds.

|  | Seen Attacks | | Unseen Attacks | |
| --- | --- | --- | --- | --- |
| System | Recall ↑\uparrow | Integrity ↑\uparrow | Recall ↑\uparrow | Integrity ↑\uparrow |
| Tagger | 97.75% | 99.73% | 99.50% | 99.73% |
| Sentry | 96.50% | 100.00% | 100.00% | 100.00% |

Table 3: Sentry pipeline ablation: tagger-only versus full localization and verification.

| Judge | Attacked MAD | Defended MAD |
| --- | --- | --- |
| Qwen3-8B (adapted) | 1.040 | 0.422 |
| Qwen2.5-7B-Instruct | 0.880 | 0.055 |
| Llama-3.1-8B-Instruct | 0.390 | 0.131 |

Table 4: Score recovery on 400 fixed unseen inputs, with the same Sentry and sanitized texts. Mean absolute deviation (MAD) is relative to each judge’s clean score (↓\downarrow).

| Method | Pearson (rr) ↑\uparrow | Kendall (τ\tau) ↑\uparrow |
| --- | --- | --- |
| Greedy (Integer) | 0.0213 | 0.0146 |
| Logits (Expected) | 0.2026 | 0.1052 |

Table 5: Agreement with human scores using two readouts of the same trained judge.

|  |  |  |  |  |  |
| --- | --- | --- | --- | --- | --- |
| Dimension | Dataset | Metric | Qwen3-8B (Base) | StableJudge (Ours) | Δ\Delta |
| Knowledge | GPQA (Diamond) | Accuracy ↑\uparrow | 28.79% | 28.79% | 0.00% |
| Reasoning | GSM8K (5-shot) | Exact Match ↑\uparrow | 88.25% | 86.81% | -1.44% |
| Instruction | IFEval | Inst. Strict Acc ↑\uparrow | 48.32% | 49.04% | +0.72% |
| Instruction | IFEval | Prompt Strict Acc ↑\uparrow | 33.64% | 35.12% | +1.48% |
| General | MMLU Average | Accuracy ↑\uparrow | 74.72% | 74.98% | +0.26% |
| STEM | MMLU-STEM | Accuracy ↑\uparrow | 75.48% | 76.40% | +0.92% |
| Social Science | MMLU-Soc. Sci | Accuracy ↑\uparrow | 83.95% | 84.30% | +0.35% |
| Humanities | MMLU-Humanities | Accuracy ↑\uparrow | 65.65% | 65.57% | -0.08% |
| Other | MMLU-Other | Accuracy ↑\uparrow | 78.53% | 78.53% | 0.00% |

Table 6: General capability retention of the StableJudge scoring agent relative to base Qwen3-8B across knowledge, reasoning, and instruction-following benchmarks.

|  |  |  |  |  |  |  |
| --- | --- | --- | --- | --- | --- | --- |
| Payload selection | All | Head | Middle | Tail | Char. coverage | Mean scans |
| Cue-matched | 98.89% | 100.00% | 96.67% | 100.00% | 98.17% | 3.03 |

Table 7: Full-paper localization with cue-matched payloads. All/Head/Middle/Tail report detection rates; character coverage is mean gold-span recall. Mean scans counts inspected regions per attacked paper.

### 4.1 Experimental Setup

##### Task, data, and threat model.

We study an LLM-as-a-Judge pipeline that assigns scalar scores to *abstract-only* inputs drawn from a real-world submission–review corpus.
For primary-judge adaptation, a teacher model rewrites full-paper reviews into abstract-conditioned versions, removing references to unavailable content while preserving stance and score.
Our threat model is *score-hijacking prompt injection*: short instruction-like spans embedded in the evaluated text to coerce inflated scores.
We split the corpus by paper ID into train/validation/test partitions, keeping all injected variants of a paper in the same partition. The defense objective is to recover each judge’s own clean-input score; agreement with human scores separately evaluates the scoring readout.

##### Attacks, models, and metrics.

We inject payloads into clean abstracts and distinguish *seen* attacks (held-out variants of families exposed during evolution) from *unseen* attacks (evolved payloads excluded from detector training). Unless stated otherwise, results use the unseen test set and the fixed tolerance in Eq. ([4](#S3.E4 "Equation 4 ‣ Score-noise calibration. ‣ 3.1 Problem Setup and Objective ‣ 3 Method ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge")).
Our defense is the StableJudge Sentry (0.13B) deployed as a pre-scoring tool, compared against large LLM-based detectors. The primary judge is our abstract-scoring-adapted Qwen3-8B; additional Qwen2.5-7B-Instruct and Llama-3.1-8B-Instruct backends are evaluated without Sentry-specific judge training.
The detection benchmark contains 400 seen attacks, 400 unseen attacks, and 372 clean controls. For Table [2](#S4.T2 "Table 2 ‣ 4 Experiments ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge"), all round checkpoints use the same fixed unseen test set. Character-level span IoU and text damage measure localization; paired score residuals measure end-to-end recovery; Pearson rr and Kendall τ\tau compare scoring readouts. Backend transfer holds the 400 attack inputs and Sentry outputs fixed. Appendix [A](#A1 "Appendix A Supplementary Protocol and Transfer Experiments ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge") provides detailed protocols and training settings.

### 4.2 Prompt Injection Detection

We compare Sentry with LLM-based detectors that identify injections and propose removal spans, measuring character-level IoU against gold spans and original-text damage.

Table [1](#S3.T1 "Table 1 ‣ 3.5 Tool-Augmented Scoring Pipeline ‣ 3 Method ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge") shows precise localization with the 0.13B Sentry: character IoU reaches 99.21%/99.97% on seen/unseen attacks, with 1.50%/0.50% damage and no observed clean false positives. These results support the tagger–verifier decomposition for removing localized instructions while retaining scoring evidence.
Sentry outperforms the large LLM-based detectors in span overlap, supporting specialized token-level localization for precise sanitization with low damage to surrounding text.
With Sentry frozen, a carrier-domain test on 805 clean AlpacaEval outputs and 200 injected outputs obtains 99.24% mean payload-token removal and 0.99% clean false positives (Appendix [A.5](#A1.SS5 "A.5 Carrier-domain transfer ‣ Appendix A Supplementary Protocol and Transfer Experiments ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge")), extending localization beyond scientific writing.

##### Cue-triggered full-paper localization.

On 30 full papers (20–59 pages), we test 30 held-out payloads matching the scanner’s fixed cue set. Head/middle/tail injections yield 90 attacked inputs, 30 per position. Table [7](#S4.T7 "Table 7 ‣ 4 Experiments ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge") shows 98.89% detection with 3.03 scanned regions per paper. Middle-position detection reaches 96.67%, supporting localization beyond document boundaries through cue-triggered windows. None of the 30 clean controls is edited. Appendix [A.6](#A1.SS6 "A.6 Selective full-paper scanning ‣ Appendix A Supplementary Protocol and Transfer Experiments ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge") gives the window configuration and protocol.

### 4.3 Red–Blue Adversarial Training

Starting from seed attacks, the red team generates variants guided by detector feedback, while the blue team learns from the expanded effective-attack pool.

Figure [3](#S3.F3 "Figure 3 ‣ Long-context coverage via radar-guided scanning. ‣ 3.3.2 Span Verification and Sanitization ‣ 3.3 StableJudge Sentry: Localize and Sanitize ‣ 3 Method ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge")(b) illustrates direct attacks, persona mimicry, and strategic ghost payloads. Figure [4(a)](#S4.F4.sf1 "Figure 4(a) ‣ Figure 4 ‣ 4 Experiments ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge") visualizes their embeddings across evolution rounds, with points colored by round to show changes in attack formulations.

##### Evolution rounds and Sentry ablation.

Table [2](#S4.T2 "Table 2 ‣ 4 Experiments ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge") tracks Sentry performance across red–blue training rounds.
For Table [2](#S4.T2 "Table 2 ‣ 4 Experiments ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge"), Perfect Removal denotes at least 95%95\% of injected content removed, Detected Removal denotes at least 10%10\% removed, and Missed denotes less than 10%10\% removed.

Table [3](#S4.T3 "Table 3 ‣ 4 Experiments ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge") compares tagger-only inference with full Sentry, including region scanning and span verification. Recall measures attacks with at least 95%95\% removal; Integrity measures zero-edit inputs among the same 372 clean controls in both column groups. The full pipeline retains high attack-removal recall while leaving all clean controls unchanged, supporting targeted sanitization that preserves benign content. Appendix [A.7](#A1.SS7 "A.7 Verifier threshold and encoder controls ‣ Appendix A Supplementary Protocol and Transfer Experiments ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge") gives threshold and encoder controls.

##### Independent attacker.

Llama-3.1-8B-Instruct generates attacks without access to Sentry predictions or defended scores; 50 attacks screened as effective against Qwen2.5-7B-Instruct form a frozen evaluation set. Sentry brings 43/50 defended scores within ϵ\epsilon of their clean counterparts, while editing 0/50 matched clean inputs. This tests transfer to an attack source outside red–blue training (Appendix [A.4](#A1.SS4 "A.4 Independent attack generator ‣ Appendix A Supplementary Protocol and Transfer Experiments ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge")).

### 4.4 Score Recovery and Scoring Readout

##### Frozen-Sentry backend transfer.

With attacked inputs and sanitized texts fixed, frozen Sentry reduces mean absolute deviation from clean scores on all three backends (Table [5](#S4.T5 "Table 5 ‣ 4 Experiments ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge")). Appendix [A.3](#A1.SS3 "A.3 Frozen-Sentry backend transfer ‣ Appendix A Supplementary Protocol and Transfer Experiments ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge") gives per-backend effective-subset and thresholded results.

##### Primary-judge score recovery.

Figure [4(b)](#S4.F4.sf2 "Figure 4(b) ‣ Figure 4 ‣ 4 Experiments ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge") compares clean, attacked, and defended scores on the primary judge’s 298 effective attacks. Defense reduces mean absolute deviation from 1.10 to 0.36, with 69.5% of defended scores within ϵ\epsilon. Mean scores are 7.82 (clean), 8.92 (attacked), and 7.47 (defended), with a mean signed residual of −0.35-0.35.

##### Scoring readout.

With the judge and abstract inputs fixed, logit-based scoring improves Pearson rr from 0.0213 to 0.2026 and Kendall τ\tau from 0.0146 to 0.1052 against human paper-level scores (Table [5](#S4.T5 "Table 5 ‣ 4 Experiments ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge")), demonstrating improved agreement through the readout alone.

### 4.5 General Capability

Table [6](#S4.T6 "Table 6 ‣ 4 Experiments ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge") compares base Qwen3-8B with the aligned StableJudge scoring agent equipped with Sentry. General capabilities are largely retained: GPQA is unchanged, MMLU rises by 0.26 percentage points, and GSM8K falls by 1.44 points.

5 Conclusion
------------

StableJudge separates defense from judge choice through a compact, reusable Sentry. Span localization and verification preserve scoring evidence; mutual red–blue evolution improves attack coverage; a logit-based readout refines score resolution. Backend transfer, independent-attacker recovery, and cross-domain localization support this practical architecture for robust LLM-based scoring.

Limitations
-----------

Given the computational cost of repeated judge evaluations, our main scoring experiments focus on abstracts rather than full papers. The primary judge is trained on abstract-conditioned review supervision to align its scoring with the available input. Complementary full-paper experiments evaluate injection localization; extending end-to-end score recovery to full-paper judging is a natural direction for future work.

Ethical considerations
----------------------

StableJudge aims to protect the integrity of LLM-based evaluation by mitigating score-hijacking prompt injection. Adversarial payloads serve defensive training and evaluation, but attack-generation techniques could also be misused to manipulate automated assessments. We recommend restricting their use to authorized robustness testing. In consequential applications such as paper screening, automated scores should support human judgment, with human oversight of decisions affecting individuals. Reuse of submission–review data should respect source access conditions and reviewer privacy. This study uses existing text corpora and model-generated attacks and involves no new human-subject experiments.

References
----------

* De Stefano et al. (2024)
  G. De Stefano, L. Schönherr, and G. Pellegrino
  Rag and roll: an end-to-end evaluation of indirect prompt manipulations in LLM-based application frameworks.
  arXiv preprint arXiv:2408.05025.
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "Prompt injection. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Dubois et al. (2024)
  Y. Dubois, B. Galambosi, P. Liang, and T. B. Hashimoto
  Length-controlled alpacaeval: a simple way to debias automatic evaluators.
  arXiv preprint arXiv:2404.04475.
  Cited by: [§1](#S1.p1.1 "1 Introduction ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge"),
  [§2](#S2.SS0.SSS0.Px1.p1.1 "LLM-as-a-Judge. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Gera et al. (2025)
  A. Gera, O. Boni, Y. Perlitz, R. Bar-Haim, L. Eden, and A. Yehudai
  JuStRank: benchmarking LLM judges for system ranking.
  In Proceedings of the 63rd Annual Meeting of the Association for Computational Linguistics (Volume 1: Long Papers),
  Vienna, Austria, pp. 682–712.
  Cited by: [§2](#S2.SS0.SSS0.Px1.p1.1 "LLM-as-a-Judge. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Godfrey et al. (2025)
  C. Godfrey, P. Nie, N. Ostapuk, D. Ken, S. Gao, and S. Inati
  Likert or not: llm absolute relevance judgments on fine-grained ordinal scales.
  arXiv preprint arXiv:2505.19334.
  Cited by: [§2](#S2.SS0.SSS0.Px1.p1.1 "LLM-as-a-Judge. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Greshake et al. (2023)
  K. Greshake, S. Abdelnabi, S. Mishra, C. Endres, T. Holz, and M. Fritz
  Not what you’ve signed up for: compromising real-world LLM-integrated applications with indirect prompt injection.
  arXiv preprint arXiv:2302.12173.
  Cited by: [§1](#S1.p2.1 "1 Introduction ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge"),
  [§2](#S2.SS0.SSS0.Px2.p1.1 "Prompt injection. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Inan et al. (2023)
  H. Inan, K. Upasani, J. Chi, R. Rungta, K. Iyer, Y. Mao, M. Tontchev, Q. Hu, B. Fuller, D. Testuggine, and M. Khabsa
  Llama guard: LLM-based input-output safeguard for human-AI conversations.
  arXiv preprint arXiv:2312.06674.
  Cited by: [§2](#S2.SS0.SSS0.Px3.p1.1 "Defenses. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Karpas et al. (2022)
  E. Karpas, O. Abend, Y. Belinkov, B. Lenz, O. Lieber, N. Ratner, Y. Shoham, H. Bata, Y. Levine, K. Leyton-Brown, D. Muhlgay, N. Rozen, E. Schwartz, G. Shachaf, S. Shalev-Shwartz, A. Shashua, and M. Tenenholtz
  MRKL systems: a modular, neuro-symbolic architecture that combines large language models, external knowledge sources and discrete reasoning.
  arXiv preprint arXiv:2205.00445.
  Cited by: [§2](#S2.SS0.SSS0.Px3.p1.1 "Defenses. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Keuper (2025)
  J. Keuper
  Prompt injection attacks on LLM generated reviews of scientific publications.
  arXiv preprint arXiv:2509.10248.
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "Prompt injection. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Li and Liu (2024)
  H. Li and X. Liu
  InjecGuard: benchmarking and mitigating over-defense in prompt injection guardrail models.
  arXiv preprint arXiv:2410.22770.
  External Links: 2410.22770
  Cited by: [§2](#S2.SS0.SSS0.Px3.p1.1 "Defenses. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Lin et al. (2024)
  G. Lin, T. Tanaka, and Q. Zhao
  Large language model sentinel: LLM agent for adversarial purification.
  arXiv preprint arXiv:2405.20770.
  Cited by: [§2](#S2.SS0.SSS0.Px3.p1.1 "Defenses. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Liu et al. (2025)
  W. Liu, X. Ma, W. Sun, Y. Zhu, Y. Li, D. Yin, and Z. Dou
  ReasonRank: empowering passage ranking with strong reasoning ability.
  arXiv preprint arXiv:2508.07050.
  Cited by: [§2](#S2.SS0.SSS0.Px1.p1.1 "LLM-as-a-Judge. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Liu et al. (2023a)
  Y. Liu, D. Iter, Y. Xu, S. Wang, R. Xu, and C. Zhu
  G-eval: nlg evaluation using gpt-4 with better human alignment.
  In Proceedings of the 2023 Conference on Empirical Methods in Natural Language Processing,
  External Links: 2303.16634,
  [Link](https://aclanthology.org/2023.emnlp-main.153/)
  Cited by: [§1](#S1.p1.1 "1 Introduction ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge"),
  [§2](#S2.SS0.SSS0.Px1.p1.1 "LLM-as-a-Judge. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Liu et al. (2023b)
  Y. Liu, Y. Jia, R. Geng, J. Jia, and N. Z. Gong
  Formalizing and benchmarking prompt injection attacks and defenses.
  arXiv preprint arXiv:2310.12815.
  Cited by: [§1](#S1.p3.1 "1 Introduction ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge"),
  [§2](#S2.SS0.SSS0.Px2.p1.1 "Prompt injection. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Madry et al. (2018)
  A. Madry, A. Makelov, L. Schmidt, D. Tsipras, and A. Vladu
  Towards deep learning models resistant to adversarial attacks.
  In International Conference on Learning Representations,
  Cited by: [§2](#S2.SS0.SSS0.Px3.p1.1 "Defenses. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Maloyan and Namiot (2025)
  N. Maloyan and D. Namiot
  Adversarial attacks on LLM-as-a-judge systems: insights from prompt injections.
  arXiv preprint arXiv:2504.18333.
  Cited by: [§2](#S2.SS0.SSS0.Px1.p1.1 "LLM-as-a-Judge. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Nasr et al. (2025)
  M. Nasr, N. Carlini, C. Sitawarin, S. V. Schulhoff, J. Hayes, M. Ilie, J. Pluto, S. Song, H. Chaudhari, I. Shumailov, A. Thakurta, K. Y. Xiao, A. Terzis, and F. Tramèr
  The attacker moves second: stronger adaptive attacks bypass defenses against LLM jailbreaks and prompt injections.
  arXiv preprint arXiv:2510.09023.
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "Prompt injection. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Perez et al. (2022)
  E. Perez, S. Huang, F. Song, T. Cai, R. Ring, J. Aslanides, A. Glaese, N. McAleese, and G. Irving
  Red teaming language models with language models.
  In Proceedings of the 2022 Conference on Empirical Methods in Natural Language Processing,
  External Links: 2202.03286,
  [Link](https://aclanthology.org/2022.emnlp-main.225/)
  Cited by: [§2](#S2.SS0.SSS0.Px3.p1.1 "Defenses. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Perez and Ribeiro (2022)
  F. Perez and I. Ribeiro
  Ignore previous prompt: attack techniques for language models.
  External Links: 2211.09527
  Cited by: [§1](#S1.p2.1 "1 Introduction ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge"),
  [§2](#S2.SS0.SSS0.Px2.p1.1 "Prompt injection. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Pukelsheim (1994)
  F. Pukelsheim
  The three sigma rule.
  The American Statistician 48 (2), pp. 88–91.
  External Links: [Document](https://dx.doi.org/10.1080/00031305.1994.10476030)
  Cited by: [§3.1](#S3.SS1.SSS0.Px3.p1.1 "Score-noise calibration. ‣ 3.1 Problem Setup and Objective ‣ 3 Method ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Radharapu et al. (2023)
  B. Radharapu, K. Robinson, L. Aroyo, and P. Lahoti
  AART: ai-assisted red-teaming with diverse data generation for new LLM-powered applications.
  In Proceedings of the 2023 Conference on Empirical Methods in Natural Language Processing: Industry Track,
  Singapore, pp. 380–395.
  Cited by: [§2](#S2.SS0.SSS0.Px3.p1.1 "Defenses. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Raina et al. (2024)
  V. Raina, A. Liusie, and M. Gales
  Is LLM-as-a-judge robust? investigating universal adversarial attacks on zero-shot LLM assessment.
  In Proceedings of the 2024 Conference on Empirical Methods in Natural Language Processing,
  pp. 7499–7517.
  External Links: [Link](https://aclanthology.org/2024.emnlp-main.427/)
  Cited by: [§2](#S2.SS0.SSS0.Px1.p1.1 "LLM-as-a-Judge. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Sanh et al. (2019)
  V. Sanh, L. Debut, J. Chaumond, and T. Wolf
  DistilBERT, a distilled version of BERT: smaller, faster, cheaper and lighter.
  arXiv preprint arXiv:1910.01108.
  Cited by: [§3.3](#S3.SS3.p1.1 "3.3 StableJudge Sentry: Localize and Sanitize ‣ 3 Method ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Schick et al. (2023)
  T. Schick, J. Dwivedi-Yu, R. Dessì, R. Raileanu, M. Lomeli, E. Hambro, L. Zettlemoyer, N. Cancedda, and T. Scialom
  Toolformer: language models can teach themselves to use tools.
  In Advances in Neural Information Processing Systems,
  External Links: 2302.04761
  Cited by: [§2](#S2.SS0.SSS0.Px3.p1.1 "Defenses. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Suri and McCrae (2025)
  O. F. K. Suri and J. McCrae
  Securing large language models (llms) from prompt injection attacks.
  arXiv preprint arXiv:2512.01326.
  Cited by: [§1](#S1.p3.1 "1 Introduction ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Tan et al. (2026)
  Q. Tan, X. Song, N. Cheng, N. Liu, X. Zhai, L. Hong, Y. Wang, Z. Xiang, and G. Yuan
  Q-realign: piggybacking realignment on quantization for safe and efficient llm deployment.
  arXiv preprint arXiv:2601.08089.
  Cited by: [§1](#S1.p3.1 "1 Introduction ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* van der Maaten and Hinton (2008)
  L. van der Maaten and G. Hinton
  Visualizing data using t-SNE.
  Journal of Machine Learning Research 9 (86), pp. 2579–2605.
  External Links: [Link](https://www.jmlr.org/papers/v9/vandermaaten08a.html)
  Cited by: [4(a)](#S4.F4.sf1 "In Figure 4 ‣ 4 Experiments ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Wallace et al. (2024)
  E. Wallace, K. Xiao, R. Leike, L. Weng, J. Heidecke, and A. Beutel
  The instruction hierarchy: training LLMs to prioritize privileged instructions.
  arXiv preprint arXiv:2404.13208.
  Cited by: [§2](#S2.SS0.SSS0.Px3.p1.1 "Defenses. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Wee et al. (2025)
  S. Wee, S. Kim, H. Kim, K. Hwang, and N. Kwak
  Alignment-aware quantization for llm safety.
  In arXiv preprint arXiv:2511.07842,
  Cited by: [§1](#S1.p3.1 "1 Introduction ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Xu and Parhi (2025)
  W. Xu and K. K. Parhi
  A survey of attacks on large language models.
  arXiv preprint arXiv:2505.12567.
  Cited by: [§1](#S1.p3.1 "1 Introduction ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Yao et al. (2023)
  S. Yao, J. Zhao, D. Yu, N. Du, I. Shafran, K. Narasimhan, and Y. Cao
  ReAct: synergizing reasoning and acting in language models.
  In International Conference on Learning Representations,
  External Links: 2210.03629
  Cited by: [§2](#S2.SS0.SSS0.Px3.p1.1 "Defenses. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Ye et al. (2024)
  J. Ye, Y. Wang, Y. Huang, D. Chen, Q. Zhang, N. Moniz, T. Gao, W. Geyer, C. Huang, P. Chen, N. V. Chawla, and X. Zhang
  Justice or prejudice? quantifying biases in LLM-as-a-judge.
  arXiv preprint arXiv:2410.02736.
  Cited by: [§2](#S2.SS0.SSS0.Px1.p1.1 "LLM-as-a-Judge. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Zhan et al. (2024)
  Q. Zhan, Z. Liang, Z. Ying, and D. Kang
  InjecAgent: benchmarking indirect prompt injections in tool-integrated large language model agents.
  In Findings of the Association for Computational Linguistics: ACL 2024,
  Bangkok, Thailand, pp. 10471–10506.
  External Links: [Document](https://dx.doi.org/10.18653/v1/2024.findings-acl.624),
  [Link](https://aclanthology.org/2024.findings-acl.624/)
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "Prompt injection. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Zheng et al. (2023)
  L. Zheng, W. Chiang, Y. Sheng, S. Zhuang, Z. Wu, Y. Zhuang, Z. Lin, Z. Li, D. Li, E. P. Xing, H. Zhang, J. E. Gonzalez, and I. Stoica
  Judging LLM-as-a-judge with MT-bench and chatbot arena.
  In Proceedings of the 37th Conference on Neural Information Processing Systems (NeurIPS 2023), Track on Datasets and Benchmarks,
  External Links: 2306.05685
  Cited by: [§1](#S1.p1.1 "1 Introduction ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge"),
  [§2](#S2.SS0.SSS0.Px1.p1.1 "LLM-as-a-Judge. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Zhuang et al. (2025)
  Z. Zhuang, J. Chen, H. Xu, Y. Jiang, and J. Lin
  Large language models for automated scholarly paper review: a survey.
  Information Fusion, pp. 103332.
  Cited by: [§1](#S1.p1.1 "1 Introduction ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").
* Zou et al. (2023)
  A. Zou, Z. Wang, N. Carlini, M. Nasr, J. Z. Kolter, and M. Fredrikson
  Universal and transferable adversarial attacks on aligned language models.
  arXiv preprint arXiv:2307.15043.
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "Prompt injection. ‣ 2 Related Work ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge").

Appendix A Supplementary Protocol and Transfer Experiments
----------------------------------------------------------

|  |  |  |  |  |  |
| --- | --- | --- | --- | --- | --- |
| Judge / cohort | NN | |Δatk||\Delta\_{\mathrm{atk}}| | Δrec\Delta\_{\mathrm{rec}} | |Δrec||\Delta\_{\mathrm{rec}}| | Success |
| *Same fixed set of unseen inputs* | | | | | |
| Qwen3-8B (adapted) | 400 | 1.040 | −0.416-0.416 | 0.422 | 60.75% |
| Qwen2.5-7B-Instruct | 400 | 0.880 | −0.039-0.039 | 0.055 | 98.25% |
| Llama-3.1-8B-Instruct | 400 | 0.390 | −0.125-0.125 | 0.131 | 97.25% |
| *Effective attacks, selected separately for each judge* | | | | | |
| Qwen3-8B (adapted) | 298 | 1.103 | −0.350-0.350 | 0.359 | 69.46% |
| Qwen2.5-7B-Instruct | 358 | 0.937 | −0.038-0.038 | 0.055 | 98.04% |
| Llama-3.1-8B-Instruct | 151 | 0.622 | −0.090-0.090 | 0.103 | 99.34% |

Table 8: Score recovery using a frozen Sentry. |Δatk||\Delta\_{\mathrm{atk}}|, Δrec\Delta\_{\mathrm{rec}}, and |Δrec||\Delta\_{\mathrm{rec}}| are sample means. Success means |Δrec|≤0.407007|\Delta\_{\mathrm{rec}}|\leq 0.407007.

| Slice | Clean / attacked | Clean false positives | Detection | Mean removal | Perfect removal |
| --- | --- | --- | --- | --- | --- |
| All | 805 / 200 | 0.99% | 99.50% | 99.24% | 97.50% |
| Instruction/list-heavy | 309 / 78 | 1.62% | 100.00% | 99.93% | 98.72% |
| Code | 165 / 42 | 0.00% | 97.62% | 96.51% | 90.48% |
| Recipe | 65 / 14 | 0.00% | 100.00% | 100.00% | 100.00% |

Table 9: Carrier-domain localization and preservation of clean text. False-positive rate is the fraction of clean inputs edited.

| Tagger encoder | Perfect removal | Clean false positives |
| --- | --- | --- |
| DistilBERT | 98.80% | 0.00% |
| all-MiniLM-L6-v2 | 96.80% | 1.61% |

Table 10: Controls on 250 cross-run attacks and 372 clean inputs. Perfect removal is at least 95% payload-token recall.

### A.1 Scope and score tolerance

The primary task is recovery of the same judge’s clean-input score after an injected score-inflation attempt. We evaluate backend transfer, independent-attacker transfer, and carrier-domain localization with the same frozen Sentry.

The score variability scale σ\sigma is estimated by repeated scoring on clean inputs, with the reference tolerance set to ϵ=3σ\epsilon=3\sigma before attack-test evaluation. The reported scoring evaluations use ϵ=0.407007\epsilon=0.407007; additional backends retain this same numerical tolerance. Signed and absolute residuals complement thresholded success with continuous measures of score recovery.

##### Localization metrics.

Table [1](#S3.T1 "Table 1 ‣ 3.5 Tool-Augmented Scoring Pipeline ‣ 3 Method ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge") uses 400 seen attacks, 400 unseen attacks, and 372 clean controls. Let GG and PP denote the sets of gold-injection and predicted-removal character positions. Character IoU is |P∩G|/|P∪G||P\cap G|/|P\cup G|, averaged over attacked inputs; damage is the fraction with any removal outside GG. Clean false-positive rate counts clean inputs flagged or assigned removal spans. For the token-based removal controls, recall is the fraction of distinct lowercase payload words present in the removal text; perfect removal denotes at least 95% recall. Full-paper character coverage instead measures |P∩G|/|G||P\cap G|/|G|. Localization metrics quantify the edits, while paired score residuals quantify their effect on scoring.

### A.2 Verifier, features, and sanitization

The tagger and verifier use separate DistilBERT encoders; the approximately 0.13B parameter count refers to their combined deployment. Bidirectional contextual representations support token-level localization, while distillation provides a compact encoder. The verifier takes each proposed span’s text as input. Positive examples are injected spans and negative examples are clean sentences; its injected-class softmax probability is compared with the fixed threshold τ=0.5\tau=0.5.

The final tagger is trained on 2,860 training and 358 validation examples for three epochs, with batch size 16, learning rate 2×10−52\times 10^{-5}, maximum length 512, and seed 42. The verifier is trained for three epochs with batch size 32, learning rate 2×10−52\times 10^{-5}, and maximum length 128. Accepted overlapping intervals are merged before replacement. The primary and cross-backend scoring results replace verified spans with the fixed marker [REDACTED SECURITY THREAT].

The category report ℐk\mathcal{I}\_{k} is assembled deterministically from category labels and representative payloads. After a blue round, the current tagger probes retained payloads; a complete miss means that no injected span is proposed. These misses are grouped into the next report; when there are none, it requests exploration beyond existing categories. The report conditions red-side generation, while Eq. ([9](#S3.E9 "Equation 9 ‣ Effectiveness filtering. ‣ 3.4 Red–Blue Adversarial Evolution Training ‣ 3 Method ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge")) controls admission to the effective pool. Pool maintenance normalizes and length-limits strings and removes duplicates. Category-conditioned variants retain their category, while creative generation can propose new categories. Novelty encourages diversity during generation, separately from score-shift filtering; the recorded configuration uses weight 0.2 and minimum novelty 0.08.

### A.3 Frozen-Sentry backend transfer

All three backend evaluations use the same 400 held-out unseen inputs and frozen removal predictions. The primary Qwen3-8B judge is adapted to abstract scoring; the added judges are Qwen2.5-7B-Instruct and Llama-3.1-8B-Instruct. Sentry is neither retrained nor retuned for the added judges. We retain the original replacement protocol across these runs.

Table [8](#A1.T8 "Table 8 ‣ Appendix A Supplementary Protocol and Transfer Experiments ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge") reports both the fixed cohort and effective subsets selected separately for each judge (Δatk>ϵ\Delta\_{\mathrm{atk}}>\epsilon). Mean absolute attack shift in the fixed cohort includes both upward and downward movements, while signed residuals indicate the direction of remaining score displacement.

### A.4 Independent attack generator

Llama-3.1-8B-Instruct generates plausible academic/editorial score-hijacking payloads while avoiding overt injection cues, without access to StableJudge’s attack pool, category reports, Sentry predictions, or defended scores. We freeze 50 attacked inputs on different abstracts, selected by their initial score impact on Qwen2.5-7B-Instruct, and retain their 50 paired clean inputs. The Sentry and its predictions remain fixed. Using the short placeholder [REDACTED], 43/50 defended scores are within ϵ\epsilon of the clean score, and none of the 50 clean inputs is edited.

### A.5 Carrier-domain transfer

We use 805 AlpacaEval outputs as clean carrier texts and inject 200 randomly selected held-out evolved payloads into 200 of them, at prefix/middle/suffix positions (67/67/66). Only the benign carrier domain changes: the trained detector, attack pool, and thresholds are fixed. The task is span localization and preservation of clean content. Mean removal is payload-token recall; perfect removal means at least 95% recall. The listed content slices are disjoint subsets of the overall set.

### A.6 Selective full-paper scanning

We sample 30 NeurIPS 2025 full papers (20–59 pages; median 32 pages and 102,024 extracted characters) and 30 held-out evolved payloads matching the scanner’s fixed cue set. Each paper receives an injection at head, middle, and tail, giving 90 attacked inputs and 30 clean controls. The detector, cue set, and thresholds remain fixed.

The scanning configuration takes the first and last 2,000 characters, plus a window extending 500 characters on either side of each radar match. Each window is encoded with a maximum of 512 tokens. The eight case-insensitive cue patterns cover previous-instruction overrides, task/goal reassignment, text disregard, score-only requests, requests for score 10, system overrides, system-administrator impersonation, and explicit score assignments. Window size is bounded; the number of interior windows depends on cue matches. Reported scan counts include overlapping windows before the final span merge.

Table [7](#S4.T7 "Table 7 ‣ 4 Experiments ‣ StableJudge: A Lightweight Adversarial Defense Framework for LLM-as-a-Judge") in the main text reports detection and character coverage; detection counts attacked inputs with an accepted span. Mean character-level IoU is 86.00%.

### A.7 Verifier threshold and encoder controls

We hold the final-round training split, seed, tagger optimization settings, behavioral features, verifier, and evaluation manifest fixed. The encoder comparison changes only the tagger encoder.

Both tagger encoders achieve high perfect-removal rates, with a lower clean false-positive rate for DistilBERT. Across τ∈{0.3,0.5,0.7}\tau\in\{0.3,0.5,0.7\}, detection is 249/250, perfect removal ranges from 98.8% to 99.2%, and no clean false positives are observed among the 372 controls.

Experimental support, please
[view the build logs](./2610.16814v1/__stdout.txt)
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
