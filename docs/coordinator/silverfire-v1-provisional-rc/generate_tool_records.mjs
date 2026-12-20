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

function sha256File(filePath) {
  return crypto.createHash("sha256").update(fs.readFileSync(filePath)).digest("hex");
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
  const prependedPath = [
    path.join(home, ".elan", "bin"),
    path.join(home, ".moon", "bin"),
    path.join(home, ".local", "bin"),
    process.env.PATH || "",
  ]
    .filter(Boolean)
    .join(":");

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

  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "sf-t17-tool-records-"));
  const baseEnv = buildToolEnv();
  const summary = [];

  try {
    const { marsBinDir } = buildMars1(repoRoot, tmpDir, baseEnv);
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
      const res = runCmd(spec.command[0], spec.command.slice(1), {
        cwd: repoRoot,
        env: spec.env,
        timeoutMs: 300000,
      });
      if (res.status !== 0) {
        throw new Error(
          `Tool '${spec.tool}' failed (rc=${res.status}):\n${res.stderr || res.stdout}`
        );
      }
      const excerpt = spec.extractExcerpt(res);
      const record = {
        schema: TOOL_RECORD_SCHEMA,
        tool: spec.tool,
        run_id: opts.runId,
        base_integration_commit: opts.baseCommit,
        base_integration_tree: baseTree,
        executable: spec.executable,
        command: spec.command,
        input_path: spec.input_path,
        input_sha256: inputSha,
        exit_code: res.status,
        verdict: spec.verdict,
        release_credit: false,
        output_excerpt: excerpt,
      };
      record.record_sha256 = computeToolRecordSha256(record);

      const relOut = `${opts.outDir}/${spec.tool}.result.json`;
      const absOut = path.join(outAbsDir, `${spec.tool}.result.json`);
      fs.writeFileSync(absOut, JSON.stringify(record, null, 2) + "\n", "utf8");
      summary.push({
        tool: spec.tool,
        verdict: spec.verdict,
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
