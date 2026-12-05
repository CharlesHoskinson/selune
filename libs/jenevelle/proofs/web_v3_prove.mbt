///|
/// Pure arithmetic kernels for the Jenevelle v3 design.
/// This package does not implement browser transitions or carry release evidence.

///|
pub fn v3_next_revision(
  durable : Int,
  ceiling : Int,
) -> (Bool, Int) where {
  proof_require: 0 <= durable && durable <= ceiling && ceiling <= 2147483647,
  proof_ensure: res => {
    match res {
      (admit, next) =>
        next >= durable &&
        next <= ceiling &&
        (if durable < ceiling { admit && next == durable + 1 } else {
          !admit && next == durable
        })
    }
  },
} {
  if durable < ceiling {
    (true, durable + 1)
  } else {
    (false, durable)
  }
}

///|
pub fn v3_worker_admit(outstanding : Int) -> Int where {
  proof_require: 0 <= outstanding && outstanding <= 4,
  proof_ensure: res =>
    outstanding <= res && res <= 4 &&
    (if outstanding < 4 { res == outstanding + 1 } else { res == outstanding }),
} {
  if outstanding < 4 {
    outstanding + 1
  } else {
    outstanding
  }
}

///|
pub fn v3_voice_admit(
  cue_active : Int,
  cue_limit : Int,
  category_active : Int,
  category_limit : Int,
  priority : Int,
) -> Bool where {
  proof_require: 0 <= cue_active && 1 <= cue_limit && 0 <= category_active &&
  1 <= category_limit && 0 <= priority,
  proof_ensure: res =>
    if cue_active >= cue_limit {
      !res
    } else if priority >= 10 {
      res
    } else {
      res == (category_active < category_limit)
    },
} {
  if cue_active < cue_limit {
    priority >= 10 || category_active < category_limit
  } else {
    false
  }
}

///|
pub fn v3_upload_fits(
  capacity : Int,
  offset : Int,
  count : Int,
) -> Bool where {
  proof_require: 0 <= capacity && 0 <= offset && 0 <= count &&
  capacity <= 2147483647 && offset <= 2147483647 && count <= 2147483647,
  proof_ensure: res =>
    if res { offset <= capacity && count <= capacity - offset } else {
      offset > capacity || (offset <= capacity && count > capacity - offset)
    },
} {
  offset <= capacity && count <= capacity - offset
}
