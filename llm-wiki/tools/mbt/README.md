# `llm-wiki/tools/mbt`: pure MoonBit 1.0 RC1 wiki and SIM memory CLI

This is a standalone pure-MoonBit 1.0 RC1 module providing structural wiki lint, deterministic query, and windowed SIM memory tracking with kernel contracts proved by `moon prove` (11 Z3 goals in `proofs/kernel.mbt`; parsing, timestamp checks, append-only git checks, and collectors are verified by tests and lint). Note: "SIM memory" (`llm-wiki/sim/`) is distinct from `libs/sim` DST (deterministic simulation testing).

## Binary and wrapper paths

- Native release binary: `llm-wiki/tools/mbt/_build/native/release/build/cmd/cmd.exe`
- Thin POSIX wrapper (builds on first use if needed): `llm-wiki/tools/wiki-tool`

## Build, test and prove

```sh
cd llm-wiki/tools/mbt
moon build --target native --release --deny-warn
moon test --deny-warn --target native
moon test --deny-warn --target wasm -p hoskinson/selune_wiki_tool/proofs
moon test --deny-warn --target wasm -p hoskinson/selune_wiki_tool/src/core
moon test --deny-warn --target js -p hoskinson/selune_wiki_tool/proofs
moon test --deny-warn --target js -p hoskinson/selune_wiki_tool/src/core
moon prove --deny-warn proofs
```

## CLI subcommands

- `lint [--root <wiki_dir>] [--write-index] [--json]` (enforces zero failures and zero orphans, gates on `@proofs.frontmatter_missing_count` and `@proofs.index_coverage_ok`, verifies `raw/SOURCES.tsv` pinned `sha256` digests for drift via `stale_sources`, checks strict monotonic and Git `HEAD` append-only `wiki/log.md`, and checks claim-date/supersession consistency via `superseded_claims`)
- `index [--root <wiki_dir>] [--rebuild|--write-index]`
- `status [--root <wiki_dir>] [--json]`
- `query <term...> [--root <wiki_dir>] [--max-hits N] [--json]`
- `log [--tail N] [--root <wiki_dir>] [--json]`
- `sim lint [--root <wiki_dir>] [--max-days N] [--json]` (enforces Git `HEAD` append-only `observed:`/`recheck:` history, hard-fails inflated streaks, missing `src` paths, `src` files missing cited metrics, future timestamps, observations preceding `recorded`, post-close audit filings, stale deploy evidence, overdue recheck windows, and `held_out_tests/` references; counts backfilled observations separately)
- `sim collect [--root <wiki_dir>] [--metric <name>] [--since ISO] [--until ISO] [--save [PATH]] [--json]` (window-scoped git snapshot / live collector execution including bounded Veil BFS, full-repo manifest DSL scan, dynamic `toolchain.lock` + live `libs/` drift scan, and WCAG pair audit)
- `sim show [--all] [<id>] [--root <wiki_dir>] [--json]` (full untruncated SIM memory read)
- `sim prompt-pack [--root <wiki_dir>] [--json]` (untruncated SIM memory bundle for proposer/selector agent system prompts)
- `sim list [--root <wiki_dir>] [--json]`
- `sim status [--root <wiki_dir>] [--json]`
- `sim index [--root <wiki_dir>]`
- `sim new|attempt|deploy|observe|recheck|observe-due|merge|audit`
