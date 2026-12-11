# EARS sentences and OpenSpec changes

## The sentence

Write one sentence with one `shall`, one named system, one observable response, ending in a period. The five forms:

| Form | Template | Use |
| --- | --- | --- |
| Ubiquitous | `The <system> shall <response>.` | Always true |
| Event | `When <trigger>, the <system> shall <response>.` | Happens at an instant |
| State | `While <state>, the <system> shall <response>.` | Holds over an interval |
| Optional feature | `Where <feature>, the <system> shall <response>.` | Only where a feature exists |
| Unwanted behaviour | `If <trigger>, then the <system> shall <response>.` | Faults, refusals, recovery |

Complex form: `While <state>, when <trigger>, the <system> shall <response>.` Put conditions before `shall`, never after it.

- Name the real component (`the escrow model`, `the CT scanner`), not `the system` or a pronoun.
- A second trigger, a failure case or a second obligation is a second requirement with its own id.
- Do not use `should`, `may`, `etc.`, `and/or`, `TBD`, or a sentence that starts with `After` or `Before`.
- Never invent a bound. The number comes from the owner or a cited source.

A good example, `mars-next/examples/token_escrow/requirements.json`:

```json
{
  "id": "ESC-001",
  "uid": "96e708c6-1190-4f00-b2f9-90f1dcf85f96",
  "statement": "The escrow model shall conserve one token across the sender, escrow and recipient accounts.",
  "statement_digest": "sha256-ears-utf8-v1:a51aa484d29771291ffc32d175fc77ee086401e95f761b2f2b5fe2c608f02053",
  "specification": "protocol.md#esc-001",
  "check": ["quint", "verify", "token_escrow.qnt", "--backend", "veil", "--main", "token_escrow", "--invariants", "inv_conserved"],
  "timeout": 150
}
```

## DrWatt 0.3.0: what it accepts

Check the engine first: `drwatt version` (there is no `--version`). Record its release and revision in any report.

### Manifest

`{"version": 1, "requirements": [ ... ]}`, no other top-level key, `version` the integer 1, a nonempty array, no duplicate JSON keys. Each record has exactly these keys:

| Key | Rule |
| --- | --- |
| `id` | `[A-Z][A-Z0-9]*(-[A-Z0-9]+)*`, unique (`V032-H-001` is valid; `t-001`, `T_001` are not). A label change keeps a native `uid` binding |
| `statement` | One sentence on one line, in an accepted form (below) |
| `specification` | `<path>.md#<fragment>`, path relative to the manifest directory and inside it |
| `check` | Nonempty array of nonempty strings (argv, no shell) |
| `timeout` | Seconds, finite, greater than 0 |
| `uid`, `statement_digest` | Optional for DrWatt but both or neither. Selûne requires both on new native records |

Any other key (`title`, for example) rejects the whole manifest. A record without `check` and `timeout` makes DrWatt reject the manifest, and then no DrWatt subcommand reads it.

### Sentences

Case-sensitive, one line, final period:

- `The <system> shall <response>.`
- `When <trigger>, the <system> shall <response>.`
- `While <state>, the <system> shall <response>.`
- `Where <feature>, the <system> shall <response>.`
- `If <trigger>, then the <system> shall <response>.`
- Complex: `Where <f>, while <s>, when <t>, the <system> shall <response>.` First keyword capitalized, later ones lowercase, in the order Where, While, When.

Rejected by `validate`: `SHALL`, `WHEN`, `The` after a comma, a subject without `the` (`Warden shall ...`), `If ..., the ...` without `then`, a missing comma or period, `should`, and `While ..., if ..., then ...` (make it an `If` sentence with the state in the trigger, or split it). `shall not` is accepted.

Accepted by `validate` but reported as defects by `ears --strict`: two `shall` (`compound`), two sentences (`multi-sentence`), a vague response with no bound (`untestable`), `shall be <participle>` (`passive`), a condition after the response (`trailing-condition`). Warnings: `The system` or `The user` as subject (`generic-system`), `shall be able to` (`capability`).

### Which repo manifests pass (DrWatt 0.3.0, revision 852be89, 2026-12-04)

| Manifest | `validate` |
| --- | --- |
| root `requirements.json` | passed (34 requirements) |
| `mars-next/examples/token_escrow/requirements.json` | passed (10 requirements) |
| every `openspec/changes/*/requirements.json` | failed: no `check`/`timeout`; behind that, `SHALL` and subjects without `the` |

So a new change manifest should use the accepted form; existing ones are an OPEN item (see SKILL.md). MARS reads only `id`, `uid`, `statement` and `statement_digest`, so both styles bind. Upstream OpenSpec prefers uppercase `SHALL` and only warns on lowercase.

## Identity

- `uid`: a lowercase UUIDv4, minted once (`cat /proc/sys/kernel/random/uuid`), never changed, never reused.
- `statement_digest`: computed, never typed:

```sh
printf 'drwatt:requirement-statement:v1\0%s' "$STATEMENT" | sha256sum
# prefix the hex with sha256-ears-utf8-v1:
```

  Test vector: `The gate shall reject the input.` gives `sha256-ears-utf8-v1:87cf81faf2e5d433f36208acc73b298ca0f3e38a65e635c3c9f138739f28a8f0`. The hash covers the exact UTF-8 bytes; case, punctuation, spaces and Unicode composition all count, JSON formatting does not.
- `drwatt validate` recomputes every stored digest and reports `statement digest mismatch: stored ...; computed ...`.
- On a manifest that validates, `drwatt --root DIR sets snapshot` prints each record's digest. For a record without a uid it proposes a new random uid on each run: take it once and write it.
- Any byte change in the sentence changes the digest and stales every MARS row that covers the uid.

### Legacy manifests

The root `requirements.json` has no `uid` or digest. Do not edit it for MARS. A pinned companion supplies identities:

```text
source drwatt "../../requirements.json" identities "spec/identities.json" sha256 "<64-hex>"
```

Each companion record has exactly `{id, uid, statement_digest}`; every manifest id appears once. A label change needs a companion update. Example: `mars-next/examples/selune_commit_queue/identities.json`.

## The change folder

`openspec/changes/<change>/`:

- `proposal.md`: `## Why`, then a scope table (capability, EARS id range, delivery) or `## What changes` and `## Impact`, then non-goals and milestones.
- `design.md`: architecture decisions and the L0-L3 evidence ceiling each requirement can reach.
- `tasks.md`: checkboxes, each naming its requirement id and anchor. Do not tick a lint or check task without the command and its count.
- `requirements.json`: the manifest above.
- `specs/<cap>/spec.md`: the requirements, below.
- `obligations.mars`: the MARS ledger for the change, at the change root (the interop spec's `openspec/specs/<cap>/` layout is not used in this repo).

## spec.md

```markdown
# Wycheproof fast rejection

## ADDED Requirements

### Requirement: V032-H-009 Compound-invalid error precedence

When a wire verification input violates multiple checks, Silverfire SHALL return the typed error and C ABI status of the first failing check in the digest-pinned precedence matrix.

#### Scenario: Acceptance

- **GIVEN** a matrix at receipts/verification-precedence-v032.json derived from the current public typed and C ABI results
- **WHEN** the candidate verifies compound-invalid fixtures for every API, target and profile row
- **THEN** each first failure and C ABI result matches the pinned baseline

#### Scenario: Negative control

- **GIVEN** a fixture whose key and signature both fail and an implementation that changes their precedence
- **WHEN** the candidate result is compared with the matrix
- **THEN** the changed result blocks the patch release
```

Adapted from `openspec/changes/selune-v032-hardening/specs/wycheproof-fast-reject/spec.md`; the repo's headings were moved to this colon-first form on 2026-12-04. The sentence keeps that change's existing style (`Silverfire SHALL`); in a new change write the DrWatt form, for example `When a wire verification input violates multiple checks, the Silverfire verifier shall return ...`.

- The paragraph after the heading is the manifest `statement`, byte for byte: no added backticks or markup.
- Each requirement has an acceptance scenario and a negative-control scenario, each with GIVEN, WHEN and THEN. A scenario exercises the requirement; it does not restate it.
- An optional `Evidence ceiling L<n>.` line states the highest level the change can reach.

### Anchors

DrWatt slug: the heading text lowercased, every character outside `a-z`, `0-9`, space and `-` deleted, each run of spaces turned into one `-`.

- `### Requirement: V032-H-001 Exact disassembly symbol identity` gives `requirement-v032-h-001-exact-disassembly-symbol-identity`. Moving the colon (`Requirement V032-H-001:` against `Requirement: V032-H-001`) does not change the slug.
- Accented letters, `_`, `.`, `:`, `&` and backticks are deleted, not replaced (`Selûne` gives `selne`). The native MARS slugger treats `_` differently, so avoid it in titles.
- Only ATX headings outside code fences count.
- Two headings with one slug pass `validate` but fail `specs snapshot` (`ambiguous specification heading`). Keep slugs unique per file.
- `drwatt specs snapshot` prints a fingerprint per id over the reference and its section; with a reviewed `spec-links.json`, `specs compare` catches a changed scenario under an unchanged sentence.

### Deltas

The repo uses `## ADDED Requirements` only. A changed sentence is a new id unless a ruling authorizes `MODIFIED`. The full delta rules (`MODIFIED` carries the complete replacement with its scenarios, `REMOVED` carries a reason, `RENAMED` uses old to new, and the paired `obligations.delta.mars` with `authorized-by`) are in `mars-next/spec/DRWATT-OPENSPEC-INTEROP.md`.

## Linting

DrWatt subcommands that only read: `version`, `validate`, `ears`, `sets snapshot`, `specs snapshot`, `catalog`, `deps`, `upgrade` (without `--apply`). `check`, `verify`, `next`, `init`, `setup --apply`, `cr add` and `trace accept` write state; run them only when the task says so.

| Command | Establishes | Exit |
| --- | --- | --- |
| `drwatt --root DIR validate` | Shape, sentence form, anchors, digests. Runs no check | 0 passed; 2 rejected (first error only) |
| `drwatt --root DIR ears --strict` | Lint of a manifest that already validates | 1 on any defect; warnings do not fail |
| factory EARS linter, `--manifest --drwatt requirements.json` | Lint of any manifest, with a `drwatt-form` defect for each sentence DrWatt would reject | 1 on any defect; `--strict` also fails on warnings |
| factory EARS linter, `--openspec --require-ids specs/<cap>/spec.md` | Lint of the sentences under `### Requirement: <ID> <Title>` | 1 on any defect or on "no requirements found" |
| `drwatt --root DIR upgrade` | Compatibility report only | 0 even when it reports `unsupported`: read the Status lines |
| `./bin/selune mars check <ledger> --fresh` | The ledger's EARS digests match the manifest | see the gates reference |

The factory EARS linter is `skills/ears/scripts/ears_lint.py` in the software-factory repository (the same code as DrWatt's `drwatt_ears.py`). Run it on one `spec.md` at a time with `--require-ids`, and compare the count with the manifest length.

- A linter that reports zero requirements, exits 2 or prints `unsupported` gives `failed`, `tool-error` or `unsupported`. It is never `passed`.
- A `validate` or lint result is never an acceptance result: the `check` commands stay NEEDS-RUN until `drwatt verify` runs them on this tree.
- A matching digest and full coverage give no evidence credit.

## Sync check before review

For every changed id: one manifest record, one parsed heading, the anchor resolves, the first paragraph under the heading equals the `statement` byte for byte, and one or more MARS `covers` lines carry the current `uid` and digest.
