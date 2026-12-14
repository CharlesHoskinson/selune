// One durable notification key. External send and local acknowledgement are
// separate. A crash while sending needs reconciliation before retry.
module dbos_delivery {
  var held: bool
  var failed: bool
  var reserved: bool
  var sends: int
  var confirmed: bool
  var cursor: bool

  action init = all { held' = false, failed' = false, reserved' = false, sends' = 0, confirmed' = false, cursor' = false }
  action reserve = all {
    not(reserved), held' = true, failed' = false, reserved' = true, sends' = sends, confirmed' = confirmed, cursor' = cursor
  }
  action send = all {
    reserved, sends <= 1, sends' = sends + 1, held' = held, failed' = failed, reserved' = reserved, confirmed' = confirmed, cursor' = cursor
  }
  action confirm = all {
    sends == 1, confirmed' = true, held' = false, failed' = failed, reserved' = reserved, sends' = sends, cursor' = cursor
  }
  action advance = all {
    confirmed, cursor' = true, held' = held, failed' = failed, reserved' = reserved, sends' = sends, confirmed' = confirmed
  }
  // A documented pre-input rejection can release the reservation.
  // A lost acknowledgement after a send cannot.
  action rejected = all {
    reserved, sends == 0, held' = false, failed' = true, reserved' = false, sends' = sends, confirmed' = confirmed, cursor' = cursor
  }
  action restart = all { held' = held, failed' = failed, reserved' = reserved, sends' = sends, confirmed' = confirmed, cursor' = cursor }
  // An unavailable lead has accepted no input. Inspecting an observed
  // marker or confirming from the original pane has the same effect as an ack.
  action deferInput = all { not(reserved), held' = held, failed' = failed, reserved' = reserved, sends' = sends, confirmed' = confirmed, cursor' = cursor }
  action operatorConfirm = all { held, sends == 1, confirmed' = true, held' = false, failed' = failed, reserved' = reserved, sends' = sends, cursor' = cursor }
  action step = any { reserve, send, confirm, advance, rejected, restart, deferInput, operatorConfirm }
  val inv_unique = sends <= 1 and (not(reserved) implies sends == 0) and (failed implies not(reserved)) and (held implies (reserved and not(confirmed))) and ((sends == 1 and not(confirmed)) implies held)
  val inv_cursor = cursor implies confirmed
  val wit_commit = cursor and sends == 1
  val wit_failed = failed and not(reserved) and sends == 0
  run recoveredTest = init.then(deferInput).then(reserve).then(send).then(restart).expect(held).then(operatorConfirm).then(advance).expect(wit_commit and not(held))
  run failureTest = init.then(reserve).then(rejected).expect(wit_failed)
  run rejectedTest = init.then(reserve).then(rejected).then(restart).then(reserve).then(send).then(confirm).then(advance).expect(wit_commit)
  run uncertainTest = init.then(reserve).then(send).then(restart).expect(reserved and not(confirmed) and not(cursor))
  run deliveredTest = init.then(reserve).then(send).then(restart).then(confirm).then(advance).expect(wit_commit)
}
