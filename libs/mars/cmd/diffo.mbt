///| Read a pinned evidence artifact once and verify the bytes that are parsed.
fn differential_artifact(base : String, block : @syntax.Block) -> Result[(Map[String, Json], String), String] {
  let files = block.fields.filter(fn(f) { f.key == "file" })
  guard files.length() == 1 && files[0].raw_args.length() >= 2 else {
    return Err("differential evidence needs one pinned file")
  }
  let args = files[0].raw_args
  let path = resolve_rel_path(base, args[0])
  let bytes = @fs.read_file_to_bytes(path) catch { _ => return Err("cannot read " + path) }
  if sha256_bytes_hex(bytes) != args[1] { return Err("stale differential artifact " + path) }
  let parsed = @json.parse(bytes_to_string_lossy(bytes)) catch { _ => return Err("invalid JSON in " + path) }
  guard parsed is Object(root) else { return Err("expected an evidence object in " + path) }
  Ok((root, path))
}

///| Import the counters written by diffo-core Summary::to_json. A finding is valid
/// evidence. Only the producer's claim is being imported, so it has derived scope.
fn diffo_campaign(s : Map[String, Json]) -> Result[Json, String] {
  let unit = json_str_field(s, "unit")
  guard unit != "" && s.get("pinned_commits") is Some(Object(pins)) else {
    return Err("expected a Diffo unit and pinned_commits")
  }
  for side in ["original", "lean"] {
    let hash = json_str_field(pins, side)
    if hash.length() != 40 || !is_hex64_str(hash + "000000000000000000000000") {
      return Err("expected a full pinned Git commit for " + side)
    }
  }
  guard json_int_field(s, "inputs") is Some(inputs) && inputs > 0 &&
    json_int_field(s, "classified") is Some(classified) && classified >= 0 && classified <= inputs &&
    s.get("verdicts") is Some(Object(verdicts)) &&
    s.get("findings") is Some(Object(_)) && s.get("generator_incidents") is Some(Array(generator_errors)) else {
    return Err("incomplete Diffo campaign summary")
  }
  let mut total = 0
  let mut discrepancies = 0
  let mut matches = 0
  for name, _ in verdicts {
    guard json_int_field(verdicts, name) is Some(n) && n >= 0 && n <= classified - total else {
      return Err("inconsistent Diffo verdict count")
    }
    total += n
    match name {
      "agree" => matches = n
      "both_reject" => ()
      "q_failure" | "value_mismatch" | "spec_excludes_input" | "covered_setup_rejection" => discrepancies += n
      _ => return Err("unknown Diffo verdict " + name)
    }
  }
  if total != classified { return Err("Diffo classified count differs from verdict totals") }
  let status = if discrepancies > 0 { "counterexample" } else if matches == 0 ||
    classified < inputs || !generator_errors.is_empty() { "unknown" } else { "passed" }
  Ok(Json::object({
    "unit": Json::string(unit), "scope": "derived", "status": Json::string(status),
    "inputs": Json::number(inputs.to_double()), "compared_agreements": Json::number(matches.to_double()),
    "both_refused": Json::number((classified - matches - discrepancies).to_double()),
    "discrepancies": Json::number(discrepancies.to_double()), "unclassified": Json::number((inputs - classified).to_double()),
    "producer_summary": Json::object(s),
  }))
}

///| Pairs name the compiled model action and the pinned implementation operation.
/// The adapter and its source-to-binary mapping remain inside the empirical trust boundary.
fn check_pair_inventory(inventory : Map[String, Json], base : String) -> Result[Unit, String] {
  guard json_str_field(inventory, "schema") == "mars-pairs/1" &&
    is_valid_quint_name(json_str_field(inventory, "observation")) &&
    json_str_field(inventory, "domain") != "" && json_str_field(inventory, "control") != "" &&
    inventory.get("actions") is Some(Object(actions)) && !actions.is_empty() else {
    return Err("invalid mars-pairs/1 inventory")
  }
  guard actions.get(json_str_field(inventory, "control_action")) is Some(Object(control_pair)) &&
    json_str_field(control_pair, "excluded") == "" else { return Err("missing paired control action") }
  for action, pair in actions {
    guard action != "" && pair is Object(p) else { return Err("invalid action pair") }
    if json_str_field(p, "excluded") != "" { continue }
    let source = json_str_field(p, "source")
    let sha = json_str_field(p, "sha256")
    let symbol = json_str_field(p, "symbol")
    guard source != "" && is_hex64_str(sha) && symbol != "" &&
      json_str_field(p, "definition") != "" && p.get("supplied") is Some(Array(supplied)) &&
      supplied.all(fn(x) { x is String(_) }) else { return Err("invalid pair for " + action) }
    let bytes = @fs.read_file_to_bytes(resolve_rel_path(base, source)) catch { _ => return Err("missing pair source " + source) }
    if sha256_bytes_hex(bytes) != sha ||
       !(@checker.verify_source_symbol_in_file(source, bytes_to_string_lossy(bytes), symbol) is Matched(_)) {
      return Err("stale or missing production symbol " + symbol)
    }
  }
  Ok(())
}

///| Both workers receive just the actions and their inputs. The checker keeps the
/// expected observations and compares the baseline and planted-error runs itself.
fn compare_trace(
  trace : Map[String, Json], inventory : Map[String, Json], adapter : String, temp : String,
) -> Result[(Int, Bool, Json), String] {
  let observation = json_str_field(inventory, "observation")
  guard trace.get("states") is Some(Array(states)) && !states.is_empty() &&
    inventory.get("actions") is Some(Object(pairs)) else { return Err("empty trace or pairs") }
  let steps : Array[Json] = []
  let expected : Array[Json] = []
  for state in states {
    guard state is Object(s) && s.get("mbt::actionTaken") is Some(String(action)) &&
      s.get("mbt::nondetPicks") is Some(Object(picks)) && s.get(observation) is Some(value) &&
      pairs.get(action) is Some(Object(pair)) && json_str_field(pair, "excluded") == "" else {
      return Err("trace uses an unpaired action or lacks its observation")
    }
    steps.push(Json::object({"mbt::actionTaken": Json::string(action), "mbt::nondetPicks": Json::object(picks)}))
    expected.push(value)
  }
  let req = temp + "/actions.json"
  @fs.write_string_to_file(req, Json::object({"states": Json::array(steps)}).stringify()) catch {
    _ => return Err("cannot stage differential inputs")
  }
  let mut killed_at = -1
  for mode in ["baseline", "control"] {
    let (rc, out, _) = run_capture([adapter, req, mode], temp, [])
    if rc != 0 { return Err("adapter incident during " + mode) }
    let reply = @json.parse(bytes_to_string_lossy(out)) catch { _ => return Err("adapter returned invalid JSON") }
    guard reply is Array(xs) && xs.length() == expected.length() else {
      return Err("adapter must return one observation per action")
    }
    for i, x in xs {
      if x != expected[i] {
        if mode == "baseline" { return Err("disagreement at step " + i.to_string() + ": observed " + x.stringify() + ", expected " + expected[i].stringify()) }
        guard steps[i] is Object(step) &&
          json_str_field(step, "mbt::actionTaken") == json_str_field(inventory, "control_action") else {
          return Err("control diverged before reaching its named action")
        }
        killed_at = i
        break
      }
    }
  }
  Ok((steps.length(), killed_at >= 0, Json::object({
    "observation": Json::string(observation), "inputs": Json::array(steps),
    "first_control_divergence": if killed_at < 0 { Json::null() } else { Json::number(killed_at.to_double()) },
  })))
}
