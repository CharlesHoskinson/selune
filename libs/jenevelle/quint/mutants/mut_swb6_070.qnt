// Single-fault mutant for SWB6-070 (User activation audio lifecycle and headroom)
// Fault: repeated user-activation replay re-starts already-active voices without
// deduplicating, creating duplicate voice handles on replay gestures.
// Sibling subsystems (mixer, assets) run unaltered to test cross-invariant isolation.

module mut_swb6_070 {
  import media_and_assets_core.* from "../media_and_assets"

  var mixer: MixerState
  var audio: AudioState
  var assets: AssetState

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

  action queueVoice: bool = {
    nondet vid = VOICE_GAINS.keys().oneOf()
    all {
      mixer' = mixer,
      audio' = queueAudioVoice(audio, vid),
      assets' = assets,
    }
  }

  action userActivateFaulty: bool = all {
    mixer' = mixer,
    audio' = activateAudioDuplicateOnReplay(audio),
    assets' = assets,
  }

  action stopVoice: bool = all {
    audio.active.length() > 0,
    mixer' = mixer,
    audio' = stopHeadVoice(audio),
    assets' = assets,
  }

  action stepAudioFaulty: bool = any {
    queueVoice,
    userActivateFaulty,
    stopVoice,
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
    stepMixer,
    stepAudioFaulty,
    stepAssets,
  }

  val inv_swb6_065: bool = inv_swb6_065_ok(mixer)
  val inv_swb6_070: bool = inv_swb6_070_ok(audio)
  val inv_swb6_080: bool = inv_swb6_080_ok(assets)
}
