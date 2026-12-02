#!/usr/bin/env node
import { createHash } from "node:crypto";
import { execFileSync } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = dirname(fileURLToPath(import.meta.url));
const pkgRoot = resolve(__dirname, "..");
const proveDir = join(pkgRoot, "prove_kernels");
const distDir = join(pkgRoot, "dist");
const receiptPath = join(distDir, "moon_prove_receipt.json");

function sha256File(p) {
  return createHash("sha256").update(readFileSync(p)).digest("hex");
}

function getBin(preferred, fallback) {
  return existsSync(preferred) ? preferred : fallback;
}

function runCmd(bin, args, opts = {}) {
  return execFileSync(bin, args, { encoding: "utf8", ...opts }).trim();
}

function parseProveOutput(label, out) {
  const m = out.match(/Succeeded:\s+(\d+)\s+goals\s+proved/);
  if (!m || /Failed:/i.test(out) || !/1 of 1 packages proved/.test(out)) {
    throw new Error(`${label} proof did not succeed cleanly:\n${out}`);
  }
  const provedCount = Number(m[1]);
  if (!Number.isInteger(provedCount) || provedCount <= 0) {
    throw new Error(`${label} parsed invalid goal count from:\n${out}`);
  }
  return provedCount;
}

function main() {
  const home = process.env.HOME || "";
  const moonBin = getBin(join(home, ".moon", "bin", "moon"), "moon");
  const z3Bin = getBin(join(home, ".local", "bin", "z3"), "z3");
  const cvc5Bin = getBin(join(home, ".local", "bin", "cvc5"), "cvc5");
  const machineIntPrelude = join(home, ".moon", "lib", "prelude_proof_machine_int");
  if (!existsSync(machineIntPrelude)) {
    throw new Error(`Missing machine-int prelude directory: ${machineIntPrelude}`);
  }

  const kernelsPath = join(proveDir, "kernels.mbt");
  const kernelsSrc = readFileSync(kernelsPath, "utf8");
  const axiomatizedMatches = kernelsSrc.match(/\bproof_axiomatized\b/g) || [];
  // Ignore occurrences inside `///|` doc comments
  const nonCommentAxiomatized = kernelsSrc
    .split(/\r?\n/)
    .filter((l) => !/^\s*\/\//.test(l) && /\bproof_axiomatized\b/.test(l)).length;
  if (nonCommentAxiomatized !== 0) {
    throw new Error(`Found forbidden proof_axiomatized in kernels.mbt (count=${nonCommentAxiomatized})`);
  }

  const cleanProveCache = () => {
    for (const sub of [join(proveDir, "_build", "verif"), join(proveDir, "_build", "wasm", "debug", "prove")]) {
      if (existsSync(sub)) {
        rmSync(sub, { recursive: true, force: true });
      }
    }
  };

  // 1. Default prelude
  cleanProveCache();
  const defaultOut = runCmd(moonBin, ["prove", "--deny-warn"], { cwd: proveDir });
  const defaultProved = parseProveOutput("default", defaultOut);

  // 2. Machine-int prelude
  cleanProveCache();
  const machineEnv = { ...process.env, MOON_PROVE_PRELUDE_OVERRIDE: machineIntPrelude };
  const machineOut = runCmd(moonBin, ["prove", "--deny-warn"], {
    cwd: proveDir,
    env: machineEnv,
  });
  const machineProved = parseProveOutput("machine_int", machineOut);

  const files = [
    "libs/crypto_wasm_signer/prove_kernels/moon.mod",
    "libs/crypto_wasm_signer/prove_kernels/moon.pkg",
    "libs/crypto_wasm_signer/prove_kernels/kernels.mbt",
  ];
  const fileSha256 = {};
  for (const rel of files) {
    const abs = resolve(pkgRoot, "..", "..", rel);
    fileSha256[rel] = sha256File(abs);
  }

  const receipt = {
    schema: "selune-moon-prove-dual-prelude-receipt-v1",
    timestamp_utc: new Date().toISOString(),
    package: "hoskinson/agentic_crypto_wasm_prove_kernels",
    toolchain: {
      moon: runCmd(moonBin, ["version", "--all"]),
      z3: runCmd(z3Bin, ["--version"]),
      cvc5: runCmd(cvc5Bin, ["--version"]).split(/\r?\n/)[0],
    },
    source_sha256: fileSha256,
    proof_axiomatized_count: nonCommentAxiomatized,
    doc_mentions_of_axiomatized: axiomatizedMatches.length,
    preludes: {
      default: {
        command: "moon prove --deny-warn",
        prelude_dir: "~/.moon/lib/prelude_proof",
        result: "proved",
        goals_proved: defaultProved,
        goals_failed: 0,
        summary_excerpt: defaultOut,
      },
      machine_int: {
        command:
          'MOON_PROVE_PRELUDE_OVERRIDE="$HOME/.moon/lib/prelude_proof_machine_int" moon prove --deny-warn',
        prelude_dir: "~/.moon/lib/prelude_proof_machine_int",
        result: "proved",
        goals_proved: machineProved,
        goals_failed: 0,
        summary_excerpt: machineOut,
      },
    },
    status: "PASS",
  };

  mkdirSync(distDir, { recursive: true });
  writeFileSync(receiptPath, `${JSON.stringify(receipt, null, 2)}\n`, "utf8");
  console.log(
    `MOON_PROVE_RECEIPT_OK default=${defaultProved} machine_int=${machineProved} proof_axiomatized=0`,
  );
}

main();
