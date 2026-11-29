///|
test "proof kernel runtime sanity checks" {
  assert_true(
    @proofs.shard_key_is_deterministic(10L, 20L, 30L, 1L, 10L, 20L, 30L, 1L),
  )
  assert_true(@proofs.manifest_digest_order_invariant(100L, 200L, 50L, 90L))
  assert_true(@proofs.accept_dag_edge(1L, 2L))
  assert_false(@proofs.dag_rejects_self_loop(5L))
  assert_false(@proofs.dag_rejects_two_cycle(3L, 7L))
  assert_true(@proofs.dag_rejects_three_cycle(1L, 4L, 9L))
  assert_true(@proofs.is_single_revision_edge(42L, 42L, 42L, 42L))
  assert_false(@proofs.is_single_revision_edge(42L, 42L, 42L, 43L))
  assert_true(@proofs.overlay_is_live(1030L, 1000L, 60L))
  assert_false(@proofs.overlay_is_live(1061L, 1000L, 60L))
}
