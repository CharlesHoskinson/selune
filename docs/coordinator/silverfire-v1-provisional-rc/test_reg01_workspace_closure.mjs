#!/usr/bin/env node
// Workspace closure checks for the provisional RC verifier (REG-01, REG-02, REG-03).
// Reconstruction written for sf11-odin122. The original file of this name at 1c67e7e7 was not found on Odin.
// It never runs a build: a stand-in moon records any call and exits 86.
// Exit codes: 0 = pass, 1 = check failed, 98 = setup or argument error.
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import crypto from "node:crypto";
import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const VERIFIER_REL = "docs/coordinator/silverfire-v1-provisional-rc/verify_provisional_rc.mjs";
const TOOLS = ["warden", "mars", "toolchain"];
const TOOLCHAIN = "libs/toolchain/moon.mod";
const VENDOR = "vendor/moonbitlang_x/moon.mod";
const CASES = {
  "self-controls": ["self_control_unknown_mode_refused", "self_control_empty_results_refused", "self_control_preexisting_dir_preserved"],
  prebuild: ["workspace_closure", "untracked_toolchain", "untracked_vendor", "staged_only_index", "checkout_absence", "module_mismatch", "version_mismatch"],
  "reg-01": ["workspace_closure", "workspace_identity", "no_fixed_member_lists"],
  "reg-02": ["untracked_toolchain", "untracked_vendor", "staged_only_index", "checkout_absence", "module_mismatch", "version_mismatch", "checkout_identity_drift"],
  "reg-03": ["fingerprint_tracks_members", "stale_record_refused"],
};
CASES.all = [...new Set(Object.values(CASES).flat())];

class Setup extends Error {}
class Defect extends Error {}
const need = (ok, msg) => { if (!ok) throw new Defect(msg); };
const same = (a, b, msg) => need(JSON.stringify(a) === JSON.stringify(b), msg + ": got=" + JSON.stringify(a) + " expected=" + JSON.stringify(b));
const sha = (x) => crypto.createHash("sha256").update(x).digest("hex");
const cmp = (a, b) => (a < b ? -1 : a > b ? 1 : 0);

function git(root, args, input) {
  const env = { ...process.env, GIT_NO_LAZY_FETCH: "1", GIT_NO_REPLACE_OBJECTS: "1", GIT_OPTIONAL_LOCKS: "0", GIT_CONFIG_GLOBAL: "/dev/null", GIT_CONFIG_NOSYSTEM: "1" };
  for (const who of ["AUTHOR", "COMMITTER"]) {
    env["GIT_" + who + "_NAME"] = "Charles Hoskinson";
    env["GIT_" + who + "_EMAIL"] = "charles.hoskinson@gmail.com";
    env["GIT_" + who + "_DATE"] = "1797840000 +0000";
  }
  const r = spawnSync("git", ["-C", root, ...args], { env, input, encoding: "utf8", maxBuffer: 64 << 20 });
  if (r.status !== 0) throw new Setup("git " + args[0] + " failed: " + String(r.stderr).trim());
  return r.stdout.trim();
}

// Independent derivation: walk moon.mod imports at HEAD. moon.work is not read here.
function oracle(root, tool) {
  const byName = new Map();
  for (const file of git(root, ["ls-tree", "-r", "--name-only", "HEAD", "--", "libs", "vendor"]).split("\n")) {
    if (!/^(libs|vendor)\/[^/]+\/moon\.mod$/.test(file)) continue;
    const src = git(root, ["show", "HEAD:" + file]);
    const field = (k) => (new RegExp("^" + k + '\\s*=\\s*"([^"]+)"', "m").exec(src) || [])[1];
    const imports = [...src.matchAll(/^\s*import\s*\{([^}]*)\}/gm)].flatMap((m) => [...m[1].matchAll(/"([^"]+)"/g)].map((q) => q[1]));
    const dir = path.posix.dirname(file);
    need(!byName.has(field("name")), "duplicate module " + field("name"));
    byName.set(field("name"), { dir, id: field("name") + "@" + field("version"), imports });
  }
  const start = [...byName.values()].find((m) => m.dir === "libs/" + tool);
  need(start, "no manifest for " + tool);
  const seen = new Map(), todo = [start];
  while (todo.length) {
    const m = todo.pop();
    if (seen.has(m.dir)) continue;
    seen.set(m.dir, m);
    for (const dep of m.imports) {
      const next = byName.get(dep.split("@")[0]);
      need(next && next.id === dep, "unresolved import " + dep);
      todo.push(next);
    }
  }
  const members = [...seen.keys()].sort(cmp);
  return { members, modules: members.map((d) => seen.get(d).id), pairs: members.map((d) => [d, git(root, ["rev-parse", "HEAD:" + d])]) };
}

// Fields of a workspace_closure or workspace_build record that do not match the repository HEAD.
// source_root may differ, because a record can come from another checkout; moon.work is checked against it.
function recordDefects(root, tool, raw) {
  const r = raw?.workspace_closure || raw?.workspace_build || raw || {};
  const o = oracle(root, tool);
  const work = "members = [\n" + o.members.map((m) => "  " + JSON.stringify(r.source_root + "/" + m)).join(",\n") + "\n]\n";
  const expected = {
    tool: [r.tool, tool],
    head: [r.head ?? r.commit, git(root, ["rev-parse", "HEAD"])],
    tree: [r.tree, git(root, ["rev-parse", "HEAD^{tree}"])],
    members: [r.members ?? r.closure_members, o.members],
    modules: [r.modules ?? r.closure_modules, o.modules],
    closure_fingerprint: [r.closure_fingerprint, sha(JSON.stringify(o.pairs))],
    moon_work_raw: [r.moon_work_raw, work],
    moon_work_sha256: [r.moon_work_sha256, sha(work)],
  };
  return Object.keys(expected).filter((k) => JSON.stringify(expected[k][0]) !== JSON.stringify(expected[k][1]));
}

function validate(mode, rows) {
  const names = CASES[mode];
  return Array.isArray(rows) && rows.length === names.length && names.every((n, i) => rows[i]?.name === n && rows[i].ok === true);
}

function newDir(dir) {
  if (fs.existsSync(dir)) throw new Setup("PREEXISTING_DIR: " + dir);
  fs.mkdirSync(dir, { recursive: true });
  return dir;
}

function makeContext(opts, work) {
  const repo = fs.realpathSync(opts.repo);
  const verifier = path.resolve(opts.verifier || path.join(repo, VERIFIER_REL));
  if (!fs.existsSync(verifier)) throw new Setup("NO_VERIFIER: " + verifier);
  const marker = path.join(work, "moon-called");
  const shim = newDir(path.join(work, "shim"));
  for (const n of ["moon", "moonc", "bwrap", "python", "python3"]) fs.writeFileSync(path.join(shim, n), '#!/bin/sh\necho "$0 $*" >> "' + marker + '"\nexit 86\n', { mode: 0o700 });
  // The MARS build runs in bwrap, so the stand-in for that is what an intact checkout reaches.
  const moonHome = newDir(path.join(work, "moon-home"));
  fs.cpSync(shim, path.join(moonHome, "bin"), { recursive: true });
  const env = { ...process.env, PATH: shim + ":" + process.env.PATH, MOON_HOME: moonHome, TMPDIR: newDir(path.join(work, "tmp")) };

  // Disposable repository: only the closure members of the real HEAD, borrowed objects, no remote.
  const fx = newDir(path.join(work, "fixture"));
  const dirs = [...new Set(TOOLS.flatMap((t) => oracle(repo, t).members)), "toolchain.lock"].sort(cmp);
  git(fx, ["init", "-q", "--initial-branch=fixture"]);
  fs.writeFileSync(path.join(fx, ".git/objects/info/alternates"), git(repo, ["rev-parse", "--path-format=absolute", "--git-path", "objects"]) + "\n");
  git(fx, ["update-index", "--index-info"], git(repo, ["ls-tree", "-r", "HEAD", "--", ...dirs]) + "\n");
  const commit = (label) => {
    const id = git(fx, ["commit-tree", git(fx, ["write-tree"]), "-m", label]);
    git(fx, ["update-ref", "--no-deref", "HEAD", id]);
    return id;
  };
  const base = commit("Closure fixture");
  git(fx, ["checkout-index", "--all"]);
  git(fx, ["update-index", "-q", "--refresh"]);
  const clean = () => { need(git(fx, ["rev-parse", "HEAD"]) === base, "fixture HEAD not restored"); need(git(fx, ["status", "--porcelain", "--untracked-files=all"]) === "", "fixture not clean"); };
  clean();

  const run = (root, tool) => {
    const r = spawnSync(process.execPath, [verifier, "--check-workspace-closure", tool, "--repo-root", root, "--json"], { cwd: root, env, encoding: "utf8", timeout: 20000 });
    const text = r.stdout + r.stderr;
    return { rc: r.status, text, record: r.status === 0 ? JSON.parse(r.stdout).workspace_closure : null };
  };
  const accept = (root, tool) => { const r = run(root, tool); need(r.rc === 0, tool + " refused: " + r.text.trim().slice(0, 300)); return r.record; };
  const refuse = (tool, ...texts) => {
    const r = run(fx, tool);
    need(r.rc === 98, tool + " rc=" + r.rc + " expected 98: " + r.text.trim().slice(0, 300));
    for (const t of texts) need(r.text.includes(t), tool + " diagnostic lacks '" + t + "': " + r.text.trim().slice(0, 400));
  };
  // Change the fixture, run the body, then put back the exact bytes, index and HEAD and prove they are back.
  const change = (files, how, body) => {
    const before = files.map(([f]) => fs.readFileSync(path.join(fx, f)));
    try {
      for (const [f, edit] of files) {
        if (how === "untracked") git(fx, ["update-index", "--force-remove", "--", f]);
        else fs.writeFileSync(path.join(fx, f), edit(fs.readFileSync(path.join(fx, f), "utf8")));
        if (how === "commit") git(fx, ["update-index", "--", f]);
      }
      if (how !== "worktree") commit(how);
      return body();
    } finally {
      files.forEach(([f], i) => fs.writeFileSync(path.join(fx, f), before[i]));
      git(fx, ["update-ref", "--no-deref", "HEAD", base]);
      git(fx, ["read-tree", base]);
      git(fx, ["update-index", "-q", "--refresh"]);
      clean();
    }
  };
  return { repo, verifier, work, env, marker, fx, accept, refuse, change, commit, clean };
}

const swap = (from, to) => (s) => { need(s.split(from).length === 2, "edit anchor '" + from + "' not unique"); return s.replace(from, () => to); };
const MISSING = "T17_WORKSPACE_CLOSURE_MISSING_MODULE", MISMATCH = "T17_WORKSPACE_CLOSURE_MODULE_MISMATCH", VERSION = "T17_WORKSPACE_CLOSURE_VERSION_MISMATCH";

const RUN = {
  workspace_closure(c) {
    return TOOLS.map((tool) => {
      const r = c.accept(c.repo, tool);
      same(recordDefects(c.repo, tool, r), [], tool + " record defects");
      return { tool, head: r.head, tree: r.tree, members: r.members, closure_fingerprint: r.closure_fingerprint };
    });
  },
  workspace_identity(c) {
    const id = "hoskinson/agentic_identity@0.1.0", line = '  "' + id + '",\n', member = '  "../identity",\n';
    const o = oracle(c.repo, "mars");
    need(o.members.includes("libs/identity") && o.modules.includes(id), "libs/identity is not in the MARS closure");
    need(c.accept(c.repo, "mars").members.includes("libs/identity"), "verifier omits libs/identity");
    c.change([["libs/mars/moon.work", swap(member, "")]], "commit", () => c.refuse("mars", MISSING, "missing=" + id));
    c.change([["libs/mars/moon.mod", swap(line, "")]], "commit", () => c.refuse("mars", MISMATCH, "unexpected_unreferenced_members=" + id));
    c.change([["libs/identity/moon.mod", swap("hoskinson/agentic_identity", "hoskinson/other_identity")]], "commit", () => c.refuse("mars", MISMATCH, "expected=" + id));
    return c.accept(c.fx, "mars").members;
  },
  no_fixed_member_lists(c) {
    need(!/MARS_SOURCE_PATHS|TOOLCHAIN_SOURCE_PATHS|workspaceMembers/.test(fs.readFileSync(c.verifier, "utf8")), "verifier keeps a fixed member list");
  },
  untracked_toolchain(c) {
    c.change([[TOOLCHAIN]], "untracked", () => { for (const t of ["warden", "mars"]) c.refuse(t, MISSING, "missing=hoskinson/agentic_toolchain@0.1.0", TOOLCHAIN); });
    c.accept(c.fx, "warden");
  },
  untracked_vendor(c) {
    const ids = oracle(c.repo, "toolchain").modules.filter((id) => id.startsWith("moonbitlang/x@"));
    need(ids.length === 1, "expected one vendored moonbitlang/x in the toolchain closure");
    c.change([[VENDOR]], "untracked", () => { for (const t of TOOLS) c.refuse(t, MISSING, "missing=" + ids[0], VENDOR); });
    c.accept(c.fx, "toolchain");
  },
  staged_only_index(c) {
    c.change([[TOOLCHAIN]], "untracked", () => {
      git(c.fx, ["update-index", "--add", "--", TOOLCHAIN]);
      need(git(c.fx, ["ls-files", "--", TOOLCHAIN]) === TOOLCHAIN, "manifest is not staged");
      for (const t of ["warden", "mars"]) c.refuse(t, MISSING, "missing=hoskinson/agentic_toolchain@0.1.0", TOOLCHAIN);
    });
    c.accept(c.fx, "mars");
  },
  checkout_absence(c) {
    const probe = path.join(c.work, "probe.mjs"), driver = path.join(c.work, "driver.mjs");
    fs.writeFileSync(probe, fs.readFileSync(c.verifier, "utf8") + "\nexport { createSharedToolCache, getOrBuildMars1, getOrBuildWarden };\n");
    fs.writeFileSync(driver, 'const [p,r,t]=process.argv.slice(2);const m=await import("file://"+p);const c=m.createSharedToolCache();\ntry{(t==="warden"?m.getOrBuildWarden:m.getOrBuildMars1)(r,c);console.log("BUILT")}catch(e){console.error(e.message);process.exitCode=1}finally{c.cleanup()}\n');
    const drive = (tool) => {
      const from = fs.existsSync(c.marker) ? fs.readFileSync(c.marker, "utf8").length : 0;
      const r = spawnSync(process.execPath, [driver, probe, c.fx, tool], { cwd: c.fx, env: c.env, encoding: "utf8", timeout: 20000 });
      return { rc: r.status, text: r.stderr.trim(), moon: fs.existsSync(c.marker) && fs.readFileSync(c.marker, "utf8").length > from };
    };
    const head = git(c.fx, ["rev-parse", "HEAD"]), aside = path.join(c.work, "aside"), out = [];
    for (const [tool, by] of [["warden", "hoskinson/selune_coordinator@0.1.0 (libs/coordinator/moon.mod)"], ["mars", "hoskinson/agentic_mars@1.1.0 (libs/mars/moon.mod)"]]) {
      // Shows that the stand-in sees a build when the checkout is intact.
      const intact = drive(tool);
      need(intact.moon && intact.rc === 1, tool + " stand-in moon was not reached on an intact checkout: " + intact.text.slice(0, 300));
      for (const [rel, kind] of [["libs/toolchain", "directory"], [TOOLCHAIN, "manifest"]]) {
        fs.renameSync(path.join(c.fx, rel), aside);
        let r;
        try { r = drive(tool); } finally { fs.renameSync(aside, path.join(c.fx, rel)); }
        c.moonOnAbsence ||= r.moon;
        need(!r.moon, tool + " called moon with " + rel + " absent");
        same(r.text, MISSING + ": requiring=" + by + " missing=hoskinson/agentic_toolchain@0.1.0 missing_path=" + rel + " commit=" + head + " (materialized member " + kind + " absent from checkout)", tool + " absence diagnostic");
        out.push(tool + ":" + kind);
      }
    }
    c.clean();
    return out;
  },
  module_mismatch(c) {
    c.change([[TOOLCHAIN, swap("hoskinson/agentic_toolchain", "hoskinson/other_toolchain")]], "commit", () => { for (const t of ["warden", "mars"]) c.refuse(t, MISMATCH, "expected=hoskinson/agentic_toolchain@0.1.0", "observed=hoskinson/other_toolchain@0.1.0"); });
    c.accept(c.fx, "warden");
  },
  version_mismatch(c) {
    c.change([[TOOLCHAIN, swap('version = "0.1.0"', 'version = "9.9.9"')]], "commit", () => { for (const t of ["warden", "mars"]) c.refuse(t, VERSION, "expected=hoskinson/agentic_toolchain@0.1.0", "observed=hoskinson/agentic_toolchain@9.9.9"); });
    c.accept(c.fx, "mars");
  },
  checkout_identity_drift(c) {
    const drift = "(checkout module identity differs from HEAD)";
    c.change([[TOOLCHAIN, swap('version = "0.1.0"', 'version = "9.9.9"')]], "worktree", () => { for (const t of TOOLS) c.refuse(t, MISMATCH, drift); });
    // An uncommitted import, the state of the v3 patch while it was only staged.
    c.change([["libs/mars/moon.mod", swap("import {\n", 'import {\n  "test/uncommitted@1.0.0",\n')]], "worktree", () => { c.refuse("mars", MISMATCH, drift); c.accept(c.fx, "warden"); });
    // Formatting alone does not change module identity.
    c.change([[TOOLCHAIN, (s) => s + "\n"]], "worktree", () => c.accept(c.fx, "toolchain"));
  },
  fingerprint_tracks_members(c) {
    const first = Object.fromEntries(TOOLS.map((t) => [t, c.accept(c.fx, t)]));
    const dirs = [...new Set(TOOLS.flatMap((t) => first[t].members))].sort(cmp);
    for (const dir of [...dirs, null]) {
      if (dir) c.change([[dir + "/moon.mod", (s) => s + "\n"]], "commit", () => compare(dir));
      else {
        const blob = git(c.fx, ["hash-object", "-w", "--stdin"], "outside\n");
        git(c.fx, ["update-index", "--add", "--cacheinfo", "100644," + blob + ",outside.txt"]);
        const base = git(c.fx, ["rev-parse", "HEAD"]);
        c.commit("outside");
        try { compare(null); } finally { git(c.fx, ["update-ref", "--no-deref", "HEAD", base]); git(c.fx, ["read-tree", base]); git(c.fx, ["update-index", "-q", "--refresh"]); c.clean(); }
      }
    }
    function compare(dir) {
      for (const t of TOOLS) {
        const now = c.accept(c.fx, t);
        need(now.head !== first[t].head, "fixture commit did not change");
        same(now.moon_work_sha256, first[t].moon_work_sha256, t + " moon.work");
        same(now.closure_fingerprint !== first[t].closure_fingerprint, first[t].members.includes(dir), t + " fingerprint change for " + (dir || "a file outside the closure"));
      }
    }
    for (const t of TOOLS) same(c.accept(c.fx, t), first[t], t + " after restore");
    return dirs;
  },
  stale_record_refused(c) {
    let refused = 0;
    for (const t of TOOLS) {
      const good = c.accept(c.fx, t);
      same(recordDefects(c.fx, t, good), [], t + " fresh record");
      const edits = { tool: "other", head: "1".repeat(40), tree: "2".repeat(40), members: good.members.slice(1), modules: good.modules.slice(1), closure_fingerprint: "3".repeat(64), moon_work_raw: good.moon_work_raw + "\n", moon_work_sha256: "4".repeat(64) };
      for (const [k, v] of Object.entries(edits)) {
        same(recordDefects(c.fx, t, { ...good, [k]: v }), [k], t + " altered " + k);
        const { [k]: _, ...rest } = good;
        same(recordDefects(c.fx, t, rest), [k], t + " omitted " + k);
        refused += 2;
      }
      c.change([[good.members[0] + "/moon.mod", (s) => s + "\n"]], "commit", () => same(recordDefects(c.fx, t, good), ["head", "tree", "closure_fingerprint"], t + " record after a source change"));
      refused++;
    }
    return { refused };
  },
};

function selfControls(work) {
  const self = fileURLToPath(import.meta.url), rows = [];
  const bad = spawnSync(process.execPath, [self, "--mode", "invalid"], { encoding: "utf8" });
  rows.push({ name: CASES["self-controls"][0], ok: bad.status === 98 && bad.stdout === "" && bad.stderr.includes("UNKNOWN_MODE") });
  const good = CASES.prebuild.map((name) => ({ name, ok: true }));
  rows.push({ name: CASES["self-controls"][1], ok: validate("prebuild", good) && ![[], null, good.slice(1), [...good, good[0]], [...good].reverse(), good.with(0, { ...good[0], ok: 1 })].some((r) => validate("prebuild", r)) });
  const dir = newDir(path.join(work, "existing"));
  fs.writeFileSync(path.join(dir, "keep"), "keep");
  let refused = false;
  try { newDir(dir); } catch (e) { refused = e instanceof Setup && e.message.startsWith("PREEXISTING_DIR"); }
  rows.push({ name: CASES["self-controls"][2], ok: refused && fs.readFileSync(path.join(dir, "keep"), "utf8") === "keep" });
  return rows;
}

function main(argv) {
  const opts = { repo: path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../../.."), mode: "all", json: false };
  for (let i = 0; i < argv.length; i++) {
    const key = { "--repo": "repo", "--mode": "mode", "--verifier": "verifier", "--scratch": "scratch", "--record": "record", "--tool": "tool" }[argv[i]];
    if (argv[i] === "--json") opts.json = true;
    else if (!key) throw new Setup("UNKNOWN_ARG: " + argv[i]);
    else if (argv[i + 1] === undefined) throw new Setup("BAD_ARG: " + argv[i]);
    else opts[key] = argv[++i];
  }
  if (opts.mode === "record") {
    if (!opts.record || !TOOLS.includes(opts.tool)) throw new Setup("BAD_ARG: record mode needs --record FILE and --tool NAME");
    const defects = recordDefects(fs.realpathSync(opts.repo), opts.tool, JSON.parse(fs.readFileSync(opts.record, "utf8")));
    console.log(JSON.stringify({ ok: defects.length === 0, mode: "record", tool: opts.tool, stale_fields: defects }));
    return defects.length ? 1 : 0;
  }
  if (!Object.hasOwn(CASES, opts.mode)) throw new Setup("UNKNOWN_MODE: " + opts.mode);
  // A caller-named scratch directory must be new and is kept. The default one is private and removed.
  const work = opts.scratch ? newDir(path.resolve(opts.scratch)) : fs.mkdtempSync(path.join(os.tmpdir(), "sf11-reg-"));
  try {
    const selfRows = opts.mode === "self-controls" || opts.mode === "all" ? selfControls(work) : [];
    const names = CASES[opts.mode].filter((n) => RUN[n]);
    const ctx = names.length ? makeContext(opts, work) : null;
    const results = [...selfRows];
    for (const name of names) {
      const seen = fs.existsSync(ctx.marker) ? fs.readFileSync(ctx.marker, "utf8").length : 0;
      const row = { name, ok: true };
      try { const detail = RUN[name](ctx); if (detail) row.detail = detail; }
      catch (e) { if (!(e instanceof Defect)) throw e; row.ok = false; row.error = e.message; }
      // checkout_absence reaches the stand-in on purpose for its intact control, so it reports only calls made
      // while a member was absent.
      row.moon_called = name === "checkout_absence" ? Boolean(ctx.moonOnAbsence) : fs.existsSync(ctx.marker) && fs.readFileSync(ctx.marker, "utf8").length > seen;
      if (row.moon_called) row.ok = false;
      results.push(row);
    }
    const ok = validate(opts.mode, results);
    const report = { ok, mode: opts.mode, repo: opts.repo, verifier_sha256: ctx ? sha(fs.readFileSync(ctx.verifier)) : null, results, release_credit: false };
    if (opts.json) console.log(JSON.stringify(report));
    else for (const r of results) console.log((r.ok ? "ok   " : "FAIL ") + r.name + (r.error ? "  " + r.error : ""));
    return ok ? 0 : 1;
  } finally {
    if (!opts.scratch) fs.rmSync(work, { recursive: true, force: true });
  }
}

try { process.exitCode = main(process.argv.slice(2)); }
catch (e) { console.error("[REG-SETUP-ERROR] " + (e instanceof Error ? e.message : String(e))); process.exitCode = 98; }
