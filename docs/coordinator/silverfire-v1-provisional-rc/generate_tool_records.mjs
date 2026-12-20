#!/usr/bin/env node
/**
 * Silverfire v1.0.0 Installed-Tool Result Record Generator (T17 / W4-10)
 *
 * Pure Node ESM, zero Python. Runs all 10 installed formal tools LIVE against
 * real git-tracked repository inputs, builds libs/mars (`mars1`) with
 * `--frozen --deny-warn --target native --release` into an isolated temp dir
 * (cleaned up in `finally`), and emits 10 `silverfire-tool-result-record/1`
 * JSON files bound to (--base-commit, base_tree, --run-id, input_sha256,
 * executable, command, exit_code, verdict, output_excerpt, record_sha256).
 *
 * Usage:
 *   node docs/coordinator/silverfire-v1-provisional-rc/generate_tool_records.mjs \
 *     --base-commit <40-hex> --run-id <id> --out-dir <repo-rel-dir> [--repo-root <dir>]
 */

import fs from "node:fs";
import path from "node:path";
import os from "node:os";
import crypto from "node:crypto";
import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const DEFAULT_REPO_ROOT = path.resolve(__dirname, "..", "..", "..");
const DEFAULT_OUT_DIR =
  "docs/evidence/silverfire-v1-provisional-rc/installed-tools";
const GAMEPLAN_REL_PATH = "coordinator/silverfire-v1/gameplan.json";
const TOOL_RECORD_SCHEMA = "silverfire-tool-result-record/1";
const HEX40_RE = /^[0-9a-f]{40}$/;
const ZERO_HEX40 = "0".repeat(40);
const ANSI_RE = /\x1B\[[0-9;?]*[ -/]*[@-~]/g;

function stripAnsi(s) {
  return String(s || "").replace(ANSI_RE, "");
}

function sha256Buffer(buf) {
  return crypto.createHash("sha256").update(buf).digest("hex");
}

function sha256File(filePath) {
  return sha256Buffer(fs.readFileSync(filePath));
}

function gitRunBuffer(repoRoot, args) {
  const res = spawnSync("git", ["-C", repoRoot, ...args], {
    cwd: repoRoot,
    env: buildToolEnv(),
    maxBuffer: 32 * 1024 * 1024,
    timeout: 30000,
  });
  return {
    status: typeof res.status === "number" ? res.status : -1,
    stdout: res.stdout || Buffer.alloc(0),
    stderr: res.stderr ? res.stderr.toString("utf8") : "",
    error: res.error || null,
  };
}

function gitListTreeFiles(repoRoot, commit, relDir) {
  const res = gitRun(repoRoot, ["ls-tree", "-r", "--name-only", commit, "--", relDir]);
  if (res.status !== 0) {
    throw new Error(`git ls-tree failed for ${commit}:${relDir}: ${res.stderr || res.stdout}`);
  }
  return res.stdout
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter(Boolean)
    .sort();
}

function gitShowFileBuffer(repoRoot, commit, relPath) {
  const res = gitRunBuffer(repoRoot, ["show", `${commit}:${relPath}`]);
  if (res.status !== 0) {
    throw new Error(`git show failed for ${commit}:${relPath}: ${res.stderr}`);
  }
  return res.stdout;
}

function findEnclosingMoonModRelDir(repoRoot, inputRelPath, baseCommit) {
  let cur = path.posix.dirname(inputRelPath);
  while (cur && cur !== ".") {
    const candidates = [
      path.posix.join(cur, "moon.mod"),
      path.posix.join(cur, "moon.mod.json"),
    ];
    for (const c of candidates) {
      const check = gitRun(repoRoot, ["cat-file", "-e", `${baseCommit}:${c}`]);
      if (check.status === 0) return cur;
    }
    const parent = path.posix.dirname(cur);
    if (parent === cur) break;
    cur = parent;
  }
  throw new Error(`No moon.mod/moon.mod.json encloses '${inputRelPath}' in ${baseCommit}`);
}

function discoverToolInputPaths(toolId, inputRelPath, repoRoot, baseCommit) {
  const paths = new Set([inputRelPath]);
  if (toolId === "moon-prove") {
    const modDirRel = findEnclosingMoonModRelDir(repoRoot, inputRelPath, baseCommit);
    const modFiles = gitListTreeFiles(repoRoot, baseCommit, modDirRel).filter(
      (p) => !p.includes("/_build/") && !p.includes("/.mooncakes/")
    );
    for (const p of modFiles) paths.add(p);
  } else if (toolId === "openspec") {
    const m = /^openspec\/changes\/([^/]+)\//.exec(inputRelPath);
    if (!m) throw new Error(`Invalid openspec input_path '${inputRelPath}'`);
    const changeDirRel = `openspec/changes/${m[1]}`;
    for (const p of gitListTreeFiles(repoRoot, baseCommit, changeDirRel)) {
      paths.add(p);
    }
  } else if (toolId === "mars") {
    const queue = [inputRelPath];
    const visited = new Set();
    while (queue.length > 0) {
      const cur = queue.shift();
      if (visited.has(cur)) continue;
      visited.add(cur);
      paths.add(cur);
      const src = gitShowFileBuffer(repoRoot, baseCommit, cur).toString("utf8");
      const dir = path.posix.dirname(cur);
      const importRe = /^\s*import\s+\S+\s+from\s+"([^"]+)"/gm;
      let match;
      while ((match = importRe.exec(src)) !== null) {
        const joined = path.posix.normalize(
          dir === "." ? match[1] : path.posix.join(dir, match[1])
        );
        validateSafeRelPath(joined, "mars import");
        if (!visited.has(joined)) queue.push(joined);
      }
    }
  } else if (toolId === "drwatt") {
    const raw = gitShowFileBuffer(repoRoot, baseCommit, inputRelPath).toString("utf8");
    const parsed = JSON.parse(raw);
    JSON.stringify(parsed, (_k, v) => {
      if (
        typeof v === "string" &&
        (v.startsWith("specifications/") || v.startsWith("openspec/"))
      ) {
        const rel = v.split("#")[0];
        validateSafeRelPath(rel, "drwatt source ref");
        paths.add(rel);
      }
      return v;
    });
  } else if (toolId === "lean4") {
    const src = gitShowFileBuffer(repoRoot, baseCommit, inputRelPath).toString("utf8");
    if (/^\s*import\s+MarsAudit\b/m.test(src)) {
      paths.add("libs/mars/lean/MarsAudit.lean");
    }
  } else if (toolId === "quint") {
    const queue = [inputRelPath];
    const visited = new Set();
    while (queue.length > 0) {
      const cur = queue.shift();
      if (visited.has(cur)) continue;
      visited.add(cur);
      paths.add(cur);
      const src = gitShowFileBuffer(repoRoot, baseCommit, cur).toString("utf8");
      const dir = path.posix.dirname(cur);
      const importRe = /^\s*import\s+[^\n]*\bfrom\s+"([^"]+)"/gm;
      let match;
      while ((match = importRe.exec(src)) !== null) {
        const rawRef = match[1].endsWith(".qnt") ? match[1] : `${match[1]}.qnt`;
        const joined = path.posix.normalize(
          dir === "." ? rawRef : path.posix.join(dir, rawRef)
        );
        validateSafeRelPath(joined, "quint import");
        if (!visited.has(joined)) queue.push(joined);
      }
    }
  } else if (toolId === "cbmc") {
    const queue = [inputRelPath];
    const visited = new Set();
    while (queue.length > 0) {
      const cur = queue.shift();
      if (visited.has(cur)) continue;
      visited.add(cur);
      paths.add(cur);
      const src = gitShowFileBuffer(repoRoot, baseCommit, cur).toString("utf8");
      const dir = path.posix.dirname(cur);
      const incRe = /^\s*#\s*include\s+"([^"]+)"/gm;
      let match;
      while ((match = incRe.exec(src)) !== null) {
        const joined = path.posix.normalize(
          dir === "." ? match[1] : path.posix.join(dir, match[1])
        );
        validateSafeRelPath(joined, "cbmc include");
        if (!visited.has(joined)) queue.push(joined);
      }
    }
  }
  return [...paths].sort();
}

function collectAndMaterializeVerifiedInputs(toolId, inputRelPath, repoRoot, baseCommit, targetRoot) {
  const inputPaths = discoverToolInputPaths(toolId, inputRelPath, repoRoot, baseCommit);
  const inputFiles = [];
  for (const relPath of inputPaths) {
    const absDisk = verifyTrackedRepoFile(repoRoot, relPath);
    const diskBuf = fs.readFileSync(absDisk);
    const treeBuf = gitShowFileBuffer(repoRoot, baseCommit, relPath);
    const diskSha = sha256Buffer(diskBuf);
    const treeSha = sha256Buffer(treeBuf);
    if (diskSha !== treeSha) {
      throw new Error(
        `Input '${relPath}' working-tree sha256 '${diskSha}' differs from approved commit ${baseCommit} sha256 '${treeSha}'`
      );
    }
    const dstAbs = path.join(targetRoot, relPath);
    fs.mkdirSync(path.dirname(dstAbs), { recursive: true });
    fs.writeFileSync(dstAbs, treeBuf);
    inputFiles.push({ path: relPath, sha256: treeSha });
  }
  return inputFiles;
}

function canonicalizeJson(value) {
  if (value === null || typeof value !== "object") {
    return JSON.stringify(value);
  }
  if (Array.isArray(value)) {
    return "[" + value.map((item) => canonicalizeJson(item)).join(",") + "]";
  }
  const keys = Object.keys(value).sort();
  return (
    "{" +
    keys
      .map((k) => `${JSON.stringify(k)}:${canonicalizeJson(value[k])}`)
      .join(",") +
    "}"
  );
}

function computeToolRecordSha256(recordObj) {
  const body = {};
  for (const [k, v] of Object.entries(recordObj)) {
    if (k === "record_sha256") continue;
    body[k] = v;
  }
  return crypto
    .createHash("sha256")
    .update(canonicalizeJson(body), "utf8")
    .digest("hex");
}

function buildToolEnv(extra = {}) {
  const home = os.homedir();
  const basePathEntries = (process.env.PATH || "").split(":").filter(Boolean);
  const fallbackEntries = [
    path.join(home, ".elan", "bin"),
    path.join(home, ".moon", "bin"),
    path.join(home, ".local", "bin"),
  ];
  const mergedPath = [...basePathEntries];
  for (const d of fallbackEntries) {
    if (!mergedPath.includes(d)) mergedPath.push(d);
  }
  const prependedPath = mergedPath.join(":");

  const sqliteLib = path.join(
    home,
    ".local",
    "share",
    "selune",
    "toolchains",
    "sqlite-3.54.0",
    "lib"
  );
  const sqliteInc = path.join(
    home,
    ".local",
    "share",
    "selune",
    "toolchains",
    "sqlite-3.54.0",
    "include"
  );
  const libPaths = [sqliteLib, "/usr/lib/wsl/lib"].filter((p) =>
    fs.existsSync(p)
  );
  const prependColon = (cur, items) => {
    const parts = [...items];
    if (cur) parts.push(cur);
    return parts.join(":");
  };

  const env = {
    ...process.env,
    PATH: prependedPath,
    GIT_NO_LAZY_FETCH: "1",
    NO_COLOR: "1",
    SELUNE_WARDEN_SCRATCH_DIR: process.env.SELUNE_WARDEN_SCRATCH_DIR || "/dev/shm",
    ...extra,
  };
  if (libPaths.length > 0) {
    env.LIBRARY_PATH = prependColon(process.env.LIBRARY_PATH, libPaths);
    env.LD_LIBRARY_PATH = prependColon(process.env.LD_LIBRARY_PATH, libPaths);
  }
  if (fs.existsSync(sqliteInc)) {
    env.CPATH = prependColon(process.env.CPATH, [sqliteInc]);
  }
  // Never honor external binary substitution env vars
  delete env.MOON_CC_WRAPPER;
  delete env.T17_MARS_BIN;
  delete env.T17_WARDEN_BIN;
  delete env.SELUNE_MARS_BIN;
  delete env.MARS_BIN;
  delete env.SELUNE_WARDEN_BIN;
  delete env.WARDEN_BIN;
  return env;
}

function runCmd(cmd, args, opts = {}) {
  const res = spawnSync(cmd, args, {
    cwd: opts.cwd || process.cwd(),
    env: opts.env || buildToolEnv(),
    encoding: "utf8",
    maxBuffer: 32 * 1024 * 1024,
    timeout: opts.timeoutMs || 300000,
  });
  return {
    status: typeof res.status === "number" ? res.status : -1,
    stdout: res.stdout || "",
    stderr: res.stderr || "",
    error: res.error || null,
  };
}

function gitRun(repoRoot, args) {
  return runCmd("git", ["-C", repoRoot, ...args], {
    cwd: repoRoot,
    env: buildToolEnv(),
    timeoutMs: 30000,
  });
}

function gitRevParse(repoRoot, rev) {
  const r = gitRun(repoRoot, ["rev-parse", "--verify", rev]);
  if (r.status !== 0) return null;
  return r.stdout.trim();
}

function gitIsAncestor(repoRoot, sha) {
  const r = gitRun(repoRoot, ["merge-base", "--is-ancestor", sha, "HEAD"]);
  return r.status === 0;
}

function validateSafeRelPath(relPath, label) {
  if (typeof relPath !== "string" || relPath.trim().length === 0 || relPath.trim() !== relPath) {
    throw new Error(`${label} must be a non-empty trimmed POSIX relative path`);
  }
  if (
    relPath.includes("\0") ||
    path.isAbsolute(relPath) ||
    relPath.startsWith("\\") ||
    relPath.includes("\\")
  ) {
    throw new Error(`${label} '${relPath}' must be a POSIX relative path inside repo`);
  }
  const segs = relPath.split("/");
  if (segs.some((s) => s === "" || s === "." || s === "..")) {
    throw new Error(`${label} '${relPath}' contains forbidden traversal or empty segment`);
  }
  return relPath;
}

function verifyTrackedRepoFile(repoRoot, relPath) {
  validateSafeRelPath(relPath, "input_path");
  const realRoot = fs.realpathSync(repoRoot);
  const absPath = path.resolve(realRoot, relPath);
  if (!absPath.startsWith(realRoot + path.sep)) {
    throw new Error(`input_path '${relPath}' escapes repo root`);
  }
  if (!fs.existsSync(absPath)) {
    throw new Error(`input_path '${relPath}' does not exist`);
  }
  const realTarget = fs.realpathSync(absPath);
  if (!realTarget.startsWith(realRoot + path.sep) || !fs.statSync(realTarget).isFile()) {
    throw new Error(`input_path '${relPath}' must be a regular file inside repo`);
  }
  const ls = gitRun(repoRoot, ["ls-files", "--error-unmatch", "--", relPath]);
  if (ls.status !== 0) {
    throw new Error(`input_path '${relPath}' is not git-tracked in repository`);
  }
  return realTarget;
}

function parseArgs(argv) {
  const opts = {
    repoRoot: DEFAULT_REPO_ROOT,
    baseCommit: null,
    runId: null,
    outDir: DEFAULT_OUT_DIR,
  };
  for (let i = 0; i < argv.length; i += 1) {
    const a = argv[i];
    if (a === "--base-commit") {
      if (i + 1 >= argv.length) throw new Error("--base-commit requires a 40-hex SHA");
      opts.baseCommit = argv[++i].trim();
    } else if (a === "--run-id") {
      if (i + 1 >= argv.length) throw new Error("--run-id requires a value");
      opts.runId = argv[++i].trim();
    } else if (a === "--out-dir") {
      if (i + 1 >= argv.length) throw new Error("--out-dir requires a repo-relative path");
      opts.outDir = argv[++i].trim();
    } else if (a === "--repo-root") {
      if (i + 1 >= argv.length) throw new Error("--repo-root requires a path");
      opts.repoRoot = path.resolve(argv[++i]);
    } else if (a === "--lock" || a.startsWith("--lock=")) {
      throw new Error(
        "External --lock override is forbidden; toolchain.lock is derived exclusively from git show <baseCommit>:toolchain.lock"
      );
    } else if (a === "-h" || a === "--help") {
      console.log(
        "Usage: node generate_tool_records.mjs --base-commit <40-hex> --run-id <id> --out-dir <rel-dir> [--repo-root <dir>]"
      );
      process.exit(0);
    } else {
      throw new Error(`Unknown argument: ${a}`);
    }
  }
  if (!opts.baseCommit || !HEX40_RE.test(opts.baseCommit) || opts.baseCommit === ZERO_HEX40) {
    throw new Error(`--base-commit must be a non-zero 40-hex commit SHA (got '${String(opts.baseCommit)}')`);
  }
  if (!opts.runId) {
    throw new Error("--run-id is required and must be non-empty");
  }
  validateSafeRelPath(opts.outDir, "--out-dir");
  return opts;
}

function resolveExecutableOnPath(exeName, env) {
  if (typeof exeName !== "string" || exeName.length === 0) {
    throw new Error("Executable name cannot be empty");
  }
  const pathDirs = String(env.PATH || "").split(":").filter(Boolean);
  for (const dir of pathDirs) {
    const candidate = path.join(dir, exeName);
    try {
      fs.accessSync(candidate, fs.constants.X_OK);
      const real = fs.realpathSync(candidate);
      if (fs.statSync(real).isFile()) {
        return real;
      }
    } catch {
      // continue searching PATH
    }
  }
  throw new Error(`Unable to resolve executable '${exeName}' on PATH`);
}

function activeArchSuffix() {
  return process.arch === "arm64" ? "linux_aarch64" : "linux_x86_64";
}

function readRawActiveArchPinFromLock(lockPath, lockToolName) {
  const text = fs.readFileSync(lockPath, "utf8");
  const archSuffix = activeArchSuffix();
  let curSec = "";
  for (const rawLine of text.split(/\r?\n/)) {
    const line = rawLine.trim();
    if (!line || line.startsWith("#")) continue;
    const secMatch = /^\[([^\]]+)\]$/.exec(line);
    if (secMatch) {
      curSec = secMatch[1].trim();
      continue;
    }
    const kv = /^([A-Za-z0-9_-]+)\s*=\s*"([^"]*)"/.exec(line);
    if (!kv) continue;
    const key = kv[1];
    const val = kv[2];
    if (curSec === "moonbit" && lockToolName === "moon" && key === `moon_binary_sha256_${archSuffix}`) {
      return val;
    }
    if (curSec === lockToolName && (key === `binary_sha256_${archSuffix}` || key === `executable_sha256_${archSuffix}`)) {
      return val;
    }
  }
  return null;
}

function buildToolchainCli(repoRoot, tmpDir, baseEnv) {
  const tcTargetDir = path.join(tmpDir, "toolchain-target");
  fs.mkdirSync(tcTargetDir, { recursive: true });
  const env = { ...baseEnv, SELUNE_RELEASE_BUILD: "1" };
  const res = runCmd(
    "moon",
    ["build", "--frozen", "--deny-warn", "--target", "native", "--release", "--target-dir", tcTargetDir, "cmd"],
    { cwd: path.join(repoRoot, "libs", "toolchain"), env, timeoutMs: 300000 }
  );
  if (res.status !== 0) {
    throw new Error(`Failed to build libs/toolchain Q05 CLI (rc=${res.status}):\n${res.stderr || res.stdout}`);
  }
  const candidates = [
    path.join(tcTargetDir, "native", "release", "build", "hoskinson", "agentic_toolchain", "cmd", "cmd.exe"),
    path.join(tcTargetDir, "native", "release", "build", "cmd", "cmd.exe"),
  ];
  const built = candidates.find((p) => fs.existsSync(p));
  if (!built) {
    throw new Error(`libs/toolchain build succeeded but binary missing under ${tcTargetDir}`);
  }
  return fs.realpathSync(built);
}

function verifyBinaryWithQ05({ toolchainCliBin, lockPath, lockToolName, resolvedBinPath, env }) {
  const actualSha = sha256File(resolvedBinPath);
  const res = runCmd(
    toolchainCliBin,
    ["doctor", "--lock", lockPath, "--probe", `${lockToolName}:probed:${resolvedBinPath}`],
    { cwd: path.dirname(lockPath), env, timeoutMs: 60000 }
  );
  let doc = null;
  try {
    doc = JSON.parse((res.stdout || "").trim());
  } catch {
    throw new Error(`toolchain-cli doctor returned non-JSON output (rc=${res.status}): ${res.stdout || res.stderr}`);
  }
  if (Array.isArray(doc.checks) && doc.checks.length > 0) {
    const c = doc.checks[0];
    if (c.verdict === "passed") {
      return {
        lock_pin_status: "pinned_verified",
        verified_pinned_execution: true,
        lock_rejected: false,
        executable_path: resolvedBinPath,
        executable_sha256: actualSha,
        expected_sha256: c.expected_sha256 || null,
        q05_detail: c.detail || "verified via libs/toolchain Q05 doctor",
      };
    }
    if (
      typeof c.expected_sha256 === "string" &&
      /^[0-9a-f]{64}$/.test(c.expected_sha256) &&
      c.expected_sha256 !== actualSha
    ) {
      return {
        lock_pin_status: "pin_mismatch",
        verified_pinned_execution: false,
        lock_rejected: false,
        executable_path: resolvedBinPath,
        executable_sha256: actualSha,
        expected_sha256: c.expected_sha256,
        q05_detail: c.detail || "binary sha256 mismatch",
      };
    }
    return {
      lock_pin_status: "unpinned_provisional",
      verified_pinned_execution: false,
      lock_rejected: false,
      executable_path: resolvedBinPath,
      executable_sha256: actualSha,
      expected_sha256: c.expected_sha256 || null,
      q05_detail: c.detail || `no active-arch pin for '${lockToolName}'`,
    };
  }
  // Lock itself failed Q05 resolution (e.g., frozen toolchain.lock missing Q03-03 reader_conformance.drwatt)
  const rawExpected = readRawActiveArchPinFromLock(lockPath, lockToolName);
  const lockDetail = doc.detail || "lock resolution rejected by libs/toolchain Q05";
  if (typeof rawExpected === "string" && /^[0-9a-f]{64}$/.test(rawExpected)) {
    if (rawExpected === actualSha) {
      return {
        lock_pin_status: "pinned_verified",
        verified_pinned_execution: false,
        lock_rejected: true,
        executable_path: resolvedBinPath,
        executable_sha256: actualSha,
        expected_sha256: rawExpected,
        q05_detail: `binary sha256 matches lock pin, but Q05 lock resolution rejected lock: ${lockDetail}`,
      };
    }
    return {
      lock_pin_status: "pin_mismatch",
      verified_pinned_execution: false,
      lock_rejected: true,
      executable_path: resolvedBinPath,
      executable_sha256: actualSha,
      expected_sha256: rawExpected,
      q05_detail: `binary sha256 mismatch (${actualSha} != ${rawExpected}); lock also rejected: ${lockDetail}`,
    };
  }
  return {
    lock_pin_status: "unpinned_provisional",
    verified_pinned_execution: false,
    lock_rejected: true,
    executable_path: resolvedBinPath,
    executable_sha256: actualSha,
    expected_sha256: rawExpected,
    q05_detail: `no active-arch sha256 pin for '${lockToolName}' in lock; lock resolution detail: ${lockDetail}`,
  };
}

function buildMars1(repoRoot, tmpDir, baseEnv) {
  const marsTargetDir = path.join(tmpDir, "mars-target");
  const marsBinDir = path.join(tmpDir, "bin");
  fs.mkdirSync(marsTargetDir, { recursive: true });
  fs.mkdirSync(marsBinDir, { recursive: true });

  const env = { ...baseEnv, SELUNE_RELEASE_BUILD: "1" };
  const buildArgs = [
    "build",
    "--frozen",
    "--deny-warn",
    "--target",
    "native",
    "--release",
    "--target-dir",
    marsTargetDir,
    "cmd",
  ];
  const res = runCmd("moon", buildArgs, {
    cwd: path.join(repoRoot, "libs", "mars"),
    env,
    timeoutMs: 600000,
  });
  if (res.status !== 0) {
    throw new Error(
      `Failed to build mars1 (--frozen --deny-warn --target native --release, rc=${res.status}):\n${
        res.stderr || res.stdout
      }`
    );
  }
  const candidates = [
    path.join(marsTargetDir, "native", "release", "build", "hoskinson", "agentic_mars", "cmd", "cmd.exe"),
    path.join(marsTargetDir, "native", "release", "build", "cmd", "cmd.exe"),
  ];
  const built = candidates.find((p) => fs.existsSync(p));
  if (!built) {
    throw new Error(`mars1 build succeeded but binary missing under ${marsTargetDir}`);
  }
  const mars1Path = path.join(marsBinDir, "mars1");
  fs.copyFileSync(built, mars1Path);
  fs.chmodSync(mars1Path, 0o755);
  return { marsBinDir, mars1Path };
}

function firstMatchingLine(text, regex) {
  const lines = stripAnsi(text)
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter(Boolean);
  for (const line of lines) {
    if (regex.test(line)) return line;
  }
  return null;
}

function main() {
  const opts = parseArgs(process.argv.slice(2));
  const repoRoot = fs.realpathSync(opts.repoRoot);

  const resolvedCommit = gitRevParse(repoRoot, `${opts.baseCommit}^{commit}`);
  if (resolvedCommit !== opts.baseCommit || !gitIsAncestor(repoRoot, opts.baseCommit)) {
    throw new Error(`--base-commit '${opts.baseCommit}' is not a real ancestor commit of HEAD`);
  }
  const baseTree = gitRevParse(repoRoot, `${opts.baseCommit}^{tree}`);
  if (!baseTree || !HEX40_RE.test(baseTree) || baseTree === ZERO_HEX40) {
    throw new Error(`Could not resolve tree OID for --base-commit '${opts.baseCommit}'`);
  }

  // Cross-check --run-id against committed coordinator/silverfire-v1/gameplan.json
  const gpRes = gitRun(repoRoot, ["show", `HEAD:${GAMEPLAN_REL_PATH}`]);
  if (gpRes.status !== 0) {
    throw new Error(`Could not read committed HEAD:${GAMEPLAN_REL_PATH}`);
  }
  const gpObj = JSON.parse(gpRes.stdout);
  if (!gpObj || gpObj.run_id !== opts.runId) {
    throw new Error(
      `--run-id '${opts.runId}' disagrees with committed ${GAMEPLAN_REL_PATH} run_id '${String(
        gpObj?.run_id
      )}'`
    );
  }

  const outAbsDir = path.resolve(repoRoot, opts.outDir);
  if (!outAbsDir.startsWith(repoRoot + path.sep)) {
    throw new Error(`--out-dir '${opts.outDir}' escapes repo root`);
  }
  fs.mkdirSync(outAbsDir, { recursive: true });

  // SF90-11: Bind toolchain.lock strictly to git show <baseCommit>:toolchain.lock,
  // verified identical to HEAD:toolchain.lock and git-tracked working-tree toolchain.lock.
  const baseLockBuf = gitShowFileBuffer(repoRoot, opts.baseCommit, "toolchain.lock");
  const lockSha256 = sha256Buffer(baseLockBuf);
  const headLockBuf = gitShowFileBuffer(repoRoot, "HEAD", "toolchain.lock");
  const headLockSha = sha256Buffer(headLockBuf);
  if (headLockSha !== lockSha256) {
    throw new Error(
      `HEAD:toolchain.lock sha256 '${headLockSha}' != --base-commit '${opts.baseCommit}':toolchain.lock sha256 '${lockSha256}'`
    );
  }
  const diskLockPath = path.join(repoRoot, "toolchain.lock");
  if (!fs.existsSync(diskLockPath) || !fs.statSync(diskLockPath).isFile()) {
    throw new Error(`Working-tree toolchain.lock not found: ${diskLockPath}`);
  }
  const trackedLock = gitRun(repoRoot, ["ls-files", "--error-unmatch", "--", "toolchain.lock"]);
  if (trackedLock.status !== 0) {
    throw new Error("Working-tree toolchain.lock is not git-tracked");
  }
  const diskLockSha = sha256File(fs.realpathSync(diskLockPath));
  if (diskLockSha !== lockSha256) {
    throw new Error(
      `Working-tree toolchain.lock sha256 '${diskLockSha}' != --base-commit '${opts.baseCommit}':toolchain.lock sha256 '${lockSha256}'`
    );
  }

  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "sf-t17-tool-records-"));
  const resolvedLockPath = path.join(tmpDir, "toolchain.lock");
  fs.writeFileSync(resolvedLockPath, baseLockBuf);
  const baseEnv = buildToolEnv();
  const summary = [];

  try {
    const toolchainCliBin = buildToolchainCli(repoRoot, tmpDir, baseEnv);
    const resolvedMoonBin = resolveExecutableOnPath("moon", baseEnv);
    const moonQ05 = verifyBinaryWithQ05({
      toolchainCliBin,
      lockPath: resolvedLockPath,
      lockToolName: "moon",
      resolvedBinPath: resolvedMoonBin,
      env: baseEnv,
    });
    const { marsBinDir, mars1Path } = buildMars1(repoRoot, tmpDir, baseEnv);
    const marsEnv = {
      ...baseEnv,
      PATH: `${marsBinDir}:${baseEnv.PATH || ""}`,
    };

    const moonProveTarget = path.join(tmpDir, "moon-prove-target");
    const leanOleanOut = path.join(tmpDir, "V1ScopeFreezeProofs.olean");

    const specs = [
      {
        tool: "moon-prove",
        executable: "moon",
        command: [
          "moon",
          "-C",
          "examples/silverfire-noncrypto",
          "prove",
          "--frozen",
          "--deny-warn",
          "--jobs",
          "4",
          "--target-dir",
          moonProveTarget,
          "checksum.mbt",
        ],
        input_path: "examples/silverfire-noncrypto/checksum.mbt",
        verdict: "proved",
        env: baseEnv,
        extractExcerpt: (res) => {
          const combined = `${res.stdout}\n${res.stderr}`;
          const line = firstMatchingLine(combined, /\b[1-9]\d*\s+goals?\s+proved\b/i);
          if (!line) throw new Error(`moon-prove output missing goals proved marker:\n${combined}`);
          return line;
        },
      },
      {
        tool: "quint",
        executable: "quint",
        command: [
          "quint",
          "run",
          "--backend=rust",
          "--verbosity=1",
          "--seed=0x2a",
          "--max-samples=200",
          "--max-steps=20",
          "--invariant=inv_all",
          "libs/mars/spec/v1_scope_freeze.qnt",
        ],
        input_path: "libs/mars/spec/v1_scope_freeze.qnt",
        verdict: "passed",
        env: baseEnv,
        extractExcerpt: (res) => {
          const combined = `${res.stdout}\n${res.stderr}`;
          const line = firstMatchingLine(combined, /\[ok\]/i);
          if (!line) throw new Error(`quint output missing [ok] marker:\n${combined}`);
          const idx = line.indexOf("[ok]");
          return idx >= 0 ? line.slice(idx) : line;
        },
      },
      {
        tool: "lean4",
        executable: "elan",
        command: [
          "elan",
          "run",
          "leanprover/lean4:v4.36.0",
          "lean",
          "-DwarningAsError=true",
          "--stats",
          "-o",
          leanOleanOut,
          "libs/mars/lean/V1ScopeFreezeProofs.lean",
        ],
        input_path: "libs/mars/lean/V1ScopeFreezeProofs.lean",
        verdict: "proved",
        env: baseEnv,
        extractExcerpt: (res) => {
          if (!fs.existsSync(leanOleanOut) || fs.statSync(leanOleanOut).size === 0) {
            throw new Error("lean4 exited 0 but did not emit non-empty .olean artifact");
          }
          const combined = `${res.stdout}\n${res.stderr}`;
          const mods = firstMatchingLine(combined, /^number of imported modules:/i);
          const consts = firstMatchingLine(combined, /^number of imported consts:/i);
          const trust = firstMatchingLine(combined, /^trust level:/i);
          if (!mods) throw new Error(`lean4 --stats output missing imported modules count:\n${combined.slice(0, 500)}`);
          const parts = [mods, consts, trust].filter(Boolean);
          return parts.join("; ");
        },
      },
      {
        tool: "mars",
        executable: "mars1",
        command: [
          "mars1",
          "check",
          "examples/silverfire-noncrypto/obligations.mars",
          "--fresh",
        ],
        input_path: "examples/silverfire-noncrypto/obligations.mars",
        verdict: "passed",
        env: marsEnv,
        extractExcerpt: (res) => {
          const combined = `${res.stdout}\n${res.stderr}`;
          const line = firstMatchingLine(combined, /\bdiagnostics=0\b.*\bstale_sources=0\b/);
          if (!line) throw new Error(`mars1 output missing diagnostics=0 stale_sources=0:\n${combined}`);
          return line;
        },
      },
      {
        tool: "drwatt",
        executable: "drwatt",
        command: ["drwatt", "--root", ".", "validate"],
        input_path: "requirements.json",
        verdict: "passed",
        env: baseEnv,
        extractExcerpt: (res) => {
          const combined = `${res.stdout}\n${res.stderr}`;
          const line = firstMatchingLine(combined, /Validated\s+333\s+requirements\./);
          if (!line) throw new Error(`drwatt output missing 'Validated 333 requirements.':\n${combined}`);
          return line;
        },
      },
      {
        tool: "openspec",
        executable: "openspec",
        command: [
          "openspec",
          "validate",
          "silverfire-v1-0-0",
          "--strict",
          "--no-interactive",
        ],
        input_path: "openspec/changes/silverfire-v1-0-0/proposal.md",
        verdict: "passed",
        env: baseEnv,
        extractExcerpt: (res) => {
          const combined = `${res.stdout}\n${res.stderr}`;
          const line = firstMatchingLine(combined, /Change\s+'silverfire-v1-0-0'\s+is\s+valid/);
          if (!line) throw new Error(`openspec output missing valid change marker:\n${combined}`);
          return line;
        },
      },
      {
        tool: "z3",
        executable: "z3",
        command: ["z3", "-smt2", "proofs/jasmin/smt/noncrypto_checksum_equiv.smt2"],
        input_path: "proofs/jasmin/smt/noncrypto_checksum_equiv.smt2",
        verdict: "proved",
        env: baseEnv,
        extractExcerpt: (res) => {
          const combined = `${res.stdout}\n${res.stderr}`;
          const line = firstMatchingLine(combined, /^unsat$/);
          if (!line) throw new Error(`z3 output missing 'unsat':\n${combined}`);
          return line;
        },
      },
      {
        tool: "cvc5",
        executable: "cvc5",
        command: [
          "cvc5",
          "--lang",
          "smt2",
          "proofs/jasmin/smt/noncrypto_checksum_equiv.smt2",
        ],
        input_path: "proofs/jasmin/smt/noncrypto_checksum_equiv.smt2",
        verdict: "proved",
        env: baseEnv,
        extractExcerpt: (res) => {
          const combined = `${res.stdout}\n${res.stderr}`;
          const line = firstMatchingLine(combined, /^unsat$/);
          if (!line) throw new Error(`cvc5 output missing 'unsat':\n${combined}`);
          return line;
        },
      },
      {
        tool: "bitwuzla",
        executable: "bitwuzla",
        command: ["bitwuzla", "proofs/jasmin/smt/noncrypto_checksum_equiv.smt2"],
        input_path: "proofs/jasmin/smt/noncrypto_checksum_equiv.smt2",
        verdict: "proved",
        env: baseEnv,
        extractExcerpt: (res) => {
          const combined = `${res.stdout}\n${res.stderr}`;
          const line = firstMatchingLine(combined, /^unsat$/);
          if (!line) throw new Error(`bitwuzla output missing 'unsat':\n${combined}`);
          return line;
        },
      },
      {
        tool: "cbmc",
        executable: "cbmc",
        command: [
          "cbmc",
          "--bitwuzla",
          "--bounds-check",
          "--pointer-check",
          "--signed-overflow-check",
          "--unwinding-assertions",
          "libs/crypto_jasmin/cbmc/cbmc_harness_noncrypto_checksum.c",
        ],
        input_path: "libs/crypto_jasmin/cbmc/cbmc_harness_noncrypto_checksum.c",
        verdict: "passed",
        env: baseEnv,
        extractExcerpt: (res) => {
          const combined = `${res.stdout}\n${res.stderr}`;
          const line = firstMatchingLine(combined, /VERIFICATION SUCCESSFUL/);
          if (!line) throw new Error(`cbmc output missing VERIFICATION SUCCESSFUL:\n${combined.slice(-600)}`);
          const summaryLine = firstMatchingLine(combined, /^\*\*\s+0\s+of\s+\d+\s+failed/);
          return summaryLine ? `${summaryLine} | ${line}` : line;
        },
      },
    ];

    for (const spec of specs) {
      const absInput = verifyTrackedRepoFile(repoRoot, spec.input_path);
      const inputSha = sha256File(absInput);
      const isoDir = path.join(tmpDir, `iso-${spec.tool}`);
      fs.mkdirSync(isoDir, { recursive: true });
      const inputFiles = collectAndMaterializeVerifiedInputs(
        spec.tool,
        spec.input_path,
        repoRoot,
        opts.baseCommit,
        isoDir
      );

      // SF90-11: Resolve canonical executable path and verify through libs/toolchain Q05 BEFORE invocation
      const resolvedBin =
        spec.tool === "mars"
          ? fs.realpathSync(mars1Path)
          : resolveExecutableOnPath(spec.executable, spec.env);
      const lockToolName = spec.executable;
      let q05 = verifyBinaryWithQ05({
        toolchainCliBin,
        lockPath: resolvedLockPath,
        lockToolName,
        resolvedBinPath: resolvedBin,
        env: spec.env,
      });
      // For mars1 (source-built via moon), if mars1 is not individually pinned in lock,
      // inherit moon's Q05 verification status (still unpinned if moon is unpinned!)
      if (spec.tool === "mars" && q05.lock_pin_status === "unpinned_provisional" && moonQ05.verified_pinned_execution) {
        q05 = {
          ...q05,
          lock_pin_status: "pinned_verified",
          verified_pinned_execution: true,
          q05_detail: `content-bound mars1 built by Q05-verified moon (${moonQ05.executable_sha256})`,
        };
      }
      if (q05.lock_pin_status === "pin_mismatch") {
        throw new Error(
          `Q05 binary pin mismatch for '${spec.tool}' (${resolvedBin}): ${q05.q05_detail}`
        );
      }

      let res;
      if (q05.verified_pinned_execution && spec.tool !== "mars") {
        // Execute strictly through libs/toolchain Q05-05 `exec`
        const execRes = runCmd(
          toolchainCliBin,
          [
            "exec",
            "--lock",
            resolvedLockPath,
            "--cwd",
            isoDir,
            "--tool",
            lockToolName,
            "--binary",
            resolvedBin,
            "--",
            ...spec.command.slice(1),
          ],
          { cwd: isoDir, env: spec.env, timeoutMs: 300000 }
        );
        let parsedExec = null;
        try {
          parsedExec = JSON.parse((execRes.stdout || "").trim());
        } catch {
          throw new Error(`toolchain-cli exec non-JSON for '${spec.tool}': ${execRes.stdout || execRes.stderr}`);
        }
        if (!parsedExec.executed) {
          throw new Error(`toolchain-cli exec blocked '${spec.tool}': ${parsedExec.detail}`);
        }
        res = {
          status: parsedExec.exit_code,
          stdout: parsedExec.stdout || "",
          stderr: parsedExec.stderr || "",
          error: null,
        };
      } else {
        // Unpinned provisional observation or lock-rejected provisional observation:
        // record observation honestly with verified_pinned_execution=false, verdict="unsupported", release_credit=false
        res = runCmd(resolvedBin, spec.command.slice(1), {
          cwd: isoDir,
          env: spec.env,
          timeoutMs: 300000,
        });
      }
      if (res.status !== 0) {
        throw new Error(
          `Tool '${spec.tool}' failed (rc=${res.status}):\n${res.stderr || res.stdout}`
        );
      }
      const excerpt = spec.extractExcerpt(res);
      const effectiveVerdict = q05.verified_pinned_execution ? spec.verdict : "unsupported";
      const record = {
        schema: TOOL_RECORD_SCHEMA,
        tool: spec.tool,
        run_id: opts.runId,
        base_integration_commit: opts.baseCommit,
        base_integration_tree: baseTree,
        executable: spec.executable,
        executable_path: spec.tool === "mars" ? "content-bound:libs/mars/cmd" : q05.executable_path,
        executable_sha256: q05.executable_sha256,
        ...(spec.tool === "mars"
          ? {
              builder_executable_path: moonQ05.executable_path,
              builder_executable_sha256: moonQ05.executable_sha256,
            }
          : {}),
        lock_sha256: lockSha256,
        lock_pin_status: q05.lock_pin_status,
        verified_pinned_execution: q05.verified_pinned_execution,
        q05_detail: q05.q05_detail,
        command: spec.command,
        input_path: spec.input_path,
        input_sha256: inputSha,
        input_files: inputFiles,
        exit_code: res.status,
        verdict: effectiveVerdict,
        release_credit: false,
        output_excerpt: excerpt,
      };
      record.record_sha256 = computeToolRecordSha256(record);

      const relOut = `${opts.outDir}/${spec.tool}.result.json`;
      const absOut = path.join(outAbsDir, `${spec.tool}.result.json`);
      fs.writeFileSync(absOut, JSON.stringify(record, null, 2) + "\n", "utf8");
      summary.push({
        tool: spec.tool,
        verdict: effectiveVerdict,
        lock_pin_status: q05.lock_pin_status,
        verified_pinned_execution: q05.verified_pinned_execution,
        executable_sha256: q05.executable_sha256,
        evidence_ref: relOut,
        evidence_sha256: sha256File(absOut),
        record_sha256: record.record_sha256,
        output_excerpt: excerpt,
      });
    }
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }

  console.log(
    JSON.stringify(
      {
        schema: "silverfire-tool-result-generation-summary/1",
        run_id: opts.runId,
        base_integration_commit: opts.baseCommit,
        base_integration_tree: baseTree,
        out_dir: opts.outDir,
        count: summary.length,
        records: summary,
      },
      null,
      2
    )
  );
}

try {
  main();
} catch (err) {
  console.error(`[T17-GEN-ERROR] ${err instanceof Error ? err.message : String(err)}`);
  process.exit(1);
}
