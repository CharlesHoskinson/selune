// Check local browser bytes without changing the release lock or launching a browser.
import { homedir, hostname } from "node:os";
import { dirname, join, resolve, isAbsolute } from "node:path";
import { fileURLToPath } from "node:url";
import {
  computeImageManifestDigest, loadChromiumRuntimeLock, sha256File,
} from "../test/scoped_timing.mjs";

export function checkBrowserImage(lock, cache) {
  const ch = lock.chromium;
  const rel = ch.executableRelToPlaywrightCache;
  if (!rel || isAbsolute(rel) || rel.split("/").includes("..")) {
    throw new Error("Invalid cache-relative executable in Chromium lock");
  }
  const executablePath = resolve(cache, rel);
  const exe = sha256File(executablePath);
  if (exe.sha256 !== ch.executableSha256 || exe.byteLength !== ch.executableByteLength) {
    throw new Error("Chromium executable differs from the lock");
  }
  const image = computeImageManifestDigest(dirname(executablePath), ch.imageFiles.map(f => f.file));
  if (image.imageManifestSha256 !== ch.imageManifestSha256) {
    throw new Error("Chromium image differs from the lock");
  }
  return { host: hostname(), executablePath, executableSha256: exe.sha256,
    imageManifestSha256: image.imageManifestSha256, measured: false, admitted: false };
}

function run() {
  const lock = loadChromiumRuntimeLock();
  const { platform, arch } = lock.hostPlatform;
  if (process.platform !== platform || process.arch !== arch) {
    throw new Error(`Unsupported timing platform. The lock requires ${platform}-${arch}.`);
  }
  const cache = process.env.PLAYWRIGHT_BROWSERS_PATH ||
    join(process.env.XDG_CACHE_HOME || join(homedir(), ".cache"), "ms-playwright");
  console.log(JSON.stringify(checkBrowserImage(lock, cache), null, 2));
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try { run(); } catch (err) { console.error(err.message); process.exitCode = 1; }
}
