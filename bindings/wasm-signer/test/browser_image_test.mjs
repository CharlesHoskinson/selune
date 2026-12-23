import assert from "node:assert/strict";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir, hostname } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { checkBrowserImage } from "../scripts/browser_image.mjs";
import { computeImageManifestDigest, sha256File } from "./scoped_timing.mjs";

test("relocation preserves pins and refuses browser and image drift", t => {
  const root = mkdtempSync(join(tmpdir(), "browser-lock-"));
  t.after(() => rmSync(root, { recursive: true, force: true }));
  const exe = join(root, "browser");
  writeFileSync(exe, "test fixture");
  writeFileSync(join(root, "data"), "image fixture");
  const digest = sha256File(exe);
  const lock = { hostPlatform: { host: "reference" }, chromium: {
    executableRelToPlaywrightCache: "browser",
    executableSha256: digest.sha256, executableByteLength: digest.byteLength,
    imageFiles: [{ file: "data" }],
    imageManifestSha256: computeImageManifestDigest(root, ["data"]).imageManifestSha256,
  }};
  const local = checkBrowserImage(lock, root);
  assert.equal(local.executablePath, exe);
  assert.equal(local.host, hostname());
  assert.equal(local.measured, false);
  assert.equal(local.admitted, false);
  assert.equal(lock.hostPlatform.host, "reference");
  assert.equal(lock.chromium.executablePath, undefined);
  writeFileSync(join(root, "data"), "changed");
  assert.throws(() => checkBrowserImage(lock, root), /image differs/);
  writeFileSync(exe, "changed");
  assert.throws(() => checkBrowserImage(lock, root), /executable differs/);
  lock.chromium.executableRelToPlaywrightCache = "../browser";
  assert.throws(() => checkBrowserImage(lock, root), /cache-relative/);
});
