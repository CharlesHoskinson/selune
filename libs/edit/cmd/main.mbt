///|
fn read_text(path : String) -> String {
  @fs.read_file_to_string(path) catch {
    e => {
      println("{\"status\":\"error\",\"message\":\"failed to read " + path + ": " + @debug.to_string(e) + "\"}")
      @env.exit(2)
    }
  }
}

///|
fn write_or_print(out_path : String?, text : String) -> Unit {
  match out_path {
    Some(p) =>
      @fs.write_string_to_file(p, text) catch {
        e => {
          println("{\"status\":\"error\",\"message\":\"failed to write " + p + ": " + @debug.to_string(e) + "\"}")
          @env.exit(2)
        }
      }
    None => println(text)
  }
}

///|
fn parse_opt_flag(args : Array[String], flag : String) -> String? {
  for i = 0; i + 1 < args.length(); i = i + 1 {
    if args[i] == flag {
      return Some(args[i + 1])
    }
  }
  None
}

///|
fn main {
  let args = @env.args()
  if args.length() < 2 {
    println("{\"status\":\"error\",\"message\":\"usage: agentic_edit <validate-plan|apply|replay|parse-rename-patch> ...\"}")
    @env.exit(1)
  }
  let cmd = args[1]
  let base_override = parse_opt_flag(args, "--base")
  let out_path = parse_opt_flag(args, "--out")

  match cmd {
    "validate-plan" => {
      if args.length() < 3 {
        println("{\"status\":\"error\",\"message\":\"validate-plan requires <plan.json>\"}")
        @env.exit(1)
      }
      let plan_text = read_text(args[2])
      match @edit.parse_edit_plan_json(plan_text, base_override~) {
        Err(e) => {
          let obj : Map[String, Json] = Map([])
          obj["status"] = Json::string("error")
          obj["error"] = e.to_json()
          write_or_print(out_path, Json::object(obj).stringify())
          @env.exit(1)
        }
        Ok(plan) => {
          let obj : Map[String, Json] = Map([])
          obj["status"] = Json::string("ok")
          obj["candidate_id"] = Json::string(plan.candidate_id())
          obj["fallback_ratio"] = Json::number(plan.fallback_ratio())
          obj["requires_full_revalidation"] = Json::boolean(
            plan.requires_full_revalidation(),
          )
          obj["touched_definitions"] = Json::array(
            plan.touched_definitions().map(Json::string),
          )
          obj["plan"] = plan.to_json()
          write_or_print(out_path, Json::object(obj).stringify())
        }
      }
    }
    "apply" => {
      if args.length() < 4 {
        println("{\"status\":\"error\",\"message\":\"apply requires <plan.json> <snapshot.json>\"}")
        @env.exit(1)
      }
      let plan = match @edit.parse_edit_plan_json(read_text(args[2]), base_override~) {
        Ok(p) => p
        Err(e) => {
          let obj : Map[String, Json] = Map([])
          obj["status"] = Json::string("error")
          obj["error"] = e.to_json()
          write_or_print(out_path, Json::object(obj).stringify())
          @env.exit(1)
        }
      }
      let snap = match @edit.parse_workspace_snapshot_json(read_text(args[3])) {
        Ok(s) => s
        Err(e) => {
          let obj : Map[String, Json] = Map([])
          obj["status"] = Json::string("error")
          obj["error"] = e.to_json()
          write_or_print(out_path, Json::object(obj).stringify())
          @env.exit(1)
        }
      }
      match @edit.apply_plan_to_files(plan, snap.files) {
        Err(e) => {
          let obj : Map[String, Json] = Map([])
          obj["status"] = Json::string("error")
          obj["error"] = e.to_json()
          write_or_print(out_path, Json::object(obj).stringify())
          @env.exit(1)
        }
        Ok((updated_files, paths)) => {
          let obj : Map[String, Json] = Map([])
          obj["status"] = Json::string("applied")
          obj["candidate_id"] = Json::string(plan.candidate_id())
          obj["modified_paths"] = Json::array(paths.map(Json::string))
          let fm : Map[String, Json] = Map([])
          for p in paths {
            match updated_files.get(p) {
              Some(c) => fm[p] = Json::string(c)
              None => ()
            }
          }
          obj["modified_files"] = Json::object(fm)
          obj["fallback_ratio"] = Json::number(plan.fallback_ratio())
          obj["requires_full_revalidation"] = Json::boolean(
            plan.requires_full_revalidation(),
          )
          write_or_print(out_path, Json::object(obj).stringify())
        }
      }
    }
    "replay" => {
      if args.length() < 5 {
        println("{\"status\":\"error\",\"message\":\"replay requires <plan.json> <snapshot.json> <oplog.json>\"}")
        @env.exit(1)
      }
      let plan = match @edit.parse_edit_plan_json(read_text(args[2]), base_override~) {
        Ok(p) => p
        Err(e) => {
          let obj : Map[String, Json] = Map([])
          obj["status"] = Json::string("error")
          obj["error"] = e.to_json()
          write_or_print(out_path, Json::object(obj).stringify())
          @env.exit(1)
        }
      }
      let snap = match @edit.parse_workspace_snapshot_json(read_text(args[3])) {
        Ok(s) => s
        Err(e) => {
          let obj : Map[String, Json] = Map([])
          obj["status"] = Json::string("error")
          obj["error"] = e.to_json()
          write_or_print(out_path, Json::object(obj).stringify())
          @env.exit(1)
        }
      }
      let oplog = match @edit.parse_operation_log_json(read_text(args[4])) {
        Ok(l) => l
        Err(e) => {
          let obj : Map[String, Json] = Map([])
          obj["status"] = Json::string("error")
          obj["error"] = e.to_json()
          write_or_print(out_path, Json::object(obj).stringify())
          @env.exit(1)
        }
      }
      let engine = @edit.ReplayEngine::new(oplog)
      let outcome = engine.replay(plan, snap)
      write_or_print(out_path, outcome.to_json().stringify())
      match outcome {
        Conflict(_) | Error(_) => @env.exit(3)
        _ => ()
      }
    }
    "parse-rename-patch" => {
      if args.length() < 3 {
        println("{\"status\":\"error\",\"message\":\"parse-rename-patch requires <patch.txt>\"}")
        @env.exit(1)
      }
      match @edit.parse_moon_ide_patch(read_text(args[2])) {
        Err(e) => {
          let obj : Map[String, Json] = Map([])
          obj["status"] = Json::string("error")
          obj["error"] = e.to_json()
          write_or_print(out_path, Json::object(obj).stringify())
          @env.exit(1)
        }
        Ok(patches) => {
          let arr : Array[Json] = []
          for fp in patches {
            let fo : Map[String, Json] = Map([])
            fo["path"] = Json::string(fp.path)
            fo["removed_count"] = Json::number(fp.removed_count.to_double())
            fo["added_count"] = Json::number(fp.added_count.to_double())
            arr.push(Json::object(fo))
          }
          let obj : Map[String, Json] = Map([])
          obj["status"] = Json::string("ok")
          obj["files"] = Json::array(arr)
          write_or_print(out_path, Json::object(obj).stringify())
        }
      }
    }
    _ => {
      println("{\"status\":\"error\",\"message\":\"unknown subcommand: " + cmd + "\"}")
      @env.exit(1)
    }
  }
}
