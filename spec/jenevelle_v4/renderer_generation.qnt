// Jenevelle v4 RendererGenerationModel (SWB4-040).
// Covers: hidden GPU resource handle generation admission and whole-envelope
// validation prior to accepting any draw command batch.
// Out of scope: WebGPU/WebGL2 shader pipeline state objects.
module renderer_generation {
  pure val defect = 0

  type HandleGate = {
    activeGen: int,
    live: bool,
    activeHandleCount: int,
    acceptedHandleGen: int,
    acceptedUnvalidated: bool,
    drawsAccepted: int
  }

  var s: HandleGate

  action init = s' = {
    activeGen: 0,
    live: true,
    activeHandleCount: 1,
    acceptedHandleGen: -1,
    acceptedUnvalidated: false,
    drawsAccepted: 0
  }

  action submitCurrentBatch = all {
    s.live,
    s.activeHandleCount > 0,
    s.drawsAccepted < 4,
    s' = s.with("acceptedHandleGen", s.activeGen)
          .with("drawsAccepted", s.drawsAccepted + 1)
  }

  // Envelope failing pre-submission span/alignment validation.
  action submitUnvalidatedBatch = all {
    s.live,
    s.activeHandleCount > 0,
    val envelopeValid = false
    val admit = if (defect == 2) true else envelopeValid
    s' = if (admit) s.with("acceptedUnvalidated", true) else s
  }

  action loseDevice = all {
    s.live,
    s' = s.with("live", false).with("activeHandleCount", 0)
  }

  action recreateDevice = all {
    not(s.live),
    s.activeGen < 3,
    s' = s.with("live", true)
          .with("activeGen", s.activeGen + 1)
          .with("activeHandleCount", 1)
          .with("acceptedHandleGen", -1)
  }

  // Command batch carrying a stale handle from prior generation 0.
  action submitStaleHandleBatch = all {
    s.live,
    s.activeGen > 0,
    val handleGen = 0
    val admit = if (defect == 1) true else (handleGen == s.activeGen)
    s' = if (admit) s.with("acceptedHandleGen", handleGen) else s
  }

  action idle = s' = s

  action step = any {
    submitCurrentBatch,
    submitUnvalidatedBatch,
    loseDevice,
    recreateDevice,
    submitStaleHandleBatch,
    idle
  }

  val inv_handle_generation = (s.acceptedHandleGen == -1) or (s.acceptedHandleGen == s.activeGen)
  val inv_envelope_validated = not(s.acceptedUnvalidated)
  val inv_all = and { inv_handle_generation, inv_envelope_validated }
  val wit_post_recovery_draw = s.live and s.activeGen >= 1 and s.acceptedHandleGen == s.activeGen and s.drawsAccepted >= 1
  val not_wit_post_recovery_draw = not(wit_post_recovery_draw)
}
