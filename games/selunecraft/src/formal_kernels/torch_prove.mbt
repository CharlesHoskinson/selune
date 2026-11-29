///|
/// Encode the offset from the torch voxel to its supporting face.
/// Index 0 is the floor. Indices 1 through 4 are the vertical faces.
pub fn torch_support_index(dx : Int, dy : Int, dz : Int) -> Int where {
  proof_ensure: res => -1 <= res &&
    res <= 4 &&
    ((res == 0) == (dx == 0 && dy == -1 && dz == 0)) &&
    ((res == 1) == (dx == 1 && dy == 0 && dz == 0)) &&
    ((res == 2) == (dx == -1 && dy == 0 && dz == 0)) &&
    ((res == 3) == (dx == 0 && dy == 0 && dz == 1)) &&
    ((res == 4) == (dx == 0 && dy == 0 && dz == -1)),
} {
  if dx == 0 && dy == -1 && dz == 0 {
    0
  } else if dx == 1 && dy == 0 && dz == 0 {
    1
  } else if dx == -1 && dy == 0 && dz == 0 {
    2
  } else if dx == 0 && dy == 0 && dz == 1 {
    3
  } else if dx == 0 && dy == 0 && dz == -1 {
    4
  } else {
    -1
  }
}
