# Warden Check Catalog & False-Positive Guardrails

Warden evaluates six deterministic check families implemented in pure MoonBit (`libs/warden/checks.mbt`, tested across `native`, `js`, `wasm`, and `wasm-gc`). Every check emits typed findings with stable `WD-*` identifiers, exact evidence strings, and actionable remediations.

---

## 1. Six Check Families & Severity Thresholds

| Code | Family | Severity | Trigger Condition | Default Threshold |
|---|---|---|---|---|
| `WD-PY-001` | Zero-Python Hygiene | `HIGH` | Any `.py` file outside ignored build or vendor paths | `0` allowed |
| `WD-ATTR-001` | Attribution Leaks | `CRITICAL` | Automated co-author trailer carrying bot or tool identity | `0` allowed |
| `WD-ATTR-002` | Attribution Leaks | `HIGH` | Standalone word-boundary model or vendor attribution token in deliverable files | `0` allowed |
| `WD-MARS-001` | MARS `code_pin` Integrity | `HIGH` | File path referenced by a MARS `code_pin` does not exist on disk | `0` missing |
| `WD-MARS-002` | MARS `code_pin` Integrity | `HIGH` | Live pure-MoonBit SHA-256 differs from pinned `code_pin` digest | `0` stale |
| `WD-MARS-003` | MARS Vacuity Controls | `HIGH` | MARS ledger defines requirements (`> 0`) with zero `drop` negative controls | `drop >= 1` |
| `WD-DRIFT-001` | Formal Mirror Drift | `HIGH` | Implementation source mtime is newer than its mirrored `proofs/` kernel | `src <= mirror` |
| `WD-MBTI-001` | Interface Staleness | `MEDIUM` | Library `.mbt` source mtime is newer than `pkg.generated.mbti` | `src <= mbti` |
| `WD-STALE-001` | Interface Staleness | `MEDIUM` | Expected derived `.mbti` or proof mirror file is absent | Must exist |
| `WD-HOST-STOP` | Host Safety | `CRITICAL` | Disk-governor flag `/run/user/1000/disk-governor/STOP` is present | Must be absent |
| `WD-HOST-SCRATCH` | Host Safety | `HIGH` | RAM scratch `/mnt/ai-scratch` utilization meets or exceeds safety cap | `< 80%` |
| `WD-HOST-TMP` | Host Safety | `MEDIUM` | Host `/tmp` usage exceeds unified RAM/GPU ceiling | `<= 1024 MiB` |
| `WD-HOST-SHM` | Host Safety | `MEDIUM` | Host `/dev/shm` usage exceeds unified RAM/GPU ceiling | `<= 1024 MiB` |
| `WD-HOST-WT` | Host Safety | `MEDIUM` | Repository git worktree count exceeds fleet hygiene ceiling | `<= 20` |
| `WD-CAG-001` | Crypto Hard-Gate Checklist | `HIGH` | Machine-readable checklist `docs/crypto-assurance/crypto-hard-gate-checklist.json` is absent | Must exist |
| `WD-CAG-002` | Crypto Hard-Gate Checklist | `HIGH` | Normative checklist `docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md` is absent | Must exist |
| `WD-CAG-003` | Crypto Hard-Gate Checklist | `HIGH` | Cryptographic hard-gate checklist is truncated or missing any gate in `CAG-01`..`CAG-36` | `36/36` required |

---

## 2. False-Positive Guardrails

Warden applies strict lexical boundaries and provenance exclusions so legitimate technical prose and archival research never trigger false alarms:

- **Ignored `.py` directories:** Files under `spec/.lake/`, `.lake/`, `_build/`, `.mooncakes/`, `.git/`, `node_modules/`, `target/`, and `tools/vendor/` are excluded from `WD-PY-001` so third-party caches and build outputs do not mask real repository violations.
- **Strict ASCII word boundaries:** Attribution matching requires non-word characters on both sides of every candidate token. Ordinary English words containing matching substrings (such as `amuses`, `bemused`, `museum`, `solar`, `console`, and `fabled`) never match.
- **Historical mathematician and scientist exemptions:** Standard historical personal names followed by surnames such as `Chevalley`, `Shannon`, `Berge`, `Elwood`, `Bernard`, `Monet`, and `Debussy` are exempted from attribution alerts.
- **Context-sensitive noun filtering:** Common English nouns only flag when paired with seat, version, or CLI context tokens, preventing noise in narrative documentation.
- **Verbatim archival exclusions:** Primary scholarly archives under `docs/audit-governance/papers/`, `docs/formal-methods/sources/`, `docs/crypto-assurance/sources/`, `skills/halmos/corpus/`, `docs/warden/`, `AGENTS.md`, and hidden dot-directories are skipped during attribution scans.

---

## 3. Gate Exit Semantics

The native `./bin/selune warden gate` command returns deterministic POSIX exit codes suitable for CI and session freezes:

- **Standard gate (`./bin/selune warden gate`):** Exits `0` only when `critical == 0` and `high == 0`; otherwise exits `1` and prints a compact finding table.
- **Strict gate (`./bin/selune warden gate --strict`):** Exits `0` only when `critical == 0`, `high == 0`, and `medium == 0`; otherwise exits `1`.
