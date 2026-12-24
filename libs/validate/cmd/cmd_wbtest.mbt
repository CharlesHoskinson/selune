///| Native unit tests for `hoskinson/agentic_validate/cmd` covering trust loading,
/// Draft 2020-12 evidence schema validation, SQLite PersistentEvidenceCache, and CLI parsing.

///|
test "trust config fails closed on missing or weak secrets and enforces writer registry" {
  let empty : Map[String, String] = Map([])
  assert_true(load_supervisor_trust_config(env_override=Some(empty)) is Err(_))

  let weak : Map[String, String] = Map([
    ("SELUNE_BUILDER_ID", "https://selune.test/b1"),
    ("SELUNE_ATTESTATION_KEY_HEX", "abcd"),
    ("SELUNE_TRUSTED_WRITERS_JSON", "{\"w1\":\"" + repeat_char('a', 64) + "\"}"),
  ])
  assert_true(load_supervisor_trust_config(env_override=Some(weak)) is Err(_))

  let ok_env : Map[String, String] = Map([
    ("SELUNE_BUILDER_ID", "https://selune.test/b1"),
    ("SELUNE_ATTESTATION_KEY_HEX", repeat_char('1', 64)),
    ("SELUNE_TRUSTED_WRITERS_JSON", "{\"w1\":\"" + repeat_char('2', 64) + "\"}"),
  ])
  let cfg = match load_supervisor_trust_config(env_override=Some(ok_env)) {
    Ok(c) => c
    Err(e) => fail("unexpected trust error: " + e.message())
  }
  assert_eq(cfg.builder_id, "https://selune.test/b1")
  assert_true(cfg.writer_secret_for("w1") is Ok(_))
  assert_true(cfg.writer_secret_for("rogue") is Err(UntrustedWriterError(_)))
}

///|
test "Draft 2020-12 evidence schema parser rejects tampering and extra fields" {
  let rec = mk_test_record("tests:unit", @ev.Passed)
  let raw = rec.to_canonical_json()
  let reparsed = match parse_and_validate_evidence_json(raw) {
    Ok(r) => r
    Err(e) => fail("valid record rejected: " + e)
  }
  assert_eq(reparsed.evidence_id(), rec.evidence_id())

  // Extra unexpected field rejected
  let with_extra = str_slice(raw, 0, raw.length() - 1) + ",\"bogus\":1}"
  assert_true(parse_and_validate_evidence_json(with_extra) is Err(_))

  // Timeout with cacheable=true rejected (Draft 2020-12 allOf)
  let rec_to = mk_test_record("tests:slow", @ev.Timeout)
  let raw_to = rec_to.to_canonical_json()
  let bad_cacheable = str_slice(raw_to, 0, raw_to.length() - 1) + ",\"cacheable\":true}"
  assert_true(parse_and_validate_evidence_json(bad_cacheable) is Err(_))
}

///|
test "SQLite PersistentEvidenceCache enforces HMAC, quarantine, tamper eviction, and drift" {
  match suite_13_cache_untrusted_nonservable_quarantine_tamper() {
    Ok(_) => ()
    Err(e) => fail(e)
  }
  match suite_14_cache_sampling_1pct_100pct_and_drift_fail_closed() {
    Ok(_) => ()
    Err(e) => fail(e)
  }
}

///|
test "CLI parser handles validate and job flags faithfully" {
  let v_argv = [
    "validate-cli",
    "validate",
    "--method",
    "moon-test",
    "--candidate",
    "cand:c1",
    "--candidate-dir",
    "/tmp/proj",
    "--closure-digest",
    "cl:sha256:" + repeat_char('a', 64),
    "--obligation",
    "tests:core",
    "--spec-digest",
    "spec:sha256:" + repeat_char('b', 64),
    "--toolchain-digest",
    TEST_TOOLCHAIN_DIGEST,
    "--definitions",
    "def:pkg/mod/fn1",
    "def:pkg/mod/fn2",
    "--flags",
    "packages/core",
    "--timeout-s",
    "45",
    "--memory-mb",
    "1024",
    "--overlay-candidate",
    "--sample-rate-bps",
    "1000",
    "--writer-id",
    "w1",
  ]
  let va = match parse_validate_args(v_argv) {
    Ok(a) => a
    Err(e) => fail("parse_validate_args failed: " + e)
  }
  assert_eq(va.method_str, "moon-test")
  assert_eq(va.definitions.length(), 2)
  assert_eq(va.flags, ["packages/core"])
  assert_eq(va.timeout_s, 45)
  assert_eq(va.memory_mb, 1024)
  assert_eq(va.overlay_candidate, true)
  assert_eq(va.sample_rate_bps, 1000)

  let j_argv = [
    "validate-cli",
    "job",
    "--candidate-dir",
    "/tmp/proj",
    "--timeout-s",
    "12",
    "--memory-mb",
    "512",
    "--",
    "/usr/bin/echo",
    "hi",
  ]
  let ja = match parse_job_args(j_argv) {
    Ok(a) => a
    Err(e) => fail("parse_job_args failed: " + e)
  }
  assert_eq(ja.candidate_dir, "/tmp/proj")
  assert_eq(ja.timeout_s, 12)
  assert_eq(ja.memory_mb, 512)
  assert_eq(ja.inner_cmd, ["/usr/bin/echo", "hi"])
}

///|
test "trust config supports separate keyfiles with hex prefix and writers wrapper" {
  let td = match host_mkdtemp("m3-trust-files-") {
    Some(d) => d
    None => fail("mkdtemp failed")
  }
  let ak_path = td + "/att.key"
  let tw_path = td + "/writers.json"
  ignore(write_text_file(ak_path, "hex:" + repeat_char('a', 64) + "\n"))
  ignore(
    write_text_file(
      tw_path,
      "{\"writers\":{\"w-file\":\"hex:" + repeat_char('b', 64) + "\"}}\n",
    ),
  )
  let empty_env : Map[String, String] = Map([])
  let cfg = match
    load_supervisor_trust_config(
      attestation_key_file=Some(ak_path),
      trusted_writers_file=Some(tw_path),
      builder_id=Some("https://selune.test/file-builder"),
      env_override=Some(empty_env),
    ) {
    Ok(c) => c
    Err(e) => {
      host_rm_rf(td)
      fail("separate keyfiles failed: " + e.message())
    }
  }
  host_rm_rf(td)
  assert_eq(cfg.builder_id, "https://selune.test/file-builder")
  assert_true(cfg.attestation_keyid.has_prefix("hmac-sha256:supervisor:"))
  assert_true(cfg.writer_secret_for("w-file") is Ok(_))
}

///|
test "Q14 binds the checker to the selected SDK and rejects missing or empty tools" {
  let td = match host_mkdtemp("q14-checker-") {
    Some(d) => d
    None => fail("mkdtemp failed")
  }
  defer host_rm_rf(td)
  let path = td + "/bin/moonc-prove"
  assert_true(q14_checker_digest(td) is Err(_))
  ignore(host_mkdir_p(td + "/bin"))
  assert_true(write_text_file(path, "") is Ok(_))
  assert_true(q14_checker_digest(td) is Err(_))
  assert_true(write_text_file(path, "first") is Ok(_))
  assert_eq(q14_checker_digest(td), Ok(@ev.sha256_bytes_hex(b"first")))
  assert_true(write_text_file(path, "second") is Ok(_))
  assert_eq(q14_checker_digest(td), Ok(@ev.sha256_bytes_hex(b"second")))
}

///|
test "R7 PATH moon with no default home resolves toolchain root" {
  let td = match host_mkdtemp("r7-path-moon-") {
    Some(d) => d
    None => fail("mkdtemp failed")
  }
  let toolchain = td + "/toolchain"
  let fake_home = td + "/empty-home"
  ignore(host_mkdir_p(toolchain + "/bin"))
  ignore(host_mkdir_p(fake_home))
  ignore(write_text_file(toolchain + "/bin/moon", "#!/bin/sh\nexit 0\n"))
  match host_run_proc(["/bin/chmod", "+x", toolchain + "/bin/moon"]) {
    Ok(outcome) =>
      if outcome.exit_code != Some(0) {
        host_rm_rf(td)
        fail("chmod of fake moon failed")
      }
    Err(e) => {
      host_rm_rf(td)
      fail("chmod of fake moon failed: " + e)
    }
  }
  let saved_home = host_getenv_opt("HOME")
  let saved_path = host_getenv_opt("PATH")
  let saved_moon_home = host_getenv_opt("MOON_HOME")
  host_setenv("HOME", fake_home)
  host_setenv("PATH", toolchain + "/bin:/usr/bin:/bin")
  host_unsetenv("MOON_HOME")
  let resolved = host_default_moon_home()
  match saved_home {
    Some(v) => host_setenv("HOME", v)
    None => host_unsetenv("HOME")
  }
  match saved_path {
    Some(v) => host_setenv("PATH", v)
    None => host_unsetenv("PATH")
  }
  match saved_moon_home {
    Some(v) => host_setenv("MOON_HOME", v)
    None => host_unsetenv("MOON_HOME")
  }
  let expected = host_abspath(toolchain)
  host_rm_rf(td)
  assert_eq(resolved, expected)
}

///
test "rlimit-as-nproc fallback mode enforces limits when systemd scope disabled" {
  let td = match host_mkdtemp("m3-rlimit-") {
    Some(d) => d
    None => fail("mkdtemp failed")
  }
  let cand = td + "/cand"
  ignore(host_mkdir_p(cand))
  let res = run_in_sandbox(
    SandboxRunConfig::make(
      candidate_dir=cand,
      timeout_s=10,
      memory_mb=256,
      use_systemd_memory_cap=false,
    ),
    ["/usr/bin/true"],
  )
  host_rm_rf(td)
  match res {
    Ok(r) => {
      assert_eq(r.limit_mechanism, "rlimit-as-nproc")
      assert_eq(r.limit_enforcement_verified, true)
      assert_eq(r.memory_mb, 256)
      assert_eq(r.enforced_tasks_max, 512)
      // On hosts where the current UID already exceeds 512 total threads, the Linux kernel
      // strictly enforces RLIMIT_NPROC=512 by rejecting clone() with EAGAIN (fail-closed!).
      let ok_or_eagain = r.exit_code == Some(0) ||
        (r.exit_code == Some(1) && r.stderr.contains("Resource temporarily unavailable"))
      if !ok_or_eagain {
        let code_str = match r.exit_code {
          Some(c) => c.to_string()
          None => "None"
        }
        fail(
          "rlimit-as-nproc fallback unexpected outcome: exit_code=\{code_str}, stderr=\{r.stderr}",
        )
      }
    }
    Err(e) => fail("rlimit fallback failed: " + e)
  }
}
