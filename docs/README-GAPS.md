# README gaps for the owner (2026-11-28)

> **Status pointer (2026-12-23, `28fdeb4c`):** Historical audit snapshot from `2026-11-28`; the body below is preserved untouched.
> Current `master` (`28fdeb4c`, ahead of `v0.7.0` and `silverfire-v1.1.0`) targets MoonBit 1.0 RC3 (`moonc v1.0.0-rc3+59b6157b9`, `moon 0.1.20261218`, `moonbitlang/x@0.5.10`, `mars1 1.1.0`).
> See `docs/README-GAPS-PROGRESS.md` for historical closure receipts and `toolchain.lock` for active RC3 pins.

Found while rewriting README.md sections from the code. Each gap is something the old README claimed or implied that the code does not do, does only partly, or does only in tests. The new README prose leaves these out until they are fixed.

## Part 1: Technology stack deep dive (entries 1 to 91)


Each entry: the gap, the README claim it affects (the current README text unless stated), evidence, suggested resolution. The rewrite in DEEPDIVE.md leaves every gap out of its prose. Ordered by how badly a reader who trusts the current README is misled: first, headline mechanisms that the production path does not run; then wrong numbers and wrong descriptions; then latent defects and stale references.

## A. Headline mechanisms the production path does not run

1. Production fact store does not use libs/identity.
   Claim: "Selûne separates six content-addressed identifiers ... canonical SHA-256 of the .mbti entry / alpha-normalized AST / closure.mbt triples" (section 1).
   Evidence: only libs/identity/cli/moon.pkg:4 imports hoskinson/agentic_identity. libs/cli/cmd/facts.mbt:822-826, 893-896, 1286-1294 compute their own digests with sha256_str_hex.
   Resolution: call compute_interface_digest, compute_body_digest and compute_closure_digest from facts.mbt, or document the facts.mbt scheme as the production scheme.

2. Published LogicalDefId is name-based; a rename changes it.
   Claim: "LogicalDefId: Assigned once; preserved across compiler-resolved Rename operations".
   Evidence: libs/cli/cmd/facts.mbt:828, 898 (`def:<pkg>/<kind>/<name>`); LogicalIdRegistry.record_rename used only in libs/identity/identity_test.mbt:111-126. libs/edit/oplog.mbt:195-198 keeps rename edges separately.
   Resolution: persist a LogicalIdRegistry or the op-log rename edges across publishes.

3. Selective recheck (compute_invalidation_plan, classify_change) has no production caller.
   Claim: section 1 opener (separate digests so body edits do not force caller rechecks).
   Evidence: rg outside libs/identity finds nothing; only libs/identity/identity_test.mbt:319-378.
   Resolution: wire the plan into libs/queue and libs/cache, or drop the selective-recheck claim.

4. Production commit never rejects a stale read; a second concurrent ReplaceBody silently overwrites the first.
   Claim: "read-set concurrency; Selûne detects the changed InterfaceDigest, replays ..." (section 4).
   Evidence: libs/cli/cmd/commit_queue_bridge.mbt:950, 994-997 (mismatches only enable rename lifting); edit_validate.mbt:467-510 (unconditional overwrite); conflict taxonomy only in libs/edit/types.mbt:179-189, replay.mbt:175-260.
   Resolution: port libs/edit conflict checks into cmd_commit so a body-digest mismatch on an edited definition returns status conflict.

5. Production agentic CLI does not use libs/edit (typed EditOp, ReadEntry, ReplayEngine, OperationLog).
   Claim: "Typed EditOp plans (libs/edit): candidates submit structured operations ... Landed operations persist in an operation log."
   Evidence: libs/cli/cmd/moon.pkg:3-17 (no @edit import); edit_validate.mbt:429-445 dispatches on JSON string `op`; libs/edit/cmd/main.mbt:102-517 is a standalone CLI no bin/ or scripts/ entry calls.
   Resolution: parse plans into @edit.EditPlan and call ReplayEngine::replay, or describe libs/edit as a separate library. The rewrite heading for section 4 drops libs/edit.

6. Replay re-runs the whole module, not "only affected tests"; the evidence cache only counts hits.
   Claim: "re-runs only affected tests, and lands both."
   Evidence: libs/cli/cmd/edit_validate.mbt:1966-1995 (hits counted), 1998-2024 (unscoped moon check / moon test -v); commit_queue_bridge.mbt:1080-1097.
   Resolution: scope moon test to affected packages and skip cached ones, or drop the claim.

7. Production never batches; speculative prefixes and bisection run only in tests and libs/sim.
   Claim: "Speculative batching and O(log N) bisection (libs/queue): compatible candidates validate together once and bisect on failure."
   Evidence: commit_queue_bridge.mbt:733-835 (one-candidate queue per commit); process_speculative_wave/bisect_batch callers only in libs/queue/queue_test.mbt:122,209,494,532, git_e2e_test.mbt:252, libs/sim/fleet_sim.mbt:571.
   Resolution: add a persistent batching queue, or state one candidate per commit call.

8. Bisection is neither "validate together once" nor O(log N).
   Claim: same as 7.
   Evidence: libs/queue/engine.mbt:1604-1609 (one whole-program check per prefix 1..depth), 1405-1433 (ejected half returns to Proposed, evidence cleared); types.mbt:200 (depth 3). No test measures a log N bound.
   Resolution: describe prefix speculation to depth 3 with halving, or add an analysis.

9. Inside the production CommitQueue run, compiler and test services always return Passed and the proof service returns Unknown, so the queue's whole-program backstop checks nothing.
   Claim: "routes each call through the MoonBit CommitQueue as a one-candidate batch."
   Evidence: commit_queue_bridge.mbt:664-714; engine.mbt:1170-1188.
   Resolution: connect the real bwrap moon check to CompilerService, or document that compilation happens in validate.

10. The landing gate does not use libs/evidence, libs/cache, libs/policy, libs/context, libs/validate or libs/crypto_ffi. The CLI writes its own evidence records, whose ids libs/evidence verify_integrity would reject.
   Claim: "10-verdict evidence lattice (libs/evidence, libs/cache)", "Integrity policy ... (libs/policy)", "Bounded context packs (libs/context)" (section 6); docs/TRUSTED-BASE.md:16, :36, :49.
   Evidence: libs/cli/cmd/moon.pkg imports; edit_validate.mbt:1071-1113 vs libs/evidence/record.mbt:169-205, 332-355; agentic_policy only in libs/policy/cmd/moon.pkg; agentic_context only in libs/context/cmd/moon.pkg; ValidationWorker::new (libs/validate/validator.mbt:60) has no non-test caller.
   Resolution: pick one implementation per concern and wire it, or name libs/cli/cmd as the landing implementation. Correct TRUSTED-BASE.md.

11. No 1% sampled re-run of cache hits on the CLI path.
   Claim: "at least 1% of cache hits are re-run for drift detection."
   Evidence: edit_validate.mbt:1990-1995; sampling only in libs/cache/cache.mbt:222-240.
   Resolution: wire libs/cache sampling into agentic validate or drop the claim.

12. libs/policy checks (spec-only reviewer tokens / saw_implementation_diff, #skip detection, contract weakening in .mbt, snapshot broadening, bwrap mutation testing) run only in the standalone agentic_policy binary.
   Claim: "blocks deleted/skipped tests, weakened contracts ... supports an independent reviewer ... runs scoped bwrap mutation testing."
   Evidence: bin/selune:464 runs only libs/policy/proofs; run_integrity_gate edit_validate.mbt:1576-1845 has none of these.
   Resolution: call evaluate_edit, the review-token check and the mutation gate from agentic validate, or describe the gate's actual rules.

13. The agentic CLI has no SQLite index and no candidate overlays; those exist only in facts-cli, which bin/selune does not wire in.
   Claim: "libs/facts compiles each Git revision into ... expiring candidate overlays, and an embedded SQLite index (schemas/fact_store.sql via libsqlite3)."
   Evidence: libs/cli/cmd/moon.pkg (no agentic_facts); no sqlite in libs/cli/cmd; libs/facts/cmd/moon.pkg (-lsqlite3); bin/selune:463.
   Resolution: wire the CLI to libs/facts, or describe two stores.

14. Shards are not shared across revisions: every shard embeds its revision and is named by the hash of the whole shard. publish_manifest does not check shard revision and overwrites it.
   Claim: "shards/<sha256>.json, keyed with dependency interface digests for structural sharing across revisions"; contradicts lineage README.md:342 "two revisions never share one".
   Evidence: libs/facts/records.mbt:376-397; libs/cli/cmd/facts.mbt:1556-1576; libs/facts/cmd/workspace_indexer.mbt:454-461; libs/facts/store.mbt:212-231, 270, 284-289; facts_test.mbt:283-299 reuses digests by hand.
   Resolution: name shards by compute_shard_key_digest (records.mbt:220) or drop revision from the body, with a two-commit test; or drop the sharing claim.

15. No Graphify or LLM run happens. DESCRIBES edges come from substring name matching but carry provenance llm_inferred; agentic CLI never creates DESCRIBES edges; libs/knowledge is imported only by graphify_cmd.
   Claim: "Graphify outputs are keyed by (doc_hash, model, prompt_version) and emit DESCRIBES edges tagged llm_inferred"; benchmark arm E "Graphify".
   Evidence: libs/knowledge/knowledge.mbt:121-147; graphify_cmd/main.mbt:10-13, 370-469, 556, 598-603; libs/cli/cmd/context.mbt:1376-1440; benchmark arms_live.mbt:810-814 (graphify binary probed for version only).
   Resolution: relabel the provenance (parser_extracted-style class) or wire a real extraction step.

16. Committed benchmark reports were produced by the deleted Python suite, not the MoonBit harness; the MoonBit rerun contradicts the payload headline (G sends +13,035.9 B vs A, CI [2,844.7, 23,459.5]; E vs D +45,684 B; arm C 1.694 ms).
   Claim: "A pure MoonBit native harness runs ... 810 deterministic paired trials", "arm G sends 8,779 B less payload than ripgrep", "0.874 ms", "11,151 B more payload".
   Evidence: reports/BENCHMARK-REPORT.md:1, 5-6 (python3 3.14.8, PYTHONHASHSEED); committed JSON lacks runner_implementation/total_raw_trials (report.mbt:268, 289); reports last committed eb405a6 before 3c933d6. Rerun fixture had beta-app/ledgerflow/README.md modified (digest sha256:97df91ad... vs committed sha256:5c0a27da...). Recall and missed dependencies reproduce exactly.
   Resolution: regenerate reports/ with ./bin/selune bench on a clean fixture; if G still sends more than A, drop the payload-saving claim. The rewrite cites recall and missed dependencies only.

17. Benchmark arm C does not use libs/facts or schemas/fact_store.sql, and its Cypher export does not use libs/export, although the report labels it libs/export.
   Claim: section 2 cites the benchmark for these stores; report "OGS Cypher projection export (libs/export)".
   Evidence: benchmark/mbt/cmd/arms_live.mbt:374-387, 793; benchmark/mbt/src/platform.mbt:896, 1109; benchmark/mbt/moon.mod imports only moonbitlang/x.
   Resolution: point the benchmark at libs/facts and libs/export, or fix the labels.

18. Arm G retrieval is arm D's code path; cache, replay and integrity gates are constants in the sensitivity model.
   Claim: "The full stack (arm G)".
   Evidence: arms_live.mbt:1541-1542; scoring.mbt:159-161, 271-321; G vs D payload delta 0.0.
   Resolution: call G "arm D retrieval plus modeled cache/replay", or run live components.

19. Trials are 54 distinct retrievals repeated 15 times; workloads and seeds change only modeled values; timings are live, so trials are not deterministic. Code workload names are cold_repo, warm_repeated, high_source_churn.
   Claim: "6 live arms x 9 task kinds x 3 workloads (cold, warm, churn) x 5 independent seeds = 810 deterministic paired trials".
   Evidence: arms_live.mbt:1534-1545; scoring.mbt:194-361; tasks.mbt:65-66; runner_cmd.mbt:94.
   Resolution: describe the design as the rewrite does, using code names.

20. The MCP gateway is 2,037 lines of Node.js; libs/mcp/mcp.mbt is a separate model the test imports for one constant.
   Claim: section 9 title lists libs/mcp; "verified by pure-MoonBit libs/mcp/cmd/test_stateless".
   Evidence: bin/selune:363-366; test_stateless/main.mbt:405, 566; no other importer of hoskinson/agentic_mcp.
   Resolution: say Node server with a MoonBit harness, or port the server.

21. Over MCP only agentic_wiki_lint runs wiki-tool; agentic_wiki_index and agentic_wiki_query are JavaScript reimplementations.
   Claim: "All linting, indexing, querying, and SIM collection run ... via pure MoonBit wiki-tool ..., exposed read-only over MCP (agentic_wiki_{index,lint,query})".
   Evidence: libs/mcp/bin/agentic-mcp.mjs:958-1001, 1101-1200, 1026-1031.
   Resolution: exec wiki-tool index/query --json from the handlers.

22. Cells: a merge conflict does not produce a fresh cell.
   Claim: "Unresolvable merge conflicts return as fresh cells rather than mutating active ones."
   Evidence: libs/cells/cmd/manager.mbt:3199-3203; Row 6 at 2599-2650; no recreate path.
   Resolution: implement re-cell on conflict or describe the conflict status and Row 6 cleanup.

23. Cells CLI cannot land a batch; converge_batch is called only by verify-gates.
   Claim: diagram "freeze ordered (candidate_id, commit_sha) batch receipt".
   Evidence: manager.mbt:3239-3366; callers gates.mbt:724, 978, 988, 1145; main.mbt:337 calls land_candidate.
   Resolution: add land-batch or describe one candidate per land.

24. Cells GC root set (compute_roots, plan_reclaim) is test-only; main history is never a root; reconcile reclaims every marked worktree without live lease or hold, submitted cells included.
   Claim: "GC retains cells covered by active leases, main history, waiting candidates, or retention holds."
   Evidence: libs/cells/collector.mbt:60-84, 99-163 (callers only cells_wbtest.mbt:148-162); manager.mbt:2224-2246, 2467-2468.
   Resolution: rewrite the claim (live lease or hold; submitted work survives as refs/candidates/<cell>).

25. Cell sandboxes do not use bwrap --unshare-all, do not use libs/validate, and have no rlimits.
   Claim: "bwrap (--unshare-all)", "network-disabled Linux bwrap --unshare-all namespaces with cgroup/rlimit caps (libs/validate/cmd/)".
   Evidence: libs/cells/commands.mbt:151-160, 221-228; manager.mbt:2864-3027, 2958-2969; libs/cells/cmd/moon.pkg:5-13; no rlimit in libs/cells.
   Resolution: switch to --unshare-all and wire libs/validate, or state the actual flags and systemd caps (the rewrite does).

26. Level 3 Lean rows have no code pin; the only implementation-scope proof (Debit) is a standalone Nat lemma.
   Claim: "Lean: scope implementation row with code pin", "a separate Lean obligation, pinned to the code".
   Evidence: mars-next/examples/token_escrow/obligations.mars:158-171; docs/MARS.md:247; no pin field in libs/mars/src.
   Resolution: add a file+sha256+symbol pin and enforce it, or describe Debit as a standalone lemma.

27. x-moonprove.status is hand-written; MARS neither runs moon prove nor writes or checks the field.
   Claim: "MARS records x-moonprove.status + an evidence row", "MARS records its result as evidence".
   Evidence: libs/mars/src/syntax/lexer.mbt:235-250; no 'moonprove' in libs/mars; games/selunecraft/obligations.mars:198-210.
   Resolution: say the ledger author writes the fields, or add a MARS command that runs moon prove.

28. The merge queue never runs moon prove; the bridge ProofService returns Unknown ('rcpt:proof:advisory') and the runtime default returns Unsupported.
   Claim: "On the merge queue, proof results are recorded and do not block a merge unless strict_proof_gate is set."
   Evidence: commit_queue_bridge.mbt:702-713, 747-748; libs/runtime/services.mbt:347-360; engine.mbt:548-580.
   Resolution: wire ProofService to the sandboxed moon prove runner, or say the queue records externally supplied verdicts.

29. spec/SELUNE.mars fails MARS 1.0 check with 294 errors (v0.3 FOR ALL syntax), yet its header and docs/TRUSTED-BASE.md:81 point to it; its CQ_SIG, CQ_MODEL and SEL_005_* rows say status stubbed while README says the queue model is proved at Level 2. The 11 cell-lifecycle theorems have no working MARS 1.0 ledger.
   Claim: "the queue's Quint model is proved at Level 2" (section 4); section 7 presents one tracked ladder.
   Evidence: spec/SELUNE.mars:1-10, 66-174, 99-104; check run exits 1.
   Resolution: port SELUNE.mars to MARS 1.0 (as mars-next/examples/selune_commit_queue does), add a cell-lifecycle ledger, let the checker set statuses.

30. The 1293-job, 0-sorry Lean build has no reproducing script, CI job or receipt.
   Claim: "reproducible via (cd spec && lake build) (1293 jobs, 0 sorry, ...)".
   Evidence: docs/SELUNE-IMPROVEMENTS-LOG.md:9 is the only source; .github/workflows has only pages.yml.
   Resolution: add a bin/selune or CI target that runs lake build and records a receipt.

31. Cell-lifecycle GC-hardened Quint module's 5 invariants are not checked by any test, run or proof; spec/ProofAudit.lean and all gate/proof run logs are absent.
   Claim: "Formal spec: spec/cell_lifecycle.qnt & spec/cell_lifecycle_proofs.lean"; gate numbers in SHARD-REPORT.md.
   Evidence: spec/cell_lifecycle.qnt:1018-1466; cell_lifecycle_proofs.lean:22-33; ls spec/ProofAudit.lean fails; shards/worktree-cells/SHARD-REPORT.md:72-94.
   Resolution: add runs or proofs for the hardened module; commit ProofAudit.lean and receipts.

32. Linked integration guide describes CLI and MCP surfaces that do not exist (agentic cell ..., agentic propose --cell, commit calling converge_batch, agentic_cell_list/metrics). The rewrite keeps the link because the file exists.
   Claim: "Integration guide: docs/WORKTREE-CELLS-INTEGRATION.md".
   Evidence: docs/WORKTREE-CELLS-INTEGRATION.md:57, 87-101; no such wiring in libs/cli or libs/mcp.
   Resolution: implement or cut those parts of the guide.

33. No TxRef/run_tx production caller; no retry; nested run_tx conflicts the outer transaction; blueprint tx_retry, TxQueue, TxSemaphore absent.
   Claim: "TxRef and run_tx provide composable software transactional memory for shared state transitions".
   Evidence: libs/runtime/effect_primitives.mbt:498-524; runtime_test.mbt:294-331, :325; EFFECT-CONCURRENCY-FOR-MOONBIT.md:242-247.
   Resolution: wire into lease or queue state with retry, or remove.

34. Synchronous cleanup deadlines are detected after the fact, not enforced; the async bracket_protected (real timer) has no caller outside libs/runtime tests; nothing in production cancels a CancelToken, so shielding runs only in tests and simulation.
   Claim: "shield cleanup from cancellation with bounded deadlines".
   Evidence: bracket.mbt:114-117; cause_scope.mbt:380-383; async_rt/async_runtime.mbt:81-88; no importer of agentic_runtime/async_rt outside libs/runtime; engine.mbt:519, 1161 (new tokens), 660, 1180 (_tok unused).
   Resolution: move queue cleanup to async_rt or a process-backed release; connect supersede/shutdown cancellation to the token.

35. Cleanup failures are lost when the primary outcome is Interrupted; only with_scope_sync / with_async_scope return the Cause, and the queue uses neither.
   Claim: "paired with a flat chronological Cause list so primary failures and cleanup failures are never lost".
   Evidence: outcome.mbt:217; bracket.mbt:182-183; async_runtime.mbt:134-137; cause_scope.mbt:453-481; async_scope.mbt:222-257.
   Resolution: keep cleanup failures on Interrupted or return the Cause from bracket_protected_sync.

36. No production code creates Interrupted(TimedOut); both process runners report Failure(ProcessError{timed_out:true}).
   Claim: "Interrupted(CancelReason) (including Interrupted(TimedOut))".
   Evidence: host_proc/host_proc.mbt:117-121; async_rt/async_runtime.mbt:329-337; TimedOut( only in outcome.mbt:7 and libs/sim.
   Resolution: decide the timeout mapping and change the runners, or drop the parenthetical.

## B. Wrong or overstated descriptions

37. Production BodyDigest is not AST-based, renames only `let` bindings (not parameters, match or closure bindings) and includes the definition name, so a function rename changes it. libs/identity's canonicalizer works on tokens, not an AST.
   Claim: "Canonical UTF-8 SHA-256 of the alpha-normalized AST (invariant to ... local names)".
   Evidence: facts.mbt:98-215, 825-826; canonical_body.mbt:908-929.
   Resolution: switch facts.mbt to compute_body_digest; describe as token-level.

38. Production InterfaceDigest excludes trait impls; libs/identity takes them only as an optional parameter defaulting to empty.
   Claim: "... compiler .mbti entry, visibility, and trait implementations".
   Evidence: facts.mbt:810-823; canonical_interface.mbt:275-278.
   Resolution: pass extract_trait_coherence_set (libs/syntax/queries.mbt:48); flag scanner-derived definitions.

39. Production ClosureDigest is direct-import package interfaces plus own body plus toolchain, so a dependency's body-only change does not change it; libs/identity's closure does the opposite. The benchmark/E2E parenthetical points at no code.
   Claim: "Sorted, deduplicated SHA-256 over logical|interface|body triples ... (separate interface-only build vs. transitive-body test closures ...)".
   Evidence: facts.mbt:1200-1209, 1286-1294; libs/identity/closure.mbt:17-49.
   Resolution: choose one closure definition.

40. Tree-sitter bridge and the 10 moon ide wrappers are not on the identity or fact path; production calls only `moon ide rename` and `moon info`.
   Claim: "Syntax parsing runs behind a pinned adapter combining tree-sitter-moonbit ... and all 10 moon ide semantic commands".
   Evidence: libs/syntax/cmd/main.mbt:67-150; only own cmd packages import agentic_syntax / agentic_toolchain; edit_validate.mbt:348-390; facts.mbt:779-820.
   Resolution: route publish through them, or describe them as standalone tools (the rewrite does).

41. Nine identifier types, not six; RevisionId is commit-or-anything hex with no tree variant.
   Claim: "six content-addressed identifiers"; "RevisionId: Git commit / tree OID".
   Evidence: libs/identity/ids.mbt:235-257, 275-376; identity_test.mbt:75.
   Resolution: list all nine; say commit OID or add a tree variant.

42. Exported OGS documents are not validated against the Draft 2020-12 JSON Schema, yet agentic export-ogs reports ogs_schema_valid: true; no parity test between libs/export/ogs.mbt and the committed YAML.
   Claim: "Draft 2020-12 schema-validated Neo4j OGS 1.1.0 documents".
   Evidence: libs/cli/cmd/exporters.mbt:50-130, 426, 457; libs/export/ogs.mbt:570, 699, 926-931; schemas/mbt/cmd/main.mbt:725-850.
   Resolution: run validate_schema on each export, or rename the field ogs_rules_checked.

43. Knowledge staleness in the CLI is only the manual --knowledge-stale flag.
   Claim: "If stale or missing, tasks proceed on compiler facts."
   Evidence: libs/cli/cmd/main.mbt:130-132; context.mbt:1363-1395; hash staleness only in graphify_cmd/main.mbt:724-771.
   Resolution: compare the manifest knowledge_layer digest in the CLI.

44. Nothing loads the Cypher script or queries Neo4j; benchmark arm F has no retrieval implementation, even with SELUNE_NEO4J_URI set.
   Claim: "External Neo4j servers remain optional exploration projections"; "Arm F (Neo4j OGS) is labeled NOT_MEASURED_OFFLINE".
   Evidence: libs/export/cypher.mbt:20-35; tasks.mbt:72-74; host_native.mbt:654-705; runner_cmd.mbt:273; reports/BENCHMARK-REPORT.md:19, 37, 52, 146.
   Resolution: state script-only, or implement a loader and arm F.

45. "Isolating parent snapshots" has no code behind it.
   Claim: "preserving export-ignore paths and isolating parent snapshots".
   Evidence: libs/cli/cmd/git_sandbox.mbt:349-410; facts.mbt:1086-1098.
   Resolution: name the code or drop the phrase.

46. Replayed renames reach only the same package or a package with the same leaf directory name (which also hits unrelated packages); the rewrite is lexical.
   Claim: "applies the logged Rename inside Agent 2's body".
   Evidence: edit_validate.mbt:192-258; pkg_imports_target_pkg at :261 unused here.
   Resolution: use compiler references or the import graph.

47. Production ChangeSignature does not update call sites; ExtractFunction is first-match replace plus append; ReplaceFileRegion without old_text or anchors replaces the whole file.
   Claim: "structured operations (Rename, ReplaceBody, ChangeSignature, ExtractFunction, ...)".
   Evidence: edit_validate.mbt:513-567, 635, 644-674; libs/edit/types.mbt:86-128.
   Resolution: document each operation's behavior or route through libs/edit.

48. Production read set is untyped JSON {logical, seen} matched by prefix; only if: entries reach the queue; a replayed candidate passes an empty read set.
   Claim: "read_set (InterfaceDigest / BodyDigest values ...)".
   Evidence: commit_queue_bridge.mbt:81-139, 1316-1325.
   Resolution: document the JSON format; pass the refreshed read set after replay.

49. E2E 07 self-test checks only status and the replayed flag, not the landed body or that the tree compiles with both changes; no test shows a text merge conflicts.
   Claim: "Text patching conflicts; ... and lands both."
   Evidence: libs/cli/cmd/selftest.mbt:778.
   Resolution: assert landed file content and add a git merge-tree conflict check.

50. CommitQueue diagram omits propose, validate_candidate and check_invariants; recovery runs at the start of commit, revert, find, evidence, publish and status.
   Claim: "CommitQueue: enqueue -> eval_spec_batch(1) -> publish_batch(1)".
   Evidence: commit_queue_bridge.mbt:804-835, 856, 1421; main.mbt:300-305.
   Resolution: fixed in the rewrite diagram; state when recovery runs.

51. Expansion handles use unkeyed SHA-256: anyone who can write .agentic/packs/ can forge a matching digest.
   Claim: "SHA-256-authenticated expansion handles".
   Evidence: libs/cli/cmd/context.mbt:616-635, 1656-1672.
   Resolution: HMAC with a key outside the agent's reach, or call it a content digest (the rewrite does).

52. Function bodies, signatures and interfaces are fenced only when a prompt-injection rule matches.
   Claim: "delimited untrusted-text injection fencing".
   Evidence: context.mbt:592-601, 1153, 1191, 1430.
   Resolution: fence every source text, or state which are fenced.

53. libs/context's trim loop exits over budget; only the CLI enforces the hard budget, and agentic does not use libs/context.
   Claim: "Bounded context packs (libs/context): enforces hard total token budgets".
   Evidence: libs/context/pack.mbt:1349-1398; libs/cli/cmd/context.mbt:799-806.
   Resolution: return an error in libs/context; name the CLI as the implementation.

54. libs/crypto_ffi has no caller and its tests do not start under --frozen (no .mooncakes); HMAC elsewhere is pure MoonBit; the libcrux/aws-lc sentence is a proposal.
   Claim: "Optional keyed HMAC FFI (libs/crypto_ffi) ...", "The architecture spec proposed binding ... libcrux or aws-lc".
   Evidence: agentic_crypto_ffi only in its own moon.mod; libs/evidence/crypto_util.mbt:33; libs/policy/policy_engine.mbt:8; bin/selune:253; docs/TRUSTED-BASE.md:115.
   Resolution: wire it into attestation signing or remove from the deep dive; commit moon.lock and .mooncakes setup.

55. CLI spans use a custom moonbit-otel-span/1 schema, not OTLP JSON; one span per command; libs/telemetry's TraceRecorder and FleetMetricsCollector have no caller.
   Claim: "libs/telemetry writes OTel-compatible JSONL trace spans and metric snapshots".
   Evidence: git_sandbox.mbt:1349-1377, 1410; main.mbt:453, 478; telemetry.mbt:296, 360.
   Resolution: describe traceparent JSONL spans written by libs/cli (the rewrite does); use or delete the recorders.

56. CLI evidence records carry no MAC or DSSE attestation.
   Claim: Limits "local attestations/manifests currently use symmetric HMAC"; docs/TRUSTED-BASE.md:49 "evidence records carry cryptographic MACs".
   Evidence: edit_validate.mbt:1071-1121; libs/evidence/attestation.mbt:124.
   Resolution: add a MAC to CLI records or correct TRUSTED-BASE.md.

57. Integrity gate: held-out detection is by path only, counts skip held_out_tests, no obligations.mars rule.
   Claim: "blocks ... edits to held-out suites".
   Evidence: libs/cli/cmd/facts.mbt:7-15; edit_validate.mbt:1525-1528, 1576-1845.
   Resolution: add an obligations.mars rule.

58. Mutation gate reports weak-tests (not one of the ten statuses) and returns ok=true with surviving mutants.
   Claim: "runs scoped bwrap mutation testing".
   Evidence: libs/policy/cmd/main.mbt:619-625, 640.
   Resolution: map survivors to failed and return ok=false.

59. Process-group supervision is a timeout kill inside host_proc::exec_sync, not part of ResourceScope or Scope; async run_host_process has no process group; exec_sync reports duration_ms 0.
   Claim: "ResourceScope / Scope::acquire_release and bracket_protected ... supervise external OS process groups".
   Evidence: proc_stub.c:21-39, 119-120, 165, 293-295; host_proc.mbt:123-128; async_runtime.mbt:295-316.
   Resolution: describe host_proc separately (the rewrite does); fill duration_ms.

60. README names bracket_protected (async, unused) and Scope::acquire_release (simulator only); the queue uses bracket_protected_sync.
   Claim: "ResourceScope / Scope::acquire_release and bracket_protected".
   Evidence: bracket.mbt:146; async_rt/async_runtime.mbt:25; engine.mbt:645; libs/sim/effect_bugs_dst.mbt:66.
   Resolution: name bracket_protected_sync (the rewrite does).

61. Many public runtime primitives have no caller outside libs/runtime tests (Exit, TestClock, Schedule, Pool, FinalizerStrategy, AsyncScope, with_async_scope, run_speculative_wave, run_host_process, Deferred, Latch, MultiSemaphore, FiberHandle, FiberMap). Pool's doc comment claims libs/cells uses it; libs/cells does not import agentic_runtime.
   Claim: not stated.
   Evidence: effect_primitives.mbt:12-15, 41-44, 60-174, 182-339, 531-618; async_rt/effect_async.mbt:14-325; libs/cells/convergence.mbt:128, 139.
   Resolution: wire or delete; fix the Pool comment.

62. Design study lists FiberSet, RcRef/RcMap, ExecutionPlan, a virtual Scheduler and ClockService sleep_ms/LiveClock; none exist (ClockService has now_ms and advance_ms).
   Claim: "Design study: docs/effect-concurrency-study/EFFECT-CONCURRENCY-FOR-MOONBIT.md" (link kept in the rewrite).
   Evidence: EFFECT-CONCURRENCY-FOR-MOONBIT.md:235-268, 281-283; services.mbt:155-158.
   Resolution: mark built items in the study.

63. Fault injectors are not part of ValidationServices; libs/sim's SimEnv fills the closures with seeded faults.
   Claim: "ValidationServices parameter records let libs/sim swap in ... fault injectors".
   Evidence: services.mbt:170-178; libs/sim/sim_env.mbt:1-54, 149-180.
   Resolution: state SimEnv::new builds the faulty record (the rewrite does).

64. MARS is not self-contained in libs/mars: audits need mars-next/lean/MarsAudit.lean or MARS_AUDIT.
   Claim: "MARS 1.0 ... names nothing specific to Selûne, so other projects can use it on its own."
   Evidence: libs/mars/cmd/backends.mbt:2030-2060; docs/MARS.md:74.
   Resolution: ship MarsAudit.lean inside libs/mars.

65. check --fresh grants no proof credit; only audit / --audit does; README never names the command.
   Claim: "scope model row -> model-proved after kernel audit".
   Evidence: libs/mars/cmd/main.mbt:1424-1443, 1535.
   Resolution: name ./bin/selune mars audit (the rewrite does).

66. No bin/selune subcommand runs the DST campaign or ITF replay; numbers come from a committed JSON report.
   Claim: "1,000,000 fault-injected schedules plus 34 Quint ITF traces (335 states) replayed".
   Evidence: libs/sim/cmd/main.mbt:140-225; bin/selune has no sim/dst; libs/sim/dst-report.json.
   Resolution: add ./bin/selune sim dst|conformance.

67. SIM metric collectors are static file checks that ignore --since/--until; veil_mc_unbounded_oom is 0 when a file contains "mcStateBound".
   Claim: "live metric collectors".
   Evidence: llm-wiki/tools/mbt/cmd/collectors.mbt:27-83; sim_core.mbt:1259-1262; sim_commands.mbt:1342-1365.
   Resolution: run bounded Veil, honor the window, or call them repo-state checks.

68. All 4 "fixed" SIM entries were rechecked 50 to 70 minutes after observation inside a 24h window and cite the deleted llm-wiki/tools/sim_collectors/selune_metrics.py; `fixed` trusts the hand-written streak= text; no lint checks window length.
   Claim: SIM tracks quantitative predictions; SIM.md shows fixed 4.
   Evidence: sim_core.mbt:497-528, 623-643; llm-wiki/sim/veil-mc-state-explosion.md; sim_commands.mbt:130-505, 1617-1622.
   Resolution: add the lint failure; rerun sim observe-due on the four entries.

69. Nothing checks that raw/ sources are unchanged (no hash), that the log is append-only, or that git source overrides wiki prose (constant source_wins flag); no contradiction or supersession check.
   Claim: "immutable raw source pointers", "append-only chronological wiki/log.md", "Git source always overrides wiki prose."
   Evidence: llm-wiki/raw/SOURCES.tsv:2-5; commands.mbt:55-349, 126-143, 262-285; wiki_lint.mbt:753-830; llm-wiki/CLAUDE.md:15; agentic-mcp.mjs:1115.
   Resolution: add hash column and prefix check, or describe them as live and format-checked.

70. libs/knowledge/wiki.mbt is called only by its own tests; wiki-tool has its own copies.
   Claim: section 8 heading names libs/knowledge/wiki.mbt; docs/WIKI-LLM-WORKFLOW.md:21.
   Evidence: libs/knowledge/wiki_test.mbt:2-90; wiki_query.mbt:61.
   Resolution: wire or delete. The rewrite heading drops it.

71. wiki-tool is a POSIX sh wrapper that builds on first use (needs moon on PATH, writes _build/).
   Claim: "pure MoonBit llm-wiki/tools/wiki-tool".
   Evidence: llm-wiki/tools/wiki-tool:1-22.
   Resolution: link llm-wiki/tools/mbt.

72. Stdio MCP transport applies no auth, Origin or header checks; a missing Origin passes the HTTP check; the schema validator covers a keyword subset and checks `plan` only as an object, after authorization.
   Claim: "strict HTTP Origin validation", "recursive JSON Schema validation before dispatch", per-principal roles.
   Evidence: agentic-mcp.mjs:558, 692-785, 251, 1271-1276, 1523-1526, 1784.
   Resolution: scope claims to HTTP and name the keywords (the rewrite does).

73. tasks/update cancels by writing .agentic/ JSON from JavaScript, not through agentic.
   Claim: "zero in-memory session state" (cancellation path not stated).
   Evidence: agentic-mcp.mjs:1730-1745.
   Resolution: decide the cancellation path and document it.

74. No command or CI job runs libs/mcp/cmd/test_stateless; the 10/117 figure has no recorded log. The rewrite gives `(cd libs/mcp && moon run --target native cmd/test_stateless)`, which has not been run in that form.
   Claim: "verified by ... 10/10 groups, 117/117 assertions".
   Evidence: rg test_stateless finds only README.md:588 and two docs.
   Resolution: add a selune subcommand and keep a receipt.

75. Benchmark acceptance, hidden-test pass and regressions are modeled from recall and seeded draws.
   Claim: "misses 40% fewer dependencies" and cost-per-accepted figures beside the accurate sensitivity-model note.
   Evidence: scoring.mbt:341-349; stats.mbt:350-351.
   Resolution: keep acceptance and cost out of mechanism prose (the rewrite does).

## C. Latent defects and stale references

76. compute_invalidation_plan keys changed definitions by the caller's map key but looks up obligations by LogicalDefId.to_string().
   Evidence: libs/identity/closure.mbt:103-133, 178-186.
   Resolution: key maps by LogicalDefId.

77. Three ToolchainDigest implementations: exact contents (libs/identity), CRLF-normalized (libs/toolchain), raw bytes (CLI). A CRLF lock gets two digests.
   Claim: "ToolchainDigest: SHA-256 of pinned toolchain.lock".
   Evidence: ids.mbt:224-227; libs/toolchain/lock.mbt:39-48; git_sandbox.mbt:247.
   Resolution: keep one implementation.

78. SQLite entities key is (revision, entity_id) with INSERT OR IGNORE, so a second entity with another provenance is dropped.
   Claim: lineage "puts provenance in the uniqueness key".
   Evidence: schemas/fact_store.sql:141, 190; libs/facts/cmd/sqlite_store.mbt:477; libs/facts/store.mbt:267.
   Resolution: limit the claim to edges or add provenance to the entity key.

79. CLI reads shards without re-hashing and reuses latest_<rev>.json keyed by revision only, so a snapshot survives a toolchain.lock change.
   Claim: "immutable per-package JSON shards".
   Evidence: facts.mbt:1682-1689, 1724-1735.
   Resolution: key by (revision, toolchain_digest) and verify on load.

80. Cells step descriptions: starting-cell protection lives in reconcile Row 7, not reclaim step 1; trash name is <cell>.<pid>.<monotonic ns>; reclaim drops only refs/candidates/<cell> and only with --drop-candidate-ref (land, Row 6 and expire_salvage_refs delete the others); step 8 does not run reconciliation.
   Claim: 8-step GC list in section 5.
   Evidence: manager.mbt:1753-1781, 1861, 1923-1955, 1983-2024, 2188, 2599-2690, 2719, 3162-3168.
   Resolution: describe per command (the rewrite does).

81. Supervisor-only lease renewal is a role string the CLI passes for any user.
   Claim: "Only the supervisor renews leases (renew-lease)".
   Evidence: libs/cells/cmd/db.mbt:1803-1812; main.mbt:293-311; verify_supervisor_boundary at manager.mbt:690 unused here.
   Resolution: bind renewal to the supervisor uid.

82. btrfs CoW seeding runs only with --golden-build.
   Claim: diagram shows CoW on every cell.
   Evidence: manager.mbt:1134-1167.
   Resolution: fixed in the rewrite diagram.

83. libs/cells pure model (CellRegistry, ConvergenceQueue, SupervisorMap, reconcile, collect_metrics, can_run_prune_now) is a separate in-memory copy the CLI does not use.
   Claim: "pure-MoonBit libs/cells/cmd/ (wired directly to libs/cells/*.mbt)".
   Evidence: no @cells.SupervisorMap / ConvergenceQueue / reconcile / collect_metrics / can_run_prune_now in libs/cells/cmd; libs/cells/convergence.mbt:141-463.
   Resolution: name the shared functions or move the CLI onto the model.

84. create_cell records host='muninn' for every cell.
   Evidence: libs/cells/cmd/manager.mbt:1053.
   Resolution: use the real hostname.

85. Jujutsu "worktree architecture paper" does not exist in the repo.
   Claim: "(Jujutsu jj workspaces are a documented alternative in the worktree architecture paper ...)".
   Evidence: rg -il 'jujutsu|jj workspace' finds only README.md.
   Resolution: add the paper or remove the sentence (the rewrite removes it).

86. Python references remain: spec/SELUNE.mars:36 traces libs/validate/runner/sandbox_runner.py and libs/cells/runner/cells_ctl.py (runner dir empty); libs/mcp/mcp.mbt:225 and libs/knowledge/wiki.mbt:313 name lint.py; wiki_lint.mbt:4 and sim_core.mbt:5 say "Matches lint.py/sim.py 100%"; libs/crypto_ffi/evidence-binding.json and docs/TRUSTED-BASE.md:63 describe differential tests against Python hashlib/OpenSSL while differential_test.mbt:151 compares against moonbitlang/x/crypto.
   Claim: "zero Python".
   Resolution: update traces, comments and evidence-binding.json to the MoonBit tools.

87. crypto_ffi generation counter wraps to 1 after 2^32 frees; zeroization does not clear registers, spills, swap or core dumps.
   Claim: "generation-counted handles and zeroize-on-free".
   Evidence: libs/crypto_ffi/csrc/mbcrypto.c:494; docs/TRUSTED-BASE.md:64.
   Resolution: retire slots at wrap; describe zeroization as overwrite on free.

88. Wiki orphans are warnings although llm-wiki/CLAUDE.md:47 requires zero; index_coverage_ok and frontmatter_missing_count results are discarded with ignore(...); scripts/doctor.sh:509-511 reads WIKI_RC after `|| true`, so the wiki health check always reports ok.
   Evidence: wiki_lint.mbt:123, 955-962; commands.mbt:220-228; scripts/doctor.sh:509-511.
   Resolution: fail on orphans or fix CLAUDE.md; use the proved predicates; capture the exit code.

89. bin/selune has no identity subcommand; selune mcp --help omits --auth-policy, --principal-role, --scratch-dir, --exec-timeout-ms and --agentic-bin.
   Evidence: libs/identity/cli/main.mbt:1-7; bin/selune:345-360 vs agentic-mcp.mjs:519-534.
   Resolution: add ./bin/selune identity; complete the help text.

90. Deep-dive commands that were not run in the form the rewrite gives: `cd schemas/mbt && moon run cmd -- validate-all`, `(cd libs/sim && moon run --target native cmd -- dst 10000)`, `(cd libs/mcp && moon run --target native cmd/test_stateless)`. The packages and usage lines exist (schemas/mbt/cmd/main.mbt:6, libs/sim/cmd/main.mbt:181, libs/mcp/cmd/test_stateless/moon.pkg); the exact invocations need one run each.
   Resolution: run each once and correct the README if a flag differs.

### Entry 90 resolved by running the commands (2026-11-28, lead)
- `cd schemas/mbt && moon run cmd -- validate-all` fails on the default target: `FAIL [sqlite_ddl]: SQLite DDL test requires native target binary`. With `--target native` it passes: `ALL SCHEMA & DDL CHECKS PASSED: json_schemas=18, ogs_1_1_0=6, sqlite_ddl=9`. README must use `moon run --target native cmd -- validate-all`.
- `(cd libs/sim && moon run --target native cmd -- dst 10000)` passes (10000 schedules, 0 violations, negative control caught, seed reproducibility verified), but it OVERWRITES the checked-in `libs/sim/dst-report.json` (the 1,000,000-schedule report) with the 10000-schedule result. The lead restored the file from HEAD. Resolution: write ad-hoc runs to a different path or require `--out`; the README must warn or use a non-writing form.
- 91 (NEW, severity A). `(cd libs/mcp && moon run --target native cmd/test_stateless)` does not build: `Failed to resolve registry dependency hoskinson/agentic_identity for module hoskinson/agentic_cli: module was not found in the registry`. `libs/mcp/moon.work` lists `.`, `../telemetry`, `../runtime`, `../queue`, `../cli` but not `../identity`, which `agentic_cli` now imports. The README's "verified by test_stateless across 10/10 groups, 117/117 assertions" cannot be reproduced today. Resolution: add `../identity` (and any other new `agentic_cli` deps) to `libs/mcp/moon.work`, rerun, then cite the run.

## Part 2: Intellectual lineage (G1 to G30, plus notes X1 to X3)


Each entry gives the sentence removed from /mnt/ai-scratch/lineage/DRAFT-v3.md, what the code does (file:line, read in the working tree on 2026-11-28), and a suggested resolution. Paths are relative to /home/hoskinson/moonbit-agentic-platform.

## Edit path overview

### G1. CLI passes a no-op worktree removal to the queue
Removed: "The CLI hands the candidate to the commit queue library, `libs/queue`, with a worktree removal callback that does nothing. The library itself validates each candidate inside a bracket that tries to remove its worktree after a failure, a removal that can itself fail (the Effect section)."
Code: `libs/cli/cmd/commit_queue_bridge.mbt:621` sets `remove_worktree: _wt => Ok(())` in the `ProjectStore` it hands to `CommitQueue`. The bracket in `libs/queue/engine.mbt:645-646` runs, but on the CLI path removal never fails and never removes anything.
Resolution: wire `remove_worktree` to a real worktree removal (the git adapter has one near `libs/queue/git_adapter.mbt:1281`), so the bracket's cleanup path runs in production.

## Unison

### G2. No shared hash for mutually recursive definitions
Removed: "Selûne has no equivalent of the shared cycle hash Unison gives mutually recursive functions."
Code: no cycle or SCC handling in `libs/identity/*.mbt` (rg for `cycle|mutual|SCC` returns nothing). `compute_closure_digest` (`libs/identity/closure.mbt:17-47`) hashes sorted dependency triples per definition.
Resolution: compute strongly connected components over the dependency graph and give each component one digest, or state the per-definition rule as the design.

### G3. The CLI fact extractor does not use `libs/identity`
Removed: "The library is also ahead of the platform. The fact extractor that the CLI runs, `libs/cli/cmd/facts.mbt`, uses a simpler canonicalizer that renames only `let` bindings. It hashes the package, kind and name into both digests, builds the logical id from the name, and computes each closure from the interface digests of the imported packages, without the library's per-definition triples. Through the CLI today, a rename changes the logical id and both digests."
Code: `libs/cli/cmd/facts.mbt:99-100` (`canonicalize_body_text`, `let` bindings only); `:822-826` hash `pkg|kind|name|...` into the interface and body digests; `:829` and `:898` build `logical_id` as `def:<pkg>/<kind>/<name>`; `:1230-1241` and `:1286-1294` build the closure from `dep_if_vals`, the imported packages' interface digests. No `moon.pkg` outside `libs/identity/` imports `agentic_identity` (only `libs/identity/cli/moon.pkg`).
Resolution: make `libs/cli/cmd/facts.mbt` call `libs/identity` for canonicalization, digests and logical ids, and route renames through `LogicalIdRegistry`.

### G4. The invalidation plan has no caller on the platform path
Removed (rewritten as a library statement): "The split exists so that an interface change can recheck dependents, a body change can rerun only the tests and proofs whose closure contains it, and a comment can leave every digest unchanged."
Code: `compute_invalidation_plan` (`libs/identity/closure.mbt:93`) computes `recheck_dependents` and `rerun_obligations`, but nothing outside `libs/identity` calls it (rg over all `.mbt` files). The CLI does not select tests or proofs from it.
Resolution: call the plan from `validate` or the commit queue to pick the tests and proofs to rerun, then the README can say the platform does this.

### G5. Token canonicalizer does not normalize commutative forms
Removed: "for integer variables `a` and `b`, `a + b` and `b + a` mean the same thing and hash differently."
Code: `libs/identity/canonical_body.mbt:81-93` works on lexer tokens; no expression normalization exists.
Resolution: accept as the design (digest equality means canonical text equality, which v4 states), or add AST-level normalization. Owner call.

## Zerolang

### G6. Replay finds targets by their original name
Removed: "It still finds each operation's target by its original name, so a `ReplaceBody` whose target function another agent renamed fails that lookup and returns a conflict."
Code: `libs/cli/cmd/edit_validate.mbt:466-489` reads `symbol` from the op and calls `find_fn_in_worktree(wt, sym)`; rename transforms apply only to the new body and signature text (`:491-494`, `:529-532`). A failed lookup becomes `replay_failed` conflict at `libs/cli/cmd/commit_queue_bridge.mbt:1000-1030`.
Resolution: apply the `OperationLog` renames (`commit_queue_bridge.mbt:25-77`) to each operation's target before lookup.

### G7. A revert never replays
Removed: "A revert whose base is no longer head returns a conflict before any reapplication and must be proposed again."
Code: `libs/cli/cmd/commit_queue_bridge.mbt:970-980` returns `conflict` with reason `revert_base_head_moved_repropose_required`.
Resolution: replay the inverse operations at head as for a forward edit, or keep and document re-proposal.

### G8. The CLI does not use `ReplayEngine`
Removed: "The edit library's `ReplayEngine`, which the command does not call, can compose a landed rename into a plan's targets and names nine conflict kinds it refuses, such as a concurrent edit to the same body or a deleted target."
Code: `ReplayEngine` appears in `libs/edit/replay.mbt`, `libs/edit/cmd/*`, `libs/edit/*_test.mbt` and `benchmark/mbt/*`, never in `libs/cli`. The nine kinds are `ConflictKind` at `libs/edit/types.mbt:179-189`.
Resolution: replace the CLI's hand-written replay loop (`commit_queue_bridge.mbt:999-1030`) with `ReplayEngine`. That also closes G6.

Note (not removed): v4 keeps "Zerolang also rejects a patch that would leave the graph in an invalid shape. Selûne checks the reapplied candidate with lexical checks, then `moon check` and `moon test`." Selûne has no structural shape check before the compiler (`libs/cli/cmd/edit_validate.mbt:1998-1999` run `check` and `test`).

## Effect

### G9. Cleanup errors after an interruption are dropped
Removed: "after an interruption it keeps the interruption and drops the cleanup errors"
Code: `libs/runtime/outcome.mbt:217` maps `Interrupted(reason)` to `Interrupted(reason)` and discards `cleanup_failures`.
Resolution: add a variant that keeps the cancel reason with its cleanup failures, as Effect's `Cause` does with `Interrupt` plus `Die`.

### G10. The queue drops the cleanup half of `FailureWithCleanup`
Removed: "The queue keeps the first half of that result. Its failure branch matches `FailureWithCleanup(err, _)` and returns only the rejection reason, so the cleanup failure and the worktree name are dropped before any caller or trace sees them (`libs/queue/engine.mbt`)."
Code: `libs/queue/engine.mbt:861` matches `Failure(err) | FailureWithCleanup(err, _)`; the trace at `:869-874` records only `err`; `:876` returns `Err(err)`.
Resolution: record the cleanup failures in the trace and return them in the queue error.

## SCIP and OGS

### G11. Nothing outside Selûne's tests reads the exports
Removed: "Nothing in the repository reads them today except Selûne's own tests"
Code: the only readers are the end-to-end test and the exporter self-test (`libs/export/export_test.mbt:186-187`, `:273-274` for OGS).
Resolution: add a consumer (for example a code-host upload or a SCIP-aware editor) and a test against it.

### G12. The editor plugin writes the SCIP file and never reads it
Removed: "The editor plugin has a command that writes `.agentic/index.scip.json` and never opens the file"
Code: `plugins/editor-ide-plugin/extension.js:19` and `plugins/editor-ide-plugin/lsp-bridge.json:23` run `export-scip --out .agentic/index.scip.json`; extension.js has no read of that path.
Resolution: have the plugin load the index for navigation, or drop the command.

### G13. The benchmark's Neo4j arm did not run
Removed: "the benchmark's Neo4j arm went unmeasured because no Neo4j endpoint was configured, so no request ran (`reports/BENCHMARK-REPORT.md`)"
Code: `reports/BENCHMARK-REPORT.md:19`, `:37`, `:52`, `:146` (`NOT_MEASURED_OFFLINE`, `live_queries_executed: 0`).
Resolution: run Arm F against a Neo4j instance and record the result.

### G14. A missing call-site column falls back to the caller span or zero
Removed: "each one column wide at the recorded call site, and a missing call-site line or column defaults to zero, so a range can miss the name entirely"
Code (working tree differs from v3): `libs/export/scip.mbt:419-426` take the call-site line, else the caller span's start line, else skip the edge (`:470`); `:430-436` take the call-site column, else the caller span's start column, else 0; `:438-443` set the range to the target name's length. The "one column wide" clause in v3 is stale. A missing column still yields a range that misses the name.
Resolution: record the call-site column for every authoritative edge, or skip edges that lack it.

### G15. The enum-based OGS exporter is untested against the committed model
Removed: "The enum-based exporter in `libs/export/ogs.mbt` checks fewer rules and has no test against the committed file."
Code: `libs/export/export_test.mbt:186-187`, `:273-274` check generator output with the library's own validator; no `.mbt` under `libs/export` reads `schemas/moonbit-agentic.ogs.yaml`. The comparison to the committed file lives in `schemas/mbt/cmd/main.mbt:723-746` and `:846`, for `schemas/mbt/ogs_gen.mbt` only.
Resolution: merge the two generators, or add a test that compares `libs/export/ogs.mbt` output with the committed file.

### G16. No run of the official `scip` CLI
Removed: "No run of the official `scip` tool appears in the repository."
Code: no script or CI file invokes `scip lint`, `scip print`, `scip snapshot` or `scip stats` (rg over `scripts/` and `.github/`).
Resolution: add `scip lint` on the `--out-pb` output to `validate-all`.

## TLA+, Quint, Veil and Lean

### G17. No implementation-proved result exists
Removed: "The third level, a proof that `libs/queue` implements the model, has no proofs yet."
Code: `docs/MARS.md:151` defines `implementation-proved`; `docs/MARS.md:395` says code-level refinement (`QueueImplementation`) is open.
Resolution: write a refinement proof from `libs/queue` to the queue model, or scope the README to model proofs (v4 names the level only).

### G18. The 4,149,597-state Veil check is not a MARS receipt
Removed: "is reported in the simulation shard report and is not yet bound as a MARS evidence receipt (`docs/MARS.md`)"
Code: `shards/dst-quint/SHARD-REPORT.md:51` records the run; `docs/MARS.md:395` says it is not bound in `selune_commit_queue/obligations.mars`.
Resolution: bind the run as an `evidence` receipt. Do not hand-edit status fields in `obligations.mars` (repository invariant 1); use the MARS tooling.

### G19. Apalache has no recorded run, and Veil's SMT encoding covers less of Quint
Removed: "Apalache is installed, any result it produced would count only as evidence, no Apalache run is recorded in MARS, and Veil's SMT encoding accepts a smaller part of Quint than Apalache's SMT encoding (`spec/CONFORMANCE-NOTES.md`)."
Code: `spec/CONFORMANCE-NOTES.md:10` (Apalache 0.63.0 on PATH), `:55` (Veil SMT subset); no Apalache match in `spec/SELUNE.mars` or `docs/MARS.md`.
Resolution: run Apalache on `spec/commit_queue.qnt` and record it as evidence, or drop Apalache from the toolchain description.

Note (kept in v4 as scope): the queue proofs hold for one instance (three candidates, two definitions, one shared resource, batch depth at most three; `spec/commit_queue.qnt:100-101`). If the owner wants a parametric claim, see X1.

## Deterministic simulation

### G20. The simulation never runs real `moonc`, Git or the sandbox
Removed: "The simulation covers the queue and fakes everything around it, so it never exercises real `moonc`, Git or the sandbox."
Code: `libs/sim/dst_runner.mbt:63-76` builds each schedule on `SimEnv::new` with fake services.
Resolution: add a slower campaign that runs a sample of seeds through the real git adapter and `moon`.

### G21. No hypervisor, coverage guidance or liveness mode
Removed: "It has no hypervisor, no coverage guidance to steer runs toward unvisited states, and no liveness mode."
Code: no coverage or liveness code in `libs/sim/*.mbt` or `libs/sim/cmd/main.mbt` (rg for `coverage|liveness`); `run_dst_campaign` samples seeds uniformly (`libs/sim/dst_runner.mbt:446`).
Resolution: add state-coverage counters and a liveness check (every enqueued candidate reaches a terminal state within N steps).

### G22. The million-schedule campaign has no planted bug
Removed: "The million-schedule campaign has no planted bug to show `check_invariants` would catch one"
Code: `libs/sim/dst_runner.mbt:396-508` runs the real queue with no mutation switch. The negative controls are elsewhere: `libs/sim/effect_bugs_dst.mbt:217` (runtime bugs) and `libs/sim/conformance.mbt:305` (trace replay).
Resolution: add a mutant queue (for example one that publishes a cancelled candidate) and require the campaign to report a violation.

### G23. A reported failing seed cannot be replayed alone
Removed: "a reported failing seed cannot yet be replayed by itself."
Code: per-schedule seeds are `splitmix64_mix(base_seed + i)` (`libs/sim/dst_runner.mbt:446`), the report stores that mixed value (`:483`), and the CLI `--seed` sets the base seed (`libs/sim/cmd/main.mbt:174-181`), so passing the reported seed back runs a different schedule.
Resolution: add a `dst-one --schedule-seed` mode that calls `run_one_dst_schedule` with the reported seed.

## LLM wiki and SIM

### G24. The `veil_mc_unbounded_oom` metric is a text search
Removed: "the MoonBit collector measures the metric by checking that the model file contains the text `mcStateBound` (`llm-wiki/tools/mbt/src/core/sim_core.mbt`), so the entry is `fixed` without a second window or a second Veil run."
Code: `llm-wiki/tools/mbt/src/core/sim_core.mbt:1261` returns 0 when the file contains `mcStateBound`.
Resolution: measure the metric from a recorded Veil run (exit status and peak memory).

### G25. A SIM recheck cites a collector that is gone
Removed: "The recheck cites a Python collector that is no longer in the tree"
Code: `llm-wiki/sim/veil-mc-state-explosion.md:16` cites `llm-wiki/tools/sim_collectors/selune_metrics.py`; that directory does not exist.
Resolution: rerun the recheck with the MoonBit collector and cite it. Do not restore the Python file (repository invariant 3).

### G26. All four `fixed` entries were rechecked inside one 24-hour window
Removed: "It holds one observation, a Veil run at 16:05 on 28 November 2026, and one recheck at 17:15 the same afternoon with a streak of 2, both inside the 24-hour observation window the entry declares." and "The timing applies to all four entries now marked `fixed` in `llm-wiki/SIM.md`: each declares a 24-hour window, and each was observed and rechecked 50 to 70 minutes apart on the same afternoon."
Code: `llm-wiki/SIM.md:6`, `:10-13` (four `fixed`); each `llm-wiki/sim/<entry>.md:16-17` shows a recheck at 17:15 on 2026-11-28 in a window that began the same afternoon, with `window: 24h`. `sim_is_fixed` (`llm-wiki/tools/mbt/proofs/kernel.mbt:132-134`) does not check that the streak spans separate windows.
Resolution: require each streak step to fall in a new window, then recheck the four entries.

### G27. Parts of Karpathy's pattern are left out
Removed: "Selûne leaves out the Obsidian note app, embedding search and the model-driven half of Karpathy's lint."
Code: no Obsidian, embedding or vector reference in `llm-wiki/CLAUDE.md`; the lint is deterministic (`llm-wiki/tools/mbt/src/core/wiki_lint.mbt`).
Resolution: accept as scope, or add a model-driven lint pass.

### G28. No check for contradictions or superseded claims
Removed: "Nothing automated catches a contradiction between pages or a claim a newer source superseded."
Code: no contradiction check in `llm-wiki/tools/mbt/src/core/wiki_lint.mbt` (rg `contradict` returns nothing).
Resolution: add a model-driven lint pass (see G27) or a claim index with source dates.

### G29. Summaries go stale when their live targets change
Removed: "Because raw entries point at live files, a summary can go stale when its target changes"
Code: `llm-wiki/raw/SOURCES.tsv` holds paths, and `wiki_lint.mbt:856` checks its header; no content digest is pinned per source.
Resolution: pin a content digest per source and flag a page whose source digest changed.

### G30. Orphan pages warn, though the schema requires zero
Removed: "and orphan pages produce only a warning, although the schema says zero are required."
Code: `llm-wiki/tools/mbt/src/core/wiki_lint.mbt:960`, `:971`, `:1019-1020` tag orphans `warn` and exclude them from failure; `llm-wiki/CLAUDE.md:47` says "Zero failures and zero orphans are required."
Resolution: make orphans fail the lint, or change the schema text.

## Other findings (no sentence removed)

X1. `spec/commit_queue_param_proofs.lean` holds a `quint_module` over `spec/commit_queue_param.qnt` with `#gen_steps` and `#check` lines only, no theorems (lines 1-30, 0 `sorry`). The README does not mention it. A parametric proof there would remove the one-instance scope of the queue proofs.
X2. `design/ARCHITECTURE-INFRASTRUCTURE.md:250` gives "4.06M queue states"; `shards/dst-quint/SHARD-REPORT.md:51` gives 4,149,597. One of the two documents is out of date.
X3. v3 had no blank line before "Selûne keeps the three layers" (`README.md`, the SIM paragraph), so Markdown joined it to the previous paragraph. v4 adds the blank line.

## Part 3: Self-Improvement Memory (S1 to S24)


Snapshot: working tree of /home/hoskinson/moonbit-agentic-platform at 2026-11-28 22:55 MST, HEAD 975e0a4. The SIM files and the wiki-tool sources were edited (uncommitted) at 22:50 to 22:52 by another session. Copies of every cited file with sha256s: /mnt/ai-scratch/sim-research/snapshot/ (HEAD copies: SIM.md.HEAD, veil.HEAD.md). Paper pages are PDF pages, which match the printed page numbers.

Order: records or tools that state something false, then defeatable rules, then paper elements that are absent, then doc drift.

## 1. Committed SIM.md declares four entries fixed inside one window (critical)

Gap: HEAD llm-wiki/SIM.md marks all four entries `fixed` with streak=2, yet each declares `window: 24h` and was observed and rechecked 50 to 70 minutes apart on 28 November (observed 16:05 to 16:25, recheck 17:15).
Evidence: snapshot/SIM.md.HEAD:6 ("open 0, regressed 0, fixed 4"), :25, :37, :49, :61 (streak=2). The uncommitted working tree corrects this: llm-wiki/SIM.md:6 ("open 4, regressed 0, fixed 0"), status computed by sim_core.mbt:718 evaluate_windows and :921 SimEntry::status. README.md:379 still repeats the committed state.
Resolution: commit the corrected tree. Make a recorded streak above the computed streak a lint failure (it is a warning at sim_commands.mbt:345-357).

## 2. Recheck observations were rewritten in place (critical)

Gap: the 17:15 recheck lines were edited after the fact. streak=2 became streak=1, "(same-window <24h)" was inserted, and the source changed from `llm-wiki/tools/sim_collectors/selune_metrics.py` to `llm-wiki/tools/wiki-tool sim collect`. The measurement taken at 17:15 is now attributed to a collector that did not produce it. The paper's update appends records and merges "without dropping their histories".
Evidence: snapshot/veil.HEAD.md:16 against llm-wiki/sim/veil-mc-state-explosion.md:16 (same for the other three entries). Paper p4 (§3.2, "appends this record to the cited problem or creates a new entry, preserving earlier attempts"), p21 (§D.1, "preserving all attempts").
Resolution: restore the original lines verbatim and add a correction as a new line (a new recheck by the MoonBit collector, or a note). Add a lint or pre-commit check that rejects edits to existing `observed:` and `recheck:` lines.

## 3. Committed records cite a Python collector that is not in the tree (critical)

Gap: HEAD SIM.md says "Generated by `sim.py index`" and every recheck cites `llm-wiki/tools/sim_collectors/selune_metrics.py`. No such path exists in git, and CLAUDE.md invariant 3 forbids Python in committed code. The evidence trail for every committed recheck leads nowhere.
Evidence: snapshot/SIM.md.HEAD:3, :25, :37, :49, :61; `git ls-files llm-wiki/tools` lists no sim_collectors; CLAUDE.md invariant 3.
Resolution: resolved by gap 2's correction plus a lint rule that fails a `src` path that does not exist.

## 4. Caller-supplied timestamps defeat the window rule (high)

Gap: `sim recheck --at ISO`, `sim observe --at`, `sim deploy --at` and `sim attempt --recorded` accept any time and never compare it with the clock. `recheck --at <24 h later>` measures today's repository, stamps a future time and advances the streak to 2, which makes the entry `fixed`. The window rule the kernel checks is only as good as these stamps.
Evidence: llm-wiki/tools/mbt/cmd/main.mbt:21-25 (flags); cmd/sim_commands.mbt:1841-1853 (at_raw parsed, no comparison with now); proofs/kernel.mbt:156-192 reason on elapsed seconds handed to them. Observed at 2026-11-28T23:02: `./bin/selune wiki sim recheck veil-mc-state-explosion --at 2026-11-29T17:00 --dry-run` printed "veil-mc-state-explosion A1 recheck (dry run): met (veil_mc_unbounded_oom=0), streak=2, status=fixed" (dry run gated at sim_commands.mbt:1964; no file changed).
Resolution: reject times later than now, store the wall-clock time of the write next to any claimed time, and allow a past time only with `--backfilled`, which the lint counts separately.

## 5. Nothing checks that the prediction came before the outcome (high)

Gap: the paper's central rule is that predictions are "recorded before evaluation and checked afterward". The lint never compares `recorded=` with the `observed:` time, and git cannot confirm the order: the SIM files were first committed at 17:55, after every observation (16:05 to 16:25) and recheck (17:15). Three of four attempts have recorded equal to deployed_at.
Evidence: paper p4 (§3.2), p22 (§D.3, "predicted lists the tasks expected to be fixed before evaluation"); sim_commands.mbt lint body (112-523) has no recorded-versus-observed comparison, only the audit-close check at :424; `git log --diff-filter=A -- llm-wiki/sim/` gives 2026-11-28 17:55 eb405a6; llm-wiki/sim/*.md:11 headers.
Resolution: fail lint when an observation time precedes `recorded`. Record the git commit of the attempt line when it is written, and have `observe` refuse an attempt whose prediction is not committed.

## 6. Collectors measure the present; window flags are ignored (high)

Gap: `sim collect --since ISO --until ISO` parses both flags and drops them. Every collector reads the repository as it is now. A "window" therefore means two snapshots 24 hours apart, not a measurement over the window, and the docs and skill describe collectors that print a value over `--since/--until`.
Evidence: cmd/main.mbt:15, :109 (flags consumed); cmd/sim_commands.mbt:539 run_sim_collect takes no window; cmd/collectors.mbt:153-163; ~/.claude/skills/wiki-llm/SKILL.md:76.
Resolution: implement window-scoped collection (for example from git history between the two stamps) or remove the flags and correct the docs.

## 7. veil_mc_unbounded_oom never runs Veil (high)

Gap: the root cause is an out-of-memory Veil BFS. The collector checks the text of `mcStateBound`, the absence of `sorry` in the Lean file, `quint typecheck`, and a `quint run` of 10 samples and 5 steps. It never runs the Veil BFS that ran out of memory, so a BFS regression keeps the metric at 0. The metric name claims an OOM measurement it does not make.
Evidence: cmd/collectors.mbt:83-123; llm-wiki/sim/metrics.json description; llm-wiki/sim/veil-mc-state-explosion.md:3, :15 (the 16:05 observation came from a manual Veil run cited to audit/round1/SUMMARY.md:99).
Resolution: run the bounded `quint verify --backend veil ... --state-constraints mcStateBound` under the memory cap with a time limit, and report OOM or timeout as 1.

## 8. moon_manifest_syntax_errors misses most of its root cause (high)

Gap: the collector counts only files named moon.mod.json or moon.pkg.json under libs/. The root cause also names inline `deps = [...]` syntax, and modules outside libs/ (llm-wiki/tools/mbt, games/) are not scanned. The metric reads 0 once the JSON files are gone, whatever else the root cause covers.
Evidence: cmd/collectors.mbt:11-34; llm-wiki/sim/moon-mod-manifest-syntax.md:3.
Resolution: scan every moon.mod and moon.pkg in the repository for legacy syntax with the MoonBit parser.

## 9. stale_metric_drift_count matches three fixed strings (high)

Gap: the collector looks for "Quint 0.34.0" in docs/TOOLCHAIN-FACTS.md, `quint = "0.34.0"` in toolchain.lock and "MoonBit Agentic Platform (former" in docs/ARCHITECTURE-INFRASTRUCTURE.md. The root cause covers package counts, unlabeled benchmark figures, docs and UI. The edit removed those three strings, so the prediction cannot fail on the problem it names. The paper scores edits on evaluation tasks separate from the edit.
Evidence: cmd/collectors.mbt:138-150; src/core/sim_core.mbt:1833-1860; llm-wiki/sim/stale-metric-drift.md:3; paper p3 (§3.1, evolve and held-out sets).
Resolution: derive drift checks from toolchain.lock and the package listings, and scan README, docs and site pages.

## 10. Observation sources do not support the observations (high)

Gap: moon-mod-manifest-syntax A1 observes "All 21 libs/ roots use moon.mod/moon.pkg DSL with 0 legacy JSON manifests" and cites audit/round1/SUMMARY.md, which contains no such statement. stale-metric-drift A1 cites the same file, whose P1-20 row reports the stale Quint 0.34.0 pin as a finding and does not confirm the fix.
Evidence: llm-wiki/sim/moon-mod-manifest-syntax.md:15; llm-wiki/sim/stale-metric-drift.md:15; audit/round1/SUMMARY.md:70 (P1-20); rg for "moon.mod", "manifest", "21 libs" in SUMMARY.md finds only unrelated rows :32, :69, :77.
Resolution: record new observations from `sim collect` output, cite that output, and lint that an observation `src` mentions the metric.

## 11. Stale deploy evidence passes lint (medium)

Gap: moon-mod-manifest-syntax evidence pins docs/TOOLCHAIN-FACTS.md at sha256 dc7b3683..., the file now hashes 6b8a2555..., and lint passes with a warning.
Evidence: llm-wiki/sim/moon-mod-manifest-syntax.md:18; `sha256sum docs/TOOLCHAIN-FACTS.md`; `./bin/selune wiki sim lint` output: "warn: sim/moon-mod-manifest-syntax.md A1: file docs/TOOLCHAIN-FACTS.md changed since deploy (sha256 differs)" then "SIM lint: 4 entries, 0 failures, 1 warnings -> PASS"; sim_commands.mbt:409-414.
Resolution: pin evidence to a git commit and path instead of a mutable file hash, or require a fresh `deploy --evidence` when an open attempt's evidence changes.

## 12. Attempt filed under an audit that had already closed (medium)

Gap: wcag-contrast-drift A1 is recorded at 16:15 under the Round-1 audit entry in AUDITS.tsv (row 2), which AUDITS.tsv closes at 16:05. The lint checks only other audits that close after an attempt.
Evidence: llm-wiki/sim/wcag-contrast-drift.md:11; llm-wiki/sim/AUDITS.tsv:2; sim_commands.mbt:420-436 (check at :424).
Resolution: fail an attempt whose `recorded` is later than its own audit's close time.

## 13. The paper has no fixed, regressed, window or streak rule; Selûne's status model is its own (medium)

Gap: the paper defines no entry status. Outcomes are per task: `fixed` and `missed` sort the predicted tasks of one attempt after one evaluation, and accepted edits are recorded whatever their outcome. The 24-hour window, the two-window `fixed` rule, `regressed` and `recheck` come from Selûne (and the wiki-llm skill), and no paper result supports them. The docs present the scheme as following the paper.
Evidence: paper p4 (§3.2), p22 (§D.3); a search of the full text finds no status, window, streak or recheck rule. Selûne: src/core/sim_core.mbt:14-26 (24h default, 2 windows), :718, :921; proofs/kernel.mbt:184; docs/WIKI-LLM-WORKFLOW.md:11; llm-wiki/CLAUDE.md:3.
Resolution: state in the docs that the window and status rules are Selûne additions, and keep per-target fixed and missed outcomes (gap on task lists) as the paper's unit.

## 14. No failed, missed or regressed attempt is on record (medium)

Gap: four entries, one attempt each, every observation met. The paper records the chosen edit "even when the edit regresses or fails to fix a predicted task", and its P8 entry holds two attempts that fixed none of their predicted tasks. The veil entry's own observation mentions an earlier unbounded finding that was withdrawn, and no attempt records it.
Evidence: llm-wiki/SIM.md:6-13; paper p4 (§3.2), p29 (Figure 10, P8); llm-wiki/sim/veil-mc-state-explosion.md:15.
Resolution: record every chosen edit whose prediction missed, using `sim attempt --backfilled` for past ones.

## 15. Predictions are one aggregate threshold, not task lists (medium)

Gap: the paper's attempt stores `predicted` (tasks expected to be fixed), `fixed`, `missed` and `passed/total`. Selûne stores one `metric op value`, and all four predictions have the form `metric == 0` on a metric the edit itself drives to 0. There is no per-target outcome and no pass ratio.
Evidence: paper p22 (§D.3); src/core/sim_core.mbt:119 parse_prediction, :259 judge_predictions; llm-wiki/sim/*.md:14.
Resolution: allow a list of named targets (tests, files, audit findings) in the prediction and record fixed and missed per target.

## 16. The memory is not wired into the agents that propose and select (medium)

Gap: in the paper the proposer gets the complete SIM in its system prompt each round, the selector reads it, and each proposal cites a root cause. In Selûne the instruction to read SIM.md and cite an id exists only as prose. The `context build`, `propose` and `validate` steps do not load SIM, and nothing checks for a cited id. `libs/knowledge` carries a `sim_warnings` field that only a test fills: no production code constructs `WikiAvailable`.
Evidence: paper p4 (§3.2, "the proposer receives the complete SIM in its system prompt"; "Each proposal cites an existing root cause or names a new one"); llm-wiki/CLAUDE.md:48; llm-wiki/SIM.md:4; libs/knowledge/wiki.mbt:47, :623; libs/knowledge/wiki_test.mbt:76 (only constructor).
Resolution: add SIM.md to context packs for workflow-changing tasks, and require a SIM id (or `new`) in `propose` metadata for files under the SIM-governed paths.

## 17. Agents get a bounded slice of SIM, not the whole record (medium)

Gap: the paper gives the proposer and selector all entries "without retrieval or truncation". Selûne caps an entry at 60 lines, and its MCP tool exposes SIM through a "token-bounded index-first search", which returns hits and not the full record.
Evidence: paper p4 (§3.2); src/core/sim_core.mbt:8 (sim_max_lines = 60), cmd/sim_commands.mbt:217 (lint failure); libs/mcp/mcp.mbt:230-232.
Resolution: give agents a full-record read (`sim show --json` over MCP) and move long history into further attempts instead of a line cap.

## 18. No scheduler runs observe-due (medium)

Gap: the second window for every entry opens on 29 November, but no timer, doctor step, Makefile target or CI job runs `sim observe-due` or `sim recheck`. The skill says every lead tick runs it.
Evidence: rg `observe-due` outside llm-wiki/tools/mbt finds only docs/WIKI-LLM-WORKFLOW.md; scripts/doctor.sh:505-514 runs lint only; ~/.claude/skills/wiki-llm/SKILL.md:71.
Resolution: run `observe-due` from doctor or a user timer, and lint fail an attempt whose eligible window passed more than one window ago without a recheck.

## 19. Provenance lacks the paper's transfer context and evolve/held-out split (low)

Gap: the paper's provenance names domain, benchmark, policy and round, the file carries `carried_from` and only evolve-set feedback reaches SIM. Selûne records lane and model but no carried_from for session or model changes, and the metrics are not separated from the repository's held_out_tests/.
Evidence: paper p3 (§3.1), p4 (§3.2), p22 (§D.3); llm-wiki/sim/*.md:11; AGENTS.md.
Resolution: add a `context` field (repository revision, agent model, session) and keep SIM metrics off held-out tests.

## 20. README describes the old status rule and collector (low)

Gap: README.md:377 defines fixed by the "recorded streak", and README.md:379 describes the veil collector as a text match and says four entries are "now marked fixed". Both mismatch the working tree.
Evidence: README.md:377, :379; llm-wiki/SIM.md:6; cmd/collectors.mbt:91-123.
Resolution: replace README.md:372-379 with SIM-SECTION.md.

## 21. The tool README calls SIM tracking "formally verified" (low)

Gap: `moon prove proofs` proves 11 goals, all in proofs/kernel.mbt (integer contracts). The parsing, timestamp and status code in sim_core.mbt and sim_commands.mbt carries no proof, and gap 4 shows the timestamps decide the status.
Evidence: llm-wiki/tools/mbt/README.md:3; `moon prove proofs` on a scratch copy: "11 goals proved".
Resolution: reword to "kernel contracts proved by moon prove".

## 22. The workflow guide says agents never repeat failed fixes (low)

Gap: docs/WIKI-LLM-WORKFLOW.md:11 says SIM records outcomes "so agents never repeat failed fixes". No check enforces it, and no failed fix is on record.
Evidence: docs/WIKI-LLM-WORKFLOW.md:11; see the gaps on wiring and on missing failures.
Resolution: state the read rule as an instruction, or enforce it through `propose`.

## 23. The wiki-llm skill prescribes Python tools that Selûne forbids (low)

Gap: the skill tells agents to run `sim.py` and `scripts/sim_collectors/` (Python) and copy them into llm-wiki/tools/, which conflicts with CLAUDE.md invariant 3 and with the MoonBit wiki-tool. The Python collector path cited in gap 3 matches the skill's `scripts/sim_collectors/` layout.
Evidence: ~/.claude/skills/wiki-llm/SKILL.md:63, :87-95; CLAUDE.md invariant 3.
Resolution: add a Selûne note to the skill that maps each sim.py command to `./bin/selune wiki sim`.

## 24. Name collision between SIM and libs/sim (low)

Gap: `libs/sim` is deterministic simulation testing, unrelated to SIM, and the audit summary calls it "Sim". Readers and `wiki query "SIM"` mix the two.
Evidence: README.md:368, :613; audit/round1/SUMMARY.md:70.
Resolution: refer to the memory as "SIM memory" in docs and to libs/sim as "DST" in prose.

## Part 4: Former README section "Limits and trust boundary" (L1 to L8)

The owner cut this section from the README on 2026-11-28. Each bullet is a limit to resolve; the text is kept verbatim.

L1. Open formal scope: Level 2 Lean/Veil proofs cover the Quint state machines (`commit_queue.qnt`, `cell_lifecycle.qnt`), not the MoonBit code. The commit-queue model fixes three candidates, two definitions and a speculation depth of 3 (`CANDS = Set(1, 2, 3)`, `DEFS = Set(1, 2)`), so its proofs cover that instance. The cell-lifecycle model takes its set of cells as a parameter. Full MoonBit implementation refinement (`QueueImplementation`) is an open Level 3 obligation, and the only bridge from model to code today is deterministic simulation and Quint trace replay. The SelûneCraft v2 Level 2 Veil/Lean proofs are open.

L2. Trusted translation and tooling: inductive model proofs trust the Quint-to-Veil translation, Lean 4.35.0 kernel, MoonBit 1.0 RC1 compiler, Linux `bwrap`/cgroups, `git`, `libsqlite3`, and minimal POSIX C FFI stubs (`proc_stub.c` / `cells_stub.c`).

L3. `moon prove` maturity: `moon prove` is experimental. A `proved` result trusts the Why3 translation, its prelude and the SMT solver, with no proof certificate that a kernel re-checks. The default prelude treats `Int` as an unbounded integer unless `prelude_proof_machine_int` is selected, so 32-bit overflow is outside the default claim. On the merge queue, with `strict_proof_gate` off (the default), a proof result of `timeout` or `unknown` is recorded and the change still merges.

L4. Cryptography and signing keys: `libs/crypto_ffi` uses a hand-written C-ABI HMAC/SHA-256 implementation, not an audited library (`libcrux`/`aws-lc`), and local attestations/manifests currently use symmetric HMAC. Production multi-tenant deployments require asymmetric signing keys behind an HSM or foreign-interface boundary.

L5. Held-out guard and landing gate: `scripts/selune-guard-held-out.sh` is a client-side, pattern-based defense-in-depth guard (evadable by adversarial shell obfuscation), and the active worktree cell `bwrap` sandbox mounts the working tree writable so agents can edit code. The binding check runs at landing: `agentic commit` runs the integrity gate (`run_integrity_gate` in `libs/cli/cmd/edit_validate.mbt`), which rejects tampering with `held_out_tests/`, deleted tests, weakened assertions and weakened specs. That gate has no rule for `obligations.mars`, so the client-side guard is the only protection for MARS files today. Agents can read `held_out_tests/` inside a cell: context packs leave those files out, but the checkout contains them.

L6. Sandbox strength: `bwrap` shares the host kernel. It stops accidental writes, tampering with sibling cells, network exfiltration and basic path escapes. It does not stop a kernel privilege-escalation exploit, so run untrusted multi-tenant work inside a VM boundary such as Firecracker, KVM or gVisor.

L7. Permissive defaults: with no auth policy, which is the stdio setup every adapter installs, the MCP server gives its default principal the `publisher` role on every repository, so any local client can call `propose`, `validate` and `commit`. Set `MCP_PRINCIPAL_ROLE=read_only` to narrow it. `agentic commit` checks each evidence record's content hash and does not verify a signature, so a process that can write `.agentic/evidence/` can write a record the gate accepts.

L8. Measurement scope: all benchmarks, cell gates and verification runs were measured on one linux-aarch64 host (`btrfs`, `bwrap`, `z3`), and no CI job reruns them. Fleet concurrency scale and live multi-model LLM agent costs are modeled, not benchmarked against live LLM APIs.


## Part 5: Found in the deep dive/lineage/SIM council revision (N1 to N4)


## N1. The working tree changed during the revision, and the README describes the design

Another lane rewrote many libraries in the working tree during the council and the revision, without committing. Files changed after 23:04 on 2026-11-28 include `libs/cli/cmd/{facts,commit_queue_bridge,edit_validate,git_sandbox}.mbt`, `libs/cli/cmd/moon.pkg`, `libs/queue/{engine,types,leases,git_adapter}.mbt`, `libs/runtime/{outcome,bracket,cause_scope,services}.mbt`, `libs/identity/{ids,closure}.mbt`, `schemas/fact_store.sql`, `libs/mars/src/checker/*`, `libs/cells/*` and `llm-wiki/tools/mbt/src/core/{wiki_lint,text}.mbt`. A copy taken at 2026-11-28T23:25:49-07:00 already closes, uncommitted, several listed gaps: #1, #2, #37 to #39 and G3 (facts.mbt calls `libs/identity`), #9, #28 and G1 (real check, test, prove and worktree removal in the bridge), G10 and #35 (`ValidationFailedWithCleanup`, `InterruptedWithCleanup`), #46 (import-graph rename scope) and #78 (provenance in the entity key). The revised sections follow the owner's ruling and describe the design. Two statements in the deep dive are pinned to HEAD and break if the working tree lands as it stood at 23:25: "`Outcome[A, E]` has five cases" in section 3 (the working tree has six, with `InterruptedWithCleanup`) and the `engine.mbt:645-660` citation and snippet in section 3 (the bracket moved to about line 753 and its release now returns "leaked worktree=..."). Re-run the gap list against the committed tree before you push, and close the entries the commit fixes.

## N2. No CI job runs the MARS audit

`docs/TRUSTED-BASE.md:106` makes the MARS formal audit a fail-closed release gate. `.github/workflows/` holds only `pages.yml`, and no script or receipt runs `./bin/selune mars audit` as a release step. Gap #30 covers only the Lean build.

## N3. The identity CLI documents a command it does not dispatch

`libs/identity/cli/main.mbt:5` documents `interface-digest <mbti_entry> [--coherence <impl1> ...]`. `main` (lines 210 to 240) dispatches only `toolchain-digest`, `pkg-interface-digest`, `body-digest` and `verify-corpus`, and any other name aborts with "unknown command". The deep dive shows `pkg-interface-digest`.

## N4. Two sets of cell sandbox defaults

`SandboxPolicy::default()` in `libs/cells/types.mbt:191-194` sets MemoryMax 4,096 MiB, MemorySwapMax 512 MiB and TasksMax 256. `cells run` calls `run_supervised_cell`, which passes 1,024 MiB, 256 MiB and 128 (`libs/cells/cmd/manager.mbt:1181-1184`, `:1235-1236`), so the CLI never applies the policy default. The deep dive gives the `cells run` values. Choose one set of defaults.

## Part 6: Found in the confirm-of-fix pass (M1 to M3)


Line numbers refer to the working tree on 2026-11-28 at about 23:50. Another lane is rewriting these files, so the symbol names are the stable reference.

## M1. The CLI landing path skips the candidate bracket

Design (README, LINEAGE intro and Effect section): the CLI hands the candidate to `libs/queue`, which validates it inside the `worktree:<candidate id>` bracket.
Code: `libs/cli/cmd/commit_queue_bridge.mbt:1065` calls `cq.validate_candidate(cand_id, external_verdicts=verdicts)`. In `CommitQueue::validate_candidate`, `libs/queue/engine.mbt:631` audits each supplied verdict with `verify_evidence_binding` and returns at `:749` before the bracket at `:753-754` runs. The only bracketed check on the CLI path is the whole-program recheck in `CommitQueue::eval_spec_batch` on `batch-wt:<n>` (`:1363-1364`).
Resolution: run the candidate checks inside the `worktree:<candidate id>` bracket on the CLI path too, or have `validate_candidate` open the bracket for the audit and recheck.

## M2. The operator does not see both errors on the CLI path

Design (DEEPDIVE section 3): when a candidate's checks fail and the worktree removal also fails, the operator sees both errors, the validation failure first.
Code: when the batch bracket fails, `CommitQueue::eval_spec_batch` (`libs/queue/engine.mbt:1414-1427`) records the cleanup failures with `record_cleanup_failures` and drops the check failure (`Failure(_) => false`), and the batch result is `SpecFail`. The CLI's `TraceService` is in memory (`libs/cli/cmd/commit_queue_bridge.mbt:979`) and is never written out, and the CLI returns only `commit_queue_spec_failed:SpecFail` (`:1073-1076`).
Resolution: return the check failure and the cleanup failures from `eval_spec_batch`, and have the CLI print or persist both, the check failure first.

## M3. The CLI SCIP exporter has the same call-site column fallback as G14

Design (LINEAGE, SCIP and OGS section): each CLI reference occurrence spans the target's name at the recorded call site.
Code: `libs/cli/cmd/exporters.mbt:1483-1495` takes `call_site_col`, else the caller span's `start_col`, else 0, so a missing column gives a range that can miss the name. G14 covers only `libs/export/scip.mbt`.
Resolution: record the call-site column for every authoritative edge, or skip edges that lack it.

## Part 7: Found in the README opening council (O1 to O5)


The opening in OPENING-v2.md states the design. Each entry below is a design claim that the code does not yet carry, or a shipping step, and is not yet listed in docs/README-GAPS.md. Entries O2 and O3 lived only in GAPS-OPENING.md, so V2-1 and V2-2 carry them into an accepted gap file.

V2-1. Agents do not work in cells on the `agentic` path (restored claim, carries O2).
   Opening claim: "Each agent works in its own sandboxed Git worktree cell" (tagline and paragraph 1), and `agentic propose` builds the candidate in that cell.
   Design: docs/TRUSTED-BASE.md:16 and :36 (agents isolated in locked worktree cells), docs/ARCHITECTURE-INFRASTRUCTURE.md:183-196 (cells submit CandidateTree + OpLog + ReadSet to the commit queue).
   Code: `agentic propose` and the replay in `agentic commit` extract the tree into a plain directory under `.agentic/worktrees/` (`extract_git_tree_to_dir`, libs/cli/cmd/git_sandbox.mbt:351-385 at HEAD). libs/cli does not import libs/cells. Related: README-GAPS entries 25 and 32.
   Resolution: route `agentic propose` and replay through a `libs/cells` cell, and have the commit queue land submitted cells.

V2-2. No command runs a language adapter manifest's check and test commands (restored design claim, carries O3).
   Opening claim: a manifest "names the language server and the check and test commands" and "maps their results onto the ten verdicts", which in the design makes them landing checks for that language.
   Design: docs/FORK-AND-PLUGIN-ADAPTERS.md:62-76 (tier B adapters with SCIP identity and `cargo check`/`test`, `tsc`, `ty`/`pytest`, `go vet`/`go test`).
   Code: `selune init` reads only `tooling.lsp` (scripts/selune-init.sh:211-219, 325-345). libs/adapter validates and lists manifests. No command runs a manifest's check, test, SCIP or Tree-sitter entries.
   Resolution: add an `agentic validate` path that runs the manifest's check and test commands inside `bwrap` and records them as evidence.

V2-3. The workflow diagram is not tracked in Git.
   Opening embeds `design/art/readme/01-staged-change-workflow.png`. The file exists in the working tree (1,411,108 bytes, 2026-11-28 21:01) but `git ls-files` does not list it, so a clone renders a broken image.
   Resolution: add the PNG (and 02 to 04 in the same folder, which later sections embed) in the same commit as the README.

V2-4. The "Pure MoonBit" badge alt text overstates the language mix.
   The header badge reads "Python 0 files (Pure MoonBit)" with alt text "Pure MoonBit". The zero-Python count holds. The tree also holds Bash wrappers (bin/selune, scripts/selune-init.sh, adapters/*/install.sh), a 2,037-line Node.js MCP gateway (libs/mcp/bin/agentic-mcp.mjs, entry 20) and C stubs (libs/cli/cmd/moon.pkg:22). The owner's rule keeps the header byte-identical apart from the Pages badge label, so the opening keeps the badge.
   Resolution: owner decision. Either relabel the badge "Python 0 files" with matching alt text, or accept the project invariant wording ("all platform logic is MoonBit, plus minimal shell and JS wrappers").

V2-5. The working-tree verifier accepts a failed proof record (carries the defect in O1).
   Opening claim: `agentic commit` refuses any verdict but `passed`, and accepts `proved` from a proof check.
   Code: the uncommitted working-tree `verify_mandatory_evidence` accepts a `proof_contracts` record with method `moon-prove` whatever its verdict, including `failed` or `disproved` (working tree libs/cli/cmd/commit_queue_bridge.mbt:239-241, as recorded in GAPS-OPENING.md O1).
   Resolution: accept only `proved` for a mandatory proof record. If advisory proofs stay, treat `unknown`, `unsupported` and `timeout` as advisory and reject `failed`, `disproved` and `counterexample`.

Restored claims covered by existing README-GAPS entries (no new entry):
- Read-set mismatch on an interface digest triggers typed replay: entries 2, 4, 5, 46, 48, G6, G8. Design: libs/edit/types.mbt:138-160 (EditOp, ReadEntry, EditPlan), libs/identity/ids.mbt:590-611 (LogicalDefId carried across Rename), libs/identity/canonical_interface.mbt:275 (interface digest covers the .mbti entry, so a rename changes it), spec/commit_queue.qnt:560-600 (replay on read-set conflict, new closure digest, evidence invalidated).
- Only the affected tests rerun: entries 3, 6, G4. Design: libs/identity/closure.mbt:1-5, 90-100 (recheck dependents iff InterfaceDigest changed, rerun tests iff a digest in their closure changed).
- Integrity gate rejects a weakened assertion and a hand edit to an obligations.mars verdict: entries 12, 57, 58. Design: CLAUDE.md invariant 1, docs/TRUSTED-BASE.md:16 (libs/policy contract weakening and mutation testing).
- Typed edit operations: entry 5. Design: libs/edit/types.mbt:138.
- Facts and digests built from `moon info` and libs/identity: entries 1, 37, 38, 39, 40.

## Part 8: SQLite storage design (D1 to D5; renamed from S1 to S5 to avoid clashing with the SIM gaps)


Gap 13 covers wiring `libs/cli/cmd` onto `SqliteFactStore`. The gaps below are lags in the schema and the adapter that the wiring needs and Gap 13 does not name. Symbol names are the stable reference; line numbers are from the working tree on 2026-11-29.

## D1. The schema has no op log table

Design (DEEPDIVE section 2, storage; section 3, replay): the op log lives in `index.sqlite`, and `ReplayEngine::replay` reads the operations landed between base and head from it.
Code: `schemas/fact_store.sql` and `libs/facts/cmd/ddl.mbt` define no op log table. The CLI appends to `.agentic/op_log.jsonl` (`libs/cli/cmd/facts.mbt:1179-1185`). The only journal table is `journal_ops` in the cell `registry.db` (`libs/cells/cmd/db.mbt`), which belongs to the cell manager.
Resolution: add an append-only op log table to `schemas/fact_store.sql` and `ddl.mbt`, with a trigger that refuses update and delete, as `evidence_records` has.

## D2. The schema has no logical id rename map

Design: logical ids live in `index.sqlite`.
Code: `entities.logical_id` (`schemas/fact_store.sql:135`) stores the id per entity row, but nothing stores the `LogicalIdRegistry` state or the landed `Rename` records that the CLI keeps in `.agentic/logical_ids.json` (`libs/cli/cmd/facts.mbt:733-813`).
Resolution: add a table for the registry counters and one for landed renames keyed by commit and operation.

## D3. `candidate_overlays` holds no plan, read set or cancel state

Design: candidates live in `index.sqlite`, and MCP `tasks/update` writes `state: "cancelled"` into the candidate's row.
Code: `candidate_overlays` (`schemas/fact_store.sql:88`) has the base manifest, toolchain digest, TTL and `status IN ('active', 'committed', 'abandoned', 'expired')`. It has no column for the plan, operations or read set that `agentic propose` stores in `.agentic/candidates/*.json`, and its status list has no `cancelled`.
Resolution: add plan and read-set columns (or a child table) and a cancel status, and map the MCP task state onto it.

## D4. No evidence event stream and no HMAC field in SQLite

Design: evidence and its event stream live in `index.sqlite`.
Code: `evidence_records` (`schemas/fact_store.sql:201`) has `receipt_digest` and `record_json` but no HMAC tag column, and no table replaces `.agentic/evidence_events.jsonl` (read by `libs/cli/cmd/selftest.mbt:1189`). The CLI authenticates evidence with `.agentic/keys/evidence_hmac.key`.
Resolution: add an HMAC tag column (or state that `record_json` carries it and that `verify_mandatory_evidence` checks it there), and an append-only evidence event table.

## D5. Publishing does not materialize the OGS projection

Design: the OGS 1.1.0 projection is materialized in the same database as the facts.
Code: only `facts-cli graph-ingest-ogs` (`libs/facts/cmd/main.mbt:352`) and the self-test (`libs/facts/cmd/selftest.mbt:958`) call `project_ogs_graph`. `SqliteFactStore::publish_manifest` does not, so `ogs_graph_nodes` and `ogs_graph_edges` are empty for a revision until someone runs the ingest command.
Resolution: call `project_ogs_graph` from the publish path, inside the same transaction as the manifest rows.

## Part 9: README opening gap O4 (carried over) and Fork & agent adapters (AD1 to AD6)

O4. Two agent adapters do not install an active MCP configuration.
   `adapters/README.md:3` says that every adapter wires the Selûne MCP server. The Claude Code `install.sh` copies `CLAUDE.md`, `.claude/settings.json` and the guard script, and writes no `.mcp.json`. It prints the plugin marketplace commands for the user to run instead. The Muse `install.sh` writes its MCP block to `.muse/settings.template.json`, which Muse does not read until the user copies it.
   Resolution: have both scripts write the active MCP configuration, or correct `adapters/README.md`.


ADAPTERS.md states the design. Each entry below is a place where the code differs from it and that no existing gap file covers. Paths are relative to the repository root.

AD1. Outside a fork, four of the five CLIs launch an MCP path that does not exist.
   Design: every CLI starts the server through `.selune/mcp-stdio.sh` in a repository outside a fork.
   Code: `selune init` writes the wrapper and points only `.mcp.json` at it (scripts/selune-init.sh:251-256, 282-305, 309-322). The Grok, Codex, Muse and agy configs that the install scripts copy launch the relative path `node libs/mcp/bin/agentic-mcp.mjs` (adapters/grok/config.toml:11-12, adapters/codex/config.toml:12-13, adapters/muse/settings.json:10-12, adapters/agy/mcp_config.json:4-6). That file exists only in a Selûne checkout.
   Resolution: have `init` rewrite the four configs to `bash .selune/mcp-stdio.sh` when it writes the wrapper, or have each install script take the launcher path as an argument.

AD2. The Grok install script registers no held-out hook.
   Design: every install script registers scripts/selune-guard-held-out.sh as a `PreToolUse` hook (adapters/README.md:3).
   Code: adapters/grok/install.sh:130-134 copies the guard and writes no hook file. adapters/grok/config.toml:20-30 has `[permission] deny` rules only. adapters/README.md:9 names `.grok/hooks/*.json` as Grok's hook format, and adapters/grok/README.md:59-63 says Grok runs `PreToolUse` hooks, so the hook key exists.
   Resolution: add a `.grok/hooks/selune-guard.json` that calls the guard, and make `--check` require it.

AD3. The MCP launcher depends on an uncommitted native server that no install step builds, and the tool count is 21 in the working tree.
   Design: the agent configs start `node libs/mcp/bin/agentic-mcp.mjs`, and the server has 20 tools.
   Code: the working-tree libs/mcp/bin/agentic-mcp.mjs:9-22 is a launcher that exits 127 unless `libs/mcp/_build/.../cmd/server/server.exe` exists. `libs/mcp/cmd/server/` is untracked (`git status` shows `??`). Only `./bin/selune mcp` builds it (bin/selune:551, 572, 600). `selune init` and the install scripts never do. The working tree tool catalog has 21 tools, adding `agentic_wiki_sim_show` (libs/mcp/mcp.mbt:237-243). HEAD has 20 (`git show HEAD:libs/mcp/mcp.mbt`). The generated and root `llms.txt` and docs/FORK-AND-PLUGIN-ADAPTERS.md:17 say 20 (scripts/selune-init.sh:493, llms.txt:11).
   Resolution: commit libs/mcp/cmd/server, have `init` build it (or have the launcher build on first use), and set one tool count in every document when the 21st tool lands.

AD4. No code validates the agent adapter manifests.
   Design: each adapter has a manifest that follows schemas/selune-agent-adapter.v1.schema.json (adapters/README.md:3 says each adapter "validates against" it).
   Code: `rg selune-agent-adapter` outside Markdown finds only the five adapters/*/adapter.json files and the schema. libs/adapter validates language and library manifests only (libs/adapter/cmd/main.mbt:422-456). No install script reads adapter.json.
   Resolution: add the agent-adapter schema to libs/adapter and call it from `./bin/selune adapter validate-dir adapters` and each `--check`.

AD5. The Codex lane profiles land where Codex does not read them.
   Design: the three profiles go into `~/.codex/` and you pick one with `-p`.
   Code: adapters/codex/install.sh:143-145 copies them to `<target>/.codex/profiles/`. adapters/codex/README.md:40 says Codex 0.134+ reads `~/.codex/<NAME>.config.toml`. The script prints a manual `cp` step (adapters/codex/install.sh:154-155), and adapters/codex/README.md:43 gives a different source path (`adapters/codex/profiles/`).
   Resolution: keep the profiles in the repository and give one copy command in both places, or add an `--install-profiles` flag that writes `~/.codex/`.

AD6. `init --agent` accepts `cursor` and `opencode` but installs nothing for them, and its error text lists the wrong names.
   Code: scripts/selune-init.sh:68, 160-162 accept both. scripts/selune-init.sh:268 maps them to no installer. scripts/selune-init.sh:126 says "--agent requires one of: claude|codex|agy|cursor|opencode|all" and omits `grok` and `muse`.
   Resolution: correct the message at line 126, and either document that Cursor and OpenCode read the shared files only or drop the two profiles.

## Existing entries this section relies on (no new entry)

- O2, carried as README-GAPS V2-1: `agentic propose` builds the candidate in a plain directory, not a `libs/cells` worktree cell. The "isolated worktree" sentence states that design.
- O3, carried as README-GAPS V2-2: no command runs a language manifest's check, test, SCIP or Tree-sitter entries. The tier B paragraph states that design.
- O4: Claude Code's install script writes no `.mcp.json`, and Muse's writes `.muse/settings.template.json`. O4 is in /mnt/ai-scratch/readme-council/opening/GAPS-OPENING.md:18-20 and is not yet copied into docs/README-GAPS.md.
- README-GAPS L5: the guard is client side and the landing gate is the binding check.
- README-GAPS L7: with no auth policy the default principal is `publisher`.
- Storage Gap 13: the `agentic` CLI keeps facts and evidence in `.agentic/` JSON files, not the SQLite store (/mnt/ai-scratch/readme-council/storage/STORAGE-DESIGN.md:82).


## Part 10: Quickstart (QS1 to QS3; QS2 overlaps O4 and AD1 and adds the --check false pass)


These entries cover places where HEAD (975e0a4) lags the design that the rewritten Quickstart states. They do not repeat docs/README-GAPS.md. The Quickstart sentences on typed replay, call-site renames, the integrity gate, the `passed`-only commit rule and the SQLite store rest on existing entries 4, 5, 12, 13, 46, 57 and V2-5.

QS1. The Containerfile cannot install the pinned MoonBit toolchain.
   Quickstart claim: "The Containerfile builds the same pinned toolchain into a sealed image."
   Code: Containerfile:132-137 downloads `https://cli.moonbitlang.com/binaries/${MOONBIT_TOOLCHAIN}/moonbit-${mb_arch}.tar.gz` with `MOONBIT_TOOLCHAIN=1.0.0-rc1+3c0520448` and unpacks it with `tar -xzf`, then runs `chmod -R a+rX`.
   Evidence (run 2026-11-29 on muninn, outside a container; the image was not built):
     `curl -fsSL https://cli.moonbitlang.com/binaries/1.0.0-rc1+3c0520448/moonbit-linux-aarch64.tar.gz` -> `curl: (22) The requested URL returned error: 403`. The x86_64 URL also returns 403.
     With the `+` encoded as `%2B` the archive downloads (HTTP 200), but every file in `bin/` is mode 0644: `moonc: Permission denied`, exit 126. `chmod a+rX` adds no execute bit to a file that has none.
     The official installer (`https://cli.moonbitlang.com/install/unix.sh`, lines 105-179) encodes `+` as `%2B`, runs `chmod +x` on each binary, downloads `cores/core-<version>.tar.gz` and runs `moon bundle` on it. The Containerfile does none of these.
   The current README text has the same unencoded URL in its "For the pinned build" sentence. The rewrite drops that sentence and installs with `unix.sh | bash -s -- 1.0.0-rc1+3c0520448`, which exits 0 and gives `moonc -v` = `v1.0.0-rc1+3c0520448 (2026-11-26)`.
   Resolution: in the Containerfile, encode the version (`${MOONBIT_TOOLCHAIN//+/%2B}`), run `chmod +x "${MOON_HOME}"/bin/* "${MOON_HOME}"/bin/internal/*`, and fetch and bundle the pinned core, or call `unix.sh` with the version argument. Build the image once and record the result.

QS2. Adapter installers do not wire the MCP server into a target repository.
   Quickstart claim: an installer "wires the Selûne MCP server", and `claude` started in the demo repository "reaches the staged workflow through the MCP tools".
   Evidence: `./adapters/claude-code/install.sh --target "$DEMO"` exits 0 and installs only `CLAUDE.md`, `.claude/settings.json` and `scripts/selune-guard-held-out.sh`. `ls -a "$DEMO"` shows no `.mcp.json`. `--check` exits 0 with `Claude Code adapter check PASSED` although no MCP configuration exists. install.sh:125 only prints that `.mcp.json` is discovered "in Selûne". adapters/claude-code/adapter.json:45-50 declares `mcp_wiring` with `config_path: ".mcp.json"`.
   Every adapter that writes MCP configuration uses the relative path `libs/mcp/bin/agentic-mcp.mjs` (adapters/codex/config.toml:12-13, adapters/grok/config.toml:12, adapters/muse/settings.json:12, adapters/agy/mcp_config.json:6). That path exists only inside a Selûne checkout, so the server cannot start in any other target repository. No `--repo` argument points the server at the target.
   This is a different defect from L7, which covers the default principal role of the stdio server.
   Resolution: have each installer write its MCP configuration with the absolute path of the platform's `agentic-mcp.mjs` and `--repo <target>`, and make `--check` fail when the MCP entry is missing or its script path does not exist.

QS3. `changed_files` omits the regenerated interface file.
   Quickstart text names the changed packages only, so this gap affects the CLI output the reader sees, not a sentence.
   Evidence: for the `normalize_subject` rename, `propose` and `commit` both report `changed_files` = `packages/auth/auth.mbt`, `packages/auth/auth_test.mbt`, `packages/ratelimit/ratelimit.mbt`. `git show --stat HEAD` on the landed revision lists a fourth file, `packages/auth/pkg.generated.mbti` (2 lines changed).
   Resolution: compute `changed_files` from the diff between the base tree and the validated tree, so it matches what lands.

## Part 11: Why build on MoonBit (MB gaps)


1. No snapshot tests. No `.mbt` file calls `inspect(`, `debug_inspect(` or `json_inspect(` in a test (the only hits are the policy engine's own string fixtures). The section names snapshots as a MoonBit feature, not as something this repository uses.
2. No cram tests. The repository has no `moon cram` test files. `moon-cram` ships in the toolchain only.
3. Nothing enforces the proved kernel. Mob and player damage call `@kernel.apply_damage` (`src/entities/entities.mbt`, `src/survival/vitals.mbt`), but no build rule or lint stops a new code path from writing `health` directly. The callers sit in packages without `proof_enabled`, so nothing checks that their arguments meet `proof_require` (0 <= health <= 20, dmg >= 0).
4. Selûne sets no macro policy. MoonBit runs macros in Wasm. Selûne relies on its `bwrap` sandbox and adds no rule of its own for dependency macros.
5. Wasm-GC is shipped, not run. `web/main.js` only sends a HEAD request for `selunecraft_wasm_gc.wasm` to show its size. The game plays from `selunecraft_mbt.mjs` (JS). No build script in the game folder records how the shipped `.wasm` and `.mjs` are produced from `src/web`; the README names `moon build --target wasm-gc --release`.
6. Test count rests on the uncommitted tree. 170 tests pass on js, native and wasm-gc in a copy of the working tree with tracked packages only. The untracked `src/formal_kernels` package adds 8 tests and 22 proved goals. The README's old figure of 68 tests is stale.
7. The old 23.51 ms and 70.08 ms figures have no receipt in the repository (they appear only in README.md and two HTML pages). Measured in RUNS.md: about 29 ms and 60 ms when nothing changed, close to the old figures, and 77 to 107 ms and 216 to 219 ms after a one-function edit.
8. No side-by-side compile run against `cargo`, `go`, `tsc` or `ocamlfind`. The compile-speed row uses the MoonBit team's 2024 benchmark (MoonBit, Cargo, Go only).
9. Developer pool. No source gives a count of MoonBit developers. The section states only the October 2022 start date.
10. Machine-integer proofs. The survival kernel proves 8 of 8 goals under `~/.moon/lib/prelude_proof_machine_int` (RUNS.md R6), but no script, receipt or CI step in the repository runs that prelude.
11. The comparison table's TypeScript "None in tsc" cell and the "None" proof cells for Rust, Go, TypeScript and OCaml, rest on the absence of such a command in each toolchain's documentation, not on a page that says so.
12. The test-weakening detector has no caller found. `libs/policy` `evaluate_edit` flags deleted, skipped and weakened tests, but `rg` finds no call from the validate or commit path outside `libs/policy` itself. The section states what the detector does, not that it gates a commit.

## Part 12: SelûneCraft, repository map and contributing sections


Checked against docs/README-GAPS.md on 2026-11-29. Entries already there are not repeated: gap 13 (libs/cli does not use libs/facts or SQLite), gap 1 (fact store does not use libs/identity), V2-1 (libs/cli does not import libs/cells) and D5 (publish does not fill the OGS projection).

S1. libs/edit, libs/identity, libs/queue and libs/cells do not import libs/facts.
   README claim (MAP diagram): edit, identity, queue and cells sit on the SQLite fact store in libs/facts.
   Code: no moon.pkg under libs/edit, libs/identity, libs/queue or libs/cells names `hoskinson/agentic_facts`; only libs/facts/cmd, libs/export and libs/export/cmd do. libs/cells keeps its own SQLite registry (`<hub>/registry.db`, libs/cells/cmd/db.mbt:377-485).
   Gap 1 covers the other direction (libs/facts does not use libs/identity).
   Resolution: read facts through libs/facts in edit, identity, queue and cells, or move the cell registry tables into the fact store schema.

S2. The SelûneCraft v2 OpenSpec change still names deleted Python tools.
   This contradicts the brief: the P1 is not open. The fix is committed (`git diff HEAD -- requirements.json` is empty).
   The playtest P1-1 itself is closed: requirements.json SC2-015 now runs the MoonBit validator (`tools/mbt`, `moon run --target native . -- validate ...`).
   Code: openspec/changes/selunecraft-v2/design.md:25 says SC2-015 acceptance runs `tools/validate_cue_sheet.py` and `web/smoke_test.py`; tasks.md:63 lists `tools/generate_audio_elevenlabs.py` and `tools/validate_cue_sheet.py`. None of these files exists.
   Resolution: point both lines at games/selunecraft/tools/mbt.

S3. The source architecture diagram names Python files and a mars-site Python verifier.
   Code: design/ARCHITECTURE-INFRASTRUCTURE.md:11-101 shows moon_runner.py, fact_store.py, index_ws.py, edit_engine.py, exporters.py, cells_ctl.py, tools/{lint,sim}.py, verify_mars_site.py and e2e_beta_verify.py, and lists Python 3.14 in the toolchain layer. Gap 86 covers other Python references, not this diagram.
   Resolution: redraw section 1.1 from the moon.pkg imports.

## Part 13: Fork & agent adapters council (AD7 to AD11)

ADAPTERS-v2.md states the design. Each entry below is a place where the code differs from it and that neither docs/README-GAPS.md (Parts 1 to 10, including O4, QS2, L5, L7, V2-1, V2-2 and AD1 to AD6) nor GAPS-AD.md lists. Paths are relative to the repository root. Line numbers are from the working tree on 2026-11-29, which another lane is still editing.

AD7. `init --dry-run` hides the files that the CLI install scripts would write.
   Design: "`--dry-run` prints every file that both would write" (`init` and the install scripts).
   Code: scripts/selune-init.sh:586-596 prints `[would write]` for the shared files, then runs each installer with `--dry-run >/dev/null` and prints only `[would run] adapters/<cli>/install.sh`. The installers' own dry-run lists (for example adapters/muse/install.sh:188) never reach the user, so `CLAUDE.md`, `.claude/settings.json`, `.codex/*`, `.grok/*`, `.muse/*`, `GEMINI.md` and `.agents/plugins/selune/*` are replaced without a preview.
   Resolution: drop the `>/dev/null` and indent the installer output under its `[would run]` line.

AD8. `init --check` does not compare the recorded manifests with the ones it validated.
   Design: "`--check` verifies the generated files and trust settings."
   Code: scripts/selune-init.sh:666-676 checks the schema tag, `trust_boundary_enforced`, the language name and the two trust flags of each recorded library. It never compares the language digest, the library set or the library digests in `.selune/adapter-config.json` with the manifests validated at scripts/selune-init.sh:214-244, so a removed library or an edited digest passes.
   Resolution: compare `language.digest`, the library names and each library digest with the values from the current validation run, and fail on any difference.

AD9. No runtime path reads the library bindings or retrieves library documentation.
   Design: a library manifest pins the documentation an agent reads, and that documentation reaches the agent as advisory context (`pack.knowledge`).
   Code: `selune init` validates library manifests and records them in `.selune/adapter-config.json` (scripts/selune-init.sh:214-244, 426-478, 714). No MoonBit code reads that file (`rg adapter-config.json libs --glob '*.mbt'` finds nothing). The context builder fills its knowledge layer from local Markdown under `docs/` only (libs/cli/cmd/context.mbt:1583-1600). No code fetches a manifest's retrieval channels. V2-2 covers language manifests only.
   Resolution: have `agentic context build` read `.selune/adapter-config.json`, fetch each library's pinned documentation through its declared channel, filter it and place it in `pack.knowledge` with its provenance.

AD10. `init --lang` accepts only a fixed set of languages.
   Design: to add a language, save its manifest under `plugins/language-adapters/`, validate it, and pass its name to `init --lang`.
   Code: scripts/selune-init.sh:158-161 rejects any `--lang` outside `moonbit|rust|typescript|python|go` before it looks for a manifest, so a new manifest that passes `validate-dir` cannot be selected. AD6 covers `--agent` only.
   Resolution: accept any name for which `plugins/language-adapters/<name>.adapter.json` exists and validates.

AD11. Outside a fork, the installers copy Selûne-only rules, and generated files point at paths the target does not have.
   Design: in your own repository the CLIs read the shared rules for your language, and the generated index and adapter config resolve.
   Code: the installers copy checkout files unchanged: adapters/agy/install.sh:362 and 367 copy `GEMINI.md` and `.agents/plugins/selune/rules/AGENTS.md`, adapters/grok/install.sh:276-278 copy the personas and `selune_verify.rhai`, and adapters/claude-code/install.sh:339 copies `CLAUDE.template.md`. These tell agents to run `./bin/selune` (GEMINI.md:7-12, adapters/claude-code/CLAUDE.template.md:7-10, .grok/personas/selune-builder.md:13), which a target repository lacks, and forbid Python in committed code (GEMINI.md:19, .agents/plugins/selune/rules/AGENTS.md:10) even for `--lang python`. The generated `llms.txt` lists `plugins/library-adapters/<name>.adapter.json` (scripts/selune-init.sh:527), and `init` copies no `plugins/` directory into the target.
   Resolution: generate these files from templates keyed by `--lang` and the Selûne root, drop the MoonBit-only rules for other languages, and write absolute or upstream links for manifest references.

## Part 14: Verification status reruns (VER gaps)


All runs are at HEAD `975e0a4` in a full clone. No command in RUNS.md failed unexpectedly. The only nonzero exit is `./bin/selune e2e --inject-failure` (exit 1), which is the intended negative control. The gaps below are claims in the current text that no run or receipt supports, and numbers that changed.

1. **Cells gates: no receipt for the current runner.** The current text claims `16/16` host gates, `312` live Quint conformance states and `14/14` live `bwrap` escape tests. The only receipt, `shards/worktree-cells/SHARD-REPORT.md` (`eb405a6`), records `15/15 PASS` from `python3 libs/cells/runner/verify_gates.py`, which no longer exists. `libs/cells/cmd/gates.mbt` is at `4cec82e` (adds gate 14) and `libs/cells` is at `e4f2cf2`. The `14/14` escape count in `shards/evidence-sandbox/SHARD-REPORT.md` comes from `libs/validate/runner/test_sandbox_escape.py`, also a Python runner. No checked-in file holds `312` conformance states. Status of the current gates: unknown. Action: run `./bin/selune cells verify-gates` on a btrfs host and check in its output as a receipt.

2. **Lean `lake build` job count has no receipt.** "`1293` jobs" appears only in `docs/smt-solvers-study/ULTRAFAST-SMT-SOLVERS-2026.md`. No lake build log is checked in. The proof receipts are the `quint verify --proofs` lines in the two shard reports (`eb405a6`). VER.md drops the job count. Action: check in a `lake build` log for `spec/`.

3. **"18/18 cleared-env PreToolUse hook tests" has no runnable suite.** No script in the repository runs 18 guard cases. `docs/AGENT-CLI-ADAPTERS.md` section 4.1 documents 5 cases. All 5 behave as documented (RUNS.md run 10). The only "18" near this topic is `shards/cli-mcp-plugins/SHARD-REPORT.md` line 34, which is about `libs/cli` tests. Action: add the hook cases as a checked-in test and give it a command.

4. **MARS "10/10 checklist steps with no Python on PATH" is not reproduced.** `./bin/selune mars self-test` prints 12 `[PASS]` lines and no checklist count. No run here removed Python from `PATH`. The `23/23` native test count matches (`libs/mars`, run 2).

5. **"23/23 ElevenLabs MP3 cues decoded" has no command.** `./bin/selune verify-site` reports `assets=23` as HTTP 200 checks of site and play assets. It has no audio decode step. VER.md drops the claim. Action: add a decode check to the verifier or remove the claim.

6. **Benchmark numbers changed from the checked-in report.** A fresh `./bin/selune bench` at `975e0a4` gives arm D and G payloads of 50,938.6 B (report at `eb405a6`: 29,123.3 B), arm E 96,622.6 B (report: 40,274.0 B), and a live G vs A payload delta of +13,035.9 B (report: -8,779.3 B, so the full stack no longer sends fewer bytes than ripgrep). The modeled D vs C decision flips from KEEP to DROP. Precision and recall per arm match. `reports/BENCHMARK-REPORT.md` in the repository is stale. Also, `benchmark/mbt/*` has uncommitted edits in the working tree, so a run there can differ from this run. Action: commit the benchmark code, rerun, and check in the regenerated report.

7. **`./bin/selune bench` rewrites tracked files.** Each run modifies `reports/BENCHMARK-REPORT.md` and `reports/benchmark-results.json` in place, which leaves the tree dirty.

8. **"22 libraries passing across native (plus wasm and js for portable packages)".** `./bin/selune test` runs native only (it adds `--target native`). wasm and js were run here only for `libs/adapter`. The wrapper also adds `--frozen` only when `.mooncakes` and `moon.lock` exist, so the current text's `--frozen` wording does not hold for a fresh clone.

9. **Reproduce command for adapters.** The current text gives `./bin/selune adapter list plugins`, which lists adapters and returns no verdict. VER.md gives the installer `--check` loop, the guard case and the MCP suite instead.

10. **"all pure MoonBit 1.0 RC1" wording.** The Python search shows zero `.py` files. The tree still holds shell wrappers and `.mjs` files (for example `bin/selune`, `libs/mcp/bin/agentic-mcp.mjs`), so "all pure MoonBit" is wider than the search.

11. **DST rerun command not exercised.** VER.md gives `(cd libs/sim && moon run --target native cmd)`, built from the argument defaults in `libs/sim/cmd/main.mbt` (1,000,000 schedules, seed `0x20261128`). It was not run, because a run overwrites `libs/sim/dst-report.json`. Action: add a `./bin/selune` subcommand for it, with an output path flag in the command.

12. **Toolchain drift.** `node --version` on the host is `v26.12.0`. `toolchain.lock` line 34 pins `node = "26.13.1"`. The site verifiers passed on `v26.12.0`.

## Part 15: Quickstart council (QG1 to QG10; renamed from G1 to G10 to avoid clashing with the lineage gaps)

Part 14 entry 1 (cells gates have no receipt) is RESOLVED: the lead ran `./bin/selune cells verify-gates` at 975e0a4 on 2026-11-29. Exit 0, 16 of 16 passed, and test-conformance passed.


These entries cover lags that the seats raised and that neither docs/README-GAPS.md nor GAPS-QS.md lists. Each was checked against both files first. HEAD is 975e0a4. "Working tree" means uncommitted changes in /home/hoskinson/moonbit-agentic-platform.

QG1. No tested install route reaches the bubblewrap pin.
   Quickstart claim: the agent workflow needs bubblewrap 0.13.1, and `doctor --strict-tier 1` passes once it is installed.
   Code: scripts/doctor.sh:330-337 fails the strict check when `bwrap --version` differs from the lock pin. Its fix text is "Align bubblewrap with toolchain.lock pin" with no command. The Containerfile installs `bubblewrap` unpinned from `debian:bookworm-slim` (Containerfile:66-82), whose package seat q2 reports as 0.8.0 (not checked here), so the sealed image would fail the same check. Seats q1 and q2 raised it.
   Resolution: give the doctor a concrete fix per distribution (or a pinned build script), and pin bubblewrap in the Containerfile.

QG2. The strict doctor does not check the `moon` pin, the C compiler or the SQLite library.
   Quickstart claim: the strict check fails when a required Tier 0 or Tier 1 tool is missing, or when `moonc`, Node.js or bubblewrap differs from its pin.
   Code: scripts/doctor.sh:244-248 records `moon` as `ok` on presence and never compares `moon version` with the lock. doctor.sh:352-370 marks the `sqlite3` CLI and the C compiler `optional`, so a missing compiler only warns, and no check probes the `libsqlite3` headers or library. The native test run and the native CLIs need both (bin/selune:252-264; libs/facts/cmd/moon.pkg:10-12 links `facts_stub.c` with `-lsqlite3`). Seats q1 and q2 raised it.
   Resolution: compare `moon version` with its pin under `--strict-tier 0`, make the C compiler required for Tier 1, and probe `sqlite3.h` and `-lsqlite3` with a test compile.

QG3. `context build` labels every dependent and dependency `depth: 1`.
   Quickstart claim: the pack lists the target's dependents. The text names `extract_principal` as direct and `Gateway::handle_balance` as reached through the rate limiter.
   Code: libs/cli/cmd/context.mbt:1393-1394 (HEAD 1224-1225) traverses up to `max_depth` (default 3, libs/cli/cmd/main.mbt:65) and writes `("depth", jint(1))` on every entry at :1429 and :1485 (HEAD :1251, :1298). The recorded pack shows `Gateway::handle_balance` at depth 1 (raw/ctx-build.log:20). Seats q1 and q2 raised it.
   Resolution: carry the hop count from `traverse_graph` into each entry.

QG4. The CLI context pack picks tests by package, not by coverage.
   Quickstart claim: the pack holds "the tests that cover" the target and its dependents.
   Design: libs/context/pack.mbt:1084-1105 keeps a test only when its `covers` set meets the target, its direct dependencies or its direct callers.
   Code: HEAD libs/cli/cmd/context.mbt:1320-1356 keeps every non-held-out test whose package is in the target package set. Seat q1 raised it.
   Resolution: route the CLI pack through libs/context, or apply the `covers` filter in the CLI.

QG5. `mars check` needs Lean 4.35.0 where the design says it does not, so `hello` fails without Lean.
   Quickstart claim: `./bin/selune hello` and `./bin/selune mars check ... --fresh` run with the native compiler, and Tier 2 tools are only for formal proofs.
   Design: docs/MARS.md:121 gives `check FILE --fresh` the native `libs/mars` binary plus `moon`, and reserves Quint for `--exercise` and Lean for `audit`.
   Code: libs/mars/cmd/main.mbt:1480-1502 calls `verify_all_quint_blocks` and `run_lean_and_veil_audit` on every check. `run_lean_and_veil_audit` (HEAD backends.mbt:2575, working tree :2717) runs `lean +leanprover/lean4:v4.35.0` whenever a requirement has a `THE`, `subject` or `WHERE` field, and both `examples/hello-selune/obligations.mars` and the TokenEscrow module have such rows.
   Evidence (HEAD, RUNS.md "Control run"): with Lean unreachable, the doctor reports `[MISS] lean` and `Tier 1=READY`, and `./bin/selune hello` and the TokenEscrow check both exit 1 with `error[verification]: lean unavailable: executable not found`. Quint was reachable in that run, so whether `check` also needs Quint 0.35.0 is untested. Seat q2 raised it.
   Resolution: run Lean elaboration only under `audit` (and Quint only under `--exercise`), as docs/MARS.md states, or move Lean into the Tier 1 prerequisites and update docs/MARS.md, docs/DEVEX-ONBOARDING.md and the Quickstart together.

QG6. The design documents disagree on what Tier 0 covers.
   Quickstart claim: none. v2 no longer states the tiers' scope.
   Design: docs/DEVEX-ONBOARDING.md:22 says Tier 0 alone compiles and tests every core library and MARS 1.0. Its tier diagram (lines 31-38) puts the SQLite fact store in Tier 1.
   Code: `./bin/selune test` and `./bin/selune mars` build `--target native` (bin/selune:252-264, 625-636), and the fact store, cells, export, validate and knowledge packages link `libsqlite3`. Seat q2 raised it.
   Resolution: state in DEVEX-ONBOARDING.md that native tests need a C compiler and `libsqlite3`, or add a Tier 0 test mode that skips native-only packages.

QG7. docs/TRUSTED-BASE.md lists three of the native C files.
   Code: docs/TRUSTED-BASE.md:65-76 lists `proc_stub.c`, `mbt_ts_bridge.c` and `mbcrypto.c`. The tree also links `libs/cli/cmd/cli_stub.c`, `libs/cells/cmd/cells_stub.c`, `libs/export/cmd/export_stub.c`, `libs/facts/cmd/facts_stub.c`, `libs/knowledge/graphify_cmd/sqlite_stub.c` and `libs/validate/cmd/sandbox_stub.c` and `sqlite_stub.c`. README-GAPS L2 names two stubs as trusted code but does not cover the table. Seat q2 raised it.
   Resolution: list every linked C file in the table with its role.

QG8. The Containerfile installs its Tier 1 packages unpinned and omits the Tier 2 stack.
   Code: Containerfile:66-82 installs `bubblewrap`, `clang`, `libsqlite3-dev` and `sqlite3` from Debian without versions, and the image has no Lean, Veil or CVC5. QS1 covers only the MoonBit download. Seat q2 raised it.
   Resolution: pin the packages to the lock, or build the pinned versions, and add the Tier 2 tools or name the image Tier 1.

QG9. `./bin/selune --help` omits `verify-lean` in the working tree.
   Code: the uncommitted bin/selune:903 dispatches `verify-lean`, and `usage()` (bin/selune:126-178) does not list it. HEAD has no such command. Seat q2 raised it.
   Resolution: add `verify-lean` to `usage()` when the command lands.

QG10. Python is still pinned and listed as a Tier 0 requirement.
   Code: toolchain.lock:35 pins `python = "3.14.8"`, scripts/doctor.sh:242 reads it, and docs/DEVEX-ONBOARDING.md:44 lists "Python 3.11+" under the Tier 0 required tools. README-GAPS 86 covers other Python references but not these. Seat q2 raised it.
   Resolution: remove the pin, the doctor read and the onboarding line.

## Part 16: Why build on MoonBit council (MB2 gaps)


1. Cross-package call edges name the wrong caller. `libs/facts/cmd/workspace_indexer.mbt:386-413` sets `from_id` of every cross-package CALLS edge to `pkg_defvers[0]`, the package's first exported definition, not the function that holds the call site. The edge records the call site file, line and column, so the data to fix it is present. docs/README-GAPS.md 40 covers `moon ide` being off the fact path, not this attribution.
2. The C trusted-base table is incomplete. `docs/TRUSTED-BASE.md:73-82` says all native C is in the memory-safety TCB, but its table lists 3 files. The tracked tree holds 11,533 lines of `.c`/`.h` outside games/, including `libs/validate/cmd/sandbox_stub.c`, `libs/cells/cmd/cells_stub.c`, `libs/cli/cmd/cli_stub.c`, `libs/facts/cmd/facts_stub.c`, `schemas/mbt/cmd/sqlite_stub.c` and `libs/validate/cmd/sqlite_stub.c`.
3. The test-weakening detector misses `async test`. `libs/policy/policy_engine.mbt:357` recognizes a test only when the trimmed line starts with `test ` or `test{`. `libs/runtime/async_rt/async_runtime_test.mbt:2,52,88` declare `async test` blocks, which the detector does not see.
4. GAPS-MB 12 is closed only in the uncommitted tree. `libs/cli/cmd/edit_validate.mbt:2744` and `:3030` call `@pol.evaluate_edit` from `agentic validate`; `git show HEAD:libs/cli/cmd/edit_validate.mbt` has no such call. `docs/TRUSTED-BASE.md:53` still says `libs/cli/cmd` does not import `libs/policy`.
5. The ledgerflow conservation property does not check that transfers happen. `beta-app/ledgerflow/packages/ledger/ledger_test.mbt:131-138` discards each `transfer` result with `let _ =`, so a run in which every transfer fails still passes `verify_conservation()`.
6. The SelûneCraft working-tree manifests import untracked packages. The working-tree `src/web/moon.pkg` imports `src/render_math`, `src/atlas`, `src/audio_kernel`, `src/host_kernel`, `src/ui_vm` and the render packages, and `src/render_math` imports `src/formal_kernels`. All of these are untracked (`git status --short src`). The HEAD version of `src/web/moon.pkg` imports none of them, so the browser module that the working tree builds does not exist at HEAD. Supersedes the package split in GAPS-MB 6; the working tree has 184 tests, passing on js, native and wasm-gc (RUNS.md R7).
7. No receipt for the edit timings in the repository. The SelûneCraft check and test times in WHY-v2 come from RUNS.md R7 in scratch, with script `runs/sc2.sh`. No script, receipt or CI step in the repository reproduces them (same class as GAPS-MB 7).

## Part 17: Benchmark harness against the SQLite design (B1 to B3)

B1. The harness still carries a Neo4j arm. `benchmark/mbt/cmd/arms_live.mbt:11` and `:73-74` keep Arm F as a live Neo4j query (`SELUNE_NEO4J_URI`, `neo4j_bolt_available`) that reports `NOT_CONFIGURED` on every run. SQLite with the graph adapter is the primary store, so the arm measures nothing the design uses.
   Resolution: remove Arm F and the Neo4j status fields, or replace it with a graph-adapter traversal arm (`graph_traverse_cte`) against the SQLite fact store.

B2. The benchmark reports a modeled cost next to measured numbers. The "cost per accepted change" and Arm G come from assumed prompt-cache hits, acceptance rates and review behavior, not from a run. The README drops both.
   Resolution: remove the modeled cost and Arm G from `reports/BENCHMARK-REPORT.md`, or move them into a separately labelled sensitivity model.

B3. No benchmark measures an agent landing a change. `./bin/selune bench` stops at retrieval, so nothing measures whether the fact store, packs or replay raise the rate of accepted changes or lower the tokens spent per landed change.
   Resolution: add a live-agent arm that runs the nine LedgerFlow tasks end to end through `agentic propose`, `validate` and `commit`, and records landed changes, tokens and wall time per approach.

## Part 18: MARS site review (MS1 to MS6)

MS1. The direct native build on the MARS site fails on a fresh clone.
   Code: the page runs `(cd libs/mars && moon build --frozen --target native --release --deny-warn cmd)`. libs/mars has no tracked moon.lock and `.mooncakes/` is gitignored (.gitignore:5), so `--frozen` exits 255 ("new modules need to be installed"). bin/selune `ensure_mbt_native_bin` passes `--frozen` only when both exist.
   Resolution: commit `libs/mars/moon.lock` so the frozen build works from a clean checkout.

MS2. The site data is pinned to eb405a6 and the queue example has moved on.
   Code: mars-site/data/mars-data.js:489 and js/mars-audit.js carry `module_sha256` c4bae9… for eb405a6. HEAD's selune_commit_queue/obligations.mars:5 pins identities sha `289e6cdb…` (changed in 105e650), and requirements.json now has 34 statements, so `emit-graph` reports 1 of 34 sources covered. obligations.mars:4 still says "all 18 original statements". The page now labels its excerpts and table as the eb405a6 inputs.
   Resolution: re-emit `data/source/*.graph.json` and `*.audit.json` at HEAD, regenerate mars-data.js, refresh the grammar excerpts, fix the obligations.mars:4 comment, and drop the eb405a6 labels.

MS3. The renamed-copy check catches only Python glue.
   Code: libs/mars/cmd/verify_checklist.mbt:1899-1943 renames the module line and rejects `.py` files. The site says the renamed copy passes "with no project-specific glue scripts".
   Resolution: reject any script file (`.sh`, `.js`, `.mjs`, `.py` and others) in the renamed copy, and re-run VERIFY-REPORT.md after 6a0710c.

MS4. No scan backs "the core specification and compiler contain no project-specific names".
   Code: the claim appears only in mars-next/SUMMARY.md:48. `rg` finds the `hoskinson/agentic_mars` module namespace across libs/mars, `selune_commit_queue` paths in libs/mars/cmd/self_test_fixtures.json:282-283, and a `/mars-next/` fallback path at libs/mars/cmd/backends.mbt:2184.
   Resolution: rename the namespace and fixture paths, and commit a scan step (in verify-checklist) with a receipt.

MS5. `./bin/selune docs` serves only `site/`.
   Code: bin/selune:778-826 fixes the root to `site/`. To view mars-site/ locally, a reader first rsyncs it to site/mars-3d/ (the site README now says so).
   Resolution: add a directory argument to `docs`, or a `./bin/selune mars-site serve` command.

MS6. The README edit timing disagrees with the committed receipt.
   Code: README.md "Check and test time after an edit" says `moon check` after a one-function edit takes about 0.2 s on SelûneCraft. reports/moon-incremental-receipt.json (scripts/measure-moon-incremental.sh, 2026-11-29) records a median of 114 ms, and its JS warm test median is 30.9 s against the README's 4.4 s Wasm-GC suite. The MARS site cites the receipt.
   Resolution: quote the receipt in the README, or add the Wasm-GC test run to the receipt script so both numbers have a source.

MS7. The NoCustomAxioms policy never reaches Veil proof files.
   Code: libs/mars/src/emit/lean_emit.mbt:571-590 lowers `THE MODULE SHALL NOT DECLARE axioms` only onto `lean`-import modules, so spec/SELUNE.mars, whose proofs are Veil-only, emits `#mars_no_axioms_in []`. libs/mars/cmd/backends.mbt:2581 applies per-row trust budgets to Veil audits but skips the declaration scan. Two seats raised it.
   Resolution: emit the declaration scan for the Veil proof modules a policy governs.

MS8. The auditor's first import loads proof-module extensions.
   Code: libs/mars/lean/MarsAudit.lean:287 calls `importModules` on the expected module without `loadExts := false`, so extensions load in ordinary mode before the isolated import that follows. The MARS site describes the audit as importing compiled modules with `loadExts := false`.
   Resolution: pass `loadExts := false` on every `importModules` call in MarsAudit.lean.

MS9. `./bin/selune docs` serves `.woff2` fonts with the wrong type.
   Code: the MIME map in `cmd_docs` (bin/selune:803-824) has no `.woff2` entry, so mars-3d/vendor/fonts/*.woff2 go out as application/octet-stream.
   Resolution: map `.woff2` to `font/woff2`.

MS10. README facts that the MARS site review contradicted.
   Code: README.md "What a developer weighs" compares "nearly 36,000 packages" on Mooncakes with crates on crates.io. docs/TOOLCHAIN-FACTS.md:50-55 counts about 4,100 published modules, the unit that matches a crate. README.md "Tests and proofs in the same language" says "You install Why3 and one solver", but TOOLCHAIN-FACTS.md:238-239 says Why3 1.7.2 ships inside ~/.moon and only a solver is external. README.md says a missing match case makes `moon check` stop with error 0011; two seats cite advanced-moonbit-build.md:88-95, where `partial_match` is a warning that becomes fatal under `--deny-warn`.
   Resolution: verify each against moon 1.0 RC1 and correct the README; the MARS site now uses the solver-only, warning-under-deny-warn and no-count wording.

## Part 19: Silverfire v0.3.0 README (SF1 to SF2)

SF1. `./bin/selune warden gate` fails on the v0.3.0 tree.
   Code: README.md "Run the release gates" lists `warden gate` beside the other release gates. On the 2026-12-01 working tree, `./bin/selune warden tick --json` reports 9 high findings: WD-PY-001 (five tracked .py files under games/selunecraft/audit/sfx-round2/ and games/selunecraft/tests/live_harness/), WD-ATTR-002 (55 files, first libs/validate/cmd/test_escape.mbt:291), WD-MARS-003 under its old ledger-wide rule (no `drop` rows in spec/SELUNE.mars, libs/ramdisk/obligations.mars, libs/jenevelle/obligations.mars, libs/jenevelle/obligations_v2.mars, games/selunecraft/obligations.mars and examples/hello-selune/obligations.mars) and WD-DRIFT-001 (libs/crypto_field/mont.mbt mtime newer than proofs/crypto/ecdsa_kernels.mbt; the file content matches HEAD, so the finding comes from mtime alone).
   Resolution: port or ignore the .py files, scrub the attribution tokens, add a `drop` for each `WHERE` premise of each `stubbed` row in those ledgers (since commit 9654804, WD-MARS-003 fires only for a `stubbed` row whose `WHERE` premises lack drops; a ledger with no `drop` lines passes when no `stubbed` row has a `WHERE` premise), and compare proof drift by content hash instead of mtime.

SF2. Two generated interfaces are stale.
   Code: WD-MBTI-001 reports libs/mcp/cmd/server/handlers.mbt and libs/mcp/cmd/test_stateless/main.mbt newer than their pkg.generated.mbti.
   Resolution: run `moon info` in both packages.
