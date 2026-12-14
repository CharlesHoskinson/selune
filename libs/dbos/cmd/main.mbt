///|
fn main {
  match @env.args() {
    [_, "slot", raw] => {
      let minute = @string.parse_int(raw) catch { _ => @env.exit(2) }
      println(
        if @proofs.watch_due(minute) {
          "watch"
        } else if @proofs.tick_due(minute) {
          "tick"
        } else {
          "skip"
        },
      )
    }
    [_, "deliver", lead, claimed, sent] =>
      println(
        @proofs.may_send(lead == "true", claimed == "true", sent == "true"),
      )
    [_, "tick", minute] =>
      println(
        @proofs.tick_due(
          match minute {
            "7" => 7
            "27" => 27
            "47" => 47
            _ => -1
          },
        ),
      )
    [_, "item", done, action, flagged, due] =>
      println(
        @proofs.item_action(
          done == "true",
          action == "true",
          flagged == "true",
          due == "true",
        ),
      )
    [_, "plan", kind, target, revision, key] => {
      let raw = @selune_dbos.plan(kind, target, revision, key)
      if raw.is_empty() {
        @env.exit(2)
      }
      println(raw)
    }
    [_, "outcome", code] =>
      println(
        @selune_dbos.outcome(
          match code {
            "0" => 0
            "-1" => -1
            _ => 1
          },
        ),
      )
    [_, "prefix", expected, seen, prefix_ok, last_ok] => {
      let n = match expected {
        "1" => 1
        "2" => 2
        _ => 0
      }
      let k = match seen {
        "1" => 1
        "2" => 2
        _ => 0
      }
      println(
        @proofs.valid_prefix(n, k, prefix_ok == "true", last_ok == "true"),
      )
    }
    [_, "advance", kind, outcome, count] =>
      println(
        @proofs.allow_proof(
          kind == "verify",
          outcome == "passed",
          if count == "1" {
            1
          } else {
            0
          },
        ),
      )
    [_, "evidence", status, result] =>
      println(@selune_dbos.evidence(status, result))
    _ => @env.exit(2)
  }
}
