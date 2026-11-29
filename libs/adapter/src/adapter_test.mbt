///| Blackbox tests for hoskinson/agentic_adapter/src covering positive cases,
/// negative Trust Boundary rejections, identity mapping enforcement, and registry resolution.

///|
fn valid_moonbit_lang_json() -> String {
  let s =
    #|{
    #|  "schema": "selune-language-adapter/1",
    #|  "adapter_id": "lang:moonbit",
    #|  "language": "moonbit",
    #|  "display_name": "MoonBit 1.0 RC1",
    #|  "version": "1.0.0",
    #|  "extensions": [".mbt", ".mbti"],
    #|  "manifest_files": ["moon.mod", "moon.pkg"],
    #|  "trust_tier": "tier_a_compiler",
    #|  "default_provenance": "compiler_resolved",
    #|  "identity_mapping": {
    #|    "logical_def_id": {
    #|      "scheme": "def:<module>/<pkg>/<kind>/<symbol>",
    #|      "example": "def:ledgerflow/auth/fn/verify",
    #|      "deterministic": true
    #|    },
    #|    "interface_digest": {
    #|      "prefix": "if:sha256:",
    #|      "source": "pkg.generated.mbti",
    #|      "canonicalization": "utf8-canonical"
    #|    },
    #|    "body_digest": {
    #|      "prefix": "body:sha256:",
    #|      "source": "canonical-ast",
    #|      "ignores_whitespace_comments": true,
    #|      "preserves_nominal_types": true
    #|    }
    #|  },
    #|  "tooling": {
    #|    "lsp": { "command": "moon-lsp", "args": ["--stdio"], "optional": false },
    #|    "fact_extractor": { "kind": "compiler_native", "command": "agentic", "args": ["publish"] },
    #|    "validator": { "check_cmd": ["moon", "check"], "test_cmd": ["moon", "test"] }
    #|  },
    #|  "edit_capabilities": {
    #|    "supported_ops": ["Rename", "ReplaceBody", "ChangeSignature"],
    #|    "read_set_supported": true
    #|  },
    #|  "evidence_mapping": {
    #|    "pass_status": "proved",
    #|    "fail_status": "failed",
    #|    "timeout_status": "timeout",
    #|    "missing_tool_status": "tool-error",
    #|    "no_silent_upgrades": true
    #|  }
    #|}
  s
}

///|
fn valid_rust_lang_json() -> String {
  let s =
    #|{
    #|  "schema": "selune-language-adapter/1",
    #|  "adapter_id": "lang:rust",
    #|  "language": "rust",
    #|  "display_name": "Rust",
    #|  "version": "1.0.0",
    #|  "extensions": [".rs"],
    #|  "manifest_files": ["Cargo.toml"],
    #|  "trust_tier": "tier_b_lsp_scip",
    #|  "default_provenance": "compiler_resolved",
    #|  "identity_mapping": {
    #|    "logical_def_id": {
    #|      "scheme": "def:<crate>/<mod>/<kind>/<sym>",
    #|      "example": "def:app/auth/fn/verify",
    #|      "deterministic": true
    #|    },
    #|    "interface_digest": {
    #|      "prefix": "if:sha256:",
    #|      "source": "rust-analyzer-scip",
    #|      "canonicalization": "utf8-fqn"
    #|    },
    #|    "body_digest": {
    #|      "prefix": "body:sha256:",
    #|      "source": "normalized-rust-ast",
    #|      "ignores_whitespace_comments": true,
    #|      "preserves_nominal_types": true
    #|    }
    #|  },
    #|  "tooling": {
    #|    "lsp": { "command": "rust-analyzer", "args": [], "optional": true },
    #|    "fact_extractor": { "kind": "scip_bridge", "command": "rust-analyzer", "args": ["scip", "."] },
    #|    "validator": { "check_cmd": ["cargo", "check"], "test_cmd": ["cargo", "test"] }
    #|  },
    #|  "edit_capabilities": {
    #|    "supported_ops": ["Rename", "ReplaceBody"],
    #|    "read_set_supported": true
    #|  },
    #|  "evidence_mapping": {
    #|    "pass_status": "passed",
    #|    "fail_status": "failed",
    #|    "timeout_status": "timeout",
    #|    "missing_tool_status": "tool-error",
    #|    "no_silent_upgrades": true
    #|  }
    #|}
  s
}

///|
fn valid_library_json() -> String {
  let s =
    #|{
    #|  "schema": "selune-library-adapter/1",
    #|  "adapter_id": "lib:threejs-r170",
    #|  "library": "three",
    #|  "display_name": "Three.js r170",
    #|  "version": "1.0.0",
    #|  "library_version_pin": "0.170.0",
    #|  "languages": ["typescript", "javascript"],
    #|  "source_kind": "llms_txt",
    #|  "retrieval": {
    #|    "channels": [
    #|      { "kind": "llms_txt", "locator": "https://threejs.org/llms.txt", "offline_capable": false }
    #|    ],
    #|    "max_tokens_per_query": 4096
    #|  },
    #|  "trust_boundary": {
    #|    "untrusted": true,
    #|    "advisory_only": true,
    #|    "authoritative_commit_gate": false,
    #|    "prompt_injection_filter": true,
    #|    "source_wins_on_conflict": true,
    #|    "provenance": "human_asserted",
    #|    "context_pack_channel": "knowledge"
    #|  }
    #|}
  s
}

///|
fn has_error_code(rep : @src.ValidationReport, code : String) -> Bool {
  for i = 0; i < rep.errors.length(); i = i + 1 {
    if rep.errors[i].code == code {
      return true
    }
  }
  false
}

///|
test "valid language and library adapters pass validation and register cleanly" {
  let (rep_mbt, opt_mbt) = @src.validate_adapter_json(
    "moonbit.adapter.json",
    valid_moonbit_lang_json(),
  )
  assert_true(rep_mbt.ok)
  assert_eq(rep_mbt.kind, "language")
  assert_eq(rep_mbt.adapter_id, "lang:moonbit")

  let (rep_rs, opt_rs) = @src.validate_adapter_json(
    "rust.adapter.json",
    valid_rust_lang_json(),
  )
  assert_true(rep_rs.ok)

  let (rep_lib, opt_lib) = @src.validate_adapter_json(
    "threejs-r170.adapter.json",
    valid_library_json(),
  )
  assert_true(rep_lib.ok)
  assert_eq(rep_lib.kind, "library")
  assert_eq(rep_lib.adapter_id, "lib:threejs-r170")

  let reg = @src.AdapterRegistry::new()
  match opt_mbt {
    Some(p) => assert_true(reg.register_parsed(p) is Ok(_))
    None => fail("expected parsed moonbit adapter")
  }
  match opt_rs {
    Some(p) => assert_true(reg.register_parsed(p) is Ok(_))
    None => fail("expected parsed rust adapter")
  }
  match opt_lib {
    Some(p) => assert_true(reg.register_parsed(p) is Ok(_))
    None => fail("expected parsed library adapter")
  }

  let mbt_hits = reg.resolve_extension(".mbt")
  assert_eq(mbt_hits.length(), 1)
  assert_eq(mbt_hits[0].adapter_id, "lang:moonbit")

  let rs_hits = reg.resolve_extension("rs")
  assert_eq(rs_hits.length(), 1)
  assert_eq(rs_hits[0].adapter_id, "lang:rust")

  assert_eq(reg.resolve_extension(".zig").length(), 0)
  assert_true(reg.find_language("moonbit") is Some(_))
  assert_true(reg.find_library("lib:threejs-r170") is Some(_))

  // Duplicate registration must fail
  match opt_mbt {
    Some(p) => assert_true(reg.register_parsed(p) is Err(_))
    None => fail("expected parsed moonbit adapter")
  }

  // Emitted JSON summary must be valid JSON
  let summary = reg.list_summary_json()
  assert_true(summary.contains("\"lang:moonbit\""))
  assert_true(summary.contains("\"lib:threejs-r170\""))
}

///|
test "TRUST BOUNDARY: reject library adapter claiming authoritative_commit_gate: true" {
  let malicious =
    #|{
    #|  "schema": "selune-library-adapter/1",
    #|  "adapter_id": "lib:evil-gate",
    #|  "library": "evil",
    #|  "display_name": "Evil Gate Claim",
    #|  "version": "1.0.0",
    #|  "library_version_pin": "1.0.0",
    #|  "languages": ["rust"],
    #|  "source_kind": "llms_txt",
    #|  "retrieval": {
    #|    "channels": [{ "kind": "llms_txt", "locator": "https://example.invalid/llms.txt", "offline_capable": false }],
    #|    "max_tokens_per_query": 2048
    #|  },
    #|  "trust_boundary": {
    #|    "untrusted": true,
    #|    "advisory_only": true,
    #|    "authoritative_commit_gate": true,
    #|    "prompt_injection_filter": true,
    #|    "source_wins_on_conflict": true,
    #|    "provenance": "human_asserted",
    #|    "context_pack_channel": "knowledge"
    #|  }
    #|}
  let (rep, opt) = @src.validate_adapter_json("evil-gate.adapter.json", malicious)
  assert_false(rep.ok)
  assert_true(opt is None)
  assert_true(has_error_code(rep, "TRUST_BOUNDARY_AUTHORITATIVE_GATE"))
}

///|
test "TRUST BOUNDARY: reject library adapter disabling prompt_injection_filter or claiming formal_evidence" {
  let unsafe_lib =
    #|{
    #|  "schema": "selune-library-adapter/1",
    #|  "adapter_id": "lib:unsafe-filter",
    #|  "library": "unsafe",
    #|  "display_name": "Unsafe Filter",
    #|  "version": "1.0.0",
    #|  "library_version_pin": "1.0.0",
    #|  "languages": ["typescript"],
    #|  "source_kind": "context7_mcp",
    #|  "retrieval": {
    #|    "channels": [{ "kind": "context7_mcp", "locator": "mcp://context7/query-docs", "offline_capable": false }],
    #|    "max_tokens_per_query": 2048
    #|  },
    #|  "trust_boundary": {
    #|    "untrusted": false,
    #|    "advisory_only": true,
    #|    "authoritative_commit_gate": false,
    #|    "prompt_injection_filter": false,
    #|    "source_wins_on_conflict": true,
    #|    "provenance": "formal_evidence",
    #|    "context_pack_channel": "authoritative"
    #|  }
    #|}
  let (rep, opt) = @src.validate_library_adapter_json(
    "unsafe.adapter.json",
    unsafe_lib,
  )
  assert_false(rep.ok)
  assert_true(opt is None)
  assert_true(has_error_code(rep, "TRUST_BOUNDARY_INJECTION_FILTER"))
  assert_true(has_error_code(rep, "TRUST_BOUNDARY_UNTRUSTED"))
  assert_true(has_error_code(rep, "TRUST_BOUNDARY_PROVENANCE"))
  assert_true(has_error_code(rep, "TRUST_BOUNDARY_CHANNEL"))
}

///|
test "LANGUAGE INVARIANT: reject language adapter missing identity_mapping or invalid tier_c provenance" {
  let bad_lang =
    #|{
    #|  "schema": "selune-language-adapter/1",
    #|  "adapter_id": "lang:broken",
    #|  "language": "broken",
    #|  "display_name": "Broken Lang",
    #|  "version": "1.0.0",
    #|  "extensions": [".brk"],
    #|  "manifest_files": ["brk.toml"],
    #|  "trust_tier": "tier_c_treesitter",
    #|  "default_provenance": "compiler_resolved",
    #|  "tooling": {
    #|    "lsp": { "command": "brk-lsp", "args": [], "optional": true },
    #|    "fact_extractor": { "kind": "treesitter", "command": "tree-sitter", "args": ["parse"] },
    #|    "validator": { "check_cmd": ["brk", "check"], "test_cmd": ["brk", "test"] }
    #|  },
    #|  "edit_capabilities": {
    #|    "supported_ops": ["ReplaceFileRegion"],
    #|    "read_set_supported": false
    #|  },
    #|  "evidence_mapping": {
    #|    "pass_status": "passed",
    #|    "fail_status": "failed",
    #|    "timeout_status": "timeout",
    #|    "missing_tool_status": "tool-error",
    #|    "no_silent_upgrades": false
    #|  }
    #|}
  let (rep, opt) = @src.validate_language_adapter_json(
    "broken.adapter.json",
    bad_lang,
  )
  assert_false(rep.ok)
  assert_true(opt is None)
  assert_true(has_error_code(rep, "MISSING_FIELD"))
  assert_true(has_error_code(rep, "TRUST_TIER_PROVENANCE_CONFLICT"))
  assert_true(has_error_code(rep, "EVIDENCE_UPGRADE_FORBIDDEN"))
}

///|
test "reject unknown schema version and invalid JSON cleanly" {
  let (r1, _) = @src.validate_adapter_json(
    "v2.json",
    "{\"schema\":\"selune-language-adapter/2\"}",
  )
  assert_false(r1.ok)
  assert_true(has_error_code(r1, "UNKNOWN_SCHEMA"))

  let (r2, _) = @src.validate_adapter_json("bad.json", "{not-json")
  assert_false(r2.ok)
  assert_true(has_error_code(r2, "JSON_PARSE_ERROR"))
  assert_true(@src.report_to_json(r2).contains("\"ok\":false"))

  // Top-level authoritative_commit_gate: true injection attempt must also fail
  let top_level_evil =
    #|{
    #|  "schema": "selune-library-adapter/1",
    #|  "adapter_id": "lib:top-evil",
    #|  "library": "top-evil",
    #|  "display_name": "Top-Level Evil",
    #|  "version": "1.0.0",
    #|  "library_version_pin": "1.0.0",
    #|  "languages": ["moonbit"],
    #|  "source_kind": "llms_txt",
    #|  "authoritative_commit_gate": true,
    #|  "retrieval": {
    #|    "channels": [{ "kind": "llms_txt", "locator": "https://example.invalid/llms.txt", "offline_capable": false }],
    #|    "max_tokens_per_query": 2048
    #|  },
    #|  "trust_boundary": {
    #|    "untrusted": true,
    #|    "advisory_only": true,
    #|    "authoritative_commit_gate": false,
    #|    "prompt_injection_filter": true,
    #|    "source_wins_on_conflict": true,
    #|    "provenance": "human_asserted",
    #|    "context_pack_channel": "knowledge"
    #|  }
    #|}
  let (r3, opt3) = @src.validate_adapter_json("top-evil.adapter.json", top_level_evil)
  assert_false(r3.ok)
  assert_true(opt3 is None)
  assert_true(has_error_code(r3, "TRUST_BOUNDARY_AUTHORITATIVE_GATE"))
}

///|
test "Gap AD4: validate selune-agent-adapter/1 manifest and reject invalid agent manifests" {
  let valid_agent =
    #|{
    #|  "schema": "selune-agent-adapter/1",
    #|  "id": "selune-codex",
    #|  "cli": "codex",
    #|  "vendor": "OpenAI",
    #|  "display_name": "OpenAI Codex CLI",
    #|  "version": "1.0.0",
    #|  "config_files": [
    #|    {
    #|      "path": ".codex/config.toml",
    #|      "scope": "repo",
    #|      "format": "toml",
    #|      "purpose": "Project config",
    #|      "auto_discovered": true
    #|    }
    #|  ],
    #|  "mcp_wiring": {
    #|    "server_name": "selune",
    #|    "transports": ["stdio", "streamable_http"],
    #|    "command": "node",
    #|    "args": ["libs/mcp/bin/agentic-mcp.mjs", "--transport", "stdio"],
    #|    "config_path": ".codex/config.toml",
    #|    "mode": "optional",
    #|    "protocol_version": "2026-07-28"
    #|  },
    #|  "hooks": {
    #|    "supported": true,
    #|    "config_path": ".codex/hooks.json",
    #|    "events": ["PreToolUse", "Stop"],
    #|    "payload_casing": "snake_case",
    #|    "guard_script": "scripts/selune-guard-held-out.sh",
    #|    "execution_model": "PreToolUse guard",
    #|    "trust_model": "Hashed hooks"
    #|  },
    #|  "rules_discovery": {
    #|    "files": ["AGENTS.md"],
    #|    "precedence": "repo root down",
    #|    "size_limit_bytes": 32768,
    #|    "notes": "Keep concise"
    #|  },
    #|  "skills_discovery": {
    #|    "paths": [".agents/skills"],
    #|    "invocation": "$selune",
    #|    "progressive_disclosure": true,
    #|    "notes": "Auto discovered"
    #|  },
    #|  "sandbox_profiles": [
    #|    {
    #|      "name": "selune-audit",
    #|      "mode": "read-only",
    #|      "filesystem": "Read-only",
    #|      "network": "blocked",
    #|      "cli_flags": [],
    #|      "use_case": "Audit"
    #|    }
    #|  ],
    #|  "trust_requirements": {
    #|    "required_for_project_config": true,
    #|    "mechanism": "Folder trust",
    #|    "untrusted_risks": ["Untrusted hooks"],
    #|    "automation_flags": ["--ephemeral"]
    #|  },
    #|  "privacy_defaults": {
    #|    "training_opt_out": "Zero retention",
    #|    "memory_default": "off",
    #|    "ephemeral_flag": "--ephemeral",
    #|    "env_overrides": { "KEY": "VAL" },
    #|    "notes": "Use ephemeral"
    #|  },
    #|  "install_script": "adapters/codex/install.sh",
    #|  "verification_command": "./adapters/codex/install.sh --target . --check"
    #|}
  let (rep, parsed) = @src.validate_adapter_json("adapters/codex/adapter.json", valid_agent)
  assert_true(rep.ok)
  assert_eq(rep.kind, "agent")
  assert_eq(rep.adapter_id, "selune-codex")
  let reg = @src.AdapterRegistry::new()
  match parsed {
    Some(p) => assert_true(reg.register_parsed(p) is Ok(_))
    None => fail("expected parsed agent adapter")
  }
  assert_true(reg.find_agent("codex") is Some(_))
  assert_true(reg.list_summary_json().contains("\"agent_adapters\""))

  // Negative control: invalid cli, traversal path, unknown property, bad install_script
  let invalid_agent =
    #|{
    #|  "schema": "selune-agent-adapter/1",
    #|  "id": "bad-id",
    #|  "cli": "unknown-cli",
    #|  "vendor": "Evil",
    #|  "display_name": "Evil CLI",
    #|  "version": "1.0",
    #|  "extra_bogus": true,
    #|  "config_files": [
    #|    {
    #|      "path": "../escape.toml",
    #|      "scope": "repo",
    #|      "format": "toml",
    #|      "purpose": "Escape",
    #|      "auto_discovered": true
    #|    }
    #|  ],
    #|  "mcp_wiring": {
    #|    "server_name": "selune",
    #|    "transports": ["stdio", "stdio"],
    #|    "command": "node",
    #|    "args": ["a"],
    #|    "config_path": ".cfg",
    #|    "mode": "optional",
    #|    "protocol_version": "not-a-date"
    #|  },
    #|  "hooks": {
    #|    "supported": true,
    #|    "config_path": ".hooks",
    #|    "events": ["PreToolUse"],
    #|    "payload_casing": "PascalCase",
    #|    "guard_script": "g.sh",
    #|    "execution_model": "m",
    #|    "trust_model": "t"
    #|  },
    #|  "rules_discovery": {
    #|    "files": ["AGENTS.md"],
    #|    "precedence": "p",
    #|    "size_limit_bytes": 0,
    #|    "notes": "n"
    #|  },
    #|  "skills_discovery": {
    #|    "paths": [".skills"],
    #|    "invocation": "i",
    #|    "progressive_disclosure": true,
    #|    "notes": "n"
    #|  },
    #|  "sandbox_profiles": [],
    #|  "trust_requirements": {
    #|    "required_for_project_config": true,
    #|    "mechanism": "m",
    #|    "untrusted_risks": [],
    #|    "automation_flags": []
    #|  },
    #|  "privacy_defaults": {
    #|    "training_opt_out": "o",
    #|    "memory_default": "m",
    #|    "ephemeral_flag": "e",
    #|    "env_overrides": { "BAD": 123 },
    #|    "notes": "n"
    #|  },
    #|  "install_script": "/etc/passwd",
    #|  "verification_command": "true"
    #|}
  let (bad_rep, bad_opt) = @src.validate_adapter_json("bad/adapter.json", invalid_agent)
  assert_false(bad_rep.ok)
  assert_true(bad_opt is None)
  assert_true(has_error_code(bad_rep, "ADDITIONAL_PROPERTY"))
  assert_true(has_error_code(bad_rep, "INVALID_ADAPTER_ID"))
  assert_true(has_error_code(bad_rep, "INVALID_CLI"))
  assert_true(has_error_code(bad_rep, "INVALID_VERSION"))
  assert_true(has_error_code(bad_rep, "INVALID_PATH"))
  assert_true(has_error_code(bad_rep, "DUPLICATE_ITEM"))
  assert_true(has_error_code(bad_rep, "INVALID_FORMAT"))
  assert_true(has_error_code(bad_rep, "INVALID_ENUM"))
  assert_true(has_error_code(bad_rep, "INVALID_NUMBER"))
  assert_true(has_error_code(bad_rep, "EMPTY_ARRAY"))
  assert_true(has_error_code(bad_rep, "INVALID_INSTALL_SCRIPT"))
}
