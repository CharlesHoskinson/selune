// WF-01 checks the externally approved decision packet. Journal validation and
// live execution belong to the replay runner. This check never publishes.
import { readFileSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { fileURLToPath } from "node:url";
import { dirname, resolve } from "node:path";
import assert from "node:assert/strict";

const root = fileURLToPath(new URL("../../../", import.meta.url));
const git = (...args) => execFileSync("git", ["--no-replace-objects", ...args],
  { cwd: root, encoding: "utf8" }).trim();
function load(file, digest) {
  assert.match(digest, /^[a-f0-9]{64}$/);
  const bytes = readFileSync(file);
  assert.equal(createHash("sha256").update(bytes).digest("hex"), digest);
  return JSON.parse(bytes);
}
try {
  const file = process.env.SILVERFIRE_REVIEW;
  assert.ok(file && process.env.SILVERFIRE_REVIEW_SHA256, "missing external review or trusted digest");
  const decision = load(file, process.env.SILVERFIRE_REVIEW_SHA256);
  assert.equal(decision.schema, "silverfire-release-review/1");
  assert.equal(git("status", "--porcelain"), "", "dirty candidate");
  assert.equal(decision.head, git("rev-parse", "HEAD"));
  assert.equal(decision.tree, git("rev-parse", "HEAD^{tree}"));
  assert.match(decision.verifier_sha256, /^[a-f0-9]{64}$/);
  for (const key of ["implementation", "independent_review", "replay", "live_tools"]) {
    const doc = load(resolve(dirname(file), key + ".json"), decision[key]);
    assert.equal(doc.kind, key);
    assert.equal(doc.head, decision.head);
    assert.equal(doc.tree, decision.tree);
    assert.equal(doc.outcome, "passed");
    if (key === "live_tools") assert.ok(Array.isArray(doc.argv) && doc.argv.includes("--live-tools"));
  }
  for (const [name, count] of [["odinset", 30], ["fullgate", 10]]) {
    const v = load(resolve(dirname(file), name + ".json"), decision[name]);
    assert.equal(v.schema, "sf11-replay-verdict/1");
    assert.ok(v.gate === "SF11-P5-" + name || v.gate.startsWith("SF11-P5-" + name + "-"));
    for (const k of ["head", "tree", "verifier_sha256"]) assert.equal(v[k], decision[k]);
    assert.equal(v.jobs, count);
    assert.equal(v.dbos_status, "SUCCESS");
    assert.equal(v.verdict, "MATCH");
    for (const k of ["failed", "unchecked", "known_holds"]) assert.deepEqual(v[k], []);
    for (const k of ["plan_sha256", "snapshot_sha256"]) assert.match(v[k], /^[a-f0-9]{64}$/);
  }
  assert.equal(decision.release_eligibility, "eligible");
  console.log("Verified the approved decision packet for " + decision.head);
} catch (error) {
  console.error("WF-01 held", error.message);
  process.exitCode = 1;
}
