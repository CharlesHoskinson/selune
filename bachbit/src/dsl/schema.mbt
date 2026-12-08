///|
#derive(Debug, Eq)
pub(all) enum ControlKind {
  NumRange(Double, Double)
  IntRange(Int, Int)
  TwoNumRange(Double, Double, Double, Double)
  OneOrTwoNumRange(Double, Double, Double, Double)
  StrPattern
  EnumChoice(Array[String])
  ZeroArgs
  EuclidSpec
  EverySpec
}

///|
#derive(Debug, Eq)
pub(all) struct ControlSchemaEntry {
  canonical : String
  aliases : Array[String]
  kind : ControlKind
  doc : String
}

///|
pub fn all_control_schemas() -> Array[ControlSchemaEntry] {
  [
    {
      canonical: "s",
      aliases: ["sound"],
      kind: StrPattern,
      doc: "Sound source or synth waveform mini-notation pattern.",
    },
    {
      canonical: "note",
      aliases: ["n"],
      kind: StrPattern,
      doc: "Pitch or scale-degree mini-notation pattern.",
    },
    {
      canonical: "chord",
      aliases: [],
      kind: StrPattern,
      doc: "Chord symbol progression pattern.",
    },
    {
      canonical: "voicing",
      aliases: [],
      kind: ZeroArgs,
      doc: "Expand chord symbols into voice-led polyphonic notes.",
    },
    {
      canonical: "fast",
      aliases: [],
      kind: NumRange(0.0625, 64.0),
      doc: "Speed up a pattern by factor k.",
    },
    {
      canonical: "slow",
      aliases: [],
      kind: NumRange(0.0625, 64.0),
      doc: "Slow down a pattern by factor k.",
    },
    {
      canonical: "rev",
      aliases: [],
      kind: ZeroArgs,
      doc: "Reverse events within each cycle.",
    },
    {
      canonical: "euclid",
      aliases: [],
      kind: EuclidSpec,
      doc: "Distribute k pulses evenly over n steps with optional rotation.",
    },
    {
      canonical: "lpf",
      aliases: ["cutoff"],
      kind: NumRange(20.0, 20000.0),
      doc: "Low-pass filter cutoff frequency in Hz.",
    },
    {
      canonical: "hpf",
      aliases: ["hcutoff"],
      kind: NumRange(20.0, 20000.0),
      doc: "High-pass filter cutoff frequency in Hz.",
    },
    {
      canonical: "resonance",
      aliases: ["lpq", "res", "q"],
      kind: NumRange(0.1, 30.0),
      doc: "Filter resonance Q factor.",
    },
    {
      canonical: "ftype",
      aliases: [],
      kind: EnumChoice([
        "ladder", "svf", "biquad", "moog", "12db", "24db", "sallenkey", "ms20",
        "formant",
      ]),
      doc: "Filter topology selector.",
    },
    {
      canonical: "fm",
      aliases: [],
      kind: NumRange(0.0, 32.0),
      doc: "Frequency modulation index.",
    },
    {
      canonical: "fmh",
      aliases: [],
      kind: NumRange(0.125, 32.0),
      doc: "FM modulator-to-carrier harmonicity ratio.",
    },
    {
      canonical: "detune",
      aliases: ["det"],
      kind: NumRange(-100.0, 100.0),
      doc: "Oscillator detune spread in cents or unison offset.",
    },
    {
      canonical: "gain",
      aliases: ["amp"],
      kind: NumRange(0.0, 2.0),
      doc: "Track linear output gain (0.0 to 2.0).",
    },
    {
      canonical: "pan",
      aliases: [],
      kind: NumRange(0.0, 1.0),
      doc: "Stereo pan position (0.0 left, 0.5 center, 1.0 right).",
    },
    {
      canonical: "attack",
      aliases: ["att"],
      kind: NumRange(0.0, 10.0),
      doc: "Amplitude envelope attack time in seconds.",
    },
    {
      canonical: "decay",
      aliases: ["dec"],
      kind: NumRange(0.0, 10.0),
      doc: "Amplitude envelope decay time in seconds.",
    },
    {
      canonical: "sustain",
      aliases: ["sus"],
      kind: NumRange(0.0, 1.0),
      doc: "Amplitude envelope sustain level (0.0 to 1.0).",
    },
    {
      canonical: "release",
      aliases: ["rel"],
      kind: NumRange(0.0, 15.0),
      doc: "Amplitude envelope release time in seconds.",
    },
    {
      canonical: "room",
      aliases: ["reverb"],
      kind: NumRange(0.0, 1.0),
      doc: "Reverb send mix level.",
    },
    {
      canonical: "rt60",
      aliases: ["size", "roomsize"],
      kind: NumRange(0.1, 20.0),
      doc: "Reverb RT60 decay time in seconds.",
    },
    {
      canonical: "delay",
      aliases: [],
      kind: NumRange(0.0, 1.0),
      doc: "Delay wet send level.",
    },
    {
      canonical: "delayfb",
      aliases: ["dfb", "delayfeedback"],
      kind: NumRange(0.0, 0.98),
      doc: "Delay feedback gain (capped below self-oscillation).",
    },
    {
      canonical: "duck",
      aliases: [],
      kind: OneOrTwoNumRange(0.0, 1.0, 0.01, 4.0),
      doc: "Sidechain ducking amount and optional release seconds.",
    },
    {
      canonical: "orbit",
      aliases: [],
      kind: IntRange(0, 15),
      doc: "Effect bus orbit index (0 to 15).",
    },
    {
      canonical: "during",
      aliases: [],
      kind: TwoNumRange(0.0, 1024.0, 0.0, 1024.0),
      doc: "Active bar range [start_bar, end_bar).",
    },
    {
      canonical: "intensity",
      aliases: [],
      kind: OneOrTwoNumRange(0.0, 1.0, 0.0, 1.0),
      doc: "Adaptive intensity gate (min threshold, optional max threshold).",
    },
    {
      canonical: "cut",
      aliases: [],
      kind: IntRange(0, 64),
      doc: "Choke group identifier.",
    },
    {
      canonical: "drive",
      aliases: ["shape", "distort"],
      kind: NumRange(0.0, 10.0),
      doc: "Saturation / waveshaper drive amount.",
    },
    {
      canonical: "every",
      aliases: [],
      kind: EverySpec,
      doc: "Apply a pattern transform every N cycles.",
    },
  ]
}

///|
pub fn lookup_control_schema(name : String) -> ControlSchemaEntry? {
  let schemas = all_control_schemas()
  for entry in schemas {
    if entry.canonical == name {
      return Some(entry)
    }
    for alias_name in entry.aliases {
      if alias_name == name {
        return Some(entry)
      }
    }
  }
  None
}

///|
pub fn levenshtein_distance(a : String, b : String) -> Int {
  let m = a.length()
  let n = b.length()
  if m == 0 {
    return n
  }
  if n == 0 {
    return m
  }
  let prev = FixedArray::make(n + 1, 0)
  let curr = FixedArray::make(n + 1, 0)
  for j = 0; j <= n; j = j + 1 {
    prev[j] = j
  }
  for i = 1; i <= m; i = i + 1 {
    curr[0] = i
    let ca = a[i - 1]
    for j = 1; j <= n; j = j + 1 {
      let cost = if ca == b[j - 1] { 0 } else { 1 }
      let del_cost = prev[j] + 1
      let ins_cost = curr[j - 1] + 1
      let sub_cost = prev[j - 1] + cost
      let mut best = del_cost
      if ins_cost < best {
        best = ins_cost
      }
      if sub_cost < best {
        best = sub_cost
      }
      curr[j] = best
    }
    for j = 0; j <= n; j = j + 1 {
      prev[j] = curr[j]
    }
  }
  prev[n]
}

///|
fn closest_from_candidates(target : String, candidates : Array[String]) -> String? {
  let mut best_name = ""
  let mut best_dist = 999999
  let max_dist = if target.length() <= 3 { 2 } else { target.length() / 2 + 1 }
  for cand in candidates {
    let d = levenshtein_distance(target, cand)
    if d < best_dist && d <= max_dist {
      best_dist = d
      best_name = cand
    }
  }
  if best_name == "" {
    None
  } else {
    Some(best_name)
  }
}

///|
pub fn suggest_control_name(typo : String) -> String? {
  let candidates : Array[String] = []
  let schemas = all_control_schemas()
  for entry in schemas {
    candidates.push(entry.canonical)
  }
  match closest_from_candidates(typo, candidates) {
    Some(best) => Some(best)
    None => {
      // Fallback: check aliases and map back to canonical name.
      let mut best_canon = ""
      let mut best_dist = 999999
      let max_dist = if typo.length() <= 3 { 2 } else { typo.length() / 2 + 1 }
      for entry in schemas {
        for al in entry.aliases {
          let d = levenshtein_distance(typo, al)
          if d < best_dist && d <= max_dist {
            best_dist = d
            best_canon = entry.canonical
          }
        }
      }
      if best_canon == "" { None } else { Some(best_canon) }
    }
  }
}

///|
fn format_bound(v : Double) -> String {
  let iv = v.to_int()
  if iv.to_double() == v {
    iv.to_string()
  } else {
    v.to_string()
  }
}

///|
fn check_num_range(
  name : String,
  name_span : TextSpan,
  arg : ControlArg,
  arg_span : TextSpan,
  lo : Double,
  hi : Double,
) -> Array[Diagnostic] {
  let diags : Array[Diagnostic] = []
  match arg {
    Num(v) =>
      if v < lo || v > hi {
        let clamped = if v < lo { lo } else { hi }
        let clamped_str = format_bound(clamped)
        diags.push({
          code: ControlOutOfRange,
          severity: Error,
          message: "Control '." +
          name +
          "' value " +
          v.to_string() +
          " is out of allowed range [" +
          format_bound(lo) +
          ", " +
          format_bound(hi) +
          "].",
          primary_span: arg_span,
          secondary_spans: [
            { span: name_span, label: "control defined here" },
          ],
          notes: [
            "Valid domain for '." +
            name +
            "' is [" +
            format_bound(lo) +
            ", " +
            format_bound(hi) +
            "].",
          ],
          fixes: [
            {
              title: "Clamp '." + name + "' to " + clamped_str,
              applicability: MachineApplicable,
              edits: [{ span: arg_span, replacement: clamped_str }],
            },
          ],
        })
      }
    _ =>
      diags.push({
        code: InvalidArgument,
        severity: Error,
        message: "Control '." + name + "' expects a numeric argument.",
        primary_span: arg_span,
        secondary_spans: [{ span: name_span, label: "numeric control" }],
        notes: [
          "Expected number in [" +
          format_bound(lo) +
          ", " +
          format_bound(hi) +
          "].",
        ],
        fixes: [],
      })
  }
  diags
}

///|
fn check_int_range(
  name : String,
  name_span : TextSpan,
  arg : ControlArg,
  arg_span : TextSpan,
  lo : Int,
  hi : Int,
) -> Array[Diagnostic] {
  let diags : Array[Diagnostic] = []
  match arg {
    Num(v) => {
      let iv = v.to_int()
      if iv.to_double() != v {
        diags.push({
          code: InvalidArgument,
          severity: Error,
          message: "Control '." + name + "' expects an integer argument.",
          primary_span: arg_span,
          secondary_spans: [{ span: name_span, label: "integer control" }],
          notes: ["Rounded value would be " + iv.to_string() + "."],
          fixes: [
            {
              title: "Use integer " + iv.to_string(),
              applicability: MachineApplicable,
              edits: [{ span: arg_span, replacement: iv.to_string() }],
            },
          ],
        })
      } else if iv < lo || iv > hi {
        let clamped = if iv < lo { lo } else { hi }
        diags.push({
          code: ControlOutOfRange,
          severity: Error,
          message: "Control '." +
          name +
          "' integer " +
          iv.to_string() +
          " is outside [" +
          lo.to_string() +
          ", " +
          hi.to_string() +
          "].",
          primary_span: arg_span,
          secondary_spans: [{ span: name_span, label: "control defined here" }],
          notes: [],
          fixes: [
            {
              title: "Clamp '." + name + "' to " + clamped.to_string(),
              applicability: MachineApplicable,
              edits: [{ span: arg_span, replacement: clamped.to_string() }],
            },
          ],
        })
      }
    }
    _ =>
      diags.push({
        code: InvalidArgument,
        severity: Error,
        message: "Control '." + name + "' expects an integer argument.",
        primary_span: arg_span,
        secondary_spans: [{ span: name_span, label: "integer control" }],
        notes: [],
        fixes: [],
      })
  }
  diags
}

///|
pub fn validate_control_call(
  name : String,
  name_span : TextSpan,
  args : Array[ControlArg],
  arg_spans : Array[TextSpan],
  call_span : TextSpan,
) -> (ControlSchemaEntry?, Array[Diagnostic]) {
  let diags : Array[Diagnostic] = []
  match lookup_control_schema(name) {
    None => {
      let fixes : Array[SuggestedFix] = []
      let notes : Array[String] = []
      match suggest_control_name(name) {
        Some(best) => {
          notes.push("Did you mean '." + best + "'?")
          fixes.push({
            title: "Replace '." + name + "' with '." + best + "'",
            applicability: MachineApplicable,
            edits: [{ span: name_span, replacement: best }],
          })
        }
        None =>
          notes.push("Run control schema inspection to view valid controls.")
      }
      diags.push({
        code: UnknownControl,
        severity: Error,
        message: "Unknown control '." + name + "'.",
        primary_span: name_span,
        secondary_spans: [{ span: call_span, label: "in this control call" }],
        notes,
        fixes,
      })
      (None, diags)
    }
    Some(entry) => {
      let argc = args.length()
      match entry.kind {
        ZeroArgs =>
          if argc != 0 {
            diags.push({
              code: InvalidArity,
              severity: Error,
              message: "Control '." +
              name +
              "' takes 0 arguments, got " +
              argc.to_string() +
              ".",
              primary_span: call_span,
              secondary_spans: [{ span: name_span, label: "zero-arg control" }],
              notes: [entry.doc],
              fixes: [],
            })
          }
        StrPattern =>
          if argc != 1 {
            diags.push({
              code: InvalidArity,
              severity: Error,
              message: "Control '." +
              name +
              "' expects 1 pattern string argument, got " +
              argc.to_string() +
              ".",
              primary_span: call_span,
              secondary_spans: [{ span: name_span, label: "pattern control" }],
              notes: [entry.doc],
              fixes: [],
            })
          } else {
            match args[0] {
              Str(_) => ()
              _ =>
                diags.push({
                  code: InvalidArgument,
                  severity: Error,
                  message: "Control '." + name + "' expects a quoted string pattern.",
                  primary_span: arg_spans[0],
                  secondary_spans: [{ span: name_span, label: "pattern control" }],
                  notes: [entry.doc],
                  fixes: [],
                })
            }
          }
        NumRange(lo, hi) =>
          if argc != 1 {
            diags.push({
              code: InvalidArity,
              severity: Error,
              message: "Control '." +
              name +
              "' expects 1 numeric argument, got " +
              argc.to_string() +
              ".",
              primary_span: call_span,
              secondary_spans: [{ span: name_span, label: "numeric control" }],
              notes: [entry.doc],
              fixes: [],
            })
          } else {
            for d in check_num_range(name, name_span, args[0], arg_spans[0], lo, hi) {
              diags.push(d)
            }
          }
        IntRange(lo, hi) =>
          if argc != 1 {
            diags.push({
              code: InvalidArity,
              severity: Error,
              message: "Control '." +
              name +
              "' expects 1 integer argument, got " +
              argc.to_string() +
              ".",
              primary_span: call_span,
              secondary_spans: [{ span: name_span, label: "integer control" }],
              notes: [entry.doc],
              fixes: [],
            })
          } else {
            for d in check_int_range(name, name_span, args[0], arg_spans[0], lo, hi) {
              diags.push(d)
            }
          }
        TwoNumRange(lo1, hi1, lo2, hi2) =>
          if argc != 2 {
            diags.push({
              code: InvalidArity,
              severity: Error,
              message: "Control '." +
              name +
              "' expects 2 numeric arguments, got " +
              argc.to_string() +
              ".",
              primary_span: call_span,
              secondary_spans: [{ span: name_span, label: "two-arg control" }],
              notes: [entry.doc],
              fixes: [],
            })
          } else {
            for d in check_num_range(name, name_span, args[0], arg_spans[0], lo1, hi1) {
              diags.push(d)
            }
            for d in check_num_range(name, name_span, args[1], arg_spans[1], lo2, hi2) {
              diags.push(d)
            }
          }
        OneOrTwoNumRange(lo1, hi1, lo2, hi2) =>
          if argc != 1 && argc != 2 {
            diags.push({
              code: InvalidArity,
              severity: Error,
              message: "Control '." +
              name +
              "' expects 1 or 2 numeric arguments, got " +
              argc.to_string() +
              ".",
              primary_span: call_span,
              secondary_spans: [{ span: name_span, label: "1-2 arg control" }],
              notes: [entry.doc],
              fixes: [],
            })
          } else {
            for d in check_num_range(name, name_span, args[0], arg_spans[0], lo1, hi1) {
              diags.push(d)
            }
            if argc == 2 {
              for d in check_num_range(name, name_span, args[1], arg_spans[1], lo2, hi2) {
                diags.push(d)
              }
            }
          }
        EnumChoice(choices) =>
          if argc != 1 {
            diags.push({
              code: InvalidArity,
              severity: Error,
              message: "Control '." +
              name +
              "' expects 1 choice string, got " +
              argc.to_string() +
              ".",
              primary_span: call_span,
              secondary_spans: [{ span: name_span, label: "enum control" }],
              notes: [entry.doc],
              fixes: [],
            })
          } else {
            match args[0] {
              Str(v) => {
                let mut found = false
                for c in choices {
                  if c == v {
                    found = true
                    break
                  }
                }
                if !found {
                  let fixes : Array[SuggestedFix] = []
                  let notes : Array[String] = []
                  match closest_from_candidates(v, choices) {
                    Some(best) => {
                      notes.push("Did you mean \"" + best + "\"?")
                      fixes.push({
                        title: "Replace with \"" + best + "\"",
                        applicability: MachineApplicable,
                        edits: [
                          { span: arg_spans[0], replacement: "\"" + best + "\"" },
                        ],
                      })
                    }
                    None => ()
                  }
                  diags.push({
                    code: InvalidArgument,
                    severity: Error,
                    message: "Invalid option \"" +
                    v +
                    "\" for control '." +
                    name +
                    "'.",
                    primary_span: arg_spans[0],
                    secondary_spans: [{ span: name_span, label: "enum control" }],
                    notes,
                    fixes,
                  })
                }
              }
              _ =>
                diags.push({
                  code: InvalidArgument,
                  severity: Error,
                  message: "Control '." + name + "' expects a quoted choice string.",
                  primary_span: arg_spans[0],
                  secondary_spans: [{ span: name_span, label: "enum control" }],
                  notes: [entry.doc],
                  fixes: [],
                })
            }
          }
        EuclidSpec =>
          if argc != 2 && argc != 3 {
            diags.push({
              code: InvalidArity,
              severity: Error,
              message: "Control '.euclid' expects 2 or 3 integer arguments (pulses, steps, [rotation]), got " +
              argc.to_string() +
              ".",
              primary_span: call_span,
              secondary_spans: [{ span: name_span, label: "euclid control" }],
              notes: [entry.doc],
              fixes: [],
            })
          } else {
            for d in check_int_range("euclid", name_span, args[0], arg_spans[0], 0, 128) {
              diags.push(d)
            }
            for d in check_int_range("euclid", name_span, args[1], arg_spans[1], 1, 128) {
              diags.push(d)
            }
            if argc == 3 {
              for d in check_int_range("euclid", name_span, args[2], arg_spans[2], -128, 128) {
                diags.push(d)
              }
            }
          }
        EverySpec =>
          if argc != 2 {
            diags.push({
              code: InvalidArity,
              severity: Error,
              message: "Control '.every' expects 2 arguments (cycles, transform), got " +
              argc.to_string() +
              ".",
              primary_span: call_span,
              secondary_spans: [{ span: name_span, label: "every control" }],
              notes: [entry.doc],
              fixes: [],
            })
          } else {
            for d in check_int_range("every", name_span, args[0], arg_spans[0], 1, 64) {
              diags.push(d)
            }
            match args[1] {
              Ident(_) | Str(_) => ()
              _ =>
                diags.push({
                  code: InvalidArgument,
                  severity: Error,
                  message: "Control '.every' transform argument must be an identifier or string (e.g. rev, fast2, slow2).",
                  primary_span: arg_spans[1],
                  secondary_spans: [{ span: name_span, label: "every control" }],
                  notes: [entry.doc],
                  fixes: [],
                })
            }
          }
      }
      (Some(entry), diags)
    }
  }
}
