# Function reservations in coordinator gameplans

A `selune-coordinator-gameplan/2` plan lets two tasks change different functions in the same file at the same time. The `/1` schema and its path rules do not change.

## When to use it

Use a `/2` plan only if the host can restrict each worker's writes to the function bodies that the worker reserved. The coordinator does not enforce this. It records who may write, and it reports conflicts.

`function_reservations.host_enforced` is the host's statement that it has this control. If the field is false or absent, the scheduler ignores all declarations and uses the path rules.

## The added field

A `/2` plan is a `/1` plan with a different `schema` value and one more field:

```json
"function_reservations": {
  "host_enforced": true,
  "revision": "rev:a",
  "declarations": [
    {
      "task_id": "T1",
      "revision": "rev:a",
      "complete": true,
      "body_only": true,
      "reads": [],
      "edits": [
        { "logical_id": "def:shop/fn/format_address#1", "file": "orders.mbt" }
      ]
    }
  ],
  "grants": []
}
```

The full shape is in `libs/coordinator/schema/gameplan.v2.schema.json`. The native parser refuses missing and unknown fields. A `/1` reader refuses a `/2` plan, so it cannot ignore a reservation.

## When the scheduler uses a declaration

All of these conditions must be true:

- The host enforces reservations.
- The task has exactly one declaration, resolved at the plan's `revision`.
- `complete` is true: the lists name every function that the task reads or edits.
- `body_only` is true: the task changes no signature, moves no code and writes no generated file.
- Each function has a full logical ID, `def:<package>/<fn|method>/<name>#<n>`, and one file.
- Each edit is inside the task's `write_paths`, and each write path has at least one declared edit.

If a condition is false, the task keeps the path rules. The backfill output lists the task and the reason in `path_fallbacks`.

## Access rules

| Held | Requested read | Requested edit | Requested path |
|---|---|---|---|
| Read of the function | allowed | waits | waits |
| Edit of the function | waits | waits | waits |
| Path that covers the file | waits | waits | waits |

The backfill output lists each blocked task in `waiting`, with the function, the requested access, the held access, and the worker and task that hold it.

## Release

`schedule_backfill_v2` adds a grant when it assigns a task. Only the host removes a grant, after the worker can no longer write. Until then the grant blocks other tasks, and that worker gets no new task.

## Checks

`selune coordinator lint`, `status`, `backfill` and `audit` accept both schemas. For a `/2` plan, `WD-COORD-004` also reports conflicting grants, grants without host enforcement, grants that differ from the running task's declaration, and grants that overlap a path claim or a frozen path.

## Limits

- The coordinator does not check that a logical ID exists in the named file. The host must resolve IDs.
- The Warden reads both versions. The coordinator skill requires native lint for version 2.
- `libs/coordinator/spec/function_reservations.qnt` models the access rules for three workers and three functions in one file. Simulation found no violation. This is not a proof, and no MARS obligation refers to the model.
