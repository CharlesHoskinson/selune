# Primary Source: GitHub `cryspen/hax`

- **URL:** https://github.com/cryspen/hax
- **Retrieved via:** `gh api` (GitHub REST API)

## Repository Metadata
```json
{"default_branch":"main","description":"A Rust verification tool","full_name":"pereq-dev/hax","html_url":"https://github.com/pereq-dev/hax","language":"Rust","license":"Apache-2.0","pushed_at":"2026-11-26T15:56:55Z","stargazers_count":516,"topics":["formal-verification","rust"]}
```

## Latest Releases & Binary Assets (Architecture Check)
```json
[{"assets":[{"name":"cargo-hax-aarch64-apple-darwin.tar.zst","size":4473458},{"name":"cargo-hax-aarch64-unknown-linux-gnu.tar.zst","size":4871727},{"name":"cargo-hax-x86_64-unknown-linux-gnu.tar.zst","size":4865432}],"name":"cargo-hax-v0.5.0","prerelease":false,"published_at":"2026-11-09T15:57:25Z","tag_name":"cargo-hax-v0.5.0"},{"assets":[{"name":"cargo-hax-aarch64-apple-darwin.tar.zst","size":4481874},{"name":"cargo-hax-aarch64-unknown-linux-gnu.tar.zst","size":4879501},{"name":"cargo-hax-x86_64-unknown-linux-gnu.tar.zst","size":4862766}],"name":"cargo-hax-v0.4.3-rc.1","prerelease":true,"published_at":"2026-11-09T10:01:25Z","tag_name":"cargo-hax-v0.4.3-rc.1"},{"assets":[{"name":"cargo-hax-aarch64-apple-darwin.tar.zst","size":4457811},{"name":"cargo-hax-aarch64-unknown-linux-gnu.tar.zst","size":4878397},{"name":"cargo-hax-x86_64-unknown-linux-gnu.tar.zst","size":4855827}],"name":"cargo-hax-v0.4.2","prerelease":false,"published_at":"2026-10-01T08:48:52Z","tag_name":"cargo-hax-v0.4.2"}]
```

## Latest Tags
```json
[{"name":"test-release","sha":"f7d88de73db3361288ffda576fbf44375d3e9487"},{"name":"hax-types-v0.5.0","sha":"a045d15a3bf43fe05096146f488668b521a4ae44"},{"name":"hax-types-v0.4.3-rc.1","sha":"9838108e27f8fe346fd7caf763c4fdb1cfcd3620"},{"name":"hax-types-v0.4.2","sha":"5ccf89dd2e996c9f88f2267eaa2a64739c4ca41a"},{"name":"hax-types-v0.4.1","sha":"8d6a41802f32918fe7ebbaad0dfc86937ba3011d"}]
```

## Upstream README Excerpt (first 180 lines)

<p align="center">
  <img src="logo.svg"/>
</p>

<p align="center">
  <a href="https://hacspec.zulipchat.com/"><img src="https://img.shields.io/badge/Zulip-50ADFF?logo=Zulip&logoColor=white" alt="Zulip"></a>
  <a href="https://hax-playground.cryspen.com"><img src="https://img.shields.io/badge/try-Playground-1f6feb" alt="Playground"></a>
  <a href="https://hax.cryspen.com"><img src="https://img.shields.io/badge/docs-Website-brightgreen" alt="Website"></a>
  <a href="https://hax.cryspen.com/blog"><img src="https://img.shields.io/badge/Blog-9b59b6" alt="Blog"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-Apache--2.0-blue.svg" alt="License: Apache-2.0"></a>
</p>

# hax

hax is a tool for high assurance translations of a large subset of
Rust into formal languages such as [Lean](https://lean-lang.org/),
[F\*](https://www.fstar-lang.org/) or [Rocq](https://rocq-prover.org/).

<p align="center">
    <a href="https://hax-playground.cryspen.com/#fstar+tc/latest-main/gist=5252f86237adbca7fdeb7a8fea0b1648">
    Try out hax online now!
    </a>
</p>

### Supported Backends

<table align="center">
  <tr>
    <td align="center" colspan="3">
      General purpose proof assistants
    </td>
    <td align="center" colspan="3">
      Cryptography & protocols
    </td>
  </tr>
  <tr>
    <td align="center">
      <a href="https://lean-lang.org/">
        <picture>
          <source srcset=".github/assets/lean-dark.svg" media="(prefers-color-scheme: dark)">
          <source srcset=".github/assets/lean-light.svg" media="(prefers-color-scheme: light)">
          <img src=".github/assets/lean-light.svg" height="18" alt="Lean">
        </picture>
        <br><sub>(via Aeneas)</sub>
      </a>
    </td>
    <td align="center">
      <a href="https://www.fstar-lang.org/">
        F*
      </a>
    </td>
    <td align="center">
      <a href="https://rocq-prover.org/">
        <picture>
          <source srcset=".github/assets/rocq-dark.svg" media="(prefers-color-scheme: dark)">
          <source srcset=".github/assets/rocq-light.svg" media="(prefers-color-scheme: light)">
          <img src=".github/assets/rocq-light.svg" height="18" alt="Rocq">
        </picture>
      </a>
    </td>
    <td align="center">
      <a href="https://proverif.inria.fr/">
        <b>ProVerif</b>
      </a>
    </td>
    <td align="center">
      <a href="https://github.com/SSProve/ssprove">
        <picture>
          <source srcset=".github/assets/ssprove-dark.svg" media="(prefers-color-scheme: dark)">
          <source srcset=".github/assets/ssprove-light.svg" media="(prefers-color-scheme: light)">
          <img src=".github/assets/ssprove-light.svg" height="18" alt="SSProve">
        </picture>
      </a>
    </td>
    <td align="center">
      <a href="https://www.easycrypt.info/">
        <b>EasyCrypt</b>
      </a>
    </td>
  </tr>
  <tr>
    <!-- 🟢🟡🟠🔴 -->
    <td align="center"><sub>🚀 active dev.</sub></td>
    <td align="center"><sub>🟢 stable</sub></td>
    <td align="center"><sub>🟠 experimental</sub></td>
    <td align="center"><sub>🟠 experimental</sub></td>
    <td align="center"><sub>🟠 experimental</sub></td>
    <td align="center"><sub>🟠 experimental</sub></td>
  </tr>
</table>

## Learn more

Here are some resources for learning more about hax:

 - [Manual](https://hax.cryspen.com/manual/index.html) (work in progress)
    + Quick start: [Lean](https://hax.cryspen.com/manual/lean/quick_start/), [F*](https://hax.cryspen.com/manual/fstar/quick_start/)
    + Tutorial: [Lean](https://hax.cryspen.com/manual/lean/tutorial/), [F*](https://hax.cryspen.com/manual/fstar/tutorial/)
 - [Examples](./examples/): a set of examples that show what hax can do for you.
 - [Is hax-verified code guaranteed to be correct?](https://hax.cryspen.com/manual/faq/trust/)
 - Other [specifications](https://github.com/hacspec/specs) of cryptographic protocols.

Questions? Join us on [Zulip](https://hacspec.zulipchat.com/) or open a [GitHub Discussion](https://github.com/pereq-dev/hax/discussions). For bugs, file an [Issue](https://github.com/pereq-dev/hax/issues).

## Usage

hax is a cargo subcommand.
The command `cargo hax` accepts the following subcommands:

<!-- --8<-- [start:subcommands] -->
 * **`into`** (`cargo hax into BACKEND`): translate a Rust crate to the backend `BACKEND`.
 * **`extract`** (`cargo hax extract [NAME...]`): run the proof scenarios declared in `hax.toml`; without names, every scenario in scope runs. See [Proof scenarios](https://hax.cryspen.com/manual/tools/#proof-scenarios) in the manual.
 * **`json`** (`cargo hax json`): extract the typed AST of your crate as a JSON file.
 * **`tools`** (`cargo hax tools SUBCOMMAND`): manage the external tools hax depends on (e.g. Charon and Aeneas). See [Managing tool versions](https://hax.cryspen.com/manual/tools/) in the manual.
<!-- --8<-- [end:subcommands] -->

### Backends

| Backend               | Command                      | Description                                                                                                                   |
|-----------------------|------------------------------|-------------------------------------------------------------------------------------------------------------------------------|
| **Lean** (via Aeneas) | `cargo hax into lean`        | Recommended for Lean. Uses [Charon](https://github.com/AeneasVerif/charon) + [Aeneas](https://github.com/AeneasVerif/aeneas). |
| Lean (legacy)         | `cargo hax into legacy-lean` | Uses the hax engine directly. Prefer `lean`.                                                                                  |
| F\*                   | `cargo hax into fstar`       | Stable.                                                                                                                       |
| Rocq/Coq              | `cargo hax into coq`         | Experimental.                                                                                                                 |
| ProVerif              | `cargo hax into proverif`    | Extracts a symbolic (Dolev-Yao) model via the rust-engine backend.                                                            |
| SSProve               | `cargo hax into ssprove`     | Experimental.                                                                                                                 |
| EasyCrypt             | `cargo hax into easycrypt`   | Experimental.                                                                                                                 |

Use `--help` on any subcommand for options (e.g. `cargo hax into fstar --z3rlimit 100`).

## Installation

<!-- --8<-- [start:installation] -->
hax is supported on Linux (`x86_64` and `aarch64`) and macOS (`aarch64`). Windows is not supported; use [WSL](https://learn.microsoft.com/windows/wsl/) there.

All methods below install hax itself; the target provers (Lean, F\*, ...) must be installed separately (see the quick start of the respective backend in the [manual](https://hax.cryspen.com/manual/)).

### For the Lean backend

The Lean backend runs the [Charon](https://github.com/AeneasVerif/charon) + [Aeneas](https://github.com/AeneasVerif/aeneas) pipeline instead of the hax engine, so from hax 0.4.0 onwards it needs no other hax component than the `cargo-hax` binary.

Prerequisites: a C compiler and [`rustup`](https://rustup.rs/) (used by Charon at extraction time).

```bash
cargo install --locked cargo-hax
```

`--locked` uses the dependency versions the release was tested with.

To skip that build, use [`cargo-binstall`](https://github.com/cargo-bins/cargo-binstall) to download the binary the release published:

```bash
cargo binstall cargo-hax
```

The binary is the one `cargo install --locked` would produce, built on stable. It needs glibc 2.35 or newer on Linux, and macOS 11 or newer. `cargo binstall` checks neither: it picks the archive from the platform alone, so an older system installs a binary that fails to start; `cargo install --locked cargo-hax` covers those systems. Releases from before 0.4.0 carry no binary at all, and `cargo binstall` falls back to building from source there: pass `--strategies crate-meta-data` to have it fail instead of compiling.

Aeneas and Charon themselves need no install step: hax downloads pre-built binaries on demand. See [Managing tool versions](https://hax.cryspen.com/manual/tools/) in the manual for how they are managed, pinning versions per project, and using your own binaries.

#### From the repository

To use an unreleased version of `cargo-hax`, install it from a checkout:

```bash
git clone https://github.com/pereq-dev/hax.git && cd hax
cargo install --locked --path cli/cargo-hax
```

#### Pinning hax per project

[`cargo-run-bin`](https://github.com/dustinblackman/cargo-run-bin) can pin hax per project, next to the version of `hax-lib` the project depends on:

```toml
[package.metadata.bin]
# The version of hax to use, matching the `hax-lib` the project depends on.
cargo-hax = { version = "<version>", bins = ["cargo-hax"], locked = true }
```

hax is then invoked as `cargo bin cargo-hax` instead of `cargo hax`, and the pinned version is installed on first use. Running `cargo bin --sync-aliases` once adds an alias to the project's `.cargo/config.toml`, so that the usual `cargo hax` invocation uses the pinned version as well.
