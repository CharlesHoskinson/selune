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

const MANIFEST_SCHEMA = "silverfire-provisional-rc-manifest/1";
const RECEIPT_SCHEMA = "silverfire-provisional-rc-gate-receipt/1";
const SPEC_FREEZE_COMMIT = "5fce11014e92d2cd8b20af2d8c8cbb4f295a335d";

const OUTCOME_VOCABULARY = new Set([
  "proved",
  "passed",
  "failed",
  "disproved",
  "timed_out",
  "unsupported",
  "unknown",
  "stale",
  "invalid",
  "skipped",
]);

const PASSING_OUTCOMES = new Set(["proved", "passed"]);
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

const REQUIRED_UNINSTALLED_TOOLS = [
  "apalache",
  "jasminc",
  "easycrypt",
  "binsec",
  "why3",
];

const REQUIRED_INSTALLED_TOOLS = [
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

const ACTIVE_MARS_LEDGERS = [
  "libs/coordinator/obligations.mars",
  "spec/SELUNE.mars",
  "examples/silverfire-noncrypto/obligations.mars",
  "examples/silverfire-noncrypto/trust_catalog.mars",
];

const FROZEN_SILVERFIRE_LEDGER = "spec/SILVERFIRE.mars";

const HEX40_RE = /^[0-9a-f]{40}$/;
const HEX64_RE = /^[0-9a-f]{64}$/;

class SetupError extends Error {
  constructor(message) {
    super(message);
    this.name = "SetupError";
  }
}

function sha256File(filePath) {
  const data = fs.readFileSync(filePath);
  return crypto.createHash("sha256").update(data).digest("hex");
}

function normalizePath(p) {
  return String(p || "").replace(/\/+$/, "");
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

function addDefect(defects, code, message, location = "") {
  defects.push({ code, message, location });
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
      if (typeof v !== "string" || !OUTCOME_VOCABULARY.has(v)) {
        addDefect(
          defects,
          "T17_INVALID_OUTCOME_VOCABULARY",
          `Verdict '${String(v)}' is not in the closed 10-word Silverfire outcome vocabulary`,
          loc
        );
      }
    }
    checkOutcomeVocabularyRecursive(v, loc, defects);
  }
}

function extractEntriesById(collection, idKeys = ["id", "task_id", "tool", "name"]) {
  const map = new Map();
  if (Array.isArray(collection)) {
    for (const item of collection) {
      if (typeof item === "string") {
        map.set(item, { id: item });
      } else if (item && typeof item === "object") {
        const key = idKeys.find((k) => typeof item[k] === "string" && item[k].length > 0);
        if (key) {
          map.set(item[key], item);
        }
      }
    }
  } else if (collection && typeof collection === "object") {
    for (const [k, v] of Object.entries(collection)) {
      if (v && typeof v === "object" && !Array.isArray(v)) {
        map.set(k, { id: k, ...v });
      } else {
        map.set(k, { id: k, value: v });
      }
    }
  }
  return map;
}

function validateManifest(manifest, repoRoot, defects) {
  if (!manifest || typeof manifest !== "object" || Array.isArray(manifest)) {
    addDefect(
      defects,
      "T17_MANIFEST_INVALID_JSON",
      "provisional-rc-manifest.json must be a JSON object",
      "manifest"
    );
    return;
  }

  // 1. Schema & provisional/no-release-credit invariants
  if (manifest.schema !== MANIFEST_SCHEMA) {
    addDefect(
      defects,
      "T17_MANIFEST_SCHEMA_MISMATCH",
      `Expected schema '${MANIFEST_SCHEMA}', got '${String(manifest.schema)}'`,
      "manifest.schema"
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
  if (manifest.tag_created !== false) {
    addDefect(
      defects,
      "T17_TAG_CREATED_FORBIDDEN",
      "tag_created must be boolean false (T17 must not create git tags)",
      "manifest.tag_created"
    );
  }
  if (manifest.provisional_host_label !== "host=tyr provisional") {
    addDefect(
      defects,
      "T17_HOST_LABEL_INVALID",
      `Expected provisional_host_label 'host=tyr provisional', got '${String(
        manifest.provisional_host_label
      )}'`,
      "manifest.provisional_host_label"
    );
  }

  // 2. Base integration commit & tree
  const baseCommit = manifest.base_integration_commit;
  const baseTree = manifest.base_integration_tree;
  if (typeof baseCommit !== "string" || !HEX40_RE.test(baseCommit)) {
    addDefect(
      defects,
      "T17_BASE_COMMIT_INVALID",
      `base_integration_commit must be a 40-hex commit SHA, got '${String(baseCommit)}'`,
      "manifest.base_integration_commit"
    );
  } else {
    if (!gitIsAncestor(repoRoot, baseCommit)) {
      addDefect(
        defects,
        "T17_BASE_COMMIT_NOT_ANCESTOR",
        `base_integration_commit ${baseCommit} is not an ancestor of HEAD`,
        "manifest.base_integration_commit"
      );
    }
    const actualBaseTree = gitRevParse(repoRoot, `${baseCommit}^{tree}`);
    if (
      typeof baseTree !== "string" ||
      !HEX40_RE.test(baseTree) ||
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
    }
  }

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
    const diffCommitted = gitRun(repoRoot, [
      "diff",
      "--name-only",
      SPEC_FREEZE_COMMIT,
      "HEAD",
      "--",
      ...REQUIRED_FROZEN_PATHS,
    ]);
    const diffWorktree = gitRun(repoRoot, [
      "diff",
      "--name-only",
      SPEC_FREEZE_COMMIT,
      "--",
      ...REQUIRED_FROZEN_PATHS,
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

  // 6. Pinned artifacts SHA-256 verification
  const pinnedMap = extractEntriesById(manifest.pinned_artifacts, ["path", "file", "id"]);
  for (const rel of REQUIRED_PINNED_ARTIFACTS) {
    if (!pinnedMap.has(rel)) {
      addDefect(
        defects,
        "T17_PINNED_ARTIFACT_MISSING",
        `Required pinned artifact '${rel}' missing from manifest.pinned_artifacts`,
        `manifest.pinned_artifacts.${rel}`
      );
    }
  }
  for (const [rel, entry] of pinnedMap.entries()) {
    const expectedSha =
      typeof entry.sha256 === "string"
        ? entry.sha256
        : typeof entry.value === "string"
        ? entry.value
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
    const absPath = path.join(repoRoot, rel);
    if (!fs.existsSync(absPath)) {
      addDefect(
        defects,
        "T17_PINNED_SHA256_MISMATCH",
        `Pinned artifact '${rel}' does not exist on disk`,
        `manifest.pinned_artifacts.${rel}`
      );
      continue;
    }
    const liveSha = sha256File(absPath);
    if (liveSha !== expectedSha) {
      addDefect(
        defects,
        "T17_PINNED_SHA256_MISMATCH",
        `Pinned artifact '${rel}' sha256 mismatch: manifest=${expectedSha}, live=${liveSha}`,
        `manifest.pinned_artifacts.${rel}`
      );
    }
  }

  // 7. Blocked tasks (T15b, T18) must be present and NOT credited/completed
  const blockedMap = extractEntriesById(manifest.blocked_tasks, ["id", "task_id"]);
  for (const reqBlocked of REQUIRED_BLOCKED_TASKS) {
    const entry = blockedMap.get(reqBlocked);
    if (!entry) {
      addDefect(
        defects,
        "T17_OWNER_CREDIT_FORBIDDEN",
        `Required owner-blocked task '${reqBlocked}' is missing from manifest.blocked_tasks`,
        `manifest.blocked_tasks.${reqBlocked}`
      );
      continue;
    }
    if (
      typeof entry.status === "string" &&
      COMPLETED_STATUSES.has(entry.status.toLowerCase())
    ) {
      addDefect(
        defects,
        "T17_OWNER_CREDIT_FORBIDDEN",
        `Blocked task '${reqBlocked}' must not be marked '${entry.status}'`,
        `manifest.blocked_tasks.${reqBlocked}.status`
      );
    }
    if (typeof entry.verdict === "string" && PASSING_OUTCOMES.has(entry.verdict)) {
      addDefect(
        defects,
        "T17_OWNER_CREDIT_FORBIDDEN",
        `Blocked task '${reqBlocked}' must not claim passing verdict '${entry.verdict}'`,
        `manifest.blocked_tasks.${reqBlocked}.verdict`
      );
    }
    if (entry.release_credit_claimed === true) {
      addDefect(
        defects,
        "T17_OWNER_CREDIT_FORBIDDEN",
        `Blocked task '${reqBlocked}' must not claim release_credit_claimed=true`,
        `manifest.blocked_tasks.${reqBlocked}.release_credit_claimed`
      );
    }
  }

  // 8. Owner holds (all five T-OWN-01..05)
  const holdsMap = extractEntriesById(manifest.owner_holds, ["id", "task_id"]);
  for (const holdId of REQUIRED_OWNER_HOLDS) {
    const entry = holdsMap.get(holdId);
    if (!entry) {
      addDefect(
        defects,
        "T17_OWNER_HOLD_MISSING",
        `Required owner hold '${holdId}' is missing from manifest.owner_holds`,
        `manifest.owner_holds.${holdId}`
      );
      continue;
    }
    if (
      typeof entry.status === "string" &&
      COMPLETED_STATUSES.has(entry.status.toLowerCase())
    ) {
      addDefect(
        defects,
        "T17_OWNER_CREDIT_FORBIDDEN",
        `Owner hold '${holdId}' must not be marked '${entry.status}'`,
        `manifest.owner_holds.${holdId}.status`
      );
    }
    if (typeof entry.verdict === "string" && PASSING_OUTCOMES.has(entry.verdict)) {
      addDefect(
        defects,
        "T17_OWNER_CREDIT_FORBIDDEN",
        `Owner hold '${holdId}' must not claim passing verdict '${entry.verdict}'`,
        `manifest.owner_holds.${holdId}.verdict`
      );
    }
    if (entry.release_credit_claimed === true) {
      addDefect(
        defects,
        "T17_OWNER_CREDIT_FORBIDDEN",
        `Owner hold '${holdId}' must not claim release_credit_claimed=true`,
        `manifest.owner_holds.${holdId}.release_credit_claimed`
      );
    }
  }

  // 9. Owner items required (frozen spec, legacy MARS, stale branches)
  const itemsMap = extractEntriesById(manifest.owner_items_required, ["id", "item_id"]);
  for (const itemId of REQUIRED_OWNER_ITEMS) {
    if (!itemsMap.has(itemId)) {
      addDefect(
        defects,
        "T17_OWNER_ITEM_MISSING",
        `Required owner item '${itemId}' is missing from manifest.owner_items_required`,
        `manifest.owner_items_required.${itemId}`
      );
    }
  }

  // 10. Uninstalled tools (all 5, never credited as passed/proved)
  const uninstalledMap = extractEntriesById(manifest.uninstalled_tools_needs_run, [
    "tool",
    "id",
    "name",
  ]);
  for (const tool of REQUIRED_UNINSTALLED_TOOLS) {
    const entry = uninstalledMap.get(tool);
    if (!entry) {
      addDefect(
        defects,
        "T17_UNINSTALLED_TOOL_MISSING",
        `Required uninstalled tool '${tool}' missing from manifest.uninstalled_tools_needs_run`,
        `manifest.uninstalled_tools_needs_run.${tool}`
      );
      continue;
    }
    if (entry.installed === true || entry.release_credit === true) {
      addDefect(
        defects,
        "T17_UNINSTALLED_TOOL_CREDIT_FORBIDDEN",
        `Uninstalled tool '${tool}' must not claim installed=true or release_credit=true`,
        `manifest.uninstalled_tools_needs_run.${tool}`
      );
    }
    if (typeof entry.verdict === "string" && PASSING_OUTCOMES.has(entry.verdict)) {
      addDefect(
        defects,
        "T17_UNINSTALLED_TOOL_CREDIT_FORBIDDEN",
        `Uninstalled tool '${tool}' must not claim passing verdict '${entry.verdict}'`,
        `manifest.uninstalled_tools_needs_run.${tool}.verdict`
      );
    }
  }

  // 11. Installed tools verified (all 10, no uninstalled tools smuggled in)
  const installedMap = extractEntriesById(manifest.installed_tools_verified, [
    "tool",
    "id",
    "name",
  ]);
  for (const tool of REQUIRED_INSTALLED_TOOLS) {
    if (!installedMap.has(tool)) {
      addDefect(
        defects,
        "T17_INSTALLED_TOOL_MISSING",
        `Required installed tool '${tool}' missing from manifest.installed_tools_verified`,
        `manifest.installed_tools_verified.${tool}`
      );
    }
  }
  for (const uninst of REQUIRED_UNINSTALLED_TOOLS) {
    if (installedMap.has(uninst)) {
      addDefect(
        defects,
        "T17_UNINSTALLED_TOOL_CREDIT_FORBIDDEN",
        `Uninstalled tool '${uninst}' must not appear in manifest.installed_tools_verified`,
        `manifest.installed_tools_verified.${uninst}`
      );
    }
  }

  // 12. Closed 10-word Silverfire outcome vocabulary across every verdict field
  checkOutcomeVocabularyRecursive(manifest, "manifest", defects);
}

function validateReceipt(receipt, manifestSha256, defects) {
  if (!receipt || typeof receipt !== "object" || Array.isArray(receipt)) {
    addDefect(
      defects,
      "T17_RECEIPT_INVALID_JSON",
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
  if (receipt.manifest_sha256 !== manifestSha256) {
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

  // MARS fresh checks
  const marsMap = extractEntriesById(receipt.mars_fresh_checks, ["ledger", "path", "id"]);
  for (const ledger of ACTIVE_MARS_LEDGERS) {
    const entry = marsMap.get(ledger);
    if (!entry) {
      addDefect(
        defects,
        "T17_MARS_CHECK_MISSING",
        `Missing mars_fresh_checks entry for active ledger '${ledger}'`,
        `receipt.mars_fresh_checks.${ledger}`
      );
      continue;
    }
    if (entry.verdict !== "passed" || entry.exit_code !== 0) {
      addDefect(
        defects,
        "T17_MARS_CHECK_FAILED",
        `Active ledger '${ledger}' must have verdict='passed' and exit_code=0 (got verdict=${String(
          entry.verdict
        )}, exit_code=${String(entry.exit_code)})`,
        `receipt.mars_fresh_checks.${ledger}`
      );
    }
  }

  const sfEntry = marsMap.get(FROZEN_SILVERFIRE_LEDGER);
  if (!sfEntry) {
    addDefect(
      defects,
      "T17_FROZEN_SILVERFIRE_MARS_MISSING",
      `Missing mars_fresh_checks entry for frozen '${FROZEN_SILVERFIRE_LEDGER}'`,
      `receipt.mars_fresh_checks.${FROZEN_SILVERFIRE_LEDGER}`
    );
  } else {
    const hasE091 =
      sfEntry.diagnostic_code === "MARS-E091" ||
      (Array.isArray(sfEntry.diagnostics) &&
        sfEntry.diagnostics.some((d) => String(d).includes("MARS-E091"))) ||
      (typeof sfEntry.output_excerpt === "string" &&
        sfEntry.output_excerpt.includes("MARS-E091"));
    if (
      sfEntry.verdict !== "failed" ||
      typeof sfEntry.exit_code !== "number" ||
      sfEntry.exit_code === 0 ||
      sfEntry.expected_frozen_failure !== true ||
      !hasE091
    ) {
      addDefect(
        defects,
        "T17_FROZEN_SILVERFIRE_MARS_FALSE_PASS",
        `Frozen '${FROZEN_SILVERFIRE_LEDGER}' must honestly record verdict='failed', non-zero exit_code, expected_frozen_failure=true, and MARS-E091`,
        `receipt.mars_fresh_checks.${FROZEN_SILVERFIRE_LEDGER}`
      );
    }
  }

  // DrWatt validate
  const dw = receipt.drwatt_validate;
  if (
    !dw ||
    typeof dw !== "object" ||
    dw.verdict !== "passed" ||
    dw.exit_code !== 0 ||
    dw.requirements_count !== 333
  ) {
    addDefect(
      defects,
      "T17_DRWATT_RECEIPT_INVALID",
      `drwatt_validate must record verdict='passed', exit_code=0, requirements_count=333`,
      "receipt.drwatt_validate"
    );
  }

  // OpenSpec validate
  const ospec = receipt.openspec_validate;
  if (
    !ospec ||
    typeof ospec !== "object" ||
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
  if (
    !wg ||
    typeof wg !== "object" ||
    wg.verdict !== "passed" ||
    wg.exit_code !== 0 ||
    wg.critical !== 0 ||
    wg.high !== 0 ||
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
  if (!hyg || typeof hyg !== "object" || !hyg.subgates || typeof hyg.subgates !== "object") {
    addDefect(
      defects,
      "T17_HYGIENE_RECEIPT_INVALID",
      "hygiene_breakdown.subgates must be present",
      "receipt.hygiene_breakdown"
    );
  } else {
    const sg = hyg.subgates;
    for (const passingGate of ["warden_gate", "panic_wasm_gc", "wiki_sim", "b8_lint"]) {
      if (!sg[passingGate] || sg[passingGate].verdict !== "passed") {
        addDefect(
          defects,
          "T17_HYGIENE_SUBGATE_INVALID",
          `hygiene_breakdown.subgates.${passingGate}.verdict must be 'passed'`,
          `receipt.hygiene_breakdown.subgates.${passingGate}`
        );
      }
    }
    const ms = sg.mars_repo_sweep;
    if (
      !ms ||
      ms.verdict !== "failed" ||
      ms.total_ledgers !== 34 ||
      ms.passed_count !== 13 ||
      ms.failed_count !== 21 ||
      ms.frozen_silverfire_failed_count !== 1 ||
      ms.preexisting_non_silverfire_failed_count !== 20 ||
      ms.passed_count + ms.failed_count !== ms.total_ledgers ||
      ms.frozen_silverfire_failed_count + ms.preexisting_non_silverfire_failed_count !==
        ms.failed_count
    ) {
      addDefect(
        defects,
        "T17_HYGIENE_MARS_SWEEP_INVALID",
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

  checkOutcomeVocabularyRecursive(receipt, "receipt", defects);
}

function validateBundleFiles(repoRoot, manifestPath, receiptPath) {
  const defects = [];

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
  if (defects.length > 0) {
    return { ok: false, defects, manifest: null, receipt: null, manifestSha256: null };
  }

  let manifest = null;
  let receipt = null;
  let manifestSha256 = null;
  try {
    manifestSha256 = sha256File(manifestPath);
    manifest = JSON.parse(fs.readFileSync(manifestPath, "utf8"));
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
  } catch (err) {
    addDefect(
      defects,
      "T17_RECEIPT_INVALID_JSON",
      `Failed to parse receipt JSON: ${err.message}`,
      receiptPath
    );
  }

  if (manifest !== null) {
    validateManifest(manifest, repoRoot, defects);
  }
  if (receipt !== null && manifestSha256 !== null) {
    validateReceipt(receipt, manifestSha256, defects);
  }

  return {
    ok: defects.length === 0,
    defects,
    manifest,
    receipt,
    manifestSha256,
  };
}

function isBinaryFresh(binPath, watchDir) {
  if (!fs.existsSync(binPath)) return false;
  let binStat;
  try {
    binStat = fs.statSync(binPath);
    fs.accessSync(binPath, fs.constants.X_OK);
  } catch {
    return false;
  }
  const stack = [watchDir];
  while (stack.length > 0) {
    const dir = stack.pop();
    let entries;
    try {
      entries = fs.readdirSync(dir, { withFileTypes: true });
    } catch {
      continue;
    }
    for (const ent of entries) {
      if (
        ent.name === "_build" ||
        ent.name === "target" ||
        ent.name === ".mooncakes" ||
        ent.name === ".git"
      ) {
        continue;
      }
      const full = path.join(dir, ent.name);
      if (ent.isDirectory()) {
        stack.push(full);
      } else if (
        ent.name.endsWith(".mbt") ||
        ent.name.endsWith(".c") ||
        ent.name === "moon.pkg" ||
        ent.name === "moon.pkg.json" ||
        ent.name === "moon.mod" ||
        ent.name === "moon.mod.json" ||
        ent.name === "moon.work"
      ) {
        try {
          if (fs.statSync(full).mtimeMs > binStat.mtimeMs) {
            return false;
          }
        } catch {
          return false;
        }
      }
    }
  }
  return true;
}

function resolveOrBuildReadOnlyBin({
  repoRoot,
  envVar,
  modRelDir,
  pkgArg,
  relCandidates,
  scratchRoot,
  createdMooncakesDirs,
}) {
  if (process.env[envVar] && fs.existsSync(process.env[envVar])) {
    return { bin: process.env[envVar], prebuilt: true };
  }
  const modDir = path.join(repoRoot, modRelDir);
  for (const rel of relCandidates) {
    const existing = path.join(modDir, "_build", "native", "release", "build", rel);
    if (isBinaryFresh(existing, modDir)) {
      return { bin: existing, prebuilt: true };
    }
  }
  // Build into isolated temp dir outside the repo so the worktree stays clean.
  const targetDir = path.join(scratchRoot, path.basename(modRelDir));
  fs.mkdirSync(targetDir, { recursive: true });
  const env = buildToolEnv({ SELUNE_RELEASE_BUILD: "1" });
  delete env.MOON_CC_WRAPPER;

  const mooncakesDir = path.join(modDir, ".mooncakes");
  const mooncakesExisted = fs.existsSync(mooncakesDir);
  const useFrozen =
    fs.existsSync(path.join(modDir, "moon.lock")) ||
    fs.existsSync(path.join(mooncakesDir, ".moon-lock")) ||
    fs.existsSync(path.join(mooncakesDir, "moonbitlang")) ||
    process.env.SELUNE_OFFLINE === "1";

  const buildArgs = ["build"];
  if (useFrozen) buildArgs.push("--frozen");
  buildArgs.push("--target", "native", "--debug", "--target-dir", targetDir, pkgArg);

  const res = runCmd("moon", buildArgs, { cwd: modDir, env, timeoutMs: 300000 });
  if (!mooncakesExisted && fs.existsSync(mooncakesDir)) {
    createdMooncakesDirs.push(mooncakesDir);
  }
  if (res.status !== 0) {
    throw new SetupError(
      `Failed to build ${modRelDir} into temp scratch (${targetDir}), rc=${res.status}:\n${res.stderr || res.stdout}`
    );
  }
  for (const rel of relCandidates) {
    const built = path.join(targetDir, "native", "debug", "build", rel);
    if (fs.existsSync(built)) {
      return { bin: built, prebuilt: false };
    }
  }
  throw new SetupError(
    `Built ${modRelDir} into ${targetDir} but executable not found at expected paths: ${relCandidates.join(
      ", "
    )}`
  );
}

function runLiveTools(repoRoot) {
  const defects = [];
  const results = {};
  const scratchRoot = fs.mkdtempSync(path.join(os.tmpdir(), "sf-t17-live-"));
  const createdMooncakesDirs = [];
  const env = buildToolEnv();

  try {
    // 1. Resolve or build native libs/mars binary without leaving repo artifacts
    const marsResolved = resolveOrBuildReadOnlyBin({
      repoRoot,
      envVar: "T17_MARS_BIN",
      modRelDir: "libs/mars",
      pkgArg: "cmd",
      relCandidates: [
        "hoskinson/agentic_mars/cmd/cmd.exe",
        "cmd/cmd.exe",
      ],
      scratchRoot,
      createdMooncakesDirs,
    });

    results.mars_fresh_checks = {};
    for (const ledger of ACTIVE_MARS_LEDGERS) {
      const absLedger = path.join(repoRoot, ledger);
      const r = runCmd(marsResolved.bin, ["check", absLedger, "--fresh"], {
        cwd: repoRoot,
        env,
      });
      results.mars_fresh_checks[ledger] = {
        exit_code: r.status,
        verdict: r.status === 0 ? "passed" : "failed",
        summary: (r.stdout || r.stderr).trim().split("\n").slice(-1)[0] || "",
      };
      if (r.status !== 0) {
        addDefect(
          defects,
          "T17_LIVE_MARS_CHECK_FAILED",
          `Live mars check --fresh failed for '${ledger}' (rc=${r.status}): ${(
            r.stderr || r.stdout
          ).trim()}`,
          `live.mars.${ledger}`
        );
      }
    }

    // Negative live check on frozen spec/SILVERFIRE.mars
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

    // 4. Live warden gate with SELUNE_WARDEN_SCRATCH_DIR=/dev/shm
    const wardenResolved = resolveOrBuildReadOnlyBin({
      repoRoot,
      envVar: "T17_WARDEN_BIN",
      modRelDir: "libs/warden",
      pkgArg: "cmd/selune_warden",
      relCandidates: [
        "hoskinson/selune_warden/cmd/selune_warden/selune_warden.exe",
        "cmd/selune_warden/selune_warden.exe",
      ],
      scratchRoot,
      createdMooncakesDirs,
    });
    const wgRes = wardenResolved.prebuilt && !process.env.T17_WARDEN_BIN
      ? runCmd(path.join(repoRoot, "bin/selune"), ["warden", "gate"], {
          cwd: repoRoot,
          env,
        })
      : runCmd(wardenResolved.bin, ["gate", "--root", repoRoot], {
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
      prebuilt_used: wardenResolved.prebuilt,
      summary: wgCombined.trim().split("\n").slice(0, 3).join(" | "),
    };
    if (wgRes.status !== 0 || !wgZeroCritHigh) {
      addDefect(
        defects,
        "T17_LIVE_WARDEN_GATE_FAILED",
        `Live warden gate failed or reported non-zero critical/high (rc=${wgRes.status}): ${wgCombined.trim()}`,
        "live.warden_gate"
      );
    }
  } finally {
    fs.rmSync(scratchRoot, { recursive: true, force: true });
    for (const dir of createdMooncakesDirs) {
      fs.rmSync(dir, { recursive: true, force: true });
    }
  }

  return { ok: defects.length === 0, defects, results };
}

function runMutatedCase({
  repoRoot,
  manifestPath,
  receiptPath,
  name,
  mutate,
  expectedCode,
}) {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "sf-t17-neg-"));
  try {
    const manifestObj = JSON.parse(fs.readFileSync(manifestPath, "utf8"));
    const receiptObj = JSON.parse(fs.readFileSync(receiptPath, "utf8"));
    mutate(manifestObj, receiptObj);

    const tmpManifest = path.join(tmpDir, "provisional-rc-manifest.json");
    const tmpReceipt = path.join(tmpDir, "gate-verification-receipt.json");
    fs.writeFileSync(tmpManifest, JSON.stringify(manifestObj, null, 2) + "\n", "utf8");
    // Re-bind receipt.manifest_sha256 unless the test intentionally mutates it
    if (receiptObj && typeof receiptObj === "object" && !receiptObj.__keep_manifest_sha256) {
      receiptObj.manifest_sha256 = sha256File(tmpManifest);
    }
    if (receiptObj && "__keep_manifest_sha256" in receiptObj) {
      delete receiptObj.__keep_manifest_sha256;
    }
    fs.writeFileSync(tmpReceipt, JSON.stringify(receiptObj, null, 2) + "\n", "utf8");

    const res = validateBundleFiles(repoRoot, tmpManifest, tmpReceipt);
    const matched = !res.ok && res.defects.some((d) => d.code === expectedCode);
    return {
      name,
      expected_code: expectedCode,
      caught: matched,
      observed_codes: res.defects.map((d) => d.code),
      defects: res.defects,
    };
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
}

function runNegativeReleaseCredit(repoRoot, manifestPath, receiptPath, rawMode) {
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

  const c1 = runMutatedCase({
    repoRoot,
    manifestPath,
    receiptPath,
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

function runSelftest(repoRoot, manifestPath, receiptPath) {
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
    };
  }

  const cases = [
    // (a1) release_credit_claimed: true
    runMutatedCase({
      repoRoot,
      manifestPath,
      receiptPath,
      name: "neg_a1_release_credit_claimed_true",
      expectedCode: "T17_OWNER_CREDIT_FORBIDDEN",
      mutate: (m) => {
        m.release_credit_claimed = true;
      },
    }),
    // (a2) T18-release-credit-gate removed from blocked_tasks
    runMutatedCase({
      repoRoot,
      manifestPath,
      receiptPath,
      name: "neg_a2_t18_removed_from_blocked_tasks",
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
    }),
    // (b) missing T-OWN-02-jasmin-recheck-compute
    runMutatedCase({
      repoRoot,
      manifestPath,
      receiptPath,
      name: "neg_b_missing_t_own_02",
      expectedCode: "T17_OWNER_HOLD_MISSING",
      mutate: (m) => {
        if (Array.isArray(m.owner_holds)) {
          m.owner_holds = m.owner_holds.filter(
            (h) =>
              (typeof h === "string" ? h : h?.id || h?.task_id) !==
              "T-OWN-02-jasmin-recheck-compute"
          );
        }
      },
    }),
    // (c) tampered frozen artifact SHA-256
    runMutatedCase({
      repoRoot,
      manifestPath,
      receiptPath,
      name: "neg_c_tampered_frozen_artifact_sha256",
      expectedCode: "T17_PINNED_SHA256_MISMATCH",
      mutate: (m) => {
        if (Array.isArray(m.pinned_artifacts)) {
          for (const entry of m.pinned_artifacts) {
            if (entry && entry.path === "toolchain.lock" && typeof entry.sha256 === "string") {
              entry.sha256 = (entry.sha256[0] === "0" ? "1" : "0") + entry.sha256.slice(1);
            }
          }
        } else if (m.pinned_artifacts && m.pinned_artifacts["toolchain.lock"]) {
          const cur = m.pinned_artifacts["toolchain.lock"];
          if (typeof cur === "string") {
            m.pinned_artifacts["toolchain.lock"] =
              (cur[0] === "0" ? "1" : "0") + cur.slice(1);
          } else if (typeof cur.sha256 === "string") {
            cur.sha256 = (cur.sha256[0] === "0" ? "1" : "0") + cur.sha256.slice(1);
          }
        }
      },
    }),
    // (d1) illegal outcome vocabulary word "green" in manifest
    runMutatedCase({
      repoRoot,
      manifestPath,
      receiptPath,
      name: "neg_d1_illegal_outcome_vocab_green",
      expectedCode: "T17_INVALID_OUTCOME_VOCABULARY",
      mutate: (m) => {
        m.integration_verdict = "green";
      },
    }),
    // (d2) illegal outcome vocabulary word "verified" in receipt
    runMutatedCase({
      repoRoot,
      manifestPath,
      receiptPath,
      name: "neg_d2_illegal_outcome_vocab_verified",
      expectedCode: "T17_INVALID_OUTCOME_VOCABULARY",
      mutate: (_m, r) => {
        if (r.warden_gate && typeof r.warden_gate === "object") {
          r.warden_gate.verdict = "verified";
        } else {
          r.overall_verdict = "verified";
        }
      },
    }),
    // (e) spec/SILVERFIRE.mars falsely marked "passed"
    runMutatedCase({
      repoRoot,
      manifestPath,
      receiptPath,
      name: "neg_e_silverfire_mars_false_pass",
      expectedCode: "T17_FROZEN_SILVERFIRE_MARS_FALSE_PASS",
      mutate: (_m, r) => {
        if (Array.isArray(r.mars_fresh_checks)) {
          for (const entry of r.mars_fresh_checks) {
            if (entry && entry.ledger === FROZEN_SILVERFIRE_LEDGER) {
              entry.verdict = "passed";
              entry.exit_code = 0;
            }
          }
        } else if (
          r.mars_fresh_checks &&
          r.mars_fresh_checks[FROZEN_SILVERFIRE_LEDGER]
        ) {
          r.mars_fresh_checks[FROZEN_SILVERFIRE_LEDGER].verdict = "passed";
          r.mars_fresh_checks[FROZEN_SILVERFIRE_LEDGER].exit_code = 0;
        }
      },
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

  return { ok: defects.length === 0, defects, cases };
}

function parseArgs(argv) {
  const opts = {
    verify: false,
    liveTools: false,
    negReleaseCredit: false,
    negCheckRaw: false,
    selftest: false,
    json: false,
    repoRoot: DEFAULT_REPO_ROOT,
    manifestPath: null,
    receiptPath: null,
  };

  for (let i = 0; i < argv.length; i += 1) {
    const a = argv[i];
    if (a === "--verify") {
      opts.verify = true;
    } else if (a === "--live-tools") {
      opts.liveTools = true;
    } else if (a === "--neg-release-credit") {
      opts.negReleaseCredit = true;
    } else if (a === "--neg-check-raw") {
      opts.negCheckRaw = true;
    } else if (a === "--selftest") {
      opts.selftest = true;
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
    } else if (a === "-h" || a === "--help") {
      console.log(
        [
          "Usage: node verify_provisional_rc.mjs [--verify] [--live-tools] [--selftest] [--neg-release-credit [--neg-check-raw]] [--repo-root DIR] [--manifest PATH] [--receipt PATH] [--json]",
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
    !opts.selftest
  ) {
    throw new SetupError(
      "At least one mode flag is required (--verify, --live-tools, --selftest, --neg-release-credit)"
    );
  }

  if (!fs.existsSync(opts.repoRoot) || !fs.statSync(opts.repoRoot).isDirectory()) {
    throw new SetupError(`Repo root directory does not exist: ${opts.repoRoot}`);
  }
  const gitCheck = gitRun(opts.repoRoot, ["rev-parse", "--is-inside-work-tree"]);
  if (gitCheck.status !== 0 || gitCheck.stdout.trim() !== "true") {
    throw new SetupError(`Not a git worktree: ${opts.repoRoot}`);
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
  let opts;
  try {
    opts = parseArgs(process.argv.slice(2));
  } catch (err) {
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

  try {
    if (opts.verify) {
      const vr = validateBundleFiles(
        opts.repoRoot,
        opts.manifestPath,
        opts.receiptPath
      );
      report.verify = {
        ok: vr.ok,
        manifest_sha256: vr.manifestSha256,
        defect_count: vr.defects.length,
      };
      if (!vr.ok) {
        report.ok = false;
        report.defects.push(...vr.defects);
        finalExit = 1;
      }
    }

    if (opts.liveTools) {
      const lr = runLiveTools(opts.repoRoot);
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
        opts.negCheckRaw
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
      const sr = runSelftest(opts.repoRoot, opts.manifestPath, opts.receiptPath);
      report.selftest = {
        ok: sr.ok,
        total_negative_controls: sr.cases.length,
        caught_count: sr.cases.filter((c) => c.caught).length,
        cases: sr.cases.map((c) => ({
          name: c.name,
          expected_code: c.expected_code,
          caught: c.caught,
          observed_codes: c.observed_codes,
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
        }, defects=${report.verify.defect_count})`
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
        `  selftest: ${report.selftest.ok ? "passed" : "failed"} (${report.selftest.caught_count}/${report.selftest.total_negative_controls} negative controls fail-closed)`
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

main();
