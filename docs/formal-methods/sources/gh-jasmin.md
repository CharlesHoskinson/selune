# Primary Source: GitHub `jasmin-lang/jasmin`

- **URL:** https://github.com/jasmin-lang/jasmin
- **Retrieved via:** `gh api` (GitHub REST API)

## Repository Metadata
```json
{"default_branch":"main","description":"Language for high-assurance and high-speed cryptography","full_name":"jasmin-lang/jasmin","html_url":"https://github.com/jasmin-lang/jasmin","language":"Rocq Prover","license":"MIT","pushed_at":"2026-11-30T17:30:14Z","stargazers_count":396,"topics":["compiler","coq","language"]}
```

## Latest Releases & Binary Assets (Architecture Check)
```json
[{"assets":[{"name":"jasmin-compiler-v2026.09.0.tar.bz2","size":676492}],"name":"Jasmin 2026.09.0","prerelease":false,"published_at":"2026-09-30T11:29:19Z","tag_name":"v2026.09.0"},{"assets":[{"name":"jasmin-compiler-v2026.03.2.tar.bz2","size":645011}],"name":"Jasmin 2026.03.2","prerelease":false,"published_at":"2026-07-16T11:30:21Z","tag_name":"v2026.03.2"},{"assets":[{"name":"jasmin-compiler-v2026.03.1.tar.bz2","size":640212}],"name":"Jasmin 2026.03.1","prerelease":false,"published_at":"2026-04-14T12:42:17Z","tag_name":"v2026.03.1"}]
```

## Latest Tags
```json
[{"name":"v2026.09.0","sha":"7b15324a3168af0e26444a55f536c15f4080b3ea"},{"name":"v2026.03.4","sha":"39d67e2b885f60c5cd5c0bfe4622a2d4ddb83c57"},{"name":"v2026.03.3","sha":"2be69693d5592fc496b3d94018f888c61b107362"},{"name":"v2026.03.2","sha":"83037ea0e089fe5b20858a20f5d204926270ceb5"},{"name":"v2026.03.1","sha":"b678331bda3723ed1b705204b515a7fc829a7710"}]
```

## Upstream README Excerpt (first 180 lines)

# Jasmin

[![pipeline status](https://gitlab.com/jasmin-lang/jasmin/badges/main/pipeline.svg)](https://gitlab.com/jasmin-lang/jasmin/-/commits/main)
[![project chat](https://readthedocs.org/projects/jasmin-lang/badge/)](https://jasmin-lang.readthedocs.org)
[![project chat](https://img.shields.io/badge/zulip-join_chat-brightgreen.svg)](https://formosa-crypto.zulipchat.com)

## About

Jasmin denotes both a language and a compiler designed for
writing high-assurance and high-speed cryptography.
Jasmin implementations aim at being efficient, safe, correct, and secure.

Reference documentation of the language and compiler are on [readthedocs](https://jasmin-lang.readthedocs.io).

## Installation

For a complete installation guide covering several use cases, please read our
[documentation](https://jasmin-lang.readthedocs.io/en/stable/misc/installation_guide.html).

If you just want to install the Jasmin tools, here is a TL;DR:

- with APT (debian, ubuntu), a package is available in a dedicated repository,
  see the [documentation](https://jasmin-lang.readthedocs.io/en/stable/misc/installation_guide.html#on-debian-and-related-linux-distributions)

- from AUR (arch linux), a package is available in the Arch User Repository,
  see the [documentation](https://jasmin-lang.readthedocs.io/en/stable/misc/installation_guide.html#on-arch-linux)

- with nix
  ```
  nix-env -iA nixpkgs.jasmin-compiler
  ```

- with opam
  ```
  opam install jasmin
  ```

## Getting support

The [Formosa-Crypto Zulip Chat](https://formosa-crypto.zulipchat.com/) is meant for anybody interested in high-assurance cryptography using EasyCrypt, Jasmin, and related tools.

## License

Jasmin is free software. All files in this distribution are, unless specified
otherwise, licensed under the [MIT license](LICENSE).
The documentation (under `docs/`) is licensed separately from the
compiler, under the [CC-BY 4.0](docs/LICENSE).
