///|
/// Versioned data packs with full pre-activation schema and cross-reference validation
/// (`SC3-C-009`, `SC3-A-004`, `SC3-A-007`).

///|
pub const SUPPORTED_DATAPACK_SCHEMA_VERSION : Int32 = 1

///|
#derive(Eq, Debug)
pub(all) struct PackBlockDef {
  id : Int32
  name : String
  solid : Bool
  hardness_ms : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct PackItemDef {
  id : Int32
  name : String
  max_stack : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct PackRecipeIngredient {
  item : String
  count : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct PackRecipeDef {
  id : String
  inputs : Array[PackRecipeIngredient]
  output_item : String
  output_count : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct PackCreatureDef {
  id : String
  biomes : Array[String]
  min_light : Int32
  max_light : Int32
  lunar_phases : Array[Int32]
}

///|
#derive(Eq, Debug)
pub(all) struct PackLootEntry {
  item : String
  weight : Int32
  min_count : Int32
  max_count : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct PackLootTableDef {
  id : String
  entries : Array[PackLootEntry]
}

///|
pub struct DataPack {
  id : String
  schema_version : Int32
  digest : String
  blocks : Array[PackBlockDef]
  items : Array[PackItemDef]
  recipes : Array[PackRecipeDef]
  creatures : Array[PackCreatureDef]
  loot_tables : Array[PackLootTableDef]
  biomes : BiomeTable
  density : DensityGraph
  structures : Array[StructureDef]
}

///|
pub fn DataPack::pack_id(self : DataPack) -> String {
  self.id
}

///|
pub fn DataPack::version(self : DataPack) -> Int32 {
  self.schema_version
}

///|
pub fn DataPack::pack_digest(self : DataPack) -> String {
  self.digest
}

///|
pub fn DataPack::has_block(self : DataPack, name : String) -> Bool {
  for b in self.blocks {
    if b.name == name {
      return true
    }
  }
  false
}

///|
pub fn DataPack::has_recipe(self : DataPack, id : String) -> Bool {
  for r in self.recipes {
    if r.id == id {
      return true
    }
  }
  false
}

///|
pub fn DataPack::density_graph(self : DataPack) -> DensityGraph {
  self.density
}

///|
pub fn DataPack::biome_table(self : DataPack) -> BiomeTable {
  self.biomes
}

///|
pub fn DataPack::structure_defs(self : DataPack) -> Array[StructureDef] {
  self.structures
}

///|
fn parse_climate_json(j : Json, ctx : String) -> Result[Climate, PackError] {
  let obj = match j {
    Object(o) => o
    _ => return Err(InvalidField(ctx))
  }
  let continentalness = match json_get_int(obj, "continentalness") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let erosion = match json_get_int(obj, "erosion") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let peaks = match json_get_int(obj, "peaks") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let temperature = match json_get_int(obj, "temperature") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let humidity = match json_get_int(obj, "humidity") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let depth = match json_get_int(obj, "depth") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok({ continentalness, erosion, peaks, temperature, humidity, depth })
}

///|
fn parse_biomes_json(j : Json) -> Result[BiomeTable, PackError] {
  let arr = match j {
    Array(a) => a
    _ => return Err(InvalidField("biomes"))
  }
  if arr.is_empty() {
    return Err(EmptyBiomeTable)
  }
  let entries : Array[BiomeTableEntry] = []
  let seen_ids : Map[Int32, Bool] = Map([])
  for i in 0..<arr.length() {
    let obj = match arr[i] {
      Object(o) => o
      _ => return Err(InvalidField("biomes[" + i.to_string() + "]"))
    }
    let id = match json_get_int(obj, "id") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if seen_ids.contains(id) {
      return Err(InvalidField("duplicate biome id: " + id.to_string()))
    }
    seen_ids[id] = true
    let name = match json_get_string(obj, "name") {
      Ok(s) =>
        if s.is_empty() {
          return Err(InvalidField("biomes[" + i.to_string() + "].name"))
        } else {
          s
        }
      Err(e) => return Err(e)
    }
    let target_json = match obj.get("target") {
      Some(t) => t
      None => return Err(MissingField("biomes[" + i.to_string() + "].target"))
    }
    let target = match parse_climate_json(target_json, "biomes.target") {
      Ok(c) => c
      Err(e) => return Err(e)
    }
    entries.push({ id: BiomeId(id), name, target })
  }
  Ok({ entries, })
}

///|
fn parse_structures_json(j : Json) -> Result[Array[StructureDef], PackError] {
  let arr = match j {
    Array(a) => a
    _ => return Err(InvalidField("structures"))
  }
  let out : Array[StructureDef] = []
  for i in 0..<arr.length() {
    let obj = match arr[i] {
      Object(o) => o
      _ => return Err(InvalidField("structures[" + i.to_string() + "]"))
    }
    let kind = match json_get_int(obj, "kind") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let name = match json_get_string(obj, "name") {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let spacing = match json_get_int(obj, "spacing") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let separation = match json_get_int(obj, "separation") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let allowed_biomes : Array[BiomeId] = []
    match obj.get("allowed_biomes") {
      Some(Array(barr)) =>
        for b in barr {
          match b {
            Number(n, ..) => {
              let bi = n.to_int()
              if bi.to_double() != n {
                return Err(InvalidField("structures.allowed_biomes"))
              }
              allowed_biomes.push(BiomeId(bi))
            }
            _ => return Err(InvalidField("structures.allowed_biomes"))
          }
        }
      Some(_) => return Err(InvalidField("structures.allowed_biomes"))
      None => return Err(MissingField("structures.allowed_biomes"))
    }
    let def : StructureDef = { kind, name, spacing, separation, allowed_biomes }
    match validate_structure_def(def) {
      Ok(_) => out.push(def)
      Err(e) => return Err(e)
    }
  }
  Ok(out)
}

///|
/// Parse and strictly validate a versioned `DataPack` from a `Json` manifest.
/// All schema, density graph, biome table, structure biome list, and item/recipe/loot
/// cross-reference checks must pass before a `DataPack` is returned.
pub fn DataPack::from_json(manifest : Json) -> Result[DataPack, PackError] {
  let obj = match manifest {
    Object(o) => o
    _ => return Err(InvalidJson("datapack manifest must be a JSON object"))
  }
  let id = match json_get_string(obj, "id") {
    Ok(s) =>
      if s.is_empty() {
        return Err(InvalidField("id"))
      } else {
        s
      }
    Err(e) => return Err(e)
  }
  let schema_version = match json_get_int(obj, "schema_version") {
    Ok(v) =>
      if v != SUPPORTED_DATAPACK_SCHEMA_VERSION {
        return Err(UnsupportedSchemaVersion(v))
      } else {
        v
      }
    Err(e) => return Err(e)
  }

  // Parse blocks
  let blocks : Array[PackBlockDef] = []
  let block_names : Map[String, Bool] = Map([])
  match obj.get("blocks") {
    Some(Array(barr)) =>
      for i in 0..<barr.length() {
        let bobj = match barr[i] {
          Object(o) => o
          _ => return Err(InvalidField("blocks[" + i.to_string() + "]"))
        }
        let bid = match json_get_int(bobj, "id") {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let bname = match json_get_string(bobj, "name") {
          Ok(s) =>
            if s.is_empty() {
              return Err(InvalidField("blocks[" + i.to_string() + "].name"))
            } else {
              s
            }
          Err(e) => return Err(e)
        }
        if block_names.contains(bname) {
          return Err(InvalidField("duplicate block name: " + bname))
        }
        let solid = match bobj.get("solid") {
          Some(True) => true
          Some(False) => false
          None => true
          Some(_) => return Err(InvalidField("blocks[" + i.to_string() + "].solid"))
        }
        let hardness_ms = match bobj.get("hardness_ms") {
          Some(Number(n, ..)) => {
            let h = n.to_int()
            if h.to_double() != n || h < 0 {
              return Err(InvalidField("blocks[" + i.to_string() + "].hardness_ms"))
            }
            h
          }
          None => 500
          Some(_) => return Err(InvalidField("blocks[" + i.to_string() + "].hardness_ms"))
        }
        block_names[bname] = true
        blocks.push({ id: bid, name: bname, solid, hardness_ms })
      }
    Some(_) => return Err(InvalidField("blocks"))
    None => return Err(MissingField("blocks"))
  }

  // Parse items
  let items : Array[PackItemDef] = []
  let known_items : Map[String, Bool] = Map([])
  match obj.get("items") {
    Some(Array(iarr)) =>
      for i in 0..<iarr.length() {
        let iobj = match iarr[i] {
          Object(o) => o
          _ => return Err(InvalidField("items[" + i.to_string() + "]"))
        }
        let iid = match json_get_int(iobj, "id") {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let iname = match json_get_string(iobj, "name") {
          Ok(s) =>
            if s.is_empty() {
              return Err(InvalidField("items[" + i.to_string() + "].name"))
            } else {
              s
            }
          Err(e) => return Err(e)
        }
        if known_items.contains(iname) {
          return Err(InvalidField("duplicate item name: " + iname))
        }
        let max_stack = match iobj.get("max_stack") {
          Some(Number(n, ..)) => {
            let ms = n.to_int()
            if ms.to_double() != n || ms <= 0 {
              return Err(InvalidField("items[" + i.to_string() + "].max_stack"))
            }
            ms
          }
          None => 64
          Some(_) => return Err(InvalidField("items[" + i.to_string() + "].max_stack"))
        }
        known_items[iname] = true
        items.push({ id: iid, name: iname, max_stack })
      }
    Some(_) => return Err(InvalidField("items"))
    None => return Err(MissingField("items"))
  }

  // Parse recipes and validate every referenced item exists in `items`.
  let recipes : Array[PackRecipeDef] = []
  match obj.get("recipes") {
    Some(Array(rarr)) =>
      for i in 0..<rarr.length() {
        let robj = match rarr[i] {
          Object(o) => o
          _ => return Err(InvalidField("recipes[" + i.to_string() + "]"))
        }
        let rid = match json_get_string(robj, "id") {
          Ok(s) =>
            if s.is_empty() {
              return Err(InvalidField("recipes[" + i.to_string() + "].id"))
            } else {
              s
            }
          Err(e) => return Err(e)
        }
        let inputs : Array[PackRecipeIngredient] = []
        match robj.get("inputs") {
          Some(Array(in_arr)) => {
            if in_arr.is_empty() {
              return Err(InvalidField("recipes[" + i.to_string() + "].inputs"))
            }
            for ing in in_arr {
              let ing_obj = match ing {
                Object(o) => o
                _ => return Err(InvalidField("recipes[" + i.to_string() + "].inputs"))
              }
              let item_name = match json_get_string(ing_obj, "item") {
                Ok(s) => s
                Err(e) => return Err(e)
              }
              if !known_items.contains(item_name) {
                return Err(UnknownItem(item_name))
              }
              let count = match json_get_int(ing_obj, "count") {
                Ok(c) =>
                  if c <= 0 {
                    return Err(InvalidField("recipes.inputs.count"))
                  } else {
                    c
                  }
                Err(e) => return Err(e)
              }
              inputs.push({ item: item_name, count })
            }
          }
          Some(_) => return Err(InvalidField("recipes[" + i.to_string() + "].inputs"))
          None => return Err(MissingField("recipes[" + i.to_string() + "].inputs"))
        }
        let output_item = match json_get_string(robj, "output_item") {
          Ok(s) => s
          Err(e) => return Err(e)
        }
        if !known_items.contains(output_item) {
          return Err(UnknownItem(output_item))
        }
        let output_count = match json_get_int(robj, "output_count") {
          Ok(c) =>
            if c <= 0 {
              return Err(InvalidField("recipes.output_count"))
            } else {
              c
            }
          Err(e) => return Err(e)
        }
        recipes.push({ id: rid, inputs, output_item, output_count })
      }
    Some(_) => return Err(InvalidField("recipes"))
    None => return Err(MissingField("recipes"))
  }

  // Parse optional creatures
  let creatures : Array[PackCreatureDef] = []
  match obj.get("creatures") {
    Some(Array(carr)) =>
      for i in 0..<carr.length() {
        let cobj = match carr[i] {
          Object(o) => o
          _ => return Err(InvalidField("creatures[" + i.to_string() + "]"))
        }
        let cid = match json_get_string(cobj, "id") {
          Ok(s) => s
          Err(e) => return Err(e)
        }
        let cbiomes : Array[String] = []
        match cobj.get("biomes") {
          Some(Array(ba)) =>
            for b in ba {
              match b {
                String(s) => cbiomes.push(s)
                _ => return Err(InvalidField("creatures.biomes"))
              }
            }
          Some(_) => return Err(InvalidField("creatures.biomes"))
          None => return Err(MissingField("creatures.biomes"))
        }
        if cbiomes.is_empty() {
          return Err(InvalidField("creatures.biomes"))
        }
        let min_light = match json_get_int(cobj, "min_light") {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let max_light = match json_get_int(cobj, "max_light") {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let phases : Array[Int32] = []
        match cobj.get("lunar_phases") {
          Some(Array(pa)) =>
            for p in pa {
              match p {
                Number(n, ..) => {
                  let pi = n.to_int()
                  if pi.to_double() != n || pi < 0 || pi > 7 {
                    return Err(InvalidField("creatures.lunar_phases"))
                  }
                  phases.push(pi)
                }
                _ => return Err(InvalidField("creatures.lunar_phases"))
              }
            }
          Some(_) => return Err(InvalidField("creatures.lunar_phases"))
          None => return Err(MissingField("creatures.lunar_phases"))
        }
        if phases.is_empty() {
          return Err(InvalidField("creatures.lunar_phases"))
        }
        creatures.push({
          id: cid,
          biomes: cbiomes,
          min_light,
          max_light,
          lunar_phases: phases,
        })
      }
    Some(_) => return Err(InvalidField("creatures"))
    None => ()
  }

  // Parse optional loot_tables and validate all item references.
  let loot_tables : Array[PackLootTableDef] = []
  match obj.get("loot_tables") {
    Some(Array(larr)) =>
      for i in 0..<larr.length() {
        let lobj = match larr[i] {
          Object(o) => o
          _ => return Err(InvalidField("loot_tables[" + i.to_string() + "]"))
        }
        let lid = match json_get_string(lobj, "id") {
          Ok(s) => s
          Err(e) => return Err(e)
        }
        let entries : Array[PackLootEntry] = []
        match lobj.get("entries") {
          Some(Array(earr)) =>
            for e in earr {
              let eobj = match e {
                Object(o) => o
                _ => return Err(InvalidField("loot_tables.entries"))
              }
              let item = match json_get_string(eobj, "item") {
                Ok(s) => s
                Err(err) => return Err(err)
              }
              if !known_items.contains(item) {
                return Err(UnknownItem(item))
              }
              let weight = match json_get_int(eobj, "weight") {
                Ok(w) =>
                  if w <= 0 {
                    return Err(InvalidField("loot_tables.entries.weight"))
                  } else {
                    w
                  }
                Err(err) => return Err(err)
              }
              let min_count = match json_get_int(eobj, "min_count") {
                Ok(v) => v
                Err(err) => return Err(err)
              }
              let max_count = match json_get_int(eobj, "max_count") {
                Ok(v) => v
                Err(err) => return Err(err)
              }
              if min_count < 0 || max_count < min_count {
                return Err(InvalidField("loot_tables.entries.count_range"))
              }
              entries.push({ item, weight, min_count, max_count })
            }
          Some(_) => return Err(InvalidField("loot_tables.entries"))
          None => return Err(MissingField("loot_tables.entries"))
        }
        loot_tables.push({ id: lid, entries })
      }
    Some(_) => return Err(InvalidField("loot_tables"))
    None => ()
  }

  // Parse optional biomes (non-empty if provided).
  let biomes = match obj.get("biomes") {
    Some(bj) =>
      match parse_biomes_json(bj) {
        Ok(t) => t
        Err(e) => return Err(e)
      }
    None => default_biome_table()
  }

  // Parse optional density graph (rejects cycles & unknown nodes before activation).
  let density = match obj.get("density") {
    Some(dj) =>
      match DensityGraph::from_json(dj) {
        Ok(g) => g
        Err(e) => return Err(e)
      }
    None => DensityGraph::default_overworld(0UL)
  }

  // Parse optional structures (rejects empty biome lists before activation).
  let structures = match obj.get("structures") {
    Some(sj) =>
      match parse_structures_json(sj) {
        Ok(s) => s
        Err(e) => return Err(e)
      }
    None => default_structure_defs()
  }

  let digest = sha256_utf8_hex(manifest.stringify())
  Ok({
    id,
    schema_version,
    digest,
    blocks,
    items,
    recipes,
    creatures,
    loot_tables,
    biomes,
    density,
    structures,
  })
}

///|
/// Parse a JSON string and validate it as a `DataPack`.
pub fn DataPack::from_json_str(raw : String) -> Result[DataPack, PackError] {
  let parsed = @json.parse(raw) catch {
    e => return Err(InvalidJson(e.to_string()))
  }
  DataPack::from_json(parsed)
}

///|
/// Transactional data-pack activator: leaves the active pack untouched when validation fails.
pub struct DataPackRegistry {
  mut active : DataPack?
}

///|
pub fn DataPackRegistry::new() -> DataPackRegistry {
  { active: None }
}

///|
pub fn DataPackRegistry::active_pack(self : DataPackRegistry) -> DataPack? {
  self.active
}

///|
pub fn DataPackRegistry::try_activate(
  self : DataPackRegistry,
  manifest : Json,
) -> Result[Unit, PackError] {
  match DataPack::from_json(manifest) {
    Ok(pack) => {
      self.active = Some(pack)
      Ok(())
    }
    Err(e) => Err(e)
  }
}
