///| Unified Pure MoonBit Native CLI for `hoskinson/agentic_edit`.
/// Supports both pure in-memory subcommands (`validate-plan`, `apply <plan> <snap>`,
/// `replay <plan> <snap> <oplog>`, `parse-rename-patch`) and live repository operations
/// (`snapshot`, `apply --repo`, `replay --repo`, `rename`, `oplog-append`, `m2-gate`).

///|
fn read_text(path : String) -> String {
  @fs.read_file_to_string(path) catch {
    e => {
      println(
        "{\"status\":\"error\",\"message\":\"failed to read " +
        path +
        ": " +
        @debug.to_string(e) +
        "\"}",
      )
      @env.exit(2)
    }
  }
}

///|
fn write_or_print(out_path : String?, text : String) -> Unit {
  match out_path {
    Some(p) => {
      let parent = dirname_posix(p)
      if parent != "." && parent.length() > 0 {
        ignore(host_mkdir_p(parent))
      }
      @fs.write_string_to_file(p, text) catch {
        e => {
          println(
            "{\"status\":\"error\",\"message\":\"failed to write " +
            p +
            ": " +
            @debug.to_string(e) +
            "\"}",
          )
          @env.exit(2)
        }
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
fn has_flag(args : Array[String], flag : String) -> Bool {
  for i = 0; i < args.length(); i = i + 1 {
    if args[i] == flag {
      return true
    }
  }
  false
}

///|
fn split_csv(s : String) -> Array[String] {
  let out : Array[String] = []
  for part in s.split(",") {
    let trimmed = part.trim().to_owned()
    if trimmed.length() > 0 {
      out.push(trimmed)
    }
  }
  out
}

///|
fn emit_error(out_path : String?, msg : String, code? : Int = 1) -> Unit {
  let obj : Map[String, Json] = Map([])
  obj["status"] = Json::string("error")
  obj["message"] = Json::string(msg)
  write_or_print(out_path, Json::object(obj).stringify())
  @env.exit(code)
}

///|
fn main {
  let args = @env.args()
  if args.length() < 2 {
    println(
      "{\"status\":\"error\",\"message\":\"usage: agentic_edit <validate-plan|snapshot|apply|replay|rename|oplog-append|parse-rename-patch|m2-gate> ...\"}",
    )
    @env.exit(1)
  }
  let cmd = args[1]
  let base_override = parse_opt_flag(args, "--base")
  let out_path = parse_opt_flag(args, "--out")

  match cmd {
    "validate-plan" => {
      let plan_path = match parse_opt_flag(args, "--plan") {
        Some(p) => p
        None =>
          if args.length() >= 3 && !args[2].has_prefix("--") {
            args[2]
          } else {
            emit_error(out_path, "validate-plan requires <plan.json> or --plan <plan.json>")
            ""
          }
      }
      let plan_text = read_text(plan_path)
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
    "snapshot" => {
      let repo = match parse_opt_flag(args, "--repo") {
        Some(r) => r
        None => {
          emit_error(out_path, "snapshot requires --repo <dir>")
          ""
        }
      }
      let no_info = has_flag(args, "--no-info")
      let snap = build_workspace_snapshot(repo, run_moon_info=!no_info)
      write_or_print(out_path, snap.to_json().stringify())
    }
    "apply" => {
      match parse_opt_flag(args, "--repo") {
        Some(repo) => {
          let plan_path = match parse_opt_flag(args, "--plan") {
            Some(p) => p
            None => {
              emit_error(out_path, "apply --repo requires --plan <plan.json>")
              ""
            }
          }
          let plan = match @edit.parse_edit_plan_json(read_text(plan_path), base_override~) {
            Ok(p) => p
            Err(e) => {
              let obj : Map[String, Json] = Map([])
              obj["status"] = Json::string("error")
              obj["error"] = e.to_json()
              write_or_print(out_path, Json::object(obj).stringify())
              @env.exit(1)
              return
            }
          }
          let use_moon_ide = !has_flag(args, "--no-moon-ide")
          let verify = has_flag(args, "--verify")
          let res = apply_plan_to_repo(
            repo,
            plan,
            use_moon_ide_rename=use_moon_ide,
            verify~,
          )
          write_or_print(out_path, res.to_json().stringify())
          let ver_ok = match res.verification {
            Some(v) => v.ok
            None => true
          }
          if !(res.status == "applied" && ver_ok) {
            @env.exit(1)
          }
        }
        None => {
          if args.length() < 4 {
            emit_error(
              out_path,
              "apply requires <plan.json> <snapshot.json> OR --repo <dir> --plan <plan.json>",
            )
          }
          let plan = match @edit.parse_edit_plan_json(read_text(args[2]), base_override~) {
            Ok(p) => p
            Err(e) => {
              let obj : Map[String, Json] = Map([])
              obj["status"] = Json::string("error")
              obj["error"] = e.to_json()
              write_or_print(out_path, Json::object(obj).stringify())
              @env.exit(1)
              return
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
              return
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
      }
    }
    "replay" => {
      match parse_opt_flag(args, "--repo") {
        Some(repo) => {
          let plan_path = match parse_opt_flag(args, "--plan") {
            Some(p) => p
            None => {
              emit_error(out_path, "replay --repo requires --plan <plan.json>")
              ""
            }
          }
          let oplog_path = match parse_opt_flag(args, "--oplog") {
            Some(p) => p
            None => {
              emit_error(out_path, "replay --repo requires --oplog <oplog.json>")
              ""
            }
          }
          let plan = match @edit.parse_edit_plan_json(read_text(plan_path), base_override~) {
            Ok(p) => p
            Err(e) => {
              let obj : Map[String, Json] = Map([])
              obj["status"] = Json::string("error")
              obj["error"] = e.to_json()
              write_or_print(out_path, Json::object(obj).stringify())
              @env.exit(3)
              return
            }
          }
          let oplog = match @edit.parse_operation_log_json(read_text(oplog_path)) {
            Ok(l) => l
            Err(e) => {
              let obj : Map[String, Json] = Map([])
              obj["status"] = Json::string("error")
              obj["error"] = e.to_json()
              write_or_print(out_path, Json::object(obj).stringify())
              @env.exit(3)
              return
            }
          }
          let dry_run = has_flag(args, "--dry-run")
          let use_moon_ide = !has_flag(args, "--no-moon-ide")
          let verify = has_flag(args, "--verify")
          let res = replay_plan_onto_repo(
            repo,
            plan,
            oplog,
            apply_to_disk=!dry_run,
            use_moon_ide_rename=use_moon_ide,
            verify~,
          )
          write_or_print(out_path, res.to_json().stringify())
          let st = res.status_str()
          let ver_ok = match res.verification {
            Some(v) => v.ok
            None => true
          }
          if !((st == "replayed" || st == "no_replay_needed") && ver_ok) {
            @env.exit(3)
          }
        }
        None => {
          if args.length() < 5 {
            emit_error(
              out_path,
              "replay requires <plan.json> <snapshot.json> <oplog.json> OR --repo <dir> --plan <plan.json> --oplog <oplog.json>",
            )
          }
          let plan = match @edit.parse_edit_plan_json(read_text(args[2]), base_override~) {
            Ok(p) => p
            Err(e) => {
              let obj : Map[String, Json] = Map([])
              obj["status"] = Json::string("error")
              obj["error"] = e.to_json()
              write_or_print(out_path, Json::object(obj).stringify())
              @env.exit(1)
              return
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
              return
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
              return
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
      }
    }
    "rename" => {
      let repo = match parse_opt_flag(args, "--repo") {
        Some(r) => r
        None => {
          emit_error(out_path, "rename requires --repo <dir>")
          ""
        }
      }
      let sym_str = match parse_opt_flag(args, "--symbol") {
        Some(s) => s
        None => {
          emit_error(out_path, "rename requires --symbol <def:...|@pkg.sym>")
          ""
        }
      }
      let new_name = match parse_opt_flag(args, "--new-name") {
        Some(n) => n
        None => {
          emit_error(out_path, "rename requires --new-name <name>")
          ""
        }
      }
      let sym_init = match symbol_handle_from_string(sym_str) {
        Ok(s) => s
        Err(msg) => {
          emit_error(out_path, msg)
          return
        }
      }
      let resolved = match resolve_symbol_in_repo(repo, sym_init) {
        Ok(s) => s
        Err(msg) => {
          emit_error(out_path, msg)
          return
        }
      }
      let plan : @edit.EditPlan = {
        base: git_head_revision(repo),
        operations: [Rename(resolved, new_name)],
        read_set: [],
      }
      let verify = has_flag(args, "--verify")
      let res = apply_plan_to_repo(
        repo,
        plan,
        use_moon_ide_rename=true,
        verify~,
      )
      write_or_print(out_path, res.to_json().stringify())
      let ver_ok = match res.verification {
        Some(v) => v.ok
        None => true
      }
      if !(res.status == "applied" && ver_ok) {
        @env.exit(1)
      }
    }
    "oplog-append" => {
      let oplog_path = match parse_opt_flag(args, "--oplog") {
        Some(p) => p
        None => {
          emit_error(out_path, "oplog-append requires --oplog <path>")
          ""
        }
      }
      let base_rev = match parse_opt_flag(args, "--base") {
        Some(b) => b
        None => {
          emit_error(out_path, "oplog-append requires --base <rev>")
          ""
        }
      }
      let landed_rev = match parse_opt_flag(args, "--landed") {
        Some(l) => l
        None => {
          emit_error(out_path, "oplog-append requires --landed <rev>")
          ""
        }
      }
      let plan_path = match parse_opt_flag(args, "--plan") {
        Some(p) => p
        None => {
          emit_error(out_path, "oplog-append requires --plan <plan.json>")
          ""
        }
      }
      let plan = match @edit.parse_edit_plan_json(read_text(plan_path)) {
        Ok(p) => p
        Err(e) => {
          emit_error(out_path, e.message)
          return
        }
      }
      let cand_id = match parse_opt_flag(args, "--candidate-id") {
        Some(c) => c
        None => plan.candidate_id()
      }
      let oplog = if host_is_file(oplog_path) {
        match @edit.parse_operation_log_json(read_text(oplog_path)) {
          Ok(l) => l
          Err(e) => {
            emit_error(out_path, e.message)
            return
          }
        }
      } else {
        @edit.OperationLog::new()
      }
      let rename_affected = match parse_opt_flag(args, "--rename-affected") {
        Some(csv) => split_csv(csv)
        None => []
      }
      let deleted_defs = match parse_opt_flag(args, "--deleted") {
        Some(csv) => split_csv(csv)
        None => []
      }
      let rec = oplog.record_landed(
        base_rev,
        landed_rev,
        cand_id,
        plan,
        rename_affected_defs=rename_affected,
        deleted_defs~,
      )
      write_or_print(Some(oplog_path), oplog.to_json().stringify() + "\n")
      let obj : Map[String, Json] = Map([])
      obj["status"] = Json::string("ok")
      obj["record"] = rec.to_json()
      obj["total_records"] = Json::number(oplog.records.length().to_double())
      write_or_print(out_path, Json::object(obj).stringify())
    }
    "parse-rename-patch" => {
      if args.length() < 3 {
        emit_error(out_path, "parse-rename-patch requires <patch.txt>")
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
    "m2-gate" => {
      let rc = run_m2_gate(out_path)
      if rc != 0 {
        @env.exit(rc)
      }
    }
    _ => emit_error(out_path, "unknown subcommand: " + cmd)
  }
}
