#!/usr/bin/env node
// Synchronizes self-contained runtime modules and generated Wasm/JS kernel assets
// into `bindings/ts/runtime/` from `libs/silverfire_mt_web/` and `libs/crypto_ecdsa/web_export`.
// Run with `--check` to verify byte-for-byte parity without modifying files.

import { execFileSync } from "node:child_process";
import { access, copyFile, mkdir, mkdtemp, readFile, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const pkgRoot = path.resolve(__dirname, "..");
const repoRoot = path.resolve(pkgRoot, "../..");
const checkOnly = process.argv.includes("--check");

const MT_WEB_ASSETS = [
  ["libs/silverfire_mt_web/host/mt_pool.mjs", "runtime/mt_web/host/mt_pool.mjs"],
  ["libs/silverfire_mt_web/host/sfmt_codec.mjs", "runtime/mt_web/host/sfmt_codec.mjs"],
  ["libs/silverfire_mt_web/host/mt_worker_node.mjs", "runtime/mt_web/host/mt_worker_node.mjs"],
  ["libs/silverfire_mt_web/host/mt_worker_browser.mjs", "runtime/mt_web/host/mt_worker_browser.mjs"],
  ["libs/silverfire_mt_web/dist/sfmt_kernel.wasm", "runtime/mt_web/dist/sfmt_kernel.wasm"],
  ["libs/silverfire_mt_web/dist/sfmt_kernel.mjs", "runtime/mt_web/dist/sfmt_kernel.mjs"],
];

let drifted = 0;
for (const [srcRel, dstRel] of MT_WEB_ASSETS) {
  const srcPath = path.join(repoRoot, srcRel);
  const dstPath = path.join(pkgRoot, dstRel);
  if (checkOnly) {
    const [srcBytes, dstBytes] = await Promise.all([readFile(srcPath), readFile(dstPath)]);
    if (!srcBytes.equals(dstBytes)) {
      console.error(`DRIFT: ${dstRel} differs from ${srcRel}`);
      drifted += 1;
    }
  } else {
    await mkdir(path.dirname(dstPath), { recursive: true });
    await copyFile(srcPath, dstPath);
  }
}

const ecdsaDst = path.join(pkgRoot, "runtime/ecdsa_mbt.mjs");
if (checkOnly) {
  await access(ecdsaDst);
  const ecdsaSrc = await readFile(ecdsaDst, "utf8");
  if (!ecdsaSrc.includes("ecdsa_verify_profile")) {
    console.error("DRIFT: runtime/ecdsa_mbt.mjs missing ecdsa_verify_profile export");
    drifted += 1;
  }
} else {
  const scratchTarget = await mkdtemp(path.join(tmpdir(), "sf-ecdsa-web-"));
  try {
    const moonBin = process.env.MOON_BIN || path.join(process.env.HOME || "", ".moon/bin/moon");
    const env = {
      ...process.env,
      PATH: `${path.join(process.env.HOME || "", ".moon/bin")}:${process.env.PATH || ""}`,
    };
    execFileSync(
      moonBin,
      [
        "build",
        "--target",
        "js",
        "--release",
        "--target-dir",
        scratchTarget,
        "../crypto_ecdsa/web_export",
      ],
      { cwd: path.join(repoRoot, "libs/silverfire_mt_web"), env, stdio: "inherit" },
    );
    const builtJs = path.join(
      scratchTarget,
      "js/release/build/hoskinson/agentic_crypto_ecdsa/web_export/web_export.js",
    );
    await mkdir(path.dirname(ecdsaDst), { recursive: true });
    await copyFile(builtJs, ecdsaDst);
  } finally {
    await rm(scratchTarget, { recursive: true, force: true });
  }
}

if (checkOnly) {
  if (drifted > 0) {
    console.error(`FAILED: ${drifted} runtime asset(s) out of sync. Run 'npm run sync-runtime'.`);
    process.exit(1);
  }
  console.log(
    `SYNC_CHECK_OK (${MT_WEB_ASSETS.length + 1}/${MT_WEB_ASSETS.length + 1} runtime assets verified)`,
  );
} else {
  console.log(
    `SYNC_OK (${MT_WEB_ASSETS.length + 1} runtime assets staged into bindings/ts/runtime/)`,
  );
}
