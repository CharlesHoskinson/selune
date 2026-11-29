#!/usr/bin/env node
// Backwards-compatibility launcher shim for legacy `node libs/mcp/bin/agentic-mcp.mjs` callers.
// All MCP 2026-07-28 protocol, HTTP/stdio, RBAC, and schema logic runs in pure native MoonBit (`libs/mcp/cmd/server`).
// If `server.exe` is missing, builds it once on first use via `moon build --target native --release cmd/server`
// with all build logs redirected to stderr so stdio JSON-RPC frames on stdout remain clean.
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const mcpRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const candidates = [
  process.env.MCP_SERVER_BIN,
  path.join(mcpRoot, "_build", "native", "release", "build", "hoskinson", "agentic_mcp", "cmd", "server", "server.exe"),
  path.join(mcpRoot, "_build", "native", "release", "build", "cmd", "server", "server.exe"),
  path.join(mcpRoot, "_build", "native", "debug", "build", "hoskinson", "agentic_mcp", "cmd", "server", "server.exe"),
].filter(Boolean);

function buildEnvWithMoon() {
  const env = { ...process.env };
  const moonBin = path.join(env.MOON_HOME || path.join(os.homedir(), ".moon"), "bin");
  const curPath = env.PATH || "";
  const sep = path.delimiter;
  const parts = curPath.split(sep).filter(Boolean);
  if (fs.existsSync(moonBin) && !parts.includes(moonBin)) {
    env.PATH = [moonBin, ...parts].join(sep);
  }
  return { env, moonBin };
}

function findServerBin() {
  return candidates.find((p) => fs.existsSync(p));
}

const { env, moonBin } = buildEnvWithMoon();
let bin = findServerBin();

if (!bin) {
  const serverPkgDir = path.join(mcpRoot, "cmd", "server");
  if (!fs.existsSync(serverPkgDir)) {
    process.stderr.write(
      `[agentic-mcp] ERROR: Native MoonBit MCP server binary not found and source directory missing: ${serverPkgDir}\n`
    );
    process.exit(127);
  }

  const buildArgs = ["build"];
  if (fs.existsSync(path.join(mcpRoot, ".mooncakes")) && fs.existsSync(path.join(mcpRoot, "moon.lock"))) {
    buildArgs.push("--frozen");
  }
  buildArgs.push("--target", "native", "--release", "cmd/server");

  process.stderr.write(
    `[agentic-mcp] Native MoonBit MCP server not found; building once via \`moon ${buildArgs.join(" ")}\` in ${mcpRoot} ...\n`
  );

  // Redirect child stdout -> parent stderr (fd 2) so MCP stdio JSON-RPC stdout is never polluted.
  const buildRes = spawnSync("moon", buildArgs, {
    cwd: mcpRoot,
    env,
    stdio: ["ignore", 2, 2],
  });

  if (buildRes.error && buildRes.error.code === "ENOENT") {
    process.stderr.write(
      `[agentic-mcp] ERROR: 'moon' CLI not found on PATH (also checked ${moonBin}). ` +
        "Install MoonBit 1.0 RC1 or build manually: (cd libs/mcp && moon build --target native --release cmd/server)\n"
    );
    process.exit(127);
  }
  if (buildRes.error) {
    process.stderr.write(
      `[agentic-mcp] ERROR: Failed to invoke 'moon build': ${buildRes.error.message}\n`
    );
    process.exit(1);
  }
  if (buildRes.status !== 0) {
    process.stderr.write(
      `[agentic-mcp] ERROR: Auto-build of native MoonBit MCP server failed (exit ${buildRes.status ?? 1}).\n`
    );
    process.exit(buildRes.status === null ? 1 : buildRes.status);
  }

  bin = findServerBin();
  if (!bin) {
    process.stderr.write(
      "[agentic-mcp] ERROR: 'moon build' succeeded but server.exe was not found in expected build paths.\n"
    );
    process.exit(127);
  }
  process.stderr.write(`[agentic-mcp] Built native MoonBit MCP server: ${bin}\n`);
}

const res = spawnSync(bin, process.argv.slice(2), { stdio: "inherit", env });
if (res.error) {
  process.stderr.write(`[agentic-mcp] ERROR: Failed to exec ${bin}: ${res.error.message}\n`);
  process.exit(127);
}
process.exit(res.status === null ? 1 : res.status);
