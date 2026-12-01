---
title: "Fagan inspection"
source_url: "https://en.wikipedia.org/w/index.php?title=Fagan_inspection&oldid=1360123315"
captured_at: "2026-12-01T04:59:38Z"
author: "Michael E. Fagan (1976, 1986); Wikipedia summary"
archived_from: "/mnt/ai-scratch/selune-audit-research/fagan-inspection.md"
---

# Fagan inspection

A **Fagan inspection** is a process of trying to find [defects](https://en.wiktionary.org/wiki/defect "wikt:defect") in documents (such as [source code](https://en.wikipedia.org/wiki/Source_code "Source code") or formal specifications) during various phases of the [software development process](https://en.wikipedia.org/wiki/Software_development_process "Software development process"). It is named after Michael Fagan, who is credited with the invention of formal [software inspections](https://en.wikipedia.org/wiki/Software_inspection "Software inspection").

Fagan inspection defines[*[citation needed](https://en.wikipedia.org/wiki/Wikipedia:Citation_needed "Wikipedia:Citation needed")*] a process as a certain activity with pre-specified entry and [exit criteria](https://en.wikipedia.org/wiki/Exit_criteria "Exit criteria"). In every process for which entry and exit criteria are specified, Fagan inspections can be used to validate if the output of the process complies with the exit criteria specified for the process. Fagan inspection uses a group review method to evaluate the output of a given process.[*[citation needed](https://en.wikipedia.org/wiki/Wikipedia:Citation_needed "Wikipedia:Citation needed")*]

Examples
--------

[[edit](/w/index.php?title=Fagan_inspection&action=edit&section=1 "Edit section: Examples")]

Examples of activities for which Fagan inspection can be used are:

* Requirement specification
* Software/Information System architecture (for example DYA[*[clarification needed](https://en.wikipedia.org/wiki/Wikipedia:Please_clarify "Wikipedia:Please clarify")*])[*[citation needed](https://en.wikipedia.org/wiki/Wikipedia:Citation_needed "Wikipedia:Citation needed")*]
* Programming (for example for iterations in [XP](https://en.wikipedia.org/wiki/Extreme_Programming "Extreme Programming") or [DSDM](https://en.wikipedia.org/wiki/Dynamic_Systems_Development_Method "Dynamic Systems Development Method"))
* [Software testing](https://en.wikipedia.org/wiki/Software_testing "Software testing") (for example when creating test scripts)

Usage
-----

[[edit](/w/index.php?title=Fagan_inspection&action=edit&section=2 "Edit section: Usage")]

The [software development process](https://en.wikipedia.org/wiki/Software_development_process "Software development process") is a typical application of Fagan inspection. As the costs to remedy a defect are up to 10 to 100 times less in the early operations compared to fixing a defect in the maintenance phase,[[1]](#cite_note-Fagan_1976_182%E2%80%93211-1) it is essential to find defects as close to the point of insertion as possible. This is done by inspecting the output of each operation and comparing that to the output requirements, or [exit criteria](https://en.wikipedia.org/wiki/Exit_criteria "Exit criteria"), of that operation.

### Criteria

[[edit](/w/index.php?title=Fagan_inspection&action=edit&section=3 "Edit section: Criteria")]

Entry criteria are the criteria or requirements which must be met to enter a specific process.[[2]](#cite_note-fagan86-2) For example, for Fagan inspections the [high- and low-level](https://en.wikipedia.org/wiki/High-_and_low-level "High- and low-level") documents must comply with specific entry criteria before they can be used for a formal inspection process.

Exit criteria are the criteria or requirements which must be met to complete a specific process. For example, for Fagan inspections the low-level document must comply with specific exit criteria (as specified in the high-level document) before the development process can be taken to the next phase.

The exit criteria are specified in a high-level document, which is then used as the standard to which the operation result (low-level document) is compared during the inspection. Any failure of the low-level document to satisfy the high-level requirements specified in the high-level document are called *defects*[[2]](#cite_note-fagan86-2) (and can be further categorized as *major* or *minor* defects). Minor defects do not threaten the correct functioning of the software, but may be small errors such as spelling mistakes or unaesthetic positioning of controls in a [graphical user interface](https://en.wikipedia.org/wiki/Graphical_user_interface "Graphical user interface").

### Typical operations

[[edit](/w/index.php?title=Fagan_inspection&action=edit&section=4 "Edit section: Typical operations")]

A typical Fagan inspection consists of the following operations:[[2]](#cite_note-fagan86-2)

* Planning
  + Preparation of materials
  + Arranging of participants
  + Arranging of meeting place
* Overview
  + Group education of participants on the materials under review
  + Assignment of roles
* Preparation
  + The participants review the item to be inspected and supporting material to prepare for the meeting noting any questions or possible defects
  + The participants prepare their roles
* Inspection meeting
  + Actual finding of defect
* Rework 
  + Rework is the step in software inspection in which the defects found during the inspection meeting are resolved by the author, designer or programmer. On the basis of the list of defects the low-level document is corrected until the requirements in the high-level document are met.
* Follow-up 
  + In the follow-up phase of software inspections all defects found in the inspection meeting should be corrected (as they have been fixed in the rework phase). The moderator is responsible for verifying that this is indeed the case. They should verify that all defects are fixed and no new defects are inserted while trying to fix the initial defects. It is crucial that all defects be corrected, as the costs of fixing them in a later phase of the project can be 10 to 100 times higher compared to the current costs.[[1]](#cite_note-Fagan_1976_182%E2%80%93211-1)

[![](//thumb.wikimedia.org/wikipedia/commons/thumb/8/85/Fagan_Inspection_Simple_flow.svg/1280px-Fagan_Inspection_Simple_flow.svg.png?utm_source=en.wikipedia.org&utm_campaign=parser&utm_content=thumbnail)](https://en.wikipedia.org/wiki/File:Fagan_Inspection_Simple_flow.svg)

Fagan inspection basic model

### Follow-up

[[edit](/w/index.php?title=Fagan_inspection&action=edit&section=5 "Edit section: Follow-up")]

In the follow-up phase of a Fagan inspection, defects fixed in the rework phase should be verified. The moderator is usually responsible for verifying rework. Sometimes fixed work can be accepted without being verified, such as when the defect was trivial. In non-trivial cases, a full re-inspection is performed by the inspection team (not only the moderator). In this phase all the participants agree that the defects are addressed adequately.

If verification fails, go back to the rework process.

Roles
-----

[[edit](/w/index.php?title=Fagan_inspection&action=edit&section=6 "Edit section: Roles")]

The inspection process is normally performed by members of the same team that is implementing the project. The participants fulfill different roles within the inspection process:[[3]](#cite_note-3)[[4]](#cite_note-4)

* Author/Designer/Coder: the person who wrote the low-level document
* Reader: paraphrases the low-level document
* Reviewers: reviews the low-level document from a testing standpoint
* Moderator: responsible for the inspection session, functions as a coach
* Recorder: documents the defects

Benefits and results
--------------------

[[edit](/w/index.php?title=Fagan_inspection&action=edit&section=7 "Edit section: Benefits and results")]

By using inspections the number of errors in the final product can significantly decrease, creating a higher quality product. In the future the team will even be able to avoid errors as the inspection sessions give them insight into the most frequently made errors in both design and coding providing avoidance of error at the root of their occurrence. By continuously improving the inspection process these insights can even further be used.[[2]](#cite_note-fagan86-2)

Together with the qualitative benefits mentioned above major "cost improvements" can be reached as the avoidance and earlier detection of errors will reduce the amount of resources needed for [debugging](https://en.wikipedia.org/wiki/Debugging "Debugging") in later phases of the project.

In practice very positive results have been reported by large corporations such as IBM,[*[citation needed](https://en.wikipedia.org/wiki/Wikipedia:Citation_needed "Wikipedia:Citation needed")*] indicating that 80% to 90% of defects can be found and savings in resources up to 25% can be reached.[[2]](#cite_note-fagan86-2)

Improvements
------------

[[edit](/w/index.php?title=Fagan_inspection&action=edit&section=8 "Edit section: Improvements")]

Although the Fagan inspection method has been proved to be very effective,[*[citation needed](https://en.wikipedia.org/wiki/Wikipedia:Citation_needed "Wikipedia:Citation needed")*] improvements have been suggested by multiple researchers. M. Genuchten[[5]](#cite_note-5) for example has been researching the usage of an [Electronic Meeting System](https://en.wikipedia.org/wiki/Electronic_meeting_system "Electronic meeting system") (EMS) to improve the productivity of the meetings with positive results [[6]](#cite_note-6)

Other researchers propose the usage of software that keeps a database of detected errors and automatically scans program code for these common errors.[[7]](#cite_note-7) This again should result in improved productivity.

References
----------

[[edit](/w/index.php?title=Fagan_inspection&action=edit&section=9 "Edit section: References")]

1. [1](#cite_ref-Fagan_1976_182%E2%80%93211_1-0) [2](#cite_ref-Fagan_1976_182%E2%80%93211_1-1) Fagan, M. E. (1976). "Design and code inspections to reduce errors in program development". *IBM Systems Journal*. **15** (3): 182–211. [doi](https://en.wikipedia.org/wiki/Doi_(identifier) "Doi (identifier)"):[10.1147/sj.153.0182](https://doi.org/10.1147%2Fsj.153.0182). [ISSN](https://en.wikipedia.org/wiki/ISSN_(identifier) "ISSN (identifier)") [0018-8670](https://search.worldcat.org/issn/0018-8670).
2. [1](#cite_ref-fagan86_2-0) [2](#cite_ref-fagan86_2-1) [3](#cite_ref-fagan86_2-2) [4](#cite_ref-fagan86_2-3) [5](#cite_ref-fagan86_2-4) Fagan, Michael E (2001) [1986]. "Advances in Software Inspections". *Pioneers and Their Contributions to Software Engineering*. pp. 335–360. [doi](https://en.wikipedia.org/wiki/Doi_(identifier) "Doi (identifier)"):[10.1007/978-3-642-48354-7\_14](https://doi.org/10.1007%2F978-3-642-48354-7_14). [ISBN](https://en.wikipedia.org/wiki/ISBN_(identifier) "ISBN (identifier)") [978-3-540-42290-7](https://en.wikipedia.org/wiki/Special:BookSources/978-3-540-42290-7 "Special:BookSources/978-3-540-42290-7").
3. [↑](#cite_ref-3) M.E., Fagan (1976). ["Design and Code inspections to reduce errors in program development"](http://www.mfagan.com/pdfs/ibmfagan.pdf) (PDF). *IBM Systems Journal*. **15** (3): 182–211. [doi](https://en.wikipedia.org/wiki/Doi_(identifier) "Doi (identifier)"):[10.1147/sj.153.0182](https://doi.org/10.1147%2Fsj.153.0182).
4. [↑](#cite_ref-4) Eickelmann, N.S; Ruffolo, F; Baik, J; Anant, A (2003). "An empirical study of modifying the Fagan inspection process and the resulting main effects and interaction effects among defects found, effort required, rate of preparation and inspection, number of team members and product 1st pass quality". *27th Annual NASA Goddard/IEEE Software Engineering Workshop, 2002. Proceedings*. p. 58. [doi](https://en.wikipedia.org/wiki/Doi_(identifier) "Doi (identifier)"):[10.1109/SEW.2002.1199450](https://doi.org/10.1109%2FSEW.2002.1199450). [ISBN](https://en.wikipedia.org/wiki/ISBN_(identifier) "ISBN (identifier)") [978-0-7695-1855-8](https://en.wikipedia.org/wiki/Special:BookSources/978-0-7695-1855-8 "Special:BookSources/978-0-7695-1855-8"). [S2CID](https://en.wikipedia.org/wiki/S2CID_(identifier) "S2CID (identifier)") [114935466](https://api.semanticscholar.org/CorpusID:114935466).
5. [↑](#cite_ref-5) ["Author - Michiel van Genuchten"](https://ieeexplore.ieee.org/author/37621969200). [Archived](https://web.archive.org/web/20220120001830/https://ieeexplore.ieee.org/author/37621969200) from the original on 2022-01-20.
6. [↑](#cite_ref-6) Genuchten, M; Cornelissen, W; Van Dijk, C (Winter 1997–1998). "Supporting Inspections with an Electronic Meeting System". *Journal of Management Information Systems*. **14** (3): 165–179. [doi](https://en.wikipedia.org/wiki/Doi_(identifier) "Doi (identifier)"):[10.1080/07421222.1997.11518179](https://doi.org/10.1080%2F07421222.1997.11518179).
7. [↑](#cite_ref-7) Doolan, E.P. (February 1992). "Experience with Fagan's Inspection Method". *Software: Practice and Experience*. **22** (2): 173–182. [doi](https://en.wikipedia.org/wiki/Doi_(identifier) "Doi (identifier)"):[10.1002/spe.4380220205](https://doi.org/10.1002%2Fspe.4380220205). [S2CID](https://en.wikipedia.org/wiki/S2CID_(identifier) "S2CID (identifier)") [942973](https://api.semanticscholar.org/CorpusID:942973).

Ron Radice, High Quality, Low Cost Software Inspections,
Paradoxicon Publishing (September 21, 2001)

Retrieved from "<https://en.wikipedia.org/w/index.php?title=Fagan_inspection&oldid=1360123315>"
