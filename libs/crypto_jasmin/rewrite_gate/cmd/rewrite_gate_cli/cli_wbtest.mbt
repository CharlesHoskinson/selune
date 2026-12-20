///|
/// Whitebox tests for `rewrite_gate_cli` subcommands (`Q12-08`, `Q12-14`, `Q12-15`,
/// `Q12-16`, `Q12-17`, `Q12-18`, `Q12-19`, `Q12-20`).

///|
test "rewrite_gate_cli: --help, check-pack, check-slh, diff-instr, and unknown subcommand" {
  let (rc_help, out_help) = run_cli(["rewrite_gate_cli", "--help"])
  assert_eq(rc_help, 0)
  assert_true(out_help.contains("check-ro"))
  assert_true(out_help.contains("check-pack"))

  let (rc_pack, out_pack) = run_cli([
    "rewrite_gate_cli", "check-pack", "--pack", "../../silverfire_mt/crypto-domain-pack.json",
  ])
  assert_eq(rc_pack, 0)
  assert_true(out_pack.contains("\"ok\":true"))
  assert_true(out_pack.contains("\"selune-crypto-mt\""))

  let (rc_slh, out_slh) = run_cli([
    "rewrite_gate_cli", "check-slh", "--ref-jazz", "../jazz/x86_64/noncrypto_bounded_checksum.jazz",
    "--cand-jazz", "../jazz/x86_64/noncrypto_bounded_checksum.jazz",
  ])
  assert_eq(rc_slh, 0)
  assert_true(out_slh.contains("\"ok\":true"))

  // diff-instr MUST reject omitted --cand-asm (W4-06 mandatory assembly)
  let (rc_diff_no_asm, out_diff_no_asm) = run_cli([
    "rewrite_gate_cli", "diff-instr", "--ref-jazz", "../jazz/x86_64/noncrypto_bounded_checksum.jazz",
    "--cand-jazz", "../jazz/x86_64/noncrypto_bounded_checksum.jazz",
  ])
  assert_eq(rc_diff_no_asm, 1)
  assert_true(out_diff_no_asm.contains("Q12-14[missing-candidate-asm]"))

  let (rc_unk, out_unk) = run_cli(["rewrite_gate_cli", "bogus-sub"])
  assert_eq(rc_unk, 2)
  assert_true(out_unk.contains("unknown subcommand"))
}
