// Single-fault mutant for SWB6-028 (Atomic FrameEnvelope pre-GPU rejection)
// Fault: streams spans to the GPU one-by-one before validating trailing spans,
// so a corrupted final span still emits GPU calls for valid leading spans.

module mut_swb6_028 {
  import renderer_lifecycle_core.* from "../renderer_lifecycle"

  var envelope: EnvelopeState

  type StreamAcc = { failed: bool, emittedCalls: int }

  // FAULT: emits a GPU call for every leading valid span before encountering an invalid span
  pure def submitEnvelopeStreaming(s: EnvelopeState, env: FrameEnvelope): EnvelopeState =
    if (env.rendererGen != s.rendererGen) {
      { ...s, lastFrameGpuCalls: 0, lastDecision: EnvRejectedGeneration }
    } else if (env.abiDigest != s.activeDigest) {
      { ...s, lastFrameGpuCalls: 0, lastDecision: EnvRejectedDigest }
    } else {
      val initAcc: StreamAcc = { failed: false, emittedCalls: 0 }
      val streamed = env.spans.foldl(initAcc, (acc, sp) =>
        if (acc.failed) acc
        else if (spanInBounds(sp, s.arenaSize)) { failed: false, emittedCalls: acc.emittedCalls + 1 }
        else { failed: true, emittedCalls: acc.emittedCalls }
      )
      if (streamed.failed) {
        {
          ...s,
          totalGpuCalls: s.totalGpuCalls + streamed.emittedCalls,
          lastFrameGpuCalls: streamed.emittedCalls,
          lastDecision: EnvRejectedBounds,
        }
      } else {
        {
          ...s,
          totalGpuCalls: s.totalGpuCalls + streamed.emittedCalls,
          lastFrameGpuCalls: streamed.emittedCalls,
          lastDecision: EnvSubmitted,
          submittedFrames: s.submittedFrames + 1,
        }
      }
    }

  action init: bool = envelope' = initEnvelopeState

  action step: bool = {
    nondet kind = 0.to(4).oneOf()
    envelope' = submitEnvelopeStreaming(envelope, makeEnvelope(kind, envelope.rendererGen))
  }

  val inv_swb6_028: bool = inv_swb6_028_ok(envelope)
}
