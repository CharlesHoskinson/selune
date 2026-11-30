///|
/// Pure MoonBit Gameplay Cue Captions (`SCG-015`).
/// Driven directly at the gameplay-event boundary so muted audio or browser
/// autoplay policies never suppress directional warnings or gameplay feedback.

///|
pub(all) struct GameplayCaption {
  cue : String
  label : String
  direction : String // "left", "right", "ahead", "behind", "nearby"
  arrow : String // "←", "→", "↑", "↓", "•"
  text : String
  mut ttl_ms : Int32
}

///|
/// Computes player-relative direction label & arrow matching `src/physics/physics.mbt`:
/// - Forward vector: `(sin(yaw), cos(yaw))`
/// - Right vector (`D` strafe): `(-cos(yaw), sin(yaw))`
/// - Left vector (`A` strafe): `(+cos(yaw), -sin(yaw))`
pub fn caption_relative_direction(
  px : Double,
  pz : Double,
  yaw : Double,
  ex : Double,
  ez : Double,
) -> (String, String) {
  let dx = ex - px
  let dz = ez - pz
  let dist2 = dx * dx + dz * dz
  if dist2 < 0.25 {
    return ("nearby", "•")
  }
  let fx = @math.sin(yaw)
  let fz = @math.cos(yaw)
  let rx = -@math.cos(yaw)
  let rz = @math.sin(yaw)
  let fwd_dot = dx * fx + dz * fz
  let right_dot = dx * rx + dz * rz
  if right_dot.abs() >= fwd_dot.abs() {
    if right_dot < 0.0 {
      ("left", "←")
    } else {
      ("right", "→")
    }
  } else if fwd_dot >= 0.0 {
    ("ahead", "↑")
  } else {
    ("behind", "↓")
  }
}

///|
/// Formats an eligible gameplay audio event into a `GameplayCaption`.
/// Returns `None` for non-captionable ambient or UI clicks.
pub fn build_gameplay_caption(
  cue : String,
  px : Double,
  pz : Double,
  yaw : Double,
  ex : Double,
  ez : Double,
) -> GameplayCaption? {
  let (label, directional, ttl_ms) = match cue {
    "mob_stalker" => ("Shadow-Stalker warning", true, 3200)
    "stalker_telegraph" => ("Shadow-Stalker strike incoming", true, 2600)
    "combat_glance" => ("Glancing blow", true, 1600)
    "mob_slime" => ("Umbra-Slime nearby", true, 2600)
    "hurt_impact" => ("Damage taken", true, 2400)
    "shrine_chime" => ("Moonstone Shrine resonates", true, 2800)
    "chest_open" => ("Chest opened", false, 1800)
    "craft_anvil" => ("Item crafted", false, 1800)
    "smelt_fire" => ("Furnace smelting", false, 2000)
    "eat_food" => ("Food eaten", false, 1800)
    "mine_stone" | "mine_wood" | "mine_crystal" => ("Block mined", true, 1600)
    "place_block" => ("Block placed", true, 1600)
    "splash_water" => ("Water splash", true, 1800)
    _ => return None
  }
  let (direction, arrow) = if directional {
    caption_relative_direction(px, pz, yaw, ex, ez)
  } else {
    ("nearby", "•")
  }
  let text = if directional && direction != "nearby" {
    arrow + " " + label + " (" + direction + ")"
  } else {
    arrow + " " + label
  }
  Some({ cue, label, direction, arrow, text, ttl_ms, })
}
