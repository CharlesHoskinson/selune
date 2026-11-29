# Security Policy

## Reporting a Vulnerability

If you discover a security vulnerability in Selûne (including sandbox escapes in `libs/validate`, privilege boundary bugs in `libs/cells`, authentication or authorization bypasses in `libs/mcp`, or secret redaction leaks in `libs/context`), please report it privately through [GitHub Security Advisories](https://github.com/CharlesHoskinson/selune/security/advisories/new) instead of opening a public issue.

Please include:

- The affected package or script path
- Steps or a minimal reproduction fixture
- Expected versus observed security boundary behavior
- Your environment (OS, kernel version, `bwrap` version, and MoonBit/Node versions)

## Security Boundaries

Selûne separates trusted platform control paths from untrusted agent execution:

- `libs/validate`: Runs untrusted builds and tests inside network-disabled Linux `bwrap` namespaces with declared process and memory limits. Missing limit enforcement fails closed (`tool-error`).
- `libs/cells`: Isolates each worker in a locked detached worktree with a private `GIT_OBJECT_DIRECTORY` and read-only shared object alternate. Supervisor publication rechecks frozen member commit SHAs before compare-and-swap landing, and incomplete cgroup observations fail closed as `unknown`.
- `libs/mcp`: Enforces HTTP `Origin` validation, canonicalized repository-root allowlists, full JSON Schema argument validation, and per-principal `read_only` versus `publisher` bearer-token authorization (`--auth-policy` / `MCP_AUTH_POLICY`).
- `libs/context` and `libs/policy`: Redact credentials, fence untrusted prompt channels, authenticate context expansion payloads against their SHA-256 digest, and guard immutable `held_out_tests/`.
- Optional layers (`llm-wiki/`, `libs/knowledge/`, Graphify/Neo4j exports) stay outside the commit path and fail open when absent.
