///|
/// Pure MoonBit 1.0 RC1 standalone native CLI entrypoint (`wiki-tool`).

///|
fn print_usage() -> Unit {
  println("Usage: wiki-tool [--root <wiki_dir>] <command> [options]")
  println("")
  println("Commands:")
  println("  lint [--root DIR] [--write-index] [--baseline-ref REF] [--require-baseline] [--json]")
  println("  index [--root DIR] [--rebuild|--write-index]")
  println("  status [--root DIR] [--json]")
  println("  query <term...> [--root DIR] [--max-hits N] [--json]")
  println("  log [--tail N] [--root DIR] [--json]")
  println("  sim lint [--root DIR] [--max-days N] [--baseline-ref REF] [--require-baseline] [--json]")
  println("  sim collect [--root DIR] [--metric NAME] [--since ISO] [--until ISO] [--save [PATH]] [--json]")
  println("  sim show [--all] [<id>] [--root DIR] [--json]")
  println("  sim prompt-pack [--root DIR] [--json]")
  println("  sim list [--root DIR] [--json]")
  println("  sim status [--root DIR] [--json]")
  println("  sim index [--root DIR]")
  println("  sim new <id> --root-cause TEXT [--note TEXT] [--opened YYYY-MM-DD] [--context TEXT] [--carried-from TEXT]")
  println("  sim attempt <id> --edit TEXT --rationale TEXT --predict P --prov D,A,L,M (--evidence EV | --proposed --owner WHO [--due ISO]) [--window 24h] [--supersedes N] [--backfilled] [--recorded ISO] [--context TEXT] [--carried-from TEXT] [--attempt-num 0]")
  println("  sim deploy <id> <n> --evidence EV [--window 24h] [--supersedes N] [--at ISO] [--backfilled]")
  println("  sim observe <id> <n> --observed TEXT [--metric-value V|K=V] [--fixed T1,T2] [--missed T3] --source PATH [--met yes|no|unknown] [--at ISO] [--backfilled] [--allow-uncommitted] [--force]")
  println("  sim recheck <id> [<n>] [--at ISO] [--backfilled] [--dry-run]")
  println("  sim observe-due [--now ISO] [--dry-run]")
  println("  sim merge <from-id> <into-id>")
  println("  sim audit <name> [--at ISO]")
}

///|
/// Strip global `--root <dir>` / `--wiki <dir>` flags from anywhere in `args`.
fn extract_root_flag(args : Array[String]) -> (String?, Array[String]) {
  let mut root : String? = None
  let rest : Array[String] = []
  let mut i = 0
  while i < args.length() {
    let a = args[i]
    if (a == "--root" || a == "--wiki") && i + 1 < args.length() {
      root = Some(args[i + 1])
      i = i + 2
    } else if a.has_prefix("--root=") {
      root = Some(@core.slice(a, 7, a.length()))
      i = i + 1
    } else if a.has_prefix("--wiki=") {
      root = Some(@core.slice(a, 7, a.length()))
      i = i + 1
    } else {
      rest.push(a)
      i = i + 1
    }
  }
  (root, rest)
}

///|
fn dispatch_sim(wiki_root : String, args : Array[String]) -> Int {
  if args.length() == 0 {
    return run_sim_status(wiki_root, false)
  }
  let sub = args[0]
  let sub_args : Array[String] = []
  for i = 1; i < args.length(); i = i + 1 {
    sub_args.push(args[i])
  }
  match sub {
    "-h" | "--help" | "help" => {
      print_usage()
      0
    }
    "lint" => {
      let (baseline, lint_args) = match
        parse_baseline_flags_and_env(sub_args, "sim lint") {
        Ok(v) => v
        Err(msg) => {
          host_eprintln(msg)
          return 2
        }
      }
      let mut max_days = 7
      let mut as_json = false
      let mut i = 0
      while i < lint_args.length() {
        let a = lint_args[i]
        if a == "--json" {
          as_json = true
          i = i + 1
        } else if a == "--max-days" {
          if i + 1 >= lint_args.length() {
            host_eprintln("sim lint: missing value for --max-days")
            return 2
          }
          match @core.parse_int_opt(lint_args[i + 1]) {
            Some(v) => max_days = v
            None => {
              host_eprintln("sim lint: bad --max-days value")
              return 2
            }
          }
          i = i + 2
        } else {
          i = i + 1
        }
      }
      run_sim_lint(wiki_root, max_days, as_json, baseline~)
    }
    "collect" => {
      let mut metric : String? = None
      let mut since : String? = None
      let mut until : String? = None
      let mut save_opt : String? = None
      let mut as_json = false
      let mut i = 0
      while i < sub_args.length() {
        let a = sub_args[i]
        if a == "--json" {
          as_json = true
          i = i + 1
        } else if a == "--metric" && i + 1 < sub_args.length() {
          metric = Some(sub_args[i + 1])
          i = i + 2
        } else if a.has_prefix("--metric=") {
          metric = Some(@core.slice(a, 9, a.length()))
          i = i + 1
        } else if a == "--since" && i + 1 < sub_args.length() {
          since = Some(sub_args[i + 1])
          i = i + 2
        } else if a.has_prefix("--since=") {
          since = Some(@core.slice(a, 8, a.length()))
          i = i + 1
        } else if a == "--until" && i + 1 < sub_args.length() {
          until = Some(sub_args[i + 1])
          i = i + 2
        } else if a.has_prefix("--until=") {
          until = Some(@core.slice(a, 8, a.length()))
          i = i + 1
        } else if a == "--save" {
          if i + 1 < sub_args.length() && !sub_args[i + 1].has_prefix("-") {
            save_opt = Some(sub_args[i + 1])
            i = i + 2
          } else {
            save_opt = Some("")
            i = i + 1
          }
        } else if a.has_prefix("--save=") {
          save_opt = Some(@core.slice(a, 7, a.length()))
          i = i + 1
        } else if !a.has_prefix("-") && metric is None {
          metric = Some(a)
          i = i + 1
        } else {
          i = i + 1
        }
      }
      run_sim_collect(wiki_root, metric, since, until, save_opt, as_json)
    }
    "show" => {
      let mut id : String? = None
      let mut show_all = false
      let mut as_json = false
      for a in sub_args {
        if a == "--json" {
          as_json = true
        } else if a == "--all" {
          show_all = true
        } else if !a.has_prefix("-") && id is None {
          id = Some(a)
        }
      }
      run_sim_show(wiki_root, id, show_all, as_json)
    }
    "prompt-pack" => {
      let mut as_json = false
      for a in sub_args {
        if a == "--json" {
          as_json = true
        }
      }
      run_sim_prompt_pack(wiki_root, as_json)
    }
    "list" => {
      let mut as_json = false
      for a in sub_args {
        if a == "--json" {
          as_json = true
        }
      }
      run_sim_list(wiki_root, as_json)
    }
    "status" => {
      let mut as_json = false
      for a in sub_args {
        if a == "--json" {
          as_json = true
        }
      }
      run_sim_status(wiki_root, as_json)
    }
    "index" => run_sim_index(wiki_root)
    "new" => {
      let mut id : String? = None
      let mut root_cause : String? = None
      let mut note : String? = None
      let mut opened : String? = None
      let mut context_opt : String? = None
      let mut carried_from : String? = None
      let mut i = 0
      while i < sub_args.length() {
        let a = sub_args[i]
        if a == "--root-cause" && i + 1 < sub_args.length() {
          root_cause = Some(sub_args[i + 1])
          i = i + 2
        } else if a == "--note" && i + 1 < sub_args.length() {
          note = Some(sub_args[i + 1])
          i = i + 2
        } else if a == "--opened" && i + 1 < sub_args.length() {
          opened = Some(sub_args[i + 1])
          i = i + 2
        } else if a == "--context" && i + 1 < sub_args.length() {
          context_opt = Some(sub_args[i + 1])
          i = i + 2
        } else if a == "--carried-from" && i + 1 < sub_args.length() {
          carried_from = Some(sub_args[i + 1])
          i = i + 2
        } else if !a.has_prefix("-") && id is None {
          id = Some(a)
          i = i + 1
        } else {
          i = i + 1
        }
      }
      match (id, root_cause) {
        (Some(id_s), Some(rc_s)) =>
          run_sim_new(
            wiki_root,
            id_s,
            rc_s,
            note,
            opened,
            context_opt=context_opt,
            carried_from_opt=carried_from,
          )
        _ => {
          host_eprintln("Usage: wiki-tool sim new <id> --root-cause TEXT [--note TEXT] [--opened YYYY-MM-DD] [--context TEXT] [--carried-from TEXT]")
          2
        }
      }
    }
    "attempt" => {
      let mut id : String? = None
      let mut edit_s : String? = None
      let mut rationale : String? = None
      let predicts : Array[String] = []
      let mut prov : String? = None
      let mut proposed = false
      let mut owner : String? = None
      let mut due : String? = None
      let mut evidence : String? = None
      let mut window : String? = None
      let supersedes : Array[Int] = []
      let mut backfilled = false
      let mut recorded : String? = None
      let mut context_opt : String? = None
      let mut carried_from : String? = None
      let mut attempt_num_opt : Int? = None
      let mut i = 0
      while i < sub_args.length() {
        let a = sub_args[i]
        if a == "--edit" && i + 1 < sub_args.length() {
          edit_s = Some(sub_args[i + 1])
          i = i + 2
        } else if a == "--rationale" && i + 1 < sub_args.length() {
          rationale = Some(sub_args[i + 1])
          i = i + 2
        } else if a == "--predict" && i + 1 < sub_args.length() {
          predicts.push(sub_args[i + 1])
          i = i + 2
        } else if a == "--prov" && i + 1 < sub_args.length() {
          prov = Some(sub_args[i + 1])
          i = i + 2
        } else if a == "--proposed" {
          proposed = true
          i = i + 1
        } else if a == "--owner" && i + 1 < sub_args.length() {
          owner = Some(sub_args[i + 1])
          i = i + 2
        } else if a == "--due" && i + 1 < sub_args.length() {
          due = Some(sub_args[i + 1])
          i = i + 2
        } else if a == "--evidence" && i + 1 < sub_args.length() {
          evidence = Some(sub_args[i + 1])
          i = i + 2
        } else if a == "--window" && i + 1 < sub_args.length() {
          window = Some(sub_args[i + 1])
          i = i + 2
        } else if a == "--supersedes" && i + 1 < sub_args.length() {
          match @core.parse_int_opt(sub_args[i + 1]) {
            Some(v) => supersedes.push(v)
            None => {
              host_eprintln("sim attempt: bad --supersedes number")
              return 2
            }
          }
          i = i + 2
        } else if a == "--backfilled" {
          backfilled = true
          i = i + 1
        } else if a == "--recorded" && i + 1 < sub_args.length() {
          recorded = Some(sub_args[i + 1])
          i = i + 2
        } else if a == "--context" && i + 1 < sub_args.length() {
          context_opt = Some(sub_args[i + 1])
          i = i + 2
        } else if a == "--carried-from" && i + 1 < sub_args.length() {
          carried_from = Some(sub_args[i + 1])
          i = i + 2
        } else if a == "--attempt-num" && i + 1 < sub_args.length() {
          match @core.parse_int_opt(sub_args[i + 1]) {
            Some(v) => attempt_num_opt = Some(v)
            None => {
              host_eprintln("sim attempt: bad --attempt-num value")
              return 2
            }
          }
          i = i + 2
        } else if !a.has_prefix("-") && id is None {
          id = Some(a)
          i = i + 1
        } else {
          i = i + 1
        }
      }
      match (id, edit_s, rationale, prov) {
        (Some(id_v), Some(ed_v), Some(rat_v), Some(prov_v)) =>
          run_sim_attempt(
            wiki_root,
            id_v,
            ed_v,
            rat_v,
            predicts,
            prov_v,
            proposed,
            owner,
            due,
            evidence,
            window,
            supersedes,
            backfilled,
            recorded,
            context_opt=context_opt,
            carried_from_opt=carried_from,
            attempt_num_opt=attempt_num_opt,
          )
        _ => {
          host_eprintln("sim attempt: requires <id> --edit --rationale --predict --prov")
          2
        }
      }
    }
    "deploy" => {
      let pos : Array[String] = []
      let mut evidence : String? = None
      let mut window : String? = None
      let supersedes : Array[Int] = []
      let mut at : String? = None
      let mut backfilled = false
      let mut i = 0
      while i < sub_args.length() {
        let a = sub_args[i]
        if a == "--evidence" && i + 1 < sub_args.length() {
          evidence = Some(sub_args[i + 1])
          i = i + 2
        } else if a == "--window" && i + 1 < sub_args.length() {
          window = Some(sub_args[i + 1])
          i = i + 2
        } else if a == "--supersedes" && i + 1 < sub_args.length() {
          match @core.parse_int_opt(sub_args[i + 1]) {
            Some(v) => supersedes.push(v)
            None => {
              host_eprintln("sim deploy: bad --supersedes number")
              return 2
            }
          }
          i = i + 2
        } else if a == "--at" && i + 1 < sub_args.length() {
          at = Some(sub_args[i + 1])
          i = i + 2
        } else if a == "--backfilled" {
          backfilled = true
          i = i + 1
        } else if !a.has_prefix("-") {
          pos.push(a)
          i = i + 1
        } else {
          i = i + 1
        }
      }
      if pos.length() < 2 {
        host_eprintln("Usage: wiki-tool sim deploy <id> <n> --evidence EV")
        return 2
      }
      match (@core.parse_int_opt(pos[1]), evidence) {
        (Some(n), Some(ev)) =>
          run_sim_deploy(
            wiki_root,
            pos[0],
            n,
            ev,
            window,
            supersedes,
            at,
            backfilled=backfilled,
          )
        _ => {
          host_eprintln("Usage: wiki-tool sim deploy <id> <n> --evidence EV")
          2
        }
      }
    }
    "observe" => {
      let pos : Array[String] = []
      let mut observed : String? = None
      let metric_vals : Array[String] = []
      let fixed_targets : Array[String] = []
      let missed_targets : Array[String] = []
      let mut source : String? = None
      let mut met : String? = None
      let mut at : String? = None
      let mut force = false
      let mut backfilled = false
      let mut allow_uncommitted = false
      let mut i = 0
      while i < sub_args.length() {
        let a = sub_args[i]
        if a == "--observed" && i + 1 < sub_args.length() {
          observed = Some(sub_args[i + 1])
          i = i + 2
        } else if a == "--metric-value" && i + 1 < sub_args.length() {
          metric_vals.push(sub_args[i + 1])
          i = i + 2
        } else if a == "--fixed" && i + 1 < sub_args.length() {
          for t in @core.split_by_code(sub_args[i + 1], 44) {
            let tt = @core.trim(t)
            if tt.length() > 0 {
              fixed_targets.push(tt)
            }
          }
          i = i + 2
        } else if a == "--missed" && i + 1 < sub_args.length() {
          for t in @core.split_by_code(sub_args[i + 1], 44) {
            let tt = @core.trim(t)
            if tt.length() > 0 {
              missed_targets.push(tt)
            }
          }
          i = i + 2
        } else if a == "--source" && i + 1 < sub_args.length() {
          source = Some(sub_args[i + 1])
          i = i + 2
        } else if a == "--met" && i + 1 < sub_args.length() {
          met = Some(sub_args[i + 1])
          i = i + 2
        } else if a == "--at" && i + 1 < sub_args.length() {
          at = Some(sub_args[i + 1])
          i = i + 2
        } else if a == "--force" {
          force = true
          i = i + 1
        } else if a == "--backfilled" {
          backfilled = true
          i = i + 1
        } else if a == "--allow-uncommitted" {
          allow_uncommitted = true
          i = i + 1
        } else if !a.has_prefix("-") {
          pos.push(a)
          i = i + 1
        } else {
          i = i + 1
        }
      }
      if pos.length() < 2 {
        host_eprintln("Usage: wiki-tool sim observe <id> <n> --observed TEXT --source PATH")
        return 2
      }
      match (@core.parse_int_opt(pos[1]), observed, source) {
        (Some(n), Some(obs), Some(src)) =>
          run_sim_observe(
            wiki_root,
            pos[0],
            n,
            obs,
            metric_vals,
            src,
            met,
            at,
            force,
            backfilled=backfilled,
            allow_uncommitted=allow_uncommitted,
            fixed_targets=fixed_targets,
            missed_targets=missed_targets,
          )
        _ => {
          host_eprintln("Usage: wiki-tool sim observe <id> <n> --observed TEXT --source PATH")
          2
        }
      }
    }
    "recheck" => {
      let pos : Array[String] = []
      let mut at : String? = None
      let mut dry_run = false
      let mut backfilled = false
      let mut i = 0
      while i < sub_args.length() {
        let a = sub_args[i]
        if a == "--at" && i + 1 < sub_args.length() {
          at = Some(sub_args[i + 1])
          i = i + 2
        } else if a == "--dry-run" {
          dry_run = true
          i = i + 1
        } else if a == "--backfilled" {
          backfilled = true
          i = i + 1
        } else if !a.has_prefix("-") {
          pos.push(a)
          i = i + 1
        } else {
          i = i + 1
        }
      }
      if pos.length() < 1 {
        host_eprintln("Usage: wiki-tool sim recheck <id> [<n>] [--at ISO] [--backfilled] [--dry-run]")
        return 2
      }
      let n_opt : Int? = if pos.length() >= 2 {
        match @core.parse_int_opt(pos[1]) {
          Some(n) => Some(n)
          None => {
            host_eprintln("sim recheck: bad attempt number '" + pos[1] + "'")
            return 2
          }
        }
      } else {
        None
      }
      run_sim_recheck(
        wiki_root,
        pos[0],
        n_opt,
        at,
        dry_run,
        backfilled=backfilled,
      )
    }
    "observe-due" => {
      let mut now_opt : String? = None
      let mut dry_run = false
      let mut i = 0
      while i < sub_args.length() {
        let a = sub_args[i]
        if a == "--now" && i + 1 < sub_args.length() {
          now_opt = Some(sub_args[i + 1])
          i = i + 2
        } else if a == "--dry-run" {
          dry_run = true
          i = i + 1
        } else {
          i = i + 1
        }
      }
      run_sim_observe_due(wiki_root, now_opt, dry_run)
    }
    "merge" =>
      if sub_args.length() < 2 {
        host_eprintln("Usage: wiki-tool sim merge <from-id> <into-id>")
        2
      } else {
        run_sim_merge(wiki_root, sub_args[0], sub_args[1])
      }
    "audit" => {
      let mut name : String? = None
      let mut at : String? = None
      let mut i = 0
      while i < sub_args.length() {
        let a = sub_args[i]
        if a == "--at" && i + 1 < sub_args.length() {
          at = Some(sub_args[i + 1])
          i = i + 2
        } else if !a.has_prefix("-") && name is None {
          name = Some(a)
          i = i + 1
        } else {
          i = i + 1
        }
      }
      match name {
        Some(nm) => run_sim_audit(wiki_root, nm, at)
        None => {
          host_eprintln("Usage: wiki-tool sim audit <name> [--at ISO]")
          2
        }
      }
    }
    _ => {
      host_eprintln("unknown sim subcommand: " + sub)
      2
    }
  }
}

///|
fn run_cli(raw_args : Array[String]) -> Int {
  let cli_args : Array[String] = []
  for i = 1; i < raw_args.length(); i = i + 1 {
    cli_args.push(raw_args[i])
  }
  let (root_flag, rest) = extract_root_flag(cli_args)
  if rest.length() == 0 ||
    rest[0] == "-h" ||
    rest[0] == "--help" ||
    rest[0] == "help" {
    print_usage()
    return 0
  }
  let wiki_root = match resolve_wiki_root(root_flag) {
    Ok(r) => r
    Err(msg) => {
      host_eprintln("wiki-tool: " + msg)
      return 2
    }
  }
  let cmd = rest[0]
  let args : Array[String] = []
  for i = 1; i < rest.length(); i = i + 1 {
    args.push(rest[i])
  }
  match cmd {
    "lint" => {
      let (baseline, lint_args) = match
        parse_baseline_flags_and_env(args, "lint") {
        Ok(v) => v
        Err(msg) => {
          host_eprintln(msg)
          return 2
        }
      }
      let mut write_index = false
      let mut as_json = false
      for a in lint_args {
        if a == "--write-index" {
          write_index = true
        } else if a == "--json" {
          as_json = true
        }
      }
      run_lint(wiki_root, write_index, as_json, baseline~)
    }
    "index" => {
      let mut rebuild = false
      for a in args {
        if a == "--rebuild" || a == "--write-index" {
          rebuild = true
        }
      }
      run_index(wiki_root, rebuild)
    }
    "status" => {
      let mut as_json = false
      for a in args {
        if a == "--json" {
          as_json = true
        }
      }
      run_status(wiki_root, as_json)
    }
    "query" => {
      let mut as_json = false
      let mut max_hits = 8
      let q_parts : Array[String] = []
      let mut i = 0
      while i < args.length() {
        let a = args[i]
        if a == "--json" {
          as_json = true
          i = i + 1
        } else if a == "--max-hits" && i + 1 < args.length() {
          match @core.parse_int_opt(args[i + 1]) {
            Some(v) => max_hits = v
            None => ()
          }
          i = i + 2
        } else {
          q_parts.push(a)
          i = i + 1
        }
      }
      run_query(wiki_root, @core.join_strings(q_parts, " "), max_hits, as_json)
    }
    "log" => {
      let mut tail_n = 10
      let mut as_json = false
      let mut i = 0
      while i < args.length() {
        let a = args[i]
        if a == "--json" {
          as_json = true
          i = i + 1
        } else if (a == "--tail" || a == "-n") && i + 1 < args.length() {
          match @core.parse_int_opt(args[i + 1]) {
            Some(v) => tail_n = v
            None => ()
          }
          i = i + 2
        } else if !a.has_prefix("-") {
          match @core.parse_int_opt(a) {
            Some(v) => tail_n = v
            None => ()
          }
          i = i + 1
        } else {
          i = i + 1
        }
      }
      run_log(wiki_root, tail_n, as_json)
    }
    "sim" => dispatch_sim(wiki_root, args)
    _ => {
      host_eprintln("wiki-tool: unknown command '" + cmd + "'. Run `wiki-tool --help`.")
      2
    }
  }
}

///|
fn main {
  let rc = run_cli(@env.args())
  if rc != 0 {
    @env.exit(rc)
  }
}
