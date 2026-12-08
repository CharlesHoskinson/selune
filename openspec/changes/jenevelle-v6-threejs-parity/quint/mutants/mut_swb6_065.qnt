// Single-fault mutant for SWB6-065 (Animation mixer transitions)
// Fault: omits the declared-transition graph guard, admitting undeclared crossfades.

module mut_swb6_065 {
  import media_and_assets_core.* from "../media_and_assets"

  var mixer: MixerState

  // FAULT: omits DECLARED_TRANSITIONS.contains((s.activeClip, nextClip)) guard
  pure def mixerRequestCrossfadeUnchecked(s: MixerState, nextClip: int): MixerState =
    recordPose({
      ...s,
      mode: ModeCrossfading,
      targetClip: nextClip,
      fadeAlpha: 250,
      weightFrom: WEIGHT_UNITY - 250,
      weightTo: 250,
      crossfadesStarted: s.crossfadesStarted + 1,
    })

  action init: bool = mixer' = initMixerState

  action tick: bool = all {
    mixer.mode == ModePlaying,
    mixer' = mixerTickLoop(mixer),
  }

  action requestCrossfadeFaulty: bool = {
    nondet nextClip = CLIP_IDS.oneOf()
    all {
      mixer.mode == ModePlaying,
      nextClip != mixer.activeClip,
      mixer' = mixerRequestCrossfadeUnchecked(mixer, nextClip),
    }
  }

  action advanceFade: bool = all {
    mixer.mode == ModeCrossfading,
    mixer' = mixerStepCrossfade(mixer),
  }

  action step: bool = any {
    tick,
    requestCrossfadeFaulty,
    advanceFade,
  }

  val inv_swb6_065: bool = inv_swb6_065_ok(mixer)
}
