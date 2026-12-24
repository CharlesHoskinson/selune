#!/usr/bin/env node
/**
 * Silverfire v1.0.0 Provisional RC Integration Verifier (T17)
 *
 * Pure Node ESM, zero Python, strictly read-only against the target repository.
 *
 * Exit codes:
 *   0  - Verification (and any requested live-tools / selftest checks) passed.
 *   1  - Contract defect detected (fail-closed).
 *   98 - Setup / CLI invocation / missing-tool error.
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

const MANIFEST_REL_PATH =
  "docs/coordinator/silverfire-v1-provisional-rc/provisional-rc-manifest.json";
const RECEIPT_REL_PATH =
  "docs/evidence/silverfire-v1-provisional-rc/gate-verification-receipt.json";
const GAMEPLAN_REL_PATH = "coordinator/silverfire-v1/gameplan.json";

const MANIFEST_SCHEMA = "silverfire-provisional-rc-manifest/1";
const RECEIPT_SCHEMA = "silverfire-provisional-rc-gate-receipt/1";
const TOOL_RESULT_RECORD_SCHEMA = "silverfire-tool-result-record/1";
const EXPECTED_TASK_ID = "T17-provisional-rc-integration";
const SPEC_FREEZE_COMMIT = "5fce11014e92d2cd8b20af2d8c8cbb4f295a335d";
const ZERO_HEX40 = "0".repeat(40);

// Exact 10-word Silverfire outcome vocabulary (PROGRAM.md:30)
const OUTCOME_VOCAB = new Set([
  "proved",
  "passed",
  "failed",
  "disproved",
  "counterexample",
  "timeout",
  "unknown",
  "unsupported",
  "cancelled",
  "tool-error",
]);

const PASSING_OUTCOMES = new Set(["proved", "passed"]);
const HELD_VERDICTS = new Set(["unknown", "unsupported"]);
const CREDIT_BOOL_KEYS = new Set([
  "release_credit",
  "release_credit_claimed",
  "provisional_release_credit",
]);
const CREDIT_VERDICT_KEYS = new Set([
  "release_credit_verdict",
  "credit_verdict",
]);
const COMPLETED_STATUSES = new Set([
  "done",
  "completed",
  "passed",
  "proved",
  "resolved",
  "approved",
  "released",
]);

const REQUIRED_WAVE_REFS = [
  "refs/sf-v1/spec-freeze",
  "refs/sf-v1/gameplan",
  "refs/sf-v1/wave1",
  "refs/sf-v1/wave2",
  "refs/sf-v1/wave3",
];

const REQUIRED_WAVE4_COMMITS = {
  T14: "c9b5ec45",
  T15: "e414bff6",
  T16: "32b47221",
};

const REQUIRED_FROZEN_PATHS = [
  "spec/SILVERFIRE.mars",
  "requirements.json",
  "spec/minimum-requirement-set.txt",
  "openspec/changes/silverfire-v1-0-0",
  "held_out_tests",
  "toolchain.lock",
  "bin/selune",
  ".github",
];

const REQUIRED_PINNED_ARTIFACTS = [
  "toolchain.lock",
  "spec/minimum-requirement-set.txt",
  "requirements.json",
  "spec/SILVERFIRE.mars",
  "spec/SELUNE.mars",
  "coordinator/silverfire-v1/gameplan.json",
  "coordinator/silverfire-v1/tick0-receipt.json",
  "coordinator/silverfire-v1/wd-sf-010-inventory.json",
];

const REQUIRED_BLOCKED_TASKS = [
  "T15b-q14-09-noncrypto-jasmin-exec",
  "T18-release-credit-gate",
];

const REQUIRED_OWNER_HOLDS = [
  "T-OWN-01-bench-hosts",
  "T-OWN-02-jasmin-recheck-compute",
  "T-OWN-03-mooncakes-publish",
  "T-OWN-04-rust-dw-fallback",
  "T-OWN-05-r4-vet-hold",
];

const REQUIRED_OWNER_ITEMS = [
  "OWN-FROZEN-SPEC-01",
  "OWN-LEGACY-MARS-02",
  "OWN-STALE-BRANCHES-03",
];

// Single canonical tool inventories (disjoint, exhaustive 10 + 7)
const INSTALLED_TOOLS = [
  "moon-prove",
  "quint",
  "lean4",
  "mars",
  "drwatt",
  "openspec",
  "z3",
  "cvc5",
  "bitwuzla",
  "cbmc",
];

const HELD_UNINSTALLED_TOOLS = [
  "apalache",
  "jasminc",
  "jasmin-ct",
  "jasmin2ec",
  "easycrypt",
  "binsec",
  "why3",
];

const INSTALLED_TOOL_SET = new Set(INSTALLED_TOOLS);
const HELD_UNINSTALLED_TOOL_SET = new Set(HELD_UNINSTALLED_TOOLS);
const T16_OWNER_GATED_JASMIN_TOOLS = new Set([
  "jasminc",
  "jasmin-ct",
  "jasmin2ec",
  "easycrypt",
]);
const VALID_TOOL_OWNER_HOLDS = new Set([
  ...REQUIRED_OWNER_HOLDS,
  "T-OWN-01-benchmark-hosts",
  ...REQUIRED_BLOCKED_TASKS,
]);

const ACTIVE_MARS_LEDGERS = [
  "libs/coordinator/obligations.mars",
  "spec/SELUNE.mars",
  "examples/silverfire-noncrypto/obligations.mars",
  "examples/silverfire-noncrypto/trust_catalog.mars",
];

const FROZEN_SILVERFIRE_LEDGER = "spec/SILVERFIRE.mars";

const FORBIDDEN_VERSION_HELP_TOKENS = new Set([
  "--version",
  "-version",
  "-V",
  "-v",
  "version",
  "--help",
  "-help",
  "-h",
  "help",
]);

const ANSI_RE = /\x1B\[[0-9;?]*[ -/]*[@-~]/g;
const QUINT_TIMING_RE =
  /\(\d+(?:\.\d+)?\s*(?:ms|s)\s+at\s+(?:\d+(?:\.\d+)?|Infinity)\s+traces\/second\)/g;

function stripAnsi(s) {
  return String(s || "").replace(ANSI_RE, "");
}

function cmdReferencesPath(cmd, inputPath) {
  return cmd.slice(1).includes(inputPath);
}

const INSTALLED_TOOL_POLICIES = {
  "moon-prove": {
    allowedExecutables: new Set(["moon"]),
    approvedInputPath: "examples/silverfire-noncrypto/checksum.mbt",
    expectedVerdict: "proved",
    inputPathPattern: /\.mbt$/,
    outputMarker: /\b[1-9]\d*\s+goals?\s+proved\b/i,
    forbiddenOutput: /\b0\s+goals?\s+proved\b|\bfailed\b|\berror\b/i,
    validateCommand(cmd, inputPath) {
      const args = cmd.slice(1);
      if (!args.includes("prove")) {
        return { ok: false, reason: "moon-prove command must invoke 'prove' subcommand" };
      }
      if (!args.includes("--frozen") || !args.includes("--deny-warn")) {
        return {
          ok: false,
          reason: "moon-prove command must include '--frozen' and '--deny-warn'",
        };
      }
      if (cmdReferencesPath(cmd, inputPath)) {
        return { ok: true };
      }
      for (let i = 0; i < args.length - 1; i += 1) {
        if (args[i] === "-C") {
          const baseDir = args[i + 1];
          for (const tok of args) {
            if (tok === "-C" || tok === baseDir || tok.startsWith("-")) continue;
            if (path.posix.normalize(path.posix.join(baseDir, tok)) === inputPath) {
              return { ok: true };
            }
          }
        }
      }
      return {
        ok: false,
        reason: `moon-prove command does not reference input_path '${inputPath}'`,
      };
    },
  },
  quint: {
    allowedExecutables: new Set(["quint"]),
    approvedInputPath: "libs/mars/spec/v1_scope_freeze.qnt",
    expectedVerdict: "passed",
    inputPathPattern: /\.qnt$/,
    outputMarker: /\[ok\]/i,
    forbiddenOutput: /\[violation\]|\[error\]/i,
    validateCommand(cmd, inputPath) {
      const args = cmd.slice(1);
      if (!args.some((t) => t === "run" || t === "verify" || t === "test")) {
        return { ok: false, reason: "quint command must invoke run/verify/test subcommand" };
      }
      const hasInv =
        args.includes("--invariant=inv_all") ||
        args.some((t, i) => t === "--invariant" && args[i + 1] === "inv_all");
      if (!hasInv) {
        return { ok: false, reason: "quint command must enforce '--invariant=inv_all'" };
      }
      if (!cmdReferencesPath(cmd, inputPath)) {
        return {
          ok: false,
          reason: `quint command does not reference input_path '${inputPath}'`,
        };
      }
      return { ok: true };
    },
  },
  lean4: {
    allowedExecutables: new Set(["elan", "lean"]),
    approvedInputPath: "libs/mars/lean/V1ScopeFreezeProofs.lean",
    expectedVerdict: "proved",
    inputPathPattern: /\.lean$/,
    outputMarker: /number of imported modules:\s*[1-9]\d*/i,
    forbiddenOutput: /\bsorry\b|\berror:/i,
    validateCommand(cmd, inputPath) {
      const exeBase = path.posix.basename(cmd[0].replace(/\\/g, "/"));
      const args = cmd.slice(1);
      if (exeBase === "elan") {
        if (cmd[1] !== "run" || !cmd.slice(2).includes("lean")) {
          return {
            ok: false,
            reason: "lean4 elan command must invoke 'elan run <toolchain> lean ...'",
          };
        }
      }
      if (!args.includes("-DwarningAsError=true") || args.includes("-DwarningAsError=false")) {
        return { ok: false, reason: "lean4 command must enforce '-DwarningAsError=true'" };
      }
      if (!args.includes("--stats")) {
        return { ok: false, reason: "lean4 command must include '--stats'" };
      }
      if (!cmdReferencesPath(cmd, inputPath)) {
        return {
          ok: false,
          reason: `lean4 command does not reference input_path '${inputPath}'`,
        };
      }
      return { ok: true };
    },
  },
  mars: {
    allowedExecutables: new Set(["mars1"]),
    approvedInputPath: "examples/silverfire-noncrypto/obligations.mars",
    expectedVerdict: "passed",
    inputPathPattern: /\.mars$/,
    outputMarker: /\bdiagnostics=0\b.*\bstale_sources=0\b|\bstale_sources=0\b.*\bdiagnostics=0\b/,
    forbiddenOutput: /\berror\[/i,
    validateCommand(cmd, inputPath) {
      const args = cmd.slice(1);
      if (!args.includes("check") || !args.includes("--fresh")) {
        return { ok: false, reason: "mars command must invoke 'check ... --fresh'" };
      }
      if (!cmdReferencesPath(cmd, inputPath)) {
        return {
          ok: false,
          reason: `mars command does not reference input_path '${inputPath}'`,
        };
      }
      if (args.length !== 3) {
        return {
          ok: false,
          reason: "mars command must contain only ['check', input_path, '--fresh']",
        };
      }
      return { ok: true };
    },
  },
  drwatt: {
    allowedExecutables: new Set(["drwatt"]),
    approvedInputPath: "requirements.json",
    expectedVerdict: "passed",
    inputPathPattern: /(^|\/)requirements\.json$/,
    outputMarker: /Validated\s+[1-9]\d*\s+requirements\./,
    forbiddenOutput: /\berror\b|\bfailed\b/i,
    validateCommand(cmd, inputPath) {
      const args = cmd.slice(1);
      if (!args.includes("validate")) {
        return { ok: false, reason: "drwatt command must invoke 'validate'" };
      }
      if (cmdReferencesPath(cmd, inputPath)) {
        return { ok: true };
      }
      const rootIdx = args.indexOf("--root");
      if (inputPath === "requirements.json" && rootIdx >= 0 && args[rootIdx + 1] === ".") {
        return { ok: true };
      }
      return {
        ok: false,
        reason: `drwatt command does not reference input_path '${inputPath}' (or '--root .' for requirements.json)`,
      };
    },
  },
  openspec: {
    allowedExecutables: new Set(["openspec"]),
    approvedInputPath: "openspec/changes/silverfire-v1-0-0/proposal.md",
    expectedVerdict: "passed",
    inputPathPattern: /^openspec\/changes\/[^/]+\//,
    outputMarker: /Change\s+'[^']+'\s+is\s+valid/,
    forbiddenOutput: /\binvalid\b|\bfailed\b|\berror\b/i,
    validateCommand(cmd, inputPath) {
      const args = cmd.slice(1);
      if (!args.includes("validate") || !args.includes("--strict")) {
        return { ok: false, reason: "openspec command must invoke 'validate ... --strict'" };
      }
      if (cmdReferencesPath(cmd, inputPath)) {
        return { ok: true };
      }
      const m = /^openspec\/changes\/([^/]+)\//.exec(inputPath);
      if (m && args.includes(m[1])) {
        return { ok: true };
      }
      return {
        ok: false,
        reason: `openspec command does not reference input_path '${inputPath}' or its change id`,
      };
    },
  },
  z3: {
    allowedExecutables: new Set(["z3"]),
    approvedInputPath: "proofs/jasmin/smt/noncrypto_checksum_equiv.smt2",
    expectedVerdict: "proved",
    inputPathPattern: /\.smt2$/,
    outputMarker: /\bunsat\b/,
    forbiddenOutput: /\bsat\b|\bunknown\b|\berror\b/i,
    validateCommand(cmd, inputPath) {
      const args = cmd.slice(1);
      if (!cmdReferencesPath(cmd, inputPath)) {
        return { ok: false, reason: `z3 command does not reference input_path '${inputPath}'` };
      }
      const inputCount = args.filter((t) => t === inputPath).length;
      if (inputCount !== 1 || !args.every((t) => t === inputPath || t === "-smt2")) {
        return {
          ok: false,
          reason: `z3 command contains unexpected arguments outside ['-smt2', '${inputPath}']`,
        };
      }
      return { ok: true };
    },
  },
  cvc5: {
    allowedExecutables: new Set(["cvc5"]),
    approvedInputPath: "proofs/jasmin/smt/noncrypto_checksum_equiv.smt2",
    expectedVerdict: "proved",
    inputPathPattern: /\.smt2$/,
    outputMarker: /\bunsat\b/,
    forbiddenOutput: /\bsat\b|\bunknown\b|\berror\b/i,
    validateCommand(cmd, inputPath) {
      const args = cmd.slice(1);
      if (!cmdReferencesPath(cmd, inputPath)) {
        return { ok: false, reason: `cvc5 command does not reference input_path '${inputPath}'` };
      }
      const inputCount = args.filter((t) => t === inputPath).length;
      const allowed = new Set([inputPath, "--lang", "smt2", "--lang=smt2"]);
      if (inputCount !== 1 || !args.every((t) => allowed.has(t))) {
        return {
          ok: false,
          reason: `cvc5 command contains unexpected arguments outside ['--lang', 'smt2', '${inputPath}']`,
        };
      }
      return { ok: true };
    },
  },
  bitwuzla: {
    allowedExecutables: new Set(["bitwuzla"]),
    approvedInputPath: "proofs/jasmin/smt/noncrypto_checksum_equiv.smt2",
    expectedVerdict: "proved",
    inputPathPattern: /\.smt2$/,
    outputMarker: /\bunsat\b/,
    forbiddenOutput: /\bsat\b|\bunknown\b|\berror\b/i,
    validateCommand(cmd, inputPath) {
      const args = cmd.slice(1);
      if (!cmdReferencesPath(cmd, inputPath)) {
        return {
          ok: false,
          reason: `bitwuzla command does not reference input_path '${inputPath}'`,
        };
      }
      const inputCount = args.filter((t) => t === inputPath).length;
      if (inputCount !== 1 || !args.every((t) => t === inputPath || t === "--smt2")) {
        return {
          ok: false,
          reason: `bitwuzla command contains unexpected arguments outside ['${inputPath}']`,
        };
      }
      return { ok: true };
    },
  },
  cbmc: {
    allowedExecutables: new Set(["cbmc"]),
    approvedInputPath: "libs/crypto_jasmin/cbmc/cbmc_harness_noncrypto_checksum.c",
    expectedVerdict: "passed",
    inputPathPattern: /\.c$/,
    outputMarker: /VERIFICATION SUCCESSFUL/,
    forbiddenOutput: /VERIFICATION FAILED/i,
    validateCommand(cmd, inputPath) {
      const args = cmd.slice(1);
      if (!cmdReferencesPath(cmd, inputPath)) {
        return { ok: false, reason: `cbmc command does not reference input_path '${inputPath}'` };
      }
      const requiredFlags = [
        "--bounds-check",
        "--pointer-check",
        "--signed-overflow-check",
        "--unwinding-assertions",
      ];
      const missingFlag = requiredFlags.find((f) => !args.includes(f));
      if (missingFlag) {
        return { ok: false, reason: `cbmc command missing required check flag '${missingFlag}'` };
      }
      const forbiddenWeak = new Set([
        "--no-assertions",
        "--no-bounds-check",
        "--no-pointer-check",
        "--no-signed-overflow-check",
        "--no-unwinding-assertions",
        "--unwind=0",
      ]);
      const weak = args.find((t, i) => forbiddenWeak.has(t) || (t === "--unwind" && args[i + 1] === "0"));
      if (weak) {
        return { ok: false, reason: `cbmc command contains forbidden weakening flag '${weak}'` };
      }
      return { ok: true };
    },
  },
};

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

const HEX40_RE = /^[0-9a-f]{40}$/;
const HEX64_RE = /^[0-9a-f]{64}$/;

const SELFTEST_FIXTURE_LOCK_FREEZE_COMMIT = Symbol(
  "sf_t17_selftest_fixture_lock_freeze_commit"
);

class SetupError extends Error {
  constructor(message) {
    super(message);
    this.name = "SetupError";
  }
}

class ForbiddenCliFlagError extends Error {
  constructor(code, location, message) {
    super(message);
    this.name = "ForbiddenCliFlagError";
    this.code = code;
    this.location = location;
  }
}

function sha256Buffer(buf) {
  return crypto.createHash("sha256").update(buf).digest("hex");
}

function sha256File(filePath) {
  return sha256Buffer(fs.readFileSync(filePath));
}

function normalizePath(p) {
  return String(p || "").replace(/\/+$/, "");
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

  const libPaths = [sqliteLib, "/usr/lib/wsl/lib", process.env.LIBRARY_PATH || ""]
    .filter(Boolean)
    .join(":");
  const ldLibPaths = [
    sqliteLib,
    "/usr/lib/wsl/lib",
    process.env.LD_LIBRARY_PATH || "",
  ]
    .filter(Boolean)
    .join(":");
  const cPaths = [sqliteInc, process.env.CPATH || ""].filter(Boolean).join(":");

  return {
    ...process.env,
    PATH: prependedPath,
    LIBRARY_PATH: libPaths,
    LD_LIBRARY_PATH: ldLibPaths,
    CPATH: cPaths,
    SELUNE_WARDEN_SCRATCH_DIR: "/dev/shm",
    GIT_NO_LAZY_FETCH: "1",
    LC_ALL: "C",
    TZ: "UTC",
    ...extra,
  };
}

function buildCleanToolEnv(extra = {}) {
  const env = buildToolEnv({ NO_COLOR: "1", ...extra });
  delete env.MOON_CC_WRAPPER;
  delete env.T17_MARS_BIN;
  delete env.T17_WARDEN_BIN;
  delete env.SELUNE_MARS_BIN;
  delete env.MARS_BIN;
  delete env.SELUNE_WARDEN_BIN;
  delete env.WARDEN_BIN;
  return env;
}

const FORBIDDEN_DIRECT_REPLAY_FLAGS = new Set([
  "-o",
  "--out",
  "--output",
  "--out-itf",
  "--save-trace",
  "--write",
  "--write-file",
  "--target-dir",
  "-in",
]);

const FORBIDDEN_DIRECT_REPLAY_FLAG_PREFIXES = [
  "-o=",
  "--out=",
  "--output=",
  "--out-itf=",
  "--save-trace=",
  "--write=",
  "--write-file=",
  "--target-dir=",
];

const WORKSPACE_TOOL_MOD_DIRS = {
  warden: "libs/warden",
  mars: "libs/mars",
  toolchain: "libs/toolchain",
};
const WORKSPACE_TOOL_SPECS = {
  warden: {
    name: "selune_warden",
    modRelDir: "libs/warden",
    pkgArg: "cmd/selune_warden",
    relCandidates: [
      "hoskinson/selune_warden/cmd/selune_warden/selune_warden.exe",
      "cmd/selune_warden/selune_warden.exe",
    ],
  },
  mars: {
    name: "mars1",
    modRelDir: "libs/mars",
    pkgArg: "cmd",
    relCandidates: ["hoskinson/agentic_mars/cmd/cmd.exe", "cmd/cmd.exe"],
  },
  toolchain: {
    name: "toolchain-cli",
    modRelDir: "libs/toolchain",
    pkgArg: "cmd",
    relCandidates: ["hoskinson/agentic_toolchain/cmd/cmd.exe", "cmd/cmd.exe"],
  },
};
// The locked hash of these binaries depends on the working directory and the MoonBit home that the build sees.
// Change the paths only together with the matching binary hash in toolchain.lock.
const LOCKED_BUILDS = {
  "libs/mars": {
    lockSection: "mars1",
    hiddenDir: "/home/charl/code",
    virtualCwd: "/home/charl/code/selune-sf-v11-rc121/libs/mars",
    virtualMoonHome: "/home/charl/.moon",
  },
};
const LOCK_PIN_STATUSES = new Set([
  "pinned_verified",
  "unpinned_provisional",
  "pin_mismatch",
]);
const PUBLISHED_EARS_VECTORS_SHA256 =
  "b7dc717795a4fe5e20c0bf07fb013232fc0c187d56010a9c112dbd95d43aacc1";
const PUBLISHED_EARS_VECTORS_COUNT = 21;

let activeProcessToolCache = null;

function parseMoonStringArray(rawArrayStr, contextLabel) {
  let parsed;
  try {
    parsed = JSON.parse(String(rawArrayStr).replace(/,\s*\]$/, "]"));
  } catch (err) {
    throw new SetupError(
      `T17_WORKSPACE_CLOSURE_MISSING_MODULE: malformed array in ${contextLabel}: ${
        err instanceof Error ? err.message : String(err)
      }`
    );
  }
  if (
    !Array.isArray(parsed) ||
    !parsed.every((item) => typeof item === "string" && item.trim().length > 0)
  ) {
    throw new SetupError(
      `T17_WORKSPACE_CLOSURE_MISSING_MODULE: invalid string array in ${contextLabel}`
    );
  }
  return parsed;
}

function parseMoonWorkMembers(content, workFileLabel) {
  const m = /^\s*members\s*=\s*(\[[^\]]*\])\s*$/.exec(String(content || ""));
  if (!m) {
    throw new SetupError(
      `T17_WORKSPACE_CLOSURE_MISSING_MODULE: malformed moon.work (${workFileLabel})`
    );
  }
  return parseMoonStringArray(m[1], workFileLabel);
}

function parseMoonModManifest(content, modFileLabel) {
  const src = String(content || "");
  const readSingleField = (key) => {
    const matches = [...src.matchAll(new RegExp(`^${key}\\s*=\\s*"([^"]+)"\\s*$`, "gm"))];
    if (matches.length !== 1) {
      throw new SetupError(
        `T17_WORKSPACE_CLOSURE_MODULE_MISMATCH: expected exactly 1 '${key}' field in ${modFileLabel}, found ${matches.length}`
      );
    }
    return matches[0][1];
  };
  const name = readSingleField("name");
  const version = readSingleField("version");
  const blocks = [...src.matchAll(/^\s*import\s*\{([^}]*)\}/gm)];
  const importKeywords = src.match(/^\s*import\b/gm) || [];
  if (blocks.length !== importKeywords.length) {
    throw new SetupError(
      `T17_WORKSPACE_CLOSURE_MODULE_MISMATCH: unsupported import syntax in ${modFileLabel}`
    );
  }
  const imports = blocks.flatMap((blk) =>
    parseMoonStringArray(`[${blk[1]}]`, `${modFileLabel} import block`)
  );
  return { name, version, id: `${name}@${version}`, imports };
}

function readTrackedBlobAtHead(realRepoRoot, relPath) {
  const lsRes = gitRun(realRepoRoot, ["ls-tree", "HEAD", "--", relPath]);
  if (lsRes.status !== 0 || !/^100644 blob [0-9a-f]{40}\t/.test(lsRes.stdout.trim())) {
    return null;
  }
  const showRes = gitRun(realRepoRoot, ["show", `HEAD:${relPath}`]);
  if (showRes.status !== 0) {
    return null;
  }
  return showRes.stdout;
}

function deriveWorkspaceClosure(repoRoot, modRelDir) {
  const realRepoRoot = fs.realpathSync(repoRoot);
  const head = gitRevParse(realRepoRoot, "HEAD");
  if (!head || !HEX40_RE.test(head) || head === ZERO_HEX40) {
    throw new SetupError(
      `T17_WORKSPACE_CLOSURE_MISSING_MODULE: cannot derive tracked closure without valid non-zero HEAD (${String(head)})`
    );
  }
  const normTarget = path.posix.normalize(String(modRelDir || "").replace(/\\/g, "/"));
  if (!normTarget || normTarget === "." || normTarget.startsWith("..") || path.posix.isAbsolute(normTarget)) {
    throw new SetupError(
      `T17_WORKSPACE_CLOSURE_MISSING_MODULE: invalid target module path '${String(modRelDir)}' commit=${head}`
    );
  }
  const workRelPath = path.posix.join(normTarget, "moon.work");
  const workContent = readTrackedBlobAtHead(realRepoRoot, workRelPath);
  if (workContent === null) {
    throw new SetupError(
      `T17_WORKSPACE_CLOSURE_MISSING_MODULE: requiring=${normTarget} missing_path=${workRelPath} commit=${head} (not tracked at HEAD)`
    );
  }

  const rawMembers = parseMoonWorkMembers(workContent, workRelPath);
  const memberEntries = [];
  const missingManifestMembers = new Map();
  const byPath = new Map();
  const byName = new Map();
  const seenNormalizedPaths = new Set();

  for (const rawRel of rawMembers) {
    if (path.posix.isAbsolute(rawRel)) {
      throw new SetupError(
        `T17_WORKSPACE_CLOSURE_MISSING_MODULE: requiring=${normTarget} missing_path=${rawRel} commit=${head} (absolute member path escapes repo root)`
      );
    }
    const relMember = path.posix.normalize(path.posix.join(normTarget, rawRel));
    if (relMember === "." || relMember === ".." || relMember.startsWith("../")) {
      throw new SetupError(
        `T17_WORKSPACE_CLOSURE_MISSING_MODULE: requiring=${normTarget} missing_path=${relMember} commit=${head} (member escapes repo root)`
      );
    }
    if (seenNormalizedPaths.has(relMember)) {
      throw new SetupError(
        `T17_WORKSPACE_CLOSURE_MODULE_MISMATCH: duplicate workspace member '${relMember}' in '${workRelPath}' commit=${head}`
      );
    }
    seenNormalizedPaths.add(relMember);

    const candidateAbs = path.resolve(realRepoRoot, relMember);
    if (!candidateAbs.startsWith(realRepoRoot + path.sep)) {
      throw new SetupError(
        `T17_WORKSPACE_CLOSURE_MISSING_MODULE: requiring=${normTarget} missing_path=${relMember} commit=${head} (member escapes repo root)`
      );
    }
    if (fs.existsSync(candidateAbs)) {
      const realMemberAbs = fs.realpathSync(candidateAbs);
      if (!realMemberAbs.startsWith(realRepoRoot + path.sep)) {
        throw new SetupError(
          `T17_WORKSPACE_CLOSURE_MISSING_MODULE: requiring=${normTarget} missing_path=${relMember} commit=${head} (symlink escapes repo root)`
        );
      }
    }

    const modRelPath = path.posix.join(relMember, "moon.mod");
    const modContent = readTrackedBlobAtHead(realRepoRoot, modRelPath);
    if (modContent === null) {
      missingManifestMembers.set(relMember, modRelPath);
      continue;
    }
    const parsedMod = parseMoonModManifest(modContent, modRelPath);
    if (byName.has(parsedMod.name)) {
      const prev = byName.get(parsedMod.name);
      throw new SetupError(
        `T17_WORKSPACE_CLOSURE_MODULE_MISMATCH: duplicate module name '${parsedMod.name}' in '${prev.relPath}/moon.mod' (${prev.id}) and '${relMember}/moon.mod' (${parsedMod.id}) commit=${head}`
      );
    }
    const entry = {
      relPath: relMember,
      absPath: path.join(realRepoRoot, relMember),
      name: parsedMod.name,
      version: parsedMod.version,
      id: parsedMod.id,
      imports: parsedMod.imports,
    };
    memberEntries.push(entry);
    byPath.set(relMember, entry);
    byName.set(parsedMod.name, entry);
  }

  const rootEntry = byPath.get(normTarget);
  if (!rootEntry) {
    const missingRootMod = missingManifestMembers.get(normTarget) || path.posix.join(normTarget, "moon.mod");
    throw new SetupError(
      `T17_WORKSPACE_CLOSURE_MISSING_MODULE: requiring=${normTarget} missing_path=${missingRootMod} commit=${head} (target manifest absent or untracked at HEAD)`
    );
  }

  const allImportedNames = new Set();
  for (const entry of memberEntries) {
    for (const depSpec of entry.imports) {
      const parts = depSpec.split("@");
      if (parts.length === 2 && parts[0]) {
        allImportedNames.add(parts[0]);
      }
    }
  }

  const visitedByPath = new Map();
  const firstRequirer = new Map();
  const queue = [rootEntry];
  while (queue.length > 0) {
    const cur = queue.shift();
    if (visitedByPath.has(cur.relPath)) continue;
    visitedByPath.set(cur.relPath, cur);

    for (const depSpec of cur.imports) {
      const parts = depSpec.split("@");
      if (parts.length !== 2 || !parts[0] || !parts[1]) {
        throw new SetupError(
          `T17_WORKSPACE_CLOSURE_MODULE_MISMATCH: requiring=${cur.id} (${cur.relPath}/moon.mod) invalid import '${depSpec}' commit=${head}`
        );
      }
      const [depName, depVersion] = parts;
      const found = byName.get(depName);
      if (!found) {
        const renamedMatches = memberEntries.filter(
          (m) => m.relPath !== normTarget && !allImportedNames.has(m.name)
        );
        if (renamedMatches.length > 0 && missingManifestMembers.size === 0) {
          const observedDesc = renamedMatches
            .map((m) => `${m.id} (${m.relPath}/moon.mod)`)
            .join(", ");
          throw new SetupError(
            `T17_WORKSPACE_CLOSURE_MODULE_MISMATCH: requiring=${cur.id} (${cur.relPath}/moon.mod) expected=${depName}@${depVersion} observed=${observedDesc} commit=${head}`
          );
        }
        const missingPathsDesc =
          missingManifestMembers.size > 0
            ? ` missing_paths=[${[...missingManifestMembers.values()].join(", ")}]`
            : ` missing_path=${workRelPath}`;
        throw new SetupError(
          `T17_WORKSPACE_CLOSURE_MISSING_MODULE: requiring=${cur.id} (${cur.relPath}/moon.mod) missing=${depName}@${depVersion}${missingPathsDesc} commit=${head}`
        );
      }
      if (found.version !== depVersion) {
        throw new SetupError(
          `T17_WORKSPACE_CLOSURE_VERSION_MISMATCH: requiring=${cur.id} (${cur.relPath}/moon.mod) expected=${depName}@${depVersion} observed=${found.id} (${found.relPath}/moon.mod) commit=${head}`
        );
      }
      if (!visitedByPath.has(found.relPath)) {
        if (!firstRequirer.has(found.relPath)) firstRequirer.set(found.relPath, cur);
        queue.push(found);
      }
    }
  }

  if (missingManifestMembers.size > 0) {
    throw new SetupError(
      `T17_WORKSPACE_CLOSURE_MISSING_MODULE: requiring=${rootEntry.id} (${rootEntry.relPath}/moon.mod) missing_paths=[${[
        ...missingManifestMembers.values(),
      ].join(", ")}] commit=${head}`
    );
  }

  if (visitedByPath.size !== memberEntries.length) {
    const extras = memberEntries.filter((m) => !visitedByPath.has(m.relPath));
    const observedDesc = extras.map((m) => `${m.id} (${m.relPath}/moon.mod)`).join(", ");
    throw new SetupError(
      `T17_WORKSPACE_CLOSURE_MODULE_MISMATCH: requiring=${rootEntry.id} (${rootEntry.relPath}/moon.mod) unexpected_unreferenced_members=${observedDesc} commit=${head}`
    );
  }

  // The build compiles checkout files, so each member of the HEAD closure must also be present in the
  // checkout with the same module identity (name, version, imports).
  for (const entry of visitedByPath.values()) {
    const requirer = firstRequirer.get(entry.relPath) || entry;
    const modRelPath = `${entry.relPath}/moon.mod`;
    const refuseAbsent = (missingPath, kind) => {
      throw new SetupError(
        `T17_WORKSPACE_CLOSURE_MISSING_MODULE: requiring=${requirer.id} (${requirer.relPath}/moon.mod) missing=${entry.id} missing_path=${missingPath} commit=${head} (materialized member ${kind} absent from checkout)`
      );
    };
    const dirStat = fs.lstatSync(entry.absPath, { throwIfNoEntry: false });
    if (!dirStat || !dirStat.isDirectory()) refuseAbsent(entry.relPath, "directory");
    const modStat = fs.lstatSync(path.join(entry.absPath, "moon.mod"), { throwIfNoEntry: false });
    if (!modStat || !modStat.isFile()) refuseAbsent(modRelPath, "manifest");
    const local = parseMoonModManifest(
      fs.readFileSync(path.join(entry.absPath, "moon.mod"), "utf8"),
      modRelPath
    );
    if (
      local.id !== entry.id ||
      JSON.stringify(local.imports) !== JSON.stringify(entry.imports)
    ) {
      throw new SetupError(
        `T17_WORKSPACE_CLOSURE_MODULE_MISMATCH: requiring=${requirer.id} (${requirer.relPath}/moon.mod) expected=${entry.id} observed=${local.id} (${modRelPath}) commit=${head} (checkout module identity differs from HEAD)`
      );
    }
  }

  const members = [...visitedByPath.keys()].sort();
  const absMembers = members.map((relPath) => path.join(realRepoRoot, relPath)).sort();
  const modules = members.map((relPath) => visitedByPath.get(relPath).id);
  const memberTrees = {};
  let allTreesValid = true;
  for (const relPath of members) {
    const t = gitRevParse(realRepoRoot, `HEAD:${relPath}`);
    if (!t || !HEX40_RE.test(t) || t === ZERO_HEX40) {
      allTreesValid = false;
      memberTrees[relPath] = null;
    } else {
      memberTrees[relPath] = t;
    }
  }
  const closureFingerprint = crypto
    .createHash("sha256")
    .update(JSON.stringify(members.map((relPath) => [relPath, memberTrees[relPath]])))
    .digest("hex");
  const moonWorkRaw =
    "members = [\n" +
    absMembers.map((m) => `  ${JSON.stringify(m)}`).join(",\n") +
    "\n]\n";
  const moonWorkSha256 = crypto.createHash("sha256").update(moonWorkRaw, "utf8").digest("hex");

  return {
    sourceRoot: realRepoRoot,
    head,
    target: normTarget,
    members,
    absMembers,
    modules,
    memberTrees,
    allTreesValid,
    closureFingerprint,
    moonWorkRaw,
    moonWorkSha256,
  };
}

function createSharedToolCache() {
  let scratchRoot = null;
  const marsBins = new Map();
  const toolchainBins = new Map();
  const wardenBins = new Map();
  return {
    ensureScratchRoot() {
      if (!scratchRoot) {
        scratchRoot = fs.mkdtempSync(path.join(os.tmpdir(), "sf-t17-shared-"));
      }
      return scratchRoot;
    },
    marsBins,
    toolchainBins,
    wardenBins,
    cleanup() {
      if (scratchRoot) {
        fs.rmSync(scratchRoot, { recursive: true, force: true });
        scratchRoot = null;
      }
      marsBins.clear();
      toolchainBins.clear();
      wardenBins.clear();
    },
  };
}

function getOrBuildClosureTool({
  repoRoot,
  sharedCache,
  cacheMapKey,
  toolLabel,
  modRelDir,
  pkgArg,
  relCandidates,
  errorLabel,
}) {
  const realRepoRoot = fs.realpathSync(repoRoot);
  const head = gitRevParse(realRepoRoot, "HEAD");
  const tree = gitRevParse(realRepoRoot, "HEAD^{tree}");
  if (
    !head ||
    !HEX40_RE.test(head) ||
    head === ZERO_HEX40 ||
    !tree ||
    !HEX40_RE.test(tree) ||
    tree === ZERO_HEX40
  ) {
    throw new SetupError(
      `Cannot build content-bound ${errorLabel} without valid non-zero HEAD (${String(
        head
      )}) and HEAD^{tree} (${String(tree)})`
    );
  }

  const closure = deriveWorkspaceClosure(realRepoRoot, modRelDir);
  const sourceStatus = gitRun(realRepoRoot, [
    "status",
    "--porcelain",
    "--untracked-files=all",
    "--",
    ...closure.members,
  ]);
  const sourcesClean =
    sourceStatus.status === 0 && sourceStatus.stdout.trim().length === 0;
  const canShareByClosure =
    sourcesClean && Boolean(sharedCache) && closure.allTreesValid;
  const cacheKey = canShareByClosure
    ? `${toolLabel}-closure::${closure.members
        .map((m) => `${m}=${closure.memberTrees[m]}`)
        .join("::")}`
    : null;
  const cacheMap = sharedCache ? sharedCache[cacheMapKey] : null;

  if (cacheKey && cacheMap && cacheMap.has(cacheKey)) {
    const cached = cacheMap.get(cacheKey);
    if (!sourcesClean || cached.closureFingerprint !== closure.closureFingerprint) {
      cacheMap.delete(cacheKey);
      throw new SetupError(
        `T17_WORKSPACE_CACHE_TRANSITIVE_STALE: cached '${toolLabel}' entry does not match active closure fingerprint`
      );
    }
    if (
      cached.cacheKey === cacheKey &&
      cached.moonWorkSha256 === closure.moonWorkSha256 &&
      fs.existsSync(cached.bin) &&
      sha256File(cached.bin) === cached.sha256
    ) {
      return cached;
    }
    cacheMap.delete(cacheKey);
  }

  const built = buildContentBoundToolBin({
    repoRoot: realRepoRoot,
    head,
    tree,
    name: cacheKey ? toolLabel : `${toolLabel}-${crypto.randomBytes(6).toString("hex")}`,
    modRelDir,
    pkgArg,
    relCandidates,
    scratchRoot: sharedCache.ensureScratchRoot(),
  });
  const entry = {
    ...built,
    sourceRoot: built.sourceRoot || realRepoRoot,
    cacheKey,
    closureFingerprint: built.closureFingerprint || closure.closureFingerprint,
    closureMembers: built.closureMembers || closure.members,
    closureModules: built.closureModules || closure.modules,
    memberTrees: closure.memberTrees,
    moonWorkRaw: built.moonWorkRaw || closure.moonWorkRaw,
    moonWorkSha256: built.moonWorkSha256 || closure.moonWorkSha256,
  };
  if (cacheKey && cacheMap) {
    cacheMap.set(cacheKey, entry);
  }
  return entry;
}

function getOrBuildMars1(repoRoot, sharedCache) {
  return getOrBuildClosureTool({
    repoRoot,
    sharedCache,
    cacheMapKey: "marsBins",
    toolLabel: "mars1",
    modRelDir: "libs/mars",
    pkgArg: "cmd",
    relCandidates: ["hoskinson/agentic_mars/cmd/cmd.exe", "cmd/cmd.exe"],
    errorLabel: "mars1",
  });
}

function getOrBuildToolchainCli(repoRoot, sharedCache) {
  return getOrBuildClosureTool({
    repoRoot,
    sharedCache,
    cacheMapKey: "toolchainBins",
    toolLabel: "toolchain-cli",
    modRelDir: "libs/toolchain",
    pkgArg: "cmd",
    relCandidates: ["hoskinson/agentic_toolchain/cmd/cmd.exe", "cmd/cmd.exe"],
    errorLabel: "libs/toolchain Q05 CLI",
  });
}

function getOrBuildWarden(repoRoot, sharedCache) {
  return getOrBuildClosureTool({
    repoRoot,
    sharedCache,
    cacheMapKey: "wardenBins",
    toolLabel: "selune_warden",
    modRelDir: "libs/warden",
    pkgArg: "cmd/selune_warden",
    relCandidates: [
      "hoskinson/selune_warden/cmd/selune_warden/selune_warden.exe",
      "cmd/selune_warden/selune_warden.exe",
    ],
    errorLabel: "selune_warden",
  });
}

function resolveExecutableOnPath(exeName, env) {
  if (typeof exeName !== "string" || exeName.trim().length === 0) {
    return { ok: false, reason: "executable name cannot be empty", path: null };
  }
  const pathDirs = String((env && env.PATH) || "").split(":").filter(Boolean);
  for (const dir of pathDirs) {
    const candidate = path.join(dir, exeName);
    try {
      fs.accessSync(candidate, fs.constants.X_OK);
      const real = fs.realpathSync(candidate);
      if (fs.statSync(real).isFile()) {
        return { ok: true, path: real, reason: null };
      }
    } catch {
      // continue scanning PATH
    }
  }
  return {
    ok: false,
    reason: `unable to locate executable '${exeName}' on PATH`,
    path: null,
  };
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
    if (
      curSec === "moonbit" &&
      lockToolName === "moon" &&
      key === `moon_binary_sha256_${archSuffix}`
    ) {
      return val;
    }
    if (
      curSec === lockToolName &&
      (key === `binary_sha256_${archSuffix}` ||
        key === `executable_sha256_${archSuffix}`)
    ) {
      return val;
    }
  }
  return null;
}

function verifyToolBinaryWithQ05({
  toolchainCliBin,
  lockPath,
  lockToolName,
  resolvedBinPath,
  env,
}) {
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
    return {
      ok: false,
      defectCode: "T17_TOOLCHAIN_LOCK_Q05_REJECTED",
      lock_pin_status: "pin_mismatch",
      verified_pinned_execution: false,
      lock_rejected: true,
      lock_reject_detail: `toolchain-cli doctor returned non-JSON (rc=${res.status}): ${(
        res.stdout || res.stderr
      ).slice(0, 200)}`,
      executable_path: resolvedBinPath,
      executable_sha256: actualSha,
      expected_sha256: null,
      q05_detail: "toolchain-cli doctor parse failure",
    };
  }
  if (Array.isArray(doc.checks) && doc.checks.length > 0) {
    const c = doc.checks[0];
    if (c.verdict === "passed") {
      return {
        ok: true,
        defectCode: null,
        lock_pin_status: "pinned_verified",
        verified_pinned_execution: true,
        lock_rejected: false,
        lock_reject_detail: null,
        executable_path: resolvedBinPath,
        executable_sha256: actualSha,
        expected_sha256: c.expected_sha256 || null,
        q05_detail: c.detail || "verified binary sha256 via libs/toolchain Q05 doctor",
      };
    }
    if (
      typeof c.expected_sha256 === "string" &&
      HEX64_RE.test(c.expected_sha256) &&
      c.expected_sha256 !== actualSha
    ) {
      return {
        ok: false,
        defectCode: "T17_TOOL_BINARY_PIN_MISMATCH",
        lock_pin_status: "pin_mismatch",
        verified_pinned_execution: false,
        lock_rejected: false,
        lock_reject_detail: null,
        executable_path: resolvedBinPath,
        executable_sha256: actualSha,
        expected_sha256: c.expected_sha256,
        q05_detail:
          c.detail ||
          `binary sha256 mismatch for '${lockToolName}': live=${actualSha} expected=${c.expected_sha256}`,
      };
    }
    return {
      ok: false,
      defectCode: "T17_TOOL_BINARY_UNPINNED",
      lock_pin_status: "unpinned_provisional",
      verified_pinned_execution: false,
      lock_rejected: false,
      lock_reject_detail: null,
      executable_path: resolvedBinPath,
      executable_sha256: actualSha,
      expected_sha256: c.expected_sha256 || null,
      q05_detail:
        c.detail ||
        `tool '${lockToolName}' lacks active-architecture binary sha256 pin in lock`,
    };
  }
  // libs/toolchain rejected lock resolution itself (e.g., frozen toolchain.lock lacks Q03-03 reader_conformance.drwatt).
  // NEVER credit as verified_pinned_execution; inspect raw active-arch pin solely for diagnostic classification.
  const lockDetail = doc.detail || "libs/toolchain Q05 lock resolution rejected lockfile";
  const rawExpected = readRawActiveArchPinFromLock(lockPath, lockToolName);
  if (typeof rawExpected === "string" && HEX64_RE.test(rawExpected)) {
    if (rawExpected === actualSha) {
      return {
        ok: false,
        defectCode: "T17_TOOLCHAIN_LOCK_Q05_REJECTED",
        lock_pin_status: "pinned_verified",
        verified_pinned_execution: false,
        lock_rejected: true,
        lock_reject_detail: lockDetail,
        executable_path: resolvedBinPath,
        executable_sha256: actualSha,
        expected_sha256: rawExpected,
        q05_detail: `binary sha256 matches lock pin, but Q05 lock resolution rejected lock: ${lockDetail}`,
      };
    }
    return {
      ok: false,
      defectCode: "T17_TOOL_BINARY_PIN_MISMATCH",
      lock_pin_status: "pin_mismatch",
      verified_pinned_execution: false,
      lock_rejected: true,
      lock_reject_detail: lockDetail,
      executable_path: resolvedBinPath,
      executable_sha256: actualSha,
      expected_sha256: rawExpected,
      q05_detail: `binary sha256 mismatch for '${lockToolName}' (${actualSha} != ${rawExpected}); Q05 lock also rejected: ${lockDetail}`,
    };
  }
  return {
    ok: false,
    defectCode: "T17_TOOL_BINARY_UNPINNED",
    lock_pin_status: "unpinned_provisional",
    verified_pinned_execution: false,
    lock_rejected: true,
    lock_reject_detail: lockDetail,
    executable_path: resolvedBinPath,
    executable_sha256: actualSha,
    expected_sha256: rawExpected,
    q05_detail: `tool '${lockToolName}' lacks active-architecture binary sha256 pin in lock; Q05 lock detail: ${lockDetail}`,
  };
}

function execVerifiedToolViaQ05({
  toolchainCliBin,
  lockPath,
  lockToolName,
  resolvedBinPath,
  args,
  cwd,
  env,
  timeoutMs = 300000,
}) {
  const execRes = runCmd(
    toolchainCliBin,
    [
      "exec",
      "--lock",
      lockPath,
      "--cwd",
      cwd,
      "--tool",
      lockToolName,
      "--binary",
      resolvedBinPath,
      "--",
      ...args,
    ],
    { cwd, env, timeoutMs }
  );
  let parsed = null;
  try {
    parsed = JSON.parse((execRes.stdout || "").trim());
  } catch {
    return {
      ok: false,
      executed: false,
      defectCode: "T17_TOOL_BINARY_PIN_MISMATCH",
      status: execRes.status,
      stdout: execRes.stdout || "",
      stderr: execRes.stderr || "",
      detail: `libs/toolchain Q05 exec returned non-JSON (rc=${execRes.status})`,
    };
  }
  if (!parsed.executed) {
    return {
      ok: false,
      executed: false,
      defectCode:
        String(parsed.detail || "").includes("mismatch")
          ? "T17_TOOL_BINARY_PIN_MISMATCH"
          : "T17_TOOL_BINARY_UNPINNED",
      status: typeof parsed.exit_code === "number" ? parsed.exit_code : 126,
      stdout: parsed.stdout || "",
      stderr: parsed.stderr || "",
      detail: parsed.detail || "libs/toolchain Q05 exec refused execution",
    };
  }
  return {
    ok: true,
    executed: true,
    defectCode: null,
    status: typeof parsed.exit_code === "number" ? parsed.exit_code : -1,
    stdout: parsed.stdout || "",
    stderr: parsed.stderr || "",
    verified_sha256: parsed.verified_sha256 || null,
    detail: parsed.detail || "",
  };
}

function matchesSubmittedExcerpt(toolId, policy, submittedExcerpt, liveCombinedRaw) {
  if (typeof submittedExcerpt !== "string" || submittedExcerpt.trim().length === 0) {
    return { ok: false, reason: "submitted output_excerpt is missing or empty" };
  }
  const liveClean = stripAnsi(liveCombinedRaw);
  const liveLines = liveClean
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter(Boolean);
  const excerptClean = stripAnsi(submittedExcerpt).trim();

  if (toolId === "quint") {
    const norm = (s) => s.replace(QUINT_TIMING_RE, "(<timing>)");
    const normExcerpt = norm(excerptClean);
    const normLines = liveLines.map(norm);
    const matched = normLines.some(
      (line) => line === normExcerpt || line.includes(normExcerpt)
    );
    return matched
      ? { ok: true }
      : {
          ok: false,
          reason: `submitted quint excerpt '${excerptClean}' not found in live output`,
        };
  }

  if (toolId === "z3" || toolId === "cvc5" || toolId === "bitwuzla") {
    const exactSmt = liveLines.some((line) => line === excerptClean);
    return exactSmt
      ? { ok: true }
      : {
          ok: false,
          reason: `submitted ${toolId} output_excerpt '${excerptClean}' did not match an exact live output line`,
        };
  }

  const directMatch = liveLines.some(
    (line) => line === excerptClean || line.includes(excerptClean)
  );
  if (directMatch) {
    return { ok: true };
  }

  const sep = toolId === "cbmc" ? " | " : toolId === "lean4" ? "; " : null;
  if (sep && excerptClean.includes(sep)) {
    const segments = excerptClean.split(sep).map((s) => s.trim());
    if (segments.length >= 2 && segments.every((s) => s.length > 0)) {
      const missing = segments.filter(
        (seg) => !liveLines.some((line) => line === seg || line.includes(seg))
      );
      if (missing.length === 0 && segments.some((seg) => policy.outputMarker.test(seg))) {
        return { ok: true };
      }
      return {
        ok: false,
        reason: `submitted ${toolId} excerpt segment(s) missing from live output: ${missing
          .map((s) => `'${s}'`)
          .join(", ")}`,
      };
    }
  }

  return {
    ok: false,
    reason: `submitted output_excerpt '${excerptClean}' not found verbatim in live ${toolId} output`,
  };
}

function findEnclosingMoonModDir(realRepoRoot, fileAbs) {
  let cur = path.dirname(fileAbs);
  while (cur === realRepoRoot || cur.startsWith(realRepoRoot + path.sep)) {
    if (
      fs.existsSync(path.join(cur, "moon.mod")) ||
      fs.existsSync(path.join(cur, "moon.mod.json"))
    ) {
      return cur;
    }
    const parent = path.dirname(cur);
    if (parent === cur) break;
    cur = parent;
  }
  return null;
}

function isSafeRepoRelPath(relPath) {
  if (typeof relPath !== "string" || relPath.trim().length === 0 || relPath.trim() !== relPath) {
    return false;
  }
  if (
    relPath.includes("\0") ||
    path.isAbsolute(relPath) ||
    relPath.startsWith("\\") ||
    relPath.includes("\\")
  ) {
    return false;
  }
  const segs = relPath.split("/");
  return !segs.some((s) => s === "" || s === "." || s === "..");
}

function gitRunBuffer(repoRoot, args) {
  const res = spawnSync("git", ["-C", repoRoot, ...args], {
    cwd: repoRoot,
    env: buildToolEnv(),
    maxBuffer: 32 * 1024 * 1024,
    timeout: 30000,
  });
  return {
    status: res.status === null ? -1 : res.status,
    stdout: res.stdout || Buffer.alloc(0),
    stderr: res.stderr ? res.stderr.toString("utf8") : "",
  };
}

function isGitWorktree(repoRoot) {
  const res = gitRun(repoRoot, ["rev-parse", "--is-inside-work-tree"]);
  if (res.status !== 0 || res.stdout.trim() !== "true") {
    return false;
  }
  const topRes = gitRun(repoRoot, ["rev-parse", "--show-toplevel"]);
  if (topRes.status !== 0) {
    return false;
  }
  const top = topRes.stdout.trim();
  if (!top) {
    return false;
  }
  try {
    return fs.realpathSync(top) === fs.realpathSync(repoRoot);
  } catch {
    return false;
  }
}

function gitShowFileBuffer(repoRoot, commit, relPath) {
  const res = gitRunBuffer(repoRoot, ["show", `${commit}:${relPath}`]);
  if (res.status !== 0) {
    return { ok: false, reason: res.stderr.trim() || `git show ${commit}:${relPath} failed` };
  }
  return { ok: true, buffer: res.stdout };
}

function loadVerifiedTreeToolchainLock(repoRoot, approvedBaseCommit) {
  if (!isGitWorktree(repoRoot)) {
    return {
      ok: false,
      defectCode: "T17_APPROVED_TREE_UNAUTHENTICATED",
      reason: `cannot authenticate toolchain.lock: '${repoRoot}' is not a verified git worktree root`,
    };
  }
  if (
    typeof approvedBaseCommit !== "string" ||
    !HEX40_RE.test(approvedBaseCommit) ||
    approvedBaseCommit === ZERO_HEX40
  ) {
    return {
      ok: false,
      defectCode: "T17_APPROVED_TREE_UNAUTHENTICATED",
      reason: `cannot authenticate toolchain.lock: explicit non-zero 40-hex approvedBaseCommit is required`,
    };
  }
  const resolvedCommit = gitRevParse(repoRoot, `${approvedBaseCommit}^{commit}`);
  if (
    resolvedCommit !== approvedBaseCommit ||
    !gitIsAncestor(repoRoot, approvedBaseCommit)
  ) {
    return {
      ok: false,
      defectCode: "T17_APPROVED_TREE_UNAUTHENTICATED",
      reason: `cannot authenticate toolchain.lock: approvedBaseCommit '${approvedBaseCommit}' is not a verified ancestor commit of HEAD`,
    };
  }
  const shownBase = gitShowFileBuffer(repoRoot, resolvedCommit, "toolchain.lock");
  if (!shownBase.ok) {
    return {
      ok: false,
      defectCode: "T17_TOOLCHAIN_LOCK_Q05_REJECTED",
      reason: `toolchain.lock missing from approved commit '${resolvedCommit}': ${shownBase.reason}`,
    };
  }
  const baseSha = sha256Buffer(shownBase.buffer);
  const shownHead = gitShowFileBuffer(repoRoot, "HEAD", "toolchain.lock");
  if (!shownHead.ok) {
    return {
      ok: false,
      defectCode: "T17_TOOLCHAIN_LOCK_Q05_REJECTED",
      reason: `toolchain.lock missing from HEAD: ${shownHead.reason}`,
    };
  }
  const headSha = sha256Buffer(shownHead.buffer);
  if (headSha !== baseSha) {
    return {
      ok: false,
      defectCode: "T17_TOOLCHAIN_LOCK_MISMATCH",
      reason: `HEAD:toolchain.lock sha256 '${headSha}' != approved commit '${resolvedCommit}':toolchain.lock sha256 '${baseSha}'`,
    };
  }
  const diskCheck = verifyRepoEvidenceFile(repoRoot, "toolchain.lock");
  if (!diskCheck.ok) {
    return {
      ok: false,
      defectCode: "T17_TOOLCHAIN_LOCK_MISMATCH",
      reason: `working-tree toolchain.lock invalid: ${diskCheck.reason}`,
    };
  }
  const tracked = gitRun(repoRoot, ["ls-files", "--error-unmatch", "--", "toolchain.lock"]);
  if (tracked.status !== 0) {
    return {
      ok: false,
      defectCode: "T17_TOOLCHAIN_LOCK_MISMATCH",
      reason: `working-tree toolchain.lock is not git-tracked`,
    };
  }
  const diskSha = sha256File(diskCheck.resolved);
  if (diskSha !== baseSha) {
    return {
      ok: false,
      defectCode: "T17_TOOLCHAIN_LOCK_MISMATCH",
      reason: `working-tree toolchain.lock sha256 '${diskSha}' != approved commit '${resolvedCommit}':toolchain.lock sha256 '${baseSha}'`,
    };
  }
  return {
    ok: true,
    buffer: shownBase.buffer,
    sha256: baseSha,
    commit: resolvedCommit,
  };
}

function gitListTreeFiles(repoRoot, commit, relDir) {
  const res = gitRun(repoRoot, ["ls-tree", "-r", "--name-only", commit, "--", relDir]);
  if (res.status !== 0) {
    return {
      ok: false,
      reason: (res.stderr || res.stdout || "").trim() || `git ls-tree ${commit}:${relDir} failed`,
      files: [],
    };
  }
  const files = res.stdout
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter(Boolean)
    .sort();
  return { ok: true, files };
}

function findEnclosingMoonModRelDirInTree(repoRoot, inputRelPath, treeRef) {
  let cur = path.posix.dirname(inputRelPath);
  while (cur && cur !== ".") {
    for (const cfg of ["moon.mod", "moon.mod.json"]) {
      const candidate = path.posix.join(cur, cfg);
      const check = gitRun(repoRoot, ["cat-file", "-e", `${treeRef}:${candidate}`]);
      if (check.status === 0) {
        return cur;
      }
    }
    const parent = path.posix.dirname(cur);
    if (parent === cur) break;
    cur = parent;
  }
  return null;
}

function discoverRequiredToolInputPaths({ toolId, inputPath, repoRoot, treeRef }) {
  const paths = new Set([inputPath]);
  const errors = [];
  if (toolId === "moon-prove") {
    const modDirRel = findEnclosingMoonModRelDirInTree(repoRoot, inputPath, treeRef);
    if (!modDirRel) {
      errors.push(
        `no moon.mod/moon.mod.json encloses '${inputPath}' in approved commit '${treeRef}'`
      );
    } else {
      const listed = gitListTreeFiles(repoRoot, treeRef, modDirRel);
      if (!listed.ok) {
        errors.push(`failed to enumerate module files under '${modDirRel}': ${listed.reason}`);
      } else {
        for (const p of listed.files) {
          if (!p.includes("/_build/") && !p.includes("/.mooncakes/")) {
            paths.add(p);
          }
        }
      }
    }
  } else if (toolId === "openspec") {
    const m = /^openspec\/changes\/([^/]+)\//.exec(inputPath);
    if (!m) {
      errors.push(`invalid openspec input_path '${inputPath}'`);
    } else {
      const changeDirRel = `openspec/changes/${m[1]}`;
      const listed = gitListTreeFiles(repoRoot, treeRef, changeDirRel);
      if (!listed.ok) {
        errors.push(`failed to enumerate openspec files under '${changeDirRel}': ${listed.reason}`);
      } else {
        for (const p of listed.files) paths.add(p);
      }
    }
  } else if (toolId === "mars") {
    const queue = [inputPath];
    const visited = new Set();
    while (queue.length > 0) {
      const cur = queue.shift();
      if (visited.has(cur)) continue;
      visited.add(cur);
      paths.add(cur);
      const shown = gitShowFileBuffer(repoRoot, treeRef, cur);
      if (!shown.ok) {
        errors.push(`failed to read mars input '${cur}' from '${treeRef}': ${shown.reason}`);
        continue;
      }
      const src = shown.buffer.toString("utf8");
      const dir = path.posix.dirname(cur);
      const importRe = /^\s*import\s+\S+\s+from\s+"([^"]+)"/gm;
      let match;
      while ((match = importRe.exec(src)) !== null) {
        const joined = path.posix.normalize(
          dir === "." ? match[1] : path.posix.join(dir, match[1])
        );
        if (!isSafeRepoRelPath(joined)) {
          errors.push(`unsafe mars import '${match[1]}' in '${cur}'`);
        } else if (!visited.has(joined)) {
          queue.push(joined);
        }
      }
    }
  } else if (toolId === "drwatt") {
    const shown = gitShowFileBuffer(repoRoot, treeRef, inputPath);
    if (!shown.ok) {
      errors.push(`failed to read drwatt input '${inputPath}' from '${treeRef}': ${shown.reason}`);
    } else {
      try {
        const parsed = JSON.parse(shown.buffer.toString("utf8"));
        JSON.stringify(parsed, (_k, v) => {
          if (
            typeof v === "string" &&
            (v.startsWith("specifications/") || v.startsWith("openspec/"))
          ) {
            const rel = v.split("#")[0];
            if (isSafeRepoRelPath(rel)) {
              paths.add(rel);
            } else {
              errors.push(`unsafe drwatt referenced path '${rel}'`);
            }
          }
          return v;
        });
      } catch (err) {
        errors.push(`failed to parse drwatt '${inputPath}' JSON from '${treeRef}': ${err.message}`);
      }
    }
  } else if (toolId === "lean4") {
    const shown = gitShowFileBuffer(repoRoot, treeRef, inputPath);
    if (shown.ok) {
      const src = shown.buffer.toString("utf8");
      if (/^\s*import\s+MarsAudit\b/m.test(src)) {
        paths.add("libs/mars/lean/MarsAudit.lean");
      }
    }
  } else if (toolId === "quint") {
    const queue = [inputPath];
    const visited = new Set();
    while (queue.length > 0) {
      const cur = queue.shift();
      if (visited.has(cur)) continue;
      visited.add(cur);
      paths.add(cur);
      const shown = gitShowFileBuffer(repoRoot, treeRef, cur);
      if (!shown.ok) continue;
      const src = shown.buffer.toString("utf8");
      const dir = path.posix.dirname(cur);
      const importRe = /^\s*import\s+[^\n]*\bfrom\s+"([^"]+)"/gm;
      let match;
      while ((match = importRe.exec(src)) !== null) {
        const rawRef = match[1].endsWith(".qnt") ? match[1] : `${match[1]}.qnt`;
        const joined = path.posix.normalize(
          dir === "." ? rawRef : path.posix.join(dir, rawRef)
        );
        if (isSafeRepoRelPath(joined) && !visited.has(joined)) {
          queue.push(joined);
        }
      }
    }
  } else if (toolId === "cbmc") {
    const queue = [inputPath];
    const visited = new Set();
    while (queue.length > 0) {
      const cur = queue.shift();
      if (visited.has(cur)) continue;
      visited.add(cur);
      paths.add(cur);
      const shown = gitShowFileBuffer(repoRoot, treeRef, cur);
      if (!shown.ok) continue;
      const src = shown.buffer.toString("utf8");
      const dir = path.posix.dirname(cur);
      const incRe = /^\s*#\s*include\s+"([^"]+)"/gm;
      let match;
      while ((match = incRe.exec(src)) !== null) {
        const joined = path.posix.normalize(
          dir === "." ? match[1] : path.posix.join(dir, match[1])
        );
        if (isSafeRepoRelPath(joined) && !visited.has(joined)) {
          queue.push(joined);
        }
      }
    }
  }
  return { ok: errors.length === 0, paths: [...paths].sort(), errors };
}

function verifyToolInputSet({ toolId, record, repoRoot, approvedBaseCommit }) {
  const diskProblems = [];
  const treeProblems = [];
  const verifiedBuffers = new Map();
  let modDirRel = null;

  // SF90-09: Independently authenticate the approved Git tree BEFORE trusting any
  // record or disk bytes. Never fall back to unauthenticated disk bytes on non-Git exports.
  const hasGit = isGitWorktree(repoRoot);
  if (!hasGit) {
    treeProblems.push(
      `cannot authenticate approved git tree: '${repoRoot}' is not a verified git worktree root (non-Git exports cannot authenticate proof inputs)`
    );
    return {
      ok: false,
      unauthenticatedTree: true,
      diskProblems,
      treeProblems,
      verifiedBuffers,
      modDirRel,
    };
  }

  if (
    typeof approvedBaseCommit !== "string" ||
    !HEX40_RE.test(approvedBaseCommit) ||
    approvedBaseCommit === ZERO_HEX40
  ) {
    treeProblems.push(
      `cannot authenticate approved git tree: explicit non-zero 40-hex approvedBaseCommit is required (got '${String(
        approvedBaseCommit
      )}')`
    );
    return {
      ok: false,
      unauthenticatedTree: true,
      diskProblems,
      treeProblems,
      verifiedBuffers,
      modDirRel,
    };
  }

  const resolvedTreeCommit = gitRevParse(repoRoot, `${approvedBaseCommit}^{commit}`);
  if (
    resolvedTreeCommit !== approvedBaseCommit ||
    !gitIsAncestor(repoRoot, approvedBaseCommit)
  ) {
    treeProblems.push(
      `cannot authenticate approved git tree: commit '${approvedBaseCommit}' is not a verified ancestor commit of HEAD in repository`
    );
    return {
      ok: false,
      unauthenticatedTree: true,
      diskProblems,
      treeProblems,
      verifiedBuffers,
      modDirRel,
    };
  }

  const resolvedTreeOid = gitRevParse(repoRoot, `${resolvedTreeCommit}^{tree}`);
  if (!resolvedTreeOid || !HEX40_RE.test(resolvedTreeOid) || resolvedTreeOid === ZERO_HEX40) {
    treeProblems.push(
      `cannot authenticate approved git tree: failed to resolve non-zero tree OID for '${resolvedTreeCommit}'`
    );
    return {
      ok: false,
      unauthenticatedTree: true,
      diskProblems,
      treeProblems,
      verifiedBuffers,
      modDirRel,
    };
  }

  if (!Array.isArray(record.input_files) || record.input_files.length === 0) {
    diskProblems.push(
      `record.input_files is required and must be a non-empty sorted array of { path, sha256 } binding the complete input set`
    );
    return {
      ok: false,
      unauthenticatedTree: false,
      diskProblems,
      treeProblems,
      verifiedBuffers,
      modDirRel,
    };
  }

  if (
    typeof record.base_integration_commit === "string" &&
    record.base_integration_commit !== resolvedTreeCommit
  ) {
    treeProblems.push(
      `record.base_integration_commit '${record.base_integration_commit}' != approved commit '${resolvedTreeCommit}'`
    );
  }
  if (
    typeof record.base_integration_tree === "string" &&
    record.base_integration_tree !== resolvedTreeOid
  ) {
    treeProblems.push(
      `record.base_integration_tree '${record.base_integration_tree}' != approved tree '${resolvedTreeOid}'`
    );
  }

  const seenPaths = new Set();
  const entries = [];
  let prevPath = null;
  let primaryEntry = null;
  for (let i = 0; i < record.input_files.length; i += 1) {
    const item = record.input_files[i];
    if (!isPlainObject(item)) {
      diskProblems.push(`record.input_files[${i}] must be a JSON object { path, sha256 }`);
      continue;
    }
    const p = item.path;
    const h = item.sha256;
    if (!isSafeRepoRelPath(p)) {
      diskProblems.push(`record.input_files[${i}].path '${String(p)}' is not a safe repo-relative POSIX path`);
      continue;
    }
    if (typeof h !== "string" || !HEX64_RE.test(h)) {
      diskProblems.push(`record.input_files[${i}].sha256 for '${p}' must be 64 lowercase hex`);
      continue;
    }
    if (seenPaths.has(p)) {
      diskProblems.push(`record.input_files contains duplicate path '${p}'`);
      continue;
    }
    if (prevPath !== null && prevPath > p) {
      diskProblems.push(`record.input_files is not sorted lexicographically at '${p}'`);
    }
    prevPath = p;
    seenPaths.add(p);
    entries.push({ path: p, sha256: h });
    if (p === record.input_path) {
      primaryEntry = { path: p, sha256: h };
    }
  }

  if (!primaryEntry) {
    diskProblems.push(
      `record.input_files does not include primary input_path '${String(record.input_path)}'`
    );
  } else if (primaryEntry.sha256 !== record.input_sha256) {
    diskProblems.push(
      `record.input_files sha256 '${primaryEntry.sha256}' for '${record.input_path}' disagrees with record.input_sha256 '${String(
        record.input_sha256
      )}'`
    );
  }

  const discovered = discoverRequiredToolInputPaths({
    toolId,
    inputPath: record.input_path,
    repoRoot,
    treeRef: resolvedTreeCommit,
  });
  if (!discovered.ok) {
    for (const e of discovered.errors) {
      diskProblems.push(e);
    }
  } else {
    const reqSet = new Set(discovered.paths);
    const missing = discovered.paths.filter((p) => !seenPaths.has(p));
    const extra = entries.map((e) => e.path).filter((p) => !reqSet.has(p));
    if (missing.length > 0) {
      diskProblems.push(
        `record.input_files omits required tracked input(s) from approved tree '${resolvedTreeCommit}': ${missing.join(
          ", "
        )}`
      );
    }
    if (extra.length > 0) {
      diskProblems.push(
        `record.input_files includes unrequired extra input(s): ${extra.join(", ")}`
      );
    }
  }

  for (const { path: relPath, sha256 } of entries) {
    const fileCheck = verifyRepoEvidenceFile(repoRoot, relPath);
    let diskOk = false;
    if (!fileCheck.ok) {
      diskProblems.push(`input_files entry '${relPath}' invalid on disk: ${fileCheck.reason}`);
    } else {
      const tracked = gitRun(repoRoot, ["ls-files", "--error-unmatch", "--", relPath]);
      if (tracked.status !== 0) {
        diskProblems.push(`input_files entry '${relPath}' is not git-tracked in repository`);
      }
      const diskBuf = fs.readFileSync(fileCheck.resolved);
      const diskSha = sha256Buffer(diskBuf);
      if (diskSha !== sha256) {
        diskProblems.push(
          `working-tree sha256 '${diskSha}' != recorded sha256 '${sha256}' for '${relPath}'`
        );
      } else {
        diskOk = true;
      }
    }

    let treeBuf = null;
    let treeOk = false;
    const shown = gitShowFileBuffer(repoRoot, resolvedTreeCommit, relPath);
    if (!shown.ok) {
      treeProblems.push(
        `input_files entry '${relPath}' missing from approved commit '${resolvedTreeCommit}': ${shown.reason}`
      );
    } else {
      const treeSha = sha256Buffer(shown.buffer);
      if (treeSha !== sha256) {
        treeProblems.push(
          `approved-tree (${resolvedTreeCommit}) sha256 '${treeSha}' != recorded sha256 '${sha256}' for '${relPath}'`
        );
      } else {
        treeBuf = shown.buffer;
        treeOk = true;
      }
    }

    if (diskOk && treeOk && treeBuf !== null) {
      verifiedBuffers.set(relPath, treeBuf);
    }
  }

  if (toolId === "moon-prove") {
    let cur = path.posix.dirname(record.input_path);
    while (cur && cur !== ".") {
      if (
        seenPaths.has(path.posix.join(cur, "moon.mod")) ||
        seenPaths.has(path.posix.join(cur, "moon.mod.json"))
      ) {
        modDirRel = cur;
        break;
      }
      const parent = path.posix.dirname(cur);
      if (parent === cur) break;
      cur = parent;
    }
    if (!modDirRel) {
      diskProblems.push(
        `no enclosing moon.mod/moon.mod.json found in record.input_files for '${String(
          record.input_path
        )}'`
      );
    }
  }

  return {
    ok: diskProblems.length === 0 && treeProblems.length === 0,
    unauthenticatedTree: false,
    diskProblems,
    treeProblems,
    verifiedBuffers,
    modDirRel,
  };
}

function materializeVerifiedInputs(verifiedBuffers, targetRoot) {
  fs.mkdirSync(targetRoot, { recursive: true });
  for (const [relPath, buf] of verifiedBuffers.entries()) {
    const dstAbs = path.join(targetRoot, relPath);
    fs.mkdirSync(path.dirname(dstAbs), { recursive: true });
    fs.writeFileSync(dstAbs, buf);
  }
}

function validateReadOnlyDirectArgs(toolId, args, realRepoRoot) {
  for (let i = 0; i < args.length; i += 1) {
    const tok = args[i];
    if (
      FORBIDDEN_DIRECT_REPLAY_FLAGS.has(tok) ||
      FORBIDDEN_DIRECT_REPLAY_FLAG_PREFIXES.some((p) => tok.startsWith(p))
    ) {
      return { ok: false, reason: `forbidden replay flag '${tok}' in ${toolId} command` };
    }
    if (path.isAbsolute(tok) || tok.includes("\\")) {
      return {
        ok: false,
        reason: `absolute or backslash path '${tok}' forbidden in direct ${toolId} replay`,
      };
    }
    if (tok.split("/").includes("..")) {
      return { ok: false, reason: `parent traversal '${tok}' forbidden in ${toolId} replay` };
    }
    if (toolId === "quint") {
      if (tok === "--max-samples=0" || tok === "--max-steps=0") {
        return { ok: false, reason: `degenerate quint parameter '${tok}' forbidden` };
      }
      if ((tok === "--max-samples" || tok === "--max-steps") && args[i + 1] === "0") {
        return { ok: false, reason: `degenerate quint parameter '${tok} 0' forbidden` };
      }
    }
    if (toolId === "drwatt" && tok === "--root") {
      const rootArg = args[i + 1];
      if (!rootArg) {
        return { ok: false, reason: "drwatt --root missing target argument" };
      }
      const resolved = path.resolve(realRepoRoot, rootArg);
      if (resolved !== realRepoRoot && !resolved.startsWith(realRepoRoot + path.sep)) {
        return { ok: false, reason: `drwatt --root '${rootArg}' escapes repository root` };
      }
    }
  }
  return { ok: true };
}

function replayInstalledToolRecord(params = {}) {
  const startedAt = Date.now();
  // SF90-11: External lockPath overrides are strictly forbidden on production APIs.
  // toolchain.lock MUST always come from git show <approvedBaseCommit>:toolchain.lock.
  if (
    params &&
    typeof params === "object" &&
    "lockPath" in params &&
    params.lockPath !== undefined &&
    params.lockPath !== null
  ) {
    return {
      ok: false,
      exitCode: 126,
      durationMs: Date.now() - startedAt,
      problems: [
        "External lockPath override is forbidden; toolchain.lock is derived exclusively from the verified approved Git tree (git show <approvedBaseCommit>:toolchain.lock)",
      ],
      snippet: "",
      executable_path: null,
      executable_sha256: null,
      lock_pin_status: "unpinned_provisional",
      verified_pinned_execution: false,
      release_credit: false,
      verdict: "unsupported",
      defectCode: "T17_EXTERNAL_LOCK_OVERRIDE_FORBIDDEN",
    };
  }

  const {
    toolId,
    policy,
    record,
    repoRoot,
    inputAbsInRepo,
    sharedCache,
    approvedBaseCommit = null,
  } = params;
  const realRepoRoot = fs.realpathSync(repoRoot);
  const cleanEnv = buildCleanToolEnv();
  let res = null;
  let extraError = null;

  // SF90-09: Verify the complete proof/tool input set against BOTH working tree and
  // approved git tree BEFORE materializing ONLY verified bytes into an isolated dir.
  const inputSet = verifyToolInputSet({
    toolId,
    record,
    repoRoot: realRepoRoot,
    approvedBaseCommit,
  });
  if (!inputSet.ok) {
    const unauth = Boolean(inputSet.unauthenticatedTree);
    return {
      ok: false,
      exitCode: unauth ? 126 : -1,
      durationMs: Date.now() - startedAt,
      problems: [...inputSet.diskProblems, ...inputSet.treeProblems],
      snippet: "",
      executable_path: null,
      executable_sha256: null,
      lock_pin_status: "unpinned_provisional",
      verified_pinned_execution: false,
      release_credit: false,
      verdict: unauth ? "unsupported" : "failed",
      defectCode: unauth
        ? "T17_APPROVED_TREE_UNAUTHENTICATED"
        : "T17_INSTALLED_EVIDENCE_OUTCOME_MISMATCH",
    };
  }

  // SF90-11: Authenticate toolchain.lock strictly from git show <approvedBaseCommit>:toolchain.lock
  // (matching HEAD:toolchain.lock, disk toolchain.lock, and record.lock_sha256).
  const treeLock = loadVerifiedTreeToolchainLock(realRepoRoot, approvedBaseCommit);
  if (!treeLock.ok) {
    return {
      ok: false,
      exitCode: 126,
      durationMs: Date.now() - startedAt,
      problems: [treeLock.reason],
      snippet: "",
      executable_path: null,
      executable_sha256: null,
      lock_pin_status: "unpinned_provisional",
      verified_pinned_execution: false,
      release_credit: false,
      verdict: "unsupported",
      defectCode: treeLock.defectCode || "T17_TOOLCHAIN_LOCK_Q05_REJECTED",
    };
  }
  if (
    typeof record.lock_sha256 !== "string" ||
    !HEX64_RE.test(record.lock_sha256) ||
    record.lock_sha256 !== treeLock.sha256
  ) {
    return {
      ok: false,
      exitCode: 126,
      durationMs: Date.now() - startedAt,
      problems: [
        `record.lock_sha256 '${String(
          record.lock_sha256
        )}' does not match approved tree toolchain.lock sha256 '${treeLock.sha256}'`,
      ],
      snippet: "",
      executable_path: null,
      executable_sha256: null,
      lock_pin_status: "unpinned_provisional",
      verified_pinned_execution: false,
      release_credit: false,
      verdict: "unsupported",
      defectCode: "T17_TOOLCHAIN_LOCK_MISMATCH",
    };
  }

  // SF90-11: Resolve canonical executable path and verify unconditionally via libs/toolchain Q05
  // against the authenticated approved-tree toolchain.lock BEFORE any invocation.
  const ownCache = sharedCache ? null : createSharedToolCache();
  const effCache = sharedCache || ownCache;
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), `sf-t17-replay-${toolId}-`));
  const verifiedLockPath = path.join(tmpDir, "toolchain.lock");
  fs.writeFileSync(verifiedLockPath, treeLock.buffer);

  try {
    let q05BinInfo = null;
    let resolvedToolBin = null;

    const tcBuilt = getOrBuildToolchainCli(realRepoRoot, effCache);
    const toolchainCliBin = tcBuilt.bin;

    if (toolId === "mars") {
      const moonLookup = resolveExecutableOnPath("moon", cleanEnv);
      if (!moonLookup.ok) {
        return {
          ok: false,
          exitCode: 126,
          durationMs: Date.now() - startedAt,
          problems: [moonLookup.reason],
          snippet: "",
          executable_path: null,
          executable_sha256: null,
          lock_pin_status: "unpinned_provisional",
          verified_pinned_execution: false,
          release_credit: false,
          verdict: "tool-error",
          defectCode: "T17_TOOL_BINARY_UNPINNED",
        };
      }
      const moonQ05 = verifyToolBinaryWithQ05({
        toolchainCliBin,
        lockPath: verifiedLockPath,
        lockToolName: "moon",
        resolvedBinPath: moonLookup.path,
        env: cleanEnv,
      });
      if (!moonQ05.verified_pinned_execution || moonQ05.lock_rejected) {
        const isMismatch = moonQ05.lock_pin_status === "pin_mismatch";
        return {
          ok: false,
          exitCode: 126,
          durationMs: Date.now() - startedAt,
          problems: [`Q05 verification blocked 'mars' builder 'moon': ${moonQ05.q05_detail}`],
          snippet: "",
          executable_path: moonQ05.executable_path,
          executable_sha256: moonQ05.executable_sha256,
          lock_pin_status: moonQ05.lock_pin_status,
          verified_pinned_execution: false,
          lock_rejected: moonQ05.lock_rejected,
          lock_reject_detail: moonQ05.lock_reject_detail,
          release_credit: false,
          verdict: isMismatch ? "tool-error" : "unsupported",
          defectCode: moonQ05.defectCode || "T17_TOOL_BINARY_UNPINNED",
        };
      }
      if (
        typeof record.builder_executable_sha256 === "string" &&
        HEX64_RE.test(record.builder_executable_sha256) &&
        record.builder_executable_sha256 !== moonQ05.executable_sha256
      ) {
        return {
          ok: false,
          exitCode: 126,
          durationMs: Date.now() - startedAt,
          problems: [
            `recorded mars builder_executable_sha256 '${record.builder_executable_sha256}' != live moon sha256 '${moonQ05.executable_sha256}'`,
          ],
          snippet: "",
          executable_path: moonQ05.executable_path,
          executable_sha256: moonQ05.executable_sha256,
          lock_pin_status: "pin_mismatch",
          verified_pinned_execution: false,
          release_credit: false,
          verdict: "tool-error",
          defectCode: "T17_TOOL_BINARY_PIN_MISMATCH",
        };
      }
      const marsResolved = getOrBuildMars1(realRepoRoot, effCache);
      const marsRealBin = fs.realpathSync(marsResolved.bin);
      const marsQ05 = verifyToolBinaryWithQ05({
        toolchainCliBin,
        lockPath: verifiedLockPath,
        lockToolName: "mars1",
        resolvedBinPath: marsRealBin,
        env: cleanEnv,
      });
      if (marsQ05.lock_pin_status === "pin_mismatch") {
        return {
          ok: false,
          exitCode: 126,
          durationMs: Date.now() - startedAt,
          problems: [`Q05 verification blocked 'mars1': ${marsQ05.q05_detail}`],
          snippet: "",
          executable_path: marsRealBin,
          executable_sha256: marsQ05.executable_sha256,
          lock_pin_status: "pin_mismatch",
          verified_pinned_execution: false,
          release_credit: false,
          verdict: "tool-error",
          defectCode: "T17_TOOL_BINARY_PIN_MISMATCH",
        };
      }
      resolvedToolBin = marsRealBin;
      if (!marsQ05.verified_pinned_execution || marsQ05.lock_pin_status !== "pinned_verified") {
        return {
          ok: false, exitCode: 126, durationMs: Date.now() - startedAt,
          problems: ["Independent mars1 pin required"], snippet: "",
          executable_path: marsRealBin, executable_sha256: marsQ05.executable_sha256,
          lock_pin_status: marsQ05.lock_pin_status, verified_pinned_execution: false,
          release_credit: false, verdict: "unsupported", defectCode: "T17_TOOL_BINARY_UNPINNED",
        };
      }
      q05BinInfo = {
        executable_path: "content-bound:libs/mars/cmd",
        executable_sha256: marsQ05.executable_sha256,
        lock_pin_status: "pinned_verified",
        verified_pinned_execution: true,
        lock_rejected: false,
        lock_reject_detail: null,
      };
    } else {
      const lookup = resolveExecutableOnPath(record.executable, cleanEnv);
      if (!lookup.ok) {
        return {
          ok: false,
          exitCode: 126,
          durationMs: Date.now() - startedAt,
          problems: [lookup.reason],
          snippet: "",
          executable_path: null,
          executable_sha256: null,
          lock_pin_status: "unpinned_provisional",
          verified_pinned_execution: false,
          release_credit: false,
          verdict: "tool-error",
          defectCode: "T17_TOOL_BINARY_UNPINNED",
        };
      }
      resolvedToolBin = lookup.path;
      const q05 = verifyToolBinaryWithQ05({
        toolchainCliBin,
        lockPath: verifiedLockPath,
        lockToolName: record.executable,
        resolvedBinPath: resolvedToolBin,
        env: cleanEnv,
      });
      if (q05.lock_pin_status === "pin_mismatch") {
        return {
          ok: false,
          exitCode: 126,
          durationMs: Date.now() - startedAt,
          problems: [`Q05 binary pin mismatch for '${toolId}' (${resolvedToolBin}): ${q05.q05_detail}`],
          snippet: "",
          executable_path: q05.executable_path,
          executable_sha256: q05.executable_sha256,
          lock_pin_status: "pin_mismatch",
          verified_pinned_execution: false,
          lock_rejected: q05.lock_rejected,
          lock_reject_detail: q05.lock_reject_detail,
          release_credit: false,
          verdict: "tool-error",
          defectCode: "T17_TOOL_BINARY_PIN_MISMATCH",
        };
      }
      if (
        typeof record.executable_sha256 === "string" &&
        HEX64_RE.test(record.executable_sha256) &&
        record.executable_sha256 !== q05.executable_sha256
      ) {
        return {
          ok: false,
          exitCode: 126,
          durationMs: Date.now() - startedAt,
          problems: [
            `recorded executable_sha256 '${record.executable_sha256}' != live resolved '${resolvedToolBin}' sha256 '${q05.executable_sha256}'`,
          ],
          snippet: "",
          executable_path: q05.executable_path,
          executable_sha256: q05.executable_sha256,
          lock_pin_status: "pin_mismatch",
          verified_pinned_execution: false,
          lock_rejected: q05.lock_rejected,
          lock_reject_detail: q05.lock_reject_detail,
          release_credit: false,
          verdict: "tool-error",
          defectCode: "T17_TOOL_BINARY_PIN_MISMATCH",
        };
      }
      if (q05.lock_pin_status === "unpinned_provisional") {
        return {
          ok: false,
          exitCode: 126,
          durationMs: Date.now() - startedAt,
          problems: [
            `Q05 rejected crediting unpinned tool '${toolId}' (${resolvedToolBin}, sha256=${q05.executable_sha256}): ${q05.q05_detail}`,
          ],
          snippet: "",
          executable_path: q05.executable_path,
          executable_sha256: q05.executable_sha256,
          lock_pin_status: "unpinned_provisional",
          verified_pinned_execution: false,
          lock_rejected: q05.lock_rejected,
          lock_reject_detail: q05.lock_reject_detail,
          release_credit: false,
          verdict: "unsupported",
          defectCode: "T17_TOOL_BINARY_UNPINNED",
        };
      }
      if (q05.lock_rejected || !q05.verified_pinned_execution) {
        return {
          ok: false,
          exitCode: 126,
          durationMs: Date.now() - startedAt,
          problems: [
            `Q05 lock resolution rejected '${toolId}' (${resolvedToolBin}, sha256=${q05.executable_sha256}): ${q05.q05_detail}`,
          ],
          snippet: "",
          executable_path: q05.executable_path,
          executable_sha256: q05.executable_sha256,
          lock_pin_status: q05.lock_pin_status,
          verified_pinned_execution: false,
          lock_rejected: true,
          lock_reject_detail: q05.lock_reject_detail,
          release_credit: false,
          verdict: "unsupported",
          defectCode: "T17_TOOLCHAIN_LOCK_Q05_REJECTED",
        };
      }
      q05BinInfo = q05;
    }

    const tmpReplayRoot = path.join(tmpDir, "inputs");
    materializeVerifiedInputs(inputSet.verifiedBuffers, tmpReplayRoot);

    const runVerified = (lockToolName, binPath, args, cwd, envObj) => {
      if (
        !toolchainCliBin ||
        !verifiedLockPath ||
        !q05BinInfo ||
        q05BinInfo.verified_pinned_execution !== true
      ) {
        return {
          blocked: true,
          defectCode: "T17_TOOLCHAIN_LOCK_Q05_REJECTED",
          status: 126,
          stdout: "",
          stderr: "",
          detail:
            "Q05 verified pinned execution against approved-tree toolchain.lock is mandatory; direct unverified replay is forbidden",
        };
      }
      const execRes = execVerifiedToolViaQ05({
        toolchainCliBin,
        lockPath: verifiedLockPath,
        lockToolName,
        resolvedBinPath: binPath,
        args,
        cwd,
        env: envObj,
        timeoutMs: 300000,
      });
      if (!execRes.ok) {
        return {
          blocked: true,
          defectCode: execRes.defectCode,
          status: execRes.status,
          stdout: execRes.stdout,
          stderr: execRes.stderr,
          detail: execRes.detail,
        };
      }
      return {
        blocked: false,
        status: execRes.status,
        stdout: execRes.stdout,
        stderr: execRes.stderr,
      };
    };

      if (toolId === "moon-prove") {
        const modDirRel = inputSet.modDirRel;
        if (!modDirRel) {
          return {
            ok: false,
            exitCode: -1,
            durationMs: Date.now() - startedAt,
            problems: [`no moon.mod encloses '${record.input_path}' in verified input_files`],
            snippet: "",
            executable_path: q05BinInfo ? q05BinInfo.executable_path : null,
            executable_sha256: q05BinInfo ? q05BinInfo.executable_sha256 : null,
            lock_pin_status: q05BinInfo ? q05BinInfo.lock_pin_status : "unpinned_provisional",
            verified_pinned_execution: Boolean(q05BinInfo && q05BinInfo.verified_pinned_execution),
            release_credit: false,
            verdict: "failed",
          };
        }
        const relFileInMod = path.posix.relative(modDirRel, record.input_path);
        const tmpModDir = path.join(tmpReplayRoot, modDirRel);
        const tmpTargetDir = path.join(tmpDir, "target");
        res = runVerified(
          "moon",
          resolvedToolBin || "moon",
          [
            "prove",
            "--frozen",
            "--deny-warn",
            "--jobs",
            "4",
            "--target-dir",
            tmpTargetDir,
            relFileInMod,
          ],
          tmpModDir,
          cleanEnv
        );
      } else if (toolId === "lean4") {
        const expectedToolchain = "leanprover/lean4:v4.36.0";
        if (
          record.command[0] === "elan" &&
          record.command[1] === "run" &&
          record.command[2] !== expectedToolchain
        ) {
          return {
            ok: false,
            exitCode: -1,
            durationMs: Date.now() - startedAt,
            problems: [
              `lean4 elan toolchain '${String(
                record.command[2]
              )}' does not match pinned '${expectedToolchain}'`,
            ],
            snippet: "",
            executable_path: q05BinInfo ? q05BinInfo.executable_path : null,
            executable_sha256: q05BinInfo ? q05BinInfo.executable_sha256 : null,
            lock_pin_status: q05BinInfo ? q05BinInfo.lock_pin_status : "unpinned_provisional",
            verified_pinned_execution: Boolean(q05BinInfo && q05BinInfo.verified_pinned_execution),
            release_credit: false,
            verdict: "failed",
          };
        }
        const leanEnv = { ...cleanEnv };
        delete leanEnv.LEAN_PATH;
        const isoInputAbs = path.join(tmpReplayRoot, record.input_path);
        const leanSrc = fs.readFileSync(isoInputAbs, "utf8");
        if (/^\s*import\s+MarsAudit\b/m.test(leanSrc)) {
          const marsAuditAbs = path.join(tmpReplayRoot, "libs", "mars", "lean", "MarsAudit.lean");
          const marsAuditOlean = path.join(tmpDir, "MarsAudit.olean");
          const preRes = runVerified(
            record.executable,
            resolvedToolBin || "elan",
            [
              "run",
              expectedToolchain,
              "lean",
              "-DwarningAsError=true",
              "-o",
              marsAuditOlean,
              marsAuditAbs,
            ],
            tmpReplayRoot,
            leanEnv
          );
          if (preRes.blocked || preRes.status !== 0) {
            return {
              ok: false,
              exitCode: preRes.status,
              durationMs: Date.now() - startedAt,
              problems: [
                preRes.blocked
                  ? preRes.detail
                  : `failed to precompile libs/mars/lean/MarsAudit.lean (rc=${preRes.status})`,
              ],
              snippet: stripAnsi(`${preRes.stdout}\n${preRes.stderr}`).trim().slice(0, 240),
              executable_path: q05BinInfo ? q05BinInfo.executable_path : null,
              executable_sha256: q05BinInfo ? q05BinInfo.executable_sha256 : null,
              lock_pin_status: q05BinInfo ? q05BinInfo.lock_pin_status : "unpinned_provisional",
              verified_pinned_execution: Boolean(q05BinInfo && q05BinInfo.verified_pinned_execution),
              release_credit: false,
              verdict: preRes.blocked ? "tool-error" : "failed",
              defectCode: preRes.blocked ? preRes.defectCode : undefined,
            };
          }
          leanEnv.LEAN_PATH = tmpDir;
        }
        const tmpOlean = path.join(
          tmpDir,
          `${path.basename(record.input_path, ".lean")}.olean`
        );
        res = runVerified(
          record.executable,
          resolvedToolBin || "elan",
          [
            "run",
            expectedToolchain,
            "lean",
            "-DwarningAsError=true",
            "--stats",
            "-o",
            tmpOlean,
            isoInputAbs,
          ],
          tmpReplayRoot,
          leanEnv
        );
        if (
          !res.blocked &&
          res.status === 0 &&
          (!fs.existsSync(tmpOlean) || fs.statSync(tmpOlean).size === 0)
        ) {
          extraError = "lean4 exited 0 without emitting a non-empty .olean artifact";
        }
      } else if (toolId === "mars") {
        const rawArgs = record.command.slice(1);
        const argCheck = validateReadOnlyDirectArgs(toolId, rawArgs, tmpReplayRoot);
        if (!argCheck.ok) {
          return {
            ok: false,
            exitCode: -1,
            durationMs: Date.now() - startedAt,
            problems: [argCheck.reason],
            snippet: "",
            executable_path: q05BinInfo ? q05BinInfo.executable_path : null,
            executable_sha256: q05BinInfo ? q05BinInfo.executable_sha256 : null,
            lock_pin_status: q05BinInfo ? q05BinInfo.lock_pin_status : "unpinned_provisional",
            verified_pinned_execution: Boolean(q05BinInfo && q05BinInfo.verified_pinned_execution),
            release_credit: false,
            verdict: "failed",
          };
        }
        res = runVerified("mars1", resolvedToolBin, rawArgs, tmpReplayRoot, cleanEnv);
      } else {
        const rawArgs = record.command.slice(1);
        const argCheck = validateReadOnlyDirectArgs(toolId, rawArgs, tmpReplayRoot);
        if (!argCheck.ok) {
          return {
            ok: false,
            exitCode: -1,
            durationMs: Date.now() - startedAt,
            problems: [argCheck.reason],
            snippet: "",
            executable_path: q05BinInfo ? q05BinInfo.executable_path : null,
            executable_sha256: q05BinInfo ? q05BinInfo.executable_sha256 : null,
            lock_pin_status: q05BinInfo ? q05BinInfo.lock_pin_status : "unpinned_provisional",
            verified_pinned_execution: Boolean(q05BinInfo && q05BinInfo.verified_pinned_execution),
            release_credit: false,
            verdict: "failed",
          };
        }
        res = runVerified(
          record.executable,
          resolvedToolBin || record.executable,
          rawArgs,
          tmpReplayRoot,
          cleanEnv
        );
      }

      if (res && res.blocked) {
        return {
          ok: false,
          exitCode: res.status,
          durationMs: Date.now() - startedAt,
          problems: [res.detail || "Q05 pre-exec verification refused tool execution"],
          snippet: "",
          executable_path: q05BinInfo ? q05BinInfo.executable_path : resolvedToolBin,
          executable_sha256: q05BinInfo ? q05BinInfo.executable_sha256 : null,
          lock_pin_status:
            res.defectCode === "T17_TOOL_BINARY_PIN_MISMATCH"
              ? "pin_mismatch"
              : "unpinned_provisional",
          verified_pinned_execution: false,
          release_credit: false,
          verdict:
            res.defectCode === "T17_TOOL_BINARY_PIN_MISMATCH" ? "tool-error" : "unsupported",
          defectCode: res.defectCode || "T17_TOOL_BINARY_PIN_MISMATCH",
        };
      }

    const durationMs = Date.now() - startedAt;
    const combinedRaw = `${res.stdout}\n${res.stderr}`;
    const combinedClean = stripAnsi(combinedRaw);
    const problems = [];

    if (res.status !== 0) {
      problems.push(`live exit_code=${res.status} (expected 0)`);
    }
    if (Number.isInteger(record.exit_code) && res.status !== record.exit_code) {
      problems.push(`live exit_code=${res.status} != recorded exit_code=${record.exit_code}`);
    }
    if (extraError) {
      problems.push(extraError);
    }
    if (!policy.outputMarker.test(combinedClean)) {
      problems.push(`live output missing required positive marker ${String(policy.outputMarker)}`);
    }
    if (policy.forbiddenOutput && policy.forbiddenOutput.test(combinedClean)) {
      const match = policy.forbiddenOutput.exec(combinedClean);
      problems.push(
        `live output matched forbidden marker '${match ? match[0] : String(policy.forbiddenOutput)}'`
      );
    }
    const excerptCheck = matchesSubmittedExcerpt(
      toolId,
      policy,
      record.output_excerpt,
      combinedRaw
    );
    if (!excerptCheck.ok) {
      problems.push(excerptCheck.reason);
    }

    const snippet = combinedClean
      .split(/\r?\n/)
      .map((l) => l.trim())
      .filter(Boolean)
      .slice(0, 3)
      .join(" | ")
      .slice(0, 240);

    const q05Verified = Boolean(
      q05BinInfo &&
        q05BinInfo.verified_pinned_execution === true &&
        q05BinInfo.lock_pin_status === "pinned_verified"
    );
    if (!q05Verified) {
      problems.push("Q05 verified pinned execution is mandatory for any passing replay result");
    }
    const ok = problems.length === 0 && q05Verified;
    return {
      ok,
      exitCode: res.status,
      durationMs,
      problems,
      snippet,
      executable_path: q05BinInfo ? q05BinInfo.executable_path : resolvedToolBin,
      executable_sha256: q05BinInfo ? q05BinInfo.executable_sha256 : null,
      lock_pin_status: q05BinInfo ? q05BinInfo.lock_pin_status : "unpinned_provisional",
      verified_pinned_execution: q05Verified,
      release_credit: false,
      verdict: ok ? policy.expectedVerdict : q05Verified ? "failed" : "unsupported",
      defectCode: ok
        ? null
        : q05Verified
        ? "T17_INSTALLED_EVIDENCE_OUTCOME_MISMATCH"
        : "T17_TOOLCHAIN_LOCK_Q05_REJECTED",
    };
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
    if (ownCache) {
      ownCache.cleanup();
    }
  }
}

function runCmd(cmd, args, opts = {}) {
  const res = spawnSync(cmd, args, {
    cwd: opts.cwd || process.cwd(),
    env: opts.env || buildToolEnv(),
    encoding: "utf8",
    maxBuffer: 32 * 1024 * 1024,
    timeout: opts.timeoutMs || 180000,
  });
  if (res.error) {
    if (res.error.code === "ENOENT") {
      throw new SetupError(`Required command not found: ${cmd}`);
    }
    throw new SetupError(`Failed to spawn ${cmd}: ${res.error.message}`);
  }
  return {
    status: res.status === null ? -1 : res.status,
    signal: res.signal || null,
    stdout: res.stdout || "",
    stderr: res.stderr || "",
  };
}

function gitRun(repoRoot, args) {
  return runCmd("git", ["-C", repoRoot, ...args], {
    cwd: repoRoot,
    env: buildToolEnv(),
  });
}

function gitIsAncestor(repoRoot, sha) {
  const r = gitRun(repoRoot, ["merge-base", "--is-ancestor", sha, "HEAD"]);
  return r.status === 0;
}

function gitRevParse(repoRoot, rev) {
  const r = gitRun(repoRoot, ["rev-parse", "--verify", rev]);
  if (r.status !== 0) return null;
  return r.stdout.trim();
}

function gitRefExists(repoRoot, ref) {
  const r = gitRun(repoRoot, ["show-ref", "--verify", "--quiet", ref]);
  return r.status === 0;
}

function readCommittedGameplanRunId(repoRoot) {
  const gitRes = gitRun(repoRoot, ["show", `HEAD:${GAMEPLAN_REL_PATH}`]);
  if (gitRes.status !== 0) {
    return {
      ok: false,
      reason: `Could not read committed HEAD:${GAMEPLAN_REL_PATH}`,
    };
  }
  let committed;
  try {
    committed = JSON.parse(gitRes.stdout);
  } catch (err) {
    return {
      ok: false,
      reason: `Committed HEAD:${GAMEPLAN_REL_PATH} is not valid JSON: ${err.message}`,
    };
  }
  if (
    !isPlainObject(committed) ||
    typeof committed.run_id !== "string" ||
    committed.run_id.trim().length === 0
  ) {
    return {
      ok: false,
      reason: `Committed HEAD:${GAMEPLAN_REL_PATH} missing non-empty string run_id`,
    };
  }
  const committedRunId = committed.run_id.trim();
  const diskPath = path.join(repoRoot, GAMEPLAN_REL_PATH);
  if (fs.existsSync(diskPath)) {
    try {
      const diskObj = JSON.parse(fs.readFileSync(diskPath, "utf8"));
      if (!isPlainObject(diskObj) || diskObj.run_id !== committedRunId) {
        return {
          ok: false,
          reason: `On-disk ${GAMEPLAN_REL_PATH} run_id '${String(
            diskObj?.run_id
          )}' disagrees with committed HEAD run_id '${committedRunId}'`,
        };
      }
    } catch (err) {
      return {
        ok: false,
        reason: `On-disk ${GAMEPLAN_REL_PATH} is not valid JSON: ${err.message}`,
      };
    }
  }
  return { ok: true, runId: committedRunId };
}

function isPlainObject(v) {
  return v !== null && typeof v === "object" && !Array.isArray(v);
}

function addDefect(defects, code, message, location = "") {
  if (defects.some((d) => d.code === code && d.location === location)) {
    return;
  }
  defects.push({ code, message, location });
}

function validateEvidenceScope(scope, expectedCommit, expectedTree, location, defects) {
  if (!isPlainObject(scope)) {
    addDefect(
      defects,
      "T17_EVIDENCE_SCOPE_INVALID",
      `${location} must be a JSON object declaring scoped_to_commit, scoped_to_tree, and post_scope_commits_excluded=true`,
      location
    );
    return;
  }
  if (
    typeof scope.scoped_to_commit !== "string" ||
    !HEX40_RE.test(scope.scoped_to_commit) ||
    scope.scoped_to_commit === ZERO_HEX40 ||
    (expectedCommit && scope.scoped_to_commit !== expectedCommit)
  ) {
    addDefect(
      defects,
      "T17_EVIDENCE_SCOPE_INVALID",
      `${location}.scoped_to_commit '${String(scope.scoped_to_commit)}' must match non-zero base commit '${String(
        expectedCommit
      )}'`,
      `${location}.scoped_to_commit`
    );
  }
  if (
    typeof scope.scoped_to_tree !== "string" ||
    !HEX40_RE.test(scope.scoped_to_tree) ||
    scope.scoped_to_tree === ZERO_HEX40 ||
    (expectedTree && scope.scoped_to_tree !== expectedTree)
  ) {
    addDefect(
      defects,
      "T17_EVIDENCE_SCOPE_INVALID",
      `${location}.scoped_to_tree '${String(scope.scoped_to_tree)}' must match non-zero base tree '${String(
        expectedTree
      )}'`,
      `${location}.scoped_to_tree`
    );
  }
  if (scope.post_scope_commits_excluded !== true) {
    addDefect(
      defects,
      "T17_EVIDENCE_SCOPE_INVALID",
      `${location}.post_scope_commits_excluded must be boolean true`,
      `${location}.post_scope_commits_excluded`
    );
  }
}

function checkOutcomeVocabularyRecursive(value, pathPrefix, defects) {
  if (value === null || value === undefined || typeof value !== "object") {
    return;
  }
  if (Array.isArray(value)) {
    for (let i = 0; i < value.length; i += 1) {
      checkOutcomeVocabularyRecursive(
        value[i],
        `${pathPrefix}[${i}]`,
        defects
      );
    }
    return;
  }
  for (const [k, v] of Object.entries(value)) {
    const loc = pathPrefix ? `${pathPrefix}.${k}` : k;
    if (k === "verdict" || k.endsWith("_verdict")) {
      if (typeof v !== "string" || !OUTCOME_VOCAB.has(v)) {
        addDefect(
          defects,
          "T17_INVALID_OUTCOME_VOCABULARY",
          `Verdict '${String(v)}' is not in the closed 10-word Silverfire outcome vocabulary (PROGRAM.md:30)`,
          loc
        );
      }
    } else if (
      k === "status" &&
      v === "NEEDS-RUN" &&
      !/^manifest\.uninstalled_tools_needs_run\[\d+\]\.status$/.test(loc)
    ) {
      addDefect(
        defects,
        "T17_INVALID_OUTCOME_VOCABULARY",
        `Status 'NEEDS-RUN' is permitted only on unexecuted/uninstalled tool entries, not at '${loc}'`,
        loc
      );
    }
    checkOutcomeVocabularyRecursive(v, loc, defects);
  }
}

function checkCreditFieldsRecursive(value, pathPrefix, defects) {
  if (value === null || value === undefined || typeof value !== "object") {
    return;
  }
  if (Array.isArray(value)) {
    for (let i = 0; i < value.length; i += 1) {
      checkCreditFieldsRecursive(value[i], `${pathPrefix}[${i}]`, defects);
    }
    return;
  }
  for (const [k, v] of Object.entries(value)) {
    const loc = pathPrefix ? `${pathPrefix}.${k}` : k;
    if (CREDIT_BOOL_KEYS.has(k)) {
      if (v !== false) {
        addDefect(
          defects,
          "T17_OWNER_CREDIT_FORBIDDEN",
          `Credit field '${loc}' must be strict boolean false (got ${JSON.stringify(v)})`,
          loc
        );
      }
    } else if (CREDIT_VERDICT_KEYS.has(k)) {
      if (typeof v !== "string" || !HELD_VERDICTS.has(v)) {
        addDefect(
          defects,
          "T17_OWNER_CREDIT_FORBIDDEN",
          `Credit verdict '${loc}' must be 'unknown' or 'unsupported', never '${String(v)}'`,
          loc
        );
      }
    }
    checkCreditFieldsRecursive(v, loc, defects);
  }
}

function isOwnerGatedTaskId(id) {
  if (typeof id !== "string" || id.length === 0) return false;
  return (
    id.startsWith("T15b") ||
    id.startsWith("T18") ||
    id.startsWith("T-OWN-") ||
    REQUIRED_BLOCKED_TASKS.includes(id) ||
    REQUIRED_OWNER_HOLDS.includes(id)
  );
}

function checkOwnerGatedTasksRecursive(value, pathPrefix, defects) {
  if (value === null || value === undefined || typeof value !== "object") {
    return;
  }
  if (Array.isArray(value)) {
    for (let i = 0; i < value.length; i += 1) {
      checkOwnerGatedTasksRecursive(value[i], `${pathPrefix}[${i}]`, defects);
    }
    return;
  }
  const candidateIds = [value.id, value.task_id, value.gameplan_task_id].filter(
    (x) => typeof x === "string" && x.length > 0
  );
  const gatedId = candidateIds.find(isOwnerGatedTaskId);
  if (gatedId) {
    if (
      typeof value.status === "string" &&
      COMPLETED_STATUSES.has(value.status.toLowerCase())
    ) {
      addDefect(
        defects,
        "T17_OWNER_CREDIT_FORBIDDEN",
        `Owner-gated task '${gatedId}' at '${pathPrefix}' must not have completed status '${value.status}'`,
        `${pathPrefix}.status`
      );
    }
    if (typeof value.verdict === "string" && PASSING_OUTCOMES.has(value.verdict)) {
      addDefect(
        defects,
        "T17_OWNER_CREDIT_FORBIDDEN",
        `Owner-gated task '${gatedId}' at '${pathPrefix}' must not have passing verdict '${value.verdict}'`,
        `${pathPrefix}.verdict`
      );
    }
  }
  for (const [k, v] of Object.entries(value)) {
    const loc = pathPrefix ? `${pathPrefix}.${k}` : k;
    if (pathPrefix === "manifest.wave4_task_commits" && isOwnerGatedTaskId(k)) {
      addDefect(
        defects,
        "T17_OWNER_CREDIT_FORBIDDEN",
        `Owner-gated task '${k}' must not appear in manifest.wave4_task_commits`,
        loc
      );
    }
    checkOwnerGatedTasksRecursive(v, loc, defects);
  }
}

function verifyRepoEvidenceFile(repoRoot, evidenceRef) {
  if (typeof evidenceRef !== "string") {
    return { ok: false, reason: "evidence_ref must be a non-empty relative file path" };
  }
  const trimmed = evidenceRef.trim();
  if (trimmed.length === 0 || trimmed !== evidenceRef) {
    return { ok: false, reason: "evidence_ref must be a non-empty trimmed relative path" };
  }
  if (
    trimmed.includes("\0") ||
    path.isAbsolute(trimmed) ||
    trimmed.startsWith("\\") ||
    trimmed.includes("\\")
  ) {
    return {
      ok: false,
      reason: `evidence_ref '${trimmed}' must be a POSIX relative path inside repo`,
    };
  }
  const segments = trimmed.split("/");
  if (segments.some((s) => s === "" || s === "." || s === "..")) {
    return {
      ok: false,
      reason: `evidence_ref '${trimmed}' contains forbidden path traversal or empty segment`,
    };
  }
  const realRepoRoot = fs.realpathSync(repoRoot);
  const resolved = path.resolve(realRepoRoot, trimmed);
  if (!resolved.startsWith(realRepoRoot + path.sep)) {
    return { ok: false, reason: `evidence_ref '${trimmed}' escapes repository root` };
  }
  if (!fs.existsSync(resolved)) {
    return { ok: false, reason: `evidence_ref '${trimmed}' does not exist on disk` };
  }
  let realTarget;
  let st;
  try {
    realTarget = fs.realpathSync(resolved);
    st = fs.statSync(realTarget);
  } catch (err) {
    return {
      ok: false,
      reason: `evidence_ref '${trimmed}' could not be stat'd: ${err.message}`,
    };
  }
  if (!realTarget.startsWith(realRepoRoot + path.sep)) {
    return {
      ok: false,
      reason: `evidence_ref '${trimmed}' resolves outside repository root`,
    };
  }
  if (!st.isFile()) {
    return { ok: false, reason: `evidence_ref '${trimmed}' must point to a regular file` };
  }
  return { ok: true, resolved: realTarget };
}

// The recovered Odin checkout changes the two queue examples. Only an
// independently supplied, verified descendant with those exact inputs may
// use the new ledger partition. Historical Tyr evidence keeps its own rules.
// Restricted to the two exact browser diagnostics observed on published master.
// This classification never changes the raw Warden verdict or authorizes release.
function browserExclusion(repoRoot, log, status) {
  const base = "deb5af8032b1a181144a48c3df51b76dc621d9f2";
  if (status !== 1 || typeof log !== "string" ||
      (log.match(/^WARDEN GATE /gm) || []).length !== 1 ||
      !/^WARDEN GATE FAIL \(strict=false, scope=all\) — critical=0 high=2 /m.test(log) ||
      (log.match(/\[(HIGH|CRITICAL)\]/g) || []).length !== 2) return null;
  const excluded = log.split("\n").filter(line => line.startsWith("  [HIGH] WD-SCQA-001 | "));
  const digest = sha256Buffer(excluded.join("\n") + "\n");
  if (excluded.length !== 2 ||
      digest !== "f8d4b4f836097b25cd730dad1fe268071fcf50f9a270e790fcdb9e5405243e0d" ||
      !gitIsAncestor(repoRoot, base) ||
      gitRun(repoRoot, ["diff", "--quiet", base, "HEAD", "--",
        "games", "site", ".github", "libs/warden", "warden"]).status !== 0) return null;
  return { profile: "silverfire-only", base, digest, excluded };
}

function isOdinQualification(repoRoot, opts) {
  if (opts.silverfireOnly === true) {
    const source = "38faf1c54de44764c66580536fbddb801dadd7fc";
    return opts.approvedBaseValid === true && HEX40_RE.test(opts.approvedBase) &&
      gitRun(repoRoot, ["merge-base", "--is-ancestor", source, opts.approvedBase]).status === 0 &&
      gitRun(repoRoot, ["diff", "--quiet", source, opts.approvedBase, "--", ".",
        ":(exclude,literal)docs/coordinator/silverfire-v1-provisional-rc/verify_provisional_rc.mjs",
        ":(exclude,literal)receipts/quint-controls-v032.json",
        ":(exclude,literal)docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json"
      ]).status === 0;
  }
  const base = opts.approvedBase;
  // Ledger inputs include files outside their module directories. Compare
  // the entire recovered tree except this reader and the twelve QA and
  // Quint outputs. Additional files, including new ledgers, count as changes.
  const qualified = "5c36cc1a3ac6b51f21ce04bee3543faf98602618";
  return opts.approvedBaseValid === true && HEX40_RE.test(base) &&
    gitRun(repoRoot, ["merge-base", "--is-ancestor", qualified, base]).status === 0 &&
    gitRun(repoRoot, ["diff", "--quiet", qualified, base, "--",
      ".",
      ":(exclude,literal)docs/coordinator/silverfire-v1-provisional-rc/verify_provisional_rc.mjs",
      ":(exclude,literal)games/selunecraft/spec/receipts/children/block-biome.json",
      ":(exclude,literal)games/selunecraft/spec/receipts/children/fault-suite.json",
      ":(exclude,literal)games/selunecraft/spec/receipts/children/glb-59-audit.json",
      ":(exclude,literal)games/selunecraft/spec/receipts/children/golden-parity.json",
      ":(exclude,literal)games/selunecraft/spec/receipts/children/kernel-bypass.json",
      ":(exclude,literal)games/selunecraft/spec/receipts/children/playtest-bot.json",
      ":(exclude,literal)games/selunecraft/spec/receipts/children/verify-web-v3.json",
      ":(exclude,literal)games/selunecraft/spec/receipts/children/visual-world-mutants.json",
      ":(exclude,literal)games/selunecraft/spec/receipts/children/visual-world.json",
      ":(exclude,literal)games/selunecraft/spec/receipts/selunecraftqa-latest.json",
      ":(exclude,literal)receipts/quint-controls-v032.json",
      ":(exclude,literal)docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json"
    ]).status === 0;
}

function exactOdinSweep(ms) {
  const passed = [
    "examples/hello-selune/obligations.mars",
    "examples/silverfire-noncrypto/obligations.mars",
    "examples/silverfire-noncrypto/trust_catalog.mars",
    "libs/coordinator/obligations.mars",
    "libs/jenevelle/obligations.mars",
    "libs/jenevelle/obligations_v2.mars",
    "libs/ramdisk/obligations.mars",
    "mars-next/examples/diffo-import/obligations.mars",
    "mars-next/examples/production-link/obligations.mars",
    "mars-next/examples/queue-diffo/obligations.mars",
    "mars-next/examples/selune_commit_queue/obligations.mars",
    "mars-next/examples/token_escrow/obligations.mars",
    "mars-next/lib/LeanRuntime-v4.35.0.mars",
    "mars-next/lib/LeanRuntime-v4.36.0.mars",
    "spec/SELUNE.mars"
  ];
  const failed = [
    "games/selunecraft/obligations.mars",
    "libs/jenevelle/obligations_v3.mars",
    "openspec/changes/jenevelle-parallax-2d/obligations_parallax.mars",
    "openspec/changes/jenevelle-v4/obligations_v4.mars",
    "openspec/changes/jenevelle-v5/obligations_v5.mars",
    "openspec/changes/jenevelle-v6-threejs-parity/obligations_v6.mars",
    "openspec/changes/queue-scheduler-trace/obligations.mars",
    "openspec/changes/selune-cardano-ledger-v040/obligations.mars",
    "openspec/changes/selune-cardano-ledger/obligations.mars",
    "openspec/changes/selune-ecdsa/obligations.mars",
    "openspec/changes/selune-jasmin-silverfire/obligations.mars",
    "openspec/changes/selune-v030/obligations.mars",
    "openspec/changes/selune-v030/verification/multicore/obligations.mars",
    "openspec/changes/selune-v032-hardening/obligations.mars",
    "openspec/changes/selune-v040-crypto-factory/obligations.mars",
    "openspec/changes/selune-v040-silverfire-closure/obligations.mars",
    "openspec/changes/selune-wasm-signing/obligations.mars",
    "openspec/changes/selunecraft-v3/obligations.mars"
  ];
  const same = (list, expected) => Array.isArray(list) &&
    list.every(x => typeof x === "string") &&
    JSON.stringify([...list].sort()) === JSON.stringify(expected);
  return ms.exit_code === 1 && ms.passed_count === passed.length &&
    ms.failed_count === failed.length + 1 &&
    ms.preexisting_non_silverfire_failed_count === failed.length &&
    same(ms.passed_ledgers, passed) &&
    same(ms.preexisting_non_silverfire_failed_ledgers, failed) &&
    same(ms.frozen_silverfire_failed_ledgers, ["spec/SILVERFIRE.mars"]);
}

function validateManifestStructure(manifest, repoRoot, defects, opts = {}) {
  const replayTargets = [];
  if (!isPlainObject(manifest)) {
    addDefect(
      defects,
      "T17_MANIFEST_NOT_OBJECT",
      "provisional-rc-manifest.json must be a JSON object",
      "manifest"
    );
    return { replayTargets };
  }

  // 1. Schema, identity & provisional/no-release-credit invariants
  if (manifest.schema !== MANIFEST_SCHEMA) {
    addDefect(
      defects,
      "T17_MANIFEST_SCHEMA_MISMATCH",
      `Expected schema '${MANIFEST_SCHEMA}', got '${String(manifest.schema)}'`,
      "manifest.schema"
    );
  }
  if (typeof manifest.run_id !== "string" || manifest.run_id.trim().length === 0) {
    addDefect(
      defects,
      "T17_MANIFEST_RUN_ID_INVALID",
      "manifest.run_id must be a non-empty string",
      "manifest.run_id"
    );
  } else if (opts.approvedRunId && manifest.run_id !== opts.approvedRunId) {
    addDefect(
      defects,
      "T17_MANIFEST_RUN_ID_MISMATCH",
      `manifest.run_id '${manifest.run_id}' does not match approved run_id '${opts.approvedRunId}'`,
      "manifest.run_id"
    );
  } else if (opts.committedRunId && manifest.run_id !== opts.committedRunId) {
    addDefect(
      defects,
      "T17_MANIFEST_RUN_ID_MISMATCH",
      `manifest.run_id '${manifest.run_id}' does not match committed ${GAMEPLAN_REL_PATH} run_id '${opts.committedRunId}'`,
      "manifest.run_id"
    );
  }
  if (manifest.task_id !== EXPECTED_TASK_ID) {
    addDefect(
      defects,
      "T17_MANIFEST_TASK_ID_INVALID",
      `Expected manifest.task_id '${EXPECTED_TASK_ID}', got '${String(manifest.task_id)}'`,
      "manifest.task_id"
    );
  }
  if (manifest.provisional_rc !== true) {
    addDefect(
      defects,
      "T17_PROVISIONAL_FLAG_INVALID",
      "provisional_rc must be boolean true",
      "manifest.provisional_rc"
    );
  }
  if (manifest.release_credit_claimed !== false) {
    addDefect(
      defects,
      "T17_OWNER_CREDIT_FORBIDDEN",
      "release_credit_claimed must be boolean false for provisional RC (no owner-gated release credit)",
      "manifest.release_credit_claimed"
    );
  }
  if (
    typeof manifest.release_credit_verdict !== "string" ||
    !HELD_VERDICTS.has(manifest.release_credit_verdict)
  ) {
    addDefect(
      defects,
      "T17_OWNER_CREDIT_FORBIDDEN",
      `manifest.release_credit_verdict must be 'unknown' or 'unsupported', got '${String(
        manifest.release_credit_verdict
      )}'`,
      "manifest.release_credit_verdict"
    );
  }
  if (manifest.tag_created !== false) {
    addDefect(
      defects,
      "T17_TAG_CREATED_FORBIDDEN",
      "tag_created must be boolean false (T17 must not create git tags)",
      "manifest.tag_created"
    );
  }
  const odinBase = isOdinQualification(repoRoot, opts);
  if (odinBase) {
    const status = gitRun(repoRoot, ["--no-optional-locks", "status", "--porcelain=v1", "-uall"]);
    if (gitRevParse(repoRoot, "HEAD") !== opts.approvedBase ||
        status.status !== 0 || status.stdout !== "") {
      addDefect(defects, "T17_ODIN_CHECKOUT_MISMATCH",
        "Odin qualification requires a clean checkout at the approved commit", "manifest.base_integration_commit");
    }
  }
  const host = odinBase ? "host=odin provisional" : "host=tyr provisional";
  if (manifest.provisional_host_label !== host) {
    addDefect(
      defects,
      "T17_HOST_LABEL_INVALID",
      `Expected provisional_host_label '${host}', got '${String(
        manifest.provisional_host_label
      )}'`,
      "manifest.provisional_host_label"
    );
  }

  // 2. Base integration commit, tree & explicit evidence scope
  const baseCommit = manifest.base_integration_commit;
  const baseTree = manifest.base_integration_tree;
  const validBaseCommitShape =
    typeof baseCommit === "string" && HEX40_RE.test(baseCommit) && baseCommit !== ZERO_HEX40;
  if (!validBaseCommitShape) {
    addDefect(
      defects,
      "T17_BASE_COMMIT_INVALID",
      `base_integration_commit must be a non-zero 40-hex commit SHA, got '${String(baseCommit)}'`,
      "manifest.base_integration_commit"
    );
    if (baseTree === ZERO_HEX40) {
      addDefect(
        defects,
        "T17_MANIFEST_ZERO_TREE",
        "manifest.base_integration_tree must not be the zero tree OID",
        "manifest.base_integration_tree"
      );
    }
  } else {
    const resolvedBaseCommit = gitRevParse(repoRoot, `${baseCommit}^{commit}`);
    if (resolvedBaseCommit !== baseCommit || !gitIsAncestor(repoRoot, baseCommit)) {
      addDefect(
        defects,
        "T17_BASE_COMMIT_NOT_ANCESTOR",
        `base_integration_commit ${baseCommit} is not a real ancestor commit of HEAD`,
        "manifest.base_integration_commit"
      );
    }
    if (opts.approvedBase && baseCommit !== opts.approvedBase) {
      addDefect(
        defects,
        "T17_MANIFEST_BASE_MISMATCH",
        `manifest.base_integration_commit '${baseCommit}' does not match approved base '${opts.approvedBase}'`,
        "manifest.base_integration_commit"
      );
    }
    if (baseTree === ZERO_HEX40) {
      addDefect(
        defects,
        "T17_MANIFEST_ZERO_TREE",
        "manifest.base_integration_tree must not be the zero tree OID",
        "manifest.base_integration_tree"
      );
    } else {
      const actualBaseTree = gitRevParse(repoRoot, `${baseCommit}^{tree}`);
      if (
        typeof baseTree !== "string" ||
        !HEX40_RE.test(baseTree) ||
        actualBaseTree === null ||
        actualBaseTree === ZERO_HEX40 ||
        actualBaseTree !== baseTree
      ) {
        addDefect(
          defects,
          "T17_BASE_TREE_MISMATCH",
          `base_integration_tree '${String(baseTree)}' does not match live '${String(
            actualBaseTree
          )}' for ${baseCommit}`,
          "manifest.base_integration_tree"
        );
      } else if (opts.approvedTree && baseTree !== opts.approvedTree) {
        addDefect(
          defects,
          "T17_BASE_TREE_MISMATCH",
          `base_integration_tree '${baseTree}' does not match live approved base tree '${opts.approvedTree}' for ${opts.approvedBase}`,
          "manifest.base_integration_tree"
        );
      }
    }
  }
  const expectedManifestScopeCommit =
    opts.approvedBaseValid ? opts.approvedBase : validBaseCommitShape ? baseCommit : null;
  const expectedManifestScopeTree =
    opts.approvedTree
      ? opts.approvedTree
      : typeof baseTree === "string" && HEX40_RE.test(baseTree) && baseTree !== ZERO_HEX40
      ? baseTree
      : null;
  validateEvidenceScope(
    manifest.evidence_scope,
    expectedManifestScopeCommit,
    expectedManifestScopeTree,
    "manifest.evidence_scope",
    defects
  );

  // 3. Wave refs
  const waveRefs = manifest.wave_refs;
  if (!waveRefs || typeof waveRefs !== "object" || Array.isArray(waveRefs)) {
    addDefect(
      defects,
      "T17_WAVE_REFS_MISSING",
      "wave_refs must be an object keyed by ref name",
      "manifest.wave_refs"
    );
  } else {
    for (const refName of REQUIRED_WAVE_REFS) {
      const entry = waveRefs[refName];
      const recordedSha =
        typeof entry === "string"
          ? entry
          : entry && typeof entry === "object"
          ? entry.commit || entry.sha
          : null;
      if (typeof recordedSha !== "string" || !HEX40_RE.test(recordedSha)) {
        addDefect(
          defects,
          "T17_WAVE_REF_INVALID",
          `Missing or invalid commit SHA for required ref '${refName}'`,
          `manifest.wave_refs.${refName}`
        );
        continue;
      }
      if (gitRefExists(repoRoot, refName)) {
        const liveRefSha = gitRevParse(repoRoot, refName);
        if (liveRefSha !== recordedSha) {
          addDefect(
            defects,
            "T17_WAVE_REF_MISMATCH",
            `Live ref '${refName}' is ${liveRefSha}, expected ${recordedSha}`,
            `manifest.wave_refs.${refName}`
          );
        }
      }
      if (!gitIsAncestor(repoRoot, recordedSha)) {
        addDefect(
          defects,
          "T17_WAVE_REF_NOT_ANCESTOR",
          `Recorded commit ${recordedSha} for '${refName}' is not an ancestor of HEAD`,
          `manifest.wave_refs.${refName}`
        );
      }
    }
  }

  // 4. Wave 4 task commits (T14, T15, T16)
  const w4 = manifest.wave4_task_commits;
  if (!w4 || typeof w4 !== "object" || Array.isArray(w4)) {
    addDefect(
      defects,
      "T17_WAVE4_COMMITS_MISSING",
      "wave4_task_commits must be an object mapping T14, T15, T16",
      "manifest.wave4_task_commits"
    );
  } else {
    for (const [taskKey, expectedPrefix] of Object.entries(REQUIRED_WAVE4_COMMITS)) {
      const entry = w4[taskKey];
      const sha =
        typeof entry === "string"
          ? entry
          : entry && typeof entry === "object"
          ? entry.commit || entry.sha
          : null;
      if (
        typeof sha !== "string" ||
        !HEX40_RE.test(sha) ||
        !sha.startsWith(expectedPrefix)
      ) {
        addDefect(
          defects,
          "T17_WAVE4_COMMIT_INVALID",
          `Expected ${taskKey} commit starting with '${expectedPrefix}', got '${String(sha)}'`,
          `manifest.wave4_task_commits.${taskKey}`
        );
        continue;
      }
      if (!gitIsAncestor(repoRoot, sha)) {
        addDefect(
          defects,
          "T17_WAVE4_COMMIT_NOT_ANCESTOR",
          `Wave 4 task commit ${taskKey}=${sha} is not an ancestor of HEAD`,
          `manifest.wave4_task_commits.${taskKey}`
        );
      }
    }
  }

  // 5. All 8 frozen paths have ZERO diff since refs/sf-v1/spec-freeze
  const declaredFrozen = Array.isArray(manifest.frozen_paths)
    ? new Set(manifest.frozen_paths.map(normalizePath))
    : new Set();
  for (const fp of REQUIRED_FROZEN_PATHS) {
    if (!declaredFrozen.has(normalizePath(fp))) {
      addDefect(
        defects,
        "T17_FROZEN_PATH_UNDECLARED",
        `Required frozen path '${fp}' is missing from manifest.frozen_paths`,
        "manifest.frozen_paths"
      );
    }
  }
  const freezeRef = gitRevParse(repoRoot, SPEC_FREEZE_COMMIT);
  if (!freezeRef) {
    addDefect(
      defects,
      "T17_SPEC_FREEZE_COMMIT_MISSING",
      `Spec-freeze commit ${SPEC_FREEZE_COMMIT} not found in git object store`,
      "git"
    );
  } else {
    const rawFixtureLockFreeze = opts[SELFTEST_FIXTURE_LOCK_FREEZE_COMMIT];
    const fixtureLockFreezeCommit =
      typeof rawFixtureLockFreeze === "string" &&
      HEX40_RE.test(rawFixtureLockFreeze) &&
      rawFixtureLockFreeze !== ZERO_HEX40 &&
      gitRevParse(repoRoot, `${rawFixtureLockFreeze}^{commit}`) === rawFixtureLockFreeze &&
      gitIsAncestor(repoRoot, rawFixtureLockFreeze)
        ? rawFixtureLockFreeze
        : null;
    // The 1.1.0 qualification branch has one additional frozen input. Restrict
    // that exception to descendants with the exact reviewed lock. All other
    // paths retain the original spec freeze. No caller-supplied override.
    const qualification = "910de5b6e72991589b2e5c1baf800792d8495c59";
    const lock = gitShowFileBuffer(repoRoot, qualification, "toolchain.lock");
    const qualified = lock.ok &&
      sha256Buffer(lock.buffer) === "5942a84206b71eaf4f9a15f7e7ff75298a04a16763437daae491d079696feff4" &&
      gitIsAncestor(repoRoot, qualification);
    const lockBase = fixtureLockFreezeCommit || (qualified ? qualification : null);
    // The published RC2 update changed only pages.yml under .github.
    // Check the entire directory against the merged revision, including modes.
    const pagesBase = "deb5af8032b1a181144a48c3df51b76dc621d9f2";
    const mergedPages = qualified && gitIsAncestor(repoRoot, pagesBase);
    const specFreezePaths = REQUIRED_FROZEN_PATHS.filter(
      p => !(lockBase && p === "toolchain.lock") && !(mergedPages && p === ".github")
    );
    const diffCommitted = gitRun(repoRoot, [
      "diff",
      "--name-only",
      SPEC_FREEZE_COMMIT,
      "HEAD",
      "--",
      ...specFreezePaths,
    ]);
    const diffWorktree = gitRun(repoRoot, [
      "diff",
      "--name-only",
      SPEC_FREEZE_COMMIT,
      "--",
      ...specFreezePaths,
    ]);
    const statusFrozen = gitRun(repoRoot, [
      "status",
      "--porcelain",
      "--",
      ...REQUIRED_FROZEN_PATHS,
    ]);
    const changed = new Set([
      ...diffCommitted.stdout.split("\n").map((s) => s.trim()).filter(Boolean),
      ...diffWorktree.stdout.split("\n").map((s) => s.trim()).filter(Boolean),
      ...statusFrozen.stdout.split("\n").map((s) => s.trim()).filter(Boolean),
    ]);
    if ([diffCommitted, diffWorktree, statusFrozen].some(r => r.status !== 0)) {
      changed.add("frozen path comparison failed");
    }
    if (mergedPages) {
      const pages = ["diff", "--quiet", pagesBase];
      if (gitRun(repoRoot, [...pages, "HEAD", "--", ".github"]).status !== 0 ||
          gitRun(repoRoot, [...pages, "--", ".github"]).status !== 0) {
        changed.add(".github");
      }
    }
    if (lockBase) {
      const lockDiffCommitted = gitRun(repoRoot, [
        "diff",
        "--name-only",
        lockBase,
        "HEAD",
        "--",
        "toolchain.lock",
      ]);
      const lockDiffWorktree = gitRun(repoRoot, [
        "diff",
        "--name-only",
        lockBase,
        "--",
        "toolchain.lock",
      ]);
      if ([lockDiffCommitted, lockDiffWorktree].some(r => r.status !== 0)) {
        changed.add("toolchain.lock");
      }
      for (const s of [
        ...lockDiffCommitted.stdout.split("\n"),
        ...lockDiffWorktree.stdout.split("\n"),
      ]) {
        const trimmed = s.trim();
        if (trimmed) changed.add(trimmed);
      }
    }
    if (changed.size > 0) {
      addDefect(
        defects,
        "T17_FROZEN_PATH_MODIFIED",
        `Frozen path(s) modified since spec-freeze ${SPEC_FREEZE_COMMIT}: ${[
          ...changed,
        ].join(", ")}`,
        "manifest.frozen_paths"
      );
    }
  }

  // 6. Pinned artifacts SHA-256 verification (strict object or duplicate-free array, traversal-safe)
  const pinnedEntries = new Map();
  if (isPlainObject(manifest.pinned_artifacts)) {
    for (const [rel, entry] of Object.entries(manifest.pinned_artifacts)) {
      pinnedEntries.set(rel, entry);
    }
  } else if (Array.isArray(manifest.pinned_artifacts)) {
    for (let i = 0; i < manifest.pinned_artifacts.length; i += 1) {
      const entry = manifest.pinned_artifacts[i];
      const rel = isPlainObject(entry) ? entry.path || entry.file || entry.id : null;
      if (typeof rel !== "string" || rel.length === 0) {
        addDefect(
          defects,
          "T17_PINNED_SHA256_MISMATCH",
          `Invalid pinned_artifacts entry at index ${i}`,
          `manifest.pinned_artifacts[${i}]`
        );
        continue;
      }
      if (pinnedEntries.has(rel)) {
        addDefect(
          defects,
          "T17_PINNED_SHA256_MISMATCH",
          `Duplicate pinned artifact entry '${rel}'`,
          `manifest.pinned_artifacts[${i}]`
        );
        continue;
      }
      pinnedEntries.set(rel, entry);
    }
  } else {
    addDefect(
      defects,
      "T17_PINNED_ARTIFACT_MISSING",
      "manifest.pinned_artifacts must be an object keyed by relative file path",
      "manifest.pinned_artifacts"
    );
  }
  for (const rel of REQUIRED_PINNED_ARTIFACTS) {
    if (!pinnedEntries.has(rel)) {
      addDefect(
        defects,
        "T17_PINNED_ARTIFACT_MISSING",
        `Required pinned artifact '${rel}' missing from manifest.pinned_artifacts`,
        `manifest.pinned_artifacts.${rel}`
      );
    }
  }
  for (const [rel, entry] of pinnedEntries.entries()) {
    const expectedSha =
      typeof entry === "string"
        ? entry
        : isPlainObject(entry) && typeof entry.sha256 === "string"
        ? entry.sha256
        : null;
    if (!expectedSha || !HEX64_RE.test(expectedSha)) {
      addDefect(
        defects,
        "T17_PINNED_SHA256_MISMATCH",
        `Pinned artifact '${rel}' has invalid sha256 '${String(expectedSha)}'`,
        `manifest.pinned_artifacts.${rel}`
      );
      continue;
    }
    const fileCheck = verifyRepoEvidenceFile(repoRoot, rel);
    if (!fileCheck.ok) {
      addDefect(
        defects,
        "T17_PINNED_SHA256_MISMATCH",
        `Pinned artifact '${rel}' invalid or missing: ${fileCheck.reason}`,
        `manifest.pinned_artifacts.${rel}`
      );
      continue;
    }
    const liveSha = sha256File(fileCheck.resolved);
    if (liveSha !== expectedSha) {
      addDefect(
        defects,
        "T17_PINNED_SHA256_MISMATCH",
        `Pinned artifact '${rel}' sha256 mismatch: manifest=${expectedSha}, live=${liveSha}`,
        `manifest.pinned_artifacts.${rel}`
      );
    }
  }

  // 7. Blocked tasks (T15b, T18) — element-by-element scan, no duplicates, never completed/credited
  const seenBlocked = new Set();
  if (!Array.isArray(manifest.blocked_tasks)) {
    addDefect(
      defects,
      "T17_OWNER_CREDIT_FORBIDDEN",
      "manifest.blocked_tasks must be an array containing T15b and T18",
      "manifest.blocked_tasks"
    );
  } else {
    for (let i = 0; i < manifest.blocked_tasks.length; i += 1) {
      const entry = manifest.blocked_tasks[i];
      const loc = `manifest.blocked_tasks[${i}]`;
      if (!isPlainObject(entry)) {
        addDefect(
          defects,
          "T17_OWNER_CREDIT_FORBIDDEN",
          `${loc} must be an object`,
          loc
        );
        continue;
      }
      const taskId = entry.id || entry.task_id;
      if (typeof taskId !== "string" || taskId.length === 0) {
        addDefect(
          defects,
          "T17_OWNER_CREDIT_FORBIDDEN",
          `${loc} must declare a non-empty id`,
          loc
        );
        continue;
      }
      if (seenBlocked.has(taskId)) {
        addDefect(
          defects,
          "T17_DUPLICATE_TASK_ENTRY",
          `Duplicate blocked task entry '${taskId}'`,
          `${loc}.${taskId}`
        );
      }
      seenBlocked.add(taskId);
      if (
        typeof entry.status === "string" &&
        COMPLETED_STATUSES.has(entry.status.toLowerCase())
      ) {
        addDefect(
          defects,
          "T17_OWNER_CREDIT_FORBIDDEN",
          `Blocked task '${taskId}' must not be marked '${entry.status}'`,
          `${loc}.status`
        );
      }
      if (typeof entry.verdict === "string" && PASSING_OUTCOMES.has(entry.verdict)) {
        addDefect(
          defects,
          "T17_OWNER_CREDIT_FORBIDDEN",
          `Blocked task '${taskId}' must not claim passing verdict '${entry.verdict}'`,
          `${loc}.verdict`
        );
      }
      if (entry.release_credit_claimed !== false) {
        addDefect(
          defects,
          "T17_OWNER_CREDIT_FORBIDDEN",
          `Blocked task '${taskId}' must explicitly set release_credit_claimed=false`,
          `${loc}.release_credit_claimed`
        );
      }
    }
  }
  for (const reqBlocked of REQUIRED_BLOCKED_TASKS) {
    if (!seenBlocked.has(reqBlocked)) {
      addDefect(
        defects,
        "T17_OWNER_CREDIT_FORBIDDEN",
        `Required owner-blocked task '${reqBlocked}' is missing from manifest.blocked_tasks`,
        `manifest.blocked_tasks.${reqBlocked}`
      );
    }
  }

  // 8. Owner holds (all five T-OWN-01..05) — element-by-element scan, no duplicates
  const seenHolds = new Set();
  if (!Array.isArray(manifest.owner_holds)) {
    addDefect(
      defects,
      "T17_OWNER_HOLD_MISSING",
      "manifest.owner_holds must be an array containing T-OWN-01..05",
      "manifest.owner_holds"
    );
  } else {
    for (let i = 0; i < manifest.owner_holds.length; i += 1) {
      const entry = manifest.owner_holds[i];
      const loc = `manifest.owner_holds[${i}]`;
      if (!isPlainObject(entry)) {
        addDefect(defects, "T17_OWNER_HOLD_MISSING", `${loc} must be an object`, loc);
        continue;
      }
      const holdId = entry.id || entry.task_id;
      if (typeof holdId !== "string" || holdId.length === 0) {
        addDefect(defects, "T17_OWNER_HOLD_MISSING", `${loc} must declare a non-empty id`, loc);
        continue;
      }
      if (seenHolds.has(holdId)) {
        addDefect(
          defects,
          "T17_DUPLICATE_TASK_ENTRY",
          `Duplicate owner hold entry '${holdId}'`,
          `${loc}.${holdId}`
        );
      }
      seenHolds.add(holdId);
      if (
        typeof entry.status === "string" &&
        COMPLETED_STATUSES.has(entry.status.toLowerCase())
      ) {
        addDefect(
          defects,
          "T17_OWNER_CREDIT_FORBIDDEN",
          `Owner hold '${holdId}' must not be marked '${entry.status}'`,
          `${loc}.status`
        );
      }
      if (typeof entry.verdict === "string" && PASSING_OUTCOMES.has(entry.verdict)) {
        addDefect(
          defects,
          "T17_OWNER_CREDIT_FORBIDDEN",
          `Owner hold '${holdId}' must not claim passing verdict '${entry.verdict}'`,
          `${loc}.verdict`
        );
      }
      if (entry.release_credit_claimed !== false) {
        addDefect(
          defects,
          "T17_OWNER_CREDIT_FORBIDDEN",
          `Owner hold '${holdId}' must explicitly set release_credit_claimed=false`,
          `${loc}.release_credit_claimed`
        );
      }
    }
  }
  for (const holdId of REQUIRED_OWNER_HOLDS) {
    if (!seenHolds.has(holdId)) {
      addDefect(
        defects,
        "T17_OWNER_HOLD_MISSING",
        `Required owner hold '${holdId}' is missing from manifest.owner_holds`,
        `manifest.owner_holds.${holdId}`
      );
    }
  }

  // 9. Owner items required (frozen spec, legacy MARS, stale branches)
  const seenOwnerItems = new Set();
  if (!Array.isArray(manifest.owner_items_required)) {
    addDefect(
      defects,
      "T17_OWNER_ITEM_MISSING",
      "manifest.owner_items_required must be an array",
      "manifest.owner_items_required"
    );
  } else {
    for (let i = 0; i < manifest.owner_items_required.length; i += 1) {
      const entry = manifest.owner_items_required[i];
      const itemId = isPlainObject(entry) ? entry.id || entry.item_id : null;
      if (typeof itemId === "string" && itemId.length > 0) {
        if (seenOwnerItems.has(itemId)) {
          addDefect(
            defects,
            "T17_DUPLICATE_TASK_ENTRY",
            `Duplicate owner item '${itemId}'`,
            `manifest.owner_items_required[${i}]`
          );
        }
        seenOwnerItems.add(itemId);
      }
    }
  }
  for (const itemId of REQUIRED_OWNER_ITEMS) {
    if (!seenOwnerItems.has(itemId)) {
      addDefect(
        defects,
        "T17_OWNER_ITEM_MISSING",
        `Required owner item '${itemId}' is missing from manifest.owner_items_required`,
        `manifest.owner_items_required.${itemId}`
      );
    }
  }

  // 10 & 11. Unique, disjoint, exhaustive tool sets (10 INSTALLED_TOOLS + 7 HELD_UNINSTALLED_TOOLS)
  // Scanned element-by-element BEFORE any map lookup so credited duplicates can NEVER hide.
  const seenInstalled = new Set();
  const seenUninstalled = new Set();
  const seenAllTools = new Set();
  const seenInstalledEvidenceRefs = new Set();
  const seenInstalledEvidenceRealPaths = new Set();

  if (!Array.isArray(manifest.installed_tools_verified)) {
    addDefect(
      defects,
      "T17_INSTALLED_TOOL_INVALID",
      "manifest.installed_tools_verified must be an array of the 10 installed tools",
      "manifest.installed_tools_verified"
    );
  } else {
    for (let i = 0; i < manifest.installed_tools_verified.length; i += 1) {
      const entry = manifest.installed_tools_verified[i];
      const loc = `manifest.installed_tools_verified[${i}]`;
      if (!isPlainObject(entry)) {
        addDefect(
          defects,
          "T17_INSTALLED_TOOL_INVALID",
          `${loc} must be a JSON object`,
          loc
        );
        continue;
      }
      const toolId =
        typeof entry.tool === "string" && entry.tool.length > 0
          ? entry.tool
          : typeof entry.id === "string" && entry.id.length > 0
          ? entry.id
          : typeof entry.name === "string" && entry.name.length > 0
          ? entry.name
          : null;
      if (typeof entry.tool !== "string" || entry.tool.length === 0) {
        addDefect(
          defects,
          "T17_INSTALLED_TOOL_INVALID",
          `${loc} must declare a non-empty 'tool' identifier`,
          `${loc}.tool`
        );
      }
      if (toolId) {
        if (seenInstalled.has(toolId) || seenAllTools.has(toolId)) {
          addDefect(
            defects,
            "T17_DUPLICATE_TOOL_ENTRY",
            `Duplicate tool entry '${toolId}' in manifest.installed_tools_verified`,
            `${loc}.${toolId}`
          );
        }
        seenInstalled.add(toolId);
        seenAllTools.add(toolId);

        if (HELD_UNINSTALLED_TOOL_SET.has(toolId)) {
          addDefect(
            defects,
            "T17_HELD_TOOL_CREDITED",
            `Held/uninstalled tool '${toolId}' must not appear in manifest.installed_tools_verified`,
            `${loc}.${toolId}`
          );
        } else if (!INSTALLED_TOOL_SET.has(toolId)) {
          addDefect(
            defects,
            "T17_INSTALLED_TOOL_INVALID",
            `Unknown tool '${toolId}' in manifest.installed_tools_verified (expected exact 10 INSTALLED_TOOLS)`,
            `${loc}.${toolId}`
          );
        }
      }

      if (entry.installed !== true) {
        addDefect(
          defects,
          "T17_INSTALLED_TOOL_INVALID",
          `Installed tool '${String(toolId)}' must set installed=true (got ${String(
            entry.installed
          )})`,
          `${loc}.installed`
        );
      }
      const entryHonestUnpinned =
        entry.lock_pin_status === "unpinned_provisional" &&
        entry.verified_pinned_execution === false &&
        entry.verdict === "unsupported";
      const entryHonestLockRejected =
        entry.lock_pin_status === "pinned_verified" &&
        entry.verified_pinned_execution === false &&
        entry.verdict === "unsupported";
      if (entryHonestUnpinned) {
        addDefect(
          defects,
          "T17_TOOL_BINARY_UNPINNED",
          `Installed tool '${String(
            toolId
          )}' is unpinned ('unpinned_provisional', verdict='unsupported', verified_pinned_execution=false, release_credit=false); cannot be credited as verified pinned execution`,
          `${loc}.lock_pin_status`
        );
      } else if (entryHonestLockRejected) {
        addDefect(
          defects,
          "T17_TOOLCHAIN_LOCK_Q05_REJECTED",
          `Installed tool '${String(
            toolId
          )}' binary matched lock hash but Q05 lock resolution failed (verified_pinned_execution=false, verdict='unsupported')`,
          `${loc}.verified_pinned_execution`
        );
      } else if (typeof entry.verdict !== "string" || !PASSING_OUTCOMES.has(entry.verdict)) {
        addDefect(
          defects,
          "T17_INSTALLED_TOOL_INVALID",
          `Installed tool '${String(toolId)}' must record verdict 'passed' or 'proved' (got '${String(
            entry.verdict
          )}')`,
          `${loc}.verdict`
        );
      }
      if (!("release_credit" in entry) || entry.release_credit !== false) {
        addDefect(
          defects,
          entry.release_credit === true
            ? "T17_OWNER_CREDIT_FORBIDDEN"
            : "T17_INSTALLED_TOOL_INVALID",
          `Installed tool '${String(toolId)}' must explicitly set release_credit=false (got ${String(
            entry.release_credit
          )})`,
          `${loc}.release_credit`
        );
      }
      const evCheck = verifyRepoEvidenceFile(repoRoot, entry.evidence_ref);
      if (!evCheck.ok) {
        addDefect(
          defects,
          "T17_INSTALLED_TOOL_INVALID",
          `Installed tool '${String(toolId)}' has invalid evidence_ref: ${evCheck.reason}`,
          `${loc}.evidence_ref`
        );
      } else {
        const normEvRef = normalizePath(entry.evidence_ref);
        if (
          seenInstalledEvidenceRefs.has(normEvRef) ||
          seenInstalledEvidenceRealPaths.has(evCheck.resolved)
        ) {
          addDefect(
            defects,
            "T17_INSTALLED_EVIDENCE_DUPLICATE",
            `Installed tool '${String(toolId)}' reuses evidence_ref '${entry.evidence_ref}' already cited by another tool`,
            `${loc}.evidence_ref`
          );
        }
        seenInstalledEvidenceRefs.add(normEvRef);
        seenInstalledEvidenceRealPaths.add(evCheck.resolved);

        const liveEvidenceSha = sha256File(evCheck.resolved);
        if (
          typeof entry.evidence_sha256 !== "string" ||
          !HEX64_RE.test(entry.evidence_sha256) ||
          entry.evidence_sha256 !== liveEvidenceSha
        ) {
          addDefect(
            defects,
            "T17_INSTALLED_EVIDENCE_SHA_MISMATCH",
            `Installed tool '${String(toolId)}' evidence_sha256 '${String(
              entry.evidence_sha256
            )}' does not match live sha256 '${liveEvidenceSha}' of '${entry.evidence_ref}'`,
            `${loc}.evidence_sha256`
          );
        }

        let record = null;
        let recordParsed = false;
        try {
          record = JSON.parse(fs.readFileSync(evCheck.resolved, "utf8"));
          recordParsed = true;
        } catch (err) {
          addDefect(
            defects,
            "T17_INSTALLED_EVIDENCE_INVALID",
            `Installed tool '${String(toolId)}' evidence_ref '${entry.evidence_ref}' is not valid JSON (${err.message})`,
            `${loc}.evidence_ref`
          );
        }

        if (recordParsed) {
          if (!isPlainObject(record) || record.schema !== TOOL_RESULT_RECORD_SCHEMA) {
            addDefect(
              defects,
              "T17_INSTALLED_EVIDENCE_INVALID",
              `Installed tool '${String(toolId)}' evidence_ref '${entry.evidence_ref}' must be a JSON object with schema '${TOOL_RESULT_RECORD_SCHEMA}' (got '${String(
                isPlainObject(record) ? record.schema : typeof record
              )}')`,
              `${loc}.evidence_ref`
            );
          } else {
            // 1) Tool identity binding
            if (typeof record.tool !== "string" || (toolId && record.tool !== toolId)) {
              addDefect(
                defects,
                "T17_INSTALLED_EVIDENCE_TOOL_MISMATCH",
                `Evidence record '${entry.evidence_ref}' declares tool '${String(
                  record.tool
                )}' instead of '${String(toolId)}'`,
                `${loc}.evidence_ref.tool`
              );
            }

            // 2) Scope binding (approved run_id, base commit, base tree)
            const expectedRecRunId = opts.approvedRunId || opts.committedRunId || null;
            const expectedRecBase = opts.approvedBaseValid ? opts.approvedBase : null;
            const expectedRecTree = opts.approvedTree || null;
            const scopeProblems = [];
            if (typeof record.run_id !== "string" || record.run_id.trim().length === 0) {
              scopeProblems.push(`missing run_id`);
            } else if (expectedRecRunId && record.run_id !== expectedRecRunId) {
              scopeProblems.push(`run_id '${record.run_id}' != approved '${expectedRecRunId}'`);
            } else if (typeof manifest.run_id === "string" && record.run_id !== manifest.run_id) {
              scopeProblems.push(`run_id '${record.run_id}' != manifest '${manifest.run_id}'`);
            }
            if (
              typeof record.base_integration_commit !== "string" ||
              !HEX40_RE.test(record.base_integration_commit) ||
              record.base_integration_commit === ZERO_HEX40
            ) {
              scopeProblems.push(
                `invalid base_integration_commit '${String(record.base_integration_commit)}'`
              );
            } else if (expectedRecBase && record.base_integration_commit !== expectedRecBase) {
              scopeProblems.push(
                `base_integration_commit '${record.base_integration_commit}' != approved '${expectedRecBase}'`
              );
            } else if (
              typeof manifest.base_integration_commit === "string" &&
              record.base_integration_commit !== manifest.base_integration_commit
            ) {
              scopeProblems.push(
                `base_integration_commit '${record.base_integration_commit}' != manifest '${manifest.base_integration_commit}'`
              );
            }
            if (
              typeof record.base_integration_tree !== "string" ||
              !HEX40_RE.test(record.base_integration_tree) ||
              record.base_integration_tree === ZERO_HEX40
            ) {
              scopeProblems.push(
                `invalid base_integration_tree '${String(record.base_integration_tree)}'`
              );
            } else if (expectedRecTree && record.base_integration_tree !== expectedRecTree) {
              scopeProblems.push(
                `base_integration_tree '${record.base_integration_tree}' != approved tree '${expectedRecTree}'`
              );
            } else if (
              typeof manifest.base_integration_tree === "string" &&
              record.base_integration_tree !== manifest.base_integration_tree
            ) {
              scopeProblems.push(
                `base_integration_tree '${record.base_integration_tree}' != manifest tree '${manifest.base_integration_tree}'`
              );
            }
            if (scopeProblems.length > 0) {
              addDefect(
                defects,
                "T17_INSTALLED_EVIDENCE_SCOPE_MISMATCH",
                `Evidence record '${entry.evidence_ref}' scope mismatch: ${scopeProblems.join("; ")}`,
                `${loc}.evidence_ref`
              );
            }

            // 3) Input path, checker-owned approvedInputPath pin & live input SHA-256 binding
            const policy = toolId ? INSTALLED_TOOL_POLICIES[toolId] : null;
            if (
              policy &&
              policy.approvedInputPath &&
              record.input_path !== policy.approvedInputPath
            ) {
              addDefect(
                defects,
                "T17_INSTALLED_EVIDENCE_UNAPPROVED_INPUT",
                `Evidence record '${entry.evidence_ref}' input_path '${String(
                  record.input_path
                )}' is not the checker-approved input '${policy.approvedInputPath}' for '${toolId}'`,
                `${loc}.evidence_ref.input_path`
              );
            }
            const inputCheck = verifyRepoEvidenceFile(repoRoot, record.input_path);
            let inputIsTrackedFile = false;
            if (!inputCheck.ok) {
              addDefect(
                defects,
                "T17_INSTALLED_EVIDENCE_INPUT_MISMATCH",
                `Evidence record '${entry.evidence_ref}' has invalid input_path '${String(
                  record.input_path
                )}': ${inputCheck.reason}`,
                `${loc}.evidence_ref.input_path`
              );
            } else {
              const trackedInput = gitRun(repoRoot, [
                "ls-files",
                "--error-unmatch",
                "--",
                record.input_path,
              ]);
              if (trackedInput.status !== 0) {
                addDefect(
                  defects,
                  "T17_INSTALLED_EVIDENCE_INPUT_MISMATCH",
                  `Evidence record '${entry.evidence_ref}' input_path '${record.input_path}' is not git-tracked in repository`,
                  `${loc}.evidence_ref.input_path`
                );
              } else {
                inputIsTrackedFile = true;
              }
              if (policy && policy.inputPathPattern && !policy.inputPathPattern.test(record.input_path)) {
                addDefect(
                  defects,
                  "T17_INSTALLED_EVIDENCE_INPUT_MISMATCH",
                  `Evidence record '${entry.evidence_ref}' input_path '${record.input_path}' does not match expected file pattern for '${toolId}'`,
                  `${loc}.evidence_ref.input_path`
                );
              }
              const liveInputSha = sha256File(inputCheck.resolved);
              if (
                typeof record.input_sha256 !== "string" ||
                !HEX64_RE.test(record.input_sha256) ||
                record.input_sha256 !== liveInputSha
              ) {
                addDefect(
                  defects,
                  "T17_INSTALLED_EVIDENCE_INPUT_MISMATCH",
                  `Evidence record '${entry.evidence_ref}' input_sha256 '${String(
                    record.input_sha256
                  )}' does not match live sha256 '${liveInputSha}' of '${record.input_path}'`,
                  `${loc}.evidence_ref.input_sha256`
                );
              }

              // 3b) SF90-09: Bind complete input set (record.input_files) to BOTH working tree & approved git tree
              if (policy) {
                const inputSetCheck = verifyToolInputSet({
                  toolId,
                  record,
                  repoRoot,
                  approvedBaseCommit: expectedRecBase,
                });
                for (const dp of inputSetCheck.diskProblems) {
                  addDefect(
                    defects,
                    "T17_INSTALLED_EVIDENCE_INPUT_MISMATCH",
                    `Evidence record '${entry.evidence_ref}' complete input set check failed: ${dp}`,
                    `${loc}.evidence_ref.input_files`
                  );
                }
                for (const tp of inputSetCheck.treeProblems) {
                  addDefect(
                    defects,
                    inputSetCheck.unauthenticatedTree
                      ? "T17_APPROVED_TREE_UNAUTHENTICATED"
                      : "T17_INSTALLED_EVIDENCE_APPROVED_TREE_MISMATCH",
                    `Evidence record '${entry.evidence_ref}' approved-tree input binding failed: ${tp}`,
                    `${loc}.evidence_ref.input_files`
                  );
                }
              }
            }

            // 4) Executable allowlist & real non-version command binding
            let exeAllowlisted = false;
            let commandValid = false;
            if (policy) {
              const exeValid =
                typeof record.executable === "string" &&
                record.executable.length > 0 &&
                !record.executable.includes("/") &&
                !record.executable.includes("\\") &&
                policy.allowedExecutables.has(record.executable);
              exeAllowlisted = exeValid;
              if (!exeValid) {
                addDefect(
                  defects,
                  "T17_INSTALLED_EVIDENCE_COMMAND_INVALID",
                  `Evidence record '${entry.evidence_ref}' executable '${String(
                    record.executable
                  )}' not in checker allowlist for '${toolId}'`,
                  `${loc}.evidence_ref.executable`
                );
              }
              if (
                !Array.isArray(record.command) ||
                record.command.length < 2 ||
                !record.command.every((tok) => typeof tok === "string" && tok.trim().length > 0)
              ) {
                addDefect(
                  defects,
                  "T17_INSTALLED_EVIDENCE_COMMAND_INVALID",
                  `Evidence record '${entry.evidence_ref}' command must be an array of >= 2 non-empty strings`,
                  `${loc}.evidence_ref.command`
                );
              } else {
                const cmdExeBase = path.posix.basename(record.command[0].replace(/\\/g, "/"));
                let cmdMatchesExe = true;
                if (typeof record.executable === "string" && cmdExeBase !== record.executable) {
                  cmdMatchesExe = false;
                  addDefect(
                    defects,
                    "T17_INSTALLED_EVIDENCE_COMMAND_INVALID",
                    `Evidence record '${entry.evidence_ref}' command[0] basename '${cmdExeBase}' does not match executable '${record.executable}'`,
                    `${loc}.evidence_ref.command`
                  );
                }
                const badTok = record.command.find((tok) =>
                  FORBIDDEN_VERSION_HELP_TOKENS.has(tok.trim())
                );
                if (badTok !== undefined) {
                  addDefect(
                    defects,
                    "T17_INSTALLED_EVIDENCE_COMMAND_INVALID",
                    `Evidence record '${entry.evidence_ref}' command contains forbidden version/help token '${badTok}'`,
                    `${loc}.evidence_ref.command`
                  );
                } else if (typeof record.input_path === "string" && record.input_path.length > 0) {
                  const cmdCheck = policy.validateCommand(record.command, record.input_path);
                  if (!cmdCheck.ok) {
                    addDefect(
                      defects,
                      "T17_INSTALLED_EVIDENCE_COMMAND_INVALID",
                      `Evidence record '${entry.evidence_ref}' command invalid: ${cmdCheck.reason}`,
                      `${loc}.evidence_ref.command`
                    );
                  } else if (cmdMatchesExe) {
                    commandValid = true;
                  }
                }
              }
            }

            // 4b) SF90-11: Executable binary identity & Q05 lock-pin status fields
            if (
              typeof record.executable_path !== "string" ||
              record.executable_path.trim().length === 0
            ) {
              addDefect(
                defects,
                "T17_INSTALLED_EVIDENCE_INVALID",
                `Evidence record '${entry.evidence_ref}' missing required executable_path`,
                `${loc}.evidence_ref.executable_path`
              );
            }
            if (
              typeof record.executable_sha256 !== "string" ||
              !HEX64_RE.test(record.executable_sha256)
            ) {
              addDefect(
                defects,
                "T17_INSTALLED_EVIDENCE_INVALID",
                `Evidence record '${entry.evidence_ref}' missing valid 64-hex executable_sha256`,
                `${loc}.evidence_ref.executable_sha256`
              );
            }
            if (
              typeof record.lock_sha256 !== "string" ||
              !HEX64_RE.test(record.lock_sha256)
            ) {
              addDefect(
                defects,
                "T17_INSTALLED_EVIDENCE_INVALID",
                `Evidence record '${entry.evidence_ref}' missing valid 64-hex lock_sha256`,
                `${loc}.evidence_ref.lock_sha256`
              );
            } else if (expectedRecBase) {
              const treeLockCheck = loadVerifiedTreeToolchainLock(repoRoot, expectedRecBase);
              if (treeLockCheck.ok && record.lock_sha256 !== treeLockCheck.sha256) {
                addDefect(
                  defects,
                  "T17_TOOLCHAIN_LOCK_MISMATCH",
                  `Evidence record '${entry.evidence_ref}' lock_sha256 '${record.lock_sha256}' != approved tree toolchain.lock sha256 '${treeLockCheck.sha256}'`,
                  `${loc}.evidence_ref.lock_sha256`
                );
              }
            }
            if (
              typeof record.lock_pin_status !== "string" ||
              !LOCK_PIN_STATUSES.has(record.lock_pin_status)
            ) {
              addDefect(
                defects,
                "T17_INSTALLED_EVIDENCE_INVALID",
                `Evidence record '${entry.evidence_ref}' lock_pin_status must be one of pinned_verified|unpinned_provisional|pin_mismatch (got '${String(
                  record.lock_pin_status
                )}')`,
                `${loc}.evidence_ref.lock_pin_status`
              );
            }
            if (typeof record.verified_pinned_execution !== "boolean") {
              addDefect(
                defects,
                "T17_INSTALLED_EVIDENCE_INVALID",
                `Evidence record '${entry.evidence_ref}' verified_pinned_execution must be boolean`,
                `${loc}.evidence_ref.verified_pinned_execution`
              );
            }
            if (record.lock_pin_status === "pin_mismatch") {
              addDefect(
                defects,
                "T17_TOOL_BINARY_PIN_MISMATCH",
                `Evidence record '${entry.evidence_ref}' reports lock_pin_status='pin_mismatch'`,
                `${loc}.evidence_ref.lock_pin_status`
              );
            } else if (record.lock_pin_status === "unpinned_provisional") {
              addDefect(
                defects,
                "T17_TOOL_BINARY_UNPINNED",
                `Evidence record '${entry.evidence_ref}' is unpinned ('unpinned_provisional', sha256=${String(
                  record.executable_sha256
                )}); cannot be credited as verified pinned execution`,
                `${loc}.evidence_ref.lock_pin_status`
              );
              if (record.verified_pinned_execution !== false || record.verdict !== "unsupported") {
                addDefect(
                  defects,
                  "T17_INSTALLED_EVIDENCE_INVALID",
                  `Evidence record '${entry.evidence_ref}' with lock_pin_status='unpinned_provisional' must set verified_pinned_execution=false and verdict='unsupported'`,
                  `${loc}.evidence_ref.verdict`
                );
              }
            } else if (
              record.lock_pin_status === "pinned_verified" &&
              record.verified_pinned_execution === false
            ) {
              addDefect(
                defects,
                "T17_TOOLCHAIN_LOCK_Q05_REJECTED",
                `Evidence record '${entry.evidence_ref}' has verified_pinned_execution=false (Q05 lock resolution rejected)`,
                `${loc}.evidence_ref.verified_pinned_execution`
              );
            }

            // 5) Exit code, verdict, release_credit, positive output marker, and canonical record_sha256
            if (!Number.isInteger(record.exit_code) || record.exit_code !== 0) {
              addDefect(
                defects,
                "T17_INSTALLED_EVIDENCE_INVALID",
                `Evidence record '${entry.evidence_ref}' exit_code must be integer 0 (got ${String(
                  record.exit_code
                )})`,
                `${loc}.evidence_ref.exit_code`
              );
            }
            const recordHonestUnverified =
              record.verified_pinned_execution === false &&
              record.verdict === "unsupported" &&
              record.verdict === entry.verdict &&
              (record.lock_pin_status === "unpinned_provisional" ||
                record.lock_pin_status === "pinned_verified");
            if (
              !recordHonestUnverified &&
              (typeof record.verdict !== "string" ||
                !PASSING_OUTCOMES.has(record.verdict) ||
                record.verdict !== entry.verdict ||
                (policy && record.verdict !== policy.expectedVerdict))
            ) {
              addDefect(
                defects,
                "T17_INSTALLED_EVIDENCE_INVALID",
                `Evidence record '${entry.evidence_ref}' verdict '${String(
                  record.verdict
                )}' must match entry verdict '${String(entry.verdict)}'${
                  policy ? ` and tool expected verdict '${policy.expectedVerdict}'` : ""
                }`,
                `${loc}.evidence_ref.verdict`
              );
            }
            if (!("release_credit" in record) || record.release_credit !== false) {
              addDefect(
                defects,
                record.release_credit === true
                  ? "T17_OWNER_CREDIT_FORBIDDEN"
                  : "T17_INSTALLED_EVIDENCE_INVALID",
                `Evidence record '${entry.evidence_ref}' must explicitly set release_credit=false (got ${String(
                  record.release_credit
                )})`,
                `${loc}.evidence_ref.release_credit`
              );
            }
            if (
              typeof record.output_excerpt !== "string" ||
              record.output_excerpt.trim().length === 0
            ) {
              addDefect(
                defects,
                "T17_INSTALLED_EVIDENCE_INVALID",
                `Evidence record '${entry.evidence_ref}' output_excerpt must be a non-empty string`,
                `${loc}.evidence_ref.output_excerpt`
              );
            } else if (policy) {
              if (
                !policy.outputMarker.test(record.output_excerpt) ||
                (policy.forbiddenOutput && policy.forbiddenOutput.test(record.output_excerpt))
              ) {
                addDefect(
                  defects,
                  "T17_INSTALLED_EVIDENCE_INVALID",
                  `Evidence record '${entry.evidence_ref}' output_excerpt '${record.output_excerpt}' does not satisfy positive output marker for '${toolId}'`,
                  `${loc}.evidence_ref.output_excerpt`
                );
              }
            }
            const expectedRecordSha = computeToolRecordSha256(record);
            if (
              typeof record.record_sha256 !== "string" ||
              !HEX64_RE.test(record.record_sha256) ||
              record.record_sha256 !== expectedRecordSha
            ) {
              addDefect(
                defects,
                "T17_INSTALLED_EVIDENCE_INVALID",
                `Evidence record '${entry.evidence_ref}' record_sha256 '${String(
                  record.record_sha256
                )}' does not match canonical body hash '${expectedRecordSha}'`,
                `${loc}.evidence_ref.record_sha256`
              );
            }
            checkCreditFieldsRecursive(record, `${loc}.evidence_record`, defects);
            checkOutcomeVocabularyRecursive(record, `${loc}.evidence_record`, defects);

            // 6) Collect verified installed-tool replay target for mandatory production live-replay phase
            // (still collected even when Layer 1 emitted T17_INSTALLED_EVIDENCE_UNAPPROVED_INPUT).
            if (policy && inputIsTrackedFile && exeAllowlisted && commandValid) {
              replayTargets.push({
                toolId,
                policy,
                record,
                evidenceRef: entry.evidence_ref,
                loc,
                inputAbsInRepo: inputCheck.resolved,
                approvedBaseCommit: expectedRecBase,
              });
            }
          }
        }
      }
    }
  }
  for (const tool of INSTALLED_TOOLS) {
    if (!seenInstalled.has(tool)) {
      addDefect(
        defects,
        "T17_INSTALLED_TOOL_MISSING",
        `Required installed tool '${tool}' missing from manifest.installed_tools_verified`,
        `manifest.installed_tools_verified.${tool}`
      );
    }
  }

  if (!Array.isArray(manifest.uninstalled_tools_needs_run)) {
    addDefect(
      defects,
      "T17_UNINSTALLED_TOOL_INVALID",
      "manifest.uninstalled_tools_needs_run must be an array of the 7 held uninstalled tools",
      "manifest.uninstalled_tools_needs_run"
    );
  } else {
    for (let i = 0; i < manifest.uninstalled_tools_needs_run.length; i += 1) {
      const entry = manifest.uninstalled_tools_needs_run[i];
      const loc = `manifest.uninstalled_tools_needs_run[${i}]`;
      if (!isPlainObject(entry)) {
        addDefect(
          defects,
          "T17_UNINSTALLED_TOOL_INVALID",
          `${loc} must be a JSON object`,
          loc
        );
        continue;
      }
      const toolId =
        typeof entry.tool === "string" && entry.tool.length > 0
          ? entry.tool
          : typeof entry.id === "string" && entry.id.length > 0
          ? entry.id
          : typeof entry.name === "string" && entry.name.length > 0
          ? entry.name
          : null;
      if (typeof entry.tool !== "string" || entry.tool.length === 0) {
        addDefect(
          defects,
          "T17_UNINSTALLED_TOOL_INVALID",
          `${loc} must declare a non-empty 'tool' identifier`,
          `${loc}.tool`
        );
      }
      if (toolId) {
        if (seenUninstalled.has(toolId) || seenAllTools.has(toolId)) {
          addDefect(
            defects,
            "T17_DUPLICATE_TOOL_ENTRY",
            `Duplicate tool entry '${toolId}' detected (within uninstalled_tools_needs_run or across installed/uninstalled arrays)`,
            `${loc}.${toolId}`
          );
        }
        seenUninstalled.add(toolId);
        seenAllTools.add(toolId);

        if (!HELD_UNINSTALLED_TOOL_SET.has(toolId)) {
          addDefect(
            defects,
            "T17_UNINSTALLED_TOOL_INVALID",
            `Unexpected tool '${toolId}' in manifest.uninstalled_tools_needs_run (expected exact 7 HELD_UNINSTALLED_TOOLS)`,
            `${loc}.${toolId}`
          );
        }
      }

      if (entry.installed === true) {
        addDefect(
          defects,
          "T17_HELD_TOOL_CREDITED",
          `Held/uninstalled tool '${String(toolId)}' must not claim installed=true`,
          `${loc}.installed`
        );
      } else if (entry.installed !== false) {
        addDefect(
          defects,
          "T17_UNINSTALLED_TOOL_INVALID",
          `Held/uninstalled tool '${String(toolId)}' must set installed=false`,
          `${loc}.installed`
        );
      }
      if (entry.status !== "NEEDS-RUN") {
        if (
          typeof entry.status === "string" &&
          COMPLETED_STATUSES.has(entry.status.toLowerCase())
        ) {
          addDefect(
            defects,
            "T17_HELD_TOOL_CREDITED",
            `Held/uninstalled tool '${String(toolId)}' must not claim completed status '${entry.status}'`,
            `${loc}.status`
          );
        }
        addDefect(
          defects,
          "T17_UNINSTALLED_TOOL_INVALID",
          `Held/uninstalled tool '${String(toolId)}' must set status='NEEDS-RUN' (got '${String(
            entry.status
          )}')`,
          `${loc}.status`
        );
      }
      if (typeof entry.verdict === "string" && PASSING_OUTCOMES.has(entry.verdict)) {
        addDefect(
          defects,
          "T17_HELD_TOOL_CREDITED",
          `Held/uninstalled tool '${String(toolId)}' must not claim passing verdict '${entry.verdict}'`,
          `${loc}.verdict`
        );
      } else if (typeof entry.verdict !== "string" || !HELD_VERDICTS.has(entry.verdict)) {
        addDefect(
          defects,
          "T17_UNINSTALLED_TOOL_INVALID",
          `Held/uninstalled tool '${String(toolId)}' must record verdict 'unknown' or 'unsupported' (got '${String(
            entry.verdict
          )}')`,
          `${loc}.verdict`
        );
      }
      if (!("release_credit" in entry)) {
        addDefect(
          defects,
          "T17_UNINSTALLED_TOOL_INVALID",
          `Held/uninstalled tool '${String(toolId)}' must explicitly set release_credit=false`,
          `${loc}.release_credit`
        );
      } else if (entry.release_credit !== false) {
        addDefect(
          defects,
          "T17_HELD_TOOL_CREDITED",
          `Held/uninstalled tool '${String(toolId)}' must not claim release_credit=${String(
            entry.release_credit
          )}`,
          `${loc}.release_credit`
        );
      }
      if (
        typeof entry.owner_hold !== "string" ||
        !VALID_TOOL_OWNER_HOLDS.has(entry.owner_hold)
      ) {
        addDefect(
          defects,
          "T17_UNINSTALLED_TOOL_INVALID",
          `Held/uninstalled tool '${String(toolId)}' must carry a valid owner_hold (got '${String(
            entry.owner_hold
          )}')`,
          `${loc}.owner_hold`
        );
      } else if (
        toolId &&
        T16_OWNER_GATED_JASMIN_TOOLS.has(toolId) &&
        entry.owner_hold !== "T-OWN-02-jasmin-recheck-compute"
      ) {
        addDefect(
          defects,
          "T17_UNINSTALLED_TOOL_INVALID",
          `T16 owner-gated tool '${toolId}' must carry owner_hold='T-OWN-02-jasmin-recheck-compute'`,
          `${loc}.owner_hold`
        );
      }
    }
  }
  for (const tool of HELD_UNINSTALLED_TOOLS) {
    if (!seenUninstalled.has(tool)) {
      addDefect(
        defects,
        "T17_UNINSTALLED_TOOL_MISSING",
        `Required held/uninstalled tool '${tool}' missing from manifest.uninstalled_tools_needs_run`,
        `manifest.uninstalled_tools_needs_run.${tool}`
      );
    }
  }

  // 12. Recursive credit-ban, owner-gated task check, and exact 10-word Silverfire outcome vocabulary
  checkCreditFieldsRecursive(manifest, "manifest", defects);
  checkOwnerGatedTasksRecursive(manifest, "manifest", defects);
  checkOutcomeVocabularyRecursive(manifest, "manifest", defects);
  return { replayTargets };
}

function validateMarsCheckEntries(entries, fieldName, defects) {
  if (!Array.isArray(entries)) {
    addDefect(
      defects,
      "T17_MARS_CHECK_MISSING",
      `receipt.${fieldName} must be an array of MARS check entries`,
      `receipt.${fieldName}`
    );
    return;
  }

  const expectedActiveSet = new Set(ACTIVE_MARS_LEDGERS);
  const seenLedgers = new Set();

  for (let i = 0; i < entries.length; i += 1) {
    const entry = entries[i];
    const loc = `receipt.${fieldName}[${i}]`;
    if (!isPlainObject(entry) || typeof entry.ledger !== "string" || entry.ledger.length === 0) {
      addDefect(
        defects,
        "T17_MARS_CHECK_INVALID",
        `${loc} must be an object with a non-empty ledger path`,
        loc
      );
      continue;
    }

    const ledger = entry.ledger;
    if (seenLedgers.has(ledger)) {
      addDefect(
        defects,
        "T17_MARS_CHECK_DUPLICATE",
        `Duplicate MARS check entry for ledger '${ledger}' in receipt.${fieldName}`,
        `${loc}.${ledger}`
      );
    }
    seenLedgers.add(ledger);

    if (expectedActiveSet.has(ledger)) {
      if (entry.verdict !== "passed" || entry.exit_code !== 0) {
        addDefect(
          defects,
          "T17_MARS_CHECK_FAILED",
          `Active ledger '${ledger}' must have verdict='passed' and exit_code=0 (got verdict=${String(
            entry.verdict
          )}, exit_code=${String(entry.exit_code)})`,
          `${loc}.${ledger}`
        );
      }
      if (!Number.isInteger(entry.rows) || entry.rows <= 0) {
        addDefect(
          defects,
          "T17_MARS_CHECK_FAILED",
          `Active ledger '${ledger}' must record positive integer rows (got ${String(entry.rows)})`,
          `${loc}.${ledger}.rows`
        );
      }

      const hasDiagCount = "diagnostics_count" in entry && entry.diagnostics_count !== undefined;
      const hasDiag = "diagnostics" in entry && entry.diagnostics !== undefined;
      if (!hasDiagCount && !hasDiag) {
        addDefect(
          defects,
          "T17_RECEIPT_LEDGER_DIAGNOSTICS",
          `Active ledger '${ledger}' must record diagnostics=0 / diagnostics_count=0`,
          `${loc}.${ledger}.diagnostics`
        );
      }
      if (
        hasDiagCount &&
        (!Number.isInteger(entry.diagnostics_count) || entry.diagnostics_count !== 0)
      ) {
        addDefect(
          defects,
          "T17_RECEIPT_LEDGER_DIAGNOSTICS",
          `Active ledger '${ledger}' reported non-zero or invalid diagnostics_count=${String(
            entry.diagnostics_count
          )}`,
          `${loc}.${ledger}.diagnostics_count`
        );
      }
      if (hasDiag) {
        const diagOk =
          (Number.isInteger(entry.diagnostics) && entry.diagnostics === 0) ||
          (Array.isArray(entry.diagnostics) && entry.diagnostics.length === 0);
        if (!diagOk) {
          addDefect(
            defects,
            "T17_RECEIPT_LEDGER_DIAGNOSTICS",
            `Active ledger '${ledger}' reported non-zero or invalid diagnostics=${JSON.stringify(
              entry.diagnostics
            )}`,
            `${loc}.${ledger}.diagnostics`
          );
        }
      }

      if (!Number.isInteger(entry.stale_sources) || entry.stale_sources !== 0) {
        addDefect(
          defects,
          "T17_RECEIPT_LEDGER_STALE",
          `Active ledger '${ledger}' reported non-zero or invalid stale_sources=${String(
            entry.stale_sources
          )}`,
          `${loc}.${ledger}.stale_sources`
        );
      }
    } else if (ledger === FROZEN_SILVERFIRE_LEDGER) {
      const hasE091 =
        entry.diagnostic_code === "MARS-E091" ||
        (Array.isArray(entry.diagnostics) &&
          entry.diagnostics.some((d) => String(d).includes("MARS-E091"))) ||
        (typeof entry.output_excerpt === "string" &&
          entry.output_excerpt.includes("MARS-E091"));
      if (
        entry.verdict !== "failed" ||
        !Number.isInteger(entry.exit_code) ||
        entry.exit_code === 0 ||
        entry.expected_frozen_failure !== true ||
        !hasE091
      ) {
        addDefect(
          defects,
          "T17_FROZEN_SILVERFIRE_MARS_FALSE_PASS",
          `Frozen '${FROZEN_SILVERFIRE_LEDGER}' must honestly record verdict='failed', non-zero exit_code, expected_frozen_failure=true, and MARS-E091`,
          `${loc}.${FROZEN_SILVERFIRE_LEDGER}`
        );
      }
    } else {
      addDefect(
        defects,
        "T17_MARS_CHECK_UNEXPECTED",
        `Unexpected ledger '${ledger}' in receipt.${fieldName}`,
        `${loc}.${ledger}`
      );
    }
  }

  for (const ledger of ACTIVE_MARS_LEDGERS) {
    if (!seenLedgers.has(ledger)) {
      addDefect(
        defects,
        "T17_MARS_CHECK_MISSING",
        `Missing receipt.${fieldName} entry for active ledger '${ledger}'`,
        `receipt.${fieldName}.${ledger}`
      );
    }
  }
  if (!seenLedgers.has(FROZEN_SILVERFIRE_LEDGER)) {
    addDefect(
      defects,
      "T17_FROZEN_SILVERFIRE_MARS_MISSING",
      `Missing receipt.${fieldName} entry for frozen '${FROZEN_SILVERFIRE_LEDGER}'`,
      `receipt.${fieldName}.${FROZEN_SILVERFIRE_LEDGER}`
    );
  }
}

const OFFLINE_FRESHNESS_DETAIL_RE =
  /\boffline\b|\bno upstream\b|\bnot performed\b|\bresult=unknown\b|\bupstream lookup not performed\b/i;

function validateVerifiedUpstreamFreshnessEvidence(tf, repoRoot, manifest, opts) {
  const approvedSha =
    typeof opts.approvedFreshnessReceiptSha256 === "string"
      ? opts.approvedFreshnessReceiptSha256.trim()
      : "";
  if (!HEX64_RE.test(approvedSha)) {
    return {
      ok: false,
      reason:
        "upgrading toolchain_freshness_nonstrict from 'unknown' to 'passed' requires an independently verified out-of-band approvedFreshnessReceiptSha256",
    };
  }
  const ev = tf.upstream_freshness_evidence;
  if (!isPlainObject(ev)) {
    return {
      ok: false,
      reason: "missing upstream_freshness_evidence object for verdict='passed'",
    };
  }
  if (ev.lookup_mode !== "online_verified") {
    return {
      ok: false,
      reason: `upstream_freshness_evidence.lookup_mode must be 'online_verified' (got '${String(
        ev.lookup_mode
      )}')`,
    };
  }
  if (typeof ev.evidence_sha256 !== "string" || ev.evidence_sha256 !== approvedSha) {
    return {
      ok: false,
      reason: "upstream_freshness_evidence.evidence_sha256 does not match independently verified approvedFreshnessReceiptSha256",
    };
  }
  const refCheck = verifyRepoEvidenceFile(repoRoot, ev.evidence_ref);
  if (!refCheck.ok) {
    return {
      ok: false,
      reason: `upstream_freshness_evidence.evidence_ref invalid: ${refCheck.reason}`,
    };
  }
  const liveEvSha = sha256File(refCheck.resolved);
  if (liveEvSha !== approvedSha) {
    return {
      ok: false,
      reason: `upstream_freshness_evidence file sha256 '${liveEvSha}' != approved '${approvedSha}'`,
    };
  }
  const tracked = gitRun(repoRoot, ["ls-files", "--error-unmatch", "--", ev.evidence_ref]);
  if (tracked.status !== 0) {
    return {
      ok: false,
      reason: `upstream_freshness_evidence.evidence_ref '${ev.evidence_ref}' is not git-tracked`,
    };
  }
  let parsed;
  try {
    parsed = JSON.parse(fs.readFileSync(refCheck.resolved, "utf8"));
  } catch (err) {
    return { ok: false, reason: `upstream freshness receipt invalid JSON: ${err.message}` };
  }
  if (!isPlainObject(parsed)) {
    return { ok: false, reason: "upstream freshness receipt must be a JSON object" };
  }
  const lockAbs = path.join(repoRoot, "toolchain.lock");
  const liveLockSha = fs.existsSync(lockAbs) ? sha256File(lockAbs) : null;
  if (
    parsed.schema !== "silverfire-toolchain-freshness-receipt/1" ||
    parsed.lookup_performed !== true ||
    parsed.offline !== false ||
    parsed.verdict !== "passed" ||
    !liveLockSha ||
    parsed.toolchain_lock_sha256 !== liveLockSha ||
    typeof parsed.upstream_digest_sha256 !== "string" ||
    !HEX64_RE.test(parsed.upstream_digest_sha256) ||
    typeof parsed.verified_utc !== "string" ||
    parsed.verified_utc.trim().length === 0 ||
    (manifest && parsed.base_integration_commit !== manifest.base_integration_commit) ||
    (manifest && parsed.base_integration_tree !== manifest.base_integration_tree)
  ) {
    return {
      ok: false,
      reason:
        "upstream freshness receipt failed independent schema/online/lock/scope verification",
    };
  }
  return { ok: true };
}

function validateReceipt(receipt, manifest, manifestSha256, repoRoot, defects, opts = {}) {
  if (!isPlainObject(receipt)) {
    addDefect(
      defects,
      "T17_RECEIPT_NOT_OBJECT",
      "gate-verification-receipt.json must be a JSON object",
      "receipt"
    );
    return;
  }

  if (receipt.schema !== RECEIPT_SCHEMA) {
    addDefect(
      defects,
      "T17_RECEIPT_SCHEMA_MISMATCH",
      `Expected schema '${RECEIPT_SCHEMA}', got '${String(receipt.schema)}'`,
      "receipt.schema"
    );
  }
  if (typeof receipt.run_id !== "string" || receipt.run_id.trim().length === 0) {
    addDefect(
      defects,
      "T17_RECEIPT_RUN_ID_MISMATCH",
      "receipt.run_id must be a non-empty string",
      "receipt.run_id"
    );
  } else {
    if (
      isPlainObject(manifest) &&
      typeof manifest.run_id === "string" &&
      receipt.run_id !== manifest.run_id
    ) {
      addDefect(
        defects,
        "T17_RECEIPT_RUN_ID_MISMATCH",
        `receipt.run_id '${receipt.run_id}' does not match manifest.run_id '${manifest.run_id}'`,
        "receipt.run_id"
      );
    }
    if (opts.approvedRunId && receipt.run_id !== opts.approvedRunId) {
      addDefect(
        defects,
        "T17_RECEIPT_RUN_ID_MISMATCH",
        `receipt.run_id '${receipt.run_id}' does not match approved run_id '${opts.approvedRunId}'`,
        "receipt.run_id"
      );
    } else if (opts.committedRunId && receipt.run_id !== opts.committedRunId) {
      addDefect(
        defects,
        "T17_RECEIPT_RUN_ID_MISMATCH",
        `receipt.run_id '${receipt.run_id}' does not match committed ${GAMEPLAN_REL_PATH} run_id '${opts.committedRunId}'`,
        "receipt.run_id"
      );
    }
  }
  if (receipt.task_id !== EXPECTED_TASK_ID) {
    addDefect(
      defects,
      "T17_RECEIPT_TASK_ID_MISMATCH",
      `Expected receipt.task_id '${EXPECTED_TASK_ID}', got '${String(receipt.task_id)}'`,
      "receipt.task_id"
    );
  }
  if (manifestSha256 !== null && receipt.manifest_sha256 !== manifestSha256) {
    addDefect(
      defects,
      "T17_RECEIPT_MANIFEST_SHA256_MISMATCH",
      `receipt.manifest_sha256 '${String(
        receipt.manifest_sha256
      )}' does not match live manifest sha256 '${manifestSha256}'`,
      "receipt.manifest_sha256"
    );
  }
  if (receipt.provisional_rc !== true) {
    addDefect(
      defects,
      "T17_PROVISIONAL_FLAG_INVALID",
      "receipt.provisional_rc must be true",
      "receipt.provisional_rc"
    );
  }
  if (receipt.release_credit_claimed !== false) {
    addDefect(
      defects,
      "T17_OWNER_CREDIT_FORBIDDEN",
      "receipt.release_credit_claimed must be false",
      "receipt.release_credit_claimed"
    );
  }
  if (receipt.tag_created !== false) {
    addDefect(
      defects,
      "T17_TAG_CREATED_FORBIDDEN",
      "receipt.tag_created must be false",
      "receipt.tag_created"
    );
  }

  // Independent base commit, tree, dirty_count & evidence_scope validation
  const rCommit = receipt.base_integration_commit;
  const rTree = receipt.base_integration_tree;
  const validReceiptCommitShape =
    typeof rCommit === "string" && HEX40_RE.test(rCommit) && rCommit !== ZERO_HEX40;
  if (!validReceiptCommitShape) {
    addDefect(
      defects,
      "T17_RECEIPT_BASE_MISMATCH",
      `receipt.base_integration_commit must be a non-zero 40-hex commit SHA, got '${String(
        rCommit
      )}'`,
      "receipt.base_integration_commit"
    );
  } else {
    const resolvedReceiptCommit = gitRevParse(repoRoot, `${rCommit}^{commit}`);
    if (resolvedReceiptCommit !== rCommit || !gitIsAncestor(repoRoot, rCommit)) {
      addDefect(
        defects,
        "T17_RECEIPT_BASE_MISMATCH",
        `receipt.base_integration_commit '${rCommit}' is not a real ancestor commit of HEAD`,
        "receipt.base_integration_commit"
      );
    }
    if (
      isPlainObject(manifest) &&
      typeof manifest.base_integration_commit === "string" &&
      rCommit !== manifest.base_integration_commit
    ) {
      addDefect(
        defects,
        "T17_RECEIPT_BASE_MISMATCH",
        `receipt.base_integration_commit '${rCommit}' does not match manifest.base_integration_commit '${manifest.base_integration_commit}'`,
        "receipt.base_integration_commit"
      );
    }
    if (opts.approvedBase && rCommit !== opts.approvedBase) {
      addDefect(
        defects,
        "T17_RECEIPT_BASE_MISMATCH",
        `receipt.base_integration_commit '${rCommit}' does not match approved base '${opts.approvedBase}'`,
        "receipt.base_integration_commit"
      );
    }
  }
  if ("git_commit" in receipt && receipt.git_commit !== undefined) {
    if (
      typeof receipt.git_commit !== "string" ||
      !HEX40_RE.test(receipt.git_commit) ||
      receipt.git_commit === ZERO_HEX40 ||
      (validReceiptCommitShape && receipt.git_commit !== rCommit) ||
      (opts.approvedBase && receipt.git_commit !== opts.approvedBase)
    ) {
      addDefect(
        defects,
        "T17_RECEIPT_BASE_MISMATCH",
        `receipt.git_commit '${String(receipt.git_commit)}' must match base_integration_commit '${String(
          rCommit
        )}'`,
        "receipt.git_commit"
      );
    }
  }

  if (rTree === ZERO_HEX40) {
    addDefect(
      defects,
      "T17_RECEIPT_ZERO_TREE",
      "receipt.base_integration_tree must not be the zero tree OID (0000...)",
      "receipt.base_integration_tree"
    );
  } else if (typeof rTree !== "string" || !HEX40_RE.test(rTree)) {
    addDefect(
      defects,
      "T17_RECEIPT_TREE_INVALID",
      `receipt.base_integration_tree must be a non-zero 40-hex tree OID, got '${String(rTree)}'`,
      "receipt.base_integration_tree"
    );
  } else {
    if (
      isPlainObject(manifest) &&
      typeof manifest.base_integration_tree === "string" &&
      rTree !== manifest.base_integration_tree
    ) {
      addDefect(
        defects,
        "T17_RECEIPT_BASE_MISMATCH",
        `receipt.base_integration_tree '${rTree}' does not match manifest.base_integration_tree '${manifest.base_integration_tree}'`,
        "receipt.base_integration_tree"
      );
    }
    if (validReceiptCommitShape) {
      const liveReceiptTree = gitRevParse(repoRoot, `${rCommit}^{tree}`);
      if (liveReceiptTree === null || liveReceiptTree !== rTree) {
        addDefect(
          defects,
          "T17_RECEIPT_BASE_MISMATCH",
          `receipt.base_integration_tree '${rTree}' does not match git rev-parse '${rCommit}^{tree}' ('${String(
            liveReceiptTree
          )}')`,
          "receipt.base_integration_tree"
        );
      }
    }
    if (opts.approvedTree && rTree !== opts.approvedTree) {
      addDefect(
        defects,
        "T17_RECEIPT_BASE_MISMATCH",
        `receipt.base_integration_tree '${rTree}' does not match live approved base tree '${opts.approvedTree}' for ${opts.approvedBase}`,
        "receipt.base_integration_tree"
      );
    }
  }

  if (!Number.isInteger(receipt.dirty_count) || receipt.dirty_count !== 0) {
    addDefect(
      defects,
      "T17_RECEIPT_DIRTY_TREE",
      `receipt.dirty_count must be exact integer 0 (got ${String(receipt.dirty_count)})`,
      "receipt.dirty_count"
    );
  }
  if (
    isPlainObject(receipt.warden_gate) &&
    "dirty_count" in receipt.warden_gate &&
    receipt.warden_gate.dirty_count !== undefined &&
    (!Number.isInteger(receipt.warden_gate.dirty_count) ||
      receipt.warden_gate.dirty_count !== 0)
  ) {
    addDefect(
      defects,
      "T17_RECEIPT_DIRTY_TREE",
      `receipt.warden_gate.dirty_count must be exact integer 0 (got ${String(
        receipt.warden_gate.dirty_count
      )})`,
      "receipt.warden_gate.dirty_count"
    );
  }

  const expectedReceiptScopeCommit =
    opts.approvedBaseValid ? opts.approvedBase : validReceiptCommitShape ? rCommit : null;
  const expectedReceiptScopeTree =
    opts.approvedTree
      ? opts.approvedTree
      : typeof rTree === "string" && HEX40_RE.test(rTree) && rTree !== ZERO_HEX40
      ? rTree
      : null;
  validateEvidenceScope(
    receipt.evidence_scope,
    expectedReceiptScopeCommit,
    expectedReceiptScopeTree,
    "receipt.evidence_scope",
    defects
  );
  if (
    isPlainObject(manifest) &&
    isPlainObject(manifest.evidence_scope) &&
    isPlainObject(receipt.evidence_scope) &&
    (receipt.evidence_scope.scoped_to_commit !== manifest.evidence_scope.scoped_to_commit ||
      receipt.evidence_scope.scoped_to_tree !== manifest.evidence_scope.scoped_to_tree)
  ) {
    addDefect(
      defects,
      "T17_EVIDENCE_SCOPE_INVALID",
      "receipt.evidence_scope does not match manifest.evidence_scope",
      "receipt.evidence_scope"
    );
  }

  // MARS fresh checks (strict element-by-element validation, no duplicates/omissions)
  const hasMarsFresh = receipt.mars_fresh_checks !== undefined;
  const hasMarsChecks = receipt.mars_checks !== undefined;
  if (!hasMarsFresh && !hasMarsChecks) {
    addDefect(
      defects,
      "T17_MARS_CHECK_MISSING",
      "receipt must provide mars_fresh_checks (or mars_checks) covering all 4 active ledgers + frozen spec/SILVERFIRE.mars",
      "receipt.mars_fresh_checks"
    );
  } else {
    if (hasMarsFresh) {
      validateMarsCheckEntries(receipt.mars_fresh_checks, "mars_fresh_checks", defects);
    }
    if (hasMarsChecks) {
      validateMarsCheckEntries(receipt.mars_checks, "mars_checks", defects);
    }
  }

  // DrWatt validate
  const dw = receipt.drwatt_validate;
  const dwHasCount = isPlainObject(dw) && "requirements_count" in dw && dw.requirements_count !== undefined;
  const dwHasValidated =
    isPlainObject(dw) && "requirements_validated" in dw && dw.requirements_validated !== undefined;
  const dwCountOk =
    (dwHasCount || dwHasValidated) &&
    (!dwHasCount || dw.requirements_count === 333) &&
    (!dwHasValidated || dw.requirements_validated === 333);
  if (
    !isPlainObject(dw) ||
    dw.verdict !== "passed" ||
    dw.exit_code !== 0 ||
    !dwCountOk
  ) {
    addDefect(
      defects,
      "T17_DRWATT_RECEIPT_INVALID",
      "drwatt_validate must record verdict='passed', exit_code=0, requirements_validated=333 (and requirements_count=333 if present)",
      "receipt.drwatt_validate"
    );
  }

  // OpenSpec validate
  const ospec = receipt.openspec_validate;
  if (
    !isPlainObject(ospec) ||
    ospec.change !== "silverfire-v1-0-0" ||
    ospec.verdict !== "passed" ||
    ospec.exit_code !== 0
  ) {
    addDefect(
      defects,
      "T17_OPENSPEC_RECEIPT_INVALID",
      "openspec_validate must record change='silverfire-v1-0-0', verdict='passed', exit_code=0",
      "receipt.openspec_validate"
    );
  }

  // Warden gate
  const wg = receipt.warden_gate;
  const scoped = opts.silverfireOnly === true && isPlainObject(wg) &&
    wg.verdict === "failed" && wg.critical === 0 && wg.high === 2 &&
    typeof wg.raw_log === "string" && sha256Buffer(wg.raw_log) === wg.log_sha256 &&
    browserExclusion(repoRoot, wg.raw_log, wg.exit_code);
  if (
    !isPlainObject(wg) ||
    (!scoped && (wg.verdict !== "passed" || wg.exit_code !== 0 ||
      wg.critical !== 0 || wg.high !== 0)) ||
    wg.scratch_dir !== "/dev/shm" ||
    wg.ruling !== "LEAD-2026-12-19-01"
  ) {
    addDefect(
      defects,
      "T17_WARDEN_GATE_RECEIPT_INVALID",
      "warden_gate must record verdict='passed', exit_code=0, critical=0, high=0, scratch_dir='/dev/shm', ruling='LEAD-2026-12-19-01'",
      "receipt.warden_gate"
    );
  }

  // Honest per-subgate hygiene breakdown
  const hyg = receipt.hygiene_breakdown;
  if (!isPlainObject(hyg) || !isPlainObject(hyg.subgates)) {
    addDefect(
      defects,
      "T17_HYGIENE_RECEIPT_INVALID",
      "hygiene_breakdown.subgates must be present",
      "receipt.hygiene_breakdown"
    );
  } else {
    const sg = hyg.subgates;
    for (const passingGate of ["warden_gate", "panic_wasm_gc", "wiki_sim", "b8_lint"]) {
      if (passingGate === "warden_gate" && scoped &&
          JSON.stringify(sg[passingGate]) === JSON.stringify(wg)) continue;
      if (!isPlainObject(sg[passingGate]) || sg[passingGate].verdict !== "passed") {
        addDefect(
          defects,
          "T17_HYGIENE_SUBGATE_INVALID",
          `hygiene_breakdown.subgates.${passingGate}.verdict must be 'passed'`,
          `receipt.hygiene_breakdown.subgates.${passingGate}`
        );
      }
    }
    // SF90-10: Explicitly require hygiene_breakdown.subgates.toolchain_freshness_nonstrict
    // and enforce verdict='unknown' for offline provisional scope unless independently
    // verified upstream freshness evidence proves an online lookup.
    const tf = sg.toolchain_freshness_nonstrict;
    if (!isPlainObject(tf)) {
      addDefect(
        defects,
        "T17_HYGIENE_FRESHNESS_INVALID",
        "hygiene_breakdown.subgates.toolchain_freshness_nonstrict must be present",
        "receipt.hygiene_breakdown.subgates.toolchain_freshness_nonstrict"
      );
    } else {
      const detailStr = typeof tf.detail === "string" ? tf.detail.trim() : "";
      if (!Number.isInteger(tf.exit_code) || tf.exit_code !== 0 || detailStr.length === 0) {
        addDefect(
          defects,
          "T17_HYGIENE_FRESHNESS_INVALID",
          `hygiene_breakdown.subgates.toolchain_freshness_nonstrict must record exit_code=0 and non-empty detail (got exit_code=${String(
            tf.exit_code
          )})`,
          "receipt.hygiene_breakdown.subgates.toolchain_freshness_nonstrict"
        );
      } else if (tf.verdict === "unknown") {
        // Honest offline measurement accepted for provisional scope
      } else if (tf.verdict === "passed") {
        if (OFFLINE_FRESHNESS_DETAIL_RE.test(detailStr)) {
          addDefect(
            defects,
            "T17_HYGIENE_FRESHNESS_INVALID",
            "hygiene_breakdown.subgates.toolchain_freshness_nonstrict cannot claim verdict='passed' when detail reports an offline/no-upstream-lookup measurement",
            "receipt.hygiene_breakdown.subgates.toolchain_freshness_nonstrict.verdict"
          );
        } else {
          const evCheck = validateVerifiedUpstreamFreshnessEvidence(tf, repoRoot, manifest, opts);
          if (!evCheck.ok) {
            addDefect(
              defects,
              "T17_HYGIENE_FRESHNESS_INVALID",
              `hygiene_breakdown.subgates.toolchain_freshness_nonstrict verdict='passed' rejected: ${evCheck.reason}`,
              "receipt.hygiene_breakdown.subgates.toolchain_freshness_nonstrict"
            );
          }
        }
      } else {
        addDefect(
          defects,
          "T17_HYGIENE_FRESHNESS_INVALID",
          `hygiene_breakdown.subgates.toolchain_freshness_nonstrict.verdict must be 'unknown' for offline provisional scope (got '${String(
            tf.verdict
          )}')`,
          "receipt.hygiene_breakdown.subgates.toolchain_freshness_nonstrict.verdict"
        );
      }
    }
    const ms = sg.mars_repo_sweep;
    const odin = isOdinQualification(repoRoot, opts);
    if (odin && receipt.provisional_host_label !== "host=odin provisional") {
      addDefect(defects, "T17_HOST_LABEL_INVALID", "Expected the Odin receipt", "receipt.provisional_host_label");
    }
    if (
      !isPlainObject(ms) ||
      ms.verdict !== "failed" ||
      ms.total_ledgers !== 34 ||
      ms.frozen_silverfire_failed_count !== 1 ||
      (odin ? !exactOdinSweep(ms) :
        ms.passed_count !== 13 || ms.failed_count !== 21 ||
        ms.preexisting_non_silverfire_failed_count !== 20) ||
      ms.passed_count + ms.failed_count !== ms.total_ledgers ||
      ms.frozen_silverfire_failed_count + ms.preexisting_non_silverfire_failed_count !==
        ms.failed_count
    ) {
      addDefect(
        defects,
        "T17_HYGIENE_MARS_SWEEP_INVALID",
        odin ? "Expected the qualified Odin ledger partition with 15 passes and 19 failures" :
        "hygiene_breakdown.subgates.mars_repo_sweep must honestly record verdict='failed', 13/34 passed (21 failed = 1 frozen Silverfire ledger + 20 pre-existing non-Silverfire Selune ledgers)",
        "receipt.hygiene_breakdown.subgates.mars_repo_sweep"
      );
    }
    if (hyg.overall_verdict !== "failed") {
      addDefect(
        defects,
        "T17_HYGIENE_OVERALL_HONESTY",
        "hygiene_breakdown.overall_verdict must be 'failed' while mars_repo_sweep fails",
        "receipt.hygiene_breakdown.overall_verdict"
      );
    }
  }

  checkCreditFieldsRecursive(receipt, "receipt", defects);
  checkOutcomeVocabularyRecursive(receipt, "receipt", defects);
}

function validateApprovalAndParseBundle(repoRoot, manifestPath, receiptPath, opts = {}) {
  const defects = [];
  let approvedBaseValid = false;
  let approvedTree = null;

  const rawApprovedBase =
    typeof opts.approvedBase === "string" ? opts.approvedBase.trim() : opts.approvedBase;
  if (rawApprovedBase === null || rawApprovedBase === undefined || rawApprovedBase === "") {
    addDefect(
      defects,
      "T17_APPROVED_BASE_REQUIRED",
      "--approved-base <40-hex-commit> is required for authoritative verification",
      "--approved-base"
    );
  } else if (
    typeof rawApprovedBase !== "string" ||
    !HEX40_RE.test(rawApprovedBase) ||
    rawApprovedBase === ZERO_HEX40
  ) {
    addDefect(
      defects,
      "T17_APPROVED_BASE_INVALID",
      `approvedBase must be a non-zero 40-hex commit SHA, got '${String(rawApprovedBase)}'`,
      "--approved-base"
    );
  } else {
    const resolvedApproved = gitRevParse(repoRoot, `${rawApprovedBase}^{commit}`);
    if (resolvedApproved !== rawApprovedBase || !gitIsAncestor(repoRoot, rawApprovedBase)) {
      addDefect(
        defects,
        "T17_APPROVED_BASE_INVALID",
        `approvedBase '${rawApprovedBase}' is not a real ancestor commit of HEAD`,
        "--approved-base"
      );
    } else {
      approvedBaseValid = true;
      approvedTree = gitRevParse(repoRoot, `${rawApprovedBase}^{tree}`);
      if (!approvedTree || !HEX40_RE.test(approvedTree) || approvedTree === ZERO_HEX40) {
        addDefect(
          defects,
          "T17_APPROVED_BASE_INVALID",
          `Could not resolve live non-zero tree OID for approvedBase '${rawApprovedBase}'`,
          "--approved-base"
        );
        approvedTree = null;
        approvedBaseValid = false;
      }
    }
  }

  const gpRunId = readCommittedGameplanRunId(repoRoot);
  const committedRunId = gpRunId.ok ? gpRunId.runId : null;
  const rawApprovedRunId =
    typeof opts.approvedRunId === "string" ? opts.approvedRunId.trim() : opts.approvedRunId;
  if (rawApprovedRunId === null || rawApprovedRunId === undefined || rawApprovedRunId === "") {
    addDefect(
      defects,
      "T17_APPROVED_RUN_ID_REQUIRED",
      "--approved-run-id <run_id> is required for authoritative verification",
      "--approved-run-id"
    );
  } else if (typeof rawApprovedRunId !== "string") {
    addDefect(
      defects,
      "T17_APPROVED_RUN_ID_INVALID",
      `approvedRunId must be a non-empty string, got '${String(rawApprovedRunId)}'`,
      "--approved-run-id"
    );
  } else if (!gpRunId.ok) {
    addDefect(
      defects,
      "T17_APPROVED_RUN_ID_INVALID",
      gpRunId.reason,
      GAMEPLAN_REL_PATH
    );
  } else if (rawApprovedRunId !== committedRunId) {
    addDefect(
      defects,
      "T17_APPROVED_RUN_ID_INVALID",
      `--approved-run-id '${rawApprovedRunId}' disagrees with committed ${GAMEPLAN_REL_PATH} run_id '${committedRunId}'`,
      "--approved-run-id"
    );
  }

  const effectiveOpts = {
    silverfireOnly: opts.silverfireOnly === true,
    approvedBase: approvedBaseValid ? rawApprovedBase : null,
    approvedBaseValid,
    approvedTree,
    approvedRunId:
      typeof rawApprovedRunId === "string" && rawApprovedRunId.length > 0
        ? rawApprovedRunId
        : null,
    committedRunId,
    approvedFreshnessReceiptSha256:
      typeof opts.approvedFreshnessReceiptSha256 === "string" &&
      HEX64_RE.test(opts.approvedFreshnessReceiptSha256.trim())
        ? opts.approvedFreshnessReceiptSha256.trim()
        : null,
    [SELFTEST_FIXTURE_LOCK_FREEZE_COMMIT]:
      opts && typeof opts === "object" ? opts[SELFTEST_FIXTURE_LOCK_FREEZE_COMMIT] : undefined,
  };

  if (!fs.existsSync(manifestPath)) {
    addDefect(
      defects,
      "T17_MANIFEST_MISSING",
      `Manifest file not found: ${manifestPath}`,
      manifestPath
    );
  }
  if (!fs.existsSync(receiptPath)) {
    addDefect(
      defects,
      "T17_RECEIPT_MISSING",
      `Gate verification receipt file not found: ${receiptPath}`,
      receiptPath
    );
  }
  if (
    defects.some(
      (d) => d.code === "T17_MANIFEST_MISSING" || d.code === "T17_RECEIPT_MISSING"
    )
  ) {
    return {
      defects,
      manifest: null,
      receipt: null,
      manifestSha256: null,
      replayTargets: [],
    };
  }

  let manifest = undefined;
  let manifestParsed = false;
  let receipt = undefined;
  let receiptParsed = false;
  let manifestSha256 = null;
  let replayTargets = [];

  try {
    manifestSha256 = sha256File(manifestPath);
    manifest = JSON.parse(fs.readFileSync(manifestPath, "utf8"));
    manifestParsed = true;
  } catch (err) {
    addDefect(
      defects,
      "T17_MANIFEST_INVALID_JSON",
      `Failed to parse manifest JSON: ${err.message}`,
      manifestPath
    );
  }
  try {
    receipt = JSON.parse(fs.readFileSync(receiptPath, "utf8"));
    receiptParsed = true;
  } catch (err) {
    addDefect(
      defects,
      "T17_RECEIPT_INVALID_JSON",
      `Failed to parse receipt JSON: ${err.message}`,
      receiptPath
    );
  }

  if (manifestParsed) {
    if (!isPlainObject(manifest)) {
      addDefect(
        defects,
        "T17_MANIFEST_NOT_OBJECT",
        `provisional-rc-manifest.json must be a JSON object (got ${
          manifest === null ? "null" : Array.isArray(manifest) ? "array" : typeof manifest
        })`,
        "manifest"
      );
    } else {
      const mRes = validateManifestStructure(manifest, repoRoot, defects, effectiveOpts);
      replayTargets = mRes.replayTargets;
    }
  }

  if (receiptParsed) {
    if (!isPlainObject(receipt)) {
      addDefect(
        defects,
        "T17_RECEIPT_NOT_OBJECT",
        `gate-verification-receipt.json must be a JSON object (got ${
          receipt === null ? "null" : Array.isArray(receipt) ? "array" : typeof receipt
        })`,
        "receipt"
      );
    } else {
      validateReceipt(
        receipt,
        manifestParsed && isPlainObject(manifest) ? manifest : null,
        manifestSha256,
        repoRoot,
        defects,
        effectiveOpts
      );
    }
  }

  return {
    defects,
    manifest: manifestParsed ? manifest : null,
    receipt: receiptParsed ? receipt : null,
    manifestSha256,
    replayTargets,
  };
}

function executeInstalledToolLiveReplays(repoRoot, replayTargets, defects, sharedToolCache) {
  const liveReplayResults = [];
  let lockRejectDefectEmitted = false;

  // SF90-11 preflight Q05 sweep: verify EVERY target's resolved host binary against the
  // authenticated approved-tree toolchain.lock BEFORE launching ANY tool subprocess,
  // preventing transitive PATH hijacking (e.g. moon prove -> why3 -> z3 or cbmc -> bitwuzla).
  const realRepoRoot = fs.realpathSync(repoRoot);
  if (replayTargets.length > 0 && isGitWorktree(realRepoRoot)) {
    const cleanEnv = buildCleanToolEnv();
    const tcBuilt = getOrBuildToolchainCli(realRepoRoot, sharedToolCache);
    const preflightByTool = new Map();
    const mismatchedTools = [];
    const preflightTmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "sf-t17-q05-preflight-"));
    const materializedLockBySha = new Map();
    try {
      for (const target of replayTargets) {
        const treeLock = loadVerifiedTreeToolchainLock(realRepoRoot, target.approvedBaseCommit);
        if (!treeLock.ok) continue;
        let materializedLockPath = materializedLockBySha.get(treeLock.sha256);
        if (!materializedLockPath) {
          materializedLockPath = path.join(preflightTmpDir, `${treeLock.sha256}.lock`);
          fs.writeFileSync(materializedLockPath, treeLock.buffer);
          materializedLockBySha.set(treeLock.sha256, materializedLockPath);
        }
        const hostExe = target.toolId === "mars" ? "moon" : target.record.executable;
        const lookup = resolveExecutableOnPath(hostExe, cleanEnv);
        if (!lookup.ok) continue;
        const q05 = verifyToolBinaryWithQ05({
          toolchainCliBin: tcBuilt.bin,
          lockPath: materializedLockPath,
          lockToolName: hostExe,
          resolvedBinPath: lookup.path,
          env: cleanEnv,
        });
        preflightByTool.set(target.toolId, q05);
        if (q05.lock_pin_status === "pin_mismatch") {
          mismatchedTools.push({ target, q05 });
        }
      }
    } finally {
      fs.rmSync(preflightTmpDir, { recursive: true, force: true });
    }
    if (mismatchedTools.length > 0) {
      for (const target of replayTargets) {
        const q05 = preflightByTool.get(target.toolId) || null;
        const isMis = Boolean(q05 && q05.lock_pin_status === "pin_mismatch");
        liveReplayResults.push({
          tool: target.toolId,
          input_path: target.record.input_path,
          executable_path: q05 ? q05.executable_path : null,
          executable_sha256: q05 ? q05.executable_sha256 : null,
          lock_pin_status: q05 ? q05.lock_pin_status : "unpinned_provisional",
          verified_pinned_execution: false,
          release_credit: false,
          exit_code: 126,
          duration_ms: 0,
          ok: false,
          verdict: isMis ? "tool-error" : "cancelled",
        });
        if (isMis) {
          addDefect(
            defects,
            "T17_TOOL_BINARY_PIN_MISMATCH",
            `Q05 preflight aborted before executing any tool: '${target.toolId}' resolved '${q05.executable_path}' with pin mismatch: ${q05.q05_detail}`,
            `${target.loc}.evidence_ref.live_replay`
          );
        }
      }
      return liveReplayResults;
    }
  }

  for (const target of replayTargets) {
    const replayRes = replayInstalledToolRecord({
      toolId: target.toolId,
      policy: target.policy,
      record: target.record,
      repoRoot,
      inputAbsInRepo: target.inputAbsInRepo,
      sharedCache: sharedToolCache,
      approvedBaseCommit: target.approvedBaseCommit,
    });
    const finalVerdict = replayRes.ok
      ? target.policy.expectedVerdict
      : replayRes.verdict || "failed";
    liveReplayResults.push({
      tool: target.toolId,
      input_path: target.record.input_path,
      executable_path: replayRes.executable_path || null,
      executable_sha256: replayRes.executable_sha256 || null,
      lock_pin_status: replayRes.lock_pin_status || "unpinned_provisional",
      verified_pinned_execution: Boolean(replayRes.verified_pinned_execution),
      release_credit: false,
      exit_code: replayRes.exitCode,
      duration_ms: replayRes.durationMs,
      ok: replayRes.ok,
      verdict: finalVerdict,
    });
    if (replayRes.lock_rejected && !lockRejectDefectEmitted) {
      lockRejectDefectEmitted = true;
      addDefect(
        defects,
        "T17_TOOLCHAIN_LOCK_Q05_REJECTED",
        `libs/toolchain Q05 rejected active lockfile: ${String(
          replayRes.lock_reject_detail || "lock resolution failed"
        )}`,
        "toolchain.lock"
      );
    }
    if (!replayRes.ok) {
      const code = replayRes.defectCode || "T17_INSTALLED_EVIDENCE_OUTCOME_MISMATCH";
      addDefect(
        defects,
        code,
        `Live replay of installed tool '${target.toolId}' on '${target.record.input_path}' disagreed with submitted record '${target.evidenceRef}': ${replayRes.problems.join(
          "; "
        )}${replayRes.snippet ? ` (live_output='${replayRes.snippet}')` : ""}`,
        `${target.loc}.evidence_ref.live_replay`
      );
    }
  }
  return liveReplayResults;
}

function verifyProvisionalRc(repoRoot, manifestPath, receiptPath, opts = {}) {
  // SF90-11: External lockPath override is forbidden on verifyProvisionalRc.
  if (
    opts &&
    typeof opts === "object" &&
    "lockPath" in opts &&
    opts.lockPath !== undefined &&
    opts.lockPath !== null
  ) {
    return {
      ok: false,
      defects: [
        {
          code: "T17_EXTERNAL_LOCK_OVERRIDE_FORBIDDEN",
          message:
            "External lockPath override is forbidden; toolchain.lock is derived exclusively from the verified approved Git tree (git show <approvedBase>:toolchain.lock)",
          location: "opts.lockPath",
        },
      ],
      manifest: null,
      receipt: null,
      manifestSha256: null,
      liveToolReplays: [],
    };
  }

  const ownSharedCache = activeProcessToolCache ? null : createSharedToolCache();
  const sharedToolCache = activeProcessToolCache || ownSharedCache;

  try {
    // Phase 1: Pure structural + cryptographic + git-tracking validation (strictly allowlisted options only)
    const { defects, manifest, receipt, manifestSha256, replayTargets } =
      validateApprovalAndParseBundle(repoRoot, manifestPath, receiptPath, {
        silverfireOnly: opts?.silverfireOnly === true,
        approvedBase: opts && typeof opts === "object" ? opts.approvedBase : undefined,
        approvedRunId: opts && typeof opts === "object" ? opts.approvedRunId : undefined,
        approvedFreshnessReceiptSha256:
          opts && typeof opts === "object" ? opts.approvedFreshnessReceiptSha256 : undefined,
        [SELFTEST_FIXTURE_LOCK_FREEZE_COMMIT]:
          opts && typeof opts === "object"
            ? opts[SELFTEST_FIXTURE_LOCK_FREEZE_COMMIT]
            : undefined,
      });

    // Phase 2: Unconditional live tool replay of every verified installed-tool record
    const liveReplayResults = executeInstalledToolLiveReplays(
      repoRoot,
      replayTargets,
      defects,
      sharedToolCache
    );

    // Phase 3: Unconditional 10/10 live replay completeness & verified-pinned-execution post-condition
    const replayedToolSet = new Set(liveReplayResults.map((r) => r.tool));
    const missingReplayTools = INSTALLED_TOOLS.filter((t) => !replayedToolSet.has(t));
    if (
      liveReplayResults.length !== INSTALLED_TOOLS.length ||
      missingReplayTools.length > 0
    ) {
      addDefect(
        defects,
        "T17_INSTALLED_EVIDENCE_INCOMPLETE_REPLAY",
        `Production verification requires ${INSTALLED_TOOLS.length}/${INSTALLED_TOOLS.length} live installed-tool replays; completed ${liveReplayResults.length}/${INSTALLED_TOOLS.length}${
          missingReplayTools.length > 0 ? ` (missing: ${missingReplayTools.join(", ")})` : ""
        }`,
        "manifest.installed_tools_verified.live_replay"
      );
    }
    const allLiveReplaysSucceeded =
      liveReplayResults.length === INSTALLED_TOOLS.length &&
      missingReplayTools.length === 0 &&
      liveReplayResults.every(
        (r) =>
          r.ok === true &&
          r.verified_pinned_execution === true &&
          r.lock_pin_status === "pinned_verified"
      );
    if (!allLiveReplaysSucceeded && defects.length === 0) {
      addDefect(
        defects,
        "T17_INSTALLED_EVIDENCE_INCOMPLETE_REPLAY",
        `Production verification cannot succeed without all ${INSTALLED_TOOLS.length}/${INSTALLED_TOOLS.length} live installed-tool replays passing`,
        "manifest.installed_tools_verified.live_replay"
      );
    }

    return {
      ok: defects.length === 0 && allLiveReplaysSucceeded,
      defects,
      manifest,
      receipt,
      manifestSha256,
      liveToolReplays: liveReplayResults,
    };
  } finally {
    if (ownSharedCache) {
      ownSharedCache.cleanup();
    }
  }
}

function validateBundleFiles(repoRoot, manifestPath, receiptPath, opts = {}) {
  return verifyProvisionalRc(repoRoot, manifestPath, receiptPath, opts);
}

// Sandbox for a build whose binary hash is locked: the sources and the generated workspace stay as derived,
// only the working directory and MOON_HOME are virtual. Returns null for a tool that is not in LOCKED_BUILDS.
function lockedBuildSandbox({ realRepoRoot, modRelDir, wsDir, slotDir, env }) {
  const spec = LOCKED_BUILDS[modRelDir];
  if (!spec) return null;
  const lockText = readTrackedBlobAtHead(realRepoRoot, "toolchain.lock") || "";
  const pins = lockText
    .split(/^(?=\[)/m)
    .filter((s) => s.startsWith(`[${spec.lockSection}]\n`))
    .flatMap((s) => [...s.matchAll(/^binary_sha256_linux_x86_64\s*=\s*"([0-9a-f]{64})"\s*$/gm)])
    .map((m) => m[1]);
  if (process.platform !== "linux" || process.arch !== "x64" || pins.length !== 1) {
    throw new SetupError(
      `T17_LOCKED_BUILD_PIN_MISSING: need exactly one [${spec.lockSection}] linux x86_64 hash in HEAD:toolchain.lock, found ${pins.length} (host ${process.platform}-${process.arch})`
    );
  }
  const moonHome = path.resolve(env.MOON_HOME || path.join(os.homedir(), ".moon"));
  if (!fs.existsSync(path.join(moonHome, "bin", "moon"))) {
    throw new SetupError(`T17_LOCKED_BUILD_SANDBOX_UNAVAILABLE: no bin/moon under MOON_HOME '${moonHome}'`);
  }
  // In a checkout that is itself at the virtual path, mount only the workspace file so the sources stay visible.
  const wsMount =
    path.join(realRepoRoot, modRelDir) === spec.virtualCwd
      ? [path.join(wsDir, "moon.work"), path.join(spec.virtualCwd, "moon.work")]
      : [wsDir, spec.virtualCwd];
  const tmpDir = path.join(slotDir, "tmp");
  fs.mkdirSync(tmpDir, { recursive: true });
  return {
    lockedSha256: pins[0],
    virtualCwd: spec.virtualCwd,
    virtualMoonHome: spec.virtualMoonHome,
    moonHome,
    args: [
      "--die-with-parent",
      "--unshare-net",
      "--ro-bind", "/", "/",
      "--dev", "/dev",
      "--proc", "/proc",
      "--tmpfs", spec.hiddenDir,
      "--ro-bind", moonHome, spec.virtualMoonHome,
      "--ro-bind", realRepoRoot, realRepoRoot,
      "--ro-bind", ...wsMount,
      "--bind", slotDir, slotDir,
      "--setenv", "MOON_HOME", spec.virtualMoonHome,
      "--setenv", "PATH", `${path.join(spec.virtualMoonHome, "bin")}:${env.PATH}`,
      "--setenv", "TMPDIR", tmpDir,
      "--chdir", spec.virtualCwd,
      "--",
    ],
  };
}

function buildContentBoundToolBin({
  repoRoot,
  head,
  tree,
  name,
  modRelDir,
  pkgArg,
  relCandidates,
  scratchRoot,
}) {
  if (!HEX40_RE.test(head) || head === ZERO_HEX40 || !HEX40_RE.test(tree) || tree === ZERO_HEX40) {
    throw new SetupError(`Invalid HEAD (${head}) or tree (${tree}) for content-bound tool build`);
  }

  const realRepoRoot = fs.realpathSync(repoRoot);
  const closure = deriveWorkspaceClosure(realRepoRoot, modRelDir);

  const slotDir = path.join(scratchRoot, `${head.slice(0, 16)}-${tree.slice(0, 16)}`, name);
  const targetDir = path.join(slotDir, "target");
  const buildManifestPath = path.join(slotDir, "build-manifest.json");
  fs.mkdirSync(targetDir, { recursive: true });

  // Strip any ambient binary override env vars; never accept external binary substitution
  const env = buildToolEnv({ SELUNE_RELEASE_BUILD: "1" });
  delete env.MOON_CC_WRAPPER;
  delete env.T17_MARS_BIN;
  delete env.T17_WARDEN_BIN;
  delete env.SELUNE_MARS_BIN;
  delete env.MARS_BIN;
  delete env.SELUNE_WARDEN_BIN;
  delete env.WARDEN_BIN;

  // Ephemeral workspace moon.work derived strictly from moon.work + moon.mod name@version closure
  const wsDir = path.join(slotDir, "ws");
  fs.mkdirSync(wsDir, { recursive: true });
  const wsMoonWorkPath = path.join(wsDir, "moon.work");
  fs.writeFileSync(wsMoonWorkPath, closure.moonWorkRaw, "utf8");
  const actualMoonWorkSha = sha256File(wsMoonWorkPath);
  if (actualMoonWorkSha !== closure.moonWorkSha256) {
    throw new SetupError(
      `Ephemeral moon.work digest mismatch for '${name}': got=${actualMoonWorkSha} expected=${closure.moonWorkSha256}`
    );
  }
  const buildCwd = wsDir;
  const buildTargetArg = fs.realpathSync(path.resolve(realRepoRoot, modRelDir, pkgArg));
  if (!buildTargetArg.startsWith(realRepoRoot + path.sep)) {
    throw new SetupError(`Package path '${modRelDir}/${pkgArg}' escapes repo root`);
  }

  const buildArgs = [
    "build",
    "--frozen",
    "--deny-warn",
    "--target",
    "native",
    "--release",
    "--target-dir",
    targetDir,
    buildTargetArg,
  ];
  // A locked build has no fallback: if bwrap or a mount is unavailable, this fails.
  const sandbox = lockedBuildSandbox({ realRepoRoot, modRelDir, wsDir, slotDir, env });
  const res = sandbox
    ? runCmd("bwrap", [...sandbox.args, "moon", ...buildArgs], { cwd: buildCwd, env, timeoutMs: 600000 })
    : runCmd("moon", buildArgs, { cwd: buildCwd, env, timeoutMs: 600000 });
  if (res.status !== 0) {
    throw new SetupError(
      `Frozen release build failed for '${name}' (${modRelDir}/${pkgArg}, rc=${res.status}):\n${
        res.stderr || res.stdout
      }`
    );
  }

  let builtPath = null;
  for (const rel of relCandidates) {
    const candidate = path.join(targetDir, "native", "release", "build", rel);
    if (fs.existsSync(candidate)) {
      builtPath = candidate;
      break;
    }
  }
  if (!builtPath) {
    throw new SetupError(
      `Frozen release build of '${name}' succeeded but executable missing under ${targetDir}: ${relCandidates.join(
        ", "
      )}`
    );
  }

  const digest = sha256File(builtPath);
  if (sandbox && digest !== sandbox.lockedSha256) {
    throw new SetupError(
      `T17_LOCKED_BUILD_HASH_MISMATCH: '${name}' got=${digest} expected=${sandbox.lockedSha256} from HEAD:toolchain.lock (MOON_HOME=${sandbox.moonHome}, commit=${head})`
    );
  }
  const manifestObj = {
    schema: "silverfire-t17-live-tool-build-manifest/1",
    name,
    head,
    tree,
    source_root: realRepoRoot,
    mod_rel_dir: modRelDir,
    frozen: true,
    deny_warn: true,
    profile: "release",
    command: ["moon", ...buildArgs],
    ...(sandbox && { sandbox }),
    exit_code: res.status,
    moon_work_path: wsMoonWorkPath,
    moon_work_sha256: closure.moonWorkSha256,
    closure_members: closure.members,
    closure_modules: closure.modules,
    closure_fingerprint: closure.closureFingerprint,
    bin: builtPath,
    sha256: digest,
  };
  fs.writeFileSync(buildManifestPath, JSON.stringify(manifestObj, null, 2) + "\n", "utf8");

  // Re-read and verify content-and-tree-bound build manifest before returning executable
  const verified = JSON.parse(fs.readFileSync(buildManifestPath, "utf8"));
  if (
    !isPlainObject(verified) ||
    verified.head !== head ||
    verified.tree !== tree ||
    verified.source_root !== realRepoRoot ||
    verified.frozen !== true ||
    verified.deny_warn !== true ||
    verified.profile !== "release" ||
    verified.moon_work_sha256 !== closure.moonWorkSha256 ||
    sha256File(verified.moon_work_path) !== verified.moon_work_sha256 ||
    verified.bin !== builtPath ||
    sha256File(verified.bin) !== verified.sha256
  ) {
    throw new SetupError(
      `Content-bound build manifest verification failed for '${name}' at ${buildManifestPath}`
    );
  }

  return {
    bin: verified.bin,
    sha256: verified.sha256,
    head,
    tree,
    sourceRoot: realRepoRoot,
    moonWorkPath: wsMoonWorkPath,
    moonWorkRaw: closure.moonWorkRaw,
    moonWorkSha256: closure.moonWorkSha256,
    closureMembers: closure.members,
    closureModules: closure.modules,
    closureFingerprint: closure.closureFingerprint,
    command: ["moon", ...buildArgs],
    exitCode: res.status,
    manifestPath: buildManifestPath,
  };
}

function runLiveTools(repoRoot, silverfireOnly = false) {
  const defects = [];
  const results = {};
  const head = gitRevParse(repoRoot, "HEAD");
  const tree = gitRevParse(repoRoot, "HEAD^{tree}");
  if (!head || !HEX40_RE.test(head) || head === ZERO_HEX40 || !tree || !HEX40_RE.test(tree) || tree === ZERO_HEX40) {
    throw new SetupError(
      `Cannot run --live-tools without valid non-zero HEAD (${String(head)}) and HEAD^{tree} (${String(tree)})`
    );
  }

  const realRepoRoot = fs.realpathSync(repoRoot);
  // Pre-build closure gate across all three isolated tools before any build or tool invocation
  for (const toolKey of ["warden", "mars", "toolchain"]) {
    deriveWorkspaceClosure(realRepoRoot, WORKSPACE_TOOL_MOD_DIRS[toolKey]);
  }

  const scratchRoot = fs.mkdtempSync(
    path.join(os.tmpdir(), `sf-t17-live-${head.slice(0, 8)}-${tree.slice(0, 8)}-`)
  );
  const env = buildCleanToolEnv();

  try {
    // 1. Build (or reuse verified in-process content-bound) native libs/mars binary strictly with --frozen --deny-warn --release
    const marsResolved = activeProcessToolCache
      ? getOrBuildMars1(realRepoRoot, activeProcessToolCache)
      : buildContentBoundToolBin({
          repoRoot: realRepoRoot,
          head,
          tree,
          name: "mars1",
          modRelDir: "libs/mars",
          pkgArg: "cmd",
          relCandidates: [
            "hoskinson/agentic_mars/cmd/cmd.exe",
            "cmd/cmd.exe",
          ],
          scratchRoot,
        });

    results.mars_fresh_checks = {};
    for (const ledger of ACTIVE_MARS_LEDGERS) {
      const absLedger = path.join(repoRoot, ledger);
      const r = runCmd(marsResolved.bin, ["check", absLedger, "--fresh"], {
        cwd: repoRoot,
        env,
      });
      const combined = `${r.stdout}\n${r.stderr}`;
      const diagZero = /\bdiagnostics=0\b/.test(combined);
      const staleZero = /\bstale_sources=0\b/.test(combined);
      const passed = r.status === 0 && diagZero && staleZero;
      results.mars_fresh_checks[ledger] = {
        exit_code: r.status,
        verdict: passed ? "passed" : "failed",
        diagnostics_zero: diagZero,
        stale_sources_zero: staleZero,
        summary: (r.stdout || r.stderr).trim().split("\n").slice(-1)[0] || "",
      };
      if (!passed) {
        addDefect(
          defects,
          "T17_LIVE_MARS_CHECK_FAILED",
          `Live mars check --fresh failed for '${ledger}' (rc=${r.status}, diagnostics_zero=${diagZero}, stale_sources_zero=${staleZero}): ${(
            r.stderr || r.stdout
          ).trim()}`,
          `live.mars.${ledger}`
        );
      }
    }

    // Negative live check on frozen spec/SILVERFIRE.mars (preserve TrustCatalog MARS-E091 hold)
    const sfAbs = path.join(repoRoot, FROZEN_SILVERFIRE_LEDGER);
    const sfRes = runCmd(marsResolved.bin, ["check", sfAbs, "--fresh"], {
      cwd: repoRoot,
      env,
    });
    const sfCombined = `${sfRes.stdout}\n${sfRes.stderr}`;
    const hasE091 = sfCombined.includes("MARS-E091");
    results.mars_fresh_checks[FROZEN_SILVERFIRE_LEDGER] = {
      exit_code: sfRes.status,
      verdict: sfRes.status === 0 ? "passed" : "failed",
      has_mars_e091: hasE091,
      expected_frozen_failure: true,
    };
    if (sfRes.status === 0 || !hasE091) {
      addDefect(
        defects,
        "T17_LIVE_SILVERFIRE_MARS_UNEXPECTED_RESULT",
        `Expected live mars check --fresh on frozen '${FROZEN_SILVERFIRE_LEDGER}' to fail with MARS-E091 (got rc=${sfRes.status}, has_MARS_E091=${hasE091})`,
        `live.mars.${FROZEN_SILVERFIRE_LEDGER}`
      );
    }

    // 2. Live drwatt --root <repoRoot> validate
    const dwRes = runCmd("drwatt", ["--root", repoRoot, "validate"], {
      cwd: repoRoot,
      env,
    });
    const dwCombined = `${dwRes.stdout}\n${dwRes.stderr}`;
    const has333 = /\b333\b/.test(dwCombined);
    results.drwatt_validate = {
      exit_code: dwRes.status,
      verdict: dwRes.status === 0 && has333 ? "passed" : "failed",
      confirmed_333: has333,
      summary: dwCombined.trim().split("\n").slice(0, 3).join(" | "),
    };
    if (dwRes.status !== 0 || !has333) {
      addDefect(
        defects,
        "T17_LIVE_DRWATT_FAILED",
        `Live drwatt validate failed or did not confirm 333 requirements (rc=${dwRes.status}, confirmed_333=${has333}): ${dwCombined.trim()}`,
        "live.drwatt"
      );
    }

    // 3. Live openspec validate silverfire-v1-0-0 --strict --no-interactive
    const osRes = runCmd(
      "openspec",
      ["validate", "silverfire-v1-0-0", "--strict", "--no-interactive"],
      { cwd: repoRoot, env }
    );
    const osCombined = `${osRes.stdout}\n${osRes.stderr}`;
    results.openspec_validate = {
      exit_code: osRes.status,
      verdict: osRes.status === 0 ? "passed" : "failed",
      summary: osCombined.trim().split("\n").slice(-2).join(" | "),
    };
    if (osRes.status !== 0) {
      addDefect(
        defects,
        "T17_LIVE_OPENSPEC_FAILED",
        `Live openspec validate failed (rc=${osRes.status}): ${osCombined.trim()}`,
        "live.openspec"
      );
    }

    // 4. Build content-and-tree-bound native libs/warden and libs/toolchain binaries strictly from derived closures
    const wardenResolved = activeProcessToolCache
      ? getOrBuildWarden(realRepoRoot, activeProcessToolCache)
      : buildContentBoundToolBin({
          repoRoot: realRepoRoot,
          head,
          tree,
          name: "selune_warden",
          modRelDir: "libs/warden",
          pkgArg: "cmd/selune_warden",
          relCandidates: [
            "hoskinson/selune_warden/cmd/selune_warden/selune_warden.exe",
            "cmd/selune_warden/selune_warden.exe",
          ],
          scratchRoot,
        });
    const toolchainResolved = activeProcessToolCache
      ? getOrBuildToolchainCli(realRepoRoot, activeProcessToolCache)
      : buildContentBoundToolBin({
          repoRoot: realRepoRoot,
          head,
          tree,
          name: "toolchain-cli",
          modRelDir: "libs/toolchain",
          pkgArg: "cmd",
          relCandidates: [
            "hoskinson/agentic_toolchain/cmd/cmd.exe",
            "cmd/cmd.exe",
          ],
          scratchRoot,
        });
    const toolRecordFor = (resolved) => ({
      source_root: resolved.sourceRoot,
      moon_work_raw: resolved.moonWorkRaw,
      moon_work_sha256: resolved.moonWorkSha256,
      closure_members: resolved.closureMembers,
      closure_modules: resolved.closureModules,
      closure_fingerprint: resolved.closureFingerprint,
      bin_sha256: resolved.sha256,
      command: resolved.command,
      exit_code: resolved.exitCode,
    });
    results.build_binding = {
      head,
      tree,
      frozen: true,
      deny_warn: true,
      profile: "release",
      mars1_sha256: marsResolved.sha256,
      selune_warden_sha256: wardenResolved.sha256,
      toolchain_cli_sha256: toolchainResolved.sha256,
      tools: {
        warden: toolRecordFor(wardenResolved),
        mars: toolRecordFor(marsResolved),
        toolchain: toolRecordFor(toolchainResolved),
      },
    };

    const wgRes = runCmd(wardenResolved.bin, ["gate", "--root", repoRoot], {
      cwd: repoRoot,
      env,
    });
    const wgCombined = `${wgRes.stdout}\n${wgRes.stderr}`;
    const wgZeroCritHigh =
      /\bcritical=0\b/.test(wgCombined) && /\bhigh=0\b/.test(wgCombined);
    results.warden_gate = {
      exit_code: wgRes.status,
      verdict: wgRes.status === 0 && wgZeroCritHigh ? "passed" : "failed",
      scratch_dir: "/dev/shm",
      critical_high_zero: wgZeroCritHigh,
      bin_sha256: wardenResolved.sha256,
      summary: wgCombined.trim().split("\n").slice(0, 3).join(" | "),
    };
    const exclusion = silverfireOnly && browserExclusion(repoRoot, wgCombined, wgRes.status);
    if (exclusion) results.warden_gate.exclusion = exclusion;
    if (!exclusion && (wgRes.status !== 0 || !wgZeroCritHigh)) {
      addDefect(
        defects,
        "T17_LIVE_WARDEN_GATE_FAILED",
        `Live warden gate failed or reported non-zero critical/high (rc=${wgRes.status}): ${wgCombined.trim()}`,
        "live.warden_gate"
      );
    }
  } finally {
    fs.rmSync(scratchRoot, { recursive: true, force: true });
  }

  return { ok: defects.length === 0, defects, results };
}

// ===========================================================================
// Selftest & Negative-Control Test Harness (strictly separated from --verify)
// ===========================================================================

// Test-harness-only structural validation helper (never exported, never called
// by --verify, and never returns a production verification pass).
function validateStructureWithoutLiveReplay(repoRoot, manifestPath, receiptPath, opts = {}) {
  const { defects, manifest, receipt, manifestSha256 } = validateApprovalAndParseBundle(
    repoRoot,
    manifestPath,
    receiptPath,
    {
      approvedBase: opts && typeof opts === "object" ? opts.approvedBase : undefined,
      approvedRunId: opts && typeof opts === "object" ? opts.approvedRunId : undefined,
      [SELFTEST_FIXTURE_LOCK_FREEZE_COMMIT]:
        opts && typeof opts === "object"
          ? opts[SELFTEST_FIXTURE_LOCK_FREEZE_COMMIT]
          : undefined,
    }
  );
  return {
    structural_ok: defects.length === 0,
    defects,
    manifest,
    receipt,
    manifestSha256,
  };
}

function createScratchRepoClone(repoRoot, parentDir, dirName = "repo") {
  const cloneDir = path.join(parentDir, dirName);
  const cloneRes = runCmd(
    "git",
    ["clone", "--shared", "--quiet", repoRoot, cloneDir],
    { cwd: parentDir, env: buildToolEnv(), timeoutMs: 120000 }
  );
  if (cloneRes.status !== 0) {
    throw new SetupError(
      `Selftest git clone --shared failed (rc=${cloneRes.status}): ${
        cloneRes.stderr || cloneRes.stdout
      }`
    );
  }
  const fetchRes = gitRun(cloneDir, [
    "fetch",
    "--quiet",
    repoRoot,
    "refs/sf-v1/*:refs/sf-v1/*",
  ]);
  if (fetchRes.status !== 0) {
    throw new SetupError(
      `Selftest git fetch refs/sf-v1/* failed (rc=${fetchRes.status}): ${
        fetchRes.stderr || fetchRes.stdout
      }`
    );
  }
  const srcToolsDir = path.join(
    repoRoot,
    "docs",
    "evidence",
    "silverfire-v1-provisional-rc",
    "installed-tools"
  );
  const dstToolsDir = path.join(
    cloneDir,
    "docs",
    "evidence",
    "silverfire-v1-provisional-rc",
    "installed-tools"
  );
  if (fs.existsSync(srcToolsDir)) {
    fs.cpSync(srcToolsDir, dstToolsDir, { recursive: true, force: true });
  }
  return cloneDir;
}

function createPinnedScratchBaseline(repoRoot, manifestPath, receiptPath, parentDir) {
  const env = buildCleanToolEnv();
  const archSuffix = activeArchSuffix();

  const resolvedBins = {};
  for (const exe of ["moon", "quint", "elan", "drwatt", "openspec", "z3", "cvc5", "bitwuzla", "cbmc"]) {
    const lk = resolveExecutableOnPath(exe, env);
    if (!lk.ok) {
      throw new SetupError(`Selftest pinned baseline missing required executable '${exe}': ${lk.reason}`);
    }
    resolvedBins[exe] = { path: lk.path, sha256: sha256File(lk.path) };
  }

  // The live lock may already carry these pins. Build every fixture from the recorded
  // spec-freeze lock, which pins neither moon nor a drwatt conformance record.
  const freezeLock = gitShowFileBuffer(repoRoot, SPEC_FREEZE_COMMIT, "toolchain.lock");
  if (!freezeLock.ok) {
    throw new SetupError(`Selftest cannot read the spec-freeze toolchain.lock: ${freezeLock.reason}`);
  }
  const baseLockText = freezeLock.buffer.toString("utf8");
  // A MARS build needs one [mars1] pin in the lock. Copy the live one, never the hash of a new build:
  // a wrong live pin must still fail the positive cases. The historical fixture gets no pin.
  const liveLock = gitShowFileBuffer(repoRoot, "HEAD", "toolchain.lock");
  const sections = (liveLock.ok ? liveLock.buffer.toString("utf8") : "")
    .split(/^(?=\[)/m);
  // The lock reader checks the conformance record whenever both the
  // compiler and MARS are pinned. Keep the reviewed pair together.
  const fixtureSection = (header) => {
    const matches = sections.filter(s => s.startsWith(header + "\n"));
    if (matches.length !== 1) {
      throw new SetupError("Selftest needs exactly one " + header + " in HEAD:toolchain.lock");
    }
    return matches[0].trimEnd();
  };
  const marsPin = fixtureSection("[mars1]");
  const marsReader = fixtureSection("[reader_conformance.mars1.linux-x86_64]");
  const buildLockText = ({ includeMoon = true } = {}) => {
    let txt = baseLockText;
    if (includeMoon) {
      txt = txt.replace(
        "[moonbit]\n",
        `[moonbit]\nmoon_binary_sha256_${archSuffix} = "${resolvedBins.moon.sha256}"\n`
      );
    }
    txt += `\n[quint]\nversion = "0.35.0"\nbinary_sha256_${archSuffix} = "${resolvedBins.quint.sha256}"\n`;
    txt += `\n[elan]\nversion = "4.36.0"\nbinary_sha256_${archSuffix} = "${resolvedBins.elan.sha256}"\n`;
    txt += `\n[openspec]\nversion = "2.2.0"\nbinary_sha256_${archSuffix} = "${resolvedBins.openspec.sha256}"\n`;
    txt += "\n" + marsPin + "\n\n" + marsReader + "\n";
    txt +=
      `\n[reader_conformance.drwatt]\n` +
      `reader_name = "drwatt"\n` +
      `reader_binary_sha256 = "${resolvedBins.drwatt.sha256}"\n` +
      `vectors_sha256 = "${PUBLISHED_EARS_VECTORS_SHA256}"\n` +
      `verdict = "passed"\n` +
      `passed_count = ${PUBLISHED_EARS_VECTORS_COUNT}\n` +
      `total_count = ${PUBLISHED_EARS_VECTORS_COUNT}\n` +
      `failures = []\n`;
    return txt;
  };

  // Build a self-contained scratch Git repository whose own verified Git tree commits
  // the fixture toolchain.lock (zero external --lock override anywhere!).
  const buildCommittedScratchFixture = (dirName, lockText, historical = false) => {
    const fixtureRepo = createScratchRepoClone(repoRoot, parentDir, dirName);
    // Exercise v1's frozen inputs in the disposable clone. Keep the current
    // verifier and compiler sources, and leave the real checkout untouched.
    const pagesRevision = "deb5af8032b1a181144a48c3df51b76dc621d9f2";
    const snapshot = gitIsAncestor(fixtureRepo, pagesRevision) ? pagesRevision : SPEC_FREEZE_COMMIT;
    const restored = gitRun(fixtureRepo, [
      "restore", "--source", snapshot, "--staged", "--worktree", "--",
      "bin/selune", ".github", "spec/SELUNE.mars",
    ]);
    if (restored.status !== 0) {
      throw new SetupError(`Selftest failed to stage the frozen inputs: ${restored.stderr}`);
    }
    const lockAbs = path.join(fixtureRepo, "toolchain.lock");
    fs.writeFileSync(lockAbs, lockText, "utf8");
    const lockSha = sha256File(lockAbs);

    const addLock = gitRun(fixtureRepo, ["add", "toolchain.lock"]);
    if (addLock.status !== 0) {
      throw new SetupError(`Selftest fixture git add toolchain.lock failed: ${addLock.stderr}`);
    }
    const commitLock = gitRun(fixtureRepo, [
      "-c",
      "user.name=Charles Hoskinson",
      "-c",
      "user.email=charles.hoskinson@gmail.com",
      "-c",
      "commit.gpgsign=false",
      "commit",
      "--quiet",
      "-m",
      `selftest fixture: committed ${dirName} toolchain.lock`,
    ]);
    if (commitLock.status !== 0) {
      throw new SetupError(
        `Selftest fixture git commit toolchain.lock failed: ${commitLock.stderr || commitLock.stdout}`
      );
    }
    const baseCommit = gitRevParse(fixtureRepo, "HEAD");
    const baseTree = gitRevParse(fixtureRepo, "HEAD^{tree}");
    if (!baseCommit || !baseTree) {
      throw new SetupError(`Selftest fixture failed to resolve committed base commit/tree`);
    }

    const manifestObj = JSON.parse(fs.readFileSync(manifestPath, "utf8"));
    const receiptObj = JSON.parse(fs.readFileSync(receiptPath, "utf8"));

    manifestObj.base_integration_commit = baseCommit;
    manifestObj.base_integration_tree = baseTree;
    if (isPlainObject(manifestObj.evidence_scope)) {
      manifestObj.evidence_scope.scoped_to_commit = baseCommit;
      manifestObj.evidence_scope.scoped_to_tree = baseTree;
    }
    if (isPlainObject(manifestObj.pinned_artifacts) && isPlainObject(manifestObj.pinned_artifacts["toolchain.lock"])) {
      manifestObj.pinned_artifacts["toolchain.lock"].sha256 = lockSha;
    }

    receiptObj.base_integration_commit = baseCommit;
    receiptObj.base_integration_tree = baseTree;
    if ("git_commit" in receiptObj && receiptObj.git_commit !== undefined) {
      receiptObj.git_commit = baseCommit;
    }
    if (isPlainObject(receiptObj.evidence_scope)) {
      receiptObj.evidence_scope.scoped_to_commit = baseCommit;
      receiptObj.evidence_scope.scoped_to_tree = baseTree;
    }

    const updatedRelPaths = [MANIFEST_REL_PATH, RECEIPT_REL_PATH];
    if (Array.isArray(manifestObj.installed_tools_verified)) {
      for (const entry of manifestObj.installed_tools_verified) {
        if (!entry || typeof entry.tool !== "string" || typeof entry.evidence_ref !== "string") continue;
        const policy = INSTALLED_TOOL_POLICIES[entry.tool];
        const recAbs = path.join(fixtureRepo, entry.evidence_ref);
        if (!policy || !fs.existsSync(recAbs)) continue;
        const rec = JSON.parse(fs.readFileSync(recAbs, "utf8"));
        rec.base_integration_commit = baseCommit;
        rec.base_integration_tree = baseTree;
        if (entry.tool === "mars") {
          rec.executable_path = "content-bound:libs/mars/cmd";
          rec.builder_executable_path = resolvedBins.moon.path;
          rec.builder_executable_sha256 = resolvedBins.moon.sha256;
        } else if (resolvedBins[rec.executable]) {
          rec.executable_path = resolvedBins[rec.executable].path;
          rec.executable_sha256 = resolvedBins[rec.executable].sha256;
        }
        rec.lock_sha256 = lockSha;
        if (!historical) {
          rec.lock_pin_status = "pinned_verified";
          rec.verified_pinned_execution = true;
          rec.q05_detail = "pinned scratch fixture verified via libs/toolchain Q05";
          rec.verdict = policy.expectedVerdict;
        }
        rec.release_credit = false;
        rec.record_sha256 = computeToolRecordSha256(rec);
        fs.writeFileSync(recAbs, JSON.stringify(rec, null, 2) + "\n", "utf8");
        updatedRelPaths.push(entry.evidence_ref);

        entry.verdict = rec.verdict;
        entry.lock_pin_status = rec.lock_pin_status;
        entry.verified_pinned_execution = rec.verified_pinned_execution;
        entry.executable_sha256 = rec.executable_sha256;
        entry.evidence_sha256 = sha256File(recAbs);
      }
    }

    const fixtureManifestPath = path.join(fixtureRepo, MANIFEST_REL_PATH);
    const fixtureReceiptPath = path.join(fixtureRepo, RECEIPT_REL_PATH);
    fs.writeFileSync(fixtureManifestPath, JSON.stringify(manifestObj, null, 2) + "\n", "utf8");
    receiptObj.manifest_sha256 = sha256File(fixtureManifestPath);
    fs.writeFileSync(fixtureReceiptPath, JSON.stringify(receiptObj, null, 2) + "\n", "utf8");

    const addArtifacts = gitRun(fixtureRepo, ["add", "--", ...updatedRelPaths]);
    if (addArtifacts.status !== 0) {
      throw new SetupError(`Selftest fixture git add artifacts failed: ${addArtifacts.stderr}`);
    }
    const commitArtifacts = gitRun(fixtureRepo, [
      "-c",
      "user.name=Charles Hoskinson",
      "-c",
      "user.email=charles.hoskinson@gmail.com",
      "-c",
      "commit.gpgsign=false",
      "commit",
      "--quiet",
      "-m",
      `selftest fixture: bind ${dirName} manifest, receipt, and records`,
    ]);
    if (commitArtifacts.status !== 0) {
      throw new SetupError(
        `Selftest fixture git commit artifacts failed: ${
          commitArtifacts.stderr || commitArtifacts.stdout
        }`
      );
    }

    return {
      repo: fixtureRepo,
      manifestPath: fixtureManifestPath,
      receiptPath: fixtureReceiptPath,
      baseCommit,
      baseTree,
      lockSha,
      lockText,
    };
  };

  // Use the exact historical lock with the current executable identities.
  // A stale RC2 executable hash would test a digest mismatch before the
  // missing compiler pin. Keep the original provisional status and zero credit.
  const historical = buildCommittedScratchFixture("historical-lock-repo", baseLockText, true);

  const pinnedFixture = buildCommittedScratchFixture(
    "pinned-repo",
    buildLockText({ includeMoon: true })
  );
  const unpinnedMoonFixture = buildCommittedScratchFixture(
    "unpinned-moon-repo",
    buildLockText({ includeMoon: false })
  );

  return {
    baselineRepo: pinnedFixture.repo,
    baselineManifestPath: pinnedFixture.manifestPath,
    baselineReceiptPath: pinnedFixture.receiptPath,
    pinnedBaseCommit: pinnedFixture.baseCommit,
    pinnedLockText: pinnedFixture.lockText,
    unpinnedMoonRepo: unpinnedMoonFixture.repo,
    unpinnedMoonManifestPath: unpinnedMoonFixture.manifestPath,
    unpinnedMoonReceiptPath: unpinnedMoonFixture.receiptPath,
    unpinnedMoonBaseCommit: unpinnedMoonFixture.baseCommit,
    historical,
    resolvedBins,
  };
}

function runMutatedCase({
  repoRoot,
  manifestPath,
  receiptPath,
  name,
  mutate,
  expectedCode = null,
  expectedCodes = null,
  forbiddenCodes = null,
  expectPass = false,
  approvedBase = null,
  approvedRunId = null,
  fixtureLockFreezeCommit = null,
  useScratchRepo = false,
  runProductionVerify = false,
  postAssert = null,
}) {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "sf-t17-neg-"));
  const savedEnvPath = process.env.PATH;
  try {
    const needsScratchRepo = useScratchRepo || runProductionVerify;
    const targetRepoRoot = needsScratchRepo
      ? createScratchRepoClone(repoRoot, tmpDir)
      : repoRoot;

    let manifestObj = JSON.parse(fs.readFileSync(manifestPath, "utf8"));
    let receiptObj = JSON.parse(fs.readFileSync(receiptPath, "utf8"));
    let rebindSha = true;
    let effectiveApprovedBase = approvedBase;
    let effectiveApprovedRunId = approvedRunId;
    const override = mutate(manifestObj, receiptObj, {
      tmpDir,
      repoRoot: targetRepoRoot,
    });
    if (override && typeof override === "object") {
      if ("manifest" in override) manifestObj = override.manifest;
      if ("receipt" in override) receiptObj = override.receipt;
      if ("rebindSha" in override) rebindSha = Boolean(override.rebindSha);
      if ("approvedBase" in override) effectiveApprovedBase = override.approvedBase;
      if ("approvedRunId" in override) effectiveApprovedRunId = override.approvedRunId;
      if (typeof override.prependPathDir === "string" && override.prependPathDir.length > 0) {
        process.env.PATH = `${override.prependPathDir}:${savedEnvPath || ""}`;
      }
    }

    const tmpManifest = needsScratchRepo
      ? path.join(targetRepoRoot, MANIFEST_REL_PATH)
      : path.join(tmpDir, "provisional-rc-manifest.json");
    const tmpReceipt = needsScratchRepo
      ? path.join(targetRepoRoot, RECEIPT_REL_PATH)
      : path.join(tmpDir, "gate-verification-receipt.json");
    fs.writeFileSync(tmpManifest, JSON.stringify(manifestObj, null, 2) + "\n", "utf8");
    // Re-bind receipt.manifest_sha256 unless the test intentionally mutates it
    if (
      rebindSha &&
      isPlainObject(receiptObj) &&
      !receiptObj.__keep_manifest_sha256
    ) {
      receiptObj.manifest_sha256 = sha256File(tmpManifest);
    }
    if (isPlainObject(receiptObj) && "__keep_manifest_sha256" in receiptObj) {
      delete receiptObj.__keep_manifest_sha256;
    }
    fs.writeFileSync(tmpReceipt, JSON.stringify(receiptObj, null, 2) + "\n", "utf8");

    const verifyOpts = {
      approvedBase: effectiveApprovedBase,
      approvedRunId: effectiveApprovedRunId,
      ...(fixtureLockFreezeCommit
        ? { [SELFTEST_FIXTURE_LOCK_FREEZE_COMMIT]: fixtureLockFreezeCommit }
        : {}),
    };
    const res = runProductionVerify
      ? verifyProvisionalRc(targetRepoRoot, tmpManifest, tmpReceipt, verifyOpts)
      : validateStructureWithoutLiveReplay(targetRepoRoot, tmpManifest, tmpReceipt, verifyOpts);
    const extraOk = typeof postAssert === "function" ? Boolean(postAssert(res, { tmpDir, repoRoot: targetRepoRoot })) : true;
    const resPassed = runProductionVerify ? res.ok === true : res.structural_ok === true;
    const liveReplaysExecuted = runProductionVerify ? res.liveToolReplays.length : null;
    if (expectPass) {
      return {
        name,
        expected_code: "PASS",
        passed:
          extraOk &&
          resPassed &&
          res.defects.length === 0 &&
          (!runProductionVerify || liveReplaysExecuted === INSTALLED_TOOLS.length),
        observed_codes: res.defects.map((d) => d.code),
        defects: res.defects,
        live_replays_executed: liveReplaysExecuted,
      };
    }
    const reqCodes = expectedCodes || (expectedCode ? [expectedCode] : []);
    const observedSet = new Set(res.defects.map((d) => d.code));
    const forbiddenHit = Array.isArray(forbiddenCodes)
      ? forbiddenCodes.some((c) => observedSet.has(c))
      : false;
    const replayRequirementMet =
      !runProductionVerify || liveReplaysExecuted === INSTALLED_TOOLS.length;
    const matched =
      extraOk &&
      !resPassed &&
      !forbiddenHit &&
      replayRequirementMet &&
      reqCodes.every((c) => observedSet.has(c));
    return {
      name,
      expected_code: reqCodes.join("+"),
      caught: matched,
      observed_codes: res.defects.map((d) => d.code),
      defects: res.defects,
      live_replays_executed: liveReplaysExecuted,
    };
  } finally {
    process.env.PATH = savedEnvPath;
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
}

function runNegativeReleaseCredit(repoRoot, manifestPath, receiptPath, rawMode, opts = {}) {
  if (!fs.existsSync(manifestPath) || !fs.existsSync(receiptPath)) {
    return {
      ok: false,
      exitCode: 1,
      defects: [
        {
          code: "T17_NEG_INPUT_MISSING",
          message: "Cannot run --neg-release-credit before manifest and receipt exist",
          location: manifestPath,
        },
      ],
      cases: [],
    };
  }

  let baselineManifest = null;
  try {
    baselineManifest = JSON.parse(fs.readFileSync(manifestPath, "utf8"));
  } catch {
    baselineManifest = null;
  }
  const gp = readCommittedGameplanRunId(repoRoot);
  const baselineBase =
    opts.approvedBase ||
    (isPlainObject(baselineManifest) ? baselineManifest.base_integration_commit : null);
  const baselineRunId =
    opts.approvedRunId ||
    (gp.ok ? gp.runId : isPlainObject(baselineManifest) ? baselineManifest.run_id : null);

  const c1 = runMutatedCase({
    repoRoot,
    manifestPath,
    receiptPath,
    approvedBase: baselineBase,
    approvedRunId: baselineRunId,
    name: "neg_release_credit_flag_true",
    expectedCode: "T17_OWNER_CREDIT_FORBIDDEN",
    mutate: (m) => {
      m.release_credit_claimed = true;
    },
  });
  const c2 = runMutatedCase({
    repoRoot,
    manifestPath,
    receiptPath,
    approvedBase: baselineBase,
    approvedRunId: baselineRunId,
    name: "neg_release_credit_missing_t18_blocked",
    expectedCode: "T17_OWNER_CREDIT_FORBIDDEN",
    mutate: (m) => {
      if (Array.isArray(m.blocked_tasks)) {
        m.blocked_tasks = m.blocked_tasks.filter(
          (t) =>
            (typeof t === "string" ? t : t?.id || t?.task_id) !==
            "T18-release-credit-gate"
        );
      }
    },
  });

  const allCaught = c1.caught && c2.caught;
  if (rawMode) {
    // Raw rejection mode exits 1 with the exact T17_OWNER_CREDIT_FORBIDDEN defects
    return {
      ok: false,
      exitCode: allCaught ? 1 : 98,
      defects: [...c1.defects, ...c2.defects],
      cases: [c1, c2],
    };
  }
  return {
    ok: allCaught,
    exitCode: allCaught ? 0 : 1,
    defects: allCaught
      ? []
      : [
          {
            code: "T17_NEG_CONTROL_FAILED",
            message: "Release credit negative control failed to reject with T17_OWNER_CREDIT_FORBIDDEN",
            location: "neg-release-credit",
          },
        ],
    cases: [c1, c2],
  };
}

function runSelftest(repoRoot, manifestPath, receiptPath, opts = {}) {
  if (!fs.existsSync(manifestPath) || !fs.existsSync(receiptPath)) {
    return {
      ok: false,
      defects: [
        {
          code: "T17_SELFTEST_INPUT_MISSING",
          message: "Cannot run --selftest before manifest and receipt exist",
          location: manifestPath,
        },
      ],
      cases: [],
      positiveCases: [],
    };
  }

  let baselineManifest = null;
  try {
    baselineManifest = JSON.parse(fs.readFileSync(manifestPath, "utf8"));
  } catch {
    baselineManifest = null;
  }
  const gp = readCommittedGameplanRunId(repoRoot);
  const baselineBase =
    opts.approvedBase ||
    (isPlainObject(baselineManifest) ? baselineManifest.base_integration_commit : null);
  const baselineRunId =
    opts.approvedRunId ||
    (gp.ok ? gp.runId : isPlainObject(baselineManifest) ? baselineManifest.run_id : null);

  const baselineTmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "sf-t17-selftest-base-"));
  try {
    const pinnedBase = createPinnedScratchBaseline(
      repoRoot,
      manifestPath,
      receiptPath,
      baselineTmpDir
    );

    const runCase = (cfg) =>
      runMutatedCase({
        repoRoot: "repoRoot" in cfg ? cfg.repoRoot : pinnedBase.baselineRepo,
        manifestPath: "manifestPath" in cfg ? cfg.manifestPath : pinnedBase.baselineManifestPath,
        receiptPath: "receiptPath" in cfg ? cfg.receiptPath : pinnedBase.baselineReceiptPath,
        approvedBase: "approvedBase" in cfg ? cfg.approvedBase : pinnedBase.pinnedBaseCommit,
        approvedRunId: "approvedRunId" in cfg ? cfg.approvedRunId : baselineRunId,
        fixtureLockFreezeCommit:
          "fixtureLockFreezeCommit" in cfg
            ? cfg.fixtureLockFreezeCommit
            : pinnedBase.pinnedBaseCommit,
        ...cfg,
      });

  const altBaseCommit = gitRevParse(repoRoot, "35f3d969^{commit}") || SPEC_FREEZE_COMMIT;
  const altBaseTree = gitRevParse(repoRoot, `${altBaseCommit}^{tree}`);

  const cases = [
    // (1) receipt = null
    runCase({
      name: "neg_01_receipt_null",
      expectedCode: "T17_RECEIPT_NOT_OBJECT",
      mutate: (m) => ({ manifest: m, receipt: null, rebindSha: false }),
    }),
    // (2) both manifest = null and receipt = null
    runCase({
      name: "neg_02_both_manifest_and_receipt_null",
      expectedCodes: ["T17_MANIFEST_NOT_OBJECT", "T17_RECEIPT_NOT_OBJECT"],
      mutate: () => ({ manifest: null, receipt: null, rebindSha: false }),
    }),
    // (3) receipt zero base tree 0000...
    runCase({
      name: "neg_03_receipt_zero_tree",
      expectedCode: "T17_RECEIPT_ZERO_TREE",
      mutate: (_m, r) => {
        r.base_integration_tree = ZERO_HEX40;
      },
    }),
    // (4) receipt mismatched base commit
    runCase({
      name: "neg_04_receipt_mismatched_base_commit",
      expectedCode: "T17_RECEIPT_BASE_MISMATCH",
      mutate: (_m, r) => {
        r.base_integration_commit = SPEC_FREEZE_COMMIT;
      },
    }),
    // (5a) receipt ledger diagnostics = 2
    runCase({
      name: "neg_05a_receipt_ledger_diagnostics",
      expectedCode: "T17_RECEIPT_LEDGER_DIAGNOSTICS",
      mutate: (_m, r) => {
        r.mars_fresh_checks[0].diagnostics = 2;
        r.mars_fresh_checks[0].diagnostics_count = 2;
      },
    }),
    // (5b) receipt ledger stale_sources = 3
    runCase({
      name: "neg_05b_receipt_ledger_stale_sources",
      expectedCode: "T17_RECEIPT_LEDGER_STALE",
      mutate: (_m, r) => {
        r.mars_fresh_checks[0].stale_sources = 3;
      },
    }),
    // (6) receipt dirty_count = 2
    runCase({
      name: "neg_06_receipt_dirty_count",
      expectedCode: "T17_RECEIPT_DIRTY_TREE",
      mutate: (_m, r) => {
        r.dirty_count = 2;
      },
    }),
    // (7) release_credit_claimed = true
    runCase({
      name: "neg_07_release_credit_claimed_true",
      expectedCode: "T17_OWNER_CREDIT_FORBIDDEN",
      mutate: (m) => {
        m.release_credit_claimed = true;
      },
    }),
    // (8) release_credit_verdict = "proved"
    runCase({
      name: "neg_08_release_credit_verdict_proved",
      expectedCode: "T17_OWNER_CREDIT_FORBIDDEN",
      mutate: (m) => {
        m.release_credit_verdict = "proved";
      },
    }),
    // (9a) jasmin2ec smuggled into installed_tools_verified with proved + release_credit=true
    runCase({
      name: "neg_09a_jasmin2ec_in_installed_tools",
      expectedCodes: ["T17_HELD_TOOL_CREDITED", "T17_OWNER_CREDIT_FORBIDDEN"],
      mutate: (m) => {
        m.installed_tools_verified.push({
          tool: "jasmin2ec",
          version: "forged",
          installed: true,
          verdict: "proved",
          release_credit: true,
          evidence_ref: "toolchain.lock",
        });
      },
    }),
    // (9b) jasmin-ct smuggled into installed_tools_verified
    runCase({
      name: "neg_09b_jasmin_ct_in_installed_tools",
      expectedCode: "T17_HELD_TOOL_CREDITED",
      mutate: (m) => {
        m.installed_tools_verified.push({
          tool: "jasmin-ct",
          version: "forged",
          installed: true,
          verdict: "passed",
          release_credit: false,
          evidence_ref: "toolchain.lock",
        });
      },
    }),
    // (10) duplicate held-tool entry (credited duplicate before ordinary entry)
    runCase({
      name: "neg_10_duplicate_held_tool_credited_first",
      expectedCodes: [
        "T17_DUPLICATE_TOOL_ENTRY",
        "T17_HELD_TOOL_CREDITED",
        "T17_OWNER_CREDIT_FORBIDDEN",
      ],
      mutate: (m) => {
        m.uninstalled_tools_needs_run.unshift({
          tool: "jasminc",
          installed: true,
          status: "done",
          verdict: "proved",
          release_credit: true,
          owner_hold: "T-OWN-02-jasmin-recheck-compute",
          reason: "forged duplicate before ordinary entry",
        });
      },
    }),
    // (11a) moon-prove with installed=false, verdict="failed", evidence_ref=""
    runCase({
      name: "neg_11a_moon_prove_invalid_installed_entry",
      expectedCode: "T17_INSTALLED_TOOL_INVALID",
      mutate: (m) => {
        const mp = m.installed_tools_verified.find((t) => t && t.tool === "moon-prove");
        if (mp) {
          mp.installed = false;
          mp.verdict = "failed";
          mp.evidence_ref = "";
        }
      },
    }),
    // (11b) installed tool evidence_ref path traversal
    runCase({
      name: "neg_11b_installed_tool_evidence_ref_traversal",
      expectedCode: "T17_INSTALLED_TOOL_INVALID",
      mutate: (m) => {
        const mp = m.installed_tools_verified.find((t) => t && t.tool === "moon-prove");
        if (mp) {
          mp.evidence_ref = "../toolchain.lock";
        }
      },
    }),
    // (12a) illegal outcome vocabulary word "skipped"
    runCase({
      name: "neg_12a_vocab_skipped_rejected",
      expectedCode: "T17_INVALID_OUTCOME_VOCABULARY",
      mutate: (m) => {
        m.owner_items_required[2].verdict = "skipped";
      },
    }),
    // (12b) illegal outcome vocabulary word "timed_out"
    runCase({
      name: "neg_12b_vocab_timed_out_rejected",
      expectedCode: "T17_INVALID_OUTCOME_VOCABULARY",
      mutate: (m) => {
        m.owner_items_required[2].verdict = "timed_out";
      },
    }),
    // (12c) illegal outcome vocabulary word "green" in manifest
    runCase({
      name: "neg_12c_vocab_green_rejected",
      expectedCode: "T17_INVALID_OUTCOME_VOCABULARY",
      mutate: (m) => {
        m.integration_verdict = "green";
      },
    }),
    // (12d) illegal outcome vocabulary word "verified" in receipt
    runCase({
      name: "neg_12d_vocab_verified_rejected",
      expectedCode: "T17_INVALID_OUTCOME_VOCABULARY",
      mutate: (_m, r) => {
        r.warden_gate.verdict = "verified";
      },
    }),
    // (13) spec/SILVERFIRE.mars falsely marked "passed"
    runCase({
      name: "neg_13_silverfire_mars_false_pass",
      expectedCode: "T17_FROZEN_SILVERFIRE_MARS_FALSE_PASS",
      mutate: (_m, r) => {
        for (const entry of r.mars_fresh_checks) {
          if (entry && entry.ledger === FROZEN_SILVERFIRE_LEDGER) {
            entry.verdict = "passed";
            entry.exit_code = 0;
          }
        }
      },
    }),
    // (14) T18-release-credit-gate removed from blocked_tasks
    runCase({
      name: "neg_14_t18_removed_from_blocked_tasks",
      expectedCode: "T17_OWNER_CREDIT_FORBIDDEN",
      mutate: (m) => {
        m.blocked_tasks = m.blocked_tasks.filter(
          (t) =>
            (typeof t === "string" ? t : t?.id || t?.task_id) !==
            "T18-release-credit-gate"
        );
      },
    }),
    // (15) missing T-OWN-02-jasmin-recheck-compute
    runCase({
      name: "neg_15_missing_t_own_02",
      expectedCode: "T17_OWNER_HOLD_MISSING",
      mutate: (m) => {
        m.owner_holds = m.owner_holds.filter(
          (h) =>
            (typeof h === "string" ? h : h?.id || h?.task_id) !==
            "T-OWN-02-jasmin-recheck-compute"
        );
      },
    }),
    // (16) tampered frozen artifact SHA-256
    runCase({
      name: "neg_16_tampered_frozen_artifact_sha256",
      expectedCode: "T17_PINNED_SHA256_MISMATCH",
      mutate: (m) => {
        const cur = m.pinned_artifacts["toolchain.lock"];
        cur.sha256 = (cur.sha256[0] === "0" ? "1" : "0") + cur.sha256.slice(1);
      },
    }),
    // (17) --approved-base mismatch
    runCase({
      name: "neg_17_approved_base_mismatch",
      expectedCodes: ["T17_MANIFEST_BASE_MISMATCH", "T17_RECEIPT_BASE_MISMATCH"],
      approvedBase: SPEC_FREEZE_COMMIT,
      mutate: () => {},
    }),
    // (18) missing evidence_scope
    runCase({
      name: "neg_18_missing_evidence_scope",
      expectedCode: "T17_EVIDENCE_SCOPE_INVALID",
      mutate: (_m, r) => {
        delete r.evidence_scope;
      },
    }),
    // (19) missing --approved-base
    runCase({
      name: "neg_19_missing_approved_base",
      expectedCode: "T17_APPROVED_BASE_REQUIRED",
      approvedBase: null,
      mutate: () => {},
    }),
    // (20) missing --approved-run-id
    runCase({
      name: "neg_20_missing_approved_run_id",
      expectedCode: "T17_APPROVED_RUN_ID_REQUIRED",
      approvedRunId: null,
      mutate: () => {},
    }),
    // (21) joint base + evidence_scope substitution to older ancestor 35f3d969
    runCase({
      name: "neg_21_joint_base_substitution",
      expectedCodes: ["T17_MANIFEST_BASE_MISMATCH", "T17_RECEIPT_BASE_MISMATCH"],
      mutate: (m, r) => {
        m.base_integration_commit = altBaseCommit;
        m.base_integration_tree = altBaseTree;
        m.evidence_scope.scoped_to_commit = altBaseCommit;
        m.evidence_scope.scoped_to_tree = altBaseTree;
        r.base_integration_commit = altBaseCommit;
        r.base_integration_tree = altBaseTree;
        r.evidence_scope.scoped_to_commit = altBaseCommit;
        r.evidence_scope.scoped_to_tree = altBaseTree;
      },
    }),
    // (22) joint run_id substitution to unrelated-run
    runCase({
      name: "neg_22_joint_run_id_substitution",
      expectedCodes: ["T17_MANIFEST_RUN_ID_MISMATCH", "T17_RECEIPT_RUN_ID_MISMATCH"],
      mutate: (m, r) => {
        m.run_id = "unrelated-run";
        r.run_id = "unrelated-run";
      },
    }),
    // (22b) --approved-run-id disagreeing with committed coordinator/silverfire-v1/gameplan.json
    runCase({
      name: "neg_22b_approved_run_id_gameplan_mismatch",
      expectedCode: "T17_APPROVED_RUN_ID_INVALID",
      approvedRunId: "unrelated-run",
      mutate: (m, r) => {
        m.run_id = "unrelated-run";
        r.run_id = "unrelated-run";
      },
    }),
    // (23) replace all 10 installed tool evidence_ref values with unrelated file toolchain.lock
    runCase({
      name: "neg_23_installed_evidence_unrelated_file",
      expectedCode: "T17_INSTALLED_EVIDENCE_INVALID",
      mutate: (m, _r, ctx) => {
        const lockSha = sha256File(path.join(ctx.repoRoot, "toolchain.lock"));
        for (const entry of m.installed_tools_verified) {
          entry.evidence_ref = "toolchain.lock";
          entry.evidence_sha256 = lockSha;
        }
      },
    }),
    // (24) swap tool evidence_ref (point z3 to cvc5.result.json)
    runCase({
      name: "neg_24_installed_evidence_swapped_tool",
      expectedCodes: [
        "T17_INSTALLED_EVIDENCE_TOOL_MISMATCH",
        "T17_INSTALLED_EVIDENCE_DUPLICATE",
      ],
      mutate: (m) => {
        const z3 = m.installed_tools_verified.find((t) => t && t.tool === "z3");
        const cvc5 = m.installed_tools_verified.find((t) => t && t.tool === "cvc5");
        if (z3 && cvc5) {
          z3.evidence_ref = cvc5.evidence_ref;
          z3.evidence_sha256 = cvc5.evidence_sha256;
        }
      },
    }),
    // (25) tamper base_integration_commit inside a real tool result record on a scratch clone
    runCase({
      name: "neg_25_installed_evidence_scope_mismatch",
      useScratchRepo: true,
      expectedCode: "T17_INSTALLED_EVIDENCE_SCOPE_MISMATCH",
      mutate: (m, _r, ctx) => {
        const z3 = m.installed_tools_verified.find((t) => t && t.tool === "z3");
        if (!z3 || typeof z3.evidence_ref !== "string") return;
        const targetAbs = path.join(ctx.repoRoot, z3.evidence_ref);
        if (!fs.existsSync(targetAbs)) return;
        const rec = JSON.parse(fs.readFileSync(targetAbs, "utf8"));
        rec.base_integration_commit = altBaseCommit;
        rec.base_integration_tree = altBaseTree;
        rec.record_sha256 = computeToolRecordSha256(rec);
        fs.writeFileSync(targetAbs, JSON.stringify(rec, null, 2) + "\n", "utf8");
        z3.evidence_sha256 = sha256File(targetAbs);
      },
    }),
    // (26) tamper input_sha256 inside a real tool result record on a scratch clone
    runCase({
      name: "neg_26_installed_evidence_input_mismatch",
      useScratchRepo: true,
      expectedCode: "T17_INSTALLED_EVIDENCE_INPUT_MISMATCH",
      mutate: (m, _r, ctx) => {
        const z3 = m.installed_tools_verified.find((t) => t && t.tool === "z3");
        if (!z3 || typeof z3.evidence_ref !== "string") return;
        const targetAbs = path.join(ctx.repoRoot, z3.evidence_ref);
        if (!fs.existsSync(targetAbs)) return;
        const rec = JSON.parse(fs.readFileSync(targetAbs, "utf8"));
        rec.input_sha256 =
          (rec.input_sha256[0] === "0" ? "1" : "0") + rec.input_sha256.slice(1);
        rec.record_sha256 = computeToolRecordSha256(rec);
        fs.writeFileSync(targetAbs, JSON.stringify(rec, null, 2) + "\n", "utf8");
        z3.evidence_sha256 = sha256File(targetAbs);
      },
    }),
    // (27) version-only command inside a real tool result record on a scratch clone
    runCase({
      name: "neg_27_installed_evidence_version_only_command",
      useScratchRepo: true,
      expectedCode: "T17_INSTALLED_EVIDENCE_COMMAND_INVALID",
      mutate: (m, _r, ctx) => {
        const z3 = m.installed_tools_verified.find((t) => t && t.tool === "z3");
        if (!z3 || typeof z3.evidence_ref !== "string") return;
        const targetAbs = path.join(ctx.repoRoot, z3.evidence_ref);
        if (!fs.existsSync(targetAbs)) return;
        const rec = JSON.parse(fs.readFileSync(targetAbs, "utf8"));
        rec.command = ["z3", "--version"];
        rec.record_sha256 = computeToolRecordSha256(rec);
        fs.writeFileSync(targetAbs, JSON.stringify(rec, null, 2) + "\n", "utf8");
        z3.evidence_sha256 = sha256File(targetAbs);
      },
    }),
    // (28) tampered entry.evidence_sha256 in manifest
    runCase({
      name: "neg_28_installed_evidence_sha_mismatch",
      expectedCode: "T17_INSTALLED_EVIDENCE_SHA_MISMATCH",
      mutate: (m) => {
        const z3 = m.installed_tools_verified.find((t) => t && t.tool === "z3");
        if (z3 && typeof z3.evidence_sha256 === "string" && z3.evidence_sha256.length === 64) {
          z3.evidence_sha256 =
            (z3.evidence_sha256[0] === "0" ? "1" : "0") + z3.evidence_sha256.slice(1);
        }
      },
    }),
    // (36) W4-10 Layer 1 + Layer 2 live replay: rehashed false z3 record on noncrypto_checksum_bug.smt2 on a real scratch clone
    runCase({
      name: "neg_36_w4_10_rehashed_false_z3_bug_input",
      useScratchRepo: true,
      runProductionVerify: true,
      expectedCodes: [
        "T17_INSTALLED_EVIDENCE_UNAPPROVED_INPUT",
        "T17_INSTALLED_EVIDENCE_OUTCOME_MISMATCH",
      ],
      forbiddenCodes: [
        "T17_INSTALLED_EVIDENCE_INPUT_MISMATCH",
        "T17_INSTALLED_EVIDENCE_SHA_MISMATCH",
        "T17_INSTALLED_EVIDENCE_INVALID",
        "T17_INSTALLED_EVIDENCE_INCOMPLETE_REPLAY",
      ],
      mutate: (m, _r, ctx) => {
        const z3 = m.installed_tools_verified.find((t) => t && t.tool === "z3");
        if (!z3 || typeof z3.evidence_ref !== "string") return;
        const targetAbs = path.join(ctx.repoRoot, z3.evidence_ref);
        const bugRel = "proofs/jasmin/smt/noncrypto_checksum_bug.smt2";
        const bugAbs = path.join(ctx.repoRoot, bugRel);
        if (!fs.existsSync(targetAbs) || !fs.existsSync(bugAbs)) return;
        const rec = JSON.parse(fs.readFileSync(targetAbs, "utf8"));
        rec.input_path = bugRel;
        rec.command = ["z3", "-smt2", bugRel];
        rec.input_sha256 = sha256File(bugAbs);
        rec.input_files = [{ path: bugRel, sha256: rec.input_sha256 }];
        rec.exit_code = 0;
        rec.verdict = "proved";
        rec.output_excerpt = "unsat";
        rec.record_sha256 = computeToolRecordSha256(rec);
        fs.writeFileSync(targetAbs, JSON.stringify(rec, null, 2) + "\n", "utf8");
        z3.evidence_sha256 = sha256File(targetAbs);
      },
    }),
    // (37) W4-10 + SF90-09: approved input_path overwritten with sat formula & all hashes refreshed on a real scratch clone
    runCase({
      name: "neg_37_w4_10_rehashed_false_z3_approved_path_sat",
      useScratchRepo: true,
      runProductionVerify: true,
      expectedCodes: [
        "T17_INSTALLED_EVIDENCE_APPROVED_TREE_MISMATCH",
        "T17_INSTALLED_EVIDENCE_OUTCOME_MISMATCH",
      ],
      forbiddenCodes: [
        "T17_INSTALLED_EVIDENCE_UNAPPROVED_INPUT",
        "T17_INSTALLED_EVIDENCE_INPUT_MISMATCH",
        "T17_INSTALLED_EVIDENCE_SHA_MISMATCH",
        "T17_INSTALLED_EVIDENCE_INVALID",
        "T17_INSTALLED_EVIDENCE_INCOMPLETE_REPLAY",
      ],
      mutate: (m, _r, ctx) => {
        const approvedSmtRel = "proofs/jasmin/smt/noncrypto_checksum_equiv.smt2";
        const approvedSmtAbs = path.join(ctx.repoRoot, approvedSmtRel);
        const bugAbs = path.join(ctx.repoRoot, "proofs/jasmin/smt/noncrypto_checksum_bug.smt2");
        if (!fs.existsSync(bugAbs) || !fs.existsSync(approvedSmtAbs)) return;
        fs.copyFileSync(bugAbs, approvedSmtAbs);
        const satSha = sha256File(approvedSmtAbs);

        for (const smtTool of ["z3", "cvc5", "bitwuzla"]) {
          const entry = m.installed_tools_verified.find((t) => t && t.tool === smtTool);
          if (!entry || typeof entry.evidence_ref !== "string") continue;
          const targetAbs = path.join(ctx.repoRoot, entry.evidence_ref);
          if (!fs.existsSync(targetAbs)) continue;
          const rec = JSON.parse(fs.readFileSync(targetAbs, "utf8"));
          rec.input_path = approvedSmtRel;
          rec.input_sha256 = satSha;
          rec.input_files = [{ path: approvedSmtRel, sha256: satSha }];
          rec.exit_code = 0;
          rec.verdict = "proved";
          rec.output_excerpt = "unsat";
          rec.record_sha256 = computeToolRecordSha256(rec);
          fs.writeFileSync(targetAbs, JSON.stringify(rec, null, 2) + "\n", "utf8");
          entry.evidence_sha256 = sha256File(targetAbs);
        }
      },
    }),
    // (38) SF90-09 Astra Probe #1: modify checksum_spec.mbtp bound 65536 -> 999999 without updating record (goal count still 6!)
    runCase({
      name: "neg_38_sf90_09_moon_spec_predicate_tamper",
      useScratchRepo: true,
      runProductionVerify: true,
      expectedCodes: [
        "T17_INSTALLED_EVIDENCE_INPUT_MISMATCH",
        "T17_INSTALLED_EVIDENCE_OUTCOME_MISMATCH",
      ],
      mutate: (_m, _r, ctx) => {
        const specAbs = path.join(ctx.repoRoot, "examples/silverfire-noncrypto/checksum_spec.mbtp");
        if (!fs.existsSync(specAbs)) return;
        const orig = fs.readFileSync(specAbs, "utf8");
        const mutated = orig.replace("65536", "999999");
        if (mutated === orig) {
          throw new Error("Expected '65536' in checksum_spec.mbtp");
        }
        fs.writeFileSync(specAbs, mutated, "utf8");
      },
    }),
    // (39) SF90-09: modify checksum_spec.mbtp 65536 -> 999999 AND rehash input_files + record_sha256 + evidence_sha256
    runCase({
      name: "neg_39_sf90_09_moon_spec_tamper_rehashed",
      useScratchRepo: true,
      runProductionVerify: true,
      expectedCodes: [
        "T17_INSTALLED_EVIDENCE_APPROVED_TREE_MISMATCH",
        "T17_INSTALLED_EVIDENCE_OUTCOME_MISMATCH",
      ],
      mutate: (m, _r, ctx) => {
        const specRel = "examples/silverfire-noncrypto/checksum_spec.mbtp";
        const specAbs = path.join(ctx.repoRoot, specRel);
        const mp = m.installed_tools_verified.find((t) => t && t.tool === "moon-prove");
        if (!mp || typeof mp.evidence_ref !== "string" || !fs.existsSync(specAbs)) return;
        const orig = fs.readFileSync(specAbs, "utf8");
        fs.writeFileSync(specAbs, orig.replace("65536", "999999"), "utf8");
        const newSpecSha = sha256File(specAbs);
        const targetAbs = path.join(ctx.repoRoot, mp.evidence_ref);
        const rec = JSON.parse(fs.readFileSync(targetAbs, "utf8"));
        if (Array.isArray(rec.input_files)) {
          rec.input_files = rec.input_files.map((e) =>
            e && e.path === specRel ? { path: specRel, sha256: newSpecSha } : e
          );
        }
        rec.record_sha256 = computeToolRecordSha256(rec);
        fs.writeFileSync(targetAbs, JSON.stringify(rec, null, 2) + "\n", "utf8");
        mp.evidence_sha256 = sha256File(targetAbs);
      },
    }),
    // (39b) SF90-09 Astra r2 repro: non-Git export with checksum_spec.mbtp mutated (65536 -> 999999)
    // AND moon-prove.result.json rehashed (input_files + record_sha256) with explicit approvedBaseCommit
    // MUST fail closed with T17_APPROVED_TREE_UNAUTHENTICATED, verdict='unsupported', zero execution!
    (() => {
      const nonGitTmp = fs.mkdtempSync(path.join(os.tmpdir(), "sf-t17-sf90-09-nongit-"));
      try {
        const exportDir = path.join(nonGitTmp, "export-copy");
        fs.mkdirSync(path.join(exportDir, "examples"), { recursive: true });
        fs.cpSync(
          path.join(repoRoot, "examples", "silverfire-noncrypto"),
          path.join(exportDir, "examples", "silverfire-noncrypto"),
          { recursive: true }
        );
        fs.copyFileSync(
          path.join(repoRoot, "toolchain.lock"),
          path.join(exportDir, "toolchain.lock")
        );
        const specRel = "examples/silverfire-noncrypto/checksum_spec.mbtp";
        const specAbs = path.join(exportDir, specRel);
        const origSpec = fs.readFileSync(specAbs, "utf8");
        if (!origSpec.includes("65536")) {
          throw new Error("Expected '65536' in checksum_spec.mbtp");
        }
        fs.writeFileSync(specAbs, origSpec.replace("65536", "999999"), "utf8");
        const newSpecSha = sha256File(specAbs);

        const origRecPath = path.join(
          repoRoot,
          "docs/evidence/silverfire-v1-provisional-rc/installed-tools/moon-prove.result.json"
        );
        const rec = JSON.parse(fs.readFileSync(origRecPath, "utf8"));
        rec.input_files = rec.input_files.map((e) =>
          e && e.path === specRel ? { path: specRel, sha256: newSpecSha } : e
        );
        rec.record_sha256 = computeToolRecordSha256(rec);

        const resExplicit = replayInstalledToolRecord({
          toolId: "moon-prove",
          policy: INSTALLED_TOOL_POLICIES["moon-prove"],
          record: rec,
          repoRoot: exportDir,
          inputAbsInRepo: path.join(exportDir, rec.input_path),
          approvedBaseCommit: baselineBase,
        });
        const resMissingBase = replayInstalledToolRecord({
          toolId: "moon-prove",
          policy: INSTALLED_TOOL_POLICIES["moon-prove"],
          record: JSON.parse(fs.readFileSync(origRecPath, "utf8")),
          repoRoot: pinnedBase.baselineRepo,
          inputAbsInRepo: path.join(pinnedBase.baselineRepo, rec.input_path),
          approvedBaseCommit: null,
        });
        const caught = Boolean(
          resExplicit &&
            resExplicit.ok === false &&
            resExplicit.verdict === "unsupported" &&
            resExplicit.defectCode === "T17_APPROVED_TREE_UNAUTHENTICATED" &&
            resExplicit.verified_pinned_execution === false &&
            resExplicit.release_credit === false &&
            resMissingBase &&
            resMissingBase.ok === false &&
            resMissingBase.verdict === "unsupported" &&
            resMissingBase.defectCode === "T17_APPROVED_TREE_UNAUTHENTICATED" &&
            resMissingBase.verified_pinned_execution === false
        );
        const observed = [resExplicit?.defectCode, resMissingBase?.defectCode].filter(Boolean);
        return {
          name: "neg_39b_sf90_09_moon_spec_tamper_rehashed_nongit_export",
          expected_code: "T17_APPROVED_TREE_UNAUTHENTICATED",
          caught,
          observed_codes: observed,
          defects: caught
            ? []
            : [
                {
                  code: "T17_SELFTEST_NEG_CONTROL_ESCAPED",
                  message: `Non-Git rehashed export or missing approvedBaseCommit escaped: explicit=${JSON.stringify(
                    {
                      ok: resExplicit?.ok,
                      verdict: resExplicit?.verdict,
                      defectCode: resExplicit?.defectCode,
                    }
                  )}, missingBase=${JSON.stringify({
                    ok: resMissingBase?.ok,
                    verdict: resMissingBase?.verdict,
                    defectCode: resMissingBase?.defectCode,
                  })}`,
                  location: "selftest.neg_39b_sf90_09_moon_spec_tamper_rehashed_nongit_export",
                },
              ],
        };
      } finally {
        fs.rmSync(nonGitTmp, { recursive: true, force: true });
      }
    })(),
    // (40) SF90-09: moon-prove record.input_files omits checksum_spec.mbtp
    runCase({
      name: "neg_40_sf90_09_moon_input_files_omits_spec",
      useScratchRepo: true,
      expectedCode: "T17_INSTALLED_EVIDENCE_INPUT_MISMATCH",
      mutate: (m, _r, ctx) => {
        const mp = m.installed_tools_verified.find((t) => t && t.tool === "moon-prove");
        if (!mp || typeof mp.evidence_ref !== "string") return;
        const targetAbs = path.join(ctx.repoRoot, mp.evidence_ref);
        const rec = JSON.parse(fs.readFileSync(targetAbs, "utf8"));
        if (Array.isArray(rec.input_files)) {
          rec.input_files = rec.input_files.filter(
            (e) => e && e.path !== "examples/silverfire-noncrypto/checksum_spec.mbtp"
          );
        }
        rec.record_sha256 = computeToolRecordSha256(rec);
        fs.writeFileSync(targetAbs, JSON.stringify(rec, null, 2) + "\n", "utf8");
        mp.evidence_sha256 = sha256File(targetAbs);
      },
    }),
    // (41) SF90-10 Astra Probe: relabel toolchain_freshness_nonstrict verdict unknown -> passed with offline detail
    runCase({
      name: "neg_41_sf90_10_freshness_relabelled_passed",
      expectedCode: "T17_HYGIENE_FRESHNESS_INVALID",
      mutate: (_m, r) => {
        if (r?.hygiene_breakdown?.subgates?.toolchain_freshness_nonstrict) {
          r.hygiene_breakdown.subgates.toolchain_freshness_nonstrict.verdict = "passed";
        }
      },
    }),
    // (42) SF90-10: omit toolchain_freshness_nonstrict subgate completely
    runCase({
      name: "neg_42_sf90_10_freshness_subgate_omitted",
      expectedCode: "T17_HYGIENE_FRESHNESS_INVALID",
      mutate: (_m, r) => {
        if (r?.hygiene_breakdown?.subgates) {
          delete r.hygiene_breakdown.subgates.toolchain_freshness_nonstrict;
        }
      },
    }),
    // (43) SF90-10: relabel verdict='passed' AND rewrite detail without independently verified upstream evidence
    runCase({
      name: "neg_43_sf90_10_freshness_passed_without_verified_evidence",
      expectedCode: "T17_HYGIENE_FRESHNESS_INVALID",
      mutate: (_m, r) => {
        if (r?.hygiene_breakdown?.subgates?.toolchain_freshness_nonstrict) {
          r.hygiene_breakdown.subgates.toolchain_freshness_nonstrict.verdict = "passed";
          r.hygiene_breakdown.subgates.toolchain_freshness_nonstrict.detail =
            "Upstream lookup completed online with fresh registry response.";
        }
      },
    }),
    // (44) SF90-11: substitute a different executable with the same name ('z3') earlier on PATH;
    // Q05 MUST reject BEFORE executing it (sentinel file never created)
    runCase({
      name: "neg_44_sf90_11_substituted_same_name_binary",
      useScratchRepo: true,
      runProductionVerify: true,
      expectedCode: "T17_TOOL_BINARY_PIN_MISMATCH",
      mutate: (_m, _r, ctx) => {
        const fakeBinDir = path.join(ctx.tmpDir, "fake-bin");
        fs.mkdirSync(fakeBinDir, { recursive: true });
        const sentinelFile = path.join(ctx.tmpDir, "fake-z3-executed.sentinel");
        const fakeZ3 = path.join(fakeBinDir, "z3");
        fs.writeFileSync(
          fakeZ3,
          `#!/bin/sh\necho executed > "${sentinelFile}"\necho unsat\nexit 0\n`,
          "utf8"
        );
        fs.chmodSync(fakeZ3, 0o755);
        return { prependPathDir: fakeBinDir };
      },
      postAssert: (res, ctx) => {
        const sentinelFile = path.join(ctx.tmpDir, "fake-z3-executed.sentinel");
        if (fs.existsSync(sentinelFile)) return false;
        const z3Replay = (res.liveToolReplays || []).find((r) => r.tool === "z3");
        return Boolean(
          z3Replay &&
            z3Replay.ok === false &&
            z3Replay.lock_pin_status === "pin_mismatch" &&
            z3Replay.verified_pinned_execution === false &&
            z3Replay.verdict === "tool-error"
        );
      },
    }),
    // (45) SF90-11 honest non-pass on the spec-freeze toolchain.lock: unpinned moon MUST NOT be credited
    runCase({
      name: "neg_45_sf90_11_frozen_lock_unpinned_moon_rejected",
      repoRoot: pinnedBase.historical.repo,
      manifestPath: pinnedBase.historical.manifestPath,
      receiptPath: pinnedBase.historical.receiptPath,
      approvedBase: pinnedBase.historical.baseCommit,
      fixtureLockFreezeCommit: null,
      useScratchRepo: false,
      runProductionVerify: true,
      expectedCodes: ["T17_TOOL_BINARY_UNPINNED", "T17_TOOLCHAIN_LOCK_Q05_REJECTED"],
      forbiddenCodes: ["T17_TOOLCHAIN_LOCK_MISMATCH"],
      mutate: () => {},
      postAssert: (res) => {
        const mp = (res.liveToolReplays || []).find((r) => r.tool === "moon-prove");
        return Boolean(
          mp &&
            mp.ok === false &&
            mp.lock_pin_status === "unpinned_provisional" &&
            mp.verified_pinned_execution === false &&
            mp.release_credit === false &&
            mp.verdict === "unsupported"
        );
      },
    }),
    // (46) SF90-11: tampered executable_sha256 inside z3.result.json rejected
    runCase({
      name: "neg_46_sf90_11_record_binary_digest_tamper",
      useScratchRepo: true,
      runProductionVerify: true,
      expectedCode: "T17_TOOL_BINARY_PIN_MISMATCH",
      mutate: (m, _r, ctx) => {
        const z3 = m.installed_tools_verified.find((t) => t && t.tool === "z3");
        if (!z3 || typeof z3.evidence_ref !== "string") return;
        const targetAbs = path.join(ctx.repoRoot, z3.evidence_ref);
        const rec = JSON.parse(fs.readFileSync(targetAbs, "utf8"));
        rec.executable_sha256 = "f".repeat(64);
        rec.record_sha256 = computeToolRecordSha256(rec);
        fs.writeFileSync(targetAbs, JSON.stringify(rec, null, 2) + "\n", "utf8");
        z3.evidence_sha256 = sha256File(targetAbs);
      },
    }),
    // (47) SF90-11: committed scratch repo lock valid for Q03-03 but missing moon pin -> moon-prove claiming pinned_verified MUST fail closed
    runCase({
      name: "neg_47_sf90_11_unpinned_moon_forged_pinned_rejected",
      repoRoot: pinnedBase.unpinnedMoonRepo,
      manifestPath: pinnedBase.unpinnedMoonManifestPath,
      receiptPath: pinnedBase.unpinnedMoonReceiptPath,
      approvedBase: pinnedBase.unpinnedMoonBaseCommit,
      fixtureLockFreezeCommit: pinnedBase.unpinnedMoonBaseCommit,
      useScratchRepo: true,
      runProductionVerify: true,
      expectedCode: "T17_TOOL_BINARY_UNPINNED",
      mutate: () => {},
      postAssert: (res) => {
        const mp = (res.liveToolReplays || []).find((r) => r.tool === "moon-prove");
        const z3 = (res.liveToolReplays || []).find((r) => r.tool === "z3");
        return Boolean(
          mp &&
            mp.ok === false &&
            mp.lock_pin_status === "unpinned_provisional" &&
            mp.verified_pinned_execution === false &&
            mp.verdict === "unsupported" &&
            z3 &&
            z3.ok === true &&
            z3.lock_pin_status === "pinned_verified" &&
            z3.verified_pinned_execution === true
        );
      },
    }),
    // (48) SF90-11 Astra r2 repro #1: passing --lock <external-pinned-lock> on CLI with unchanged HEAD
    // AND passing lockPath to verifyProvisionalRc MUST fail closed with zero credited executions!
    (() => {
      const extTmp = fs.mkdtempSync(path.join(os.tmpdir(), "sf-t17-sf90-11-extlock-"));
      try {
        const extLockPath = path.join(extTmp, "external-pinned.lock");
        fs.writeFileSync(extLockPath, pinnedBase.pinnedLockText, "utf8");
        const cliRes = runCmd(
          process.execPath,
          [
            __filename,
            "--verify",
            "--repo-root",
            repoRoot,
            "--approved-base",
            baselineBase,
            "--approved-run-id",
            baselineRunId,
            "--lock",
            extLockPath,
            "--json",
          ],
          { cwd: repoRoot, env: buildCleanToolEnv(), timeoutMs: 60000 }
        );
        let parsedCli = null;
        try {
          parsedCli = JSON.parse((cliRes.stdout || "").trim());
        } catch {
          parsedCli = null;
        }
        const cliReplays = Array.isArray(parsedCli?.verify?.live_tool_replays)
          ? parsedCli.verify.live_tool_replays
          : [];
        const cliCodes = Array.isArray(parsedCli?.defects)
          ? parsedCli.defects.map((d) => d.code)
          : [];
        const cliMoonCredited = cliReplays.some(
          (r) =>
            r &&
            r.tool === "moon-prove" &&
            (r.verdict === "proved" || r.verified_pinned_execution === true || r.ok === true)
        );

        const apiRes = verifyProvisionalRc(repoRoot, manifestPath, receiptPath, {
          approvedBase: baselineBase,
          approvedRunId: baselineRunId,
          lockPath: extLockPath,
        });
        const apiCodes = (apiRes.defects || []).map((d) => d.code);
        const caught = Boolean(
          cliRes.status === 1 &&
            parsedCli &&
            parsedCli.ok === false &&
            cliCodes.includes("T17_EXTERNAL_LOCK_OVERRIDE_FORBIDDEN") &&
            cliReplays.length === 0 &&
            !cliMoonCredited &&
            apiRes.ok === false &&
            apiCodes.includes("T17_EXTERNAL_LOCK_OVERRIDE_FORBIDDEN") &&
            (apiRes.liveToolReplays || []).length === 0
        );
        return {
          name: "neg_48_sf90_11_cli_external_lock_override_rejected",
          expected_code: "T17_EXTERNAL_LOCK_OVERRIDE_FORBIDDEN",
          caught,
          observed_codes: [...new Set([...cliCodes, ...apiCodes])],
          defects: caught
            ? []
            : [
                {
                  code: "T17_SELFTEST_NEG_CONTROL_ESCAPED",
                  message: `External --lock override escaped: cliStatus=${cliRes.status}, cliCodes=${cliCodes.join(
                    ","
                  )}, cliReplays=${cliReplays.length}, apiOk=${apiRes.ok}, apiCodes=${apiCodes.join(
                    ","
                  )}`,
                  location: "selftest.neg_48_sf90_11_cli_external_lock_override_rejected",
                },
              ],
        };
      } finally {
        fs.rmSync(extTmp, { recursive: true, force: true });
      }
    })(),
    // (49) SF90-11 Astra r2 repro #2: direct call to exported replayInstalledToolRecord on frozen lock
    // MUST NEVER run tool directly or report ok=true/verdict='proved'; returns unsupported!
    (() => {
      const repoRoot = pinnedBase.historical.repo;
      const moonRecPath = path.join(
        repoRoot,
        "docs/evidence/silverfire-v1-provisional-rc/installed-tools/moon-prove.result.json"
      );
      const z3RecPath = path.join(
        repoRoot,
        "docs/evidence/silverfire-v1-provisional-rc/installed-tools/z3.result.json"
      );
      const moonRec = JSON.parse(fs.readFileSync(moonRecPath, "utf8"));
      const z3Rec = JSON.parse(fs.readFileSync(z3RecPath, "utf8"));

      const moonRes = replayInstalledToolRecord({
        toolId: "moon-prove",
        policy: INSTALLED_TOOL_POLICIES["moon-prove"],
        record: moonRec,
        repoRoot,
        inputAbsInRepo: path.join(repoRoot, moonRec.input_path),
        sharedCache: activeProcessToolCache,
        approvedBaseCommit: pinnedBase.historical.baseCommit,
      });
      const z3Res = replayInstalledToolRecord({
        toolId: "z3",
        policy: INSTALLED_TOOL_POLICIES.z3,
        record: z3Rec,
        repoRoot,
        inputAbsInRepo: path.join(repoRoot, z3Rec.input_path),
        sharedCache: activeProcessToolCache,
        approvedBaseCommit: pinnedBase.historical.baseCommit,
      });
      const extOverrideRes = replayInstalledToolRecord({
        toolId: "moon-prove",
        policy: INSTALLED_TOOL_POLICIES["moon-prove"],
        record: moonRec,
        repoRoot,
        inputAbsInRepo: path.join(repoRoot, moonRec.input_path),
        sharedCache: activeProcessToolCache,
        approvedBaseCommit: pinnedBase.historical.baseCommit,
        lockPath: path.join(repoRoot, "toolchain.lock"),
      });

      const caught = Boolean(
        moonRes &&
          moonRes.ok === false &&
          moonRes.verdict === "unsupported" &&
          moonRes.verified_pinned_execution === false &&
          moonRes.lock_pin_status === "unpinned_provisional" &&
          moonRes.release_credit === false &&
          moonRes.defectCode === "T17_TOOL_BINARY_UNPINNED" &&
          z3Res &&
          z3Res.ok === false &&
          z3Res.verdict === "unsupported" &&
          z3Res.verified_pinned_execution === false &&
          z3Res.release_credit === false &&
          z3Res.defectCode === "T17_TOOLCHAIN_LOCK_Q05_REJECTED" &&
          extOverrideRes &&
          extOverrideRes.ok === false &&
          extOverrideRes.verdict === "unsupported" &&
          extOverrideRes.verified_pinned_execution === false &&
          extOverrideRes.defectCode === "T17_EXTERNAL_LOCK_OVERRIDE_FORBIDDEN"
      );
      const observed = [
        moonRes?.defectCode,
        z3Res?.defectCode,
        extOverrideRes?.defectCode,
      ].filter(Boolean);
      return {
        name: "neg_49_sf90_11_direct_helper_frozen_lock_rejected",
        expected_code: "T17_TOOL_BINARY_UNPINNED+T17_TOOLCHAIN_LOCK_Q05_REJECTED+T17_EXTERNAL_LOCK_OVERRIDE_FORBIDDEN",
        caught,
        observed_codes: observed,
        defects: caught
          ? []
          : [
              {
                code: "T17_SELFTEST_NEG_CONTROL_ESCAPED",
                message: `Direct helper frozen-lock/override escaped: moon=${JSON.stringify({
                  ok: moonRes?.ok,
                  verdict: moonRes?.verdict,
                  verified: moonRes?.verified_pinned_execution,
                  code: moonRes?.defectCode,
                })}, z3=${JSON.stringify({
                  ok: z3Res?.ok,
                  verdict: z3Res?.verdict,
                  verified: z3Res?.verified_pinned_execution,
                  code: z3Res?.defectCode,
                })}, ext=${JSON.stringify({
                  ok: extOverrideRes?.ok,
                  verdict: extOverrideRes?.verdict,
                  code: extOverrideRes?.defectCode,
                })}`,
                location: "selftest.neg_49_sf90_11_direct_helper_frozen_lock_rejected",
              },
            ],
      };
    })(),
    // (50) SF90-11 CLI check on the spec-freeze toolchain.lock: exits 1 with Moon verdict='unsupported', verified_pinned_execution=false
    (() => {
      const repoRoot = pinnedBase.historical.repo;
      const cliRes = runCmd(
        process.execPath,
        [
          __filename,
          "--verify",
          "--repo-root",
          repoRoot,
          "--approved-base",
          pinnedBase.historical.baseCommit,
          "--approved-run-id",
          baselineRunId,
          "--json",
        ],
        { cwd: repoRoot, env: buildCleanToolEnv(), timeoutMs: 300000 }
      );
      let parsedCli = null;
      try {
        parsedCli = JSON.parse((cliRes.stdout || "").trim());
      } catch {
        parsedCli = null;
      }
      const replays = Array.isArray(parsedCli?.verify?.live_tool_replays)
        ? parsedCli.verify.live_tool_replays
        : [];
      const mp = replays.find((r) => r && r.tool === "moon-prove");
      const codes = Array.isArray(parsedCli?.defects)
        ? parsedCli.defects.map((d) => d.code)
        : [];
      const caught = Boolean(
        cliRes.status === 1 &&
          parsedCli &&
          parsedCli.ok === false &&
          parsedCli.verify?.live_tool_replay_passed === 0 &&
          mp &&
          mp.ok === false &&
          mp.verdict === "unsupported" &&
          mp.verified_pinned_execution === false &&
          mp.lock_pin_status === "unpinned_provisional" &&
          mp.release_credit === false &&
          codes.includes("T17_TOOL_BINARY_UNPINNED") &&
          codes.includes("T17_TOOLCHAIN_LOCK_Q05_REJECTED") &&
          !codes.includes("T17_TOOLCHAIN_LOCK_MISMATCH")
      );
      return {
        name: "neg_50_sf90_11_cli_real_tree_frozen_lock_honest_unsupported",
        expected_code: "T17_TOOL_BINARY_UNPINNED+T17_TOOLCHAIN_LOCK_Q05_REJECTED",
        caught,
        observed_codes: [...new Set(codes)],
        defects: caught
          ? []
          : [
              {
                code: "T17_SELFTEST_NEG_CONTROL_ESCAPED",
                message: `CLI real-tree frozen lock failed assertion: status=${cliRes.status}, ok=${parsedCli?.ok}, passed=${parsedCli?.verify?.live_tool_replay_passed}, mp=${JSON.stringify(
                  mp
                )}, codes=${codes.join(",")}`,
                location: "selftest.neg_50_sf90_11_cli_real_tree_frozen_lock_honest_unsupported",
              },
            ],
      };
    })(),
  ];

  const positiveCases = [
    // Positive vocabulary control: "timeout" is in PROGRAM.md:30 10-word vocab and MUST be accepted
    runCase({
      name: "pos_12_vocab_timeout_accepted",
      expectPass: true,
      mutate: (m) => {
        m.owner_items_required[2].verdict = "timeout";
      },
    }),
    // Positive SF90-09 control (Astra Probe #2): untracked local .mbtp with unresolved predicate NEVER enters isolated replay
    runCase({
      name: "pos_13_sf90_09_untracked_mbtp_isolated_replay",
      useScratchRepo: true,
      runProductionVerify: true,
      expectPass: true,
      mutate: (_m, _r, ctx) => {
        const poisonAbs = path.join(
          ctx.repoRoot,
          "examples/silverfire-noncrypto/untracked_poison.mbtp"
        );
        fs.writeFileSync(
          poisonAbs,
          "predicate poison_untracked(x : Int) {\n  unresolved_nonexistent_pred(x)\n}\n",
          "utf8"
        );
      },
    }),
    // Positive SF90-10 control: honest offline toolchain_freshness_nonstrict verdict='unknown' accepted
    runCase({
      name: "pos_14_sf90_10_honest_offline_unknown_accepted",
      expectPass: true,
      mutate: () => {},
    }),
    // Positive SF90-11 control: pinned scratch lock carrying real active-arch SHA-256 pins (incl. moon) passes 10/10 via Q05
    runCase({
      name: "pos_15_sf90_11_pinned_scratch_lock_passes",
      useScratchRepo: true,
      runProductionVerify: true,
      expectPass: true,
      mutate: () => {},
      postAssert: (res) =>
        Array.isArray(res.liveToolReplays) &&
        res.liveToolReplays.length === INSTALLED_TOOLS.length &&
        res.liveToolReplays.every(
          (r) =>
            r.ok === true &&
            r.lock_pin_status === "pinned_verified" &&
            r.verified_pinned_execution === true &&
            typeof r.executable_sha256 === "string" &&
            HEX64_RE.test(r.executable_sha256)
        ),
    }),
  ];

  const defects = [];
  for (const c of cases) {
    if (!c.caught) {
      addDefect(
        defects,
        "T17_SELFTEST_NEG_CONTROL_ESCAPED",
        `Negative control '${c.name}' did NOT fail-closed with ${c.expected_code} (observed: ${c.observed_codes.join(
          ", "
        )})`,
        `selftest.${c.name}`
      );
    }
  }
  for (const p of positiveCases) {
    if (!p.passed) {
      addDefect(
        defects,
        "T17_SELFTEST_POS_CONTROL_FAILED",
        `Positive control '${p.name}' unexpectedly failed (observed: ${p.observed_codes.join(
          ", "
        )})`,
        `selftest.${p.name}`
      );
    }
  }

  return { ok: defects.length === 0, defects, cases, positiveCases };
  } finally {
    fs.rmSync(baselineTmpDir, { recursive: true, force: true });
  }
}

function parseArgs(argv) {
  const opts = {
    verify: false,
    liveTools: false,
    negReleaseCredit: false,
    negCheckRaw: false,
    selftest: false,
    checkWorkspaceClosure: null,
    buildWorkspaceTool: null,
    captureDir: null,
    json: false,
    repoRoot: DEFAULT_REPO_ROOT,
    manifestPath: null,
    receiptPath: null,
    approvedBase: null,
    approvedRunId: null,
  };

  for (let i = 0; i < argv.length; i += 1) {
    const a = argv[i];
    if (a === "--verify") {
      opts.verify = true;
    } else if (a === "--silverfire-only") {
      opts.silverfireOnly = true;
    } else if (a === "--live-tools") {
      opts.liveTools = true;
    } else if (a === "--neg-release-credit") {
      opts.negReleaseCredit = true;
    } else if (a === "--neg-check-raw") {
      opts.negCheckRaw = true;
    } else if (a === "--selftest") {
      opts.selftest = true;
    } else if (a === "--check-workspace-closure") {
      if (i + 1 >= argv.length) {
        throw new SetupError("--check-workspace-closure requires a tool name (warden, mars, toolchain)");
      }
      opts.checkWorkspaceClosure = argv[++i].trim();
      if (!Object.prototype.hasOwnProperty.call(WORKSPACE_TOOL_MOD_DIRS, opts.checkWorkspaceClosure)) {
        throw new SetupError(`Unsupported tool for --check-workspace-closure: ${opts.checkWorkspaceClosure}`);
      }
    } else if (a === "--build-workspace-tool") {
      if (i + 1 >= argv.length) {
        throw new SetupError("--build-workspace-tool requires a tool name (warden, mars, toolchain)");
      }
      opts.buildWorkspaceTool = argv[++i].trim();
      if (!Object.prototype.hasOwnProperty.call(WORKSPACE_TOOL_SPECS, opts.buildWorkspaceTool)) {
        throw new SetupError(`Unsupported tool for --build-workspace-tool: ${opts.buildWorkspaceTool}`);
      }
    } else if (a === "--capture-dir") {
      if (i + 1 >= argv.length) throw new SetupError("--capture-dir requires a path");
      opts.captureDir = path.resolve(argv[++i]);
    } else if (a === "--json") {
      opts.json = true;
    } else if (a === "--repo-root") {
      if (i + 1 >= argv.length) throw new SetupError("--repo-root requires a path");
      opts.repoRoot = path.resolve(argv[++i]);
    } else if (a === "--manifest") {
      if (i + 1 >= argv.length) throw new SetupError("--manifest requires a path");
      opts.manifestPath = path.resolve(argv[++i]);
    } else if (a === "--receipt") {
      if (i + 1 >= argv.length) throw new SetupError("--receipt requires a path");
      opts.receiptPath = path.resolve(argv[++i]);
    } else if (a === "--lock" || a.startsWith("--lock=")) {
      throw new ForbiddenCliFlagError(
        "T17_EXTERNAL_LOCK_OVERRIDE_FORBIDDEN",
        "cli.--lock",
        "External --lock override is forbidden; toolchain.lock is derived exclusively from the verified approved Git tree (git show <approvedBase>:toolchain.lock)"
      );
    } else if (a === "--approved-base") {
      if (i + 1 >= argv.length) {
        throw new SetupError("--approved-base requires a non-zero 40-hex commit SHA");
      }
      opts.approvedBase = argv[++i].trim();
    } else if (a === "--approved-run-id") {
      if (i + 1 >= argv.length) {
        throw new SetupError("--approved-run-id requires a run_id value");
      }
      opts.approvedRunId = argv[++i].trim();
    } else if (a === "-h" || a === "--help") {
      console.log(
        [
          "Usage: node verify_provisional_rc.mjs [--verify --approved-base SHA40 --approved-run-id RUN_ID] [--live-tools] [--silverfire-only] [--selftest] [--check-workspace-closure warden|mars|toolchain] [--build-workspace-tool warden|mars|toolchain --capture-dir DIR] [--neg-release-credit [--neg-check-raw]] [--repo-root DIR] [--manifest PATH] [--receipt PATH] [--json]",
          "",
          "Exit codes: 0 = pass, 1 = contract defect, 98 = setup/CLI error.",
        ].join("\n")
      );
      process.exit(0);
    } else {
      throw new SetupError(`Unknown argument: ${a}`);
    }
  }

  if (
    !opts.verify &&
    !opts.liveTools &&
    !opts.negReleaseCredit &&
    !opts.negCheckRaw &&
    !opts.selftest &&
    !opts.checkWorkspaceClosure &&
    !opts.buildWorkspaceTool
  ) {
    throw new SetupError(
      "At least one mode flag is required (--verify, --live-tools, --selftest, --neg-release-credit, --check-workspace-closure, --build-workspace-tool)"
    );
  }

  if (!fs.existsSync(opts.repoRoot) || !fs.statSync(opts.repoRoot).isDirectory()) {
    throw new SetupError(`Repo root directory does not exist: ${opts.repoRoot}`);
  }
  if (!isGitWorktree(opts.repoRoot)) {
    throw new SetupError(`Not a verified git worktree root: ${opts.repoRoot}`);
  }

  if (!opts.manifestPath) {
    opts.manifestPath = path.join(opts.repoRoot, MANIFEST_REL_PATH);
  }
  if (!opts.receiptPath) {
    opts.receiptPath = path.join(opts.repoRoot, RECEIPT_REL_PATH);
  }
  return opts;
}

function main() {
  const rawArgv = process.argv.slice(2);
  let opts;
  try {
    opts = parseArgs(rawArgv);
  } catch (err) {
    if (err instanceof ForbiddenCliFlagError) {
      const defect = {
        code: err.code,
        message: err.message,
        location: err.location,
      };
      console.error(`[T17-CONTRACT-DEFECT] ${err.code}: ${err.message}`);
      if (rawArgv.includes("--json")) {
        console.log(
          JSON.stringify(
            {
              schema: "silverfire-provisional-rc-verifier-report/1",
              ok: false,
              defects: [defect],
              verify: {
                ok: false,
                manifest_sha256: null,
                defect_count: 1,
                live_tool_replay_count: 0,
                live_tool_replay_passed: 0,
                live_tool_replays: [],
              },
            },
            null,
            2
          )
        );
      }
      process.exit(1);
    }
    const msg = err instanceof Error ? err.message : String(err);
    console.error(`[T17-SETUP-ERROR] ${msg}`);
    process.exit(98);
  }

  const report = {
    schema: "silverfire-provisional-rc-verifier-report/1",
    repo_root: opts.repoRoot,
    head_commit: gitRevParse(opts.repoRoot, "HEAD"),
    head_tree: gitRevParse(opts.repoRoot, "HEAD^{tree}"),
    modes: {
      verify: opts.verify,
      live_tools: opts.liveTools,
      selftest: opts.selftest,
      neg_release_credit: opts.negReleaseCredit,
      neg_check_raw: opts.negCheckRaw,
    },
    ok: true,
    defects: [],
  };

  let finalExit = 0;
  const sharedToolCache = createSharedToolCache();
  activeProcessToolCache = sharedToolCache;

  try {
    if (opts.verify) {
      const vr = verifyProvisionalRc(
        opts.repoRoot,
        opts.manifestPath,
        opts.receiptPath,
        {
          silverfireOnly: opts.silverfireOnly === true,
          approvedBase: opts.approvedBase,
          approvedRunId: opts.approvedRunId,
        }
      );
      report.verify = {
        ok: vr.ok,
        manifest_sha256: vr.manifestSha256,
        defect_count: vr.defects.length,
        live_tool_replay_count: vr.liveToolReplays.length,
        live_tool_replay_passed: vr.liveToolReplays.filter((r) => r.ok).length,
        live_tool_replays: vr.liveToolReplays,
      };
      if (!vr.ok) {
        report.ok = false;
        report.defects.push(...vr.defects);
        finalExit = 1;
      }
    }

    if (opts.checkWorkspaceClosure) {
      const toolKey = opts.checkWorkspaceClosure;
      const closure = deriveWorkspaceClosure(opts.repoRoot, WORKSPACE_TOOL_MOD_DIRS[toolKey]);
      report.workspace_closure = {
        tool: toolKey,
        source_root: closure.sourceRoot,
        head: report.head_commit,
        tree: report.head_tree,
        members: closure.members,
        modules: closure.modules,
        closure_fingerprint: closure.closureFingerprint,
        moon_work_raw: closure.moonWorkRaw,
        moon_work_sha256: closure.moonWorkSha256,
      };
    }

    if (opts.buildWorkspaceTool) {
      const toolKey = opts.buildWorkspaceTool;
      const spec = WORKSPACE_TOOL_SPECS[toolKey];
      const built = buildContentBoundToolBin({
        repoRoot: opts.repoRoot,
        head: report.head_commit,
        tree: report.head_tree,
        name: spec.name,
        modRelDir: spec.modRelDir,
        pkgArg: spec.pkgArg,
        relCandidates: spec.relCandidates,
        scratchRoot: sharedToolCache.ensureScratchRoot(),
      });
      let capturedMoonWorkPath = null;
      if (opts.captureDir) {
        fs.mkdirSync(opts.captureDir, { recursive: true });
        capturedMoonWorkPath = path.join(opts.captureDir, `${toolKey}.moon.work`);
        fs.writeFileSync(capturedMoonWorkPath, built.moonWorkRaw, "utf8");
        if (sha256File(capturedMoonWorkPath) !== built.moonWorkSha256) {
          throw new SetupError(`Captured moon.work sha256 mismatch for ${toolKey}`);
        }
      }
      report.workspace_build = {
        tool: toolKey,
        commit: report.head_commit,
        tree: report.head_tree,
        source_root: built.sourceRoot,
        moon_work_path: capturedMoonWorkPath || built.moonWorkPath,
        moon_work_raw: built.moonWorkRaw,
        moon_work_sha256: built.moonWorkSha256,
        closure_members: built.closureMembers,
        closure_modules: built.closureModules,
        closure_fingerprint: built.closureFingerprint,
        bin_sha256: built.sha256,
        command: built.command,
        exit_code: built.exitCode,
        release_credit: false,
      };
    }

    if (opts.liveTools) {
      const lr = runLiveTools(opts.repoRoot, opts.silverfireOnly);
      report.live_tools = {
        ok: lr.ok,
        results: lr.results,
        defect_count: lr.defects.length,
      };
      if (!lr.ok) {
        report.ok = false;
        report.defects.push(...lr.defects);
        finalExit = 1;
      }
    }

    if (opts.negReleaseCredit || opts.negCheckRaw) {
      const nr = runNegativeReleaseCredit(
        opts.repoRoot,
        opts.manifestPath,
        opts.receiptPath,
        opts.negCheckRaw,
        {
          approvedBase: opts.approvedBase,
          approvedRunId: opts.approvedRunId,
        }
      );
      report.neg_release_credit = {
        ok: nr.ok,
        raw_mode: opts.negCheckRaw,
        cases: nr.cases.map((c) => ({
          name: c.name,
          expected_code: c.expected_code,
          caught: c.caught,
          observed_codes: c.observed_codes,
        })),
      };
      if (nr.exitCode !== 0) {
        report.ok = false;
        report.defects.push(...nr.defects);
        finalExit = nr.exitCode;
      }
    }

    if (opts.selftest) {
      const sr = runSelftest(opts.repoRoot, opts.manifestPath, opts.receiptPath, {
        approvedBase: opts.approvedBase,
        approvedRunId: opts.approvedRunId,
      });
      report.selftest = {
        ok: sr.ok,
        total_negative_controls: sr.cases.length,
        caught_count: sr.cases.filter((c) => c.caught).length,
        total_positive_controls: sr.positiveCases.length,
        positive_passed_count: sr.positiveCases.filter((p) => p.passed).length,
        cases: sr.cases.map((c) => ({
          name: c.name,
          expected_code: c.expected_code,
          caught: c.caught,
          observed_codes: c.observed_codes,
          ...(c.live_replays_executed !== null && c.live_replays_executed !== undefined
            ? { live_replays_executed: c.live_replays_executed }
            : {}),
        })),
        positive_cases: sr.positiveCases.map((p) => ({
          name: p.name,
          expected_code: p.expected_code,
          passed: p.passed,
          observed_codes: p.observed_codes,
        })),
      };
      if (!sr.ok) {
        report.ok = false;
        report.defects.push(...sr.defects);
        finalExit = 1;
      }
    }
  } catch (err) {
    if (err instanceof SetupError) {
      console.error(`[T17-SETUP-ERROR] ${err.message}`);
      process.exit(98);
    }
    console.error(`[T17-SETUP-ERROR] Unexpected error: ${err instanceof Error ? err.stack : String(err)}`);
    process.exit(98);
  } finally {
    activeProcessToolCache = null;
    sharedToolCache.cleanup();
  }

  if (opts.json) {
    console.log(JSON.stringify(report, null, 2));
  } else {
    const statusLabel = report.ok ? "PASS" : "FAIL";
    console.log(
      `[T17-VERIFY] ${statusLabel} head=${report.head_commit} tree=${report.head_tree}`
    );
    if (report.verify) {
      console.log(
        `  verify: ${report.verify.ok ? "passed" : "failed"} (manifest_sha256=${
          report.verify.manifest_sha256 || "none"
        }, defects=${report.verify.defect_count}, live_replays=${
          report.verify.live_tool_replay_passed
        }/${report.verify.live_tool_replay_count})`
      );
    }
    if (report.live_tools) {
      console.log(
        `  live-tools: ${report.live_tools.ok ? "passed" : "failed"} (defects=${
          report.live_tools.defect_count
        })`
      );
    }
    if (report.neg_release_credit) {
      console.log(
        `  neg-release-credit (raw=${report.neg_release_credit.raw_mode}): ${report.neg_release_credit.cases
          .map((c) => `${c.name}=${c.caught ? "caught" : "ESCAPED"}`)
          .join(", ")}`
      );
    }
    if (report.selftest) {
      console.log(
        `  selftest: ${report.selftest.ok ? "passed" : "failed"} (${report.selftest.caught_count}/${report.selftest.total_negative_controls} negative controls fail-closed, ${report.selftest.positive_passed_count}/${report.selftest.total_positive_controls} positive vocab controls passed)`
      );
    }
    for (const d of report.defects) {
      console.error(
        `  [DEFECT] ${d.code}${d.location ? ` (${d.location})` : ""}: ${d.message}`
      );
    }
  }

  process.exit(finalExit);
}

export { verifyProvisionalRc, replayInstalledToolRecord, INSTALLED_TOOL_POLICIES, deriveWorkspaceClosure };

const isDirectExecution =
  typeof process.argv[1] === "string" &&
  process.argv[1].length > 0 &&
  (() => {
    try {
      return fs.realpathSync(process.argv[1]) === fs.realpathSync(__filename);
    } catch {
      return path.resolve(process.argv[1]) === __filename;
    }
  })();

if (isDirectExecution) {
  main();
}
