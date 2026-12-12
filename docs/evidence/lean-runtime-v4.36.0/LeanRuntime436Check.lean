import Lean
import Std

/-! Lean 4.36.0 core check for mars-next/lib/LeanRuntime-v4.36.0.mars.
    Each entry is "kind name". The predicate per kind is the same one that
    MarsAudit.checkBudget applies (libs/mars/lean/MarsAudit.lean):
    extern -> Lean.isExtern, implemented_by -> Compiler.getImplementedBy?,
    unsafe -> ConstantInfo.isUnsafe. The name is parsed with String.toName,
    as checkBudget does. An entry is also rejected when the constant is a
    safe axiom (an unsafe axiom such as lcProof is allowed only as an unsafe
    row, see below), or when its module is outside Init, Std and Lean. -/

open Lean

def entries : List String := [
  "extern Array.emptyWithCapacity",
  "extern Array.getInternal",
  "extern Array.mk",
  "extern Array.push",
  "extern Array.size",
  "extern Array.toList",
  "extern ByteArray.emptyWithCapacity",
  "extern ByteArray.mk",
  "extern ByteArray.push",
  "extern ByteArray.size",
  "extern Char.ofNatAux",
  "extern Int.add",
  "extern Int.decEq",
  "extern Int.decLe",
  "extern Int.decLt",
  "extern Int.decNonneg",
  "extern Int.divExact",
  "extern Int.ediv",
  "extern Int.emod",
  "extern Int.mul",
  "extern Int.natAbs",
  "extern Int.neg",
  "extern Int.negSucc",
  "extern Int.ofNat",
  "extern Int.sub",
  "extern Int.tdiv",
  "extern Int.tmod",
  "extern Nat.add",
  "extern Nat.beq",
  "extern Nat.ble",
  "extern Nat.decEq",
  "extern Nat.decLe",
  "extern Nat.decLt",
  "extern Nat.div",
  "extern Nat.divExact",
  "extern Nat.gcd",
  "extern Nat.gcd._unary",
  "extern Nat.land",
  "extern Nat.log2",
  "extern Nat.mod",
  "extern Nat.modCore",
  "extern Nat.mul",
  "extern Nat.pow",
  "extern Nat.powMod",
  "extern Nat.powMod._unary",
  "extern Nat.pred",
  "extern Nat.shiftLeft",
  "extern Nat.shiftRight",
  "extern Nat.sub",
  "extern String.Internal.append",
  "extern String.hash",
  "extern String.ofByteArray",
  "extern String.ofList",
  "extern String.toByteArray",
  "extern String.utf8ByteSize",
  "extern System.Platform.getNumBits",
  "extern UInt32.ofBitVec",
  "extern UInt32.toBitVec",
  "extern UInt32.toNat",
  "extern UInt64.ofBitVec",
  "extern UInt64.ofNatLT",
  "extern UInt8.decEq",
  "extern UInt8.decLe",
  "extern UInt8.decLt",
  "extern UInt8.ofBitVec",
  "extern UInt8.ofNat",
  "extern UInt8.toBitVec",
  "extern UInt8.toNat",
  "extern USize.ofBitVec",
  "extern USize.ofNat",
  "extern USize.ofNatLT",
  "extern USize.repr",
  "extern USize.toBitVec",
  "extern USize.toNat",
  "extern mixHash",
  "extern panicCore",
  "implemented_by Lean.Name.anonymous",
  "implemented_by Lean.Name.casesOn",
  "implemented_by Lean.Name.hash",
  "implemented_by Lean.Name.num",
  "implemented_by Lean.Name.str",
  "implemented_by List.attachWith",
  "implemented_by Nat.repr",
  "unsafe Lean.Name.anonymous._override",
  "unsafe Lean.Name.casesOn._override",
  "unsafe Lean.Name.hash._override",
  "unsafe Lean.Name.num._override",
  "unsafe Lean.Name.str._override",
  "unsafe _private.Init.Data.List.Attach.0.List.attachWithImpl",
  "unsafe lcProof",
  "unsafe unsafeCast",
  "unsafe unsafeCast._proof_1"
]

def coreModule (m : Name) : Bool :=
  match m.getRoot with
  | .str .anonymous s => s == "Init" || s == "Std" || s == "Lean"
  | _ => false

#eval show CoreM Unit from do
  let env ← getEnv
  IO.println s!"LEAN_VERSION {Lean.versionString} githash {Lean.githash}"
  let mut ok := 0
  let mut bad := 0
  for e in entries do
    match e.splitOn " " with
    | [kind, name] =>
      let n := name.toName
      match env.checked.get.find? n with
      | none =>
        bad := bad + 1
        IO.println s!"REJECT {e} : missing declaration (String.toName gives {repr n})"
      | some info =>
        let modName := (env.getModuleIdxFor? n).map (fun idx => env.header.moduleNames[idx.toNat]!) |>.getD env.mainModule
        let valid := match kind with
          | "implemented_by" => (Compiler.getImplementedBy? env n).isSome
          | "extern" => isExtern env n
          | "unsafe" => info.isUnsafe
          | _ => false
        -- An axiom row is rejected, except an unsafe axiom budgeted as `unsafe`
        -- (lcProof): a kernel-checked term cannot reference an unsafe constant,
        -- so MarsAudit flags it only as `unsafe`, never as a logical axiom.
        let unsafeAx := (info matches .axiomInfo _) && kind == "unsafe" && info.isUnsafe
        if unsafeAx then IO.println s!"NOTE {e} : unsafe axiom, budgeted as unsafe only"
        let isAx := (info matches .axiomInfo _) && !unsafeAx
        if valid && !isAx && coreModule modName then
          ok := ok + 1
          IO.println s!"OK {e} module={modName}"
        else
          bad := bad + 1
          IO.println s!"REJECT {e} : kindMatches={valid} axiom={isAx} module={modName}"
    | _ =>
      bad := bad + 1
      IO.println s!"REJECT {e} : malformed"
  IO.println s!"SUMMARY entries={entries.length} ok={ok} rejected={bad}"
