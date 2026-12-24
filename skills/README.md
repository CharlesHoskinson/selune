# Selûne Skill Index

This directory holds Selûne's reusable engineering skills and the machine-readable repository skill manifest ([MANIFEST.json](MANIFEST.json)). Every tracked skill in the repository at MoonBit 1.0 RC3 (`28fdeb4c`, `2026-12-23`) is indexed below alongside its deterministic checks and strict Halmos lint status.

---

## 1. Core Reusable Skills (`skills/`)

| Skill ID | Entry File | References | Primary Checks | Strict Halmos Status |
|---|---|---|---|---|
| `bootstrap` | [bootstrap/SKILL.md](bootstrap/SKILL.md) | 4 + `hosts/odin.conf` + 5 scripts | `selune-bootstrap plan/up/teardown`, `./bin/selune doctor --strict-tier 1 --json`, `./bin/selune warden tick --json`, `./bin/selune cells create-batch` | `PASS` (`0` errors, `0` warnings; `5/5` files) |
| `coordinator` | [coordinator/SKILL.md](coordinator/SKILL.md) | 1 + templates + schema + `gameplan_lint.sh` | `./bin/selune coordinator {init,lint,status,backfill,audit}`, `skills/coordinator/scripts/gameplan_lint.sh` | `FAIL` (`3` errors, `0` warnings; `HLM-001` at `28fdeb4c`) |
| `crypto-assurance` | [crypto-assurance/SKILL.md](crypto-assurance/SKILL.md) | 2 | `./bin/selune prove`, `./bin/selune formal verify`, `./bin/selune mars verify-checklist`, `./bin/selune warden tick --json` | `WARN` (`0` errors, `8` warnings) |
| `halmos` | [halmos/SKILL.md](halmos/SKILL.md) | 3 + corpus + `lint_mbt/` | `./bin/selune halmos-lint --strict <paths...>` | `PASS` (`0` errors, `0` warnings) |
| `humanizer` | [humanizer/SKILL.md](humanizer/SKILL.md) | upstream MIT v3.1.0 | `./bin/selune halmos-lint <paths...>` | `FAIL` (`9` errors, `10` warnings; upstream prose) |
| `mars-drafting` | [mars-drafting/SKILL.md](mars-drafting/SKILL.md) | 0 | `./bin/selune mars check FILE --fresh`, `./bin/selune mars status FILE --audit --json`, `./bin/selune mars emit-lean FILE` | `PASS` (`0` errors, `0` warnings) |
| `moonbit` | [moonbit/SKILL.md](moonbit/SKILL.md) | 7 | `moon check --frozen --deny-warn --diagnostic-limit 1`, `moon test --frozen --deny-warn --target all`, `moon prove`, `./bin/selune warden gate --strict` | `PASS` (`0` errors, `0` warnings; `8/8` files) |
| `selunecraftqa` | [selunecraftqa/SKILL.md](selunecraftqa/SKILL.md) | 0 | `node games/selunecraft/tests/run_selunecraftqa.mjs --strict-clean`, `visual_world_suite.mjs`, `block_biome_qa_suite.mjs`, `./bin/selune warden gate` | `PASS` (`0` errors, `0` warnings) |
| `spec` | [spec/SKILL.md](spec/SKILL.md) | 6 | `drwatt validate`, `./bin/selune mars check --fresh`, `./bin/selune mars audit --fresh` (`mars1 1.1.0`) | `PASS` (`0` errors, `0` warnings) |
| `warden` | [warden/SKILL.md](warden/SKILL.md) | 2 | `./bin/selune warden init`, `./bin/selune warden tick --json`, `./bin/selune warden gate --strict`, `./bin/selune hygiene` | `PASS` (`0` errors, `0` warnings; `SKILL.md`) |

At `28fdeb4c` (`2026-12-23`), Selûne tracks `13` first-party skills: `10` core skills under `skills/*/SKILL.md` plus `3` platform/plugin skills tracked outside `skills/`. The `jenevelle-v4/` directory holds an animation sub-skill catalog (`catalog.json`) rather than a single `SKILL.md`. That catalog stays separate from the `13` tracked skills, the `5` vendored upstream MoonBit skills, and the `4` checkout-dependent Lake build-dependency skills. There is no `skills/mars/SKILL.md`: MARS work uses `spec` and `mars-drafting` with committed `mars1 1.1.0` (`mars 1.0` and `mars 1.1`).

---

## 2. Platform and Plugin Skills (Tracked Outside `skills/`)

| Skill ID | Frontmatter Name | Path | Status | Audit Notes |
|---|---|---|---|---|
| `selune` | `selune` | [../.agents/skills/selune/SKILL.md](../.agents/skills/selune/SKILL.md) | `active` | Canonical universal `agentskills.io` workflow skill for MoonBit 1.0 RC3, `mars1 1.1.0`, `skills/bootstrap`, `./bin/selune update`, `./bin/selune coordinator`, and 21 MCP tools (strict Halmos `PASS`). |
| `selune-native-plugin` | `selune` | [../.agents/plugins/selune/skills/selune/SKILL.md](../.agents/plugins/selune/skills/selune/SKILL.md) | `active` | Synchronized Antigravity native plugin mirror covering MoonBit 1.0 RC3, `mars1 1.1.0`, `skills/bootstrap`, `./bin/selune update`, `./bin/selune coordinator`, all 21 MCP tools, `llm-wiki`, adapters, cells, and dreamscape (strict Halmos `PASS`). |
| `moonbit-agentic` | `moonbit-agentic` | [../plugins/moonbit-agentic-skill/SKILL.md](../plugins/moonbit-agentic-skill/SKILL.md) | `active` | Aligned to MoonBit 1.0 RC3, `./bin/selune agentic`, all 21 MCP tools, `mars1 1.1.0`, `skills/bootstrap`, `./bin/selune update`, `./bin/selune coordinator`, and canonical cross-links (strict Halmos `PASS`). |

---

## 3. Vendored and Excluded Build-Dependency Skills

- **Pinned upstream MoonBit skills (`tools/vendor/moonbit-agent-guide/`):** Five untracked upstream skills (`moonbit-agent-guide`, `moonbit-c-binding`, `moonbit-proof`, `moonbit-refactoring`, `ocaml2moonbit-migration`) pinned in `toolchain.lock` and fetched by `scripts/fetch-vendor.sh`. They stay gitignored to preserve Apache-2.0 repository hygiene and are indexed under `vendored_skills` in [MANIFEST.json](MANIFEST.json).
- **Lean Lake dependency cache (`spec/.lake/packages/`):** Four checkout-dependent build-dependency skills (`quint-lang`, `quint-modeling`, `quint-verification`, `tla-to-veil`) live inside untracked Lake caches and are listed under `excluded_build_dependency_skills` in [MANIFEST.json](MANIFEST.json).

---

## 4. Repository Skill Audit Summary (`2026-12-23` at `28fdeb4c`, preserving `2026-12-05` baseline)

- **Clean invariants across all `13` first-party tracked skills (`10` core + `3` platform/plugin):** Zero tracked `.py` files (`WD-PY-001`), zero broken relative Markdown links, zero orphan reference files, and zero disallowed attribution tokens inside tracked skill directories.
- **RC3 (`28fdeb4c`, `2026-12-23`) strict Halmos check:** Strict Halmos `PASS` (`0` errors, `0` warnings) holds on `skills/README.md`, `skills/bootstrap/SKILL.md` (`5/5` files including references), `skills/halmos/SKILL.md`, `skills/mars-drafting/SKILL.md`, `skills/moonbit/SKILL.md`, `skills/selunecraftqa/SKILL.md`, `skills/spec/SKILL.md`, `skills/warden/SKILL.md`, `.agents/skills/selune/SKILL.md`, `.agents/plugins/selune/skills/selune/SKILL.md`, and `plugins/moonbit-agentic-skill/SKILL.md`.
- **Remaining Halmos debt at `28fdeb4c`:** File `skills/coordinator/SKILL.md` reports `3` `HLM-001` errors on lines 47 and 61, file `skills/crypto-assurance/SKILL.md` reports `8` long-sentence warnings (`0` errors), and upstream MIT `skills/humanizer/SKILL.md` reports `9` errors and `10` warnings.
- **Historical baseline (recorded `2026-12-05`, `8` core + `3` plugin = `11` tracked skills):** Resolved `SK-AUD-001` through `SK-AUD-004` by registering all eight core skills across top-level docs and plugin manifests, syncing `.agents/plugins/selune/skills/selune/SKILL.md` with `.agents/skills/selune/SKILL.md`, and aligning `plugins/moonbit-agentic-skill/SKILL.md` to `./bin/selune agentic` and all 21 MCP tools. On that date, all nine first-party `SKILL.md` files (`coordinator`, `moonbit`, `halmos`, `selunecraftqa`, `spec`, `warden`, `selune`, `selune-native-plugin`, `moonbit-agentic`) passed strict Halmos lint (`0` errors, `0` warnings). Skills `bootstrap` and `mars-drafting` joined the core roster afterward, bringing the tracked total to `13`, and the `28fdeb4c` recheck above records the subsequent `coordinator` regression separately.

---

## 5. Verification Commands

```bash
# Lint the index, bootstrap, halmos, mars-drafting, and platform/plugin skills strictly
./bin/selune halmos-lint --strict \
  skills/README.md \
  skills/bootstrap/SKILL.md \
  skills/bootstrap/references/*.md \
  skills/halmos/SKILL.md \
  skills/mars-drafting/SKILL.md \
  skills/moonbit/SKILL.md \
  skills/moonbit/references/*.md \
  skills/selunecraftqa/SKILL.md \
  skills/spec/SKILL.md \
  skills/warden/SKILL.md \
  .agents/skills/selune/SKILL.md \
  .agents/plugins/selune/skills/selune/SKILL.md \
  plugins/moonbit-agentic-skill/SKILL.md

# Verify JSON validity and skill counts in skills/MANIFEST.json
jq '.summary' skills/MANIFEST.json

# Run Warden checks over the repository
./bin/selune warden tick --json
```
