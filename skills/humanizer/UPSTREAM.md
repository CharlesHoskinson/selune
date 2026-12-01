# Upstream

- Source: https://github.com/blader/humanizer
- Commit: 0ef9fe5 (2026-10-28), skill version 3.1.0
- Licence: MIT (Siqi Chen), `LICENSE`
- Copied: `SKILL.md`, `README.md`, `CHANGELOG.md`, `LICENSE`, `agents/openai.yaml`. Not copied: plugin manifests, `.github/`, `scripts/validate-package.py` (checks the plugin package only).
- Local changes: none. Update by copying the same files from a newer upstream commit and changing this file.
- Role in the VOICE suite: the catalog of common AI smells. `voice-audit` uses its 26 patterns as a second scan. Where it differs from the suite, see `voice-audit`, "Precedence" and "AI smells". The suite uses this skill as a checklist. Its rewrite loop does not replace voice-audit's "Rules for fixing". Its trigger description is upstream text and stays unchanged; the VOICE documentation states when to use it.
