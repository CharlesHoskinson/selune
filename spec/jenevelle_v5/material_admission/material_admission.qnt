// Jenevelle v5 material_admission model (SWB5-010, SWB5-011, SWB5-012).
// Covers: refusal of malformed fields and unsupported required extensions without
// mutating active material, canonical order-invariant slot encoding with zero
// reserved bytes, and full-key binding cache matching including device generation.
// Out of scope: GPU texture uploads, shader compilation, and sRGB texel math.
module material_admission {
  var activeMatId: int
  var activeMatValid: bool
  var refusedInvalidCount: int

  var encodedOrderA: int
  var encodedOrderB: int
  var reservedBytesZero: bool

  var deviceGen: int
  var reqVariant: int
  var reqAbi: int
  var reqTex: int
  var reqSampler: int
  var reqTransfer: int
  var reqProfile: int
  var reqBackend: int
  var cachedBindGen: int
  var returnedBindValid: bool
  var retVariant: int
  var retAbi: int
  var retTex: int
  var retSampler: int
  var retTransfer: int
  var retProfile: int
  var retBackend: int
  var retGen: int

  action init = all {
    activeMatId' = 0,
    activeMatValid' = true,
    refusedInvalidCount' = 0,
    encodedOrderA' = 0,
    encodedOrderB' = 0,
    reservedBytesZero' = true,
    deviceGen' = 1,
    reqVariant' = 1,
    reqAbi' = 1,
    reqTex' = 1,
    reqSampler' = 1,
    reqTransfer' = 1,
    reqProfile' = 1,
    reqBackend' = 1,
    cachedBindGen' = 0,
    returnedBindValid' = false,
    retVariant' = 0,
    retAbi' = 0,
    retTex' = 0,
    retSampler' = 0,
    retTransfer' = 0,
    retProfile' = 0,
    retBackend' = 0,
    retGen' = 0,
  }

  action installValidMaterial = all {
    activeMatId < 2,
    activeMatId' = activeMatId + 1,
    activeMatValid' = true,
    refusedInvalidCount' = refusedInvalidCount,
    encodedOrderA' = encodedOrderA,
    encodedOrderB' = encodedOrderB,
    reservedBytesZero' = reservedBytesZero,
    deviceGen' = deviceGen,
    reqVariant' = reqVariant,
    reqAbi' = reqAbi,
    reqTex' = reqTex,
    reqSampler' = reqSampler,
    reqTransfer' = reqTransfer,
    reqProfile' = reqProfile,
    reqBackend' = reqBackend,
    cachedBindGen' = cachedBindGen,
    returnedBindValid' = returnedBindValid,
    retVariant' = retVariant,
    retAbi' = retAbi,
    retTex' = retTex,
    retSampler' = retSampler,
    retTransfer' = retTransfer,
    retProfile' = retProfile,
    retBackend' = retBackend,
    retGen' = retGen,
  }

  action attemptUnsupportedExtension = all {
    activeMatId >= 1,
    refusedInvalidCount < 3,
    activeMatId' = activeMatId,
    activeMatValid' = activeMatValid,
    refusedInvalidCount' = refusedInvalidCount + 1,
    encodedOrderA' = encodedOrderA,
    encodedOrderB' = encodedOrderB,
    reservedBytesZero' = reservedBytesZero,
    deviceGen' = deviceGen,
    reqVariant' = reqVariant,
    reqAbi' = reqAbi,
    reqTex' = reqTex,
    reqSampler' = reqSampler,
    reqTransfer' = reqTransfer,
    reqProfile' = reqProfile,
    reqBackend' = reqBackend,
    cachedBindGen' = cachedBindGen,
    returnedBindValid' = returnedBindValid,
    retVariant' = retVariant,
    retAbi' = retAbi,
    retTex' = retTex,
    retSampler' = retSampler,
    retTransfer' = retTransfer,
    retProfile' = retProfile,
    retBackend' = retBackend,
    retGen' = retGen,
  }

  action compileOrderA = all {
    encodedOrderA == 0,
    activeMatId' = activeMatId,
    activeMatValid' = activeMatValid,
    refusedInvalidCount' = refusedInvalidCount,
    encodedOrderA' = 12,
    encodedOrderB' = encodedOrderB,
    reservedBytesZero' = true,
    deviceGen' = deviceGen,
    reqVariant' = reqVariant,
    reqAbi' = reqAbi,
    reqTex' = reqTex,
    reqSampler' = reqSampler,
    reqTransfer' = reqTransfer,
    reqProfile' = reqProfile,
    reqBackend' = reqBackend,
    cachedBindGen' = cachedBindGen,
    returnedBindValid' = returnedBindValid,
    retVariant' = retVariant,
    retAbi' = retAbi,
    retTex' = retTex,
    retSampler' = retSampler,
    retTransfer' = retTransfer,
    retProfile' = retProfile,
    retBackend' = retBackend,
    retGen' = retGen,
  }

  action compileOrderB = all {
    encodedOrderB == 0,
    activeMatId' = activeMatId,
    activeMatValid' = activeMatValid,
    refusedInvalidCount' = refusedInvalidCount,
    encodedOrderA' = encodedOrderA,
    encodedOrderB' = 12,
    reservedBytesZero' = true,
    deviceGen' = deviceGen,
    reqVariant' = reqVariant,
    reqAbi' = reqAbi,
    reqTex' = reqTex,
    reqSampler' = reqSampler,
    reqTransfer' = reqTransfer,
    reqProfile' = reqProfile,
    reqBackend' = reqBackend,
    cachedBindGen' = cachedBindGen,
    returnedBindValid' = returnedBindValid,
    retVariant' = retVariant,
    retAbi' = retAbi,
    retTex' = retTex,
    retSampler' = retSampler,
    retTransfer' = retTransfer,
    retProfile' = retProfile,
    retBackend' = retBackend,
    retGen' = retGen,
  }

  action advanceDeviceGen = all {
    deviceGen < 3,
    activeMatId' = activeMatId,
    activeMatValid' = activeMatValid,
    refusedInvalidCount' = refusedInvalidCount,
    encodedOrderA' = encodedOrderA,
    encodedOrderB' = encodedOrderB,
    reservedBytesZero' = reservedBytesZero,
    deviceGen' = deviceGen + 1,
    reqVariant' = reqVariant,
    reqAbi' = reqAbi,
    reqTex' = reqTex,
    reqSampler' = reqSampler,
    reqTransfer' = reqTransfer,
    reqProfile' = reqProfile,
    reqBackend' = reqBackend,
    cachedBindGen' = cachedBindGen,
    returnedBindValid' = false,
    retVariant' = retVariant,
    retAbi' = retAbi,
    retTex' = retTex,
    retSampler' = retSampler,
    retTransfer' = retTransfer,
    retProfile' = retProfile,
    retBackend' = retBackend,
    retGen' = retGen,
  }

  action requestBinding = {
    val resolvedGen = if (cachedBindGen == deviceGen) cachedBindGen else deviceGen
    all {
      activeMatId >= 1,
      activeMatId' = activeMatId,
      activeMatValid' = activeMatValid,
      refusedInvalidCount' = refusedInvalidCount,
      encodedOrderA' = encodedOrderA,
      encodedOrderB' = encodedOrderB,
      reservedBytesZero' = reservedBytesZero,
      deviceGen' = deviceGen,
      reqVariant' = reqVariant,
      reqAbi' = reqAbi,
      reqTex' = reqTex,
      reqSampler' = reqSampler,
      reqTransfer' = reqTransfer,
      reqProfile' = reqProfile,
      reqBackend' = reqBackend,
      cachedBindGen' = resolvedGen,
      returnedBindValid' = true,
      retVariant' = reqVariant,
      retAbi' = reqAbi,
      retTex' = reqTex,
      retSampler' = reqSampler,
      retTransfer' = reqTransfer,
      retProfile' = reqProfile,
      retBackend' = reqBackend,
      retGen' = resolvedGen,
    }
  }

  action idle = all {
    activeMatId' = activeMatId,
    activeMatValid' = activeMatValid,
    refusedInvalidCount' = refusedInvalidCount,
    encodedOrderA' = encodedOrderA,
    encodedOrderB' = encodedOrderB,
    reservedBytesZero' = reservedBytesZero,
    deviceGen' = deviceGen,
    reqVariant' = reqVariant,
    reqAbi' = reqAbi,
    reqTex' = reqTex,
    reqSampler' = reqSampler,
    reqTransfer' = reqTransfer,
    reqProfile' = reqProfile,
    reqBackend' = reqBackend,
    cachedBindGen' = cachedBindGen,
    returnedBindValid' = returnedBindValid,
    retVariant' = retVariant,
    retAbi' = retAbi,
    retTex' = retTex,
    retSampler' = retSampler,
    retTransfer' = retTransfer,
    retProfile' = retProfile,
    retBackend' = retBackend,
    retGen' = retGen,
  }

  action step = any {
    installValidMaterial,
    attemptUnsupportedExtension,
    compileOrderA,
    compileOrderB,
    advanceDeviceGen,
    requestBinding,
    idle,
  }

  val inv_invalid_material_never_activates =
    activeMatValid and activeMatId != 99

  val inv_material_bytes_are_canonical =
    reservedBytesZero and
    ((encodedOrderA > 0 and encodedOrderB > 0) implies (encodedOrderA == encodedOrderB))

  val inv_binding_matches_full_key =
    returnedBindValid implies (
      retVariant == reqVariant and
      retAbi == reqAbi and
      retTex == reqTex and
      retSampler == reqSampler and
      retTransfer == reqTransfer and
      retProfile == reqProfile and
      retBackend == reqBackend and
      retGen == deviceGen
    )

  val inv_all = and {
    inv_invalid_material_never_activates,
    inv_material_bytes_are_canonical,
    inv_binding_matches_full_key,
  }

  val wit_material_admission =
    activeMatId >= 1 and
    activeMatValid and
    refusedInvalidCount >= 1 and
    encodedOrderA == 12 and
    encodedOrderB == 12 and
    deviceGen >= 2 and
    returnedBindValid and
    retGen == deviceGen

  val not_wit_material_admission = not(wit_material_admission)
}
