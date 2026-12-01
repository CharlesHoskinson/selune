---
title: "Stance Entropy and Judge Evaluation in Multi-Agent Debates"
arxiv_id: "2611.39096"
source_url: "https://arxiv.org/html/2611.39096v1"
captured_at: "2026-12-01T04:59:38Z"
author: "Onur Bilgin, Abdullah As Sami and John Licato Advancing Machine and Human Reasoning (AMHR) Lab Bellini College of Artificial Intelligence, Cybersecurity and Computing University of South Florida {onur"
fetched_via: "scrapling extract get --ai-targeted"
---

Stance Entropy and Judge Evaluation in Multi-Agent Debates
==========================================================

Onur Bilgin, Abdullah As Sami and John Licato
  
Advancing Machine and Human Reasoning (AMHR) Lab
  
Bellini College of Artificial Intelligence, Cybersecurity and Computing
  
University of South Florida
  
{onurbilgin, sami20, licato}@usf.edu

###### Abstract

With the expanding adoption of multi-agent systems for complex reasoning and decision-making tasks, identifying reliable, accurate, and efficient methods for resolving debate outcomes has become increasingly important. We evaluate different decision-making strategies, including majority voting, consensus, and verbal confidence. In addition, we introduce a judge-based approach and an entropy-based decision protocol, derived from Shannon entropy, where debates are terminated when the entropy of the agents’ stance distribution falls below a predefined entropy threshold, indicating convergence.
Results demonstrate that the entropy-based method can serve as an efficient alternative to majority voting, especially in multiple-choice tasks with a larger number of agents, while employing language model-backed judges can improve accuracy when used strategically. Overall, we present a set of decision strategies that adapt to the interplay between dataset characteristics, agent count, and efficiency requirements.

1 INTRODUCTION
--------------

Recent advances in large language models (LLMs) have drawn growing interest in multi-agent debate (MAD) systems, where multiple agents reason and argue collaboratively or from opposing perspectives towards a solution. MAD systems have improved the accuracy and justifiability of decision-making while promoting viewpoint diversity and enabling the exchange of arguments between opposing viewpoints [[8](#bib.bib28), [23](#bib.bib32)].
However, MAD systems cause increased computational overhead, making a predetermined decision protocol essential, which should be triggered once the predefined objective is reached, to save computational resources.
This leads to the following challenge: when should a multi-agent debate be terminated, how can we define an appropriate decision protocol, and how should we decide the outcome of the debate?

Terminating a debate too early risks preventing the agents from applying deeper reasoning or leaving the opposing arguments unresolved. Continuing it longer may lead to unnecessary computational costs. The state-of-the-art MAD systems rely on a fixed number of iterations or turns with predetermined early stopping rules, such as majority vote or a judge to evaluate the debate [[6](#bib.bib24), [19](#bib.bib20)]. However, each decision protocol favors certain debate configurations, which can be counterproductive. For example, a majority vote may be less effective with an even number of agents due to the risk of ties, while a unanimous consensus rule may be unsuitable in applications with a large number of agents due to the small likelihood of reaching unanimity. The decision protocol should be chosen according to the debate setting.
Another key consideration is the scalability of the protocols with increasing numbers of agents. Diverse personas, beliefs, and skills allow more perspectives to actively contribute to the debate [[39](#bib.bib37), [3](#bib.bib39), [17](#bib.bib38)]. Decision protocols should be able to identify the most appropriate answer among the collective perspectives.
An entropy-based protocol that aggregates the distribution of agents’ decisions may be more effective as the number of agents increases.

![Refer to caption](2611.39096v1/images/methodology.png)

Figure 1: Our methodology for the experiments shown in a three-agent setting using a binary-choice dataset.

Employing judge agents backed by LLMs is an alternative to existing protocols [[30](#bib.bib21)]. However, this further increases the computational overhead and is justified only if it increases the debate success.
These observations motivate examining decision protocols to balance debate accuracy and computational efficiency. We aim to answer the following research questions (RQs):

* •

  RQ1: How does MAD perform with different decision protocols compared to a single-agent approach across different tasks?
* •

  RQ2: Which decision protocol provides greater scalability as the number of agents and candidate answers increase?
* •

  RQ3: How does utilizing a judge agent to evaluate arguments compare to other decision protocols?

#### Contributions.

Our contributions include: evaluating different agent configurations across multiple datasets and decision protocols, while identifying optimal protocols based on the task and debate setting; introducing stance entropy as an adaptation of Shannon entropy and determining optimal entropy thresholds for debate termination; introducing a judge-based evaluation method that adapts token usage to agent capabilities to derive the final decision while limiting additional token generation.

2 RELATED WORK
--------------

#### Decision Protocols in Multi-Agent Systems.

MAD systems rely on specific debate termination and decision protocols. It has been shown that the choice of voting and consensus protocols influences the task performance [[19](#bib.bib20)]. Prior work introduces DOWN, which bypasses MAD for high-confidence queries and triggers debate only under uncertainty [[11](#bib.bib27)], ConfMAD, which incorporates explicit confidence expression, preventing premature convergence [[24](#bib.bib29)], and RECONCILE, which introduces confidence-weighted voting [[5](#bib.bib30)].

Prior work emphasizes LLM-backed judges as decision-makers, introducing an adaptive stability-based stopping criterion to improve robustness and accuracy [[16](#bib.bib25)].
Another work utilizes an LLM as a judge with a consensus-checking mechanism to improve efficiency [[28](#bib.bib26)].
Other studies explicitly analyze the role of judges in resolving non-convergent debates [[23](#bib.bib32), [35](#bib.bib33)].
Collectively, these works demonstrate that LLM judges can go beyond aggregating agent votes and perform evaluative reasoning of debate context.
The increasing use of diverse personas and beliefs in agent systems poses challenges to the scalability of decision protocols.
To tackle this challenge, we utilize an entropy-based and a judge-based protocol that adapts token usage to agent capability, and compare their performance with state-of-the-art protocols.

#### Entropy in Debate Dynamics.

Entropy quantifies how dispersed or concentrated a probability distribution is and has emerged as a measure to quantify uncertainty and disagreement in decision-making. In the context of debate dynamics, it provides a principled way to assess the degree of disagreement among agents’ opinions. When agents converge on a single position, entropy remains low, reflecting high certainty within the group. Conversely, if agents adopt diverse positions, entropy increases, indicating greater uncertainty and disagreement.
In particular, vote selection has been studied using entropy-based measures to quantify these aspects in decision-making [[13](#bib.bib14), [2](#bib.bib15)].
Prior work utilizes entropy in debate settings to assess agent confidence [[38](#bib.bib16)], to optimize LLM outputs [[4](#bib.bib17), [20](#bib.bib19)], and to guide consensus formation [[9](#bib.bib18)]. While the application of entropy is increasing in multi-agent settings, less work is focused on leveraging it to determine when debates should terminate or to decide debate outcomes. Our work aims to fill this gap by modeling debate termination and outcome selection using stance entropy, an entropy-based method grounded in Shannon entropy.
Unlike DOWN and ConfMAD, the introduced entropy protocol captures uncertainty at the multi-agent level by utilizing stance distribution rather than relying on the confidence of individual agents.

3 METHODOLOGY
-------------

### 3.1 Dataset

We evaluate the generalizability of decision protocols across diverse tasks and voting patterns using four datasets: CUAD [[15](#bib.bib4)], MMLU [[14](#bib.bib1)], MMLU-Pro [[33](#bib.bib2)], and StrategyQA [[12](#bib.bib3)]. We distinguish between binary-choice (two answer choices) and multiple-choice (more than two answer choices) datasets.
CUAD is a binary-choice dataset with Yes/No responses covering contract-related legal reasoning, while StrategyQA uses binary choices to evaluate multi-step commonsense and factual reasoning. MMLU and MMLU-Pro are multiple-choice question-answering datasets with four and ten options, respectively.
From MMLU, MMLU-Pro, and StrategyQA, we randomly selected 100 samples as debate questions. For the CUAD dataset, we randomly selected 100 samples from the clause types exclusivity, anti-assignment, revenue/profit sharing, minimum commitment, and license grant, balanced across labels. We retrieved the top 5 relevant passages from contracts using text-embedding-3-large [[27](#bib.bib10)] and FAISS [[18](#bib.bib9)].

### 3.2 Debate Setting

We used a MAD framework in which each agent responds sequentially (Figure [1](#S1.F1 "Figure 1 ‣ 1 INTRODUCTION ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates")). We tested three, five, and seven agents to examine the impact of increasing agent count while preventing structural disadvantages in majority voting due to tie outcomes in even-sized groups. Each turn, the agents utilized Chain-of-Thought (CoT) reasoning [[34](#bib.bib11), [21](#bib.bib12)], output their arguments, a proposed answer, and a verbal confidence score for that answer. For the verbal confidence, we defined a Likert scale between 1 and 5, from very low to very high confidence.

We tested the homogeneous agents setting, where each agent is backed by the same LLM, and the heterogeneous agents setting, where each agent is backed by one of the three different LLMs. For the homogeneous agents setting, we utilized Llama-3.1-8B-Instruct [[10](#bib.bib6)], Qwen2.5-7B-Instruct [[36](#bib.bib5)], Phi-4-mini-instruct [[1](#bib.bib7)], and gpt-5-mini-2025-08-07 [[26](#bib.bib8)], referred to as Llama-3.1, Qwen-2.5, Phi-4, and GPT-5-mini hereafter, respectively. In the heterogeneous agents setting, we excluded GPT-5-mini due to its relative strength and assigned Llama-3.1, Qwen-2.5, and Phi-4 to agents in a round-robin fashion.
We used a temperature value of 0.7 for models that support temperature control to balance determinism and diversity in agent responses.
Each debate runs for up to five rounds, allowing agents to reach unanimous consensus on challenging samples, as observed in studies [[37](#bib.bib31), [35](#bib.bib33)].

We compared the debate outcomes against the single agent, using the same CoT-reasoning approach as the agents in MAD.
The agents in MAD were limited to a maximum of five sentences per turn to prevent excessive verbosity across multiple rounds.
Agents were not instructed to optimize for token efficiency or minimize cost.
The decision protocols were evaluated on the same debates to ensure a more reliable comparison across protocols, leading to identical token usage for algorithms that do not terminate the debate.
Each experimental setting was run five times, with results averaged across runs.

### 3.3 Decision Protocols

#### Verbal Confidence.

The answer with the maximum average verbal confidence over all agents and rounds is selected as the final output. No early termination is applied. If two or more candidate answers share the same confidence scores, the final answer is selected randomly from among them.

#### Early Majority.

The debate terminates at the end of any round in which an option attains a majority among the agents.
If no answer reaches the majority, the verbal confidence protocol is triggered.

#### Unanimous Consensus.

The debate terminates when all agents reach unanimous agreement on a single answer at the end of any round, which is then selected as the final output. If the agents do not reach unanimous consensus by the end of the debate, the early majority protocol is applied.

#### Stance Entropy.

The debate is terminated if the stance entropy is below the selected threshold value, in which case the most-supported answer is selected. If the entropy does not fall below the threshold until the end of the debate, the early majority protocol is applied.
We utilized the Shannon entropy [[29](#bib.bib13)] to calculate the stance entropy.
In Equation [1](#S3.E1 "In Stance Entropy. ‣ 3.3 Decision Protocols ‣ 3 METHODOLOGY ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates"), HH is the stance entropy and is computed over valid agent outputs, pip\_{i} is the probability of the ii-th stance category in the full set of possible stances VV, HmaxH\_{\text{max}} is the maximum possible entropy representing maximum uncertainty when all possible stances have equal probability, nn is the number of agents, kk is a scaling factor, and θ\theta is the threshold entropy.

|  |  |  |  |
| --- | --- | --- | --- |
|  | {H=−∑i=1|V|pilog2(pi)θ=Hmax⋅(1−e−kn)\begin{cases}\begin{aligned} H&=-\sum\_{i=1}^{|V|}p\_{i}\log\_{2}(p\_{i})\\ \theta&=H\_{\text{max}}\cdot\left(1-e^{-kn}\right)\end{aligned}\end{cases} |  | (1) |

To determine the scaling factor and the threshold value based on the number of agents, we used a separate set of 100 samples from the MMLU dataset and selected the value that yielded the highest average accuracy across different LLMs and numbers of agents. We hypothesize that this threshold generalizes well to other datasets with varying numbers of choices. Based on these experiments, we set the scaling factor to 0.14.
This scaling factor represents an empirically calibrated operating point for four-option tasks.
It leads to different behaviors depending on the number of agents. With three agents on MMLU, a vote distribution of, e.g., two “A” votes and one “C” vote is insufficient to trigger termination and requires a unanimous consensus among agents. On the other hand, with seven agents, the scaling factor prevents termination in cases of diverse outputs such as three “A” votes, two “B” votes, and two “C” votes.
We performed a sensitivity analysis to evaluate the stability of accuracy under small variations of the scaling factor kk. Figure [2](#S3.F2 "Figure 2 ‣ Stance Entropy. ‣ 3.3 Decision Protocols ‣ 3 METHODOLOGY ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates") shows accuracy as a function of the scaling factor over the range [0.10, 0.18] on MMLU-Pro. The results indicate that accuracy varies smoothly and remains consistent across neighboring values, demonstrating stability and low sensitivity around the selected threshold.
Figure [3](#S3.F3 "Figure 3 ‣ Stance Entropy. ‣ 3.3 Decision Protocols ‣ 3 METHODOLOGY ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates") shows the mean trigger rate of stance entropy, with error bars representing the standard deviation, aggregated over Phi-4, Llama-3.1, Qwen-2.5, and GPT-5-mini and three-, five-, and seven-agent configurations. A clear split between binary-choice datasets and multiple-choice datasets is shown, where stance entropy triggers termination for multiple-choice datasets around 5.3%5.3\% less often than for the binary-choice datasets.
This indicates that the trigger rate remains consistent across neighboring values and can generalize to datasets with a different number of answer candidates, while differentiating debate dynamics if the answer space affords disagreement among the agents.

![Refer to caption](2611.39096v1/images/sensitivity.png)

Figure 2: Mean accuracy (in %) as a function of the scaling factor kk on MMLU-Pro across different debate settings. Ag. refers to the agent count in MAD.

![Refer to caption](2611.39096v1/images/trigger_rate.png)

Figure 3: Mean trigger rate (in %) as a function of the scaling factor kk on four datasets across different debate settings. Error bars show ±\pm1 standard deviation.

#### Judge-Based Protocol.

In this setting, we utilize gpt-5-mini-2025-08-07 as the judge to evaluate agent arguments across eight dimensions: factual grounding, logical structure, evidence quality, clarity of reasoning, premise relevance, premise sufficiency, counterargument handling, and specificity. Each criterion is scored on a scale from 0 to 5, and the total score for each agent is computed as the sum of these eight dimensions, ranging from 0 to 40 points, inspired by prior work on multi‑dimensional argument quality assessment [[31](#bib.bib22), [32](#bib.bib23)].

At the end of Round 1, we first check for unanimous consensus. If all agents agree, the debate terminates with that answer without judge evaluation. This early check reduces computational cost when agents naturally converge. Otherwise, the judge evaluates each agent’s argument and assigns quality scores. For each candidate answer, we compute the arithmetic mean score across agents proposing it and select the highest-scoring candidate. Agents then refine their arguments in Round 2, after which the judge repeats the evaluation. If the top candidates from Rounds 1 and 2 match, the debate terminates with that answer.
We hypothesize that this demonstrates the stability of the judge and the correctness of agents’ reasoning. If the top candidates differ between the two rounds, or their scores are tied, we fall back on the early majority protocol for the first two rounds to resolve the conflict.
With this design, the judge evaluates reasoning quality through argument analysis, while consensus mechanisms capture collective agreement among agents.

### 3.4 Evaluation Method

We evaluate the performance of decision protocols using the accuracy of the debate outcome and the generated token count. While accuracy evaluates task performance, the generated token count serves as a measure of debate efficiency, as decision protocols determine the length of the generated discourse. The generated token count refers to the average number of tokens generated per sample.
We assessed statistical significance using paired t-tests over the accuracies of the five runs [[22](#bib.bib35)] and calculated effect sizes using Cohen’s dd[[7](#bib.bib36)] based on the mean and standard deviation of the paired differences.
For the homogeneous-agents setting, the baseline was the single-agent condition using the same underlying LLM. For the heterogeneous-agents setting, the baseline was the single-LLM condition using the model that achieved the highest accuracy among the LLMs in the heterogeneous setting, namely Qwen-2.5.

4 RESULTS AND DISCUSSION
------------------------

### 4.1 RQ1: Accuracy across Protocols

![Refer to caption](2611.39096v1/images/plot2.png)

Figure 4: Accuracy (in %) across decision protocols for the StrategyQA dataset and three-agent setting.

We hypothesize that the effectiveness of MAD depends on the decision protocol and task characteristics, and that protocols capable of effectively aggregating diverse agent perspectives can improve task accuracy.
For CUAD, while MAD achieves similar performance across protocols, single-agent performance is higher (e.g., early majority achieves the highest accuracy in the three-agent setting, at 71.0% and 80.6% for Qwen-2.5 and GPT-5-mini, respectively, compared to 72.8% and 83.4% for single-agent).
Figure [4](#S4.F4 "Figure 4 ‣ 4.1 RQ1: Accuracy across Protocols ‣ 4 RESULTS AND DISCUSSION ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates") shows the accuracy for StrategyQA in the three-agent setting.
MAD, particularly with early majority, delivers competitive performance compared to the single-agent approach.
Phi-4 was an exception, whose substantially lower single-agent accuracy may reflect its weaker multi-hop reasoning. Among the decision protocols, early majority delivers the best overall performance independent of LLMs.
Stance entropy excludes invalid answers from its calculation, whereas unanimous consensus requires all answers to be valid, explaining the accuracy difference.

![Refer to caption](2611.39096v1/images/plot3.png)

Figure 5: Accuracy (in %) across decision protocols for the MMLU and five-agent setting. The single-agent configuration does not apply to the heterogeneous setting.

![Refer to caption](2611.39096v1/images/plot4.png)

Figure 6: Accuracy (in %) across decision protocols for the MMLU-Pro dataset and five-agent setting.

Figures [5](#S4.F5 "Figure 5 ‣ 4.1 RQ1: Accuracy across Protocols ‣ 4 RESULTS AND DISCUSSION ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates") and [6](#S4.F6 "Figure 6 ‣ 4.1 RQ1: Accuracy across Protocols ‣ 4 RESULTS AND DISCUSSION ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates") show the accuracy for the MMLU and MMLU-Pro with five agents, respectively. In both datasets, the single-agent performance is weaker, while for MMLU the unanimous consensus shows the strongest performance (61.6%, dd=2.53, p<p<0.01 and 76.6%, dd=2.67, p<p<0.01 for Phi-4 and the heterogeneous setting, respectively) for the five-agent setting. When the number of candidate answers increases, as in the MMLU-Pro, the strongest performance for Phi-4 is observed for stance entropy (42.4%, dd=0.50, p>p>0.10). For Llama-3.1, the decision protocols show similar performance, while early majority (47.2%, dd=2.45, p<p<0.01) and unanimous consensus (47.2%, dd=1.57, p<p<0.05) result in the highest accuracy.

The first research question examined how decision protocols influence debate outcomes compared to the single-agent approach.
For StrategyQA and CUAD, early majority provides balanced performance but faces competition from the single-agent approach, which achieves high accuracy on multi-step and legal reasoning tasks.
For multiple-choice datasets, depending on the number of answer candidates and feasibility of full agreement, stance entropy and unanimous consensus are the best candidates.

### 4.2 RQ2: Scalability of the Protocols

![Refer to caption](2611.39096v1/images/plot5.png)

Figure 7: Accuracy (in %) across decision protocols for the MMLU-Pro dataset and seven-agent setting.

![Refer to caption](2611.39096v1/images/plot6.png)

Figure 8: Accuracy (in %) across decision protocols for the MMLU-Pro and seven-agent setting. The single-agent configuration does not apply to the heterogeneous setting.

We investigated the scalability of decision protocols as the number of agents and candidate answers increases.
Figures [7](#S4.F7 "Figure 7 ‣ 4.2 RQ2: Scalability of the Protocols ‣ 4 RESULTS AND DISCUSSION ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates") and [8](#S4.F8 "Figure 8 ‣ 4.2 RQ2: Scalability of the Protocols ‣ 4 RESULTS AND DISCUSSION ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates") show the accuracy for the seven-agent setting. Stance entropy yields higher accuracy than other protocols (45.0%, dd=0.97, p<p<0.10; 47.0%, dd=1.96, p<p<0.05; 51.0%, dd=-0.08, p>p>0.10; and 53.8%, dd=1.23, p<p<0.10 for Phi-4, Llama-3.1, heterogeneous setting, and Qwen-2.5, respectively), suggesting that is a more scalable protocol to higher number of agents, while the single agent can not reach to the accuracy of MAD except the Qwen-2.5, where it shows the same accuracy as unanimous consensus (51.4%), but remain weak compared to the other protocols.
The verbal confidence lacks early termination, while unanimous consensus requires more rounds, resulting in higher token usage. Thus, we compare token counts only for early majority and stance entropy.
Figures [9](#S4.F9 "Figure 9 ‣ 4.2 RQ2: Scalability of the Protocols ‣ 4 RESULTS AND DISCUSSION ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates") and [10](#S4.F10 "Figure 10 ‣ 4.2 RQ2: Scalability of the Protocols ‣ 4 RESULTS AND DISCUSSION ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates") compare these protocols for MMLU and MMLU-Pro datasets, respectively. In general, the stance entropy exhibits the lowest generated token usage for multiple-choice datasets.

![Refer to caption](2611.39096v1/images/plot7.png)

Figure 9: Generated token count for early majority and stance entropy in comparison for the MMLU dataset and different agent numbers in the debate.

![Refer to caption](2611.39096v1/images/plot8.png)

Figure 10: Generated token count for early majority and stance entropy in comparison for the MMLU-Pro dataset and different agent numbers in the debate.

The second research question investigated which decision protocol is most scalable as the number of agents and candidate answers increase.
For stance entropy, we framed the debate decision as an entropy minimization problem over the stance distribution of agents and provided a grounded alternative to existing protocols. Instead of using entropy solely to quantify disagreement, our approach uses it as a control mechanism for terminating debates and making final decisions in multi-agent debates.
We observed that stance entropy achieves higher accuracy with seven agents, while maintaining lower token usage, particularly on multiple-choice datasets, showing better scalability.

### 4.3 RQ3: Effect of Judge

![Refer to caption](2611.39096v1/images/plot9.png)

Figure 11: Accuracy (in %) across decision protocols for the MMLU dataset and three-agent setting.

![Refer to caption](2611.39096v1/images/plot10.png)

Figure 12: Accuracy (in %) across decision protocols for the CUAD dataset and three-agent setting.

Figures [11](#S4.F11 "Figure 11 ‣ 4.3 RQ3: Effect of Judge ‣ 4 RESULTS AND DISCUSSION ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates") and [12](#S4.F12 "Figure 12 ‣ 4.3 RQ3: Effect of Judge ‣ 4 RESULTS AND DISCUSSION ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates") show the accuracy for the three-agent setting for MMLU and CUAD datasets, respectively.
For MMLU and MMLU-Pro with the judge evaluation, we achieved the highest accuracy in smaller models, such as Phi-4 (67.2%, dd=3.07, p<p<0.01 for MMLU), as expected due to the strong LLM as judge. The judge was able to identify the arguments that provided the strongest support for the correct answer based on argument quality.
For StrategyQA and CUAD with Phi-4 and Llama-3.1, the judge evaluation outperforms the other protocols in the three-agent setting. However, performance improvements appeared to depend on particular debate settings such as the strength of LLMs or agent counts, rather than reflecting a generalizable improvement.
Overall, on MMLU and MMLU-Pro datasets, this setting achieved the highest accuracy across all LLM configurations. On MMLU-Pro, it could increase the accuracy of MAD backed by GPT-5-mini and outperform single-agent and other decision protocols.

The third research question analyzed the judge-based protocol in comparison with other protocols.
Together with its fallback mechanism to majority voting, it combines argument-quality assessment with agent voting, providing a hybrid approach for decision-making.
For multiple-choice datasets, it improves the accuracy in the five-agent setting; but the improvement diminishes for legal and multi-step reasoning tasks or in debates involving stronger models.

5 CONCLUSION
------------

We systematically investigated decision protocols in MAD and highlighted their strengths and limitations under different debate settings and tasks.
Our results show that the single-agent method can be competitive, especially if the decision mechanism is not appropriately matched to the scale of the debate or characteristics of the task.
The scalability of MAD depends on how agent perspectives are aggregated as the number of agents increases.
In particular, the proposed stance entropy leads to a competitive balance between accuracy and computational efficiency, especially in debates with a higher number of agents and if there are more than two answer candidates. The judge-based evaluation improves accuracy, especially in multiple-choice datasets, if the judging process is applied selectively.
Overall, adaptive decision protocols are key to robust and reliable MAD systems. For easy applicability, we provide access to our source files.
111
https://github.com/Advancing-Machine-Human-Reasoning-Lab/protocols

REFERENCES
----------

* [1]
  A. Abouelenin, A. Ashfaq, A. Atkinson, H. Awadalla, N. Bach, J. Bao, A. Benhaim, M. Cai, V. Chaudhary, C. Chen, et al. (2025)
  Phi-4-mini technical report: compact yet powerful multimodal language models via mixture-of-loras.
  arXiv preprint arXiv:2503.01743.
  Cited by: [§3.2](#S3.SS2.p2.1 "3.2 Debate Setting ‣ 3 METHODOLOGY ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [2]
  S. Argamon-Engelson and I. Dagan (1999)
  Committee-based sample selection for probabilistic classifiers.
  Journal of Artificial Intelligence Research 11, pp. 335–360.
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "Entropy in Debate Dynamics. ‣ 2 RELATED WORK ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [3]
  O. Bilgin, A. A. Sami, S. S. Vujjini, and J. Licato (2026)
  The effect of belief boxes and open-mindedness on persuasion.
  In Proceedings of the 18th International Conference on Agents and Artificial Intelligence,
  Vol. 1, pp. 260–267.
  External Links: [Document](https://dx.doi.org/10.5220/0014243800004052)
  Cited by: [§1](#S1.p2.1 "1 INTRODUCTION ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [4]
  E. Y. Chang (2024)
  EVINCE: optimizing multi-llm dialogues using conditional statistics and information theory.
  arXiv preprint arXiv:2408.14575.
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "Entropy in Debate Dynamics. ‣ 2 RELATED WORK ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [5]
  J. Chen, S. Saha, and M. Bansal (2024)
  Reconcile: round-table conference improves reasoning via consensus among diverse llms.
  In Proceedings of the 62nd Annual Meeting of the Association for Computational Linguistics (Volume 1: Long Papers),
  pp. 7066–7085.
  Cited by: [§2](#S2.SS0.SSS0.Px1.p1.1 "Decision Protocols in Multi-Agent Systems. ‣ 2 RELATED WORK ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [6]
  H. K. Choi, X. Zhu, and S. Li (2025)
  Debate or vote: which yields better decisions in multi-agent large language models?.
  arXiv preprint arXiv:2508.17536.
  Cited by: [§1](#S1.p2.1 "1 INTRODUCTION ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [7]
  J. Cohen (2013)
  Statistical power analysis for the behavioral sciences.
   routledge.
  Cited by: [§3.4](#S3.SS4.p1.1 "3.4 Evaluation Method ‣ 3 METHODOLOGY ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [8]
  Y. Du, S. Li, A. Torralba, J. B. Tenenbaum, and I. Mordatch (2024)
  Improving factuality and reasoning in language models through multiagent debate.
  In Forty-first International Conference on Machine Learning,
  External Links: [Link](https://openreview.net/forum?id=zj7YuTE4t8)
  Cited by: [§1](#S1.p1.1 "1 INTRODUCTION ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [9]
  Z. Duan and J. Wang (2025)
  Enhancing multi-agent consensus through third-party llm integration: analyzing uncertainty and mitigating hallucinations in large language models.
  In 2025 8th International Conference on Advanced Algorithms and Control Engineering (ICAACE),
  pp. 2222–2227.
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "Entropy in Debate Dynamics. ‣ 2 RELATED WORK ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [10]
  A. Dubey, A. Jauhri, A. Pandey, A. Kadian, A. Al-Dahle, A. Letman, A. Mathur, A. Schelten, A. Yang, A. Fan, et al. (2024)
  The llama 3 herd of models.
  arXiv preprint arXiv:2407.21783.
  Cited by: [§3.2](#S3.SS2.p2.1 "3.2 Debate Setting ‣ 3 METHODOLOGY ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [11]
  S. Eo, H. Moon, E. H. Zi, C. Park, and H. Lim (2025)
  Debate only when necessary: adaptive multiagent collaboration for efficient llm reasoning.
  arXiv preprint arXiv:2504.05047.
  Cited by: [§2](#S2.SS0.SSS0.Px1.p1.1 "Decision Protocols in Multi-Agent Systems. ‣ 2 RELATED WORK ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [12]
  M. Geva, D. Khashabi, E. Segal, T. Khot, D. Roth, and J. Berant (2021)
  Did aristotle use a laptop? a question answering benchmark with implicit reasoning strategies.
  Transactions of the Association for Computational Linguistics 9, pp. 346–361.
  Cited by: [§3.1](#S3.SS1.p1.1 "3.1 Dataset ‣ 3 METHODOLOGY ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [13]
  J. Gill (2005)
  An entropy measure of uncertainty in vote choice.
  Electoral Studies 24 (3), pp. 371–392.
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "Entropy in Debate Dynamics. ‣ 2 RELATED WORK ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [14]
  D. Hendrycks, C. Burns, S. Basart, A. Zou, M. Mazeika, D. Song, and J. Steinhardt (2020)
  Measuring massive multitask language understanding.
  arXiv preprint arXiv:2009.03300.
  Cited by: [§3.1](#S3.SS1.p1.1 "3.1 Dataset ‣ 3 METHODOLOGY ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [15]
  D. Hendrycks, C. Burns, A. Chen, and S. Ball (2021)
  Cuad: an expert-annotated nlp dataset for legal contract review.
  arXiv preprint arXiv:2103.06268.
  Cited by: [§3.1](#S3.SS1.p1.1 "3.1 Dataset ‣ 3 METHODOLOGY ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [16]
  T. Hu, Z. Tan, S. Wang, H. Qu, and T. Chen (2025)
  Multi-agent debate for LLM judges with adaptive stability detection.
  In The Thirty-ninth Annual Conference on Neural Information Processing Systems,
  External Links: [Link](https://openreview.net/forum?id=Vusd1Hw2D9)
  Cited by: [§2](#S2.SS0.SSS0.Px1.p2.1 "Decision Protocols in Multi-Agent Systems. ‣ 2 RELATED WORK ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [17]
  Y. Jiang, D. Li, H. Deng, B. Ma, X. Wang, Q. Wang, and G. Yu (2026)
  SoK: agentic skills–beyond tool use in llm agents.
  arXiv preprint arXiv:2602.20867.
  Cited by: [§1](#S1.p2.1 "1 INTRODUCTION ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [18]
  J. Johnson, M. Douze, and H. Jégou (2019)
  Billion-scale similarity search with gpus.
  IEEE Transactions on Big Data 7 (3), pp. 535–547.
  Cited by: [§3.1](#S3.SS1.p1.1 "3.1 Dataset ‣ 3 METHODOLOGY ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [19]
  L. B. Kaesberg, J. Becker, J. P. Wahle, T. Ruas, and B. Gipp (2025)
  Voting or consensus? decision-making in multi-agent debate.
  In Findings of the Association for Computational Linguistics: ACL 2025,
  External Links: [Link](https://aclanthology.org/2025.findings-acl.606/)
  Cited by: [§1](#S1.p2.1 "1 INTRODUCTION ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates"),
  [§2](#S2.SS0.SSS0.Px1.p1.1 "Decision Protocols in Multi-Agent Systems. ‣ 2 RELATED WORK ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [20]
  H. M. Khalid, A. Jeyaganthan, T. Do, Y. Fu, V. Sharma, S. O’Brien, and K. Zhu (2025)
  ERGO: entropy-guided resetting for generation optimization in multi-turn language models.
  In Proceedings of the 2nd Workshop on Uncertainty-Aware NLP (UncertaiNLP 2025),
  pp. 273–286.
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "Entropy in Debate Dynamics. ‣ 2 RELATED WORK ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [21]
  T. Kojima, S. S. Gu, M. Reid, Y. Matsuo, and Y. Iwasawa (2022)
  Large language models are zero-shot reasoners.
  Advances in neural information processing systems 35, pp. 22199–22213.
  Cited by: [§3.2](#S3.SS2.p1.1 "3.2 Debate Setting ‣ 3 METHODOLOGY ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [22]
  D. Lakens (2013)
  Calculating and reporting effect sizes to facilitate cumulative science: a practical primer for t-tests and anovas.
  Frontiers in psychology 4, pp. 863.
  Cited by: [§3.4](#S3.SS4.p1.1 "3.4 Evaluation Method ‣ 3 METHODOLOGY ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [23]
  T. Liang, Z. He, W. Jiao, X. Wang, Y. Wang, R. Wang, Y. Yang, S. Shi, and Z. Tu (2024)
  Encouraging divergent thinking in large language models through multi-agent debate.
  In Proceedings of the 2024 Conference on Empirical Methods in Natural Language Processing, Y. Al-Onaizan, M. Bansal, and Y. Chen (Eds.),
  Miami, Florida, USA, pp. 17889–17904.
  External Links: [Link](https://aclanthology.org/2024.emnlp-main.992/),
  [Document](https://dx.doi.org/10.18653/v1/2024.emnlp-main.992)
  Cited by: [§1](#S1.p1.1 "1 INTRODUCTION ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates"),
  [§2](#S2.SS0.SSS0.Px1.p2.1 "Decision Protocols in Multi-Agent Systems. ‣ 2 RELATED WORK ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [24]
  Z. Lin and B. Hooi (2025)
  Enhancing multi-agent debate system performance via confidence expression.
  In Findings of the Association for Computational Linguistics: EMNLP 2025, C. Christodoulopoulos, T. Chakraborty, C. Rose, and V. Peng (Eds.),
  Suzhou, China, pp. 6453–6471.
  External Links: [Link](https://aclanthology.org/2025.findings-emnlp.343/),
  [Document](https://dx.doi.org/10.18653/v1/2025.findings-emnlp.343),
  ISBN 979-8-89176-335-7
  Cited by: [§2](#S2.SS0.SSS0.Px1.p1.1 "Decision Protocols in Multi-Agent Systems. ‣ 2 RELATED WORK ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [25]
  OpenAI (2025)
  ChatGPT.
  Note: https://chatgpt.com/Accessed: September 25, 2025
  Cited by: [§A.2](#A1.SS2.p1.1 "A.2 Confidence Scale ‣ Appendix A APPENDIX ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [26]
  OpenAI (2025)
  GPT-5 mini model.
  Note: OpenAI Model Card / API Documentationhttps://platform.openai.com/docs/models/gpt-5-mini
  Cited by: [§3.2](#S3.SS2.p2.1 "3.2 Debate Setting ‣ 3 METHODOLOGY ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [27]
  OpenAI (2025)
  OpenAI api: embeddings.
  Note: https://platform.openai.com/docs/guides/embeddings
  Cited by: [§3.1](#S3.SS1.p1.1 "3.1 Dataset ‣ 3 METHODOLOGY ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [28]
  Y. Qian, S. Zhang, Y. Zhou, H. Ding, D. Socolinsky, and Y. Zhang (2025)
  Enhancing llm-as-a-judge via multi-agent collaboration.
  External Links: [Link](https://www.amazon.science/publications/enhancing-llm-as-a-judge-via-multi-agent-collaboration)
  Cited by: [§2](#S2.SS0.SSS0.Px1.p2.1 "Decision Protocols in Multi-Agent Systems. ‣ 2 RELATED WORK ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [29]
  C. E. Shannon (1948)
  A mathematical theory of communication.
  The Bell system technical journal 27 (3), pp. 379–423.
  Cited by: [§3.3](#S3.SS3.SSS0.Px4.p1.1 "Stance Entropy. ‣ 3.3 Decision Protocols ‣ 3 METHODOLOGY ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [30]
  A. Smit, P. Duckworth, N. Grinsztajn, et al. (2023)
  Should we be going mad? a look at multi-agent debate strategies for llms.
  arXiv preprint arXiv:2311.17371.
  External Links: [Link](https://arxiv.org/abs/2311.17371)
  Cited by: [§1](#S1.p3.1 "1 INTRODUCTION ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [31]
  H. Wachsmuth, N. Naderi, I. Habernal, Y. Hou, G. Hirst, I. Gurevych, and B. Stein (2017)
  Argumentation quality assessment: theory vs. practice.
  In Proceedings of the 55th Annual Meeting of the Association for Computational Linguistics (Volume 2: Short Papers),
  pp. 250–255.
  Cited by: [§3.3](#S3.SS3.SSS0.Px5.p1.1 "Judge-Based Protocol. ‣ 3.3 Decision Protocols ‣ 3 METHODOLOGY ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [32]
  H. Wachsmuth and T. Werner (2020)
  Intrinsic quality assessment of arguments.
  In Proceedings of the 28th International Conference on Computational Linguistics,
  pp. 6739–6745.
  Cited by: [§3.3](#S3.SS3.SSS0.Px5.p1.1 "Judge-Based Protocol. ‣ 3.3 Decision Protocols ‣ 3 METHODOLOGY ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [33]
  Y. Wang, X. Ma, G. Zhang, Y. Ni, A. Chandra, S. Guo, W. Ren, A. Arulraj, X. He, Z. Jiang, et al. (2024)
  Mmlu-pro: a more robust and challenging multi-task language understanding benchmark.
  Advances in Neural Information Processing Systems 37, pp. 95266–95290.
  Cited by: [§3.1](#S3.SS1.p1.1 "3.1 Dataset ‣ 3 METHODOLOGY ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [34]
  J. Wei, X. Wang, D. Schuurmans, M. Bosma, F. Xia, E. Chi, Q. V. Le, D. Zhou, et al. (2022)
  Chain-of-thought prompting elicits reasoning in large language models.
  Advances in neural information processing systems 35, pp. 24824–24837.
  Cited by: [§3.2](#S3.SS2.p1.1 "3.2 Debate Setting ‣ 3 METHODOLOGY ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [35]
  K. Xiong, X. Ding, Y. Cao, T. Liu, and B. Qin (2023)
  Examining inter-consistency of large language models collaboration: an in-depth analysis via debate.
  In Findings of the Association for Computational Linguistics: EMNLP 2023, H. Bouamor, J. Pino, and K. Bali (Eds.),
  Singapore, pp. 7572–7590.
  External Links: [Link](https://aclanthology.org/2023.findings-emnlp.508/),
  [Document](https://dx.doi.org/10.18653/v1/2023.findings-emnlp.508)
  Cited by: [§2](#S2.SS0.SSS0.Px1.p2.1 "Decision Protocols in Multi-Agent Systems. ‣ 2 RELATED WORK ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates"),
  [§3.2](#S3.SS2.p2.1 "3.2 Debate Setting ‣ 3 METHODOLOGY ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [36]
  A. Yang, B. Yang, B. Hui, B. Zheng, B. Yu, C. Zhou, C. Li, C. Li, D. Liu, F. Huang, G. Dong, H. Wei, H. Lin, J. Tang, J. Wang, J. Yang, J. Tu, J. Zhang, J. Ma, J. Xu, J. Zhou, J. Bai, J. He, J. Lin, K. Dang, K. Lu, K. Chen, K. Yang, M. Li, M. Xue, N. Ni, P. Zhang, P. Wang, R. Peng, R. Men, R. Gao, R. Lin, S. Wang, S. Bai, S. Tan, T. Zhu, T. Li, T. Liu, W. Ge, X. Deng, X. Zhou, X. Ren, X. Zhang, X. Wei, X. Ren, Y. Fan, Y. Yao, Y. Zhang, Y. Wan, Y. Chu, Y. Liu, Z. Cui, Z. Zhang, and Z. Fan (2024)
  Qwen2 technical report.
  arXiv preprint arXiv:2407.10671.
  Cited by: [§3.2](#S3.SS2.p2.1 "3.2 Debate Setting ‣ 3 METHODOLOGY ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [37]
  Z. Yin, Q. Sun, C. Chang, Q. Guo, J. Dai, X. Huang, and X. Qiu (2023)
  Exchange-of-thought: enhancing large language model capabilities through cross-model communication.
  In Proceedings of the 2023 Conference on Empirical Methods in Natural Language Processing,
  pp. 15135–15153.
  Cited by: [§3.2](#S3.SS2.p2.1 "3.2 Debate Setting ‣ 3 METHODOLOGY ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [38]
  L. Yoffe, A. Amayuelas, and W. Y. Wang (2024)
  DebUnc: improving large language model agent communication with uncertainty metrics.
  arXiv preprint arXiv:2407.06426.
  Cited by: [§2](#S2.SS0.SSS0.Px2.p1.1 "Entropy in Debate Dynamics. ‣ 2 RELATED WORK ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").
* [39]
  M. Zheng, J. Pei, L. Logeswaran, M. Lee, and D. Jurgens (2024)
  When” a helpful assistant” is not really helpful: personas in system prompts do not improve performances of large language models.
  In Findings of the Association for Computational Linguistics: EMNLP 2024,
  pp. 15126–15154.
  Cited by: [§1](#S1.p2.1 "1 INTRODUCTION ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates").

Appendix A APPENDIX
-------------------

### A.1 Agent Instructions

Figure [13](#A1.F13 "Figure 13 ‣ A.1 Agent Instructions ‣ Appendix A APPENDIX ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates") shows the prompting approach for debates in the MMLU and MMLU-Pro examples, with Agents 1 and 2 participating in the debate context and Agent 3 providing the next response. The answer format is “Yes/No” for datasets with binary labels (StrategyQA and CUAD) and “A/B/C/D” or “A/B/C/D/E/F/G/H/I/J” for multiple-choice datasets (MMLU and MMLU-Pro, respectively). Prompts for StrategyQA and CUAD do not include the subject or answer choices. In CUAD, the system prompt additionally provides the clause type and the relevant contract passages for each sample.
Figure [14](#A1.F14 "Figure 14 ‣ A.1 Agent Instructions ‣ Appendix A APPENDIX ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates") shows the judge evaluation prompt that implements a structured eight-dimensional rubric for assessing reasoning quality. The judge evaluates each agent’s contribution, assigns a score for each criterion, and extracts each agent’s final answer.

Figure 13: The prompting approach for the MMLU and MMLU-Pro datasets, demonstrating Agent 3 as the designated respondent in the first round.

Figure 14: Eight-dimensional judge evaluation prompt used to assess agent reasoning quality. The judge outputs scores (0-5) for each dimension and extracts the agent’s final answer.

### A.2 Confidence Scale

The confidence scale in Table [1](#A1.T1 "Table 1 ‣ A.2 Confidence Scale ‣ Appendix A APPENDIX ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates") is used by the agents to evaluate their own confidence in their answers.
We defined the scale and refined it through discussion, using ChatGPT to enhance the clarity of the descriptions [[25](#bib.bib34)].

Table 1: The confidence scale and its description for the verbal confidence decision protocol.

|  |  |
| --- | --- |
| Score | Description |
| 1 (Very Low) | You have no reliable knowledge or relevant information to answer this question. |
| You might attempt to explore the problem, but quickly realize you lack the |
| foundational understanding needed. You are essentially guessing with no logical |
| basis. It’s okay to admit when you don’t know. |
| 2 (Low) | You have minimal understanding or minimal information. You might have some |
| initial intuition or weak evidence, but it’s insufficient to make any firm decision. |
| Your answer is highly tentative, and you feel uncertain about its validity. |
| 3 (Moderate) | You have a partial understanding with some supporting evidence or reasoning. |
| You can construct a reasonable argument, but significant doubts remain about |
| whether your answer is correct. You see the logic but recognize notable gaps |
| or alternative possibilities. |
| 4 (High) | You have strong logical backing and clear reasoning that support your answer. |
| The evidence and your analysis align well, and you believe the answer is likely |
| correct. You acknowledge the possibility of minor errors but feel confident in |
| your conclusion. |
| 5 (Very High) | You have thoroughly evaluated the problem with comprehensive reasoning and |
| unmistakable evidence. You solved it without significant difficulties and cannot |
| identify any flaws in your logical analysis. You are entirely sure the answer is |
| correct. |

### A.3 Experimental Results

Tables [2](#A1.T2 "Table 2 ‣ A.3 Experimental Results ‣ Appendix A APPENDIX ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates"), [3](#A1.T3 "Table 3 ‣ A.3 Experimental Results ‣ Appendix A APPENDIX ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates"), [4](#A1.T4 "Table 4 ‣ A.3 Experimental Results ‣ Appendix A APPENDIX ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates"), [5](#A1.T5 "Table 5 ‣ A.3 Experimental Results ‣ Appendix A APPENDIX ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates"), and [6](#A1.T6 "Table 6 ‣ A.3 Experimental Results ‣ Appendix A APPENDIX ‣ Stance Entropy and Judge Evaluation in Multi-Agent Debates") show the accuracy (in %) with standard deviation and average generated token count per sample for each dataset, number of agents in debates, and decision protocols, with single-LLM results included for the corresponding models. Bold values highlight the best result except the judge-based evaluation, while bold values marked with a star (⋆) denote the highest accuracy, including the judge-based evaluation.

Table 2: Phi-4: Debate accuracy (in %) with standard deviation and average generated token count per sample across decision protocols.
Bold values indicate the best results except the judge-based evaluation, while values marked with ⋆ denote the highest accuracy, including the judge-based evaluation. #Ag. denotes the number of agents.

|  |  |  |  |  |  |  |  |  |  |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Protocol | #Ag. | MMLU | | MMLU-Pro | | StrategyQA | | CUAD | |
| Accuracy | Token | Accuracy | Token | Accuracy | Token | Accuracy | Token |
| Single Agent | 1 | 55.0 ±\pm 2.3 | 269 | 39.0 ±\pm 3.5 | 395 | 59.2 ±\pm 3.8 | 172 | 64.8 ±\pm 3.3 | 224 |
| Early  Majority | 3 | 60.4 ±\pm 4.3 | 1393 | 36.4 ±\pm 2.9 | 1914 | 67.6 ±\pm 2.7 | 387 | 64.4 ±\pm 2.3 | 1117 |
| 5 | 60.0 ±\pm 2.0 | 2568 | 40.2 ±\pm 3.0 | 3192 | 66.8 ±\pm 3.8 | 706 | 65.2⋆±\pm 1.3 | 2064 |
| 7 | 59.2 ±\pm 5.4 | 4058 | 43.2 ±\pm 1.8 | 4801 | 64.8 ±\pm 3.8 | 1086 | 63.8 ±\pm 0.8 | 2773 |
| Unanimous  Consensus | 3 | 60.6 ±\pm 4.8 | 1670 | 37.2 ±\pm 3.3 | 2336 | 68.0 ±\pm 2.9 | 516 | 64.6 ±\pm 3.6 | 1760 |
| 5 | 61.6 ±\pm 1.5 | 3573 | 40.2 ±\pm 4.1 | 4362 | 66.4 ±\pm 4.2 | 1190 | 64.0 ±\pm 1.2 | 3631 |
| 7 | 58.6 ±\pm 4.3 | 5768 | 43.0 ±\pm 1.6 | 6727 | 64.4 ±\pm 3.5 | 2125 | 63.8 ±\pm 1.3 | 5473 |
| Stance  Entropy | 3 | 62.0 ±\pm 3.4 | 1287 | 37.8 ±\pm 3.9 | 1516 | 67.6 ±\pm 2.7 | 464 | 63.8 ±\pm 1.9 | 847 |
| 5 | 59.4 ±\pm 2.5 | 2258 | 42.4 ±\pm 4.5 | 2126 | 66.8 ±\pm 4.1 | 858 | 64.0 ±\pm 1.6 | 1483 |
| 7 | 63.2 ±\pm 2.5 | 2918 | 45.0 ±\pm 3.1 | 3150 | 64.4 ±\pm 3.2 | 1148 | 63.0 ±\pm 1.9 | 1928 |
| Verbal  Confidence | 3 | 60.6 ±\pm 5.0 | 3595 | 35.0 ±\pm 2.5 | 4112 | 65.0 ±\pm 2.2 | 2809 | 64.0 ±\pm 2.9 | 3995 |
| 5 | 59.2 ±\pm 1.5 | 6311 | 39.0 ±\pm 7.0 | 6933 | 63.4 ±\pm 4.7 | 4822 | 64.6 ±\pm 3.4 | 6865 |
| 7 | 62.6 ±\pm 3.2 | 8992 | 42.4 ±\pm 2.3 | 9953 | 63.2 ±\pm 4.4 | 6988 | 62.4 ±\pm 1.3 | 9583 |
| GPT-5-mini  as Judge | 3 | 67.2 ±\pm 1.9 | 1309 | 39.2 ±\pm 2.8 | 1912 | 68.2⋆±\pm 2.4 | 792 | 64.8 ±\pm 1.9 | 1889 |
| 5 | 68.4⋆±\pm 2.6 | 2509 | 44.0 ±\pm 2.1 | 3269 | 67.2 ±\pm 3.9 | 1547 | 64.2 ±\pm 1.2 | 3456 |
| 7 | 68.2 ±\pm 2.3 | 4023 | 45.2⋆±\pm 3.4 | 4550 | 64.8 ±\pm 3.1 | 2421 | 63.2 ±\pm 1.0 | 4788 |

Table 3: Llama-3.1: Debate accuracy (in %) with standard deviation and average generated token count per sample across decision protocols.

|  |  |  |  |  |  |  |  |  |  |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Protocol | #Ag. | MMLU | | MMLU-Pro | | StrategyQA | | CUAD | |
| Accuracy | Token | Accuracy | Token | Accuracy | Token | Accuracy | Token |
| Single Agent | 1 | 69.4 ±\pm 2.7 | 323 | 40.4 ±\pm 2.3 | 458 | 67.0 ±\pm 4.9 | 291 | 68.8 ±\pm 4.4 | 272 |
| Early  Majority | 3 | 72.2 ±\pm 1.3 | 710 | 45.0 ±\pm 2.8 | 1206 | 67.0 ±\pm 4.2 | 459 | 67.2 ±\pm 2.8 | 637 |
| 5 | 72.8 ±\pm 3.2 | 1108 | 47.2 ±\pm 1.3 | 1698 | 67.0 ±\pm 2.3 | 767 | 64.6 ±\pm 2.2 | 1065 |
| 7 | 70.8 ±\pm 4.0 | 1627 | 46.4 ±\pm 2.9 | 2602 | 66.4 ±\pm 1.1 | 1102 | 65.8 ±\pm 3.6 | 1416 |
| Unanimous  Consensus | 3 | 71.2 ±\pm 3.5 | 1178 | 45.2 ±\pm 4.1 | 1707 | 63.2 ±\pm 7.3 | 873 | 65.4 ±\pm 2.1 | 1113 |
| 5 | 72.4 ±\pm 2.9 | 1840 | 47.2 ±\pm 2.9 | 2580 | 66.2 ±\pm 1.8 | 1527 | 65.4 ±\pm 2.2 | 1617 |
| 7 | 71.4 ±\pm 3.9 | 2541 | 46.6 ±\pm 3.5 | 4119 | 66.4 ±\pm 2.4 | 2077 | 66.8 ±\pm 3.1 | 2379 |
| Stance  Entropy | 3 | 71.4 ±\pm 2.1 | 995 | 45.0 ±\pm 1.6 | 940 | 64.0 ±\pm 6.8 | 759 | 67.2 ±\pm 2.3 | 897 |
| 5 | 71.8 ±\pm 3.1 | 1067 | 47.0 ±\pm 1.9 | 1341 | 66.4 ±\pm 2.6 | 1280 | 65.2 ±\pm 2.9 | 1384 |
| 7 | 71.0 ±\pm 3.0 | 1559 | 47.0 ±\pm 3.2 | 1860 | 66.6 ±\pm 1.5 | 1366 | 66.6 ±\pm 4.0 | 1665 |
| Verbal  Confidence | 3 | 70.0 ±\pm 5.3 | 3040 | 44.4 ±\pm 4.3 | 3218 | 63.2 ±\pm 5.4 | 2255 | 64.2 ±\pm 2.3 | 3318 |
| 5 | 70.4 ±\pm 1.7 | 4683 | 47.0 ±\pm 5.2 | 5191 | 66.4 ±\pm 3.2 | 3921 | 64.8 ±\pm 2.2 | 5013 |
| 7 | 68.8 ±\pm 2.2 | 6728 | 46.4 ±\pm 3.6 | 7295 | 67.4 ±\pm 2.1 | 5884 | 66.4 ±\pm 3.5 | 6918 |
| GPT-5-mini  as Judge | 3 | 72.6 ±\pm 1.2 | 1960 | 46.0 ±\pm 1.9 | 2699 | 67.6⋆±\pm 3.6 | 2052 | 69.8⋆±\pm 3.3 | 1915 |
| 5 | 73.2⋆±\pm 2.9 | 3029 | 48.8⋆±\pm 2.5 | 4068 | 65.2 ±\pm 2.3 | 3075 | 65.6 ±\pm 2.0 | 2707 |
| 7 | 71.4 ±\pm 3.4 | 3807 | 46.8 ±\pm 3.1 | 5418 | 66.0 ±\pm 1.8 | 3783 | 66.2 ±\pm 2.7 | 3587 |

Table 4: Qwen-2.5: Debate accuracy (in %) with standard deviation and average generated token count per sample across decision protocols.

|  |  |  |  |  |  |  |  |  |  |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Protocol | #Ag. | MMLU | | MMLU-Pro | | StrategyQA | | CUAD | |
| Accuracy | Token | Accuracy | Token | Accuracy | Token | Accuracy | Token |
| Single Agent | 1 | 71.6 ±\pm 1.9 | 287 | 51.4 ±\pm 2.3 | 443 | 71.6⋆±\pm 1.7 | 219 | 72.8⋆±\pm 1.9 | 302 |
| Early  Majority | 3 | 74.2 ±\pm 1.1 | 411 | 53.8 ±\pm 2.8 | 998 | 68.8 ±\pm 4.9 | 347 | 71.0 ±\pm 3.1 | 479 |
| 5 | 76.2 ±\pm 4.0 | 735 | 53.4 ±\pm 4.0 | 1646 | 70.2 ±\pm 2.8 | 599 | 69.4 ±\pm 1.7 | 831 |
| 7 | 75.8 ±\pm 3.1 | 1083 | 52.6 ±\pm 1.9 | 2176 | 69.0 ±\pm 3.2 | 875 | 70.8 ±\pm 3.0 | 1175 |
| Unanimous  Consensus | 3 | 74.2 ±\pm 1.8 | 455 | 52.6 ±\pm 3.0 | 1244 | 68.6 ±\pm 6.1 | 389 | 70.6 ±\pm 2.9 | 530 |
| 5 | 77.4⋆±\pm 3.6 | 844 | 53.0 ±\pm 4.1 | 2045 | 69.8 ±\pm 2.8 | 701 | 69.6 ±\pm 1.7 | 989 |
| 7 | 75.8 ±\pm 3.3 | 1364 | 51.4 ±\pm 2.2 | 2977 | 69.2 ±\pm 4.5 | 1008 | 70.8 ±\pm 3.0 | 1338 |
| Stance  Entropy | 3 | 74.0 ±\pm 1.6 | 439 | 53.6 ±\pm 2.6 | 854 | 68.6 ±\pm 6.1 | 388 | 70.6 ±\pm 2.9 | 512 |
| 5 | 76.4 ±\pm 4.0 | 717 | 54.0 ±\pm 3.7 | 1343 | 69.8 ±\pm 2.8 | 697 | 69.4 ±\pm 1.7 | 936 |
| 7 | 76.2 ±\pm 3.1 | 1062 | 53.8 ±\pm 1.3 | 1725 | 69.6 ±\pm 4.2 | 904 | 70.8 ±\pm 3.0 | 1210 |
| Verbal  Confidence | 3 | 74.0 ±\pm 2.1 | 2395 | 53.0 ±\pm 1.2 | 3330 | 70.2 ±\pm 5.1 | 1949 | 70.2 ±\pm 2.4 | 2733 |
| 5 | 74.6 ±\pm 3.3 | 4416 | 54.0 ±\pm 2.6 | 5667 | 71.4 ±\pm 2.8 | 3199 | 69.8 ±\pm 1.5 | 4757 |
| 7 | 73.6 ±\pm 2.9 | 6510 | 53.0 ±\pm 2.2 | 8037 | 71.4 ±\pm 4.6 | 4544 | 72.4 ±\pm 2.1 | 6707 |
| GPT-5-mini  as Judge | 3 | 74.6 ±\pm 1.2 | 636 | 54.6 ±\pm 2.2 | 1268 | 68.6 ±\pm 4.6 | 666 | 70.8 ±\pm 2.6 | 650 |
| 5 | 77.4⋆±\pm 4.0 | 1043 | 55.2⋆±\pm 3.1 | 1848 | 70.0 ±\pm 2.4 | 1106 | 69.4 ±\pm 1.5 | 1184 |
| 7 | 77.2 ±\pm 3.0 | 1571 | 54.2 ±\pm 1.3 | 2567 | 69.6 ±\pm 3.9 | 1426 | 70.8 ±\pm 2.7 | 1526 |

Table 5: GPT-5-mini: Debate accuracy (in %) with standard deviation and average generated token count per sample across decision protocols.

|  |  |  |  |  |  |  |  |  |  |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Protocol | #Ag. | MMLU | | MMLU-Pro | | StrategyQA | | CUAD | |
| Accuracy | Token | Accuracy | Token | Accuracy | Token | Accuracy | Token |
| Single Agent | 1 | 90.8 ±\pm 0.4 | 550 | 82.8 ±\pm 1.8 | 979 | 77.0 ±\pm 1.6 | 809 | 83.4⋆±\pm 1.5 | 670 |
| Early  Majority | 3 | 91.2 ±\pm 0.8 | 1369 | 82.6 ±\pm 1.3 | 2292 | 77.0 ±\pm 1.2 | 1630 | 80.6 ±\pm 0.5 | 1719 |
| 5 | 90.8 ±\pm 0.8 | 2255 | 83.2 ±\pm 2.0 | 3592 | 77.2 ±\pm 2.2 | 2632 | 79.8 ±\pm 1.5 | 2769 |
| 7 | 92.6⋆±\pm 1.5 | 3126 | 82.6 ±\pm 1.3 | 4656 | 75.4 ±\pm 1.3 | 3651 | 80.2 ±\pm 1.3 | 3881 |
| Unanimous  Consensus | 3 | 91.0 ±\pm 1.2 | 1388 | 82.8 ±\pm 1.3 | 2457 | 76.8 ±\pm 1.1 | 1671 | 80.4 ±\pm 0.5 | 1804 |
| 5 | 91.4 ±\pm 1.1 | 2293 | 83.2 ±\pm 1.8 | 3659 | 77.0 ±\pm 2.1 | 2778 | 80.0 ±\pm 1.9 | 2934 |
| 7 | 92.4 ±\pm 1.7 | 3214 | 82.8 ±\pm 1.3 | 4989 | 75.0 ±\pm 1.0 | 3855 | 80.2 ±\pm 1.5 | 4183 |
| Stance  Entropy | 3 | 91.0 ±\pm 1.2 | 1388 | 82.6 ±\pm 1.3 | 2292 | 76.8 ±\pm 1.1 | 1665 | 80.4 ±\pm 0.5 | 1796 |
| 5 | 91.0 ±\pm 0.7 | 2261 | 83.2 ±\pm 2.0 | 3565 | 77.0 ±\pm 2.1 | 2760 | 80.0 ±\pm 1.9 | 2934 |
| 7 | 92.6⋆±\pm 1.5 | 3132 | 82.6 ±\pm 1.3 | 4656 | 75.0 ±\pm 1.0 | 3714 | 80.2 ±\pm 1.5 | 4034 |
| Verbal  Confidence | 3 | 91.0 ±\pm 1.2 | 5885 | 82.6 ±\pm 0.5 | 8521 | 77.2 ±\pm 1.3 | 6937 | 80.4 ±\pm 1.3 | 7473 |
| 5 | 91.2 ±\pm 1.5 | 9927 | 83.4 ±\pm 1.7 | 13619 | 77.8⋆±\pm 1.3 | 11661 | 80.4 ±\pm 1.5 | 12199 |
| 7 | 92.0 ±\pm 1.0 | 13947 | 82.8 ±\pm 1.3 | 18425 | 75.4 ±\pm 1.7 | 16349 | 81.8 ±\pm 2.2 | 16885 |
| GPT-5-mini  as Judge | 3 | 91.2 ±\pm 0.7 | 1423 | 83.2 ±\pm 1.2 | 2435 | 76.8 ±\pm 1.0 | 1721 | 80.2 ±\pm 0.7 | 1876 |
| 5 | 91.0 ±\pm 1.1 | 2561 | 84.0⋆±\pm 2.1 | 3652 | 77.0 ±\pm 1.9 | 2873 | 79.8 ±\pm 1.3 | 2988 |
| 7 | 92.4 ±\pm 1.5 | 3290 | 83.0 ±\pm 1.1 | 4849 | 75.0 ±\pm 0.9 | 3970 | 80.4 ±\pm 1.5 | 4218 |

Table 6: Heterogeneous agents with Phi-4, Llama-3.1, Qwen-2.5: Debate accuracy (in %) with standard deviation and average generated token count per sample across decision protocols.

|  |  |  |  |  |  |  |  |  |  |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Protocol | #Ag. | MMLU | | MMLU-Pro | | StrategyQA | | CUAD | |
| Accuracy | Token | Accuracy | Token | Accuracy | Token | Accuracy | Token |
| Early  Majority | 3 | 73.0 ±\pm 2.2 | 728 | 50.2 ±\pm 3.8 | 1585 | 70.2 ±\pm 1.3 | 436 | 69.8 ±\pm 2.0 | 744 |
| 5 | 76.0 ±\pm 1.4 | 1170 | 53.8 ±\pm 3.0 | 1979 | 68.2 ±\pm 1.3 | 792 | 68.6 ±\pm 2.9 | 1134 |
| 7 | 75.8 ±\pm 1.3 | 1720 | 50.6 ±\pm 3.5 | 2919 | 69.2 ±\pm 1.3 | 1128 | 69.8 ±\pm 1.3 | 1642 |
| Unanimous  Consensus | 3 | 73.4 ±\pm 1.3 | 1097 | 48.0 ±\pm 4.9 | 2536 | 69.6 ±\pm 1.8 | 609 | 69.6 ±\pm 2.5 | 1193 |
| 5 | 76.6 ±\pm 2.4 | 1882 | 53.6 ±\pm 2.9 | 4030 | 67.8 ±\pm 2.9 | 1283 | 70.2 ±\pm 3.6 | 1951 |
| 7 | 76.2 ±\pm 1.3 | 3406 | 50.8 ±\pm 4.0 | 6256 | 70.2 ±\pm 0.8 | 1860 | 70.2 ±\pm 1.1 | 3481 |
| Stance  Entropy | 3 | 73.6 ±\pm 1.8 | 798 | 51.0 ±\pm 4.2 | 1012 | 69.2 ±\pm 0.8 | 535 | 70.8 ±\pm 1.5 | 860 |
| 5 | 76.2 ±\pm 1.8 | 1093 | 53.6 ±\pm 3.6 | 1432 | 68.0 ±\pm 2.9 | 1102 | 69.8 ±\pm 3.1 | 1446 |
| 7 | 75.6 ±\pm 1.8 | 1614 | 51.0 ±\pm 3.5 | 1924 | 70.0 ±\pm 1.4 | 1286 | 70.0 ±\pm 1.4 | 1866 |
| Verbal  Confidence | 3 | 73.8 ±\pm 2.4 | 3526 | 51.6 ±\pm 5.2 | 4169 | 71.0⋆±\pm 2.7 | 2474 | 69.8 ±\pm 1.3 | 3870 |
| 5 | 72.8 ±\pm 3.6 | 5936 | 51.2 ±\pm 3.0 | 6595 | 70.2 ±\pm 2.8 | 4557 | 71.6⋆±\pm 3.2 | 6149 |
| 7 | 73.8 ±\pm 1.8 | 8640 | 50.0 ±\pm 2.9 | 9406 | 68.4 ±\pm 2.3 | 6489 | 69.0 ±\pm 2.7 | 8754 |
| GPT-5-mini  as Judge | 3 | 73.0 ±\pm 1.4 | 1614 | 49.8 ±\pm 5.4 | 3134 | 69.4 ±\pm 1.0 | 1265 | 70.6 ±\pm 1.5 | 1661 |
| 5 | 77.0⋆±\pm 2.4 | 2547 | 54.0⋆±\pm 2.4 | 4470 | 68.8 ±\pm 0.4 | 2248 | 69.8 ±\pm 2.8 | 2618 |
| 7 | 75.6 ±\pm 1.9 | 3695 | 49.4 ±\pm 3.7 | 6237 | 69.2 ±\pm 1.8 | 3001 | 69.8 ±\pm 1.6 | 3931 |

Experimental support, please
[view the build logs](./2611.39096v1/__stdout.txt)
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
