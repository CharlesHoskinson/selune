// Jenevelle v5 capture_pair model (SWB5-068, SWB5-070).
// Covers: exact capture-identity tuple pairing before any metric runs, and
// reference-derived tolerance envelope freezing with all repeat/cross-renderer
// pairs, single-fault controls, finite P < N, and midpoint 2T = P + N.
// Out of scope: image rasterization, CIEDE2000, and Gaussian SSIM arithmetic.
module capture_pair {
  var metricRan: bool
  var lhsAsset: int
  var lhsProfile: int
  var lhsFixture: int
  var lhsClip: int
  var lhsSampleNum: int
  var lhsSampleDen: int
  var lhsColorProfile: int
  var rhsAsset: int
  var rhsProfile: int
  var rhsFixture: int
  var rhsClip: int
  var rhsSampleNum: int
  var rhsSampleDen: int
  var rhsColorProfile: int
  var mismatchRefused: bool

  var profileSealed: bool
  var repeatPairsCount: int
  var crossPairsCount: int
  var faultControlsCount: int
  var fromFrozenRefsOnly: bool
  var envP: int
  var envN: int
  var envTwoT: int

  action init = all {
    metricRan' = false,
    lhsAsset' = 1,
    lhsProfile' = 1,
    lhsFixture' = 1,
    lhsClip' = 1,
    lhsSampleNum' = 12,
    lhsSampleDen' = 24,
    lhsColorProfile' = 1,
    rhsAsset' = 1,
    rhsProfile' = 1,
    rhsFixture' = 1,
    rhsClip' = 1,
    rhsSampleNum' = 12,
    rhsSampleDen' = 24,
    rhsColorProfile' = 1,
    mismatchRefused' = false,
    profileSealed' = false,
    repeatPairsCount' = 0,
    crossPairsCount' = 0,
    faultControlsCount' = 0,
    fromFrozenRefsOnly' = true,
    envP' = 0,
    envN' = 0,
    envTwoT' = 0,
  }

  action admitExactPair = all {
    not(metricRan),
    metricRan' = true,
    lhsAsset' = 1,
    lhsProfile' = 1,
    lhsFixture' = 1,
    lhsClip' = 1,
    lhsSampleNum' = 12,
    lhsSampleDen' = 24,
    lhsColorProfile' = 1,
    rhsAsset' = 1,
    rhsProfile' = 1,
    rhsFixture' = 1,
    rhsClip' = 1,
    rhsSampleNum' = 12,
    rhsSampleDen' = 24,
    rhsColorProfile' = 1,
    mismatchRefused' = mismatchRefused,
    profileSealed' = profileSealed,
    repeatPairsCount' = repeatPairsCount,
    crossPairsCount' = crossPairsCount,
    faultControlsCount' = faultControlsCount,
    fromFrozenRefsOnly' = fromFrozenRefsOnly,
    envP' = envP,
    envN' = envN,
    envTwoT' = envTwoT,
  }

  action attemptColorProfileMismatch = {
    val candColorProfile = 2
    val matchOk = candColorProfile == lhsColorProfile
    all {
      not(mismatchRefused),
      metricRan' = if (matchOk) true else metricRan,
      lhsAsset' = lhsAsset,
      lhsProfile' = lhsProfile,
      lhsFixture' = lhsFixture,
      lhsClip' = lhsClip,
      lhsSampleNum' = lhsSampleNum,
      lhsSampleDen' = lhsSampleDen,
      lhsColorProfile' = lhsColorProfile,
      rhsAsset' = rhsAsset,
      rhsProfile' = rhsProfile,
      rhsFixture' = rhsFixture,
      rhsClip' = rhsClip,
      rhsSampleNum' = rhsSampleNum,
      rhsSampleDen' = rhsSampleDen,
      rhsColorProfile' = if (matchOk) candColorProfile else rhsColorProfile,
      mismatchRefused' = if (matchOk) mismatchRefused else true,
      profileSealed' = profileSealed,
      repeatPairsCount' = repeatPairsCount,
      crossPairsCount' = crossPairsCount,
      faultControlsCount' = faultControlsCount,
      fromFrozenRefsOnly' = fromFrozenRefsOnly,
      envP' = envP,
      envN' = envN,
      envTwoT' = envTwoT,
    }
  }

  action stageCompleteReferenceInputs = all {
    not(profileSealed),
    metricRan' = metricRan,
    lhsAsset' = lhsAsset,
    lhsProfile' = lhsProfile,
    lhsFixture' = lhsFixture,
    lhsClip' = lhsClip,
    lhsSampleNum' = lhsSampleNum,
    lhsSampleDen' = lhsSampleDen,
    lhsColorProfile' = lhsColorProfile,
    rhsAsset' = rhsAsset,
    rhsProfile' = rhsProfile,
    rhsFixture' = rhsFixture,
    rhsClip' = rhsClip,
    rhsSampleNum' = rhsSampleNum,
    rhsSampleDen' = rhsSampleDen,
    rhsColorProfile' = rhsColorProfile,
    mismatchRefused' = mismatchRefused,
    profileSealed' = profileSealed,
    repeatPairsCount' = 2,
    crossPairsCount' = 4,
    faultControlsCount' = 4,
    fromFrozenRefsOnly' = true,
    envP' = 10,
    envN' = 30,
    envTwoT' = envTwoT,
  }

  action stageMissingCrossPairInputs = all {
    not(profileSealed),
    metricRan' = metricRan,
    lhsAsset' = lhsAsset,
    lhsProfile' = lhsProfile,
    lhsFixture' = lhsFixture,
    lhsClip' = lhsClip,
    lhsSampleNum' = lhsSampleNum,
    lhsSampleDen' = lhsSampleDen,
    lhsColorProfile' = lhsColorProfile,
    rhsAsset' = rhsAsset,
    rhsProfile' = rhsProfile,
    rhsFixture' = rhsFixture,
    rhsClip' = rhsClip,
    rhsSampleNum' = rhsSampleNum,
    rhsSampleDen' = rhsSampleDen,
    rhsColorProfile' = rhsColorProfile,
    mismatchRefused' = mismatchRefused,
    profileSealed' = profileSealed,
    repeatPairsCount' = 2,
    crossPairsCount' = 3,
    faultControlsCount' = 4,
    fromFrozenRefsOnly' = true,
    envP' = 10,
    envN' = 30,
    envTwoT' = envTwoT,
  }

  action sealToleranceProfile = all {
    not(profileSealed),
    repeatPairsCount == 2,
    crossPairsCount >= 3,
    faultControlsCount == 4,
    fromFrozenRefsOnly,
    envP >= 0,
    envP < envN,
    metricRan' = metricRan,
    lhsAsset' = lhsAsset,
    lhsProfile' = lhsProfile,
    lhsFixture' = lhsFixture,
    lhsClip' = lhsClip,
    lhsSampleNum' = lhsSampleNum,
    lhsSampleDen' = lhsSampleDen,
    lhsColorProfile' = lhsColorProfile,
    rhsAsset' = rhsAsset,
    rhsProfile' = rhsProfile,
    rhsFixture' = rhsFixture,
    rhsClip' = rhsClip,
    rhsSampleNum' = rhsSampleNum,
    rhsSampleDen' = rhsSampleDen,
    rhsColorProfile' = rhsColorProfile,
    mismatchRefused' = mismatchRefused,
    profileSealed' = true,
    repeatPairsCount' = repeatPairsCount,
    crossPairsCount' = crossPairsCount,
    faultControlsCount' = faultControlsCount,
    fromFrozenRefsOnly' = fromFrozenRefsOnly,
    envP' = envP,
    envN' = envN,
    envTwoT' = envP + envN,
  }

  action idle = all {
    metricRan' = metricRan,
    lhsAsset' = lhsAsset,
    lhsProfile' = lhsProfile,
    lhsFixture' = lhsFixture,
    lhsClip' = lhsClip,
    lhsSampleNum' = lhsSampleNum,
    lhsSampleDen' = lhsSampleDen,
    lhsColorProfile' = lhsColorProfile,
    rhsAsset' = rhsAsset,
    rhsProfile' = rhsProfile,
    rhsFixture' = rhsFixture,
    rhsClip' = rhsClip,
    rhsSampleNum' = rhsSampleNum,
    rhsSampleDen' = rhsSampleDen,
    rhsColorProfile' = rhsColorProfile,
    mismatchRefused' = mismatchRefused,
    profileSealed' = profileSealed,
    repeatPairsCount' = repeatPairsCount,
    crossPairsCount' = crossPairsCount,
    faultControlsCount' = faultControlsCount,
    fromFrozenRefsOnly' = fromFrozenRefsOnly,
    envP' = envP,
    envN' = envN,
    envTwoT' = envTwoT,
  }

  action step = any {
    admitExactPair,
    attemptColorProfileMismatch,
    stageCompleteReferenceInputs,
    stageMissingCrossPairInputs,
    sealToleranceProfile,
    idle,
  }

  val inv_compared_capture_has_matching_identity =
    metricRan implies (
      lhsAsset == rhsAsset and
      lhsProfile == rhsProfile and
      lhsFixture == rhsFixture and
      lhsClip == rhsClip and
      lhsSampleNum == rhsSampleNum and
      lhsSampleDen == rhsSampleDen and
      lhsSampleDen >= 1 and
      lhsColorProfile == rhsColorProfile
    )

  val inv_sealed_tolerance_uses_reference_envelope =
    profileSealed implies (
      repeatPairsCount == 2 and
      crossPairsCount == 4 and
      faultControlsCount == 4 and
      fromFrozenRefsOnly and
      envP >= 0 and
      envP < envN and
      envTwoT == envP + envN
    )

  val inv_all = and {
    inv_compared_capture_has_matching_identity,
    inv_sealed_tolerance_uses_reference_envelope,
  }

  val wit_capture_pair =
    metricRan and
    mismatchRefused and
    profileSealed and
    envTwoT == envP + envN and
    envP < envN

  val not_wit_capture_pair = not(wit_capture_pair)
}
