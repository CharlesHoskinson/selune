///|
/// Pure MoonBit 1.0 RC1 OST Album Catalog & Music Player Controller for the
/// SelûneCraft v2 Launcher (`The Silk of Seven Stars` — 10 chapters).
/// Zero DOM dependencies; compiles to JS ESM (`launcher_mbt.mjs`).

///|
pub struct OstTrackInfo {
  number : Int
  id : String
  title : String
  key_mode : String
  bpm : Int
  duration_hint : String
  context : String
  chapter : String
  filename : String
  art_filename : String
}

///|
pub struct OstPlayerState {
  mut current_index : Int
  mut playing : Bool
  mut repeat_one : Bool
  mut volume : Double
  mut muted : Bool
}

///|
pub fn ost_tracks() -> Array[OstTrackInfo] {
  [
    {
      number: 1,
      id: "ost_01_awakening_in_the_dream",
      title: "Awakening in the Dream (A Fold in the Silver Mist)",
      key_mode: "D Lydian",
      bpm: 90,
      duration_hint: "3:30",
      context: "Title & Moonstone Shrine Awakening",
      chapter: "Silver mist folds into alabaster silk as seven points of starlight appear through the skylight and Selûne's first waking thought notices you.",
      filename: "ost_01_awakening_in_the_dream.mp3",
      art_filename: "art/01.jpg",
    },
    {
      number: 2,
      id: "ost_02_sunlit_moonmeadow",
      title: "Sunlit Moonmeadow",
      key_mode: "G Major / E Dorian",
      bpm: 102,
      duration_hint: "3:30",
      context: "Moonmeadow Daytime Exploration",
      chapter: "Outside the shrine, daylight settles warmly across emerald terraces and pale birch trees as seven curious wisps drift among opening moonflowers.",
      filename: "ost_02_sunlit_moonmeadow.mp3",
      art_filename: "art/02.jpg",
    },
    {
      number: 3,
      id: "ost_03_silverpine_highlands",
      title: "Silverpine Highlands",
      key_mode: "E Dorian",
      bpm: 88,
      duration_hint: "3:30",
      context: "Alpine Ridges & Snow-Lit Overlooks",
      chapter: "Cool ridges stretch apart until white clouds drift comfortably between tall silver-needled pines and high wind finishes a phrase across the next crest.",
      filename: "ost_03_silverpine_highlands.mp3",
      art_filename: "art/03.jpg",
    },
    {
      number: 4,
      id: "ost_04_starlight_canyon",
      title: "Starlight Canyon",
      key_mode: "A Mixolydian",
      bpm: 98,
      duration_hint: "3:30",
      context: "Rose-Gold Mesas & Crystal Gardens",
      chapter: "Banded cliffs of rose-gold sandstone rise above violet starlight sand where cyan crystal flowers open to bright noon.",
      filename: "ost_04_starlight_canyon.mp3",
      art_filename: "art/04.jpg",
    },
    {
      number: 5,
      id: "ost_05_caverns_of_liquid_starlight",
      title: "Caverns of Liquid Starlight",
      key_mode: "B Aeolian / D Major",
      bpm: 78,
      duration_hint: "3:30",
      context: "Crystal Grottos & Underground Pools",
      chapter: "Far beneath the sleeping hills, crystal skylights pour hushed silverfire into mineral grottos and mirror-smooth subterranean lakes.",
      filename: "ost_05_caverns_of_liquid_starlight.mp3",
      art_filename: "art/05.jpg",
    },
    {
      number: 6,
      id: "ost_06_hands_of_silverfire",
      title: "Hands of Silverfire (The Co-Dreamer)",
      key_mode: "D Major",
      bpm: 96,
      duration_hint: "3:20",
      context: "Crafting, Silverfire Hearth & Sanctuary",
      chapter: "Beside a lit Silverfire hearth, the wanderer blows starlight glass and sets a cooling pane on the sill—for the first time, she is not dreaming alone.",
      filename: "ost_06_hands_of_silverfire.mp3",
      art_filename: "art/06.jpg",
    },
    {
      number: 7,
      id: "ost_07_turning_of_the_eight_moons",
      title: "Turning of the Eight Moons",
      key_mode: "A Dorian (6/8)",
      bpm: 84,
      duration_hint: "3:40",
      context: "Twilight Crossing & Eight Lunar Phases",
      chapter: "Rose-gold fades into twilight amethyst as eight luminous lunar phases begin their slow rotation overhead above mirror travertine pools.",
      filename: "ost_07_turning_of_the_eight_moons.mp3",
      art_filename: "art/07.jpg",
    },
    {
      number: 8,
      id: "ost_08_astral_midnight",
      title: "Astral Midnight",
      key_mode: "E Aeolian",
      bpm: 74,
      duration_hint: "3:40",
      context: "Deep Midnight & Starlit Shrines",
      chapter: "In the deepest velvet center of the living dream, starlight hangs close enough to touch while crystal shrines mirror themselves on ink-dark water.",
      filename: "ost_08_astral_midnight.mp3",
      art_filename: "art/08.jpg",
    },
    {
      number: 9,
      id: "ost_09_ripples_at_the_edge_of_sleep",
      title: "Ripples at the Edge of Sleep",
      key_mode: "B Phrygian",
      bpm: 108,
      duration_hint: "3:20",
      context: "Nocturnal Tension & Shadow Stalkers",
      chapter: "At the unlit fringe of the dream, half-formed silhouettes ripple across pale mist and dark water, calling the wanderer to sharp nocturnal alertness.",
      filename: "ost_09_ripples_at_the_edge_of_sleep.mp3",
      art_filename: "art/09.jpg",
    },
    {
      number: 10,
      id: "ost_10_silver_dawn",
      title: "Silver Dawn (The Dream Endures)",
      key_mode: "D Lydian",
      bpm: 92,
      duration_hint: "3:45",
      context: "Sunrise Return & Grand Album Finale",
      chapter: "Silver-gold morning climbs the alabaster arches of the Moonstone Shrine as the stone itself remembers the wanderer's glass—the dream endures.",
      filename: "ost_10_silver_dawn.mp3",
      art_filename: "art/10.jpg",
    },
  ]
}

///|
let ost_state : Ref[OstPlayerState] = {
  val: {
    current_index: 0,
    playing: false,
    repeat_one: false,
    volume: 0.85,
    muted: false,
  },
}

///|
pub fn ost_clamp_index(idx : Int, count : Int) -> Int {
  if count <= 0 {
    0
  } else {
    ((idx % count) + count) % count
  }
}

///|
pub fn ost_clamp_volume(vol : Double) -> Double {
  if vol != vol || vol <= 0.0 {
    0.0
  } else if vol >= 1.0 {
    1.0
  } else {
    vol
  }
}

///|
pub fn ost_format_time(sec : Double) -> String {
  if sec != sec || sec <= 0.0 {
    return "0:00"
  }
  let total = sec.floor().to_int()
  let mins = total / 60
  let rem = total % 60
  let sb = StringBuilder(capacity=8)
  sb.write_string(mins.to_string())
  sb.write_char(':')
  if rem < 10 {
    sb.write_char('0')
  }
  sb.write_string(rem.to_string())
  sb.to_string()
}

///|
fn write_json_str(sb : StringBuilder, s : String) -> Unit {
  sb.write_char('"')
  for ch in s {
    if ch == '"' {
      sb.write_string("\\\"")
    } else if ch == '\\' {
      sb.write_string("\\\\")
    } else if ch == '\n' {
      sb.write_string("\\n")
    } else if ch == '\r' {
      sb.write_string("\\r")
    } else if ch == '\t' {
      sb.write_string("\\t")
    } else {
      sb.write_char(ch)
    }
  }
  sb.write_char('"')
}

///|
fn join_url(base : String, rel : String) -> String {
  if base == "" {
    rel
  } else if base.has_suffix("/") {
    base + rel
  } else {
    base + "/" + rel
  }
}

///|
fn write_track_json(
  sb : StringBuilder,
  t : OstTrackInfo,
  audio_base : String,
) -> Unit {
  sb.write_string("{\"number\":")
  sb.write_string(t.number.to_string())
  sb.write_string(",\"index\":")
  sb.write_string((t.number - 1).to_string())
  sb.write_string(",\"id\":")
  write_json_str(sb, t.id)
  sb.write_string(",\"title\":")
  write_json_str(sb, t.title)
  sb.write_string(",\"keyMode\":")
  write_json_str(sb, t.key_mode)
  sb.write_string(",\"bpm\":")
  sb.write_string(t.bpm.to_string())
  sb.write_string(",\"durationHint\":")
  write_json_str(sb, t.duration_hint)
  sb.write_string(",\"context\":")
  write_json_str(sb, t.context)
  sb.write_string(",\"chapter\":")
  write_json_str(sb, t.chapter)
  sb.write_string(",\"audioUrl\":")
  write_json_str(sb, join_url(audio_base, t.filename))
  sb.write_string(",\"artUrl\":")
  write_json_str(sb, join_url(audio_base, t.art_filename))
  sb.write_char('}')
}

///|
pub fn ost_catalog_json(audio_base : String) -> String {
  let tracks = ost_tracks()
  let sb = StringBuilder(capacity=4096)
  sb.write_char('[')
  for i = 0; i < tracks.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    write_track_json(sb, tracks[i], audio_base)
  }
  sb.write_char(']')
  sb.to_string()
}

///|
pub fn ost_state_json(audio_base : String) -> String {
  let tracks = ost_tracks()
  let st = ost_state.val
  let idx = ost_clamp_index(st.current_index, tracks.length())
  let eff_vol = if st.muted { 0.0 } else { st.volume }
  let sb = StringBuilder(capacity=768)
  sb.write_string("{\"index\":")
  sb.write_string(idx.to_string())
  sb.write_string(",\"count\":")
  sb.write_string(tracks.length().to_string())
  sb.write_string(",\"playing\":")
  sb.write_string(if st.playing { "true" } else { "false" })
  sb.write_string(",\"repeatOne\":")
  sb.write_string(if st.repeat_one { "true" } else { "false" })
  sb.write_string(",\"volume\":")
  sb.write_string(st.volume.to_string())
  sb.write_string(",\"muted\":")
  sb.write_string(if st.muted { "true" } else { "false" })
  sb.write_string(",\"effectiveVolume\":")
  sb.write_string(eff_vol.to_string())
  sb.write_string(",\"track\":")
  write_track_json(sb, tracks[idx], audio_base)
  sb.write_char('}')
  sb.to_string()
}

///|
#export_name("lc_ost_count")
pub fn lc_ost_count() -> Int {
  ost_tracks().length()
}

///|
#export_name("lc_ost_catalog_json")
pub fn lc_ost_catalog_json(audio_base : String) -> String {
  ost_catalog_json(audio_base)
}

///|
#export_name("lc_ost_state_json")
pub fn lc_ost_state_json(audio_base : String) -> String {
  ost_state_json(audio_base)
}

///|
#export_name("lc_ost_select")
pub fn lc_ost_select(idx : Int, autoplay : Bool) -> Int {
  let n = ost_tracks().length()
  let next = ost_clamp_index(idx, n)
  ost_state.val.current_index = next
  if autoplay {
    ost_state.val.playing = true
  }
  next
}

///|
#export_name("lc_ost_step")
pub fn lc_ost_step(delta : Int) -> Int {
  let n = ost_tracks().length()
  let next = ost_clamp_index(ost_state.val.current_index + delta, n)
  ost_state.val.current_index = next
  next
}

///|
#export_name("lc_ost_ended")
pub fn lc_ost_ended() -> Int {
  let st = ost_state.val
  if st.repeat_one {
    st.current_index
  } else {
    lc_ost_step(1)
  }
}

///|
#export_name("lc_ost_set_playing")
pub fn lc_ost_set_playing(playing : Bool) -> Bool {
  ost_state.val.playing = playing
  playing
}

///|
#export_name("lc_ost_toggle_repeat")
pub fn lc_ost_toggle_repeat() -> Bool {
  ost_state.val.repeat_one = !ost_state.val.repeat_one
  ost_state.val.repeat_one
}

///|
#export_name("lc_ost_set_volume")
pub fn lc_ost_set_volume(vol : Double) -> Double {
  let v = ost_clamp_volume(vol)
  ost_state.val.volume = v
  if v > 0.0 {
    ost_state.val.muted = false
  }
  v
}

///|
#export_name("lc_ost_toggle_mute")
pub fn lc_ost_toggle_mute() -> Bool {
  ost_state.val.muted = !ost_state.val.muted
  ost_state.val.muted
}

///|
#export_name("lc_ost_format_time")
pub fn lc_ost_format_time(sec : Double) -> String {
  ost_format_time(sec)
}
