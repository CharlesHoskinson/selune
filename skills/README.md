# Selûne Skill Index

This directory holds Selûne's reusable engineering skills and the machine-readable repository skill manifest ([MANIFEST.json](MANIFEST.json)). Every tracked skill in the repository is indexed below alongside its deterministic checks and audit status.

---

## 1. Core Reusable Skills (`skills/`)

| Skill ID | Entry File | References | Primary Checks | Strict Halmos Status |
|---|---|---|---|---|
| `coordinator` | [coordinator/SKILL.md](coordinator/SKILL.md) | 1 + templates + schema + `gameplan_lint.sh` | `./bin/selune coordinator {init,lint,status,backfill,audit}`, `skills/coordinator/scripts/gameplan_lint.sh` | `PASS` (`0` errors, `0` warnings) |
| `crypto-assurance` | [crypto-assurance/SKILL.md](crypto-assurance/SKILL.md) | 2 | `./bin/selune prove`, `./bin/selune formal verify`, `./bin/selune mars verify-checklist`, `./bin/selune warden tick --json` | `WARN` (`0` errors, `8` warnings) |
| `halmos` | [halmos/SKILL.md](halmos/SKILL.md) | 3 + corpus + `lint_mbt/` | `./bin/selune halmos-lint --strict <paths...>` | `PASS` (`0` errors, `0` warnings) |
| `humanizer` | [humanizer/SKILL.md](humanizer/SKILL.md) | upstream MIT v3.1.0 | `./bin/selune halmos-lint <paths...>` | `FAIL` (`9` errors, `10` warnings; upstream prose) |
| `moonbit` | [moonbit/SKILL.md](moonbit/SKILL.md) | 7 | `moon check --frozen --deny-warn --diagnostic-limit 1`, `moon test --frozen --deny-warn --target all`, `moon prove`, `./bin/selune warden gate --strict` | `PASS` (`0` errors, `0` warnings; `8/8` files) |
| `selunecraftqa` | [selunecraftqa/SKILL.md](selunecraftqa/SKILL.md) | 0 | `node games/selunecraft/tests/run_selunecraftqa.mjs --strict-clean`, `visual_world_suite.mjs`, `block_biome_qa_suite.mjs`, `./bin/selune warden gate` | `PASS` (`0` errors, `0` warnings) |
| `spec` | [spec/SKILL.md](spec/SKILL.md) | 6 | `drwatt validate`, `./bin/selune mars check --fresh`, `./bin/selune mars audit --fresh` | `PASS` (`0` errors, `0` warnings) |
| `warden` | [warden/SKILL.md](warden/SKILL.md) | 2 | `./bin/selune warden init`, `./bin/selune warden tick --json`, `./bin/selune warden gate --strict`, `./bin/selune hygiene` | `PASS` (`0` errors, `0` warnings; refs `PASS`) |
| `bootstrap` | [bootstrap/SKILL.md](bootstrap/SKILL.md) | 2 | `./bin/selune doctor --strict-tier 1`, `./bin/selune warden tick --json`, `./bin/selune cells list` | See [MANIFEST.json](MANIFEST.json) |
| `mars-drafting` | [mars-drafting/SKILL.md](mars-drafting/SKILL.md) | 0 | `./bin/selune mars check FILE --fresh` | See [MANIFEST.json](MANIFEST.json). Its MARS 1.1 statement-status rules land with lane R3 of the v0.7.0 release wave; re-check when the lead signals that R3 is committed. |

The `jenevelle-v4/` directory holds a catalog of animation sub-skills (`catalog.json`), not a single `SKILL.md`, so it has no row above. There is no `skills/mars/SKILL.md`: MARS work uses `spec` and `mars-drafting`. The table above lists the skills under `skills/` that have a `SKILL.md` entry file (10 directories, recomputed 2026-12-11 by `ls skills/*/SKILL.md`).

---

## 2. Platform and Plugin Skills (Tracked Outside `skills/`)

| Skill ID | Frontmatter Name | Path | Status | Audit Notes |
|---|---|---|---|---|
| `selune` | `selune` | [../.agents/skills/selune/SKILL.md](../.agents/skills/selune/SKILL.md) | `active` | Canonical universal `agentskills.io` workflow skill (`116` lines; strict Halmos `PASS`). |
| `selune-native-plugin` | `selune` | [../.agents/plugins/selune/skills/selune/SKILL.md](../.agents/plugins/selune/skills/selune/SKILL.md) | `active` | Synchronized native plugin mirror covering all 21 MCP tools, `llm-wiki`, adapters, cells, and dreamscape (strict Halmos `PASS`). |
| `moonbit-agentic` | `moonbit-agentic` | [../plugins/moonbit-agentic-skill/SKILL.md](../plugins/moonbit-agentic-skill/SKILL.md) | `active` | Aligned to `./bin/selune agentic`, all 21 MCP tools, and canonical cross-links (strict Halmos `PASS`). |

---

## 3. Vendored and Excluded Build-Dependency Skills

- **Pinned upstream MoonBit skills (`tools/vendor/moonbit-agent-guide/`):** Five untracked upstream skills (`moonbit-agent-guide`, `moonbit-c-binding`, `moonbit-proof`, `moonbit-refactoring`, `ocaml2moonbit-migration`) pinned in `toolchain.lock` and fetched by `scripts/fetch-vendor.sh`. They stay gitignored to preserve Apache-2.0 repository hygiene and are indexed under `vendored_skills` in [MANIFEST.json](MANIFEST.json).
- **Lean Lake dependency cache (`spec/.lake/packages/`):** Four build-dependency skills (`quint-lang`, `quint-modeling`, `quint-verification`, `tla-to-veil`) live inside untracked Lake caches and are listed under `excluded_build_dependency_skills` in [MANIFEST.json](MANIFEST.json).

---

## 4. Repository Skill Audit Summary (2026-12-05, with a 2026-12-11 recheck)

Recheck for v0.7.0 (2026-12-11): `ls skills/*/SKILL.md` (exit 0) lists 10 entry files, because `bootstrap` and `mars-drafting` were added after the summary below was written. The counts in the 2026-12-05 paragraphs are the counts of that date and do not include them.

- **Clean invariants across all eleven tracked skills:** Zero `.py` files (`WD-PY-001`), zero broken relative Markdown links, zero orphan reference files, and zero disallowed attribution tokens inside `skills/`.
- **Resolved audit items (`SK-AUD-001`..`SK-AUD-004` in [MANIFEST.json](MANIFEST.json)):**
  1. Registered all eight core `skills/*` directories and `skills/MANIFEST.json` across top-level plugin manifests, `README.md`, `AGENTS.md`, `CLAUDE.md`, and `llms.txt`.
  2. Synchronized `.agents/plugins/selune/skills/selune/SKILL.md` with `.agents/skills/selune/SKILL.md` and aligned `plugins/moonbit-agentic-skill/SKILL.md` to `./bin/selune agentic` and all 21 MCP tools.
  3. Brought all first-party `SKILL.md` files (`coordinator`, `moonbit`, `halmos`, `selunecraftqa`, `spec`, `warden`, `selune`, `selune-native-plugin`, `moonbit-agentic`) to strict Halmos `PASS` (`0` errors, `0` warnings).

---

## 5. Verification Commands

```bash
# Lint the MoonBit skill, index, and updated first-party skills strictly
./bin/selune halmos-lint --strict \
  skills/README.md \
  skills/coordinator/SKILL.md \
  skills/moonbit/SKILL.md \
  skills/moonbit/references/*.md \
  skills/selunecraftqa/SKILL.md \
  skills/spec/SKILL.md \
  skills/warden/SKILL.md \
  .agents/plugins/selune/skills/selune/SKILL.md \
  plugins/moonbit-agentic-skill/SKILL.md

# Verify JSON validity and skill counts in skills/MANIFEST.json
jq '.summary' skills/MANIFEST.json

# Run Warden checks over the repository
./bin/selune warden tick --json
```
