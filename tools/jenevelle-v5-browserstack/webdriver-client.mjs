#!/usr/bin/env node
/**
 * Jenevelle v5 W3C WebDriver Protocol Client (HTTPS-only for remote hosts)
 *
 * Strictly host-agnostic (OR-05): authenticates solely via in-memory HTTP
 * Basic Authorization header constructed from injected environment credentials.
 * Never embeds credentials in URLs, logs, errors, or sanitized metadata.
 * Permits plain HTTP exclusively for 127.0.0.1 loopback mock testing when
 * `allowLoopbackMock: true` is explicitly selected.
 */

import http from "node:http";
import https from "node:https";
import { buildHttpsAuthContext, createRedactor } from "./launcher-seam.mjs";

const LOOPBACK_HOSTS = new Set(["127.0.0.1", "::1", "[::1]", "localhost"]);

function isLoopbackHost(hostname) {
  return LOOPBACK_HOSTS.has(String(hostname || "").toLowerCase());
}

/**
 * Classifies W3C WebDriver error payloads into exact Jenevelle v5 reason codes.
 */
export function classifyWebDriverError(httpStatus, wdError, message) {
  const errCode = String(wdError || "").toLowerCase();
  const msg = String(message || "").toLowerCase();
  if (
    errCode === "session not created" ||
    msg.includes("unsupported") ||
    msg.includes("not supported") ||
    msg.includes("os/browser") ||
    msg.includes("invalid capabilities") ||
    msg.includes("device not available")
  ) {
    return { verdict: "unsupported", reason: "provider_tuple_unsupported" };
  }
  if (httpStatus === 401 || httpStatus === 403 || msg.includes("unauthorized") || msg.includes("forbidden")) {
    return { verdict: "failed", reason: "provider_auth_rejected" };
  }
  if (errCode === "timeout" || errCode === "script timeout" || msg.includes("timed out")) {
    return { verdict: "timeout", reason: "session_timeout" };
  }
  return { verdict: "tool-error", reason: errCode ? `webdriver_${errCode.replace(/\s+/g, "_")}` : "webdriver_protocol_error" };
}

export class WebDriverClient {
  constructor({
    hubUrl,
    credentials,
    allowLoopbackMock = false,
    defaultTimeoutMs = 30000,
    redactor = null,
  }) {
    if (!hubUrl || typeof hubUrl !== "string") {
      throw new Error("invalid_provider_url");
    }
    const parsed = new URL(hubUrl);
    if (parsed.username || parsed.password) {
      throw new Error("url_embedded_credentials_forbidden");
    }
    const loopback = isLoopbackHost(parsed.hostname);
    if (parsed.protocol === "http:") {
      if (!allowLoopbackMock || !loopback) {
        throw new Error("insecure_provider_transport");
      }
    } else if (parsed.protocol !== "https:") {
      throw new Error("insecure_provider_transport");
    }

    if (parsed.protocol === "https:") {
      const authCtx = buildHttpsAuthContext(credentials, hubUrl);
      if (!authCtx.ok) {
        throw new Error(authCtx.reason);
      }
      this._authHeader = authCtx.headers.Authorization;
    } else {
      if (
        !credentials ||
        typeof credentials.username !== "string" ||
        typeof credentials.accessKey !== "string" ||
        !credentials.username.trim() ||
        !credentials.accessKey.trim()
      ) {
        throw new Error("credential_environment_missing");
      }
      const basic = Buffer.from(
        `${credentials.username}:${credentials.accessKey}`,
        "utf8"
      ).toString("base64");
      this._authHeader = `Basic ${basic}`;
    }

    this._baseUrl = hubUrl.replace(/\/+$/, "");
    this._parsedBase = parsed;
    this._isHttps = parsed.protocol === "https:";
    this._isLoopback = loopback;
    this._defaultTimeoutMs = defaultTimeoutMs;
    this._redactor = redactor || createRedactor(credentials);
    this.sessionRequestsCount = 0;
    this.requestLogSanitized = [];
  }

  get isLoopback() {
    return this._isLoopback;
  }

  _request(method, relPath, bodyObj = null, { timeoutMs, signal } = {}) {
    const effectiveTimeout = typeof timeoutMs === "number" ? timeoutMs : this._defaultTimeoutMs;
    const fullUrl = new URL(`${this._baseUrl}${relPath}`);
    const payload = bodyObj === null ? null : Buffer.from(JSON.stringify(bodyObj), "utf8");
    const transport = this._isHttps ? https : http;

    const meta = {
      method: String(method).toUpperCase(),
      protocol: fullUrl.protocol,
      host: fullUrl.host,
      pathname: fullUrl.pathname,
      auth_scheme: this._isHttps ? "https_basic_redacted" : "loopback_mock_basic_redacted",
      url_contains_userinfo: false,
    };
    this.requestLogSanitized.push(meta);

    return new Promise((resolve, reject) => {
      if (signal && signal.aborted) {
        const err = new Error("run_cancelled");
        err.kind = "cancelled";
        reject(err);
        return;
      }

      const headers = {
        Authorization: this._authHeader,
        Accept: "application/json",
      };
      if (payload !== null) {
        headers["Content-Type"] = "application/json; charset=utf-8";
        headers["Content-Length"] = String(payload.length);
      }

      let settled = false;
      const doneResolve = (val) => {
        if (settled) return;
        settled = true;
        cleanup();
        resolve(val);
      };
      const doneReject = (err) => {
        if (settled) return;
        settled = true;
        cleanup();
        reject(err);
      };

      const req = transport.request(
        {
          hostname: fullUrl.hostname,
          port: fullUrl.port || (this._isHttps ? 443 : 80),
          path: `${fullUrl.pathname}${fullUrl.search}`,
          method: meta.method,
          headers,
        },
        (res) => {
          const chunks = [];
          res.on("data", (chunk) => chunks.push(chunk));
          res.on("end", () => {
            const rawText = Buffer.concat(chunks).toString("utf8");
            const safeText = this._redactor.redactString(rawText);
            let parsedJson = null;
            try {
              parsedJson = rawText.length > 0 ? JSON.parse(rawText) : {};
            } catch {
              parsedJson = { raw: safeText.slice(0, 300) };
            }

            if (res.statusCode >= 200 && res.statusCode < 300) {
              doneResolve({
                status: res.statusCode,
                value:
                  parsedJson && Object.prototype.hasOwnProperty.call(parsedJson, "value")
                    ? parsedJson.value
                    : parsedJson,
                metadata: meta,
              });
              return;
            }

            const errVal = parsedJson && parsedJson.value ? parsedJson.value : parsedJson || {};
            const wdErr = errVal.error || `http_${res.statusCode}`;
            const wdMsg = this._redactor.redactString(errVal.message || safeText.slice(0, 240));
            const classified = classifyWebDriverError(res.statusCode, wdErr, wdMsg);
            const err = new Error(wdMsg || classified.reason);
            err.kind = "webdriver_http";
            err.httpStatus = res.statusCode;
            err.wdError = String(wdErr);
            err.verdict = classified.verdict;
            err.reason = classified.reason;
            doneReject(err);
          });
        }
      );

      const onAbort = () => {
        req.destroy();
        const err = new Error("run_cancelled");
        err.kind = "cancelled";
        err.verdict = "cancelled";
        err.reason = "run_cancelled";
        doneReject(err);
      };

      const timer = setTimeout(() => {
        req.destroy();
        const err = new Error("session_timeout");
        err.kind = "timeout";
        err.verdict = "timeout";
        err.reason = "session_timeout";
        doneReject(err);
      }, effectiveTimeout);

      const cleanup = () => {
        clearTimeout(timer);
        if (signal) {
          signal.removeEventListener("abort", onAbort);
        }
      };

      if (signal) {
        signal.addEventListener("abort", onAbort, { once: true });
      }

      req.on("error", (netErr) => {
        const msg = this._redactor.redactString(netErr && netErr.message ? netErr.message : "network_error");
        const err = new Error(msg);
        err.kind = "network";
        err.verdict = "tool-error";
        err.reason = netErr && netErr.code ? `network_${netErr.code}` : "network_error";
        doneReject(err);
      });

      if (payload !== null) {
        req.write(payload);
      }
      req.end();
    });
  }

  async createSession(alwaysMatchCapabilities, opts = {}) {
    this.sessionRequestsCount += 1;
    const res = await this._request(
      "POST",
      "/session",
      { capabilities: { alwaysMatch: alwaysMatchCapabilities } },
      opts
    );
    const val = res.value || {};
    const sessionId = val.sessionId || res.sessionId || null;
    if (!sessionId || typeof sessionId !== "string") {
      const err = new Error("webdriver_missing_session_id");
      err.verdict = "tool-error";
      err.reason = "webdriver_missing_session_id";
      throw err;
    }
    return {
      sessionId: this._redactor.redactString(sessionId),
      capabilities: this._redactor.redactValue(val.capabilities || {}),
      metadata: res.metadata,
    };
  }

  async setWindowRect(sessionId, { width, height }, opts = {}) {
    return this._request(
      "POST",
      `/session/${encodeURIComponent(sessionId)}/window/rect`,
      { width, height, x: 0, y: 0 },
      opts
    );
  }

  async navigateTo(sessionId, url, opts = {}) {
    return this._request(
      "POST",
      `/session/${encodeURIComponent(sessionId)}/url`,
      { url },
      opts
    );
  }

  async executeScript(sessionId, script, args = [], opts = {}) {
    const res = await this._request(
      "POST",
      `/session/${encodeURIComponent(sessionId)}/execute/sync`,
      { script, args },
      opts
    );
    return res.value;
  }

  async takeScreenshot(sessionId, opts = {}) {
    const res = await this._request(
      "GET",
      `/session/${encodeURIComponent(sessionId)}/screenshot`,
      null,
      opts
    );
    const b64 = typeof res.value === "string" ? res.value : "";
    return Buffer.from(b64, "base64");
  }

  async deleteSession(sessionId, opts = {}) {
    return this._request(
      "DELETE",
      `/session/${encodeURIComponent(sessionId)}`,
      null,
      { timeoutMs: opts.timeoutMs || 25000 }
    );
  }
}
