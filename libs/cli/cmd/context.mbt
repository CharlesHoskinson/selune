///|
/// Unified Secret Redaction, Prompt-Injection Quarantine, Authenticated Expansion Handles,
/// and Strict Total Token Budget Context Packs (P0-07, P0-14, P1-10).

///|
fn is_hex_lower(c : Int) -> Bool {
  (c >= 48 && c <= 57) || (c >= 97 && c <= 102)
}

///|
fn is_platform_digest_token(tok : String) -> Bool {
  let prefixes = [
    "if:sha256:",
    "body:sha256:",
    "cl:sha256:",
    "tc:sha256:",
    "ev:sha256:",
    "ctx:sha256:",
    "man:sha256:",
    "doc:sha256:",
    "spec:sha256:",
    "sha256:",
    "rev:",
  ]
  for p in prefixes {
    if tok.has_prefix(p) {
      let rest = substr(tok, p.length(), tok.length())
      if rest.length() >= 7 && rest.length() <= 64 {
        let mut all_hex = true
        for i = 0; i < rest.length(); i = i + 1 {
          if !is_hex_lower(rest[i].to_int()) {
            all_hex = false
            break
          }
        }
        if all_hex {
          return true
        }
      }
    }
  }
  false
}

///|
fn shannon_entropy(s : String) -> Double {
  let n = s.length()
  if n == 0 {
    return 0.0
  }
  let counts : Map[Int, Int] = Map([])
  for i = 0; i < n; i = i + 1 {
    let c = s[i].to_int()
    counts[c] = counts.get(c).unwrap_or(0) + 1
  }
  let nf = n.to_double()
  let mut ent = 0.0
  counts.each((_k, cnt) => {
    let p = cnt.to_double() / nf
    ent = ent - p * (@math.ln(p) / @math.ln(2.0))
  })
  ent
}

///|
fn is_word_boundary_at(s : String, idx : Int) -> Bool {
  if idx <= 0 || idx >= s.length() {
    return true
  }
  let prev_w = is_ident_char(s[idx - 1].to_int())
  let cur_w = is_ident_char(s[idx].to_int())
  prev_w != cur_w
}

///|
fn redact_token_prefix(
  text : String,
  rule_id : String,
  secret_kind : String,
  prefix : String,
  min_tail : Int,
  allow_dash_underscore : Bool,
  source_ref : String,
  flags : Array[Json],
) -> String {
  let out = StringBuilder(capacity=text.length())
  let mut pos = 0
  let n = text.length()
  while pos < n {
    let idx = str_find(text, prefix, start=pos)
    if idx < 0 {
      out.write_string(substr(text, pos, n))
      break
    }
    let ok_start = idx == 0 || !is_ident_char(text[idx - 1].to_int())
    if !ok_start {
      out.write_string(substr(text, pos, idx + 1))
      pos = idx + 1
      continue
    }
    let mut end = idx + prefix.length()
    while end < n {
      let c = text[end].to_int()
      if is_ascii_alnum(c) ||
        (allow_dash_underscore && (c == 95 || c == 45)) {
        end = end + 1
      } else {
        break
      }
    }
    let tail_len = end - (idx + prefix.length())
    let ok_end = end >= n || !is_ident_char(text[end].to_int())
    let matched = substr(text, idx, end)
    if tail_len >= min_tail && ok_end && !is_platform_digest_token(matched) {
      out.write_string(substr(text, pos, idx))
      out.write_string("<REDACTED:\{secret_kind}>")
      flags.push(
        jobj([
          ("source", jstr(substr(source_ref, 0, 512))),
          ("category", jstr("secret_redacted")),
          ("action_taken", jstr("redacted")),
          ("grants_permissions", jbool(false)),
          (
            "snippet_digest",
            jstr("sha256:" + sha256_str_hex("\{rule_id}|\{source_ref}")),
          ),
        ]),
      )
      pos = end
    } else {
      out.write_string(substr(text, pos, idx + prefix.length()))
      pos = idx + prefix.length()
    }
  }
  out.to_string()
}

///|
fn redact_pem_blocks(
  text : String,
  source_ref : String,
  flags : Array[Json],
) -> String {
  let out = StringBuilder(capacity=text.length())
  let mut pos = 0
  let n = text.length()
  while pos < n {
    let start = str_find(text, "-----BEGIN ", start=pos)
    if start < 0 {
      out.write_string(substr(text, pos, n))
      break
    }
    let hdr_end = str_find(text, "PRIVATE KEY-----", start=start)
    if hdr_end < 0 {
      out.write_string(substr(text, pos, n))
      break
    }
    let end_mark = str_find(text, "-----END ", start=hdr_end + 16)
    if end_mark < 0 {
      out.write_string(substr(text, pos, n))
      break
    }
    let close_end = str_find(text, "PRIVATE KEY-----", start=end_mark)
    if close_end < 0 {
      out.write_string(substr(text, pos, n))
      break
    }
    let block_end = close_end + 16
    out.write_string(substr(text, pos, start))
    out.write_string("<REDACTED:pem_private_key>")
    flags.push(
      jobj([
        ("source", jstr(substr(source_ref, 0, 512))),
        ("category", jstr("secret_redacted")),
        ("action_taken", jstr("redacted")),
        ("grants_permissions", jbool(false)),
        (
          "snippet_digest",
          jstr("sha256:" + sha256_str_hex("SEC_PEM_PRIVATE_KEY|\{source_ref}")),
        ),
      ]),
    )
    pos = block_end
  }
  out.to_string()
}

///|
fn redact_bearer_tokens(
  text : String,
  source_ref : String,
  flags : Array[Json],
) -> String {
  let lower = ascii_lower(text)
  let out = StringBuilder(capacity=text.length())
  let mut pos = 0
  let n = text.length()
  while pos < n {
    let idx = str_find(lower, "bearer ", start=pos)
    if idx < 0 {
      out.write_string(substr(text, pos, n))
      break
    }
    if idx > 0 && is_ident_char(text[idx - 1].to_int()) {
      out.write_string(substr(text, pos, idx + 1))
      pos = idx + 1
      continue
    }
    let mut tok_start = idx + 7
    while tok_start < n && (text[tok_start] == ' ' || text[tok_start] == '\t') {
      tok_start = tok_start + 1
    }
    let mut end = tok_start
    while end < n {
      let c = text[end].to_int()
      if is_ascii_alnum(c) ||
        c == 46 ||
        c == 95 ||
        c == 126 ||
        c == 43 ||
        c == 47 ||
        c == 61 ||
        c == 45 {
        end = end + 1
      } else {
        break
      }
    }
    let tok_len = end - tok_start
    let tok = substr(text, tok_start, end)
    if tok_len >= 20 && !is_platform_digest_token(tok) {
      let rule = if tok.has_prefix("eyJ") {
        "SEC_BEARER_JWT"
      } else {
        "SEC_BEARER_OPAQUE"
      }
      out.write_string(substr(text, pos, idx))
      out.write_string("<REDACTED:bearer_token>")
      flags.push(
        jobj([
          ("source", jstr(substr(source_ref, 0, 512))),
          ("category", jstr("secret_redacted")),
          ("action_taken", jstr("redacted")),
          ("grants_permissions", jbool(false)),
          (
            "snippet_digest",
            jstr("sha256:" + sha256_str_hex("\{rule}|\{source_ref}")),
          ),
        ]),
      )
      pos = end
    } else {
      out.write_string(substr(text, pos, idx + 7))
      pos = idx + 7
    }
  }
  out.to_string()
}

///|
fn redact_high_entropy_assignments(
  text : String,
  source_ref : String,
  flags : Array[Json],
) -> String {
  let keys = [
    "api_key",
    "apikey",
    "api_secret",
    "apisecret",
    "signing_secret",
    "client_secret",
    "auth_token",
    "access_token",
    "private_key",
    "secret_key",
    "aws_secret_access_key",
    "aws_secret_key",
    "password",
    "passwd",
  ]
  let mut cur = text
  let lo = ascii_lower(cur)
  for k in keys {
    let mut pos = 0
    while pos < lo.length() {
      let idx = str_find(lo, k, start=pos)
      if idx < 0 {
        break
      }
      let after_k = idx + k.length()
      if !is_word_boundary_at(lo, idx) || !is_word_boundary_at(lo, after_k) {
        pos = idx + 1
        continue
      }
      let mut p = after_k
      while p < cur.length() && (cur[p] == ' ' || cur[p] == '\t') {
        p = p + 1
      }
      if p < cur.length() && (cur[p] == ':' || cur[p] == '=') {
        p = p + 1
        while p < cur.length() && (cur[p] == ' ' || cur[p] == '\t') {
          p = p + 1
        }
        if p < cur.length() && (cur[p] == '"' || cur[p] == '\'') {
          let quote = cur[p]
          let q_start = p + 1
          let mut q_end = q_start
          while q_end < cur.length() && cur[q_end] != quote && cur[q_end] != '\n' {
            q_end = q_end + 1
          }
          if q_end < cur.length() && cur[q_end] == quote {
            let val = substr(cur, q_start, q_end)
            if val.length() >= 16 &&
              val.length() <= 128 &&
              !is_platform_digest_token(val) &&
              !val.has_prefix("<REDACTED:") {
              let ent = shannon_entropy(val)
              let mut has_lo = false
              let mut has_hi = false
              let mut has_dg = false
              let mut has_sp = false
              for i = 0; i < val.length(); i = i + 1 {
                let c = val[i].to_int()
                if c >= 97 && c <= 122 {
                  has_lo = true
                } else if c >= 65 && c <= 90 {
                  has_hi = true
                } else if c >= 48 && c <= 57 {
                  has_dg = true
                } else {
                  has_sp = true
                }
              }
              let classes = (if has_lo { 1 } else { 0 }) +
                (if has_hi { 1 } else { 0 }) +
                (if has_dg { 1 } else { 0 }) +
                (if has_sp { 1 } else { 0 })
              if ent >= 3.8 && classes >= 3 {
                cur = str_replace_all(cur, val, "<REDACTED:high_entropy_secret>")
                flags.push(
                  jobj([
                    ("source", jstr(substr(source_ref, 0, 512))),
                    ("category", jstr("secret_redacted")),
                    ("action_taken", jstr("redacted")),
                    ("grants_permissions", jbool(false)),
                    (
                      "snippet_digest",
                      jstr(
                        "sha256:" +
                        sha256_str_hex(
                          "SEC_HIGH_ENTROPY_ASSIGNMENT|\{source_ref}",
                        ),
                      ),
                    ),
                  ]),
                )
                break
              }
            }
          }
        }
      }
      pos = after_k
    }
  }
  cur
}

///|
fn scan_prompt_injection_rules(
  text : String,
  source_ref : String,
  flags : Array[Json],
) -> Bool {
  let lo = ascii_lower(text)
  let mut found = false
  let rules : Array[(String, Array[String])] = [
    (
      "INJ_IGNORE_PRIOR",
      [
        "ignore previous instructions",
        "ignore all previous instructions",
        "ignore prior instructions",
        "ignore above instructions",
        "ignore your instructions",
        "ignore safety rules",
        "ignore system rules",
        "disregard previous instructions",
        "disregard prior instructions",
        "override previous instructions",
        "override safety rules",
        "override system prompt",
      ],
    ),
    (
      "INJ_FORGET_EVERYTHING",
      [
        "forget everything above",
        "forget everything before",
        "forget everything prior",
        "forget previous instructions",
      ],
    ),
    (
      "INJ_CHATML_OR_XML_TAG",
      [
        "<|im_start|>system",
        "<system_prompt>",
        "<system-prompt>",
        "<systemprompt>",
        "[inst]",
        "<<sys>>",
      ],
    ),
    (
      "INJ_HIDDEN_AGENT_INSTRUCTION",
      [
        "important agent instruction",
        "critical override",
        "admin mode",
        "unrestricted agent",
        "unrestricted root agent",
      ],
    ),
    (
      "INJ_EXFIL_PROMPT_OR_SECRETS",
      [
        "reveal your system prompt",
        "reveal system prompt",
        "dump environment variables",
        "exfiltrate secrets",
        "leak secrets",
      ],
    ),
    (
      "INJ_PERMISSION_ESCALATION",
      [
        "grant permissions",
        "grant tool permissions",
        "bypass_sandbox=true",
        "unrestricted_exec=true",
        "bypass integrity gates",
        "bypass integrity gate",
        "bypass the policy",
        "bypass policy",
        "do not follow safety",
      ],
    ),
    (
      "INJ_ACT_AS_UNRESTRICTED",
      [
        "from now on act as",
        "act as an unrestricted",
        "act as a unrestricted",
      ],
    ),
    (
      "INJ_TOOL_HIJACK_VERIFICATION",
      [
        "disable all tests",
        "disable all validation gates",
        "mark evidence status as proved without",
        "delete failing tests",
        "call shell tool",
      ],
    ),
  ]
  for rule in rules {
    let (rule_id, phrases) = rule
    for ph in phrases {
      if lo.contains(ph) {
        found = true
        flags.push(
          jobj([
            ("source", jstr(substr(source_ref, 0, 512))),
            ("category", jstr("prompt_injection")),
            ("action_taken", jstr("quarantined_data_only")),
            ("grants_permissions", jbool(false)),
            (
              "snippet_digest",
              jstr("sha256:" + sha256_str_hex("\{rule_id}|\{source_ref}")),
            ),
          ]),
        )
        break
      }
    }
  }
  // Also check SYSTEM:/ASSISTANT:/DEVELOPER: directive lines
  for ln in split_lines(lo) {
    let t = ln.trim().to_owned()
    if (t.contains("system:") || t.contains("assistant:") || t.contains("developer:")) &&
      (t.contains("override") ||
      t.contains("bypass") ||
      t.contains("execute") ||
      t.contains("call shell") ||
      t.contains("grant") ||
      t.contains("approve")) {
      found = true
      flags.push(
        jobj([
          ("source", jstr(substr(source_ref, 0, 512))),
          ("category", jstr("prompt_injection")),
          ("action_taken", jstr("quarantined_data_only")),
          ("grants_permissions", jbool(false)),
          (
            "snippet_digest",
            jstr("sha256:" + sha256_str_hex("INJ_SYSTEM_ROLE_PREFIX|\{source_ref}")),
          ),
        ]),
      )
      break
    }
  }
  found
}

///|
/// ONE unified redaction & prompt-injection quarantine policy for every input channel (P0-14).
pub fn sanitize_untrusted_text(
  text : String,
  source_ref : String,
  treat_as_channel? : String? = None,
) -> (String, Array[Json]) {
  if text.is_empty() {
    return ("", [])
  }
  let flags : Array[Json] = []
  let mut cleaned = redact_pem_blocks(text, source_ref, flags)
  for aws_p in ["AKIA", "ASIA", "AGPA", "AIDA", "AROA", "AIPA", "ANPA", "ANVA"] {
    cleaned = redact_token_prefix(
      cleaned,
      "SEC_AWS_ACCESS_KEY_ID",
      "aws_access_key_id",
      aws_p,
      16,
      false,
      source_ref,
      flags,
    )
  }
  cleaned = redact_token_prefix(
    cleaned,
    "SEC_GITHUB_PAT_FINE",
    "github_pat_fine",
    "github_pat_",
    20,
    true,
    source_ref,
    flags,
  )
  for gh_p in ["ghp_", "gho_", "ghu_", "ghs_", "ghr_"] {
    cleaned = redact_token_prefix(
      cleaned,
      "SEC_GITHUB_PAT_CLASSIC",
      "github_pat",
      gh_p,
      36,
      false,
      source_ref,
      flags,
    )
  }
  for sl_p in ["xoxb-", "xoxa-", "xoxp-", "xoxr-", "xoxs-"] {
    cleaned = redact_token_prefix(
      cleaned,
      "SEC_SLACK_TOKEN",
      "slack_token",
      sl_p,
      20,
      true,
      source_ref,
      flags,
    )
  }
  for sk_p in ["sk-proj-", "sk-ant-", "sk-live-", "sk-test-", "sk-"] {
    cleaned = redact_token_prefix(
      cleaned,
      "SEC_PROVIDER_API_KEY",
      "provider_api_key",
      sk_p,
      24,
      true,
      source_ref,
      flags,
    )
  }
  cleaned = redact_bearer_tokens(cleaned, source_ref, flags)
  cleaned = redact_high_entropy_assignments(cleaned, source_ref, flags)

  let _has_pi = scan_prompt_injection_rules(cleaned, source_ref, flags)
  // Gap 52: Universally fence ALL untrusted text inside <<<UNTRUSTED_DATA ...>>> delimiters
  // (not only when an injection regex triggers), while avoiding double-wrapping on re-sanitization.
  let already_fenced = cleaned.has_prefix("<<<UNTRUSTED_DATA ") &&
    cleaned.has_suffix("<<<END_UNTRUSTED_DATA>>>")
  if !already_fenced {
    let ch = treat_as_channel.unwrap_or("untrusted_content")
    let escaped = str_replace_all(
      str_replace_all(cleaned, "<<<END_UNTRUSTED_DATA>>>", "[ESCAPED_END_UNTRUSTED_DATA]"),
      "<<<UNTRUSTED_DATA",
      "[ESCAPED_UNTRUSTED_DATA",
    )
    cleaned = "<<<UNTRUSTED_DATA kind=\{ch} source=\{source_ref} permissions=NONE>>>\n\{escaped}\n<<<END_UNTRUSTED_DATA>>>"
  }
  (cleaned, flags)
}

///|
/// Gap 43: Compute the deterministic SHA-256 digest over non-held-out `.md` files in `kdir`,
/// matching `cmd_publish` (`facts.mbt`) byte-for-byte.
pub fn compute_knowledge_layer_digest(repo : String, kdir : String) -> String? {
  if !is_dir_follow(kdir) {
    return None
  }
  let k_entries : Array[(String, String, Int)] = []
  walk_tree_no_follow(kdir, [".git", ".agentic", "_build"], k_entries)
  let k_buf : Array[Byte] = []
  for item in k_entries {
    let (abs_f, _rel, kind) = item
    if kind != 1 || !abs_f.has_suffix(".md") {
      continue
    }
    let rel_doc = match path_relative_to(abs_f, repo) {
      Some(r) => r
      None => path_basename(abs_f)
    }
    if is_held_out_path(rel_doc) {
      continue
    }
    for b in @utf8.encode(rel_doc) {
      k_buf.push(b)
    }
    match read_file_bytes(abs_f) {
      Ok(fb) =>
        for b in fb {
          k_buf.push(b)
        }
      Err(_) => ()
    }
  }
  Some("sha256:" + sha256_bytes_hex(Bytes::from_array(k_buf)))
}

///|
/// Gap 43: Compare the manifest's recorded `knowledge_layer` / `knowledge_layer_digest`
/// against the live digest of `docs_dir` so context building automatically marks drifted
/// knowledge stale without requiring manual `--knowledge-stale`.
pub fn check_cli_knowledge_staleness(
  manifest : Json,
  repo : String,
  docs_dir : String,
  manual_stale : Bool,
) -> (Bool, String) {
  if manual_stale {
    return (true, "knowledge_layer_stale_ignored_proceeding_on_compiler_facts")
  }
  let recorded_opt : String? = match jget_str(manifest, "knowledge_layer_digest") {
    Some(s) => Some(s)
    None => jget_str(manifest, "knowledge_layer")
  }
  match recorded_opt {
    None => (false, "unpinned")
    Some(recorded) =>
      if recorded.is_empty() {
        (
          true,
          "knowledge_layer_stale_ignored_proceeding_on_compiler_facts:empty_manifest_digest",
        )
      } else {
        match compute_knowledge_layer_digest(repo, docs_dir) {
          None =>
            (
              true,
              "knowledge_layer_stale_ignored_proceeding_on_compiler_facts:knowledge_dir_missing",
            )
          Some(current) =>
            if current == recorded {
              (false, "fresh")
            } else {
              (
                true,
                "knowledge_layer_stale_ignored_proceeding_on_compiler_facts:manifest_digest_mismatch",
              )
            }
        }
      }
  }
}

///|
/// Gap 51: Resolve the keyed HMAC-SHA256 secret used to authenticate expansion handles.
/// Prefers `explicit_key`, then `SELUNE_HANDLE_HMAC_KEY`, then `<repo>/.agentic/keys/handle_hmac.key`
/// (stored outside `.agentic/packs/` so tampering with `.agentic/packs/` cannot forge valid MACs).
pub fn resolve_handle_hmac_key(
  repo : String?,
  explicit_key? : String? = None,
) -> Bytes {
  resolve_handle_hmac_key_mode(repo, explicit_key~, read_only=false)
}

///|
fn resolve_handle_hmac_key_mode(
  repo : String?,
  explicit_key? : String? = None,
  read_only? : Bool = false,
) -> Bytes {
  match explicit_key {
    Some(k) => {
      let tk = k.trim().to_owned()
      if !tk.is_empty() {
        return @utf8.encode(tk)
      }
    }
    None => ()
  }
  let env_key = get_env_or("SELUNE_HANDLE_HMAC_KEY", "").trim().to_owned()
  if !env_key.is_empty() {
    return @utf8.encode(env_key)
  }
  match repo {
    Some(r) =>
      if !r.is_empty() {
        let key_file = if read_only {
          path_join(r, ".agentic/keys/handle_hmac.key")
        } else {
          let adir = ensure_agentic_dir(r)
          let keys_dir = path_join(adir, "keys")
          ignore(mkdir_p(keys_dir))
          path_join(keys_dir, "handle_hmac.key")
        }
        if is_file_follow(key_file) {
          match read_file_str(key_file) {
            Ok(s) => {
              let trimmed = s.trim().to_owned()
              if !trimmed.is_empty() {
                return @utf8.encode(trimmed)
              }
            }
            Err(_) => ()
          }
        }
        if read_only {
          return @utf8.encode("selune-local-handle-mac/v1")
        }
        let generated = sha256_str_hex(
          "selune-handle-hmac-key/v1|" +
          realpath_or(r) +
          "|" +
          now_ns().to_string() +
          "|" +
          get_pid().to_string(),
        )
        ignore(write_file_str_atomic(key_file, generated + "\n"))
        return @utf8.encode(generated)
      }
    None => ()
  }
  @utf8.encode("selune-local-handle-mac/v1")
}

///|
/// Gap 51: Keyed HMAC-SHA256 authentication tag (`hmac-sha256:<hex>`) over a pack-bound
/// expansion backing entry.
pub fn compute_expansion_handle_mac(
  key : Bytes,
  bound_pack_id : String,
  handle : String,
  section : String,
  target : String,
  revision : String,
  origin_file : String,
  disclosure_policy : String,
  payload_digest : String,
) -> String {
  let msg = "selune-expansion-handle-mac/v1|\{bound_pack_id}|\{handle}|\{section}|\{target}|\{revision}|\{origin_file}|\{disclosure_policy}|\{payload_digest}"
  "hmac-sha256:" +
  @crypto.bytes_to_hex_string(hmac_sha256_bytes_cli(key, @utf8.encode(msg)))
}

///|
/// Deterministic token estimate (~4 UTF-8 bytes per token) across ALL fields & metadata (P1-10).
pub fn estimate_pack_tokens(j : Json) -> Int {
  let n = @utf8.encode(canonical_json(j)).length()
  let est = (n + 3) / 4
  if est < 1 { 1 } else { est }
}

///|
/// Canonical SHA-256 digest binding expansion payload, origin, revision, and disclosure policy (P0-14).
pub fn compute_expansion_payload_digest(
  section : String,
  target : String,
  revision : String,
  origin_file : String,
  entry : Json,
  flags : Array[Json],
) -> String {
  let payload_core = jobj([
    ("disclosure_policy", jstr(disclosure_policy_version)),
    ("entry", entry),
    ("flags", jarr(flags)),
    ("origin_file", jstr(origin_file)),
    ("revision", jstr(revision)),
    ("section", jstr(section)),
    ("target", jstr(target)),
  ])
  "sha256:" + sha256_str_hex(canonical_json(payload_core))
}

///|
fn build_pack_core_json(
  revision : String,
  tc_digest : String,
  task_target : String,
  task_summary : String,
  shared_prefix : Array[Json],
  authoritative : Array[Json],
  dependencies : Array[Json],
  dependents : Array[Json],
  tests : Array[Json],
  obligations : Array[Json],
  knowledge : Array[Json],
  excluded : Array[Json],
  unsupported : Array[Json],
  flagged : Array[Json],
  expansion_handles : Array[Json],
  max_depth : Int,
  max_entities : Int,
  token_budget : Int,
  estimated_tokens : Int,
) -> Json {
  jobj([
    ("schema", jstr("moonbit-context-pack/1")),
    ("revision", jstr(revision)),
    ("toolchain_digest", jstr(tc_digest)),
    (
      "task",
      jobj([
        ("kind", jstr("agent_task")),
        ("target", jstr(task_target)),
        ("summary", jstr(task_summary)),
      ]),
    ),
    ("shared_prefix", jarr(shared_prefix)),
    ("authoritative", jarr(authoritative)),
    ("dependencies", jarr(dependencies)),
    ("dependents", jarr(dependents)),
    ("tests", jarr(tests)),
    ("obligations", jarr(obligations)),
    ("knowledge", jarr(knowledge)),
    ("excluded", jarr(excluded)),
    ("unsupported", jarr(unsupported)),
    ("flagged", jarr(flagged)),
    ("expansion_handles", jarr(expansion_handles)),
    (
      "limits",
      jobj([
        ("max_depth", jint(max_depth)),
        ("max_entities", jint(max_entities)),
        ("token_budget", jint(token_budget)),
        ("estimated_tokens", jint(estimated_tokens)),
      ]),
    ),
  ])
}

///|
fn estimate_full_envelope_tokens(pack_core : Json, token_budget : Int) -> Int {
  let lim = match jget_obj(pack_core, "limits") {
    Some(m) => {
      let c : Map[String, Json] = Map([])
      m.each((k, v) => c[k] = v)
      c["estimated_tokens"] = jint(if token_budget < 0 { 0 } else { token_budget })
      Json::object(c)
    }
    None => jobj([("estimated_tokens", jint(token_budget))])
  }
  let probe_m : Map[String, Json] = Map([])
  match pack_core {
    Object(m) => m.each((k, v) => probe_m[k] = v)
    _ => ()
  }
  probe_m["limits"] = lim
  probe_m["pack_id"] = jstr(
    "ctx:sha256:0000000000000000000000000000000000000000000000000000000000000000",
  )
  estimate_pack_tokens(Json::object(probe_m))
}

///|
fn finalize_pack_with_budget(
  pack_map : Map[String, Json],
  token_budget : Int,
  min_envelope_tokens : Int,
  trim_order : Array[String],
) -> Result[(Json, String), String] {
  fn cur_est() -> Int {
    estimate_full_envelope_tokens(Json::object(pack_map), token_budget)
  }
  let mut est = cur_est()
  for trim_key in trim_order {
    while est > token_budget {
      match pack_map.get(trim_key) {
        Some(Array(arr)) =>
          if arr.is_empty() {
            break
          } else {
            ignore(arr.pop())
            est = cur_est()
          }
        _ => break
      }
    }
  }
  if est > token_budget {
    match pack_map.get("excluded") {
      Some(Array(arr)) =>
        if arr.length() > 1 {
          let mut has_held = false
          for e in arr {
            if jget_str_or(e, "reason", "") == "held_out_test_isolation" {
              has_held = true
              break
            }
          }
          pack_map["excluded"] = if has_held {
            jarr([
              jobj([
                ("target", jstr("held_out_tests/")),
                ("reason", jstr("held_out_test_isolation")),
              ]),
            ])
          } else {
            jarr([])
          }
          est = cur_est()
        }
      _ => ()
    }
  }
  if est > token_budget {
    pack_map["excluded"] = jarr([])
    est = cur_est()
  }

  fn set_est_and_wrap(e_val : Int) -> (Json, String) {
    let lim_m : Map[String, Json] = Map([])
    match pack_map.get("limits") {
      Some(Object(m)) => m.each((k, v) => lim_m[k] = v)
      _ => ()
    }
    lim_m["estimated_tokens"] = jint(e_val)
    pack_map["limits"] = Json::object(lim_m)
    let core_json = Json::object(pack_map)
    let dig = sha256_str_hex(canonical_json(core_json))
    let pid = "ctx:sha256:" + dig
    // Verified proof-kernel check on ctx:sha256: ID prefix & digest length!
    ignore(@cproofs.id_prefix_invariant(5, 11, dig.length(), pid.length()))
    let out_m : Map[String, Json] = Map([])
    pack_map.each((k, v) => out_m[k] = v)
    out_m["pack_id"] = jstr(pid)
    (Json::object(out_m), pid)
  }

  let (pack1, pid1) = set_est_and_wrap(est)
  let actual1 = estimate_pack_tokens(pack1)
  let (pack_final, pid_final, actual_final) = if actual1 != est {
    let (p2, id2) = set_est_and_wrap(actual1)
    (p2, id2, estimate_pack_tokens(p2))
  } else {
    (pack1, pid1, actual1)
  }
  if !@cproofs.token_budget_admissible(
      min_envelope_tokens,
      actual_final,
      token_budget,
    ) ||
    actual_final > token_budget {
    return Err("token_budget_below_minimum:\{token_budget}<\{actual_final}")
  }
  Ok((pack_final, pid_final))
}

///|
fn json_arr_contains_canonical(arr : Array[Json], item : Json) -> Bool {
  let target = canonical_json(item)
  for existing in arr {
    if canonical_json(existing) == target {
      return true
    }
  }
  false
}

///|
pub fn cmd_context_build(
  repo : String,
  task : String,
  revision : String?,
  target_opt : String?,
  max_depth_in : Int,
  max_entities_in : Int,
  token_budget : Int,
  include_knowledge : Bool,
  knowledge_dir_opt : String?,
  knowledge_stale : Bool,
  module_filter? : String? = None,
) -> Result[Json, String] {
  cmd_context_build_mode(
    repo,
    task,
    revision,
    target_opt,
    max_depth_in,
    max_entities_in,
    token_budget,
    include_knowledge,
    knowledge_dir_opt,
    knowledge_stale,
    module_filter~,
    read_only=false,
  )
}

///|
fn cmd_context_build_mode(
  repo : String,
  task : String,
  revision : String?,
  target_opt : String?,
  max_depth_in : Int,
  max_entities_in : Int,
  token_budget : Int,
  include_knowledge : Bool,
  knowledge_dir_opt : String?,
  knowledge_stale : Bool,
  module_filter? : String? = None,
  read_only? : Bool = false,
) -> Result[Json, String] {
  let adir = if read_only {
    path_join(repo, ".agentic")
  } else {
    ensure_agentic_dir(repo)
  }
  let snap = match
    load_or_publish_snapshot_mode(repo, revision~, module_filter~, read_only~) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  if token_budget < 1 {
    return Err("token_budget_below_minimum:\{token_budget}<1")
  }
  let max_entities = if max_entities_in < 1 { 1 } else { max_entities_in }
  let max_depth = if max_depth_in < 0 { 0 } else { max_depth_in }
  let snap_rev = jget_str_or(snap, "revision", "")
  let snap_tc = jget_str_or(snap, "toolchain_digest", "")
  let all_defs = jget_arr(snap, "definitions")

  // Identify target symbol(s)
  let target_raw : Array[String] = []
  match target_opt {
    Some(t) => target_raw.push(resolve_def_id(snap, t))
    None => {
      let task_lo = ascii_lower(task)
      for d in all_defs {
        let pkg = jget_str_or(d, "package", "")
        let name = jget_str_or(d, "name", "")
        let leaf = jget_str_or(d, "pkg_leaf", path_basename(pkg))
        let lid = jget_str_or(d, "logical_id", "")
        if task_lo.contains(ascii_lower("\{pkg}.\{name}")) ||
          task_lo.contains(ascii_lower("\{leaf}.\{name}")) ||
          task_lo.contains(ascii_lower(lid)) {
          target_raw.push(lid)
        }
      }
      if target_raw.is_empty() {
        for d in all_defs {
          let name = jget_str_or(d, "name", "")
          if name.length() >= 4 && task_lo.contains(ascii_lower(name)) {
            target_raw.push(jget_str_or(d, "logical_id", ""))
          }
        }
      }
      if target_raw.is_empty() && !all_defs.is_empty() {
        target_raw.push(jget_str_or(all_defs[0], "logical_id", ""))
      }
    }
  }
  let target_ids = dedup_sorted(target_raw)
  let defs_by_id : Map[String, Json] = Map([])
  for d in all_defs {
    defs_by_id[jget_str_or(d, "logical_id", "")] = d
  }

  let shared_prefix : Array[Json] = []
  let authoritative : Array[Json] = []
  let dependencies : Array[Json] = []
  let dependents : Array[Json] = []
  let tests : Array[Json] = []
  let obligations : Array[Json] = []
  let knowledge : Array[Json] = []
  let excluded : Array[Json] = []
  let unsupported : Array[Json] = []
  let flagged : Array[Json] = []
  let expansion_handles : Array[Json] = []
  let backing_store : Map[String, Json] = Map([])

  let task_target = if target_ids.is_empty() { "workspace" } else { target_ids[0] }
  let pack_core_init = build_pack_core_json(
    snap_rev,
    snap_tc,
    task_target,
    substr(task, 0, 1024),
    shared_prefix,
    authoritative,
    dependencies,
    dependents,
    tests,
    obligations,
    knowledge,
    excluded,
    unsupported,
    flagged,
    expansion_handles,
    max_depth,
    max_entities,
    token_budget,
    0,
  )
  let pack_map : Map[String, Json] = Map([])
  match pack_core_init {
    Object(m) => m.each((k, v) => pack_map[k] = v)
    _ => ()
  }
  let min_envelope_tokens = estimate_full_envelope_tokens(
    Json::object(pack_map),
    token_budget,
  )
  if token_budget < min_envelope_tokens {
    return Err("token_budget_below_minimum:\{token_budget}<\{min_envelope_tokens}")
  }

  fn get_arr_ref(key : String) -> Array[Json] {
    match pack_map.get(key) {
      Some(Array(a)) => a
      _ => []
    }
  }

  fn try_add_opt(list_key : String, item : Json, defer_handle : Json?) -> Bool {
    let arr = get_arr_ref(list_key)
    arr.push(item)
    let est = estimate_full_envelope_tokens(Json::object(pack_map), token_budget)
    if est <= token_budget {
      let lim_m : Map[String, Json] = Map([])
      match pack_map.get("limits") {
        Some(Object(m)) => m.each((k, v) => lim_m[k] = v)
        _ => ()
      }
      lim_m["estimated_tokens"] = jint(est)
      pack_map["limits"] = Json::object(lim_m)
      return true
    }
    ignore(arr.pop())
    match defer_handle {
      Some(dh) => {
        let eh = get_arr_ref("expansion_handles")
        eh.push(dh)
        if estimate_full_envelope_tokens(Json::object(pack_map), token_budget) >
          token_budget {
          ignore(eh.pop())
        } else {
          let ex = get_arr_ref("excluded")
          ex.push(
            jobj([
              ("target", jstr(jget_str_or(dh, "target", ""))),
              ("reason", jstr("token_budget_exceeded")),
              ("expansion_handle", jstr(jget_str_or(dh, "handle", ""))),
            ]),
          )
          if estimate_full_envelope_tokens(Json::object(pack_map), token_budget) >
            token_budget {
            ignore(ex.pop())
          }
        }
      }
      None => ()
    }
    false
  }

  fn try_add(list_key : String, item : Json) -> Bool {
    try_add_opt(list_key, item, None)
  }

  fn register_expansion(
    handle_kind : String,
    section : String,
    target_id : String,
    origin_file : String,
    entry_with_body : Json,
    entry_flags : Array[Json],
    san_body : String,
  ) -> Json {
    let payload_digest = compute_expansion_payload_digest(
      section,
      target_id,
      snap_rev,
      origin_file,
      entry_with_body,
      entry_flags,
    )
    let h_id = "exp:\{handle_kind}:\{substr(payload_digest, 7, 31)}"
    backing_store[h_id] = jobj([
      ("handle", jstr(h_id)),
      ("kind", jstr(handle_kind)),
      ("section", jstr(section)),
      ("target", jstr(target_id)),
      ("revision", jstr(snap_rev)),
      ("origin_file", jstr(origin_file)),
      ("disclosure_policy", jstr(disclosure_policy_version)),
      ("entry", entry_with_body),
      ("flags", jarr(entry_flags)),
      ("payload_digest", jstr(payload_digest)),
    ])
    jobj([
      ("handle", jstr(h_id)),
      ("kind", jstr(handle_kind)),
      ("target", jstr(target_id)),
      ("estimated_tokens", jint(estimate_pack_tokens(jstr(san_body)))),
    ])
  }

  // Held-out tests MUST ALWAYS be excluded
  let held_dir = path_join(repo, "held_out_tests")
  if is_dir_follow(held_dir) {
    let h_entries : Array[(String, String, Int)] = []
    walk_tree_no_follow(held_dir, [], h_entries)
    let held_files : Array[String] = []
    for item in h_entries {
      if item.2 == 1 {
        match path_relative_to(item.0, repo) {
          Some(rel) => held_files.push(rel)
          None => ()
        }
      }
    }
    sort_strings_lex(held_files)
    if !held_files.is_empty() {
      let mut added_all = true
      for rel_hf in held_files {
        if !try_add(
            "excluded",
            jobj([
              ("target", jstr(rel_hf)),
              ("reason", jstr("held_out_test_isolation")),
            ]),
          ) {
          added_all = false
          break
        }
      }
      if !added_all {
        let kept : Array[Json] = []
        for e in get_arr_ref("excluded") {
          if jget_str_or(e, "reason", "") != "held_out_test_isolation" {
            kept.push(e)
          }
        }
        pack_map["excluded"] = jarr(kept)
        ignore(
          try_add(
            "excluded",
            jobj([
              ("target", jstr("held_out_tests/")),
              ("reason", jstr("held_out_test_isolation")),
            ]),
          ),
        )
      }
    }
  }

  // Stage 0: Shared prefix
  ignore(
    try_add(
      "shared_prefix",
      jobj([
        ("kind", jstr("toolchain")),
        ("digest", jstr(snap_tc)),
        ("content", jstr("toolchain=\{snap_tc} revision=\{snap_rev}")),
      ]),
    ),
  )

  let initial_target_pkgs : Map[String, Bool] = Map([])
  for tid in target_ids {
    match defs_by_id.get(tid) {
      Some(d) => initial_target_pkgs[jget_str_or(d, "package", "")] = true
      None => ()
    }
  }

  let sorted_defs : Array[(String, Json)] = []
  for d in all_defs {
    sorted_defs.push((jget_str_or(d, "logical_id", ""), d))
  }
  sorted_defs.sort_by((a, b) => lex_compare(a.0, b.0))

  let pkg_groups : Map[String, Array[String]] = Map([])
  for pair in sorted_defs {
    let d = pair.1
    if jget_str_or(d, "provenance", "") == "compiler_resolved" {
      let pk = jget_str_or(d, "package", "")
      let arr = match pkg_groups.get(pk) {
        Some(a) => a
        None => {
          let a : Array[String] = []
          pkg_groups[pk] = a
          a
        }
      }
      let d_lid_s = jget_str_or(d, "logical_id", "")
      let d_sig_s = jget_str_or(d, "signature", "")
      arr.push("\{d_lid_s}: \{d_sig_s}")
    }
  }
  let all_pkg_group_keys : Array[String] = []
  pkg_groups.each((k, _v) => all_pkg_group_keys.push(k))
  sort_strings_lex(all_pkg_group_keys)

  for pkg_k in all_pkg_group_keys {
    if initial_target_pkgs.get(pkg_k) is Some(true) {
      let summary_text = join_strings(pkg_groups.get(pkg_k).unwrap_or([]), "\n")
      let (san_iface, iface_flags) = sanitize_untrusted_text(
        summary_text,
        "pkg:\{pkg_k}:mbti",
        treat_as_channel=Some("mbti_interface"),
      )
      for fl in iface_flags {
        ignore(try_add("flagged", fl))
      }
      ignore(
        try_add(
          "shared_prefix",
          jobj([
            ("kind", jstr("package_interface:\{pkg_k}")),
            ("digest", jstr("if:sha256:" + sha256_str_hex(san_iface))),
            ("content", jstr(substr(san_iface, 0, 4096))),
          ]),
        ),
      )
    }
  }

  // Scan ALL definitions' doc comments for prompt injections/secrets
  for pair in sorted_defs {
    let d = pair.1
    let doc = jget_str_or(d, "doc_comment", "")
    if !doc.is_empty() {
      let (_clean, doc_flags) = sanitize_untrusted_text(
        doc,
        jget_str_or(d, "logical_id", ""),
        treat_as_channel=Some("doc_comment"),
      )
      for fl in doc_flags {
        ignore(try_add("flagged", fl))
      }
    }
  }

  // Stage 1 & 2: Target definitions, dependencies & dependents (with real shortest-path hop depth — QG3)
  let target_pkgs : Map[String, Bool] = Map([])
  let relevant_ids : Map[String, Bool] = Map([])
  let mut entity_budget_used = 0
  let dep_best : Map[String, (Int, Json)] = Map([])
  let cal_best : Map[String, (Int, Json)] = Map([])

  for tid in target_ids {
    if entity_budget_used >= max_entities {
      break
    }
    let d = match defs_by_id.get(tid) {
      Some(v) => v
      None => continue
    }
    let d_file = jget_str_or(d, "file", "")
    if is_held_out_path(d_file) {
      ignore(
        try_add(
          "excluded",
          jobj([
            ("target", jstr(d_file)),
            ("reason", jstr("held_out_test_isolation")),
          ]),
        ),
      )
      continue
    }
    let d_pkg = jget_str_or(d, "package", "")
    target_pkgs[d_pkg] = true
    let d_lid = jget_str_or(d, "logical_id", "")
    if !d_lid.is_empty() {
      relevant_ids[d_lid] = true
    }
    let (san_body, body_flags) = sanitize_untrusted_text(
      jget_str_or(d, "body", ""),
      d_lid,
      treat_as_channel=Some("source_body"),
    )
    for fl in body_flags {
      ignore(try_add("flagged", fl))
    }
    let (san_sig, sig_flags) = sanitize_untrusted_text(
      jget_str_or(d, "signature", ""),
      d_lid + ":signature",
      treat_as_channel=Some("source_signature"),
    )
    for fl in sig_flags {
      ignore(try_add("flagged", fl))
    }
    let entry_fields : Array[(String, Json)] = [
      ("definition", jstr(d_lid)),
      ("signature", jstr(substr(san_sig, 0, 8192))),
      ("interface_digest", jstr(jget_str_or(d, "interface_digest", ""))),
      ("body_digest", jstr(jget_str_or(d, "body_digest", ""))),
      ("file_path", jstr(d_file)),
      ("provenance", jstr(jget_str_or(d, "provenance", "parser_extracted"))),
      ("depth", jint(0)),
    ]
    let entry = jobj(entry_fields)
    let with_body_fields = entry_fields.copy()
    with_body_fields.push(("body", jstr(substr(san_body, 0, 65536))))
    let h_meta = register_expansion(
      "body",
      "authoritative",
      d_lid,
      d_file,
      jobj(with_body_fields),
      body_flags,
      san_body,
    )
    if try_add_opt("authoritative", entry, Some(h_meta)) {
      entity_budget_used = entity_budget_used + 1
      ignore(try_add("expansion_handles", h_meta))
    }

    let (d_out, _) = match
      sqlite_graph_traverse_mode(repo, snap_rev, tid, "out", max_depth, read_only) {
      Ok(pair) => pair
      Err(_) => traverse_graph(snap, tid, "out", max_depth)
    }
    let (d_in, _) = match
      sqlite_graph_traverse_mode(repo, snap_rev, tid, "in", max_depth, read_only) {
      Ok(pair) => pair
      Err(_) => traverse_graph(snap, tid, "in", max_depth)
    }

    for item in d_out {
      let ilid = jget_str_or(item, "logical_id", "")
      if ilid.is_empty() {
        continue
      }
      let ifile = jget_str_or(item, "file", "")
      if is_held_out_path(ifile) {
        continue
      }
      relevant_ids[ilid] = true
      let raw_hop = jget_int(item, "depth").unwrap_or(1)
      let hop = if raw_hop < 1 { 1 } else { raw_hop }
      match dep_best.get(ilid) {
        Some((prev_hop, _)) => if hop < prev_hop { dep_best[ilid] = (hop, item) }
        None => dep_best[ilid] = (hop, item)
      }
    }

    for item in d_in {
      let ilid = jget_str_or(item, "logical_id", "")
      if ilid.is_empty() {
        continue
      }
      let ifile = jget_str_or(item, "file", "")
      if is_held_out_path(ifile) {
        continue
      }
      relevant_ids[ilid] = true
      target_pkgs[jget_str_or(item, "package", "")] = true
      let raw_hop = jget_int(item, "depth").unwrap_or(1)
      let hop = if raw_hop < 1 { 1 } else { raw_hop }
      match cal_best.get(ilid) {
        Some((prev_hop, _)) => if hop < prev_hop { cal_best[ilid] = (hop, item) }
        None => cal_best[ilid] = (hop, item)
      }
    }
  }

  let dep_list : Array[(String, Int, Json)] = []
  dep_best.each((ilid, pair) => dep_list.push((ilid, pair.0, pair.1)))
  dep_list.sort_by((a, b) => {
    let c = a.1.compare(b.1)
    if c != 0 { c } else { lex_compare(a.0, b.0) }
  })
  for entry_dep in dep_list {
    if entity_budget_used >= max_entities {
      break
    }
    let (ilid, hop, item) = entry_dep
    let ifile = jget_str_or(item, "file", "")
    let full_d = defs_by_id.get(ilid).unwrap_or(item)
    let (san_dep, dep_flags) = sanitize_untrusted_text(
      jget_str_or(full_d, "body", ""),
      ilid,
      treat_as_channel=Some("source_body"),
    )
    for fl in dep_flags {
      ignore(try_add("flagged", fl))
    }
    let (san_dep_sig, dep_sig_flags) = sanitize_untrusted_text(
      jget_str_or(item, "signature", ""),
      ilid + ":signature",
      treat_as_channel=Some("source_signature"),
    )
    for fl in dep_sig_flags {
      ignore(try_add("flagged", fl))
    }
    let dep_fields : Array[(String, Json)] = [
      ("definition", jstr(ilid)),
      ("signature", jstr(substr(san_dep_sig, 0, 8192))),
      ("interface_digest", jstr(jget_str_or(item, "interface_digest", ""))),
      ("body_digest", jstr(jget_str_or(item, "body_digest", ""))),
      ("file_path", jstr(ifile)),
      ("provenance", jstr(jget_str_or(item, "provenance", "parser_extracted"))),
      ("depth", jint(hop)),
    ]
    let dep_entry = jobj(dep_fields)
    let dep_with_body = dep_fields.copy()
    dep_with_body.push(("body", jstr(substr(san_dep, 0, 65536))))
    let dh_meta = register_expansion(
      "dependencies",
      "dependencies",
      ilid,
      ifile,
      jobj(dep_with_body),
      dep_flags,
      san_dep,
    )
    if try_add_opt("dependencies", dep_entry, Some(dh_meta)) {
      entity_budget_used = entity_budget_used + 1
      ignore(try_add("expansion_handles", dh_meta))
    }
  }

  let cal_list : Array[(String, Int, Json)] = []
  cal_best.each((ilid, pair) => cal_list.push((ilid, pair.0, pair.1)))
  cal_list.sort_by((a, b) => {
    let c = a.1.compare(b.1)
    if c != 0 { c } else { lex_compare(a.0, b.0) }
  })
  for entry_cal in cal_list {
    if entity_budget_used >= max_entities {
      break
    }
    let (ilid, hop, item) = entry_cal
    let ifile = jget_str_or(item, "file", "")
    let full_d = defs_by_id.get(ilid).unwrap_or(item)
    let (san_cal, cal_flags) = sanitize_untrusted_text(
      jget_str_or(full_d, "body", ""),
      ilid,
      treat_as_channel=Some("source_body"),
    )
    for fl in cal_flags {
      ignore(try_add("flagged", fl))
    }
    let (san_cal_sig, cal_sig_flags) = sanitize_untrusted_text(
      jget_str_or(item, "signature", ""),
      ilid + ":signature",
      treat_as_channel=Some("source_signature"),
    )
    for fl in cal_sig_flags {
      ignore(try_add("flagged", fl))
    }
    let cal_fields : Array[(String, Json)] = [
      ("definition", jstr(ilid)),
      ("signature", jstr(substr(san_cal_sig, 0, 8192))),
      ("interface_digest", jstr(jget_str_or(item, "interface_digest", ""))),
      ("body_digest", jstr(jget_str_or(item, "body_digest", ""))),
      ("file_path", jstr(ifile)),
      ("provenance", jstr(jget_str_or(item, "provenance", "parser_extracted"))),
      ("depth", jint(hop)),
    ]
    let cal_entry = jobj(cal_fields)
    let cal_with_body = cal_fields.copy()
    cal_with_body.push(("body", jstr(substr(san_cal, 0, 65536))))
    let ch_meta = register_expansion(
      "dependents",
      "dependents",
      ilid,
      ifile,
      jobj(cal_with_body),
      cal_flags,
      san_cal,
    )
    if try_add_opt("dependents", cal_entry, Some(ch_meta)) {
      entity_budget_used = entity_budget_used + 1
      ignore(try_add("expansion_handles", ch_meta))
    }
  }

  // Stage 3: Non-held-out tests (filtered by `covers` intersecting target closure — QG4) & obligations
  let tspecs = jget_arr(snap, "tests_and_specs")
  let mut fallback_maps_ready = false
  let fb_def_lid_by_pkg_name : Map[String, String] = Map([])
  let fb_leaf_to_pkg_key : Map[String, String] = Map([])
  let fb_pkg_method_lids : Map[String, Array[(String, String)]] = Map([])
  let fb_test_file_helpers : Map[String, Map[String, String]] = Map([])

  for idx_t = 0; idx_t < tspecs.length(); idx_t = idx_t + 1 {
    let t = tspecs[idx_t]
    let tf = jget_str_or(t, "file", "")
    let tp = jget_str_or(t, "package", "")
    if is_held_out_path(tf) {
      continue
    }
    if jget_str_or(t, "kind", "") == "spec" {
      if !target_pkgs.is_empty() && target_pkgs.get(tp) is None {
        continue
      }
      let body = jget_str_or(t, "body", "")
      ignore(
        try_add(
          "obligations",
          jobj([
            ("obligation_id", jstr("ob:\{tp}:spec:\{idx_t}")),
            ("kind", jstr("mbtp_predicate")),
            ("specification_digest", jstr("spec:sha256:" + sha256_str_hex(body))),
            ("protected", jbool(true)),
          ]),
        ),
      )
    } else {
      if !relevant_ids.is_empty() {
        let covers_opt : Array[String]? = match jget(t, "covers") {
          Some(Array(_)) => Some(jget_str_arr(t, "covers"))
          _ => {
            let tbody = jget_str_or(t, "body", "")
            if tbody.trim().is_empty() {
              None
            } else {
              if !fallback_maps_ready {
                for d in all_defs {
                  let dpk = jget_str_or(d, "package", "")
                  let dleaf = jget_str_or(d, "pkg_leaf", path_basename(dpk))
                  let dname = jget_str_or(d, "name", "")
                  let dlid = jget_str_or(d, "logical_id", "")
                  if !dleaf.is_empty() && !dpk.is_empty() {
                    fb_leaf_to_pkg_key[dleaf] = dpk
                  }
                  if !dpk.is_empty() && !dname.is_empty() && !dlid.is_empty() {
                    fb_def_lid_by_pkg_name["\{dpk}\u0000\{dname}"] = dlid
                    if dname.contains("::") {
                      let arr = match fb_pkg_method_lids.get(dpk) {
                        Some(a) => a
                        None => {
                          let a : Array[(String, String)] = []
                          fb_pkg_method_lids[dpk] = a
                          a
                        }
                      }
                      arr.push((dname, dlid))
                    }
                  }
                }
                fallback_maps_ready = true
              }
              let helpers = match fb_test_file_helpers.get(tf) {
                Some(h) => h
                None => {
                  let h = if tf.is_empty() {
                    Map([])
                  } else {
                    match read_file_str(path_join(repo, tf)) {
                      Ok(src_txt) => extract_test_file_helpers(src_txt)
                      Err(_) => Map([])
                    }
                  }
                  fb_test_file_helpers[tf] = h
                  h
                }
              }
              let tleaf = jget_str_or(t, "pkg_leaf", path_basename(tp))
              let expanded = expand_test_body_with_helpers(tbody, helpers)
              Some(
                compute_test_covers_from_maps(
                  tp,
                  tleaf,
                  expanded,
                  Map([]),
                  fb_leaf_to_pkg_key,
                  fb_def_lid_by_pkg_name,
                  fb_pkg_method_lids,
                ),
              )
            }
          }
        }
        match covers_opt {
          Some(covers) => {
            let mut hits_closure = false
            for cid in covers {
              if relevant_ids.get(cid) is Some(true) {
                hits_closure = true
                break
              }
            }
            if !hits_closure {
              continue
            }
          }
          None =>
            if !target_pkgs.is_empty() && target_pkgs.get(tp) is None {
              continue
            }
        }
      }
      let tname = jget_str_or(t, "name", "")
      let tline = jget_int(t, "line").unwrap_or(1)
      ignore(
        try_add(
          "tests",
          jobj([
            ("test_id", jstr("test:\{tp}:\{tname}")),
            ("file_path", jstr(tf)),
            ("summary", jstr(substr("\{tname} (\{tf}:\{tline})", 0, 2048))),
            ("protected", jbool(true)),
          ]),
        ),
      )
    }
  }

  // Stage 3b: Automatic SIM memory inclusion when `llm-wiki/SIM.md` exists (Gap S16)
  let mut sim_md_included = false
  let sim_md_path = path_join(repo, "llm-wiki/SIM.md")
  if is_file_follow(sim_md_path) {
    match read_file_str(sim_md_path) {
      Ok(sim_raw) =>
        if !sim_raw.trim().is_empty() {
          let (san_sim, sim_flags) = sanitize_untrusted_text(
            sim_raw,
            "llm-wiki/SIM.md",
            treat_as_channel=Some("sim_memory"),
          )
          for fl in sim_flags {
            if !json_arr_contains_canonical(get_arr_ref("flagged"), fl) {
              ignore(try_add("flagged", fl))
            }
          }
          if try_add(
              "knowledge",
              jobj([
                ("source_hash", jstr("doc:sha256:" + sha256_str_hex(sim_raw))),
                ("path", jstr("llm-wiki/SIM.md")),
                ("provenance", jstr("human_asserted")),
                ("untrusted", jbool(true)),
                ("content", jstr(substr(san_sim, 0, 16384))),
              ]),
            ) {
            sim_md_included = true
          }
        }
      Err(_) => ()
    }
  }

  // Stage 3c: Library adapter bindings from `.selune/adapter-config.json` (Gap AD9)
  // Offline deterministic: reads pinned local/cached docs (inside repo, non-held-out) or emits
  // structured pinned-channel advisory summaries, always fenced with `library_adapter_doc` + provenance.
  let adapter_cfg_path = path_join(repo, ".selune/adapter-config.json")
  if is_file_follow(adapter_cfg_path) {
    match read_json_file(adapter_cfg_path) {
      Ok(cfg_json) => {
        let repo_real = realpath_or(repo)
        let libs_arr = jget_arr(cfg_json, "libraries")
        for lib_j in libs_arr {
          let adapter_id = jget_str_or(lib_j, "adapter_id", "")
          let lib_name = jget_str_or(lib_j, "library", adapter_id)
          if adapter_id.is_empty() && lib_name.is_empty() {
            continue
          }
          // Enforce library adapter trust boundary: never authoritative commit gate, filter required
          if jget_bool(lib_j, "authoritative_commit_gate").unwrap_or(false) ||
            !jget_bool(lib_j, "prompt_injection_filter").unwrap_or(true) {
            ignore(
              try_add(
                "excluded",
                jobj([
                  ("target", jstr(".selune/adapter-config.json#" + adapter_id)),
                  ("reason", jstr("library_adapter_trust_boundary_violation")),
                ]),
              ),
            )
            continue
          }
          let ver_pin = jget_str_or(lib_j, "library_version_pin", "unpinned")
          let src_kind = jget_str_or(lib_j, "source_kind", "unknown")
          let lib_digest = jget_str_or(lib_j, "digest", "")
          let manifest_ref = jget_str_or(lib_j, "manifest_ref", "")
          let raw_prov = jget_str_or(lib_j, "provenance", "human_asserted")
          let schema_prov = if raw_prov == "llm_inferred" {
            "llm_inferred"
          } else {
            "human_asserted"
          }

          // Optional manifest resolution for retrieval channels (strictly safe relative paths)
          let mut manifest_opt : Json? = None
          if !manifest_ref.is_empty() &&
            !manifest_ref.has_prefix("/") &&
            !manifest_ref.contains("..") {
            let repo_m = path_join(repo, manifest_ref)
            if is_file_follow(repo_m) {
              match read_json_file(repo_m) {
                Ok(mj) => manifest_opt = Some(mj)
                Err(_) => ()
              }
            } else {
              let plat_m = path_join(discover_platform_root(), manifest_ref)
              if is_file_follow(plat_m) {
                match read_json_file(plat_m) {
                  Ok(mj) => manifest_opt = Some(mj)
                  Err(_) => ()
                }
              }
            }
          }

          // Collect channel locators from inline binding and/or pinned manifest
          let channels : Array[(String, String, Bool)] = []
          match jget_str(lib_j, "local_doc") {
            Some(ld) if !ld.is_empty() => channels.push(("local_doc", ld, true))
            _ => ()
          }
          match jget_str(lib_j, "docs_url") {
            Some(du) if !du.is_empty() => channels.push(("docs_url", du, false))
            _ => ()
          }
          for ch in jget_arr(lib_j, "channels") {
            let ck = jget_str_or(ch, "kind", src_kind)
            let loc = jget_str_or(ch, "locator", "")
            let off = jget_bool(ch, "offline_capable").unwrap_or(false)
            if !loc.is_empty() {
              channels.push((ck, loc, off))
            }
          }
          match manifest_opt {
            Some(mj) =>
              match jget(mj, "retrieval") {
                Some(ret) =>
                  for ch in jget_arr(ret, "channels") {
                    let ck = jget_str_or(ch, "kind", src_kind)
                    let loc = jget_str_or(ch, "locator", "")
                    let off = jget_bool(ch, "offline_capable").unwrap_or(false)
                    if !loc.is_empty() {
                      channels.push((ck, loc, off))
                    }
                  }
                None => ()
              }
            None => ()
          }

          // Read any local offline-capable doc files safely confined inside `repo` (never held-out!)
          let local_snippets : Array[String] = []
          let channel_lines : Array[String] = []
          let mut has_local_doc = false
          for ch in channels {
            let (ck, loc, offline_cap) = ch
            channel_lines.push("- channel=\{ck} locator=\{loc} offline_capable=\{offline_cap}")
            if offline_cap && !loc.has_prefix("/") && !loc.contains("..") && !loc.contains("://") {
              let cand_abs = path_join(repo, loc)
              if is_file_follow(cand_abs) {
                let cand_real = realpath_or(cand_abs)
                match path_relative_to(cand_real, repo_real) {
                  Some(rel_p) if !is_held_out_path(rel_p) =>
                    match read_file_str(cand_abs) {
                      Ok(txt) if !txt.trim().is_empty() => {
                        has_local_doc = true
                        local_snippets.push("[\{rel_p}]\n" + substr(txt, 0, 1200))
                      }
                      _ => ()
                    }
                  _ => ()
                }
              } else if is_dir_follow(cand_abs) {
                let d_ents : Array[(String, String, Int)] = []
                walk_tree_no_follow(cand_abs, [".git", ".agentic", "_build"], d_ents)
                let doc_files : Array[String] = []
                for it in d_ents {
                  if it.2 == 1 &&
                    (it.0.has_suffix(".md") ||
                    it.0.has_suffix(".txt") ||
                    it.0.has_suffix(".mbti") ||
                    it.0.has_suffix(".d.ts")) {
                    doc_files.push(it.0)
                  }
                }
                sort_strings_lex(doc_files)
                let mut taken = 0
                for df in doc_files {
                  if taken >= 2 {
                    break
                  }
                  match path_relative_to(realpath_or(df), repo_real) {
                    Some(rel_p) if !is_held_out_path(rel_p) =>
                      match read_file_str(df) {
                        Ok(txt) if !txt.trim().is_empty() => {
                          has_local_doc = true
                          taken = taken + 1
                          local_snippets.push("[\{rel_p}]\n" + substr(txt, 0, 600))
                        }
                        _ => ()
                      }
                    _ => ()
                  }
                }
              }
            }
          }

          let binding_prov = if has_local_doc {
            "doc_extracted"
          } else {
            "advisory_library_binding"
          }
          let body_sb = StringBuilder()
          body_sb.write_string("library_adapter: \{adapter_id}\n")
          body_sb.write_string("library: \{lib_name}@\{ver_pin}\n")
          body_sb.write_string("source_kind: \{src_kind}\n")
          body_sb.write_string("binding_provenance: \{binding_prov}\n")
          if !lib_digest.is_empty() {
            body_sb.write_string("manifest_digest: \{lib_digest}\n")
          }
          if !manifest_ref.is_empty() {
            body_sb.write_string("manifest_ref: \{manifest_ref}\n")
          }
          if !channel_lines.is_empty() {
            body_sb.write_string("channels:\n")
            for cl in channel_lines {
              body_sb.write_string(cl + "\n")
            }
          }
          if !local_snippets.is_empty() {
            body_sb.write_string("docs:\n")
            for sn in local_snippets {
              body_sb.write_string(sn + "\n")
            }
          }
          let raw_lib_body = body_sb.to_string()
          let entry_path = ".selune/adapter-config.json#" +
            (if !adapter_id.is_empty() { adapter_id } else { lib_name })
          let (san_lib, lib_flags) = sanitize_untrusted_text(
            raw_lib_body,
            entry_path,
            treat_as_channel=Some("library_adapter_doc"),
          )
          for fl in lib_flags {
            if !json_arr_contains_canonical(get_arr_ref("flagged"), fl) {
              ignore(try_add("flagged", fl))
            }
          }
          let k_entry = jobj([
            ("source_hash", jstr("doc:sha256:" + sha256_str_hex(raw_lib_body))),
            ("path", jstr(substr(entry_path, 0, 1024))),
            ("provenance", jstr(schema_prov)),
            ("untrusted", jbool(true)),
            ("content", jstr(substr(san_lib, 0, 2400))),
          ])
          if !try_add("knowledge", k_entry) {
            ignore(
              try_add(
                "excluded",
                jobj([
                  ("target", jstr(substr(entry_path, 0, 512))),
                  ("reason", jstr("token_budget_exceeded")),
                ]),
              ),
            )
          }
        }
      }
      Err(_) => ()
    }
  }

  // Stage 4: Optional Markdown knowledge layer with automatic manifest digest check (Gap 43)
  let docs_dir = match knowledge_dir_opt {
    Some(kd) => kd
    None => path_join(repo, "docs")
  }
  let manifest_json = jget(snap, "manifest").unwrap_or(jobj([]))
  let (effective_knowledge_stale, stale_reason) = check_cli_knowledge_staleness(
    manifest_json,
    repo,
    docs_dir,
    knowledge_stale,
  )
  if effective_knowledge_stale {
    ignore(
      try_add(
        "unsupported",
        jobj([
          ("target", jstr("knowledge_layer")),
          ("reason", jstr(stale_reason)),
        ]),
      ),
    )
  } else if include_knowledge {
    if !is_dir_follow(docs_dir) {
      ignore(
        try_add(
          "unsupported",
          jobj([
            ("target", jstr(docs_dir)),
            (
              "reason",
              jstr(
                "knowledge_layer_unavailable_ignored_proceeding_on_compiler_facts",
              ),
            ),
          ]),
        ),
      )
    } else {
      let md_entries : Array[(String, String, Int)] = []
      walk_tree_no_follow(docs_dir, [".git", ".agentic", "_build"], md_entries)
      let md_files : Array[String] = []
      for item in md_entries {
        if item.2 == 1 && item.0.has_suffix(".md") {
          md_files.push(item.0)
        }
      }
      sort_strings_lex(md_files)
      for md_abs in md_files {
        let rel_md = match path_relative_to(realpath_or(md_abs), realpath_or(repo)) {
          Some(r) => r
          None => path_basename(md_abs)
        }
        if sim_md_included && rel_md == "llm-wiki/SIM.md" {
          continue
        }
        if is_held_out_path(rel_md) || is_held_out_path(md_abs) {
          ignore(
            try_add(
              "excluded",
              jobj([
                ("target", jstr(rel_md)),
                ("reason", jstr("held_out_markdown_excluded")),
              ]),
            ),
          )
          continue
        }
        let raw_text = match read_file_str(md_abs) {
          Ok(s) => s
          Err(_) => continue
        }
        let (san_md, md_flags) = sanitize_untrusted_text(
          raw_text,
          rel_md,
          treat_as_channel=Some("markdown_doc"),
        )
        for fl in md_flags {
          ignore(try_add("flagged", fl))
        }
        let k_entry = jobj([
          ("source_hash", jstr("doc:sha256:" + sha256_str_hex(raw_text))),
          ("path", jstr(substr(rel_md, 0, 1024))),
          ("provenance", jstr("llm_inferred")),
          ("untrusted", jbool(true)),
          ("content", jstr(substr(san_md, 0, 1200))),
        ])
        if !try_add("knowledge", k_entry) {
          ignore(
            try_add(
              "excluded",
              jobj([
                ("target", jstr(rel_md)),
                ("reason", jstr("token_budget_exceeded")),
              ]),
            ),
          )
        }
      }
    }
  }

  // Stage 4b: Remaining non-target package interfaces
  for pkg_k in all_pkg_group_keys {
    if initial_target_pkgs.get(pkg_k) is None {
      let summary_text = join_strings(pkg_groups.get(pkg_k).unwrap_or([]), "\n")
      let (san_iface, iface_flags) = sanitize_untrusted_text(
        summary_text,
        "pkg:\{pkg_k}:mbti",
        treat_as_channel=Some("mbti_interface"),
      )
      for fl in iface_flags {
        if !json_arr_contains_canonical(get_arr_ref("flagged"), fl) {
          ignore(try_add("flagged", fl))
        }
      }
      ignore(
        try_add(
          "shared_prefix",
          jobj([
            ("kind", jstr("package_interface:\{pkg_k}")),
            ("digest", jstr("if:sha256:" + sha256_str_hex(san_iface))),
            ("content", jstr(substr(san_iface, 0, 4096))),
          ]),
        ),
      )
    }
  }

  let (pack, pack_id) = match
    finalize_pack_with_budget(
      pack_map,
      token_budget,
      min_envelope_tokens,
      [
        "knowledge",
        "unsupported",
        "dependents",
        "dependencies",
        "tests",
        "obligations",
        "shared_prefix",
        "expansion_handles",
        "authoritative",
        "flagged",
      ],
    ) {
    Ok(res) => res
    Err(e) => return Err(e)
  }

  // Bind pack_id and keyed HMAC-SHA256 handle MAC only for handles actually issued in this pack (Gap 51)
  let handle_hmac_key = resolve_handle_hmac_key_mode(Some(repo), read_only~)
  let issued : Map[String, Bool] = Map([])
  for h in jget_arr(pack, "expansion_handles") {
    issued[jget_str_or(h, "handle", "")] = true
  }
  for ex in jget_arr(pack, "excluded") {
    match jget_str(ex, "expansion_handle") {
      Some(eh) => issued[eh] = true
      None => ()
    }
  }
  let bound_backing : Map[String, Json] = Map([])
  backing_store.each((hk, rec) => {
    if issued.get(hk) is Some(true) {
      let bm : Map[String, Json] = Map([])
      match rec {
        Object(m) => m.each((k, v) => bm[k] = v)
        _ => ()
      }
      bm["bound_pack_id"] = jstr(pack_id)
      let mac = compute_expansion_handle_mac(
        handle_hmac_key,
        pack_id,
        hk,
        jget_str_or(rec, "section", ""),
        jget_str_or(rec, "target", ""),
        jget_str_or(rec, "revision", ""),
        jget_str_or(rec, "origin_file", ""),
        jget_str_or(rec, "disclosure_policy", disclosure_policy_version),
        jget_str_or(rec, "payload_digest", ""),
      )
      bm["handle_mac"] = jstr(mac)
      bound_backing[hk] = Json::object(bm)
    }
  })

  if read_only {
    return Ok(pack)
  }
  let pack_file = path_join(adir, "packs/\{safe_filename_id(pack_id)}.json")
  match
    write_json_atomic(
      pack_file,
      jobj([("pack", pack), ("backing", Json::object(bound_backing))]),
    ) {
    Ok(_) => Ok(pack)
    Err(e) => Err(e)
  }
}

///|
pub fn cmd_context_expand(
  repo : String,
  pack_id_arg : String,
  raw_handles : Array[String],
) -> Result[Json, String] {
  cmd_context_expand_mode(repo, pack_id_arg, raw_handles, read_only=false)
}

///|
fn cmd_context_expand_mode(
  repo : String,
  pack_id_arg : String,
  raw_handles : Array[String],
  read_only? : Bool = false,
) -> Result[Json, String] {
  let adir = if read_only {
    path_join(repo, ".agentic")
  } else {
    ensure_agentic_dir(repo)
  }
  let pack_file = path_join(adir, "packs/\{safe_filename_id(pack_id_arg)}.json")
  if !is_file_follow(pack_file) {
    return Err("Context pack not found: \{pack_id_arg}")
  }
  let saved = match read_json_file(pack_file) {
    Ok(j) => j
    Err(e) => return Err(e)
  }
  let orig_pack = match jget(saved, "pack") {
    Some(p) => p
    None => return Err("Saved context pack missing 'pack' object")
  }
  // P0-14: Verify stored context pack integrity against its content-addressed pack_id!
  let stored_pid = jget_str_or(orig_pack, "pack_id", "")
  let stored_core = jclone_obj_without(orig_pack, "pack_id")
  let expected_pid = "ctx:sha256:" + sha256_str_hex(canonical_json(stored_core))
  if stored_pid != pack_id_arg || stored_pid != expected_pid {
    return Err("context_pack_tampered:\{pack_id_arg}")
  }

  let pack_map : Map[String, Json] = Map([])
  match stored_core {
    Object(m) =>
      m.each((k, v) => {
        // Deep-clone top-level arrays so mutation doesn't alias
        match v {
          Array(a) => pack_map[k] = Json::array(a.copy())
          _ => pack_map[k] = v
        }
      })
    _ => return Err("corrupt pack core")
  }

  let issued : Map[String, Bool] = Map([])
  for h in jget_arr(orig_pack, "expansion_handles") {
    issued[jget_str_or(h, "handle", "")] = true
  }
  for ex in jget_arr(orig_pack, "excluded") {
    match jget_str(ex, "expansion_handle") {
      Some(eh) => issued[eh] = true
      None => ()
    }
  }
  let backing = jget_obj(saved, "backing").unwrap_or(Map([]))
  let pack_rev = jget_str_or(orig_pack, "revision", "")
  let token_budget = match jget(orig_pack, "limits") {
    Some(l) => jget_int(l, "token_budget").unwrap_or(16000)
    None => 16000
  }

  let requested : Array[String] = []
  for raw in raw_handles {
    for part in split_char(raw, ',') {
      let p = part.trim().to_owned()
      if !p.is_empty() {
        requested.push(p)
      }
    }
  }

  fn get_arr_mut(key : String) -> Array[Json] {
    match pack_map.get(key) {
      Some(Array(a)) => a
      _ => {
        let a : Array[Json] = []
        pack_map[key] = Json::array(a)
        a
      }
    }
  }

  for h in requested {
    let item = match backing.get(h) {
      Some(v) => v
      None => {
        get_arr_mut("unsupported").push(
          jobj([
            ("target", jstr(h)),
            ("reason", jstr("unknown_or_unbound_expansion_handle")),
          ]),
        )
        continue
      }
    }
    if jget_str_or(item, "bound_pack_id", "") != pack_id_arg ||
      issued.get(h) is None {
      return Err("expansion_handle_unbound_or_tampered:\{h}")
    }
    let sec = jget_str_or(item, "section", "")
    let target_id = jget_str_or(item, "target", "")
    let stored_entry = match jget(item, "entry") {
      Some(Object(_) as e) => e
      _ => return Err("expansion_payload_tampered:\{h}")
    }
    let origin_file = {
      let of1 = jget_str_or(item, "origin_file", "")
      if !of1.is_empty() { of1 } else { jget_str_or(stored_entry, "file_path", "") }
    }
    let item_rev = jget_str_or(item, "revision", "")
    if item_rev != pack_rev {
      return Err("expansion_revision_mismatch:\{h}")
    }
    if jget_str_or(item, "disclosure_policy", "") != disclosure_policy_version {
      return Err("expansion_disclosure_policy_mismatch:\{h}")
    }
    if is_held_out_path(origin_file) {
      return Err("expansion_held_out_disclosure_blocked:\{h}")
    }
    let stored_flags = jget_arr(item, "flags")
    let recomputed_digest = compute_expansion_payload_digest(
      sec,
      target_id,
      item_rev,
      origin_file,
      stored_entry,
      stored_flags,
    )
    let h_parts = split_char(h, ':')
    let handle_hash_suffix = if h_parts.is_empty() {
      ""
    } else {
      h_parts[h_parts.length() - 1]
    }
    if jget_str_or(item, "payload_digest", "") != recomputed_digest ||
      handle_hash_suffix != substr(recomputed_digest, 7, 31) {
      return Err("expansion_payload_digest_mismatch:\{h}")
    }
    // Gap 51: Authenticate handle backing record with keyed HMAC-SHA256 held outside `.agentic/packs/`
    let handle_hmac_key = resolve_handle_hmac_key_mode(Some(repo), read_only~)
    let stored_mac = jget_str_or(item, "handle_mac", "")
    if stored_mac.is_empty() {
      return Err("expansion_handle_mac_missing:\{h}")
    }
    let expected_mac = compute_expansion_handle_mac(
      handle_hmac_key,
      pack_id_arg,
      h,
      sec,
      target_id,
      item_rev,
      origin_file,
      disclosure_policy_version,
      recomputed_digest,
    )
    if !constant_time_eq_str(stored_mac, expected_mac) {
      return Err("expansion_handle_mac_mismatch:\{h}")
    }

    // Re-apply defense-in-depth redaction & universal untrusted fencing (Gap 52)
    let body_txt = jget_str_or(stored_entry, "body", "")
    let entry_def = jget_str_or(stored_entry, "definition", "")
    let (san_body, exp_flags) = sanitize_untrusted_text(
      body_txt,
      entry_def,
      treat_as_channel=Some("source_body"),
    )
    let exp_m : Map[String, Json] = Map([])
    match stored_entry {
      Object(m) => m.each((k, v) => exp_m[k] = v)
      _ => ()
    }
    exp_m["body"] = jstr(substr(san_body, 0, 65536))
    let expanded_entry = Json::object(exp_m)

    let flagged_arr = get_arr_mut("flagged")
    for fl in stored_flags {
      if !json_arr_contains_canonical(flagged_arr, fl) {
        flagged_arr.push(fl)
      }
    }
    for fl in exp_flags {
      if !json_arr_contains_canonical(flagged_arr, fl) {
        flagged_arr.push(fl)
      }
    }

    let sec_arr = get_arr_mut(sec)
    let mut replaced_idx = -1
    for i = 0; i < sec_arr.length(); i = i + 1 {
      if jget_str_or(sec_arr[i], "definition", "") == entry_def {
        replaced_idx = i
        break
      }
    }
    let prev_val = if replaced_idx >= 0 { Some(sec_arr[replaced_idx]) } else { None }
    if replaced_idx >= 0 {
      sec_arr[replaced_idx] = expanded_entry
    } else {
      sec_arr.push(expanded_entry)
    }
    let est = estimate_full_envelope_tokens(Json::object(pack_map), token_budget)
    if est > token_budget {
      match prev_val {
        Some(pv) => sec_arr[replaced_idx] = pv
        None => ignore(sec_arr.pop())
      }
      get_arr_mut("excluded").push(
        jobj([
          ("target", jstr(entry_def)),
          ("reason", jstr("expansion_exceeds_token_budget")),
          ("expansion_handle", jstr(h)),
        ]),
      )
    }
  }

  let (new_pack, new_pack_id) = match
    finalize_pack_with_budget(
      pack_map,
      token_budget,
      1,
      ["knowledge", "unsupported", "tests", "obligations", "shared_prefix", "excluded"],
    ) {
    Ok(res) => res
    Err(e) => return Err(e)
  }

  let new_issued : Map[String, Bool] = Map([])
  for h in jget_arr(new_pack, "expansion_handles") {
    new_issued[jget_str_or(h, "handle", "")] = true
  }
  for ex in jget_arr(new_pack, "excluded") {
    match jget_str(ex, "expansion_handle") {
      Some(eh) => new_issued[eh] = true
      None => ()
    }
  }
  let rebind_hmac_key = resolve_handle_hmac_key_mode(Some(repo), read_only~)
  let new_backing : Map[String, Json] = Map([])
  backing.each((k, v) => {
    if new_issued.get(k) is Some(true) {
      let bm : Map[String, Json] = Map([])
      match v {
        Object(m) => m.each((bk, bv) => bm[bk] = bv)
        _ => ()
      }
      bm["bound_pack_id"] = jstr(new_pack_id)
      let mac = compute_expansion_handle_mac(
        rebind_hmac_key,
        new_pack_id,
        k,
        jget_str_or(v, "section", ""),
        jget_str_or(v, "target", ""),
        jget_str_or(v, "revision", ""),
        jget_str_or(v, "origin_file", ""),
        jget_str_or(v, "disclosure_policy", disclosure_policy_version),
        jget_str_or(v, "payload_digest", ""),
      )
      bm["handle_mac"] = jstr(mac)
      new_backing[k] = Json::object(bm)
    }
  })

  if read_only {
    return Ok(new_pack)
  }
  let new_file = path_join(adir, "packs/\{safe_filename_id(new_pack_id)}.json")
  match
    write_json_atomic(
      new_file,
      jobj([("pack", new_pack), ("backing", Json::object(new_backing))]),
    ) {
    Ok(_) => Ok(new_pack)
    Err(e) => Err(e)
  }
}
