# `llm-wiki/tools/mbt` (Pure MoonBit 1.0 RC1 Wiki & SIM CLI)

Standalone MoonBit 1.0 RC1 module replacing the former Python scripts (`lint.py`, `sim.py`, `sim_collectors/selune_metrics.py`).

## Binary & Wrapper Paths

- Native release binary: `llm-wiki/tools/mbt/_build/native/release/build/cmd/cmd.exe`
- Thin POSIX wrapper (builds on first use if needed): `llm-wiki/tools/wiki-tool`

## Build, Test, and Prove

```sh
cd llm-wiki/tools/mbt
moon build --target native --release --deny-warn
moon test --deny-warn --target native
moon test --deny-warn --target wasm -p hoskinson/selune_wiki_tool/proofs
moon test --deny-warn --target wasm -p hoskinson/selune_wiki_tool/src/core
moon test --deny-warn --target js -p hoskinson/selune_wiki_tool/proofs
moon test --deny-warn --target js -p hoskinson/selune_wiki_tool/src/core
moon prove proofs
```

## CLI Subcommands

- `lint [--root <wiki_dir>] [--write-index] [--json]`
- `index [--root <wiki_dir>] [--rebuild|--write-index]`
- `status [--root <wiki_dir>] [--json]`
- `query <term...> [--root <wiki_dir>] [--max-hits N] [--json]`
- `log [--tail N] [--root <wiki_dir>] [--json]`
- `sim lint [--root <wiki_dir>] [--max-days N] [--json]`
- `sim collect [--root <wiki_dir>] [--metric <name>] [--since ISO] [--until ISO] [--json]`
- `sim show [<id>] [--root <wiki_dir>] [--json]`
- `sim list [--root <wiki_dir>] [--json]`
- `sim status [--root <wiki_dir>] [--json]`
- `sim index [--root <wiki_dir>]`
- `sim new|attempt|deploy|observe|observe-due|merge|audit`
