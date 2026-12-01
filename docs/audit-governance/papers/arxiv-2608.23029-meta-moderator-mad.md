---
title: "Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"
arxiv_id: "2608.23029"
source_url: "https://arxiv.org/html/2608.23029v1"
captured_at: "2026-12-01T04:59:38Z"
author: "Wentao Hu Affiliation: The Hong Kong Polytechnic University Zhuoyue WAN Affiliation: The Hong Kong Polytechnic University Jinhao Shen Affiliation: The Hong Kong Polytechnic University Chen Jason Zhang"
fetched_via: "scrapling extract get --ai-targeted"
---

Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition
=================================================================

Wentao Hu
Affiliation: The Hong Kong Polytechnic University
  
Zhuoyue WAN
Affiliation: The Hong Kong Polytechnic University
  
Jinhao Shen
Affiliation: The Hong Kong Polytechnic University
  
Chen Jason Zhang
Affiliation: The Hong Kong Polytechnic University
  
Xiaoyong Wei
Thanks:  Corresponding author
Affiliation: The Hong Kong Polytechnic University
Affiliation: Sichuan Universitywayne-wt.hu@connect.polyu.hk{jason-c.zhang, cs007.wei}@polyu.edu.hk
  
Qing Li
Affiliation: The Hong Kong Polytechnic University

###### Abstract

Multi-agent debate can improve large language model reasoning by eliciting diverse hypotheses and critiques, yet its performance is often constrained by weak moderation. Common pipelines rely on fixed budgets, agreement-based stopping, or untrained judges, leading to redundant deliberation and unreliable evidence aggregation.
We cast moderation as a meta-cognitive process, monitoring debate utility, controlling deliberation, and adjudicating a final answer, and introduce Meta-Moderator, a learnable framework that dynamically regulates debate and decides when to finalize an answer.
Meta-Moderator is trained independently of the debaters via outcome-driven policy optimization, making debate regulation an explicit capability rather than an incidental effect of prompting.
Across five benchmarks, Meta-Moderator outperforms widely used decision layers and transfers across tasks and system configurations. Further analyses show that it allocates debate more selectively and reduces mis-aggregation after informative hypotheses appear.111
Our code available at <https://github.com/Huenao/Meta-Moderator>.

1 Introduction
--------------

Large language models (LLMs) often achieve stronger reasoning when multiple agents are allowed to interact, critique one another, and iteratively refine their answers [14](#bib.bib4); [28](#bib.bib5); [6](#bib.bib6). This multi-agent debate (MAD) paradigm has produced consistent gains across tasks such as mathematical reasoning, multi-hop question answering, and factual verification, motivating the common belief that structured interaction yields more reliable reasoning than a single agent [39](#bib.bib9); [24](#bib.bib8).

![Refer to caption](2608.23029v1/intro.png)

Figure 1: Three common issues in standard multi-agent debate: redundancy, drift, and mis-aggregation.

Despite its promise, MAD is far from reliably beneficial. As shown in Figure [1](#S1.F1 "Figure 1 ‣ 1 Introduction ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"), debates can (i) become redundant, expending additional rounds that contribute little new information; (ii) drift away from the key uncertainty, accumulating plausible but irrelevant details; or (iii) mis-aggregate high-quality arguments into an incorrect final decision, for instance due to superficial consensus, last-round bias, or voting failures under dispersed opinions [5](#bib.bib3); [40](#bib.bib7); [10](#bib.bib11); [12](#bib.bib10); [21](#bib.bib39). These failure modes arise naturally when collective deliberation is run without reliable mechanisms for assessing progress, allocating deliberation, and committing to a final decision.

We argue that these issues point to a central, under-modeled bottleneck in MAD: the *moderator*. In real-world adversarial deliberation (e.g., courtroom argumentation), advocates focus on local evidence and persuasive reasoning, while a neutral adjudicator maintains global context, tracks what has been resolved, and decides when the discussion is ready for a decision. By contrast, most MAD systems treat moderation as a heuristic add-on: interaction is governed by fixed budgets, shallow consensus checks, or voting-based aggregation [10](#bib.bib11); [12](#bib.bib10). Recent work has begun to explore measurement-driven controllers that stop when debate signals plateau or when judge dynamics stabilize [7](#bib.bib12); [23](#bib.bib13). However, these approaches still rely on predefined signals and hand-chosen stopping criteria, rather than learning a moderation policy optimized for end-task accuracy. Some approaches introduce an LLM judge, but it typically operates as a prompted black-box evaluator rather than a policy optimized for regulating debate dynamics [28](#bib.bib5); [22](#bib.bib40). As a result, the very capabilities that determine whether debate translates into accuracy gains are left implicit and fragile.

This motivates a meta-cognitive view of moderation. Drawing inspiration from meta-reasoning and metacognition, which study how cognitive processes are monitored and regulated under limited resources [1](#bib.bib31); [4](#bib.bib32); [16](#bib.bib14); [13](#bib.bib15), we characterize effective moderation as a tightly coupled loop of three functions: Monitoring whether deliberation is making substantive progress versus repeating or drifting; Control allocating deliberation by deciding whether to prolong deliberation or commit to a decision [36](#bib.bib38); and Adjudication synthesizing a final answer from the debate content in a way that is robust to superficial agreement and aggregation biases. Under this perspective, moderation is not merely another round of object-level reasoning; it is a distinct, policy-like capability that must decide *when* further deliberation is worthwhile and *when* to commit to a final decision.

Motivated by this framing, we introduce Meta-Moderator, a framework for learnable moderation that treats debate regulation as a meta-level decision problem. Meta-Moderator learns an explicit moderation policy that decides, at each round, whether further deliberation is warranted or whether to stop and commit to a final answer. We train this policy independently from debaters with outcome-driven reinforcement learning, so that moderation becomes a dedicated, learnable competence rather than an incidental outcome of prompting or heuristic aggregation.

Our contributions are threefold:

* •

  We identify moderation as a central bottleneck in multi-agent debate and formalize MAD as a meta-level regulation problem characterized by a monitoring-control-adjudication loop.
* •

  We propose Meta-Moderator, a framework for *learnable moderation* that instantiates an explicit moderation policy to decide whether to continue deliberation or stop and commit to a final answer.
* •

  Across multiple reasoning tasks, we show that learned meta-level regulation improves final answer accuracy compared to common MAD baselines.

2 Related Work
--------------

### 2.1 Multi-Agent Debate

Multi-agent debate (MAD) aims to improve LLM reasoning by having agents propose answers, critique one another, and refine arguments [14](#bib.bib4). Subsequent work promotes divergent thinking, structured argumentation, and stronger verification in multimodal and retrieval-augmented settings [28](#bib.bib5); [40](#bib.bib7); [24](#bib.bib8).

However, recent analyses suggest that debate is not consistently beneficial. Gains are often attributable to diversity in initial answers rather than multi-round deliberation, and debate trajectories do not reliably increase correctness [10](#bib.bib11). Other work further reports conformity and bias amplification, where consensus-seeking dynamics suppress minority hypotheses and propagate shared errors [12](#bib.bib10). These findings imply that debate effectiveness depends not only on debaters’ object-level reasoning, but also on how debate is monitored, budgeted, and aggregated into a final decision.

Most MAD pipelines rely on fixed debate lengths, agreement-based stopping, or untrained judges. Measurement-driven stopping moves beyond fixed rounds but still depends on predefined signals and hand-tuned criteria [7](#bib.bib12); [23](#bib.bib13). We address this gap by learning a moderation policy optimized for end-task accuracy.

### 2.2 Metacognition for LLMs

Recent work on metacognition in LLMs mainly focuses on self-monitoring and self-regulation [16](#bib.bib14). Typical operationalizations include confidence estimation, uncertainty awareness, and failure prediction [25](#bib.bib18). Although such self-evaluative signals can be elicited, they are often miscalibrated and only weakly aligned with models’ true knowledge limitations [33](#bib.bib17); [34](#bib.bib16). Complementary work frames meta-reasoning as a control mechanism over actions such as tool use, retrieval, or allocating additional computation [27](#bib.bib19); [2](#bib.bib20); [13](#bib.bib15).

In contrast, we study metacognition as coordination in multi-agent deliberation: a moderator monitors agents’ externalized reasoning traces and regulates whether further debate is worthwhile. This motivates a learnable moderation policy for MAD.

### 2.3 Reinforcement Learning for LLMs

Reinforcement learning (RL) is increasingly used to shape LLM behavior beyond supervised fine-tuning [38](#bib.bib35); [32](#bib.bib36), including improving multi-step reasoning and learning decision policies for LLM-based agents [30](#bib.bib21); [18](#bib.bib22); [9](#bib.bib37). RL has also been applied to higher-level control, such as planning, tool selection, and allocating search or computation, making it a natural approach for learning meta-level policies over hierarchical reasoning processes [26](#bib.bib23); [8](#bib.bib24); [29](#bib.bib25); [37](#bib.bib26).

However, prior work largely optimizes a single agent’s reasoning or tool-use policy, leaving the moderation policy, when to stop and how to adjudicate multi-agent evidence, underexplored. We address this gap by training a meta-level moderator with GRPO to directly optimize end-task accuracy.

3 Meta-Moderator
----------------

### 3.1 Problem Formulation

Let 𝒳\mathcal{X} denote the input space (e.g., questions) and 𝒴\mathcal{Y} the output space (e.g., free-form or multiple-choice answers).
Given an instance x∈𝒳x\in\mathcal{X} with gold label y⋆∈𝒴y^{\star}\in\mathcal{Y}, we consider a multi-agent debate system composed of NN LLM-based debaters
𝒟={d1,…,dN}\mathcal{D}=\{d\_{1},\dots,d\_{N}\}.

#### Agent responses.

Each debater produces a textual response at round tt, denoted by rditr\_{d\_{i}}^{t}.
In our setting, rditr\_{d\_{i}}^{t} contains both *reasoning* and a *final answer*; we denote the extracted answer by ydit=fans(rdit)y\_{d\_{i}}^{t}=f\_{\mathrm{ans}}(r\_{d\_{i}}^{t}).
At initialization (t=0t=0), each debater independently generates an initial response:

|  |  |  |  |
| --- | --- | --- | --- |
|  | rdi0∼𝙸𝚗𝚒𝚝⁡(x),i∈{1,…,N},r\_{d\_{i}}^{0}\sim{\tt Init}(x),\quad i\in\{1,\dots,N\}, |  | (1) |

where 𝙸𝚗𝚒𝚝{\tt Init} samples an initial response conditioned on xx.

#### Debate dynamics.

The debate runs for at most TmaxT\_{\max} rounds. At each round t≥1t\geq 1, debater did\_{i} observes the set of other debaters’ responses from the previous round,

|  |  |  |  |
| --- | --- | --- | --- |
|  | ℛ−dit={rdjt−1∣j∈{1,…,N},j≠i},\mathcal{R}^{t}\_{-d\_{i}}=\{\,r\_{d\_{j}}^{t-1}\mid j\in\{1,\dots,N\},\,j\neq i\,\}, |  | (2) |

and updates its response via a one-round debate operator 𝙳𝚎𝚋𝚊𝚝𝚎{\tt Debate}:

|  |  |  |  |
| --- | --- | --- | --- |
|  | rdit∼𝙳𝚎𝚋𝚊𝚝𝚎⁡(x,ℛ−dit).r\_{d\_{i}}^{t}\sim{\tt Debate}\big(x;\mathcal{R}^{t}\_{-d\_{i}}\big). |  | (3) |

All debaters update in parallel using the responses from the previous round.

Let ℋt\mathcal{H}\_{t} denote the debate transcript from initialization through round tt:

|  |  |  |  |
| --- | --- | --- | --- |
|  | ℋt={rdiτ∣i∈{1,…,N},τ∈{1,…,t}}.\mathcal{H}\_{t}=\{r\_{d\_{i}}^{\tau}\mid i\in\{1,\dots,N\},\;\tau\in\{1,\dots,t\}\}. |  | (4) |

#### Decision layer.

A moderator (decision layer) observes the debate and may terminate at any round t≤Tmaxt\leq T\_{\max}. Formally, the system outputs

|  |  |  |  |
| --- | --- | --- | --- |
|  | y^=ℱ⁡(ℋt),\hat{y}=\mathcal{F}(\mathcal{H}\_{t}), |  | (5) |

where tt is the (data-dependent) stopping time chosen by the moderator. The function ℱ\mathcal{F} abstracts the *decision layer* of debate: it can be instantiated as majority voting over {ydit}i=1N\{y\_{d\_{i}}^{t}\}\_{i=1}^{N}, or as a judge model conditioning on ℋt\mathcal{H}\_{t}.

#### Objective.

Our goal is to maximize end-task correctness of the overall debate system by improving the decision layer:

|  |  |  |  |
| --- | --- | --- | --- |
|  | max𝔼[𝟏{y^=y⋆}],\max\;\mathbb{E}\big[\mathbf{1}\{\hat{y}=y^{\star}\}\big], |  | (6) |

where the expectation is over task instances and the stochasticity of debater generation and debate updates.
Next, we will parameterize ℱ\mathcal{F} as a *learnable* moderator policy that decides when to stop and how to adjudicate, enabling the system to better exploit debate evidence when producing y^\hat{y}.

### 3.2 Meta-Moderator Policy

![Refer to caption](2608.23029v1/framework.png)

Figure 2: Overview of Meta-Moderator. The moderator monitors debate states and adjudicates a final answer when the debate stops; it is trained via outcome-driven policy optimization and used as a drop-in decision layer.

The formulation above separates the debate layer, which generates multi-agent evidence through interaction, from the decision layer ℱ\mathcal{F}, which maps debate evidence to a single prediction and an adaptive stopping point. Most existing MAD systems instantiate ℱ\mathcal{F} with static heuristics or a prompted judge. In contrast, we parameterize ℱ\mathcal{F} as a Meta-Moderator: a learnable meta-level policy that performs monitoring, control (adaptive stopping), and adjudication over the evolving debate.

#### Moderator state.

At round tt, the moderator observes a debate state

|  |  |  |  |
| --- | --- | --- | --- |
|  | st=ϕ⁡(ℋt),s\_{t}=\phi(\mathcal{H}\_{t}), |  | (7) |

where ϕ⁡(⋅)\phi(\cdot) specifies the moderator’s input view. In general, ϕ\phi may expose the full transcript or a compressed representation. In this work, we use a round-level view:

|  |  |  |  |
| --- | --- | --- | --- |
|  | st=ϕ⁡(x,{rdit}i=1N),s\_{t}=\phi\left(x,\{r\_{d\_{i}}^{t}\}\_{i=1}^{N}\right), |  | (8) |

constructed from the question and the current-round debater responses. Importantly, debaters’ responses at round tt may include summaries of prior discussion, allowing sts\_{t} to encode relevant history without explicitly concatenating ℋt\mathcal{H}\_{t}.

#### Moderator policy and structured output.

The moderator is implemented as a conditional language-model policy πθ(⋅∣st)\pi\_{\theta}(\cdot\mid s\_{t}) that produces a structured moderation output.

#### Monitoring.

Monitoring refers to assessing whether the current debate state contains sufficient, non-redundant evidence for a reliable decision.
Rather than introducing an explicit scalar monitor, we treat monitoring as an implicit internal signal represented by the policy when producing its control decision at round tt.
Formally, the control distribution πθ(at∣st)\pi\_{\theta}(a\_{t}\mid s\_{t}) depends on sts\_{t} and thus implicitly captures whether additional deliberation is expected to be beneficial under the current debate evidence.

#### Control.

Control uses the monitoring assessment to regulate deliberation depth. The moderator selects a control decision

|  |  |  |  |
| --- | --- | --- | --- |
|  | at∈{CONTINUE,STOP},a\_{t}\in\{\texttt{CONTINUE},\texttt{STOP}\}, |  | (9) |

where CONTINUE allocates an additional debate round and STOP terminates deliberation.
While moderation can in principle include richer interventions that shape the next-step information flow (e.g., requesting counterexamples or verification), we focus on this minimal control space to isolate the core question: *is further interaction beneficial given sts\_{t}?*

#### Adjudication.

When the moderator decides to stop, it produces a single final prediction by aggregating multi-agent evidence in the current state. This is realized as conditional generation under the same policy:

|  |  |  |  |
| --- | --- | --- | --- |
|  | y^t∼πθ(⋅∣st,at=STOP),\hat{y}\_{t}\sim\pi\_{\theta}(\cdot\mid s\_{t},a\_{t}=\texttt{STOP}), |  | (10) |

yielding a learnable instantiation of ℱ\mathcal{F} that may adjudicate at an intermediate round rather than relying on a fixed horizon.
Unlike surface-level consensus, learnable adjudication can weigh competing rationales and identify unresolved inconsistencies before committing to y^t\hat{y}\_{t}.

Overall, Meta-Moderator performs inter-agent meta-level regulation by monitoring debate utility, controlling whether to continue deliberation, and adjudicating a final answer from accumulated debate evidence.

### 3.3 Training Data Construction

We train Meta-Moderator from an offline dataset of debate states.
For each training instance x∈𝒳′x\in\mathcal{X}^{\prime}, we run a fixed multi-agent debate protocol to obtain a multi-round transcript ℋt\mathcal{H}\_{t} up to TmaxT\_{\max}.
We then extract, for each round tt, the moderator-observable state

|  |  |  |  |
| --- | --- | --- | --- |
|  | st=ϕ⁡(x,{rdit∣i∈{1,…,N}}),s\_{t}=\phi\!\left(x,\{r\_{d\_{i}}^{t}\mid i\in\{1,\dots,N\}\}\right), |  | (11) |

where ϕ⁡(⋅)\phi(\cdot) is a deterministic formatting function that maps the question and the current-round debater responses into the moderator’s input.

Each training example is a tuple (st,y⋆,ηt)(s\_{t},y^{\star},\eta\_{t}).
Here ηt∈{0,1}\eta\_{t}\in\{0,1\} is an offline auxiliary signal indicating whether a correct
candidate answer already appears among debaters at round tt.
We compute ηt\eta\_{t} by automatically extracting each debater’s predicted answer from rditr\_{d\_{i}}^{t},
followed by dataset-specific normalization and matching against y⋆y^{\star}.
This signal is used only to shape rewards during training; at inference time, Meta-Moderator observes only sts\_{t} and never accesses gold labels.

### 3.4 Reinforcing Meta-Cognition in Debate

We train the Meta-Moderator to exhibit *meta-cognition* over multi-agent debate:
it must *monitor* whether the current debate state already contains sufficient evidence for a correct answer,
and *control* the process by either continuing deliberation or committing to a final answer.
Given a debate state sts\_{t}, the moderator generates a textual decision
zt∼πθ(⋅∣st)z\_{t}\sim\pi\_{\theta}(\cdot\mid s\_{t}).
We constrain the output space to two executable forms:

|  |  |  |  |
| --- | --- | --- | --- |
|  | zt∈{CONTINUE,STOP∥⟨answer⟩y^t⟨/answer⟩},z\_{t}\in\Big\{\texttt{CONTINUE},\;\texttt{STOP}\,\|\,\langle\texttt{answer}\rangle\hat{y}\_{t}\langle/\texttt{answer}\rangle\Big\}, |  | (12) |

which is parsed into an action-answer pair (at,y^t)(a\_{t},\hat{y}\_{t}).

#### Reward.

We use three additive reward components to reinforce (i) protocol-compliant decisions,
(ii) sufficiency monitoring for debate termination, and (iii) correctness upon commitment:

|  |  |  |  |  |
| --- | --- | --- | --- | --- |
|  | R⁡(st,zt)=Rfmt(zt)\displaystyle R(s\_{t},z\_{t})=R\_{\mathrm{fmt}}(z\_{t}) | +Rctrl(st,at)\displaystyle+R\_{\mathrm{ctrl}}(s\_{t},a\_{t}) |  | (13) |
|  |  | +Rans(y⋆,at,y^t).\displaystyle+R\_{\mathrm{ans}}(y^{\star},a\_{t},\hat{y}\_{t}). |  |

Format reward RfmtR\_{\mathrm{fmt}} enforces an *observable* and machine-parseable control protocol:
CONTINUE alone, or STOP with a properly delimited ⟨answer⟩\langle\texttt{answer}\rangle span.
We assign 11 for a valid format; for STOP without an answer span we give partial credit (0.50.5); otherwise 00.

Control reward RctrlR\_{\mathrm{ctrl}} reinforces *sufficiency monitoring*:
the moderator should stop when the debate already contains a gold-matching proposal, and continue otherwise.
We use an offline indicator ηt∈{0,1}\eta\_{t}\in\{0,1\}, where ηt=1\eta\_{t}=1 means that at round tt
at least one debater proposes a gold-matching answer (estimated by automatic answer extraction and normalization).
We reward STOP when ηt=1\eta\_{t}=1, and reward CONTINUE when ηt=0\eta\_{t}=0; otherwise the reward is 00.
This gold-derived signal is used only for offline reward shaping during training and is never provided as an inference-time input.

Answer reward RansR\_{\mathrm{ans}} reinforces *commitment correctness* and is only applied at termination:

|  |  |  |  |
| --- | --- | --- | --- |
|  | Rans(y⋆,at,y^t)={𝕀[y^t=y⋆],at=STOP,0,at=CONTINUE.R\_{\mathrm{ans}}(y^{\star},a\_{t},\hat{y}\_{t})=\begin{cases}\mathbb{I}[\hat{y}\_{t}=y^{\star}],&a\_{t}=\texttt{STOP},\\ 0,&a\_{t}=\texttt{CONTINUE}.\end{cases} |  | (14) |

Dataset-specific matching is used for correctness.

#### GRPO optimization.

For each state sts\_{t}, we sample GG candidate decisions {zt(i)}i=1G\{z\_{t}^{(i)}\}\_{i=1}^{G} from the old policy
and compute total rewards {R(i)}i=1G\{R^{(i)}\}\_{i=1}^{G}.
We construct group-relative advantages by normalizing rewards within the group:

|  |  |  |  |
| --- | --- | --- | --- |
|  | A(i)=R(i)−μ{R}σ{R},A^{(i)}=\frac{R^{(i)}-\mu\_{\{R\}}}{\sigma\_{\{R\}}}, |  | (15) |

and update πθ\pi\_{\theta} with a clipped surrogate objective and a KL regularizer, following GRPO [30](#bib.bib21).
More details are presented in Appendix [C](#A3 "Appendix C Learning Meta-Moderator with Reinforcement Learning ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").

### 3.5 Inference-Time Moderation Protocol

At test time, Meta-Moderator is used as a drop-in regulator for any fixed set of debaters.
Given an instance xx, the system iterates rounds t=0,1,…,Tmaxt=0,1,\dots,T\_{\max}:
(i) debaters produce responses {rdit}i=1..N\{r\_{d\_{i}}^{t}\}\_{i=1..N} under the debate protocol;
(ii) the moderator state st=ϕ⁡(x,{rdit}i=1..N)s\_{t}=\phi(x,\{r\_{d\_{i}}^{t}\}\_{i=1..N}) is constructed;
(iii) the moderator samples or decodes a decision ztz\_{t} from πθ(⋅∣st)\pi\_{\theta}(\cdot\mid s\_{t}) and parses it into (at,y^t)(a\_{t},\hat{y}\_{t}).
If at=CONTINUEa\_{t}=\texttt{CONTINUE}, the debate proceeds to the next round.
If at=STOPa\_{t}=\texttt{STOP}, the system terminates and returns y^t\hat{y}\_{t} as the final answer.
If no stop decision is made by TmaxT\_{\max}, the system terminates at TmaxT\_{\max} using the moderator’s final output.

Method
Use Moderator
GSM8K
AMC
MATH500
StrategyQA
MMLU

Single-agent
Llama-3.1-8B-Instruct

Naive
-
22.20
7.23
3.80
68.20
57.00

Reflection [31](#bib.bib34)
-
30.40
3.61
7.40
57.80
34.20

CoT [35](#bib.bib33)
-
83.40
16.87
33.60
67.40
62.60

Multi-Agent Debate
Llama-3.1-8B-Instruct

+ Majority-Voting [12](#bib.bib10)
✘
79.00
25.20
27.80
66.40
61.80

+ Consensus [14](#bib.bib4)
✘
81.80
22.89
27.20
69.80
64.00

+ LLM-as-Judge [28](#bib.bib5)
✔
80.00
25.30
33.60
63.00
62.00

+ Meta-Moderator∗ (Ours)
✔
79.80
19.28
33.80
68.80
61.60

+ Meta-Moderator (Ours)
✔
83.80
27.71
35.80
72.00
67.20

Single-agent
Qwen-2.5-7B-Instruct

Naive
-
20.60
15.66
4.00
65.20
69.60

Reflection [31](#bib.bib34)
-
89.20
20.48
18.80
69.80
68.60

CoT [35](#bib.bib33)
-
90.20
21.69
15.40
70.00
61.20

Multi-Agent Debate
Qwen-2.5-7B-Instruct

+ Majority-Voting [12](#bib.bib10)
✘
90.80
26.51
14.40
67.20
68.80

+ Consensus [14](#bib.bib4)
✘
90.60
26.51
14.40
67.20
68.80

+ LLM-as-Judge [28](#bib.bib5)
✔
90.80
43.37
19.00
67.40
69.80

+ Meta-Moderator∗ (Ours)
✔
90.80
39.76
13.80
67.60
70.60

+ Meta-Moderator (Ours)
✔
91.20
42.96
29.40
70.40
69.80

Table 1: Overall results of Meta-Moderator and baselines on five benchmarks under two backbone settings.Meta-Moderator∗ denotes the *untrained* (prompted) moderator.
Blue and
light blue denote the best and second-best performances, respectively. All methods are evaluated under the same debate protocol and decoding configuration.

4 Experiments
-------------

### 4.1 Experimental Settings

#### Baselines.

We compare Meta-Moderator with single-agent prompting and multi-agent debate baselines under a unified setup.
For single-agent methods, we include Naive, CoT [35](#bib.bib33), and Reflection [31](#bib.bib34).
For MAD, we use a standard protocol where debaters iteratively revise responses conditioned on peers’ previous-round outputs [14](#bib.bib4), and vary only the decision layer: Majority Voting [12](#bib.bib10), Consensus [14](#bib.bib4), or LLM-as-a-Judge [28](#bib.bib5).

#### Datasets and Metrics.

We evaluate on five benchmarks covering mathematical reasoning, logical reasoning, and general knowledge: GSM8K [11](#bib.bib28), AMC, MATH500 [20](#bib.bib29), StrategyQA [17](#bib.bib27), and MMLU [19](#bib.bib30).
For large test sets, we randomly sample 500 instances; for smaller benchmarks, we use the full test set (e.g., AMC has 83 instances). We report accuracy.
To train Meta-Moderator, we sample 500 instances each from the training splits of GSM8K and MMLU to construct per-round moderation decisions.

#### Implementation Details.

We instantiate both debaters and the moderator with instruction-tuned LLMs, using Llama-3.1-8B-Instruct and Qwen-2.5-7B-Instruct as backbones [15](#bib.bib1); [3](#bib.bib2).
Unless otherwise specified, we use N=2N{=}2 debaters and a maximum debate budget of Tmax=5T\_{\max}{=}5 rounds.
All methods use the same debater protocol and decoding configuration; only the decision layer differs.
Additional backbone settings are reported in Appendix [H](#A8 "Appendix H Additional Results with Different Backbone Settings ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").

### 4.2 Main Results

Method
GSM8K
AMC
MATH500
StrategyQA
MMLU

Multi-Agent Debate
Llama-3.1-8B-Instruct & Llama-3.2-3B-Instruct

+ LLM-as-Judge [28](#bib.bib5)
79.80
26.51
29.60
64.80
62.80

+ Meta-Moderator∗ (Ours)
79.40
26.51
27.80
60.60
61.40

+ Meta-Moderator (Ours)
83.60
22.89
28.00
71.20
65.60

Table 2: Results with decoupled debater and moderator backbones: debaters use Llama-3.1-8B-Instruct while the moderator uses Llama-3.2-3B-Instruct.

Method
GSM8K
AMC
MATH500
StrategyQA
MMLU

Multi-Agent Debate
Llama-3.1-8B-Instruct

+ Majority-Voting [12](#bib.bib10)
77.40
18.07
23.60
68.20
62.80

+ Consensus [14](#bib.bib4)
79.00
20.48
23.80
72.00
63.40

+ LLM-as-Judge [28](#bib.bib5)
78.20
24.10
31.60
69.60
63.80

+ Meta-Moderator∗ (Ours)
78.40
24.10
29.40
67.80
63.60

+ Meta-Moderator (Ours)
83.80
22.89
35.60
72.60
66.00

Table 3: Results with more debaters (N=3N{=}3) under the same debate budget.

Method
GSM8K
AMC
MATH500
StrategyQA
MMLU

Multi-Agent Debate
Llama-3.1-8B-Instruct

+ Meta-Moderator∗ (Ours)
79.80
19.28
33.80
68.80
61.60

+ Meta-Moderator (Ours)
83.80
27.71
35.80
72.00
67.20

+ Adjudication Only
81.80
24.10
28.00
62.00
63.60

+ Adaptive Stopping Only (Majority-Voting)
79.40
24.10
29.40
66.20
62.40

+ Adaptive Stopping Only (LLM-as-Judge)
80.40
27.71
33.60
66.80
62.20

Table 4: Ablation separating adaptive stopping and learned adjudication under the same debate protocol.

We evaluate Meta-Moderator against single-agent prompting and multi-agent debate baselines across five benchmarks.
As shown in Table [1](#S3.T1 "Table 1 ‣ 3.5 Inference-Time Moderation Protocol ‣ 3 Meta-Moderator ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"), Meta-Moderator generally improves over common MAD decision layers and achieves the strongest overall performance across the evaluated settings, supporting the value of *learnable* debate regulation.
By contrast, heuristic strategies (e.g., majority voting and consensus-based stopping) are often brittle and can underperform strong single-agent CoT prompting, indicating that additional interaction alone does not reliably yield accuracy gains.

Meta-Moderator is particularly beneficial where heuristic aggregation is brittle, including StrategyQA, MATH500, and MMLU, while prompted LLM-as-a-judge remains competitive on AMC.
Relative to voting-based aggregation and prompted LLM-as-a-judge, Meta-Moderator more reliably converts useful debate evidence into final-answer accuracy, suggesting that learning *when* to stop and *how* to adjudicate helps turn debate into gains.
The learned moderator is also robust across backbone families and model strengths: while heuristic MAD variants can degrade through error propagation and conformity, Meta-Moderator remains competitive with strong single-agent baselines, implying that meta-level regulation can mitigate imperfect object-level reasoning.

Finally, the untrained variant Meta-Moderator∗ is consistently weaker than the trained moderator and can underperform heuristic alternatives on multiple datasets.
This gap suggests that effective moderation is not merely a byproduct of role prompting; rather, it requires learning a stable policy via outcome-driven optimization.

### 4.3 Generalization

We evaluate the generalization of Meta-Moderator along three dimensions.

#### Cross-task generalization.

Trained only on GSM8K and MMLU, Meta-Moderator improves accuracy on unseen benchmarks (AMC, MATH500, and StrategyQA; Table [1](#S3.T1 "Table 1 ‣ 3.5 Inference-Time Moderation Protocol ‣ 3 Meta-Moderator ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition")), suggesting that it learns transferable signals of debate utility and decision readiness rather than dataset-specific heuristics.

#### Cross-backbone generalization.

To decouple debater and moderator backbones, we pair Llama-3.1-8B-Instruct debaters with a smaller Llama-3.2-3B-Instruct moderator (Table [2](#S4.T2 "Table 2 ‣ 4.2 Main Results ‣ 4 Experiments ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition")). Meta-Moderator remains effective and outperforms prompted LLM-as-a-Judge on several benchmarks, suggesting that gains come from the learned policy rather than moderator scale.

|  |  |  |  |  |  |
| --- | --- | --- | --- | --- | --- |
|  | GSM8K | AMC | MATH | StratQA | MMLU |
| Meta-Moderator∗ | | | | | |
| y∗∈ℋt(↑)y^{\*}\in\mathcal{H}\_{t}(\uparrow) | 432 | 21 | 180 | 386 | 385 |
| y^≠y∗…(↓)\hat{y}\neq y^{\*}\dots(\downarrow) | 33 | 8 | 25 | 42 | 77 |
| Meta-Moderator | | | | | |
| y∗∈ℋt(↑)y^{\*}\in\mathcal{H}\_{t}(\uparrow) | 431 | 24 | 187 | 369 | 351 |
| y^≠y∗…(↓)\hat{y}\neq y^{\*}\dots(\downarrow) | 12 | 1 | 8 | 9 | 15 |

Table 5: Analysis of debate coverage and adjudication.

Figure 3: Average debate rounds across benchmarks, comparing the untrained Meta-Moderator∗ and the trained Meta-Moderator under the same maximum debate budget.

#### Robustness to the number of debaters.

Increasing the number of debaters from N=2N{=}2 to N=3N{=}3 while keeping the backbone and debate budget fixed (Table [3](#S4.T3 "Table 3 ‣ 4.2 Main Results ‣ 4 Experiments ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition")), Meta-Moderator remains competitive on most benchmarks, showing robustness beyond a specific debate size.

Overall, these results support moderation as a policy-like capability that transfers across tasks, heterogeneous system instantiations, and debate group sizes.

### 4.4 Ablation: Decoupling Stopping and Adjudication

To disentangle adaptive stopping from learned adjudication, we evaluate two decoupled variants under the same debaters, protocol, budget TmaxT\_{\max}, and decoding: (i) *Adjudication-only* fixes the debate length to 3 and uses Meta-Moderator only for the final answer; (ii) *Stopping-only* uses Meta-Moderator for CONTINUE/STOP but applies a fixed heuristic aggregator upon stopping. Table [4](#S4.T4 "Table 4 ‣ 4.2 Main Results ‣ 4 Experiments ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition") shows that neither component alone consistently recovers the full model’s gains, while combining adaptive stopping with learned adjudication performs best across all five benchmarks.

### 4.5 Analysis of Debate Coverage and Adjudication

To understand why Meta-Moderator helps, we decompose outcomes into *coverage*: whether a correct hypothesis ever appears; *adjudication*: whether it is selected once available.
For each instance, let ℋt\mathcal{H}\_{t} be the set of debaters’ answers observed up to the moderator’s stopping time tt, and let y∗y^{\*} denote the gold answer.
We count *oracle availability* when the gold answer appears in the debate, y∗∈ℋty^{\*}\in\mathcal{H}\_{t}, and *mis-aggregation* when the final prediction is still incorrect despite oracle availability, y^≠y∗∧y∗∈ℋt\hat{y}\neq y^{\*}\wedge y^{\*}\in\mathcal{H}\_{t}.

As shown in Table [5](#S4.T5 "Table 5 ‣ Cross-backbone generalization. ‣ 4.3 Generalization ‣ 4 Experiments ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"), training does not uniformly increase oracle availability: coverage improves on AMC and MATH500, remains nearly unchanged on GSM8K, and decreases on StrategyQA and MMLU. In contrast, the trained Meta-Moderator consistently reduces mis-aggregation across all five benchmarks (from 3333 to 1212 on GSM8K, 88 to 11 on AMC, 2525 to 88 on MATH500, 4242 to 99 on StrategyQA, and 7777 to 1515 on MMLU). Since ℋt\mathcal{H}\_{t} is defined at the method-specific stopping time, lower coverage may partly reflect earlier termination rather than poorer hypothesis generation. These results suggest that the accuracy gains primarily arise from more reliable finalization when useful debate evidence is available, rather than from uniformly increasing debate coverage.

### 4.6 Analysis of Debate Rounds

We analyze stopping behavior by reporting the average number of debate rounds used by Meta-Moderator and the untrained Meta-Moderator∗ in Figure [3](#S4.F3 "Figure 3 ‣ Cross-backbone generalization. ‣ 4.3 Generalization ‣ 4 Experiments ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition") (maximum budget Tmax=5T\_{\max}{=}5).
Meta-Moderator∗ tends to over-deliberate, often consuming nearly the full budget, especially with the smaller backbone.
After training, Meta-Moderator uses substantially fewer rounds across benchmarks while remaining adaptive: it reduces redundant debate on easier instances but allocates more rounds when helpful on harder benchmarks (Figure [3](#S4.F3 "Figure 3 ‣ Cross-backbone generalization. ‣ 4.3 Generalization ‣ 4 Experiments ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition")).

Overall, Meta-Moderator learns adaptive debate budgeting rather than a fixed stopping heuristic.

5 Conclusion
------------

We identify moderation as a central bottleneck in multi-agent debate and argue that effective debate requires a meta-cognitive loop of monitoring, control, and adjudication.
We therefore propose Meta-Moderator, a learnable framework that regulates deliberation by deciding at each round whether to continue debating or to stop and commit to a final answer. The moderation policy is trained independently of debaters via outcome-driven reinforcement learning.
Across five reasoning benchmarks and two backbone settings, Meta-Moderator consistently improves accuracy over common debate decision layers and generalizes across tasks, heterogeneous moderator/debater backbones, and debate group sizes.
Analyses further show that it budgets debate adaptively, increases the likelihood that a correct hypothesis emerges, and reduces mis-aggregation once it does, enabling more reliable and efficient deliberation.

Limitations
-----------

A key limitation of our approach is the additional training and inference cost of learning and running a dedicated moderator in conjunction with multi-agent debate.
Although Meta-Moderator often reduces debate rounds at test time, it still requires extra model calls for monitoring and adjudication, and outcome-driven RL training further increases compute relative to purely prompted decision layers.

Moreover, our moderator has a restricted control interface due to our data construction: we only consider the minimal continue/stop action space.
While this design isolates the effect of learnable stopping and adjudication, it does not capture richer interventions that may further improve debate quality.

Future work could reduce overhead by distilling the moderator to a smaller model, amortizing monitoring signals, or pruning agents adaptively.
It would also be valuable to expand the moderation action space and develop objectives and evaluation suites beyond final-answer accuracy, enabling moderators that learn not only *when* to stop, but also *how* to steer deliberation.

Acknowledgement
---------------

This work was partially supported by NSFC/RGC Joint Research Scheme (N\_PolyU5179/25), Hong Kong RGC (PolyU25600624), Innovation Technology Fund (ITS/052/23MX, PRP/009/22FX), industrial sponsors and RMGS (P0045948, P0048183, P0048191, P0046453, P0060272). This work was also supported by the National Natural Science Foundation of China (Grant No.: 62372314). The experimental part of this work was supported by The Centre for Large AI Models (CLAIM) of The Hong Kong Polytechnic University.

References
----------

* Ackerman and Thompson (2017)
  R. Ackerman and V. A. Thompson
  Meta-reasoning: monitoring and control of thinking and reasoning.
  Trends in cognitive sciences 21 (8), pp. 607–617.
  External Links: [Link](https://www.sciencedirect.com/science/article/abs/pii/S1364661317301055)
  Cited by: [§1](#S1.p4.1 "1 Introduction ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Alazraki and Rei (2025)
  L. Alazraki and M. Rei
  Meta-reasoning improves tool use in large language models.
  In Findings of the Association for Computational Linguistics: NAACL 2025, L. Chiruzzo, A. Ritter, and L. Wang (Eds.),
  Albuquerque, New Mexico, pp. 7885–7897.
  External Links: [Link](https://aclanthology.org/2025.findings-naacl.440/),
  [Document](https://dx.doi.org/10.18653/v1/2025.findings-naacl.440),
  ISBN 979-8-89176-195-7
  Cited by: [§2.2](#S2.SS2.p1.1 "2.2 Metacognition for LLMs ‣ 2 Related Work ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Bai et al. (2023)
  J. Bai, S. Bai, Y. Chu, Z. Cui, K. Dang, X. Deng, Y. Fan, W. Ge, Y. Han, F. Huang, et al.
  Qwen technical report.
  arXiv preprint arXiv:2309.16609.
  External Links: [Link](https://arxiv.org/abs/2309.16609)
  Cited by: [Appendix H](#A8.p1.1 "Appendix H Additional Results with Different Backbone Settings ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [§4.1](#S4.SS1.SSS0.Px3.p1.1 "Implementation Details. ‣ 4.1 Experimental Settings ‣ 4 Experiments ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Ball and Richardson (2025)
  L. J. Ball and B. H. Richardson
  Metareasoning: theoretical and methodological developments.
  Vol. 13, MDPI.
  External Links: [Link](https://www.mdpi.com/2079-3200/13/1/5)
  Cited by: [§1](#S1.p4.1 "1 Introduction ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Becker (2024)
  J. Becker
  Multi-agent large language models for conversational task-solving.
  arXiv preprint arXiv:2410.22932.
  External Links: [Link](https://arxiv.org/abs/2410.22932)
  Cited by: [§1](#S1.p2.1 "1 Introduction ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Chan et al. (2024)
  C. Chan, W. Chen, Y. Su, J. Yu, W. Xue, S. Zhang, J. Fu, and Z. Liu
  ChatEval: towards better LLM-based evaluators through multi-agent debate.
  In The Twelfth International Conference on Learning Representations,
  External Links: [Link](https://openreview.net/forum?id=FQepisCUWu)
  Cited by: [§1](#S1.p1.1 "1 Introduction ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Chang and Chang (2025)
  E. Y. Chang and E. Y. Chang
  Multi-agent collaborative intelligence: dual-dial control for reliable llm reasoning.
  arXiv preprint arXiv:2510.04488.
  External Links: [Link](https://arxiv.org/abs/2510.04488)
  Cited by: [§1](#S1.p3.1 "1 Introduction ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [§2.1](#S2.SS1.p3.1 "2.1 Multi-Agent Debate ‣ 2 Related Work ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Chen et al. (2025)
  M. Chen, T. Li, H. Sun, Y. Zhou, C. Zhu, H. Wang, J. Z. Pan, W. Zhang, H. Chen, F. Yang, Z. Zhou, and W. Chen
  ReSearch: learning to reason with search for llms via reinforcement learning.
  External Links: 2503.19470,
  [Link](https://arxiv.org/abs/2503.19470)
  Cited by: [§2.3](#S2.SS3.p1.1 "2.3 Reinforcement Learning for LLMs ‣ 2 Related Work ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Chen et al. (2026)
  X. Chen, W. Hu, H. Li, Y. W. J. Zhou, Z. Chen, M. Cao, Y. Zeng, K. Zhang, Y. Yuan, J. Han, H. Xu, and X. Liang
  SyncLoop: a multimodal dual-loop framework for self-improving mathematical reasoning.
  External Links: 2507.16518,
  [Link](https://arxiv.org/abs/2507.16518)
  Cited by: [§2.3](#S2.SS3.p1.1 "2.3 Reinforcement Learning for LLMs ‣ 2 Related Work ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Choi et al. (2025)
  H. K. Choi, J. Zhu, and S. Li
  Debate or vote: which yields better decisions in multi-agent large language models?.
  In The Thirty-ninth Annual Conference on Neural Information Processing Systems,
  External Links: [Link](https://openreview.net/forum?id=iUjGNJzrF1)
  Cited by: [§1](#S1.p2.1 "1 Introduction ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [§1](#S1.p3.1 "1 Introduction ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [§2.1](#S2.SS1.p2.1 "2.1 Multi-Agent Debate ‣ 2 Related Work ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Cobbe et al. (2021)
  K. Cobbe, V. Kosaraju, M. Bavarian, M. Chen, H. Jun, L. Kaiser, M. Plappert, J. Tworek, J. Hilton, R. Nakano, et al.
  Training verifiers to solve math word problems.
  arXiv preprint arXiv:2110.14168.
  External Links: [Link](https://arxiv.org/abs/2110.14168)
  Cited by: [§4.1](#S4.SS1.SSS0.Px2.p1.1 "Datasets and Metrics. ‣ 4.1 Experimental Settings ‣ 4 Experiments ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Cui et al. (2025)
  Y. Cui, H. Fu, H. Zhang, L. Wang, and C. Zuo
  Free-mad: consensus-free multi-agent debate.
  arXiv preprint arXiv:2509.11035.
  External Links: [Link](https://arxiv.org/abs/2509.11035)
  Cited by: [§1](#S1.p2.1 "1 Introduction ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [§1](#S1.p3.1 "1 Introduction ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [§2.1](#S2.SS1.p2.1 "2.1 Multi-Agent Debate ‣ 2 Related Work ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [Table 1](#S3.T1.2.1.1.1.1.1.1.17.1 "In 3.5 Inference-Time Moderation Protocol ‣ 3 Meta-Moderator ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [Table 1](#S3.T1.2.1.1.1.1.1.1.7.1 "In 3.5 Inference-Time Moderation Protocol ‣ 3 Meta-Moderator ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [§4.1](#S4.SS1.SSS0.Px1.p1.1 "Baselines. ‣ 4.1 Experimental Settings ‣ 4 Experiments ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [Table 3](#S4.T3.2.1.1.1.1.1.1.3.1 "In 4.2 Main Results ‣ 4 Experiments ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* De Sabbata et al. (2024)
  C. N. De Sabbata, T. R. Sumers, B. AlKhamissi, A. Bosselut, and T. L. Griffiths
  Rational metareasoning for large language models.
  arXiv preprint arXiv:2410.05563.
  External Links: [Link](https://arxiv.org/abs/2410.05563)
  Cited by: [§1](#S1.p4.1 "1 Introduction ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [§2.2](#S2.SS2.p1.1 "2.2 Metacognition for LLMs ‣ 2 Related Work ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Du et al. (2024)
  Y. Du, S. Li, A. Torralba, J. B. Tenenbaum, and I. Mordatch
  Improving factuality and reasoning in language models through multiagent debate.
  In Proceedings of the 41st International Conference on Machine Learning,
  ICML’24.
  External Links: [Link](https://dl.acm.org/doi/10.5555/3692070.3692537)
  Cited by: [§1](#S1.p1.1 "1 Introduction ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [§2.1](#S2.SS1.p1.1 "2.1 Multi-Agent Debate ‣ 2 Related Work ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [Table 1](#S3.T1.2.1.1.1.1.1.1.18.1 "In 3.5 Inference-Time Moderation Protocol ‣ 3 Meta-Moderator ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [Table 1](#S3.T1.2.1.1.1.1.1.1.8.1 "In 3.5 Inference-Time Moderation Protocol ‣ 3 Meta-Moderator ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [§4.1](#S4.SS1.SSS0.Px1.p1.1 "Baselines. ‣ 4.1 Experimental Settings ‣ 4 Experiments ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [Table 3](#S4.T3.2.1.1.1.1.1.1.4.1 "In 4.2 Main Results ‣ 4 Experiments ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Dubey et al. (2024)
  A. Dubey, A. Jauhri, A. Pandey, A. Kadian, A. Al-Dahle, A. Letman, A. Mathur, A. Schelten, A. Yang, A. Fan, et al.
  The llama 3 herd of models.
  arXiv preprint arXiv:2407.21783.
  External Links: [Link](https://arxiv.org/abs/2407.21783)
  Cited by: [Appendix H](#A8.p1.1 "Appendix H Additional Results with Different Backbone Settings ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [§4.1](#S4.SS1.SSS0.Px3.p1.1 "Implementation Details. ‣ 4.1 Experimental Settings ‣ 4 Experiments ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Gao et al. (2024)
  P. Gao, A. Xie, S. Mao, W. Wu, Y. Xia, H. Mi, and F. Wei
  Meta reasoning for large language models.
  arXiv preprint arXiv:2406.11698.
  External Links: [Link](https://arxiv.org/abs/2406.11698)
  Cited by: [§1](#S1.p4.1 "1 Introduction ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [§2.2](#S2.SS2.p1.1 "2.2 Metacognition for LLMs ‣ 2 Related Work ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Geva et al. (2021)
  M. Geva, D. Khashabi, E. Segal, T. Khot, D. Roth, and J. Berant
  Did aristotle use a laptop? a question answering benchmark with implicit reasoning strategies.
  Transactions of the Association for Computational Linguistics 9, pp. 346–361.
  External Links: [Link](https://aclanthology.org/2021.tacl-1.21/),
  [Document](https://dx.doi.org/10.1162/tacl%5Fa%5F00370)
  Cited by: [§4.1](#S4.SS1.SSS0.Px2.p1.1 "Datasets and Metrics. ‣ 4.1 Experimental Settings ‣ 4 Experiments ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Guo et al. (2025)
  D. Guo, D. Yang, H. Zhang, J. Song, R. Zhang, R. Xu, Q. Zhu, S. Ma, P. Wang, X. Bi, et al.
  Deepseek-r1: incentivizing reasoning capability in llms via reinforcement learning.
  arXiv preprint arXiv:2501.12948.
  External Links: [Link](https://arxiv.org/abs/2501.12948)
  Cited by: [§2.3](#S2.SS3.p1.1 "2.3 Reinforcement Learning for LLMs ‣ 2 Related Work ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Hendrycks et al. (2020)
  D. Hendrycks, C. Burns, S. Basart, A. Zou, M. Mazeika, D. Song, and J. Steinhardt
  Measuring massive multitask language understanding.
  arXiv preprint arXiv:2009.03300.
  External Links: [Link](https://arxiv.org/abs/2009.03300)
  Cited by: [§4.1](#S4.SS1.SSS0.Px2.p1.1 "Datasets and Metrics. ‣ 4.1 Experimental Settings ‣ 4 Experiments ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Hendrycks et al. (2021)
  D. Hendrycks, C. Burns, S. Kadavath, A. Arora, S. Basart, E. Tang, D. Song, and J. Steinhardt
  Measuring mathematical problem solving with the math dataset.
  arXiv preprint arXiv:2103.03874.
  External Links: [Link](https://arxiv.org/abs/2103.03874)
  Cited by: [§4.1](#S4.SS1.SSS0.Px2.p1.1 "Datasets and Metrics. ‣ 4.1 Experimental Settings ‣ 4 Experiments ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Hong et al. (2025)
  M. Hong, W. Ng, C. J. Zhang, and D. Jiang
  QualBench: benchmarking chinese llms with localized professional qualifications for vertical domain evaluation.
  External Links: 2505.05225,
  [Link](https://arxiv.org/abs/2505.05225)
  Cited by: [§1](#S1.p2.1 "1 Introduction ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Hong et al. (2026)
  M. Hong, X. Zeng, Z. Lei, S. Wang, C. J. Zhang, D. Jiang, T. Fu, J. Huang, M. Liu, Q. Chang, H. Zou, Q. Zhou, S. He, Simonjmdeng, H. Huang, Z. Li, L. M. Li, F. Zhang, M. Zhou, W. Ma, Y. Hua, Q. Zhu, S. Jiang, C. Ma, Y. Zhang, J. Song, M. Peng, D. Liang, and D. Chen
  UXBench: benchmarking user experience in ai assistants.
  External Links: 2606.09570,
  [Link](https://arxiv.org/abs/2606.09570)
  Cited by: [§1](#S1.p3.1 "1 Introduction ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Hu et al. (2025a)
  T. Hu, Z. Tan, S. Wang, H. Qu, and T. Chen
  Multi-agent debate for LLM judges with adaptive stability detection.
  In The Thirty-ninth Annual Conference on Neural Information Processing Systems,
  External Links: [Link](https://openreview.net/forum?id=Vusd1Hw2D9)
  Cited by: [§1](#S1.p3.1 "1 Introduction ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [§2.1](#S2.SS1.p3.1 "2.1 Multi-Agent Debate ‣ 2 Related Work ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Hu et al. (2025b)
  W. Hu, W. Zhang, Y. Jiang, C. J. Zhang, X. Wei, and L. Qing
  Removal of hallucination on hallucination: debate-augmented RAG.
  In Proceedings of the 63rd Annual Meeting of the Association for Computational Linguistics (Volume 1: Long Papers),
  Vienna, Austria, pp. 15839–15853.
  External Links: [Link](https://aclanthology.org/2025.acl-long.770/),
  ISBN 979-8-89176-251-0
  Cited by: [§1](#S1.p1.1 "1 Introduction ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [§2.1](#S2.SS1.p1.1 "2.1 Multi-Agent Debate ‣ 2 Related Work ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Ji-An et al. (2025)
  L. Ji-An, H. Xiong, R. Wilson, M. G. Mattar, and M. K. Benna
  Language models are capable of metacognitive monitoring and control of their internal activations.
  In The Thirty-ninth Annual Conference on Neural Information Processing Systems,
  External Links: [Link](https://openreview.net/forum?id=qTXlFwlggv)
  Cited by: [§2.2](#S2.SS2.p1.1 "2.2 Metacognition for LLMs ‣ 2 Related Work ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Jin et al. (2025)
  B. Jin, H. Zeng, Z. Yue, J. Yoon, S. Arik, D. Wang, H. Zamani, and J. Han
  Search-r1: training llms to reason and leverage search engines with reinforcement learning.
  arXiv preprint arXiv:2503.09516.
  External Links: [Link](https://arxiv.org/abs/2503.09516)
  Cited by: [§2.3](#S2.SS3.p1.1 "2.3 Reinforcement Learning for LLMs ‣ 2 Related Work ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Li et al. (2025)
  W. Li, D. Li, K. Dong, C. Zhang, H. Zhang, W. Liu, Y. Wang, R. Tang, and Y. Liu
  Adaptive tool use in large language models with meta-cognition trigger.
  In Proceedings of the 63rd Annual Meeting of the Association for Computational Linguistics (Volume 1: Long Papers), W. Che, J. Nabende, E. Shutova, and M. T. Pilehvar (Eds.),
  Vienna, Austria, pp. 13346–13370.
  External Links: [Link](https://aclanthology.org/2025.acl-long.655/),
  [Document](https://dx.doi.org/10.18653/v1/2025.acl-long.655),
  ISBN 979-8-89176-251-0
  Cited by: [§2.2](#S2.SS2.p1.1 "2.2 Metacognition for LLMs ‣ 2 Related Work ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Liang et al. (2024)
  T. Liang, Z. He, W. Jiao, X. Wang, Y. Wang, R. Wang, Y. Yang, S. Shi, and Z. Tu
  Encouraging divergent thinking in large language models through multi-agent debate.
  In Proceedings of the 2024 Conference on Empirical Methods in Natural Language Processing, Y. Al-Onaizan, M. Bansal, and Y. Chen (Eds.),
  Miami, Florida, USA, pp. 17889–17904.
  External Links: [Link](https://aclanthology.org/2024.emnlp-main.992/),
  [Document](https://dx.doi.org/10.18653/v1/2024.emnlp-main.992)
  Cited by: [§1](#S1.p1.1 "1 Introduction ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [§1](#S1.p3.1 "1 Introduction ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [§2.1](#S2.SS1.p1.1 "2.1 Multi-Agent Debate ‣ 2 Related Work ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [Table 1](#S3.T1.2.1.1.1.1.1.1.19.1 "In 3.5 Inference-Time Moderation Protocol ‣ 3 Meta-Moderator ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [Table 1](#S3.T1.2.1.1.1.1.1.1.9.1 "In 3.5 Inference-Time Moderation Protocol ‣ 3 Meta-Moderator ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [§4.1](#S4.SS1.SSS0.Px1.p1.1 "Baselines. ‣ 4.1 Experimental Settings ‣ 4 Experiments ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [Table 2](#S4.T2.2.1.1.1.1.1.1.3.1 "In 4.2 Main Results ‣ 4 Experiments ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [Table 3](#S4.T3.2.1.1.1.1.1.1.5.1 "In 4.2 Main Results ‣ 4 Experiments ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Qian et al. (2025)
  C. Qian, E. C. Acikgoz, Q. He, H. Wang, X. Chen, D. Hakkani-Tür, G. Tur, and H. Ji
  Toolrl: reward is all tool learning needs.
  arXiv preprint arXiv:2504.13958.
  External Links: [Link](https://arxiv.org/abs/2504.13958)
  Cited by: [§2.3](#S2.SS3.p1.1 "2.3 Reinforcement Learning for LLMs ‣ 2 Related Work ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Shao et al. (2024)
  Z. Shao, P. Wang, Q. Zhu, R. Xu, J. Song, X. Bi, H. Zhang, M. Zhang, Y. Li, et al.
  Deepseekmath: pushing the limits of mathematical reasoning in open language models.
  arXiv preprint arXiv:2402.03300.
  External Links: [Link](https://arxiv.org/abs/2402.03300)
  Cited by: [§2.3](#S2.SS3.p1.1 "2.3 Reinforcement Learning for LLMs ‣ 2 Related Work ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [§3.4](#S3.SS4.SSS0.Px2.p1.2 "GRPO optimization. ‣ 3.4 Reinforcing Meta-Cognition in Debate ‣ 3 Meta-Moderator ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Shinn et al. (2023)
  N. Shinn, F. Cassano, A. Gopinath, K. Narasimhan, and S. Yao
  Reflexion: language agents with verbal reinforcement learning.
  Advances in Neural Information Processing Systems 36, pp. 8634–8652.
  External Links: [Link](https://openreview.net/forum?id=vAElhFcKW6)
  Cited by: [Table 1](#S3.T1.2.1.1.1.1.1.1.14.1 "In 3.5 Inference-Time Moderation Protocol ‣ 3 Meta-Moderator ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [Table 1](#S3.T1.2.1.1.1.1.1.1.4.1 "In 3.5 Inference-Time Moderation Protocol ‣ 3 Meta-Moderator ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [§4.1](#S4.SS1.SSS0.Px1.p1.1 "Baselines. ‣ 4.1 Experimental Settings ‣ 4 Experiments ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Wan et al. (2025)
  Z. Wan, Y. Song, S. Li, C. J. Zhang, and R. C. Wong
  DataVisT5: a pre-trained language model for jointly understanding text and data visualization.
  In 2025 IEEE 41st International Conference on Data Engineering (ICDE),
  Vol. , pp. 1704–1717.
  External Links: [Document](https://dx.doi.org/10.1109/ICDE65448.2025.00131),
  [Link](https://ieeexplore.ieee.org/abstract/document/11113108)
  Cited by: [§2.3](#S2.SS3.p1.1 "2.3 Reinforcement Learning for LLMs ‣ 2 Related Work ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Wang et al. (2025)
  G. Wang, W. Wu, G. Ye, Z. Cheng, X. Chen, and H. Zheng
  Decoupling metacognition from cognition: a framework for quantifying metacognitive ability in llms.
  In Proceedings of the Thirty-Ninth AAAI Conference on Artificial Intelligence and Thirty-Seventh Conference on Innovative Applications of Artificial Intelligence and Fifteenth Symposium on Educational Advances in Artificial Intelligence,
  AAAI’25/IAAI’25/EAAI’25.
  External Links: ISBN 978-1-57735-897-8,
  [Link](https://doi.org/10.1609/aaai.v39i24.34723),
  [Document](https://dx.doi.org/10.1609/aaai.v39i24.34723)
  Cited by: [§2.2](#S2.SS2.p1.1 "2.2 Metacognition for LLMs ‣ 2 Related Work ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Wang and Zhao (2024)
  Y. Wang and Y. Zhao
  Metacognitive prompting improves understanding in large language models.
  In Proceedings of the 2024 Conference of the North American Chapter of the Association for Computational Linguistics: Human Language Technologies (Volume 1: Long Papers), K. Duh, H. Gomez, and S. Bethard (Eds.),
  Mexico City, Mexico, pp. 1914–1926.
  External Links: [Link](https://aclanthology.org/2024.naacl-long.106/),
  [Document](https://dx.doi.org/10.18653/v1/2024.naacl-long.106)
  Cited by: [§2.2](#S2.SS2.p1.1 "2.2 Metacognition for LLMs ‣ 2 Related Work ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Wei et al. (2022)
  J. Wei, X. Wang, D. Schuurmans, M. Bosma, F. Xia, E. Chi, Q. V. Le, D. Zhou, et al.
  Chain-of-thought prompting elicits reasoning in large language models.
  Advances in neural information processing systems 35, pp. 24824–24837.
  External Links: [Link](https://dl.acm.org/doi/10.5555/3600270.3602070)
  Cited by: [Table 1](#S3.T1.2.1.1.1.1.1.1.15.1 "In 3.5 Inference-Time Moderation Protocol ‣ 3 Meta-Moderator ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [Table 1](#S3.T1.2.1.1.1.1.1.1.5.1 "In 3.5 Inference-Time Moderation Protocol ‣ 3 Meta-Moderator ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [§4.1](#S4.SS1.SSS0.Px1.p1.1 "Baselines. ‣ 4.1 Experimental Settings ‣ 4 Experiments ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Wei and Yang (2013)
  X. Wei and Z. Yang
  Coaching the exploration and exploitation in active learning for interactive video retrieval.
  IEEE Transactions on Image Processing 22 (3), pp. 955–968.
  External Links: [Document](https://dx.doi.org/10.1109/TIP.2012.2222902)
  Cited by: [§1](#S1.p4.1 "1 Introduction ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Wu et al. (2025a)
  J. Wu, X. Zhong, J. Sun, B. Li, B. Jin, J. Han, and Q. Zeng
  Structure-r1: dynamically leveraging structural knowledge in llm reasoning through reinforcement learning.
  arXiv preprint arXiv:2510.15191.
  External Links: [Link](https://arxiv.org/abs/2510.15191)
  Cited by: [§2.3](#S2.SS3.p1.1 "2.3 Reinforcement Learning for LLMs ‣ 2 Related Work ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Wu et al. (2025b)
  Q. Wu, Z. Gao, L. Gou, and Q. Dou
  DDxTutor: clinical reasoning tutoring system with differential diagnosis-based structured reasoning.
  In Proceedings of the 63rd Annual Meeting of the Association for Computational Linguistics (Volume 1: Long Papers), W. Che, J. Nabende, E. Shutova, and M. T. Pilehvar (Eds.),
  Vienna, Austria, pp. 30934–30957.
  External Links: [Link](https://aclanthology.org/2025.acl-long.1495/),
  [Document](https://dx.doi.org/10.18653/v1/2025.acl-long.1495),
  ISBN 979-8-89176-251-0
  Cited by: [§2.3](#S2.SS3.p1.1 "2.3 Reinforcement Learning for LLMs ‣ 2 Related Work ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Zhang and Xiong (2025)
  S. Zhang and D. Xiong
  Debate4MATH: multi-agent debate for fine-grained reasoning in math.
  In Findings of the Association for Computational Linguistics: ACL 2025, W. Che, J. Nabende, E. Shutova, and M. T. Pilehvar (Eds.),
  Vienna, Austria, pp. 16810–16824.
  External Links: [Link](https://aclanthology.org/2025.findings-acl.862/),
  [Document](https://dx.doi.org/10.18653/v1/2025.findings-acl.862),
  ISBN 979-8-89176-256-5
  Cited by: [§1](#S1.p1.1 "1 Introduction ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
* Zheng et al. (2024)
  C. Zheng, D. Liang, W. Zhang, X. Wei, T. Chua, and Q. Li
  A picture is worth a graph: a blueprint debate paradigm for multimodal reasoning.
  In Proceedings of the 32nd ACM International Conference on Multimedia,
  pp. 419–428.
  External Links: [Link](https://dl.acm.org/doi/10.1145/3664647.3681102)
  Cited by: [§1](#S1.p2.1 "1 Introduction ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"),
  [§2.1](#S2.SS1.p1.1 "2.1 Multi-Agent Debate ‣ 2 Related Work ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").

Appendix A More Implementation Details
--------------------------------------

For large benchmarks, we evaluate all methods on the same fixed subset of 500 instances sampled once with a shared random seed, ensuring identical evaluation sets across methods. We use deterministic decoding (temperature=0) for all model components.

For inference, Qwen-3-30B-Instruct was run on two NVIDIA RTX A6000 GPUs, while all other models used one RTX A6000.
For GRPO training, the Llama-3.1-8B-Instruct, Llama-3.2-3B-Instruct, and Qwen-2.5-7B-Instruct models were each trained on one RTX A6000.

Appendix B Algorithm
--------------------

Algorithm [1](#alg1 "Algorithm 1 ‣ Appendix B Algorithm ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition") describes our inference-time moderation protocol for multi-agent debate.

Algorithm 1  Meta-Moderator Inference-Time Moderation for Multi-Agent Debate

1:
Input xx, debaters 𝒟={d1,…,dN}\mathcal{D}=\{d\_{1},\dots,d\_{N}\}, init operator Init\mathrm{Init}, debate operator Debate\mathrm{Debate}, moderator policy πθ\pi\_{\theta}, state formatter ϕ⁡(⋅)\phi(\cdot), max rounds TmaxT\_{\max}.

2:
Final answer y^\hat{y}.

3:
Initialize round t←0t\leftarrow 0

4:
Initialize transcript ℋ←∅\mathcal{H}\leftarrow\emptyset

5:
for i=1i=1 to NNdo

6:
  Initial response rdi0∼Init⁡(x)r\_{d\_{i}}^{0}\sim\mathrm{Init}(x)

7:
end for

8:
Update transcript ℋ←ℋ∪{rdi0}i=1N\mathcal{H}\leftarrow\mathcal{H}\cup\{r\_{d\_{i}}^{0}\}\_{i=1}^{N}

9:
while t≤Tmaxt\leq T\_{\max}do

10:
  Construct moderator state st←ϕ⁡(x,{rdit}i=1N)s\_{t}\leftarrow\phi\big(x,\{r\_{d\_{i}}^{t}\}\_{i=1}^{N}\big)

11:
  Moderator decision zt∼πθ(⋅∣st)z\_{t}\sim\pi\_{\theta}(\cdot\mid s\_{t})

12:
  Parse (at,y^t)←ParseDecision⁡(zt)(a\_{t},\hat{y}\_{t})\leftarrow\mathrm{ParseDecision}(z\_{t})⊳\trianglerightzt∈{CONTINUE,STOP∥<answer>y^t</answer>}z\_{t}\in\{\texttt{CONTINUE},\ \texttt{STOP}\parallel\texttt{<answer>}\hat{y}\_{t}\texttt{</answer>}\}

13:
  if at=STOPa\_{t}=\texttt{STOP}then

14:
   return y^t\hat{y}\_{t}

15:
  end if

16:
  if t=Tmaxt=T\_{\max}then
⊳\triangleright No stop decision within budget; terminate with final moderator output

17:
   y^←FinalizeAtBudget⁡(st,πθ)\hat{y}\leftarrow\mathrm{FinalizeAtBudget}(s\_{t},\pi\_{\theta})

18:
   return y^\hat{y}

19:
  end if

20:
  ⊳\triangleright One-round parallel debate update

21:
  t←t+1t\leftarrow t+1

22:
  for i=1i=1 to NNin parallel do

23:
   Observe peers ℛ−dit←{rdjt−1∣j≠i}\mathcal{R}^{t}\_{-d\_{i}}\leftarrow\{r\_{d\_{j}}^{t-1}\mid j\neq i\}

24:
   Update response rdit∼Debate⁡(x,ℛ−dit)r\_{d\_{i}}^{t}\sim\mathrm{Debate}\big(x;\mathcal{R}^{t}\_{-d\_{i}}\big)

25:
  end for

26:
  Update transcript ℋ←ℋ∪{rdit}i=1N\mathcal{H}\leftarrow\mathcal{H}\cup\{r\_{d\_{i}}^{t}\}\_{i=1}^{N}

27:
end while

Appendix C Learning Meta-Moderator with Reinforcement Learning
--------------------------------------------------------------

The GRPO update maximizes a PPO-style clipped surrogate objective with a KL regularizer:

|  |  |  |  |  |
| --- | --- | --- | --- | --- |
|  | 𝒥GRPO(θ)\displaystyle\mathcal{J}\_{\text{GRPO}}(\theta) | =𝔼st∼P(S),{zt(i)}i=1G∼πθold(⋅∣st)\displaystyle=\mathbb{E}\_{s\_{t}\sim P(S),\,\{z\_{t}^{(i)}\}\_{i=1}^{G}\sim\pi\_{\theta\_{\text{old}}}(\cdot\mid s\_{t})} |  | (16) |
|  |  | [1G∑i=1Gmin(ρi(θ)A(i),\displaystyle\Bigg[\frac{1}{G}\sum\_{i=1}^{G}\min\Big(\rho\_{i}(\theta)\,A^{(i)}, |  |
|  |  | OPENclip⁡(ρi(θ),1−ϵ,1+ϵ)A(i))\displaystyle\operatorname{clip}\big(\rho\_{i}(\theta),1-\epsilon,1+\epsilon\big)A^{(i)}\Big) |  |
|  |  | −βDKL(πθ(⋅∣st)∥πref(⋅∣st))]\displaystyle-\beta D\_{\mathrm{KL}}\left(\pi\_{\theta}(\cdot\mid s\_{t})\|\pi\_{\mathrm{ref}}(\cdot\mid s\_{t})\right)\Bigg] |  |

where ρi(θ)=πθ(zt(i)∣st)πθold(zt(i)∣st)\rho\_{i}(\theta)=\frac{\pi\_{\theta}(z\_{t}^{(i)}\mid s\_{t})}{\pi\_{\theta\_{\text{old}}}(z\_{t}^{(i)}\mid s\_{t})}
is the importance ratio. The clipping operator constrains the update magnitude within
[1−ϵ,1+ϵ][1-\epsilon,1+\epsilon] to stabilize learning, while the KL term regularizes the policy
toward a reference model πref\pi\_{\mathrm{ref}} with strength β\beta.
In all experiments, we use a group size of G=8G{=}8, a clipping ratio of ϵ=0.2\epsilon{=}0.2, and a KL coefficient of β=0\beta{=}0, and optimize the moderator for 30003000 gradient-update steps.
This group-relative, clipped update yields stable policy improvements under sparse,
outcome-driven rewards and directly optimizes the moderator’s regulation behavior.

Appendix D Prompt Templates
---------------------------

This section presents the prompt templates used in our implementation for both the debaters and the Meta-Moderator.
We adopt a lightweight tag-based protocol for parsing: each debater ends with <answer>…</answer>, and the Meta-Moderator outputs either CONTINUE or STOP with an optional <answer> span.

### D.1 Prompt for Meta-Moderator (STOP/CONTINUE)

### D.2 Prompt for Meta-Moderator (Forced Answer at TmaxT\_{\max})

### D.3 Debater Prompts

Appendix E Training Template
----------------------------

#### Training data generation.

We construct the Meta-Moderator training set by first generating multi-agent debate traces using the standard Multi-Agent Debate (MAD) pipeline, with Llama3.1-8B-Instruct as the underlying generator.
For each question, MAD produces debater responses per round.
In our data construction, we only retain two debaters (N=2N=2) and use their responses to form the debate state; any additional agent outputs are discarded.
Each training instance is a single-round snapshot consisting of the original question and the two agents’ responses at that round, paired with a Meta-Moderator decision label (CONTINUE or STOP) and (when applicable) a target final answer.

#### Template.

We train the Meta-Moderator using a single prompt template constructed from the current-round debate state.
The input consists of: (i) an instruction that constrains the output space to CONTINUE or STOP
(with <answer>…</answer> when stopping), and (ii) the question plus the two debaters’ responses at the current round.

Appendix F Efficiency and Cost Accounting
-----------------------------------------

We report the training and inference overhead of Meta-Moderator for completeness.

### F.1 Training cost

Meta-Moderator requires constructing offline debate trajectories and performing RL optimization. The total generation cost for constructing training data is approximately 11.25M tokens (9.78M input + 1.46M output). The moderator is trained once and reused across tasks and backbone configurations; debaters are not fine-tuned.

### F.2 Inference cost, latency, and memory

We additionally report inference token usage for all methods in Table [7](#A8.T7 "Table 7 ‣ Appendix H Additional Results with Different Backbone Settings ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition") to quantify the accuracy–compute trade-off.
At inference time, all methods share the same debate protocol, backbone, maximum round budget (TmaxT\_{max}), and decoding configuration; the only difference is the decision layer. Meta-Moderator introduces one additional moderator call per round. However, it typically reduces the average number of debate rounds (Figure [3](#S4.F3 "Figure 3 ‣ Cross-backbone generalization. ‣ 4.3 Generalization ‣ 4 Experiments ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition")), thereby lowering the number of debater-side generation tokens. As a result, the net inference token cost is comparable and is often reduced due to adaptive early stopping. The memory overhead is limited to loading one additional moderator model, which can be smaller than the debaters (as demonstrated by the decoupled debater-moderator setting in Table [2](#S4.T2 "Table 2 ‣ 4.2 Main Results ‣ 4 Experiments ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition")). From an implementation perspective, our framework only replaces the decision layer and does not modify the debate protocol itself. Importantly, our claim is not that Meta-Moderator is universally cheaper than all prompt-based baselines, but that it improves the accuracy-compute trade-off by allocating deliberation adaptively.

Appendix G Trained Single-Agent GRPO Baseline
---------------------------------------------

To isolate whether performance gains come from GRPO training alone, we implement a trained single-agent baseline in Table [6](#A7.T6 "Table 6 ‣ Appendix G Trained Single-Agent GRPO Baseline ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition").
We use the same backbone (Llama-3.1-8B-Instruct) and the same GRPO optimizer.
The reward is based on final-answer correctness with dataset-specific matching.
We train on the same training splits used to construct Meta-Moderator training data (500 instances each from GSM8K and MMLU).

Overall, Naive+GRPO can improve over naive prompting on some benchmarks, but it remains below Meta-Moderator.
This suggests that the gains are not explained by GRPO training alone, and that meta-level regulation of multi-agent debate (adaptive stopping and adjudication) provides additional benefits.

Method
GSM8K
AMC
MATH500
StrategyQA
MMLU

Naive
22.20
7.23
3.80
68.20
57.00

Naive+GRPO
81.60
19.28
4.60
68.80
62.80

Meta-Moderator (Ours)
83.80
27.71
35.80
72.00
67.20

Table 6: Trained single-agent GRPO baseline (Naive+GRPO) under Llama-3.1-8B-Instruct.

Appendix H Additional Results with Different Backbone Settings
--------------------------------------------------------------

Shown in Table [8](#A8.T8 "Table 8 ‣ Appendix H Additional Results with Different Backbone Settings ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition"), we report additional backbone settings for the debate system beyond the main results.
We evaluate three settings:
(i) we use Llama-3.2-3B-Instruct [15](#bib.bib1) as both the debaters and the moderator;
(ii) we use Qwen-2.5-14B-Instruct [3](#bib.bib2) as the debaters, while using Llama-3.1-8B-Instruct as the moderator; and
(iii) we use Qwen-3-30B-Instruct [3](#bib.bib2) as the debaters, while using Llama-3.1-8B-Instruct as the moderator.
Following our main setup, we construct the moderator state using responses from two debaters (N=2N=2).
All numbers are accuracies (%).

Method
GSM8K
AMC
MATH500
StrategyQA
MMLU

Single-agent
Llama-3.1-8B-Instruct

Naive
147.89
210.96
252.53
87.38
175.95

Reflection
2408.09
3573.96
3223.21
2118.11
2763.92

CoT
336.06
614.43
516.29
354.07
485.06

Multi-Agent Debate
Llama-3.1-8B-Instruct

+ Majority-Voting
10972.33
17785.76
16442.11
18460.87
13222.93

+ Consensus
10034.28
16890.30
15809.21
18740.09
12238.40

+ LLM-as-Judge
9401.76
15335.23
14399.28
14614.69
11084.35

+ Meta-Moderator∗
12329.51
8598.46
10060.58
7008.93
22350.50

+ Meta-Moderator
3522.08
12802.40
10668.56
4192.31
4017.78

Table 7: Inference token statistics (average tokens per instance; input+output) across five benchmarks under the same debate protocol, backbone, round budget, and decoding configuration. Token counts include all LLM calls used by each method (e.g., debaters and the decision component).

Method
Use Moderator
GSM8K
AMC
MATH500
StrategyQA
MMLU

Single-agent
Llama-3.2-3B-Instruct

Naive
-
4.80
3.61
2.60
66.00
32.80

Reflection
-
17.80
2.41
16.20
47.00
39.00

CoT
-
74.20
14.46
25.20
57.60
40.00

Multi-Agent Debate
Llama-3.2-3B-Instruct

+ Majority-Voting
✘
28.80
3.61
13.60
44.80
32.40

+ Consensus
✘
33.40
2.41
16.20
47.00
39.00

+ LLM-as-Judge
✔
66.20
7.23
17.40
24.40
41.40

+ Meta-Moderator∗
✔
63.40
8.43
17.40
44.80
39.80

+ Meta-Moderator
✔
74.60
18.07
23.40
56.40
42.40

Single-agent
Qwen-2.5-14B-Instruct

Naive
-
28.80
9.64
7.20
69.80
67.40

Reflection
-
92.40
33.73
47.60
77.60
67.00

CoT
-
92.40
16.87
44.00
77.00
64.20

Multi-Agent Debate
Debaters: Qwen-2.5-14B-Instruct + Moderator:  Llama-3.1-8B-Instruct

+ Majority-Voting
✘
92.00
44.58
55.00
77.60
67.80

+ Consensus
✘
92.00
44.58
55.60
77.40
68.20

+ LLM-as-Judge
✔
92.20
44.58
53.56
76.80
68.60

+ Meta-Moderator∗
✔
92.40
42.71
52.20
77.60
69.40

+ Meta-Moderator
✔
92.60
44.58
56.00
77.80
69.00

Single-agent
Qwen-3-30B-Instruct

Naive
-
52.20
13.25
14.20
73.00
78.40

Reflection
-
93.00
7.23
33.00
73.00
76.60

CoT
-
93.80
13.25
37.80
76.00
76.80

Multi-Agent Debate
Debaters: Qwen-3-30B-Instruct + Moderator:  Llama-3.1-8B-Instruct

+ Majority-Voting
✘
93.00
27.71
30.40
73.40
75.20

+ Consensus
✘
93.40
24.10
28.20
69.80
68.60

+ LLM-as-Judge
✔
93.40
36.14
47.00
73.40
78.40

+ Meta-Moderator∗
✔
92.80
36.14
47.40
72.40
76.60

+ Meta-Moderator
✔
93.60
39.76
59.60
75.60
79.80

Table 8: Additional results under different backbone choices for debaters and moderators.

#### Discussion.

Across both settings, using a learned Meta-Moderator consistently improves over heuristic aggregation baselines (Majority-Voting / Consensus) and is competitive with (or better than) an LLM-as-Judge.
Notably, in the 7B setting, Meta-Moderator yields clear gains on MATH500 and StrategyQA compared to heuristic aggregation, indicating better debate termination and answer selection.

Appendix I Case Study
---------------------

We present a qualitative case study illustrating how moderation failures can negate the potential benefits of multi-agent debate, and how a trained moderator mitigates these issues.
Figure [4](#A9.F4 "Figure 4 ‣ Why learned moderation helps. ‣ Appendix I Case Study ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition") shows an instance where the untrained Meta-Moderator∗ fails to stop in time and eventually commits to an incorrect answer due to late-round drift, whereas the trained Meta-Moderator stops earlier and selects the correct hypothesis.

#### Oracle availability but mis-aggregation.

In the early rounds, both debaters independently propose the correct option (B. friendship), meaning the gold hypothesis is already present in the debate history (i.e., oracle availability holds, y∗∈ℋty^{\*}\in\mathcal{H}\_{t}).
However, Meta-Moderator∗ chooses to continue, spending additional rounds despite diminishing marginal utility.
As the debate proceeds, one agent introduces a spurious line of reasoning (arguing that none of the options perfectly match and then selecting C. luxury by elimination), which shifts the discussion away from the previously consistent correct hypothesis.
The moderator then stops and commits to the wrong answer, constituting a mis-aggregation error despite oracle availability (y^≠y∗∧y∗∈ℋt\hat{y}\neq y^{\*}\wedge y^{\*}\in\mathcal{H}\_{t}).

#### Why learned moderation helps.

This example highlights two failure modes of untrained moderation: (i) *over-deliberation*, where redundant interaction consumes budget after a correct hypothesis has emerged, and (ii) *problem drift*, where additional rounds introduce distracting arguments that increase the risk of mis-aggregation.
In contrast, the trained Meta-Moderator recognizes early decision readiness and terminates the debate before drift dominates, selecting B. friendship.
This behavior is consistent with our quantitative findings that learning a moderation policy reduces unnecessary rounds and lowers mis-aggregation once informative hypotheses appear (Sections [4.5](#S4.SS5 "4.5 Analysis of Debate Coverage and Adjudication ‣ 4 Experiments ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition") and Figure [3](#S4.F3 "Figure 3 ‣ Cross-backbone generalization. ‣ 4.3 Generalization ‣ 4 Experiments ‣ Meta-Moderator: Empowering Multi-Agent Debate with Meta-Cognition")).

![Refer to caption](2608.23029v1/case_study_1.png)

Figure 4: Case study comparing a failure of the untrained Meta-Moderator∗ with a successful decision by the trained Meta-Moderator.

Experimental support, please
[view the build logs](./2608.23029v1/__stdout.txt)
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
