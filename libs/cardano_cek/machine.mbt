///|
/// Iterative Cardano UPLC CEK Machine with Conway ExBudget metering and slippage.

///|
#derive(Eq, Debug)
pub(all) struct EvalResult {
  term : Term
  budget_spent : ExBudget
  budget_remaining : ExBudget
  logs : Array[String]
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
  Done(Term)
}

///|
priv struct Machine {
  cost_model : CostModel
  restricting : Bool
  mut spent_budget : ExBudget
  mut remaining_budget : ExBudget
  unbudgeted : Array[Int]
  mut unbudgeted_total : Int
  logs : Array[String]
}

///|
fn Machine::new(
  cost_model : CostModel,
  budget : ExBudget,
  restricting : Bool,
) -> Machine {
  {
    cost_model,
    restricting,
    spent_budget: { cpu: 0L, mem: 0L },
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
let k_max_discharge_depth : Int = 2048

///|
fn discharge_value(val : CekValue, depth : Int) -> Term raise EvalErr {
  if depth > k_max_discharge_depth {
    eval_fail("discharge recursion depth exceeded")
  }
  match val {
    Con(c) => Term::Constant(c)
    Delay(body, env) => Term::Delay(with_env(0, env, body, depth + 1))
    LamAbs(body, env) => Term::Lambda(with_env(1, env, body, depth + 1))
    Constr(tag, fields) => {
      let out : Array[Term] = []
      for f in fields {
        out.push(discharge_value(f, depth + 1))
      }
      Term::Constr(tag, out)
    }
    BuiltinVal(fn_tag, forces, args) => {
      let mut t = Term::Builtin(fn_tag)
      for _i = 0; _i < forces; _i = _i + 1 {
        t = Term::Force(t)
      }
      for a in args {
        t = Term::Apply(t, discharge_value(a, depth + 1))
      }
      t
    }
  }
}

///|
fn with_env(
  lam_cnt : Int,
  env : Env,
  term : Term,
  depth : Int,
) -> Term raise EvalErr {
  if depth > k_max_discharge_depth {
    eval_fail("discharge recursion depth exceeded")
  }
  match term {
    Var(idx) =>
      if lam_cnt >= idx {
        term
      } else {
        match env.lookup(idx - lam_cnt) {
          Some(v) => discharge_value(v, depth + 1)
          None => term
        }
      }
    Lambda(body) => Term::Lambda(with_env(lam_cnt + 1, env, body, depth + 1))
    Apply(f, a) =>
      Term::Apply(
        with_env(lam_cnt, env, f, depth + 1),
        with_env(lam_cnt, env, a, depth + 1),
      )
    Delay(body) => Term::Delay(with_env(lam_cnt, env, body, depth + 1))
    Force(body) => Term::Force(with_env(lam_cnt, env, body, depth + 1))
    Constr(tag, fields) => {
      let out : Array[Term] = []
      for f in fields {
        out.push(with_env(lam_cnt, env, f, depth + 1))
      }
      Term::Constr(tag, out)
    }
    Case(scrut, branches) => {
      let out_branches : Array[Term] = []
      for b in branches {
        out_branches.push(with_env(lam_cnt, env, b, depth + 1))
      }
      Term::Case(with_env(lam_cnt, env, scrut, depth + 1), out_branches)
    }
    Constant(_) | Builtin(_) | Error => term
  }
}

///|
fn Machine::try_call_builtin(
  self : Machine,
  fn_tag : DefaultFunction,
  forces : Int,
  args : Array[CekValue],
) -> CekValue raise EvalErr {
  if forces == fn_tag.force_count() && args.length() == fn_tag.arity() {
    self.flush_unbudgeted()
    let (s0, s1, s2) = builtin_cost_sizes(fn_tag, args)
    self.spend_budget(builtin_cost(fn_tag, s0, s1, s2))
    execute_builtin(fn_tag, args, self.logs)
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
      Return(ctx, Con(c))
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
      if items.length() > 0 {
        let head = Con(items[0])
        let tail = Con(
          Constant::ProtoList(
            elem_t,
            Array::makei(items.length() - 1, fn(i) { items[i + 1] }),
          ),
        )
        Compute(transfer_arg_stack([head, tail], ctx), env, branches[0])
      } else if branches.length() == 2 {
        Compute(ctx, env, branches[1])
      } else {
        raise EvalErr(CekError::MissingCaseBranch(1UL))
      }
    }
    ProtoPair(_, _, fst, snd) => {
      if branches.length() != 1 {
        raise EvalErr(CekError::MissingCaseBranch(0UL))
      }
      Compute(transfer_arg_stack([Con(fst), Con(snd)], ctx), env, branches[0])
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
    NoFrame => Done(discharge_value(val, 0))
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
      let acc = resolved.copy()
      acc.push(val)
      if next_idx >= fields.length() {
        Return(parent, Constr(tag, acc))
      } else {
        Compute(
          ConstrFrame(env, tag, fields, next_idx + 1, acc, parent),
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
          Compute(transfer_arg_stack(fields, parent), env, branches[tag.to_int()])
        }
        Con(c) => case_on_constant(c, env, branches, parent)
        _ => raise EvalErr(CekError::NonConstrScrutinized)
      }
  }
}

///|
fn Machine::run(self : Machine, term : Term) -> EvalResult raise EvalErr {
  self.spend_budget(self.cost_model.machine.startup)
  let mut state = Compute(NoFrame, Empty, term)
  while true {
    match state {
      Compute(ctx, env, t) => state = self.eval_compute(ctx, env, t)
      Return(ctx, v) => state = self.eval_return(ctx, v)
      Done(out_term) => {
        self.flush_unbudgeted()
        return {
          term: out_term,
          budget_spent: self.spent_budget,
          budget_remaining: self.remaining_budget,
          logs: self.logs,
        }
      }
    }
  }
  eval_fail("unreachable")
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
    Ok(Machine::new(cost_model, budget, restricting).run(term))
  } catch {
    EvalErr(e) => Err(e)
  }
}

///|
/// Evaluate a DeBruijn-indexed UPLC program on the CEK machine.
pub fn eval_program(
  program : Program,
  budget? : ExBudget = ExBudget::default_budget(),
  cost_model? : CostModel = CostModel::default(),
  restricting? : Bool = true,
) -> Result[EvalResult, CekError] {
  eval_term(program.term, budget~, cost_model~, restricting~)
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
  budget? : ExBudget = ExBudget::default_budget(),
  restricting? : Bool = true,
) -> Result[EvalResult, CekError] {
  match decode_flat_program(flat_bytes) {
    Err(e) => Err(CekError::DecodeError(e))
    Ok(prog) => eval_program(prog, budget~, restricting~)
  }
}
