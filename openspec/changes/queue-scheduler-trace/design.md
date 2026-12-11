# Scheduler trace validation

Observe the library’s speculative wave driver as it evaluates, publishes and bisects. Start in the three-candidate Quint domain, record setup from initialization, and compare the entire modeled state after each completed event. The finite pilot queues two disjoint candidates in an isolated Git repository. The Git adapter merges immutable candidate commits and runs MoonBit on the combined tree. In the bisection case the candidates compile alone and declare a duplicate function when combined. Record the compiler result as an action input. A failure outside this domain ends capture.

Check the generic step relation and then the named action with its recorded inputs. Constrain the whole path from initialization. Identify a failed prefix only after the backend exhausts its reachable states. Surface backend errors separately. The differential adapter independently replays only the recorded inputs. A skipped publication must change the observed queue. The receipt gives empirical evidence for the captured executions. The three implementation requirements stay open pending proof.

## Run the checker

From the Selûne root, capture a new wave into an empty directory. The Git fixture uses two candidate commits and advances only its own temporary master ref. The top-level ITF metadata records the base, candidate revisions, published head and the MoonBit tool version and digest of the moon and moonc executables. Every state includes all model variables. The queue abstraction uses numerical IDs for candidates and definitions, a logical clock, and the supplied propose-time contract values.

```sh
capture=$(mktemp -d)
./bin/selune sim capture-wave clean > "$capture/clean.itf.json"
./bin/selune sim capture-wave bisect > "$capture/bisect.itf.json"
runner="$PWD/libs/sim/_build/native/release/build/hoskinson/agentic_sim/scheduler_trace/scheduler_trace.exe"
./bin/selune mars check openspec/changes/queue-scheduler-trace/obligations.mars --fresh --exercise \
  --adapter "scheduler=$runner" --trace-dir "SchedulerReplay=$capture" --json
```

The checker reports the SHA-256 of each trace, the observed queue contents and the first divergence of the skipped-publication control. The adapter sees only the action labels and arguments. A checker or compiler incident ends the run. The checker reports an incompatible prefix only when Veil explicitly reports that the corresponding observation is unreachable.

Run `bash openspec/changes/queue-scheduler-trace/check.sh all` to compare fresh captures with the checked-in executions, replay them, and check the first failing event of a contradictory capture. The concrete model's candidate, definition, lease and depth bounds delimit the supported domain. The evidence covers execution of the queue library and its real Git and compiler adapters in these repositories.

DrWatt stages only the change directory. Set `SELUNE_ROOT` to the absolute Selûne checkout for its compiler, scheduler and pinned model when running `drwatt --root openspec/changes/queue-scheduler-trace verify`. The acceptance script compares the staged manifest, ledger, inventory and oracle files to that checkout before invoking MARS.
