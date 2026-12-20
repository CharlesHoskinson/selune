///|
/// Q12-20: Crypto domain pack AArch64 Jasmin L1 assurance ceiling validator.
///
/// Delegates flag decoding, level normalization, and pack section admission
/// directly to the single shared `@ev.validate_aarch64_pack_json` policy in
/// `libs/evidence/aarch64_pack_policy.mbt` (`W4-07`), and governs every entry
/// decision with the dual-prelude `moon prove` kernel
/// `@proofs.q12_aarch64_entry_admissible`.

///|
/// Q12-20: Validate a `silverfire-domain-pack/1` JSON string using the single
/// shared `@ev.validate_aarch64_pack_json` decoder across all 10 pack sections,
/// ensuring every AArch64 Jasmin entry carries max assurance level `<= L1`
/// (`Q12-20[aarch64-level-cap-exceeded]`), strictly typed boolean flags
/// (`Q12-20[malformed-lane-flag]`, `Q12-20[contradictory-lane-flags]`), and
/// defines NO rewrite lane (`Q12-20[aarch64-rewrite-lane-forbidden]`).
pub fn validate_crypto_pack_aarch64_cap(
  json_text : String,
) -> Aarch64PackCheckResult {
  let rep = @ev.validate_aarch64_pack_json(json_text)
  let diagnostics = rep.diagnostics.copy()
  let mut all_ok = rep.ok
  for entry in rep.entries {
    let kernel_ok = @proofs.q12_aarch64_entry_admissible(
        entry.is_aarch64,
        entry.max_level_rank,
        entry.defines_rewrite_lane,
      ) &&
      !entry.contradictory_flags &&
      !entry.malformed_flag
    if !kernel_ok {
      all_ok = false
    }
  }
  {
    ok: all_ok,
    verdict: if all_ok { @ev.Passed } else { @ev.Failed },
    pack_name: rep.pack_name,
    entries_inspected: rep.entries_inspected,
    aarch64_entries_checked: rep.aarch64_entries_checked,
    diagnostics,
  }
}

///|
/// Q12-20: Read a crypto domain pack JSON file from disk and validate the AArch64 L1 cap.
pub fn validate_crypto_pack_aarch64_cap_file(
  path : String,
) -> Aarch64PackCheckResult {
  let text = @fs.read_file_to_string(path) catch {
    _ =>
      return {
        ok: false,
        verdict: @ev.Failed,
        pack_name: "",
        entries_inspected: 0,
        aarch64_entries_checked: 0,
        diagnostics: [
          "Q12-20[aarch64-exceeds-l1]: unable to read crypto domain pack file '" +
          path +
          "'",
        ],
      }
  }
  validate_crypto_pack_aarch64_cap(text)
}
