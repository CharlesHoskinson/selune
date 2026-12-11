// Single-fault mutant for SWB6-065 (Animation mixer transitions)
// Fault: omits the declared-transition graph guard, admitting undeclared crossfades.
// Sibling subsystems (audio, assets) run unaltered to test cross-invariant isolation.

module mut_swb6_065 {
  import media_and_assets_core.* from "../media_and_assets"

  var mixer: MixerState
  var audio: AudioState
  var assets: AssetState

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

  action init: bool = all {
    mixer' = initMixerState,
    audio' = initAudioState,
    assets' = initAssetState,
  }

  action tick: bool = all {
    mixer.mode == ModePlaying,
    mixer' = mixerTickLoop(mixer),
    audio' = audio,
    assets' = assets,
  }

  action requestCrossfadeFaulty: bool = {
    nondet nextClip = CLIP_IDS.oneOf()
    all {
      mixer.mode == ModePlaying,
      nextClip != mixer.activeClip,
      mixer' = mixerRequestCrossfadeUnchecked(mixer, nextClip),
      audio' = audio,
      assets' = assets,
    }
  }

  action advanceFade: bool = all {
    mixer.mode == ModeCrossfading,
    mixer' = mixerStepCrossfade(mixer),
    audio' = audio,
    assets' = assets,
  }

  action stepMixerFaulty: bool = any {
    tick,
    requestCrossfadeFaulty,
    advanceFade,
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

  action startNetLoadAction: bool = {
    nondet aid = ASSET_DIGESTS.keys().oneOf()
    all {
      mixer' = mixer,
      audio' = audio,
      assets' = startNetworkLoad(assets, aid),
    }
  }

  action startCacheLoadAction: bool = all {
    assets.cache.keys().size() > 0,
    {
      nondet aid = assets.cache.keys().oneOf()
      all {
        mixer' = mixer,
        audio' = audio,
        assets' = startCacheLoad(assets, aid),
      }
    }
  }

  action progressLoadAction: bool = {
    val inFlight = assets.requests.keys().filter(t => assets.requests.get(t).status == ReqInFlight)
    all {
      inFlight.size() > 0,
      {
        nondet t = inFlight.oneOf()
        nondet delta = Set(25, 50).oneOf()
        all {
          mixer' = mixer,
          audio' = audio,
          assets' = advanceLoadProgress(assets, t, delta),
        }
      }
    }
  }

  action cancelLoadAction: bool = {
    val inFlight = assets.requests.keys().filter(t => assets.requests.get(t).status == ReqInFlight)
    all {
      inFlight.size() > 0,
      {
        nondet t = inFlight.oneOf()
        all {
          mixer' = mixer,
          audio' = audio,
          assets' = cancelAssetLoad(assets, t),
        }
      }
    }
  }

  action tamperCacheAction: bool = all {
    assets.cache.keys().size() > 0,
    {
      nondet aid = assets.cache.keys().oneOf()
      all {
        mixer' = mixer,
        audio' = audio,
        assets' = tamperCacheEntry(assets, aid),
      }
    }
  }

  action completeNetLoadAction: bool = {
    val candidates = assets.requests.keys().filter(t => {
      val r = assets.requests.get(t)
      r.source == SrcNetwork and (r.status == ReqInFlight or r.status == ReqCancelled)
    })
    all {
      candidates.size() > 0,
      {
        nondet t = candidates.oneOf()
        val expected = assets.requests.get(t).expectedDigest
        nondet delivered = Set(expected, 999).oneOf()
        all {
          mixer' = mixer,
          audio' = audio,
          assets' = completeNetworkLoadValid(assets, t, delivered),
        }
      }
    }
  }

  action stepAssets: bool = any {
    startNetLoadAction,
    startCacheLoadAction,
    progressLoadAction,
    cancelLoadAction,
    tamperCacheAction,
    completeNetLoadAction,
  }

  action step: bool = any {
    stepMixerFaulty,
    stepAudio,
    stepAssets,
  }

  val inv_swb6_065: bool = inv_swb6_065_ok(mixer)
  val inv_swb6_070: bool = inv_swb6_070_ok(audio)
  val inv_swb6_080: bool = inv_swb6_080_ok(assets)
}
