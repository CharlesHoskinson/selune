///|
/// WebGL2 GPU upload and context-loss recovery registry for pure-MoonBit parsed `.glb` assets
/// (`SWB3-019`, `SWB3-077`).

///|
/// Live GPU handles for one uploaded `GlbPrimitive`.
pub(all) struct GlbGpuPrimitive {
  vao : GpuHandle
  vbo : GpuHandle
  ibo : GpuHandle
  vertex_count : Int
  index_count : Int
  triangle_count : Int
}

///|
/// Uploaded GPU representation of a `GlbAsset` paired with its parsed CPU asset for context-loss recovery.
pub(all) struct GlbGpuAsset {
  id : String
  asset : GlbAsset
  primitives : Array[GlbGpuPrimitive]
  ctx_gen : Int
}

///|
/// Uploads all interleaved primitives of a parsed `GlbAsset` into `port`.
/// On partial failure, cleans up every resource created during this call so zero handles leak.
pub fn[P : WebGL2Port] upload_glb_asset(
  port : P,
  id : String,
  asset : GlbAsset,
) -> Result[GlbGpuAsset, GlError] {
  let uploaded : Array[GlbGpuPrimitive] = []
  for prim in asset.meshes {
    let vbo = match port.create_buffer() {
      Ok(h) => h
      Err(e) => {
        release_uploaded_prims(port, uploaded)
        return Err(e)
      }
    }
    match
      port.buffer_data_bytes(
        vbo,
        GL_ARRAY_BUFFER,
        prim.vertices,
        0,
        prim.vertices.length(),
        GL_STATIC_DRAW,
      ) {
      Err(e) => {
        let _ = port.delete_buffer(vbo)
        release_uploaded_prims(port, uploaded)
        return Err(e)
      }
      Ok(_) => ()
    }
    let ibo = match port.create_buffer() {
      Ok(h) => h
      Err(e) => {
        let _ = port.delete_buffer(vbo)
        release_uploaded_prims(port, uploaded)
        return Err(e)
      }
    }
    match
      port.buffer_data_bytes(
        ibo,
        GL_ELEMENT_ARRAY_BUFFER,
        prim.indices,
        0,
        prim.indices.length(),
        GL_STATIC_DRAW,
      ) {
      Err(e) => {
        let _ = port.delete_buffer(ibo)
        let _ = port.delete_buffer(vbo)
        release_uploaded_prims(port, uploaded)
        return Err(e)
      }
      Ok(_) => ()
    }
    let vao = match port.create_vao() {
      Ok(h) => h
      Err(e) => {
        let _ = port.delete_buffer(ibo)
        let _ = port.delete_buffer(vbo)
        release_uploaded_prims(port, uploaded)
        return Err(e)
      }
    }
    match port.bind_interleaved_glb_vao(vao, vbo, ibo, GLB_INTERLEAVED_STRIDE) {
      Err(e) => {
        let _ = port.delete_vao(vao)
        let _ = port.delete_buffer(ibo)
        let _ = port.delete_buffer(vbo)
        release_uploaded_prims(port, uploaded)
        return Err(e)
      }
      Ok(_) => ()
    }
    uploaded.push({
      vao,
      vbo,
      ibo,
      vertex_count: prim.vertex_count,
      index_count: prim.index_count,
      triangle_count: prim.triangle_count,
    })
  }
  Ok({ id, asset, primitives: uploaded, ctx_gen: port.context_generation() })
}

///|
fn[P : WebGL2Port] release_uploaded_prims(
  port : P,
  prims : Array[GlbGpuPrimitive],
) -> Unit {
  if port.is_context_lost() {
    return
  }
  let gen = port.context_generation()
  for p in prims {
    if p.vao.ctx_gen == gen {
      let _ = port.delete_vao(p.vao)
    }
    if p.ibo.ctx_gen == gen {
      let _ = port.delete_buffer(p.ibo)
    }
    if p.vbo.ctx_gen == gen {
      let _ = port.delete_buffer(p.vbo)
    }
  }
}

///|
/// Registry holding immutable CPU `GlbAsset` payloads alongside their active GPU handles
/// so `restore_all` can reconstruct every mesh cleanly after `webglcontextrestored` (`SWB3-019`).
pub struct GlbGpuRegistry {
  assets : Map[String, GlbGpuAsset]
}

///|
pub fn GlbGpuRegistry::new() -> GlbGpuRegistry {
  { assets: Map([]) }
}

///|
pub fn GlbGpuRegistry::count(self : GlbGpuRegistry) -> Int {
  self.assets.length()
}

///|
pub fn GlbGpuRegistry::get(
  self : GlbGpuRegistry,
  id : String,
) -> GlbGpuAsset? {
  self.assets.get(id)
}

///|
pub fn[P : WebGL2Port] GlbGpuRegistry::register_parsed(
  self : GlbGpuRegistry,
  port : P,
  id : String,
  asset : GlbAsset,
) -> Result[GlbGpuAsset, GlError] {
  let gpu = match upload_glb_asset(port, id, asset) {
    Ok(g) => g
    Err(e) => return Err(e)
  }
  match self.assets.get(id) {
    Some(old) => release_uploaded_prims(port, old.primitives)
    None => ()
  }
  self.assets[id] = gpu
  Ok(gpu)
}

///|
pub fn[P : WebGL2Port] GlbGpuRegistry::restore_all(
  self : GlbGpuRegistry,
  port : P,
) -> Result[Int, GlError] {
  let ids : Array[String] = []
  for k, _ in self.assets {
    ids.push(k)
  }
  let mut rebuilt = 0
  for id in ids {
    match self.assets.get(id) {
      Some(old) => {
        let gpu = match upload_glb_asset(port, id, old.asset) {
          Ok(g) => g
          Err(e) => return Err(e)
        }
        self.assets[id] = gpu
        rebuilt = rebuilt + 1
      }
      None => ()
    }
  }
  Ok(rebuilt)
}
