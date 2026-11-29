///|
/// Game mode and difficulty rule tables (`SC2-001`, `SC2-002`, `SC2-004`).
/// Only `src/survival` branches on `GameMode`; renderer and physics remain mode-agnostic.

///|
#derive(Eq, Debug)
pub(all) enum GameMode {
  Survival
  Creative
}

///|
#derive(Eq, Debug)
pub(all) enum Difficulty {
  Moonmeadow
  Astral
}

///|
pub fn GameMode::from_int(v : Int) -> GameMode {
  if v == 1 { Creative } else { Survival }
}

///|
pub fn GameMode::to_int(self : GameMode) -> Int {
  match self {
    Survival => 0
    Creative => 1
  }
}

///|
pub fn GameMode::to_name(self : GameMode) -> String {
  match self {
    Survival => "survival"
    Creative => "creative"
  }
}

///|
pub fn GameMode::from_name(s : String) -> GameMode? {
  match s {
    "survival" => Some(Survival)
    "creative" => Some(Creative)
    _ => None
  }
}

///|
pub fn Difficulty::from_int(v : Int) -> Difficulty {
  if v == 1 { Astral } else { Moonmeadow }
}

///|
pub fn Difficulty::to_int(self : Difficulty) -> Int {
  match self {
    Moonmeadow => 0
    Astral => 1
  }
}

///|
pub fn Difficulty::to_name(self : Difficulty) -> String {
  match self {
    Moonmeadow => "moonmeadow"
    Astral => "astral"
  }
}

///|
pub fn Difficulty::from_name(s : String) -> Difficulty? {
  match s {
    "moonmeadow" => Some(Moonmeadow)
    "astral" => Some(Astral)
    _ => None
  }
}

///|
pub fn mode_takes_damage(mode : GameMode) -> Bool {
  match mode {
    Survival => true
    Creative => false
  }
}

///|
pub fn mode_drains_hunger(mode : GameMode) -> Bool {
  match mode {
    Survival => true
    Creative => false
  }
}

///|
pub fn mode_drops_blocks(mode : GameMode) -> Bool {
  match mode {
    Survival => true
    Creative => false
  }
}

///|
pub fn mode_consumes_placed(mode : GameMode) -> Bool {
  match mode {
    Survival => true
    Creative => false
  }
}

///|
pub fn mode_allows_flight(mode : GameMode) -> Bool {
  match mode {
    Survival => false
    Creative => true
  }
}

///|
pub fn mode_instant_break(mode : GameMode) -> Bool {
  match mode {
    Survival => false
    Creative => true
  }
}

///|
pub fn mode_void_death_y(mode : GameMode) -> Double {
  match mode {
    Survival => -16.0
    Creative => -64.0
  }
}

///|
/// Starvation stops at 1 health in Moonmeadow and reaches 0 in Astral (`SC2-002`).
pub fn difficulty_starvation_floor(diff : Difficulty) -> Int {
  match diff {
    Moonmeadow => 1
    Astral => 0
  }
}
