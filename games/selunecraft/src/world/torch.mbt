///|
/// Torch metadata 8..12 records the offset from the torch to its support.
/// Older saves store only player yaw (0, 16, 32, or 48).
const TORCH_MOUNT_META_BASE : Int32 = 8

///|
let torch_support_offsets : FixedArray[(Int32, Int32, Int32)] = [
  (0, -1, 0),
  (1, 0, 0),
  (-1, 0, 0),
  (0, 0, 1),
  (0, 0, -1),
]

///|
pub fn torch_support_offset(meta : Int32) -> (Int32, Int32, Int32)? {
  let i = meta - TORCH_MOUNT_META_BASE
  if i >= 0 && i < torch_support_offsets.length() {
    Some(torch_support_offsets[i])
  } else {
    None
  }
}

///|
fn block_supports_torch(id : Int32) -> Bool {
  block_is_solid(id) && !block_is_cutout(id)
}

///|
/// Place a torch in air on the top or side face of the exact block hit.
pub fn World::place_torch(
  self : World,
  x : Int32,
  y : Int32,
  z : Int32,
  sx : Int32,
  sy : Int32,
  sz : Int32,
) -> Bool {
  if self.get_block(x, y, z) != BLOCK_AIR ||
    !block_supports_torch(self.get_block(sx, sy, sz)) {
    return false
  }
  let mount = @formal_kernels.torch_support_index(sx - x, sy - y, sz - z)
  if mount < 0 {
    return false
  }
  self.set_block_with_meta(x, y, z, BLOCK_TORCH, TORCH_MOUNT_META_BASE + mount)
}

///|
/// Return the torch voxels that currently use this block for support.
pub fn World::attached_torches(
  self : World,
  x : Int32,
  y : Int32,
  z : Int32,
) -> Array[(Int32, Int32, Int32)] {
  let attached : Array[(Int32, Int32, Int32)] = []
  if !block_supports_torch(self.get_block(x, y, z)) {
    return attached
  }
  for i in 0..<torch_support_offsets.length() {
    let (dx, dy, dz) = torch_support_offsets[i]
    let tx = x - dx
    let ty = y - dy
    let tz = z - dz
    if self.get_block(tx, ty, tz) == BLOCK_TORCH &&
      self.get_meta(tx, ty, tz) == TORCH_MOUNT_META_BASE + i {
      attached.push((tx, ty, tz))
    }
  }
  attached
}
