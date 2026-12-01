# Paul R. Halmos Primary Exposition & Style Corpus

This directory holds a curated, clean UTF-8 reference corpus of Paul R. Halmos's writings on mathematical exposition, lecturing, problem-solving pedagogy, style, and mathematical craft, assembled for non-commercial scholarly study and style modeling inside `skills/halmos/`.

## Provenance & Fair-Use Study Notice

- All texts were collected on `2026-12-01` solely from openly accessible public academic mirrors, university archives (University of St Andrews MacTutor History of Mathematics Archive, University of Washington, Columbia University, Whitman College HathiTrust public-domain scan, University of Waterloo CS Club), official publisher previews, Wikimedia projects, and documentary archives.
- No paywalls, authentication gates, or anti-bot challenges were bypassed.
- Raw binary PDFs are intentionally omitted; each Markdown file preserves clean UTF-8 text with YAML frontmatter recording exact upstream URL(s), capture date, fetch method (`scrapling extract get --ai-targeted` for HTML; `curl -sL` + `pdftotext` for open PDFs), and bibliographic provenance.
- Copyright in individual essays and books remains with their respective rights holders (estate of Paul R. Halmos, American Mathematical Society, Mathematical Association of America, Springer-Verlag, etc.); these extracts are retained strictly for non-commercial scholarly analysis of mathematical style and pedagogy.

## Corpus Inventory

| File | Scope & Contents | Words | Bytes | Primary Source URL(s) |
|---|---|---:|---:|---|
| [`how-to-write-mathematics-1970.md`](how-to-write-mathematics-1970.md) | **Full text** (Sections 1–21 + References) of *How to Write Mathematics* (*L'Enseignement Mathématique* 16 (1970), 123–152; AMS 1973) | 13,372 | 77,637 | `https://faculty.washington.edu/heagerty/Courses/b572/public/HalmosHowToWrite.pdf`, `https://www.scott-nelson.net/readings/Halmos1973.pdf` |
| [`how-to-talk-mathematics-1974.md`](how-to-talk-mathematics-1974.md) | **Full text** of *How to Talk Mathematics* (*Notices of the AMS* 21(3):155–158, 1974) | 3,810 | 21,968 | `https://faculty.washington.edu/heagerty/Courses/b572/public/HalmosHowToTalk.pdf` |
| [`mathematics-as-a-creative-art-1968.md`](mathematics-as-a-creative-art-1968.md) | **Full text** of *Mathematics as a Creative Art* (*American Scientist* 56(4):375–389, 1968; Royal Society of Edinburgh Year Book 1973 lecture text) | 3,511 | 21,357 | `https://mathshistory.st-andrews.ac.uk/Extras/Creative_art/` |
| [`applied-mathematics-is-bad-mathematics-1981.md`](applied-mathematics-is-bad-mathematics-1981.md) | **Full text** of *Applied Mathematics Is Bad Mathematics* (*Mathematics Tomorrow*, ed. L. A. Steen, Springer-Verlag, 1981, pp. 9–20) | 5,160 | 31,703 | `https://rainbow.ldeo.columbia.edu/~alexeyk/ICOADS/Papers/Halmos1981.pdf` |
| [`does-mathematics-have-elements-1981.md`](does-mathematics-have-elements-1981.md) | **Full text** of *Does Mathematics Have Elements?* (*Bull. Austral. Math. Soc.* 25(2):161–175, 1982; delivered 1981) | 5,268 | 31,657 | `https://marktomforde.com/academic/miscellaneous/images/Elements-Halmos.pdf` |
| [`popular-papers-and-moore-method.md`](popular-papers-and-moore-method.md) | **Verbatim extracts** from 15 expository/pedagogical papers (incl. *The Heart of Mathematics* 1980, *The Problem of Learning to Teach* 1975, *What is Teaching?* 1994, *Four Panel Talks on Publishing* 1975, *The Thrills of Abstraction* 1982, *Pure Thought Is Better Yet* 1985, *The Legend of John von Neumann* 1973) + Halmos on the **Moore Method** (*I Want to Be a Mathematician*, 1985) | 4,984 | 29,017 | `https://mathshistory.st-andrews.ac.uk/Extras/Halmos_popular_papers/`, `https://mathshistory.st-andrews.ac.uk/Extras/Halmos_Moore_method/` |
| [`book-prefaces-and-exposition.md`](book-prefaces-and-exposition.md) | **Full prefaces** to *Finite-Dimensional Vector Spaces* (1942), *Naive Set Theory* (1960), and *A Hilbert Space Problem Book* (1967/1982); preface/introduction extracts from 6 additional Halmos books (1950–1987); curated contemporary peer reviews of Halmos's expository style | 6,675 | 40,924 | `https://api.pageplace.de/preview/DT0400.9781400882236_A27168919/preview-9781400882236_A27168919.pdf`, `http://people.whitman.edu/~guichard/260/halmos__naive_set_theory.pdf`, `https://csclub.uwaterloo.ca/~pbarfuss/Paul%20R.%20Halmos%20-%20A%20Hilbert%20Space%20Problem%20Book%20(1982)%20%5B978-1-4684-9330-6%5D.pdf`, `https://mathshistory.st-andrews.ac.uk/Extras/Halmos_books/`, `https://mathshistory.st-andrews.ac.uk/Extras/Halmos_Set_Theory/` |
| [`biography-interviews-and-quotations.md`](biography-interviews-and-quotations.md) | MacTutor biography, honours & bibliography (including Donald J. Albers interviews *Maverick Mathologist* 1982 & *In Touch with God* 2004), MacTutor quotations, Wikiquote *I Want to Be a Mathematician* quotations, 1999 Zala Films conversation context (J. Ewing, P. Renz, G. Csicsery), and Wikipedia summary & complete book list | 8,300 | 52,063 | `https://mathshistory.st-andrews.ac.uk/Biographies/Halmos/`, `https://mathshistory.st-andrews.ac.uk/Biographies/Halmos/quotations/`, `https://en.wikiquote.org/wiki/Paul_Halmos`, `https://www.zalafilms.com/films/halmossynopsis.html`, `https://en.wikipedia.org/wiki/Paul_Halmos` |

- **Primary Corpus Subtotal (8 content files):** `51,080` words (`306,326` bytes / `299.1 KiB`).

## Verification

Every Markdown file in this directory is integrity-hashed in [`MANIFEST.sha256`](MANIFEST.sha256). Verify from this directory with:

```bash
sha256sum -c MANIFEST.sha256
```
