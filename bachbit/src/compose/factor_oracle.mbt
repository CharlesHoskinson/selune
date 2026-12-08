///|
/// O(N) IRCAM Factor Oracle & Somax2-style cognitive memory improviser
/// with verified suffix/LRS invariants, beat-phase pruning, sliding TabooMask
/// anti-looping, and harmonic chord-compatibility scoring.

///|
#derive(Debug, Eq)
pub(all) struct OracleSymbol {
  degree_step : Int
  dur_ticks : Int
  beat_phase : Int
  pitch_class : Int
}

///|
#derive(Debug, Eq)
pub(all) struct OracleAudit {
  states : Int
  sfx_bounds_ok : Bool
  lrs_bounds_ok : Bool
  max_lrs : Int
  avg_lrs : Double
}

///|
/// Sliding taboo window (Somax2 TabooMask) preventing repetitive jump loops.
pub struct TabooMask {
  priv window : Int
  priv history : Array[Int]
}

///|
pub fn TabooMask::new(window : Int) -> TabooMask {
  let w = if window < 0 { 0 } else { window }
  { window: w, history: [] }
}

///|
pub fn TabooMask::mark(self : TabooMask, state_idx : Int) -> Unit {
  if self.window == 0 {
    return
  }
  self.history.push(state_idx)
}

///|
pub fn TabooMask::is_taboo(self : TabooMask, state_idx : Int) -> Bool {
  if self.window <= 0 {
    return false
  }
  let n = self.history.length()
  let start = if n > self.window { n - self.window } else { 0 }
  for i = start; i < n; i = i + 1 {
    if self.history[i] == state_idx {
      return true
    }
  }
  false
}

///|
pub struct FactorOracle {
  priv symbols : Array[OracleSymbol?] // index 0 is None (initial state); 1..=N hold seq[i-1]
  priv trn : Array[Array[Int]]
  priv sfx : Array[Int] // sfx[0] = -1; for i >= 1: 0 <= sfx[i] < i
  priv rsfx : Array[Array[Int]]
  priv lrs : Array[Int] // lrs[0] = 0; for i >= 1: 0 <= lrs[i] <= i
}

///|
fn FactorOracle::len_common_suffix(
  self : FactorOracle,
  pi1 : Int,
  pi2 : Int,
) -> Int {
  if pi2 == self.sfx[pi1] {
    self.lrs[pi1]
  } else {
    let mut p = pi2
    while p >= 0 && self.sfx[p] != self.sfx[pi1] {
      p = self.sfx[p]
    }
    if p < 0 {
      0
    } else if self.lrs[pi1] < self.lrs[p] {
      self.lrs[pi1]
    } else {
      self.lrs[p]
    }
  }
}

///|
fn FactorOracle::find_better(
  self : FactorOracle,
  i : Int,
  sym : OracleSymbol,
) -> Int? {
  let base_sfx = self.sfx[i]
  if base_sfx < 0 {
    return None
  }
  let candidates = self.rsfx[base_sfx]
  let mut best : Int? = None
  for j in candidates {
    if j < i && self.lrs[j] == self.lrs[i] {
      let check_idx = j - self.lrs[i]
      if check_idx >= 1 {
        match self.symbols[check_idx] {
          Some(s) =>
            if s == sym {
              match best {
                None => best = Some(j)
                Some(b) => if j < b { best = Some(j) }
              }
            }
          None => ()
        }
      }
    }
  }
  best
}

///|
/// Builds a Factor Oracle in O(N) incremental time from `seq` (Allauzen, Crochemore
/// & Raffinot 1999; Assayag & Dubnov 2004). Verifies `0 <= sfx[i] < i` and
/// `0 <= lrs[i] <= i` for every state `i >= 1`.
pub fn FactorOracle::build(
  seq : Array[OracleSymbol],
) -> FactorOracle raise ComposeError {
  if seq.length() == 0 {
    raise InvalidOracleInput(message="FactorOracle requires a non-empty sequence")
  }
  let n = seq.length()
  let oracle : FactorOracle = {
    symbols: Array(capacity=n + 1),
    trn: Array(capacity=n + 1),
    sfx: Array(capacity=n + 1),
    rsfx: Array(capacity=n + 1),
    lrs: Array(capacity=n + 1),
  }
  // State 0 (start state)
  oracle.symbols.push(None)
  oracle.trn.push([])
  oracle.sfx.push(-1)
  oracle.rsfx.push([])
  oracle.lrs.push(0)
  for idx = 0; idx < n; idx = idx + 1 {
    let sym = seq[idx]
    let i = idx + 1
    oracle.symbols.push(Some(sym))
    oracle.trn.push([])
    oracle.sfx.push(0)
    oracle.rsfx.push([])
    oracle.lrs.push(0)
    // Direct linear transition i-1 -> i
    oracle.trn[i - 1].push(i)
    let mut k = oracle.sfx[i - 1]
    let mut pi1 = i - 1
    let mut matched_state = -1
    while k >= 0 {
      let mut found = -1
      for t in oracle.trn[k] {
        match oracle.symbols[t] {
          Some(s) =>
            if s == sym {
              if found < 0 || t < found {
                found = t
              }
            }
          None => ()
        }
      }
      if found >= 0 {
        matched_state = found
        break
      }
      oracle.trn[k].push(i)
      pi1 = k
      k = oracle.sfx[k]
    }
    if k < 0 || matched_state < 0 {
      oracle.sfx[i] = 0
      oracle.lrs[i] = 0
    } else {
      oracle.sfx[i] = matched_state
      let cs = oracle.len_common_suffix(pi1, matched_state - 1)
      let next_lrs = cs + 1
      oracle.lrs[i] = if next_lrs > i { i } else { next_lrs }
    }
    let look_idx = i - oracle.lrs[i]
    if look_idx >= 1 {
      match oracle.symbols[look_idx] {
        Some(prev_sym) =>
          match oracle.find_better(i, prev_sym) {
            Some(better) =>
              if better < i {
                oracle.sfx[i] = better
                if oracle.lrs[i] + 1 <= i {
                  oracle.lrs[i] = oracle.lrs[i] + 1
                }
              }
            None => ()
          }
        None => ()
      }
    }
    oracle.rsfx[oracle.sfx[i]].push(i)
  }
  oracle
}

///|
pub fn FactorOracle::state_count(self : FactorOracle) -> Int {
  self.symbols.length()
}

///|
pub fn FactorOracle::sfx_at(self : FactorOracle, state : Int) -> Int {
  self.sfx[state]
}

///|
pub fn FactorOracle::lrs_at(self : FactorOracle, state : Int) -> Int {
  self.lrs[state]
}

///|
pub fn FactorOracle::symbol_at(self : FactorOracle, state : Int) -> OracleSymbol? {
  if state < 0 || state >= self.symbols.length() {
    None
  } else {
    self.symbols[state]
  }
}

///|
/// Audits all Factor Oracle structural invariants:
/// `sfx[0] == -1`, `lrs[0] == 0`, and for all `i >= 1`: `0 <= sfx[i] < i` & `0 <= lrs[i] <= i`.
pub fn FactorOracle::audit(self : FactorOracle) -> OracleAudit {
  let n = self.symbols.length()
  let mut sfx_ok = n >= 1 && self.sfx[0] == -1
  let mut lrs_ok = n >= 1 && self.lrs[0] == 0
  let mut max_lrs = 0
  let mut sum_lrs = 0
  for i = 1; i < n; i = i + 1 {
    let s = self.sfx[i]
    let l = self.lrs[i]
    if s < 0 || s >= i {
      sfx_ok = false
    }
    if l < 0 || l > i {
      lrs_ok = false
    }
    if l > max_lrs {
      max_lrs = l
    }
    sum_lrs = sum_lrs + l
  }
  let avg = if n > 1 { sum_lrs.to_double() / (n - 1).to_double() } else { 0.0 }
  {
    states: n,
    sfx_bounds_ok: sfx_ok,
    lrs_bounds_ok: lrs_ok,
    max_lrs,
    avg_lrs: avg,
  }
}

///|
fn append_unique_state(dst : Array[Int], s : Int) -> Unit {
  for existing in dst {
    if existing == s {
      return
    }
  }
  dst.push(s)
}

///|
fn FactorOracle::collect_jump_targets(
  self : FactorOracle,
  cur : Int,
  min_lrs : Int,
) -> Array[Int] {
  let n = self.symbols.length() - 1
  let raw : Array[Int] = []
  // Backward suffix link jump: state `sfx[cur]` shares context with `cur`, so `sfx[cur] + 1` continues smoothly
  let s = self.sfx[cur]
  if s >= 1 {
    if s + 1 <= n && self.lrs[cur] >= min_lrs {
      append_unique_state(raw, s + 1)
    }
    // Sibling reverse-suffix states sharing the same suffix anchor `s`
    for sib in self.rsfx[s] {
      if sib != cur && sib + 1 <= n && self.lrs[sib] >= min_lrs {
        append_unique_state(raw, sib + 1)
      }
    }
  }
  // Direct reverse-suffix links from `cur`
  for r in self.rsfx[cur] {
    if r != cur && r + 1 <= n && self.lrs[r] >= min_lrs {
      append_unique_state(raw, r + 1)
    }
  }
  // Forward oracle transitions out of `cur` (non-linear jumps)
  for fwd in self.trn[cur] {
    if fwd != cur + 1 && fwd >= 1 && fwd <= n && self.lrs[fwd] >= min_lrs {
      append_unique_state(raw, fwd)
    }
  }
  raw
}

///|
/// Runs Factor Oracle / Somax2-style improvisation and returns both the generated
/// symbols and the visited corpus state trace (for loop-stagnation auditing).
pub fn FactorOracle::improvise_with_trace(
  self : FactorOracle,
  len : Int,
  p_cont : Double,
  min_lrs : Int,
  taboo_window : Int,
  chord_pcs_at : (Int) -> Array[Int],
  seed : UInt64,
) -> (Array[OracleSymbol], Array[Int]) raise ComposeError {
  if len < 0 {
    raise InvalidOracleInput(message="improvise length must be non-negative")
  }
  if p_cont.is_nan() || p_cont < 0.0 || p_cont > 1.0 {
    raise InvalidOracleInput(message="p_cont must be in [0.0, 1.0]")
  }
  if min_lrs < 0 || taboo_window < 0 {
    raise InvalidOracleInput(message="min_lrs and taboo_window must be >= 0")
  }
  let n = self.symbols.length() - 1
  if n <= 0 || len == 0 {
    return ([], [])
  }
  // Determine beat period from corpus beat_phase values
  let mut max_phase = 0
  for i = 1; i <= n; i = i + 1 {
    match self.symbols[i] {
      Some(s) => if s.beat_phase > max_phase { max_phase = s.beat_phase }
      None => ()
    }
  }
  let phase_mod = max_phase + 1
  let rng = @time.SplitMix64::new(seed)
  let taboo = TabooMask::new(taboo_window)
  let out_syms : Array[OracleSymbol] = Array(capacity=len)
  let out_trace : Array[Int] = Array(capacity=len)
  let mut cur = 1
  for step = 0; step < len; step = step + 1 {
    let cur_sym = match self.symbols[cur] {
      Some(s) => s
      None =>
        raise InvalidOracleInput(message="internal oracle missing symbol")
    }
    out_syms.push(cur_sym)
    out_trace.push(cur)
    taboo.mark(cur)
    let expected_phase = if phase_mod > 0 {
      (cur_sym.beat_phase + 1) % phase_mod
    } else {
      0
    }
    let chord_pcs = chord_pcs_at(step + 1)
    let want_continue = rng.next_bool(p_cont)
    let mut next_state = -1
    if want_continue && cur + 1 <= n && !taboo.is_taboo(cur + 1) {
      next_state = cur + 1
    } else {
      // Collect suffix/rsfx/trn jump candidates matching beat phase & TabooMask
      let raw = self.collect_jump_targets(cur, min_lrs)
      let filtered : Array[Int] = []
      let weights : Array[Double] = []
      for cand in raw {
        if taboo.is_taboo(cand) {
          continue
        }
        match self.symbols[cand] {
          Some(csym) =>
            if phase_mod <= 1 || csym.beat_phase == expected_phase {
              let harm_w = if chord_pcs.length() == 0 ||
                has_pitch_class(chord_pcs, csym.pitch_class) {
                3.0
              } else {
                1.0
              }
              let lrs_w = (1 + self.lrs[cand]).to_double()
              filtered.push(cand)
              weights.push(harm_w * lrs_w)
            }
          None => ()
        }
      }
      if filtered.length() > 0 {
        let mut wsum = 0.0
        for w in weights {
          wsum = wsum + w
        }
        let draw = rng.next_unit() * wsum
        let mut acc = 0.0
        for idx = 0; idx < filtered.length(); idx = idx + 1 {
          acc = acc + weights[idx]
          if draw <= acc {
            next_state = filtered[idx]
            break
          }
        }
        if next_state < 0 {
          next_state = filtered[filtered.length() - 1]
        }
      }
    }
    // Deterministic fallback: linear advance if in bounds and non-taboo, else scan beat-phase match
    if next_state < 0 {
      if cur + 1 <= n && !taboo.is_taboo(cur + 1) {
        next_state = cur + 1
      } else {
        // Pick a non-taboo state matching expected beat phase (Somax2 fallback)
        let mut best_fb = -1
        let mut best_score = -1.0
        for cand = 1; cand <= n; cand = cand + 1 {
          if cand == cur || taboo.is_taboo(cand) {
            continue
          }
          match self.symbols[cand] {
            Some(csym) => {
              let phase_bonus = if phase_mod <= 1 ||
                csym.beat_phase == expected_phase {
                4.0
              } else {
                0.5
              }
              let harm_bonus = if chord_pcs.length() == 0 ||
                has_pitch_class(chord_pcs, csym.pitch_class) {
                2.0
              } else {
                1.0
              }
              let sc = phase_bonus * harm_bonus + rng.next_unit() * 0.25
              if sc > best_score {
                best_score = sc
                best_fb = cand
              }
            }
            None => ()
          }
        }
        next_state = if best_fb >= 1 {
          best_fb
        } else if cur + 1 <= n {
          cur + 1
        } else {
          1
        }
      }
    }
    cur = next_state
  }
  (out_syms, out_trace)
}

///|
/// Runs Factor Oracle improvisation with continuity, min LRS, beat-phase pruning,
/// Somax2 `TabooMask` anti-looping, and harmonic chord-compatibility scoring.
pub fn FactorOracle::improvise(
  self : FactorOracle,
  len : Int,
  p_cont : Double,
  min_lrs : Int,
  taboo_window : Int,
  chord_pcs_at : (Int) -> Array[Int],
  seed : UInt64,
) -> Array[OracleSymbol] raise ComposeError {
  let (syms, _trace) = self.improvise_with_trace(
    len,
    p_cont,
    min_lrs,
    taboo_window,
    chord_pcs_at,
    seed,
  )
  syms
}

///|
/// Detects short exact repeating state cycles of period `1..=max_cycle_len` repeating
/// at least `min_repeats` consecutive times (negative-control loop stagnation detector).
pub fn detect_loop_stagnation(
  trace : Array[Int],
  max_cycle_len? : Int = 8,
  min_repeats? : Int = 3,
) -> Bool {
  let n = trace.length()
  if n == 0 || min_repeats < 2 {
    return false
  }
  for period = 1; period <= max_cycle_len; period = period + 1 {
    let need = period * min_repeats
    if need > n {
      continue
    }
    for start = 0; start <= n - need; start = start + 1 {
      let mut all_match = true
      for k = period; k < need; k = k + 1 {
        if trace[start + k] != trace[start + (k % period)] {
          all_match = false
          break
        }
      }
      if all_match {
        return true
      }
    }
  }
  false
}
