///|
/// Pluggable External Verification Backends (`CBMC`, `BINSEC/Rel`, `CryptoLine`,
/// `SAW`, `Bitwuzla`) with command builders, output parsers, and fail-closed
/// `ToolUnavailable` receipt helpers. Installing any supported binary on a host
/// activates that backend automatically with zero code change.

///|
#derive(Eq, Debug)
pub(all) struct ExternalToolSpec {
  backend : ImplProofBackend
  default_binary : String
  version_args : Array[String]
  property_kind : String
}

///|
pub fn external_tool_spec(backend : ImplProofBackend) -> ExternalToolSpec {
  match backend {
    LeanBvDecide => {
      backend,
      default_binary: "lean",
      version_args: ["--version"],
      property_kind: "bv_functional_soundness",
    }
    LlvmCtSmt => {
      backend,
      default_binary: "z3",
      version_args: ["--version"],
      property_kind: "llvm_ir_relational_ct",
    }
    Cbmc => {
      backend,
      default_binary: "cbmc",
      version_args: ["--version"],
      property_kind: "c_bounded_model_check",
    }
    BinsecRel => {
      backend,
      default_binary: "binsec",
      version_args: ["-version"],
      property_kind: "binary_relational_ct",
    }
    CryptoLine => {
      backend,
      default_binary: "cv",
      version_args: ["-version"],
      property_kind: "algebraic_and_range_soundness",
    }
    Saw => {
      backend,
      default_binary: "saw",
      version_args: ["--version"],
      property_kind: "saw_symbolic_equivalence",
    }
    Bitwuzla => {
      backend,
      default_binary: "bitwuzla",
      version_args: ["--version"],
      property_kind: "smt_qf_bv_check",
    }
  }
}

///|
/// Build the argv vector for invoking an external verifier without a shell.
pub fn build_external_command(
  backend : ImplProofBackend,
  target_path : String,
  entry_fn : String,
  extra_args : Array[String],
) -> Array[String] {
  let spec = external_tool_spec(backend)
  let argv : Array[String] = [spec.default_binary]
  match backend {
    LeanBvDecide => argv.push(target_path)
    LlvmCtSmt => argv.push(target_path)
    Cbmc => {
      argv.push(target_path)
      if entry_fn.length() > 0 {
        argv.push("--function")
        argv.push(entry_fn)
      }
      argv.push("--bounds-check")
      argv.push("--pointer-check")
      argv.push("--unsigned-overflow-check")
    }
    BinsecRel => {
      argv.push("-checkct")
      if entry_fn.length() > 0 {
        argv.push("-checkct-entrypoint")
        argv.push(entry_fn)
      }
      argv.push(target_path)
    }
    CryptoLine => {
      argv.push("-v")
      argv.push(target_path)
    }
    Saw => argv.push(target_path)
    Bitwuzla => argv.push(target_path)
  }
  for i = 0; i < extra_args.length(); i = i + 1 {
    argv.push(extra_args[i])
  }
  argv
}

///|
fn first_matching_line(text : String, needle : String) -> String {
  let lines = split_lines(text)
  for i = 0; i < lines.length(); i = i + 1 {
    let t = trim_ascii(lines[i])
    if str_contains(t, needle) {
      return t
    }
  }
  ""
}

///|
fn first_non_empty_line(text : String) -> String {
  let lines = split_lines(text)
  for i = 0; i < lines.length(); i = i + 1 {
    let t = trim_ascii(lines[i])
    if t.length() > 0 {
      return t
    }
  }
  ""
}

///|
/// Fail-closed parser for external verification backends.
/// Never produces `Proved` without an explicit positive verification marker and exit code 0.
pub fn parse_external_backend_output(
  backend : ImplProofBackend,
  exit_code : Int,
  timed_out : Bool,
  stdout : String,
  stderr : String,
) -> (ImplProofStatus, String) {
  if timed_out {
    return (
      BudgetExceeded("\{backend.canonical_name()} exceeded wall-clock timeout"),
      "",
    )
  }
  let combined = if stdout.length() > 0 && stderr.length() > 0 {
    stdout + "\n" + stderr
  } else if stderr.length() > 0 {
    stderr
  } else {
    stdout
  }
  match backend {
    LeanBvDecide => parse_lean_bv_output(exit_code, timed_out, stdout, stderr)
    LlvmCtSmt | Bitwuzla =>
      parse_smt_solver_output(exit_code, timed_out, stdout, stderr)
    Cbmc => {
      if str_contains(combined, "VERIFICATION FAILED") {
        let hit = first_matching_line(combined, "FAILURE")
        let detail = if hit.length() > 0 {
          "CBMC verification failed: \{hit}"
        } else {
          "CBMC verification failed"
        }
        return (Refuted(detail), detail)
      }
      if exit_code == 0 && str_contains(combined, "VERIFICATION SUCCESSFUL") {
        return (Proved, "")
      }
      let line = first_non_empty_line(combined)
      let diag = if line.length() > 0 {
        line
      } else {
        "CBMC exited with code \{exit_code}"
      }
      (Refuted("CBMC inconclusive/failed: \{diag}"), diag)
    }
    BinsecRel => {
      if str_contains(combined, "Program status is : insecure") ||
        str_contains(combined, "insecure") {
        let hit = first_matching_line(combined, "insecure")
        let detail = if hit.length() > 0 {
          "BINSEC/Rel CT violation: \{hit}"
        } else {
          "BINSEC/Rel reported insecure program"
        }
        return (Refuted(detail), detail)
      }
      if str_contains(combined, "Program status is : unknown") {
        return (BudgetExceeded("BINSEC/Rel returned unknown status"), "")
      }
      if exit_code == 0 && str_contains(combined, "Program status is : secure") {
        return (Proved, "")
      }
      let line = first_non_empty_line(combined)
      let diag = if line.length() > 0 {
        line
      } else {
        "BINSEC/Rel exited with code \{exit_code}"
      }
      (Refuted("BINSEC/Rel inconclusive/failed: \{diag}"), diag)
    }
    CryptoLine => {
      if str_contains(combined, "Verification failed") ||
        str_contains(combined, "Verification result:\tfalse") ||
        str_contains(combined, "Verification result: false") {
        let hit = first_matching_line(combined, "failed")
        let detail = if hit.length() > 0 {
          "CryptoLine verification failed: \{hit}"
        } else {
          "CryptoLine verification failed"
        }
        return (Refuted(detail), detail)
      }
      if exit_code == 0 &&
        (
          str_contains(combined, "Verification succeeded") ||
          str_contains(combined, "Verification result:\ttrue") ||
          str_contains(combined, "Verification result: true")
        ) {
        return (Proved, "")
      }
      let line = first_non_empty_line(combined)
      let diag = if line.length() > 0 {
        line
      } else {
        "CryptoLine exited with code \{exit_code}"
      }
      (Refuted("CryptoLine inconclusive/failed: \{diag}"), diag)
    }
    Saw => {
      if str_contains(combined, "Subgoal failed") ||
        str_contains(combined, "Proof failed") ||
        str_contains(combined, "Counterexample") {
        let hit = first_matching_line(combined, "failed")
        let detail = if hit.length() > 0 {
          "SAW proof failed: \{hit}"
        } else {
          "SAW counterexample found"
        }
        return (Refuted(detail), detail)
      }
      if exit_code == 0 &&
        (
          str_contains(combined, "Proof succeeded") ||
          str_contains(combined, "Verified")
        ) {
        return (Proved, "")
      }
      let line = first_non_empty_line(combined)
      let diag = if line.length() > 0 {
        line
      } else {
        "SAW exited with code \{exit_code}"
      }
      (Refuted("SAW inconclusive/failed: \{diag}"), diag)
    }
  }
}

///|
/// Configured tool binary paths and scratch directory for native execution.
/// Non-native targets accept the same struct and fail closed with `ToolUnavailable`.
#derive(Eq, Debug)
pub(all) struct ToolPaths {
  lean_bin : String
  clang_bin : String
  z3_bin : String
  cvc5_bin : String
  work_dir : String
  timeout_ms : Int64
}

///|
pub fn ToolPaths::default() -> ToolPaths {
  {
    lean_bin: "/home/hoskinson/.elan/bin/lean",
    clang_bin: "/usr/bin/clang",
    z3_bin: "/home/hoskinson/.local/bin/z3",
    cvc5_bin: "/home/hoskinson/.local/bin/cvc5",
    work_dir: "/mnt/ai-scratch/formal-bridge-work",
    timeout_ms: 30000L,
  }
}

///|
/// Construct a fail-closed `ToolUnavailable` receipt when an external verifier
/// binary is absent on the host. Never fabricates `Proved`.
pub fn tool_unavailable_receipt(
  obligation_id : String,
  backend : ImplProofBackend,
  target_path : String,
  target_sha256 : String,
  property_kind : String,
  reason : String,
  timestamp_utc : String,
) -> ImplProofReceipt {
  {
    obligation_id,
    backend,
    status: ToolUnavailable(reason),
    target_path,
    target_sha256,
    solver_version: "",
    property_kind,
    counterexample_summary: "",
    timestamp_utc,
  }
}
