///|
/// Deterministic pure-MoonBit code generator emitting target-split `web_api_js.mbt`
/// and `web_api_other.mbt` bindings from a curated `IdlManifest` (`SWB-001`, `SWB-002`, `SWB-022`).
/// Guarantees identical per-target `.mbti` (opaque `pub struct DomEl`, nullable `DomEl?`,
/// callback + `AbortHandle` async convention) and atomic output writes (zero partial files on error).

///|
#derive(Eq, Debug)
pub(all) struct GeneratedTargets {
  js_source : String
  other_source : String
}

///|
/// Output sink abstraction for atomic emission and cross-target testing (`SWB-022`).
pub(open) trait OutputSink {
  write_file(Self, path : String, content : String) -> Result[Unit, IoError]
  read_file(Self, path : String) -> Result[String?, IoError]
  remove_file(Self, path : String) -> Result[Unit, IoError]
  rename_file(Self, from : String, to : String) -> Result[Unit, IoError]
  acquire_publish_lock(Self, path : String) -> Result[String, IoError]
  release_publish_lock(Self, path : String, token : String) -> Result[Unit, IoError]
}

///|
/// In-memory `OutputSink` for deterministic cross-target verification of atomic writes,
/// concurrent-writer lock serialization, and injected read/write/rename failures.
pub struct MockOutputSink {
  files : Map[String, String]
  locks : Map[String, String]
  mut lock_seq : Int
  mut lock_acquire_count : Int
  mut lock_release_count : Int
  mut write_count : Int
  mut rename_count : Int
  mut fail_write_at : Int
  mut fail_rename_at : Int
  mut fail_rename_from : Int
  mut fail_read_path : String?
  mut on_after_rename : ((Int, String, String) -> Unit)?
  written_paths : Array[String]
}

///|
pub fn MockOutputSink::new() -> MockOutputSink {
  {
    files: Map([]),
    locks: Map([]),
    lock_seq: 0,
    lock_acquire_count: 0,
    lock_release_count: 0,
    write_count: 0,
    rename_count: 0,
    fail_write_at: 0,
    fail_rename_at: 0,
    fail_rename_from: 0,
    fail_read_path: None,
    on_after_rename: None,
    written_paths: [],
  }
}

///|
pub fn MockOutputSink::seed(
  self : MockOutputSink,
  path : String,
  content : String,
) -> Unit {
  self.files[path] = content
}

///|
pub fn MockOutputSink::set_fail_write_at(
  self : MockOutputSink,
  call_num : Int,
) -> Unit {
  self.fail_write_at = call_num
}

///|
pub fn MockOutputSink::set_fail_rename_at(
  self : MockOutputSink,
  call_num : Int,
) -> Unit {
  self.fail_rename_at = call_num
}

///|
pub fn MockOutputSink::set_fail_rename_from(
  self : MockOutputSink,
  call_num : Int,
) -> Unit {
  self.fail_rename_from = call_num
}

///|
pub fn MockOutputSink::set_fail_read_path(
  self : MockOutputSink,
  path : String?,
) -> Unit {
  self.fail_read_path = path
}

///|
pub fn MockOutputSink::set_on_after_rename(
  self : MockOutputSink,
  hook : ((Int, String, String) -> Unit)?,
) -> Unit {
  self.on_after_rename = hook
}

///|
pub fn MockOutputSink::written_paths(self : MockOutputSink) -> Array[String] {
  self.written_paths
}

///|
pub fn MockOutputSink::get(self : MockOutputSink, path : String) -> String? {
  self.files.get(path)
}

///|
pub fn MockOutputSink::write_count(self : MockOutputSink) -> Int {
  self.write_count
}

///|
pub fn MockOutputSink::rename_count(self : MockOutputSink) -> Int {
  self.rename_count
}

///|
pub fn MockOutputSink::file_count(self : MockOutputSink) -> Int {
  self.files.length()
}

///|
pub fn MockOutputSink::active_lock_count(self : MockOutputSink) -> Int {
  self.locks.length()
}

///|
pub fn MockOutputSink::lock_acquire_count(self : MockOutputSink) -> Int {
  self.lock_acquire_count
}

///|
pub fn MockOutputSink::lock_release_count(self : MockOutputSink) -> Int {
  self.lock_release_count
}

///|
pub impl OutputSink for MockOutputSink with write_file(self, path, content) {
  self.write_count += 1
  self.written_paths.push(path)
  if self.fail_write_at > 0 && self.write_count == self.fail_write_at {
    return Err({ path, message: "injected write failure" })
  }
  self.files[path] = content
  Ok(())
}

///|
pub impl OutputSink for MockOutputSink with read_file(self, path) {
  match self.fail_read_path {
    Some(fp) =>
      if fp == path {
        return Err({ path, message: "injected read failure" })
      }
    None => ()
  }
  Ok(self.files.get(path))
}

///|
pub impl OutputSink for MockOutputSink with remove_file(self, path) {
  self.files.remove(path)
  Ok(())
}

///|
pub impl OutputSink for MockOutputSink with rename_file(self, from, to) {
  self.rename_count += 1
  let call_idx = self.rename_count
  if (self.fail_rename_at > 0 && call_idx == self.fail_rename_at) ||
    (self.fail_rename_from > 0 && call_idx >= self.fail_rename_from) {
    return Err({ path: to, message: "injected rename failure" })
  }
  match self.files.get(from) {
    Some(content) => {
      self.files[to] = content
      self.files.remove(from)
      match self.on_after_rename {
        Some(cb) => cb(call_idx, from, to)
        None => ()
      }
      Ok(())
    }
    None => Err({ path: from, message: "rename source not found" })
  }
}

///|
pub impl OutputSink for MockOutputSink with acquire_publish_lock(self, path) {
  if self.locks.contains(path) {
    return Err({ path, message: "publish lock contended: " + path })
  }
  self.lock_seq += 1
  let token = "mock-lock-" + self.lock_seq.to_string()
  self.locks[path] = token
  self.lock_acquire_count += 1
  Ok(token)
}

///|
pub impl OutputSink for MockOutputSink with release_publish_lock(
  self,
  path,
  token,
) {
  match self.locks.get(path) {
    Some(cur) =>
      if cur == token {
        self.locks.remove(path)
        self.lock_release_count += 1
        Ok(())
      } else {
        Err({ path, message: "publish lock ownership mismatch" })
      }
    None => Ok(())
  }
}

///|
/// Filesystem-backed `OutputSink` (active on `js` under Node.js; typed `IoError` on non-JS).
pub struct DiskOutputSink {
  priv enabled : Bool
}

///|
pub fn DiskOutputSink::new() -> DiskOutputSink {
  { enabled: true }
}

///|
pub impl OutputSink for DiskOutputSink with write_file(self, path, content) {
  if !self.enabled {
    return Err({ path, message: "disk sink disabled" })
  }
  write_text_file(path, content)
}

///|
pub impl OutputSink for DiskOutputSink with read_file(self, path) {
  if !self.enabled {
    return Err({ path, message: "disk sink disabled" })
  }
  read_text_file(path)
}

///|
pub impl OutputSink for DiskOutputSink with remove_file(self, path) {
  if !self.enabled {
    return Err({ path, message: "disk sink disabled" })
  }
  remove_text_file(path)
}

///|
pub impl OutputSink for DiskOutputSink with rename_file(self, from, to) {
  if !self.enabled {
    return Err({ path: to, message: "disk sink disabled" })
  }
  rename_text_file(from, to)
}

///|
pub impl OutputSink for DiskOutputSink with acquire_publish_lock(self, path) {
  if !self.enabled {
    return Err({ path, message: "disk sink disabled" })
  }
  acquire_publish_lock(path)
}

///|
pub impl OutputSink for DiskOutputSink with release_publish_lock(
  self,
  path,
  token,
) {
  if !self.enabled {
    return Err({ path, message: "disk sink disabled" })
  }
  release_publish_lock(path, token)
}

///|
fn pub_type_str(ty : IdlType) -> String {
  match ty {
    TBool => "Bool"
    TInt => "Int"
    TDouble => "Double"
    TString => "String"
    TStringOpt => "String?"
    TDomEl => "DomEl"
    TDomElOpt => "DomEl?"
    TAudioContext => "AudioContext"
    TAudioContextOpt => "AudioContext?"
    TOscillatorNode => "OscillatorNode"
    TOscillatorNodeOpt => "OscillatorNode?"
    TGainNode => "GainNode"
    TGainNodeOpt => "GainNode?"
    TStereoPannerNode => "StereoPannerNode"
    TStereoPannerNodeOpt => "StereoPannerNode?"
    TAudioDestinationNode => "AudioDestinationNode"
    TAudioDestinationNodeOpt => "AudioDestinationNode?"
    TUnit => "Unit"
    TAbortHandle => "AbortHandle"
    TVoidCallback => "() -> Unit"
    TFrameCallback => "(Double) -> Unit"
    TEventCallback => "(String) -> Bool"
    TTargetEventCallback => "(DomEl?, String) -> Bool"
    TStringCallback => "(String) -> Unit"
    TBoolCallback => "(Bool) -> Unit"
    TStorageEventCallback => "(String, String) -> Unit"
    TAsyncUnitCallback => "(Result[Unit, TargetError]) -> Unit"
    TAsyncStringCallback => "(Result[String, TargetError]) -> Unit"
  }
}

///|
fn is_opaque_handle_type(ty : IdlType) -> Bool {
  match ty {
    TDomEl
    | TAudioContext
    | TOscillatorNode
    | TGainNode
    | TStereoPannerNode
    | TAudioDestinationNode => true
    _ => false
  }
}

///|
fn is_opaque_handle_opt_type(ty : IdlType) -> Bool {
  match ty {
    TDomElOpt
    | TAudioContextOpt
    | TOscillatorNodeOpt
    | TGainNodeOpt
    | TStereoPannerNodeOpt
    | TAudioDestinationNodeOpt => true
    _ => false
  }
}

///|
fn opt_handle_ctor_name(ty : IdlType) -> String? {
  match ty {
    TDomElOpt => Some("dom_el_from_handle")
    TAudioContextOpt => Some("audio_context_from_handle")
    TOscillatorNodeOpt => Some("oscillator_node_from_handle")
    TGainNodeOpt => Some("gain_node_from_handle")
    TStereoPannerNodeOpt => Some("stereo_panner_node_from_handle")
    TAudioDestinationNodeOpt => Some("audio_destination_node_from_handle")
    _ => None
  }
}

///|
fn ffi_param_type_str(ty : IdlType) -> String {
  if is_opaque_handle_type(ty) || is_opaque_handle_opt_type(ty) {
    return "Int"
  }
  match ty {
    TTargetEventCallback => "(Int, String) -> Bool"
    _ => pub_type_str(ty)
  }
}

///|
fn ffi_ret_type_str(ty : IdlType) -> String {
  if is_opaque_handle_opt_type(ty) {
    return "Int"
  }
  match ty {
    TStringOpt => "String"
    _ => pub_type_str(ty)
  }
}

///|
fn default_ret_expr(op : IdlOp) -> String {
  match op.default_expr {
    Some(expr) => expr
    None =>
      match op.ret {
        TBool => "false"
        TInt => "0"
        TDouble => "0.0"
        TString => "\"\""
        TStringOpt => "None"
        TDomEl
        | TAudioContext
        | TOscillatorNode
        | TGainNode
        | TStereoPannerNode
        | TAudioDestinationNode => "{ handle: 0 }"
        TDomElOpt => "dom_el_from_handle(0)"
        TAudioContextOpt => "audio_context_from_handle(0)"
        TOscillatorNodeOpt => "oscillator_node_from_handle(0)"
        TGainNodeOpt => "gain_node_from_handle(0)"
        TStereoPannerNodeOpt => "stereo_panner_node_from_handle(0)"
        TAudioDestinationNodeOpt => "audio_destination_node_from_handle(0)"
        TUnit => "()"
        TAbortHandle => "AbortHandle::noop()"
        _ => "()"
      }
  }
}

///|
fn format_sig_params(params : Array[(String, String)], multiline : Bool) -> String {
  let buf = StringBuilder()
  if multiline {
    buf.write_string("(\n")
    for p in params {
      buf.write_string("  ")
      buf.write_string(p.0)
      buf.write_string(" : ")
      buf.write_string(p.1)
      buf.write_string(",\n")
    }
    buf.write_char(')')
  } else {
    buf.write_char('(')
    for i = 0; i < params.length(); i = i + 1 {
      if i > 0 {
        buf.write_string(", ")
      }
      buf.write_string(params[i].0)
      buf.write_string(" : ")
      buf.write_string(params[i].1)
    }
    buf.write_char(')')
  }
  buf.to_string()
}

///|
fn write_fn_header(
  buf : StringBuilder,
  prefix : String,
  params : Array[(String, String)],
  ret_str : String,
  suffix : String,
) -> Unit {
  let single = prefix + format_sig_params(params, false) + " -> " + ret_str + suffix
  if params.length() > 0 && single.length() > 80 {
    buf.write_string(prefix)
    buf.write_string(format_sig_params(params, true))
    buf.write_string(" -> ")
    buf.write_string(ret_str)
    buf.write_string(suffix)
  } else {
    buf.write_string(single)
  }
}

///|
fn emit_opaque_handle_decls(buf : StringBuilder) -> Unit {
  buf.write_string(
    "///|\n" +
    "#derive(Eq, Debug)\n" +
    "pub struct DomEl {\n" +
    "  priv handle : Int\n" +
    "}\n\n" +
    "///|\n" +
    "fn dom_el_from_handle(handle : Int) -> DomEl? {\n" +
    "  if handle > 0 {\n" +
    "    Some({ handle, })\n" +
    "  } else {\n" +
    "    None\n" +
    "  }\n" +
    "}\n\n" +
    "///|\n" +
    "#derive(Eq, Debug)\n" +
    "pub struct AudioContext {\n" +
    "  priv handle : Int\n" +
    "}\n\n" +
    "///|\n" +
    "fn audio_context_from_handle(handle : Int) -> AudioContext? {\n" +
    "  if handle > 0 {\n" +
    "    Some({ handle, })\n" +
    "  } else {\n" +
    "    None\n" +
    "  }\n" +
    "}\n\n" +
    "///|\n" +
    "#derive(Eq, Debug)\n" +
    "pub struct OscillatorNode {\n" +
    "  priv handle : Int\n" +
    "}\n\n" +
    "///|\n" +
    "fn oscillator_node_from_handle(handle : Int) -> OscillatorNode? {\n" +
    "  if handle > 0 {\n" +
    "    Some({ handle, })\n" +
    "  } else {\n" +
    "    None\n" +
    "  }\n" +
    "}\n\n" +
    "///|\n" +
    "#derive(Eq, Debug)\n" +
    "pub struct GainNode {\n" +
    "  priv handle : Int\n" +
    "}\n\n" +
    "///|\n" +
    "fn gain_node_from_handle(handle : Int) -> GainNode? {\n" +
    "  if handle > 0 {\n" +
    "    Some({ handle, })\n" +
    "  } else {\n" +
    "    None\n" +
    "  }\n" +
    "}\n\n" +
    "///|\n" +
    "#derive(Eq, Debug)\n" +
    "pub struct StereoPannerNode {\n" +
    "  priv handle : Int\n" +
    "}\n\n" +
    "///|\n" +
    "fn stereo_panner_node_from_handle(handle : Int) -> StereoPannerNode? {\n" +
    "  if handle > 0 {\n" +
    "    Some({ handle, })\n" +
    "  } else {\n" +
    "    None\n" +
    "  }\n" +
    "}\n\n" +
    "///|\n" +
    "#derive(Eq, Debug)\n" +
    "pub struct AudioDestinationNode {\n" +
    "  priv handle : Int\n" +
    "}\n\n" +
    "///|\n" +
    "fn audio_destination_node_from_handle(handle : Int) -> AudioDestinationNode? {\n" +
    "  if handle > 0 {\n" +
    "    Some({ handle, })\n" +
    "  } else {\n" +
    "    None\n" +
    "  }\n" +
    "}\n",
  )
}

///|
fn emit_js_runtime_prelude(buf : StringBuilder) -> Unit {
  buf.write_string(
    "///|\n" +
    "/// GENERATED FILE — DO NOT EDIT BY HAND.\n" +
    "/// Source: `libs/jenevelle/idl/jenevelle.webidl`\n" +
    "/// Generator: `libs/jenevelle/codegen` (`SWB-001`, `SWB-002`, `SWB-022`).\n\n",
  )
  emit_opaque_handle_decls(buf)
  buf.write_string(
    "\n///|\n" +
    "fn decode_tagged_opt(raw : String) -> String? {\n" +
    "  match raw.strip_prefix(\"F:\") {\n" +
    "    Some(view) => Some(view.to_owned())\n" +
    "    None => None\n" +
    "  }\n" +
    "}\n\n" +
    "///|\n" +
    "fn decode_target_error(code : Int, msg : String) -> TargetError {\n" +
    "  if code == 0 {\n" +
    "    UnsupportedTarget(msg)\n" +
    "  } else if code == 1 {\n" +
    "    Aborted(msg)\n" +
    "  } else {\n" +
    "    HostError(msg)\n" +
    "  }\n" +
    "}\n\n" +
    "///|\n" +
    "extern \"js\" fn js_rt_boot() -> Unit =\n" +
    "  #|() => {\n" +
    "  #|  if (globalThis.__selune_web_rt) return;\n" +
    "  #|  const rt = {\n" +
    "  #|    next: 1,\n" +
    "  #|    els: new Map(),\n" +
    "  #|    primary: new WeakMap(),\n" +
    "  #|    lnext: 1,\n" +
    "  #|    listeners: new Map(),\n" +
    "  #|    files: null,\n" +
    "  #|    alloc(el) {\n" +
    "  #|      if (!el) return 0;\n" +
    "  #|      const id = rt.next++;\n" +
    "  #|      rt.els.set(id, el);\n" +
    "  #|      if (!rt.primary.has(el)) rt.primary.set(el, id);\n" +
    "  #|      return id;\n" +
    "  #|    },\n" +
    "  #|    allocTemp(el) {\n" +
    "  #|      if (!el) return 0;\n" +
    "  #|      const id = rt.next++;\n" +
    "  #|      rt.els.set(id, el);\n" +
    "  #|      return id;\n" +
    "  #|    },\n" +
    "  #|    get(h) {\n" +
    "  #|      return h > 0 ? (rt.els.get(h) || null) : null;\n" +
    "  #|    },\n" +
    "  #|    canonical(h) {\n" +
    "  #|      const el = rt.get(h);\n" +
    "  #|      return el ? (rt.primary.get(el) || 0) : 0;\n" +
    "  #|    },\n" +
    "  #|    same(a, b) {\n" +
    "  #|      const ea = rt.get(a);\n" +
    "  #|      const eb = rt.get(b);\n" +
    "  #|      return ea !== null && ea === eb;\n" +
    "  #|    },\n" +
    "  #|    release(h) {\n" +
    "  #|      if (h > 0) {\n" +
    "  #|        const el = rt.els.get(h);\n" +
    "  #|        rt.els.delete(h);\n" +
    "  #|        if (el && rt.primary.get(el) === h) rt.primary.delete(el);\n" +
    "  #|      }\n" +
    "  #|    },\n" +
    "  #|    normEvent(ev) {\n" +
    "  #|      const t = ev && ev.target ? ev.target : null;\n" +
    "  #|      return JSON.stringify({\n" +
    "  #|        type: ev && ev.type ? String(ev.type) : \"\",\n" +
    "  #|        key: ev && typeof ev.key === \"string\" ? ev.key : \"\",\n" +
    "  #|        code: ev && typeof ev.code === \"string\" ? ev.code : \"\",\n" +
    "  #|        ctrl: !!(ev && ev.ctrlKey),\n" +
    "  #|        alt: !!(ev && ev.altKey),\n" +
    "  #|        shift: !!(ev && ev.shiftKey),\n" +
    "  #|        meta: !!(ev && ev.metaKey),\n" +
    "  #|        repeat: !!(ev && ev.repeat),\n" +
    "  #|        composing: !!(ev && ev.isComposing),\n" +
    "  #|        defaultPrevented: !!(ev && ev.defaultPrevented),\n" +
    "  #|        clientX: ev && typeof ev.clientX === \"number\" ? ev.clientX : 0,\n" +
    "  #|        clientY: ev && typeof ev.clientY === \"number\" ? ev.clientY : 0,\n" +
    "  #|        button: ev && typeof ev.button === \"number\" ? ev.button : 0,\n" +
    "  #|        buttons: ev && typeof ev.buttons === \"number\" ? ev.buttons : 0,\n" +
    "  #|        pointerId: ev && typeof ev.pointerId === \"number\" ? ev.pointerId : 0,\n" +
    "  #|        value: t && typeof t.value === \"string\" ? t.value : \"\",\n" +
    "  #|        selectionStart: t && typeof t.selectionStart === \"number\" ? t.selectionStart : -1,\n" +
    "  #|        selectionEnd: t && typeof t.selectionEnd === \"number\" ? t.selectionEnd : -1,\n" +
    "  #|        detail: ev && ev.detail != null ? (typeof ev.detail === \"string\" ? ev.detail : JSON.stringify(ev.detail)) : \"\"\n" +
    "  #|      });\n" +
    "  #|    },\n" +
    "  #|    addListener(h, type, cap, pas, cb) {\n" +
    "  #|      const e = rt.get(h);\n" +
    "  #|      if (!e || typeof e.addEventListener !== \"function\") return 0;\n" +
    "  #|      const fn = (ev) => {\n" +
    "  #|        const prevent = cb(rt.normEvent(ev));\n" +
    "  #|        if (!pas && prevent && ev && typeof ev.preventDefault === \"function\") ev.preventDefault();\n" +
    "  #|      };\n" +
    "  #|      e.addEventListener(type, fn, { capture: !!cap, passive: !!pas });\n" +
    "  #|      const id = rt.lnext++;\n" +
    "  #|      rt.listeners.set(id, () => e.removeEventListener(type, fn, { capture: !!cap }));\n" +
    "  #|      return id;\n" +
    "  #|    },\n" +
    "  #|    addDocListener(type, cap, pas, cb) {\n" +
    "  #|      if (typeof document === \"undefined\" || typeof document.addEventListener !== \"function\") return 0;\n" +
    "  #|      const fn = (ev) => {\n" +
    "  #|        const th = rt.allocTemp(ev && ev.target ? ev.target : null);\n" +
    "  #|        let prevent = false;\n" +
    "  #|        try {\n" +
    "  #|          prevent = cb(th, rt.normEvent(ev));\n" +
    "  #|        } finally {\n" +
    "  #|          rt.release(th);\n" +
    "  #|        }\n" +
    "  #|        if (!pas && prevent && ev && typeof ev.preventDefault === \"function\") ev.preventDefault();\n" +
    "  #|      };\n" +
    "  #|      document.addEventListener(type, fn, { capture: !!cap, passive: !!pas });\n" +
    "  #|      const id = rt.lnext++;\n" +
    "  #|      rt.listeners.set(id, () => document.removeEventListener(type, fn, { capture: !!cap }));\n" +
    "  #|      return id;\n" +
    "  #|    },\n" +
    "  #|    rmListener(id) {\n" +
    "  #|      const rm = rt.listeners.get(id);\n" +
    "  #|      if (rm) { rt.listeners.delete(id); try { rm(); } catch (_) {} }\n" +
    "  #|    },\n" +
    "  #|    addPopstate(cb) {\n" +
    "  #|      if (typeof window === \"undefined\" || typeof window.addEventListener !== \"function\") return 0;\n" +
    "  #|      const fn = () => cb(typeof location !== \"undefined\" ? String(location.href || \"\") : \"\");\n" +
    "  #|      window.addEventListener(\"popstate\", fn);\n" +
    "  #|      const id = rt.lnext++;\n" +
    "  #|      rt.listeners.set(id, () => window.removeEventListener(\"popstate\", fn));\n" +
    "  #|      return id;\n" +
    "  #|    },\n" +
    "  #|    addStorage(cb) {\n" +
    "  #|      if (typeof window === \"undefined\" || typeof window.addEventListener !== \"function\") return 0;\n" +
    "  #|      const fn = (ev) => cb(ev && ev.key != null ? String(ev.key) : \"\", ev && ev.newValue != null ? \"F:\" + String(ev.newValue) : \"A\");\n" +
    "  #|      window.addEventListener(\"storage\", fn);\n" +
    "  #|      const id = rt.lnext++;\n" +
    "  #|      rt.listeners.set(id, () => window.removeEventListener(\"storage\", fn));\n" +
    "  #|      return id;\n" +
    "  #|    },\n" +
    "  #|    addMedia(q, cb) {\n" +
    "  #|      if (typeof window === \"undefined\" || typeof window.matchMedia !== \"function\") return 0;\n" +
    "  #|      const mql = window.matchMedia(q);\n" +
    "  #|      const fn = (ev) => cb(!!ev.matches);\n" +
    "  #|      mql.addEventListener(\"change\", fn);\n" +
    "  #|      const id = rt.lnext++;\n" +
    "  #|      rt.listeners.set(id, () => mql.removeEventListener(\"change\", fn));\n" +
    "  #|      return id;\n" +
    "  #|    },\n" +
    "  #|    lockRequest(name, on_ok, on_err) {\n" +
    "  #|      if (typeof window === \"undefined\" || typeof navigator === \"undefined\" || !navigator.locks || typeof navigator.locks.request !== \"function\") {\n" +
    "  #|        on_err(0, \"web_lock_request\");\n" +
    "  #|        return () => {};\n" +
    "  #|      }\n" +
    "  #|      const ac = typeof AbortController === \"function\" ? new AbortController() : null;\n" +
    "  #|      const opts = ac ? { signal: ac.signal } : {};\n" +
    "  #|      let done = false;\n" +
    "  #|      navigator.locks.request(name, opts, () => {\n" +
    "  #|        if (!done) { done = true; on_ok(); }\n" +
    "  #|      }).catch((err) => {\n" +
    "  #|        if (!done) {\n" +
    "  #|          done = true;\n" +
    "  #|          const isAbort = err && err.name === \"AbortError\";\n" +
    "  #|          on_err(isAbort ? 1 : 2, err ? String(err.message || err) : \"lock_error\");\n" +
    "  #|        }\n" +
    "  #|      });\n" +
    "  #|      return () => { if (!done && ac) ac.abort(); };\n" +
    "  #|    },\n" +
    "  #|    resumeAudio(h, on_ok, on_err) {\n" +
    "  #|      const ctx = rt.get(h);\n" +
    "  #|      if (!ctx || typeof ctx.resume !== \"function\") { on_err(0, \"audio_context_resume\"); return () => {}; }\n" +
    "  #|      let cancelled = false;\n" +
    "  #|      try {\n" +
    "  #|        Promise.resolve(ctx.resume()).then(() => {\n" +
    "  #|          if (!cancelled) on_ok();\n" +
    "  #|        }, (err) => {\n" +
    "  #|          if (!cancelled) on_err(2, err ? String(err.message || err) : \"audio_unlock_rejected\");\n" +
    "  #|        });\n" +
    "  #|      } catch (err) {\n" +
    "  #|        on_err(2, err ? String(err.message || err) : \"audio_unlock_rejected\");\n" +
    "  #|      }\n" +
    "  #|      return () => { cancelled = true; };\n" +
    "  #|    },\n" +
    "  #|    readFileText(name, on_ok, on_err) {\n" +
    "  #|      if (typeof window === \"undefined\" || typeof FileReader !== \"function\") {\n" +
    "  #|        on_err(0, \"file_read_text_async\");\n" +
    "  #|        return () => {};\n" +
    "  #|      }\n" +
    "  #|      const files = rt.files || null;\n" +
    "  #|      const f = files && typeof files.get === \"function\" ? files.get(name) : null;\n" +
    "  #|      if (!f) { on_err(2, \"NotFound:\" + name); return () => {}; }\n" +
    "  #|      let cancelled = false;\n" +
    "  #|      Promise.resolve(f.text()).then((txt) => {\n" +
    "  #|        if (!cancelled) on_ok(String(txt));\n" +
    "  #|      }, (err) => {\n" +
    "  #|        if (!cancelled) on_err(2, err ? String(err.message || err) : \"file_read_error\");\n" +
    "  #|      });\n" +
    "  #|      return () => { cancelled = true; };\n" +
    "  #|    }\n" +
    "  #|  };\n" +
    "  #|  globalThis.__selune_web_rt = rt;\n" +
    "  #|}\n\n" +
    "///|\n" +
    "fn init {\n" +
    "  js_rt_boot()\n" +
    "}\n",
  )
}

///|
fn emit_js_op(buf : StringBuilder, op : IdlOp) -> Unit {
  if op.ret == TAbortHandle {
    let cb_idx = op.params.length() - 1
    let cb_param = op.params[cb_idx]
    let ffi_params : Array[(String, String)] = []
    let pub_params : Array[(String, String)] = []
    for i = 0; i < cb_idx; i = i + 1 {
      let p = op.params[i]
      ffi_params.push((p.name, ffi_param_type_str(p.ty)))
      pub_params.push((p.name, pub_type_str(p.ty)))
    }
    pub_params.push((cb_param.name, pub_type_str(cb_param.ty)))
    let is_str_cb = cb_param.ty == TAsyncStringCallback
    if is_str_cb {
      ffi_params.push(("on_ok", "(String) -> Unit"))
    } else {
      ffi_params.push(("on_ok", "() -> Unit"))
    }
    ffi_params.push(("on_err", "(Int, String) -> Unit"))
    buf.write_string("\n///|\n")
    write_fn_header(
      buf,
      "extern \"js\" fn js_" + op.name,
      ffi_params,
      "() -> Unit",
      " =\n",
    )
    buf.write_string("  #|")
    buf.write_string(op.js_expr)
    buf.write_string("\n")
    buf.write_string("\n///|\n")
    write_fn_header(
      buf,
      "pub fn " + op.name,
      pub_params,
      "AbortHandle",
      " {\n",
    )
    buf.write_string("  let cancel = js_")
    buf.write_string(op.name)
    buf.write_string("(\n")
    for i = 0; i < cb_idx; i = i + 1 {
      let p = op.params[i]
      buf.write_string("    ")
      if is_opaque_handle_type(p.ty) {
        buf.write_string(p.name + ".handle")
      } else if is_opaque_handle_opt_type(p.ty) {
        buf.write_string(
          "match " + p.name + " { Some(e) => e.handle; None => 0 }",
        )
      } else {
        buf.write_string(p.name)
      }
      buf.write_string(",\n")
    }
    if is_str_cb {
      buf.write_string("    fn(v) { ")
      buf.write_string(cb_param.name)
      buf.write_string("(Ok(v)) },\n")
    } else {
      buf.write_string("    fn() { ")
      buf.write_string(cb_param.name)
      buf.write_string("(Ok(())) },\n")
    }
    buf.write_string("    fn(code, msg) { ")
    buf.write_string(cb_param.name)
    buf.write_string("(Err(decode_target_error(code, msg))) },\n")
    buf.write_string("  )\n")
    buf.write_string("  AbortHandle::new(cancel)\n")
    buf.write_string("}\n")
    return
  }
  let ffi_params : Array[(String, String)] = []
  let pub_params : Array[(String, String)] = []
  for p in op.params {
    ffi_params.push((p.name, ffi_param_type_str(p.ty)))
    pub_params.push((p.name, pub_type_str(p.ty)))
  }
  buf.write_string("\n///|\n")
  write_fn_header(
    buf,
    "extern \"js\" fn js_" + op.name,
    ffi_params,
    ffi_ret_type_str(op.ret),
    " =\n",
  )
  buf.write_string("  #|")
  buf.write_string(op.js_expr)
  buf.write_string("\n")
  buf.write_string("\n///|\n")
  write_fn_header(
    buf,
    "pub fn " + op.name,
    pub_params,
    pub_type_str(op.ret),
    " {\n",
  )
  let args_buf = StringBuilder()
  let mut has_opt_dom_param = false
  for i = 0; i < op.params.length(); i = i + 1 {
    let p = op.params[i]
    if is_opaque_handle_opt_type(p.ty) {
      has_opt_dom_param = true
      buf.write_string("  let ")
      buf.write_string(p.name)
      buf.write_string("_h = match ")
      buf.write_string(p.name)
      buf.write_string(" {\n    Some(e) => e.handle\n    None => 0\n  }\n")
    }
    if i > 0 {
      args_buf.write_string(", ")
    }
    if is_opaque_handle_type(p.ty) {
      args_buf.write_string(p.name + ".handle")
    } else if is_opaque_handle_opt_type(p.ty) {
      args_buf.write_string(p.name + "_h")
    } else {
      match p.ty {
        TTargetEventCallback =>
          args_buf.write_string(
            "fn(th, raw) { " + p.name + "(dom_el_from_handle(th), raw) }",
          )
        _ => args_buf.write_string(p.name)
      }
    }
  }
  ignore(has_opt_dom_param)
  let call_expr = "js_" + op.name + "(" + args_buf.to_string() + ")"
  match opt_handle_ctor_name(op.ret) {
    Some(ctor) => {
      buf.write_string("  ")
      buf.write_string(ctor)
      buf.write_string("(")
      buf.write_string(call_expr)
      buf.write_string(")\n")
    }
    None =>
      match op.ret {
        TStringOpt => {
          buf.write_string("  decode_tagged_opt(")
          buf.write_string(call_expr)
          buf.write_string(")\n")
        }
        _ => {
          buf.write_string("  ")
          buf.write_string(call_expr)
          buf.write_string("\n")
        }
      }
  }
  buf.write_string("}\n")
}

///|
fn emit_other_prelude(buf : StringBuilder) -> Unit {
  buf.write_string(
    "///|\n" +
    "/// GENERATED FILE — DO NOT EDIT BY HAND.\n" +
    "/// Source: `libs/jenevelle/idl/jenevelle.webidl`\n" +
    "/// Generator: `libs/jenevelle/codegen` (`SWB-001`, `SWB-002`, `SWB-022`).\n\n",
  )
  emit_opaque_handle_decls(buf)
}

///|
fn emit_other_op(buf : StringBuilder, op : IdlOp) -> Unit {
  let pub_params : Array[(String, String)] = []
  for p in op.params {
    pub_params.push((p.name, pub_type_str(p.ty)))
  }
  buf.write_string("\n///|\n")
  write_fn_header(
    buf,
    "pub fn " + op.name,
    pub_params,
    pub_type_str(op.ret),
    " {\n",
  )
  if op.ret == TAbortHandle {
    let cb_idx = op.params.length() - 1
    let cb_param = op.params[cb_idx]
    for i = 0; i < cb_idx; i = i + 1 {
      buf.write_string("  ignore(")
      buf.write_string(op.params[i].name)
      buf.write_string(")\n")
    }
    buf.write_string("  ")
    buf.write_string(cb_param.name)
    buf.write_string("(Err(UnsupportedTarget(\"")
    buf.write_string(op.name)
    buf.write_string("\")))\n")
    buf.write_string("  AbortHandle::noop()\n")
    buf.write_string("}\n")
    return
  }
  for p in op.params {
    buf.write_string("  ignore(")
    buf.write_string(p.name)
    buf.write_string(")\n")
  }
  if op.ret != TUnit {
    buf.write_string("  ")
    buf.write_string(default_ret_expr(op))
    buf.write_string("\n")
  } else if op.params.length() == 0 {
    buf.write_string("  ()\n")
  }
  buf.write_string("}\n")
}

///|
/// Deterministically generates `web_api_js.mbt` and `web_api_other.mbt` sources
/// from a validated `IdlManifest`.
pub fn generate_targets(manifest : IdlManifest) -> GeneratedTargets {
  let js_buf = StringBuilder()
  let other_buf = StringBuilder()
  emit_js_runtime_prelude(js_buf)
  emit_other_prelude(other_buf)
  for iface in manifest.interfaces {
    for op in iface.ops {
      emit_js_op(js_buf, op)
      emit_other_op(other_buf, op)
    }
  }
  { js_source: js_buf.to_string(), other_source: other_buf.to_string() }
}

///|
/// Parses a WebIDL manifest string and generates both target outputs purely in memory.
pub fn generate_from_source(
  path : String,
  source : String,
) -> Result[GeneratedTargets, IdlError] {
  match parse_idl(path, source) {
    Ok(manifest) => Ok(generate_targets(manifest))
    Err(e) => Err(e)
  }
}

///|
fn[S : OutputSink] write_generated_atomic_locked(
  js_out_path : String,
  other_out_path : String,
  generated : GeneratedTargets,
  sink : S,
) -> Result[Unit, IoError] {
  // Distinguish verified absence (`Ok(None)`) from read I/O failure (`Err(e)`) BEFORE mutating!
  let prev_js_opt = match sink.read_file(js_out_path) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let nonce = staging_nonce()
  let js_tmp = js_out_path + ".selune." + nonce + ".tmp"
  let other_tmp = other_out_path + ".selune." + nonce + ".tmp"
  let js_bak = js_out_path + ".selune." + nonce + ".bak"
  match sink.write_file(js_tmp, generated.js_source) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match sink.write_file(other_tmp, generated.other_source) {
    Ok(_) => ()
    Err(e) => {
      ignore(sink.remove_file(js_tmp))
      return Err(e)
    }
  }
  // Write checked backup copy of prior first output BEFORE replacing it!
  let has_backup = match prev_js_opt {
    Some(old_js) =>
      match sink.write_file(js_bak, old_js) {
        Ok(_) => true
        Err(e) => {
          ignore(sink.remove_file(js_tmp))
          ignore(sink.remove_file(other_tmp))
          return Err(e)
        }
      }
    None => false
  }
  match sink.rename_file(js_tmp, js_out_path) {
    Ok(_) => ()
    Err(e) => {
      ignore(sink.remove_file(js_tmp))
      ignore(sink.remove_file(other_tmp))
      if has_backup {
        ignore(sink.remove_file(js_bak))
      }
      return Err(e)
    }
  }
  match sink.rename_file(other_tmp, other_out_path) {
    Ok(_) => {
      if has_backup {
        ignore(sink.remove_file(js_bak))
      }
      Ok(())
    }
    Err(e) => {
      ignore(sink.remove_file(other_tmp))
      if has_backup {
        // Atomic checked rollback from verified backup; never silently discard failure or delete backup!
        match sink.rename_file(js_bak, js_out_path) {
          Ok(_) => Err(e)
          Err(rb_err) =>
            Err({
              path: js_out_path,
              message: e.message +
              "; rollback rename failed (" +
              rb_err.message +
              "); first output may remain replaced while backup is retained at " +
              js_bak,
            })
        }
      } else {
        // Verified `ENOENT` before write: remove newly published first file with checked result
        match sink.remove_file(js_out_path) {
          Ok(_) => Err(e)
          Err(rb_err) =>
            Err({
              path: js_out_path,
              message: e.message +
              "; rollback remove failed (" +
              rb_err.message +
              "); first output may remain published at " +
              js_out_path,
            })
        }
      }
    }
  }
}

///|
/// Atomically stages both generated target files to unique per-run temp paths (`pid` +
/// monotonic/random nonce) under an exclusive publish lock (`acquire_publish_lock` /
/// `release_publish_lock`) that serializes the entire initial read-snapshot -> stage ->
/// backup -> rename -> checked rollback window so concurrent writers cannot interleave,
/// single-fault rename failures roll back the first output (from its verified backup if a
/// prior output existed, or by removing the newly published first output if absent), and
/// double-fault failures (second rename + rollback rename/remove both failing) return an
/// explicit rollback-failed `IoError` reporting the retained backup path (when a prior
/// first output existed) or the published first output path (when no prior output existed)
/// (`SWB-022`, `A08`, `F-08`, `F-04`).
pub fn[S : OutputSink] write_generated_atomic(
  js_out_path : String,
  other_out_path : String,
  generated : GeneratedTargets,
  sink : S,
) -> Result[Unit, IoError] {
  let lock_path = js_out_path + ".selune.lock"
  let lock_token = match sink.acquire_publish_lock(lock_path) {
    Ok(tok) => tok
    Err(e) => return Err(e)
  }
  let res_ref : Ref[Result[Unit, IoError]] = Ref(
    Err({ path: js_out_path, message: "publish aborted before completion" }),
  )
  let rel_ref : Ref[Result[Unit, IoError]] = Ref(Ok(()))
  run_with_cleanup(
    fn() {
      res_ref.val = write_generated_atomic_locked(
        js_out_path,
        other_out_path,
        generated,
        sink,
      )
    },
    fn() { rel_ref.val = sink.release_publish_lock(lock_path, lock_token) },
  )
  match rel_ref.val {
    Ok(_) => res_ref.val
    Err(rel_err) =>
      match res_ref.val {
        Ok(_) => Err(rel_err)
        Err(e) =>
          Err({
            path: e.path,
            message: e.message +
            "; publish lock release failed (" +
            rel_err.message +
            ")",
          })
      }
  }
}

///|
/// Atomically validates, generates, and publishes both target files to `sink`.
/// On any `IdlError`, zero calls to `sink.write_file` occur; on any `IoError`,
/// temp files are cleaned up and prior published outputs remain intact (`SWB-022`).
pub fn[S : OutputSink] generate_to_sink(
  idl_path : String,
  idl_source : String,
  js_out_path : String,
  other_out_path : String,
  sink : S,
) -> Result[GeneratedTargets, IdlError] {
  let generated = match generate_from_source(idl_path, idl_source) {
    Ok(g) => g
    Err(e) => return Err(e)
  }
  match write_generated_atomic(js_out_path, other_out_path, generated, sink) {
    Ok(_) => Ok(generated)
    Err(io_err) =>
      Err({
        kind: IoError,
        path: io_err.path,
        line: 0,
        decl_name: "<io>",
        message: io_err.message,
      })
  }
}

///|
/// Reads `idl_path` from disk (when `disk_io_supported()`) and atomically emits
/// `js_out_path` and `other_out_path` only after full parse & validation succeed.
pub fn emit_manifest_to_disk(
  idl_path : String,
  js_out_path : String,
  other_out_path : String,
) -> Result[GeneratedTargets, IdlError] {
  match read_text_file(idl_path) {
    Ok(Some(source)) =>
      generate_to_sink(
        idl_path,
        source,
        js_out_path,
        other_out_path,
        DiskOutputSink::new(),
      )
    Ok(None) =>
      Err({
        kind: IoError,
        path: idl_path,
        line: 0,
        decl_name: "<io>",
        message: "WebIDL manifest file not found",
      })
    Err(io_err) =>
      Err({
        kind: IoError,
        path: io_err.path,
        line: 0,
        decl_name: "<io>",
        message: io_err.message,
      })
  }
}

///|
/// Convenience entry point for regenerating `src/web_api_js.mbt` and `src/web_api_other.mbt`
/// from `idl/jenevelle.webidl` when running with Node.js disk I/O enabled.
pub fn regenerate_default() -> Bool {
  match
    emit_manifest_to_disk(
      "idl/jenevelle.webidl",
      "src/web_api_js.mbt",
      "src/web_api_other.mbt",
    ) {
    Ok(_) => true
    Err(_) => false
  }
}

///|
/// Convenience entry point for regenerating the Wasm-GC bridge outputs (`src/web_api_wasm_gc.mbt`,
/// `wasm_bridge/glue/abi_manifest.json`, `wasm_bridge/glue/selune_wasm_gc_bridge.mjs`).
pub fn regenerate_wasm_gc_bridge_default() -> Bool {
  match
    emit_wasm_gc_bridge_to_disk(
      "idl/jenevelle.webidl",
      "src/web_api_wasm_gc.mbt",
      "wasm_bridge/glue/abi_manifest.json",
      "wasm_bridge/glue/selune_wasm_gc_bridge.mjs",
    ) {
    Ok(_) => true
    Err(_) => false
  }
}
