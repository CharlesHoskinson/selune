#!/usr/bin/env node
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";

const require = createRequire(import.meta.url);
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const pkg = JSON.parse(fs.readFileSync(path.join(__dirname, "package.json"), "utf-8"));
const ext = require(path.join(__dirname, "extension.js"));

// Minimal Proto3 writer matching scip.proto so we also test binary `.agentic/index.scip` consumption
function pbVarint(v) {
  let x = BigInt(v) & 0xffffffffn;
  const out = [];
  while (true) {
    const b = Number(x & 0x7fn);
    x >>= 7n;
    if (x !== 0n) out.push(b | 0x80);
    else {
      out.push(b);
      break;
    }
  }
  return Buffer.from(out);
}
function pbTag(fieldNum, wireType) {
  return pbVarint((fieldNum << 3) | wireType);
}
function pbBytes(fieldNum, buf) {
  if (!buf || buf.length === 0) return Buffer.alloc(0);
  return Buffer.concat([pbTag(fieldNum, 2), pbVarint(buf.length), buf]);
}
function pbStr(fieldNum, str) {
  if (!str) return Buffer.alloc(0);
  return pbBytes(fieldNum, Buffer.from(str, "utf-8"));
}
function pbInt(fieldNum, val) {
  if (!val) return Buffer.alloc(0);
  return Buffer.concat([pbTag(fieldNum, 0), pbVarint(val)]);
}
function encodeScipProtoFixture(index) {
  const ti = Buffer.concat([
    pbStr(1, index.metadata.tool_info.name),
    pbStr(2, index.metadata.tool_info.version),
    ...index.metadata.tool_info.arguments.map((a) => pbStr(3, a)),
  ]);
  const meta = Buffer.concat([
    pbInt(1, index.metadata.version),
    pbBytes(2, ti),
    pbStr(3, index.metadata.project_root),
    pbInt(4, index.metadata.text_document_encoding),
  ]);
  const parts = [pbBytes(1, meta)];
  for (const doc of index.documents) {
    const dparts = [pbStr(1, doc.relative_path)];
    for (const occ of doc.occurrences) {
      const packedRange = Buffer.concat(occ.range.map((n) => pbVarint(n)));
      dparts.push(
        pbBytes(
          2,
          Buffer.concat([
            pbBytes(1, packedRange),
            pbStr(2, occ.symbol),
            pbInt(3, occ.symbol_roles),
          ]),
        ),
      );
    }
    for (const sym of doc.symbols) {
      const sparts = [
        pbStr(1, sym.symbol),
        ...sym.documentation.map((d) => pbStr(3, d)),
        pbInt(5, sym.kind),
        pbStr(6, sym.display_name),
      ];
      if (sym.signature_documentation) {
        sparts.push(
          pbBytes(
            7,
            Buffer.concat([
              pbStr(4, sym.signature_documentation.language),
              pbStr(5, sym.signature_documentation.text),
            ]),
          ),
        );
      }
      dparts.push(pbBytes(3, Buffer.concat(sparts)));
    }
    dparts.push(pbStr(4, doc.language));
    dparts.push(pbInt(6, doc.position_encoding));
    parts.push(pbBytes(2, Buffer.concat(dparts)));
  }
  return Buffer.concat(parts);
}

function makeMockVscode(workspaceRoot, configOverrides = {}) {
  const registeredMap = new Map();
  const providers = {};
  const logs = [];
  const openedDocs = [];
  const shownDocs = [];

  class Range {
    constructor(sl, sc, el, ec) {
      this.start = { line: sl, character: sc };
      this.end = { line: el, character: ec };
    }
  }
  class Location {
    constructor(uri, range) {
      this.uri = uri;
      this.range = range;
    }
  }
  class MarkdownString {
    constructor(value) {
      this.value = value;
    }
  }
  class Hover {
    constructor(contents, range) {
      this.contents = Array.isArray(contents) ? contents : [contents];
      this.range = range;
    }
  }
  class SymbolInformation {
    constructor(name, kind, containerName, location) {
      this.name = name;
      this.kind = kind;
      this.containerName = containerName;
      this.location = location;
    }
  }

  const vscode = {
    Range,
    Location,
    MarkdownString,
    Hover,
    SymbolInformation,
    SymbolKind: {
      Package: 3,
      Class: 4,
      Method: 5,
      Enum: 9,
      Interface: 10,
      Function: 11,
      Variable: 12,
      Constant: 13,
      Struct: 22,
      TypeParameter: 25,
    },
    Uri: {
      file: (fsPath) => ({ fsPath, path: fsPath, scheme: "file" }),
    },
    workspace: {
      workspaceFolders: [{ uri: { fsPath: workspaceRoot } }],
      getConfiguration: () => ({
        get: (k, dflt) => (k in configOverrides ? configOverrides[k] : dflt),
      }),
      openTextDocument: async (uri) => {
        openedDocs.push(uri.fsPath);
        return { uri };
      },
    },
    window: {
      createOutputChannel: (name) => ({
        name,
        appendLine: (line) => logs.push(line),
      }),
      showInputBox: async () => "now_ms",
      showTextDocument: async (doc, opts) => {
        shownDocs.push({ fsPath: doc.uri.fsPath, selection: opts && opts.selection });
        return { document: doc };
      },
    },
    commands: {
      registerCommand: (id, handler) => {
        registeredMap.set(id, handler);
        return { dispose: () => registeredMap.delete(id) };
      },
    },
    languages: {
      registerDefinitionProvider: (_sel, prov) => {
        providers.definition = prov;
        return { dispose: () => delete providers.definition };
      },
      registerReferenceProvider: (_sel, prov) => {
        providers.reference = prov;
        return { dispose: () => delete providers.reference };
      },
      registerHoverProvider: (_sel, prov) => {
        providers.hover = prov;
        return { dispose: () => delete providers.hover };
      },
      registerWorkspaceSymbolProvider: (prov) => {
        providers.workspaceSymbol = prov;
        return { dispose: () => delete providers.workspaceSymbol };
      },
    },
  };

  return { vscode, registeredMap, providers, logs, openedDocs, shownDocs };
}

assert.equal(pkg.main, "./extension.js", "package.json must declare main entry point");
const declaredIds = pkg.contributes.commands.map((c) => c.command).sort();

// 1. Test activation, all commands + 4 language providers, and live SARIF 2.1.0 export
{
  const repoRoot = path.resolve(__dirname, "..", "..");
  const { vscode, registeredMap, providers } = makeMockVscode(repoRoot);
  const ctx = { subscriptions: [] };
  const res = ext.activate(ctx, vscode);

  assert.deepEqual([...res.registeredCommands].sort(), declaredIds, "All package.json commands must be registered");
  assert.deepEqual(
    [...res.registeredProviders].sort(),
    ["DefinitionProvider", "HoverProvider", "ReferenceProvider", "WorkspaceSymbolProvider"],
    "All 4 SCIP language providers must be registered",
  );
  assert.equal(ctx.subscriptions.length, declaredIds.length + 4, "All command + provider disposables must be tracked");

  const tmpOut = path.join(os.tmpdir(), `selune-ext-test-${process.pid}.sarif.json`);
  try {
    const sarifRes = await registeredMap.get("agentic.exportSarif")(tmpOut);
    assert.equal(sarifRes.outputPath, tmpOut);
    const sarif = JSON.parse(fs.readFileSync(tmpOut, "utf-8"));
    assert.equal(sarif.version, "2.1.0");
    assert.equal(Array.isArray(sarif.runs), true);
  } finally {
    if (fs.existsSync(tmpOut)) fs.unlinkSync(tmpOut);
  }

  for (const sub of ctx.subscriptions) sub.dispose();
  assert.equal(registeredMap.size, 0);
  assert.equal(Object.keys(providers).length, 0);
  ext.deactivate();
}

// 2. Live SCIP consumer integration tests against exported `.agentic/index.scip.json` and binary `.agentic/index.scip`
const tmpWorkspace = fs.mkdtempSync(path.join(os.tmpdir(), "selune-scip-ext-"));
try {
  const agenticDir = path.join(tmpWorkspace, ".agentic");
  fs.mkdirSync(agenticDir, { recursive: true });

  const nowSym = "moonbit moon ledgerflow 0.1.0 clock/now_ms().";
  const verifySym = "moonbit moon ledgerflow 0.1.0 auth/verify().";
  const handleSym = "moonbit moon ledgerflow 0.1.0 api/handle_request().";

  const scipFixture = {
    metadata: {
      version: 0,
      tool_info: {
        name: "moonbit-agentic-export",
        version: "1.0.0",
        arguments: ["export-scip", "--revision=rev:1111111111111111111111111111111111111111"],
      },
      project_root: `file://${tmpWorkspace}`,
      text_document_encoding: 1,
    },
    documents: [
      {
        language: "moonbit",
        relative_path: "packages/clock/clock.mbt",
        position_encoding: 1,
        symbols: [
          {
            symbol: nowSym,
            display_name: "now_ms",
            kind: 17,
            documentation: [
              "Returns current logical timestamp in milliseconds.",
              "See `docs/clock.md` (human_asserted)",
            ],
            signature_documentation: {
              language: "moonbit",
              text: "pub fn now_ms() -> Int64",
            },
          },
        ],
        occurrences: [
          { symbol: nowSym, symbol_roles: 1, range: [2, 7, 13] },
        ],
      },
      {
        language: "moonbit",
        relative_path: "packages/auth/auth.mbt",
        position_encoding: 1,
        symbols: [
          {
            symbol: verifySym,
            display_name: "verify",
            kind: 17,
            documentation: ["Verifies a signed session token against logical clock."],
            signature_documentation: {
              language: "moonbit",
              text: "pub fn verify(Token) -> Result[Claims, AuthError]",
            },
          },
        ],
        occurrences: [
          // Enclosing multi-line definition + inner call-site reference to now_ms
          { symbol: verifySym, symbol_roles: 1, range: [10, 0, 15, 1] },
          { symbol: nowSym, symbol_roles: 8, range: [12, 8, 14] },
        ],
      },
      {
        language: "moonbit",
        relative_path: "packages/api/handler.mbt",
        position_encoding: 1,
        symbols: [
          {
            symbol: handleSym,
            display_name: "handle_request",
            kind: 17,
            documentation: ["Handles authenticated HTTP request."],
            signature_documentation: {
              language: "moonbit",
              text: "pub fn handle_request(Req) -> Resp",
            },
          },
        ],
        occurrences: [
          { symbol: handleSym, symbol_roles: 1, range: [4, 0, 14] },
          { symbol: verifySym, symbol_roles: 8, range: [6, 10, 16] },
          { symbol: nowSym, symbol_roles: 8, range: [7, 12, 18] },
        ],
      },
    ],
    external_symbols: [],
  };

  const scipJsonPath = path.join(agenticDir, "index.scip.json");
  fs.writeFileSync(scipJsonPath, JSON.stringify(scipFixture, null, 2), "utf-8");

  const { vscode, registeredMap, providers, openedDocs, shownDocs } = makeMockVscode(tmpWorkspace);
  const ctx = { subscriptions: [] };
  ext.activate(ctx, vscode);

  // 2a. Go-to-definition via DefinitionProvider (from call-site inside multi-line `verify` body -> `clock.mbt:2:7`)
  const authDoc = { uri: vscode.Uri.file(path.join(tmpWorkspace, "packages/auth/auth.mbt")) };
  const defLoc = providers.definition.provideDefinition(authDoc, { line: 12, character: 10 });
  assert.ok(defLoc, "DefinitionProvider must resolve call-site to definition");
  assert.equal(defLoc.uri.fsPath, path.join(tmpWorkspace, "packages/clock/clock.mbt"));
  assert.equal(defLoc.range.start.line, 2);
  assert.equal(defLoc.range.start.character, 7);
  assert.equal(defLoc.range.end.character, 13);

  // 2b. Find-references via ReferenceProvider (exclude declaration vs include declaration)
  const clockDoc = { uri: vscode.Uri.file(path.join(tmpWorkspace, "packages/clock/clock.mbt")) };
  const refsNoDecl = providers.reference.provideReferences(
    clockDoc,
    { line: 2, character: 9 },
    { includeDeclaration: false },
  );
  assert.equal(refsNoDecl.length, 2, "now_ms must have 2 reference sites across api and auth");
  assert.equal(refsNoDecl[0].uri.fsPath, path.join(tmpWorkspace, "packages/api/handler.mbt"));
  assert.equal(refsNoDecl[1].uri.fsPath, path.join(tmpWorkspace, "packages/auth/auth.mbt"));

  const refsWithDecl = providers.reference.provideReferences(
    clockDoc,
    { line: 2, character: 9 },
    { includeDeclaration: true },
  );
  assert.equal(refsWithDecl.length, 3, "now_ms with declaration must return 3 occurrences");

  // 2c. Hover documentation via HoverProvider at call site
  const hover = providers.hover.provideHover(authDoc, { line: 12, character: 11 });
  assert.ok(hover, "HoverProvider must return documentation at call site");
  const hoverMd = hover.contents[0].value;
  assert.ok(hoverMd.includes("pub fn now_ms() -> Int64"), "Hover must include MoonBit signature");
  assert.ok(hoverMd.includes("Returns current logical timestamp in milliseconds."), "Hover must include doc comment");
  assert.ok(hoverMd.includes("See `docs/clock.md` (human_asserted)"), "Hover must include linked DESCRIBES doc");

  // 2d. Workspace symbol search via WorkspaceSymbolProvider
  const wsMatches = providers.workspaceSymbol.provideWorkspaceSymbols("verify");
  assert.equal(wsMatches.length, 1);
  assert.equal(wsMatches[0].name, "verify");
  assert.equal(wsMatches[0].location.uri.fsPath, path.join(tmpWorkspace, "packages/auth/auth.mbt"));

  const allMatches = providers.workspaceSymbol.provideWorkspaceSymbols("");
  assert.equal(allMatches.length, 3);

  // 2e. Commands `selune.inspectScipIndex` and `selune.openScipDefinition`
  const inspectRes = await registeredMap.get("selune.inspectScipIndex")();
  assert.equal(inspectRes.ok, true);
  assert.equal(inspectRes.summary.format, "scip-json");
  assert.equal(inspectRes.summary.documentCount, 3);
  assert.equal(inspectRes.summary.symbolCount, 3);
  assert.equal(inspectRes.summary.definitionCount, 3);
  assert.equal(inspectRes.summary.referenceCount, 3);

  const openRes = await registeredMap.get("selune.openScipDefinition")({
    relativePath: "packages/api/handler.mbt",
    line: 6,
    character: 12,
  });
  assert.ok(openRes, "selune.openScipDefinition must resolve verify() from handler.mbt");
  assert.equal(openRes.symbol, verifySym);
  assert.equal(openedDocs[openedDocs.length - 1], path.join(tmpWorkspace, "packages/auth/auth.mbt"));
  assert.equal(shownDocs[shownDocs.length - 1].selection.start.line, 10);

  // 2f. Cache hit check + binary `.agentic/index.scip` Proto3 fallback consumer
  const cached1 = ext.loadScipIndex(tmpWorkspace);
  const cached2 = ext.loadScipIndex(tmpWorkspace);
  assert.equal(cached1, cached2, "Unmodified index must be served from mtime cache");

  // Remove JSON and write binary `.agentic/index.scip` -> providers must transparently consume Proto3 binary!
  fs.unlinkSync(scipJsonPath);
  ext.clearScipCache();
  const scipBinPath = path.join(agenticDir, "index.scip");
  fs.writeFileSync(scipBinPath, encodeScipProtoFixture(scipFixture));

  const pbInspect = await registeredMap.get("selune.inspectScipIndex")();
  assert.equal(pbInspect.ok, true);
  assert.equal(pbInspect.summary.format, "scip-protobuf");
  assert.equal(pbInspect.summary.documentCount, 3);
  assert.equal(pbInspect.summary.referenceCount, 3);

  const pbDef = providers.definition.provideDefinition(authDoc, { line: 12, character: 10 });
  assert.ok(pbDef, "DefinitionProvider must also resolve directly from binary .scip Proto3 index");
  assert.equal(pbDef.uri.fsPath, path.join(tmpWorkspace, "packages/clock/clock.mbt"));
  assert.equal(pbDef.range.start.line, 2);

  const pbHover = providers.hover.provideHover(authDoc, { line: 12, character: 10 });
  assert.ok(pbHover.contents[0].value.includes("pub fn now_ms() -> Int64"));

  for (const sub of ctx.subscriptions) sub.dispose();
  ext.deactivate();
} finally {
  fs.rmSync(tmpWorkspace, { recursive: true, force: true });
}

console.log(
  `PASS: editor-ide-plugin verified ${declaredIds.length} commands, 4 SCIP language providers (JSON + Proto3 .scip), and live SARIF 2.1.0 export.`,
);
