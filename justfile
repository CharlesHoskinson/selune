# Selûne — Unified Developer Entry Point (justfile)
# Delegates to ./bin/selune as the single source of truth.

set shell := ["bash", "-euo", "pipefail", "-c"]

selune := "./bin/selune"

# Show available recipes
[private]
default: help

# Show all Selûne recipes and CLI help
help:
    @just --list --unsorted

# --- Getting Started & Environment ---

# Probe Tier 0/1/2 tools, toolchain.lock & vendor checkouts
[group('getting-started')]
doctor *args:
    {{selune}} doctor {{args}}

# Emit machine-readable JSON diagnostics from scripts/doctor.sh
[group('getting-started')]
doctor-json:
    {{selune}} doctor --json

# Fetch or verify pinned third-party syntax vendor repos (pass --verify-only)
[group('getting-started')]
setup-vendor *args:
    {{selune}} setup-vendor {{args}}

# Verify pinned vendor repos without modifying disk or network
[group('getting-started')]
verify-vendor:
    {{selune}} setup-vendor --verify-only

# Run the 60-second starter project (examples/hello-selune)
[group('getting-started')]
hello:
    {{selune}} hello

# --- Testing & Formal Verification ---

# Run `moon test --frozen --deny-warn` on one lib or all libs/
[group('verification')]
test *args:
    {{selune}} test {{args}}

# Run `moon prove` on queue/proofs, ledgerflow/kernel, or a target package
[group('verification')]
prove *args:
    {{selune}} prove {{args}}

# Run pure-MoonBit end-to-end beta verification suite (benchmark/mbt)
[group('verification')]
e2e *args:
    {{selune}} e2e {{args}}

# Run pure-MoonBit 810-trial paired A-G benchmark (benchmark/mbt)
[group('verification')]
bench *args:
    {{selune}} bench {{args}}

# Verify site/ in headless Chromium via pure-MoonBit JS verifier (site/verify_mbt)
[group('verification')]
verify-site *args:
    {{selune}} verify-site {{args}}

# Verify mars-site/ WebGL2 Orrery via pure-MoonBit JS verifier (mars-site/verify_mbt)
[group('verification')]
verify-mars-site *args:
    {{selune}} verify-mars-site {{args}}

# Bootstrap fork/repo agent & adapter config (scripts/selune-init.sh)
[group('getting-started')]
init *args:
    {{selune}} init {{args}}

# Validate/list/resolve Language & Library adapters (pure MoonBit libs/adapter)
[group('tools')]
adapter *args:
    {{selune}} adapter {{args}}

# --- Platform & Agent Tools ---

# Invoke the `agentic` semantic CLI (libs/cli/bin/agentic)
[group('tools')]
agentic *args:
    {{selune}} agentic {{args}}

# Invoke the stateless MCP 2026-07-28 server (libs/mcp)
[group('tools')]
mcp *args:
    {{selune}} mcp {{args}}

# Invoke pure-MoonBit worktree cells controller (libs/cells/cmd)
[group('tools')]
cells *args:
    {{selune}} cells {{args}}

# Invoke native MoonBit MARS 1.0 compiler (libs/mars)
[group('tools')]
mars *args:
    {{selune}} mars {{args}}

# Run pure MoonBit MARS 1.0 self-test suite
[group('tools')]
mars-self-test *args:
    {{selune}} mars self-test {{args}}

# Run pure MoonBit 10-step MARS 1.0 checklist verifier
[group('tools')]
mars-verify-checklist *args:
    {{selune}} mars verify-checklist {{args}}

# Build native MoonBit release binary for libs/mars
[group('tools')]
build-mars:
    PATH="${MOON_HOME:-$HOME/.moon}/bin:$PATH" bash -euo pipefail -c 'cd libs/mars && moon build --frozen --target native --release --deny-warn cmd'

# --- Knowledge Base (llm-wiki & SIM) ---

# Invoke llm-wiki helper (status|lint|index|query|log|sim)
[group('knowledge')]
wiki *args:
    {{selune}} wiki {{args}}

# Lint llm-wiki/ knowledge base & Self-Improvement Memory (read-only)
[group('knowledge')]
wiki-lint *args:
    {{selune}} wiki lint {{args}}

# Rebuild llm-wiki/wiki/index.md and run structural lint
[group('knowledge')]
wiki-index:
    {{selune}} wiki index --rebuild

# Display SIM.md summary and run Self-Improvement Memory lint
[group('knowledge')]
wiki-sim *args:
    {{selune}} wiki sim {{args}}

# --- Documentation & Interactive Demos ---

# Serve documentation site locally (default: 127.0.0.1:8780)
[group('demos')]
docs port="8780":
    {{selune}} docs {{port}}

# Launch SelûneCraft WebGL2 voxel sandbox (default: 127.0.0.1:8765)
[group('demos')]
play port="8765":
    {{selune}} play {{port}}
