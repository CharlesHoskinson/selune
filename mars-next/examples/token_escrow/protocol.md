# Token escrow protocol

The sender starts with one token. Locking moves the token to escrow. The sender can cancel before settlement. Settlement credits the recipient and records a receipt. A separate journal tracks the highest acknowledged settlement sequence number. Its three proof obligations remain open.

## ESC-001

The escrow model shall conserve one token across the sender, escrow and recipient accounts.

## ESC-002

The escrow model shall maintain a nonnegative balance in every account.

## ESC-003

When the recipient holds a token, the escrow model shall retain a settlement receipt.

## ESC-004

The escrow model shall preserve conservation, nonnegative balances and receipted delivery in every reachable state.

## ESC-005

When an account holds a positive balance, the debit operation shall reduce that balance by subtracting one token.

## ESC-006

When the sender cancels a locked transfer, the escrow model shall conserve the total token balance.

## ESC-007

The escrow model shall keep the recipient balance greater than or equal to zero.

## ESC-008

When the journal receives a settlement sequence number, the journal shall preserve or increase its acknowledged sequence number.

## ESC-009

When the journal receives a settlement sequence number twice, the journal shall produce the same acknowledged sequence number as after the first delivery.

## ESC-010

When the journal receives two settlement sequence numbers, the journal shall produce the same acknowledged sequence number in either delivery order.
