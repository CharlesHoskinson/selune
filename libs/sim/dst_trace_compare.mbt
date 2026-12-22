///|
const MAX_RECORDING_CHARS : Int32 = 33554432

///|
/// A saved run: a `selune-dst-trace/1` file or an older summary report. The
/// settings are the ones to replay. `assumed` lists settings that the file
/// does not state.
pub struct DstRecording {
  schedule_seed : UInt64
  mutant : DstMutant
  faults : FaultConfig
  check_liveness : Bool
  max_quiescence_steps : Int32
  revision : String?
  assumed : Array[String]
  priv steps : Array[Json]?
  priv truncated : Bool
  priv summary : Map[String, Json]
}

///|
/// The first difference. `step` is `None` for a field of the run summary.
#derive(Eq, Debug)
pub(all) struct DstDifference {
  step : Int32?
  operation : String
  field : String
  expected : String
  observed : String
}

///|
/// `unknown` lists what the recording or the replay does not show.
#derive(Eq, Debug)
pub(all) struct DstComparison {
  compared : Array[String]
  unknown : Array[String]
  difference : DstDifference?
}

///|
/// True only if nothing differs and nothing is unknown.
pub fn DstComparison::is_complete_match(self : DstComparison) -> Bool {
  self.difference is None && self.unknown.is_empty()
}

///|
/// Reads a trace, a `dst-one` report or a `dst-mutant` report.
pub fn parse_dst_recording(raw : String) -> Result[DstRecording, String] {
  if raw.length() > MAX_RECORDING_CHARS {
    return Err("recording is too large")
  }
  let root = @json.parse(raw) catch {
    e => return Err("recording is not valid JSON: " + @debug.to_string(e))
  }
  guard root is Object(root) else {
    return Err("recording is not a JSON object")
  }
  let (summary, is_trace) = match root.get("schema") {
    Some(String(schema)) =>
      if schema == DST_TRACE_SCHEMA {
        (root.get("schedule"), true)
      } else if schema == "moonbit-dst-schedule/1" {
        (root.get("schedule"), false)
      } else if schema == "moonbit-dst-mutant-report/1" {
        (root.get("single_seed_replay"), false)
      } else {
        return Err("not a recording of one schedule: " + schema)
      }
    _ => return Err("recording has no schema")
  }
  let summary : Map[String, Json] = match summary {
    Some(Object(m)) => m
    None | Some(Null) if is_trace => Map([])
    _ => return Err("recording has no schedule summary")
  }
  let settings = if is_trace { root } else { summary }
  let schedule_seed = match settings.get("schedule_seed") {
    Some(String(text)) =>
      @string.parse_uint64(text) catch {
        _ => return Err("invalid schedule_seed: " + text)
      }
    _ => return Err("recording has no schedule_seed")
  }
  let mutant = match settings.get("mutant") {
    Some(String(name)) =>
      match parse_dst_mutant(name) {
        Ok(m) => m
        Err(e) => return Err(e)
      }
    _ => return Err("recording has no mutant setting")
  }
  let assumed : Array[String] = []
  let faults = match decode_faults(root.get("faults"), assumed) {
    Ok(f) => f
    Err(e) => return Err(e)
  }
  let check_liveness = match root.get("check_liveness") {
    Some(True) => true
    Some(False) => false
    None | Some(Null) => {
      assumed.push("check_liveness (assumed true)")
      true
    }
    _ => return Err("invalid check_liveness")
  }
  let max_quiescence_steps = match root.get("max_quiescence_steps") {
    None | Some(Null) => {
      assumed.push("max_quiescence_steps (assumed 64)")
      64
    }
    Some(value) =>
      match bounded_int(value, MAX_TRACE_STEPS) {
        Some(n) => n
        None => return Err("invalid max_quiescence_steps")
      }
  }
  let revision = match root.get("revision") {
    Some(String(r)) if r != "" && r != "unknown" => Some(r)
    _ => None
  }
  let steps = match root.get("steps") {
    Some(Array(items)) if is_trace => Some(items)
    None | Some(Null) => None
    _ if !is_trace => None
    _ => return Err("invalid steps")
  }
  Ok({
    schedule_seed,
    mutant,
    faults,
    check_liveness,
    max_quiescence_steps,
    revision,
    assumed,
    steps,
    truncated: !(root.get("truncated") is Some(False)),
    summary,
  })
}

///|
fn bounded_int(value : Json, max : Int32) -> Int32? {
  match value {
    Number(n, ..) if n >= 0.0 && n <= max.to_double() => {
      let i = n.to_int()
      if i.to_double() == n {
        Some(i)
      } else {
        None
      }
    }
    _ => None
  }
}

///|
fn decode_faults(
  value : Json?,
  assumed : Array[String],
) -> Result[FaultConfig, String] {
  let fields : Map[String, Json] = match value {
    Some(Object(m)) => m
    None | Some(Null) => Map([])
    _ => return Err("invalid faults")
  }
  let values : Array[Int32] = []
  for field in fault_fields(FaultConfig::adversarial()) {
    let (name, default) = field
    match fields.get(name) {
      None | Some(Null) => {
        assumed.push("faults.\{name} (assumed \{default})")
        values.push(default)
      }
      Some(item) =>
        match bounded_int(item, 10000) {
          Some(n) => values.push(n)
          None => return Err("invalid faults.\{name}")
        }
    }
  }
  Ok({
    worker_crash_bps: values[0],
    test_timeout_bps: values[1],
    reorder_bps: values[2],
    midflight_caller_bps: values[3],
    stale_evidence_attack_bps: values[4],
    cancel_bps: values[5],
    lease_expire_bps: values[6],
  })
}

///|
/// Runs the saved seed and settings on the current simulator.
pub fn DstRecording::replay(
  self : DstRecording,
  revision~ : String = "unknown",
) -> DstTrace {
  record_dst_schedule(
    self.schedule_seed,
    self.faults,
    mutant=self.mutant,
    check_liveness=self.check_liveness,
    max_quiescence_steps=self.max_quiescence_steps,
    revision~,
  )
}

///|
/// Compares step by step, then the run summary, and stops at the first
/// difference.
pub fn DstRecording::compare(
  self : DstRecording,
  observed : DstTrace,
) -> DstComparison {
  let compared : Array[String] = []
  let unknown = self.assumed.map(fn(item) { "setting " + item })
  let missing : Map[String, Int32] = Map([])
  let mut difference : DstDifference? = None
  match self.steps {
    None => unknown.push("steps: the recording has none")
    Some(steps) => {
      let mut count = 0
      for i, step in observed.steps {
        if i >= steps.length() {
          break
        }
        let gaps : Array[String] = []
        match first_difference("", steps[i], step.to_json_value(), gaps) {
          Some((field, expected, seen)) => {
            difference = Some({
              step: Some(i + 1),
              operation: step_operation(steps[i], step.operation),
              field,
              expected,
              observed: seen,
            })
            break
          }
          None => count = i + 1
        }
        for gap in gaps {
          missing[gap] = missing.get(gap).unwrap_or(0) + 1
        }
      }
      if count > 0 {
        compared.push("steps 1 to \{count}")
      }
      missing.each(fn(field, n) {
        unknown.push("step field \{field} in \{n} steps")
      })
      if difference is None {
        let recorded = steps.length()
        let seen = observed.steps.length()
        // Fewer steps than the summary counts means that some were removed.
        let total = match self.summary.get("steps") {
          Some(Number(n, ..)) => Some(n.to_int())
          _ => None
        }
        if self.truncated || total != Some(recorded) {
          unknown.push("recorded steps after \{recorded}")
        } else if observed.truncated {
          unknown.push("replayed steps after \{seen}")
        } else if recorded != seen {
          let last = if recorded < seen { recorded } else { seen }
          difference = Some({
            step: Some(last + 1),
            operation: if recorded < seen {
              observed.steps[last].operation
            } else {
              step_operation(steps[last], "unknown operation")
            },
            field: "step",
            expected: if recorded < seen {
              "no step"
            } else {
              "a step"
            },
            observed: if recorded < seen {
              "a step"
            } else {
              "no step"
            },
          })
        }
      }
    }
  }
  if difference is None {
    if self.summary.is_empty() {
      unknown.push("run summary")
    } else {
      let gaps : Array[String] = []
      match
        first_difference(
          "",
          Json::object(self.summary),
          dst_schedule_result_to_json(observed.result),
          gaps,
        ) {
        Some((field, expected, seen)) =>
          difference = Some({
            step: None,
            operation: "run summary",
            field,
            expected,
            observed: seen,
          })
        None => compared.push("run summary")
      }
      for gap in gaps {
        unknown.push("run summary field " + gap)
      }
    }
  }
  { compared, unknown, difference, }
}

///|
fn step_operation(step : Json, fallback : String) -> String {
  match step {
    Object(m) =>
      match m.get("operation") {
        Some(String(op)) => op
        _ => fallback
      }
    _ => fallback
  }
}

///|
/// Finds the first field that differs, in the order of `observed`. Fields that
/// only one side has go to `gaps`.
fn first_difference(
  path : String,
  expected : Json,
  observed : Json,
  gaps : Array[String],
) -> (String, String, String)? {
  let name = if path.is_empty() { "(all)" } else { path }
  match (expected, observed) {
    (Null, _) => {
      gaps.push(name)
      None
    }
    (Object(a), Object(b)) => {
      let prefix = if path.is_empty() { "" } else { path + "." }
      for key, value in b {
        match a.get(key) {
          None => gaps.push(prefix + key)
          Some(saved) => {
            let found = first_difference(prefix + key, saved, value, gaps)
            if found is Some(_) {
              return found
            }
          }
        }
      }
      for key, _ in a {
        if !b.contains(key) {
          gaps.push(prefix + key)
        }
      }
      None
    }
    (Array(a), Array(b)) if a.length() == b.length() => {
      for i, value in b {
        // A list of plain values is shown whole.
        let item_path = "\{path}[\{i}]"
        match first_difference(item_path, a[i], value, gaps) {
          Some(found) =>
            return if value is Object(_) {
              Some(found)
            } else {
              Some((name, show_json(expected), show_json(observed)))
            }
          None => ()
        }
      }
      None
    }
    (Number(a, ..), Number(b, ..)) if a == b => None
    (String(a), String(b)) if a == b => None
    (True, True) | (False, False) => None
    _ => Some((name, show_json(expected), show_json(observed)))
  }
}

///|
fn show_json(value : Json) -> String {
  match value {
    String(text) => text
    Array(items) if items.iter().all(fn(item) { item is String(_) }) =>
      "[" + items.map(show_json).join(", ") + "]"
    _ => value.stringify()
  }
}

///|
/// The report lines for `dst-one --compare`. The revision line comes first.
pub fn DstRecording::report(
  self : DstRecording,
  observed : DstTrace,
  comparison : DstComparison,
) -> Array[String] {
  let lines : Array[String] = []
  let now = observed.revision
  lines.push(
    match self.revision {
      None => "Selune revision: recorded unknown, now \{now}"
      Some(was) if was != now => "Selune revision changed: \{was} -> \{now}"
      Some(was) => "Selune revision: \{was} (unchanged)"
    },
  )
  if comparison.difference is Some(d) {
    let place = match d.step {
      Some(n) => "Step \{n} · \{d.operation}"
      None => "Run summary"
    }
    lines.push("First difference: \{place} · \{d.field}")
    lines.push("  Expected: \{d.expected}")
    lines.push("  Observed: \{d.observed}")
  }
  lines.push(
    "Compared: " +
    (if comparison.compared.is_empty() {
      "nothing"
    } else {
      comparison.compared.join(", ")
    }),
  )
  for item in comparison.unknown {
    lines.push("Unknown: \{item}")
  }
  lines.push(
    if comparison.difference is Some(_) {
      "RESULT: different"
    } else if comparison.is_complete_match() {
      "RESULT: complete match (\{observed.steps.length()} steps)"
    } else {
      "RESULT: incomplete comparison, no difference found in the compared parts"
    },
  )
  lines
}
