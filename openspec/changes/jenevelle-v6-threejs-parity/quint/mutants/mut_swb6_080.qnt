// Single-fault mutant for SWB6-080 (Transactional asset loading)
// Fault: omits active-ticket fencing on completion, allowing a late out-of-order
// older ticket to overwrite an already-published newer asset.

module mut_swb6_080 {
  import media_and_assets_core.* from "../media_and_assets"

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

  action init: bool = assets' = initAssetState

  action startNetLoad: bool = {
    nondet aid = ASSET_DIGESTS.keys().oneOf()
    assets' = startNetworkLoad(assets, aid)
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
        assets' = completeNetworkLoadUnfenced(assets, t, expected)
      }
    }
  }

  action step: bool = any {
    startNetLoad,
    completeNetLoadFaulty,
  }

  val inv_swb6_080: bool = inv_swb6_080_ok(assets)
}
