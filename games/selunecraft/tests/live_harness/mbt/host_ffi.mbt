///|
/// Node built-in FFI helpers for SelûneCraft Tier 3 Live Harness CLI (Zero Python).
/// Uses only Node.js built-in modules (`node:fs`, `node:path`, `node:os`,
/// `node:crypto`, `node:child_process`) — zero third-party packages and zero Python.

///|
extern "js" fn js_argv_json() -> String =
  #| () => JSON.stringify(process.argv.slice(2))

///|
extern "js" fn js_exit(code : Int) -> Unit =
  #| (code) => { process.exit(code | 0); }

///|
extern "js" fn js_utc_iso() -> String =
  #| () => new Date().toISOString().replace(/\.\d{3}Z$/, "Z")

///|
extern "js" fn js_read_text_opt(file_path : String) -> String =
  #| (p) => {
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   try { return p && fs.existsSync(p) ? fs.readFileSync(p, "utf8") : ""; }
  #|   catch { return ""; }
  #| }

///|
extern "js" fn js_write_text(file_path : String, content : String) -> Bool =
  #| (p, content) => {
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   const path = process.getBuiltinModule("node:path");
  #|   try {
  #|     fs.mkdirSync(path.dirname(path.resolve(p)), { recursive: true });
  #|     fs.writeFileSync(p, content, "utf8");
  #|     return true;
  #|   } catch { return false; }
  #| }

///|
extern "js" fn js_read_file_bytes(file_path : String) -> Bytes =
  #| (p) => {
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   try {
  #|     if (!p || !fs.existsSync(p)) return new Uint8Array(0);
  #|     const buf = fs.readFileSync(p);
  #|     return new Uint8Array(buf.buffer, buf.byteOffset, buf.byteLength);
  #|   } catch { return new Uint8Array(0); }
  #| }

///|
extern "js" fn js_raw_pcm_to_wav(
  raw_path : String,
  wav_path : String,
  rate : Int,
) -> Bool =
  #| (rawPath, wavPath, rate) => {
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   const path = process.getBuiltinModule("node:path");
  #|   try {
  #|     const raw = fs.existsSync(rawPath) ? fs.readFileSync(rawPath) : Buffer.alloc(0);
  #|     const usable = Math.floor(raw.length / 4) * 4;
  #|     const hdr = Buffer.alloc(44);
  #|     hdr.write("RIFF", 0, "ascii");
  #|     hdr.writeUInt32LE(36 + usable, 4);
  #|     hdr.write("WAVE", 8, "ascii");
  #|     hdr.write("fmt ", 12, "ascii");
  #|     hdr.writeUInt32LE(16, 16);
  #|     hdr.writeUInt16LE(1, 20);
  #|     hdr.writeUInt16LE(2, 22);
  #|     hdr.writeUInt32LE(rate | 0, 24);
  #|     hdr.writeUInt32LE((rate | 0) * 4, 28);
  #|     hdr.writeUInt16LE(4, 32);
  #|     hdr.writeUInt16LE(16, 34);
  #|     hdr.write("data", 36, "ascii");
  #|     hdr.writeUInt32LE(usable, 40);
  #|     fs.mkdirSync(path.dirname(path.resolve(wavPath)), { recursive: true });
  #|     fs.writeFileSync(wavPath, Buffer.concat([hdr, raw.subarray(0, usable)]));
  #|     return true;
  #|   } catch { return false; }
  #| }

///|
extern "js" fn js_collect_preflight(site_root : String) -> String =
  #| (siteRoot) => {
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   const path = process.getBuiltinModule("node:path");
  #|   const os = process.getBuiltinModule("node:os");
  #|   const crypto = process.getBuiltinModule("node:crypto");
  #|   const cp = process.getBuiltinModule("node:child_process");
  #|   const run = (cmd, args) => {
  #|     try {
  #|       const r = cp.spawnSync(cmd, args, { encoding: "utf8", timeout: 4000 });
  #|       return { ok: r.status === 0, out: (r.stdout || "").trim() };
  #|     } catch { return { ok: false, out: "" }; }
  #|   };
  #|   const shaFile = (p) => {
  #|     try {
  #|       if (!fs.existsSync(p)) return null;
  #|       return crypto.createHash("sha256").update(fs.readFileSync(p)).digest("hex");
  #|     } catch { return null; }
  #|   };
  #|   const warnings = [];
  #|   const sessionType = process.env.XDG_SESSION_TYPE || "unknown";
  #|   const desktop = process.env.XDG_CURRENT_DESKTOP || "";
  #|   const compositor = process.env.HYPRLAND_INSTANCE_SIGNATURE ? "hyprland" : (desktop || "headless");
  #|   const bundleDigests = {};
  #|   const cspChecks = {};
  #|   let cspOk = true;
  #|   if (siteRoot && fs.existsSync(siteRoot)) {
  #|     const candidates = [
  #|       "play/main.js", "play/audio.js", "play/webgl.js", "play/ui.js",
  #|       "play/selunecraft_mbt.mjs", "play/selunecraft_wasm_gc.wasm",
  #|       "play/index.html", "selunecraft-launcher.html",
  #|       "main.js", "audio.js", "index.html",
  #|     ];
  #|     for (const rel of candidates) {
  #|       const full = path.join(siteRoot, rel);
  #|       if (fs.existsSync(full)) bundleDigests[rel] = shaFile(full);
  #|     }
  #|     for (const htmlRel of ["play/index.html", "selunecraft-launcher.html", "index.html"]) {
  #|       const full = path.join(siteRoot, htmlRel);
  #|       if (!fs.existsSync(full)) continue;
  #|       const txt = fs.readFileSync(full, "utf8");
  #|       const m = txt.match(/<meta[^>]+http-equiv=["']Content-Security-Policy["'][^>]+content=["']([^"']+)["']/i);
  #|       const policy = m ? m[1] : null;
  #|       const hasUnsafe = policy ? /unsafe-eval/i.test(policy) : false;
  #|       cspChecks[htmlRel] = { present: Boolean(policy), strict_no_unsafe_eval: Boolean(policy) && !hasUnsafe };
  #|       if (policy && hasUnsafe) {
  #|         cspOk = false;
  #|         warnings.push(`CSP unsafe-eval found in ${htmlRel}`);
  #|       }
  #|     }
  #|   } else {
  #|     warnings.push(`site_root missing: ${siteRoot}`);
  #|   }
  #|   const gitHead = run("git", ["rev-parse", "--short", "HEAD"]);
  #|   const gitDirty = run("git", ["status", "--porcelain"]);
  #|   const toolVersions = {
  #|     node: run("node", ["--version"]).out || null,
  #|     bash: (run("bash", ["--version"]).out.split("\n")[0]) || null,
  #|     pactl: (run("pactl", ["--version"]).out.split("\n")[0]) || null,
  #|     pw_top: (run("pw-top", ["--version"]).out.split("\n")[0]) || null,
  #|     chromium: (run("chromium", ["--version"]).out.split("\n")[0]) || null,
  #|   };
  #|   const stopFlag = fs.existsSync("/run/user/1000/disk-governor/STOP");
  #|   if (stopFlag) warnings.push("disk-governor STOP flag present");
  #|   return JSON.stringify({
  #|     schema: "selunecraft.live_harness.preflight.v1",
  #|     timestamp_utc: new Date().toISOString().replace(/\.\d{3}Z$/, "Z"),
  #|     read_only: true,
  #|     preflight_ok: (!stopFlag) && cspOk && Boolean(siteRoot && fs.existsSync(siteRoot)),
  #|     host: {
  #|       hostname: os.hostname(),
  #|       kernel: os.release(),
  #|       arch: os.arch(),
  #|       xdg_session_type: sessionType,
  #|       wayland_display: process.env.WAYLAND_DISPLAY || null,
  #|       display: process.env.DISPLAY || null,
  #|       xdg_current_desktop: desktop || null,
  #|       hyprland_instance_signature_present: Boolean(process.env.HYPRLAND_INSTANCE_SIGNATURE),
  #|       compositor,
  #|     },
  #|     disk_safety: { stop_flag_present: stopFlag },
  #|     artifacts: {
  #|       site_root: siteRoot,
  #|       exists: Boolean(siteRoot && fs.existsSync(siteRoot)),
  #|       bundle_digests: bundleDigests,
  #|       static_meta_csp: cspChecks,
  #|       asset_digests: {},
  #|     },
  #|     git_head: gitHead.ok ? gitHead.out : null,
  #|     git_dirty: gitDirty.ok ? gitDirty.out.length > 0 : null,
  #|     tool_versions: toolVersions,
  #|     warnings,
  #|   }, null, 2) + "\n";
  #| }

///|
extern "js" fn js_write_capture_meta(args_json : String) -> Bool =
  #| (argsJson) => {
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   const path = process.getBuiltinModule("node:path");
  #|   try {
  #|     const a = JSON.parse(argsJson);
  #|     const [
  #|       metaOut, mode, sinkName, monitorSource, modId,
  #|       quantum, rate, recorder, startMs, endMs, cmdExit,
  #|       outWav, pwTopLog, capturedSinkId, linkLog, rootCmdPidStr,
  #|       capturedSinkPwIdStr
  #|     ] = a;
  #|     const toIntOrNull = (s) => (/^\d+$/.test(String(s || "")) ? parseInt(s, 10) : null);
  #|     const rootCmdPid = toIntOrNull(rootCmdPidStr) || 0;
  #|     const sinkPwNodeId = toIntOrNull(capturedSinkPwIdStr);
  #|     const launchedTree = new Set();
  #|     if (rootCmdPid > 0) launchedTree.add(rootCmdPid);
  #|     const rawText = (linkLog && fs.existsSync(linkLog)) ? fs.readFileSync(linkLog, "utf8") : "";
  #|     if (rawText) {
  #|       let inTree = false;
  #|       let edges = [];
  #|       const flushTree = () => {
  #|         if (!edges.length || rootCmdPid <= 0) return;
  #|         const children = new Map();
  #|         for (const [pid, ppid] of edges) {
  #|           if (!children.has(ppid)) children.set(ppid, []);
  #|           children.get(ppid).push(pid);
  #|         }
  #|         const stack = [rootCmdPid];
  #|         const seen = new Set([rootCmdPid]);
  #|         while (stack.length) {
  #|           const p = stack.pop();
  #|           for (const ch of (children.get(p) || [])) {
  #|             if (!seen.has(ch)) { seen.add(ch); stack.push(ch); }
  #|           }
  #|         }
  #|         for (const p of seen) launchedTree.add(p);
  #|       };
  #|       for (const rawLine of rawText.split(/\r?\n/)) {
  #|         const line = rawLine.trim();
  #|         if (line.startsWith("--- TREE_PIDS ---")) { flushTree(); edges = []; inTree = true; continue; }
  #|         if (line.startsWith("---") || line.startsWith("===")) { flushTree(); edges = []; inTree = false; continue; }
  #|         if (inTree && line) {
  #|           const parts = line.split(/\s+/);
  #|           if (parts.length >= 2 && /^\d+$/.test(parts[0]) && /^\d+$/.test(parts[1])) {
  #|             edges.push([parseInt(parts[0], 10), parseInt(parts[1], 10)]);
  #|           }
  #|         }
  #|       }
  #|       flushTree();
  #|     }
  #|     const matchedInputs = new Map();
  #|     const matchedLinks = [];
  #|     const chromPids = new Set();
  #|     const chromPidsInTree = new Set();
  #|     const chromPwNodesInTree = new Set();
  #|     let chromLinked = false;
  #|     let pidInTree = false;
  #|     if (rawText) {
  #|       let curId = null, curSink = null, curPid = null, curPwId = null, curApp = "", curNode = "";
  #|       let section = "none", curLinkSrc = "";
  #|       const flushInput = () => {
  #|         if (curId === null) return;
  #|         const isChrom = curApp.toLowerCase().includes("chrom") || curNode.toLowerCase().includes("chrom");
  #|         const sameSink = Boolean(capturedSinkId) && String(curSink) === String(capturedSinkId);
  #|         const inTree = curPid !== null && launchedTree.has(curPid);
  #|         if (sameSink || isChrom) {
  #|           const key = `${curId}:${curSink}:${curPid}:${curPwId}:${curNode}`;
  #|           matchedInputs.set(key, {
  #|             sink_input_id: curId, pw_node_id: curPwId, sink_id: curSink,
  #|             matches_captured_sink: sameSink, app_pid: curPid,
  #|             pid_in_launched_tree: inTree, app_name: curApp, node_name: curNode,
  #|           });
  #|           if (isChrom && curPid !== null) {
  #|             chromPids.add(curPid);
  #|             if (inTree) chromPidsInTree.add(curPid);
  #|           }
  #|           if (isChrom && sameSink && inTree) {
  #|             chromLinked = true; pidInTree = true;
  #|             if (curPwId !== null) chromPwNodesInTree.add(curPwId);
  #|           }
  #|         }
  #|       };
  #|       for (const line of rawText.split(/\r?\n/)) {
  #|         if (line.startsWith("--- SINK_INPUTS ---")) { flushInput(); curId = curSink = curPid = curPwId = null; curApp = curNode = ""; section = "sink_inputs"; continue; }
  #|         if (line.startsWith("--- PW_LINKS ---")) { flushInput(); curId = curSink = curPid = curPwId = null; curApp = curNode = ""; section = "pw_links"; curLinkSrc = ""; continue; }
  #|         if (line.startsWith("--- TREE_PIDS ---") || line.startsWith("=== SAMPLE ")) { flushInput(); curId = curSink = curPid = curPwId = null; curApp = curNode = ""; section = "other"; continue; }
  #|         if (section === "sink_inputs") {
  #|           let m;
  #|           if ((m = line.match(/^Sink Input #(\d+)/))) { flushInput(); curId = parseInt(m[1], 10); curSink = curPid = curPwId = null; curApp = curNode = ""; }
  #|           else if ((m = line.match(/^\s*Sink:\s*(\d+)/))) curSink = parseInt(m[1], 10);
  #|           else if ((m = line.match(/application\.process\.id\s*=\s*"(\d+)"/))) curPid = parseInt(m[1], 10);
  #|           else if ((m = line.match(/^\s*object\.id\s*=\s*"(\d+)"/))) curPwId = parseInt(m[1], 10);
  #|           else if ((m = line.match(/application\.name\s*=\s*"([^"]*)"/))) curApp = m[1];
  #|           else if ((m = line.match(/node\.name\s*=\s*"([^"]*)"/))) curNode = m[1];
  #|         } else if (section === "pw_links") {
  #|           if (!line.startsWith(" ") && line.trim()) curLinkSrc = line.trim();
  #|           else if (line.includes("|->") && curLinkSrc) {
  #|             const dst = line.split("|->", 2)[1].trim();
  #|             if ((curLinkSrc.includes(sinkName) || dst.includes(sinkName)) && (curLinkSrc.toLowerCase().includes("chrom") || dst.toLowerCase().includes("chrom"))) {
  #|               const edge = `${curLinkSrc} -> ${dst}`;
  #|               if (!matchedLinks.includes(edge)) matchedLinks.push(edge);
  #|             }
  #|           }
  #|         }
  #|       }
  #|       flushInput();
  #|     }
  #|     const wavBytes = (outWav && fs.existsSync(outWav)) ? fs.statSync(outWav).size : 0;
  #|     const data = {
  #|       schema: "selunecraft.live_harness.capture_meta.v1",
  #|       mode, sink_name: sinkName, sink_id: toIntOrNull(capturedSinkId),
  #|       monitor_source: monitorSource, module_id: toIntOrNull(modId),
  #|       requested_quantum: parseInt(quantum, 10) || 0,
  #|       requested_rate_hz: parseInt(rate, 10) || 48000,
  #|       pipewire_latency_env: `${quantum}/${rate}`,
  #|       recorder,
  #|       start_epoch_ms: parseInt(startMs, 10) || 0,
  #|       end_epoch_ms: parseInt(endMs, 10) || 0,
  #|       duration_ms: (parseInt(endMs, 10) || 0) - (parseInt(startMs, 10) || 0),
  #|       cmd_exit_code: parseInt(cmdExit, 10) || 0,
  #|       root_cmd_pid: rootCmdPid,
  #|       launched_tree_pids_count: launchedTree.size,
  #|       wav_path: outWav, wav_bytes: wavBytes, pw_top_log_path: pwTopLog,
  #|       stream_bindings: {
  #|         sink_name: sinkName, sink_id: toIntOrNull(capturedSinkId), sink_pw_node_id: sinkPwNodeId,
  #|         root_cmd_pid: rootCmdPid, pid_in_launched_tree: pidInTree,
  #|         chromium_linked_to_sink: chromLinked && pidInTree,
  #|         chromium_pids_observed: Array.from(chromPids).sort((x, y) => x - y),
  #|         chromium_pids_in_launched_tree: Array.from(chromPidsInTree).sort((x, y) => x - y),
  #|         chromium_pw_node_ids_in_launched_tree: Array.from(chromPwNodesInTree).sort((x, y) => x - y),
  #|         matched_sink_inputs: Array.from(matchedInputs.values()).slice(0, 24),
  #|         matched_pw_links: matchedLinks.slice(0, 24),
  #|       },
  #|     };
  #|     fs.mkdirSync(path.dirname(path.resolve(metaOut)), { recursive: true });
  #|     fs.writeFileSync(metaOut, JSON.stringify(data, null, 2) + "\n", "utf8");
  #|     return true;
  #|   } catch { return false; }
  #| }
