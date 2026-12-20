///|
/// Native CLI binary (`rewrite_gate_cli`) for Silverfire v1.0.0 Stage 5/6
/// Jasmin Rewrite Gate (`Q12-04`..`Q12-20`).

///|
fn json_escape(s : String) -> String {
  let sb = StringBuilder(capacity=s.length() + 4)
  sb.write_char('"')
  for i = 0; i < s.length(); i = i + 1 {
    let ch = s[i]
    if ch == '"' {
      sb.write_string("\\\"")
    } else if ch == '\\' {
      sb.write_string("\\\\")
    } else if ch == '\n' {
      sb.write_string("\\n")
    } else if ch == '\r' {
      sb.write_string("\\r")
    } else if ch == '\t' {
      sb.write_string("\\t")
    } else {
      sb.write_char(Int::unsafe_to_char(ch.to_int()))
    }
  }
  sb.write_char('"')
  sb.to_string()
}

///|
fn json_str_array(items : Array[String]) -> String {
  let sb = StringBuilder()
  sb.write_char('[')
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(json_escape(items[i]))
  }
  sb.write_char(']')
  sb.to_string()
}

///|
fn find_flag(args : Array[String], flag : String) -> String {
  for i = 0; i + 1 < args.length(); i = i + 1 {
    if args[i] == flag {
      return args[i + 1]
    }
  }
  ""
}

///|
fn print_usage() -> Unit {
  println(
    "Usage: rewrite_gate_cli <subcommand> [options]\n" +
    "Local checker-cell, digest-pin, pack, SLH, assembly-diff, and feedback verifier.\n" +
    "Note: Does NOT execute jasminc/jasmin-ct/jasmin2ec/easycrypt (NEEDS-RUN when unavailable).\n" +
    "Subcommands:\n" +
    "  check-ro --dir <checker_cell_dir>\n" +
    "  check-ref --jazz <path> --jazz-sha256 <hex> --ec <path> --ec-sha256 <hex>\n" +
    "  check-lane --arch <arch> --jasminc-version <ver> --jasminc-bin <path> --pinned-sha256 <hex>\n" +
    "  check-pack --pack <crypto_domain_pack.json>\n" +
    "  check-slh --ref-jazz <path> --cand-jazz <path>\n" +
    "  diff-instr --ref-jazz <path> --cand-jazz <path> --ref-asm <path> --cand-asm <path>\n" +
    "  check-feedback --json <path>",
  )
}

///|
pub fn run_cli(args : Array[String]) -> (Int, String) {
  if args.length() < 2 || args[1] == "--help" || args[1] == "-h" {
    return (
      0,
      "rewrite_gate_cli: check-ro | check-ref | check-lane | check-pack | check-slh | diff-instr | check-feedback",
    )
  }
  let sub = args[1]
  match sub {
    "check-ro" => {
      let dir = find_flag(args, "--dir")
      if dir == "" {
        return (2, "{\"ok\":false,\"error\":\"missing --dir\"}")
      }
      let res = @rg.verify_checker_cell_readonly(dir)
      let out = "{\"ok\":" +
        res.ok.to_string() +
        ",\"verdict\":" +
        json_escape(res.verdict.as_str()) +
        ",\"dir_write_bits\":" +
        res.dir_write_bits.to_string() +
        ",\"file_write_bits\":" +
        res.file_write_bits.to_string() +
        ",\"write_probe_denied\":" +
        res.write_probe_denied.to_string() +
        ",\"diagnostics\":" +
        json_str_array(res.diagnostics) +
        "}"
      (if res.ok { 0 } else { 1 }, out)
    }
    "check-ref" => {
      let jazz = find_flag(args, "--jazz")
      let jazz_sha = find_flag(args, "--jazz-sha256")
      let ec = find_flag(args, "--ec")
      let ec_sha = find_flag(args, "--ec-sha256")
      let res = @rg.verify_frozen_reference_digests_on_disk(
        jazz, jazz_sha, ec, ec_sha,
      )
      let out = "{\"ok\":" +
        res.ok.to_string() +
        ",\"verdict\":" +
        json_escape(res.verdict.as_str()) +
        ",\"actual_jazz_sha256\":" +
        json_escape(res.actual_jazz_sha256) +
        ",\"actual_ec_sha256\":" +
        json_escape(res.actual_ec_sha256) +
        ",\"diagnostics\":" +
        json_str_array(res.diagnostics) +
        "}"
      (if res.ok { 0 } else { 1 }, out)
    }
    "check-lane" => {
      let arch = find_flag(args, "--arch")
      let ver = find_flag(args, "--jasminc-version")
      let bin_path = find_flag(args, "--jasminc-bin")
      let pin = find_flag(args, "--pinned-sha256")
      let res = @rg.verify_rewrite_lane_config_on_disk(arch, ver, bin_path, pin)
      let out = "{\"ok\":" +
        res.ok.to_string() +
        ",\"verdict\":" +
        json_escape(res.verdict.as_str()) +
        ",\"target_arch\":" +
        json_escape(res.target_arch) +
        ",\"jasminc_version\":" +
        json_escape(res.jasminc_version) +
        ",\"actual_jasminc_sha256\":" +
        json_escape(res.actual_jasminc_sha256) +
        ",\"diagnostics\":" +
        json_str_array(res.diagnostics) +
        "}"
      (if res.ok { 0 } else { 1 }, out)
    }
    "check-pack" => {
      let pack = find_flag(args, "--pack")
      if pack == "" {
        return (2, "{\"ok\":false,\"error\":\"missing --pack\"}")
      }
      let res = @rg.validate_crypto_pack_aarch64_cap_file(pack)
      let out = "{\"ok\":" +
        res.ok.to_string() +
        ",\"verdict\":" +
        json_escape(res.verdict.as_str()) +
        ",\"pack_name\":" +
        json_escape(res.pack_name) +
        ",\"entries_inspected\":" +
        res.entries_inspected.to_string() +
        ",\"aarch64_entries_checked\":" +
        res.aarch64_entries_checked.to_string() +
        ",\"diagnostics\":" +
        json_str_array(res.diagnostics) +
        "}"
      (if res.ok { 0 } else { 1 }, out)
    }
    "check-slh" => {
      let ref_p = find_flag(args, "--ref-jazz")
      let cand_p = find_flag(args, "--cand-jazz")
      let ref_src = @fs.read_file_to_string(ref_p) catch {
        _ => return (1, "{\"ok\":false,\"error\":\"cannot read ref-jazz\"}")
      }
      let cand_src = @fs.read_file_to_string(cand_p) catch {
        _ => return (1, "{\"ok\":false,\"error\":\"cannot read cand-jazz\"}")
      }
      let (missing, shortfalls) = @rg.diff_slh_operators(ref_src, cand_src)
      let ok = missing.length() == 0 && shortfalls.length() == 0
      let diags : Array[String] = []
      if !ok {
        diags.push("Q12-08[missing-slh-operator]")
      }
      let out = "{\"ok\":" +
        ok.to_string() +
        ",\"missing\":" +
        json_str_array(missing) +
        ",\"shortfalls\":" +
        json_str_array(shortfalls) +
        ",\"diagnostics\":" +
        json_str_array(diags) +
        "}"
      (if ok { 0 } else { 1 }, out)
    }
    "diff-instr" => {
      let ref_p = find_flag(args, "--ref-jazz")
      let cand_p = find_flag(args, "--cand-jazz")
      let ref_asm_p = find_flag(args, "--ref-asm")
      let cand_asm_p = find_flag(args, "--cand-asm")
      if cand_asm_p == "" {
        return (
          1,
          "{\"ok\":false,\"diagnostics\":[\"Q12-14[missing-candidate-asm]: --cand-asm is mandatory for instruction diff\"]}",
        )
      }
      if ref_asm_p == "" {
        return (
          1,
          "{\"ok\":false,\"diagnostics\":[\"Q12-14[missing-reference-asm]: --ref-asm is mandatory for instruction diff\"]}",
        )
      }
      let ref_src = if ref_p != "" {
        @fs.read_file_to_string(ref_p) catch {
          _ => return (1, "{\"ok\":false,\"error\":\"cannot read ref-jazz\"}")
        }
      } else {
        ""
      }
      let cand_src = if cand_p != "" {
        @fs.read_file_to_string(cand_p) catch {
          _ => return (1, "{\"ok\":false,\"error\":\"cannot read cand-jazz\"}")
        }
      } else {
        ""
      }
      let ref_asm = @fs.read_file_to_string(ref_asm_p) catch {
        _ => return (1, "{\"ok\":false,\"error\":\"cannot read ref-asm\"}")
      }
      let cand_asm = @fs.read_file_to_string(cand_asm_p) catch {
        _ => return (1, "{\"ok\":false,\"error\":\"cannot read cand-asm\"}")
      }
      if cand_asm.trim() == "" || @rg.extract_asm_mnemonics(cand_asm).length() == 0 {
        return (
          1,
          "{\"ok\":false,\"diagnostics\":[\"Q12-14[missing-candidate-asm]: candidate .s assembly is empty or contains no instructions\"]}",
        )
      }
      let added = @rg.compute_new_instructions(
        ref_src, ref_asm, cand_src, cand_asm,
      )
      let out = "{\"ok\":true,\"new_instructions\":" +
        json_str_array(added) +
        "}"
      (0, out)
    }
    "check-feedback" => {
      let json_p = find_flag(args, "--json")
      let text = @fs.read_file_to_string(json_p) catch {
        _ => return (1, "{\"ok\":false,\"error\":\"cannot read feedback json\"}")
      }
      let expected_env = find_flag(args, "--expected-envelope")
      let tree = find_flag(args, "--tree")
      let toolchain = find_flag(args, "--toolchain")
      let issuer = find_flag(args, "--issuer")
      let ref_art = find_flag(args, "--ref-artifact")
      let ref_key = find_flag(args, "--ref-read-path")
      let cand_art = find_flag(args, "--cand-artifact")
      let cand_key = find_flag(args, "--cand-read-path")
      let res = @rg.validate_feedback_json_with_artifacts_on_disk(
        text, expected_env, tree, toolchain, issuer, ref_art, ref_key, cand_art,
        cand_key,
      )
      let out = "{\"ok\":" +
        res.valid.to_string() +
        ",\"verdict\":" +
        json_escape(res.verdict.as_str()) +
        ",\"diagnostics\":" +
        json_str_array(res.diagnostics) +
        "}"
      (if res.valid { 0 } else { 1 }, out)
    }
    _ => (2, "{\"ok\":false,\"error\":\"unknown subcommand: " + sub + "\"}")
  }
}

///|
fn main {
  let args = @env.args()
  if args.length() < 2 || args[1] == "--help" || args[1] == "-h" {
    print_usage()
    return
  }
  let (code, output) = run_cli(args)
  println(output)
  if code != 0 {
    @env.exit(code)
  }
}
