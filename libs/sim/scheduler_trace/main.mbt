///|
fn[T] exit_error(message : String) -> T {
  eprintln(message)
  @env.exit(1)
}

///|
/// Emit a fresh scheduler run, or act as the authorized MARS differential adapter.
fn main {
  let args = @env.args()
  if args.length() == 8 && args[1] == "capture-git" {
    let tc = args[6]
    let config = @q.GitMoonConfig::new(args[2], args[3], tc, branch="master")
    let revisions = { "cand:1": args[4], "cand:2": args[5] }
    let digests = { "def:1": "if:sha256:def1:v1", "def:2": "if:sha256:def2:v1" }
    let process = @hp.real_process_service()
    let services = match
      @q.build_real_git_moon_services(
        config,
        process,
        @rt.ClockService::fake(0L),
        @rt.TraceService::in_memory(),
        digests,
        revisions,
      ) {
      Ok(s) => s
      Err(e) => exit_error(e)
    }
    let base = (services.store.head_revision)()
    let capture = match @sim.capture_scheduler_wave(services, tc) {
      Ok(v) => v
      Err(e) => exit_error(e)
    }
    guard capture is Object(trace) else { exit_error("invalid capture") }
    let head = (services.store.head_revision)()
    guard head != base else {
      exit_error("Git publication did not advance the ref")
    }
    trace["#meta"] = Json::object({
      "source": "git-moon",
      "base": Json::string(base),
      "head": Json::string(head),
      "candidate1": Json::string(args[4]),
      "candidate2": Json::string(args[5]),
      "toolchain_digest": Json::string(tc),
      "moon_version": Json::string(args[7]),
    })
    println(Json::object(trace).stringify())
  } else {
    guard args.length() == 3 else {
      exit_error("expected ACTIONS.json baseline|control")
    }
    guard args[2] == "baseline" || args[2] == "control" else {
      exit_error("expected baseline or control")
    }
    let text = @fs.read_file_to_string(args[1]) catch {
      _ => exit_error("cannot read action inputs")
    }
    guard @sim.parse_itf(text) is Ok(trace) else {
      exit_error("invalid action inputs")
    }
    match @sim.scheduler_queue_observations(trace, args[2] == "control") {
      Ok(values) => println(Json::array(values).stringify())
      Err(e) => exit_error(e)
    }
  }
}
