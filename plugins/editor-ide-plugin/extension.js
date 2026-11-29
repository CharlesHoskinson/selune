"use strict";

/**
 * Selûne (MoonBit Agentic Platform) VS Code / OpenVSX Extension Entry Point.
 * Registers all declared commands in package.json, delegates semantic queries to
 * the pinned `agentic` CLI + SARIF 2.1.0 bridge, and live-consumes exported
 * `.agentic/index.scip.json` and binary `.agentic/index.scip` indexes to power
 * Go-to-Definition, Find-References, Hover, and Workspace Symbol providers.
 */

const { execFile } = require("child_process");
const fs = require("fs");
const os = require("os");
const path = require("path");

const SCIP_ROLE_DEFINITION = 1;
const SCIP_ROLE_IMPORT = 2;
const SCIP_ROLE_READ_ACCESS = 8;
const SCIP_ROLE_TEST = 32;

const SCIP_KIND_NAMES = {
  8: "const",
  11: "enum",
  17: "fn",
  20: "trait_impl",
  26: "method",
  35: "package",
  49: "struct",
  53: "trait",
  54: "type",
  55: "typealias",
  60: "let",
  63: "error",
};

const COMMAND_SPECS = [
  { id: "agentic.findSymbol", cli: ["find", "--name"], prompt: "Symbol name or pattern (e.g. auth.verify)" },
  { id: "agentic.impactAnalysis", cli: ["impact", "--def"], prompt: "LogicalDefId (e.g. def:packages/auth/fn/verify)" },
  { id: "agentic.showEvidence", cli: ["evidence", "--subject"], prompt: "Subject ID (candidate, closure, revision, def, or all)" },
  { id: "agentic.buildContextPack", cli: ["context", "build", "--task"], prompt: "Task description for bounded context pack" },
  { id: "agentic.exportScip", cli: ["export-scip", "--out"], configKey: "scipOutputPath", defaultVal: ".agentic/index.scip.json" },
  { id: "agentic.exportSarif", sarifBridge: true, configKey: "sarifOutputPath", defaultVal: ".agentic/diagnostics.sarif.json" },
  { id: "selune.openScipDefinition", scipCommand: "openDefinition" },
  { id: "selune.inspectScipIndex", scipCommand: "inspectIndex" },
];

/** @type {Map<string, { mtimeMs: number, size: number, index: object }>} */
const scipIndexCache = new Map();

function clearScipCache(absPath) {
  if (absPath) {
    scipIndexCache.delete(absPath);
  } else {
    scipIndexCache.clear();
  }
}

function normalizeRelPath(rawPath, workspaceRoot) {
  if (!rawPath) return "";
  let p = String(rawPath);
  if (workspaceRoot && path.isAbsolute(p)) {
    const rel = path.relative(workspaceRoot, p);
    if (!rel.startsWith("..")) {
      p = rel;
    }
  }
  p = p.replace(/\\/g, "/");
  while (p.startsWith("./")) p = p.slice(2);
  while (p.startsWith("/")) p = p.slice(1);
  return p;
}

function normalizeScipRange(occ) {
  if (occ && Array.isArray(occ.range)) {
    if (occ.range.length === 3) {
      return {
        startLine: Number(occ.range[0]) || 0,
        startChar: Number(occ.range[1]) || 0,
        endLine: Number(occ.range[0]) || 0,
        endChar: Number(occ.range[2]) || 0,
      };
    }
    if (occ.range.length >= 4) {
      return {
        startLine: Number(occ.range[0]) || 0,
        startChar: Number(occ.range[1]) || 0,
        endLine: Number(occ.range[2]) || 0,
        endChar: Number(occ.range[3]) || 0,
      };
    }
  }
  if (occ && occ.single_line_range) {
    const s = occ.single_line_range;
    return {
      startLine: Number(s.line) || 0,
      startChar: Number(s.start_character) || 0,
      endLine: Number(s.line) || 0,
      endChar: Number(s.end_character) || 0,
    };
  }
  if (occ && occ.multi_line_range) {
    const m = occ.multi_line_range;
    return {
      startLine: Number(m.start_line) || 0,
      startChar: Number(m.start_character) || 0,
      endLine: Number(m.end_line) || 0,
      endChar: Number(m.end_character) || 0,
    };
  }
  return { startLine: 0, startChar: 0, endLine: 0, endChar: 0 };
}

function decodeProtoFields(buf) {
  const bytes = Buffer.isBuffer(buf) ? buf : Buffer.from(buf);
  const fields = [];
  let offset = 0;

  function readVarint() {
    let shift = 0n;
    let val = 0n;
    while (true) {
      if (offset >= bytes.length) {
        throw new Error("Truncated varint in SCIP protobuf stream");
      }
      const b = BigInt(bytes[offset++]);
      val |= (b & 0x7fn) << shift;
      if ((b & 0x80n) === 0n) {
        return val;
      }
      shift += 7n;
      if (shift >= 64n) {
        throw new Error("Varint overflow in SCIP protobuf stream");
      }
    }
  }

  while (offset < bytes.length) {
    const tag = readVarint();
    const fieldNum = Number(tag >> 3n);
    const wireType = Number(tag & 7n);
    if (wireType === 0) {
      fields.push({ fieldNum, wireType, value: Number(readVarint()) });
    } else if (wireType === 2) {
      const len = Number(readVarint());
      if (len < 0 || offset + len > bytes.length) {
        throw new Error("Truncated length-delimited field in SCIP protobuf stream");
      }
      const slice = bytes.subarray(offset, offset + len);
      offset += len;
      fields.push({ fieldNum, wireType, value: slice });
    } else {
      throw new Error(`Unsupported SCIP protobuf wire type ${wireType} at offset ${offset}`);
    }
  }
  return fields;
}

function decodePackedVarints(buf) {
  const out = [];
  let offset = 0;
  while (offset < buf.length) {
    let shift = 0n;
    let val = 0n;
    while (true) {
      if (offset >= buf.length) {
        throw new Error("Truncated packed varint in SCIP range");
      }
      const b = BigInt(buf[offset++]);
      val |= (b & 0x7fn) << shift;
      if ((b & 0x80n) === 0n) {
        out.push(Number(val));
        break;
      }
      shift += 7n;
      if (shift >= 64n) {
        throw new Error("Packed varint overflow in SCIP range");
      }
    }
  }
  return out;
}

/**
 * Decode a binary Proto3 `.scip` file strictly matching `scip.proto` field numbers.
 */
function decodeScipProtobuf(buf) {
  const topFields = decodeProtoFields(buf);
  const metadata = {
    version: 0,
    tool_info: { name: "", version: "", arguments: [] },
    project_root: "",
    text_document_encoding: 1,
  };
  const documents = [];

  for (const f of topFields) {
    if (f.fieldNum === 1 && f.wireType === 2) {
      for (const mf of decodeProtoFields(f.value)) {
        if (mf.fieldNum === 1 && mf.wireType === 0) metadata.version = mf.value;
        else if (mf.fieldNum === 2 && mf.wireType === 2) {
          for (const tf of decodeProtoFields(mf.value)) {
            if (tf.fieldNum === 1 && tf.wireType === 2) metadata.tool_info.name = tf.value.toString("utf-8");
            else if (tf.fieldNum === 2 && tf.wireType === 2) metadata.tool_info.version = tf.value.toString("utf-8");
            else if (tf.fieldNum === 3 && tf.wireType === 2) metadata.tool_info.arguments.push(tf.value.toString("utf-8"));
          }
        } else if (mf.fieldNum === 3 && mf.wireType === 2) metadata.project_root = mf.value.toString("utf-8");
        else if (mf.fieldNum === 4 && mf.wireType === 0) metadata.text_document_encoding = mf.value;
      }
    } else if (f.fieldNum === 2 && f.wireType === 2) {
      const doc = {
        relative_path: "",
        language: "moonbit",
        position_encoding: 1,
        symbols: [],
        occurrences: [],
      };
      for (const df of decodeProtoFields(f.value)) {
        if (df.fieldNum === 1 && df.wireType === 2) {
          doc.relative_path = df.value.toString("utf-8");
        } else if (df.fieldNum === 2 && df.wireType === 2) {
          const occ = { range: [], symbol: "", symbol_roles: 0 };
          let slr = null;
          let mlr = null;
          for (const ofield of decodeProtoFields(df.value)) {
            if (ofield.fieldNum === 1 && ofield.wireType === 2) {
              occ.range.push(...decodePackedVarints(ofield.value));
            } else if (ofield.fieldNum === 1 && ofield.wireType === 0) {
              occ.range.push(ofield.value);
            } else if (ofield.fieldNum === 2 && ofield.wireType === 2) {
              occ.symbol = ofield.value.toString("utf-8");
            } else if (ofield.fieldNum === 3 && ofield.wireType === 0) {
              occ.symbol_roles = ofield.value;
            } else if (ofield.fieldNum === 8 && ofield.wireType === 2) {
              let line = 0, sc = 0, ec = 0;
              for (const sf of decodeProtoFields(ofield.value)) {
                if (sf.fieldNum === 1) line = sf.value;
                else if (sf.fieldNum === 2) sc = sf.value;
                else if (sf.fieldNum === 3) ec = sf.value;
              }
              slr = [line, sc, ec];
            } else if (ofield.fieldNum === 9 && ofield.wireType === 2) {
              let sl = 0, sc = 0, el = 0, ec = 0;
              for (const mf of decodeProtoFields(ofield.value)) {
                if (mf.fieldNum === 1) sl = mf.value;
                else if (mf.fieldNum === 2) sc = mf.value;
                else if (mf.fieldNum === 3) el = mf.value;
                else if (mf.fieldNum === 4) ec = mf.value;
              }
              mlr = [sl, sc, el, ec];
            }
          }
          if (occ.range.length < 3) {
            if (slr) occ.range = slr;
            else if (mlr) occ.range = mlr;
          }
          doc.occurrences.push(occ);
        } else if (df.fieldNum === 3 && df.wireType === 2) {
          const sym = {
            symbol: "",
            documentation: [],
            kind: 0,
            display_name: "",
            signature_documentation: null,
          };
          for (const sf of decodeProtoFields(df.value)) {
            if (sf.fieldNum === 1 && sf.wireType === 2) sym.symbol = sf.value.toString("utf-8");
            else if (sf.fieldNum === 3 && sf.wireType === 2) sym.documentation.push(sf.value.toString("utf-8"));
            else if (sf.fieldNum === 5 && sf.wireType === 0) sym.kind = sf.value;
            else if (sf.fieldNum === 6 && sf.wireType === 2) sym.display_name = sf.value.toString("utf-8");
            else if (sf.fieldNum === 7 && sf.wireType === 2) {
              let lang = "moonbit";
              let text = "";
              for (const sgf of decodeProtoFields(sf.value)) {
                if (sgf.fieldNum === 4 && sgf.wireType === 2) lang = sgf.value.toString("utf-8");
                else if (sgf.fieldNum === 5 && sgf.wireType === 2) text = sgf.value.toString("utf-8");
              }
              if (text) sym.signature_documentation = { language: lang, text };
            }
          }
          doc.symbols.push(sym);
        } else if (df.fieldNum === 4 && df.wireType === 2) {
          doc.language = df.value.toString("utf-8");
        } else if (df.fieldNum === 6 && df.wireType === 0) {
          doc.position_encoding = df.value;
        }
      }
      documents.push(doc);
    }
  }
  return { metadata, documents, external_symbols: [] };
}

function buildIndexedScip(rawIndex, sourcePath, format, workspaceRoot) {
  const docsByPath = new Map();
  const symbolsById = new Map();
  const definitionsBySymbol = new Map();
  const occurrencesBySymbol = new Map();
  const allSymbols = [];

  const documents = Array.isArray(rawIndex.documents) ? rawIndex.documents : [];
  for (const rawDoc of documents) {
    const relPath = normalizeRelPath(rawDoc.relative_path, workspaceRoot);
    const normalizedOccs = (Array.isArray(rawDoc.occurrences) ? rawDoc.occurrences : []).map((occ) => ({
      symbol: String(occ.symbol || ""),
      symbolRoles: Number(occ.symbol_roles || 0),
      range: normalizeScipRange(occ),
      relativePath: relPath,
    }));

    const symList = Array.isArray(rawDoc.symbols) ? rawDoc.symbols : [];
    const docEntry = {
      relativePath: relPath,
      language: rawDoc.language || "moonbit",
      positionEncoding: Number(rawDoc.position_encoding || 1),
      symbols: symList,
      occurrences: normalizedOccs,
    };
    docsByPath.set(relPath, docEntry);

    for (const occ of normalizedOccs) {
      if (!occ.symbol) continue;
      if (!occurrencesBySymbol.has(occ.symbol)) occurrencesBySymbol.set(occ.symbol, []);
      occurrencesBySymbol.get(occ.symbol).push(occ);
      if ((occ.symbolRoles & SCIP_ROLE_DEFINITION) !== 0) {
        if (!definitionsBySymbol.has(occ.symbol)) definitionsBySymbol.set(occ.symbol, []);
        definitionsBySymbol.get(occ.symbol).push(occ);
      }
    }

    for (const sym of symList) {
      if (!sym || !sym.symbol) continue;
      const sigText = sym.signature_documentation && sym.signature_documentation.text
        ? String(sym.signature_documentation.text)
        : "";
      const defs = definitionsBySymbol.get(sym.symbol) || [];
      const entry = {
        symbol: String(sym.symbol),
        displayName: String(sym.display_name || sym.symbol),
        kind: Number(sym.kind || 0),
        kindName: SCIP_KIND_NAMES[Number(sym.kind || 0)] || "symbol",
        signature: sigText,
        documentation: Array.isArray(sym.documentation) ? sym.documentation.map(String) : [],
        relativePath: relPath,
        definitionRange: defs.length > 0 ? defs[0].range : null,
      };
      symbolsById.set(entry.symbol, entry);
      allSymbols.push(entry);
    }
  }

  // Ensure definitionRange is populated if symbols appeared before occurrences in raw order
  for (const entry of allSymbols) {
    if (!entry.definitionRange) {
      const defs = definitionsBySymbol.get(entry.symbol) || [];
      if (defs.length > 0) {
        entry.definitionRange = defs[0].range;
      }
    }
  }
  allSymbols.sort((a, b) => a.symbol.localeCompare(b.symbol));

  return {
    sourcePath,
    format,
    workspaceRoot,
    metadata: rawIndex.metadata || {
      version: 0,
      tool_info: { name: "", version: "", arguments: [] },
      project_root: "",
      text_document_encoding: 1,
    },
    documents: Array.from(docsByPath.values()),
    docsByPath,
    symbolsById,
    definitionsBySymbol,
    occurrencesBySymbol,
    allSymbols,
  };
}

/**
 * Load and cache a SCIP index from `.agentic/index.scip.json` or binary `.agentic/index.scip`.
 */
function loadScipIndex(workspaceRoot, indexPathOverride, binaryPathOverride) {
  const root = workspaceRoot || process.cwd();
  const candidates = [];
  if (indexPathOverride) {
    candidates.push(path.isAbsolute(indexPathOverride) ? indexPathOverride : path.join(root, indexPathOverride));
  } else {
    candidates.push(path.join(root, ".agentic", "index.scip.json"));
  }
  if (binaryPathOverride) {
    candidates.push(path.isAbsolute(binaryPathOverride) ? binaryPathOverride : path.join(root, binaryPathOverride));
  } else if (!indexPathOverride || !indexPathOverride.endsWith(".scip")) {
    candidates.push(path.join(root, ".agentic", "index.scip"));
  }

  let resolvedPath = null;
  for (const cand of candidates) {
    if (cand && fs.existsSync(cand)) {
      resolvedPath = cand;
      break;
    }
  }
  if (!resolvedPath) {
    return null;
  }

  const stat = fs.statSync(resolvedPath);
  const cached = scipIndexCache.get(resolvedPath);
  if (cached && cached.mtimeMs === stat.mtimeMs && cached.size === stat.size) {
    return cached.index;
  }

  const buf = fs.readFileSync(resolvedPath);
  let format = "scip-json";
  let rawIndex;
  const trimmedHead = buf.subarray(0, Math.min(buf.length, 32)).toString("utf-8").trimStart();
  if (resolvedPath.endsWith(".scip") && !trimmedHead.startsWith("{")) {
    format = "scip-protobuf";
    rawIndex = decodeScipProtobuf(buf);
  } else if (trimmedHead.startsWith("{")) {
    format = "scip-json";
    rawIndex = JSON.parse(buf.toString("utf-8"));
  } else {
    format = "scip-protobuf";
    rawIndex = decodeScipProtobuf(buf);
  }

  const indexed = buildIndexedScip(rawIndex, resolvedPath, format, root);
  scipIndexCache.set(resolvedPath, { mtimeMs: stat.mtimeMs, size: stat.size, index: indexed });
  return indexed;
}

function rangeMatchScore(range, line, character) {
  if (line < range.startLine || line > range.endLine) return null;
  if (line === range.startLine && character < range.startChar) return null;
  if (line === range.endLine && character > range.endChar) return null;
  const boundaryPenalty =
    line === range.endLine &&
    character === range.endChar &&
    !(range.startLine === range.endLine && range.startChar === range.endChar)
      ? 1
      : 0;
  const lineSpan = range.endLine - range.startLine;
  const colSpan = range.startLine === range.endLine ? range.endChar - range.startChar : 1000000;
  return [boundaryPenalty, lineSpan, colSpan];
}

function findOccurrenceAt(index, relativePath, line, character) {
  if (!index) return null;
  const normPath = normalizeRelPath(relativePath, index.workspaceRoot);
  const doc = index.docsByPath.get(normPath);
  if (!doc) return null;

  let bestOcc = null;
  let bestScore = null;
  for (const occ of doc.occurrences) {
    const score = rangeMatchScore(occ.range, line, character);
    if (!score) continue;
    if (
      !bestScore ||
      score[0] < bestScore[0] ||
      (score[0] === bestScore[0] && score[1] < bestScore[1]) ||
      (score[0] === bestScore[0] && score[1] === bestScore[1] && score[2] < bestScore[2])
    ) {
      bestScore = score;
      bestOcc = occ;
    }
  }
  return bestOcc;
}

/**
 * Go-to-Definition lookup from a source position `(relativePath, line, character)`.
 */
function lookupDefinitionAt(index, relativePath, line, character) {
  const occ = findOccurrenceAt(index, relativePath, line, character);
  if (!occ) return null;
  const defs = index.definitionsBySymbol.get(occ.symbol) || [];
  const info = index.symbolsById.get(occ.symbol) || null;
  if (defs.length === 0) {
    return {
      symbol: occ.symbol,
      symbolInfo: info,
      occurrence: occ,
      definition: occ,
      definitions: [occ],
    };
  }
  return {
    symbol: occ.symbol,
    symbolInfo: info,
    occurrence: occ,
    definition: defs[0],
    definitions: defs.slice(),
  };
}

/**
 * Find references for a SCIP symbol string, display name, or `{ relativePath, line, character }`.
 */
function findReferencesForSymbol(index, symbolOrPos, options = {}) {
  if (!index) return [];
  const includeDeclaration = Boolean(options.includeDeclaration);
  let targetSymbols = new Set();

  if (typeof symbolOrPos === "string") {
    if (index.occurrencesBySymbol.has(symbolOrPos) || index.symbolsById.has(symbolOrPos)) {
      targetSymbols.add(symbolOrPos);
    } else {
      for (const s of index.allSymbols) {
        if (s.displayName === symbolOrPos || s.symbol === symbolOrPos) {
          targetSymbols.add(s.symbol);
        }
      }
    }
  } else if (symbolOrPos && typeof symbolOrPos === "object") {
    const occ = findOccurrenceAt(
      index,
      symbolOrPos.relativePath,
      symbolOrPos.line,
      symbolOrPos.character,
    );
    if (occ) targetSymbols.add(occ.symbol);
  }

  const results = [];
  for (const sym of targetSymbols) {
    const occs = index.occurrencesBySymbol.get(sym) || [];
    for (const occ of occs) {
      const isDef = (occ.symbolRoles & SCIP_ROLE_DEFINITION) !== 0;
      if (!isDef || includeDeclaration) {
        results.push(occ);
      }
    }
  }
  results.sort((a, b) => {
    const pc = a.relativePath.localeCompare(b.relativePath);
    if (pc !== 0) return pc;
    if (a.range.startLine !== b.range.startLine) return a.range.startLine - b.range.startLine;
    return a.range.startChar - b.range.startChar;
  });
  return results;
}

/**
 * Hover documentation & signature lookup at `(relativePath, line, character)`.
 */
function getHoverInfoAt(index, relativePath, line, character) {
  const occ = findOccurrenceAt(index, relativePath, line, character);
  if (!occ) return null;
  const info = index.symbolsById.get(occ.symbol);
  const defs = index.definitionsBySymbol.get(occ.symbol) || [];
  const signature = info ? info.signature : "";
  const documentation = info ? info.documentation : [];
  const displayName = info ? info.displayName : occ.symbol;
  const kindName = info ? info.kindName : "symbol";

  const mdLines = [];
  if (signature) {
    mdLines.push("```moonbit\n" + signature + "\n```");
  } else {
    mdLines.push(`\`${kindName} ${displayName}\``);
  }
  for (const docLine of documentation) {
    if (docLine) mdLines.push(docLine);
  }
  mdLines.push(`*SCIP:* \`${occ.symbol}\``);

  return {
    symbol: occ.symbol,
    displayName,
    kind: info ? info.kind : 0,
    kindName,
    signature,
    documentation,
    range: occ.range,
    definedIn: defs.length > 0 ? defs[0] : null,
    markdown: mdLines.join("\n\n"),
  };
}

/**
 * Workspace symbol search over all symbols in the SCIP index.
 */
function searchWorkspaceSymbols(index, query) {
  if (!index) return [];
  const q = String(query || "").trim().toLowerCase();
  const out = [];
  for (const entry of index.allSymbols) {
    const match =
      q.length === 0 ||
      entry.displayName.toLowerCase().includes(q) ||
      entry.symbol.toLowerCase().includes(q) ||
      entry.signature.toLowerCase().includes(q);
    if (match) {
      out.push(entry);
    }
  }
  return out;
}

function summarizeScipIndex(index) {
  if (!index) return null;
  let occurrenceCount = 0;
  let definitionCount = 0;
  let referenceCount = 0;
  for (const doc of index.documents) {
    for (const occ of doc.occurrences) {
      occurrenceCount += 1;
      if ((occ.symbolRoles & SCIP_ROLE_DEFINITION) !== 0) {
        definitionCount += 1;
      } else {
        referenceCount += 1;
      }
    }
  }
  return {
    sourcePath: index.sourcePath,
    format: index.format,
    toolName: (index.metadata.tool_info && index.metadata.tool_info.name) || "",
    toolVersion: (index.metadata.tool_info && index.metadata.tool_info.version) || "",
    projectRoot: index.metadata.project_root || "",
    documentCount: index.documents.length,
    symbolCount: index.allSymbols.length,
    occurrenceCount,
    definitionCount,
    referenceCount,
  };
}

function toVscodeRange(vscode, r) {
  if (vscode && typeof vscode.Range === "function") {
    return new vscode.Range(r.startLine, r.startChar, r.endLine, r.endChar);
  }
  return {
    start: { line: r.startLine, character: r.startChar },
    end: { line: r.endLine, character: r.endChar },
  };
}

function toVscodeUri(vscode, root, relPath) {
  const abs = path.isAbsolute(relPath) ? relPath : path.join(root, relPath);
  if (vscode && vscode.Uri && typeof vscode.Uri.file === "function") {
    return vscode.Uri.file(abs);
  }
  return { fsPath: abs, path: abs, scheme: "file" };
}

function toVscodeLocation(vscode, root, occ) {
  const uri = toVscodeUri(vscode, root, occ.relativePath);
  const range = toVscodeRange(vscode, occ.range);
  if (vscode && typeof vscode.Location === "function") {
    return new vscode.Location(uri, range);
  }
  return { uri, range, symbol: occ.symbol };
}

function toVscodeSymbolKind(vscode, scipKind) {
  const sk = vscode && vscode.SymbolKind ? vscode.SymbolKind : null;
  if (!sk) return scipKind;
  switch (scipKind) {
    case 8: return sk.Constant ?? 13;
    case 11: return sk.Enum ?? 9;
    case 17: return sk.Function ?? 11;
    case 20: return sk.Interface ?? 10;
    case 26: return sk.Method ?? 5;
    case 35: return sk.Package ?? 3;
    case 49: return sk.Struct ?? 22;
    case 53: return sk.Interface ?? 10;
    case 54: return sk.Class ?? 4;
    case 55: return sk.TypeParameter ?? 25;
    case 60: return sk.Variable ?? 12;
    case 63: return sk.Class ?? 4;
    default: return sk.Function ?? 11;
  }
}

function buildToolEnv() {
  const env = { ...process.env };
  const moonBin = path.join(os.homedir(), ".moon", "bin");
  const curPath = env.PATH || "";
  if (fs.existsSync(moonBin) && !curPath.split(path.delimiter).includes(moonBin)) {
    env.PATH = curPath ? `${moonBin}${path.delimiter}${curPath}` : moonBin;
  }
  return env;
}

function resolveSarifBridge(sarifArgs, defaultCwd) {
  const modDir = path.join(__dirname, "sarif_mbt");
  const nativeCandidates = [
    path.join(modDir, "_build", "native", "release", "build", "cmd", "cmd.exe"),
    path.join(modDir, "_build", "native", "debug", "build", "cmd", "cmd.exe"),
  ];
  for (const bin of nativeCandidates) {
    if (fs.existsSync(bin)) {
      return { cmd: bin, args: sarifArgs, cwd: defaultCwd };
    }
  }
  const jsCandidates = [
    path.join(modDir, "_build", "js", "release", "build", "cmd", "cmd.js"),
    path.join(modDir, "_build", "js", "debug", "build", "cmd", "cmd.js"),
  ];
  for (const jsFile of jsCandidates) {
    if (fs.existsSync(jsFile)) {
      return { cmd: process.execPath, args: [jsFile, ...sarifArgs], cwd: defaultCwd };
    }
  }
  const moonHomeBin = path.join(os.homedir(), ".moon", "bin", "moon");
  const moonCmd = fs.existsSync(moonHomeBin) ? moonHomeBin : "moon";
  return {
    cmd: moonCmd,
    args: ["run", "--target", "native", "cmd", "--", ...sarifArgs],
    cwd: modDir,
  };
}

function runProcess(cmd, args, cwd) {
  return new Promise((resolve, reject) => {
    execFile(cmd, args, { cwd, env: buildToolEnv(), maxBuffer: 8 * 1024 * 1024 }, (err, stdout, stderr) => {
      if (err) {
        reject(new Error((stderr || stdout || err.message).trim()));
      } else {
        resolve(stdout);
      }
    });
  });
}

function resolveWorkspaceRoot(vscode) {
  const folders = vscode.workspace && vscode.workspace.workspaceFolders;
  if (folders && folders.length > 0 && folders[0].uri && folders[0].uri.fsPath) {
    return folders[0].uri.fsPath;
  }
  return process.cwd();
}

function loadWorkspaceScip(vscode, indexPathArg) {
  const root = resolveWorkspaceRoot(vscode);
  const cfg = vscode.workspace.getConfiguration("agentic");
  const scipJsonRel = indexPathArg || cfg.get("scipOutputPath", ".agentic/index.scip.json");
  const scipBinRel = cfg.get("scipBinaryPath", ".agentic/index.scip");
  return loadScipIndex(root, scipJsonRel, scipBinRel);
}

function activate(context, vscodeOverride) {
  const vscode = vscodeOverride || require("vscode");
  const output = vscode.window.createOutputChannel("Selûne Agentic");
  const registered = [];
  const registeredProviders = [];

  for (const spec of COMMAND_SPECS) {
    const disposable = vscode.commands.registerCommand(spec.id, async (argValue) => {
      const root = resolveWorkspaceRoot(vscode);
      const cfg = vscode.workspace.getConfiguration("agentic");
      const cliRel = cfg.get("cliPath", "libs/cli/bin/agentic");
      const cliPath = path.isAbsolute(cliRel) ? cliRel : path.join(root, cliRel);

      if (spec.scipCommand === "inspectIndex") {
        const indexPath = typeof argValue === "string" ? argValue : undefined;
        const idx = loadWorkspaceScip(vscode, indexPath);
        if (!idx) {
          const msg = `[${spec.id}] No SCIP index found at configured scipOutputPath/scipBinaryPath`;
          output.appendLine(msg);
          return { ok: false, error: msg };
        }
        const summary = summarizeScipIndex(idx);
        output.appendLine(
          `[${spec.id}] Loaded ${summary.format} (${summary.sourcePath}): ${summary.documentCount} docs, ${summary.symbolCount} symbols, ${summary.definitionCount} defs, ${summary.referenceCount} refs`,
        );
        return { ok: true, summary, symbols: idx.allSymbols };
      }

      if (spec.scipCommand === "openDefinition") {
        const opts = argValue && typeof argValue === "object" ? argValue : {};
        const idx = loadWorkspaceScip(vscode, opts.indexPath);
        if (!idx) {
          const msg = `[${spec.id}] No SCIP index available to resolve definition`;
          output.appendLine(msg);
          return null;
        }
        let resolved = null;
        if (opts.relativePath !== undefined && opts.line !== undefined) {
          resolved = lookupDefinitionAt(idx, opts.relativePath, Number(opts.line), Number(opts.character || 0));
        } else if (typeof argValue === "string" && argValue.trim()) {
          const matches = searchWorkspaceSymbols(idx, argValue.trim());
          if (matches.length > 0) {
            const m = matches[0];
            const defs = idx.definitionsBySymbol.get(m.symbol) || [];
            resolved = {
              symbol: m.symbol,
              symbolInfo: m,
              definition: defs[0] || {
                relativePath: m.relativePath,
                range: m.definitionRange || { startLine: 0, startChar: 0, endLine: 0, endChar: 0 },
                symbol: m.symbol,
                symbolRoles: SCIP_ROLE_DEFINITION,
              },
              definitions: defs,
            };
          }
        } else if (vscode.window && vscode.window.activeTextEditor) {
          const ed = vscode.window.activeTextEditor;
          const rel = normalizeRelPath(ed.document.uri.fsPath, root);
          const pos = ed.selection && ed.selection.active ? ed.selection.active : { line: 0, character: 0 };
          resolved = lookupDefinitionAt(idx, rel, pos.line, pos.character);
        } else if (vscode.window && typeof vscode.window.showInputBox === "function") {
          const query = await vscode.window.showInputBox({ prompt: "SCIP symbol or name to open definition" });
          if (!query) return null;
          const matches = searchWorkspaceSymbols(idx, query);
          if (matches.length > 0) {
            const m = matches[0];
            const defs = idx.definitionsBySymbol.get(m.symbol) || [];
            resolved = {
              symbol: m.symbol,
              symbolInfo: m,
              definition: defs[0] || {
                relativePath: m.relativePath,
                range: m.definitionRange || { startLine: 0, startChar: 0, endLine: 0, endChar: 0 },
                symbol: m.symbol,
                symbolRoles: SCIP_ROLE_DEFINITION,
              },
              definitions: defs,
            };
          }
        }

        if (!resolved || !resolved.definition) {
          output.appendLine(`[${spec.id}] No SCIP definition resolved`);
          return null;
        }
        const defLoc = toVscodeLocation(vscode, root, resolved.definition);
        if (
          vscode.workspace &&
          typeof vscode.workspace.openTextDocument === "function" &&
          vscode.window &&
          typeof vscode.window.showTextDocument === "function"
        ) {
          const doc = await vscode.workspace.openTextDocument(defLoc.uri);
          await vscode.window.showTextDocument(doc, { selection: defLoc.range });
        }
        output.appendLine(
          `[${spec.id}] Opened ${resolved.symbol} at ${resolved.definition.relativePath}:${resolved.definition.range.startLine}:${resolved.definition.range.startChar}`,
        );
        return {
          symbol: resolved.symbol,
          symbolInfo: resolved.symbolInfo,
          definition: resolved.definition,
          location: defLoc,
        };
      }

      if (spec.sarifBridge) {
        const outRel = argValue || cfg.get(spec.configKey, spec.defaultVal);
        const outAbs = path.isAbsolute(outRel) ? outRel : path.join(root, outRel);
        const inv = resolveSarifBridge(["--repo", root, "--out", outAbs], root);
        const out = await runProcess(inv.cmd, inv.args, inv.cwd);
        output.appendLine(`[${spec.id}] wrote SARIF 2.1.0 to ${outAbs}`);
        return { command: spec.id, outputPath: outAbs, raw: out };
      }

      let value = argValue;
      if (!value && spec.prompt) {
        value = await vscode.window.showInputBox({ prompt: spec.prompt });
        if (!value) return null;
      } else if (!value && spec.configKey) {
        value = cfg.get(spec.configKey, spec.defaultVal);
      }

      const args = ["--repo", root, ...spec.cli, String(value)];
      const stdout = await runProcess(cliPath, args, root);
      output.appendLine(`[${spec.id}] ${stdout.trim()}`);
      if (spec.id === "agentic.exportScip") {
        const outAbs = path.isAbsolute(String(value)) ? String(value) : path.join(root, String(value));
        clearScipCache(outAbs);
        if (fs.existsSync(outAbs)) {
          const loaded = loadScipIndex(root, outAbs);
          if (loaded) {
            const sum = summarizeScipIndex(loaded);
            output.appendLine(
              `[${spec.id}] Cached SCIP index (${sum.documentCount} docs, ${sum.symbolCount} symbols, ${sum.referenceCount} refs)`,
            );
          }
        }
      }
      return stdout;
    });

    registered.push(spec.id);
    if (context && Array.isArray(context.subscriptions)) {
      context.subscriptions.push(disposable);
    }
  }

  // Register live SCIP language providers (Definition, References, Hover, WorkspaceSymbol)
  if (vscode.languages) {
    const selector = [{ language: "moonbit" }, { pattern: "**/*.mbt" }];

    if (typeof vscode.languages.registerDefinitionProvider === "function") {
      const defDisp = vscode.languages.registerDefinitionProvider(selector, {
        provideDefinition(document, position) {
          const root = resolveWorkspaceRoot(vscode);
          const idx = loadWorkspaceScip(vscode);
          if (!idx) return null;
          const rel = normalizeRelPath(document.uri.fsPath, root);
          const hit = lookupDefinitionAt(idx, rel, position.line, position.character);
          if (!hit || !hit.definitions || hit.definitions.length === 0) return null;
          const locs = hit.definitions.map((d) => toVscodeLocation(vscode, root, d));
          return locs.length === 1 ? locs[0] : locs;
        },
      });
      registeredProviders.push("DefinitionProvider");
      if (context && Array.isArray(context.subscriptions)) context.subscriptions.push(defDisp);
    }

    if (typeof vscode.languages.registerReferenceProvider === "function") {
      const refDisp = vscode.languages.registerReferenceProvider(selector, {
        provideReferences(document, position, refContext) {
          const root = resolveWorkspaceRoot(vscode);
          const idx = loadWorkspaceScip(vscode);
          if (!idx) return [];
          const rel = normalizeRelPath(document.uri.fsPath, root);
          const refs = findReferencesForSymbol(
            idx,
            { relativePath: rel, line: position.line, character: position.character },
            { includeDeclaration: Boolean(refContext && refContext.includeDeclaration) },
          );
          return refs.map((r) => toVscodeLocation(vscode, root, r));
        },
      });
      registeredProviders.push("ReferenceProvider");
      if (context && Array.isArray(context.subscriptions)) context.subscriptions.push(refDisp);
    }

    if (typeof vscode.languages.registerHoverProvider === "function") {
      const hoverDisp = vscode.languages.registerHoverProvider(selector, {
        provideHover(document, position) {
          const root = resolveWorkspaceRoot(vscode);
          const idx = loadWorkspaceScip(vscode);
          if (!idx) return null;
          const rel = normalizeRelPath(document.uri.fsPath, root);
          const hover = getHoverInfoAt(idx, rel, position.line, position.character);
          if (!hover) return null;
          const range = toVscodeRange(vscode, hover.range);
          const md =
            typeof vscode.MarkdownString === "function"
              ? new vscode.MarkdownString(hover.markdown)
              : { value: hover.markdown };
          if (typeof vscode.Hover === "function") {
            return new vscode.Hover(md, range);
          }
          return { contents: [md], range, hover };
        },
      });
      registeredProviders.push("HoverProvider");
      if (context && Array.isArray(context.subscriptions)) context.subscriptions.push(hoverDisp);
    }

    if (typeof vscode.languages.registerWorkspaceSymbolProvider === "function") {
      const wsDisp = vscode.languages.registerWorkspaceSymbolProvider({
        provideWorkspaceSymbols(query) {
          const root = resolveWorkspaceRoot(vscode);
          const idx = loadWorkspaceScip(vscode);
          if (!idx) return [];
          const matches = searchWorkspaceSymbols(idx, query);
          return matches.map((m) => {
            const loc = toVscodeLocation(vscode, root, {
              relativePath: m.relativePath,
              range: m.definitionRange || { startLine: 0, startChar: 0, endLine: 0, endChar: 0 },
              symbol: m.symbol,
            });
            const kind = toVscodeSymbolKind(vscode, m.kind);
            if (typeof vscode.SymbolInformation === "function") {
              return new vscode.SymbolInformation(m.displayName, kind, m.relativePath, loc);
            }
            return {
              name: m.displayName,
              kind,
              containerName: m.relativePath,
              location: loc,
              symbol: m.symbol,
            };
          });
        },
      });
      registeredProviders.push("WorkspaceSymbolProvider");
      if (context && Array.isArray(context.subscriptions)) context.subscriptions.push(wsDisp);
    }
  }

  return {
    registeredCommands: registered,
    registeredProviders,
    outputChannel: output,
  };
}

function deactivate() {
  clearScipCache();
}

module.exports = {
  activate,
  deactivate,
  COMMAND_SPECS,
  SCIP_ROLE_DEFINITION,
  SCIP_ROLE_IMPORT,
  SCIP_ROLE_READ_ACCESS,
  SCIP_ROLE_TEST,
  loadScipIndex,
  clearScipCache,
  decodeScipProtobuf,
  lookupDefinitionAt,
  findReferencesForSymbol,
  getHoverInfoAt,
  searchWorkspaceSymbols,
  summarizeScipIndex,
};
