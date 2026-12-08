// Single-fault mutant for SWB6-070 (User activation audio lifecycle and headroom)
// Fault: repeated user-activation replay re-starts already-active voices without
// deduplicating, creating duplicate voice handles on replay gestures.

module mut_swb6_070 {
  import media_and_assets_core.* from "../media_and_assets"

  var audio: AudioState

  // FAULT: on replay when already AudioRunning, duplicates the first active voice handle
  pure def activateAudioDuplicateOnReplay(s: AudioState): AudioState =
    if (s.phase == AudioRunning and s.active.length() > 0) {
      val first = s.active.head()
      {
        ...s,
        active: s.active.append({
          handleId: s.nextHandleId,
          voiceId: first.voiceId,
          gain: first.gain,
        }),
        nextHandleId: s.nextHandleId + 1,
        activationReplays: s.activationReplays + 1,
      }
    } else {
      activateAudioValid(s)
    }

  action init: bool = audio' = initAudioState

  action queueVoice: bool = {
    nondet vid = VOICE_GAINS.keys().oneOf()
    audio' = queueAudioVoice(audio, vid)
  }

  action userActivateFaulty: bool =
    audio' = activateAudioDuplicateOnReplay(audio)

  action stopVoice: bool = all {
    audio.active.length() > 0,
    audio' = stopHeadVoice(audio),
  }

  action step: bool = any {
    queueVoice,
    userActivateFaulty,
    stopVoice,
  }

  val inv_swb6_070: bool = inv_swb6_070_ok(audio)
}
