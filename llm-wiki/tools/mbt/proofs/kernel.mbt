///|
/// Pure `moon prove`-verified invariants for `llm-wiki` structural lint and SIM status.
/// Zero external imports and zero `proof_axiomatized` assumptions.

///|
/// Required frontmatter key count: 5 base keys (title, type, tags, sources, last_updated),
/// plus 3 additional keys (date, source_file, source_url) for source pages.
pub fn required_frontmatter_count(is_source_page : Bool) -> Int where {
  proof_ensure: res => if is_source_page { res == 8 } else { res == 5 },
} {
  if is_source_page {
    8
  } else {
    5
  }
}

///|
/// Missing frontmatter field count consistency:
/// bounded in `0 <= missing <= required`, and `0` iff all required keys are present.
pub fn frontmatter_missing_count(
  required : Int,
  present : Int,
) -> Int where {
  proof_require: required >= 1 && required <= 64 && present >= 0 && present <= required,
  proof_ensure: res => res >= 0 && res <= required && (res == 0) == (present == required),
} {
  required - present
}

///|
/// Section count sum consistency: total indexed wiki pages equals the sum of all 4 sections
/// without overflow under bounded repository sizes.
pub fn index_section_total(
  sources : Int,
  entities : Int,
  concepts : Int,
  syntheses : Int,
) -> Int where {
  proof_require: sources >= 0 &&
    sources <= 100000 &&
    entities >= 0 &&
    entities <= 100000 &&
    concepts >= 0 &&
    concepts <= 100000 &&
    syntheses >= 0 &&
    syntheses <= 100000,
  proof_ensure: res => res == sources + entities + concepts + syntheses &&
    res >= sources &&
    res >= entities &&
    res >= concepts &&
    res >= syntheses,
} {
  sources + entities + concepts + syntheses
}

///|
/// Index coverage bijection consistency:
/// `indexed_pages` matches `total_pages - missing_from_index + extra_in_index`,
/// and when both `missing_from_index == 0` and `extra_in_index == 0`, `indexed_pages == total_pages`.
pub fn index_coverage_ok(
  total_pages : Int,
  indexed_pages : Int,
  missing_from_index : Int,
  extra_in_index : Int,
) -> Bool where {
  proof_require: total_pages >= 0 &&
    total_pages <= 1000000 &&
    indexed_pages >= 0 &&
    indexed_pages <= 1000000 &&
    missing_from_index >= 0 &&
    missing_from_index <= total_pages &&
    extra_in_index >= 0 &&
    extra_in_index <= indexed_pages &&
    indexed_pages == total_pages - missing_from_index + extra_in_index,
  proof_ensure: res => res == (missing_from_index == 0 && extra_in_index == 0) &&
    (!res || indexed_pages == total_pages),
} {
  missing_from_index == 0 && extra_in_index == 0
}

///|
/// Orphan-detection inbound edge update:
/// self-links and `index.md` catalog links never count as inbound edges;
/// a real cross-page link strictly increments inbound count (`res > inbound` and `res >= 1`).
pub fn record_inbound_edge(
  inbound : Int,
  is_self_link : Bool,
  is_index_md_link : Bool,
) -> Int where {
  proof_require: inbound >= 0 && inbound < 1000000000,
  proof_ensure: res => if is_self_link || is_index_md_link {
      res == inbound
    } else {
      res == inbound + 1 && res > inbound && res >= 1
    },
} {
  if is_self_link || is_index_md_link {
    inbound
  } else {
    inbound + 1
  }
}

///|
/// Orphan predicate soundness: a page is an orphan iff its valid cross-page inbound count is 0.
pub fn is_orphan_count(inbound : Int) -> Bool where {
  proof_require: inbound >= 0,
  proof_ensure: res => res == (inbound == 0),
} {
  inbound == 0
}

///|
/// SIM consecutive-window streak update: resets to 0 on miss/unknown and strictly increments on met.
pub fn sim_next_streak(prev_streak : Int, window_met : Bool) -> Int where {
  proof_require: prev_streak >= 0 && prev_streak < 1000000,
  proof_ensure: res => if window_met {
      res == prev_streak + 1 && res >= 1
    } else {
      res == 0
    },
} {
  if window_met {
    prev_streak + 1
  } else {
    0
  }
}

///|
/// SIM fixed-status soundness: an entry counts as `fixed` iff the latest judged attempt met
/// in at least `FIXED_WINDOWS` (2) consecutive windows.
pub fn sim_is_fixed(last_final_met : Bool, streak : Int) -> Bool where {
  proof_require: streak >= 0,
  proof_ensure: res => res == (last_final_met && streak >= 2),
} {
  last_final_met && streak >= 2
}

///|
test "verified wiki and SIM kernels match runtime behavior" {
  assert_eq(required_frontmatter_count(false), 5)
  assert_eq(required_frontmatter_count(true), 8)
  assert_eq(frontmatter_missing_count(5, 5), 0)
  assert_eq(frontmatter_missing_count(8, 6), 2)
  assert_eq(index_section_total(12, 7, 7, 3), 29)
  assert_true(index_coverage_ok(29, 29, 0, 0))
  assert_false(index_coverage_ok(29, 28, 1, 0))
  assert_false(index_coverage_ok(29, 30, 0, 1))
  assert_eq(record_inbound_edge(0, true, false), 0)
  assert_eq(record_inbound_edge(0, false, true), 0)
  assert_eq(record_inbound_edge(0, false, false), 1)
  assert_true(is_orphan_count(0))
  assert_false(is_orphan_count(1))
  assert_eq(sim_next_streak(1, true), 2)
  assert_eq(sim_next_streak(2, false), 0)
  assert_false(sim_is_fixed(true, 1))
  assert_true(sim_is_fixed(true, 2))
  assert_false(sim_is_fixed(false, 2))
}
