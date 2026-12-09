// Jenevelle v4 GlbAccessorModel (SWB4-041, SWB4-042).
// Covers: GLB 2.0 header/chunk envelope validation, subtraction-safe accessor
// byte-span bounds inside declared bufferView capacity, and byte alignment.
// Out of scope: IEEE-754 vertex float decoding and meshopt/Draco extension codecs.
module glb_accessor {
  pure val defect = 2
  pure val VIEW_LEN = 64

  type GlbGate = {
    headerValid: bool,
    chunksValid: bool,
    viewByteLen: int,
    admittedHeader: bool,
    admittedSpanEnd: int,
    admittedStrideAligned: bool,
    admittedCount: int
  }

  var s: GlbGate

  pure def spanFits(viewLen: int, offset: int, count: int, stride: int, elemSize: int): bool =
    if (count <= 0) (offset >= 0 and offset <= viewLen)
    else (
      offset >= 0 and
      elemSize >= 0 and
      stride >= elemSize and
      offset <= viewLen and
      elemSize <= viewLen - offset and
      (count - 1) * stride <= viewLen - offset - elemSize
    )

  action init = s' = {
    headerValid: false,
    chunksValid: false,
    viewByteLen: VIEW_LEN,
    admittedHeader: false,
    admittedSpanEnd: 0,
    admittedStrideAligned: true,
    admittedCount: 0
  }

  // Valid GLB 2.0 envelope + aligned interleaved accessor ending at 60 <= 64.
  action admitValidGlb = all {
    s.admittedCount < 3,
    spanFits(s.viewByteLen, 16, 3, 16, 12),
    (16 % 4 == 0) and (16 % 4 == 0),
    s' = s.with("headerValid", true)
          .with("chunksValid", true)
          .with("admittedHeader", true)
          .with("admittedSpanEnd", 16 + (3 - 1) * 16 + 12)
          .with("admittedStrideAligned", true)
          .with("admittedCount", s.admittedCount + 1)
  }

  // Malformed GLB header/chunk layout (truncated or duplicate JSON chunk).
  action offerBadHeader = all {
    val hdrOk = false
    val admit = if (defect == 1) true else hdrOk
    s' = if (admit)
      s.with("headerValid", false).with("chunksValid", false).with("admittedHeader", true)
    else s
  }

  // Accessor whose strided span (48 + 16 + 12 = 76) exceeds viewByteLen (64).
  action offerOverrunAccessor = all {
    val offset = 48
    val count = 2
    val stride = 16
    val elemSize = 12
    val fits = spanFits(s.viewByteLen, offset, count, stride, elemSize)
    val admit = if (defect == 2) true else fits
    val spanEnd = offset + (count - 1) * stride + elemSize
    s' = if (admit) s.with("admittedSpanEnd", spanEnd) else s
  }

  // Accessor with unaligned byte offset (18 % 4 != 0) whose end (30) still fits 64.
  action offerUnalignedAccessor = all {
    val offset = 18
    val aligned = (offset % 4 == 0)
    val admit = if (defect == 3) true else aligned
    s' = if (admit) s.with("admittedStrideAligned", false) else s
  }

  action idle = s' = s

  action step = any {
    admitValidGlb,
    offerBadHeader,
    offerOverrunAccessor,
    offerUnalignedAccessor,
    idle
  }

  val inv_valid_envelope = s.admittedHeader implies (s.headerValid and s.chunksValid)
  val inv_accessor_within_view = s.admittedSpanEnd >= 0 and s.admittedSpanEnd <= s.viewByteLen
  val inv_accessor_aligned = s.admittedStrideAligned
  val inv_all = and { inv_valid_envelope, inv_accessor_within_view, inv_accessor_aligned }
  val wit_glb_admitted = s.admittedHeader and s.headerValid and s.chunksValid and s.admittedSpanEnd == 60 and s.admittedCount >= 1
  val not_wit_glb_admitted = not(wit_glb_admitted)
}
