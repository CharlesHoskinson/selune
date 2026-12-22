///|
/// Iterative Cardano UPLC CEK Machine with Conway ExBudget metering, slippage,
/// era/version gating, O(1) ledger result inspection, and bounded iterative discharge.

///|
#derive(Eq, Debug)
pub(all) struct EvalResult {
  term : Term
  budget_spent : ExBudget
  budget_remaining : ExBudget
  logs : Array[String]
}

///|
/// Head-level classification of a terminated CEK value, inspected in O(1) time without
/// triggering closure expansion or term discharge (`8-5`, `8.9`).
#derive(Eq, Debug)
pub(all) enum CekValueKind {
  UnitVal
  BoolVal(Bool)
  IntegerVal
  ByteStringVal
  StringVal
  DataValue
  ListValue
  ArrayValue
  PairValue
  LedgerValueKind
  OtherConstantVal
  ClosureVal
  ConstrVal(UInt64, Int)
  PartialBuiltinVal(DefaultFunction)
}

///|
/// Bounded CEK evaluation outcome for ledger script validation (no eager discharge).
#derive(Eq, Debug)
pub(all) struct CekResult {
  value_kind : CekValueKind
  budget_spent : ExBudget
  budget_remaining : ExBudget
  logs : Array[String]
}

///|
pub fn CekResult::is_unit_value(self : CekResult) -> Bool {
  self.value_kind == UnitVal
}

///|
pub fn CekResult::is_closure(self : CekResult) -> Bool {
  match self.value_kind {
    ClosureVal | PartialBuiltinVal(_) => true
    _ => false
  }
}

///|
fn classify_cek_value(val : CekValue) -> CekValueKind {
  match val {
    Con(Unit) => UnitVal
    Con(Boolean(b)) => BoolVal(b)
    Con(Integer(_)) => IntegerVal
    Con(ByteString(_)) => ByteStringVal
    Con(String(_)) => StringVal
    Con(Data(_)) | DataVal(_) => DataValue
    Con(ProtoList(_, _)) | ListVal(_, _) => ListValue
    Con(ProtoArray(_, _)) | ArrayVal(_, _) => ArrayValue
    Con(ProtoPair(_, _, _, _)) | PairVal(_, _, _, _) => PairValue
    Con(Value(_)) => LedgerValueKind
    Con(_) => OtherConstantVal
    Delay(_, _) | LamAbs(_, _) => ClosureVal
    Constr(tag, fields) => ConstrVal(tag, fields.length())
    BuiltinVal(f, _, _) => PartialBuiltinVal(f)
  }
}

///|
priv enum Frame {
  NoFrame
  AwaitFunTerm(Env, Term, Frame)
  AwaitArg(CekValue, Frame)
  AwaitFunValue(CekValue, Frame)
  ForceFrame(Frame)
  ConstrFrame(Env, UInt64, Array[Term], Int, Array[CekValue], Frame)
  CasesFrame(Env, Array[Term], Frame)
}

///|
priv enum MachineState {
  Compute(Frame, Env, Term)
  Return(Frame, CekValue)
  Done(CekValue)
}

///|
priv struct Machine {
  version : PlutusVersion
  cost_model : CostModel
  variant : BuiltinVariant
  restricting : Bool
  mut spent_budget : ExBudget
  mut remaining_budget : ExBudget
  unbudgeted : Array[Int32]
  mut unbudgeted_total : Int32
  logs : Array[String]
}

///|
fn Machine::new(
  version : PlutusVersion,
  cost_model : CostModel,
  budget : ExBudget,
  restricting : Bool,
  variant~ : BuiltinVariant = Conway,
) -> Machine {
  {
    version,
    cost_model,
    variant,
    restricting,
    spent_budget: { cpu: 0L, mem: 0L, },
    remaining_budget: budget,
    unbudgeted: Array::make(9, 0),
    unbudgeted_total: 0,
    logs: [],
  }
}

///|
fn step_kind_index(k : StepKind) -> Int {
  match k {
    ConstStep => 0
    VarStep => 1
    LamStep => 2
    AppStep => 3
    DelayStep => 4
    ForceStep => 5
    BuiltinStep => 6
    ConstrStep => 7
    CaseStep => 8
  }
}

///|
fn step_kind_from_index(i : Int) -> StepKind {
  match i {
    0 => ConstStep
    1 => VarStep
    2 => LamStep
    3 => AppStep
    4 => DelayStep
    5 => ForceStep
    6 => BuiltinStep
    7 => ConstrStep
    _ => CaseStep
  }
}

///|
fn Machine::spend_budget(self : Machine, cost : ExBudget) -> Unit raise EvalErr {
  self.spent_budget = {
    cpu: sat_add_i64(self.spent_budget.cpu, cost.cpu),
    mem: sat_add_i64(self.spent_budget.mem, cost.mem),
  }
  let next : ExBudget = {
    cpu: sat_add_i64(self.remaining_budget.cpu, -cost.cpu),
    mem: sat_add_i64(self.remaining_budget.mem, -cost.mem),
  }
  self.remaining_budget = next
  if self.restricting && next.is_exhausted() {
    raise EvalErr(CekError::OutOfBudget(next))
  }
}

///|
fn Machine::flush_unbudgeted(self : Machine) -> Unit raise EvalErr {
  if self.unbudgeted_total == 0 {
    return
  }
  let mut cpu = 0L
  let mut mem = 0L
  for i = 0; i < 9; i = i + 1 {
    let n = self.unbudgeted[i]
    if n > 0 {
      let sc = self.cost_model.machine.get(step_kind_from_index(i))
      let count = n.to_int64()
      cpu = sat_add_i64(cpu, sat_mul_i64(sc.cpu, count))
      mem = sat_add_i64(mem, sat_mul_i64(sc.mem, count))
      self.unbudgeted[i] = 0
    }
  }
  self.unbudgeted_total = 0
  self.spend_budget({ cpu, mem })
}

///|
fn Machine::step(self : Machine, k : StepKind) -> Unit raise EvalErr {
  let idx = step_kind_index(k)
  self.unbudgeted[idx] = self.unbudgeted[idx] + 1
  self.unbudgeted_total = self.unbudgeted_total + 1
  if self.unbudgeted_total >= self.cost_model.slippage {
    self.flush_unbudgeted()
  }
}

///|
fn transfer_arg_stack(fields : Array[CekValue], ctx : Frame) -> Frame {
  let mut cur = ctx
  let mut i = fields.length() - 1
  while i >= 0 {
    cur = AwaitFunValue(fields[i], cur)
    i = i - 1
  }
  cur
}

///|
priv enum DischargeTask {
  EvalVal(CekValue, Int)
  EvalEnvTerm(Int, Env, Term, Int)
  BuildDelay
  BuildLambda
  BuildForce
  BuildApply
  BuildConstr(UInt64, Int)
  BuildCase(Int)
  BuildBuiltin(DefaultFunction, Int, Int)
}

///|
/// Iterative, stack-safe, node- and depth-bounded CEK value discharger (`8-5`, `8.9`).
/// Prevents exponential closure-sharing bombs and host stack overflow.
fn discharge_value_bounded(
  root : CekValue,
  budget : DischargeBudget,
) -> Term raise EvalErr {
  let tasks : Array[DischargeTask] = [EvalVal(root, 0)]
  let results : Array[Term] = []
  while tasks.length() > 0 {
    match tasks.pop() {
      None => break
      Some(EvalVal(val, depth)) => {
        budget.check_depth(depth)
        budget.consume()
        match val {
          Con(c) => results.push(Term::Constant(c))
          ListVal(_, _) | DataVal(_) | PairVal(_, _, _, _) | ArrayVal(_, _) =>
            results.push(
              Term::Constant(cek_value_to_constant_bounded(val, budget, depth)),
            )
          Delay(body, env) => {
            tasks.push(BuildDelay)
            tasks.push(EvalEnvTerm(0, env, body, depth + 1))
          }
          LamAbs(body, env) => {
            tasks.push(BuildLambda)
            tasks.push(EvalEnvTerm(1, env, body, depth + 1))
          }
          Constr(tag, fields) => {
            if fields.length() > budget.remaining_nodes {
              eval_fail("discharge node budget exceeded")
            }
            tasks.push(BuildConstr(tag, fields.length()))
            let mut i = fields.length() - 1
            while i >= 0 {
              tasks.push(EvalVal(fields[i], depth + 1))
              i = i - 1
            }
          }
          BuiltinVal(fn_tag, forces, args) => {
            if args.length() > budget.remaining_nodes {
              eval_fail("discharge node budget exceeded")
            }
            tasks.push(BuildBuiltin(fn_tag, forces, args.length()))
            let mut i = args.length() - 1
            while i >= 0 {
              tasks.push(EvalVal(args[i], depth + 1))
              i = i - 1
            }
          }
        }
      }
      Some(EvalEnvTerm(lam_cnt, env, term, depth)) => {
        budget.check_depth(depth)
        budget.consume()
        match term {
          Var(idx) =>
            if lam_cnt >= idx {
              results.push(term)
            } else {
              match env.lookup(idx - lam_cnt) {
                Some(v) => tasks.push(EvalVal(v, depth + 1))
                None => results.push(term)
              }
            }
          Lambda(body) => {
            tasks.push(BuildLambda)
            tasks.push(EvalEnvTerm(lam_cnt + 1, env, body, depth + 1))
          }
          Apply(f, a) => {
            tasks.push(BuildApply)
            tasks.push(EvalEnvTerm(lam_cnt, env, a, depth + 1))
            tasks.push(EvalEnvTerm(lam_cnt, env, f, depth + 1))
          }
          Delay(body) => {
            tasks.push(BuildDelay)
            tasks.push(EvalEnvTerm(lam_cnt, env, body, depth + 1))
          }
          Force(body) => {
            tasks.push(BuildForce)
            tasks.push(EvalEnvTerm(lam_cnt, env, body, depth + 1))
          }
          Constr(tag, fields) => {
            if fields.length() > budget.remaining_nodes {
              eval_fail("discharge node budget exceeded")
            }
            tasks.push(BuildConstr(tag, fields.length()))
            let mut i = fields.length() - 1
            while i >= 0 {
              tasks.push(EvalEnvTerm(lam_cnt, env, fields[i], depth + 1))
              i = i - 1
            }
          }
          Case(scrut, branches) => {
            if branches.length() > budget.remaining_nodes {
              eval_fail("discharge node budget exceeded")
            }
            tasks.push(BuildCase(branches.length()))
            let mut i = branches.length() - 1
            while i >= 0 {
              tasks.push(EvalEnvTerm(lam_cnt, env, branches[i], depth + 1))
              i = i - 1
            }
            tasks.push(EvalEnvTerm(lam_cnt, env, scrut, depth + 1))
          }
          Constant(_) | Builtin(_) | Error => results.push(term)
        }
      }
      Some(BuildDelay) => results.push(Term::Delay(results.pop().unwrap()))
      Some(BuildLambda) => results.push(Term::Lambda(results.pop().unwrap()))
      Some(BuildForce) => results.push(Term::Force(results.pop().unwrap()))
      Some(BuildApply) => {
        let a = results.pop().unwrap()
        let f = results.pop().unwrap()
        results.push(Term::Apply(f, a))
      }
      Some(BuildConstr(tag, n)) => {
        let rev : Array[Term] = []
        for _i = 0; _i < n; _i = _i + 1 {
          rev.push(results.pop().unwrap())
        }
        results.push(Term::Constr(tag, Array::makei(n, fn(i) { rev[n - 1 - i] })))
      }
      Some(BuildCase(n)) => {
        let rev : Array[Term] = []
        for _i = 0; _i < n; _i = _i + 1 {
          rev.push(results.pop().unwrap())
        }
        let scrut = results.pop().unwrap()
        results.push(Term::Case(scrut, Array::makei(n, fn(i) { rev[n - 1 - i] })))
      }
      Some(BuildBuiltin(fn_tag, forces, n)) => {
        let rev : Array[Term] = []
        for _i = 0; _i < n; _i = _i + 1 {
          rev.push(results.pop().unwrap())
        }
        let mut t = Term::Builtin(fn_tag)
        for _i = 0; _i < forces; _i = _i + 1 {
          t = Term::Force(t)
        }
        for i = 0; i < n; i = i + 1 {
          t = Term::Apply(t, rev[n - 1 - i])
        }
        results.push(t)
      }
    }
  }
  results.pop().unwrap()
}

///|
/// Iterative era/version validator executed before CEK evaluation (`8.10`).
fn validate_program_for_version(
  prog : Program,
  version : PlutusVersion,
  variant~ : BuiltinVariant = Conway,
) -> Unit raise EvalErr {
  if !variant.admits_version(version, prog.version) {
    raise EvalErr(
      CekError::DecodeError(
        "UPLC program version " +
        prog.version.major.to_string() +
        "." +
        prog.version.minor.to_string() +
        "." +
        prog.version.patch.to_string() +
        " is not permitted for " +
        version.to_string(),
      ),
    )
  }
  let allow_sop = version.allows_sop() && prog.version.supports_sop()
  let stack : Array[Term] = [prog.term]
  while stack.length() > 0 {
    match stack.pop() {
      None => break
      Some(t) =>
        match t {
          Var(_) | Error => ()
          Delay(inner) | Lambda(inner) | Force(inner) => stack.push(inner)
          Apply(f, a) => {
            stack.push(a)
            stack.push(f)
          }
          Constant(c) =>
            if !version.allows_constant_type(c.type_of()) {
              raise EvalErr(
                CekError::DecodeError(
                  "constant type not allowed in " + version.to_string(),
                ),
              )
            }
          Builtin(f) =>
            if f.is_bls() || !variant.admits_builtin(version, f) {
              raise EvalErr(CekError::UnsupportedBuiltin(f.name()))
            }
          Constr(_, fields) => {
            if !allow_sop {
              raise EvalErr(
                CekError::DecodeError(
                  "constr not allowed for " + version.to_string(),
                ),
              )
            }
            for f in fields {
              stack.push(f)
            }
          }
          Case(scrut, branches) => {
            if !allow_sop {
              raise EvalErr(
                CekError::DecodeError(
                  "case not allowed for " + version.to_string(),
                ),
              )
            }
            stack.push(scrut)
            for b in branches {
              stack.push(b)
            }
          }
        }
    }
  }
}

///|
fn Machine::try_call_builtin(
  self : Machine,
  fn_tag : DefaultFunction,
  forces : Int32,
  args : Array[CekValue],
) -> CekValue raise EvalErr {
  if forces == fn_tag.force_count() && args.length() == fn_tag.arity() {
    if fn_tag.is_bls() || !self.variant.admits_builtin(self.version, fn_tag) {
      raise EvalErr(CekError::UnsupportedBuiltin(fn_tag.name()))
    }
    self.flush_unbudgeted()
    let (s0, s1, s2) = builtin_cost_sizes(self.variant, fn_tag, args)
    self.spend_budget(
      self.cost_model.builtin_cost_for(self.variant, fn_tag, s0, s1, s2),
    )
    execute_builtin(fn_tag, args, self.logs, self.variant, self.version)
  } else {
    BuiltinVal(fn_tag, forces, args)
  }
}

///|
fn Machine::eval_compute(
  self : Machine,
  ctx : Frame,
  env : Env,
  term : Term,
) -> MachineState raise EvalErr {
  match term {
    Var(idx) => {
      self.step(VarStep)
      match env.lookup(idx) {
        Some(v) => Return(ctx, v)
        None => raise EvalErr(CekError::OpenTermEvaluated(idx))
      }
    }
    Delay(body) => {
      self.step(DelayStep)
      Return(ctx, Delay(body, env))
    }
    Lambda(body) => {
      self.step(LamStep)
      Return(ctx, LamAbs(body, env))
    }
    Apply(f, a) => {
      self.step(AppStep)
      Compute(AwaitFunTerm(env, a, ctx), env, f)
    }
    Constant(c) => {
      self.step(ConstStep)
      Return(ctx, cek_value_from_constant(c))
    }
    Force(inner) => {
      self.step(ForceStep)
      Compute(ForceFrame(ctx), env, inner)
    }
    Error => eval_fail("explicit error term evaluated")
    Builtin(b) => {
      self.step(BuiltinStep)
      Return(ctx, BuiltinVal(b, 0, []))
    }
    Constr(tag, fields) => {
      self.step(ConstrStep)
      if fields.length() == 0 {
        Return(ctx, Constr(tag, []))
      } else {
        Compute(ConstrFrame(env, tag, fields, 1, [], ctx), env, fields[0])
      }
    }
    Case(scrut, branches) => {
      self.step(CaseStep)
      Compute(CasesFrame(env, branches, ctx), env, scrut)
    }
  }
}

///|
fn Machine::apply_value(
  self : Machine,
  ctx : Frame,
  fun_val : CekValue,
  arg_val : CekValue,
) -> MachineState raise EvalErr {
  match fun_val {
    LamAbs(body, env) => Compute(ctx, Extend(arg_val, env), body)
    BuiltinVal(fn_tag, forces, args) =>
      if forces >= fn_tag.force_count() && args.length() < fn_tag.arity() {
        let next_args = args.copy()
        next_args.push(arg_val)
        Return(ctx, self.try_call_builtin(fn_tag, forces, next_args))
      } else {
        raise EvalErr(CekError::UnexpectedBuiltinTermArgument)
      }
    _ => raise EvalErr(CekError::NonFunctionalApplication)
  }
}

///|
fn case_on_constant(
  c : Constant,
  env : Env,
  branches : Array[Term],
  ctx : Frame,
) -> MachineState raise EvalErr {
  match c {
    Boolean(b) => {
      if branches.length() < 1 || branches.length() > 2 {
        raise EvalErr(CekError::MissingCaseBranch(if b { 1UL } else { 0UL }))
      }
      let tag = if b { 1 } else { 0 }
      if tag >= branches.length() {
        raise EvalErr(CekError::MissingCaseBranch(tag.to_uint64()))
      }
      Compute(ctx, env, branches[tag])
    }
    Unit => {
      if branches.length() != 1 {
        raise EvalErr(CekError::MissingCaseBranch(0UL))
      }
      Compute(ctx, env, branches[0])
    }
    Integer(n) => {
      if n < k_bigint_zero || n >= @bigint.BigInt::from_int(branches.length()) {
        raise EvalErr(CekError::MissingCaseBranch(0UL))
      }
      Compute(ctx, env, branches[n.to_int()])
    }
    ProtoList(elem_t, items) => {
      if branches.length() < 1 || branches.length() > 2 {
        raise EvalErr(CekError::MissingCaseBranch(0UL))
      }
      match CekList::from_constants(items).head_tail() {
        Some((head, tail)) =>
          Compute(
            transfer_arg_stack([head, ListVal(elem_t, tail)], ctx),
            env,
            branches[0],
          )
        None =>
          if branches.length() == 2 {
            Compute(ctx, env, branches[1])
          } else {
            raise EvalErr(CekError::MissingCaseBranch(1UL))
          }
      }
    }
    ProtoPair(_, _, fst, snd) => {
      if branches.length() != 1 {
        raise EvalErr(CekError::MissingCaseBranch(0UL))
      }
      Compute(
        transfer_arg_stack(
          [cek_value_from_constant(fst), cek_value_from_constant(snd)],
          ctx,
        ),
        env,
        branches[0],
      )
    }
    _ => raise EvalErr(CekError::NonConstrScrutinized)
  }
}

///|
/// `case` on a `data` value (upstream `caseBuiltinData`). A `Constr tag fields`
/// selects branch `tag` and applies it to one argument: the fields as a
/// `list data`. Every other `data` value is an evaluation failure.
fn case_on_data(
  cd : CekData,
  env : Env,
  branches : Array[Term],
  ctx : Frame,
) -> MachineState raise EvalErr {
  match cd.kind {
    DConstr(tag, fields) => {
      if tag >= branches.length().to_uint64() {
        raise EvalErr(CekError::MissingCaseBranch(tag))
      }
      let field_vals = fields.map(fn(f) { DataVal(f) })
      Compute(
        transfer_arg_stack(
          [ListVal(PlutusType::Data, CekList::from_values(field_vals))],
          ctx,
        ),
        env,
        branches[tag.to_int()],
      )
    }
    _ => raise EvalErr(CekError::NonConstrScrutinized)
  }
}

///|
fn Machine::eval_return(
  self : Machine,
  ctx : Frame,
  val : CekValue,
) -> MachineState raise EvalErr {
  match ctx {
    NoFrame => Done(val)
    AwaitFunTerm(env, arg_term, parent) =>
      Compute(AwaitArg(val, parent), env, arg_term)
    AwaitArg(fun_val, parent) => self.apply_value(parent, fun_val, val)
    AwaitFunValue(arg_val, parent) => self.apply_value(parent, val, arg_val)
    ForceFrame(parent) =>
      match val {
        Delay(body, env) => Compute(parent, env, body)
        BuiltinVal(fn_tag, forces, args) =>
          if fn_tag.force_count() > forces {
            Return(parent, self.try_call_builtin(fn_tag, forces + 1, args))
          } else {
            raise EvalErr(CekError::BuiltinTermArgumentExpected)
          }
        _ => raise EvalErr(CekError::NonPolymorphicInstantiation)
      }
    ConstrFrame(env, tag, fields, next_idx, resolved, parent) => {
      // Unique linear frame ownership: push in place with O(1) amortized cost (no array copy).
      resolved.push(val)
      if next_idx >= fields.length() {
        Return(parent, Constr(tag, resolved))
      } else {
        Compute(
          ConstrFrame(env, tag, fields, next_idx + 1, resolved, parent),
          env,
          fields[next_idx],
        )
      }
    }
    CasesFrame(env, branches, parent) =>
      match val {
        Constr(tag, fields) => {
          if tag >= branches.length().to_uint64() {
            raise EvalErr(CekError::MissingCaseBranch(tag))
          }
          Compute(
            transfer_arg_stack(fields, parent),
            env,
            branches[tag.to_int()],
          )
        }
        ListVal(elem_t, lst) => {
          if branches.length() < 1 || branches.length() > 2 {
            raise EvalErr(CekError::MissingCaseBranch(0UL))
          }
          match lst.head_tail() {
            Some((head, tail)) =>
              Compute(
                transfer_arg_stack([head, ListVal(elem_t, tail)], parent),
                env,
                branches[0],
              )
            None =>
              if branches.length() == 2 {
                Compute(parent, env, branches[1])
              } else {
                raise EvalErr(CekError::MissingCaseBranch(1UL))
              }
          }
        }
        PairVal(_, _, fst, snd) => {
          if branches.length() != 1 {
            raise EvalErr(CekError::MissingCaseBranch(0UL))
          }
          Compute(transfer_arg_stack([fst, snd], parent), env, branches[0])
        }
        DataVal(cd) if self.variant is VariantG =>
          case_on_data(cd, env, branches, parent)
        Con(Data(d)) if self.variant is VariantG =>
          case_on_data(CekData::from_plutus(d), env, branches, parent)
        Con(c) => case_on_constant(c, env, branches, parent)
        _ => raise EvalErr(CekError::NonConstrScrutinized)
      }
  }
}

///|
/// Execute the CEK loop and flush ALL remaining unbudgeted step costs BEFORE returning the `CekValue`.
fn Machine::run_to_value(self : Machine, term : Term) -> CekValue raise EvalErr {
  self.spend_budget(self.cost_model.machine.startup)
  let mut state = Compute(NoFrame, Empty, term)
  while true {
    match state {
      Compute(ctx, env, t) => state = self.eval_compute(ctx, env, t)
      Return(ctx, v) => state = self.eval_return(ctx, v)
      Done(val) => {
        // Flush pending step budget BEFORE emitting or discharging any result (`8-5`, `8.9`).
        self.flush_unbudgeted()
        return val
      }
    }
  }
  eval_fail("unreachable")
}

///|
fn Machine::run(self : Machine, term : Term) -> EvalResult raise EvalErr {
  let val = self.run_to_value(term)
  let out_term = discharge_value_bounded(val, DischargeBudget::default())
  {
    term: out_term,
    budget_spent: self.spent_budget,
    budget_remaining: self.remaining_budget,
    logs: self.logs,
  }
}

///|
/// Evaluate a DeBruijn-indexed UPLC term on the CEK machine.
pub fn eval_term(
  term : Term,
  budget? : ExBudget = ExBudget::default_budget(),
  cost_model? : CostModel = CostModel::default(),
  restricting? : Bool = true,
) -> Result[EvalResult, CekError] {
  try {
    Ok(Machine::new(cost_model.version, cost_model, budget, restricting).run(term))
  } catch {
    EvalErr(e) => Err(e)
  }
}

///|
/// Evaluate a UPLC program under an explicit `PlutusVersion` (gating program version,
/// `constr`/`case`, allowed builtins, BLS exclusion, builtin semantic variants, and active `CostModel`).
pub fn eval_program_for_version(
  program : Program,
  version : PlutusVersion,
  budget? : ExBudget = ExBudget::default_budget(),
  cost_model? : CostModel? = None,
  restricting? : Bool = true,
) -> Result[EvalResult, CekError] {
  let cm = match cost_model {
    Some(c) => c
    None => CostModel::for_version(version)
  }
  try {
    validate_program_for_version(program, version)
    Ok(Machine::new(version, cm, budget, restricting).run(program.term))
  } catch {
    EvalErr(e) => Err(e)
  }
}

///|
/// Evaluate a UPLC program for ledger validation: validates era/version rules, runs metered CEK,
/// flushes final budget, and returns a bounded `CekResult` without eager closure discharge (`8-5`, `8.9`, `8.10`).
pub fn eval_program_value_for_version(
  program : Program,
  version : PlutusVersion,
  budget : ExBudget,
  cost_model : CostModel,
  restricting? : Bool = true,
) -> Result[CekResult, CekError] {
  try {
    validate_program_for_version(program, version)
    let m = Machine::new(version, cost_model, budget, restricting)
    let val = m.run_to_value(program.term)
    Ok({
      value_kind: classify_cek_value(val),
      budget_spent: m.spent_budget,
      budget_remaining: m.remaining_budget,
      logs: m.logs,
    })
  } catch {
    EvalErr(e) => Err(e)
  }
}

///|
/// Strictly decode FLAT bytes under `version` + `limits` and evaluate without eager discharge.
pub fn eval_flat_bytes_value_for_version(
  flat_bytes : Bytes,
  version : PlutusVersion,
  budget : ExBudget,
  cost_model : CostModel,
  limits? : FlatDecodeLimits = FlatDecodeLimits::default(),
  restricting? : Bool = true,
) -> Result[CekResult, CekError] {
  match decode_flat_program_strict(flat_bytes, language=version, limits~) {
    Err(e) => Err(CekError::DecodeError(e.to_message()))
    Ok(prog) =>
      eval_program_value_for_version(prog, version, budget, cost_model, restricting~)
  }
}

///|
/// Strictly decode FLAT bytes under `version` + `limits` and evaluate with bounded discharge.
pub fn eval_flat_bytes_for_version(
  flat_bytes : Bytes,
  version : PlutusVersion,
  budget? : ExBudget = ExBudget::default_budget(),
  cost_model? : CostModel? = None,
  limits? : FlatDecodeLimits = FlatDecodeLimits::default(),
  restricting? : Bool = true,
) -> Result[EvalResult, CekError] {
  match decode_flat_program_strict(flat_bytes, language=version, limits~) {
    Err(e) => Err(CekError::DecodeError(e.to_message()))
    Ok(prog) =>
      eval_program_for_version(prog, version, budget~, cost_model~, restricting~)
  }
}

///|
/// Evaluate a DeBruijn-indexed UPLC program on the CEK machine (defaults to `cost_model.version` = V3).
pub fn eval_program(
  program : Program,
  budget? : ExBudget = ExBudget::default_budget(),
  cost_model? : CostModel = CostModel::default(),
  restricting? : Bool = true,
) -> Result[EvalResult, CekError] {
  eval_program_for_version(
    program,
    cost_model.version,
    budget~,
    cost_model=Some(cost_model),
    restricting~,
  )
}

///|
/// Parse UPLC text syntax and evaluate it on the CEK machine.
pub fn eval_uplc_text(
  src : String,
  budget? : ExBudget = ExBudget::default_budget(),
  restricting? : Bool = true,
) -> Result[EvalResult, CekError] {
  let prog = try {
    parse_uplc_program_raising(src)
  } catch {
    Syntax(e) => return Err(CekError::ParseError(e))
    FreeVar(idx, _) => return Err(CekError::OpenTermEvaluated(idx))
  }
  eval_program(prog, budget~, restricting~)
}

///|
/// Decode FLAT-encoded UPLC bytes and evaluate on the CEK machine.
pub fn eval_flat_bytes(
  flat_bytes : Bytes,
  budget~ : ExBudget = ExBudget::default_budget(),
  restricting~ : Bool = true,
) -> Result[EvalResult, CekError] {
  match decode_flat_program(flat_bytes) {
    Err(e) => Err(CekError::DecodeError(e))
    Ok(prog) => eval_program(prog, budget~, restricting~)
  }
}

///|
/// Evaluate a trusted upstream test vector with the upstream testing costs.
/// This unmetered entry point is for conformance tests only.
pub fn eval_upstream_test_program(
  program : Program,
) -> Result[EvalResult, CekError] {
  try {
    validate_program_for_version(program, V3, variant=VariantG)
    Ok(
      Machine::new(
        V3,
        CostModel::default(),
        ExBudget::unlimited(),
        false,
        variant=VariantG,
      ).run(program.term),
    )
  } catch {
    EvalErr(e) => Err(e)
  }
}
