#!/usr/bin/env node
/**
 * Selune CAG-31 Bidirectional 4-Oracle ECDSA Interop Runner (Zero Python).
 *
 * Orchestrates live bidirectional differential testing across 4 oracles x
 * 2 directions x 2 curves (secp256k1, P-256) x 1,000 cases (>= 16,000 live
 * cross-verifications + 16,000 tamper bit-flip rejection checks):
 *   1. OpenSSL libcrypto (via cag31_c_oracle)
 *   2. libgcrypt (via cag31_c_oracle)
 *   3. Nettle / Hogweed 4.x (native P-256; Nettle 4.0 HMAC/SHA256 + GNU GMP on secp256k1)
 *   4. Node.js node:crypto (native in-process)
 * against the real shipped Silverfire native binary (`cag31_silverfire_oracle.exe`
 * linking `hoskinson/agentic_crypto_ecdsa::EcdsaCustodySigner` + `verify_profile_typed`).
 */

import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const REPO_ROOT = path.resolve(__dirname, "../../../..");

const CURVE_PARAMS = {
  secp256k1: {
    n: BigInt("0xfffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141"),
    halfN: BigInt("0x7fffffffffffffffffffffffffffffff5d576e7357a4501ddfe92f46681b20a0"),
    spkiPrefix: Buffer.from("3056301006072a8648ce3d020106052b8104000a034200", "hex"),
    sec1Prefix: Buffer.from("30740201010420", "hex"),
    sec1Mid: Buffer.from("a00706052b8104000aa144034200", "hex"),
  },
  p256: {
    n: BigInt("0xffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551"),
    halfN: BigInt("0x7fffffff800000007fffffffffffffffde737d56d38bcf4279dce5617e3192a8"),
    spkiPrefix: Buffer.from("3059301306072a8648ce3d020106082a8648ce3d030107034200", "hex"),
    sec1Prefix: Buffer.from("30770201010420", "hex"),
    sec1Mid: Buffer.from("a00a06082a8648ce3d030107a144034200", "hex"),
  },
};

function parseArgs(argv) {
  const opts = {
    count: 1000,
    out: path.join(REPO_ROOT, "openspec/changes/selune-ecdsa/receipts/cag31-multi-oracle-receipt.json"),
    cOracle: path.join("/mnt/ai-scratch/selune-cag31-build/cag31_c_oracle"),
    sfOracle: path.join(
      __dirname,
      "mbt/_build/native/release/build/hoskinson/cag31_silverfire_oracle/cag31_silverfire_oracle.exe"
    ),
    workDir: "/mnt/ai-scratch/selune-cag31-work",
  };
  for (let i = 2; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--count" && i + 1 < argv.length) opts.count = Number.parseInt(argv[++i], 10);
    else if (a === "--out" && i + 1 < argv.length) opts.out = path.resolve(argv[++i]);
    else if (a === "--c-oracle" && i + 1 < argv.length) opts.cOracle = path.resolve(argv[++i]);
    else if (a === "--sf-oracle" && i + 1 < argv.length) opts.sfOracle = path.resolve(argv[++i]);
    else if (a === "--work-dir" && i + 1 < argv.length) opts.workDir = path.resolve(argv[++i]);
  }
  return opts;
}

function sha256Hex(buf) {
  return crypto.createHash("sha256").update(buf).digest("hex");
}

function sha256FileHex(p) {
  return sha256Hex(fs.readFileSync(p));
}

function bigIntToHex32(x) {
  return x.toString(16).padStart(64, "0");
}

function lowSHex(curve, sHex) {
  const cp = CURVE_PARAMS[curve];
  const s = BigInt("0x" + sHex);
  return s > cp.halfN ? bigIntToHex32(cp.n - s) : bigIntToHex32(s);
}

/**
 * Deterministically generate `count` valid randomized `(priv, msg, digest)` pairs
 * for `curve`, including edge scalars (1, n-1, floor(n/2), 2^255+1) and edge message
 * lengths (0, 1, 31, 32, 64, random 0..96 bytes).
 */
function generateCases(curve, count) {
  const cp = CURVE_PARAMS[curve];
  const edgeScalars = [
    1n,
    cp.n - 1n,
    cp.halfN,
    cp.halfN + 1n,
    (1n << 255n) + 1n,
    cp.n - 2n,
  ];
  const cases = [];
  for (let i = 0; i < count; i++) {
    let priv;
    if (i < edgeScalars.length) {
      priv = edgeScalars[i];
    } else {
      let attempt = 0;
      while (true) {
        const h = crypto
          .createHash("sha256")
          .update(`selune-cag31-priv:${curve}:${i}:${attempt}`)
          .digest();
        const cand = BigInt("0x" + h.toString("hex"));
        if (cand >= 1n && cand < cp.n) {
          priv = cand;
          break;
        }
        attempt++;
      }
    }

    let msg;
    if (i === 0) msg = Buffer.alloc(0);
    else if (i === 1) msg = Buffer.from([0x42]);
    else if (i === 2) msg = Buffer.from("sample", "utf8");
    else if (i === 3) msg = Buffer.from("test", "utf8");
    else {
      const lenSeed = crypto
        .createHash("sha256")
        .update(`selune-cag31-msglen:${curve}:${i}`)
        .digest();
      const msgLen = lenSeed[0] % 97; // 0..96 bytes
      const chunks = [];
      let rem = msgLen;
      let blk = 0;
      while (rem > 0) {
        const b = crypto
          .createHash("sha256")
          .update(`selune-cag31-msg:${curve}:${i}:${blk}`)
          .digest();
        chunks.push(b.subarray(0, Math.min(rem, 32)));
        rem -= Math.min(rem, 32);
        blk++;
      }
      msg = Buffer.concat(chunks);
    }

    const digest = crypto.createHash("sha256").update(msg).digest();
    cases.push({
      idx: i,
      privHex: bigIntToHex32(priv),
      msgHex: msg.toString("hex"),
      msgBuf: msg,
      digestHex: digest.toString("hex"),
    });
  }
  return cases;
}

function encodeDerRs(rBuf, sBuf) {
  function encodeInt(b) {
    let i = 0;
    while (i < b.length - 1 && b[i] === 0) i++;
    let slice = b.subarray(i);
    if (slice[0] & 0x80) {
      slice = Buffer.concat([Buffer.from([0x00]), slice]);
    }
    return Buffer.concat([Buffer.from([0x02, slice.length]), slice]);
  }
  const ri = encodeInt(rBuf);
  const si = encodeInt(sBuf);
  return Buffer.concat([Buffer.from([0x30, ri.length + si.length]), ri, si]);
}

function parseTsvRows(filePath) {
  const text = fs.readFileSync(filePath, "utf8");
  const rows = [];
  for (const line of text.split(/\r?\n/)) {
    if (!line) continue;
    rows.push(line.split("\t"));
  }
  return rows;
}

/**
 * Oracle 4 (Node.js node:crypto): verify all Silverfire signatures + tamper bit-flip kills.
 */
function nodeCryptoVerifyBatch(curve, sfRows, cases) {
  const t0 = performance.now();
  const cp = CURVE_PARAMS[curve];
  let total = 0;
  let validPassed = 0;
  let mismatches = 0;
  let tamperChecks = 0;
  let tamperKills = 0;

  for (let i = 0; i < sfRows.length; i++) {
    const row = sfRows[i];
    const pubUncomp = Buffer.from(row[2], "hex");
    const rBuf = Buffer.from(row[4], "hex");
    const sBuf = Buffer.from(row[5], "hex");
    const derBuf = Buffer.from(row[6], "hex");
    const sig64 = Buffer.concat([rBuf, sBuf]);
    const msgBuf = cases[i].msgBuf;

    const pubKey = crypto.createPublicKey({
      key: Buffer.concat([cp.spkiPrefix, pubUncomp]),
      format: "der",
      type: "spki",
    });

    const okP1363 = crypto.verify(
      "sha256",
      msgBuf,
      { key: pubKey, dsaEncoding: "ieee-p1363" },
      sig64
    );
    const okDer = crypto.verify(
      "sha256",
      msgBuf,
      { key: pubKey, dsaEncoding: "der" },
      derBuf
    );
    if (okP1363 && okDer) validPassed++;
    else mismatches++;

    // Tamper bit-flip rejection check (rotate r / s / msg)
    const badSig = Buffer.from(sig64);
    let badMsg = Buffer.from(msgBuf);
    const mode = i % 3;
    if (mode === 0) {
      badSig[i % 32] ^= 1 << (i % 8);
    } else if (mode === 1) {
      badSig[32 + (i % 32)] ^= 1 << (i % 8);
    } else {
      if (badMsg.length > 0) badMsg[i % badMsg.length] ^= 0x01;
      else badMsg = Buffer.from([0x01]);
    }
    const badOk = crypto.verify(
      "sha256",
      badMsg,
      { key: pubKey, dsaEncoding: "ieee-p1363" },
      badSig
    );
    tamperChecks++;
    if (!badOk) tamperKills++;
    total++;
  }

  return {
    oracle: "node_crypto",
    curve,
    total,
    valid_passed: validPassed,
    mismatches,
    tamper_checks: tamperChecks,
    tamper_kills: tamperKills,
    wall_ms: Math.round(performance.now() - t0),
  };
}

/**
 * Oracle 4 (Node.js node:crypto): sign all `cases` -> TSV for Silverfire verification.
 */
function nodeCryptoSignBatch(curve, cases, sfRows, outPath) {
  const t0 = performance.now();
  const cp = CURVE_PARAMS[curve];
  const outLines = [];

  for (let i = 0; i < cases.length; i++) {
    const c = cases[i];
    const pubCompHex = sfRows[i][1];
    const pubUncompHex = sfRows[i][2];
    const dBuf = Buffer.from(c.privHex, "hex");
    const pubUncomp = Buffer.from(pubUncompHex, "hex");

    const privKey = crypto.createPrivateKey({
      key: Buffer.concat([cp.sec1Prefix, dBuf, cp.sec1Mid, pubUncomp]),
      format: "der",
      type: "sec1",
    });

    const sig64 = crypto.sign("sha256", c.msgBuf, {
      key: privKey,
      dsaEncoding: "ieee-p1363",
    });
    if (sig64.length !== 64) {
      throw new Error(`node:crypto unexpected sig length ${sig64.length}`);
    }
    const rBuf = sig64.subarray(0, 32);
    const sBuf = sig64.subarray(32, 64);
    const derBuf = encodeDerRs(rBuf, sBuf);

    outLines.push(
      `${c.idx}\t${pubCompHex}\t${pubUncompHex}\t${c.digestHex}\t${rBuf.toString("hex")}\t${sBuf.toString("hex")}\t${derBuf.toString("hex")}`
    );
  }
  fs.writeFileSync(outPath, outLines.join("\n") + "\n", "utf8");
  return Math.round(performance.now() - t0);
}

function main() {
  const opts = parseArgs(process.argv);
  fs.rmSync(opts.workDir, { recursive: true, force: true });
  fs.mkdirSync(opts.workDir, { recursive: true });

  const cVersions = JSON.parse(
    execFileSync(opts.cOracle, ["versions"], { encoding: "utf8" })
  );
  const moonVersion = execFileSync("moon", ["version"], { encoding: "utf8" }).trim();

  const curves = ["secp256k1", "p256"];
  const cOracles = ["openssl", "libgcrypt", "nettle"];
  const dir1Matrix = [];
  const dir2Matrix = [];
  const rfc6979Determinism = {};

  let totalCrossVerifications = 0;
  let totalTamperChecks = 0;
  let totalTamperKills = 0;
  let totalMismatches = 0;

  for (const curve of curves) {
    const cases = generateCases(curve, opts.count);
    const casesTsv = path.join(opts.workDir, `cases_${curve}.tsv`);
    fs.writeFileSync(
      casesTsv,
      cases.map((c) => `${c.idx}\t${c.privHex}\t${c.msgHex}\t${c.digestHex}`).join("\n") + "\n",
      "utf8"
    );

    // -----------------------------------------------------------------------
    // Direction 1: Silverfire signs -> all 4 oracles verify
    // -----------------------------------------------------------------------
    const sfSigsTsv = path.join(opts.workDir, `sf_sigs_${curve}.tsv`);
    const jTmp = path.join(opts.workDir, `sf_journal_${curve}`);
    const tSfSign = performance.now();
    execFileSync(opts.sfOracle, ["sign-batch", curve, casesTsv, sfSigsTsv, jTmp], {
      stdio: "inherit",
    });
    const sfSignMs = Math.round(performance.now() - tSfSign);
    const sfRows = parseTsvRows(sfSigsTsv);
    if (sfRows.length !== opts.count) {
      throw new Error(`Silverfire sign-batch produced ${sfRows.length} != ${opts.count} rows on ${curve}`);
    }

    // Build verify input TSV with msg_hex column appended for C oracles
    const sfVerifyInTsv = path.join(opts.workDir, `sf_sigs_with_msg_${curve}.tsv`);
    fs.writeFileSync(
      sfVerifyInTsv,
      sfRows.map((row, idx) => `${row.join("\t")}\t${cases[idx].msgHex}`).join("\n") + "\n",
      "utf8"
    );

    // Verify with C oracles (OpenSSL, libgcrypt, Nettle/GMP)
    for (const oracle of cOracles) {
      const sumPath = path.join(opts.workDir, `dir1_${oracle}_${curve}.json`);
      const t0 = performance.now();
      execFileSync(opts.cOracle, ["verify-batch", oracle, curve, sfVerifyInTsv, sumPath], {
        stdio: "inherit",
      });
      const wallMs = Math.round(performance.now() - t0);
      const summary = JSON.parse(fs.readFileSync(sumPath, "utf8"));
      dir1Matrix.push({
        direction: "silverfire_signs_oracle_verifies",
        oracle: oracle === "nettle" && curve === "secp256k1" ? "nettle_hmac_gmp" : oracle,
        oracle_slot: oracle,
        curve,
        cases: summary.total,
        valid_passed: summary.valid_passed,
        mismatches: summary.mismatches,
        tamper_checks: summary.tamper_checks,
        tamper_kills: summary.tamper_kills,
        silverfire_sign_ms: sfSignMs,
        oracle_verify_ms: wallMs,
      });
      totalCrossVerifications += summary.total;
      totalTamperChecks += summary.tamper_checks;
      totalTamperKills += summary.tamper_kills;
      totalMismatches += summary.mismatches;
    }

    // Verify with Node.js node:crypto
    const nodeD1 = nodeCryptoVerifyBatch(curve, sfRows, cases);
    dir1Matrix.push({
      direction: "silverfire_signs_oracle_verifies",
      oracle: "node_crypto",
      oracle_slot: "node_crypto",
      curve,
      cases: nodeD1.total,
      valid_passed: nodeD1.valid_passed,
      mismatches: nodeD1.mismatches,
      tamper_checks: nodeD1.tamper_checks,
      tamper_kills: nodeD1.tamper_kills,
      silverfire_sign_ms: sfSignMs,
      oracle_verify_ms: nodeD1.wall_ms,
    });
    totalCrossVerifications += nodeD1.total;
    totalTamperChecks += nodeD1.tamper_checks;
    totalTamperKills += nodeD1.tamper_kills;
    totalMismatches += nodeD1.mismatches;

    // -----------------------------------------------------------------------
    // Direction 2: Each of the 4 oracles signs -> Silverfire verifies
    // -----------------------------------------------------------------------
    const oracleRowsByName = {};
    for (const oracle of cOracles) {
      const oSigsTsv = path.join(opts.workDir, `dir2_${oracle}_sigs_${curve}.tsv`);
      const tSign = performance.now();
      execFileSync(opts.cOracle, ["sign-batch", oracle, curve, casesTsv, oSigsTsv], {
        stdio: "inherit",
      });
      const oSignMs = Math.round(performance.now() - tSign);
      oracleRowsByName[oracle] = parseTsvRows(oSigsTsv);

      const sfSumPath = path.join(opts.workDir, `dir2_${oracle}_sf_verify_${curve}.json`);
      const tVer = performance.now();
      execFileSync(opts.sfOracle, ["verify-batch", curve, oSigsTsv, sfSumPath], {
        stdio: "inherit",
      });
      const sfVerMs = Math.round(performance.now() - tVer);
      const summary = JSON.parse(fs.readFileSync(sfSumPath, "utf8"));
      dir2Matrix.push({
        direction: "oracle_signs_silverfire_verifies",
        oracle: oracle === "nettle" && curve === "secp256k1" ? "nettle_hmac_gmp" : oracle,
        oracle_slot: oracle,
        curve,
        cases: summary.total,
        valid_passed: summary.valid_passed,
        mismatches: summary.mismatches,
        tamper_checks: summary.tamper_checks,
        tamper_kills: summary.tamper_kills,
        high_s_observed: summary.high_s_observed,
        high_s_rejected_cip49: summary.high_s_rejected_cip49,
        high_s_accepted_after_low_s_norm: summary.high_s_accepted_after_low_s_norm,
        oracle_sign_ms: oSignMs,
        silverfire_verify_ms: sfVerMs,
      });
      totalCrossVerifications += summary.total;
      totalTamperChecks += summary.tamper_checks;
      totalTamperKills += summary.tamper_kills;
      totalMismatches += summary.mismatches;
    }

    // Node.js node:crypto signs -> Silverfire verifies
    const nodeSigsTsv = path.join(opts.workDir, `dir2_node_crypto_sigs_${curve}.tsv`);
    const nodeSignMs = nodeCryptoSignBatch(curve, cases, sfRows, nodeSigsTsv);
    const nodeSfSumPath = path.join(opts.workDir, `dir2_node_crypto_sf_verify_${curve}.json`);
    const tNodeVer = performance.now();
    execFileSync(opts.sfOracle, ["verify-batch", curve, nodeSigsTsv, nodeSfSumPath], {
      stdio: "inherit",
    });
    const nodeSfVerMs = Math.round(performance.now() - tNodeVer);
    const nodeSum = JSON.parse(fs.readFileSync(nodeSfSumPath, "utf8"));
    dir2Matrix.push({
      direction: "oracle_signs_silverfire_verifies",
      oracle: "node_crypto",
      oracle_slot: "node_crypto",
      curve,
      cases: nodeSum.total,
      valid_passed: nodeSum.valid_passed,
      mismatches: nodeSum.mismatches,
      tamper_checks: nodeSum.tamper_checks,
      tamper_kills: nodeSum.tamper_kills,
      high_s_observed: nodeSum.high_s_observed,
      high_s_rejected_cip49: nodeSum.high_s_rejected_cip49,
      high_s_accepted_after_low_s_norm: nodeSum.high_s_accepted_after_low_s_norm,
      oracle_sign_ms: nodeSignMs,
      silverfire_verify_ms: nodeSfVerMs,
    });
    totalCrossVerifications += nodeSum.total;
    totalTamperChecks += nodeSum.tamper_checks;
    totalTamperKills += nodeSum.tamper_kills;
    totalMismatches += nodeSum.mismatches;

    // RFC 6979 cross-oracle determinism parity (Silverfire vs OpenSSL vs libgcrypt [+ Nettle-HMAC/GMP on secp256k1])
    let osslExact = 0;
    let gcryExact = 0;
    let nettleGmpExact = 0;
    for (let i = 0; i < opts.count; i++) {
      const sfR = sfRows[i][4];
      const sfSLow = lowSHex(curve, sfRows[i][5]);
      const oR = oracleRowsByName.openssl[i][4];
      const oSLow = lowSHex(curve, oracleRowsByName.openssl[i][5]);
      const gR = oracleRowsByName.libgcrypt[i][4];
      const gSLow = lowSHex(curve, oracleRowsByName.libgcrypt[i][5]);
      if (sfR === oR && sfSLow === oSLow) osslExact++;
      if (sfR === gR && sfSLow === gSLow) gcryExact++;
      if (curve === "secp256k1") {
        const nR = oracleRowsByName.nettle[i][4];
        const nSLow = lowSHex(curve, oracleRowsByName.nettle[i][5]);
        if (sfR === nR && sfSLow === nSLow) nettleGmpExact++;
      }
    }
    rfc6979Determinism[curve] = {
      cases: opts.count,
      silverfire_eq_openssl_low_s: osslExact,
      silverfire_eq_libgcrypt_low_s: gcryExact,
      ...(curve === "secp256k1" ? { silverfire_eq_nettle_hmac_gmp_low_s: nettleGmpExact } : {}),
    };
  }

  // Clean up temporary work directory
  fs.rmSync(opts.workDir, { recursive: true, force: true });

  // Hash all harness sources deterministically
  const harnessFiles = [
    "examples/oracles/ecdsa/cag31_interop/Makefile",
    "examples/oracles/ecdsa/cag31_interop/cag31_c_oracle.c",
    "examples/oracles/ecdsa/cag31_interop/cag31_runner.mjs",
    "examples/oracles/ecdsa/cag31_interop/mbt/main.mbt",
    "examples/oracles/ecdsa/cag31_interop/mbt/moon.mod",
    "examples/oracles/ecdsa/cag31_interop/mbt/moon.pkg",
    "examples/oracles/ecdsa/cag31_interop/mbt/moon.work",
  ];
  const harnessSourceSha256 = {};
  for (const rel of harnessFiles) {
    harnessSourceSha256[rel] = sha256FileHex(path.join(REPO_ROOT, rel));
  }

  const expectedMinTotal = 4 * 2 * 2 * opts.count;
  const passed =
    totalMismatches === 0 &&
    totalCrossVerifications >= expectedMinTotal &&
    totalTamperKills === totalTamperChecks &&
    totalTamperChecks >= expectedMinTotal;

  const receipt = {
    schema_version: 1,
    gate_id: "CAG-31",
    title: "Bidirectional 4-Oracle x 2-Direction x 2-Curve ECDSA Differential Interoperability Receipt",
    generated_at_utc: new Date().toISOString(),
    host: os.hostname(),
    arch: os.arch(),
    platform: `${os.platform()} ${os.release()}`,
    oracle_versions: {
      silverfire_moonbit: moonVersion,
      openssl_libcrypto: cVersions.openssl,
      libgcrypt: cVersions.libgcrypt,
      nettle_hogweed: cVersions.nettle_hogweed,
      gmp: cVersions.gmp,
      node_crypto: `Node.js ${process.version} (OpenSSL ${process.versions.openssl})`,
    },
    counts: {
      oracles: 4,
      directions: 2,
      curves: 2,
      cases_per_cell: opts.count,
      total_cross_verifications: totalCrossVerifications,
      total_tamper_checks: totalTamperChecks,
      total_tamper_kills: totalTamperKills,
      mismatches: totalMismatches,
      unexplained_mismatches: totalMismatches,
    },
    rfc6979_cross_oracle_determinism: rfc6979Determinism,
    direction_1_silverfire_signs_oracles_verify: dir1Matrix,
    direction_2_oracles_sign_silverfire_verifies: dir2Matrix,
    divergences_and_notes: [
      "Low-S malleability policy: OpenSSL, libgcrypt, Nettle/Hogweed, and node:crypto emit raw RFC 6979 / randomized s in [1, n-1] (~50% high-S). On secp256k1, Silverfire verifies every raw signature under AllowHighS profiles (Secp256k1P1363, Secp256k1Der), strictly rejects every high-S signature under Secp256k1Cip49 with InvalidSignature(HighSRejected), and verifies the low-S-normalized (r, n-s) under Secp256k1Cip49. On P-256, Silverfire accepts both low-S and high-S under P256P1363 and P256FipsCustody per FIPS 186-5 / ACVP.",
      "Nettle/Hogweed 4.0 curve catalog: upstream Nettle 4.0 exports nettle_get_secp_256r1() (P-256) and omits secp256k1. On P-256, slot 3 executes native Nettle/Hogweed 4.0 ecdsa_sign/ecdsa_verify; on secp256k1, slot 3 executes an independent Nettle 4.0 SHA-256/HMAC-SHA256 RFC 6979 + GNU GMP textbook affine ECDSA implementation sharing zero code with Silverfire, OpenSSL, or libgcrypt.",
      "node:crypto backend disclosure: Node.js node:crypto links OpenSSL internally for primitive operations while providing an independent JS/SPKI/SEC1/IEEE-P1363 API boundary; libgcrypt and Nettle/Hogweed+GMP provide completely independent non-OpenSSL cryptographic codebases.",
      "Silverfire Direction 1 signs through the real shipped EcdsaCustodySigner::sign_prehashed_typed backed by native GuardedSecretVault::open_native_strict() + POSIX FileJournalSink (Secp256k1Cip49 for secp256k1, P256FipsCustody for P-256).",
    ],
    harness_source_sha256: harnessSourceSha256,
    verdict: passed ? "PASS" : "FAIL",
  };

  fs.mkdirSync(path.dirname(opts.out), { recursive: true });
  fs.writeFileSync(opts.out, JSON.stringify(receipt, null, 2) + "\n", "utf8");

  console.log(
    `CAG31_INTEROP verdict=${receipt.verdict} cross_verifications=${totalCrossVerifications} tamper_kills=${totalTamperKills}/${totalTamperChecks} mismatches=${totalMismatches} receipt=${opts.out}`
  );
  if (!passed) {
    process.exit(1);
  }
}

main();
