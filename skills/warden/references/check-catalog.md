# Warden Check Catalog & False-Positive Guardrails

Warden evaluates deterministic check families implemented in pure MoonBit (`libs/warden/checks.mbt`, tested across `native`, `js`, and `wasm-gc`). Every check emits typed findings with stable `WD-*` identifiers, exact evidence strings, and actionable remediations.

---

## 1. Check Families & Severity Thresholds

| Code | Family | Severity | Trigger Condition | Default Threshold |
|---|---|---|---|---|
| `WD-PY-001` | Zero-Python Hygiene | `HIGH` | Any non-ignored `.py` file outside ignored build, vendor, or `.gitignore`d scratch/audit paths | `0` allowed |
| `WD-ATTR-001` | Attribution Leaks | `CRITICAL` | Automated co-author trailer carrying bot or tool identity (enforced repo-wide except `libs/warden/` self-exemption) | `0` allowed |
| `WD-ATTR-002` | Attribution Leaks | `HIGH` | Standalone word-boundary model or vendor attribution token in deliverable files | `0` allowed |
| `WD-MARS-001` | MARS `code_pin` Integrity | `HIGH` | File path referenced by a MARS `code_pin` does not exist on disk | `0` missing |
| `WD-MARS-002` | MARS `code_pin` Integrity | `HIGH` | Live pure-MoonBit SHA-256 differs from pinned `code_pin` digest | `0` stale |
| `WD-MARS-003` | MARS Vacuity Controls | `HIGH` | A `stubbed` row has more `WHERE` premises than `drop` lines (spec skill, MARS rows: each `WHERE p` has its own `drop p`) | `0` undropped premises |
| `WD-DRIFT-001` | Formal Mirror Drift | `HIGH` | Implementation source mtime is newer than its mirrored `proofs/` kernel | `src <= mirror` |
| `WD-MBTI-001` | Interface Staleness | `MEDIUM` | Library non-test `.mbt` source mtime is newer than `pkg.generated.mbti` | `src <= mbti` |
| `WD-STALE-001` | Interface Staleness | `MEDIUM` | Expected derived `.mbti` or proof mirror file is absent | Must exist |
| `WD-HOST-STOP` | Host Safety | `CRITICAL` | Disk-governor flag `/run/user/1000/disk-governor/STOP` is present | Must be absent |
| `WD-HOST-SCRATCH` | Host Safety | `HIGH` | RAM scratch utilization meets or exceeds safety cap. The probed path comes from host policy: `SELUNE_WARDEN_SCRATCH_DIR` (default `/mnt/ai-scratch`). The finding and the tick JSON (`host.scratch_path`, `host.scratch_device`) record the path and its `major:minor` device. A configured path must be absolute and must exist; a relative, missing or unmeasurable path gives a `HIGH` probe finding, never 0%. There is no same-device auto-skip; `WD-HOST-STOP` stays unconditional | `< 80%` |
| `WD-HOST-TMP` | Host Safety | `MEDIUM` | Host `/tmp` usage exceeds unified RAM/GPU ceiling | `<= 1024 MiB` |
| `WD-HOST-SHM` | Host Safety | `MEDIUM` | Host `/dev/shm` usage exceeds unified RAM/GPU ceiling | `<= 1024 MiB` |
| `WD-HOST-WT` | Host Safety | `MEDIUM` | Repository git worktree count exceeds fleet hygiene ceiling | `<= 20` |
| `WD-CAG-001` | Crypto Hard-Gate Checklist | `HIGH` | Machine-readable checklist `docs/crypto-assurance/crypto-hard-gate-checklist.json` is absent | Must exist |
| `WD-CAG-002` | Crypto Hard-Gate Checklist | `HIGH` | Normative checklist `docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md` is absent | Must exist |
| `WD-CAG-003` | Crypto Hard-Gate Checklist | `HIGH` | Cryptographic hard-gate checklist is truncated or missing any gate in `CAG-01`..`CAG-36` | `36/36` required |
| `WD-CAG-004` | Crypto API Encapsulation (`SIM-5`) | `HIGH` | Non-test `libs/crypto_*/*.mbt` exposes a `pub fn` accepting raw `FixedArray` parameters without an opaque wrapper type or exposing unchecked `.unsafe_get`/`.unsafe_set` directly in a public entrypoint | `0` allowed |
| `WD-RCPT-001` | Receipt Integrity (`SIM-6`) | `HIGH` | Any `openspec/changes/*/receipts/*.json` file is missing, empty, or fails structural JSON object validation (must start with `{` with balanced braces); an empty receipt set is `HIGH` on the Selune tree (`libs/warden` present, every scope) and wherever `openspec/changes/` exists. No-subject rule: a root with no `openspec/changes/` raises nothing, and under `--scope project` an `openspec/changes/` where no change folder has a `receipts/` directory raises nothing; a declared `receipts/` with no JSON stays `HIGH` | `0` broken |
| `WD-ABI-001` | Cross-Surface ABI Parity (`SIM-4`) | `HIGH` | `SF_ABI_VERSION` (`0x00010000`) or `SFMT_MAGIC` (`0x53464D54`) drifts across the 6 Silverfire ABI surfaces (`ffi/c/include/silverfire.h` + C++ wrapper, `libs/silverfire_mt/types.mbt`, `bindings/rust/silverfire-sys/src/lib.rs`, `bindings/ts/index.mjs`, `bindings/haskell/src/Silverfire/Cardano/Cip49.hs`) | `100%` parity |
| `WD-SCQA-001` | SeluneCraft Complete QA Gate | `HIGH` | `skills/selunecraftqa/SKILL.md` missing or unregistered in `skills/MANIFEST.json`, any of the 10 required QA scripts missing or failing live SHA-256 parity, `.github/workflows/ci.yml` missing an active `games/selunecraft/tests/run_selunecraftqa.mjs --strict-clean` invocation, or `games/selunecraft/spec/receipts/selunecraftqa-latest.json` failing canonical `receiptSelfSha256`, coverage (`31` blocks, `5` biomes, `>=10` mutants, `>=1` live mutant), child receipt SHA-256 parity, or live git binding across `games/selunecraft`, `site/play`, `libs/jenevelle`, `site/assets`, and `scripts/verify-web-v3.mjs` | `100%` clean & bound |
| `WD-COORD-001`..`008` | Coordinator Gameplan Watch | `HIGH` / `CRITICAL` | When `--coordinator-plan PATH` is passed or root `gameplan.json`/`COORDINATOR-GAMEPLAN.md` is active: missing/malformed plan (`003`), `>2` idle cells with unblocked backlog (`001`), solo-implementor drift (`002`), unarmed Tick-0 Warden (`003`), write-path overlap or frozen-path write (`004`), DAG cycle/dangling dep (`005`), unscheduled installed formal tools (`006`), upgraded `L0..L3`/verdict (`007`), hang `>=1800s` or stale heartbeat `>=300s` (`008`), or host RAM/disk breach (`WD-COORD-RAM`/`DISK`) | `0` drift on active run |

---

## 2. False-Positive Guardrails

Warden applies strict lexical boundaries, binary exclusions, and infrastructure-versus-deliverable scoping so legitimate technical prose, CLI adapter bundles, and archival research never trigger false alarms:

- **Ignored `.py` directories (`WD-PY-001`):** Files under `spec/.lake/`, `.lake/`, `_build/`, `.mooncakes/`, `.git/`, `node_modules/`, `target/`, `tools/vendor/`, and `.gitignore`d scratch/audit paths (such as `games/selunecraft/audit/`) are excluded from `WD-PY-001` so third-party caches and ignored local audit scratch do not mask real repository violations.
- **Binary asset skipping (`WD-ATTR-002`):** Non-text binary extensions (`.png`, `.jpg`, `.jpeg`, `.webp`, `.ico`, `.wav`, `.ogg`, `.mp3`, `.woff2`, `.ttf`, `.bin`) are skipped during attribution scans.
- **Deliverable vs. CLI-adapter scoping (`WD-ATTR-002`):** Deliverable surfaces (`libs/crypto_*`, `libs/silverfire_*`, `libs/cardano_ledger/`, `libs/formal_bridge/`, `spec/`, `proofs/`, `ffi/`, `bindings/`, `site/`, `openspec/`, `README.md`, `skills/`, `games/`, and deliverable `docs/`) are strictly scanned for model/vendor attribution tokens. Legitimate external CLI adapter and harness infrastructure (`adapters/`, `libs/adapter/`, `libs/ramdisk/cli_adapters.mbt`, `libs/ramdisk/cmd/`, `libs/ramdisk/k15_*.mbt`, `libs/cells/commands.mbt`, `libs/validate/sandbox.mbt`, `libs/validate/cmd/test_escape.mbt`, root agent-CLI entrypoint docs, `docs/AGENT-CLI-ADAPTERS.md`, `docs/FORK-AND-PLUGIN-ADAPTERS.md`, `llm-wiki/SIM.md`, `llm-wiki/sim/`, `llm-wiki/tools/mbt/cmd/cmd_wbtest.mbt`) is excluded from `WD-ATTR-002`, while `WD-ATTR-001` co-author trailers remain enforced everywhere except `libs/warden/` self-exemption.
- **Strict ASCII word boundaries:** Attribution matching requires non-word characters on both sides of every candidate token. Ordinary English words containing matching substrings (such as `amuses`, `bemused`, `museum`, `solar`, `console`, and `fabled`) never match.
- **Historical mathematician and scientist exemptions:** Standard historical personal names followed by surnames such as `Chevalley`, `Shannon`, `Berge`, `Elwood`, `Bernard`, `Monet`, and `Debussy` are exempted from attribution alerts.
- **Context-sensitive noun filtering:** Common English nouns only flag when paired with seat, version, or CLI context tokens, preventing noise in narrative documentation.
- **Verbatim archival exclusions:** Primary scholarly archives under `docs/audit-governance/papers/`, `docs/formal-methods/sources/`, `docs/crypto-assurance/sources/`, `skills/halmos/corpus/`, `docs/warden/`, `AGENTS.md`, and hidden dot-directories are skipped during `WD-ATTR-002` scans.
- **Opaque crypto wrapper exemption (`WD-CAG-004`):** Hardened opaque wrapper types (such as `Fe9` in `libs/crypto_field/fe9.mbt`) that encapsulate internal `FixedArray` limbs and validate bounds internally produce zero false positives.

---

## 3. Gate Exit Semantics

The native `./bin/selune warden gate` command returns deterministic POSIX exit codes suitable for CI and session freezes:

- **Standard gate (`./bin/selune warden gate`):** Exits `0` only when `critical == 0` and `high == 0`; otherwise exits `1` and prints a compact finding table.
- **Strict gate (`./bin/selune warden gate --strict`):** Exits `0` only when `critical == 0`, `high == 0`, and `medium == 0`; otherwise exits `1`.

---

## 4. CLI Integration (`./bin/selune hygiene` & `./bin/selune mbti-refresh`)

Pair Warden with Selune's zero-Python hygiene and interface-refresh subcommands before cutting any commit or freeze:

```bash
# Refresh only stale pkg.generated.mbti files flagged by WD-MBTI-001 (preview with --dry-run)
./bin/selune mbti-refresh --dry-run
./bin/selune mbti-refresh

# Unified SIM-1 pre-commit/pre-freeze gate:
# runs warden gate + mars check --fresh across tracked ledgers + wiki lint + wiki sim lint
./bin/selune hygiene

# Full hygiene including pure-MoonBit Halmos prose lint on key documentation
./bin/selune hygiene --full
```

## Scopes

- `--scope all` (default) runs and reports every check.
- `--scope crypto` keeps only crypto, MARS and receipt checks.
- `--scope project --root <project-root>` is for a downstream project that vendors the Warden. You must pass it and `--root` explicitly; the Warden never selects it. It is refused (exit 2) when the root contains `libs/warden` (the Selune tree). It drops only Selune-product findings: `WD-SCQA-*`, `WD-QUINT-*`, `WD-KG-*`, `WD-DOC-*`, `WD-CAG-*`, `WD-API-*`, `WD-ERR-*`, `WD-ARENA-*`, `WD-MANIFEST-*`, `WD-ABI-*`, `WD-BENCH-*` and `WD-PY-*`. Host safety, attribution, MARS pins and vacuity, and every other check stay. Every tick JSON (`scope`) and WARDEN-LOG entry (`**Scope:**`) records the active scope.

## Quint changed-path range (`WD-QUINT-001`)

- The Warden derives affected paths from `git diff -z --name-only <base-sha>..<head-sha>` on the resolved commit SHAs (plus the worktree with `--include-dirty`). It reads NUL-delimited names and classifies them with the same globs as `spec/run_quint_controls.sh` (`is_protocol_governed_path`).
- When both refs resolve and the diff succeeds without a protocol-governed path, the diff is proven empty. Then no per-path coverage is required, an empty `checked_affected_paths[]` is accepted, and an `IMPROVEMENT` note records the base and head SHAs.
- When git fails (unresolvable ref, diff error, truncated output), the diff is unknown. The fail-closed fallback to every governed path on disk stays in force, and one `HIGH` ("Quint governed diff could not be collected") is always added.
- Paths missing from `checked_affected_paths[]` give one `HIGH` finding with the count and the full path list.
