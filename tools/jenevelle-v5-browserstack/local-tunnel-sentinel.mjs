#!/usr/bin/env node
/**
 * Jenevelle v5 BrowserStack Local Tunnel Sentinel
 *
 * Strictly host-agnostic (OR-05): receives access key exclusively from
 * process environment / caller-injected memory. Never passes `binarypath` to
 * `browserstack-local` unless verified present as a regular file on disk.
 * Guarantees deterministic start -> verify -> stop teardown lifecycle.
 */

import { spawn } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import http from "node:http";
import os from "node:os";
import path from "node:path";

/**
 * Verifies a candidate binary path exists on disk as a regular file.
 */
export function verifyBinaryPathOnDisk(candidatePath) {
  if (typeof candidatePath !== "string") return false;
  const trimmed = candidatePath.trim();
  if (trimmed.length === 0) return false;
  try {
    return fs.existsSync(trimmed) && fs.statSync(trimmed).isFile();
  } catch {
    return false;
  }
}

/**
 * Constructs BrowserStack Local start options.
 * CRITICAL: omits `binarypath` unless verified present on disk.
 */
export function buildLocalTunnelStartOptions({
  accessKey,
  localIdentifier,
  binaryPath = null,
  onlyAutomate = true,
  forceLocal = false,
}) {
  if (typeof accessKey !== "string" || accessKey.trim().length === 0) {
    throw new Error("credential_environment_missing:BROWSERSTACK_ACCESS_KEY");
  }
  const opts = {
    key: accessKey,
    localIdentifier: String(localIdentifier || "jenevelle-v5-local"),
    onlyAutomate: Boolean(onlyAutomate),
    forceLocal: Boolean(forceLocal),
  };
  if (verifyBinaryPathOnDisk(binaryPath)) {
    opts.binarypath = binaryPath.trim();
  }
  return opts;
}

/**
 * Performs a scoped loopback HTTP GET probe against a 127.0.0.1 health URL.
 */
function probeLoopbackHealth(healthUrl, timeoutMs = 4000) {
  return new Promise((resolve) => {
    let parsed;
    try {
      parsed = new URL(healthUrl);
    } catch {
      resolve({ ok: false, status: 0, reason: "invalid_health_url" });
      return;
    }
    if (parsed.hostname !== "127.0.0.1" && parsed.hostname !== "localhost") {
      resolve({ ok: false, status: 0, reason: "non_loopback_fixture_refused" });
      return;
    }
    const req = http.request(
      {
        hostname: parsed.hostname,
        port: parsed.port || 80,
        path: `${parsed.pathname}${parsed.search}`,
        method: "GET",
        timeout: timeoutMs,
      },
      (res) => {
        const chunks = [];
        res.on("data", (c) => chunks.push(c));
        res.on("end", () => {
          const ok = res.statusCode >= 200 && res.statusCode < 300;
          resolve({
            ok,
            status: res.statusCode || 0,
            reason: ok ? "health_ok" : `health_http_${res.statusCode}`,
            body: Buffer.concat(chunks).toString("utf8").slice(0, 256),
          });
        });
      }
    );
    req.on("timeout", () => {
      req.destroy(new Error("health_probe_timeout"));
    });
    req.on("error", (err) => {
      resolve({
        ok: false,
        status: 0,
        reason: err && err.code ? `health_err_${err.code}` : "health_probe_error",
      });
    });
    req.end();
  });
}

/**
 * Creates a managed Local Tunnel Sentinel with start(), verify(), stop(),
 * and getStatus() supporting deterministic loopback_mock mode (Wave 2 N08-B)
 * and production browserstack_local mode (Wave 3 N08-C).
 */
export function createLocalTunnelSentinel({
  mode = "loopback_mock",
  fixtureHealthUrl,
  localIdentifier = `jenevelle-v5-${process.pid}`,
  binaryPath = null,
  accessKey = null,
  redactor = null,
  faultMode = null,
  browserstackLocalFactory = null,
  scratchDir = null,
  forceLocal = false,
} = {}) {
  const redact = (msg) => (redactor ? redactor.redactString(String(msg || "")) : String(msg || ""));

  const defaultBinaryCandidate =
    binaryPath ||
    process.env.BROWSERSTACK_LOCAL_BINARY ||
    path.join(os.homedir(), ".browserstack", "BrowserStackLocal");
  const resolvedBinary =
    mode === "browserstack_local_binary"
      ? verifyBinaryPathOnDisk(defaultBinaryCandidate)
        ? defaultBinaryCandidate
        : null
      : verifyBinaryPathOnDisk(binaryPath)
        ? binaryPath
        : null;

  const state = {
    mode,
    local_identifier: String(localIdentifier),
    started: false,
    verified: false,
    stopped: false,
    start_count: 0,
    verify_count: 0,
    stop_count: 0,
    binarypath_verified_on_disk: Boolean(resolvedBinary),
    binarypath_passed: false,
    teardown_status: "not_started",
    last_error: null,
  };

  let bsLocalInstance = null;
  let bsLocalChild = null;
  let tempConfigPath = null;

  const cleanupTempConfig = () => {
    if (tempConfigPath) {
      try {
        fs.rmSync(tempConfigPath, { force: true });
      } catch {
        // Ignore unlink errors during cleanup.
      }
      tempConfigPath = null;
    }
  };

  return {
    async start() {
      state.start_count += 1;
      const startOpts = buildLocalTunnelStartOptions({
        accessKey: accessKey || "LOOPBACK_MOCK_PLACEHOLDER_KEY",
        localIdentifier: state.local_identifier,
        binaryPath: mode === "browserstack_local_binary" ? resolvedBinary : binaryPath,
        forceLocal,
      });
      state.binarypath_passed = Object.prototype.hasOwnProperty.call(startOpts, "binarypath");

      if (faultMode === "tunnel_start_error") {
        state.started = false;
        state.teardown_status = "skipped_unstarted";
        state.last_error = "simulated_tunnel_start_error";
        return { ok: false, reason: "tunnel_start_failed", status: this.getStatus() };
      }

      if (mode === "loopback_mock") {
        state.started = true;
        state.teardown_status = "running";
        return { ok: true, reason: "loopback_tunnel_started", status: this.getStatus() };
      }

      if (mode === "browserstack_local_binary") {
        if (!resolvedBinary) {
          state.started = false;
          state.teardown_status = "skipped_unstarted";
          state.last_error = "browserstack_local_binary_not_found_on_disk";
          return { ok: false, reason: "tunnel_binary_missing", status: this.getStatus() };
        }
        try {
          const cfgDir = scratchDir || os.tmpdir();
          fs.mkdirSync(cfgDir, { recursive: true });
          tempConfigPath = path.join(
            cfgDir,
            `bslocal-${process.pid}-${crypto.randomBytes(6).toString("hex")}.yml`
          );
          const yamlLines = [
            `key: "${String(startOpts.key).replace(/\\/g, "\\\\").replace(/"/g, '\\"')}"`,
            `localIdentifier: "${state.local_identifier}"`,
            "onlyAutomate: true",
            "force: true",
            "disableDashboard: true",
            "verbose: 1",
          ];
          if (forceLocal) {
            yamlLines.push("forceLocal: true");
          }
          fs.writeFileSync(tempConfigPath, `${yamlLines.join("\n")}\n`, { mode: 0o600 });

          // Pass only non-secret --config-file path in argv; never pass key in argv.
          const args = ["--config-file", tempConfigPath];
          await new Promise((resolve, reject) => {
            let settled = false;
            const child = spawn(resolvedBinary, args, {
              stdio: ["ignore", "pipe", "pipe"],
              env: { PATH: process.env.PATH || "/usr/bin:/bin", HOME: os.homedir() },
            });
            bsLocalChild = child;

            let combined = "";
            const timer = setTimeout(() => {
              if (!settled) {
                settled = true;
                try {
                  child.kill("SIGTERM");
                } catch {}
                reject(new Error("browserstack_local_start_timeout"));
              }
            }, 30000);

            const onChunk = (chunk) => {
              const text = redact(chunk.toString("utf8"));
              combined += text;
              if (
                !settled &&
                /You can now access your local server|Press Ctrl-C to exit|Connected/i.test(combined)
              ) {
                settled = true;
                clearTimeout(timer);
                resolve();
              }
            };

            child.stdout.on("data", onChunk);
            child.stderr.on("data", onChunk);
            child.on("error", (err) => {
              if (!settled) {
                settled = true;
                clearTimeout(timer);
                reject(new Error(redact(err && err.message ? err.message : "spawn_error")));
              }
            });
            child.on("close", (code) => {
              if (!settled) {
                settled = true;
                clearTimeout(timer);
                reject(new Error(`browserstack_local_exited_early:${code}`));
              }
            });
          });

          state.started = true;
          state.teardown_status = "running";
          return { ok: true, reason: "browserstack_local_binary_started", status: this.getStatus() };
        } catch (err) {
          cleanupTempConfig();
          state.started = false;
          state.teardown_status = "skipped_unstarted";
          state.last_error = redact(err && err.message ? err.message : "browserstack_local_start_error");
          return { ok: false, reason: "tunnel_start_failed", status: this.getStatus() };
        }
      }

      if (mode === "browserstack_local") {
        try {
          const factory =
            typeof browserstackLocalFactory === "function"
              ? browserstackLocalFactory
              : async () => {
                  const mod = await import("browserstack-local");
                  const LocalCtor = mod.Local || (mod.default && mod.default.Local);
                  return new LocalCtor();
                };
          bsLocalInstance = await factory();
          await new Promise((resolve, reject) => {
            bsLocalInstance.start(startOpts, (err) => {
              if (err) reject(err);
              else resolve();
            });
          });
          state.started = true;
          state.teardown_status = "running";
          return { ok: true, reason: "browserstack_local_started", status: this.getStatus() };
        } catch (err) {
          state.started = false;
          state.teardown_status = "skipped_unstarted";
          state.last_error = redact(err && err.message ? err.message : "browserstack_local_start_error");
          return { ok: false, reason: "tunnel_start_failed", status: this.getStatus() };
        }
      }

      state.last_error = `unsupported_tunnel_mode:${mode}`;
      return { ok: false, reason: "unsupported_tunnel_mode", status: this.getStatus() };
    },

    async verify() {
      state.verify_count += 1;
      if (!state.started) {
        return { ok: false, reason: "tunnel_not_started", status: this.getStatus() };
      }
      if (faultMode === "tunnel_verify_failed") {
        state.verified = false;
        state.last_error = "simulated_tunnel_verify_failed";
        return { ok: false, reason: "tunnel_verify_failed", status: this.getStatus() };
      }
      if (!fixtureHealthUrl) {
        state.verified = false;
        state.last_error = "missing_fixture_health_url";
        return { ok: false, reason: "missing_fixture_health_url", status: this.getStatus() };
      }
      const probe = await probeLoopbackHealth(fixtureHealthUrl);
      if (!probe.ok) {
        state.verified = false;
        state.last_error = redact(probe.reason);
        return { ok: false, reason: probe.reason, status: this.getStatus() };
      }
      state.verified = true;
      return { ok: true, reason: "tunnel_verified", probe_status: probe.status, status: this.getStatus() };
    },

    async stop() {
      if (!state.started) {
        state.teardown_status = "skipped_unstarted";
        return { ok: true, status: this.getStatus() };
      }
      if (state.stopped) {
        return { ok: state.teardown_status === "closed", status: this.getStatus() };
      }
      state.stop_count += 1;
      if (faultMode === "tunnel_stop_error") {
        state.stopped = true;
        state.teardown_status = "close_failed";
        state.last_error = "simulated_tunnel_stop_error";
        return { ok: false, status: this.getStatus() };
      }
      if (mode === "browserstack_local_binary" && bsLocalChild) {
        try {
          await new Promise((resolve) => {
            if (bsLocalChild.exitCode !== null || bsLocalChild.killed) {
              resolve();
              return;
            }
            const killTimer = setTimeout(() => {
              try {
                bsLocalChild.kill("SIGKILL");
              } catch {}
              resolve();
            }, 5000);
            bsLocalChild.once("close", () => {
              clearTimeout(killTimer);
              resolve();
            });
            try {
              bsLocalChild.kill("SIGTERM");
            } catch {
              clearTimeout(killTimer);
              resolve();
            }
          });
          cleanupTempConfig();
          state.stopped = true;
          state.teardown_status = "closed";
          return { ok: true, status: this.getStatus() };
        } catch (err) {
          cleanupTempConfig();
          state.stopped = true;
          state.teardown_status = "close_failed";
          state.last_error = redact(err && err.message ? err.message : "browserstack_local_stop_error");
          return { ok: false, status: this.getStatus() };
        }
      }
      if (mode === "browserstack_local" && bsLocalInstance) {
        try {
          await new Promise((resolve, reject) => {
            bsLocalInstance.stop((err) => {
              if (err) reject(err);
              else resolve();
            });
          });
          state.stopped = true;
          state.teardown_status = "closed";
          return { ok: true, status: this.getStatus() };
        } catch (err) {
          state.stopped = true;
          state.teardown_status = "close_failed";
          state.last_error = redact(err && err.message ? err.message : "browserstack_local_stop_error");
          return { ok: false, status: this.getStatus() };
        }
      }
      state.stopped = true;
      state.teardown_status = "closed";
      return { ok: true, status: this.getStatus() };
    },

    getStatus() {
      return { ...state };
    },
  };
}
