# Bootstrap Ready Report Form

Print one compact report at the end of `bootstrap` (at most 16 lines plus artifact paths). Fill every field from command output observed in this run. Use only the 10-word evidence vocabulary: `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`. Never report an unrun check or unmounted ramdisk as `passed`.

```text
BOOTSTRAP <READY|DEGRADED|BLOCKED> run=<run-id> target=<path> resumed=<yes|no>
skills:     loaded=<tokenoptimizer,moonbit,coordinator,warden[,dbos,spec]>
disk:       <word>  root=<avail>G (STOP=50G, flag=<absent|present>) work=/mnt/d (<avail>T, <fstype>)
scratch:    <word>  dir=<path> tier=<ramdisk|tmp-fallback> boot_id=<short-id>
toolchain:  <word>  moonc=<ver> moon=<ver> vendor=<word> doctor_t1=<word> tokopt=<word>
tier2:      <word>  available=<list> missing=<list>
ramdisk:    <word>  state=<mounted|plan-only|mismatch> size_gib=16 mount=/mnt/ai-scratch registry=<match|stale|absent>
databases:  <word>  active=<n>/<m> (<ws>, hydrated=<yes|no>, cutover=<none|v030>) optional_ok=<n> optional_unknown=<n> dbos=<n>/3 (svc=<state>) registry=<word>
lease:      <word>  session=<sid|none> budget=8192
warden:     <word>  tick0=<path> critical=<n> high=<n> timer=<unit|skipped>
cells:      <word>  provisioned=<n>/<asked> max_cells=<n> hot_workers=<n> canary=<word> dispatch=hold
manual:     gameplan+write_paths, coordinator lint, fleet_live_check, staggered worker dispatch
cell-list:  <path to $RUN/cells-summary.tsv>
receipts:   <path to $RUN/bootstrap-state.json or "none (ephemeral probe cleaned)">
owner-act:  <exact command if OWNER_ACTION_REQUIRED, else none>
teardown:   <script path> --run <$RUN> --apply
next:       bootstrap <target> "<goal>" (or active wave status)
```

For full per-cell audit tables (written to `$RUN/cells-summary.tsv`, never dumped inline when all cells are healthy):

```text
cell_id	worktree_path	base_sha	write_paths	cap_mib	cpu_pct	canary_verdict	worker_state
```

The field `worker_state` (`idle`, `assigned`, `parked`, `recovering`) describes scheduling state and never replaces an evidence word.
