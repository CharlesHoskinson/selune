#!/usr/bin/env node
/**
 * Jenevelle v5 BrowserStack Runner Entrypoint
 *
 * Host-agnostic CLI wrapper delegating to `run-cloud-matrix.mjs`.
 * Reads BROWSERSTACK_USERNAME and BROWSERSTACK_ACCESS_KEY exclusively from
 * injected process environment (OR-05).
 */

import path from "node:path";
import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const target = path.join(__dirname, "run-cloud-matrix.mjs");

const res = spawnSync(process.execPath, [target, ...process.argv.slice(2)], {
  stdio: "inherit",
  env: process.env,
});
process.exit(res.status === null ? 1 : res.status);
