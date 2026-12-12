import Lean

/-! MARS fidelity and trust checks for Lean 4.36.0. See MARS-TRUST-MODEL.md for the driver. -/

open Lean

namespace MarsAudit

private def standardAxioms : List Name := [``propext, ``Classical.choice, ``Quot.sound]

private def lookup (env : Environment) (n : Name) : Except String ConstantInfo :=
  match env.checked.get.find? n with
  | some info => .ok info
  | none => .error s!"missing declaration {n}"

private def expectedType (env : Environment) (n : Name) : Except String (List Name × Expr) := do
  let .defnInfo info ← lookup env n | throw s!"expected a type definition at {n}"
  let .ok sort := Kernel.whnf env {} info.type | throw s!"cannot reduce the sort of {n}"
  unless sort.isSort do throw s!"expected a proposition or type at {n}"
  return (info.levelParams, info.value)

private def checkType (env : Environment) (actual expected : Name) : Except String Unit := do
  let info ← lookup env actual
  let (params, target) ← expectedType env expected
  let ty ←
    if params.length == info.levelParams.length then
      pure (info.instantiateTypeLevelParams (params.map Level.param))
    else if params.isEmpty && !info.levelParams.isEmpty then
      pure (info.instantiateTypeLevelParams (info.levelParams.map fun _ => Level.zero))
    else
      throw s!"universe arity differs for {actual} and {expected}"
  unless Kernel.isDefEqGuarded env {} ty target do
    throw s!"type mismatch for {actual} against {expected}"

/-- Lean lowers a recursive partial function to an opaque constant and a companion. -/
private def partialBody? (env : Environment) (info : ConstantInfo) : Option ConstantInfo := do
  let .opaqueInfo _ := info | none
  let body ← env.checked.get.find? (Compiler.mkUnsafeRecName info.name)
  guard body.isPartial
  return body

private def checkBudget (env : Environment) (budget : List String) : Except String Unit := do
  if budget.eraseDups.length != budget.length then throw "duplicate trust allowance"
  for entry in budget do
    match entry.splitOn " " with
    | ["compiler", "Lean.ofReduceBool"] => pure ()
    | [kind, name] =>
      let n := name.toName
      let info ← lookup env n
      let valid := match kind with
        | "axiom" => (info matches .axiomInfo _)
        | "implemented_by" => (Compiler.getImplementedBy? env n).isSome
        | "extern" => isExtern env n
        | "unsafe" => info.isUnsafe
        | "partial" => info.isPartial || (partialBody? env info).isSome
        | _ => false
      unless valid && n != ``sorryAx && n != `Lean.ofReduceBool do
        throw s!"invalid trust allowance {entry}"
    | _ => throw s!"malformed trust allowance {entry}"

private def validateDenials (forbidden : List String) : Except String Unit := do
  let kinds := ["dependency", "module", "axiom", "extern", "implemented_by", "partial", "unsafe"]
  for entry in forbidden do
    match entry.splitOn " " with
    | ["compiler", "Lean.ofReduceBool"] => pure ()
    | [kind, name] =>
      unless kinds.contains kind && !name.toName.isAnonymous do
        throw s!"invalid trust prohibition {entry}"
    | _ => throw s!"malformed trust prohibition {entry}"

/-- Lean 4.36 codegen for constructor indices (lean4 PR #15407, `Lean/Meta/Constructions/CtorIdx.lean`,
    `mkCtorIdx` and `mkCtorIdxImpl`): for a multi-constructor inductive `T`, `T.ctorIdx` keeps its
    4.35 kernel value (a `T.casesOn` definition) and gains `@[implemented_by T.ctorIdx._impl]`; the
    unsafe `_impl` body is exactly `fun .. x => @getObjTagNat _ (T ..) x`, and `getObjTagNat` is the
    core primitive `@[extern "lean_obj_tag_nat"] unsafe opaque` in `Init/Prelude.lean`. These are
    compiler implementation attributes on a kernel-unchanged definition, so they are not trust,
    exactly as `collectAxioms` (and therefore `spec/ProofAudit.lean`) already treats them.
    The exemption is verified from the declarations, never from the name alone: `T` must be an
    inductive with more than one constructor, the `implemented_by` target of `T.ctorIdx` must be
    exactly `T.ctorIdx._impl`, that `_impl` must have the same type as `T.ctorIdx`, be unsafe with
    no extern attribute and opaque hints, and its value must be structurally the compiler-produced
    body (binders matching the type, returning `getObjTagNat` applied to the inductive type built
    from the outer binders and to the last binder). Only one flag is exempt: `implemented_by` on a
    verified `T.ctorIdx`. Its replacement is not added to the budget traversal at all, so the
    `_impl` and `getObjTagNat` are never visited on behalf of that edge and carry no exemption of
    their own: any declaration reached through an ordinary edge is flagged by the ordinary rules,
    whatever else is in the closure, and no exemption decision depends on visit order or on a
    shared visited set. A second, separate traversal over the replacement closure of verified
    pairs, with its own visited set, checks forbidden entries only, so an explicit ledger denial
    still wins. Every other flag at a matching name, a one-constructor type, and any user-declared
    extern, `implemented_by` or unsafe declaration at a matching name is still flagged. -/
private def forallBinderTypes : Expr → List Expr × Expr
  | .forallE _ dom body _ =>
    let (rest, result) := forallBinderTypes body
    (dom :: rest, result)
  | e => ([], e)

private def lambdaBinders : Expr → List (Name × Expr × BinderInfo) × Expr
  | .lam name dom body info =>
    let (rest, result) := lambdaBinders body
    ((name, dom, info) :: rest, result)
  | e => ([], e)

/-- Structural comparison against the body `mkCtorIdxImpl` produces: lambdas over exactly the
    binders of the declaration type, returning `@getObjTagNat _ (T p...) x` where `x` is the last
    binder and the `p...` are the outer binders in order. -/
private def isCompilerCtorIdxBody (indName : Name) (type value : Expr) : Bool :=
  let (binders, body) := lambdaBinders value
  let (binderTypes, _) := forallBinderTypes type
  if binders.isEmpty || binders.length != binderTypes.length then
    false
  else if !(binders.zip binderTypes).all (fun (binder, binderType) => binder.2.1 == binderType) then
    false
  else
    match body with
    | .app (.app (.const fnName levels) indArg) (.bvar 0) =>
      fnName == `getObjTagNat && levels.length == 1 &&
        (match indArg.getAppFn with
         | .const n _ => n == indName
         | _ => false) &&
        indArg.getAppArgs.size == binders.length - 1 &&
        (indArg.getAppArgs.toList.zipIdx.all
          (fun (arg, i) => arg == .bvar (binders.length - 1 - i)))
    | _ => false

/-- Returns `T.ctorIdx._impl` only when the full compiler-generated relationship for `T.ctorIdx`
    is verified from the declarations in `env`; otherwise `none`. -/
private def verifiedCtorIdxImpl (env : Environment) (ctorIdxName : Name) : Option Name := do
  let indVal ← Lean.isCtorIdxCore? env ctorIdxName
  guard (indVal.ctors.length > 1)
  let implName := Name.mkStr ctorIdxName "_impl"
  guard (Compiler.getImplementedBy? env ctorIdxName == some implName)
  let .defnInfo ctorInfo ← env.find? ctorIdxName | none
  let .defnInfo implInfo ← env.find? implName | none
  guard (implInfo.safety == .unsafe)
  guard (implInfo.hints matches .opaque)
  guard (!isExtern env implName)
  guard (ctorInfo.type == implInfo.type)
  guard (ctorInfo.levelParams == implInfo.levelParams)
  guard (isCompilerCtorIdxBody indVal.name implInfo.type implInfo.value)
  return implName

/-- The only exemption: the `implemented_by` flag on a verified `T.ctorIdx`. -/
private def isExemptFlag (env : Environment) (n : Name) (kind : String) : Bool :=
  kind == "implemented_by" && (verifiedCtorIdxImpl env n).isSome

/-- Visit both kernel term dependencies and the replacement selected by the compiler. -/
private def inspect (env : Environment) (roots : List Name) (axioms : NameSet)
    (budget forbidden : List String) :
    Except String (Array String) := do
  checkBudget env budget
  validateDenials forbidden
  let mut pending : List Name := roots
  let mut seen : NameSet := {}
  let mut used : Array String := #[]
  let mut denied : Array String := #[]
  -- Replacements of verified ctorIdx pairs, collected for the separate denial traversal.
  -- They are never added to this budget traversal.
  let mut denyRoots : List Name := []
  repeat
    let n :: rest := pending | break
    pending := rest
    if seen.contains n then continue
    seen := seen.insert n
    let info ← lookup env n
    if forbidden.contains s!"dependency {n}" then throw s!"forbidden dependency {n}"
    let modName := (env.getModuleIdxFor? n).map
      (fun idx => env.header.moduleNames[idx.toNat]!) |>.getD env.mainModule
    if forbidden.contains s!"module {modName}" then throw s!"forbidden module {modName} at {n}"
    let mut flags : Array (String × String) := #[]
    if n == ``sorryAx then throw "forbidden sorryAx"
    if n == `Lean.ofReduceBool then
      unless (env.getModuleIdxFor? n).isSome &&
          env.getModuleIdxFor? n == env.getModuleIdx? `Init.Core do
        throw "unexpected origin for Lean.ofReduceBool"
      flags := flags.push ("compiler", s!"compiler {n}")
    else if (info matches .axiomInfo _) && (axioms.contains n || !info.isUnsafe) then
      flags := flags.push ("axiom", s!"axiom {n}")
      -- A generated native axiom needs *both* its exact budget entry and compiler permission.
      if n.toString.contains "._native.native_decide." || n.toString.contains "._native.bv_decide." then
        flags := flags.push ("compiler", "compiler Lean.ofReduceBool")
    if let some replacement := Compiler.getImplementedBy? env n then
      flags := flags.push ("implemented_by", s!"implemented_by {n}")
      match verifiedCtorIdxImpl env n with
      | some impl =>
        -- Verified generated pair: charge no budget for this edge and do not visit its
        -- replacement here. The denial traversal below inspects that closure separately.
        denyRoots := impl :: denyRoots
      | none =>
        pending := replacement :: pending
    if isExtern env n then flags := flags.push ("extern", s!"extern {n}")
    if info.isUnsafe then flags := flags.push ("unsafe", s!"unsafe {n}")
    if let some body := partialBody? env info then
      flags := flags.push ("partial", s!"partial {n}")
      pending := (body.getUsedConstantsAsSet.toList.filter (· != body.name)) ++ pending
    else if info.isPartial then
      flags := flags.push ("partial", s!"partial {n}")
    for (kind, f) in flags do
      if forbidden.contains f then throw s!"forbidden trust: {f}"
      if isExemptFlag env n kind then continue
      used := used.push f
      unless (standardAxioms.contains n && f == s!"axiom {n}") || budget.contains f do
        denied := denied.push f
    pending := info.getUsedConstantsAsSet.toList ++ pending
  -- Second, separate traversal over the replacement closure of verified pairs. It has its
  -- own visited set and checks forbidden entries only, so an explicit denial still wins
  -- without charging any budget and without affecting the traversal above.
  let mut denyPending : List Name := denyRoots
  let mut denySeen : NameSet := {}
  repeat
    let n :: rest := denyPending | break
    denyPending := rest
    if denySeen.contains n then continue
    denySeen := denySeen.insert n
    let info ← lookup env n
    if forbidden.contains s!"dependency {n}" then throw s!"forbidden dependency {n}"
    let modName := (env.getModuleIdxFor? n).map
      (fun idx => env.header.moduleNames[idx.toNat]!) |>.getD env.mainModule
    if forbidden.contains s!"module {modName}" then throw s!"forbidden module {modName} at {n}"
    if n == ``sorryAx then throw "forbidden sorryAx"
    let mut dflags : Array String := #[]
    if n == `Lean.ofReduceBool then
      dflags := dflags.push s!"compiler {n}"
    else if (info matches .axiomInfo _) && (axioms.contains n || !info.isUnsafe) then
      dflags := dflags.push s!"axiom {n}"
      if n.toString.contains "._native.native_decide." || n.toString.contains "._native.bv_decide." then
        dflags := dflags.push "compiler Lean.ofReduceBool"
    if let some replacement := Compiler.getImplementedBy? env n then
      dflags := dflags.push s!"implemented_by {n}"
      denyPending := replacement :: denyPending
    if isExtern env n then dflags := dflags.push s!"extern {n}"
    if info.isUnsafe then dflags := dflags.push s!"unsafe {n}"
    if let some body := partialBody? env info then
      dflags := dflags.push s!"partial {n}"
      denyPending := (body.getUsedConstantsAsSet.toList.filter (· != body.name)) ++ denyPending
    else if info.isPartial then
      dflags := dflags.push s!"partial {n}"
    for f in dflags do
      if forbidden.contains f then throw s!"forbidden trust: {f}"
    denyPending := info.getUsedConstantsAsSet.toList ++ denyPending
  unless denied.isEmpty do
    throw s!"unbudgeted trust: {String.intercalate ", " (denied.toList.mergeSort)}"
  -- Check Lean's separately collected logical closure even when the caller inspected an owed type.
  for n in axioms.toList do
    let permission := if n == `Lean.ofReduceBool then "compiler Lean.ofReduceBool" else s!"axiom {n}"
    unless n != ``sorryAx && !forbidden.contains permission &&
        (standardAxioms.contains n || budget.contains permission) do
      throw s!"unbudgeted axiom {n}"
  return used.qsort (· < ·)

/-- Each manifest entry represents one proof, law, witness, countermodel or open obligation. -/
structure Entry where
  row : String
  expected : String
  status : String
  actual : Option String := none
  productionModule : Option String := none
  productionSymbol : Option String := none
  allow : List String := []
  deny : List String := []

instance : FromJson Entry where
  fromJson? json := do
    let fields ← json.getObj?
    for (name, _) in fields.toList do
      unless ["row", "expected", "status", "actual", "allow", "deny", "productionModule", "productionSymbol"].contains name do
        throw s!"unknown audit field {name}"
    let row ← json.getObjValAs? String "row"
    let expected ← json.getObjValAs? String "expected"
    let status ← json.getObjValAs? String "status"
    let actual ← (fields.get? "actual").mapM fromJson?
    let allow ← (fields.get? "allow").mapM fromJson?
    let deny ← (fields.get? "deny").mapM fromJson?
    if row.isEmpty || expected.isEmpty then throw "empty audit row or expected declaration"
    let productionModule ← (fields.get? "productionModule").mapM fromJson?
    let productionSymbol ← (fields.get? "productionSymbol").mapM fromJson?
    return { row, expected, status, actual, productionModule, productionSymbol, allow := allow.getD [], deny := deny.getD [] }

/-- Implementation-lane kernel audit: checks exact definitional type equality
    (`checkType env actual target`), enforces the strict axiom allow-list
    `[propext, Classical.choice, Quot.sound]` ONLY (rejecting `sorryAx`,
    `Lean.ofReduceBool`, `Lean.trustCompiler`, `_native.bv_decide.*`,
    `_native.native_decide.*`, and all custom axioms), and rejects any
    `extern`/`implemented_by`/`unsafe`/`partial` outside Lean's core `Init` prelude. -/
private def checkImpl (env : Environment) (row : String) (actual target : Name) : CoreM String := do
  if env.header.isModule then
    throwError "MARS {row}: run the audit in a driver with full private imports"
  let run {α} (result : Except String α) : CoreM α :=
    match result with
    | .ok a => pure a
    | .error err => throwError "MARS {row}: {err}"
  run (checkType env actual target)
  let (_, expectedExpr) ← run (expectedType env target)
  let nonTrivial : CoreM Unit :=
    Meta.MetaM.run' <| Meta.withTransparency .all do
      Meta.forallTelescopeReducing expectedExpr fun _ codomain => do
        let cWhnf ← Meta.whnf codomain
        if ← Meta.isDefEq cWhnf (mkConst ``True) then
          throwError "MARS {row}: trivial True conclusion is forbidden"
        if cWhnf.isAppOfArity ``Eq 3 || cWhnf.isAppOfArity ``Iff 2 then
          let args := cWhnf.getAppArgs
          if ← Meta.isDefEq args[args.size - 2]! args.back! then
            throwError "MARS {row}: trivial reflexive conclusion is forbidden"
  nonTrivial
  let proofAxioms ← collectAxioms actual
  let expectedAxioms ← collectAxioms target
  let allAxioms := (proofAxioms ++ expectedAxioms).toList.eraseDups
  for ax in allAxioms do
    unless standardAxioms.contains ax do
      throwError "MARS {row}: forbidden axiom {ax} (only [propext, Classical.choice, Quot.sound] permitted)"
  let mut pending : List Name := [actual, target]
  let mut seen : NameSet := {}
  repeat
    let n :: rest := pending | break
    pending := rest
    if seen.contains n then continue
    seen := seen.insert n
    let info ← run (lookup env n)
    if n == ``sorryAx then throwError "MARS {row}: forbidden sorryAx"
    if n == `Lean.ofReduceBool || n == `Lean.trustCompiler then
      throwError "MARS {row}: forbidden compiler trust {n}"
    if (info matches .axiomInfo _) && !standardAxioms.contains n then
      throwError "MARS {row}: forbidden axiom {n}"
    let modName := (env.getModuleIdxFor? n).map
      (fun idx => env.header.moduleNames[idx.toNat]!) |>.getD env.mainModule
    let inInit := modName.getRoot == `Init
    if !inInit then
      if let some replacement := Compiler.getImplementedBy? env n then
        throwError "MARS {row}: forbidden implemented_by {n} -> {replacement}"
      if isExtern env n then
        throwError "MARS {row}: forbidden extern {n}"
      if info.isUnsafe then
        throwError "MARS {row}: forbidden unsafe {n}"
      if info.isPartial || (partialBody? env info).isSome then
        throwError "MARS {row}: forbidden partial {n}"
    pending := info.getUsedConstantsAsSet.toList ++ pending
  return s!"CHECKED-IMPL {row} {actual} against {target} axioms={proofAxioms}"

/-- An expected implementation result cannot call the subject through a helper. -/
private def dependsOn (env : Environment) (expr : Expr) (subject : Name) : Bool := Id.run do
  let mut pending := expr.getUsedConstants.toList
  let mut seen : NameSet := {}
  repeat
    let n :: rest := pending | break
    pending := rest
    if n == subject then return true
    if seen.contains n then continue
    seen := seen.insert n
    if let some info := env.find? n then
      pending := info.getUsedConstantsAsSet.toList ++ pending
  return false

private def check (env : Environment) (e : Entry) : CoreM String := do
  if env.header.isModule then
    throwError "MARS {e.row}: run the audit in a driver with full private imports"
  let target := e.expected.toName
  let run {α} (result : Except String α) : CoreM α :=
    match result with
    | .ok a => pure a
    | .error err => throwError "MARS {e.row}: {err}"
  let (_, ty) ← run (expectedType env target)
  let expectedAxioms ← collectAxioms target
  match e.status, e.actual with
  | "owed", none =>
    discard <| run (inspect env [target] (.ofList expectedAxioms.toList) e.allow e.deny)
    let display ← Meta.MetaM.run' (Meta.ppExpr ty)
    return s!"OWED {e.row} {e.expected} : {display}"
  | "bound", some name =>
    let actual := name.toName
    run (checkType env actual target)
    match e.productionModule, e.productionSymbol with
    | none, none => pure ()
    | some mod, some sym =>
      let n := sym.toName
      let owner := (env.getModuleIdxFor? n).map fun i => env.header.moduleNames[i.toNat]!
      unless owner == some mod.toName do throwError "production declaration {n} must belong to {mod}"
      let .defnInfo info ← getConstInfo n | throwError "production declaration {n} must be executable"
      unless info.safety == .safe && !isNoncomputable env n && !isExtern env n && (Compiler.getImplementedBy? env n).isNone do
        throwError "production declaration {n} must have a safe Lean implementation"
      discard <| checkImpl env e.row actual target
      Meta.MetaM.run' do
        Meta.forallTelescopeReducing ty fun binders body => do
          for binder in binders do
            let domain ← Meta.inferType binder
            if ← Meta.isProp domain then
              throwError "direct production credit requires an unconditional equation over data"
          let proposition ← Meta.whnf body
          unless proposition.isAppOfArity ``Eq 3 do throwError "production contract must specify a result equality"
          let sides := proposition.getAppArgs
          let call := sides[1]!
          let resultType ← Meta.whnf (← Meta.inferType call)
          if resultType.isSort || (← Meta.isProp resultType) || resultType.isForall then
            throwError "production contract must compare an observable data result"
          unless call.getAppFn.isConstOf n do throwError "production contract must compare the result of {n}"
          if dependsOn env sides[2]! n then
            throwError "production contract must specify an independent expected result"
    | _, _ => throwError "incomplete production binding"
    let proofAxioms ← collectAxioms actual
    let axioms := NameSet.ofList (proofAxioms ++ expectedAxioms).toList
    let trust ← run (inspect env [actual, target] axioms e.allow e.deny)
    return s!"CHECKED {e.row} {name} against {e.expected} axioms={proofAxioms} trust={trust}"
  | _, _ => throwError "MARS {e.row}: invalid obligation status or actual declaration"

syntax marsTrustList := &"allow" "[" str,* "]"
syntax marsDenyList := &"deny" "[" str,* "]"

private def trustList (arg : Option Syntax) : List String :=
  arg.map (fun vals => vals[2].getSepArgs.toList.map (·.isStrLit?.get!)) |>.getD []

open Elab Command in
elab "#mars_audit " row:str actual:ident " against " expected:ident
    xs:(marsTrustList)? ds:(marsDenyList)? : command => do
  let name ← liftCoreM <| realizeGlobalConstNoOverloadWithInfo actual
  let target ← liftCoreM <| realizeGlobalConstNoOverloadWithInfo expected
  let result ← liftCoreM <| check (← getEnv) {
    row := row.getString, actual := some name.toString, expected := target.toString,
    status := "bound", allow := trustList (xs.map (·.raw)), deny := trustList (ds.map (·.raw)) }
  logInfo result

open Elab Command in
elab "#mars_audit_impl " row:str actual:ident " against " expected:ident : command => do
  let name ← liftCoreM <| realizeGlobalConstNoOverloadWithInfo actual
  let target ← liftCoreM <| realizeGlobalConstNoOverloadWithInfo expected
  let result ← liftCoreM <| checkImpl (← getEnv) row.getString name target
  logInfo result

open Elab Command in
elab "#mars_owed " row:str expected:ident xs:(marsTrustList)? ds:(marsDenyList)? : command => do
  let target ← liftCoreM <| realizeGlobalConstNoOverloadWithInfo expected
  let result ← liftCoreM <| check (← getEnv) {
    row := row.getString, expected := target.toString, status := "owed",
    allow := trustList (xs.map (·.raw)), deny := trustList (ds.map (·.raw)) }
  logInfo result

private partial def repeatsPremise (prop premise : Expr) : MetaM Bool := do
  if ← Meta.isDefEq prop premise then return true
  let p ← Meta.whnf premise
  if p.isAppOfArity ``And 2 then
    return ← p.getAppArgs.anyM (repeatsPremise prop)
  return false

private partial def checkConjunct (row : String) (subjects premises : Array Expr)
    (conclusion : Expr) : MetaM Unit := do
  let prop ← Meta.whnf conclusion
  if ← premises.anyM (repeatsPremise prop) then
    throwError "MARS {row}: conclusion repeats a premise"
  if prop.isAppOfArity ``And 2 then
    for part in prop.getAppArgs do checkConjunct row subjects premises part
    return
  if prop.isAppOfArity ``Eq 3 || prop.isAppOfArity ``Iff 2 then
    let args := prop.getAppArgs
    if ← Meta.isDefEq args[args.size - 2]! args.back! then
      throwError "MARS {row}: closed-prop (reflexive conclusion)"
  let normalized ← Meta.reduce prop (explicitOnly := false) (skipTypes := false)
  unless subjects.any (fun x => normalized.containsFVar x.fvarId!) do
    throwError "MARS {row}: closed-prop (subject-independent conclusion)"

syntax marsPremises := &"premises" "[" ident,* "]"

open Elab Command in
elab "#mars_signature " row:str expected:ident : command => do
  let name ← liftCoreM <| realizeGlobalConstNoOverloadWithInfo expected
  let (_, ty) ← ofExcept (expectedType (← getEnv) name)
  liftCoreM <| Meta.MetaM.run' <| Meta.withTransparency .all do
    Meta.forallTelescopeReducing ty fun _ codomain => do
      if ← Meta.isDefEq codomain (mkConst ``True) then
        throwError "MARS {row.getString}: signature has a True conclusion"

open Elab Command in
elab "#mars_no_axioms_in " "[" mods:ident,* "]" : command => do
  let env ← getEnv
  if env.header.isModule then throwError "inspect module policy with full private imports"
  for mod in mods.getElems do
    let some idx := env.getModuleIdx? mod.getId | throwErrorAt mod "missing audited import {mod}"
    for info in env.header.moduleData[idx.toNat]!.constants do
      if info matches .axiomInfo _ then
        throwErrorAt mod "MARS module policy: {mod} declares axiom {info.name}"

open Elab Command in
elab "#mars_origin " row:str actual:ident "[" modules:ident,* "]" : command => do
  let name ← liftCoreM <| realizeGlobalConstNoOverloadWithInfo actual
  let env ← getEnv
  let some idx := env.getModuleIdxFor? name
    | throwError "MARS {row.getString}: {name} must come from a pinned import"
  let source := env.header.moduleNames[idx.toNat]!
  unless (modules.getElems.map (·.getId)).contains source do
    throwError "MARS {row.getString}: module {source} of {name} has no matching pin"

open Elab Command in
elab "#mars_literals " row:str expected:ident "[" nums:num,* "]" : command => do
  let name ← liftCoreM <| realizeGlobalConstNoOverloadWithInfo expected
  let .defnInfo info ← liftCoreM (getConstInfo name) | throwError "expected a type definition"
  let allowed := nums.getElems.map (·.getNat)
  if let some bad := info.value.find? (fun e => e.rawNatLit?.any (!allowed.contains ·)) then
    throwError "MARS {row.getString}: unregistered constant {bad.rawNatLit?.get!} at {name}"

open Elab Command in
elab "#mars_depends " row:str pred:ident ps:(marsPremises)? : command => do
  let name ← liftCoreM <| realizeGlobalConstNoOverloadWithInfo pred
  let mut premiseNames := #[]
  if let some stx := ps then
    for p in stx.raw[2].getSepArgs do
      premiseNames := premiseNames.push (← liftCoreM <| realizeGlobalConstNoOverloadWithInfo p)
  liftCoreM <| Meta.MetaM.run' <| Meta.withTransparency .all do
    let .defnInfo info ← getConstInfo name | throwError "expected a predicate definition"
    Meta.lambdaTelescope info.value fun xs body => do
      unless ← Meta.isProp body do throwError "expected a Prop-valued predicate"
      let mut premises := #[]
      for p in premiseNames do
        let pi ← getConstInfo p
        unless pi.levelParams.length == info.levelParams.length do
          throwError "premise {p} has incompatible universe parameters"
        let expr := mkAppN (.const p (info.levelParams.map Level.param)) xs
        unless ← Meta.isProp expr do throwError "incompatible premise predicate {p}"
        premises := premises.push expr
      checkConjunct row.getString xs premises body

/-- The executable reads typed manifest entries and compiled modules in a clean process. -/
def runManifest (proofModules : List Name) (expectedModule : Name) (entries : Array Entry)
    (ordinary : Bool) : IO Unit := do
  if entries.isEmpty then throw <| IO.userError "empty audit manifest"
  if proofModules.contains expectedModule || proofModules.eraseDups != proofModules then
    throw <| IO.userError "the pinned proof modules must be distinct from the generated module"
  initSearchPath (← findSysroot)
  let clean ← importModules #[{ module := expectedModule }] {} (level := .private)
  if !ordinary && proofModules.any clean.header.moduleNames.contains then
    throw <| IO.userError "the independent obligation module imports the proof module"
  let mods := (expectedModule :: proofModules).toArray.map (fun n => { module := n : Import })
  let env ← importModules mods
    {} (loadExts := false) (level := .private)
  IO.println s!"IMPORT-CLOSURE {String.intercalate " " ((env.header.moduleNames.toList.filter (fun m => m.getRoot != `Init && m.getRoot != `Lean && m.getRoot != `Std)).map toString)}"
  let mut rows : Std.HashSet String := {}
  for entry in entries do
    if rows.contains entry.row then throw <| IO.userError s!"duplicate audit row {entry.row}"
    rows := rows.insert entry.row
    let owned := clean.getModuleIdxFor? entry.expected.toName
    unless owned.isSome && owned == clean.getModuleIdx? expectedModule do
      throw <| IO.userError s!"{entry.expected} must come from the independent obligation module"
    if let some name := entry.actual then
      let origin := (env.getModuleIdxFor? name.toName).map fun idx =>
        env.header.moduleNames[idx.toNat]!
      unless origin.any proofModules.contains do
        throw <| IO.userError s!"{name} must come from a pinned proof module"
    let ctx : Core.Context := { fileName := "<mars-audit>", fileMap := default }
    let result ← (check env entry).toIO' ctx { env }
    IO.println result

end MarsAudit

def main (args : List String) : IO Unit := do
  let (proofs, expectations, manifest, ordinary) ← match args with
    | "--ordinary" :: expected :: manifest :: mods => pure (mods, expected, manifest, true)
    | [proofs, expected, manifest] => pure ([proofs], expected, manifest, false)
    | _ => throw (IO.userError "expected PROOFS EXPECTED MANIFEST or --ordinary EXPECTED MANIFEST [PROOFS ...]")
  let json ← IO.ofExcept (Json.parse (← IO.FS.readFile manifest))
  let entries : Array MarsAudit.Entry ← IO.ofExcept (fromJson? json)
  MarsAudit.runManifest (proofs.map String.toName) expectations.toName entries ordinary
