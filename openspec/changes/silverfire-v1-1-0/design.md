## Context

The tracked module manifests define the local dependency graph. An untracked directory can satisfy a local build without being available to someone checking the approved revision.

## Decisions

Resolve each import using the approved tree. Visit each local module once and check its declared name and version. Before building, compare the required paths with the checked-out files. Refuse missing or conflicting modules and report the import and path. Record the ordered members, their tree identities and the exact workspace bytes. Include all member identities in the cache key.

Keep release evidence outside the candidate tree. Each job records its command, source tree, exit status and output digest. A previously successful run cannot establish a pass for a changed tree. An interrupted run must retain its failure record and identify the successful retry separately.

## Risks and rollback

A native executable may embed absolute paths. Recreate the documented build paths in isolation before comparing executable digests. Preserve the previous release and its evidence until the owner approves a replacement. If replay fails, leave the current release in place.

## How to qualify a recovered checkout

Start with the approved commit and tree from the release record. Compare the tracked files before running any build. The earlier source-check.mjs procedure compared checkout bytes and modes. Repeat that comparison on the new tree and reject an untracked workspace member even when it compiles locally. A mismatched module identity must produce T17_WORKSPACE_CLOSURE_MODULE_MISMATCH before the compiler starts.

Use independent rebuild paths for the installed-tool record and its replay. The paths inside the build sandbox must agree with the locked compiler environment. Record the actual source and workspace digests for each build. When testing the cache route described in cache-route.sh, change a transitive input and confirm a cache miss. A shared cache hit cannot serve as an independent rebuild.

Archive the coordinator snapshot and the resulting Warden decision under run/live/retained/ by tree. If WD-COORD-DISK or WD-COORD-RAM fires, stop admission and retain that decision. Recheck the resource limits before starting a new run.

Commit the browser receipts before running Quint. Follow the review-quint.mjs checks on the new receipt, including the source revision, governed paths and metrics digest. Only the receipt and corresponding metrics lock may change in the following commit. The historical scripts named here describe the earlier review process. Their previous results do not qualify a new checkout.
