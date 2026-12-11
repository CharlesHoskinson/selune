///| Observe only the cancellation projection of a production queue.
fn main {
  let args = @env.args()
  if args.length() != 3 || (args[2] != "control" && args[2] != "baseline") {
    abort("usage: mars_cancel_adapter ACTIONS.json baseline|control")
  }
  let text = @fs.read_file_to_string(args[1]) catch { _ => abort("missing actions") }
  let trace = match @sim.parse_itf(text) { Ok(t) => t; Err(e) => abort(@debug.to_string(e)) }
  match @sim.cancellation_observations(trace, args[2] == "control") {
    Ok(values) => println(Json::array(values).stringify())
    Err(e) => abort(e)
  }
}
