///|
/// JS/Node whitebox test proving ALL 59/59 real Blender 5.3.0 `.glb` files staged in
/// `games/selunecraft/web/assets/models/` parse cleanly through pure-MoonBit `parse_glb`
/// with exact triangle-count parity (`SWB3-077`).

///|
extern "js" fn js_read_59_models_dir() -> String =
  #| () => {
  #|   try {
  #|     const fs = require("node:fs");
  #|     const path = require("node:path");
  #|     const candidates = [
  #|       path.resolve("..", "..", "games", "selunecraft", "web", "assets", "models"),
  #|       path.resolve("games", "selunecraft", "web", "assets", "models"),
  #|       "/home/charl/code/selune/games/selunecraft/web/assets/models",
  #|     ];
  #|     for (const d of candidates) {
  #|       if (fs.existsSync(path.join(d, "manifest.json"))) return d;
  #|     }
  #|     return "";
  #|   } catch (_) { return ""; }
  #| }

///|
extern "js" fn js_read_text_file(p : String) -> String =
  #| (p) => require("node:fs").readFileSync(p, "utf8")

///|
extern "js" fn js_read_binary_file(p : String) -> Bytes =
  #| (p) => new Uint8Array(require("node:fs").readFileSync(p))

///|
test "SWB3-077 parse all 59 real Blender 5.3.0 GLB files on disk with zero errors and exact triangle parity" {
  let dir = js_read_59_models_dir()
  assert_true(!dir.is_empty())
  let raw_manifest = js_read_text_file("\{dir}/manifest.json")
  let root = @json.parse(raw_manifest) catch {
    _ => abort("manifest.json parse failed")
  }
  let models = match root {
    Object(m) =>
      match m.get("models") {
        Some(Array(arr)) => arr
        _ => abort("manifest missing models array")
      }
    _ => abort("manifest root not object")
  }
  assert_eq(models.length(), 59)
  let mut parsed_count = 0
  let mut total_bytes = 0
  for item in models {
    match item {
      Object(entry) => {
        let file = match entry.get("file") {
          Some(String(s)) => s
          _ => abort("missing file")
        }
        let expected_tris = match entry.get("triangles") {
          Some(Number(n, ..)) => n.to_int()
          _ => abort("missing triangles")
        }
        let expected_size = match entry.get("size_bytes") {
          Some(Number(n, ..)) => n.to_int()
          _ => abort("missing size_bytes")
        }
        let glb_bytes = js_read_binary_file("\{dir}/\{file}")
        assert_eq(glb_bytes.length(), expected_size)
        total_bytes = total_bytes + glb_bytes.length()
        let parsed = match parse_glb(glb_bytes) {
          Ok(a) => a
          Err(_) => abort("parse_glb failed on \{file}")
        }
        assert_eq(parsed.total_triangles, expected_tris)
        assert_true(parsed.meshes.length() >= 1)
        assert_eq(parsed.mesh_prim_ranges.length() > 0, true)
        parsed_count = parsed_count + 1
      }
      _ => abort("model entry not object")
    }
  }
  assert_eq(parsed_count, 59)
  assert_eq(total_bytes, 758064)
}
