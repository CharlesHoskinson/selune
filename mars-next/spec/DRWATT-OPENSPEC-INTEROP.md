# DrWatt and OpenSpec interoperability

MARS binds a formal row to an exact revision of a source statement. A reviewer can change the statement, inspect the affected rows, and verify the amended module before accepting it. This specification defines the source identity, review records, and compiler outputs used in that process.

## Bind an EARS requirement

Declare the DrWatt manifest in the module that contains the covering row. Resolve each relative path from that module's directory. Bind each DrWatt requirement through its lowercase UUIDv4 `uid` and its complete `statement_digest`. Use the human-readable `id` as the display label. A label change preserves a native UUID binding.

The following binding uses the exact EARS statement “If a sample has a missing key, then the catalog shall reject the sample.”

```text
mars 1.0
module Catalog version 1.0.0
source drwatt "requirements.json"

requirement MissingKey:
  status open
  subject key : `Option Nat`
  WHERE missing : `key = none`
  THE `catalog` SHALL REFUSE "a sample with a missing key"
  covers "18018f72-7194-4af9-b585-0756d8eb3e2c" digest "sha256-ears-utf8-v1:e4c241bde322a6534762d775ff12c88d23c10d85b446099c1bf65a40b37feddb"
end
```

Read the `statement` value after decoding JSON. Hash the following concatenation with SHA-256, then prefix the lowercase hexadecimal result with `sha256-ears-utf8-v1:`.

1. The ASCII bytes of `drwatt:requirement-statement:v1`.
2. One zero byte.
3. The exact UTF-8 bytes of the statement.

Preserve casing, spaces, punctuation, and Unicode composition. Whitespace used to format the JSON document has no effect. The digest in the example is a test vector.

Read the source as DrWatt manifest version 1 with a `requirements` array. Resolve the UID uniquely across the module's declared sources. Reject duplicate object keys, duplicate identities, duplicate source labels within one manifest, unsupported digests, and unresolvable bindings. A source record supplies the standard DrWatt statement, specification, check, and timeout alongside its identity. MARS reads source data. DrWatt owns the manifest checks.

Compare the computed digest with both the manifest digest and the covering row's digest. Any difference yields `stale-source` for every covering row. This rule also catches statement changes while the manifest retains its old digest. After a review of the changed source and proposition, update the source and each accepted binding. A command that checks coverage must leave those pins intact. With a stale binding, `emit-graph` and `status` return nonzero and retain the affected rows in their output. A delta can repair stale source bindings. Its resulting module must pass the full candidate check.

A read-only legacy manifest can obtain identities from a pinned companion.

```text
source drwatt "../../../requirements.json" identities "identities.json" sha256 "<64 lowercase hex digits>"
```

The companion contains `{"version":1,"requirements":[{"id":"…","uid":"…","statement_digest":"…"}]}`. Join its records to the actual source manifest by the legacy label. Require a unique, complete join, validate the companion hash, and compute each digest from the actual source statement. Reject conflicting native identities. A change to a legacy label requires an explicit update to the companion. Native DrWatt manifests carry their own identity data.

Markdown sources use `source markdown "spec.md" ids CAT-001, CAT-010{A,B}` and `covers CAT-010A`. Resolve complete identifiers. An absent selected identifier is a source error. A selected source requirement without a covering row is a coverage gap. Several rows may cover one requirement, and a row may have several `covers` fields.

### Translate the EARS sentence

The translator or author must apply the following mapping. Select the row from the meaning of the response. DrWatt's pattern classifier supplies the clause structure. A conditional response can require recovery, refusal, or acceptance.

| EARS form | MARS binding | Obligation |
| --- | --- | --- |
| The component shall establish a property. | `PROVE` | State the property over the declared subject. |
| When an event occurs, the component shall produce a result. | `PROVE` | Bind the event and pre-state. Prove the result in the specified transition. |
| While a condition holds, or where a feature exists, the component shall maintain a property. | `PROVE` | Preserve the state or feature condition as a typed premise. Keep each condition in a compound form. |
| If a trigger occurs, then the component shall refuse an input. | `REFUSE` | Define the acceptance predicate. Prove its negation on the refusal domain. |
| The component shall not perform an action. | `REFUSE` | Exclude the prohibited behavior for every subject. An unconditional prohibition needs no `WHERE` premise. |
| The component shall accept the input under stated conditions. | `ACCEPT` | Prove acceptance on the permitted domain. An exact refusal set requires `REFUSE … ONLY` and its complementary case. |
| If a trigger occurs, then the component shall recover or report a value. | `PROVE` | Preserve the trigger. State the positive recovery or reporting result. |
| The source requires a run record, trace, or measurement. | `evidence` | Link the record to the covered source revision. Give measured results a receipt and tree. |

A requirement that the implementation *writes* an audit record still specifies behavior. Use `PROVE` for that requirement. An observed record can support it as separate evidence. Validate DrWatt's accepted sentence forms with `drwatt --root PROJECT validate` and lint them with `drwatt --root PROJECT ears --strict`.

### Read closure from the graph

Use the graph's computed `status` and `scope` when a DrWatt check asks whether a requirement is discharged. Preserve the proof's assumptions and trust budget in the report. The same UID can have separate model and implementation obligations.

| Graph status | Meaning for a source consumer |
| --- | --- |
| `open` | Formalization remains open. |
| `owed` | A typed obligation awaits a successful proof audit. |
| `blocked` | Work has a declared blocker. |
| `stale-source` | The reviewer must reconcile the row with the current EARS revision. |
| `model-proved` | A fresh, kernel-audited proof discharges the named model proposition within its declared trust budget. |
| `implementation-proved` | A fresh, kernel-audited proof discharges the implementation proposition. A refinement claim includes the specified link to the model. |
| `evidence` | A supporting record exists. A consumer can report “tested” only for a relevant measured run with valid provenance. |
| `assumed` | The claim relies on a declared assumption. |
| `refuted` | The corresponding claim has a refutation. |
| `recorded` | The graph contains a declaration, such as a policy or a constants catalog. |

“Discharged” requires the proved state at the requested scope. Owed, stale, and unexamined rows have no proof credit. A bounded result retains its search mode and bounds. A consumer that needs unconditional closure must inspect the assumptions and typed dependencies of the proved row.

Run `mars1 status MODULE --json --audit` to compute proof credits and aggregate by priority and scope. A structural report leaves unaudited proof bindings owed. Count release obligations among requirement rows. Every `MUST` requires discharge. A `SHOULD` requires discharge or a recorded waiver. An outstanding `MAY` remains visible and contributes zero to the release denominator. A waiver permits release under its stated policy and leaves the proof status intact.

## Apply an OpenSpec change

In Silverfire v1.0.0, place the canonical obligation ledger at the change root `openspec/changes/<change>/obligations.mars` next to `openspec/changes/<change>/requirements.json`.

Keep the same `ADDED`, `MODIFIED`, `REMOVED`, and `RENAMED` operations aligned with the OpenSpec change. OpenSpec reads the Markdown companion. MARS reads the formal companion.

The earlier per-capability paths `openspec/specs/<capability>/obligations.mars` and `openspec/changes/<change>/specs/<capability>/obligations.delta.mars` are superseded legacy layouts and are rejected by the Silverfire v1.0.0 spec gate (`Q14-23`..`Q14-27`). Do not place obligation ledgers under `openspec/specs/` or emit `obligations.delta.mars` files.

Start a formal delta with `mars 1.0` and `delta MODULE:`. Give each operation its own section heading on a line. Include each used section once and give it at least one entry. Close the delta with `end`. A change can contain any nonempty subset of these sections.

| Section | Payload | Result |
| --- | --- | --- |
| `ADDED` | One or more complete row blocks. | Insert each previously unused local ID. |
| `MODIFIED` | Complete replacement blocks with existing local IDs. | Replace all fields of each indicated row. |
| `REMOVED` | `OLD successor EXISTING` or `OLD reason "text"`. | Remove the identified row. Validate each successor in the resulting module. Require nonblank reasons. |
| `RENAMED` | `OLD to NEW`. | Rename the identified row. The unused new ID is its successor. |

Use a row at most once in a delta. Explicitly update incoming typed references in the same delta. Never rewrite unrelated prose, import aliases, or text inside Lean terms during a rename. The resulting graph must resolve every typed reference.

Register each authorizing ruling in the base module using `ruling ID from "path" sha256 "hex"`. Associate it with a modified row by placing `authorized-by ID sha256 "hex"` directly after that replacement block. A change to the `THE` field, including its addition, removal, or change between prose and a term, requires an authorization. The ruling ID and hash must match the base declaration. Read the ruling file and recompute its hash even during an ordinary apply. A reviewer checks the ruling's scope against the proposed change. A hash establishes which ruling text the reviewer must inspect.

The example below shows the placement of the ruling after the row. Replace the digest placeholder with the registered hash when preparing a delta.

```text
mars 1.0
delta Catalog:
MODIFIED
requirement MissingKey:
  status open
  subject key : `Option Nat`
  WHERE missing : `key = none`
  THE `catalog` SHALL REFUSE "a sample with a missing primary key"
  covers "18018f72-7194-4af9-b585-0756d8eb3e2c" digest "sha256-ears-utf8-v1:e4c241bde322a6534762d775ff12c88d23c10d85b446099c1bf65a40b37feddb"
end
authorized-by D1 sha256 "<registered ruling digest>"
end
```

Run `mars1 apply BASE DELTA`. Apply all operations in memory, resolve paths against the base directory, and run the module checks on the candidate. On success, write the candidate module to standard output. On failure, return a nonzero exit code and keep the base file intact. Redirect successful output to a separate file for review.

Run `mars1 diff BASE CANDIDATE` for a field-level comparison of the two modules' rows. Match by local ID. Report additions, removals, and before/after values for changed fields. When only the two snapshots exist, a renamed row appears as a removal and an addition. The authored delta preserves the explicit successor.

## Bind run records and check freshness

A measured evidence row requires `label measured` and `receipt "path" sha256 "digest" tree "oid"`. The digest is the SHA-256 of the exact receipt bytes. The tree is a full lowercase Git tree object ID, 40 or 64 hexadecimal digits. The receipt identifies the tree on exactly one line of the form `TREE <oid>`. Require the same tree in both places. A trace, a URL, or a successful process exit does not supply the missing receipt. Use `design` for planned work or `historical` for an observation without the required replay provenance.

Use `pin REPO "commit"` once per row for its governing revision. Use a separate `also-read REPO "commit"` for each additional revision consulted. Supply full lowercase Git object IDs. A commit identifies a revision. The receipt's tree identifies the content used by its run.

Run `mars1 check MODULE --fresh` before consuming a gate or proof. Read each bound input again from disk. Verify MARS and Lean imports, rulings, identity companions, Quint files and IR, proof files, constants sources, ITF artifacts, and measured receipts against their declared pins. For DrWatt records, recompute the statement digest. Missing files and mismatches invalidate dependent claims. A fresh digest establishes byte equality. The proof audit establishes the proposition proved by those bytes.

Use `@row(ID)` for an explicit row reference in prose. Use `@ruling(ID)` for an explicit ruling reference. Resolve these against the declaring module and its imports. Unknown targets fail the check. An unmarked identifier in free prose remains ordinary text. A line number can locate a diagnostic. A reviewed row is identified by its ID and hash.

## Consume machine outputs

The three schemas use JSON Schema Draft 2020-12. Each schema has a local definition set and requires no network access for validation. Reject duplicate JSON keys before schema validation. Read typed relations from the compiler graph when implementing a guard.

### Resolved graph

`mars1 emit-graph MODULE` emits one document that conforms to [the graph schema](../schemas/mars-graph.v1.schema.json). The root names the entry module and its version. Each import records its alias, resolved module name, path, and SHA-256. Row IDs are relative to the entry module. Imported rows retain their qualified IDs.

Look up ruling edges in `rulings` by qualified ID to obtain the ruling path and hash. Look up source revisions in `sources` by the source module and UID. Each entry includes the display label, current digest, and path relative to the defining module. The source module is the full import alias prefix without a trailing dot. The entry module uses the empty prefix.

Each row carries its kind, title, local ID, priority, scope, computed status, and defining module hash. Each field maps to an array of occurrences. Each occurrence is an array of decoded strings in lexical order, including punctuation tokens. The array retains the order of repeated clauses. `the_form` distinguishes requirement propositions (`term`) from quoted objects (`prose`). Other rows and requirements without a `THE` use JSON null.

Read `edges` as directed triples with `from`, `kind`, and `to`. The edge kind identifies the destination's namespace, including ruling references. Use `uses` for resolved typed composition. Read `covers` as objects with `uid` and `digest`. A Markdown binding uses its label and JSON null. A DrWatt binding uses its UUID and full versioned digest.

Compute the portable row hash as follows.

1. Make an object with `kind`, `id`, `title`, `fields`, and `the_form`.
2. Set `id` to the local ID. Use an empty string when the title is absent.
3. Serialize with Python-compatible `json.dumps(obj, sort_keys=True, ensure_ascii=False, separators=(",", ":"))`.
4. Hash the UTF-8 result with SHA-256. Emit 64 lowercase hexadecimal digits.

Omit the final newline from the hash input. This encoding ignores external field indentation, comments, and field-key order. It preserves token content and the order of repeated fields. The `MissingKey` row in the first example has row hash `aff3d32eae5310af04626b690d541700d2b2f5f76956e0cba8ac1bfaa13456b9`. The separate `module_sha256` binds the exact defining module bytes, including its import pins.

### Review sidecar

Store each review in a separate JSON file under `gates/` adjacent to the entry module. Use `--gates DIRECTORY` to select another directory. The review identifies one qualified graph row. Validate the document against [the gate-sidecar schema](../schemas/mars-gate-sidecar.v1.schema.json).

| Field | Value |
| --- | --- |
| `schema_version` | Integer 1. |
| `module`, `row` | Entry module name and qualified graph row ID. |
| `row_hash`, `module_sha256` | Canonical row hash and SHA-256 of its defining module's bytes at review time. |
| `seat`, `family` | Reviewer seat and reviewer family as nonblank strings. |
| `verdict` | The reviewer's `PASS`, `FAIL`, or `ABSTAIN`. |

Recompute the row and module hashes when consuming a sidecar. A missing target or a mismatched pin yields `STALE`. Read the computed `freshness` from `status --json` under `gates`. Preserve the original verdict on disk. The consumer must also require fresh dependencies before crediting a verdict. A matching review record supplies a human or tool review result. It cannot discharge a theorem. An imported row uses the hash of the module where the row is defined.

### Diagnostics

`mars1 check MODULE --format json` emits one document that conforms to [the diagnostic schema](../schemas/mars-diagnostic.v1.schema.json). A successful check has `ok: true` and can include warnings. A failed check has `ok: false` and at least one error. Each diagnostic carries a stable rule code, severity, file, line, column, block ID, message, and fix hint. Use JSON null for `block` outside a known block. Text locations use `file:line:col`, with one-based line and column numbers. Use the code for automation and the message and hint for the reviewer.

On a successful `check --exercise --format json`, the optional `exercise` object reports exploration results by qualified Quint row ID. Each result records its mode, bounds, witness, constraints, compiled IR hash, and observed invariant outcomes. A matrix cell identifies the invariant and mutant and records `holds` or `violated`. JSON null in the mutant field denotes the original model. These results have evidence scope.

When an exercise replays ITF evidence, its response adds a top-level `replays` object alongside `exercise`. Each key is a qualified evidence row ID. Each entry records the number of states and SHA-256 of the exact trace bytes. A refutation produces one entry. A conformance run produces an entry for each successful trace, in pathname order. Bind its named adapter with `--adapter NAME=PATH`. After model replay succeeds, the compiler runs that executable with the trace path as its sole argument in the evidence module's directory. An exercise with no replayed evidence omits `replays`.

This response fragment shows the replay field for a two-state trace.

```json
{
  "replays": {
    "TraceReview": [
      {"states": 2, "sha256": "eebabba6f89f3be7937f27d8d5b29f079074e9d7e037e26ebff5011bfd2090a7"}
    ]
  }
}
```
