# MoonBit Agentic Platform: thin editor and LSP bridge plugin

Thin editor integration for VS Code, Neovim, Helix, and Zed on Selûne (MoonBit 1.0 RC3, `28fdeb4c`). It exposes `./bin/selune agentic` semantic facts, `moon ide` companion navigation, SCIP code-intelligence export, and SARIF 2.1.0 validation diagnostics aligned with `mars1 1.1.0` (`./bin/selune mars`). For workflow guidance and multi-cell setup, see [`plugins/moonbit-agentic-skill/SKILL.md`](../moonbit-agentic-skill/SKILL.md) and [`skills/bootstrap/SKILL.md`](../../skills/bootstrap/SKILL.md).

## Components

- `package.json` & `extension.js`: VS Code / OpenVSX extension manifest and live runtime. Wires the semantic commands (`find`, `impact`, `evidence`, `context build`, `export-scip`, `export-sarif`, `selune.openScipDefinition`, `selune.inspectScipIndex`), a `moonbit-agentic` problem matcher, and live `DefinitionProvider`, `ReferenceProvider`, `HoverProvider`, and `WorkspaceSymbolProvider` backed by `.agentic/index.scip.json` (and binary Proto3 `.agentic/index.scip` fallback).
- `lsp-bridge.json`: editor-agnostic command mapping that bridges `moon ide` (`peek-def`, `find-references`, `rename`, `hover`, `outline`, `workspace-symbols`, `codelens`) with `agentic` fact-store queries, offline export consumers (`scip-query`, `ogs-check`, `cypher-query`), and provenance badge rules.
- `sarif_mbt/`: native MoonBit 1.0 RC3 (`hoskinson/agentic_sarif`, `moonbitlang/x@0.5.10`) executable converter. It turns `moonbit-evidence/1` records and compiler diagnostics into valid SARIF 2.1.0 JSON and keeps the strict 10-value Sec 8 status vocabulary: it never upgrades `timeout`, `unknown`, `unsupported`, `cancelled`, or `tool-error` to pass.

## Usage

```bash
# Convert evidence JSON to SARIF 2.1.0 (native MoonBit 1.0 RC3 CLI)
./bin/selune agentic evidence --repo /path/to/repo --subject all | \
  (cd plugins/editor-ide-plugin/sarif_mbt && moon run --target native cmd -- --out /path/to/repo/.agentic/diagnostics.sarif.json)

# Export SCIP index for IDE/code-host cross-repo navigation
./bin/selune agentic export-scip --repo /path/to/repo --out .agentic/index.scip.json
```
