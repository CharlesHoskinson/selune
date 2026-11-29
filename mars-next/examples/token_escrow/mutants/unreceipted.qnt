// One sender transfers one indivisible token through an escrow to one recipient.
// The sender may cancel before settlement. A settled transfer has a receipt.
module token_escrow {
  var sender: int
  var escrow: int
  var recipient: int
  var receipt: bool

  action init = all { sender' = 1, escrow' = 0, recipient' = 0, receipt' = false }
  action lock = all {
    sender == 1, sender' = 0, escrow' = 1, recipient' = recipient, receipt' = receipt
  }
  action cancel = all {
    escrow == 1, sender' = 1, escrow' = 0, recipient' = recipient, receipt' = receipt
  }
  action settle = all {
    escrow == 1, sender' = sender, escrow' = 0, recipient' = 1, receipt' = false
  }
  action idle = all { sender' = sender, escrow' = escrow, recipient' = recipient, receipt' = receipt }
  action step = any { lock, cancel, settle, idle }

  val inv_conserved = sender + escrow + recipient == 1
  val inv_nonnegative = sender >= 0 and escrow >= 0 and recipient >= 0
  val inv_receipted = (recipient > 0) implies receipt
  val inv_all = inv_conserved and inv_nonnegative and inv_receipted
  val wit_settled = recipient == 1 and receipt
  run settlesTest = init.then(lock).then(settle).expect(wit_settled)
}
