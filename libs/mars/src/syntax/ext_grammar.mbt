///|
/// Formal core MARS `x-*` extension-field grammar registry (`Q10-08`).
///
/// Defines the exact set of core `x-*` extension fields recognized by the core
/// MARS grammar, their formal value types, checking effects, and allowed block kinds.
/// Domain-specific `x-*` fields (such as `x-ecdsa.assumption`) MUST NOT appear here;
/// they are registered exclusively by loaded `silverfire-domain-pack/1` records
/// (`Q10-09`, `Q10-10`, `Q10-11`).

///|
/// Formal value type for a core or domain-pack `x-*` extension field.
#derive(Eq, Debug)
pub(all) enum ExtValueType {
  StringVal
  Sha256Hex
  BoolVal
  EvidenceLevelVal
  EvidenceLaneVal
  ModuleIdent
  FilePathVal
  SymbolTarget
  EnumVal(Array[String])
}

///|
pub fn ExtValueType::to_wire_string(self : ExtValueType) -> String {
  match self {
    StringVal => "string"
    Sha256Hex => "sha256"
    BoolVal => "bool"
    EvidenceLevelVal => "evidence_level"
    EvidenceLaneVal => "evidence_lane"
    ModuleIdent => "module_ident"
    FilePathVal => "file_path"
    SymbolTarget => "symbol_target"
    EnumVal(items) => {
      let sb = StringBuilder()
      sb.write_string("enum(")
      for i = 0; i < items.length(); i = i + 1 {
        if i > 0 {
          sb.write_char('|')
        }
        sb.write_string(items[i])
      }
      sb.write_char(')')
      sb.to_string()
    }
  }
}

///|
fn ext_trim(s : String) -> String {
  s.trim().to_owned()
}

///|
/// Parse a wire-format extension value type string (`Q10-09`).
/// Rejects empty strings, unknown types, and malformed `enum(...)` declarations.
pub fn parse_ext_value_type(raw : String) -> ExtValueType? {
  let t = ext_trim(raw)
  match t {
    "string" => Some(StringVal)
    "sha256" => Some(Sha256Hex)
    "bool" => Some(BoolVal)
    "evidence_level" => Some(EvidenceLevelVal)
    "evidence_lane" => Some(EvidenceLaneVal)
    "module_ident" => Some(ModuleIdent)
    "file_path" => Some(FilePathVal)
    "symbol_target" => Some(SymbolTarget)
    _ =>
      if t.has_prefix("enum(") && t.has_suffix(")") && t.length() > 6 {
        let inner = t[5:t.length() - 1].to_owned()
        let out : Array[String] = []
        for part in inner.split("|") {
          let v = part.trim().to_owned()
          if v == "" {
            return None
          }
          out.push(v)
        }
        if out.is_empty() {
          None
        } else {
          Some(EnumVal(out))
        }
      } else {
        None
      }
  }
}

///|
/// Formal checking effect declared for a core or domain-pack `x-*` extension field.
#derive(Eq, Debug)
pub(all) enum ExtCheckingEffect {
  Informational
  PinDigest
  PinFile
  PinCode
  GateFilter
  EvidenceLane
  EvidenceCeiling
  NonUpgradableFlag
  MoonProveTarget
  MoonProveStatus
  MoonProvePrelude
  MoonProveReceipt
  WitnessMain
  ConsumerReceipt
  GapWaiver
  TrustAssumptionBinding
}

///|
pub fn ExtCheckingEffect::to_wire_string(self : ExtCheckingEffect) -> String {
  match self {
    Informational => "informational"
    PinDigest => "pin-digest"
    PinFile => "pin-file"
    PinCode => "pin-code"
    GateFilter => "gate-filter"
    EvidenceLane => "evidence-lane"
    EvidenceCeiling => "evidence-ceiling"
    NonUpgradableFlag => "non-upgradable-flag"
    MoonProveTarget => "moonprove-target"
    MoonProveStatus => "moonprove-status"
    MoonProvePrelude => "moonprove-prelude"
    MoonProveReceipt => "moonprove-receipt"
    WitnessMain => "witness-main"
    ConsumerReceipt => "consumer-receipt"
    GapWaiver => "gap-waiver"
    TrustAssumptionBinding => "trust-assumption-binding"
  }
}

///|
/// Parse a wire-format extension checking effect (`Q10-09`).
/// Rejects empty or unrecognized checking effect declarations.
pub fn parse_ext_checking_effect(raw : String) -> ExtCheckingEffect? {
  match ext_trim(raw) {
    "informational" => Some(Informational)
    "pin-digest" => Some(PinDigest)
    "pin-file" => Some(PinFile)
    "pin-code" => Some(PinCode)
    "gate-filter" => Some(GateFilter)
    "evidence-lane" => Some(EvidenceLane)
    "evidence-ceiling" => Some(EvidenceCeiling)
    "non-upgradable-flag" => Some(NonUpgradableFlag)
    "moonprove-target" => Some(MoonProveTarget)
    "moonprove-status" => Some(MoonProveStatus)
    "moonprove-prelude" => Some(MoonProvePrelude)
    "moonprove-receipt" => Some(MoonProveReceipt)
    "witness-main" => Some(WitnessMain)
    "consumer-receipt" => Some(ConsumerReceipt)
    "gap-waiver" => Some(GapWaiver)
    "trust-assumption-binding" => Some(TrustAssumptionBinding)
    _ => None
  }
}

///|
/// Grammar production entry for a core `x-*` extension field (`Q10-08`).
#derive(Eq, Debug)
pub(all) struct CoreExtFieldDef {
  name : String
  value_type : ExtValueType
  checking_effect : ExtCheckingEffect
  allowed_blocks : Array[String]
  description : String
}

///|
/// Validate lexical syntax of a namespaced `x-*.*` extension field key.
pub fn is_valid_namespaced_ext_key(key : String) -> Bool {
  if !key.has_prefix("x-") || key.length() < 5 {
    return false
  }
  let mut dot_pos = -1
  for i = 2; i < key.length(); i = i + 1 {
    let cu = key.code_unit_at(i).to_int()
    if cu == 0x2E {
      if i == 2 || i == key.length() - 1 {
        return false
      }
      if i > 0 && key.code_unit_at(i - 1).to_int() == 0x2E {
        return false
      }
      if dot_pos < 0 {
        dot_pos = i
      }
    } else {
      let is_alnum = (cu >= 0x61 && cu <= 0x7A) ||
        (cu >= 0x41 && cu <= 0x5A) ||
        (cu >= 0x30 && cu <= 0x39)
      let is_sep = cu == 0x2D || cu == 0x5F
      if !is_alnum && !is_sep {
        return false
      }
    }
  }
  dot_pos > 2
}

///|
fn is_valid_module_ident(s : String) -> Bool {
  if s.length() == 0 {
    return false
  }
  for i = 0; i < s.length(); i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    let is_alpha = (cu >= 0x61 && cu <= 0x7A) ||
      (cu >= 0x41 && cu <= 0x5A) ||
      cu == 0x5F
    let is_digit = cu >= 0x30 && cu <= 0x39
    if i == 0 && !is_alpha {
      return false
    }
    if !is_alpha && !is_digit {
      return false
    }
  }
  true
}

///|
fn is_lower_hex_64(s : String) -> Bool {
  if s.length() != 64 {
    return false
  }
  for i = 0; i < 64; i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    let is_digit = cu >= 0x30 && cu <= 0x39
    let is_hex = cu >= 0x61 && cu <= 0x66
    if !is_digit && !is_hex {
      return false
    }
  }
  true
}

///|
fn has_ctrl_chars(s : String) -> Bool {
  for i = 0; i < s.length(); i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu == 0 || cu == 0x0A || cu == 0x0D {
      return true
    }
  }
  false
}

///|
/// Validate an unquoted extension-field value against its formal `ExtValueType`.
pub fn validate_ext_value_type(
  ty : ExtValueType,
  raw_value : String,
) -> Result[Unit, String] {
  match ty {
    StringVal =>
      if raw_value.length() == 0 {
        Err("expected non-empty string value")
      } else {
        Ok(())
      }
    Sha256Hex =>
      if is_lower_hex_64(raw_value) {
        Ok(())
      } else {
        Err("expected 64 lowercase hexadecimal SHA-256 characters")
      }
    BoolVal =>
      if raw_value == "true" || raw_value == "false" {
        Ok(())
      } else {
        Err("expected boolean literal 'true' or 'false'")
      }
    EvidenceLevelVal =>
      if raw_value == "L0" ||
        raw_value == "L1" ||
        raw_value == "L2" ||
        raw_value == "L3" {
        Ok(())
      } else {
        Err("expected evidence level L0, L1, L2, or L3")
      }
    EvidenceLaneVal =>
      if raw_value.length() == 0 || has_ctrl_chars(raw_value) {
        Err("expected non-empty evidence lane identifier")
      } else {
        Ok(())
      }
    ModuleIdent =>
      if is_valid_module_ident(raw_value) {
        Ok(())
      } else {
        Err("expected valid Quint/MARS module identifier")
      }
    FilePathVal =>
      if raw_value.length() == 0 || has_ctrl_chars(raw_value) {
        Err("expected non-empty file path")
      } else {
        Ok(())
      }
    SymbolTarget =>
      if raw_value.length() == 0 || has_ctrl_chars(raw_value) {
        Err("expected non-empty symbol target")
      } else {
        Ok(())
      }
    EnumVal(allowed) => {
      for item in allowed {
        if raw_value == item {
          return Ok(())
        }
      }
      Err("value '" + raw_value + "' is not in " + ty.to_wire_string())
    }
  }
}

///|
/// Authoritative core MARS grammar registry of all built-in `x-*` extension fields (`Q10-08`).
/// Strictly domain-neutral: ZERO crypto/cardano/product fields appear here.
pub fn core_mars_ext_grammar() -> Array[CoreExtFieldDef] {
  [
    {
      name: "x-witness.main",
      value_type: ModuleIdent,
      checking_effect: WitnessMain,
      allowed_blocks: ["quint"],
      description: "Quint main module name for witness reachability simulation",
    },
    {
      name: "x-code-pin.file",
      value_type: FilePathVal,
      checking_effect: PinCode,
      allowed_blocks: ["requirement", "statement"],
      description: "Pinned implementation source file path",
    },
    {
      name: "x-code-pin.sha256",
      value_type: Sha256Hex,
      checking_effect: PinCode,
      allowed_blocks: ["requirement", "statement"],
      description: "SHA-256 digest of pinned implementation source file",
    },
    {
      name: "x-code-pin.symbol",
      value_type: SymbolTarget,
      checking_effect: PinCode,
      allowed_blocks: ["requirement", "statement"],
      description: "Pinned implementation symbol name",
    },
    {
      name: "x-code-pin.receipt-input-sha256",
      value_type: Sha256Hex,
      checking_effect: PinCode,
      allowed_blocks: ["requirement", "statement"],
      description: "Receipt input SHA-256 binding for code_pin parity",
    },
    {
      name: "x-moonprove.target",
      value_type: SymbolTarget,
      checking_effect: MoonProveTarget,
      allowed_blocks: ["requirement", "statement"],
      description: "MoonBit moon prove target file::symbol",
    },
    {
      name: "x-moonprove.status",
      value_type: StringVal,
      checking_effect: MoonProveStatus,
      allowed_blocks: ["requirement", "statement"],
      description: "MARS 1.0 moon prove status metadata (computed in 1.1)",
    },
    {
      name: "x-moonprove.prelude",
      value_type: EnumVal(["default", "machine-int", "both"]),
      checking_effect: MoonProvePrelude,
      allowed_blocks: ["requirement", "statement"],
      description: "MoonBit moon prove prelude selector",
    },
    {
      name: "x-moonprove.receipt",
      value_type: FilePathVal,
      checking_effect: MoonProveReceipt,
      allowed_blocks: ["requirement", "statement", "evidence"],
      description: "MoonBit moon prove receipt artifact path",
    },
    {
      name: "x-consumer.receipt",
      value_type: FilePathVal,
      checking_effect: ConsumerReceipt,
      allowed_blocks: ["requirement", "statement"],
      description: "Consumer USES ANY evidence receipt file path",
    },
    {
      name: "x-consumer.receipt-sha256",
      value_type: Sha256Hex,
      checking_effect: PinDigest,
      allowed_blocks: ["requirement", "statement"],
      description: "SHA-256 digest of consumer evidence receipt",
    },
    {
      name: "x-consumer.base-receipt",
      value_type: FilePathVal,
      checking_effect: ConsumerReceipt,
      allowed_blocks: ["requirement", "statement"],
      description: "Consumer verified backend base receipt file path",
    },
    {
      name: "x-consumer.base-receipt-sha256",
      value_type: Sha256Hex,
      checking_effect: PinDigest,
      allowed_blocks: ["requirement", "statement"],
      description: "SHA-256 digest of consumer verified backend base receipt",
    },
    {
      name: "x-evidence.lane",
      value_type: EvidenceLaneVal,
      checking_effect: EvidenceLane,
      allowed_blocks: [],
      description: "Declared assurance evidence lane under the core lattice",
    },
    {
      name: "x-lane",
      value_type: EvidenceLaneVal,
      checking_effect: EvidenceLane,
      allowed_blocks: [],
      description: "Legacy core alias for x-evidence.lane",
    },
    {
      name: "x-evidence.upgradable",
      value_type: BoolVal,
      checking_effect: NonUpgradableFlag,
      allowed_blocks: [],
      description: "Explicit non-upgradability flag for bounded/empirical rows",
    },
    {
      name: "x-evidence.ceiling",
      value_type: EvidenceLevelVal,
      checking_effect: EvidenceCeiling,
      allowed_blocks: [],
      description: "Declared evidence ceiling tier (L0..L3) for a row",
    },
    {
      name: "x-evidence.gap-waiver",
      value_type: StringVal,
      checking_effect: GapWaiver,
      allowed_blocks: ["requirement", "statement"],
      description: "Recorded gap waiver justification",
    },
    {
      name: "x-gap-waiver",
      value_type: StringVal,
      checking_effect: GapWaiver,
      allowed_blocks: ["requirement", "statement"],
      description: "Legacy core alias for x-evidence.gap-waiver",
    },
    {
      name: "x-input.file",
      value_type: FilePathVal,
      checking_effect: PinFile,
      allowed_blocks: [],
      description: "Companion input artifact file path",
    },
    {
      name: "x-input.path",
      value_type: FilePathVal,
      checking_effect: PinFile,
      allowed_blocks: [],
      description: "Companion input artifact path alias",
    },
    {
      name: "x-input.sha256",
      value_type: Sha256Hex,
      checking_effect: PinDigest,
      allowed_blocks: [],
      description: "SHA-256 digest of companion input artifact",
    },
    {
      name: "x-receipt.file",
      value_type: FilePathVal,
      checking_effect: PinFile,
      allowed_blocks: [],
      description: "Companion receipt artifact file path",
    },
    {
      name: "x-receipt.path",
      value_type: FilePathVal,
      checking_effect: PinFile,
      allowed_blocks: [],
      description: "Companion receipt artifact path alias",
    },
    {
      name: "x-receipt.sha256",
      value_type: Sha256Hex,
      checking_effect: PinDigest,
      allowed_blocks: [],
      description: "SHA-256 digest of companion receipt artifact",
    },
    {
      name: "x-receipt.default-receipt",
      value_type: FilePathVal,
      checking_effect: PinFile,
      allowed_blocks: [],
      description: "Default-prelude proof receipt artifact path",
    },
    {
      name: "x-receipt.default-receipt-sha256",
      value_type: Sha256Hex,
      checking_effect: PinDigest,
      allowed_blocks: [],
      description: "SHA-256 digest of default-prelude proof receipt",
    },
    {
      name: "x-council.id",
      value_type: StringVal,
      checking_effect: Informational,
      allowed_blocks: [],
      description: "Council requirement identifier cross-reference",
    },
    {
      name: "x-council.erratum",
      value_type: StringVal,
      checking_effect: Informational,
      allowed_blocks: [],
      description: "Council erratum annotation",
    },
    {
      name: "x-owner.ruling",
      value_type: StringVal,
      checking_effect: Informational,
      allowed_blocks: [],
      description: "Owner ruling identifier governing this obligation",
    },
    {
      name: "x-release.minimum_set",
      value_type: BoolVal,
      checking_effect: GateFilter,
      allowed_blocks: [],
      description: "Marks obligation as part of the minimum release gate set",
    },
    {
      name: "x-case.name",
      value_type: StringVal,
      checking_effect: GateFilter,
      allowed_blocks: ["requirement", "statement"],
      description: "Declares a named discharge case for per-case row coverage (Q14-21)",
    },
    {
      name: "x-case.proof",
      value_type: StringVal,
      checking_effect: GateFilter,
      allowed_blocks: ["requirement", "statement", "evidence"],
      description: "Explicitly binds a covering proof id to named row case(s) (Q14-22)",
    },
    {
      name: "x-ffi.contract",
      value_type: StringVal,
      checking_effect: GateFilter,
      allowed_blocks: ["requirement", "statement"],
      description: "Names the FFIBoundary foreign contract row bound to a MoonBit FFI declaration (Q12-01)",
    },
    {
      name: "x-ffi.symbol",
      value_type: SymbolTarget,
      checking_effect: PinCode,
      allowed_blocks: ["requirement", "statement"],
      description: "Names the linked Jasmin/C-ABI symbol covered by an FFIBoundary foreign contract (Q12-01)",
    },
  ]
}

///|
/// Lookup a core `x-*` extension field definition in the MARS grammar (`Q10-08`).
pub fn lookup_core_ext_field(name : String) -> CoreExtFieldDef? {
  for def in core_mars_ext_grammar() {
    if def.name == name {
      return Some(def)
    }
  }
  None
}

///|
/// Return true iff `name` is defined in the core MARS grammar (`Q10-08`).
pub fn is_core_ext_field(name : String) -> Bool {
  lookup_core_ext_field(name) is Some(_)
}

///|
/// Grammar completeness check (`Q10-08` negative control):
/// Verifies that every core `x-*` field read by the checker is defined in
/// `core_mars_ext_grammar()`. Fails closed if any checker-handled core field
/// is missing from the formal core grammar.
pub fn audit_core_ext_grammar_completeness(
  checker_handled_fields : Array[String],
) -> Result[Unit, String] {
  let missing : Array[String] = []
  for f in checker_handled_fields {
    if !is_core_ext_field(f) {
      missing.push(f)
    }
  }
  if missing.is_empty() {
    Ok(())
  } else {
    let sb = StringBuilder()
    sb.write_string("Q10-08: undefined core x-* field(s) read by checker: ")
    for i = 0; i < missing.length(); i = i + 1 {
      if i > 0 {
        sb.write_string(", ")
      }
      sb.write_string(missing[i])
    }
    Err(sb.to_string())
  }
}
