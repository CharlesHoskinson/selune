// Single-fault mutant for SWB6-080 (Transactional asset loading)
// Fault: omits active-ticket fencing on completion, allowing a late out-of-order
// older ticket to overwrite an already-published newer asset.
// Sibling subsystems (mixer, audio) run unaltered to test cross-invariant isolation.

module mut_swb6_080 {
  import media_and_assets_core.* from "../media_and_assets"

  var mixer: MixerState
  var audio: AudioState
  var assets: AssetState

  // FAULT: omits t != s.activeTicket rejection guard
  pure def completeNetworkLoadUnfenced(s: AssetState, t: int, deliveredDigest: int): AssetState = {
    val req = s.requests.get(t)
    if (req.status == ReqCancelled) {
      s
    } else if (deliveredDigest != req.expectedDigest) {
      {
        ...s,
        requests: s.requests.put(t, { ...req, status: ReqRejected }),
      }
    } else {
      val doneReq = { ...req, progress: 100, status: ReqCompleted }
      val newMax = if (t > s.maxPublishedTicket) t else s.maxPublishedTicket
      {
        ...s,
        requests: s.requests.put(t, doneReq),
        cache: s.cache.put(req.assetId, {
          storedDigest: deliveredDigest,
          actualDigest: deliveredDigest,
        }),
        published: {
          hasAsset: true,
          ticket: t,
          assetId: req.assetId,
          digest: deliveredDigest,
        },
        maxPublishedTicket: newMax,
      }
    }
  }

  action init: bool = all {
    mixer' = initMixerState,
    audio' = initAudioState,
    assets' = initAssetState,
  }

  action mixerTick: bool = all {
    mixer.mode == ModePlaying,
    mixer' = mixerTickLoop(mixer),
    audio' = audio,
    assets' = assets,
  }

  action mixerPauseAction: bool = all {
    mixer.mode == ModePlaying,
    mixer' = mixerPause(mixer),
    audio' = audio,
    assets' = assets,
  }

  action mixerResumeAction: bool = all {
    mixer.mode == ModePaused,
    mixer' = mixerResume(mixer),
    audio' = audio,
    assets' = assets,
  }

  action mixerCrossfadeAction: bool = {
    nondet nextClip = CLIP_IDS.oneOf()
    all {
      mixer.mode == ModePlaying,
      nextClip != mixer.activeClip,
      mixer' = mixerRequestCrossfadeValid(mixer, nextClip),
      audio' = audio,
      assets' = assets,
    }
  }

  action mixerAdvanceFadeAction: bool = all {
    mixer.mode == ModeCrossfading,
    mixer' = mixerStepCrossfade(mixer),
    audio' = audio,
    assets' = assets,
  }

  action mixerSeekBackAction: bool = all {
    mixer.tick > 0,
    mixer.mode != ModePaused,
    {
      nondet t = 0.to(mixer.tick - 1).oneOf()
      all {
        mixer' = mixerSeekBackward(mixer, t),
        audio' = audio,
        assets' = assets,
      }
    }
  }

  action stepMixer: bool = any {
    mixerTick,
    mixerPauseAction,
    mixerResumeAction,
    mixerCrossfadeAction,
    mixerAdvanceFadeAction,
    mixerSeekBackAction,
  }

  action queueVoiceAction: bool = {
    nondet vid = VOICE_GAINS.keys().oneOf()
    all {
      mixer' = mixer,
      audio' = queueAudioVoice(audio, vid),
      assets' = assets,
    }
  }

  action userActivateAction: bool = all {
    mixer' = mixer,
    audio' = activateAudioValid(audio),
    assets' = assets,
  }

  action stopVoiceAction: bool = all {
    audio.active.length() > 0,
    mixer' = mixer,
    audio' = stopHeadVoice(audio),
    assets' = assets,
  }

  action stepAudio: bool = any {
    queueVoiceAction,
    userActivateAction,
    stopVoiceAction,
  }

  action startNetLoad: bool = {
    nondet aid = ASSET_DIGESTS.keys().oneOf()
    all {
      mixer' = mixer,
      audio' = audio,
      assets' = startNetworkLoad(assets, aid),
    }
  }

  action completeNetLoadFaulty: bool = {
    val candidates = assets.requests.keys().filter(t => {
      val r = assets.requests.get(t)
      r.source == SrcNetwork and r.status == ReqInFlight
    })
    all {
      candidates.size() > 0,
      {
        nondet t = candidates.oneOf()
        val expected = assets.requests.get(t).expectedDigest
        all {
          mixer' = mixer,
          audio' = audio,
          assets' = completeNetworkLoadUnfenced(assets, t, expected),
        }
      }
    }
  }

  action stepAssetsFaulty: bool = any {
    startNetLoad,
    completeNetLoadFaulty,
  }

  action step: bool = any {
    stepMixer,
    stepAudio,
    stepAssetsFaulty,
  }

  val inv_swb6_065: bool = inv_swb6_065_ok(mixer)
  val inv_swb6_070: bool = inv_swb6_070_ok(audio)
  val inv_swb6_080: bool = inv_swb6_080_ok(assets)
}
