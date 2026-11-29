# MoonBit Agentic Platform — Thin Editor / LSP Bridge Plugin

Provides thin editor integration exposing `agentic` semantic facts, `moon ide` companion navigation, SCIP code-intelligence export, and SARIF 2.1.0 validation diagnostics across VS Code, Neovim, Helix, and Zed.

## Components

- `package.json` — VS Code / OpenVSX thin extension manifest wiring semantic commands (`find`, `impact`, `evidence`, `context build`, `export-scip`, `export-sarif`) and a `moonbit-agentic` problem matcher.
- `lsp-bridge.json` — Editor-agnostic command mapping bridging `moon ide` (`peek-def`, `find-references`, `rename`, `hover`, `outline`, `workspace-symbols`, `codelens`) with `agentic` fact-store queries and provenance badge rules.
- `sarif-bridge.py` — Executable converter transforming `moonbit-evidence/1` records and compiler diagnostics into valid SARIF 2.1.0 JSON while preserving the strict 10-value Sec 8 status vocabulary (never upgrading `timeout`, `unknown`, `unsupported`, or `cancelled` to pass).

## Usage

```bash
# Convert evidence JSON to SARIF 2.1.0
agentic evidence --repo /path/to/repo --subject all | \
  python3 plugins/editor-ide-plugin/sarif-bridge.py --out .agentic/diagnostics.sarif.json

# Export SCIP index for IDE/code-host cross-repo navigation
agentic export-scip --repo /path/to/repo --out .agentic/index.scip.json
```
