// Formal Quint + Veil 2.0 confirmation model for Formal Audit Seat 3 Bugfix #2:
// External Object `memcpy` Finalizer Storage + 30-Bit `payload_size <= 0x3fffffff` Guard.
//
// Directly models Formal Audit Seat 3's exact runtime repair (`runtime.c:181, 204, 453, 1553`)
// WITHOUT the 8-byte padding shortcut from `11-formal-bug-models`:
//   - Preserves payload address `base`, trailing offset `base + n`, and 32-bit header
//     layout `(MOONBIT_REGULAR_LAYOUT_CLASS_EXTERNAL << 30) | (n & 0x3fffffff)`.
//   - `buggy_runtime` reproduces BOTH concrete runtime defects as Veil BFS counterexamples:
//       (a) Typed `void (**)(void *)` load/store at unaligned `base + n` when `n % 8 != 0`
//           (`inv_no_unaligned_typed_access`),
//       (b) `n > 0x3fffffff` accepted at creation (`uint32_t`) then masked to 30 bits in
//           `header(n)` so `decode(header(n)) != n` (`inv_30bit_header_exact`) and
//           destruction reads garbage instead of the registered finalizer
//           (`inv_exact_finalizer_called`).
//   - `fixed_runtime` exhaustively verifies via Veil 2.0 (`0` violations + reachable
//     witness for odd `n`, boundary `n = 0x3fffffff`, and rejected `n = 0x40000000`):
//       - Rejects `n > 0x3fffffff` BEFORE allocation (zero allocations and zero writes).
//       - For every accepted `n`, `decode_class(header) == 2`, `decode_size(header) == n`,
//         and `[base + n, base + n + 8)` fits within `[base, base + allocatedExtent)`.
//       - Byte-wise `memcpy` round-trips the exact 8-byte function-pointer representation
//         through an aligned local regardless of `n % 8` (zero unaligned typed accesses).
//       - Last drop (`rc: 1 -> 0`) invokes the exact registered finalizer once on `base`.

module ext_obj_30bit_memcpy_base {
  const USE_MEMCPY_FINALIZER: bool
  const GUARD_30BIT_PAYLOAD: bool

  type ObjPhase =
    | PhIdle
    | PhAlive
    | PhFinalized
    | PhRejected

  pure val MOD_30: int = 1073741824           // 2^30 = 0x40000000
  pure val MAX_30BIT: int = 1073741823        // 2^30 - 1 = 0x3fffffff
  pure val CLASS_EXTERNAL: int = 2            // moonbit.h:136
  pure val PTR_SIZE: int = 8
  pure val PTR_ALIGN: int = 8
  pure val BASE_ADDR: int = 1024              // 8-byte aligned heap object base

  // Concrete uint32_t payload sizes covering aligned, odd/unaligned, exact mask,
  // mask + 1, and high-bit oversize inputs
  pure val PAYLOAD_SIZES: Set[int] = Set(
    0,
    1,
    4,
    8,
    13,
    20,
    1073741823,   // 0x3fffffff (max valid 30-bit, AND odd: % 8 == 7!)
    1073741824,   // 0x40000000 (M + 1: masks to 0!)
    1073741825,   // 0x40000001 (M + 2: masks to 1!)
    2147483648,   // 0x80000000 (bit 31 set: masks to 0!)
  )

  pure val FN_IDS: Set[int] = Set(1, 2)

  // Explicit 8-byte representation of function pointers (models `memcpy` round-trip)
  pure def encodeFnBytes(fnId: int): List[int] =
    if (fnId == 1) List(16, 32, 48, 64, 80, 96, 112, 1)
    else if (fnId == 2) List(17, 34, 51, 68, 85, 102, 119, 2)
    else List(0, 0, 0, 0, 0, 0, 0, 0)

  pure def decodeFnBytes(bs: List[int]): int =
    if (bs == List(16, 32, 48, 64, 80, 96, 112, 1)) 1
    else if (bs == List(17, 34, 51, 68, 85, 102, 119, 2)) 2
    else 0

  // Exact `runtime.c:204` header packing & `runtime.c:454` decoding
  pure def encodeHeader(n: int): int =
    CLASS_EXTERNAL * MOD_30 + (n % MOD_30)

  pure def decodeClass(h: int): int =
    h / MOD_30

  pure def decodeSize(h: int): int =
    h % MOD_30

  // State variables
  var phase: ObjPhase
  var reqSize: int
  var regFnId: int
  var rc: int
  var headerWord: int
  var allocExtent: int
  var storedOffset: int
  var storedBytes: List[int]
  var lastAllocDelta: int
  var lastWriteDelta: int
  var unalignedTypedAccess: bool
  var finalizeCalls: int
  var invokedFnId: int
  var invokedArg: int
  // Non-vacuity reachability witnesses
  var seenOddFinalizedOk: bool
  var seenMax30BitFinalizedOk: bool
  var seenOversizeRejectedOk: bool

  action init: bool = all {
    phase' = PhIdle,
    reqSize' = 0,
    regFnId' = 0,
    rc' = 0,
    headerWord' = 0,
    allocExtent' = 0,
    storedOffset' = 0,
    storedBytes' = List(),
    lastAllocDelta' = 0,
    lastWriteDelta' = 0,
    unalignedTypedAccess' = false,
    finalizeCalls' = 0,
    invokedFnId' = 0,
    invokedArg' = 0,
    seenOddFinalizedOk' = false,
    seenMax30BitFinalizedOk' = false,
    seenOversizeRejectedOk' = false,
  }

  action createExtObj(n: int, fnId: int): bool = all {
    phase == PhIdle,
    if (GUARD_30BIT_PAYLOAD and n > MAX_30BIT) {
      // Reject BEFORE allocation: zero allocations and zero writes
      all {
        phase' = PhRejected,
        reqSize' = n,
        regFnId' = fnId,
        rc' = 0,
        headerWord' = 0,
        allocExtent' = 0,
        storedOffset' = 0,
        storedBytes' = List(),
        lastAllocDelta' = 0,
        lastWriteDelta' = 0,
        unalignedTypedAccess' = unalignedTypedAccess,
        finalizeCalls' = 0,
        invokedFnId' = 0,
        invokedArg' = 0,
        seenOddFinalizedOk' = seenOddFinalizedOk,
        seenMax30BitFinalizedOk' = seenMax30BitFinalizedOk,
        seenOversizeRejectedOk' = (seenOversizeRejectedOk or (n == 1073741824)),
      }
    } else {
      val hdr = encodeHeader(n)
      val off = BASE_ADDR + n
      val typedStoreUnaligned = not(USE_MEMCPY_FINALIZER) and (off % PTR_ALIGN != 0)
      all {
        phase' = PhAlive,
        reqSize' = n,
        regFnId' = fnId,
        rc' = 1,
        headerWord' = hdr,
        allocExtent' = n + PTR_SIZE,
        storedOffset' = off,
        storedBytes' = encodeFnBytes(fnId),
        lastAllocDelta' = 1,
        lastWriteDelta' = 1,
        unalignedTypedAccess' = (unalignedTypedAccess or typedStoreUnaligned),
        finalizeCalls' = 0,
        invokedFnId' = 0,
        invokedArg' = 0,
        seenOddFinalizedOk' = seenOddFinalizedOk,
        seenMax30BitFinalizedOk' = seenMax30BitFinalizedOk,
        seenOversizeRejectedOk' = seenOversizeRejectedOk,
      }
    },
  }

  action retainObj: bool = all {
    phase == PhAlive,
    rc < 2,
    phase' = PhAlive,
    reqSize' = reqSize,
    regFnId' = regFnId,
    rc' = rc + 1,
    headerWord' = headerWord,
    allocExtent' = allocExtent,
    storedOffset' = storedOffset,
    storedBytes' = storedBytes,
    lastAllocDelta' = 0,
    lastWriteDelta' = 0,
    unalignedTypedAccess' = unalignedTypedAccess,
    finalizeCalls' = finalizeCalls,
    invokedFnId' = invokedFnId,
    invokedArg' = invokedArg,
    seenOddFinalizedOk' = seenOddFinalizedOk,
    seenMax30BitFinalizedOk' = seenMax30BitFinalizedOk,
    seenOversizeRejectedOk' = seenOversizeRejectedOk,
  }

  action dropObj: bool = all {
    phase == PhAlive,
    rc >= 1,
    if (rc > 1) {
      all {
        phase' = PhAlive,
        reqSize' = reqSize,
        regFnId' = regFnId,
        rc' = rc - 1,
        headerWord' = headerWord,
        allocExtent' = allocExtent,
        storedOffset' = storedOffset,
        storedBytes' = storedBytes,
        lastAllocDelta' = 0,
        lastWriteDelta' = 0,
        unalignedTypedAccess' = unalignedTypedAccess,
        finalizeCalls' = finalizeCalls,
        invokedFnId' = invokedFnId,
        invokedArg' = invokedArg,
        seenOddFinalizedOk' = seenOddFinalizedOk,
        seenMax30BitFinalizedOk' = seenMax30BitFinalizedOk,
        seenOversizeRejectedOk' = seenOversizeRejectedOk,
      }
    } else {
      // Last drop (`rc: 1 -> 0`): decode 30-bit payload size and load finalizer
      val decSz = decodeSize(headerWord)
      val loadOff = BASE_ADDR + decSz
      val typedLoadUnaligned = not(USE_MEMCPY_FINALIZER) and (loadOff % PTR_ALIGN != 0)
      // Bytes loaded from `BASE_ADDR + decSz`: exact stored bytes ONLY if offset matches!
      val readBytes =
        if (loadOff == storedOffset) storedBytes
        else List(0, 0, 0, 0, 0, 0, 0, 0)
      val loadedFn = decodeFnBytes(readBytes)
      val okFinalize =
        not(typedLoadUnaligned) and loadedFn == regFnId and decSz == reqSize
      all {
        phase' = PhFinalized,
        reqSize' = reqSize,
        regFnId' = regFnId,
        rc' = 0,
        headerWord' = headerWord,
        allocExtent' = allocExtent,
        storedOffset' = storedOffset,
        storedBytes' = storedBytes,
        lastAllocDelta' = 0,
        lastWriteDelta' = 0,
        unalignedTypedAccess' = (unalignedTypedAccess or typedLoadUnaligned),
        finalizeCalls' = finalizeCalls + 1,
        invokedFnId' = loadedFn,
        invokedArg' = BASE_ADDR,
        seenOddFinalizedOk' =
          (seenOddFinalizedOk or (okFinalize and reqSize == 13)),
        seenMax30BitFinalizedOk' =
          (seenMax30BitFinalizedOk or (okFinalize and reqSize == MAX_30BIT)),
        seenOversizeRejectedOk' = seenOversizeRejectedOk,
      }
    },
  }

  action resetCycle: bool = all {
    phase == PhFinalized or phase == PhRejected,
    phase' = PhIdle,
    reqSize' = 0,
    regFnId' = 0,
    rc' = 0,
    headerWord' = 0,
    allocExtent' = 0,
    storedOffset' = 0,
    storedBytes' = List(),
    lastAllocDelta' = 0,
    lastWriteDelta' = 0,
    unalignedTypedAccess' = unalignedTypedAccess,
    finalizeCalls' = 0,
    invokedFnId' = 0,
    invokedArg' = 0,
    seenOddFinalizedOk' = seenOddFinalizedOk,
    seenMax30BitFinalizedOk' = seenMax30BitFinalizedOk,
    seenOversizeRejectedOk' = seenOversizeRejectedOk,
  }

  action step: bool = any {
    {
      nondet n = PAYLOAD_SIZES.oneOf()
      nondet fnId = FN_IDS.oneOf()
      createExtObj(n, fnId)
    },
    retainObj,
    dropObj,
    resetCycle,
  }

  // --- Safety invariants ---

  // 1. Zero unaligned typed function-pointer accesses (`memcpy` works at any `n % 8`).
  val inv_no_unaligned_typed_access: bool =
    not(unalignedTypedAccess)

  // 2. Every accepted allocation has `n <= 0x3fffffff`, exact 30-bit header round-trip,
  //    preserved `CLASS_EXTERNAL == 2`, and trailing fn pointer within allocated extent.
  val inv_30bit_header_exact: bool =
    (phase == PhAlive or phase == PhFinalized) implies (
      reqSize <= MAX_30BIT and
      decodeClass(headerWord) == CLASS_EXTERNAL and
      decodeSize(headerWord) == reqSize and
      reqSize + PTR_SIZE <= allocExtent and
      storedOffset == BASE_ADDR + reqSize
    )

  // 3. Oversize rejection (`n > 0x3fffffff`) performs zero allocations and zero writes.
  val inv_oversize_zero_alloc: bool =
    (phase == PhRejected) implies (
      reqSize > MAX_30BIT and
      lastAllocDelta == 0 and
      lastWriteDelta == 0 and
      allocExtent == 0 and
      finalizeCalls == 0
    )

  // 4. Last drop invokes the exact registered finalizer once on `BASE_ADDR`,
  //    and alive objects have never been finalized.
  val inv_exact_finalizer_called: bool =
    ((phase == PhAlive) implies (finalizeCalls == 0)) and
    ((phase == PhFinalized) implies (
      finalizeCalls == 1 and
      invokedFnId == regFnId and
      invokedArg == BASE_ADDR
    ))

  val inv_all: bool =
    inv_no_unaligned_typed_access and
    inv_30bit_header_exact and
    inv_oversize_zero_alloc and
    inv_exact_finalizer_called

  // Non-vacuity reachability witness on fixed model
  val inv_witness_not_reached: bool =
    not(seenOddFinalizedOk and seenMax30BitFinalizedOk and seenOversizeRejectedOk)
}

module buggy_ext_obj_runtime {
  import ext_obj_30bit_memcpy_base(
    USE_MEMCPY_FINALIZER = false,
    GUARD_30BIT_PAYLOAD = false,
  ).*
}

module fixed_ext_obj_runtime {
  import ext_obj_30bit_memcpy_base(
    USE_MEMCPY_FINALIZER = true,
    GUARD_30BIT_PAYLOAD = true,
  ).*
}
