///|
test "verified kernel runtime sanity checks" {
  assert_eq(clamp_vital(-5), 0)
  assert_eq(clamp_vital(12), 12)
  assert_eq(clamp_vital(99), 20)
  assert_eq(apply_damage(3, 4), 0)
  assert_eq(apply_damage(20, 4), 16)
  assert_eq(apply_food(17, 6), 20)
  assert_eq(apply_food(10, 2), 12)
  assert_eq(merge_stacks(40, 50, 64), (64, 26))
  assert_eq(merge_stacks(1, 1, 1), (1, 1))
  assert_eq(merge_stacks(10, 20, 64), (30, 0))
  assert_eq(split_stack(1), (1, 0))
  assert_eq(split_stack(5), (3, 2))
  assert_eq(split_stack(64), (32, 32))
  assert_eq(transfer(20, 60, 10, 64), (16, 64))
  assert_eq(transfer(5, 10, 64, 64), (0, 15))
  assert_eq(wear_tool(132), 131)
  assert_eq(wear_tool(1), 0)

  // One coal (80s) smelts 8 raw iron over 1600 ticks of 50 ms and ends Idle.
  let mut f_in = 8
  let mut f_fuel = 1
  let mut f_out = 0
  let mut burn = 0
  let mut prog = 0
  let mut total_smelted = 0
  for _t in 0..<1600 {
    let (ni, nf, no, nb, np, sm) = furnace_tick(
      f_in, f_fuel, f_out, burn, prog, 50, 80000,
    )
    f_in = ni
    f_fuel = nf
    f_out = no
    burn = nb
    prog = np
    total_smelted = total_smelted + sm
  }
  assert_eq(f_in, 0)
  assert_eq(f_fuel, 0)
  assert_eq(f_out, 8)
  assert_eq(burn, 0)
  assert_eq(prog, 0)
  assert_eq(total_smelted, 8)

  // Full output slot (64) halts smelting and preserves input.
  let (ni2, _nf2, no2, _nb2, _np2, sm2) = furnace_tick(
    5, 0, 64, 5000, 0, 5000, 80000,
  )
  assert_eq(ni2, 5)
  assert_eq(no2, 64)
  assert_eq(sm2, 0)
}
