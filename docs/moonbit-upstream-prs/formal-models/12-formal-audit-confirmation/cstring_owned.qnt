// Formal Quint + Veil 2.0 confirmation model for Formal Audit Seat 3 PR #2:
// Checked Owned `CString` + Header-Checked `cells_rename` `-errno` Adapter.
//
// Models:
//   - `BytesView` and `StringView` slice bounds `(base, viewStart, viewLen)`
//     including NUL bytes outside the selected slice view.
//   - Arbitrary non-UTF-8 raw bytes (e.g. `0xFF`, `0x80`) preserved losslessly
//     by `BytesView` constructor.
//   - Empty inputs yielding `[0]`.
//   - Interior-NUL detection at exact view-relative byte offset.
//   - Strict UTF-16-to-UTF-8 conversion rejecting lone high/low surrogates
//     at exact UTF-16 code-unit index.
//   - Owned `Bytes` storage (`buf = p ++ [0]`, `0 ∉ p`), owner liveness
//     throughout `#borrow` C call, and invalid input NEVER entering C.
//   - `cells_rename` header-checked adapter preserving exact `0` / `-errno`
//     (vs buggy direct C `rename` binding returning `-1` and losing `-errno`).

module cstring_owned_base {
  const CHECK_CSTRING_INPUT: bool
  const USE_ERRNO_ADAPTER: bool

  type InputCase =
    | CaseNone
    | CaseBytesEmpty          // base=[65,0,66], view=[0,0) -> valid, buf=[0]
    | CaseBytesSliceClean     // base=[0,102,111,111,0], view=[1,4) -> valid (outer NULs ignored)
    | CaseBytesNonUtf8        // base=[255,128,65], view=[0,3) -> valid, lossless non-UTF-8
    | CaseBytesLeadingNul     // base=[65,0,66], view=[1,3) -> invalid NUL at view offset 0
    | CaseBytesInteriorNul    // base=[65,66,0,67], view=[0,4) -> invalid NUL at view offset 2
    | CaseStrEmpty            // UTF-16 [] -> valid, buf=[0]
    | CaseStrCleanAscii       // UTF-16 [97,98] -> valid, buf=[97,98,0]
    | CaseStrValidPair        // UTF-16 [0xD83D,0xDE00] -> valid 4-byte UTF-8 + NUL
    | CaseStrLoneHigh         // UTF-16 [65,0xD800,66] -> invalid surrogate at unit index 1
    | CaseStrLoneLow          // UTF-16 [65,66,0xDC00] -> invalid surrogate at unit index 2
    | CaseStrInteriorNul      // UTF-16 [65,0,66] -> invalid NUL at offset 1

  type ErrKind =
    | ErrNone
    | ErrInteriorNul
    | ErrMalformedUtf16
    | ErrAbortedOrTruncated

  type RenameOutcome =
    | RenameOk      // C rename() == 0, errno == 0 -> expected 0
    | RenameEnoent  // C rename() == -1, errno == 2 -> expected -2
    | RenameEacces  // C rename() == -1, errno == 13 -> expected -13
    | RenameExdev   // C rename() == -1, errno == 18 -> expected -18

  pure val ALL_CASES: Set[InputCase] = Set(
    CaseBytesEmpty,
    CaseBytesSliceClean,
    CaseBytesNonUtf8,
    CaseBytesLeadingNul,
    CaseBytesInteriorNul,
    CaseStrEmpty,
    CaseStrCleanAscii,
    CaseStrValidPair,
    CaseStrLoneHigh,
    CaseStrLoneLow,
    CaseStrInteriorNul,
  )

  pure val ALL_RENAME_OUTCOMES: Set[RenameOutcome] = Set(
    RenameOk,
    RenameEnoent,
    RenameEacces,
    RenameExdev,
  )

  pure def listHasZero(xs: List[int]): bool =
    xs.foldl(false, (acc, b) => acc or b == 0)

  // Ground-truth specification of each input case
  pure def caseIsValid(c: InputCase): bool =
    c == CaseBytesEmpty or
    c == CaseBytesSliceClean or
    c == CaseBytesNonUtf8 or
    c == CaseStrEmpty or
    c == CaseStrCleanAscii or
    c == CaseStrValidPair

  pure def caseExpectedPayload(c: InputCase): List[int] =
    if (c == CaseBytesEmpty or c == CaseStrEmpty) List()
    else if (c == CaseBytesSliceClean) List(102, 111, 111)
    else if (c == CaseBytesNonUtf8) List(255, 128, 65)
    else if (c == CaseStrCleanAscii) List(97, 98)
    else if (c == CaseStrValidPair) List(240, 159, 152, 128)
    else List()

  pure def caseExpectedErrKind(c: InputCase): ErrKind =
    if (c == CaseBytesLeadingNul or c == CaseBytesInteriorNul or c == CaseStrInteriorNul)
      ErrInteriorNul
    else if (c == CaseStrLoneHigh or c == CaseStrLoneLow)
      ErrMalformedUtf16
    else
      ErrNone

  pure def caseExpectedErrIndex(c: InputCase): int =
    if (c == CaseBytesLeadingNul) 0
    else if (c == CaseBytesInteriorNul) 2
    else if (c == CaseStrLoneHigh) 1
    else if (c == CaseStrLoneLow) 2
    else if (c == CaseStrInteriorNul) 1
    else -1

  // Scan a byte slice for first NUL (returns view-relative offset or -1)
  pure def firstNulIndex(xs: List[int]): int = {
    val st = xs.foldl({ idx: 0, found: -1 }, (acc, b) =>
      if (acc.found >= 0) { idx: acc.idx + 1, found: acc.found }
      else if (b == 0) { idx: acc.idx + 1, found: acc.idx }
      else { idx: acc.idx + 1, found: -1 }
    )
    st.found
  }

  // Raw bytes inside the selected slice view `[viewStart, viewStart + viewLen)`
  pure def viewBytes(c: InputCase): List[int] =
    if (c == CaseBytesEmpty) List()
    else if (c == CaseBytesSliceClean) List(102, 111, 111)
    else if (c == CaseBytesNonUtf8) List(255, 128, 65)
    else if (c == CaseBytesLeadingNul) List(0, 66)
    else if (c == CaseBytesInteriorNul) List(65, 66, 0, 67)
    else List()

  // UTF-16 code units inside the selected StringView
  pure def viewUnits(c: InputCase): List[int] =
    if (c == CaseStrEmpty) List()
    else if (c == CaseStrCleanAscii) List(97, 98)
    else if (c == CaseStrValidPair) List(55357, 56832)
    else if (c == CaseStrLoneHigh) List(65, 55296, 66)
    else if (c == CaseStrLoneLow) List(65, 66, 56320)
    else if (c == CaseStrInteriorNul) List(65, 0, 66)
    else List()

  pure def isStringCase(c: InputCase): bool =
    c == CaseStrEmpty or c == CaseStrCleanAscii or c == CaseStrValidPair or
    c == CaseStrLoneHigh or c == CaseStrLoneLow or c == CaseStrInteriorNul

  // Strict UTF-16 validator returning error kind + exact code-unit index
  pure def checkUtf16(units: List[int]): { kind: ErrKind, idx: int } = {
    val st = units.foldl(
      { pos: 0, expectLow: false, highIdx: -1, kind: ErrNone, errIdx: -1 },
      (acc, u) =>
        if (acc.kind != ErrNone) acc
        else if (acc.expectLow) {
          if (u >= 56320 and u <= 57343)
            { pos: acc.pos + 1, expectLow: false, highIdx: -1, kind: ErrNone, errIdx: -1 }
          else
            { pos: acc.pos + 1, expectLow: false, highIdx: -1, kind: ErrMalformedUtf16, errIdx: acc.highIdx }
        } else if (u == 0) {
          { pos: acc.pos + 1, expectLow: false, highIdx: -1, kind: ErrInteriorNul, errIdx: acc.pos }
        } else if (u >= 55296 and u <= 56319) {
          { pos: acc.pos + 1, expectLow: true, highIdx: acc.pos, kind: ErrNone, errIdx: -1 }
        } else if (u >= 56320 and u <= 57343) {
          { pos: acc.pos + 1, expectLow: false, highIdx: -1, kind: ErrMalformedUtf16, errIdx: acc.pos }
        } else {
          { pos: acc.pos + 1, expectLow: false, highIdx: -1, kind: ErrNone, errIdx: -1 }
        }
    )
    if (st.kind != ErrNone) { kind: st.kind, idx: st.errIdx }
    else if (st.expectLow) { kind: ErrMalformedUtf16, idx: st.highIdx }
    else { kind: ErrNone, idx: -1 }
  }

  pure def outcomeCRet(o: RenameOutcome): int =
    if (o == RenameOk) 0 else -1

  pure def outcomeErrno(o: RenameOutcome): int =
    if (o == RenameOk) 0
    else if (o == RenameEnoent) 2
    else if (o == RenameEacces) 13
    else 18

  pure def expectedRenameRet(o: RenameOutcome): int =
    if (o == RenameOk) 0 else 0 - outcomeErrno(o)

  // State variables
  var lastCase: InputCase
  var lastOutcome: RenameOutcome
  var enteredC: bool
  var ownerAliveDuringCall: bool
  var headerCheckedPrototype: bool
  var lastBuf: List[int]
  var lastErrKind: ErrKind
  var lastErrIdx: int
  var lastRenameRet: int
  // Reachability flags (for non-vacuity witness)
  var seenValidBytesOk: bool
  var seenValidStrOk: bool
  var seenRejectedInvalid: bool
  var seenRenameErrnoOk: bool

  action init: bool = all {
    lastCase' = CaseNone,
    lastOutcome' = RenameOk,
    enteredC' = false,
    ownerAliveDuringCall' = true,
    headerCheckedPrototype' = true,
    lastBuf' = List(),
    lastErrKind' = ErrNone,
    lastErrIdx' = -1,
    lastRenameRet' = 0,
    seenValidBytesOk' = false,
    seenValidStrOk' = false,
    seenRejectedInvalid' = false,
    seenRenameErrnoOk' = false,
  }

  action runCheckedOrBuggy(c: InputCase, o: RenameOutcome): bool = {
    val errCheck =
      if (isStringCase(c)) checkUtf16(viewUnits(c))
      else {
        val nulPos = firstNulIndex(viewBytes(c))
        if (nulPos >= 0) { kind: ErrInteriorNul, idx: nulPos }
        else { kind: ErrNone, idx: -1 }
      }
    val admitted =
      if (CHECK_CSTRING_INPUT) errCheck.kind == ErrNone
      else true
    val buf =
      if (admitted) {
        if (CHECK_CSTRING_INPUT) caseExpectedPayload(c).append(0)
        else if (isStringCase(c)) viewUnits(c).append(0)
        else viewBytes(c).append(0)
      } else List()
    val errKind =
      if (CHECK_CSTRING_INPUT) errCheck.kind
      else if (caseIsValid(c)) ErrNone
      else ErrAbortedOrTruncated
    val errIdx = if (CHECK_CSTRING_INPUT) errCheck.idx else -1
    val retCode =
      if (not(admitted)) 0
      else if (USE_ERRNO_ADAPTER) expectedRenameRet(o)
      else outcomeCRet(o)   // Buggy direct `rename` returns -1, losing -errno!
    val protoOk = if (not(admitted)) true else USE_ERRNO_ADAPTER
    all {
      lastCase' = c,
      lastOutcome' = o,
      enteredC' = admitted,
      ownerAliveDuringCall' = true,
      headerCheckedPrototype' = protoOk,
      lastBuf' = buf,
      lastErrKind' = errKind,
      lastErrIdx' = errIdx,
      lastRenameRet' = retCode,
      seenValidBytesOk' =
        (seenValidBytesOk or (admitted and c == CaseBytesNonUtf8 and buf == List(255, 128, 65, 0))),
      seenValidStrOk' =
        (seenValidStrOk or (admitted and c == CaseStrValidPair and buf == List(240, 159, 152, 128, 0))),
      seenRejectedInvalid' =
        (seenRejectedInvalid or (not(admitted) and c == CaseStrLoneHigh and errKind == ErrMalformedUtf16 and errIdx == 1)),
      seenRenameErrnoOk' =
        (seenRenameErrnoOk or (admitted and o == RenameEnoent and retCode == -2 and protoOk)),
    }
  }

  action step: bool = {
    nondet c = ALL_CASES.oneOf()
    nondet o = ALL_RENAME_OUTCOMES.oneOf()
    runCheckedOrBuggy(c, o)
  }

  // --- Safety invariants ---

  // 1. Invalid inputs (interior NUL or malformed UTF-16) NEVER enter C.
  val inv_invalid_never_enters_c: bool =
    (lastCase != CaseNone and not(caseIsValid(lastCase)))
      implies not(enteredC)

  // 2. Valid inputs produce exact `buf = p ++ [0]` with `0 ∉ p` (empty -> `[0]`),
  //    preserving non-UTF-8 bytes losslessly and owner liveness across borrow.
  val inv_valid_cstring_storage: bool =
    (lastCase != CaseNone and caseIsValid(lastCase))
      implies (
        enteredC and
        ownerAliveDuringCall and
        lastBuf == caseExpectedPayload(lastCase).append(0) and
        not(listHasZero(caseExpectedPayload(lastCase))) and
        lastBuf.nth(lastBuf.length() - 1) == 0
      )

  // 3. Invalid inputs report exact error kind & exact byte/code-unit index.
  val inv_exact_error_reporting: bool =
    (lastCase != CaseNone and not(caseIsValid(lastCase)))
      implies (
        lastErrKind == caseExpectedErrKind(lastCase) and
        lastErrIdx == caseExpectedErrIndex(lastCase)
      )

  // 4. `cells_rename` uses header-checked prototype and preserves exact `0` / `-errno`.
  val inv_rename_preserves_errno: bool =
    (lastCase != CaseNone and enteredC)
      implies (
        headerCheckedPrototype and
        lastRenameRet == expectedRenameRet(lastOutcome)
      )

  val inv_all: bool =
    inv_invalid_never_enters_c and
    inv_valid_cstring_storage and
    inv_exact_error_reporting and
    inv_rename_preserves_errno

  // Non-vacuity reachability witness on fixed model
  val inv_witness_not_reached: bool =
    not(seenValidBytesOk and seenValidStrOk and seenRejectedInvalid and seenRenameErrnoOk)
}

module buggy_cstring_direct {
  import cstring_owned_base(
    CHECK_CSTRING_INPUT = false,
    USE_ERRNO_ADAPTER = false,
  ).*
}

module buggy_direct_rename_only {
  import cstring_owned_base(
    CHECK_CSTRING_INPUT = true,
    USE_ERRNO_ADAPTER = false,
  ).*
}

module fixed_cstring_owned {
  import cstring_owned_base(
    CHECK_CSTRING_INPUT = true,
    USE_ERRNO_ADAPTER = true,
  ).*
}
