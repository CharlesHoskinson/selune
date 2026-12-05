# Official Diátaxis Documentation Corpus & Editorial Rubric

Local archival mirror of the complete official English documentation of the **Diátaxis** technical documentation framework (`https://diataxis.fr/`), together with an actionable editorial rubric (`DIATAXIS-RUBRIC.md`) for authoring and auditing the Silverfire Developer Manual.

## Attribution & License

- **Framework Author:** Daniele Procida (`https://diataxis.fr/`, source repository: `https://github.com/evildmp/diataxis-documentation-framework`)
- **Upstream License:** Creative Commons Attribution-ShareAlike 4.0 International Public License (CC BY-SA 4.0), as stated on `https://diataxis.fr/translation/`
- **Capture Date:** 2026-12-02 (UTC)
- **Crawl Policy & Completeness:** `https://diataxis.fr/robots.txt` allows all paths (`Disallow:` empty). All 18 English documentation pages listed in Sphinx `searchindex.js` and discovered by exhaustive internal link traversal were captured cleanly (`article[role="main"]`, stripped of site chrome and headerlink anchors, with relative URLs resolved to canonical `https://diataxis.fr/` URLs). Five historical URLs from earlier documentation editions (`/complex-hierarchies/`, `/needs/`, `/workshops/`, `/adoption/`, `/faq/`) were probed and confirmed HTTP 404 on the current site. The Polish translation tree (`/pl/`) was excluded to keep this mirror strictly English-canonical.

## Directory Layout

- [`DIATAXIS-RUBRIC.md`](DIATAXIS-RUBRIC.md) — Verifiable Diátaxis editorial checklist (Compass decision matrix, quadrant rules, anti-collapse rules, functional vs. deep quality gates, organic workflow rules, and page-level audit worksheet).
- [`sources/`](sources/) — 18 authoritative Markdown source pages (`18,086` file words via `wc -w`, `1,916` lines, `114,628` bytes).
- [`sources/MANIFEST.sha256`](sources/MANIFEST.sha256) — Deterministic SHA-256 manifest pinning every captured `.md` source file.

Verify source integrity at any time:

```bash
cd docs/diataxis-framework/sources && sha256sum -c MANIFEST.sha256
```

## Complete Page Index (18 / 18 Official English Pages)

Word counts below are exact file word counts (`wc -w`, including the 3-line source header).

### Overview & Primer

| File | Official URL | Words | Summary |
| --- | --- | ---: | --- |
| [`sources/index.md`](sources/index.md) | `https://diataxis.fr/` | 431 | Framework homepage: defines Diátaxis (*dia* + *taxis*), introduces the four needs and four corresponding documentation forms, site contents map, and practitioner adoption quotes. |
| [`sources/start-here.md`](sources/start-here.md) | `https://diataxis.fr/start-here/` | 1,386 | Five-minute pragmatic primer covering the four kinds of documentation, the Diátaxis map, the Diátaxis compass truth table, and the 4-step iterative workflow. |

### Applying Diátaxis (Practice & Craft)

| File | Official URL | Words | Summary |
| --- | --- | ---: | --- |
| [`sources/application.md`](sources/application.md) | `https://diataxis.fr/application/` | 264 | Section guide for putting Diátaxis into practice immediately through small iterations before reading the full theory. |
| [`sources/tutorials.md`](sources/tutorials.md) | `https://diataxis.fr/tutorials/` | 2,749 | Authoritative specification of learning-oriented tutorials: teacher obligations, anti-pedagogical temptations, ten pedagogical principles, prescribed language patterns, and the cooking-with-a-child analogy. |
| [`sources/how-to-guides.md`](sources/how-to-guides.md) | `https://diataxis.fr/how-to-guides/` | 1,850 | Authoritative specification of goal-oriented how-to guides: user-problem focus over machinery motions, handling real-world complexity and branching, flow, strict title naming, language patterns, and the recipe analogy. |
| [`sources/reference.md`](sources/reference.md) | `https://diataxis.fr/reference/` | 915 | Authoritative specification of information-oriented reference guides: austere neutral description, standard patterns, mirroring the structure of the machinery, bounded examples, language patterns, and the food-packet analogy. |
| [`sources/explanation.md`](sources/explanation.md) | `https://diataxis.fr/explanation/` | 1,188 | Authoritative specification of understanding-oriented explanation: reflection away from active work, making connections, providing context and *why*, admitting perspective and alternatives, bounding scope, language patterns, and Harold McGee's *On Food and Cooking* analogy. |
| [`sources/compass.md`](sources/compass.md) | `https://diataxis.fr/compass/` | 421 | The Diátaxis compass: two-axis decision table (`action/cognition` × `acquisition/application`) for resolving ambiguous classification at both document and sentence level. |
| [`sources/how-to-use-diataxis.md`](sources/how-to-use-diataxis.md) | `https://diataxis.fr/how-to-use-diataxis/` | 1,183 | Documentation execution workflow: guide vs. rigid plan, avoiding empty quadrant skeletons, working one small step at a time, organic inside-out growth, and the "complete, not finished" principle. |

### Understanding Diátaxis (Theory & Boundaries)

| File | Official URL | Words | Summary |
| --- | --- | ---: | --- |
| [`sources/theory.md`](sources/theory.md) | `https://diataxis.fr/theory/` | 206 | Section guide framing Diátaxis as a rigorous theoretical foundation rather than a collection of ad-hoc heuristics. |
| [`sources/foundations.md`](sources/foundations.md) | `https://diataxis.fr/foundations/` | 716 | Theoretical derivation of why there are strictly four documentation types from the two orthogonal dimensions of craft (`action/cognition` and `acquisition/application`). |
| [`sources/map.md`](sources/map.md) | `https://diataxis.fr/map/` | 965 | Two-dimensional conceptual map, full comparative properties table across all four quadrants, adjacent-quadrant affinities, partial vs. total structural collapse, and the practitioner's cycle around the map. |
| [`sources/quality.md`](sources/quality.md) | `https://diataxis.fr/quality/` | 1,782 | Theory of documentation quality distinguishing objective, independent *functional quality* from subjective, interdependent *deep quality*, and clarifying what Diátaxis exposes vs. enables vs. cannot supply alone. |
| [`sources/tutorials-how-to.md`](sources/tutorials-how-to.md) | `https://diataxis.fr/tutorials-how-to/` | 2,356 | Deep comparative analysis of the most common conflation in technical writing, contrasting medical-school suturing lessons (study) with clinical appendectomy manuals (work), and debunking the basic-vs.-advanced myth. |
| [`sources/reference-explanation.md`](sources/reference-explanation.md) | `https://diataxis.fr/reference-explanation/` | 575 | Boundary analysis between reference and explanation: rules of thumb, why illustrative examples in reference tend to bleed into explanation, and the work-vs.-study test. |

### Colophon, Translation & Updates

| File | Official URL | Words | Summary |
| --- | --- | ---: | --- |
| [`sources/colophon.md`](sources/colophon.md) | `https://diataxis.fr/colophon/` | 354 | Authorship, history from Divio (2014–2021) through the Software Sustainability Institute Fellowship (2021), citation metadata (`CITATION.cff`), and Sphinx/Furo site details. |
| [`sources/translation.md`](sources/translation.md) | `https://diataxis.fr/translation/` | 687 | Translation guide via Transifex, preservation of Sphinx references and placeholders, idiomatic translation principles, and CC BY-SA 4.0 licensing notice. |
| [`sources/news.md`](sources/news.md) | `https://diataxis.fr/news/` | 58 | Site announcements covering the Atom feed (`atom.xml`) and the Polish translation. |

**Total:** 18 files · 18,086 words (`wc -w`) · 1,916 lines · 114,628 bytes.
