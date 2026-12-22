///|
test "checklist anchors agree with the published DrWatt vectors" {
  for v in @identity.published_conformance_vectors() {
    let md = "### " + v.heading + "\n"
    assert_true(md_has_anchor(md, v.expected_slug))
    assert_false(md_has_anchor(md, v.expected_slug + "-changed"))
  }
}
