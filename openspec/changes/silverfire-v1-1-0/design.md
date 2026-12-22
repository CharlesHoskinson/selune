## Context

The tracked module manifests define the local dependency graph. An untracked directory can satisfy a local build without being available to someone checking the approved revision.

## Decisions

Resolve each import using the approved tree. Visit each local module once and check its declared name and version. Before building, compare the required paths with the checked-out files. Refuse missing or conflicting modules and report the import and path. Record the ordered members, their tree identities and the exact workspace bytes. Include all member identities in the cache key.

Keep release evidence outside the candidate tree. Each job records its command, source tree, exit status and output digest. A previously successful run cannot establish a pass for a changed tree. An interrupted run must retain its failure record and identify the successful retry separately.

## Risks and rollback

A native executable may embed absolute paths. Recreate the documented build paths in isolation before comparing executable digests. Preserve the previous release and its evidence until the owner approves a replacement. If replay fails, leave the current release in place.
