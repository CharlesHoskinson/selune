///|
/// Lifecycle stage of one preallocated voice slot.
#derive(Debug, Eq)
pub(all) enum VoiceStage {
  Free
  Attack
  Sustain
  Release
  StealFade
}

///|
/// Musical protection priority used during polyphony saturation stealing.
#derive(Debug, Eq)
pub(all) enum PriorityClass {
  BassRoot
  MelodyTop
  Percussion
  Normal
}

///|
/// Policy governing polyphonic voice stealing and click-free fade-out.
#derive(Debug, Eq)
pub(all) struct StealPolicy {
  prefer_releasing : Bool
  prefer_quietest : Bool
  protect_bass_root : Bool
  protect_melody_top : Bool
  retrigger_same_pitch : Bool
  steal_fade_frames : Int32
}

///|
pub fn StealPolicy::default(sample_rate : Double) -> StealPolicy {
  let fade = (0.005 * sample_rate).to_int()
  let clamped = if fade < 16 { 16 } else { fade }
  {
    prefer_releasing: true,
    prefer_quietest: true,
    protect_bass_root: true,
    protect_melody_top: true,
    retrigger_same_pitch: false,
    steal_fade_frames: clamped,
  }
}

///|
/// Single preallocated voice slot state inside `VoicePool`.
#derive(Debug, Eq)
pub(all) struct VoiceSlot {
  id : Int32
  mut stage : VoiceStage
  mut note : Int32
  mut channel : Int32
  mut velocity : Double
  mut freq_hz : Double
  mut phase : Double
  mut pan_l : Double
  mut pan_r : Double
  mut onset_frame : Int64
  mut gate_end_frame : Int64
  mut attack_frames : Int32
  mut release_frames : Int32
  mut release_elapsed : Int32
  mut age_frames : Int64
  mut env_level : Double
  mut release_start_level : Double
  mut rms_est : Double
  mut priority : PriorityClass
  mut cut_group : Int32
  mut steal_fade_pos : Int32
  mut steal_fade_len : Int32
}

///|
fn VoiceSlot::empty(id : Int32) -> VoiceSlot {
  {
    id,
    stage: VoiceStage::Free,
    note: -1,
    channel: 0,
    velocity: 0.0,
    freq_hz: 440.0,
    phase: 0.0,
    pan_l: 0.7071067811865476,
    pan_r: 0.7071067811865476,
    onset_frame: 0L,
    gate_end_frame: -1L,
    attack_frames: 64,
    release_frames: 480,
    release_elapsed: 0,
    age_frames: 0L,
    env_level: 0.0,
    release_start_level: 0.0,
    rms_est: 0.0,
    priority: PriorityClass::Normal,
    cut_group: -1,
    steal_fade_pos: 0,
    steal_fade_len: 0,
  }
}

///|
/// Fixed-capacity polyphonic voice pool with click-free raised-cosine steal reserve.
pub struct VoicePool {
  priv max_polyphony : Int32
  priv fade_reserve : Int32
  priv policy : StealPolicy
  priv sample_rate : Double
  priv slots : FixedArray[VoiceSlot]
  priv fade_lut : FixedArray[Double]
  priv mut active_count : Int32
  priv mut fading_count : Int32
  priv mut steal_count : Int64
  priv mut peak_busy : Int32
}

///|
pub fn VoicePool::new(
  max_polyphony~ : Int32,
  fade_reserve~ : Int32,
  sample_rate~ : Double,
  policy? : StealPolicy = StealPolicy::default(sample_rate),
) -> VoicePool raise GraphError {
  guard max_polyphony > 0 &&
    fade_reserve >= 0 &&
    sample_rate >= 1000.0 &&
    sample_rate <= 192000.0 else {
    raise GraphError::InvalidBuffer
  }
  let fade_len = if policy.steal_fade_frames < 1 {
    1
  } else {
    policy.steal_fade_frames
  }
  let eff_policy = { ..policy, steal_fade_frames: fade_len }
  let total = max_polyphony + fade_reserve
  let slots = FixedArray::makei(total, i => VoiceSlot::empty(i))
  // Precompute raised-cosine fade-out curve: 1.0 -> 0.0 over fade_len frames.
  let fade_lut = FixedArray::makei(fade_len + 1, i => {
    let t = i.to_double() / fade_len.to_double()
    0.5 * (1.0 + @math.cos(@math.PI * t))
  })
  {
    max_polyphony,
    fade_reserve,
    policy: eff_policy,
    sample_rate,
    slots,
    fade_lut,
    active_count: 0,
    fading_count: 0,
    steal_count: 0L,
    peak_busy: 0,
  }
}

///|
pub fn VoicePool::max_polyphony(self : VoicePool) -> Int32 {
  self.max_polyphony
}

///|
pub fn VoicePool::fade_reserve(self : VoicePool) -> Int32 {
  self.fade_reserve
}

///|
pub fn VoicePool::pool_capacity(self : VoicePool) -> Int32 {
  self.max_polyphony + self.fade_reserve
}

///|
pub fn VoicePool::active_voices(self : VoicePool) -> Int32 {
  self.active_count
}

///|
pub fn VoicePool::fading_voices(self : VoicePool) -> Int32 {
  self.fading_count
}

///|
pub fn VoicePool::total_busy_voices(self : VoicePool) -> Int32 {
  self.active_count + self.fading_count
}

///|
pub fn VoicePool::steal_count(self : VoicePool) -> Int64 {
  self.steal_count
}

///|
pub fn VoicePool::peak_busy_voices(self : VoicePool) -> Int32 {
  self.peak_busy
}

///|
pub fn VoicePool::slot(self : VoicePool, index : Int32) -> VoiceSlot raise GraphError {
  guard index >= 0 && index < self.slots.length() else {
    raise GraphError::InvalidBuffer
  }
  self.slots[index]
}

///|
/// Lookup precomputed raised-cosine steal fade gain at `pos` in `[0, steal_fade_frames]`.
pub fn VoicePool::raised_cosine_gain(self : VoicePool, pos : Int32) -> Double {
  if pos <= 0 {
    1.0
  } else if pos >= self.policy.steal_fade_frames {
    0.0
  } else {
    self.fade_lut[pos]
  }
}

///|
/// Verify hard WM-016 partition conservation & bounded polyphony invariants.
pub fn VoicePool::invariants_hold(self : VoicePool) -> Bool {
  let mut free_n = 0
  let mut active_n = 0
  let mut fading_n = 0
  for i in 0..<self.slots.length() {
    match self.slots[i].stage {
      VoiceStage::Free => free_n = free_n + 1
      VoiceStage::Attack | VoiceStage::Sustain | VoiceStage::Release =>
        active_n = active_n + 1
      VoiceStage::StealFade => fading_n = fading_n + 1
    }
  }
  free_n + active_n + fading_n == self.slots.length() &&
  active_n == self.active_count &&
  fading_n == self.fading_count &&
  active_n <= self.max_polyphony &&
  active_n + fading_n <= self.max_polyphony + self.fade_reserve
}

///|
fn VoicePool::is_active_stage(stage : VoiceStage) -> Bool {
  match stage {
    VoiceStage::Attack | VoiceStage::Sustain | VoiceStage::Release => true
    VoiceStage::Free | VoiceStage::StealFade => false
  }
}

///|
fn VoicePool::victim_tier(self : VoicePool, v : VoiceSlot) -> Int32 {
  // Lower tier number = stolen earlier.
  if self.policy.prefer_releasing && v.stage == VoiceStage::Release {
    return 0
  }
  match v.priority {
    PriorityClass::Normal | PriorityClass::Percussion => 1
    PriorityClass::MelodyTop =>
      if self.policy.protect_melody_top {
        2
      } else {
        1
      }
    PriorityClass::BassRoot =>
      if self.policy.protect_bass_root {
        3
      } else {
        1
      }
  }
}

///|
fn VoicePool::better_victim(
  self : VoicePool,
  cand : VoiceSlot,
  best : VoiceSlot,
) -> Bool {
  let ct = self.victim_tier(cand)
  let bt = self.victim_tier(best)
  if ct != bt {
    return ct < bt
  }
  if self.policy.prefer_quietest {
    let diff = cand.rms_est - best.rms_est
    if diff < -1.0e-9 {
      return true
    }
    if diff > 1.0e-9 {
      return false
    }
  }
  if cand.onset_frame != best.onset_frame {
    return cand.onset_frame < best.onset_frame
  }
  cand.id < best.id
}

///|
fn VoicePool::begin_steal_fade(self : VoicePool, idx : Int32) -> Unit {
  let v = self.slots[idx]
  if !VoicePool::is_active_stage(v.stage) {
    return
  }
  self.active_count = self.active_count - 1
  if self.fade_reserve == 0 {
    v.stage = VoiceStage::Free
    v.env_level = 0.0
    v.rms_est = 0.0
  } else {
    v.stage = VoiceStage::StealFade
    v.steal_fade_pos = 0
    v.steal_fade_len = self.policy.steal_fade_frames
    self.fading_count = self.fading_count + 1
  }
  self.steal_count = self.steal_count + 1L
}

///|
fn VoicePool::pick_victim_slot(self : VoicePool) -> Int32 {
  let mut best_idx = -1
  for i in 0..<self.slots.length() {
    let v = self.slots[i]
    if !VoicePool::is_active_stage(v.stage) {
      continue
    }
    if best_idx < 0 || self.better_victim(v, self.slots[best_idx]) {
      best_idx = i
    }
  }
  best_idx
}

///|
fn VoicePool::acquire_slot(self : VoicePool) -> Int32 {
  // 1. Prefer any Free slot.
  for i in 0..<self.slots.length() {
    if self.slots[i].stage == VoiceStage::Free {
      return i
    }
  }
  // 2. Fade reserve saturated: recycle the StealFade voice furthest into its fade.
  let mut best_fade = -1
  for i in 0..<self.slots.length() {
    let v = self.slots[i]
    if v.stage != VoiceStage::StealFade {
      continue
    }
    if best_fade < 0 ||
      v.steal_fade_pos > self.slots[best_fade].steal_fade_pos ||
      (
        v.steal_fade_pos == self.slots[best_fade].steal_fade_pos &&
        v.onset_frame < self.slots[best_fade].onset_frame
      ) {
      best_fade = i
    }
  }
  if best_fade >= 0 {
    self.slots[best_fade].stage = VoiceStage::Free
    self.fading_count = self.fading_count - 1
    return best_fade
  }
  // 3. Fallback when fade_reserve == 0 and pool was still full.
  let vic = self.pick_victim_slot()
  if vic >= 0 {
    self.slots[vic].stage = VoiceStage::Free
    self.active_count = self.active_count - 1
    return vic
  }
  0
}

///|
/// Choke all active voices belonging to `cut_group` into Release.
pub fn VoicePool::choke_group(
  self : VoicePool,
  cut_group : Int32,
  frame : Int64,
) -> Unit {
  if cut_group < 0 {
    return
  }
  for i in 0..<self.slots.length() {
    let v = self.slots[i]
    if VoicePool::is_active_stage(v.stage) &&
      v.cut_group == cut_group &&
      v.onset_frame <= frame {
      if v.stage != VoiceStage::Release {
        v.stage = VoiceStage::Release
        v.release_start_level = v.env_level
        v.release_elapsed = 0
        v.gate_end_frame = frame
      }
    }
  }
}

///|
/// Trigger a note onset at exact `frame`, performing priority-aware click-free stealing if full.
pub fn VoicePool::note_on(
  self : VoicePool,
  frame~ : Int64,
  note~ : Int32,
  channel? : Int32 = 0,
  velocity? : Double = 0.8,
  freq_hz~ : Double,
  duration_frames? : Int64 = -1L,
  attack_frames? : Int32 = 48,
  release_frames? : Int32 = 480,
  priority? : PriorityClass = PriorityClass::Normal,
  cut_group? : Int32 = -1,
  pan? : Double = 0.0,
) -> Int32 {
  if cut_group >= 0 {
    self.choke_group(cut_group, frame)
  }
  // Optional same-pitch retrigger fades out the existing voice on (channel, note).
  if self.policy.retrigger_same_pitch {
    for i in 0..<self.slots.length() {
      let v = self.slots[i]
      if VoicePool::is_active_stage(v.stage) &&
        v.channel == channel &&
        v.note == note {
        self.begin_steal_fade(i)
        break
      }
    }
  }
  // Enforce active_count < max_polyphony by stealing a victim into StealFade.
  while self.active_count >= self.max_polyphony {
    let vic = self.pick_victim_slot()
    if vic < 0 {
      break
    }
    self.begin_steal_fade(vic)
  }
  let slot_idx = self.acquire_slot()
  let v = self.slots[slot_idx]
  let clamped_vel = if velocity < 0.0 {
    0.0
  } else if velocity > 1.0 {
    1.0
  } else {
    velocity
  }
  let clamped_pan = if pan < -1.0 {
    -1.0
  } else if pan > 1.0 {
    1.0
  } else {
    pan
  }
  let angle = (clamped_pan + 1.0) * 0.25 * @math.PI
  v.stage = VoiceStage::Attack
  v.note = note
  v.channel = channel
  v.velocity = clamped_vel
  v.freq_hz = if freq_hz > 1.0 { freq_hz } else { 1.0 }
  v.phase = 0.0
  v.pan_l = @math.cos(angle)
  v.pan_r = @math.sin(angle)
  v.onset_frame = frame
  v.gate_end_frame = if duration_frames > 0L {
    frame + duration_frames
  } else {
    -1L
  }
  v.attack_frames = if attack_frames < 1 { 1 } else { attack_frames }
  v.release_frames = if release_frames < 1 { 1 } else { release_frames }
  v.release_elapsed = 0
  v.age_frames = 0L
  v.env_level = 0.0
  v.release_start_level = 0.0
  v.rms_est = clamped_vel * 0.5
  v.priority = priority
  v.cut_group = cut_group
  v.steal_fade_pos = 0
  v.steal_fade_len = 0
  self.active_count = self.active_count + 1
  let busy = self.active_count + self.fading_count
  if busy > self.peak_busy {
    self.peak_busy = busy
  }
  slot_idx
}

///|
/// Release all active voices matching `(channel, note)` at `frame`.
pub fn VoicePool::note_off(
  self : VoicePool,
  frame~ : Int64,
  note~ : Int32,
  channel? : Int32 = 0,
) -> Unit {
  for i in 0..<self.slots.length() {
    let v = self.slots[i]
    if (v.stage == VoiceStage::Attack || v.stage == VoiceStage::Sustain) &&
      v.channel == channel &&
      v.note == note {
      v.stage = VoiceStage::Release
      v.release_start_level = v.env_level
      v.release_elapsed = 0
      v.gate_end_frame = frame
    }
  }
}

///|
/// Render `frames` stereo samples into `out_left` / `out_right` starting at `offset` (zero alloc).
/// Advances every active and fading voice identically per sample for exact block-size invariance.
pub fn VoicePool::render_slice(
  self : VoicePool,
  start_frame~ : Int64,
  out_left~ : FixedArray[Double],
  out_right~ : FixedArray[Double],
  offset~ : Int32,
  frames~ : Int32,
) -> Unit raise GraphError {
  guard offset >= 0 &&
    frames >= 0 &&
    offset + frames <= out_left.length() &&
    offset + frames <= out_right.length() else {
    raise GraphError::InvalidBuffer
  }
  let inv_sr = 1.0 / self.sample_rate
  let two_pi = 2.0 * @math.PI
  for i in 0..<frames {
    let cur_frame = start_frame + i.to_int64()
    let mut sum_l = 0.0
    let mut sum_r = 0.0
    for s in 0..<self.slots.length() {
      let v = self.slots[s]
      if v.stage == VoiceStage::Free {
        continue
      }
      // Check scheduled gate-off before computing envelope at cur_frame.
      if (v.stage == VoiceStage::Attack || v.stage == VoiceStage::Sustain) &&
        v.gate_end_frame >= 0L &&
        cur_frame >= v.gate_end_frame {
        v.stage = VoiceStage::Release
        v.release_start_level = v.env_level
        v.release_elapsed = 0
      }
      let mut gain = 0.0
      let mut finished = false
      match v.stage {
        VoiceStage::Attack => {
          let next_age = v.age_frames + 1L
          let atk = next_age.to_double() / v.attack_frames.to_double()
          if atk >= 1.0 {
            v.env_level = 1.0
            v.stage = VoiceStage::Sustain
          } else {
            v.env_level = atk
          }
          gain = v.env_level * v.velocity
        }
        VoiceStage::Sustain => {
          v.env_level = 1.0
          gain = v.velocity
        }
        VoiceStage::Release => {
          let rem = v.release_frames - v.release_elapsed
          if rem <= 0 {
            v.env_level = 0.0
            finished = true
          } else {
            let frac = rem.to_double() / v.release_frames.to_double()
            v.env_level = v.release_start_level * frac
            v.release_elapsed = v.release_elapsed + 1
            gain = v.env_level * v.velocity
          }
        }
        VoiceStage::StealFade => {
          if v.steal_fade_pos >= v.steal_fade_len {
            v.env_level = 0.0
            finished = true
          } else {
            let fade_g = self.raised_cosine_gain(v.steal_fade_pos)
            v.steal_fade_pos = v.steal_fade_pos + 1
            gain = v.env_level * v.velocity * fade_g
          }
        }
        VoiceStage::Free => ()
      }
      if finished {
        match v.stage {
          VoiceStage::StealFade => self.fading_count = self.fading_count - 1
          VoiceStage::Attack | VoiceStage::Sustain | VoiceStage::Release =>
            self.active_count = self.active_count - 1
          VoiceStage::Free => ()
        }
        v.stage = VoiceStage::Free
        v.rms_est = 0.0
        continue
      }
      let sig = @math.sin(two_pi * v.phase) * gain
      v.phase = v.phase + v.freq_hz * inv_sr
      if v.phase >= 1.0 {
        v.phase = v.phase - v.phase.floor()
      }
      v.age_frames = v.age_frames + 1L
      // Track smoothed RMS estimate for quietest-voice stealing decisions.
      let abs_sig = if sig < 0.0 { -sig } else { sig }
      v.rms_est = v.rms_est * 0.995 + abs_sig * 0.005
      sum_l = sum_l + sig * v.pan_l
      sum_r = sum_r + sig * v.pan_r
    }
    out_left[offset + i] = out_left[offset + i] + sum_l
    out_right[offset + i] = out_right[offset + i] + sum_r
  }
}
