///|
/// Unified v6 glTF/GLB admission types (`SWB6-073`, `SWB6-074`, `SWB6-079`).
/// Extends `v4_gltf` with a single canonical typed model supporting matrix nodes,
/// sparse accessors, non-indexed triangles, unnamed clips, PBR material extensions,
/// punctual lights, GPU instancing, mesh quantization, and WebP/AVIF/BasisU textures,
/// while preserving full backwards compatibility with `V4NormalizedAsset` and `V4Core`.

///|
/// Admission profile selecting strict v4 core rules or unified v6 glTF/GLB admission.
#derive(Debug, Eq)
pub(all) enum Profile {
  V4Core
  V6Unified
}

///|
/// Canonical glTF 2.0 material alpha blending mode.
#derive(Debug, Eq)
pub(all) enum V6AlphaMode {
  Opaque
  Mask
  Blend
}

///|
/// Returns the canonical glTF 2.0 string representation of `V6AlphaMode`.
pub fn V6AlphaMode::as_str(self : V6AlphaMode) -> String {
  match self {
    Opaque => "OPAQUE"
    Mask => "MASK"
    Blend => "BLEND"
  }
}

///|
/// Selected image source backing a glTF texture (`EXT_texture_webp`, `EXT_texture_avif`,
/// `KHR_texture_basisu`, or base `source`).
#derive(Debug, Eq)
pub(all) enum V6TextureSourceKind {
  Base
  Webp
  Avif
  Basisu
}

///|
/// Returns the canonical lowercase string for a `V6TextureSourceKind`.
pub fn V6TextureSourceKind::as_str(self : V6TextureSourceKind) -> String {
  match self {
    Base => "base"
    Webp => "webp"
    Avif => "avif"
    Basisu => "basisu"
  }
}

///|
/// Light emitter kind declared by `KHR_lights_punctual` (`SWB6-079`).
#derive(Debug, Eq)
pub(all) enum V6PunctualLightType {
  Directional
  Point
  Spot
}

///|
/// Returns the canonical glTF string for `V6PunctualLightType`.
pub fn V6PunctualLightType::as_str(self : V6PunctualLightType) -> String {
  match self {
    Directional => "directional"
    Point => "point"
    Spot => "spot"
  }
}

///|
/// Checked `accessor.sparse.indices` descriptor (`SWB6-073`).
#derive(Debug, Eq)
pub(all) struct V6SparseIndices {
  buffer_view : Int
  byte_offset : Int
  component_type : Int
  component_size : Int
}

///|
/// Checked `accessor.sparse.values` descriptor (`SWB6-073`).
#derive(Debug, Eq)
pub(all) struct V6SparseValues {
  buffer_view : Int
  byte_offset : Int
}

///|
/// Checked `accessor.sparse` descriptor (`SWB6-073`).
#derive(Debug, Eq)
pub(all) struct V6SparseAccessor {
  count : Int
  indices : V6SparseIndices
  values : V6SparseValues
}

///|
/// Extended glTF 2.0 accessor descriptor supporting omitted `bufferView` (zero base)
/// and checked `sparse` overrides (`SWB6-073`).
#derive(Debug, Eq)
pub(all) struct V6Accessor {
  base : V4Accessor
  sparse : V6SparseAccessor?
}

///|
/// Preserved attribute storage metadata (`componentType`, `normalized`, accessor index)
/// required by `KHR_mesh_quantization` verification (`SWB6-079`).
#derive(Debug, Eq)
pub(all) struct V6AttributeFormat {
  accessor_index : Int
  component_type : Int
  normalized : Bool
  ty : String
}

///|
/// `KHR_texture_transform` UV transform attached to a texture slot (`SWB6-079`).
#derive(Debug, Eq)
pub(all) struct V6TextureTransform {
  offset_u : Float
  offset_v : Float
  rotation : Float
  scale_u : Float
  scale_v : Float
  tex_coord_override : Int?
}

///|
/// Identity `KHR_texture_transform`.
pub fn V6TextureTransform::identity() -> V6TextureTransform {
  {
    offset_u: 0.0,
    offset_v: 0.0,
    rotation: 0.0,
    scale_u: 1.0,
    scale_v: 1.0,
    tex_coord_override: None,
  }
}

///|
/// Checked material texture binding with resolved UV set index and optional `KHR_texture_transform`.
/// `tex_coord` reflects the effective UV coordinate set (applying `KHR_texture_transform.texCoord`
/// override when declared), while `base_tex_coord` preserves the base `textureInfo.texCoord`.
#derive(Debug, Eq)
pub(all) struct V6TextureRef {
  texture_index : Int
  tex_coord : Int
  base_tex_coord : Int
  transform : V6TextureTransform?
}

///|
/// `KHR_materials_clearcoat` parameters and textures.
#derive(Debug, Eq)
pub(all) struct V6ClearcoatMaterial {
  factor : Float
  texture : V6TextureRef?
  roughness_factor : Float
  roughness_texture : V6TextureRef?
  normal_texture : V6TextureRef?
  normal_scale : Float
}

///|
/// `KHR_materials_sheen` parameters and textures.
#derive(Debug, Eq)
pub(all) struct V6SheenMaterial {
  color_factor : V4Vec3
  color_texture : V6TextureRef?
  roughness_factor : Float
  roughness_texture : V6TextureRef?
}

///|
/// `KHR_materials_specular` parameters and textures.
#derive(Debug, Eq)
pub(all) struct V6SpecularMaterial {
  factor : Float
  texture : V6TextureRef?
  color_factor : V4Vec3
  color_texture : V6TextureRef?
}

///|
/// `KHR_materials_transmission` parameters and texture.
#derive(Debug, Eq)
pub(all) struct V6TransmissionMaterial {
  factor : Float
  texture : V6TextureRef?
}

///|
/// `KHR_materials_volume` parameters and thickness texture.
#derive(Debug, Eq)
pub(all) struct V6VolumeMaterial {
  thickness_factor : Float
  thickness_texture : V6TextureRef?
  attenuation_distance : Float
  attenuation_color : V4Vec3
}

///|
/// Canonical admitted glTF 2.0 PBR material with all admitted KHR material extensions.
#derive(Debug, Eq)
pub(all) struct V6Material {
  index : Int
  name : String
  base_color_r : Float
  base_color_g : Float
  base_color_b : Float
  base_color_a : Float
  metallic_factor : Float
  roughness_factor : Float
  base_color_texture : V6TextureRef?
  metallic_roughness_texture : V6TextureRef?
  normal_texture : V6TextureRef?
  normal_scale : Float
  occlusion_texture : V6TextureRef?
  occlusion_strength : Float
  emissive_factor : V4Vec3
  emissive_texture : V6TextureRef?
  emissive_strength : Float
  alpha_mode : V6AlphaMode
  alpha_cutoff : Float
  double_sided : Bool
  unlit : Bool
  ior : Float
  clearcoat : V6ClearcoatMaterial?
  sheen : V6SheenMaterial?
  specular : V6SpecularMaterial?
  transmission : V6TransmissionMaterial?
  volume : V6VolumeMaterial?
}

///|
/// Validated glTF 2.0 texture sampler state.
#derive(Debug, Eq)
pub(all) struct V6Sampler {
  mag_filter : Int
  min_filter : Int
  wrap_s : Int
  wrap_t : Int
}

///|
/// Resolved uncompressed byte view for a glTF `bufferView` (`SWB6-073`, `SWB6-074`).
/// When `EXT_meshopt_compression` was present, `data` contains the real decompressed
/// bytes (never raw compressed bytes and never zero-filled fallback bytes).
#derive(Debug, Eq)
pub(all) struct V6DecodedBufferView {
  index : Int
  buffer_index : Int
  byte_length : Int
  byte_stride : Int
  was_meshopt_decoded : Bool
  data : Bytes
}

///|
/// Validated glTF 2.0 image descriptor (bufferView-backed or URI-backed) with resolved bytes.
#derive(Debug, Eq)
pub(all) struct V6Image {
  index : Int
  name : String
  mime_type : String
  uri : String
  buffer_view : Int
  byte_length : Int
  data : Bytes
}

///|
/// Validated glTF 2.0 texture descriptor supporting base `source` plus
/// `EXT_texture_webp`, `EXT_texture_avif`, and `KHR_texture_basisu` (`SWB6-079`).
#derive(Debug, Eq)
pub(all) struct V6Texture {
  index : Int
  name : String
  sampler : Int
  base_source : Int
  webp_source : Int
  avif_source : Int
  basisu_source : Int
  resolved_source : Int
  resolved_source_kind : V6TextureSourceKind
}

///|
/// Validated `KHR_lights_punctual` light emitter (`SWB6-079`).
#derive(Debug, Eq)
pub(all) struct V6PunctualLight {
  index : Int
  name : String
  light_type : V6PunctualLightType
  color : V4Vec3
  intensity : Float
  range : Float?
  spot_inner_cone_angle : Float
  spot_outer_cone_angle : Float
}

///|
/// Validated `EXT_mesh_gpu_instancing` per-instance TRS transforms (`SWB6-079`).
#derive(Debug, Eq)
pub(all) struct V6GpuInstancing {
  instance_count : Int
  transforms : Array[V4NodeTrs]
  has_translation : Bool
  has_rotation : Bool
  has_scale : Bool
}

///|
/// Unified morph target delta buffers (positions, optional normals, optional tangents).
pub(all) struct V6MorphTarget {
  position_deltas : Array[Float]
  normal_deltas : Array[Float]
  tangent_deltas : Array[Float]
}

///|
/// Unified admitted triangle primitive supporting indexed and non-indexed streams,
/// UV0/UV1, tangents, quantized attribute metadata, material index, skins, and morph targets.
pub(all) struct V6NormalizedPrimitive {
  vertex_count : Int
  index_count : Int
  triangle_count : Int
  is_indexed : Bool
  material_index : Int
  mode : Int
  positions : Array[Float]
  normals : Array[Float]
  tangents : Array[Float]
  texcoords : Array[Float]
  texcoords_1 : Array[Float]
  colors : Array[Float]
  joints : Array[Int]
  weights : Array[Float]
  indices : Array[Int]
  morph_targets : Array[V6MorphTarget]
  position_format : V6AttributeFormat
  normal_format : V6AttributeFormat?
  tangent_format : V6AttributeFormat?
  texcoord0_format : V6AttributeFormat?
  texcoord1_format : V6AttributeFormat?
  color_format : V6AttributeFormat?
  bounds_min : V4Vec3
  bounds_max : V4Vec3
  is_skinned : Bool
}

///|
/// Unified admitted mesh with one or more validated triangle primitives.
pub(all) struct V6NormalizedMesh {
  name : String
  primitives : Array[V6NormalizedPrimitive]
  default_morph_weights : Array[Float]
}

///|
/// Unified admitted scene node preserving exact 4x4 column-major `local_matrix`,
/// decomposed TRS (`translation`, unit `rotation`, `scale`), optional `KHR_lights_punctual`
/// light binding, and optional `EXT_mesh_gpu_instancing` transforms (`SWB6-073`, `SWB6-079`).
#derive(Debug, Eq)
pub(all) struct V6NormalizedNode {
  index : Int
  name : String
  parent : Int
  children : Array[Int]
  mesh : Int
  skin : Int
  light : Int
  has_explicit_matrix : Bool
  local_matrix : Array[Float]
  trs : V4NodeTrs
  morph_weights : Array[Float]
  gpu_instancing : V6GpuInstancing?
}

///|
/// Complete unified glTF 2.0 / GLB 2.0 asset admitted through the single canonical decoder
/// (`SWB6-073`, `SWB6-074`, `SWB6-079`).
/// - `artifact_digest`: SHA-256 of the raw input payload bytes.
/// - `canonical_digest`: deterministic SHA-256 over the admitted semantic asset so equivalent
///   GLB / external glTF, matrix / TRS, sparse / dense, and indexed / non-indexed twins match.
pub(all) struct V6NormalizedAsset {
  artifact_digest : String
  canonical_digest : String
  scene_revision : Int
  profile : Profile
  profile_name : String
  extensions_used : Array[String]
  extensions_required : Array[String]
  root_nodes : Array[Int]
  topological_order : Array[Int]
  nodes : Array[V6NormalizedNode]
  meshes : Array[V6NormalizedMesh]
  materials : Array[V6Material]
  textures : Array[V6Texture]
  images : Array[V6Image]
  samplers : Array[V6Sampler]
  lights : Array[V6PunctualLight]
  skins : Array[V4NormalizedSkin]
  clips : Array[V4AnimClip]
  buffer_views : Array[V6DecodedBufferView]
  total_vertices : Int
  total_triangles : Int
}

///|
/// Canonical decoded morph target deltas exported for zero-reparse GPU upload (`SWB6-073`, `SWB6-074`).
#derive(Debug, Eq)
pub(all) struct V6DecodedMorphTarget {
  position_deltas : Array[Float]
  normal_deltas : Array[Float]
  tangent_deltas : Array[Float]
  position_deltas_f32_le : Bytes
  normal_deltas_f32_le : Bytes
  tangent_deltas_f32_le : Bytes
}

///|
/// Canonical decoded primitive payload with sparse overrides applied, Meshopt decompressed,
/// and non-indexed triangles materialized, carrying both typed arrays and raw LE `Bytes` (`SWB6-073`, `SWB6-074`).
#derive(Debug, Eq)
pub(all) struct V6DecodedPrimitive {
  vertex_count : Int
  index_count : Int
  triangle_count : Int
  is_indexed : Bool
  material_index : Int
  mode : Int
  is_skinned : Bool
  bounds_min : V4Vec3
  bounds_max : V4Vec3
  positions : Array[Float]
  normals : Array[Float]
  tangents : Array[Float]
  uv0 : Array[Float]
  uv1 : Array[Float]
  color0 : Array[Float]
  joints0 : Array[Int]
  weights0 : Array[Float]
  indices : Array[Int]
  positions_f32_le : Bytes
  normals_f32_le : Bytes
  tangents_f32_le : Bytes
  uv0_f32_le : Bytes
  uv1_f32_le : Bytes
  color0_f32_le : Bytes
  joints0_u16_le : Bytes
  weights0_f32_le : Bytes
  indices_u32_le : Bytes
  morph_targets : Array[V6DecodedMorphTarget]
}

///|
/// Canonical decoded mesh payload (`SWB6-073`, `SWB6-074`).
#derive(Debug, Eq)
pub(all) struct V6DecodedMesh {
  name : String
  default_morph_weights : Array[Float]
  default_morph_weights_f32_le : Bytes
  primitives : Array[V6DecodedPrimitive]
}

///|
/// Canonical decoded scene node payload with TRS, exact 4x4 matrix, bindings, and instancing (`SWB6-073`, `SWB6-079`).
#derive(Debug, Eq)
pub(all) struct V6DecodedNode {
  index : Int
  name : String
  parent : Int
  children : Array[Int]
  mesh : Int
  skin : Int
  light : Int
  has_explicit_matrix : Bool
  trs : V4NodeTrs
  matrix : Array[Float]
  matrix_f32_le : Bytes
  morph_weights : Array[Float]
  instance_count : Int
  instance_transforms : Array[V4NodeTrs]
  instance_matrices_f32_le : Bytes
}

///|
/// Canonical decoded skin payload with joints and 16-float inverse bind matrices (`SWB6-073`).
#derive(Debug, Eq)
pub(all) struct V6DecodedSkin {
  name : String
  skeleton : Int
  joints : Array[Int]
  inverse_bind_matrices : Array[Float]
  inverse_bind_matrices_f32_le : Bytes
}

///|
/// Canonical decoded animation sampler payload (`SWB6-073`).
#derive(Debug, Eq)
pub(all) struct V6DecodedAnimSampler {
  interpolation : V4Interpolation
  interpolation_str : String
  stride_floats : Int
  input_times : Array[Float]
  input_times_f32_le : Bytes
  output_values : Array[Float]
  output_values_f32_le : Bytes
}

///|
/// Canonical decoded animation channel payload (`SWB6-073`).
#derive(Debug, Eq)
pub(all) struct V6DecodedAnimChannel {
  sampler_index : Int
  target_node : Int
  path : V4AnimPath
  path_str : String
}

///|
/// Canonical decoded animation clip payload (`SWB6-073`).
#derive(Debug, Eq)
pub(all) struct V6DecodedAnimation {
  clip_id : String
  gltf_index : Int
  duration_sec : Float
  samplers : Array[V6DecodedAnimSampler]
  channels : Array[V6DecodedAnimChannel]
}

///|
/// Canonical decoded image payload carrying resolved bytes and MIME type (`SWB6-073`, `SWB6-079`).
#derive(Debug, Eq)
pub(all) struct V6DecodedImage {
  index : Int
  name : String
  mime_type : String
  uri : String
  buffer_view : Int
  byte_length : Int
  data : Bytes
}

///|
/// Complete canonical decoded asset payload exported by `v4_gltf` for `v6_bridge`
/// and runtime GPU upload without re-parsing raw GLB bytes (`SWB6-073`, `SWB6-074`, `SWB6-079`).
#derive(Debug, Eq)
pub(all) struct V6DecodedPayload {
  canonical_digest : String
  artifact_digest : String
  root_nodes : Array[Int]
  topological_order : Array[Int]
  buffer_views : Array[V6DecodedBufferView]
  meshes : Array[V6DecodedMesh]
  nodes : Array[V6DecodedNode]
  skins : Array[V6DecodedSkin]
  animations : Array[V6DecodedAnimation]
  images : Array[V6DecodedImage]
}

///|
/// Projects a `V6NormalizedAsset` to the core `V4NormalizedAsset` view for existing v4 consumers.
pub fn V6NormalizedAsset::to_v4_asset(
  self : V6NormalizedAsset,
) -> V4NormalizedAsset {
  let v4_nodes : Array[V4NormalizedNode] = Array(capacity=self.nodes.length())
  for i = 0; i < self.nodes.length(); i = i + 1 {
    let n = self.nodes[i]
    v4_nodes.push({
      index: n.index,
      name: n.name,
      parent: n.parent,
      children: n.children,
      mesh: n.mesh,
      skin: n.skin,
      trs: n.trs,
      morph_weights: n.morph_weights,
    })
  }
  let v4_meshes : Array[V4NormalizedMesh] = Array(capacity=self.meshes.length())
  for i = 0; i < self.meshes.length(); i = i + 1 {
    let m = self.meshes[i]
    let v4_prims : Array[V4NormalizedPrimitive] = Array(
      capacity=m.primitives.length(),
    )
    for pi = 0; pi < m.primitives.length(); pi = pi + 1 {
      let p = m.primitives[pi]
      let v4_morphs : Array[V4MorphTarget] = Array(
        capacity=p.morph_targets.length(),
      )
      for ti = 0; ti < p.morph_targets.length(); ti = ti + 1 {
        let mt = p.morph_targets[ti]
        v4_morphs.push({
          position_deltas: mt.position_deltas,
          normal_deltas: mt.normal_deltas,
        })
      }
      v4_prims.push({
        vertex_count: p.vertex_count,
        index_count: p.index_count,
        triangle_count: p.triangle_count,
        positions: p.positions,
        normals: p.normals,
        texcoords: p.texcoords,
        colors: p.colors,
        joints: p.joints,
        weights: p.weights,
        indices: p.indices,
        morph_targets: v4_morphs,
        bounds_min: p.bounds_min,
        bounds_max: p.bounds_max,
        is_skinned: p.is_skinned,
      })
    }
    v4_meshes.push({
      name: m.name,
      primitives: v4_prims,
      default_morph_weights: m.default_morph_weights,
    })
  }
  {
    artifact_digest: self.artifact_digest,
    scene_revision: self.scene_revision,
    profile_name: self.profile_name,
    extensions_used: self.extensions_used,
    root_nodes: self.root_nodes,
    topological_order: self.topological_order,
    nodes: v4_nodes,
    meshes: v4_meshes,
    skins: self.skins,
    clips: self.clips,
    total_vertices: self.total_vertices,
    total_triangles: self.total_triangles,
  }
}
