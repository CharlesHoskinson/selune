# Step traces for `selune sim dst-one`

A step trace records what the commit queue simulator did at each step of one schedule. Compare a replay with a saved trace to see the first step and field that changed. The older summary report can stay identical when the steps differ.

## Commands

Save one schedule:

```sh
selune sim dst-one --schedule-seed 7136346090177712185 --mutant allow-cancelled-publish --record run.json
```

Replay the saved seed and settings, and compare:

```sh
selune sim dst-one --compare run.json
```

`selune sim dst N --record FILE` and `selune sim dst-mutant N --record FILE` save the first schedule that fails. If none fails, they write no file.

`--compare` takes the seed, the fault profile, the `--mutant` setting and the liveness settings from the file. A `--schedule-seed` or `--mutant` that disagrees with the file is an error. Add `--record NEW` to save the replay as a new trace.

| Exit code | Meaning |
|---|---|
| 0 | Complete match |
| 1 | A step or the run summary differs |
| 2 | No difference in the compared parts, but some parts are unknown |

An unreadable or invalid file, or a wrong option, stops the command with an error and no `RESULT` line.

## Output

```text
Selune revision: <commit> (unchanged)
First difference: Step 20 · OpValidate(2) · outcome
  Expected: [skipped: cand:2 is Cancelled, not Proposed]
  Observed: [validate_candidate(cand:2) returned CandidateCancelled("cand:2")]
Compared: steps 1 to 19
RESULT: different
```

Expected is the saved value. Observed is the replay. The revision line comes first and shows whether the Selune commit changed. `-dirty` marks uncommitted changes. The revision is `unknown` if `git` gives no answer.

## Trace format

The schema is `selune-dst-trace/1`. The file holds the revision, the seed, the settings, the steps, and the same run summary as the older report. Each step has these fields, and a comparison checks them in this order:

| Field | Content |
|---|---|
| `step`, `phase` | Step number, and `schedule` or `quiescence` |
| `pending`, `chosen_index` | Ordered pending operations before the choice, with duplicates, and the chosen index |
| `operation` | The operation and its arguments |
| `outcome` | Each queue call and its result, or why the simulator made no call |
| `services` | Cache hits and misses, fresh service calls, and publish results |
| `time_ms` | Simulated time after the step |
| `candidates` | Status and active evidence IDs of each candidate |
| `evidence_ledger_size`, `accepted_commits` | Counts after the step |

In the quiescence phase the simulator drives unfinished candidates itself. These steps have an empty pending list and index -1.

A trace holds at most 4,096 steps. A longer run is marked `truncated`.

## Older and incomplete files

`--compare` also reads `dst-one` and `dst-mutant` summary reports. It compares the summary, lists the missing parts as unknown, and never reports a complete match. The same rule applies to a truncated trace and to a trace with missing fields. A `dst` campaign report does not describe one schedule, so it is refused.

## For maintainers

`run_dst_schedule` calls the queue through `TracedQueue`, which records each call and result. Add new queue calls through it. Use `queue.raw` only to read state. Recording draws no random numbers and does not move simulated time, and `schedule_checksum` is unchanged.
