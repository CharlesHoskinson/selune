///|
/// Blackbox cross-target determinism and public API tests for `hoskinson/silverfire_cat`:
/// verifies exact 4-target (`native`, `wasm`, `wasm-gc`, `js`) identical SHA-256 digests
/// across canonical `silverfire.cat.v1` JSON envelopes and integer-coordinate Midnight &
/// Vellum SVGs, plus public combinator and `protocol_vocab` bridge soundness.

///|
test "blackbox 4-target determinism: all 8 presets produce identical canonical JSON and integer-only SVG digests" {
  let presets = match @silverfire_cat.all_atlas_presets() {
    Ok(ps) => ps
    Err(e) => fail("all_atlas_presets failed: " + e.message())
  }
  assert_eq(presets.length(), 9)

  // Verify every preset produces valid canonical JSON + Midnight & Vellum SVGs
  // with constant-time digest agreement against re-encoding
  for p in presets {
    let j1 = @silverfire_cat.encode_diagram_json(p.diagram, overlays=p.overlays)
    let j2 = @silverfire_cat.encode_diagram_json(p.diagram, overlays=p.overlays)
    let d1 = @silverfire_cat.sha256_bytes(j1)
    let d2 = @silverfire_cat.sha256_bytes(j2)
    assert_true(@silverfire_cat.ct_digests_equal(d1, d2))
    assert_true(@silverfire_cat.is_valid_sha256_hex(p.diagram.semantic_digest().to_hex()))

    let svg_mid = @silverfire_cat.render_svg(
      p.diagram,
      @silverfire_cat.Theme::Midnight,
      overlays=p.overlays,
    )
    let svg_vel = @silverfire_cat.render_svg(
      p.diagram,
      @silverfire_cat.Theme::Vellum,
      overlays=p.overlays,
    )
    assert_true(svg_mid.has_prefix("<svg "))
    assert_true(svg_vel.has_prefix("<svg "))
    assert_true(svg_mid != svg_vel)
  }

  // Verify full atlas JSON export and pin exact 4-target (native/wasm/wasm-gc/js) SHA-256 digest!
  // Includes canonical JSON + integer-only Midnight & Vellum SVG SHA-256 hashes for all 8 presets.
  let atlas_json = @silverfire_cat.export_atlas_presets_json()
  let atlas_digest : @silverfire_cat.Digest32 = @silverfire_cat.sha256_utf8(atlas_json)
  assert_eq(
    atlas_digest.to_hex(),
    "e0880e20b7f0d9b5d88211962d3e202eb4cede40a212d1850f141df05f2a4c61",
  )
  assert_true(atlas_json.contains("\"count\":9"))
  assert_true(atlas_json.contains("ecdsa-adt-universal"))
  assert_true(atlas_json.contains("ecdsa-smc-custody"))
  assert_true(atlas_json.contains("conway-ratify-functor"))

  // Pin individual cross-target Midnight & Vellum SVG digests for representative Universal, SMC, Commutative, Assurance & Functor presets
  let pinned_svg_checks : Array[(String, String, String)] = [
    (
      "ecdsa-adt-universal",
      "6fc2e5dcca67779b8ca2f7e532c01d97c69c57e94157c88e26847096e6db4139",
      "22c72bfbebbb11db1d9936424e019225152a04886a65d955722104174fdf5bb4",
    ),
    (
      "ecdsa-smc-custody",
      "51fd0776896bc25737155b739bad2041c7397704e7873445df43f8bef4b2a101",
      "d6793f94e8d7ea62b95c2581fe09caf76edfae02d61c8ecf272ec91d0461faea",
    ),
    (
      "ecdsa-projective-rcb",
      "31afe4d31601be52361454183df16a1892ed18dfdcd1c334b525ab886afeebad",
      "25ed46e2e9d8cc65c549c3f6ee5333f2274bf5e88918cc6e1b70f11f0352f2ae",
    ),
    (
      "ecdsa-assurance-lanes",
      "2fded9319bd11cd9dbfc6fe185c293f871a9ad3bdd5e94f7d53a91899152d884",
      "d0dfca0aa78aa0e46846829a6075745530c00653190e78c7dd3e603f9fd17d9a",
    ),
    (
      "bls-bilinear-pairing",
      "1cbf3343edd71f1e6c84dda7e612308fa37df99e71baa0e1040d6b6b1d630b17",
      "8394aad16a738f7cc910e58e43fbabb233e828ae6458abe98f5c0beb6d574b67",
    ),
    (
      "conway-ratify-functor",
      "63d1f3b7846b3726d4dd79434ea15007a0e0558056a61b852dfda04f5dc2f42a",
      "30131ed4dd68148502d910c8866125754b783bcf286816343c94a7dcb6d79e44",
    ),
  ]
  for row in pinned_svg_checks {
    let (pid, exp_mid, exp_vel) = row
    assert_eq(
      @silverfire_cat.sha256_utf8_hex(@silverfire_cat.render_preset_svg(pid, "midnight", "")),
      exp_mid,
    )
    assert_eq(
      @silverfire_cat.sha256_utf8_hex(@silverfire_cat.render_preset_svg(pid, "vellum", "")),
      exp_vel,
    )
  }

  let list_json = @silverfire_cat.list_presets_json()
  assert_true(list_json.contains("\"count\":9"))
  assert_true(list_json.contains("bls-bilinear-pairing"))
  assert_true(list_json.contains("schnorr-sigma-fork"))
}

///|
test "blackbox fluent SMC combinators and public bridge API" {
  let p_a = @silverfire_cat.CatPort::make(
    "A",
    @silverfire_cat.TypeExpr::Atom("A"),
    @silverfire_cat.WireDiscipline::Linear,
    visibility=@silverfire_cat.Visibility::Secret,
  )
  let p_b = @silverfire_cat.CatPort::make(
    "B",
    @silverfire_cat.TypeExpr::Atom("B"),
    @silverfire_cat.WireDiscipline::Cartesian,
    visibility=@silverfire_cat.Visibility::Public,
  )
  let box_f = @silverfire_cat.morphism_box(
    "f",
    "f",
    "op.f",
    ["rail_a"],
    [p_a],
    [p_b],
    declassifies=true,
  )
  let box_id = @silverfire_cat.id_diagram([p_b])
  let composed = match @silverfire_cat.seq(box_f, box_id) {
    Ok(d) => d
    Err(e) => fail("seq failed: " + e.message())
  }
  let valid = match @silverfire_cat.validate_string_diagram(composed) {
    Ok(v) => v
    Err(e) => fail("validate failed: " + e.message())
  }
  assert_eq(valid.state_rail_schedules().length(), 1)
  assert_eq(valid.state_rail_schedules()[0].rail_name, "rail_a")

  // Blackbox SF-CAT-01: external package mutating caller input & getter nested arrays cannot tamper validated state!
  let orig_hex = valid.semantic_digest().to_hex()
  let orig_svg = @silverfire_cat.render_svg(
    @silverfire_cat.ValidatedDiagram::String(valid),
    @silverfire_cat.Theme::Midnight,
  )
  composed.cells.clear()
  composed.wires.clear()
  let getter_copy = valid.diagram()
  getter_copy.cells.clear()
  getter_copy.inputs.clear()
  assert_eq(valid.semantic_digest().to_hex(), orig_hex)
  assert_eq(valid.diagram().cells.length(), 1)
  assert_eq(
    @silverfire_cat.render_svg(
      @silverfire_cat.ValidatedDiagram::String(valid),
      @silverfire_cat.Theme::Midnight,
    ),
    orig_svg,
  )
}

///|
test "blackbox Part B: render_preset_svg_ex width-budget reflow & dual-mode parity" {
  for budget in [0, 1152, 672, 280] {
    let svg_in = @silverfire_cat.render_preset_svg_ex(
      "ecdsa-smc-custody",
      "midnight",
      "",
      budget,
      "bb-" + budget.to_string(),
      true,
    )
    let svg_dl = @silverfire_cat.render_preset_svg_ex(
      "ecdsa-smc-custody",
      "vellum",
      "",
      budget,
      "bb-" + budget.to_string(),
      false,
    )
    assert_true(!svg_in.contains("<style>"))
    assert_true(!svg_in.contains(" style=\""))
    assert_true(svg_in.contains("data-sf-reflow=\"1\""))
    assert_true(svg_dl.contains("<style>#sf-"))
    if budget > 0 {
      assert_true(svg_in.contains("width=\"" + budget.to_string() + "\""))
      assert_true(svg_dl.contains("width=\"" + budget.to_string() + "\""))
    }
  }
}
