#!/usr/bin/env node
/**
 * Selûne (MoonBit Agentic Platform) — Thin Stateless MCP 2026-07-28 Server (Sec 17)
 *
 * Security & Protocol Hardening (P0-13, P1-09, SEP-2243, MCP 2026-07-28):
 * - Zero in-memory session state (`Mcp-Session-Id` retired; stateless horizontal scaling).
 * - Strict HTTP `Origin` validation (rejects disallowed Origin with HTTP 403).
 * - Client Bearer token authorization (`--auth-token` / `MCP_AUTH_TOKEN`, mandatory for
 *   non-loopback bind; constant-time comparison; HTTP 401 on unauthorized requests).
 * - Canonicalized repository root allowlist (`--allow-repo`, defaults to `[opts.repo]`);
 *   every requested `repo`, `plan_path`, `knowledge_dir`, `out`, `out_pb` MUST stay inside
 *   an allowed root (otherwise rejected with HTTP 403 / JSON-RPC `-32020`).
 * - Required MCP 2026-07-28 HTTP headers (`MCP-Protocol-Version`, `Mcp-Method`, and
 *   `Mcp-Name` for `tools/call`) enforced with HTTP 400 + JSON-RPC `-32020`; `Accept`
 *   checked (HTTP 406 on incompatible media types).
 * - Bounded request body size (`--max-body-bytes`, default 1 MiB -> HTTP 413), execution
 *   timeout (`--exec-timeout-ms`, default 120s), writable private scratch dir fallback
 *   (read-only `/mnt/ai-scratch` never crashes a replica), and top-level async error boundary.
 */

import { execFile } from "node:child_process";
import { createHash, randomUUID, timingSafeEqual } from "node:crypto";
import fs from "node:fs";
import http from "node:http";
import os from "node:os";
import path from "node:path";
import readline from "node:readline";
import { fileURLToPath } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const PLATFORM_ROOT = path.resolve(__dirname, "..", "..", "..");
const DEFAULT_AGENTIC_BIN =
  process.env.AGENTIC_BIN || path.join(PLATFORM_ROOT, "libs", "cli", "bin", "agentic");

const PROTOCOL_VERSION = "2026-07-28";
const SUPPORTED_VERSIONS = new Set(["2026-07-28", "2025-11-25", "2025-06-18", "2025-03-26"]);
const TRUSTED_WIKI_TOOL = path.join(PLATFORM_ROOT, "llm-wiki", "tools", "wiki-tool");
const TOOLS_TTL_MS = 300000;
const TOOLS_CACHE_SCOPE = "global";
const ERR_HEADER_VALIDATION = -32020;
const ERR_INVALID_PARAMS = -32602;

const LOOPBACK_HOSTS = new Set(["127.0.0.1", "localhost", "::1"]);
const VALID_ROLES = new Set(["read_only", "publisher"]);

// Strictly enumerated read-only tools (fail-closed default: everything else requires `publisher`)
const READ_ONLY_TOOLS = new Set([
  "agentic_context_build",
  "agentic_context_expand",
  "agentic_dependents",
  "agentic_deps",
  "agentic_evidence",
  "agentic_find",
  "agentic_impact",
  "agentic_lock",
  "agentic_metrics",
  "agentic_status",
  "agentic_wiki_index",
  "agentic_wiki_lint",
  "agentic_wiki_query",
]);

// Export tools are read-only when returning stdout JSON, but require `publisher` when writing files (`out`/`out_pb`)
const CONDITIONAL_WRITE_TOOLS = new Set(["agentic_export_ogs", "agentic_export_scip"]);

// Deterministic lexicographically sorted tool catalog (SEP-2549 prompt-cache stable)
const TOOLS = [
  {
    name: "agentic_commit",
    description: "Commit a validated candidate with read-set check, semantic replay, and atomic tree CAS publication.",
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        repo: { type: "string", minLength: 1 },
        candidate: { type: "string", minLength: 1 },
        evidence: { type: "array", items: { type: "string", minLength: 1 } },
      },
      required: ["candidate"],
    },
  },
  {
    name: "agentic_context_build",
    description: "Build a bounded Draft 2020-12 moonbit-context-pack/1 with unified redaction and total token budget.",
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        repo: { type: "string", minLength: 1 },
        task: { type: "string", minLength: 1 },
        revision: { type: "string", minLength: 1 },
        target: { type: "string", minLength: 1 },
        max_depth: { type: "integer", minimum: 0, maximum: 64 },
        max_entities: { type: "integer", minimum: 1, maximum: 10000 },
        token_budget: { type: "integer", minimum: 1, maximum: 1000000 },
        include_knowledge: { type: "boolean" },
        knowledge_dir: { type: "string", minLength: 1 },
        knowledge_stale: { type: "boolean" },
      },
      required: ["task"],
    },
  },
  {
    name: "agentic_context_expand",
    description: "Expand selected pack-scoped handles with unified redaction within the total token budget.",
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        repo: { type: "string", minLength: 1 },
        pack: { type: "string", minLength: 1 },
        handles: { type: "array", items: { type: "string", minLength: 1 }, minItems: 1 },
      },
      required: ["pack", "handles"],
    },
  },
  {
    name: "agentic_dependents",
    description: "Traverse incoming CALLS/DEPENDS_ON dependents of a LogicalDefId.",
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        repo: { type: "string", minLength: 1 },
        revision: { type: "string", minLength: 1 },
        def: { type: "string", minLength: 1 },
        depth: { type: "integer", minimum: 0, maximum: 64 },
      },
      required: ["def"],
    },
  },
  {
    name: "agentic_deps",
    description: "Traverse outgoing CALLS/DEPENDS_ON dependencies of a LogicalDefId.",
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        repo: { type: "string", minLength: 1 },
        revision: { type: "string", minLength: 1 },
        def: { type: "string", minLength: 1 },
        depth: { type: "integer", minimum: 0, maximum: 64 },
      },
      required: ["def"],
    },
  },
  {
    name: "agentic_evidence",
    description: "Query immutable moonbit-evidence/1 records for a candidate, closure, revision, definition, or 'all'.",
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        repo: { type: "string", minLength: 1 },
        subject: { type: "string", minLength: 1 },
      },
      required: ["subject"],
    },
  },
  {
    name: "agentic_export_ogs",
    description: "Export Open Graph Schema 1.1.0 document from the fact store.",
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        repo: { type: "string", minLength: 1 },
        revision: { type: "string", minLength: 1 },
        out: { type: "string", minLength: 1 },
      },
    },
  },
  {
    name: "agentic_export_scip",
    description: "Export SCIP code-intelligence index (JSON and optional protobuf).",
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        repo: { type: "string", minLength: 1 },
        revision: { type: "string", minLength: 1 },
        out: { type: "string", minLength: 1 },
        out_pb: { type: "string", minLength: 1 },
      },
    },
  },
  {
    name: "agentic_find",
    description: "Find semantic definitions by name, type signature, package, or kind.",
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        repo: { type: "string", minLength: 1 },
        revision: { type: "string", minLength: 1 },
        name: { type: "string", minLength: 1 },
        type: { type: "string", minLength: 1 },
        package: { type: "string", minLength: 1 },
        kind: { type: "string", minLength: 1 },
      },
    },
  },
  {
    name: "agentic_impact",
    description: "Compute transitive blast radius, affected packages, and affected non-held-out tests.",
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        repo: { type: "string", minLength: 1 },
        revision: { type: "string", minLength: 1 },
        def: { type: "string", minLength: 1 },
        depth: { type: "integer", minimum: 0, maximum: 64 },
      },
      required: ["def"],
    },
  },
  {
    name: "agentic_lock",
    description: "Inspect pinned toolchain.lock and return canonical ToolchainDigest.",
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        repo: { type: "string", minLength: 1 },
      },
    },
  },
  {
    name: "agentic_metrics",
    description: "Return Sec 18 fleet economics metrics and OpenTelemetry trace statistics.",
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        repo: { type: "string", minLength: 1 },
      },
    },
  },
  {
    name: "agentic_propose",
    description: "Apply a typed EditPlan (inline object or file path) in an isolated worktree.",
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        repo: { type: "string", minLength: 1 },
        base: { type: "string", minLength: 1 },
        plan_path: { type: "string", minLength: 1 },
        plan: { type: "object" },
      },
    },
  },
  {
    name: "agentic_publish",
    description: "Materialize exact revision tree, extract compiler facts, persist Draft 2020-12 shards & manifest.",
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        repo: { type: "string", minLength: 1 },
        revision: { type: "string", minLength: 1 },
        knowledge_dir: { type: "string", minLength: 1 },
        knowledge_stale: { type: "boolean" },
      },
    },
  },
  {
    name: "agentic_revert",
    description: "Materialize inverse revert tree candidate; records supersession only after landing.",
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        repo: { type: "string", minLength: 1 },
        revision: { type: "string", minLength: 1 },
      },
      required: ["revision"],
    },
  },
  {
    name: "agentic_status",
    description: "Statelessly poll a validation handle for state, integrity gate, and immutable evidence.",
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        repo: { type: "string", minLength: 1 },
        handle: { type: "string", minLength: 1 },
      },
      required: ["handle"],
    },
  },
  {
    name: "agentic_validate",
    description: "Run hermetic bwrap sandboxed check/test + integrity gate and return a stateless polling handle.",
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        repo: { type: "string", minLength: 1 },
        candidate: { type: "string", minLength: 1 },
        timeout_s: { type: "integer", minimum: 1, maximum: 3600 },
        inject_timeout: { type: "boolean" },
        no_cache: { type: "boolean" },
      },
      required: ["candidate"],
    },
  },
  {
    name: "agentic_wiki_index",
    description: "Read-only catalog of llm-wiki/wiki/index.md pages, section counts, and SIM summary (fail-open, off commit path).",
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        repo: { type: "string", minLength: 1 },
        wiki_dir: { type: "string", minLength: 1 },
      },
    },
  },
  {
    name: "agentic_wiki_lint",
    description: "Read-only structural lint check of llm-wiki/ via the server-owned pure-MoonBit wiki-tool (--json) inside the allowlisted repo root.",
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        repo: { type: "string", minLength: 1 },
        wiki_dir: { type: "string", minLength: 1 },
      },
    },
  },
  {
    name: "agentic_wiki_query",
    description: "Deterministic token-bounded index-first search over llm-wiki/ and SIM.md with [[wikilink]] citations (fail-open).",
    inputSchema: {
      type: "object",
      additionalProperties: false,
      properties: {
        repo: { type: "string", minLength: 1 },
        query: { type: "string", minLength: 1 },
        section: { type: "string", minLength: 1 },
        max_hits: { type: "integer", minimum: 1, maximum: 100 },
        max_tokens: { type: "integer", minimum: 1, maximum: 100000 },
        wiki_dir: { type: "string", minLength: 1 },
      },
      required: ["query"],
    },
  },
];

const TOOLS_BY_NAME = new Map(TOOLS.map((t) => [t.name, t]));

function safeRealpath(p) {
  const abs = path.resolve(String(p));
  try {
    return fs.realpathSync(abs);
  } catch {
    // Walk up until an existing parent can be canonicalized
    const parts = [];
    let cur = abs;
    while (cur !== path.dirname(cur)) {
      if (fs.existsSync(cur)) {
        return path.join(fs.realpathSync(cur), ...parts.reverse());
      }
      parts.push(path.basename(cur));
      cur = path.dirname(cur);
    }
    return abs;
  }
}

function isWithinRoot(targetPath, allowedRoots) {
  const realTarget = safeRealpath(targetPath);
  for (const root of allowedRoots) {
    const realRoot = safeRealpath(root);
    const rel = path.relative(realRoot, realTarget);
    if (rel === "" || (!rel.startsWith("..") && !path.isAbsolute(rel))) {
      return { ok: true, resolved: realTarget };
    }
  }
  return { ok: false, resolved: realTarget };
}

function isPlainObject(v) {
  return v !== null && typeof v === "object" && !Array.isArray(v);
}

function sha256Digest(str) {
  return createHash("sha256").update(String(str), "utf-8").digest();
}

function normalizeRole(rawRole, contextLabel) {
  if (typeof rawRole !== "string" || !VALID_ROLES.has(rawRole)) {
    throw new Error(
      `Invalid RBAC role '${String(rawRole)}' in ${contextLabel} (expected 'read_only' or 'publisher')`
    );
  }
  return rawRole;
}

function normalizePrincipalSpec(raw, fallbackId) {
  if (!isPlainObject(raw)) {
    throw new Error(`Invalid principal definition for '${fallbackId}' (expected object)`);
  }
  const id = typeof raw.id === "string" && raw.id.trim() ? raw.id.trim() : fallbackId;
  const token = raw.token;
  if (typeof token !== "string" || token.length === 0) {
    throw new Error(`Principal '${id}' must define a non-empty string token`);
  }
  const defaultRole = raw.role !== undefined ? normalizeRole(raw.role, `principal '${id}'`) : "read_only";
  const repoGrants = new Map();
  if (raw.repos === undefined || raw.repos === "*") {
    repoGrants.set("*", defaultRole);
  } else if (Array.isArray(raw.repos)) {
    for (const r of raw.repos) {
      if (typeof r !== "string" || r.length === 0) {
        throw new Error(`Principal '${id}' repos array contains non-string path`);
      }
      repoGrants.set(r === "*" ? "*" : safeRealpath(r), defaultRole);
    }
  } else if (isPlainObject(raw.repos)) {
    for (const [repoKey, repoRole] of Object.entries(raw.repos)) {
      if (!repoKey) throw new Error(`Principal '${id}' contains empty repo grant key`);
      const canonical = repoKey === "*" ? "*" : safeRealpath(repoKey);
      repoGrants.set(canonical, normalizeRole(repoRole, `principal '${id}' repo '${repoKey}'`));
    }
  } else {
    throw new Error(`Principal '${id}' repos must be '*', string[], or { repo: role } map`);
  }
  const allowTools = Array.isArray(raw.allow_tools)
    ? new Set(raw.allow_tools.map((t) => String(t)))
    : null;
  const denyTools = Array.isArray(raw.deny_tools)
    ? new Set(raw.deny_tools.map((t) => String(t)))
    : new Set();
  return {
    id,
    tokenDigest: sha256Digest(token),
    defaultRole,
    repoGrants,
    allowTools,
    denyTools,
  };
}

function loadAuthPrincipals(opts) {
  const principals = [];
  if (opts.authPolicyRaw) {
    const trimmed = String(opts.authPolicyRaw).trim();
    let parsed;
    try {
      const jsonText =
        trimmed.startsWith("{") || trimmed.startsWith("[")
          ? trimmed
          : fs.readFileSync(path.resolve(trimmed), "utf-8");
      parsed = JSON.parse(jsonText);
    } catch (err) {
      throw new Error(`Failed to load --auth-policy / MCP_AUTH_POLICY: ${err?.message || String(err)}`);
    }
    if (Array.isArray(parsed)) {
      parsed.forEach((p, idx) => principals.push(normalizePrincipalSpec(p, `principal-${idx}`)));
    } else if (isPlainObject(parsed) && Array.isArray(parsed.principals)) {
      parsed.principals.forEach((p, idx) => principals.push(normalizePrincipalSpec(p, `principal-${idx}`)));
    } else if (isPlainObject(parsed)) {
      // Shorthand: { "<bearer-token>": { id?, role?, repos? } }
      let idx = 0;
      for (const [tok, spec] of Object.entries(parsed)) {
        if (!isPlainObject(spec)) {
          throw new Error(`Invalid token-map entry at index ${idx} in auth policy`);
        }
        principals.push(normalizePrincipalSpec({ ...spec, token: tok }, `principal-${idx}`));
        idx += 1;
      }
    } else {
      throw new Error("Invalid auth policy JSON root (expected { principals: [...] }, array, or token map)");
    }
    if (principals.length === 0) {
      throw new Error("Auth policy defines zero principals");
    }
  }
  // Backwards compatibility: single --auth-token / MCP_AUTH_TOKEN maps to default publisher principal
  if (opts.authToken) {
    principals.push(
      normalizePrincipalSpec(
        {
          id: "default-publisher",
          token: opts.authToken,
          role: "publisher",
          repos: "*",
        },
        "default-publisher"
      )
    );
  }
  return principals;
}

function parseCliOpts(argv) {
  const opts = {
    transport: "stdio",
    host: "127.0.0.1",
    port: 8787,
    repo: process.cwd(),
    allowRepos: [],
    allowOrigins: [],
    authToken: process.env.MCP_AUTH_TOKEN || null,
    authPolicyRaw: process.env.MCP_AUTH_POLICY || null,
    principalRole: process.env.MCP_PRINCIPAL_ROLE || "publisher",
    scratchDir: process.env.MCP_SCRATCH_DIR || null,
    maxBodyBytes: Number(process.env.MCP_MAX_BODY_BYTES || 1048576),
    execTimeoutMs: Number(process.env.MCP_EXEC_TIMEOUT_MS || 120000),
    agenticBin: DEFAULT_AGENTIC_BIN,
    instanceId: process.env.MCP_INSTANCE_ID || `mcp-${process.pid}`,
  };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--transport" && argv[i + 1]) opts.transport = argv[++i];
    else if (a === "--host" && argv[i + 1]) opts.host = argv[++i];
    else if (a === "--port" && argv[i + 1]) opts.port = Number(argv[++i]);
    else if (a === "--repo" && argv[i + 1]) opts.repo = path.resolve(argv[++i]);
    else if (a === "--allow-repo" && argv[i + 1]) opts.allowRepos.push(path.resolve(argv[++i]));
    else if (a === "--allow-origin" && argv[i + 1]) opts.allowOrigins.push(argv[++i]);
    else if (a === "--auth-token" && argv[i + 1]) opts.authToken = argv[++i];
    else if (a === "--auth-policy" && argv[i + 1]) opts.authPolicyRaw = argv[++i];
    else if (a === "--principal-role" && argv[i + 1]) opts.principalRole = argv[++i];
    else if (a === "--scratch-dir" && argv[i + 1]) opts.scratchDir = path.resolve(argv[++i]);
    else if (a === "--max-body-bytes" && argv[i + 1]) opts.maxBodyBytes = Number(argv[++i]);
    else if (a === "--exec-timeout-ms" && argv[i + 1]) opts.execTimeoutMs = Number(argv[++i]);
    else if (a === "--agentic-bin" && argv[i + 1]) opts.agenticBin = path.resolve(argv[++i]);
    else if (a === "--instance-id" && argv[i + 1]) opts.instanceId = argv[++i];
  }
  if (opts.allowRepos.length === 0) {
    opts.allowRepos.push(opts.repo);
  }
  opts.allowRepos = [...new Set(opts.allowRepos.map((r) => safeRealpath(r)))];
  try {
    opts.principalRole = normalizeRole(opts.principalRole, "--principal-role");
    opts.authPrincipals = loadAuthPrincipals(opts);
  } catch (err) {
    process.stderr.write(`ERROR: ${err?.message || String(err)}\n`);
    process.exit(2);
  }
  opts.defaultPrincipal = {
    id: "local-default",
    tokenDigest: null,
    defaultRole: opts.principalRole,
    repoGrants: new Map([["*", opts.principalRole]]),
    allowTools: null,
    denyTools: new Set(),
  };
  return opts;
}

function isOriginAllowed(originHdr, allowOrigins) {
  if (!originHdr) return true; // non-browser HTTP clients omit Origin
  let parsed;
  try {
    parsed = new URL(originHdr);
  } catch {
    return false;
  }
  if (allowOrigins.length > 0) {
    return allowOrigins.includes(parsed.origin);
  }
  // Default: loopback origins only (prevents DNS rebinding & cross-site localhost hijack)
  return (
    (parsed.protocol === "http:" || parsed.protocol === "https:") &&
    LOOPBACK_HOSTS.has(parsed.hostname)
  );
}

function authenticateBearerHeader(authHeader, opts) {
  if (!opts.authPrincipals || opts.authPrincipals.length === 0) {
    return opts.defaultPrincipal;
  }
  if (!authHeader || typeof authHeader !== "string") return null;
  const m = /^Bearer\s+(.+)$/i.exec(authHeader.trim());
  if (!m) return null;
  const providedDigest = sha256Digest(m[1]);
  let matched = null;
  for (const principal of opts.authPrincipals) {
    if (timingSafeEqual(providedDigest, principal.tokenDigest) && matched === null) {
      matched = principal;
    }
  }
  return matched;
}

function requiredRoleForOperation(opName, args) {
  if (opName === "tasks/get") return "read_only";
  if (opName === "tasks/update") return "publisher";
  if (READ_ONLY_TOOLS.has(opName)) return "read_only";
  if (CONDITIONAL_WRITE_TOOLS.has(opName)) {
    if (args && (args.out !== undefined || args.out_pb !== undefined)) {
      return "publisher";
    }
    return "read_only";
  }
  // Fail-closed default: commit/propose/publish/revert/validate/edit/apply and any unknown op require publisher
  return "publisher";
}

function resolvePrincipalRepoGrant(principal, resolvedRepo) {
  let bestRoot = null;
  let bestRole = null;
  let wildcardRole = null;
  for (const [grantRoot, role] of principal.repoGrants.entries()) {
    if (grantRoot === "*") {
      wildcardRole = role;
      continue;
    }
    if (isWithinRoot(resolvedRepo, [grantRoot]).ok) {
      if (bestRoot === null || grantRoot.length > bestRoot.length) {
        bestRoot = grantRoot;
        bestRole = role;
      }
    }
  }
  if (bestRole !== null) {
    return { role: bestRole, grantRoot: bestRoot };
  }
  if (wildcardRole !== null) {
    return { role: wildcardRole, grantRoot: "*" };
  }
  return null;
}

function authorizePrincipalOperation(principal, opts, rawRepo, opName, args) {
  const effectivePrincipal = principal || opts.defaultPrincipal;
  const repoCheck = authorizePathArg("repo", rawRepo || opts.repo, opts.allowRepos);
  if (!repoCheck.ok) return { ok: false, rpcError: repoCheck.rpcError };
  const resolvedRepo = repoCheck.resolved;

  const grant = resolvePrincipalRepoGrant(effectivePrincipal, resolvedRepo);
  if (!grant) {
    return {
      ok: false,
      rpcError: {
        httpStatus: 403,
        code: ERR_HEADER_VALIDATION,
        message: `Forbidden: principal '${effectivePrincipal.id}' is not authorized for repository`,
      },
    };
  }

  if (effectivePrincipal.denyTools && effectivePrincipal.denyTools.has(opName)) {
    return {
      ok: false,
      rpcError: {
        httpStatus: 403,
        code: ERR_HEADER_VALIDATION,
        message: `Forbidden: operation '${opName}' is explicitly denied for principal '${effectivePrincipal.id}'`,
      },
    };
  }
  if (effectivePrincipal.allowTools && !effectivePrincipal.allowTools.has(opName)) {
    return {
      ok: false,
      rpcError: {
        httpStatus: 403,
        code: ERR_HEADER_VALIDATION,
        message: `Forbidden: operation '${opName}' is not in allow_tools for principal '${effectivePrincipal.id}'`,
      },
    };
  }

  const reqRole = requiredRoleForOperation(opName, args);
  if (reqRole === "publisher" && grant.role !== "publisher") {
    return {
      ok: false,
      rpcError: {
        httpStatus: 403,
        code: ERR_HEADER_VALIDATION,
        message: `Forbidden: principal '${effectivePrincipal.id}' with role '${grant.role}' cannot execute mutating operation '${opName}'`,
      },
    };
  }

  return {
    ok: true,
    repo: resolvedRepo,
    principal: effectivePrincipal,
    role: grant.role,
    grantRoot: grant.grantRoot,
  };
}

// Strict recursive JSON Schema validator for MCP tool & task arguments (P1-09)
function validateAgainstSchema(value, schema, fieldPath = "arguments") {
  if (!schema || typeof schema !== "object") return null;
  const expectedType = schema.type;
  if (expectedType === "object") {
    if (!isPlainObject(value)) {
      return `Invalid type for '${fieldPath}': expected object`;
    }
    if (Array.isArray(schema.required)) {
      for (const reqKey of schema.required) {
        if (value[reqKey] === undefined || value[reqKey] === null) {
          return `Missing required argument '${fieldPath === "arguments" ? reqKey : `${fieldPath}.${reqKey}`}'`;
        }
      }
    }
    const props = schema.properties || {};
    for (const [k, v] of Object.entries(value)) {
      const childPath = fieldPath === "arguments" ? k : `${fieldPath}.${k}`;
      if (!Object.prototype.hasOwnProperty.call(props, k)) {
        if (schema.additionalProperties === false) {
          return `Unexpected argument '${childPath}' not permitted by inputSchema`;
        }
        continue;
      }
      if (v === undefined) continue;
      const err = validateAgainstSchema(v, props[k], childPath);
      if (err) return err;
    }
    return null;
  }
  if (expectedType === "string") {
    if (typeof value !== "string") {
      return `Invalid type for '${fieldPath}': expected string`;
    }
    if (typeof schema.minLength === "number" && value.length < schema.minLength) {
      return `Invalid value for '${fieldPath}': string length must be >= ${schema.minLength}`;
    }
    if (typeof schema.maxLength === "number" && value.length > schema.maxLength) {
      return `Invalid value for '${fieldPath}': string length must be <= ${schema.maxLength}`;
    }
    if (Array.isArray(schema.enum) && !schema.enum.includes(value)) {
      return `Invalid value for '${fieldPath}': expected one of [${schema.enum.join(", ")}]`;
    }
    return null;
  }
  if (expectedType === "integer") {
    if (typeof value !== "number" || !Number.isInteger(value) || !Number.isSafeInteger(value)) {
      return `Invalid type for '${fieldPath}': expected integer`;
    }
    if (typeof schema.minimum === "number" && value < schema.minimum) {
      return `Invalid value for '${fieldPath}': expected integer >= ${schema.minimum}`;
    }
    if (typeof schema.maximum === "number" && value > schema.maximum) {
      return `Invalid value for '${fieldPath}': expected integer <= ${schema.maximum}`;
    }
    return null;
  }
  if (expectedType === "number") {
    if (typeof value !== "number" || !Number.isFinite(value)) {
      return `Invalid type for '${fieldPath}': expected finite number`;
    }
    if (typeof schema.minimum === "number" && value < schema.minimum) {
      return `Invalid value for '${fieldPath}': expected number >= ${schema.minimum}`;
    }
    if (typeof schema.maximum === "number" && value > schema.maximum) {
      return `Invalid value for '${fieldPath}': expected number <= ${schema.maximum}`;
    }
    return null;
  }
  if (expectedType === "boolean") {
    if (typeof value !== "boolean") {
      return `Invalid type for '${fieldPath}': expected boolean`;
    }
    return null;
  }
  if (expectedType === "array") {
    if (!Array.isArray(value)) {
      return `Invalid type for '${fieldPath}': expected array`;
    }
    if (typeof schema.minItems === "number" && value.length < schema.minItems) {
      return `Invalid value for '${fieldPath}': array length must be >= ${schema.minItems}`;
    }
    if (typeof schema.maxItems === "number" && value.length > schema.maxItems) {
      return `Invalid value for '${fieldPath}': array length must be <= ${schema.maxItems}`;
    }
    if (schema.items) {
      for (let i = 0; i < value.length; i++) {
        const err = validateAgainstSchema(value[i], schema.items, `${fieldPath}[${i}]`);
        if (err) return err;
      }
    }
    return null;
  }
  return null;
}

function isAcceptHeaderCompatible(acceptHdr) {
  if (!acceptHdr) return true;
  const lower = String(acceptHdr).toLowerCase();
  return lower.includes("application/json") || lower.includes("*/*");
}

function allocateWritableTempFile(opts, repo, prefix) {
  const candidates = [];
  if (opts.scratchDir) candidates.push(opts.scratchDir);
  candidates.push(path.join(repo, ".agentic", "tmp"));
  candidates.push(os.tmpdir());

  for (const base of candidates) {
    try {
      fs.mkdirSync(base, { recursive: true, mode: 0o700 });
      fs.accessSync(base, fs.constants.W_OK);
      const privDir = fs.mkdtempSync(path.join(base, `${prefix}-`));
      return {
        dir: privDir,
        file: path.join(privDir, `plan-${randomUUID()}.json`),
      };
    } catch {
      // Try next writable candidate cleanly without crashing replica
    }
  }
  throw new Error("No writable scratch directory available for inline proposal");
}

function runAgentic(agenticBin, cliArgs, traceparent, timeoutMs) {
  return new Promise((resolve) => {
    const env = { ...process.env };
    if (traceparent) env.TRACEPARENT = traceparent;
    execFile(
      agenticBin,
      cliArgs,
      { env, timeout: timeoutMs, maxBuffer: 16 * 1024 * 1024 },
      (err, stdout, stderr) => {
        const raw = (stdout || "").trim();
        let parsed = null;
        if (raw) {
          try {
            parsed = JSON.parse(raw);
          } catch {
            parsed = { raw_output: raw };
          }
        }
        if (err) {
          resolve({
            ok: false,
            code: typeof err.code === "number" ? err.code : 1,
            data: parsed || { error: (stderr || err.message || "agentic failed").trim() },
          });
        } else {
          resolve({ ok: true, code: 0, data: parsed || {} });
        }
      }
    );
  });
}

function authorizePathArg(label, rawVal, allowedRoots) {
  if (!rawVal) return { ok: true, resolved: null };
  const check = isWithinRoot(rawVal, allowedRoots);
  if (!check.ok) {
    return {
      ok: false,
      rpcError: {
        httpStatus: 403,
        code: ERR_HEADER_VALIDATION,
        message: `Unauthorized ${label} outside configured --allow-repo roots`,
      },
    };
  }
  return { ok: true, resolved: check.resolved };
}

// ---------------------------------------------------------------------------
// Optional, strictly read-only, fail-open llm-wiki/ & SIM handlers
// ---------------------------------------------------------------------------

function resolveConfinedWikiRoot(repo, opts, rawWikiDir) {
  const candidate = rawWikiDir
    ? path.isAbsolute(String(rawWikiDir))
      ? String(rawWikiDir)
      : path.join(repo, String(rawWikiDir))
    : path.join(repo, "llm-wiki");
  // Must stay within BOTH the allowlisted repo roots AND the selected repo itself
  const allowCheck = authorizePathArg("wiki_dir", candidate, opts.allowRepos);
  if (!allowCheck.ok) return allowCheck;
  const repoCheck = isWithinRoot(allowCheck.resolved, [repo]);
  if (!repoCheck.ok) {
    return {
      ok: false,
      rpcError: {
        httpStatus: 403,
        code: ERR_HEADER_VALIDATION,
        message: "Unauthorized wiki_dir path traversal outside repository root",
      },
    };
  }
  return { ok: true, resolved: repoCheck.resolved };
}

function parseWikiIndexMarkdown(indexText) {
  const entries = [];
  let section = "overview";
  for (const rawLine of indexText.split(/\r?\n/)) {
    const line = rawLine.trim();
    if (line.startsWith("## ")) {
      section = line.slice(3).trim().toLowerCase().replace(/\s*\(\d+\)\s*$/, "").trim();
      continue;
    }
    const m = line.match(/^- \[([^\]]+)\]\(([^)]+)\)(?::\s*(.*))?$/);
    if (m) {
      entries.push({
        title: m[1].trim(),
        rel_path: m[2].trim(),
        summary: (m[3] || "").trim(),
        section,
      });
    }
  }
  return entries;
}

function extractWikiLinks(text) {
  const seen = new Set();
  const out = [];
  const re = /\[\[([^\]|#\n]+)(?:[|#][^\]]*)?\]\]/g;
  let m;
  while ((m = re.exec(text)) !== null) {
    const target = m[1].trim();
    if (target && !seen.has(target)) {
      seen.add(target);
      out.push(target);
    }
  }
  return out;
}

function parseSimSummary(wikiRoot) {
  const simPath = path.join(wikiRoot, "SIM.md");
  if (!isWithinRoot(simPath, [wikiRoot]).ok || !fs.existsSync(simPath)) {
    return { present: false, entries: 0, open_warnings: [], lines: [] };
  }
  const text = fs.readFileSync(simPath, "utf-8");
  const rows = [];
  const openWarnings = [];
  for (const rawLine of text.split(/\r?\n/)) {
    const line = rawLine.trim();
    if (!line.startsWith("|")) continue;
    if (/^\|[\s-:|]+\|$/.test(line)) continue;
    const cols = line
      .slice(1, line.endsWith("|") ? -1 : undefined)
      .split("|")
      .map((c) => c.trim());
    if (cols.length >= 2 && cols[0].toLowerCase() !== "id" && cols[0].toLowerCase() !== "entry") {
      rows.push(line);
      if (line.toLowerCase().includes("open") || line.toLowerCase().includes("regressed")) {
        openWarnings.push(`${cols[0]}: ${cols.slice(1, 3).join(" | ")}`);
      }
    }
  }
  return {
    present: true,
    entries: rows.length,
    open_warnings: openWarnings.slice(0, 12),
    lines: rows.slice(0, 20),
  };
}

function handleWikiIndexTool(repo, wikiRoot) {
  const indexPath = path.join(wikiRoot, "wiki", "index.md");
  if (!fs.existsSync(wikiRoot) || !isWithinRoot(indexPath, [wikiRoot]).ok || !fs.existsSync(indexPath)) {
    return {
      status: "unavailable",
      provenance: "llm_wiki_compiled",
      commit_path_affected: false,
      source_wins: true,
      repo,
      page_count: 0,
      sections: {},
      entries: [],
      sim: { present: false, entries: 0, open_warnings: [] },
    };
  }
  const entries = parseWikiIndexMarkdown(fs.readFileSync(indexPath, "utf-8"));
  const sections = {};
  for (const e of entries) {
    sections[e.section] = (sections[e.section] || 0) + 1;
  }
  const sim = parseSimSummary(wikiRoot);
  const logPath = path.join(wikiRoot, "wiki", "log.md");
  let logEntries = 0;
  if (isWithinRoot(logPath, [wikiRoot]).ok && fs.existsSync(logPath)) {
    const logText = fs.readFileSync(logPath, "utf-8");
    logEntries = (logText.match(/^## \[/gm) || []).length;
  }
  return {
    status: "ok",
    provenance: "llm_wiki_compiled",
    commit_path_affected: false,
    source_wins: true,
    repo,
    page_count: entries.length,
    log_entries: logEntries,
    sections,
    entries,
    sim: {
      present: sim.present,
      entries: sim.entries,
      open_warnings: sim.open_warnings,
    },
  };
}

function handleWikiLintTool(repo, wikiRoot, execTimeoutMs) {
  if (!fs.existsSync(wikiRoot) || !isWithinRoot(wikiRoot, [repo]).ok) {
    return Promise.resolve({
      status: "unavailable",
      ok: false,
      read_only: true,
      provenance: "llm_wiki_compiled",
      commit_path_affected: false,
      source_wins: true,
      reason: "llm-wiki directory not present",
    });
  }
  if (!fs.existsSync(TRUSTED_WIKI_TOOL)) {
    return Promise.resolve({
      status: "unavailable",
      ok: false,
      read_only: true,
      provenance: "llm_wiki_compiled",
      commit_path_affected: false,
      source_wins: true,
      reason: "trusted server wiki-tool binary not present",
    });
  }
  return new Promise((resolve) => {
    // Strictly read-only: ALWAYS invoke the server-owned trusted binary (NEVER
    // target-repo scripts) and NEVER pass --write-index!
    execFile(
      TRUSTED_WIKI_TOOL,
      ["lint", "--root", wikiRoot, "--json"],
      {
        cwd: repo,
        timeout: execTimeoutMs,
        maxBuffer: 4 * 1024 * 1024,
        env: {
          PATH: process.env.PATH || "/usr/local/bin:/usr/bin:/bin",
          HOME: process.env.HOME || "",
          LC_ALL: "C",
          TZ: "UTC",
        },
      },
      (err, stdout, stderr) => {
        let report = null;
        try {
          report = JSON.parse(stdout || "{}");
        } catch {
          report = null;
        }
        if (!report || typeof report !== "object") {
          resolve({
            status: "error",
            ok: false,
            read_only: true,
            provenance: "llm_wiki_compiled",
            commit_path_affected: false,
            source_wins: true,
            error: (stderr || stdout || (err && err.message) || "wiki-tool lint failed").trim(),
          });
          return;
        }
        let failureCount = 0;
        const failingCategories = [];
        for (const [k, v] of Object.entries(report)) {
          if (k === "orphans") continue;
          if (Array.isArray(v) && v.length > 0) {
            failureCount += v.length;
            failingCategories.push(k);
          }
        }
        const orphanCount = Array.isArray(report.orphans) ? report.orphans.length : 0;
        resolve({
          status: failureCount === 0 && !err ? "pass" : "fail",
          ok: failureCount === 0 && !err,
          read_only: true,
          provenance: "llm_wiki_compiled",
          commit_path_affected: false,
          source_wins: true,
          failure_count: failureCount,
          failing_categories: failingCategories,
          orphan_count: orphanCount,
          report,
        });
      }
    );
  });
}

function tokenizeQuery(q) {
  const seen = new Set();
  const out = [];
  for (const tok of String(q || "").toLowerCase().split(/[^a-z0-9_-]+/)) {
    if (tok.length >= 2 && !seen.has(tok)) {
      seen.add(tok);
      out.push(tok);
    }
  }
  return out;
}

function handleWikiQueryTool(repo, wikiRoot, args) {
  const query = String(args.query || "").trim();
  const maxHits = Math.max(1, Math.min(20, Number(args.max_hits || 8)));
  const tokenBudget = Math.max(256, Math.min(12000, Number(args.max_tokens || 2500)));
  const sectionFilter = args.section ? String(args.section).trim().toLowerCase() : null;

  const indexPath = path.join(wikiRoot, "wiki", "index.md");
  if (!fs.existsSync(wikiRoot) || !isWithinRoot(indexPath, [wikiRoot]).ok || !fs.existsSync(indexPath)) {
    return {
      status: "unavailable",
      provenance: "llm_wiki_compiled",
      commit_path_affected: false,
      source_wins: true,
      query,
      total_hits: 0,
      returned_hits: 0,
      estimated_tokens: 32,
      token_budget: tokenBudget,
      hits: [],
      sim_matches: [],
    };
  }

  const allEntries = parseWikiIndexMarkdown(fs.readFileSync(indexPath, "utf-8"));
  const entries = sectionFilter ? allEntries.filter((e) => e.section === sectionFilter) : allEntries;
  const qTokens = tokenizeQuery(query);
  const qLower = query.toLowerCase();

  // Load confined pages safely for deterministic index-first + body snippet scoring
  const pageBodies = new Map();
  const wikiDir = path.join(wikiRoot, "wiki");
  for (const e of entries) {
    if (e.rel_path === "log.md") continue;
    const p = path.join(wikiDir, e.rel_path);
    const chk = isWithinRoot(p, [wikiDir]);
    if (chk.ok && fs.existsSync(chk.resolved) && fs.statSync(chk.resolved).isFile()) {
      try {
        pageBodies.set(e.rel_path, fs.readFileSync(chk.resolved, "utf-8"));
      } catch {}
    }
  }

  const docFreq = new Map();
  for (const tok of qTokens) docFreq.set(tok, 0);
  for (const e of entries) {
    const combined = `${e.title} ${e.summary} ${pageBodies.get(e.rel_path) || ""}`.toLowerCase();
    for (const tok of qTokens) {
      if (combined.includes(tok)) docFreq.set(tok, docFreq.get(tok) + 1);
    }
  }

  const scored = [];
  for (const e of entries) {
    const raw = pageBodies.get(e.rel_path) || "";
    const titleLow = e.title.toLowerCase();
    const sumLow = e.summary.toLowerCase();
    const bodyLow = raw.toLowerCase();
    let score = 0;
    if (qLower.length >= 3 && titleLow.includes(qLower)) score += 40;
    if (qLower.length >= 3 && sumLow.includes(qLower)) score += 16;
    for (const tok of qTokens) {
      const df = docFreq.get(tok) || 1;
      const idf = df <= 1 ? 3 : df * 3 <= entries.length ? 2 : 1;
      if (titleLow.includes(tok)) score += 12 * idf;
      if (sumLow.includes(tok)) score += 6 * idf;
      let tf = 0;
      let pos = 0;
      while (tf < 4) {
        const idx = bodyLow.indexOf(tok, pos);
        if (idx < 0) break;
        tf += 1;
        pos = idx + tok.length;
      }
      score += tf * 3 * idf;
    }
    if (score > 0) {
      let snippet = e.summary || e.title;
      for (const ln of raw.split(/\r?\n/)) {
        const t = ln.trim();
        if (t.length < 12 || t.startsWith("#") || t.startsWith("---")) continue;
        const low = t.toLowerCase();
        if (qTokens.some((tok) => low.includes(tok))) {
          snippet = t.length <= 220 ? t : `${t.slice(0, 217)}...`;
          break;
        }
      }
      scored.push({
        rel_path: e.rel_path,
        title: e.title,
        section: e.section,
        score,
        snippet,
        wikilinks: extractWikiLinks(raw).slice(0, 12),
      });
    }
  }
  scored.sort((a, b) => (b.score !== a.score ? b.score - a.score : a.rel_path.localeCompare(b.rel_path)));

  // Search SIM.md for relevant recurring root causes
  const simMatches = [];
  const simPath = path.join(wikiRoot, "SIM.md");
  if (isWithinRoot(simPath, [wikiRoot]).ok && fs.existsSync(simPath)) {
    const simText = fs.readFileSync(simPath, "utf-8");
    for (const rawLine of simText.split(/\r?\n/)) {
      const line = rawLine.trim();
      if (!line || line.startsWith("#") || /^\|[\s-:|]+\|$/.test(line)) continue;
      const low = line.toLowerCase();
      if (qTokens.some((tok) => low.includes(tok))) {
        simMatches.push(line.length <= 220 ? line : `${line.slice(0, 217)}...`);
        if (simMatches.length >= 6) break;
      }
    }
  }

  // Enforce deterministic token budget across returned hits + SIM matches
  const boundedHits = [];
  let usedChars = JSON.stringify({ query, sim_matches: simMatches }).length + 160;
  for (const hit of scored.slice(0, maxHits)) {
    const cost = JSON.stringify(hit).length;
    if (Math.ceil((usedChars + cost) / 4) > tokenBudget && boundedHits.length > 0) {
      break;
    }
    usedChars += cost;
    boundedHits.push(hit);
  }
  return {
    status: "ok",
    provenance: "llm_wiki_compiled",
    commit_path_affected: false,
    source_wins: true,
    repo,
    query,
    total_hits: scored.length,
    returned_hits: boundedHits.length,
    estimated_tokens: Math.ceil(usedChars / 4),
    token_budget: tokenBudget,
    hits: boundedHits,
    sim_matches: simMatches,
  };
}

async function executeToolCall(opts, toolName, rawArgs, traceparent, principal = null) {
  const tool = TOOLS_BY_NAME.get(toolName);
  if (!tool) {
    return {
      rpcError: { httpStatus: 400, code: ERR_INVALID_PARAMS, message: `Unknown tool: ${toolName}` },
    };
  }
  if (rawArgs !== undefined && !isPlainObject(rawArgs)) {
    return {
      rpcError: {
        httpStatus: 400,
        code: ERR_INVALID_PARAMS,
        message: `Invalid arguments for ${toolName}: expected JSON object`,
      },
    };
  }
  const args = rawArgs === undefined ? {} : rawArgs;

  // Validate repo argument type first so malformed types return -32602 before path/RBAC checks
  if (args.repo !== undefined && (typeof args.repo !== "string" || args.repo.length === 0)) {
    return {
      rpcError: {
        httpStatus: 400,
        code: ERR_INVALID_PARAMS,
        message: "Invalid type for 'repo': expected non-empty string",
      },
    };
  }

  // Strictly authorize repository root + per-principal RBAC for operation BEFORE dispatch (P0-13)
  const authz = authorizePrincipalOperation(principal, opts, args.repo || opts.repo, toolName, args);
  if (!authz.ok) return { rpcError: authz.rpcError };
  const repo = authz.repo;

  // Full JSON Schema argument type, bounds, required & additionalProperties validation BEFORE dispatch (P1-09)
  const schemaErr = validateAgainstSchema(args, tool.inputSchema, "arguments");
  if (schemaErr) {
    return {
      rpcError: {
        httpStatus: 400,
        code: ERR_INVALID_PARAMS,
        message: `${schemaErr} (${toolName})`,
      },
    };
  }

  // Verify every extra path argument stays inside BOTH server --allow-repo AND principal's authorized repo
  const principalAllowedRoots = authz.grantRoot === "*" ? opts.allowRepos : [authz.grantRoot];
  for (const pathKey of ["plan_path", "knowledge_dir", "out", "out_pb"]) {
    if (args[pathKey]) {
      const candidate = path.isAbsolute(args[pathKey])
        ? args[pathKey]
        : path.join(repo, args[pathKey]);
      const pchk = authorizePathArg(pathKey, candidate, opts.allowRepos);
      if (!pchk.ok) return { rpcError: pchk.rpcError };
      const prchk = authorizePathArg(pathKey, pchk.resolved, principalAllowedRoots);
      if (!prchk.ok) return { rpcError: prchk.rpcError };
    }
  }

  // Strictly read-only, repo-confined llm-wiki/ tools (bypass agentic CLI; fail-open)
  if (
    toolName === "agentic_wiki_index" ||
    toolName === "agentic_wiki_lint" ||
    toolName === "agentic_wiki_query"
  ) {
    const wchk = resolveConfinedWikiRoot(repo, opts, args.wiki_dir);
    if (!wchk.ok) return { rpcError: wchk.rpcError };
    let data;
    if (toolName === "agentic_wiki_index") {
      data = handleWikiIndexTool(repo, wchk.resolved);
    } else if (toolName === "agentic_wiki_lint") {
      data = await handleWikiLintTool(repo, wchk.resolved, opts.execTimeoutMs);
    } else {
      data = handleWikiQueryTool(repo, wchk.resolved, args);
    }
    return {
      result: {
        content: [{ type: "text", text: JSON.stringify(data, null, 2) }],
        structuredContent: data,
        isError: false,
        _meta: {
          instanceId: opts.instanceId,
          stateless: true,
          traceparent: traceparent || null,
          principal: authz.principal.id,
          role: authz.role,
        },
      },
    };
  }

  const cliArgs = ["--repo", repo];
  if (traceparent) cliArgs.push("--traceparent", traceparent);

  let tempScratch = null;
  try {
    switch (toolName) {
      case "agentic_lock":
        cliArgs.push("lock");
        break;
      case "agentic_publish":
        cliArgs.push("publish");
        if (args.revision) cliArgs.push("--revision", String(args.revision));
        if (args.knowledge_dir) cliArgs.push("--knowledge-dir", String(args.knowledge_dir));
        if (args.knowledge_stale) cliArgs.push("--knowledge-stale");
        break;
      case "agentic_find":
        cliArgs.push("find");
        if (args.revision) cliArgs.push("--revision", String(args.revision));
        if (args.name) cliArgs.push("--name", String(args.name));
        if (args.type) cliArgs.push("--type", String(args.type));
        if (args.package) cliArgs.push("--package", String(args.package));
        if (args.kind) cliArgs.push("--kind", String(args.kind));
        break;
      case "agentic_deps":
      case "agentic_dependents":
      case "agentic_impact":
        cliArgs.push(toolName.replace("agentic_", ""), "--def", String(args.def));
        if (args.revision) cliArgs.push("--revision", String(args.revision));
        if (args.depth !== undefined) cliArgs.push("--depth", String(args.depth));
        break;
      case "agentic_evidence":
        cliArgs.push("evidence", "--subject", String(args.subject));
        break;
      case "agentic_context_build":
        cliArgs.push("context", "build", "--task", String(args.task));
        if (args.revision) cliArgs.push("--revision", String(args.revision));
        if (args.target) cliArgs.push("--target", String(args.target));
        if (args.max_depth !== undefined) cliArgs.push("--max-depth", String(args.max_depth));
        if (args.max_entities !== undefined) cliArgs.push("--max-entities", String(args.max_entities));
        if (args.token_budget !== undefined) cliArgs.push("--token-budget", String(args.token_budget));
        if (args.include_knowledge) cliArgs.push("--include-knowledge");
        if (args.knowledge_dir) cliArgs.push("--knowledge-dir", String(args.knowledge_dir));
        if (args.knowledge_stale) cliArgs.push("--knowledge-stale");
        break;
      case "agentic_context_expand": {
        const hs = Array.isArray(args.handles) ? args.handles.map(String) : [String(args.handles)];
        cliArgs.push("context", "expand", "--pack", String(args.pack), "--handles", ...hs);
        break;
      }
      case "agentic_propose": {
        let planPath = args.plan_path ? String(args.plan_path) : null;
        if (!planPath && args.plan && typeof args.plan === "object") {
          tempScratch = allocateWritableTempFile(opts, repo, "mcp-plan");
          fs.writeFileSync(tempScratch.file, JSON.stringify(args.plan, null, 2), { encoding: "utf-8", mode: 0o600 });
          planPath = tempScratch.file;
        }
        if (!planPath) {
          return {
            rpcError: { httpStatus: 400, code: -32602, message: "agentic_propose requires plan or plan_path" },
          };
        }
        cliArgs.push("propose", "--plan", planPath);
        if (args.base) cliArgs.push("--base", String(args.base));
        break;
      }
      case "agentic_validate":
        cliArgs.push("validate", "--candidate", String(args.candidate));
        if (args.timeout_s !== undefined) cliArgs.push("--timeout-s", String(args.timeout_s));
        if (args.inject_timeout) cliArgs.push("--inject-timeout");
        if (args.no_cache) cliArgs.push("--no-cache");
        break;
      case "agentic_status":
        cliArgs.push("status", "--handle", String(args.handle));
        break;
      case "agentic_commit":
        cliArgs.push("commit", "--candidate", String(args.candidate));
        if (Array.isArray(args.evidence) && args.evidence.length > 0) {
          cliArgs.push("--evidence", ...args.evidence.map(String));
        }
        break;
      case "agentic_revert":
        cliArgs.push("revert", "--revision", String(args.revision));
        break;
      case "agentic_export_ogs":
        cliArgs.push("export-ogs");
        if (args.revision) cliArgs.push("--revision", String(args.revision));
        if (args.out) cliArgs.push("--out", String(args.out));
        break;
      case "agentic_export_scip":
        cliArgs.push("export-scip");
        if (args.revision) cliArgs.push("--revision", String(args.revision));
        if (args.out) cliArgs.push("--out", String(args.out));
        if (args.out_pb) cliArgs.push("--out-pb", String(args.out_pb));
        break;
      case "agentic_metrics":
        cliArgs.push("metrics");
        break;
      default:
        return { rpcError: { httpStatus: 400, code: -32602, message: `Unhandled tool: ${toolName}` } };
    }

    const res = await runAgentic(opts.agenticBin, cliArgs, traceparent, opts.execTimeoutMs);
    const resultObj = {
      content: [{ type: "text", text: JSON.stringify(res.data, null, 2) }],
      structuredContent: res.data,
      isError: !res.ok,
      _meta: {
        instanceId: opts.instanceId,
        stateless: true,
        traceparent: res.data?.traceparent || traceparent || null,
        principal: authz.principal.id,
        role: authz.role,
      },
    };
    if (toolName === "agentic_validate" && res.data && res.data.handle) {
      resultObj.task = {
        taskId: res.data.handle,
        status: res.data.state || "completed",
        pollMethod: "tasks/get",
      };
    }
    return { result: resultObj };
  } catch (err) {
    return {
      rpcError: {
        httpStatus: 500,
        code: -32603,
        message: `Tool execution boundary error: ${err?.message || String(err)}`,
      },
    };
  } finally {
    if (tempScratch && tempScratch.dir && fs.existsSync(tempScratch.dir)) {
      try {
        fs.rmSync(tempScratch.dir, { recursive: true, force: true });
      } catch {}
    }
  }
}

function buildDiscoverResult(opts, requestedVersion) {
  const negotiatedVersion =
    typeof requestedVersion === "string" && SUPPORTED_VERSIONS.has(requestedVersion)
      ? requestedVersion
      : PROTOCOL_VERSION;
  return {
    protocolVersion: negotiatedVersion,
    stateless: true,
    serverInfo: {
      name: "moonbit-agentic-platform",
      version: "1.0.0",
      instanceId: opts.instanceId,
    },
    capabilities: {
      tools: {
        listChanged: false,
        cache: { ttlMs: TOOLS_TTL_MS, cacheScope: TOOLS_CACHE_SCOPE },
      },
    },
    extensions: {
      "io.modelcontextprotocol/tasks": {
        supported: true,
        methods: ["tasks/get", "tasks/update"],
      },
    },
  };
}

async function handleJsonRpc(opts, msg, httpMeta = null) {
  if (!msg || typeof msg !== "object" || msg.jsonrpc !== "2.0" || typeof msg.method !== "string") {
    return {
      httpStatus: 400,
      body: {
        jsonrpc: "2.0",
        id: msg?.id ?? null,
        error: { code: -32600, message: "Invalid JSON-RPC 2.0 request" },
      },
    };
  }
  const id = msg.id ?? null;
  const method = msg.method;
  if (msg.params !== undefined && !isPlainObject(msg.params)) {
    return {
      httpStatus: 400,
      body: { jsonrpc: "2.0", id, error: { code: ERR_INVALID_PARAMS, message: "JSON-RPC params must be an object" } },
    };
  }
  const params = msg.params === undefined ? {} : msg.params;
  const meta = isPlainObject(params._meta) ? params._meta : {};
  const traceparent = (httpMeta && httpMeta.traceparent) || meta.traceparent || null;
  const principal = (httpMeta && httpMeta.principal) || opts.defaultPrincipal;

  // Strict MCP 2026-07-28 HTTP routing header enforcement (SEP-2243 -> HTTP 400 + JSON-RPC -32020)
  if (httpMeta) {
    if (!httpMeta.mcpMethod) {
      return {
        httpStatus: 400,
        body: {
          jsonrpc: "2.0",
          id,
          error: { code: ERR_HEADER_VALIDATION, message: "Missing required Mcp-Method header" },
        },
      };
    }
    if (httpMeta.mcpMethod !== method) {
      return {
        httpStatus: 400,
        body: {
          jsonrpc: "2.0",
          id,
          error: {
            code: ERR_HEADER_VALIDATION,
            message: `Mcp-Method header (${httpMeta.mcpMethod}) does not match body method (${method})`,
          },
        },
      };
    }
    if (method === "tools/call") {
      if (!httpMeta.mcpName) {
        return {
          httpStatus: 400,
          body: {
            jsonrpc: "2.0",
            id,
            error: { code: ERR_HEADER_VALIDATION, message: "Missing required Mcp-Name header for tools/call" },
          },
        };
      }
      if (params.name && httpMeta.mcpName !== params.name) {
        return {
          httpStatus: 400,
          body: {
            jsonrpc: "2.0",
            id,
            error: {
              code: ERR_HEADER_VALIDATION,
              message: `Mcp-Name header (${httpMeta.mcpName}) does not match tool name (${params.name})`,
            },
          },
        };
      }
    }
  }

  if (method.startsWith("notifications/")) {
    return { noResponse: true };
  }

  if (method === "server/discover" || method === "initialize") {
    return {
      jsonrpc: "2.0",
      id,
      result: buildDiscoverResult(opts, params?.protocolVersion),
    };
  }

  if (method === "ping") {
    return { jsonrpc: "2.0", id, result: { stateless: true, instanceId: opts.instanceId } };
  }

  if (method === "tools/list") {
    return {
      jsonrpc: "2.0",
      id,
      result: {
        tools: TOOLS,
        ttlMs: TOOLS_TTL_MS,
        cacheScope: TOOLS_CACHE_SCOPE,
      },
    };
  }

  if (method === "tools/call") {
    if (typeof params.name !== "string" || params.name.length === 0) {
      return {
        httpStatus: 400,
        body: {
          jsonrpc: "2.0",
          id,
          error: { code: ERR_INVALID_PARAMS, message: "tools/call requires non-empty string params.name" },
        },
      };
    }
    const out = await executeToolCall(opts, params.name, params.arguments, traceparent, principal);
    if (out.rpcError) {
      const { httpStatus = 400, code, message } = out.rpcError;
      return { httpStatus, body: { jsonrpc: "2.0", id, error: { code, message } } };
    }
    return { jsonrpc: "2.0", id, result: out.result };
  }

  // MCP 2026-07-28 Tasks Extension (`io.modelcontextprotocol/tasks`)
  if (method === "tasks/get") {
    const taskGetSchema = {
      type: "object",
      additionalProperties: false,
      properties: {
        taskId: { type: "string", minLength: 1 },
        handle: { type: "string", minLength: 1 },
        repo: { type: "string", minLength: 1 },
        _meta: { type: "object" },
      },
    };
    const schemaErr = validateAgainstSchema(params, taskGetSchema, "params");
    if (schemaErr) {
      return {
        httpStatus: 400,
        body: { jsonrpc: "2.0", id, error: { code: ERR_INVALID_PARAMS, message: schemaErr } },
      };
    }
    const taskId = params.taskId || params.handle;
    if (!taskId) {
      return {
        httpStatus: 400,
        body: {
          jsonrpc: "2.0",
          id,
          error: { code: ERR_INVALID_PARAMS, message: "tasks/get requires params.taskId or params.handle" },
        },
      };
    }
    const authz = authorizePrincipalOperation(principal, opts, params.repo || opts.repo, "tasks/get", params);
    if (!authz.ok) {
      const { httpStatus, code, message } = authz.rpcError;
      return { httpStatus, body: { jsonrpc: "2.0", id, error: { code, message } } };
    }
    const cliArgs = ["--repo", authz.repo];
    if (traceparent) cliArgs.push("--traceparent", traceparent);
    cliArgs.push("status", "--handle", taskId);
    const res = await runAgentic(opts.agenticBin, cliArgs, traceparent, opts.execTimeoutMs);
    if (!res.ok) {
      return {
        jsonrpc: "2.0",
        id,
        error: { code: -32004, message: res.data?.error || "Task handle not found" },
      };
    }
    return {
      jsonrpc: "2.0",
      id,
      result: {
        taskId: res.data.handle,
        status: res.data.state,
        candidate_id: res.data.candidate_id,
        closure_digest: res.data.closure_digest,
        integrity_gate: res.data.integrity_gate,
        evidence: res.data.evidence,
        _meta: {
          instanceId: opts.instanceId,
          stateless: true,
          principal: authz.principal.id,
          role: authz.role,
        },
      },
    };
  }

  if (method === "tasks/update") {
    const taskUpdateSchema = {
      type: "object",
      additionalProperties: false,
      properties: {
        taskId: { type: "string", minLength: 1 },
        handle: { type: "string", minLength: 1 },
        action: { type: "string", enum: ["cancel"] },
        status: { type: "string", enum: ["cancel"] },
        repo: { type: "string", minLength: 1 },
        _meta: { type: "object" },
      },
    };
    const schemaErr = validateAgainstSchema(params, taskUpdateSchema, "params");
    if (schemaErr) {
      return {
        httpStatus: 400,
        body: { jsonrpc: "2.0", id, error: { code: ERR_INVALID_PARAMS, message: schemaErr } },
      };
    }
    const taskId = params.taskId || params.handle;
    const action = params.action || params.status;
    if (!taskId || action !== "cancel") {
      return {
        httpStatus: 400,
        body: {
          jsonrpc: "2.0",
          id,
          error: { code: ERR_INVALID_PARAMS, message: "tasks/update requires taskId and action='cancel'" },
        },
      };
    }
    const authz = authorizePrincipalOperation(principal, opts, params.repo || opts.repo, "tasks/update", params);
    if (!authz.ok) {
      const { httpStatus, code, message } = authz.rpcError;
      return { httpStatus, body: { jsonrpc: "2.0", id, error: { code, message } } };
    }
    const repo = authz.repo;
    const safeTask = String(taskId).replace(/[^A-Za-z0-9_.:-]/g, "");
    const hFile = path.join(repo, ".agentic", "handles", `${safeTask.replaceAll(":", "_")}.json`);
    if (!fs.existsSync(hFile)) {
      return { jsonrpc: "2.0", id, error: { code: -32004, message: `Task handle not found: ${taskId}` } };
    }
    const hRec = JSON.parse(fs.readFileSync(hFile, "utf-8"));
    hRec.state = "cancelled";
    fs.writeFileSync(hFile, JSON.stringify(hRec, null, 2) + "\n", "utf-8");
    if (hRec.candidate_id) {
      const safeCand = String(hRec.candidate_id).replace(/[^A-Za-z0-9_.:-]/g, "");
      const cFile = path.join(repo, ".agentic", "candidates", `${safeCand.replaceAll(":", "_")}.json`);
      if (fs.existsSync(cFile)) {
        const cRec = JSON.parse(fs.readFileSync(cFile, "utf-8"));
        cRec.status = "cancelled";
        fs.writeFileSync(cFile, JSON.stringify(cRec, null, 2) + "\n", "utf-8");
      }
    }
    return {
      jsonrpc: "2.0",
      id,
      result: {
        taskId: hRec.handle,
        status: "cancelled",
        candidate_id: hRec.candidate_id,
        _meta: {
          instanceId: opts.instanceId,
          stateless: true,
          principal: authz.principal.id,
          role: authz.role,
        },
      },
    };
  }

  return {
    httpStatus: 400,
    body: { jsonrpc: "2.0", id, error: { code: -32601, message: `Method not found: ${method}` } },
  };
}

function startStdio(opts) {
  const rl = readline.createInterface({ input: process.stdin, crlfDelay: Infinity });
  rl.on("line", async (line) => {
    const trimmed = line.trim();
    if (!trimmed) return;
    let msg;
    try {
      msg = JSON.parse(trimmed);
    } catch {
      process.stdout.write(
        JSON.stringify({ jsonrpc: "2.0", id: null, error: { code: -32700, message: "Parse error" } }) + "\n"
      );
      return;
    }
    try {
      const out = await handleJsonRpc(opts, msg, null);
      if (out.noResponse) return;
      const body = out.body || out;
      process.stdout.write(JSON.stringify(body) + "\n");
    } catch (err) {
      process.stdout.write(
        JSON.stringify({
          jsonrpc: "2.0",
          id: msg?.id ?? null,
          error: { code: -32603, message: `Internal error: ${err?.message || String(err)}` },
        }) + "\n"
      );
    }
  });
}

function readBoundedBody(req, maxBytes) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let total = 0;
    let aborted = false;
    req.on("data", (ch) => {
      if (aborted) return;
      total += ch.length;
      if (total > maxBytes) {
        aborted = true;
        reject(Object.assign(new Error(`Request body exceeds limit of ${maxBytes} bytes`), { httpStatus: 413 }));
        req.resume();
        return;
      }
      chunks.push(ch);
    });
    req.on("end", () => {
      if (!aborted) resolve(Buffer.concat(chunks).toString("utf-8"));
    });
    req.on("error", (e) => {
      if (!aborted) reject(e);
    });
  });
}

function startHttp(opts) {
  const authRequired = opts.authPrincipals && opts.authPrincipals.length > 0;
  // Refuse unauthenticated binding on non-loopback interfaces (P0-13)
  if (!LOOPBACK_HOSTS.has(opts.host) && !authRequired) {
    process.stderr.write(
      "ERROR: Refusing to bind MCP HTTP server on non-loopback interface without --auth-token/--auth-policy.\n"
    );
    process.exit(2);
  }

  const server = http.createServer(async (req, res) => {
    try {
      const urlPath = (req.url || "/").split("?")[0];
      if (req.method === "GET" && urlPath === "/healthz") {
        res.writeHead(200, {
          "Content-Type": "application/json",
          "MCP-Protocol-Version": PROTOCOL_VERSION,
          "X-Stateless-Instance": opts.instanceId,
        });
        res.end(
          JSON.stringify({
            status: "ok",
            stateless: true,
            protocolVersion: PROTOCOL_VERSION,
            instanceId: opts.instanceId,
            authRequired,
            rbacEnabled: Boolean(opts.authPolicyRaw),
            principalCount: opts.authPrincipals ? opts.authPrincipals.length : 0,
          })
        );
        return;
      }

      if (req.method !== "POST" || urlPath !== "/mcp") {
        res.writeHead(404, { "Content-Type": "application/json" });
        res.end(JSON.stringify({ error: "Use POST /mcp or GET /healthz" }));
        return;
      }

      // 1. Strict Origin check (MCP 2026-07-28 Security -> HTTP 403 on invalid Origin)
      const originHdr = req.headers["origin"] ? String(req.headers["origin"]) : null;
      if (!isOriginAllowed(originHdr, opts.allowOrigins)) {
        res.writeHead(403, { "Content-Type": "application/json" });
        res.end(
          JSON.stringify({
            jsonrpc: "2.0",
            id: null,
            error: { code: ERR_HEADER_VALIDATION, message: `Forbidden Origin: ${originHdr}` },
          })
        );
        return;
      }

      // 2. Client Authentication (Bearer token -> principal lookup; HTTP 401 on missing/invalid token)
      const principal = authenticateBearerHeader(req.headers["authorization"], opts);
      if (!principal) {
        res.writeHead(401, {
          "Content-Type": "application/json",
          "WWW-Authenticate": 'Bearer realm="moonbit-agentic-mcp"',
        });
        res.end(
          JSON.stringify({
            jsonrpc: "2.0",
            id: null,
            error: { code: ERR_HEADER_VALIDATION, message: "Unauthorized: valid Bearer token required" },
          })
        );
        return;
      }

      // 3. Accept header compatibility (HTTP 406 on incompatible media type)
      if (!isAcceptHeaderCompatible(req.headers["accept"])) {
        res.writeHead(406, { "Content-Type": "application/json" });
        res.end(
          JSON.stringify({
            jsonrpc: "2.0",
            id: null,
            error: { code: ERR_HEADER_VALIDATION, message: "Not Acceptable: application/json required" },
          })
        );
        return;
      }

      // 4. Required MCP-Protocol-Version header (HTTP 400 + JSON-RPC -32020)
      const protoHdr = req.headers["mcp-protocol-version"] ? String(req.headers["mcp-protocol-version"]) : null;
      if (!protoHdr || !SUPPORTED_VERSIONS.has(protoHdr)) {
        res.writeHead(400, { "Content-Type": "application/json" });
        res.end(
          JSON.stringify({
            jsonrpc: "2.0",
            id: null,
            error: {
              code: ERR_HEADER_VALIDATION,
              message: protoHdr
                ? `Unsupported MCP-Protocol-Version: ${protoHdr}`
                : "Missing required MCP-Protocol-Version header",
            },
          })
        );
        return;
      }

      // 5. Bounded body read (HTTP 413 on oversized request)
      let rawBody;
      try {
        rawBody = await readBoundedBody(req, opts.maxBodyBytes);
      } catch (bodyErr) {
        const st = bodyErr.httpStatus || 400;
        res.writeHead(st, { "Content-Type": "application/json" });
        res.end(
          JSON.stringify({
            jsonrpc: "2.0",
            id: null,
            error: { code: ERR_HEADER_VALIDATION, message: bodyErr.message },
          })
        );
        return;
      }

      let msg;
      try {
        msg = JSON.parse(rawBody);
      } catch {
        res.writeHead(400, { "Content-Type": "application/json" });
        res.end(
          JSON.stringify({
            jsonrpc: "2.0",
            id: null,
            error: { code: -32700, message: "Parse error" },
          })
        );
        return;
      }

      const httpMeta = {
        protocolVersion: protoHdr,
        mcpMethod: req.headers["mcp-method"] ? String(req.headers["mcp-method"]) : null,
        mcpName: req.headers["mcp-name"] ? String(req.headers["mcp-name"]) : null,
        traceparent: req.headers["traceparent"] ? String(req.headers["traceparent"]) : null,
        principal,
      };

      const out = await handleJsonRpc(opts, msg, httpMeta);
      if (out.noResponse) {
        res.writeHead(202, {
          "MCP-Protocol-Version": PROTOCOL_VERSION,
          "X-Stateless-Instance": opts.instanceId,
        });
        res.end();
        return;
      }

      const status = out.httpStatus || 200;
      const body = out.body || out;
      const respHeaders = {
        "Content-Type": "application/json",
        "MCP-Protocol-Version": PROTOCOL_VERSION,
        "X-Stateless-Instance": opts.instanceId,
        "Cache-Control":
          msg.method === "tools/list" ? `public, max-age=${Math.floor(TOOLS_TTL_MS / 1000)}` : "no-store",
      };
      if (msg.method) respHeaders["Mcp-Method"] = String(msg.method);
      if (msg.method === "tools/call" && msg.params?.name) {
        respHeaders["Mcp-Name"] = String(msg.params.name);
      }
      const respTp = body?.result?._meta?.traceparent || httpMeta.traceparent;
      if (respTp) respHeaders["traceparent"] = String(respTp);

      res.writeHead(status, respHeaders);
      res.end(JSON.stringify(body));
    } catch (fatalErr) {
      // Top-level per-request error boundary: NEVER crash a replica on a request failure!
      if (!res.headersSent) {
        res.writeHead(500, {
          "Content-Type": "application/json",
          "MCP-Protocol-Version": PROTOCOL_VERSION,
          "X-Stateless-Instance": opts.instanceId,
        });
        res.end(
          JSON.stringify({
            jsonrpc: "2.0",
            id: null,
            error: { code: -32603, message: `Replica request error: ${fatalErr?.message || String(fatalErr)}` },
          })
        );
      }
    }
  });

  server.listen(opts.port, opts.host, () => {
    const addr = server.address();
    process.stderr.write(
      JSON.stringify({
        event: "listening",
        transport: "http",
        host: opts.host,
        port: typeof addr === "object" && addr ? addr.port : opts.port,
        protocolVersion: PROTOCOL_VERSION,
        stateless: true,
        instanceId: opts.instanceId,
        authRequired,
        rbacEnabled: Boolean(opts.authPolicyRaw),
        allowedRoots: opts.allowRepos,
      }) + "\n"
    );
  });
}

const opts = parseCliOpts(process.argv.slice(2));
if (opts.transport === "http") {
  startHttp(opts);
} else {
  startStdio(opts);
}
