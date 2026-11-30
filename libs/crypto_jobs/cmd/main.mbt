///|
/// Standalone encrypted-artifact registry fixture application (`SCR-036`, `seal.admit`, `seal.reserve`).
/// Runs the full acceptance scenario across native, wasm, wasm-gc, and js targets.
fn main {
  match @jobs.run_standalone_acceptance_fixture() {
    Ok(report) => {
      println("selune-v030 crypto_jobs standalone fixture: PASS")
      println("checks_passed=" + report.checks_passed.to_string())
      println("primary_release_digest=" + report.primary_release_digest.to_hex())
      println("ciphertext_commitment=" + report.ciphertext_commitment.to_hex())
      println("envelopes_commitment=" + report.envelopes_commitment.to_hex())
      println("worker_parity_digest_1=" + report.worker_parity_digest_1.to_hex())
      println("worker_parity_digest_2=" + report.worker_parity_digest_2.to_hex())
      println("worker_parity_digest_4=" + report.worker_parity_digest_4.to_hex())
      println("worker_parity_digest_8=" + report.worker_parity_digest_8.to_hex())
      println("concurrent_open_digest=" + report.concurrent_open_digest.to_hex())
      println(
        "alias_joint_admission_denied=" +
        report.alias_joint_admission_denied.to_string(),
      )
      println(
        "reimport_duplicate_rejected=" +
        report.reimport_duplicate_rejected.to_string(),
      )
    }
    Err(msg) => abort("crypto_jobs standalone fixture FAILED: " + msg)
  }
}
