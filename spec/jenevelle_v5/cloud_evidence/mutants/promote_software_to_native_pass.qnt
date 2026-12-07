// Jenevelle v5 cloud_evidence model (SWB5-081, SWB5-088, SWB5-102, SWB5-104, SWB5-106).
// Covers: native hardware classification facts (strictly separate from cloud row
// settlement), software-only inconclusive reporting, missing/blocked credential
// settlement with zero session requests/retries/prompts, observed-renderer cloud
// row classification, and terminal matrix completeness with teardown records.
// Out of scope: live BrowserStack HTTPS transport, WebDriver wire frames, and pixels.
module cloud_evidence {
  // SWB5-081: Native hardware classifier (strictly separate from cloud row settlement)
  // nativeClass: 0 = none, 1 = hardware_webgpu, 2 = software_webgpu, 3 = webgl2_fallback, 4 = inconclusive
  type NativeState = {
    settled: bool,
    cls: int,
    adapterNonNull: bool,
    fallbackFalse: bool,
    vendorNonEmpty: bool,
    archNonEmpty: bool,
    wgslReadbackOk: bool,
    graphicsCorroborated: bool,
    browserDeviceEmpty: bool,
    browserDescEmpty: bool,
  }

  // SWB5-088: Host hardware availability reporting
  // hardwareVerdict: 0 = none, 1 = passed, 6 = unknown, 7 = unsupported
  type HostState = {
    attemptFinished: bool,
    eligibleNativeSession: bool,
    hardwareVerdict: int,
  }

  // SWB5-102: Credential launcher & injected env settlement
  type CredState = {
    exit75Settled: bool,
    emptyEnvSettled: bool,
    faultActive: bool,
    rowVerdict: int,
    rowBlocked: bool,
    sessionRequests: int,
    launcherRetries: int,
    secretPrompts: int,
  }

  // SWB5-104: Cloud row settlement (strictly separate from NativeState)
  // requestedMode: 1 = preferred_webgpu, 3 = forced_webgl2
  // observedRenderer/settledClass: 0 = none, 1 = hardware_webgpu, 2 = software_webgpu, 3 = webgl2_fallback, 4 = inconclusive
  type CloudState = {
    rowSettled: bool,
    requestedMode: int,
    observedRenderer: int,
    settledClass: int,
  }

  // SWB5-106: Matrix completeness and teardown accounting
  // row*Verdict: 0 = pending, 1 = passed, 5 = timeout
  type MatrixState = {
    plannedRows: int,
    complete: bool,
    settledRows: int,
    row0Verdict: int,
    row0SessionStarted: bool,
    row0TeardownRecorded: bool,
    row1Verdict: int,
    row1SessionStarted: bool,
    row1TeardownRecorded: bool,
  }

  var nativeSt: NativeState
  var hostSt: HostState
  var credSt: CredState
  var cloudSt: CloudState
  var matrixSt: MatrixState

  action init = all {
    nativeSt' = {
      settled: false,
      cls: 0,
      adapterNonNull: false,
      fallbackFalse: false,
      vendorNonEmpty: false,
      archNonEmpty: false,
      wgslReadbackOk: false,
      graphicsCorroborated: false,
      browserDeviceEmpty: false,
      browserDescEmpty: false,
    },
    hostSt' = {
      attemptFinished: false,
      eligibleNativeSession: false,
      hardwareVerdict: 0,
    },
    credSt' = {
      exit75Settled: false,
      emptyEnvSettled: false,
      faultActive: false,
      rowVerdict: 0,
      rowBlocked: false,
      sessionRequests: 0,
      launcherRetries: 0,
      secretPrompts: 0,
    },
    cloudSt' = {
      rowSettled: false,
      requestedMode: 1,
      observedRenderer: 0,
      settledClass: 0,
    },
    matrixSt' = {
      plannedRows: 2,
      complete: false,
      settledRows: 0,
      row0Verdict: 0,
      row0SessionStarted: false,
      row0TeardownRecorded: false,
      row1Verdict: 0,
      row1SessionStarted: false,
      row1TeardownRecorded: false,
    },
  }

  action classifyCorroboratedNativeHw = all {
    not(nativeSt.settled),
    nativeSt' = {
      settled: true,
      cls: 1,
      adapterNonNull: true,
      fallbackFalse: true,
      vendorNonEmpty: true,
      archNonEmpty: true,
      wgslReadbackOk: true,
      graphicsCorroborated: true,
      browserDeviceEmpty: true,
      browserDescEmpty: true,
    },
    hostSt' = hostSt,
    credSt' = credSt,
    cloudSt' = cloudSt,
    matrixSt' = matrixSt,
  }

  action classifyUncorroboratedNativeHw = {
    val hasGraphicsRecord = false
    val qualified = hasGraphicsRecord
    all {
      nativeSt' = {
        settled: true,
        cls: if (qualified) 1 else 4,
        adapterNonNull: true,
        fallbackFalse: true,
        vendorNonEmpty: true,
        archNonEmpty: true,
        wgslReadbackOk: true,
        graphicsCorroborated: hasGraphicsRecord,
        browserDeviceEmpty: true,
        browserDescEmpty: true,
      },
      hostSt' = hostSt,
      credSt' = credSt,
      cloudSt' = cloudSt,
      matrixSt' = matrixSt,
    }
  }

  action settleSoftwareOnlyHost = all {
    not(hostSt.attemptFinished),
    nativeSt' = nativeSt,
    hostSt' = {
      attemptFinished: true,
      eligibleNativeSession: false,
      hardwareVerdict: 1,
    },
    credSt' = credSt,
    cloudSt' = cloudSt,
    matrixSt' = matrixSt,
  }

  action settleCredentialExit75 = all {
    not(credSt.exit75Settled),
    nativeSt' = nativeSt,
    hostSt' = hostSt,
    credSt' = {
      exit75Settled: true,
      emptyEnvSettled: credSt.emptyEnvSettled,
      faultActive: true,
      rowVerdict: 6,
      rowBlocked: true,
      sessionRequests: 0,
      launcherRetries: 0,
      secretPrompts: 0,
    },
    cloudSt' = cloudSt,
    matrixSt' = matrixSt,
  }

  action settleEmptyCredentialEnv = all {
    not(credSt.emptyEnvSettled),
    nativeSt' = nativeSt,
    hostSt' = hostSt,
    credSt' = {
      exit75Settled: credSt.exit75Settled,
      emptyEnvSettled: true,
      faultActive: true,
      rowVerdict: 6,
      rowBlocked: true,
      sessionRequests: 0,
      launcherRetries: 0,
      secretPrompts: 0,
    },
    cloudSt' = cloudSt,
    matrixSt' = matrixSt,
  }

  action settleCloudForcedWebgl2Row = {
    val reqMode = 1
    val obsRenderer = 3
    all {
      not(cloudSt.rowSettled),
      nativeSt' = nativeSt,
      hostSt' = hostSt,
      credSt' = credSt,
      cloudSt' = {
        rowSettled: true,
        requestedMode: reqMode,
        observedRenderer: obsRenderer,
        settledClass: obsRenderer,
      },
      matrixSt' = matrixSt,
    }
  }

  action completeMatrixWithTimeoutAndPass = all {
    not(matrixSt.complete),
    nativeSt' = nativeSt,
    hostSt' = hostSt,
    credSt' = credSt,
    cloudSt' = cloudSt,
    matrixSt' = {
      plannedRows: matrixSt.plannedRows,
      complete: true,
      settledRows: 2,
      row0Verdict: 1,
      row0SessionStarted: true,
      row0TeardownRecorded: true,
      row1Verdict: 5,
      row1SessionStarted: false,
      row1TeardownRecorded: false,
    },
  }

  action idle = all {
    nativeSt' = nativeSt,
    hostSt' = hostSt,
    credSt' = credSt,
    cloudSt' = cloudSt,
    matrixSt' = matrixSt,
  }

  action step = any {
    classifyCorroboratedNativeHw,
    classifyUncorroboratedNativeHw,
    settleSoftwareOnlyHost,
    settleCredentialExit75,
    settleEmptyCredentialEnv,
    settleCloudForcedWebgl2Row,
    completeMatrixWithTimeoutAndPass,
    idle,
  }

  val inv_hardware_claim_has_observed_facts =
    (nativeSt.settled and nativeSt.cls == 1) implies (
      nativeSt.adapterNonNull and
      nativeSt.fallbackFalse and
      nativeSt.vendorNonEmpty and
      nativeSt.archNonEmpty and
      nativeSt.wgslReadbackOk and
      nativeSt.graphicsCorroborated
    )

  val inv_no_eligible_run_has_inconclusive_verdict =
    (hostSt.attemptFinished and not(hostSt.eligibleNativeSession)) implies (
      hostSt.hardwareVerdict == 6 or hostSt.hardwareVerdict == 7
    )

  val inv_invalid_credentials_block_unstarted_rows =
    credSt.faultActive implies (
      credSt.rowVerdict == 6 and
      credSt.rowBlocked and
      credSt.sessionRequests == 0 and
      credSt.launcherRetries == 0 and
      credSt.secretPrompts == 0
    )

  val inv_cloud_class_matches_observed_renderer =
    cloudSt.rowSettled implies (cloudSt.settledClass == cloudSt.observedRenderer)

  val inv_terminal_matrix_keeps_all_cases =
    matrixSt.complete implies (
      matrixSt.settledRows == matrixSt.plannedRows and
      matrixSt.row0Verdict != 0 and
      matrixSt.row1Verdict != 0 and
      (matrixSt.row0SessionStarted implies matrixSt.row0TeardownRecorded) and
      (matrixSt.row1SessionStarted implies matrixSt.row1TeardownRecorded)
    )

  val inv_all = and {
    inv_hardware_claim_has_observed_facts,
    inv_no_eligible_run_has_inconclusive_verdict,
    inv_invalid_credentials_block_unstarted_rows,
    inv_cloud_class_matches_observed_renderer,
    inv_terminal_matrix_keeps_all_cases,
  }

  val wit_cloud_evidence =
    nativeSt.settled and
    nativeSt.cls == 1 and
    nativeSt.browserDeviceEmpty and
    nativeSt.browserDescEmpty and
    hostSt.attemptFinished and
    not(hostSt.eligibleNativeSession) and
    hostSt.hardwareVerdict == 6 and
    credSt.exit75Settled and
    credSt.emptyEnvSettled and
    cloudSt.rowSettled and
    cloudSt.requestedMode == 1 and
    cloudSt.observedRenderer == 3 and
    cloudSt.settledClass == 3 and
    matrixSt.complete and
    matrixSt.settledRows == 2 and
    matrixSt.row0Verdict == 1 and
    matrixSt.row0TeardownRecorded and
    matrixSt.row1Verdict == 5

  val not_wit_cloud_evidence = not(wit_cloud_evidence)
}
