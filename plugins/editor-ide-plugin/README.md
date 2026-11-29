# MoonBit Agentic Platform: thin editor and LSP bridge plugin

Thin editor integration for VS Code, Neovim, Helix, and Zed. It exposes `agentic` semantic facts, `moon ide` companion navigation, SCIP code-intelligence export, and SARIF 2.1.0 validation diagnostics.

## Components

- `package.json` & `extension.js`: VS Code / OpenVSX extension manifest and live runtime. Wires the semantic commands (`find`, `impact`, `evidence`, `context build`, `export-scip`, `export-sarif`, `selune.openScipDefinition`, `selune.inspectScipIndex`), a `moonbit-agentic` problem matcher, and live `DefinitionProvider`, `ReferenceProvider`, `HoverProvider`, and `WorkspaceSymbolProvider` backed by `.agentic/index.scip.json` (and binary Proto3 `.agentic/index.scip` fallback).
- `lsp-bridge.json`: editor-agnostic command mapping that bridges `moon ide` (`peek-def`, `find-references`, `rename`, `hover`, `outline`, `workspace-symbols`, `codelens`) with `agentic` fact-store queries, offline export consumers (`scip-query`, `ogs-check`, `cypher-query`), and provenance badge rules.
- `sarif_mbt/`: pure MoonBit 1.0 RC1 (`hoskinson/agentic_sarif`) executable converter. It turns `moonbit-evidence/1` records and compiler diagnostics into valid SARIF 2.1.0 JSON and keeps the strict 10-value Sec 8 status vocabulary: it never upgrades `timeout`, `unknown`, `unsupported`, or `cancelled` to pass.

## Usage

```bash
# Convert evidence JSON to SARIF 2.1.0 (pure MoonBit native/JS CLI)
agentic evidence --repo /path/to/repo --subject all | \
  (cd plugins/editor-ide-plugin/sarif_mbt && moon run --target native cmd -- --out /path/to/repo/.agentic/diagnostics.sarif.json)

# Export SCIP index for IDE/code-host cross-repo navigation
agentic export-scip --repo /path/to/repo --out .agentic/index.scip.json
```
