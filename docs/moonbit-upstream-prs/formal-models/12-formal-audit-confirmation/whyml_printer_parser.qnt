// Formal Quint + Veil 2.0 confirmation model for Formal Audit Seat 3 Bugfix #1:
// Real WhyML Printer + Independent Precedence & Associativity Parser Equivalence.
//
// Directly resolves Formal Audit Seat 3's critique of `11-formal-bug-models/whyml_precedence_bug.qnt`:
//   - Models an ACTUAL token-list WhyML printer (`emit3Leaf`, `emitSarif`) with
//     buggy (`FIX_PRINTER = false`, omitting parens across precedence/associativity
//     boundaries exactly as `moonc v1.0.0-rc1`) vs fixed (`FIX_PRINTER = true`,
//     parenthesizing subexpressions whenever required by WhyML precedence/assoc).
//   - Models an ACTUAL independent WhyML Shunting-Yard precedence & associativity
//     parser (`parseAndEvalWhyml`) over `List[Tok]` where:
//       `/\` (prec 3, left-assoc) > `\/` (prec 2, left-assoc) > `->` (prec 1, right-assoc).
//   - Exhaustively checks `evalMoon(e, rho) == parseAndEvalWhyml(emit(e), rho)` over:
//       (a) ALL 18 3-leaf Boolean AST shapes (9 right-nested `op1(A, op2(B, C))`
//           + 9 left-nested `op1(op2(A, B), C)` for all `op1, op2 ∈ {And, Or, Imp}`)
//           × ALL 8 Boolean truth valuations `(A, B, C) ∈ {false, true}^3` (= 144 cases!),
//       (b) The EXACT production `sarif_severity_of_status` contract from
//           `libs/toolchain/proofs/kernel.mbt:34-38` and its emitted WhyML from
//           `libs/toolchain/_build/verif/proofs/pkg_9_hoskinson_18_agentic_utoolchain_6_proofs.mlw:30-60`,
//           reproducing the live `status_code=2, sev=4` weakened acceptance
//           counterexample on `emit_buggy`, and verifying `emit_fixed` rejects
//           `sev=4` and accepts `sev=3`.

module whyml_printer_parser_base {
  const FIX_PRINTER: bool

  type BinOp =
    | OpAnd
    | OpOr
    | OpImp

  type TreeShape =
    | ShapeRight   // op1(A, op2(B, C))
    | ShapeLeft    // op1(op2(A, B), C)

  type CheckMode =
    | ModeInit
    | Mode3Leaf
    | ModeSarif

  // Token alphabet emitted by the printer and consumed by the independent parser
  type Tok =
    | TokV0
    | TokV1
    | TokV2
    | TokV3
    | TokV4
    | TokV5
    | TokV6
    | TokV7
    | TokAnd
    | TokOr
    | TokImp
    | TokLParen
    | TokRParen

  type ParseState = {
    ops: List[Tok],
    vals: List[bool],
    err: bool,
  }

  pure val OPS: Set[BinOp] = Set(OpAnd, OpOr, OpImp)
  pure val SHAPES: Set[TreeShape] = Set(ShapeRight, ShapeLeft)
  pure val BOOLS: Set[bool] = Set(false, true)
  pure val STATUS_CODES: Set[int] = Set(0, 1, 2, 5)
  pure val SEV_VALS: Set[int] = Set(-1, 0, 1, 2, 3, 4)

  // --- Source MoonBit AST semantics ---

  pure def evalBin(op: BinOp, x: bool, y: bool): bool =
    if (op == OpAnd) x and y
    else if (op == OpOr) x or y
    else not(x) or y

  pure def evalMoon3Leaf(sh: TreeShape, op1: BinOp, op2: BinOp, a: bool, b: bool, c: bool): bool =
    if (sh == ShapeRight) evalBin(op1, a, evalBin(op2, b, c))
    else evalBin(op1, evalBin(op2, a, b), c)

  // Production contract from `libs/toolchain/proofs/kernel.mbt:34-38`:
  //   0 <= sev && sev <= 3 &&
  //   ((status_code != 0 && status_code != 1) || sev == 1) &&
  //   ((status_code == 0 || status_code == 1) || sev >= 2)
  pure def evalMoonSarif(statusCode: int, sev: int): bool =
    (0 <= sev) and
    (sev <= 3) and
    (((statusCode != 0) and (statusCode != 1)) or (sev == 1)) and
    (((statusCode == 0) or (statusCode == 1)) or (sev >= 2))

  // --- WhyML Printer (buggy vs fixed) ---

  pure def opTok(op: BinOp): Tok =
    if (op == OpAnd) TokAnd
    else if (op == OpOr) TokOr
    else TokImp

  pure def opPrec(op: BinOp): int =
    if (op == OpAnd) 3
    else if (op == OpOr) 2
    else 1

  pure def wrapParens(ts: List[Tok]): List[Tok] =
    List(TokLParen).concat(ts).append(TokRParen)

  // Exact parenthesization predicate for WhyML grammar:
  //   `/\` (prec 3, left-assoc), `\/` (prec 2, left-assoc), `->` (prec 1, right-assoc).
  pure def needsParensFixed(parent: BinOp, child: BinOp, isRightChild: bool): bool =
    if (opPrec(child) < opPrec(parent)) true
    else if (opPrec(child) == opPrec(parent)) {
      if (parent == OpImp) not(isRightChild) else isRightChild
    } else false

  // Buggy `moonc v1.0.0-rc1` printer omits parens around lower-precedence right
  // children of `/\` (`A /\ B \/ C`, `A /\ B -> C`) and left-nested `->`!
  pure def needsParensBuggy(parent: BinOp, child: BinOp, isRightChild: bool): bool =
    if (parent == OpAnd and isRightChild and (child == OpOr or child == OpImp)) false
    else if (parent == OpImp and child == OpImp and not(isRightChild)) false
    else needsParensFixed(parent, child, isRightChild)

  pure def emit3Leaf(sh: TreeShape, op1: BinOp, op2: BinOp): List[Tok] =
    if (sh == ShapeRight) {
      val sub = List(TokV1, opTok(op2), TokV2)
      val rhs =
        if (FIX_PRINTER) {
          if (needsParensFixed(op1, op2, true)) wrapParens(sub) else sub
        } else {
          if (needsParensBuggy(op1, op2, true)) wrapParens(sub) else sub
        }
      List(TokV0, opTok(op1)).concat(rhs)
    } else {
      val sub = List(TokV0, opTok(op2), TokV1)
      val lhs =
        if (FIX_PRINTER) {
          if (needsParensFixed(op1, op2, false)) wrapParens(sub) else sub
        } else {
          if (needsParensBuggy(op1, op2, false)) wrapParens(sub) else sub
        }
      lhs.append(opTok(op1)).append(TokV2)
    }

  // Exact token emission of `sarif_severity_of_status`:
  //   V0=(0<=sev), V1=(sev<=3), V2=(sc!=0), V3=(sc!=1), V4=(sev==1),
  //   V5=(sc==0), V6=(sc==1), V7=(sev>=2)
  // Buggy (`pkg_9_hoskinson_18_agentic_utoolchain_6_proofs.mlw:30-60`):
  //   V0 /\ V1 /\ ((V2 /\ V3) \/ V4) /\ (V5 \/ V6) \/ V7
  // Fixed:
  //   V0 /\ V1 /\ ((V2 /\ V3) \/ V4) /\ ((V5 \/ V6) \/ V7)
  pure val emitSarif: List[Tok] = {
    val prefix = List(
      TokV0, TokAnd, TokV1, TokAnd,
      TokLParen, TokLParen, TokV2, TokAnd, TokV3, TokRParen, TokOr, TokV4, TokRParen,
      TokAnd,
    )
    val lastConjunctRaw = List(TokLParen, TokV5, TokOr, TokV6, TokRParen, TokOr, TokV7)
    val lastConjunct =
      if (FIX_PRINTER) wrapParens(lastConjunctRaw)
      else lastConjunctRaw
    prefix.concat(lastConjunct)
  }

  // --- Independent WhyML Shunting-Yard Precedence + Associativity Parser ---

  pure def tokPrec(t: Tok): int =
    if (t == TokAnd) 3
    else if (t == TokOr) 2
    else if (t == TokImp) 1
    else 0

  pure def isBinTok(t: Tok): bool =
    t == TokAnd or t == TokOr or t == TokImp

  pure def shouldPop(topOp: Tok, curOp: Tok): bool =
    if (not(isBinTok(topOp))) false
    else if (curOp == TokImp) tokPrec(topOp) > tokPrec(curOp)
    else tokPrec(topOp) >= tokPrec(curOp)

  pure def applyTokOp(op: Tok, lhs: bool, rhs: bool): bool =
    if (op == TokAnd) lhs and rhs
    else if (op == TokOr) lhs or rhs
    else not(lhs) or rhs

  pure def popTopOp(st: ParseState): ParseState =
    if (st.err or st.ops.length() == 0 or st.vals.length() < 2)
      { ops: st.ops, vals: st.vals, err: true }
    else {
      val op = st.ops.head()
      val rhs = st.vals.head()
      val lhs = st.vals.tail().head()
      val restVals = st.vals.tail().tail()
      { ops: st.ops.tail(), vals: List(applyTokOp(op, lhs, rhs)).concat(restVals), err: false }
    }

  pure def popWhilePrec(st: ParseState, curOp: Tok): ParseState =
    List(1, 2, 3, 4, 5, 6).foldl(st, (s, _) =>
      if (s.err or s.ops.length() == 0) s
      else if (shouldPop(s.ops.head(), curOp)) popTopOp(s)
      else s
    )

  pure def popUntilLParen(st: ParseState): ParseState = {
    val popped = List(1, 2, 3, 4, 5, 6).foldl(st, (s, _) =>
      if (s.err or s.ops.length() == 0) s
      else if (s.ops.head() == TokLParen) s
      else popTopOp(s)
    )
    if (popped.err or popped.ops.length() == 0)
      { ops: popped.ops, vals: popped.vals, err: true }
    else if (popped.ops.head() == TokLParen)
      { ops: popped.ops.tail(), vals: popped.vals, err: false }
    else
      { ops: popped.ops, vals: popped.vals, err: true }
  }

  pure def evalAtom(t: Tok, env: int -> bool): bool =
    if (t == TokV0) env.get(0)
    else if (t == TokV1) env.get(1)
    else if (t == TokV2) env.get(2)
    else if (t == TokV3) env.get(3)
    else if (t == TokV4) env.get(4)
    else if (t == TokV5) env.get(5)
    else if (t == TokV6) env.get(6)
    else env.get(7)

  pure def stepToken(st: ParseState, t: Tok, env: int -> bool): ParseState =
    if (st.err) st
    else if (t == TokLParen)
      { ops: List(TokLParen).concat(st.ops), vals: st.vals, err: false }
    else if (t == TokRParen)
      popUntilLParen(st)
    else if (isBinTok(t)) {
      val s1 = popWhilePrec(st, t)
      { ops: List(t).concat(s1.ops), vals: s1.vals, err: s1.err }
    } else {
      val v = evalAtom(t, env)
      { ops: st.ops, vals: List(v).concat(st.vals), err: false }
    }

  pure def parseAndEvalWhyml(tokens: List[Tok], env: int -> bool): { ok: bool, value: bool } = {
    val initSt: ParseState = { ops: List(), vals: List(), err: false }
    val afterToks = tokens.foldl(initSt, (s, t) => stepToken(s, t, env))
    val drained = List(1, 2, 3, 4, 5, 6, 7, 8).foldl(afterToks, (s, _) =>
      if (s.err or s.ops.length() == 0) s
      else if (s.ops.head() == TokLParen) { ops: s.ops, vals: s.vals, err: true }
      else popTopOp(s)
    )
    if (drained.err or drained.ops.length() != 0 or drained.vals.length() != 1)
      { ok: false, value: false }
    else
      { ok: true, value: drained.vals.head() }
  }

  pure def env3Leaf(a: bool, b: bool, c: bool): int -> bool =
    Map(0 -> a, 1 -> b, 2 -> c, 3 -> false, 4 -> false, 5 -> false, 6 -> false, 7 -> false)

  pure def envSarif(sc: int, sev: int): int -> bool =
    Map(
      0 -> (0 <= sev),
      1 -> (sev <= 3),
      2 -> (sc != 0),
      3 -> (sc != 1),
      4 -> (sev == 1),
      5 -> (sc == 0),
      6 -> (sc == 1),
      7 -> (sev >= 2),
    )

  // --- State machine ---

  var mode: CheckMode
  var shape: TreeShape
  var op1: BinOp
  var op2: BinOp
  var valA: bool
  var valB: bool
  var valC: bool
  var sarifStatus: int
  var sarifSev: int
  var parseOk: bool
  var moonResult: bool
  var whymlResult: bool
  // Non-vacuity reachability witnesses
  var seenSarifValidAccepted: bool     // status_code=2, sev=3 -> both true
  var seenSarifBadSev4Rejected: bool   // status_code=2, sev=4 -> both false
  var seen3LeafAndOrOk: bool           // A && (B || C) at (F, F, T) -> both false

  action init: bool = all {
    mode' = ModeInit,
    shape' = ShapeRight,
    op1' = OpAnd,
    op2' = OpAnd,
    valA' = false,
    valB' = false,
    valC' = false,
    sarifStatus' = 0,
    sarifSev' = 0,
    parseOk' = true,
    moonResult' = false,
    whymlResult' = false,
    seenSarifValidAccepted' = false,
    seenSarifBadSev4Rejected' = false,
    seen3LeafAndOrOk' = false,
  }

  action check3Leaf(sh: TreeShape, o1: BinOp, o2: BinOp, a: bool, b: bool, c: bool): bool = {
    val mRes = evalMoon3Leaf(sh, o1, o2, a, b, c)
    val toks = emit3Leaf(sh, o1, o2)
    val parsed = parseAndEvalWhyml(toks, env3Leaf(a, b, c))
    all {
      mode' = Mode3Leaf,
      shape' = sh,
      op1' = o1,
      op2' = o2,
      valA' = a,
      valB' = b,
      valC' = c,
      sarifStatus' = 0,
      sarifSev' = 0,
      parseOk' = parsed.ok,
      moonResult' = mRes,
      whymlResult' = parsed.value,
      seenSarifValidAccepted' = seenSarifValidAccepted,
      seenSarifBadSev4Rejected' = seenSarifBadSev4Rejected,
      seen3LeafAndOrOk' = (
        seen3LeafAndOrOk or (
          sh == ShapeRight and o1 == OpAnd and o2 == OpOr and
          not(a) and not(b) and c and parsed.ok and not(mRes) and not(parsed.value)
        )
      ),
    }
  }

  action checkSarif(sc: int, sev: int): bool = {
    val mRes = evalMoonSarif(sc, sev)
    val toks = emitSarif
    val parsed = parseAndEvalWhyml(toks, envSarif(sc, sev))
    all {
      mode' = ModeSarif,
      shape' = ShapeRight,
      op1' = OpAnd,
      op2' = OpOr,
      valA' = false,
      valB' = false,
      valC' = false,
      sarifStatus' = sc,
      sarifSev' = sev,
      parseOk' = parsed.ok,
      moonResult' = mRes,
      whymlResult' = parsed.value,
      seenSarifValidAccepted' =
        (seenSarifValidAccepted or (sc == 2 and sev == 3 and parsed.ok and mRes and parsed.value)),
      seenSarifBadSev4Rejected' =
        (seenSarifBadSev4Rejected or (sc == 2 and sev == 4 and parsed.ok and not(mRes) and not(parsed.value))),
      seen3LeafAndOrOk' = seen3LeafAndOrOk,
    }
  }

  action step: bool = any {
    {
      nondet sh = SHAPES.oneOf()
      nondet o1 = OPS.oneOf()
      nondet o2 = OPS.oneOf()
      nondet a = BOOLS.oneOf()
      nondet b = BOOLS.oneOf()
      nondet c = BOOLS.oneOf()
      check3Leaf(sh, o1, o2, a, b, c)
    },
    {
      nondet sc = STATUS_CODES.oneOf()
      nondet sev = SEV_VALS.oneOf()
      checkSarif(sc, sev)
    },
  }

  // --- Safety invariants ---

  // 1. Every emitted token stream parses cleanly and matches MoonBit semantics.
  val inv_printer_parser_equiv: bool =
    (mode != ModeInit) implies (parseOk and whymlResult == moonResult)

  // 2. Targeted invariant for `A && (B || C)` 3-leaf shape
  val inv_3leaf_and_or: bool =
    (mode == Mode3Leaf and shape == ShapeRight and op1 == OpAnd and op2 == OpOr)
      implies (parseOk and whymlResult == moonResult)

  // 3. Targeted invariant for `A && (B -> C)` 3-leaf shape
  val inv_3leaf_and_imp: bool =
    (mode == Mode3Leaf and shape == ShapeRight and op1 == OpAnd and op2 == OpImp)
      implies (parseOk and whymlResult == moonResult)

  // 4. Targeted invariant for `(A -> B) -> C` right-associativity boundary
  val inv_3leaf_imp_assoc: bool =
    (mode == Mode3Leaf and shape == ShapeLeft and op1 == OpImp and op2 == OpImp)
      implies (parseOk and whymlResult == moonResult)

  // 5. Targeted invariant for live production `sarif_severity_of_status` contract
  //    (catches weakened acceptance of `sev=4` on `emit_buggy`!)
  val inv_sarif_production_sound: bool =
    (mode == ModeSarif) implies (parseOk and whymlResult == moonResult)

  // 5b. Targeted invariant pinpointing the exact `status_code=2, sev=4` hit cited by Formal Audit Seat 3
  val inv_sarif_status2_sound: bool =
    (mode == ModeSarif and sarifStatus == 2) implies (parseOk and whymlResult == moonResult)

  val inv_all: bool =
    inv_printer_parser_equiv and
    inv_3leaf_and_or and
    inv_3leaf_and_imp and
    inv_3leaf_imp_assoc and
    inv_sarif_production_sound

  // Non-vacuity reachability witness on fixed model
  val inv_witness_not_reached: bool =
    not(seenSarifValidAccepted and seenSarifBadSev4Rejected and seen3LeafAndOrOk)
}

module buggy_whyml_printer {
  import whyml_printer_parser_base(FIX_PRINTER = false).*
}

module fixed_whyml_printer {
  import whyml_printer_parser_base(FIX_PRINTER = true).*
}
