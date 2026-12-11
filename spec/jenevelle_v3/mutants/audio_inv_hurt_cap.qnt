module audio_inv_hurt_cap {
  // Each voice belongs to one active class. Retiring tails own separate slots.
  // The clock and AudioNode graph are outside this admission model.
  pure val defect = 2
  type Mix = { ordinary: int, reserved: int, hurt: int, retiring: int, fadeMs: int }
  var s: Mix
  action init = s' = { ordinary: 0, reserved: 0, hurt: 0, retiring: 0, fadeMs: 0 }

  pure def active(mix: Mix): int = mix.ordinary + mix.reserved + mix.hurt

  action ordinary = all {
    active(s) < 4,
    s' = s.with("ordinary", s.ordinary + 1)
  }
  action telegraph = {
    val limit = if (defect == 1) 5 else 4
    val replacing = active(s) == limit
    all {
      active(s) < limit or (replacing and s.ordinary > 0 and s.retiring < 4),
      s' = if (replacing)
        s.with("ordinary", s.ordinary - 1).with("reserved", s.reserved + 1)
          .with("retiring", s.retiring + 1).with("fadeMs", if (defect == 3) 0 else 30)
      else s.with("reserved", s.reserved + 1)
    }
  }
  action playerHurt = all {
    active(s) < 4,
    s.hurt < (if (defect == 2) 2 else 1),
    s' = s.with("hurt", s.hurt + 1)
  }

  action finishOrdinary = all {
    s.ordinary > 0,
    s' = s.with("ordinary", s.ordinary - 1)
  }
  action finishTelegraph = all {
    s.reserved > 0,
    s' = s.with("reserved", s.reserved - 1)
  }
  action finishHurt = all {
    s.hurt > 0,
    s' = s.with("hurt", s.hurt - 1)
  }
  action finishFade = all {
    s.retiring > 0,
    s' = s.with("retiring", s.retiring - 1)
  }

  action step = any {
    ordinary, telegraph, playerHurt, finishOrdinary, finishTelegraph, finishHurt, finishFade
  }
  val inv_reserve = active(s) >= 0 and active(s) <= 4
  val inv_hurt_cap = s.hurt >= 0 and s.hurt <= 1
  val inv_choke = s.retiring >= 0 and s.retiring <= 4 and (s.retiring == 0 or s.fadeMs == 30)
  val inv_all = and { inv_reserve, inv_hurt_cap, inv_choke }
  val wit_three = s.reserved == 3 and s.retiring > 0
}
