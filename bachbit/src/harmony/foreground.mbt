///|
#derive(Debug, Eq)
pub(all) enum VoiceRole {
  Bass
  InnerHarmony
  Arpeggio
  LeadMelody
}

///|
#derive(Debug, Eq)
pub(all) enum OrnamentKind {
  ChordTone
  PassingTone
  NeighborTone
  Suspension
  Anticipation
  Appoggiatura
}

///|
#derive(Debug, Eq)
pub(all) enum ForegroundStyle {
  BaroqueChorale
  JazzBossaCombo
  CinematicPad
  ArpMotoPerpetuo
}

///|
#derive(Debug, Eq)
pub(all) struct ForegroundEvent {
  onset : @time.Rat
  dur : @time.Rat
  midi : Int32
  role : VoiceRole
  ornament : OrnamentKind
  velocity : Double
  span_index : Int32
}

///|
fn clamp_vel(v : Double) -> Double {
  if v < 0.18 {
    0.18
  } else if v > 1.0 {
    1.0
  } else {
    v
  }
}

///|
fn scale_pcs_for_span(sp : HarmonicSpan) -> FixedArray[Bool] {
  let allowed = FixedArray::make(12, false)
  let offs = mode_scale_offsets(sp.mode)
  for o in offs {
    allowed[mod_pos(sp.key_pc + o, 12)] = true
  }
  for pc in sp.pitch_classes {
    allowed[mod_pos(pc, 12)] = true
  }
  allowed
}

///|
/// Finds a scale-shared passing tone strictly between p1 and p2 (Kulitta ClassicalFG pickPT).
fn find_passing_tone(
  p1 : Int32,
  p2 : Int32,
  s1 : HarmonicSpan,
  s2 : HarmonicSpan,
) -> Int32? {
  let dist = i32_abs(p2 - p1)
  if dist < 2 || dist > 5 {
    return None
  }
  let sc1 = scale_pcs_for_span(s1)
  let sc2 = scale_pcs_for_span(s2)
  let step_dir = if p2 > p1 { 1 } else { -1 }
  let mut cur = p1 + step_dir
  while cur != p2 {
    let pc = mod_pos(cur, 12)
    if sc1[pc] && sc2[pc] {
      return Some(cur)
    }
    cur = cur + step_dir
  }
  // Fallback: midpoint diatonic note in current span scale
  let mid = (p1 + p2) / 2
  if mid != p1 && mid != p2 {
    Some(mid)
  } else {
    None
  }
}

///|
/// Finds an upper or lower scale neighbor tone (1 or 2 semitones away, Kulitta ClassicalFG pickNT).
fn find_neighbor_tone(p : Int32, sp : HarmonicSpan, go_up : Bool) -> Int32 {
  let sc = scale_pcs_for_span(sp)
  let dir = if go_up { 1 } else { -1 }
  if sc[mod_pos(p + dir, 12)] {
    p + dir
  } else if sc[mod_pos(p + 2 * dir, 12)] {
    p + 2 * dir
  } else {
    p + dir
  }
}

///|
/// Detects whether a voice in voicing[t-1] can suspend across the barline into voicing[t]
/// (classic 4-3, 7-6, or 9-8 suspension: held note is 1 or 2 semitones above target note!).
fn can_suspend_down(prev_midi : Int32, cur_midi : Int32) -> Bool {
  let gap = prev_midi - cur_midi
  gap == 1 || gap == 2
}

///|
/// Realizes ONE shared HarmonicSpan + Voicing spine into coordinated multi-role ForegroundEvents
/// (Bass, InnerHarmony, Arpeggio, LeadMelody) with voice-stratified passing/neighbor tones,
/// cross-bar 4-3/7-6/9-8 suspensions, and dissonance micro-dynamics (1.12x lean -> 0.88x release).
pub fn realize_foreground(
  spans : Array[HarmonicSpan],
  voicings : Array[Array[Int32]],
  style : ForegroundStyle,
  seed : UInt64,
) -> Array[ForegroundEvent] {
  let n = if spans.length() < voicings.length() {
    spans.length()
  } else {
    voicings.length()
  }
  let events : Array[ForegroundEvent] = []
  if n == 0 {
    return events
  }
  for t = 0; t < n; t = t + 1 {
    let sp = spans[t]
    let v = voicings[t]
    if v.length() == 0 {
      continue
    }
    let has_next = t + 1 < n && voicings[t + 1].length() == v.length()
    let has_prev = t > 0 && voicings[t - 1].length() == v.length()
    let base_vel = clamp_vel(0.58 + 0.24 * sp.tension)
    let half_d = rat_half(sp.dur)
    let q_d = rat_quarter(sp.dur)
    // =========================================================================
    // 1. BASS ROLE (grounded root/fifth/walking approach synchronized to span)
    // =========================================================================
    let bass_midi = if v[0] > 48 { v[0] - 12 } else { v[0] }
    match style {
      JazzBossaCombo => {
        // Walking / bossa two-feel bass with chromatic/diatonic approach into next span
        let b1_dur = sp.dur - q_d
        events.push({
          onset: sp.onset,
          dur: b1_dur,
          midi: bass_midi,
          role: Bass,
          ornament: ChordTone,
          velocity: clamp_vel(base_vel * 0.96),
          span_index: t,
        })
        let approach = if has_next {
          let nxt_b = if voicings[t + 1][0] > 48 {
            voicings[t + 1][0] - 12
          } else {
            voicings[t + 1][0]
          }
          if nxt_b > bass_midi {
            nxt_b - 1
          } else {
            nxt_b + 1
          }
        } else {
          bass_midi + 7
        }
        events.push({
          onset: sp.onset + b1_dur,
          dur: q_d,
          midi: approach,
          role: Bass,
          ornament: PassingTone,
          velocity: clamp_vel(base_vel * 0.84),
          span_index: t,
        })
      }
      BaroqueChorale => {
        // Solid baroque bass line; split into 2 halves with passing bridge on leap >= 3
        let nxt_b = if has_next {
          if voicings[t + 1][0] > 48 {
            voicings[t + 1][0] - 12
          } else {
            voicings[t + 1][0]
          }
        } else {
          bass_midi
        }
        match
          (if has_next && sp.dur >= @time.Rat::one() {
            find_passing_tone(bass_midi, nxt_b, sp, spans[t + 1])
          } else {
            None
          }) {
          Some(pt) => {
            events.push({
              onset: sp.onset,
              dur: half_d,
              midi: bass_midi,
              role: Bass,
              ornament: ChordTone,
              velocity: clamp_vel(base_vel * 0.95),
              span_index: t,
            })
            events.push({
              onset: sp.onset + half_d,
              dur: half_d,
              midi: pt,
              role: Bass,
              ornament: PassingTone,
              velocity: clamp_vel(base_vel * 0.85),
              span_index: t,
            })
          }
          None =>
            events.push({
              onset: sp.onset,
              dur: sp.dur,
              midi: bass_midi,
              role: Bass,
              ornament: ChordTone,
              velocity: clamp_vel(base_vel * 0.95),
              span_index: t,
            })
        }
      }
      CinematicPad | ArpMotoPerpetuo =>
        events.push({
          onset: sp.onset,
          dur: sp.dur,
          midi: bass_midi,
          role: Bass,
          ornament: ChordTone,
          velocity: clamp_vel(base_vel * 0.94),
          span_index: t,
        })
    }
    // =========================================================================
    // 2. INNER HARMONY ROLE (middle voices: cross-bar suspensions, comping, swells)
    // =========================================================================
    let top_idx = v.length() - 1
    for vi = 1; vi < top_idx; vi = vi + 1 {
      let cur_p = v[vi]
      let r_inner = hash_rational(
        seed ^ 0x13579bdfUL,
        t.to_int64() * 7L + vi.to_int64(),
        23L,
      )
      // Cross-bar suspension (4-3 / 7-6 / 9-8) when previous voice steps down by 1-2 semitones!
      if has_prev &&
        can_suspend_down(voicings[t - 1][vi], cur_p) &&
        (style == BaroqueChorale || style == CinematicPad || r_inner < 0.65) {
        let susp_p = voicings[t - 1][vi]
        // Suspension dissonance leans in (1.12x) and releases softer (0.88x) onto resolution
        events.push({
          onset: sp.onset,
          dur: half_d,
          midi: susp_p,
          role: InnerHarmony,
          ornament: Suspension,
          velocity: clamp_vel(base_vel * 1.12),
          span_index: t,
        })
        events.push({
          onset: sp.onset + half_d,
          dur: sp.dur - half_d,
          midi: cur_p,
          role: InnerHarmony,
          ornament: ChordTone,
          velocity: clamp_vel(base_vel * 0.88),
          span_index: t,
        })
      } else {
        match style {
          JazzBossaCombo => {
            // Syncopated bossa/jazz comping hits (beat 1 + upbeat of 2)
            events.push({
              onset: sp.onset,
              dur: q_d,
              midi: cur_p,
              role: InnerHarmony,
              ornament: ChordTone,
              velocity: clamp_vel(base_vel * 0.82),
              span_index: t,
            })
            events.push({
              onset: sp.onset + half_d,
              dur: q_d,
              midi: cur_p,
              role: InnerHarmony,
              ornament: ChordTone,
              velocity: clamp_vel(base_vel * 0.76),
              span_index: t,
            })
          }
          CinematicPad => {
            // Staggered voice entry for lush breathing pad texture
            let offset = if vi == 1 {
              @time.Rat::zero()
            } else {
              rat_quarter(q_d)
            }
            events.push({
              onset: sp.onset + offset,
              dur: sp.dur - offset,
              midi: cur_p,
              role: InnerHarmony,
              ornament: ChordTone,
              velocity: clamp_vel(base_vel * 0.80),
              span_index: t,
            })
          }
          BaroqueChorale | ArpMotoPerpetuo => {
            // Alto (vi == top_idx - 1) gets occasional passing tone (Kulitta voice stratification)
            let pt_opt = if has_next && vi == top_idx - 1 && r_inner < 0.35 {
              find_passing_tone(cur_p, voicings[t + 1][vi], sp, spans[t + 1])
            } else {
              None
            }
            match pt_opt {
              Some(pt) => {
                events.push({
                  onset: sp.onset,
                  dur: half_d,
                  midi: cur_p,
                  role: InnerHarmony,
                  ornament: ChordTone,
                  velocity: clamp_vel(base_vel * 0.84),
                  span_index: t,
                })
                events.push({
                  onset: sp.onset + half_d,
                  dur: sp.dur - half_d,
                  midi: pt,
                  role: InnerHarmony,
                  ornament: PassingTone,
                  velocity: clamp_vel(base_vel * 0.76),
                  span_index: t,
                })
              }
              None =>
                events.push({
                  onset: sp.onset,
                  dur: sp.dur,
                  midi: cur_p,
                  role: InnerHarmony,
                  ornament: ChordTone,
                  velocity: clamp_vel(base_vel * 0.82),
                  span_index: t,
                })
            }
          }
        }
      }
    }
    // =========================================================================
    // 3. ARPEGGIO ROLE (broken chord + passing bridge synchronized to span)
    // =========================================================================
    let arp_steps = 4
    let step_d = rat_quarter(sp.dur)
    for k = 0; k < arp_steps; k = k + 1 {
      let step_onset = sp.onset + step_d * @time.Rat::from_int(k)
      let is_bridge_step = k == arp_steps - 1 && has_next
      let (arp_midi, arp_orn) = if is_bridge_step {
        match
          find_passing_tone(
            v[v.length() - 1],
            voicings[t + 1][0] + 12,
            sp,
            spans[t + 1],
          ) {
          Some(pt) => (pt, PassingTone)
          None => (v[k % v.length()], ChordTone)
        }
      } else {
        (v[k % v.length()], ChordTone)
      }
      events.push({
        onset: step_onset,
        dur: step_d,
        midi: arp_midi,
        role: Arpeggio,
        ornament: arp_orn,
        velocity: clamp_vel(base_vel * (if k == 0 { 0.86 } else { 0.74 })),
        span_index: t,
      })
    }
    // =========================================================================
    // 4. LEAD MELODY ROLE (soprano voice: highest Kulitta ornamentation activity)
    // =========================================================================
    let sop_p = v[top_idx]
    let r_lead = hash_rational(seed ^ 0x2468ace0UL, t.to_int64() + 3L, 29L)
    if has_prev && can_suspend_down(voicings[t - 1][top_idx], sop_p) {
      // Expressive soprano suspension (1.12x lean -> 0.88x release)
      let susp_p = voicings[t - 1][top_idx]
      events.push({
        onset: sp.onset,
        dur: half_d,
        midi: susp_p,
        role: LeadMelody,
        ornament: Suspension,
        velocity: clamp_vel(base_vel * 1.12),
        span_index: t,
      })
      events.push({
        onset: sp.onset + half_d,
        dur: sp.dur - half_d,
        midi: sop_p,
        role: LeadMelody,
        ornament: ChordTone,
        velocity: clamp_vel(base_vel * 0.88),
        span_index: t,
      })
    } else if has_next {
      let nxt_sop = voicings[t + 1][top_idx]
      match find_passing_tone(sop_p, nxt_sop, sp, spans[t + 1]) {
        Some(pt) => {
          events.push({
            onset: sp.onset,
            dur: sp.dur - q_d,
            midi: sop_p,
            role: LeadMelody,
            ornament: ChordTone,
            velocity: clamp_vel(base_vel * 1.02),
            span_index: t,
          })
          events.push({
            onset: sp.onset + (sp.dur - q_d),
            dur: q_d,
            midi: pt,
            role: LeadMelody,
            ornament: PassingTone,
            velocity: clamp_vel(base_vel * 0.86),
            span_index: t,
          })
        }
        None =>
          if sop_p == nxt_sop && r_lead < 0.70 {
            // Break static repeated soprano tone with scale neighbor ornament
            let nt = find_neighbor_tone(sop_p, sp, r_lead < 0.40)
            events.push({
              onset: sp.onset,
              dur: half_d,
              midi: sop_p,
              role: LeadMelody,
              ornament: ChordTone,
              velocity: clamp_vel(base_vel * 1.0),
              span_index: t,
            })
            events.push({
              onset: sp.onset + half_d,
              dur: q_d,
              midi: nt,
              role: LeadMelody,
              ornament: NeighborTone,
              velocity: clamp_vel(base_vel * 0.88),
              span_index: t,
            })
            events.push({
              onset: sp.onset + half_d + q_d,
              dur: sp.dur - half_d - q_d,
              midi: sop_p,
              role: LeadMelody,
              ornament: ChordTone,
              velocity: clamp_vel(base_vel * 0.92),
              span_index: t,
            })
          } else if r_lead < 0.45 && sp.tension >= 0.60 {
            // Appoggiatura lean (1.12x) -> resolution (0.88x) on expressive climax
            let app_p = find_neighbor_tone(sop_p, sp, true)
            events.push({
              onset: sp.onset,
              dur: q_d,
              midi: app_p,
              role: LeadMelody,
              ornament: Appoggiatura,
              velocity: clamp_vel(base_vel * 1.12),
              span_index: t,
            })
            events.push({
              onset: sp.onset + q_d,
              dur: sp.dur - q_d,
              midi: sop_p,
              role: LeadMelody,
              ornament: ChordTone,
              velocity: clamp_vel(base_vel * 0.88),
              span_index: t,
            })
          } else if r_lead >= 0.78 {
            // Anticipation of next soprano chord tone
            events.push({
              onset: sp.onset,
              dur: sp.dur - q_d,
              midi: sop_p,
              role: LeadMelody,
              ornament: ChordTone,
              velocity: clamp_vel(base_vel * 1.0),
              span_index: t,
            })
            events.push({
              onset: sp.onset + (sp.dur - q_d),
              dur: q_d,
              midi: nxt_sop,
              role: LeadMelody,
              ornament: Anticipation,
              velocity: clamp_vel(base_vel * 0.90),
              span_index: t,
            })
          } else {
            events.push({
              onset: sp.onset,
              dur: sp.dur,
              midi: sop_p,
              role: LeadMelody,
              ornament: ChordTone,
              velocity: clamp_vel(base_vel * 1.0),
              span_index: t,
            })
          }
      }
    } else {
      events.push({
        onset: sp.onset,
        dur: sp.dur,
        midi: sop_p,
        role: LeadMelody,
        ornament: ChordTone,
        velocity: clamp_vel(base_vel * 1.0),
        span_index: t,
      })
    }
  }
  events
}
