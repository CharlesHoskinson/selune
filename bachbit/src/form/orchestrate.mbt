///|
#derive(Debug, Eq)
pub(all) enum BarkBand {
  B0Sub
  B1Bass
  B2LowMid
  B3CoreMid
  B4Presence
  B5Air
}

///|
pub fn bark_band_hz_range(band : BarkBand) -> (Double, Double) {
  match band {
    B0Sub => (20.0, 60.0)
    B1Bass => (60.0, 200.0)
    B2LowMid => (200.0, 500.0)
    B3CoreMid => (500.0, 2000.0)
    B4Presence => (2000.0, 6000.0)
    B5Air => (6000.0, 20000.0)
  }
}

///|
#derive(Debug, Eq)
pub(all) enum TextureState {
  Monophony
  MelodyAccomp
  Antiphony
  Polyphony
  Breakdown
  TuttiClimax
  Morendo
}

///|
#derive(Debug, Eq)
pub(all) enum VoiceRole {
  SubBass
  Bass
  PadSupport
  ForegroundLead
  CounterMelody
  Percussion
  Sparkle
}

///|
#derive(Debug, Eq)
pub(all) struct VoiceAssignment {
  track_id : Int
  voice_name : String
  role : VoiceRole
  band : BarkBand
  plane : @score.DepthPlane
  hpf_hz : Double
  min_midi : Int
  max_midi : Int
  active : Bool
}

///|
#derive(Debug, Eq)
pub(all) struct KlangfarbenHandoff {
  phrase_index : Int
  from_track : Int
  to_track : Int
  handoff_bar : Int
}

///|
#derive(Debug, Eq)
pub(all) struct RegisterWedge {
  start_bar : Int
  end_bar : Int
  bass_start_midi : Int
  bass_end_midi : Int
  soprano_start_midi : Int
  soprano_end_midi : Int
}

///|
#derive(Debug, Eq)
pub(all) struct SectionOrchestration {
  section_name : String
  start_bar : Int
  end_bar : Int
  texture : TextureState
  assignments : Array[VoiceAssignment]
  handoffs : Array[KlangfarbenHandoff]
  wedge : RegisterWedge?
}

///|
#derive(Debug, Eq)
pub(all) suberror OrchestrationError {
  SubBandCollision(count~ : Int)
  SubBandNotMonoDry(track_id~ : Int)
  PadMissingBassClearance(track_id~ : Int, hpf_hz~ : Double)
  CoreMidMasking(active_count~ : Int, max_allowed~ : Int)
  CriticalMidOverload(count_200_2000~ : Int, max_allowed~ : Int)
}

///|
#derive(Debug, Eq)
pub(all) struct Orchestrator {}

///|
pub fn Orchestrator::new() -> Orchestrator {
  Orchestrator::{}
}

///|
/// Enforces BB2-008 Bark-band register partitioning, `B0Sub` mono `SubDry` uniqueness,
/// pad `>= 180 Hz` bass clearance, and `200..2000 Hz` critical-band masking limits.
pub fn Orchestrator::audit_assignments(
  assignments : Array[VoiceAssignment],
) -> Unit raise OrchestrationError {
  let mut sub_count = 0
  let mut core_mid_total = 0
  let mut core_mid_fg = 0
  let mut mid_200_2000 = 0
  for i in 0..<assignments.length() {
    let a = assignments[i]
    if !a.active {
      continue
    }
    if a.role == PadSupport && a.hpf_hz < 180.0 {
      raise PadMissingBassClearance(track_id=a.track_id, hpf_hz=a.hpf_hz)
    }
    match a.band {
      B0Sub => {
        sub_count = sub_count + 1
        if a.plane != @score.SubDry {
          raise SubBandNotMonoDry(track_id=a.track_id)
        }
        let (_, _, send, width) = @score.depth_plane_defaults(a.plane)
        if send != 0.0 || width != 0.0 {
          raise SubBandNotMonoDry(track_id=a.track_id)
        }
      }
      B2LowMid => mid_200_2000 = mid_200_2000 + 1
      B3CoreMid => {
        core_mid_total = core_mid_total + 1
        mid_200_2000 = mid_200_2000 + 1
        if a.plane == @score.Foreground {
          core_mid_fg = core_mid_fg + 1
        }
      }
      _ => ()
    }
  }
  if sub_count > 1 {
    raise SubBandCollision(count=sub_count)
  }
  if core_mid_fg > 1 {
    raise CoreMidMasking(active_count=core_mid_fg, max_allowed=1)
  }
  if core_mid_total > 2 {
    raise CoreMidMasking(active_count=core_mid_total, max_allowed=2)
  }
  if mid_200_2000 > 3 {
    raise CriticalMidOverload(count_200_2000=mid_200_2000, max_allowed=3)
  }
}

///|
fn pick_texture_for_node(
  node : ProlongNode,
  index : Int,
  total : Int,
) -> TextureState {
  if node.is_climax {
    TuttiClimax
  } else if index == total - 1 {
    Morendo
  } else if index == 0 {
    Monophony
  } else if node.pre_arrival_breath_beats >= 0.5 {
    Breakdown
  } else if node.target_tension >= 0.72 {
    Polyphony
  } else if index % 2 == 1 {
    MelodyAccomp
  } else {
    Antiphony
  }
}

///|
fn default_assignment(
  track_id : Int,
  voice_name : String,
  role : VoiceRole,
  texture : TextureState,
  sub_assigned : Bool,
  core_fg_assigned : Bool,
) -> VoiceAssignment {
  match role {
    SubBass =>
      {
        track_id,
        voice_name,
        role,
        band: B0Sub,
        plane: @score.SubDry,
        hpf_hz: 24.0,
        min_midi: 28,
        max_midi: 44,
        active: !sub_assigned &&
        texture != Monophony &&
        texture != Breakdown &&
        texture != Morendo,
      }
    Bass =>
      {
        track_id,
        voice_name,
        role,
        band: B1Bass,
        plane: @score.Foreground,
        hpf_hz: 55.0,
        min_midi: 36,
        max_midi: 55,
        active: texture != Breakdown,
      }
    PadSupport =>
      {
        track_id,
        voice_name,
        role,
        band: B2LowMid,
        plane: @score.Background,
        hpf_hz: 220.0, // strictly >= 180 Hz to clear B1Bass
        min_midi: 52,
        max_midi: 72,
        active: texture != Monophony,
      }
    ForegroundLead =>
      {
        track_id,
        voice_name,
        role,
        band: if core_fg_assigned { B4Presence } else { B3CoreMid },
        plane: if core_fg_assigned {
          @score.Midground
        } else {
          @score.Foreground
        },
        hpf_hz: 240.0,
        min_midi: 60,
        max_midi: 84,
        active: true,
      }
    CounterMelody =>
      {
        track_id,
        voice_name,
        role,
        band: B4Presence,
        plane: @score.Midground,
        hpf_hz: 320.0,
        min_midi: 64,
        max_midi: 88,
        active: texture == Antiphony ||
        texture == Polyphony ||
        texture == TuttiClimax,
      }
    Percussion =>
      {
        track_id,
        voice_name,
        role,
        band: B1Bass,
        plane: @score.Midground,
        hpf_hz: 45.0,
        min_midi: 36,
        max_midi: 60,
        active: texture == MelodyAccomp ||
        texture == Polyphony ||
        texture == TuttiClimax,
      }
    Sparkle =>
      {
        track_id,
        voice_name,
        role,
        band: B5Air,
        plane: @score.Background,
        hpf_hz: 2400.0,
        min_midi: 76,
        max_midi: 100,
        active: texture == TuttiClimax ||
        texture == Breakdown ||
        texture == Morendo,
      }
  }
}

///|
/// Orchestrates an entire `NarrativePlan` across Bark bands `B0..B5`, depth planes,
/// `Klangfarbenmelodie` phrase handoffs, and diverging register wedges during crescendos.
pub fn Orchestrator::orchestrate_plan(
  plan : NarrativePlan,
  tracks : Array[(Int, String, VoiceRole)],
) -> Array[SectionOrchestration] raise OrchestrationError {
  let out : Array[SectionOrchestration] = []
  let total = plan.nodes.length()
  // Locate lead & counter-melody tracks for Klangfarbenmelodie phrase handoffs
  let lead_ids : Array[Int] = []
  for t in 0..<tracks.length() {
    let (tid, _, role) = tracks[t]
    if role == ForegroundLead || role == CounterMelody {
      lead_ids.push(tid)
    }
  }
  for i in 0..<total {
    let nd = plan.nodes[i]
    let texture = pick_texture_for_node(nd, i, total)
    let assigns : Array[VoiceAssignment] = []
    let mut sub_taken = false
    let mut core_fg_taken = false
    let mut mid_count = 0
    for t in 0..<tracks.length() {
      let (tid, name, role) = tracks[t]
      let mut a = default_assignment(
        tid,
        name,
        role,
        texture,
        sub_taken,
        core_fg_taken,
      )
      if a.active && (a.band == B2LowMid || a.band == B3CoreMid) {
        if mid_count >= 3 {
          a = { ..a, band: B4Presence, plane: @score.Midground }
        } else {
          mid_count = mid_count + 1
        }
      }
      if a.active && a.band == B0Sub {
        sub_taken = true
      }
      if a.active && a.band == B3CoreMid && a.plane == @score.Foreground {
        core_fg_taken = true
      }
      assigns.push(a)
    }
    Orchestrator::audit_assignments(assigns)

    // Klangfarbenmelodie handoffs every 4 bars within multi-phrase sections
    let handoffs : Array[KlangfarbenHandoff] = []
    if lead_ids.length() >= 2 && nd.bars >= 8 {
      let phrases = nd.bars / 4
      for p in 1..<phrases {
        let from_t = lead_ids[(p - 1) % lead_ids.length()]
        let to_t = lead_ids[p % lead_ids.length()]
        handoffs.push({
          phrase_index: p,
          from_track: from_t,
          to_track: to_t,
          handoff_bar: nd.start_bar + p * 4,
        })
      }
    }

    // Diverging register wedges during rising tension / climax sections
    let wedge : RegisterWedge? = if nd.is_climax || nd.target_tension >= 0.70 {
      Some({
        start_bar: nd.start_bar,
        end_bar: nd.start_bar + nd.bars,
        bass_start_midi: 45,
        bass_end_midi: 36,
        soprano_start_midi: 72,
        soprano_end_midi: 86,
      })
    } else {
      None
    }

    out.push({
      section_name: nd.section_id,
      start_bar: nd.start_bar,
      end_bar: nd.start_bar + nd.bars,
      texture,
      assignments: assigns,
      handoffs,
      wedge,
    })
  }
  out
}

///|
/// Builds `@score.ExpressiveMeta` binding `TempoMap`, `SectionArc`s, `DepthPlane`s, and macro `AutoCurve`s.
pub fn Orchestrator::build_expressive_meta(
  plan : NarrativePlan,
  sections : Array[SectionOrchestration],
) -> @score.ExpressiveMeta {
  let track_planes : Array[(Int, @score.DepthPlane)] = []
  let seen : Array[Int] = []
  // Prefer climax section planes (all main roles active), falling back to first section
  let mut ref_idx = 0
  for i in 0..<sections.length() {
    if sections[i].texture == TuttiClimax {
      ref_idx = i
      break
    }
  }
  if sections.length() > 0 {
    let assigns = sections[ref_idx].assignments
    for j in 0..<assigns.length() {
      let a = assigns[j]
      if !seen.contains(a.track_id) {
        seen.push(a.track_id)
        track_planes.push((a.track_id, a.plane))
      }
    }
  }
  let track_macros : Array[(Int, Array[@score.AutoCurve])] = []
  for i in 0..<seen.length() {
    track_macros.push((seen[i], plan.macro_curves))
  }
  {
    tempo_map: Some(plan.tempo_map),
    section_arcs: plan.section_arcs,
    track_planes,
    track_macros,
  }
}
