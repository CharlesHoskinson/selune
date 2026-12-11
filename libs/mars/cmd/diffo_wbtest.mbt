///|
test "Diffo ingestion keeps one-sided refusals, unknowns and incidents apart" {
  let parse = fn(counts : String, inputs : Int) -> Map[String, Json] {
    let json = @json.parse(counts) catch { _ => abort("bad fixture") }
    let rev = "dfacd5969fbc982d9361dc214cfa625b27031116"
    { "unit": "toggle", "pinned_commits": Json::object({"original": Json::string(rev), "lean": Json::string(rev)}),
      "verdicts": json, "inputs": Json::number(inputs.to_double()), "classified": 2,
      "findings": Json::object({}), "generator_incidents": Json::array([]) }
  }
  for (counts, inputs, want) in [
    ("{\"agree\":2}", 2, "passed"),
    ("{\"agree\":1,\"spec_excludes_input\":1}", 2, "counterexample"),
    ("{\"both_reject\":2}", 2, "unknown"),
    ("{\"agree\":2}", 3, "unknown"),
  ] {
    guard diffo_campaign(parse(counts, inputs)) is Ok(Object(r)) else { fail("expected import") }
    assert_eq(json_str_field(r, "status"), want)
  }
  assert_true(diffo_campaign(parse("{\"agree\":3}", 2)) is Err(_))
  assert_true(diffo_campaign(parse("{\"unknown_kind\":2}", 2)) is Err(_))
}
