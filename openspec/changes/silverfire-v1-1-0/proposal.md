## Why

An isolated Warden build omitted libs/toolchain when the coordinator imported it. A hand-maintained workspace can diverge from the revision being reviewed. Approval also needs a way to distinguish historical results from tests of the candidate.

## What Changes

- Derive each tool workspace from the approved Git tree and reject incomplete dependencies before invoking MoonBit.
- Include the dependency closure in cache keys and retain the generated workspace with the build receipt.
- Require fresh live checks, independent review and replay for each release candidate.

## Impact

The provisional verifier and release runner must record the exact revision under test. Maintainers need MoonBit RC2 and the locked tools. This change grants no additional proof credit.
