#!/usr/bin/env node
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";

const require = createRequire(import.meta.url);
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const pkg = JSON.parse(fs.readFileSync(path.join(__dirname, "package.json"), "utf-8"));
const ext = require(path.join(__dirname, "extension.js"));

assert.equal(pkg.main, "./extension.js", "package.json must declare main entry point");
const declaredIds = pkg.contributes.commands.map((c) => c.command).sort();

const registeredMap = new Map();
const logs = [];
const mockVscode = {
  workspace: {
    workspaceFolders: [{ uri: { fsPath: path.resolve(__dirname, "..", "..") } }],
    getConfiguration: () => ({
      get: (_k, dflt) => dflt,
    }),
  },
  window: {
    createOutputChannel: (name) => ({
      name,
      appendLine: (line) => logs.push(line),
    }),
    showInputBox: async () => "all",
  },
  commands: {
    registerCommand: (id, handler) => {
      registeredMap.set(id, handler);
      return { dispose: () => registeredMap.delete(id) };
    },
  },
};

const ctx = { subscriptions: [] };
const res = ext.activate(ctx, mockVscode);

assert.deepEqual([...res.registeredCommands].sort(), declaredIds, "All package.json commands must be registered");
assert.equal(ctx.subscriptions.length, declaredIds.length, "All command disposables must be tracked");

// Execute SARIF command live into temp path and verify valid SARIF 2.1.0 output
const tmpOut = path.join("/tmp", `selune-ext-test-${process.pid}.sarif.json`);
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
ext.deactivate();
console.log(`PASS: editor-ide-plugin activated and verified ${declaredIds.length} commands + live SARIF 2.1.0 export.`);
