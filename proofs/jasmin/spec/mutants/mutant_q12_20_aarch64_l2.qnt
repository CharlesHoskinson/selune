// Deliberate Single-Fault Mutant (`Q12-20`):
// Raises AArch64 Jasmin assurance ceiling in the crypto pack validator from L1
// to L2 (accepting an AArch64 L2 entry).
// Expected outcome under `quint run --invariant=inv_all`: [violation] (exit 1).
module mutant_q12_20_aarch64_l2 {
  type PackEntry = {
    arch: str,
    level_rank: int,
    defines_rewrite_lane: bool,
  }

  var accepted_pack_entries: Set[PackEntry]
  var rejected_pack_entries: int
  var violated_q12_20: bool

  action init = all {
    accepted_pack_entries' = Set(),
    rejected_pack_entries' = 0,
    violated_q12_20' = false,
  }

  // FAULT: allows level_rank <= 2 for aarch64 instead of capping strictly at <= 1 (L1)!
  pure def buggy_pack_entry_ok(e: PackEntry): bool =
    if (e.arch == "aarch64")
      (e.level_rank >= 0 and e.level_rank <= 2 and not(e.defines_rewrite_lane))
    else
      (e.level_rank >= 0 and e.level_rank <= 3)

  action validate_pack_entry = {
    nondet entry = Set(
      { arch: "aarch64", level_rank: 1, defines_rewrite_lane: false },
      { arch: "aarch64", level_rank: 2, defines_rewrite_lane: false },
      { arch: "x86-64",  level_rank: 2, defines_rewrite_lane: true }
    ).oneOf()

    val ok = buggy_pack_entry_ok(entry)
    all {
      accepted_pack_entries' =
        if (ok) accepted_pack_entries.union(Set(entry)) else accepted_pack_entries,
      rejected_pack_entries' =
        if (not(ok)) rejected_pack_entries + 1 else rejected_pack_entries,
      violated_q12_20' =
        (violated_q12_20 or (ok and entry.arch == "aarch64" and (entry.level_rank > 1 or entry.defines_rewrite_lane))),
    }
  }

  action step = validate_pack_entry

  val inv_q12_20_aarch64_l1_cap: bool =
    not(violated_q12_20) and
    accepted_pack_entries.forall(e =>
      (e.arch == "aarch64") implies (e.level_rank <= 1 and not(e.defines_rewrite_lane))
    )

  val inv_all: bool = inv_q12_20_aarch64_l1_cap
}
