"use strict";

/**
 * Selûne (MoonBit Agentic Platform) Thin VS Code / OpenVSX Extension Entry Point.
 * Registers all declared commands in package.json and delegates to the pinned
 * `agentic` CLI + SARIF 2.1.0 bridge without embedding editor-side state.
 */

const { execFile } = require("child_process");
const fs = require("fs");
const os = require("os");
const path = require("path");

const COMMAND_SPECS = [
  { id: "agentic.findSymbol", cli: ["find", "--name"], prompt: "Symbol name or pattern (e.g. auth.verify)" },
  { id: "agentic.impactAnalysis", cli: ["impact", "--def"], prompt: "LogicalDefId (e.g. def:packages/auth/fn/verify)" },
  { id: "agentic.showEvidence", cli: ["evidence", "--subject"], prompt: "Subject ID (candidate, closure, revision, def, or all)" },
  { id: "agentic.buildContextPack", cli: ["context", "build", "--task"], prompt: "Task description for bounded context pack" },
  { id: "agentic.exportScip", cli: ["export-scip", "--out"], configKey: "scipOutputPath", defaultVal: ".agentic/index.scip.json" },
  { id: "agentic.exportSarif", sarifBridge: true, configKey: "sarifOutputPath", defaultVal: ".agentic/diagnostics.sarif.json" },
];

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

function activate(context, vscodeOverride) {
  const vscode = vscodeOverride || require("vscode");
  const output = vscode.window.createOutputChannel("Selûne Agentic");
  const registered = [];

  for (const spec of COMMAND_SPECS) {
    const disposable = vscode.commands.registerCommand(spec.id, async (argValue) => {
      const root = resolveWorkspaceRoot(vscode);
      const cfg = vscode.workspace.getConfiguration("agentic");
      const cliRel = cfg.get("cliPath", "libs/cli/bin/agentic");
      const cliPath = path.isAbsolute(cliRel) ? cliRel : path.join(root, cliRel);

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
      return stdout;
    });

    registered.push(spec.id);
    if (context && Array.isArray(context.subscriptions)) {
      context.subscriptions.push(disposable);
    }
  }

  return { registeredCommands: registered, outputChannel: output };
}

function deactivate() {}

module.exports = { activate, deactivate, COMMAND_SPECS };
